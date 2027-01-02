# pool() copies the medfit object of the first imputation. Whatever differs
# between imputations must be pooled or removed, also a field that a later
# version of medfit adds.

skip_if_not_installed("mice")

pf_data <- local({
  set.seed(8)
  n <- 200
  d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
  d$M <- 0.6 * d$X + 0.3 * d$C + rnorm(n)
  d$Y <- 0.5 * d$M + rnorm(n)
  d$K <- rnbinom(n, mu = exp(1 + 0.3 * d$M), size = 2)
  d$M[1:60] <- NA
  d$C[50:90] <- NA
  d$Y[100:120] <- NA
  d
})
pf_imp <- suppressWarnings(mice::mice(pf_data, m = 3, maxit = 2, method = c("", "norm", "norm", "norm", ""),
  printFlag = FALSE, seed = 4))
pf_md <- function(y = Y ~ X + M + C, m = M ~ X + C, ...) {
  set_md_mediation(pf_imp, y, m, treatment = "X", mediator = "M", ...)
}
pf_lavaan <- function(model = "M ~ X + C\nY ~ M + X + C", mediator = "M") {
  set_md_mediation(pf_imp, model = model, treatment = "X", mediator = mediator, outcome = "Y", engine = "lavaan")
}
# What medfit records of one fit to one dataset. A version can lack some of them.
pf_one_fit <- c("data", "sigma_m", "sigma_y", "equations", "residual_params")

# The fields of `pooled` that are still those of one imputation.
pf_kept <- function(fit, pooled = pool(fit)@pooled) {
  same <- function(a, b) identical(a, b, ignore.environment = TRUE)
  Filter(function(field) {
    values <- lapply(fit@per_imputation, S7::prop, name = field)
    now <- S7::prop(pooled, field)
    varies <- !all(vapply(values[-1L], same, logical(1), values[[1L]]))
    !is.null(now) && (field %in% pf_one_fit || (varies && any(vapply(values, same, logical(1), now))))
  }, S7::prop_names(pooled))
}

test_that("the pooled object keeps nothing of one imputation: glm", {
  for (md in list(pf_md(), pf_md(Y ~ X * M + C), pf_md(Y ~ X + M + poly(C, 2), M ~ X + poly(C, 2)),
    pf_md(K ~ X + M + C, family_y = poisson()))) {
    fit <- run(md)
    expect_identical(pf_kept(fit), character())
    # The check sees a field that is left.
    expect_true("data" %in% pf_kept(fit, fit@per_imputation[[2L]]))
  }
})

test_that("the pooled object keeps nothing of one imputation: regmedint", {
  skip_if_not_installed("regmedint")
  for (y in list(Y ~ X + M + C, Y ~ X * M + C)) {
    expect_identical(pf_kept(run(pf_md(y, engine = "regmedint"))), character())
  }
  # The dispersion is in the family, and its value in the name of the family.
  fit <- suppressWarnings(run(pf_md(K ~ X + M + C, engine = "regmedint",
    fit_args = list(engine_args = list(yreg = "negbin")))))
  one <- fit@per_imputation
  skip_if(is.null(one[[1L]]@family_y))
  # The name shows few digits, so equal names do not mean equal dispersions.
  for (i in seq_along(one)) fit@per_imputation[[i]]@family_y$family <- "Negative Binomial(2)"
  expect_null(pool(fit)@pooled@family_y)
  # Equal ones are kept.
  fit@per_imputation <- one[c(1L, 1L, 1L)]
  expect_identical(pool(fit)@pooled@family_y$family, one[[1L]]@family_y$family)
  fit@per_imputation <- one
  res <- pool(fit)
  expect_null(res@pooled@family_y)
  # The scale of the outcome model is still known.
  rlang::local_options(rlib_warning_verbosity = "verbose")
  expect_warning(r <- infer(res, type = "mc", n.mc = 500, draws = "normal"), "outcome model link = \"log\"")
  expect_true(all(is.finite(r$CI)))
})

test_that("the pooled object keeps nothing of one imputation: lavaan", {
  skip_if_not_installed("lavaan")
  fit <- run(pf_lavaan())
  one <- fit@per_imputation[[1L]]
  if (S7::prop_exists(one, "residual_params")) expect_false(is.null(one@residual_params))
  expect_identical(pf_kept(fit), character())
})

test_that("an IPW fit, which has no second dataset, keeps no record either", {
  md <- set_md_mediation(pf_data[c("X", "C", "M", "Y")], Y ~ X + M + C, M ~ X + C, treatment = "X", mediator = "M",
    method = "ipw", weight_formula = ~ X)
  pooled <- pool(suppressWarnings(run(md)))@pooled
  for (field in intersect(pf_one_fit, S7::prop_names(pooled))) expect_null(S7::prop(pooled, field), label = field)
})
