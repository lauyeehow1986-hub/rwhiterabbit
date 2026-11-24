test_that("package operations leave options, working directory, GlobalEnv, and tempdir clean", {
  old_opts <- options()
  old_wd <- getwd()
  old_globals <- setdiff(ls(envir = .GlobalEnv, all.names = TRUE), ".Random.seed")
  old_tmp <- list.files(tempdir())

  out_dir <- tempfile("wr_hyg_")
  dir.create(out_dir)
  on.exit(unlink(out_dir, recursive = TRUE), add = TRUE)

  df <- data.frame(
    acc_no = sprintf("A%03d", 1:10),
    ward = rep(c("W1", "W2"), 5),
    stringsAsFactors = FALSE
  )
  in_csv <- file.path(out_dir, "src.csv")
  utils::write.csv(df, in_csv, row.names = FALSE)

  rep_obj <- wr_scan_files(in_csv)
  wr_write_codebook_json(rep_obj, file.path(out_dir, "cb.json"))
  wr_write_report_html(rep_obj, file.path(out_dir, "rep.html"))
  wr_generate_fake_data(rep_obj, n_rows = 8L, output_dir = file.path(out_dir, "fake"))

  unlink(out_dir, recursive = TRUE)

  expect_identical(getwd(), old_wd)
  expect_identical(setdiff(ls(envir = .GlobalEnv, all.names = TRUE), ".Random.seed"), old_globals)
  expect_identical(options()[names(old_opts)], old_opts)
  expect_identical(list.files(tempdir()), old_tmp)
})

test_that("wr_launch_app is exported as a function", {
  expect_true(is.function(wr_launch_app))
})
