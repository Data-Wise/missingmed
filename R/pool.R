#' Pool per-imputation mediation fits with Rubin's rules
#'
#' Applies Rubin's (1987) rules to the list of per-imputation **named**
#' [medfit::MediationData] objects in an [MDMediationFit], producing a single
#' pooled named [medfit::MediationData] (the `pooled` slot of the returned
#' [MDMediationResult]). Because the estimates and variance-covariance carry the
#' mediation path names (`a`, `b`, `c_prime`, ...), the pooled object is valid
#' input to [RMediation::ci_mediation_data()].
#' For a model with a treatment-by-mediator interaction, use
#' [infer()]`(type = "mc", treatment_level = )` instead: what the RMediation
#' function gives for such a model depends on its version.
#'
#' Pooling math (migrated from the S4 `pool_sem` / `pool_tidy` / `pool_cov`):
#' \deqn{\bar Q = \frac{1}{m}\sum_i Q_i, \quad \bar U = \frac{1}{m}\sum_i U_i,
#'   \quad B = \mathrm{cov}(Q_1, \ldots, Q_m), \quad T = \bar U + (1 + 1/m) B.}
#'
#' It is the S7 successor of the S4 `pool_sem()` method.
#'
#' @param object An [MDMediationFit] object. Anything else (a `mice::mira`,
#'   say) is forwarded to [mice::pool()].
#' @param ... Unused.
#' @return An [MDMediationResult] object.
#' @seealso [run()], [infer()]
#' @details
#' The returned tidy table also carries a per-coefficient Wald test
#' (`statistic`, `df`, `riv`, `fmi`, `p_value`) and, when `conf_int = TRUE` was
#' set in [set_md_mediation()], per-coefficient `conf_low` and `conf_high` at
#' `conf_level` on the same t reference; see [MDMediationResult] for the columns
#' and why they do not test or bound the indirect effect.
#'
#' For a model with a treatment-by-mediator interaction the table has seven more
#' rows, the effects of the four-way decomposition (VanderWeele, 2014): `cde`,
#' `int_ref`, `int_med`, `pie`, `nde`, `nie` and `total_effect`. Take the standard
#' error and the interval of the direct effect (`nde`) and the total effect from
#' them. `int_med`, `pie` and `nie` are products of coefficients, so their test and
#' interval are `NA`. For `nie` and `pie` use [infer()] with `treatment_level = 1` and
#' `0`, and for `int_med` use it with `effect = "int_med"`. The standard errors take the covariate means of
#' each completed dataset as known.
#' When rounding may have destroyed the standard errors of `int_ref`, `nde` and the total
#' effect, which can happen with a covariate far from 0 and its square, they are `NA`
#' with a warning of class `missingmed_lost_variance_warning`.
#'
#' @references Rubin, D. B. (1987). *Multiple Imputation for Nonresponse in
#'   Surveys*. Wiley.
#'
#'   Barnard, J., & Rubin, D. B. (1999). Small-sample degrees of freedom with
#'   multiple imputation. *Biometrika*, 86(4), 948--955.
#'
#'   VanderWeele, T. J. (2014). A unification of mediation and interaction: a
#'   4-way decomposition. *Epidemiology*, 25(5), 749--761.
#' @examples
#' set.seed(1)
#' n <- 150
#' d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
#' d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(n)
#' d$Y <- 0.3 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
#' d$M[sample(n, 25)] <- NA
#' imp <- mice::mice(d, m = 3, method = "norm", printFlag = FALSE, seed = 1)
#' md <- set_md_mediation(imp, Y ~ X + M + C, M ~ X + C, conf_int = TRUE,
#'   treatment = "X", mediator = "M"
#' )
#' res <- pool(run(md))
#' res
#' # Per-coefficient table, with Rubin's df and conf_low/conf_high
#' res@tidy_table[, c("term", "estimate", "std_error", "df", "conf_low", "conf_high")]
#' @export
#' @name pool
pool <- S7::new_generic("pool", "object")

# Anything that is not a missingmed fit (a mice::mira, for one) goes to
# mice::pool, so attaching missingmed does not break the standard mice workflow.
S7::method(pool, S7::class_any) <- function(object, ...) {
  # Neither is a mice input, and mice::pool() fails on both with an error about
  # columns or lists that does not say what was expected.
  if (is.null(object) || is.data.frame(object)) {
    stop("`pool()` takes the MDMediationFit returned by `run()` (or a ",
      "mice::mira, which it passes to mice::pool()), not ",
      if (is.null(object)) "NULL" else "a data.frame", ".",
      call. = FALSE
    )
  }
  mice::pool(object, ...)
}

S7::method(pool, MDMediationData) <- function(object, ...) {
  stop("`pool()` takes a fitted object. Call `run()` on this data first.",
    call. = FALSE
  )
}

S7::method(pool, MDMediationResult) <- function(object, ...) {
  stop("This object is already pooled. Pass it to `infer()`.", call. = FALSE)
}

S7::method(pool, MDMediationFit) <- function(object, ...) {
  m <- object@m
  if (m < 1) stop("Nothing to pool: @m must be >= 1.", call. = FALSE)

  aligned <- .align_imputations(object@per_imputation)
  est_list <- lapply(aligned, `[[`, "est")
  vcov_list <- lapply(aligned, `[[`, "vcov")
  nms <- names(est_list[[1]])

  # Stack estimates: m x p (one row per imputation)
  Qmat <- do.call(rbind, est_list)
  colnames(Qmat) <- nms
  Qbar <- colMeans(Qmat)
  names(Qbar) <- nms

  # Rubin's variance decomposition
  Ubar <- Reduce(`+`, vcov_list) / m # within-imputation
  if (m > 1) {
    B <- stats::cov(Qmat) # between-imputation
  } else {
    B <- matrix(0, length(nms), length(nms))
  }
  dimnames(B) <- list(nms, nms)
  Tmat <- Ubar + (1 + 1 / m) * B # total
  dimnames(Tmat) <- list(nms, nms)

  # Build the pooled MediationData by copy-modifying a per-imputation template.
  # The path properties go in with one props<- call, because S7 validates after
  # every @<- and medfit::InteractionMediationData ties them together
  # (int_med == interaction * a_path, ...): setting a_path alone leaves a
  # half-updated object that fails validation (#20).
  pooled <- object@per_imputation[[1]]
  new_props <- list(
    a_path = unname(Qbar[["a"]]),
    b_path = unname(Qbar[["b"]]),
    c_prime = unname(Qbar[["c_prime"]])
  )
  if (S7::S7_inherits(pooled, medfit::InteractionMediationData)) {
    new_props <- c(new_props, .pool_interaction_effects(object, Qbar))
    # Without @data medfit cannot rebuild the variances of int_ref, nde and te.
    fx <- .pool_effect_rows(object@per_imputation, aligned, new_props, Ubar, B)
    if (!is.null(fx)) {
      Qbar <- c(Qbar, fx$est)
      nms <- names(Qbar)
      Ubar <- fx$within
      B <- fx$between
      Tmat <- Ubar + (1 + 1 / m) * B
    }
  }
  S7::props(pooled) <- c(list(estimates = Qbar, vcov = Tmat), new_props)
  # Everything not overwritten above is still imputation 1's. Carrying one
  # imputation's completed data and residual SDs on an object labeled "pooled"
  # invites them to be read as pooled quantities, which they are not: with m = 3
  # here, sigma_m differed by 2% across imputations. There is no single completed
  # dataset for a pooled fit, and this package does not claim to pool nuisance
  # parameters (averaging sigma-hat is not pooling sigma-hat-squared, and neither
  # is the Rubin estimate), so carry nothing rather than something misread.
  # NULL, not NA: medfit's validator does an unguarded `sigma_m < 0`, and its
  # data/n_obs consistency check forbids a zero-row frame.
  pooled@data <- NULL
  pooled@sigma_m <- NULL
  pooled@sigma_y <- NULL
  # medfit after 0.26.0 also records how each regression was fitted (weights,
  # offset, rows, terms). That describes one fit to one dataset: its row positions
  # point into the data removed above, and with m > 1 a poly() basis differs
  # across imputations. The IPW fit (m = 1) is cleared too; its weights stay on
  # the MDMediationFit. NULL is medfit's "not recorded". Older versions have no
  # such property.
  if (S7::prop_exists(pooled, "equations")) pooled@equations <- NULL
  # So are the residual variances that medfit 0.32.0 records of a lavaan fit.
  if (S7::prop_exists(pooled, "residual_params")) pooled@residual_params <- NULL
  # The family of a negative binomial outcome holds the dispersion of one fit.
  for (nm in intersect(c("family_m", "family_y"), S7::prop_names(pooled))) {
    # Its name shows the dispersion rounded, and its variance function has all digits.
    fams <- lapply(object@per_imputation, function(x) {
      f <- S7::prop(x, nm)
      list(f$family, if (is.function(f$variance)) f$variance(1))
    })
    if (length(unique(fams)) > 1L) S7::prop(pooled, nm) <- NULL
  }
  # @n_obs is deliberately NOT blanked. mice::complete() returns full-n frames,
  # so it is normally identical across imputations. It can differ when a term is
  # undefined for some imputed values (log(C) with C < 0): the value kept is then
  # imputation 1's, and .dfcom() uses it for the complete-data df.
  pooled@converged <- all(vapply(
    object@per_imputation, function(x) isTRUE(x@converged), logical(1)
  ))

  # Pooled tidy table (diagonal variance components, Rubin)
  tidy_table <- data.frame(
    term = nms,
    estimate = unname(Qbar),
    std_error = sqrt(diag(Tmat)),
    var_w = diag(Ubar),
    var_b = diag(B),
    var_tot = diag(Tmat),
    row.names = NULL,
    stringsAsFactors = FALSE
  )
  outcome_link <- .yreg_link(object@source)
  fit <- object@per_imputation[[1]]
  dfcom <- .dfcom(fit, outcome_link,
    if (S7::prop_exists(object, "df_residual")) object@df_residual)
  tidy_table <- cbind(tidy_table, .pool_wald(tidy_table, m = m, fit = fit, dfcom = dfcom,
    variances = .variance_labels(object@source)))
  if (isTRUE(object@conf_int)) {
    tidy_table <- .pool_conf_int(tidy_table, object@conf_level, .has_xm(pooled))
  }

  MDMediationResult(
    pooled = pooled,
    tidy_table = tidy_table,
    cov_total = Tmat,
    cov_between = B,
    cov_within = Ubar,
    m = m,
    engine = unname(object@engine),
    conf_int = object@conf_int,
    conf_level = object@conf_level,
    outcome_link = outcome_link,
    dfcom_y = dfcom[["y"]]
  )
}

# Per-imputation estimates and vcov, in imputation 1's coefficient order.
# Pooling stacks them by position, so an imputation whose coefficients come in
# another order would be averaged term against the wrong term without any
# error; it is reordered by name, and so is its covariance matrix. One with a different set of coefficients
# cannot be pooled at all.
.align_imputations <- function(fits) {
  nms <- names(fits[[1]]@estimates)
  lapply(seq_along(fits), function(i) {
    e <- fits[[i]]@estimates
    v <- fits[[i]]@vcov
    same <- identical(names(e), nms)
    # Without any names the covariance matrix is in the order of the estimates.
    if (same && is.null(rownames(v)) && is.null(colnames(v))) dimnames(v) <- list(nms, nms)
    if (same && identical(unname(dimnames(v)), list(nms, nms))) {
      return(list(est = e, vcov = v))
    }
    if (length(e) != length(nms) || !setequal(names(e), nms)) {
      only <- function(x, y) paste(setdiff(x, y), collapse = ", ")
      stop("Cannot pool: imputation ", i, " estimates different coefficients ",
        "from imputation 1 (only in imputation 1: ", only(nms, names(e)),
        "; only in imputation ", i, ": ", only(names(e), nms), "). This ",
        "happens when a factor level or a term is absent from one completed ",
        "dataset.",
        call. = FALSE
      )
    }
    # A repeated name (one lavaan label on two paths) cannot be matched either.
    if (anyDuplicated(nms) || !setequal(rownames(v), nms) || !setequal(colnames(v), nms)) {
      stop("Cannot pool: the covariance matrix of imputation ", i, " has no ",
        "matching names, so its rows and columns cannot be put in the order of ",
        "the coefficients.",
        call. = FALSE
      )
    }
    list(est = e[nms], vcov = v[nms, nms, drop = FALSE])
  })
}

# Four-way decomposition (VanderWeele 2014) for a pooled X:M fit, in the form
# medfit's InteractionMediationData validator checks. Every component is
# recomputed from one pooled reference profile, so the identities (pie = a b,
# int_med = theta3 a, nde = cde + int_ref, ...) hold exactly and no component
# mixes quantities from different imputations:
#
# * the path coefficients a, b, c_prime and theta3 are the Rubin estimates;
# * m_star, the mediator level at which the CDE is evaluated, must be the same
#   in every imputation (it is a fixed choice, medfit's default 0);
# * m_ref = b0 + sum_k beta_k * mean(C_k), the mediator's expected value at
#   the reference treatment level with covariates at their means, depends on
#   each completed dataset when a covariate is imputed. It is pooled as the
#   mean of the per-imputation values (read back from medfit's own int_ref;
#   see .interaction_m_ref()), and int_ref = theta3 (m_ref - m_star) uses the
#   pooled theta3.
.pool_interaction_effects <- function(object, Qbar) {
  fits <- object@per_imputation
  a <- unname(Qbar[["a"]])
  b <- unname(Qbar[["b"]])
  c_prime <- unname(Qbar[["c_prime"]])
  theta3 <- unname(Qbar[["theta3"]])
  m_stars <- vapply(fits, function(x) x@m_star, numeric(1))
  if (any(abs(m_stars - m_stars[[1]]) > 1e-12)) {
    stop("The imputations were fitted at different mediator reference levels ",
      "(m_star: ", paste(unique(signif(m_stars, 6)), collapse = ", "), "), so ",
      "their interaction decompositions cannot be pooled.", call. = FALSE)
  }
  m_star <- m_stars[[1]]
  m_ref <- mean(vapply(fits, .interaction_m_ref, numeric(1)))
  cde <- c_prime + theta3 * m_star
  int_ref <- theta3 * (m_ref - m_star)
  int_med <- theta3 * a
  pie <- a * b
  list(
    interaction = theta3, cde = cde, int_ref = int_ref, int_med = int_med,
    pie = pie, nde = cde + int_ref, nie = int_med + pie,
    total_effect = cde + int_ref + int_med + pie
  )
}

# m_ref for one per-imputation InteractionMediationData: the mediator's
# expected value at the reference treatment level with covariates at their
# means. medfit defines int_ref = theta3 (m_ref - m_star), so m_ref is read
# back from medfit's own int_ref, which works whatever medfit version computed
# it. Only an exactly zero theta3 hides m_ref; then it is rebuilt from the
# m_-prefixed estimates and the covariate means (medfit >= 0.4.0) and mean
# offset (>= 0.27.0) stored on @data, and int_ref is 0 in that imputation either way.
.interaction_m_ref <- function(fit) {
  if (fit@interaction != 0) {
    return(fit@m_star + fit@int_ref / fit@interaction)
  }
  est <- fit@estimates
  m_terms <- sub("^m_", "", grep("^m_", names(est), value = TRUE))
  covs <- setdiff(m_terms, c("(Intercept)", fit@treatment))
  cbar <- attr(fit@data, "medfit_covariate_means")
  if (length(covs) > 0L && !all(covs %in% names(cbar))) {
    stop("Cannot pool the interaction decomposition: an imputation has an ",
      "interaction estimate of exactly 0, and its fit does not carry the ",
      "covariate means needed to recover the mediator's reference value. ",
      "Update medfit (>= 0.4.0).", call. = FALSE)
  }
  m_ref <- if ("b0" %in% names(est)) est[["b0"]] else 0
  offset <- attr(fit@data, "medfit_mean_offset")
  if (!is.null(offset)) m_ref <- m_ref + offset
  for (v in covs) m_ref <- m_ref + est[[paste0("m_", v)]] * cbar[[v]]
  unname(m_ref)
}

# The seven effects of an X:M fit, in the order medfit lists them. medfit reads
# them from the rows of @estimates and @vcov when all seven are there.
.effect_rows <- c("cde", "int_ref", "int_med", "pie", "nde", "nie", "total_effect")

# Those that are products of coefficients: the indirect effect and its parts. A
# Wald test or interval is not valid for a product, so the table leaves them NA.
.product_rows <- c("int_med", "pie", "nie")

# The seven effects as extra rows: their estimates, and the within- and
# between-imputation covariance `U` and `B` of the coefficients enlarged by them.
#
# m_ref is one more quantity to pool: in imputation i it is w_i' q_i (plus the
# mean of an offset), with w_i = 1 on b0 and the mean of each covariate on its
# coefficient. Rubin's rules on (q, m_ref) keep the between-imputation variance
# of m_ref, which differs between completed datasets when a covariate is imputed,
# and its covariance with the coefficients. The delta method then gives the
# effects. Averaging the covariate means instead loses both. As in medfit, the
# covariate means of a completed dataset count as known.
#
# `props` holds the pooled paths and effects that go on the object. NULL (no
# rows) for regmedint, which pools its own rows, and, with a warning, when an
# imputation does not carry its covariate means.
.pool_effect_rows <- function(fits, aligned, props, U, B) {
  nms <- colnames(U)
  if (any(.effect_rows %in% nms)) return(NULL)
  weights <- lapply(fits, .m_ref_weights, nms = nms)
  if (any(vapply(weights, is.null, logical(1)))) {
    warning("An imputation does not carry its covariate means, so the pooled result has no ",
      "rows for the direct and total effects. Do not use the standard errors that ",
      "medfit gives for them.", call. = FALSE)
    return(NULL)
  }

  m <- length(fits)
  Q <- cbind(
    do.call(rbind, lapply(aligned, `[[`, "est")),
    vapply(fits, .interaction_m_ref, numeric(1))
  )
  within <- Reduce(`+`, Map(function(fit, x, w) {
    v <- .m_ref_cov(fit, x$vcov, w)
    rbind(cbind(x$vcov, v[nms]), c(v[nms], v[["m_ref"]]))
  }, fits, aligned, weights)) / m
  k <- length(nms) + 1L # the row of m_ref
  # A term that could not be estimated has NA in U as well: nothing was lost there.
  lost <- is.na(within[k, k]) && !anyNA(U)
  if (lost) {
    within[k, ] <- within[, k] <- 0
    warning(structure(class = c("missingmed_lost_variance_warning", "warning", "condition"), list(
      message = paste0("The standard errors of int_ref, nde and total_effect are NA, because rounding ",
        "may have destroyed them. Center the covariates that are far from 0, such as a calendar year or ",
        "a day number, before you square or multiply them, and fit again. For method = \"ipw\" with ",
        "medfit before 0.30.0, updating medfit and fitting again also helps."), call = NULL)))
  }
  between <- if (m > 1) stats::cov(Q) else 0 * within

  m_star <- fits[[1]]@m_star
  gradient <- function(...) {
    g <- c(...)
    replace(numeric(k), match(names(g), nms), g)
  }
  cde <- gradient(c_prime = 1, theta3 = m_star)
  int_ref <- replace(gradient(theta3 = mean(Q[, k]) - m_star), k, props$interaction)
  int_med <- gradient(theta3 = props$a_path, a = props$interaction)
  pie <- gradient(b = props$a_path, a = props$b_path)
  jac <- rbind(
    diag(k)[-k, ], cde, int_ref, int_med, pie,
    cde + int_ref, int_med + pie, cde + int_ref + int_med + pie
  )
  rows <- c(nms, .effect_rows)
  enlarge <- function(S, coefs) {
    V <- jac %*% unname(S) %*% t(jac)
    if (lost) V[jac[, k] != 0, ] <- V[, jac[, k] != 0] <- NA_real_
    dimnames(V) <- list(rows, rows)
    V[nms, nms] <- coefs # unchanged to the last bit
    V
  }
  list(
    est = unlist(props[.effect_rows]), within = enlarge(within, U), between = enlarge(between, B)
  )
}

# Weights of the mediator's reference mean on the estimates `nms` of one fit, or
# NULL when the fit does not carry its covariate means.
.m_ref_weights <- function(fit, nms) {
  covs <- setdiff(
    sub("^m_", "", grep("^m_", nms, value = TRUE)), c("(Intercept)", fit@treatment)
  )
  cbar <- attr(fit@data, "medfit_covariate_means")
  if (!all(covs %in% names(cbar))) return(NULL)
  w <- stats::setNames(numeric(length(nms)), nms)
  if ("b0" %in% nms) w[["b0"]] <- 1
  w[paste0("m_", covs, recycle0 = TRUE)] <- cbar[covs]
  w
}

# Covariance of the reference mean w'q of one fit with its estimates q, and its
# variance (the element "m_ref").
#
# w'Vw is a small difference of huge terms when a covariate is far from 0 for its
# spread and its square is in the model too, such as a raw day number. `loss` is the
# largest value that w'Vw could have, over the value it has: about 16 - log10(loss)
# digits are right. A negative variance in V means that V itself is lost. When too
# few digits are right, the numbers come from the rows of the mediator model instead
# (.m_ref_cov_rows()). If those cannot be used and nothing reliable is left, all are NA.
.m_ref_cov <- function(fit, V, w) {
  cov <- stats::setNames(drop(V %*% w), colnames(V))
  v <- sum(w * cov)
  out <- c(cov, m_ref = v)
  used <- diag(V)[w != 0]
  if (anyNA(out) || all(used == 0)) return(out)
  largest <- sum(abs(w[w != 0]) * sqrt(pmax(used, 0)))^2
  loss <- if (any(used < 0)) -Inf else largest / v
  if (loss > 0 && loss < 1e6) return(out)
  exact <- .m_ref_cov_rows(fit, V, w)
  # NA: the rows are those of the fit, but its variances are not theirs, so V is lost
  refused <- identical(exact, NA)
  if (!is.null(exact) && !refused) return(exact)
  unusable <- refused || loss < 0 || loss > 1e10
  if (unusable && identical(fit@source_package, "lavaan") && all(used >= 0)) {
    # A constraint can make the variance 0, and w'Vw is then rounding error of either
    # sign. What matters is whether that error is small in the direct effect,
    # c_prime + theta3 * m_ref, next to the variance from the paths.
    out[["m_ref"]] <- max(v, 0)
    t3 <- fit@interaction^2
    unusable <- 1e-14 * largest * t3 > 1e-4 * (V["c_prime", "c_prime"] + t3 * V["a", "a"])
  }
  if (unusable) out[] <- NA_real_
  out
}

# The same from the rows of the mediator regression, which medfit keeps with @data.
# The covariates are shifted to their reference values, so the intercept of the
# shifted model is the reference mean, and its variance is not a difference. NULL
# when the rows do not give the coefficients of the fit, and NA when they do but give
# another variance of `a` (never for lavaan, whose variances are defined differently).
.m_ref_cov_rows <- function(fit, V, w) {
  data <- fit@data
  covs <- attr(data, "medfit_covariate_rows")
  x <- data[[fit@treatment]]
  y <- data[[fit@mediator]]
  nms <- c("b0", paste0("m_", c(fit@treatment, colnames(covs))))
  if (is.null(covs) || !is.numeric(x) || !is.numeric(y) || nrow(covs) != length(y) ||
    !all(nms %in% names(w)) || !all(names(w)[w != 0] %in% nms)) {
    return(NULL)
  }
  wt <- attr(data, "medfit_weights")
  if (is.null(wt)) wt <- rep(1, length(y))
  offset <- attr(data, "medfit_offset_rows")
  if (!is.null(offset)) y <- y - offset
  Z <- cbind(1, x, sweep(covs, 2, w[nms[-(1:2)]]))
  used <- wt > 0
  if (anyNA(Z) || anyNA(y) || anyNA(wt)) return(NULL)
  Z <- sqrt(wt[used]) * Z[used, , drop = FALSE]
  y <- sqrt(wt[used]) * y[used]
  size <- sqrt(colSums(Z^2))
  # the stored rows of a treatment-by-covariate term are those without treatment, all 0
  if (any(size == 0)) return(NULL)
  qz <- qr(sweep(Z, 2, size, "/"), tol = 1e-12)
  if (qz$rank < ncol(Z) || nrow(Z) <= ncol(Z)) return(NULL)
  # rows: coefficients of the shifted model; columns: observations. qr() moves
  # columns only when the rank is deficient.
  P <- backsolve(qr.R(qz), t(qr.Q(qz))) / size
  beta <- drop(P %*% y)
  e <- qr.resid(qz, y)
  candidates <- list(
    model = tcrossprod(P) * sum(e^2) / (nrow(Z) - ncol(Z)),
    sandwich = tcrossprod(P * rep(e / (1 - rowSums(qr.Q(qz)^2)), each = nrow(P)))
  )
  lavaan <- identical(fit@source_package, "lavaan")
  if (!isTRUE(abs(beta[[2]] - fit@a_path) <= 1e-3 * sqrt(candidates$model[2, 2]))) return(NULL)
  # Which of the two did the fit use? With medfit before 0.30.0 its sandwich can have
  # lost some digits, so the nearest one counts when it is within 1%.
  off <- vapply(candidates, function(S) abs(S[2, 2] / V["a", "a"] - 1), numeric(1))
  # a row with leverage 1, such as a factor level seen once, has no sandwich: 0/0
  off[is.na(off)] <- Inf
  if (!isTRUE(min(off) <= if (lavaan) 1e-5 else 0.01)) return(if (lavaan) NULL else NA)
  S <- candidates[[which.min(off)]]
  # Not an exact match, and the other type is as good: it must give the same answer.
  other <- candidates[[which.max(off)]]
  if (min(off) > 1e-5 && max(off) <= 0.01 && abs(other[1, 1] / S[1, 1] - 1) > 0.01) return(NA)
  # Separate regressions: no covariance with the outcome model. The intercept of the
  # fit is m_ref - sum(w * slopes).
  cov <- stats::setNames(numeric(length(w)), names(w))
  cov[nms[-1]] <- S[1, -1]
  cov[["a"]] <- S[1, 2]
  cov[["b0"]] <- S[1, 1] - sum(w[nms[-(1:2)]] * S[1, -(1:2)])
  if ("m_(Intercept)" %in% names(w)) cov[["m_(Intercept)"]] <- cov[["b0"]]
  c(cov, m_ref = S[1, 1])
}

# Per-coefficient interval at `level` on the Rubin t reference already in the
# table (qt() with df = Inf is the normal quantile). Like the Wald columns,
# these bound single coefficients, not the indirect effect: use infer().
# `products` says that the table has the rows of an X:M fit (.product_rows).
.pool_conf_int <- function(tidy_table, level, products = FALSE) {
  q <- stats::qt(1 - (1 - level) / 2, tidy_table$df)
  tidy_table$conf_low <- tidy_table$estimate - q * tidy_table$std_error
  tidy_table$conf_high <- tidy_table$estimate + q * tidy_table$std_error
  if (products) tidy_table[tidy_table$term %in% .product_rows, c("conf_low", "conf_high")] <- NA_real_
  tidy_table
}

# Barnard & Rubin (1999) degrees of freedom for m > 1; `lambda` is the share of
# the total variance that comes from the imputations.
.rubin_df <- function(lambda, m, dfcom) {
  tmp <- (1 - lambda) * (1 + dfcom) * dfcom
  ifelse(is.infinite(dfcom), (m - 1) / lambda^2,
    (m - 1) * tmp / ((dfcom + 3) * (m - 1) + lambda^2 * tmp)
  )
}

# Link of the outcome model of engine = "regmedint": that of `yreg` in
# `engine_args`, which overrides `family_y`, else that of `family_y` (nonlinear
# with X:M when `interaction = TRUE` in `engine_args` adds the term). "identity"
# for other engines, whose fits carry their family and whose X:M models are
# Gaussian.
.yreg_link <- function(source) {
  if (!S7::S7_inherits(source, MDMediationData) || !identical(unname(source@engine), "regmedint")) {
    return("identity")
  }
  yreg <- .fit_engine_args(source@fit_args)$yreg
  if (is.null(yreg)) {
    fam <- source@family_y
    # medfit also takes the name of a family.
    if (is.character(fam)) fam <- get(fam, envir = asNamespace("stats"), mode = "function")()
    return(if (inherits(fam, "family")) fam$link else "identity")
  }
  switch(yreg, linear = "identity", logistic = "logit", "log")
}

# The complete-data df of the mediator and outcome models: the rows that count
# minus the coefficients that the model estimated, or Inf for a binomial or
# poisson model. An aliased coefficient is NA and takes no df. Which one is
# aliased can differ between imputations, so `fit` is one fit, not the pooled one.
# `own` is what run() recorded with .df_own_rows().
.dfcom <- function(fit, outcome_link = "identity", own = NULL) {
  if (identical(fit@source_package, "lavaan")) return(c(m = Inf, y = Inf)) # z-tests
  est <- fit@estimates
  one <- function(model, family) {
    fam <- if (is.null(family)) "gaussian" else family$family
    if (fam %in% c("binomial", "poisson")) return(Inf)
    own[[model]] %||% (fit@n_obs - sum(startsWith(names(est), paste0(model, "_")) & !is.na(est)))
  }
  # medfit::InteractionMediationData has no family properties, so a missing
  # property reads as gaussian. The outcome model of an X:M fit can still be
  # nonlinear through regmedint's `yreg`, which `outcome_link` reports.
  family_of <- function(nm) if (nm %in% S7::prop_names(fit)) S7::prop(fit, nm)
  c(m = one("m", family_of("family_m")),
    y = if (outcome_link == "identity") one("y", family_of("family_y")) else Inf)
}

# The residual df of both models if the number of rows of the fit does not give
# them: some prior weights are zero, which glm() does not count, a weight or an offset
# is missing, or a term such as log(C) is undefined in some rows, which one model can
# drop and the other keep. NULL otherwise. What a fit records of its rows and weights
# depends on the version of medfit, so this fits `d`, the first dataset that was
# fitted, again with glm(), on the rows that medfit::fit_mediation() selects. run()
# calls it, because a formula can name values that change before pool().
.df_own_rows <- function(source, d, weights = NULL) {
  if (!identical(unname(source@engine), "glm")) return(NULL)
  args <- source@fit_args
  # As in the call to fit_mediation(): `wei` is its `weights`, but `sub` goes on to glm().
  own <- names(formals(fit_mediation))
  own <- own[seq_len(match("...", own, nomatch = length(own) + 1L) - 1L)]
  nms <- own[pmatch(as.character(names(args)), own, duplicates.ok = TRUE)]
  w <- weights
  if (any(nms %in% "weights")) w <- args[nms %in% "weights"][[1L]]
  dots <- args[is.na(nms)]
  formulas <- lapply(list(m = source@formula_m, y = source@formula_y), .expand_dot, source@original_data)
  tryCatch({
    rows <- stats::setNames(seq_len(nrow(d)), rownames(d))
    if (!is.null(dots[["subset"]])) rows <- rows[dots[["subset"]]]
    dots[["subset"]] <- NULL
    rows <- unname(rows[!is.na(rows)])
    rows <- rows[stats::complete.cases(d[rows, intersect(.model_vars(source), names(d)), drop = FALSE])]
    # An abbreviated `subset`, such as `sub`, is glm()'s own: not all versions of medfit count it.
    own_subset <- .full_glm_args(as.character(names(dots))) %in% "subset"
    plain_w <- is.null(w) || (is.numeric(w) && !anyNA(w[rows]) && !any(w[rows] %in% 0))
    counted <- !any(own_subset) && plain_w
    if (counted && !anyNA(dots[["offset"]][rows]) &&
      all(unlist(lapply(formulas, .defined_rows, d[rows, , drop = FALSE])))) {
      return(NULL)
    }
    for (one in c("offset", "etastart", "mustart")) {
      if (!is.null(dots[[one]])) dots[[one]] <- dots[[one]][rows]
    }
    df <- function(formula, family) {
      call <- list(formula, data = d[rows, , drop = FALSE], family = family)
      call$weights <- w[rows]
      # `dots` can hold starting values that fit only one of the models.
      tryCatch(suppressWarnings(do.call(stats::glm, c(call, dots)))$df.residual, error = function(e) NULL)
    }
    list(m = df(formulas$m, source@family_m), y = df(formulas$y, source@family_y))
  }, error = function(e) NULL)
}

# The rows of `d` in which every term of the formula is defined.
.defined_rows <- function(formula, d) {
  mf <- suppressWarnings(stats::model.frame(formula, d, na.action = stats::na.pass))
  unname(stats::complete.cases(mf))
}

# The labels that a lavaan model gives to variances, such as v in `M ~~ v*M`.
.variance_labels <- function(source) {
  if (!S7::S7_inherits(source, MDMediationData) || !length(source@model)) return(character())
  pt <- lavaan::lavaanify(source@model)
  setdiff(pt$label[pt$op == "~~" & pt$lhs == pt$rhs], "")
}

# Per-term Rubin inference for the pooled tidy table: statistic, df, riv, fmi,
# p_value (docs/specs/SPEC-pooled-inference-columns-2026-09-23.md).
#
# df is Barnard & Rubin (1999), written as mice:::barnard.rubin() writes it (no
# Inf/Inf when B = 0). The complete-data df is per model: n_obs minus that
# model's coefficient count, read off the m_* / y_* prefixes of the estimates,
# which include the intercept. A binomial or poisson model has dfcom = Inf,
# since summary.glm() uses z-tests there; with Inf, df reduces to Rubin (1987).
# The alias rows a, b and c_prime take their source model's dfcom, so each
# equals its m_X / y_M / y_X row; so do an X:M fit's theta3 (y_X:M) and b0
# (m_(Intercept)). At m = 1 there is no between-imputation
# variance to learn from: riv = fmi = 0 and df = dfcom, the single-fit Wald test.
#
# These are per-path Wald quantities, not a test of the indirect effect.
#
# `outcome_link` is .yreg_link(): regmedint's nonlinear outcome models use
# z-tests too. The effect rows of an X:M fit (cde, nde, ...) keep the smaller of
# the two complete-data df, the conservative choice, and those that are products
# of coefficients (.product_rows) have no test. A row without variance, such as
# int_ref in a mediator model without intercept and covariates, has only its
# estimate.
.pool_wald <- function(tidy_table, m, fit, dfcom = .dfcom(fit), variances = character()) {
  term <- tidy_table$term
  dfcom_m <- dfcom[["m"]]
  dfcom_y <- dfcom[["y"]]
  # Terms outside both models' prefixes and the three aliases get the smaller
  # complete-data df, the conservative choice.
  lav <- identical(fit@source_package, "lavaan")
  dfcom <- ifelse(startsWith(term, "m_") | term %in% c("a", "b0"), dfcom_m,
    ifelse(startsWith(term, "y_") | term %in% c("b", "c_prime", "theta3"), dfcom_y,
      min(dfcom_m, dfcom_y)
    )
  )

  # lavaan names its parameters (M~C, Y~~Y, user labels), so the m_/y_ prefix
  # rule does not apply. Its tests are z-tests: the complete-data df is Inf.
  if (lav) dfcom <- rep(Inf, length(term))

  statistic <- tidy_table$estimate / tidy_table$std_error
  if (m == 1) {
    riv <- fmi <- rep(0, length(term))
    df <- dfcom
  } else {
    riv <- (1 + 1 / m) * tidy_table$var_b / tidy_table$var_w
    lambda <- (1 + 1 / m) * tidy_table$var_b / tidy_table$var_tot
    df <- .rubin_df(lambda, m, dfcom)
    fmi <- (riv + 2 / (df + 3)) / (riv + 1)
  }
  p_value <- ifelse(is.infinite(df), 2 * stats::pnorm(-abs(statistic)),
    2 * stats::pt(-abs(statistic), df)
  )
  # A variance (`M~~M`: both sides the same variable) is tested against a
  # boundary null (variance = 0), where a Wald z-test is not valid: keep the
  # estimate and SE, leave the test NA. A covariance between two different
  # variables (`Y~~Y2`) has an interior null, so its test is kept. `variances`
  # holds the labels that the user gave to variances.
  if (lav) {
    sides <- strsplit(term, "~~", fixed = TRUE)
    vv <- vapply(sides, function(p) length(p) == 2L && identical(p[1L], p[2L]),
      logical(1)) | term %in% variances
    statistic[vv] <- NA_real_
    p_value[vv] <- NA_real_
  }
  out <- data.frame(statistic = statistic, df = df, riv = riv, fmi = fmi, p_value = p_value)
  if (.has_xm(fit)) out[term %in% .product_rows, c("statistic", "p_value")] <- NA_real_
  out[tidy_table$var_tot %in% 0, ] <- NA_real_
  out
}
