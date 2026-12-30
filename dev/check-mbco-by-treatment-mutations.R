# Plant one error at a time in a copy of the package and check that
# tests/testthat/test-mbco-by-treatment.R fails (or the test file named last). Run from the package root:
#   Rscript dev/check-mbco-by-treatment-mutations.R
ariv <- "test-mbco-ariv.R"
errors <- list(
  c("one start only", "R/mbco_groups.R", 
    "peaks <- which(v >= c(-Inf, v[-last]) & v >= c(v[-1L], -Inf))", "peaks <- which.min(abs(theta))"),
  c("last peak instead of the highest", "R/mbco_groups.R", "structure(max(ll),", "structure(ll[length(ll)],"),
  c("search from the two ends only", "R/mbco_groups.R", 
    "peaks <- which(v >= c(-Inf, v[-last]) & v >= c(v[-1L], -Inf))", "peaks <- c(1L, last)"),
  c("exact fit not refused", "R/mbco_groups.R", 
    "if (any(exact)) refuse_exact()",
    "return(structure(0, rank = 0L))"),
  c("group labels not cut to the rows used", "R/mbco_groups.R", "g <- g[-design$omitted]",
    "g <- g[seq_len(length(g) - length(design$omitted))]"),
  c("empty group not refused", "R/mbco_groups.R", "if (any(n == 0L)) {", "if (FALSE) {"),
  c("offset ignored", "R/mbco_groups.R", "y <- y - off", "y"),
  c("equal variances in the a = 0 model", "R/mbco_mi.R", "a <- ll(drop_a = TRUE)",
    "a <- .mm_ll_med(d, formula_y, formula_m, family_y, family_m, treatment, mediator, drop_a = TRUE)"),
  c("equal variances in the b = 0 model", "R/mbco_mi.R", "b <- ll(drop_b = TRUE)",
    "b <- .mm_ll_med(d, formula_y, formula_m, family_y, family_m, treatment, mediator, drop_b = TRUE)"),
  c("equal variances in the outcome model", "R/mbco_mi.R", "branch, \"outcome\", by)", "branch, \"outcome\")"),
  c("grouping forced on a binary model", "R/mbco_mi.R",
    "!is.null(by) && identical(family$family, \"gaussian\")", "!is.null(by)"),
  c("default changed", "R/mbco_mi.R", "variance = c(\"equal\", \"by_treatment\")",
    "variance = c(\"by_treatment\", \"equal\")"),
  c("wrong number of parameters", "R/mbco_groups.R", "rank = q$rank, kept", "rank = 0L, kept"),
  c("choice not recorded", "R/mbco_mi.R", "    variance = variance\n  )\n}\n\n# Shape", "    variance = \"equal\"\n  )\n}\n\n# Shape"),
  c("imputed treatment accepted", "R/mbco_groups.R",
    "!all(vapply(implist, function(d) identical(as.character(d[[by]]), g), NA))", "FALSE"),
  c("imputed treatment accepted when imputations agree", "R/mbco_groups.R", "NROW(observed) && !identical", "FALSE && !identical"),
  c("factor response accepted", "R/mbco_groups.R", "!(is.numeric(y) || is.logical(y))", "FALSE"),
  c("small columns dropped", "R/mbco_groups.R", "size < 1e-11", "size < 1e-6"),
  c("rounding error of small columns ignored", "R/mbco_groups.R", "lost + 1 / min(size[k], 1)", "lost"),
  c("rounding error of large means ignored", "R/mbco_groups.R", "(lost + 1 / min", "(1 / min"),
  c("columns not rotated twice", "R/mbco_groups.R", "if (any(j)) x[, j] <-", "if (FALSE) x[, j] <-"),
  c("cost of sharing left out", "R/mbco_groups.R", "gap2 <- (s1", "gap2 <- 0 * (s1"),
  c("only NA cells counted as incomplete", "R/mbco_groups.R", "ok & stats::complete.cases(mf)", "ok"),
  c("only the first imputation counted", "R/mbco_groups.R", "min(vapply(implist, function(d) {",
    "min(vapply(implist[1L], function(d) {"),
  c("exact-fit limit too wide", "R/mbco_groups.R", "<= stored + 1e-14 * big", "<= stored + 1e-12 * big"),
  c("exact-fit limit too wide for a large mean", "R/mbco_groups.R", "4 * .Machine$double.eps", "1e-14", ariv),
  c("rounding of a stored large mean ignored", "R/mbco_groups.R", "4 * .Machine$double.eps", "0"),
  c("response not centered, by treatment", "R/mbco_groups.R", "if (design$intercept) y <- y - mean(y)", "", ariv),
  c("response not centered, one variance", "R/mbco_mi.R", "    y <- y - mean(y)", "", ariv),
  c("offset dropped, one variance", "R/mbco_mi.R", "if (!is.null(offset)) y <- y - offset", "", ariv),
  c("columns not centered", "R/mbco_mi.R", "if (this$intercept) {", "if (FALSE) {", ariv),
  c("tested term left out silently", "R/mbco_mi.R", "if (any(real & design$tested[out])) {", "if (FALSE) {", ariv),
  c("array response not converted", "R/mbco_mi.R", "if (length(dim(y)) == 1L) y <-", "if (FALSE) y <-", ariv),
  c("array offset not converted", "R/mbco_mi.R", "offset <- as.vector(offset)", "offset", ariv),
  c("changing offset accepted", "R/mbco_mi.R", "if (max(abs(change)) > rounding", "if (FALSE && max(abs(change)) > rounding", ariv),
  c("tiny column of a group ignored", "R/mbco_groups.R", "if (any(exact)) refuse_exact()", ""),
  c("rounding of a constant kept", "R/mbco_mi.R", "<= 8 * .Machine$double.eps", "< 0 * .Machine$double.eps", ariv),
  c("family not checked", "R/mbco_groups.R", "if (is.null(family$family)) stop(", "if (FALSE) stop(", ariv),
  c("matrix treatment accepted", "R/mbco_groups.R", "NCOL(implist[[1L]][[by]]) != 1L", "FALSE"),
  c("centered offset refused", "R/mbco_mi.R", "if (ncol(x) && max(abs(qr.resid", "if (FALSE && max(abs(qr.resid", ariv),
  c("group fit overflows", "R/mbco_groups.R", "qr(z, LAPACK = TRUE)", "qr(z, tol = 1e-11)"),
  c("running total accepted", "R/mbco_mi.R", "change <- c(change, twice", "c(change, twice", ariv),
  c("lag accepted", "R/mbco_mi.R", "if (sum(rows) != nrow(stacked)) {", "if (FALSE) {", ariv),
  c("nesting not checked", "R/mbco_mi.R", "if (!identical(unname(shared)", "if (FALSE && !identical(unname(shared)", ariv),
  c("rounding error not checked", "R/mbco_mi.R", "if (any(own < 30 * rounding[used])) {", "if (FALSE) {", ariv),
  c("terms left out silently", "R/mbco_mi.R", "if (length(left_out)) {", "if (FALSE) {", ariv),
  c("exact copies reported", "R/mbco_mi.R", "design$size[out] > 100 * spread", "TRUE", ariv),
  c("na.action overridden", "R/mbco_mi.R", "data = d, drop.unused.levels = TRUE) # na", "data = d, na.action = stats::na.omit, drop.unused.levels = TRUE) # na", ariv),
  c("groups by number, not label", "R/mbco_groups.R", "g <- as.character(d[[by]])", "g <- d[[by]]"),
  c("dropped terms not checked", "R/mbco_mi.R", "if (!identical(attr(full, \"kept\")", "if (FALSE && !identical(attr(full, \"kept\")", ariv),
  c("tested columns count as kept", "R/mbco_mi.R", "sort(kept[!design$tested[kept]])", "sort(kept)", ariv),
  c("tested columns lost", "R/mbco_mi.R", "which(carries)", "integer()", ariv),
  c("coarser tolerance", "R/mbco_groups.R", "qr(x, tol = 1e-11)", "qr(x)", ariv),
  c("family names not understood", "R/mbco_mi.R", "family_y <- .mm_family(family_y)", ""),
  c("binary model counted for the warning", "R/mbco_groups.R", "list(formula_m, formula_y)[gauss]",
    "list(formula_m, formula_y)"),
  c("empty original data counted", "R/mbco_groups.R", "if (NROW(observed))", "if (!is.null(observed))"),
  c("three groups accepted", "R/mbco_groups.R", "length(unique(g)) != 2L", "length(unique(g)) < 2L"),
  c("log link accepted", "R/mbco_groups.R", "!identical(f$link, \"identity\")", "FALSE"),
  c("warning limit off by one", "R/mbco_groups.R", "rows < 20L", "rows < 19L"),
  c("imputed rows counted as complete", "R/infer.R", "observed = src@original_data", "observed = NULL"),
  c("option ignored for lavaan", "R/infer.R", "if (variance != \"equal\") {", "if (FALSE) {"),
  c("option silent for the interval", "R/infer.R", "c(\"ariv\", \"variance\")", "\"ariv\"")
)
by_treatment <- "test-mbco-by-treatment.R"
run <- function(dir, test = by_treatment) {
  code <- paste0("suppressMessages(pkgload::load_all('", dir, "', quiet = TRUE)); ",
    "r <- as.data.frame(testthat::test_file('", dir, "/tests/testthat/", test, "', ",
    "reporter = 'silent', package = 'missingmed', load_package = 'none', ",
    "env = new.env(parent = asNamespace('missingmed')))); ",
    "cat('RESULT', nrow(r), sum(r$failed) + sum(r$error), '\\n'); cat(r$test[r$failed > 0 | r$error], sep = '\\n')")
  out <- suppressWarnings(system2("Rscript", c("-e", shQuote(code)), stdout = TRUE, stderr = FALSE))
  at <- grep("^RESULT", out)
  if (!length(at)) return(list(ran = FALSE))
  n <- as.integer(strsplit(out[at], " ")[[1]][2:3])
  list(ran = n[1] >= 20L, failed = n[2], tests = out[-seq_len(at)])
}
copy <- function(name) {
  dir <- file.path(tempfile("mutation-"), "missingmed")
  dir.create(dir, recursive = TRUE)
  file.copy(c("DESCRIPTION", "NAMESPACE", "R", "tests"), dir, recursive = TRUE)
  dir
}
for (test in c(by_treatment, ariv)) {
  clean <- run(copy(), test)
  if (!clean$ran || clean$failed) stop("The tests do not pass on the unchanged package.")
}
cat("unchanged package: all tests pass\n")
missed <- 0L
for (e in errors) {
  dir <- copy()
  path <- file.path(dir, e[2])
  code <- paste(readLines(path), collapse = "\n")
  if (lengths(regmatches(code, gregexpr(e[3], code, fixed = TRUE))) != 1L) stop("Cannot plant: ", e[1])
  writeLines(sub(e[3], e[4], code, fixed = TRUE), path)
  r <- run(dir, if (is.na(e[5])) by_treatment else e[5])
  caught <- r$ran && r$failed > 0
  if (!caught) missed <- missed + 1L
  cat(if (caught) "caught" else if (r$ran) "MISSED" else "DID NOT RUN", ": ", e[1],
    if (caught) paste0(" [", r$tests[1], "]"), "\n", sep = "")
}
cat("planted errors:", length(errors), " missed:", missed, "\n")
if (missed) quit(status = 1)
