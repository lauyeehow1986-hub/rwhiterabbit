# Scan Relational Database Tables via DBI SQL Pushdown

Profiles tables in any live `DBIConnection` (such as DuckDB, PostgreSQL,
SQLite, or ODBC) using SQL pushdown aggregations and in-database
k-anonymity filtering.

## Usage

``` r
wr_scan_db(
  con,
  tables = NULL,
  schema = NULL,
  min_cell_count = NULL,
  allow_unsafe_min_cell = FALSE,
  max_distinct_values = 100L,
  sample_rows = NULL,
  pii_profile = wr_pii_profile(),
  redact_pii = TRUE,
  enclave = c("shareable", "local")
)
```

## Arguments

- con:

  A live `DBIConnection` object.

- tables:

  Optional character vector of table names to scan. When `NULL`
  (default), discovers user tables in `con` (excluding internal SQLite
  metadata tables).

- schema:

  Optional schema name passed to
  [`DBI::Id()`](https://dbi.r-dbi.org/reference/Id.html).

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

- enclave:

  Privacy zone mode: `"shareable"` (default; enforces the k-anonymity
  cell floor) or `"local"` (air-gapped enclave retaining rare `n >= 1`
  non-PII terms while still redacting PII fields).

## Value

An S3 object of class `"wr_scan_report"`.

## Examples

``` r
if (requireNamespace("RSQLite", quietly = TRUE)) {
  con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
  DBI::dbWriteTable(con, "visits", data.frame(
    visit_id = paste0("V", 1:10),
    care_site = rep(c("ED", "WARD"), 5)
  ))
  rep_obj <- wr_scan_db(con)
  DBI::dbDisconnect(con)
  print(rep_obj)
}
#> <wr_scan_report engine='dbi_SQLiteConnection' preset='global'>
#>   tables: 1 | fields: 2 | pii_redacted: 1 | min_cell_count: 5
#>   table n_rows n_cols sampled_rows
#>  visits     10      2           10
```
