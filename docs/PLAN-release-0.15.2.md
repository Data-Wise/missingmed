# Plan: release 0.15.2

- [x] `weight_formula` fix merged into `dev` (#218)
- [x] Fixes of the known limits of 0.15.1 merged into `dev` (#219)
- [x] Pooled object without values of the first imputation merged into `dev` (#221)
- [x] `release/0.15.2`: version, NEWS, `.STATUS`, `CLAUDE.md`, roadmap (README names no version)
- [x] Release checks: `make ci`; the suite with medfit 0.19.0, 0.29.0 and 0.31.0; review of the exact commit
- [x] Merged into `main`, checks passed there, tag `v0.15.2`, GitHub release with the source archive
- [x] `main` merged back into `dev`, version 0.15.2.9000

## What ships

It is a patch release of fixes. NEWS says which results to check.

- [PR #218](https://github.com/Data-Wise/missingmed/pull/218): `weight_formula` is fitted as written. An
  `offset()` in it stops.
- [PR #219](https://github.com/Data-Wise/missingmed/pull/219): the known limits of 0.15.1, except the one
  about `weight_formula`. Some calls that could mislead now stop.
- [PR #221](https://github.com/Data-Wise/missingmed/pull/221): the pooled object no longer holds the
  residual variances, or the dispersion, of the first imputation.
  The degrees of freedom count the rows of each model, and `infer(type = "mbco")` stops if the fits use
  different rows.

The minimum versions of medfit and RMediation do not change.

## Known limits

These were there before this release and are not changed by it:

- `method = "ipw"`: a term of `weight_formula` that is computed from the data, such as `I(C - mean(C))`, can
  be computed on other rows when the probabilities are predicted than when the model is fitted. Compute
  such a variable before the call.
- The degrees of freedom take the number of rows from the first imputation. They can be off if a
  transformed term, such as `log(Z)`, is undefined in other rows in each imputation.
- `mbco_d4()` called directly does not check that a term such as `log(C)` is undefined in the same rows of
  each imputation. `infer(type = "mbco")` does.
- With a treatment-by-mediator interaction, the standard errors of the effects are `NA` if the outcome
  model has a covariate whose coefficient cannot be estimated. Leave it out.

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do not run on
PRs to `main`, so the local gate runs on the exact release commit and the hosted checks
follow the merge.

## Publication

Published 2027-01-02 on GitHub. CRAN submission is on hold.

- [PR #222](https://github.com/Data-Wise/missingmed/pull/222) merged into `main`
  at `8342a2a`. R CMD check (4,088 passes, 3 skips), lint and pkgdown passed there.
- `v0.15.2` tags `8342a2a`. The attached `missingmed_0.15.2.tar.gz` has SHA-256
  `91d90b81686406eaa71446962695ecebd45d7a5029f1cadb7c5095e969481ccf`.
