# Shared pieces of the Monte Carlo interval simulation, issue #160
# (docs/specs/PLAN-mc-interval-df-2026-12-26.md). Sourced by sim-mc-df-smoke.R,
# sim-mc-df-hopper.R and sim-mc-df-combine.R. Not part of the package build.
#
# The fits and Rubin's rules are written out here for speed; the smoke test
# compares them with the real run(), pool() and infer().

MS <- c(3L, 5L, 10L, 20L)          # numbers of imputations; the first m of 20
METHODS <- c("normal", "tpath", "tmin", "stacked", "rescaled", "within")
N_DRAWS <- 20000L
CP <- .14                          # direct effect of X

# ---- Cells (section 4 of the plan; cell index = row) -------------------------
mc_cells <- function() {
  row <- function(block, n, miss, a, b, theta3 = 0, maxit) {
    data.frame(block = block, n = n, miss = miss, a = a, b = b, theta3 = theta3,
      maxit = maxit, stringsAsFactors = FALSE)
  }
  A <- do.call(rbind, lapply(c(50, 100, 500), function(n) {
    row("A", n, .40, c(0, .39, .39), c(.39, 0, .39), maxit = 10)
  }))
  cells <- rbind(A,
    row("A-light", 500, .20, .39, .39, maxit = 10),
    row("B", 500, .50, c(0, .39, .39), c(.39, -.3, .39), theta3 = .3, maxit = 1),
    row("C", 200, .50, c(0, .39), .39, maxit = 1),
    row("C", 500, .50, c(0, .39), .39, maxit = 1),
    # Manuscript: 25% missing on each of M and Y, mice's default maxit
    row("anchor", 500, .25, c(.39, 0), c(0, .39), maxit = 5))
  cells$cell <- seq_len(nrow(cells))
  cells
}

# Treatment levels at which the effect a (b + theta3 x) is reported.
mc_levels <- function(block) if (block == "B") c(0, 1) else 0
mc_truth <- function(cl) cl$a * (cl$b + cl$theta3 * mc_levels(cl$block))

# Intercept g0 with E plogis(g0 + 0.7 X) = miss.
mc_intercept <- function(block, miss) {
  share <- if (block == "B") {
    function(g) mean(stats::plogis(g + .7 * c(0, 1)))
  } else {
    function(g) stats::integrate(function(x) stats::plogis(g + .7 * x) * stats::dnorm(x),
      -10, 10, rel.tol = 1e-10)$value
  }
  stats::uniroot(function(g) share(g) - miss, c(-10, 10), tol = 1e-10)$root
}

# ---- Data and imputation ------------------------------------------------------
mc_gen <- function(cl) {
  n <- cl$n
  X <- if (cl$block == "B") stats::rbinom(n, 1, .5) else stats::rnorm(n)
  M <- cl$a * X + stats::rnorm(n)
  eta <- cl$b * M + CP * X + cl$theta3 * X * M
  Y <- if (cl$block == "C") stats::rbinom(n, 1, stats::plogis(eta)) else eta + stats::rnorm(n)
  full <- data.frame(X = X, M = M, Y = Y)
  # Anchor: medsim_amputate(mechanism = "MAR", target = c("M", "Y"), prop = .25),
  # unit slope on X standardized in the sample, intercept solved in the sample.
  p <- if (cl$block == "anchor") {
    z <- (X - mean(X)) / stats::sd(X)
    g <- stats::uniroot(function(g) mean(stats::plogis(g + z)) - cl$miss, c(-50, 50), tol = 1e-10)$root
    stats::plogis(g + z)
  } else {
    stats::plogis(cl$g0 + .7 * X)
  }
  d <- full
  d$M[stats::runif(n) < p] <- NA
  if (cl$block %in% c("A", "A-light", "anchor")) d$Y[stats::runif(n) < p] <- NA
  list(full = full, obs = d)
}

# mids with m imputations. Block B imputes M separately in each treatment group.
mc_impute <- function(d, cl, m = 20L) {
  imp1 <- function(x, ...) {
    mice::mice(x, m = m, maxit = cl$maxit, method = "norm", printFlag = FALSE, ...)
  }
  if (cl$block != "B") return(imp1(d))
  # X is constant within a group, so it is left out of the predictors there.
  pred <- matrix(0, 3, 3, dimnames = list(names(d), names(d)))
  pred["M", "Y"] <- 1
  mice::rbind(imp1(d[d$X == 0, ], predictorMatrix = pred), imp1(d[d$X == 1, ], predictorMatrix = pred))
}

# ---- One completed dataset: a, and L(x) = b + theta3 x at each level ----------
# Returns c(a, L...) and their variances. a and L come from separate models, so
# their within-imputation covariance is zero, as in medfit.
mc_fit <- function(d, block, levels = mc_levels(block)) {
  fm <- stats::lm.fit(cbind(1, d$X), d$M)
  va <- sum(fm$residuals^2) / fm$df.residual * chol2inv(fm$qr$qr)[2, 2]
  if (block == "B") {
    fy <- stats::lm.fit(cbind(1, d$X, d$M, d$X * d$M), d$Y)
    V <- sum(fy$residuals^2) / fy$df.residual * chol2inv(fy$qr$qr)
    L <- fy$coefficients[[3]] + fy$coefficients[[4]] * levels
    vL <- V[3, 3] + levels^2 * V[4, 4] + 2 * levels * V[3, 4]
  } else if (block == "C") {
    fy <- suppressWarnings(stats::glm.fit(cbind(1, d$X, d$M), d$Y, family = stats::binomial()))
    if (!fy$converged || max(abs(fy$coefficients)) > 15) stop("logistic fit failed")
    L <- fy$coefficients[[3]]; vL <- chol2inv(fy$qr$qr)[3, 3]
  } else {
    fy <- stats::lm.fit(cbind(1, d$X, d$M), d$Y)
    L <- fy$coefficients[[3]]
    vL <- sum(fy$residuals^2) / fy$df.residual * chol2inv(fy$qr$qr)[3, 3]
  }
  list(est = c(fm$coefficients[[2]], L), var = c(va, vL))
}

# Complete-data df of (a, L), as .pool_wald() sets them.
mc_dfcom <- function(n, block) c(n - 2, switch(block, B = n - 4, C = Inf, n - 3))

# Barnard & Rubin (1999), in the form .pool_wald() uses.
mc_br_df <- function(var_b, var_tot, m, dfcom) {
  lambda <- (1 + 1 / m) * var_b / var_tot
  tmp <- (1 - lambda) * (1 + dfcom) * dfcom
  ifelse(is.infinite(dfcom), (m - 1) / lambda^2,
    (m - 1) * tmp / ((dfcom + 3) * (m - 1) + lambda^2 * tmp))
}

# Rubin's rules for the pair (a, L). E, V: m x 2 estimates and variances.
mc_pool <- function(E, V, dfcom) {
  m <- nrow(E); U <- colMeans(V); B <- stats::cov(E)
  Tm <- diag(U) + (1 + 1 / m) * B
  list(m = m, est = colMeans(E), U = U, B = B, T = Tm,
    df = mc_br_df(diag(B), diag(Tm), m, dfcom))
}

# ---- Draws --------------------------------------------------------------------
# z: n x 2 independent standard normals; u: n uniforms (chi-square of t-min).
# Returns the two columns of path draws for one method.
mc_draws <- function(method, p, E, V, z, u) {
  se <- sqrt(diag(p$T)); r <- p$T[1, 2] / prod(se)
  zc <- cbind(z[, 1], r * z[, 1] + sqrt(1 - r^2) * z[, 2])
  scale2 <- function(w, s) cbind(p$est[1] + s[1] * w[, 1], p$est[2] + s[2] * w[, 2])
  switch(method,
    normal = scale2(zc, se),
    tpath = scale2(cbind(mc_z2t(zc[, 1], p$df[1]), mc_z2t(zc[, 2], p$df[2])), se),
    tmin = {
      nu <- min(p$df)
      scale2(zc * sqrt(nu / stats::qchisq(u, nu)), se)
    },
    stacked = {
      k <- rep_len(seq_len(p$m), nrow(z))
      cbind(E[k, 1] + sqrt(V[k, 1]) * z[, 1], E[k, 2] + sqrt(V[k, 2]) * z[, 2])
    },
    rescaled = scale2(z, sqrt(p$U * (1 + (1 + 1 / p$m) * mean(diag(p$B) / p$U)))),
    within = scale2(z, sqrt(p$U)),
    stop("unknown method ", method))
}

# Normal scores to t scores with the same probability. The lower tail is used on
# both sides, so large scores keep their precision.
mc_z2t <- function(z, df) {
  if (is.infinite(df)) return(z)
  -sign(z) * stats::qt(stats::pnorm(-abs(z)), df)
}

mc_ci <- function(draws) {
  stats::quantile(draws[, 1] * draws[, 2], c(.025, .975), names = FALSE)
}

# ---- One replication ----------------------------------------------------------
# A named numeric vector: per effect e and number of imputations m, the limits of
# every method, the point estimate and both df; then the complete-data limits and
# the share of incomplete rows.
mc_one <- function(cl, seed, n_draws = N_DRAWS) {
  set.seed(seed)
  dat <- mc_gen(cl)
  comp <- mice::complete(mc_impute(dat$obs, cl), "all")
  z <- matrix(stats::rnorm(2 * n_draws), n_draws); u <- stats::runif(n_draws)
  mc_analyze(comp, dat$full, cl$block, z, u, incomplete = mean(!stats::complete.cases(dat$obs)))
}

mc_analyze <- function(comp, full, block, z, u, ms = MS, incomplete = NA_real_) {
  fits <- lapply(comp, mc_fit, block = block)
  est <- do.call(rbind, lapply(fits, `[[`, "est")); var <- do.call(rbind, lapply(fits, `[[`, "var"))
  n <- nrow(full); dfcom <- mc_dfcom(n, block)
  f0 <- mc_fit(full, block)
  out <- c(incomplete = incomplete)
  for (e in seq_len(ncol(est) - 1L)) {
    j <- c(1L, 1L + e)
    s0 <- sqrt(f0$var[j]); e0 <- f0$est[j]
    lim0 <- function(w) mc_ci(cbind(e0[1] + s0[1] * w[, 1], e0[2] + s0[2] * w[, 2]))
    cc <- c(lim0(z), lim0(cbind(mc_z2t(z[, 1], dfcom[1]), mc_z2t(z[, 2], dfcom[2]))))
    names(cc) <- paste0("e", e, ".m0.", c("complete.lo", "complete.hi", "completet.lo", "completet.hi"))
    out <- c(out, cc)
    for (m in ms) {
      E <- est[seq_len(m), j]; V <- var[seq_len(m), j]
      p <- mc_pool(E, V, dfcom)
      lim <- vapply(METHODS, function(k) {
        tryCatch(mc_ci(mc_draws(k, p, E, V, z, u)), error = function(err) c(NA_real_, NA_real_))
      }, numeric(2))
      v <- c(lim, prod(p$est), p$df)
      names(v) <- paste0("e", e, ".m", m, ".",
        c(paste0(rep(METHODS, each = 2), c(".lo", ".hi")), "est", "df_a", "df_L"))
      out <- c(out, v)
    }
  }
  out
}

mc_seed <- function(cell, rep) 100000 * cell + rep

# Cells with the missingness intercept filled in.
mc_cells_ready <- function() {
  cells <- mc_cells()
  cells$g0 <- mapply(function(b, m) if (b == "anchor") NA_real_ else mc_intercept(b, m),
    cells$block, cells$miss)
  cells
}
