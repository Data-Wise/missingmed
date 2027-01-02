# D4-stacked MBCO test of an indirect effect across imputed datasets

Tests \\H_0: a b = 0\\ with the model-based constrained optimization
(MBCO) likelihood-ratio statistic, pooled across multiply imputed
datasets with the D4 rule (Chan & Meng, 2022; Grund, Lüdtke & Robitzsch,
2023). This is the engine behind
`infer(<MDMediationFit>, type = "mbco")`, exported so that other
packages can call it on a plain list of completed datasets.

## Usage

``` r
mbco_d4(
  implist,
  formula_y,
  formula_m,
  family_y = stats::gaussian(),
  family_m = stats::gaussian(),
  treatment,
  mediator,
  ariv = c("fixed", "own"),
  model = NULL,
  outcome = NULL,
  fit_args = list(),
  variance = c("equal", "by_treatment")
)
```

## Arguments

- implist:

  A list of at least two completed data frames, e.g.
  `mice::complete(imp, "all")`. They must share the same columns (in any
  order) and number of rows, contain the treatment and mediator, and
  have no missing values in the model variables. A term that is
  undefined for some values, such as `log(C)` with `C < 0`, should be
  undefined in the same rows of each: unlike
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md),
  this function does not check it.

- formula_y, formula_m:

  Outcome and mediator model formulas. The response of `formula_m` must
  involve the mediator and nothing else (`M` or a transform such as
  `log(M)`), and the mediator may not appear in the response of
  `formula_y`.

- family_y, family_m:

  [`stats::family()`](https://rdrr.io/r/stats/family.html) objects for
  the two models (default
  [`stats::gaussian()`](https://rdrr.io/r/stats/family.html)); models
  are fit as by [`stats::glm()`](https://rdrr.io/r/stats/glm.html),
  except normal models with `variance = "by_treatment"`.

- treatment, mediator:

  Names of the treatment and mediator variables.

- ariv:

  `"fixed"` (default) or `"own"`; see Details.

- model, outcome, fit_args:

  For a lavaan SEM, in place of `formula_y`, `formula_m` and the
  families: a lavaan model syntax string, the outcome variable name, and
  a named list of lavaan options (as in
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)).
  `model` cannot be combined with the formula or family arguments. The
  tested paths are the regressions `mediator ~ treatment` (a) and
  `outcome ~ mediator` (b); a latent mediator uses its structural rows,
  and its measurement model and any direct effects of its indicators on
  the outcome stay free. Only `estimator = "ML"` (the default) is
  supported, with no `group`, `ordered` or `sampling.weights`. Refitting
  uses medfit, not lavaan's optimizer. A robust `se` is ignored with a
  warning. The other ignored options and syntax restrictions are
  described in
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md).
  `fit_args` must be a list: use
  [`list()`](https://rdrr.io/r/base/list.html), not `NULL`.

- variance:

  `"equal"` (default) gives each normal model one error variance.
  `"by_treatment"` gives it one per treatment group; see *Unequal error
  variances* in Details.

## Value

An
[MbcoMIResult](https://data-wise.github.io/missingmed/reference/MbcoMIResult.md):
the named numeric `c(D4, p, r4, nu, d_S)` with the branch diagnostics as
properties.

## Details

The MBCO constraint is a branch union, \\\max(\ell\_{a=0},
\ell\_{b=0})\\, and nulling a path drops every term that carries it (for
example both `M` and `X:M` from `Y ~ X * M`). The D4 statistic is \\D_4
= d_S / (k (1 + r_4))\\, referred to \\F(k, \nu)\\, where \\d_S\\ is the
statistic on the stacked data divided by \\K\\ and \\r_4\\ is the
relative increase in variance estimated from the per-imputation
statistics, and \\\nu = k (K - 1) (1 + 1 / r_4)^2\\ (Chan and Meng 2022,
eq. 2.15 of arXiv:1711.08822; the same reference distribution as
`mitml::testModels(method = "D4", ariv = "positive")`, since \\r_4\\ is
floored at 0). Chan and Meng derive this df for the own-branch statistic
at a regular null. For the fixed-branch default, and at the nonregular
null \\a = b = 0\\, it is a working reference distribution whose
calibration rests on simulation (see
[`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md),
*Operating characteristics*). `ariv` chooses how those statistics are
formed:

- `"fixed"` (default, calibrated): each imputation's statistic is
  computed on the branch (`a = 0` or `b = 0`) that the **stacked**
  constrained fit selected. Imputations that disagree on the winning
  branch then cannot pull \\r_4\\ down, and every imputation uses the
  stacked fit's `k`. An error is raised if that branch's constraint
  removes a different number of parameters in some imputation than in
  the stacked data (for example, a level of a factor that interacts with
  the treatment or mediator is absent from one imputation). `k` is a
  difference of design-matrix ranks, so a sparse level of a main-effect
  factor does not trigger it.

- `"own"`: each imputation's statistic is computed on its own winning
  branch (the standard Chan & Meng \\r_4\\). On full-rank designs its
  `D4` and `r4` equal missingmed 0.4.0's; `nu` and `p` differ slightly,
  because the denominator degrees of freedom now follow Chan & Meng (see
  NEWS). `k` is a rank difference rather than a column count, so a
  design with aliased columns gets a smaller `k`. It errors when the
  winning branches remove different numbers of parameters, since there
  is then no single `k`. **It can be liberal.** In simulation (1000
  replications per cell, 20 imputations, MAR missingness in the
  mediator, 5% level) it rejected a true null up to 8.3% of the time for
  a plain Gaussian model with 40% missing and n = 200, and up to 13.8%
  for binary and count outcomes at 40% missing, where `"fixed"` stayed
  at or below 5.7% on the same data. Use `"fixed"` unless you need to
  reproduce an earlier analysis.

**Cost.** Every imputation is fit three times (the full model and both
single-path nulls), plus the same three fits on the stacked data. The
`ariv = "fixed"` statistic alone needs only the null on the stacked
branch; the second null per imputation is what the branch diagnostics
`branch_mix` and `p_branch_a` require.

**Convergence.** A [`stats::glm()`](https://rdrr.io/r/stats/glm.html)
refit that did not converge, or whose log-likelihood is not finite,
stops the test with an error naming the dataset (an imputation or the
stacked data), the branch (`full`, `a = 0` or `b = 0`) and the model:
its likelihood is not a maximum, so the statistic would not be a
likelihood ratio. A fit that converged but carries glm's "fitted
probabilities numerically 0 or 1" warning is not refused (its likelihood
is finite and the warning reaches you unchanged), but the
chi-square-type reference may be poor for such near-separated data.

The test also stops when a null model has a higher likelihood than the
full model, which is impossible for nested models. Either a refit went
wrong, or the mediator or outcome is almost an exact function of the
other variables.

SEM MBCO validates medfit's version-1 outcome ledgers for the full fit
and both nulls before pooling. Missing, unknown, incomplete or
mismatched evidence stops inference. A validated retained null
likelihood can be pooled and the warning names the dataset and the
affected null. An escaping fit error stops inference. Conditions
collected during SEM refits are reported in one warning that inherits
their classes. A handler that muffles one of those classes muffles the
entire combined warning.

**Rows.** A term that carries the treatment or mediator must be defined
in every row the constrained model keeps. For example, `log(M)` in
`formula_y` is `NaN` for a negative imputed `M`: the full model would
lose that row and the `b = 0` model would keep it, so the test stops
with an error. Impute on the log scale or with `method = "pmm"`. A
covariate term such as `log(C)` drops the same rows from both models and
is allowed (if they are the same rows in every imputation, see
`implist`).

**Large means.** Center a variable whose mean is large for its spread,
such as a calendar year, before you take its powers. The models are
centered before they are fitted, but digits that `I(year^3)` lost when
it was computed cannot come back. The test stops if a term is mostly
rounding error, and warns if it leaves out a term that it cannot tell
from the others.

**Offsets.** An [`offset()`](https://rdrr.io/r/stats/offset.html) stays
in the full model and in both nulls, also one that contains the
treatment or the mediator. One that depends on all rows, such as
`offset(scale(C))`, is an error, because it changes when the imputations
are stacked. So is a term that uses other rows, such as a lag: compute
it as a column first.

**Known limits.** A covariate term whose shape depends on all rows, such
as `splines::ns(C, 4)` with its knots at quantiles, is computed again
for the stacked data, which can change the p-value slightly; give the
knots to avoid it. For a
[`stats::Gamma()`](https://rdrr.io/r/stats/family.html) model the
likelihood is that of
[`stats::logLik()`](https://rdrr.io/r/stats/logLik.html), which
estimates the dispersion from the deviance and not by maximum
likelihood, so a p-value close to the significance level can fall on the
other side of it.

**Unequal error variances.** By default each normal model has one error
variance. If the two treatment groups differ in size and in error
variance, that assumption can make the test reject too often or too
rarely. With `variance = "by_treatment"` each normal model has one error
variance per treatment group, in the full model and in both nulls; the
test is otherwise the same. It needs a treatment with exactly two values
and none imputed, at least one normal model, and the identity link; a
binary or count model stays as it is. It is not available with `model`.
Choose it from the design or from earlier studies, not because its
p-value is smaller.

- It warns when a group has fewer than 20 complete rows (here: rows of
  `implist`;
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
  counts the rows complete before imputation), because the error rate
  can then be too high or too low. It stops if a model fits a group
  exactly.

- It assumes normal errors with the same variance **within** each group.
  If the variance also changes with a covariate, or if the errors are
  skewed, the test can reject a true null too often (see
  [`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md),
  *Operating characteristics*). For a variance that changes with a
  covariate, robust standard errors are safer: `infer(fit, type = "mc")`
  on a model from
  `set_md_mediation(..., fit_args = list(se_type = "sandwich"))`.

- It estimates the paths by weighted least squares, while
  `infer(type = "mc")` uses ordinary least squares, so the test and the
  interval can disagree.

- The imputations should allow for the difference too: impute each group
  separately, as for a model with an `X:M` term (see
  [`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)).

At least two imputations are required. For a single complete dataset,
use a complete-data MBCO test such as
[`RMediation::mbco()`](https://data-wise.github.io/rmediation/reference/mbco.html).

## References

Chan, K. W., & Meng, X.-L. (2022). Multiple improvements of multiple
imputation likelihood ratio tests. *Statistica Sinica*.

Grund, S., Lüdtke, O., & Robitzsch, A. (2023). Pooling methods for
likelihood ratio tests in multiply imputed data sets. *Psychological
Methods*, *28*(5), 1207–1221.
[doi:10.1037/met0000556](https://doi.org/10.1037/met0000556)

## See also

[`infer()`](https://data-wise.github.io/missingmed/reference/infer.md),
[MbcoMIResult](https://data-wise.github.io/missingmed/reference/MbcoMIResult.md)

## Examples

``` r
set.seed(1)
implist <- lapply(1:3, function(i) {
  n <- 200
  X <- rnorm(n)
  M <- 0.4 * X + rnorm(n)
  data.frame(X = X, M = M, Y = 0.3 * M + rnorm(n))
})
mbco_d4(implist, Y ~ X + M, M ~ X,
  treatment = "X", mediator = "M", ariv = "fixed"
)
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 3 imputations)
#>   D4 = 11.14 on F(1, 513.1), p = 0.0009083
#>   r4 = 0.06659 (ariv = "fixed") | d_S = 11.88 
#>   stacked constrained fit: b = 0 branch
#>   imputations on the a = 0 branch: 0% (not mixed)

# The same test for a lavaan SEM, from a model string
mbco_d4(implist,
  model = "M ~ X\nY ~ M + X", treatment = "X", mediator = "M", outcome = "Y"
)
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 3 imputations)
#>   D4 = 11.14 on F(1, 513.1), p = 0.0009083
#>   r4 = 0.06659 (ariv = "fixed") | d_S = 11.88 
#>   stacked constrained fit: b = 0 branch
#>   imputations on the a = 0 branch: 0% (not mixed)
```
