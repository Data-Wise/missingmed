# With medfit < 0.27.0, the direct effect of a model with an X:M term leaves out
# an offset of the mediator model (Data-Wise/medfit#794). The indirect effect is
# right, so nothing looks wrong. missingmed stops on those versions.

skip_if_not_installed("mice")

go_dat <- local({
  set.seed(4)
  n <- 400
  d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n), O = rnorm(n, 2))
  d$M <- 0.5 * d$X + 0.3 * d$C + d$O + rnorm(n)
  d$Y <- 0.2 * d$X + 0.3 * d$M + 0.4 * d$X * d$M + rnorm(n)
  d$M[1:60] <- NA
  d
})
go_imp <- mice::mice(go_dat, m = 2, maxit = 2, method = "norm", printFlag = FALSE, seed = 4)
go_md <- function(fy = Y ~ X * M + C, fm = M ~ X + C + offset(O), ...) {
  set_md_mediation(go_imp, fy, fm, treatment = "X", mediator = "M", ...)
}
go_ipw <- function(fy = Y ~ X * M + C, fm = M ~ X + C + offset(O), ...) {
  set_md_mediation(go_dat, fy, fm, treatment = "X", mediator = "M",
    method = "ipw", weight_formula = ~ X + C, ...)
}
go_medfit <- function(version, env = parent.frame()) {
  local_mocked_bindings(.medfit_version = function() numeric_version(version), .env = env)
}
go_msg <- "offset.*direct effect.*0\\.26\\.0.*medfit >= 0\\.27\\.0.*r-universe"

test_that("an offset in formula_m with X:M is refused at set time, for MI and IPW", {
  go_medfit("0.26.0")
  for (fy in list(Y ~ X * M + C, Y ~ X + M + M:X + C)) {
    expect_error(go_md(fy), go_msg)
    expect_error(go_ipw(fy), go_msg)
  }
})

test_that("a formula with a dot is refused", {
  go_medfit("0.26.0")
  expect_error(go_md(fm = M ~ . - Y + offset(O)), go_msg)
  expect_error(go_md(fy = Y ~ . + X:M), go_msg)
})

test_that("every version before 0.27.0 is refused", {
  for (v in c("0.14.0", "0.21.3.9000", "0.26.0.9000", "0.26.9")) {
    go_medfit(v)
    expect_error(go_md(), paste0("medfit ", v, "."), fixed = TRUE)
  }
})

test_that("sensitivity_mnar() stops as well", {
  go_medfit("0.26.0")
  md <- go_md(fm = M ~ X + C, fit_args = list(offset = go_dat$O))
  expect_error(suppressWarnings(sensitivity_mnar(md, delta = c(0, 0.5), n.mc = 500)), go_msg)
})

test_that("run() refuses it for an object changed after set_md_mediation()", {
  go_medfit("0.26.0")
  for (md in list(go_md(fm = M ~ X + C), go_ipw(fm = M ~ X + C))) {
    md@formula_m <- M ~ X + C + offset(O)
    expect_error(run(md), go_msg)
  }
})

test_that("an offset given as an argument is refused, also when abbreviated", {
  go_medfit("0.26.0")
  rlang::local_options(lifecycle_verbosity = "quiet")
  for (nm in c("offset", "off")) {
    args <- stats::setNames(list(go_dat$O), nm)
    expect_error(run(go_md(fm = M ~ X + C, fit_args = args)), go_msg)
    expect_error(run(go_ipw(fm = M ~ X + C, fit_args = args)), go_msg)
    expect_error(do.call(run, c(list(go_md(fm = M ~ X + C)), args)), go_msg)
  }
})

test_that("models with a correct direct effect are not refused", {
  go_medfit("0.26.0")
  expect_no_error(run(go_md(Y ~ X + M + C)))
  expect_no_error(run(go_md(Y ~ X * M + C + offset(O), M ~ X + C)))
  expect_no_error(run(go_md(fm = M ~ X + C)))
  expect_no_error(run(go_md(Y ~ X + M + C, M ~ X + C, fit_args = list(offset = go_dat$O))))
  expect_no_error(run(go_md(fm = M ~ X + C, fit_args = list(offset = NULL))))
})

test_that("medfit >= 0.27.0 is not refused", {
  go_medfit("0.27.0")
  expect_no_error(go_md())
  expect_no_error(go_ipw())
})

test_that("the direct effect agrees with predict() from 0.27.0 on", {
  skip_if(utils::packageVersion("medfit") < "0.27.0", "medfit < 0.27.0")
  by_hand <- function(d, w = NULL) {
    d$.w <- if (is.null(w)) 1 else w
    m <- stats::glm(M ~ X + C + offset(O), data = d, weights = .w)
    y <- stats::coef(stats::glm(Y ~ X * M + C, data = d, weights = .w))
    y[["X"]] + y[["X:M"]] * stats::weighted.mean(stats::predict(m, transform(d, X = 0)), d$.w)
  }
  fit <- run(go_md())
  for (i in 1:2) {
    expect_equal(as.numeric(medfit::nde(fit@per_imputation[[i]])), by_hand(mice::complete(go_imp, i)))
  }
  ipw <- run(go_ipw())
  cc <- !is.na(ipw@weights)
  expect_equal(as.numeric(medfit::nde(ipw@per_imputation[[1]])), by_hand(go_dat[cc, ], ipw@weights[cc]))
})
