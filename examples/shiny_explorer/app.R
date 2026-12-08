# Interactive Tator R Shiny Explorer
#
# Launch with:
#   Rscript -e "shiny::runApp('examples/shiny_explorer', port = 8787)"
# Or from repo root:
#   make r-explorer

library(shiny)
library(bslib)
library(DT)
library(ggplot2)
library(tator)

# Allow up to 500 MB uploads in the sandbox tab
options(shiny.maxRequestSize = 500 * 1024^2)

# Helper: prepare a to_dataframe() result for DT by summarizing list-columns
df_for_display <- function(df) {
  if (is.null(df) || nrow(df) == 0L || ncol(df) == 0L) {
    return(data.frame())
  }
  out <- as.data.frame(df, stringsAsFactors = FALSE)
  for (col in names(out)) {
    if (is.list(out[[col]])) {
      out[[col]] <- vapply(out[[col]], function(el) {
        if (is.null(el) || length(el) == 0L) {
          return("")
        }
        if (is.atomic(el) && length(el) <= 4L) {
          return(paste(as.character(el), collapse = ", "))
        }
        sprintf("<%s[%d]>", class(el)[[1L]], length(el))
      }, character(1L))
    }
  }
  out
}

# Helper: format a named choices vector "Name (ID)" -> ID
make_id_choices <- function(items, include_all = FALSE, all_label = "All") {
  choices <- if (isTRUE(include_all)) c(setNames("", all_label)) else character(0L)
  if (is.null(items) || length(items) == 0L) {
    return(choices)
  }
  ids <- vapply(items, function(x) as.character(x$id %||% ""), character(1L))
  labels <- vapply(items, function(x) {
    nm <- x$name %||% paste0("Item ", x$id)
    sprintf("%s (ID: %s)", nm, x$id)
  }, character(1L))
  c(choices, stats::setNames(ids, labels))
}

`%||%` <- function(x, y) if (is.null(x)) y else x

# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------

ui <- page_sidebar(
  title = "Tator R Explorer",
  theme = bs_theme(version = 5, bootswatch = "flatly"),
  sidebar = sidebar(
    width = 320,
    title = "Connection",
    textInput(
      "host",
      "Tator Host",
      value = Sys.getenv("TATOR_HOST", unset = "https://cloud.tator.io"),
      placeholder = "https://cloud.tator.io or http://localhost:8080"
    ),
    passwordInput(
      "token",
      "Tator Token",
      value = Sys.getenv("TATOR_TOKEN", unset = ""),
      placeholder = "Paste API token"
    ),
    actionButton("connect", "Connect", class = "btn-primary w-100"),
    hr(),
    uiOutput("connection_status"),
    uiOutput("project_picker_ui")
  ),
  navset_card_tab(
    id = "main_tabs",

    # ---- Tab 1: Media Explorer ----
    nav_panel(
      "Media Explorer",
      layout_columns(
        col_widths = c(3, 3, 2, 2, 2),
        selectInput("media_type_filter", "Media Type", choices = c("All" = "")),
        selectInput("section_filter", "Section", choices = c("All" = "")),
        textInput("media_name_filter", "Name filter", value = "", placeholder = "Exact name"),
        numericInput("media_limit", "Max items", value = 50, min = 1, max = 5000, step = 25),
        div(
          style = "padding-top: 31px;",
          actionButton("fetch_media", "Fetch Media", class = "btn-success w-100")
        )
      ),
      uiOutput("media_summary_banner"),
      DTOutput("media_table"),
      hr(),
      uiOutput("media_detail_panel")
    ),

    # ---- Tab 2: Localizations & States ----
    nav_panel(
      "Annotations & Plots",
      layout_columns(
        col_widths = c(2, 3, 2, 2, 3),
        radioButtons(
          "annot_kind",
          "Entity",
          choices = c("Localizations" = "localization", "States" = "state"),
          inline = TRUE
        ),
        selectInput("annot_type_filter", "Type", choices = c("All" = "")),
        textInput("annot_media_id", "Media ID(s)", value = "", placeholder = "e.g. 123 or 123,124"),
        numericInput("annot_limit", "Max items", value = 200, min = 1, max = 10000, step = 100),
        div(
          style = "padding-top: 31px;",
          actionButton("fetch_annots", "Fetch Annotations", class = "btn-success w-100")
        )
      ),
      uiOutput("annot_summary_banner"),
      layout_columns(
        col_widths = c(7, 5),
        card(
          card_header(
            class = "d-flex justify-content-between align-items-center",
            span("Flattened Data Frame (`to_dataframe()`)"),
            downloadButton("download_annots_csv", "Export CSV", class = "btn-sm btn-outline-secondary")
          ),
          DTOutput("annot_table")
        ),
        card(
          card_header("Quick Attribute Distribution (`ggplot2`)"),
          selectInput("plot_column", "Column to plot", choices = character(0)),
          plotOutput("annot_plot", height = "420px")
        )
      )
    ),

    # ---- Tab 3: Upload & Download Sandbox ----
    nav_panel(
      "Upload / Download Sandbox",
      layout_columns(
        col_widths = c(6, 6),
        card(
          card_header("Temporary File Round-Trip (Non-Destructive)"),
          p(
            class = "text-muted small",
            "Tests `upload_temporary_file()` + `download_temporary_file()` and verifies byte-for-byte MD5 equality. Temporary files expire automatically after 1 hour."
          ),
          fileInput("temp_file_input", "Choose a local file"),
          actionButton("run_temp_roundtrip", "Upload & Verify Download Round-Trip", class = "btn-primary"),
          br(), br(),
          verbatimTextOutput("temp_roundtrip_output")
        ),
        card(
          card_header("Upload Media (`upload_media()`)"),
          p(
            class = "text-muted small",
            "Uploads an image or video via presigned S3/Azure URLs and triggers `create_media_list` or `transcode`."
          ),
          selectInput("upload_media_type", "Target Media Type", choices = character(0)),
          textInput("upload_section", "Section name", value = "R Explorer Uploads"),
          fileInput("media_file_input", "Choose image or video"),
          actionButton("run_media_upload", "Upload Media", class = "btn-warning"),
          br(), br(),
          verbatimTextOutput("media_upload_output")
        )
      )
    ),

    # ---- Tab 4: Live API Schema Inspector ----
    nav_panel(
      "API Schema Inspector",
      layout_columns(
        col_widths = c(4, 8),
        card(
          card_header("Bound OpenAPI Operations"),
          textInput("op_search", "Filter operations", placeholder = "e.g. localization, media, raster"),
          selectInput("op_select", "Operation", choices = character(0), selectize = FALSE, size = 18)
        ),
        card(
          card_header("Endpoint Details (`api$help()` + Static Wrapper)"),
          uiOutput("op_detail_ui")
        )
      )
    )
  )
)

# ---------------------------------------------------------------------------
# Server
# ---------------------------------------------------------------------------

server <- function(input, output, session) {
  rv <- reactiveValues(
    api = NULL,
    user = NULL,
    projects = list(),
    connect_error = NULL,
    media_error = NULL,
    annot_error = NULL,
    media_raw = list(),
    media_df = data.frame(),
    frame_path = NULL,
    annot_df = data.frame(),
    loc_types = list(),
    state_types = list(),
    media_types = list(),
    sections = list()
  )

  # ---- Connect to Tator ----
  observeEvent(input$connect, {
    host <- trimws(input$host)
    token <- trimws(input$token)
    if (!nzchar(host)) {
      showNotification("Please enter a Tator Host URL.", type = "warning")
      return()
    }

    rv$connect_error <- NULL
    withProgress(message = "Connecting to Tator...", value = 0.2, {
      res <- tryCatch(
        {
          api <- get_api(host = host, token = token)
          incProgress(0.4, detail = "Checking authentication (whoami)...")
          user <- tryCatch(api$whoami(), error = function(e) NULL)
          incProgress(0.3, detail = "Loading projects...")
          projects <- api |> tator_get_project_list()
          list(api = api, user = user, projects = projects)
        },
        error = function(e) e
      )

      if (inherits(res, "error")) {
        rv$api <- NULL
        rv$user <- NULL
        rv$projects <- list()
        rv$connect_error <- conditionMessage(res)
        showNotification(paste("Connection failed:", conditionMessage(res)), type = "error", duration = 8)
      } else {
        rv$api <- res$api
        rv$user <- res$user
        rv$projects <- res$projects
        rv$media_raw <- list()
        rv$media_df <- data.frame()
        rv$annot_df <- data.frame()
        rv$frame_path <- NULL

        ops <- res$api$operations()
        updateSelectInput(session, "op_select", choices = ops, selected = if ("get_media_list" %in% ops) "get_media_list" else ops[[1L]])
        showNotification(
          sprintf("Connected to %s (%d operations bound)", res$api$host, length(ops)),
          type = "message"
        )
      }
    })
  })

  output$connection_status <- renderUI({
    if (!is.null(rv$connect_error)) {
      return(div(class = "alert alert-danger small p-2", strong("Connection error: "), rv$connect_error))
    }
    if (is.null(rv$api)) {
      return(div(class = "alert alert-secondary small p-2", "Not connected. Enter Host & Token and click Connect."))
    }
    user_label <- if (!is.null(rv$user)) {
      sprintf("%s (%s)", rv$user$username %||% "unknown", rv$user$email %||% "")
    } else {
      "Authenticated"
    }
    div(
      class = "alert alert-success small p-2 mb-2",
      tags$div(strong("Connected:"), " ", rv$api$host),
      tags$div(strong("User:"), " ", user_label),
      tags$div(
        strong("Schema:"), " v", rv$api$.state$version,
        sprintf(" (%d ops, %d models)", length(rv$api$operations()), length(rv$api$.state$models_meta))
      )
    )
  })

  output$project_picker_ui <- renderUI({
    req(rv$api)
    if (length(rv$projects) == 0L) {
      return(div(class = "text-muted small", "No projects accessible for this token."))
    }
    selectInput("project", "Project", choices = make_id_choices(rv$projects))
  })

  # ---- Refresh project metadata when project changes ----
  observeEvent(input$project, {
    req(rv$api, nzchar(input$project))
    pid <- as.integer(input$project)
    api <- rv$api

    rv$media_types <- tryCatch(api |> tator_get_media_type_list(project = pid), error = function(e) list())
    rv$sections <- tryCatch(api |> tator_get_section_list(project = pid), error = function(e) list())
    rv$loc_types <- tryCatch(api |> tator_get_localization_type_list(project = pid), error = function(e) list())
    rv$state_types <- tryCatch(api |> tator_get_state_type_list(project = pid), error = function(e) list())

    updateSelectInput(session, "media_type_filter", choices = make_id_choices(rv$media_types, include_all = TRUE))
    updateSelectInput(session, "upload_media_type", choices = make_id_choices(rv$media_types, include_all = FALSE))
    updateSelectInput(session, "section_filter", choices = make_id_choices(rv$sections, include_all = TRUE))

    rv$media_raw <- list()
    rv$media_df <- data.frame()
    rv$annot_df <- data.frame()
    rv$frame_path <- NULL
  })

  observe({
    types <- if (identical(input$annot_kind, "state")) rv$state_types else rv$loc_types
    updateSelectInput(session, "annot_type_filter", choices = make_id_choices(types, include_all = TRUE))
  })

  # ---- Tab 1: Media Explorer ----
  observeEvent(input$fetch_media, {
    req(rv$api, nzchar(input$project))
    pid <- as.integer(input$project)
    limit <- as.integer(input$media_limit %||% 50L)
    batch <- min(limit, 500L)
    max_pages <- max(1L, as.integer(ceiling(limit / batch)))

    query_args <- list(project = pid)
    if (nzchar(input$media_type_filter %||% "")) query_args$type <- as.integer(input$media_type_filter)
    if (nzchar(input$section_filter %||% "")) query_args$section <- as.integer(input$section_filter)
    if (nzchar(trimws(input$media_name_filter %||% ""))) query_args$name <- trimws(input$media_name_filter)

    withProgress(message = "Fetching media...", value = 0.3, {
      res <- tryCatch(
        rlang::exec(
          paginate_all,
          api = rv$api,
          func_name = "get_media_list",
          !!!query_args,
          batch_size = batch,
          max_pages = max_pages,
          as_df = FALSE,
          progress = FALSE
        ),
        error = function(e) e
      )
      if (inherits(res, "error")) {
        msg <- conditionMessage(res)
        message("[tator-explorer] Media query failed: ", msg)
        rv$media_error <- msg
        showNotification(paste("Media query failed:", msg), type = "error", duration = 10)
      } else {
        rv$media_error <- NULL
        if (length(res) > limit) {
          res <- structure(unclass(res)[seq_len(limit)], class = c("tator_list", "list"))
        }
        rv$media_raw <- res
        rv$media_df <- to_dataframe(res, flatten_attributes = TRUE, as_tibble = FALSE)
        rv$frame_path <- NULL
      }
    })
  })

  output$media_summary_banner <- renderUI({
    if (!is.null(rv$media_error)) {
      return(div(class = "alert alert-danger small p-2 mb-2", strong("Media query error: "), rv$media_error))
    }
    if (is.null(rv$api)) return(NULL)
    n <- length(rv$media_raw)
    if (n == 0L) {
      return(p(class = "text-muted small mb-2", "Click 'Fetch Media' to query media in the selected project."))
    }
    div(
      class = "small text-muted mb-2",
      sprintf("Loaded %d media item(s) across %d flattened column(s). Click any row below to preview frames or download.", n, ncol(rv$media_df))
    )
  })

  output$media_table <- renderDT({
    req(nrow(rv$media_df) > 0L)
    disp <- df_for_display(rv$media_df)
    datatable(
      disp,
      selection = "single",
      rownames = FALSE,
      options = list(pageLength = 10, scrollX = TRUE)
    )
  })

  selected_media <- reactive({
    idx <- input$media_table_rows_selected
    req(length(idx) == 1L, idx <= length(rv$media_raw))
    rv$media_raw[[idx]]
  })

  observeEvent(input$media_table_rows_selected, {
    rv$frame_path <- NULL
  })

  output$media_detail_panel <- renderUI({
    m <- selected_media()
    max_frame <- max(0L, as.integer((m$num_frames %||% 1L) - 1L))
    mf <- m$media_files
    file_counts <- if (is.list(mf)) {
      paste(
        sprintf("archival: %d", length(mf$archival %||% list())),
        sprintf("streaming: %d", length(mf$streaming %||% list())),
        sprintf("image: %d", length(mf$image %||% list())),
        sprintf("attachments: %d", length(mf$attachment %||% list())),
        sep = " | "
      )
    } else {
      "none"
    }

    card(
      card_header(sprintf("Selected Media: %s (ID: %s)", m$name %||% "unnamed", m$id)),
      layout_columns(
        col_widths = c(5, 7),
        div(
          tags$ul(
            class = "list-unstyled small",
            tags$li(strong("ID: "), m$id),
            tags$li(strong("Dimensions: "), sprintf("%s x %s", m$width %||% "?", m$height %||% "?")),
            tags$li(strong("Frames / FPS: "), sprintf("%s frames @ %s fps", m$num_frames %||% "?", m$fps %||% "?")),
            tags$li(strong("Media files: "), file_counts)
          ),
          numericInput("preview_frame_num", "Frame number", value = 0L, min = 0L, max = max_frame, step = 1L),
          div(
            class = "d-flex gap-2",
            actionButton("fetch_frame_btn", "Fetch Frame (`api$get_frame()`)", class = "btn-primary btn-sm"),
            downloadButton("download_media_btn", "Download Media (`download_media()`)", class = "btn-outline-secondary btn-sm")
          )
        ),
        div(
          imageOutput("frame_preview_img", height = "320px")
        )
      )
    )
  })

  observeEvent(input$fetch_frame_btn, {
    req(rv$api)
    m <- selected_media()
    frame_num <- as.integer(input$preview_frame_num %||% 0L)
    withProgress(message = "Fetching frame...", value = 0.5, {
      res <- tryCatch(
        rv$api$get_frame(id = m$id, frames = c(frame_num)),
        error = function(e) e
      )
      if (inherits(res, "error")) {
        showNotification(paste("get_frame failed:", conditionMessage(res)), type = "error", duration = 8)
      } else if (is.character(res) && length(res) == 1L && file.exists(res)) {
        rv$frame_path <- res
      } else {
        showNotification("Unexpected response from get_frame().", type = "warning")
      }
    })
  })

  output$frame_preview_img <- renderImage({
    req(rv$frame_path, file.exists(rv$frame_path))
    ext <- tolower(tools::file_ext(rv$frame_path))
    ct <- if (ext == "png") "image/png" else "image/jpeg"
    list(
      src = rv$frame_path,
      contentType = ct,
      style = "max-width: 100%; max-height: 310px; object-fit: contain; border-radius: 6px; border: 1px solid #ddd;",
      alt = "Tator frame preview"
    )
  }, deleteFile = FALSE)

  output$download_media_btn <- downloadHandler(
    filename = function() {
      m <- selected_media()
      m$name %||% paste0("media_", m$id)
    },
    content = function(file) {
      req(rv$api)
      m <- selected_media()
      download_media(rv$api, m, out_path = file, progress = FALSE)
    }
  )

  # ---- Tab 2: Localizations & States ----
  observeEvent(input$fetch_annots, {
    req(rv$api, nzchar(input$project))
    pid <- as.integer(input$project)
    limit <- as.integer(input$annot_limit %||% 200L)
    batch <- min(limit, 1000L)
    max_pages <- max(1L, as.integer(ceiling(limit / batch)))

    op_name <- if (identical(input$annot_kind, "state")) "get_state_list" else "get_localization_list"
    query_args <- list(project = pid)
    if (nzchar(input$annot_type_filter %||% "")) query_args$type <- as.integer(input$annot_type_filter)
    raw_mids <- trimws(input$annot_media_id %||% "")
    if (nzchar(raw_mids)) {
      mids <- as.integer(trimws(strsplit(raw_mids, ",", fixed = TRUE)[[1L]]))
      mids <- mids[!is.na(mids)]
      if (length(mids) > 0L) query_args$media_id <- mids
    }

    withProgress(message = paste("Paginating", op_name, "..."), value = 0.3, {
      res <- tryCatch(
        rlang::exec(
          paginate_all,
          api = rv$api,
          func_name = op_name,
          !!!query_args,
          batch_size = batch,
          max_pages = max_pages,
          as_df = TRUE,
          progress = FALSE
        ),
        error = function(e) e
      )
      if (inherits(res, "error")) {
        msg <- conditionMessage(res)
        message("[tator-explorer] Annotation query failed: ", msg)
        rv$annot_error <- msg
        showNotification(paste("Annotation query failed:", msg), type = "error", duration = 10)
      } else {
        rv$annot_error <- NULL
        df <- as.data.frame(res, stringsAsFactors = FALSE)
        if (nrow(df) > limit) df <- df[seq_len(limit), , drop = FALSE]
        rv$annot_df <- df

        # Populate plot column selector with scalar columns
        scalar_cols <- names(df)[!vapply(df, is.list, logical(1L))]
        default_col <- setdiff(scalar_cols, c("id", "elemental_id", "project", "user", "created_by", "modified_by"))
        selected_col <- if (length(default_col) > 0L) default_col[[1L]] else if (length(scalar_cols) > 0L) scalar_cols[[1L]] else ""
        updateSelectInput(session, "plot_column", choices = scalar_cols, selected = selected_col)
      }
    })
  })

  output$annot_summary_banner <- renderUI({
    if (!is.null(rv$annot_error)) {
      return(div(class = "alert alert-danger small p-2 mb-2", strong("Annotation query error: "), rv$annot_error))
    }
    if (is.null(rv$api)) return(NULL)
    if (nrow(rv$annot_df) == 0L) {
      return(p(class = "text-muted small mb-2", "Click 'Fetch Annotations' to paginate and flatten annotations with `to_dataframe()`."))
    }
    div(
      class = "small text-muted mb-2",
      sprintf("Loaded %d row(s) x %d column(s) (with `attributes` automatically flattened).", nrow(rv$annot_df), ncol(rv$annot_df))
    )
  })

  output$annot_table <- renderDT({
    req(nrow(rv$annot_df) > 0L)
    datatable(
      df_for_display(rv$annot_df),
      rownames = FALSE,
      options = list(pageLength = 10, scrollX = TRUE)
    )
  })

  output$download_annots_csv <- downloadHandler(
    filename = function() sprintf("tator_%ss_%s.csv", input$annot_kind, format(Sys.time(), "%Y%m%d_%H%M%S")),
    content = function(file) {
      utils::write.csv(df_for_display(rv$annot_df), file, row.names = FALSE)
    }
  )

  output$annot_plot <- renderPlot({
    req(nrow(rv$annot_df) > 0L, nzchar(input$plot_column %||% ""))
    col <- input$plot_column
    req(col %in% names(rv$annot_df))
    vals <- rv$annot_df[[col]]
    vals <- vals[!is.na(vals)]

    if (length(vals) == 0L) {
      plot.new()
      text(0.5, 0.5, paste("All values are NA in column:", col))
      return()
    }

    if (is.numeric(vals) && length(unique(vals)) > 12L) {
      ggplot(data.frame(v = vals), aes(x = v)) +
        geom_histogram(bins = 25, fill = "#2c3e50", color = "white") +
        labs(title = paste("Distribution of", col), x = col, y = "Count") +
        theme_minimal(base_size = 13)
    } else {
      tbl <- sort(table(as.character(vals)), decreasing = TRUE)
      top_tbl <- utils::head(tbl, 20L)
      plot_df <- data.frame(
        label = factor(names(top_tbl), levels = rev(names(top_tbl))),
        count = as.integer(top_tbl)
      )
      ggplot(plot_df, aes(x = label, y = count)) +
        geom_col(fill = "#18bc9c") +
        coord_flip() +
        labs(title = paste("Top values of", col), x = NULL, y = "Count") +
        theme_minimal(base_size = 13)
    }
  })

  # ---- Tab 3: Upload / Download Sandbox ----
  temp_roundtrip_log <- reactiveVal("Select a file and click 'Upload & Verify Download Round-Trip' to test presigned transfer.")

  observeEvent(input$run_temp_roundtrip, {
    req(rv$api, nzchar(input$project), input$temp_file_input)
    pid <- as.integer(input$project)
    src_path <- input$temp_file_input$datapath
    orig_name <- input$temp_file_input$name

    withProgress(message = "Running temporary file round-trip...", value = 0.2, {
      res <- tryCatch(
        {
          orig_md5 <- unname(tools::md5sum(src_path))
          orig_size <- file.info(src_path)$size

          incProgress(0.3, detail = "Uploading via upload_temporary_file()...")
          created <- upload_temporary_file(
            rv$api,
            project = pid,
            path = src_path,
            name = orig_name,
            hours = 1L,
            progress = FALSE
          )

          incProgress(0.3, detail = "Fetching metadata & downloading back...")
          tf_obj <- rv$api$get_temporary_file(id = created$id)
          dl_path <- tempfile(fileext = paste0("_", orig_name))
          on.exit(unlink(dl_path), add = TRUE)
          download_temporary_file(rv$api, tf_obj, out_path = dl_path, progress = FALSE)

          dl_md5 <- unname(tools::md5sum(dl_path))
          dl_size <- file.info(dl_path)$size

          paste(
            sprintf("SUCCESS! Round-trip verified for '%s'", orig_name),
            sprintf("  TemporaryFile ID : %s", created$id),
            sprintf("  Uploaded size    : %d bytes (MD5: %s)", orig_size, orig_md5),
            sprintf("  Downloaded size  : %d bytes (MD5: %s)", dl_size, dl_md5),
            sprintf("  Integrity match  : %s", identical(orig_md5, dl_md5)),
            sep = "\n"
          )
        },
        error = function(e) paste("FAILED:", conditionMessage(e))
      )
      temp_roundtrip_log(res)
    })
  })

  output$temp_roundtrip_output <- renderText(temp_roundtrip_log())

  media_upload_log <- reactiveVal("Choose a media type and file to test upload_media().")

  observeEvent(input$run_media_upload, {
    req(rv$api, nzchar(input$upload_media_type), input$media_file_input)
    tid <- as.integer(input$upload_media_type)
    src_path <- input$media_file_input$datapath
    orig_name <- input$media_file_input$name
    sec <- trimws(input$upload_section %||% "R Explorer Uploads")

    withProgress(message = paste("Uploading", orig_name, "..."), value = 0.3, {
      res <- tryCatch(
        {
          resp <- upload_media(
            rv$api,
            type_id = tid,
            path = src_path,
            fname = orig_name,
            section = if (nzchar(sec)) sec else "New Files",
            progress = FALSE
          )
          paste(
            sprintf("Upload succeeded for '%s'!", orig_name),
            jsonlite::toJSON(as.list(resp), auto_unbox = TRUE, pretty = TRUE),
            sep = "\n"
          )
        },
        error = function(e) paste("Upload failed:", conditionMessage(e))
      )
      media_upload_log(res)
    })
  })

  output$media_upload_output <- renderText(media_upload_log())

  # ---- Tab 4: API Schema Inspector ----
  observe({
    req(rv$api)
    pat <- trimws(input$op_search %||% "")
    ops <- rv$api$operations(if (nzchar(pat)) pat else NULL)
    cur <- isolate(input$op_select)
    sel <- if (!is.null(cur) && cur %in% ops) cur else if (length(ops) > 0L) ops[[1L]] else ""
    updateSelectInput(session, "op_select", choices = ops, selected = sel)
  })

  output$op_detail_ui <- renderUI({
    req(rv$api, nzchar(input$op_select %||% ""))
    ep <- rv$api$.state$endpoints[[input$op_select]]
    req(!is.null(ep))

    path_items <- if (length(ep$path_params) > 0L) {
      tags$ul(lapply(ep$path_params, function(p) {
        desc <- ep$path_param_docs[[p]]$description %||% ""
        tags$li(tags$code(p), " — ", desc)
      }))
    } else {
      p(class = "text-muted small", "None")
    }

    query_items <- if (length(ep$query_params) > 0L) {
      tags$ul(lapply(names(ep$query_params), function(qp) {
        meta <- ep$query_params[[qp]]
        qtype <- meta$schema$type %||% "any"
        tags$li(tags$code(qp), sprintf(" (%s) — ", qtype), meta$description %||% "")
      }))
    } else {
      p(class = "text-muted small", "None")
    }

    body_ui <- if (!is.null(ep$body_param)) {
      p(
        tags$code(ep$body_param),
        sprintf(" [%s, %s]", ep$body_content_type %||% "application/json", if (isTRUE(ep$body_required)) "required" else "optional")
      )
    } else {
      p(class = "text-muted small", "None")
    }

    tagList(
      h4(tags$span(class = "badge bg-primary me-2", ep$method), tags$code(ep$path)),
      p(ep$description %||% ep$summary %||% ""),
      div(
        class = "bg-light p-2 rounded mb-3 small",
        tags$div(strong("Dynamic call: "), tags$code(sprintf("api$%s(...)", ep$func_name))),
        tags$div(strong("Static pipe wrapper: "), tags$code(sprintf("api |> tator_%s(...)", ep$func_name)))
      ),
      h6("Path Parameters"), path_items,
      h6("Request Body"), body_ui,
      h6("Query Parameters"), query_items
    )
  })
}

shinyApp(ui, server)
