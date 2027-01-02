# Sensitivity analysis for departures from MAR

Every analysis in this package assumes the data are **missing at
random** (MAR): given what you observed, missingness does not depend on
the value that is missing. That assumption cannot be tested from the
data.
[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
asks a different question: *if the missing values were systematically
higher or lower than MAR implies, how much would the conclusion change?*
It produces a sensitivity curve, not an estimate: the data cannot tell
you which shift is right.

``` r

library(missingmed)
set.seed(1)
n <- 300
d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(n)
d$Y <- 0.3 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
d$M[runif(n) < plogis(-1 + 0.8 * d$C)] <- NA
imp <- mice::mice(d, m = 5, method = "norm", printFlag = FALSE, seed = 1)
md <- set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M"
)
```

(Five imputations keep the page fast; use 20 or more for a real
analysis.)

## One shift

A shift `delta` is added to the imputed values of the `target` (the
mediator by default), and the analysis is repeated. A grid of shifts
gives a curve; `delta = 0` is the MAR analysis. The shift is in the
variable’s own units, or in log-odds for a binary target imputed with
`"logreg"`. A 0/1 target imputed by mice’s default `"pmm"` is refused.

``` r

s <- sensitivity_mnar(md, delta = c(-0.5, 0, 0.5), n.mc = 2000, seed = 1)
tidy(s)
#> # A tibble: 3 × 7
#>       M    msp estimate conf_low conf_high mechanism scale
#>   <dbl>  <dbl>    <dbl>    <dbl>     <dbl> <chr>     <chr>
#> 1  -0.5 -0.309    0.154   0.0575     0.268 post      raw  
#> 2   0    0.191    0.153   0.0608     0.262 post      raw  
#> 3   0.5  0.691    0.138   0.0541     0.243 post      raw
```

Read `estimate`, `conf_low` and `conf_high` down the rungs: the indirect
effect and its interval at each delta. If the interval keeps the same
sign across a plausible range of deltas, the conclusion is robust to
that departure.

## `delta` is conditional; `msp` is what happened

`delta` is a **conditional** shift (given the observed predictors). The
column `msp` is the *marginal* difference between the means of the
imputed and observed values. In short, `delta` is what you asked for and
`msp` is what you got. Judge plausibility on `msp`: a conditional shift
of 0.5 does not make the marginal shift 0.5.

``` r

tidy(s)[, c("M", "msp")]
#> # A tibble: 3 × 2
#>       M    msp
#>   <dbl>  <dbl>
#> 1  -0.5 -0.309
#> 2   0    0.191
#> 3   0.5  0.691
```

So “the people with missing values average half a point lower” is a
statement about `msp`, not about `delta`. Confusing the two is costly:
in the simulations of Tompsett et al. (2018), using a marginal
difference as `delta` cut coverage from 95% to 49%.

`msp` is usually not zero at `delta = 0`. The people with missing values
differ from the others in what you did observe, so their imputed values
differ too. `delta = 0` only runs the imputation again without a shift.
To get the imputations of your main analysis, give `mice()` a `seed` and
do not give
[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
a different one. They can still differ if the call to `mice()` had
settings that its result does not store, such as `data.init` or an
option of an imputation method (`donors`). The limits of a Monte Carlo
interval also vary a little from run to run. So compare the row for
`delta = 0` with your main analysis.

## Choosing the range

There is no data-driven range. Choose deltas from substantive knowledge:
how different could the missing mediator values plausibly be from the
observed ones, in units of the mediator? Then report the whole curve.
`summary(s)` also finds a **tipping point** for a numeric grid: the
smallest shift at which the interval includes 0 (or the test no longer
rejects). This is for a result that is significant at `delta = 0`. If
the interval already includes 0 there,
[`summary()`](https://rdrr.io/r/base/summary.html) reports no tipping
point whatever the other shifts give, so read the curve.

``` r

summary(s)
#> MNAR sensitivity curve -- mc | target: M 
#> 
#> # A tibble: 3 × 7
#>       M    msp estimate conf_low conf_high mechanism scale
#>   <dbl>  <dbl>    <dbl>    <dbl>     <dbl> <chr>     <chr>
#> 1  -0.5 -0.309    0.154   0.0575     0.268 post      raw  
#> 2   0    0.191    0.153   0.0608     0.262 post      raw  
#> 3   0.5  0.691    0.138   0.0541     0.243 post      raw  
#> 
#> No tipping point within the supplied grid.
```

Here no shift in the grid changes the conclusion, which is the
reassuring outcome: the interval keeps its sign across the whole range
tried.

Two cautions about a tipping point:

- **It is only as fine as your grid.** With shifts 0, -1 and -2, a
  reported -2 means that the conclusion changes somewhere between -1 and
  -2. Add shifts there.
- **It does not say whether the result is robust.** Only you can judge
  whether a difference that large is believable in your study. If it is
  not, the tipping point is good news.

## Binary targets

For a 0/1 target imputed with `"logreg"`, `delta` is a difference in
log-odds, given the other variables, and `msp` is a difference in
proportions. For a factor with two levels, a positive `delta` makes the
second level more likely, if it is an ordered factor or its levels are
in alphabetical order, such as `"no"` and `"yes"`. For an unordered
factor with another order `mice` may turn the direction around. Such a
mediator is refused (except with `engine = "lavaan"`); for another
variable, such as the outcome, check that `msp` rises with `delta`. If
you shift several variables, `msp` is for the first column of `delta`
only. A `delta` of 1 multiplies the odds by about 2.7. That is a large
effect: do not use it by default, but because something outside the data
supports it, such as a follow-up of the people who dropped out. The same
step also moves the proportion less when it is already near 0 or 1.
Judge it on `msp` here too.

## Several variables at once

Pass a data frame of shifts, one column per variable. Leave `target` as
`NULL`; the column names are the targets.

``` r

sensitivity_mnar(md, delta = data.frame(M = c(0, 0.5)), n.mc = 2000, seed = 1)
#> <MDSensitivityResult>  MNAR sensitivity curve
#>   target(s): M | rungs: 2 | inference: mc 
#>   seed: 1 (from argument) | target imputed by: norm 
#>   delta applied by: post (raw units) 
#> # A tibble: 2 × 7
#>       M   msp estimate conf_low conf_high mechanism scale
#>   <dbl> <dbl>    <dbl>    <dbl>     <dbl> <chr>     <chr>
#> 1   0   0.191    0.153   0.0608     0.262 post      raw  
#> 2   0.5 0.691    0.138   0.0541     0.243 post      raw  
#> 
#>   delta is a CONDITIONAL sensitivity parameter; `msp` is the marginal
#>   difference actually realized. Compare msp against what you intended.
#>   Assumes the supplied imputation model is compatible with the
#>   mediation model; this is not verifiable from here.
```

(One column here because only `M` has missing values in this example;
with several incomplete variables, add one column per variable.)

## A shift that depends on a covariate

`ums` replaces `delta` with a covariate-varying offset, passed to
`mice`’s NARFCS imputation methods. The target must be imputed with
`"norm"` or `"logreg"`, not mice’s default `"pmm"`. Each string is one
rung and needs exactly one intercept term, for example `"0.5 + 0.2*C"`:
the offset is `0.5 + 0.2 C` for each row. A `ums` grid has no numeric
order, so [`summary()`](https://rdrr.io/r/base/summary.html) computes no
tipping point for it.

``` r

sensitivity_mnar(md, ums = c("0", "0.5 + 0.2*C"), n.mc = 2000)
```

## A test per rung

`type = "mbco"` runs the D4 test at each delta instead of the interval.
The tipping point is then the delta at which the test stops rejecting.

``` r

sensitivity_mnar(md, delta = c(-0.5, 0, 0.5), type = "mbco")
```

## When a rung fails

A refit that does not converge at one delta stops the sweep by default,
and the error names the rung and the delta. For a long grid,
`on_error = "continue"` keeps the rungs that worked: a failed rung reads
as `NA`, [`tidy()`](https://generics.r-lib.org/reference/tidy.html)
gains an `error` column holding each message, and one warning names the
failed rungs. If a failed rung could change the tipping point,
[`summary()`](https://rdrr.io/r/base/summary.html) reports it as
undetermined rather than reading it off the neighboring rungs. If every
rung fails, it is an error.

``` r

res <- sensitivity_mnar(md, delta = c(-0.5, 0, 0.5, 1), type = "mbco",
  on_error = "continue")
tidy(res)
summary(res)
```

## What it assumes, and what it does not cover

- The imputation model you supplied is compatible with the mediation
  model. That is not verifiable.
- The seed is pinned across rungs (`seed`, defaulting to the one stored
  in the `mids` object), so differences between rungs are the delta, not
  Monte Carlo noise.
- `method = "mi"` only. IPW has no imputed values to shift.
- With an `X:M` term, `type = "mc"` needs `treatment_level`, as in
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md).
  The curve is for the indirect effect; there is none for the mediated
  interaction (`int_med`).
- With `engine = "lavaan"`, use `type = "mc"` for intervals or
  `type = "mbco"` for models supported by [SEM
  MBCO](https://data-wise.github.io/missingmed/articles/lavaan-sem.html#the-mbco-test-with-a-lavaan-fit).
  A latent mediator needs an explicit observed `target`.
- **Imputations joined with
  [`mice::rbind()`](https://amices.org/mice/reference/cbind.html)**,
  such as one imputation per arm, are refused.
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  imputes again and cannot repeat the separate imputations. See
  [*Preparing the
  imputations*](https://data-wise.github.io/missingmed/articles/imputation.html#if-the-model-has-an-interaction)
  for what to do instead. It does not notice the join after some further
  steps; see the Limitations in
  [`?sensitivity_mnar`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md).

[`vignette("technical")`](https://data-wise.github.io/missingmed/articles/technical.md)
lists how the shift is applied for each imputation method.

## Reference

Tompsett, D. M., Leacy, F., Moreno-Betancur, M., Heron, J., & White, I.
R. (2018). On the use of the not-at-random fully conditional
specification (NARFCS) procedure in practice. *Statistics in Medicine*,
*37*(15), 2338–2353.
