## Initial CRAN submission

Initial CRAN submission of `rwhiterabbit` (`0.1.0`).

## Test environments

* Local Windows 11 x64 (`x86_64-w64-mingw32`), R 4.5.2 (standard `--as-cran` and `_R_CHECK_DEPENDS_ONLY_=true` `noSuggests` checks)
* GitHub Actions `macos-latest` (`release`, R 4.6.2)
* GitHub Actions `windows-latest` (`release`, R 4.6.2)
* GitHub Actions `ubuntu-latest` (`release`)

## R CMD check results

0 errors | 0 warnings | 1 note

* This is a new submission.
* Note on Windows 11 local host only: `checking for non-standard things in the check directory` reports an empty `'NULL'` directory created by `duckdb::duckdb()` default user directory initialization during example checks; all ephemeral scan connections clean up temporary files inside `tempdir()`.

## Notes for CRAN reviewers

* **References**: There are no published references or DOIs describing the methods in this utility package.
* **CPU threads**: Inside `.open_duckdb_ephemeral()`, DuckDB thread count is explicitly capped (`threads = "2"`) whenever `_R_CHECK_LIMIT_CORES_`, `_R_CHECK_PACKAGE_NAME_`, or `NOT_CRAN == "false"` is set.
* **Filesystem & state hygiene**: All examples, unit tests, and vignettes write exclusively inside `tempdir()` and clean up all temporary files immediately (`unlink(..., recursive = TRUE)`).

## Downstream dependencies

There are currently no downstream dependencies for this package (initial submission).
