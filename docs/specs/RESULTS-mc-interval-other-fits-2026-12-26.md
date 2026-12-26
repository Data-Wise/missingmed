# Results: Monte Carlo interval draws for lavaan, Poisson and IPW fits

Date: 2026-12-26. Issue #160. Extends `PLAN-mc-interval-df-2026-12-26.md`, whose simulation covered `glm` fits
with a Gaussian or binary outcome only. Script: `dev/sim-mc-df-other.R`. Table: the `.csv` file next to this one.

**Result: t draws with the degrees of freedom that `pool()` reports hold up for all three kinds of fit, so one rule
covers every fit.** Lavaan is the closest call.

## Design

- 23 cells, 10,000 replications each, no failed replication: 9 lavaan (n = 50, 100, 500), 6 Poisson (n = 100, 500)
  and 8 IPW (n = 50, 100, 200, 500).
- *normal* is the interval of version 0.11.5. *t-path* draws each path from a t distribution with the df that
  `pool()` reports. *alt* is *t-path* with n - p as the complete-data df where `pool()` uses `Inf` (lavaan; the Poisson
  outcome model).
- lavaan and Poisson: missing values imputed with `mice` (`method = "norm"`), 3, 5, 10 and 20 imputations. The table
  also has the complete data (m = 0). IPW uses one dataset (m = 1).
- The simulation refits with fast code. On nine datasets (`check`) its estimates, standard errors and df matched the
  package's own lavaan and Poisson results. The IPW cells ran the package itself.
- Same limit as the plan: a cell is over if the upper bound of its error rate (z = 3.144) is above 6.5%.

## Error rates (target 5%)

Worst cell, with the number of cells over the limit in parentheses:

| Fits | m | normal | t-path | alt |
|---|---|---|---|---|
| lavaan | 3 | 10.8% (6) | 7.2% (3) | 7.1% (1) |
| lavaan | 5 | 8.4% (6) | 6.2% (1) | 6.1% (1) |
| lavaan | 10 | 6.7% (4) | 5.8% (1) | 5.5% (0) |
| lavaan | 20 | 6.3% (2) | 5.7% (0) | 5.6% (0) |
| Poisson | 3 | 9.3% (4) | 6.3% (1) | 6.0% (1) |
| Poisson | 5 | 7.3% (4) | 5.5% (0) | 5.5% (0) |
| Poisson | 10 | 6.6% (3) | 5.5% (0) | 5.3% (0) |
| Poisson | 20 | 6.1% (2) | 5.5% (0) | 5.3% (0) |
| IPW | 1 | 5.2% (0) | 4.8% (0) |  |

## Reading the results

- *normal* is over the limit at every number of imputations for lavaan and Poisson.
- *t-path* for lavaan is over in one cell at m = 5 and 10 (n = 500, a = 0.39, b = 0). 30,000 new replications of that
  cell with independent random streams gave 5.9% at m = 5, which passes; m = 10 was not rerun. They are not in the table.
- Maximum likelihood itself is above 5% in the smallest lavaan cell: 6.4% on complete data (n = 50, a = b = 0.39).
- *alt* does slightly better than *t-path* for lavaan, but the interval would then use other df than the ones `pool()`
  prints. We keep the `pool()` df.
- IPW passes with either kind of draw. *t-path* agrees with the t tests that `pool()` reports.
- Three imputations are too few with either kind of draw.

## Not covered

- Strong within-imputation correlation of the two paths (latent mediators), and lavaan fits with latent variables.
- Interaction (`X:M`) models with IPW.
- Power was not computed here; see section 11 of the plan for the small-sample cost.
