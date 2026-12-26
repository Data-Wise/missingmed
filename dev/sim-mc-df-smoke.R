# Checks 1 to 4 of docs/specs/PLAN-mc-interval-df-2026-12-26.md, section 6.
#   Rscript dev/sim-mc-df-smoke.R            all checks
#   Rscript dev/sim-mc-df-smoke.R 1 defs     only the named ones (defs, 1, 2, 3, 4)
# Env: SIM_INSTALLED=1 uses the installed missingmed; SMOKE_CORES (default 4).
source("dev/sim-mc-df-lib.R")
suppressMessages(if (nzchar(Sys.getenv("SIM_INSTALLED"))) library(missingmed) else pkgload::load_all(".", quiet = TRUE))
args <- commandArgs(TRUE); if (!length(args)) args <- c("defs", "1", "2", "3", "4")
cores <- as.integer(Sys.getenv("SMOKE_CORES", "4"))
cells <- mc_cells_ready()
BIG <- 200000L     # draws in checks 1 to 3, so that 2% of the width is far above Monte Carlo error
failed <- character(0)
report <- function(id, ok, txt) {
  cat(sprintf("%-8s %s  %s\n", id, if (isTRUE(ok)) "PASS" else "FAIL", txt))
  if (!isTRUE(ok)) failed <<- c(failed, id)
}
lap <- function(x, f, ...) {
  r <- parallel::mclapply(x, f, ..., mc.cores = cores)
  bad <- vapply(r, inherits, NA, "try-error")
  if (any(bad)) stop("replication failed: ", r[bad][[1]])
  r
}
first_m <- function(imp, m) {
  imp$imp <- lapply(imp$imp, function(x) if (NCOL(x) >= m) x[, seq_len(m), drop = FALSE] else x)
  imp$m <- m
  imp
}
# The real pipeline on a mids object.
real_pool <- function(imp, block) {
  fy <- if (block == "B") Y ~ X + M + X:M else Y ~ X + M
  pool(run(set_md_mediation(imp, fy, M ~ X, treatment = "X", mediator = "M",
    family_y = if (block == "C") stats::binomial() else stats::gaussian(), conf_int = TRUE)))
}
zu <- function(n) list(z = matrix(stats::rnorm(2 * n), n), u = stats::runif(n))
cat("missingmed", format(utils::packageVersion("missingmed")), "| medfit", format(utils::packageVersion("medfit")),
  "| RMediation", format(utils::packageVersion("RMediation")), "| mice", format(utils::packageVersion("mice")), "\n")

if ("defs" %in% args) {
  eff <- sum(lengths(lapply(cells$block[cells$block != "anchor"], mc_levels)))
  report("defs", nrow(cells) == 19 && eff == 20, sprintf("%d cells, %d effects outside the anchor", nrow(cells), eff))
  big <- lap(seq_len(19), function(i) {
    cl <- cells[i, ]; cl$n <- 4e5; set.seed(i); d <- mc_gen(cl)
    f <- mc_fit(d$full, cl$block)
    c(miss = mean(is.na(d$obs$M)) - cl$miss,
      missY = if (cl$block %in% c("B", "C")) mean(is.na(d$obs$Y)) else mean(is.na(d$obs$Y)) - cl$miss,
      truth = max(abs(f$est[1] * f$est[-1] - mc_truth(cl))), inc = mean(!stats::complete.cases(d$obs)))
  })
  big <- do.call(rbind, big)
  report("defs", max(abs(big[, 1:2])) < .005 && max(big[, "truth"]) < .01, sprintf(
    "n = 4e5: missing shares within %.4f, effects within %.4f of the truth; incomplete rows in block A %.2f",
    max(abs(big[, 1:2])), max(big[, "truth"]), big[1, "inc"]))
  if (requireNamespace("medsim", quietly = TRUE)) {   # the manuscript's generator, same seed
    cl <- cells[18, ]
    set.seed(5); mine <- mc_gen(cl)$obs
    set.seed(5); theirs <- medsim::medsim_scenario_missing("x", list(a = cl$a, b = cl$b, cp = CP, sd_M = 1, sd_Y = 1),
      mechanism = "MAR", prop = .25, target = c("M", "Y"))$data_generator(cl$n)
    report("defs", isTRUE(all.equal(mine, theirs[names(mine)], check.attributes = FALSE)),
      "anchor data identical to medsim's generator, same seed")
  } else cat("defs     SKIP  medsim not installed: anchor generator not compared\n")
}

if ("1" %in% args) for (i in c(4L, 13L, 15L)) {   # A n = 100, B, C n = 200, both paths non-zero
  cl <- cells[i, ]
  r <- do.call(rbind, lap(seq_len(50), function(s) {
    set.seed(7000 + s); d <- mc_gen(cl); imp <- mc_impute(d$obs, cl); g <- zu(BIG)
    mine <- mc_analyze(mice::complete(imp, "all"), d$full, cl$block, g$z, g$u, ms = c(3, 20))
    do.call(rbind, lapply(c(3, 20), function(m) {
      res <- real_pool(first_m(imp, m), cl$block)
      do.call(rbind, lapply(seq_along(mc_levels(cl$block)), function(e) {
        x <- mc_levels(cl$block)[e]
        ci <- suppressWarnings(as.numeric(unlist(if (cl$block == "B") {
          infer(res, type = "mc", n.mc = BIG, treatment_level = x)$CI
        } else infer(res, type = "mc", n.mc = BIG)$CI)))
        q <- res@pooled@estimates; k <- function(w) mine[[paste0("e", e, ".m", m, ".", w)]]
        L <- q[["b"]] + if (cl$block == "B") x * q[["theta3"]] else 0
        tt <- res@tidy_table
        c(est = abs(q[["a"]] * L - k("est")),
          end = max(abs(ci - c(k("normal.lo"), k("normal.hi")))) / diff(ci),
          tp = max(abs(ci - c(k("tpath.lo"), k("tpath.hi")))) / diff(ci), m = m,
          df = max(abs(tt$df[match("a", tt$term)] / k("df_a") - 1),
            if (x == 0) abs(tt$df[match("b", tt$term)] / k("df_L") - 1)))
      }))
    }))
  }))
  report("1", max(r[, "est"]) < 1e-8 && max(r[, "end"]) < .02 && max(r[, "df"], na.rm = TRUE) < 1e-6, sprintf(
    "block %-2s 50 datasets, m = 3 and 20: estimates differ by <= %.1e, endpoints by <= %.2f%% of the width, df by <= %.1e",
    cl$block, max(r[, "est"]), 100 * max(r[, "end"]), max(r[, "df"], na.rm = TRUE)))
  # Positive control: the comparison must be able to tell the two methods apart.
  report("1", max(r[r[, "m"] == 3, "tp"]) > .02, sprintf(
    "block %-2s control: t-path is told apart from infer() (differs by up to %.0f%% of the width at m = 3)",
    cl$block, 100 * max(r[r[, "m"] == 3, "tp"])))
}

if ("2" %in% args) {
  cl <- cells[4, ]
  r <- do.call(rbind, lap(seq_len(20), function(s) {
    set.seed(8000 + s); d <- mc_gen(cl); imp <- first_m(mc_impute(d$obs, cl), 5); g <- zu(BIG)
    f <- lapply(mice::complete(imp, "all"), mc_fit, block = "A")
    E <- do.call(rbind, lapply(f, `[[`, "est")); V <- do.call(rbind, lapply(f, `[[`, "var"))
    p <- mc_pool(E, V, mc_dfcom(cl$n, "A"))
    tt <- real_pool(imp, "A")@tidy_table; tt <- tt[match(c("a", "b"), tt$term), ]
    gap <- function(method) {
      q <- apply(mc_draws(method, p, E, V, g$z, g$u), 2, stats::quantile, c(.025, .975))
      max(abs(q - rbind(tt$conf_low, tt$conf_high)) / rep(tt$conf_high - tt$conf_low, each = 2))
    }
    c(tpath = gap("tpath"), normal = gap("normal"))
  }))
  report("2", max(r[, "tpath"]) < .02 && max(r[, "normal"]) > .02, sprintf(
    "single paths, m = 5: t-path within %.2f%% of pool()'s interval; control, normal draws are off by up to %.1f%%",
    100 * max(r[, "tpath"]), 100 * max(r[, "normal"])))
}

if ("3" %in% args) {
  cl <- cells[13, ]
  r <- unlist(lap(seq_len(20), function(s) {
    set.seed(8500 + s); d <- mc_gen(cl); comp <- mice::complete(mc_impute(d$obs, cl), "all")
    flip <- function(x) { x$X <- 1 - x$X; x }
    g1 <- zu(BIG); g2 <- zu(BIG)
    r1 <- mc_analyze(comp, d$full, "B", g1$z, g1$u, ms = 5)
    r2 <- mc_analyze(lapply(comp, flip), flip(d$full), "B", g2$z, g2$u, ms = 5)
    lim <- function(r, e) unname(r[paste0("e", e, ".m5.tpath.", c("lo", "hi"))])
    max(vapply(1:2, function(e) max(abs(lim(r1, e) + rev(lim(r2, 3 - e)))) / diff(lim(r1, e)), 0))
  }))
  report("3", max(r) < .02, sprintf("X recoded as 1 - X: interval reversed, within %.2f%% of its width", 100 * max(r)))
}

if ("4" %in% args) {
  # The pilot of issue #160 with its own seeds. Its log saved these medians of df.
  pilot <- function(i, m, seed_m = 3) {
    set.seed(1000 * seed_m + i)
    n <- 100; X <- stats::rnorm(n); M <- .5 * X + stats::rnorm(n); Y <- .5 * M + stats::rnorm(n)
    d <- data.frame(X, M, Y); d$M[stats::runif(n) < .5] <- NA
    imp <- mice::mice(d, m = m, method = "norm", printFlag = FALSE)
    g <- zu(N_DRAWS)
    r <- mc_analyze(mice::complete(imp, "all"), data.frame(X, M, Y), "A", g$z, g$u, ms = m)
    k <- function(w) r[[paste0("e1.m", m, ".", w)]]
    c(df_a = k("df_a"), df_b = k("df_L"), est = k("est"), cover = k("normal.lo") <= .25 && .25 <= k("normal.hi"),
      tcover = k("tpath.lo") <= .25 && .25 <= k("tpath.hi"),
      real = if (i <= 25) { q <- real_pool(imp, "A")@pooled@estimates; q[["a"]] * q[["b"]] } else NA)
  }
  same <- function(r) abs(stats::median(r[, "df_a"]) - 9.648256) < 5e-6 && abs(stats::median(r[, "df_b"]) - 10.55852) < 5e-5
  r <- do.call(rbind, lap(seq_len(1000), pilot, m = 3))
  report("4", same(r) && max(abs(r[, "est"] - r[, "real"]), na.rm = TRUE) < 1e-10 && abs(mean(r[, "cover"]) - .917) <= .005,
    sprintf("pilot, 1,000 datasets: median df %.6f and %.5f (saved 9.648256, 10.55852); coverage normal %.3f (saved 0.917), t-path %.3f",
      stats::median(r[, "df_a"]), stats::median(r[, "df_b"]), mean(r[, "cover"]), mean(r[, "tcover"])))
  w <- do.call(rbind, lap(seq_len(1000), pilot, m = 5))
  report("4", !same(w), "control: 5 imputations instead of 3 is caught")
}
if (length(failed)) stop("FAILED: ", paste(unique(failed), collapse = ", "), call. = FALSE)
cat("all requested checks passed\n")
