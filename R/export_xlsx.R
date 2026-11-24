.make_unique_sheet_names <- function(table_names, reserved = c("Field Overview", "Table Overview")) {
  used <- tolower(reserved)
  out <- character(length(table_names))
  for (i in seq_along(table_names)) {
    cleaned <- gsub("[:\\\\/?*\\[\\]]", "_", as.character(table_names[[i]]))
    cleaned <- trimws(cleaned)
    if (!nzchar(cleaned)) {
      cleaned <- paste0("Table_", i)
    }
    base_nm <- substr(cleaned, 1L, 31L)
    cand <- base_nm
    suffix_idx <- 1L
    while (tolower(cand) %in% used) {
      suf <- paste0("_", suffix_idx)
      cand <- paste0(substr(base_nm, 1L, 31L - nchar(suf)), suf)
      suffix_idx <- suffix_idx + 1L
    }
    used <- c(used, tolower(cand))
    out[[i]] <- cand
  }
  out
}

#' Write a WhiteRabbit-Compatible Excel Scan Report
#'
#' @description
#' Exports a `"wr_scan_report"` object to an `.xlsx` workbook containing
#' `Field Overview`, `Table Overview`, and one paired value-frequency sheet per
#' source table. Requires the optional `'writexl'` package.
#'
#' @param report A `"wr_scan_report"` object.
#' @param path Output `.xlsx` file path.
#'
#' @return Invisibly returns the normalized output file path.
#' @export
#'
#' @examples
#' if (requireNamespace("writexl", quietly = TRUE)) {
#'   rep_obj <- wr_scan_data(list(patients = data.frame(
#'     acc_no = paste0("ACC", 1:10),
#'     sex = rep(c("M", "F"), 5)
#'   )))
#'   out_xlsx <- tempfile(fileext = ".xlsx")
#'   wr_write_scan_report_xlsx(rep_obj, out_xlsx)
#'   unlink(out_xlsx)
#' }
wr_write_scan_report_xlsx <- function(report, path) {
  if (!inherits(report, "wr_scan_report")) {
    stop("`report` must be a 'wr_scan_report' object.", call. = FALSE)
  }
  if (!requireNamespace("writexl", quietly = TRUE)) {
    stop("Package 'writexl' is required to write ScanReport.xlsx files.", call. = FALSE)
  }
  if (!is.character(path) || length(path) != 1L || !nzchar(path)) {
    stop("`path` must be a non-empty file path string.", call. = FALSE)
  }

  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)

  flds <- report$fields
  frac_uniq <- ifelse(flds$n_rows > 0L, round(flds$n_distinct / flds$n_rows, 6), NA_real_)
  field_overview <- data.frame(
    Table = flds$table,
    Field = flds$field,
    Description = ifelse(flds$pii_flag, paste0("Redacted PII (", flds$pii_category, ")"), ""),
    Type = flds$inferred_type,
    `Max length` = flds$max_length,
    `N rows` = flds$n_rows,
    `N rows checked` = flds$n_rows,
    `N empty` = flds$n_empty,
    `Fraction empty` = flds$frac_empty,
    `N unique values` = flds$n_distinct,
    `Fraction unique` = frac_uniq,
    Average = flds$mean,
    `Standard Deviation` = flds$sd,
    Min = flds$min_val,
    `25%` = flds$q25,
    Median = flds$median,
    `75%` = flds$q75,
    Max = flds$max_val,
    `PII flagged` = flds$pii_flag,
    `PII category` = flds$pii_category,
    `PII reasons` = flds$pii_reasons,
    check.names = FALSE,
    stringsAsFactors = FALSE
  )

  tbls <- report$tables
  n_empty_fields <- vapply(tbls$table, function(t) {
    sub <- flds[flds$table == t, , drop = FALSE]
    sum(sub$n_empty == sub$n_rows, na.rm = TRUE)
  }, integer(1))
  table_overview <- data.frame(
    Table = tbls$table,
    `N rows` = tbls$n_rows,
    `N rows checked` = tbls$sampled_rows,
    `N Fields` = tbls$n_cols,
    `N Fields Empty` = as.integer(n_empty_fields),
    check.names = FALSE,
    stringsAsFactors = FALSE
  )

  sheets <- list(
    `Field Overview` = field_overview,
    `Table Overview` = table_overview
  )

  tbl_names <- as.character(tbls$table)
  sheet_names <- .make_unique_sheet_names(tbl_names, reserved = names(sheets))
  vals_all <- report$values

  for (idx in seq_along(tbl_names)) {
    tname <- tbl_names[[idx]]
    sname <- sheet_names[[idx]]
    t_fields <- flds$field[flds$table == tname]
    t_vals <- vals_all[vals_all$table == tname, , drop = FALSE]

    per_field_cols <- list()
    max_rows <- 0L
    for (fname in t_fields) {
      f_sub <- t_vals[t_vals$field == fname, , drop = FALSE]
      if (nrow(f_sub) > 0L) {
        max_rows <- max(max_rows, nrow(f_sub))
        per_field_cols[[length(per_field_cols) + 1L]] <- list(
          fname = fname,
          vals = f_sub$value,
          cnts = f_sub$count
        )
      }
    }

    if (length(per_field_cols) == 0L || max_rows == 0L) {
      sheets[[sname]] <- data.frame(
        Note = "All field value distributions were redacted (PII) or suppressed below min_cell_count.",
        stringsAsFactors = FALSE
      )
    } else {
      col_names <- character(length(per_field_cols) * 2L)
      out_cols <- vector("list", length(per_field_cols) * 2L)
      for (k in seq_along(per_field_cols)) {
        item <- per_field_cols[[k]]
        pad <- max_rows - length(item$vals)
        v_vec <- c(as.character(item$vals), rep(NA_character_, pad))
        c_vec <- c(as.integer(item$cnts), rep(NA_integer_, pad))
        pos_v <- (k - 1L) * 2L + 1L
        pos_c <- pos_v + 1L
        out_cols[[pos_v]] <- v_vec
        out_cols[[pos_c]] <- c_vec
        col_names[[pos_v]] <- item$fname
        col_names[[pos_c]] <- paste0(item$fname, " [Frequency]")
      }
      sheet_df <- as.data.frame(out_cols, stringsAsFactors = FALSE)
      names(sheet_df) <- col_names
      sheets[[sname]] <- sheet_df
    }
  }

  writexl::write_xlsx(sheets, path = path)
  invisible(normalizePath(path, winslash = "/", mustWork = FALSE))
}

#' Read a WhiteRabbit or rwhiterabbit Excel Scan Report
#'
#' @description
#' Imports a `ScanReport.xlsx` workbook created by `wr_write_scan_report_xlsx()`
#' or legacy Java `'WhiteRabbit'` into a `"wr_scan_report"` object. Requires
#' the optional `'readxl'` package.
#'
#' @param path Path to an existing `.xlsx` scan report.
#'
#' @return An S3 object of class `"wr_scan_report"`.
#' @export
#'
#' @examples
#' if (requireNamespace("writexl", quietly = TRUE) &&
#'     requireNamespace("readxl", quietly = TRUE)) {
#'   rep_obj <- wr_scan_data(list(patients = data.frame(
#'     sex = rep(c("M", "F"), 6),
#'     age = seq(20, 42, by = 2)
#'   )))
#'   out_xlsx <- tempfile(fileext = ".xlsx")
#'   wr_write_scan_report_xlsx(rep_obj, out_xlsx)
#'   rep_back <- wr_read_scan_report_xlsx(out_xlsx)
#'   print(rep_back)
#'   unlink(out_xlsx)
#' }
wr_read_scan_report_xlsx <- function(path) {
  if (!requireNamespace("readxl", quietly = TRUE)) {
    stop("Package 'readxl' is required to read ScanReport.xlsx files.", call. = FALSE)
  }
  if (!is.character(path) || length(path) != 1L || !file.exists(path)) {
    stop(sprintf("Excel scan report not found: %s", as.character(path)), call. = FALSE)
  }

  sheet_names <- readxl::excel_sheets(path)
  if (!("Field Overview" %in% sheet_names)) {
    stop("Workbook does not contain a 'Field Overview' sheet.", call. = FALSE)
  }

  raw_fo <- as.data.frame(
    readxl::read_excel(path, sheet = "Field Overview", .name_repair = "minimal"),
    check.names = FALSE,
    stringsAsFactors = FALSE
  )
  # Filter Java WhiteRabbit blank separator rows
  if (all(c("Table", "Field") %in% names(raw_fo))) {
    keep_fo <- !is.na(raw_fo$Table) & nzchar(trimws(as.character(raw_fo$Table))) &
      !is.na(raw_fo$Field) & nzchar(trimws(as.character(raw_fo$Field)))
    raw_fo <- raw_fo[keep_fo, , drop = FALSE]
  }
  pick_col <- function(df, candidates, default) {
    for (nm in candidates) {
      if (nm %in% names(df)) return(df[[nm]])
    }
    rep(default, nrow(df))
  }

  n_rows_col <- suppressWarnings(as.integer(pick_col(raw_fo, c("N rows"), 0L)))
  n_rows_chk <- suppressWarnings(as.integer(pick_col(raw_fo, c("N rows checked", "N rows"), 0L)))
  n_rows_eff <- ifelse(is.na(n_rows_col) | n_rows_col < 0L, n_rows_chk, n_rows_col)
  frac_empty_col <- suppressWarnings(as.numeric(pick_col(raw_fo, c("Fraction empty"), 0)))
  n_empty_col <- suppressWarnings(as.integer(pick_col(raw_fo, c("N empty"), NA_integer_)))
  missing_empty <- is.na(n_empty_col) & !is.na(frac_empty_col) & !is.na(n_rows_eff)
  if (any(missing_empty)) {
    n_empty_col[missing_empty] <- as.integer(round(frac_empty_col[missing_empty] * n_rows_eff[missing_empty]))
  }
  n_empty_col[is.na(n_empty_col)] <- 0L

  fields_df <- data.frame(
    table = as.character(pick_col(raw_fo, c("Table"), "")),
    field = as.character(pick_col(raw_fo, c("Field"), "")),
    inferred_type = as.character(pick_col(raw_fo, c("Type"), "VARCHAR")),
    n_rows = n_rows_eff,
    n_empty = n_empty_col,
    frac_empty = frac_empty_col,
    n_distinct = suppressWarnings(as.integer(pick_col(raw_fo, c("N unique values", "N unique", "Value counts"), NA_integer_))),
    max_length = suppressWarnings(as.integer(pick_col(raw_fo, c("Max length"), NA_integer_))),
    min_val = as.character(pick_col(raw_fo, c("Min", "Minimum"), NA_character_)),
    max_val = as.character(pick_col(raw_fo, c("Max", "Maximum"), NA_character_)),
    mean = suppressWarnings(as.numeric(pick_col(raw_fo, c("Average", "Mean"), NA_real_))),
    sd = suppressWarnings(as.numeric(pick_col(raw_fo, c("Standard Deviation", "Standard deviation", "SD"), NA_real_))),
    q25 = suppressWarnings(as.numeric(pick_col(raw_fo, c("25%", "Q25", "25th percentile"), NA_real_))),
    median = suppressWarnings(as.numeric(pick_col(raw_fo, c("Median"), NA_real_))),
    q75 = suppressWarnings(as.numeric(pick_col(raw_fo, c("75%", "Q75", "75th percentile"), NA_real_))),
    pii_flag = as.logical(pick_col(raw_fo, c("PII flagged"), FALSE)),
    pii_category = as.character(pick_col(raw_fo, c("PII category"), "")),
    pii_reasons = as.character(pick_col(raw_fo, c("PII reasons"), "")),
    stringsAsFactors = FALSE
  )
  fields_df$pii_flag[is.na(fields_df$pii_flag)] <- FALSE
  fields_df$pii_category[is.na(fields_df$pii_category)] <- ""
  fields_df$pii_reasons[is.na(fields_df$pii_reasons)] <- ""

  if ("Table Overview" %in% sheet_names) {
    raw_to <- as.data.frame(
      readxl::read_excel(path, sheet = "Table Overview", .name_repair = "minimal"),
      check.names = FALSE,
      stringsAsFactors = FALSE
    )
    if ("Table" %in% names(raw_to)) {
      raw_to <- raw_to[!is.na(raw_to$Table) & nzchar(trimws(as.character(raw_to$Table))), , drop = FALSE]
    }
    to_nrows <- suppressWarnings(as.integer(pick_col(raw_to, c("N rows"), 0L)))
    to_chk <- suppressWarnings(as.integer(pick_col(raw_to, c("Sampled rows", "N rows checked", "N rows"), 0L)))
    to_nrows <- ifelse(is.na(to_nrows) | to_nrows < 0L, to_chk, to_nrows)
    to_ncols <- suppressWarnings(as.integer(pick_col(raw_to, c("N Fields", "N fields", "N cols"), 0L)))
    tables_df <- data.frame(
      table = as.character(pick_col(raw_to, c("Table"), "")),
      n_rows = to_nrows,
      n_cols = to_ncols,
      sampled_rows = ifelse(is.na(to_chk) | to_chk < 0L, to_nrows, to_chk),
      stringsAsFactors = FALSE
    )
  } else {
    u_tbls <- unique(fields_df$table)
    tables_df <- data.frame(
      table = u_tbls,
      n_rows = vapply(u_tbls, function(t) max(fields_df$n_rows[fields_df$table == t], 0L, na.rm = TRUE), integer(1)),
      n_cols = vapply(u_tbls, function(t) sum(fields_df$table == t), integer(1)),
      sampled_rows = vapply(u_tbls, function(t) max(fields_df$n_rows[fields_df$table == t], 0L, na.rm = TRUE), integer(1)),
      stringsAsFactors = FALSE
    )
  }

  tbl_names <- as.character(tables_df$table)
  expected_sheets <- .make_unique_sheet_names(tbl_names, reserved = c("Field Overview", "Table Overview"))
  val_chunks <- list()

  for (idx in seq_along(tbl_names)) {
    tname <- tbl_names[[idx]]
    sname <- expected_sheets[[idx]]
    if (!(sname %in% sheet_names)) {
      if (tname %in% sheet_names) sname <- tname else next
    }
    sdf <- as.data.frame(
      readxl::read_excel(path, sheet = sname, .name_repair = "minimal"),
      check.names = FALSE,
      stringsAsFactors = FALSE
    )
    if (ncol(sdf) < 2L || nrow(sdf) == 0L) next
    t_nrows <- tables_df$n_rows[tables_df$table == tname][[1L]]

    col_idx <- 1L
    while (col_idx + 1L <= ncol(sdf)) {
      fname <- names(sdf)[[col_idx]]
      v_vec <- as.character(sdf[[col_idx]])
      c_vec <- suppressWarnings(as.integer(sdf[[col_idx + 1L]]))
      keep <- !is.na(v_vec) & nzchar(v_vec) & !is.na(c_vec)
      if (any(keep)) {
        cnts <- c_vec[keep]
        val_chunks[[length(val_chunks) + 1L]] <- data.frame(
          table = rep(tname, sum(keep)),
          field = rep(fname, sum(keep)),
          value = v_vec[keep],
          count = cnts,
          frac = if (t_nrows > 0L) round(cnts / t_nrows, 6) else NA_real_,
          stringsAsFactors = FALSE
        )
      }
      col_idx <- col_idx + 2L
    }
  }

  values_df <- if (length(val_chunks) > 0L) {
    do.call(rbind, val_chunks)
  } else {
    data.frame(
      table = character(0), field = character(0), value = character(0),
      count = integer(0), frac = numeric(0), stringsAsFactors = FALSE
    )
  }
  rownames(tables_df) <- NULL
  rownames(fields_df) <- NULL
  rownames(values_df) <- NULL

  structure(
    list(
      meta = list(
        package = "rwhiterabbit",
        format_version = "rwhiterabbit_scan_v1",
        scanned_at_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
        engine = "readxl_import",
        min_cell_count = if (nrow(values_df) > 0L) min(values_df$count, na.rm = TRUE) else 5L,
        max_distinct_values = 100L,
        sample_rows = NULL,
        pii_preset = "imported",
        redact_pii = TRUE
      ),
      tables = tables_df,
      fields = fields_df,
      values = values_df
    ),
    class = "wr_scan_report"
  )
}
