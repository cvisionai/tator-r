# Schema-aware JSON request encoding and multi-format response decoding

#' Resolve a $ref schema pointer against components.schemas
#' @noRd
resolve_schema_ref <- function(schema_def, schemas) {
  if (!is.list(schema_def)) {
    return(list(schema = NULL, name = NULL))
  }
  ref <- schema_def[["$ref"]]
  if (is_nonempty_string(ref) && startsWith(ref, "#/components/schemas/")) {
    ref_name <- sub("^#/components/schemas/", "", ref)
    target <- schemas[[ref_name]]
    return(list(schema = target, name = ref_name))
  }
  list(schema = schema_def, name = NULL)
}

#' Convert a data.frame to a list of row lists (preserving named columns)
#' @noRd
dataframe_to_row_list <- function(df) {
  n <- nrow(df)
  if (n == 0L) {
    return(list())
  }
  cols <- names(df)
  lapply(seq_len(n), function(i) {
    row <- lapply(cols, function(col) {
      val <- df[[col]][[i]]
      if (is.factor(val)) {
        val <- as.character(val)
      }
      if (length(val) == 1L && is.atomic(val) && is.na(val)) {
        return(NULL)
      }
      val
    })
    names(row) <- cols
    row
  })
}

#' Pick the best matching subschema from oneOf / anyOf for encoding a request value
#' @noRd
pick_union_schema_for_value <- function(options, value, schemas) {
  if (!is.list(options) || length(options) == 0L) {
    return(NULL)
  }
  is_arr_val <- is.data.frame(value) ||
    (is.list(value) && !is_named_list(value)) ||
    (is.atomic(value) && length(value) > 1L)
  is_obj_val <- is_named_list(value)

  # First pass: match object required fields if value is a named list
  if (is_obj_val) {
    val_keys <- names(value)
    for (opt in options) {
      resolved <- resolve_schema_ref(opt, schemas)$schema
      if (!is.list(resolved)) {
        next
      }
      req_keys <- unlist(resolved$required %||% list(), use.names = FALSE)
      if (length(req_keys) > 0L && all(req_keys %in% val_keys)) {
        return(resolved)
      }
    }
  }

  # Second pass: match broad JSON type
  for (opt in options) {
    resolved <- resolve_schema_ref(opt, schemas)$schema
    if (!is.list(resolved)) {
      next
    }
    stype <- resolved$type %||% ""
    if (is_arr_val && stype == "array") {
      return(resolved)
    }
    if (is_obj_val && (stype == "object" || !is.null(resolved$properties))) {
      return(resolved)
    }
    if (!is.list(value) && length(value) == 1L) {
      if (is.character(value) && stype == "string") return(resolved)
      if (is.logical(value) && stype == "boolean") return(resolved)
      if (is.numeric(value) && stype %in% c("integer", "number")) return(resolved)
    }
  }

  resolve_schema_ref(options[[1L]], schemas)$schema
}

#' Prepare an R object for schema-aware JSON serialization
#'
#' Fixes R's length-1 vector vs JSON array ambiguity and empty `{}` vs `[]`
#' ambiguity using the OpenAPI schema.
#' @noRd
prepare_json_body <- function(value, schema_def = NULL, schemas = list()) {
  if (is.null(value)) {
    return(NULL)
  }

  # Strip tator S3 classes without discarding contents
  if (inherits(value, "tator_object") || inherits(value, "tator_list")) {
    value <- as_plain_list(value)
  }

  resolved <- resolve_schema_ref(schema_def, schemas)$schema

  # Handle oneOf / anyOf unions
  if (is.list(resolved) && (!is.null(resolved$oneOf) || !is.null(resolved$anyOf))) {
    union_opts <- resolved$oneOf %||% resolved$anyOf
    resolved <- pick_union_schema_for_value(union_opts, value, schemas)
  }

  # Handle schema-declared arrays
  if (is.list(resolved) && identical(resolved$type, "array")) {
    item_schema <- resolved$items
    if (is.data.frame(value)) {
      rows <- dataframe_to_row_list(value)
      prepared <- lapply(rows, prepare_json_body, schema_def = item_schema, schemas = schemas)
      return(I(prepared))
    }
    if (is.list(value)) {
      # A single named list passed where an array of objects is expected?
      # Keep explicit list-of-objects semantics: if unnamed (or empty), recurse items.
      if (is_named_list(value)) {
        # Treat single object as 1-element array only if item schema is an object
        item_resolved <- resolve_schema_ref(item_schema, schemas)$schema
        if (is.list(item_resolved) &&
            (identical(item_resolved$type, "object") || !is.null(item_resolved$properties))) {
          single <- prepare_json_body(value, schema_def = item_schema, schemas = schemas)
          return(I(list(single)))
        }
      }
      prepared <- lapply(unname(value), prepare_json_body, schema_def = item_schema, schemas = schemas)
      return(I(prepared))
    }
    # Atomic vector (including length-0 and length-1!) -> always JSON array
    if (length(value) == 0L) {
      return(list())
    }
    return(I(as.vector(value)))
  }

  # Handle schema-declared objects
  if (is.list(resolved) && (identical(resolved$type, "object") || !is.null(resolved$properties))) {
    if (is.list(value) && !is.data.frame(value)) {
      if (length(value) == 0L) {
        return(empty_named_list())
      }
      props <- resolved$properties %||% list()
      addl <- if (is.list(resolved$additionalProperties)) resolved$additionalProperties else NULL
      nms <- names(value)
      out <- lapply(seq_along(value), function(i) {
        key <- if (!is.null(nms)) nms[[i]] else ""
        prop_schema <- if (nzchar(key) && key %in% names(props)) {
          props[[key]]
        } else {
          addl
        }
        prepare_json_body(value[[i]], schema_def = prop_schema, schemas = schemas)
      })
      names(out) <- nms
      return(out)
    }
  }

  # Untyped fallback (no schema or primitive schema)
  if (is.data.frame(value)) {
    return(I(dataframe_to_row_list(value)))
  }
  if (is.list(value)) {
    if (length(value) == 0L) {
      return(value)
    }
    nms <- names(value)
    out <- lapply(value, prepare_json_body, schema_def = NULL, schemas = schemas)
    names(out) <- nms
    return(out)
  }

  value
}

#' Encode a request body into a JSON string with full numeric precision
#' @noRd
encode_json_body <- function(value, schema_def = NULL, schemas = list()) {
  prepared <- prepare_json_body(value, schema_def = schema_def, schemas = schemas)
  as.character(jsonlite::toJSON(
    prepared,
    auto_unbox = TRUE,
    null = "null",
    na = "null",
    digits = NA
  ))
}

#' Prepare query parameters for httr2::req_url_query
#'
#' Drops NULL values, lowercases logicals, formats numbers without scientific
#' notation, and comma-joins vector/list parameters (matching tator-py).
#' @noRd
prepare_query_params <- function(params) {
  if (length(params) == 0L) {
    return(list())
  }
  out <- list()
  for (nm in names(params)) {
    val <- params[[nm]]
    if (is.null(val)) {
      next
    }
    if (is.list(val)) {
      flat <- unlist(val, use.names = FALSE)
      if (length(flat) == 0L) {
        next
      }
      out[[nm]] <- paste(vapply(flat, format_query_scalar, character(1L)), collapse = ",")
    } else if (length(val) > 1L) {
      out[[nm]] <- paste(vapply(val, format_query_scalar, character(1L)), collapse = ",")
    } else if (length(val) == 1L) {
      if (is.na(val)) {
        next
      }
      out[[nm]] <- format_query_scalar(val)
    }
  }
  out
}

#' Resolve the matching model name from a oneOf list against a decoded JSON object
#' @noRd
resolve_oneof_model <- function(oneof_list, obj, schemas) {
  if (!is.list(obj) || !is_named_list(obj)) {
    return(NULL)
  }
  obj_keys <- names(obj)
  for (opt in oneof_list) {
    ref <- if (is.list(opt)) opt[["$ref"]] else NULL
    if (!is_nonempty_string(ref)) {
      next
    }
    cls_name <- sub("^.*/", "", ref)
    schema_def <- schemas[[cls_name]]
    req_keys <- unlist(schema_def$required %||% list(), use.names = FALSE)
    if (length(req_keys) > 0L && all(req_keys %in% obj_keys)) {
      return(cls_name)
    }
  }
  # Fallback to first ref
  for (opt in oneof_list) {
    ref <- if (is.list(opt)) opt[["$ref"]] else NULL
    if (is_nonempty_string(ref)) {
      return(sub("^.*/", "", ref))
    }
  }
  NULL
}

#' Check if an unnamed list is a homogeneous vector of non-NULL atomic scalars
#' @noRd
can_simplify_scalar_array <- function(lst) {
  if (length(lst) == 0L) {
    return(FALSE)
  }
  types <- character(length(lst))
  for (i in seq_along(lst)) {
    el <- lst[[i]]
    if (is.null(el) || is.list(el) || length(el) != 1L || !is.atomic(el)) {
      return(FALSE)
    }
    types[[i]] <- typeof(el)
  }
  if (all(types %in% c("integer", "double"))) {
    return(TRUE)
  }
  length(unique(types)) == 1L
}

#' Recursively wrap decoded JSON values into idiomatic R tator_object / tator_list
#' @noRd
wrap_json_value <- function(value,
                            schema_def = NULL,
                            schemas = list(),
                            models_meta = list()) {
  if (is.null(value)) {
    return(NULL)
  }
  if (!is.list(value)) {
    return(value)
  }

  resolved_info <- resolve_schema_ref(schema_def, schemas)
  resolved <- resolved_info$schema
  model_name <- resolved_info$name

  # Handle oneOf response schemas
  if (is.list(resolved) && !is.null(resolved$oneOf) && is_named_list(value)) {
    oneof_name <- resolve_oneof_model(resolved$oneOf, value, schemas)
    if (is_nonempty_string(oneof_name)) {
      model_name <- oneof_name
      resolved <- schemas[[oneof_name]]
    }
  }

  # Named list -> JSON object -> tator_object
  if (is_named_list(value)) {
    props <- if (is.list(resolved)) resolved$properties %||% list() else list()
    meta <- if (is_nonempty_string(model_name)) models_meta[[model_name]] else NULL
    nms <- names(value)
    out <- lapply(seq_along(value), function(i) {
      key <- nms[[i]]
      prop_schema <- if (key %in% names(props)) props[[key]] else NULL
      wrap_json_value(
        value[[i]],
        schema_def = prop_schema,
        schemas = schemas,
        models_meta = models_meta
      )
    })
    names(out) <- nms
    return(new_tator_object(out, model = model_name, defaults = meta$defaults))
  }

  # Unnamed list -> JSON array
  item_schema <- if (is.list(resolved)) resolved$items else NULL
  item_info <- resolve_schema_ref(item_schema, schemas)

  if (length(value) == 0L) {
    if (is_nonempty_string(item_info$name) ||
        (is.list(item_info$schema) && identical(item_info$schema$type, "object"))) {
      return(new_tator_list(list(), item_model = item_info$name))
    }
    return(list())
  }

  # Simplify homogeneous primitive arrays (e.g. id = [1, 2, 3], resolution = [1080, 1920])
  if (can_simplify_scalar_array(value)) {
    return(unlist(value, use.names = FALSE))
  }

  # Array of objects or heterogeneous arrays
  wrapped <- lapply(
    value,
    wrap_json_value,
    schema_def = item_schema,
    schemas = schemas,
    models_meta = models_meta
  )

  # Tag as tator_list if items are objects / schema-typed models
  has_objects <- any(vapply(wrapped, inherits, logical(1L), "tator_object"))
  if (has_objects || is_nonempty_string(item_info$name)) {
    return(new_tator_list(wrapped, item_model = item_info$name))
  }
  wrapped
}

#' Parse a multipart/mixed binary HTTP response into a list of parts
#' @noRd
parse_multipart_mixed <- function(raw_bytes, content_type) {
  boundary_match <- regmatches(
    content_type,
    regexpr('boundary=("?)([^";\\s]+)\\1', content_type, perl = TRUE)
  )
  if (length(boundary_match) == 0L || !nzchar(boundary_match)) {
    return(list(list(headers = list(), body = raw_bytes)))
  }
  boundary <- sub('^boundary="?([^"]+)"?$', "\\1", boundary_match, perl = TRUE)
  delim <- charToRaw(paste0("--", boundary))
  delim_len <- length(delim)
  n <- length(raw_bytes)
  if (n < delim_len) {
    return(list())
  }

  # Find all boundary byte offsets
  starts <- integer(0L)
  first_byte <- delim[[1L]]
  candidates <- which(raw_bytes == first_byte)
  for (pos in candidates) {
    if (pos + delim_len - 1L <= n &&
        identical(raw_bytes[pos:(pos + delim_len - 1L)], delim)) {
      starts <- c(starts, pos)
    }
  }

  if (length(starts) < 2L) {
    return(list())
  }

  crlf2 <- charToRaw("\r\n\r\n")
  parts <- list()
  for (i in seq_len(length(starts) - 1L)) {
    p_start <- starts[[i]] + delim_len
    p_end <- starts[[i + 1L]] - 1L
    if (p_start > p_end) {
      next
    }
    chunk <- raw_bytes[p_start:p_end]
    # Trim leading CRLF
    if (length(chunk) >= 2L && identical(chunk[1:2], charToRaw("\r\n"))) {
      chunk <- chunk[-(1:2)]
    }
    # Trim trailing CRLF
    if (length(chunk) >= 2L &&
        identical(chunk[(length(chunk) - 1L):length(chunk)], charToRaw("\r\n"))) {
      chunk <- chunk[seq_len(length(chunk) - 2L)]
    }
    if (length(chunk) == 0L) {
      next
    }

    # Split headers from body on \r\n\r\n
    sep_pos <- NA_integer_
    if (length(chunk) >= 4L) {
      cands <- which(chunk == crlf2[[1L]])
      for (pos in cands) {
        if (pos + 3L <= length(chunk) && identical(chunk[pos:(pos + 3L)], crlf2)) {
          sep_pos <- pos
          break
        }
      }
    }

    if (!is.na(sep_pos)) {
      header_raw <- chunk[seq_len(sep_pos - 1L)]
      body_raw <- if (sep_pos + 4L <= length(chunk)) {
        chunk[(sep_pos + 4L):length(chunk)]
      } else {
        raw(0L)
      }
      header_lines <- strsplit(rawToChar(header_raw), "\r\n", fixed = TRUE)[[1L]]
      hdrs <- list()
      for (line in header_lines) {
        if (grepl(":", line, fixed = TRUE)) {
          kv <- strsplit(line, ":\\s*", perl = TRUE)[[1L]]
          hdrs[[tolower(trimws(kv[[1L]]))]] <- paste(kv[-1L], collapse = ":")
        }
      }
      parts[[length(parts) + 1L]] <- list(headers = hdrs, body = body_raw)
    } else {
      parts[[length(parts) + 1L]] <- list(headers = list(), body = chunk)
    }
  }

  parts
}

#' Decode an httr2 response according to content-type and OpenAPI response schema
#' @noRd
decode_response <- function(resp,
                            endpoint,
                            schemas,
                            models_meta,
                            is_streaming = FALSE,
                            out_path = NULL) {
  status_str <- as.character(httr2::resp_status(resp))
  raw_ct <- httr2::resp_header(resp, "content-type") %||% ""
  ct_base <- tolower(trimws(strsplit(raw_ct, ";", fixed = TRUE)[[1L]][1L]))

  # No-content responses (e.g. 204)
  if (!httr2::resp_has_body(resp)) {
    return(NULL)
  }
  raw_body <- httr2::resp_body_raw(resp)
  if (length(raw_body) == 0L) {
    return(NULL)
  }

  # NDJSON / JSONL streaming responses
  if (isTRUE(is_streaming) || ct_base == "application/jsonl" || ct_base == "application/x-ndjson") {
    text <- rawToChar(raw_body)
    lines <- strsplit(text, "\r?\n", perl = TRUE)[[1L]]
    lines <- lines[nzchar(trimws(lines))]
    items <- lapply(lines, function(line) {
      parsed <- jsonlite::fromJSON(line, simplifyVector = FALSE)
      wrap_json_value(parsed, schema_def = NULL, schemas = schemas, models_meta = models_meta)
    })
    return(new_tator_list(items))
  }

  # Image or video binary responses -> save to file and return path (matching tator-py)
  if (startsWith(ct_base, "image/") || startsWith(ct_base, "video/")) {
    subtype <- sub("^[^/]+/", "", ct_base)
    ext <- if (nzchar(subtype) && subtype != "*") paste0(".", subtype) else ""
    dest <- out_path %||% tempfile(pattern = "tator_", fileext = ext)
    writeBin(raw_body, dest)
    return(dest)
  }

  # Multipart/mixed responses (batch graphics / batch rasters)
  if (ct_base == "multipart/mixed") {
    return(parse_multipart_mixed(raw_body, raw_ct))
  }

  # JSON responses
  if (ct_base == "application/json" || grepl("\\+json$", ct_base)) {
    text <- rawToChar(raw_body)
    parsed <- jsonlite::fromJSON(text, simplifyVector = FALSE)
    resp_spec <- endpoint$responses[[status_str]]
    resp_schema <- if (is.list(resp_spec)) {
      resp_spec$content[["application/json"]]$schema
    } else {
      NULL
    }
    return(wrap_json_value(parsed, schema_def = resp_schema, schemas = schemas, models_meta = models_meta))
  }

  # Plain text
  if (startsWith(ct_base, "text/")) {
    return(rawToChar(raw_body))
  }

  # Binary fallback (application/octet-stream, etc.)
  raw_body
}
