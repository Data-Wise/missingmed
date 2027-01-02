#' Inference on the indirect effect under multiple imputation
#'
#' Computes inference for the indirect (mediated) effect from a fitted
#' missingmed pipeline, dispatching to one of two engines:
#'
#' * `type = "mc"` — Monte-Carlo / distribution-of-the-product confidence
#'   interval via [RMediation::ci_mediation_data()] applied to the **pooled**
#'   named [medfit::MediationData]. Each path is drawn from a t distribution with
#'   the Rubin degrees of freedom that [pool()] reports for it, keeping the pooled
#'   correlation of the paths; see "Draws for the Monte Carlo interval" below.
#'   When the outcome model has a
#'   treatment-by-mediator interaction (`Y ~ X * M + ...`), the indirect effect
#'   is \eqn{a (b + \theta_3 x)}, which depends on the treatment level \eqn{x};
#'   set `treatment_level` to choose it. The interval then comes from
#'   [RMediation::ci()] on the pooled estimates and pooled covariance of
#'   \eqn{a} and \eqn{b + \theta_3 x}, and the second path has the degrees of
#'   freedom of that sum.
#'   With a non-identity link (`family_m` or `family_y` binomial, poisson, ...,
#'   or a `yreg` such as `"logistic"` in `engine_args`) the interval is for a
#'   product of paths, each on the link scale of its own model, and a warning of class
#'   `missingmed_link_scale_warning` says so once per session.
#' * `type = "mbco"` — **D4-stacked MBCO** likelihood-ratio test of
#'   \eqn{H_0: a b = 0} (with an `X:M` term, \eqn{a = 0} or \eqn{b = \theta_3 = 0}),
#'   computed from the per-imputation datasets (MBCO does not
#'   commute with Rubin's rules; see [per_imputation_list()]). For `engine = "glm"` and
#'   `"regmedint"` it uses the rows that are complete in every model variable, as [run()] does,
#'   and stops if these rows, or the rows where a term such as `log(C)` is defined, differ
#'   between imputations. The engine is
#'   [mbco_d4()]; see there for `ariv`, the branch diagnostics and the cost.
#'   Every imputation is refit without weights, by the algorithm of [stats::glm()] or,
#'   for a normal model with `variance = "by_treatment"`, with one error variance per
#'   treatment group. So `weights`, `offset`, `subset`, `na.action` and `method` in
#'   `fit_args` are an error here; use
#'   `type = "mc"` for such fits. With `engine = "regmedint"`, so is a `yreg`,
#'   `mreg`, `interaction` or `cvar` in `engine_args` that disagrees with the
#'   families (including the link) and formulas given to [set_md_mediation()].
#'   Models that regmedint cannot fit (an `offset()`, a removed intercept, a
#'   transformed outcome or a non-default link) stop before this test, in
#'   [set_md_mediation()] or [run()]. A fit saved by missingmed 0.11.3 or earlier
#'   is not checked again: call [run()] again.
#'   The test uses no standard errors. If the fit has robust ones (`se_type = "sandwich"`
#'   in `fit_args`, or a robust `se` for lavaan), a warning of class
#'   `missingmed_mbco_robust_se_warning` says that the test ignores them; the result is the
#'   same as without them. There is no warning with `variance = "by_treatment"` if both models
#'   are normal.
#'   At least two imputations are required. It also works for
#'   `engine = "lavaan"` fits (including a latent mediator), with medfit doing
#'   the refits: the tested paths are the structural regressions `mediator ~
#'   treatment` and `outcome ~ mediator`. Only `estimator = "ML"` (the default)
#'   is supported; `MLR`, `MLM`, `WLSMV`, `group`, `ordered`, `sampling.weights`
#'   and `method = "ipw"` are refused, naming the option. A refit that did not
#'   converge stops the test, naming the dataset, the branch and the model. So
#'   does a null model with a higher likelihood than the full model.
#'   SEM MBCO validates medfit's version-1 outcome ledgers
#'   for the full fit and both nulls before pooling. Missing, unknown,
#'   incomplete or mismatched evidence stops inference. A validated retained
#'   null likelihood can be pooled and the warning names the dataset and
#'   the affected null. An escaping fit error stops inference.
#'   SEM MBCO refits with medfit; [run()] still uses lavaan. MBCO ignores
#'   `std.lv`, `std.ov = FALSE`, `fixed.x`, `conditional.x`, `meanstructure`,
#'   `information`, `missing`, `se` (with a warning if it is robust) and `test`, and
#'   always uses `fixed_x = FALSE`.
#'   `std.ov = TRUE` is refused because standardizing observed variables can
#'   change equality-constrained models; this restriction applies to SEM MBCO.
#'   All other options (including `control`, `auto.*` and `likelihood`) are
#'   refused. Nonlinear/bounded constraints and singular variance nulls are
#'   unsupported. Model columns must be numeric or two-level factors; the
#'   treatment must be numeric. The `c()` and `label()` modifiers and multi-lhs
#'   regressions are refused. SEM refit notices name the affected datasets in
#'   one warning that inherits their condition classes. A handler that muffles
#'   one of those classes muffles the entire combined warning.
#'
#' @section The mediated interaction (`int_med`):
#' In a model with an `X:M` term, `effect = "int_med"` gives the interval for \eqn{a \theta_3},
#' for a one-unit increase in the treatment. With normal models it is the mediated interaction of
#' VanderWeele (2014): the part of the indirect effect that comes from the interaction, or the
#' total natural indirect effect (`treatment_level = 1`) minus the pure one
#' (`treatment_level = 0`). With a `yreg` such as `"logistic"` it is the same product of
#' coefficients on the link scale, which need not equal that difference.
#'
#' It does not depend on where the treatment has its zero, if the intercepts and main effects of
#' both models are estimated freely. It does depend on the unit of the treatment: with the treatment
#' in half units it is a quarter as large.
#'
#' The draws are those of the next section, for \eqn{a} and \eqn{\theta_3}. In a simulation with
#' the mediator missing for about a third of the cases, 5 or 20 imputations and `n` of 100 or 300,
#' 95% intervals covered the true value in 94.5% to 100% of datasets. For the positive
#' effects simulated, most misses were intervals that ended below the true value.
#' `Estimate` is the mean of the simulated products under normal draws. Apart from simulation error
#' that is \eqn{a \theta_3} plus the pooled covariance of the two, so it can differ from the
#' `int_med` row of [pool()].
#'
#' @section Draws for the Monte Carlo interval:
#' With few imputations and many missing values, the pooled standard errors are
#' uncertain, and normal draws ignore that. missingmed 0.11.5 and earlier used
#' normal draws; `draws = "normal"` still does. In a simulation with 40% to 50%
#' missing values in most settings, 95% intervals missed the true effect in up to
#' about 8% of datasets with normal draws and 6% with t draws at 5 imputations,
#' and in up to about 6% with either kind at 20.
#'
#' The t intervals are wider, so they find real effects less often in small
#' samples. With `a = b = 0.39` and `n = 50`, the interval excluded zero in 11% of
#' datasets instead of 16% at 20 imputations, and in 9% instead of 17% at 5. With
#' `n = 100` it was 43% instead of 49% at 20, and 32% instead of 45% at 5. At
#' `n = 200` and above the loss was at most about 2 points at 20 imputations. Use
#' at least 20 imputations: three were too few with either kind of draw. With 2 to
#' 4 imputations the t intervals can be very wide, and `infer()` warns.
#'
#' We know of no published study of this construction for a product of paths. The
#' simulations covered `glm` fits to multiply imputed data with a Gaussian, binary
#' or count (Poisson) outcome, Gaussian `glm` fits with an `X:M` term, lavaan fits
#' with observed variables, and `method = "ipw"`, which has no
#' imputations and uses the degrees of freedom of the weighted regressions (5.2%
#' with normal draws and 4.8% with t draws at worst). Latent mediators, and
#' `method = "ipw"` with an `X:M` term, were not simulated. A path fixed in a lavaan
#' model has no degrees of freedom and stays constant. `Estimate`, `SE` and
#' `MC.Error` describe normal draws in both cases, because a t distribution with 2
#' or fewer degrees of freedom has no variance.
#'
#' @param object An [MDMediationFit] (supports both `"mc"` and `"mbco"`) or an
#'   [MDMediationResult] (supports `"mc"`).
#' @param ... Method arguments: `type` (inference type, `"mc"` (default) or
#'   `"mbco"`), `level` (confidence level for `"mc"`; defaults to the
#'   object's `@conf_level`, itself `0.95` unless set in [set_md_mediation()]),
#'   `n.mc`
#'   (Monte-Carlo draws for `"mc"`, default `1e5`), and `ariv` (for `"mbco"`:
#'   `"fixed"` (default) tests every imputation on the branch the stacked
#'   constrained fit chose; `"own"` uses each imputation's own winning branch,
#'   matches the `D4` and `r4` of missingmed 0.4.0 on full-rank designs, and
#'   can be liberal at high missingness; see [mbco_d4()]),
#'   and `treatment_level` (for `"mc"` with `effect = "indirect"` on a model with an
#'   `X:M` term, and only there: the treatment level \eqn{x} at which the indirect effect
#'   \eqn{a (b + \theta_3 x)} is evaluated, that is, the effect of a one-unit
#'   increase in X through M with X held at \eqn{x} in the outcome model. For
#'   a 0/1 treatment, `1` gives the total natural indirect effect and `0` the
#'   pure natural indirect effect. Required there; otherwise an error, or for `"mbco"`
#'   ignored with a warning), `draws` (for `"mc"`: `"t"` (default) or `"normal"`; must be
#'   named), and `variance` (for `"mbco"`, except with lavaan models: `"equal"` (default) or
#'   `"by_treatment"`, one error variance per treatment group; must be named; see
#'   [mbco_d4()]), and `effect` (for `"mc"`: `"indirect"` (default) or, for a model with an
#'   `X:M` term, `"int_med"`, the mediated interaction \eqn{a \theta_3}; must be named, and
#'   `"int_med"` takes no `treatment_level`). Any other argument is an error, so a misspelled one (say
#'   `conf.level`) is not silently dropped.
#' @return For `"mc"`, the list returned by [RMediation::ci_mediation_data()]
#'   (`CI`, `Estimate`, `SE`, `MC.Error`); for a model with an `X:M` term, the
#'   same elements plus `Estimand`, the formula the interval is for.
#'   For `"mbco"`, an [MbcoMIResult]: the named numeric `c(D4, p, r4, nu, d_S)`
#'   (index it with `r["p"]` or `r[["p"]]`) with the branch diagnostics as
#'   properties.
#' @references VanderWeele, T. J. (2014). A unification of mediation and interaction: a
#'   4-way decomposition. *Epidemiology*, *25*(5), 749--761.
#'   \doi{10.1097/EDE.0000000000000121}
#' @seealso [run()], [pool()], [per_imputation_list()], [mbco_d4()]
#' @examples
#' set.seed(1)
#' n <- 200
#' d <- data.frame(X = rnorm(n), C = rnorm(n))
#' d$M <- 0.4 * d$X + 0.3 * d$C + rnorm(n)
#' d$Y <- 0.3 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
#' d$M[sample(n, 30)] <- NA
#' d$Y[sample(n, 30)] <- NA
#' imp <- mice::mice(d, m = 5, method = "norm", printFlag = FALSE, seed = 1)
#' fit <- run(set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
#'   treatment = "X", mediator = "M"
#' ))
#' # A 95% Monte Carlo interval (the default type)
#' infer(fit, type = "mc", n.mc = 1e4)$CI
#' # The MBCO test
#' r <- infer(fit, type = "mbco", ariv = "fixed")
#' r
#' r[["p"]]
#' # With an X:M term: the effect at one treatment level, and the mediated interaction.
#' # (In a real analysis, the imputation model must allow for the interaction.)
#' fit_xm <- run(set_md_mediation(imp, Y ~ X * M + C, M ~ X + C,
#'   treatment = "X", mediator = "M"
#' ))
#' infer(fit_xm, treatment_level = 1, n.mc = 1e4)$CI
#' infer(fit_xm, effect = "int_med", n.mc = 1e4)$CI
#' @importFrom RMediation ci_mediation_data
#' @export
#' @name infer
infer <- S7::new_generic("infer", "object")

S7::method(infer, MDMediationFit) <- function(object, type = c("mc", "mbco"),
                                              level = NULL, n.mc = 1e5,
                                              ariv = c("fixed", "own"),
                                              treatment_level = NULL, ...,
                                              draws = c("t", "normal"),
                                              variance = c("equal", "by_treatment"),
                                              effect = c("indirect", "int_med")) {
  # missing() is only reliable before an argument is reassigned, so read it first.
  supplied <- c(level = !missing(level), n.mc = !missing(n.mc),
    treatment_level = !missing(treatment_level), draws = !missing(draws),
    ariv = !missing(ariv), variance = !missing(variance))
  type <- match.arg(type)
  ariv <- match.arg(ariv)
  variance <- match.arg(variance)
  draws <- match.arg(draws)
  effect <- match.arg(effect)
  .check_infer_dots(...)
  xm <- length(object@per_imputation) > 0L && .has_xm(object@per_imputation[[1L]])
  .check_effect(effect, type, xm, treatment_level)
  .warn_ignored(supplied, type)
  # NULL (not 0.95) is the default so that "unspecified" is distinguishable from
  # "specified as 0.95": an explicit level= still wins, and otherwise the level
  # the user set once on the data object is honoured instead of ignored.
  level <- level %||% object@conf_level
  if (type == "mc") {
    return(.mc_interval(pool(object), level, n.mc, treatment_level, draws, effect))
  }
  # mbco: D4-stacked over the per-imputation datasets
  src <- object@source
  if (!inherits(src, "missingmed::MDMediationData") && !S7::S7_inherits(src, MDMediationData)) {
    stop("MBCO needs the originating MDMediationData (imputed datasets). ",
      "Run infer() on the MDMediationFit returned by run().", call. = FALSE)
  }
  if (identical(unname(src@method), "ipw")) {
    stop("MBCO inference for IPW is not yet implemented. Use type = \"mc\" for ",
      "IPW objects (weighted Monte-Carlo CI).", call. = FALSE)
  }
  if (!identical(unname(object@engine), "lavaan")) .check_mbco_fit_args(src@fit_args)
  if (identical(unname(object@engine), "regmedint")) .check_mbco_engine_args(src)
  if (identical(unname(object@engine), "lavaan")) {
    if (variance != "equal") {
      stop("`variance = \"by_treatment\"` is not available for lavaan models.", call. = FALSE)
    }
    r <- .mm_d4_pool(mice::complete(src@data, action = "all"), .mm_sem_provider(
      src@model, src@treatment, src@mediator, src@outcome, src@fit_args
    ), ariv)
    if (.robust_se_asked(src@fit_args, "lavaan")) .warn_mbco_robust_se()
    return(r)
  }
  # The data that run() fitted; without an intercept a factor is another model.
  # A fit saved by missingmed 0.14.1 or earlier can hold the factor itself.
  fits <- object@per_imputation
  implist <- if (length(fits) && is.factor(fits[[1L]]@data[[src@mediator]])) {
    mice::complete(src@data, action = "all")
  } else {
    .completed_01(src)
  }
  if (.has_logical_mediator(src)) .check_fitted_mediator(fits, implist, src@mediator)
  # run() fits both models on the rows that are complete in every model variable,
  # which matters if mice left one of them unimputed.
  # regmedint leaves out a variable that the formula takes away, as in `. - Z`.
  formulas <- lapply(list(m = src@formula_m, y = src@formula_y), function(f) {
    f <- .expand_dot(f, src@original_data)
    if (!identical(unname(object@engine), "regmedint")) return(f)
    stats::reformulate(attr(stats::terms(f), "term.labels"), f[[2L]], env = environment(f))
  })
  vars <- intersect(unique(unlist(lapply(formulas, all.vars))), names(implist[[1L]]))
  rows <- lapply(implist, function(d) unname(stats::complete.cases(d[vars])))
  other_rows <- function() {
    stop("The imputations have missing values or undefined terms of the models in different rows, so their ",
      "fits use different rows and cannot be pooled for the MBCO test. Impute every model variable. ",
      "For a term such as log(C), impute log(C) itself, or C with method = \"pmm\".", call. = FALSE)
  }
  if (length(unique(rows)) > 1L) other_rows()
  implist <- lapply(implist, function(d) d[rows[[1L]], , drop = FALSE])
  # A term such as log(C) can drop more rows, other ones in each imputation.
  terms <- lapply(implist, function(d) lapply(formulas, .defined_rows, d = d))
  if (length(unique(terms)) > 1L) other_rows()
  observed <- src@original_data
  if (nrow(observed)) observed <- observed[rows[[1L]], , drop = FALSE]
  r <- .mm_d4_mbco(implist, formulas$y, formulas$m,
    src@family_y, src@family_m, src@treatment, src@mediator, ariv = ariv, variance = variance,
    observed = observed)
  if (.robust_se_asked(src@fit_args, object@engine)) {
    fams <- lapply(list(src@family_m, src@family_y), .mm_family)
    normal <- vapply(fams, function(f) identical(f$family, "gaussian"), NA)
    if (variance == "equal") {
      .warn_mbco_robust_se(by_treatment = .by_treatment_runs(src, implist, fams, observed))
    } else if (!all(normal)) {
      .warn_mbco_robust_se(grouped = TRUE)
    }
  }
  r
}

# A saved fit of a logical mediator must hold the values that are tested now:
# mice before 3.20.0 completed such a column differently.
.check_fitted_mediator <- function(fits, implist, mediator) {
  for (i in seq_along(fits)) {
    used <- fits[[i]]@data
    if (!isTRUE(all.equal(as.numeric(used[[mediator]]), implist[[i]][rownames(used), mediator]))) {
      stop("This fit used other values of the logical mediator '", mediator, "' than its imputations give ",
        "now. Fit it with run() again before the MBCO test.", call. = FALSE)
    }
  }
}

# Did `fit_args` ask for robust standard errors? The MBCO test ignores them. For
# medfit's engines the argument name and its value match partially, as in the
# call to fit_mediation(). lavaan reads `se` in any case, "sandwich" included.
.robust_se_asked <- function(fit_args, engine) {
  nms <- as.character(names(fit_args))
  if (!length(nms)) return(FALSE)
  se <- fit_args[if (identical(unname(engine), "lavaan")) .lav_key(nms) %in% "se" else .is_se_type(nms)]
  if (!length(se)) return(FALSE)
  se <- se[[1L]]
  if (!is.character(se) || length(se) != 1L || is.na(se) || !nzchar(se)) return(FALSE)
  if (identical(unname(engine), "lavaan")) {
    grepl("^robust|^sandwich$", tolower(se))
  } else {
    startsWith("sandwich", se)
  }
}

# Which argument names mean `se_type` of fit_mediation()? As R does: an exact name
# wins, and only arguments before `...` match partially.
.is_se_type <- function(nms) {
  args <- names(formals(fit_mediation))
  args <- args[seq_len(match("...", args, nomatch = length(args) + 1L) - 1L)]
  exact <- nms %in% "se_type"
  if (any(exact)) exact else args[pmatch(nms, args, duplicates.ok = TRUE)] %in% "se_type"
}

# Would `variance = "by_treatment"` accept this model? Asks its own checks.
.by_treatment_runs <- function(src, implist, fams, observed) {
  tryCatch(
    suppressWarnings(.mm_check_groups(implist,
      .expand_dot(src@formula_y, src@original_data),
      .expand_dot(src@formula_m, src@original_data),
      family_y = fams[[2L]], family_m = fams[[1L]], by = src@treatment,
      observed = observed)),
    error = function(e) FALSE
  )
}

# Raised after the test has succeeded, on every call. sensitivity_mnar() catches
# the class and raises one for the sweep. `by_treatment`: name that option;
# `grouped`: it is in use, and one model is not normal.
.warn_mbco_robust_se <- function(by_treatment = FALSE, grouped = FALSE) {
  rlang::warn(
    c(
      paste("The MBCO test does not use the robust standard errors that were requested.",
        "It is a likelihood-ratio test and assumes that the models are right, including a",
        if (grouped) "constant error variance within each treatment group" else "constant error variance",
        "in a normal model."),
      i = paste("For inference with robust standard errors, fit with run() and use the Monte Carlo",
        "interval, infer(type = \"mc\"). With an X:M term it also needs `treatment_level`, and is",
        "for the effect at that level."),
      i = if (by_treatment) {
        paste("To allow a different error variance in each treatment group, use",
          "variance = \"by_treatment\". It does not cover a variance that changes within a group,",
          "and it stops if a model fits a group exactly.")
      }
    ),
    class = "missingmed_mbco_robust_se_warning"
  )
}

# MBCO refits every imputation as bare stats::glm() does, so a fit_args entry that
# changes the likelihood would fit one model in run() and test another here.
# Entries that only steer convergence (`control`, `start`) are harmless.
.mbco_refused_args <- c("weights", "offset", "subset", "na.action", "method")

# R matches an abbreviated name (`wei`) to `weights` in the engine call. This
# gives the full name of each argument, or NA. `se_type` and `start` are listed
# so that a prefix they share (`s`) or own (`sta`) is not taken for another.
.full_glm_args <- function(nms) {
  args <- c(.mbco_refused_args, "se_type", "start")
  args[pmatch(nms, args, duplicates.ok = TRUE)]
}

.check_mbco_fit_args <- function(fit_args) {
  nms <- names(fit_args)
  bad <- nms[.full_glm_args(nms) %in% .mbco_refused_args]
  if (length(bad)) {
    stop("MBCO inference refits with an unweighted, unsubsetted glm(), so it ",
      "cannot honor ", paste0("`", bad, "`", collapse = ", "), " in ",
      "`fit_args` or `run(...)`. Use type = \"mc\", or drop the entry.",
      call. = FALSE
    )
  }
  invisible(TRUE)
}

# The `engine_args` entry of `fit_args`, or NULL. `engine` is always passed in
# full, so any other prefix of the name means engine_args.
.fit_engine_args <- function(fit_args) {
  nms <- as.character(names(fit_args))
  ea <- fit_args[startsWith(rep("engine_args", length(nms)), nms) & nms != "engine"]
  if (length(ea)) ea[[1L]]
}

# regmedint settings in `engine_args` can override the stored families and
# formulas, which are all the MBCO refits read. Refuse a setting whose VALUE
# disagrees with them; one that restates them is harmless (#143). `a0`, `a1`
# and `c_cond` choose the reported effects, not the fitted models.
.check_mbco_engine_args <- function(src) {
  ea <- .fit_engine_args(src@fit_args)
  if (!length(ea)) {
    return(invisible(TRUE))
  }
  refuse <- function(setting, instead) {
    stop("MBCO inference refits the families and formulas given to ",
      "set_md_mediation(), so it cannot honor `", setting, "` in `engine_args`, ",
      "which fits a different model. ", instead,
      call. = FALSE
    )
  }
  tl <- attr(stats::terms(.expand_dot(src@formula_y, src@original_data)), "term.labels")
  xm <- c(paste0(src@treatment, ":", src@mediator), paste0(src@mediator, ":", src@treatment))
  has_xm <- any(xm %in% tl)

  # regmedint's types use the canonical links only.
  types <- c(gaussian = "linear", binomial = "logistic", poisson = "poisson")
  links <- c(gaussian = "identity", binomial = "logit", poisson = "log")
  for (nm in c("yreg", "mreg")) {
    fam <- if (nm == "yreg") "family_y" else "family_m"
    type <- as.vector(ea[[nm]])
    stored <- .mm_family(S7::prop(src, fam))
    if (is.null(type) || (identical(type, unname(types[stored$family])) &&
      identical(stored$link, unname(links[stored$family])))) {
      next
    }
    setting <- paste0(nm, " = \"", type, "\"")
    if (!type %in% types) {
      refuse(setting, "Use type = \"mc\".")
    }
    new_family <- paste0(fam, " = ", names(types)[types == type], "()")
    refuse(setting, if (nm == "yreg" && has_xm && type != "linear") {
      paste0("With an interaction of treatment and mediator, use mbco_d4(",
        new_family, ") on the completed datasets.")
    } else {
      # medfit maps no family to "poisson", so that setting has to stay.
      paste0(if (type == "poisson") "Keep it" else "Drop it", " and set `",
        new_family, "` in set_md_mediation().")
    })
  }
  if (!is.null(ea$interaction) && !identical(as.vector(ea$interaction), has_xm)) {
    if (!has_xm && !identical(.mm_family(src@family_y)$family, "gaussian")) {
      # set_md_mediation() refuses X:M for this family.
      refuse("interaction = TRUE", paste0("Use mbco_d4() on the completed ",
        "datasets, with ", xm[1L], " in `formula_y` and the same `family_y`."))
    }
    refuse(paste0("interaction = ", ea$interaction), paste0(
      "Drop it and ", if (has_xm) "remove " else "add ", xm[1L],
      if (has_xm) " from" else " to", " `formula_y`."
    ))
  }
  if ("cvar" %in% names(ea) &&
    !setequal(ea$cvar, setdiff(tl, c(src@treatment, src@mediator, xm)))) {
    refuse("cvar", "Drop it and list the covariates in both formulas.")
  }
  invisible(TRUE)
}

S7::method(infer, MDMediationResult) <- function(object, type = c("mc", "mbco"),
                                                 level = NULL, n.mc = 1e5,
                                                 treatment_level = NULL, ...,
                                                 draws = c("t", "normal"),
                                                 effect = c("indirect", "int_med")) {
  type <- match.arg(type)
  draws <- match.arg(draws)
  effect <- match.arg(effect)
  .check_effect(effect, type, .has_xm(object@pooled), treatment_level)
  level <- level %||% object@conf_level
  if (type == "mbco") {
    stop("MBCO does not commute with Rubin's rules; it needs the per-imputation ",
      "fits. Call infer(type = \"mbco\") on the MDMediationFit from run(), not ",
      "on the pooled MDMediationResult.", call. = FALSE)
  }
  .check_infer_dots(...)
  .mc_interval(object, level, n.mc, treatment_level, draws, effect)
}

# `effect = "int_med"` where it has no meaning. MBCO tests the whole indirect
# effect, and its p-value next to a request for the mediated interaction would be
# read as a test of that. Called before any warning.
.check_effect <- function(effect, type, has_xm, treatment_level) {
  if (!identical(effect, "int_med")) return(invisible(TRUE))
  if (identical(type, "mbco")) {
    stop("The MBCO test does not test `int_med`: its null is that the whole ",
      "indirect effect is zero. Use type = \"mc\" for an interval for `int_med`.",
      call. = FALSE
    )
  }
  if (!has_xm) {
    stop("`effect = \"int_med\"` needs a treatment-by-mediator interaction in the ",
      "outcome model (`Y ~ X * M + ...`). This model has none, so its mediated ",
      "interaction is 0.", call. = FALSE)
  }
  if (!is.null(treatment_level)) {
    stop("`int_med` does not depend on the treatment level: it is a * theta3. ",
      "Drop `treatment_level`.", call. = FALSE)
  }
  invisible(TRUE)
}

# infer()'s `...` exists only because the S7 generic needs it. Anything that
# lands there is a misspelled or misplaced argument (`conf.level = 0.9`,
# `nmc = 1e4`) that would otherwise be dropped while the default is used.
# Arguments that are valid for infer() but do not apply to the chosen `type`:
# MBCO is a likelihood-ratio test of a * b = 0, with no interval (`level`), no
# Monte Carlo draws (`n.mc`, `draws`) and no treatment level (`treatment_level`); `ariv`
# applies only to MBCO. Warn once, naming them, instead of ignoring them.
.warn_ignored <- function(supplied, type) {
  unused <- if (identical(type, "mbco")) {
    c("level", "n.mc", "treatment_level", "draws")
  } else {
    c("ariv", "variance")
  }
  hit <- intersect(unused, names(supplied)[supplied])
  if (length(hit)) {
    warning("Ignored for type = \"", type, "\": ",
      paste0("`", hit, "`", collapse = ", "), ".",
      call. = FALSE
    )
  }
  invisible(hit)
}

.check_infer_dots <- function(...) {
  if (...length() == 0L) {
    return(invisible(TRUE))
  }
  # ...names() reads the names without evaluating the values.
  nms <- ...names() %||% rep("", ...length())
  nms[is.na(nms) | !nzchar(nms)] <- "<unnamed>"
  stop("Unused argument", if (length(nms) > 1L) "s", " in `infer()`: ",
    paste0("`", nms, "`", collapse = ", "), ". The arguments are `type`, ",
    "`level`, `n.mc`, `treatment_level`, `draws`, `effect` and, for an MDMediationFit, ",
    "`ariv` and `variance`.",
    call. = FALSE
  )
}

# Monte Carlo interval for the indirect effect of a pooled fit. Without an X:M
# term the indirect effect is a * b, and RMediation::ci_mediation_data() handles
# the pooled MediationData directly. With X:M it is a * (b + theta3 * x): the
# effect of a one-unit increase in X on Y through M, with X held at x in the
# outcome model. x has no default, because the answer depends on it (for a 0/1
# treatment, x = 1 is the total natural indirect effect, x = 0 the pure one).
# The draws come from the pooled estimates and the pooled (Rubin total)
# covariance of (a, b, theta3); its a-by-b block is not zero, because the
# between-imputation part couples the two models.
# With draws = "t" each path is drawn from a t distribution with its own Rubin
# df, keeping the correlation (a Gaussian copula). Under X:M the two paths are a
# and the sum b + theta3 * x, so the interval does not depend on how X is coded.
# With a non-identity link (binomial, poisson, ...) a and b are link-scale
# coefficients, so a*b and its Monte Carlo interval are on that scale too, not
# a difference in probabilities or counts (#86). The docs say so; this makes it
# visible once per session. The MBCO test is not flagged: its null a*b = 0
# does not depend on the scale. A lavaan fit carries no family and is skipped.
# medfit's InteractionMediationData (an X:M model) has no family slots either:
# run() refuses an X:M term unless both families are Gaussian with an identity
# link, but a regmedint `yreg` can still make the outcome model nonlinear
# (#143), so `outcome_link` stands in for the missing slot.
.warn_link_scale <- function(pooled, outcome_link = "identity", effect = "indirect") {
  product <- if (effect == "int_med") "a * theta3" else if (.has_xm(pooled)) "a * (b + theta3 * x)" else "a*b"
  link_of <- function(slot, missing = "identity") {
    if (!S7::prop_exists(pooled, slot)) return(missing)
    f <- S7::prop(pooled, slot)
    if (inherits(f, "family")) f$link else missing
  }
  links <- c(mediator = link_of("family_m"), outcome = link_of("family_y", outcome_link))
  off <- links[links != "identity"]
  if (!length(off)) return(invisible(NULL))
  rlang::warn(
    c(
      paste0(if (effect == "int_med") "`int_med`" else "The indirect effect",
        " is on the link scale: ",
        paste0(names(off), " model link = \"", off, "\"", collapse = ", "), "."),
      i = paste(product, "and its interval are products of link-scale coefficients,",
        "not a difference in probabilities or means."),
      i = "See https://data-wise.github.io/missingmed/articles/reading-results.html#binary-and-count-models"
    ),
    class = "missingmed_link_scale_warning",
    .frequency = "once",
    .frequency_id = "missingmed_link_scale"
  )
}

# RMediation after 1.12.2 warns about the link scale too, on every call. It would
# repeat .warn_link_scale(), so only that class is muffled.
.ci_pooled <- function(...) {
  withCallingHandlers(ci_mediation_data(...),
    rmediation_link_scale_warning = function(w) invokeRestart("muffleWarning")
  )
}

.mc_interval <- function(object, level, n.mc, treatment_level, draws, effect = "indirect") {
  r <- .mc_compute(object, level, n.mc, treatment_level, draws, effect)
  # Last, so that a call that stops does not use up the one warning of the session.
  .warn_link_scale(object@pooled, .outcome_link(object), effect)
  r
}

.mc_compute <- function(object, level, n.mc, treatment_level, draws, effect) {
  pooled <- object@pooled
  # RMediation accepts level 0 and 1 (a zero-width interval, and the range of
  # the draws) and fails obscurely on n.mc = 1, so both are checked here.
  if (!is.numeric(level) || length(level) != 1L || !is.finite(level) ||
    level <= 0 || level >= 1) {
    stop("`level` must be a single number in (0, 1).", call. = FALSE)
  }
  if (!is.numeric(n.mc) || length(n.mc) != 1L || !is.finite(n.mc) ||
    n.mc < 2 || n.mc != round(n.mc)) {
    stop("`n.mc` must be a single whole number of at least 2.", call. = FALSE)
  }
  is_int <- .has_xm(pooled)
  int_med <- identical(effect, "int_med")
  # An aliased path coefficient (its predictor collinear with others, or
  # constant, in some imputation) pools to NA, and RMediation then fails
  # inside eigen(). Only the terms the interval uses matter.
  keep <- if (int_med) c("a", "theta3") else c("a", "b", if (is_int) "theta3")
  bad <- keep[is.na(pooled@estimates[keep]) |
    is.na(diag(pooled@vcov)[keep])]
  if (length(bad)) {
    stop("The pooled ", paste0("`", bad, "`", collapse = ", "), " is NA, so ",
      if (int_med) "`int_med`" else "the indirect effect", " has no interval. A coefficient is NA when its ",
      "predictor is aliased (collinear with other predictors, or constant) ",
      "in at least one imputation; see the tidy table from pool().",
      call. = FALSE
    )
  }
  if (!is_int) {
    if (!is.null(treatment_level)) {
      stop("`treatment_level` applies only to models with a treatment-by-",
        "mediator interaction in the outcome model; this model has none, so ",
        "the indirect effect is a * b at every treatment level. Drop the ",
        "argument.", call. = FALSE)
    }
    if (draws == "normal") {
      return(.ci_pooled(pooled, level = level, type = "MC", n.mc = n.mc))
    }
    .check_rmediation_df()
    .warn_few_imputations(object@m)
    return(.ci_pooled(pooled, level = level, type = "MC", n.mc = n.mc,
      df = .mc_paths(object)$df))
  }
  if (int_med) {
    # The mediated interaction (VanderWeele, 2014) is the product of two
    # coefficients, each with its own row in the pool() table.
    p <- list(est = pooled@estimates[keep], vcov = pooled@vcov[keep, keep, drop = FALSE])
    df <- list()
    if (draws == "t") {
      .check_rmediation_df()
      .warn_few_imputations(object@m)
      p <- .mc_paths(object, int_med = TRUE)
      df <- list(df = p$df)
    }
    r <- do.call(RMediation::ci, c(list(p$est, Sigma = p$vcov, quant = ~ a * theta3,
      alpha = 1 - level, type = "MC", n.mc = n.mc), df))
    return(list(CI = r[[1L]], Estimate = r$Estimate, SE = r$SE, MC.Error = r$MCError,
      Estimand = "a * theta3"))
  }
  if (is.null(treatment_level)) {
    stop("The outcome model has a treatment-by-mediator interaction, so the ",
      "indirect effect a * (b + theta3 * x) depends on the treatment level x. ",
      "Set `treatment_level` (for a 0/1 treatment, 1 gives the total natural ",
      "indirect effect and 0 the pure natural indirect effect).", call. = FALSE)
  }
  if (!is.numeric(treatment_level) || length(treatment_level) != 1L ||
      !is.finite(treatment_level)) {
    stop("`treatment_level` must be a single finite number.", call. = FALSE)
  }
  if (draws == "normal") {
    keep <- c("a", "b", "theta3")
    quant <- eval(bquote(~ a * (b + theta3 * .(treatment_level))))
    r <- RMediation::ci(pooled@estimates[keep],
      Sigma = pooled@vcov[keep, keep, drop = FALSE], quant = quant,
      alpha = 1 - level, type = "MC", n.mc = n.mc
    )
  } else {
    .check_rmediation_df()
    .warn_few_imputations(object@m)
    p <- .mc_paths(object, treatment_level)
    r <- RMediation::ci(p$est, Sigma = p$vcov, quant = ~ a * b,
      alpha = 1 - level, type = "MC", n.mc = n.mc, df = p$df
    )
  }
  list(
    CI = r[[1L]], Estimate = r$Estimate, SE = r$SE, MC.Error = r$MCError,
    Estimand = paste0("a * (b + theta3 * ", format(treatment_level), ")")
  )
}

# The two paths whose product is the indirect effect: a, and b (x = NULL) or the
# sum b + theta3 * x (an X:M model). Estimates, total covariance and Rubin df.
# For `int_med` they are a and theta3, and b is not read.
.mc_paths <- function(object, x = NULL, int_med = FALSE) {
  tt <- object@tidy_table
  if (is.null(tt$df)) {
    stop("This pooled result has no degrees of freedom (it was made by an old ",
      "version of missingmed). Call pool() on the fit again, or use ",
      "draws = \"normal\".", call. = FALSE)
  }
  est <- object@pooled@estimates
  if (int_med) {
    keep <- c("a", "theta3")
    return(.mc_check_df(list(est = est[keep], vcov = object@cov_total[keep, keep, drop = FALSE],
      df = c(a = tt$df[tt$term == "a"], theta3 = tt$df[tt$term == "theta3"]))))
  }
  df <- c(a = tt$df[tt$term == "a"], b = tt$df[tt$term == "b"])
  keep <- c("a", "b", if (!is.null(x)) "theta3")
  # Rows: the two paths; columns: the coefficients they are made of.
  J <- rbind(a = c(1, 0, 0), b = c(0, 1, x %||% 0))[, seq_along(keep), drop = FALSE]
  form <- function(V) J %*% V[keep, keep, drop = FALSE] %*% t(J)
  vcov <- form(object@cov_total)
  if (!is.null(x)) {
    # The complete-data df is the one .pool_wald() uses for theta3: n minus the
    # number of outcome-model coefficients, or Inf for a nonlinear `yreg`.
    dfcom <- .dfcom_y(object)
    m <- object@m
    lambda <- (1 + 1 / m) * form(object@cov_between)["b", "b"] / vcov["b", "b"]
    df[["b"]] <- if (m == 1) dfcom else .rubin_df(lambda, m, dfcom)
  }
  .mc_check_df(list(est = drop(J %*% est[keep]), vcov = vcov, df = df))
}

.mc_check_df <- function(paths) {
  df <- paths$df
  # A path fixed in a lavaan model (`Y ~ 1*M`) has no variance, so no df: it is
  # a constant, which Inf leaves alone.
  df[diag(paths$vcov) == 0] <- Inf
  bad <- names(df)[is.na(df) | df <= 0]
  if (length(bad)) {
    stop("The pooled result has no degrees of freedom for ",
      paste0("`", bad, "`", collapse = ", "), "; see the `df` column of its tidy ",
      "table. Use draws = \"normal\" for an interval that does not need them.",
      call. = FALSE)
  }
  paths$df <- df
  paths
}

# Rubin's df can be close to 1 with so few imputations, and the t intervals are
# then very wide. One imputation (`method = "ipw"`) has no such df. The class
# lets sensitivity_mnar() warn once instead of once per rung.
.warn_few_imputations <- function(m) {
  if (m > 1 && m < 5) {
    rlang::warn(paste0("The interval comes from ", m, " imputations. With fewer ",
      "than 5, its degrees of freedom can be very low and the interval very wide ",
      "and unstable. Impute at least 20 datasets."),
      class = "missingmed_few_imputations")
  }
}

# The complete-data df of the outcome model. A result pooled by missingmed 0.15.1
# or earlier does not hold it: count all rows and coefficients, as it did.
.dfcom_y <- function(object) {
  if (.outcome_link(object) != "identity") return(Inf)
  df <- if (S7::prop_exists(object, "dfcom_y")) object@dfcom_y
  if (length(df)) df else object@pooled@n_obs - sum(startsWith(names(object@pooled@estimates), "y_"))
}

# A result pooled by missingmed 0.12.0 or earlier has no `outcome_link`; its
# table holds the df of that version, so it keeps that version's rule.
.outcome_link <- function(object) {
  link <- if (S7::prop_exists(object, "outcome_link")) object@outcome_link
  link %||% "identity"
}

# RMediation versions without the `df` argument ignore it, which would return
# the normal interval under the t label.
.rmediation_has_df <- function() {
  "df" %in% names(formals(RMediation::ci_mediation_data))
}
.check_rmediation_df <- function() {
  if (!.rmediation_has_df()) {
    stop("The t draws need a newer RMediation than the installed ",
      utils::packageVersion("RMediation"), ". Update RMediation, or use ",
      "draws = \"normal\".", call. = FALSE)
  }
}
