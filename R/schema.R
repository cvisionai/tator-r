# OpenAPI schema fetching, ETag caching, and parsing

.tator_schema_cache <- new.env(parent = emptyenv())

#' Clear the in-memory OpenAPI schema cache
#'
#' Forces subsequent [get_api()] calls to re-fetch `{host}/schema` instead of
#' sending conditional `If-None-Match` requests against cached schemas.
#'
#' @return Invisibly returns `NULL`.
#' @export
clear_schema_cache <- function() {
  rm(list = ls(envir = .tator_schema_cache, all.names = TRUE), envir = .tator_schema_cache)
  invisible(NULL)
}

#' Safely parse YAML text without 32-bit integer overflow warnings
#' @noRd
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

#' Load and parse a Tator OpenAPI schema from URL or local file
#' @noRd
load_tator_schema <- function(schema_url = NULL,
                              schema_path = NULL,
                              timeout = 30,
                              max_tries = 3L,
                              cache = TRUE) {
  if (!is.null(schema_path)) {
    if (!file.exists(schema_path)) {
      tator_validation_abort(paste0("Schema file not found: ", schema_path))
    }
    raw_yaml <- paste(readLines(schema_path, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
    schema <- read_yaml_safe(raw_yaml)
    return(build_parsed_schema_bundle(schema, etag = NULL, source = schema_path))
  }

  if (!is_nonempty_string(schema_url)) {
    tator_validation_abort("Either `schema_url` or `schema_path` must be provided.")
  }

  cached <- if (isTRUE(cache) && exists(schema_url, envir = .tator_schema_cache, inherits = FALSE)) {
    get(schema_url, envir = .tator_schema_cache, inherits = FALSE)
  } else {
    NULL
  }

  req <- httr2::request(schema_url)
  req <- httr2::req_user_agent(req, tator_user_agent())
  req <- httr2::req_timeout(req, timeout)
  if (max_tries > 1L) {
    req <- httr2::req_retry(req, max_tries = max_tries)
  }
  if (!is.null(cached) && is_nonempty_string(cached$etag)) {
    req <- httr2::req_headers(req, `If-None-Match` = cached$etag)
  }
  req <- httr2::req_error(req, is_error = function(resp) FALSE)

  resp <- httr2::req_perform(req)
  status <- httr2::resp_status(resp)

  if (status == 304L && !is.null(cached)) {
    return(cached)
  }
  if (status >= 400L) {
    tator_api_abort(resp)
  }

  raw_yaml <- httr2::resp_body_string(resp)
  schema <- read_yaml_safe(raw_yaml)
  etag <- httr2::resp_header(resp, "ETag")
  bundle <- build_parsed_schema_bundle(schema, etag = etag, source = schema_url)

  if (isTRUE(cache)) {
    assign(schema_url, bundle, envir = .tator_schema_cache)
  }
  bundle
}

#' Parse schema dict into endpoints, schemas, and model metadata
#' @noRd
build_parsed_schema_bundle <- function(schema, etag = NULL, source = NULL) {
  if (!is.list(schema)) {
    schema <- list()
  }
  schemas <- schema$components$schemas %||% list()
  list(
    schema = schema,
    schemas = schemas,
    endpoints = parse_schema_endpoints(schema),
    models_meta = parse_schema_models(schemas),
    etag = etag,
    source = source,
    version = schema$info$version %||% "unknown"
  )
}

#' Parse OpenAPI paths into normalized endpoint definitions
#' @noRd
parse_schema_endpoints <- function(schema) {
  paths <- schema$paths %||% list()
  http_methods <- c("get", "post", "put", "patch", "delete", "head", "options")
  endpoints <- list()

  for (path in names(paths)) {
    path_item <- paths[[path]]
    if (!is.list(path_item)) {
      next
    }
    path_level_params <- path_item$parameters %||% list()

    for (method in names(path_item)) {
      if (!(tolower(method) %in% http_methods)) {
        next
      }
      op <- path_item[[method]]
      if (!is.list(op) || !is_nonempty_string(op$operationId)) {
        next
      }

      op_id <- op$operationId
      func_name <- pythonify_operation_id(op_id)

      # Extract path parameters in order of appearance in path template
      raw_path_matches <- regmatches(path, gregexpr("\\{([^}]+)\\}", path, perl = TRUE))[[1L]]
      path_params <- if (length(raw_path_matches) > 0L) {
        sub("^\\{(.+)\\}$", "\\1", raw_path_matches, perl = TRUE)
      } else {
        character(0L)
      }

      # Merge path-level and operation-level parameters
      all_params <- c(path_level_params, op$parameters %||% list())
      path_param_docs <- list()
      query_params <- list()
      for (param in all_params) {
        if (!is.list(param) || !is_nonempty_string(param$name)) {
          next
        }
        loc <- param[["in"]] %||% ""
        if (loc == "query") {
          query_params[[param$name]] <- param
        } else if (loc == "path") {
          path_param_docs[[param$name]] <- param
        }
      }

      # Request body metadata (matching tator-py naming convention)
      body_param <- NULL
      body_content_type <- NULL
      body_schema <- NULL
      body_required <- FALSE
      body_description <- NULL

      rb <- op$requestBody
      if (is.list(rb)) {
        body_required <- isTRUE(rb$required)
        body_description <- rb$description %||% NULL
        content <- rb$content %||% list()
        if (length(content) > 0L) {
          body_content_type <- names(content)[[1L]]
          media_spec <- content[[1L]]
          body_schema <- if (is.list(media_spec)) media_spec$schema else NULL
          schema_ref <- if (is.list(body_schema)) body_schema[["$ref"]] else NULL
          if (is_nonempty_string(schema_ref)) {
            ref_name <- sub("^.*/", "", schema_ref)
            body_param <- pythonify_operation_id(ref_name)
          } else {
            body_param <- "body"
          }
        } else {
          body_param <- "body"
          body_content_type <- "application/json"
        }
      }

      endpoints[[func_name]] <- list(
        operation_id = op_id,
        func_name = func_name,
        method = toupper(method),
        path = path,
        path_params = path_params,
        path_param_docs = path_param_docs,
        query_params = query_params,
        body_param = body_param,
        body_content_type = body_content_type,
        body_schema = body_schema,
        body_required = body_required,
        body_description = body_description,
        summary = op$summary %||% "",
        description = op$description %||% "",
        responses = op$responses %||% list()
      )
    }
  }

  endpoints
}

#' Parse components.schemas into model metadata
#' @noRd
parse_schema_models <- function(schemas) {
  models_meta <- list()

  for (name in names(schemas)) {
    schema_def <- schemas[[name]]
    if (!is.list(schema_def)) {
      next
    }
    props <- schema_def$properties %||% list()
    nested_refs <- list()
    defaults <- list()

    for (prop_name in names(props)) {
      prop_def <- props[[prop_name]]
      if (!is.list(prop_def)) {
        next
      }
      ref <- prop_def[["$ref"]]
      if (is_nonempty_string(ref) && startsWith(ref, "#/components/schemas/")) {
        nested_refs[[prop_name]] <- sub("^#/components/schemas/", "", ref)
      }
      items <- prop_def$items
      if (is.list(items) && is_nonempty_string(items[["$ref"]]) &&
          startsWith(items[["$ref"]], "#/components/schemas/")) {
        nested_refs[[prop_name]] <- sub("^#/components/schemas/", "", items[["$ref"]])
      }
      if ("default" %in% names(prop_def)) {
        defaults[prop_name] <- list(prop_def$default)
      }
    }

    models_meta[[name]] <- list(
      name = name,
      properties = names(props) %||% character(0L),
      required = unlist(schema_def$required %||% list(), use.names = FALSE) %||% character(0L),
      nested_refs = nested_refs,
      defaults = defaults,
      additional_properties = schema_def$additionalProperties %||% TRUE,
      description = schema_def$description %||% ""
    )
  }

  models_meta
}
