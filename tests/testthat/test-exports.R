test_that("JSON codebook round-trips cleanly and never leaks redacted PII", {
  td <- tempfile("wr_exp_")
  dir.create(td, recursive = TRUE)
  on.exit(unlink(td, recursive = TRUE), add = TRUE)

  df <- data.frame(
    acc_no = sprintf("SECRET_ACC_%04d", 1:12),
    dx_code = c(rep("E11.9", 6), rep("I10", 6)),
    bmi = seq(20.5, 31.5, length.out = 12),
    stringsAsFactors = FALSE
  )
  rep_obj <- wr_scan_data(list(conditions = df))

  json_p <- file.path(td, "codebook.json")
  wr_write_codebook_json(rep_obj, json_p)
  raw_txt <- paste(readLines(json_p, warn = FALSE), collapse = "\n")
  expect_false(grepl("SECRET_ACC_0001", raw_txt, fixed = TRUE))

  rep_back <- wr_read_codebook_json(json_p)
  expect_s3_class(rep_back, "wr_scan_report")
  expect_equal(rep_back$tables$n_rows, rep_obj$tables$n_rows)
  expect_equal(rep_back$fields$field, rep_obj$fields$field)
  expect_equal(rep_back$values$value, rep_obj$values$value)
  expect_equal(rep_back$values$count, rep_obj$values$count)

  # Term extraction works on non-PII columns and blocks PII columns
  terms <- wr_extract_terms(rep_back, table = "conditions", code_field = "dx_code", domain_hint = "Condition")
  expect_equal(sort(terms$source_code), c("E11.9", "I10"))
  expect_equal(terms$domain_hint, c("Condition", "Condition"))
  expect_error(wr_extract_terms(rep_back, table = "conditions", code_field = "acc_no"), "PII-flagged")
})

test_that("HTML report is offline self-contained and escapes/redacts PII", {
  td <- tempfile("wr_html_")
  dir.create(td, recursive = TRUE)
  on.exit(unlink(td, recursive = TRUE), add = TRUE)

  rep_obj <- wr_scan_data(list(
    notes = data.frame(
      mrn = sprintf("SECRET_MRN_%03d", 1:10),
      status = rep(c("ACTIVE", "CLOSED"), 5),
      stringsAsFactors = FALSE
    )
  ))
  html_p <- file.path(td, "report.html")
  wr_write_report_html(rep_obj, html_p)
  html_txt <- paste(readLines(html_p, warn = FALSE), collapse = "\n")

  expect_false(grepl("https?://", html_txt))
  expect_false(grepl("SECRET_MRN_001", html_txt, fixed = TRUE))
  expect_match(html_txt, "REDACTED")
  expect_match(html_txt, "ACTIVE")
})

test_that("Excel ScanReport.xlsx writes and reads back including long table names", {
  skip_if_not_installed("writexl")
  skip_if_not_installed("readxl")

  td <- tempfile("wr_xlsx_")
  dir.create(td, recursive = TRUE)
  on.exit(unlink(td, recursive = TRUE), add = TRUE)

  long_name_1 <- "very_long_hospital_inpatient_encounter_extract_alpha"
  long_name_2 <- "very_long_hospital_inpatient_encounter_extract_beta"
  rep_obj <- wr_scan_data(stats::setNames(
    list(
      data.frame(mrn = sprintf("M%03d", 1:12), sex = rep(c("M", "F"), 6), stringsAsFactors = FALSE),
      data.frame(acc_no = sprintf("A%03d", 1:12), dept = rep(c("CARD", "ENDO"), 6), stringsAsFactors = FALSE)
    ),
    c(long_name_1, long_name_2)
  ))

  xlsx_p <- file.path(td, "ScanReport.xlsx")
  wr_write_scan_report_xlsx(rep_obj, xlsx_p)
  expect_true(file.exists(xlsx_p))

  sheets <- readxl::excel_sheets(xlsx_p)
  expect_true(all(c("Field Overview", "Table Overview") %in% sheets))
  expect_true(all(nchar(sheets) <= 31L))

  rep_back <- wr_read_scan_report_xlsx(xlsx_p)
  expect_equal(nrow(rep_back$tables), 2L)
  expect_equal(sort(rep_back$values$value), c("CARD", "ENDO", "F", "M"))
})

test_that("wr_read_scan_report_xlsx handles legacy Java WhiteRabbit workbook conventions cleanly", {
  skip_if_not_installed("writexl")
  skip_if_not_installed("readxl")

  td <- tempfile("wr_legacy_xlsx_")
  dir.create(td, recursive = TRUE)
  on.exit(unlink(td, recursive = TRUE), add = TRUE)

  fo <- data.frame(
    Table = c("t1.csv", "t1.csv", NA_character_),
    Field = c("code", "qty", NA_character_),
    Type = c("VARCHAR", "INT", NA_character_),
    `Max length` = c(5L, 2L, NA_integer_),
    `N rows` = c(12L, 12L, NA_integer_),
    `N rows checked` = c(11L, 11L, NA_integer_),
    `Fraction empty` = c(0, 0, NA_real_),
    `N unique values` = c(2L, 3L, NA_integer_),
    Average = c(NA_real_, 5.5, NA_real_),
    `Standard Deviation` = c(NA_real_, 2.1, NA_real_),
    Min = c(NA_character_, "1", NA_character_),
    `25%` = c(NA_real_, 3, NA_real_),
    Median = c(NA_real_, 5, NA_real_),
    `75%` = c(NA_real_, 8, NA_real_),
    Max = c(NA_character_, "10", NA_character_),
    check.names = FALSE,
    stringsAsFactors = FALSE
  )
  to <- data.frame(
    Table = "t1.csv",
    `N rows` = -1L,
    `N rows checked` = 11L,
    `N Fields` = 2L,
    check.names = FALSE,
    stringsAsFactors = FALSE
  )
  t1_sheet <- data.frame(
    code = c("A", "B"),
    Frequency = c(6L, 5L),
    qty = c("1", "2"),
    Frequency = c(6L, 5L),
    check.names = FALSE,
    stringsAsFactors = FALSE
  )

  legacy_p <- file.path(td, "LegacyScanReport.xlsx")
  writexl::write_xlsx(
    list(`Field Overview` = fo, `Table Overview` = to, `t1.csv` = t1_sheet, `_` = data.frame(k = "v")),
    path = legacy_p
  )

  rep_legacy <- wr_read_scan_report_xlsx(legacy_p)
  expect_equal(nrow(rep_legacy$tables), 1L)
  expect_equal(rep_legacy$tables$n_rows, 11L)
  expect_equal(rep_legacy$tables$n_cols, 2L)
  expect_equal(nrow(rep_legacy$fields), 2L)
  expect_equal(rep_legacy$fields$mean[rep_legacy$fields$field == "qty"], 5.5)
  expect_equal(nrow(rep_legacy$values), 4L)
})
