# Which draws for the fits that dev/sim-mc-df-*.R left out (issue #160): lavaan and
# Poisson fits under multiple imputation, and IPW fits (one dataset, m = 1).
#   Rscript dev/sim-mc-df-other.R check            fast code against the real pipeline
#   Rscript dev/sim-mc-df-other.R                  one SLURM task (cells x PARTS)
#   Rscript dev/sim-mc-df-other.R combine <dir> [csv]
# `df` is always what pool() reports; `alt` uses the residual df n - p as the
# complete-data df where pool() uses Inf (lavaan, Poisson).
source("dev/sim-mc-df-lib.R")
eff <- function(a, b) data.frame(a = a, b = b)
grid <- function(kind, ns, e) do.call(rbind, lapply(ns, function(n) cbind(kind = kind, n = n, e)))
cells <- rbind(
  grid("lavaan", c(50, 100, 500), eff(c(0, .39, .39), c(.39, 0, .39))),
  grid("poisson", c(100, 500), eff(c(0, .39, .39), c(.3, 0, .3))),
  grid("ipw", c(50, 100, 200, 500), eff(c(.39, .39), c(0, .39))))
cells$cell <- seq_len(nrow(cells))
g50 <- mc_intercept("A", .5); g40 <- mc_intercept("A", .4); g30 <- mc_intercept("A", .3)
hide <- function(v, X, g) { v[stats::runif(length(v)) < stats::plogis(g + .7 * X)] <- NA; v }

gen <- function(cl) {
  X <- stats::rnorm(cl$n); M <- cl$a * X + stats::rnorm(cl$n); eta <- .14 * X + cl$b * M
  Y <- if (cl$kind == "poisson") stats::rpois(cl$n, exp(.2 + eta)) else eta + stats::rnorm(cl$n)
  full <- d <- data.frame(X, M, Y)
  d$M <- hide(M, X, c(lavaan = g40, poisson = g50, ipw = g30)[[cl$kind]])
  if (cl$kind == "lavaan") d$Y <- hide(Y, X, g40)
  list(full = full, obs = d)
}
fit1 <- function(d, kind) {
  n <- nrow(d)
  if (kind == "poisson") {
    fm <- stats::lm.fit(cbind(1, d$X), d$M)
    fy <- stats::glm.fit(cbind(1, d$X, d$M), d$Y, family = stats::poisson())
    if (!fy$converged) stop("Poisson fit failed")
    return(list(est = c(fm$coefficients[[2]], fy$coefficients[[3]]),
      var = c(sum(fm$residuals^2) / (n - 2) * chol2inv(fm$qr$qr)[2, 2], chol2inv(fy$qr$qr)[3, 3])))
  }
  f <- mc_fit(d, "A")
  f$var <- f$var * c((n - 2) / n, (n - 3) / n)     # maximum likelihood divides by n
  f
}
one <- function(cl, seed) {
  set.seed(seed); dat <- gen(cl); n <- cl$n
  lims <- function(p, z) unlist(lapply(p, function(q) mc_ci(mc_draws(q$k, q$p, NULL, NULL, z, NULL))))
  if (cl$kind == "ipw") {
    res <- pool(run(set_md_mediation(dat$obs, Y ~ X + M, M ~ X, treatment = "X", mediator = "M", method = "ipw")))
    k <- c("a", "b"); tt <- res@tidy_table
    p <- list(est = unname(res@pooled@estimates[k]), T = unname(res@pooled@vcov[k, k]), df = tt$df[match(k, tt$term)])
    z <- matrix(stats::rnorm(2 * N_DRAWS), N_DRAWS)
    v <- lims(list(list(k = "normal", p = p), list(k = "tpath", p = p)), z)
    names(v) <- paste0("m1.", c("normal.lo", "normal.hi", "tpath.lo", "tpath.hi"))
    return(c(v, m1.est = prod(p$est), m1.df_a = p$df[1], m1.df_L = p$df[2]))
  }
  comp <- mice::complete(mice::mice(dat$obs, m = 20, maxit = if (cl$kind == "lavaan") 10 else 1,
    method = "norm", printFlag = FALSE), "all")
  z <- matrix(stats::rnorm(2 * N_DRAWS), N_DRAWS)
  f <- lapply(comp, fit1, kind = cl$kind)
  E <- do.call(rbind, lapply(f, `[[`, "est")); V <- do.call(rbind, lapply(f, `[[`, "var"))
  dfc <- if (cl$kind == "lavaan") c(Inf, Inf) else c(n - 2, Inf)
  f0 <- fit1(dat$full, cl$kind); p0 <- list(est = f0$est, T = diag(f0$var))
  out <- stats::setNames(lims(list(list(k = "normal", p = p0)), z), c("m0.normal.lo", "m0.normal.hi"))
  out <- c(out, m0.est = prod(f0$est), m0.df_a = Inf, m0.df_L = Inf)
  for (m in MS) {
    i <- seq_len(m); p <- mc_pool(E[i, ], V[i, ], dfc); q <- mc_pool(E[i, ], V[i, ], c(n - 2, n - 3))
    v <- lims(list(list(k = "normal", p = p), list(k = "tpath", p = p), list(k = "tpath", p = q)), z)
    names(v) <- paste0(rep(c("normal", "tpath", "alt"), each = 2), c(".lo", ".hi"))
    v <- c(v, est = prod(p$est), df_a = p$df[1], df_L = p$df[2]); names(v) <- paste0("m", m, ".", names(v))
    out <- c(out, v)
  }
  out
}

args <- commandArgs(TRUE)
if (!length(args) || args[1] == "check") {
  suppressMessages(if (nzchar(Sys.getenv("SIM_INSTALLED"))) library(missingmed) else pkgload::load_all(".", quiet = TRUE))
}
if (identical(args[1], "check")) {
  for (i in c(3, 6, 12)) for (s in 1:3) {
    cl <- cells[i, ]; set.seed(s); imp <- mice::mice(gen(cl)$obs, m = 5, method = "norm", printFlag = FALSE)
    md <- if (cl$kind == "lavaan") {
      set_md_mediation(imp, treatment = "X", mediator = "M", outcome = "Y", engine = "lavaan",
        model = "M ~ a*X\nY ~ b*M + cp*X\nab := a*b")
    } else set_md_mediation(imp, Y ~ X + M, M ~ X, treatment = "X", mediator = "M", family_y = stats::poisson())
    res <- pool(run(md)); tt <- res@tidy_table; tt <- tt[match(c("a", "b"), tt$term), ]
    f <- lapply(mice::complete(imp, "all"), fit1, kind = cl$kind)
    p <- mc_pool(do.call(rbind, lapply(f, `[[`, "est")), do.call(rbind, lapply(f, `[[`, "var")),
      if (cl$kind == "lavaan") c(Inf, Inf) else c(cl$n - 2, Inf))
    gap <- c(max(abs(tt$estimate - p$est)), max(abs(tt$std_error / sqrt(diag(p$T)) - 1)), max(abs(tt$df / p$df - 1)))
    cat(cl$kind, cl$n, "estimate, SE, df differ by", signif(gap, 2), if (all(gap < 1e-4)) "PASS" else "FAIL", "\n")
  }
} else if (identical(args[1], "combine")) {
  fs <- list.files(args[2], "\\.rds$", full.names = TRUE); tk <- lapply(fs, readRDS)
  tab <- do.call(rbind, lapply(split(tk, vapply(tk, function(x) x$cl$cell, 0L)), function(ps) {
    R <- do.call(rbind, lapply(ps, `[[`, "res")); cl <- ps[[1]]$cl; tr <- cl$a * cl$b
    k <- sub("\\.lo$", "", grep("\\.lo$", colnames(R), value = TRUE))
    do.call(rbind, lapply(k, function(j) {
      m <- sub("\\..*", "", j); lo <- R[, paste0(j, ".lo")]; hi <- R[, paste0(j, ".hi")]; e <- R[, paste0(m, ".est")]
      data.frame(cl, m = as.integer(sub("m", "", m)), method = sub(".*\\.", "", j), reps = nrow(R),
        failed = sum(vapply(ps, function(p) length(p$errors), 0L)), error = mean(lo > tr | hi < tr),
        width = stats::median(hi - lo), bias_sd = (mean(e) - tr) / stats::sd(e),
        df_a = stats::median(R[, paste0(m, ".df_a")]), df_b = stats::median(R[, paste0(m, ".df_L")]))
    }))
  }))
  rownames(tab) <- NULL
  if (length(args) > 2) utils::write.csv(tab, args[3], row.names = FALSE)
  w <- stats::reshape(tab[c("kind", "n", "a", "b", "m", "method", "error")], idvar = c("kind", "n", "a", "b", "m"),
    timevar = "method", direction = "wide")
  print(w[order(w$kind, w$m, w$n), ], row.names = FALSE, digits = 3)
  cat("tasks", length(fs), "failed replications", sum(unique(tab[c("cell", "failed")])$failed), "largest |bias_sd|", max(abs(tab$bias_sd)), "\n")
} else {
  out <- Sys.getenv("SIM_OUT"); dir.create(out, showWarnings = FALSE); parts <- as.integer(Sys.getenv("PARTS", "10"))
  reps <- as.integer(Sys.getenv("REPS", "10000")); t <- as.integer(Sys.getenv("SLURM_ARRAY_TASK_ID", "1"))
  cl <- cells[(t - 1) %/% parts + 1, ]; k <- (t - 1) %% parts
  r <- lapply(which(seq_len(reps) %% parts == k), function(s) {
    tryCatch(suppressWarnings(one(cl, mc_seed(100 + cl$cell, s))), error = conditionMessage)
  })
  ok <- vapply(r, is.numeric, NA)
  saveRDS(list(cl = cl, res = do.call(rbind, r[ok]), errors = unlist(r[!ok])), file.path(out, sprintf("c%02d_%02d.rds", cl$cell, k)))
  cat("cell", cl$cell, cl$kind, "part", k, "ok", sum(ok), "failed", sum(!ok), utils::head(unlist(r[!ok]), 1), "\n")
}
