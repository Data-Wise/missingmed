# Maximum log-likelihood of a linear model with one error variance per treatment
# group (`by`). For a fixed ratio of the two variances the model is a weighted
# regression, so the likelihood is a curve in that one ratio. The curve can have
# several peaks: every peak on a fine grid is refined, and the highest is kept.
.mm_group_ll <- function(design, d, by, branch, model) {
  g <- as.character(d[[by]]) # as in .mm_check_groups()
  if (length(design$omitted)) g <- g[-design$omitted]
  g <- g == unique(g)[1L]
  y <- design$y
  if (NCOL(y) > 1L || !(is.numeric(y) || is.logical(y))) {
    stop("the response of the ", model, " model must be one numeric variable.", call. = FALSE)
  }
  refuse_exact <- function() {
    stop("the ", branch, " ", model, " model fits every row of a treatment group exactly, so ",
      "that group has no error variance to estimate. The group is too small, or the ", model,
      " is constant in it, or varies too little for its size to tell from rounding. ",
      "Use variance = \"equal\".", call. = FALSE)
  }
  y <- as.numeric(y)
  off <- design$offset
  # Rounding of the stored values themselves, a few units in the last place.
  stored <- 4 * .Machine$double.eps * max(abs(c(y, off)))
  if (!is.null(off)) y <- y - off
  if (design$intercept) y <- y - mean(y)
  x <- design$x
  n <- c(sum(g), sum(!g))
  if (any(n == 0L)) {
    stop("the ", branch, " ", model, " model has no usable rows in one treatment group, so that ",
      "group has no error variance to estimate. Use variance = \"equal\".", call. = FALSE)
  }
  # Work with orthonormal columns and the residuals of the ordinary regression, so
  # that large means or scales do not cost accuracy. The tolerance is glm()'s.
  big <- max(abs(y))
  q <- qr(x, tol = 1e-11)
  # Digits lost to columns that are nearly combinations of others, as with a large mean.
  used <- seq_len(q$rank)
  lost <- max(1, sqrt(colSums(x^2))[q$pivot[used]] / abs(diag(q$qr))[used])
  x <- qr.Q(q)[, seq_len(q$rank), drop = FALSE]
  if (q$rank) y <- y - drop(x %*% crossprod(x, y))
  # If the columns of a group fit it exactly, its variance can shrink without limit and
  # the likelihood has no maximum. This uses the group's own columns, because one that is
  # tiny here can still be large in the other group.
  exact <- vapply(list(g, !g), function(rows) {
    z <- design$x[rows, , drop = FALSE]
    size <- apply(abs(z), 2L, max)
    z <- sweep(z[, size > 0, drop = FALSE], 2L, size[size > 0], "/")
    left <- y[rows]
    if (ncol(z)) {
      # LAPACK, because qr() can overflow with 20 or more columns that are constant here.
      q <- qr(z, LAPACK = TRUE)
      own <- abs(diag(q$qr))
      basis <- qr.Q(q)[, own > 1e-11 * own[1L], drop = FALSE]
      left <- left - drop(basis %*% crossprod(basis, left))
    }
    sqrt(mean(left^2)) <= stored + 1e-14 * big
  }, NA)
  if (any(exact)) refuse_exact()
  # Rotate the columns so that they are orthogonal within each group too. `s1` and
  # `s2` are then their lengths in the two groups, with s1^2 + s2^2 = 1.
  if (q$rank) {
    x <- x %*% svd(x[g, , drop = FALSE], nu = 0L, nv = q$rank)$v
    # Lengths near 1 in the first group are equal to rounding error while those in the
    # second group differ, so these columns are separated there.
    j <- colSums(x[g, , drop = FALSE]^2) > 0.5
    if (any(j)) x[, j] <- x[, j] %*% svd(x[!g, j, drop = FALSE], nu = 0L, nv = sum(j))$v
  }
  own <- function(rows) {
    size <- sqrt(colSums(x[rows, , drop = FALSE]^2))
    size[size < 1e-11] <- 0
    k <- size > 0
    fit <- stats::lm.fit(sweep(x[rows, k, drop = FALSE], 2L, size[k], "/"), y[rows])
    coef <- numeric(length(size))
    coef[k] <- fit$coefficients
    # Rounding error alone leaves residuals of about this size.
    list(size = size, coef = coef, rss = sum(fit$residuals^2),
      noise = stored + 1e-14 * big + 1e-14 * max(abs(y)) * (lost + 1 / min(size[k], 1)))
  }
  one <- own(g)
  two <- own(!g)
  rss <- c(one$rss, two$rss)
  if (any(sqrt(rss / n) <= c(one$noise, two$noise))) refuse_exact()
  # Each group's residual sum of squares is that of its own regression plus the
  # cost of sharing the coefficients, which depends on the two weights.
  s1 <- one$size
  s2 <- two$size
  gap2 <- (s1 * two$coef - s2 * one$coef)^2
  at <- function(theta) { # log-likelihood at the log ratio of the second variance to the first
    w <- if (theta > 0) c(1, exp(-theta)) else c(exp(theta), 1)
    shared <- gap2 / (w[1L] * s1^2 + w[2L] * s2^2)^2
    rss <- rss + c(w[2L]^2 * sum(s2^2 * shared), w[1L]^2 * sum(s1^2 * shared))
    -sum(n * (log(2 * pi * rss / n) + 1)) / 2
  }
  # At a peak the ratio equals that of the groups' mean squared residuals. Each sum of
  # squares lies between its own regression's and its value under the other's.
  k <- gap2 > 0
  most <- rss + c(sum((gap2 / s2^2)[k]), sum((gap2 / s1^2)[k]))
  range <- log(c(rss[2L] / most[1L], most[2L] / rss[1L]) * n[1L] / n[2L]) + c(-1, 1)
  theta <- seq(range[1L], range[2L], length.out = max(50L, ceiling(diff(range) / 0.05)))
  v <- vapply(theta, at, 0)
  last <- length(v)
  peaks <- which(v >= c(-Inf, v[-last]) & v >= c(v[-1L], -Inf))
  ll <- vapply(peaks, function(i) {
    around <- theta[c(max(1L, i - 1L), min(last, i + 1L))]
    max(v[i], stats::optimize(at, around, maximum = TRUE, tol = 1e-7)$objective)
  }, 0)
  if (!length(ll) || !all(is.finite(ll))) {
    stop("the ", branch, " ", model, " model with one variance per group could not be fitted.",
      call. = FALSE)
  }
  kept <- q$pivot[seq_len(q$rank)]
  structure(max(ll), rank = q$rank, kept = sort(kept[!design$tested[kept]]))
}

# Refuse what `variance = "by_treatment"` cannot handle, and warn about a small
# group. `observed` is the data before imputation, or NULL if it is not known.
.mm_check_groups <- function(implist, formula_y, formula_m, family_y, family_m, by,
                             observed = NULL) {
  g <- as.character(implist[[1L]][[by]])
  if (length(unique(g)) != 2L || anyNA(g) || NCOL(implist[[1L]][[by]]) != 1L) {
    stop("`variance = \"by_treatment\"` needs a treatment with exactly two values.", call. = FALSE)
  }
  if (!all(vapply(implist, function(d) identical(as.character(d[[by]]), g), NA)) ||
    (NROW(observed) && !identical(as.character(observed[[by]]), g))) {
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
  # Rows complete before imputation that a normal model can use in every completed
  # dataset: a term such as log(C) can be undefined in more rows than are missing.
  rows <- min(vapply(list(formula_m, formula_y)[gauss], function(f) {
    used <- intersect(all.vars(f), names(observed))
    ok <- if (NROW(observed)) stats::complete.cases(observed[used]) else TRUE
    min(vapply(implist, function(d) {
      mf <- suppressWarnings(stats::model.frame(f, d, na.action = stats::na.pass))
      min(table(factor(g, unique(g))[ok & stats::complete.cases(mf)]))
    }, 0L))
  }, 0L))
  if (rows < 20L) {
    warning("The smaller treatment group has only ", rows, " complete rows in a normal model. With so few, ",
      "the error rate of `variance = \"by_treatment\"` can be too high or too low.", call. = FALSE)
  }
  invisible(TRUE)
}

# A family as an object, from an object, a function or a name, as in glm().
.mm_family <- function(family) {
  if (is.character(family)) family <- get(family, mode = "function", envir = parent.frame())
  if (is.function(family)) family <- family()
  if (is.null(family$family)) stop("'family' not recognized", call. = FALSE)
  family
}
