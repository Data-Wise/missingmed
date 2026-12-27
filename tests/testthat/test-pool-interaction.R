# pool() and infer(type = "mc") on models with a treatment-by-mediator
# interaction (issue #20).

make_xm_fit <- function() {
  set.seed(101)
  n <- 400
  C <- rnorm(n)
  X <- rbinom(n, 1, 0.5)
  M <- 0.5 * X + 0.3 * C + rnorm(n)
  Y <- 0.2 * X + 0.3 * M + 0.4 * X * M + 0.3 * C + rnorm(n)
  d <- data.frame(X, M, Y, C)
  d$M[sample(n, 60)] <- NA
  d$Y[sample(n, 60)] <- NA
  imp <- mice::mice(d, m = 5, method = "norm", printFlag = FALSE, seed = 1)
  run(set_md_mediation(imp, Y ~ X * M + C, M ~ X + C,
    treatment = "X", mediator = "M"
  ))
}

xm_fit <- make_xm_fit()
xm_res <- missingmed::pool(xm_fit)

test_that("pool() returns a valid pooled InteractionMediationData (#20 reprex)", {
  p <- xm_res@pooled
  expect_true(S7::S7_inherits(p, medfit::InteractionMediationData))
  q <- p@estimates
  expect_equal(p@a_path, unname(q[["a"]]))
  expect_equal(p@b_path, unname(q[["b"]]))
  expect_equal(p@interaction, unname(q[["theta3"]]))
  # The decomposition is recomputed from the pooled paths.
  expect_equal(p@pie, p@a_path * p@b_path)
  expect_equal(p@int_med, p@interaction * p@a_path)
  expect_equal(p@nie, p@a_path * (p@b_path + p@interaction))
  expect_equal(p@nde, p@cde + p@int_ref)
  # theta3 is pooled with Rubin's rules like every other estimate.
  th <- vapply(xm_fit@per_imputation, function(d) d@interaction, numeric(1))
  expect_equal(p@interaction, mean(th))
})

# A covariate that is itself imputed makes m_ref (the mediator's expected
# value at the reference treatment with covariates at their means) differ
# across imputations; a factor covariate checks the coefficient/mean naming.
make_xm_fit_cov <- function() {
  set.seed(202)
  n <- 400
  C <- rnorm(n)
  G <- factor(sample(c("u", "v", "w"), n, replace = TRUE))
  X <- rbinom(n, 1, 0.5)
  M <- 0.5 * X + 0.3 * C + 0.4 * (G == "v") + rnorm(n)
  Y <- 0.2 * X + 0.3 * M + 0.4 * X * M + 0.3 * C + rnorm(n)
  d <- data.frame(X, M, Y, C, G)
  d$M[sample(n, 60)] <- NA
  d$C[sample(n, 80)] <- NA
  imp <- mice::mice(d, m = 5, printFlag = FALSE, seed = 4,
    method = c(X = "", M = "norm", Y = "", C = "norm", G = "")
  )
  run(set_md_mediation(imp, Y ~ X * M + C + G, M ~ X + C + G,
    treatment = "X", mediator = "M"
  ))
}

test_that("pooled int_ref comes from one pooled reference profile", {
  fit <- make_xm_fit_cov()
  fits <- fit@per_imputation
  m_ref <- vapply(fits, missingmed:::.interaction_m_ref, numeric(1))
  int_ref_i <- vapply(fits, function(x) x@int_ref, numeric(1))
  th_i <- vapply(fits, function(x) x@interaction, numeric(1))
  m_star <- fits[[1]]@m_star
  expect_equal(th_i * (m_ref - m_star), int_ref_i, tolerance = 1e-10)
  # The theta3 = 0 fallback (intercept plus covariate terms at medfit's stored
  # means, factor covariate included) gives the same m_ref. medfit < 0.4.0
  # stores no means, so this part needs a newer medfit.
  if (!is.null(attr(fits[[1]]@data, "medfit_covariate_means"))) {
    rebuilt <- vapply(fits, function(x) {
      S7::props(x) <- list(
        interaction = 0, int_med = 0, int_ref = 0,
        cde = x@c_prime, nde = x@c_prime, nie = x@pie,
        total_effect = x@c_prime + x@pie
      )
      missingmed:::.interaction_m_ref(x)
    }, numeric(1))
    expect_equal(rebuilt, m_ref, tolerance = 1e-10)
  }
  expect_gt(diff(range(m_ref)), 1e-3) # the imputed covariate moves m_ref
  p <- missingmed::pool(fit)@pooled
  expect_equal(p@int_ref, p@interaction * (mean(m_ref) - m_star), tolerance = 1e-12)
  # Not the average of the per-imputation int_ref, which mixes each
  # imputation's theta3 with its own m_ref.
  expect_gt(abs(p@int_ref - mean(int_ref_i)), 1e-8)
  expect_equal(p@nde, p@cde + p@int_ref)
})

test_that("pool() refuses imputations fitted at different m_star", {
  fit <- xm_fit
  o <- fit@per_imputation[[2]]
  m_ref <- missingmed:::.interaction_m_ref(o)
  ms <- 1
  cde <- o@c_prime + o@interaction * ms
  int_ref <- o@interaction * (m_ref - ms)
  S7::props(o) <- list(
    m_star = ms, cde = cde, int_ref = int_ref, nde = cde + int_ref,
    total_effect = cde + int_ref + o@int_med + o@pie
  )
  pis <- fit@per_imputation
  pis[[2]] <- o
  fit@per_imputation <- pis
  expect_error(missingmed::pool(fit), "different mediator reference levels")
})

test_that("theta3 and b0 rows take their source rows' df", {
  tt <- xm_res@tidy_table
  row <- function(t) tt[tt$term == t, c("df", "p_value")]
  expect_equal(row("theta3"), row("y_X:M"), ignore_attr = TRUE)
  expect_equal(row("b0"), row("m_(Intercept)"), ignore_attr = TRUE)
})

test_that("infer(type = 'mc') on an X:M fit needs a valid treatment_level", {
  expect_error(infer(xm_fit, type = "mc"), "treatment_level")
  expect_error(infer(xm_res, type = "mc"), "treatment_level")
  expect_error(infer(xm_fit, type = "mc", treatment_level = c(0, 1)), "single")
  expect_error(infer(xm_fit, type = "mc", treatment_level = "1"), "single")
})

test_that("the MC interval targets a * (b + theta3 * x)", {
  p <- xm_res@pooled
  keep <- c("a", "b", "theta3")
  mu <- p@estimates[keep]
  S <- p@vcov[keep, keep]
  n_mc <- 2e5
  for (x in c(0, 1)) {
    set.seed(11)
    r <- infer(xm_fit, type = "mc", treatment_level = x, n.mc = n_mc)
    expect_identical(r$Estimand, paste0("a * (b + theta3 * ", x, ")"))
    expect_named(r, c("CI", "Estimate", "SE", "MC.Error", "Estimand"))
    # Known answer: E[a (b + theta3 x)] for (a, b, theta3) ~ N(mu, S).
    expected <- mu[["a"]] * (mu[["b"]] + mu[["theta3"]] * x) +
      S["a", "b"] + x * S["a", "theta3"]
    expect_lt(abs(r$Estimate - expected), 5 * r$SE / sqrt(n_mc))
    # Independent draws from the same normal give the same interval.
    set.seed(12)
    z <- matrix(rnorm(3 * n_mc), ncol = 3) %*% chol(S)
    draws <- (mu[["a"]] + z[, 1]) *
      ((mu[["b"]] + z[, 2]) + (mu[["theta3"]] + z[, 3]) * x)
    q <- unname(stats::quantile(draws, c(0.025, 0.975)))
    expect_lt(max(abs(unname(r$CI) - q)), 0.01)
  }
  # x = 1 and x = 0 bracket the pooled TNIE and PNIE point estimates.
  set.seed(13)
  r1 <- infer(xm_res, type = "mc", treatment_level = 1)
  expect_true(r1$CI[[1]] < p@nie && p@nie < r1$CI[[2]])
  r0 <- infer(xm_res, type = "mc", treatment_level = 0)
  expect_true(r0$CI[[1]] < p@pie && p@pie < r0$CI[[2]])
})

test_that("treatment_level is refused on a model without X:M", {
  set.seed(3)
  n <- 250
  d <- data.frame(X = rnorm(n), C = rnorm(n))
  d$M <- 0.4 * d$X + 0.3 * d$C + rnorm(n)
  d$Y <- 0.3 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
  d$M[sample(n, 30)] <- NA
  imp <- mice::mice(d, m = 5, method = "norm", printFlag = FALSE, seed = 1)
  fit <- run(set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M"
  ))
  expect_error(infer(fit, type = "mc", treatment_level = 1), "no.*interaction|has none")
  expect_named(infer(fit, type = "mc"), c("CI", "Estimate", "SE", "MC.Error"))
})

test_that("print(), summary() and tidy() report the X:M indirect effect", {
  expect_output(print(xm_res), "at x = 0")
  expect_output(print(xm_res), "treatment_level")
  expect_output(summary(xm_res), "a\\*\\(b \\+ theta3\\*x\\)")
  expect_output(print(xm_fit), "at X = 0")
  tt <- tidy(xm_res)
  expect_true(all(c("theta3", "b0") %in% tt$term))
})

test_that("sensitivity_mnar(type = 'mc') passes treatment_level through", {
  md <- xm_fit@source
  expect_error(
    suppressMessages(sensitivity_mnar(md, delta = 0, type = "mc", n.mc = 1e3)),
    "treatment_level"
  )
  sens <- suppressMessages(sensitivity_mnar(md,
    delta = c(0, 0.5), type = "mc", n.mc = 1e3, treatment_level = 1
  ))
  expect_length(sens@rungs, 2)
  expect_identical(sens@rungs[[1]]$Estimand, "a * (b + theta3 * 1)")
})

test_that("MBCO is unchanged on the same X:M fit", {
  r <- infer(xm_fit, type = "mbco", ariv = "fixed")
  expect_s3_class(r, "missingmed::MbcoMIResult")
  expect_true(is.finite(r[["p"]]))
})

test_that("the printed indirect effects equal the hand formula (#89)", {
  # .indirect_line() now reads medfit::nie() and the pie slot; the numbers must
  # be the ones a*b and a*(b + theta3) give.
  p <- xm_res@pooled
  a <- p@a_path
  b <- p@b_path
  t3 <- p@interaction
  expect_equal(p@pie, a * b, tolerance = 1e-12)
  expect_equal(as.numeric(medfit::nie(p)), a * (b + t3), tolerance = 1e-12)
  line <- missingmed:::.indirect_line(p)
  expect_match(line, paste0("= ", round(a * b, 4), " at x = 0"), fixed = TRUE)
  expect_match(line, paste0(round(a * (b + t3), 4), " at x = 1"), fixed = TRUE)
  ab <- vapply(xm_fit@per_imputation, function(d) d@a_path * d@b_path, numeric(1))
  expect_output(print(xm_fit), paste("mean =", round(mean(ab), 4)), fixed = TRUE)
})

test_that("the printed a*b equals the hand formula without X:M (#89)", {
  set.seed(7)
  n <- 200
  d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
  d$M <- 0.4 * d$X + rnorm(n)
  d$Y <- 0.3 * d$M + 0.2 * d$X + rnorm(n)
  d$M[sample(n, 30)] <- NA
  imp <- mice::mice(d, m = 3, method = "norm", printFlag = FALSE, seed = 2)
  f <- run(set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M"
  ))
  p <- missingmed::pool(f)@pooled
  expect_identical(
    missingmed:::.indirect_line(p),
    paste("indirect effect a*b =", round(p@a_path * p@b_path, 4))
  )
  ab <- vapply(f@per_imputation, function(d) d@a_path * d@b_path, numeric(1))
  expect_output(print(f), paste("mean =", round(mean(ab), 4)), fixed = TRUE)
})

# ---- Standard errors of INTref, the NDE and the total effect ------------------
#
# medfit rebuilds the mediator's reference mean m_ref from the covariate means on
# @data. Without them medfit 0.28.0 and earlier gave wrong standard errors and
# 0.29.0 gives NA with a warning.

ref_se <- function(object) {
  tt <- broom::tidy(object)
  stats::setNames(tt$std_error, tt$term)[c("int_ref", "nde", "te", "nie")]
}

# Delta method written out here: the effects as functions of the pooled
# coefficients, differentiated numerically. `means` are the covariate values.
numeric_ref_se <- function(p, means, constant) {
  effects <- function(b) {
    m_ref <- constant + b[["b0"]] + sum(b[paste0("m_", names(means))] * means)
    int_ref <- b[["theta3"]] * (m_ref - p@m_star)
    nde <- b[["c_prime"]] + b[["theta3"]] * m_ref
    nie <- b[["a"]] * (b[["b"]] + b[["theta3"]])
    c(int_ref = int_ref, nde = nde, te = nde + nie, nie = nie)
  }
  b <- p@estimates
  expect_equal(unname(effects(b)[c("int_ref", "nde", "te")]),
    c(p@int_ref, p@nde, p@total_effect), tolerance = 1e-10)
  jac <- vapply(seq_along(b), function(j) {
    h <- replace(numeric(length(b)), j, 1e-4)
    (effects(b + h) - effects(b - h)) / 2e-4
  }, numeric(4))
  sqrt(diag(jac %*% unname(p@vcov) %*% t(jac)))
}

test_that("a pooled X:M fit with covariates has the delta-method standard errors", {
  fit <- make_xm_fit_cov()
  p <- missingmed::pool(fit)@pooled
  # Means of the completed covariates, a factor level included, not read from medfit
  imp <- mice::complete(fit@source@data, "all")
  means <- rowMeans(vapply(imp, function(d) {
    colMeans(stats::model.matrix(~ C + G, d))[-1]
  }, numeric(nlevels(imp[[1]]$G))))
  m_ref <- p@m_star + p@int_ref / p@interaction
  constant <- m_ref - p@estimates[["b0"]] - sum(p@estimates[paste0("m_", names(means))] * means)
  expect_lt(abs(constant), 0.01)
  se <- expect_no_warning(ref_se(p))
  # medfit before 0.27.0 ignores the constant.
  tol <- if (utils::packageVersion("medfit") >= "0.27.0") 1e-6 else 5e-3
  expect_equal(se, numeric_ref_se(p, means, constant), tolerance = tol)
})

test_that("with nothing missing the pooled standard errors are those of the fit", {
  set.seed(11)
  n <- 150
  d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n, 3), G = factor(sample(letters[1:3], n, TRUE)))
  d$M <- 0.4 * d$X + 0.5 * d$C + rnorm(n)
  d$Y <- 0.2 * d$X + 0.4 * d$M + 0.3 * d$X * d$M + 0.2 * d$C + rnorm(n)
  fit <- run(set_md_mediation(suppressWarnings(mice::mice(d, m = 2, maxit = 0, printFlag = FALSE)),
    Y ~ X * M + C + G, M ~ X + C + G,
    treatment = "X", mediator = "M"
  ))
  one <- medfit::fit_mediation(Y ~ X * M + C + G, M ~ X + C + G,
    data = d, treatment = "X", mediator = "M"
  )
  expect_equal(ref_se(missingmed::pool(fit)@pooled), ref_se(one), tolerance = 1e-8)
})

test_that("a pooled X:M fit carries the covariate means and no data", {
  fit <- make_xm_fit_cov()
  dat <- missingmed::pool(fit)@pooled@data
  expect_identical(dim(dat), c(fit@per_imputation[[1]]@n_obs, 0L))
  expect_setequal(names(attributes(dat)),
    c("names", "row.names", "class", "medfit_covariate_means", "medfit_mean_offset"))
  # Without covariates there is nothing to carry, and the standard errors are there.
  no_cov <- run(set_md_mediation(fit@source@data, Y ~ X * M, M ~ X, treatment = "X", mediator = "M"))
  p0 <- missingmed::pool(no_cov)@pooled
  expect_null(p0@data)
  expect_false(anyNA(expect_no_warning(ref_se(p0))))
  # Without the means in every imputation, none are made up.
  o <- fit@per_imputation[[2]]
  d2 <- o@data
  attr(d2, "medfit_covariate_means") <- NULL
  o@data <- d2
  fit@per_imputation[[2]] <- o
  expect_null(missingmed::pool(fit)@pooled@data)
})

test_that("an offset in the mediator model is part of the reference mean", {
  skip_if(utils::packageVersion("medfit") < "0.27.0", "run() refuses the offset with this medfit")
  fit <- make_xm_fit_cov()
  off <- run(set_md_mediation(fit@source@data, Y ~ X * M, M ~ X + offset(C),
    treatment = "X", mediator = "M"
  ))
  p <- missingmed::pool(off)@pooled
  constant <- mean(vapply(
    mice::complete(fit@source@data, "all"), function(d) mean(d$C), numeric(1)
  ))
  expect_equal(attr(p@data, "medfit_mean_offset"), constant, tolerance = 1e-8)
  expect_equal(ref_se(p), numeric_ref_se(p, numeric(0), constant), tolerance = 1e-6)
})

test_that("m_ref of an exactly-zero interaction has the offset and needs no intercept", {
  skip_if(utils::packageVersion("medfit") < "0.27.0", "run() refuses the offset with this medfit")
  imp <- make_xm_fit_cov()@source@data
  for (f in list(M ~ X + offset(C), M ~ X + C - 1)) {
    fit <- run(set_md_mediation(imp, Y ~ X * M, f, treatment = "X", mediator = "M"))
    x <- fit@per_imputation[[1]]
    m_ref <- .interaction_m_ref(x)
    S7::prop(x, "interaction", check = FALSE) <- 0
    expect_equal(.interaction_m_ref(x), m_ref, tolerance = 1e-10)
  }
})
