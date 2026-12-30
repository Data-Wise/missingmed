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
ll_by <- function(f, d = d_by) as.numeric(.mm_group_ll(.mm_design(f, d), d, "X", "full", "mediator"))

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

test_that("the highest of three peaks is found in a model with covariates", {
  X <- rep(0:1, each = 24)
  u <- rep(c(-1, 1), 24)
  v <- rep(c(-1, -1, 1, 1), 12)
  M <- 20 * X + (1 + .25 * X) * u
  C <- ifelse(X == 1, 10, .125) * v
  Y <- .17 * M + X * (M + C) + (1 + 9 * X) * u * v * sqrt(.001)
  d <- data.frame(X, M, C, Y)
  # nlme::gls() reaches this value when started at varIdent(value = 10).
  expect_equal(ll_by(Y ~ X + M + C, d), -24.69719, tolerance = 1e-6)
  expect_equal(ll_by(Y ~ X + C, d), -40.67536, tolerance = 1e-6)
})

test_that("the search matches a brute-force profile", {
  brute <- function(f, d) {
    x <- model.matrix(f, d)
    y <- model.response(model.frame(f, d))
    n <- c(sum(d$X == 0), sum(d$X == 1))
    at <- function(t) {
      e <- lm.wfit(x, y, ifelse(d$X == 0, 1, exp(-t)))$residuals
      -sum(n * (log(2 * pi * c(mean(e[d$X == 0]^2), mean(e[d$X == 1]^2))) + 1)) / 2
    }
    t <- seq(-15, 15, length.out = 400)
    v <- vapply(t, at, 0)
    max(vapply(order(-v)[1:3], function(i) {
      optimize(at, t[i] + c(-.2, .2), maximum = TRUE, tol = 1e-10)$objective
    }, 0))
  }
  set.seed(4)
  for (i in 1:40) {
    X <- rep(0:1, sample(6:25, 2))
    n <- length(X)
    C <- rnorm(n) * ifelse(X == 1, 10^runif(1, -1, 1), 1) + sample(c(0, 10), 1) * X
    M <- sample(0:2, 1) * X * C + C + rnorm(n) * ifelse(X == 1, 10^runif(1, -1, 1), 1)
    d <- data.frame(X, C, M)
    f <- list(M ~ 1, M ~ C, M ~ X + C)[[i %% 3 + 1]]
    expect_equal(ll_by(f, d), brute(f, d), tolerance = 1e-6)
  }
})

test_that("treatment values that print alike are one group, whatever the row order", {
  d <- d_by
  d$X <- d$X + rep(c(0, 1e-15), length.out = nrow(d)) * (d$X == 1)
  expect_length(unique(d$X), 3L)
  # The first row decides which group comes first.
  first <- vapply(which(d$X >= 1)[1:4], function(i) ll_by(M ~ C, d[c(i, seq_len(nrow(d))[-i]), ]), 0)
  expect_equal(first, rep(ll_by(M ~ C), 4))
})

test_that("a treatment that is a matrix is refused", {
  d <- data.frame(M = rnorm(60), Y = rnorm(60))
  d$X <- cbind(rep(0:1, 30), rep(0:1, 30))
  expect_error(mbco_d4(list(d, d), Y ~ X + M, M ~ X, treatment = "X", mediator = "M", variance = "by_treatment"),
    "exactly two values")
})

test_that("many columns that are constant within one group do not break the fit", {
  for (seed in 1:3) {
    set.seed(seed)
    d <- data.frame(X = rep(0:1, 200), S = factor(sample(25, 400, TRUE)))
    d$M <- 0.5 * d$X + (1 + d$X) * rnorm(400)
    # Saturated in X, so the likelihood is that of the two groups' own regressions.
    own <- as.numeric(logLik(lm(M ~ 1, d, subset = X == 0)) + logLik(lm(M ~ S, d, subset = X == 1)))
    expect_equal(ll_by(M ~ X + X:S, d), own, tolerance = 1e-8)
  }
})

test_that("an exact fit is found when a column is tiny in one group", {
  d <- transform(d_by, X = ifelse(X == 0, 1e-12, 1), M = ifelse(X == 0, 1, M))
  expect_error(ll_by(M ~ 0 + X, d), "fits every row of a treatment group exactly")
})

test_that("a treatment group without usable rows stops with a clear message", {
  d <- transform(d_by, C = ifelse(X == 1, -1, exp(C)))
  suppressWarnings({
    expect_error(ll_by(M ~ X + log(C), d), "no usable rows in one treatment group")
    expect_error(ll_by(M ~ 0 + offset(log(C)), d), "no usable rows in one treatment group")
  })
})

test_that("more columns than rows give no warning when most are redundant", {
  d <- d_by[1:12, ]
  for (j in 2:14) d[[paste0("C", j)]] <- j * d$C
  f <- reformulate(c("X", "C", paste0("C", 2:14)), "M")
  expect_silent(ll <- ll_by(f, d))
  expect_equal(ll, ll_by(M ~ X + C, d))
})

test_that("an exact fit is told from a small residual spread", {
  # Rounding of a large stored mean is not variation.
  expect_error(ll_by(M ~ C, transform(d_by, M = 1.7e9 + ifelse(X == 1, 0.1 * C, M))), "exactly")
  # Residuals 1e-13 times the response are, if the response is stored more finely.
  e <- transform(d_by, M = M - mean(M))
  small <- transform(e, M = 1000 * X + 1e-10 * M)
  expect_equal(ll_by(M ~ X + C, small), ll_by(M ~ X + C, e) + nrow(e) * log(1e10), tolerance = 1e-4)
})

test_that("a group that the model fits exactly stops", {
  few <- d_by[c(which(d_by$X == 0), which(d_by$X == 1)[1:3]), ]
  expect_error(ll_by(Y ~ X * M + C, few), "variance = \"equal\"", fixed = TRUE)
  # Many rows, but no residual variance in one group.
  expect_error(ll_by(M ~ X, transform(d_by, M = ifelse(X == 1, 1, M))), "exactly")
  expect_error(ll_by(M ~ C, transform(d_by, M = ifelse(X == 1, 2 * C, M))), "exactly")
})

test_that("a response that is not one numeric variable stops, as in glm()", {
  expect_error(ll_by(M ~ X, transform(d_by, M = factor(round(M)))), "one numeric variable")
  expect_error(ll_by(cbind(M, Y) ~ X), "one numeric variable")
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

test_that("a factor or text treatment works like a 0/1 one", {
  r <- S7::S7_data(d4_by(variance = "by_treatment"))
  expect_equal(S7::S7_data(d4_by(each_by(X = factor(X)), variance = "by_treatment")), r)
  z <- each_by(X = ifelse(X == 1, "new", "usual"))
  expect_equal(S7::S7_data(d4_by(z, variance = "by_treatment")), r, tolerance = 1e-6)
  z[[2]]$X[1] <- "new"
  expect_error(d4_by(z, variance = "by_treatment"), "without imputed values")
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
    outcome = "Y", variance = by), "not available for lavaan models")
  expect_error(d4_by(variance = "group"), "should be one of")
})

test_that("infer() refuses the option for lavaan fits", {
  fit <- run(set_md_mediation(imp_by, engine = "lavaan", model = "M ~ X\nY ~ M + X",
    treatment = "X", mediator = "M", outcome = "Y"))
  expect_error(infer(fit, type = "mbco", variance = "by_treatment"), "not available for lavaan models")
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

test_that("infer() refuses a treatment that was imputed, also if all imputations agree", {
  d <- d_by
  d$X[1] <- NA
  imp <- mice::mice(d, m = 2, maxit = 1, method = "pmm", printFlag = FALSE, seed = 1)
  imp$imp$X[] <- 0
  fit <- run(set_md_mediation(imp, Y ~ X + M, M ~ X, treatment = "X", mediator = "M"))
  expect_error(infer(fit, type = "mbco", variance = "by_treatment"), "without imputed values")
})

test_that("only rows and models that matter count for the small-group warning", {
  d <- d_by
  d$Y <- as.numeric(d$Y > 0)
  d$Y[which(d$X == 1)[1:25]] <- NA
  imp <- suppressWarnings(mice::mice(d, m = 2, maxit = 1, method = "pmm", printFlag = FALSE, seed = 1))
  fit <- run(set_md_mediation(imp, Y ~ X + M + C, M ~ X + C, treatment = "X", mediator = "M",
    family_y = binomial()))
  # The normal mediator model uses all 40 treated rows.
  expect_no_warning(infer(fit, type = "mbco", variance = "by_treatment"))
  fit@source@original_data <- data.frame()
  expect_no_warning(infer(fit, type = "mbco", variance = "by_treatment"))
})

test_that("a term that refuses missing values, such as poly(), works", {
  d <- d_by
  d$C[which(d$X == 1)[1:10]] <- NA
  imp <- mice::mice(d, m = 2, maxit = 1, method = "norm", printFlag = FALSE, seed = 1)
  fit <- run(set_md_mediation(imp, Y ~ X + M + poly(C, 2), M ~ X, treatment = "X", mediator = "M"))
  want <- mbco_d4(unclass(mice::complete(imp, "all")), Y ~ X + M + poly(C, 2), M ~ X,
    treatment = "X", mediator = "M", variance = "by_treatment")
  expect_identical(infer(fit, type = "mbco", variance = "by_treatment"), want)
})

test_that("the warning counts the rows usable in every imputation", {
  one <- transform(d_by, C = exp(C))
  two <- one
  two$C[which(d_by$X == 1)[1:25]] <- -1
  for (imps in list(list(one, two), list(two, one))) {
    w <- capture_warnings(d4_by(imps, Y ~ X + M + log(C), M ~ X, variance = "by_treatment"))
    expect_match(w, "only 15 complete rows", all = FALSE)
  }
})

test_that("extreme group differences do not lose accuracy", {
  # A slope of 1e5 in one small group and none in the other. The exact value comes
  # from the profile over each group's own regression.
  set.seed(26)
  X <- rep(0:1, c(20, 200))
  C <- rnorm(220)
  M <- 0.5 * X + 0.3 * C + rnorm(220)
  Y <- ifelse(X == 0, 1e5 * C + rnorm(220), 0.001 * rnorm(220))
  expect_equal(ll_by(Y ~ X + C, data.frame(X, C, M, Y)), 826.807883, tolerance = 1e-8)
  # A covariate that is almost constant in one group.
  set.seed(123)
  X <- rep(0:1, c(10, 200))
  C <- ifelse(X == 0, rnorm(210), 1e-7 * rnorm(210))
  Y <- ifelse(X == 0, C + rnorm(210), 1e7 * C + rnorm(210, 0, 1e-3))
  expect_equal(ll_by(Y ~ X + C, data.frame(X, C, Y)), 923.5897, tolerance = 1e-6)
  Y <- ifelse(X == 0, C + rnorm(210), 1e7 * C)
  expect_error(ll_by(Y ~ X + C, data.frame(X, C, Y)), "fits every row of a treatment group exactly")
})

test_that("the row order does not matter, also with a term present in one group only", {
  # X:M is zero for the controls, where C is almost constant.
  set.seed(42)
  X <- rep(c(1, 0), each = 30)
  for (tiny in c(5e-5, 1e-6, 1e-7)) {
    C <- ifelse(X == 1, rnorm(60), tiny * rnorm(60))
    M <- 0.5 * X + 0.3 * C + rnorm(60, sd = ifelse(X == 1, 2, 0.5))
    Y <- 0.2 * X + 0.3 * M + 0.4 * X * M + rnorm(60, sd = ifelse(X == 1, 2, 0.5))
    d <- data.frame(X, C, M, Y)
    # With every term but C free in both groups, the maximum is that of two regressions.
    d$C <- ifelse(X == 1, 0, C)
    two <- sum(vapply(0:1, function(x) {
      as.numeric(logLik(lm(if (x) Y ~ M else Y ~ M + C, d[X == x, ], tol = 1e-12)))
    }, 0))
    expect_equal(ll_by(Y ~ X * M + C, d), two, tolerance = 1e-7)
    d$C <- C
    expect_equal(ll_by(Y ~ X * M + C, d), ll_by(Y ~ X * M + C, d[60:1, ]), tolerance = 1e-7)
  }
})

test_that("an exact fit is told apart from a large mean", {
  # An exact quadratic in the calendar year in one group.
  set.seed(1)
  X <- rep(0:1, each = 30)
  C <- 2026 + rnorm(60)
  M <- 0.5 * X + 0.5 * (C - 2026) + 0.1 * (C - 2026)^2 + ifelse(X == 1, 0, rnorm(60))
  expect_error(ll_by(M ~ X + C + I(C^2), data.frame(X, C, M)),
    "fits every row of a treatment group exactly")
  z <- transform(d_by, Y = 1.7e9 + 0.001 * Y)
  expect_equal(ll_by(Y ~ X + M + C, z), ll_by(Y ~ X + M + C, transform(d_by, Y = 0.001 * Y)),
    tolerance = 1e-4) # Y itself is rounded at this size
})

test_that("infer() refuses observed treatment values that were replaced", {
  where <- is.na(d_by)
  where[1, "X"] <- TRUE
  new <- d_by
  new$X[1] <- 1 - new$X[1]
  imp <- mice::mice(d_by, m = 2, maxit = 1, method = "pmm", where = where, seed = 1, printFlag = FALSE)
  imp$imp$X[1, ] <- new$X[1]
  fit <- run(set_md_mediation(imp, Y ~ X + M, M ~ X, treatment = "X", mediator = "M"))
  expect_error(infer(fit, type = "mbco", variance = "by_treatment"), "without imputed values")
})

test_that("a one-column matrix or an array works like a vector", {
  p <- d4_by(variance = "by_treatment")[["p"]]
  expect_equal(d4_by(each_by(X = array(X, length(X))), variance = "by_treatment")[["p"]], p)
  expect_equal(d4_by(each_by(Y = array(Y, length(Y))), variance = "by_treatment")[["p"]], p)
  scaled <- d4_by(each_by(X = scale(X)), fy = Y ~ X + M + C, variance = "by_treatment")
  expect_equal(scaled[["p"]], d4_by(fy = Y ~ X + M + C, variance = "by_treatment")[["p"]])
})

test_that("a family may be a name or a function, as in glm()", {
  r <- d4_by(variance = "by_treatment")
  expect_identical(d4_by(variance = "by_treatment", family_y = "gaussian", family_m = gaussian), r)
})

test_that("large means and nearly flat likelihoods do not change the fit", {
  z <- transform(d_by, M = M + 1e7, C = C - 1e7)
  expect_equal(ll_by(Y ~ X + M + C, z), ll_by(Y ~ X + M + C), tolerance = 1e-6)
  expect_equal(S7::S7_data(d4_by(each_by(M = M + 1e7), variance = "by_treatment")),
    S7::S7_data(d4_by(variance = "by_treatment")), tolerance = 1e-4)
  expect_equal(d4_by(each_by(Y = 1.7e9 + 0.01 * Y), variance = "by_treatment")[["p"]],
    d4_by(variance = "by_treatment")[["p"]], tolerance = 1e-3)
  # Group means two standard deviations apart: the likelihood is flat at its top.
  set.seed(2)
  X <- rep(0:1, each = 2000)
  d <- data.frame(X, M = 2 * X + rnorm(4000))
  expect_equal(ll_by(M ~ 1, d), -7073.849, tolerance = 1e-7)
})

test_that("rows lost by a transformation do not count as complete", {
  z <- each_by(C2 = ifelse(X == 1 & cumsum(X) > 17, -1, exp(C / 2 + O)))
  seen <- character()
  withCallingHandlers(d4_by(z, Y ~ X + M + log(C2), M ~ X + log(C2), variance = "by_treatment"),
    warning = function(w) {
      seen <<- c(seen, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
  expect_length(grep("only 17 complete rows", seen), 1L)
})

# ── Output ──────────────────────────────────────────────────────────────────

test_that("print() names the variance model, also for results saved before it existed", {
  expect_output(print(d4_by(variance = "by_treatment")), "error variance: one per treatment group")
  old <- d4_by()
  expect_no_match(paste(capture.output(print(old)), collapse = " "), "error variance")
  attr(old, "variance") <- NULL
  expect_output(print(old), "D4-stacked MBCO")
})

test_that("the constructor keeps its earlier argument order", {
  r <- MbcoMIResult(S7::S7_data(d4_by()), "fixed", 1, 4, "a", FALSE, 1, NA_real_)
  expect_identical(r@variance, "equal")
  expect_error(MbcoMIResult(S7::S7_data(d4_by()), "fixed", 1, 4, "a", FALSE, 1, NA_real_, "both"), "@variance")
})
