.resolve_scan_settings <- function(min_cell_count, allow_unsafe_min_cell, max_distinct_values, sample_rows, pii_profile, enclave = "shareable") {
  if (!inherits(pii_profile, "wr_pii_profile")) {
    stop("`pii_profile` must be created with wr_pii_profile().", call. = FALSE)
  }
  enclave <- match.arg(enclave, c("shareable", "local"))
  eff_min <- if (is.null(min_cell_count)) {
    if (identical(enclave, "local")) 1L else pii_profile$min_cell_count
  } else {
    as.integer(min_cell_count)
  }
  if (is.na(eff_min) || eff_min < 1L) {
    stop("`min_cell_count` must be a positive integer.", call. = FALSE)
  }
  if (eff_min < 5L && !identical(enclave, "local") && !isTRUE(allow_unsafe_min_cell)) {
    stop(
      sprintf(
        "`min_cell_count` (%d) is below the k-anonymity floor of 5. Pass `allow_unsafe_min_cell = TRUE` only in synthetic/non-clinical tests.",
        eff_min
      ),
      call. = FALSE
    )
  }
  max_dist <- as.integer(max_distinct_values)
  if (is.na(max_dist) || max_dist < 1L) {
    stop("`max_distinct_values` must be a positive integer.", call. = FALSE)
  }
  if (!is.null(sample_rows)) {
    sample_rows <- as.integer(sample_rows)
    if (is.na(sample_rows) || sample_rows < 1L) {
      stop("`sample_rows` must be NULL or a positive integer.", call. = FALSE)
    }
  }
  list(min_cell_count = eff_min, max_distinct_values = max_dist, sample_rows = sample_rows, enclave = enclave)
}

.assemble_scan_report <- function(results_list, engine, min_cell_count, max_distinct_values, sample_rows, pii_profile, redact_pii, enclave = "shareable") {
  tables_df <- do.call(rbind, lapply(results_list, `[[`, "table"))
  fields_df <- do.call(rbind, lapply(results_list, `[[`, "fields"))
  values_df <- do.call(rbind, lapply(results_list, `[[`, "values"))
  if (is.null(values_df) || nrow(values_df) == 0L) {
    values_df <- data.frame(
      table = character(0),
      field = character(0),
      value = character(0),
      count = integer(0),
      frac = numeric(0),
      stringsAsFactors = FALSE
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
        engine = as.character(engine),
        min_cell_count = as.integer(min_cell_count),
        max_distinct_values = as.integer(max_distinct_values),
        sample_rows = sample_rows,
        pii_preset = pii_profile$preset,
        redact_pii = isTRUE(redact_pii),
        enclave = as.character(enclave)
      ),
      tables = tables_df,
      fields = fields_df,
      values = values_df
    ),
    class = "wr_scan_report"
  )
}

#' Scan Clinical Source Files Using DuckDB
#'
#' @description
#' Profiles one or more source files (`.csv`, `.tsv`, `.txt`, `.parquet`,
#' `.ndjson`, `.jsonl`, and optionally `.sas7bdat`, `.dta`, `.sav` if `'haven'`
#' is installed) or a directory of supported files without loading raw rows
#' into R memory.
#'
#' @param paths Character vector of file paths or a single directory path.
#'   Optionally named to assign custom table names in the report.
#' @param pattern Optional regex filter applied when `paths` is a directory.
#'   Default scans supported extensions.
#' @param recursive Logical; recurse into subdirectories when `paths` is a
#'   directory. Default `FALSE`.
#' @param min_cell_count Minimum cell count for k-anonymity value frequency
#'   suppression. Defaults to `pii_profile$min_cell_count` (`5L`, or `10L` for
#'   `"sg"`).
#' @param allow_unsafe_min_cell Logical; allow `min_cell_count < 5L` for
#'   synthetic testing only. Default `FALSE`.
#' @param max_distinct_values Maximum number of frequent values retained per
#'   non-PII column. Default `100L`.
#' @param sample_rows Optional integer row cap per table (`NULL` scans full
#'   files).
#' @param pii_profile A `"wr_pii_profile"` object from `wr_pii_profile()`.
#' @param redact_pii Logical; mask `values` and `min_val`/`max_val` for flagged
#'   PII columns. Default `TRUE`.
#' @param enclave Privacy zone mode: `"shareable"` (default; enforces the
#'   k-anonymity cell floor) or `"local"` (air-gapped enclave retaining rare
#'   `n >= 1` non-PII terms while still redacting PII fields).
#' @param preserve_code_cols Logical; force CSV/TSV columns whose names match
#'   clinical code identifiers (e.g., `code`, `snomed`, `rxnorm`, `loinc`) to
#'   `VARCHAR` so 17-digit IDs and leading zeros are never coerced to numeric
#'   floats. Default `TRUE`.
#' @param memory_limit Optional DuckDB memory limit string (e.g., `"2GB"`).
#' @param temp_directory Optional DuckDB spill directory path.
#'
#' @return An S3 object of class `"wr_scan_report"`.
#' @export
#'
#' @examples
#' tmp <- tempfile(fileext = ".csv")
#' df <- data.frame(
#'   acc_no = paste0("ACC", 1:12),
#'   sex = rep(c("M", "F"), 6),
#'   hba1c = seq(5.5, 7.7, length.out = 12)
#' )
#' utils::write.csv(df, tmp, row.names = FALSE)
#' rep_obj <- wr_scan_files(tmp)
#' print(rep_obj)
#' unlink(tmp)
wr_scan_files <- function(
  paths,
  pattern = "\\.(csv|tsv|txt|parquet|ndjson|jsonl|sas7bdat|dta|sav)$",
  recursive = FALSE,
  min_cell_count = NULL,
  allow_unsafe_min_cell = FALSE,
  max_distinct_values = 100L,
  sample_rows = NULL,
  pii_profile = wr_pii_profile(),
  redact_pii = TRUE,
  enclave = c("shareable", "local"),
  preserve_code_cols = TRUE,
  memory_limit = NULL,
  temp_directory = NULL
) {
  if (!is.character(paths) || length(paths) == 0L) {
    stop("`paths` must be a non-empty character vector of file or directory paths.", call. = FALSE)
  }

  enclave <- match.arg(enclave)
  cfg <- .resolve_scan_settings(min_cell_count, allow_unsafe_min_cell, max_distinct_values, sample_rows, pii_profile, enclave = enclave)

  file_vec <- character(0)
  if (length(paths) == 1L && dir.exists(paths)) {
    found <- sort(list.files(paths, pattern = pattern, full.names = TRUE, recursive = recursive, ignore.case = TRUE))
    found <- found[!dir.exists(found)]
    if (length(found) == 0L) {
      stop(sprintf("No supported files found in directory: %s", paths), call. = FALSE)
    }
    file_vec <- found
    names(file_vec) <- make.unique(tools::file_path_sans_ext(basename(found)), sep = "_")
  } else {
    missing_files <- paths[!file.exists(paths)]
    if (length(missing_files) > 0L) {
      stop(sprintf("File(s) not found: %s", paste(missing_files, collapse = ", ")), call. = FALSE)
    }
    file_vec <- paths
    nm <- names(paths)
    if (is.null(nm)) {
      nm <- tools::file_path_sans_ext(basename(paths))
    } else {
      blank <- !nzchar(nm)
      nm[blank] <- tools::file_path_sans_ext(basename(paths[blank]))
    }
    names(file_vec) <- make.unique(nm, sep = "_")
  }

  con <- .open_duckdb_ephemeral(memory_limit = memory_limit, temp_directory = temp_directory)
  on.exit(.close_duckdb_ephemeral(con), add = TRUE)

  results <- vector("list", length(file_vec))
  tbl_names <- names(file_vec)
  for (i in seq_along(file_vec)) {
    view_nm <- paste0("_wr_src_", i)
    rel_info <- .register_file_as_view(con, file_vec[[i]], view_nm, preserve_code_cols = preserve_code_cols)
    results[[i]] <- .profile_duckdb_relation(
      con = con,
      rel_name = rel_info$rel_name,
      table_label = tbl_names[[i]],
      min_cell_count = cfg$min_cell_count,
      max_distinct_values = cfg$max_distinct_values,
      sample_rows = cfg$sample_rows,
      pii_profile = pii_profile,
      redact_pii = redact_pii
    )
    .drop_duckdb_relation(con, rel_info)
  }

  .assemble_scan_report(
    results_list = results,
    engine = "duckdb_file",
    min_cell_count = cfg$min_cell_count,
    max_distinct_values = cfg$max_distinct_values,
    sample_rows = cfg$sample_rows,
    pii_profile = pii_profile,
    redact_pii = redact_pii,
    enclave = cfg$enclave
  )
}

#' Scan In-Memory Data Frames Zero-Copy via DuckDB
#'
#' @description
#' Registers one or more in-memory `data.frame` objects in an ephemeral DuckDB
#' session and profiles them with identical privacy and k-anonymity rules.
#'
#' @param data_list Either a single `data.frame` or a named `list` of
#'   `data.frame` objects.
#' @inheritParams wr_scan_files
#'
#' @return An S3 object of class `"wr_scan_report"`.
#' @export
#'
#' @examples
#' df <- data.frame(
#'   mrn = paste0("MRN", 1:12),
#'   diagnosis_group = rep(c("T2DM", "HTN"), 6)
#' )
#' rep_obj <- wr_scan_data(list(cohort = df))
#' summary(rep_obj)
wr_scan_data <- function(
  data_list,
  min_cell_count = NULL,
  allow_unsafe_min_cell = FALSE,
  max_distinct_values = 100L,
  sample_rows = NULL,
  pii_profile = wr_pii_profile(),
  redact_pii = TRUE,
  enclave = c("shareable", "local")
) {
  if (is.data.frame(data_list)) {
    data_list <- list(dataset = data_list)
  }
  if (!is.list(data_list) || length(data_list) == 0L || !all(vapply(data_list, is.data.frame, logical(1)))) {
    stop("`data_list` must be a data.frame or a non-empty list of data.frame objects.", call. = FALSE)
  }
  nm <- names(data_list)
  if (is.null(nm)) {
    nm <- paste0("table_", seq_along(data_list))
  } else {
    blank <- !nzchar(nm)
    nm[blank] <- paste0("table_", which(blank))
  }
  names(data_list) <- make.unique(nm, sep = "_")

  enclave <- match.arg(enclave)
  cfg <- .resolve_scan_settings(min_cell_count, allow_unsafe_min_cell, max_distinct_values, sample_rows, pii_profile, enclave = enclave)

  con <- .open_duckdb_ephemeral()
  on.exit(.close_duckdb_ephemeral(con), add = TRUE)

  results <- vector("list", length(data_list))
  for (i in seq_along(data_list)) {
    tbl_nm <- names(data_list)[[i]]
    reg_nm <- paste0("_wr_df_", i)
    duckdb::duckdb_register(con, reg_nm, data_list[[i]], overwrite = TRUE)
    results[[i]] <- .profile_duckdb_relation(
      con = con,
      rel_name = reg_nm,
      table_label = tbl_nm,
      min_cell_count = cfg$min_cell_count,
      max_distinct_values = cfg$max_distinct_values,
      sample_rows = cfg$sample_rows,
      pii_profile = pii_profile,
      redact_pii = redact_pii
    )
  }

  .assemble_scan_report(
    results_list = results,
    engine = "duckdb_dataframe",
    min_cell_count = cfg$min_cell_count,
    max_distinct_values = cfg$max_distinct_values,
    sample_rows = cfg$sample_rows,
    pii_profile = pii_profile,
    redact_pii = redact_pii,
    enclave = cfg$enclave
  )
}

#' Scan Relational Database Tables via DBI SQL Pushdown
#'
#' @description
#' Profiles tables in any live `DBIConnection` (such as DuckDB, PostgreSQL,
#' SQLite, or ODBC) using SQL pushdown aggregations and in-database k-anonymity
#' filtering.
#'
#' @param con A live `DBIConnection` object.
#' @param tables Optional character vector of table names to scan. When `NULL`
#'   (default), discovers user tables in `con` (excluding internal SQLite
#'   metadata tables).
#' @param schema Optional schema name passed to `DBI::Id()`.
#' @inheritParams wr_scan_files
#'
#' @return An S3 object of class `"wr_scan_report"`.
#' @export
#'
#' @examples
#' if (requireNamespace("RSQLite", quietly = TRUE)) {
#'   con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
#'   DBI::dbWriteTable(con, "visits", data.frame(
#'     visit_id = paste0("V", 1:10),
#'     care_site = rep(c("ED", "WARD"), 5)
#'   ))
#'   rep_obj <- wr_scan_db(con)
#'   DBI::dbDisconnect(con)
#'   print(rep_obj)
#' }
wr_scan_db <- function(
  con,
  tables = NULL,
  schema = NULL,
  min_cell_count = NULL,
  allow_unsafe_min_cell = FALSE,
  max_distinct_values = 100L,
  sample_rows = NULL,
  pii_profile = wr_pii_profile(),
  redact_pii = TRUE,
  enclave = c("shareable", "local")
) {
  if (!inherits(con, "DBIConnection")) {
    stop("`con` must be a valid DBIConnection object.", call. = FALSE)
  }
  enclave <- match.arg(enclave)
  cfg <- .resolve_scan_settings(min_cell_count, allow_unsafe_min_cell, max_distinct_values, sample_rows, pii_profile, enclave = enclave)

  if (is.null(tables)) {
    tables <- DBI::dbListTables(con)
    tables <- tables[!grepl("^sqlite_", tables)]
  }
  if (length(tables) == 0L) {
    stop("No database tables found or specified to scan.", call. = FALSE)
  }

  is_duck <- inherits(con, "duckdb_connection") && is.null(schema)
  results <- vector("list", length(tables))
  for (i in seq_along(tables)) {
    tbl_nm <- as.character(tables[[i]])
    if (is_duck) {
      results[[i]] <- .profile_duckdb_relation(
        con = con,
        rel_name = tbl_nm,
        table_label = tbl_nm,
        min_cell_count = cfg$min_cell_count,
        max_distinct_values = cfg$max_distinct_values,
        sample_rows = cfg$sample_rows,
        pii_profile = pii_profile,
        redact_pii = redact_pii
      )
    } else {
      tid <- if (!is.null(schema) && nzchar(schema)) DBI::Id(schema = schema, table = tbl_nm) else tbl_nm
      results[[i]] <- .profile_dbi_table(
        con = con,
        table_id = tid,
        table_label = tbl_nm,
        min_cell_count = cfg$min_cell_count,
        max_distinct_values = cfg$max_distinct_values,
        sample_rows = cfg$sample_rows,
        pii_profile = pii_profile,
        redact_pii = redact_pii
      )
    }
  }

  .assemble_scan_report(
    results_list = results,
    engine = if (is_duck) "duckdb_dbi" else paste0("dbi_", class(con)[[1L]]),
    min_cell_count = cfg$min_cell_count,
    max_distinct_values = cfg$max_distinct_values,
    sample_rows = cfg$sample_rows,
    pii_profile = pii_profile,
    redact_pii = redact_pii,
    enclave = cfg$enclave
  )
}

#' @export
print.wr_scan_report <- function(x, ...) {
  n_tbl <- nrow(x$tables)
  n_fld <- nrow(x$fields)
  n_pii <- sum(isTRUE(x$fields$pii_flag) | x$fields$pii_flag, na.rm = TRUE)
  cat(sprintf("<wr_scan_report engine='%s' preset='%s'>\n", x$meta$engine, x$meta$pii_preset))
  cat(sprintf(
    "  tables: %d | fields: %d | pii_redacted: %d | min_cell_count: %d\n",
    n_tbl, n_fld, n_pii, x$meta$min_cell_count
  ))
  if (n_tbl > 0L) {
    print(x$tables, row.names = FALSE)
  }
  invisible(x)
}

#' @export
summary.wr_scan_report <- function(object, ...) {
  tbls <- object$tables
  flds <- object$fields
  pii_by_tbl <- vapply(tbls$table, function(t) {
    sub <- flds[flds$table == t, , drop = FALSE]
    sum(sub$pii_flag, na.rm = TRUE)
  }, integer(1))
  out <- cbind(tbls, pii_fields = pii_by_tbl)
  rownames(out) <- NULL
  out
}
