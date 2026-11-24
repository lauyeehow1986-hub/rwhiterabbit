args <- commandArgs(trailingOnly = TRUE)
mode <- if (length(args) >= 1L) args[[1L]] else "upgraded"
csv_dir <- if (length(args) >= 2L) args[[2L]] else "benchmarks/synthea_csv"
out_dir <- if (length(args) >= 3L) args[[3L]] else "benchmarks/out_r"

if (!dir.exists(csv_dir)) {
  stop(sprintf("Input CSV directory not found: %s (see benchmarks/README.md)", csv_dir))
}
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

if (requireNamespace("rwhiterabbit", quietly = TRUE)) {
  library(rwhiterabbit)
} else if (requireNamespace("pkgload", quietly = TRUE)) {
  pkgload::load_all(".", quiet = TRUE)
} else {
  stop("Install rwhiterabbit or pkgload to run this benchmark.")
}

cat(sprintf("=== rwhiterabbit Benchmark (%s) ===\n", mode))
gc(reset = TRUE)

t0 <- proc.time()
rep_safe <- wr_scan_files(
  paths = csv_dir,
  pattern = "\\.csv$",
  min_cell_count = 5L,
  max_distinct_values = 1000L,
  sample_rows = NULL,
  pii_profile = wr_pii_profile("global"),
  redact_pii = TRUE
)
t1 <- proc.time()

xlsx_path <- file.path(out_dir, sprintf("ScanReport_%s.xlsx", mode))
wr_write_scan_report_xlsx(rep_safe, xlsx_path)
t2 <- proc.time()

json_path <- file.path(out_dir, sprintf("codebook_%s.json", mode))
html_path <- file.path(out_dir, sprintf("report_%s.html", mode))
wr_write_codebook_json(rep_safe, json_path)
wr_write_report_html(rep_safe, html_path)
t3 <- proc.time()

# Raw unredacted parity scan (for 1:1 count/frequency verification against Java)
t4 <- proc.time()
rep_raw <- wr_scan_files(
  paths = csv_dir,
  pattern = "\\.csv$",
  min_cell_count = 5L,
  max_distinct_values = 1000L,
  sample_rows = NULL,
  pii_profile = wr_pii_profile("global"),
  redact_pii = FALSE
)
t5 <- proc.time()
raw_xlsx_path <- file.path(out_dir, sprintf("ScanReport_%s_raw.xlsx", mode))
wr_write_scan_report_xlsx(rep_raw, raw_xlsx_path)

mem_info <- gc()
peak_r_mb <- sum(mem_info[, 6L])

timings <- list(
  mode = mode,
  scan_safe_sec = unname((t1 - t0)[["elapsed"]]),
  xlsx_export_sec = unname((t2 - t1)[["elapsed"]]),
  scan_plus_xlsx_sec = unname((t2 - t0)[["elapsed"]]),
  json_plus_html_sec = unname((t3 - t2)[["elapsed"]]),
  scan_plus_all_exports_sec = unname((t3 - t0)[["elapsed"]]),
  scan_raw_sec = unname((t5 - t4)[["elapsed"]]),
  peak_r_heap_mb = round(peak_r_mb, 2),
  n_tables = nrow(rep_safe$tables),
  n_fields = nrow(rep_safe$fields),
  n_pii_redacted = sum(rep_safe$fields$pii_flag, na.rm = TRUE),
  total_rows = sum(rep_safe$tables$n_rows, na.rm = TRUE)
)

jsonlite::write_json(timings, file.path(out_dir, sprintf("timings_%s.json", mode)), auto_unbox = TRUE, pretty = TRUE)
print(timings)
