# Technical reference

The formulas behind missingmed: pooling, the Monte Carlo interval, the
treatment-by-mediator interaction, the MBCO test, the weights and the
shifts of the sensitivity analysis. To run an analysis you do not need
this page; start with
[`vignette("missingmed")`](https://data-wise.github.io/missingmed/articles/missingmed.md).
Topics that used to be here are [listed at the end](#moved-sections).

## Rubin’s rules

[`run()`](https://data-wise.github.io/missingmed/reference/run.md) fits
every imputed dataset, and
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
applies Rubin’s (1987) rules to the named coefficients. With estimates
\\Q_i\\ and covariance matrices \\U_i\\ from \\m\\ imputations,

\\ \bar Q = \tfrac1m\sum_i Q_i, \\ \\ \bar U = \tfrac1m\sum_i U_i, \\ \\
B = \tfrac{1}{m-1}\sum_i (Q_i-\bar Q)(Q_i-\bar Q)^\top, \\ \\ T = \bar
U + \left(1+\tfrac1m\right)B . \\

\\\bar U\\ is the sampling variance, \\B\\ is how much the imputations
disagree, and \\T\\ is the total. \\B/m\\ is added because \\\bar Q\\ is
an average of only \\m\\ values. These are the columns `var_w`, `var_b`
and `var_tot` of `res@tidy_table`.

Per coefficient, with \\\lambda = (1+\tfrac1m)B/T\\ and \\r =
(1+\tfrac1m)B/\bar U\\:

\\ \nu = \left(\frac{1}{\nu_m} +
\frac{1}{\nu\_{\text{obs}}}\right)^{-1}, \\ \\ \nu_m =
\frac{m-1}{\lambda^2}, \\ \\ \nu\_{\text{obs}} =
\frac{\nu\_{\text{com}}+1}{\nu\_{\text{com}}+3}\\\nu\_{\text{com}}(1-\lambda),
\\ \\ \text{fmi} = \frac{r + 2/(\nu+3)}{r+1}. \\

These are the degrees of freedom of Barnard and Rubin (1999).
\\\nu\_{\text{com}}\\ is the complete-data value of the model that the
coefficient belongs to: the mediator model for the `m_*` rows and `a`,
the outcome model for the `y_*` rows, `b` and `c_prime`. It is infinite
for a binomial or Poisson model, a nonlinear regmedint `yreg` and a
lavaan fit; then \\\nu = \nu_m\\. With one fit (\\m = 1\\, as under
weighting) \\B = 0\\, `riv` and `fmi` are 0 and \\\nu =
\nu\_{\text{com}}\\.

This code recomputes the `b` row by hand, and stops the build if the
package disagrees:

``` r

library(missingmed)
set.seed(8)
n <- 300
d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
d$M <- 0.5 * d$X + 0.4 * d$C + rnorm(n)
d$Y <- 0.2 * d$X + 0.3 * d$M + 0.3 * d$C + rnorm(n)
d$M[sample(n, 60)] <- NA
m <- 20
imp <- mice::mice(d, m = m, method = "norm", printFlag = FALSE, seed = 8)
fit <- run(set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
  treatment = "X", mediator = "M"
))
tab <- as.data.frame(missingmed::pool(fit)@tidy_table)
b <- tab[tab$term == "b", ]

Q <- vapply(fit@per_imputation, function(f) f@estimates[["b"]], numeric(1))
U <- vapply(fit@per_imputation, function(f) f@vcov["b", "b"], numeric(1))
total <- mean(U) + (1 + 1 / m) * var(Q)
lambda <- (1 + 1 / m) * var(Q) / total
r <- (1 + 1 / m) * var(Q) / mean(U)
nu_com <- n - 4 # intercept, X, M and C
nu_obs <- (nu_com + 1) / (nu_com + 3) * nu_com * (1 - lambda)
nu <- 1 / (lambda^2 / (m - 1) + 1 / nu_obs)
by_hand <- c(estimate = mean(Q), std_error = sqrt(total), df = nu,
  fmi = (r + 2 / (nu + 3)) / (r + 1))
stopifnot(all.equal(by_hand, unlist(b[names(by_hand)])))
round(by_hand, 3)
#>  estimate std_error        df       fmi 
#>     0.311     0.067   164.527     0.199
```

The p-values of the coefficients test one path at a time. Two small ones
are not a test of mediation, because the indirect effect is a product.

## The Monte Carlo interval

Rubin’s rules are linear in \\Q\\, and \\a b\\ is not. So
[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
pools \\a\\ and \\b\\, and `infer(type = "mc")` handles the product. It
draws

\\ a^\* = \bar a + \sqrt{T\_{aa}}\\t\_{\nu_a}, \\ \\ b^\* = \bar b +
\sqrt{T\_{bb}}\\t\_{\nu_b}, \\

with the pooled correlation of the two paths kept, and reads the
interval off the quantiles of \\a^\* b^\*\\. `draws = "normal"` uses
normal draws instead, as missingmed 0.11.5 and earlier did.
[`?infer`](https://data-wise.github.io/missingmed/reference/infer.md)
reports the simulations that compare the two.

## Treatment-by-mediator interaction

[*A worked
analysis*](https://data-wise.github.io/missingmed/articles/worked-analysis.html#a-treatment-by-mediator-interaction)
shows how to use it. With \\M = \beta_0 + aX + \sum_k \beta_k C_k +
e_M\\ and \\Y = \gamma_0 + c'X + bM + \theta_3 XM + \dots + e_Y\\, the
effect of a one-unit increase in \\X\\ through \\M\\, with \\X\\ held at
\\x\\ in the outcome model, is

\\ a\\(b + \theta_3 x). \\

The interval draws \\a\\ and \\b + \theta_3 x\\. The variance and the
degrees of freedom of the sum come from its own between-imputation and
total variance. The block of \\T\\ for \\(a, b, \theta_3)\\ is not
block-diagonal: both models are fitted to the same completed datasets,
so their estimates move together across imputations.

### The four-way decomposition, pooled

medfit returns an `InteractionMediationData` per imputation, carrying
the four-way decomposition (VanderWeele 2014):

| Component | Formula |
|----|----|
| controlled direct effect | \\\text{cde} = c' + \theta_3 m^\*\\ |
| reference interaction | \\\text{int\\ref} = \theta_3 (m\_{\text{ref}} - m^\*)\\ |
| mediated interaction | \\\text{int\\med} = \theta_3 a\\ |
| pure indirect effect | \\\text{pie} = a b\\ |

with \\\text{nde} = \text{cde} + \text{int\\ref}\\, \\\text{nie} =
\text{int\\med} + \text{pie}\\, and the total effect their sum. \\m^\*\\
is the mediator level at which the CDE is evaluated (medfit’s default is
0). \\m\_{\text{ref}} = \beta_0 + \sum_k \beta_k \bar C_k\\ is the
mediator’s expected value at the reference treatment level with
covariates at their means.

[`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
does **not** average these components one by one. It recomputes all of
them from one pooled reference profile:

1.  \\a, b, c', \theta_3\\ are the Rubin estimates \\\bar Q\\.
2.  \\m^\*\\ must be the same in every imputation; otherwise
    [`pool()`](https://data-wise.github.io/missingmed/reference/pool.md)
    stops, because the decompositions refer to different mediator
    levels.
3.  \\m\_{\text{ref}}\\ changes across imputations whenever a covariate
    is imputed, since \\\bar C_k\\ is a mean over the completed data. It
    is pooled as the mean of the per-imputation values. Each value is
    read back from medfit’s own `int_ref` as \\m^\* +
    \text{int\\ref}/\theta_3\\. When an imputation’s \\\theta_3\\ is
    exactly 0, `int_ref` carries no information about
    \\m\_{\text{ref}}\\, and it is rebuilt from \\\beta_0\\ and the
    covariate means medfit stores (medfit \>= 0.4.0).
4.  \\\text{int\\ref} = \bar\theta_3(\bar m\_{\text{ref}} - m^\*)\\, and
    the other components follow from the formulas above.

The mean of the per-imputation `int_ref` values would be the mean of the
products \\\theta\_{3,i}\\ m\_{\text{ref},i}\\. That is not
\\\bar\theta_3 \bar m\_{\text{ref}}\\, and the pooled object would then
fail medfit’s own identities (for example \\\text{nde} = \text{cde} +
\text{int\\ref}\\ built from pooled parts). Recomputing from one profile
keeps every identity exact.

### Standard errors of the effects

For the variances, \\m\_{\text{ref}}\\ is pooled like a coefficient. In
imputation \\i\\ it is \\w_i^\top Q_i\\, where \\w_i\\ has 1 on
\\\beta_0\\ and \\\bar C\_{k,i}\\ on \\\beta_k\\; the mean of an offset
is added. Rubin’s rules are applied to \\(Q, m\_{\text{ref}})\\, with
within-imputation covariance

\\ \begin{pmatrix} U_i & U_i w_i \\ w_i^\top U_i & w_i^\top U_i w_i
\end{pmatrix}. \\

The delta method at the pooled values then gives the variances of the
effects. So the between-imputation variance of \\m\_{\text{ref}}\\
counts. The covariate means of each completed dataset are treated as
known: the standard errors include the uncertainty from imputing the
covariates, not the sampling variance of their means.

With `engine = "regmedint"` the effects and their covariance come from
regmedint, and Rubin’s rules are applied to them directly.

In the tidy table, the `theta3` row takes the df of its source row
(`y_X:M`), and `b0` that of `m_(Intercept)`, like the `a`, `b` and
`c_prime` aliases. The effect rows use the smaller \\\nu\_{\text{com}}\\
of the two models. `int_med`, `pie` and `nie` are products of
coefficients, so they have no Wald test or interval.
`infer(type = "mc")` gives their intervals: with `treatment_level = 1`
for `nie`, `treatment_level = 0` for `pie`, and `effect = "int_med"` for
`int_med`, which draws \\a\\ and \\\theta_3\\.

## The MBCO test

[*Testing an indirect
effect*](https://data-wise.github.io/missingmed/articles/mbco-mi.html)
shows how to use and read it. The test is of \\H_0: a b = 0\\. Because
\\a b = 0\\ exactly when \\a = 0\\ or \\b = 0\\, the best fit under the
null is the better of two fits, one per branch:

\\ T = 2\left\[\ell\_{\text{full}} - \max(\ell\_{a=0},\\
\ell\_{b=0})\right\]. \\

With an `X:M` term the second branch is \\b = \theta_3 = 0\\, which
removes two parameters instead of one.

The maximum is not linear, so this statistic cannot be computed from
pooled estimates: one imputation may favor \\a = 0\\ and another \\b =
0\\. The test therefore keeps every fit and pools the statistics with
the D4 rule (Chan & Meng, 2022; Grund et al., 2023). With \\K\\
imputations and \\k\\ parameters removed by the null,

\\ d_S = \frac{\text{LRT(stacked data)}}{K}, \\ \\ r_4 = \max\\\left(0,
\tfrac{K+1}{k(K-1)}(\bar d - d_S)\right), \\ \\ D_4 = \frac{d_S}{k(1 +
r_4)} \sim F\_{k,\nu}, \\ \\ \nu = k(K-1)\left(1 +
\frac{1}{r_4}\right)^2, \\

where \\\bar d = K^{-1}\sum_i d_i\\. The average \\\bar d\\ is too
optimistic, because each \\d_i\\ treats its imputed data as real. For
example, with \\K = 3\\, \\k = 1\\, \\\bar d = 7.5\\ and \\d_S = 6\\:
\\r_4 = 3\\, \\D_4 = 1.5\\, \\\nu = 3.56\\ and \\p = 0.30\\. Reading the
average 7.5 as a chi-square statistic would give \\p = 0.006\\.

`ariv` sets which \\d_i\\ enter. Let \\B\\ be the branch that the
stacked fit chose. Then

\\ d\_{i}^{\text{fixed}} = 2\left\[\ell\_{\text{full}, i} - \ell\_{B,
i}\right\], \\ \\ d\_{i}^{\text{own}} = 2\left\[\ell\_{\text{full}, i} -
\max(\ell\_{a=0, i},\\ \ell\_{b=0, i})\right\]. \\

`"fixed"`, the default, holds every imputation to the same constraint,
and so to the same \\k\\. `"own"` stops when the branches remove
different numbers of parameters.

## Inverse probability weights

[*Inverse probability
weighting*](https://data-wise.github.io/missingmed/articles/ipw-weighting.html)
shows how to use it. There is one weighted fit, so \\m = 1\\, \\B = 0\\
and \\T = \bar U\\.

Let \\R = 1\\ mark a complete case over the model variables.

- **Sequential (chain-rule) factorization (default, and a named list).**
  With incomplete variables \\V_1, V_2, \dots\\ in a given order,
  \\P(\text{complete}\mid Z)\\ \\= P(V_1\text{ obs}\mid Z)\\ \\\times\\
  P(V_2\text{ obs}\mid V_1\text{ obs}, Z)\\ \\\times \cdots\\, each
  factor a logistic model fitted on the rows where the earlier variables
  are observed. It is an identity, so it is correct whenever each factor
  is logistic, whether the variables go missing separately, together or
  one after another. A factor observed on every fitted row (the second
  variable under simultaneous missingness) is 1 and fits no model.
  `weight_formula = NULL` orders the variables by ascending share of
  missing values (ties in model-variable order) and predicts with the
  **fully observed** model variables (the MAR drivers); a list gives the
  order and the predictors. It is the standard factorization for
  monotone missingness (Robins, Rotnitzky and Zhao 1994, section 7.1;
  Seaman and White 2013, section 2.3, equations 4 and 5). For one fixed
  order it is an “observed past” missingness process, which Robins and
  Gill (1997, section 9) show is a randomized monotone missingness
  process. The order is an assumption: if the true order differs from
  subject to subject, the probability of being complete is a sum over
  orders, not one product (Robins and Gill 1997, section 4). The order
  matters when the factors are not all logistic. Under a monotone
  dropout the factor of the variable that drops out second is logistic
  given the first; in the reversed order the first factor is the
  probability that both are observed, a product of two logistic
  probabilities, which is not.
- **Joint complete-case model (a single `formula`).** One model,
  \\\text{logit }P(R=1\mid Z)\\, with the formula’s predictors. Correct
  when the incomplete variables go missing together or only one is
  incomplete; biased at any \\n\\ when they go missing separately,
  because \\P(R=1\mid Z)\\ is then a product of logistics.
- The earlier marginal form (each variable on **all** rows, weights from
  the product) is not offered: it is biased at any \\n\\ when the
  variables go missing together or one after another.

**What is assumed.** With the default predictors, and with any formula
built from fully observed variables (the advice throughout), the
probability of being complete is assumed to depend on the fully observed
model variables only, not on the observed values of the other incomplete
variables. This is the usual restriction (Seaman and White 2013,
appendix 2: “commonly restricted to fully observed predictors”). For
non-monotone data it is strictly stronger than missing at random, where
the probability of a pattern may depend on any variable observed in that
pattern (Sun and Tchetgen Tchetgen 2018, section 3.1 of the arXiv
version). Modeling that general case is hard (Robins and Gill 1997; Sun
and Tchetgen Tchetgen 2018) and is not attempted here.

**Stabilized weights** (`weight_stabilize = TRUE`, default) use a
treatment-only numerator to reduce variance. The numerator needs no
correct model of its own; the stabilized estimator is consistent when
the outcome (mean) regression is correct (Seaman and White 2013, section
6): \\ w_i = \frac{\hat P(R=1\mid X_i)}{\hat P(R=1\mid Z_i)} . \\

`weight_trim` caps the weights at an upper quantile of the untrimmed
weights of the complete cases; 1 disables it. A constant factor in the
weights does not change a weighted regression. A cap does, because it
changes only the largest weights, and those belong to the cases that
stand in for the most missing people.

### Variance: sandwich vs model

`se_type = "sandwich"`, the default, uses
[`sandwich::vcovHC()`](https://zeileis.codeberg.page/sandwich/reference/vcovHC.html).
The model-based variance of a weighted fit reads the weights as known
inverse error variances, which they are not. Neither accounts for having
estimated the weights; see [*Inverse probability
weighting*](https://data-wise.github.io/missingmed/articles/ipw-weighting.html#standard-errors).

## Shifts in the sensitivity analysis

[*Sensitivity
analysis*](https://data-wise.github.io/missingmed/articles/sensitivity-mnar.html)
shows how to use it and how to choose the shifts.

Delta-adjusted imputation in the pattern-mixture sense (van Buuren,
*FIMD* §9.2; Leacy et al. 2017). Per rung: re-impute with the shift
applied, then run the existing pipeline unchanged.

For a **continuous** target the canonical procedure imputes under MAR
and then adds the constant to the imputed values (Hayati Rezvan et
al. 2018). For a **binary** target an additive shift on a drawn 0 or 1
is meaningless; the shift belongs on the imputation model’s linear
predictor instead. Which construction runs depends on the target’s
imputation method:

| Baseline method | Mechanism (`@mechanism_used`) | Delta scale |
|----|----|----|
| `norm`, with a `ums` string | `mnar.norm` — `mice`’s NARFCS method, via `blots` | raw units of the target |
| `logreg` (binary) | `mnar.logreg`, via `blots` | **log-odds** |
| `norm` with a numeric `delta`; `pmm`, `norm.nob`, `norm.boot`, `cart`, … | `post` — shift the drawn values | raw units of the target |
| `logreg.boot`, `polyreg`, `polr`, `lda` | refused | — |

NARFCS is Tompsett et al. (2018); the `mice` methods are
Moreno-Betancur, van Buuren & White (2020). For a constant delta on a
`norm` target the first and third rows would give **identical draws** —
the offset is a scalar added to a normal draw’s linear predictor, which
is arithmetically the same as adding it to the draw — so a numeric
`delta` stays on `post`, and `mnar.norm` is used only where it adds
something: a covariate-varying `ums`. Only an *exact* method match is
delegated: swapping `norm.boot` for `mnar.norm`, say, would change the
imputation method itself, and `delta = 0` would stop reproducing the MAR
analysis. [`print()`](https://rdrr.io/r/base/print.html) and
[`tidy()`](https://generics.r-lib.org/reference/tidy.html) state the
mechanism and scale that ran.

A delegated target also accepts a **covariate-varying** delta through
`ums`, passed verbatim to NARFCS: `ums = c("0", "1 + 0.5*C")` offsets
each row by \\1 + 0.5\\C\\. A string grid has no numeric ordering, so
[`summary()`](https://rdrr.io/r/base/summary.html) does not compute a
tipping point for it.

Re-imputation rebuilds from the `mids` object’s **stored settings**,
never from its recorded `call` — a `mids` built inside a function stores
a call referencing that function’s local variables, which does not
resolve anywhere else.

### Limitations

| Limitation | Status |
|----|----|
| `method = "ipw"` | Errors. IPW has no imputations to shift; a weighting analogue is a different method with a different parameter. |
| Binary 0/1 targets whose imputations are 0/1 | Errors (`pmm`, `cart`, `sample`, …): an added delta turns 0/1 into 1/2. Re-impute with `logreg`. A normal-model (`norm*`) imputation is continuous and is allowed; keep its raw-scale delta small and check `msp`. |
| Categorical targets | Binary via `logreg` only. `polyreg`/`polr`/`lda` error — `mice` has no NARFCS method for them — and so does `logreg.boot`. For a factor, a positive delta makes the second level more likely if it is an ordered factor or the levels are in alphabetical order. If not, `mice` may shift the first one: such a mediator is refused (except with `engine = "lavaan"`), and for another target check that `msp` rises with delta (`msp` is for the first target only). |
| `pmm` targets | Allowed, with a message: shifted values may leave the observed range `pmm` otherwise guarantees. |
| Imputation-model compatibility | **Assumed, not checked.** The `mids` arrives pre-built; if its imputation model is incompatible with the mediation model, the curve confounds departure-from-MAR with misspecification. `smcfcs` is the upstream fix. |
| Finding the `delta` that gives a chosen `msp` | Not implemented (Tompsett et al. 2018, §8, describe a search). Try values and read `msp`. |

## Moved sections

| Topic | Now in |
|----|----|
| Architecture: the classes and verbs | [*S7 classes and methods*](https://data-wise.github.io/missingmed/articles/classes_methods.html) |
| What missingmed expects of medfit and RMediation | [*S7 classes and methods*](https://data-wise.github.io/missingmed/articles/classes_methods.html#contracts-with-medfit-and-rmediation) |
| Design decisions | [*S7 classes and methods*](https://data-wise.github.io/missingmed/articles/classes_methods.html#design-decisions) |
| Which interactions are refused | [*Supported models*](https://data-wise.github.io/missingmed/articles/supported-models.html) |
| The scale of the effect in binary and count models | [*Reading the pooled results*](https://data-wise.github.io/missingmed/articles/reading-results.html#binary-and-count-models) |
| The warning about non-integer successes | [*When something fails*](https://data-wise.github.io/missingmed/articles/troubleshooting.html) |
| Choosing `delta`, tipping points, binary targets | [*Sensitivity analysis*](https://data-wise.github.io/missingmed/articles/sensitivity-mnar.html#choosing-the-range) |
| Common confusions | [*Sensitivity analysis*](https://data-wise.github.io/missingmed/articles/sensitivity-mnar.html) and [*Inverse probability weighting*](https://data-wise.github.io/missingmed/articles/ipw-weighting.html) |

## References

- Barnard, J., & Rubin, D. B. (1999). Small-sample degrees of freedom
  with multiple imputation. *Biometrika*, *86*(4), 948–955.
- Rubin, D. B. (1987). *Multiple Imputation for Nonresponse in Surveys*.
  Wiley.
- VanderWeele, T. J. (2014). A unification of mediation and interaction:
  a 4-way decomposition. *Epidemiology*, 25(5), 749–761.
- Chan, K. W., & Meng, X.-L. (2022). Multiple improvements of multiple
  imputation likelihood ratio tests. *Statistica Sinica*.
- Grund, S., Lüdtke, O., & Robitzsch, A. (2023). Pooling methods for
  likelihood ratio tests in multiply imputed data sets. *Psychological
  Methods*, *28*(5), 1207–1221.
- Robins, J. M., & Gill, R. D. (1997). Non-response models for the
  analysis of non-monotone ignorable missing data. *Statistics in
  Medicine*, 16(1), 39–56.
- Robins, J. M., Rotnitzky, A., & Zhao, L. P. (1994). Estimation of
  regression coefficients when some regressors are not always observed.
  *Journal of the American Statistical Association*, 89(427), 846–866.
  <https://doi.org/10.1080/01621459.1994.10476818>
- Seaman, S. R., & White, I. R. (2013). Review of inverse probability
  weighting for dealing with missing data. *Statistical Methods in
  Medical Research*, 22(3), 278–295.
- Sun, B., & Tchetgen Tchetgen, E. J. (2018). On inverse probability
  weighting for nonmonotone missing at random data. *Journal of the
  American Statistical Association*, 113(521), 369–379. Section numbers
  cited here are those of the arXiv version,
  [arXiv:1411.5310](https://arxiv.org/abs/1411.5310).
- van Buuren, S. *Flexible Imputation of Missing Data*, 2nd ed., §9.2
  (delta adjustment).
- Leacy, F. P., Floyd, S., Yates, T. A., & White, I. R. (2017). Analyses
  of sensitivity to the missing-at-random assumption using multiple
  imputation with delta adjustment. *American Journal of Epidemiology*,
  185(4), 304-315.
- Tompsett, D. M., Leacy, F., Moreno-Betancur, M., Heron, J., &
  White, I. R. (2018). On the use of the not-at-random fully conditional
  specification (NARFCS) procedure in practice. *Statistics in
  Medicine*, 37(15), 2338-2353.
- Hayati Rezvan, P., Lee, K. J., & Simpson, J. A. (2018). Sensitivity
  analysis within the multiple imputation framework using
  delta-adjustment. *Longitudinal and Life Course Studies*, 9(3),
  259-278.
