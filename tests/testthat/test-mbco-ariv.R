# infer(type = "mbco", ariv = ) and mbco_d4() (issue #19).
#
# The fixture holds three synthetic mice implists whose imputations disagree on
# the winning MBCO branch, medsim 0.5.1's D4/p/r4/nu for both ARIV variants, and
# missingmed's pre-#19 infer(type = "mbco") vector. Regenerate it with
# data-raw/make-mbco-d4-fixture.R.

skip_if_not_installed("medfit")
skip_if_not_installed("mice")

fx <- readRDS(test_path("fixtures", "mbco-d4-medsim-0.5.1.rds"))

# Element-wise relative tolerance, with Inf == Inf: nu is Inf when r4 clamps to
# 0. expect_equal()'s tolerance is a mean relative difference over the whole
# vector, which would let a small p hide behind a large nu.
expect_rel_equal <- function(object, expected, tol = 1e-10) {
  object <- unname(object)
  expected <- unname(expected)
  expect_identical(is.infinite(object), is.infinite(expected))
  fin <- is.finite(expected)
  rel <- abs(object[fin] - expected[fin]) / pmax(abs(expected[fin]), .Machine$double.xmin)
  expect_lt(max(rel), tol)
}

d4_case <- function(case, ariv) {
  mbco_d4(case$implist, case$formula_y, case$formula_m,
    family_y = stats::gaussian(), family_m = stats::gaussian(),
    treatment = "X", mediator = "M", ariv = ariv
  )
}

fit_case <- function(case) {
  run(set_md_mediation(case$mids, case$formula_y, case$formula_m,
    treatment = "X", mediator = "M"
  ))
}

# Hand-built implists: mbco_d4() takes data frames, so these need no mice and
# stay fixed if mice's RNG use ever changes.
gen_d <- function(n, a, b, seed, xm = 0) {
  set.seed(seed)
  C <- rnorm(n)
  X <- rnorm(n)
  M <- a * X + 0.3 * C + rnorm(n)
  Y <- b * M + 0.2 * X + xm * X * M + 0.3 * C + rnorm(n)
  data.frame(X = X, M = M, Y = Y, C = C)
}

# ── Parity with medsim 0.5.1 ────────────────────────────────────────────────

test_that("mbco_d4() matches medsim 0.5.1 under both ariv values", {
  for (case in fx$cases) {
    for (ariv in c("fixed", "own")) {
      r <- d4_case(case, ariv)
      expect_rel_equal(r[c("D4", "p", "r4", "nu")], case$expected[[ariv]])
      expect_identical(r@ariv, ariv)
      expect_identical(r@stacked_branch, case$stacked_branch)
      expect_identical(r@branch_mix, case$branch_mix)
      expect_equal(r@p_branch_a, case$p_branch_a)
      expect_equal(r@k, 1)
      expect_equal(r@m, 5)
    }
  }
})

test_that("the fixture exercises both stacked branches and nu = Inf", {
  expect_setequal(vapply(fx$cases, `[[`, "", "stacked_branch"), c("a", "b"))
  nu_own <- vapply(fx$cases, function(z) z$expected$own[["nu"]], numeric(1))
  expect_true(any(is.infinite(nu_own)))
  expect_true(any(is.finite(nu_own)))
})

# ── ariv = "own" reproduces the pre-#19 output ──────────────────────────────

test_that("ariv = 'own' is bit-identical to the old infer(type = 'mbco')", {
  for (case in fx$cases) {
    r <- infer(fit_case(case), type = "mbco", ariv = "own")
    # The pre-#19 driver (helper-legacy-mbco.R), run in this session on the
    # same imputations, so the comparison does not depend on platform floating
    # point. The vector frozen on the fixture's machine is a cross-check, held
    # to the file's default 1e-10: it is exact on the fixture's machine but off
    # by ~3e-12 on r-universe's CRAN-built R for macOS arm64.
    old <- legacy_d4_mbco(mice::complete(case$mids, action = "all"),
      case$formula_y, case$formula_m, stats::gaussian(), stats::gaussian(),
      "X", "M"
    )
    expect_rel_equal(old, case$legacy_own)
    expect_identical(S7::S7_data(r), old)
    expect_identical(r["p"], old["p"])
    expect_identical(r[["p"]], old[["p"]])
    expect_identical(r[c("D4", "nu")], old[c("D4", "nu")])
    # Documented behavior changes: the object is not the bare vector, and `$`
    # errors (the old vector had no `$` either).
    expect_false(identical(r, old))
    expect_error(r$p)
  }
})

test_that("ariv defaults to 'fixed' in infer() and mbco_d4()", {
  case <- fx$cases$seed9
  fit <- fit_case(case)
  r_def <- infer(fit, type = "mbco")
  r_fix <- infer(fit, type = "mbco", ariv = "fixed")
  expect_identical(r_def@ariv, "fixed")
  expect_identical(S7::S7_data(r_def), S7::S7_data(r_fix))
  expect_identical(
    S7::S7_data(d4_case(case, "fixed")),
    S7::S7_data(mbco_d4(case$implist, case$formula_y, case$formula_m,
      treatment = "X", mediator = "M"
    ))
  )
  expect_error(infer(fit, type = "mbco", ariv = "stacked"), "should be one of")
})

test_that("infer() and mbco_d4() agree on the same imputations", {
  case <- fx$cases$seed28
  for (ariv in c("fixed", "own")) {
    expect_identical(
      S7::S7_data(infer(fit_case(case), type = "mbco", ariv = ariv)),
      S7::S7_data(d4_case(case, ariv))
    )
  }
})

test_that("with no branch mixing, 'fixed' and 'own' coincide", {
  implist <- lapply(1:4, function(s) gen_d(300, a = 0.5, b = 0, seed = 100 + s))
  own <- mbco_d4(implist, Y ~ X + M + C, M ~ X + C, treatment = "X",
    mediator = "M", ariv = "own")
  fix <- mbco_d4(implist, Y ~ X + M + C, M ~ X + C, treatment = "X",
    mediator = "M", ariv = "fixed")
  expect_false(fix@branch_mix)
  expect_identical(fix@stacked_branch, "b")
  expect_equal(S7::S7_data(fix), S7::S7_data(own), tolerance = 1e-12)
})

# ── The result class ────────────────────────────────────────────────────────

test_that("the result is an MbcoMIResult with parent class_double", {
  r <- d4_case(fx$cases$seed26, "fixed")
  expect_true(S7::S7_inherits(r, MbcoMIResult))
  expect_true(is.numeric(r))
  expect_true(is.double(S7::S7_data(r)))
  expect_named(r, c("D4", "p", "r4", "nu", "d_S"))
  expect_length(S7::S7_data(r), 5L)
  expect_type(r[["p"]], "double")
  expect_null(attributes(r[["p"]]))
  expect_false(S7::S7_inherits(r["p"]))
  expect_error(r[["p_value"]], "subscript out of bounds")
})

test_that("MbcoMIResult validates its properties", {
  v <- c(D4 = 1, p = 0.3, r4 = 0, nu = Inf, d_S = 1)
  ok <- function(...) {
    args <- utils::modifyList(list(
      .data = v, ariv = "fixed", k = 1, m = 5, stacked_branch = "a",
      branch_mix = FALSE, p_branch_a = 1
    ), list(...))
    do.call(MbcoMIResult, args)
  }
  expect_no_error(ok())
  expect_error(ok(ariv = "both"), "@ariv")
  expect_error(ok(stacked_branch = "c"), "@stacked_branch")
  expect_error(ok(p_branch_a = 2), "@p_branch_a")
  expect_error(ok(.data = c(D4 = 1, p = 0.3)), "D4, p, r4, nu, d_S")
})

test_that("print() and tidy() report the test and the branch diagnostics", {
  r <- d4_case(fx$cases$seed26, "fixed")
  out <- capture.output(print(r))
  expect_match(out[1], "MbcoMIResult")
  expect_true(any(grepl("F(1,", out, fixed = TRUE)))
  expect_true(any(grepl("ariv = \"fixed\"", out, fixed = TRUE)))
  expect_true(any(grepl("b = 0", out, fixed = TRUE)))
  expect_true(any(grepl("mixed", out)))
  capture.output(expect_invisible(print(r)))

  tb <- tidy(r)
  expect_s3_class(tb, "tbl_df")
  expect_equal(nrow(tb), 1L)
  expect_named(tb, c("term", "statistic", "df1", "df2", "p_value", "r4", "d_S",
    "ariv", "stacked_branch", "branch_mix", "p_branch_a", "m"))
  expect_identical(tb$p_value, r[["p"]])
  expect_identical(tb$df2, r[["nu"]])
  expect_identical(tb$df1, r@k)
})

# ── Different k across branches (X:M interaction) ───────────────────────────

xm_implist <- function() {
  # Y ~ X * M + C: dropping the b-path removes M and X:M (k = 2); dropping the
  # a-path from M ~ X + C removes X (k = 1). Imputations 1-3 have a weak a-path
  # (a = 0 wins), 4-5 a weak b-path (b = 0 wins).
  c(
    lapply(1:3, function(s) gen_d(300, a = 0.05, b = 0.5, seed = 10 + s, xm = 0.3)),
    lapply(4:5, function(s) gen_d(300, a = 0.6, b = 0.02, seed = 10 + s))
  )
}

test_that("X:M: 'own' refuses mixed k, 'fixed' uses the stacked fit's k", {
  il <- xm_implist()
  args <- list(il, Y ~ X * M + C, M ~ X + C, treatment = "X", mediator = "M")
  expect_error(do.call(mbco_d4, c(args, ariv = "own")),
    "different number of parameters")
  r <- do.call(mbco_d4, c(args, ariv = "fixed"))
  expect_true(r@branch_mix)
  expect_equal(r@p_branch_a, 0.6)
  stacked <- do.call(rbind, il)
  k_stacked <- if (r@stacked_branch == "a") {
    mbco_k(M ~ X + C, "X", stacked)
  } else {
    mbco_k(Y ~ X * M + C, "M", stacked)
  }
  expect_equal(r@k, k_stacked)
  expect_true(all(is.finite(S7::S7_data(r)[c("D4", "p", "r4", "d_S")])))
  expect_true(any(grepl(paste0("F(", r@k, ","), capture.output(print(r)),
    fixed = TRUE)))
})

# ── k guard ─────────────────────────────────────────────────────────────────

sparse_level_implist <- function() {
  il <- lapply(1:3, function(s) {
    d <- gen_d(300, a = 0.4, b = 0.3, seed = 30 + s)
    d$F <- factor(rep(c("u", "v", "w"), length.out = 300))
    d
  })
  # Level "w" is absent from imputation 2 but kept as a level, so the design
  # matrix keeps its column (ncol is unchanged) and loses rank.
  il[[2]]$F[il[[2]]$F == "w"] <- "v"
  il
}

test_that("'fixed' accepts a sparse level of a main-effect factor (k unchanged)", {
  # The task's reproduction: level "z" of G appears only in imputation 2. It
  # lowers the full and the b-nulled outcome ranks alike, so k = 1 everywhere.
  # The pre-fix guard compared the ranks themselves and errored here.
  set.seed(7)
  n <- 300
  mk <- function(lv) {
    X <- rnorm(n)
    G <- factor(sample(lv, n, TRUE), levels = c("p", "q", "z"))
    M <- .5 * X + rnorm(n)
    Y <- .3 * M + .2 * X + .3 * (G == "q") + rnorm(n)
    data.frame(X, M, Y, G)
  }
  implist <- list(mk(c("p", "q")), mk(c("p", "q", "z")), mk(c("p", "q")))
  args <- list(implist, Y ~ X + M + G, M ~ X, treatment = "X", mediator = "M")
  fix <- do.call(mbco_d4, c(args, ariv = "fixed"))
  own <- do.call(mbco_d4, c(args, ariv = "own"))
  expect_equal(fix@k, 1)
  expect_equal(own@k, 1)
  expect_identical(fix@stacked_branch, "b")
  expect_false(fix@branch_mix)
  expect_equal(own[["D4"]], 13.242, tolerance = 1e-3)
  expect_equal(S7::S7_data(fix), S7::S7_data(own), tolerance = 1e-12)

  # The same with the sparse factor in both submodels.
  il <- sparse_level_implist()
  r <- mbco_d4(il, Y ~ X + M + C + F, M ~ X + C + F, treatment = "X",
    mediator = "M", ariv = "fixed")
  expect_equal(r@k, 1)
  expect_true(all(is.finite(S7::S7_data(r)[c("D4", "p", "r4", "d_S")])))
})

test_that("both ariv values error when a sparse level interacts with the nulled path", {
  # F interacts with X in the mediator model and with M in the outcome model,
  # so whichever branch the stacked fit selects, imputation 2 loses one
  # parameter of the constraint (k = 2 there, 3 stacked).
  il <- sparse_level_implist()
  args <- list(il, Y ~ X + M * F + C, M ~ X * F + C, treatment = "X",
    mediator = "M")
  expect_error(do.call(mbco_d4, c(args, ariv = "fixed")),
    "imputation 2 but 3 in the stacked data")
  expect_error(do.call(mbco_d4, c(args, ariv = "fixed")), "removes 2 parameters")
  # "own" now takes k from design ranks too, so it sees the mismatch instead of
  # referring imputation 2 to the column count.
  expect_error(do.call(mbco_d4, c(args, ariv = "own")), "\\(2 vs 3\\)")
})

test_that("adding a constant to the mediator or a covariate does not change k or p", {
  set.seed(1)
  X <- rep(0:1, each = 50)
  M <- X + rnorm(100)
  d <- data.frame(X, M, C = rnorm(100), Y = 0.25 * M + rnorm(100))
  for (v in c("equal", "by_treatment")) {
    test <- function(d) {
      mbco_d4(list(d, d), Y ~ X * M + C, M ~ X * C, treatment = "X", mediator = "M", variance = v)
    }
    want <- test(d)
    expect_identical(want@k, 2)
    for (shift in c(1e3, 7e6, 1e7, 1e9)) {
      for (moved in list(transform(d, M = M + shift), transform(d, C = C + shift))) {
        got <- test(moved)
        expect_identical(got@k, want@k)
        expect_equal(got[["p"]], want[["p"]], tolerance = 1e-4)
      }
    }
  }
  # Powers of an uncentered variable, here a calendar year.
  d$year <- 2026 + 5 * d$C
  expect_equal(mbco_k(Y ~ X + year + I(year^2) + I(year^3), "year", d), 3)
  # An exact multiple of M still does not count.
  d$K <- 2 * d$M
  expect_equal(mbco_k(Y ~ X + K + M, "M", d), 0)
})

test_that("uncentered powers give the same k and p as centered ones", {
  # glm() itself drops an uncentered cubic from one of the two fits here.
  p_b <- function(f, d, family) {
    l <- missingmed:::.mm_glm_provider(f, M ~ X, family, gaussian(), "X", "M")(d)
    c(l[["k_b"]], pchisq(2 * (l[["full"]] - l[["b"]]), l[["k_b"]], lower.tail = FALSE))
  }
  for (case in list(list(88, 0.35, 1), list(2, 0.34, 1), list(88, 0.35, 2))) {
    set.seed(case[[1]])
    X <- rep(0:1, each = 200)
    u <- rnorm(400)
    M <- 3 * X + rnorm(400, 0, 0.3)
    Y <- rbinom(400, 1, plogis(-1.5 + 0.2 * X + M + 0.1 * u))
    d <- data.frame(X, M, C = 2026 + case[[2]] * u, Y)
    f <- if (case[[3]] == 1) Y ~ X + M + C + I(C^2) + I(C^3) else Y ~ X * M + C + I(C^2) + I(C^3)
    raw <- p_b(f, d, binomial())
    expect_equal(raw[1], case[[3]])
    expect_equal(raw, p_b(f, transform(d, C = C - 2026), binomial()), tolerance = 1e-3)
  }
  X <- rep(0:1, 200)
  u <- rep(c(-2, 0, 2, 0), each = 100)
  o <- -3 * (u != 0)
  set.seed(52)
  d <- data.frame(X, M = 2026 + 0.4 * (X + u), o, Y = rpois(400, exp(o)))
  f <- Y ~ X + M + I(M^2) + I(M^3) + offset(o)
  raw <- p_b(f, d, poisson())
  expect_equal(raw[1], 3)
  expect_equal(raw, p_b(f, transform(d, M = M - 2026), poisson()), tolerance = 1e-3)
})

test_that("a covariate term dropped by glm() from the full model only does not change the test", {
  # glm() drops I(C^3) from the full model and keeps it in the null: k was 1 and p .033.
  set.seed(20)
  X <- rep(0:1, each = 100)
  u <- rnorm(200)
  M <- 2 * X + u + rnorm(200)
  e <- rnorm(200)
  d <- data.frame(X, M, Y = 0.14 * M + resid(lm(e ~ poly(u, 3))), C = 2026 + 0.37 * u)
  f <- Y ~ X * M + C + I(C^2) + I(C^3)
  expect_true(is.na(coef(glm(f, data = d))[["I(C^3)"]]))
  expect_false(anyNA(coef(glm(Y ~ X + C + I(C^2) + I(C^3), data = d))))
  lr <- 200 * log(deviance(lm(Y ~ X + poly(u, 3), d)) / deviance(lm(Y ~ X * M + poly(u, 3), d)))
  for (v in c("equal", "by_treatment")) {
    test <- function(d) mbco_d4(list(d, d), f, M ~ X, treatment = "X", mediator = "M", variance = v)
    raw <- test(d)
    centered <- test(transform(d, C = C - 2026))
    expect_identical(raw@k, 2)
    expect_equal(raw[["p"]], centered[["p"]], tolerance = 1e-4)
    if (v == "equal") expect_equal(raw[["p"]], pchisq(lr, 2, lower.tail = FALSE), tolerance = 1e-4)
  }
})

test_that("a response with a very large mean gives the same test as a centered one", {
  set.seed(1)
  X <- rep(0:1, each = 100)
  M <- X + rnorm(200)
  C <- rnorm(200)
  # In steps of 2^-22, so that adding 2^30 is exact.
  Y <- round(2^22 * 1e-5 * (0.2 * M + rnorm(200))) / 2^22
  d <- data.frame(X, M, C, Y, o = 2^30)
  for (v in c("equal", "by_treatment")) {
    test <- function(d, f = Y ~ X + M) {
      mbco_d4(list(d, d), f, M ~ X, treatment = "X", mediator = "M", variance = v)[["p"]]
    }
    expect_equal(test(transform(d, Y = Y + 2^30)), test(d), tolerance = 1e-6)
    expect_equal(test(transform(d, Y = Y + 2^30), Y ~ X + M + offset(o)), test(d), tolerance = 1e-6)
    expect_equal(test(transform(d, Y = Y + 2 * C, o = 2 * C), Y ~ X + M + offset(o)), test(d), tolerance = 1e-6)
  }
})

test_that("a term that is mostly rounding error stops the test, and one left out warns", {
  set.seed(4)
  X <- rep(0:1, 60)
  m <- 2 * X + rnorm(120)
  d <- data.frame(X, m, M = 1e6 + m, Y = 5 * poly(m, 3)[, 3] + rnorm(120))
  test <- function(d, f, ...) mbco_d4(list(d, d), f, M ~ X, treatment = "X", mediator = "M", ...)
  for (v in c("equal", "by_treatment")) {
    expect_error(test(d, Y ~ X + M + I(M^2) + I(M^3), variance = v), "'I\\(M\\^3\\)' is mostly rounding error")
  }
  # The square still has its digits.
  square <- test(d, Y ~ X + M + I(M^2))
  expect_equal(square[["p"]], test(transform(d, M = m), Y ~ X + M + I(M^2))[["p"]], tolerance = 1e-3)
  # A fourth power is dropped from both models before it is all rounding error.
  d$year <- 2026 + 0.4 * rnorm(120)
  expect_warning(test(d, Y ~ X + M + year + I(year^2) + I(year^3) + I(year^4)), "leaves out 'I\\(year\\^4\\)'")
  # Exact copies are left out silently, as glm() does.
  d$C <- rnorm(120)
  d$K <- 3 * d$C
  expect_silent(test(d, Y ~ X + M + C + K))
})

test_that("an interaction lost to a very large mean stops the test", {
  set.seed(7)
  d <- data.frame(X = rep(0:1, 60), M = rep(0:1, 60) + rnorm(120), Z = rnorm(120))
  d$Y <- 1.5 * (d$X - 0.5) * d$M + d$Z
  far <- transform(d, M = M + 1e12)
  for (v in c("equal", "by_treatment")) {
    expect_error(mbco_d4(list(far, far), Y ~ X * M, M ~ X, treatment = "X", mediator = "M", variance = v),
      "'X:M' is too close to a combination of the other terms")
  }
})

test_that("a constant that varies by rounding only is not a predictor", {
  set.seed(27)
  X <- rep(0:1, each = 30)
  w <- matrix(runif(180, 0.1, 1), 60)
  one <- rowSums(w / rowSums(w))
  one[1:2] <- 1 + c(-1, 1) * 2^-52
  M <- 1.5 * X + rnorm(60)
  d <- data.frame(X, M, one, Y = 0.25 * M + rnorm(60))
  for (v in c("equal", "by_treatment")) {
    test <- function(f) mbco_d4(list(d, d), f, M ~ X, treatment = "X", mediator = "M", variance = v)[["p"]]
    expect_silent(p <- test(Y ~ X + M + one))
    expect_equal(p, test(Y ~ X + M))
  }
})

test_that("an interaction of covariates written in reverse order is not a tested term", {
  d <- data.frame(X = rep(0:1, 20), M = sin(1:40), A = cos(1:40), B = sin(3 * (1:40)), Y = cos(5 * (1:40)))
  design <- missingmed:::.mm_design(Y ~ M + B:A + A + B, d, "M")
  expect_identical(colnames(design$x)[design$tested], "M")
  expect_identical(ncol(design$x), 5L)
})

test_that("a list that is not a family is refused", {
  d <- data.frame(X = rep(0:1, 20), M = sin(1:40), Y = cos(5 * (1:40)))
  expect_error(mbco_d4(list(d, d), Y ~ X + M, M ~ X, list(), treatment = "X", mediator = "M"), "'family' not recognized")
})

test_that("a lag inside a formula is refused, and one computed before is not", {
  set.seed(14)
  lag1 <- function(x) c(NA, x[-length(x)])
  d <- data.frame(X = rep(0:1, 100), E = runif(200, 1, 8))
  d$M <- 0.8 * d$X + rnorm(200)
  d$Y <- rpois(200, 4 * exp(0.06 * d$M))
  d$L <- lag1(d$E)
  test <- function(fy, fm = M ~ X) mbco_d4(list(d, d), fy, fm, poisson(), treatment = "X", mediator = "M")
  expect_error(test(Y ~ X + M + offset(log(lag1(E)))), "depends on other rows, such as a lag")
  expect_error(test(Y ~ X + M, M ~ X + lag1(E)), "depends on other rows, such as a lag")
  d <- d[-1, ]
  expect_no_error(test(Y ~ X + M + offset(log(L)), M ~ X + L))
})

test_that("a factor without an intercept absorbs a shift of the offset", {
  set.seed(1)
  d <- data.frame(X = rep(0:1, 60), S = factor(rep(1:3, 40)), E = runif(120, 1, 8), M = rnorm(120))
  d$Y <- rpois(120, d$E * exp(0.2 * d$M))
  p <- function(f) mbco_d4(list(d, d), f, M ~ X, poisson(), treatment = "X", mediator = "M")[["p"]]
  expect_equal(p(Y ~ 0 + S + X + M + offset(log(E / sum(E)))), p(Y ~ 0 + S + X + M + offset(log(E))))
})

test_that("infer() and sensitivity_mnar() accept offsets", {
  skip_if_not_installed("mice")
  set.seed(1)
  d <- data.frame(X = rep(0:1, 60), E = runif(120, 1, 5))
  d$M <- 0.6 * d$X + rnorm(120)
  d$Y <- rpois(120, d$E * exp(0.3 * d$M))
  d$M[seq(1, 120, 10)] <- NA
  imp <- mice::mice(d, m = 3, maxit = 1, method = "norm", printFlag = FALSE, seed = 1)
  md <- set_md_mediation(imp, Y ~ X + M + offset(log(E)), M ~ X, family_y = poisson(), treatment = "X",
    mediator = "M")
  direct <- mbco_d4(mice::complete(imp, "all"), Y ~ X + M + offset(log(E)), M ~ X, poisson(),
    treatment = "X", mediator = "M")
  expect_equal(infer(run(md), type = "mbco")[["p"]], direct[["p"]])
  expect_no_error(sensitivity_mnar(md, delta = c(0, 0.5), type = "mbco"))
})

test_that("a column with a large mean that is left out gives a warning", {
  set.seed(1)
  d <- data.frame(X = rep(0:1, 100), year = 2020 + 5 * rnorm(200), born = 1990 + 5 * rnorm(200))
  d$age <- d$year - d$born
  d$M <- 0.8 * d$X + rnorm(200)
  d$Y <- 0.3 * d$M + rnorm(200)
  test <- function(f) mbco_d4(list(d, d), f, M ~ X, treatment = "X", mediator = "M")[["p"]]
  expect_warning(p <- test(Y ~ X + M + age + year + born), "'born'.*harmless if it is an exact combination")
  expect_equal(p, test(Y ~ X + M + age + year))
  # A power that was computed as a column has lost its digits just the same.
  d$year <- 2026 + 0.4 * rnorm(200)
  for (k in 2:4) d[[paste0("year", k)]] <- d$year^k
  expect_warning(test(Y ~ X + M + year + year2 + year3 + year4), "'year4'")
})

test_that("array responses and offsets work as in glm()", {
  set.seed(7)
  d <- data.frame(X = rep(0:1, 60), M = rep(0:1, 60) + rnorm(120), Z = rnorm(120))
  d$Y <- rpois(120, exp(0.2 * d$M))
  p <- function(f) mbco_d4(list(d, d), f, M ~ X, poisson(), treatment = "X", mediator = "M")[["p"]]
  expect_equal(p(array(Y) ~ X + M), p(Y ~ X + M))
  expect_equal(p(Y ~ X + M + offset(array(Z))), p(Y ~ X + M + offset(Z)))
  expect_equal(p(Y ~ 0 + M + offset(array(Z))), p(Y ~ 0 + M + offset(Z)))
})

test_that("an offset that changes in the stacked data is refused", {
  set.seed(7)
  d <- data.frame(X = rep(0:1, 60), M = rep(0:1, 60) + rnorm(120), Z = rnorm(120))
  d$Y <- d$Z + 0.25 * d$M + rnorm(120)
  d$S <- as.numeric(scale(d$Z))
  test <- function(f, K) mbco_d4(rep(list(d), K), f, M ~ X, treatment = "X", mediator = "M")[["d_S"]]
  expect_error(test(Y ~ X + M + offset(scale(Z)), 2), "changes when the imputations are stacked")
  expect_error(test(Y ~ X + M + offset(I(1e9 + scale(Z))), 2), "changes when the imputations are stacked")
  # A running total goes on into the next imputation.
  expect_error(test(Y ~ X + M + offset(cumsum(abs(Z))), 2), "changes when the imputations are stacked")
  # Centering within an imputation only moves the intercept.
  moved <- list(d, transform(d, Z = Z + 0.3 * (seq_len(120) <= 10)))
  p <- function(f) mbco_d4(moved, f, M ~ X, treatment = "X", mediator = "M")[["p"]]
  expect_equal(p(Y ~ X + M + offset(I(Z - mean(Z)))), p(Y ~ X + M + offset(Z)))
  expect_error(p(Y ~ 0 + X + M + offset(I(Z - mean(Z)))), "changes when the imputations are stacked")
  expect_equal(test(Y ~ X + M + offset(S), 2), test(Y ~ X + M + offset(S), 10), tolerance = 1e-8)
})

test_that("models that are not nested are refused", {
  # Without an intercept, dropping X changes the coding of A:B.
  set.seed(1)
  d <- data.frame(X = factor(rep(0:1, 60)), A = factor(sample(3, 120, TRUE)), B = factor(sample(2, 120, TRUE)),
    C = rnorm(120), M = 1 + rnorm(120))
  d$Y <- d$M + rnorm(120)
  test <- function(f) mbco_d4(list(d, d), Y ~ X + M, f, treatment = "X", mediator = "M")
  expect_error(test(M ~ 0 + X:C + X:A + A:B), "not a special case of the full model")
  expect_no_error(test(M ~ 0 + X + A + A:B))
  expect_no_error(test(M ~ X:C + X:A + A * B))
})

test_that("the user's na.action is respected, as by glm()", {
  set.seed(1)
  d <- data.frame(X = rep(0:1, 60), C = rnorm(120))
  d$M <- d$X + rnorm(120)
  d$Y <- d$M + rnorm(120)
  test <- function() {
    mbco_d4(list(d, d), Y ~ X + M + I(ifelse(C > 0, C, NA)), M ~ X, treatment = "X", mediator = "M")
  }
  expect_no_error(test())
  withr::with_options(list(na.action = "na.fail"), expect_error(test(), "missing values in object"))
})

test_that("fits that do not use the same terms of the smaller model are refused", {
  ll <- function(kept) structure(0, kept = list(mediator = 1:2, outcome = kept))
  check <- missingmed:::.mm_check_same_terms
  expect_error(check(ll(1:3), ll(1:4), "b = 0", "outcome"), "Center or rescale the variables")
  expect_silent(check(ll(1:4), ll(1:4), "b = 0", "outcome"))
  # The columns that a fit keeps reach the check, without the tested ones.
  d <- data.frame(X = rep(0:1, 20), C = 1:40)
  d$K <- 2 * d$C
  d$M <- d$X + sin(1:40)
  fit <- function(drop) {
    design <- missingmed:::.mm_design(M ~ X + C + K, d, "X", drop)
    missingmed:::.mm_glm_ll(design, d, gaussian(), "full", "mediator")
  }
  expect_identical(attr(fit(FALSE), "kept"), 1:2)
  expect_identical(attr(fit(TRUE), "kept"), 1:2)
  expect_identical(attr(fit(FALSE), "rank"), 3L)
})

test_that("an uncentered covariate that glm() can handle is not refused", {
  set.seed(1)
  d <- data.frame(X = rep(0:1, 150), C = rnorm(300))
  d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(300)
  d$Y <- 0.3 * d$M + rnorm(300)
  for (spread in c(3, 5, 10, 20)) {
    d$year <- 2026 + spread * d$C
    expect_equal(mbco_k(Y ~ X * M + year + I(year^2), "M", d), 2)
    expect_equal(mbco_k(Y ~ X * M + year + I(year^2) + I(year^3), "M", d), 2)
  }
})

test_that("a mediator that is a time stamp after a covariate time is not refused", {
  set.seed(1)
  X <- rep(0:1, 100)
  C <- runif(200, 0, 3600)
  M <- 1.7e9 + C + 0.003 * X + rnorm(200, 0, 0.005)
  d <- data.frame(X, C, M, Y = 20 * (M - 1.7e9 - C) + rnorm(200))
  expect_equal(mbco_k(Y ~ X + M + C, "M", d), 1)
})

test_that("k is right when a factor and a covariate give columns of the same name", {
  set.seed(42)
  d <- data.frame(X = factor(rep(0:1, 100)), X1 = rnorm(200))
  d$M <- 0.2 * (d$X == "1") + 0.4 * d$X1 + rnorm(200)
  d$Y <- d$M + rnorm(200)
  expect_equal(mbco_k(M ~ X + X1, "X", d), 1)
  expect_equal(mbco_k(M ~ X * X1, "X", d), 2)
  # Without an intercept, dropping one factor changes the coding of the other.
  d$F <- factor(rep(c("a", "b", "c", "d"), 50))
  d$X <- factor(sample(rep(0:1, 100)))
  expect_equal(mbco_k(M ~ 0 + X + F, "X", d), 1)
  expect_equal(mbco_k(M ~ 0 + F + X:F, "X", d), 4)
  # Nothing is left without the tested path.
  expect_equal(mbco_k(Y ~ 0 + M, "M", d), 1)
  expect_equal(mbco_k(M ~ 0 + X, "X", d), 2)
})

test_that("k uses the rows and factor levels that glm() uses", {
  set.seed(1)
  d <- data.frame(X = rep(0:1, 100), C = rnorm(200), F = factor(sample(c("a", "b", "c"), 200, TRUE)))
  d$M <- 0.5 * d$X + rnorm(200)
  d$s <- rbinom(200, 5, plogis(0.3 * d$M))
  d$f <- 5 - d$s
  # No trials for the controls, so X:M cannot be told from M.
  none <- transform(d, s = ifelse(X == 0, 0, s), f = ifelse(X == 0, 0, f))
  expect_equal(mbco_k(cbind(s, f) ~ X * M + C, "M", none, binomial()), 1)
  none <- transform(d, s = ifelse(F == "c", 0, s), f = ifelse(F == "c", 0, f))
  expect_equal(mbco_k(cbind(s, f) ~ X + M * F, "M", none, binomial()), 2)
  # An unused level makes glm() drop a contrast with fewer columns.
  d$F <- factor(d$F, levels = c("a", "b", "c", "d"))
  d$Y <- d$M + rnorm(200)
  suppressWarnings(for (v in c("equal", "by_treatment")) {
    p <- missingmed:::.mm_glm_provider(Y ~ X + M * C(F, contr.treatment, 1), M ~ X, gaussian(),
      gaussian(), "X", "M", if (v == "by_treatment") "X")(d)
    expect_equal(p[["k_b"]], 3)
  })
})

test_that("k counts estimable parameters, not columns", {
  il <- sparse_level_implist()
  expect_equal(mbco_k(Y ~ X + M * F, "M", il[[1]]), 3)
  expect_equal(mbco_k(Y ~ X + M * F, "M", il[[2]]), 2)
  expect_equal(mbco_k(Y ~ X + M + F, "M", il[[2]]), 1)
})

# ── K = 1 ───────────────────────────────────────────────────────────────────

test_that("K = 1 errors and points to complete-data MBCO", {
  d <- gen_d(300, a = 0.4, b = 0.3, seed = 1)
  for (ariv in c("fixed", "own")) {
    expect_error(
      mbco_d4(list(d), Y ~ X + M + C, M ~ X + C, treatment = "X",
        mediator = "M", ariv = ariv),
      "at least 2 imputations"
    )
    expect_error(
      mbco_d4(list(d), Y ~ X + M + C, M ~ X + C, treatment = "X",
        mediator = "M", ariv = ariv),
      "complete-data MBCO"
    )
  }
})

# ── mbco_d4() input checks ──────────────────────────────────────────────────

test_that("mbco_d4() validates its inputs", {
  il <- lapply(1:2, function(s) gen_d(100, a = 0.4, b = 0.3, seed = s))
  f_y <- Y ~ X + M + C
  f_m <- M ~ X + C
  expect_error(mbco_d4(il[[1]], f_y, f_m, treatment = "X", mediator = "M"),
    "list of data frames")
  expect_error(mbco_d4(list(il[[1]], 1), f_y, f_m, treatment = "X", mediator = "M"),
    "list of data frames")
  expect_error(mbco_d4(il, "Y ~ X", f_m, treatment = "X", mediator = "M"),
    "formula_y")
  expect_error(mbco_d4(il, f_y, f_m, treatment = c("X", "C"), mediator = "M"),
    "treatment")
  expect_error(mbco_d4(il, f_y, f_m, treatment = "X", mediator = "Z"),
    "mediator")
})
