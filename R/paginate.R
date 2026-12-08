# Cursor-based pagination for get_*_list[_by_id] endpoints

#' Create a cursor paginator for Tator list endpoints
#'
#' Mirrors `tator-py`'s `get_paginator()`. Uses `after` + `start = 0` +
#' `stop = batch_size` cursor pagination to iterate cleanly over large
#' `get_*_list` or `get_*_list_by_id` result sets.
#'
#' @param api A `tator_api` client object created by [get_api()].
#' @param func_name Name of a list endpoint (e.g. `"get_media_list"`,
#'   `"get_localization_list"`, `"get_state_list_by_id"`). Leading `"tator_"`
#'   is stripped automatically if provided.
#' @param batch_size Maximum number of items fetched per page (default: `1000L`).
#'
#' @return A `tator_paginator` object with `$paginate(...)` (returning a page
#'   iterator with `$next_page()`) and `$collect(...)`.
#' @export
#' @examples
#' \dontrun{
#' api <- get_api()
#' pager <- get_paginator(api, "get_media_list", batch_size = 500)
#' iter <- pager$paginate(project = 1)
#' while (!is.null(page <- iter$next_page())) {
#'   message("Fetched ", length(page), " items")
#' }
#' }
get_paginator <- function(api, func_name, batch_size = 1000L) {
  assert_tator_api(api)
  if (!is_nonempty_string(func_name)) {
    tator_validation_abort("`func_name` must be a non-empty string.")
  }
  clean_name <- sub("^tator_", "", func_name)
  if (!grepl("^get_.+_list(_by_id)?$", clean_name, perl = TRUE)) {
    tator_validation_abort(
      sprintf(
        "Cannot paginate `%s`: expected a `get_<entity>_list` or `get_<entity>_list_by_id` operation.",
        func_name
      )
    )
  }

  available <- names(api$.state$endpoints)
  if (!(clean_name %in% available)) {
    close <- agrep(clean_name, available, value = TRUE, max.distance = 0.25)
    hint <- if (length(close) > 0L) {
      c("i" = paste0("Did you mean `", close[[1L]], "`?"))
    }
    tator_validation_abort(
      c(sprintf("`tator_api` has no operation `%s`.", clean_name), hint)
    )
  }

  batch_size <- as.integer(batch_size)
  if (is.na(batch_size) || batch_size <= 0L) {
    tator_validation_abort("`batch_size` must be a positive integer.")
  }

  fn <- api[[clean_name]]

  paginator <- new.env(parent = emptyenv())
  paginator$func_name <- clean_name
  paginator$batch_size <- batch_size

  paginator$paginate <- function(...) {
    shared_args <- list(...)
    state <- new.env(parent = emptyenv())
    state$done <- FALSE
    state$last_id <- NULL
    state$page_num <- 0L
    state$cum_count <- 0L

    iter <- new.env(parent = emptyenv())
    iter$next_page <- function() {
      if (isTRUE(state$done)) {
        return(NULL)
      }
      call_args <- shared_args
      if (!is.null(state$last_id)) {
        call_args$after <- state$last_id
      }
      call_args$start <- 0L
      call_args$stop <- batch_size

      page <- rlang::exec(fn, !!!call_args)
      page_len <- length(page)
      state$page_num <- state$page_num + 1L
      state$cum_count <- state$cum_count + page_len

      if (page_len < batch_size) {
        state$done <- TRUE
      } else {
        # Find last item in page with a non-NULL id
        next_last_id <- NULL
        for (idx in rev(seq_len(page_len))) {
          candidate <- page[[idx]]
          if (is.list(candidate) && !is.null(candidate$id)) {
            next_last_id <- candidate$id
            break
          }
        }
        if (is.null(next_last_id)) {
          tator_abort(
            sprintf("Could not find an object with an `id` in page %d of `%s`.", state$page_num, clean_name)
          )
        }
        state$last_id <- next_last_id
      }

      if (page_len == 0L && state$page_num > 1L) {
        return(NULL)
      }
      page
    }
    iter$status <- function() {
      list(
        page_num = state$page_num,
        cum_count = state$cum_count,
        last_id = state$last_id,
        done = state$done
      )
    }
    structure(iter, class = "tator_page_iterator")
  }

  paginator$collect <- function(..., max_pages = Inf, as_df = FALSE, progress = TRUE) {
    paginate_all(
      api = api,
      func_name = clean_name,
      ...,
      batch_size = batch_size,
      max_pages = max_pages,
      as_df = as_df,
      progress = progress
    )
  }

  structure(paginator, class = "tator_paginator")
}

#' Fetch all pages from a Tator list endpoint
#'
#' Convenience wrapper around [get_paginator()] that collects every page into a
#' single `tator_list` or `data.frame`/`tibble`.
#'
#' @param api A `tator_api` client object created by [get_api()].
#' @param func_name Name of a list endpoint (e.g. `"get_localization_list"`).
#' @param ... Arguments passed to the endpoint (e.g. `project = 1`, `type = 5`).
#' @param batch_size Number of records per page (default: `1000L`).
#' @param max_pages Optional cap on number of pages fetched (default: `Inf`).
#' @param as_df If `TRUE`, converts the combined results with [to_dataframe()]
#'   (default: `FALSE`).
#' @param progress If `TRUE`, reports page progress via `cli` (default: `TRUE`).
#'
#' @return A `tator_list`, or a `data.frame`/`tibble` when `as_df = TRUE`.
#' @export
#' @examples
#' \dontrun{
#' api <- get_api()
#' df <- paginate_all(api, "get_localization_list", project = 1, as_df = TRUE)
#' }
paginate_all <- function(api,
                         func_name,
                         ...,
                         batch_size = 1000L,
                         max_pages = Inf,
                         as_df = FALSE,
                         progress = TRUE) {
  pager <- get_paginator(api, func_name, batch_size = batch_size)
  iter <- pager$paginate(...)

  pages <- list()
  item_model <- NULL
  total <- 0L
  page_idx <- 0L

  while (page_idx < max_pages) {
    page <- iter$next_page()
    if (is.null(page)) {
      break
    }
    page_idx <- page_idx + 1L
    if (is.null(item_model) && inherits(page, "tator_list")) {
      item_model <- attr(page, "tator_item_model")
    }
    if (length(page) > 0L) {
      pages[[length(pages) + 1L]] <- unclass(page)
      total <- total + length(page)
    }
    if (isTRUE(progress)) {
      cli::cli_progress_message(
        sprintf("%s: page %d (%d cumulative results)", pager$func_name, page_idx, total)
      )
    }
    if (length(page) < batch_size) {
      break
    }
  }

  combined <- if (length(pages) == 0L) {
    list()
  } else {
    do.call(c, pages)
  }
  result <- new_tator_list(combined, item_model = item_model)

  if (isTRUE(as_df)) {
    return(to_dataframe(result))
  }
  result
}

#' Print a tator_paginator
#'
#' @param x A `tator_paginator`.
#' @param ... Ignored.
#' @return Invisibly returns `x`.
#' @export
print.tator_paginator <- function(x, ...) {
  cli::cli_text("{.cls tator_paginator} for {.code {x$func_name}} (batch_size = {x$batch_size})")
  invisible(x)
}

#' Stream large list queries as JSON Lines (`format = "jsonl"`)
#'
#' Requests a Tator list endpoint with `format = "jsonl"` and processes
#' newline-delimited JSON objects cleanly—either invoking `callback(batch)` in
#' chunks of `batch_size` (ideal for 100k+ annotations) or collecting all
#' results into a `tator_list` / `data.frame`.
#'
#' @param api A `tator_api` client object created by [get_api()].
#' @param func_name Name of a list endpoint (e.g. `"get_localization_list"` or
#'   `"get_media_list"`). Leading `"tator_"` is stripped automatically.
#' @param ... Arguments passed to the endpoint (e.g. `project = 1`,
#'   `filter = tator_filter(...)`).
#' @param callback Optional function accepting a `tator_list` (or `data.frame`
#'   when `as_df = TRUE`) batch of up to `batch_size` records. When `NULL`,
#'   returns all streamed records combined.
#' @param batch_size Number of streamed records per callback batch (default:
#'   `500L`). Only used when `callback` is supplied.
#' @param as_df If `TRUE`, converts batches (or the final result) with
#'   [to_dataframe()] (default: `FALSE`).
#'
#' @return If `callback` is `NULL`, a `tator_list` (or `data.frame`/`tibble`
#'   when `as_df = TRUE`). If `callback` is provided, invisibly returns the
#'   total number of records processed.
#' @export
#' @examples
#' \dontrun{
#' api <- get_api()
#' df <- stream_jsonl(api, "get_localization_list", project = 1, as_df = TRUE)
#'
#' # Process in memory-bounded batches of 1,000 rows:
#' stream_jsonl(
#'   api,
#'   "get_localization_list",
#'   project = 1,
#'   batch_size = 1000,
#'   as_df = TRUE,
#'   callback = function(batch_df) message("Processed ", nrow(batch_df), " rows")
#' )
#' }
stream_jsonl <- function(api,
                         func_name,
                         ...,
                         callback = NULL,
                         batch_size = 500L,
                         as_df = FALSE) {
  assert_tator_api(api)
  if (!is_nonempty_string(func_name)) {
    tator_validation_abort("`func_name` must be a non-empty string.")
  }
  clean_name <- sub("^tator_", "", func_name)
  if (!is.null(callback) && !is.function(callback)) {
    tator_validation_abort("`callback` must be a function or `NULL`.")
  }
  batch_size <- as.integer(batch_size)
  if (is.na(batch_size) || batch_size <= 0L) {
    tator_validation_abort("`batch_size` must be a positive integer.")
  }

  items <- call_api_operation(
    api,
    clean_name,
    args = list(),
    dots = c(list(...), list(format = "jsonl"))
  )

  if (is.null(items)) {
    items <- new_tator_list(list())
  }

  if (is.null(callback)) {
    if (isTRUE(as_df)) {
      return(to_dataframe(items))
    }
    return(items)
  }

  n <- length(items)
  if (n > 0L) {
    for (idx in seq.int(1L, n, by = batch_size)) {
      end_idx <- min(idx + batch_size - 1L, n)
      batch <- new_tator_list(unclass(items)[idx:end_idx])
      if (isTRUE(as_df)) {
        batch <- to_dataframe(batch)
      }
      callback(batch)
    }
  }
  invisible(n)
}
