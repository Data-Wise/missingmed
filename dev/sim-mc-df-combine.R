# Combine the Monte Carlo interval simulation and apply the rules of
# docs/specs/PLAN-mc-interval-df-2026-12-26.md, section 5.
#   Rscript dev/sim-mc-df-combine.R <task-dir> [table.csv]
#   Rscript dev/sim-mc-df-combine.R --selftest   check 7: planted results, every row of the action table
source("dev/sim-mc-df-lib.R")
LIMIT <- .065; DECIDING_M <- c(5, 10, 20); N_COMPARE <- 60
Z_BOUND <- stats::qnorm(1 - .05 / N_COMPARE)          # one-sided, Bonferroni
FAIL_BAR <- .01; BIAS_BAR <- .25
MANUSCRIPT <- c("18" = .059, "19" = .0425)            # saved rates of `mc`, n = 500, 2,000 replications
upper <- function(p, n) p + Z_BOUND * sqrt(p * (1 - p) / n)

# ---- Task files -> one row per (cell, effect, m, method) ----------------------
summarize_cell <- function(x) {
  cl <- x$cl; R <- x$res; truth <- mc_truth(cl); planned <- x$reps
  rows <- list()
  for (e in seq_along(truth)) for (m in c(0, MS)) {
    pre <- paste0("e", e, ".m", m, ".")
    ref <- R[, paste0("e", e, ".m0.complete.hi")] - R[, paste0("e", e, ".m0.complete.lo")]
    nm <- R[, paste0("e", e, ".m", max(m, 3), ".normal.lo")] > truth[e] | R[, paste0("e", e, ".m", max(m, 3), ".normal.hi")] < truth[e]
    for (k in if (m == 0) c("complete", "completet") else METHODS) {
      lo <- R[, paste0(pre, k, ".lo")]; hi <- R[, paste0(pre, k, ".hi")]
      ok <- is.finite(lo) & is.finite(hi); miss <- (lo > truth[e] | hi < truth[e])
      w <- hi - lo
      d <- if (m > 0) miss[ok] - nm[ok]                # paired difference from normal
      est <- if (m > 0) R[, paste0(pre, "est")]
      rows[[length(rows) + 1L]] <- data.frame(cell = cl$cell, block = cl$block, n = cl$n, miss = cl$miss,
        a = cl$a, b = cl$b, theta3 = cl$theta3, level = mc_levels(cl$block)[e], truth = truth[e],
        m = m, method = k, reps = sum(ok), failed = 1 - sum(ok) / planned, error = mean(miss[ok]),
        below = mean(hi[ok] < truth[e]), above = mean(lo[ok] > truth[e]),
        excludes_zero = mean(lo[ok] > 0 | hi[ok] < 0),
        diff_normal = if (m > 0) mean(d) else NA, diff_se = if (m > 0) stats::sd(d) / sqrt(sum(ok)) else NA,
        width = stats::median(w[ok]), width_iqr = stats::IQR(w[ok]), width_vs_complete = stats::median((w / ref)[ok]),
        bias_sd = if (m > 0) (mean(est) - truth[e]) / stats::sd(est) else NA,
        df_a = if (m > 0) stats::median(R[, paste0(pre, "df_a")]) else NA,
        df_L = if (m > 0) stats::median(R[, paste0(pre, "df_L")]) else NA,
        incomplete = mean(R[, "incomplete"]), stringsAsFactors = FALSE)
    }
  }
  do.call(rbind, rows)
}

# ---- Rules --------------------------------------------------------------------
# A failing effect in a cell with too many failed fits or too much bias cannot
# decide alone; if only such effects fail, the verdict is "flagged".
verdict <- function(tab, method, ms = DECIDING_M) {
  x <- tab[tab$method == method & tab$m %in% ms & tab$block != "anchor", ]
  bad <- is.na(x$error) | upper(x$error, x$reps) > LIMIT
  flag <- x$failed > FAIL_BAR | abs(x$bias_sd) > BIAS_BAR | is.na(x$bias_sd)
  list(verdict = if (any(bad & !flag)) "fails" else if (any(bad)) "flagged" else "passes",
    cells = x[bad, c("cell", "block", "n", "a", "b", "level", "m", "error", "reps", "failed", "bias_sd")])
}
action <- function(tab) {
  vn <- verdict(tab, "normal")$verdict; vt <- verdict(tab, "tpath")$verdict
  if (vn == "passes") "KEEP NORMAL DRAWS"
  else if (vn == "fails" && vt == "passes") "SWITCH TO T-PATH"
  else "RETURN TO THE AUTHOR"
}

check5 <- function(tab) {
  x <- tab[tab$block == "anchor" & tab$m == 20 & tab$method == "normal", ]
  old <- MANUSCRIPT[as.character(x$cell)]
  se <- sqrt(old * (1 - old) / 2000 + x$error * (1 - x$error) / x$reps)
  data.frame(cell = x$cell, ours = x$error, manuscript = unname(old), z = unname((x$error - old) / se))
}

report <- function(tab) {
  pct <- function(p) sprintf("%.1f%%", 100 * p)
  if (any(tab$block == "anchor")) {
    c5 <- check5(tab); cat("CHECK 5, anchor cells against the manuscript (|z| <= 3):",
      if (all(abs(c5$z) <= 3)) "PASS" else "FAIL", "\n"); print(c5, row.names = FALSE, digits = 3)
  }
  if (all(tab$block == "anchor")) return(invisible(tab))
  w <- verdict(tab, "within")$verdict; n3 <- verdict(tab, "normal", 3)$verdict
  cat("CHECK 6: within-only", w, "; normal at 3 imputations", n3, ":",
    if (w == "fails" && n3 == "fails") "PASS" else "FAIL", "\n\n")
  cat("ERROR RATES OVER THE EFFECTS OUTSIDE THE ANCHOR (target 5%)\n")
  x <- tab[tab$block != "anchor", ]
  s <- do.call(rbind, lapply(split(x, list(x$method, x$m), drop = TRUE), function(d) data.frame(method = d$method[1],
    m = d$m[1], mean = pct(mean(d$error)), min = pct(min(d$error)), max = pct(max(d$error)),
    over_limit = sum(upper(d$error, d$reps) > LIMIT), width_vs_complete = round(stats::median(d$width_vs_complete), 3),
    failed_max = pct(max(d$failed)), bias_max = round(max(abs(d$bias_sd)), 3))))
  print(s[order(s$m, s$method), ], row.names = FALSE)
  for (k in c("normal", "tpath")) {
    v <- verdict(tab, k); cat("\n", k, "at 5, 10 and 20:", v$verdict, "\n"); if (nrow(v$cells)) print(v$cells, row.names = FALSE, digits = 3)
  }
  cat("\nACTION:", action(tab), "\n")
  invisible(tab)
}

# ---- Check 7 ------------------------------------------------------------------
# Synthetic replications through the same summary code: a method's interval misses
# the truth in exactly the wanted share of replications.
selftest <- function() {
  cells <- mc_cells(); R <- 2000                       # exact shares, so few replications suffice
  mk <- function(rate, drop = function(...) 0, bias = function(...) 0) {
    do.call(rbind, lapply(1:17, function(i) {
      cl <- cells[i, ]; tr <- mc_truth(cl); r <- list(incomplete = rep(.5, R))
      for (e in seq_along(tr)) for (m in c(0, MS)) {
        for (k in if (m == 0) c("complete", "completet") else METHODS) {
          bad <- seq_len(R) <= round(R * rate(k, m, i, e)); side <- rep_len(c(-1, 1), R)
          lo <- tr[e] - 1 + ifelse(bad, side * 5, 0); hi <- lo + 2
          lo[seq_len(R) > R * (1 - drop(k, m, i))] <- NA
          r[[paste0("e", e, ".m", m, ".", k, ".lo")]] <- lo; r[[paste0("e", e, ".m", m, ".", k, ".hi")]] <- hi
        }
        if (m > 0) {
          r[[paste0("e", e, ".m", m, ".est")]] <- tr[e] + bias(i) + as.vector(scale(seq_len(R)))
          r[[paste0("e", e, ".m", m, ".df_a")]] <- r[[paste0("e", e, ".m", m, ".df_L")]] <- rep(9, R)
        }
      }
      t <- summarize_cell(list(cl = cl, res = do.call(cbind, r), reps = R)); t$reps <- t$reps * 5   # as if 10,000
      t
    }))
  }
  base <- function(k, m, i, e) if (k == "within") .15 else if (k == "normal" && m == 3) .08 else .05
  one <- function(k0, p, m0 = 5, i0 = 11, e0 = 2) function(k, m, i, e) {
    if (k == k0 && m == m0 && i == i0 && e == e0) p else base(k, m, i, e)
  }
  both <- function(k, m, i, e) if (k %in% c("normal", "tpath") && m == 5 && i == 1) .08 else base(k, m, i, e)
  expect <- function(txt, got, want) {
    if (!identical(got, want)) stop("selftest: ", txt, ": got ", got, ", wanted ", want, call. = FALSE)
    cat("ok  ", txt, "->", got, "\n")
  }
  t0 <- mk(base)
  expect("rates are recovered", isTRUE(all.equal(t0$error[t0$method == "within"][1], .15)), TRUE)
  expect("all fine", action(t0), "KEEP NORMAL DRAWS")
  expect("normal passes, t-path fails", action(mk(one("tpath", .08))), "KEEP NORMAL DRAWS")
  expect("normal fails in one effect (second level of block B)", action(mk(one("normal", .08))), "SWITCH TO T-PATH")
  expect("normal fails at 20 only", action(mk(one("normal", .08, 20, 17, 1))), "SWITCH TO T-PATH")
  expect("both fail", action(mk(both)), "RETURN TO THE AUTHOR")
  expect("a rate of 5.75% passes", action(mk(one("normal", .0575))), "KEEP NORMAL DRAWS")
  expect("a rate of 5.80% does not", action(mk(one("normal", .058))), "SWITCH TO T-PATH")
  expect("failure at 3 only does not decide", action(mk(one("normal", .2, 3))), "KEEP NORMAL DRAWS")
  expect("a failing cell with 2% failed fits cannot decide alone",
    action(mk(one("normal", .08), drop = function(k, m, i) if (i == 11) .02 else 0)), "RETURN TO THE AUTHOR")
  expect("nor one with large bias", action(mk(one("normal", .08), bias = function(i) if (i == 11) .4 else 0)), "RETURN TO THE AUTHOR")
  expect("within-only fails", verdict(t0, "within")$verdict, "fails")
  cat("selftest passed\n")
}

args <- commandArgs(TRUE)
if ("--selftest" %in% args) {
  selftest()
} else if (length(args)) {
  fs <- list.files(args[1], "^cell.*\\.rds$", full.names = TRUE); stopifnot(length(fs) > 0)
  tk <- lapply(fs, readRDS)
  byc <- split(tk, vapply(tk, function(x) x$cl$cell, 0L))
  ver <- unique(do.call(rbind, lapply(tk, `[[`, "versions")))
  cat(length(fs), "task files,", round(sum(vapply(tk, `[[`, 0, "secs")) / 3600, 1), "core hours;",
    paste(colnames(ver), ver[1, ], collapse = ", "), "\n"); if (nrow(ver) > 1) stop("mixed package versions")
  tab <- do.call(rbind, lapply(byc, function(p) {
    rep <- unlist(lapply(p, `[[`, "rep")); stopifnot(!anyDuplicated(rep))
    summarize_cell(list(cl = p[[1]]$cl, res = do.call(rbind, lapply(p, `[[`, "res")), reps = sum(vapply(p, `[[`, 0L, "reps"))))
  }))
  err <- do.call(rbind, lapply(tk, function(x) if (nrow(x$errors)) cbind(cell = x$cl$cell, x$errors)))
  cat("failed replications:", if (is.null(err)) 0 else nrow(err), "\n"); if (!is.null(err)) print(utils::head(table(err$cell, substr(err$message, 1, 60))))
  planned <- vapply(byc, function(p) sum(vapply(p, `[[`, 0L, "reps")), 0L)
  only_anchor <- all(names(byc) %in% c("18", "19"))
  if (any(planned != 10000) || !(only_anchor && length(byc) == 2 || length(byc) == 19)) {
    cat(sprintf("INCOMPLETE: %d of 19 cells, %d to %d replications. Nothing below decides anything.\n", length(byc), min(planned), max(planned)))
  }
  rownames(tab) <- NULL
  report(tab)
  if (length(args) > 1) {
    num <- vapply(tab, is.double, NA); tab[num] <- lapply(tab[num], signif, 5)
    utils::write.csv(tab, args[2], row.names = FALSE); cat("wrote", args[2], nrow(tab), "rows\n")
  }
}
