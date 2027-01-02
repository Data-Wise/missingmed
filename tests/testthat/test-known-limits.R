# Problems that the release notes of 0.15.1 listed as known limits.

skip_if_not_installed("mice")

kl_data <- local({
  set.seed(8)
  n <- 200
  d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
  d$M <- 0.6 * d$X + 0.3 * d$C + rnorm(n)
  d$Y <- 0.5 * d$M + 0.2 * d$X + rnorm(n)
  d
})
kl_mice <- function(d, method, ...) {
  suppressWarnings(mice::mice(d, m = 3, maxit = 2, method = method, printFlag = FALSE, seed = 4, ...))
}
kl_md <- function(data, y = Y ~ X + M + C, ...) {
  set_md_mediation(data, y, M ~ X + C, treatment = "X", mediator = "M", ...)
}
# medfit 0.32.0 and later refuse `sub` for `subset`.
sub_runs <- utils::packageVersion("medfit") < "0.32.0"
quiet_kl <- function(x) suppressWarnings(suppressMessages(x))

test_that("a target in two imputation blocks is shifted in both", {
  d <- kl_data
  d$M <- as.numeric(d$M > 0)
  d$M[1:60] <- NA
  blocks <- list(X = "X", C = "C", M = "M", Y = "Y", again = "M")
  imp <- kl_mice(d, c("", "", "logreg", "", "logreg"), blocks = blocks)
  s <- quiet_kl(sensitivity_mnar(kl_md(imp, family_m = binomial()), delta = c(-2, 0, 2), n.mc = 500))
  expect_gt(min(diff(s@msp)), 0.1)
  # With Y imputed between the two blocks, each of them matters.
  d$Y[41:90] <- NA
  replay <- function(method, blots) {
    kl_mice(d, method, blocks = blocks, visitSequence = c("M", "Y", "again"), blots = blots)
  }
  imp <- replay(c("", "", "logreg", "norm", "logreg"), list())
  s <- quiet_kl(sensitivity_mnar(kl_md(imp, family_m = binomial()), delta = 2, n.mc = 500, seed = 4))
  share <- function(imp) mean(unlist(imp$imp$M)) - mean(d$M, na.rm = TRUE)
  both <- replay(c("", "", "mnar.logreg", "norm", "mnar.logreg"), list(M = list(ums = "2"), again = list(ums = "2")))
  last <- replay(c("", "", "logreg", "norm", "mnar.logreg"), list(again = list(ums = "2")))
  expect_equal(s@msp, share(both))
  expect_false(isTRUE(all.equal(share(both), share(last))))
  # The same for a `ums` string of a continuous target.
  d <- kl_data
  d$M[1:60] <- NA
  imp <- kl_mice(d, c("", "", "norm", "", "norm"), blocks = blocks)
  s <- quiet_kl(sensitivity_mnar(kl_md(imp), ums = c("0", "2"), n.mc = 500))
  expect_equal(diff(s@msp), 2)
  # With Y imputed between the two blocks, each of them matters.
  d$Y[41:90] <- NA
  imp <- kl_mice(d, c("", "", "norm", "norm", "norm"), blocks = blocks, visitSequence = c("M", "Y", "again"))
  s <- quiet_kl(sensitivity_mnar(kl_md(imp), ums = "2", n.mc = 500, seed = 4))
  by_hand <- kl_mice(d, c("", "", "mnar.norm", "norm", "mnar.norm"), blocks = blocks,
    visitSequence = c("M", "Y", "again"), blots = list(M = list(ums = "2"), again = list(ums = "2")))
  expect_equal(s@msp, mean(unlist(by_hand$imp$M)) - mean(d$M, na.rm = TRUE))
  d$Y <- kl_data$Y
  # A block that imputes nothing does not count, and different methods are refused.
  imp <- kl_mice(d, c("", "", "", "", "norm"), blocks = blocks)
  s <- quiet_kl(sensitivity_mnar(kl_md(imp), ums = c("0", "2"), n.mc = 500))
  expect_identical(s@method_target, "norm")
  expect_equal(diff(s@msp), 2)
  imp <- kl_mice(d, c("", "", "pmm", "", "norm"), blocks = blocks)
  expect_error(sensitivity_mnar(kl_md(imp), delta = 1), "several blocks with different methods \\('pmm', 'norm'\\)")
})

test_that("the MBCO test refuses a binomial model of values between 0 and 1", {
  # Imputations of a method for continuous variables, all between 0 and 1.
  between <- function(imp, v) {
    imp$imp[[v]][] <- lapply(imp$imp[[v]], stats::plogis)
    imp
  }
  d <- kl_data
  d$M <- as.numeric(d$M > 0)
  d$M[1:60] <- NA
  fit <- quiet_kl(run(kl_md(between(kl_mice(d, c("", "", "norm", "")), "M"), family_m = binomial())))
  expect_error(quiet_kl(infer(fit, type = "mbco")), "imputation 1: the mediator has values other than 0 and 1.*logreg")
  # A normal model of the same values, and 0/1 imputations, are tested.
  expect_true(is.finite(infer(run(kl_md(kl_mice(d, c("", "", "norm", "")))), type = "mbco")[["p"]]))
  fit <- run(kl_md(kl_mice(d, c("", "", "logreg", "")), family_m = binomial()))
  expect_true(is.finite(infer(fit, type = "mbco")[["p"]]))
  d <- kl_data
  d$Y <- as.numeric(d$Y > 0)
  d$Y[1:60] <- NA
  il <- mice::complete(between(kl_mice(d, c("", "", "", "norm")), "Y"), "all")
  expect_error(quiet_kl(mbco_d4(il, Y ~ X + M + C, M ~ X + C, family_y = binomial(), treatment = "X", mediator = "M")),
    "the outcome has values other than 0 and 1")
  two <- function(k) mbco_d4(rep(list(transform(kl_data, S = k * (Y > 0), F = k * (Y <= 0))), 2), cbind(S, F) ~ X + M + C,
    M ~ X + C, family_y = binomial(), treatment = "X", mediator = "M")
  expect_error(quiet_kl(two(0.4)), "the outcome has values other than whole numbers")
  expect_true(is.finite(two(1)[["p"]]))
  tiny <- transform(kl_data, M = ifelse(M > 0, 0.9995, 0))
  expect_error(quiet_kl(mbco_d4(list(tiny, tiny), Y ~ X + M + C, M ~ X + C, family_m = binomial(), treatment = "X",
    mediator = "M")), "the mediator has values other than 0 and 1")
})

test_that("the MBCO test works on the complete rows if the mediator is left unimputed", {
  d <- kl_data
  d$M[1:60] <- NA
  d$Y[61:80] <- NA
  p <- mice::make.predictorMatrix(d)
  p[, "M"] <- 0
  imp <- kl_mice(d, c("", "", "", "norm"), predictorMatrix = p)
  expect_warning(fit <- run(kl_md(imp)), "'M' still has missing values")
  complete <- lapply(mice::complete(imp, "all"), stats::na.omit)
  expect_identical(nrow(complete[[1L]]), 140L)
  expect_equal(infer(fit, type = "mbco"),
    mbco_d4(complete, Y ~ X + M + C, M ~ X + C, treatment = "X", mediator = "M"))
})

test_that("`se_type` given as an expression is refused, also abbreviated", {
  d <- kl_data
  d$M[1:60] <- NA
  imp <- kl_mice(d, c("", "", "norm", ""))
  robust <- "sandwich"
  for (fa in list(list(se_type = quote(robust)), list(se = quote(paste0("sand", "wich"))))) {
    expect_error(run(kl_md(imp, fit_args = fa)), "`se_type` must be a string")
  }
  expect_error(suppressWarnings(run(kl_md(imp), se_type = quote(robust))), "`se_type` must be a string")
  expect_warning(infer(run(kl_md(imp, fit_args = list(se_type = robust))), type = "mbco"),
    class = "missingmed_mbco_robust_se_warning")
  skip_if_not_installed("lavaan")
  lav <- function(...) {
    set_md_mediation(imp, model = "M ~ X + C\nY ~ M + X + C", treatment = "X", mediator = "M", outcome = "Y",
      engine = "lavaan", fit_args = list(...))
  }
  expect_error(lav(se = quote(robust)), "`se` in `fit_args` must be a string")
  expect_s7_class(lav(se = "robust.sem"), MDMediationData)
  expect_error(set_md_mediation(imp, model = "M ~ X\nY ~ M + X", treatment = "X", mediator = "M", outcome = "Y",
    engine = "lavaan", fit_args = mean), "must be a")
  # Other arguments can be expressions.
  expect_no_error(quiet_kl(run(kl_md(imp, fit_args = list(weights = quote(rep(1, 200)))))))
})

test_that("a variance with a label of its own has no p-value", {
  skip_if_not_installed("lavaan")
  d <- kl_data
  d$M[1:60] <- NA
  imp <- kl_mice(d, c("", "", "norm", ""))
  tab <- function(extra) {
    md <- set_md_mediation(imp, model = paste0("M ~ X + C\nY ~ M + X + C\n", extra), treatment = "X",
      mediator = "M", outcome = "Y", engine = "lavaan")
    pool(run(md))@tidy_table
  }
  plain <- tab("")
  labeled <- tab("M ~~ v*M\nX ~~ k*C")
  v <- labeled[labeled$term == "v", ]
  expect_equal(v$estimate, plain$estimate[plain$term == "M~~M"])
  expect_true(is.na(v$p_value) && is.na(v$statistic))
  expect_true(is.finite(labeled$p_value[labeled$term == "k"]))
  expect_true(is.finite(labeled$p_value[labeled$term == "a"]))
  lav <- set_md_mediation(imp, model = "M ~ X + C\nY ~ M + X + C", treatment = "X", mediator = "M", outcome = "Y",
    engine = "lavaan")
  expect_identical(pool(run(lav))@dfcom_y, Inf)
})

test_that("the printed MBCO result does not state the null of another model", {
  d <- kl_data
  d$M[1:60] <- NA
  out <- capture.output(print(infer(run(kl_md(kl_mice(d, c("", "", "norm", "")), Y ~ X * M + C)), type = "mbco")))
  expect_match(out[1], "MBCO test of the indirect effect (m = 3", fixed = TRUE)
})

test_that("a call that stops does not use up the warning about the link scale", {
  d <- kl_data
  d$Y <- as.numeric(d$Y > 0)
  d$M[1:60] <- NA
  res <- pool(run(kl_md(kl_mice(d, c("", "", "norm", "")), family_y = binomial())))
  rlang::reset_warning_verbosity("missingmed_link_scale")
  old <- res
  old@tidy_table$df <- NULL
  expect_error(infer(old, type = "mc"), "no degrees of freedom")
  expect_error(infer(res, type = "mc", treatment_level = 1), "applies only to models")
  expect_warning(infer(res, type = "mc", n.mc = 500, draws = "normal"), class = "missingmed_link_scale_warning")
  expect_no_warning(infer(res, type = "mc", n.mc = 500, draws = "normal"), class = "missingmed_link_scale_warning")
})

test_that("zero weights and aliased coefficients take no degrees of freedom", {
  d <- kl_data
  d$M[1:60] <- NA
  d$D <- 2 * d$C
  imp <- kl_mice(d, c("", "", "norm", "", ""), predictorMatrix = {
    p <- mice::make.predictorMatrix(d)
    p[, "D"] <- 0
    p
  })
  w <- as.numeric(seq_len(200) > 90)
  for (y in list(Y ~ X + M + C, Y ~ X * M + C)) {
    got <- quiet_kl(pool(run(kl_md(imp, y, fit_args = list(weights = w)))))
    want <- pool(run(kl_md(imp, y, fit_args = list(subset = w > 0))))
    expect_equal(got@tidy_table, want@tidy_table)
    expect_equal(got@dfcom_y, 110 - if (y == quote(Y ~ X * M + C)) 5 else 4)
    level <- if (y == quote(Y ~ X * M + C)) 1
    interval <- function(x) {
      set.seed(1)
      quiet_kl(infer(x, type = "mc", n.mc = 500, treatment_level = level))$CI
    }
    expect_equal(interval(got), interval(want))
  }
  # However the weights and the rows are given.
  want <- pool(run(kl_md(imp, fit_args = list(subset = w > 0))))@tidy_table
  for (fa in list(list(wei = w), list(weights = quote(as.numeric(seq_len(200) > 90))),
    list(weights = w, subset = 51:200), if (sub_runs) list(weights = w, sub = 51:200))) {
    if (is.null(fa)) next
    expect_equal(quiet_kl(pool(run(kl_md(imp, fit_args = fa))))@tidy_table, want)
  }
  plain <- pool(run(kl_md(imp)))@tidy_table
  alias <- pool(run(kl_md(imp, Y ~ X + M + C + D)))@tidy_table
  expect_true(is.na(alias$estimate[alias$term == "y_D"]))
  expect_equal(alias$df[match(plain$term, alias$term)], plain$df)
  interval <- function(y) {
    set.seed(1)
    quiet_kl(infer(pool(run(kl_md(imp, y))), type = "mc", n.mc = 500, treatment_level = 1))$CI
  }
  expect_equal(interval(Y ~ X * M + C + D), interval(Y ~ X * M + C))
})

test_that("each model counts its own rows, and a fit keeps the weights it used", {
  d <- kl_data
  d$M[1:60] <- NA
  imp <- kl_mice(d, c("", "", "norm", ""))
  # The mediator model alone drops the rows that have weight 0.
  md <- set_md_mediation(imp, Y ~ X + M + C, M ~ X + log(ifelse(C > 0, C, NA)), treatment = "X", mediator = "M",
    fit_args = list(weights = as.numeric(d$C > 0)))
  expect_equal(quiet_kl(pool(run(md)))@dfcom_y, sum(d$C > 0) - 4)
  md@fit_args <- list(weights = as.numeric(seq_len(200) > 10))
  expect_equal(quiet_kl(run(md))@df_residual, list(m = sum(d$C[11:200] > 0) - 3, y = 190 - 4))
  # Without weights.
  md@fit_args <- list()
  fit <- quiet_kl(run(md))
  expect_equal(fit@df_residual, list(m = sum(d$C > 0) - 3, y = 200 - 4))
  # The df of the table are those of each model pooled alone.
  alone <- function(formula, term, k) {
    one <- lapply(seq_len(imp$m), function(i) summary(glm(formula, data = mice::complete(imp, i)))$coefficients[term, 1:2])
    one <- do.call(rbind, one)
    mice::pool.scalar(one[, 1], one[, 2]^2, n = k, k = 0)$df
  }
  tab <- quiet_kl(pool(fit))@tidy_table
  expect_equal(tab$df[match(c("a", "b"), tab$term)], c(alone(M ~ X + log(ifelse(C > 0, C, NA)), "X", sum(d$C > 0) - 3),
    alone(Y ~ X + M + C, "M", 200 - 4)))
  md <- set_md_mediation(imp, Y ~ X + M + log(ifelse(C > 0, C, NA)), M ~ X + C, treatment = "X", mediator = "M")
  expect_equal(quiet_kl(pool(run(md)))@dfcom_y, sum(d$C > 0) - 4)
  # A value that the formula names can change after run().
  br <- c(-Inf, 0, Inf)
  fit <- quiet_kl(run(kl_md(imp, Y ~ X + M + cut(C, br))))
  want <- pool(fit)@tidy_table
  br <- c(-1, 0, 1)
  expect_identical(pool(fit)@tidy_table, want)
  fit <- quiet_kl(run(kl_md(imp, Y ~ X + M + cut(C, br))))
  used <- sum(d$C > -1 & d$C <= 1)
  expect_equal(pool(fit)@dfcom_y, used - 4)
  want <- pool(fit)@tidy_table
  br <- c(-Inf, 0, Inf)
  expect_identical(pool(fit)@tidy_table, want)
  # An offset with missing values.
  got <- quiet_kl(pool(run(kl_md(imp, fit_args = list(offset = replace(d$C, 1:40, NA))))))
  expect_equal(got@dfcom_y, 160 - 4)
  # IPW, where the table has the df of the two weighted regressions.
  md <- set_md_mediation(transform(d, C = C + 1), Y ~ X + M + C, M ~ X + log(ifelse(C > 0, C, NA)), treatment = "X",
    mediator = "M", method = "ipw", weight_formula = ~ X + C)
  tab <- quiet_kl(pool(run(md)))@tidy_table
  expect_equal(tab$df[match(c("a", "b"), tab$term)], c(sum(d$C[61:200] > -1) - 3, 140 - 4))
  # Arguments of run() count as those of `fit_args`.
  ipw <- function(...) {
    set_md_mediation(d, Y ~ X + M + cut(C, c(-1, 0, 1)), M ~ X + C, treatment = "X", mediator = "M",
      method = "ipw", weight_formula = ~ X + C, ...)
  }
  tab <- quiet_kl(pool(run(ipw(), subset = 1:100)))@tidy_table
  expect_equal(tab, quiet_kl(pool(run(ipw(fit_args = list(subset = 1:100)))))@tidy_table)
  one <- d[61:160, ]
  expect_equal(tab$df[match(c("a", "b"), tab$term)], c(100 - 3, sum(one$C > -1 & one$C <= 1) - 4))
  # An offset with missing values, and `sub`, which glm() applies to the complete rows.
  w <- as.numeric(seq_len(200) > 10)
  got <- quiet_kl(pool(run(kl_md(imp, fit_args = list(weights = w, offset = replace(d$C, 1:40, NA))))))
  expect_equal(got@dfcom_y, 160 - 4)
  e <- kl_data
  e$C[1:40] <- NA
  e$M[61:100] <- NA
  p <- mice::make.predictorMatrix(e)
  p[, "C"] <- 0
  part <- kl_mice(e, c("", "", "norm", ""), predictorMatrix = p)
  if (sub_runs) {
    got <- quiet_kl(pool(run(kl_md(part, fit_args = list(weights = w, sub = 1:30)))))
    expect_equal(got@tidy_table, quiet_kl(pool(run(kl_md(part, fit_args = list(subset = 41:70)))))@tidy_table)
  }
  # A model that needs the starting values of the fit.
  g <- kl_data
  set.seed(4)
  g$Y <- rgamma(200, 1.5, rate = exp(-0.25 * g$M - 0.1 * g$C))
  g$M[1:60] <- NA
  w <- as.numeric(seq_len(200) > 90)
  gam <- kl_mice(g, c("", "", "norm", ""))
  got <- quiet_kl(run(kl_md(gam, family_y = Gamma("identity"), fit_args = list(weights = w, etastart = rep(1, 200)))))
  expect_equal(quiet_kl(pool(got))@dfcom_y, 110 - 4)
  # Repeated rows.
  w <- as.numeric(seq_len(200) > 90)
  s <- rep(81:200, 2)
  got <- quiet_kl(pool(run(kl_md(imp, fit_args = list(weights = w, subset = s)))))
  expect_equal(got@dfcom_y, 2 * 110 - 4)
  # An expression is evaluated when the model is fitted, not again by pool().
  assign("kl_w", w, globalenv())
  on.exit(rm("kl_w", envir = globalenv()))
  fit <- quiet_kl(run(kl_md(imp, fit_args = list(weights = quote(kl_w)))))
  assign("kl_w", rep(1, 200), globalenv())
  expect_equal(pool(fit)@dfcom_y, 110 - 4)
  # Starting values that fail in one model do not change the df of the other.
  b <- kl_data
  b$Y <- as.numeric(b$Y > 0)
  b$M[1:60] <- NA
  md <- kl_md(kl_mice(b, c("", "", "norm", "")), family_y = binomial("log"),
    fit_args = list(weights = w, etastart = rep(1, 200)))
  expect_identical(.df_own_rows(md, .completed_01(md)[[1L]]), list(m = 110L - 3L, y = NULL))
})

test_that("rows that were not fitted are not taken off twice", {
  # The rows without C have weight 0 and are left out of the fit anyway.
  d <- kl_data
  d$C[1:35] <- NA
  d$M[36:80] <- NA
  p <- mice::make.predictorMatrix(d)
  p[, "C"] <- 0
  imp <- kl_mice(d, c("", "", "norm", ""), predictorMatrix = p)
  got <- quiet_kl(pool(run(kl_md(imp, fit_args = list(weights = as.numeric(!is.na(d$C)))))))
  expect_equal(got@tidy_table, quiet_kl(pool(run(kl_md(imp))))@tidy_table)
  expect_equal(got@dfcom_y, 161)
})

test_that("another aliased coefficient in each imputation takes no degrees of freedom", {
  d <- kl_data
  d$H <- as.numeric(seq_len(200) == 1)
  d$B <- factor(rep(c("u", "v"), 100))
  d$B[1] <- NA
  imp <- kl_mice(d, c("", "", "", "", "", "sample"))
  first <- vapply(mice::complete(imp, "all"), function(x) as.character(x$B[1]), "")
  expect_length(unique(first), 2L)
  for (y in list(Y ~ X + M + C + H:B, Y ~ X * M + C + H:B)) {
    rank <- lm(y, mice::complete(imp, 1))$rank
    expect_equal(pool(run(kl_md(imp, y)))@dfcom_y, 200 - rank)
  }
})

test_that("the group variances of the MBCO test work if a variable is left unimputed", {
  d <- kl_data
  d$C[1:35] <- NA
  d$M[36:80] <- NA
  p <- mice::make.predictorMatrix(d)
  p[, "C"] <- 0
  imp <- kl_mice(d, c("", "", "norm", ""), predictorMatrix = p)
  want <- mbco_d4(lapply(mice::complete(imp, "all"), function(x) x[!is.na(x$C), ]), Y ~ X + M + C, M ~ X + C,
    treatment = "X", mediator = "M", variance = "by_treatment")
  expect_equal(infer(quiet_kl(run(kl_md(imp))), type = "mbco", variance = "by_treatment"), want)
})

test_that("with regmedint, a variable that the formula takes away drops no rows from the MBCO test", {
  skip_if_not_installed("regmedint")
  d <- kl_data
  d$M[1:60] <- NA
  d$aux <- replace(1:200, 1:140, NA)
  p <- mice::make.predictorMatrix(d)
  p[, "aux"] <- 0
  imp <- kl_mice(d, c("", "", "norm", "", ""), predictorMatrix = p)
  fit <- quiet_kl(run(kl_md(imp, Y ~ . - aux, engine = "regmedint")))
  expect_equal(infer(fit, type = "mbco"), infer(run(kl_md(imp, engine = "regmedint")), type = "mbco"))
})

test_that("a target that mice() computes from other variables is refused", {
  d <- kl_data
  d$S <- d$M + rnorm(200)
  d$S[1:60] <- NA
  d$M <- d$S / 2
  imp <- kl_mice(d, c("", "", "~I(S / 2)", "", "norm"))
  expect_error(sensitivity_mnar(kl_md(imp), delta = 1), "is computed from other variables")
  expect_error(sensitivity_mnar(kl_md(imp), ums = "1"), "is computed from other variables")
})

test_that("imputations that miss values in different rows are not pooled for the MBCO test", {
  d <- kl_data
  d$M[1:60] <- NA
  post <- mice::make.post(d)
  post["M"] <- "imp[[j]][imp[[j]][, i] < -1, i] <- NA"
  imp <- kl_mice(d, c("", "", "norm", ""), post = post)
  expect_error(infer(quiet_kl(run(kl_md(imp))), type = "mbco"), "in different rows")
  # A term that is undefined for other rows in each imputation.
  d <- transform(kl_data, C = abs(C))
  d$C[1:60] <- NA
  d$M[61:70] <- NA
  p <- mice::make.predictorMatrix(d)
  p[, "M"] <- 0
  imp <- kl_mice(d, c("", "norm", "", ""), predictorMatrix = p)
  fit <- quiet_kl(run(set_md_mediation(imp, Y ~ X + M + log(C), M ~ X + log(C), treatment = "X", mediator = "M")))
  expect_error(quiet_kl(infer(fit, type = "mbco")), "in different rows")
  # Also if every variable is imputed.
  d$M <- kl_data$M
  imp <- kl_mice(d, c("", "norm", "", ""))
  fit <- quiet_kl(run(set_md_mediation(imp, Y ~ X + M + log(C), M ~ X + log(C), treatment = "X", mediator = "M")))
  expect_error(quiet_kl(infer(fit, type = "mbco")), "in different rows")
  # Rows that no fit uses do not count.
  d <- transform(kl_data, C = abs(C))
  d$C[1:60] <- NA
  d$Y[1:60] <- NA
  p <- mice::make.predictorMatrix(d)
  p[, "Y"] <- 0
  imp <- kl_mice(d, c("", "norm", "", ""), predictorMatrix = p)
  expect_true(any(unlist(imp$imp$C) < 0))
  fit <- quiet_kl(run(set_md_mediation(imp, Y ~ X + M + C, M ~ X + log(C), treatment = "X", mediator = "M")))
  complete <- lapply(mice::complete(imp, "all"), stats::na.omit)
  expect_equal(infer(fit, type = "mbco"),
    mbco_d4(complete, Y ~ X + M + C, M ~ X + log(C), treatment = "X", mediator = "M"))
})

test_that("a target that mice() left unimputed is refused", {
  d <- kl_data
  d$M[1:60] <- NA
  d$Y[61:100] <- NA
  p <- mice::make.predictorMatrix(d)
  p[, "M"] <- 0
  where <- is.na(d)
  where[, "M"] <- FALSE
  observed_only <- where
  observed_only[, "M"] <- !is.na(d$M)
  for (imp in list(kl_mice(d, c("", "", "norm", "norm"), predictorMatrix = p, visitSequence = c("X", "Y")),
    kl_mice(d, c("", "", "norm", "norm"), predictorMatrix = p, where = observed_only),
    kl_mice(d, c("", "", "", "norm"), predictorMatrix = p),
    kl_mice(d, c("", "", "norm", "norm"), predictorMatrix = p, where = where))) {
    for (type in c("mc", "mbco")) {
      expect_error(quiet_kl(sensitivity_mnar(kl_md(imp), delta = c(0, 2), type = type)), "was left unimputed by mice")
    }
  }
})

test_that("summary() of a sweep over several targets prints every shift", {
  d <- kl_data
  d$M[1:30] <- NA
  d$Y[20:70] <- NA
  imp <- kl_mice(d, c("", "", "norm", "norm"))
  s <- quiet_kl(sensitivity_mnar(kl_md(imp), delta = data.frame(M = 0, Y = c(0, -2)), type = "mbco"))
  p <- vapply(s@rungs, function(r) r[["p"]], 0)
  expect_lt(p[1], p[2])
  s@level <- 1 - mean(p)
  x <- summary(s)
  out <- paste(capture.output(print(x)), collapse = " ")
  expect_match(out, "retained is delta: M = 0, Y = -2 (realized msp of M = ", fixed = TRUE)
  one <- quiet_kl(sensitivity_mnar(kl_md(imp), delta = c(0, -2), type = "mbco"))
  p <- vapply(one@rungs, function(r) r[["p"]], 0)
  expect_lt(p[1], p[2])
  one@level <- 1 - mean(p)
  x <- summary(one)
  expect_match(paste(capture.output(print(x)), collapse = " "), "retained is delta = -2 (realized msp = ", fixed = TRUE)
})
