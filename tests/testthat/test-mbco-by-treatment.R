# mbco_d4() and infer(type = "mbco") with variance = "by_treatment".

skip_if_not_installed("mice")

gen_by <- function(n = 120, seed = 11) {
  set.seed(seed)
  X <- rep(c(0, 0, 1), length.out = n)
  C <- rnorm(n)
  O <- rnorm(n)
  s <- ifelse(X == 1, 2, 0.5)
  M <- 0.4 * X + 0.3 * C + s * rnorm(n)
  Y <- 0.2 * X + 0.3 * M + 0.4 * X * M + 0.2 * C + s * rnorm(n)
  data.frame(X, C, O, M, Y)
}

d_by <- gen_by()
ll_by <- function(f, d = d_by) .mm_group_ll(f, d, "X", "full", "mediator")

imp_by <- local({
  d <- d_by
  d$M[seq(2, 120, by = 5)] <- NA
  mice::mice(d, m = 4, maxit = 2, method = "norm", printFlag = FALSE, seed = 3)
})
list_by <- unclass(mice::complete(imp_by, "all"))
d4_by <- function(l = list_by, fy = Y ~ X * M + C, fm = M ~ X + C, ...) {
  mbco_d4(l, fy, fm, treatment = "X", mediator = "M", ...)
}
each_by <- function(...) {
  change <- substitute(transform(d, ...))
  lapply(list_by, function(d) eval(change))
}

# ── The likelihood ──────────────────────────────────────────────────────────

test_that("the log-likelihood equals nlme::gls(varIdent, ML)", {
  # Stored from nlme::gls(f, d, weights = varIdent(form = ~ 1 | X), method = "ML").
  expect_equal(ll_by(M ~ X + C), -138.97488138, tolerance = 1e-8)
  expect_equal(ll_by(M ~ C), -141.95115413, tolerance = 1e-8)
  expect_equal(ll_by(Y ~ X * M + C), -141.04194418, tolerance = 1e-8)
  expect_equal(ll_by(Y ~ X + C), -158.20667764, tolerance = 1e-8)
  expect_equal(ll_by(M ~ X + offset(O)), -209.52976433, tolerance = 1e-8)
})

test_that("a model saturated in the treatment is two separate regressions", {
  sep <- vapply(split(d_by, d_by$X), function(z) as.numeric(logLik(lm(Y ~ M + C, z))), 0)
  expect_equal(ll_by(Y ~ X * (M + C)), sum(sep), tolerance = 1e-8)
})

test_that("rows with NA are dropped together with their group label", {
  d <- d_by
  d$C[c(1, 3, 6)] <- NA
  expect_equal(ll_by(M ~ X + C, d), ll_by(M ~ X + C, d_by[-c(1, 3, 6), ]))
})

test_that("the highest of several peaks is found", {
  # With one common mean, a search from equal variances stops at a lower peak here.
  M <- c(0.187, 0.286, 1.253, -1.56, 0.882, 0.953, 0.623, 0.527, 1.787, 1.727, 1.789)
  X <- rep(0:1, c(8, 3))
  profile <- function(mu) {
    s2 <- c(mean((M[X == 0] - mu)^2), mean((M[X == 1] - mu)^2))
    -sum(c(8, 3) * (log(2 * pi * s2) + 1)) / 2
  }
  from_equal <- mean(M)
  for (i in 1:5000) {
    w <- 1 / c(mean((M[X == 0] - from_equal)^2), mean((M[X == 1] - from_equal)^2))[X + 1]
    from_equal <- sum(w * M) / sum(w)
  }
  top <- optimize(profile, c(1.7, 1.85), maximum = TRUE, tol = 1e-10)$objective
  expect_gt(top - profile(from_equal), 1)
  expect_equal(ll_by(M ~ 1, data.frame(X, M)), top, tolerance = 1e-8)
})

test_that("a group that the model fits exactly stops", {
  few <- d_by[c(which(d_by$X == 0), which(d_by$X == 1)[1:3]), ]
  expect_error(ll_by(Y ~ X * M + C, few), "too few rows (3)", fixed = TRUE)
  expect_error(ll_by(Y ~ X * M + C, few), "variance = \"equal\"", fixed = TRUE)
})

# ── The test ────────────────────────────────────────────────────────────────

test_that("the default is unchanged and recorded", {
  r <- d4_by()
  expect_identical(r, d4_by(variance = "equal"))
  expect_identical(r@variance, "equal")
  expect_identical(d4_by(variance = "by_treatment")@variance, "by_treatment")
  expect_false(isTRUE(all.equal(r[["p"]], d4_by(variance = "by_treatment")[["p"]])))
})

test_that("D4 is built from the group likelihoods of all three models", {
  lls <- function(d) {
    c(full = ll_by(M ~ X + C, d) + ll_by(Y ~ X + M + C, d),
      a = ll_by(M ~ C, d) + ll_by(Y ~ X + M + C, d),
      b = ll_by(M ~ X + C, d) + ll_by(Y ~ X + C, d))
  }
  # The outcome model cancels from D4 when the a = 0 branch wins, so check each part.
  provider <- .mm_glm_provider(Y ~ X + M + C, M ~ X + C, gaussian(), gaussian(), "X", "M", "X")
  expect_equal(provider(list_by[[1]])[c("full", "a", "b")], lls(list_by[[1]]), tolerance = 1e-8)
  s <- lls(do.call(rbind, list_by))
  key <- if (s[["a"]] >= s[["b"]]) "a" else "b"
  d_k <- vapply(list_by, function(d) 2 * (lls(d)[["full"]] - lls(d)[[key]]), 0)
  want <- .mm_d4_from_stats(d_k, 2 * (s[["full"]] - s[[key]]) / 4, k = 1)
  got <- d4_by(fy = Y ~ X + M + C, variance = "by_treatment")
  expect_equal(S7::S7_data(got), want, tolerance = 1e-8)
  expect_identical(got@stacked_branch, key)
})

test_that("group labels, shift and scale do not matter", {
  r <- S7::S7_data(d4_by(variance = "by_treatment"))
  z <- each_by(X = 1 - X, M = 100 * M + 7, Y = Y / 1000 - 3)
  expect_equal(S7::S7_data(d4_by(z, variance = "by_treatment")), r, tolerance = 1e-5)
})

test_that("infer() gives the result of mbco_d4()", {
  fit <- run(set_md_mediation(imp_by, Y ~ X * M + C, M ~ X + C, treatment = "X", mediator = "M"))
  expect_identical(S7::S7_data(infer(fit, type = "mbco", variance = "by_treatment")),
    S7::S7_data(d4_by(variance = "by_treatment")))
  expect_warning(
    expect_warning(infer(fit, type = "mc", treatment_level = 1, variance = "by_treatment"),
      "Ignored for type = \"mc\": `variance`", fixed = TRUE),
    "fewer than 5"
  )
})

test_that("only the normal model gets a variance per group", {
  l <- each_by(Y = as.numeric(Y > 0))
  r <- d4_by(l, Y ~ X + M + C, family_y = binomial(), variance = "by_treatment")
  # The b branch depends on the binary outcome only, so it must not change.
  p1 <- .mm_glm_provider(Y ~ X + M + C, M ~ X + C, binomial(), gaussian(), "X", "M", "X")(l[[1]])
  p0 <- .mm_glm_provider(Y ~ X + M + C, M ~ X + C, binomial(), gaussian(), "X", "M")(l[[1]])
  expect_equal(p1[["full"]] - p1[["b"]], p0[["full"]] - p0[["b"]], tolerance = 1e-8)
  expect_false(isTRUE(all.equal(p1[["full"]] - p1[["a"]], p0[["full"]] - p0[["a"]])))
  expect_true(is.finite(r[["p"]]))
})

# ── Refusals ────────────────────────────────────────────────────────────────

test_that("inputs the option cannot handle stop", {
  by <- "by_treatment"
  expect_error(d4_by(each_by(X = X + C), variance = by), "exactly two values")
  z <- list_by
  z[[2]]$X[1] <- 1 - z[[2]]$X[1]
  expect_error(d4_by(z, variance = by), "without imputed values")
  expect_error(d4_by(each_by(M = +(M > 0), Y = +(Y > 0)), Y ~ X + M, M ~ X,
    family_y = binomial(), family_m = binomial(), variance = by), "normal models only")
  expect_error(d4_by(each_by(M = exp(M)), family_m = gaussian("log"), variance = by), "identity link")
  expect_error(mbco_d4(list_by, model = "M ~ X\nY ~ M + X", treatment = "X", mediator = "M",
    outcome = "Y", variance = by), "glm models only")
  expect_error(d4_by(variance = "group"), "should be one of")
})

test_that("infer() refuses the option for lavaan fits", {
  fit <- run(set_md_mediation(imp_by, engine = "lavaan", model = "M ~ X\nY ~ M + X",
    treatment = "X", mediator = "M", outcome = "Y"))
  expect_error(infer(fit, type = "mbco", variance = "by_treatment"), "glm models only")
})

test_that("fewer than 20 rows in a group warn, 20 do not", {
  keep <- function(k) c(which(d_by$X == 0), which(d_by$X == 1)[seq_len(k)])
  cut <- function(k) lapply(list_by, function(d) d[keep(k), ])
  expect_warning(d4_by(cut(19), variance = "by_treatment"), "only 19 complete rows")
  expect_no_warning(d4_by(cut(20), variance = "by_treatment"))
  expect_no_warning(d4_by(cut(19)))
})

test_that("infer() counts the rows that were complete before imputation", {
  d <- d_by
  d$M[which(d$X == 1)[1:21]] <- NA
  imp <- mice::mice(d, m = 2, maxit = 1, method = "norm", printFlag = FALSE, seed = 3)
  fit <- run(set_md_mediation(imp, Y ~ X + M, M ~ X, treatment = "X", mediator = "M"))
  expect_warning(infer(fit, type = "mbco", variance = "by_treatment"), "only 19 complete rows")
})

# ── Output ──────────────────────────────────────────────────────────────────

test_that("print() names the variance model, also for results saved before it existed", {
  expect_output(print(d4_by(variance = "by_treatment")), "error variance: one per treatment group")
  old <- d4_by()
  expect_no_match(paste(capture.output(print(old)), collapse = " "), "error variance")
  attr(old, "variance") <- NULL
  expect_output(print(old), "D4-stacked MBCO")
})
