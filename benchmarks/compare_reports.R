args <- commandArgs(trailingOnly = TRUE)
mode <- if (length(args) >= 1L) args[[1L]] else "upgraded"
java_xlsx <- if (length(args) >= 2L) args[[2L]] else "benchmarks/out_java/ScanReport.xlsx"
r_out_dir <- if (length(args) >= 3L) args[[3L]] else "benchmarks/out_r"

if (requireNamespace("rwhiterabbit", quietly = TRUE)) {
  library(rwhiterabbit)
} else if (requireNamespace("pkgload", quietly = TRUE)) {
  pkgload::load_all(".", quiet = TRUE)
} else {
  stop("Install rwhiterabbit or pkgload to run this audit.")
}

r_safe_xlsx <- file.path(r_out_dir, sprintf("ScanReport_%s.xlsx", mode))
r_raw_xlsx  <- file.path(r_out_dir, sprintf("ScanReport_%s_raw.xlsx", mode))
r_json_path <- file.path(r_out_dir, sprintf("codebook_%s.json", mode))

cat("=== 1. Java ScanReport.xlsx Structure ===\n")
j_sheets <- readxl::excel_sheets(java_xlsx)
cat("Java sheet count:", length(j_sheets), "\n")
j_fo <- as.data.frame(readxl::read_excel(java_xlsx, sheet = "Field Overview", .name_repair = "minimal"), check.names = FALSE, stringsAsFactors = FALSE)
j_to <- as.data.frame(readxl::read_excel(java_xlsx, sheet = "Table Overview", .name_repair = "minimal"), check.names = FALSE, stringsAsFactors = FALSE)
cat("Java Field Overview cols:", paste(names(j_fo), collapse = " | "), "\n")
cat("Java Table Overview cols:", paste(names(j_to), collapse = " | "), "\n")

cat("\n=== 2. Interop: wr_read_scan_report_xlsx(Java ScanReport.xlsx) + FakeData ===\n")
j_imp <- wr_read_scan_report_xlsx(java_xlsx)
cat(sprintf("Imported Java report cleanly: %d tables, %d fields, %d values\n",
    nrow(j_imp$tables), nrow(j_imp$fields), nrow(j_imp$values)))
j_fake <- wr_generate_fake_data(j_imp, n_rows = 20L, seed = 42L)
cat(sprintf("wr_generate_fake_data(Java workbook) generated %d tables (patients=%d rows x %d cols)\n",
    length(j_fake), nrow(j_fake[["patients.csv"]]), ncol(j_fake[["patients.csv"]])))

r_safe <- wr_read_codebook_json(r_json_path)
r_raw_fo <- as.data.frame(readxl::read_excel(r_raw_xlsx, sheet = "Field Overview", .name_repair = "minimal"), check.names = FALSE, stringsAsFactors = FALSE)
r_raw_to <- as.data.frame(readxl::read_excel(r_raw_xlsx, sheet = "Table Overview", .name_repair = "minimal"), check.names = FALSE, stringsAsFactors = FALSE)
cat("R Field Overview cols:", paste(names(r_raw_fo), collapse = " | "), "\n")
cat("R Table Overview cols:", paste(names(r_raw_to), collapse = " | "), "\n")

cat("\n=== 3. Table & Field Count Concordance ===\n")
j_fo_clean <- j_fo[!is.na(j_fo$Table) & !is.na(j_fo$Field) & nzchar(trimws(j_fo$Table)) & nzchar(trimws(j_fo$Field)), , drop = FALSE]
cat(sprintf("Java Table Overview rows: %d | R tables: %d\n", nrow(j_to), nrow(r_safe$tables)))
cat(sprintf("Java Field Overview non-blank rows: %d | R fields: %d\n", nrow(j_fo_clean), nrow(r_safe$fields)))

j_fo_clean$tbl_norm <- sub("\\.csv$", "", j_fo_clean$Table, ignore.case = TRUE)
j_to$tbl_norm <- sub("\\.csv$", "", j_to$Table, ignore.case = TRUE)

tbl_cmp <- merge(
  j_to[, c("tbl_norm", "N rows", "N Fields")],
  r_raw_to[, c("Table", "N rows", "N Fields")],
  by.x = "tbl_norm", by.y = "Table", suffixes = c("_java", "_r"), all = TRUE
)
print(tbl_cmp)

cat("\n=== 4. Field-level Fraction_empty & N_distinct Differences ===\n")
fld_cmp <- merge(
  j_fo_clean,
  r_raw_fo,
  by.x = c("tbl_norm", "Field"),
  by.y = c("Table", "Field"),
  suffixes = c("_java", "_r"),
  all = TRUE
)
fld_cmp$frac_diff <- round(as.numeric(fld_cmp$`Fraction empty_r`) - as.numeric(fld_cmp$`Fraction empty_java`), 4)
cat("Fields with |Fraction empty diff| > 0.001:", sum(abs(fld_cmp$frac_diff) > 0.001, na.rm = TRUE), "\n")

fld_cmp$uniq_diff <- as.numeric(fld_cmp$`N unique values_r`) - as.numeric(fld_cmp$`N unique values_java`)
cat("Fields with non-zero N_unique diff:", sum(fld_cmp$uniq_diff != 0, na.rm = TRUE), "(all -1 where Java counts empty string as a distinct value)\n")
cat("Fields where diff is NOT 0 or -1:", sum(!(fld_cmp$uniq_diff %in% c(0, -1)), na.rm = TRUE), "\n")

cat("\n=== 5. Numeric Stats Concordance ===\n")
num_rows <- fld_cmp[!is.na(fld_cmp$Average_r), c("tbl_norm", "Field", "Min_java", "Min_r", "Max_java", "Max_r", "Average_java", "Average_r", "Median_java", "Median_r")]
print(num_rows)

cat("\n=== 6. Value Frequency Concordance (Non-PII Coded Columns) ===\n")
r_raw_rep <- wr_read_scan_report_xlsx(r_raw_xlsx)
check_pairs <- list(
  c("conditions", "CODE"),
  c("observations", "CODE"),
  c("medications", "CODE"),
  c("encounters", "ENCOUNTERCLASS"),
  c("procedures", "CODE")
)
for (pr in check_pairs) {
  t_nm <- pr[[1L]]; f_nm <- pr[[2L]]
  r_sub <- r_raw_rep$values[r_raw_rep$values$table == t_nm & r_raw_rep$values$field == f_nm & r_raw_rep$values$value != "<other/suppressed>", ]
  j_sheet_nm <- paste0(t_nm, ".csv")
  js <- as.data.frame(readxl::read_excel(java_xlsx, sheet = j_sheet_nm, .name_repair = "minimal"), check.names = FALSE, stringsAsFactors = FALSE)
  idx <- which(names(js) == f_nm)[[1L]]
  jv <- as.character(js[[idx]])
  jc <- suppressWarnings(as.integer(js[[idx + 1L]]))
  keep <- !is.na(jv) & nzchar(jv) & !is.na(jc)
  j_df <- data.frame(value = jv[keep], count_java = jc[keep], stringsAsFactors = FALSE)
  m <- merge(j_df, r_sub[, c("value", "count")], by = "value", all = TRUE)
  mismatches <- sum(is.na(m$count_java) | is.na(m$count) | m$count_java != m$count)
  cat(sprintf("  %s.%s -> Java values: %d | R values: %d | Mismatches: %d\n",
      t_nm, f_nm, nrow(j_df), nrow(r_sub), mismatches))
}

cat("\n=== 7. PII Leakage Audit ===\n")
pat_r <- r_safe$fields[r_safe$fields$table == "patients", c("field", "inferred_type", "n_distinct", "pii_flag", "pii_category", "pii_reasons")]
print(pat_r)
cat("R safe patients fields redacted:", sum(pat_r$pii_flag), "of", nrow(pat_r), "\n")
cat("Total R safe fields redacted across all 16 tables:", sum(r_safe$fields$pii_flag), "of", nrow(r_safe$fields), "\n")
j_pat <- as.data.frame(readxl::read_excel(java_xlsx, sheet = "patients.csv", .name_repair = "minimal"), check.names = FALSE, stringsAsFactors = FALSE)
j_exposed <- sum(vapply(seq(1L, ncol(j_pat), by = 2L), function(ci) sum(!is.na(j_pat[[ci]])) > 0L, logical(1)))
cat("Java patients.csv sheet exposed non-empty value lists for:", j_exposed, "of 25 fields\n")

r_safe_imp <- wr_read_scan_report_xlsx(r_safe_xlsx)
pii_pat_fields <- pat_r$field[pat_r$pii_flag]
leaked_in_xlsx <- nrow(r_safe_imp$values[r_safe_imp$values$table == "patients" & r_safe_imp$values$field %in% pii_pat_fields, ])
cat("PII rows leaked in R safe ScanReport.xlsx for patients:", leaked_in_xlsx, "\n")
