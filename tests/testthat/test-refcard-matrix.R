# Two articles are executed here. The engine x method x inference matrix of the
# reference card (vignettes/articles/refcard.Rmd) is compared with what the code
# does, and every message in the tables of vignettes/articles/troubleshooting.Rmd
# is produced (or found in the source of the function that raises it). Skipped
# when the articles are absent (they are .Rbuildignore'd, so R CMD check on the
# built package does not see them).

skip_if_not_installed("mice")
skip_if_not_installed("medfit")
card_path <- test_path("..", "..", "vignettes", "articles", "refcard.Rmd")
skip_if_not(file.exists(card_path), "refcard.Rmd is not part of the built package")
card <- readLines(card_path, encoding = "UTF-8")
trouble <- readLines(test_path("..", "..", "vignettes", "articles", "troubleshooting.Rmd"),
  encoding = "UTF-8")

# ---- parse the page ---------------------------------------------------------
cells <- function(line) trimws(strsplit(sub("^\\|", "", sub("\\|$", "", line)), "|", fixed = TRUE)[[1]])
section <- function(header) {
  i <- grep(paste0("^## ", header), card)
  rest <- card[(i + 1):length(card)]
  end <- grep("^## ", rest)
  rest <- if (length(end)) rest[seq_len(end[1] - 1)] else rest
  rest[grepl("^\\|", rest)][-(1:2)] # drop the header and the rule
}
matrix_rows <- section("What works where")
page_matrix <- do.call(rbind, lapply(matrix_rows, function(l) {
  x <- cells(l)
  data.frame(row = gsub("`", "", x[1]), t(ifelse(grepl("✔", x[-1]), "ok", "refused")))
}))
# Every table row of the page is a message; its first cell is the text to look for.
rows <- trouble[grepl("^\\|", trouble)]
rows <- rows[!grepl("^\\|(---| Message contains )", rows)]
catalog <- vapply(rows, function(l) {
  gsub("^`+ *| *`+$", "", sub(" *\\*\\(warning\\)\\*$", "", cells(l)[1]))
}, "", USE.NAMES = FALSE)

# ---- live behavior ----------------------------------------------------------
set.seed(1)
n <- 200
d <- data.frame(X = rbinom(n, 1, 0.5), C = rnorm(n))
d$M <- 0.5 * d$X + 0.3 * d$C + rnorm(n)
d$Y <- 0.3 * d$M + 0.2 * d$X + 0.3 * d$C + rnorm(n)
dm <- d
dm$M[sample(n, 30)] <- NA
imp <- suppressWarnings(mice::mice(dm, m = 3, method = "norm", printFlag = FALSE, seed = 1))
LMOD <- "M ~ X + C\nY ~ M + X + C"
md_of <- function(row) {
  switch(row,
    "glm, MI" = set_md_mediation(imp, Y ~ X + M + C, M ~ X + C, treatment = "X", mediator = "M"),
    "regmedint, MI" = set_md_mediation(imp, Y ~ X + M + C, M ~ X + C,
      treatment = "X", mediator = "M", engine = "regmedint"),
    "lavaan, MI" = set_md_mediation(imp, model = LMOD, treatment = "X", mediator = "M",
      outcome = "Y", engine = "lavaan"),
    "glm, IPW" = set_md_mediation(dm, Y ~ X + M + C, M ~ X + C, treatment = "X",
      mediator = "M", method = "ipw"),
    "lavaan, IPW" = set_md_mediation(dm, model = LMOD, treatment = "X", mediator = "M",
      outcome = "Y", engine = "lavaan", method = "ipw")
  )
}
works <- function(expr) {
  r <- tryCatch(suppressWarnings(expr), error = function(e) NULL)
  if (is.null(r)) "refused" else "ok"
}
live_row <- function(row) {
  md <- md_of(row)
  fit <- suppressWarnings(run(md))
  c(
    works(infer(pool(fit), type = "mc", n.mc = 1000)),
    works(infer(fit, type = "mbco")),
    works(sensitivity_mnar(md, delta = c(0, 0.5), n.mc = 500, seed = 1)),
    works(sensitivity_mnar(md, delta = c(0, 0.5), type = "mbco", seed = 1))
  )
}

test_that("the page has the five rows and the four columns it should", {
  expect_equal(nrow(page_matrix), 5L)
  expect_equal(ncol(page_matrix), 5L)
})

test_that("every cell of the matrix on the page equals what the code does", {
  for (i in seq_len(nrow(page_matrix))) {
    row <- page_matrix$row[i]
    if (row == "regmedint, MI") {
      skip_if_not_installed("regmedint")
      skip_if(utils::packageVersion("medfit") < "0.4.0", "regmedint needs medfit >= 0.4.0")
    }
    expect_equal(unname(unlist(page_matrix[i, -1])), live_row(row), info = row)
  }
})

# ---- the error and warning catalog ------------------------------------------
sep <- local({
  s <- list()
  for (k in 1:2) {
    set.seed(100 + k)
    X <- rnorm(100)
    M <- 0.5 * X + rnorm(100)
    s[[k]] <- data.frame(X = X, M = M, Y = if (k == 2) as.integer(M > 0) else rbinom(100, 1, plogis(0.8 * M)))
  }
  s
})
src <- function(f) gsub("\\\"", "\"", paste(deparse(f), collapse = "\n"), fixed = TRUE)
msg_of <- function(expr) tryCatch({ suppressWarnings(expr); "NO ERROR" }, error = function(e) conditionMessage(e))
warn_of <- function(expr) {
  rlang::local_options(rlib_warning_verbosity = "verbose")
  w <- "NO WARNING"
  withCallingHandlers(expr, warning = function(x) {
    w <<- c(w, conditionMessage(x))
    invokeRestart("muffleWarning")
  })
  paste(w, collapse = "\n")
}
mids_of <- function(d, ...) suppressWarnings(mice::mice(d, m = 2, printFlag = FALSE, seed = 1, ...))
glm_md <- function(data, formula_y = Y ~ X + M + C, formula_m = M ~ X + C, ...) {
  set_md_mediation(data, formula_y, formula_m, treatment = "X", mediator = "M", ...)
}
# `imp` with a yes/no mediator of the type that `as` makes.
binary_m <- function(as) {
  b <- imp
  b$data$M <- as(factor(ifelse(b$data$M > 0, "yes", "no")))
  b
}
lav_md <- function(fit_args = list()) {
  set_md_mediation(imp, model = LMOD, treatment = "X", mediator = "M", outcome = "Y",
    engine = "lavaan", fit_args = fit_args)
}
lat_md_of <- local({
  set.seed(51)
  n <- 150
  X <- rbinom(n, 1, 0.5)
  L <- 0.6 * X + rnorm(n)
  dl <- data.frame(X = X, m1 = L + rnorm(n, 0, 0.5), m2 = 0.8 * L + rnorm(n, 0, 0.5),
    m3 = 0.7 * L + rnorm(n, 0, 0.5))
  dl$Y <- 0.2 * X + 0.4 * L + rnorm(n)
  dl$m1[1:20] <- NA
  il <- suppressWarnings(mice::mice(dl, m = 2, maxit = 1, method = "norm", printFlag = FALSE, seed = 2))
  function(fit_args = list()) {
    set_md_mediation(il, model = "Ml =~ m1 + m2 + m3\nMl ~ X\nY ~ Ml + X", treatment = "X",
      mediator = "Ml", outcome = "Y", engine = "lavaan", fit_args = fit_args)
  }
})
triggers <- list(
  "must be a 'mids' object" = function() msg_of(glm_md(dm)),
  "must be a numeric column" = function() {
    msg_of(glm_md(mids_of(transform(dm, X = factor(X)))))
  },
  "is not a predictor in" = function() msg_of(glm_md(imp, Y ~ X + C)),
  "as a main effect" = function() msg_of(glm_md(imp, Y ~ X + exp(M) + C)),
  # mice's own message, met when mice masks missingmed's pool()
  "Argument 'object' not a list" = function() msg_of(mice::pool(run(glm_md(imp)))),
  # "still has" for one variable, "still have" for more.
  "missing values after imputation" = function() {
    meth <- mice::make.method(dm)
    meth["M"] <- ""
    warn_of(run(glm_md(mids_of(dm, method = meth))))
  },
  "No complete cases" = function() {
    msg_of(run(glm_md(transform(dm, Y = ifelse(is.na(M), Y, NA)), method = "ipw")))
  },
  "non-integer #successes" = function() {
    warn_of(run(glm_md(transform(dm, Y = as.numeric(Y > 0)), method = "ipw", family_y = binomial())))
  },
  "Unused argument in" = function() msg_of(infer(run(glm_md(imp)), type = "mc", conf.level = 0.9)),
  "Ignored for type" = function() warn_of(infer(run(glm_md(imp)), type = "mbco", level = 0.9)),
  "depends on the treatment level x" = function() {
    msg_of(infer(run(glm_md(imp, Y ~ X * M + C)), type = "mc"))
  },
  "With fewer than 5" = function() warn_of(infer(run(glm_md(imp)), type = "mc", n.mc = 500)),
  "is on the link scale" = function() {
    b <- mids_of(transform(dm, Y = as.numeric(Y > 0)))
    warn_of(infer(run(glm_md(b, family_y = binomial())), type = "mc", n.mc = 500))
  },
  "has no interval. A coefficient is NA" = function() {
    a <- mids_of(transform(dm, X2 = X))
    msg_of(infer(run(glm_md(a, Y ~ X2 + X + M, M ~ X2 + X)), type = "mc", n.mc = 500))
  },
  "MBCO does not commute with Rubin's rules" = function() {
    msg_of(infer(pool(run(glm_md(imp))), type = "mbco"))
  },
  "has no missing values, so a delta" = function() {
    msg_of(sensitivity_mnar(glm_md(imp), delta = c(0, 1), target = "C", n.mc = 500))
  },
  "is binary: its observed and imputed values are all 0/1" = function() {
    b <- mids_of(transform(dm, M = as.numeric(M > 0)))
    msg_of(sensitivity_mnar(glm_md(b, family_m = binomial()), delta = c(0, 1), n.mc = 500))
  },
  "was joined with mice::rbind()" = function() {
    joined <- mice::rbind(mids_of(dm[dm$X == 0, ]), mids_of(dm[dm$X == 1, ]))
    msg_of(sensitivity_mnar(glm_md(joined), delta = c(0, 1), n.mc = 500))
  },
  "built with maxit = 0" = function() {
    msg_of(sensitivity_mnar(glm_md(mids_of(dm, maxit = 0)), delta = c(0, 1), n.mc = 500))
  },
  "wrong for it with medfit" = function() src(missingmed:::.check_glm_offset_medfit),
  "may have destroyed them" = function() {
    far <- transform(d, Z = 20000 + rep(0:4, length.out = nrow(d)))
    fit <- run(glm_md(far, Y ~ X * M + Z + I(Z^2), M ~ X + Z + I(Z^2), method = "ipw"))
    # Without the rows of the mediator model the variance cannot be computed again.
    one <- fit@per_imputation[[1]]
    data <- one@data
    attr(data, "medfit_covariate_rows") <- NULL
    one@data <- data
    fit@per_imputation <- list(one)
    warn_of(pool(fit))
  },
  "was deprecated in missingmed" = function() {
    w <- NULL
    rlang::local_options(lifecycle_verbosity = "warning")
    try(withCallingHandlers(run(md_of("glm, MI"), m_star = 0), warning = function(x) {
      w <<- x
      invokeRestart("muffleWarning")
    }), silent = TRUE)
    expect_s3_class(w, "lifecycle_warning_deprecated")
    conditionMessage(w)
  },
  "did not converge on imputation" = function() {
    # An observed model can converge in one iteration; a latent one cannot.
    msg_of(run(lat_md_of(list(control = list(iter.max = 1)))))
  },
  "is a character column" = function() msg_of(glm_md(binary_m(as.character))),
  "only a factor with two levels can be a mediator" = function() {
    msg_of(glm_md(binary_m(function(f) factor(f, levels = c("no", "yes", "unused")))))
  },
  "so its model must be binomial" = function() msg_of(glm_md(binary_m(identity))),
  "needs a numeric mediator and normal models" = function() msg_of(glm_md(binary_m(identity), Y ~ X * M + C)),
  "engine = \"regmedint\" needs a numeric mediator" = function() {
    msg_of(glm_md(binary_m(identity), engine = "regmedint"))
  },
  "imputed values other than TRUE and FALSE" = function() {
    meth <- replace(mice::make.method(dm), "M", "norm")
    msg_of(glm_md(mids_of(transform(dm, M = M > 0), method = meth)))
  },
  "factor with NA as a level" = function() msg_of(glm_md(binary_m(function(f) addNA(f, ifany = FALSE)))),
  "may enter only as main effects" = function() msg_of(glm_md(imp, Y ~ X + M * C)),
  "needs Gaussian models with an identity link" = function() {
    msg_of(glm_md(imp, Y ~ X * M + C, family_y = binomial()))
  },
  "applies only to models with a treatment-by-" = function() {
    msg_of(infer(run(glm_md(imp)), type = "mc", treatment_level = 1))
  },
  "Unsupported SEM MBCO" = function() {
    msg_of(infer(run(lav_md(list(control = list(iter.max = 500)))), type = "mbco"))
  },
  "used other values of the logical mediator" = function() {
    fit <- run(glm_md(mids_of(transform(dm, M = M > 0)), family_m = binomial()))
    fit@per_imputation[[1]]@data$M <- 1 - fit@per_imputation[[1]]@data$M
    msg_of(infer(fit, type = "mbco"))
  },
  "are not in alphabetical order" = function() {
    b <- mids_of(transform(dm, M = factor(M > 0, levels = c(TRUE, FALSE), labels = c("yes", "no"))))
    msg_of(sensitivity_mnar(glm_md(b, family_m = binomial()), delta = c(0, 1), n.mc = 500))
  },
  "needs a treatment-by-mediator interaction" = function() {
    msg_of(infer(run(glm_md(imp)), type = "mc", effect = "int_med"))
  },
  "does not depend on the treatment level" = function() {
    msg_of(infer(run(glm_md(imp, Y ~ X * M + C)), effect = "int_med", treatment_level = 1))
  },
  "does not test `int_med`" = function() {
    msg_of(infer(run(glm_md(imp, Y ~ X * M + C)), type = "mbco", effect = "int_med"))
  },
  "does not use the robust standard errors" = function() {
    warn_of(infer(run(glm_md(imp, fit_args = list(se_type = "sandwich"))), type = "mbco"))
  },
  "model did not converge" = function() {
    msg_of(mbco_d4(list(sep[[1]], sep[[2]], sep[[1]]), Y ~ M + X, M ~ X,
      family_y = stats::binomial(), treatment = "X", mediator = "M"))
  },
  "non-finite log-likelihood" = function() src(missingmed:::.mm_glm_ll),
  "The full model did not converge or is unresolved" = function() src(missingmed:::.mm_sem_provider),
  "improper solution" = function() src(missingmed:::.mm_warn_sem),
  "has a higher likelihood than the full model" = function() src(missingmed:::.mm_check_nested),
  "MBCO inference for IPW is not yet implemented" = function() {
    msg_of(infer(suppressWarnings(run(md_of("glm, IPW"))), type = "mbco"))
  },
  "must be \"ML\"" = function() {
    msg_of(infer(suppressWarnings(run(lav_md(list(estimator = "MLR")))), type = "mbco"))
  },
  "at least 2 imputations" = function() {
    msg_of(mbco_d4(list(d), Y ~ M + X, M ~ X, treatment = "X", mediator = "M"))
  },
  "has values other than 0 and 1" = function() {
    a <- transform(d, M = stats::plogis(M))
    suppressWarnings(msg_of(mbco_d4(list(a, a), Y ~ M + X, M ~ X, family_m = stats::binomial(), treatment = "X",
      mediator = "M")))
  },
  "is imputed by several blocks" = function() {
    b <- suppressWarnings(mice::mice(dm, m = 2, maxit = 1, method = c(rep("", ncol(dm)), "pmm", "norm"),
      blocks = c(stats::setNames(as.list(names(dm)), names(dm)), list(m1 = "M", m2 = "M")),
      printFlag = FALSE, seed = 1))
    msg_of(sensitivity_mnar(glm_md(b), delta = 1))
  },
  "that the constrained model keeps" = function() {
    a <- abs(d[c("X", "M", "Y")]) + 1
    b <- a
    a$M[3] <- -1
    msg_of(mbco_d4(list(a, b), Y ~ log(M) + X, M ~ X, treatment = "X", mediator = "M"))
  },
  "is mostly rounding error" = function() {
    far <- transform(d, M = 1e6 + M)
    msg_of(mbco_d4(list(far, far), Y ~ X + M + I(M^2) + I(M^3), M ~ X, treatment = "X", mediator = "M"))
  },
  "is too close to a combination of the other terms" = function() {
    far <- transform(d, M = 1e12 + M)
    msg_of(mbco_d4(list(far, far), Y ~ X * M, M ~ X, treatment = "X", mediator = "M"))
  },
  "The MBCO test leaves out" = function() {
    far <- transform(d, C = 2026 + 0.4 * C)
    warn_of(mbco_d4(list(far, far), Y ~ X + M + C + I(C^2) + I(C^3) + I(C^4), M ~ X,
      treatment = "X", mediator = "M"))
  },
  "changes when the imputations are stacked" = function() {
    msg_of(mbco_d4(list(d, d), Y ~ X + M + offset(scale(C)), M ~ X, treatment = "X", mediator = "M"))
  },
  "depends on other rows, such as a lag" = function() {
    lag1 <- function(x) c(NA, x[-length(x)])
    msg_of(mbco_d4(list(d, d), Y ~ X + M + lag1(C), M ~ X, treatment = "X", mediator = "M"))
  },
  "is not a special case of the full model" = function() {
    f <- transform(d, X = factor(X), A = factor(rep(1:4, 50)), B = factor(rep(1:5, 40)))
    msg_of(mbco_d4(list(f, f), Y ~ X + M, M ~ 0 + X:C + X:A + A:B, treatment = "X", mediator = "M"))
  },
  "fits every row of a treatment group exactly" = function() {
    exact <- transform(d, M = ifelse(X == 1, 1, M))
    msg_of(suppressWarnings(mbco_d4(list(exact, exact), Y ~ X + M, M ~ X, treatment = "X",
      mediator = "M", variance = "by_treatment")))
  },
  "Under ariv = \"fixed\"" = function() src(missingmed:::.mm_d4_pool),
  "not available for method = \"ipw\"" = function() {
    msg_of(sensitivity_mnar(md_of("glm, IPW"), delta = c(0, 0.5)))
  },
  "sensitivity rung" = function() src(sensitivity_mnar),
  "rung(s) failed" = function() src(sensitivity_mnar),
  "cannot have an offset()" = function() {
    msg_of(run(glm_md(dm, method = "ipw", weight_formula = ~ X + offset(C))))
  },
  "must be a string, such as" = function() {
    msg_of(run(glm_md(imp, fit_args = list(se_type = quote(robust)))))
  },
  "undefined terms of the models in different rows" = function() {
    a <- transform(d, C = replace(abs(C), 1:60, NA))
    fit <- suppressWarnings(run(glm_md(mids_of(a, method = "norm"), Y ~ X + M + log(C), M ~ X + log(C))))
    msg_of(suppressWarnings(infer(fit, type = "mbco")))
  },
  "was left unimputed by mice()" = function() {
    left <- mids_of(dm, method = replace(mice::make.method(dm), "M", ""))
    msg_of(sensitivity_mnar(glm_md(left), delta = 1))
  },
  "is computed from other variables" = function() {
    a <- transform(dm, S = 2 * M)
    passive <- mids_of(a, method = c(X = "", C = "", M = "~I(S / 2)", Y = "", S = "norm"))
    msg_of(sensitivity_mnar(glm_md(passive), delta = 1))
  },
  "`target` is required" = function() {
    msg_of(sensitivity_mnar(lat_md_of(), delta = c(0, 0.5), n.mc = 500))
  }
)

test_that("every message on the page has a trigger, and every trigger a message", {
  expect_setequal(catalog, names(triggers))
})

test_that("every message in the catalog is what the code raises", {
  for (m in intersect(catalog, names(triggers))) {
    got <- triggers[[m]]()
    expect_true(grepl(m, got, fixed = TRUE), info = m)
  }
})
