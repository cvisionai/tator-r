# Streaming presigned downloads matching tator-py's _download_file & download_* utilities

#' Stream a remote Tator file (presigned key, URL, or relative path) to disk
#' @noRd
download_file_stream <- function(api,
                                 project,
                                 url,
                                 out_path,
                                 timeout = 300,
                                 max_retries = 10L,
                                 progress = TRUE) {
  assert_tator_api(api)
  if (!is_nonempty_string(url)) {
    tator_validation_abort("Download URL / object key must be a non-empty string.")
  }
  if (!is_nonempty_string(out_path)) {
    tator_validation_abort("`out_path` must be a non-empty file path.")
  }

  state <- api$.state
  send_auth <- FALSE
  target_url <- url

  if (startsWith(url, "/")) {
    target_url <- paste0(state$host, url)
    send_auth <- TRUE
  } else if (grepl("^https?://", url, ignore.case = TRUE)) {
    send_auth <- startsWith(url, state$host)
  } else {
    # Object storage key -> fetch presigned URL
    dl_info <- api$get_download_info(
      project = project,
      download_info_spec = list(keys = list(url))
    )
    target_url <- dl_info[[1L]]$url
  }

  parent_dir <- dirname(out_path)
  if (!dir.exists(parent_dir)) {
    dir.create(parent_dir, recursive = TRUE, showWarnings = FALSE)
  }

  req <- httr2::request(target_url)
  req <- httr2::req_user_agent(req, tator_user_agent())
  req <- httr2::req_timeout(req, timeout)
  if (isTRUE(send_auth) && is_nonempty_string(state$token)) {
    req <- httr2::req_headers_redacted(req, Authorization = paste("Token", state$token))
  }
  if (isTRUE(progress)) {
    req <- httr2::req_progress(req, type = "down")
  }
  req <- httr2::req_error(req, is_error = function(resp) FALSE)

  last_err <- NULL
  for (attempt in seq_len(max_retries)) {
    resp <- tryCatch(
      httr2::req_perform(req, path = out_path),
      error = function(e) e
    )
    if (!inherits(resp, "error") && httr2::resp_status(resp) < 400L) {
      # Real HTTP transfers stream straight to `out_path`; mocked responses keep
      # raw bytes in memory, so flush them if the file was not written by curl.
      if (!file.exists(out_path) && is.raw(resp$body)) {
        writeBin(resp$body, out_path)
      }
      return(invisible(out_path))
    }
    last_err <- if (inherits(resp, "error")) {
      conditionMessage(resp)
    } else {
      sprintf("HTTP %d %s", httr2::resp_status(resp), httr2::resp_status_desc(resp))
    }
    cli::cli_warn(
      sprintf("Download of %s failed (%s); attempt %d/%d", url, last_err, attempt, max_retries)
    )
    if (attempt < max_retries) {
      Sys.sleep(min(attempt * 2, 10))
    }
  }

  tator_abort(sprintf("Failed to download %s after %d attempts: %s", url, max_retries, last_err))
}

#' Find the index of the best matching media definition by resolution and codec/mime
#' @noRd
find_best_media_match <- function(media_list, quality = NULL, codec_or_mime = NULL) {
  if (length(media_list) == 0L) {
    tator_validation_abort("Media list is empty; cannot select a file to download.")
  }
  available <- vapply(
    media_list,
    function(x) as.numeric(x$resolution[[1L]]),
    numeric(1L)
  )
  best_quality <- max(available)
  target <- if (is.null(quality)) best_quality else as.numeric(quality)

  match_idx <- NA_integer_
  best_distance <- Inf

  for (idx in seq_along(available)) {
    if (!is.null(codec_or_mime)) {
      info <- media_list[[idx]]
      # ImageDefinition uses `mime`, VideoDefinition uses `codec`
      if (!is.null(info$mime) && is.null(info$codec)) {
        if (!identical(info$mime, codec_or_mime)) next
      } else if (!is.null(info$codec)) {
        if (!identical(info$codec, codec_or_mime)) next
      }
    }
    dist <- abs(available[[idx]] - target)
    if (dist < best_distance) {
      best_distance <- dist
      match_idx <- idx
    }
  }

  if (is.na(match_idx)) {
    tator_abort("Unable to find a matching media file for the requested quality/codec.")
  }
  match_idx
}

#' Download a media file from Tator
#'
#' Resolves the best matching archival, streaming, image, thumbnail, or
#' thumbnail GIF asset from `media$media_files` (matching `tator-py`'s
#' `download_media()`), obtains a presigned URL if needed, and streams the file
#' directly to `out_path`.
#'
#' @param api A `tator_api` client object created by [get_api()].
#' @param media A `Media` object returned by `api$get_media()` or
#'   `api$get_media_list()`.
#' @param out_path Local destination file path.
#' @param quality Optional target vertical resolution (e.g. `720`). Defaults to
#'   the highest available resolution.
#' @param media_type Optional asset category: one of `NULL` (auto),
#'   `"archival"`, `"streaming"`, `"image"`, `"thumbnail"`, or
#'   `"thumbnail_gif"`.
#' @param codec_or_mime Optional codec (e.g. `"h264"`) for videos or MIME type
#'   (e.g. `"image/jpeg"`) for images when multiple variants share a resolution.
#' @param timeout Request timeout in seconds (default: `300`).
#' @param progress If `TRUE`, shows download progress (default: `TRUE`).
#'
#' @return Invisibly returns `out_path`.
#' @export
download_media <- function(api,
                           media,
                           out_path,
                           quality = NULL,
                           media_type = NULL,
                           codec_or_mime = NULL,
                           timeout = 300,
                           progress = TRUE) {
  assert_tator_api(api)
  valid_types <- c("streaming", "archival", "image", "thumbnail", "thumbnail_gif")
  if (!is.null(media_type) && !(media_type %in% valid_types)) {
    tator_validation_abort(
      sprintf("`media_type` must be NULL or one of: %s.", paste(valid_types, collapse = ", "))
    )
  }

  is_none_or_eq <- function(x, target) is.null(x) || identical(x, target)
  mf <- media$media_files

  if (!is.null(mf)) {
    archival <- mf$archival %||% list()
    streaming <- mf$streaming %||% list()
    image <- mf$image %||% list()
    thumbnail <- mf$thumbnail %||% list()
    thumbnail_gif <- mf$thumbnail_gif %||% list()

    url <- if (is_none_or_eq(media_type, "archival") && length(archival) > 0L) {
      archival[[find_best_media_match(archival, quality, codec_or_mime)]]$path
    } else if (is_none_or_eq(media_type, "streaming") && length(streaming) > 0L) {
      streaming[[find_best_media_match(streaming, quality, codec_or_mime)]]$path
    } else if (is_none_or_eq(media_type, "image") && length(image) > 0L) {
      image[[find_best_media_match(image, quality, codec_or_mime)]]$path
    } else if (identical(media_type, "thumbnail") && length(thumbnail) > 0L) {
      thumbnail[[find_best_media_match(thumbnail, quality)]]$path
    } else if (identical(media_type, "thumbnail_gif") && length(thumbnail_gif) > 0L) {
      thumbnail_gif[[find_best_media_match(thumbnail_gif, quality)]]$path
    } else {
      tator_abort(sprintf("Unable to deduce download file for media id=%s.", media$id %||% "unknown"))
    }
  } else {
    # Legacy fallback prior to media_files
    url <- if (!is.null(media$original)) {
      paste0("/data/raw/", media$original)
    } else if (!is.null(media$file)) {
      paste0("/media/", media$file)
    } else {
      tator_abort(sprintf("Media id=%s has no downloadable file metadata.", media$id %||% "unknown"))
    }
  }

  download_file_stream(
    api = api,
    project = media$project,
    url = url,
    out_path = out_path,
    timeout = timeout,
    progress = progress
  )
}

#' Download an attachment from a Tator media object
#'
#' @param api A `tator_api` client object created by [get_api()].
#' @param media A `Media` object containing `media_files$attachment`.
#' @param out_path Local destination file path.
#' @param index 1-based index of the attachment to download (default: `1L`).
#'   Ignored if `name` is supplied.
#' @param name Optional attachment name to select instead of `index`.
#' @param timeout Request timeout in seconds (default: `300`).
#' @param progress If `TRUE`, shows download progress (default: `TRUE`).
#'
#' @return Invisibly returns `out_path`.
#' @export
download_attachment <- function(api,
                                media,
                                out_path,
                                index = 1L,
                                name = NULL,
                                timeout = 300,
                                progress = TRUE) {
  assert_tator_api(api)
  attachments <- if (!is.null(media$media_files)) media$media_files$attachment else NULL
  if (is.null(attachments) || length(attachments) == 0L) {
    tator_validation_abort(sprintf("Media %s has no attachments.", media$id %||% "unknown"))
  }

  if (!is.null(name)) {
    att_names <- vapply(attachments, function(a) a$name %||% "", character(1L))
    matches <- which(att_names == name)
    if (length(matches) == 0L) {
      tator_validation_abort(
        sprintf("Attachment named `%s` not found on media %s.", name, media$id %||% "unknown")
      )
    }
    target <- attachments[[matches[[1L]]]]
  } else {
    idx <- as.integer(index)
    if (is.na(idx) || idx < 1L || idx > length(attachments)) {
      tator_validation_abort(
        sprintf("Media %s does not have an attachment at 1-based index %s.", media$id %||% "unknown", index)
      )
    }
    target <- attachments[[idx]]
  }

  download_file_stream(
    api = api,
    project = media$project,
    url = target$path,
    out_path = out_path,
    timeout = timeout,
    progress = progress
  )
}

#' Download a temporary file from Tator
#'
#' @param api A `tator_api` client object created by [get_api()].
#' @param temporary_file A `TemporaryFile` object returned by
#'   `api$get_temporary_file()`.
#' @param out_path Local destination file path.
#' @param timeout Request timeout in seconds (default: `300`).
#' @param progress If `TRUE`, shows download progress (default: `TRUE`).
#'
#' @return Invisibly returns `out_path`.
#' @export
download_temporary_file <- function(api,
                                    temporary_file,
                                    out_path,
                                    timeout = 300,
                                    progress = TRUE) {
  assert_tator_api(api)
  url <- temporary_file$path
  if (!is_nonempty_string(url)) {
    tator_validation_abort("`temporary_file$path` must be a non-empty URL or path.")
  }

  download_file_stream(
    api = api,
    project = temporary_file$project,
    url = url,
    out_path = out_path,
    timeout = timeout,
    progress = progress
  )
}
