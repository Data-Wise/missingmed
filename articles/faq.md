# Frequently asked questions

### `pool()` gives an error about `mira` objects, or does the wrong thing

`mice` also exports
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md).
Whichever package is attached last masks the other, so
[`library(mice)`](https://github.com/amices/mice) after
[`library(missingmed)`](https://github.com/Data-Wise/missingmed) makes
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
mean [`mice::pool()`](https://amices.org/mice/reference/pool.html). Call
[`mice::mice()`](https://amices.org/mice/reference/mice.html) with the
prefix instead of attaching `mice`, or call
[`missingmed::pool()`](https://data-wise.github.io/missingmed/reference/pool.md).
The missingmed version forwards anything that is not a missingmed fit (a
[`mice::mira`](https://amices.org/mice/reference/mira.html), for
example) to
[`mice::pool()`](https://amices.org/mice/reference/pool.html), so it is
safe to keep missingmed’s
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md) in
front.

### Monte Carlo interval or MBCO test?

They answer different questions. `infer(type = "mc")` gives a confidence
interval for the indirect effect from the pooled estimates.
`infer(type = "mbco")` gives a likelihood-ratio test of $`H_0: ab = 0`$
and needs the per-imputation fits, so call it on the result of
[`run()`](https://data-wise.github.io/missingmed/reference/run.md), not
of [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md).
[`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)
covers the test;
[`vignette("worked-analysis")`](https://data-wise.github.io/missingmed/articles/worked-analysis.md)
uses both.

### Why does `infer()` ask for `treatment_level`?

The outcome model has a treatment-by-mediator interaction, so the
indirect effect is $`a (b + \theta_3 x)`$ and depends on the treatment
level $`x`$. missingmed does not pick $`x`$ for you. For a 0/1
treatment, `1` gives the total and `0` the pure natural indirect effect.
Section 3A of
[`vignette("technical")`](https://data-wise.github.io/missingmed/articles/technical.md)
has the details.

### What does `ariv` do?

It applies to `infer(type = "mbco")` and
[`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md).
With `ariv = "fixed"` (the default), every imputation’s likelihood ratio
is taken on the branch the stacked constrained fit chose ($`a = 0`$ or
$`b = 0`$). With `ariv = "own"`, each imputation uses its own winning
branch, which gives the statistic and `r4` of missingmed 0.4.0 but can
be liberal at high missingness (up to 8.3% at a 5% level for a Gaussian
model with 40% missing and n = 200; see *Operating characteristics* in
[`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)).
Use `"fixed"` unless you need to reproduce an earlier analysis. The
branch diagnostics are properties of the returned `MbcoMIResult`.

### How many imputations do I need?

The pooled variance adds $`(1 + 1/m)B`$ to the within-imputation
variance, and the Monte Carlo error of everything computed across
imputations shrinks as $`m`$ grows. A practical check: rerun with a
larger `m` and a different seed, and see whether the conclusions move.
The `fmi` column of `pool(fit)@tidy_table` reports the fraction of
missing information per coefficient.

### My model has a moderator. Can I use it?

The [formula
interface](https://data-wise.github.io/missingmed/articles/supported-models.md)
allows a treatment-by-mediator interaction in Gaussian identity-link
models. For an interaction between the mediator and another covariate,
use
[`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
on a list of completed data frames. The
[cookbook](https://data-wise.github.io/missingmed/articles/cookbook.html#test-a-moderated-model)
shows an example.

### Binary mediator or outcome?

Set `family_m = binomial()` or `family_y = binomial()`. The indirect
effect is then a product of coefficients on the link scale, not a
difference in probabilities; section 5A of
[`vignette("technical")`](https://data-wise.github.io/missingmed/articles/technical.md)
explains the caveat. `infer(type = "mc")` warns about this once per
session (any non-identity link, including poisson). To silence it, wrap
the call in
`suppressWarnings(..., classes = "missingmed_link_scale_warning")`.

### MI or IPW?

`method = "mi"` takes a `mids` object and pools across imputations.
`method = "ipw"` takes the raw data frame and reweights the complete
cases by the inverse probability of being complete, with sandwich
standard errors by default. MBCO is not available for IPW fits.

### What scale is `delta` in `sensitivity_mnar()` on?

The scale of the target variable’s imputation model: an additive shift
for a continuous target, a log-odds shift for a binary one. Section 5B.2
of
[`vignette("technical")`](https://data-wise.github.io/missingmed/articles/technical.md)
shows how to translate a delta into a statement about non-respondents.

### Why does `infer()` warn that an argument was ignored?

Some arguments apply to one inference type only, such as `level`, `n.mc`
and `treatment_level` for `"mc"` and `ariv` for `"mbco"`. Passing one to
the other type warns, so a typo or a mismatched argument is not silently
dropped.

### Structural equation models and latent mediators?

Yes, since 0.6.0. The glm path fits regression models through medfit;
for a structural equation model, including a latent mediator, use
`set_md_mediation(engine = "lavaan")` with the lavaan syntax in `model`
and the `outcome` named. `infer(type = "mc")` and `infer(type = "mbco")`
both work for lavaan MI fits (MBCO with maximum likelihood only; it is
refused for `MLR`, `MLM`, `WLSMV`, `group`, `ordered` and
`sampling.weights`). See the *Structural equation models* article and
the *Migrating from the S4 API* article.

[`run()`](https://data-wise.github.io/missingmed/reference/run.md) uses
lavaan. SEM MBCO refits use medfit 0.14.0 or later and accept a narrower
set of syntax and options. Keeping a null likelihood after a supported
covariance failure requires medfit 0.19.0 or later. See [*The MBCO test
with a lavaan
fit*](https://data-wise.github.io/missingmed/articles/lavaan-sem.html#the-mbco-test-with-a-lavaan-fit)
for the allowed options and how to read the warning. Use
`fit_args = list()` for defaults.

### Can I use medfit functions on the result?

Yes. `pool(fit)@pooled` is a medfit object, so
[`medfit::nie()`](https://data-wise.github.io/medfit/reference/nie.html),
[`medfit::pm()`](https://data-wise.github.io/medfit/reference/pm.html),
[`medfit::paths()`](https://data-wise.github.io/medfit/reference/paths.html)
and others work on it. Take intervals from
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md) or
[`infer()`](https://data-wise.github.io/missingmed/reference/infer.md),
not from [`confint()`](https://rdrr.io/r/stats/confint.html). Only
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
uses Rubin’s degrees of freedom; for the Monte Carlo interval of
[`infer()`](https://data-wise.github.io/missingmed/reference/infer.md),
use at least 20 imputations. See [*Using missingmed with
medfit*](https://data-wise.github.io/missingmed/articles/medfit-integration.md).

### Which medfit version do I need?

0.14.0 is the minimum. Use 0.27.0 or later with `engine = "regmedint"`,
or with a treatment-by-mediator interaction and an
[`offset()`](https://rdrr.io/r/stats/offset.html) in the mediator model:
older versions can give wrong results for some of these models, and
missingmed stops for them. See [*Which medfit version you
need*](https://data-wise.github.io/missingmed/articles/medfit-integration.html#which-medfit-version-you-need).

### Why does `run()` or `sensitivity_mnar()` warn that passing arguments is deprecated?

Since 0.7.0, fitting options belong in
[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md),
where they are stored on the object and reused by every later refit
(including the refits inside
[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)).
Passing them through `run(...)` or `sensitivity_mnar(...)` still works
but warns (a lifecycle deprecation warning, shown once per session; set
`options(lifecycle_verbosity = "warning")` to see every one). For
example, use `fit_args` to set the mediator reference value in a model
with a treatment-by-mediator interaction. The
[cookbook](https://data-wise.github.io/missingmed/articles/cookbook.html#move-fitting-options-out-of-run)
runs this example.

``` r

md <- set_md_mediation(imp, Y ~ X * M + C, M ~ X + C,
  treatment = "X", mediator = "M", fit_args = list(m_star = 0)
)
fit <- run(md)
```

A name that is already in `fit_args` cannot also be passed through
`run(...)`; that is an error. For `engine = "lavaan"`, `fit_args` holds
options for [`lavaan::sem()`](https://rdrr.io/pkg/lavaan/man/sem.html).

### `infer(type = "mbco")` stopped with “model did not converge”

One of the refits behind the test did not converge, and a
likelihood-ratio statistic from a non-converged fit is not a likelihood
ratio, so the test stops rather than return a p-value. The message names
the dataset (an imputation, or the stacked data), the branch (`full`,
`a = 0` or `b = 0`) and the model (`mediator` or `outcome`). The usual
causes are a binary outcome that a predictor separates almost perfectly,
a sparse factor level, or variables on very different scales: rescale,
merge sparse levels, or simplify the model. A fit that converged but
carries glm’s “fitted probabilities numerically 0 or 1” warning is not
refused; treat its p-value with care. The *Reference card* lists the
other messages.

In
[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
the same failure stops the sweep at that rung, and the message names the
rung and its delta. To keep the rungs that worked, pass
`on_error = "continue"`: the failed rungs read as `NA`,
[`tidy()`](https://generics.r-lib.org/reference/tidy.html) gains an
`error` column with each message, and a warning names them.

### How do I cite missingmed?

``` r

citation("missingmed")
```
