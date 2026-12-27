---
name: missingmed-risk-tier
description: Risk tiers for missingmed changes - which changes can alter estimates, intervals or p-values, what each tier must pass before a PR, and how to triage CI failures. Use from the gates stage, before opening a missingmed PR, when a missingmed PR check fails, and when deciding how much checking a change needs.
---
<!-- rforge-harness: kind=slot template=risk-tier version=1 -->

# missingmed risk tier

Read the tier off the diff, not off the task text. If a change fits two tiers, use the higher one. `make ci`
(`dev/local-ci.sh`: `R CMD check --as-cran`, lintr, `pkgdown::check_pkgdown()`, and the
planted-defect scripts `dev/check-sem-*-mutations.R`) is the one package check; do not add another
script, hook or workflow that repeats it.

## Tiers

| Tier | A change is in this tier when | Required before a PR |
|---|---|---|
| Docs | it touches only `NEWS.md`, `README.md`, `vignettes/`, `docs/`, `_pkgdown.yml` or `pkgdown/` | render each changed page; check quoted messages and numbers against real output; `make ci` |
| Low | it changes code but cannot change a number, a decision or which model is fitted: wording of messages, layout of printed output, refactoring with identical output | the test and lint commands pass; `make ci` |
| High | it touches a file in "High-risk files", or can change an estimate, standard error, df, interval, p-value, weight or branch | everything in Low, plus the QA stage with the matching check from the `missingmed-oracle-check` skill, and its planted defect caught |
| Setup | it changes `Imports`, a version floor in `DESCRIPTION`, or a pin in `.github/workflows/` | the author's approval first; then the full suite against the new version, and the pins in the three workflows, `README.md` and `README.dev.md` kept equal |

## High-risk files

| File | Why |
|---|---|
| `R/pool.R` | Rubin's rules, Barnard-Rubin df, the pooled `X:M` decomposition |
| `R/infer.R` | the Monte Carlo interval and its estimand |
| `R/mbco_mi.R`, `R/mbco_sem.R` | D4 pooling, null branches, and the checks that stop a wrong p-value |
| `R/ipw_run.R`, `R/ipw_stack.R` | weights and sandwich variances |
| `R/run.R`, `R/lavaan_spec.R` | which model is fitted, including the guards for older medfit versions |
| `R/set_md_mediation.R` | the checks that refuse a model missingmed cannot fit correctly |
| `R/sensitivity_mnar.R` | the shift applied to imputed values |
| `R/methods-output.R` | computes the tipping point and the printed `X:M` indirect effects |

## Rules

- **Never average MBCO.** MBCO does not commute with Rubin's rules. It needs the per-imputation fits.
- **A failed or incomplete refit stops the test.** Do not turn a refusal into a warning, drop an imputation, or return a
  p-value from the fits that survived.
- **Changed numbers are named.** If a released version returned a different number, `NEWS.md` says which analyses to refit.
- **Version-dependent code is tested on both sides.** CI runs one medfit version. For a branch that depends on the medfit
  version, cover the other side with a mocked version, as `test-regmedint-medfit.R` does.
- **A new export needs an entry in `_pkgdown.yml`.** `R CMD check` does not notice a missing one.
- **Size and coverage claims need a simulation.** One passing dataset does not support them. The SLURM drivers are in
  `dev/`; ask the author before submitting one.
- **Skips are reported.** A skipped oracle test is not a pass. Name each skipped test and its reason.

## CI failures

Read the log first: `gh pr checks <n>`, then `gh run view <run-id> --log-failed`.

| Check | Runs on | Reproduce with |
|---|---|---|
| R-CMD-check | PRs to `dev`; pushes to `dev` and `main` | `make ci` |
| pkgdown | PRs to `dev`; pushes to `dev` and `main`; releases | `pkgdown::build_site()`; some articles also run `stopifnot()` checks |
| lint | pushes to `dev` and `main`, not PRs | the lint command |
| "Verify release dependency versions" step | all three workflows | compare the workflow pins with the versions in the step |
