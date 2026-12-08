# Ergonomic attribute filter & encoded_search builders for Tator queries

#' Build Tator attribute filter query parameters from R expressions
#'
#' Translates readable R filter expressions (or named equality pairs) into the
#' `attribute`, `attribute_lt`, `attribute_lte`, `attribute_gt`,
#' `attribute_gte`, `attribute_contains`, `attribute_distance`, and
#' `attribute_null` query parameters expected by Tator list endpoints.
#'
#' Pass the result directly to any list endpoint via `filter = tator_filter(...)`
#' (supported by `api$get_*()`, `tator_get_*()`, [paginate_all()], and
#' [stream_jsonl()]).
#'
#' Supported expressions:
#' - Equality: `species == "Cod"` or named shorthand `species = "Cod"`
#' - Comparisons: `confidence >= 0.8`, `count < 10`, `depth > 50`, `score <= 1`
#' - Substring match: `contains(notes, "juvenile")` or `grepl("juvenile", notes)`
#' - Null checks: `is.na(reviewer)` (is null) or `!is.na(reviewer)` (not null)
#' - Geoposition distance: `distance(pos, 10, 42.3, -71.0)` (km, lat, lon)
#' - Backticked attribute names with spaces: `` `Common Name` == "Atlantic Cod" ``
#'
#' @param ... Filter expressions or named equality pairs.
#' @param related If `TRUE`, produces `related_attribute*` query parameters
#'   instead of `attribute*` (default: `FALSE`).
#'
#' @return A `tator_filter` named list of character vectors suitable for
#'   passing via `filter = ...` to Tator API list functions.
#' @export
#' @examples
#' f <- tator_filter(
#'   species == "Cod",
#'   confidence >= 0.8,
#'   contains(notes, "adult"),
#'   !is.na(reviewer),
#'   distance(position, 25, 42.36, -71.06)
#' )
#' f
tator_filter <- function(..., related = FALSE) {
  quos <- rlang::enquos(...)
  if (length(quos) == 0L) {
    return(structure(list(), class = c("tator_filter", "list")))
  }

  prefix <- if (isTRUE(related)) "related_attribute" else "attribute"
  params <- list()

  add_param <- function(param_key, entry) {
    params[[param_key]] <<- c(params[[param_key]], entry)
  }

  extract_attr_name <- function(expr) {
    if (rlang::is_symbol(expr)) {
      return(rlang::as_string(expr))
    }
    if (is.character(expr) && length(expr) == 1L) {
      return(expr)
    }
    tator_validation_abort(
      sprintf("Expected an attribute name, got: `%s`.", rlang::expr_text(expr))
    )
  }

  eval_val <- function(expr, env) {
    val <- rlang::eval_tidy(expr, env = env)
    if (length(val) != 1L || is.null(val) || is.na(val)) {
      tator_validation_abort(
        sprintf("Filter value for `%s` must be a non-NA scalar.", rlang::expr_text(expr))
      )
    }
    format_query_scalar(val)
  }

  qnames <- names(quos)
  for (i in seq_along(quos)) {
    q <- quos[[i]]
    nm <- if (!is.null(qnames)) qnames[[i]] else ""
    env <- rlang::quo_get_env(q)
    expr <- rlang::quo_get_expr(q)

    # Case 1: Named shorthand e.g. tator_filter(species = "Cod")
    if (nzchar(nm)) {
      val_str <- eval_val(expr, env)
      add_param(prefix, paste0(nm, "::", val_str))
      next
    }

    if (!rlang::is_call(expr)) {
      # Allow merging an existing tator_filter object
      evaluated <- rlang::eval_tidy(q)
      if (inherits(evaluated, "tator_filter")) {
        for (k in names(evaluated)) {
          add_param(k, evaluated[[k]])
        }
        next
      }
      tator_validation_abort(
        sprintf("Unsupported filter expression: `%s`.", rlang::expr_text(expr))
      )
    }

    op <- rlang::call_name(expr)
    args <- rlang::call_args(expr)

    if (op == "==") {
      attr_nm <- extract_attr_name(args[[1L]])
      val_str <- eval_val(args[[2L]], env)
      add_param(prefix, paste0(attr_nm, "::", val_str))
    } else if (op == "<") {
      attr_nm <- extract_attr_name(args[[1L]])
      val_str <- eval_val(args[[2L]], env)
      add_param(paste0(prefix, "_lt"), paste0(attr_nm, "::", val_str))
    } else if (op == "<=") {
      attr_nm <- extract_attr_name(args[[1L]])
      val_str <- eval_val(args[[2L]], env)
      add_param(paste0(prefix, "_lte"), paste0(attr_nm, "::", val_str))
    } else if (op == ">") {
      attr_nm <- extract_attr_name(args[[1L]])
      val_str <- eval_val(args[[2L]], env)
      add_param(paste0(prefix, "_gt"), paste0(attr_nm, "::", val_str))
    } else if (op == ">=") {
      attr_nm <- extract_attr_name(args[[1L]])
      val_str <- eval_val(args[[2L]], env)
      add_param(paste0(prefix, "_gte"), paste0(attr_nm, "::", val_str))
    } else if (op == "contains") {
      if (length(args) != 2L) {
        tator_validation_abort("`contains(attr, pattern)` requires exactly 2 arguments.")
      }
      attr_nm <- extract_attr_name(args[[1L]])
      val_str <- eval_val(args[[2L]], env)
      add_param(paste0(prefix, "_contains"), paste0(attr_nm, "::", val_str))
    } else if (op == "grepl") {
      if (length(args) < 2L) {
        tator_validation_abort("`grepl(pattern, attr)` requires at least 2 arguments.")
      }
      val_str <- eval_val(args[[1L]], env)
      attr_nm <- extract_attr_name(args[[2L]])
      add_param(paste0(prefix, "_contains"), paste0(attr_nm, "::", val_str))
    } else if (op == "is.na") {
      if (length(args) != 1L) {
        tator_validation_abort("`is.na(attr)` requires 1 argument.")
      }
      attr_nm <- extract_attr_name(args[[1L]])
      add_param(paste0(prefix, "_null"), paste0(attr_nm, "::true"))
    } else if (op == "!" && length(args) == 1L && rlang::is_call(args[[1L]], "is.na")) {
      inner_args <- rlang::call_args(args[[1L]])
      attr_nm <- extract_attr_name(inner_args[[1L]])
      add_param(paste0(prefix, "_null"), paste0(attr_nm, "::false"))
    } else if (op == "distance") {
      if (length(args) != 4L) {
        tator_validation_abort("`distance(attr, distance_km, lat, lon)` requires 4 arguments.")
      }
      attr_nm <- extract_attr_name(args[[1L]])
      dist_km <- eval_val(args[[2L]], env)
      lat <- eval_val(args[[3L]], env)
      lon <- eval_val(args[[4L]], env)
      add_param(
        paste0(prefix, "_distance"),
        paste(attr_nm, dist_km, lat, lon, sep = "::")
      )
    } else {
      tator_validation_abort(
        sprintf(
          "Unsupported filter operator `%s` in `%s`. Supported: ==, <, <=, >, >=, contains(), grepl(), is.na(), !is.na(), distance().",
          op %||% "unknown",
          rlang::expr_text(expr)
        )
      )
    }
  }

  structure(params, class = c("tator_filter", "list"))
}

#' Build a geoposition distance filter for Tator queries
#'
#' Formats Tator's `attribute_distance` (`attr::distance_km::lat::lon`) query
#' parameter.
#'
#' @param attr Character name of the `geopos` attribute.
#' @param distance_km Search radius in kilometers.
#' @param lat Target latitude in degrees (`-90` to `90`).
#' @param lon Target longitude in degrees (`-180` to `180`).
#' @param related If `TRUE`, returns `related_attribute_distance` instead of
#'   `attribute_distance`.
#'
#' @return A `tator_filter` object.
#' @export
tator_distance_filter <- function(attr, distance_km, lat, lon, related = FALSE) {
  if (!is_nonempty_string(attr)) {
    tator_validation_abort("`attr` must be a non-empty string.")
  }
  key <- if (isTRUE(related)) "related_attribute_distance" else "attribute_distance"
  val <- paste(
    attr,
    format_query_scalar(distance_km),
    format_query_scalar(lat),
    format_query_scalar(lon),
    sep = "::"
  )
  out <- list()
  out[[key]] <- val
  structure(out, class = c("tator_filter", "list"))
}

#' Base64-encode a complex Tator AttributeOperationSpec for `encoded_search`
#'
#' Serializes a nested boolean filter list (`AttributeOperationSpec` /
#' `AttributeCombinatorSpec`) to JSON and base64-encodes it for use with Tator's
#' `encoded_search` or `encoded_related_search` query parameter.
#'
#' @param spec A named list matching Tator's `AttributeOperationSpec` schema
#'   (e.g. `list(method = "OR", operations = list(...))`).
#' @return A single-line base64 string.
#' @export
#' @examples
#' spec <- list(
#'   method = "OR",
#'   operations = list(
#'     list(attribute = "species", operation = "icontains", value = "Cod"),
#'     list(attribute = "species", operation = "icontains", value = "Haddock")
#'   )
#' )
#' encoded <- tator_encode_search(spec)
tator_encode_search <- function(spec) {
  if (!is.list(spec) || length(spec) == 0L) {
    tator_validation_abort("`spec` must be a non-empty list matching `AttributeOperationSpec`.")
  }
  json_txt <- as.character(jsonlite::toJSON(
    as_plain_list(spec),
    auto_unbox = TRUE,
    null = "null",
    digits = NA
  ))
  gsub("[\r\n]+", "", jsonlite::base64_enc(charToRaw(json_txt)))
}

#' Print a tator_filter
#'
#' @param x A `tator_filter` object.
#' @param ... Ignored.
#' @return Invisibly returns `x`.
#' @export
print.tator_filter <- function(x, ...) {
  cli::cli_text("{.cls tator_filter} ({length(x)} query param{?s})")
  for (nm in names(x)) {
    cli::cli_text("  {.field {nm}}: {paste(x[[nm]], collapse = ', ')}")
  }
  invisible(x)
}
