# T5: stored observations and injected summaries only; no data generators.
t5_data <- setNames(iris[1:4], c("X", "M", "Y", "C"))
t5_model <- "M ~ X + C; Y ~ M + X + C"
t5_direct <- function(imps = list(t5_data, t5_data), model = t5_model, ...) {
  mbco_d4(imps, model = model, treatment = "X", mediator = "M", outcome = "Y", ...)
}
t5_fit <- function() {
  long <- do.call(rbind, lapply(0:2, function(i) {
    data.frame(.imp = i, .id = seq_len(nrow(t5_data)), t5_data)
  }))
  imp <- withr::with_seed(1, mice::as.mids(long))
  run(set_md_mediation(imp, model = t5_model, treatment = "X", mediator = "M",
    outcome = "Y", engine = "lavaan"))
}

test_that("independent K=20 answers distinguish Chan-Meng from historical Li df", {
  # Exact rational inputs give gap=19/21, r4=1, D4=1 and Chan-Meng nu=76.
  # Expected values never call the helper under test. Li gives 20884/361.
  got <- missingmed:::.mm_d4_from_stats(rep(61 / 21, 20), 2, k = 1)
  expected <- c(D4 = 1, p = stats::pf(1, 1, 76, lower.tail = FALSE),
    r4 = 1, nu = 76, d_S = 2)
  for (nm in names(expected)) expect_equal(got[[nm]], expected[[nm]], tolerance = 1e-12)
  li <- 20884 / 361
  expect_gt(abs(got[["nu"]] - li), 18)
  expect_gt(abs(got[["p"]] - stats::pf(1, 1, li, lower.tail = FALSE)), 0.0009)
  # Existing evidence: NOTE-d4-denominator-vs-mitml-2026-10-09.md, K20/r4=1
  # row. Derive Li's exact value from its equation rather than copying a row;
  # docs/ is excluded from built packages, so there is no runtime docs read.
  expect_equal(li, 4 + (19 - 4) * (1 + (1 - 2 / 19))^2)
  expect_equal(expected[["nu"]], (20 - 1) * (1 + 1 / expected[["r4"]])^2)
})

test_that("zero ARIV and both sides of the rounding-gap threshold are pinned", {
  for (gap in c(-1, 0, 0.5e-10)) {
    got <- missingmed:::.mm_d4_from_stats(rep(1 + gap, 20), 1)
    expect_equal(got[["r4"]], 0)
    expect_identical(got[["nu"]], Inf)
  }
  got <- missingmed:::.mm_d4_from_stats(rep(1 + 2e-10, 20), 1)
  expect_gt(got[["r4"]], 0)
  expect_true(is.finite(got[["nu"]]))
})

test_that("public LR gates cover both branches in every dataset and ARIV mode", {
  fit <- t5_fit()
  index <- 0L
  target <- 0L
  branch <- 1L
  bad <- -1
  local_mocked_bindings(.mm_sem_fit = function(model, d) {
    index <<- index + 1L
    list(fit = index, n_obs = nrow(d), improper = character())
  }, .mm_sem_mbco = function(fit, a, b) {
    lr <- c(1, 9)
    if (fit == target) lr[branch] <- bad
    list(tests = data.frame(constraint = paste(c(a, b), "== 0"),
      f = c(1, 2), diff_ll = lr, converged = TRUE))
  })
  for (mode in c("own", "fixed")) {
    for (target in 1:3) for (branch in 1:2) for (bad in c(-1, Inf, NA_real_)) {
      where <- if (target == 3L) "stacked data" else paste("imputation", target)
      label <- c("mm_a", "mm_b")[branch]
      for (invoke in list(function() t5_direct(ariv = mode),
        function() infer(fit, type = "mbco", ariv = mode))) {
        index <- 0L
        expect_error(invoke(), paste0(where, ".*(negative LR|Non-finite LR).*", label))
      }
    }
  }
})

test_that("public incomplete refits never become a successful survivor", {
  fit <- t5_fit()
  state <- "ok"
  index <- 0L
  target <- 1L
  local_mocked_bindings(.mm_sem_fit = function(model, d) {
    index <<- index + 1L
    list(fit = index, n_obs = nrow(d), improper = character())
  }, .mm_sem_mbco = function(fit, a, b) {
    tab <- data.frame(constraint = paste(c(a, b), "== 0"),
      f = c(1, 2), diff_ll = c(1, 9), converged = TRUE)
    if (fit == target) {
      tab <- switch(state, only_a = tab[1, ], only_b = tab[2, ],
        duplicate = tab[c(1, 1), ], none = tab[FALSE, ],
        # Explicit spec 3c counterfactual: unresolved a=1 could beat survivor b=9.
        failed_a = transform(tab, converged = c(FALSE, TRUE)),
        failed_b = transform(tab, converged = c(TRUE, FALSE)),
        all_failed = transform(tab, converged = FALSE),
        nonfinite_f = transform(tab, f = c(1, Inf)), tab)
      if (state %in% c("optimizer a = 0", "post-fit covariance b = 0")) stop(state)
    }
    list(tests = tab)
  })
  for (mode in c("own", "fixed")) for (target in 1:3) {
    for (state in c("only_a", "only_b", "duplicate", "none", "failed_a", "failed_b",
      "all_failed", "nonfinite_f", "optimizer a = 0", "post-fit covariance b = 0")) {
      where <- if (target == 3L) "stacked data" else paste("imputation", target)
      for (invoke in list(function() t5_direct(ariv = mode),
        function() infer(fit, type = "mbco", ariv = mode))) {
        index <- 0L
        detail <- if (grepl(" = 0", state, fixed = TRUE)) state else "incomplete"
        expect_error(invoke(), paste0(where, ".*", detail))
      }
    }
  }
  state <- "ok"
  index <- 0L
  r <- t5_direct()
  expect_equal(r[["d_S"]], 0.5)
  expect_identical(r@stacked_branch, "a")
  expect_identical(r@p_branch_a, 1)
})

test_that("injected returned likelihoods survive notices but not escaping errors", {
  fit <- t5_fit()
  fail <- FALSE
  local_mocked_bindings(.mm_sem_fit = function(model, d) {
    list(fit = NULL, n_obs = nrow(d), improper = character())
  }, .mm_sem_mbco = function(fit, a, b) {
    if (fail) stop("b = 0 post-fit covariance failure; no likelihood returned")
    warning("b = 0 covariance diagnostic unavailable; likelihood retained", call. = FALSE)
    list(tests = data.frame(constraint = paste(c(a, b), "== 0"),
      f = c(1, 2), diff_ll = c(1, 9), converged = TRUE))
  })
  for (mode in c("own", "fixed")) {
    for (invoke in list(function() t5_direct(ariv = mode),
      function() infer(fit, type = "mbco", ariv = mode))) {
      fail <- FALSE
      notices <- capture_warnings(result <- invoke())
      expect_length(notices, 1L)
      expect_match(notices, "imputation 1.*imputation 2.*stacked data")
      expect_match(notices, "covariance diagnostic unavailable; likelihood retained")
      expect_equal(result[["d_S"]], 0.5)
      expect_identical(result@stacked_branch, "a")
      fail <- TRUE
      expect_error(invoke(), "imputation 1.*b = 0 post-fit covariance failure")
    }
  }
})


test_that("generic union controls fail closed before full or nested null fitting", {
  fit <- t5_fit()
  calls <- 0L
  local_mocked_bindings(.mm_sem_fit = function(...) { calls <<- calls + 1L })
  base <- "M ~ a*X + u*C; Y ~ b*M + v*X + w*C; C ~~ z*C; X ~~ q*X"
  # Product inputs at nominal 2^6/2^7 combinations are refused before counting.
  # These are unsupported-route controls, NOT evidence of a 64-branch limit.
  six <- "a*u == 0; b*v == 0; w*z == 0; a*v == 0; b*w == 0; u*q == 0"
  for (con in c("a*b == 0", "a*b == 0; a*b == 0", six,
    paste(six, "z*q == 0", sep = ";"), "ab := a*b; ab == 0")) {
    model <- paste(base, con, sep = ";")
    expect_error(t5_direct(model = model), "completeness")
    src <- fit@source
    src@model <- model
    changed <- fit
    changed@source <- src
    for (mode in c("own", "fixed")) {
      expect_error(infer(changed, type = "mbco", ariv = mode), "completeness")
    }
  }
  # A provably singular null is refused geometrically, not excluded by error text.
  expect_error(t5_direct(model = paste(base, "a == z + q", sep = ";")), "infeasible")
  expect_equal(calls, 0L)
})

test_that("stored fixture cross-check retains separate legacy and df provenance", {
  fx <- readRDS(test_path("fixtures", "mbco-d4-medsim-0.5.1.rds"))
  expect_gt(length(fx$cases), 0L)
  for (case in fx$cases) for (mode in c("fixed", "own")) {
    expect_setequal(names(case$expected[[mode]]), c("D4", "p", "r4", "nu"))
    model <- paste("M ~", paste(attr(terms(case$formula_m), "term.labels"), collapse = " + "),
      "; Y ~", paste(attr(terms(case$formula_y), "term.labels"), collapse = " + "))
    sem <- t5_direct(case$implist, model = model, ariv = mode)
    glm <- mbco_d4(case$implist, case$formula_y, case$formula_m,
      treatment = "X", mediator = "M", ariv = mode)
    for (nm in names(S7::S7_data(glm))) {
      expect_equal(sem[[nm]], glm[[nm]], tolerance = 1e-7)
    }
    expect_identical(sem@stacked_branch, case$stacked_branch)
    expect_identical(sem@branch_mix, case$branch_mix)
    expect_equal(sem@p_branch_a, case$p_branch_a)
    for (nm in names(case$expected[[mode]])) {
      expect_equal(glm[[nm]], case$expected[[mode]][[nm]], tolerance = 1e-10)
    }
    if (mode == "own") {
      # The copied driver calls today's helper: arithmetic check, NOT a df oracle.
      old <- legacy_d4_mbco(case$implist, case$formula_y, case$formula_m,
        gaussian(), gaussian(), "X", "M")
      for (nm in names(old)) expect_equal(glm[[nm]], old[[nm]], tolerance = 1e-10)
      for (nm in names(case$legacy_own)) {
        expect_equal(old[[nm]], case$legacy_own[[nm]], tolerance = 1e-10)
      }
    }
  }
})

test_that("binary covariates match numeric coding but three-level factors refuse", {
  d <- t5_data
  d$C <- factor(iris$Species == "setosa")
  coded <- d
  coded$C <- as.numeric(d$C) - 1
  expect_equal(as.vector(t5_direct(list(d, d))), as.vector(t5_direct(list(coded, coded))),
    tolerance = 1e-7)
  d$C <- iris$Species
  expect_error(t5_direct(list(d, d)), "three|two|2-level|levels")
})

test_that("full improper diagnostics retain medfit's character payload and warn once", {
  local_mocked_bindings(.mm_sem_fit = function(model, d) {
    warning("improper solution: residual variance", call. = FALSE)
    list(fit = NULL, n_obs = nrow(d), improper = "residual variance")
  }, .mm_sem_mbco = function(fit, a, b) list(tests = data.frame(
    constraint = paste(c(a, b), "== 0"), f = c(1, 2),
    diff_ll = c(1, 9), converged = TRUE)))
  p <- missingmed:::.mm_sem_provider(t5_model, "X", "M", "Y")
  expect_identical(attr(p(t5_data), "improper"), "full")
  w <- capture_warnings(r <- t5_direct())
  expect_length(w, 1L)
  expect_match(w, "imputation 1.*full.*imputation 2.*full.*stacked data.*full")
  expect_true(is.finite(r[["p"]]))
})

test_that("remaining observed public input refusals retain their messages", {
  imps <- list(t5_data, t5_data)
  expect_error(t5_direct(list()), "at least 2 imputations")
  expect_error(t5_direct(imps[1]), "at least 2 imputations")
  for (model in c("M ~ C; Y ~ M + X", "M ~ X; Y ~ X")) {
    expect_error(t5_direct(model = model), "(no regression|does not regress)")
  }
  for (model in c("M ~ 0.5*X; Y ~ M + X", "M ~ 0*X; Y ~ M + X",
    "M ~ X; Y ~ 0*M + X")) expect_error(t5_direct(model = model), "path.*fixed")
  expect_error(t5_direct(model = "M ~ p*X; Y ~ p*M + X"), "same label")
  expect_error(t5_direct(model = 1), "single lavaan model syntax string")
  expect_error(t5_direct(model = "M ~~~ X"), "not valid lavaan syntax")
  expect_error(t5_direct(model = "M ~ X; Y ~ M + Z"), "Variable 'Z'")
  bad <- imps
  bad[[2]]$M[3] <- NA
  expect_error(t5_direct(bad), "Imputation 2.*missing values.*'M'")
  bad <- imps
  bad[[2]]$extra <- 1
  expect_error(t5_direct(bad), "same columns.*imputation 2")
  expect_error(t5_direct(list(t5_data, t5_data[-1, ])), "same number of rows")
  expect_error(t5_direct(fit_args = list(1)), "fit_args.*named list")
  expect_error(mbco_d4(imps, Y ~ M + X, M ~ X, model = t5_model,
    treatment = "X", mediator = "M", outcome = "Y"), "cannot be combined")
  expect_error(t5_direct(family_y = binomial()), "cannot be combined")
  expect_error(mbco_d4(imps, model = t5_model, treatment = "X", mediator = "M"),
    "outcome.*required")
  expect_error(mbco_d4(imps, model = t5_model, treatment = "M", mediator = "M",
    outcome = "Y"), "different variables")
  expect_error(mbco_d4(imps, Y ~ M + X, M ~ X, treatment = "X", mediator = "M",
    outcome = "Y"), "apply to `model`")
  r <- t5_direct()
  expect_equal(r@m, 2)
  expect_equal(r@k, 1)
  expect_equal(as.vector(t5_direct(setNames(imps, c("one", "two")))), as.vector(r))
})

test_that("parallel mediator and direct indicator paths retain separate null oracles", {
  d <- t5_data
  names(d)[4] <- "M2"
  cases <- list(list(d = d, x = "X", m = "M", y = "Y",
    model = "M ~ a*X; M2 ~ X; Y ~ b*M + M2 + X"),
    list(d = lavaan::HolzingerSwineford1939, x = "x1", m = "L", y = "x9",
      model = "L =~ x4 + x5 + x6; L ~ a*x1; x9 ~ b*L + x1 + x4"))
  for (case in cases) {
    p <- missingmed:::.mm_sem_provider(case$model, case$x, case$m, case$y)
    got <- p(case$d)
    ll <- function(model) as.numeric(lavaan::fitMeasures(
      lavaan::sem(model, data = case$d, fixed.x = FALSE), "logl"))
    full <- ll(case$model)
    for (branch in c("a", "b")) {
      null <- ll(paste(case$model, paste(branch, "== 0"), sep = ";"))
      expect_lt(abs(-2 * got[[branch]] - 2 * (full - null)), 1e-7)
    }
    expect_equal(unname(got[c("k_a", "k_b")]), c(1, 1))
    r <- mbco_d4(list(case$d, case$d), model = case$model,
      treatment = case$x, mediator = case$m, outcome = case$y)
    expect_true(is.finite(r[["p"]]))
    expect_equal(r[["D4"]], -2 * max(got[c("a", "b")]), tolerance = 1e-7)
    expect_equal(r[["r4"]], 0)
    if (case$m == "L") {
      extra_null <- ll(paste(case$model, "b == 0; x9 ~ 0*x4", sep = ";"))
      expect_gt(2 * (full - extra_null) - (-2 * got[["b"]]), 1)
    }
  }
})

test_that("resolved null improper labels propagate once through public inference", {
  local_mocked_bindings(.mm_sem_fit = function(model, d) {
    list(fit = NULL, n_obs = nrow(d), improper = character())
  }, .mm_sem_mbco = function(fit, a, b) {
    warning("improper solution: null variance", call. = FALSE)
    list(improper = "b", tests = data.frame(constraint = paste(c(a, b), "== 0"),
      f = c(1, 2), diff_ll = c(1, 9), converged = TRUE))
  })
  w <- capture_warnings(r <- t5_direct())
  expect_length(w, 1L)
  expect_match(w, "imputation 1.*imputation 2.*stacked data.*null variance")
  expect_match(w, "improper solution \\(b\\)")
  expect_true(is.finite(r[["p"]]))
})

test_that("parser normalization cannot admit explicitly excluded syntax", {
  for (case in list(c("M ~ c(a)*X; Y ~ b*M + X", "c\\(\\)"),
    c('M ~ label("a")*X; Y ~ b*M + X', "label\\(\\)"),
    c("M + C ~ X; Y ~ M + X", "multi-lhs"))) {
    expect_error(t5_direct(model = case[1]), case[2])
  }
})

test_that("SEM warnings retain their classes and share one improper format", {
  fit <- t5_fit()
  flagged <- FALSE
  emit <- FALSE
  full_notice <- rlang::warning_cnd("medfit_warning_default_change", message = "full fit warning")
  null_notice <- warningCondition("null fit warning", class = "medfit_test_null_warning")
  local_mocked_bindings(.mm_sem_fit = function(model, d) {
    if (emit) warning(full_notice)
    list(fit = NULL, n_obs = nrow(d), improper = if (flagged) "residual variance" else character())
  }, .mm_sem_mbco = function(fit, a, b) {
    if (emit) warning(null_notice)
    list(improper = if (flagged) "b" else character(), tests = data.frame(
      constraint = paste(c(a, b), "== 0"), f = c(1, 2), diff_ll = c(1, 9), converged = TRUE))
  })

  where <- c("imputation 1", "imputation 2", "the stacked data")
  format_warning <- function(detail) {
    paste0("SEM MBCO warnings: ", paste(paste0(where, ": ", detail), collapse = "; "))
  }
  for (mode in c("own", "fixed")) {
    for (invoke in list(function() t5_direct(ariv = mode),
      function() infer(fit, type = "mbco", ariv = mode))) {
      flagged <- emit <- FALSE
      expect_no_warning(clean <- invoke())
      flagged <- TRUE
      expect_warning(without_notice <- invoke(),
        format_warning("improper solution (full, b)"), fixed = TRUE, class = "simpleWarning")
      expect_identical(without_notice, clean)

      emit <- TRUE
      seen <- list()
      observe <- function(w) seen[[length(seen) + 1L]] <<- w
      other <- capture_warnings(with_notice <- withCallingHandlers(invoke(),
        medfit_test_null_warning = observe,
        medfit_warning_default_change = function(w) {
          observe(w)
          invokeRestart("muffleWarning")
        }))
      expect_length(other, 0L)
      expect_length(seen, 2L)
      if (length(seen) == 2L) {
        expect_identical(seen[[1L]], seen[[2L]])
        expect_identical(conditionMessage(seen[[1L]]),
          format_warning("full fit warning; null fit warning; improper solution (full, b)"))
        expect_identical(seen[[1L]]$warnings, stats::setNames(
          rep(list(list(full_notice, null_notice)), length(where)), where))
      }
      expect_identical(with_notice, clean)
    }
  }
})

test_that("unused binary levels cannot yield a silent constant-covariate result", {
  d <- t5_data
  d$C <- factor(rep("only", nrow(d)), levels = c("only", "unused"))
  expect_error(t5_direct(list(d, d)), "(variance|constant|singular|level|positive definite)")
})

test_that("full-fit failures and dropped rows propagate through both public APIs", {
  fit <- t5_fit()
  index <- 0L
  target <- 1L
  failure <- "optimizer"
  local_mocked_bindings(.mm_sem_fit = function(model, d) {
    index <<- index + 1L
    if (index == target && failure != "rows") stop(paste(failure, "failure"))
    list(fit = NULL, n_obs = nrow(d) - as.integer(index == target), improper = character())
  }, .mm_sem_mbco = function(fit, a, b) list(tests = data.frame(
    constraint = paste(c(a, b), "== 0"), f = c(1, 2),
    diff_ll = c(1, 9), converged = TRUE)))
  for (target in 1:3) for (failure in c("optimizer", "post-fit covariance", "rows")) {
    where <- if (target == 3L) "stacked data" else paste("imputation", target)
    detail <- if (failure == "rows") "dropped observations" else paste0("full model.*", failure)
    for (mode in c("own", "fixed")) for (invoke in list(
      function() t5_direct(ariv = mode), function() infer(fit, type = "mbco", ariv = mode))) {
      index <- 0L
      expect_error(invoke(), paste0(where, ".*", detail))
    }
  }
})
