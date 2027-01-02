#' Set up a mediation analysis with missing data (MI or IPW)
#'
#' Constructs an [MDMediationData] object: the entry point of the missingmed S7
#' pipeline. It records a **medfit-style mediation specification** (outcome and
#' mediator formulas plus the treatment/mediator roles) together with the data.
#' Fitting is delegated to [medfit::fit_mediation()] downstream by [run()]. It is
#' the S7 successor of the S4 `set_sem()` constructor (removed in 0.7.0).
#'
#' Two estimators share the interface (`method`):
#' * `"mi"` — `data` is a [mice::mids] object; [run()] fits every imputation.
#' * `"ipw"` — `data` is a raw `data.frame`; [run()] reweights the complete cases
#'   by inverse missingness probability and fits once.
#'
#' @details
#' The model is validated before anything is fit. Formulas are first expanded
#' against the data, so `Y ~ .` is checked as the model that [run()] fits.
#' `set_md_mediation()` refuses:
#' * a one-sided formula, or a `treatment`/`mediator` that is not a single
#'   variable name;
#' * a variable in either formula that is neither a column of the data nor
#'   defined in the formula's environment (the treatment and mediator must be
#'   columns);
#' * a `formula_m` whose response is not the bare `mediator` column (a
#'   transform such as `log(M)` needs its own column), or a `formula_y` whose
#'   response involves the mediator;
#' * a `treatment` that is not a main effect of `formula_m` and of
#'   `formula_y`, or a `mediator` that is not a main effect of `formula_y`;
#' * any other term involving the treatment or mediator. Both enter only as
#'   main effects, plus, in `formula_y` only, one treatment-by-mediator
#'   interaction (`X:M`, `M:X` or from `X * M`). Products such as `X:C`,
#'   `M:W` or `X:M:W`, transforms such as `I(X^2)`, `poly(X, 2)` or `log(M)`,
#'   and offsets involving either variable are refused. For moderated models,
#'   [mbco_d4()] tests the indirect effect on the completed datasets;
#' * a character mediator, or a factor mediator that the model cannot use, such as one
#'   with three levels; see the `mediator` argument;
#' * an `X:M` term when `family_y` or `family_m` is not Gaussian with an
#'   identity link;
#' * a treatment column that is not numeric. Factor, character and logical
#'   treatments must be recoded to numeric (0/1 for a binary treatment);
#' * a `treatment` or `mediator` that is not a syntactic R name (such as
#'   `"my M"`), which medfit cannot fit. Covariates may have any name;
#' * an `engine` other than `"glm"`, or `"regmedint"` with medfit >= 0.4.0 and
#'   `method = "mi"` (regmedint takes no case weights);
#' * with `engine = "regmedint"`: an `offset()`, a removed intercept, a
#'   transformed outcome such as `log(Y)`, or a link other than the default.
#'   medfit older than 0.27.0 silently fitted another model for these, so
#'   missingmed stops (for the link, in [run()]); newer versions stop on
#'   their own;
#' * with `engine = "glm"` and medfit older than 0.27.0: an `offset()` in
#'   `formula_m` together with an `X:M` term, because those versions return a
#'   wrong direct effect. An `offset` in `fit_args` is refused by [run()];
#' * a `weight_formula` that is not `NULL`, a formula or a named list of
#'   formulas, that has a `.` or an `offset()`, or that uses a variable found neither in
#'   the data nor in its environment.
#'
#' @param data For `method = "mi"`, a [mice::mids] object; for `method = "ipw"`,
#'   a `data.frame` (may contain `NA`s; complete cases are reweighted).
#' @param formula_y Outcome model formula (e.g. `Y ~ X + M + C`). Not used with
#'   `engine = "lavaan"`.
#' @param formula_m Mediator model formula (e.g. `M ~ X + C`). Not used with
#'   `engine = "lavaan"`.
#' @param treatment Name of the treatment/exposure variable.
#' @param mediator Name of the mediator variable: numeric, logical, or (for `engine = "glm"`) a
#'   factor with two levels. A logical mediator is fitted as 0/1 (its imputed values must be binary,
#'   as from the mice method `"logreg"`). So is a factor, with 1 for the second level, as
#'   [stats::glm()] reads a binary response; the two models do not use its contrasts.
#'   The results are those of the same completed data coded 0/1, and with
#'   `method = "ipw"` of the same weights: the weight models use the variable as it is. A factor
#'   needs a binomial or quasibinomial `family_m`, and cannot be used with an `X:M` term: code it
#'   0/1 for that. `engine = "lavaan"` has its own rules for factors and logical variables.
#' @param engine Fitting engine: `"glm"` (default), `"regmedint"` (needs
#'   medfit 0.4.0 or later and the regmedint package; `method = "mi"` only), or
#'   `"lavaan"`
#'   (a structural equation model given as `model` syntax instead of formulas;
#'   with `method = "ipw"` too: complete cases are weighted and the SEs are
#'   robust).
#' @param family_y,family_m `stats::family` objects for the outcome and mediator
#'   models. Default `stats::gaussian()`. Each path is on the link scale of its own model: with
#'   `family_m = binomial()`, `a` is a difference in log odds.
#' @param method Estimator axis: `"mi"` (default) or `"ipw"`.
#' @param mechanism `r lifecycle::badge("deprecated")` The pipeline estimates under MAR regardless,
#'   so this argument never changed behavior. Passing `"mnar"` warns and is
#'   ignored. Use [sensitivity_mnar()] to assess departures from MAR; it sets
#'   `mechanism = "mnar"` on the objects it creates.
#' @param weight_formula (IPW) Missingness model: `NULL` (default), a single
#'   `formula`, or a named `list` of per-variable formulas. `NULL` and a list fit a
#'   sequential (chain-rule) model, P(V1 observed) x P(V2 observed | V1 observed)
#'   x ..., each factor on the rows where the earlier variables are observed.
#'   `NULL` orders the incomplete model variables by ascending share of missing
#'   values and predicts with the fully observed model variables; a list gives the
#'   order (its names) and the predictors (its formulas). A single formula fits
#'   **one** model for "every model variable is observed", which is right when the
#'   variables go missing together and in general biased when they go missing separately.
#'   With one incomplete variable the three agree if they have the same predictors and
#'   intercept setting. A formula can remove the intercept
#'   (`~ 0 + X`), but cannot have an `offset()`.
#' @param weight_stabilize (IPW) Use stabilized weights? Default `TRUE`.
#' @param weight_trim (IPW) Upper quantile to cap weights; `1` (default) = none.
#' @param se_type (IPW) `"sandwich"` (default, HC robust) or `"model"`. Ignored for
#'   `method = "mi"`. For robust standard errors there, use
#'   `fit_args = list(se_type = "sandwich")` with `engine = "glm"`, or
#'   `fit_args = list(se = "robust")` with `engine = "lavaan"`.
#' @param model (`engine = "lavaan"`) lavaan model syntax, a single string, for
#'   example `"M ~ a*X + C\nY ~ b*M + cp*X + C"`. A latent mediator
#'   (`"Mlat =~ m1 + m2 + m3"`) is allowed. Must be `NULL` for other engines.
#'   The paths are found by role (`treatment`, `mediator`, `outcome`), not by
#'   label. The labels `a`, `b` and `c_prime` are the names the pooled estimates
#'   use for the three structural paths, so each may only label its own path
#'   (`mediator ~ treatment`, `outcome ~ mediator`, `outcome ~ treatment`); on
#'   any other path it is an error.
#' @param outcome Name of the outcome variable. Required for
#'   `engine = "lavaan"`, where it must be regressed on the mediator in `model`.
#'   For the other engines it is optional: it defaults to the response of
#'   `formula_y` and, when given, must match it.
#' @param fit_args Named list of extra arguments for the engine, stored on the
#'   object and used by [run()] and [sensitivity_mnar()]. For `engine = "lavaan"`
#'   they go to [lavaan::sem()], for example `list(estimator = "MLR")`, and
#'   cannot set `model` or `data`. SEM MBCO uses medfit instead, with the strict
#'   allow-list in [infer()]; options accepted by [run()] may be refused there.
#'   For the other engines they go to
#'   [medfit::fit_mediation()] (for example `list(engine_args = list(...))` with
#'   a medfit that has it) and cannot restate what this function sets
#'   (`formula_y`, `formula_m`, `data`, `treatment`, `mediator`, `engine`,
#'   `family_y`, `family_m`).
#' @param conf_int Logical; if `TRUE`, [pool()] adds per-coefficient
#'   `conf_low` and `conf_high` columns to the pooled tidy table, at
#'   `conf_level` on Rubin's t reference. Defaults to `FALSE`. These bound
#'   single coefficients; for the indirect effect use [infer()].
#' @param conf_level Numeric in (0, 1); confidence level for `conf_int` and the
#'   default `level` of [infer()]. Defaults to `0.95`.
#'
#' @return An [MDMediationData] object.
#' @seealso [MDMediationData], [run()], [pool()], [infer()], [medfit::fit_mediation()]
#' @examples
#' set.seed(1)
#' d <- data.frame(X = rbinom(200, 1, .5), C = rnorm(200))
#' d$M <- .5 * d$X + .3 * d$C + rnorm(200)
#' d$Y <- .2 * d$X + .4 * d$M + .3 * d$C + rnorm(200)
#' d$M[sample(200, 30)] <- NA
#' # MI
#' imp <- mice::mice(d, m = 5, printFlag = FALSE, seed = 1)
#' md_mi <- set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
#'   treatment = "X", mediator = "M")
#' # IPW (raw data.frame)
#' md_ipw <- set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
#'   treatment = "X", mediator = "M", method = "ipw")
#' # A structural equation model: lavaan syntax in `model`, and the `outcome`
#' md_sem <- set_md_mediation(imp,
#'   model = "M ~ a * X + C\nY ~ b * M + cp * X + C",
#'   treatment = "X", mediator = "M", outcome = "Y", engine = "lavaan")
#' @export
set_md_mediation <- function(data, formula_y, formula_m,
                             treatment, mediator,
                             engine = "glm",
                             family_y = stats::gaussian(),
                             family_m = stats::gaussian(),
                             method = c("mi", "ipw"),
                             mechanism = c("mar", "mnar"),
                             weight_formula = NULL,
                             weight_stabilize = TRUE,
                             weight_trim = 1,
                             se_type = c("sandwich", "model"),
                             conf_int = FALSE,
                             conf_level = 0.95,
                             model = NULL,
                             outcome = NULL,
                             fit_args = list()) {
  if (missing(data)) stop("Argument 'data' is missing.", call. = FALSE)
  if (missing(treatment) || missing(mediator)) {
    stop("Both 'treatment' and 'mediator' must be supplied.", call. = FALSE)
  }
  # A name on it, as in c(x = "glm"), would be stored and shown.
  engine <- as.vector(engine)
  lav <- identical(engine, "lavaan")
  .check_engine_args(lav,
    formula_y = if (missing(formula_y)) NULL else formula_y,
    formula_m = if (missing(formula_m)) NULL else formula_m,
    model, outcome, fit_args
  )
  if (!lav && (missing(formula_y) || missing(formula_m))) {
    stop("Both 'formula_y' and 'formula_m' must be supplied.", call. = FALSE)
  }
  if (!lav) .check_glm_outcome(outcome, formula_y)
  method <- match.arg(method)
  # D1: `mechanism` is derived, not user-set. The pipeline estimates under MAR
  # regardless of what is passed here, so accepting "mnar" silently would imply
  # an estimator change that does not happen. Only sensitivity_mnar() stamps it.
  if (!missing(mechanism) && identical(match.arg(mechanism), "mnar")) {
    lifecycle::deprecate_warn(
      when = "0.3.0",
      what = I("Setting `mechanism = \"mnar\"` in `set_md_mediation()`"),
      details = c(i = paste0("It has no effect: run() estimates under MAR either way. ",
        "Use sensitivity_mnar() to assess departures from MAR; it stamps ",
        "mechanism = \"mnar\" on the objects it produces.")),
      id = "missingmed-mechanism-mnar",
      user_env = rlang::global_env()
    )
  }
  mechanism <- "mar"
  se_type <- match.arg(se_type)

  if (method == "mi" && !inherits(data, "mids")) {
    stop("'data' must be a 'mids' object when method = 'mi'.", call. = FALSE)
  }
  if (method == "ipw" && !is.data.frame(data)) {
    stop("'data' must be a data.frame when method = 'ipw'.", call. = FALSE)
  }
  if (!lav && (!inherits(formula_y, "formula") || !inherits(formula_m, "formula"))) {
    stop("'formula_y' and 'formula_m' must be formula objects.", call. = FALSE)
  }
  if (!is.logical(conf_int) || length(conf_int) != 1L || is.na(conf_int)) {
    stop("'conf_int' must be a single logical value.", call. = FALSE)
  }
  .check_engine(engine, method)
  if (conf_int && (!is.numeric(conf_level) || length(conf_level) != 1L ||
    conf_level <= 0 || conf_level >= 1)) {
    stop("'conf_level' must be a single number in (0, 1).", call. = FALSE)
  }

  if (method == "mi") {
    n_imputations <- n_imp(data)
    original_data <- mice::complete(data, action = 0L)
  } else {
    n_imputations <- 1
    original_data <- as.data.frame(data)
  }

  if (lav) {
    .check_lavaan_spec(model, treatment, mediator, outcome, fit_args,
      original_data)
    if (method == "ipw") .check_lavaan_ipw_args(fit_args, se_type)
  } else {
    .check_md_spec(formula_y, formula_m, treatment, mediator,
      family_y, family_m, original_data, engine)
  }
  .check_ipw_args(weight_formula, weight_stabilize, weight_trim, original_data,
    method)

  md <- MDMediationData(
    data = data,
    formula_y = if (lav) NULL else formula_y,
    formula_m = if (lav) NULL else formula_m,
    model = if (lav) model else character(0),
    outcome = if (lav) outcome else character(0),
    fit_args = fit_args,
    treatment = treatment,
    mediator = mediator,
    engine = engine,
    family_y = family_y,
    family_m = family_m,
    method = method,
    mechanism = mechanism,
    weight_formula = weight_formula,
    weight_stabilize = weight_stabilize,
    weight_trim = weight_trim,
    se_type = se_type,
    conf_int = conf_int,
    conf_level = conf_level,
    n_imputations = n_imputations,
    original_data = original_data
  )
  if (.has_logical_mediator(md)) lapply(data$imp[[mediator]], .as_binary, mediator = mediator)
  .check_regmedint_medfit(md)
  .check_glm_offset_medfit(md)
  md
}

# Stop for a mediator that no engine can fit, instead of inside medfit, which
# looks for a coefficient named after the mediator. TRUE if it has to be recoded
# to 0/1. A logical one is 0/1 in every model; a factor needs a binomial model.
.check_mediator_type <- function(x, mediator, engine, family_m, has_xm) {
  who <- paste0("`mediator` '", mediator, "' is a ")
  if (is.character(x)) {
    stop(who, "character column. Make it a factor with two levels, or code it 0/1, before ",
      "you impute or fit.", call. = FALSE)
  }
  if (!is.factor(x)) return(is.logical(x))
  if (anyNA(levels(x))) {
    stop(who, "factor with NA as a level, so its missing values would count as observed. ",
      "Remove that level, for example with droplevels(x, exclude = NA), before you impute or fit.",
      call. = FALSE)
  }
  if (nlevels(x) != 2L) {
    stop(who, "factor with ", nlevels(x), " level", if (nlevels(x) != 1L) "s",
      "; only a factor with two levels can be a mediator. If some levels are unused, ",
      "drop them with droplevels() before you impute or fit.", call. = FALSE)
  }
  if (engine == "regmedint") { # not identical(): `engine` can carry a name
    stop(who, "factor, and engine = \"regmedint\" needs a numeric mediator. Code it 0/1 and use ",
      "the default `family_m`", if (has_xm) " and `family_y`",
      ", or use engine = \"glm\" with `family_m = binomial()`",
      if (has_xm) " and without the interaction", ".", call. = FALSE)
  }
  if (has_xm) {
    stop(who, "factor, and a model with a treatment-by-mediator interaction needs a numeric ",
      "mediator and normal models. Code it 0/1 and use the default `family_m` and `family_y`, ",
      "or drop the interaction and set `family_m = binomial()`.", call. = FALSE)
  }
  fam <- tryCatch(.mm_family(family_m)$family, error = function(e) "")
  if (!fam %in% c("binomial", "quasibinomial")) {
    stop(who, "factor, so its model must be binomial: set `family_m = binomial()`.",
      call. = FALSE)
  }
  TRUE
}

# The data as fitted: a binary mediator as 0 for the first level (FALSE) and 1 for
# the second (TRUE), as glm() reads a binary response. The stored data keep
# their type, so that sensitivity_mnar() can impute it again with logreg.
.mediator_01 <- function(data, object) {
  x <- data[[object@mediator]]
  if (.check_mediator_type(x, object@mediator, object@engine, object@family_m,
    .formula_has_xm(object))) {
    data[[object@mediator]] <- as.numeric(x) - is.factor(x)
  }
  data
}

# The completed datasets as fitted. The imputed values of a logical mediator
# must be binary: mice::complete() makes TRUE of a value such as 0.3, and
# depending on its version uses the codes 1 and 2 of a factor. So they are made
# logical first. `data` stays as it is.
.completed_01 <- function(object) {
  mids <- object@data
  if (.has_logical_mediator(object)) {
    v <- object@mediator
    for (k in seq_along(mids$imp[[v]])) mids$imp[[v]][[k]] <- .as_binary(mids$imp[[v]][[k]], v)
  }
  lapply(mice::complete(mids, action = "all"), .mediator_01, object = object)
}
.has_logical_mediator <- function(object) {
  object@method == "mi" && object@engine != "lavaan" && is.logical(object@data$data[[object@mediator]])
}
.as_binary <- function(x, mediator) {
  # Not as.character() for numbers: options(scipen) can make it "1e+00".
  s <- if (is.numeric(x)) ifelse(x == 1, "1", ifelse(x == 0, "0", "other")) else as.character(x)
  out <- as.logical(ifelse(s %in% "1", "TRUE", ifelse(s %in% "0", "FALSE", s)))
  if (any(is.na(out) & !is.na(s))) {
    stop("`mediator` '", mediator, "' is logical and has imputed values other than TRUE and FALSE. ",
      "Impute it with method \"logreg\", or code it 0/1 before you impute.", call. = FALSE)
  }
  out
}

# Role checks shared by set_md_mediation() and mbco_d4(): two-sided formulas,
# single-name roles, the treatment predicts the mediator, the mediator predicts
# the outcome, the response of `formula_m` is the mediator and the mediator is
# not the outcome. They work on variables (all.vars()), not terms, so
# mbco_d4() keeps accepting `log(M) ~ X` and moderated models; the term-level
# rules live in .check_md_spec(). A `.` on a right-hand side is expanded
# against `data` when it is given; without data, the predictor checks for that
# formula are skipped rather than failing a model such as `Y ~ .`.
.check_roles <- function(formula_y, formula_m, treatment, mediator, data = NULL) {
  fs <- list(formula_y = formula_y, formula_m = formula_m)
  for (nm in names(fs)) {
    if (!inherits(fs[[nm]], "formula") || length(fs[[nm]]) != 3L) {
      stop("`", nm, "` must be a two-sided formula.", call. = FALSE)
    }
  }
  if (!is.null(data)) {
    formula_y <- stats::formula(stats::terms(formula_y, data = data))
    formula_m <- stats::formula(stats::terms(formula_m, data = data))
  }
  has_dot <- function(f) "." %in% all.vars(f[[3]])
  roles <- list(treatment = treatment, mediator = mediator)
  for (nm in names(roles)) {
    v <- roles[[nm]]
    if (!is.character(v) || length(v) != 1L || is.na(v) || !nzchar(v)) {
      stop("`", nm, "` must be a single variable name.", call. = FALSE)
    }
  }
  if (identical(treatment, mediator)) {
    stop("`treatment` and `mediator` are both '", treatment, "'; they must ",
      "be different variables.",
      call. = FALSE
    )
  }
  if (!has_dot(formula_m) && !treatment %in% all.vars(formula_m[[3]])) {
    stop("`treatment` '", treatment, "' is not a predictor in `formula_m`.",
      call. = FALSE
    )
  }
  if (!has_dot(formula_y) && !mediator %in% all.vars(formula_y[[3]])) {
    stop("`mediator` '", mediator, "' is not a predictor in `formula_y`.",
      call. = FALSE
    )
  }
  # A `formula_m` modeling another variable fits, but its "a path" is the
  # treatment's effect on that variable, so the indirect effect is silently
  # wrong.
  if (!identical(all.vars(formula_m[[2]]), mediator)) {
    stop("The response of `formula_m` is '", deparse1(formula_m[[2]]),
      "', but `mediator` is '", mediator, "'. `formula_m` must model the ",
      "mediator.",
      call. = FALSE
    )
  }
  if (mediator %in% all.vars(formula_y[[2]])) {
    stop("`mediator` '", mediator, "' is the response of `formula_y`; ",
      "`formula_y` must model the outcome.",
      call. = FALSE
    )
  }
  invisible(TRUE)
}

# Pre-fit validation for set_md_mediation(): .check_roles() plus the term
# grammar run() -> pool() -> infer() can estimate. Formulas are expanded
# against `data` first, so `Y ~ .` is checked as the model that will be fit.
.check_md_spec <- function(formula_y, formula_m, treatment, mediator,
                           family_y, family_m, data, engine = "glm") {
  expand <- function(f) stats::formula(stats::terms(f, data = data))
  fy <- expand(formula_y)
  fm <- expand(formula_m)
  .check_roles(fy, fm, treatment, mediator)

  # medfit backticks a non-syntactic coefficient name (`my M`) and then fails
  # to find the bare name among them, so run() could never fit this model.
  # Covariates are not looked up by name and may be called anything.
  role_vars <- c(treatment = treatment, mediator = mediator)
  for (nm in names(role_vars)) {
    v <- role_vars[[nm]]
    if (!identical(deparse(as.name(v), backtick = TRUE), v)) {
      stop("`", nm, "` '", v, "' is not a syntactic R name, which ",
        "medfit cannot fit. Rename the column (for example with ",
        "make.names()) and use the new name in both formulas.",
        call. = FALSE
      )
    }
  }

  # The treatment and mediator must be columns; other names may come from the
  # formula's environment (see .not_in_env()).
  absent <- unique(c(
    .not_in_env(setdiff(all.vars(fy), names(data)), formula_y),
    .not_in_env(setdiff(all.vars(fm), names(data)), formula_m),
    setdiff(c(treatment, mediator), names(data))
  ))
  if (length(absent)) {
    stop("Variable", if (length(absent) > 1L) "s" else "", " ",
      paste0("'", absent, "'", collapse = ", "), " not found in `data`.",
      call. = FALSE
    )
  }

  if (!identical(fm[[2]], as.name(mediator))) {
    stop("The response of `formula_m` must be the mediator column '", mediator,
      "' itself, not '", deparse1(fm[[2]]), "'. Create a transformed column ",
      "in the data and use it as `mediator` in both formulas.",
      call. = FALSE
    )
  }

  is_role <- function(s, v) identical(str2lang(s), as.name(v))
  tt <- list(formula_y = stats::terms(fy), formula_m = stats::terms(fm))
  need <- list(
    c("formula_y", treatment, "treatment"),
    c("formula_y", mediator, "mediator"),
    c("formula_m", treatment, "treatment")
  )
  for (nd in need) {
    labs <- attr(tt[[nd[1]]], "term.labels")
    if (!any(vapply(labs, is_role, logical(1), v = nd[2]))) {
      stop("`", nd[3], "` '", nd[2], "' must enter `", nd[1], "` as a main ",
        "effect.",
        call. = FALSE
      )
    }
  }

  # Term grammar: the treatment and mediator enter only as bare main effects,
  # plus, in `formula_y`, the one treatment-by-mediator product. Any other term
  # carrying them (X:C, M:W, X:M:W, I(X^2), poly(X, 2), log(M)) changes what
  # the a, b and c' coefficients mean, and the pipeline would pool them as if
  # it did not.
  roles <- c(treatment, mediator)
  has_xm <- FALSE
  for (nm in names(tt)) {
    t_nm <- tt[[nm]]
    labs <- attr(t_nm, "term.labels")
    fac <- attr(t_nm, "factors")
    for (j in seq_along(labs)) {
      if (!any(roles %in% all.vars(str2lang(labs[j])))) next
      if (is_role(labs[j], treatment) || is_role(labs[j], mediator)) next
      comps <- rownames(fac)[fac[, j] > 0]
      xm <- nm == "formula_y" && length(comps) == 2L &&
        ((is_role(comps[1], treatment) && is_role(comps[2], mediator)) ||
          (is_role(comps[1], mediator) && is_role(comps[2], treatment)))
      if (xm) {
        has_xm <- TRUE
        next
      }
      stop("Term `", labs[j], "` in `", nm, "` is not supported: the ",
        "treatment and mediator may enter only as main effects, plus one ",
        "treatment-by-mediator interaction (`", treatment, ":", mediator,
        "`) in `formula_y`. For moderated or transformed paths, test the ",
        "indirect effect with mbco_d4() on the completed datasets.",
        call. = FALSE
      )
    }
    off <- attr(t_nm, "offset")
    vars <- as.list(attr(t_nm, "variables"))[-1L]
    for (o in off) {
      if (any(roles %in% all.vars(vars[[o]]))) {
        stop("Offset `", deparse1(vars[[o]]), "` in `", nm, "` involves the ",
          "treatment or mediator, which set_md_mediation() does not support.",
          call. = FALSE
        )
      }
    }
  }

  .check_mediator_type(data[[mediator]], mediator, engine, family_m, has_xm)

  # The X:M effect a(b + theta3 x) is a product of linear-model coefficients;
  # on a nonlinear link it is not the indirect effect.
  if (has_xm) {
    fams <- list(family_y = family_y, family_m = family_m)
    for (nm in names(fams)) {
      f <- fams[[nm]]
      if (is.character(f)) f <- get(f, mode = "function", envir = parent.frame())
      if (is.function(f)) f <- f()
      ok <- inherits(f, "family") && identical(f$family, "gaussian") &&
        identical(f$link, "identity")
      if (!ok) {
        stop("A treatment-by-mediator interaction (`", treatment, ":",
          mediator, "`) in `formula_y` needs Gaussian models with an identity ",
          "link; `", nm, "` is not. Drop the interaction or use Gaussian ",
          "`family_y` and `family_m`.",
          call. = FALSE
        )
      }
    }
  }

  x <- data[[treatment]]
  if (!is.numeric(x)) {
    stop("`treatment` '", treatment, "' must be a numeric column (0/1 for a ",
      "binary treatment, or continuous), not ", class(x)[1L], ". Recode it to ",
      "numeric before calling set_md_mediation().",
      call. = FALSE
    )
  }
  invisible(TRUE)
}

# The names in `vs` (already known to be absent from the data) that the
# formula's environment does not supply either. A constant such as `k` in
# `I(C * k)` is fine, as model.frame() would find it.
.not_in_env <- function(vs, f) {
  env <- environment(f) %||% globalenv()
  # A function of the same name (stats::C) is not a value model.frame() can use.
  found <- vapply(vs, function(v) {
    exists(v, envir = env) && !is.function(get(v, envir = env))
  }, logical(1))
  vs[!found]
}

# The IPW arguments. `weight_stabilize` and `weight_trim` are checked for
# either method, as the MDMediationData validator checks `weight_trim`
# regardless (and fails obscurely on NA); `weight_formula`, which method "mi"
# ignores, only for IPW.
.check_ipw_args <- function(weight_formula, weight_stabilize, weight_trim, data,
                            method = "ipw") {
  if (!is.logical(weight_stabilize) || length(weight_stabilize) != 1L ||
    is.na(weight_stabilize)) {
    stop("`weight_stabilize` must be TRUE or FALSE.", call. = FALSE)
  }
  if (!is.numeric(weight_trim) || length(weight_trim) != 1L ||
    is.na(weight_trim) || weight_trim <= 0 || weight_trim > 1) {
    stop("`weight_trim` must be a single number in (0, 1].", call. = FALSE)
  }
  wf <- weight_formula
  if (is.null(wf) || !identical(unname(method), "ipw")) {
    return(invisible(TRUE))
  }
  # Anything else (a string, an unnamed list) used to fall through to the
  # default missingness model without a word.
  is_f <- function(x) inherits(x, "formula")
  fs <- if (is_f(wf)) {
    list(wf)
  } else if (is.list(wf) && length(wf) > 0L && !is.null(names(wf)) &&
    all(nzchar(names(wf))) && all(vapply(wf, is_f, logical(1)))) {
    wf
  } else {
    stop("`weight_formula` must be NULL, a formula (e.g. `~ X + C`), or a ",
      "named list of formulas, one per incomplete variable (e.g. ",
      "`list(M = ~ X + C)`).",
      call. = FALSE
    )
  }
  # A list naming a variable that is not a column is refused by run()
  # (.ipw_weights()), with a clear message.
  # run() builds the missingness model from the term labels without the data,
  # where `.` cannot be expanded.
  if (any(vapply(fs, function(f) "." %in% all.vars(f[[length(f)]]), logical(1)))) {
    stop("`weight_formula` cannot use `.`; list the predictors of missingness ",
      "(e.g. `~ X + C`).",
      call. = FALSE
    )
  }
  .check_weight_offset(fs)
  absent <- unique(unlist(lapply(fs, function(f) {
    rhs <- setdiff(all.vars(f[[length(f)]]), names(data))
    .not_in_env(rhs, f)
  })))
  if (length(absent)) {
    stop("`weight_formula` uses ", paste0("'", absent, "'", collapse = ", "),
      ", not found in `data`.",
      call. = FALSE
    )
  }
  invisible(TRUE)
}
