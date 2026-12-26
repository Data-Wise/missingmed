# Inference on the indirect effect under multiple imputation

Computes inference for the indirect (mediated) effect from a fitted
missingmed pipeline, dispatching to one of two engines:

## Usage

``` r
infer(object, ...)
```

## Arguments

- object:

  An
  [MDMediationFit](https://data-wise.github.io/missingmed/reference/MDMediationFit.md)
  (supports both `"mc"` and `"mbco"`) or an
  [MDMediationResult](https://data-wise.github.io/missingmed/reference/MDMediationResult.md)
  (supports `"mc"`).

- ...:

  Method arguments: `type` (inference type, `"mc"` (default) or
  `"mbco"`), `level` (confidence level for `"mc"`; defaults to the
  object's `@conf_level`, itself `0.95` unless set in
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)),
  `n.mc` (Monte-Carlo draws for `"mc"`, default `1e5`), and `ariv` (for
  `"mbco"`: `"fixed"` (default) tests every imputation on the branch the
  stacked constrained fit chose; `"own"` uses each imputation's own
  winning branch, matches the `D4` and `r4` of missingmed 0.4.0 on
  full-rank designs, and can be liberal at high missingness; see
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)),
  and `treatment_level` (for `"mc"` on a model with an `X:M` term, and
  only there: the treatment level \\x\\ at which the indirect effect \\a
  (b + \theta_3 x)\\ is evaluated, that is, the effect of a one-unit
  increase in X through M with X held at \\x\\ in the outcome model. For
  a 0/1 treatment, `1` gives the total natural indirect effect and `0`
  the pure natural indirect effect. Required for such models; an error
  otherwise). Any other argument is an error, so a misspelled one (say
  `conf.level`) is not silently dropped.

## Value

For `"mc"`, the list returned by
[`RMediation::ci_mediation_data()`](https://data-wise.github.io/rmediation/reference/ci_mediation_data.html)
(`CI`, `Estimate`, `SE`, `MC.Error`); for a model with an `X:M` term,
the same elements plus `Estimand`, the formula the interval is for. For
`"mbco"`, an
[MbcoMIResult](https://data-wise.github.io/missingmed/reference/MbcoMIResult.md):
the named numeric `c(D4, p, r4, nu, d_S)` (index it with `r["p"]` or
`r[["p"]]`) with the branch diagnostics as properties.

## Details

- `type = "mc"` — Monte-Carlo / distribution-of-the-product confidence
  interval via
  [`RMediation::ci_mediation_data()`](https://data-wise.github.io/rmediation/reference/ci_mediation_data.html)
  applied to the **pooled** named
  [medfit::MediationData](https://data-wise.github.io/medfit/reference/MediationData.html).
  The draws are normal and do not use Rubin's degrees of freedom, so the
  interval can be too narrow with few imputations and many missing
  values. Use at least 20 imputations. When the outcome model has a
  treatment-by-mediator interaction (`Y ~ X * M + ...`), the indirect
  effect is \\a (b + \theta_3 x)\\, which depends on the treatment level
  \\x\\; set `treatment_level` to choose it. The interval then comes
  from
  [`RMediation::ci()`](https://data-wise.github.io/rmediation/reference/ci.html)
  on the pooled estimates and pooled covariance of \\(a, b, \theta_3)\\.
  With a non-identity link (`family_m` or `family_y` binomial, poisson,
  ...) the interval is on that link scale, and a warning of class
  `missingmed_link_scale_warning` says so once per session.

- `type = "mbco"` — **D4-stacked MBCO** likelihood-ratio test of \\H_0:
  a b = 0\\, computed from the per-imputation datasets (MBCO does not
  commute with Rubin's rules; see
  [`per_imputation_list()`](https://data-wise.github.io/missingmed/reference/per_imputation_list.md)).
  The engine is
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md);
  see there for `ariv`, the branch diagnostics and the cost. Every
  imputation is refit with an unweighted
  [`stats::glm()`](https://rdrr.io/r/stats/glm.html), so `weights`,
  `offset`, `subset`, `na.action` and `method` in `fit_args` are an
  error here; use `type = "mc"` for such fits. With
  `engine = "regmedint"`, so is a `yreg`, `mreg`, `interaction` or
  `cvar` in `engine_args` that disagrees with the families (including
  the link) and formulas given to
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md).
  Models that regmedint cannot fit (an
  [`offset()`](https://rdrr.io/r/stats/offset.html), a removed
  intercept, a transformed outcome or a non-default link) stop before
  this test, in
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  or [`run()`](https://data-wise.github.io/missingmed/reference/run.md).
  A fit saved by missingmed 0.11.3 or earlier is not checked again: call
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  again. At least two imputations are required. It also works for
  `engine = "lavaan"` fits (including a latent mediator), with medfit
  doing the refits: the tested paths are the structural regressions
  `mediator ~ treatment` and `outcome ~ mediator`. Only
  `estimator = "ML"` (the default) is supported; `MLR`, `MLM`, `WLSMV`,
  `group`, `ordered`, `sampling.weights` and `method = "ipw"` are
  refused, naming the option. A refit that did not converge stops the
  test, naming the dataset, the branch and the model. With medfit \>=
  0.19.0, SEM MBCO validates the version-1 outcome ledgers for the full
  fit and both nulls before pooling. Missing, unknown, incomplete or
  mismatched evidence stops inference. A validated retained null
  likelihood can be pooled and the warning names the dataset and the
  affected null. An escaping fit error stops inference. The guarded
  affine path on older medfit builds requires an upgrade for typed
  covariance retention. An unattributed improper-null warning still
  requires matching diagnostic refits. SEM MBCO requires medfit \>=
  0.14.0;
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  still uses lavaan. MBCO ignores `std.lv`, `std.ov = FALSE`, `fixed.x`,
  `conditional.x`, `meanstructure`, `information`, `missing`, `se` and
  `test`, and always uses `fixed_x = FALSE`. `std.ov = TRUE` is refused
  because standardizing observed variables can change
  equality-constrained models; this restriction applies to SEM MBCO. All
  other options (including `control`, `auto.*` and `likelihood`) are
  refused. Nonlinear/bounded constraints and singular variance nulls are
  unsupported. Model columns must be numeric or two-level factors; the
  treatment must be numeric. The [`c()`](https://rdrr.io/r/base/c.html)
  and `label()` modifiers and multi-lhs regressions are refused. SEM
  refit notices name the affected datasets in one warning that inherits
  their condition classes. A handler that muffles one of those classes
  muffles the entire combined warning. Unattributed improper null
  notices trigger separate diagnostic refits, which must match both
  reported likelihood ratios before assigning branch labels. Unresolved
  attribution stops inference rather than guessing warning order.

## See also

[`run()`](https://data-wise.github.io/missingmed/reference/run.md),
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md),
[`per_imputation_list()`](https://data-wise.github.io/missingmed/reference/per_imputation_list.md),
[`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)

## Examples

``` r
set.seed(1)
n <- 200
d <- data.frame(X = rnorm(n), C = rnorm(n))
d$M <- 0.4 * d$X + 0.3 * d$C + rnorm(n)
d$Y <- 0.3 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
d$M[sample(n, 30)] <- NA
d$Y[sample(n, 30)] <- NA
imp <- mice::mice(d, m = 3, method = "norm", printFlag = FALSE, seed = 1)
fit <- run(set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M"
))
r <- infer(fit, type = "mbco", ariv = "fixed")
r
#> <MbcoMIResult> D4-stacked MBCO test of H0: a*b = 0 (m = 3 imputations)
#>   D4 = 17.65 on F(1, 723.4), p = 2.985e-05
#>   r4 = 0.0555 (ariv = "fixed") | d_S = 18.63 
#>   stacked constrained fit: b = 0 branch
#>   imputations on the a = 0 branch: 0% (not mixed)
r[["p"]]
#> [1] 2.985434e-05
```
