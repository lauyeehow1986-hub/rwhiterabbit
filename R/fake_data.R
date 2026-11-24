.synth_pii_column <- function(n, field_name, inferred_type, pii_category, pii_reasons) {
  fname_low <- tolower(field_name)
  idx <- seq_len(n)
  if (grepl("email", fname_low) || grepl("EMAIL", pii_reasons)) {
    return(sprintf("synth%d@example.invalid", idx))
  }
  if (grepl("dob|birth", fname_low) || grepl("DATE|TIMESTAMP", toupper(inferred_type))) {
    start_d <- as.Date("1940-01-01")
    end_d <- as.Date("2010-12-31")
    span <- as.integer(end_d - start_d)
    return(as.character(start_d + as.integer(floor(stats::runif(n, 0, span + 1)))))
  }
  if (.is_numeric_type(inferred_type)) {
    return(9000000L + idx)
  }
  if (grepl("FREE_TEXT", pii_category)) {
    return(sprintf("Synthetic clinical note summary %d", idx))
  }
  if (grepl("HOSPITAL_ID", pii_category)) {
    return(sprintf("SYNTH_HOSP_%05d", idx))
  }
  if (grepl("NATIONAL_ID", pii_category)) {
    return(sprintf("SYNTH_NAT_%05d", idx))
  }
  if (grepl("UNIQUE_ID", pii_category)) {
    return(sprintf("SYNTH_UID_%05d", idx))
  }
  sprintf("SYNTH_PII_%05d", idx)
}

.synth_non_pii_column <- function(n, field_row, val_rows) {
  inferred_type <- field_row$inferred_type[[1L]]
  min_v <- field_row$min_val[[1L]]
  max_v <- field_row$max_val[[1L]]
  mean_v <- field_row$mean[[1L]]
  sd_v <- field_row$sd[[1L]]

  usable_vals <- val_rows[val_rows$value != "<other/suppressed>", , drop = FALSE]
  if (nrow(usable_vals) > 0L && !.is_numeric_type(inferred_type)) {
    probs <- usable_vals$count / sum(usable_vals$count)
    drawn <- sample(usable_vals$value, size = n, replace = TRUE, prob = probs)
    if (grepl("BOOL", toupper(inferred_type))) {
      return(tolower(drawn) %in% c("true", "t", "1"))
    }
    return(drawn)
  }

  if (.is_numeric_type(inferred_type)) {
    lo <- suppressWarnings(as.numeric(min_v))
    hi <- suppressWarnings(as.numeric(max_v))
    if (is.na(lo) || is.na(hi)) {
      lo <- 0
      hi <- 100
    }
    if (lo > hi) {
      tmp <- lo
      lo <- hi
      hi <- tmp
    }
    if (!is.na(mean_v) && !is.na(sd_v) && sd_v > 0) {
      raw_num <- stats::rnorm(n, mean = mean_v, sd = sd_v)
      raw_num <- pmin(hi, pmax(lo, raw_num))
    } else {
      raw_num <- stats::runif(n, min = lo, max = hi)
    }
    if (grepl("INT", toupper(inferred_type))) {
      rounded <- round(raw_num)
      if (all(is.na(rounded) | abs(rounded) <= .Machine$integer.max)) {
        return(as.integer(rounded))
      }
      return(rounded)
    }
    return(round(raw_num, 3))
  }

  if (grepl("DATE|TIMESTAMP", toupper(inferred_type))) {
    d_lo <- suppressWarnings(as.Date(substr(as.character(min_v), 1L, 10L)))
    d_hi <- suppressWarnings(as.Date(substr(as.character(max_v), 1L, 10L)))
    if (is.na(d_lo)) d_lo <- as.Date("2020-01-01")
    if (is.na(d_hi) || d_hi < d_lo) d_hi <- as.Date("2025-12-31")
    span <- as.integer(d_hi - d_lo)
    res_d <- d_lo + as.integer(floor(stats::runif(n, 0, span + 1)))
    if (grepl("TIMESTAMP", toupper(inferred_type))) {
      return(paste0(as.character(res_d), " 00:00:00"))
    }
    return(as.character(res_d))
  }

  if (grepl("BOOL", toupper(inferred_type))) {
    return(sample(c(TRUE, FALSE), size = n, replace = TRUE))
  }

  if (nrow(usable_vals) > 0L) {
    probs <- usable_vals$count / sum(usable_vals$count)
    return(sample(usable_vals$value, size = n, replace = TRUE, prob = probs))
  }

  sprintf("CAT_%03d", sample.int(max(2L, min(20L, field_row$n_distinct[[1L]])), size = n, replace = TRUE))
}

#' Generate Privacy-Safe Synthetic Data from a Scan Report
#'
#' @description
#' Generates synthetic tables preserving schema types, missingness rates,
#' numeric/date bounds, k-anonymized value distributions, and referential
#' integrity across primary/foreign keys while replacing redacted PII columns
#' with visibly synthetic placeholders.
#'
#' @param report A `"wr_scan_report"` object or path to a `.json` codebook or
#'   `.xlsx` scan report.
#' @param n_rows Integer scalar (or named integer vector per table) giving
#'   number of synthetic rows to generate. Default `100L`.
#' @param seed Optional integer RNG seed for reproducible output.
#' @param primary_keys Optional named list mapping `table_name = "pk_column"`.
#' @param foreign_keys Optional named list mapping `"child_table.child_col" =
#'   "parent_table.parent_col"`.
#' @param output_dir Optional directory path to write synthetic `.csv` or
#'   `.parquet` files.
#' @param format Output file format when `output_dir` is supplied: `"csv"`
#'   (default) or `"parquet"`.
#'
#' @return A named `list` of synthetic `data.frame` objects (returned invisibly
#'   when `output_dir` is provided).
#' @export
#'
#' @examples
#' rep_obj <- wr_scan_data(list(
#'   patients = data.frame(person_id = paste0("P", 1:10), sex = rep(c("M", "F"), 5)),
#'   visits = data.frame(visit_id = paste0("V", 1:10), person_id = paste0("P", 1:10))
#' ))
#' synth <- wr_generate_fake_data(
#'   rep_obj,
#'   n_rows = 15L,
#'   primary_keys = list(patients = "person_id"),
#'   foreign_keys = list("visits.person_id" = "patients.person_id")
#' )
#' names(synth)
wr_generate_fake_data <- function(
  report,
  n_rows = 100L,
  seed = NULL,
  primary_keys = NULL,
  foreign_keys = NULL,
  output_dir = NULL,
  format = c("csv", "parquet")
) {
  format <- match.arg(format)
  if (is.character(report) && length(report) == 1L) {
    ext <- tolower(tools::file_ext(report))
    report <- if (ext == "json") wr_read_codebook_json(report) else wr_read_scan_report_xlsx(report)
  }
  if (!inherits(report, "wr_scan_report")) {
    stop("`report` must be a 'wr_scan_report' object or path to a JSON/XLSX report.", call. = FALSE)
  }
  if (!is.null(seed)) {
    set.seed(as.integer(seed))
  }

  tbl_names <- as.character(report$tables$table)
  if (length(tbl_names) == 0L) {
    stop("Scan report contains zero tables.", call. = FALSE)
  }

  # Topological ordering so foreign-key parents generate first
  deps <- stats::setNames(vector("list", length(tbl_names)), tbl_names)
  fk_map <- list()
  if (!is.null(foreign_keys)) {
    for (lhs in names(foreign_keys)) {
      rhs <- foreign_keys[[lhs]]
      lhs_parts <- strsplit(lhs, ".", fixed = TRUE)[[1L]]
      rhs_parts <- strsplit(rhs, ".", fixed = TRUE)[[1L]]
      if (length(lhs_parts) != 2L || length(rhs_parts) != 2L) {
        stop("`foreign_keys` entries must use 'table.column' = 'parent.column' notation.", call. = FALSE)
      }
      child_tbl <- lhs_parts[[1L]]
      parent_tbl <- rhs_parts[[1L]]
      deps[[child_tbl]] <- unique(c(deps[[child_tbl]], parent_tbl))
      fk_map[[lhs]] <- list(
        child_tbl = child_tbl,
        child_col = lhs_parts[[2L]],
        parent_tbl = parent_tbl,
        parent_col = rhs_parts[[2L]]
      )
    }
  }

  ordered_tbls <- character(0)
  remaining <- tbl_names
  while (length(remaining) > 0L) {
    ready <- remaining[vapply(remaining, function(t) all(deps[[t]] %in% ordered_tbls), logical(1))]
    if (length(ready) == 0L) {
      ordered_tbls <- c(ordered_tbls, remaining)
      break
    }
    ordered_tbls <- c(ordered_tbls, ready)
    remaining <- setdiff(remaining, ready)
  }

  out_list <- vector("list", length(tbl_names))
  names(out_list) <- tbl_names

  for (tname in ordered_tbls) {
    n <- if (!is.null(names(n_rows)) && tname %in% names(n_rows)) {
      as.integer(n_rows[[tname]])
    } else {
      as.integer(n_rows[[1L]])
    }
    if (is.na(n) || n < 1L) {
      stop(sprintf("Invalid `n_rows` for table '%s'.", tname), call. = FALSE)
    }

    f_sub <- report$fields[report$fields$table == tname, , drop = FALSE]
    v_sub <- report$values[report$values$table == tname, , drop = FALSE]
    cols_out <- vector("list", nrow(f_sub))
    names(cols_out) <- f_sub$field

    pk_col <- if (!is.null(primary_keys) && tname %in% names(primary_keys)) primary_keys[[tname]] else NULL

    for (j in seq_len(nrow(f_sub))) {
      fr <- f_sub[j, , drop = FALSE]
      fname <- fr$field[[1L]]
      fk_key <- paste0(tname, ".", fname)
      frac_empty <- fr$frac_empty[[1L]]
      if (is.na(frac_empty)) frac_empty <- 0

      if (fk_key %in% names(fk_map)) {
        spec <- fk_map[[fk_key]]
        pool <- out_list[[spec$parent_tbl]][[spec$parent_col]]
        pool <- pool[!is.na(pool)]
        if (length(pool) == 0L) {
          stop(sprintf("Parent FK column '%s.%s' has no non-NA values.", spec$parent_tbl, spec$parent_col), call. = FALSE)
        }
        vec <- sample(pool, size = n, replace = TRUE)
      } else if (!is.null(pk_col) && identical(fname, pk_col)) {
        if (.is_numeric_type(fr$inferred_type[[1L]])) {
          vec <- 100000L + seq_len(n)
        } else {
          vec <- sprintf("SYNTH_PK_%05d", seq_len(n))
        }
        frac_empty <- 0
      } else if (isTRUE(fr$pii_flag[[1L]])) {
        vec <- .synth_pii_column(
          n = n,
          field_name = fname,
          inferred_type = fr$inferred_type[[1L]],
          pii_category = fr$pii_category[[1L]],
          pii_reasons = fr$pii_reasons[[1L]]
        )
      } else {
        fv <- v_sub[v_sub$field == fname, , drop = FALSE]
        vec <- .synth_non_pii_column(n = n, field_row = fr, val_rows = fv)
      }

      if (frac_empty > 0 && frac_empty < 1) {
        na_mask <- stats::runif(n) < frac_empty
        if (any(na_mask)) {
          vec[na_mask] <- NA
        }
      }
      cols_out[[fname]] <- vec
    }

    out_list[[tname]] <- as.data.frame(cols_out, stringsAsFactors = FALSE)
  }

  if (!is.null(output_dir)) {
    dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
    if (format == "csv") {
      for (tname in names(out_list)) {
        fpath <- file.path(output_dir, paste0(tname, ".csv"))
        utils::write.csv(out_list[[tname]], file = fpath, row.names = FALSE, na = "")
      }
    } else {
      con <- .open_duckdb_ephemeral()
      on.exit(.close_duckdb_ephemeral(con), add = TRUE)
      for (tname in names(out_list)) {
        reg_nm <- paste0("_wr_out_", gsub("[^A-Za-z0-9_]", "_", tname))
        duckdb::duckdb_register(con, reg_nm, out_list[[tname]], overwrite = TRUE)
        fpath <- normalizePath(file.path(output_dir, paste0(tname, ".parquet")), winslash = "/", mustWork = FALSE)
        DBI::dbExecute(
          con,
          sprintf("COPY %s TO '%s' (FORMAT PARQUET);", .quote_duckdb_ident(reg_nm), .escape_sql_string(fpath))
        )
      }
    }
    return(invisible(out_list))
  }

  out_list
}
