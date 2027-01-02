# pool() copies the medfit object of the first imputation. Whatever differs
# between imputations must be pooled or removed, also a field that a later
# version of medfit adds.

skip_if_not_installed("mice")

test_that("the pooled object keeps nothing of one imputation", {
  set.seed(8)
  n <- 200
  d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
  d$M <- 0.6 * d$X + rnorm(n)
  d$Y <- 0.5 * d$M + rnorm(n)
  d$M[1:60] <- NA
  imp <- mice::mice(d, m = 3, maxit = 2, method = c("", "", "norm", ""), printFlag = FALSE, seed = 4)
  md <- function(y = Y ~ X + M + C, engine = "glm") {
    set_md_mediation(imp, y, M ~ X + C, treatment = "X", mediator = "M", engine = engine)
  }
  specs <- list(glm = md(), interaction = md(Y ~ X * M + C))
  if (requireNamespace("regmedint", quietly = TRUE)) specs$regmedint <- md(engine = "regmedint")
  if (requireNamespace("lavaan", quietly = TRUE)) {
    specs$lavaan <- set_md_mediation(imp, model = "M ~ X + C\nY ~ M + X + C", treatment = "X", mediator = "M",
      outcome = "Y", engine = "lavaan")
  }
  same <- function(a, b) identical(a, b, ignore.environment = TRUE)
  for (spec in names(specs)) {
    fit <- run(specs[[spec]])
    pooled <- pool(fit)@pooled
    one <- fit@per_imputation[[1]]
    kept <- Filter(function(field) {
      value <- S7::prop(one, field)
      !same(value, S7::prop(fit@per_imputation[[2]], field)) && same(value, S7::prop(pooled, field))
    }, S7::prop_names(one))
    expect_identical(kept, character(), label = spec)
  }
})
