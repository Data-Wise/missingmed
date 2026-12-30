# missingmed 0.14.0 release checklist

The candidate is `dev` at `026ba35` on `release/0.14.0`. `dev` contains all of
`main`, so the merge has no conflicts. It is a minor release, because the MBCO test
gets a new argument:

- [PR #198](https://github.com/Data-Wise/missingmed/pull/198): `variance = "by_treatment"`
  for `mbco_d4()` and `infer(type = "mbco")`, one error variance per treatment group. The
  default does not change. See the
  [simulation results](specs/RESULTS-mbco-by-treatment-2026-12-29.txt).
- [PR #199](https://github.com/Data-Wise/missingmed/pull/199) and
  [PR #200](https://github.com/Data-Wise/missingmed/pull/200): the MBCO test for variables
  with a large mean, such as an uncentered year and its powers. The degrees of freedom
  could be too few, or one model could lose a term that the other kept, and the p-value was
  then wrong without a warning. The first candidate, `74878f7`, shipped only #199, which
  gave a new wrong p-value in one such case; two independent reviews found it, and #200
  replaced the approach.
- The test now stops when an offset or a term depends on other rows, such as a lag.

## Known limits

- With `variance = "by_treatment"` the test can reject too often if the variance also
  changes within a group or the errors are skewed, and it warns below 20 complete rows in
  a group.
- A covariate term with knots at quantiles, such as `splines::ns(C, 4)`, is computed again
  for the stacked data, which can change the p-value slightly. Give the knots to avoid it.
- For a `Gamma()` model the likelihood uses the dispersion estimate of `logLik()`, not the
  maximum likelihood one.
- There is no valid sensitivity analysis yet for a model with `X:M` when the mediator
  has missing values.

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do
not run on PRs to `main`, so the local gate runs on the exact release commit
and the hosted checks follow the merge.

## Publication

Published 2026-12-30 on GitHub. CRAN submission is on hold.

- [PR #201](https://github.com/Data-Wise/missingmed/pull/201) merged into `main`
  at `10035ac`. R CMD check (3,395 passes, three skips, zero failures), lint and
  pkgdown passed there.
- `v0.14.0` tags `10035ac`. The attached `missingmed_0.14.0.tar.gz` has SHA-256
  `8b46ef67421240876eab93ee1404061a1238b05978c09572477e6f05b0abe568`.
- Pages serves the 0.14.0 site.
- R-universe had not built 0.14.0 when this was written.
