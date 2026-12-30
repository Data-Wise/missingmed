# missingmed 0.13.0 release checklist

The candidate is `dev` at `19e03e0` on `release/0.13.0`. `dev` contains all of
`main`, so the merge has no conflicts. It is a minor release, because the table from
`pool()` changes for models with a treatment-by-mediator interaction:

- [PR #194](https://github.com/Data-Wise/missingmed/pull/194): right standard errors for
  `nde`, `te` and `int_ref` of a pooled `X:M` model; the seven effects are rows of the
  `pool()` table; no p-value or interval for `int_med`, `pie` and `nie`, also with
  `engine = "regmedint"`. See the
  [spec](specs/SPEC-pooled-reference-mean-2026-12-27.md).
- CI and the install instructions use medfit 0.29.0. The minimum stays 0.19.0.

## Known limits

- The standard errors take the covariate means of each completed dataset as known, as
  medfit does by default.
- There is no interval for `int_med`: `infer()` covers `nie` and `pie` only.
- There is no valid sensitivity analysis yet for a model with `X:M` when the mediator
  has missing values.

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do
not run on PRs to `main`, so the local gate runs on the exact release commit
and the hosted checks follow the merge.

## Publication

Published 2026-12-27 on GitHub. CRAN submission is on hold.

- [PR #195](https://github.com/Data-Wise/missingmed/pull/195) merged into `main`
  at `c7507f5`. R CMD check (3,148 passes, three skips, zero failures), lint and
  pkgdown passed there.
- `v0.13.0` tags `c7507f5`. The attached `missingmed_0.13.0.tar.gz` has SHA-256
  `12a94b60fc95abbe69c09c32ec429b62f172f1f2de8baca804cf31fc64a71652`.
- Pages serves the 0.13.0 site.
- R-universe had not built 0.13.0 when this was written.
