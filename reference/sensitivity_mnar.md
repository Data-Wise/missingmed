# MNAR sensitivity analysis by delta-adjusted imputation

Re-imputes the data across a grid of delta values and re-runs the
mediation pipeline at each rung, producing a **sensitivity curve** for
the indirect effect. It is not an estimator: MAR versus MNAR is not
testable from observed data, so nothing here is identified. A rung
answers "if the unobserved values of `target` sit delta units away from
what MAR imputation implies, the indirect effect is X".

## Usage

``` r
sensitivity_mnar(
  object,
  delta,
  target = NULL,
  type = c("mc", "mbco"),
  seed = NULL,
  level = NULL,
  n.mc = 1e+05,
  ums = NULL,
  treatment_level = NULL,
  ariv = c("fixed", "own"),
  on_error = c("stop", "continue"),
  ...,
  draws = c("t", "normal")
)
```

## Arguments

- object:

  An
  [MDMediationData](https://data-wise.github.io/missingmed/reference/MDMediationData.md)
  with `method = "mi"`.

- delta:

  Numeric vector (one rung per value, applied to `target`), or a data
  frame (one rung per row, one column per target variable). Supply
  either `delta` or `ums`, not both.

- target:

  Name of the variable to shift. Defaults to the mediator. Must be
  `NULL` when `delta` is a data frame.

- type:

  Inference per rung: `"mc"` (default) or `"mbco"`. `"mbco"` works for
  `engine = "glm"` and for `engine = "lavaan"` (maximum likelihood only,
  see
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)).
  If a refit does not converge at a rung, the sweep stops by default and
  the error names the rung and its delta (see `on_error`). `"mbco"`
  ignores robust standard errors, with one warning for the sweep.

- seed:

  Integer seed pinned across rungs. Defaults to the seed stored in the
  `mids` object, or `20260822L` when that is `NA`. A fractional value is
  truncated, as [`set.seed()`](https://rdrr.io/r/base/Random.html) does,
  and the result records the integer used.

- level, n.mc, treatment_level:

  Passed to
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
  for `type = "mc"`. `treatment_level` is required when the outcome
  model has a treatment-by-mediator interaction and an error otherwise.
  For `type = "mbco"`, `level` sets the test size used to find the
  tipping point (p \> 1 - `level` retains the null), and `n.mc` and
  `treatment_level` do not apply (a warning names them if supplied).

- ums:

  Optional character vector for a **covariate-varying** delta, one rung
  per string, passed verbatim to `mice`'s NARFCS `ums` (e.g.
  `"1 + 0.5*C"`: the offset is 1 + 0.5 C per row). Each string needs
  exactly one intercept term. Only for a single target routed to
  `mnar.norm` or `mnar.logreg`. A `ums` grid has no numeric ordering, so
  [`summary()`](https://rdrr.io/r/base/summary.html) does not compute a
  tipping point for it.

- ariv:

  For `type = "mbco"`: passed to
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
  for every rung (`"fixed"`, the default, or `"own"`; see
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)).
  Ignored, with a warning, for `type = "mc"`.

- on_error:

  **\[experimental\]** What to do when fitting or inference fails at a
  rung (a refit that did not converge, a non-finite likelihood).
  `"stop"` (default) aborts the sweep and the error names the rung and
  its delta. `"continue"` keeps the rungs that succeeded, records the
  message of each failed rung in `@failed` (and in a column `error` of
  [`tidy()`](https://generics.r-lib.org/reference/tidy.html)), and warns
  once naming the failed rungs; a failed rung reads as `NA` in
  [`tidy()`](https://generics.r-lib.org/reference/tidy.html) and in the
  tipping point, which is then reported as undetermined if a failed rung
  could change it. It is an error if every rung fails. Re-imputation
  errors and a non-finite shifted value always stop. Only errors are
  caught; warnings pass through.

- ...:

  **\[deprecated\]** Extra arguments for the engine; set them with
  `fit_args` in
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md),
  which every refit here reads. They are still honored, with one
  warning, and may not repeat a name already in `fit_args`.

- draws:

  For `type = "mc"`: passed to
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
  for every rung (`"t"`, the default, or `"normal"`). Ignored, with a
  warning, for `type = "mbco"`.

## Value

An
[MDSensitivityResult](https://data-wise.github.io/missingmed/reference/MDSensitivityResult.md).

## Method

Delta-adjusted imputation in the pattern-mixture sense (van Buuren,
*FIMD* §9.2; Leacy et al. 2017). For a continuous target the canonical
procedure imputes under MAR and then adds the constant to the imputed
values (Hayati Rezvan et al. 2018). How the delta enters depends on the
target's imputation method:

- `"norm"` with a `ums` string: delegated to `mice`'s NARFCS method
  `mnar.norm` (Tompsett et al. 2018; Moreno-Betancur, van Buuren & White
  2020), delta in raw units. A numeric `delta` on a `norm` target uses
  the `post` shift below – for a constant delta the two give identical
  draws.

- `"logreg"` (a binary target): delegated to `mnar.logreg`, which
  offsets the imputation model's linear predictor – delta on the
  **log-odds** scale. For a 0/1 or logical target a positive delta makes
  1 or `TRUE` more likely, and for a factor its second level, if it is
  ordered or its levels are in alphabetical order. If not, `mice` may
  apply delta to the first level of an unordered factor. Such a mediator
  is refused (except with `engine = "lavaan"`); for any other such
  target, check that `msp` rises with delta (`msp` is for the first
  target only, so put that variable first).

- anything else continuous (`pmm`, `norm.nob`, `cart`, ...), and `norm`
  with a numeric `delta`: the drawn values are shifted through `mice`'s
  `post` argument, delta in raw units.

Each rung re-imputes from the `mids` object's stored settings – never
from its recorded `call`, which does not resolve outside the function
that built it.

## The delta scale (read this before choosing a value)

`delta` is a **conditional** sensitivity parameter (CSP): a difference
conditional on all remaining variables and their missingness indicators.
The quantity an analyst can actually reason about – "non-respondents
average delta units higher" – is a **marginal** sensitivity parameter
(MSP), and the two are different numbers. Supplying an elicited MSP as
if it were a CSP is the standard failure mode of this method and can
badly damage coverage (Tompsett et al. 2018). This function therefore
reports the **realized MSP** at every rung; compare it against what you
meant.

## Limitations

- Only `method = "mi"`. IPW has no imputations to shift.

- A numeric 0/1 target whose imputations are themselves 0/1 (`pmm`,
  `cart`, `sample`, ...) is refused unless it is imputed by `logreg`: an
  added delta would turn its values into 1s and 2s. A normal-model
  (`norm*`) imputation of a 0/1 variable is continuous and is allowed;
  its delta is on the raw (probability) scale, so keep it small and
  check the realized `msp`.

- Categorical targets: binary via `logreg` only. Multinomial and ordinal
  targets (`polyreg`, `polr`, `lda`) are refused – `mice` has no NARFCS
  method for them – and so is `logreg.boot`, which has no counterpart.

- With `pmm` (mice's default), shifted values may fall outside the
  observed range that `pmm` otherwise guarantees. A message is emitted
  once.

- The curve assumes the supplied imputation model is compatible with the
  mediation model; missingmed cannot verify this.

- Imputations joined with
  [`mice::rbind()`](https://amices.org/mice/reference/cbind.html), such
  as one imputation per treatment arm, are refused. Their stored
  settings are those of the first part, so imputing again would lose the
  split and can give wrong results, also at `delta = 0`. A join with a
  data frame is refused too, and so is an object from
  [`mice::mice.mids()`](https://amices.org/mice/reference/mice.mids.html)
  with `newdata` and `maxit = 0`, which `mice` joins in the same way.
  The join is not recognized when the joined object was the second
  argument of
  [`mice::cbind()`](https://amices.org/mice/reference/cbind.html) or
  [`mice::ibind()`](https://amices.org/mice/reference/ibind.html), or
  was continued with
  [`mice::mice.mids()`](https://amices.org/mice/reference/mice.mids.html):
  do not use this function then.

- After
  [`mice::filter()`](https://dplyr.tidyverse.org/reference/filter.html),
  the rows that are left are imputed again on their own. The result at
  `delta = 0` can then differ from the main analysis.

## See also

[`infer()`](https://data-wise.github.io/missingmed/reference/infer.md),
[MDSensitivityResult](https://data-wise.github.io/missingmed/reference/MDSensitivityResult.md)

## Examples

``` r
# \donttest{
set.seed(1)
n <- 150
d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(n)
d$Y <- 0.3 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
d$M[sample(n, 25)] <- NA
imp <- mice::mice(d, m = 5, method = "norm", printFlag = FALSE, seed = 1)
md <- set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M"
)
# Shift the imputed mediator values by 0, 0.5 and 1 (on the mediator's
# scale) and recompute the Monte Carlo interval at each rung.
sens <- sensitivity_mnar(md, delta = c(0, 0.5, 1), n.mc = 1e3)
sens
#> <MDSensitivityResult>  MNAR sensitivity curve
#>   target(s): M | rungs: 3 | inference: mc 
#>   seed: 1 (from mids) | target imputed by: norm 
#>   delta applied by: post (raw units) 
#> # A tibble: 3 × 7
#>       M    msp estimate conf_low conf_high mechanism scale
#>   <dbl>  <dbl>    <dbl>    <dbl>     <dbl> <chr>     <chr>
#> 1   0   0.0476   0.0480  -0.0217     0.160 post      raw  
#> 2   0.5 0.548    0.0543  -0.0205     0.171 post      raw  
#> 3   1   1.05     0.0566  -0.0192     0.174 post      raw  
#> 
#>   delta is a CONDITIONAL sensitivity parameter; `msp` is the marginal
#>   difference actually realized. Compare msp against what you intended.
#>   Assumes the supplied imputation model is compatible with the
#>   mediation model; this is not verifiable from here.
# }
```
