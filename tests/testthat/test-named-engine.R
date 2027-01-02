# An `engine` given with a name, such as c(x = "regmedint"), is the same engine.
# Before 0.15.1 some checks compared it with identical() and were skipped.

skip_if_not_installed("mice")

ne_imp <- local({
  set.seed(21)
  n <- 150
  d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
  d$M <- 0.6 * d$X + 0.3 * d$C + rnorm(n)
  d$Y <- 0.5 * d$M + 0.2 * d$X * d$M + rnorm(n)
  d$B <- as.integer(d$Y - 0.5 * d$M > 0)
  d$M[1:25] <- NA
  mice::mice(d, m = 5, maxit = 2, method = "norm", printFlag = FALSE, seed = 3)
})
ne_md <- function(engine, y = Y ~ X + M + C, ...) {
  set_md_mediation(ne_imp, y, M ~ X + C, treatment = "X", mediator = "M", engine = engine, ...)
}
ne_lav <- function(engine, data = ne_imp, ...) {
  set_md_mediation(data, model = "M ~ X + C\nY ~ M + X + C", treatment = "X", mediator = "M", outcome = "Y",
    engine = engine, ...)
}
named <- function(engine) c(sel = engine)
# The name put on objects built by hand or saved by an earlier version.
rename_engine <- function(x) {
  x@engine <- named(unname(x@engine))
  if (S7::prop_exists(x, "source") && S7::S7_inherits(x@source, MDMediationData)) {
    src <- x@source
    src@engine <- named(unname(src@engine))
    x@source <- src
  }
  x
}
quiet_ne <- function(x) suppressWarnings(x, classes = "missingmed_link_scale_warning")
ne_results <- function(fit, level = NULL) {
  set.seed(4)
  list(pool(fit)@tidy_table, quiet_ne(infer(fit, type = "mc", n.mc = 500, treatment_level = level)))
}

test_that("set_md_mediation() drops the name and other attributes", {
  expect_identical(ne_md(named("glm"))@engine, "glm")
  expect_identical(ne_md(structure("glm", class = "glue"))@engine, "glm")
  expect_identical(ne_md(structure("glm", label = "Engine"))@engine, "glm")
  skip_if_not_installed("lavaan")
  expect_identical(ne_lav(named("lavaan"))@engine, "lavaan")
})

test_that("a named engine gives the same results, also on a saved fit", {
  skip_if_not_installed("regmedint")
  skip_if_not_installed("lavaan")
  cases <- list(glm = ne_md("glm"), regmedint = ne_md("regmedint"), lavaan = ne_lav("lavaan"))
  for (engine in names(cases)) {
    md <- cases[[engine]]
    fit <- run(md)
    want <- ne_results(fit)
    test <- infer(fit, type = "mbco")
    sweep <- sensitivity_mnar(md, delta = 1, type = "mbco", seed = 5)
    for (got in list(run(rename_engine(md)), rename_engine(fit))) {
      expect_equal(ne_results(got), want, label = engine)
      expect_equal(infer(got, type = "mbco"), test, label = engine)
    }
    expect_equal(sensitivity_mnar(rename_engine(md), delta = 1, type = "mbco", seed = 5)@rungs, sweep@rungs)
    expect_identical(capture.output(print(rename_engine(md))), capture.output(print(md)))
  }
  ipw <- ne_lav("lavaan", data = ne_imp$data, method = "ipw")
  got <- run(rename_engine(ipw))
  expect_equal(pool(got)@tidy_table, pool(run(ipw))@tidy_table)
  expect_identical(got@engine, "lavaan")
})

test_that("regmedint with a logistic outcome keeps its degrees of freedom, warning and refusal", {
  skip_if_not_installed("regmedint")
  rlang::local_options(rlib_warning_verbosity = "verbose")
  args <- list(engine_args = list(yreg = "logistic"))
  fit <- suppressWarnings(run(ne_md("regmedint", B ~ X * M + C, fit_args = args)))
  md <- ne_md(named("regmedint"), B ~ X * M + C, fit_args = args)
  for (got in list(suppressWarnings(run(md)), suppressWarnings(run(rename_engine(md))), rename_engine(fit))) {
    expect_equal(ne_results(got, 1), ne_results(fit, 1))
    expect_warning(infer(got, effect = "int_med", n.mc = 500), class = "missingmed_link_scale_warning")
    expect_error(infer(got, type = "mbco"), "yreg")
  }
})

test_that("the checks of old medfit versions and of extra arguments see the engine", {
  skip_if_not_installed("regmedint")
  skip_if_not_installed("lavaan")
  glm <- ne_md("glm", Y ~ X * M + C)
  off <- glm
  off@formula_m <- M ~ X + C + offset(C)
  no_int <- ne_md("regmedint")
  no_int@formula_y <- Y ~ 0 + X + M + C
  local_mocked_bindings(.medfit_version = function() numeric_version("0.26.0"))
  expect_error(run(rename_engine(off)), "wrong for it with medfit")
  expect_error(run(rename_engine(no_int)), "cannot fit this model")
  lav <- rename_engine(ne_lav("lavaan"))
  expect_error(run(lav, se = "robust"), "takes no extra arguments")
  expect_error(sensitivity_mnar(lav, delta = 0, mimic = "Mplus"), "takes no extra arguments")
  ipw <- rename_engine(ne_lav("lavaan", data = ne_imp$data, method = "ipw"))
  expect_error(run(ipw, se = "robust"), "takes no extra arguments")
  fit <- run(ne_lav("lavaan"))
  expect_error(infer(rename_engine(fit), type = "mbco", variance = "by_treatment"), "not available for lavaan")
  expect_error(.check_engine(named("regmedint"), "ipw"), "takes no case weights")
  local_mocked_bindings(.md_engines = function(method = "mi") "glm")
  expect_error(.check_engine(named("regmedint")), "needs medfit >= 0.4.0")
})

test_that("lavaan options are read as such", {
  skip_if_not_installed("lavaan")
  fit <- run(ne_lav("lavaan", fit_args = list(se = "robust.sem")))
  robust <- "missingmed_mbco_robust_se_warning"
  expect_warning(want <- infer(fit, type = "mbco"), class = robust)
  for (got in list(rename_engine(fit), run(rename_engine(fit@source)))) {
    expect_warning(test <- infer(got, type = "mbco"), class = robust)
    expect_equal(test, want)
    expect_equal(got@source@fit_args, fit@source@fit_args)
  }
  # An option given as NULL is kept, as for an engine without a name.
  null <- ne_lav("lavaan", fit_args = list(se = "robust.sem", group = NULL))
  expect_identical(run(rename_engine(null))@source@fit_args, null@fit_args)
  d <- transform(ne_imp$data, m1 = M, m2 = M + C / 2, m3 = M + B)
  d$m1[1:10] <- NA
  imp <- suppressWarnings(mice::mice(d[c("X", "m1", "m2", "m3", "Y")], m = 2, maxit = 1, method = "norm",
    printFlag = FALSE, seed = 1))
  latent <- set_md_mediation(imp, model = "Ml =~ m1 + m2 + m3\nMl ~ X\nY ~ Ml + X", treatment = "X",
    mediator = "Ml", outcome = "Y", engine = "lavaan")
  expect_error(sensitivity_mnar(rename_engine(latent), delta = 0), "is latent")
})

test_that("names inside `engine_args`, and a family given as text, do not upset the MBCO check", {
  skip_if_not_installed("regmedint")
  one <- function(engine, family, args) {
    fit <- suppressWarnings(run(ne_md(engine, B ~ X + M + C, family_y = family,
      fit_args = list(engine_args = args))))
    # As saved by an earlier version, which kept the names.
    fit@source@fit_args <- list(engine_args = args)
    infer(if (is.null(names(engine))) fit else rename_engine(fit), type = "mbco")
  }
  want <- mbco_d4(mice::complete(ne_imp, "all"), B ~ X + M + C, M ~ X + C, family_y = binomial(), treatment = "X",
    mediator = "M")
  for (engine in list("regmedint", named("regmedint"))) {
    for (args in list(list(yreg = "logistic"), list(yreg = c(a = "logistic")),
      list(yreg = "logistic", interaction = c(a = FALSE)),
      list(yreg = I(c(a = "logistic")), interaction = I(c(a = FALSE))))) {
      expect_equal(one(engine, binomial(), args)[["D4"]], want[["D4"]], tolerance = 1e-12)
      expect_equal(one(engine, "binomial", args)[["D4"]], want[["D4"]], tolerance = 1e-12)
      expect_equal(one(engine, binomial, args)[["D4"]], want[["D4"]], tolerance = 1e-12)
    }
    # A disagreement is still refused.
    for (yreg in list(c(a = "poisson"), I("poisson"), structure("poisson", label = "Outcome"))) {
      expect_error(one(engine, binomial, list(yreg = yreg)), "yreg = \"poisson\"")
    }
    expect_error(one(engine, "binomial", list(yreg = "logistic", interaction = c(a = TRUE))), "interaction = TRUE.*mbco_d4")
  }
})

test_that("names on the values of `engine_args` do not change the fit", {
  skip_if_not_installed("regmedint")
  # The covariance is the one of a linear outcome model, not of a nonlinear one.
  xm <- function(args, ...) run(ne_md("regmedint", Y ~ X * M + C, fit_args = list(engine_args = args, ...)))
  want <- xm(list(yreg = "linear"), m_star = 1)
  got <- xm(list(yreg = c(sel = "linear"), mreg = c(sel = "linear"), a0 = c(ctrl = 0), a1 = c(trt = 1),
    cvar = c(sel = "C"), interaction = c(sel = TRUE)), m_star = c(sel = 1))
  expect_equal(pool(got)@tidy_table, pool(want)@tidy_table)
  expect_equal(pool(got)@pooled@vcov, pool(want)@pooled@vcov)
  # An independent value: the same model with the glm engine.
  glm <- pool(run(ne_md("glm", Y ~ X * M + C)))@tidy_table
  reg <- pool(xm(list(yreg = c(sel = "linear"))))@tidy_table
  both <- intersect(glm$term, reg$term)
  expect_true(all(c("nde", "int_ref") %in% both))
  se <- reg$std_error[match(both, reg$term)]
  expect_true(length(se) == length(both) && all(is.finite(se)))
  expect_equal(se, glm$std_error[match(both, glm$term)], tolerance = 0.02)
  # A class or another attribute is dropped like a name.
  for (yreg in list(I("linear"), structure("linear", label = "Outcome"), structure("linear", class = "glue"))) {
    expect_equal(pool(xm(list(yreg = yreg)))@tidy_table, reg)
  }
  # An interaction that only `engine_args` asks for reaches the fit.
  add <- function(int) {
    run(ne_md("regmedint", B ~ X + M + C, family_y = binomial(),
      fit_args = list(engine_args = list(yreg = "logistic", interaction = int))))
  }
  with_xm <- pool(suppressWarnings(add(TRUE)))@tidy_table
  expect_true("theta3" %in% with_xm$term)
  for (int in list(c(a = TRUE), I(TRUE))) expect_equal(pool(suppressWarnings(add(int)))@tidy_table, with_xm)
  plain <- suppressWarnings(add(FALSE))
  classed <- suppressWarnings(add(I(c(a = FALSE))))
  expect_equal(pool(classed)@tidy_table, pool(plain)@tidy_table)
  expect_equal(infer(classed, type = "mbco"), infer(plain, type = "mbco"))
  # Abbreviated, or given to run(), or empty.
  md <- ne_md("regmedint", Y ~ X * M + C)
  for (fit in list(suppressWarnings(run(md, engine_args = list(yreg = c(sel = "linear")))),
    run(ne_md("regmedint", Y ~ X * M + C, fit_args = list(engine_a = list(yreg = c(sel = "linear"))))),
    run(ne_md("regmedint", Y ~ X * M + C, fit_args = list(engine_args = list()))))) {
    expect_equal(pool(fit)@tidy_table, reg)
  }
})

test_that("a named `method` keeps the weights and the refusals", {
  skip_if_not_installed("lavaan")
  plain <- ne_lav("lavaan", data = ne_imp$data, method = "ipw")
  md <- plain
  md@method <- c(est = "ipw")
  want <- run(plain)
  got <- run(md)
  expect_equal(pool(got)@tidy_table, pool(want)@tidy_table)
  # The weights matter here, so the comparison can fail.
  cc <- lavaan::sem(plain@model, ne_imp$data)
  expect_gt(abs(pool(got)@pooled@estimates[["a"]] - lavaan::coef(cc)[["M~X"]]), 1e-3)
  expect_error(sensitivity_mnar(md, delta = 0), 'not available for method = "ipw"')
  glm <- ne_md("glm")
  ipw <- set_md_mediation(ne_imp$data, Y ~ X + M + C, M ~ X + C, treatment = "X", mediator = "M", method = "ipw")
  ipw@method <- c(est = "ipw")
  expect_error(infer(run(ipw), type = "mbco"), "IPW is not yet implemented")
  expect_error(.check_engine("regmedint", c(est = "ipw")), "takes no case weights")
  glm@engine <- named("glm")
  fit <- run(glm)
  expect_identical(fit@engine, "glm")
  expect_identical(pool(rename_engine(fit))@engine, "glm")
  expect_true(.robust_se_asked(list(SE = "robust.sem"), named("lavaan")))
  expect_false(.robust_se_asked(list(se_type = "robust"), named("lavaan")))
})
