test_that("wr_scan_db works via live DuckDB DBI connection", {
  dk_dir <- tempfile("wr_dbi_dk_")
  dir.create(file.path(dk_dir, "extensions"), recursive = TRUE)
  dir.create(file.path(dk_dir, "stored_secrets"), recursive = TRUE)
  cfg <- list(
    extension_directory = normalizePath(file.path(dk_dir, "extensions"), winslash = "/", mustWork = FALSE),
    secret_directory = normalizePath(file.path(dk_dir, "stored_secrets"), winslash = "/", mustWork = FALSE)
  )
  con <- DBI::dbConnect(duckdb::duckdb(config = cfg), dbdir = ":memory:")
  on.exit({
    try(DBI::dbDisconnect(con, shutdown = TRUE), silent = TRUE)
    unlink(dk_dir, recursive = TRUE)
  }, add = TRUE)

  DBI::dbWriteTable(con, "patients", data.frame(
    mrn = sprintf("MRN-%04d", 1:12),
    gender = rep(c("M", "F"), 6),
    stringsAsFactors = FALSE
  ))

  rep_db <- wr_scan_db(con, tables = "patients")
  expect_equal(rep_db$meta$engine, "duckdb_dbi")
  expect_true(rep_db$fields$pii_flag[rep_db$fields$field == "mrn"])
  expect_equal(nrow(rep_db$values[rep_db$values$field == "mrn", ]), 0L)
  expect_equal(nrow(rep_db$values[rep_db$values$field == "gender", ]), 2L)
})

test_that("wr_scan_db works via RSQLite pushdown without leaking PII", {
  skip_if_not_installed("RSQLite")

  con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
  on.exit(DBI::dbDisconnect(con), add = TRUE)

  DBI::dbWriteTable(con, "admissions", data.frame(
    acc_no = sprintf("HOSP-ACC-%03d", 1:15),
    secret_nric = sprintf("T01234%02dZ", 10:24),
    ward_type = c(rep("ICU", 7), rep("GENERAL", 8)),
    los_days = seq(1, 15),
    stringsAsFactors = FALSE
  ))

  rep_sql <- wr_scan_db(con)
  expect_match(rep_sql$meta$engine, "^dbi_")
  f <- rep_sql$fields
  expect_true(f$pii_flag[f$field == "acc_no"])
  expect_true(f$pii_flag[f$field == "secret_nric"])
  expect_false(f$pii_flag[f$field == "ward_type"])
  expect_false(f$pii_flag[f$field == "los_days"])

  expect_equal(nrow(rep_sql$values[rep_sql$values$field == "secret_nric", ]), 0L)
  ward_vals <- rep_sql$values[rep_sql$values$field == "ward_type", ]
  expect_equal(sort(ward_vals$value), c("GENERAL", "ICU"))
})
