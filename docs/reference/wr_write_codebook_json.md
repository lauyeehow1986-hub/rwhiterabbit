# Write a Machine-Readable Frictionless JSON Codebook

Serializes a `"wr_scan_report"` into a Frictionless-aligned JSON
codebook (`rwhiterabbit_codebook_v1`) containing privacy-redacted
schemas and k-anonymized value summaries for downstream `'rrabbit'` and
`'rusagi'` workflows.

## Usage

``` r
wr_write_codebook_json(report, path, pretty = TRUE)
```

## Arguments

- report:

  A `"wr_scan_report"` object.

- path:

  Output `.json` file path.

- pretty:

  Logical; pretty-print JSON. Default `TRUE`.

## Value

Invisibly returns the normalized output file path.

## Examples

``` r
rep_obj <- wr_scan_data(list(labs = data.frame(
  unit = rep(c("mmol/L", "mg/dL"), 6),
  val = seq(4.1, 6.3, length.out = 12)
)))
out_json <- tempfile(fileext = ".json")
wr_write_codebook_json(rep_obj, out_json)
unlink(out_json)
```
