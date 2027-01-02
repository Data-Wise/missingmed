# Frequently asked questions

Got an error or a warning? Look it up in [*When something
fails*](https://data-wise.github.io/missingmed/articles/troubleshooting.md).

### `pool()` fails with “Argument ‘object’ not a list”

R is using [`mice::pool()`](https://amices.org/mice/reference/pool.html)
because mice was attached last. See [*When something
fails*](https://data-wise.github.io/missingmed/articles/troubleshooting.html#pool-fails-with-argument-object-not-a-list).

### Monte Carlo interval or MBCO test?

They answer different questions. `infer(type = "mc")` gives a confidence
interval for the indirect effect from the pooled estimates.
`infer(type = "mbco")` gives a likelihood-ratio test of \\H_0: ab = 0\\
and needs the per-imputation fits, so call it on the result of
[`run()`](https://data-wise.github.io/missingmed/reference/run.md), not
of [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md).
[`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)
covers the test;
[`vignette("worked-analysis")`](https://data-wise.github.io/missingmed/articles/worked-analysis.md)
uses both.

### Should I center a year or another variable with a large mean?

Yes, before you take its square or a higher power: use `C - 2000`, not
`C`, for a calendar year. `I(C^3)` of an uncentered year has already
lost digits when the model sees it. In missingmed 0.13.0 and earlier,
the MBCO test of such a model could give a wrong p-value without a
warning. Newer versions give the right one, or stop and ask you to
center.

### Why does `infer()` ask for `treatment_level`?

With an `X:M` term the indirect effect depends on the treatment level.
See [*When something
fails*](https://data-wise.github.io/missingmed/articles/troubleshooting.html#infer-asks-for-treatment_level).

### Where are the direct and total effects of a model with `X:M`?

In the rows `nde` and `total_effect` of the table from
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md),
with a standard error, a p-value and, with `conf_int = TRUE`, an
interval. See [*Reading the pooled
results*](https://data-wise.github.io/missingmed/articles/reading-results.html#with-a-treatment-by-mediator-interaction).

### What does `ariv` do?

It is an option of the test, for the case where the imputations disagree
about which path is closer to zero. Keep the default, `"fixed"`, unless
you must reproduce an analysis from missingmed 0.4.0 or earlier. See
[*Testing an indirect
effect*](https://data-wise.github.io/missingmed/articles/mbco-mi.html#ariv-fixed-or-own).

### How many imputations do I need?

Use at least 20. Use more when much information is missing: the `fmi`
column of `pool(fit)@tidy_table` gives the share for each coefficient. A
practical check is to rerun with a larger `m` and a different seed, and
see whether the conclusions move. With 2 to 4 imputations the interval
can be very wide, and
[`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
warns. See [*Preparing the
imputations*](https://data-wise.github.io/missingmed/articles/imputation.html#how-many-imputations).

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

Set `family_m = binomial()` or `family_y = binomial()`. A binary
mediator can be 0/1, logical or, with `engine = "glm"`, a factor with
two levels. The indirect effect is then a product that involves
log-odds, not a difference in probabilities. See [*Reading the pooled
results*](https://data-wise.github.io/missingmed/articles/reading-results.html#binary-and-count-models).

### MI or IPW?

Use imputation unless you cannot defend an imputation model. See
[*Choosing an
analysis*](https://data-wise.github.io/missingmed/articles/choosing-an-analysis.md).

### What scale is `delta` in `sensitivity_mnar()` on?

The scale of the target variable’s imputation model: an additive shift
for a continuous target, a log-odds shift for a binary one. See
[*Sensitivity
analysis*](https://data-wise.github.io/missingmed/articles/sensitivity-mnar.html#delta-is-conditional-msp-is-what-happened).

### Why does `infer()` warn that an argument was ignored?

The argument belongs to the other `type`. See [*When something
fails*](https://data-wise.github.io/missingmed/articles/troubleshooting.html#an-argument-was-ignored).

### Structural equation models and latent mediators?

Yes, since 0.6.0. The glm path fits regression models through medfit;
for a structural equation model, including a latent mediator, use
`set_md_mediation(engine = "lavaan")` with the lavaan syntax in `model`
and the `outcome` named. The interval and the test both work; the test
has [some
limits](https://data-wise.github.io/missingmed/articles/lavaan-sem.html#what-it-does-not-support).
See [*Structural equation
models*](https://data-wise.github.io/missingmed/articles/lavaan-sem.md).

### Can I use medfit functions on the result?

Yes. `pool(fit)@pooled` is a medfit object, so
[`medfit::nie()`](https://data-wise.github.io/medfit/reference/nie.html),
[`medfit::pm()`](https://data-wise.github.io/medfit/reference/pm.html),
[`medfit::paths()`](https://data-wise.github.io/medfit/reference/paths.html)
and others work on it. Take intervals from
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md) or
[`infer()`](https://data-wise.github.io/missingmed/reference/infer.md),
not from [`confint()`](https://rdrr.io/r/stats/confint.html). Those two
use Rubin’s degrees of freedom and
[`confint()`](https://rdrr.io/r/stats/confint.html) does not. Use at
least 20 imputations. See [*Using missingmed with
medfit*](https://data-wise.github.io/missingmed/articles/medfit-integration.md).

### Which medfit version do I need?

0.19.0 is the minimum. Use 0.27.0 or later with `engine = "regmedint"`,
or with a treatment-by-mediator interaction and an
[`offset()`](https://rdrr.io/r/stats/offset.html) in the mediator model:
older versions can give wrong results for some of these models, and
missingmed stops for them. Two cases need a newer version, because older
ones can give wrong standard errors: 0.29.0 for `engine = "regmedint"`
with `yreg = "loglinear"`, and 0.30.0 for `method = "ipw"` with a
covariate far from 0, such as a raw year, and its square. See [*Which
medfit version you
need*](https://data-wise.github.io/missingmed/articles/medfit-integration.html#which-medfit-version-you-need).

### Why does `run()` or `sensitivity_mnar()` warn that passing arguments is deprecated?

Fitting options now go in `fit_args` of
[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md).
See [*When something
fails*](https://data-wise.github.io/missingmed/articles/troubleshooting.html#passing-arguments-through-run-is-deprecated).

### `infer(type = "mbco")` stopped with “model did not converge”

One of the refits behind the test failed. See [*When something
fails*](https://data-wise.github.io/missingmed/articles/troubleshooting.html#the-test-stopped-with-model-did-not-converge).

### How do I cite missingmed?

``` r

citation("missingmed")
```
