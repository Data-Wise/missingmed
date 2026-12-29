# Maximum log-likelihood of a linear model with one error variance per treatment
# group (`by`). For a fixed ratio of the two variances the model is a weighted
# regression, so the likelihood is a curve in that one ratio. The curve can have
# several peaks: every peak on a fine grid is refined, and the highest is kept.
.mm_group_ll <- function(formula, d, by, branch, model) {
  mf <- stats::model.frame(formula, data = d, na.action = stats::na.omit)
  omitted <- attr(mf, "na.action")
  g <- d[[by]]
  if (length(omitted)) g <- g[-omitted]
  g <- g == unique(g)[1L]
  y <- stats::model.response(mf)
  if (!is.null(dim(y)) || !(is.numeric(y) || is.logical(y))) {
    stop("the response of the ", model, " model must be one numeric variable.", call. = FALSE)
  }
  y <- as.numeric(y)
  off <- stats::model.offset(mf)
  if (!is.null(off)) y <- y - off
  x <- stats::model.matrix(attr(mf, "terms"), mf)
  n <- c(sum(g), sum(!g))
  # Residuals of each group's own regression. If they are all zero, that group's
  # variance can shrink without limit and the likelihood has no maximum.
  own <- c(
    sum(stats::lm.fit(x[g, , drop = FALSE], y[g])$residuals^2),
    sum(stats::lm.fit(x[!g, , drop = FALSE], y[!g])$residuals^2)
  )
  if (any(n == 0L) || any(sqrt(own / n) <= 1e-10 * max(abs(y)))) {
    stop("the ", branch, " ", model, " model fits every row of a treatment group exactly, so ",
      "that group has no error variance to estimate. The group is too small, or the ", model,
      " is constant in it. Use variance = \"equal\".", call. = FALSE)
  }
  peak <- function(ratio) {
    s2 <- c(1, ratio)
    old <- -Inf
    for (i in seq_len(5000L)) {
      e <- stats::lm.wfit(x, y, ifelse(g, 1 / s2[1L], 1 / s2[2L]))$residuals
      s2 <- c(sum(e[g]^2), sum(e[!g]^2)) / n
      ll <- -sum(n * (log(2 * pi * s2) + 1)) / 2
      if (ll - old < 1e-10 * abs(ll)) return(ll)
      old <- ll
    }
    NA_real_
  }
  ll <- vapply(.mm_variance_ratios(x, y, g, n, own), peak, 0)
  if (!all(is.finite(ll))) {
    stop("the ", branch, " ", model, " model with one variance per group did not converge.",
      call. = FALSE)
  }
  max(ll)
}

# Ratios of the second group's variance to the first's near every peak of the
# likelihood. In coordinates that diagonalize both groups' cross-products, the
# residual sums of squares are explicit functions of the ratio.
.mm_variance_ratios <- function(x, y, g, n, own) {
  y <- stats::lm.fit(x, y)$residuals
  q <- qr(x)
  z <- qr.Q(q)[, seq_len(q$rank), drop = FALSE]
  e <- eigen(crossprod(z[g, , drop = FALSE]), symmetric = TRUE)
  z <- z %*% e$vectors
  l1 <- colSums(z[g, , drop = FALSE]^2)
  l2 <- colSums(z[!g, , drop = FALSE]^2)
  b1 <- drop(crossprod(z[g, , drop = FALSE], y[g]))
  b2 <- drop(crossprod(z[!g, , drop = FALSE], y[!g]))
  curve <- function(theta) {
    vapply(theta, function(t) {
      # Weights 1 and exp(-t), scaled so that the larger is 1.
      w <- if (t > 0) c(1, exp(-t)) else c(exp(t), 1)
      b <- (w[1L] * b1 + w[2L] * b2) / (w[1L] * l1 + w[2L] * l2)
      rss <- c(sum(y[g]^2) - 2 * sum(b * b1) + sum(b^2 * l1),
        sum(y[!g]^2) - 2 * sum(b * b2) + sum(b^2 * l2))
      -sum(n * log(pmax(rss, own))) / 2
    }, 0)
  }
  # At a peak the ratio equals that of the groups' mean squared residuals, and
  # neither can be below its own regression's or above its limit on the other's.
  most <- function(own_b, l, lo, b_own, yy) {
    b <- ifelse(lo > 1e-12, own_b / pmax(lo, 1e-12), b_own / pmax(l, 1e-12))
    yy - 2 * sum(b * b_own) + sum(b^2 * l)
  }
  top <- c(most(b2, l1, l2, b1, sum(y[g]^2)), most(b1, l2, l1, b2, sum(y[!g]^2)))
  top <- pmax(top, own)
  range <- log(c(own[2L] / top[1L], top[2L] / own[1L]) * n[1L] / n[2L]) + c(-1, 1)
  theta <- seq(range[1L], range[2L], length.out = max(50L, ceiling(diff(range) / 0.05)))
  v <- curve(theta)
  k <- length(v)
  inner <- which(v >= c(-Inf, v[-k]) & v >= c(v[-1L], -Inf))
  # A flat stretch gives neighboring grid points; one start is enough for each.
  inner <- inner[c(TRUE, diff(inner) > 1L)]
  exp(theta[inner])
}

# Refuse what `variance = "by_treatment"` cannot handle, and warn about a small
# group. `observed` is the data before imputation, or NULL if it is not known;
# then the rows of the first completed dataset are counted.
.mm_check_groups <- function(implist, formula_y, formula_m, family_y, family_m, by,
                             observed = NULL) {
  g <- as.character(implist[[1L]][[by]])
  if (length(unique(g)) != 2L || anyNA(g)) {
    stop("`variance = \"by_treatment\"` needs a treatment with exactly two values.", call. = FALSE)
  }
  if (!all(vapply(implist, function(d) identical(as.character(d[[by]]), g), NA)) || anyNA(observed[[by]])) {
    stop("`variance = \"by_treatment\"` needs a treatment without imputed values.", call. = FALSE)
  }
  fams <- list(family_m, family_y)
  gauss <- vapply(fams, function(f) identical(f$family, "gaussian"), NA)
  if (!any(gauss)) {
    stop("`variance = \"by_treatment\"` applies to normal models only, and neither the ",
      "mediator nor the outcome has one.", call. = FALSE)
  }
  if (any(vapply(fams[gauss], function(f) !identical(f$link, "identity"), NA))) {
    stop("`variance = \"by_treatment\"` needs the identity link.", call. = FALSE)
  }
  d <- if (is.null(observed)) implist[[1L]] else observed
  # Rows that both models can use; a term such as log(C) can lose more than NA.
  used <- lapply(list(formula_y, formula_m), function(f) {
    stats::complete.cases(suppressWarnings(stats::model.frame(f, d, na.action = stats::na.pass)))
  })
  rows <- min(table(factor(as.character(d[[by]]), unique(g))[used[[1L]] & used[[2L]]]))
  if (rows < 20L) {
    warning("The smaller treatment group has only ", rows, " complete rows. With so few, ",
      "`variance = \"by_treatment\"` can reject a true null somewhat too often.", call. = FALSE)
  }
  invisible(TRUE)
}
