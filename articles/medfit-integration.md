# Using missingmed with medfit

missingmed fits its regressions with
[medfit](https://data-wise.github.io/medfit/) and returns medfit
objects. This article shows how a medfit call maps to a missingmed one,
which medfit functions you can use on a pooled result, and which results
to take from missingmed instead. The code and its checks run each time
the site builds.

## Which package does what

| Package | Job |
|----|----|
| medfit | Fits the mediator and outcome models to **one** dataset and extracts the paths. |
| missingmed | Runs medfit on every imputed dataset, or on weighted complete cases, and pools the fits. |
| RMediation | Computes the Monte Carlo interval for the indirect effect. |

Two routes do not use medfit for the first fit. With
`engine = "lavaan"`,
[`run()`](https://data-wise.github.io/missingmed/reference/run.md) fits
with lavaan and medfit extracts the paths. The MBCO test refits the
model itself: with [`stats::glm()`](https://rdrr.io/r/stats/glm.html)
for regression models and with medfit for structural equation models.

If your data are complete, use medfit alone.

## The same formulas, with and without missing data

The example has a 0/1 treatment `X`, a covariate `C`, and a mediator `M`
with missing values that depend on `C`.

``` r

library(missingmed)
set.seed(1)
n <- 300
d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(n)
d$Y <- 0.3 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
d$M[runif(n) < plogis(-1 + 0.8 * d$C)] <- NA
```

medfit drops every row with a missing model variable:

``` r

cc <- medfit::fit_mediation(
  formula_y = Y ~ X + M + C,
  formula_m = M ~ X + C,
  data = d, treatment = "X", mediator = "M"
)
nobs(cc)
#> [1] 208
```

missingmed takes the same formulas and roles. The imputed data replace
`data`, and the fit is split into steps:

``` r

imp <- mice::mice(d, m = 20, method = "norm", printFlag = FALSE, seed = 1)
md <- set_md_mediation(imp,
  formula_y = Y ~ X + M + C,
  formula_m = M ~ X + C,
  treatment = "X", mediator = "M",
  conf_int = TRUE
)
fit <- run(md)
res <- pool(fit)
rbind(complete_cases = medfit::paths(cc), pooled = medfit::paths(res@pooled))
#>                        a         b   c_prime
#> complete_cases 0.5936888 0.2569555 0.2266968
#> pooled         0.5910741 0.2456057 0.2604179
```

### How the arguments map

| [`medfit::fit_mediation()`](https://data-wise.github.io/medfit/reference/fit_mediation.html) | [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md) |
|----|----|
| `formula_y`, `formula_m`, `treatment`, `mediator` | the same |
| `family_y`, `family_m` | the same |
| `data` | `data`: a [`mice::mids`](https://amices.org/mice/reference/mids.html) object, or a data frame with `method = "ipw"` |
| `engine` | `"glm"`, `"regmedint"` or `"lavaan"`; medfit’s other engines are not available |
| `m_star`, `engine_args` | inside `fit_args`, for example `fit_args = list(m_star = 1)`; `m_star` needs an `X:M` term |
| `se_type` | with imputed data, inside `fit_args`; with `method = "ipw"`, the `se_type` argument |
| `weights` | with `method = "ipw"`, missingmed estimates the weights itself |

missingmed accepts fewer models than medfit. [*Supported
models*](https://data-wise.github.io/missingmed/articles/supported-models.md)
lists the rules.

## medfit functions on missingmed results

Two places hold medfit objects:

- `res@pooled`, the pooled result;
- `per_imputation_list(fit)$per_imputation`, a list with one fit per
  imputation.

``` r

medfit::nie(res@pooled)
#> Natural Indirect Effect (NIE): 0.1452
medfit::pm(res@pooled)
#> Proportion Mediated (PM): 0.3579

each <- per_imputation_list(fit)$per_imputation
round(vapply(each, function(x) as.numeric(medfit::nie(x)), numeric(1)), 3)
#>     1     2     3     4     5     6     7     8     9    10    11    12    13 
#> 0.098 0.175 0.115 0.113 0.122 0.111 0.174 0.122 0.111 0.126 0.144 0.105 0.190 
#>    14    15    16    17    18    19    20 
#> 0.203 0.126 0.148 0.177 0.178 0.174 0.215
```

The spread across imputations shows how much the missing values matter
to the indirect effect.

| medfit function | Without `X:M` | With `X:M` |
|----|----|----|
| `nie()`, `nde()`, `te()`, `pm()`, `paths()` | works | works |
| [`coef()`](https://rdrr.io/r/stats/coef.html), [`vcov()`](https://rdrr.io/r/stats/vcov.html), [`nobs()`](https://rdrr.io/r/stats/nobs.html), [`tidy()`](https://generics.r-lib.org/reference/tidy.html), `glance()` | works | works |
| `quick()` | works | stops with an error |
| [`decompose()`](https://rdrr.io/r/stats/decompose.html) | stops with an error | works |

The table holds for the pooled object and for each imputation.

With a treatment-by-mediator interaction,
[`decompose()`](https://rdrr.io/r/stats/decompose.html) gives the
four-way decomposition of the pooled effect:

``` r

round(medfit::decompose(res_xm@pooled), 3)
#>     cde int_ref int_med     pie     nde     nie   total 
#>   0.282   0.022  -0.090   0.191   0.304   0.101   0.405
```

`nie()` on such a result is the total natural indirect effect. It
corresponds to `infer(type = "mc", treatment_level = 1)`.

**Mind the scale.** With a logit, probit or log link, these functions
still return numbers, but the numbers combine link-scale coefficients.
Do not read `nie()`, `nde()`, `te()` or `pm()` as effects on
probabilities or means. See section 5A of
[`vignette("technical")`](https://data-wise.github.io/missingmed/articles/technical.md).

## What to take from missingmed instead

| Do not use on a pooled result | Use instead | Why |
|----|----|----|
| [`confint()`](https://rdrr.io/r/stats/confint.html), or `tidy(conf_int = TRUE)`, for a path | the table from [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md), with `conf_int = TRUE` in [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md) | medfit uses a normal interval and ignores Rubin’s degrees of freedom |
| `tidy(conf_int = TRUE)` for the indirect effect | `infer(res, type = "mc")` | the product of two paths is not normally distributed |
| a likelihood-ratio test | `infer(fit, type = "mbco")` | the test needs the fit to each imputation; it is not available with `method = "ipw"` |
| [`medfit::bootstrap_mediation()`](https://data-wise.github.io/medfit/reference/bootstrap_mediation.html) with `method = "nonparametric"` | `infer(res, type = "mc")` | the pooled object holds no data to resample |

The interval for a single path shows the first point. Both columns use
the same estimate and standard error:

``` r

tab <- res@tidy_table
own <- tab[match(c("a", "b", "c_prime"), tab$term), ]
normal <- confint(res@pooled)[own$term, ]
data.frame(
  path = own$term, df = round(own$df, 1),
  pool_low = round(own$conf_low, 3), pool_high = round(own$conf_high, 3),
  confint_low = round(normal[, 1], 3), confint_high = round(normal[, 2], 3),
  row.names = NULL
)
#>      path    df pool_low pool_high confint_low confint_high
#> 1       a 177.4    0.328     0.854       0.330        0.853
#> 2       b  75.3    0.094     0.397       0.096        0.395
#> 3 c_prime 252.0   -0.006     0.526      -0.004        0.525
```

The interval from
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md) is
wider for every path. The gap grows as the degrees of freedom fall, so
it is largest with few imputations and many missing values.

For the indirect effect:

``` r

set.seed(2)
infer(res, type = "mc")$CI
#> [1] 0.0446984 0.2793450
infer(fit, type = "mbco")[["p"]]
#> [1] 0.003028779
```

The Monte Carlo interval also uses Rubin’s degrees of freedom: it draws
each path from a t distribution. Few imputations still make it wide, and
three were too few in our simulation, so use at least 20.

A single imputation is an ordinary medfit fit that keeps its completed
data, so the nonparametric bootstrap can resample it. Its intervals and
tests are too optimistic, because they treat the imputed values as
observed.

## Which medfit version you need

| medfit | What it means for missingmed |
|----|----|
| 0.14.0 | The minimum, including for the MBCO refits of structural equation models. |
| 0.19.0 | After a supported covariance failure, the MBCO test for a structural equation model can keep a null likelihood instead of stopping. The warning names the dataset and the null (`a = 0` or `b = 0`). |
| 0.27.0 | Stops for models that `engine = "regmedint"` cannot fit. Older versions silently fitted another model. Also corrects the direct effect described below. |

Two problems in versions before 0.27.0 can change your results:

- **`engine = "regmedint"`** with an
  [`offset()`](https://rdrr.io/r/stats/offset.html), no intercept, a
  transformed outcome or a link other than the default. The current
  missingmed stops for these models on an older medfit. missingmed
  0.11.3 and earlier did not, so refit any such analysis with
  `engine = "glm"`. For a mediator model with another link, use the
  identity link instead.
- **`engine = "glm"`** with a treatment-by-mediator interaction *and* an
  [`offset()`](https://rdrr.io/r/stats/offset.html) in the mediator
  model. The direct effect, the total effect, the proportion mediated
  and the `int_ref` component were wrong. The indirect effect was not
  affected. An `offset` argument in `fit_args` had the same problem. The
  current missingmed stops for these models on an older medfit.
  missingmed 0.11.4 and earlier did not, so refit any such analysis with
  medfit 0.27.0 or later. If you cannot update medfit and need only a
  test of the indirect effect,
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  is not affected.

Check your version with `packageVersion("medfit")`. medfit’s
[changelog](https://data-wise.github.io/medfit/news/index.html) has the
details.

## Imputation or FIML?

medfit can also handle missing values without imputation, by
full-information maximum likelihood (FIML), for some structural equation
models. This needs medfit 0.16.0 or later, and 0.17.0 for covariates or
two mediators. Its [page on missing
data](https://data-wise.github.io/medfit/articles/model-fiml.html) says
the method is “not statistically admitted” and lists the limits.

|  | missingmed (imputation) | medfit (FIML) |
|----|----|----|
| Variables | continuous, binary or count, depending on the model | continuous and jointly normal |
| Covariates | any number | at most two |
| Mediators | one | one, or two in parallel or in series |
| Variables that only help predict the missing values | can go in the imputation model | not available |
| MBCO test | yes | no |
| Departures from missing at random | [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md) | no |

Both assume that values are missing at random. Prefer missingmed for a
single mediator. Consider medfit’s FIML when you have two mediators, all
variables are continuous, and its limits suit your study.

## Next steps

- [*Reading the pooled
  results*](https://data-wise.github.io/missingmed/articles/reading-results.md)
  explains the table from
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md).
- [*Choosing an
  analysis*](https://data-wise.github.io/missingmed/articles/choosing-an-analysis.md)
  compares imputation, weighting and structural equation models.
- [*Supported
  models*](https://data-wise.github.io/missingmed/articles/supported-models.md)
  lists what each engine accepts.
