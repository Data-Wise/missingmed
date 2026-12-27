# Plan: new pages and a top menu for the website

Status: **approved by the owner on 2026-12-26 (second version).** Steps 1 and 2 are
done, and so are the first two pages of step 3 (Preparing the imputations, Writing up
the results). The corrections to the existing pages are merged (PR #181). This version
follows an adversarial review, summarized at the end; the menu and the order changed.

It follows two independent audits of all 16 articles, the home page and the function
index, one for accuracy and one from an applied reader's point of view, plus a
comparison with the medfit site. The Yazd site standard (see
[the earlier plan](PLAN-yazd-site-2026-12-25.md)) still applies and does not change.

## What is missing

| Reader | Where the site fails them today |
|---|---|
| Wants a first result | No page explains how to go from data with missing values to imputations they can defend |
| Has a result to write up | No reporting example, table or checklist anywhere |
| Got an error | Messages are split between the Reference card and the FAQ, and common ones are on neither |
| Must answer a reviewer | The advice on imputation models sits inside the page on the test; nothing covers checking the imputations |

The menu makes this worse: the top bar reaches 3 of the 16 articles, and the rest sit
behind "More articles...".

## Step 1. The menu, with the pages that exist

Keep pkgdown's own menu bar (Get started, Reference, Articles, Changelog) and regroup
the articles, so that the Articles menu shows them by task.

| Group in the Articles menu | Pages |
|---|---|
| (no heading) | Choosing an analysis · A worked analysis |
| **Set up the model** | Supported models · Inverse probability weighting · Structural equation models: the lavaan engine · Using missingmed with medfit |
| **Read and test the results** | Reading the pooled results · Testing an indirect effect · Sensitivity analysis |
| **Look something up** | Frequently asked questions · Cookbook · Reference card |
| "More articles..." | Technical reference · Classes and methods · Migrating from the S4 API |

The bar then reaches 13 of 16 articles, and no address changes. Only the `articles:`
block of `_pkgdown.yml` changes:

```yaml
articles:
- title: First steps
  navbar: ~
  contents:
  - articles/choosing-an-analysis
  - missingmed
  - worked-analysis
- title: Set up the model
  navbar: Set up the model
  contents:
  - articles/supported-models
  - articles/ipw-weighting
  - articles/lavaan-sem
  - articles/medfit-integration
- title: Read and test the results
  navbar: Read and test the results
  contents:
  - articles/reading-results
  - mbco-mi
  - articles/sensitivity-mnar
- title: Look something up
  navbar: Look something up
  contents:
  - articles/faq
  - articles/cookbook
  - articles/refcard
- title: Background
  desc: Methods, internals and moving from old versions.
  contents:
  - technical
  - articles/classes_methods
  - articles/s4-migration
```

Why this and not a hand-written menu like medfit's (the first version of this plan):

- The menu and the "All articles" page come from one list, so they cannot disagree.
- `pkgdown::check_pkgdown()`, already in `make ci`, stops when a page is missing from
  that list. It accepted a hand-written menu with a dead link and no articles.
- Get started and Changelog stay one click away.
- Menu labels are the page titles, so "lavaan" is visible.

What it gives up: medfit's and the other sister sites' "Start" menu, and shorter
lists. From medfit it takes the task-based group labels. It does not take medfit's
length (61 entries), its typed lines that become headings, or its repeated pages.

Done when: `make ci` passes, the full site builds with no broken link, and the menu has
been viewed at 1366 x 650 and 375 x 812.

## Step 2. The home page

Moved up from step 3 (decision 2 of the earlier plan). On a 375 x 812 phone the
example starts 2,075 pixels down, about two and a half screens, after the features
and the install code.

New order: the question it answers; a short runnable example; its interval, read in
one sentence; install; a "pick your next page" table; related packages; citation.
Keep the heading "Installation", which other pages link to. Keep it in `README.md`, so
GitHub and the site show the same page.

Done when: the example runs as printed and starts within the first screen and a half
on that phone.

## Step 3. Three new pages, one PR each

| Page | Purpose | Done when |
|---|---|---|
| **Preparing the imputations** `vignettes/imputation.Rmd`, in *Set up the model* | Go from a data frame with missing values to imputations you can defend: what to include, method by variable type, interactions, how many, checking them, common mistakes | It starts from a data frame, runs, and shows one bad imputation being caught |
| **Writing up the results** `articles/reporting.Rmd`, in *Read and test the results* | Turn output into a methods paragraph, a results paragraph and a table, with a checklist and short answers to reviewer questions | Every number in the example text comes from code on the page |
| **When something fails** `articles/troubleshooting.Rmd`, first in *Look something up* | Find a message, its cause and the fix | It covers the 18 messages in the Reference card and the 12 below, and a test triggers or finds each one |

Conditions:

- The imputation page is a **vignette, not a website-only article**. Its advice now ships
  with the package inside `mbco-mi`, and leaving out the outcome when imputing biases
  the `b` path, so `vignette("imputation")` must work offline.
- The FAQ's five entries about messages and cookbook recipe 7 also move to *When
  something fails*. Otherwise messages would be in three places instead of two.
- **A section that moves keeps its old heading and one linking sentence**, so bookmarks
  from outside still land. The FAQ heading "Binary mediator or outcome?" stays: a
  warning in `R/infer.R` names it.
- `test-refcard-matrix.R` reads the feature table and the messages from one page. It
  must read both pages.

The 12 messages on neither page today: data is not a `mids` object; the treatment is not
numeric; the treatment or mediator is not a main effect; MBCO on a pooled result;
an unused argument; values still missing after imputation; fewer than 5 imputations;
the link-scale warning; a pooled coefficient is `NA`; no complete cases (IPW); the
sensitivity target has no missing values; imputations made with `maxit = 0`.

With these pages the menu has 16 links and needs 622 pixels. A 1366 x 650 window shows
584, so its last line, "More articles...", needs a short scroll there.

## Step 4. Shorten and simplify

- **Technical reference**, about 9,000 words. Keep its address and cut it to the
  formulas. Architecture and design decisions move to *Classes and methods*; how to
  choose `delta` moves to *Sensitivity analysis*. The link-scale warning in `R/infer.R`
  names section 5A, so it changes in the same PR.
- **One owner per topic.** The other pages keep one sentence and a link.

| Topic | Owner |
|---|---|
| `ariv` | Testing an indirect effect (use); Technical reference (formula) |
| Scale of the effect with a binary or count model | Reading the pooled results |
| `X:M` interaction and `treatment_level` | A worked analysis |
| MBCO limits for lavaan | Structural equation models |
| Imputation or weighting | Choosing an analysis |

Done when: each topic is explained only on its owner page, and every link and message
that names a moved section has been updated.

## Step 5. Optional

- **Results that changed between versions**: what to rerun after an upgrade.
- A short glossary, as a section of *Reading the pooled results* rather than a page.
- A little more height for menu entries on phones. They are 28 pixels, above the
  24-pixel minimum of WCAG 2.2 AA but small for a thumb. This belongs in rforge's shared
  style, not in this repository alone.

## Pages medfit has that missingmed does not need

A separate "where to start" page (*Choosing an analysis* does this), one page per
model, engine and interval guides, syntax comparisons, bootstrap, multilevel and
cluster pages, pages on its optimizer, and a "what's new" page per release.

## Order and size

One PR per step, except that step 3 is three PRs. Step 1 goes first because it changes
one block of one file.

## What the review found

One reviewer tried to have the first version rejected; the trial build was tested
separately in a browser.

- **Changed:** the hand-written menu (dropped), the place of the imputation page, the
  order of the home page, the split of error messages, bookmarks to moved sections, and
  two "done when" conditions that could not be tested.
- **Held up:** the three new pages, and doing the menu before them. In both menus
  every page highlights its place in the bar where checked, and nothing runs off
  the side of a phone. In the first version's trial build, menu text had a contrast
  of at least 7:1 in light and dark; Enter, the arrow keys and Escape worked; and at
  200% zoom the menu scrolled. The recommended menu uses the same styles and code.
- **A limit of pkgdown:** the open menu does not mark the page you are on.

In ten tasks a reader might bring, the first version took fewer clicks than today's
menu on four and more on three. The recommended one gives the same four gains and
none of the three losses. The menu a reader would open first was the reviewer's
judgment, not a test with readers.

## Not checked

A screen reader; real readers; the simulation figures quoted on the pages, which were
not rerun; the literature citations; and the install commands on the home page.
