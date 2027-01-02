# Changelog

## missingmed 0.15.2

- **Check your results** if you used `method = "ipw"` with one of these
  in `weight_formula`. The missingness model could be another one than
  you wrote, without a warning. Run
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  again.

  - A formula that removes the intercept, such as `~ 0 + X + C`, was
    fitted with one.
  - An expression in parentheses with `>`, `==`, `&`, `|`, `!` or a
    similar operator, next to another term, lost its parentheses:
    `~ X + (C > 0)` was read as `(X + C) > 0`, and `~ X + (A & B)` as
    `(X + A) & B`. The same expression inside
    [`I()`](https://rdrr.io/r/base/AsIs.html) was right.
  - An [`offset()`](https://rdrr.io/r/stats/offset.html) was left out,
    and [`stats::offset()`](https://rdrr.io/r/stats/offset.html) was a
    predictor like any other. Both now stop.

  Other formulas give the same weights as before, except that a number
  with more than 15 digits in a formula, such as a cut point of 1/3
  written out, is no longer rounded.

- **Check your results** in these cases, which gave a wrong answer
  without an error:

  - [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
    with a target that `mice()` imputes in two blocks, if it is a binary
    target imputed with `"logreg"`, or with `ums`: the later block
    replaced the shifted values.
  - `infer(type = "mbco")` if `mice()` left a variable of only one of
    the two models unimputed: the test now uses the rows that
    [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
    used.
  - The degrees of freedom in the
    [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
    table, and the intervals that use them, with prior weights of zero,
    a coefficient that cannot be estimated (`NA`), or a term such as
    `log(C)` that is undefined in some rows and is in one of the two
    models only. Run
    [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
    again, not only
    [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md).
  - `infer(type = "mbco")` if such a term is undefined in other rows in
    each imputation: the test pooled fits of different rows. It now
    stops and says how to impute the variable.
  - The p-value of a variance with a label of its own in a lavaan model,
    such as `M ~~ v*M`. It is now `NA`, as for a variance without a
    label.

- Some calls that could mislead now stop, with a message that says what
  to do:
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  of any target that `mice()` left unimputed or computes from other
  variables, of any unordered factor target whose levels are not in
  alphabetical order (before, only the mediator, and not with
  `engine = "lavaan"`), or of a target in blocks with different methods;
  the MBCO test of a binomial model of a variable with values between 0
  and 1, such as 0.4; that test, for `engine = "glm"` and `"regmedint"`,
  if the imputations have missing values or undefined terms in different
  rows; and a `se_type` (lavaan: `se`) in `fit_args` that is an
  expression. Some of these calls gave a wrong result before. If one
  that ran for you now stops, do not use its earlier result.

- For `engine = "glm"` and `"regmedint"`, `infer(type = "mbco")` now
  works if `mice()` left the treatment or the mediator unimputed. It
  uses the rows that are complete in the model variables, as
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  does.

- The warning about the link scale comes only from a call that gives an
  interval, and it names the right product for a model with a
  treatment-by-mediator interaction. The printed MBCO result no longer
  says `H0: a*b = 0`, which is not the null of such a model.
  [`summary()`](https://rdrr.io/r/base/summary.html) of a sensitivity
  analysis of several targets prints the shift of each of them.

- With medfit 0.32.0 or later and `engine = "lavaan"`,
  `pool(fit)@pooled@residual_params` held the residual variances of the
  first imputation. It is now `NULL`. For a negative binomial outcome of
  `engine = "regmedint"`, `family_y` held the dispersion of the first
  imputation; it is now `NULL` if the dispersions differ. No estimate,
  test or interval of missingmed used either of them.

## missingmed 0.15.1

- **Check your results** if you gave `engine`, or a value in
  `engine_args`, with a name, a class or another attribute. Examples are
  `engine = c(x = "regmedint")`, an element of a named vector taken with
  `[`, and text made with
  [`glue::glue()`](https://glue.tidyverse.org/reference/glue.html). Some
  checks then did not see the value. What is attached to these values is
  now ignored. Below, a “named” value stands for all of these. With
  `engine = "regmedint"`:

  - with a `yreg` such as `"logistic"`, or `family_y = binomial()` and
    `interaction = TRUE` in `engine_args`, a named `engine` could give
    wrong degrees of freedom in the
    [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
    table and a wrong interval of `infer(type = "mc")`, without the
    warning about the scale;
  - with `yreg`, `mreg`, `interaction` or `cvar` in `engine_args`, a
    named `engine` could make the MBCO test use another model than the
    one fitted;
  - a named `yreg`, such as `yreg = c(x = "linear")`, gave wrong
    standard errors for `int_ref`, `nde` and `total_effect` in a linear
    model with a treatment-by-mediator interaction;
  - with medfit before 0.27.0, a named `engine` could fit models that
    missingmed refuses, also with `engine = "glm"`, a
    treatment-by-mediator interaction and an offset in the mediator
    model.

  With `engine = "lavaan"`, an object whose `method` was set by hand to
  a named `"ipw"` was fitted without the weights.
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  was affected in the same ways. Start again with
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md);
  a saved object can keep the old value or the wrong numbers.

- With `engine = "regmedint"`, the MBCO test accepts a family given as
  text, such as `family_y = "binomial"`, or as a function if
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  could fit it, and
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md) and
  the test accept names on the values in `engine_args`. Before, they
  could stop.

- Documentation fixes after an audit of the help pages, the articles and
  the website.
  [`?set_md_mediation`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  says that `se_type` is ignored with `method = "mi"` and how to get
  robust standard errors there.
  [`?infer`](https://data-wise.github.io/missingmed/reference/infer.md)
  has examples of the intervals. The example on the home page shows the
  interval that its code gives, and the troubleshooting page has more of
  the messages.
  [`?pool`](https://data-wise.github.io/missingmed/reference/pool.md) no
  longer sends the pooled object to
  [`RMediation::medci()`](https://data-wise.github.io/rmediation/reference/medci.html),
  which does not take it. The web addresses (`.html`) of the help pages
  of functions removed in 0.7.0 now lead to the article on moving from
  the S4 API.

## missingmed 0.15.0

- `infer(type = "mbco")` now warns if the fit asked for robust standard
  errors, with `fit_args = list(se_type = "sandwich")` or a robust `se`
  for `engine = "lavaan"`. The test is a likelihood-ratio test and never
  used them, but earlier versions did not warn. The result is the same
  as before. For a robust analysis use `type = "mc"`. If only the two
  treatment groups of a glm model differ in error variance,
  `variance = "by_treatment"` can help (then there is no warning if both
  models are normal).
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  with `model` and `sensitivity_mnar(type = "mbco")` warn too. The
  warning has the class `missingmed_mbco_robust_se_warning`.

- `infer(type = "mc")` has a new argument `effect`. In a model with a
  treatment-by-mediator interaction, `effect = "int_med"` gives an
  interval for the mediated interaction, `a * theta3`, which had none.
  It needs no `treatment_level`. The default, `effect = "indirect"`,
  gives the same results as before.

- With `engine = "glm"`, the mediator can now be a factor with two
  levels. Its second level counts as 1, and it needs a binomial or
  quasibinomial `family_m`. A logical mediator can be used with
  `engine = "glm"` or `"regmedint"`, and is the same as 0/1. Before,
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  usually stopped with an error from medfit about the coefficient names.
  The results are those of the same completed data coded 0/1 (with
  `method = "ipw"`, for the same weights), also in
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  and for the MBCO test where it is defined, which it is not for
  quasibinomial models. The two models do not use the contrasts of the
  factor. A mediator that cannot be fitted stops in
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  with a message that says what to do: a character column; a factor with
  another number of levels, with `NA` as a level, or with another
  `family_m`, an `X:M` term or `engine = "regmedint"`; and a logical
  mediator with imputed values other than `TRUE` and `FALSE`. Numeric
  mediators give the same results as before.

- [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  has no argument `effect` and now says so, instead of passing it on to
  the fits. It repeats the analysis of the indirect effect.

- [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  refuses to shift a mediator that is an unordered factor if its levels
  are not in alphabetical order, because `mice` may then apply `delta`
  to the first level instead of the second. Ordered factors and
  `engine = "lavaan"` are not affected.

## missingmed 0.14.1

- The install instructions and CI use medfit 0.31.0 and RMediation
  1.13.0. The minimum versions stay 0.19.0 and 1.12.0.
- **Check your results** if a model has a covariate that is far from 0
  for its spread, such as a raw calendar year or day number, together
  with its square. Rounding can make standard errors wrong, often
  without a warning, or `NaN`. The estimates are right, except that
  lavaan can also get them wrong when it warns that a covariance matrix
  is not positive definite: center the covariate for
  `engine = "lavaan"`. For the other engines there are two cases:
  - **`method = "ipw"` with `se_type = "sandwich"`** (the default) and
    medfit before 0.30.0. With a treatment-by-mediator interaction, the
    standard errors of the direct effect (`nde`), the total effect and
    `int_ref` could be wrong. With a raw day number, so could those of
    `a`, `b` and `c_prime` and the intervals of `infer(type = "mc")`,
    also without an interaction. Update medfit and fit again.
  - **A treatment-by-mediator interaction and a raw day number**, with
    `method = "mi"` or `"ipw"`, any medfit version, and missingmed
    0.14.0 or earlier. The standard errors of `int_ref`, `nde` and the
    total effect from
    [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
    can be wrong, those of `int_ref` many times too large. With a raw
    year, those of `int_ref` were up to about 4% off in our examples
    with medfit 0.31.0. This is fixed: see below.

### Bug fixes

- [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  gives the right standard errors of `int_ref`, `nde` and the total
  effect for a model with a covariate far from 0 and its square, without
  centering. Where they cannot be computed, they are `NA`, with a
  warning of class `missingmed_lost_variance_warning` that says what to
  do. This is common in two cases. With `method = "ipw"`,
  `se_type = "sandwich"` and medfit before 0.30.0, update medfit and fit
  again, also without a warning: the check does not find every wrong
  standard error of those versions. With `engine = "lavaan"` and a raw
  year or day number with its square, center the covariate and fit
  again. A saved result keeps its old table: run
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  on the fit again to update it.

## missingmed 0.14.0

### New features

- `infer(type = "mbco")` and
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  have a new argument `variance`. With `variance = "by_treatment"`, the
  normal models have one error variance per treatment group instead of
  one for all rows. Use it when two groups are expected to differ in
  spread. The default, `"equal"`, assumes one variance for all rows, as
  before. See
  [`?mbco_d4`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  for its limits: it needs a treatment with two values, warns below 20
  complete rows in a group, and can reject too often if the variance
  also changes within a group or the errors are skewed.
  [`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)
  has an example and simulation results.
- An `MbcoMIResult` has a new property `variance`, and
  [`print()`](https://rdrr.io/r/base/print.html) shows it when it is
  `"by_treatment"`.

### Bug fixes

- `infer(type = "mbco")` and
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  handle variables with a large mean for their spread, such as a
  calendar year with its square and cube, or a time stamp. Before, the
  degrees of freedom could be too few, or one of the compared models
  could lose a term that the other kept. The p-value was then wrong
  without a warning, or the test stopped with “`@k` must be a single
  positive number”. Uncentered powers were affected first: about 3,500
  standard deviations from 0 with `M + I(M^2)` and about 250 with
  `I(M^3)` too, but several million with `M` or `X * M`. The models are
  now centered before they are fitted, and their degrees of freedom come
  from the fits. If you tested such a model with missingmed 0.13.0 or
  earlier, run the test again. For the same reason, rows of a binomial
  model without any trials no longer count for the degrees of freedom.
- If a term of such a variable is mostly rounding error, or a term to be
  tested is too close to a combination of the others, the test stops and
  asks you to center the variable. If a covariate term is left out for
  that reason, there is a warning. The test also stops if the two models
  that it compares are not nested or do not keep the same terms.
- The same test stops if an
  [`offset()`](https://rdrr.io/r/stats/offset.html) depends on all rows,
  such as `offset(scale(C))`. Such an offset changed when the
  imputations were stacked, and so did the test, even with identical
  imputations. A term that loses rows, such as a lag, is refused for the
  same reason: it took values from another imputation. Compute both as
  columns before you impute.

## missingmed 0.13.0

### Bug fixes

- `tidy(res@pooled)`, for a pooled model with a treatment-by-mediator
  interaction *and* covariates or an
  [`offset()`](https://rdrr.io/r/stats/offset.html) in the mediator
  model, gives the right standard errors for the direct effect (`nde`),
  the total effect (`te`) and `int_ref`. Before, they could be wrong
  without a warning; medfit 0.29.0 gives `NA` with a warning for models
  with covariates. If you used one of these standard errors from
  missingmed 0.12.3 or earlier, run
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  again. `engine = "regmedint"` was not affected. The estimates, the
  paths and
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
  do not change.
- [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  works when the interaction estimate of one imputation is exactly 0 and
  the mediator model has no intercept, and no longer loses the model’s
  offset there.
- [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  matches a named covariance matrix of an imputation to the estimates by
  name, and stops if the names do not match.

### Changes

- The table from
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  has seven more rows for a model with an interaction, as it already had
  with `engine = "regmedint"`: the effects `cde`, `int_ref`, `int_med`,
  `pie`, `nde`, `nie` and `total_effect`. The direct and the total
  effect now have a standard error, a p-value and, with
  `conf_int = TRUE`, an interval. `@estimates` and `@vcov` of the pooled
  object and the three covariance matrices have the same rows. Select
  rows by name, not by position.
- `int_med`, `pie` and `nie` have `NA` for the statistic, the p-value
  and the interval, also with `engine = "regmedint"`, which showed them
  before. These effects are products of coefficients, for which that
  test is not valid. For `nie` and `pie` use
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
  with `treatment_level = 1` and `0`. Their estimates and standard
  errors stay. **Do not use** the p-values and intervals of these three
  rows from missingmed 0.12.3 or earlier.
- A result saved with an earlier version keeps its old table. Run
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  on the fit again to update it.
- The install instructions and CI use medfit 0.29.0. The minimum stays
  0.19.0.

## missingmed 0.12.3

### Bug fixes

- [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  stops on imputations joined with
  [`mice::rbind()`](https://amices.org/mice/reference/cbind.html), such
  as one imputation per treatment arm. It imputes again, and a joined
  object stores the settings of its first part only, so the results
  could be wrong without an error, also at `delta = 0`. **Discard**
  curves made from joined imputations with 0.12.2 or earlier. An object
  made with `mice::mice.mids(newdata = , maxit = 0)` is refused too,
  because `mice` joins it in the same way. Results for other imputations
  do not change.

### Documentation

- [`vignette("imputation")`](https://data-wise.github.io/missingmed/articles/imputation.md)
  says which sensitivity analysis is possible for a model with an
  interaction, and warns that
  [`mice::mice.mids()`](https://amices.org/mice/reference/mice.mids.html)
  damages joined imputations.

## missingmed 0.12.2

### Changes

- The install instructions and CI use medfit 0.28.0 and RMediation
  1.12.2. The minimum versions and all results stay the same.
- The next RMediation release will warn, on every call, about the scale
  of the indirect effect in a binary or count model.
  `infer(type = "mc")` hides that warning, because missingmed already
  gives its own once per session.

### Documentation

- **Corrected advice for models with `X:M`.**
  [`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)
  said that passive imputation of the product carries the interaction.
  It does not when the mediator has missing values, and the estimated
  interaction is pulled toward zero (0.38 instead of 0.50 in a
  simulation). For a 0/1 treatment, impute each arm separately and join
  the results with
  [`mice::rbind()`](https://amices.org/mice/reference/cbind.html).
  **Impute again** if you followed the old example. Do not use
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  on imputations joined this way: it imputes again without the
  treatment, and gives wrong results without an error.
- New vignette,
  [`vignette("imputation")`](https://data-wise.github.io/missingmed/articles/imputation.md):
  from a data frame with missing values to imputations you can defend,
  with checks that catch a bad one.
- New article, *Writing up the results*: example paragraphs, a table, a
  checklist and short answers to reviewers’ questions.
- New article, *When something fails*: errors and warnings with their
  causes and fixes, in one place. The messages in the FAQ, the cookbook
  and the reference card moved there.
- [`vignette("technical")`](https://data-wise.github.io/missingmed/articles/technical.md)
  is a third of its former length and holds only the formulas. Each
  topic is now explained on one page; the vignette lists where its other
  sections went.
- The once-per-session warning about the scale of the indirect effect in
  binary and count models now gives the address of the page that
  explains it.
- Corrected and simplified the website articles. The technical reference
  was wrong about weight stabilization and about the model-based
  variance under `method = "ipw"`, and *Sensitivity analysis* now says
  that the shift for a binary target is on the log-odds scale. The home
  page example runs as printed.
- *Using missingmed with medfit* warns about two problems in medfit
  0.28.0 and earlier: wrong standard errors for the direct and total
  effects from
  [`tidy()`](https://generics.r-lib.org/reference/tidy.html) on a pooled
  result with `X:M` and covariates, and standard errors that are too
  large for `yreg = "loglinear"`. The estimates are right in both.
- The website’s Articles menu lists the articles by task, and the home
  page starts with an example and its result.

## missingmed 0.12.1

### Bug fixes

- With `engine = "regmedint"` and a treatment-by-mediator interaction, a
  nonlinear `yreg` in `engine_args` (`"logistic"`, `"loglinear"`,
  `"poisson"`, `"negbin"`) was treated as a linear outcome model
  ([\#143](https://github.com/Data-Wise/missingmed/issues/143)). So was
  `family_y = binomial()` with `interaction = TRUE` in `engine_args`:
  - `infer(type = "mc")` and
    [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
    gave an interval on the log-odds or log scale without the usual
    warning. They now warn.
  - [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
    used finite complete-data degrees of freedom for the outcome model.
    It now uses the infinite value, as for other models of these types,
    so its `df` can be much larger, and its `p_value` and intervals
    change slightly. So do the default intervals of `infer(type = "mc")`
    and
    [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md).
    The estimates and standard errors do not change. The same correction
    applies to `yreg = "negbin"` without an interaction.

  For a pooled result saved by 0.12.0 or earlier, run
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  on its fit again. If the fit was saved by 0.11.2 or earlier and `yreg`
  was given to
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md),
  run [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  again: those versions did not record it.
- The MBCO test
  ([`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  and `infer(type = "mbco")`) stops when a null model has a higher
  likelihood than the full model
  ([\#101](https://github.com/Data-Wise/missingmed/issues/101)). That
  happens when a refit goes wrong, or when the mediator or outcome is
  almost an exact function of the other variables. The test returned a
  meaningless p-value for such data.

### Changes

- medfit 0.19.0 or later is now required (CRAN has 0.21.3). The MBCO
  test for structural equation models relied on workarounds with older
  versions; they are gone
  ([\#103](https://github.com/Data-Wise/missingmed/issues/103),
  [\#105](https://github.com/Data-Wise/missingmed/issues/105),
  [\#106](https://github.com/Data-Wise/missingmed/issues/106)). Results
  do not change.

## missingmed 0.12.0

### Changed results

- `infer(type = "mc")` and
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  now draw each path from a t distribution with its own Rubin degrees of
  freedom, the ones
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  reports. Earlier versions used normal draws, whose intervals can be
  too narrow with few imputations and many missing values. **Intervals
  get wider, most of all with few imputations: rerun
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
  for results from fewer than 20 imputations or from small samples.**
  Wider intervals also find real effects less often in small samples.
  `draws = "normal"` returns the earlier interval. The evidence and the
  limits are in
  [`?infer`](https://data-wise.github.io/missingmed/reference/infer.md)
  ([\#160](https://github.com/Data-Wise/missingmed/issues/160)).
- RMediation 1.12.0 or later is now required, because the t draws need
  its `df` argument. Install it from GitHub; it is not on CRAN yet.
- `infer(type = "mc")` and
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  warn when t draws come from 2 to 4 imputations, where the interval can
  be very wide.

### Documentation

- The website renders the formulas in the articles, and the main
  examples use 20 imputations.

## missingmed 0.11.5

### Bug fixes

- [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  and [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  stop for `engine = "glm"` with a treatment-by-mediator interaction and
  an offset in the mediator model when medfit is older than 0.27.0, for
  both `method = "mi"` and `method = "ipw"`. An `offset` in `fit_args`
  counts too. Those versions can return a wrong direct effect, total
  effect and proportion mediated, with no warning, so **earlier results
  from such models can be wrong: refit them with medfit 0.27.0**
  (Data-Wise/medfit#794). medfit 0.27.0 is on the [Data-Wise
  R-universe](https://data-wise.r-universe.dev/medfit), not yet on CRAN.
  The indirect effect was not affected, but the whole fit is refused,
  also in
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md).
  A fit saved by missingmed 0.11.4 or earlier is not checked again by
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  or
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md).

### Documentation

- [`?infer`](https://data-wise.github.io/missingmed/reference/infer.md)
  and *Using missingmed with medfit* say that the Monte Carlo interval
  uses normal draws, not Rubin’s degrees of freedom, and can be too
  narrow with few imputations.

## missingmed 0.11.4

### Bug fixes

- `engine = "regmedint"` stops for a model with an
  [`offset()`](https://rdrr.io/r/stats/offset.html), a removed
  intercept, a transformed outcome or a link other than the default when
  medfit is older than 0.27.0. Those versions could silently fit another
  model, so **earlier estimates from such models can be wrong: refit
  them** (Data-Wise/medfit#793). A fit saved by missingmed 0.11.3 or
  earlier is not checked again by
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  or
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md).
  medfit 0.27.0 stops for these models itself.

### Documentation

- The website uses the Yazd design shared by the mediationverse
  packages, with a light and a dark theme, and missingmed has a new
  logo.
- [`vignette("technical")`](https://data-wise.github.io/missingmed/articles/technical.md)
  no longer shows diagram source code as text.
- New article, *Using missingmed with medfit*: how the arguments map,
  which medfit functions work on a pooled result, what to take from
  missingmed instead, and which medfit version you need.
- The install instructions and CI use medfit 0.27.0, which corrects
  wrong estimates for some models. The minimum version is still 0.14.0.
  See *Using missingmed with medfit*.
- [`vignette("worked-analysis")`](https://data-wise.github.io/missingmed/articles/worked-analysis.md)
  describes the current behavior and no longer compares it with
  missingmed 0.5.0.

## missingmed 0.11.3

Some MBCO analyses that returned a p-value now stop with an error,
because that p-value was wrong or belonged to another model.

### Bug fixes

- [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  stops when a term it drops is undefined in some rows, such as `log(M)`
  with a negative imputed `M`. The full model lost those rows and the
  constrained model kept them, so the p-value was wrong in either
  direction. `infer(type = "mbco")` was not affected
  ([\#142](https://github.com/Data-Wise/missingmed/issues/142)).
- `infer(type = "mbco")` stops when arguments given to
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md) or
  `fit_args` made
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md) fit
  a model that the test would not refit
  ([\#143](https://github.com/Data-Wise/missingmed/issues/143)). It used
  to test the unweighted model after `run(md, weights = w)` or an
  abbreviated `fit_args` name such as `wei`, and it ignored a custom glm
  `method`. It also tested the stored families and formulas when `yreg`,
  `mreg`, `interaction` or `cvar` in regmedint’s `engine_args` overrode
  them. Settings that agree with the specification still work. For
  `method = "mi"`, the `source` of an `MDMediationFit` now records
  arguments given to `run(...)` in its `fit_args`. With
  `engine = "regmedint"`, medfit before 0.27.0 can also fit another
  model by itself, for example for `binomial("probit")` or an
  [`offset()`](https://rdrr.io/r/stats/offset.html)
  (Data-Wise/medfit#793). missingmed does not detect that: update
  medfit.
- [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  clears medfit’s record of how each model was fitted (`equations`, in
  medfit versions after 0.26.0) on the pooled object. The record
  described one fit (the first imputation, or the single IPW fit), and
  its row positions pointed into data that the pooled object does not
  hold. After IPW the pooled object therefore no longer says that the
  fit was weighted; the `MDMediationFit` still does. The per-imputation
  fits keep their records. No pooled number changes.
- Both SEM MBCO APIs preserve medfit warning classes in the combined
  warning. Improper solutions use the same dataset and branch format
  whether or not medfit emitted a warning
  ([\#104](https://github.com/Data-Wise/missingmed/issues/104),
  [\#109](https://github.com/Data-Wise/missingmed/issues/109)).

## missingmed 0.11.2

### Bug fixes

- SEM MBCO errors now identify each failed null branch and its dataset
  (imputation number or stacked data) in both public APIs and ARIV modes
  ([\#130](https://github.com/Data-Wise/missingmed/issues/130),
  [\#133](https://github.com/Data-Wise/missingmed/issues/133)).

## missingmed 0.11.1

### Tests

- The contrast-error test accepts R-devel’s updated message and still
  checks attribution to imputation 2
  ([\#120](https://github.com/Data-Wise/missingmed/issues/120)).
- SEM MBCO regression tests cover materially negative likelihood ratios
  from consistent ledgers and pair typed covariance retention with
  ordinary covariance failure at the stacked `a = 0` null. Both public
  APIs are exercised in both ARIV modes
  ([\#127](https://github.com/Data-Wise/missingmed/issues/127)).

## missingmed 0.11.0

### Breaking changes

- missingmed now requires medfit 0.14.0 or later. SEM MBCO in
  `infer(type = "mbco")` and `mbco_d4(model = )` uses medfit to refit
  the full model and both nulls
  ([\#101](https://github.com/Data-Wise/missingmed/issues/101),
  [\#102](https://github.com/Data-Wise/missingmed/issues/102)).
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  still fits SEMs with lavaan.
- SEM MBCO accepts ML and a strict list of `fit_args`. See
  [`?infer`](https://data-wise.github.io/missingmed/reference/infer.md)
  for the list. Other options are refused by name, including
  `std.ov = TRUE`, which can change equality-constrained models. Use
  `fit_args = list()` for defaults. SEM MBCO also refuses lavaan syntax
  that the medfit refits cannot support.
- Scaled SEM MBCO remains unsupported. The internal MLR scaling code and
  its development harness have been removed.

### New features

- With medfit 0.19.0 or later, SEM MBCO checks the version-1 outcome
  ledgers before pooling. Missing, unknown, incomplete, or mismatched
  evidence stops inference. When a supported covariance diagnostic
  leaves a usable null likelihood, the warning identifies the dataset
  and affected null. Older supported medfit versions use the guarded
  affine path and require medfit 0.19.0 or later for covariance
  retention.

### Bug fixes

- S7 property access now works under the declared R 4.1 minimum.
- Preserve formula offsets when fitting MBCO constrained branches on R
  4.1.
- Keep the exported
  [`tidy()`](https://generics.r-lib.org/reference/tidy.html) callable
  for missingmed results under S7 1.0.0.

### Internal

- Pin the release and development installs to RMediation 1.11.2 and use
  the tagged medfit 0.20.0 build in CI and the install guides.
- Tighten deterministic SEM mutation checks to require intended
  assertion failures with no execution errors; cover concealed survivor
  completion, convergence/discrepancy guards and
  empty-diagnostic/sample-match bypasses.
- Attribute improper SEM null warnings using separate diagnostic refits
  when older medfit versions omit branch identity. Require matching
  samples and both raw likelihood ratios. Unresolved attribution stops
  inference.
- Add deterministic SEM acceptance controls for independent denominator
  df, public per-branch failures, encoding and branch diagnostics.
  Enforce the approved two-level factor limit even with newer medfit,
  retain character-valued full-fit improper diagnostics, and combine
  them with other SEM notices once. Refuse
  [`c()`](https://rdrr.io/r/base/c.html)/`label()` modifiers and
  multi-lhs regressions before lavaan’s parser normalization can erase
  the excluded constructs.

## missingmed 0.10.0

### Breaking changes

- `MDMediationFit` no longer has a `fits` property
  ([\#88](https://github.com/Data-Wise/missingmed/issues/88)). It was
  always an empty list and nothing read it; the per-imputation fits are
  in `@per_imputation` (see
  [`per_imputation_list()`](https://data-wise.github.io/missingmed/reference/per_imputation_list.md)).
  Code that passed `fits =` to
  [`MDMediationFit()`](https://data-wise.github.io/missingmed/reference/MDMediationFit.md)
  or read `@fits` must drop it.

### New features

- `infer(type = "mc")` warns, once per session, when `family_m` or
  `family_y` has a non-identity link (binomial, poisson, …): the
  indirect effect and its interval are then on the link scale, not a
  difference in probabilities or means
  ([\#86](https://github.com/Data-Wise/missingmed/issues/86)). The
  warning has class `missingmed_link_scale_warning`. The MBCO test does
  not warn, since its null `a*b = 0` does not depend on the scale.

### Internal

- CI lints `R/` again
  ([\#87](https://github.com/Data-Wise/missingmed/issues/87)): a
  `.lintr` (line length 110; the object-name and indentation linters off
  to match the house style) and a `lint` workflow that fails on any
  lint. The seven existing lints in `R/` are fixed.

- [`print()`](https://rdrr.io/r/base/print.html) of `MDMediationFit` and
  `MDMediationResult` now reads the indirect effect from
  [`medfit::nie()`](https://data-wise.github.io/medfit/reference/nie.html)
  (and the `pie` slot for the `x = 0` value of an `X:M` model) instead
  of computing `a * b` by hand
  ([\#89](https://github.com/Data-Wise/missingmed/issues/89)). Printed
  values are unchanged.

### Documentation

- [`?mbco_d4`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  and
  [`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)
  now state the scope of the D4 reference df adopted in 0.9.0. Chan and
  Meng (2022) derive eq. 2.15 for the own-branch statistic
  (`ariv = "own"`) at a regular null. For the fixed-branch default and
  at the nonregular null `a = b = 0` it is a working reference
  distribution whose calibration rests on simulation. The 0.9.0 entry’s
  “relative to the published procedure” overstated this. The docs also
  name the matching mitml option, `ariv = "positive"`, since `r4` is
  floored at 0.

## missingmed 0.9.0

### New features

- [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  gains `on_error = c("stop", "continue")`. The default, `"stop"`,
  aborts at the first rung whose fit or inference fails, as before. With
  `"continue"` the rungs that worked are kept: a failed rung reads as
  `NA`, its message is in the new `@failed` property and in an `error`
  column of [`tidy()`](https://generics.r-lib.org/reference/tidy.html),
  one warning names the failed rungs, and
  [`summary()`](https://rdrr.io/r/base/summary.html) reports the tipping
  point as undetermined when a failed rung could change it. It is an
  error if every rung fails. Re-imputation errors always stop.
- A failure in
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md) or
  `infer(type = "mc")` at a rung now carries the same “sensitivity rung
  i of n (delta …)” prefix that the MBCO failure already had.
- **Breaking change to the IPW missingness model** (`method = "ipw"`).
  When two or more model variables are incomplete, the default
  `weight_formula = NULL` and a named `weight_formula = list(...)` now
  fit a **sequential (chain-rule)** model: P(all observed \| Z) = P(V1
  observed \| Z) x P(V2 observed \| V1 observed, Z) x …, each factor
  fitted only on the rows where the earlier variables are observed. The
  default orders the incomplete variables by ascending share of missing
  values (ties in model-variable order) and uses the fully observed
  model variables as predictors; a list is the sequence in list order. A
  factor that is observed wherever the earlier variables are (the second
  factor when the variables go missing together) has probability 1 and
  fits no model. A single formula still fits one joint model, and a
  model with only one incomplete variable gives the same weights as
  before. Why: the joint model (the old default) is biased at any sample
  size when the variables go missing separately (about -0.02 in `b` in
  the simulated check), and the old per-variable list, which fitted each
  variable on all rows, is biased when they go missing together (about
  +0.05). The sequential form was unbiased in independent, simultaneous
  and monotone missingness in a 162-cell simulation (largest bias in `b`
  0.004 at n = 5000); at n \<= 500 its RMSE of `b` is 3% to 13% above
  the joint model’s where the two differ. The order matters under
  monotone missingness (a reversed order was biased, -0.012).
  `docs/specs/SPEC-ipw-missingness-default-2026-10-09.md`.

### Bug fixes

- `engine = "lavaan"`:
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md) now
  reads the a, b and c’ paths by role (`treatment`, `mediator`,
  `outcome`). Before, a model that labeled a covariate path `a`, `b` or
  `cp` (for example `M ~ am*X + a*C`) made medfit take that path as the
  a path, so `infer(type = "mc")` targeted a different indirect effect
  than `infer(type = "mbco")`.
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  now refuses the labels `a`, `b` and `c_prime` on any path other than
  their own, and
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  checks the extracted estimates against the fit’s parameter table.
- `infer(type = "mbco")` stops, instead of testing an unweighted model,
  when `fit_args` holds `weights`, `offset`, `subset` or `na.action`:
  the MBCO refits use a plain
  [`glm()`](https://rdrr.io/r/stats/glm.html), so a p-value would have
  described a different model than the one
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  fitted. `type = "mc"` is unaffected, and `control` and `start` still
  pass. In `sensitivity_mnar(type = "mbco")` the refusal reads as a
  failed rung under `on_error = "continue"`.
- The D4 test (`infer(type = "mbco")`,
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md),
  `sensitivity_mnar(type = "mbco")`) now refers the statistic to
  `F(k, nu)` with the denominator degrees of freedom of Chan and Meng
  (2022, eq. 2.15), `nu = k (K - 1) (1 + 1 / r4)^2`, the same as
  `mitml::testModels(method = "D4")`. Earlier versions used the Li et
  al.
  1991. df, which Chan and Meng show approximates this test worse. `D4`
        and `r4` are unchanged; `nu` is larger and `p` slightly smaller
        when `k (K - 1) > 4` (for example K = 20, k = 1: `nu` 62.6 -\>
        83.1, p 0.0422 -\> 0.0412 on the probe data). For K = 5 and k =
        1 the two formulas coincide. The 0.8.0 test was slightly
        conservative relative to the published procedure; the size gap
        at K = 20 is at most about 0.002.
- [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  with `method = "ipw"` and a per-variable `weight_formula = list(...)`
  now refuses a list that omits an incomplete model variable. Complete
  cases are selected on every incomplete variable, so weights built from
  a subset left the rest of the selection uncorrected and still returned
  plausible estimates and standard errors. The error names the missing
  variables. A list that covers every incomplete variable, a single
  formula, and the default are unchanged; an analysis that relied on the
  old behavior must now name the missing variable (for example
  `Y = ~ X + C`).

### Documentation

- **`ariv = "own"` can be liberal.** A calibration of the glm engine
  (132 settings, 1000 replications each) found the default `"fixed"` at
  or below 5.7% rejection of a true null everywhere, while `"own"`
  exceeded 6.5% in 23 of 80 non-Gaussian settings (up to 13.8%) and, in
  a separate plain-Gaussian grid, reached 8.3% at n = 200 with 40%
  missing.
  [`?mbco_d4`](https://data-wise.github.io/missingmed/reference/mbco_d4.md),
  [`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)
  and the FAQ now say so and recommend `"fixed"` unless you need to
  reproduce an earlier analysis. The operating-characteristics table
  covers the glm engine.
- The IPW article now says what the simulations showed about the
  missingness model and the standard errors: the default joint model is
  biased at any sample size when several variables are missing for
  separate reasons (a per-variable `weight_formula` removes that),
  trimming added bias in that setting, a finite-sample bias remains at a
  few hundred complete cases, and the weight-estimation uncertainty is
  still not propagated. The figures come from `dev/sim-ipw-auxm-bias.R`
  and the 48-setting coverage run.
- The lavaan tutorial gains a section on lavaan 0.7-3’s
  `information_meat_hc` and `information_bread` (small-sample sandwich
  standard errors): they work through `fit_args` with `method = "ipw"`
  (`"HC1"` only) and with a robust estimator such as `"MLR"`, and are
  ignored under plain ML.
- The documentation no longer says `"own"` “reproduces” missingmed 0.4.0
  or the research prototype: `D4`, `r4` and the branch still match, but
  `nu` and `p` differ slightly since the denominator degrees of freedom
  changed (see Bug fixes).

### Lifecycle

- missingmed now uses the lifecycle package. The deprecations of
  `run(...)` and `sensitivity_mnar(...)` extra arguments (0.7.0) and of
  `set_md_mediation(mechanism = "mnar")` (0.3.0) warn through
  [`lifecycle::deprecate_warn()`](https://lifecycle.r-lib.org/reference/deprecate_soft.html):
  once per session by default, and every time with
  `options(lifecycle_verbosity = "warning")`. **The warning class
  changes** from `md_dots_deprecated` to `lifecycle_warning_deprecated`
  (the dots warning was introduced in 0.7.0); code that caught the old
  class should catch the new one.
- Stage badges on the help pages: `sensitivity_mnar(on_error =)` is
  experimental and the deprecated arguments are badged; the lavaan
  engine and its MBCO are stable (maximum likelihood only; the refusals
  for `MLR`, `group`, `ordered` and `sampling.weights` are documented
  scope limits). `?missingmed-package` has a *Lifecycle* section.

## missingmed 0.8.0

### New features

- **MBCO for `engine = "lavaan"`.** `infer(type = "mbco")` and
  `sensitivity_mnar(type = "mbco")` now work for lavaan fits, including
  a latent mediator, with the same D4-stacked test, `MbcoMIResult` and
  `ariv` options as the glm engine. On an observed-variable model it
  agrees with the glm engine to numerical precision. The tested paths
  are the structural regressions \`mediator ~ treatment`(a) and`outcome
  ~
  mediator`(b); a latent mediator's measurement model and any direct effects of its indicators stay free. Only`estimator
  =
  “ML”`is supported:`MLR`,`MLM`,`WLSMV`,`group`,`ordered`and`sampling.weights\`
  are refused, naming the option. A non-converged refit refuses; an
  improper solution warns once.
- [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  gains `model`, `outcome` and `fit_args` for a lavaan model on a plain
  list of data frames. `model` cannot be combined with `formula_y`,
  `formula_m` or the families.

### Bug fixes

- `infer(type = "mbco")` and
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  now refuse when a [`glm()`](https://rdrr.io/r/stats/glm.html) refit
  did not converge or has a non-finite log-likelihood, instead of
  returning a p-value computed from it. The error names the dataset
  (imputation or stacked data), the branch (`full`, `a = 0`, `b = 0`)
  and the model. `sensitivity_mnar(type = "mbco")` names the failing
  rung and delta. Converged fits are unchanged.

## missingmed 0.7.0

### Deprecations

- Passing arguments through `run(...)` or `sensitivity_mnar(...)` is
  deprecated: set them with the new `fit_args` of
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md).
  They are still forwarded, with a warning (class `md_dots_deprecated`;
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  warns once, not once per rung), and a name that is already in
  `fit_args` is an error.
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  now reads the stored `fit_args`, so its refits reproduce the original
  fit’s options without restating them.

### New features

- `fit_args` (a named list stored on the object) now works for the `glm`
  and `regmedint` engines, where it goes to
  [`medfit::fit_mediation()`](https://data-wise.github.io/medfit/reference/fit_mediation.html)
  (it already existed for `engine = "lavaan"`, where it goes to
  [`lavaan::sem()`](https://rdrr.io/pkg/lavaan/man/sem.html)). It cannot
  restate what
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  passes itself (`formula_y`, `formula_m`, `data`, `treatment`,
  `mediator`, `engine`, `family_y`, `family_m`; on the IPW path also
  `weights` and `se_type`).
- `outcome` is optional for the `glm` engines: it defaults to the
  response of `formula_y` and, when given, must match it (it stays
  required for lavaan).

### Breaking changes

- The [`.Defunct()`](https://rdrr.io/r/base/Defunct.html) stubs for the
  removed S4 API are deleted: `set_sem()`, `run_sem()`, `pool_sem()`,
  `fit_model()`, `lav_mice()` and `mx_mice()` are no longer exported, so
  calling one now gives R’s “could not find function” error instead of a
  message naming the replacement. The replacements are unchanged:
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md),
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md) and
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md),
  with `engine = "lavaan"` for a structural equation model; see
  `vignette("s4-migration")`. The help page `?"missingmed-defunct"` is
  gone with them.

### Licensing and dependencies

- missingmed is now licensed GPL (\>= 3) (was GPL-2), matching `medfit`,
  `RMediation` and `medsim`, which missingmed already imports.
- `lavaan (>= 0.7-3)` is required (was `>= 0.6-0`). lavaan 0.7-2 could
  return a fit marked converged that broke its own constraints
  (`optim_parscale = "standardized"`, also used in the automatic
  retries), and could report convergence for a runaway solution; 0.7-3
  fixes both.

### Bug fixes

- [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  for `engine = "lavaan"` no longer blanks the Wald test of a covariance
  between two different variables (for example the residual covariance
  `Y~~Y2`). Only variances (`M~~M`) keep an `NA` statistic and p-value,
  because their null lies on the boundary; a covariance’s null is
  interior, so its z-test is valid. Found by an adversarial review of
  0.6.0.

- `set_md_mediation(method = "ipw", engine = "lavaan")` now guards every
  spelling of the options it controls. lavaan \>= 0.7-2 accepts
  `sampling_weights` as well as `sampling.weights`;
  `fit_args = list(sampling_weights = ...)` used to pass the check and
  be dropped silently in favor of the IPW weights, and is now an error.
  `se = "robust_huber_white"` (or any case) is accepted as the robust SE
  request. The lavaan call itself uses the snake_case names.

## missingmed 0.6.0

### Breaking changes

- The S4 API is removed. `set_sem()`, `run_sem()`, `pool_sem()`,
  `fit_model()`, `lav_mice()` and `mx_mice()` now stop with a message
  naming their replacement
  ([`.Defunct()`](https://rdrr.io/r/base/Defunct.html) stubs, deleted in
  0.7.0): use
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md),
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md) and
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md),
  with `engine = "lavaan"` for a structural equation model. Removed
  without a stub, because nothing in the S7 pipeline uses them: the
  classes `SemImputedData`, `SemResults` and `PooledSEMResults`; the
  functions `is_fit()`, `is_pd()`, `is_lav_syntax()` and
  `is_valid_lav_syntax()`; and the
  [`tidy()`](https://generics.r-lib.org/reference/tidy.html) methods for
  OpenMx models and `logLik` objects. There is no OpenMx engine:
  `OpenMx` is no longer imported, and `dplyr` and `purrr` are no longer
  imported either.
  [`n_imp()`](https://data-wise.github.io/missingmed/reference/n_imp.md)
  stays, now a plain function. See *Migrating from the S4 API* on the
  package website.

### New features

- [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  gains `engine = "lavaan"`: give a structural equation model as lavaan
  syntax in `model`, name the `outcome`, and pass extra
  [`lavaan::sem()`](https://rdrr.io/pkg/lavaan/man/sem.html) arguments
  in `fit_args` (for example `list(estimator = "MLR")`). The model is
  validated before any fitting.
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  fits each imputation with lavaan;
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  reports z-tests (`df = Inf` at `m = 1`) and leaves the statistic and
  p-value of variance and covariance rows (`~~`) `NA`;
  `infer(type = "mc")` works. `infer(type = "mbco")` refuses for lavaan
  fits until a separate SEM-MBCO design lands. Non-convergence in any
  imputation refuses, naming the imputations; an improper solution warns
  once.
- `engine = "lavaan"` also works with `method = "ipw"`: the complete
  cases are fit with `sampling.weights` and always with robust
  (sandwich) SEs. A non-robust `se`, an estimator without sandwich SEs,
  or `se_type = "model"` is refused.
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  accepts lavaan fits for `type = "mc"`; a latent mediator needs an
  explicit observed `target`.

### Documentation

- New articles on the package website: *Supported models* (every model
  rule of
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md),
  each one run when the site builds), *Frequently asked questions*, and
  *Migrating from the S4 API*.
- [`vignette("technical")`](https://data-wise.github.io/missingmed/articles/technical.md)
  gains section 3A on models with a treatment-by-mediator interaction:
  the estimand behind `treatment_level`, and how
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  recomputes the four-way decomposition from one pooled reference
  profile.
- [`run()`](https://data-wise.github.io/missingmed/reference/run.md),
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md),
  [`per_imputation_list()`](https://data-wise.github.io/missingmed/reference/per_imputation_list.md),
  [`n_imputations()`](https://data-wise.github.io/missingmed/reference/n_imputations.md)
  and
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  have runnable examples, and the
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  example now runs. The
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  help page’s note on the tidy table’s Wald columns moved from *See
  also* to *Details*.

## missingmed 0.5.1

### New features

- `infer(type = "mc")` supports models with a treatment-by-mediator
  interaction (`Y ~ X * M + ...`) through a new `treatment_level`
  argument ([\#20](https://github.com/Data-Wise/missingmed/issues/20)).
  The indirect effect there is `a * (b + theta3 * x)`, so the interval
  is for the treatment level `x` you choose (for a 0/1 treatment, `1` is
  the total and `0` the pure natural indirect effect); it is drawn from
  the pooled estimates and pooled covariance of `a`, `b` and `theta3`
  with
  [`RMediation::ci()`](https://data-wise.github.io/rmediation/reference/ci.html),
  and the result names the estimand in `Estimand`. `treatment_level` is
  required for such models and an error elsewhere.
  `sensitivity_mnar(type = "mc")` passes it through.

- [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  gains `ariv`, passed to `infer(type = "mbco")` for every rung (it was
  always `"fixed"`); [`print()`](https://rdrr.io/r/base/print.html) of
  an MBCO curve shows it.

- [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
  and
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  warn, naming them, about arguments that do not apply to the chosen
  `type` (`level`, `n.mc` and `treatment_level` for `"mbco"` in
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md);
  `ariv` for `"mc"`), instead of ignoring them.

- New vignette,
  [`vignette("worked-analysis")`](https://data-wise.github.io/missingmed/articles/worked-analysis.md):
  a step-by-step tutorial of a mediation analysis with a missing
  mediator (complete-data reference, MAR deletion, imputation, pooled
  Monte Carlo interval, D4-MBCO test with both `ariv` choices, MNAR
  sensitivity), with a second part showing what was added after 0.5.0.

- `set_md_mediation(conf_int = TRUE)` now does what it documented:
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  adds per-coefficient `conf_low` and `conf_high` columns to the pooled
  tidy table, at `conf_level` on Rubin’s t reference. Before, the
  argument was stored and ignored.

### Bug fixes

- [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  now validates the model before fitting; previously a `formula_m` whose
  LHS was not `mediator` returned a wrong indirect effect silently. It
  also refuses terms the pipeline cannot pool correctly: the treatment
  and mediator may enter only as main effects, plus one `X:M` term in
  `formula_y` (products such as `X:C` or `M:W`, transforms such as
  `I(X^2)` or `log(M)`, and offsets involving either are refused, with a
  pointer to
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  for moderated models); an `X:M` term with a non-Gaussian or
  non-identity-link `family_y` or `family_m`; and a non-numeric
  treatment (factor, character or logical; recode to numeric).

- [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  now refuses a `formula_m` whose response involves anything but the
  mediator (`log(M) ~ X` is still accepted), and a `formula_y` whose
  response is the mediator.

- [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  no longer errors on models with an `X:M` term
  ([\#20](https://github.com/Data-Wise/missingmed/issues/20)). It set
  the pooled path coefficients one at a time, which broke the invariants
  of medfit’s `InteractionMediationData`; it now sets them together,
  pools the interaction coefficient with Rubin’s rules, and recomputes
  the four-way decomposition (`pie`, `int_med`, `nie`, …) from the
  pooled paths and one pooled reference profile: `int_ref` uses the
  pooled `theta3` and the mean of the per-imputation mediator reference
  values (which differ when a covariate is imputed), and imputations
  fitted at different `m_star` are refused. The pooled `theta3` and `b0`
  rows now take the degrees of freedom of their source rows (`y_X:M`,
  `m_(Intercept)`).

- [`print()`](https://rdrr.io/r/base/print.html) and
  [`summary()`](https://rdrr.io/r/base/summary.html) of a pooled `X:M`
  fit report the indirect effect at `x = 0` and `x = 1` instead of a
  single `a*b`, which is the `x = 0` value only.

- `pool_sem()` (deprecated) reported the geometric mean of the
  per-imputation p-values, which is not a valid pooled test. It now
  reports Rubin’s pooled Wald `statistic`, `df` and `riv`, the p-value
  of the t test on those degrees of freedom, and, with `conf_int = TRUE`
  in `set_sem()`, `conf_low` and `conf_high` (which were documented but
  never computed).

- [`summary()`](https://rdrr.io/r/base/summary.html) of a sensitivity
  curve with NA rungs still reports the tipping point when every NA rung
  lies farther from MAR than it, since the unknown verdicts cannot
  change it; it declines (`undetermined = TRUE`) only when an NA rung
  could.
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  records a fractional `seed` as the integer
  [`set.seed()`](https://rdrr.io/r/base/Random.html) used.

- The S7 classes validate more of their input, turning silent wrong
  answers and obscure late crashes into clear errors at construction:
  `MDMediationData` refuses `treatment == mediator`, missing or empty
  roles, an `engine` that is not a single string, an IPW
  `weight_stabilize` that is not `TRUE`/`FALSE` (it used to fit
  unstabilized weights silently), an NA `weight_trim`, and an
  `n_imputations` that disagrees with the data; `MDMediationFit` and
  `MDMediationResult` refuse non-fit objects and an NA `m`;
  `MDSensitivityResult` refuses zero rungs, rungs whose shape does not
  match `type`, and a `level` outside (0, 1).
  [`print()`](https://rdrr.io/r/base/print.html) of a result with an
  empty table no longer errors, and
  [`summary()`](https://rdrr.io/r/base/summary.html) of a sensitivity
  curve with NA rungs lists them (new `na_rungs` element) and declines
  to name a tipping point.

- Engines are checked when the model is set up: `engine` must be one of
  the engines missingmed supports with the installed medfit (`"glm"`,
  plus `"regmedint"` with medfit \>= 0.4.0 and the MI estimator);
  anything else, including `"lavaan"` (planned for 0.6.0; `set_sem()`
  exists today), errors in
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  instead of inside
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md). A
  failed fit is reported as
  `engine "glm" failed on imputation i of m: ...`, keeping the original
  message, and fitting warnings are collected into one warning naming
  the imputations.

- [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  aligns the per-imputation estimates and covariance matrices by name;
  imputations whose coefficients came in a different order were stacked
  by position and silently scrambled every pooled estimate. Imputations
  with different coefficient sets are refused, naming the terms, and a
  pooled `b` that is NA (an aliased mediator) gets a clear error.

- [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  warns when a mids leaves a model variable incomplete, since each
  imputation is then fitted on its complete cases. `Y ~ .` now works in
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md),
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md),
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  and `infer(type = "mbco")`. A non-syntactic treatment or mediator name
  (for example `` `my M` ``), which medfit cannot fit, is refused at
  set-up.

- IPW: with no missing data the weights are exactly 1 without fitting a
  degenerate response model (no more non-convergence warnings); zero
  complete cases, a `weight_formula` that is not a formula or named list
  of formulas, uses `.`, or names absent variables, and an NA
  `weight_trim`, `weight_stabilize` or `conf_int` are refused at set-up.
  Names in a `weight_formula` now resolve in the formula’s environment.

- [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
  refuses a `level` outside (0, 1) (0 gave a zero-width interval), an
  `n.mc` below 2 or not a whole number, and unknown arguments in `...`
  (for example `conf.level = 0.9` was silently ignored and a 95%
  interval returned).

- [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  checks `seed` and `level` before re-imputing, and refuses a delta grid
  with duplicate or empty column names (a duplicate name silently
  reported the wrong rung) and a delta matrix with more than one column.
  `seed = NA` is refused because it made the curve irreproducible.

- [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
  and `infer(type = "mbco")` refuse imputations that differ in row
  count, columns, or a model variable’s type, and NA left in a model
  variable (which silently dropped different rows per model); a failed
  fit names its imputation. When the imputations are identical, `r4` is
  now exactly 0 and `nu` is `Inf` instead of rounding noise.

- The deprecated S4 pipeline works again: `run_sem()` failed on every
  call (an internal `lav_mice()`/`mx_mice()` with swapped arguments was
  masked by the exported functions), and `lav_mice()` rejected every
  valid model syntax (an inverted check). `fit_model()` and `set_sem()`
  list the accepted model types for anything else; a lavaan or OpenMx
  failure names its imputation, and per-imputation warnings are
  collected into one. `pool_sem()` needs at least two imputations (with
  one, every standard error was NA), `is_pd()` returns `FALSE` for a
  non-symmetric matrix, `PooledSEMResults` requires its four base
  columns, `set_sem()` refuses a `conf_level` of 0 or 1, and `mx_mice()`
  now passes `...` to
  [`OpenMx::mxRun()`](https://rdrr.io/pkg/OpenMx/man/mxRun.html) as
  documented (so unknown arguments error) and runs the imputations
  sequentially (`lapply`, not `omxLapply`).

- New tests: edge cases for every exported function, and end-to-end
  tests that check the pooled estimates, variances and degrees of
  freedom against
  [`mice::pool()`](https://amices.org/mice/reference/pool.html), and MC,
  MBCO, IPW and sensitivity results against known answers.

### Documentation

- The package Description no longer calls missingmed an S4/SEM package;
  the README cites `citation("missingmed")` (new `inst/CITATION`)
  instead of a stale version string; the deprecated S4 functions say so
  on their help pages and name the 0.6.0 removal; the pkgdown site
  builds development versions under `/dev/` so the root documents the
  release.

## missingmed 0.5.0

### New features

- **`infer(type = "mbco")` gains `ariv = c("fixed", "own")`, default
  `"fixed"`**
  ([\#19](https://github.com/Data-Wise/missingmed/issues/19)). `ariv`
  sets which per-imputation statistics enter the relative increase in
  variance `r4` of the D4-stacked MBCO test:

  - `"fixed"` recomputes every imputation’s statistic on the branch
    (`a = 0` or `b = 0`) that the stacked constrained fit chose. Every
    imputation then uses the stacked fit’s `k`, so models whose two
    paths carry different numbers of terms (an `X:M` interaction) now
    return a result. A guard errors when the branch’s constraint removes
    a different number of parameters in some imputation than in the
    stacked data (for example, a level of a factor that interacts with
    the treatment or mediator is absent from one imputation).
  - `"own"` uses each imputation’s own winning branch and **reproduces
    earlier results exactly on full-rank designs**; it still refuses
    when the branches remove different numbers of parameters.

  Code that relied on the old behavior should pass `ariv = "own"`. The
  default changes results only when some imputation’s own branch differs
  from the stacked fit’s. `sensitivity_mnar(type = "mbco")` calls
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
  and so uses the new default for its rungs. A single imputation (K = 1)
  is still an error, now pointing to complete-data MBCO.

- **New exported
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)**:
  the same test on a plain list of completed data frames, with
  `formula_y`, `formula_m`, families, `treatment`, `mediator` and
  `ariv`, so other packages can call it without `:::`.

- **New result class `MbcoMIResult`** (S7, parent `class_double`),
  returned by `infer(type = "mbco")` and
  [`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md).
  Its data is the same named numeric `c(D4, p, r4, nu, d_S)`; its
  properties are `ariv`, `k`, `m`, `stacked_branch`, `branch_mix` and
  `p_branch_a`. It has [`print()`](https://rdrr.io/r/base/print.html)
  and [`tidy()`](https://generics.r-lib.org/reference/tidy.html)
  methods. `r["p"]`, `r[["p"]]` and `is.numeric(r)` work as before, and
  `S7::S7_data(r)` returns the old vector. Two behavior changes:
  `identical(r, old_vector)` is now `FALSE`, and `r$p` errors (the old
  vector had no `$` either).

  Reporting `branch_mix` and `p_branch_a` needs both single-path null
  fits in every imputation; the `"fixed"` statistic alone would need
  only the stacked branch’s.

### Bug fixes

- The MBCO constraint’s `k` (the numerator df of the D4 test) is now a
  rank difference, `rank(full) - rank(null)`, under both `ariv` values,
  instead of a column count. Nothing changes on full-rank designs. On a
  design with aliased columns, such as a factor level absent from the
  data, 0.4.0 overcounted `k`, so `ariv = "own"` can now give a smaller
  `k` than 0.4.0 did there.

### Documentation

- [`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)
  is retitled “Testing an indirect effect with incomplete data” and
  expanded into a worked guide.

## missingmed 0.4.0

### New features

- **[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)’s
  tidy table now carries a Rubin-pooled Wald test per coefficient**:
  `statistic`, `df`, `riv`, `fmi` and `p_value`. The `p_value` column
  was documented but never built. `df` is the Barnard–Rubin (1999)
  small-sample df with each model’s own complete-data df (infinite for
  binomial and poisson models). At `m = 1` (IPW) it is the ordinary
  single-fit Wald test, matching
  [`summary.glm()`](https://rdrr.io/r/stats/summary.glm.html). These
  test **one path at a time**, not the indirect effect; use
  [`infer()`](https://data-wise.github.io/missingmed/reference/infer.md)
  for that. The S4 `pool_sem()`’s `p_value` meant something else, a
  geometric mean of per-imputation p-values.

- **[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  delegates to `mice`’s NARFCS methods** (Tompsett et al. 2018;
  Moreno-Betancur, van Buuren & White 2020). The route depends on the
  target’s imputation method:

  - `norm` goes through `mnar.norm` when given a `ums` string (below). A
    numeric `delta` on a `norm` target keeps the `post` shift – for a
    constant delta the two give identical draws (pinned by a regression
    test), so existing results do not change.
  - **A binary target imputed by `logreg` now runs** through
    `mnar.logreg`, with delta on the **log-odds** scale; it used to be
    refused. `delta = 0` reproduces the MAR analysis exactly, and `msp`
    is reported as a prevalence difference.
  - Every other method (`pmm`, `norm.nob`, `cart`, …) keeps the `post`
    shift. Only an exact `norm`/`logreg` match is delegated: swapping
    `norm.boot` or `logreg.boot` would change the imputation method, so
    `delta = 0` would stop reproducing MAR. `logreg.boot`, `polyreg`,
    `polr` and `lda` targets are refused.

- New `ums` argument: a **covariate-varying** delta for a delegated
  target, one rung per string (e.g. `"1 + 0.5*C"`), passed verbatim to
  NARFCS. Every string is checked with a one-iteration probe before any
  rung runs: a string mice cannot parse, or one that yields NA
  imputations (a typo’d coefficient only makes mice warn), is refused
  and named. [`summary()`](https://rdrr.io/r/base/summary.html) does not
  compute a tipping point for a `ums` grid, because it has no numeric
  ordering.

- `MDSensitivityResult` gains `@mechanism_used` and `@scale`, one entry
  per target. [`print()`](https://rdrr.io/r/base/print.html) and
  [`tidy()`](https://generics.r-lib.org/reference/tidy.html) show them.

### Bug fixes

- **[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  refuses a rung whose imputations are not finite.** If a delta or `ums`
  made the imputation chain produce NA, NaN or Inf, the fit dropped
  those rows and reported a complete-case result as the rung. The
  up-front `ums` check runs one iteration and cannot see failures that
  start later, so every rung is now checked after it is re-imputed.

- **A numeric 0/1 target is no longer shifted additively.** `mice`
  imputes a numeric 0/1 column with `pmm` by default, so
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  added the delta to drawn 0/1 values: a gaussian mediator model then
  silently analyzed imputed 1s and 2s, and a binomial one failed late
  inside `glm`. A 0/1 target whose imputations are themselves all 0/1
  (`pmm`, `cart`, `sample`, …) is now refused unless it is imputed by
  `logreg`, which routes it to `mnar.logreg`. The rule reads the imputed
  values, not a list of methods: a normal-model (`norm*`) imputation of
  a 0/1 variable is continuous and is still allowed, with `delta` or
  `ums` alike. **Analyses that ran before now error**; that is the
  intent.

- **A non-finite `delta` is refused.** `delta = c(0, NA)` used to run,
  with that rung’s imputations all NA; NA, NaN and Inf are now errors,
  as is a non-numeric column in a data-frame grid.

- **A target named like a
  [`tidy()`](https://generics.r-lib.org/reference/tidy.html) column is
  refused.** A target named `msp` (or `estimate`, `conf_low`,
  `conf_high`, `D4`, `p_value`, `mechanism`, `scale`) had its delta
  column silently overwritten in
  [`tidy()`](https://generics.r-lib.org/reference/tidy.html).

- **[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)’s
  categorical guard looked up the imputation method by variable name.**
  `mids$method` is keyed by block, so a 0/1 target imputed by `logreg`
  in a block with a non-default name slipped past the guard and got an
  additive shift on its drawn 0/1 values. The method is now resolved
  through the target’s block, as the rest of the function already did.

- **The default IPW path failed without `sandwich` installed.**
  `method = "ipw"` defaults to `se_type = "sandwich"`, which `medfit`
  computes with
  [`sandwich::vcovHC()`](https://zeileis.codeberg.page/sandwich/reference/vcovHC.html)
  – but `sandwich` is only a Suggests of `medfit` and was not declared
  by missingmed at all, so
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  errored on a machine without it. `sandwich` is now in Imports.

- **`R CMD check` now runs the test suite.** `tests/testthat.R` never
  existed, so neither `R CMD check` nor CI had ever run
  `tests/testthat/`; adding it is what surfaced the `sandwich` bug
  above.

### Dependencies

- `medfit` and `RMediation` now install from **CRAN** (`medfit` 0.3.2,
  `RMediation` 1.6.1). `DESCRIPTION` no longer carries `Remotes:` or
  `Additional_repositories:`; missingmed itself is still served by the
  Data-Wise r-universe.

## missingmed 0.3.1

### Bug fixes

- **MBCO’s constrained models did not null the whole path.** The
  constraint was imposed with `update(. ~ . - M)`, which removes only
  the term labeled exactly `M`; every other term carrying the mediator
  survived. `Y ~ X * M + C` kept `X:M`, and `Y ~ poly(M, 2) + X` was
  left **completely unchanged** – so the “constrained” model equaled the
  full model, the statistic was exactly 0, and the test could never
  reject, at any sample size, with no error or warning. The constraint
  now drops every term whose variables include the target, which covers
  `poly(M, 2)`, `I(M^2)`, `log(M)`, splines and interactions alike.

  The effect was **conservative** – an inflated constrained
  log-likelihood makes the statistic too small, so the test lost power.
  It did not produce false positives.

  Results for the plain `Y ~ X + M + C` / `M ~ X + C` specification are
  **unchanged to the digit**, so no previously reported analysis of that
  shape is affected.

- **MBCO’s constrained models kept the response transformation, the
  intercept and any offset.** The constrained formula was rebuilt from
  term labels alone, which silently turned `log(Y) ~ .` into `Y ~ .` –
  so the full and constrained log-likelihoods were computed on different
  scales and `2 * (llF - llC)` was not a likelihood ratio at all. On
  simulated data it produced `T = 813.76`, `p = 1.3e-32`, rejecting
  regardless of whether mediation existed; with the scale reversed it
  went negative and never rejected. A suppressed intercept
  (`Y ~ 0 + X + M`) was silently regained and
  [`offset()`](https://rdrr.io/r/stats/offset.html) terms were dropped.
  Constrained models are now built with
  [`stats::drop.terms()`](https://rdrr.io/r/stats/delete.response.html),
  which carries all three through.

- **The MBCO statistic is now referred to the right degrees of
  freedom.** `k` was hard-coded to 1, which was correct only while the
  constraint removed a single parameter. Since the constraint now nulls
  the whole path, an interaction or a nonlinear term removes more, and
  the statistic was being referred to `F(1, nu)` regardless. `k` is now
  the number of parameters the winning branch actually removes. Pooling
  refuses, rather than guessing, when imputations disagree about that
  number – the branch is data-dependent, and D4 assumes one `k`.

- `infer(type = "mbco")` on a single imputation returned a vector of
  `NaN` rather than an error. D4 pooling needs `m >= 2`; it now says so.

- [`summary()`](https://rdrr.io/r/base/summary.html) of a sensitivity
  curve no longer reports “no tipping point” when *every* rung tips.
  With a grid containing no MAR rung, that was false reassurance in
  exactly the direction a sensitivity analysis exists to prevent.

- `set_md_mediation(conf_level = NA)` failed with
  `missing value where TRUE/FALSE needed` instead of naming the argument
  – the guard added to the fit and result classes had not been added to
  the entry-point class.

- **What MBCO’s null means under a treatment-by-mediator interaction is
  now stated explicitly.** With that interaction the indirect effect is
  not `a * b` – the natural indirect effect involves the interaction
  term too – so the null needs a reading. `missingmed` takes the null to
  be **“the mediator has no effect on the outcome at all”**: the
  constrained outcome model drops the mediator’s main effect *and* every
  interaction carrying it. The alternative (null the main effect only,
  leaving `X:M`) would let mediation run through the interaction under a
  hypothesis asserting there is none.

  Note that MBCO as published (Tofighi & Kelley, 2020) is stated for the
  no-interaction case; this is the package’s stated extension of it, not
  a result from that paper. See
  `docs/specs/SPEC-mbco-constrained-models-2026-08-30.md`.

## missingmed 0.3.0

- New
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  and `MDSensitivityResult`: MNAR sensitivity analysis by delta-adjusted
  imputation. Re-imputes across a grid of delta values and re-runs the
  pipeline at each rung, producing a sensitivity **curve** for the
  indirect effect. It is not an estimator – MAR versus MNAR is not
  testable from observed data, so no rung is “the MNAR estimate”.
- [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  reports the **realized marginal sensitivity parameter** (`msp`)
  alongside the supplied `delta`. `delta` is a *conditional* sensitivity
  parameter; the quantity analysts can actually reason about is
  *marginal*, and supplying one for the other is the standard failure
  mode of this method (Tompsett et al. 2018). The two coincide only when
  a single variable is incomplete; with more, the shift feeds back
  through the chained equations.
- Documented refusals: IPW (no imputations to shift), categorical
  targets (the correct construction offsets the imputation model’s
  linear predictor, with delta on the odds-ratio scale – not yet
  implemented), and targets with no missing values.
- `set_md_mediation(mechanism = "mnar")` is **deprecated** and now
  warns. It never changed behavior –
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md)
  estimates under MAR either way. `mechanism` is now derived: only
  [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  sets it to `"mnar"`.
- Non-gaussian models (`family_y`, `family_m`) are now covered by tests
  and documented. GLM support was already plumbed –
  [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  forwards `engine`/`family_y`/`family_m` to
  [`medfit::fit_mediation()`](https://data-wise.github.io/medfit/reference/fit_mediation.html),
  whose default engine is `"glm"` – but nothing exercised it. A binary
  mediator, a binary outcome and a count outcome are now tested through
  both estimators (`"mi"` and `"ipw"`) and through MBCO. No user-facing
  behavior changed.
- [`vignette("technical")`](https://data-wise.github.io/missingmed/articles/technical.md)
  gains a section on the **scale** of `a*b` under a non-identity link:
  the product is on the link scale (log-odds, log-rate), is not a risk
  difference or odds ratio, and `exp(a*b)` does not produce one. It also
  documents the benign `non-integer #successes` warning that
  [`stats::glm()`](https://rdrr.io/r/stats/glm.html) emits for every IPW
  fit with a binomial family.

### Bug fixes

- **IPW weights could be silently misaligned to the wrong rows.** The
  observation probabilities came from
  [`stats::fitted()`](https://rdrr.io/r/stats/fitted.values.html), which
  returns one value per row the missingness model *kept* – so whenever a
  predictor of that model was itself incomplete (including the
  treatment, used for the stabilization numerator), the probability
  vector was shorter than the data, R recycled it, and the weights
  landed on the wrong rows. Estimates and sandwich standard errors were
  wrong, with only a `longer object length is not a multiple` warning.
  Probabilities now come from `predict(type = "response")`, which
  returns one value per row. A complete case whose weight is undefined
  is now an error naming the incomplete predictor, and a
  `weight_formula` list naming a variable that is not a column is
  refused up front.

- **[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  re-imputed under a different model than the baseline.** The
  re-imputation replayed `method`, `predictorMatrix`, `visitSequence`,
  `where`, `blots` and `post`, but dropped `maxit`, `blocks`, `formulas`
  and `ignore`. Every rung therefore ran with mice’s default 5
  iterations, and the `delta = 0` rung reproduced the MAR analysis only
  when the baseline happened to use `maxit = 5`. The full specification
  is now replayed. A `mids` built with `maxit = 0` is refused: `post`
  only runs inside the sampler, so every rung would have been identical
  and the sensitivity curve silently flat.

- [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  composed the delta into the `post` expression with
  [`format()`](https://rdrr.io/r/base/format.html), whose
  7-significant-digit default silently truncated a delta such as
  `0.123456789`. It is now written at full precision.

- [`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  looked up the target’s imputation method in `mids$method`, which is
  keyed by **block**, not by variable. A univariate block with a
  non-default name was wrongly rejected as multivariate, and a genuinely
  multivariate block named after one of its members was wrongly
  accepted. Block membership is now tested directly.

- **[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  masked
  [`mice::pool()`](https://amices.org/mice/reference/pool.html).** The
  exported S7 generic had no method for anything but a missingmed fit,
  so after
  [`library(missingmed)`](https://github.com/Data-Wise/missingmed) the
  ordinary mice workflow `pool(with(imp, lm(...)))` failed with
  `Can't find method`. Non-missingmed objects are now forwarded to
  [`mice::pool()`](https://amices.org/mice/reference/pool.html). Calling
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  on unfitted data or an already-pooled result reports the right next
  step.

- The `mice` dependency floor is raised to `>= 3.18.0`, the release that
  introduced `mids$calltype`. Below it the re-imputation could not tell
  a `formulas` baseline from a `predictorMatrix` one and would silently
  replay the wrong specification. A baseline mixing the two is now
  refused rather than collapsed.

- `VignetteBuilder` declared only `knitr` while the vignettes use the
  `knitr::rmarkdown` engine, so `R CMD check` under
  `_R_CHECK_DEPENDS_ONLY_` (CRAN’s noSuggests pass) failed to rebuild
  them. `rmarkdown` is now declared.

- Raised the `RMediation` dependency floor to `>= 1.5.0`. That release
  replaced positional path-parameter resolution (which could silently
  assume `cov(a, b) = 0`) with strict name-based extraction.
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  already emits named estimates and a dimnamed vcov, so no user-visible
  behavior changes – the floor makes the requirement explicit, and a new
  regression test pins it.

## missingmed 0.2.0

Major release: the package is rewritten from S4 to **S7** and gains a
second estimator (IPW). It is now a thin orchestration layer — fitting
is delegated to [medfit](https://data-wise.github.io/medfit/) and
inference to [RMediation](https://data-wise.github.io/rmediation/).

### New S7 pipeline

Four verbs over three S7 classes:

    set_md_mediation()  ->  run()  ->  pool()  ->  infer()
       MDMediationData      MDMediationFit  MDMediationResult   CI / MBCO

- [`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
  — entry point; records the data + a medfit-style mediation spec
  (outcome/mediator formulas + treatment/mediator roles).
- [`run()`](https://data-wise.github.io/missingmed/reference/run.md) —
  fits each imputation via
  [`medfit::fit_mediation()`](https://data-wise.github.io/medfit/reference/fit_mediation.html),
  yielding a list of **named**
  [`medfit::MediationData`](https://data-wise.github.io/medfit/reference/MediationData.html).
- [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md) —
  Rubin’s-rules pooling of the named (estimates, vcov) into a single
  **named** pooled
  [`medfit::MediationData`](https://data-wise.github.io/medfit/reference/MediationData.html),
  valid input to
  [`RMediation::ci_mediation_data()`](https://data-wise.github.io/rmediation/reference/ci_mediation_data.html).
- `infer(type = c("mc", "mbco"))` — Monte-Carlo /
  distribution-of-the-product CI (`mc`), or **D4-stacked MBCO**
  likelihood-ratio test (`mbco`).
- [`per_imputation_list()`](https://data-wise.github.io/missingmed/reference/per_imputation_list.md)
  — exposes the per-imputation fits for MBCO (which does **not** commute
  with Rubin’s rules).

New S7 classes: `MDMediationData`, `MDMediationFit`,
`MDMediationResult`.

### Estimators

- **Multiple imputation (`method = "mi"`)** — the default; pools `m`
  imputed-data fits with Rubin’s rules.
- **Inverse-probability weighting (`method = "ipw"`)** — new. Reweights
  the complete cases by inverse missingness probability and fits once.
  Supports a joint complete-case weight model (default) or per-variable
  formulas, stabilized weights, quantile trimming, and HC sandwich SEs
  (`se_type = "sandwich"`).

### MBCO under multiple imputation

- `infer(type = "mbco")` implements **D4-stacked MBCO**, which respects
  the union-null geometry of `H0: ab = 0` (`a = 0` or `b = 0`) —
  exact-match parity with the research prototype. See
  [`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md).

### Documentation

- New vignettes: `missingmed` (getting started), `mbco-mi`, and
  `technical` (design, ecosystem contracts, and methodology).
- pkgdown site at <https://data-wise.github.io/missingmed/>.

### Deprecations

- The S4 API (`set_sem()`, `run_sem()`, `pool_sem()`, and the
  `SemImputedData` / `SemResults` / `PooledSEMResults` classes) is
  **deprecated** in favor of the S7 pipeline above. The shims emit a
  [`.Deprecated()`](https://rdrr.io/r/base/Deprecated.html) warning and
  will be removed in a future release.

### Dependencies

- New `Imports`: `S7`, `medfit` (\>= 0.3.1), `RMediation` (\>= 1.4.0).
  `medfit` and `RMediation` are available from the Data-Wise R-universe.

## missingmed 0.1.0

- Initial S4 implementation: SEM-based mediation across multiply imputed
  datasets (`mice` + `lavaan`/`OpenMx`) with Rubin’s-rules pooling.
