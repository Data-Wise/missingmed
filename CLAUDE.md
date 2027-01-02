# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this package is

**missingmed** — "Mediation Analysis with Multiple Imputation for Missing Data" (latest release **v0.15.0**). A **thin orchestration layer** (the missing-data middle): it runs mediation across incomplete data and pools with Rubin's rules — **delegating fitting to `medfit`** and **inference to `RMediation`**, with simulation in `medsim`. **S7-first.**

> **🟢 v0.3.0 roadmap complete; later work is in `NEWS.md` and `docs/specs/PLAN-*`.** S7 rewrite + IPW (v0.2.0, 2026-06-12), then GLM family coverage (PR #5) and MNAR sensitivity `sensitivity_mnar()` (PR #6) landed 2026-08. Released on GitHub, the [pkgdown site](https://data-wise.github.io/missingmed/), and the [Data-Wise r-universe](https://data-wise.r-universe.dev). Post-release backlog: `docs/specs/PLAN-pre-v0.3.0-review-fixes-2026-08-29.md` (parked section). Forward plan and open gates: `docs/ROADMAP.md`.

## Core workflow (S7)

Four verbs over three S7 classes:
`set_md_mediation()` → `run()` → `pool()` → `infer()` — i.e. `MDMediationData → MDMediationFit → MDMediationResult`.

- **`run()`** fits each imputation via `medfit::fit_mediation()` → a list of **named** `medfit::MediationData`.
- **`pool()`** applies Rubin's rules to the named (estimates, vcov) → a **named pooled** `medfit::MediationData` (valid input to `RMediation::ci_mediation_data()`).
- **`infer(type = c("mc","mbco"))`** — `mc`: Monte-Carlo CI via RMediation (an `X:M` model needs `treatment_level`, the x in a(b + theta3 x), unless `effect = "int_med"`, which gives a * theta3); `mbco`: **D4-stacked MBCO** (`R/mbco_mi.R` — MBCO does **not** commute with Rubin's rules; `variance = "by_treatment"` gives normal models one error variance per treatment group, not for lavaan models). `per_imputation_list()` exposes the per-imputation fits MBCO needs. **`ariv = c("fixed", "own")`**, default `"fixed"` (#19): `"fixed"` tests every imputation on the stacked fit's branch; `"own"` has the `D4`/`r4`/branch of v0.4.0 and the research prototype (`nu` and `p` differ since the df switched to Chan & Meng eq. 2.15, #62) and **can be liberal** at high missingness (size up to 0.083 Gaussian, 0.138 count outcomes; `docs/specs/SPEC-glm-mbco-calibration-2026-10-09.md`). Returns an **`MbcoMIResult`** (S7, parent `class_double`; index with `r["p"]`/`r[["p"]]`, `$` errors). The exported **`mbco_d4(implist, ...)`** is the same engine on a plain list of data frames. D4-MBCO under MI lives here by decision; RMediation keeps complete-data MBCO.
- **Two estimators (orthogonal `method` axis):** `"mi"` (default; `data` = `mice::mids`) and `"ipw"` (`data` = `data.frame`; reweighted complete cases, stabilized weights, trimming, `se_type = "sandwich"`).

The **S4 API was removed in 0.6.0**: `set_sem`/`run_sem`/`pool_sem`/`fit_model`/`lav_mice`/`mx_mice` were `.Defunct()` stubs in 0.6.0 and are deleted (0.7.0 line); the S4 classes, predicates and OpenMx tidiers are gone. **`engine = "lavaan"`** (`R/lavaan_spec.R`, the lavaan branch of `R/run.R`) takes `model` + `outcome` (+ `fit_args`) instead of formulas; MBCO works for it (ML only, via medfit; `R/mbco_sem.R`; MLR, `group`, `ordered`, `sampling.weights` refuse).

## Architecture

- `R/MDMediationData.R`, `R/MDMediationFit.R`, `R/MDMediationResult.R` — the three S7 classes (each calls `S7::S4_register()`); `R/zzz.R` runs `S7::methods_register()`.
- `R/set_md_mediation.R`, `R/run.R`, `R/pool.R`, `R/infer.R`, `R/accessors.R` — the S7 pipeline.
- `R/ipw_run.R` — IPW weight estimation + fit; `R/mbco_mi.R` — D4-stacked MBCO + `mbco_d4()`; `.mm_d4_pool()` is the estimator-free pooling and takes a **log-likelihood provider** (one dataset -> `c(full, a, b, k_a, k_b)`): `.mm_glm_provider()` here, `.mm_sem_provider()` in `R/mbco_sem.R` (medfit ML refits with both null branches checked; `run()` still uses lavaan); `R/MbcoMIResult.R` — its result class. That class is **not** `S4_register()`ed (fails for a `class_double` parent), so its `print` is registered on `base::print` (the namespace `print` is an S4 generic via the S4 classes (removed in 0.6.0)), and `[`/`[[`/`print` use the functional `` S7::`method<-`() `` form.
- `R/sensitivity_mnar.R` — `sensitivity_mnar()` (MNAR delta-adjustment sensitivity; result class in `R/MDSensitivityResult.R`).
- `R/mbco_groups.R` — likelihood for `variance = "by_treatment"`; `R/ipw_stack.R` — stacked IPW variance, not yet used by `run()`.
- `R/methods-output.R` (print/summary/tidy), `R/reexports.R` (`broom::tidy`).

## Dependencies (gotchas)

- Imports: `S7`, **`medfit (>= 0.19.0)`** (the MBCO refits of structural equation models read its outcome record; CI pins 0.31.0), **`RMediation (>= 1.12.0)`** (the t draws need its `df` argument; CI pins the v1.13.0 commit), `mice`, **`lavaan (>= 0.7-3)`**, `sandwich`, `tibble`, `broom`, `rlang`, `lifecycle`.
- **medfit and RMediation are on CRAN** (0.21.3 and 1.11.3, checked 2026-12-26), but the RMediation floor is above CRAN's version, so `DESCRIPTION` has `Remotes: RMediation=Data-Wise/rmediation@v1.13.0`; drop it when CRAN has 1.12.0 or later. `Remotes:` must **name-qualify RMediation** (the repo is `rmediation`, the package `RMediation`, and the plain form breaks pak).
- Inference namespace is **`RMediation`** (capital), not `rmediation`.

## Build / test / check

```r
devtools::load_all(); devtools::document(); devtools::test(); devtools::check()
```
Needs medfit ≥ 0.19.0 + RMediation ≥ 1.12.0 installed (medfit from CRAN, RMediation from GitHub). **PRs are gated locally**: run `make ci` (`dev/local-ci.sh`: `R CMD check --as-cran`, lintr, `pkgdown::check_pkgdown()`, and the planted-defect scripts `dev/check-sem-*-mutations.R`, which GitHub does not run) and quote the counts in the PR body; GitHub runs the package check and the site build on PRs to `dev`, and all three workflows on pushes to `main`/`dev`; PRs to `main` start none. CI uses standard r-lib actions. **No renv** (removed 2026-09-23): the lockfile predated S7, medfit and sandwich and pinned RMediation 1.2.2, below the `>= 1.5.0` floor, so dependencies live in the normal R library, locally and in CI. pkgdown builds to **`pkgdown-site/`** (not `docs/`, which holds design specs) and deploys via the `gh-pages` branch. `_pkgdown.yml` carries an **explicit `reference:` index** — every new export must be added there or the pkgdown CI job fails; `R CMD check` does not read pkgdown config and will not catch it.

## Ecosystem & manuscript

Part of the **mediationverse** ecosystem (Data-Wise org), coordinated via `~/projects/r-packages/mediation-planning/`. The companion **manuscript** (`~/projects/research/Missing Effect/`) now **runs on `medsim`, not missingmed** — missingmed is the productionized MI/IPW estimation layer, off the manuscript's critical path. Do **not** edit the manuscript repo (it has its own session). missingmed is a **dependency leaf** (imports medfit + RMediation; nothing imports it), so API changes don't cascade.

## Workflow

The PR #102 evidence work is closed (T5 accepted 2026-11-25); its record is in
`tasks/plan.md` and `tasks/todo.md`. Source-load
the pinned isolated medfit dependency for deterministic tests: stored inputs,
single starts and a random-retry trap. A typed covariance-stage partial payload
is not a public SEMFit; D5 integration must use documented evidence, not private
namespace recovery. Website source edits are not deployment evidence. P3 was met 2026-10-26 by the simulated seed-45 case (author ruling B; gate amended, see `tasks/plan.md` P3); `docs/PLAN-p3-raw-data-routes-2026-10-24.md` is the historical route plan.

Multi-branch: `main` (protected — PR-required, no force-push/deletions) ← `dev` (integration) ← `feature/*`. Don't commit to `main` directly.

<!-- rforge-harness:begin template=pointer version=1 region-sha256=762609f10df7e05df60eaa0e63fcc506306a05dda6c60b14b50fb73cb6b03db3 -->

## Agent harness

**Goal:** run plan-task work (a task from a plan in `docs/specs/`, or a bug fix) through one repeatable pipeline:
implement test-first on a feature branch, verify, pass the gates, sync the docs, then hand the branch back for the PR.

Entry point (advisory): for plan-task work, a bug fix or a re-run of one, invoke the `missingmed-orchestrator` skill first.

The directive stays advisory because the harness is for plan-task work: a hard gate would fire on questions and one-line
edits, which Phase 0 of the orchestrator answers directly.

Authority: the harness files named here, not this summary, are the source of truth; if they disagree, the files win.

<!-- claude-only:start -->

- Agents in `.claude/agents/`: `missingmed-implementer`, `missingmed-gates`, `missingmed-docs`
- Independent verification agent: `missingmed-oracle-qa`
- Skills in `.claude/skills/`: `missingmed-orchestrator`, `missingmed-risk-tier`
- Oracle skill: `missingmed-oracle-check`

<!-- claude-only:end -->

Task state lives in the plan file. Stage reports go to `_agents_workspace/` (git- and Rbuild-ignored). Each report
ends with its `Source:` line before its `Verdict:` line, and the orchestrator refuses a stale one.

### Change history

<!-- rforge-harness:table:begin -->
Change history, maintained by hand. rforge never parses or writes this text.
<!-- rforge-harness:table:end -->

Edit the change history between its markers only. Any other edit to this region makes `review` report it as edited; to
refresh the region, delete it and run `/rforge:harness:setup`.

<!-- rforge-harness:end -->
