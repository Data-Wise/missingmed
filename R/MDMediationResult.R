#' MDMediationResult: pooled mediation result (S7)
#'
#' An S7 class holding the Rubin's-rules pooled mediation result. Its defining
#' feature is `pooled`: a single **named** [medfit::MediationData] built from the
#' pooled estimates and total variance-covariance, valid as input to
#' [RMediation::ci_mediation_data()] (path coefficients
#' resolve by name). It is the S7 successor of the removed S4 `PooledSEMResults` class.
#'
#' @param pooled A named [medfit::MediationData] carrying the pooled estimates
#'   and total vcov (path labels `a`, `b`, `c_prime`, ...).
#' @param tidy_table A data frame of pooled estimates, one row per coefficient:
#'   `term`, `estimate`, `std_error`, `var_w`, `var_b`, `var_tot`, and the
#'   Rubin-pooled Wald test `statistic`, `df` (Barnard & Rubin, 1999, using each
#'   model's complete-data df; infinite for binomial and poisson models
#'   and for a nonlinear `yreg` of `engine = "regmedint"`),
#'   `riv` (relative increase in variance), `fmi` (fraction of missing
#'   information) and `p_value`. At `m = 1` (IPW, or a single imputation) this
#'   is the ordinary single-fit Wald test, with `riv = fmi = 0`. The rows `a`,
#'   `b` and `c_prime` are aliases of `m_<treatment>`, `y_<mediator>` and
#'   `y_<treatment>`, and repeat their values. **The rows of the coefficients
#'   test individual paths, not the indirect effect**: `a * b` is nonlinear and
#'   its null is non-regular, so test mediation with [infer()] (Monte Carlo CI
#'   or MBCO) instead. A model with a treatment-by-mediator interaction has seven
#'   more rows, one per effect; see [pool()]. For `int_med`, `pie` and `nie`,
#'   which are products of coefficients, `statistic`, `p_value` and the interval
#'   are `NA`.
#' @param cov_total,cov_between,cov_within The Rubin's-rules total, between-, and
#'   within-imputation covariance matrices, with the rows of `tidy_table`.
#' @param m Integer number of imputations pooled.
#' @param engine medfit fitting engine used (e.g. `"glm"`).
#' @param conf_int Logical; whether the tidy table carries per-coefficient
#'   `conf_low` and `conf_high` columns (set in [set_md_mediation()]).
#' @param conf_level Numeric in (0, 1); confidence level.
#' @param outcome_link Link of the outcome model of `engine = "regmedint"`
#'   (`"identity"`, `"logit"` or `"log"`), from `yreg` in `engine_args` or from
#'   `family_y`; `"identity"` for other engines. It is kept here because a
#'   treatment-by-mediator fit from medfit does not carry it.
#' @param dfcom_y Complete-data degrees of freedom of the outcome model:
#'   `Inf` for lavaan, for binomial and poisson models and for a nonlinear `yreg` of
#'   `engine = "regmedint"`. A result that was pooled by
#'   missingmed 0.15.1 or earlier has no such property.
#'
#' @return An `MDMediationResult` S7 object.
#' @seealso [pool()], [infer()]
#' @export
#' @name MDMediationResult
MDMediationResult <- S7::new_class(
  "MDMediationResult",
  package = "missingmed",
  properties = list(
    pooled = S7::class_any,
    tidy_table = S7::new_property(S7::class_data.frame, default = quote(data.frame())),
    cov_total = S7::class_any,
    cov_between = S7::class_any,
    cov_within = S7::class_any,
    m = S7::class_numeric,
    engine = S7::new_property(S7::class_character, default = "glm"),
    conf_int = S7::new_property(S7::class_logical, default = FALSE),
    conf_level = S7::new_property(S7::class_numeric, default = 0.95),
    outcome_link = S7::new_property(S7::class_character, default = "identity"),
    dfcom_y = S7::new_property(S7::class_numeric, default = numeric(0))
  ),
  validator = function(self) {
    if (length(self@conf_level) != 1L || is.na(self@conf_level) ||
      self@conf_level <= 0 || self@conf_level >= 1) {
      return("@conf_level must be a single number in (0, 1).")
    }

    if (length(self@m) != 1L || is.na(self@m) || self@m < 1) {
      return("@m must be a single positive number of imputations.")
    }
    if (length(self@outcome_link) != 1L || !self@outcome_link %in% c("identity", "logit", "log")) {
      return("@outcome_link must be \"identity\", \"logit\" or \"log\".")
    }
    # print(), summary() and infer() all read the pooled paths.
    if (!.is_path_fit(self@pooled)) {
      return("@pooled must be a medfit mediation fit (an S7 object with @a_path and @b_path).")
    }
    NULL
  }
)

S7::S4_register(MDMediationResult)
