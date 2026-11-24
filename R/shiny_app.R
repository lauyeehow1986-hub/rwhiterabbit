#' Launch the Interactive rwhiterabbit Shiny Application
#'
#' @description
#' Opens an optional interactive `'Shiny'` interface for profiling local source
#' files with k-anonymity and PII controls, inspecting field/value profiles, and
#' downloading Excel, JSON codebook, HTML, or synthetic CSV outputs. Requires
#' the optional `'shiny'` package.
#'
#' @param launch.browser Logical; open the system web browser. Default `TRUE`.
#'
#' @return Invisibly returns `NULL`; called for the side effect of running the
#'   interactive `'Shiny'` application.
#' @export
#'
#' @examplesIf interactive() && requireNamespace("shiny", quietly = TRUE)
#' wr_launch_app(launch.browser = FALSE)
wr_launch_app <- function(launch.browser = TRUE) {
  if (!requireNamespace("shiny", quietly = TRUE)) {
    stop("Package 'shiny' is required to launch the interactive UI.", call. = FALSE)
  }

  ui <- shiny::fluidPage(
    shiny::titlePanel("rwhiterabbit: Privacy-Preserving Clinical Source Profiler"),
    shiny::tabsetPanel(
      shiny::tabPanel(
        "1. Scan Setup",
        shiny::sidebarLayout(
          shiny::sidebarPanel(
            shiny::fileInput("source_files", "Select CSV / TSV / Parquet Files", multiple = TRUE),
            shiny::selectInput(
              "pii_preset",
              "Privacy / Identifier Preset",
              choices = c("global", "hipaa", "sg", "uk", "eu", "au", "ca"),
              selected = "global"
            ),
            shiny::numericInput("min_cell", "k-Anonymity Min Cell Count", value = 5, min = 5, step = 1),
            shiny::numericInput("sample_rows", "Sample Rows Cap (0 = Full Scan)", value = 100000, min = 0, step = 10000),
            shiny::checkboxInput("redact_pii", "Redact PII Columns", value = TRUE),
            shiny::actionButton("run_scan", "Run Safe Scan", class = "btn-primary")
          ),
          shiny::mainPanel(
            shiny::h4("Scan Summary"),
            shiny::tableOutput("tbl_overview")
          )
        )
      ),
      shiny::tabPanel(
        "2. Safe Profile Explorer",
        shiny::br(),
        shiny::selectInput("selected_table", "Table", choices = character(0)),
        shiny::h4("Fields & Redaction Status"),
        shiny::tableOutput("fld_overview"),
        shiny::h4("k-Anonymized Top Values"),
        shiny::tableOutput("val_overview")
      ),
      shiny::tabPanel(
        "3. Export & Fake Data",
        shiny::br(),
        shiny::downloadButton("dl_json", "Download Codebook (.json)"),
        shiny::downloadButton("dl_html", "Download HTML Report (.html)"),
        shiny::downloadButton("dl_xlsx", "Download ScanReport (.xlsx)"),
        shiny::hr(),
        shiny::numericInput("fake_n", "Synthetic Rows per Table", value = 100, min = 10, step = 10),
        shiny::downloadButton("dl_fake_csv", "Download First Synthetic Table (.csv)")
      )
    )
  )

  server <- function(input, output, session) {
    rv <- shiny::reactiveValues(report = NULL)

    shiny::observeEvent(input$run_scan, {
      shiny::req(input$source_files)
      paths <- input$source_files$datapath
      names(paths) <- tools::file_path_sans_ext(input$source_files$name)
      samp <- if (is.null(input$sample_rows) || input$sample_rows <= 0) NULL else as.integer(input$sample_rows)
      prof <- wr_pii_profile(preset = input$pii_preset, min_cell_count = as.integer(input$min_cell))
      rv$report <- wr_scan_files(
        paths = paths,
        min_cell_count = as.integer(input$min_cell),
        sample_rows = samp,
        pii_profile = prof,
        redact_pii = isTRUE(input$redact_pii)
      )
      shiny::updateSelectInput(session, "selected_table", choices = rv$report$tables$table)
    })

    output$tbl_overview <- shiny::renderTable({
      shiny::req(rv$report)
      summary(rv$report)
    })

    output$fld_overview <- shiny::renderTable({
      shiny::req(rv$report, input$selected_table)
      rv$report$fields[rv$report$fields$table == input$selected_table, , drop = FALSE]
    })

    output$val_overview <- shiny::renderTable({
      shiny::req(rv$report, input$selected_table)
      rv$report$values[rv$report$values$table == input$selected_table, , drop = FALSE]
    })

    output$dl_json <- shiny::downloadHandler(
      filename = function() "rwhiterabbit_codebook.json",
      content = function(file) wr_write_codebook_json(rv$report, file)
    )

    output$dl_html <- shiny::downloadHandler(
      filename = function() "rwhiterabbit_report.html",
      content = function(file) wr_write_report_html(rv$report, file)
    )

    output$dl_xlsx <- shiny::downloadHandler(
      filename = function() "ScanReport.xlsx",
      content = function(file) wr_write_scan_report_xlsx(rv$report, file)
    )

    output$dl_fake_csv <- shiny::downloadHandler(
      filename = function() "synthetic_preview.csv",
      content = function(file) {
        shiny::req(rv$report)
        fake <- wr_generate_fake_data(rv$report, n_rows = as.integer(input$fake_n))
        utils::write.csv(fake[[1L]], file = file, row.names = FALSE, na = "")
      }
    )
  }

  shiny::runApp(shiny::shinyApp(ui = ui, server = server), launch.browser = launch.browser)
  invisible(NULL)
}
