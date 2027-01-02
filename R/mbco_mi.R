# D4-stacked MBCO for H0: a * b = 0 under multiple imputation.
#
# Ported from research/Missing Effect/code/prototype-d4-mbco.R (the spec-by-
# example) and generalized to the medfit mediation spec (arbitrary formulas +
# stats families). MBCO does not commute with Rubin's rules: the constrained
# log-likelihood is the *branch union* max(drop_a, drop_b), so the pooled
# estimate is insufficient and the per-imputation datasets are required.
#
# Hosting: D4-MBCO under multiple imputation lives in missingmed (author
# decision, 2026-10-07; Data-Wise/missingmed#19). RMediation keeps
# complete-data MBCO.

# Drop EVERY term whose variables include `var`, not just the main effect.
#
# stats::update(f, . ~ . - M) removes only the term labeled exactly "M", so
# `Y ~ X * M + C` keeps X:M and `Y ~ poly(M, 2) + X` is left completely
# unchanged -- in the latter case the "constrained" model equals the full model,
# T = 0, and the test can never reject. Filtering on all.vars() of each term
# label sees inside poly(M, 2), I(M^2), log(M), ns(M, 3) and X:M alike, so no
# catalog of term shapes is needed. See
# docs/specs/SPEC-mbco-constrained-models-2026-08-30.md.
.mm_drop_path <- function(formula, var) {
  tt <- stats::terms(formula)
  tl <- attr(tt, "term.labels")
  idx <- which(vapply(tl, function(t) var %in% all.vars(str2lang(t)), logical(1)))
  if (!length(idx)) {
    return(formula)
  }
  # Dropping every term: drop.terms() cannot express an empty RHS, so rebuild
  # the intercept/offset-only model by hand.
  if (length(idx) == length(tl)) {
    rhs <- if (identical(attr(tt, "intercept"), 1L)) "1" else "0"
    off <- attr(tt, "offset")
    if (length(off)) {
      rhs <- paste(c(rhs, as.character(attr(tt, "variables"))[off + 1L]),
        collapse = " + "
      )
    }
    return(stats::reformulate(rhs, response = formula[[2]], env = environment(formula)))
  }
  # R 4.1 drop.terms() can discard offsets. Restore only missing original
  # expressions so versions that retain them do not count an offset twice.
  result <- stats::formula(stats::drop.terms(tt, idx, keep.response = TRUE))
  offsets <- function(terms) {
    as.list(attr(terms, "variables"))[attr(terms, "offset") + 1L]
  }
  original <- offsets(tt)
  retained <- offsets(stats::terms(result))
  for (offset in original) {
    matched <- which(vapply(retained, identical, logical(1), offset))
    if (length(matched)) {
      retained <- retained[-matched[1L]]
    } else {
      result[[3L]] <- call("+", result[[3L]], offset)
    }
  }
  environment(result) <- environment(formula)
  result
}

# RULING (2026-08-30, author): when the outcome model contains a
# treatment-by-mediator interaction, MBCO's null `a * b = 0` is read as "the
# mediator has no effect on the outcome at all" -- so nulling the b-path drops
# the mediator's main effect AND every interaction carrying it. The alternative
# reading (null the main effect only, leaving X:M) would let mediation run
# through the interaction under a hypothesis claiming there is none.
# .mm_drop_path() implements this directly; no special case is needed. See
# docs/specs/SPEC-mbco-constrained-models-2026-08-30.md section 4.

# Mediation log-likelihood: full, or with the a-path (treatment -> mediator) or
# the b-path (mediator -> outcome) dropped. The attribute `rank` is the number of
# coefficients the two fits estimated, and `kept` names the columns that they used.
#
# NB engine: this refits with stats::glm.fit() regardless of @engine, and carries no
# weights. infer(type = "mbco") errors on IPW fits by design, and on a fit_args
# entry that would change the likelihood (.check_mbco_fit_args()); on the MI path a
# fit with engine = "regmedint" is retested here with glm, which matches it for
# the Gaussian and binomial models regmedint accepts. A known limitation
# (SPEC-mbco-constrained-models-2026-08-30.md, section 6).
.mm_ll_med <- function(d, formula_y, formula_m, family_y, family_m,
                       treatment, mediator, drop_a = FALSE, drop_b = FALSE,
                       by = NULL) {
  branch <- if (drop_a) "a = 0" else if (drop_b) "b = 0" else "full"
  llm <- .mm_glm_ll(.mm_design(formula_m, d, treatment, drop_a), d, family_m, branch, "mediator", by)
  lly <- .mm_glm_ll(.mm_design(formula_y, d, mediator, drop_b), d, family_y, branch, "outcome", by)
  structure(as.numeric(llm + lly),
    rank = attr(llm, "rank") + attr(lly, "rank"),
    kept = list(mediator = attr(llm, "kept"), outcome = attr(lly, "kept"))
  )
}

# The response, offset and design matrix of `formula` as glm() builds them, or of the
# model without the terms that carry `var` (`drop`). Two differences keep the two fits
# nested when a variable has a large mean for its spread, such as a calendar year and
# its powers. (1) The columns of the smaller model come first in both, so the QR of
# glm.fit() treats them alike; `tested` marks the others. (2) Columns are centered if
# the model has an intercept, which does not change the model, so that glm.fit() does
# not take them for combinations of each other.
#
# Without an intercept, R can code a factor in more columns once the tested terms are
# gone. That is the same model unless `nested` finds a column that the other lacks.
.mm_design <- function(formula, d, var = NULL, drop = FALSE) {
  build <- function(f) {
    mf <- stats::model.frame(f, data = d, drop.unused.levels = TRUE) # na.action as in glm()
    mt <- attr(mf, "terms")
    x <- if (stats::is.empty.model(mt)) matrix(0, nrow(mf), 0L) else stats::model.matrix(mt, mf)
    list(x = x, mf = mf, labels = attr(mt, "term.labels"), intercept = attr(mt, "intercept") > 0L)
  }
  constrained <- if (is.null(var)) formula else .mm_drop_path(formula, var)
  this <- build(if (drop) constrained else formula)
  x <- this$x
  tested <- logical(ncol(x))
  if (!drop && !identical(constrained, formula)) {
    null <- build(constrained)
    # As in .mm_drop_path(); the label of an interaction can change order without the others.
    carries <- vapply(this$labels, function(t) var %in% all.vars(str2lang(t)), NA)
    lost <- attr(x, "assign") %in% which(carries)
    shared <- x[, !lost, drop = FALSE]
    x <- cbind(null$x, x[, lost, drop = FALSE])
    nested <- function(columns, within) {
      left <- sqrt(colSums(qr.resid(qr(within, tol = 1e-11), columns)^2))
      all(left <= 1e-7 * sqrt(colSums(columns^2)))
    }
    if (!identical(unname(shared), unname(null$x)) &&
      !(nested(null$x, this$x) && nested(shared, x))) {
      stop("without the terms in '", var, "' the model is not a special case of the full model, ",
        "because R codes the other factors differently. Add an intercept, or the main effects of ",
        "all factors, to the formula.", call. = FALSE)
    }
    tested <- rep(c(FALSE, TRUE), c(ncol(null$x), sum(lost)))
  }
  raw <- x
  if (this$intercept) {
    x[, -1L] <- sweep(x[, -1L, drop = FALSE], 2L, colMeans(x[, -1L, drop = FALSE]))
    # A constant that varies by rounding only, such as shares that add up to 1, stays one.
    for (j in seq_len(ncol(x))[-1L]) {
      if (max(abs(x[, j])) <= 8 * .Machine$double.eps * max(abs(raw[, j]))) x[, j] <- 0
    }
  }
  # One-dimensional arrays become vectors, as in glm().
  y <- stats::model.response(this$mf, "any")
  if (length(dim(y)) == 1L) y <- structure(as.vector(y), names = rownames(y))
  offset <- stats::model.offset(this$mf)
  if (!is.null(offset)) offset <- as.vector(offset)
  if (length(offset) && length(offset) != nrow(x)) {
    stop("the offset has ", length(offset), " values for ", nrow(x), " rows.", call. = FALSE)
  }
  list(x = x, y = y, offset = offset,
    omitted = attr(this$mf, "na.action"), intercept = this$intercept, tested = tested,
    size = if (ncol(raw)) apply(abs(raw), 2L, max) else numeric())
}

# Log-likelihood of one glm.fit() refit of a design from .mm_design(). A fit that did not converge sits at an
# arbitrary last iterate, so 2 * (ll_full - ll_null) is not an LRT: refuse,
# naming the branch and the model (the caller adds the dataset). A converged
# fit that carries glm's "fitted probabilities numerically 0 or 1" warning is
# NOT refused: its likelihood is finite and the warning reaches the user
# unchanged (SPEC-mbco-convergence-2026-10-08.md, C6).
.mm_glm_ll <- function(design, d, family, branch, model, by = NULL) {
  family <- .mm_family(family)
  if (!is.null(by) && identical(family$family, "gaussian")) {
    return(.mm_group_ll(design, d, by, branch, model))
  }
  y <- design$y
  offset <- design$offset
  # A binomial likelihood needs 0 and 1. glm() only warns about other values, such
  # as 0.4 from an imputation method for continuous variables.
  if (identical(family$family, "binomial") && is.numeric(y) &&
    !all(if (NCOL(y) == 1L) y %in% c(0, 1) else y == round(y))) {
    stop("the ", model, " has values other than ", if (NCOL(y) == 1L) "0 and 1" else "whole numbers",
      ", and the binomial likelihood is not defined for them.",
      if (NCOL(y) == 1L) " Impute a 0/1 variable with method \"logreg\".", call. = FALSE)
  }
  # A normal model with an intercept is the same for a shifted response, and a large
  # mean would cost digits of the residuals.
  if (family$family == "gaussian" && family$link == "identity" && design$intercept &&
    is.numeric(y) && NCOL(y) == 1L) {
    if (!is.null(offset)) y <- y - offset
    offset <- NULL
    y <- y - mean(y)
  }
  fit <- stats::glm.fit(design$x, y,
    offset = offset, family = family, intercept = design$intercept
  )
  class(fit) <- c("glm", "lm")
  if (!isTRUE(fit$converged)) {
    stop("the ", branch, " ", model, " model did not converge. Rescale the ",
      "variables or merge sparse factor levels; the data may be separated.",
      call. = FALSE
    )
  }
  ll <- as.numeric(stats::logLik(fit))
  if (!is.finite(ll)) {
    stop("the ", branch, " ", model, " model has a non-finite log-likelihood.",
      call. = FALSE
    )
  }
  # The columns of the smaller model that the fit used. Tested columns come after them.
  kept <- if (fit$rank) fit$qr$pivot[seq_len(fit$rank)] else integer()
  structure(ll, rank = fit$rank, kept = sort(kept[!design$tested[kept]]))
}

# Stop when nulling `var` changes the rows glm() uses. A term can be NaN in a
# dataset with no NA column (log(M) with an imputed M < 0): glm() drops the row
# from the full fit and keeps it in the constrained one, so the likelihood ratio
# compares two samples (#142). Terms kept by both fits drop the same rows from
# each, which is a consistent complete-case test. The NaN warning is muffled
# here because the glm() refits repeat it.
.mm_check_same_rows <- function(formula, var, d, branch, model) {
  constrained <- .mm_drop_path(formula, var)
  omitted <- function(f) {
    mf <- suppressWarnings(
      stats::model.frame(f, data = d, na.action = stats::na.omit)
    )
    as.integer(attr(mf, "na.action"))
  }
  # The constrained terms are a subset, so its omitted rows are too.
  n <- length(setdiff(omitted(formula), omitted(constrained)))
  if (n) {
    labels <- function(f) attr(stats::terms(f), "term.labels")
    lost <- setdiff(labels(formula), labels(constrained))
    stop("the ", branch, " constraint drops ",
      paste0("'", lost, "'", collapse = ", "), " from the ", model,
      " model, and this is not defined (NA or NaN) in ", n, " row",
      if (n > 1L) "s", " that the constrained model keeps. The two fits would ",
      "use different rows. For a transform such as log() of a negative imputed ",
      "value, impute on the transformed scale or with method = \"pmm\".",
      call. = FALSE
    )
  }
  invisible(NULL)
}

# The three MBCO log-likelihoods of one dataset, the full model and the two
# single-path nulls, and the number of parameters each null removes (`k_a`, `k_b`):
# the df of its likelihood ratio. More than 1 once the target appears in an
# interaction or a nonlinear term. It is the difference of the RANKS of the
# fits that gave the likelihoods, not of column counts (a factor level absent from
# the data leaves a column that glm() aliases), and not of a rank computed apart,
# which can disagree with the fit when a variable has a large mean for its spread.
# Both the statistic and the branch indicator derive from this, so each dataset is
# fit once. See SPEC-mbco-constrained-models-2026-08-30.md.
.mm_mbco_lls <- function(d, formula_y, formula_m, family_y, family_m,
                         treatment, mediator, by = NULL) {
  .mm_check_same_rows(formula_m, treatment, d, "a = 0", "mediator")
  .mm_check_same_rows(formula_y, mediator, d, "b = 0", "outcome")
  ll <- function(...) {
    .mm_ll_med(d, formula_y, formula_m, family_y, family_m, treatment, mediator, ..., by = by)
  }
  full <- ll()
  a <- ll(drop_a = TRUE)
  b <- ll(drop_b = TRUE)
  k_a <- attr(full, "rank") - attr(a, "rank")
  k_b <- attr(full, "rank") - attr(b, "rank")
  .mm_check_same_terms(full, a, "a = 0", "mediator")
  .mm_check_same_terms(full, b, "b = 0", "outcome")
  c(full = full, a = a, b = b, k_a = k_a, k_b = k_b)
}

# Stop when the two fits do not use the same columns of the smaller model. They are then
# not nested, and both the statistic and its df are wrong. glm.fit() can drop a nearly
# redundant column from one fit only, because its weights differ between the two.
.mm_check_same_terms <- function(full, null, branch, model) {
  if (!identical(attr(full, "kept")[[model]], attr(null, "kept")[[model]])) {
    stop("some terms of the ", model, " model are too close to a combination of the others for a ",
      "reliable ", branch, " test. Center or rescale the variables: for example, use C - 2000 for ",
      "a calendar year C, or poly(C, 3) for its powers.", call. = FALSE)
  }
  invisible(NULL)
}

# The stacked data evaluate the formula again. A term that depends on other rows can then
# differ from the one in the imputations, and so does the model. Two cases are refused:
# other rows are used, as with a lag, and an offset changes, as offset(scale(C)) does.
# A shift of all rows of an imputation does not matter if the smaller model has a constant.
.mm_check_stacking <- function(implist, formula, var) {
  frame <- function(d) {
    tryCatch(suppressWarnings(stats::model.frame(formula, d)), error = function(e) NULL)
  }
  each <- lapply(implist, frame)
  stacked <- frame(do.call(rbind, implist))
  # The fits themselves report what is wrong with a formula.
  if (is.null(stacked) || any(vapply(each, is.null, NA))) return(invisible(NULL))
  text <- paste(deparse(formula), collapse = " ")
  rows <- vapply(each, nrow, 0L)
  if (sum(rows) != nrow(stacked)) {
    stop("A term in ", text, " depends on other rows, such as a lag, and uses rows of other ",
      "imputations when they are stacked. Compute it as a column of the data before imputation.",
      call. = FALSE)
  }
  after <- stats::model.offset(stacked)
  if (is.null(after)) return(invisible(NULL))
  after <- as.numeric(after)
  before <- unlist(lapply(each, function(mf) as.numeric(stats::model.offset(mf))), use.names = FALSE)
  if (length(before) != length(after) || !all(is.finite(c(before, after)))) return(invisible(NULL))
  change <- after - before
  rounding <- 16 * .Machine$double.eps * max(abs(c(before, after)))
  x <- .mm_design(.mm_drop_path(formula, var), implist[[1L]])$x
  if (ncol(x) && max(abs(qr.resid(qr(x), rep(1, nrow(x))))) < 1e-7) {
    from <- rep(seq_along(rows), rows)
    change <- change - stats::ave(change, from)
    before <- before - stats::ave(before, from)
    # That holds for a mean over all rows, but not for a running total: the same rows
    # twice must give the same offsets twice.
    twice <- frame(rbind(implist[[1L]], implist[[1L]]))
    twice <- matrix(as.numeric(stats::model.offset(twice)), ncol = 2L)
    change <- c(change, twice[, 2L] - twice[, 1L])
  }
  if (max(abs(change)) > rounding + 1e-8 * max(abs(before))) {
    stop("The offset in ", text, " changes when the imputations are stacked. Compute it as a ",
      "column of the data before imputation.", call. = FALSE)
  }
  invisible(NULL)
}

# A power of a variable with a very large mean can consist of rounding error alone: 1e6^3
# is stored to the nearest 128. Stop if a column that the fit would use has little else
# that the other columns lack. If such a column is left out as redundant, say so once,
# because it may have carried a part of the model.
.mm_check_digits <- function(implist, formula_y, formula_m, treatment, mediator) {
  left_out <- character()
  for (i in seq_along(implist)) {
    for (model in c("mediator", "outcome")) {
      # The fits themselves report what is wrong with a formula or the rows.
      design <- tryCatch(suppressWarnings(if (model == "mediator") {
        .mm_design(formula_m, implist[[i]], treatment)
      } else {
        .mm_design(formula_y, implist[[i]], mediator)
      }), error = function(e) NULL)
      x <- design$x
      if (is.null(x) || !ncol(x) || nrow(x) < 2L) next
      q <- qr(x, tol = 1e-11)
      j <- q$pivot
      used <- seq_along(j) <= q$rank
      own <- abs(diag(q$qr))[seq_len(q$rank)] / sqrt(nrow(x))
      rounding <- .Machine$double.eps * design$size[j]
      if (any(own < 30 * rounding[used])) {
        bad <- colnames(x)[j[used][own < 30 * rounding[used]]]
        stop("Imputation ", i, ": in the ", model, " model, ", paste0("'", bad, "'", collapse = ", "),
          " is mostly rounding error, because its variable is very large for its spread. Center ",
          "the variable first: for example, use C - 2000 for a calendar year C.", call. = FALSE)
      }
      if (all(used)) next
      # What the columns left out have of their own, and whether it is more than rounding.
      own <- sqrt(colMeans(qr.qty(q, x[, j[!used], drop = FALSE])^2 * (seq_len(nrow(x)) > q$rank)))
      real <- is.na(own) | own > 30 * rounding[!used]
      out <- j[!used]
      if (any(real & design$tested[out])) {
        stop("Imputation ", i, ": in the ", model, " model, ",
          paste0("'", colnames(x)[out[real & design$tested[out]]], "'", collapse = ", "),
          " is too close to a combination of the other terms to be tested. Center its variable ",
          "first: for example, use C - 2000 for a calendar year C.", call. = FALSE)
      }
      spread <- apply(x[, out, drop = FALSE], 2L, stats::sd)
      far <- spread > 0 & design$size[out] > 100 * spread
      left_out <- union(left_out, colnames(x)[out[real | far]])
    }
  }
  if (length(left_out)) {
    warning("The MBCO test leaves out ", paste0("'", left_out, "'", collapse = ", "),
      ", which cannot be told from a combination of the other terms. That is harmless if it is an ",
      "exact combination of them, such as age, year and year of birth. If not, center the ",
      "variable: for example, use C - 2000 for a calendar year C.", call. = FALSE)
  }
  invisible(NULL)
}

# Branch-union MBCO statistic from a log-likelihood triple. Ties go to the a = 0
# branch.
.mm_mbco_T_from_lls <- function(lls) {
  2 * (lls[["full"]] - max(lls[["a"]], lls[["b"]]))
}

# Complete-data MBCO likelihood-ratio statistic (branch-union constraint).
.mm_mbco_T <- function(d, formula_y, formula_m, family_y, family_m,
                       treatment, mediator) {
  lls <- .mm_mbco_lls(d, formula_y, formula_m, family_y, family_m, treatment, mediator)
  .mm_fit_T_k(lls)
}

# D4 pooling of a likelihood-ratio statistic (Chan & Meng 2022; Grund et al.
# 2021). d_S = LRT on the stacked data / K (= LRT of the average log-lik).
.mm_d4_from_stats <- function(d_k, d_S, k = 1) {
  K <- length(d_k)
  dbar <- mean(d_k)
  # Identical imputations (no missing data) give dbar == d_S in exact
  # arithmetic, but the stacked log-likelihood is a sum K times longer, so
  # rounding leaves dbar - d_S ~ 1e-13 and r4 ~ 1e-13, nu ~ 1e25 instead of
  # 0 and Inf. A gap that small relative to the statistics is rounding, not
  # between-imputation variance; real imputations give r4 orders above it.
  gap <- dbar - d_S
  if (gap <= 1e-10 * max(1, abs(dbar), abs(d_S))) gap <- 0
  r4 <- max(0, (K + 1) / (k * (K - 1)) * gap)
  D4 <- d_S / (k * (1 + r4))
  # Chan & Meng (2022; arXiv:1711.08822) eq. 2.15, the reference df of their
  # Algorithm 2 and of mitml's D4 test with ariv "positive": nu equals k (K - 1) (1 + 1 / r4)^2.
  # Not the Li et al. (1991) df (their eq. 1.6), which they show approximates
  # their own-branch test worse. Chan & Meng derive eq. 2.15 for the own-branch
  # r4 at a regular null; for the fixed-branch r4, and at the nonregular null
  # a = b = 0, it is a working reference distribution calibrated by simulation.
  # Equals Inf when r4 is 0.
  nu <- k * (K - 1) * (1 + 1 / r4)^2
  c(D4 = D4, p = stats::pf(D4, k, nu, lower.tail = FALSE), r4 = r4, nu = nu, d_S = d_S)
}

# A log-likelihood provider is a function of ONE dataset returning the named
# numeric c(full, a, b, k_a, k_b): the log-likelihoods of the full model and of
# the a = 0 and b = 0 nulls, and the number of parameters each null removes.
# Everything downstream (branch union, stacked fit, D4, the F reference, the
# branch diagnostics) is estimator-free and needs only this. A provider refuses,
# by error, a fit it cannot trust (non-convergence); the pooling adds the
# dataset to the message. SPEC-sem-mbco-2026-10-08.md, S8.
.mm_glm_provider <- function(formula_y, formula_m, family_y, family_m,
                             treatment, mediator, by = NULL) {
  force(by)
  force(formula_y)
  force(formula_m)
  force(family_y)
  force(family_m)
  function(d) {
    .mm_mbco_lls(d, formula_y, formula_m, family_y, family_m, treatment, mediator, by)
  }
}

# T and the df k of the WINNING branch, from one provider result. Ties go to the
# a = 0 branch.
#
# NB when the a = 0 branch wins, the OUTCOME model appears in both likelihoods and
# cancels exactly, so T does not depend on it at all. That is correct, not a bug --
# but a user who edits the outcome model and sees T unmoved will suspect one.
.mm_fit_T_k <- function(fits) {
  a_wins <- fits[["a"]] >= fits[["b"]]
  c(T = .mm_mbco_T_from_lls(fits), k = if (a_wins) fits[["k_a"]] else fits[["k_b"]])
}

# Signal one warning for all SEM notices and improper fits, grouped by dataset.
.mm_warn_sem <- function(fits, where) {
  detail <- lapply(fits, function(fit) {
    improper <- attr(fit, "improper")
    c(attr(fit, "sem_warnings"), if (length(improper)) {
      paste0("improper solution (", paste(improper, collapse = ", "), ")")
    })
  })
  affected <- lengths(detail) > 0L
  if (!any(affected)) return(invisible(NULL))

  message <- paste0("SEM MBCO warnings: ", paste(paste0(where[affected], ": ",
    vapply(detail[affected], paste, "", collapse = "; ")), collapse = "; "))
  conditions <- lapply(fits[affected], function(fit) attr(fit, "sem_warning_conditions"))
  classes <- unique(unlist(lapply(do.call(c, conditions), class), use.names = FALSE))
  classes <- union(setdiff(classes, c("warning", "condition")), "simpleWarning")
  warning(warningCondition(message, class = classes,
    warnings = stats::setNames(conditions, where[affected])))
}

.mm_check_K <- function(K) {
  if (K < 2) {
    stop("D4 pooling of the MBCO statistic needs at least 2 imputations; the ",
      "supplied object has ", K, ". Re-impute with m >= 2, or, for a single ",
      "complete dataset, use complete-data MBCO (e.g. RMediation::mbco()).",
      call. = FALSE
    )
  }
}

# Each null is nested in the full model, so its log-likelihood cannot be higher.
# One that is means a failed fit, mismatched models or a (nearly) exact fit whose
# likelihoods are rounding error, and pooling it would return a meaningless p
# without a word (#101). Both nulls are checked, because the losing
# one still sets the branch diagnostics. The tolerance is relative to the
# likelihood: glm() stops at a relative change in deviance of 1e-8. The SEM
# provider reports LRs directly and has its own absolute tolerance (.mm_sem_lr).
.mm_check_nested <- function(fits, where) {
  for (i in seq_along(fits)) {
    ll <- unlist(fits[[i]][c("full", "a", "b")])
    if (!all(is.finite(ll))) {
      stop("A model has a non-finite log-likelihood in ", where[i], ".", call. = FALSE)
    }
    lr <- 2 * (ll[["full"]] - ll[c("a", "b")])
    worse <- names(lr)[lr < -1e-7 * max(1, abs(2 * ll[["full"]]))]
    if (length(worse)) {
      stop("The ", worse[1L], " = 0 model has a higher likelihood than the full model in ",
        where[i], " (likelihood ratio ", signif(lr[[worse[1L]]], 3), "), which is impossible for ",
        "nested models. Either a fit went wrong, or the mediator or outcome is almost an exact ",
        "function of the other variables, so that the likelihoods are only rounding error.",
        call. = FALSE)
    }
  }
  invisible(TRUE)
}

# D4-stacked MBCO across a list of imputed datasets.
#
# ariv = "own" pools each imputation's statistic on its OWN winning branch
# (standard Chan & Meng r4) and refuses when the branches remove different
# numbers of parameters. ariv = "fixed" recomputes every per-imputation
# statistic on the branch the STACKED constrained fit selected, so every
# imputation tests the same constraint with the same k; d_S is the same under
# both. Both null fits are run in every imputation either way,
# because the branch diagnostics (branch_mix, p_branch_a) need each
# imputation's own winner.
.mm_d4_mbco <- function(implist, formula_y, formula_m, family_y, family_m,
                        treatment, mediator, ariv = c("fixed", "own"),
                        variance = "equal", observed = NULL) {
  ariv <- match.arg(ariv)
  K <- length(implist)
  .mm_check_K(K)
  # NA left in a variable that a constraint DROPS (e.g. a mids treatment
  # imputed with method "") makes glm() keep rows in the constrained fit that
  # the full fit dropped, so 2 * (llF - llC) compares different samples and is
  # not a likelihood ratio. NA in a variable kept by both fits (a covariate)
  # drops the same rows from each -- a consistent complete-case MBCO, as the MC
  # path gives -- so it is allowed. Only columns are checked: other names in
  # the formulas may be constants from the formula environment.
  dropped <- function(f, v) {
    setdiff(all.vars(f[[3]]), all.vars(.mm_drop_path(f, v)[[3]]))
  }
  vars <- union(dropped(formula_m, treatment), dropped(formula_y, mediator))
  for (i in seq_len(K)) {
    d <- implist[[i]]
    na <- Filter(function(v) anyNA(d[[v]]), intersect(vars, names(d)))
    if (length(na)) {
      stop("Imputation ", i, " has missing values in ",
        paste0("'", na, "'", collapse = ", "), ", which the MBCO constraint ",
        "drops: glm() would drop those rows from the full fit but keep them ",
        "in the constrained one, so the two fits would use different rows. ",
        "Impute every model variable.",
        call. = FALSE
      )
    }
  }
  .mm_check_stacking(implist, formula_m, treatment)
  .mm_check_stacking(implist, formula_y, mediator)
  .mm_check_digits(implist, formula_y, formula_m, treatment, mediator)
  by <- if (variance == "by_treatment") treatment
  if (!is.null(by)) {
    family_y <- .mm_family(family_y)
    family_m <- .mm_family(family_m)
    .mm_check_groups(implist, formula_y, formula_m, family_y, family_m, by, observed)
  }
  .mm_d4_pool(implist, .mm_glm_provider(
    formula_y, formula_m, family_y, family_m, treatment, mediator, by
  ), ariv, variance)
}

# The estimator-free part of D4-stacked MBCO: `provider` (see above) supplies the
# log-likelihood triple and the df of each null for one dataset.
.mm_d4_pool <- function(implist, provider, ariv = c("fixed", "own"), variance = "equal") {
  ariv <- match.arg(ariv)
  K <- length(implist)
  .mm_check_K(K)
  # A fit that fails in one dataset (e.g. a factor with a single level there)
  # names that dataset; the provider's own message is kept verbatim.
  lls_of <- function(d, where) {
    tryCatch(
      provider(d),
      error = function(e) {
        stop("Fitting the MBCO models failed in ", where, ": ",
          conditionMessage(e),
          call. = FALSE
        )
      }
    )
  }
  lls <- lapply(seq_len(K), function(i) lls_of(implist[[i]], paste("imputation", i)))
  stacked <- do.call(rbind, implist)
  lls_S <- lls_of(stacked, "the stacked data")
  .mm_warn_sem(c(lls, list(lls_S)), c(paste("imputation", seq_len(K)), "the stacked data"))
  .mm_check_nested(c(lls, list(lls_S)), c(paste("imputation", seq_len(K)), "the stacked data"))
  a_wins <- vapply(lls, function(l) l[["a"]] >= l[["b"]], logical(1))
  stacked_a <- lls_S[["a"]] >= lls_S[["b"]]

  if (ariv == "own") {
    per <- vapply(lls, .mm_fit_T_k, numeric(2))
    d_k <- per[1L, ]
    st <- .mm_fit_T_k(lls_S)
    d_S <- unname(st[["T"]]) / K
    # D4 assumes one k for the whole pooling. The branch is data-dependent, so
    # if imputations disagree about which one wins -- and therefore about how
    # many parameters the constraint removes -- there is no single k and
    # pooling is not defined. Refuse rather than pick one.
    ks <- unique(c(per[2L, ], st[["k"]]))
    if (length(ks) > 1L) {
      stop("The MBCO constraint removes a different number of parameters in ",
        "different imputations (", paste(sort(ks), collapse = " vs "), "), so the ",
        "D4 reference distribution is not well defined. This happens when the ",
        "winning branch of `max(a = 0, b = 0)` differs across imputations and the ",
        "two paths carry different numbers of terms, or when a factor level that ",
        "interacts with the treatment or mediator is absent from some imputations.",
        call. = FALSE
      )
    }
    k <- ks[[1L]]
  } else {
    key <- if (stacked_a) "a" else "b"
    d_k <- vapply(lls, function(l) 2 * (l[["full"]] - l[[key]]), numeric(1))
    d_S <- unname(.mm_mbco_T_from_lls(lls_S)) / K
    # Every imputation is tested on the stacked branch, so k is the stacked
    # fit's. That is only one k if the branch removes the same number of
    # parameters in every imputation. Equal design ranks are NOT required: a
    # factor level absent from one imputation lowers the full and the nulled
    # rank alike when the factor enters as a main effect, leaving k unchanged.
    # k differs only when the sparse level interacts with the nulled path.
    k_S <- lls_S[[paste0("k_", key)]]
    for (i in seq_len(K)) {
      k_i <- lls[[i]][[paste0("k_", key)]]
      if (k_i != k_S) {
        stop("Under ariv = \"fixed\", the ", key, " = 0 constraint removes ",
          k_i, " parameter", if (k_i == 1) "" else "s", " from the ",
          if (stacked_a) "mediator" else "outcome", " model in imputation ", i,
          " but ", k_S, " in the stacked data, so there is no single k for the ",
          "D4 reference distribution. This happens, for example, when a level of ",
          "a factor that interacts with the ", if (stacked_a) "treatment" else "mediator",
          " is absent from that imputation; drop or merge the sparse level.",
          call. = FALSE
        )
      }
    }
    k <- as.numeric(k_S)
  }

  stats_d4 <- .mm_d4_from_stats(d_k, d_S, k = k)
  MbcoMIResult(
    stats_d4,
    ariv = ariv, k = k, m = K,
    stacked_branch = if (stacked_a) "a" else "b",
    branch_mix = length(unique(a_wins)) > 1L,
    p_branch_a = mean(a_wins),
    variance = variance
  )
}

# Shape checks for a user-supplied implist (mbco_d4() only; the imputations
# mice::complete() returns share columns, rows and types by construction).
# Imputations of one dataset share their columns and rows: an extra or missing
# column failed inside rbind() or glm() with no hint of which imputation,
# unequal row counts gave a silent answer (d_S = T_stacked / K assumes the same
# n in every imputation), and a model variable that is numeric in one
# imputation but a factor or character in another was silently coerced by
# rbind() for the stacked fit. Integer versus double is not a type change.
.mm_check_implist <- function(implist, formula_y, formula_m, treatment, mediator,
                              vars = NULL) {
  first <- implist[[1L]]
  cols <- names(first)
  n <- nrow(first)
  if (!n) {
    stop("The data frames in `implist` have no rows.", call. = FALSE)
  }
  absent <- setdiff(c(treatment, mediator), cols)
  if (length(absent)) {
    stop("`treatment` and `mediator` must be columns of every data frame in ",
      "`implist`; missing: ", paste0("'", absent, "'", collapse = ", "), ".",
      call. = FALSE
    )
  }
  if (is.null(vars)) vars <- unique(c(all.vars(formula_y), all.vars(formula_m)))
  vars <- intersect(vars, cols)
  kind <- function(x) if (is.numeric(x)) "numeric" else class(x)[1L]
  kinds <- vapply(first[vars], kind, character(1))
  for (i in seq_along(implist)[-1L]) {
    d <- implist[[i]]
    if (!setequal(names(d), cols)) {
      stop("Every data frame in `implist` must have the same columns; ",
        "imputation ", i, " differs from imputation 1 in: ",
        paste(union(setdiff(names(d), cols), setdiff(cols, names(d))),
          collapse = ", "
        ), ".",
        call. = FALSE
      )
    }
    if (nrow(d) != n) {
      stop("Every data frame in `implist` must have the same number of rows ",
        "(imputations of one dataset); imputation 1 has ", n,
        " and imputation ", i, " has ", nrow(d), ".",
        call. = FALSE
      )
    }
    differ <- vars[vapply(d[vars], kind, character(1)) != kinds]
    if (length(differ)) {
      stop("Model variable(s) ", paste0("'", differ, "'", collapse = ", "),
        " have a different type in imputation ", i, " than in imputation 1 ",
        "(e.g. numeric versus factor or character); stacking would coerce ",
        "them silently.",
        call. = FALSE
      )
    }
  }
  # A user implist is documented as completed datasets, so any NA in a model
  # variable is refused here; .mm_d4_mbco() refuses only the NA that would
  # break the likelihood ratio.
  for (i in seq_along(implist)) {
    na <- Filter(function(v) anyNA(implist[[i]][[v]]), vars)
    if (length(na)) {
      stop("Imputation ", i, " has missing values in model variable(s) ",
        paste0("'", na, "'", collapse = ", "), "; `implist` must hold ",
        "completed datasets.",
        call. = FALSE
      )
    }
  }
  invisible(TRUE)
}

#' D4-stacked MBCO test of an indirect effect across imputed datasets
#'
#' Tests \eqn{H_0: a b = 0} with the model-based constrained optimization (MBCO)
#' likelihood-ratio statistic, pooled across multiply imputed datasets with the
#' D4 rule (Chan & Meng, 2022; Grund, Lüdtke & Robitzsch, 2023). This is the
#' engine behind `infer(<MDMediationFit>, type = "mbco")`, exported so that
#' other packages can call it on a plain list of completed datasets.
#'
#' The MBCO constraint is a branch union, \eqn{\max(\ell_{a=0}, \ell_{b=0})},
#' and nulling a path drops every term that carries it (for example both `M`
#' and `X:M` from `Y ~ X * M`). The D4 statistic is
#' \eqn{D_4 = d_S / (k (1 + r_4))}, referred to \eqn{F(k, \nu)}, where
#' \eqn{d_S} is the statistic on the stacked data divided by \eqn{K} and
#' \eqn{r_4} is the relative increase in variance estimated from the
#' per-imputation statistics, and \eqn{\nu = k (K - 1) (1 + 1 / r_4)^2}
#' (Chan and Meng 2022, eq. 2.15 of arXiv:1711.08822; the same reference distribution as
#' `mitml::testModels(method = "D4", ariv = "positive")`, since \eqn{r_4} is
#' floored at 0). Chan and Meng derive this df for the own-branch statistic at
#' a regular null. For the fixed-branch default, and at the nonregular null
#' \eqn{a = b = 0}, it is a working reference distribution whose calibration
#' rests on simulation (see `vignette("mbco-mi")`, *Operating characteristics*).
#' `ariv` chooses how those statistics are formed:
#'
#' * `"fixed"` (default, calibrated): each imputation's statistic is computed on the branch
#'   (`a = 0` or `b = 0`) that the **stacked** constrained fit selected.
#'   Imputations that disagree on the winning branch then cannot pull
#'   \eqn{r_4} down, and every imputation uses the stacked fit's `k`. An error
#'   is raised if that branch's constraint removes a different number of
#'   parameters in some imputation than in the stacked data (for example, a
#'   level of a factor that interacts with the treatment or mediator is absent
#'   from one imputation). `k` is a difference of design-matrix ranks, so a
#'   sparse level of a main-effect factor does not trigger it.
#' * `"own"`: each imputation's statistic is computed on its own winning branch
#'   (the standard Chan & Meng \eqn{r_4}). On full-rank designs its `D4` and
#'   `r4` equal missingmed 0.4.0's; `nu` and `p` differ slightly, because the
#'   denominator degrees of freedom now follow Chan & Meng (see NEWS). `k` is
#'   a rank difference rather than a column count, so a design with aliased
#'   columns gets a smaller `k`. It errors when the winning branches remove
#'   different numbers of parameters, since there is then no single `k`.
#'   **It can be liberal.** In simulation (1000 replications per cell, 20
#'   imputations, MAR missingness in the mediator, 5% level) it rejected a true
#'   null up to 8.3% of the time for a plain Gaussian model with 40% missing
#'   and n = 200, and up to 13.8% for binary and count outcomes at 40%
#'   missing, where `"fixed"` stayed at or below 5.7% on the same data. Use
#'   `"fixed"` unless you need to reproduce an earlier analysis.
#'
#' **Cost.** Every imputation is fit three times (the full model and both
#' single-path nulls), plus the same three fits on the stacked data. The
#' `ariv = "fixed"` statistic alone needs only the null on the stacked branch;
#' the second null per imputation is what the branch diagnostics
#' `branch_mix` and `p_branch_a` require.
#'
#' **Convergence.** A [stats::glm()] refit that did not converge, or whose
#' log-likelihood is not finite, stops the test with an error naming the
#' dataset (an imputation or the stacked data), the branch (`full`, `a = 0` or
#' `b = 0`) and the model: its likelihood is not a maximum, so the statistic
#' would not be a likelihood ratio. A fit that converged but carries glm's
#' "fitted probabilities numerically 0 or 1" warning is not refused (its
#' likelihood is finite and the warning reaches you unchanged), but the
#' chi-square-type reference may be poor for such near-separated data.
#'
#' The test also stops when a null model has a higher likelihood than the full
#' model, which is impossible for nested models. Either a refit went wrong, or
#' the mediator or outcome is almost an exact function of the other variables.
#'
#' SEM MBCO validates medfit's version-1 outcome ledgers
#' for the full fit and both nulls before pooling. Missing, unknown,
#' incomplete or mismatched evidence stops inference. A validated retained
#' null likelihood can be pooled and the warning names the dataset and
#' the affected null. An escaping fit error stops inference. Conditions
#' collected during SEM refits
#' are reported in one warning that inherits their classes. A handler that
#' muffles one of those classes muffles the entire combined warning.
#'
#' **Rows.** A term that carries the treatment or mediator must be defined in
#' every row the constrained model keeps. For example, `log(M)` in `formula_y`
#' is `NaN` for a negative imputed `M`: the full model would lose that row and
#' the `b = 0` model would keep it, so the test stops with an error. Impute on
#' the log scale or with `method = "pmm"`. A covariate term such as `log(C)`
#' drops the same rows from both models and is allowed
#' (if they are the same rows in every imputation, see `implist`).
#'
#' **Large means.** Center a variable whose mean is large for its spread, such as a
#' calendar year, before you take its powers. The models are centered before they are
#' fitted, but digits that `I(year^3)` lost when it was computed cannot come back. The
#' test stops if a term is mostly rounding error, and warns if it leaves out a term that
#' it cannot tell from the others.
#'
#' **Offsets.** An `offset()` stays in the full model and in both nulls, also one that
#' contains the treatment or the mediator. One that depends on all rows, such as
#' `offset(scale(C))`, is an error, because it changes when the imputations are stacked.
#' So is a term that uses other rows, such as a lag: compute it as a column first.
#'
#' **Known limits.** A covariate term whose shape depends on all rows, such as
#' `splines::ns(C, 4)` with its knots at quantiles, is computed again for the stacked
#' data, which can change the p-value slightly; give the knots to avoid it. For a
#' [stats::Gamma()] model the likelihood is that of [stats::logLik()], which estimates the
#' dispersion from the deviance and not by maximum likelihood, so a p-value close to the
#' significance level can fall on the other side of it.
#'
#' **Unequal error variances.** By default each normal model has one error variance.
#' If the two treatment groups differ in size and in error variance, that assumption can
#' make the test reject too often or too rarely. With `variance = "by_treatment"` each
#' normal model has one error variance per treatment group, in the full model and in both
#' nulls; the test is otherwise the same. It needs a treatment with exactly two values and
#' none imputed, at least one normal model, and the identity link; a binary or count model
#' stays as it is. It is not available with `model`. Choose it from the design or from
#' earlier studies, not because its p-value is smaller.
#'
#' * It warns when a group has fewer than 20 complete rows (here: rows of `implist`;
#'   `infer()` counts the rows complete before imputation), because the error rate
#'   can then be too high or too low. It stops if a model fits a group exactly.
#' * It assumes normal errors with the same variance **within** each group. If the variance
#'   also changes with a covariate, or if the errors are skewed, the test can reject a true
#'   null too often (see `vignette("mbco-mi")`, *Operating characteristics*). For a variance
#'   that changes with a covariate, robust standard errors are safer:
#'   `infer(fit, type = "mc")` on a model from
#'   `set_md_mediation(..., fit_args = list(se_type = "sandwich"))`.
#' * It estimates the paths by weighted least squares, while `infer(type = "mc")` uses
#'   ordinary least squares, so the test and the interval can disagree.
#' * The imputations should allow for the difference too: impute each group separately,
#'   as for a model with an `X:M` term (see `vignette("mbco-mi")`).
#'
#' At least two imputations are required. For a single complete dataset, use a
#' complete-data MBCO test such as [RMediation::mbco()].
#'
#' @param implist A list of at least two completed data frames, e.g.
#'   `mice::complete(imp, "all")`. They must share the same columns (in any
#'   order) and number of rows, contain the treatment and mediator, and have
#'   no missing values in the model variables. A term that is undefined for some values, such as `log(C)`
#'   with `C < 0`, should be undefined in the same rows of each: unlike [infer()], this function does not
#'   check it.
#' @param formula_y,formula_m Outcome and mediator model formulas. The
#'   response of `formula_m` must involve the mediator and nothing else (`M`
#'   or a transform such as `log(M)`), and the mediator may not appear in the
#'   response of `formula_y`.
#' @param family_y,family_m [stats::family()] objects for the two models
#'   (default [stats::gaussian()]); models are fit as by [stats::glm()], except normal models with
#'   `variance = "by_treatment"`.
#' @param treatment,mediator Names of the treatment and mediator variables.
#' @param ariv `"fixed"` (default) or `"own"`; see Details.
#' @param model,outcome,fit_args For a lavaan SEM, in place of `formula_y`,
#'   `formula_m` and the families: a lavaan model syntax string, the outcome
#'   variable name, and a named list of lavaan options (as in
#'   [set_md_mediation()]). `model` cannot be combined with the formula or
#'   family arguments. The tested paths are the regressions `mediator ~
#'   treatment` (a) and `outcome ~ mediator` (b); a latent mediator uses its
#'   structural rows, and its measurement model and any direct effects of its
#'   indicators on the outcome stay free. Only `estimator = "ML"` (the default)
#'   is supported, with no `group`, `ordered` or `sampling.weights`.
#'   Refitting uses medfit, not lavaan's optimizer. A robust `se` is ignored with a
#'   warning. The other ignored options and syntax restrictions are described in [infer()]. `fit_args`
#'   must be a list: use `list()`, not `NULL`.
#' @param variance `"equal"` (default) gives each normal model one error variance.
#'   `"by_treatment"` gives it one per treatment group; see *Unequal error variances* in Details.
#' @return An [MbcoMIResult]: the named numeric `c(D4, p, r4, nu, d_S)` with
#'   the branch diagnostics as properties.
#' @references
#' Chan, K. W., & Meng, X.-L. (2022). Multiple improvements of multiple
#' imputation likelihood ratio tests. *Statistica Sinica*.
#'
#' Grund, S., Lüdtke, O., & Robitzsch, A. (2023). Pooling methods for
#' likelihood ratio tests in multiply imputed data sets. *Psychological
#' Methods*, *28*(5), 1207--1221. \doi{10.1037/met0000556}
#' @seealso [infer()], [MbcoMIResult]
#' @examples
#' set.seed(1)
#' implist <- lapply(1:3, function(i) {
#'   n <- 200
#'   X <- rnorm(n)
#'   M <- 0.4 * X + rnorm(n)
#'   data.frame(X = X, M = M, Y = 0.3 * M + rnorm(n))
#' })
#' mbco_d4(implist, Y ~ X + M, M ~ X,
#'   treatment = "X", mediator = "M", ariv = "fixed"
#' )
#'
#' # The same test for a lavaan SEM, from a model string
#' mbco_d4(implist,
#'   model = "M ~ X\nY ~ M + X", treatment = "X", mediator = "M", outcome = "Y"
#' )
#' @export
mbco_d4 <- function(implist, formula_y, formula_m,
                    family_y = stats::gaussian(), family_m = stats::gaussian(),
                    treatment, mediator, ariv = c("fixed", "own"),
                    model = NULL, outcome = NULL, fit_args = list(),
                    variance = c("equal", "by_treatment")) {
  ariv <- match.arg(ariv)
  variance <- match.arg(variance)
  if (!is.null(model) && variance != "equal") {
    stop("`variance = \"by_treatment\"` is not available for lavaan models.", call. = FALSE)
  }
  if (!is.list(implist) || is.data.frame(implist) ||
    !all(vapply(implist, is.data.frame, logical(1)))) {
    stop("`implist` must be a list of data frames (one per imputation), e.g. ",
      "mice::complete(imp, \"all\").",
      call. = FALSE
    )
  }
  # An empty list would fail below on implist[[1]] before the K check.
  if (!length(implist)) .mm_check_K(0L)
  if (!is.null(model)) {
    # lavaan SEM: `model` replaces the two formulas and the families.
    given <- c(
      formula_y = !missing(formula_y), formula_m = !missing(formula_m),
      family_y = !missing(family_y), family_m = !missing(family_m)
    )
    if (any(given)) {
      stop("`model` cannot be combined with ",
        paste0("`", names(given)[given], "`", collapse = ", "), ": give either ",
        "`formula_y` and `formula_m` (glm), or `model` and `outcome` (lavaan).",
        call. = FALSE
      )
    }
    if (is.null(outcome)) {
      stop("`outcome` (the outcome variable name) is required with `model`.",
        call. = FALSE
      )
    }
    .check_lavaan_spec(model, treatment, mediator, outcome, fit_args, implist[[1]])
    if (length(implist) >= 2L) {
      ov <- lavaan::lavNames(lavaan::lavaanify(model), "ov")
      # A latent mediator is not a data column.
      .mm_check_implist(unname(implist), NULL, NULL, treatment,
        if (mediator %in% ov) mediator, vars = ov
      )
    }
    r <- .mm_d4_pool(unname(implist), .mm_sem_provider(
      model, treatment, mediator, outcome, fit_args
    ), ariv)
    if (.robust_se_asked(fit_args, "lavaan")) .warn_mbco_robust_se()
    return(r)
  }
  if (!is.null(outcome) || length(fit_args)) {
    stop("`outcome` and `fit_args` apply to `model` (lavaan) only.", call. = FALSE)
  }
  formula_y <- .expand_dot(formula_y, implist[[1]])
  formula_m <- .expand_dot(formula_m, implist[[1]])
  .check_roles(formula_y, formula_m, treatment, mediator)
  # Fewer than two data frames falls through to .mm_d4_mbco()'s K < 2 error.
  if (length(implist) >= 2L) {
    .mm_check_implist(unname(implist), formula_y, formula_m, treatment, mediator)
  }
  .mm_d4_mbco(unname(implist), formula_y, formula_m, family_y, family_m,
    treatment, mediator, ariv = ariv, variance = variance
  )
}
