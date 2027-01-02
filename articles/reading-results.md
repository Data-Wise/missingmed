# Reading the pooled results

[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
returns an `MDMediationResult`. This article reads its table column by
column, shows what
[`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
adds, and says what each number does and does not tell you.

``` r

library(missingmed)
set.seed(1)
n <- 300
d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(n)
d$Y <- 0.3 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
d$M[runif(n) < plogis(-1 + 0.8 * d$C)] <- NA
imp <- mice::mice(d, m = 20, method = "norm", printFlag = FALSE, seed = 1)
md <- set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M",
  conf_int = TRUE, conf_level = 0.95
)
fit <- run(md)
res <- pool(fit)
```

## The table

``` r

tab <- res@tidy_table
names(tab)
#>  [1] "term"      "estimate"  "std_error" "var_w"     "var_b"     "var_tot"  
#>  [7] "statistic" "df"        "riv"       "fmi"       "p_value"   "conf_low" 
#> [13] "conf_high"
```

| Column | Meaning |
|----|----|
| `term` | Coefficient. The mediator model’s terms start `m_`, the outcome model’s `y_`; `a`, `b`, `c_prime` are the three path aliases. A model with an `X:M` term has more rows; see [below](#with-a-treatment-by-mediator-interaction). |
| `estimate` | Rubin’s pooled point estimate: the mean over imputations. |
| `std_error` | Square root of the total variance. |
| `var_w`, `var_b`, `var_tot` | Within-imputation, between-imputation and total variance, with `var_tot = var_w + (1 + 1/m) var_b`. |
| `statistic` | `estimate / std_error`. |
| `df` | Degrees of freedom for the reference distribution (below). |
| `riv` | Relative increase in variance due to missing data. |
| `fmi` | Fraction of missing information. |
| `p_value` | Two-sided p-value on that reference distribution. |
| `conf_low`, `conf_high` | Only if `conf_int = TRUE`, at `conf_level`. |

``` r

tab[tab$term %in% c("a", "b", "c_prime"),
  c("term", "estimate", "std_error", "df", "riv", "fmi", "p_value", "conf_low", "conf_high")]
#>       term  estimate  std_error        df        riv        fmi      p_value
#> 8        a 0.5910741 0.13342074 177.44658 0.20676201 0.18052078 1.643902e-05
#> 9        b 0.2456057 0.07617593  75.25673 0.62368047 0.39985538 1.869350e-03
#> 10 c_prime 0.2604179 0.13508756 251.96744 0.08066883 0.08190573 5.500752e-02
#>        conf_low conf_high
#> 8   0.327778525 0.8543696
#> 9   0.093863941 0.3973474
#> 10 -0.005626707 0.5264626
```

## Degrees of freedom

More imputations and less missing information give more degrees of
freedom, and so narrower intervals.

With more than one imputation the reference is Student’s *t* with the
Barnard–Rubin degrees of freedom. It uses the complete-data degrees of
freedom of the model the coefficient belongs to (the rows with a weight
above zero, minus the coefficients that the model could estimate), so a
small sample is not treated as an infinite one. For binomial and Poisson
models, for a nonlinear regmedint `yreg` (such as `"logistic"` or
`"negbin"`), and for lavaan fits, the complete-data degrees of freedom
are infinite and the reference is a large-sample *t* (with `m > 1`) or a
normal (with `m = 1`).

With a single fit (`m = 1`) there is no between-imputation variance:
`riv` and `fmi` are zero and `df` is the complete-data value, so the
table is the ordinary Wald table of that fit.

## `riv` and `fmi`

`riv` is how much larger the variance is because of the missing data;
`fmi` is the share of the total information that is missing. Large
values (say `fmi` above 0.5) mean the answer leans heavily on the
imputation model. They are estimated from `m` imputations and are noisy
for small `m`: with `m = 5`, treat them as rough.

``` r

round(range(tab$fmi), 3)
#> [1] 0.047 0.433
```

## Confidence intervals of single coefficients

`conf_low` and `conf_high` bound **one coefficient** on Rubin’s *t*
reference. They are not an interval for the indirect effect, which is a
product of two coefficients and is not normally distributed.

## With a treatment-by-mediator interaction

A model with an `X:M` term has these extra rows. `theta3` is the
interaction and `b0` the intercept of the mediator model. The others are
effects of a one-unit increase in the treatment:

| `term` | Effect | Test and interval |
|----|----|----|
| `nde` | natural direct effect | in the table |
| `nie` | total natural indirect effect | `infer(type = "mc", treatment_level = 1)` |
| `total_effect` | total effect, `nde + nie` | in the table |
| `cde` | controlled direct effect, at the mediator level `m_star` (default 0) | in the table |
| `int_ref` | reference interaction, `nde - cde` | in the table |
| `int_med` | mediated interaction, `nie - pie` | `infer(type = "mc", effect = "int_med")` |
| `pie` | pure natural indirect effect | `infer(type = "mc", treatment_level = 0)` |

``` r

fit_xm <- run(set_md_mediation(imp, Y ~ X * M + C, M ~ X + C,
  treatment = "X", mediator = "M", conf_int = TRUE
))
tab_xm <- pool(fit_xm)@tidy_table
tab_xm[tab_xm$term %in% c("nde", "nie", "total_effect"),
  c("term", "estimate", "std_error", "df", "p_value", "conf_low", "conf_high")]
#>            term  estimate  std_error       df     p_value   conf_low conf_high
#> 18          nde 0.3044027 0.13863587 263.4980 0.028985454 0.03142754 0.5773778
#> 19          nie 0.1006233 0.06202685 117.0890          NA         NA        NA
#> 20 total_effect 0.4050259 0.12873527 292.9186 0.001824326 0.15166262 0.6583893
```

`nie` and its parts `int_med` and `pie` are products of coefficients,
like `a * b`. So their p-value and interval are `NA`. The `df` of the
effects uses the smaller complete-data degrees of freedom of the two
models. The standard errors describe the effects at the covariate means
of your sample: they include the uncertainty from imputing the
covariates, not that of drawing another sample of them.

## The indirect effect: `infer()`

``` r

set.seed(2)
mc <- infer(res, type = "mc", n.mc = 20000)
mc
#> $CI
#> [1] 0.04433036 0.28150960
#> 
#> $Estimate
#> [1] 0.1463095
#> 
#> $SE
#> [1] 0.06000543
#> 
#> $MC.Error
#> [1] 0.0004243025
```

`type = "mc"` draws `a` and `b` from t distributions with the pooled
estimates, covariance and `df` of the table above, and reports the
percentile interval of `a * b` (via RMediation). Report `$CI`, the
interval. `$Estimate` is the point estimate and `$SE` its standard
error. `$MC.Error` is simulation error only; raise `n.mc` to shrink it.
Those three describe normal draws (see
[`?infer`](https://data-wise.github.io/missingmed/reference/infer.md)).

For the point estimates alone, `medfit::nie(res@pooled)` and
`medfit::pm(res@pooled)` give the indirect effect and the proportion
mediated. [*Using missingmed with
medfit*](https://data-wise.github.io/missingmed/articles/medfit-integration.md)
lists the medfit functions that work on a pooled result.

`level` defaults to the `conf_level` you set on the data object; an
explicit `level =` in
[`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
wins.

## Binary and count models

With `family_m = binomial()`, `family_y = binomial()` or
`family_y = poisson()`, the paths of that model are coefficients on the
log-odds or log scale. The indirect effect and its interval are products
of two paths, each on the scale of its own model:

| Model | `a` | `b` | `a * b` is |
|----|----|----|----|
| both Gaussian | difference in means | difference in means | a difference in means |
| binary mediator | log-odds | difference in means | a product of the two, not a difference in the mean of `Y` |
| binary outcome | difference in means | log-odds | in log-odds |
| count outcome | difference in means | log-rate | in log-rate |

It is **not** a difference in probabilities, a risk ratio or an odds
ratio, and `exp(a * b)` does not make it one. The same holds for
[`medfit::nie()`](https://data-wise.github.io/medfit/reference/nie.html)
and
[`medfit::pm()`](https://data-wise.github.io/medfit/reference/pm.html)
on such a result. missingmed does not compute effects on the probability
scale.

The test does not have this problem: whether the indirect effect is zero
does not depend on the scale.

`infer(type = "mc")` warns about the scale once per session. To silence
it, wrap the call in
`suppressWarnings(..., classes = "missingmed_link_scale_warning")`.

## A test instead of an interval

The D4-stacked MBCO test needs the per-imputation fits, so call it on
the fit, not on the pooled result:

``` r

mb <- infer(fit, type = "mbco")
mb
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 20 imputations)
#>   D4 = 9.245 on F(1, 97.98), p = 0.003029
#>   r4 = 0.7868 (ariv = "fixed") | d_S = 16.52 
#>   stacked constrained fit: b = 0 branch
#>   imputations on the a = 0 branch: 20% (mixed)
```

`mb["p"]` is the p-value, `mb["D4"]` the statistic, `mb["nu"]` its
denominator degrees of freedom. See [*Testing an indirect effect with
incomplete
data*](https://data-wise.github.io/missingmed/articles/mbco-mi.md).

## What is not in the table

- A p-value for the **indirect effect** itself, with or without an
  interaction: use
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md).
- A test of the missing-at-random assumption: none exists, and
  missingmed does not pretend to give one.
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  shows how far a conclusion moves when MAR fails.
- For lavaan fits, the variance rows (`M~~M`) have `NA` statistic and
  p-value by design (covariances between different variables keep their
  test); see the *Structural equation models* article.

Next: [*Writing up the
results*](https://data-wise.github.io/missingmed/articles/reporting.md).
