# infer(type = "mbco") does not use robust standard errors, so it says so when
# they were requested (SPEC-release-0.15.0-2027-01-01.md, change A).

skip_if_not_installed("mice")
robust <- "missingmed_mbco_robust_se_warning"

rs_data <- local({
  set.seed(41)
  n <- 160
  X <- rbinom(n, 1, .5)
  C <- rnorm(n)
  M <- .5 * X + .3 * C + rnorm(n)
  Y <- .4 * M + .2 * X + .3 * C + rnorm(n, sd = 1 + X)
  d <- data.frame(X, C, M, Y, B = rbinom(n, 1, plogis(M)), W = rnorm(n))
  d$M[1:30] <- NA
  d
})
rs_imp <- mice::mice(rs_data, m = 2, maxit = 2, method = "norm", printFlag = FALSE, seed = 4)
rs_md <- function(fit_args = list(), y = Y ~ X + M + C, m = M ~ X + C, x = "X", imp = rs_imp, ...) {
  set_md_mediation(imp, y, m, treatment = x, mediator = "M", fit_args = fit_args, ...)
}
rs_model <- "M ~ X + C\nY ~ M + X + C"
rs_lav <- function(se = NULL, ...) {
  set_md_mediation(rs_imp, treatment = "X", mediator = "M", outcome = "Y", engine = "lavaan",
    model = rs_model, fit_args = c(list(...), if (!is.null(se)) list(se = se)))
}
# The robust-SE warnings of a call, and its value.
caught <- function(expr) {
  w <- list()
  value <- withCallingHandlers(expr, warning = function(c) {
    if (inherits(c, robust)) w[[length(w) + 1L]] <<- conditionMessage(c)
    invokeRestart("muffleWarning")
  })
  list(value = value, warnings = unlist(w))
}

test_that("a robust request warns on every call and changes nothing in the result", {
  fit <- run(rs_md(list(se_type = "sandwich")))
  first <- caught(infer(fit, type = "mbco"))
  again <- caught(infer(fit, type = "mbco"))
  expect_length(first$warnings, 1L)
  expect_length(again$warnings, 1L)
  plain <- caught(infer(run(rs_md()), type = "mbco"))
  expect_null(plain$warnings)
  expect_identical(first$value, plain$value)
  # The request did reach the fits: the pooled standard errors differ.
  expect_false(isTRUE(all.equal(
    pool(fit)@tidy_table$std_error, pool(run(rs_md()))@tidy_table$std_error
  )))
})

test_that("every spelling the engine honors counts, and no other value does", {
  p_warn <- function(args) length(caught(infer(run(rs_md(args)), type = "mbco"))$warnings)
  se <- function(args) pool(run(rs_md(args)))@tidy_table$std_error
  long <- list(maxit = 30)
  robust_args <- list(list(se_type = "sandwich"), list(se_type = "sand"), list(se = "sandwich"), list(s = "s"),
    # A call is evaluated on the way to medfit.
    list(se_type = quote(paste0("sand", "wich"))),
    # An exact name wins over an abbreviation, in either order.
    list(se = "model", se_type = "sandwich", control = long))
  model_args <- list(list(se_type = "model"), list(se = "m"), list(control = long),
    list(se = "sandwich", se_type = "model", control = long),
    list(se_type = NULL, se = "sandwich", control = long))
  model <- se(list())
  sandwich <- se(robust_args[[1]])
  expect_false(isTRUE(all.equal(sandwich, model)))
  for (args in robust_args) {
    expect_equal(se(args), sandwich, label = deparse1(args))
    expect_equal(p_warn(args), 1L, label = deparse1(args))
  }
  for (args in model_args) {
    expect_equal(se(args), model, label = deparse1(args))
    expect_equal(p_warn(args), 0L, label = deparse1(args))
  }
  # The request is read once, when the model is fitted.
  old <- options(mm_test_se = "sandwich")
  on.exit(options(old))
  for (args in list(list(se_type = quote(getOption("mm_test_se"))), list(se = quote(getOption("mm_test_se"))))) {
    options(mm_test_se = "sandwich")
    fit <- run(rs_md(args))
    options(mm_test_se = "model")
    expect_equal(pool(fit)@tidy_table$std_error, sandwich)
    expect_length(caught(infer(fit, type = "mbco"))$warnings, 1L)
    fit <- run(rs_md(args))
    options(mm_test_se = "sandwich")
    expect_equal(pool(fit)@tidy_table$std_error, model)
    expect_null(caught(infer(fit, type = "mbco"))$warnings)
  }
  # In the frame that medfit gets it from: there `m` is the number of imputations.
  fit <- run(rs_md(list(se_type = quote(if (m == 2L) "sandwich" else "model"))))
  expect_equal(pool(fit)@tidy_table$std_error, sandwich)
  expect_length(caught(infer(fit, type = "mbco"))$warnings, 1L)
  # Given through run(...), which is deprecated but still honored.
  fit <- suppressWarnings(run(rs_md(), se_type = "sandwich"))
  expect_length(caught(infer(fit, type = "mbco"))$warnings, 1L)
  # Without fit_args, the IPW argument `se_type` keeps its default "sandwich".
  expect_identical(rs_md()@se_type, "sandwich")
})

test_that("`by_treatment` is named only where it can run", {
  says <- function(md) {
    w <- caught(infer(run(md), type = "mbco"))$warnings
    expect_length(w, 1L)
    expect_match(w, 'type = "mc"', fixed = TRUE)
    grepl("by_treatment", w, fixed = TRUE)
  }
  ok <- list(se_type = "sandwich")
  expect_true(says(rs_md(ok)))
  # One normal model is enough.
  expect_true(says(rs_md(ok, y = B ~ X + M + C, family_y = binomial())))
  # Three or more treatment values.
  expect_false(says(rs_md(ok, y = Y ~ W + M + C, m = M ~ W + C, x = "W")))
  # A treatment with imputed values.
  d <- rs_data
  d$X[31:50] <- NA
  imp <- mice::mice(d, m = 2, maxit = 2, method = "pmm", printFlag = FALSE, seed = 4)
  expect_false(says(rs_md(ok, imp = imp)))
  # Observed treatment values that mice was told to overwrite.
  w <- mice::make.where(rs_data)
  w[1:20, "X"] <- TRUE
  imp <- mice::mice(rs_data, m = 2, maxit = 2, method = "pmm", where = w, printFlag = FALSE, seed = 4)
  expect_false(says(rs_md(ok, imp = imp)))
  # A normal model with another link.
  d <- transform(rs_data, Y = exp(Y / 4))
  imp <- mice::mice(d, m = 2, maxit = 2, method = "norm", printFlag = FALSE, seed = 4)
  md <- rs_md(ok, imp = imp, family_y = gaussian("log"))
  expect_false(says(md))
  # The advice is right in the first case and would fail in the others.
  fit <- run(rs_md(ok))
  expect_null(caught(infer(fit, type = "mbco", variance = "by_treatment"))$warnings)
  late <- caught(tryCatch(infer(run(md), type = "mbco", variance = "by_treatment"), error = identity))
  expect_match(conditionMessage(late$value), "identity link")
  expect_null(late$warnings)
})

test_that("with by_treatment, a model that is not normal still warns", {
  ok <- list(se_type = "sandwich")
  bin_y <- rs_md(ok, y = B ~ X + M + C, family_y = binomial())
  d <- transform(rs_data, M = as.numeric(M > 0))
  imp <- suppressWarnings(mice::mice(d, m = 2, maxit = 2, method = "pmm", printFlag = FALSE, seed = 4))
  bin_m <- rs_md(ok, imp = imp, family_m = binomial())
  for (md in list(bin_y, bin_m)) {
    fit <- run(md)
    w <- caught(infer(fit, type = "mbco", variance = "by_treatment"))$warnings
    expect_length(w, 1L)
    expect_no_match(w, 'variance = "by_treatment"', fixed = TRUE)
    expect_match(w, "within each treatment group")
    w <- caught(infer(fit, type = "mbco"))$warnings
    expect_match(w, 'variance = "by_treatment"', fixed = TRUE)
    expect_match(w, "constant error variance in a normal model")
  }
})

test_that("a model without a normal part is not told about by_treatment", {
  d <- transform(rs_data, M = as.numeric(M > 0))
  imp <- suppressWarnings(mice::mice(d, m = 2, maxit = 2, method = "pmm", printFlag = FALSE, seed = 4))
  md <- rs_md(list(se_type = "sandwich"), y = B ~ X + M + C, imp = imp,
    family_y = binomial(), family_m = binomial())
  w <- caught(infer(run(md), type = "mbco"))$warnings
  expect_length(w, 1L)
  expect_no_match(w, "by_treatment")
})

test_that("lavaan fits warn for robust `se`, in infer() and mbco_d4()", {
  skip_if_not_installed("lavaan")
  plain <- caught(infer(run(rs_lav()), type = "mbco"))
  expect_null(plain$warnings)
  for (se in c("robust.sem", "Robust.Huber.White", "sandwich")) {
    r <- caught(infer(run(rs_lav(se)), type = "mbco"))
    expect_length(r$warnings, 1L)
    expect_no_match(r$warnings, "by_treatment")
    expect_identical(r$value, plain$value)
  }
  expect_null(caught(infer(run(rs_lav("standard")), type = "mbco"))$warnings)
  L <- mice::complete(rs_imp, "all")
  d4 <- function(...) {
    caught(mbco_d4(L, treatment = "X", mediator = "M", outcome = "Y", model = rs_model, fit_args = list(...)))
  }
  expect_length(d4(se = "robust")$warnings, 1L)
  expect_identical(d4(se = "robust")$value, d4()$value)
  expect_null(d4()$warnings)
  expect_null(d4(se = "sandwiches")$warnings)
  expect_null(d4(se = NULL)$warnings)
})

test_that("a refused call gives its error and no robust-SE warning", {
  refused <- function(expr, pattern) {
    w <- caught(tryCatch(expr, error = function(e) e))
    expect_match(conditionMessage(w$value), pattern)
    expect_null(w$warnings)
  }
  fit <- run(rs_md(list(se_type = "sandwich")))
  fit@source@fit_args$weights <- rep(1, nrow(rs_data))
  refused(infer(fit, type = "mbco"), "cannot honor `weights`")
  skip_if_not_installed("lavaan")
  L <- mice::complete(rs_imp, "all")
  one <- list(L[[1]])
  refused(infer(run(rs_lav("robust")), type = "mbco", variance = "by_treatment"), "not available")
  local({
    local_mocked_bindings(.mm_d4_pool = function(...) stop("planted failure"))
    refused(infer(run(rs_lav("robust")), type = "mbco"), "planted failure")
    refused(infer(run(rs_md(list(se_type = "sandwich"))), type = "mbco"), "planted failure")
  })
  refused(mbco_d4(one, treatment = "X", mediator = "M", outcome = "Y", model = rs_model,
    fit_args = list(se = "robust")), "imputation|dataset")
  refused(mbco_d4(L, treatment = "X", mediator = "M", outcome = "Y", model = rs_model,
    fit_args = list(estimator = "MLR", se = "robust")), "estimator")
})

test_that("a sensitivity sweep warns once and does not name an argument it lacks", {
  md <- rs_md(list(se_type = "sandwich"))
  s <- caught(suppressMessages(sensitivity_mnar(md, delta = c(0, .3, .6), type = "mbco")))
  expect_length(s$warnings, 1L)
  expect_no_match(s$warnings, "by_treatment")
  plain <- caught(suppressMessages(sensitivity_mnar(rs_md(), delta = c(0, .3, .6), type = "mbco")))
  expect_null(plain$warnings)
  expect_identical(s$value@rungs, plain$value@rungs)
  expect_null(caught(suppressMessages(
    sensitivity_mnar(md, delta = 0, type = "mc", n.mc = 1000)
  ))$warnings)
  # A sweep that stops at a later delta gives its error alone.
  calls <- 0L
  real <- .mm_d4_mbco
  local_mocked_bindings(.mm_d4_mbco = function(...) {
    calls <<- calls + 1L
    if (calls == 2L) stop("planted failure")
    real(...)
  })
  w <- caught(tryCatch(suppressMessages(sensitivity_mnar(md, delta = c(0, .3), type = "mbco")),
    error = function(e) e))
  expect_match(conditionMessage(w$value), "planted failure")
  expect_null(w$warnings)
})
