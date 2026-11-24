# Generate Privacy-Safe Synthetic Data from a Scan Report

Generates synthetic tables preserving schema types, missingness rates,
numeric/date bounds, k-anonymized value distributions, and referential
integrity across primary/foreign keys while replacing redacted PII
columns with visibly synthetic placeholders.

## Usage

``` r
wr_generate_fake_data(
  report,
  n_rows = 100L,
  seed = NULL,
  primary_keys = NULL,
  foreign_keys = NULL,
  output_dir = NULL,
  format = c("csv", "parquet")
)
```

## Arguments

- report:

  A `"wr_scan_report"` object or path to a `.json` codebook or `.xlsx`
  scan report.

- n_rows:

  Integer scalar (or named integer vector per table) giving number of
  synthetic rows to generate. Default `100L`.

- seed:

  Optional integer RNG seed for reproducible output.

- primary_keys:

  Optional named list mapping `table_name = "pk_column"`.

- foreign_keys:

  Optional named list mapping
  `"child_table.child_col" = "parent_table.parent_col"`.

- output_dir:

  Optional directory path to write synthetic `.csv` or `.parquet` files.

- format:

  Output file format when `output_dir` is supplied: `"csv"` (default) or
  `"parquet"`.

## Value

A named `list` of synthetic `data.frame` objects (returned invisibly
when `output_dir` is provided).

## Examples

``` r
rep_obj <- wr_scan_data(list(
  patients = data.frame(person_id = paste0("P", 1:10), sex = rep(c("M", "F"), 5)),
  visits = data.frame(visit_id = paste0("V", 1:10), person_id = paste0("P", 1:10))
))
synth <- wr_generate_fake_data(
  rep_obj,
  n_rows = 15L,
  primary_keys = list(patients = "person_id"),
  foreign_keys = list("visits.person_id" = "patients.person_id")
)
names(synth)
#> [1] "patients" "visits"  
```
