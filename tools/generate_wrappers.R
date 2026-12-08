#!/usr/bin/env Rscript
# Generate thin static exported wrapper functions (tator_<op>) from Tator's
# OpenAPI schema YAML. Zero Java / Docker / openapi-generator required.
#
# Usage:
#   Rscript tools/generate_wrappers.R [path_or_url_to_schema.yaml] [output_path]

args <- commandArgs(trailingOnly = TRUE)
schema_src <- if (length(args) >= 1L && nzchar(args[[1L]])) {
  args[[1L]]
} else {
  "../../../api/main/schema/schema.yaml"
}
out_file <- if (length(args) >= 2L && nzchar(args[[2L]])) {
  args[[2L]]
} else {
  "R/api-generated.R"
}

if (!requireNamespace("yaml", quietly = TRUE)) {
  stop("Package 'yaml' is required to run generate_wrappers.R")
}

`%||%` <- function(x, y) if (is.null(x)) y else x

read_yaml_safe <- function(text) {
  yaml::read_yaml(
    text = text,
    eval.expr = FALSE,
    handlers = list(
      int = function(x) {
        val <- suppressWarnings(as.integer(x))
        if (is.na(val)) as.numeric(x) else val
      }
    )
  )
}

pythonify_operation_id <- function(op_id) {
  matches <- regmatches(op_id, gregexpr("[A-Z][a-z0-9]*", op_id, perl = TRUE))[[1L]]
  if (length(matches) > 0L) {
    paste(tolower(matches), collapse = "_")
  } else {
    tolower(op_id)
  }
}

sanitize_md_inline <- function(text, fallback = "") {
  if (is.null(text) || !is.character(text) || length(text) == 0L || is.na(text[[1L]])) {
    return(fallback)
  }
  s <- paste(text, collapse = " ")
  # Collapse whitespace / newlines to single spaces for safe inline roxygen
  s <- gsub("[\r\n\t]+", " ", s)
  s <- gsub("\\s+", " ", s)
  s <- trimws(s)
  if (!nzchar(s)) {
    return(fallback)
  }
  # Escape characters that can break roxygen2 / Rd parsing
  s <- gsub("\\\\", "\\\\\\\\", s)
  s <- gsub("@", "@@", s, fixed = TRUE)
  # Neutralize markdown/Rd special delimiters that might be unbalanced in OpenAPI prose
  s <- gsub("[{}]", "", s)
  s <- gsub("<([^>]+)>", "`\\1`", s, perl = TRUE)
  # Escape square brackets so expressions like [attribute2::value2] are not
  # treated by roxygen2 markdown as cross-package Rd links
  s <- gsub("\\[", "\\\\[", s, perl = TRUE)
  s <- gsub("\\]", "\\\\]", s, perl = TRUE)
  # Balance or strip stray backticks
  bt_count <- lengths(regmatches(s, gregexpr("`", s, fixed = TRUE)))
  if (bt_count %% 2L != 0L) {
    s <- gsub("`", "'", s, fixed = TRUE)
  }
  s
}

humanize_title <- function(op_id) {
  words <- regmatches(op_id, gregexpr("[A-Z][a-z0-9]*", op_id, perl = TRUE))[[1L]]
  if (length(words) == 0L) {
    return(op_id)
  }
  paste(c(words[[1L]], tolower(words[-1L])), collapse = " ")
}

wrap_roxygen <- function(prefix, text, width = 76L) {
  full <- paste0(prefix, text)
  wrapped <- strwrap(full, width = width, exdent = 2L)
  paste0("#' ", wrapped)
}

# Load schema from local path or URL
if (grepl("^https?://", schema_src)) {
  if (!requireNamespace("httr2", quietly = TRUE)) {
    stop("Package 'httr2' is required to fetch schema from URL")
  }
  resp <- httr2::req_perform(httr2::request(schema_src))
  raw_yaml <- httr2::resp_body_string(resp)
  schema <- read_yaml_safe(raw_yaml)
} else {
  if (!file.exists(schema_src)) {
    stop("Schema file not found: ", schema_src)
  }
  raw_yaml <- paste(readLines(schema_src, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  schema <- read_yaml_safe(raw_yaml)
}

paths <- schema$paths
if (is.null(paths)) {
  stop("No `paths` found in OpenAPI schema")
}

http_methods <- c("get", "post", "put", "patch", "delete", "head", "options")
endpoints <- list()

for (path in names(paths)) {
  path_item <- paths[[path]]
  if (!is.list(path_item)) next
  path_level_params <- path_item$parameters %||% list()

  for (method in names(path_item)) {
    if (!(tolower(method) %in% http_methods)) next
    op <- path_item[[method]]
    if (!is.list(op) || is.null(op$operationId) || !nzchar(op$operationId)) next

    op_id <- op$operationId
    func_name <- pythonify_operation_id(op_id)

    raw_path_matches <- regmatches(path, gregexpr("\\{([^}]+)\\}", path, perl = TRUE))[[1L]]
    path_params <- if (length(raw_path_matches) > 0L) {
      sub("^\\{(.+)\\}$", "\\1", raw_path_matches, perl = TRUE)
    } else {
      character(0L)
    }

    all_params <- c(path_level_params, op$parameters)
    path_param_docs <- list()
    query_params <- list()
    for (param in all_params) {
      if (!is.list(param) || is.null(param$name)) next
      loc <- param[["in"]]
      if (identical(loc, "query")) {
        query_params[[param$name]] <- param
      } else if (identical(loc, "path")) {
        path_param_docs[[param$name]] <- param
      }
    }

    body_param <- NULL
    body_required <- FALSE
    body_desc <- NULL
    rb <- op$requestBody
    if (is.list(rb)) {
      body_required <- isTRUE(rb$required)
      body_desc <- rb$description
      content <- rb$content
      if (is.list(content) && length(content) > 0L) {
        media_spec <- content[[1L]]
        body_schema <- if (is.list(media_spec)) media_spec$schema else NULL
        schema_ref <- if (is.list(body_schema)) body_schema[["$ref"]] else NULL
        if (!is.null(schema_ref) && nzchar(schema_ref)) {
          ref_name <- sub("^.*/", "", schema_ref)
          body_param <- pythonify_operation_id(ref_name)
          if (is.null(body_desc) || !nzchar(body_desc)) {
            body_desc <- sprintf("Named list or `%s` object for the request body.", ref_name)
          }
        } else {
          body_param <- "body"
          if (is.null(body_desc) || !nzchar(body_desc)) {
            ct <- names(content)[[1L]]
            if (identical(ct, "application/octet-stream")) {
              body_desc <- "Raw vector or path to a binary file for the request body."
            } else {
              body_desc <- "Request body (named list, list of specs, or data frame)."
            }
          }
        }
      } else {
        body_param <- "body"
        body_desc <- "Request body."
      }
    }

    endpoints[[func_name]] <- list(
      op_id = op_id,
      func_name = func_name,
      wrapper_name = paste0("tator_", func_name),
      method = toupper(method),
      path = path,
      path_params = path_params,
      path_param_docs = path_param_docs,
      query_params = query_params,
      body_param = body_param,
      body_required = body_required,
      body_desc = body_desc,
      summary = op$summary,
      description = op$description
    )
  }
}

op_names <- sort(names(endpoints))

lines <- c(
  "# Generated by tools/generate_wrappers.R -- do not edit by hand.",
  sprintf("# Source schema version: %s (%d operations)", schema$info$version %||% "unknown", length(op_names)),
  ""
)

for (nm in op_names) {
  ep <- endpoints[[nm]]
  title <- sanitize_md_inline(ep$summary, fallback = humanize_title(ep$op_id))
  desc <- sanitize_md_inline(ep$description, fallback = paste0(title, "."))

  doc_lines <- c(
    paste0("#' ", title),
    "#'",
    wrap_roxygen("", desc),
    "#'",
    sprintf("#' Calls `%s %s` via the dynamic OpenAPI client.", ep$method, ep$path),
    "#'",
    "#' @param api A `tator_api` client object created by [get_api()]."
  )

  sig_parts <- c("api")
  capture_lines <- character(0L)

  for (p in ep$path_params) {
    p_doc <- sanitize_md_inline(
      if (!is.null(ep$path_param_docs[[p]])) ep$path_param_docs[[p]]$description else NULL,
      fallback = sprintf("Path parameter `%s`.", p)
    )
    doc_lines <- c(doc_lines, wrap_roxygen(sprintf("@param %s ", p), p_doc))
    sig_parts <- c(sig_parts, p)
    capture_lines <- c(
      capture_lines,
      sprintf('  if (!missing(%s)) args[["%s"]] <- %s', p, p, p)
    )
  }

  if (!is.null(ep$body_param)) {
    bp <- ep$body_param
    b_doc <- sanitize_md_inline(ep$body_desc, fallback = "Request body.")
    doc_lines <- c(doc_lines, wrap_roxygen(sprintf("@param %s ", bp), b_doc))
    if (isTRUE(ep$body_required)) {
      sig_parts <- c(sig_parts, bp)
      capture_lines <- c(
        capture_lines,
        sprintf('  if (!missing(%s)) args[["%s"]] <- %s', bp, bp, bp)
      )
    } else {
      sig_parts <- c(sig_parts, paste0(bp, " = NULL"))
      capture_lines <- c(
        capture_lines,
        sprintf('  if (!is.null(%s)) args[["%s"]] <- %s', bp, bp, bp)
      )
    }
  }

  for (qp_name in names(ep$query_params)) {
    qp <- ep$query_params[[qp_name]]
    q_doc <- sanitize_md_inline(
      qp$description,
      fallback = sprintf("Optional query parameter `%s`.", qp_name)
    )
    doc_lines <- c(doc_lines, wrap_roxygen(sprintf("@param %s ", qp_name), q_doc))
    sig_parts <- c(sig_parts, paste0(qp_name, " = NULL"))
    capture_lines <- c(
      capture_lines,
      sprintf('  if (!is.null(%s)) args[["%s"]] <- %s', qp_name, qp_name, qp_name)
    )
  }

  sig_parts <- c(sig_parts, "...")
  doc_lines <- c(
    doc_lines,
    "#' @param ... Additional named query parameters or client options (`format`, `timeout`, `out_path`) forwarded to the live server schema.",
    "#' @return Decoded API response (`tator_object`, `tator_list`, file path, raw vector, or `NULL`).",
    "#' @export"
  )

  # Format function signature nicely across lines if long
  sig_str <- paste(sig_parts, collapse = ", ")
  if (nchar(ep$wrapper_name) + nchar(sig_str) + 16L > 90L) {
    fn_header <- c(
      sprintf("%s <- function(", ep$wrapper_name),
      paste0("  ", sig_parts, c(rep(",", length(sig_parts) - 1L), "")),
      ") {"
    )
  } else {
    fn_header <- sprintf("%s <- function(%s) {", ep$wrapper_name, sig_str)
  }

  fn_body <- c(
    "  args <- list()",
    capture_lines,
    sprintf('  call_api_operation(api, "%s", args = args, dots = list(...))', ep$func_name),
    "}",
    ""
  )

  lines <- c(lines, doc_lines, fn_header, fn_body)
}

writeLines(lines, out_file, useBytes = TRUE)
message(sprintf("Generated %d static wrappers in %s", length(op_names), out_file))

# Also emit a compact, single-file Markdown endpoint index for AI agents & quick lookup
ref_file <- if (length(args) >= 3L && nzchar(args[[3L]])) {
  args[[3L]]
} else {
  "inst/endpoints-reference.md"
}
dir.create(dirname(ref_file), recursive = TRUE, showWarnings = FALSE)

ref_lines <- c(
  "# Tator R API Endpoints Reference",
  "",
  sprintf(
    "> Auto-generated from Tator OpenAPI schema (v%s, %d operations). Every operation can be called either as `api$<operation>(...)` or `api |> tator_<operation>(...)`. Use `api$help('<operation>', format = 'json')` for full live parameter and body schemas.",
    schema$info$version %||% "unknown",
    length(op_names)
  ),
  "",
  "| Operation | Static Wrapper | Endpoint | Required Args | Summary |",
  "| :--- | :--- | :--- | :--- | :--- |"
)

for (nm in op_names) {
  ep <- endpoints[[nm]]
  req_args <- ep$path_params
  if (!is.null(ep$body_param) && isTRUE(ep$body_required)) {
    req_args <- c(req_args, ep$body_param)
  }
  req_str <- if (length(req_args) > 0L) paste0("`", req_args, "`", collapse = ", ") else "—"
  sum_raw <- ep$summary %||% humanize_title(ep$op_id)
  sum_clean <- trimws(gsub("\\s+", " ", gsub("\\|", "/", sum_raw)))
  if (nchar(sum_clean) > 90L) {
    sum_clean <- paste0(substr(sum_clean, 1L, 87L), "...")
  }
  ref_lines <- c(
    ref_lines,
    sprintf(
      "| `%s` | `tator_%s()` | `%s %s` | %s | %s |",
      ep$func_name,
      ep$func_name,
      ep$method,
      ep$path,
      req_str,
      sum_clean
    )
  )
}

writeLines(ref_lines, ref_file, useBytes = TRUE)
message(sprintf("Generated compact endpoint index in %s", ref_file))
