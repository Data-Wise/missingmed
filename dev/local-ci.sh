#!/bin/sh
# Local CI: run the package check, lint, pkgdown reference and planted-defect
# checks before opening a PR and quote the counts in the PR body. GitHub also
# checks package and site builds on PRs to dev and pushes to main/dev, but not
# the planted defects.
set -e
cd "$(dirname "$0")/.."

echo "== R CMD check --as-cran (--no-manual) =="
Rscript -e 'res <- rcmdcheck::rcmdcheck(args = c("--no-manual", "--as-cran"), error_on = "never")
print(res)
n <- c(errors = length(res$errors), warnings = length(res$warnings), notes = length(res$notes))
cat("CHECK COUNTS:", paste(names(n), n, sep = "=", collapse = " "), "\n")
if (!identical(res$status, 0L) || n[["errors"]] > 0 || n[["warnings"]] > 0) quit(status = 1)'

echo "== lintr on R/ =="
LINTR_ERROR_ON_LINT=true Rscript -e 'pkgload::load_all(".", quiet = TRUE); print(lintr::lint_package())'

echo "== pkgdown reference index =="
Rscript -e 'pkgdown::check_pkgdown()'

echo "== planted defects: the SEM MBCO tests must catch each one =="
logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT
Rscript dev/check-sem-provider-mutations.R >"$logs/provider" 2>&1 & provider=$!
Rscript dev/check-sem-acceptance-mutations.R >"$logs/acceptance" 2>&1 & acceptance=$!
status=0
wait "$provider" || status=1
wait "$acceptance" || status=1
cat "$logs/provider" "$logs/acceptance"
echo "PLANTED DEFECTS RUN: $(cat "$logs"/* | grep -c "intended assertion failures")"
[ "$status" -eq 0 ] || { echo "A planted defect was missed, or its check is out of date."; exit 1; }

echo "LOCAL CI PASSED"
