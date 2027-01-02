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

# ---- effect = "int_med" (SPEC-release-0.15.0-2027-01-01.md, change B) --------

# The paths a and theta3 from lm() and mice::pool.scalar(), as in ref_paths().
ref_int_med <- function(imp) {
  E <- t(vapply(mice::complete(imp, "all"), function(d) {
    c(summary(lm(M ~ X + C, d))$coefficients["X", 1:2],
      summary(lm(Y ~ X * M + C, d))$coefficients["X:M", 1:2])
  }, numeric(4)))
  n <- nrow(imp$data)
  pa <- mice::pool.scalar(E[, 1], E[, 2]^2, n = n, k = 3)
  pt <- mice::pool.scalar(E[, 3], E[, 4]^2, n = n, k = 5)
  se <- sqrt(c(pa$t, pt$t))
  list(est = c(pa$qbar, pt$qbar), se = se, df = c(pa$df, pt$df),
    r = (1 + 1 / imp$m) * cov(E[, 1], E[, 3]) / prod(se))
}
im <- function(object, ..., n.mc = 1e4) infer(object, type = "mc", effect = "int_med", n.mc = n.mc, ...)

test_that("the int_med interval has the tail areas of t paths a and theta3", {
  skip_if_no_mc_df()
  # Few df, all different, and correlated paths, so that a wrong one shows.
  x <- mk(xm = TRUE, n = 60, seed = 260)
  ref <- ref_int_med(x$imp)
  res <- pool(x$fit)
  tt <- res@tidy_table
  df_of <- function(term) tt$df[tt$term == term]
  dfs <- vapply(c("a", "b", "theta3", "int_med"), df_of, 0)
  expect_lt(max(dfs[c("a", "theta3")]), 15)
  expect_gt(min(abs(diff(sort(dfs)))), 1)
  expect_gt(abs(ref$r), 0.2)
  expect_equal(unname(dfs[c("a", "theta3")]), ref$df)
  expect_equal(df_of("theta3"), df_of("y_X:M"))

  set.seed(31)
  r <- im(x$fit, n.mc = N_MC)
  expect_named(r, c("CI", "Estimate", "SE", "MC.Error", "Estimand"))
  expect_identical(r$Estimand, "a * theta3")
  expect_lt(tail_z(r$CI, ref, N_MC), 5)
  for (wrong in list(list(df = c(Inf, Inf)), list(df = rev(ref$df)), list(r = 0),
    list(df = unname(dfs[c("a", "b")])), list(df = unname(dfs[c("a", "int_med")])))) {
    expect_gt(tail_z(r$CI, modifyList(ref, wrong), N_MC), 6)
  }
  # The mean and SD of a product of normals.
  v <- ref$se^2
  cv <- ref$r * prod(ref$se)
  expect_equal(r$Estimate, prod(ref$est) + cv, tolerance = 0.02)
  expect_equal(r$SE, sqrt(ref$est[1]^2 * v[2] + ref$est[2]^2 * v[1] + prod(v) + cv^2 +
    2 * prod(ref$est) * cv), tolerance = 0.02)
  set.seed(31)
  expect_identical(im(res, n.mc = N_MC), r)
  set.seed(32)
  expect_lt(tail_z(im(res, n.mc = N_MC, level = .9)$CI, ref, N_MC, level = .9), 5)
})

test_that("int_med equals RMediation::ci() on the two coefficients", {
  skip_if_no_mc_df()
  res <- pool(mk(xm = TRUE, n = 60, seed = 260)$fit)
  tt <- res@tidy_table
  k <- c("a", "theta3")
  direct <- function(...) {
    r <- RMediation::ci(res@pooled@estimates[k], Sigma = res@pooled@vcov[k, k],
      quant = ~ a * theta3, alpha = .05, type = "MC", n.mc = 1e4, ...)
    list(CI = r[[1L]], Estimate = r$Estimate, SE = r$SE, MC.Error = r$MCError)
  }
  set.seed(33)
  want <- direct(df = c(a = tt$df[tt$term == "a"], theta3 = tt$df[tt$term == "theta3"]))
  set.seed(33)
  expect_equal(im(res)[1:4], want, tolerance = 1e-10)
  set.seed(34)
  want <- direct()
  set.seed(34)
  expect_equal(im(res, draws = "normal")[1:4], want, tolerance = 1e-10)
})

test_that("the default effect gives the result and random stream of earlier versions", {
  skip_if_no_mc_df()
  for (xm in c(FALSE, TRUE)) {
    x <- mk(xm = xm)
    fit <- x$fit
    res <- pool(fit)
    lev <- if (xm) 1
    ref <- ref_paths(x$imp, lev)
    # The RMediation call of 0.14.1, written out.
    earlier <- function(draws) {
      tt <- res@tidy_table
      if (!xm) {
        df <- if (draws == "t") list(df = c(a = tt$df[tt$term == "a"], b = tt$df[tt$term == "b"]))
        return(do.call(RMediation::ci_mediation_data,
          c(list(res@pooled, level = .95, type = "MC", n.mc = 1e4), df)))
      }
      r <- if (draws == "t") {
        k <- c("a", "b", "theta3")
        J <- rbind(a = c(1, 0, 0), b = c(0, 1, 1))
        RMediation::ci(drop(J %*% res@pooled@estimates[k]), Sigma = J %*% res@cov_total[k, k] %*% t(J),
          quant = ~ a * b, alpha = .05, type = "MC", n.mc = 1e4,
          df = c(a = ref$df[1], b = ref$df[2]))
      } else {
        k <- c("a", "b", "theta3")
        RMediation::ci(res@pooled@estimates[k], Sigma = res@pooled@vcov[k, k],
          quant = ~ a * (b + theta3 * 1), alpha = .05, type = "MC", n.mc = 1e4)
      }
      list(CI = r[[1L]], Estimate = r$Estimate, SE = r$SE, MC.Error = r$MCError,
        Estimand = "a * (b + theta3 * 1)")
    }
    for (draws in c("t", "normal")) {
      set.seed(35)
      old <- earlier(draws)
      after <- runif(1)
      for (object in list(fit, res)) {
        for (effect in list(list(), list(effect = "indirect"))) {
          set.seed(35)
          new <- do.call(infer, c(list(object, type = "mc", n.mc = 1e4, treatment_level = lev,
            draws = draws), effect))
          expect_equal(new, old, tolerance = 1e-12)
          expect_identical(runif(1), after)
        }
      }
    }
    expect_no_warning(infer(fit, type = "mbco", effect = "indirect"))
  }
})

test_that("shifting the treatment leaves int_med alone, and its unit does not", {
  skip_if_no_mc_df()
  x <- mk(xm = TRUE)
  recoded <- function(f) {
    imp <- x$imp
    imp$data$X <- f(imp$data$X)
    pool(run(set_md_mediation(imp, Y ~ X * M + C, M ~ X + C, treatment = "X", mediator = "M")))
  }
  ci <- function(res) {
    set.seed(36)
    unname(im(res)$CI)
  }
  base <- ci(pool(x$fit))
  expect_equal(ci(recoded(function(z) z + 3)), base, tolerance = 1e-6)
  expect_equal(ci(recoded(function(z) z / 2)), 4 * base, tolerance = 1e-6)
})

test_that("int_med is refused where it is not defined, before any other message", {
  x <- mk()
  xm <- mk(xm = TRUE)
  quiet_error <- function(expr, pattern) {
    w <- NULL
    e <- withCallingHandlers(tryCatch(expr, error = identity), warning = function(c) {
      w <<- conditionMessage(c)
      invokeRestart("muffleWarning")
    })
    expect_s3_class(e, "error")
    expect_match(conditionMessage(e), pattern)
    expect_null(w)
  }
  for (object in list(x$fit, pool(x$fit))) quiet_error(im(object), "needs a treatment-by-mediator interaction")
  quiet_error(im(x$fit, ariv = "own"), "needs a treatment-by-mediator interaction")
  quiet_error(im(xm$fit, treatment_level = 1, variance = "equal"), "does not depend on the treatment level")
  for (object in list(xm$fit, pool(xm$fit))) {
    quiet_error(im(object, treatment_level = 1), "does not depend on the treatment level")
    quiet_error(infer(object, type = "mbco", effect = "int_med", level = .9), "does not test `int_med`")
  }
  d <- transform(x$imp$data, Y = as.integer(Y > 0))
  imp <- mice::mice(d, m = 5, method = "norm", printFlag = FALSE, seed = 2)
  bin <- run(set_md_mediation(imp, Y ~ X + M + C, M ~ X + C, treatment = "X", mediator = "M",
    family_y = stats::binomial()))
  rlang::local_options(rlib_warning_verbosity = "verbose")
  quiet_error(im(bin), "needs a treatment-by-mediator interaction")
  expect_error(infer(xm$fit, type = "mc", effect = "nde"), "should be one of")
  # Only a named argument reaches `effect`.
  expect_error(infer(xm$fit, "mc", .95, 1e3, "fixed", NULL, "int_med"), "Unused argument")
  expect_error(infer(pool(xm$fit), "mc", .95, 1e3, NULL, "int_med"), "Unused argument")
  # NULL is the default treatment level, so it is no request for one.
  skip_if_no_mc_df()
  expect_no_error(im(xm$fit, treatment_level = NULL))
})

test_that("only a and theta3 are read", {
  skip_if_no_mc_df()
  res <- pool(mk(xm = TRUE)$fit)
  set.seed(37)
  want <- im(res)
  lose <- function(res, k) {
    p <- res@pooled
    V <- res@cov_total
    V[k, ] <- V[, k] <- NA_real_
    S7::props(p, check = FALSE) <- list(
      estimates = replace(p@estimates, k, NA_real_), vcov = V)
    S7::props(res, check = FALSE) <- list(pooled = p, cov_total = V)
    res
  }
  no_b <- lose(res, "b")
  set.seed(37)
  expect_identical(im(no_b), want)
  expect_error(infer(no_b, type = "mc", treatment_level = 1), "pooled `b` is NA")
  for (k in c("a", "theta3")) expect_error(im(lose(res, k)), paste0("pooled `", k, "` is NA"))
})

test_that("a theta3 without variance is a constant, as for the other paths", {
  skip_if_no_mc_df()
  res <- pool(mk(xm = TRUE, n = 60, seed = 260)$fit)
  V <- res@cov_total
  V["theta3", ] <- V[, "theta3"] <- 0
  p <- res@pooled
  S7::props(p, check = FALSE) <- list(vcov = V)
  tt <- res@tidy_table
  tt$df[tt$term == "theta3"] <- NA_real_
  S7::props(res, check = FALSE) <- list(pooled = p, cov_total = V, tidy_table = tt)
  a <- tt[tt$term == "a", ]
  set.seed(39)
  ci <- unname(im(res, n.mc = N_MC)$CI) / p@estimates[["theta3"]]
  expect_lt(max(abs(pt((sort(ci) - a$estimate) / a$std_error, a$df) - c(.025, .975))),
    5 * sqrt(.025 * .975 / N_MC))
  tt$df[tt$term == "a"] <- NaN
  S7::props(res, check = FALSE) <- list(tidy_table = tt)
  expect_error(im(res), "no degrees of freedom for `a`")
})

test_that("warnings about few imputations and the link scale name int_med", {
  skip_if_no_mc_df()
  few <- mk(m = 3, xm = TRUE)$fit
  expect_warning(im(few), class = "missingmed_few_imputations")
  expect_no_warning(im(few, draws = "normal"))
  skip_if_not_installed("regmedint")
  rlang::local_options(rlib_warning_verbosity = "verbose")
  x <- mk(xm = TRUE)
  d <- transform(x$imp$data, Y = as.integer(Y > 0))
  imp <- mice::mice(d, m = 5, method = "norm", printFlag = FALSE, seed = 2)
  fit <- suppressWarnings(run(set_md_mediation(imp, Y ~ X * M + C, M ~ X + C, treatment = "X",
    mediator = "M", engine = "regmedint", fit_args = list(engine_args = list(yreg = "logistic")))))
  expect_warning(r <- im(fit), "a * theta3", fixed = TRUE, class = "missingmed_link_scale_warning")
  expect_length(r$CI, 2L)
  expect_true(all(is.finite(r$CI)))
  expect_identical(r$Estimand, "a * theta3")
  w <- tryCatch(infer(fit, type = "mc", treatment_level = 1), missingmed_link_scale_warning = conditionMessage)
  expect_match(w, "a * (b + theta3 * x)", fixed = TRUE)
})

test_that("an IPW fit has an int_med interval too", {
  skip_if_no_mc_df()
  ipw <- pool(run(set_md_mediation(mk(xm = TRUE)$imp$data, Y ~ X * M + C, M ~ X + C,
    method = "ipw", treatment = "X", mediator = "M")))
  tt <- ipw@tidy_table
  i <- match(c("a", "theta3"), tt$term)
  ref <- list(est = tt$estimate[i], se = tt$std_error[i], df = tt$df[i], r = 0)
  set.seed(38)
  expect_lt(tail_z(im(ipw, n.mc = N_MC)$CI, ref, N_MC), 5)
})

test_that("a sensitivity sweep refuses `effect`, which it would ignore", {
  skip_if_not_installed("mice")
  d <- data.frame(X = rep(0:1, 40), M = rnorm(80), Y = rnorm(80))
  d$M[1:10] <- NA
  imp <- mice::mice(d, m = 2, maxit = 1, method = "norm", printFlag = FALSE, seed = 1)
  md <- set_md_mediation(imp, Y ~ X * M, M ~ X, treatment = "X", mediator = "M")
  for (type in c("mc", "mbco")) {
    # Before any warning or other argument.
    expect_no_warning(expect_error(
      sensitivity_mnar(md, delta = 0, type = type, n.mc = 100, ariv = "own", effect = "int_med", x = stop("x")),
      "no argument `effect`"))
    md@fit_args <- list(effect = "int_med", control = list(maxit = 30))
    expect_error(sensitivity_mnar(md, delta = 0, type = type), "no argument `effect`")
    md@fit_args <- list()
  }
})
