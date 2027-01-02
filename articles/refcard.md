# Reference card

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

With an `X:M` term, `infer(type = "mc")` and
`sensitivity_mnar(type = "mc")` need `treatment_level`.
`infer(type = "mc", effect = "int_med")` gives the interval for the
mediated interaction and takes no `treatment_level`. For the test,
`variance = "by_treatment"` gives normal models one error variance per
treatment group (two groups; not with `lavaan`). With `engine = "glm"`,
the mediator can be numeric, logical or, with `family_m = binomial()`
and no `X:M` term, a factor with two levels.

## What works where

Each row is an engine and method. A check mark means the call runs; a
cross means it is refused with a message that [*When something
fails*](https://data-wise.github.io/missingmed/articles/troubleshooting.md)
explains.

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
- MBCO with `lavaan` is maximum likelihood only, and it refuses [some
  options](https://data-wise.github.io/missingmed/articles/lavaan-sem.html#what-it-does-not-support).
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

The common messages, their causes and the fixes are in [*When something
fails*](https://data-wise.github.io/missingmed/articles/troubleshooting.md).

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
