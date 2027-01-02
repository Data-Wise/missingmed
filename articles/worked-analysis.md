# A worked analysis with a missing mediator

This tutorial walks through a complete mediation analysis when the
mediator is partly missing. It follows the steps of a typical applied
analysis of a randomized study, on simulated data so that every number
here can be reproduced from this page:

1.  analyze the complete data, as a reference;
2.  delete part of the mediator at random, given observed variables
    (MAR);
3.  impute the mediator;
4.  pool a Monte Carlo confidence interval for the indirect effect;
5.  test the indirect effect with D4-MBCO;
6.  repeat steps 3 to 5 on a dataset where both paths are weak;
7.  ask how far the conclusion depends on MAR.

The tutorial has two parts. **Part 1** is the core analysis. **Part 2**
goes further: the checks that catch a mis-specified model before it is
fitted, a treatment-by-mediator interaction, and the sensitivity
analysis with the MBCO test.

``` r

library(missingmed)
```

We call [`mice::mice()`](https://amices.org/mice/reference/mice.html)
with its package prefix instead of attaching mice. Both packages export
a [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md);
if you run [`library(mice)`](https://github.com/amices/mice) after
[`library(missingmed)`](https://github.com/Data-Wise/missingmed),
`pool(fit)` calls
[`mice::pool()`](https://amices.org/mice/reference/pool.html) and fails
with “Argument ‘object’ not a list”. Attach mice first, or use
[`missingmed::pool()`](https://data-wise.github.io/missingmed/reference/pool.md).

## Part 1: the core analysis

### The data

A randomized two-arm program (`treat`, 0 or 1) is meant to change an
outcome `Y` through a mediator `M`. Two baseline covariates, `base` and
`hard`, are measured before randomization and predict both `M` and `Y`.
The function below simulates such a study; the true paths are `a`
(treatment to mediator), `b` (mediator to outcome) and `cp` (the direct
effect).

``` r

simulate_study <- function(n, a, b, cp, seed) {
  set.seed(seed)
  base <- rnorm(n)
  hard <- rnorm(n)
  treat <- rbinom(n, 1, 0.5)
  M <- a * treat + 0.30 * base - 0.20 * hard + rnorm(n)
  Y <- b * M + cp * treat + 0.40 * base + 0.25 * hard + rnorm(n)
  data.frame(treat, base, hard, M, Y)
}

full <- simulate_study(n = 600, a = 0.35, b = 0.30, cp = 0.10, seed = 4021)
head(full)
#>   treat        base       hard          M           Y
#> 1     1 -0.69673545 -0.1788660 -1.2775802  0.26060581
#> 2     0  0.02189903  1.0136320 -0.0433111 -0.72926874
#> 3     0  1.87833449  1.0044522  0.1195636  2.77334319
#> 4     0 -0.94634660 -0.2009755 -0.2179636  0.02458058
#> 5     0  2.04674042  1.1932109 -1.1862256  1.14839717
#> 6     0 -0.48401985  1.5490305  1.2755799  0.30367648
```

The true indirect effect is `a * b = 0.35 * 0.30 = 0.105`.

### Step 1: the complete-data reference

Before deleting anything, fit the two regressions on the full data.
missingmed fits through `medfit`, so the same call works on any data
frame; here we use
[`medfit::fit_mediation()`](https://data-wise.github.io/medfit/reference/fit_mediation.html)
directly.

``` r

ref <- medfit::fit_mediation(
  formula_y = Y ~ treat + M + base + hard,
  formula_m = M ~ treat + base + hard,
  data = full, treatment = "treat", mediator = "M"
)
c(a = ref@a_path, b = ref@b_path, ab = ref@a_path * ref@b_path)
#>          a          b         ab 
#> 0.30234425 0.31336523 0.09474418
```

The estimates are close to the truth. This is the answer the analyses
below should recover.

### Step 2: make the mediator missing at random

The mediator is deleted with a probability that rises with baseline
`base`, with `hard`, and in the treated arm. Each of those is observed,
so the mediator is missing at random (MAR): given the observed
variables, whether `M` is missing does not depend on the value of `M`
itself.

``` r

set.seed(77)
p_miss <- plogis(-1.4 + 0.6 * full$base + 0.4 * full$treat + 0.3 * full$hard)
obs <- full
obs$M[runif(nrow(obs)) < p_miss] <- NA
mean(is.na(obs$M))
#> [1] 0.265
```

About a quarter of the mediator values are now missing. Dropping those
rows (complete-case analysis) would lose that much data and, because the
rows lost are not a random subset, can bias the estimates.

### Step 3: impute the mediator

Multiple imputation replaces each missing value with several plausible
ones. Two choices matter:

- **Include the outcome in the imputation model.** `mice` uses every
  other column as a predictor by default, so `Y` helps impute `M`.
  Leaving it out would make the imputation model assume no relation
  between `M` and `Y`, and pull the `b` path toward zero.
- **Use enough imputations.** We use `m = 20`. More imputations reduce
  the Monte Carlo noise in the pooled results. With few of them the
  interval in step 4 can be very wide and unstable.

[`vignette("imputation")`](https://data-wise.github.io/missingmed/articles/imputation.md)
covers the other choices and how to check the result.

``` r

imp <- mice::mice(obs, m = 20, method = "pmm", printFlag = FALSE, seed = 2718)
```

Now describe the mediation model once.
[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
stores the data, the two regressions and the roles of the variables;
nothing is fitted yet.

``` r

md <- set_md_mediation(imp,
  formula_y = Y ~ treat + M + base + hard,
  formula_m = M ~ treat + base + hard,
  treatment = "treat", mediator = "M"
)
md
#> <MDMediationData>
#>   estimator (method): mi | mechanism: mar 
#>   imputations (m)   : 20 
#>   treatment / mediator: treat / M 
#>   outcome model : Y ~ treat + M + base + hard 
#>   mediator model: M ~ treat + base + hard 
#>   engine: glm
```

[`run()`](https://data-wise.github.io/missingmed/reference/run.md) fits
both regressions on each of the 20 completed datasets, and
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
combines them with Rubin’s rules.

``` r

fit <- run(md)
res <- pool(fit)
res
#> <MDMediationResult> (pooled, Rubin's rules; m = 20 )
#>     term   estimate  std_error
#>        a 0.28715879 0.09202740
#>        b 0.33181469 0.04253221
#>  c_prime 0.07573006 0.08118956
#>   indirect effect a*b = 0.0953 
#>   -> infer(type = "mc") for the indirect-effect CI
```

Rubin’s rules average the 20 estimates, and add the spread between
imputations to the average within-imputation variance. That extra spread
is the price of not observing the missing values.

### Step 4: a pooled Monte Carlo interval

The indirect effect is a product, `a * b`, and its sampling distribution
is not normal. `infer(type = "mc")` draws `a` and `b` from t
distributions with the pooled estimates, the pooled covariance and the
degrees of freedom of each path, and reads the interval off the
distribution of the products.

``` r

set.seed(1)
mc <- infer(fit, type = "mc")
mc$CI
#> [1] 0.03322587 0.16592706
```

The interval excludes zero and covers the true value 0.105. Note that
`mc$Estimate` is the mean of `a * b` over normal draws, which includes
the covariance of `a` and `b`; it is not exactly the product of the
pooled `a` and `b`.

### Step 5: test the indirect effect with D4-MBCO

The Monte Carlo interval answers “which values of `a * b` are
plausible”. A test answers “is `a * b` zero”: a small p-value is
evidence of an indirect effect. The model-based constrained optimization
(MBCO) test compares the fit of the full model with the best fit in
which the indirect effect is zero, that is, with `a = 0` or with
`b = 0`.

Under multiple imputation, MBCO cannot simply be averaged across
imputations. `infer(type = "mbco")` uses the D4 statistic instead: it
fits the full and the constrained models to all imputed datasets stacked
together, then corrects for the extra variance due to imputation.

``` r

mbco <- infer(fit, type = "mbco", ariv = "fixed")
mbco
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 20 imputations)
#>   D4 = 9.227 on F(1, 459.2), p = 0.00252
#>   r4 = 0.2553 (ariv = "fixed") | d_S = 11.58 
#>   stacked constrained fit: a = 0 branch
#>   imputations on the a = 0 branch: 100% (not mixed)
mbco[["p"]]
#> [1] 0.002520142
```

The printout reports the D4 statistic and its F reference distribution,
the relative increase in variance due to missing data (`r4`), and which
path the stacked constrained fit set to zero. Here every imputation
agrees that setting `a = 0` is the better constrained fit, so the two
`ariv` choices explained in step 6 give the same answer.

### Step 6: when both paths are weak

The same steps on a study with small `a` and `b`:

``` r

weak <- simulate_study(n = 600, a = 0.10, b = 0.09, cp = 0.05, seed = 41)
set.seed(78)
p_miss <- plogis(-1.4 + 0.6 * weak$base + 0.4 * weak$treat + 0.3 * weak$hard)
weak$M[runif(nrow(weak)) < p_miss] <- NA

imp_w <- mice::mice(weak, m = 20, method = "pmm", printFlag = FALSE, seed = 2718)
fit_w <- run(set_md_mediation(imp_w,
  formula_y = Y ~ treat + M + base + hard,
  formula_m = M ~ treat + base + hard,
  treatment = "treat", mediator = "M"
))
set.seed(2)
infer(fit_w, type = "mc")$CI
#> [1] -0.01310224  0.01088872
```

With both paths near zero, the imputations can disagree about which path
to constrain: in some completed datasets the `a = 0` model fits better,
in others the `b = 0` model does. The `ariv` argument says how D4
handles that.

``` r

fixed <- infer(fit_w, type = "mbco", ariv = "fixed")
own <- infer(fit_w, type = "mbco", ariv = "own")
fixed
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 20 imputations)
#>   D4 = 0.0809 on F(1, 150.2), p = 0.7765
#>   r4 = 0.5519 (ariv = "fixed") | d_S = 0.1255 
#>   stacked constrained fit: b = 0 branch
#>   imputations on the a = 0 branch: 35% (mixed)
rbind(fixed = S7::S7_data(fixed), own = S7::S7_data(own))
#>               D4        p         r4        nu       d_S
#> fixed 0.08090003 0.776473 0.55186990  150.2418 0.1255463
#> own   0.11733977 0.731954 0.06993843 4446.7168 0.1255463
```

When the branches are mixed, as here (the printout says `mixed`), the
two choices give different p-values. When they are not, as in step 5,
they agree exactly. Keep the default, `"fixed"`, and report it.
[`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)
explains both.

### Step 7: how much does the conclusion depend on MAR?

MAR cannot be checked from the observed data.
[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
asks what happens if the missing mediator values are systematically
higher or lower than MAR imputation assumes. It re-imputes with the
imputed values shifted by `delta` (in the mediator’s units) and repeats
the inference at each shift.

``` r

sens <- sensitivity_mnar(md, delta = c(0, -0.5, -1, -1.5, -2),
  type = "mc", n.mc = 2e4
)
summary(sens)
#> MNAR sensitivity curve -- mc | target: M 
#> 
#> # A tibble: 5 × 7
#>       M    msp estimate conf_low conf_high mechanism scale
#>   <dbl>  <dbl>    <dbl>    <dbl>     <dbl> <chr>     <chr>
#> 1   0    0.179   0.0956  0.0345     0.166  post      raw  
#> 2  -0.5 -0.321   0.0846  0.0259     0.152  post      raw  
#> 3  -1   -0.821   0.0691  0.0152     0.131  post      raw  
#> 4  -1.5 -1.32    0.0532  0.00502    0.109  post      raw  
#> 5  -2   -1.82    0.0393 -0.00286    0.0886 post      raw  
#> 
#> Tipping point: the smallest departure at which the null is
#>  retained is delta = -2 (realized msp = -1.8206).
#> A CSP-scale tipping point has no direct clinical reading -- judge
#> plausibility on the realized msp, and only call the result fragile if
#> that departure from MAR is itself plausible.
```

`delta = 0` is the MAR analysis. The tipping point is the smallest shift
at which the interval includes zero. Column `msp` is the mean of the
imputed mediator values minus the mean of the observed ones. It is not
zero even at `delta = 0`: under MAR the people with a missing mediator
have higher `base`, so their imputed values are higher on average.
Compare each row’s `msp` with the `delta = 0` row to see how much the
shift moved the imputations, and judge whether a departure that large is
plausible for your study.

## Part 2: checks, interactions and sensitivity

### The model is checked before it is fitted

[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
checks the formulas against the roles you name. Here the mediator model
regresses a covariate, not the mediator, on the treatment:

``` r

set_md_mediation(imp,
  formula_y = Y ~ treat + M + base + hard,
  formula_m = base ~ treat + hard,
  treatment = "treat", mediator = "M"
)
#> Error:
#> ! The response of `formula_m` is 'base', but `mediator` is 'M'. `formula_m` must model the mediator.
```

Without this check, the effect of treatment on `base` would be reported
as the `a` path.
[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
also refuses, with a message naming the problem:

- a treatment or mediator missing from either formula;
- a product or transform involving the treatment or mediator other than
  one `treat:M` term
  ([`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  accepts moderated models for testing);
- a non-numeric treatment (recode a factor to 0/1);
- an engine missingmed cannot run, or arguments that do not fit the
  engine.

`engine = "lavaan"`, for example, takes the model as lavaan syntax, not
as formulas:

``` r

set_md_mediation(imp,
  formula_y = Y ~ treat + M + base + hard,
  formula_m = M ~ treat + base + hard,
  treatment = "treat", mediator = "M", engine = "lavaan"
)
#> Error:
#> ! `formula_y` and `formula_m` cannot be used with engine = "lavaan"; give the lavaan syntax in `model`.
```

When a fit fails in
[`run()`](https://data-wise.github.io/missingmed/reference/run.md), the
error names the engine and the imputation
(`engine "glm" failed on imputation 3 of 20: ...`). Fitting warnings are
collected into one warning that lists the affected imputations.

### Arguments that do not apply are reported

``` r

r <- infer(fit, type = "mbco", level = 0.90)
#> Warning: Ignored for type = "mbco": `level`.
```

MBCO is a test, so it has no confidence level: `level`, `n.mc`,
`treatment_level` and `draws` are ignored with a warning under
`type = "mbco"`. A misspelled argument is an error:

``` r

infer(fit, type = "mc", conf.level = 0.90)
#> Error:
#> ! Unused argument in `infer()`: `conf.level`. The arguments are `type`, `level`, `n.mc`, `treatment_level`, `draws`, `effect` and, for an MDMediationFit, `ariv` and `variance`.
```

### A treatment-by-mediator interaction

If the effect of the mediator on the outcome differs between arms, add
`treat:M` to the outcome model. The indirect effect is then
`a * (b + theta3 * x)`: it depends on the treatment level `x` at which
the mediator’s effect is evaluated.

This example reuses `imp`, whose imputation model has no interaction, to
show the commands. In your own analysis, allow for the interaction when
you impute; see
[`vignette("imputation")`](https://data-wise.github.io/missingmed/articles/imputation.md).

``` r

fit_xm <- run(set_md_mediation(imp,
  formula_y = Y ~ treat * M + base + hard,
  formula_m = M ~ treat + base + hard,
  treatment = "treat", mediator = "M"
))
set.seed(3)
infer(fit_xm, type = "mc", treatment_level = 1)$CI
#>      2.5 %     97.5 % 
#> 0.03733373 0.19552912
set.seed(3)
infer(fit_xm, type = "mc", treatment_level = 0)$CI
#>      2.5 %     97.5 % 
#> 0.02608004 0.14906614
```

For a 0/1 treatment, `treatment_level = 1` gives the total natural
indirect effect and `0` the pure natural indirect effect. In these data
there is no true interaction, so the two intervals overlap heavily.
`treatment_level` is required here so the estimand is always stated.

The difference between the two effects is the mediated interaction,
`a * theta3`. It has its own interval, which does not need a treatment
level:

``` r

set.seed(3)
infer(fit_xm, type = "mc", effect = "int_med")$CI
#>       2.5 %      97.5 % 
#> -0.01537242  0.08922558
```

### Sensitivity analysis with the MBCO test

[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
can run the D4-MBCO test at every shift. `ariv` has the same meaning as
in step 6:

``` r

sens_mbco <- sensitivity_mnar(md, delta = c(0, -1, -2),
  type = "mbco", ariv = "fixed"
)
sens_mbco
#> <MDSensitivityResult>  MNAR sensitivity curve
#>   target(s): M | rungs: 3 | inference: mbco (ariv = "fixed") 
#>   seed: 2718 (from mids) | target imputed by: pmm 
#>   delta applied by: post (raw units) 
#> # A tibble: 3 × 6
#>       M    msp    D4 p_value mechanism scale
#>   <dbl>  <dbl> <dbl>   <dbl> <chr>     <chr>
#> 1     0  0.179  9.23 0.00252 post      raw  
#> 2    -1 -0.821  6.12 0.0136  post      raw  
#> 3    -2 -1.82   3.25 0.0718  post      raw  
#> 
#>   delta is a CONDITIONAL sensitivity parameter; `msp` is the marginal
#>   difference actually realized. Compare msp against what you intended.
#>   Assumes the supplied imputation model is compatible with the
#>   mediation model; this is not verifiable from here.
summary(sens_mbco)
#> MNAR sensitivity curve -- mbco | target: M 
#> 
#> # A tibble: 3 × 6
#>       M    msp    D4 p_value mechanism scale
#>   <dbl>  <dbl> <dbl>   <dbl> <chr>     <chr>
#> 1     0  0.179  9.23 0.00252 post      raw  
#> 2    -1 -0.821  6.12 0.0136  post      raw  
#> 3    -2 -1.82   3.25 0.0718  post      raw  
#> 
#> Tipping point: the smallest departure at which the null is
#>  retained is delta = -2 (realized msp = -1.8206).
#> A CSP-scale tipping point has no direct clinical reading -- judge
#> plausibility on the realized msp, and only call the result fragile if
#> that departure from MAR is itself plausible.
```

For an MBCO curve the null is retained at a shift when `p > 1 - level`.
If the test fails at some shift (an `NA` row),
[`summary()`](https://rdrr.io/r/base/summary.html) says whether that
could change the tipping point.

## Summary

| Step | Function | Result |
|----|----|----|
| Describe the model | [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md) | checked roles and formulas |
| Fit each imputation | [`run()`](https://data-wise.github.io/missingmed/reference/run.md) | per-imputation fits |
| Pool | [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md) | Rubin’s-rules estimates |
| Interval | `infer(type = "mc")` | Monte Carlo CI for the indirect effect |
| Test | `infer(type = "mbco")` | D4-MBCO test of `a * b = 0` |
| Departures from MAR | [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md) | a sensitivity curve and tipping point |

To put these results in a paper, see [*Writing up the
results*](https://data-wise.github.io/missingmed/articles/reporting.html).
See
[`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)
for more on the D4-MBCO test and
[`vignette("technical")`](https://data-wise.github.io/missingmed/articles/technical.md)
for the formulas.
