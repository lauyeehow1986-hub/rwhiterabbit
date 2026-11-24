args <- commandArgs(trailingOnly = TRUE)
csv_dir <- if (length(args) >= 1L) args[[1L]] else "benchmarks/synthea_csv"
out_xlsx <- if (length(args) >= 2L) args[[2L]] else "benchmarks/out_r/ScanReport_coldstart.xlsx"

if (!dir.exists(csv_dir)) {
  stop(sprintf("Input CSV directory not found: %s (see benchmarks/README.md)", csv_dir))
}
dir.create(dirname(out_xlsx), recursive = TRUE, showWarnings = FALSE)

library(rwhiterabbit)
t0 <- proc.time()[["elapsed"]]
rep_obj <- wr_scan_files(
  paths = csv_dir,
  pattern = "\\.csv$",
  min_cell_count = 5L,
  max_distinct_values = 1000L,
  sample_rows = NULL,
  pii_profile = wr_pii_profile("global"),
  redact_pii = TRUE
)
wr_write_scan_report_xlsx(rep_obj, out_xlsx)
t1 <- proc.time()[["elapsed"]]
cat(sprintf("in_script_sec=%.3f\n", t1 - t0))
