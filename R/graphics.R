# Tiled frame and state-graphic unpacking utilities (mirrors tator-py)

#' Unpack a tiled image returned by `get_frame()` or `get_state_graphic()`
#'
#' Tator's `GET /rest/GetFrame/{id}` and `GET /rest/StateGraphic/{id}`
#' endpoints return multiple frames or localization crops stitched into a
#' single tiled image. `get_images()` slices that image into individual tiles,
#' mirroring `tator-py`'s `tator.util.get_images()`.
#'
#' Requires the optional `magick` package (`install.packages("magick")`).
#'
#' @param file_path Path to the image file saved by `api$get_frame()` or
#'   `api$get_state_graphic()`.
#' @param media_or_state A `Media` or `State` object (or plain list with
#'   `localizations` for states, or `media_files` / `width` & `height` for
#'   media).
#' @param num_images Optional integer count of tiles to unwrap (especially
#'   useful when `frames` was passed to `get_frame()`, or `offset`/`length`
#'   was passed to `get_state_graphic()`).
#' @param width Optional tile width in pixels (overrides inference from
#'   `media_or_state`).
#' @param height Optional tile height in pixels (overrides inference from
#'   `media_or_state`).
#' @param output_dir Optional directory path. When provided, writes each tile
#'   as a PNG file (`tile_001.png`, ...) and returns a character vector of file
#'   paths instead of `magick-image` objects.
#'
#' @return A list of `magick-image` objects (or a character vector of PNG file
#'   paths when `output_dir` is supplied).
#' @export
#' @examples
#' \dontrun{
#' api <- get_api()
#' media <- api$get_media(123)
#' strip_path <- api$get_frame(123, frames = c(0, 30, 60))
#' frames <- get_images(strip_path, media, num_images = 3)
#' }
get_images <- function(file_path,
                       media_or_state,
                       num_images = NULL,
                       width = NULL,
                       height = NULL,
                       output_dir = NULL) {
  if (!requireNamespace("magick", quietly = TRUE)) {
    tator_abort(
      "Utility `get_images()` requires the `magick` package: install with `install.packages('magick')`."
    )
  }
  if (!is_nonempty_string(file_path) || !file.exists(file_path)) {
    tator_validation_abort(paste0("Image file not found: ", file_path))
  }
  if (!is.list(media_or_state)) {
    tator_validation_abort("`media_or_state` must be a `Media` or `State` object.")
  }

  img <- magick::image_read(file_path)
  info <- magick::image_info(img)
  img_w <- as.integer(info$width[[1L]])
  img_h <- as.integer(info$height[[1L]])

  is_state <- inherits(media_or_state, "State") ||
    (!is.null(media_or_state$localizations) && is.null(media_or_state$media_files))

  if (is_state) {
    n_locs <- if (!is.null(num_images)) {
      as.integer(num_images)
    } else {
      length(media_or_state$localizations)
    }
    if (is.na(n_locs) || n_locs <= 0L) {
      tator_validation_abort("Cannot determine number of tiles: provide `num_images` or a State with `localizations`.")
    }
    if (is.null(width)) width <- as.integer(floor(img_w / n_locs))
    if (is.null(height)) height <- img_h
  } else {
    streaming_best <- NULL
    mf <- media_or_state$media_files
    if (is.list(mf) && length(mf$streaming) > 0L) {
      for (mdef in mf$streaming) {
        if (is.list(mdef) && length(mdef$resolution) >= 2L) {
          if (is.null(streaming_best) || mdef$resolution[[1L]] > streaming_best$resolution[[1L]]) {
            streaming_best <- mdef
          }
        }
      }
    }
    if (is.null(width)) {
      width <- if (!is.null(streaming_best)) {
        as.integer(streaming_best$resolution[[2L]])
      } else {
        as.integer(media_or_state$width)
      }
    }
    if (is.null(height)) {
      height <- if (!is.null(streaming_best)) {
        as.integer(streaming_best$resolution[[1L]])
      } else {
        as.integer(media_or_state$height)
      }
    }
  }

  width <- as.integer(width)
  height <- as.integer(height)
  if (is.na(width) || width <= 0L || is.na(height) || height <= 0L) {
    tator_validation_abort("Could not infer valid positive tile `width` and `height`.")
  }

  tiles <- list()
  tops <- seq.int(0L, img_h - 1L, by = height)
  lefts <- seq.int(0L, img_w - 1L, by = width)

  for (top in tops) {
    for (left in lefts) {
      if (top + height > img_h || left + width > img_w) {
        next
      }
      geom <- magick::geometry_area(width = width, height = height, x_off = left, y_off = top)
      tiles[[length(tiles) + 1L]] <- magick::image_crop(img, geom)
      if (!is.null(num_images) && length(tiles) >= as.integer(num_images)) {
        break
      }
    }
    if (!is.null(num_images) && length(tiles) >= as.integer(num_images)) {
      break
    }
  }

  if (!is.null(output_dir)) {
    if (!dir.exists(output_dir)) {
      dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
    }
    paths <- character(length(tiles))
    for (i in seq_along(tiles)) {
      out_file <- file.path(output_dir, sprintf("tile_%03d.png", i))
      magick::image_write(tiles[[i]], path = out_file, format = "png")
      paths[[i]] <- out_file
    }
    return(paths)
  }

  tiles
}

#' Retrieve all localization graphic tiles for a State
#'
#' Mirrors `tator-py`'s `full_state_graphic()`. Fetches tiled state graphics in
#' batches of `batch_size` (default `30L`) via `get_state_graphic()` and
#' unpacks each batch with [get_images()].
#'
#' @param api A `tator_api` client object created by [get_api()].
#' @param state_id Unique integer identifying a localization-associated state.
#' @param force_scale Optional `"WxH"` string (e.g. `"128x128"`) to force each
#'   tile dimension prior to stitching.
#' @param batch_size Number of tiles to request per API call (default: `30L`).
#' @param output_dir Optional directory path to save tiles as PNG files instead
#'   of returning `magick-image` objects.
#'
#' @return A list of `magick-image` objects (or character vector of PNG paths
#'   if `output_dir` is provided).
#' @export
#' @examples
#' \dontrun{
#' api <- get_api()
#' tiles <- full_state_graphic(api, state_id = 456, force_scale = "128x128")
#' }
full_state_graphic <- function(api,
                               state_id,
                               force_scale = NULL,
                               batch_size = 30L,
                               output_dir = NULL) {
  assert_tator_api(api)
  batch_size <- as.integer(batch_size)
  if (is.na(batch_size) || batch_size <= 0L) {
    tator_validation_abort("`batch_size` must be a positive integer.")
  }

  state <- api$get_state(id = state_id)
  n_locs <- length(state$localizations)
  if (n_locs == 0L) {
    return(if (is.null(output_dir)) list() else character(0L))
  }

  all_tiles <- list()
  offsets <- seq.int(0L, n_locs - 1L, by = batch_size)

  for (offset in offsets) {
    n_in_batch <- min(batch_size, n_locs - offset)
    call_args <- list(
      id = state_id,
      mode = "tile",
      length = batch_size,
      offset = offset
    )
    if (!is.null(force_scale)) {
      call_args$force_scale <- force_scale
    }
    strip_path <- rlang::exec(api$get_state_graphic, !!!call_args)
    on.exit(unlink(strip_path), add = TRUE)

    batch_tiles <- get_images(strip_path, state, num_images = n_in_batch)
    all_tiles <- c(all_tiles, batch_tiles)
  }

  if (!is.null(output_dir)) {
    if (!dir.exists(output_dir)) {
      dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
    }
    paths <- character(length(all_tiles))
    for (i in seq_along(all_tiles)) {
      out_file <- file.path(output_dir, sprintf("tile_%03d.png", i))
      magick::image_write(all_tiles[[i]], path = out_file, format = "png")
      paths[[i]] <- out_file
    }
    return(paths)
  }

  all_tiles
}
