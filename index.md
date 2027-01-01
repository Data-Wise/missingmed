# missingmed

Do you have a mediation model and missing values? **missingmed** fits
the model to every imputed dataset, combines the fits with Rubin’s
rules, and gives an interval or a test for the indirect effect.

## Example

A treatment `X` may change an outcome `Y` through a mediator `M`, and a
fifth of the values of `M` are missing.

``` r

library(missingmed)

set.seed(1)
n <- 300
d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(n)
d$Y <- 0.4 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
d$M[sample(n, 60)] <- NA

# 1. Impute the missing values
imp <- mice::mice(d, m = 20, printFlag = FALSE, seed = 1)

# 2. Describe the model, fit it to each imputed dataset, and pool the fits
md  <- set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
                        treatment = "X", mediator = "M")
fit <- run(md)
res <- pool(fit)

# 3. Get a 95% interval for the indirect effect
infer(res, type = "mc")$CI
#> [1] 0.07981588 0.32299290
```

The interval runs from 0.08 to 0.32 and excludes zero, so the data
support an effect of `X` on `Y` through `M`. The true value in this
simulation is 0.20.

## Installation

``` r

install.packages(
  "missingmed",
  repos = c(
    "https://data-wise.r-universe.dev",
    "https://cloud.r-project.org"
  )
)
```

This installs the latest release from the [Data-Wise
r-universe](https://data-wise.r-universe.dev/missingmed), with the
medfit and RMediation it needs. See the
[changelog](https://data-wise.github.io/missingmed/news/index.html) for
release details.

To get the dependency versions that this release was tested with, use
pak:

``` r

# install.packages("pak")
options(repos = c(
  datawise = "https://data-wise.r-universe.dev",
  CRAN = "https://cloud.r-project.org"
))
pak::pak(c(
  "missingmed",
  "Data-Wise/medfit@v0.31.0",
  "S7@1.0.0",
  "RMediation=Data-Wise/rmediation@v1.13.0"
))
```

RMediation 1.12.0 or later is required. CRAN has 1.11.3; both commands
above install a newer one.

For the GitHub development branch, replace `"missingmed"` with
`"Data-Wise/missingmed@dev"`. On R 4.1, replace `"S7@1.0.0"` with
`"S7@0.2.2"`.

## Where to go next

| You want to | Read |
|----|----|
| Learn the steps | [Getting started](https://data-wise.github.io/missingmed/articles/missingmed.html) |
| Choose between imputation and weighting, or an interval and a test | [Choosing an analysis](https://data-wise.github.io/missingmed/articles/choosing-an-analysis.html) |
| Prepare the imputations | [Preparing the imputations](https://data-wise.github.io/missingmed/articles/imputation.html) |
| See a full analysis | [A worked analysis](https://data-wise.github.io/missingmed/articles/worked-analysis.html) |
| Test for no indirect effect (the MBCO test) | [Testing an indirect effect](https://data-wise.github.io/missingmed/articles/mbco-mi.html) |
| Use lavaan syntax or a latent mediator | [Structural equation models](https://data-wise.github.io/missingmed/articles/lavaan-sem.html) |
| Check how much the answer depends on “missing at random” | [Sensitivity analysis](https://data-wise.github.io/missingmed/articles/sensitivity-mnar.html) |
| Write up the results | [Writing up the results](https://data-wise.github.io/missingmed/articles/reporting.html) |
| Use it with medfit, or find the medfit version you need | [Using missingmed with medfit](https://data-wise.github.io/missingmed/articles/medfit-integration.html) |
| Understand an error or a warning | [When something fails](https://data-wise.github.io/missingmed/articles/troubleshooting.html) |

## Related packages

missingmed is part of the
[mediationverse](https://github.com/Data-Wise/mediationverse):

- [medfit](https://data-wise.github.io/medfit/) fits the models.
- [RMediation](https://data-wise.github.io/rmediation/) computes the
  interval for the indirect effect.
- [medsim](https://data-wise.github.io/medsim/) runs simulation studies.

## Citation

Cite the version you used:

``` r

citation("missingmed")
```

## License

GPL (\>= 3) · Davood Tofighi (<dtofighi@gmail.com>) · ORCID
0000-0001-8523-7776
