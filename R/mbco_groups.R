# Maximum log-likelihood of a linear model with one error variance per treatment
# group (`by`). Coefficients and variances are updated in turn. The likelihood
# can have more than one peak, so the search starts from equal variances and
# from each group dominating, and keeps the highest.
.mm_group_ll <- function(formula, d, by, branch, model) {
  mf <- stats::model.frame(formula, data = d, na.action = stats::na.omit)
  omitted <- attr(mf, "na.action")
  g <- d[[by]]
  if (length(omitted)) g <- g[-omitted]
  g <- g == min(g)
  y <- as.numeric(stats::model.response(mf))
  off <- stats::model.offset(mf)
  if (!is.null(off)) y <- y - off
  x <- stats::model.matrix(attr(mf, "terms"), mf)
  n <- c(sum(g), sum(!g))
  # With as many coefficients as rows in a group, that group is fitted exactly
  # and the likelihood has no maximum.
  free <- n - c(qr(x[g, , drop = FALSE])$rank, qr(x[!g, , drop = FALSE])$rank)
  if (any(free < 1L)) {
    stop("a treatment group has too few rows (", min(n), ") for its own error variance in the ",
      branch, " ", model, " model. Use variance = \"equal\".", call. = FALSE)
  }
  climb <- function(ratio) {
    s2 <- c(1, ratio)
    old <- -Inf
    for (i in seq_len(1000L)) {
      e <- stats::lm.wfit(x, y, ifelse(g, 1 / s2[1L], 1 / s2[2L]))$residuals
      s2 <- c(sum(e[g]^2), sum(e[!g]^2)) / n
      if (any(s2 <= 0)) return(NA_real_)
      ll <- -sum(n * (log(2 * pi * s2) + 1)) / 2
      if (ll - old < 1e-10 * abs(ll)) return(ll)
      old <- ll
    }
    NA_real_
  }
  ll <- vapply(c(1, 1e-4, 1e4), climb, 0)
  if (anyNA(ll)) {
    stop("the ", branch, " ", model, " model with one variance per group did not converge.",
      call. = FALSE)
  }
  max(ll)
}

# Refuse what `variance = "by_treatment"` cannot handle, and warn about a small
# group. `observed` is the data before imputation, or NULL if it is not known;
# then the rows of the first completed dataset are counted.
.mm_check_groups <- function(implist, formula_y, formula_m, family_y, family_m, by,
                             observed = NULL) {
  g <- implist[[1L]][[by]]
  if (length(unique(g)) != 2L) {
    stop("`variance = \"by_treatment\"` needs a treatment with exactly two values.", call. = FALSE)
  }
  if (!all(vapply(implist, function(d) identical(as.numeric(d[[by]]), as.numeric(g)), NA))) {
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
  vars <- intersect(union(all.vars(formula_y), all.vars(formula_m)), names(d))
  rows <- min(table(factor(d[[by]], unique(g))[stats::complete.cases(d[vars])]))
  if (rows < 20L) {
    warning("The smaller treatment group has only ", rows, " complete rows. With so few, ",
      "`variance = \"by_treatment\"` can reject a true null somewhat too often.", call. = FALSE)
  }
  invisible(TRUE)
}
