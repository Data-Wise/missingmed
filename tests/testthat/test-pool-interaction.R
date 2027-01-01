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
# They need the mediator's reference mean m_ref, which medfit cannot rebuild from
# a pooled object. pool() pools m_ref with Rubin's rules like a coefficient and
# stores the effects as rows of the pooled estimates and covariance.

ref_se <- function(object) {
  tt <- broom::tidy(object)
  stats::setNames(tt$std_error, tt$term)[c("int_ref", "nde", "te", "nie")]
}

# The same standard errors, written out here: m_ref of each completed dataset
# from its own design matrix, Rubin's rules on the coefficients and m_ref, then
# a numerical delta method. `x0` gives the covariate part of m_ref: a function of
# one completed dataset that returns its weights, named by coefficient.
oracle_se <- function(fit, x0, offset = function(d) 0, part = "total") {
  dat <- mice::complete(fit@source@data, "all")
  m <- length(dat)
  one <- lapply(seq_len(m), function(i) {
    o <- fit@per_imputation[[i]]
    w <- 0 * o@estimates
    v <- x0(dat[[i]])
    w[names(v)] <- v
    A <- rbind(diag(length(w)), w)
    list(q = c(o@estimates, m_ref = sum(w * o@estimates) + offset(dat[[i]])),
      u = A %*% unname(o@vcov) %*% t(A))
  })
  Q <- do.call(rbind, lapply(one, `[[`, "q"))
  V <- stats::cov(Q)
  if (part == "total") V <- Reduce(`+`, lapply(one, `[[`, "u")) / m + (1 + 1 / m) * V
  s <- fit@per_imputation[[1]]@m_star
  f <- function(q) {
    nie <- q[["a"]] * (q[["b"]] + q[["theta3"]])
    nde <- q[["c_prime"]] + q[["theta3"]] * q[["m_ref"]]
    c(int_ref = q[["theta3"]] * (q[["m_ref"]] - s), nde = nde, te = nde + nie, nie = nie)
  }
  q <- colMeans(Q)
  jac <- vapply(seq_along(q), function(k) {
    h <- replace(numeric(length(q)), k, 1e-4)
    (f(q + h) - f(q - h)) / 2e-4
  }, numeric(4))
  sqrt(diag(jac %*% unname(V) %*% t(jac)))
}

# 60% of a covariate that drives the mediator is missing, so that its mean, and
# with it m_ref, differs between the imputations.
make_heavy_fit <- function(...) {
  set.seed(31)
  n <- 100
  d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
  d$M <- 0.4 * d$X + 2 * d$C + rnorm(n, 0, 0.5)
  d$Y <- 0.2 * d$X + 0.4 * d$M + 0.5 * d$X * d$M + rnorm(n)
  d$C[sample(n, 60)] <- NA
  imp <- mice::mice(d, m = 20, method = "norm", printFlag = FALSE, seed = 3)
  run(set_md_mediation(imp, Y ~ X * M, M ~ X + C, treatment = "X", mediator = "M", ...))
}

test_that("with a heavily imputed covariate the standard errors follow Rubin's rules", {
  fit <- make_heavy_fit()
  se <- expect_no_warning(ref_se(missingmed::pool(fit)@pooled))
  expect_equal(se, oracle_se(fit, function(d) c(b0 = 1, m_C = mean(d$C))), tolerance = 1e-6)
  # Rubin's rules on each imputation's own effects, with medfit's standard
  # errors: close, not equal, because the effects are not linear.
  tt <- lapply(fit@per_imputation, function(o) {
    x <- broom::tidy(o)
    x[match(names(se), x$term), ]
  })
  Q <- vapply(tt, `[[`, numeric(4), "estimate")
  U <- vapply(tt, function(x) x$std_error^2, numeric(4))
  direct <- sqrt(rowMeans(U) + (1 + 1 / ncol(Q)) * apply(Q, 1, stats::var))
  expect_equal(unname(se), direct, tolerance = 0.03)
})

test_that("factor and transformed covariates get the right standard errors", {
  fit <- make_xm_fit_cov()
  x0 <- function(d) {
    v <- colMeans(stats::model.matrix(~ C + G, d))
    stats::setNames(v, c("b0", paste0("m_", names(v)[-1])))
  }
  expect_equal(ref_se(missingmed::pool(fit)@pooled), oracle_se(fit, x0), tolerance = 1e-6)

  tr <- run(set_md_mediation(fit@source@data, Y ~ X * M, M ~ X + poly(C, 2) + exp(C) - 1,
    treatment = "X", mediator = "M"
  ))
  x0 <- function(d) {
    v <- colMeans(stats::model.matrix(~ poly(C, 2) + exp(C) - 1, d))
    stats::setNames(v, paste0("m_", names(v)))
  }
  expect_equal(ref_se(missingmed::pool(tr)@pooled), oracle_se(tr, x0), tolerance = 1e-6)
})

test_that("an offset in the mediator model is part of the reference mean", {
  skip_if(utils::packageVersion("medfit") < "0.27.0", "run() refuses the offset with this medfit")
  off <- run(set_md_mediation(make_heavy_fit()@source@data, Y ~ X * M, M ~ X + offset(2 * C),
    treatment = "X", mediator = "M"
  ))
  expect_equal(ref_se(missingmed::pool(off)@pooled),
    oracle_se(off, function(d) c(b0 = 1), function(d) mean(2 * d$C)), tolerance = 1e-6)
})

test_that("a CDE level other than 0 moves int_ref and not the NDE", {
  fit <- make_heavy_fit()
  at3 <- make_heavy_fit(fit_args = list(m_star = 3))
  x0 <- function(d) c(b0 = 1, m_C = mean(d$C))
  se <- ref_se(missingmed::pool(at3)@pooled)
  expect_equal(se, oracle_se(at3, x0), tolerance = 1e-6)
  expect_equal(se[["nde"]], ref_se(missingmed::pool(fit)@pooled)[["nde"]])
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

test_that("with weights the pooled standard errors are those of the weighted fit", {
  set.seed(12)
  n <- 300
  d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n, 1))
  d$M <- 0.4 * d$X + 0.8 * d$C + rnorm(n)
  d$Y <- 0.2 * d$X + 0.4 * d$M + 0.5 * d$X * d$M + rnorm(n)
  d$M[runif(n) < stats::plogis(-1.5 + d$C)] <- NA
  fit <- run(set_md_mediation(d, Y ~ X * M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw"
  ))
  expect_equal(ref_se(missingmed::pool(fit)@pooled), ref_se(fit@per_imputation[[1]]), tolerance = 1e-8)
})

effects <- c("cde", "int_ref", "int_med", "pie", "nde", "nie", "total_effect")
products <- c("int_med", "pie", "nie")

test_that("the effects are rows of the pooled object, the table and the covariances", {
  fit <- make_xm_fit_cov()
  res <- missingmed::pool(fit)
  nms <- names(fit@per_imputation[[1]]@estimates)
  p <- res@pooled
  tt <- res@tidy_table
  expect_null(p@data)
  expect_identical(tt$term, c(nms, effects))
  expect_identical(names(p@estimates), tt$term)
  expect_identical(tt$estimate, unname(p@estimates))
  expect_equal(unname(p@estimates[effects]),
    vapply(effects, function(e) S7::prop(p, e), numeric(1), USE.NAMES = FALSE))
  for (V in list(res@cov_total, res@cov_within, res@cov_between)) {
    expect_identical(dimnames(V), list(tt$term, tt$term))
  }
  expect_identical(p@vcov, res@cov_total)
  expect_equal(tt$var_tot, tt$var_w + 1.2 * tt$var_b)
  # The coefficients are pooled as before, to the last bit.
  one <- lapply(fit@per_imputation, function(o) o@vcov)
  expect_identical(res@cov_within[nms, nms], Reduce(`+`, one) / 5)
  Q <- do.call(rbind, lapply(fit@per_imputation, function(o) o@estimates))
  expect_identical(res@cov_between[nms, nms], stats::cov(Q))
})

test_that("the table has the variances, df and interval of the direct and total effects", {
  fit <- make_heavy_fit(conf_int = TRUE, conf_level = 0.9)
  tt <- missingmed::pool(fit)@tidy_table
  x0 <- function(d) c(b0 = 1, m_C = mean(d$C))
  row <- match(c("int_ref", "nde", "total_effect", "nie"), tt$term)
  var_t <- unname(oracle_se(fit, x0))^2
  var_b <- unname(oracle_se(fit, x0, part = "between"))^2
  expect_equal(tt$var_tot[row], var_t, tolerance = 1e-6)
  expect_equal(tt$var_b[row], var_b, tolerance = 1e-6)
  # Barnard and Rubin, with the smaller complete-data df: 4 outcome coefficients.
  lambda <- 1.05 * var_b / var_t
  obs <- (1 - lambda) * 97 / 99 * 96
  df <- 1 / (lambda^2 / 19 + 1 / obs)
  expect_equal(tt$df[row], df, tolerance = 1e-6)
  nde <- tt[tt$term == "nde", ]
  t <- nde$estimate / sqrt(var_t[[2]])
  expect_equal(nde$statistic, t, tolerance = 1e-6)
  expect_equal(nde$p_value, 2 * stats::pt(-abs(t), df[[2]]), tolerance = 1e-6)
  half <- stats::qt(0.95, df[[2]]) * sqrt(var_t[[2]])
  expect_equal(c(nde$conf_low, nde$conf_high), nde$estimate + c(-1, 1) * half, tolerance = 1e-6)
})

test_that("the indirect effect and its parts have no test or interval in the table", {
  tt <- missingmed::pool(make_heavy_fit(conf_int = TRUE))@tidy_table
  test <- c("statistic", "p_value", "conf_low", "conf_high")
  expect_true(all(is.na(tt[tt$term %in% products, test])))
  expect_false(anyNA(tt[!tt$term %in% products, ]))
  expect_false(anyNA(tt[setdiff(names(tt), test)]))
})

test_that("an effect without variance has only its estimate", {
  imp <- make_heavy_fit()@source@data
  # Without intercept and covariates the mediator's mean at X = 0 is exactly 0.
  res <- missingmed::pool(run(set_md_mediation(imp, Y ~ X * M, M ~ 0 + X,
    treatment = "X", mediator = "M", conf_int = TRUE
  )))
  row <- res@tidy_table[res@tidy_table$term == "int_ref", ]
  expect_equal(row$estimate, 0)
  expect_equal(row$std_error, 0)
  expect_true(all(is.na(row[c("statistic", "df", "riv", "fmi", "p_value", "conf_low", "conf_high")])))
  expect_false(any(vapply(res@tidy_table[-1], function(x) any(is.nan(x)), logical(1))))
})

test_that("covariates named like an effect or a path do not mix up the rows", {
  base <- make_heavy_fit()
  plain <- missingmed::pool(base)@tidy_table
  for (nm in c("nde", "pie", "b0", "m_X", "theta3")) {
    dat <- mice::complete(base@source@data, "long", include = TRUE)
    names(dat)[names(dat) == "C"] <- nm
    fit <- run(set_md_mediation(mice::as.mids(dat), Y ~ X * M, stats::reformulate(c("X", nm), "M"),
      treatment = "X", mediator = "M"
    ))
    tt <- missingmed::pool(fit)@tidy_table
    expect_equal(tt[-1], plain[-1], info = nm)
    expect_identical(tt$term, sub("^m_C$", paste0("m_", nm), plain$term))
  }
})

test_that("no effect rows are made up when an imputation lacks its covariate means", {
  fit <- make_xm_fit_cov()
  o <- fit@per_imputation[[2]]
  d2 <- o@data
  attr(d2, "medfit_covariate_means") <- NULL
  o@data <- d2
  fit@per_imputation[[2]] <- o
  expect_warning(res <- missingmed::pool(fit), "does not carry its covariate means")
  expect_false("nde" %in% names(res@pooled@estimates))
  expect_false("nde" %in% res@tidy_table$term)
})

test_that("a covariance matrix in another order than the estimates is put in order", {
  fit <- make_xm_fit_cov()
  ref <- missingmed::pool(fit)@tidy_table
  o <- fit@per_imputation[[2]]
  back <- rev(rownames(o@vcov))
  o@vcov <- o@vcov[back, back]
  fit@per_imputation[[2]] <- o
  expect_equal(missingmed::pool(fit)@tidy_table, ref)
  # Without names the order is that of the estimates; other names are refused.
  fits <- make_xm_fit_cov()@per_imputation
  set_v <- function(f) {
    lapply(fits, function(x) {
      x@vcov <- f(x@vcov)
      x
    })
  }
  fit@per_imputation <- set_v(unname)
  expect_equal(missingmed::pool(fit)@tidy_table, ref)
  for (f in list(
    function(v) `colnames<-`(v[back, back], NULL),
    function(v) `colnames<-`(v[back, back], c(back[1], back[-2]))
  )) {
    fit@per_imputation <- set_v(f)
    expect_error(missingmed::pool(fit), "no matching names")
  }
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

test_that("a repeated lavaan label is pooled, and refused when the order is unclear", {
  skip_if_not_installed("lavaan")
  set.seed(5)
  d <- data.frame(X = rnorm(200), C = rnorm(200))
  d$M <- 0.4 * d$X + 0.3 * d$C + rnorm(200)
  d$Y <- 0.3 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(200)
  d$M[1:40] <- NA
  imp <- mice::mice(d, m = 3, method = "norm", printFlag = FALSE, seed = 1)
  fit <- run(set_md_mediation(imp, model = "M ~ am*X + ac*C\nY ~ b*M + cp*X + ac*C",
    treatment = "X", mediator = "M", outcome = "Y", engine = "lavaan"
  ))
  nms <- names(fit@per_imputation[[1]]@estimates)
  expect_gt(anyDuplicated(nms), 0)
  expect_identical(missingmed::pool(fit)@tidy_table$term, nms)
  o <- fit@per_imputation[[2]]
  back <- rev(seq_along(nms))
  o@vcov <- o@vcov[back, back]
  fit@per_imputation[[2]] <- o
  expect_error(missingmed::pool(fit), "no matching names")
})

# A covariate far from 0 with its square, such as a raw day number: the variance of
# the reference mean is lost in rounding when it is computed from the covariance
# matrix of the coefficients. Centering the covariate does not change the model, so
# both fits must give the same standard errors.
raw_and_centered <- function(seed = 2, method = "ipw", base = 20000, ...) {
  set.seed(seed)
  n <- 300
  z <- sample(0:2, n, TRUE) - 1
  X <- rbinom(n, 1, 0.5)
  M <- 0.5 * X + 0.2 * z + rnorm(n)
  Y <- 0.2 * X + 0.4 * M + 0.1 * X * M + 0.1 * z + rnorm(n)
  Y[sample(n, 45)] <- NA
  d <- data.frame(X, M, Y, z, wt = runif(n, 0.5, 2))
  lapply(c(raw = base + 1, centered = 0), function(shift) {
    if (method == "mi") {
      data <- mice::mice(d, m = 3, maxit = 1, method = "norm", printFlag = FALSE, seed = 1)
      data$data$z <- data$data$z + shift
    } else {
      data <- transform(d, z = z + shift)
    }
    spec <- set_md_mediation(data, Y ~ X * M + z + I(z^2), M ~ X + z + I(z^2),
      treatment = "X", mediator = "M", method = method, ...)
    missingmed::pool(run(spec))
  })
}
effect_se <- function(res) {
  tab <- tidy(res)
  stats::setNames(tab$std_error, tab$term)[c("int_ref", "nde", "total_effect")]
}

test_that("a raw day number with its square gives the standard errors of the centered fit", {
  specs <- list(
    list(method = "mi"), list(method = "ipw", se_type = "model"), list(method = "ipw", se_type = "sandwich")
  )
  # medfit before 0.30.0 has wrong sandwich standard errors for the paths as well
  if (utils::packageVersion("medfit") < "0.30.0") specs <- specs[1:2]
  for (s in specs) {
    for (seed in 2:3) {
      expect_no_warning(res <- do.call(raw_and_centered, c(list(seed = seed), s)))
      expect_equal(effect_se(res$raw), effect_se(res$centered), tolerance = 1e-5)
      # the enlarged covariance matrix too, for what medfit computes from it
      rows <- c("a", "b", "theta3", "nde", "total_effect")
      expect_equal(res$raw@pooled@vcov[rows, rows], res$centered@pooled@vcov[rows, rows], tolerance = 1e-5)
    }
  }
})

test_that("a lost variance that cannot be recomputed is NA with a warning", {
  spec_fit <- function(shift) {
    set.seed(4)
    d <- data.frame(X = rbinom(200, 1, 0.5), z = sample(0:2, 200, TRUE) + shift)
    d$M <- d$X + rnorm(200)
    d$Y <- d$M + d$X + rnorm(200)
    run(set_md_mediation(d, Y ~ X * M + z + I(z^2), M ~ X + z + I(z^2),
      treatment = "X", mediator = "M", method = "ipw", se_type = "model"))
  }
  strip <- function(fit) {
    one <- fit@per_imputation[[1]]
    data <- one@data
    attr(data, "medfit_covariate_rows") <- NULL
    one@data <- data
    fit@per_imputation <- list(one)
    fit
  }
  expect_warning(bad <- missingmed::pool(strip(spec_fit(20000))), class = "missingmed_lost_variance_warning")
  tab <- tidy(bad)
  lost <- tab$term %in% c("int_ref", "nde", "total_effect")
  expect_true(all(is.na(tab$std_error[lost])))
  expect_false(anyNA(tab$std_error[!lost]))
  expect_false(anyNA(tab$estimate))
  expect_no_error(print(bad))
  expect_no_error(infer(bad, type = "mc", n.mc = 1e3, treatment_level = 1))
  # without a loss nothing is refused
  expect_no_warning(good <- missingmed::pool(strip(spec_fit(0))))
  expect_false(anyNA(effect_se(good)))
})

# One fit with a covariate at `shift`, and its covariance of the reference mean.
shifted_fit <- function(shift, formula_m = M ~ X + z + I(z^2), formula_y = Y ~ X * M + z + I(z^2), ...) {
  set.seed(5)
  n <- 200
  d <- data.frame(X = rbinom(n, 1, 0.5), z = sample(0:2, n, TRUE) - 1, o = rnorm(n))
  d$M <- d$X + 0.3 * d$z + 2 * d$o + rnorm(n)
  d$Y <- d$M + d$X + rnorm(n)
  d$z <- d$z + shift
  medfit::fit_mediation(formula_y, formula_m, data = d, treatment = "X", mediator = "M", ...)
}
m_ref_parts <- function(fit) {
  V <- fit@vcov
  list(fit = fit, V = V, w = missingmed:::.m_ref_weights(fit, colnames(V)))
}

test_that("the rows of the mediator model give every element of the covariance", {
  fits <- list(shifted_fit(0), shifted_fit(0, se_type = "sandwich"))
  if (utils::packageVersion("medfit") >= "0.27.0") {
    fits <- c(fits, list(shifted_fit(0, formula_m = M ~ X + z + I(z^2) + offset(2 * o))))
  }
  for (fit in fits) {
    p <- m_ref_parts(fit)
    rows <- do.call(missingmed:::.m_ref_cov_rows, p)
    expect_false(is.null(rows))
    direct <- drop(p$V %*% p$w)
    expect_equal(rows, c(direct, m_ref = sum(p$w * direct)), tolerance = 1e-10)
  }
})

test_that("negative variances and unusable rows are not taken for a result", {
  p <- m_ref_parts(shifted_fit(0))
  data <- p$fit@data
  attr(data, "medfit_covariate_rows") <- NULL
  p$fit@data <- data
  bad <- p
  covs <- which(p$w != 0)
  diag(bad$V)[covs] <- -abs(diag(bad$V)[covs])
  expect_true(all(is.na(do.call(missingmed:::.m_ref_cov, bad))))
  # The rows are there, but the variance of `a` is not theirs: the matrix is lost, even
  # when the loss looks small (sandwich of medfit before 0.30.0).
  p <- m_ref_parts(shifted_fit(2000))
  expect_false(anyNA(do.call(missingmed:::.m_ref_cov, p)))
  p$V["a", "a"] <- 3 * p$V["a", "a"]
  expect_identical(do.call(missingmed:::.m_ref_cov_rows, p), NA)
  expect_true(all(is.na(do.call(missingmed:::.m_ref_cov, p))))
  # The model and sandwich variances of `a` are close here and those of the reference
  # mean are not, so an inexact variance of `a` does not say which one the fit used.
  set.seed(3)
  n <- 1000
  d <- data.frame(z = sample(-5:5, n, TRUE), X = rbinom(n, 1, 0.5))
  d$M <- 0.5 * d$X + 0.1 * d$z + rnorm(n) * (0.1 + (d$z / 2)^2)
  d$Y <- 0.2 * d$X + 0.4 * d$M + 0.6 * d$X * d$M + rnorm(n)
  p <- m_ref_parts(medfit::fit_mediation(Y ~ X * M + z + I(z^2), M ~ X + z + I(z^2), data = d,
    treatment = "X", mediator = "M"))
  expect_false(identical(do.call(missingmed:::.m_ref_cov_rows, p), NA))
  hc <- sandwich::vcovHC(stats::lm(M ~ X + z + I(z^2), d), type = "HC3")["X", "X"]
  p$V["a", "a"] <- (hc + p$V["a", "a"]) / 2
  expect_identical(do.call(missingmed:::.m_ref_cov_rows, p), NA)
  # a term of the treatment by a covariate is stored as a column of 0 (medfit warns
  # that the paths are then those at covariate 0)
  by_cov <- function(shift) suppressWarnings(shifted_fit(shift, formula_m = M ~ X * o + z + I(z^2)))
  expect_no_error(v <- do.call(missingmed:::.m_ref_cov, m_ref_parts(by_cov(2000))))
  centered <- do.call(missingmed:::.m_ref_cov, m_ref_parts(by_cov(0)))
  # either right, or refused
  expect_true(is.na(v[["m_ref"]]) || isTRUE(all.equal(v[["m_ref"]], centered[["m_ref"]], tolerance = 1e-3)))
})

test_that("a term that cannot be estimated is not reported as lost in rounding", {
  skip_if(utils::packageVersion("medfit") < "0.30.0", "this medfit cannot fit the model with sandwich standard errors")
  set.seed(6)
  d <- data.frame(X = rbinom(150, 1, 0.5), C = rnorm(150))
  d$M <- d$X + d$C + rnorm(150)
  d$Y <- d$M + d$X + rnorm(150)
  fit <- run(set_md_mediation(d, Y ~ X * M + C + I(2 * C), M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw"))
  expect_no_warning(missingmed::pool(fit), class = "missingmed_lost_variance_warning")
})

test_that("a lavaan constraint that fixes the reference mean is not taken for a loss", {
  skip_if_not_installed("lavaan")
  set.seed(7)
  n <- 200
  d <- data.frame(X = rbinom(n, 1, 0.5), z = sample(4:6, n, TRUE))
  d$M <- d$X + 0.3 * (d$z - mean(d$z)) + rnorm(n)
  d$Y <- d$M + d$X + rnorm(n)
  d$Y[1:20] <- NA
  long <- mice::complete(mice::mice(d, m = 3, method = "norm", printFlag = FALSE, seed = 1),
    "long", include = TRUE)
  long[["X:M"]] <- long$X * long$M
  imp <- mice::as.mids(long)
  model <- paste0("M ~ X + bz*z + k*1\n k + ", format(mean(d$z), digits = 17), "*bz == 0\nY ~ X + M + X:M + z")
  fit <- run(set_md_mediation(imp, model = model, treatment = "X", mediator = "M", outcome = "Y",
    engine = "lavaan"))
  expect_no_warning(res <- missingmed::pool(fit), class = "missingmed_lost_variance_warning")
  expect_false(anyNA(effect_se(res)))
})

test_that("a lavaan model with a fixed treatment path and a raw year keeps its standard errors", {
  skip_if_not_installed("lavaan")
  set.seed(8)
  n <- 300
  d <- data.frame(X = rbinom(n, 1, 0.5), year = sample(-4:4, n, TRUE))
  d$M <- 0.1 * d$year + rnorm(n)
  d$Y <- 0.3 * d$M + 0.2 * d$X + 0.2 * d$X * d$M + rnorm(n)
  d$Y[1:30] <- NA
  imp <- mice::mice(d, m = 3, method = "norm", printFlag = FALSE, seed = 1)
  se_at <- function(shift) {
    long <- mice::complete(imp, "long", include = TRUE)
    long$year <- long$year + shift
    long[["X:M"]] <- long$X * long$M
    fit <- run(set_md_mediation(mice::as.mids(long), model = "M ~ 0*X + year\nY ~ X + M + X:M + year",
      treatment = "X", mediator = "M", outcome = "Y", engine = "lavaan",
      fit_args = list(meanstructure = TRUE)))
    expect_no_warning(res <- missingmed::pool(fit), class = "missingmed_lost_variance_warning")
    effect_se(res)
  }
  expect_equal(se_at(2020), se_at(0), tolerance = 1e-4)
})

test_that("a factor level seen once does not cost the standard errors", {
  # Its row has leverage 1, up to rounding. Where it is exactly 1, the sandwich of the
  # mediator model is 0/0, which must not hide that the model variance fits.
  set.seed(229)
  n <- sample(c(20, 40, 60, 200), 1)
  d <- data.frame(z = sample(-3:3, n, TRUE), X = rbinom(n, 1, 0.5))
  d$M <- 0.5 * d$X + 0.2 * d$z + rnorm(n)
  d$Y <- 0.4 * d$M + 0.3 * d$X * d$M + rnorm(n)
  d$Y[3] <- NA
  imp <- mice::mice(d[c("X", "M", "Y")], m = 3, method = "norm", printFlag = FALSE, seed = 1)
  long <- mice::complete(imp, "long", include = TRUE)
  se_at <- function(shift) {
    long$z <- rep(d$z + shift, 4)
    long$f <- rep(factor(c("b", rep("a", n - 1))), 4)
    fit <- run(set_md_mediation(mice::as.mids(long), Y ~ X * M + z + I(z^2) + f, M ~ X + z + I(z^2) + f,
      treatment = "X", mediator = "M"))
    effect_se(missingmed::pool(fit))
  }
  expect_no_warning(raw <- se_at(2020), class = "missingmed_lost_variance_warning")
  expect_equal(raw, se_at(0), tolerance = 1e-5)
})
