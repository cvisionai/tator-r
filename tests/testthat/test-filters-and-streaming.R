test_that("tator_filter translates R expressions and named pairs into Tator query params", {
  min_conf <- 0.85
  f <- tator_filter(
    species == "Cod",
    `Common Name` == "Atlantic Cod",
    confidence >= min_conf,
    count < 10L,
    depth > 20,
    score <= 1.0,
    contains(notes, "juvenile"),
    grepl("tagged", comment),
    is.na(reviewer),
    !is.na(verified_by),
    distance(position, 25, 42.36, -71.06),
    status = "ok"
  )

  expect_s3_class(f, "tator_filter")
  expect_equal(f$attribute, c("species::Cod", "Common Name::Atlantic Cod", "status::ok"))
  expect_equal(f$attribute_gte, "confidence::0.85")
  expect_equal(f$attribute_lt, "count::10")
  expect_equal(f$attribute_gt, "depth::20")
  expect_equal(f$attribute_lte, "score::1")
  expect_equal(f$attribute_contains, c("notes::juvenile", "comment::tagged"))
  expect_equal(f$attribute_null, c("reviewer::true", "verified_by::false"))
  expect_equal(f$attribute_distance, "position::25::42.36::-71.06")

  # Related attribute filters
  f_rel <- tator_filter(cruise == "Survey-2026", related = TRUE)
  expect_equal(f_rel$related_attribute, "cruise::Survey-2026")

  # Standalone distance filter & filter composition
  f_dist <- tator_distance_filter("geo", 10, 41.5, -70.5)
  expect_equal(f_dist$attribute_distance, "geo::10::41.5::-70.5")
  f_merged <- tator_filter(f_dist, species == "Cod")
  expect_equal(f_merged$attribute, "species::Cod")
  expect_equal(f_merged$attribute_distance, "geo::10::41.5::-70.5")

  # Unsupported operator errors cleanly
  expect_error(tator_filter(species != "Cod"), class = "tator_validation_error")
})

test_that("filter = tator_filter(...) integrates directly into API calls", {
  api <- make_mock_api()
  seen_url <- NULL

  httr2::with_mocked_responses(
    function(req) {
      seen_url <<- req$url
      json_response(list())
    },
    {
      api |>
        tator_get_media_list(
          project = 1L,
          filter = tator_filter(species == "Cod", confidence >= 0.8, is.na(reviewer))
        )
    }
  )

  decoded_url <- utils::URLdecode(seen_url)
  expect_match(decoded_url, "attribute=species::Cod")
  expect_match(decoded_url, "attribute_gte=confidence::0\\.8")
  expect_match(decoded_url, "attribute_null=reviewer::true")
})

test_that("tator_encode_search base64-encodes AttributeOperationSpec cleanly", {
  spec <- list(
    method = "OR",
    operations = list(
      list(attribute = "species", operation = "icontains", value = "Cod"),
      list(attribute = "species", operation = "icontains", value = "Haddock")
    )
  )
  encoded <- tator_encode_search(spec)
  expect_type(encoded, "character")
  expect_false(grepl("[\r\n]", encoded))

  decoded <- jsonlite::fromJSON(rawToChar(jsonlite::base64_dec(encoded)), simplifyVector = FALSE)
  expect_equal(decoded$method, "OR")
  expect_equal(length(decoded$operations), 2L)
  expect_equal(decoded$operations[[2L]]$value, "Haddock")
})

test_that("stream_jsonl streams JSONL responses directly and via batched callback", {
  api <- make_mock_api()
  jsonl_payload <- paste(
    '{"id":1,"name":"a.mp4","attributes":{"species":"Cod"}}',
    '{"id":2,"name":"b.mp4","attributes":{"species":"Shark"}}',
    '{"id":3,"name":"c.mp4","attributes":{"species":"Cod"}}',
    sep = "\n"
  )

  httr2::with_mocked_responses(
    function(req) {
      expect_match(req$url, "format=jsonl")
      httr2::response(
        200L,
        headers = list(`Content-Type` = "application/jsonl"),
        body = charToRaw(jsonl_payload)
      )
    },
    {
      # Collect as data frame
      df <- stream_jsonl(api, "get_media_list", project = 1L, as_df = TRUE)
      expect_equal(nrow(df), 3L)
      expect_equal(df$species, c("Cod", "Shark", "Cod"))

      # Batched callback
      batch_rows <- integer(0L)
      total <- stream_jsonl(
        api,
        "tator_get_media_list",
        project = 1L,
        batch_size = 2L,
        as_df = TRUE,
        callback = function(b) batch_rows <<- c(batch_rows, nrow(b))
      )
      expect_equal(total, 3L)
      expect_equal(batch_rows, c(2L, 1L))
    }
  )
})
