# missingmed 0.11.4 release checklist

The candidate is `dev` at `3c88ea7` on `release/0.11.4`. `dev` contains all of
`main`, so the merge has no conflicts. It ships:

- [PR #148](https://github.com/Data-Wise/missingmed/pull/148):
  `engine = "regmedint"` stops for models that medfit before 0.27.0 silently
  replaced with another one (Data-Wise/medfit#793).
- [PR #150](https://github.com/Data-Wise/missingmed/pull/150): the Yazd site
  design and the new logo.
- [PR #151](https://github.com/Data-Wise/missingmed/pull/151): the article
  *Using missingmed with medfit*, and content and badge updates.
- [PR #152](https://github.com/Data-Wise/missingmed/pull/152): medfit 0.27.0 in
  CI and the install instructions. The declared minimum stays 0.14.0.

## Known limit

With medfit before 0.27.0, `engine = "glm"` gives a wrong direct effect, total
effect and proportion mediated for a model with `X:M` and an `offset()` in the
mediator model (Data-Wise/medfit#794). missingmed does not check for it. The
article says so.

## Verification

Check counts and the review outcome are in the release PR. Hosted workflows do
not run on PRs to `main`, so the local gate runs on the exact release commit
and the hosted checks follow the merge.

## Publication

Completed 2026-12-26. GitHub and Pages were published on 2026-12-25.

- [PR #154](https://github.com/Data-Wise/missingmed/pull/154) merged into `main`
  at `da9d3a5`. R CMD check (2,898 passes, 12 skips, zero failures), lint and
  pkgdown passed there.
- `v0.11.4` tags `da9d3a5`. The attached `missingmed_0.11.4.tar.gz` has SHA-256
  `d7fc99d5c0543d810649a75fa758364076de7087236d05e428ef098036cea122`.
- Pages serves the 0.11.4 site, and the README link to the medfit article
  returns 200.
- R-universe published 0.11.4 from `da9d3a5` on 2026-12-26 at 05:00 UTC. All nine
  targets reported OK in the
  [build](https://github.com/r-universe/data-wise/actions/runs/51898978229). The
  CRAN hold remains.
