# missingmed 0.11.5 release checklist

The candidate is `dev` at `33dbafa` on `release/0.11.5`. `dev` contains all of
`main`, so the merge has no conflicts. It ships:

- [PR #161](https://github.com/Data-Wise/missingmed/pull/161): `engine = "glm"`
  stops for a model with `X:M` and an offset in the mediator model when medfit
  is older than 0.27.0, because those versions return a wrong direct effect,
  total effect and proportion mediated (Data-Wise/medfit#794). This closes the
  known limit of 0.11.4.
- [PR #153](https://github.com/Data-Wise/missingmed/pull/153): the agent harness
  and an IPW standard-error test. No package code.
- Release and plan records (PRs #156 to #159).

## Known limits

- `infer(type = "mc")` uses normal draws, not Rubin's degrees of freedom, so its
  interval can be too narrow with few imputations. `?infer` says so. The method
  is open in [issue #160](https://github.com/Data-Wise/missingmed/issues/160).
- A fit saved by 0.11.4 or earlier is not checked again by `pool()` or
  `infer()`.

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do
not run on PRs to `main`, so the local gate runs on the exact release commit
and the hosted checks follow the merge.

## Publication

Published 2026-12-26.

- [PR #162](https://github.com/Data-Wise/missingmed/pull/162) merged into `main`
  at `1c78053`. R CMD check (2,930 passes, 12 skips, zero failures), lint and
  pkgdown passed there.
- `v0.11.5` tags `1c78053`. The attached `missingmed_0.11.5.tar.gz` has SHA-256
  `1cd0b4632bac4a10fa4d7a00b164a1e0f74008faea8e57d8b6fe5806b625d451`.
- Pages serves the 0.11.5 site.
- R-universe had not built 0.11.5 when this was written. The CRAN hold remains.
