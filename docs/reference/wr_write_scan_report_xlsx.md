# Write a WhiteRabbit-Compatible Excel Scan Report

Exports a `"wr_scan_report"` object to an `.xlsx` workbook containing
`Field Overview`, `Table Overview`, and one paired value-frequency sheet
per source table. Requires the optional `'writexl'` package.

## Usage

``` r
wr_write_scan_report_xlsx(report, path)
```

## Arguments

- report:

  A `"wr_scan_report"` object.

- path:

  Output `.xlsx` file path.

## Value

Invisibly returns the normalized output file path.

## Examples

``` r
if (requireNamespace("writexl", quietly = TRUE)) {
  rep_obj <- wr_scan_data(list(patients = data.frame(
    acc_no = paste0("ACC", 1:10),
    sex = rep(c("M", "F"), 5)
  )))
  out_xlsx <- tempfile(fileext = ".xlsx")
  wr_write_scan_report_xlsx(rep_obj, out_xlsx)
  unlink(out_xlsx)
}
```
