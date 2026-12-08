# Internal helpers shared across the tator package

#' Convert PascalCase / CamelCase OpenAPI identifiers to snake_case
#'
#' Matches `tator-py`'s `pythonify_operation_id()` identically.
#' @noRd
pythonify_operation_id <- function(op_id) {
  if (!is.character(op_id) || length(op_id) != 1L || is.na(op_id)) {
    return("")
  }
  matches <- regmatches(op_id, gregexpr("[A-Z][a-z0-9]*", op_id, perl = TRUE))[[1L]]
  if (length(matches) > 0L) {
    paste(tolower(matches), collapse = "_")
  } else {
    tolower(op_id)
  }
}

#' Strip trailing slashes from a host URL
#' @noRd
normalize_host <- function(host) {
  sub("/+$", "", trimws(host))
}

#' Create an empty named list (serializes as `{}` in jsonlite)
#' @noRd
empty_named_list <- function() {
  stats::setNames(list(), character(0L))
}

#' Check if x is a non-empty scalar string
#' @noRd
is_nonempty_string <- function(x) {
  is.character(x) && length(x) == 1L && !is.na(x) && nzchar(x)
}

#' Check if x is a named list (all non-empty names)
#' @noRd
is_named_list <- function(x) {
  if (!is.list(x) || is.data.frame(x)) {
    return(FALSE)
  }
  nms <- names(x)
  if (length(x) == 0L) {
    return(!is.null(nms))
  }
  !is.null(nms) && all(nzchar(nms))
}

#' Format a scalar value for URL paths and query parameters
#' @noRd
format_query_scalar <- function(x) {
  if (is.logical(x)) {
    return(ifelse(x, "true", "false"))
  }
  if (is.numeric(x)) {
    return(format(x, scientific = FALSE, trim = TRUE))
  }
  as.character(x)
}

#' Package version string for User-Agent header
#' @noRd
tator_user_agent <- function() {
  ver <- tryCatch(
    as.character(utils::packageVersion("tator")),
    error = function(e) "0.1.0"
  )
  paste0("tator-r/", ver)
}
