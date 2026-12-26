# Getting started with missingmed

**missingmed** runs regression-based mediation across multiply imputed
datasets and pools with Rubin’s rules. It is a thin orchestration layer:
it **fits** each imputation with
[medfit](https://data-wise.github.io/medfit/) and delegates
**inference** to [RMediation](https://data-wise.github.io/rmediation/).
The S7 pipeline is four verbs:

    set_md_mediation()  ->  run()  ->  pool()  ->  infer()
       MDMediationData    MDMediationFit  MDMediationResult   CI / MBCO

## A worked example

Before running the example, follow the [installation
instructions](https://data-wise.github.io/missingmed/index.html#installation)
for missingmed and its tested dependency versions.

We simulate a simple mediation model `X -> M -> Y` with a confounder
`C`, impose some MAR missingness, and impute with `mice`.

``` r

library(missingmed)

set.seed(2026)
n <- 300
C <- rnorm(n)
X <- rbinom(n, 1, plogis(0.3 * C))
M <- 0.5 * X + 0.3 * C + rnorm(n)
Y <- 0.2 * X + 0.4 * M + 0.3 * C + rnorm(n)
d <- data.frame(X = X, M = M, Y = Y, C = C)
d$M[sample(n, 45)] <- NA
d$Y[sample(n, 30)] <- NA

imp <- mice::mice(d, m = 20, method = "norm", printFlag = FALSE)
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
every imputed dataset with
[`medfit::fit_mediation()`](https://data-wise.github.io/medfit/reference/fit_mediation.html),
yielding a list of **named**
[`medfit::MediationData`](https://data-wise.github.io/medfit/reference/MediationData.html)
objects.

``` r

fit <- run(md)
fit
#> <MDMediationFit>
#>   per-imputation fits: 20 named medfit::MediationData
#>   engine: glm 
#>   per-imputation a*b: mean = 0.3469 (range 0.2684 to 0.4085 )
#>   -> pool() for Rubin's-rules estimates; infer() for CIs / MBCO
```

### 3. Pool with Rubin’s rules

[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
combines the per-imputation estimates and variance-covariance into a
single **named** pooled
[`medfit::MediationData`](https://data-wise.github.io/medfit/reference/MediationData.html).

``` r

res <- pool(fit)
summary(res)
#> Pooled mediation result (Rubin's rules)
#>   imputations (m): 20 | engine: glm 
#> 
#>           term    estimate  std_error       var_w        var_b     var_tot
#>  m_(Intercept) -0.16522317 0.08238139 0.005746617 0.0009905497 0.006786694
#>            m_X  0.93925967 0.11601493 0.012281822 0.0011215648 0.013459465
#>            m_C  0.28887608 0.06017413 0.003393052 0.0002170228 0.003620926
#>  y_(Intercept) -0.06574674 0.08649197 0.006525312 0.0009100461 0.007480860
#>            y_X  0.25996102 0.14419632 0.017044636 0.0035694682 0.020792577
#>            y_M  0.36924532 0.06955480 0.003766726 0.0010201381 0.004837871
#>            y_C  0.34579037 0.06714072 0.004105318 0.0003833889 0.004507877
#>              a  0.93925967 0.11601493 0.012281822 0.0011215648 0.013459465
#>              b  0.36924532 0.06955480 0.003766726 0.0010201381 0.004837871
#>        c_prime  0.25996102 0.14419632 0.017044636 0.0035694682 0.020792577
#>   statistic       df        riv        fmi      p_value
#>  -2.0055884 190.8687 0.18098947 0.16198767 4.631251e-02
#>   8.0960239 242.8639 0.09588505 0.09491838 2.744109e-14
#>   4.8006690 261.3907 0.06715899 0.07002101 2.663939e-06
#>  -0.7601485 210.1770 0.14643720 0.13591593 4.480177e-01
#>   1.8028271 170.6753 0.21988981 0.18969381 7.317953e-02
#>   5.3086960 143.9181 0.28437031 0.23200734 4.094163e-07
#>   5.1502330 240.7112 0.09805776 0.09677469 5.412586e-07
#>   8.0960239 242.8639 0.09588505 0.09491838 2.744109e-14
#>   5.3086960 143.9181 0.28437031 0.23200734 4.094163e-07
#>   1.8028271 170.6753 0.21988981 0.18969381 7.317953e-02
#> 
#>   indirect effect a*b = 0.3468
```

`res@pooled` is a medfit object, so medfit functions such as `nie()`
(the indirect effect) and `pm()` (the proportion mediated) work on it.
The *Using missingmed with medfit* article on the package website lists
what works and what to take from missingmed instead.

### 4. Inference on the indirect effect

The Monte-Carlo / distribution-of-the-product CI is computed by
RMediation on the pooled object:

``` r

infer(res, type = "mc")
#> $CI
#> [1] 0.2040696 0.5107304
#> 
#> $Estimate
#> [1] 0.34706
#> 
#> $SE
#> [1] 0.07851401
#> 
#> $MC.Error
#> [1] 0.0002482831
```

For the **MBCO** likelihood-ratio test of `H0: a*b = 0`, use the fit
object (see
[`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)
for why pooling does not commute with MBCO):

``` r

infer(fit, type = "mbco", ariv = "fixed")
#> <MbcoMIResult> D4-stacked MBCO test of H0: a*b = 0 (m = 20 imputations)
#>   D4 = 24.97 on F(1, 248.8), p = 1.101e-06
#>   r4 = 0.3818 (ariv = "fixed") | d_S = 34.5 
#>   stacked constrained fit: b = 0 branch
#>   imputations on the a = 0 branch: 0% (not mixed)
```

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

impb <- mice::mice(db, m = 10, printFlag = FALSE)
mdb <- set_md_mediation(impb, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M",
  family_m = binomial()
)
infer(pool(run(mdb)), type = "mc")
#> Warning: The indirect effect is on the link scale: mediator model link = "logit".
#> ℹ a*b and its interval are products of link-scale coefficients, not a difference in probabilities or means.
#> ℹ See the FAQ, "Binary mediator or outcome?", and section 5A of vignette("technical").
#> This warning is displayed once per session.
#> $CI
#> [1] 0.3193113 1.4807899
#> 
#> $Estimate
#> [1] 0.8681375
#> 
#> $SE
#> [1] 0.2967787
#> 
#> $MC.Error
#> [1] 0.0009384967
```

**Mind the scale.** With a non-identity link, `a` and `b` are link-scale
coefficients, so `a * b` and its interval are on the link scale as well
– here, a change in `Y` per log-odds of `M`. It is not a risk difference
or an odds ratio, and exponentiating it does not make one.
[`vignette("technical")`](https://data-wise.github.io/missingmed/articles/technical.md)
has the full table and the reasoning.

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
