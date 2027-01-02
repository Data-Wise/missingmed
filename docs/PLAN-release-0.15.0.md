# Plan: release 0.15.0

Spec: [SPEC-release-0.15.0-2027-01-01.md](specs/SPEC-release-0.15.0-2027-01-01.md).

- [x] Spec questioned and reviewed by Codex and Gemini
- [x] A merged into `dev` (#209)
- [x] B merged into `dev` (#210)
- [x] C merged into `dev` (#211)
- [x] `release/0.15.0`: version, NEWS, `.STATUS`, `CLAUDE.md`, roadmap (README names no version)
- [x] Release checks: `make ci`; the suite with medfit 0.19.0, 0.29.0 and 0.31.0; review of the exact commit
- [x] Merged into `main`, checks passed there, tag `v0.15.0`, GitHub release with the source archive
- [x] `main` merged back into `dev`, version 0.15.0.9000

## What ships

It is a minor release, because it adds an argument and accepts new data.

- [PR #209](https://github.com/Data-Wise/missingmed/pull/209): `infer(type = "mbco")`, `mbco_d4()` with
  `model` and `sensitivity_mnar(type = "mbco")` warn if robust standard errors were requested, because
  the test does not use them. The result is the same.
- [PR #210](https://github.com/Data-Wise/missingmed/pull/210): `infer(type = "mc", effect = "int_med")`
  gives an interval for the mediated interaction, `a * theta3`.
- [PR #211](https://github.com/Data-Wise/missingmed/pull/211): with `engine = "glm"` the mediator can be a
  factor with two levels, and with `"glm"` or `"regmedint"` it can be logical. Mediators that cannot
  be fitted stop with what to do.
- [PR #213](https://github.com/Data-Wise/missingmed/pull/213): the findings of the release review. It also
  corrects what the articles say about `a * b` for a binary mediator.

Numeric mediators keep their results, and so do existing calls to `infer()`, with one exception: the
MBCO test stops for a saved fit of a logical mediator if its imputations now give other values, and asks
to run the fit again. The minimum versions of medfit and RMediation do not change.

## Known limits

These were there before this release and are not changed by it:

- `sensitivity_mnar()` with a target in two imputation blocks of `mice`: for a binary target imputed with
  `logreg`, and for any `ums`, the second block overwrites the shifted values, so every delta gives the
  same result.
- An `engine` given with a name, such as `c(x = "glm")`, skips some checks. With `"regmedint"` the
  interval and the MBCO test can then be wrong.
- The MBCO test can use other rows than `run()` if a variable of the model still has missing values.
- The MBCO test of a 0/1 mediator with fractional imputations, such as 0.4, in a binomial model is not
  valid. Impute it with `logreg`.
- For a factor outcome or covariate whose levels are not in alphabetical order, `mice` may apply delta to
  the first level. Check that `msp` rises with delta.
- The warning about robust standard errors does not recognize a quoted `se_type` in `fit_args`.

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do not run on
PRs to `main`, so the local gate runs on the exact release commit and the hosted checks
follow the merge.

## Publication

Published 2027-01-01 on GitHub. CRAN submission is on hold.

- [PR #212](https://github.com/Data-Wise/missingmed/pull/212) merged into `main`
  at `10414e1`. R CMD check (3,804 passes, three skips, zero failures), lint and
  pkgdown passed there.
- Pages serves the 0.15.0 site. R-universe had not built 0.15.0 when this was written.
- `v0.15.0` tags `10414e1`. The attached `missingmed_0.15.0.tar.gz` has SHA-256
  `a105331b16e7633edeaba7b626d2cb80bf35f679fe1a696c3226e36bbadd71cd`.
