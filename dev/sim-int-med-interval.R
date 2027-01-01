# Coverage of the 95% t-draws interval for int_med = a * theta3 after multiple imputation (0.15.0, change B).
# Imputation, Rubin's rules, the degrees of freedom and the draws are written out here, without missingmed, mice or
# RMediation, so this also checks the formulas. M is missing at random given X and Y; it is imputed from the normal
# regression of M on Y within each treatment group, which is the right model for Y ~ X * M.
# Usage: Rscript dev/sim-int-med-interval.R [datasets per setting] [cores]
args <- as.integer(commandArgs(TRUE))
nrep <- if (length(args) > 0) args[1] else 2000L
cores <- if (length(args) > 1) args[2] else 8L

ols <- function(X, y) {
  xxi <- chol2inv(chol(crossprod(X)))
  b <- drop(xxi %*% crossprod(X, y))
  df <- length(y) - ncol(X)
  s2 <- sum((y - X %*% b)^2) / df
  list(b = b, xxi = xxi, s2 = s2, df = df)
}
impute <- function(M, X, Y) { # proper Bayesian draw, by group
  for (x in 0:1) {
    o <- X == x & !is.na(M)
    u <- X == x & is.na(M)
    if (!any(u)) next
    f <- ols(cbind(1, Y[o]), M[o])
    s2 <- f$s2 * f$df / rchisq(1, f$df)
    b <- f$b + drop(t(chol(f$xxi * s2)) %*% rnorm(2))
    M[u] <- b[1] + b[2] * Y[u] + rnorm(sum(u), sd = sqrt(s2))
  }
  M
}
rubin_df <- function(lambda, m, dfcom) { # Barnard and Rubin (1999)
  old <- (m - 1) / lambda^2
  obs <- (dfcom + 1) / (dfcom + 3) * dfcom * (1 - lambda)
  old * obs / (old + obs)
}
one <- function(seed, n, m, a, th, sdy) {
  set.seed(seed)
  X <- rbinom(n, 1, 0.5)
  M <- a * X + rnorm(n)
  Y <- 0.3 * M + 0.2 * X + th * X * M + rnorm(n, sd = sdy)
  M[runif(n) < plogis(-0.9 + 0.5 * drop(scale(Y)) + 0.3 * X)] <- NA
  Q <- matrix(0, m, 2)
  U <- matrix(0, m, 2)
  for (i in seq_len(m)) {
    Mi <- impute(M, X, Y)
    fm <- ols(cbind(1, X), Mi)
    fy <- ols(cbind(1, X, Mi, X * Mi), Y)
    Q[i, ] <- c(fm$b[2], fy$b[4])
    U[i, ] <- c(fm$s2 * fm$xxi[2, 2], fy$s2 * fy$xxi[4, 4])
  }
  est <- colMeans(Q)
  B <- cov(Q)
  V <- diag(colMeans(U)) + (1 + 1 / m) * B
  lambda <- (1 + 1 / m) * diag(B) / diag(V)
  df <- c(rubin_df(lambda[1], m, n - 2), rubin_df(lambda[2], m, n - 4))
  z <- matrix(rnorm(2e4), ncol = 2) %*% chol(cov2cor(V))
  d <- vapply(1:2, function(j) est[j] + sqrt(V[j, j]) * qt(pnorm(z[, j]), df[j]), numeric(1e4))
  ci <- quantile(d[, 1] * d[, 2], c(0.025, 0.975), names = FALSE)
  c(cover = ci[1] <= a * th && a * th <= ci[2], width = diff(ci), above = ci[1] > a * th, below = ci[2] < a * th, bias = prod(est) - a * th)
}
paths <- list(c(0, 0.4), c(0.5, 0), c(0.5, 0.4), c(0, 0))
grid <- expand.grid(n = c(100, 300), m = c(5, 20), path = 1:4)
cat("datasets per setting:", nrep, "\n")
for (j in seq_len(nrow(grid))) {
  p <- paths[[grid$path[j]]]
  o <- do.call(rbind, parallel::mclapply(seq_len(nrep) + 1e6 * j, one,
    n = grid$n[j], m = grid$m[j], a = p[1], th = p[2], sdy = 1, mc.cores = cores))
  cat(sprintf("n = %d, m = %2d, a = %.1f, theta3 = %.1f: coverage %.3f (MC SE %.3f), interval above %.3f, below %.3f, width %.2f, bias %.3f\n",
    grid$n[j], grid$m[j], p[1], p[2], mean(o[, "cover"]), sd(o[, "cover"]) / sqrt(nrow(o)),
    mean(o[, "above"]), mean(o[, "below"]), mean(o[, "width"]), mean(o[, "bias"])))
}
