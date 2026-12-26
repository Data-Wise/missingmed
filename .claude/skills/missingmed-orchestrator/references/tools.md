<!-- rforge-harness: kind=generated template=tools version=1 body-sha256=d09c653357aaef0b5aad2ac885210d8f4a8de84ce3a8826577c9e641e1e26112 -->
# missingmed harness tools registry

Agents and skills name a **role**; this table says which tool fills it. Update a row when its tool changes.

| Role | Preferred tool | Alternative |
|---|---|---|
| Test runner | `Rscript -e 'devtools::test()'` | `testthat::test_file()` for one file |
| Lint | `Rscript -e 'pkgload::load_all(quiet = TRUE); lintr::lint_package()'` | none |
| Package check | `make ci` | `devtools::check()` |
| Documentation build | `devtools::document()` | none |
| Spelling | `spelling::spell_check_package()` | none |
| GitHub (PRs, checks, logs) | `gh` CLI | GitHub web |
| R package workflow helpers | rforge plugin (`/rforge:*`) | devtools directly |
| Adversarial review | a fresh reviewer session or a second model | none |
| Independent reference for computed results | declared in the `missingmed-oracle-check` skill | none |
