# IPW estimator: set_md_mediation(method = "ipw") -> run -> pool -> infer

skip_if_not_installed("medfit")
skip_if_not_installed("RMediation")

# MAR data: missingness in M and Y driven by fully-observed X and C.
make_ipw_data <- function(seed = 2026, n = 600) {
  set.seed(seed)
  C <- rnorm(n)
  X <- rbinom(n, 1, plogis(0.3 * C))
  M <- 0.5 * X + 0.3 * C + rnorm(n)
  Y <- 0.2 * X + 0.4 * M + 0.3 * C + rnorm(n)
  d <- data.frame(X = X, M = M, Y = Y, C = C)
  d$M[plogis(-1.2 + 0.4 * d$X + 0.4 * d$C) > runif(n)] <- NA
  d$Y[plogis(-1.2 + 0.4 * d$X + 0.4 * d$C) > runif(n)] <- NA
  d
}

test_that("set_md_mediation(method='ipw') accepts a data.frame", {
  d <- make_ipw_data()
  md <- set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw")
  expect_s7_class(md, MDMediationData)
  expect_identical(md@method, "ipw")
  expect_identical(md@se_type, "sandwich")
  expect_equal(md@n_imputations, 1)
  # MI path must still reject a bare data.frame
  expect_error(
    set_md_mediation(d, Y ~ X + M + C, M ~ X + C, treatment = "X", mediator = "M"),
    "mids"
  )
})

test_that("run() on IPW returns MDMediationFit(m=1) with named MediationData + weights", {
  md <- set_md_mediation(make_ipw_data(), Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw", weight_trim = 0.99)
  fit <- suppressWarnings(run(md))
  expect_s7_class(fit, MDMediationFit)
  expect_equal(fit@m, 1)
  expect_length(fit@per_imputation, 1)
  expect_s7_class(fit@per_imputation[[1]], medfit::MediationData)
  expect_true(all(c("a", "b", "c_prime") %in% names(fit@per_imputation[[1]]@estimates)))
  # weights: full length, non-negative where present, NA for dropped rows
  expect_length(fit@weights, nrow(make_ipw_data()))
  expect_true(all(fit@weights[!is.na(fit@weights)] >= 0))
  expect_true(anyNA(fit@weights)) # some rows were incomplete and dropped
})

test_that("pool() on an IPW fit has zero between-imputation variance", {
  fit <- suppressWarnings(run(set_md_mediation(make_ipw_data(), Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw", weight_trim = 0.99)))
  res <- pool(fit)
  expect_s7_class(res, MDMediationResult)
  expect_true(all(res@tidy_table$var_b == 0))
  expect_equal(res@m, 1)
})

test_that("infer(type='mc') works on IPW; infer(type='mbco') errors", {
  fit <- suppressWarnings(run(set_md_mediation(make_ipw_data(), Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw", weight_trim = 0.99)))
  ci <- infer(pool(fit), type = "mc", n.mc = 1e4)
  expect_true(is.numeric(ci$CI) && length(ci$CI) == 2)
  expect_true(ci$CI[1] < ci$CI[2])
  expect_error(infer(fit, type = "mbco"), "IPW")
})

test_that("se_type='sandwich' and 'model' give equal estimates but different vcov", {
  d <- make_ipw_data()
  sw <- suppressWarnings(pool(run(set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw", se_type = "sandwich", weight_trim = 0.99))))
  mo <- suppressWarnings(pool(run(set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw", se_type = "model", weight_trim = 0.99))))
  expect_equal(sw@pooled@estimates, mo@pooled@estimates)
  expect_false(isTRUE(all.equal(sw@cov_total, mo@cov_total)))
})

test_that("IPW standard errors equal sandwich::vcovHC() and the glm model variance", {
  skip_if_not_installed("sandwich")
  d <- make_ipw_data()
  d$Yb <- as.integer(d$Y > 0)
  for (y in c("Y", "Yb")) {
    fam <- if (y == "Y") stats::gaussian() else stats::binomial()
    fy <- stats::reformulate(c("X", "M", "C"), y)
    dat <- d[c("X", "C", "M", y)]
    fit_se <- function(se_type) {
      md <- set_md_mediation(dat, fy, M ~ X + C, treatment = "X", mediator = "M",
        method = "ipw", family_y = fam, se_type = se_type)
      tab <- pool(run(md))@tidy_table
      list(w = .ipw_weights(md), se = tab$std_error[match(c("a", "b", "c_prime"), tab$term)])
    }
    # A binomial fit with non-integer weights warns; the estimates are not affected.
    sw <- suppressWarnings(fit_se("sandwich"))
    mo <- suppressWarnings(fit_se("model"))
    cc <- !is.na(sw$w)
    dcc <- dat[cc, ]
    dcc$w <- sw$w[cc]
    gm <- stats::glm(M ~ X + C, data = dcc, weights = w)
    gy <- suppressWarnings(stats::glm(fy, data = dcc, weights = w, family = fam))
    ref <- function(v) sqrt(c(v(gm)["X", "X"], v(gy)["M", "M"], v(gy)["X", "X"]))
    expect_equal(sw$se, ref(function(g) sandwich::vcovHC(g, type = "HC3")), tolerance = 1e-8)
    expect_equal(mo$se, ref(stats::vcov), tolerance = 1e-8)
  }
})

test_that("per-variable weight_formula list is accepted", {
  d <- make_ipw_data()
  md <- set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw",
    weight_formula = list(M = ~ X + C, Y = ~ X + C), weight_trim = 0.99)
  fit <- suppressWarnings(run(md))
  expect_equal(fit@m, 1)
  expect_true(all(c("a", "b") %in% names(fit@per_imputation[[1]]@estimates)))
})

test_that("weight_trim caps extreme weights", {
  d <- make_ipw_data()
  w_full <- missingmed:::.ipw_weights(set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw", weight_trim = 1))
  w_trim <- missingmed:::.ipw_weights(set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw", weight_trim = 0.90))
  cc <- !is.na(w_full)
  cap <- stats::quantile(w_full[cc], 0.90, names = FALSE)
  # Trimmed weights are capped at the 90th percentile of the untrimmed weights.
  expect_lte(max(w_trim[cc]), cap + 1e-8)
  expect_lt(max(w_trim[cc]), max(w_full[cc]))
})

# ── Review fix: weights must align to rows when the missingness model has NAs ─

test_that("NAs in a missingness-model predictor do not misalign the weights", {
  d <- make_ipw_data()
  d$X[1:30] <- NA # treatment (stabilization numerator) now incomplete
  md <- set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw"
  )
  expect_no_warning(w <- missingmed:::.ipw_weights(md))
  cc <- stats::complete.cases(d[, c("X", "M", "Y", "C")])
  expect_length(w, nrow(d))
  expect_identical(is.na(w), !cc)
  expect_true(all(w[cc] > 0))
})

test_that("an incomplete weight_formula predictor on a complete case is refused", {
  d <- make_ipw_data()
  d$Z <- rnorm(nrow(d))
  d$Z[which(stats::complete.cases(d))[1:5]] <- NA # Z is not a model variable
  md <- set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw", weight_formula = ~ X + Z
  )
  expect_error(missingmed:::.ipw_weights(md), "5 complete-case row")
})

test_that("a weight_formula naming a non-column is refused", {
  d <- make_ipw_data()
  md <- set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw",
    weight_formula = list(Nope = ~ X)
  )
  expect_error(missingmed:::.ipw_weights(md), "Nope")
})

test_that("a per-variable weight_formula must cover every incomplete model variable", {
  d <- make_ipw_data()   # M and Y both incomplete
  mk <- function(wf) set_md_mediation(d, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw", weight_formula = wf)
  expect_error(missingmed:::.ipw_weights(mk(list(M = ~ X + C))), "'Y' is missing")
  expect_error(missingmed:::.ipw_weights(mk(list(Y = ~ X + C))), "'M' is missing")
  # covering both works, in either order
  w <- missingmed:::.ipw_weights(mk(list(Y = ~ X + C, M = ~ X + C)))
  expect_equal(sum(!is.na(w)), sum(stats::complete.cases(d)))
  # a complete variable needs no entry: only M incomplete -> list(M = ) is enough
  d2 <- d
  d2$Y[is.na(d2$Y)] <- 0
  md <- set_md_mediation(d2, Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", method = "ipw", weight_formula = list(M = ~ X + C))
  expect_no_error(missingmed:::.ipw_weights(md))
  # a joint formula is not affected
  expect_no_error(missingmed:::.ipw_weights(mk(~ X + C)))
})
