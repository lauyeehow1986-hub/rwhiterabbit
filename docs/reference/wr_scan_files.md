# Scan Clinical Source Files Using DuckDB

Profiles one or more source files (`.csv`, `.tsv`, `.txt`, `.parquet`,
`.ndjson`, `.jsonl`, and optionally `.sas7bdat`, `.dta`, `.sav` if
`'haven'` is installed) or a directory of supported files without
loading raw rows into R memory.

## Usage

``` r
wr_scan_files(
  paths,
  pattern = "\\.(csv|tsv|txt|parquet|ndjson|jsonl|sas7bdat|dta|sav)$",
  recursive = FALSE,
  min_cell_count = NULL,
  allow_unsafe_min_cell = FALSE,
  max_distinct_values = 100L,
  sample_rows = NULL,
  pii_profile = wr_pii_profile(),
  redact_pii = TRUE,
  memory_limit = NULL,
  temp_directory = NULL
)
```

## Arguments

- paths:

  Character vector of file paths or a single directory path. Optionally
  named to assign custom table names in the report.

- pattern:

  Optional regex filter applied when `paths` is a directory. Default
  scans supported extensions.

- recursive:

  Logical; recurse into subdirectories when `paths` is a directory.
  Default `FALSE`.

- min_cell_count:

  Minimum cell count for k-anonymity value frequency suppression.
  Defaults to `pii_profile$min_cell_count` (`5L`, or `10L` for `"sg"`).

- allow_unsafe_min_cell:

  Logical; allow `min_cell_count < 5L` for synthetic testing only.
  Default `FALSE`.

- max_distinct_values:

  Maximum number of frequent values retained per non-PII column. Default
  `100L`.

- sample_rows:

  Optional integer row cap per table (`NULL` scans full files).

- pii_profile:

  A `"wr_pii_profile"` object from
  [`wr_pii_profile()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_pii_profile.md).

- redact_pii:

  Logical; mask `values` and `min_val`/`max_val` for flagged PII
  columns. Default `TRUE`.

- memory_limit:

  Optional DuckDB memory limit string (e.g., `"2GB"`).

- temp_directory:

  Optional DuckDB spill directory path.

## Value

An S3 object of class `"wr_scan_report"`.

## Examples

``` r
tmp <- tempfile(fileext = ".csv")
df <- data.frame(
  acc_no = paste0("ACC", 1:12),
  sex = rep(c("M", "F"), 6),
  hba1c = seq(5.5, 7.7, length.out = 12)
)
utils::write.csv(df, tmp, row.names = FALSE)
rep_obj <- wr_scan_files(tmp)
print(rep_obj)
#> <wr_scan_report engine='duckdb_file' preset='global'>
#>   tables: 1 | fields: 3 | pii_redacted: 1 | min_cell_count: 5
#>             table n_rows n_cols sampled_rows
#>  file41186ded1861     12      3           12
unlink(tmp)
```
