# Plan: move the missingmed site to the Yazd standard

Status: approved by the owner on 2026-12-25, including publishing the missingmed
mark. 0.11.3, which PR 1 waited for, was released on 2026-12-25. All three PRs are
merged; decision 2 is not done. A review on 2026-12-26 found gaps, listed under
"Review" below.

The standard is `yazd-standard v1`, owned by rforge
(`docs/guides/site-standard.md` in that repo). This plan adopts it. It does not
restate its rules or copy its checks.

## Where the repo stood before PR 1

Audited at `a553aef` (the 0.11.3 release candidate) on a scratch copy.

| Area | Result |
|---|---|
| Site standard (`/rforge:docs:check --standard`) | 1 error, 5 warnings in the printed report |
| Harness (`/rforge:harness:review`) | `status=none`: no harness exists |
| Reference sites | medfit and probmed `dev` also fail the stylesheet check: their copies have no standard markers. Copy from rforge, not from them |
| Artwork | A finished "Inside" mark for missingmed exists in the owner's local Yazd-Series files (`Inside/SVG/missingmed.svg`), not in any pushed repo found |

Findings from the standard check:

| Severity | Finding |
|---|---|
| error | `pkgdown/extra.scss` is missing |
| warn | no `light-switch: true` |
| warn | `navbar.structure.right` drops the light/dark switch |
| warn | Inter, Montserrat and Fira Code are not loaded |
| warn | no brand mark in `pkgdown/brand/` |
| warn | the `check.yml` badge is not pinned to `main` |

### What the prototype showed

The standard was applied to the scratch copy, and the home page, two reference
pages and two articles were built. The error and all the warnings except the
badge one cleared. The home page was viewed in light, dark and phone width
(375 px, no sideways scrolling), and the two articles in dark mode. Two defects
appeared that the standard check does not catch:

1. **Bold text looks faint.** `{google: Inter}` loads only weight 400, so the
   browser imitates bold. Asking for 400, 600 and 700 fixes it and still passes
   the check.
2. **Diagram labels are unreadable in dark mode** in
   `articles/classes_methods.qmd` (Mermaid edge labels, light text on light
   gray).

## Steps

Start after 0.11.3 is released. Each PR goes to `dev`. The public site changes
only at the next push to `main`, because `pkgdown.yaml` deploys only from `main`
or a release.

When the plan was written, `dev` lacked 49 commits from `main` (merged back in
PR #149). The files PR 1 edits are the same on both,
so PR 1 does not depend on them. `README.md` and the workflow files differ, so merge `main` back into
`dev` before PR 2.

### PR 1: theme and artwork

Status: merged into `dev` in PR #150, 2026-12-25; released in 0.11.4. The contrast check also
found colored R output and a figure in `technical.Rmd` that were hard to read,
and long equations that widened two pages on phones. All are fixed there.

One PR, so the new theme never ships with the old logo and CI runs once.

| File | Change |
|---|---|
| `.rforge.yaml` | new: `site.profile: mediationverse` |
| `.Rbuildignore` | add `^\.rforge\.yaml$`, as medfit does |
| `pkgdown/extra.scss` | copy rforge's bundled file unchanged |
| `_pkgdown.yml` | `light-switch: true`; add `lightswitch` to the right navbar; the three fonts, Inter and Montserrat with `wght: [400, 600, 700]`; `primary: "#0054AD"`, as medfit and probmed use |
| `pkgdown/extra.scss`, `package-local` block, or the diagram's own theme | readable Mermaid labels in dark mode |
| `pkgdown/brand/missingmed.svg`, `README.md` there | the Inside mark with `viewBox="-30 0 460 460"`, plus the export recipe |
| `man/figures/logo.png`, `pkgdown/favicon/*` | exported from the mark; the favicon leaves out the lettering |
| `data-raw/logo.R` | delete: it would regenerate the old logo over the new one |

Done when:

- `/rforge:docs:check --standard --fail-on error` exits 0, and the only
  remaining `standard-*` finding is `standard-badge`.
- The full site builds, and the home page, one reference page, `refcard` and
  `classes_methods` are readable in light and dark and at 375 px.
- Text contrast on those pages is measured and meets 4.5:1. The prototype did
  not measure it.

### PR 2: medfit integration and content updates

Status: merged into `dev` in PR #151, 2026-12-25; released in 0.11.4. The version
change in decision 7 followed in PR #152, also in 0.11.4. The article was run with 0.20.0 and 0.27.0. That
testing corrected the tables below and added one case to the version table: a
mediator-model offset with `X:M` (medfit #794).

Before this PR, the site named medfit in most articles, but no page showed how to
use the two packages together, and medfit's site never mentioned missingmed.

**New article: `vignettes/articles/medfit-integration.Rmd`, "Using missingmed
with medfit"**, in the Guides group. Its sections:

1. **Which package does what.** medfit fits one complete dataset. missingmed
   runs medfit on every imputation, or on weighted complete cases, and pools.
   RMediation gives the interval.
2. **Same formulas, with and without missing data.** One example fitted with
   `medfit::fit_mediation()` on complete cases and with missingmed on the
   imputed data. Show how the arguments map (`formula_y`, `formula_m`,
   `family_*`, `engine`; everything else through `fit_args`).
3. **Use medfit functions on missingmed results.** `result@pooled` and each fit
   in `per_imputation_list(fit)$per_imputation` are medfit objects. The table
   below lists what works.
4. **What not to take from the pooled object.** See the second table.
5. **Which medfit version you need.** The third table.
6. **Imputation or FIML?** medfit has its own missing-data option for SEMs, a
   limited FIML that its README calls "not statistically admitted". Say when to
   use each and link to medfit's page.

Tested for this plan with medfit 0.21.3.9000 and 0.27.0, with identical output:

| medfit function | Pooled result | One imputation |
|---|---|---|
| `nie()`, `nde()`, `te()`, `pm()`, `paths()` | works | works |
| `quick()` | works without `X:M`; stops with it | same |
| `coef()`, `vcov()`, `nobs()`, `tidy()`, `glance()` | works | works |
| `decompose()` | works with `X:M`; stops without it | same |

| Do not use on a pooled result | Use instead | Why |
|---|---|---|
| `confint()` or `tidy(conf_int = TRUE)` for a path | the table from `pool()` with `conf_int = TRUE` | medfit uses a normal interval and ignores Rubin's degrees of freedom |
| `tidy(conf_int = TRUE)` for the indirect effect | `infer(type = "mc")` | the Monte Carlo interval is the supported one |
| medfit's likelihood-ratio tests | `infer(fit, type = "mbco")` | MBCO does not commute with Rubin's rules |
| the nonparametric bootstrap | `infer(type = "mc")` | the pooled object holds no data |

| medfit | What it means for missingmed |
|---|---|
| 0.14.0 | minimum |
| 0.19.0 | keeps a null likelihood after a supported covariance failure |
| **0.27.0** | **needed for correct `engine = "regmedint"` results** with an offset, no intercept, a transformed response or a noncanonical link; older versions silently fit another model |
| **0.27.0** | **needed for `engine = "glm"`** with `X:M` and an offset in the mediator model; older versions give a wrong direct effect, total effect and proportion mediated (medfit #794) |

The interval difference can change a conclusion. In the test example (three
imputations), the 95% interval for the pooled a path was 0.08 to 0.82 from
`confint()` and -0.02 to 0.92 from `pool()`.

The affected regmedint models are the ones listed in medfit's 0.27.0 NEWS (#793).
The offset case was reproduced here. With an offset in the outcome model and a true
b of 0.4, regmedint gave b = 1.519 on medfit 0.21.3.9000, while the `glm` engine
gave 0.335. On 0.27.0 the regmedint call stops with an error.

**Updates to existing pages**

| Page | Change |
|---|---|
| `README.md` | shorten the SEM bullet and move its version details to the new article; turn the Ecosystem line into links; update the medfit version in the install command (decision 7) |
| `articles/refcard`, `articles/supported-models` | done in PR #148: the `regmedint` rows list what it cannot fit |
| `vignettes/worked-analysis.Rmd`, Part 2 | "New since missingmed 0.5.0" describes old versions; keep the examples and drop the comparisons with 0.5.0 |
| `vignettes/missingmed.Rmd`, `articles/reading-results` | after pooling, one line on `nie()` and `pm()`, with a link to the new article |
| `articles/faq` | two questions: "Can I use medfit functions on the result?" and "Which medfit version do I need?" |
| `_pkgdown.yml` | list the new article |

**Badges.** Run `/rforge:badges --sync`, review the diff, then apply it. It pins
the badge and arranges the two rows, but never adds a missing badge. Add the
matching badges to the pkgdown sidebar.

Done when:

- The article's code runs when the site builds, with `stopifnot()` on the facts
  in its tables, as `vignettes/technical.Rmd` already does. The build stays the
  only gate for it.
- `/rforge:badges` reports no `branch`, `layout` or `sidebar` finding.

An example-first home page like medfit's stays out of this PR (decision 2).

### PR 3: agent harness

Status: merged into `dev` in PR #153, 2026-12-25, after 0.11.4. `.gitignore` now tracks
`.claude/agents/` and `.claude/skills/`. `AGENTS.md` stays untracked, because Codex
regenerates it from `CLAUDE.md`.

Separate from the site work, because it adds 13 files for coding agents,
edits 4 existing ones, and changes nothing readers see.

- Dry run first: `/rforge:harness:setup --new --profile stats`. The `stats`
  profile adds an oracle check, which fits the MBCO and pooling code.
- In the `harness:` block, point its commands at the existing `make ci`. Do not
  add another check script.
- Fill in the risk-tier and oracle-check files by hand.

Done when `/rforge:harness:review --expect stats --fail-on warn` exits 0. In a
fresh clone or worktree it exits 1 until `/rforge:harness:setup --write` recreates
the untracked `AGENTS.md`.

## Gates: one owner each

No new script, hook or workflow is needed.

| What it protects | Owner | Runs | Yazd change |
|---|---|---|---|
| Package correctness | `R CMD check` | `make ci`; CI on PRs to `dev` and pushes | none |
| Code style | lintr | `make ci`; CI on pushes | none |
| Every export is in the site index | `pkgdown::check_pkgdown()` | `make ci` | none |
| The site builds and deploys | `pkgdown.yaml` | CI | also runs the new article's code |
| Yazd identity | `/rforge:docs:check --standard` | by hand, for PRs that touch `_pkgdown.yml`, `pkgdown/`, `README.md` or `man/figures/`, and before a release | **new use of an existing tool** |
| Badges | `/rforge:badges` | the same check already reports them | none |
| Agent files | `/rforge:harness:review` | by hand, when those files change | after PR 3 |
| The minimum medfit version (0.19.0) | the full test suite, run with it | by hand, before each release; CI tests only 0.28.0 | none |
| Repeated or unneeded checks | `/devops-audit` | when the owner asks | none |

The standard check stays out of `make ci` and GitHub Actions. It needs rforge,
Python 3.10+ and PyYAML, which this repo does not otherwise use. A copy here
would drift from rforge.

### Overlap that already exists

These come from the `/devops-audit` fact script. They are inputs for that audit,
not part of this plan, and none is proven safe to cut.

- **Same files checked twice after a merge.** The 15 latest merged PRs had
  identical files before and after merging. R CMD check (about 5.5 minutes) and
  pkgdown (about 3.3) then ran again on the push to `dev` or `main`.
- **pkgdown runs twice at a release**, on the push to `main` and on the release
  event, for the same commit (two of two recorded releases).
- **The same R CMD check runs locally and in CI** before a merge to `dev`. They
  differ in system and package versions, so this is not a pure repeat.
- **A gap:** PRs into `main` start no CI, and `main` requires no checks. A
  release PR is first tested on GitHub after it is merged.
- **Outdated text (fixed in PR 3):** `CLAUDE.md` said the workflows do not run on
  pull requests. The package check and site build do, for PRs to `dev`.

## Decisions

The owner approved the plan with the recommendations below on 2026-12-25, and
asked for decisions 4 and 5 to be carried out on 2026-12-26. The GitHub settings
are for the owner to change.

1. **Publish the missingmed mark?** Recommended: yes. rforge's spec records the
   Inside treatment as approved (D24), and PR 1 would be its first publication
   for this package.
2. **Rewrite the home page?** Recommended: later, as its own change. The
   standard does not check for it. Done as step 2
   of [the website content plan](PLAN-website-content-2026-12-26.md).
3. **Add the harness now?** Recommended: after the site PRs, with profile
   `stats`.
4. **The old development site.** Done 2026-12-26: `/dev/`, which served 0.9.0.9000,
   was removed from `gh-pages` in `9288b42`. Do not add medfit's Release/Dev
   switch unless `dev` is deployed again.
5. **PR #116.** Done 2026-12-26: closed without merging. Its text fixes were
   already on `main`, and PR 1 replaced its favicons.
6. **GitHub repo page.** Done 2026-12-26: the description, website link and six
   more topics were filled in at the owner's request.

The items below were added after that approval and are open unless marked done.

7. **Which medfit version to test and recommend.** Decided 2026-12-25: CI and the
   README move from 0.20.0 to 0.27.0, and 0.14.0 stays the minimum. missingmed's
   full test suite passes on 0.27.0 (2,963 checks, none failed or skipped).
   Later changes, both 2026-12-26: 0.19.0 is the minimum (PR #173), and CI and the
   README use 0.28.0 (PR #179).
8. **Guard the medfit problems in code?** Done for `regmedint` in PR #148, and
   for the `glm` offset case (medfit #794) after 0.11.4. With medfit older than
   0.27.0, missingmed stops for the affected models.
9. **A link back from medfit.** Done 2026-12-26: medfit's missing-data article
   links to missingmed (Data-Wise/medfit#813, merged into medfit's `dev`). The
   link is on medfit's development site and reaches its release site at medfit's
   next release.

## Review, 2026-12-26

- **Unguarded `glm` case.** Decision 8 covered only `regmedint`. With medfit
  0.14.0 and 0.21.3.9000, a model with `X:M` and an offset in the mediator model
  gave a direct effect of 0.254 where the true value was 1.0; 0.27.0 gave 0.972.
  Fixed with decision 8.
- **The Monte Carlo interval ignores Rubin's degrees of freedom**, as
  `confint()` does. In a pilot (1,000 datasets, n = 100, half of the mediator
  missing) the 95% interval covered the true value in 91.7% of datasets with 3
  imputations, 93.7% with 5 and 94.2% with 20. The help and the article now say
  so. A change of method is a separate issue.
- **Minimum version.** The full suite passed on medfit 0.14.0: 2,656 passed, 0
  failed, 39 skipped.
- **Raw formulas in the help.** 23 formulas on the pages for `infer()`,
  `mbco_d4()`, `pool()` and `MbcoMIResult` showed as LaTeX code, also before the
  redesign. Fixed with `math-rendering: mathjax` in `_pkgdown.yml`, as in medfit.
- **Too few imputations in the examples.** The help says to use at least 20, but
  the main examples used 10. They now use 20, and short demos that use fewer say
  why. A repeat of the coverage pilot with new seeds gave 91.4%, 93.8% and 94.3%
  with 3, 5 and 20 imputations, and 94.6% with no missing data.
- **Firefox.** The home page, one article and one help page of the live site look
  right at desktop and phone width.
- **Repo page.** After decision 6, the owner expanded the description and added
  five topics (11 in total).
- **Never tested:** Safari, and a real task run through the agent harness.

## Risks

These were written before PR 1.

- The theme changes every page. Only a few were viewed, so PR 1 needs a full
  build and a wider look.
- rforge may release a newer bundle before PR 1. Copy the current one and note
  its version in the PR.
- The README logo becomes square (it was 600 x 690). Check its size on GitHub as
  well as on the site.
