# Getting started with missingmed

**missingmed** estimates an indirect effect when some values are
missing. You describe the model, fit it to each imputed dataset, pool
the fits, and ask for an interval or a test. Each step is one function:

    set_md_mediation()  ->  run()  ->  pool()  ->  infer()
       MDMediationData    MDMediationFit  MDMediationResult   CI / MBCO

It fits the models with [medfit](https://data-wise.github.io/medfit/)
and computes the interval with
[RMediation](https://data-wise.github.io/rmediation/).

## A worked example

Before running the example, follow the [installation
instructions](https://data-wise.github.io/missingmed/index.html#installation)
for missingmed and its tested dependency versions.

We simulate a simple mediation model `X -> M -> Y` with a confounder
`C`, delete some values completely at random (the simplest case), and
impute with `mice`. The true indirect effect is `0.5 * 0.4 = 0.20`.

``` r

library(missingmed)

set.seed(1)
n <- 300
C <- rnorm(n)
X <- rbinom(n, 1, plogis(0.3 * C))
M <- 0.5 * X + 0.3 * C + rnorm(n)
Y <- 0.2 * X + 0.4 * M + 0.3 * C + rnorm(n)
d <- data.frame(X = X, M = M, Y = Y, C = C)
d$M[sample(n, 45)] <- NA
d$Y[sample(n, 30)] <- NA

imp <- mice::mice(d, m = 20, method = "norm", printFlag = FALSE, seed = 1)
```

### 1. Specify the mediation model

[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
records the outcome and mediator formulas plus the treatment/mediator
roles.

``` r

md <- set_md_mediation(
  imp,
  formula_y = Y ~ X + M + C,
  formula_m = M ~ X + C,
  treatment = "X",
  mediator  = "M"
)
md
#> <MDMediationData>
#>   estimator (method): mi | mechanism: mar 
#>   imputations (m)   : 20 
#>   treatment / mediator: X / M 
#>   outcome model : Y ~ X + M + C 
#>   mediator model: M ~ X + C 
#>   engine: glm
```

### 2. Fit each imputation

[`run()`](https://data-wise.github.io/missingmed/reference/run.md) fits
both regressions in every imputed dataset.

``` r

fit <- run(md)
fit
#> <MDMediationFit>
#>   per-imputation fits: 20 named medfit::MediationData
#>   engine: glm 
#>   per-imputation a*b: mean = 0.2071 (range 0.164 to 0.2499 )
#>   -> pool() for Rubin's-rules estimates; infer() for CIs / MBCO
```

### 3. Pool with Rubin’s rules

[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
combines the fits into one set of estimates and standard errors. In the
table, `a` is the effect of the treatment on the mediator, `b` the
effect of the mediator on the outcome, and `c_prime` the direct effect.

``` r

res <- pool(fit)
summary(res)
#> Pooled mediation result (Rubin's rules)
#>   imputations (m): 20 | engine: glm 
#> 
#>           term    estimate  std_error       var_w        var_b     var_tot
#>  m_(Intercept) -0.08489317 0.09192646 0.007519051 0.0008870696 0.008450474
#>            m_X  0.53915419 0.13533394 0.016003050 0.0022021193 0.018315275
#>            m_C  0.28697559 0.07080565 0.004315363 0.0006648342 0.005013439
#>  y_(Intercept)  0.10726203 0.08713187 0.007244133 0.0003312671 0.007591963
#>            y_X -0.03313733 0.13197127 0.016308574 0.0010550866 0.017416415
#>            y_M  0.38473214 0.06679737 0.003235823 0.0011676816 0.004461889
#>            y_C  0.31858147 0.07284818 0.004411376 0.0008528395 0.005306857
#>              a  0.53915419 0.13533394 0.016003050 0.0022021193 0.018315275
#>              b  0.38473214 0.06679737 0.003235823 0.0011676816 0.004461889
#>        c_prime -0.03313733 0.13197127 0.016308574 0.0010550866 0.017416415
#>   statistic       df        riv        fmi      p_value
#>  -0.9234901 224.7749 0.12387508 0.11803419 3.567421e-01
#>   3.9838802 211.9455 0.14448654 0.13437574 9.321948e-05
#>   4.0530044 201.6803 0.16176527 0.14765169 7.216358e-05
#>   1.2310310 272.1153 0.04801546 0.05275222 2.193742e-01
#>  -0.2510951 260.0699 0.06792997 0.07072796 8.019389e-01
#>   5.7596897 115.4214 0.37890377 0.28703425 7.103121e-08
#>   4.3732248 178.8866 0.20299369 0.17788086 2.074176e-05
#>   3.9838802 211.9455 0.14448654 0.13437574 9.321948e-05
#>   5.7596897 115.4214 0.37890377 0.28703425 7.103121e-08
#>  -0.2510951 260.0699 0.06792997 0.07072796 8.019389e-01
#> 
#>   indirect effect a*b = 0.2074
```

`res@pooled` is a medfit object, so medfit functions such as `nie()`
(the indirect effect) and `pm()` (the proportion mediated) work on it.
The *Using missingmed with medfit* article on the package website lists
what works and what to take from missingmed instead.

### 4. Inference on the indirect effect

The Monte Carlo interval for the indirect effect `a * b`:

``` r

infer(res, type = "mc")
#> $CI
#> [1] 0.09489627 0.34193148
#> 
#> $Estimate
#> [1] 0.2070435
#> 
#> $SE
#> [1] 0.06275147
#> 
#> $MC.Error
#> [1] 0.0001984376
```

`CI` is the 95% interval. If it excludes zero, the data support an
indirect effect.

For a test of no indirect effect, use the MBCO test. It needs the fits,
not the pooled result
([`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)
explains why):

``` r

infer(fit, type = "mbco", ariv = "fixed")
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 20 imputations)
#>   D4 = 15.69 on F(1, 1361), p = 7.864e-05
#>   r4 = 0.134 (ariv = "fixed") | d_S = 17.79 
#>   stacked constrained fit: a = 0 branch
#>   imputations on the a = 0 branch: 100% (not mixed)
```

`p` is the p-value of the test: a small one is evidence of an indirect
effect.
[`vignette("worked-analysis")`](https://data-wise.github.io/missingmed/articles/worked-analysis.md)
goes through a full analysis.

## A binary mediator (or outcome)

[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
takes `family_m` and `family_y` and passes them to
[`medfit::fit_mediation()`](https://data-wise.github.io/medfit/reference/fit_mediation.html),
whose engine is a GLM. Nothing else in the pipeline changes – the same
four verbs handle a binary mediator:

``` r

set.seed(7)
Mb <- rbinom(n, 1, plogis(-0.2 + 1.2 * X + 0.3 * C))
Yb <- 0.2 * X + 1.0 * Mb + 0.3 * C + rnorm(n)
db <- data.frame(X = X, M = Mb, Y = Yb, C = C)
db$M[sample(n, 45)] <- NA

impb <- mice::mice(db, m = 20, printFlag = FALSE)
mdb <- set_md_mediation(impb, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M",
  family_m = binomial()
)
infer(pool(run(mdb)), type = "mc")
#> Warning: The indirect effect is on the link scale: mediator model link = "logit".
#> ℹ a*b and its interval are products of link-scale coefficients, not a difference in probabilities or means.
#> ℹ See https://data-wise.github.io/missingmed/articles/reading-results.html#binary-and-count-models
#> This warning is displayed once per session.
#> $CI
#> [1] 0.4297815 1.8486130
#> 
#> $Estimate
#> [1] 1.102428
#> 
#> $SE
#> [1] 0.361669
#> 
#> $MC.Error
#> [1] 0.001143698
```

The mediator can also be a factor with two levels, or logical. The
second level, or `TRUE`, counts as 1.

**Mind the scale.** The effect is now a product of a difference in the
log-odds of `M` and a difference in the mean of `Y`. It is not a
difference in probabilities or in the mean of `Y`. See [*Reading the
pooled
results*](https://data-wise.github.io/missingmed/articles/reading-results.html#binary-and-count-models).

## Structural equation models and latent mediators

For a model that is easier to state as lavaan syntax, or a mediator
measured by several indicators, use `engine = "lavaan"`: give the syntax
in `model` and name the `outcome`. The verbs are the same, and so are
`infer(type = "mc")` and `infer(type = "mbco")` (maximum likelihood
only). The *Structural equation models* article on the package website
works through an observed path model and a latent mediator, and the
*Reference card* shows what each engine supports.

## Migrating from the S4 API

The S4 entry points (`set_sem()`, `run_sem()`, `pool_sem()`) were
**removed** in 0.6.0 in favor of the S7 verbs above (as
[`.Defunct()`](https://rdrr.io/r/base/Defunct.html) stubs that named
their replacement), and the stubs themselves were deleted in 0.7.0. The
*Migrating from the S4 API* article on the package website maps each old
call to its S7 replacement.
