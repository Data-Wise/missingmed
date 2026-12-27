# missingmed 0.12.2 release checklist

The candidate is `dev` at `b9af3ef` on `release/0.12.2`. `dev` contains all of
`main`, so the merge has no conflicts. It is a patch release: documentation and
one warning. No estimate, interval or test changes. It ships:

- [PR #188](https://github.com/Data-Wise/missingmed/pull/188): `infer(type = "mc")` hides RMediation's copy of the
  link-scale warning, which RMediation gives from its next release.
- [PRs #181](https://github.com/Data-Wise/missingmed/pull/181) to [#187](https://github.com/Data-Wise/missingmed/pull/187): the corrected website, its menu and home
  page, three new pages (preparing the imputations, writing up the results, when
  something fails) and a shorter technical reference.
- [PR #179](https://github.com/Data-Wise/missingmed/pull/179): CI and the install instructions use medfit 0.28.0 and
  RMediation 1.12.2.
- [PR #178](https://github.com/Data-Wise/missingmed/pull/178) and [PR #180](https://github.com/Data-Wise/missingmed/pull/180): developer checks and status notes. No
  package code.
- On the release branch: corrected imputation advice for models with `X:M`, found by
  the release review.

## Known limits

`sensitivity_mnar()` imputes again without the split and without the treatment when the
imputations were made separately in each arm, so its results are wrong. The help page and two website pages warn about it; there is no
error yet.

Two more are in medfit 0.28.0 and earlier, are fixed on its `dev` branch, and are
described in *Using missingmed with medfit*:

- `tidy()` on a pooled result with `X:M` and covariates gives wrong standard
  errors for the direct effect, the total effect and `int_ref` (found with medfit issue
  [#820](https://github.com/Data-Wise/medfit/issues/820)).
- `yreg = "loglinear"` in `regmedint` returns model-based standard errors, not
  robust ones ([medfit issue #819](https://github.com/Data-Wise/medfit/issues/819)).

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do
not run on PRs to `main`, so the local gate runs on the exact release commit
and the hosted checks follow the merge.

## Publication

Published 2026-12-27 on GitHub. CRAN submission is on hold.

- [PR #189](https://github.com/Data-Wise/missingmed/pull/189) merged into `main`
  at `f1a9b08`. R CMD check (3,015 passes, two skips, zero failures), lint and
  pkgdown passed there.
- `v0.12.2` tags `f1a9b08`. The attached `missingmed_0.12.2.tar.gz` has SHA-256
  `b618e4cb7a868fbed54b59dea547ac4752b31fe97dfbcd1fd16fe57e7e2d4c3a`.
- Pages serves the 0.12.2 site.
- R-universe had not built 0.12.2 when this was written.
