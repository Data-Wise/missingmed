# SPEC: pooled standard errors of the direct and total effects with `X:M`

| | |
|---|---|
| **Date** | 2026-12-27 |
| **Status** | APPROVED by the author 2026-12-27, after two adversarial reviews (both: approve with changes). To be built in PR #194. |
| **Target** | next missingmed release |
| **Size** | S |
| **Overlap** | PR #194 (`fix/pooled-reference-mean`) first used averaged means (section 2); it switches to this design. |

## 1. Problem

With a treatment-by-mediator interaction, the direct effect needs the mediator's mean at no treatment:
`nde = c' + theta3 * m_ref`, `m_ref = b0 + sum_k beta_k * mean(C_k)`. `pool()` averages the per-imputation `m_ref`, so the
estimates are right. It also removes `@data`, which holds the covariate means, so medfit cannot compute the standard errors of
`int_ref`, `nde` and `te` from `res@pooled`. Up to medfit 0.28.0 they were wrong without a warning; 0.29.0 gives `NA` and the
warning `medfit_warning_reference_mean_missing`. This affects `engine = "glm"` with `method = "mi"` or `"ipw"`. `engine = "regmedint"`
is not affected: its fits carry the effects as rows of `@estimates` and `@vcov`.

## 2. Why not average the covariate means

1. The mean of `m_ref` is not its value at the averaged means when a covariate was imputed. medfit compares the two
   (relative 1e-8) and would still give `NA`. PR #194 repairs this with a constant in the offset.
2. The averaged means and the constant are fixed numbers. The between-imputation variance of `m_ref` and its covariance with the
   coefficients are lost, so the standard errors differ from Rubin's rules, in either direction and usually upward.

Standard error of `nde` divided by the one from Rubin's rules applied to each imputation's effect; m = 20, 16 datasets per row:

| Setting | Averaged means (PR #194): min / mean / max | This spec: min / max |
|---|---|---|
| n = 100, 60% of C missing, `Y ~ X * M` | 0.948 / 1.057 / 1.182 | 0.997 / 1.006 |
| n = 200, 30% of C missing, `Y ~ X * M` | 0.987 / 1.032 / 1.087 | 0.999 / 1.002 |
| n = 200, 30% of C missing, `Y ~ X * M + C` | 0.977 / 1.013 / 1.059 | 0.999 / 1.002 |

With complete covariates the two agree. In the statistics review's simulation (1,500 replicates, n = 100, 60% missing) the
empirical SD of `nde` was 0.2468; this spec gave 0.2514 and averaged means 0.2613. Averaging is mostly too cautious, not badly wrong.

## 3. Design: pool `m_ref` as one more parameter

1. For imputation i, `w_i` has 1 on `b0` (if there is one) and the covariate means on `m_<covariate>`.
2. Add `m_ref_i` to the estimates; add `w_i' V_i` and `w_i' V_i w_i` to the covariance. `m_ref_i` comes from
   `.interaction_m_ref()`, so an offset is included.
3. Pool the enlarged vector: `T* = U* + (1 + 1/m) B*`.
4. Delta method at the pooled values, with `r` the pooled `m_ref` and `s` the CDE level `m_star`:

   | Effect | Gradient |
   |---|---|
   | `cde` | `c_prime: 1`, `theta3: s` |
   | `int_ref` | `theta3: r - s`, `m_ref: theta3` |
   | `int_med` | `theta3: a`, `a: theta3` |
   | `pie` | `a: b`, `b: a` |
   | `nde`, `nie`, `total_effect` | sums of the above |

5. These seven rows join the pooled `@estimates` and `@vcov`, and `cov_total`, `cov_within` and `cov_between`. medfit reads them only
   if all seven are there (since 0.5.0). `m_ref` itself is not stored.

The standard errors treat the covariate means of each completed dataset as known, as medfit does by default. They include the
uncertainty from imputing those means, not their sampling variance. `options(medfit.covariate_mean_variance)` has no effect on a pooled result.

All existing rows, estimates, `infer()`, `print()`, `coef()`, `confint()` and `decompose()` stay the same (checked on a prototype).

## 4. Decisions

| # | Decision | Why |
|---|---|---|
| D1 | Pool `m_ref`; do not store averaged means. | Section 2. |
| D2 | Rows on the pooled object; `@data` stays `NULL`. | A pooled fit has no data. The documentation says so. |
| D3 | Weights come from the attribute `medfit_covariate_means`, which `R/pool.R` already reads. No new minimum medfit version. | Gives the right numbers with 0.19.0, 0.28.0 and 0.29.0 (all three run). `mediator_reference_mean()` gives the same but exists only in 0.29.0. |
| D4 | If an imputation lacks its means, add no rows. | Never guess. No supported model is known to reach this. |
| D5 | The rows also appear in `tidy(res)` with estimate, standard error, variances, df, riv and fmi. For `int_med`, `pie` and `nie` the statistic, p-value and interval are `NA`. | They are products of coefficients. The package tells users to test them with `infer()`; the Wald interval disagreed with it about excluding 0 in 8 of 40 datasets. |
| D6 | The same `NA` rule for the existing `regmedint` rows; their estimates and standard errors do not change. | Otherwise the engines contradict each other. This removes numbers users can see today, so it needs a NEWS note. |
| D7 | A row with zero variance has `NA` for statistic, df, riv, fmi, p-value and interval. | `M ~ 0 + X` gives `int_ref` 0 with variance 0, and `NaN` in the prototype. |
| D8 | In the exactly-zero `theta3` fallback of `.interaction_m_ref()`, add the mean offset and allow a model without intercept. | It left the offset out. PR #194 already has this fix; keep it. |
| D9 | `infer()` stays limited to the indirect effect. | Separate feature. |

glm rows are functions of the pooled values, so `nde = cde + int_ref` holds exactly. regmedint rows are means of per-imputation effects;
the gap to the object's slots depends on the data (0.003 seen with 4 imputations).

## 5. Tests

Oracle: a hand-written calculation of section 3 with a numeric Jacobian, tolerance 1e-6. It must run on medfit 0.19.0.

| Test | Model | Planted defect it catches |
|---|---|---|
| Heavy missing covariate | 60% of C missing, strong C to M, m = 20 | averaged means (5%), `m_ref` left out of B (9%) |
| Offset in the mediator model (medfit >= 0.27.0) | `M ~ X + C + offset(O)` | offset ignored (11%) |
| `m_star` = 3 | any | `m_star` ignored |
| Factor, `poly()`, `log()` covariates; weights; IPW with covariates | | wrong names or unweighted means |
| Close to Rubin's rules on the effects | m >= 10, effects away from 0, tolerance 10% | sanity check only |
| Names: covariates `nde`, `pie`, `b0`, `m_X` | | clashes |
| No intercept, no covariates; `theta3` = 0 with an offset | | D7, D8 |
| One imputation without the attribute | | D4 |
| Old rows, `infer()`, regmedint estimates and SEs unchanged | | side effects |
| D5 and D6 `NA` cells, also with `conf_int = TRUE` | | tests of products |
| No medfit warning (medfit >= 0.29.0 only) | | |

IPW and identical imputations test only the within part. A long simulation is not needed: the review already ran one.

## 6. Documents

- NEWS: the fix; who should recompute (any `int_ref`, `nde` or `te` standard error from `res@pooled` made with medfit 0.28.0 or earlier);
  seven more rows, so code that selects by position or draws from the whole matrix changes; D6.
- `medfit-integration.Rmd`: replace the "do not use" row: take the SE and interval of `nde` and `te` from the `pool()` table, because
  medfit's interval is normal and ignores Rubin's df. Update the version section: fixed in medfit 0.29.0.
- `reading-results.Rmd` (the `term` row, df, "What is not in the table"), `faq.Rmd`, `technical.Rmd` (section 3, its df rule: the smaller
  complete-data df of the two models, and the estimand sentence).
- Help of `pool()` and `MDMediationResult`; comments above `.pool_wald()` and `.pool_interaction_effects()`.
- CI and README pins to medfit 0.29.0 (in PR #194 already).

## 7. Review record

Two independent reviews ran the prototype. Both found the design right (standard errors match an independent calculation to about 1e-11).
Changes taken: D5 to D8, the estimand sentence, 16 datasets instead of one in section 2, fixtures and tolerances in section 5, and the
longer document list. All 3,811 existing test expectations passed on the prototype.
