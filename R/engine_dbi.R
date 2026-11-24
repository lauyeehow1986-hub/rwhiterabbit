.infer_r_sql_type <- function(vec) {
  if (inherits(vec, "Date")) return("DATE")
  if (inherits(vec, "POSIXt")) return("TIMESTAMP")
  if (is.integer(vec)) return("INTEGER")
  if (is.numeric(vec)) return("DOUBLE")
  if (is.logical(vec)) return("BOOLEAN")
  "VARCHAR"
}

.probe_dbi_value_patterns <- function(con, q_tbl, q_col, pii_profile) {
  probes <- pii_profile$value_patterns
  if (length(probes) == 0L) {
    return(numeric(0))
  }
  non_empty_expr <- sprintf("(%s IS NOT NULL AND TRIM(CAST(%s AS VARCHAR)) <> '')", q_col, q_col)
  sample_sql <- sprintf(
    "SELECT CAST(%s AS VARCHAR) AS v FROM %s WHERE %s LIMIT 200;",
    q_col, q_tbl, non_empty_expr
  )
  samp <- DBI::dbGetQuery(con, sample_sql)
  if (nrow(samp) == 0L) {
    return(numeric(0))
  }
  vals <- trimws(as.character(samp$v))
  rates <- vapply(names(probes), function(nm) {
    pat <- probes[[nm]]
    mean(grepl(pat, vals, perl = TRUE))
  }, numeric(1))
  rm(samp, vals)
  rates
}

.profile_dbi_table <- function(
  con,
  table_id,
  table_label,
  min_cell_count,
  max_distinct_values,
  sample_rows,
  pii_profile,
  redact_pii
) {
  q_tbl <- as.character(DBI::dbQuoteIdentifier(con, table_id))
  total_df <- DBI::dbGetQuery(con, sprintf("SELECT COUNT(*) AS n_rows FROM %s;", q_tbl))
  n_rows_total <- as.integer(total_df$n_rows[[1L]])

  schema_df <- DBI::dbGetQuery(con, sprintf("SELECT * FROM %s WHERE 1 = 0;", q_tbl))
  col_names <- names(schema_df)
  if (length(col_names) == 0L) {
    stop(sprintf("Database table '%s' has zero columns.", table_label), call. = FALSE)
  }

  sampled_rows <- n_rows_total
  if (!is.null(sample_rows) && !is.na(sample_rows) && n_rows_total > sample_rows) {
    sampled_rows <- n_rows_total
  }

  table_summary <- data.frame(
    table = as.character(table_label),
    n_rows = n_rows_total,
    n_cols = as.integer(length(col_names)),
    sampled_rows = as.integer(sampled_rows),
    stringsAsFactors = FALSE
  )

  field_rows <- vector("list", length(col_names))
  value_rows <- list()

  for (i in seq_along(col_names)) {
    col_name <- col_names[[i]]
    col_type <- .infer_r_sql_type(schema_df[[col_name]])
    q_col <- as.character(DBI::dbQuoteIdentifier(con, col_name))
    non_empty_expr <- sprintf("(%s IS NOT NULL AND TRIM(CAST(%s AS VARCHAR)) <> '')", q_col, q_col)
    clean_val_expr <- sprintf("CASE WHEN %s THEN %s ELSE NULL END", non_empty_expr, q_col)
    is_num <- .is_numeric_type(col_type)

    num_select <- if (is_num) {
      sprintf(", AVG(CAST(%s AS DOUBLE PRECISION)) AS mean_v", clean_val_expr)
    } else {
      ", NULL AS mean_v"
    }

    stats_sql <- sprintf(
      paste0(
        "SELECT ",
        "COUNT(*) AS n_eval, ",
        "COALESCE(SUM(CASE WHEN %s THEN 0 ELSE 1 END), 0) AS n_empty, ",
        "COALESCE(SUM(CASE WHEN %s THEN 1 ELSE 0 END), 0) AS n_non_empty, ",
        "COUNT(DISTINCT CASE WHEN %s THEN CAST(%s AS VARCHAR) ELSE NULL END) AS n_distinct, ",
        "MAX(CASE WHEN %s THEN LENGTH(CAST(%s AS VARCHAR)) ELSE NULL END) AS max_length, ",
        "CAST(MIN(%s) AS VARCHAR) AS min_val, ",
        "CAST(MAX(%s) AS VARCHAR) AS max_val",
        "%s ",
        "FROM %s;"
      ),
      non_empty_expr, non_empty_expr, non_empty_expr, q_col,
      non_empty_expr, q_col, clean_val_expr, clean_val_expr,
      num_select, q_tbl
    )
    st <- DBI::dbGetQuery(con, stats_sql)

    n_eval <- as.integer(st$n_eval[[1L]])
    n_empty <- as.integer(st$n_empty[[1L]])
    n_non_empty <- as.integer(st$n_non_empty[[1L]])
    n_distinct <- as.integer(st$n_distinct[[1L]])
    max_len <- if (is.na(st$max_length[[1L]])) NA_integer_ else as.integer(st$max_length[[1L]])
    frac_empty <- if (n_eval > 0L) round(n_empty / n_eval, 6) else NA_real_

    probe_rates <- if (n_non_empty > 0L && .is_string_type(col_type)) {
      .probe_dbi_value_patterns(con, q_tbl, q_col, pii_profile)
    } else {
      numeric(0)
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
    min_val <- if (mask_minmax || is.na(st$min_val[[1L]])) NA_character_ else as.character(st$min_val[[1L]])
    max_val <- if (mask_minmax || is.na(st$max_val[[1L]])) NA_character_ else as.character(st$max_val[[1L]])
    mean_v <- if (is.null(st$mean_v[[1L]]) || is.na(st$mean_v[[1L]])) NA_real_ else as.numeric(st$mean_v[[1L]])

    field_rows[[i]] <- data.frame(
      table = as.character(table_label),
      field = col_name,
      inferred_type = col_type,
      n_rows = n_eval,
      n_empty = n_empty,
      frac_empty = frac_empty,
      n_distinct = n_distinct,
      max_length = max_len,
      min_val = min_val,
      max_val = max_val,
      mean = mean_v,
      sd = NA_real_,
      q25 = NA_real_,
      median = NA_real_,
      q75 = NA_real_,
      pii_flag = isTRUE(pii_info$pii_flag),
      pii_category = pii_info$pii_category,
      pii_reasons = pii_info$pii_reasons,
      stringsAsFactors = FALSE
    )

    if ((!isTRUE(pii_info$pii_flag) || !isTRUE(redact_pii)) && n_non_empty > 0L) {
      val_sql <- sprintf(
        paste0(
          "SELECT CAST(%s AS VARCHAR) AS value, COUNT(*) AS count ",
          "FROM %s ",
          "WHERE %s ",
          "GROUP BY CAST(%s AS VARCHAR) ",
          "HAVING COUNT(*) >= %d ",
          "ORDER BY count DESC, value ASC ",
          "LIMIT %d;"
        ),
        q_col, q_tbl, non_empty_expr, q_col,
        as.integer(min_cell_count), as.integer(max_distinct_values)
      )
      vdf <- DBI::dbGetQuery(con, val_sql)
      if (nrow(vdf) > 0L) {
        vdf$count <- as.integer(vdf$count)
        shown_sum <- sum(vdf$count)
        residual <- n_non_empty - shown_sum
        if (residual >= as.integer(min_cell_count)) {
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

  fields_df <- do.call(rbind, field_rows)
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
