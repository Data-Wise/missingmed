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

## Publication gates

- Merge the release PR into `main` with a merge commit, then wait for the three
  hosted workflows on that commit.
- Tag it `v0.11.5`, publish the GitHub release, and verify Pages and the
  R-universe build. The CRAN hold remains.
