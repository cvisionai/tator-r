# Structured error conditions for tator

#' Raise a base tator error
#' @noRd
tator_abort <- function(message, class = NULL, ..., call = rlang::caller_env()) {
  rlang::abort(
    message = message,
    class = c(class, "tator_error"),
    ...,
    call = call
  )
}

#' Raise a validation error (invalid arguments, bad client, missing required fields)
#' @noRd
tator_validation_abort <- function(message, ..., call = rlang::caller_env()) {
  tator_abort(
    message = message,
    class = "tator_validation_error",
    ...,
    call = call
  )
}

#' Raise a structured API HTTP error from an httr2 response or explicit fields
#' @noRd
tator_api_abort <- function(resp = NULL,
                            status = NULL,
                            reason = NULL,
                            body = NULL,
                            headers = NULL,
                            url = NULL,
                            call = rlang::caller_env()) {
  if (!is.null(resp)) {
    status <- status %||% httr2::resp_status(resp)
    reason <- reason %||% httr2::resp_status_desc(resp)
    url <- url %||% resp$url
    headers <- headers %||% as.list(httr2::resp_headers(resp))
    body <- body %||% tryCatch(
      httr2::resp_body_string(resp),
      error = function(e) ""
    )
  }

  detail <- NULL
  if (is_nonempty_string(body)) {
    parsed <- tryCatch(
      jsonlite::fromJSON(body, simplifyVector = FALSE),
      error = function(e) NULL
    )
    if (is.list(parsed)) {
      parts <- character(0L)
      if (is_nonempty_string(parsed$message)) {
        parts <- c(parts, parsed$message)
      }
      if (is_nonempty_string(parsed$details)) {
        parts <- c(parts, parsed$details)
      }
      if (is_nonempty_string(parsed$detail)) {
        parts <- c(parts, parsed$detail)
      }
      if (length(parts) > 0L) {
        detail <- paste(parts, collapse = " - ")
      }
    }
    if (is.null(detail)) {
      detail <- substr(trimws(body), 1L, 500L)
    }
  }

  msg <- c(
    sprintf("Tator API request failed (%s %s)", status %||% "unknown", reason %||% ""),
    if (is_nonempty_string(url)) c("i" = paste0("URL: ", url)),
    if (is_nonempty_string(detail)) c("x" = detail)
  )

  tator_abort(
    message = msg,
    class = "tator_api_error",
    status = status,
    reason = reason,
    response_body = body,
    headers = headers,
    url = url,
    call = call
  )
}
