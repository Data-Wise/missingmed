# medfit after 0.26.0 records how each lm() or glm() model was fitted, in the property `equations`
# (Data-Wise/medfit#790). It describes one fit, so a pooled object must not carry one.

record_of <- function(x) if (S7::prop_exists(x, "equations")) x@equations

skip_without_record <- function() {
  skip_if_not("equations" %in% names(medfit::MediationData@properties),
              "this medfit does not record how each model was fitted")
}

record_data <- function() {
  withr::with_seed(790, {
    n <- 120
    d <- data.frame(X = stats::rbinom(n, 1, 0.5), C = stats::rnorm(n))
    d$M <- 0.5 * d$X + 0.3 * d$C + stats::rnorm(n)
    d$Y <- 0.3 * d$M + 0.2 * d$X + stats::rnorm(n)
    d$M[sample(n, 25)] <- NA
    d
  })
}

record_run <- function(formula_y, ...) {
  imp <- mice::mice(record_data(), m = 3, method = "norm", printFlag = FALSE, seed = 1)
  run(set_md_mediation(imp, formula_y, M ~ X + C, treatment = "X", mediator = "M", ...))
}

test_that("a pooled object carries no record of one imputation's fit", {
  for (fy in list(Y ~ X + M + C, Y ~ X * M + C)) {
    pooled <- missingmed::pool(record_run(fy))@pooled
    expect_null(record_of(pooled), info = deparse(fy))
    expect_no_error(S7::validate(pooled))
  }
})

test_that("each per-imputation fit keeps its own record", {
  skip_without_record()
  fit <- record_run(Y ~ X + M + C)
  invisible(missingmed::pool(fit))
  for (x in fit@per_imputation) expect_named(record_of(x), c("m", "y"))
})

test_that("pooling the IPW fit clears the record, and the fit keeps its weights", {
  skip_without_record()
  fit <- run(set_md_mediation(record_data(), Y ~ X + M + C, M ~ X + C, treatment = "X", mediator = "M",
                              method = "ipw"))
  expect_true(record_of(fit@per_imputation[[1]])$y$weighted)
  expect_null(record_of(missingmed::pool(fit)@pooled))
})

test_that("clearing the record changes no pooled number", {
  skip_without_record()
  fit <- record_run(Y ~ X + M + C)
  bare <- fit
  bare@per_imputation <- lapply(fit@per_imputation, function(x) {
    x@equations <- NULL
    x
  })
  expect_identical(missingmed::pool(fit)@tidy_table, missingmed::pool(bare)@tidy_table)
  expect_identical(missingmed::pool(fit)@pooled@vcov, missingmed::pool(bare)@pooled@vcov)
})
