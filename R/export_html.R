.html_escape <- function(x) {
  s <- as.character(x)
  s[is.na(s)] <- ""
  s <- gsub("&", "&amp;", s, fixed = TRUE)
  s <- gsub("<", "&lt;", s, fixed = TRUE)
  s <- gsub(">", "&gt;", s, fixed = TRUE)
  s <- gsub("\"", "&quot;", s, fixed = TRUE)
  gsub("'", "&#39;", s, fixed = TRUE)
}

.svg_completeness_bar <- function(frac_empty) {
  if (is.na(frac_empty)) {
    return("<span class='muted'>n/a</span>")
  }
  pct_full <- max(0, min(100, round((1 - frac_empty) * 100, 1)))
  bar_w <- round(pct_full * 0.8, 1)
  fill_col <- if (pct_full >= 90) "#15803d" else if (pct_full >= 60) "#b45309" else "#b91c1c"
  sprintf(
    "<svg width='125' height='14' viewBox='0 0 125 14' aria-label='%.1f%% complete'><rect x='0' y='2' width='80' height='10' rx='2' fill='#e2e8f0'/><rect x='0' y='2' width='%.1f' height='10' rx='2' fill='%s'/><text x='85' y='11' font-size='10' fill='#334155'>%.1f%%</text></svg>",
    pct_full, bar_w, fill_col, pct_full
  )
}

#' Write a Self-Contained Offline HTML Profile Report
#'
#' @description
#' Renders a zero-dependency, single-file HTML report (with inline CSS, SVG
#' completeness bars, and offline table search) from a `"wr_scan_report"`.
#' All dynamic strings are HTML-escaped and redacted PII remains masked.
#'
#' @param report A `"wr_scan_report"` object.
#' @param path Output `.html` file path.
#' @param title Report header title.
#'
#' @return Invisibly returns the normalized output file path.
#' @export
#'
#' @examples
#' rep_obj <- wr_scan_data(list(patients = data.frame(
#'   acc_no = paste0("ACC", 1:10),
#'   sex = rep(c("M", "F"), 5)
#' )))
#' out_html <- tempfile(fileext = ".html")
#' wr_write_report_html(rep_obj, out_html)
#' unlink(out_html)
wr_write_report_html <- function(report, path, title = "rwhiterabbit Safe Source Data Profile") {
  if (!inherits(report, "wr_scan_report")) {
    stop("`report` must be a 'wr_scan_report' object.", call. = FALSE)
  }
  if (!is.character(path) || length(path) != 1L || !nzchar(path)) {
    stop("`path` must be a non-empty file path string.", call. = FALSE)
  }

  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)

  n_tables <- nrow(report$tables)
  n_fields <- nrow(report$fields)
  n_pii <- sum(report$fields$pii_flag, na.rm = TRUE)

  tbl_rows_html <- paste(vapply(seq_len(n_tables), function(i) {
    r <- report$tables[i, , drop = FALSE]
    sprintf(
      "<tr><td><strong>%s</strong></td><td>%d</td><td>%d</td><td>%d</td></tr>",
      .html_escape(r$table[[1L]]),
      as.integer(r$n_rows[[1L]]),
      as.integer(r$n_cols[[1L]]),
      as.integer(r$sampled_rows[[1L]])
    )
  }, character(1)), collapse = "\n")

  fld_rows_html <- paste(vapply(seq_len(n_fields), function(i) {
    r <- report$fields[i, , drop = FALSE]
    badge <- if (isTRUE(r$pii_flag[[1L]])) {
      sprintf("<span class='badge badge-pii'>REDACTED (%s)</span>", .html_escape(r$pii_category[[1L]]))
    } else {
      "<span class='badge badge-safe'>SAFE</span>"
    }
    vals_sub <- report$values[report$values$table == r$table[[1L]] & report$values$field == r$field[[1L]], , drop = FALSE]
    top_preview <- if (isTRUE(r$pii_flag[[1L]])) {
      "<span class='muted'>Redacted</span>"
    } else if (nrow(vals_sub) == 0L) {
      "<span class='muted'>Suppressed (&lt; min_cell_count)</span>"
    } else {
      top_n <- utils::head(vals_sub, 5L)
      paste(sprintf("%s (%d)", .html_escape(top_n$value), as.integer(top_n$count)), collapse = ", ")
    }
    sprintf(
      "<tr class='fld-row'><td>%s</td><td><code>%s</code></td><td>%s</td><td>%s</td><td>%d</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>",
      .html_escape(r$table[[1L]]),
      .html_escape(r$field[[1L]]),
      .html_escape(r$inferred_type[[1L]]),
      .svg_completeness_bar(r$frac_empty[[1L]]),
      as.integer(r$n_distinct[[1L]]),
      badge,
      .html_escape(if (is.na(r$min_val[[1L]])) "-" else r$min_val[[1L]]),
      .html_escape(if (is.na(r$max_val[[1L]])) "-" else r$max_val[[1L]]),
      top_preview
    )
  }, character(1)), collapse = "\n")

  html_doc <- paste0(
    "<!DOCTYPE html>\n<html lang='en'>\n<head>\n<meta charset='UTF-8'>\n",
    "<meta name='viewport' content='width=device-width, initial-scale=1.0'>\n",
    "<title>", .html_escape(title), "</title>\n",
    "<style>\n",
    "body{font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;margin:0;padding:24px;background:#f8fafc;color:#0f172a;}\n",
    ".container{max-width:1280px;margin:0 auto;}\n",
    "h1{margin:0 0 6px 0;font-size:24px;} .subtitle{color:#475569;margin-bottom:20px;font-size:14px;}\n",
    ".cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(180px,1fr));gap:12px;margin-bottom:20px;}\n",
    ".card{background:#fff;border:1px solid #e2e8f0;border-radius:8px;padding:14px;}\n",
    ".card-label{font-size:12px;color:#64748b;text-transform:uppercase;} .card-val{font-size:22px;font-weight:700;margin-top:4px;}\n",
    ".panel{background:#fff;border:1px solid #e2e8f0;border-radius:8px;padding:16px;margin-bottom:20px;overflow-x:auto;}\n",
    "table{width:100%;border-collapse:collapse;font-size:13px;} th,td{padding:8px 10px;border-bottom:1px solid #e2e8f0;text-align:left;vertical-align:top;}\n",
    "th{background:#f1f5f9;font-weight:600;color:#334155;} code{background:#f1f5f9;padding:2px 5px;border-radius:4px;font-size:12px;}\n",
    ".badge{display:inline-block;padding:2px 7px;border-radius:999px;font-size:11px;font-weight:600;}\n",
    ".badge-pii{background:#fee2e2;color:#991b1b;} .badge-safe{background:#dcfce7;color:#166534;}\n",
    ".muted{color:#64748b;font-style:italic;} input.search{width:320px;max-width:100%;padding:7px 10px;border:1px solid #cbd5e1;border-radius:6px;margin-bottom:12px;}\n",
    "</style>\n</head>\n<body>\n<div class='container'>\n",
    "<h1>", .html_escape(title), "</h1>\n",
    "<div class='subtitle'>Generated UTC: ", .html_escape(report$meta$scanned_at_utc),
    " | Engine: ", .html_escape(report$meta$engine),
    " | PII Preset: ", .html_escape(report$meta$pii_preset),
    " | k-Anonymity Floor: &ge; ", as.integer(report$meta$min_cell_count), "</div>\n",
    "<div class='cards'>\n",
    "<div class='card'><div class='card-label'>Tables</div><div class='card-val'>", n_tables, "</div></div>\n",
    "<div class='card'><div class='card-label'>Fields</div><div class='card-val'>", n_fields, "</div></div>\n",
    "<div class='card'><div class='card-label'>PII Fields Redacted</div><div class='card-val'>", n_pii, "</div></div>\n",
    "<div class='card'><div class='card-label'>Min Cell Count</div><div class='card-val'>", as.integer(report$meta$min_cell_count), "</div></div>\n",
    "</div>\n",
    "<div class='panel'><h2>Table Overview</h2><table><thead><tr><th>Table</th><th>N Rows</th><th>N Cols</th><th>Sampled Rows</th></tr></thead><tbody>\n",
    tbl_rows_html, "\n</tbody></table></div>\n",
    "<div class='panel'><h2>Field Overview &amp; Safe Value Distributions</h2>\n",
    "<input type='search' class='search' placeholder='Filter table or field name...' oninput=\"var q=this.value.toLowerCase();document.querySelectorAll('.fld-row').forEach(function(tr){tr.style.display=tr.textContent.toLowerCase().indexOf(q)>=0?'':'none';});\">\n",
    "<table><thead><tr><th>Table</th><th>Field</th><th>Type</th><th>Completeness</th><th>Distinct</th><th>Privacy</th><th>Min</th><th>Max</th><th>Safe Top Values</th></tr></thead><tbody>\n",
    fld_rows_html, "\n</tbody></table></div>\n</div>\n</body>\n</html>\n"
  )

  writeLines(html_doc, con = path, useBytes = FALSE)
  invisible(normalizePath(path, winslash = "/", mustWork = FALSE))
}
