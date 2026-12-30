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
  # Work with orthonormal columns and the residuals of the ordinary regression, so
  # that large means or scales do not cost accuracy. The tolerance is glm()'s.
  big <- max(abs(y))
  q <- qr(x, tol = 1e-11)
  x <- qr.Q(q)[, seq_len(q$rank), drop = FALSE]
  if (q$rank) y <- y - drop(x %*% crossprod(x, y))
  rss <- function(rows) sum(stats::lm.fit(x[rows, , drop = FALSE], y[rows])$residuals^2)
  own <- c(rss(g), rss(!g))
  # If a group's own regression leaves no residuals, that group's variance can
  # shrink without limit and the likelihood has no maximum.
  if (any(n == 0L) || any(sqrt(own / n) <= 1e-12 * big)) {
    stop("the ", branch, " ", model, " model fits every row of a treatment group exactly, so ",
      "that group has no error variance to estimate. The group is too small, or the ", model,
      " is constant in it. Use variance = \"equal\".", call. = FALSE)
  }
  # The log-likelihood at a log ratio of the second variance to the first.
  at <- function(theta) {
    w <- if (theta > 0) c(1, exp(-theta)) else c(exp(theta), 1)
    e <- if (ncol(x)) stats::lm.wfit(x, y, ifelse(g, w[1L], w[2L]), tol = 1e-11)$residuals else y
    -sum(n * (log(2 * pi * c(sum(e[g]^2), sum(e[!g]^2)) / n) + 1)) / 2
  }
  ll <- vapply(.mm_variance_peaks(x, y, g, n, own), function(around) {
    stats::optimize(at, around, maximum = TRUE, tol = 1e-7)$objective
  }, 0)
  if (!length(ll) || !all(is.finite(ll))) {
    stop("the ", branch, " ", model, " model with one variance per group could not be fitted.",
      call. = FALSE)
  }
  max(ll)
}

# Intervals of the log variance ratio that hold every peak of the likelihood. In
# coordinates that diagonalize both groups' cross-products, the residual sums of
# squares are explicit functions of the ratio. `x` has orthonormal columns. A term
# whose spread in one group is under a millionth of its spread overall counts as
# constant there.
.mm_variance_peaks <- function(x, y, g, n, own) {
  if (!ncol(x)) {
    return(list(log(own[2L] / own[1L] * n[1L] / n[2L]) + c(-1, 1)))
  }
  x <- x %*% eigen(crossprod(x[g, , drop = FALSE]), symmetric = TRUE)$vectors
  l1 <- colSums(x[g, , drop = FALSE]^2)
  l2 <- colSums(x[!g, , drop = FALSE]^2)
  b1 <- drop(crossprod(x[g, , drop = FALSE], y[g]))
  b2 <- drop(crossprod(x[!g, , drop = FALSE], y[!g]))
  rss <- function(b) {
    pmax(own, c(sum(y[g]^2) - 2 * sum(b * b1) + sum(b^2 * l1),
      sum(y[!g]^2) - 2 * sum(b * b2) + sum(b^2 * l2)))
  }
  # At a peak the ratio equals that of the groups' mean squared residuals. Each of
  # these lies between its own regression's and its value under the other's.
  most <- c(
    rss(ifelse(l2 > 1e-12, b2 / pmax(l2, 1e-12), b1 / pmax(l1, 1e-12)))[1L],
    rss(ifelse(l1 > 1e-12, b1 / pmax(l1, 1e-12), b2 / pmax(l2, 1e-12)))[2L]
  )
  range <- log(c(own[2L] / most[1L], most[2L] / own[1L]) * n[1L] / n[2L]) + c(-1, 1)
  theta <- seq(range[1L], range[2L], length.out = max(50L, ceiling(diff(range) / 0.05)))
  v <- vapply(theta, function(t) {
    w <- if (t > 0) c(1, exp(-t)) else c(exp(t), 1)
    -sum(n * log(rss((w[1L] * b1 + w[2L] * b2) / (w[1L] * l1 + w[2L] * l2)))) / 2
  }, 0)
  k <- length(v)
  inner <- which(v >= c(-Inf, v[-k]) & v >= c(v[-1L], -Inf))
  lapply(inner, function(i) theta[c(max(1L, i - 1L), min(k, i + 1L))])
}

# Refuse what `variance = "by_treatment"` cannot handle, and warn about a small
# group. `observed` is the data before imputation, or NULL if it is not known.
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
      "`variance = \"by_treatment\"` can reject a true null somewhat too often.", call. = FALSE)
  }
  invisible(TRUE)
}

# A family as an object, from an object, a function or a name, as in glm().
.mm_family <- function(family) {
  if (is.character(family)) family <- get(family, mode = "function", envir = parent.frame())
  if (is.function(family)) family <- family()
  family
}
