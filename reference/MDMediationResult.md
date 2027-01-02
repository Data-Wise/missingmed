# MDMediationResult: pooled mediation result (S7)

An S7 class holding the Rubin's-rules pooled mediation result. Its
defining feature is `pooled`: a single **named**
[medfit::MediationData](https://data-wise.github.io/medfit/reference/MediationData.html)
built from the pooled estimates and total variance-covariance, valid as
input to
[`RMediation::ci_mediation_data()`](https://data-wise.github.io/rmediation/reference/ci_mediation_data.html)
(path coefficients resolve by name). It is the S7 successor of the
removed S4 `PooledSEMResults` class.

## Usage

``` r
MDMediationResult(
  pooled = NULL,
  tidy_table = data.frame(),
  cov_total = NULL,
  cov_between = NULL,
  cov_within = NULL,
  m = integer(0),
  engine = "glm",
  conf_int = FALSE,
  conf_level = 0.95,
  outcome_link = "identity",
  dfcom_y = numeric(0)
)
```

## Arguments

- pooled:

  A named
  [medfit::MediationData](https://data-wise.github.io/medfit/reference/MediationData.html)
  carrying the pooled estimates and total vcov (path labels `a`, `b`,
  `c_prime`, ...).

- tidy_table:

  A data frame of pooled estimates, one row per coefficient: `term`,
  `estimate`, `std_error`, `var_w`, `var_b`, `var_tot`, and the
  Rubin-pooled Wald test `statistic`, `df` (Barnard & Rubin, 1999, using
  each model's complete-data df; infinite for binomial and poisson
  models and for a nonlinear `yreg` of `engine = "regmedint"`), `riv`
  (relative increase in variance), `fmi` (fraction of missing
  information) and `p_value`. At `m = 1` (IPW, or a single imputation)
  this is the ordinary single-fit Wald test, with `riv = fmi = 0`. The
  rows `a`, `b` and `c_prime` are aliases of `m_<treatment>`,
  `y_<mediator>` and `y_<treatment>`, and repeat their values. **The
  rows of the coefficients test individual paths, not the indirect
  effect**: `a * b` is nonlinear and its null is non-regular, so test
  mediation with
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
  (Monte Carlo CI or MBCO) instead. A model with a treatment-by-mediator
  interaction has seven more rows, one per effect; see
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md).
  For `int_med`, `pie` and `nie`, which are products of coefficients,
  `statistic`, `p_value` and the interval are `NA`.

- cov_total, cov_between, cov_within:

  The Rubin's-rules total, between-, and within-imputation covariance
  matrices, with the rows of `tidy_table`.

- m:

  Integer number of imputations pooled.

- engine:

  medfit fitting engine used (e.g. `"glm"`).

- conf_int:

  Logical; whether the tidy table carries per-coefficient `conf_low` and
  `conf_high` columns (set in
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)).

- conf_level:

  Numeric in (0, 1); confidence level.

- outcome_link:

  Link of the outcome model of `engine = "regmedint"` (`"identity"`,
  `"logit"` or `"log"`), from `yreg` in `engine_args` or from
  `family_y`; `"identity"` for other engines. It is kept here because a
  treatment-by-mediator fit from medfit does not carry it.

- dfcom_y:

  Complete-data degrees of freedom of the outcome model: `Inf` for
  lavaan, for binomial and poisson models and for a nonlinear `yreg` of
  `engine = "regmedint"`. A result that was pooled by missingmed 0.15.1
  or earlier has no such property.

## Value

An `MDMediationResult` S7 object.

## See also

[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md),
[`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
