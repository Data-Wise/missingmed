<!-- rforge-harness: kind=generated template=tools version=1 body-sha256=32eff071f9bd51fbd54d7e868d12b91fbf31c6e02d3a9e151e8f27355380f00f -->
# missingmed harness tools registry

Agents and skills name a **role**; this table says which tool fills it. Update a row when its tool changes.

| Role | Preferred tool | Alternative |
|---|---|---|
| Test runner | `Rscript -e 'devtools::test(stop_on_failure = TRUE)'` | `testthat::test_file()` for one file |
| Lint | `LINTR_ERROR_ON_LINT=true Rscript -e 'pkgload::load_all(quiet = TRUE); print(lintr::lint_package())'` | none |
| Package check | `make ci` | `devtools::check()` |
| Documentation build | `devtools::document()` | none |
| Spelling | `spelling::spell_check_package()` | none |
| GitHub (PRs, checks, logs) | `gh` CLI | GitHub web |
| R package workflow helpers | rforge plugin (`/rforge:*`) | devtools directly |
| Adversarial review | a fresh reviewer session or a second model | none |
| Independent reference for computed results | declared in the `missingmed-oracle-check` skill | none |
