# Preparing the imputations

missingmed does not fill in missing values. You do that first, with the
[mice](https://amices.org/mice/) package, and give missingmed the
result. The interval and the test are only as good as those imputations.
This page goes from a data frame with missing values to imputations you
can defend.

In short:

1.  Give the imputation model every variable in your analysis, **the
    outcome included**, plus variables that help predict the missing
    values.
2.  Choose a method that suits each variable.
3.  Make at least 20 imputations, and set a seed.
4.  Check the result before you use it.

## Look at what is missing

The example is a randomized study. `treat` is the treatment, `M` the
mediator and `Y` the outcome. `base` was measured before treatment.
`stress` is not in the analysis, but it is related to `M`.

``` r

library(missingmed)

set.seed(1)
n <- 500
treat <- rbinom(n, 1, 0.5)
base <- rnorm(n)
stress <- rnorm(n)
M <- 0.5 * treat + 0.3 * base + 0.5 * stress + rnorm(n)
Y <- 0.4 * M + 0.1 * treat + 0.3 * base + rnorm(n)
d <- data.frame(treat, base, stress, M, Y)

# M is missing more often when stress is high; a few values of Y are missing too
d$M[runif(n) < plogis(-0.6 + 0.8 * stress)] <- NA
d$Y[sample(n, 40)] <- NA

colMeans(is.na(d))
#>  treat   base stress      M      Y 
#>   0.00   0.00   0.00   0.33   0.08
```

Ask why values are missing. Multiple imputation assumes that, given the
variables in the imputation model, the chance that a value is missing
does not depend on the value itself. This is *missing at random* (MAR).
The data cannot confirm it. The page *Sensitivity analysis for
departures from MAR* on the package website asks what happens if it is
wrong.

## Choose the variables

| Include | Why |
|----|----|
| The treatment, the mediator, **the outcome** and every covariate of both models | A variable left out is imputed as if it were unrelated to the rest |
| Variables that predict which values are missing | They make “missing at random” more believable |
| Variables that predict the missing values themselves | They make the imputations more precise |

The last two kinds are often called *auxiliary variables*. They belong
in the imputation even when they are not in your analysis, like `stress`
here. Leave out identifiers such as a participant number.

By default `mice` uses every other column to impute each variable, so it
is enough to pass the right columns:

``` r

imp <- mice::mice(d, m = 20, method = "norm", printFlag = FALSE, seed = 2026)
```

### What goes wrong without the outcome

It can feel wrong to use the outcome to fill in the mediator. Leaving it
out is the mistake that harms a mediation analysis most. Here is the
same imputation with `Y` kept out of the model for `M`:

``` r

pred <- mice::make.predictorMatrix(d)
pred["M", "Y"] <- 0
bad <- mice::mice(d, m = 20, method = "norm", predictorMatrix = pred,
  printFlag = FALSE, seed = 2026)

b_path <- function(imp) {
  res <- pool(run(set_md_mediation(imp, Y ~ treat + M + base, M ~ treat + base,
    treatment = "treat", mediator = "M")))
  tab <- res@tidy_table
  round(tab$estimate[tab$term == "b"], 2)
}
c(true = 0.40, with_outcome = b_path(imp), without_outcome = b_path(bad))
#>            true    with_outcome without_outcome 
#>            0.40            0.42            0.29
```

Without the outcome, the imputed values of `M` have no relation to `Y`,
and that pulls the `b` path toward zero. The indirect effect shrinks
with it.

You can catch this without knowing the true value. First, look at what
was used to impute the mediator. Every other analysis variable should
show a `1`:

``` r

bad$predictorMatrix["M", ]
#>  treat   base stress      M      Y 
#>      1      1      1      0      0
```

Second, compare the relation between `M` and `Y` in the rows where `M`
was observed and in the rows where it was imputed:

``` r

cor_my <- function(imp) {
  long <- mice::complete(imp, "long")
  filled <- is.na(d$M)[long$.id]
  c(observed = cor(long$M[!filled], long$Y[!filled]),
    imputed = cor(long$M[filled], long$Y[filled]))
}
round(rbind(with_outcome = cor_my(imp), without_outcome = cor_my(bad)), 2)
#>                 observed imputed
#> with_outcome        0.47    0.44
#> without_outcome     0.46    0.14
```

The two need not be equal, but a relation that nearly vanishes in the
imputed rows is a warning.

## Choose a method for each variable

| Variable | Method in `mice` | Note |
|----|----|----|
| Continuous, roughly normal | `"norm"` | draws from a linear regression |
| Continuous, skewed or bounded | `"pmm"`, the default for numbers | reuses observed values |
| Yes/no, coded 0 and 1 | `"logreg"` | ask for it: `mice` uses `"pmm"` for a numeric 0/1 column |
| Yes/no, a factor with two levels | `"logreg"`, the default for such a factor | as the mediator of a formula model, only with `engine = "glm"`, a binomial or quasibinomial `family_m` and no `X:M` term; the second level counts as 1. with `engine = "lavaan"`, treat it as ordered, for example with `fit_args = list(ordered = "M")` |
| Count | `"pmm"` | keeps whole numbers |

Set one method per column, and keep the treatment numeric, as missingmed
needs:

``` r

d01 <- d
d01$M <- as.numeric(d$M > 0)
meth <- mice::make.method(d01)
meth[c("M", "Y")] <- c("logreg", "norm")
imp01 <- mice::mice(d01, m = 20, method = meth, printFlag = FALSE, seed = 2026)
#> Warning: Type mismatch for variable(s): M
#> Imputation method logreg is for categorical data.
table(mice::complete(imp01, 1)$M)
#> 
#>   0   1 
#> 193 307
```

The message about a type mismatch is harmless here: `mice` expects a
factor for `"logreg"`, but it still draws 0s and 1s.

If you plan a sensitivity analysis with
[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md),
use `"logreg"` for a 0/1 target. It refuses one imputed with `"pmm"`.

## If the model has an interaction

If your outcome model has a treatment-by-mediator term, `Y ~ X * M`, the
imputation model must allow for it. Otherwise the imputed values have no
interaction in them, and the estimate is pulled toward zero.

**For a 0/1 treatment, impute each arm separately**, then join the two
results. Every relation can then differ between the arms:

``` r

set.seed(2026)
arms <- lapply(split(d, d$treat), mice::mice, m = 20, method = "norm",
  printFlag = FALSE)
imp_arms <- mice::rbind(arms[[1]], arms[[2]])
```

`mice` warns about logged events, because the treatment is constant
within an arm. That is expected here. Set the seed once, before both
arms, as above. The same `seed` argument for each arm can give both arms
the same random draws, and standard errors that are too small. Use the
same `m` for both arms, and pass `imp_arms` to
[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md)
as usual.

**Do not rely on a product column `XM`** when `M` has missing values.
Passive imputation, `"~I(X * M)"`, keeps `XM` equal to the product, but
`XM` cannot be used to impute `M`, so the imputed `M` still has no
interaction in it. Imputing `XM` as its own variable does not help
either, because missingmed computes the product again from `X` and `M`.
In a small simulation with a true interaction of 0.50 (96 data sets of
1000 rows), the average estimates were:

| Variable with missing values | No product | Passive `XM` | Each arm separately |
|------------------------------|------------|--------------|---------------------|
| `M`                          | 0.38       | 0.38         | 0.50                |
| `Y`                          | 0.35       | 0.51         | 0.51                |
| both                         | 0.25       | 0.36         | 0.49                |

Two limits:

- **Another kind of treatment.** If `M` is complete, `XM` is an ordinary
  column and can be used to impute `Y`. If `M` has missing values, you
  need an imputation method that uses the outcome model itself, such as
  the one in the smcfcs package. We have not tested it with missingmed.
- **[`sensitivity_mnar()`](https://data-wise.github.io/missingmed/reference/sensitivity_mnar.md)
  stops on imputations joined this way.** It imputes again, and the
  joined object stores the settings of its first part only. If only `Y`
  has missing values, use an `XM` column in one `mice()` call instead,
  and `sensitivity_mnar(target = "Y")`. If `M` has missing values and
  the model has an interaction, missingmed has no valid sensitivity
  analysis yet.

Run enough iterations (`maxit`) in each arm before you join. Do not
continue a joined object with
[`mice::mice.mids()`](https://amices.org/mice/reference/mice.mids.html):
the extra iterations impute all rows without the split, and every later
result can be wrong, without an error.

[`vignette("mbco-mi")`](https://data-wise.github.io/missingmed/articles/mbco-mi.md)
runs an example.

## How many imputations

Use at least 20, and more when much information is missing. After
pooling, the `fmi` column of `pool(fit)@tidy_table` gives the share of
missing information for each coefficient. To see whether you have
enough, repeat the imputation with another seed and compare:

``` r

ci <- function(seed) {
  imp <- mice::mice(d, m = 20, method = "norm", printFlag = FALSE, seed = seed)
  infer(run(set_md_mediation(imp, Y ~ treat + M + base, M ~ treat + base,
    treatment = "treat", mediator = "M")), type = "mc")$CI
}
round(rbind(ci(1), ci(2)), 2)
#>      [,1] [,2]
#> [1,] 0.14 0.39
#> [2,] 0.15 0.38
```

If a second seed would change what you write, use more imputations.
[`?infer`](https://data-wise.github.io/missingmed/reference/infer.md)
gives the simulation results behind the advice, and warns about using
fewer than five.

## Check the imputations

**Warnings that mice stored.** `mice` can drop a predictor without
stopping, for example when two columns say the same thing. It keeps a
list. `NULL` means that nothing happened:

``` r

imp$loggedEvents
#> NULL
```

**Convergence.** The lines should mix freely, with no trend and no line
that stays apart from the others. If they still drift at the end, run
`mice` with a larger `maxit`:

``` r

plot(imp, c("M", "Y"), layout = c(2, 2))
```

![Trace plot of the mean and standard deviation of the imputed M and Y
over five iterations. The 20 lines cross freely and show no
trend.](imputation_files/figure-html/trace-1.png)

**Imputed against observed.** Imputed values should be believable: in
range, and of a similar shape. They need not match the observed ones.
`M` is missing more often for people with high stress, and those people
have higher values of `M`, so here the imputed values *should* sit a
little to the right:

``` r

mice::densityplot(imp, ~M)
```

![Density curves of M. The curves of the 20 imputed sets lie slightly to
the right of the curve of the observed values and have a similar
shape.](imputation_files/figure-html/density-1.png)

Look for a difference you cannot explain, or for impossible values such
as a negative count.

## Common mistakes

- **Leaving out the outcome**, or a covariate of the analysis.
- **Imputing once.** One filled-in dataset treats guesses as data, and
  the intervals come out too narrow.
- **Averaging the imputed datasets** and analyzing the average. Fit each
  one and pool, which is what
  [`run()`](https://data-wise.github.io/missingmed/reference/run.md) and
  [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
  do.
- **Imputing a 0/1 variable with the default method** when you plan to
  shift it later in a sensitivity analysis.
- **Forgetting the seed**, so nobody can reproduce the result. Pass
  `seed =` to
  [`mice::mice()`](https://amices.org/mice/reference/mice.html).

## Next

Give the result to
[`set_md_mediation()`](https://data-wise.github.io/missingmed/reference/set_md_mediation.md).
[`vignette("missingmed")`](https://data-wise.github.io/missingmed/articles/missingmed.md)
shows the steps and
[`vignette("worked-analysis")`](https://data-wise.github.io/missingmed/articles/worked-analysis.md)
a full analysis.

## Reference

van Buuren, S. (2018). *Flexible Imputation of Missing Data* (2nd ed.).
Chapman & Hall/CRC. <https://stefvanbuuren.name/fimd/>
