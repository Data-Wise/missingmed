---
name: missingmed-oracle-check
description: The independent references and checks used to verify computed results in missingmed - mice, mitml, lavaan, brute-force sandwich variances and closed forms - with planted defects. Use from the oracle QA stage, and when asked to verify or add a check for a change to pooling, D4-MBCO, Monte Carlo intervals, IPW or sensitivity results.
---
<!-- rforge-harness: kind=slot template=oracle-check version=1 -->

# missingmed oracle check

The references below already run in the test suite. Extend the matching test file for a changed calculation; do not
start a second set of checks.

## Oracle

| Reference | What it verifies | Needs |
|---|---|---|
| `mice::pool()` and `mice::pool.scalar()` | Rubin's rules and the degrees of freedom | mice |
| `mitml::testModels(method = "D4")` | D4 pooling | mitml (Suggests) |
| lavaan with the tested path fixed at 0 | null likelihoods of the SEM MBCO test | lavaan |
| `sandwich::vcovHC(type = "HC3")` and `vcov()` of a weighted `glm()` | the IPW standard errors that users get | sandwich |
| a stacked M-estimation sandwich computed in the test | the internal `.ipw_stacked_vcov()`, which `run()` does not use | sandwich |
| `lm()` or `glm()` on complete data, and closed forms | the whole pipeline when nothing is missing | none |

medfit is not an oracle for `run()` with a formula engine, because missingmed fits with it. Compare with `lm()`, `glm()`
or lavaan. A stored result of missingmed or of its prototype shows that nothing changed, not that the value is right.

## Checks

- Rubin pooling: `pool()` estimates, variances and `riv` equal `mice::pool()` on the same imputations, tolerance 1e-8. For Gaussian models df and `fmi` agree too; for binomial and Poisson models missingmed uses an infinite complete-data df and `mice::pool()` does not (`test-e2e-pipeline.R`; `test-pool-inference.R` compares df, `riv` and `fmi` with `mice::pool.scalar()`).
- D4: the statistic, `r4`, `nu` and p-value from `.mm_d4_from_stats()` equal `mitml::testModels(method = "D4")`, tolerance 1e-8 (`test-mbco-df.R`).
- SEM MBCO: the likelihoods for `a = 0` and `b = 0` equal lavaan fits with that path fixed at 0 (`test-mbco-sem-provider.R`, "stored observed and latent data agree with the lavaan branch oracle", which sets the tolerance).
- `X:M` estimand: `infer(type = "mc", treatment_level = x)` targets a(b + theta3 x), and the results at 1 and 0 differ by a theta3, within the Monte Carlo tolerance in the tests (`test-pool-interaction.R`, `test-e2e-pipeline.R`).
- Standard errors of `nde`, `te` and `int_ref` of a pooled `X:M` fit: `tidy(res@pooled)` and the `pool()` table equal Rubin's rules on the coefficients and the reference mean of each completed dataset with a numerical delta method, tolerance 1e-6, and `tidy()` equals the ordinary fit when nothing is missing (`test-pool-interaction.R`).
- IPW weights: they equal values computed in the test from refitted missingness models: `1 / p`, or numerator over `p` when stabilized (`test-ipw-sequential.R`, `test-ipw-stack.R`).
- IPW standard errors: `pool(run())` equals `sandwich::vcovHC(type = "HC3")` of the weighted `glm()` fits, or their `vcov()` with `se_type = "model"`, tolerance 1e-8 (`test-ipw.R`).
- IPW stacked variance, not used by `run()`: the internal `.ipw_stacked_vcov()` equals the brute-force sandwich, and `sandwich::vcovHC()` once the weight terms are removed (`test-ipw-stack.R`).
- Sensitivity: `delta = 0` reproduces the missing-at-random analysis, and a known fixture tips at a known shift (`test-sensitivity-mnar.R`, `test-e2e-pipeline.R`).
- Nothing missing: pooled results equal `lm()`, D4-MBCO equals the complete-data likelihood-ratio test, and every IPW weight is 1 (`test-e2e-pipeline.R`, "E2E full data").

Run with `NOT_CRAN=true` (`devtools::test()` sets it). Several of these tests skip on CRAN settings, and the D4 check skips
without mitml. A skipped check is not a pass: report `Verdict: FAIL` and name the missing package.

## Planted defects

Plant each defect in a scratch copy, never in the branch. Unless a row says
otherwise, each was caught on 2026-12-25 with medfit 0.27.0 by the tests named.

| Check | Defect | Caught by |
|---|---|---|
| Rubin pooling | total variance uses `B` instead of `(1 + 1/m) * B` (`R/pool.R`) | `test-e2e-pipeline.R`, `test-pool-inference.R` |
| Rubin df | `dfcom + 3` becomes `dfcom + 1` (`R/pool.R`) | the same two files |
| D4 | drop the square in `nu` (`R/mbco_mi.R`) | `test-mbco-df.R` |
| `X:M` estimand | `b + theta3 * x` becomes `b - theta3 * x` (`R/infer.R`) | `test-pool-interaction.R`, `test-e2e-pipeline.R` |
| `X:M` standard errors | no between-imputation variance for the reference mean, `m_star` left out, or a Wald test shown for `pie` (`R/pool.R`; 2026-12-27, medfit 0.29.0) | `test-pool-interaction.R` |
| `X:M` standard errors, raw covariate | `.m_ref_cov()` always returns the covariance matrix result, the rows are not shifted, or the sandwich is used for a model-based fit (`R/pool.R`; 2027-01-01, medfit 0.31.0) | `test-pool-interaction.R` |
| IPW weights | use `p` instead of `1 / p` (`R/ipw_run.R`) | `test-ipw-sequential.R`, `test-ipw-stack.R` |
| IPW standard errors | multiply the fitted variance by 1.2 (`R/ipw_run.R`) | `test-ipw.R` |
| IPW stacked variance | flip the sign of the weight-score term (`R/ipw_stack.R`) | `test-ipw-stack.R` |
| Sensitivity | subtract `delta` instead of adding it (`R/sensitivity_mnar.R`) | `test-sensitivity-mnar.R`, `test-e2e-pipeline.R` |
| SEM MBCO | swap the `a` and `b` branches | `Rscript dev/check-sem-provider-mutations.R` plants this and four other defects |

A new check needs its own planted defect. If the defect passes, the check proves nothing: fix the check first.
