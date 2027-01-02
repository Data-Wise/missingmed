# Output methods (print / summary / tidy) for the S7 classes.
#
# These are S7 methods on external generics (base::print, base/methods::summary,
# broom::tidy). They are registered at load time by S7::methods_register() (see
# zzz.R), so they dispatch without NAMESPACE S3method entries. User-facing
# documentation lives on the classes (MDMediationData / MDMediationFit /
# MDMediationResult) and the pipeline verbs (run / pool / infer).

#' @importFrom broom tidy
NULL

# print(<MDMediationData>)
S7::method(print, MDMediationData) <- function(x, ...) {
  cat("<MDMediationData>\n")
  cat("  estimator (method):", x@method, "| mechanism:", x@mechanism, "\n")
  cat("  imputations (m)   :", x@n_imputations, "\n")
  cat("  treatment / mediator:", x@treatment, "/", x@mediator, "\n")
  if (identical(unname(x@engine), "lavaan")) {
    cat("  outcome:", x@outcome, "\n")
    cat("  lavaan model:\n")
    cat(paste0("    ", strsplit(x@model, "\n", fixed = TRUE)[[1]]), sep = "\n")
  } else {
    cat("  outcome model :", deparse(x@formula_y), "\n")
    cat("  mediator model:", deparse(x@formula_m), "\n")
  }
  cat("  engine:", x@engine, "\n")
  invisible(x)
}

# Does a (pooled or per-imputation) medfit object carry an X:M term?
.has_xm <- function(d) S7::S7_inherits(d, medfit::InteractionMediationData)

# The pooled indirect-effect point estimate, as one line. With an X:M term the
# indirect effect a * (b + theta3 * x) depends on the treatment level, so show
# it at x = 0 and x = 1 (the pure and total natural indirect effects for a 0/1
# treatment) instead of a single a*b.
# The values come from medfit, not hand arithmetic: nie() is a*b, and for an
# InteractionMediationData it is int_med + pie = a*(b + theta3), the x = 1
# value. nie() takes no x, so x = 0 is the pie slot (= a*b). pool() rebuilds
# both slots from the pooled paths, so the identities hold exactly.
.indirect_line <- function(pooled) {
  if (!.has_xm(pooled)) {
    return(paste("indirect effect a*b =", round(as.numeric(medfit::nie(pooled)), 4)))
  }
  paste0("indirect effect a*(b + theta3*x) = ", round(pooled@pie, 4), " at x = 0, ",
    round(as.numeric(medfit::nie(pooled)), 4), " at x = 1")
}

# print(<MDMediationFit>)
S7::method(print, MDMediationFit) <- function(x, ...) {
  cat("<MDMediationFit>\n")
  cat("  per-imputation fits:", x@m, "named medfit::MediationData\n")
  cat("  engine:", x@engine, "\n")
  # a*b per imputation; with an X:M term that is pie, the x = 0 value.
  ab <- vapply(x@per_imputation, function(d) {
    if (.has_xm(d)) d@pie else as.numeric(medfit::nie(d))
  }, numeric(1))
  lab <- if (.has_xm(x@per_imputation[[1]])) "a*b (at X = 0)" else "a*b"
  cat("  per-imputation", paste0(lab, ":"), "mean =", round(mean(ab), 4),
    "(range", round(min(ab), 4), "to", round(max(ab), 4), ")\n")
  cat("  -> pool() for Rubin's-rules estimates; infer() for CIs / MBCO\n")
  invisible(x)
}

# print(<MDMediationResult>)
S7::method(print, MDMediationResult) <- function(x, ...) {
  cat("<MDMediationResult> (pooled, Rubin's rules; m =", x@m, ")\n")
  # @tidy_table defaults to an empty data frame; skip it rather than fail.
  cols <- c("term", "estimate", "std_error")
  if (all(cols %in% names(x@tidy_table))) {
    key <- x@tidy_table[x@tidy_table$term %in% c("a", "b", "c_prime", "theta3"), cols]
    print(key, row.names = FALSE)
  } else {
    cat("  (no pooled estimates table)\n")
  }
  cat(" ", .indirect_line(x@pooled), "\n")
  if (.has_xm(x@pooled)) {
    cat("  -> infer(type = \"mc\", treatment_level = x) for the indirect-effect CI\n")
  } else {
    cat("  -> infer(type = \"mc\") for the indirect-effect CI\n")
  }
  invisible(x)
}

# summary(<MDMediationResult>)
S7::method(summary, MDMediationResult) <- function(object, ...) {
  cat("Pooled mediation result (Rubin's rules)\n")
  cat("  imputations (m):", object@m, "| engine:", object@engine, "\n\n")
  print(object@tidy_table, row.names = FALSE)
  cat("\n ", .indirect_line(object@pooled), "\n")
  invisible(object@tidy_table)
}

# tidy(<MDMediationResult>)  (broom::tidy, imported)
S7::`method<-`(broom::tidy, MDMediationResult, value = function(x, ...) {
  tibble::as_tibble(x@tidy_table)
})

# print(<MDSensitivityResult>)
S7::method(print, MDSensitivityResult) <- function(x, ...) {
  first_ok <- Filter(Negate(is.null), x@rungs)[[1]]
  cat("<MDSensitivityResult>  MNAR sensitivity curve\n")
  cat("  target(s):", paste(x@target, collapse = ", "),
    "| rungs:", nrow(x@grid), "| inference:", x@type,
    if (S7::S7_inherits(first_ok, MbcoMIResult)) {
      paste0("(ariv = \"", first_ok@ariv, "\")")
    },
    "\n"
  )
  if (any(!is.na(x@failed))) {
    cat("  failed rungs:", paste(which(!is.na(x@failed)), collapse = ", "),
      "(see tidy() for the messages)\n")
  }
  cat("  seed:", x@seed, paste0("(from ", x@seed_source, ")"),
    "| target imputed by:", x@method_target, "\n"
  )
  cat("  delta applied by:", paste0(x@mechanism_used, " (",
    ifelse(x@scale == "logodds", "log-odds", "raw units"), ")", collapse = ", "), "\n")
  tb <- tidy(x)
  print(utils::head(tb, 10L), row.names = FALSE)
  if (nrow(tb) > 10L) cat("  ...", nrow(tb) - 10L, "more rung(s)\n")
  cat("\n  delta is a CONDITIONAL sensitivity parameter; `msp` is the marginal\n")
  cat("  difference actually realized. Compare msp against what you intended.\n")
  if (isTRUE(x@scale[1] == "logodds")) {
    cat("  Here delta is on the log-odds scale, while msp is a prevalence\n")
    cat("  difference on the probability scale.\n")
  }
  cat("  Assumes the supplied imputation model is compatible with the\n")
  cat("  mediation model; this is not verifiable from here.\n")
  invisible(x)
}

# summary(<MDSensitivityResult>) -- adds the tipping point
S7::method(summary, MDSensitivityResult) <- function(object, ...) {
  tb <- tidy(object)
  ordered <- all(vapply(object@grid, is.numeric, logical(1)))
  # A rung whose interval or p-value is NA has an unknown verdict. The tipping
  # point is still known when every such rung lies farther from MAR than it
  # (the unknown verdicts cannot move the smallest retaining departure);
  # otherwise it is undetermined and the NA rungs are named instead.
  keep <- if (ordered) .mnar_null_retained(object, tb) else NULL
  na_rungs <- if (ordered) which(is.na(keep)) else integer()
  tp <- NULL
  undetermined <- FALSE
  if (ordered) {
    tp <- .mnar_tipping(object, tb, keep)
    undetermined <- .mnar_tipping_undetermined(object, keep, tp)
    if (undetermined) tp <- NULL
  }
  structure(
    list(table = tb, tipping = tp, target = object@target, type = object@type,
      ordered = ordered, na_rungs = na_rungs, undetermined = undetermined),
    class = "summary.MDSensitivityResult"
  )
}

# Is the null retained at each rung? Type-agnostic: an "mc" rung retains it when
# the interval covers 0; an "mbco" rung when p > alpha. Before this was
# type-aware, summary() of an mbco curve printed "no tipping point" without ever
# having looked for one.
.mnar_null_retained <- function(object, tb) {
  if (all(c("conf_low", "conf_high") %in% names(tb))) {
    return(!(tb$conf_low > 0 | tb$conf_high < 0))
  }
  if ("p_value" %in% names(tb)) {
    return(tb$p_value > (1 - object@level))
  }
  NULL
}

# The tipping point is the SMALLEST departure from MAR at which the null is
# retained -- not the first such rung in whatever order the grid was supplied.
# Distance is measured from the all-zero (MAR) row, so a multi-column grid has a
# defined ordering too; for a single column it reduces to abs(delta).
.mnar_tipping <- function(object, tb, keep = .mnar_null_retained(object, tb)) {
  # NA verdicts are skipped here; .mnar_tipping_undetermined() decides whether
  # they could have changed the answer.
  keep <- keep %in% TRUE
  if (!any(keep)) return(NULL)
  dist <- .mnar_dist(object)
  # The null already retained at MAR itself: nothing tips, the analysis is null
  # before any departure is assumed.
  if (any(dist == 0 & keep)) return(NULL)
  # NB `all(keep)` is deliberately NOT treated as "no tipping point". When the
  # grid contains no MAR rung and every rung retains the null, the conclusion
  # flips at or below the smallest departure supplied -- reporting "none found"
  # there is false reassurance in exactly the direction a sensitivity analysis
  # exists to prevent. Report the smallest, and let the caller see it sits at
  # the edge of the grid.
  cand <- which(keep)
  tb[cand[which.min(dist[cand])], , drop = FALSE]
}

# Distance of each rung from the all-zero (MAR) row.
.mnar_dist <- function(object) sqrt(rowSums(as.matrix(object@grid)^2))

# Could the rungs with an NA verdict change the tipping point? Not when the
# null is retained at MAR (there is no tipping point either way), and not when
# every NA rung is farther from MAR than the tipping point found among the
# known rungs. Otherwise yes: an NA rung at MAR, an NA rung at or inside the
# found tipping point, or no retaining rung at all (so "none" would be a claim
# about rungs whose verdict is unknown).
.mnar_tipping_undetermined <- function(object, keep, tp) {
  na <- is.na(keep)
  if (!any(na)) return(FALSE)
  dist <- .mnar_dist(object)
  retained <- keep %in% TRUE
  if (any(dist == 0 & retained)) return(FALSE)
  if (any(dist == 0 & na) || is.null(tp)) return(TRUE)
  any(dist[na] <= min(dist[retained]))
}

#' @exportS3Method base::print
print.summary.MDSensitivityResult <- function(x, ...) {
  cat("MNAR sensitivity curve --", x$type, "| target:",
    paste(x$target, collapse = ", "), "\n\n"
  )
  print(x$table, row.names = FALSE)
  if (isFALSE(x$ordered)) {
    cat("\nTipping point not computed: a `ums` grid has no numeric ordering of\n")
    cat("departures from MAR, so \"smallest departure\" is undefined.\n")
  } else if (isTRUE(x$undetermined)) {
    cat("\nTipping point not computed: rung(s)", paste(x$na_rungs, collapse = ", "),
      "have a missing (NA)\n")
    cat("interval or p-value, so whether the null is retained there is unknown.\n")
  } else if (is.null(x$tipping)) {
    cat("\nNo tipping point within the supplied grid.\n")
  } else {
    several <- length(x$target) > 1L
    d <- if (several) {
      paste0(x$target, " = ", unlist(x$tipping[x$target]), collapse = ", ")
    } else {
      x$tipping[[1L]]
    }
    cat("\nTipping point: the smallest departure at which the null is\n",
      " retained is delta", if (several) ":" else " = ", if (several) " ", d,
      " (realized msp", if (several) paste0(" of ", x$target[1L]), " = ", round(x$tipping$msp, 4), ").\n",
      sep = ""
    )
    cat("A CSP-scale tipping point has no direct clinical reading -- judge\n")
    cat("plausibility on the realized msp, and only call the result fragile if\n")
    cat("that departure from MAR is itself plausible.\n")
  }
  if (length(x$na_rungs) && !isTRUE(x$undetermined) && !isFALSE(x$ordered)) {
    cat("Rung(s)", paste(x$na_rungs, collapse = ", "), "have a missing (NA) verdict",
      "but cannot change this conclusion.\n")
  }
  invisible(x)
}

# Columns tidy(<MDSensitivityResult>) appends to the grid. A target may not
# share one of these names (checked in sensitivity_mnar()), or its delta column
# would be overwritten. Keep this list in step with the method below.
.mnar_tidy_reserved <- c(
  "msp", "estimate", "conf_low", "conf_high", "D4", "p_value",
  "mechanism", "scale", "error"
)

# tidy(<MDSensitivityResult>) -- one row per rung
S7::`method<-`(broom::tidy, MDSensitivityResult, value = function(x, ...) {
  base <- x@grid
  # The validator allows an empty @msp; report it as NA rather than fail.
  base$msp <- if (length(x@msp)) x@msp else NA_real_
  # A failed rung is NULL (see @failed) and reads as NA.
  pick <- function(f) vapply(x@rungs, function(r) if (is.null(r)) NA_real_ else f(r), numeric(1))
  if (identical(x@type, "mc")) {
    base$estimate <- pick(function(r) as.numeric(r$Estimate)[1])
    base$conf_low <- pick(function(r) as.numeric(r$CI)[1])
    base$conf_high <- pick(function(r) as.numeric(r$CI)[2])
  } else {
    base$D4 <- pick(function(r) unname(r[["D4"]]))
    base$p_value <- pick(function(r) unname(r[["p"]]))
  }
  base$mechanism <- paste(x@mechanism_used, collapse = ",")
  base$scale <- paste(x@scale, collapse = ",")
  # Only when a rung failed, so the table of a clean run is unchanged.
  if (any(!is.na(x@failed))) base$error <- x@failed
  tibble::as_tibble(base)
})

# print(<MbcoMIResult>). Registered on base::print, not the namespace's
# `print`: that can be an S4 generic (the S4 classes and the OpenMx import
# removed in 0.6.0 made it one), and MbcoMIResult cannot be S4_register()ed (see
# R/MbcoMIResult.R). The S4 default falls through to base::print's S3 dispatch;
# registering on base::print works whether or not `print` is an S4 generic.
S7::`method<-`(base::print, MbcoMIResult, value = function(x, ...) {
  v <- S7::S7_data(x)
  cat("<MbcoMIResult> D4-stacked MBCO test of H0: no indirect effect (m =", x@m, "imputations)\n")
  cat("  D4 =", format(v[["D4"]], digits = 4), "on F(", sep = " ")
  cat(x@k, ", ", format(v[["nu"]], digits = 4), "), p = ",
    format.pval(v[["p"]], digits = 4), "\n", sep = "")
  cat("  r4 =", format(v[["r4"]], digits = 4), paste0("(ariv = \"", x@ariv, "\")"),
    "| d_S =", format(v[["d_S"]], digits = 4), "\n")
  # A result saved by an earlier version has no such property.
  if (identical(attr(x, "variance"), "by_treatment")) {
    cat("  error variance: one per treatment group (normal models)\n")
  }
  cat("  stacked constrained fit:", paste0(x@stacked_branch, " = 0"), "branch\n")
  cat("  imputations on the a = 0 branch: ", format(100 * x@p_branch_a, digits = 3),
    "% (", if (x@branch_mix) "mixed" else "not mixed", ")\n", sep = "")
  invisible(x)
})

# tidy(<MbcoMIResult>)  (broom::tidy, imported)
S7::`method<-`(broom::tidy, MbcoMIResult, value = function(x, ...) {
  v <- S7::S7_data(x)
  tibble::tibble(
    term = "indirect", statistic = v[["D4"]], df1 = x@k, df2 = v[["nu"]],
    p_value = v[["p"]], r4 = v[["r4"]], d_S = v[["d_S"]], ariv = x@ariv,
    stacked_branch = x@stacked_branch, branch_mix = x@branch_mix,
    p_branch_a = x@p_branch_a, m = x@m
  )
})
