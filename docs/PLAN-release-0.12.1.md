# missingmed 0.12.1 release checklist

The candidate is `dev` at `ce195c2` on `release/0.12.1`. `dev` contains all of
`main`, so the merge has no conflicts. It is a patch release: two bug fixes and
a higher medfit minimum. It ships:

- [PR #172](https://github.com/Data-Wise/missingmed/pull/172): with
  `engine = "regmedint"` and an `X:M` term, a nonlinear outcome is treated as
  nonlinear, with the link-scale warning and the right degrees of freedom
  ([issue #143](https://github.com/Data-Wise/missingmed/issues/143)).
- [PR #173](https://github.com/Data-Wise/missingmed/pull/173): the MBCO test stops
  when a null model fits better than the full model, medfit 0.19.0 is the
  minimum, and the workarounds for older versions are gone. It fixes issues
  #101, #103, #105, #106, #108 and #110, which close when `main` gets it.
- [PR #174](https://github.com/Data-Wise/missingmed/pull/174): `regmedint` is a
  suggested package, so the package check runs its 12 tests.
- [PR #175](https://github.com/Data-Wise/missingmed/pull/175): a developer script.
  No package code.

## Known limits

- `yreg = "loglinear"` in `regmedint` returns model-based standard errors, not
  robust ones ([medfit issue #819](https://github.com/Data-Wise/medfit/issues/819)).
- RMediation 1.12.0 is not on CRAN.

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do
not run on PRs to `main`, so the local gate runs on the exact release commit
and the hosted checks follow the merge.
