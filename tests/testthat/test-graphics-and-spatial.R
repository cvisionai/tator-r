test_that("get_images validates inputs and unpacks tiles when magick is installed", {
  if (!requireNamespace("magick", quietly = TRUE)) {
    expect_error(
      get_images("missing.png", list(width = 10L, height = 10L)),
      "magick"
    )
    skip("magick not installed")
  }

  # Create a synthetic 2x1 tiled image (60x20 -> three 20x20 tiles)
  tile1 <- magick::image_blank(20, 20, color = "red")
  tile2 <- magick::image_blank(20, 20, color = "green")
  tile3 <- magick::image_blank(20, 20, color = "blue")
  strip <- magick::image_append(c(tile1, tile2, tile3))
  strip_path <- withr::local_tempfile(fileext = ".png")
  magick::image_write(strip, strip_path, format = "png")

  # Unpack via Media metadata
  media <- structure(list(width = 20L, height = 20L), class = c("Media", "tator_object", "list"))
  tiles <- get_images(strip_path, media, num_images = 3L)
  expect_equal(length(tiles), 3L)
  expect_equal(magick::image_info(tiles[[1L]])$width, 20L)

  # Unpack via State metadata and write to output_dir
  state <- structure(list(localizations = c(1L, 2L, 3L)), class = c("State", "tator_object", "list"))
  out_dir <- withr::local_tempdir()
  paths <- get_images(strip_path, state, output_dir = out_dir)
  expect_equal(length(paths), 3L)
  expect_true(all(file.exists(paths)))
})

test_that("to_sf validates inputs and converts geopos columns when sf is installed", {
  items <- list(
    list(id = 1L, attributes = list(species = "Cod", pos = c(-71.06, 42.36))),
    list(id = 2L, attributes = list(species = "Shark", pos = NULL))
  )

  if (!requireNamespace("sf", quietly = TRUE)) {
    expect_error(to_sf(items), "sf")
    skip("sf not installed")
  }

  s <- to_sf(items)
  expect_s3_class(s, "sf")
  expect_equal(nrow(s), 2L)
  expect_equal(sf::st_crs(s)$epsg, 4326L)

  s_drop <- to_sf(items, drop_missing = TRUE)
  expect_equal(nrow(s_drop), 1L)
})
