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
- Latent mediators, and IPW with an `X:M` term, were not simulated.
- RMediation 1.12.0 is not on CRAN.

## Before publishing

- [x] R-universe serves RMediation 1.12.0 (confirmed 2026-12-26, before the
      merge).
- [x] The author of the Missing Effect manuscript knows that the default interval
      changes (told 2026-12-26, after the merge).

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do
not run on PRs to `main`, so the local gate runs on the exact release commit
and the hosted checks follow the merge.

## Publication

Published 2026-12-26 on GitHub. CRAN submission is on hold.

- [PR #170](https://github.com/Data-Wise/missingmed/pull/170) merged into `main`
  at `d377a66`. R CMD check (2,983 passes, 12 skips, zero failures), lint and
  pkgdown passed there.
- `v0.12.0` tags `d377a66`. The attached `missingmed_0.12.0.tar.gz` has SHA-256
  `718740d97fd051eb2f9fdd5a7c8c1a08fb09a8cb9ea90fa862509769088e81b5`.
- Pages serves the 0.12.0 site.
- R-universe had not built 0.12.0 when this was written.
