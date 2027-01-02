# Plan: release 0.15.1

- [x] Documentation fixes merged into `dev` (#215)
- [x] Named `engine` fix and removal of old web pages merged into `dev` (#216)
- [x] `release/0.15.1`: version, NEWS, `.STATUS`, `CLAUDE.md`, roadmap (README names no version)
- [x] Release checks: `make ci`; the suite with medfit 0.19.0, 0.29.0 and 0.31.0; review of the exact commit
- [x] Merged into `main`, checks passed there, tag `v0.15.1`, GitHub release with the source archive
- [x] `main` merged back into `dev`, version 0.15.1.9000

## What ships

It is a patch release: a fix and documentation.

- [PR #215](https://github.com/Data-Wise/missingmed/pull/215): corrections from an audit of the help pages,
  the articles and the website.
- [PR #216](https://github.com/Data-Wise/missingmed/pull/216): an `engine` given with a name, such as
  `c(x = "regmedint")`, and named values in `engine_args` are treated like any other. Before, some results could be wrong; NEWS says which to
  run again. The website no longer serves pages of functions that were removed, and their addresses lead to
  the current ones.

Calls with plain values, without names, classes or other attributes, keep their results. The minimum versions of medfit and RMediation do
not change.

## Known limits

These were there before this release and are not changed by it:

- `sensitivity_mnar()` with a target in two imputation blocks of `mice`: for a binary target imputed with
  `logreg`, and for any `ums`, the second block overwrites the shifted values, so every delta gives the
  same result.
- The MBCO test can use other rows than `run()` if a variable of the model still has missing values.
- The MBCO test of a 0/1 mediator with fractional imputations, such as 0.4, in a binomial model is not
  valid. Impute it with `logreg`.
- For a factor outcome or covariate whose levels are not in alphabetical order, `mice` may apply delta to
  the first level. Check that `msp` rises with delta.
- The warning about robust standard errors does not recognize a quoted `se_type` in `fit_args`.
- With `method = "ipw"`, a `weight_formula` that removes the intercept, such as `~ 0 + X + C`, is fitted
  with one, and an `offset()` in it is ignored.
- With `engine = "lavaan"`, a variance with a label of your own, such as `M ~~ v*M`, gets a p-value, which
  is not valid because the null is on the boundary.
- The printed MBCO result always says `H0: a*b = 0`. With an `X:M` term, the null is that there is no
  indirect effect at any treatment level.
- With prior weights of zero, or a coefficient that cannot be estimated (`NA`), the degrees of freedom in
  the `pool()` table count all rows and all coefficients.
- With a `delta` for several targets, `summary()` of `sensitivity_mnar()` prints the shift of the first
  target only. `tidy()` has all of them.
- The warning about the link scale appears once per session, also if that call of `infer()` then stops.

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do not run on
PRs to `main`, so the local gate runs on the exact release commit and the hosted checks
follow the merge.

## Publication

Published 2027-01-02 on GitHub. CRAN submission is on hold.

- [PR #217](https://github.com/Data-Wise/missingmed/pull/217) merged into `main`
  at `3de4179`. R CMD check (3,911 passes, three skips, zero failures), lint and
  pkgdown passed there.
- `v0.15.1` tags `3de4179`. The attached `missingmed_0.15.1.tar.gz` has SHA-256
  `30a77bfefdbbcd41727510d7464559f5ad2d8f07f71361bb656ad997d6b426bc`.
