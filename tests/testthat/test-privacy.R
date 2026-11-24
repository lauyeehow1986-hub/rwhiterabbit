test_that("global preset detects international hospital account and ID columns without false positives", {
  df <- data.frame(
    acc_no = sprintf("ACC%04d", 1:25),
    HospitalHar = sprintf("HAR%04d", 1:25),
    accession_number = sprintf("RAD%04d", 1:25),
    mrn = sprintf("MRN%04d", 1:25),
    uhid = sprintf("UHID%04d", 1:25),
    patient_id = sprintf("PAT%04d", 1:25),
    drug_name = rep(c("Metformin", "Atorvastatin", "Lisinopril", "Aspirin", "Omeprazole"), 5),
    creatinine = seq(62.1, 140.5, length.out = 25),
    stringsAsFactors = FALSE
  )

  rep_obj <- wr_scan_data(list(clinical = df))
  f <- rep_obj$fields

  for (pii_col in c("acc_no", "HospitalHar", "accession_number", "mrn", "uhid", "patient_id")) {
    row_f <- f[f$field == pii_col, ]
    expect_true(row_f$pii_flag)
    expect_match(row_f$pii_category, "HOSPITAL_ID")
    expect_true(is.na(row_f$min_val))
    expect_true(is.na(row_f$max_val))
    expect_equal(nrow(rep_obj$values[rep_obj$values$field == pii_col, ]), 0L)
  }

  drug_f <- f[f$field == "drug_name", ]
  expect_false(drug_f$pii_flag)
  expect_equal(nrow(rep_obj$values[rep_obj$values$field == "drug_name", ]), 5L)

  creat_f <- f[f$field == "creatinine", ]
  expect_false(creat_f$pii_flag)
  expect_false(is.na(creat_f$mean))
  expect_false(is.na(creat_f$min_val))
})

test_that("value probes detect NRIC, SSN, UK NHS, UUID, email, free text, and high-cardinality string IDs", {
  df <- data.frame(
    col_a = c(paste0("S", 1000001:1000024, "A"), NA_character_),
    col_b = sprintf("%03d-%02d-%04d", 100:124, 10:34, 1000:1024),
    col_c = sprintf("550e8400-e29b-41d4-a716-44665544%04d", 1:25),
    col_d = sprintf("patient%d@hospital.org", 1:25),
    col_e = paste0("UNLABELED_UID_", sprintf("%05d", 1:25)),
    col_f = c(paste(rep("clinical narrative note", 15), collapse = " "), rep("ok", 24)),
    col_g = sprintf("%03d %03d %04d", 400:424, 111:135, 2000:2024),
    stringsAsFactors = FALSE
  )

  rep_uk <- wr_scan_data(list(uk_tbl = df), pii_profile = wr_pii_profile("uk"))
  f_uk <- rep_uk$fields

  expect_true(f_uk$pii_flag[f_uk$field == "col_a"])
  expect_match(f_uk$pii_category[f_uk$field == "col_a"], "NATIONAL_ID")

  expect_true(f_uk$pii_flag[f_uk$field == "col_b"])
  expect_match(f_uk$pii_category[f_uk$field == "col_b"], "NATIONAL_ID")

  expect_true(f_uk$pii_flag[f_uk$field == "col_c"])
  expect_match(f_uk$pii_category[f_uk$field == "col_c"], "UNIQUE_ID")

  expect_true(f_uk$pii_flag[f_uk$field == "col_d"])
  expect_match(f_uk$pii_category[f_uk$field == "col_d"], "CONTACT_PII")

  expect_true(f_uk$pii_flag[f_uk$field == "col_e"])
  expect_match(f_uk$pii_category[f_uk$field == "col_e"], "UNIQUE_ID")

  expect_true(f_uk$pii_flag[f_uk$field == "col_f"])
  expect_match(f_uk$pii_category[f_uk$field == "col_f"], "FREE_TEXT")

  expect_true(f_uk$pii_flag[f_uk$field == "col_g"])
  expect_match(f_uk$pii_category[f_uk$field == "col_g"], "NATIONAL_ID")

  prof_sg <- wr_pii_profile("sg")
  expect_equal(prof_sg$min_cell_count, 10L)

  prof_custom <- wr_pii_profile(
    "global",
    extra_column_patterns = c(MY_ID = "(^|_)(ehic_no)(_|$)"),
    extra_value_patterns = c(MY_TOKEN = "^TOK-[0-9]{4}$")
  )
  rep_cust <- wr_scan_data(list(x = data.frame(
    ehic_no = rep("A", 10),
    opaque = sprintf("TOK-%04d", 1:10),
    stringsAsFactors = FALSE
  )), pii_profile = prof_custom)
  expect_true(all(rep_cust$fields$pii_flag))
})

test_that("Synthea-style demographic PII columns are flagged while clinical names stay unflagged", {
  df <- data.frame(
    FIRST = rep(c("Alice", "Bob"), 6),
    LAST = rep(c("Smith", "Tan"), 6),
    MAIDEN = rep(c("Lee", "Lim"), 6),
    DEATHDATE = as.Date(rep(c("2020-01-01", "2020-02-02"), 6)),
    BIRTHPLACE = rep(c("Boston MA", "Singapore"), 6),
    DRIVERS = sprintf("S999%05d", 1:12),
    LAT = seq(42.1, 42.2, length.out = 12),
    LON = seq(-71.2, -71.1, length.out = 12),
    patient = sprintf("P%03d", 1:12),
    encounter = sprintf("E%03d", 1:12),
    GENDER = rep(c("M", "F"), 6),
    first_visit_date = as.Date(rep(c("2021-01-01", "2021-01-02"), 6)),
    stringsAsFactors = FALSE
  )
  rep_syn <- wr_scan_data(list(patients = df))
  f <- rep_syn$fields
  for (pcol in c("FIRST", "LAST", "MAIDEN", "DEATHDATE", "BIRTHPLACE", "DRIVERS", "LAT", "LON", "patient", "encounter")) {
    expect_true(f$pii_flag[f$field == pcol], info = pcol)
  }
  expect_false(f$pii_flag[f$field == "GENDER"])
  expect_false(f$pii_flag[f$field == "first_visit_date"])
})
