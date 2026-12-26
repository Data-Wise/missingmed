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

## Publication gates

- Merge the release PR into `main` with a merge commit, then wait for the three
  hosted workflows on that commit.
- Tag it `v0.11.4`, publish the GitHub release, and verify Pages (including the
  README link to the new article) and the R-universe build. The CRAN hold
  remains.
