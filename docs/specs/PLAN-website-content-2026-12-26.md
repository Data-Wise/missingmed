# Plan: new pages and a top menu for the website

Status: **proposed 2026-12-26, waiting for the owner's approval.** Nothing below is
built. The corrections to the existing pages went in with this file.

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

The menu makes this worse: it lists 2 of the 16 articles and puts most of the rest
behind "More articles...".

## Step 1. The menu, with the pages that exist

Five menus and 20 entries. Every article is in it, no entry appears twice, and no
address changes. "Get started" and "Changelog" move into menus.

| Menu | Entries |
|---|---|
| **Start** | Getting started · Install · Choosing an analysis · A worked analysis |
| **Guides** | *Before you fit:* Supported models. *Other ways to fit:* Inverse probability weighting · Structural equation models · Using medfit with missingmed. *Results:* Reading the pooled results · Testing an indirect effect · Sensitivity to MNAR |
| **Help** | Frequently asked questions · Cookbook |
| **Reference** | Functions · Reference card |
| **More** | Technical reference · Changelog · Migrating from the S4 API · Classes and methods (developers) · All articles |

Tried in a scratch build on 2026-12-26: `pkgdown::check_pkgdown()` passes, all 20
links are right, and on a 375 x 812 phone the open Guides menu fits the screen
(605 of 812 pixels, nothing cut off sideways).

Taken from medfit: menus named for what the reader wants to do, and small group
labels inside a menu. Not taken from medfit:

- its length (61 entries; its Models menu is taller than a phone screen);
- lines typed as "─────────────", which pkgdown turns into headings that a screen
  reader may read aloud;
- the same page in two menus;
- the Home button (the package name already links home) and the Release/Dev switch
  (missingmed has no development site).

Done when: the menu is in `_pkgdown.yml`, the full site builds, every link in it
works, and it has been viewed at desktop and phone width.

The entries, ready to paste over the `navbar:` block:

```yaml
navbar:
  structure:
    left: [start, guides, help, reference, more]
    right: [search, github, lightswitch]
  components:
    start:
      text: Start
      menu:
      - text: Getting started
        href: articles/missingmed.html
      - text: Install
        href: index.html#installation
      - text: Choosing an analysis
        href: articles/choosing-an-analysis.html
      - text: A worked analysis
        href: articles/worked-analysis.html
    guides:
      text: Guides
      menu:
      - text: Before you fit
      - text: Supported models
        href: articles/supported-models.html
      - text: Other ways to fit
      - text: Inverse probability weighting
        href: articles/ipw-weighting.html
      - text: Structural equation models
        href: articles/lavaan-sem.html
      - text: Using medfit with missingmed
        href: articles/medfit-integration.html
      - text: Results
      - text: Reading the pooled results
        href: articles/reading-results.html
      - text: Testing an indirect effect
        href: articles/mbco-mi.html
      - text: Sensitivity to MNAR
        href: articles/sensitivity-mnar.html
    help:
      text: Help
      menu:
      - text: Frequently asked questions
        href: articles/faq.html
      - text: Cookbook
        href: articles/cookbook.html
    reference:
      text: Reference
      menu:
      - text: Functions
        href: reference/index.html
      - text: Reference card
        href: articles/refcard.html
    more:
      text: More
      menu:
      - text: Technical reference
        href: articles/technical.html
      - text: Changelog
        href: news/index.html
      - text: Migrating from the S4 API
        href: articles/s4-migration.html
      - text: Classes and methods (developers)
        href: articles/classes_methods.html
      - text: All articles
        href: articles/index.html
```

## Step 2. Three new pages (priority 1)

| Page | Purpose | Outline | Done when |
|---|---|---|---|
| **Preparing the imputations** `articles/imputation.Rmd`, in Guides, *Before you fit* | Go from a data frame with missing values to imputations you can defend | What to include (outcome, covariates, helpers); method by variable type; interactions; how many; checking them (trace plots, observed against imputed, `loggedEvents`); common mistakes | It starts from a data frame, runs, and shows one bad imputation being caught |
| **Writing up the results** `articles/reporting.Rmd`, in Guides, *Results* | Turn output into a methods paragraph, a results paragraph and a table | Checklist; example paragraphs with numbers filled in by the code; table code; wording to avoid; short answers to common reviewer questions | Every number in the example text comes from code on the page |
| **When something fails** `articles/troubleshooting.Rmd`, first in Help | Find a message, its cause and the fix | The five most common; setup; `run()`; `infer()`; the MBCO test; sensitivity; IPW; messages that are not errors | It covers the 18 messages now in the Reference card plus the 12 common ones the audit found missing, and the existing test that checks quoted messages points at it |

These reuse text rather than add copies: the imputation advice moves out of *Testing
an indirect effect*, and the error table moves out of the Reference card, each
leaving a link.

## Step 3. Shorten and simplify (priority 2)

- **Home page** (decision 2 of the earlier plan). Order: the question, a short
  runnable example with its interval read in one sentence, install, a "pick your row"
  table, related packages, citation.
- **Technical reference**, about 9,000 words. Keep its address and cut it to the
  formulas, about 3,500 words. Architecture and design decisions move to *Classes and
  methods*; how to choose `delta` moves to *Sensitivity analysis*. The link-scale
  warning in `R/infer.R` names section 5A, so it changes in the same PR.
- **One owner per topic.** `ariv` is explained in five articles, and interval scale in
  four. One page explains each; the others link to it.

Done when: no equation or explanation appears in full on two pages, and every link and
message that names a moved section has been updated.

## Step 4. Optional (priority 3)

- **Glossary**: path names, missing-data terms, and every name in the printed output.
- **Results that changed between versions**: what to rerun after an upgrade. The
  changelog holds this now, spread over many entries.

## Pages medfit has that missingmed does not need

A separate "where to start" page (*Choosing an analysis* does this), one page per
model, engine and interval guides, syntax comparisons, bootstrap, multilevel and
cluster pages, pages on its optimizer, and a "what's new" page per release.

## Order and size

One PR per step, except that step 2 is three PRs, one page each. Step 1 can go first
because it needs no new page; each new page then adds its own menu entry.

## Not checked by the audits

A screen reader; the simulation figures quoted on the pages, which were not rerun;
the literature citations; and the install commands on the home page.
