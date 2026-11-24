test_that("wr_generate_fake_data is deterministic, preserves FK integrity, and avoids real PII", {
  td <- tempfile("wr_fake_")
  dir.create(td, recursive = TRUE)
  on.exit(unlink(td, recursive = TRUE), add = TRUE)

  patients <- data.frame(
    person_id = sprintf("REAL_PAT_%04d", 1:15),
    email = sprintf("real.person%d@clinic.org", 1:15),
    sex = c(rep("M", 8), rep("F", 7)),
    age = seq(25L, 67L, length.out = 15),
    stringsAsFactors = FALSE
  )
  visits <- data.frame(
    visit_id = sprintf("REAL_VIS_%04d", 1:20),
    person_id = rep(patients$person_id[1:10], 2),
    care_site = rep(c("ED", "WARD"), 10),
    stringsAsFactors = FALSE
  )

  rep_obj <- wr_scan_data(list(patients = patients, visits = visits))

  fake1 <- wr_generate_fake_data(
    rep_obj,
    n_rows = c(patients = 12L, visits = 24L),
    seed = 123L,
    primary_keys = list(patients = "person_id", visits = "visit_id"),
    foreign_keys = list("visits.person_id" = "patients.person_id")
  )
  fake2 <- wr_generate_fake_data(
    rep_obj,
    n_rows = c(patients = 12L, visits = 24L),
    seed = 123L,
    primary_keys = list(patients = "person_id", visits = "visit_id"),
    foreign_keys = list("visits.person_id" = "patients.person_id")
  )

  expect_identical(fake1, fake2)
  expect_equal(nrow(fake1$patients), 12L)
  expect_equal(nrow(fake1$visits), 24L)
  expect_equal(length(unique(fake1$patients$person_id)), 12L)
  expect_true(all(fake1$visits$person_id %in% fake1$patients$person_id))
  expect_false(any(grepl("REAL_PAT_", fake1$patients$person_id)))
  expect_true(all(grepl("@example\\.invalid$", fake1$patients$email)))

  csv_dir <- file.path(td, "csv_fake")
  wr_generate_fake_data(rep_obj, n_rows = 10L, seed = 7L, output_dir = csv_dir, format = "csv")
  expect_true(file.exists(file.path(csv_dir, "patients.csv")))
  expect_true(file.exists(file.path(csv_dir, "visits.csv")))
})

test_that("wr_generate_fake_data handles INT columns exceeding 32-bit integer bounds without warning", {
  rep_obj <- wr_scan_data(list(
    events = data.frame(
      snomed_code = c(100000000000, 444814009000),
      stringsAsFactors = FALSE
    )
  ))
  rep_obj$fields$inferred_type[1L] <- "INT"
  rep_obj$fields$min_val[1L] <- "100000000000"
  rep_obj$fields$max_val[1L] <- "444814009000"
  rep_obj$values <- rep_obj$values[0L, , drop = FALSE]

  fake <- expect_no_warning(
    wr_generate_fake_data(rep_obj, n_rows = 10L, seed = 99L)
  )
  vals <- fake$events$snomed_code
  expect_true(is.numeric(vals))
  expect_false(any(is.na(vals)))
  expect_true(all(vals >= 100000000000 & vals <= 444814009000))
})
