# Adaptive chunked bulk creation mirroring tator-py's chunked_create()

#' Create Tator objects in adaptive chunks with retry and backoff
#'
#' Breaks a `create_*_list` call into manageable chunks (default: 500),
#' retries transient failures after a backoff wait, and adaptively halves
#' `chunk_size` if a chunk repeatedly fails (mirroring `tator-py`'s
#' `chunked_create()`).
#'
#' @param fun A bound API method (e.g. `api$create_localization_list`) or a
#'   static wrapper (e.g. `tator_create_localization_list`, in which case also
#'   supply `api`).
#' @param project Unique integer identifying a project.
#' @param ... Exactly one argument containing the specs to create — either a
#'   named body argument (e.g. `body = specs`) or a single unnamed spec list /
#'   `data.frame`.
#' @param chunk_size Initial number of specs per request (default: `500L`).
#' @param api Optional `tator_api` client object. Only required when `fun` is a
#'   static `tator_*()` wrapper rather than a bound `api$*` method.
#' @param retry_wait Seconds to sleep before retrying a failed chunk
#'   (default: `5`).
#' @param progress If `TRUE`, displays a `cli` progress bar (default: `TRUE`).
#'
#' @return A list of response objects (one per succeeded chunk). Extract all
#'   created IDs with `unlist(lapply(responses, function(r) r$id))`.
#' @export
#' @examples
#' \dontrun{
#' api <- get_api()
#' specs <- list(
#'   list(
#'     type = 1L, media_id = 10L, version = 1L, frame = 0L,
#'     x = 0.1, y = 0.2, width = 0.3, height = 0.4
#'   )
#' )
#' responses <- chunked_create(
#'   api$create_localization_list,
#'   project = 1,
#'   body = specs,
#'   chunk_size = 500
#' )
#' created_ids <- unlist(lapply(responses, `[[`, "id"))
#' }
chunked_create <- function(fun,
                           project,
                           ...,
                           chunk_size = 500L,
                           api = NULL,
                           retry_wait = 5,
                           progress = TRUE) {
  if (!is.function(fun)) {
    tator_validation_abort("`fun` must be a function (e.g. `api$create_localization_list`).")
  }
  dots <- list(...)
  if (length(dots) != 1L) {
    tator_validation_abort(
      "`chunked_create()` expects exactly one spec argument in `...` (e.g. `body = specs`)."
    )
  }

  spec_key <- names(dots)
  has_name <- !is.null(spec_key) && nzchar(spec_key[[1L]])
  spec <- dots[[1L]]

  if (is.data.frame(spec)) {
    spec <- dataframe_to_row_list(spec)
  }
  if (!is.list(spec)) {
    tator_validation_abort("Specs passed to `chunked_create()` must be a list or data frame.")
  }

  chunk_size <- as.integer(chunk_size)
  if (is.na(chunk_size) || chunk_size <= 0L) {
    tator_validation_abort("`chunk_size` must be a positive integer.")
  }

  n_total <- length(spec)
  if (n_total == 0L) {
    return(list())
  }

  invoke_chunk <- function(chunk) {
    call_args <- if (!is.null(api)) {
      list(api = api, project = project)
    } else {
      list(project = project)
    }
    if (has_name) {
      call_args[[spec_key[[1L]]]] <- chunk
    } else {
      call_args[[length(call_args) + 1L]] <- chunk
    }
    rlang::exec(fun, !!!call_args)
  }

  pb_id <- NULL
  if (isTRUE(progress)) {
    pb_id <- cli::cli_progress_bar("Creating objects", total = n_total)
  }
  on.exit(if (!is.null(pb_id)) cli::cli_progress_done(id = pb_id), add = TRUE)

  responses <- list()
  remaining <- spec

  while (chunk_size > 0L && length(remaining) > 0L) {
    n_created <- 0L
    chunk_failed <- FALSE

    starts <- seq.int(1L, length(remaining), by = chunk_size)
    for (idx in starts) {
      end_idx <- min(idx + chunk_size - 1L, length(remaining))
      chunk <- remaining[idx:end_idx]

      res <- tryCatch(
        invoke_chunk(chunk),
        error = function(e1) {
          if (retry_wait > 0) {
            Sys.sleep(retry_wait)
          }
          tryCatch(
            invoke_chunk(chunk),
            error = function(e2) {
              structure(list(error = e2), class = "tator_chunk_failure")
            }
          )
        }
      )

      if (inherits(res, "tator_chunk_failure")) {
        chunk_size <- as.integer(floor(chunk_size / 2L))
        cli::cli_warn(
          sprintf(
            "Chunk failed (%s); halving `chunk_size` to %d.",
            conditionMessage(res$error),
            chunk_size
          )
        )
        chunk_failed <- TRUE
        break
      }

      responses[[length(responses) + 1L]] <- res
      created_in_chunk <- if (is.list(res) && !is.null(res$id)) {
        length(res$id)
      } else {
        length(chunk)
      }
      n_created <- n_created + created_in_chunk
      if (!is.null(pb_id)) {
        cli::cli_progress_update(inc = created_in_chunk, id = pb_id)
      }
    }

    if (n_created >= length(remaining)) {
      remaining <- list()
    } else if (n_created > 0L) {
      remaining <- remaining[(n_created + 1L):length(remaining)]
    }

    if (!chunk_failed && length(remaining) == 0L) {
      break
    }
  }

  if (length(remaining) > 0L) {
    tator_abort(
      sprintf("Was not able to create %d of %d objects.", length(remaining), n_total)
    )
  }

  responses
}
