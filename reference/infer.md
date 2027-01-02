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
  and `treatment_level` (for `"mc"` with `effect = "indirect"` on a
  model with an `X:M` term, and only there: the treatment level \\x\\ at
  which the indirect effect \\a (b + \theta_3 x)\\ is evaluated, that
  is, the effect of a one-unit increase in X through M with X held at
  \\x\\ in the outcome model. For a 0/1 treatment, `1` gives the total
  natural indirect effect and `0` the pure natural indirect effect.
  Required there; otherwise an error, or for `"mbco"` ignored with a
  warning), `draws` (for `"mc"`: `"t"` (default) or `"normal"`; must be
  named), and `variance` (for `"mbco"`, except with lavaan models:
  `"equal"` (default) or `"by_treatment"`, one error variance per
  treatment group; must be named; see
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)),
  and `effect` (for `"mc"`: `"indirect"` (default) or, for a model with
  an `X:M` term, `"int_med"`, the mediated interaction \\a \theta_3\\;
  must be named, and `"int_med"` takes no `treatment_level`). Any other
  argument is an error, so a misspelled one (say `conf.level`) is not
  silently dropped.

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
  Each path is drawn from a t distribution with the Rubin degrees of
  freedom that
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  reports for it, keeping the pooled correlation of the paths; see
  "Draws for the Monte Carlo interval" below. When the outcome model has
  a treatment-by-mediator interaction (`Y ~ X * M + ...`), the indirect
  effect is \\a (b + \theta_3 x)\\, which depends on the treatment level
  \\x\\; set `treatment_level` to choose it. The interval then comes
  from
  [`RMediation::ci()`](https://data-wise.github.io/rmediation/reference/ci.html)
  on the pooled estimates and pooled covariance of \\a\\ and \\b +
  \theta_3 x\\, and the second path has the degrees of freedom of that
  sum. With a non-identity link (`family_m` or `family_y` binomial,
  poisson, ..., or a `yreg` such as `"logistic"` in `engine_args`) the
  interval is for a product of paths, each on the link scale of its own
  model, and a warning of class `missingmed_link_scale_warning` says so
  once per session.

- `type = "mbco"` — **D4-stacked MBCO** likelihood-ratio test of \\H_0:
  a b = 0\\ (with an `X:M` term, \\a = 0\\ or \\b = \theta_3 = 0\\),
  computed from the per-imputation datasets (MBCO does not commute with
  Rubin's rules; see
  [`per_imputation_list()`](https://data-wise.github.io/missingmed/reference/per_imputation_list.md)).
  For `engine = "glm"` and `"regmedint"` it uses the rows that are
  complete in every model variable, as
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  does, and stops if these rows, or the rows where a term such as
  `log(C)` is defined, differ between imputations. The engine is
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md);
  see there for `ariv`, the branch diagnostics and the cost. Every
  imputation is refit without weights, by the algorithm of
  [`stats::glm()`](https://rdrr.io/r/stats/glm.html) or, for a normal
  model with `variance = "by_treatment"`, with one error variance per
  treatment group. So `weights`, `offset`, `subset`, `na.action` and
  `method` in `fit_args` are an error here; use `type = "mc"` for such
  fits. With `engine = "regmedint"`, so is a `yreg`, `mreg`,
  `interaction` or `cvar` in `engine_args` that disagrees with the
  families (including the link) and formulas given to
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md).
  Models that regmedint cannot fit (an
  [`offset()`](https://rdrr.io/r/stats/offset.html), a removed
  intercept, a transformed outcome or a non-default link) stop before
  this test, in
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  or [`run()`](https://data-wise.github.io/missingmed/reference/run.md).
  A fit saved by missingmed 0.11.3 or earlier is not checked again: call
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  again. The test uses no standard errors. If the fit has robust ones
  (`se_type = "sandwich"` in `fit_args`, or a robust `se` for lavaan), a
  warning of class `missingmed_mbco_robust_se_warning` says that the
  test ignores them; the result is the same as without them. There is no
  warning with `variance = "by_treatment"` if both models are normal. At
  least two imputations are required. It also works for
  `engine = "lavaan"` fits (including a latent mediator), with medfit
  doing the refits: the tested paths are the structural regressions
  `mediator ~ treatment` and `outcome ~ mediator`. Only
  `estimator = "ML"` (the default) is supported; `MLR`, `MLM`, `WLSMV`,
  `group`, `ordered`, `sampling.weights` and `method = "ipw"` are
  refused, naming the option. A refit that did not converge stops the
  test, naming the dataset, the branch and the model. So does a null
  model with a higher likelihood than the full model. SEM MBCO validates
  medfit's version-1 outcome ledgers for the full fit and both nulls
  before pooling. Missing, unknown, incomplete or mismatched evidence
  stops inference. A validated retained null likelihood can be pooled
  and the warning names the dataset and the affected null. An escaping
  fit error stops inference. SEM MBCO refits with medfit;
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  still uses lavaan. MBCO ignores `std.lv`, `std.ov = FALSE`, `fixed.x`,
  `conditional.x`, `meanstructure`, `information`, `missing`, `se` (with
  a warning if it is robust) and `test`, and always uses
  `fixed_x = FALSE`. `std.ov = TRUE` is refused because standardizing
  observed variables can change equality-constrained models; this
  restriction applies to SEM MBCO. All other options (including
  `control`, `auto.*` and `likelihood`) are refused. Nonlinear/bounded
  constraints and singular variance nulls are unsupported. Model columns
  must be numeric or two-level factors; the treatment must be numeric.
  The [`c()`](https://rdrr.io/r/base/c.html) and `label()` modifiers and
  multi-lhs regressions are refused. SEM refit notices name the affected
  datasets in one warning that inherits their condition classes. A
  handler that muffles one of those classes muffles the entire combined
  warning.

## The mediated interaction (`int_med`)

In a model with an `X:M` term, `effect = "int_med"` gives the interval
for \\a \theta_3\\, for a one-unit increase in the treatment. With
normal models it is the mediated interaction of VanderWeele (2014): the
part of the indirect effect that comes from the interaction, or the
total natural indirect effect (`treatment_level = 1`) minus the pure one
(`treatment_level = 0`). With a `yreg` such as `"logistic"` it is the
same product of coefficients on the link scale, which need not equal
that difference.

It does not depend on where the treatment has its zero, if the
intercepts and main effects of both models are estimated freely. It does
depend on the unit of the treatment: with the treatment in half units it
is a quarter as large.

The draws are those of the next section, for \\a\\ and \\\theta_3\\. In
a simulation with the mediator missing for about a third of the cases, 5
or 20 imputations and `n` of 100 or 300, 95% intervals covered the true
value in 94.5% to 100% of datasets. For the positive effects simulated,
most misses were intervals that ended below the true value. `Estimate`
is the mean of the simulated products under normal draws. Apart from
simulation error that is \\a \theta_3\\ plus the pooled covariance of
the two, so it can differ from the `int_med` row of
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md).

## Draws for the Monte Carlo interval

With few imputations and many missing values, the pooled standard errors
are uncertain, and normal draws ignore that. missingmed 0.11.5 and
earlier used normal draws; `draws = "normal"` still does. In a
simulation with 40% to 50% missing values in most settings, 95%
intervals missed the true effect in up to about 8% of datasets with
normal draws and 6% with t draws at 5 imputations, and in up to about 6%
with either kind at 20.

The t intervals are wider, so they find real effects less often in small
samples. With `a = b = 0.39` and `n = 50`, the interval excluded zero in
11% of datasets instead of 16% at 20 imputations, and in 9% instead of
17% at 5. With `n = 100` it was 43% instead of 49% at 20, and 32%
instead of 45% at 5. At `n = 200` and above the loss was at most about 2
points at 20 imputations. Use at least 20 imputations: three were too
few with either kind of draw. With 2 to 4 imputations the t intervals
can be very wide, and `infer()` warns.

We know of no published study of this construction for a product of
paths. The simulations covered `glm` fits to multiply imputed data with
a Gaussian, binary or count (Poisson) outcome, Gaussian `glm` fits with
an `X:M` term, lavaan fits with observed variables, and
`method = "ipw"`, which has no imputations and uses the degrees of
freedom of the weighted regressions (5.2% with normal draws and 4.8%
with t draws at worst). Latent mediators, and `method = "ipw"` with an
`X:M` term, were not simulated. A path fixed in a lavaan model has no
degrees of freedom and stays constant. `Estimate`, `SE` and `MC.Error`
describe normal draws in both cases, because a t distribution with 2 or
fewer degrees of freedom has no variance.

## References

VanderWeele, T. J. (2014). A unification of mediation and interaction: a
4-way decomposition. *Epidemiology*, *25*(5), 749–761.
[doi:10.1097/EDE.0000000000000121](https://doi.org/10.1097/EDE.0000000000000121)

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
imp <- mice::mice(d, m = 5, method = "norm", printFlag = FALSE, seed = 1)
fit <- run(set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M"
))
# A 95% Monte Carlo interval (the default type)
infer(fit, type = "mc", n.mc = 1e4)$CI
#> [1] 0.04454319 0.28354164
# The MBCO test
r <- infer(fit, type = "mbco", ariv = "fixed")
r
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 5 imputations)
#>   D4 = 14.24 on F(1, 32.32), p = 0.0006523
#>   r4 = 0.5427 (ariv = "fixed") | d_S = 21.96 
#>   stacked constrained fit: b = 0 branch
#>   imputations on the a = 0 branch: 20% (mixed)
r[["p"]]
#> [1] 0.0006522954
# With an X:M term: the effect at one treatment level, and the mediated interaction.
# (In a real analysis, the imputation model must allow for the interaction.)
fit_xm <- run(set_md_mediation(imp, Y ~ X * M + C, M ~ X + C,
  treatment = "X", mediator = "M"
))
infer(fit_xm, treatment_level = 1, n.mc = 1e4)$CI
#>      2.5 %     97.5 % 
#> 0.04810895 0.32505794 
infer(fit_xm, effect = "int_med", n.mc = 1e4)$CI
#>       2.5 %      97.5 % 
#> -0.03102435  0.08758857 
```
