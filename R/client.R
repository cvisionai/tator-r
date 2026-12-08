# Dynamic OpenAPI client for Tator

#' Create an authenticated Tator API client
#'
#' Connects to a Tator host, fetches `{host}/schema` (with ETag-based
#' conditional caching), and returns a `tator_api` client object with all API
#' operations dynamically bound as snake_case methods.
#'
#' Operations can be invoked either directly on the client object
#' (`api$get_media_list(project = 1)`) or via the generated pipe-friendly
#' static wrappers (`api |> tator_get_media_list(project = 1)`).
#'
#' @param host Base URL of the Tator server (default: `"https://cloud.tator.io"`).
#' @param token API authentication token. Defaults to the `TATOR_TOKEN`
#'   environment variable.
#' @param schema_path Optional path to a local OpenAPI YAML schema file. When
#'   supplied, skips fetching `{host}/schema` over the network (useful for
#'   offline workflows and testing).
#' @param timeout Default HTTP request timeout in seconds (default: `30`).
#' @param max_tries Maximum number of HTTP attempts for transient errors
#'   (default: `3`).
#' @param debug If `TRUE`, logs request/response summaries via `cli`
#'   (default: `FALSE`).
#' @param cache If `TRUE`, caches the parsed schema in memory and sends
#'   `If-None-Match` conditional requests on subsequent calls (default: `TRUE`).
#'
#' @return A `tator_api` environment object containing all dynamically bound
#'   API methods, `models`, `help()`, `operations()`, and `request()`.
#' @export
#' @examples
#' \dontrun{
#' api <- get_api("https://cloud.tator.io", Sys.getenv("TATOR_TOKEN"))
#' projects <- api$get_project_list()
#' medias <- api |> tator_get_media_list(project = projects[[1]]$id, stop = 10)
#' }
get_api <- function(host = "https://cloud.tator.io",
                    token = Sys.getenv("TATOR_TOKEN", unset = ""),
                    schema_path = NULL,
                    timeout = 30,
                    max_tries = 3L,
                    debug = FALSE,
                    cache = TRUE) {
  if (!is_nonempty_string(host)) {
    tator_validation_abort("`host` must be a non-empty character string.")
  }
  base_url <- normalize_host(host)
  schema_url <- paste0(base_url, "/schema")

  bundle <- load_tator_schema(
    schema_url = schema_url,
    schema_path = schema_path,
    timeout = timeout,
    max_tries = as.integer(max_tries),
    cache = cache
  )

  # Keep token in private state env so printing api never leaks credentials
  state <- new.env(parent = emptyenv())
  state$host <- base_url
  state$token <- if (is_nonempty_string(token)) token else NULL
  state$timeout <- timeout
  state$max_tries <- as.integer(max_tries)
  state$debug <- isTRUE(debug)
  state$schema <- bundle$schema
  state$schemas <- bundle$schemas
  state$endpoints <- bundle$endpoints
  state$models_meta <- bundle$models_meta
  state$version <- bundle$version
  state$etag <- bundle$etag

  client <- new.env(parent = emptyenv())
  client$.state <- state
  client$host <- base_url
  client$schema <- bundle$schema
  client$models <- build_model_constructors(bundle$models_meta)

  # Introspection helpers
  client$operations <- function(pattern = NULL) {
    ops <- sort(names(state$endpoints))
    if (is_nonempty_string(pattern)) {
      ops <- grep(pattern, ops, value = TRUE, ignore.case = TRUE)
    }
    ops
  }

  client$help <- function(operation = NULL, format = c("cli", "markdown", "json")) {
    tator_help(client, operation = operation, format = match.arg(format))
  }

  client$request <- function(operation, ...) {
    call_api_operation(client, operation, dots = list(...))
  }

  # Bind every schema operation as a method with real R formals
  for (op_name in names(bundle$endpoints)) {
    client[[op_name]] <- build_endpoint_function(client, op_name, bundle$endpoints[[op_name]])
  }

  structure(client, class = "tator_api")
}

#' Assert that an object is a valid tator_api client
#' @noRd
assert_tator_api <- function(api, call = rlang::caller_env()) {
  if (!inherits(api, "tator_api") || !is.environment(api) || is.null(api$.state)) {
    tator_validation_abort(
      "`api` must be a `tator_api` object created with `get_api()`.",
      call = call
    )
  }
}

#' Build a bound endpoint function with real R formals for autocomplete & args()
#' @noRd
build_endpoint_function <- function(client, op_name, endpoint) {
  # Build formal parameter list: path_params (required), body_param, query_params, ...
  fmls <- list()
  for (p in endpoint$path_params) {
    fmls[[p]] <- rlang::missing_arg()
  }
  if (!is.null(endpoint$body_param)) {
    if (isTRUE(endpoint$body_required)) {
      fmls[[endpoint$body_param]] <- rlang::missing_arg()
    } else {
      fmls[endpoint$body_param] <- list(NULL)
    }
  }
  for (qp_name in names(endpoint$query_params)) {
    fmls[qp_name] <- list(NULL)
  }
  fmls[["..."]] <- rlang::missing_arg()

  fn_env <- new.env(parent = asNamespace("tator"))
  fn_env$.client <- client
  fn_env$.op_name <- op_name
  fn_env$.param_names <- setdiff(names(fmls), "...")

  fn_body <- quote({
    captured <- list()
    cur_env <- environment()
    for (pnm in .param_names) {
      if (!rlang::is_missing(cur_env[[pnm]])) {
        val <- get(pnm, envir = cur_env, inherits = FALSE)
        if (!is.null(val)) {
          captured[[pnm]] <- val
        }
      }
    }
    call_api_operation(.client, .op_name, args = captured, dots = list(...))
  })

  fn <- as.function(c(fmls, list(fn_body)), envir = fn_env)
  fn
}

#' Dispatch an API operation by name against the live schema on a tator_api client
#'
#' Shared execution engine used by both dynamic `api$<op>(...)` methods and
#' generated static `tator_<op>(api, ...)` wrappers.
#' @noRd
call_api_operation <- function(api, operation, args = list(), dots = list(), call = rlang::caller_env()) {
  assert_tator_api(api, call = call)
  state <- api$.state

  endpoint <- state$endpoints[[operation]]
  if (is.null(endpoint)) {
    available <- names(state$endpoints)
    close <- agrep(operation, available, value = TRUE, max.distance = 0.25)
    hint <- if (length(close) > 0L) {
      c("i" = paste0("Did you mean: ", paste(utils::head(close, 3L), collapse = ", "), "?"))
    }
    tator_validation_abort(
      c(sprintf("Unknown API operation `%s` on host %s.", operation, state$host), hint),
      call = call
    )
  }

  # Merge explicit args and dots (dots override if user forwarded extras)
  all_args <- args
  if (length(dots) > 0L) {
    dot_names <- names(dots)
    if (is.null(dot_names) || any(!nzchar(dot_names))) {
      tator_validation_abort(
        sprintf("Extra arguments in `...` for `%s()` must be named.", operation),
        call = call
      )
    }
    for (nm in dot_names) {
      if (!is.null(dots[[nm]])) {
        all_args[[nm]] <- dots[[nm]]
      }
    }
  }

  # Extract special client-side options
  req_timeout <- all_args[["timeout"]] %||% all_args[["_request_timeout"]] %||% state$timeout
  all_args[["timeout"]] <- NULL
  all_args[["_request_timeout"]] <- NULL

  out_path <- all_args[["out_path"]]
  all_args[["out_path"]] <- NULL

  # Expand `filter = tator_filter(...)` into query parameters
  filter_obj <- all_args[["filter"]]
  all_args[["filter"]] <- NULL
  if (!is.null(filter_obj)) {
    if (!inherits(filter_obj, "tator_filter") && !is_named_list(filter_obj)) {
      tator_validation_abort(
        "`filter` must be created with `tator_filter()` or be a named list of attribute filter params.",
        call = call
      )
    }
    for (fk in names(filter_obj)) {
      all_args[[fk]] <- c(all_args[[fk]], filter_obj[[fk]])
    }
  }

  # 1. Resolve path parameters
  url_path <- endpoint$path
  for (p in endpoint$path_params) {
    if (is.null(all_args[[p]])) {
      tator_validation_abort(
        sprintf("Missing required path parameter `%s` for `%s()`.", p, operation),
        call = call
      )
    }
    val_str <- utils::URLencode(format_query_scalar(all_args[[p]]), reserved = TRUE)
    url_path <- gsub(paste0("\\{", p, "\\}"), val_str, url_path, perl = TRUE)
    all_args[[p]] <- NULL
  }

  # 2. Resolve request body
  body_val <- NULL
  if (!is.null(endpoint$body_param)) {
    bp <- endpoint$body_param
    if (bp %in% names(all_args)) {
      body_val <- all_args[[bp]]
      all_args[[bp]] <- NULL
    } else if ("body" %in% names(all_args)) {
      # Convenience alias if caller passes body = ...
      body_val <- all_args[["body"]]
      all_args[["body"]] <- NULL
    }
    if (isTRUE(endpoint$body_required) && is.null(body_val)) {
      tator_validation_abort(
        sprintf("Missing required body parameter `%s` for `%s()`.", bp, operation),
        call = call
      )
    }
  }

  # 3. Resolve query parameters (plus `format` which Tator supports for jsonl streaming)
  known_qps <- names(endpoint$query_params)
  query_raw <- list()
  for (qp in known_qps) {
    if (qp %in% names(all_args)) {
      query_raw[[qp]] <- all_args[[qp]]
      all_args[[qp]] <- NULL
    }
  }
  if ("format" %in% names(all_args)) {
    query_raw[["format"]] <- all_args[["format"]]
    all_args[["format"]] <- NULL
  }

  # 4. Reject unknown arguments
  if (length(all_args) > 0L) {
    unknown <- names(all_args)
    valid_names <- c(endpoint$path_params, endpoint$body_param, known_qps, "filter", "format", "timeout", "out_path")
    tator_validation_abort(
      c(
        sprintf("Unexpected argument(s) for `%s()`: %s", operation, paste(unknown, collapse = ", ")),
        "i" = paste0("Valid arguments: ", paste(valid_names, collapse = ", "))
      ),
      call = call
    )
  }

  query <- prepare_query_params(query_raw)
  is_streaming <- identical(query[["format"]], "jsonl")

  # 5. Build and execute httr2 request
  url <- paste0(state$host, url_path)
  req <- httr2::request(url)
  req <- httr2::req_method(req, endpoint$method)
  req <- httr2::req_user_agent(req, tator_user_agent())

  if (is_nonempty_string(state$token)) {
    req <- httr2::req_headers_redacted(req, Authorization = paste("Token", state$token))
  }

  if (length(query) > 0L) {
    req <- rlang::exec(httr2::req_url_query, req, !!!query)
  }

  if (!is.null(body_val)) {
    if (identical(endpoint$body_content_type, "application/octet-stream")) {
      if (is.raw(body_val)) {
        req <- httr2::req_body_raw(req, body_val, type = "application/octet-stream")
      } else if (is_nonempty_string(body_val) && file.exists(body_val)) {
        req <- httr2::req_body_file(req, body_val, type = "application/octet-stream")
      } else {
        tator_validation_abort(
          sprintf("Body for `%s()` must be a raw vector or an existing file path.", operation),
          call = call
        )
      }
    } else {
      json_str <- encode_json_body(
        body_val,
        schema_def = endpoint$body_schema,
        schemas = state$schemas
      )
      req <- httr2::req_body_raw(req, json_str, type = "application/json")
    }
  }

  req <- httr2::req_timeout(req, req_timeout)
  if (state$max_tries > 1L) {
    req <- httr2::req_retry(
      req,
      max_tries = state$max_tries,
      is_transient = function(resp) httr2::resp_status(resp) %in% c(429L, 502L, 503L, 504L)
    )
  }
  req <- httr2::req_error(req, is_error = function(resp) FALSE)

  if (isTRUE(state$debug)) {
    cli::cli_inform(c(
      "i" = "{endpoint$method} {url}",
      if (length(query) > 0L) c(" " = "Query: {paste(names(query), query, sep = '=', collapse = '&')}")
    ))
  }

  resp <- httr2::req_perform(req)
  status <- httr2::resp_status(resp)

  if (isTRUE(state$debug)) {
    cli::cli_inform("i" = "Response: {status} ({httr2::resp_header(resp, 'content-type') %||% 'unknown'})")
  }

  if (status >= 400L) {
    tator_api_abort(resp, call = call)
  }

  decode_response(
    resp = resp,
    endpoint = endpoint,
    schemas = state$schemas,
    models_meta = state$models_meta,
    is_streaming = is_streaming,
    out_path = out_path
  )
}

#' Display interactive or machine-readable documentation for a Tator API operation
#'
#' Returns or prints the HTTP method, path, parameters, request body schema, and
#' description from the live OpenAPI schema attached to `api`. Supports
#' human-readable console output (`format = "cli"`) as well as clean Markdown
#' (`format = "markdown"`) and structured JSON (`format = "json"`) for scripts
#' and AI coding agents.
#'
#' @param api A `tator_api` object created by [get_api()].
#' @param operation Optional snake_case operation name (e.g.
#'   `"get_media_list"`). Leading `"tator_"` is stripped automatically. If
#'   `NULL`, lists available operations.
#' @param format Output format: `"cli"` (default, prints styled text to console
#'   and invisibly returns endpoint metadata), `"markdown"` (returns a clean
#'   Markdown string with no ANSI codes), or `"json"` (returns a JSON string
#'   describing the operation and its schema fields).
#' @return For `"cli"`, invisibly returns the endpoint metadata (or operation
#'   vector if `operation` is `NULL`). For `"markdown"` and `"json"`, returns a
#'   character string.
#' @export
tator_help <- function(api, operation = NULL, format = c("cli", "markdown", "json")) {
  assert_tator_api(api)
  format <- match.arg(format)
  endpoints <- api$.state$endpoints

  if (is.null(operation)) {
    ops <- sort(names(endpoints))
    if (format == "json") {
      summary_list <- lapply(ops, function(nm) {
        ep <- endpoints[[nm]]
        list(
          operation = ep$func_name,
          wrapper = paste0("tator_", ep$func_name),
          method = ep$method,
          path = ep$path,
          summary = trimws(gsub("\\s+", " ", ep$summary %||% ""))
        )
      })
      return(as.character(jsonlite::toJSON(summary_list, auto_unbox = TRUE, pretty = TRUE)))
    }
    if (format == "markdown") {
      rows <- vapply(ops, function(nm) {
        ep <- endpoints[[nm]]
        sprintf("| `%s` | `tator_%s()` | `%s %s` |", ep$func_name, ep$func_name, ep$method, ep$path)
      }, character(1L))
      return(paste(
        c(
          sprintf("# Tator API Operations (%d)", length(ops)),
          "",
          "| Dynamic Method | Static Wrapper | Endpoint |",
          "| :--- | :--- | :--- |",
          rows
        ),
        collapse = "\n"
      ))
    }
    cli::cli_h2("Tator API Operations ({length(ops)})")
    cli::cli_text("Call {.code api$help('<operation>')} or {.code api$operations('<pattern>')} to inspect endpoints.")
    cli::cli_text(paste(utils::head(ops, 20L), collapse = ", "))
    if (length(ops) > 20L) {
      cli::cli_text("{.emph ... and {length(ops) - 20L} more}")
    }
    return(invisible(ops))
  }

  clean_op <- sub("^tator_", "", operation)
  ep <- endpoints[[clean_op]]
  if (is.null(ep)) {
    matches <- grep(clean_op, names(endpoints), value = TRUE, ignore.case = TRUE)
    if (format == "json") {
      return(as.character(jsonlite::toJSON(
        list(error = paste0("Operation not found: ", operation), suggestions = I(utils::head(matches, 10L))),
        auto_unbox = TRUE,
        pretty = TRUE
      )))
    }
    if (format == "markdown") {
      hint <- if (length(matches) > 0L) {
        paste0("\n\nMatching operations: ", paste0("`", utils::head(matches, 10L), "`", collapse = ", "))
      } else {
        ""
      }
      return(paste0("Operation `", operation, "` not found.", hint))
    }
    cli::cli_alert_warning("Operation {.code {operation}} not found.")
    if (length(matches) > 0L) {
      cli::cli_text("Matching operations: {paste(utils::head(matches, 10L), collapse = ', ')}")
    }
    return(invisible(NULL))
  }

  # Extract structured body schema details for both markdown and json formats
  body_info <- NULL
  if (!is.null(ep$body_param)) {
    resolved <- resolve_schema_ref(ep$body_schema, api$.state$schemas)
    props <- if (is.list(resolved$schema)) resolved$schema$properties %||% list() else list()
    req_fields <- if (is.list(resolved$schema)) {
      unlist(resolved$schema$required %||% list(), use.names = FALSE)
    } else {
      character(0L)
    }
    body_info <- list(
      param = ep$body_param,
      required = isTRUE(ep$body_required),
      content_type = ep$body_content_type %||% "application/json",
      schema_name = resolved$name,
      required_fields = I(req_fields %||% character(0L)),
      fields = I(names(props) %||% character(0L))
    )
  }

  if (format == "json") {
    payload <- list(
      operation = ep$func_name,
      wrapper = paste0("tator_", ep$func_name),
      method = ep$method,
      path = ep$path,
      description = trimws(ep$description %||% ep$summary %||% ""),
      path_params = I(ep$path_params),
      body = body_info,
      query_params = lapply(names(ep$query_params), function(qnm) {
        qp <- ep$query_params[[qnm]]
        list(
          name = qnm,
          type = qp$schema$type %||% "any",
          description = trimws(gsub("\\s+", " ", qp$description %||% ""))
        )
      })
    )
    return(as.character(jsonlite::toJSON(payload, auto_unbox = TRUE, null = "null", pretty = TRUE)))
  }

  if (format == "markdown") {
    md <- c(
      sprintf("## `%s` (`%s %s`)", ep$func_name, ep$method, ep$path),
      "",
      sprintf("- Dynamic call: `api$%s(...)`", ep$func_name),
      sprintf("- Static wrapper: `api |> tator_%s(...)`", ep$func_name),
      ""
    )
    if (is_nonempty_string(ep$description)) {
      md <- c(md, trimws(ep$description), "")
    }
    if (length(ep$path_params) > 0L) {
      md <- c(md, "### Path Parameters")
      for (p in ep$path_params) {
        pdoc <- trimws(gsub("\\s+", " ", ep$path_param_docs[[p]]$description %||% ""))
        md <- c(md, sprintf("- `%s`: %s", p, pdoc))
      }
      md <- c(md, "")
    }
    if (!is.null(body_info)) {
      md <- c(
        md,
        "### Request Body",
        sprintf(
          "- `%s` (%s, `%s`)",
          body_info$param,
          if (body_info$required) "required" else "optional",
          body_info$content_type
        )
      )
      if (is_nonempty_string(body_info$schema_name)) {
        md <- c(md, sprintf("- Schema: `%s`", body_info$schema_name))
      }
      if (length(body_info$fields) > 0L) {
        md <- c(md, sprintf("- Fields: %s", paste0("`", body_info$fields, "`", collapse = ", ")))
      }
      md <- c(md, "")
    }
    if (length(ep$query_params) > 0L) {
      md <- c(md, "### Query Parameters")
      for (qp_name in names(ep$query_params)) {
        qp <- ep$query_params[[qp_name]]
        qtype <- qp$schema$type %||% "any"
        qdesc <- trimws(gsub("\\s+", " ", qp$description %||% ""))
        md <- c(md, sprintf("- `%s` (`%s`): %s", qp_name, qtype, qdesc))
      }
      md <- c(md, "")
    }
    return(paste(md, collapse = "\n"))
  }

  cli::cli_h2("{ep$func_name} ({ep$method} {ep$path})")
  if (is_nonempty_string(ep$description)) {
    cli::cli_text(trimws(ep$description))
  }

  if (length(ep$path_params) > 0L) {
    cli::cli_h3("Path Parameters")
    for (p in ep$path_params) {
      pdoc <- ep$path_param_docs[[p]]$description %||% ""
      cli::cli_li("{.arg {p}}: {trimws(pdoc)}")
    }
  }

  if (!is.null(body_info)) {
    cli::cli_h3("Request Body")
    req_tag <- if (body_info$required) " (required)" else " (optional)"
    cli::cli_li("{.arg {body_info$param}}{req_tag} [{body_info$content_type}]")
    if (is_nonempty_string(body_info$schema_name) && length(body_info$fields) > 0L) {
      cli::cli_text("  Schema {.cls {body_info$schema_name}} fields: {paste(body_info$fields, collapse = ', ')}")
    }
  }

  if (length(ep$query_params) > 0L) {
    cli::cli_h3("Query Parameters")
    for (qp_name in names(ep$query_params)) {
      qp <- ep$query_params[[qp_name]]
      qtype <- qp$schema$type %||% "any"
      qdesc <- trimws(gsub("\\s+", " ", qp$description %||% ""))
      if (nchar(qdesc) > 100L) {
        qdesc <- paste0(substr(qdesc, 1L, 97L), "...")
      }
      cli::cli_li("{.arg {qp_name}} ({qtype}): {qdesc}")
    }
  }

  invisible(ep)
}

#' Read the bundled LLM / quick-reference guide for `tator`
#'
#' Returns (and optionally prints) the package's bundled Markdown guide
#' (`inst/llms.txt`), the compact endpoint table (`inst/endpoints-reference.md`),
#' or the bundled agent skill (`inst/skills/tator-r/SKILL.md`). Useful for both
#' human quick-reference in the console and AI coding agents discovering the
#' package at runtime.
#'
#' @param topic Which bundled guide to read: `"llms"` (default, concise usage
#'   guide & recipes), `"endpoints"` (compact Markdown table of all 239
#'   endpoints), or `"skill"` (Agent Skills `SKILL.md`).
#' @param print If `TRUE` (default), prints the guide to stdout via `cat()`.
#'
#' @return Invisibly returns the guide text as a single character string.
#' @export
tator_guide <- function(topic = c("llms", "endpoints", "skill"), print = TRUE) {
  topic <- match.arg(topic)
  rel_path <- switch(
    topic,
    llms = "llms.txt",
    endpoints = "endpoints-reference.md",
    skill = file.path("skills", "tator-r", "SKILL.md")
  )
  path <- system.file(rel_path, package = "tator")
  if (!nzchar(path) || !file.exists(path)) {
    tator_abort(paste0("Bundled guide not found: ", rel_path))
  }
  txt <- paste(readLines(path, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  if (isTRUE(print)) {
    cat(txt, "\n", sep = "")
  }
  invisible(txt)
}

#' Print a tator_api client
#'
#' @param x A `tator_api` object.
#' @param ... Ignored.
#' @return Invisibly returns `x`.
#' @export
print.tator_api <- function(x, ...) {
  st <- x$.state
  auth_status <- if (is_nonempty_string(st$token)) "authenticated (Token)" else "unauthenticated"
  cli::cli_text("{.cls tator_api} <{st$host}>")
  cli::cli_text("  Auth: {auth_status}")
  cli::cli_text("  Schema: v{st$version} ({length(st$endpoints)} operations, {length(st$models_meta)} models)")
  cli::cli_text("  {.emph Use api$operations() or api$help('<op>') to explore endpoints}")
  invisible(x)
}
