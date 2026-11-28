.open_duckdb_ephemeral <- function(memory_limit = NULL, temp_directory = NULL, threads = NULL) {
  ephem_dir <- NULL
  if (is.null(temp_directory) || !nzchar(temp_directory)) {
    ephem_dir <- tempfile("wr_duckdb_")
    duck_dir <- ephem_dir
  } else {
    duck_dir <- as.character(temp_directory)
  }
  ext_dir <- file.path(duck_dir, "extensions")
  sec_dir <- file.path(duck_dir, "stored_secrets")
  tmp_dir <- file.path(duck_dir, "tmp")
  dir.create(ext_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(sec_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(tmp_dir, recursive = TRUE, showWarnings = FALSE)

  cfg <- list(
    extension_directory = normalizePath(ext_dir, winslash = "/", mustWork = FALSE),
    secret_directory = normalizePath(sec_dir, winslash = "/", mustWork = FALSE),
    temp_directory = normalizePath(tmp_dir, winslash = "/", mustWork = FALSE)
  )
  in_cran_check <- nzchar(Sys.getenv("_R_CHECK_LIMIT_CORES_")) ||
    nzchar(Sys.getenv("_R_CHECK_PACKAGE_NAME_")) ||
    identical(Sys.getenv("NOT_CRAN"), "false")
  if (!is.null(threads)) {
    cfg$threads <- as.character(as.integer(threads))
  } else if (in_cran_check) {
    cfg$threads <- "2"
  }
  if (!is.null(memory_limit) && nzchar(memory_limit)) {
    cfg$memory_limit <- as.character(memory_limit)
  }

  con <- DBI::dbConnect(duckdb::duckdb(config = cfg), dbdir = ":memory:")
  attr(con, "wr_ephemeral_dir") <- ephem_dir
  con
}

.close_duckdb_ephemeral <- function(con) {
  ephem_dir <- attr(con, "wr_ephemeral_dir")
  try(DBI::dbDisconnect(con, shutdown = TRUE), silent = TRUE)
  if (!is.null(ephem_dir) && dir.exists(ephem_dir)) {
    unlink(ephem_dir, recursive = TRUE)
  }
  invisible(NULL)
}

.quote_duckdb_ident <- function(name) {
  paste0("\"", gsub("\"", "\"\"", as.character(name), fixed = TRUE), "\"")
}

.escape_sql_string <- function(val) {
  gsub("'", "''", as.character(val), fixed = TRUE)
}

.detect_code_columns_sql <- function(con, esc_path, delim_clause = "") {
  probe_sql <- sprintf(
    "DESCRIBE SELECT * FROM read_csv_auto('%s', %sheader = true, sample_size = 1);",
    esc_path, delim_clause
  )
  desc <- tryCatch(DBI::dbGetQuery(con, probe_sql), error = function(e) NULL)
  if (is.null(desc) || !("column_name" %in% names(desc)) || nrow(desc) == 0L) {
    return("")
  }
  cols <- as.character(desc$column_name)
  is_code <- grepl(
    "(^|_)(code|snomed|rxnorm|loinc|icd|cpt|ndc|npi|atc|tosp|achi|modality|concept_code)($|_)",
    cols,
    ignore.case = TRUE
  )
  code_cols <- cols[is_code]
  if (length(code_cols) == 0L) {
    return("")
  }
  entries <- vapply(code_cols, function(cn) {
    sprintf("'%s': 'VARCHAR'", .escape_sql_string(cn))
  }, character(1L))
  sprintf(", types = {%s}", paste(entries, collapse = ", "))
}

.register_file_as_view <- function(con, file_path, view_name, preserve_code_cols = TRUE) {
  if (!file.exists(file_path)) {
    stop(sprintf("Source file does not exist: %s", file_path), call. = FALSE)
  }
  ext <- tolower(tools::file_ext(file_path))
  norm_path <- normalizePath(file_path, winslash = "/", mustWork = TRUE)
  esc_path <- .escape_sql_string(norm_path)
  q_rel <- .quote_duckdb_ident(view_name)

  if (ext %in% c("csv", "txt")) {
    types_clause <- if (isTRUE(preserve_code_cols)) .detect_code_columns_sql(con, esc_path) else ""
    sql <- sprintf(
      "CREATE OR REPLACE TEMP TABLE %s AS SELECT * FROM read_csv_auto('%s', header = true%s);",
      q_rel, esc_path, types_clause
    )
    DBI::dbExecute(con, sql)
    return(list(rel_name = view_name, kind = "TABLE"))
  } else if (ext == "tsv") {
    types_clause <- if (isTRUE(preserve_code_cols)) .detect_code_columns_sql(con, esc_path, delim_clause = "delim = '\\t', ") else ""
    sql <- sprintf(
      "CREATE OR REPLACE TEMP TABLE %s AS SELECT * FROM read_csv_auto('%s', delim = '\\t', header = true%s);",
      q_rel, esc_path, types_clause
    )
    DBI::dbExecute(con, sql)
    return(list(rel_name = view_name, kind = "TABLE"))
  } else if (ext == "parquet") {
    sql <- sprintf(
      "CREATE OR REPLACE TEMP VIEW %s AS SELECT * FROM read_parquet('%s');",
      q_rel, esc_path
    )
    DBI::dbExecute(con, sql)
    return(list(rel_name = view_name, kind = "VIEW"))
  } else if (ext %in% c("ndjson", "jsonl")) {
    sql <- sprintf(
      "CREATE OR REPLACE TEMP TABLE %s AS SELECT * FROM read_json_auto('%s');",
      q_rel, esc_path
    )
    DBI::dbExecute(con, sql)
    return(list(rel_name = view_name, kind = "TABLE"))
  } else if (ext %in% c("sas7bdat", "dta", "sav")) {
    if (!requireNamespace("haven", quietly = TRUE)) {
      stop(
        sprintf("Package 'haven' is required to read '.%s' files.", ext),
        call. = FALSE
      )
    }
    df <- switch(
      ext,
      sas7bdat = as.data.frame(haven::read_sas(norm_path)),
      dta = as.data.frame(haven::read_dta(norm_path)),
      sav = as.data.frame(haven::read_sav(norm_path))
    )
    duckdb::duckdb_register(con, view_name, df, overwrite = TRUE)
    return(list(rel_name = view_name, kind = "REGISTERED"))
  } else {
    stop(sprintf("Unsupported file extension '.%s' for file: %s", ext, file_path), call. = FALSE)
  }
}

.drop_duckdb_relation <- function(con, rel_info) {
  if (!is.list(rel_info) || is.null(rel_info$rel_name)) {
    return(invisible(NULL))
  }
  q_rel <- .quote_duckdb_ident(rel_info$rel_name)
  if (identical(rel_info$kind, "TABLE")) {
    try(DBI::dbExecute(con, sprintf("DROP TABLE IF EXISTS %s;", q_rel)), silent = TRUE)
  } else if (identical(rel_info$kind, "VIEW")) {
    try(DBI::dbExecute(con, sprintf("DROP VIEW IF EXISTS %s;", q_rel)), silent = TRUE)
  } else if (identical(rel_info$kind, "REGISTERED")) {
    try(duckdb::duckdb_unregister(con, rel_info$rel_name), silent = TRUE)
  }
  invisible(NULL)
}

.batch_duckdb_column_stats <- function(con, q_work, col_names, col_types, batch_size = 25L) {
  n_cols <- length(col_names)
  res_list <- vector("list", n_cols)
  idx_batches <- split(seq_len(n_cols), ceiling(seq_len(n_cols) / as.integer(batch_size)))

  for (batch in idx_batches) {
    parts <- c("COUNT(*) AS _wr_n_eval")
    for (i in batch) {
      q_col <- .quote_duckdb_ident(col_names[[i]])
      is_varchar <- identical(toupper(col_types[[i]]), "VARCHAR")
      str_expr <- if (is_varchar) q_col else sprintf("CAST(%s AS VARCHAR)", q_col)
      pfx <- paste0("c", i, "_")
      non_empty_expr <- sprintf("(%s IS NOT NULL AND TRIM(%s) <> '')", q_col, str_expr)
      clean_val_expr <- sprintf("CASE WHEN %s THEN %s ELSE NULL END", non_empty_expr, q_col)
      parts <- c(
        parts,
        sprintf("COALESCE(SUM(CASE WHEN %s THEN 0 ELSE 1 END), 0) AS %sn_empty", non_empty_expr, pfx),
        sprintf("COALESCE(SUM(CASE WHEN %s THEN 1 ELSE 0 END), 0) AS %sn_non_empty", non_empty_expr, pfx),
        sprintf("COUNT(DISTINCT CASE WHEN %s THEN %s ELSE NULL END) AS %sn_distinct", non_empty_expr, str_expr, pfx),
        sprintf("MAX(CASE WHEN %s THEN LENGTH(%s) ELSE NULL END) AS %smax_length", non_empty_expr, str_expr, pfx),
        sprintf("CAST(MIN(%s) AS VARCHAR) AS %smin_val", clean_val_expr, pfx),
        sprintf("CAST(MAX(%s) AS VARCHAR) AS %smax_val", clean_val_expr, pfx)
      )
      if (.is_numeric_type(col_types[[i]])) {
        parts <- c(
          parts,
          sprintf("AVG(TRY_CAST(%s AS DOUBLE)) AS %smean_v", clean_val_expr, pfx),
          sprintf("STDDEV_SAMP(TRY_CAST(%s AS DOUBLE)) AS %ssd_v", clean_val_expr, pfx),
          sprintf("QUANTILE_CONT(TRY_CAST(%s AS DOUBLE), 0.25) AS %sq25_v", clean_val_expr, pfx),
          sprintf("QUANTILE_CONT(TRY_CAST(%s AS DOUBLE), 0.50) AS %smed_v", clean_val_expr, pfx),
          sprintf("QUANTILE_CONT(TRY_CAST(%s AS DOUBLE), 0.75) AS %sq75_v", clean_val_expr, pfx)
        )
      }
    }

    sql <- sprintf("SELECT %s FROM %s;", paste(parts, collapse = ", "), q_work)
    row_df <- DBI::dbGetQuery(con, sql)
    n_eval <- as.integer(row_df[["_wr_n_eval"]][[1L]])

    for (i in batch) {
      pfx <- paste0("c", i, "_")
      res_list[[i]] <- list(
        n_eval = n_eval,
        n_empty = as.integer(row_df[[paste0(pfx, "n_empty")]][[1L]]),
        n_non_empty = as.integer(row_df[[paste0(pfx, "n_non_empty")]][[1L]]),
        n_distinct = as.integer(row_df[[paste0(pfx, "n_distinct")]][[1L]]),
        max_length = row_df[[paste0(pfx, "max_length")]][[1L]],
        min_val = row_df[[paste0(pfx, "min_val")]][[1L]],
        max_val = row_df[[paste0(pfx, "max_val")]][[1L]],
        mean_v = if (.is_numeric_type(col_types[[i]])) row_df[[paste0(pfx, "mean_v")]][[1L]] else NA_real_,
        sd_v = if (.is_numeric_type(col_types[[i]])) row_df[[paste0(pfx, "sd_v")]][[1L]] else NA_real_,
        q25_v = if (.is_numeric_type(col_types[[i]])) row_df[[paste0(pfx, "q25_v")]][[1L]] else NA_real_,
        med_v = if (.is_numeric_type(col_types[[i]])) row_df[[paste0(pfx, "med_v")]][[1L]] else NA_real_,
        q75_v = if (.is_numeric_type(col_types[[i]])) row_df[[paste0(pfx, "q75_v")]][[1L]] else NA_real_
      )
    }
  }
  res_list
}

.batch_duckdb_value_probes <- function(con, q_work, col_names, col_types, col_indices, pii_profile, n_eval, batch_size = 10L) {
  probes <- pii_profile$value_patterns
  out <- stats::setNames(vector("list", length(col_indices)), as.character(col_indices))
  if (length(col_indices) == 0L || length(probes) == 0L) {
    return(out)
  }

  probe_names <- names(probes)
  probe_esc <- vapply(probes, .escape_sql_string, character(1))
  probe_src <- if (!is.na(n_eval) && n_eval > 2000L) {
    sprintf("(SELECT * FROM %s USING SAMPLE reservoir(2000 ROWS) REPEATABLE (42)) AS _wr_probe", q_work)
  } else {
    q_work
  }
  batches <- split(col_indices, ceiling(seq_along(col_indices) / as.integer(batch_size)))

  for (batch in batches) {
    parts <- character(0)
    for (idx in batch) {
      q_col <- .quote_duckdb_ident(col_names[[idx]])
      str_expr <- if (identical(toupper(col_types[[idx]]), "VARCHAR")) q_col else sprintf("CAST(%s AS VARCHAR)", q_col)
      trim_expr <- sprintf("TRIM(%s)", str_expr)
      non_empty_expr <- sprintf("(%s IS NOT NULL AND %s <> '')", q_col, trim_expr)
      den_alias <- sprintf("c%d_den", idx)
      parts <- c(parts, sprintf("COALESCE(SUM(CASE WHEN %s THEN 1 ELSE 0 END), 0) AS %s", non_empty_expr, den_alias))
      for (p_i in seq_along(probe_names)) {
        hit_alias <- sprintf("c%d_p%d", idx, p_i)
        parts <- c(
          parts,
          sprintf(
            "COALESCE(SUM(CASE WHEN %s AND regexp_matches(%s, '%s') THEN 1 ELSE 0 END), 0) AS %s",
            non_empty_expr, trim_expr, probe_esc[[p_i]], hit_alias
          )
        )
      }
    }
    sql <- sprintf("SELECT %s FROM %s;", paste(parts, collapse = ", "), probe_src)
    row_df <- DBI::dbGetQuery(con, sql)

    for (idx in batch) {
      den <- as.numeric(row_df[[sprintf("c%d_den", idx)]][[1L]])
      rates <- vapply(seq_along(probe_names), function(p_i) {
        if (is.na(den) || den <= 0) 0.0 else as.numeric(row_df[[sprintf("c%d_p%d", idx, p_i)]][[1L]]) / den
      }, numeric(1))
      names(rates) <- probe_names
      out[[as.character(idx)]] <- rates
    }
  }
  out
}

.profile_duckdb_relation <- function(
  con,
  rel_name,
  table_label,
  min_cell_count,
  max_distinct_values,
  sample_rows,
  pii_profile,
  redact_pii
) {
  q_rel <- .quote_duckdb_ident(rel_name)
  total_df <- DBI::dbGetQuery(con, sprintf("SELECT COUNT(*) AS n_rows FROM %s;", q_rel))
  n_rows_total <- as.integer(total_df$n_rows[[1L]])

  desc_df <- DBI::dbGetQuery(con, sprintf("DESCRIBE %s;", q_rel))
  if (nrow(desc_df) == 0L) {
    stop(sprintf("Table '%s' has zero columns.", table_label), call. = FALSE)
  }

  work_rel <- rel_name
  sampled_rows <- n_rows_total
  if (!is.null(sample_rows) && !is.na(sample_rows) && n_rows_total > sample_rows) {
    sample_tbl <- paste0("_wr_sample_", gsub("[^A-Za-z0-9_]", "_", table_label))
    q_sample <- .quote_duckdb_ident(sample_tbl)
    DBI::dbExecute(
      con,
      sprintf("CREATE OR REPLACE TEMP TABLE %s AS SELECT * FROM %s USING SAMPLE %d ROWS;", q_sample, q_rel, as.integer(sample_rows))
    )
    on.exit(try(DBI::dbExecute(con, sprintf("DROP TABLE IF EXISTS %s;", q_sample)), silent = TRUE), add = TRUE)
    work_rel <- sample_tbl
    s_df <- DBI::dbGetQuery(con, sprintf("SELECT COUNT(*) AS n_rows FROM %s;", q_sample))
    sampled_rows <- as.integer(s_df$n_rows[[1L]])
  }
  q_work <- .quote_duckdb_ident(work_rel)

  col_names <- as.character(desc_df$column_name)
  col_types <- as.character(desc_df$column_type)
  n_cols <- length(col_names)

  table_summary <- data.frame(
    table = as.character(table_label),
    n_rows = n_rows_total,
    n_cols = as.integer(n_cols),
    sampled_rows = sampled_rows,
    stringsAsFactors = FALSE
  )

  stats_list <- .batch_duckdb_column_stats(con, q_work, col_names, col_types, batch_size = 25L)

  str_probe_indices <- which(vapply(seq_len(n_cols), function(i) {
    stats_list[[i]]$n_non_empty > 0L && .is_string_type(col_types[[i]])
  }, logical(1)))
  n_eval_tbl <- if (n_cols > 0L) stats_list[[1L]]$n_eval else n_rows_total
  probe_map <- .batch_duckdb_value_probes(
    con, q_work, col_names, col_types, str_probe_indices, pii_profile,
    n_eval = n_eval_tbl, batch_size = 10L
  )

  f_n_rows <- integer(n_cols)
  f_n_empty <- integer(n_cols)
  f_frac_empty <- numeric(n_cols)
  f_n_distinct <- integer(n_cols)
  f_max_length <- integer(n_cols)
  f_min_val <- rep(NA_character_, n_cols)
  f_max_val <- rep(NA_character_, n_cols)
  f_mean <- rep(NA_real_, n_cols)
  f_sd <- rep(NA_real_, n_cols)
  f_q25 <- rep(NA_real_, n_cols)
  f_median <- rep(NA_real_, n_cols)
  f_q75 <- rep(NA_real_, n_cols)
  f_pii_flag <- logical(n_cols)
  f_pii_category <- character(n_cols)
  f_pii_reasons <- character(n_cols)
  value_rows <- list()

  safe_num <- function(x) {
    if (is.null(x) || is.na(x) || is.nan(x)) NA_real_ else as.numeric(x)
  }

  eff_min_cell <- as.integer(min_cell_count)
  eff_max_dist <- as.integer(max_distinct_values)

  for (i in seq_len(n_cols)) {
    col_name <- col_names[[i]]
    col_type <- col_types[[i]]
    st <- stats_list[[i]]

    n_eval <- st$n_eval
    n_empty <- st$n_empty
    n_non_empty <- st$n_non_empty
    n_distinct <- st$n_distinct
    max_len <- if (is.null(st$max_length) || is.na(st$max_length)) NA_integer_ else as.integer(st$max_length)
    frac_empty <- if (n_eval > 0L) round(n_empty / n_eval, 6) else NA_real_

    probe_rates <- probe_map[[as.character(i)]]
    if (is.null(probe_rates)) {
      probe_rates <- numeric(0)
    }

    pii_info <- .classify_column_pii(
      col_name = col_name,
      inferred_type = col_type,
      n_non_null = n_non_empty,
      n_distinct = n_distinct,
      max_length = max_len,
      value_probe_rates = probe_rates,
      pii_profile = pii_profile
    )

    mask_minmax <- isTRUE(pii_info$pii_flag) && isTRUE(redact_pii) && isTRUE(pii_profile$redact_min_max)

    f_n_rows[[i]] <- n_eval
    f_n_empty[[i]] <- n_empty
    f_frac_empty[[i]] <- frac_empty
    f_n_distinct[[i]] <- n_distinct
    f_max_length[[i]] <- max_len
    if (!mask_minmax && !is.null(st$min_val) && !is.na(st$min_val)) f_min_val[[i]] <- as.character(st$min_val)
    if (!mask_minmax && !is.null(st$max_val) && !is.na(st$max_val)) f_max_val[[i]] <- as.character(st$max_val)
    f_mean[[i]] <- safe_num(st$mean_v)
    f_sd[[i]] <- safe_num(st$sd_v)
    f_q25[[i]] <- safe_num(st$q25_v)
    f_median[[i]] <- safe_num(st$med_v)
    f_q75[[i]] <- safe_num(st$q75_v)
    f_pii_flag[[i]] <- isTRUE(pii_info$pii_flag)
    f_pii_category[[i]] <- pii_info$pii_category
    f_pii_reasons[[i]] <- pii_info$pii_reasons

    # Pigeonhole bound: skip GROUP BY when max possible cell count < min_cell_count
    max_possible_freq <- n_non_empty - n_distinct + 1L
    if ((!isTRUE(pii_info$pii_flag) || !isTRUE(redact_pii)) &&
        n_non_empty >= eff_min_cell &&
        max_possible_freq >= eff_min_cell) {
      q_col <- .quote_duckdb_ident(col_name)
      str_expr <- if (identical(toupper(col_type), "VARCHAR")) q_col else sprintf("CAST(%s AS VARCHAR)", q_col)
      non_empty_expr <- sprintf("(%s IS NOT NULL AND TRIM(%s) <> '')", q_col, str_expr)
      val_sql <- sprintf(
        paste0(
          "SELECT %s AS value, COUNT(*) AS count ",
          "FROM %s ",
          "WHERE %s ",
          "GROUP BY %s ",
          "HAVING COUNT(*) >= %d ",
          "ORDER BY count DESC, value ASC ",
          "LIMIT %d;"
        ),
        str_expr, q_work, non_empty_expr, str_expr,
        eff_min_cell, eff_max_dist
      )
      vdf <- DBI::dbGetQuery(con, val_sql)
      if (nrow(vdf) > 0L) {
        vdf$count <- as.integer(vdf$count)
        shown_sum <- sum(vdf$count)
        residual <- n_non_empty - shown_sum
        if (residual >= eff_min_cell) {
          vdf <- rbind(
            vdf,
            data.frame(value = "<other/suppressed>", count = as.integer(residual), stringsAsFactors = FALSE)
          )
        }
        vdf$table <- as.character(table_label)
        vdf$field <- col_name
        vdf$frac <- round(vdf$count / n_eval, 6)
        vdf <- vdf[, c("table", "field", "value", "count", "frac"), drop = FALSE]
        value_rows[[length(value_rows) + 1L]] <- vdf
      }
    }
  }

  fields_df <- data.frame(
    table = rep(as.character(table_label), n_cols),
    field = col_names,
    inferred_type = col_types,
    n_rows = f_n_rows,
    n_empty = f_n_empty,
    frac_empty = f_frac_empty,
    n_distinct = f_n_distinct,
    max_length = f_max_length,
    min_val = f_min_val,
    max_val = f_max_val,
    mean = f_mean,
    sd = f_sd,
    q25 = f_q25,
    median = f_median,
    q75 = f_q75,
    pii_flag = f_pii_flag,
    pii_category = f_pii_category,
    pii_reasons = f_pii_reasons,
    stringsAsFactors = FALSE
  )
  values_df <- if (length(value_rows) > 0L) {
    do.call(rbind, value_rows)
  } else {
    data.frame(
      table = character(0),
      field = character(0),
      value = character(0),
      count = integer(0),
      frac = numeric(0),
      stringsAsFactors = FALSE
    )
  }
  rownames(fields_df) <- NULL
  rownames(values_df) <- NULL

  list(table = table_summary, fields = fields_df, values = values_df)
}
