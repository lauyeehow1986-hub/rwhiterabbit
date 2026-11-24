# Extract Zero-PHI Source Terms for Terminology Mapping

Extracts safe, k-anonymized categorical terms from a `"wr_scan_report"`
into a standard data frame (`source_code`, `source_label`, `frequency`,
`domain_hint`) suitable for `'rusagi'` or SSSOM automapping workflows.
Refuses to export if the requested column is flagged as PII.

## Usage

``` r
wr_extract_terms(
  report,
  table,
  code_field,
  label_field = NULL,
  domain_hint = NULL
)
```

## Arguments

- report:

  A `"wr_scan_report"` object.

- table:

  Table name in `report$tables$table`.

- code_field:

  Non-PII column name containing source codes or terms.

- label_field:

  Optional non-PII label column name (validated for PII; when `NULL`,
  defaults `source_label` to `source_code`).

- domain_hint:

  Optional OMOP domain hint (e.g., `"Condition"`, `"Drug"`,
  `"Measurement"`).

## Value

A `data.frame` with columns `source_code`, `source_label`, `frequency`,
and `domain_hint`.

## Examples

``` r
rep_obj <- wr_scan_data(list(dx = data.frame(
  icd10_code = c(rep("E11.9", 6), rep("I10", 6)),
  stringsAsFactors = FALSE
)))
wr_extract_terms(rep_obj, table = "dx", code_field = "icd10_code", domain_hint = "Condition")
#>   source_code source_label frequency domain_hint
#> 1       E11.9        E11.9         6   Condition
#> 2         I10          I10         6   Condition
```
