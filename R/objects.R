# Lightweight S3 object wrappers for Tator API responses and models

#' Create a tator_object (S3 named list)
#' @noRd
new_tator_object <- function(x = list(), model = NULL, defaults = NULL) {
  if (!is.list(x)) {
    tator_validation_abort("`x` must be a list.")
  }
  cls <- if (is_nonempty_string(model)) {
    c(model, "tator_object", "list")
  } else {
    c("tator_object", "list")
  }
  if (!is.null(defaults) && length(defaults) > 0L) {
    attr(x, "tator_defaults") <- defaults
  }
  structure(x, class = cls)
}

#' Create a tator_list (S3 list of tator_object items)
#' @noRd
new_tator_list <- function(x = list(), item_model = NULL) {
  if (!is.list(x)) {
    tator_validation_abort("`x` must be a list.")
  }
  if (is_nonempty_string(item_model)) {
    attr(x, "tator_item_model") <- item_model
  }
  structure(x, class = c("tator_list", "list"))
}

#' Recursively convert tator objects to plain R lists
#'
#' Strips `tator_object` and `tator_list` classes recursively, returning plain
#' base R lists suitable for raw inspection or serialization.
#'
#' @param x A `tator_object`, `tator_list`, or arbitrary R object.
#' @param ... Ignored.
#' @return A plain R list.
#' @export
as.list.tator_object <- function(x, ...) {
  as_plain_list(x)
}

#' @rdname as.list.tator_object
#' @export
as.list.tator_list <- function(x, ...) {
  as_plain_list(x)
}

#' @noRd
as_plain_list <- function(x) {
  if (inherits(x, "tator_object") || inherits(x, "tator_list")) {
    out <- unclass(x)
    attr(out, "tator_defaults") <- NULL
    attr(out, "tator_item_model") <- NULL
    if (length(out) == 0L) {
      return(out)
    }
    nms <- names(out)
    res <- lapply(out, as_plain_list)
    names(res) <- nms
    return(res)
  }
  if (is.list(x) && !is.data.frame(x)) {
    nms <- names(x)
    res <- lapply(x, as_plain_list)
    names(res) <- nms
    return(res)
  }
  x
}

#' Format a concise one-line summary for a tator_object
#' @noRd
format_tator_summary <- function(x) {
  model_name <- setdiff(class(x), c("tator_object", "list"))
  label <- if (length(model_name) > 0L) model_name[[1L]] else "tator_object"

  highlights <- character(0L)
  for (field in c("id", "name", "project", "type", "frame", "dtype", "message")) {
    val <- x[[field]]
    if (!is.null(val) && is.atomic(val) && length(val) == 1L && !is.na(val)) {
      val_str <- as.character(val)
      if (nchar(val_str) > 40L) {
        val_str <- paste0(substr(val_str, 1L, 37L), "...")
      }
      highlights <- c(highlights, paste0(field, "=", val_str))
      if (length(highlights) >= 3L) {
        break
      }
    }
  }

  if (length(highlights) > 0L) {
    sprintf("<%s: %s>", label, paste(highlights, collapse = ", "))
  } else {
    sprintf("<%s [%d field%s]>", label, length(x), ifelse(length(x) == 1L, "", "s"))
  }
}

#' Print a tator_object
#'
#' @param x A `tator_object`.
#' @param ... Ignored.
#' @return Invisibly returns `x`.
#' @export
print.tator_object <- function(x, ...) {
  model_name <- setdiff(class(x), c("tator_object", "list"))
  label <- if (length(model_name) > 0L) model_name[[1L]] else "tator_object"
  cli::cli_text("{.cls {label}} ({length(x)} field{?s})")

  nms <- names(x)
  if (length(x) > 0L && !is.null(nms)) {
    max_show <- min(length(x), 12L)
    for (i in seq_len(max_show)) {
      nm <- nms[[i]]
      val <- x[[i]]
      preview <- format_field_preview(val)
      cli::cli_text("  ${.field {nm}}: {preview}")
    }
    if (length(x) > max_show) {
      cli::cli_text("  {.emph ... and {length(x) - max_show} more field{?s}}")
    }
  }
  invisible(x)
}

#' @noRd
format_field_preview <- function(val) {
  if (is.null(val)) {
    return("NULL")
  }
  if (inherits(val, "tator_object")) {
    return(format_tator_summary(val))
  }
  if (inherits(val, "tator_list")) {
    item_model <- attr(val, "tator_item_model") %||% "item"
    return(sprintf("<tator_list[%d] of %s>", length(val), item_model))
  }
  if (is.list(val)) {
    if (length(val) == 0L) {
      return(if (is_named_list(val)) "{}" else "[]")
    }
    nms <- names(val)
    if (!is.null(nms) && all(nzchar(nms))) {
      shown <- paste(utils::head(nms, 4L), collapse = ", ")
      suffix <- if (length(nms) > 4L) ", ..." else ""
      return(sprintf("<list(%d): %s%s>", length(val), shown, suffix))
    }
    return(sprintf("<list[%d]>", length(val)))
  }
  if (is.atomic(val)) {
    if (length(val) == 0L) {
      return(paste0(typeof(val), "(0)"))
    }
    if (length(val) == 1L) {
      s <- as.character(val)
      if (is.character(val)) {
        if (nchar(s) > 60L) {
          s <- paste0(substr(s, 1L, 57L), "...")
        }
        return(paste0('"', s, '"'))
      }
      return(s)
    }
    shown <- paste(as.character(utils::head(val, 4L)), collapse = ", ")
    suffix <- if (length(val) > 4L) ", ..." else ""
    return(sprintf("[%s%s] (%d)", shown, suffix, length(val)))
  }
  paste0("<", paste(class(val), collapse = "/"), ">")
}

#' Print a tator_list
#'
#' @param x A `tator_list`.
#' @param ... Ignored.
#' @return Invisibly returns `x`.
#' @export
print.tator_list <- function(x, ...) {
  item_model <- attr(x, "tator_item_model") %||% "object"
  n <- length(x)
  cli::cli_text("{.cls tator_list} [{n} {item_model}{?s}]")
  max_show <- min(n, 5L)
  for (i in seq_len(max_show)) {
    item <- x[[i]]
    if (inherits(item, "tator_object")) {
      cli::cli_text("  [[{i}]] {format_tator_summary(item)}")
    } else {
      cli::cli_text("  [[{i}]] {format_field_preview(item)}")
    }
  }
  if (n > max_show) {
    cli::cli_text("  {.emph ... and {n - max_show} more; use to_dataframe() for tabular view}")
  }
  invisible(x)
}

#' Build lightweight model constructor helpers attached to api$models
#' @noRd
build_model_constructors <- function(models_meta) {
  env <- new.env(parent = emptyenv())
  for (model_name in names(models_meta)) {
    local({
      nm <- model_name
      meta <- models_meta[[nm]]
      known_props <- meta$properties
      allow_extra <- !isFALSE(meta$additional_properties)

      fn <- function(...) {
        fields <- list(...)
        if (length(fields) > 0L) {
          field_names <- names(fields)
          if (is.null(field_names) || any(!nzchar(field_names))) {
            tator_validation_abort(
              sprintf("All arguments to `%s()` must be named.", nm)
            )
          }
          if (!allow_extra && length(known_props) > 0L) {
            unknown <- setdiff(field_names, known_props)
            if (length(unknown) > 0L) {
              tator_validation_abort(
                sprintf(
                  "Unknown field(s) for `%s`: %s",
                  nm,
                  paste(unknown, collapse = ", ")
                )
              )
            }
          }
        }
        new_tator_object(fields, model = nm, defaults = meta$defaults)
      }
      env[[nm]] <- fn
    })
  }
  structure(env, class = "tator_models")
}

#' Print a tator_models registry
#'
#' @param x A `tator_models` environment.
#' @param ... Ignored.
#' @return Invisibly returns `x`.
#' @export
print.tator_models <- function(x, ...) {
  nms <- sort(ls(envir = x))
  cli::cli_text("{.cls tator_models} ({length(nms)} schema models)")
  if (length(nms) > 0L) {
    preview <- paste(utils::head(nms, 8L), collapse = ", ")
    suffix <- if (length(nms) > 8L) ", ..." else ""
    cli::cli_text("  {preview}{suffix}")
  }
  invisible(x)
}
