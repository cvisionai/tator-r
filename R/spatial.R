# Spatial (sf) conversion utilities for Tator geoposition data

#' Convert Tator objects with geoposition attributes to an `sf` object
#'
#' Converts a `tator_list` (or an already-flattened data frame from
#' [to_dataframe()]) containing a Tator `geopos` attribute (`[lon, lat]`) into
#' a spatial `sf` point data frame.
#'
#' Requires the optional `sf` package (`install.packages("sf")`).
#'
#' @param objects A `tator_list`, list of objects, or `data.frame` / `tibble`.
#' @param geopos_col Optional character name of the column containing `[lon, lat]`
#'   coordinates. When `NULL` (default), automatically detects the first column
#'   whose non-missing entries are 2-element numeric coordinates within valid
#'   longitude (`[-180, 180]`) and latitude (`[-90, 90]`) bounds.
#' @param crs Coordinate reference system passed to `sf::st_sfc()` (default:
#'   `4326L`, WGS84 lon/lat).
#' @param drop_missing If `TRUE`, drops rows with missing/`NULL` coordinates;
#'   if `FALSE` (default), preserves them as empty `POINT EMPTY` geometries.
#' @param ... Additional arguments passed to [to_dataframe()] when `objects` is
#'   not already a data frame.
#'
#' @return An `sf` object with a `geometry` column of `POINT` geometries.
#' @export
#' @examples
#' if (requireNamespace("sf", quietly = TRUE)) {
#'   locs <- list(
#'     list(id = 1L, attributes = list(position = c(42.3601, -71.0589), species = "Cod")),
#'     list(id = 2L, attributes = list(position = c(41.5265, -70.6731), species = "Haddock"))
#'   )
#'   locs_sf <- to_sf(locs, geopos_col = "position")
#'   locs_sf
#' }
to_sf <- function(objects,
                  geopos_col = NULL,
                  crs = 4326L,
                  drop_missing = FALSE,
                  ...) {
  if (!requireNamespace("sf", quietly = TRUE)) {
    tator_abort(
      "Utility `to_sf()` requires the `sf` package: install with `install.packages('sf')`."
    )
  }

  df <- if (is.data.frame(objects)) {
    objects
  } else {
    to_dataframe(objects, ...)
  }

  if (nrow(df) == 0L) {
    empty_geom <- sf::st_sfc(crs = crs)
    return(sf::st_sf(df, geometry = empty_geom))
  }

  is_valid_geopos_entry <- function(val) {
    if (is.null(val)) return(TRUE)
    nums <- suppressWarnings(as.numeric(unlist(val, use.names = FALSE)))
    length(nums) == 2L && !any(is.na(nums)) &&
      nums[[1L]] >= -180 && nums[[1L]] <= 180 &&
      nums[[2L]] >= -90 && nums[[2L]] <= 90
  }

  if (is.null(geopos_col)) {
    for (col_nm in names(df)) {
      col_val <- df[[col_nm]]
      if (!is.list(col_val)) next
      non_null <- Filter(Negate(is.null), col_val)
      if (length(non_null) == 0L) next
      if (all(vapply(non_null, is_valid_geopos_entry, logical(1L)))) {
        geopos_col <- col_nm
        break
      }
    }
    if (is.null(geopos_col)) {
      tator_validation_abort(
        "Could not auto-detect a `geopos` `[lon, lat]` column. Specify `geopos_col` explicitly."
      )
    }
  }

  if (!(geopos_col %in% names(df))) {
    tator_validation_abort(sprintf("Column `%s` not found in data frame.", geopos_col))
  }

  coords_col <- df[[geopos_col]]
  keep_mask <- rep(TRUE, nrow(df))
  pts <- vector("list", nrow(df))

  for (i in seq_len(nrow(df))) {
    val <- if (is.list(coords_col)) coords_col[[i]] else NULL
    if (is.null(val) || length(val) == 0L) {
      keep_mask[[i]] <- FALSE
      pts[[i]] <- sf::st_point()
    } else {
      nums <- suppressWarnings(as.numeric(unlist(val, use.names = FALSE)))
      if (length(nums) == 2L && !any(is.na(nums))) {
        pts[[i]] <- sf::st_point(c(nums[[1L]], nums[[2L]]))
      } else {
        keep_mask[[i]] <- FALSE
        pts[[i]] <- sf::st_point()
      }
    }
  }

  if (isTRUE(drop_missing)) {
    df <- df[keep_mask, , drop = FALSE]
    pts <- pts[keep_mask]
  }

  df[[geopos_col]] <- NULL
  geom <- sf::st_sfc(pts, crs = crs)
  sf::st_sf(df, geometry = geom)
}
