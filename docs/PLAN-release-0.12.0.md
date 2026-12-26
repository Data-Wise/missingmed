# missingmed 0.12.0 release checklist

The candidate is `dev` at `90436b4` on `release/0.12.0`. `dev` contains all of
`main`, so the merge has no conflicts. It is a minor release, not a patch,
because default results change. It ships:

- [PR #169](https://github.com/Data-Wise/missingmed/pull/169): the Monte Carlo
  interval draws each path from a t distribution with Rubin's degrees of freedom
  ([issue #160](https://github.com/Data-Wise/missingmed/issues/160)).
  `draws = "normal"` returns the earlier interval. RMediation 1.12.0 or later is
  required.
- [PR #164](https://github.com/Data-Wise/missingmed/pull/164): formulas render on
  the website, and the examples use 20 imputations.
- The simulation plan, code and results behind the change (PRs #165 to #168). No
  package code.

## Known limits

- t draws find real effects less often in small samples, and at 20 imputations
  the gain in the error rate is small. `?infer` gives the numbers.
- Latent mediators with a strong correlation between the two paths were not
  simulated.
- RMediation 1.12.0 is not on CRAN.

## Before publishing

- [ ] R-universe serves RMediation 1.12.0. It still had 1.11.3 on 2026-12-26.
      Until then the R-universe build of missingmed 0.12.0 would fail.
- [ ] The author of the Missing Effect manuscript knows that the default interval
      changes.

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do
not run on PRs to `main`, so the local gate runs on the exact release commit
and the hosted checks follow the merge.

## Publication

Not published yet. GitHub release only: CRAN submission is on hold.
