# Read a Machine-Readable JSON Codebook

Loads a JSON file created by
[`wr_write_codebook_json()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_write_codebook_json.md)
and reconstructs the corresponding `"wr_scan_report"` object.

## Usage

``` r
wr_read_codebook_json(path)
```

## Arguments

- path:

  Path to an existing `rwhiterabbit_codebook_v1` JSON file.

## Value

An S3 object of class `"wr_scan_report"`.

## Examples

``` r
rep_obj <- wr_scan_data(list(labs = data.frame(
  unit = rep(c("mmol/L", "mg/dL"), 6),
  val = seq(4.1, 6.3, length.out = 12)
)))
out_json <- tempfile(fileext = ".json")
wr_write_codebook_json(rep_obj, out_json)
rep_back <- wr_read_codebook_json(out_json)
print(rep_back)
#> <wr_scan_report engine='duckdb_dataframe' preset='global'>
#>   tables: 1 | fields: 2 | pii_redacted: 0 | min_cell_count: 5
#>  table n_rows n_cols sampled_rows
#>   labs     12      2           12
unlink(out_json)
```
