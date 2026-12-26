# infer(type = "mbco") must test the model run() fitted (#143). Two routes used
# to change the fit without changing what the test read: arguments given to
# run(...), and regmedint settings in `engine_args`.

skip_if_not_installed("mice")

sm_imp <- local({
  set.seed(2)
  n <- 200
  d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
  d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(n)
  d$Y <- rbinom(n, 1, plogis(-0.5 + 0.5 * d$M + 0.3 * d$X))
  d$M[1:30] <- NA
  mice::mice(d, m = 2, maxit = 2, method = "norm", printFlag = FALSE, seed = 2)
})
sm_w <- local({
  set.seed(9)
  runif(200, 0.3, 3)
})
sm_md <- function(fy = Y ~ X + M + C, fm = M ~ X + C, ...) {
  set_md_mediation(sm_imp, fy, fm, treatment = "X", mediator = "M", ...)
}
# A regmedint spec with the given engine_args.
sm_reg <- function(ea, ...) {
  sm_md(..., engine = "regmedint", fit_args = list(engine_args = ea))
}
skip_no_regmedint <- function() {
  skip_if_not_installed("regmedint")
  skip_if(utils::packageVersion("medfit") < "0.4.0", "regmedint needs medfit >= 0.4.0")
}

test_that("arguments given to run(...) are recorded, so MBCO refuses weights", {
  rlang::local_options(lifecycle_verbosity = "quiet")
  fit <- suppressWarnings(run(sm_md(), weights = sm_w))
  expect_identical(fit@source@fit_args$weights, sm_w)
  expect_error(infer(fit, type = "mbco"), "cannot honor `weights`")
  # fit_args and run(...) are both kept.
  both <- suppressWarnings(
    run(sm_md(fit_args = list(control = list(maxit = 50))), weights = sm_w)
  )
  expect_named(both@source@fit_args, c("control", "weights"))
})

test_that("an abbreviated likelihood-changing argument is refused", {
  # R matches `wei` to `weights` in the engine call, so the fit is weighted.
  fit <- suppressWarnings(run(sm_md(fit_args = list(wei = sm_w))))
  plain <- run(sm_md())
  expect_false(isTRUE(all.equal(
    pool(fit)@pooled@b_path, pool(plain)@pooled@b_path
  )))
  expect_error(infer(fit, type = "mbco"), "cannot honor `wei`")
  for (nm in c("off", "sub", "na.a")) {
    expect_error(missingmed:::.check_mbco_fit_args(stats::setNames(list(1), nm)), nm)
  }
  # Prefixes of the harmless arguments still pass.
  for (nm in c("control", "start", "sta", "se_type", "se", "m_star")) {
    expect_true(missingmed:::.check_mbco_fit_args(stats::setNames(list(1), nm)))
  }
})

test_that("a yreg that overrides family_y is refused, with the way out", {
  skip_no_regmedint()
  fit <- suppressWarnings(run(sm_reg(list(yreg = "logistic"))))
  expect_error(infer(fit, type = "mbco"),
    "`yreg = \"logistic\"`.*set `family_y = binomial\\(\\)` in set_md_mediation")
  fit_xm <- suppressWarnings(run(sm_reg(list(yreg = "logistic"), fy = Y ~ X * M + C)))
  expect_error(infer(fit_xm, type = "mbco"),
    "`yreg = \"logistic\"`.*mbco_d4\\(family_y = binomial\\(\\)\\)")
  fit_ll <- suppressWarnings(run(sm_reg(list(yreg = "loglinear"))))
  expect_error(infer(fit_ll, type = "mbco"), "`yreg = \"loglinear\"`.*type = \"mc\"")
  # The same setting under an abbreviated name reaches regmedint too.
  abbr <- suppressWarnings(run(sm_md(
    engine = "regmedint", fit_args = list(engine_a = list(yreg = "logistic"))
  )))
  expect_error(infer(abbr, type = "mbco"), "`yreg = \"logistic\"`")
})

test_that("a mreg that overrides family_m is refused", {
  # The check reads the specification only, so no fit is needed.
  md <- sm_reg(list(mreg = "linear"), family_m = stats::binomial())
  expect_error(missingmed:::.check_mbco_engine_args(md), "`mreg = \"linear\"`.*family_m")
})

test_that("interaction and cvar that disagree with the formulas are refused", {
  skip_no_regmedint()
  no_int <- suppressWarnings(run(sm_reg(list(interaction = FALSE), fy = Y ~ X * M + C)))
  expect_error(infer(no_int, type = "mbco"), "`interaction = FALSE`.*formula_y")
  with_int <- suppressWarnings(run(sm_reg(list(interaction = TRUE))))
  expect_error(infer(with_int, type = "mbco"), "`interaction = TRUE`.*formula_y")
  no_c <- suppressWarnings(run(sm_reg(list(cvar = NULL), fm = M ~ X)))
  expect_error(infer(no_c, type = "mbco"), "`cvar`.*formula")
})

test_that("engine_args that agree with the specification give the same test", {
  skip_no_regmedint()
  ref <- infer(run(sm_md()), type = "mbco")
  same <- list(
    list(yreg = "linear", mreg = "linear"),
    list(a0 = 0, a1 = 1),
    list(interaction = FALSE, cvar = "C")
  )
  for (ea in same) {
    got <- infer(suppressWarnings(run(sm_reg(ea))), type = "mbco")
    expect_equal(as.vector(got), as.vector(ref))
  }
  logit <- run(sm_reg(list(yreg = "logistic"), family_y = stats::binomial()))
  expect_equal(
    as.vector(infer(logit, type = "mbco")),
    as.vector(infer(run(sm_md(family_y = stats::binomial())), type = "mbco"))
  )
  xm <- run(sm_reg(list(interaction = TRUE), fy = Y ~ M:X + X + M + C))
  expect_no_error(infer(xm, type = "mbco"))
})

test_that("a regmedint fit without fit_args or engine_args is tested", {
  skip_no_regmedint()
  ref <- as.vector(infer(run(sm_md()), type = "mbco"))
  bare <- run(sm_md(engine = "regmedint"))
  expect_equal(as.vector(infer(bare, type = "mbco")), ref)
  # fit_args without engine_args; m_star needs an X:M term.
  xm <- Y ~ X * M + C
  m_star <- run(sm_md(xm, engine = "regmedint", fit_args = list(m_star = 0)))
  expect_equal(
    as.vector(infer(m_star, type = "mbco")), as.vector(infer(run(sm_md(xm)), type = "mbco"))
  )
  sens <- sensitivity_mnar(sm_md(engine = "regmedint"), delta = 0, type = "mbco", seed = 1)
  expect_true(S7::S7_inherits(sens, missingmed::MDSensitivityResult))
})

test_that("a yreg whose link differs from family_y's is refused", {
  chk <- missingmed:::.check_mbco_engine_args
  expect_error(chk(sm_reg(list(yreg = "logistic"), family_y = stats::binomial("probit"))),
    "`yreg = \"logistic\"`.*family_y = binomial\\(\\)")
  expect_error(chk(sm_reg(list(yreg = "linear"), family_y = stats::gaussian("log"))),
    "`yreg = \"linear\"`")
  expect_error(chk(sm_reg(list(yreg = "poisson"), family_y = stats::poisson("sqrt"))),
    "`yreg = \"poisson\"`")
  expect_true(chk(sm_reg(list(yreg = "poisson"), family_y = stats::poisson())))
})

test_that("the advice in the engine_args errors can be followed", {
  skip_no_regmedint()
  chk <- missingmed:::.check_mbco_engine_args
  # medfit maps no family to "poisson", so yreg has to stay.
  expect_error(chk(sm_reg(list(yreg = "poisson"))), "Keep it and set `family_y = poisson\\(\\)`")
  fit <- suppressWarnings(run(sm_reg(list(yreg = "poisson"), family_y = stats::poisson())))
  expect_no_error(infer(fit, type = "mbco"))
  # X:M with a binomial outcome is refused by set_md_mediation(), so the way out
  # is mbco_d4().
  expect_error(
    chk(sm_reg(list(interaction = TRUE), family_y = stats::binomial())),
    "mbco_d4\\(\\).*the same `family_y`"
  )
})

test_that("NULL extras are not recorded, and a custom glm method is refused", {
  rlang::local_options(lifecycle_verbosity = "quiet")
  fit <- run(sm_md(), weights = NULL)
  expect_length(fit@source@fit_args, 0L)
  expect_no_error(infer(fit, type = "mbco"))
  expect_error(missingmed:::.check_mbco_fit_args(list(method = "x")), "`method`")
})
