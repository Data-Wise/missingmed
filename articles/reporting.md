# Writing up the results

This page turns a finished analysis into text for a paper: a methods
paragraph, a results paragraph, a table and a checklist. It ends with
short answers to questions that reviewers ask. Every estimate and
percentage in the example text is filled in by the code on this page.

## The analysis

It is the one from [*A worked
analysis*](https://data-wise.github.io/missingmed/articles/worked-analysis.md):
a randomized program (`treat`), a mediator `M` with missing values and
an outcome `Y`, adjusted for two covariates measured before
randomization.

``` r

library(missingmed)

n <- 600
set.seed(4021)
base <- rnorm(n)
hard <- rnorm(n)
treat <- rbinom(n, 1, 0.5)
M <- 0.35 * treat + 0.30 * base - 0.20 * hard + rnorm(n)
Y <- 0.30 * M + 0.10 * treat + 0.40 * base + 0.25 * hard + rnorm(n)
d <- data.frame(treat, base, hard, M, Y)
set.seed(77)
d$M[runif(n) < plogis(-1.4 + 0.6 * base + 0.4 * treat + 0.3 * hard)] <- NA

imp <- mice::mice(d, m = 20, method = "pmm", printFlag = FALSE, seed = 2718)
md <- set_md_mediation(imp,
  formula_y = Y ~ treat + M + base + hard,
  formula_m = M ~ treat + base + hard,
  treatment = "treat", mediator = "M", conf_int = TRUE
)
fit <- run(md)
res <- pool(fit)
set.seed(1)
interval <- infer(fit, type = "mc")
test <- infer(fit, type = "mbco")
sens <- sensitivity_mnar(md, delta = c(0, -0.5, -1, -1.5, -2), n.mc = 2e4)
```

Collect the numbers once and use them everywhere, so the text and the
table cannot disagree:

``` r

f2 <- function(x) formatC(x, format = "f", digits = 2)
f3 <- function(x) formatC(x, format = "f", digits = 3)
ci <- function(low, high, f = f2) paste0("[", f(low), ", ", f(high), "]")
p_text <- function(p) if (p < 0.001) "p < .001" else paste("p =", sub("^0", "", f3(p)))

path <- as.data.frame(res@tidy_table)
rownames(path) <- path$term
ab <- path["a", "estimate"] * path["b", "estimate"]
miss <- round(100 * mean(is.na(d$M)))
curve <- as.data.frame(tidy(sens))
tip <- summary(sens)$tipping
last_ok <- curve[curve$conf_low > 0, ]
last_ok <- last_ok[nrow(last_ok), ]
```

## Methods paragraph

> The mediator was missing for 26% of the 600 participants; no other
> variable had missing values. We used multiple imputation, assuming the
> values were missing at random given the treatment, both baseline
> covariates and the outcome. We created 20 imputed datasets with
> predictive mean matching in the R package mice (version 3.20.0); the
> imputation model included the outcome. In each dataset we regressed
> the mediator on treatment and both covariates, and the outcome on
> treatment, the mediator and both covariates. Estimates were combined
> with Rubin’s rules in the R package missingmed (version 0.15.2). The
> indirect effect is the product of the treatment-to-mediator path (*a*)
> and the mediator-to-outcome path (*b*). We report a 95% Monte Carlo
> confidence interval for it, and test whether it is zero with the
> model-based constrained optimization test, pooled across imputations
> with the D4 method (`ariv = "fixed"`). To see how much the result
> depends on the missing-at-random assumption, we repeated the analysis
> with the imputed mediator values lowered by 0.5, 1, 1.5 and 2 points.

If you used weighting instead, replace the imputation sentences with
this one, and say whether you capped the weights (`weight_trim`):

> We analyzed participants with complete data, weighted by the inverse
> of their estimated probability of being complete given *\[the
> variables in the weight model\]*, with stabilized weights and robust
> standard errors.

## Results paragraph

> The program raised the mediator (*a* = 0.29, 95% CI \[0.11, 0.47\]),
> and higher mediator values went with higher outcomes after adjustment
> for treatment and both covariates (*b* = 0.33, 95% CI \[0.25, 0.42\]).
> The indirect effect was 0.095, 95% Monte Carlo CI \[0.033, 0.166\].
> The test rejected the hypothesis of no indirect effect, D4 = 9.23,
> F(1, 459.2), p = .003. The interval excluded zero when the imputed
> mediator values were lowered by up to 1.5 points, and included zero
> when they were lowered by 2 points, which put their mean 1.82 points
> below the mean of the observed values.

End that paragraph with your judgment: is a difference that large
believable in your study? The software cannot say.

## Table

``` r

row <- function(label, t) {
  data.frame(
    Effect = label, Estimate = f3(path[t, "estimate"]), SE = f3(path[t, "std_error"]),
    CI = ci(path[t, "conf_low"], path[t, "conf_high"], f3),
    p = sub("^p (= )?", "", p_text(path[t, "p_value"]))
  )
}
tab <- rbind(
  row("Treatment to mediator (a)", "a"),
  row("Mediator to outcome (b)", "b"),
  row("Direct effect", "c_prime"),
  data.frame(
    Effect = "Indirect effect (a x b)", Estimate = f3(ab), SE = f3(interval$SE),
    CI = ci(interval$CI[1], interval$CI[2], f3), p = sub("^p (= )?", "", p_text(test["p"]))
  )
)
knitr::kable(tab, col.names = c("Effect", "Estimate", "SE", "95% CI", "p"),
  align = "lrrrr")
```

| Effect                    | Estimate |    SE |            95% CI |       p |
|:--------------------------|---------:|------:|------------------:|--------:|
| Treatment to mediator (a) |    0.287 | 0.092 |  \[0.106, 0.468\] |    .002 |
| Mediator to outcome (b)   |    0.332 | 0.043 |  \[0.248, 0.416\] | \< .001 |
| Direct effect             |    0.076 | 0.081 | \[-0.084, 0.235\] |    .351 |
| Indirect effect (a x b)   |    0.095 | 0.034 |  \[0.033, 0.166\] |    .003 |

*Note.* n = 600, 20 imputations. The first three rows use Rubin’s rules
with t intervals. The indirect effect has a Monte Carlo interval, and
its p-value comes from the pooled constrained optimization test.

Add the sensitivity curve, here or in a supplement. Report every shift
you tried:

``` r

knitr::kable(
  data.frame(
    shift = curve$M, difference = f2(curve$msp),
    estimate = f3(curve$estimate), ci = ci(curve$conf_low, curve$conf_high, f3)
  ),
  col.names = c("Shift", "Imputed minus observed mean", "Indirect effect", "95% CI"),
  align = "rrrr"
)
```

| Shift | Imputed minus observed mean | Indirect effect |            95% CI |
|------:|----------------------------:|----------------:|------------------:|
|   0.0 |                        0.18 |           0.096 |  \[0.034, 0.166\] |
|  -0.5 |                       -0.32 |           0.085 |  \[0.026, 0.152\] |
|  -1.0 |                       -0.82 |           0.069 |  \[0.015, 0.131\] |
|  -1.5 |                       -1.32 |           0.053 |  \[0.005, 0.109\] |
|  -2.0 |                       -1.82 |           0.039 | \[-0.003, 0.089\] |

## Checklist

**Missing data**

How much is missing, for each variable

Why it may be missing, and the assumption you made (missing at random)

The imputation method, the number of imputations and every variable in
the imputation model, the outcome and any auxiliary variables included;
or the variables in the weight model and whether you capped the weights

**Model**

Both regressions, with all covariates

Whether you allowed a treatment-by-mediator interaction. If you did, the
treatment level at which you report the indirect effect

What you assume about confounding of the mediator and the outcome

**Results**

Both paths, the direct effect and the indirect effect, each with an
interval

The kind of interval (Monte Carlo) and its level

For the test: D4, both degrees of freedom, the p-value and the `ariv`
setting

For a binary or count model: that the indirect effect is a product of
paths, each on the scale of its own model (log-odds, log or mean)

The whole sensitivity curve, not only the shift where the conclusion
changes

**Software**

R, mice and missingmed versions, and the seeds. `citation("missingmed")`
gives the reference

AGReMA (Lee et al., 2021) is a reporting guideline for mediation
analyses, and Sterne et al. (2009) cover multiple imputation.

## Wording to avoid

| Avoid | Why | Write instead |
|----|----|----|
| “The data were missing at random” | It is an assumption; the data cannot show it | “We assumed the data were missing at random given …” |
| “There was no mediation (p = .20)” | A large p-value is not evidence of no effect | “The interval ran from … to …, so the data do not settle the direction” |
| “M causes the effect of the program” | Randomizing the program does not randomize the mediator | “Consistent with an effect through M, if no unmeasured variable affects both M and Y” |
| “Results were robust to missing data” | It depends on how large a departure you tried | “The interval excluded zero for shifts up to …” |
| “The indirect effect was 0.10 percentage points” for a binary outcome | The product is on the log-odds scale | “… 0.10 on the log-odds scale” |

## Questions reviewers ask

**Why is the outcome in the imputation model?** Without it, imputed
mediator values have no relation to the outcome, and the *b* path is
pulled toward zero. See [*Preparing the
imputations*](https://data-wise.github.io/missingmed/articles/imputation.html#what-goes-wrong-without-the-outcome).

**Are the data really missing at random?** Nobody can test that from the
data. Say which variables you conditioned on and why they are enough,
and point to the sensitivity curve. See [*Sensitivity
analysis*](https://data-wise.github.io/missingmed/articles/sensitivity-mnar.md).

**Are 20 imputations enough?** Repeat the analysis with another seed and
report whether the conclusion moved. See [*How many
imputations*](https://data-wise.github.io/missingmed/articles/imputation.html#how-many-imputations).

**Why not analyze the complete cases?** It uses only 74% of the sample
here, and it can be biased when the reason for missing values is related
to the variables in the model.

**Why this interval and not estimate ± 1.96 SE?** The indirect effect is
a product of two estimates, and its sampling distribution is usually
skewed. The Monte Carlo interval follows that shape.

**The interval excludes zero, but the test is not significant (or the
reverse). Which is right?** They are different methods and can disagree
near the threshold. Decide before the analysis which one is primary, and
report both. See [*Testing an indirect
effect*](https://data-wise.github.io/missingmed/articles/mbco-mi.md).

**Is the indirect effect causal?** Only under assumptions that no
software checks: no unmeasured confounding of treatment and mediator,
treatment and outcome, or mediator and outcome, and no confounder of the
mediator and outcome that the treatment itself affects. Randomizing the
treatment takes care of the first two only.

## References

- Lee, H., Cashin, A. G., Lamb, S. E., et al. (2021). A guideline for
  reporting mediation analyses of randomized trials and observational
  studies: The AGReMA statement. *JAMA*, *326*(11), 1045–1056.
  <https://doi.org/10.1001/jama.2021.14075>
- Sterne, J. A. C., White, I. R., Carlin, J. B., et al. (2009). Multiple
  imputation for missing data in epidemiological and clinical research:
  Potential and pitfalls. *BMJ*, *338*, b2393.
  <https://doi.org/10.1136/bmj.b2393>
