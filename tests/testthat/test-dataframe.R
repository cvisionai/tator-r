test_that("to_dataframe flattens attributes, handles ragged rows, collisions, and list columns", {
  items <- structure(
    list(
      structure(
        list(
          id = 1L,
          name = "vid1.mp4",
          frame = 10L,
          points = list(c(0.1, 0.2), c(0.3, 0.4)),
          attributes = list(species = "Cod", count = 3L, name = "Custom Attr Name")
        ),
        class = c("Localization", "tator_object", "list")
      ),
      structure(
        list(
          id = 2L,
          name = "vid2.mp4",
          frame = 20L,
          points = list(c(0.5, 0.6)),
          attributes = list(species = "Shark", verified = TRUE)
        ),
        class = c("Localization", "tator_object", "list")
      )
    ),
    class = c("tator_list", "list")
  )

  df <- to_dataframe(items, as_tibble = FALSE)
  expect_s3_class(df, "data.frame")
  expect_equal(nrow(df), 2L)
  expect_equal(df$id, c(1L, 2L))
  expect_equal(df$name, c("vid1.mp4", "vid2.mp4"))
  # Colliding attribute `name` becomes `attr_name`
  expect_equal(df$attr_name, c("Custom Attr Name", NA_character_))
  expect_equal(df$species, c("Cod", "Shark"))
  expect_equal(df$count, c(3L, NA_integer_))
  expect_equal(df$verified, c(NA, TRUE))
  expect_true(is.list(df$points))
  expect_false("attributes" %in% names(df))

  # With custom prefix
  df_pref <- to_dataframe(items, attr_prefix = "attr.", as_tibble = FALSE)
  expect_true("attr.species" %in% names(df_pref))
  expect_true("attr.name" %in% names(df_pref))

  # Without flattening
  df_raw <- to_dataframe(items, flatten_attributes = FALSE, as_tibble = FALSE)
  expect_true("attributes" %in% names(df_raw))
  expect_true(is.list(df_raw$attributes))

  # S3 coercion methods
  expect_equal(nrow(as.data.frame(items)), 2L)
  expect_equal(nrow(as.data.frame(items[[1L]])), 1L)
})

test_that("to_dataframe handles empty lists and tibble output", {
  empty_df <- to_dataframe(list(), as_tibble = FALSE)
  expect_s3_class(empty_df, "data.frame")
  expect_equal(nrow(empty_df), 0L)

  skip_if_not_installed("tibble")
  tbl <- to_dataframe(list(list(id = 1L, name = "x")), as_tibble = TRUE)
  expect_s3_class(tbl, "tbl_df")
  expect_equal(nrow(tbl), 1L)
})

test_that("to_dataframe parses ISO-8601 datetime columns to POSIXct when parse_dates = TRUE", {
  items <- list(
    list(
      id = 1L,
      created_datetime = "2026-04-14T12:30:45.123456Z",
      label = "not-a-date",
      attributes = list(observed_at = "2026-04-14T08:00:00+02:00")
    ),
    list(
      id = 2L,
      created_datetime = "2026-04-15T00:00:00Z",
      label = "also-text",
      attributes = list(observed_at = NULL)
    )
  )

  df <- to_dataframe(items, as_tibble = FALSE, parse_dates = TRUE)
  expect_s3_class(df$created_datetime, "POSIXct")
  expect_s3_class(df$observed_at, "POSIXct")
  expect_type(df$label, "character")
  expect_true(is.na(df$observed_at[[2L]]))
  # 08:00+02:00 == 06:00 UTC
  expect_equal(format(df$observed_at[[1L]], "%H:%M", tz = "UTC"), "06:00")

  df_raw <- to_dataframe(items, as_tibble = FALSE, parse_dates = FALSE)
  expect_type(df_raw$created_datetime, "character")
})
