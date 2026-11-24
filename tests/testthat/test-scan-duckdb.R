test_that("wr_scan_files scans CSV, TSV, Parquet, and directories with k-anonymity and complementary guard", {
  td <- tempfile("wr_duck_")
  dir.create(td, recursive = TRUE)
  on.exit(unlink(td, recursive = TRUE), add = TRUE)

  # 12 rows: "COMMON" x 10, "RARE1" x 1, "RARE2" x 1 (residual = 2 < 5 => no <other/suppressed>)
  # "GRP_A" x 6, plus 6 unique codes => residual = 6 >= 5 => <other/suppressed> emitted with 6
  df1 <- data.frame(
    ward = c(rep("COMMON", 10), "RARE1", "RARE2"),
    code_tail = c(rep("GRP_A", 6), paste0("UNIQ_", 1:6)),
    score = as.numeric(1:12),
    stringsAsFactors = FALSE
  )
  csv_p <- file.path(td, "encounters.csv")
  tsv_p <- file.path(td, "labs.tsv")
  utils::write.csv(df1, csv_p, row.names = FALSE)
  utils::write.table(df1, tsv_p, sep = "\t", row.names = FALSE, quote = FALSE)

  rep_dir <- wr_scan_files(td)
  expect_s3_class(rep_dir, "wr_scan_report")
  expect_equal(nrow(rep_dir$tables), 2L)

  ward_vals <- rep_dir$values[rep_dir$values$table == "encounters" & rep_dir$values$field == "ward", ]
  expect_equal(ward_vals$value, "COMMON")
  expect_equal(ward_vals$count, 10L)

  tail_vals <- rep_dir$values[rep_dir$values$table == "encounters" & rep_dir$values$field == "code_tail", ]
  expect_equal(tail_vals$value, c("GRP_A", "<other/suppressed>"))
  expect_equal(tail_vals$count, c(6L, 6L))

  # Parquet export via wr_generate_fake_data then re-scan
  pq_dir <- file.path(td, "pq_out")
  wr_generate_fake_data(rep_dir, n_rows = 20L, seed = 1L, output_dir = pq_dir, format = "parquet")
  rep_pq <- wr_scan_files(file.path(pq_dir, "encounters.parquet"))
  expect_equal(rep_pq$tables$n_rows, 20L)
})

test_that("min_cell_count floor, sampling, and 0-row CSV behave safely", {
  td <- tempfile("wr_edge_")
  dir.create(td, recursive = TRUE)
  on.exit(unlink(td, recursive = TRUE), add = TRUE)

  df <- data.frame(cat_col = c(rep("A", 15), rep("B", 15)), stringsAsFactors = FALSE)
  expect_error(wr_scan_data(list(d = df), min_cell_count = 2L), "k-anonymity floor")

  rep_unsafe <- wr_scan_data(list(d = df), min_cell_count = 2L, allow_unsafe_min_cell = TRUE)
  expect_equal(rep_unsafe$meta$min_cell_count, 2L)

  rep_samp <- wr_scan_data(list(d = df), sample_rows = 12L)
  expect_equal(rep_samp$tables$n_rows, 30L)
  expect_equal(rep_samp$tables$sampled_rows, 12L)

  empty_csv <- file.path(td, "empty.csv")
  writeLines("person_id,sex,val", empty_csv)
  rep_empty <- wr_scan_files(empty_csv)
  expect_equal(rep_empty$tables$n_rows, 0L)
  expect_equal(nrow(rep_empty$values), 0L)
})

test_that("batched DuckDB profiling handles >25 columns and all-NA numeric columns", {
  cols <- c(
    list(all_na_num = rep(NA_real_, 12)),
    stats::setNames(
      lapply(1:30, function(k) {
        if (k %% 2L == 0L) seq_len(12) + k else rep(c("X", "Y"), 6)
      }),
      paste0("col_", seq_len(30))
    )
  )
  wide_df <- as.data.frame(cols, stringsAsFactors = FALSE)
  rep_wide <- wr_scan_data(list(wide = wide_df))
  expect_equal(nrow(rep_wide$fields), 31L)
  expect_true(is.na(rep_wide$fields$mean[rep_wide$fields$field == "all_na_num"]))
  expect_equal(rep_wide$fields$mean[rep_wide$fields$field == "col_2"], 8.5)
})
