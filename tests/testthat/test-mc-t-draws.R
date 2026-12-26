# infer(type = "mc") draws each path from a t distribution with its own Rubin
# df (issue #160; docs/specs/PLAN-mc-interval-df-2026-12-26.md).

skip_if_no_mc_df <- function() {
  skip_if_not("df" %in% names(formals(RMediation::ci_mediation_data)),
    "RMediation without `df`")
}

# P(A * B <= q) for A = m1 + s1 T1, B = m2 + s2 T2, where T1 and T2 are t with
# their own df and normal scores correlated at r. Numerical integration over the
# normal score of A: no draws, and nothing from missingmed or RMediation.
p_product <- function(q, est, se, df, r) {
  t_of <- function(z, nu) if (is.infinite(nu)) z else -sign(z) * qt(pnorm(-abs(z)), nu)
  score <- function(t, nu) {
    if (is.infinite(nu)) t else -sign(t) * qnorm(pt(-abs(t), nu))
  }
  f <- function(z) {
    a <- est[1] + se[1] * t_of(z, df[1])
    lower <- pnorm((score((q / a - est[2]) / se[2], df[2]) - r * z) / sqrt(1 - r^2))
    dnorm(z) * ifelse(a > 0, lower, 1 - lower)
  }
  z0 <- score(-est[1] / se[1], df[1]) # where A changes sign
  cuts <- sort(unique(c(-9, pmin(pmax(z0 + c(-1, -.1, 0, .1, 1), -9), 9), 9)))
  sum(vapply(seq_len(length(cuts) - 1L), function(i) {
    integrate(f, cuts[i], cuts[i + 1L], rel.tol = 1e-8, subdivisions = 2000L)$value
  }, 0))
}

# Rubin's rules for (a, b + theta3 x) from lm() and mice::pool.scalar(). With X
# replaced by X - x, the coefficient of M is b + theta3 x itself.
ref_paths <- function(imp, x = NULL) {
  m <- imp$m
  one <- function(d) {
    fm <- summary(lm(M ~ X + C, d))$coefficients["X", 1:2]
    if (is.null(x)) {
      fy <- summary(lm(Y ~ X + M + C, d))$coefficients["M", 1:2]
    } else {
      d$X <- d$X - x
      fy <- summary(lm(Y ~ X * M + C, d))$coefficients["M", 1:2]
    }
    c(fm, fy)
  }
  E <- t(vapply(mice::complete(imp, "all"), one, numeric(4)))
  n <- nrow(imp$data)
  pa <- mice::pool.scalar(E[, 1], E[, 2]^2, n = n, k = 3)
  pb <- mice::pool.scalar(E[, 3], E[, 4]^2, n = n, k = if (is.null(x)) 4 else 5)
  se <- sqrt(c(pa$t, pb$t))
  list(est = c(pa$qbar, pb$qbar), se = se, df = c(pa$df, pb$df),
    r = (1 + 1 / m) * cov(E[, 1], E[, 3]) / prod(se))
}

# Standard errors by which the interval's tail areas miss alpha / 2.
tail_z <- function(ci, ref, n_mc, level = .95) {
  p <- vapply(unname(ci), p_product, 0, est = ref$est, se = ref$se, df = ref$df, r = ref$r)
  tail <- (1 - level) / 2
  max(abs(p - c(tail, 1 - tail))) / sqrt(tail * (1 - tail) / n_mc)
}

mk <- function(m = 5, n = 80, xm = FALSE, seed = 21) {
  set.seed(seed)
  d <- data.frame(X = rbinom(n, 1, .5), C = rnorm(n))
  d$M <- .6 * d$X + .3 * d$C + rnorm(n)
  d$Y <- .5 * d$M + .2 * d$X + .3 * d$C + if (xm) .4 * d$X * d$M else 0
  d$Y <- d$Y + rnorm(n)
  d$M[runif(n) < .45] <- NA
  imp <- mice::mice(d, m = m, method = "norm", printFlag = FALSE, seed = seed)
  list(imp = imp, fit = run(set_md_mediation(imp,
    if (xm) Y ~ X * M + C else Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M"
  )))
}
N_MC <- 2e5

test_that("the numerical reference is right for normal paths", {
  ref <- list(est = c(.3, .4), se = c(.1, .2), df = c(Inf, Inf), r = .3)
  for (q in c(-.02, .1, .4)) {
    expect_equal(p_product(q, ref$est, ref$se, ref$df, ref$r),
      RMediation::pprodnormal(q, .3, .4, .1, .2, rho = .3), tolerance = 1e-4,
      ignore_attr = TRUE)
  }
})

test_that("the default interval has the tail areas of t paths with Rubin's df", {
  skip_if_no_mc_df()
  x <- mk()
  ref <- ref_paths(x$imp)
  expect_lt(min(ref$df), 30) # few enough df for t and normal to differ
  set.seed(1)
  ci <- infer(x$fit, type = "mc", n.mc = N_MC)$CI
  expect_lt(tail_z(ci, ref, N_MC), 5)
  # Planted defects: each must miss by far more than the tolerance.
  expect_gt(tail_z(ci, modifyList(ref, list(df = c(Inf, Inf))), N_MC), 10)
  expect_gt(tail_z(ci, modifyList(ref, list(df = rev(ref$df))), N_MC), 10)
  # The pooled result gives the same interval, and `level` is honored.
  set.seed(1)
  expect_identical(infer(pool(x$fit), type = "mc", n.mc = N_MC)$CI, ci)
  set.seed(2)
  ci90 <- infer(x$fit, type = "mc", n.mc = N_MC, level = .9)$CI
  expect_lt(tail_z(ci90, ref, N_MC, level = .9), 5)
})

test_that("with X:M the second path is b + theta3 x, with the df of that sum", {
  skip_if_no_mc_df()
  x <- mk(xm = TRUE)
  for (lev in c(0, 1, -2)) {
    ref <- ref_paths(x$imp, lev)
    set.seed(3)
    r <- infer(x$fit, type = "mc", n.mc = N_MC, treatment_level = lev)
    expect_named(r, c("CI", "Estimate", "SE", "MC.Error", "Estimand"))
    expect_lt(tail_z(r$CI, ref, N_MC), 5)
    expect_gt(tail_z(r$CI, modifyList(ref, list(df = c(Inf, Inf))), N_MC), 10)
  }
  # x = 0: the sum is b, so its df is the one pool() reports for b.
  res <- pool(x$fit)
  tt <- res@tidy_table
  expect_equal(.mc_paths(res, 0)$df[["b"]], tt$df[tt$term == "b"])
})

test_that("the X:M interval does not depend on how a 0/1 treatment is coded", {
  skip_if_no_mc_df()
  x <- mk(xm = TRUE)
  flip <- pool(x$fit)
  p <- .mc_paths(flip, 1)
  set.seed(21)
  d <- x$imp
  d$data$X <- 1 - d$data$X
  fl <- pool(run(set_md_mediation(d, Y ~ X * M + C, M ~ X + C,
    treatment = "X", mediator = "M")))
  q <- .mc_paths(fl, 0)
  expect_equal(q$est, p$est * c(-1, 1))
  expect_equal(q$df, p$df)
  expect_equal(unname(q$vcov), unname(p$vcov) * matrix(c(1, -1, -1, 1), 2))
})

test_that("draws = \"normal\" returns the interval of earlier versions", {
  x <- mk()
  res <- pool(x$fit)
  set.seed(4)
  old <- RMediation::ci_mediation_data(res@pooled, level = .95, type = "MC", n.mc = 1e4)
  set.seed(4)
  expect_identical(infer(x$fit, type = "mc", n.mc = 1e4, draws = "normal"), old)
  xm <- mk(xm = TRUE)
  p <- pool(xm$fit)@pooled
  k <- c("a", "b", "theta3")
  set.seed(5)
  old <- RMediation::ci(p@estimates[k], Sigma = p@vcov[k, k], quant = ~ a * (b + theta3 * 1),
    alpha = .05, type = "MC", n.mc = 1e4)
  set.seed(5)
  new <- infer(xm$fit, type = "mc", n.mc = 1e4, treatment_level = 1, draws = "normal")
  expect_equal(new$CI, old[[1L]], tolerance = 1e-12)
})

test_that("Estimate and SE do not depend on `draws`", {
  skip_if_no_mc_df()
  x <- mk()
  set.seed(6)
  t <- infer(x$fit, type = "mc", n.mc = 1e4)
  set.seed(6)
  z <- infer(x$fit, type = "mc", n.mc = 1e4, draws = "normal")
  expect_equal(t[c("Estimate", "SE", "MC.Error")], z[c("Estimate", "SE", "MC.Error")])
  expect_gt(diff(unname(t$CI)), diff(unname(z$CI)))
})

test_that("lavaan, IPW and logistic fits use the df that pool() reports", {
  skip_if_no_mc_df()
  x <- mk()
  lav <- pool(run(set_md_mediation(x$imp, model = "M ~ X + C\nY ~ M + X + C",
    treatment = "X", mediator = "M", outcome = "Y", engine = "lavaan")))
  d <- x$imp$data
  ipw <- pool(run(set_md_mediation(d, Y ~ X + M + C, M ~ X + C, method = "ipw",
    treatment = "X", mediator = "M")))
  d$Y <- as.integer(d$Y > 0)
  imp <- mice::mice(d, m = 5, method = "norm", printFlag = FALSE, seed = 2)
  bin <- pool(run(set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", family_y = stats::binomial())))
  for (res in list(lav, ipw, bin)) {
    tt <- res@tidy_table
    ref <- list(est = tt$estimate[match(c("a", "b"), tt$term)],
      se = tt$std_error[match(c("a", "b"), tt$term)],
      df = tt$df[match(c("a", "b"), tt$term)])
    ref$r <- res@cov_total["a", "b"] / prod(ref$se)
    set.seed(7)
    ci <- suppressWarnings(infer(res, type = "mc", n.mc = N_MC))$CI
    expect_lt(tail_z(ci, ref, N_MC), 5)
  }
  # IPW: no imputations, so the df are those of the two weighted regressions.
  expect_equal(.mc_paths(ipw)$df[["a"]] - .mc_paths(ipw)$df[["b"]], 1)
  # With X:M the sum b + theta3 x comes from the same regression as b.
  ipw_xm <- pool(run(set_md_mediation(x$imp$data, Y ~ X * M + C, M ~ X + C,
    method = "ipw", treatment = "X", mediator = "M")))
  tt <- ipw_xm@tidy_table
  expect_true(is.finite(tt$df[tt$term == "b"]))
  expect_equal(.mc_paths(ipw_xm, 1)$df[["b"]], tt$df[tt$term == "b"])
})

test_that("`draws` is checked, and refused or ignored where it does not apply", {
  x <- mk()
  expect_error(infer(x$fit, type = "mc", draws = "cauchy"), "should be one of")
  expect_warning(infer(x$fit, type = "mbco", draws = "normal"), "`draws`")
  old <- pool(x$fit)
  old@tidy_table$df <- NULL
  expect_error(infer(old, type = "mc"), "pool\\(\\)")
  expect_no_error(infer(old, type = "mc", n.mc = 1000, draws = "normal"))
})

test_that("an RMediation without `df` stops the t draws instead of ignoring them", {
  x <- mk()
  local_mocked_bindings(.rmediation_has_df = function() FALSE)
  expect_error(infer(x$fit, type = "mc"), "RMediation")
  expect_no_error(infer(x$fit, type = "mc", n.mc = 1000, draws = "normal"))
})

test_that("sensitivity_mnar() passes `draws` to every rung", {
  skip_if_no_mc_df()
  x <- mk()
  md <- x$fit@source
  a <- suppressMessages(sensitivity_mnar(md, delta = 0, n.mc = 2e4))
  b <- suppressMessages(sensitivity_mnar(md, delta = 0, n.mc = 2e4, draws = "normal"))
  w <- function(s) diff(unname(s@rungs[[1]]$CI))
  expect_gt(w(a), w(b) * 1.02)
  expect_warning(suppressMessages(sensitivity_mnar(md, delta = 0, type = "mbco",
    draws = "normal")), "`draws`")
})

test_that("a path fixed in the lavaan model has no df and stays constant", {
  skip_if_no_mc_df()
  x <- mk(m = 5)
  fix <- function(model) {
    pool(run(set_md_mediation(x$imp, model = model, treatment = "X",
      mediator = "M", outcome = "Y", engine = "lavaan")))
  }
  # With b fixed at 2 the indirect effect is 2 a, so its interval is twice the
  # t interval of a, with a's own df.
  res <- fix("M ~ X + C\nY ~ 2*M + X + C")
  tt <- res@tidy_table
  a <- tt[tt$term == "a", ]
  expect_identical(.mc_paths(res)$df, c(a = a$df, b = Inf))
  set.seed(8)
  ci <- infer(res, type = "mc", n.mc = N_MC)$CI
  expect_lt(max(abs(pt((unname(ci) / 2 - a$estimate) / a$std_error, a$df) - c(.025, .975))),
    5 * sqrt(.025 * .975 / N_MC))
  expect_identical(.mc_paths(fix("M ~ 1*X + C\nY ~ M + X + C"))$df[["a"]], Inf)
  # Any other missing df still stops, with a message that says what to do.
  res@tidy_table$df[tt$term == "a"] <- NaN
  expect_error(infer(res, type = "mc"), "no degrees of freedom for `a`")
  expect_no_error(infer(res, type = "mc", n.mc = 1000, draws = "normal"))
})

test_that("t draws from 2 to 4 imputations warn, once per call", {
  skip_if_no_mc_df()
  few <- "missingmed_few_imputations"
  n_warn <- function(expr) {
    n <- 0L
    withCallingHandlers(suppressMessages(expr), missingmed_few_imputations = function(w) {
      n <<- n + 1L
      rlang::cnd_muffle(w)
    })
    n
  }
  x4 <- mk(m = 4)
  expect_warning(infer(x4$fit, type = "mc", n.mc = 1000), "4 imputations", class = few)
  expect_identical(n_warn(infer(pool(x4$fit), type = "mc", n.mc = 1000)), 1L)
  expect_identical(n_warn(infer(mk(m = 2, xm = TRUE)$fit, type = "mc", n.mc = 1000,
    treatment_level = 1)), 1L)
  expect_identical(n_warn(infer(x4$fit, type = "mc", n.mc = 1000, draws = "normal")), 0L)
  expect_identical(n_warn(infer(mk(m = 5)$fit, type = "mc", n.mc = 1000)), 0L)
  ipw <- run(set_md_mediation(x4$imp$data, Y ~ X + M + C, M ~ X + C, method = "ipw",
    treatment = "X", mediator = "M"))
  expect_identical(n_warn(infer(ipw, type = "mc", n.mc = 1000)), 0L)
  sens <- function(...) sensitivity_mnar(x4$fit@source, delta = c(0, .5, 1), n.mc = 1000, ...)
  expect_identical(n_warn(sens()), 1L)
  expect_identical(n_warn(sens(draws = "normal")), 0L)
})
