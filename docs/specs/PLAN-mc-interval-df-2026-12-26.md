# PLAN: which draws the Monte Carlo interval should use under multiple imputation

| | |
|---|---|
| **Date** | 2026-12-26 |
| **Status** | DRAFT for author review. Nothing is built or run until it is approved. |
| **Issue** | [#160](https://github.com/Data-Wise/missingmed/issues/160) |
| **Decision it serves** | Whether `infer(type = "mc")` should stop using normal draws, and what should replace them. |

## 1. The question

`infer(type = "mc")` draws the paths from a normal distribution with the pooled
estimates and covariance. It ignores Rubin's degrees of freedom (df), which
`pool()` already uses for single paths. With few imputations and many missing
values the interval can be too narrow.

A pilot (1,000 datasets per row, n = 100, a = b = 0.5, half of M missing) gave:

| Imputations | Today | Independent t draws |
|---|---|---|
| 3 | 0.917 | 0.958 |
| 5 | 0.937 | 0.959 |
| 20 | 0.942 | 0.959 |

It covers one design, and its Monte Carlo standard error is 0.006 to 0.009. It
shows a problem at 3 imputations. It does not show which method is best, or that
today's interval is wrong at 20. `mice` makes 5 imputations by default, so small
numbers of imputations are ordinary use.

## 2. Methods compared

Every method uses the same data, imputations, pooled estimates and underlying
random numbers in a replication, so the comparisons are paired.

| Name | Draws | Why it is here |
|---|---|---|
| **normal** | multivariate normal, pooled total covariance | today's behavior |
| **t-path** | correlated normals, each turned into a t with that path's own df (a Gaussian copula) | for one path it gives the same interval as `pool()`; works for three coefficients |
| **t-min** | multivariate t with one df, the smallest among the paths | simplest rule; probably too wide |
| **posterior** | draw the between-imputation covariance's uncertainty first (`(m - 1) B / chi-square(m - 1)`, one shared chi-square), then normal draws | follows the reasoning behind Rubin's df, but ignores the complete-data df |

Two reference intervals run beside them:

- **complete**: the normal interval on the data before any values were removed.
  It separates a missing-data problem from a limit of the product interval itself.
- **within-only**: normal draws that leave out the between-imputation variance.
  It is wrong on purpose. If the simulation does not flag it, the simulation
  cannot detect this kind of error.

## 3. Design

Imputations: 3, 5, 10, 20 and 50. Each replication makes 50 imputations once and
uses the first 3, 5, 10, 20 and 50. The `mice` chains are independent, so the
first m are a valid set of m, and this saves most of the computing.

| Block | Model | n | Missing | True values | Cells |
|---|---|---|---|---|---|
| **A** | Gaussian M and Y | 50, 100, 500 | M and Y, each 20% or 40%, depending on X | (a, b) = (0, 0), (0, .39), (.39, 0), (.39, .39), (.14, .59) | 30 |
| **B** | Gaussian, with `X:M` and binary X; effect at x = 0 and x = 1 | 100, 500 | M, 20% or 50%, depending on X | (a, b, theta3) = (0, .39, .3), (.39, -.3, .3), (.39, .39, .3) | 12 |
| **C** | Gaussian M, logistic Y (complete-data df is infinite) | 200, 500 | M, 20% or 50%, depending on X | (a, b) = (0, .39), (.39, 0), (.39, .39) | 12 |

That is 54 cells with 4,000 replications each. The Monte Carlo standard error of
an error rate of 0.05 is 0.0034.

- **Data:** residual variances are 1 and the direct effect of X is 0.14. X is
  standard normal in A and C, and 0/1 with probability 0.5 in B. Y in C has
  intercept 0. Values are removed with probability `plogis(g0 + 0.7 X)`, with
  `g0` solved for each missing share; in A, M and Y are removed independently
  given X.
- **Settings:** `maxit` is 10 in A, where two variables are missing, and 1 in B
  and C, where one is. Each interval uses 20,000 draws. The seed is
  `100000 * cell + replication`.
- **Imputation models:** `mice` method `"norm"`. In block B, M is imputed
  separately in each treatment group, because its relation to Y differs between
  them. In block C a normal model for M given a binary Y is only approximately
  right, so the bias of the pooled estimates is reported next to coverage.
- **Truth:** the values in the table; for block B, a(b + theta3 x). In the
  second row of block B the effect is zero at x = 1 and not at x = 0.
- **Not simulated:** lavaan fits, where the complete-data df is infinite for
  every path (in block C it is for b only); and IPW fits, which have no
  between-imputation variance. `pool()` gives a Gaussian IPW fit a finite df, so
  whether IPW follows a new default is a separate decision in step 8. Poisson models, other missing-data mechanisms and wrong imputation models are
  also out of scope.

## 4. Rules, fixed before the run

The error rate is the share of 95% intervals that miss the true effect. When the
true effect is zero, it is the false-positive rate.

1. **Valid:** in every cell with 5 or more imputations, the error rate is
   at most 0.065, or at most 0.010 above that of *complete* in the same cell,
   whichever is larger. The value 0.065 is about four standard errors above 0.05,
   so chance alone should rarely fail a method across 264 comparisons (54 cells,
   with two effects in block B, times 4). Results at 3 imputations are reported
   but do not decide, because the pilot already shows that *normal* fails there
   (error rate 0.083); gating on them would settle the answer in advance.
2. **Not wasteful:** among valid methods, prefer the narrowest. Width is one
   number per method: the median width relative to *complete* in each cell with 5
   imputations, combined over cells by the geometric mean. A low error rate is not a failure in itself: product
   intervals are very conservative when both paths are near zero, even with
   complete data.
3. **Harmless when it should be:** with 50 imputations and 20% missing, the
   median width is within 5% of today's for n of 100 or more.

| Result | Action |
|---|---|
| *normal* is valid everywhere | Keep it. Keep the current advice in the help. |
| *normal* fails, and at least one other method passes 1 and 3 | Make the narrowest one the default. If widths are within 2%, choose *t-path*, because it agrees with `pool()`. |
| *normal* fails, and none passes | Change nothing. Report the failing cells and return to the author. |

A changed default changes published numbers, so `NEWS.md` would say so, and the
old interval would stay available through an argument.

**Failures:** every cell reports the share of replications with an error or a
missing interval, by method. A cell above 1% is marked conditional and cannot
decide a rule alone.

**Bias:** a cell where the pooled effect is off by more than 0.25 of its
empirical standard deviation is also conditional. That much bias alone moves an
error rate of 0.05 to about 0.057, and wider draws are not the remedy for it. This
matters most in block C.

## 5. Checks on the simulation itself

1. *normal* in the harness matches `infer(type = "mc")` through the real
   `run()` and `pool()` steps on 50 datasets each from blocks A, B and C, within
   Monte Carlo error. Block B matters because `X:M` models use a different
   RMediation function.
2. Using the first m of 50 imputations gives the same pooled result as pooling
   those m imputations on their own.
3. *t-path* for a single path matches the interval from `pool()`.
4. *within-only* fails rule 1 in at least one cell with 40% or 50% missing.
5. The pilot's own design is an extra cell outside the grid (M only, 50% missing
   completely at random, n = 100, a = b = 0.5, no direct effect). With 4,000
   replications and 3 imputations, its coverage is within three standard errors
   of the difference from 0.917.
6. The combine script is tested on made-up results that should trigger each row
   of the action table.

## 6. Steps

| Step | Done when |
|---|---|
| 1. Search the literature for an established method for products of paths under multiple imputation | Sources are read and noted; any added method is in section 2 before the run |
| 2. Write `dev/sim-mc-df-lib.R` (cells, data, one replication) and a laptop smoke test | Checks 1 to 3 pass |
| 3. Write the Hopper task, `sbatch` and combine scripts, following `dev/sim-ipw-stack-*` | Check 6 passes |
| 4. Install the released missingmed, medfit 0.27.0, RMediation 1.11.3 and S7 1.0.0 on Hopper in a new library | The versions are printed by a batch job |
| 5. Pilot through `sbatch`: 3 cells, one per block, 20 replications | Run time and memory are measured, and failure shares are read |
| 6. Full run: check 5's cell first, then 54 cells in 4 parts, 216 tasks | Check 5 passes and all tasks have results |
| 7. Combine, write the results into this file, commit the raw table | The action table names one outcome |
| 8. Change the package, if the result says so | A separate PR, with tests, help and `NEWS.md` |

Steps 2 to 7 change no package code. Time on Hopper is not estimated here; step 5
measures it.

## 7. Boundaries

- Do not change a rule or a cell after seeing results without a dated note here
  that gives the reason.
- Run the grid on Hopper through `sbatch`, and use the laptop only for smoke tests.
- RMediation computes today's interval and has no df argument in
  `ci_mediation_data()`. If a new method wins, the clean place for it is
  RMediation, which is another repository and needs the author's permission first.

## 8. Decisions for the author

1. **Do results at 3 imputations decide?** Recommended: no, start at 5, the
   `mice` default. If you say yes, *normal* will almost certainly be replaced,
   because it already failed there in the pilot.
2. **Validity limit.** Recommended: 0.065, as in rule 1. A stricter limit of
   0.060 would fail sound methods more often by chance.
3. **Default or option.** Recommended: change the default if *normal* fails,
   because users with 5 imputations will not know to ask for the option.
4. **Where the new draws live.** Recommended: RMediation. Doing it inside
   missingmed is quicker but breaks the rule that inference is delegated. This
   can wait until step 7.
