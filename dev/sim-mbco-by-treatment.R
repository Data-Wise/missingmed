# Type I error of mbco_d4(variance = "by_treatment") after imputing each treatment group
# separately with mice, against variance = "equal" and HC3 errors.
# Run from the package root:
#   Rscript dev/sim-mbco-by-treatment.R cells                       list the cells
#   Rscript dev/sim-mbco-by-treatment.R <cell> <seeds to skip> <datasets> <file.rds>
#   Rscript dev/sim-mbco-by-treatment.R summary <folder> <datasets per cell>
# Limits, fixed before the run: at most 6% rejections when the smaller group has a median of at
# least 20 complete rows, at most 7.5% below that, and none for the "within" and "skew" cells.
args <- commandArgs(TRUE)
K <- 20L
design <- data.frame(
  n = c(300, 300, 300, 300, 500, 100, 100, 100),
  share = c(.2, .2, .5, .2, .1, .5, .2, .2),
  sd1 = c(2, .5, 2, 1, 2, 1, 2, 1),
  sd0 = c(.5, 2, .5, 1, .5, 1, .5, 1)
)
cells <- merge(expand.grid(d = seq_len(nrow(design)), null = c("a", "b"), xm = c(FALSE, TRUE),
  miss = c(.25, .4), kind = "normal", stringsAsFactors = FALSE), cbind(d = seq_len(nrow(design)), design))
extra <- merge(expand.grid(d = c(1, 2, 3, 4), null = c("a", "b"), xm = FALSE, miss = .25,
  kind = c("within", "skew"), stringsAsFactors = FALSE), cbind(d = seq_len(nrow(design)), design))
cells <- rbind(cells, extra)
cells <- cells[order(cells$kind != "normal", cells$kind, cells$d, cells$xm, cells$null, cells$miss), ]
rownames(cells) <- NULL

gen <- function(z, n = z$n, cut = NULL) {
  X <- rbinom(n, 1, z$share)
  C <- rnorm(n)
  s <- ifelse(X == 1, z$sd1, z$sd0)
  if (z$kind == "within") s <- s * exp(.4 * C - .08)
  e <- if (z$kind == "skew") function(k) (rchisq(k, 3) - 3) / sqrt(6) else rnorm
  a <- if (z$null == "a") 0 else .5
  b <- if (z$null == "b") 0 else .3
  M <- a * X + .3 * C + s * e(n)
  Y <- .2 * X + b * M + (if (z$xm) b else 0) * X * M + .2 * C + s * e(n)
  d <- data.frame(X, C, M, Y)
  # M is missing at random given X and Y; `cut` gives the wanted share.
  lp <- .5 * X + .5 * Y
  if (is.null(cut)) return(uniroot(function(k) mean(plogis(k + lp)) - z$miss, c(-15, 15))$root)
  d$M[runif(n) < plogis(cut + lp)] <- NA
  d
}

if (identical(args[1], "cells")) {
  print(cells)
} else if (identical(args[1], "summary")) {
  out <- lapply(seq_len(nrow(cells)), function(j) {
    f <- list.files(args[2], paste0("^", j, "-.*rds$"), full.names = TRUE)
    r <- do.call(rbind, lapply(f, readRDS))
    if (length(unique(r$seed)) != as.integer(args[3]) || anyDuplicated(r$seed)) stop("cell ", j, " is incomplete")
    ok <- !is.na(r$by)
    data.frame(cell = j, cells[j, c("kind", "n", "share", "sd1", "sd0", "xm", "null", "miss")],
      rows = median(r$rows), stopped = sum(!ok), warned = round(mean(r$warned[ok]), 2),
      equal = 100 * mean(r$equal[ok] < .05), by = 100 * mean(r$by[ok] < .05),
      hc3 = 100 * mean(r$hc3[ok] < .05), mcse = 100 * sqrt(.05 * .95 / sum(ok)))
  })
  out <- do.call(rbind, out)
  out$limit <- ifelse(out$kind != "normal", NA, ifelse(out$rows >= 20, 6, 7.5))
  out$met <- out$by <= out$limit
  options(width = 200)
  print(transform(out, equal = round(equal, 2), by = round(by, 2), hc3 = round(hc3, 2), mcse = round(mcse, 2)),
    row.names = FALSE)
  cat("\nmcse: Monte Carlo error of a 5% rate, in points\nCells with a limit:", sum(!is.na(out$met)), " met:", sum(out$met, na.rm = TRUE), "\n")
} else {
  library(S7)
  `%||%` <- function(x, y) if (is.null(x)) y else x
  for (f in c("MbcoMIResult", "mbco_groups", "mbco_mi")) source(file.path("R", paste0(f, ".R")))
  z <- cells[as.integer(args[1]), ]
  set.seed(20261229)
  cut <- gen(z, 1e6)
  fy <- if (z$xm) Y ~ X * M + C else Y ~ X + M + C
  g <- gaussian()
  hc3 <- function(f, v, L) {
    p <- length(all.vars(f))
    q <- vapply(L, function(d) {
      m <- lm(f, d)
      x <- model.matrix(m)
      B <- solve(crossprod(x))
      c(coef(m)[[v]], (B %*% crossprod(x * (resid(m) / (1 - hatvalues(m)))) %*% B)[v, v])
    }, numeric(2))
    T <- mean(q[2, ]) + (1 + 1 / K) * var(q[1, ])
    lambda <- (1 + 1 / K) * var(q[1, ]) / T
    nu0 <- nrow(L[[1]]) - p
    df <- 1 / (lambda^2 / (K - 1) + 1 / ((nu0 + 1) / (nu0 + 3) * nu0 * (1 - lambda)))
    2 * pt(-abs(mean(q[1, ])) / sqrt(T), df)
  }
  one <- function(seed) {
    set.seed(seed)
    d <- gen(z, cut = cut)
    rows <- min(table(factor(d$X, 0:1)[!is.na(d$M)]))
    res <- data.frame(seed, rows, equal = NA_real_, by = NA_real_, hc3 = NA_real_, warned = NA, error = "")
    tryCatch({
      L <- replicate(K, d, simplify = FALSE)
      for (x in 0:1) {
        r <- which(d$X == x)
        if (anyNA(d$M[r])) {
          imp <- mice::mice(d[r, c("C", "M", "Y")], m = K, maxit = 1, method = "norm", printFlag = FALSE)
          for (i in seq_len(K)) L[[i]]$M[r] <- mice::complete(imp, i)$M
        }
      }
      fit <- function(v) .mm_d4_mbco(L, fy, M ~ X + C, g, g, "X", "M", variance = v, observed = d)[["p"]]
      equal <- fit("equal")
      warned <- FALSE
      by <- withCallingHandlers(fit("by_treatment"), warning = function(w) {
        warned <<- TRUE
        invokeRestart("muffleWarning")
      })
      res$equal <- equal
      res$by <- by
      res$warned <- warned
      # Joint significance of both paths; not defined here for the two terms of an X:M model.
      if (!z$xm) res$hc3 <- max(hc3(M ~ X + C, "X", L), hc3(fy, "M", L))
    }, error = function(e) res$error <<- conditionMessage(e))
    res
  }
  saveRDS(do.call(rbind, lapply(as.integer(args[2]) + seq_len(as.integer(args[3])), one)), args[4])
}
