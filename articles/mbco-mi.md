# Testing an indirect effect with incomplete data

## What you get

One fitted object from
[`run()`](https://data-wise.github.io/missingmed/reference/run.md) gives
two complementary results for the indirect effect \\a b\\:

- `infer(fit, type = "mc")`: a pooled **Monte Carlo confidence
  interval** for \\a b\\ (`"mc"` is the default `type`).
- `infer(fit, type = "mbco", ariv = "fixed")`: the **D4-MBCO
  likelihood-ratio test** of \\H_0: a b = 0\\ under multiple imputation.

Report the interval when the question is how large the indirect effect
is. Report the test when the claim is that there is an indirect effect
at all. Every MBCO call that this vignette runs names `ariv` explicitly;
section [Options and edge cases](#options-and-edge-cases) says what it
does.

## Before you impute: the imputation model

missingmed does not impute. It takes a
[`mice::mids`](https://amices.org/mice/reference/mids.html) object, and
the test is only as good as the imputations behind it. Include every
variable of the analysis, **the outcome too**, make at least 20
imputations, and set a seed.
[`vignette("imputation")`](https://data-wise.github.io/missingmed/articles/imputation.md)
shows how, and how to check the result.

Two points matter for this test in particular:

- If the outcome model has an `X:M` term, the imputation model must
  allow for it. The [interaction
  example](#models-with-an-xm-interaction) below does this.
- D4 needs at least two imputations; `infer(type = "mbco")` refuses \\K
  = 1\\.

## Worked example

The data are synthetic: a binary treatment `X`, a mediator `M`, an
outcome `Y` and a fully observed covariate `C`, with \\a = 0.5\\, \\b =
0.3\\ and \\n = 400\\. `M` and `Y` go missing at random, with
probabilities that depend on `C`. Because the missingness depends on an
observed variable, the complete cases are not a random subsample, and
imputation using `C` is needed.

``` r

library(missingmed)

set.seed(8644)
n <- 400
C <- rnorm(n)
X <- rbinom(n, 1, 0.5)
M <- 0.5 * X + 0.3 * C + rnorm(n)
Y <- 0.2 * X + 0.3 * M + 0.3 * C + rnorm(n)
d <- data.frame(X = X, M = M, Y = Y, C = C)

# MAR: higher C makes M more likely to be missing, lower C makes Y more likely
d$M[runif(n) < plogis(-1.8 + C)] <- NA
d$Y[runif(n) < plogis(-1.8 - C)] <- NA
round(colMeans(is.na(d)), 2)
#>    X    M    Y    C 
#> 0.00 0.17 0.18 0.00
```

Impute with all four variables in the model, then fit the mediation
model in every imputation:

``` r

imp <- mice::mice(d, m = 20, method = "norm", seed = 3051, printFlag = FALSE)

md <- set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M"
)
fit <- run(md)
```

## The interval

`infer(type = "mc")` pools the per-imputation estimates with Rubin’s
rules and draws a Monte Carlo interval for \\a b\\ from the pooled
estimates. Called on the fit, it pools first;
`infer(pool(fit), type = "mc")` gives the same interval up to Monte
Carlo error.

``` r

infer(fit, type = "mc", level = 0.95, n.mc = 1e5)
#> $CI
#> [1] 0.07682457 0.27428682
#> 
#> $Estimate
#> [1] 0.1660082
#> 
#> $SE
#> [1] 0.05013264
#> 
#> $MC.Error
#> [1] 0.0001585333
```

`CI` is the 95% interval, from t draws. `Estimate` is the mean of \\a
b\\ over normal draws (it differs from \\\hat a \hat b\\ by the pooled
covariance of \\\hat a\\ and \\\hat b\\). `MC.Error` is the Monte Carlo
error of the estimate; raise `n.mc` if it matters at the precision you
report.

## The test

``` r

res <- infer(fit, type = "mbco", ariv = "fixed")
res
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 20 imputations)
#>   D4 = 17.13 on F(1, 126.7), p = 6.307e-05
#>   r4 = 0.6319 (ariv = "fixed") | d_S = 27.96 
#>   stacked constrained fit: b = 0 branch
#>   imputations on the a = 0 branch: 20% (mixed)
```

How to read it:

- `D4` is the pooled test statistic, referred to an \\F(k, \nu)\\
  distribution. \\k\\ is the number of parameters the null constraint
  removes: 1 in this model, for either branch.
- `p` is the p-value of \\H_0: a b = 0\\.
- `r4` is the relative increase in variance due to the missing data, the
  between-imputation inflation that deflates `D4`. It is floored at 0.
- `nu` is the denominator degrees of freedom, \\k(K-1)(1 + 1/r_4)^2\\
  (Chan & Meng, 2022, eq. 2.15 of arXiv:1711.08822, the same as
  `mitml::testModels(method = "D4", ariv = "positive")`). It is `Inf`
  when `r4` is 0. Chan and Meng derive this df for the own-branch
  statistic at a regular null. For the fixed-branch default, and at the
  nonregular null \\a = b = 0\\, it is a working reference distribution
  whose calibration rests on simulation (see *Operating
  characteristics*).
- `d_S` is the likelihood-ratio statistic of the stacked data, divided
  by \\K\\.

### The result object

The result is an S7 `MbcoMIResult`. It is still a named numeric vector
`c(D4, p, r4, nu, d_S)`, so the usual indexing works, and the
diagnostics are properties:

``` r

res["p"]
#>            p 
#> 6.306819e-05
res[["p"]]
#> [1] 6.306819e-05
res@stacked_branch # the null the stacked constrained fit chose
#> [1] "b"
res@branch_mix # do the imputations' own winning branches differ?
#> [1] TRUE
res@p_branch_a # share of imputations whose own winning branch is a = 0
#> [1] 0.2
tidy(res)
#> # A tibble: 1 × 12
#>   term     statistic   df1   df2   p_value    r4   d_S ariv  stacked_branch
#>   <chr>        <dbl> <dbl> <dbl>     <dbl> <dbl> <dbl> <chr> <chr>         
#> 1 indirect      17.1     1  127. 0.0000631 0.632  28.0 fixed b             
#> # ℹ 3 more variables: branch_mix <lgl>, p_branch_a <dbl>, m <int>
```

`res$p` is not valid: use `res["p"]` or `res[["p"]]`.

The null \\a b = 0\\ holds when \\a = 0\\ **or** \\b = 0\\, so the
constrained fit is the better of two single-path fits, one per branch.
`stacked_branch` says which branch won on the stacked data. Each
imputation also has its own winning branch; `p_branch_a` is the share of
imputations whose own winner is \\a = 0\\, and `branch_mix` is `TRUE`
when the imputations do not all agree.

## Options and edge cases

### `ariv = "fixed"` or `"own"`

`ariv` sets which per-imputation statistics enter \\r_4\\:

- `ariv = "fixed"`, the default since missingmed 0.5.0, recomputes every
  imputation’s statistic on the branch the **stacked** constrained fit
  chose. All imputations then test the same constraint, with the same
  \\k\\.
- `ariv = "own"` lets each imputation use its own winning branch. On
  full-rank designs its `D4` and `r4` equal those of missingmed 0.4.0
  and earlier (`nu` and `p` differ slightly, because the denominator
  degrees of freedom now follow Chan & Meng). **It can be liberal**: see
  *Operating characteristics*. Prefer `"fixed"` unless you need to
  reproduce an earlier analysis.

The two give the same result when every imputation’s own branch matches
the stacked fit’s. Reporting `branch_mix` and `p_branch_a` needs both
single-path null fits in every imputation, so each imputation is fit
three times under either option.

### Without the pipeline: `mbco_d4()`

The same test runs on any list of completed data frames:

``` r

implist <- mice::complete(imp, "all")
mbco_d4(implist, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M", ariv = "fixed"
)
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 20 imputations)
#>   D4 = 17.13 on F(1, 126.7), p = 6.307e-05
#>   r4 = 0.6319 (ariv = "fixed") | d_S = 27.96 
#>   stacked constrained fit: b = 0 branch
#>   imputations on the a = 0 branch: 20% (mixed)
```

For a structural equation model, give a lavaan model string and the
outcome name instead of the two formulas (maximum likelihood only;
`model` cannot be combined with the formula or family arguments):

``` r

mbco_d4(implist,
  model = "M ~ X + C\nY ~ M + X + C",
  treatment = "X", mediator = "M", outcome = "Y", ariv = "fixed"
)
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 20 imputations)
#>   D4 = 17.13 on F(1, 126.7), p = 6.307e-05
#>   r4 = 0.6319 (ariv = "fixed") | d_S = 27.96 
#>   stacked constrained fit: b = 0 branch
#>   imputations on the a = 0 branch: 20% (mixed)
```

### A single imputation

D4 needs at least two imputations, so \\K = 1\\ is an informative error.
For a single complete dataset, use complete-data MBCO in RMediation
(Tofighi & Kelley, 2020).

``` r

mbco_d4(implist[1], Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M", ariv = "fixed"
)
#> Error:
#> ! D4 pooling of the MBCO statistic needs at least 2 imputations; the supplied object has 1. Re-impute with m >= 2, or, for a single complete dataset, use complete-data MBCO (e.g. RMediation::mbco()).
```

### When \\k\\ differs across imputations

Under `ariv = "fixed"` every imputation is tested with the stacked fit’s
\\k\\, the number of parameters the chosen branch’s constraint removes.
When the constraint removes a different number in some imputation than
in the stacked data, for example when a level of a factor that interacts
with the treatment or mediator is absent from that imputation,
[`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
stops and names the imputation. The remedy is to drop or merge the
sparse level.

### MBCO on a pooled object

MBCO needs the per-imputation fits, so asking for it on the *pooled*
result is an error by design (see
[below](#why-mbco-does-not-commute-with-rubins-rules)):

``` r

infer(pool(fit), type = "mbco", ariv = "fixed")
#> Error:
#> ! MBCO does not commute with Rubin's rules; it needs the per-imputation fits. Call infer(type = "mbco") on the MDMediationFit from run(), not on the pooled MDMediationResult.
```

## Models with an X:M interaction

The outcome model may include a treatment-by-mediator interaction,
`Y ~ X * M + C`. The imputation model must then allow for it. With a 0/1
treatment, impute each arm separately and join the results
([why](https://data-wise.github.io/missingmed/articles/imputation.html#if-the-model-has-an-interaction)):

``` r

set.seed(3053) # once, so that the arms get different random draws
arms <- lapply(split(d, d$X), mice::mice,
  m = 20, method = "norm", printFlag = FALSE
)
imp2 <- mice::rbind(arms[[1]], arms[[2]])

fit2 <- run(set_md_mediation(imp2, Y ~ X * M + C, M ~ X + C,
  treatment = "X", mediator = "M"
))
res2 <- infer(fit2, type = "mbco", ariv = "fixed")
res2
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 20 imputations)
#>   D4 = 22.98 on F(1, 252.2), p = 2.795e-06
#>   r4 = 0.3784 (ariv = "fixed") | d_S = 31.68 
#>   stacked constrained fit: a = 0 branch
#>   imputations on the a = 0 branch: 65% (mixed)
res2@k
#> [1] 1
```

[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
stops on imputations joined this way.

For the \\b = 0\\ branch, the null drops **every** term that contains
`M`: here `M` and `X:M`, so that branch removes \\k = 2\\ parameters,
while the \\a = 0\\ branch removes 1. Under `ariv = "fixed"` all
imputations use the stacked fit’s branch, so there is a single \\k\\ and
the test is well defined; `res2@k` reports it. Under `ariv = "own"`,
imputations whose own winning branches differ remove different numbers
of parameters, and the test refuses to pool.

For the interval of the indirect effect in such a model, set
`treatment_level`; [the worked
analysis](https://data-wise.github.io/missingmed/articles/worked-analysis.html#a-treatment-by-mediator-interaction)
shows how, and also gives the interval of the mediated interaction
(`effect = "int_med"`). The test needs no treatment level: its null, \\a
= 0\\ or \\b = \theta_3 = 0\\, removes the indirect effect at every
treatment level.

## Two groups with different error variances

The test gives each normal model one error variance. If the two
treatment groups differ in spread **and** in size, that assumption can
make the test reject a true null far too often (see
[below](#operating-characteristics)). `variance = "by_treatment"` gives
each group its own error variance. The null and the pooling stay the
same. Impute each group separately, as in the interaction example, so
that the imputations have the same feature:

``` r

set.seed(3054)
v <- data.frame(X = rep(0:1, c(240, 60)), C = rnorm(300))
s <- ifelse(v$X == 1, 2, 0.5) # the smaller group varies more
v$M <- 0.8 * v$X + 0.3 * v$C + s * rnorm(300)
v$Y <- 0.2 * v$X + 0.3 * v$M + 0.2 * v$C + s * rnorm(300)
v$M[runif(300) < plogis(-1.5 + v$C)] <- NA

set.seed(3055)
arms <- lapply(split(v, v$X), mice::mice, m = 20, method = "norm", printFlag = FALSE)
imp_v <- mice::rbind(arms[[1]], arms[[2]])
md_v <- set_md_mediation(imp_v, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M"
)
infer(run(md_v), type = "mbco", ariv = "fixed", variance = "by_treatment")
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 20 imputations)
#>   D4 = 7.127 on F(1, 453.8), p = 0.007865
#>   r4 = 0.2573 (ariv = "fixed") | d_S = 8.961 
#>   error variance: one per treatment group (normal models)
#>   stacked constrained fit: a = 0 branch
#>   imputations on the a = 0 branch: 100% (not mixed)
```

The option is for a treatment with two values and at least one normal
model, not for lavaan models. It assumes that the variance is constant
**within** each group. If you are not sure of that, use the Monte Carlo
interval with heteroskedasticity-robust (HC3) standard errors instead:

``` r

md_r <- set_md_mediation(imp_v, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M", fit_args = list(se_type = "sandwich")
)
infer(run(md_r), type = "mc")$CI
#> [1] 0.01950089 0.50279879
```

The MBCO test itself never uses robust standard errors:
`infer(run(md_r), type = "mbco")` gives the same p-value as without
`se_type`, and warns.

The two can disagree: with `variance = "by_treatment"` the test weights
the groups by their precision, and the interval does not.

## Why MBCO does not commute with Rubin’s rules

The indirect effect \\a b\\ is zero when \\a = 0\\ **or** \\b = 0\\. So
the test fits the model twice more, once with each path set to zero, and
keeps the better of the two. One imputation may favor \\a = 0\\ and
another \\b = 0\\, and pooled estimates cannot show that. You cannot
pool first and test second.

missingmed therefore keeps every per-imputation fit and pools the
likelihood-ratio statistics with the D4 rule (Chan & Meng, 2022; Grund,
Lüdtke & Robitzsch, 2023).
[`vignette("technical")`](https://data-wise.github.io/missingmed/articles/technical.md)
has the formulas, also for the two `ariv` options.

The per-imputation fits are available directly:

``` r

acc <- per_imputation_list(fit)
acc$m
#> [1] 20
length(acc$per_imputation)
#> [1] 20
```

## Operating characteristics

The test is the smaller of two likelihood-ratio statistics, so it is
**conservative** rather than exact when the null is true on a boundary:
with two weak paths it rejects less often than 5%, so a nonsignificant
result there is not evidence of no mediation. In a simulation of the
lavaan models (40 settings, 1000 replications each, \\n\\ = 200 and 500,
25% and 40% of the mediator or its indicators missing, 20 imputations,
normal data, 5% level):

| True paths | Rejection rate |
|----|----|
| one path null, the other strong (\\a = 0, b = .3\\ or \\a = .3, b = 0\\) | 3.3% to 5.7%, mean 4.2% |
| one path null, the other weak (.1) | 0.7% to 2.2% |
| both null | 0.1% to 0.4% |

No setting rejected more than 6.5% of the time. The cost of the
conservatism is power near \\a = b = 0\\: a small indirect effect is
rejected less often than a test that was exact there would reject it.

The glm engine has its own grid (132 settings, 1000 replications each,
20 imputations unless noted, MAR missingness in the mediator, 5% level,
default `ariv = "fixed"`): Gaussian models including an `X:M` term (\\k
= 2\\ on one branch), binary and Poisson outcomes, a binary mediator, a
rare binary outcome with \\n\\ = 150 and 300, \\n\\ = 200 and 500, 25%
and 40% missing, and 5 and 10 imputations at \\n\\ = 200.

| True paths                         | Rejection rate (`"fixed"`) |
|------------------------------------|----------------------------|
| one path null, the other strong    | 1.4% to 5.7%, mean 3.5%    |
| one path null, the other weak (.1) | 0.1% to 2.4%, mean 1.0%    |
| both null                          | 0.1% to 0.7%, mean 0.3%    |

No setting rejected more than 5.7% of the time, including 5 and 10
imputations. Power at \\a = b = .3\\ (\\n\\ = 500) ranged from 43%
(binary mediator) to 100% (Gaussian with `X:M`). Refits that did not
converge were refused in 14 of 132,000 replications, all in the
rare-outcome settings.

**`ariv = "own"` is less well behaved.** On the same data it rejected a
true null more than 6.5% of the time in 23 of the 80 non-Gaussian null
settings, up to 13.8% (Poisson outcome, \\n\\ = 200, 40% missing), and
in a separate grid of 20 plain-Gaussian settings (\\k = 1\\ on both
branches) up to 8.3% (\\n\\ = 200, 40% missing; `"fixed"`: at most
4.7%). The excess grows with the share of missing data and shrinks with
\\n\\. The reported Gaussian-with-`X:M` figure for `"own"` is not
comparable: there `"own"` errors whenever the imputations’ winning
branches remove different numbers of parameters, which happened in half
of the replications.

**Two groups with different error variances.** A separate grid compared
the two settings of `variance` (80 settings, 4000 replications each, one
path null and the other not, a two-group treatment, normal models with
and without an `X:M` term, \\n\\ = 100, 300 and 500, 25% and 40% of the
mediator missing, 20 imputations made separately in each group). Where
the variances differ between the groups, one SD is 4 times the other.
HC3 is the joint test of both paths with robust standard errors, for the
models without `X:M`:

| Setting | `"equal"` | `"by_treatment"` | HC3 |
|----|----|----|----|
| variances differ between the groups | 0.2% to 14.7% | 0.8% to 5.4% | 1.5% to 4.5% |
| same variance in both groups | 1.6% to 4.9% | 1.4% to 4.7% | 2.2% to 4.8% |
| 10 to 13 complete rows in the smaller group | 0.8% to 8.6% | 0.4% to 2.8% | 0.8% to 2.7% |
| variance also changes with the covariate | 0.3% to 10.5% | 3.6% to 8.7% | 2.9% to 6.3% |
| skewed errors (standardized chi-square, 3 df) | 0.5% to 16.7% | 1.6% to 10.7% | 2.3% to 8.9% |

The last two rows are for models without `X:M` and 25% missing. The
first two rows have at least 24 complete rows (median) in the smaller
group. With 10 to 13, up to 1% of the datasets gave no `"by_treatment"`
result, because the imputation or a model fit stopped. No method here is
reliable with skewed errors, which the normal imputation model does not
reproduce either.

These grids tested the MBCO test only. Coverage of the Monte-Carlo
interval for a model with an `X:M` term (`type = "mc"` with
`treatment_level`) was checked in a separate simulation; see
[`?infer`](https://data-wise.github.io/missingmed/reference/infer.md).

## Not covered here

- Models with a latent variable or a lavaan model string: the same test
  runs with `engine = "lavaan"` (maximum likelihood only); see the
  [*Structural equation
  models*](https://data-wise.github.io/missingmed/articles/lavaan-sem.html)
  article.
- FIML-based MBCO.
- IPW: `method = "ipw"` has no MBCO test.

## References

- Chan, K. W., & Meng, X.-L. (2022). Multiple improvements of multiple
  imputation likelihood ratio tests. *Statistica Sinica*.
  <https://doi.org/10.5705/ss.202019.0314>
- Grund, S., Lüdtke, O., & Robitzsch, A. (2023). Pooling methods for
  likelihood ratio tests in multiply imputed data sets. *Psychological
  Methods*, *28*(5), 1207–1221. <https://doi.org/10.1037/met0000556>
- Tofighi, D., & Kelley, K. (2020). Improved inference in mediation
  analysis: Introducing the model-based constrained optimization
  procedure. *Psychological Methods*, *25*(4), 496–515.
  <https://doi.org/10.1037/met0000259>
