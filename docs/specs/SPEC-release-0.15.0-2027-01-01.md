# Spec: missingmed 0.15.0

Status: questioned and reviewed by Codex and Gemini. Three independent changes, each its own pull request into `dev`.

| Id | Change | Depends on |
|---|---|---|
| `mbco-robust-se-warning` (A) | `infer(type = "mbco")` warns when robust standard errors were requested | - |
| `int-med-interval` (B) | Monte Carlo interval for `int_med` | - |
| `factor-mediator` (C) | a two-level factor mediator can be fitted | - |

Order: A, B, C. They share `R/infer.R` and the same help pages, so they are merged one after the other.

Decided by the author on 2027-01-01: the release holds A, B and C and nothing else. A warns and goes on, and the
result stays the same. Existing calls to `infer()` keep their results (B). Results for mediators coded 0/1 do not
change (C). The minimum versions of medfit and RMediation stay. CRAN submission stays on hold.

## A. MBCO and robust standard errors

**Today.** `fit_args = list(se_type = "sandwich")` gives robust standard errors in `run()`, `pool()` and the Monte Carlo
interval. `infer(type = "mbco")` ignores it without a message: same D4 and p-value as without it. For `engine = "lavaan"`
the same holds for `se = "robust.sem"` and the like, which the help page mentions in a list of ignored options.

**New.**
- A1. One warning of class `missingmed_mbco_robust_se_warning`: the test is a likelihood-ratio test, so it does not use
  standard errors. It assumes that the models are right, including a constant error variance in a normal model. It is
  raised on every qualifying call, and only after the test has succeeded, so a refused call does not raise it.
- A2. It is raised when the fit used robust standard errors. For `engine = "glm"`: `se_type = "sandwich"` in `fit_args` or
  `run(...)`, with the partial matching that medfit applies to the name and the value (`se = "sand"`, `s = "s"`). For
  lavaan: `se` is `"sandwich"` or starts with `robust`, in any case. medfit refuses an explicit request for `"regmedint"`.
  Not for other values, and not when none was given.
- A3. It always points to the Monte Carlo interval (`type = "mc"`). It names `variance = "by_treatment"` only for a glm
  model that passes the checks of that option, by calling them: a normal model, identity links, and a treatment with two
  values that are the same in the data and in every completed dataset. It says that the option allows a different variance
  in each group, but not one that changes within a group.
- A4. With `variance = "by_treatment"` there is no such warning if both models are normal. If one is not, the warning stays,
  without naming the option.
- A5. `mbco_d4(model = )` warns for the same values of `se` in its `fit_args`. `sensitivity_mnar(type = "mbco")` warns once for the
  whole sweep and does not name `variance`, which it does not have.
- A6. The returned `MbcoMIResult`, with all properties, is identical to the one without the request, also at each delta of a
  sweep.

Not covered: the `se_type` argument of `set_md_mediation()`. It is documented as an IPW argument, its default is
`"sandwich"`, and with `method = "mi"` `run()` does not use it either.

## B. Interval for `int_med`

**Today.** `pool()` reports `int_med` with a standard error, but no test or interval. `infer(treatment_level = 0)` gives the
interval for `pie` and `treatment_level = 1` the one for `nie`. `int_med = nie - pie = a * theta3` has none.

**New.** `infer(type = "mc", effect = c("indirect", "int_med"))`, for a fit and for a pooled result.
- B1. `"indirect"` is the default and changes nothing: same numbers, names and random stream as before.
- B2. `"int_med"` returns the same list (`CI`, `Estimate`, `SE`, `MC.Error`, `Estimand`), with `Estimand = "a * theta3"`.
  As for the indirect effect, `Estimate` and `SE` are RMediation's: the mean and SD of the product under normal draws. The
  mean is `a * theta3` plus the pooled covariance of the two, so it can differ from the `int_med` row of `pool()`, clearly so
  when that covariance is large.
- B3. Draws: normal scores with the correlation of the pooled covariance of `a` and `theta3`, turned into t variates with
  the df of their rows in the `pool()` table and scaled by their pooled standard errors. This is what the indirect effect
  uses now. `draws = "normal"` uses normal draws and no df. A path without variance is a constant.
- B4. `effect` comes after `...`, so it must be named.
- B5. It is an error without an `X:M` term (the effect is 0 by definition), with a `treatment_level` (the effect does not
  depend on it), and with `type = "mbco"`: that test is about the whole indirect effect, and a p-value next to a request
  for `int_med` would mislead. These checks come before any warning about ignored arguments or the link scale. An explicit
  `effect = "indirect"` is accepted everywhere.
- B6. Only `a` and `theta3` are read, so an NA in `b` does not matter. An NA in `a` or `theta3` is the usual error. (Most
  models with such a `b` already stop in `run()`.)
- B7. The few-imputations warning applies as before. So does the link-scale warning, with the same class and frequency, but it
  names `a * theta3`.
- B8. The help page says what is estimated: the mediated interaction for a one-unit increase in treatment. It does not
  depend on where a continuous treatment has its zero, if the intercepts and main effects are estimated
  freely, but it does depend on its unit (the square of the unit).

**Evidence needed.** All four numbers equal a direct call to `RMediation::ci()` on the two coefficients for both kinds of
draws, in a case where the df of `a`, `b`, `theta3` and `int_med` differ and are small, and the covariance is not 0. The
t interval also agrees with a numerical integration written in the test. A simulation of 95% t intervals (M missing at
random and imputed by group, 5 and 20 imputations, n = 100 and 300, at least 2,000 datasets per setting) gives coverage of
at least 93.5% in every setting: `a` 0, `theta3` 0, both 0, and neither 0.

Result, 2027-01-01 (`dev/sim-int-med-interval.R`, 2,000 datasets in each of 16 settings): coverage 94.5% to 100%. If the
effect is positive, most misses are intervals that end below it (up to 4.5%, against 2.5%), because the product is skewed.

## C. Two-level factor mediator

**Today.** With `mice`, a binary variable imputed by `logreg` is usually a factor. `run()` then stops with
`Must be element of set {'(Intercept)','X','Myes'}, but is 'M'`, because the coefficient has the level in its name.
A `TRUE`/`FALSE` mediator fails in the same way. With the default `family_m` a factor gives `NA/NaN/Inf in 'y'`.

**New.**
- C1. For `engine = "glm"` a mediator that is a two-level factor (also an ordered one), and for any engine but lavaan a
  logical one, is recoded to 0 for the
  first level or `FALSE` and 1 for the second or `TRUE`, as `glm()` reads a binary response. Missing values stay missing. This
  happens in every completed dataset that `run()` fits or `infer(type = "mbco")` refits, and in the complete cases that
  `method = "ipw"` fits. The stored data keep their type, so `sensitivity_mnar()` can still impute with `logreg`. The IPW
  weight models also see the original type, because a user's `weight_formula` may name a level.
- C2. Estimates, covariance, intervals and, where the test is defined, MBCO equal those of the same imputations coded 0/1 by
  hand, with the same coefficient names. In `sensitivity_mnar()` this holds at each delta for the imputations made there.
  With `method = "ipw"` it holds for the same weights.
- C3. A clear message, naming the column and what to do, stops: a character mediator; a factor without exactly two levels
  (`droplevels()` before imputing if some are unused) or with `NA` as a level; a factor with
  `engine = "regmedint"` or with an `X:M` term; and one whose `family_m` is not binomial or quasibinomial. The checks run in
  this order, in `set_md_mediation()` and again in `run()`, for objects built by hand.
- C7. `sensitivity_mnar()` refuses to shift a mediator that is an unordered factor if its levels are not in alphabetical
  order; an ordered one keeps its order in `mice`. `mice` sorts the levels of an
  unordered factor before it adds delta, except without predictors or with one missing value, so for levels such as
  `c("no", "maybe")` a positive delta could make the second level less likely. Found while testing C2. Other targets,
  such as a factor outcome, keep the existing behavior, now described in the help page.
- C8. A logical mediator is the same as 0/1 in every model that takes 0/1, also normal ones, an `X:M` term and `regmedint`:
  with mice before 3.20.0 it reached `run()` as 0/1 already.
- C4. The help page says which level counts as 1. Numeric mediators take the same path as before.
- C5. `engine = "lavaan"` and a direct call to `mbco_d4()` do not change.
- C6. The help page says that `a` and `b` are on the link scales of their own models (log odds for a logit link).

## Tests

`testthat`, in `tests/testthat/`, written before the code. Each change has a check against an independent result: A, the
same call without `se_type`; B, `RMediation::ci()` and the simulation; C, the same imputations recoded by hand, with signed
coefficients, a reversed level order, and an MBCO test without an intercept (with one, a missing recode would not show).
Each has a planted defect that the tests must catch. The suite passes with medfit 0.19.0 (the minimum), 0.29.0 and 0.31.0.

```r
devtools::test()                                     # all tests
LINTR_ERROR_ON_LINT=true Rscript -e 'pkgload::load_all(quiet = TRUE); print(lintr::lint_package())'
make ci                                              # R CMD check --as-cran, lintr, site index, planted defects
```

## Boundaries

- Always: tests first; NEWS, help pages and articles in the same pull request; Codex and Gemini review before the merge.
- Ask first: any change to an existing result or to a decision above.
- Never: a new dependency; a higher minimum version; a changed existing test to make it pass.

## Left for later

- Intervals for the other rows from `infer()`; `effect` in `sensitivity_mnar()`.
- Factor mediators for lavaan; mediators with three or more levels.
- A robust version of the MBCO test; MBCO for `method = "ipw"`.
- Whether `set_md_mediation(se_type = )` should say that it has no effect with `method = "mi"`.

## Literature check

Searched on 2027-01-01 (web and PubMed), only to check A to C.
- `INTmed` is the mediated interaction of [VanderWeele (2014)](https://pmc.ncbi.nlm.nih.gov/articles/PMC4220271).
- The MBCO test is a normal-theory likelihood-ratio test
  ([Tofighi 2020](https://www.frontiersin.org/articles/10.3389/fpsyg.2019.02989/full)). No version with sandwich
  standard errors was found, so a warning is what the package can offer now.
- No study of an interval for `INTmed` after multiple imputation was found, hence the simulation for B.

## Questions settled before coding

Codex and Gemini questioned the draft on 2027-01-01, independently. Each answer was checked in the code or by running it.

| Question | Answer and reason |
|---|---|
| Which estimate goes with the interval? The pooled product, the mean of the products, or RMediation's mean? | RMediation's, as for the indirect effect today (B2). A different rule for one effect would confuse. The help page says so |
| May `type = "mbco"` ignore `effect = "int_med"` with a warning? | No, it stops (B5). With `theta3 = 0` and `a`, `b` not 0 the test rejects although `int_med` is 0 |
| Do `run()` and MBCO see the same mediator? | Yes, both recode (C1). Without an intercept a factor can take two columns and 0/1 one |
| And the IPW weight models? | No, they keep the original type: `weight_formula = ~ I(M == "yes")` is valid |
| Which spellings of a robust request count? | Those the engine honors: `s = "s"` and lavaan's `"sandwich"` were tried and do change the standard errors |
| Is `variance = "by_treatment"` always good advice? | No. It can refuse, and it covers only differences between groups (A3) |
| Does `regmedint` with another contrast, or a logistic outcome, give another `int_med`? | medfit refuses contrasts other than 0 to 1. With `yreg = "logistic"` its `int_med` is the same product, and the link-scale warning applies |
| Which df belongs to `theta3`? | The one in the `theta3` row, equal to the `X:M` row, not the one in the `int_med` row |
| Can a reversed level order pass the tests? | Not if they compare signed coefficients: `a` and `b` both change sign, and their product does not. So the tests do |
| Can the simulation pass while the code is wrong? | Yes, as it has its own code. The comparison with `RMediation::ci()` and the integration cover the package |

Both then reviewed the answers and found gaps, all confirmed and now part of the text above: when `by_treatment` can run
(A3), mixed models (A4), the order of the checks (B5), the wording of the link-scale warning (B7), what makes a test able to
fail (B, C), and objects built by hand (C3).
