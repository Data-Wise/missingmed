# PLAN: which draws the Monte Carlo interval should use under multiple imputation

| | |
|---|---|
| **Date** | 2026-12-26 (second version, after an adversarial review the same day) |
| **Status** | APPROVED by the author on 2026-12-26, with the recommendations in section 9. Steps 1 to 7 are done; the results are in section 11. Step 8, the package change, is merged into `dev` (PR #169, `90436b4`) and ships in 0.12.0. |
| **Issue** | [#160](https://github.com/Data-Wise/missingmed/issues/160) |
| **Decision it serves** | Whether `infer(type = "mc")` should switch from normal draws to t draws. |

## 1. The question

`infer(type = "mc")` draws the paths from a normal distribution with the pooled
estimates and covariance. It ignores Rubin's degrees of freedom (df), which
`pool()` already uses for single paths. With few imputations and many missing
values the interval can be too narrow.

The first version of this plan compared four methods as an open contest. The
review showed that prototypes already answer most of that. This version is a
smaller, confirmatory run. It asks:

1. How large is today's error at 5, 10 and 20 imputations?
2. Do t draws, with each path's own df, keep the error rate acceptable?

## 2. What is already known

The error rate is the share of 95% intervals that miss the true effect. When the
true effect is zero, it is the false-positive rate. The target is 5%.

| Source | Imputations | Today (normal) | t draws |
|---|---|---|---|
| Reviewer's fast re-implementation, 54 cells, worst cell | 5 | 7.3% | 5.7% |
| Same | 10 | 6.5% | 5.7% |
| Same | 20 | 6.2% | 5.7% |
| Separate code with real `mice` imputations, two cells (n = 500, 40% missing on M and Y) | 3 | 7.1%, 8.2% | 4.3%, 5.1% |
| Same | 5 | 5.9%, 6.2% | 4.9%, 4.4% |
| Same | 20 | 4.9%, 6.2% | 4.3%, 5.5% |

- The first source did not use missingmed or `mice`, and picking the worst of many
  cells overstates the true worst rate. The second has 1,500 replications per
  cell and a standard error of about 0.6 points.
- **The Missing Effect manuscript** has this interval at 20 imputations. With
  normal residuals and one path zero, its saved results average 4.3%, 5.0% and
  5.3% at n = 100, 200 and 500, with a worst cell of 5.9%. It has no saved
  interval results at 5.
- **Literature:** the review found no published interval for a product of paths
  under multiple imputation that uses Rubin's df. Pesigan and Cheung (2024,
  doi:10.3758/s13428-023-02114-4) studied normal draws with 100 imputations.
  Zhou and Reiter (2010, doi:10.1198/tast.2010.09109) found that pooling draws
  made in each imputed dataset is too narrow with 5. *t-path* below is therefore
  our own construction, and any write-up must say so.

So the problem is at few imputations. At 20, today's method is close to 5%.

## 3. Methods

All methods use the same data, imputations and underlying random numbers in a
replication, so comparisons are paired.

**Deciding**

- **normal:** multivariate normal with the pooled total covariance. Today's
  behavior.
- **t-path:** correlated normals with the pooled correlation, each turned into a t
  with that path's own Barnard-Rubin df (a Gaussian copula). It keeps the
  correlation and widens each path by design. For one path it equals the interval
  from `pool()`. For `X:M` models the two quantities are a and b + theta3 x, and
  the second gets the df of that sum, so the result does not depend on how X is
  coded.

**Reported only**

- **t-min:** multivariate t with the smaller of the two df. A wider fallback.
- **stacked:** draws made in each imputed dataset and then combined, as clarify does.
- **rescaled:** normal draws with the within-imputation covariance multiplied by
  one factor, the default behind semTools.
- **complete** and **complete-t:** normal and t draws on the data before any values
  were removed. They show the limits of the product interval itself.
- **within-only:** leaves out the between-imputation variance. Wrong on purpose.

The *posterior* method in the first version is dropped: it was the widest in the
prototypes, and it assumes a proportionality that need not hold.

## 4. Design

Imputations: 3, 5, 10 and 20. Each replication makes 20 imputations and uses the
first 3, 5, 10 and 20. There are 10,000 replications per cell.

| Block | Model | n | Missing | True values | Cells |
|---|---|---|---|---|---|
| **A** | Gaussian M and Y | 50, 100, 500 | M and Y, 40% each | (a, b) = (0, .39), (.39, 0), (.39, .39) | 9 |
| **A-light** | same | 500 | M and Y, 20% each | (.39, .39) | 1 |
| **B** | Gaussian with `X:M`, binary X; effect at x = 0 and x = 1 | 500 | M, 50% | (a, b, theta3) = (0, .39, .3), (.39, -.3, .3), (.39, .39, .3) | 3 |
| **C** | Gaussian M, logistic Y | 200, 500 | M, 50% | (a, b) = (0, .39), (.39, .39) | 4 |
| **Anchor** | the manuscript's own data model, M and Y missing at random, normal residuals | 500 | as in the manuscript | its two interior nulls | 2 |

That is 19 cells. The 17 cells outside the anchor hold 20 effects, because block B
has two each. Settings where both paths are zero are gone: every method is far
below 5% there, even with complete data.

- **Data:** residual variances are 1 and the direct effect of X is 0.14. X is
  standard normal in A and C, and 0/1 with probability 0.5 in B. Y in C has
  intercept 0. Values are removed with probability `plogis(g0 + 0.7 X)`, with
  `g0` solved for each share; in A, M and Y are removed independently given X.
  The anchor copies the manuscript's `code/config.R`, read only.
- **Imputation:** `mice` method `"norm"`, with `maxit` 10 in A and 1 in B and C.
  Block B imputes M separately in each treatment group.
- **Draws and seeds:** 20,000 per interval; seed `100000 * cell + replication`.
- **Reported in every cell:** error rate, median width and its spread, bias, df,
  share of incomplete cases (about 64% in block A at 40%), and failures by method.

**Out of scope:** lavaan and IPW fits, Poisson models, data missing not at random,
and wrong imputation models. A wrong imputation model matters in practice, and t
draws do not fix it: the manuscript found coverage of 67% to 80% for medium and
large effects at n = 500 with skewed residuals and only M missing.

## 5. Rules, fixed before the run

**A method passes** at a given number of imputations if, for all 20 effects, the
upper confidence bound of its error rate is at most 6.5%. Bounds are one-sided and
adjusted (Bonferroni) for 60 comparisons: 20 effects at 5, 10 and 20 imputations.
This is the criterion the manuscript's follow-up study set in advance.

With 10,000 replications the bound lies about 0.7 points above the estimate. A
method whose true rate is 5.0% passes a cell almost always, one at 5.5% about 9
times in 10, and one at 6.0% less than 1 time in 5. A failure therefore means "not
shown to be acceptable", not "shown to be wrong". The report gives the estimate and
the paired difference for every cell, never only the verdict.

Results at 3 imputations are reported and do not decide.

| *normal* | *t-path* | Action |
|---|---|---|
| passes at 5, 10 and 20 | either | Keep normal draws and the current advice. |
| fails somewhere | passes at 5, 10 and 20 | Make *t-path* the default, following decision 1 in section 9. Keep normal draws available through an argument. |
| fails somewhere | fails somewhere | Change nothing. Return to the author with the cells. |

- If *t-path* fails only in cells where *complete-t* also fails, the cause is the
  product interval, not the imputation. Say so when returning it.
- A cell with more than 1% failed replications for a method, or with bias above
  0.25 of the effect's standard deviation, cannot decide alone.

## 6. Checks on the simulation itself

1. *normal* matches `infer(type = "mc")` through the real `run()` and `pool()`, on
   50 datasets from each of blocks A, B and C, at 3 and 20 imputations. Pooled
   estimates agree to 1e-8, and interval endpoints to 2% of the interval's width.
2. *t-path* for a single path matches the interval from `pool()` to 2% of its width.
3. For `X:M`, recoding X as 1 - X and swapping the treatment levels gives the same
   *t-path* interval for the effect, with its sign reversed, to 2% of its width.
4. The pilot in issue #160 is rerun with its own seeds and `mice(m = 3)`. Pooled
   estimates match exactly, and coverage of *normal* is within 0.5 points of 91.7%.
   Running the wrong number of imputations or the wrong method fails this.
5. In the anchor cells at 20 imputations, *normal* is within three standard errors
   of the difference from the manuscript's saved rates.
6. *within-only* fails, and *normal* at 3 imputations fails in at least one cell.
   The second is the harder test, because that error is small.
7. The combine script gives the right action on made-up results for each row of the
   action table.

## 7. Steps

| Step | Done when |
|---|---|
| 1. Write `dev/sim-mc-df-lib.R` (cells, data, one replication) and a smoke test | Checks 1 to 4 pass on the laptop |
| 2. Write the Hopper task, `sbatch` and combine scripts, following `dev/sim-ipw-stack-*` | Check 7 passes |
| 3. Install missingmed 0.11.5, medfit 0.27.0, RMediation 1.11.3 and S7 in a new library on Hopper | A batch job prints the versions, and check 1 passes there too |
| 4. Pilot through `sbatch`: one cell per block, 20 replications | Run time, memory and failure shares are read |
| 5. Anchor cells | Check 5 passes |
| 6. Remaining 17 cells, in 10 parts each (170 tasks) | All tasks have results, and check 6 passes |
| 7. Combine, write the results into this file, commit the raw table | The action table names one outcome |
| 8. Change the package, if the result says so | A separate PR, with tests, help and `NEWS.md` |

Steps 1 to 7 change no package code. Step 4 measures the running time.

## 8. Boundaries

- Do not change a rule or a cell after seeing results without a dated note here
  that gives the reason.
- Run the grid on Hopper through `sbatch`. The laptop is for the smoke test only.
- Do not edit the manuscript repository. It describes the interval as using normal
  draws, so its author must be told before a new default is released.
- RMediation computes today's interval. `ci_mediation_data()` has no df argument
  and silently ignores one passed to it. Adding it there is work in another
  repository and needs the author's permission first.

## 9. Decisions by the author (2026-12-26)

The author approved the plan with all three recommendations. The third stays open
until step 7.

1. **If *t-path* wins, where does it apply?** Decided: at every number of
   imputations. It is one rule, it agrees with `pool()`, and it fades out by itself:
   in the two cells checked with real imputations it widened the interval by 8% to
   10% at 5 imputations. The alternative is to keep normal draws from 20 up, which
   leaves those results unchanged but makes the interval jump at 20.
2. **Is 6.5% the right limit?** Decided: yes, to match the manuscript.
3. **Where do the new draws live?** Recommended: RMediation. Decide after step 7.
   **Decided 2026-12-26: RMediation**, as the `df` argument, released in 1.12.0.

## 10. What the review changed

| First version | Problem | Now |
|---|---|---|
| Four methods, narrowest valid one wins | The winner was nearly certain in advance, and "narrowest" favors a method just under the limit | Two deciding methods and a confirmatory question |
| One cell above 6.5% fails a method | Close to a coin flip for a true rate near 6.5% | Adjusted confidence bounds, 10,000 replications |
| No outcome for "fails only with few imputations" | That is the likely result | Decision 1 |
| Width within 5% of today's | Could not fail | Removed |
| Pilot check within three standard errors | Would have passed with the wrong number of imputations | Same seeds, exact match |
| 54 cells | Many where the methods cannot differ | 19 cells |

## 11. Results (2026-12-26)

**Outcome under section 5: switch to *t-path*.** *normal* fails and *t-path* passes at
5, 10 and 20 imputations.

Error rates over the 20 effects outside the anchor (target 5%):

| Imputations | *normal*: mean, worst | Effects over the limit | *t-path*: mean, worst | Effects over the limit |
|---|---|---|---|---|
| 3 (does not decide) | 7.1%, 10.0% | 16 | 4.5%, 6.7% | 3 |
| 5 | 5.7%, 7.7% | 13 | 4.1%, 5.3% | 0 |
| 10 | 5.0%, 6.3% | 6 | 4.0%, 5.4% | 0 |
| 20 | 4.7%, 5.8% | 2 | 4.0%, 5.3% | 0 |

With complete data the worst rate is 5.6% for normal draws and 5.4% for t draws.

- **The case is strong at 5 imputations and weak at 20.** At 20 the two failures have
  estimates of 5.8% and miss the rule by a hair (bounds of 6.56% and 6.51%).
- **Three imputations are too few for *t-path* as well.** Three effects are over the
  limit, the worst at 6.7%.
- **Cost.** The *t-path* interval is wider: at the median effect by 11% at 5 imputations
  and 2% at 20; at n = 50 by 23% and 10%. It therefore finds real effects less often.
  With a = b = 0.39 and n = 50 it excludes zero in 9.5% of datasets instead of 16.9% at
  5 imputations, and in 11.3% instead of 16.1% at 20. The largest loss is at
  n = 100: 32.0% instead of 45.3% at 5 imputations, and 43.1% instead of 48.6% at 20.
  At n = 200 and above the loss is at most about 10 points at 5 imputations and 2 at 20.
- **It is too cautious in small samples with a zero path.** At n = 50 its error rate goes
  down to 0.8%. The complete-data interval has 2.8% to 3.6% in the same cells, so
  part of this belongs to the product interval.
- **Other methods.** *stacked* is worst (8.3% on average at 5) and *rescaled* reaches 8.2%.
  *t-min* never goes over the limit, not even at 3, but is wider still.

**Checks.** All seven in section 6 passed. Checks 1 to 4 passed on the laptop and on
Hopper. In the anchor cells *normal* missed 5.55% and 5.21%, against 5.90% and 4.25% in
the manuscript (0.6 and 1.9 standard errors apart). No replication failed, and the
largest bias was 0.06 standard deviations, so no cell was set aside. The decision was
recomputed with separate code and exact binomial bounds; it is the same.

**Review after the run (2026-12-26).** The rules, the outcome and decision 1 are unchanged.

- **One of the two failures at 20 imputations did not repeat.** For n = 50 with
  a = b = 0.39 the table has *normal* at 5.8%. In 20,000 new replications with independent
  random streams it is 5.3% (upper bound 5.9%), which would pass. An earlier 14,500 with
  consecutive seeds gave 5.1%. The effect was picked because it was extreme, so a lower
  rate on repeat is expected.
- **At 5 imputations the same effect fails in every rerun, at about 7.4%.** That is the
  average of 100,000 new replications with independent random streams, in four runs from
  6.9% to 7.7%; the table has 7.7%. An earlier 14,500 with consecutive seeds gave 6.6%.
  The runs vary a little more than chance predicts (p about 0.02), and no cause was found.
  Making 5 imputations or using the first 5 of 20 gives the same rate.
- **Read a single rate from the table as good to about half a point.** For n = 500 with
  a = 0.39 and b = 0 at 5 imputations, 30,000 new replications gave *normal* 7.9% and
  *t-path* 5.7%, against 7.4% and 5.3% in the table. *t-path* still passes.
- **At 20 imputations the switch is a trade.** On average *normal* is closer to 5% (4.7%)
  than *t-path* (4.0%), and *t-path* costs power at n = 50 and 100. Decision 1 was made
  before the cost in small samples was known. The reasons to apply *t-path* at
  every number still hold: one rule, agreement with `pool()`, and no jump at 20. The
  help page should state the cost.
- **The table is reproducible.** The same 10,000 seeds for that effect, run on a laptop
  with another R version, give the same error rates for *normal* and *t-path*. Three more
  cells (12, 13 and 15), with 5,000 replications each, agree within chance.

**Notes on the run**

- Checks 1 to 3 used 200,000 draws instead of 20,000, so that Monte Carlo error stays
  well below the 2% tolerance. The simulation itself used 20,000.
- The pilot in issue #160 drew the paths independently. On its datasets that covers
  95.6%, while *t-path*, which keeps the pooled correlation, covers 94.2% and *normal*
  91.5%. The pilot therefore overstated the gain.
- Out of scope, as in section 4: lavaan and IPW fits, Poisson models, data missing not at
  random, and wrong imputation models. The switch needs a stated rule for those fits.

**Record.** Hopper jobs 4383756 (checks), 4383757 (pilot), 4383762 (anchor) and 4383789
(17 cells); 190 tasks, 38 core hours; missingmed 0.11.5, medfit 0.27.0, RMediation
1.11.3, mice 3.19.0. Every cell, method and number of imputations is in
[RESULTS-mc-interval-df-2026-12-26.csv](RESULTS-mc-interval-df-2026-12-26.csv), written by
`dev/sim-mc-df-combine.R`.
