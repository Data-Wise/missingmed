# Set up a mediation analysis with missing data (MI or IPW)

Constructs an
[MDMediationData](https://data-wise.github.io/missingmed/reference/MDMediationData.md)
object: the entry point of the missingmed S7 pipeline. It records a
**medfit-style mediation specification** (outcome and mediator formulas
plus the treatment/mediator roles) together with the data. Fitting is
delegated to
[`medfit::fit_mediation()`](https://data-wise.github.io/medfit/reference/fit_mediation.html)
downstream by
[`run()`](https://data-wise.github.io/missingmed/reference/run.md). It
is the S7 successor of the S4 `set_sem()` constructor (removed in
0.7.0).

## Usage

``` r
set_md_mediation(
  data,
  formula_y,
  formula_m,
  treatment,
  mediator,
  engine = "glm",
  family_y = stats::gaussian(),
  family_m = stats::gaussian(),
  method = c("mi", "ipw"),
  mechanism = c("mar", "mnar"),
  weight_formula = NULL,
  weight_stabilize = TRUE,
  weight_trim = 1,
  se_type = c("sandwich", "model"),
  conf_int = FALSE,
  conf_level = 0.95,
  model = NULL,
  outcome = NULL,
  fit_args = list()
)
```

## Arguments

- data:

  For `method = "mi"`, a
  [mice::mids](https://amices.org/mice/reference/mids.html) object; for
  `method = "ipw"`, a `data.frame` (may contain `NA`s; complete cases
  are reweighted).

- formula_y:

  Outcome model formula (e.g. `Y ~ X + M + C`). Not used with
  `engine = "lavaan"`.

- formula_m:

  Mediator model formula (e.g. `M ~ X + C`). Not used with
  `engine = "lavaan"`.

- treatment:

  Name of the treatment/exposure variable.

- mediator:

  Name of the mediator variable: numeric, logical, or (for
  `engine = "glm"`) a factor with two levels. A logical mediator is
  fitted as 0/1 (its imputed values must be binary, as from the mice
  method `"logreg"`). So is a factor, with 1 for the second level, as
  [`stats::glm()`](https://rdrr.io/r/stats/glm.html) reads a binary
  response; the two models do not use its contrasts. The results are
  those of the same completed data coded 0/1, and with `method = "ipw"`
  of the same weights: the weight models use the variable as it is. A
  factor needs a binomial or quasibinomial `family_m`, and cannot be
  used with an `X:M` term: code it 0/1 for that. `engine = "lavaan"` has
  its own rules for factors and logical variables.

- engine:

  Fitting engine: `"glm"` (default), `"regmedint"` (needs medfit 0.4.0
  or later and the regmedint package; `method = "mi"` only), or
  `"lavaan"` (a structural equation model given as `model` syntax
  instead of formulas; with `method = "ipw"` too: complete cases are
  weighted and the SEs are robust).

- family_y, family_m:

  [`stats::family`](https://rdrr.io/r/stats/family.html) objects for the
  outcome and mediator models. Default
  [`stats::gaussian()`](https://rdrr.io/r/stats/family.html). Each path
  is on the link scale of its own model: with `family_m = binomial()`,
  `a` is a difference in log odds.

- method:

  Estimator axis: `"mi"` (default) or `"ipw"`.

- mechanism:

  **\[deprecated\]** The pipeline estimates under MAR regardless, so
  this argument never changed behavior. Passing `"mnar"` warns and is
  ignored. Use
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  to assess departures from MAR; it sets `mechanism = "mnar"` on the
  objects it creates.

- weight_formula:

  (IPW) Missingness model: `NULL` (default), a single `formula`, or a
  named `list` of per-variable formulas. `NULL` and a list fit a
  sequential (chain-rule) model, P(V1 observed) x P(V2 observed \| V1
  observed) x ..., each factor on the rows where the earlier variables
  are observed. `NULL` orders the incomplete model variables by
  ascending share of missing values and predicts with the fully observed
  model variables; a list gives the order (its names) and the predictors
  (its formulas). A single formula fits **one** model for "every model
  variable is observed", which is right when the variables go missing
  together and in general biased when they go missing separately. With
  one incomplete variable the three agree if they have the same
  predictors and intercept setting. A formula can remove the intercept
  (`~ 0 + X`), but cannot have an
  [`offset()`](https://rdrr.io/r/stats/offset.html).

- weight_stabilize:

  (IPW) Use stabilized weights? Default `TRUE`.

- weight_trim:

  (IPW) Upper quantile to cap weights; `1` (default) = none.

- se_type:

  (IPW) `"sandwich"` (default, HC robust) or `"model"`. Ignored for
  `method = "mi"`. For robust standard errors there, use
  `fit_args = list(se_type = "sandwich")` with `engine = "glm"`, or
  `fit_args = list(se = "robust")` with `engine = "lavaan"`.

- conf_int:

  Logical; if `TRUE`,
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  adds per-coefficient `conf_low` and `conf_high` columns to the pooled
  tidy table, at `conf_level` on Rubin's t reference. Defaults to
  `FALSE`. These bound single coefficients; for the indirect effect use
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md).

- conf_level:

  Numeric in (0, 1); confidence level for `conf_int` and the default
  `level` of
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md).
  Defaults to `0.95`.

- model:

  (`engine = "lavaan"`) lavaan model syntax, a single string, for
  example `"M ~ a*X + C\nY ~ b*M + cp*X + C"`. A latent mediator
  (`"Mlat =~ m1 + m2 + m3"`) is allowed. Must be `NULL` for other
  engines. The paths are found by role (`treatment`, `mediator`,
  `outcome`), not by label. The labels `a`, `b` and `c_prime` are the
  names the pooled estimates use for the three structural paths, so each
  may only label its own path (`mediator ~ treatment`,
  `outcome ~ mediator`, `outcome ~ treatment`); on any other path it is
  an error.

- outcome:

  Name of the outcome variable. Required for `engine = "lavaan"`, where
  it must be regressed on the mediator in `model`. For the other engines
  it is optional: it defaults to the response of `formula_y` and, when
  given, must match it.

- fit_args:

  Named list of extra arguments for the engine, stored on the object and
  used by
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md) and
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md).
  For `engine = "lavaan"` they go to
  [`lavaan::sem()`](https://rdrr.io/pkg/lavaan/man/sem.html), for
  example `list(estimator = "MLR")`, and cannot set `model` or `data`.
  SEM MBCO uses medfit instead, with the strict allow-list in
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md);
  options accepted by
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md) may
  be refused there. For the other engines they go to
  [`medfit::fit_mediation()`](https://data-wise.github.io/medfit/reference/fit_mediation.html)
  (for example `list(engine_args = list(...))` with a medfit that has
  it) and cannot restate what this function sets (`formula_y`,
  `formula_m`, `data`, `treatment`, `mediator`, `engine`, `family_y`,
  `family_m`).

## Value

An
[MDMediationData](https://data-wise.github.io/missingmed/reference/MDMediationData.md)
object.

## Details

Two estimators share the interface (`method`):

- `"mi"` — `data` is a
  [mice::mids](https://amices.org/mice/reference/mids.html) object;
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  fits every imputation.

- `"ipw"` — `data` is a raw `data.frame`;
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  reweights the complete cases by inverse missingness probability and
  fits once.

The model is validated before anything is fit. Formulas are first
expanded against the data, so `Y ~ .` is checked as the model that
[`run()`](https://data-wise.github.io/missingmed/reference/run.md) fits.
`set_md_mediation()` refuses:

- a one-sided formula, or a `treatment`/`mediator` that is not a single
  variable name;

- a variable in either formula that is neither a column of the data nor
  defined in the formula's environment (the treatment and mediator must
  be columns);

- a `formula_m` whose response is not the bare `mediator` column (a
  transform such as `log(M)` needs its own column), or a `formula_y`
  whose response involves the mediator;

- a `treatment` that is not a main effect of `formula_m` and of
  `formula_y`, or a `mediator` that is not a main effect of `formula_y`;

- any other term involving the treatment or mediator. Both enter only as
  main effects, plus, in `formula_y` only, one treatment-by-mediator
  interaction (`X:M`, `M:X` or from `X * M`). Products such as `X:C`,
  `M:W` or `X:M:W`, transforms such as `I(X^2)`, `poly(X, 2)` or
  `log(M)`, and offsets involving either variable are refused. For
  moderated models,
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  tests the indirect effect on the completed datasets;

- a character mediator, or a factor mediator that the model cannot use,
  such as one with three levels; see the `mediator` argument;

- an `X:M` term when `family_y` or `family_m` is not Gaussian with an
  identity link;

- a treatment column that is not numeric. Factor, character and logical
  treatments must be recoded to numeric (0/1 for a binary treatment);

- a `treatment` or `mediator` that is not a syntactic R name (such as
  `"my M"`), which medfit cannot fit. Covariates may have any name;

- an `engine` other than `"glm"`, or `"regmedint"` with medfit \>= 0.4.0
  and `method = "mi"` (regmedint takes no case weights);

- with `engine = "regmedint"`: an
  [`offset()`](https://rdrr.io/r/stats/offset.html), a removed
  intercept, a transformed outcome such as `log(Y)`, or a link other
  than the default. medfit older than 0.27.0 silently fitted another
  model for these, so missingmed stops (for the link, in
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md));
  newer versions stop on their own;

- with `engine = "glm"` and medfit older than 0.27.0: an
  [`offset()`](https://rdrr.io/r/stats/offset.html) in `formula_m`
  together with an `X:M` term, because those versions return a wrong
  direct effect. An `offset` in `fit_args` is refused by
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md);

- a `weight_formula` that is not `NULL`, a formula or a named list of
  formulas, that has a `.` or an
  [`offset()`](https://rdrr.io/r/stats/offset.html), or that uses a
  variable found neither in the data nor in its environment.

## See also

[MDMediationData](https://data-wise.github.io/missingmed/reference/MDMediationData.md),
[`run()`](https://data-wise.github.io/missingmed/reference/run.md),
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md),
[`infer()`](https://data-wise.github.io/missingmed/reference/infer.md),
[`medfit::fit_mediation()`](https://data-wise.github.io/medfit/reference/fit_mediation.html)

## Examples

``` r
set.seed(1)
d <- data.frame(X = rbinom(200, 1, .5), C = rnorm(200))
d$M <- .5 * d$X + .3 * d$C + rnorm(200)
d$Y <- .2 * d$X + .4 * d$M + .3 * d$C + rnorm(200)
d$M[sample(200, 30)] <- NA
# MI
imp <- mice::mice(d, m = 5, printFlag = FALSE, seed = 1)
md_mi <- set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M")
# IPW (raw data.frame)
md_ipw <- set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M", method = "ipw")
# A structural equation model: lavaan syntax in `model`, and the `outcome`
md_sem <- set_md_mediation(imp,
  model = "M ~ a * X + C\nY ~ b * M + cp * X + C",
  treatment = "X", mediator = "M", outcome = "Y", engine = "lavaan")
```
