# The number of parameters MBCO counts for nulling `var` in `formula`, from the fits
# of the test itself: "X" in a mediator model for M, "M" in an outcome model for Y.
mbco_k <- function(formula, var, d, family = stats::gaussian()) {
  g <- stats::gaussian()
  if (var == "X") {
    missingmed:::.mm_glm_provider(Y ~ X + M, formula, g, family, "X", "M")(d)[["k_a"]]
  } else {
    missingmed:::.mm_glm_provider(formula, M ~ X, family, g, "X", var)(d)[["k_b"]]
  }
}
