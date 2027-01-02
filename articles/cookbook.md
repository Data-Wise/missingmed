# Cookbook

Short recipes for tasks that come up after the first analysis. Each is
self-contained given the data below. The R recipes run when the site
builds. For a guided introduction, see [*Choosing an
analysis*](https://data-wise.github.io/missingmed/articles/choosing-an-analysis.md).
For engine support, see the [*Reference
card*](https://data-wise.github.io/missingmed/articles/refcard.md).

## The data used throughout

``` r

library(missingmed)
set.seed(1)
n <- 200
d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n), W = rnorm(n))
d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(n)
d$Y <- 0.3 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
dm <- d
dm$M[sample(n, 30)] <- NA                     # 15% of the mediator is missing
imp <- mice::mice(dm, m = 5, method = "norm", printFlag = FALSE, seed = 1)
md <- set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M"
)
fit <- run(md)
```

(Three to five imputations keep the page fast; use 20 or more for a real
analysis.)

## 1. Test a latent mediator with MBCO

Give lavaan syntax and name the latent variable as the mediator. The
test fixes one structural path per branch. The example uses the direct
list-of-data-frames API. The [SEM
tutorial](https://data-wise.github.io/missingmed/articles/lavaan-sem.html#the-mbco-test-with-a-lavaan-fit)
shows the same test after
[`run()`](https://data-wise.github.io/missingmed/reference/run.md) and
explains how to read retained-null warnings.

``` r

set.seed(51)
L <- 0.6 * d$X + rnorm(n)                      # the latent mediator
dl <- data.frame(
  X = d$X,
  m1 = L + rnorm(n, 0, 0.5), m2 = 0.8 * L + rnorm(n, 0, 0.5),
  m3 = 0.7 * L + rnorm(n, 0, 0.5)
)
dl$Y <- 0.2 * dl$X + 0.4 * L + rnorm(n)
dl$m1[sample(n, 30)] <- NA
imp_l <- mice::mice(dl, m = 3, method = "norm", printFlag = FALSE, seed = 2)

mbco_d4(mice::complete(imp_l, "all"),
  model = "Ml =~ m1 + m2 + m3\nMl ~ X\nY ~ Ml + X",
  treatment = "X", mediator = "Ml", outcome = "Y"
)
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 3 imputations)
#>   D4 = 11.98 on F(1, 151.4), p = 0.0006998
#>   r4 = 0.1299 (ariv = "fixed") | d_S = 13.53 
#>   stacked constrained fit: a = 0 branch
#>   imputations on the a = 0 branch: 100% (not mixed)
```

## 2. Sweep a sensitivity analysis with MBCO

`type = "mbco"` returns one test per rung. Read it as a curve: if the
p-value crosses your threshold within the chosen range, the conclusion
is sensitive to the assumed departure from MAR. See the [sensitivity
tutorial](https://data-wise.github.io/missingmed/articles/sensitivity-mnar.md)
for choosing and interpreting that range.

``` r

s <- sensitivity_mnar(md, delta = c(-0.5, 0, 0.5), type = "mbco", seed = 1)
tidy(s)
#> # A tibble: 3 × 6
#>       M     msp    D4 p_value mechanism scale
#>   <dbl>   <dbl> <dbl>   <dbl> <chr>     <chr>
#> 1  -0.5 -0.585   6.98 0.00953 post      raw  
#> 2   0   -0.0848  7.67 0.00683 post      raw  
#> 3   0.5  0.415   8.02 0.00581 post      raw
```

## 3. Test a moderated model

[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
refuses a model with a moderator it cannot interpret, but
[`mbco_d4()`](https://data-wise.github.io/missingmed/reference/mbco_d4.md)
runs the test on a plain list of completed data frames. A product term
with the mediator is dropped together with the mediator under the null.

``` r

mbco_d4(mice::complete(imp, "all"), Y ~ X + M * W, M ~ X + W,
  treatment = "X", mediator = "M"
)
#> <MbcoMIResult> D4-stacked MBCO test of the indirect effect (m = 5 imputations)
#>   D4 = 7.42 on F(1, 327.8), p = 0.006796
#>   r4 = 0.1242 (ariv = "fixed") | d_S = 8.341 
#>   stacked constrained fit: a = 0 branch
#>   imputations on the a = 0 branch: 100% (not mixed)
```

## 4. Put MI and IPW side by side

Both give a Monte Carlo interval for the indirect effect. For which to
use, see [*Choosing an
analysis*](https://data-wise.github.io/missingmed/articles/choosing-an-analysis.md).

``` r

md_ipw <- set_md_mediation(dm, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M", method = "ipw"
)
set.seed(1)
rbind(
  MI  = unlist(infer(pool(fit), type = "mc", n.mc = 20000)[c("Estimate", "CI")]),
  IPW = unlist(infer(pool(run(md_ipw)), type = "mc", n.mc = 20000)[c("Estimate", "CI")])
)
#>      Estimate        CI1       CI2
#> MI  0.1123104 0.02107355 0.2403565
#> IPW 0.1198516 0.02302033 0.2548101
```

## 5. Move fitting options out of `run()`

Options belong in `fit_args` on
[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md).
Passing them through `run(...)` still works but warns (a lifecycle
deprecation warning, shown once per session).

`m_star` sets the mediator reference value for the four-way
decomposition, which requires a treatment-by-mediator interaction. Put
it in `fit_args` when you specify that model.

``` r

md_opts <- set_md_mediation(imp, Y ~ X * M + C, M ~ X + C,
  treatment = "X", mediator = "M", fit_args = list(m_star = 0)
)
fit_opts <- run(md_opts)
```

## 6. Read `branch_mix` and `ariv`

The test is the smaller of two likelihood-ratio statistics (the `a = 0`
and the `b = 0` branch). `branch_mix` says whether the imputations
disagreed about which branch was smaller. That is when `ariv` matters;
see [*Testing an indirect
effect*](https://data-wise.github.io/missingmed/articles/mbco-mi.html#ariv-fixed-or-own).

``` r

fixed <- infer(fit, type = "mbco", ariv = "fixed")
own <- infer(fit, type = "mbco", ariv = "own")
summ <- function(r) c(D4 = unname(r["D4"]), p = unname(r["p"]), mixed = r@branch_mix)
rbind(fixed = summ(fixed), own = summ(own))
#>             D4           p mixed
#> fixed 7.668811 0.006829313     1
#> own   9.724156 0.001818618     1
```

`branch_mix` compares the imputation winners with each other. Check the
stack’s choice with `fixed@stacked_branch`.

## 7. Recover from a refit that did not converge

This recipe is now in [*When something
fails*](https://data-wise.github.io/missingmed/articles/troubleshooting.html#the-test-stopped-with-model-did-not-converge).

## 8. Run a large simulation on a cluster

The repository’s `dev/` folder has the SEM MBCO calibration harness.
Each SLURM array task runs one chunk from one grid cell. The batch
script assumes a particular cluster account, R module, library, and
checkout path. Adapt those settings before submitting. Pilot through the
scheduler and use separate output directories so pilot results cannot
enter the full summary.

``` sh
pilot_out="$(pwd)/calibration-pilot"
full_out="$(pwd)/calibration-full"
sbatch --array=1 --export=ALL,REPS=8,SIM_OUT="$pilot_out" dev/sim-sem-mbco-calibration.sbatch

# After checking the pilot, submit 20 cells x 4 chunks.
sbatch --array=1-80%20 --export=ALL,SIM_OUT="$full_out" dev/sim-sem-mbco-calibration.sbatch

# After all array tasks complete, combine their files.
Rscript dev/sim-sem-mbco-combine.R "$full_out"
```
