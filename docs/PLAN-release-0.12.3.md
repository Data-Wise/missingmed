# missingmed 0.12.3 release checklist

The candidate is `dev` at `cd7423e` on `release/0.12.3`. `dev` contains all of
`main`, so the merge has no conflicts. It is a patch release with one bug fix:

- [PR #191](https://github.com/Data-Wise/missingmed/pull/191): `sensitivity_mnar()`
  stops on imputations joined with `mice::rbind()`. It imputes again from the
  settings of the first part only, so the results could be wrong without an error.
  See the [spec](specs/SPEC-sensitivity-joined-imputations-2026-12-27.md).

## Known limits

- `sensitivity_mnar()` does not recognize a joined object after `mice::mice.mids()`,
  or when it was the second argument of `mice::cbind()` or `mice::ibind()`.
- There is no valid sensitivity analysis yet for a model with `X:M` when the mediator
  has missing values.
- Two standard-error problems in medfit 0.28.0 and earlier, described in *Using
  missingmed with medfit*, are fixed on medfit's `dev` branch only.

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do
not run on PRs to `main`, so the local gate runs on the exact release commit
and the hosted checks follow the merge.
