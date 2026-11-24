# Read a WhiteRabbit or rwhiterabbit Excel Scan Report

Imports a `ScanReport.xlsx` workbook created by
[`wr_write_scan_report_xlsx()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_write_scan_report_xlsx.md)
or legacy Java `'WhiteRabbit'` into a `"wr_scan_report"` object.
Requires the optional `'readxl'` package.

## Usage

``` r
wr_read_scan_report_xlsx(path)
```

## Arguments

- path:

  Path to an existing `.xlsx` scan report.

## Value

An S3 object of class `"wr_scan_report"`.

## Examples

``` r
if (requireNamespace("writexl", quietly = TRUE) &&
    requireNamespace("readxl", quietly = TRUE)) {
  rep_obj <- wr_scan_data(list(patients = data.frame(
    sex = rep(c("M", "F"), 6),
    age = seq(20, 42, by = 2)
  )))
  out_xlsx <- tempfile(fileext = ".xlsx")
  wr_write_scan_report_xlsx(rep_obj, out_xlsx)
  rep_back <- wr_read_scan_report_xlsx(out_xlsx)
  print(rep_back)
  unlink(out_xlsx)
}
#> <wr_scan_report engine='readxl_import' preset='imported'>
#>   tables: 1 | fields: 2 | pii_redacted: 0 | min_cell_count: 6
#>     table n_rows n_cols sampled_rows
#>  patients     12      2           12
```
