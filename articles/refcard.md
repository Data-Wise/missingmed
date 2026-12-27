# Reference card

The source test suite checks the support matrix against live calls and
checks the catalog messages against live conditions or their source. The
matrix test is skipped when the article is absent from the built
package.

## The pipeline

| Verb | Takes | Returns |
|----|----|----|
| [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md) | a [`mice::mids`](https://amices.org/mice/reference/mids.html) (`method = "mi"`) or a data frame (`method = "ipw"`), the model, the roles | `MDMediationData` |
| [`run()`](https://data-wise.github.io/missingmed/reference/run.md) | `MDMediationData` | `MDMediationFit` with one fit per imputation for MI or one weighted fit for IPW |
| [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md) | `MDMediationFit` | `MDMediationResult` with Rubin’s-rules estimates for MI or weighted estimates for IPW |
| [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md) | a fit (`"mc"`, `"mbco"`) or a pooled result (`"mc"`) | an interval, or an `MbcoMIResult` test |

[`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
runs the MBCO test on a plain list of completed data frames, and
[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
repeats the analysis with shifted imputed values.

## What works where

Each row is an engine and method. A check mark means the call runs; a
cross means it is refused with a message from the catalog below.

| Engine, method | `infer(type = "mc")` | `infer(type = "mbco")` | [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md) (mc) | `sensitivity_mnar(type = "mbco")` |
|----|----|----|----|----|
| `glm`, MI | ✔ | ✔ | ✔ | ✔ |
| `regmedint`, MI | ✔ | ✔ | ✔ | ✔ |
| `lavaan`, MI | ✔ | ✔ | ✔ | ✔ |
| `glm`, IPW | ✔ | ✘ | ✘ | ✘ |
| `lavaan`, IPW | ✔ | ✘ | ✘ | ✘ |

Notes:

- `glm` with an `X:M` term and an offset in the mediator model needs
  medfit 0.27.0 or later; missingmed stops on older versions.
- `regmedint` cannot fit an
  [`offset()`](https://rdrr.io/r/stats/offset.html), a model without an
  intercept, a transformed outcome or a noncanonical link; missingmed or
  medfit stops. It needs the regmedint package and `method = "mi"`. Its
  MBCO test refits with [`glm()`](https://rdrr.io/r/stats/glm.html),
  which matches it for the Gaussian and binomial models it accepts. MBCO
  stops if `yreg`, `mreg`, `interaction` or `cvar` in `engine_args`
  disagrees with the families and formulas.
- MBCO with `lavaan` is maximum likelihood only: `estimator = "MLR"`,
  `"MLM"`, `"WLSMV"`, and `group`, `ordered` and `sampling.weights` in
  `fit_args` are refused, naming the option. SEM MBCO refits use medfit,
  while
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  uses lavaan; unlisted options (including `control`, `auto.*` and
  `likelihood`) are also refused.
- IPW has no imputations, so it has no MBCO test and no delta
  sensitivity analysis.

## Setting up a model

|  | formula path (`glm`, `regmedint`) | lavaan path |
|----|----|----|
| model | `formula_y`, `formula_m` | `model` (lavaan syntax) and `outcome` |
| roles | `treatment`, `mediator` | `treatment`, `mediator` (may be latent) |
| families | `family_y`, `family_m` | none: set options in `fit_args` |
| extra fitting options | `fit_args = list(...)` | `fit_args = list(...)` (for [`lavaan::sem()`](https://rdrr.io/pkg/lavaan/man/sem.html)) |

Pass fitting options with `fit_args` in
[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md).
Passing them through `run(...)` or `sensitivity_mnar(...)` still works
but warns (a lifecycle deprecation warning, class
`lifecycle_warning_deprecated`, shown once per session; set
`options(lifecycle_verbosity = "warning")` to see every one).

## Errors and warnings

| Condition | Message contains | Fix |
|----|----|----|
| `glm` with `X:M` and an offset in the mediator model, medfit before 0.27.0 | `wrong for it with medfit` | install medfit 0.27.0 or later |
| arguments passed through `run(...)` | `was deprecated in missingmed` | set them with `fit_args` in [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md) |
| a lavaan fit did not converge in [`run()`](https://data-wise.github.io/missingmed/reference/run.md) | `did not converge on imputation` | simplify the model, or `fit_args = list(control = list(iter.max = 5000))` |
| MBCO: a glm refit did not converge | `model did not converge` | rescale variables, merge sparse factor levels; the data may be separated |
| MBCO: a glm refit has a non-finite log-likelihood | `non-finite log-likelihood` | check the data for degenerate columns |
| MBCO: a SEM full refit failed | `The full model did not converge or is unresolved` | simplify/check the model; lavaan controls are not medfit controls |
| `sensitivity_mnar(on_error = "continue")`: a rung failed (warning) | `rung(s) failed` | [`tidy()`](https://generics.r-lib.org/reference/tidy.html) has an `error` column naming each failure; fix the cause and rerun the failed deltas |
| MBCO: improper solution in a refit (warning) | `improper solution` | check the dataset and fit named in the warning for a negative variance or boundary estimate |
| MBCO: a null model fits better than the full one | `has a higher likelihood than the full model` | in the dataset named, check whether the mediator or outcome is an exact function of the other variables; if not, rescale the variables or merge sparse factor levels |
| MBCO with IPW | `MBCO inference for IPW is not yet implemented` | use `type = "mc"` |
| MBCO with a lavaan estimator other than ML | `must be "ML"` | use `type = "mc"`, or refit with ML |
| MBCO with fewer than two imputations | `at least 2 imputations` | re-impute with `m >= 2` |
| MBCO: missing values in a variable the constraint drops | `which the MBCO constraint drops` | impute every model variable |
| [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md): a dropped term such as `log(M)` is undefined in some rows | `that the constrained model keeps` | impute on the log scale, or with `method = "pmm"` |
| MBCO: the constraint removes a different number of parameters across imputations | `Under ariv = "fixed"` | drop or merge the sparse factor level |
| [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md) with IPW | `not available for method = "ipw"` | use `method = "mi"` |
| a failing MBCO refit inside a sensitivity sweep | `sensitivity rung` | narrow the `delta` grid; the message names the rung and delta |
| latent mediator and no `target` in [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md) | `` `target` is required `` | name an observed indicator in `target` |

## Where to read more

- the test:
  [`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md);
  the options:
  [`?mbco_d4`](https://data-wise.github.io/missingmed/reference/mbco_d4.md);
  the result:
  [`?MbcoMIResult`](https://data-wise.github.io/missingmed/reference/MbcoMIResult.md)
- structural equation models: the [*Structural equation models*
  article](https://data-wise.github.io/missingmed/articles/lavaan-sem.md)
- choosing between engines and methods: [*Choosing an
  analysis*](https://data-wise.github.io/missingmed/articles/choosing-an-analysis.md)
