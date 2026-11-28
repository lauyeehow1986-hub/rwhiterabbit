test_that("wr_scan_files preserves 17-digit SNOMED codes and leading zeros as VARCHAR", {
  tf <- tempfile(fileext = ".csv")
  on.exit(unlink(tf), add = TRUE)
  writeLines(c(
    "PATIENT,CODE,LOINC_CODE,VALUE",
    "P1,16335031000119103,00123,12.5",
    "P2,16335031000119103,00123,13.1",
    "P3,16335031000119103,00123,14.2",
    "P4,16335031000119103,00123,11.9",
    "P5,16335031000119103,00123,12.8"
  ), tf)

  rep_obj <- wr_scan_files(tf)
  code_row <- rep_obj$fields[rep_obj$fields$field == "CODE", , drop = FALSE]
  loinc_row <- rep_obj$fields[rep_obj$fields$field == "LOINC_CODE", , drop = FALSE]
  expect_identical(code_row$inferred_type[[1L]], "VARCHAR")
  expect_identical(loinc_row$inferred_type[[1L]], "VARCHAR")

  terms_code <- wr_extract_terms(rep_obj, table = rep_obj$tables$table[[1L]], code_field = "CODE", domain_hint = "Procedure")
  expect_true("16335031000119103" %in% terms_code$source_code)

  terms_loinc <- wr_extract_terms(rep_obj, table = rep_obj$tables$table[[1L]], code_field = "LOINC_CODE")
  expect_true("00123" %in% terms_loinc$source_code)
  expect_identical(attr(terms_loinc, "enclave"), "shareable")
})

test_that("enclave = 'local' keeps rare n < 5 terms while redacting PII fields", {
  tf <- tempfile(fileext = ".csv")
  on.exit(unlink(tf), add = TRUE)
  writeLines(c(
    "NRIC,CODE",
    "S1234567A,141918",
    "S2345678B,141918",
    "S3456789C,999999"
  ), tf)

  expect_error(wr_scan_files(tf, min_cell_count = 2L, enclave = "shareable"), "k-anonymity floor")

  rep_loc <- wr_scan_files(tf, enclave = "local", pii_profile = wr_pii_profile("sg"))
  expect_identical(rep_loc$meta$enclave, "local")
  expect_identical(rep_loc$meta$min_cell_count, 1L)

  terms_loc <- wr_extract_terms(rep_loc, table = rep_loc$tables$table[[1L]], code_field = "CODE")
  expect_true(all(c("141918", "999999") %in% terms_loc$source_code))
  expect_identical(attr(terms_loc, "enclave"), "local")
  expect_error(
    wr_extract_terms(rep_loc, table = rep_loc$tables$table[[1L]], code_field = "NRIC"),
    "PII-flagged"
  )
})
