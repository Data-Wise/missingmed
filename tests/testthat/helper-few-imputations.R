# Many tests use 2 or 3 imputations to stay fast, and t draws warn about that.
# This silences only that warning, so any other one still shows.
few_ok <- function(expr) {
  suppressWarnings(expr, classes = "missingmed_few_imputations")
}
