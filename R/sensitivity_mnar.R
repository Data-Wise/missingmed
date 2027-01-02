#' MNAR sensitivity analysis by delta-adjusted imputation
#'
#' Re-imputes the data across a grid of delta values and re-runs the mediation
#' pipeline at each rung, producing a **sensitivity curve** for the indirect
#' effect. It is not an estimator: MAR versus MNAR is not testable from observed
#' data, so nothing here is identified. A rung answers "if the unobserved values
#' of `target` sit delta units away from what MAR imputation implies, the
#' indirect effect is X".
#'
#' @section Method:
#' Delta-adjusted imputation in the pattern-mixture sense (van Buuren, *FIMD*
#' §9.2; Leacy et al. 2017). For a continuous target the canonical procedure
#' imputes under MAR and then adds the constant to the imputed values (Hayati
#' Rezvan et al. 2018). How the delta enters depends on the target's imputation
#' method:
#'
#' * `"norm"` with a `ums` string: delegated to `mice`'s NARFCS method
#'   `mnar.norm` (Tompsett et al. 2018; Moreno-Betancur, van Buuren & White
#'   2020), delta in raw units. A numeric `delta` on a `norm` target uses the
#'   `post` shift below -- for a constant delta the two give identical draws.
#' * `"logreg"` (a binary target): delegated to `mnar.logreg`, which offsets
#'   the imputation model's linear predictor -- delta on the **log-odds** scale.
#'   For a 0/1 or logical target a positive delta makes 1 or `TRUE` more likely, and for a factor
#'   its second level. An unordered factor whose levels are not in alphabetical order is refused,
#'   because `mice` may apply delta to its first level.
#' * anything else continuous (`pmm`, `norm.nob`, `cart`, ...), and `norm` with
#'   a numeric `delta`: the drawn values are shifted through `mice`'s `post`
#'   argument, delta in raw units.
#'
#' A target that `mice()` left unimputed, computes from other variables (passive
#' imputation) or imputes in blocks with different methods is refused.
#'
#' Each rung re-imputes from the `mids` object's stored settings --
#' never from its recorded `call`, which does not resolve outside the function
#' that built it.
#'
#' @section The delta scale (read this before choosing a value):
#' `delta` is a **conditional** sensitivity parameter (CSP): a difference
#' conditional on all remaining variables and their missingness indicators.
#' The quantity an analyst can actually reason about -- "non-respondents average
#' delta units higher" -- is a **marginal** sensitivity parameter (MSP), and the
#' two are different numbers. Supplying an elicited MSP as if it were a CSP is
#' the standard failure mode of this method and can badly damage coverage
#' (Tompsett et al. 2018). This function therefore reports the **realized MSP**
#' at every rung; compare it against what you meant.
#'
#' @section Limitations:
#' * Only `method = "mi"`. IPW has no imputations to shift.
#' * A numeric 0/1 target whose imputations are themselves 0/1 (`pmm`, `cart`,
#'   `sample`, ...) is refused unless it is imputed by `logreg`: an added delta
#'   would turn its values into 1s and 2s. A normal-model (`norm*`) imputation
#'   of a 0/1 variable is continuous and is allowed; its delta is on the raw
#'   (probability) scale, so keep it small and check the realized `msp`.
#' * Categorical targets: binary via `logreg` only. Multinomial and ordinal
#'   targets (`polyreg`, `polr`, `lda`) are refused -- `mice` has no NARFCS
#'   method for them -- and so is `logreg.boot`, which has no counterpart.
#' * With `pmm` (mice's default), shifted values may fall outside the observed
#'   range that `pmm` otherwise guarantees. A message is emitted once.
#' * The curve assumes the supplied imputation model is compatible with the
#'   mediation model; missingmed cannot verify this.
#' * Imputations joined with `mice::rbind()`, such as one imputation per
#'   treatment arm, are refused. Their stored settings are those of the first
#'   part, so imputing again would lose the split and can give wrong results, also
#'   at `delta = 0`. A join with a data frame is refused too, and so is an object
#'   from `mice::mice.mids()` with `newdata` and `maxit = 0`, which `mice` joins in
#'   the same way. The join is not recognized when the joined object was the second
#'   argument of `mice::cbind()` or `mice::ibind()`, or was continued with
#'   `mice::mice.mids()`: do not use this function then.
#' * After `mice::filter()`, the rows that are left are imputed again on their
#'   own. The result at `delta = 0` can then differ from the main analysis.
#'
#' @param object An [MDMediationData] with `method = "mi"`.
#' @param delta Numeric vector (one rung per value, applied to `target`), or a
#'   data frame (one rung per row, one column per target variable). Supply
#'   either `delta` or `ums`, not both.
#' @param target Name of the variable to shift. Defaults to the mediator. Must
#'   be `NULL` when `delta` is a data frame.
#' @param type Inference per rung: `"mc"` (default) or `"mbco"`. `"mbco"` works
#'   for `engine = "glm"` and for `engine = "lavaan"` (maximum likelihood only,
#'   see [infer()]). If a refit does not converge at a rung, the sweep stops by
#'   default and the error names the rung and its delta (see `on_error`).
#'   `"mbco"` ignores robust standard errors, with one warning for the sweep.
#' @param seed Integer seed pinned across rungs. Defaults to the seed stored in
#'   the `mids` object, or `20260822L` when that is `NA`. A fractional value is
#'   truncated, as [set.seed()] does, and the result records the integer used.
#' @param level,n.mc,treatment_level Passed to [infer()] for `type = "mc"`.
#'   `treatment_level` is required when the outcome model has a
#'   treatment-by-mediator interaction and an error otherwise. For
#'   `type = "mbco"`, `level` sets the test size used to find the tipping point
#'   (p > 1 - `level` retains the null), and `n.mc` and `treatment_level` do not
#'   apply (a warning names them if supplied).
#' @param ariv For `type = "mbco"`: passed to [infer()] for every rung
#'   (`"fixed"`, the default, or `"own"`; see [mbco_d4()]). Ignored, with a
#'   warning, for `type = "mc"`.
#' @param draws For `type = "mc"`: passed to [infer()] for every rung (`"t"`, the
#'   default, or `"normal"`). Ignored, with a warning, for `type = "mbco"`.
#' @param on_error `r lifecycle::badge("experimental")` What to do when fitting
#'   or inference fails at a rung (a refit
#'   that did not converge, a non-finite likelihood). `"stop"` (default) aborts
#'   the sweep and the error names the rung and its delta. `"continue"` keeps
#'   the rungs that succeeded, records the message of each failed rung in
#'   `@failed` (and in a column `error` of [tidy()]), and warns once naming the
#'   failed rungs; a failed rung reads as `NA` in `tidy()` and in the tipping
#'   point, which is then reported as undetermined if a failed rung could change
#'   it. It is an error if every rung fails. Re-imputation errors and a
#'   non-finite shifted value always stop. Only errors are caught; warnings pass
#'   through.
#' @param ums Optional character vector for a **covariate-varying** delta, one
#'   rung per string, passed verbatim to `mice`'s NARFCS `ums` (e.g.
#'   `"1 + 0.5*C"`: the offset is 1 + 0.5 C per row). Each string needs exactly
#'   one intercept term. Only for a single target routed to `mnar.norm` or
#'   `mnar.logreg`. A `ums` grid has no numeric ordering, so `summary()` does
#'   not compute a tipping point for it.
#' @param ... `r lifecycle::badge("deprecated")` Extra arguments for the engine; set them with
#'   `fit_args` in [set_md_mediation()], which every refit here reads. They
#'   are still honored, with one warning, and may not repeat a name already in
#'   `fit_args`.
#'
#' @return An [MDSensitivityResult].
#' @seealso [infer()], [MDSensitivityResult]
#' @examples
#' \donttest{
#' set.seed(1)
#' n <- 150
#' d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
#' d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(n)
#' d$Y <- 0.3 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
#' d$M[sample(n, 25)] <- NA
#' imp <- mice::mice(d, m = 5, method = "norm", printFlag = FALSE, seed = 1)
#' md <- set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
#'   treatment = "X", mediator = "M"
#' )
#' # Shift the imputed mediator values by 0, 0.5 and 1 (on the mediator's
#' # scale) and recompute the Monte Carlo interval at each rung.
#' sens <- sensitivity_mnar(md, delta = c(0, 0.5, 1), n.mc = 1e3)
#' sens
#' }
#' @export
sensitivity_mnar <- function(object, delta, target = NULL,
                             type = c("mc", "mbco"), seed = NULL,
                             level = NULL, n.mc = 1e5,
                             ums = NULL, treatment_level = NULL,
                             ariv = c("fixed", "own"),
                             on_error = c("stop", "continue"), ...,
                             draws = c("t", "normal")) {
  if ("effect" %in% ...names() ||
    (S7::S7_inherits(object, MDMediationData) && "effect" %in% names(object@fit_args))) {
    stop("`sensitivity_mnar()` has no argument `effect`: it repeats the analysis of the indirect effect.",
      call. = FALSE)
  }
  on_error <- match.arg(on_error)
  # missing() is only reliable before an argument is reassigned. `level` is not
  # listed: under "mbco" it still sets the test size for the tipping point.
  supplied <- c(n.mc = !missing(n.mc),
    treatment_level = !missing(treatment_level), draws = !missing(draws),
    ariv = !missing(ariv))
  type <- match.arg(type)
  ariv <- match.arg(ariv)
  draws <- match.arg(draws)
  .warn_ignored(supplied, type)
  if (!S7::S7_inherits(object, MDMediationData)) {
    stop("`object` must be an MDMediationData (from set_md_mediation()).",
      call. = FALSE
    )
  }
  if (identical(unname(object@method), "ipw")) {
    stop("MNAR sensitivity analysis is not available for method = \"ipw\": ",
      "delta adjustment shifts imputed values, and IPW has none. A weighting ",
      "analogue would perturb the missingness model instead -- a different ",
      "method with a different sensitivity parameter, not implemented here.",
      call. = FALSE
    )
  }
  mids <- object@data
  if (!inherits(mids, "mids")) {
    stop("`object@data` must be a mice::mids object for MNAR sensitivity.",
      call. = FALSE
    )
  }
  if (identical(unname(object@engine), "lavaan")) {
    .check_lavaan_sensitivity(object, target, type, delta, ums, mids)
  }

  # Every route enters only inside the sampler: `post` runs per iteration, and
  # mnar.norm/mnar.logreg leave the fill-in draws unshifted too (verified,
  # mice 3.19.0). A maxit = 0 baseline (the standard "set up, then edit" idiom) has
  # fill-in draws but no chain, so every rung would silently return the
  # unshifted imputation and the sensitivity curve would be flat.
  if (isTRUE(mids$iteration == 0)) {
    stop("The supplied `mids` was built with maxit = 0, so there is no ",
      "imputation chain for the delta to enter and every rung would be ",
      "identical. Re-impute with maxit >= 1.",
      call. = FALSE
    )
  }
  if (.mnar_is_joined(mids)) {
    stop("The supplied `mids` was joined with mice::rbind(). ",
      "sensitivity_mnar() imputes again and cannot repeat the separate ",
      "imputations, so its results can be wrong, also at delta = 0. Impute all ",
      "rows in one mice() call, with an imputation model that allows for the ",
      "differences between the parts. If the outcome model has an X:M term and ",
      "the mediator has missing values, missingmed has no valid way yet; see ",
      "vignette(\"imputation\").",
      call. = FALSE
    )
  }

  level <- level %||% object@conf_level
  # Checked here because type = "mbco" never uses `level`, so a bad value would
  # otherwise surface only in the result validator, after every rung has run.
  if (!is.numeric(level) || length(level) != 1L || !is.finite(level) ||
    level <= 0 || level >= 1) {
    stop("`level` must be a single number strictly between 0 and 1.",
      call. = FALSE
    )
  }

  if (!is.null(ums)) {
    if (!missing(delta)) {
      stop("Supply `delta` or `ums`, not both.", call. = FALSE)
    }
    grid <- .mnar_ums_grid(ums, target, object)
  } else {
    if (missing(delta)) {
      stop("Supply `delta` or `ums`.", call. = FALSE)
    }
    grid <- .mnar_grid(delta, target, object)
  }
  targets <- names(grid)
  .mnar_check_targets(targets, mids)
  # tidy() appends these columns to the grid, so a target with one of these
  # names would have its delta column silently overwritten (review R2). Checked
  # after .mnar_check_targets() so a name that is not a column says so (C3).
  clash <- intersect(targets, .mnar_tidy_reserved)
  if (length(clash)) {
    stop("Target ", paste0("'", clash, "'", collapse = ", "), " shares a name ",
      "with a column tidy() adds to the sensitivity table (",
      paste(.mnar_tidy_reserved, collapse = ", "), "), which would overwrite ",
      "its delta values. Rename the variable before imputing.",
      call. = FALSE
    )
  }
  if (!is.null(ums) && .mnar_route(mids, targets, ums = TRUE) == "post") {
    stop("`ums` needs a target delegated to mice's NARFCS methods (mnar.norm ",
      "for 'norm', mnar.logreg for 'logreg'); '", targets, "' is imputed by '",
      unname(mids$method[[.mnar_block_of(mids, targets)]]), "', whose delta is ",
      "a post shift. Re-impute it with method 'norm', or use `delta`.",
      call. = FALSE
    )
  }

  seed_source <- "argument"
  if (is.null(seed)) {
    if (is.numeric(mids$seed) && length(mids$seed) == 1L && !is.na(mids$seed)) {
      seed <- mids$seed
      seed_source <- "mids"
    } else {
      seed <- 20260822L
      seed_source <- "default"
    }
  } else if (!is.numeric(seed) || length(seed) != 1L || !is.finite(seed) ||
    abs(seed) > .Machine$integer.max) {
    # mice() skips set.seed() for an NA seed, so NA_integer_ would leave every
    # rung on a fresh random stream and the curve would not reproduce; NA and
    # TRUE fail only in the result validator, after every rung has run; and an
    # out-of-range seed fails inside mice(), which the ums probe would report
    # as a problem with the ums string.
    stop("`seed` must be a single finite number in the integer range (it is ",
      "passed to set.seed() through mice() for every rung).",
      call. = FALSE
    )
  }
  # set.seed() truncates a fractional seed; record the integer actually used.
  seed <- as.integer(seed)

  meth <- unname(mids$method[vapply(targets, .mnar_block_of, character(1), mids = mids)])
  mechanism <- vapply(targets, .mnar_route, character(1),
    mids = mids, ums = !is.null(ums), USE.NAMES = FALSE
  )
  # An additive delta on a 0/1 target whose IMPUTATIONS are 0/1 (pmm, cart,
  # sample, ... draw observed values) turns them into 1s and 2s -- silently
  # analyzed under a gaussian mediator model, a late glm error under a binomial
  # one. The rule reads the support of the baseline imputations, not a method
  # list (GRILL D6): a normal-model imputation of a 0/1 variable is already
  # continuous, a documented practice (Wu, Jia & Enders 2015), and is allowed on
  # either route, so delta and ums treat it alike. The fix is logreg.
  for (k in which(mechanism != "mnar.logreg")) {
    obs <- mids$data[[targets[k]]]
    obs <- obs[!is.na(obs)]
    imputed <- unlist(mids$imp[[targets[k]]], use.names = FALSE)
    if (is.numeric(obs) && length(obs) && all(obs %in% c(0, 1)) &&
      length(imputed) && all(imputed %in% c(0, 1))) {
      stop("Target '", targets[k], "' is binary: its observed and imputed ",
        "values are all 0/1 (method '", meth[k], "'), so an added delta would ",
        "give values such as 1 or 2. Re-impute it with method = 'logreg': the ",
        "delta then offsets the imputation model's linear predictor on the ",
        "log-odds scale (mnar.logreg).",
        call. = FALSE
      )
    }
  }
  scales <- ifelse(mechanism == "mnar.logreg", "logodds", "raw")
  .mnar_check_levels(mids, targets[mechanism == "mnar.logreg"], object)
  for (v in targets[meth == "pmm"]) {
    message(
      "sensitivity_mnar(): target '", v, "' is imputed by 'pmm'. ",
      "The shift is applied to the imputed values, so they may fall outside ",
      "the observed range that pmm otherwise guarantees."
    )
  }

  if (!is.null(ums)) .mnar_probe_ums(mids, targets, ums, seed)

  # The stored `fit_args` reach every refit through `obj_i`; extra `...` are
  # folded in once here, so the deprecation is raised once, not once per rung.
  if (...length() > 0L) {
    if (identical(unname(object@engine), "lavaan")) {
      stop("`sensitivity_mnar()` takes no extra arguments for engine = ",
        "\"lavaan\"; set them with `fit_args` in set_md_mediation().",
        call. = FALSE
      )
    }
    object@fit_args <- .md_extra_args(object, list(...),
      caller = "sensitivity_mnar()")
  }
  rungs <- vector("list", nrow(grid))
  failed <- rep(NA_character_, nrow(grid))
  msp <- numeric(nrow(grid))
  few_warned <- FALSE
  robust_ignored <- FALSE
  for (i in seq_len(nrow(grid))) {
    imp_i <- .mnar_reimpute(mids, grid[i, , drop = FALSE], seed)
    .mnar_check_finite(imp_i, targets, i, grid[i, , drop = FALSE])
    # msp is reported for the first target only; a multi-target grid shifts
    # every named column, but the marginal summary tracks targets[1].
    msp[i] <- .mnar_realized_msp(imp_i, targets[1])
    obj_i <- object
    obj_i@data <- imp_i
    obj_i@mechanism <- "mnar"
    # Fitting and inference are the rung-specific failure points (a glm or lavaan
    # refit that did not converge, a non-finite likelihood). Re-imputation and
    # the finiteness check above are not caught: they fail every rung alike.
    # Only error conditions are caught, so warnings and interrupts pass through.
    res_i <- tryCatch(
      {
        fit_i <- run(obj_i)
        if (type == "mc") {
          # Every rung has the same number of imputations: warn about it once.
          withCallingHandlers(
            infer(pool(fit_i), type = "mc", level = level, n.mc = n.mc,
              treatment_level = treatment_level, draws = draws),
            missingmed_few_imputations = function(w) {
              if (few_warned) rlang::cnd_muffle(w)
              few_warned <<- TRUE
            }
          )
        } else {
          # One warning for the sweep, raised below.
          withCallingHandlers(
            infer(fit_i, type = "mbco", ariv = ariv),
            missingmed_mbco_robust_se_warning = function(w) {
              robust_ignored <<- TRUE
              rlang::cnd_muffle(w)
            }
          )
        }
      },
      error = function(e) {
        if (on_error == "stop") {
          stop("sensitivity rung ", i, " of ", nrow(grid), " (",
            paste(names(grid), "=", unlist(grid[i, , drop = FALSE]), collapse = ", "),
            "): ", conditionMessage(e),
            call. = FALSE
          )
        }
        structure(list(message = conditionMessage(e)), class = "mm_rung_failed")
      }
    )
    if (inherits(res_i, "mm_rung_failed")) {
      failed[i] <- res_i$message
    } else {
      rungs[[i]] <- res_i
    }
  }
  if (robust_ignored) .warn_mbco_robust_se()
  if (!all(is.na(failed))) {
    n_bad <- sum(!is.na(failed))
    if (n_bad == nrow(grid)) {
      stop("sensitivity_mnar(): all ", nrow(grid), " rung(s) failed; first: ",
        failed[1], call. = FALSE)
    }
    bad <- which(!is.na(failed))
    warning("sensitivity_mnar(): ", n_bad, " of ", nrow(grid), " rung(s) failed (",
      if (n_bad == 1L) "rung " else "rungs ", paste(bad, collapse = ", "),
      "); see tidy() for the messages.", call. = FALSE)
  } else {
    failed <- character()
  }

  MDSensitivityResult(
    rungs = rungs, failed = failed, grid = grid, msp = msp, target = targets,
    type = type, level = level, seed = seed, seed_source = seed_source,
    method_target = meth, mechanism_used = mechanism, scale = scales,
    source = object
  )
}

# Build the delta grid: numeric vector -> one column named for `target`;
# data frame -> used as given, its column names naming the targets.
.mnar_grid <- function(delta, target, object) {
  if (is.data.frame(delta)) {
    if (!is.null(target)) {
      stop("`target` must be NULL when `delta` is a data frame; its column ",
        "names name the targets.",
        call. = FALSE
      )
    }
    if (!nrow(delta) || !ncol(delta)) {
      stop("`delta` data frame must have at least one row and one column.",
        call. = FALSE
      )
    }
    # Column names are the targets. A duplicated name would be shifted by its
    # first column only -- the rung silently reports the other column's delta --
    # and an NA or empty name cannot be looked up at all.
    nm <- names(delta)
    if (anyNA(nm) || !all(nzchar(nm)) || anyDuplicated(nm)) {
      stop("`delta` data frame columns must have unique, non-empty names: each ",
        "names the target variable it shifts.",
        call. = FALSE
      )
    }
    for (v in names(delta)) {
      if (!is.numeric(delta[[v]])) {
        stop("`delta` column '", v, "' must be numeric; for a covariate-varying ",
          "delta use `ums`.",
          call. = FALSE
        )
      }
      if (!all(is.finite(delta[[v]]))) {
        stop("`delta` column '", v, "' must be finite (no NA, NaN or Inf): a ",
          "non-finite shift makes that rung's imputations NA.",
          call. = FALSE
        )
      }
    }
    return(as.data.frame(delta))
  }
  if (!is.numeric(delta) || !length(delta)) {
    stop("`delta` must be a non-empty numeric vector or a data frame.",
      call. = FALSE
    )
  }
  if (!all(is.finite(delta))) {
    stop("`delta` must be finite (no NA, NaN or Inf): a non-finite shift makes ",
      "that rung's imputations NA.",
      call. = FALSE
    )
  }
  # A one-column matrix is a vector of rungs; a wider one would become several
  # unnamed target columns below.
  if (length(dim(delta)) > 1L && prod(dim(delta)[-1L]) != 1L) {
    stop("`delta` must be a vector (one rung per value). For several targets ",
      "use a data frame with one named column per target.",
      call. = FALSE
    )
  }
  if (is.null(target)) target <- object@mediator
  if (length(target) != 1L) {
    stop("`target` must name exactly one variable when `delta` is a vector.",
      call. = FALSE
    )
  }
  out <- data.frame(delta)
  names(out) <- target
  out
}

# Probe every ums string with a one-imputation, one-iteration re-imputation
# BEFORE any rung runs (GRILL D3). mice parses ums only inside the sampler, so a
# bad string would otherwise fail -- or worse, succeed -- after the earlier rungs
# are fitted. Review R1: a non-numeric coefficient ("0.5 + garbageZZ*C") only
# WARNS in parse.ums(), and every imputed value becomes NA; the fit then drops
# those rows and reports a finite, wrong rung. So a parse.ums warning is an
# error here, and so is any NA in the probe's imputations. Other warnings are
# muffled -- logreg on a numeric 0/1 column always warns "Type mismatch", which
# is benign and recurs in the real rungs anyway.
.mnar_probe_ums <- function(mids, target, ums, seed) {
  for (i in seq_along(ums)) {
    fail <- function(why) {
      stop("`ums[", i, "]` (\"", ums[i], "\") ", why, call. = FALSE)
    }
    row <- stats::setNames(data.frame(ums[i], stringsAsFactors = FALSE), target)
    probe <- tryCatch(
      withCallingHandlers(
        .mnar_reimpute(mids, row, seed, m = 1L, maxit = 1L),
        warning = function(w) {
          if (grepl("parse.ums", paste(deparse(conditionCall(w)), collapse = ""), fixed = TRUE)) {
            fail(paste0("could not be parsed: ", conditionMessage(w),
              ". Each term must be <number>*<variable>, plus one intercept."))
          }
          invokeRestart("muffleWarning")
        }
      ),
      error = function(e) {
        if (startsWith(conditionMessage(e), "`ums[")) stop(e)
        fail(paste0("was rejected by mice: ", conditionMessage(e)))
      }
    )
    if (anyNA(unlist(probe$imp[[target]]))) {
      fail("produced NA imputations; check its coefficients and variable names.")
    }
  }
  invisible(TRUE)
}

# A ums grid: one character column named for the single target.
.mnar_ums_grid <- function(ums, target, object) {
  if (!is.character(ums) || !length(ums) || anyNA(ums) || !all(nzchar(ums))) {
    stop("`ums` must be a non-empty character vector without NA or \"\".",
      call. = FALSE
    )
  }
  if (is.null(target)) target <- object@mediator
  if (length(target) != 1L) {
    stop("`target` must name exactly one variable when `ums` is given.",
      call. = FALSE
    )
  }
  out <- data.frame(ums, stringsAsFactors = FALSE)
  names(out) <- target
  out
}

# A target must exist, actually be incomplete, and be continuous.
.mnar_check_targets <- function(targets, mids) {
  d <- mids$data
  for (v in targets) {
    if (!v %in% names(d)) {
      stop("Target '", v, "' is not a column of the imputed data.", call. = FALSE)
    }
    # `mids$method` is keyed by BLOCK, not by variable: a univariate block with
    # a non-default name gives method[v] = NA for a perfectly valid target, and
    # a multivariate block named after one of its members gives a hit for an
    # invalid one. Ask the blocks themselves.
    blks <- .mnar_blocks_of(mids, v)
    blk <- c(blks[lengths(mids$blocks[blks]) > 1L], blks)[1L]
    if (length(mids$blocks[[blk]]) > 1L) {
      stop("Target '", v, "' sits in the multivariate block '", blk, "' (",
        paste(mids$blocks[[blk]], collapse = ", "), "). Delta adjustment needs ",
        "a per-variable imputation method.",
        call. = FALSE
      )
    }
    meths <- unlist(mids$method[blks], use.names = FALSE)
    active <- any(mids$where[, v] & is.na(d[[v]])) && any(nzchar(meths) & blks %in% mids$visitSequence)
    if (isTRUE(mids$nmis[[v]] > 0) && !active) {
      stop("Target '", v, "' was left unimputed by mice(), so a delta on it would do nothing. Impute it: ",
        "check `method`, `visitSequence` and `where`.", call. = FALSE)
    }
    if (any(startsWith(meths, "~"))) {
      stop("Target '", v, "' is computed from other variables (passive imputation, method '",
        meths[startsWith(meths, "~")][1L],
        "'), and mice() does not apply a delta to it. Shift one of those variables instead.", call. = FALSE)
    }
    meths <- unique(meths)
    if (length(meths) > 1L) {
      stop("Target '", v, "' is imputed by several blocks with different methods (",
        paste0("'", meths, "'", collapse = ", "), "), so there is no single way to shift it. Impute it ",
        "in one block.", call. = FALSE)
    }
    if (!isTRUE(mids$nmis[[v]] > 0)) {
      stop("Target '", v, "' has no missing values, so a delta on it would do ",
        "nothing. Check the target name.",
        call. = FALSE
      )
    }
    # A binary target imputed by exactly "logreg" is delegated to mnar.logreg,
    # which offsets the linear predictor (delta on the log-odds scale). Every
    # other categorical case stays refused: an additive shift on drawn category
    # values is not meaningful, and mice ships no NARFCS method for them.
    meth <- unname(mids$method[[blk]])
    categorical <- is.factor(d[[v]]) || is.logical(d[[v]]) ||
      is.character(d[[v]]) || meth %in% c("logreg", "logreg.boot", "polyreg", "polr", "lda")
    if (categorical && !identical(meth, "logreg")) {
      if (identical(meth, "logreg.boot")) {
        stop("Target '", v, "' is imputed by 'logreg.boot', which has no NARFCS ",
          "counterpart; swapping it for mnar.logreg would change the imputation ",
          "method, so delta = 0 would no longer reproduce MAR. Re-impute with ",
          "method = 'logreg'.",
          call. = FALSE
        )
      }
      stop("Target '", v, "' is categorical and imputed by '", meth, "'. An ",
        "additive shift on drawn category values is not meaningful, and mice ",
        "has no NARFCS method for multinomial or ordinal targets. Supported: a ",
        "continuous target, or a binary target imputed by 'logreg' (delta on ",
        "the log-odds scale).",
        call. = FALSE
      )
    }
  }
  invisible(TRUE)
}

# Which mechanism applies the delta to target `v`? Only an EXACT method match
# is delegated to mice's NARFCS methods: routing norm.nob/norm.boot/logreg.boot
# to mnar.* would change the imputation method itself, and delta = 0 would stop
# reproducing MAR. A `norm` target is delegated only for a `ums` string: for a
# constant delta mnar.norm and the post shift give identical draws, so keeping
# post there spares existing curves any dependence on mice keeping the two RNG
# paths equal (GRILL D2). `logreg` always delegates -- its delta is log-odds.
.mnar_route <- function(mids, v, ums = FALSE) {
  switch(unname(mids$method[[.mnar_block_of(mids, v)]]),
    norm = if (ums) "mnar.norm" else "post",
    logreg = "mnar.logreg",
    "post"
  )
}

# A delta as a NARFCS `ums` string. Never scientific notation: parse.ums()
# reads "1e-05" as two intercept terms and errors.
.mnar_ums <- function(x) format(x, digits = 15, scientific = FALSE)

# mice usually, but not always, sorts the levels of an unordered factor by the
# alphabet before mnar.logreg adds the offset (mice:::augment), so for levels such
# as c("no", "maybe") a positive delta can act on the first one. Such a target is
# refused. `<` also refuses two names that the locale sorts as equal: mice then
# puts the one first that comes first in the data.
.mnar_check_levels <- function(mids, targets, object) {
  for (v in targets) {
    x <- mids$data[[v]]
    if (!is.factor(x) || is.ordered(x) || isTRUE(levels(x)[1L] < levels(x)[2L])) next
    stop("The levels of the ", if (v == object@mediator) "mediator" else "target", " '", v, "' (",
      paste0("\"", levels(x), "\"", collapse = ", "), ") are not in alphabetical order, and mice may then ",
      "apply delta to the first level instead of the second. Rename the levels so that the second one ",
      "also comes last in the alphabet, or code the variable 0/1, and impute again with method ",
      "\"logreg\".", call. = FALSE)
  }
  invisible(TRUE)
}

# TRUE when `mids` was joined with mice::rbind(). It then stores the settings of
# its first part only, so .mnar_reimpute() cannot repeat the separate
# imputations. mice stores one call for an ordinary object and a list of steps
# for a joined one. do.call(mice::mice, ...) stores the function itself instead
# of its name, hence is.name().
.mnar_is_joined <- function(mids) {
  steps <- mids$call
  is.list(steps) && any(vapply(steps, function(e) {
    is.call(e) && is.name(e[[1L]]) &&
      as.character(e[[1L]]) %in% c("rbind.mids.mids", "rbind.mids")
  }, logical(1)))
}

# Re-impute from the mids object's STORED SETTINGS (never mids$call, which
# references the caller's local symbols). A post-routed delta is composed into
# any post expression the user already had; an mnar-routed one swaps the
# block's method and merges `ums` into the block's blots -- never both, which
# would shift twice. mice keys `method` and `blots` by BLOCK, `post` by variable.
.mnar_reimpute <- function(mids, row, seed, m = mids$m, maxit = mids$iteration) {
  post <- mids$post
  method <- mids$method
  blots <- mids$blots
  for (v in names(row)) {
    route <- .mnar_route(mids, v, ums = is.character(row[[v]]))
    if (route == "post") {
      line <- sprintf("imp[[j]][, i] <- imp[[j]][, i] + (%s)", format(row[[v]], digits = 15))
      post[v] <- if (nzchar(post[[v]])) paste(post[[v]], line, sep = "; ") else line
    } else {
      # Every block that imputes `v`: a later one replaces the draws of an earlier one.
      for (blk in .mnar_blocks_of(mids, v)) {
        method[[blk]] <- route
        blots[[blk]] <- utils::modifyList(
          as.list(blots[[blk]]),
          list(ums = if (is.character(row[[v]])) row[[v]] else .mnar_ums(row[[v]]))
        )
      }
    }
  }
  # Replay the spec the baseline actually used. A pred-mode mids also stores an
  # auto-generated `formulas`, and handing mice() both that and the
  # predictorMatrix errors inside make.calltype(); so pass exactly one. Each
  # branch was verified against mice 3.19 to reproduce $imp bit-for-bit under
  # the same seed. `calltype` exists from mice 3.18.0 (see DESCRIPTION floor).
  ct <- mids$calltype
  spec <- if (all(ct == "formula")) {
    list(formulas = mids$formulas)
  } else if (all(ct == "pred")) {
    list(predictorMatrix = mids$predictorMatrix)
  } else {
    stop("The imputation mixes `predictorMatrix` and `formulas` blocks ",
      "(mice `calltype` = ", paste(unique(ct), collapse = "/"), "). ",
      "Delta adjustment cannot replay a mixed specification; impute with one ",
      "or the other.",
      call. = FALSE
    )
  }
  do.call(mice::mice, c(
    list(
      mids$data,
      m = m, maxit = maxit, method = method,
      blocks = mids$blocks, visitSequence = mids$visitSequence,
      where = mids$where, blots = blots, ignore = mids$ignore,
      post = post, seed = seed, printFlag = FALSE
    ),
    spec
  ))
}

# Realized MARGINAL sensitivity parameter: mean(imputed) - mean(observed) for
# the target, averaged over imputations. This is what the user probably thought
# `delta` was; reporting it exposes the CSP/MSP gap instead of hiding it.
# A binary FACTOR target is scored 0/1 (its second level = 1), so msp is then a
# prevalence difference on the probability scale -- as.numeric() on a factor
# would average level codes 1/2, and mean() of the observed factor is NA.
.mnar_realized_msp <- function(imp, target) {
  obs <- imp$data[[target]]
  score <- if (is.factor(obs)) {
    lev <- levels(obs)[2L]
    function(x) as.numeric(as.character(x) == lev)
  } else {
    as.numeric
  }
  obs_mean <- mean(score(obs[!is.na(obs)]))
  imp_cells <- imp$imp[[target]]
  if (is.null(imp_cells) || !length(imp_cells)) {
    return(NA_real_)
  }
  mean(vapply(seq_len(ncol(imp_cells)), function(k) {
    mean(score(imp_cells[[k]]))
  }, numeric(1))) - obs_mean
}

# Which mice blocks impute variable `v`? Blocks are named arbitrarily, so a name
# lookup on $method (keyed by block) is not a lookup on the variable. A block that
# is not visited, or has the method "", imputes nothing and counts only if no
# other block holds `v`; .mnar_check_targets() refuses that.
.mnar_blocks_of <- function(mids, v) {
  hit <- vapply(mids$blocks, function(b) v %in% b, logical(1))
  if (!any(hit)) {
    stop("Target '", v, "' is not imputed by any block of this `mids`.",
      call. = FALSE
    )
  }
  nms <- names(mids$blocks)[hit]
  runs <- nms %in% mids$visitSequence & nzchar(unlist(mids$method[nms], use.names = FALSE))
  if (any(runs)) nms[runs] else nms
}
.mnar_block_of <- function(mids, v) .mnar_blocks_of(mids, v)[1L]

# Refuse a rung whose imputations for a target are not all finite (review C2).
# Such values are dropped by the fit, which silently turns the rung into a
# complete-case analysis. The ums probe cannot see this, since it runs one
# iteration and non-finite draws can first appear later in the chain, so the
# check runs on every rung and every route.
.mnar_check_finite <- function(imp, targets, i, row) {
  for (v in targets) {
    vals <- unlist(imp$imp[[v]], use.names = FALSE)
    bad <- if (is.numeric(vals)) !is.finite(vals) else is.na(vals)
    if (any(bad)) {
      shift <- paste(names(row), vapply(row, format, ""), sep = " = ", collapse = ", ")
      stop("Rung ", i, " (", shift, "): ", sum(bad), " imputed value(s) of '", v,
        "' are not finite (NA, NaN or Inf). The fit would drop those rows and ",
        "report a complete-case result as this rung. Use a smaller delta, or ",
        "check the ums coefficients.",
        call. = FALSE
      )
    }
  }
  invisible(NULL)
}

# engine = "lavaan": a latent mediator has no data column, so the default
# `target` (the mediator) must be named
# explicitly (G4). Checked before any re-imputation. A data-frame `delta` names
# its own target columns, so only a vector `delta` or `ums` needs `target`.
.check_lavaan_sensitivity <- function(object, target, type, delta, ums, mids) {
  needs_target <- !is.null(ums) || (!missing(delta) && !is.data.frame(delta))
  latent <- !object@mediator %in% names(mids$data)
  if (is.null(target) && needs_target && latent) {
    pt <- lavaan::lavaanify(object@model)
    ind <- pt$rhs[pt$op == "=~" & pt$lhs == object@mediator]
    stop("The mediator '", object@mediator, "' is latent and has no data ",
      "column, so `target` is required. Name one of its indicators: ",
      paste(ind, collapse = ", "), ".",
      call. = FALSE
    )
  }
  invisible(TRUE)
}
