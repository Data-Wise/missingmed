# missingmed <a href="https://data-wise.github.io/missingmed/"><img src="man/figures/logo.png" align="right" height="139" alt="missingmed website" /></a>

<!-- badges: start -->
**Install and cite:**
[![r-universe version](https://data-wise.r-universe.dev/badges/missingmed)](https://data-wise.r-universe.dev/missingmed)
[![GitHub release](https://img.shields.io/github/v/release/Data-Wise/missingmed)](https://github.com/Data-Wise/missingmed/releases/latest)
[![License: GPL v3](https://img.shields.io/badge/license-GPL_v3-blue.svg)](https://www.gnu.org/licenses/gpl-3.0.html)<br>
**Health:**
[![Lifecycle: experimental](https://img.shields.io/badge/lifecycle-experimental-orange.svg)](https://lifecycle.r-lib.org/articles/stages.html#experimental)
[![Repo status: active](https://www.repostatus.org/badges/latest/active.svg)](https://www.repostatus.org/#active)
[![R-CMD-check](https://github.com/Data-Wise/missingmed/actions/workflows/check.yml/badge.svg?branch=main)](https://github.com/Data-Wise/missingmed/actions/workflows/check.yml)
[![Website](https://github.com/Data-Wise/missingmed/actions/workflows/pkgdown.yaml/badge.svg?branch=main)](https://data-wise.github.io/missingmed/)
[![Commits since release](https://img.shields.io/github/commits-since/Data-Wise/missingmed/latest/dev)](https://github.com/Data-Wise/missingmed/commits/dev)
<!-- badges: end -->

## Overview

Do you have a mediation model and missing values? **missingmed** fits the model to
every imputed dataset, combines the fits with Rubin's rules, and gives an interval or
a test for the indirect effect.

It offers:

* **Multiple imputation** (`method = "mi"`) — pools per-imputation fits with
  Rubin's rules.
* **Inverse-probability weighting** (`method = "ipw"`) — reweights complete cases
  (stabilized weights, trimming, HC sandwich SEs).
* **Structural equation models** (`engine = "lavaan"`) — give lavaan syntax in
  `model`, including a latent mediator; works with both estimators. The MBCO
  test needs multiply imputed data and maximum likelihood.
* **Sensitivity to missing not at random** (`sensitivity_mnar()`) — repeats the
  analysis with the imputed values shifted, giving a sensitivity curve.

New to the package? Start with
[*Choosing an analysis*](https://data-wise.github.io/missingmed/articles/choosing-an-analysis.html).
Already use medfit? See
[*Using missingmed with medfit*](https://data-wise.github.io/missingmed/articles/medfit-integration.html),
which also says which medfit version you need.

For the indirect effect it gives a **Monte Carlo confidence interval** and the
**MBCO test**, a likelihood-ratio test of no indirect effect. The indirect effect is
zero when either path is zero, and the test allows for both.

## Installation

Install the [current release from Data-Wise R-universe](https://data-wise.r-universe.dev/missingmed)
with the tested dependency versions below. See the
[changelog](https://data-wise.github.io/missingmed/news/index.html) for release details.

```r
# install.packages("pak")
options(repos = c(
  datawise = "https://data-wise.r-universe.dev",
  CRAN = "https://cloud.r-project.org"
))
pak::pak(c(
  "missingmed",
  "Data-Wise/medfit@v0.28.0",
  "S7@1.0.0",
  "RMediation=Data-Wise/rmediation@v1.12.2"
))
```

RMediation 1.12.0 or later is required. CRAN has 1.11.3, so install RMediation
from GitHub, as above.

For the GitHub development branch, replace `"missingmed"` with
`"Data-Wise/missingmed@dev"`. On R 4.1, replace `"S7@1.0.0"` with
`"S7@0.2.2"`.

## The pipeline

```
set_md_mediation()  ->  run()          ->  pool()             ->  infer()
   MDMediationData       MDMediationFit     MDMediationResult      CI / MBCO
```

```r
library(missingmed)

# Simulated data: X -> M -> Y with a confounder C, and missing values in M
set.seed(1)
n <- 300
d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(n)
d$Y <- 0.4 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
d$M[sample(n, 60)] <- NA

imp <- mice::mice(d, m = 20, printFlag = FALSE, seed = 1)

md  <- set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
                        treatment = "X", mediator = "M")  # method = "mi" (default)
res <- pool(run(md))

infer(res, type = "mc")    # Monte Carlo interval for the indirect effect
infer(run(md), type = "mbco", ariv = "fixed")  # D4-stacked MBCO test of H0: ab = 0
```

Inverse probability weighting takes the incomplete data frame itself:

```r
md_ipw <- set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
                           treatment = "X", mediator = "M", method = "ipw")
infer(pool(run(md_ipw)), type = "mc")
```

See `vignette("missingmed")` to get started, `vignette("mbco-mi")` for why MBCO
needs the per-imputation fits, and `vignette("technical")` for the full design,
contracts, and methodology.

## Ecosystem

missingmed is part of the [mediationverse](https://github.com/Data-Wise/mediationverse):

* [medfit](https://data-wise.github.io/medfit/) fits the models.
* [RMediation](https://data-wise.github.io/rmediation/) computes the interval for
  the indirect effect.
* [medsim](https://data-wise.github.io/medsim/) runs simulation studies.

## Citation

Cite the version you used:

```r
citation("missingmed")
```

## License

GPL (>= 3) · Davood Tofighi (dtofighi@gmail.com) · ORCID 0000-0001-8523-7776
