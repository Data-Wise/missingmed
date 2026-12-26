# With medfit < 0.27.0, engine = "regmedint" silently fits another model for an
# offset, a removed intercept, a transformed outcome or a noncanonical link
# (Data-Wise/medfit#793). missingmed stops before the fit on those versions.

skip_if_not_installed("mice")

rg_imp <- local({
  set.seed(3)
  n <- 200
  d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
  d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(n)
  d$O <- 0.8 * d$M + rnorm(n)
  d$Y <- 0.2 * d$X + 0.4 * d$M + 1.5 * d$O + rnorm(n)
  d$B <- rbinom(n, 1, plogis(0.5 * d$M))
  d$P <- exp(d$Y / 4)
  d$M[1:30] <- NA
  suppressWarnings(mice::mice(d, m = 2, maxit = 2, method = "norm", printFlag = FALSE, seed = 3))
})
rg_md <- function(fy = Y ~ X + M + C, fm = M ~ X + C, engine = "regmedint", ...) {
  set_md_mediation(rg_imp, fy, fm, treatment = "X", mediator = "M", engine = engine, ...)
}
old_medfit <- function(env = parent.frame()) {
  local_mocked_bindings(.medfit_version = function() numeric_version("0.26.0"), .env = env)
}
new_medfit <- function(env = parent.frame()) {
  local_mocked_bindings(.medfit_version = function() numeric_version("0.27.0"), .env = env)
}
# Specifications that regmedint replaced with another model, and the text that
# names the cause.
rg_bad <- list(
  list(args = list(fy = Y ~ X + M + C + offset(1.5 * O)), msg = "offset\\(\\) in `formula_y`"),
  list(args = list(fm = M ~ X + C + offset(O)), msg = "offset\\(\\) in `formula_m`.*Use engine = \"glm\"\\.$"),
  list(args = list(fy = Y ~ M * X + C, fm = M ~ X + C + offset(O)),
    msg = "offset\\(\\) in `formula_m`.*medfit >= 0.27.0"),
  list(args = list(fy = Y ~ 0 + X + M + C), msg = "`formula_y` removes the intercept"),
  list(args = list(fm = M ~ X + C - 1), msg = "`formula_m` removes the intercept"),
  list(args = list(fy = log(P) ~ X + M + C), msg = "response `log\\(P\\)`")
)
# The link is compared in run() only: `engine_args` can still arrive there.
rg_bad_link <- list(
  list(args = list(fy = B ~ X + M + C, family_y = stats::binomial("probit")),
    msg = "`family_y` has the probit link"),
  list(args = list(family_m = stats::gaussian("log")), msg = "`family_m` has the log link")
)

test_that("each replaced model is refused at set time, naming the cause", {
  old_medfit()
  for (case in rg_bad) {
    expect_error(do.call(rg_md, case$args), case$msg)
    expect_error(do.call(rg_md, case$args), "medfit 0.26.0", fixed = TRUE)
  }
})

test_that("a noncanonical link is refused by run()", {
  old_medfit()
  for (case in rg_bad_link) expect_error(run(do.call(rg_md, case$args)), case$msg)
})

test_that("a yreg given to run(...) states the model, as in fit_args", {
  old_medfit()
  skip_if_not_installed("regmedint")
  rlang::local_options(lifecycle_verbosity = "quiet")
  md <- rg_md(B ~ X + M + C, family_y = stats::binomial("probit"))
  expect_no_error(run(md, engine_args = list(yreg = "logistic")))
})

test_that("families without a link are not compared", {
  old_medfit()
  skip_if_not_installed("regmedint")
  ref <- run(rg_md())@per_imputation[[1]]@b_path
  got <- run(rg_md(family_y = "gaussian", family_m = "gaussian"))
  expect_equal(got@per_imputation[[1]]@b_path, ref)
  expect_no_error(run(rg_md(B ~ X + M + C, family_y = "binomial")))
  expect_no_error(run(rg_md(family_y = list(family = "gaussian"))))
})

test_that("a non-Gaussian mediator is left to medfit, which refuses it", {
  old_medfit()
  skip_if_not_installed("regmedint")
  for (fam in list(stats::binomial("identity"), stats::binomial("probit"))) {
    msg <- tryCatch(run(rg_md(family_m = fam)), error = conditionMessage)
    expect_type(msg, "character")
    expect_no_match(msg, "silently")
  }
})

test_that("problems that medfit reports itself are left to medfit", {
  old_medfit()
  skip_if_not_installed("regmedint")
  msg_of <- function(md) tryCatch(run(md), error = conditionMessage)
  # `engine_args` that is not a list
  msg <- msg_of(rg_md(fit_args = list(engine_args = c(yreg = "linear"))))
  expect_match(msg, "engine_args")
  # no mediator in the outcome model, and no X:M that hides it
  md <- rg_md()
  md@formula_y <- Y ~ X + C
  msg <- msg_of(md)
  expect_match(msg, "must be in formula_y")
  expect_no_match(msg, "silently")
})

test_that("a response in parentheses is the column itself", {
  old_medfit()
  expect_no_error(rg_md((Y) ~ X + M + C))
})

test_that("run() refuses X:M without both main effects", {
  old_medfit()
  for (f in list(Y ~ X + X:M + C, Y ~ M + X:M + C)) {
    md <- rg_md()
    md@formula_y <- f
    expect_error(run(md), "`formula_y` has no main effect of")
  }
})

test_that("run() refuses them for an object changed after set_md_mediation()", {
  old_medfit()
  md <- rg_md()
  md@formula_y <- Y ~ X + M + C + offset(1.5 * O)
  expect_error(run(md), "offset\\(\\) in `formula_y`")
})

test_that("the glm engine still fits what regmedint cannot", {
  old_medfit()
  # The third case, X:M with an offset in formula_m, is refused for glm as well:
  # see test-glm-offset-medfit.R.
  for (case in rg_bad[-3]) {
    expect_no_error(do.call(rg_md, c(case$args, engine = "glm")))
  }
  fit <- run(rg_md(Y ~ X + M + C + offset(1.5 * O), engine = "glm"))
  direct <- stats::glm(Y ~ X + M + C + offset(1.5 * O), data = mice::complete(rg_imp, 1))
  expect_equal(fit@per_imputation[[1]]@b_path, stats::coef(direct)[["M"]])
})

test_that("models that regmedint fits correctly are not refused", {
  old_medfit()
  expect_no_error(rg_md())
  expect_no_error(rg_md(Y ~ X * M + C))
  expect_no_error(rg_md(Y ~ ., M ~ X + C + O + Y + B + P))
  expect_no_error(rg_md(B ~ X + M + C, family_y = stats::binomial()))
  # An explicit type states the model, so the link is not what regmedint reads.
  expect_no_error(rg_md(B ~ X + M + C,
    family_y = stats::binomial("probit"), fit_args = list(engine_args = list(yreg = "logistic"))
  ))
})

test_that("medfit >= 0.27.0 is left to refuse these models itself", {
  new_medfit()
  for (case in rg_bad) expect_no_error(do.call(rg_md, case$args))
  expect_true(.check_regmedint_medfit(rg_md(family_y = stats::gaussian("log"))))
})

test_that("medfit's own check still stops the fit from 0.27.0 on", {
  skip_if(utils::packageVersion("medfit") < "0.27.0", "medfit < 0.27.0")
  skip_if_not_installed("regmedint")
  # A word for the cause: every failed fit names the engine.
  cause <- c("offset", "offset", "offset", "intercept", "intercept", "response", "link", "link")
  cases <- c(rg_bad, rg_bad_link)
  expect_length(cases, length(cause))
  for (i in seq_along(cases)) {
    expect_error(run(do.call(rg_md, cases[[i]]$args)), cause[i])
  }
})
