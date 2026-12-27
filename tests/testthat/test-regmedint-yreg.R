# A `yreg` in engine_args sets the outcome model of engine = "regmedint", also for
# an X:M model, whose medfit object carries no family (#143, item 3).

skip_if_not_installed("regmedint")

yr_data <- function(m = 5, n = 300) {
  set.seed(2)
  d <- data.frame(X = rbinom(n, 1, .5), C = rnorm(n))
  d$M <- .5 * d$X + .3 * d$C + rnorm(n)
  d$Y <- rbinom(n, 1, plogis(-1 + .5 * d$M + .3 * d$X + .3 * d$X * d$M))
  d$M[sample(n, 90)] <- NA
  mice::mice(d, m = m, method = "norm", printFlag = FALSE, seed = 2)
}
yr_fit <- function(imp, yreg = NULL, fy = Y ~ X * M + C, ...) {
  suppressMessages(suppressWarnings(run(set_md_mediation(imp, fy, M ~ X + C,
    treatment = "X", mediator = "M", engine = "regmedint",
    fit_args = if (!is.null(yreg)) list(engine_args = list(yreg = yreg)) else list(), ...
  ))))
}
# Rubin's rules from glm() and mice::pool.scalar(); with X replaced by X - x the
# coefficient of M is b + theta3 x.
yr_ref <- function(imp, x, family, dfcom) {
  one <- vapply(mice::complete(imp, "all"), function(d) {
    d$X <- d$X - x
    s <- summary(glm(Y ~ X * M + C, family, d))$coefficients["M", 1:2]
    s
  }, numeric(2))
  # pool.scalar() takes the complete-data df as n - k.
  mice::pool.scalar(one[1, ], one[2, ]^2, n = dfcom, k = 0)
}

test_that("X:M with a logistic yreg uses the infinite complete-data df", {
  imp <- yr_data()
  res <- pool(yr_fit(imp, "logistic"))
  tt <- res@tidy_table
  df_of <- function(k) tt$df[tt$term == k]
  for (x in c(0, 1, -2)) {
    ref <- yr_ref(imp, x, binomial(), Inf)
    p <- .mc_paths(res, x)
    expect_equal(p$est[["b"]], ref$qbar, tolerance = 1e-6)
    expect_equal(p$vcov["b", "b"], ref$t, tolerance = 1e-5)
    expect_equal(p$df[["b"]], ref$df, tolerance = 1e-4)
  }
  ref <- yr_ref(imp, 0, binomial(), Inf)
  expect_equal(df_of("b"), ref$df, tolerance = 1e-4)
  # Planted defect: the Gaussian rule is far outside that tolerance.
  expect_gt(abs(yr_ref(imp, 0, binomial(), 295)$df / ref$df - 1), .01)
  # The mediator model is linear and keeps its own rule.
  lin <- pool(yr_fit(imp))
  expect_equal(df_of("a"), lin@tidy_table$df[lin@tidy_table$term == "a"])
})

test_that("a linear outcome keeps the finite complete-data df, stated or not", {
  imp <- yr_data()
  for (yreg in list(NULL, "linear")) {
    res <- pool(yr_fit(imp, yreg))
    expect_equal(.mc_paths(res, 1)$df[["b"]], yr_ref(imp, 1, gaussian(), 295)$df)
  }
})

test_that("X:M with a nonlinear yreg warns that the interval is on the link scale", {
  rlang::local_options(rlib_warning_verbosity = "verbose")
  imp <- yr_data()
  links <- c(logistic = "logit", loglinear = "log", poisson = "log", negbin = "log")
  for (yreg in names(links)) {
    res <- pool(yr_fit(imp, yreg))
    for (draws in c("t", "normal")) {
      expect_warning(infer(res, type = "mc", n.mc = 1000, treatment_level = 1, draws = draws),
        paste0("outcome model link = \"", links[[yreg]], "\""),
        class = "missingmed_link_scale_warning"
      )
    }
  }
  expect_no_warning(infer(pool(yr_fit(imp)), type = "mc", n.mc = 1000, treatment_level = 1))
  expect_no_warning(infer(pool(yr_fit(imp, "linear")), type = "mc", n.mc = 1000,
    treatment_level = 1))
  # The fit warns as its pooled result does, and a yreg given to run() counts.
  md <- set_md_mediation(imp, Y ~ X * M + C, M ~ X + C, treatment = "X", mediator = "M",
    engine = "regmedint")
  fit <- suppressWarnings(run(md, engine_args = list(yreg = "logistic")))
  expect_warning(infer(fit, type = "mc", n.mc = 1000, treatment_level = 1), "logit",
    class = "missingmed_link_scale_warning")
})

test_that("every nonlinear yreg has the same df rule with and without X:M", {
  imp <- yr_data()
  for (yreg in c("logistic", "loglinear", "poisson", "negbin")) {
    for (fy in list(Y ~ X * M + C, Y ~ X + M + C)) {
      tt <- pool(yr_fit(imp, yreg, fy))@tidy_table
      b <- tt[tt$term == "b", ]
      lambda <- 1.2 * b$var_b / b$var_tot
      expect_equal(b$df, 4 / lambda^2, label = paste(yreg, deparse(fy)))
    }
  }
})

test_that("every way of stating a logistic X:M model gives the same result", {
  rlang::local_options(rlib_warning_verbosity = "verbose")
  imp <- yr_data()
  ref <- pool(yr_fit(imp, "logistic"))
  spec <- function(ea, fy = Y ~ X * M + C, family_y = gaussian(), nm = "engine_args") {
    suppressWarnings(pool(run(set_md_mediation(imp, fy, M ~ X + C, treatment = "X",
      mediator = "M", engine = "regmedint", family_y = family_y,
      fit_args = stats::setNames(list(ea), nm)))))
  }
  ways <- list(
    abbreviated = spec(list(yreg = "logistic"), nm = "engine_a"),
    interaction = spec(list(interaction = TRUE), Y ~ X + M + C, binomial()),
    family_name = spec(list(interaction = TRUE), Y ~ X + M + C, "binomial")
  )
  k <- c("a", "b", "theta3", "c_prime")
  tab <- function(r) r@tidy_table[match(k, r@tidy_table$term), c("estimate", "std_error", "df")]
  for (w in names(ways)) {
    expect_equal(tab(ways[[w]]), tab(ref), tolerance = 1e-6, ignore_attr = TRUE, label = w)
    expect_equal(.mc_paths(ways[[w]], 1), .mc_paths(ref, 1), tolerance = 1e-6, label = w)
    expect_warning(infer(ways[[w]], type = "mc", n.mc = 1000, treatment_level = 1), "logit",
      class = "missingmed_link_scale_warning")
  }
  # The controlled direct effect keeps the smaller complete-data df.
  expect_lt(ref@tidy_table$df[ref@tidy_table$term == "cde"],
    ref@tidy_table$df[ref@tidy_table$term == "c_prime"])
})

test_that("sensitivity_mnar() warns about the scale of a logistic X:M model", {
  rlang::local_options(rlib_warning_verbosity = "verbose")
  md <- yr_fit(yr_data(), "logistic")@source
  hits <- 0L
  s <- withCallingHandlers(suppressMessages(sensitivity_mnar(md, delta = 0, n.mc = 1000,
    treatment_level = 1)), warning = function(w) {
    if (inherits(w, "missingmed_link_scale_warning")) hits <<- hits + 1L
    rlang::cnd_muffle(w)
  })
  expect_identical(hits, 1L)
})

test_that("`outcome_link` is validated", {
  res <- pool(yr_fit(yr_data(m = 2)))
  for (bad in list(character(0), NA_character_, "banana")) {
    expect_error(S7::set_props(res, outcome_link = bad), "outcome_link")
  }
})

test_that("one imputation of a logistic X:M model gives z-based paths", {
  res <- pool(yr_fit(yr_data(m = 1), "logistic"))
  expect_identical(.mc_paths(res, 1)$df[["b"]], Inf)
  expect_true(is.finite(.mc_paths(res, 1)$df[["a"]]))
})

test_that("a result pooled before `outcome_link` existed still works", {
  res <- pool(yr_fit(yr_data(), "logistic"))
  expect_identical(res@outcome_link, "logit")
  expect_identical(pool(yr_fit(yr_data()))@outcome_link, "identity")
  # An older object has no such property; its table keeps the df it was made with.
  attr(res, "outcome_link") <- NULL
  expect_no_error(suppressWarnings(infer(res, type = "mc", n.mc = 1000, treatment_level = 1)))
})

test_that("the regmedint rows of the indirect effect have no test or interval", {
  fit <- yr_fit(yr_data(), "logistic", conf_int = TRUE)
  tt <- pool(fit)@tidy_table
  products <- tt$term %in% c("int_med", "pie", "nie")
  expect_equal(sum(products), 3)
  expect_true(all(is.na(tt[products, c("statistic", "p_value", "conf_low", "conf_high")])))
  expect_false(anyNA(tt[!products, ]))
  # Their estimates and standard errors are Rubin's rules on regmedint's own.
  for (k in tt$term) {
    q <- vapply(fit@per_imputation, function(o) o@estimates[[k]], numeric(1))
    u <- vapply(fit@per_imputation, function(o) o@vcov[k, k], numeric(1))
    ref <- mice::pool.scalar(q, u)
    expect_equal(tt$estimate[tt$term == k], ref$qbar, label = k)
    expect_equal(tt$std_error[tt$term == k], sqrt(ref$t), label = k)
  }
})
