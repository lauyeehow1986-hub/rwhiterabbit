# Write a Self-Contained Offline HTML Profile Report

Renders a zero-dependency, single-file HTML report (with inline CSS, SVG
completeness bars, and offline table search) from a `"wr_scan_report"`.
All dynamic strings are HTML-escaped and redacted PII remains masked.

## Usage

``` r
wr_write_report_html(
  report,
  path,
  title = "rwhiterabbit Safe Source Data Profile"
)
```

## Arguments

- report:

  A `"wr_scan_report"` object.

- path:

  Output `.html` file path.

- title:

  Report header title.

## Value

Invisibly returns the normalized output file path.

## Examples

``` r
rep_obj <- wr_scan_data(list(patients = data.frame(
  acc_no = paste0("ACC", 1:10),
  sex = rep(c("M", "F"), 5)
)))
out_html <- tempfile(fileext = ".html")
wr_write_report_html(rep_obj, out_html)
unlink(out_html)
```
