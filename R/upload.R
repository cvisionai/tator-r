# Presigned S3/Azure multipart uploads matching tator-py's _upload_file & upload_* utilities

#' Compute Tator-compatible MD5 file fingerprint
#'
#' Computes the MD5 hash of the first 100 MB of a file salted with its byte
#' size, matching `tator-py`'s `tator.util.md5sum()` algorithm identically.
#'
#' @param path Path to a local file.
#' @param size Optional file size in bytes (computed from disk if `NULL`).
#' @return A 32-character hexadecimal MD5 string.
#' @export
tator_md5sum <- function(path, size = NULL) {
  if (!is_nonempty_string(path) || !file.exists(path)) {
    tator_validation_abort(paste0("File not found: ", path))
  }
  if (is.null(size) || size <= 0) {
    size <- file.info(path)$size
  }
  if (is.na(size) || size <= 0) {
    tator_abort(paste0("Could not determine non-zero size of file: ", path))
  }

  chunk_limit <- 100L * 1024L * 1024L # 100 MB
  if (size <= chunk_limit) {
    first_md5 <- unname(tools::md5sum(path))
  } else {
    con <- file(path, open = "rb")
    on.exit(close(con), add = TRUE)
    raw_prefix <- readBin(con, what = "raw", n = chunk_limit)
    first_md5 <- md5_raw_bytes(raw_prefix)
  }

  salt_str <- paste0(first_md5, format(size, scientific = FALSE, trim = TRUE))
  md5_raw_bytes(charToRaw(salt_str))
}

#' Hash a raw vector with MD5 using base tools (R 4.1+ compatible)
#' @noRd
md5_raw_bytes <- function(raw_vec) {
  if ("bytes" %in% names(formals(tools::md5sum))) {
    return(unname(tools::md5sum(bytes = raw_vec)))
  }
  tf <- tempfile(pattern = "tator_md5_")
  on.exit(unlink(tf), add = TRUE)
  writeBin(raw_vec, tf)
  unname(tools::md5sum(tf))
}

#' Detect MIME type for Tator media uploads (including video/image edge cases)
#' @noRd
guess_tator_mime <- function(fname) {
  ext <- tolower(tools::file_ext(fname))
  if (ext %in% c("ts", "mts", "m2ts")) {
    return("video/MP2T")
  }
  if (ext == "avif") {
    return("image/avif")
  }
  if (ext == "dng") {
    return("image/dng")
  }
  mime::guess_type(fname, unknown = "application/octet-stream")
}

#' Check if a presigned upload URL uses Azure Blob Storage SAS auth
#' @noRd
is_azure_sas_url <- function(url) {
  parsed <- httr2::url_parse(url)
  "sig" %in% names(parsed$query)
}

#' Upload a local file via Tator presigned single-part or multipart object storage
#'
#' Internal workhorse shared by [upload_media()], [upload_attachment()],
#' [upload_temporary_file()], and [upload_generic_file()].
#'
#' @noRd
upload_file_parts <- function(api,
                              project,
                              path,
                              media_id = NULL,
                              file_id = NULL,
                              filename = NULL,
                              chunk_size = 10L * 1024L * 1024L,
                              timeout = 30,
                              max_workers = 10L,
                              bucket_id = NULL,
                              max_retries = 10L,
                              retry_delay = 10,
                              progress = TRUE) {
  assert_tator_api(api)
  if (!is_nonempty_string(path) || !file.exists(path)) {
    tator_validation_abort(paste0("File not found: ", path))
  }

  file_size <- file.info(path)$size
  if (is.na(file_size) || file_size <= 0) {
    tator_validation_abort(paste0("File is empty or unreadable: ", path))
  }

  chunk_size <- as.numeric(chunk_size)
  if (ceiling(file_size / chunk_size) > 10000) {
    chunk_size <- ceiling(file_size / 9000)
    cli::cli_warn(
      sprintf("Number of chunks exceeds 10,000; increasing `chunk_size` to %.0f bytes.", chunk_size)
    )
  }

  num_chunks <- as.integer(ceiling(file_size / chunk_size))
  upload_args <- list(project = project, num_parts = num_chunks)
  if (!is.null(media_id)) upload_args$media_id <- media_id
  if (!is.null(file_id)) upload_args$file_id <- file_id
  if (!is.null(filename)) upload_args$filename <- filename
  if (!is.null(bucket_id)) upload_args$bucket_id <- bucket_id

  upload_info <- rlang::exec(api$get_upload_info, !!!upload_args)
  urls <- as.character(unlist(upload_info$urls, use.names = FALSE))
  if (length(urls) < num_chunks) {
    tator_abort(
      sprintf("Server returned %d upload URL(s) for %d chunk(s).", length(urls), num_chunks)
    )
  }

  ms_upload <- is_azure_sas_url(urls[[1L]])

  pb_id <- NULL
  if (isTRUE(progress)) {
    pb_id <- cli::cli_progress_bar(
      paste0("Uploading ", basename(path)),
      total = num_chunks
    )
  }
  on.exit(if (!is.null(pb_id)) cli::cli_progress_done(id = pb_id), add = TRUE)

  if (num_chunks == 1L) {
    con <- file(path, open = "rb")
    on.exit(close(con), add = TRUE)
    raw_data <- readBin(con, what = "raw", n = file_size)

    req <- httr2::request(urls[[1L]])
    req <- httr2::req_method(req, "PUT")
    req <- httr2::req_body_raw(req, raw_data, type = "application/octet-stream")
    req <- httr2::req_timeout(req, timeout)
    if (ms_upload) {
      req <- httr2::req_headers(req, `x-ms-blob-type` = "BlockBlob")
    }
    req <- httr2::req_error(req, is_error = function(resp) FALSE)

    succeeded <- FALSE
    last_err <- NULL
    for (attempt in seq_len(max_retries)) {
      resp <- tryCatch(httr2::req_perform(req), error = function(e) e)
      if (!inherits(resp, "error") && httr2::resp_status(resp) < 400L) {
        succeeded <- TRUE
        break
      }
      last_err <- if (inherits(resp, "error")) {
        conditionMessage(resp)
      } else {
        sprintf("HTTP %d: %s", httr2::resp_status(resp), httr2::resp_body_string(resp))
      }
      cli::cli_warn(
        sprintf("Upload of %s failed (%s); attempt %d/%d", path, last_err, attempt, max_retries)
      )
      if (attempt < max_retries && retry_delay > 0) {
        Sys.sleep(retry_delay * (attempt - 1L))
      }
    }
    if (!succeeded) {
      tator_abort(sprintf("Upload of %s failed after %d attempts: %s", path, max_retries, last_err))
    }
    if (!is.null(pb_id)) {
      cli::cli_progress_update(inc = 1L, id = pb_id)
    }
    return(upload_info)
  }

  # Multipart upload in parallel batches of up to max_workers
  con <- file(path, open = "rb")
  on.exit(close(con), add = TRUE)

  parts <- vector("list", num_chunks)
  batch_size <- max(1L, as.integer(max_workers))

  for (batch_start in seq.int(1L, num_chunks, by = batch_size)) {
    batch_end <- min(batch_start + batch_size - 1L, num_chunks)
    batch_indices <- seq.int(batch_start, batch_end)

    # Read chunk payloads for this batch
    chunk_bytes <- lapply(batch_indices, function(idx) {
      readBin(con, what = "raw", n = as.integer(chunk_size))
    })

    # Upload batch in parallel, retrying any individual failed parts
    pending <- seq_along(batch_indices)
    for (attempt in seq_len(max_retries)) {
      reqs <- lapply(pending, function(k) {
        part_idx <- batch_indices[[k]]
        req <- httr2::request(urls[[part_idx]])
        req <- httr2::req_method(req, "PUT")
        req <- httr2::req_body_raw(req, chunk_bytes[[k]], type = "application/octet-stream")
        req <- httr2::req_timeout(req, timeout)
        httr2::req_error(req, is_error = function(resp) FALSE)
      })

      resps <- if (length(reqs) == 1L) {
        list(tryCatch(httr2::req_perform(reqs[[1L]]), error = function(e) e))
      } else {
        httr2::req_perform_parallel(reqs, on_error = "continue", progress = FALSE)
      }

      failed_next <- integer(0L)
      for (pos in seq_along(pending)) {
        k <- pending[[pos]]
        part_idx <- batch_indices[[k]]
        resp <- resps[[pos]]
        ok <- !inherits(resp, "error") && httr2::resp_status(resp) < 400L
        etag <- if (ok) {
          httr2::resp_header(resp, "ETag") %||% if (ms_upload) as.character(part_idx - 1L) else NULL
        } else {
          NULL
        }
        if (ok && is_nonempty_string(etag)) {
          parts[[part_idx]] <- list(ETag = etag, PartNumber = as.integer(part_idx))
          if (!is.null(pb_id)) {
            cli::cli_progress_update(inc = 1L, id = pb_id)
          }
        } else {
          err_msg <- if (inherits(resp, "error")) {
            conditionMessage(resp)
          } else if (!ok) {
            sprintf("HTTP %d", httr2::resp_status(resp))
          } else {
            "Missing ETag header in response"
          }
          cli::cli_warn(
            sprintf(
              "Upload of %s part %d failed (%s); attempt %d/%d",
              path, part_idx, err_msg, attempt, max_retries
            )
          )
          failed_next <- c(failed_next, k)
        }
      }

      if (length(failed_next) == 0L) {
        pending <- integer(0L)
        break
      }
      pending <- failed_next
      if (attempt < max_retries && retry_delay > 0) {
        Sys.sleep(retry_delay * attempt)
      }
    }

    if (length(pending) > 0L) {
      tator_abort(
        sprintf("Upload of %s failed on %d part(s) after %d attempts.", path, length(pending), max_retries)
      )
    }
  }

  # Complete the multipart upload
  completion_spec <- list(
    key = upload_info$key,
    upload_id = upload_info$upload_id,
    parts = parts
  )
  if (!is.null(bucket_id)) {
    completion_spec$bucket_id <- bucket_id
  }

  completed <- FALSE
  last_err <- NULL
  for (attempt in seq_len(max_retries)) {
    res <- tryCatch(
      api$complete_upload(project = project, upload_completion_spec = completion_spec),
      error = function(e) e
    )
    if (!inherits(res, "error")) {
      completed <- TRUE
      break
    }
    last_err <- conditionMessage(res)
    cli::cli_warn(
      sprintf("complete_upload failed (%s); attempt %d/%d", last_err, attempt, max_retries)
    )
    if (attempt < max_retries && retry_delay > 0) {
      Sys.sleep(retry_delay * attempt)
    }
  }

  if (!completed) {
    tator_abort(sprintf("Failed to complete multipart upload for %s: %s", path, last_err))
  }

  upload_info
}

#' Upload a media file (image or video) to Tator
#'
#' Uploads a local media file using presigned object storage URLs and triggers
#' either `transcode` (for videos) or `create_media_list` (for images).
#'
#' @param api A `tator_api` client object created by [get_api()].
#' @param type_id Unique integer identifying a media type.
#' @param path Path to the local media file.
#' @param md5 Optional MD5 fingerprint (computed via [tator_md5sum()] if `NULL`).
#' @param section Optional section name (defaults to `"New Files"` when both
#'   `section` and `section_id` are `NULL`).
#' @param section_id Optional integer section ID (takes precedence over
#'   `section`).
#' @param fname Optional filename to register in Tator (defaults to
#'   `basename(path)`).
#' @param upload_gid Optional upload group UUID.
#' @param upload_uid Optional upload unique UUID.
#' @param chunk_size Upload chunk size in bytes (default: 10 MB).
#' @param attributes Optional named list of media attributes.
#' @param email_spec Optional email notification spec (videos only).
#' @param media_id Optional existing media ID to associate with the upload.
#' @param timeout Per-chunk HTTP timeout in seconds (default: `30`).
#' @param max_workers Maximum concurrent multipart PUT requests (default: `10L`).
#' @param bucket_id Optional bucket ID override.
#' @param progress If `TRUE`, shows a progress bar (default: `TRUE`).
#'
#' @return The decoded API response from `transcode` (video) or
#'   `create_media_list` (image).
#' @export
upload_media <- function(api,
                         type_id,
                         path,
                         md5 = NULL,
                         section = NULL,
                         section_id = NULL,
                         fname = NULL,
                         upload_gid = NULL,
                         upload_uid = NULL,
                         chunk_size = 10L * 1024L * 1024L,
                         attributes = NULL,
                         email_spec = NULL,
                         media_id = NULL,
                         timeout = 30,
                         max_workers = 10L,
                         bucket_id = NULL,
                         progress = TRUE) {
  assert_tator_api(api)
  if (!is_nonempty_string(path) || !file.exists(path)) {
    tator_validation_abort(paste0("File not found: ", path))
  }

  if (is.null(md5)) md5 <- tator_md5sum(path)
  if (is.null(upload_uid)) upload_uid <- uuid::UUIDgenerate(use.time = TRUE)
  if (is.null(upload_gid)) upload_gid <- uuid::UUIDgenerate(use.time = TRUE)
  if (is.null(fname)) fname <- basename(path)
  if (is.null(section) && is.null(section_id)) section <- "New Files"

  mime_type <- guess_tator_mime(fname)
  media_type <- api$get_media_type(id = type_id)
  project_id <- media_type$project

  upload_info <- upload_file_parts(
    api = api,
    project = project_id,
    path = path,
    chunk_size = chunk_size,
    timeout = timeout,
    max_workers = max_workers,
    bucket_id = bucket_id,
    progress = progress
  )

  dl_info <- api$get_download_info(
    project = project_id,
    download_info_spec = list(keys = list(upload_info$key)),
    expiration = 86400L
  )
  url <- dl_info[[1L]]$url

  spec <- list(
    type = type_id,
    uid = upload_uid,
    gid = upload_gid,
    url = url,
    name = fname,
    md5 = md5,
    size = file.info(path)$size
  )
  if (!is.null(section_id)) {
    spec$section_id <- section_id
  } else if (!is.null(section)) {
    spec$section <- section
  }
  if (!is.null(attributes)) spec$attributes <- attributes
  if (!is.null(media_id)) spec$media_id <- media_id

  if (grepl("video", mime_type, ignore.case = TRUE)) {
    if (!is.null(email_spec)) spec$email_spec <- email_spec
    api$transcode(project = project_id, transcode_spec = spec)
  } else {
    api$create_media_list(project = project_id, body = spec)
  }
}

#' Upload a file attachment to an existing media object
#'
#' @param api A `tator_api` client object created by [get_api()].
#' @param media Unique integer identifying the target media object.
#' @param path Path to the local file to attach.
#' @param name Optional filename in Tator (defaults to `basename(path)`).
#' @param chunk_size Upload chunk size in bytes (default: 1 MB).
#' @param timeout Per-chunk HTTP timeout in seconds (default: `30`).
#' @param max_workers Maximum concurrent multipart PUT requests (default: `10L`).
#' @param progress If `TRUE`, shows a progress bar (default: `TRUE`).
#'
#' @return The response from `create_auxiliary_file`.
#' @export
upload_attachment <- function(api,
                              media,
                              path,
                              name = NULL,
                              chunk_size = 1L * 1024L * 1024L,
                              timeout = 30,
                              max_workers = 10L,
                              progress = TRUE) {
  assert_tator_api(api)
  if (!is_nonempty_string(path) || !file.exists(path)) {
    tator_validation_abort(paste0("File not found: ", path))
  }
  if (is.null(name)) name <- basename(path)

  media_obj <- api$get_media(id = media)
  upload_info <- upload_file_parts(
    api = api,
    project = media_obj$project,
    path = path,
    media_id = media,
    filename = name,
    chunk_size = chunk_size,
    timeout = timeout,
    max_workers = max_workers,
    progress = progress
  )

  file_def <- list(
    size = file.info(path)$size,
    path = upload_info$key,
    name = name
  )
  api$create_auxiliary_file(
    id = media,
    role = "attachment",
    auxiliary_file_definition = file_def
  )
}

#' Upload a temporary file to a Tator project
#'
#' @param api A `tator_api` client object created by [get_api()].
#' @param project Unique integer identifying a project.
#' @param path Path to the local file.
#' @param lookup Optional lookup key string (defaults to `name`).
#' @param hours Number of hours before expiration (default: `24L`).
#' @param name Optional file name in Tator (defaults to `basename(path)`).
#' @param chunk_size Upload chunk size in bytes (default: 100 MB).
#' @param timeout Per-chunk HTTP timeout in seconds (default: `30`).
#' @param max_workers Maximum concurrent multipart PUT requests (default: `10L`).
#' @param progress If `TRUE`, shows a progress bar (default: `TRUE`).
#'
#' @return The response from `create_temporary_file`.
#' @export
upload_temporary_file <- function(api,
                                  project,
                                  path,
                                  lookup = NULL,
                                  hours = 24L,
                                  name = NULL,
                                  chunk_size = 100L * 1024L * 1024L,
                                  timeout = 30,
                                  max_workers = 10L,
                                  progress = TRUE) {
  assert_tator_api(api)
  if (!is_nonempty_string(path) || !file.exists(path)) {
    tator_validation_abort(paste0("File not found: ", path))
  }
  if (is.null(name)) name <- basename(path)
  if (is.null(lookup)) lookup <- name

  upload_info <- upload_file_parts(
    api = api,
    project = project,
    path = path,
    chunk_size = chunk_size,
    timeout = timeout,
    max_workers = max_workers,
    progress = progress
  )
  url <- api$get_download_info(
    project = project,
    download_info_spec = list(keys = list(upload_info$key))
  )[[1L]]$url

  api$create_temporary_file(
    project = project,
    temporary_file_spec = list(
      url = url,
      name = name,
      lookup = lookup,
      hours = hours
    )
  )
}

#' Upload a generic File entity to Tator
#'
#' @param api A `tator_api` client object created by [get_api()].
#' @param file_type Unique integer identifying a `FileType`.
#' @param path Path to the local file.
#' @param description Description of the file.
#' @param name Optional file name (defaults to `basename(path)`).
#' @param attributes Optional named list of attributes to attach to the file.
#' @param chunk_size Upload chunk size in bytes (default: 10 MB).
#' @param timeout Per-chunk HTTP timeout in seconds (default: `30`).
#' @param max_workers Maximum concurrent multipart PUT requests (default: `10L`).
#' @param progress If `TRUE`, shows a progress bar (default: `TRUE`).
#'
#' @return The updated `File` object from `get_file`.
#' @export
upload_generic_file <- function(api,
                                file_type,
                                path,
                                description,
                                name = NULL,
                                attributes = NULL,
                                chunk_size = 10L * 1024L * 1024L,
                                timeout = 30,
                                max_workers = 10L,
                                progress = TRUE) {
  assert_tator_api(api)
  if (!is_nonempty_string(path) || !file.exists(path)) {
    tator_validation_abort(paste0("File not found: ", path))
  }
  if (is.null(name)) name <- basename(path)

  project <- api$get_file_type(id = file_type)$project
  file_spec <- list(name = name, type = file_type, description = description)
  if (!is.null(attributes)) {
    file_spec$attributes <- attributes
  }

  created <- api$create_file(project = project, file_spec = file_spec)
  file_id <- created$id

  upload_info <- upload_file_parts(
    api = api,
    project = project,
    path = path,
    file_id = file_id,
    chunk_size = chunk_size,
    timeout = timeout,
    max_workers = max_workers,
    progress = progress
  )

  api$update_file(id = file_id, file_update = list(path = upload_info$key))
  api$get_file(id = file_id)
}
