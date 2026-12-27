# sensitivity_mnar() imputes again from the settings stored in the `mids`. A `mids`
# joined with mice::rbind() stores only the settings of its first part, so the new
# imputation cannot repeat the separate ones.
# See docs/specs/SPEC-sensitivity-joined-imputations-2026-12-27.md.

skip_if_not_installed("medfit")
skip_if_not_installed("RMediation")
skip_if_not_installed("mice")

joined_msg <- "was joined with mice::rbind\\(\\)"

joined_data <- function(n = 200) {
  withr::with_seed(11, {
    X <- rep(0:1, n / 2)
    C <- rnorm(n)
    M <- 0.8 * X + 0.5 * C + rnorm(n)
    Y <- 0.3 * M + 0.2 * X + 0.6 * X * M + 0.3 * C + rnorm(n)
    d <- data.frame(X = X, M = M, Y = Y, C = C)
    d$M[runif(n) < plogis(-0.8 + C)] <- NA
    d
  })
}
quiet_mice <- function(d, ..., m = 5) {
  suppressWarnings(mice::mice(d, m = m, maxit = 2, method = "norm", printFlag = FALSE, ...))
}
# One imputation per level of `by`, joined in one object.
join_by <- function(d, by, impute = quiet_mice) {
  withr::with_seed(12, {
    parts <- lapply(split(d, by), impute)
    suppressWarnings(mice::rbind(parts[[1]], parts[[2]]))
  })
}
md_xm <- function(imp) {
  set_md_mediation(imp, Y ~ X * M + C, M ~ X + C, treatment = "X", mediator = "M")
}
md_main <- function(imp) {
  set_md_mediation(imp, Y ~ X + M + C, M ~ X + C, treatment = "X", mediator = "M")
}

test_that("imputations joined by treatment are refused, for every type, shift and engine", {
  d <- joined_data()
  imp <- join_by(d, d$X)
  expect_error(
    sensitivity_mnar(md_xm(imp), delta = 0, treatment_level = 1, n.mc = 1e3), joined_msg
  )
  expect_error(sensitivity_mnar(md_xm(imp), delta = 0, type = "mbco"), joined_msg)
  expect_error(sensitivity_mnar(md_main(imp), ums = "0.5", n.mc = 1e3), joined_msg)
  skip_if_not_installed("lavaan")
  md_lav <- set_md_mediation(imp,
    model = "M ~ X + C\nY ~ M + X + C", outcome = "Y", treatment = "X", mediator = "M",
    engine = "lavaan"
  )
  expect_error(sensitivity_mnar(md_lav, delta = 0, n.mc = 1e3), joined_msg)
  expect_error(sensitivity_mnar(md_lav, delta = 0, type = "mbco"), joined_msg)
})

test_that("other joins are refused too", {
  d <- joined_data()
  sens <- function(imp) sensitivity_mnar(md_main(imp), delta = 0, n.mc = 1e3)

  expect_error(sens(join_by(d, d$C > 0)), joined_msg)

  # Nested, because mice::rbind(a, b, c) drops `c` without a message.
  third <- cut(d$C, c(-Inf, -0.4, 0.4, Inf))
  parts <- withr::with_seed(13, lapply(split(d, third), quiet_mice))
  twice <- suppressWarnings(mice::rbind(mice::rbind(parts[[1]], parts[[2]]), parts[[3]]))
  expect_error(sens(twice), joined_msg)

  filtered <- mice::filter(join_by(d, d$X), C > -1)
  expect_error(sens(filtered), joined_msg)

  # cbind() adds a step after the join, so the join is not the last step.
  widened <- suppressWarnings(mice::cbind(join_by(d, d$X), V = rnorm(nrow(d))))
  expect_error(sens(widened), joined_msg)

  # The treated arm is imputed; the control arm is complete and joined as a data frame.
  complete_m <- d
  complete_m$M[is.na(d$M) & d$X == 0] <- 0
  treated <- withr::with_seed(14, quiet_mice(complete_m[d$X == 1, ]))
  with_df <- suppressWarnings(mice::rbind(treated, complete_m[d$X == 0, ]))
  expect_error(sens(with_df), joined_msg)

  # do.call() puts the function itself, not its name, in the stored call.
  by_docall <- join_by(d, d$X, function(z) {
    suppressWarnings(do.call(mice::mice,
      list(z, m = 5, maxit = 2, method = "norm", printFlag = FALSE)))
  })
  expect_error(sens(by_docall), joined_msg)
})

test_that("a joined object is refused before anything is imputed", {
  d <- joined_data()
  md <- md_main(join_by(d, d$X))
  imputed <- 0L
  local_mocked_bindings(.mnar_reimpute = function(...) {
    imputed <<- imputed + 1L
    stop("imputed again")
  })
  expect_error(sensitivity_mnar(md, delta = 0), joined_msg)
  expect_error(sensitivity_mnar(md, ums = "0.5"), joined_msg)
  expect_identical(imputed, 0L)
})

test_that("objects that were not joined are not refused", {
  d <- joined_data()
  ordinary <- quiet_mice(d, seed = 15)
  sens <- function(imp) sensitivity_mnar(md_main(imp), delta = 0, n.mc = 1e3)
  expect_no_error(sens(ordinary))
  expect_no_error(sens(mice::ibind(ordinary, quiet_mice(d, seed = 16))))
  expect_no_error(sens(suppressWarnings(do.call(mice::mice,
    list(d, m = 5, maxit = 2, method = "norm", printFlag = FALSE, seed = 15)))))
})

test_that("futuremice() imputations are not refused", {
  skip_on_cran()
  skip_if_not_installed("furrr")
  skip_if_not_installed("future")
  d <- joined_data()
  imp <- suppressWarnings(mice::futuremice(d,
    m = 4, n.core = 2, maxit = 2, method = "norm", parallelseed = 1
  ))
  expect_false(missingmed:::.mnar_is_joined(imp))
})

test_that(".mnar_is_joined() reads any stored call without an error", {
  not_joined <- list(
    NULL, quote(x), mean, quote(mice(d)), list(), list(mean, quote(x), list(1)),
    as.call(list(mean, 1)), list(as.call(list(mean, 1)), quote(ibind(a, b))),
    list(quote(mice::mice(d)), NULL)
  )
  for (call in not_joined) {
    expect_false(missingmed:::.mnar_is_joined(list(call = call)))
  }
  for (step in list(quote(rbind.mids.mids(x, y)), quote(rbind.mids(x, y)))) {
    expect_true(missingmed:::.mnar_is_joined(list(call = list(quote(mice(d)), step))))
  }
})

test_that("a joined object still works in run(), pool() and infer()", {
  d <- joined_data()
  fit <- run(md_xm(join_by(d, d$X)))
  res <- pool(fit)
  expect_true(all(is.finite(res@tidy_table$std_error)))
  ci <- withr::with_seed(1, infer(res, type = "mc", treatment_level = 1, n.mc = 1e3)$CI)
  expect_true(all(is.finite(ci)))
  expect_true(is.finite(infer(fit, type = "mbco")[["p"]]))
})

test_that("with a complete mediator, a product column keeps the interaction in the replay", {
  # The route that vignette("imputation") recommends for a missing outcome.
  d <- joined_data()
  d$M[is.na(d$M)] <- 0
  d$Y[seq_len(nrow(d)) %% 4 < 2] <- NA # half of each arm
  theta3 <- function(d) pool(run(md_xm(quiet_mice(d, m = 20, seed = 17))))@pooled@estimates[["theta3"]]
  with_xm <- transform(d, XM = X * M)
  expect_gt(theta3(with_xm), theta3(d) + 0.1)

  md <- md_xm(quiet_mice(with_xm, seed = 17))
  sens <- sensitivity_mnar(md, delta = 0, target = "Y", type = "mbco")
  expect_equal(unname(sens@rungs[[1]][["D4"]]), unname(infer(run(md), type = "mbco")[["D4"]]))
})
