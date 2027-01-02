# When something fails

Search this page for a few words of your message (Ctrl-F, or Cmd-F on a
Mac). Leave out the names of your variables. Rows marked *(warning)*
still give a result; the others are errors, and stop.

If your message is not here, first check that you did not attach mice
after missingmed ([why](#pool-fails-with-argument-object-not-a-list)).
Then [open an issue](https://github.com/Data-Wise/missingmed/issues)
with the message and a small example.

## Describing the model: `set_md_mediation()`

| Message contains | Cause | Fix |
|----|----|----|
| `must be a 'mids' object` | the data are not imputed yet | impute first with [`mice::mice()`](https://amices.org/mice/reference/mice.html), or use `method = "ipw"` with a data frame; see [*Preparing the imputations*](https://data-wise.github.io/missingmed/articles/imputation.md) |
| `must be a numeric column` | the treatment is a factor, text or logical | recode it to 0 and 1 **before** you impute |
| `is not a predictor in` | the treatment is missing from a formula, or the mediator from `formula_y`; often a spelling difference | use the same names in the formulas and in `treatment` and `mediator` |
| `as a main effect` | the treatment or mediator enters only as a transform or a product, such as `log(M)` | make the transformed variable a column before you impute, or write `X * M`, which includes both main effects |
| `is a character column` | the mediator is text | make it a factor with two levels, or code it 0/1, before you impute |
| `only a factor with two levels can be a mediator` | the mediator has one level, or three or more | drop unused levels with [`droplevels()`](https://rdrr.io/r/base/droplevels.html), or combine levels, before you impute |
| `so its model must be binomial` | the mediator is a factor, and `family_m` is the default | set `family_m = binomial()` |
| `needs a numeric mediator and normal models` | a factor mediator in a model with an `X:M` term | code it 0/1 before you impute and use the default families, or drop the interaction and set `family_m = binomial()` |
| `engine = "regmedint" needs a numeric mediator` | a factor mediator with `engine = "regmedint"` | code it 0/1 before you impute, or use `engine = "glm"` with `family_m = binomial()` and no `X:M` term |
| `imputed values other than TRUE and FALSE` | a logical mediator was imputed with a method for continuous variables, such as `"norm"` | impute it with `"logreg"`, or code it 0/1 before you impute |
| `factor with NA as a level` | missing values are a level of the mediator, so they would count as observed | remove the level with `droplevels(x, exclude = NA)` before you impute |
| `cannot have an offset()` | `weight_formula` has an [`offset()`](https://rdrr.io/r/stats/offset.html) | write its variable as a predictor; its coefficient is then estimated |
| `must be a string, such as` | `se_type` (lavaan: `se`) in `fit_args` is an expression, as from [`quote()`](https://rdrr.io/r/base/substitute.html) | give the text itself, such as `"sandwich"` |
| `may enter only as main effects` | a product or transform of the treatment or mediator, other than `X:M` | see [*Supported models*](https://data-wise.github.io/missingmed/articles/supported-models.md), or use [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md) |
| `needs Gaussian models with an identity link` | an `X:M` term with a binary or count model, or another link | drop the interaction, or use the default families |

## Fitting and pooling: `run()` and `pool()`

| Message contains | Cause | Fix |
|----|----|----|
| `Argument 'object' not a list` | [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md) is the one from mice | see [below](#pool-fails-with-argument-object-not-a-list) |
| `missing values after imputation` *(warning)* | mice did not impute a variable of the model, so each fit drops rows | look at `imp$loggedEvents` and `imp$method`; impute the variable |
| `No complete cases` | with `method = "ipw"`, every row has a missing value in the model | use `method = "mi"` |
| `non-integer #successes` *(warning)* | `method = "ipw"` with a binomial model | nothing: [`glm()`](https://rdrr.io/r/stats/glm.html) expects counts, and weights are not whole numbers. The estimates and robust standard errors are not affected |
| `did not converge on imputation` | a lavaan fit did not converge | simplify the model, or `fit_args = list(control = list(iter.max = 5000))` |
| `wrong for it with medfit` | `glm` with `X:M` and an offset in the mediator model, medfit before 0.27.0 | install medfit 0.27.0 or later |
| `may have destroyed them` *(warning)* | `X:M` and a covariate far from 0 with its square, such as a raw year or day number; most often with `engine = "lavaan"`, or with `method = "ipw"` and medfit before 0.30.0 | center the covariate, or with `method = "ipw"` update medfit, and fit again |
| `was deprecated in missingmed` *(warning)* | arguments passed through `run(...)` | set them with `fit_args` in [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md); see [below](#passing-arguments-through-run-is-deprecated) |

## The interval and the test: `infer()`

| Message contains | Cause | Fix |
|----|----|----|
| `Unused argument in` | a misspelled argument, or one that [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md) does not have | use a name from the list in the message; the confidence level is `level` |
| `Ignored for type` *(warning)* | the argument belongs to the other type | see [below](#an-argument-was-ignored) |
| `depends on the treatment level x` | the outcome model has a treatment-by-mediator interaction | set `treatment_level`; see [below](#infer-asks-for-treatment_level) |
| `needs a treatment-by-mediator interaction` | `effect = "int_med"` for a model without an `X:M` term | none needed: in such a model the mediated interaction is 0. For the indirect effect, leave `effect` out |
| `does not depend on the treatment level` | `effect = "int_med"` with a `treatment_level` | drop `treatment_level` |
| `applies only to models with a treatment-by-` | `treatment_level` for a model without an `X:M` term | drop `treatment_level` |
| `With fewer than 5` *(warning)* | 2 to 4 imputations: the interval can be very wide and unstable | impute at least 20 datasets |
| `is on the link scale` *(warning)* | a binary or count model | the result is right, but it is not a difference in probabilities or counts; see [the scale of the effect](https://data-wise.github.io/missingmed/articles/reading-results.html#binary-and-count-models) |
| `has no interval. A coefficient is NA` | the treatment, the mediator or their product is an exact function of other predictors, or constant, in some imputation | remove the duplicate predictor; look at `pool(fit)@tidy_table` |

## The test only: `infer(type = "mbco")` and `mbco_d4()`

| Message contains | Cause | Fix |
|----|----|----|
| `MBCO does not commute with Rubin's rules` | the test was called on the result of [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md) | call it on the result of [`run()`](https://data-wise.github.io/missingmed/reference/run.md) |
| `` does not test `int_med` `` | `type = "mbco"` with `effect = "int_med"`; the test is about the whole indirect effect | use `type = "mc"` |
| `MBCO inference for IPW is not yet implemented` | the fit used `method = "ipw"` | use `type = "mc"` |
| `at least 2 imputations` | only one imputation | impute again with `m = 20` |
| `undefined terms of the models in different rows` | a variable still has missing values, or a term such as `log(C)` is undefined, in other rows in each imputation | impute every model variable; impute `log(C)` itself, or `C` with `method = "pmm"` |
| `has values other than 0 and 1` | a binomial model of a variable with imputed values such as 0.4 | impute it with `"logreg"` |
| `that the constrained model keeps` | [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md): a dropped term such as `log(M)` is undefined in some rows | impute on the log scale, or with `method = "pmm"` |
| `does not use the robust standard errors` *(warning)* | the fit has robust standard errors, which a likelihood-ratio test cannot use | use `infer(type = "mc")`; or, in [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md) with a normal glm model, `variance = "by_treatment"` if only the two treatment groups differ in variance; see [the vignette on the MBCO test](https://data-wise.github.io/missingmed/articles/mbco-mi.md) |
| `model did not converge` | a [`glm()`](https://rdrr.io/r/stats/glm.html) refit did not converge | see [below](#the-test-stopped-with-model-did-not-converge) |
| `non-finite log-likelihood` | a [`glm()`](https://rdrr.io/r/stats/glm.html) refit broke down | check the data for degenerate columns |
| `has a higher likelihood than the full model` | a refit is numerically unreliable | in the dataset named, check whether the mediator or outcome is an exact function of the other variables; if not, rescale the variables or merge sparse factor levels |
| `is mostly rounding error` | a power of a variable whose mean is very large for its spread, such as a year cubed | center the variable before you take the power |
| `is too close to a combination of the other terms` | the same, or the mediator almost repeats another variable | center the variable, or drop the repeated one |
| `The MBCO test leaves out` *(warning)* | the same, for a covariate term | center the variable if you want the term in the model |
| `changes when the imputations are stacked` | an [`offset()`](https://rdrr.io/r/stats/offset.html) computed from all rows, such as `offset(scale(C))` | compute it as a column before you impute |
| `depends on other rows, such as a lag` | a lag or difference inside the formula | compute it as a column before you impute |
| `is not a special case of the full model` | no intercept, and an interaction without the main effects of its factors | add the intercept or the main effects |
| `fits every row of a treatment group exactly` | `variance = "by_treatment"` with a very small group | use `variance = "equal"` |
| `Under ariv = "fixed"` | the constraint removes a different number of parameters in some imputation | drop or merge the sparse factor level |
| `must be "ML"` | a lavaan estimator other than maximum likelihood | use `type = "mc"`, or refit with ML |
| `Unsupported SEM MBCO` | a lavaan option in `fit_args` that the test cannot use | fit without it, or use `type = "mc"` |
| `used other values of the logical mediator` | a saved fit does not match its imputations as they are completed now | fit again with [`run()`](https://data-wise.github.io/missingmed/reference/run.md) |
| `The full model did not converge or is unresolved` | a structural equation refit failed | simplify or check the model; lavaan’s control settings do not apply here |
| `improper solution` *(warning)* | a negative variance or a boundary estimate in a refit | check the dataset and fit that the warning names |

## Sensitivity analysis: `sensitivity_mnar()`

| Message contains | Cause | Fix |
|----|----|----|
| `not available for method = "ipw"` | weighting has no imputed values to shift | use `method = "mi"` |
| `has no missing values, so a delta` | the target was fully observed | name a variable that had missing values in `target` |
| `is binary: its observed and imputed values are all 0/1` | a 0/1 target was not imputed with `"logreg"` | impute it with `"logreg"`; see [how](https://data-wise.github.io/missingmed/articles/imputation.html#choose-a-method-for-each-variable) |
| `was joined with mice::rbind()` | the parts were imputed separately, and imputing again cannot repeat that | see [*Preparing the imputations*](https://data-wise.github.io/missingmed/articles/imputation.html#if-the-model-has-an-interaction) |
| `was left unimputed by mice()` | `mice()` did not impute the target, so a shift would do nothing | check `method`, `visitSequence` and `where`, and impute it |
| `is computed from other variables` | the target has a passive method (`~ I(...)`), which takes no shift | shift one of the variables it is computed from |
| `is imputed by several blocks` | `mice()` imputes the target in more than one block, with different methods | impute it in one block |
| `are not in alphabetical order` | the target is an unordered factor, and `mice` may shift the wrong level | rename the levels so that the second also comes last in the alphabet, or code it 0/1, and impute again with `"logreg"` |
| `built with maxit = 0` | mice was set up but never ran | impute again without `maxit = 0` |
| `` `target` is required `` | the mediator is latent | name an observed indicator in `target` |
| `sensitivity rung` | a refit failed at one shift | use smaller shifts; the message names the rung and the shift |
| `rung(s) failed` *(warning)* | some shifts failed with `on_error = "continue"` | [`tidy()`](https://generics.r-lib.org/reference/tidy.html) has an `error` column naming each failure; fix the cause and rerun those shifts |

## Some of these in more detail

### `pool()` fails with “Argument ‘object’ not a list”

`mice` also has a function called
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md),
and R uses the one from the package you attached last. After
[`library(missingmed)`](https://github.com/Data-Wise/missingmed) and
then [`library(mice)`](https://github.com/amices/mice), `pool(fit)`
calls [`mice::pool()`](https://amices.org/mice/reference/pool.html),
which does not know a missingmed fit. Either write
[`mice::mice()`](https://amices.org/mice/reference/mice.html) and do not
attach mice, or attach mice first, or write `missingmed::pool(fit)`.
missingmed’s own
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
passes mice’s objects on to
[`mice::pool()`](https://amices.org/mice/reference/pool.html), so it is
safe to have it in front.

### `infer()` asks for `treatment_level`

With an `X:M` term the indirect effect depends on the treatment level,
so you must choose one, for example `treatment_level = 1`. [*A worked
analysis*](https://data-wise.github.io/missingmed/articles/worked-analysis.html#a-treatment-by-mediator-interaction)
explains the choice.

### An argument was ignored

`level`, `n.mc`, `treatment_level` and `draws` belong to the interval,
`type = "mc"`. `ariv` and `variance` belong to the test,
`type = "mbco"`. On a fit from
[`run()`](https://data-wise.github.io/missingmed/reference/run.md),
giving one to the other type warns, and the result is as if you had left
it out. On a result from
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md),
`ariv` and `variance` are errors.

### Passing arguments through `run()` is deprecated

Since 0.7.0, fitting options belong in
[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md),
which stores them and uses them again in every later refit, also inside
[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md):

``` r

md <- set_md_mediation(imp, Y ~ X * M + C, M ~ X + C,
  treatment = "X", mediator = "M", fit_args = list(m_star = 0)
)
fit <- run(md)
```

`run(...)` and `sensitivity_mnar(...)` still accept them, with a warning
once per session. An option given in both places is an error. The
[cookbook](https://data-wise.github.io/missingmed/articles/cookbook.html#move-fitting-options-out-of-run)
runs this example. For `engine = "lavaan"`, `fit_args` holds options for
[`lavaan::sem()`](https://rdrr.io/pkg/lavaan/man/sem.html).

### The test stopped with “model did not converge”

The test compares the likelihoods of several refits. If one did not
converge, the comparison means nothing, so the test stops instead of
returning a p-value. The message names the dataset (an imputation, or
all of them stacked), the branch (`full`, `a = 0` or `b = 0`) and the
model. A common cause is a binary outcome that a predictor separates
almost perfectly:

``` r

library(missingmed)
set.seed(2)
bad <- lapply(1:3, function(k) {
  x <- rnorm(100)
  m <- 0.5 * x + rnorm(100)
  data.frame(X = x, M = m, Y = as.integer(m > 0))   # Y is separated by M
})
mbco_d4(bad, Y ~ M + X, M ~ X,
  family_y = binomial(), treatment = "X", mediator = "M"
)
#> Warning: glm.fit: algorithm did not converge
#> Warning: glm.fit: fitted probabilities numerically 0 or 1 occurred
#> Error:
#> ! Fitting the MBCO models failed in imputation 1: the full outcome model did not converge. Rescale the variables or merge sparse factor levels; the data may be separated.
```

Sparse factor levels and variables on very different scales are the
other usual causes. Rescale the variables, merge sparse levels or
simplify the model, then rerun. If
[`glm()`](https://rdrr.io/r/stats/glm.html) only warned about “fitted
probabilities numerically 0 or 1”, the test still runs; treat its
p-value with care.

In
[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
the same failure stops the whole curve. To keep the shifts that worked,
use `on_error = "continue"`: the failed ones read as `NA`, and
[`tidy()`](https://generics.r-lib.org/reference/tidy.html) gains an
`error` column with each message.
