# A two-level factor or logical mediator is fitted as 0/1, second level (TRUE) = 1
# (SPEC-release-0.15.0-2027-01-01.md, change C).

skip_if_not_installed("mice")

fm_data <- local({
  set.seed(52)
  n <- 240
  X <- rbinom(n, 1, .5)
  C <- rnorm(n)
  M <- rbinom(n, 1, plogis(-.2 + 1.6 * X + .3 * C))
  Y <- .25 * M + .3 * X + .3 * C + rnorm(n)
  M[runif(n) < plogis(-1.4 + .5 * C)] <- NA
  data.frame(X, C, M, Y)
})
# The event is the second level and comes first in the alphabet, so a coding by
# alphabetical order, or with 1 for the first level, gives the wrong sign.
as_factor <- function(m) factor(ifelse(m == 1, "a_event", "z_none"), levels = c("z_none", "a_event"))
impute <- function(M, m = 3) {
  d <- fm_data
  d$M <- M
  suppressWarnings(mice::mice(d, m = m, maxit = 2, printFlag = FALSE,
    method = c("", "", "logreg", ""), seed = 6))
}
imps <- list(
  factor = impute(as_factor(fm_data$M)),
  ordered = impute(as.ordered(as_factor(fm_data$M))),
  logical = impute(fm_data$M == 1)
)
# The same imputations with the mediator coded by hand.
by_hand <- function(imp) {
  # mice stores the imputed values of a logical as 0/1.
  one <- function(x) as.numeric(if (is.factor(x)) as.character(x) == "a_event" else x)
  imp$data$M <- one(imp$data$M)
  imp$imp$M[] <- lapply(imp$imp$M, one)
  imp$method["M"] <- "pmm"
  imp
}
fm_md <- function(data, y = Y ~ X + M + C, family_m = binomial(), ...) {
  set_md_mediation(data, y, M ~ X + C, treatment = "X", mediator = "M", family_m = family_m, ...)
}
mc <- function(x) {
  set.seed(7)
  few_ok(suppressWarnings(infer(x, type = "mc", n.mc = 2000), classes = "missingmed_link_scale_warning"))
}

test_that("estimates, covariance, interval and test equal those of hand-coded data", {
  for (type in names(imps)) {
    got <- run(fm_md(imps[[type]]))
    want <- run(fm_md(by_hand(imps[[type]])))
    p <- pool(got)
    q <- pool(want)
    expect_equal(p@tidy_table, q@tidy_table, tolerance = 1e-12, label = type)
    expect_equal(p@cov_total, q@cov_total, tolerance = 1e-12)
    expect_equal(mc(got), mc(want), tolerance = 1e-12)
    for (ariv in c("fixed", "own")) {
      expect_equal(infer(got, type = "mbco", ariv = ariv), infer(want, type = "mbco", ariv = ariv), tolerance = 1e-12)
    }
    # Signed: more treatment, more events, higher outcome. The product alone
    # would not show a reversed coding.
    est <- p@tidy_table
    expect_gt(est$estimate[est$term == "a"], 0.5)
    expect_gt(est$estimate[est$term == "b"], 0)
    expect_true("y_M" %in% est$term)
  }
  expect_equal(pool(run(fm_md(imps$factor, family_m = quasibinomial())))@tidy_table,
    pool(run(fm_md(by_hand(imps$factor), family_m = quasibinomial())))@tidy_table, tolerance = 1e-12)
})

test_that("MBCO refits the recoded mediator, which shows without an intercept", {
  y <- Y ~ 0 + X + M + C
  got <- infer(run(fm_md(imps$factor, y = y)), type = "mbco")
  want <- infer(run(fm_md(by_hand(imps$factor), y = y)), type = "mbco")
  expect_equal(got, want, tolerance = 1e-12)
  expect_identical(got@stacked_branch, "b")
  # The uncoded factor is another model here, so the check can fail.
  raw <- mbco_d4(mice::complete(imps$factor, "all"), y, M ~ X + C, family_m = binomial(),
    treatment = "X", mediator = "M")
  expect_gt(abs(raw[["D4"]] - want[["D4"]]), 0.01)
})

test_that("the stored data keep their type", {
  md <- fm_md(imps$factor)
  fit <- run(md)
  expect_s3_class(fit@source@original_data$M, "factor")
  expect_identical(fit@source@data, imps$factor)
})

test_that("IPW estimates weights on the original factor and fits the 0/1 mediator", {
  d <- transform(fm_data, M = as_factor(M))
  d$Y[1:25] <- NA
  d$M[1:25] <- as_factor(1)
  hand <- transform(d, M = as.numeric(M == "a_event"))
  wf <- ~ X + C
  got <- suppressWarnings(run(fm_md(d, method = "ipw", weight_formula = wf)))
  want <- suppressWarnings(run(fm_md(hand, method = "ipw", weight_formula = wf)))
  expect_equal(got@weights, want@weights)
  expect_equal(pool(got)@tidy_table, pool(want)@tidy_table, tolerance = 1e-12)
  expect_equal(mc(got), mc(want), tolerance = 1e-12)
  # A weight formula can name a level. The mediator must be complete for it.
  full <- d
  full$M[is.na(full$M)] <- "z_none"
  lev <- suppressWarnings(run(fm_md(full, method = "ipw", weight_formula = ~ I(M == "a_event") + C)))
  num <- transform(full, M = as.numeric(M == "a_event"))
  ref <- suppressWarnings(run(fm_md(num, method = "ipw", weight_formula = ~ I(M == 1) + C)))
  expect_gt(stats::sd(lev@weights, na.rm = TRUE), 0)
  expect_equal(lev@weights, ref@weights)
  expect_equal(pool(lev)@tidy_table, pool(ref)@tidy_table, tolerance = 1e-12)
})

quiet <- function(x) few_ok(suppressWarnings(x, classes = "missingmed_link_scale_warning"))
# The same imputations with other level names.
renamed <- function(imp, to) {
  levels(imp$data$M) <- to
  imp$imp$M[] <- lapply(imp$imp$M, function(x) {
    levels(x) <- to
    x
  })
  imp
}

test_that("sensitivity_mnar() makes the event more likely with a higher delta", {
  share <- function(x) mean(if (is.factor(x)) as.integer(x) == 2L else x == 1)
  cases <- list(factor = renamed(imps$factor, c("no", "yes")), ordered = imps$ordered, logical = imps$logical)
  # mice does not sort the levels of a mediator without predictors, or with one missing value.
  p <- mice::make.predictorMatrix(cases$factor$data)
  p["M", ] <- 0
  cases$no_predictors <- mice::mice(cases$factor$data, m = 2, maxit = 1, predictorMatrix = p,
    method = c("", "", "logreg", ""), seed = 6, printFlag = FALSE)
  for (type in names(cases)) {
    md <- fm_md(cases[[type]])
    s <- quiet(sensitivity_mnar(md, delta = c(-2, 0, 2), type = "mbco", seed = 9))
    expect_identical(s@scale, "logodds")
    expect_gt(min(diff(s@msp)), 0.1)
    observed <- cases[[type]]$data$M
    for (i in 1:3) {
      again <- .mnar_reimpute(cases[[type]], data.frame(M = c(-2, 0, 2)[i]), 9L)
      expect_equal(s@msp[i], mean(vapply(again$imp$M, share, 0)) - share(observed[!is.na(observed)]))
      hand <- if (is.factor(observed)) by_hand(renamed(again, c("z_none", "a_event"))) else by_hand(again)
      expect_equal(s@rungs[[i]], infer(run(fm_md(hand)), type = "mbco"), tolerance = 1e-12)
    }
  }
  # The Monte Carlo sweep: the same interval as by hand, from the same random stream.
  s <- quiet(sensitivity_mnar(fm_md(cases$factor), delta = 2, n.mc = 2000, seed = 9))
  hand <- by_hand(renamed(.mnar_reimpute(cases$factor, data.frame(M = 2), 9L), c("z_none", "a_event")))
  expect_equal(s@rungs[[1]], quiet(infer(pool(run(fm_md(hand))), type = "mc", n.mc = 2000)), tolerance = 1e-12)
  expect_no_error(quiet(sensitivity_mnar(fm_md(cases$factor), ums = "1 + 0.5*C", n.mc = 1000)))
})

test_that("a factor mediator whose levels mice would reorder is refused", {
  expect_error(sensitivity_mnar(fm_md(imps$factor), delta = 1), "not in alphabetical order.*0/1")
  expect_error(sensitivity_mnar(fm_md(imps$factor), ums = "1 + 0.5*C"), "not in alphabetical order")
  expect_error(sensitivity_mnar(fm_md(imps$factor), delta = data.frame(M = c(0, 1))), "not in alphabetical order")
  # Before the message about a pmm target.
  d <- imps$factor$data
  d$Y[1:20] <- NA
  both <- mice::mice(d, m = 2, maxit = 1, method = c("", "", "logreg", "pmm"), seed = 6, printFlag = FALSE)
  expect_no_message(expect_error(sensitivity_mnar(fm_md(both), delta = data.frame(Y = 1, M = 1)),
    "not in alphabetical order"))
  # Not if the sweep shifts another variable.
  d <- imps$factor$data
  d$Y[1:20] <- NA
  imp <- mice::mice(d, m = 2, maxit = 1, method = c("", "", "logreg", "norm"), seed = 6, printFlag = FALSE)
  expect_no_error(quiet(sensitivity_mnar(fm_md(imp), delta = 1, target = "Y", n.mc = 500)))
})

test_that("level names that sort as equal are refused, because mice may put either first", {
  skip_if_not(capabilities("ICU"))
  same <- c("e\u0301", "\u00e9")
  old <- Sys.getlocale("LC_COLLATE")
  # testthat sorts as in the C locale, where nothing is equal.
  on.exit({
    Sys.setlocale("LC_COLLATE", old)
    icuSetCollate(locale = if (old %in% c("C", "POSIX")) "ASCII" else "default")
  })
  suppressWarnings(Sys.setlocale("LC_COLLATE", "en_US.UTF-8"))
  icuSetCollate(locale = "en_US")
  skip_if(same[1] < same[2] || same[2] < same[1])
  expect_error(sensitivity_mnar(fm_md(renamed(imps$factor, same)), delta = 1), "not in alphabetical order")
})

test_that("the sign of delta does not change for targets other than the mediator", {
  d <- fm_data
  d$M <- as.numeric(rbinom(nrow(d), 1, .5))
  d$Y <- factor(ifelse(d$Y > 0.2, "a_event", "z_none"), levels = c("z_none", "a_event"))
  d$Y[1:40] <- NA
  imp <- mice::mice(d, m = 2, maxit = 1, printFlag = FALSE, method = c("", "", "", "logreg"), seed = 6)
  md <- fm_md(imp, family_y = binomial())
  s <- suppressWarnings(sensitivity_mnar(md, delta = 1, target = "Y", n.mc = 500, seed = 9))
  # From mice itself, which offsets the first level of these unsorted ones.
  direct <- mice::mice(d, m = 2, maxit = 1, printFlag = FALSE, method = c("", "", "", "mnar.logreg"),
    blots = list(Y = list(ums = "1")), seed = 9)
  event <- function(y) mean(y == "a_event", na.rm = TRUE)
  expect_equal(s@msp, mean(vapply(direct$imp$Y, event, 0)) - event(d$Y))
  plain <- mice::mice(d, m = 2, maxit = 1, printFlag = FALSE, method = c("", "", "", "logreg"), seed = 9)
  expect_gt(abs(s@msp - (mean(vapply(plain$imp$Y, event, 0)) - event(d$Y))), 0.05)
})

test_that("a mediator that cannot be fitted stops with what to do", {
  d <- transform(fm_data, M = as_factor(M))
  with_m <- function(M) {
    imp <- imps$factor
    imp$data$M <- M
    imp
  }
  expect_error(fm_md(with_m(as.character(d$M))), "`mediator` 'M' is a character column.*factor with two levels")
  three <- factor(d$M, levels = c("z_none", "a_event", "other"))
  expect_error(fm_md(with_m(three)), "3 levels.*droplevels")
  expect_error(fm_md(with_m(factor(rep("a_event", nrow(d))))), "1 level")
  expect_error(fm_md(with_m(addNA(factor(rep("a_event", nrow(d)))))), "NA as a level")
  # The remedy in the message keeps the order of the levels.
  msg <- conditionMessage(expect_error(fm_md(with_m(addNA(d$M))), "NA as a level"))
  fixed <- eval(parse(text = regmatches(msg, regexpr("droplevels[^)]*[)]", msg))), list(x = addNA(d$M)))
  expect_identical(fixed, d$M)
  # A family that cannot be read.
  for (f in list(NULL, "binomial()", 42)) {
    expect_error(fm_md(imps$factor, family_m = f), "so its model must be binomial")
  }
  # Each remedy for regmedint works, with and without an interaction.
  expect_error(fm_md(imps$factor, engine = "regmedint"), "0/1 and use the default `family_m`, or use engine = \"glm\"")
  expect_error(fm_md(imps$factor, y = Y ~ X * M + C, family_y = binomial(), engine = "regmedint"),
    "default `family_m` and `family_y`, or.*without the interaction")
  expect_no_error(fm_md(by_hand(imps$factor), y = Y ~ X * M + C, family_m = gaussian(), engine = "regmedint"))
  for (imp in imps[c("factor", "ordered")]) {
    expect_error(fm_md(imp, family_m = gaussian()), "`family_m = binomial\\(\\)`")
    expect_error(fm_md(imp, family_m = "poisson"), "`family_m = binomial\\(\\)`")
    expect_error(fm_md(imp, family_m = gaussian(), engine = "regmedint"), "regmedint.*numeric mediator")
    for (f in list(gaussian(), binomial())) {
      expect_error(fm_md(imp, y = Y ~ X * M + C, family_m = f), "interaction.*Code it 0/1.*`family_y`.*binomial")
    }
  }
  for (f in list("binomial", binomial, binomial("probit"))) expect_no_error(fm_md(imps$factor, family_m = f))
  expect_error(fm_md(d, family_m = gaussian(), method = "ipw"), "`family_m = binomial\\(\\)`")
})

test_that("a logical mediator without missing values is fitted as 0/1, also by IPW", {
  # It stays logical in the completed data in every version of mice.
  d <- transform(fm_data, M = !is.na(M) & M == 1)
  d$Y[1:25] <- NA
  imp <- mice::mice(d, m = 2, maxit = 1, method = c("", "", "", "norm"), seed = 6, printFlag = FALSE)
  expect_type(mice::complete(imp, 1)$M, "logical")
  hand <- imp
  hand$data$M <- as.numeric(d$M)
  for (y in list(Y ~ X + M + C, Y ~ 0 + X + M + C, Y ~ X * M + C)) {
    got <- run(fm_md(imp, y = y, family_m = gaussian()))
    want <- run(fm_md(hand, y = y, family_m = gaussian()))
    expect_equal(pool(got)@tidy_table, pool(want)@tidy_table, tolerance = 1e-12)
    expect_equal(infer(got, type = "mbco"), infer(want, type = "mbco"), tolerance = 1e-12)
  }
  ipw <- function(d) pool(suppressWarnings(run(fm_md(d, method = "ipw", weight_formula = ~ X + C))))@tidy_table
  expect_equal(ipw(d), ipw(hand$data), tolerance = 1e-12)
  skip_if_not_installed("regmedint")
  rg <- function(imp) pool(run(fm_md(imp, family_m = gaussian(), engine = "regmedint")))@tidy_table
  expect_equal(rg(imp), rg(hand), tolerance = 1e-12)
})

test_that("a logical mediator with imputed values that are not binary is refused", {
  # mice 3.20.0 completes a logical column with TRUE for every value but 0.
  d <- transform(fm_data, M = M == 1)
  for (method in c("norm", "mean")) {
    imp <- suppressWarnings(mice::mice(d, m = 3, maxit = 1, method = c("", "", method, ""), seed = 6,
      printFlag = FALSE))
    for (f in list(gaussian(), binomial())) {
      expect_error(fm_md(imp, family_m = f), "logical.*imputed values other than TRUE and FALSE.*\"logreg\".*0/1")
    }
    md <- fm_md(imps$logical)
    md@data <- imp
    expect_error(run(md), "imputed values other than TRUE and FALSE")
  }
  # A method given with a name gets the same check.
  md@method <- c(x = "mi")
  expect_error(run(md), "imputed values other than TRUE and FALSE")
})

test_that("binary imputed values of a logical mediator count in every form", {
  d <- transform(fm_data, M = M == 1)
  full <- ifelse(is.na(d$M), d$X == 1, d$M)
  hand <- transform(d, M = as.numeric(full))
  a <- stats::coef(stats::lm(M ~ X + C, hand))[["X"]]
  test <- mbco_d4(list(hand, hand), Y ~ X + M + C, M ~ X + C, treatment = "X", mediator = "M")
  old <- options(scipen = -5) # as.character(1) is then "1e+00"
  on.exit(options(old))
  for (form in list(full, as.numeric(full), factor(full), factor(as.integer(full)), ifelse(full, "T", "F"))) {
    imp <- mice::mice(d, m = 2, maxit = 0, data.init = transform(d, M = form), seed = 1, printFlag = FALSE)
    fit <- few_ok(run(fm_md(imp, family_m = gaussian())))
    est <- few_ok(pool(fit))@tidy_table
    expect_equal(est$estimate[est$term == "a"], a, tolerance = 1e-12)
    expect_equal(infer(fit, type = "mbco")[["D4"]], test[["D4"]], tolerance = 1e-12)
    expect_identical(fit@source@data, imp)
  }
})

test_that("an engine given with a name gets the same checks", {
  named <- function(x) c(sel = x)
  expect_error(fm_md(imps$factor, engine = named("regmedint")), "regmedint.*numeric mediator")
  md <- fm_md(imps$factor)
  md@engine <- named("regmedint")
  expect_error(run(md), "regmedint.*numeric mediator")
  skip_if_not_installed("lavaan")
  lav <- set_md_mediation(imps$factor, model = "M ~ X + C\nY ~ M + X + C", treatment = "X", mediator = "M",
    outcome = "Y", engine = "lavaan", fit_args = list(ordered = "M"))
  lav@engine <- named("lavaan")
  expect_no_error(.mnar_check_levels(imps$factor, "M", lav))
})

test_that("a logical mediator is fitted as 0/1 in every model that takes 0/1", {
  for (y in list(Y ~ X + M + C, Y ~ X * M + C)) {
    got <- run(fm_md(imps$logical, y = y, family_m = gaussian()))
    want <- run(fm_md(by_hand(imps$logical), y = y, family_m = gaussian()))
    expect_equal(pool(got)@tidy_table, pool(want)@tidy_table, tolerance = 1e-12)
    expect_equal(infer(got, type = "mbco"), infer(want, type = "mbco"), tolerance = 1e-12)
  }
  skip_if_not_installed("regmedint")
  rg <- function(imp) pool(run(fm_md(imp, family_m = gaussian(), engine = "regmedint")))@tidy_table
  expect_equal(rg(imps$logical), rg(by_hand(imps$logical)), tolerance = 1e-12)
})

test_that("run() repeats the checks for an object changed by hand", {
  md <- fm_md(imps$factor)
  md@family_m <- gaussian()
  expect_error(run(md), "`family_m = binomial\\(\\)`")
  d <- fm_data
  d$M <- as_factor(d$M)
  ipw <- fm_md(d, method = "ipw")
  ipw@family_m <- gaussian()
  expect_error(run(ipw), "`family_m = binomial\\(\\)`")
  # Before the weight models, which would fail on a factor with one level.
  one <- fm_md(d, method = "ipw")
  one@data$M <- factor(rep("a_event", nrow(d)))
  one@data$Y[1:20] <- NA
  expect_error(run(one), "1 level")
})

test_that("MBCO tests a saved fit on the data it was fitted to", {
  # medfit accepted a factor whose coefficient was named like the mediator, here
  # by an empty level name. Without an intercept that is another model than 0/1.
  d <- data.frame(X = rep(0:1, each = 80),
    M = factor(rep(c(0, 1, 0, 1), c(60, 20, 20, 60)), levels = 0:1, labels = c("", "yes")))
  d$Y <- 2 * (1 - d$X) * (d$M == "") + rep(c(-1, 1), 80)
  d$Y[1:8] <- NA
  imp <- mice::mice(d, m = 3, method = "norm", maxit = 2, printFlag = FALSE, seed = 6)
  y <- Y ~ 0 + X + M
  fit <- run(set_md_mediation(imp, y, M ~ X, treatment = "X", mediator = "M", family_m = binomial()))
  old <- fit
  lists <- mice::complete(imp, "all")
  for (i in seq_along(lists)) S7::prop(old@per_imputation[[i]], "data") <- lists[[i]]
  want <- mbco_d4(lists, y, M ~ X, family_m = binomial(), treatment = "X", mediator = "M")
  expect_equal(infer(old, type = "mbco")[["D4"]], want[["D4"]], tolerance = 1e-12)
  expect_gt(abs(infer(fit, type = "mbco")[["D4"]] - want[["D4"]]), 1)
})

test_that("MBCO stops for a saved fit of a logical mediator with other values", {
  # mice before 3.20.0 put the codes 1 and 2 of a factor in a logical column.
  fit <- run(fm_md(imps$logical))
  m <- S7::prop(fit@per_imputation[[2L]], "data")$M
  for (other in list(m + 1, replace(m, 1, 1 - m[1]))) {
    S7::prop(fit@per_imputation[[2L]], "data")$M <- other
    expect_error(infer(fit, type = "mbco"), "other values.*run\\(\\) again")
  }
  # Rows that the models dropped do not matter.
  d <- transform(fm_data, M = M == 1)
  d$C[c(1, 50, 200)] <- NA
  pm <- mice::make.predictorMatrix(d)
  pm["M", "C"] <- 0
  imp <- mice::mice(d, m = 2, maxit = 1, method = c("", "", "logreg", ""), predictorMatrix = pm, seed = 6,
    printFlag = FALSE)
  expect_no_error(infer(few_ok(suppressWarnings(run(fm_md(imp)))), type = "mbco"))
})

test_that("missing values of the mediator stay missing", {
  for (type in names(imps)) {
    d <- imps[[type]]$data
    expect_identical(is.na(.mediator_01(d, fm_md(imps[[type]]))$M), is.na(d$M))
  }
  # Not imputed: the models drop these rows.
  imp <- mice::mice(imps$factor$data, m = 2, maxit = 1, method = "", printFlag = FALSE)
  est <- few_ok(pool(suppressWarnings(run(fm_md(imp)))))@tidy_table
  expect_equal(est$estimate[est$term == "a"], unname(stats::coef(stats::glm(M ~ X + C, binomial(), imps$factor$data))["X"]),
    tolerance = 1e-8)
})

test_that("numeric mediators are passed on untouched", {
  md <- fm_md(by_hand(imps$factor))
  d <- mice::complete(md@data, 1)
  expect_identical(.mediator_01(d, md), d)
  whole <- transform(d, M = as.integer(M))
  expect_identical(.mediator_01(whole, md), whole)
  expect_no_error(fm_md(by_hand(imps$factor), family_m = gaussian()))
})
