# Scan In-Memory Data Frames Zero-Copy via DuckDB

Registers one or more in-memory `data.frame` objects in an ephemeral
DuckDB session and profiles them with identical privacy and k-anonymity
rules.

## Usage

``` r
wr_scan_data(
  data_list,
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

- data_list:

  Either a single `data.frame` or a named `list` of `data.frame`
  objects.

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
df <- data.frame(
  mrn = paste0("MRN", 1:12),
  diagnosis_group = rep(c("T2DM", "HTN"), 6)
)
rep_obj <- wr_scan_data(list(cohort = df))
summary(rep_obj)
#>    table n_rows n_cols sampled_rows pii_fields
#> 1 cohort     12      2           12          1
```
