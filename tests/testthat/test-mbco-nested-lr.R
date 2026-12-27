# A null model is nested in the full one, so it cannot have the higher
# likelihood. The shared D4 pooling refuses it for every provider (#101).

nlr_pool <- function(lls, ariv = "fixed") {
  i <- 0L
  missingmed:::.mm_d4_pool(list(data.frame(x = 1), data.frame(x = 2)), function(d) {
    i <<- i + 1L
    lls[[i]]
  }, ariv)
}
nlr_ok <- c(full = -100, a = -103, b = -105, k_a = 1, k_b = 1)

test_that("a null with a higher likelihood stops, naming the dataset and the null", {
  where <- c("imputation 1", "imputation 2", "the stacked data")
  for (ariv in c("fixed", "own")) {
    expect_true(is.finite(nlr_pool(list(nlr_ok, nlr_ok, nlr_ok * c(2, 2, 2, 1, 1)), ariv)[["p"]]))
    for (i in 1:3) for (side in c("a", "b")) {
      lls <- list(nlr_ok, nlr_ok, nlr_ok * c(2, 2, 2, 1, 1))
      lls[[i]][[side]] <- lls[[i]][["full"]] + .5
      expect_error(nlr_pool(lls, ariv),
        paste0("The ", side, " = 0 model has a higher likelihood than the full model in ", where[i]))
    }
  }
})

test_that("a non-finite likelihood stops", {
  for (side in c("full", "a", "b")) {
    bad <- nlr_ok
    bad[[side]] <- NaN
    expect_error(nlr_pool(list(nlr_ok, bad, nlr_ok)), "non-finite.*imputation 2")
  }
})

test_that("rounding does not stop a null that fits as well as the full model", {
  # The likelihood of a large dataset is long, and glm() stops iterating at a
  # relative change in deviance of 1e-8.
  big <- c(full = -1e6, a = -1e6 + .01, b = -1e6 - 50, k_a = 1, k_b = 1)
  expect_true(is.finite(nlr_pool(list(big, big, big * c(2, 2, 2, 1, 1)))[["p"]]))
  big[["a"]] <- -1e6 + 1
  expect_error(nlr_pool(list(big, big, big)), "higher likelihood")
})

test_that("a true null with a tiny b still pools for glm fits", {
  set.seed(4)
  imps <- lapply(1:3, function(i) {
    d <- data.frame(X = rbinom(4000, 1, .5))
    d$M <- d$X + rnorm(4000)
    d$Y <- rbinom(4000, 1, .4)
    d
  })
  r <- mbco_d4(imps, Y ~ X + M, M ~ X, family_y = binomial(), treatment = "X", mediator = "M")
  expect_true(is.finite(r[["p"]]))
})

test_that("the dimension check refuses a nonlinear constraint by itself", {
  model <- "M ~ a*X + C\nY ~ b*M + X + C"
  for (k in c("a == exp(b)", "a*b == 0", "a == b^2", "a == b/2")) {
    expect_error(missingmed:::.mm_sem_dimensions(paste(model, k, sep = "\n"), "a", "b"),
      "linear", label = k)
  }
  # Refused before anything is evaluated.
  assign("nlr_flag", FALSE, envir = globalenv())
  withr::defer(rm("nlr_flag", envir = globalenv()))
  try(missingmed:::.mm_sem_dimensions(
    paste(model, "a == assign('nlr_flag', TRUE, envir = globalenv())", sep = "\n"), "a", "b"
  ), silent = TRUE)
  expect_false(get("nlr_flag", envir = globalenv()))
  expect_no_error(missingmed:::.mm_sem_dimensions("M ~ a*X + c1*C\nY ~ b*M + X + c2*C\nc1 == 2*c2", "a", "b"))
})
