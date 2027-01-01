# missingmed 0.14.1 release checklist

The candidate is `dev` at `1d67690` on `release/0.14.1`. `dev` contains all of `main`, so
the merge has no conflicts. It is a patch release, because it fixes results and adds no
arguments:

- [PR #204](https://github.com/Data-Wise/missingmed/pull/204),
  [PR #205](https://github.com/Data-Wise/missingmed/pull/205) and
  [PR #206](https://github.com/Data-Wise/missingmed/pull/206): `pool()` gives the right
  standard errors of `int_ref`, `nde` and the total effect for a model with `X:M` and a
  covariate far from 0 with its square, such as a raw day number. Before, rounding could make
  them wrong without a warning, with `method = "mi"` and `"ipw"` and any medfit version.
- [PR #203](https://github.com/Data-Wise/missingmed/pull/203): CI and the install
  instructions use medfit 0.31.0 and RMediation 1.13.0. The minimums stay 0.19.0 and 1.12.0.

## Known limits

- With `method = "ipw"`, `se_type = "sandwich"` and medfit before 0.30.0, the covariance
  matrix that medfit gives can itself be wrong for such a covariate. The three standard
  errors are then often `NA`, with a warning. Those of `a`, `b` and `c_prime` can be wrong
  without one, and so can, in a few fits, those of the three effects. Update medfit.
- For `engine = "lavaan"` with a raw year and its square the three standard errors are often
  `NA`, also in some models where 0.14.0 was right. With a raw day number the model often
  does not converge. Center the covariate.

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do not run on
PRs to `main`, so the local gate runs on the exact release commit and the hosted checks
follow the merge.

## Publication

Published 2027-01-01 on GitHub. CRAN submission is on hold.

- [PR #207](https://github.com/Data-Wise/missingmed/pull/207) merged into `main`
  at `58b3069`. R CMD check (3,443 passes, three skips, zero failures), lint and
  pkgdown passed there.
- Pages serves the 0.14.1 site. R-universe had not built 0.14.1 when this was written.
- `v0.14.1` tags `58b3069`. The attached `missingmed_0.14.1.tar.gz` has SHA-256
  `f73948542f27899bb342d015603eea5ad0f5d5c1f4e8ebf9e502615540aaac03`.
