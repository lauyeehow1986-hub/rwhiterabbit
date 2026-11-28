#' Write a Machine-Readable Frictionless JSON Codebook
#'
#' @description
#' Serializes a `"wr_scan_report"` into a Frictionless-aligned JSON codebook
#' (`rwhiterabbit_codebook_v1`) containing privacy-redacted schemas and
#' k-anonymized value summaries for downstream `'rrabbit'` and `'rusagi'`
#' workflows.
#'
#' @param report A `"wr_scan_report"` object.
#' @param path Output `.json` file path.
#' @param pretty Logical; pretty-print JSON. Default `TRUE`.
#'
#' @return Invisibly returns the normalized output file path.
#' @export
#'
#' @examples
#' rep_obj <- wr_scan_data(list(labs = data.frame(
#'   unit = rep(c("mmol/L", "mg/dL"), 6),
#'   val = seq(4.1, 6.3, length.out = 12)
#' )))
#' out_json <- tempfile(fileext = ".json")
#' wr_write_codebook_json(rep_obj, out_json)
#' unlink(out_json)
wr_write_codebook_json <- function(report, path, pretty = TRUE) {
  if (!inherits(report, "wr_scan_report")) {
    stop("`report` must be a 'wr_scan_report' object.", call. = FALSE)
  }
  if (!is.character(path) || length(path) != 1L || !nzchar(path)) {
    stop("`path` must be a non-empty file path string.", call. = FALSE)
  }

  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)

  resources <- lapply(seq_len(nrow(report$tables)), function(i) {
    t_row <- report$tables[i, , drop = FALSE]
    tname <- t_row$table[[1L]]
    f_sub <- report$fields[report$fields$table == tname, , drop = FALSE]
    v_sub <- report$values[report$values$table == tname, , drop = FALSE]

    fields_list <- lapply(seq_len(nrow(f_sub)), function(j) {
      fr <- f_sub[j, , drop = FALSE]
      fname <- fr$field[[1L]]
      fv <- v_sub[v_sub$field == fname, , drop = FALSE]
      top_vals <- lapply(seq_len(nrow(fv)), function(k) {
        list(
          value = fv$value[[k]],
          count = as.integer(fv$count[[k]]),
          frac = as.numeric(fv$frac[[k]])
        )
      })
      list(
        name = fname,
        type = fr$inferred_type[[1L]],
        stats = list(
          n_rows = as.integer(fr$n_rows[[1L]]),
          n_empty = as.integer(fr$n_empty[[1L]]),
          frac_empty = as.numeric(fr$frac_empty[[1L]]),
          n_distinct = as.integer(fr$n_distinct[[1L]]),
          max_length = if (is.na(fr$max_length[[1L]])) NULL else as.integer(fr$max_length[[1L]]),
          min_val = if (is.na(fr$min_val[[1L]])) NULL else fr$min_val[[1L]],
          max_val = if (is.na(fr$max_val[[1L]])) NULL else fr$max_val[[1L]],
          mean = if (is.na(fr$mean[[1L]])) NULL else as.numeric(fr$mean[[1L]]),
          sd = if (is.na(fr$sd[[1L]])) NULL else as.numeric(fr$sd[[1L]]),
          q25 = if (is.na(fr$q25[[1L]])) NULL else as.numeric(fr$q25[[1L]]),
          median = if (is.na(fr$median[[1L]])) NULL else as.numeric(fr$median[[1L]]),
          q75 = if (is.na(fr$q75[[1L]])) NULL else as.numeric(fr$q75[[1L]])
        ),
        privacy = list(
          pii_flag = isTRUE(fr$pii_flag[[1L]]),
          pii_category = fr$pii_category[[1L]],
          pii_reasons = fr$pii_reasons[[1L]]
        ),
        top_values = top_vals
      )
    })

    list(
      name = tname,
      profile = "tabular-data-resource",
      n_rows = as.integer(t_row$n_rows[[1L]]),
      n_cols = as.integer(t_row$n_cols[[1L]]),
      sampled_rows = as.integer(t_row$sampled_rows[[1L]]),
      schema = list(fields = fields_list)
    )
  })

  payload <- list(
    format = "rwhiterabbit_codebook_v1",
    meta = report$meta,
    resources = resources
  )

  jsonlite::write_json(payload, path = path, auto_unbox = TRUE, null = "null", na = "null", pretty = isTRUE(pretty))
  invisible(normalizePath(path, winslash = "/", mustWork = FALSE))
}

#' Read a Machine-Readable JSON Codebook
#'
#' @description
#' Loads a JSON file created by `wr_write_codebook_json()` and reconstructs the
#' corresponding `"wr_scan_report"` object.
#'
#' @param path Path to an existing `rwhiterabbit_codebook_v1` JSON file.
#'
#' @return An S3 object of class `"wr_scan_report"`.
#' @export
#'
#' @examples
#' rep_obj <- wr_scan_data(list(labs = data.frame(
#'   unit = rep(c("mmol/L", "mg/dL"), 6),
#'   val = seq(4.1, 6.3, length.out = 12)
#' )))
#' out_json <- tempfile(fileext = ".json")
#' wr_write_codebook_json(rep_obj, out_json)
#' rep_back <- wr_read_codebook_json(out_json)
#' print(rep_back)
#' unlink(out_json)
wr_read_codebook_json <- function(path) {
  if (!is.character(path) || length(path) != 1L || !file.exists(path)) {
    stop(sprintf("Codebook JSON file not found: %s", as.character(path)), call. = FALSE)
  }
  raw <- jsonlite::read_json(path, simplifyVector = FALSE)
  if (!is.list(raw) || !identical(raw$format, "rwhiterabbit_codebook_v1")) {
    stop("Unsupported or invalid JSON codebook format.", call. = FALSE)
  }

  as_int1 <- function(x) if (is.null(x)) NA_integer_ else as.integer(x)
  as_num1 <- function(x) if (is.null(x)) NA_real_ else as.numeric(x)
  as_chr1 <- function(x) if (is.null(x)) NA_character_ else as.character(x)

  table_rows <- list()
  field_rows <- list()
  value_rows <- list()

  for (res in raw$resources) {
    tname <- as.character(res$name)
    table_rows[[length(table_rows) + 1L]] <- data.frame(
      table = tname,
      n_rows = as_int1(res$n_rows),
      n_cols = as_int1(res$n_cols),
      sampled_rows = as_int1(res$sampled_rows),
      stringsAsFactors = FALSE
    )

    for (fld in res$schema$fields) {
      st <- fld$stats
      pr <- fld$privacy
      fname <- as.character(fld$name)
      field_rows[[length(field_rows) + 1L]] <- data.frame(
        table = tname,
        field = fname,
        inferred_type = as.character(fld$type),
        n_rows = as_int1(st$n_rows),
        n_empty = as_int1(st$n_empty),
        frac_empty = as_num1(st$frac_empty),
        n_distinct = as_int1(st$n_distinct),
        max_length = as_int1(st$max_length),
        min_val = as_chr1(st$min_val),
        max_val = as_chr1(st$max_val),
        mean = as_num1(st$mean),
        sd = as_num1(st$sd),
        q25 = as_num1(st$q25),
        median = as_num1(st$median),
        q75 = as_num1(st$q75),
        pii_flag = isTRUE(pr$pii_flag),
        pii_category = as.character(pr$pii_category %||% ""),
        pii_reasons = as.character(pr$pii_reasons %||% ""),
        stringsAsFactors = FALSE
      )

      for (tv in fld$top_values) {
        value_rows[[length(value_rows) + 1L]] <- data.frame(
          table = tname,
          field = fname,
          value = as.character(tv$value),
          count = as_int1(tv$count),
          frac = as_num1(tv$frac),
          stringsAsFactors = FALSE
        )
      }
    }
  }

  tables_df <- if (length(table_rows) > 0L) do.call(rbind, table_rows) else data.frame(
    table = character(0), n_rows = integer(0), n_cols = integer(0), sampled_rows = integer(0),
    stringsAsFactors = FALSE
  )
  fields_df <- if (length(field_rows) > 0L) do.call(rbind, field_rows) else data.frame(
    table = character(0), field = character(0), inferred_type = character(0), n_rows = integer(0),
    n_empty = integer(0), frac_empty = numeric(0), n_distinct = integer(0), max_length = integer(0),
    min_val = character(0), max_val = character(0), mean = numeric(0), sd = numeric(0),
    q25 = numeric(0), median = numeric(0), q75 = numeric(0), pii_flag = logical(0),
    pii_category = character(0), pii_reasons = character(0), stringsAsFactors = FALSE
  )
  values_df <- if (length(value_rows) > 0L) do.call(rbind, value_rows) else data.frame(
    table = character(0), field = character(0), value = character(0),
    count = integer(0), frac = numeric(0), stringsAsFactors = FALSE
  )
  rownames(tables_df) <- NULL
  rownames(fields_df) <- NULL
  rownames(values_df) <- NULL

  structure(
    list(
      meta = raw$meta,
      tables = tables_df,
      fields = fields_df,
      values = values_df
    ),
    class = "wr_scan_report"
  )
}

`%||%` <- function(x, y) if (is.null(x)) y else x

#' Extract Zero-PHI Source Terms for Terminology Mapping
#'
#' @description
#' Extracts safe, k-anonymized categorical terms from a `"wr_scan_report"` into
#' a standard data frame (`source_code`, `source_label`, `frequency`,
#' `domain_hint`) suitable for `'rusagi'` or SSSOM automapping workflows.
#' Refuses to export if the requested column is flagged as PII.
#'
#' @param report A `"wr_scan_report"` object.
#' @param table Table name in `report$tables$table`.
#' @param code_field Non-PII column name containing source codes or terms.
#' @param label_field Optional non-PII label column name (validated for PII;
#'   when `NULL`, defaults `source_label` to `source_code`).
#' @param domain_hint Optional OMOP domain hint (e.g., `"Condition"`, `"Drug"`,
#'   `"Measurement"`).
#'
#' @return A `data.frame` with columns `source_code`, `source_label`,
#'   `frequency`, and `domain_hint`.
#' @export
#'
#' @examples
#' rep_obj <- wr_scan_data(list(dx = data.frame(
#'   icd10_code = c(rep("E11.9", 6), rep("I10", 6)),
#'   stringsAsFactors = FALSE
#' )))
#' wr_extract_terms(rep_obj, table = "dx", code_field = "icd10_code", domain_hint = "Condition")
wr_extract_terms <- function(report, table, code_field, label_field = NULL, domain_hint = NULL) {
  if (!inherits(report, "wr_scan_report")) {
    stop("`report` must be a 'wr_scan_report' object.", call. = FALSE)
  }
  f_tbl <- report$fields[report$fields$table == table, , drop = FALSE]
  if (nrow(f_tbl) == 0L) {
    stop(sprintf("Table '%s' not found in scan report.", table), call. = FALSE)
  }
  code_row <- f_tbl[f_tbl$field == code_field, , drop = FALSE]
  if (nrow(code_row) == 0L) {
    stop(sprintf("Field '%s' not found in table '%s'.", code_field, table), call. = FALSE)
  }
  if (isTRUE(code_row$pii_flag[[1L]])) {
    stop(sprintf("Refusing to extract terms from PII-flagged column '%s.%s'.", table, code_field), call. = FALSE)
  }

  if (!is.null(label_field)) {
    lbl_row <- f_tbl[f_tbl$field == label_field, , drop = FALSE]
    if (nrow(lbl_row) == 0L) {
      stop(sprintf("Label field '%s' not found in table '%s'.", label_field, table), call. = FALSE)
    }
    if (isTRUE(lbl_row$pii_flag[[1L]])) {
      stop(sprintf("Refusing to extract terms referencing PII-flagged label column '%s.%s'.", table, label_field), call. = FALSE)
    }
  }

  vals <- report$values[
    report$values$table == table &
      report$values$field == code_field &
      report$values$value != "<other/suppressed>",
    ,
    drop = FALSE
  ]

  if (nrow(vals) == 0L) {
    return(data.frame(
      source_code = character(0),
      source_label = character(0),
      frequency = integer(0),
      domain_hint = character(0),
      stringsAsFactors = FALSE
    ))
  }

  out <- data.frame(
    source_code = as.character(vals$value),
    source_label = as.character(vals$value),
    frequency = as.integer(vals$count),
    domain_hint = rep(if (is.null(domain_hint)) "" else as.character(domain_hint), nrow(vals)),
    stringsAsFactors = FALSE
  )
  rownames(out) <- NULL
  attr(out, "enclave") <- report$meta$enclave %||% "shareable"
  out
}
