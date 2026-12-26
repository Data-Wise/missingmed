# missingmed 0.11.3 release checklist

The candidate merges `dev` at `9d9a892` into `main` at `44761bb` on
`release/0.11.3`. It ships:

- [PR #144](https://github.com/Data-Wise/missingmed/pull/144) (#142):
  `mbco_d4()` stops when the full and constrained models would use different
  rows.
- [PR #145](https://github.com/Data-Wise/missingmed/pull/145) (#143):
  `infer(type = "mbco")` stops when `run()` fitted a model that the test would
  not refit.
- [PR #141](https://github.com/Data-Wise/missingmed/pull/141): `pool()` clears
  medfit's fit record on the pooled object.
- [PR #139](https://github.com/Data-Wise/missingmed/pull/139) (#104, #109):
  SEM MBCO warnings keep medfit's classes. It was already on `main`.

Some analyses that returned an MBCO p-value now stop with an error.

## Open decision

Item 3 of #143 is not part of this release: whether `run()` should keep
allowing `X:M` with `yreg = "logistic"` for `engine = "regmedint"`.

## Verification

- `dev` at `9d9a892` has the same tree as the merge result checked before
  PR #145 was merged. Hosted R CMD check passed on both PR heads (2,787 and
  2,809 test passes, zero failures or test warnings).
- An independent adversarial review of both fixes found one blocker and
  several smaller defects. PR #145 fixes them, with a test for each.
- Local check counts for this candidate are in the release PR.

## Remaining publication gates

- Merge the release PR into `main` with a merge commit, then verify the
  hosted workflows on the resulting SHA.
- Tag that commit `v0.11.3`, publish the GitHub release, and verify Pages and
  the R-universe build. The CRAN hold remains.
