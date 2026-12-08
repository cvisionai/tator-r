# Data frame / tibble conversion utilities for Tator objects

#' Convert Tator API objects to a data frame or tibble
#'
#' Converts a `tator_list` (or plain list of `tator_object`/named lists, or a
#' single `tator_object`) into a rectangular `data.frame` or `tibble`. By
#' default, Tator's nested `attributes` map is flattened into top-level columns.
#'
#' @param objects A `tator_list`, a list of `tator_object` / named lists, or a
#'   single `tator_object`.
#' @param flatten_attributes If `TRUE` (default), expands each item's
#'   `attributes` named list into top-level columns.
#' @param attr_prefix Optional character prefix applied to flattened attribute
#'   column names (default: `""`). If `""` and an attribute name collides with
#'   a top-level field (e.g. `name` or `id`), `"attr_"` is automatically
#'   prepended to the colliding attribute column.
#' @param as_tibble If `TRUE` and the `tibble` package is installed, returns a
#'   `tibble`; otherwise returns a base `data.frame`.
#' @param parse_dates If `TRUE` (default), automatically converts ISO-8601
#'   timestamp columns (such as `created_datetime`, `modified_datetime`, and
#'   `datetime` attributes) to `POSIXct` (`UTC`).
#'
#' @return A `tibble` or `data.frame`. Returns a 0-row data frame when
#'   `objects` is empty.
#' @export
#' @examples
#' locs <- list(
#'   list(id = 1L, frame = 10L, x = 0.2, attributes = list(species = "Cod", count = 2L)),
#'   list(id = 2L, frame = 20L, x = 0.5, attributes = list(species = "Shark"))
#' )
#' to_dataframe(locs)
to_dataframe <- function(objects,
                         flatten_attributes = TRUE,
                         attr_prefix = "",
                         as_tibble = requireNamespace("tibble", quietly = TRUE),
                         parse_dates = TRUE) {
  if (is.null(objects) || length(objects) == 0L) {
    empty_df <- data.frame()
    if (isTRUE(as_tibble) && requireNamespace("tibble", quietly = TRUE)) {
      return(tibble::as_tibble(empty_df))
    }
    return(empty_df)
  }

  # Allow passing a single tator_object or single named list
  if (inherits(objects, "tator_object") || is_named_list(objects)) {
    items <- list(objects)
  } else if (is.list(objects)) {
    items <- unclass(objects)
  } else {
    tator_validation_abort("`objects` must be a `tator_list`, `tator_object`, or list of objects.")
  }

  n <- length(items)
  plain_items <- lapply(items, as_plain_list)

  # Collect union of top-level keys preserving order of first appearance
  top_keys <- character(0L)
  attr_keys <- character(0L)
  for (item in plain_items) {
    if (!is.list(item)) {
      next
    }
    nms <- names(item)
    if (!is.null(nms)) {
      new_top <- setdiff(nms, top_keys)
      if (length(new_top) > 0L) {
        top_keys <- c(top_keys, new_top)
      }
      if (isTRUE(flatten_attributes) && is.list(item[["attributes"]])) {
        anms <- names(item[["attributes"]])
        if (!is.null(anms)) {
          new_attr <- setdiff(anms, attr_keys)
          if (length(new_attr) > 0L) {
            attr_keys <- c(attr_keys, new_attr)
          }
        }
      }
    }
  }

  if (isTRUE(flatten_attributes) && "attributes" %in% top_keys) {
    top_keys <- setdiff(top_keys, "attributes")
  }

  cols <- list()

  for (k in top_keys) {
    raw_col <- lapply(plain_items, function(item) {
      if (is.list(item) && k %in% names(item)) item[[k]] else NULL
    })
    cols[[k]] <- simplify_df_column(raw_col, parse_dates = parse_dates)
  }

  if (isTRUE(flatten_attributes) && length(attr_keys) > 0L) {
    for (ak in attr_keys) {
      col_name <- if (nzchar(attr_prefix)) {
        paste0(attr_prefix, ak)
      } else if (ak %in% names(cols)) {
        paste0("attr_", ak)
      } else {
        ak
      }
      # Ensure uniqueness even if attr_<ak> also collided
      while (col_name %in% names(cols)) {
        col_name <- paste0("attr_", col_name)
      }
      raw_col <- lapply(plain_items, function(item) {
        attrs <- if (is.list(item)) item[["attributes"]] else NULL
        if (is.list(attrs) && ak %in% names(attrs)) attrs[[ak]] else NULL
      })
      cols[[col_name]] <- simplify_df_column(raw_col, parse_dates = parse_dates)
    }
  }

  if (length(cols) == 0L) {
    df <- data.frame()
  } else if (isTRUE(as_tibble) && requireNamespace("tibble", quietly = TRUE)) {
    return(tibble::new_tibble(cols, nrow = n))
  } else {
    # Construct base data.frame preserving list-columns cleanly without name mangling
    df <- structure(cols, class = "data.frame", row.names = seq_len(n))
  }

  if (isTRUE(as_tibble) && requireNamespace("tibble", quietly = TRUE)) {
    tibble::as_tibble(df)
  } else {
    df
  }
}

#' Parse an ISO-8601 datetime character vector to POSIXct (UTC) when all non-NA entries match
#' @noRd
maybe_parse_iso_datetime <- function(vec) {
  non_na <- vec[!is.na(vec)]
  if (length(non_na) == 0L) {
    return(vec)
  }
  iso_re <- "^\\d{4}-\\d{2}-\\d{2}[T ]\\d{2}:\\d{2}:\\d{2}(?:\\.\\d+)?(?:Z|[+-]\\d{2}:?\\d{2})?$"
  if (!all(grepl(iso_re, non_na, perl = TRUE))) {
    return(vec)
  }

  # Normalize trailing Z -> +0000 and +HH:MM -> +HHMM for base strptime portability
  norm <- sub("Z$", "+0000", vec, perl = TRUE)
  norm <- sub("([+-]\\d{2}):(\\d{2})$", "\\1\\2", norm, perl = TRUE)
  norm <- sub("T", " ", norm, fixed = TRUE)

  has_tz <- grepl("[+-]\\d{4}$", norm[!is.na(norm)], perl = TRUE)
  parsed <- if (all(has_tz)) {
    suppressWarnings(as.POSIXct(norm, format = "%Y-%m-%d %H:%M:%OS%z", tz = "UTC"))
  } else {
    suppressWarnings(as.POSIXct(norm, format = "%Y-%m-%d %H:%M:%OS", tz = "UTC"))
  }

  if (any(is.na(parsed[!is.na(vec)]))) {
    return(vec)
  }
  parsed
}

#' Simplify a list of per-row values into a typed atomic vector or list-column
#' @noRd
simplify_df_column <- function(values, parse_dates = TRUE) {
  n <- length(values)
  non_null <- Filter(Negate(is.null), values)
  if (length(non_null) == 0L) {
    return(rep(NA, n))
  }

  # Check if every non-NULL value is a scalar atomic
  is_scalar_atomic <- vapply(
    non_null,
    function(v) !is.list(v) && is.atomic(v) && length(v) == 1L,
    logical(1L)
  )
  if (!all(is_scalar_atomic)) {
    return(values)
  }

  types <- unique(vapply(non_null, typeof, character(1L)))

  if (identical(types, "logical")) {
    return(vapply(values, function(v) if (is.null(v)) NA else as.logical(v), logical(1L)))
  }
  if (identical(types, "integer")) {
    return(vapply(values, function(v) if (is.null(v)) NA_integer_ else as.integer(v), integer(1L)))
  }
  if (all(types %in% c("integer", "double"))) {
    return(vapply(values, function(v) if (is.null(v)) NA_real_ else as.double(v), double(1L)))
  }
  if (identical(types, "character")) {
    chr_vec <- vapply(values, function(v) if (is.null(v)) NA_character_ else as.character(v), character(1L))
    if (isTRUE(parse_dates)) {
      return(maybe_parse_iso_datetime(chr_vec))
    }
    return(chr_vec)
  }

  # Mixed scalar types (e.g. string + number in heterogeneous attribute) -> character or list
  values
}

#' Coerce a tator_list to a data.frame
#'
#' @param x A `tator_list`.
#' @param row.names Ignored.
#' @param optional Ignored.
#' @param ... Additional arguments passed to [to_dataframe()].
#' @return A `data.frame`.
#' @export
as.data.frame.tator_list <- function(x, row.names = NULL, optional = FALSE, ...) {
  to_dataframe(x, as_tibble = FALSE, ...)
}

#' Coerce a tator_object to a 1-row data.frame
#'
#' @param x A `tator_object`.
#' @param row.names Ignored.
#' @param optional Ignored.
#' @param ... Additional arguments passed to [to_dataframe()].
#' @return A 1-row `data.frame`.
#' @export
as.data.frame.tator_object <- function(x, row.names = NULL, optional = FALSE, ...) {
  to_dataframe(x, as_tibble = FALSE, ...)
}
