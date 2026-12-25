# The full and constrained glm refits must use the same rows (#142).
#
# log(M) is NaN for a negative imputed M, so glm() drops that row from the full
# model; the constrained model has no log(M) term and keeps it. The likelihood
# ratio then compares two samples. No raw column is NA, so the check has to look
# at the evaluated model frames.

pos_imps <- function(K = 3, n = 80) {
  lapply(seq_len(K), function(k) {
    set.seed(140 + k)
    X <- exp(rnorm(n, 0, 0.4))
    C <- exp(rnorm(n, 0, 0.4))
    M <- exp(0.3 * X + rnorm(n, 0, 0.4))
    data.frame(X = X, M = M, C = C, Y = 0.3 * X + 0.2 * M + rnorm(n))
  })
}
d4 <- function(imps, fy, fm, ...) {
  mbco_d4(imps, fy, fm, treatment = "X", mediator = "M", ...)
}
plant <- function(imps, i, var, rows = 1L) {
  imps[[i]][rows, var] <- -0.5
  imps
}

test_that("log(M) with a negative imputed value stops, naming where", {
  imps <- plant(pos_imps(), 2, "M", c(4L, 9L))
  for (ariv in c("fixed", "own")) {
    expect_error(
      d4(imps, Y ~ X + log(M), M ~ X, ariv = ariv),
      "imputation 2: the b = 0 constraint .*'log\\(M\\)'.* outcome model.* 2 rows"
    )
  }
  # The response transform of formula_m drops the same rows from both mediator
  # fits, but the outcome fits still differ.
  expect_error(d4(imps, Y ~ X + log(M), log(M) ~ X), "imputation 2: the b = 0")
})

test_that("a treatment term that is undefined in some rows stops", {
  imps <- plant(pos_imps(), 1, "X")
  expect_error(
    d4(imps, Y ~ X + M, M ~ log(X)),
    "imputation 1: the a = 0 constraint .*'log\\(X\\)'.* mediator model.* 1 row "
  )
})

test_that("an undefined covariate inside a dropped interaction stops", {
  imps <- plant(pos_imps(), 3, "C")
  expect_error(
    d4(imps, Y ~ X + M + M:log(C), M ~ X),
    "imputation 3: the b = 0 constraint .*M:log\\(C\\)"
  )
})

test_that("specifications whose fits share their rows are unchanged", {
  # Reference: the same model with the transform precomputed as a column, or the
  # undefined rows removed by hand.
  imps <- pos_imps()
  pre <- lapply(imps, function(d) transform(d, lM = log(M)))
  expect_equal(
    as.vector(d4(imps, Y ~ X + log(M), log(M) ~ X)),
    as.vector(mbco_d4(pre, Y ~ X + lM, lM ~ X, treatment = "X", mediator = "lM"))
  )
  expect_no_error(d4(imps, Y ~ X + M * C, M ~ X))

  # A kept covariate term drops the same rows from both fits: allowed.
  neg <- lapply(imps, function(d) {
    d$C[1:3] <- -1
    d
  })
  expect_equal(
    as.vector(suppressWarnings(d4(neg, Y ~ X + M + log(C), M ~ X + log(C)))),
    as.vector(d4(
      lapply(neg, function(d) d[-(1:3), ]), Y ~ X + M + log(C), M ~ X + log(C)
    ))
  )
})
