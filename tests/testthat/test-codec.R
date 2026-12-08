test_that("schema-aware JSON encoding boxes length-1 arrays, preserves {}, and keeps float precision", {
  api <- make_mock_api()
  sent_body <- NULL

  httr2::with_mocked_responses(
    function(req) {
      sent_body <<- req_body_text(req)
      json_response(list(id = list(101L), message = "ok"), status = 201L)
    },
    {
      api$create_localization_list(
        project = 1L,
        body = list(
          list(
            type = 3L,
            media_id = 10L,
            frame = 0L,
            x = 0.123456789012,
            y = 0.987654321098,
            media_ids = c(42L),
            attributes = list()
          )
        )
      )
    }
  )

  # Top-level must be JSON array even with 1 element, media_ids must be [42], attributes must be {}
  expect_true(startsWith(sent_body, "["))
  expect_match(sent_body, '"media_ids":\\[42\\]')
  expect_match(sent_body, '"attributes":\\{\\}')
  expect_match(sent_body, "0\\.123456789012")
})

test_that("NULL fields in JSON objects are preserved cleanly on both decode and encode", {
  api <- make_mock_api()
  sent_body <- NULL

  # Decode response containing multiple null fields between populated fields
  raw_json <- '{"id":42,"gid":null,"uid":null,"project":7,"name":"clip.mp4","media_files":null,"attributes":{"a":null,"b":"ok"}}'
  httr2::with_mocked_responses(
    function(req) {
      httr2::response(
        status_code = 200L,
        headers = list(`Content-Type` = "application/json"),
        body = charToRaw(raw_json)
      )
    },
    {
      media <- api$get_media(42L)
      expect_s3_class(media, "Media")
      expect_equal(names(media), c("id", "gid", "uid", "project", "name", "media_files", "attributes"))
      expect_equal(media$id, 42L)
      expect_null(media$gid)
      expect_null(media$uid)
      expect_equal(media$project, 7L)
      expect_equal(media$name, "clip.mp4")
      expect_null(media$media_files)
      expect_equal(names(media$attributes), c("a", "b"))
      expect_null(media$attributes$a)
      expect_equal(media$attributes$b, "ok")
    }
  )

  # Encode request containing explicit NULL fields (e.g. clearing nullable attributes)
  httr2::with_mocked_responses(
    function(req) {
      sent_body <<- req_body_text(req)
      json_response(list(id = list(1L), message = "ok"), status = 201L)
    },
    {
      api$create_localization_list(
        project = 1L,
        body = list(list(
          type = 3L,
          media_id = 10L,
          frame = 0L,
          attributes = list(cleared = NULL, kept = "yes")
        ))
      )
    }
  )
  expect_match(sent_body, '"cleared":null')
  expect_match(sent_body, '"kept":"yes"')
})

test_that("data.frame request body serializes to JSON array of objects", {
  api <- make_mock_api()
  sent_body <- NULL

  httr2::with_mocked_responses(
    function(req) {
      sent_body <<- req_body_text(req)
      json_response(list(id = list(1L, 2L), message = "ok"), status = 201L)
    },
    {
      df <- data.frame(
        type = c(3L, 3L),
        media_id = c(10L, 10L),
        frame = c(0L, 5L),
        x = c(0.1, 0.2),
        stringsAsFactors = FALSE
      )
      res <- api$create_localization_list(project = 1L, body = df)
      expect_equal(res$id, c(1L, 2L))
    }
  )

  parsed <- jsonlite::fromJSON(sent_body, simplifyVector = FALSE)
  expect_equal(length(parsed), 2L)
  expect_equal(parsed[[2L]]$frame, 5L)
})

test_that("query params drop NULLs, lowercase booleans, avoid scientific notation, and comma-join vectors", {
  api <- make_mock_api()
  seen_url <- NULL

  httr2::with_mocked_responses(
    function(req) {
      seen_url <<- req$url
      json_response(list())
    },
    {
      api$get_media_list(
        project = 100000L,
        media_id = c(1L, 2L, 3L),
        archived = FALSE,
        stop = 100000L,
        after = NULL
      )
    }
  )

  expect_match(seen_url, "/rest/Medias/100000\\?")
  expect_match(seen_url, "media_id=1%2C2%2C3|media_id=1,2,3")
  expect_match(seen_url, "archived=false")
  expect_match(seen_url, "stop=100000")
  expect_false(grepl("after=", seen_url, fixed = TRUE))
})

test_that("non-JSON responses decode properly (image, octet-stream, multipart/mixed, jsonl, text, 204, oneOf)", {
  api <- make_mock_api()

  # 1. image/* writes temp file or out_path
  png_bytes <- as.raw(c(0x89, 0x50, 0x4e, 0x47))
  out_file <- tempfile(fileext = ".png")
  on.exit(unlink(out_file), add = TRUE)
  httr2::with_mocked_responses(
    function(req) {
      httr2::response(200L, headers = list(`Content-Type` = "image/png"), body = png_bytes)
    },
    {
      saved <- api$get_frame(id = 1L, frames = c(0L, 10L), out_path = out_file)
      expect_equal(saved, out_file)
      expect_equal(readBin(saved, "raw", n = 10L), png_bytes)
    }
  )

  # 2. application/octet-stream request & response
  raster_bytes <- as.raw(c(1, 2, 3, 4, 5))
  sent_raw <- NULL
  httr2::with_mocked_responses(
    function(req) {
      if (req$method == "PUT") {
        sent_raw <<- req$body$data
        json_response(list(message = "uploaded"))
      } else {
        httr2::response(200L, headers = list(`Content-Type` = "application/octet-stream"), body = raster_bytes)
      }
    },
    {
      put_res <- api$upload_raster_revision(id = "rev-1", body = raster_bytes)
      expect_equal(put_res$message, "uploaded")
      expect_equal(sent_raw, raster_bytes)

      got_raw <- api$get_localization_raster(id = 5L)
      expect_equal(got_raw, raster_bytes)
    }
  )

  # 3. multipart/mixed batch response
  mp_body <- paste0(
    "--bound123\r\nContent-Type: image/png\r\nX-Loc-Id: 11\r\n\r\nPNG1\r\n",
    "--bound123\r\nContent-Type: image/png\r\nX-Loc-Id: 22\r\n\r\nPNG2\r\n",
    "--bound123--\r\n"
  )
  httr2::with_mocked_responses(
    function(req) {
      httr2::response(
        200L,
        headers = list(`Content-Type` = "multipart/mixed; boundary=bound123"),
        body = charToRaw(mp_body)
      )
    },
    {
      parts <- api$get_localization_graphics_batch(id = 1L)
      expect_equal(length(parts), 2L)
      expect_equal(parts[[1L]]$headers[["x-loc-id"]], "11")
      expect_equal(rawToChar(parts[[1L]]$body), "PNG1")
      expect_equal(rawToChar(parts[[2L]]$body), "PNG2")
    }
  )

  # 4. format = "jsonl" streaming
  httr2::with_mocked_responses(
    function(req) {
      expect_match(req$url, "format=jsonl")
      httr2::response(
        200L,
        headers = list(`Content-Type` = "application/jsonl"),
        body = charToRaw('{"id":1,"name":"a"}\n{"id":2,"name":"b"}\n')
      )
    },
    {
      items <- api$get_media_list(project = 1L, format = "jsonl")
      expect_s3_class(items, "tator_list")
      expect_equal(length(items), 2L)
      expect_equal(items[[2L]]$name, "b")
    }
  )

  # 5. text/plain & 204 No Content & oneOf resolution
  httr2::with_mocked_responses(
    function(req) {
      if (grepl("HealthCheck", req$url)) {
        httr2::response(200L, headers = list(`Content-Type` = "text/plain"), body = charToRaw("OK"))
      } else if (req$method == "DELETE") {
        httr2::response(204L)
      } else {
        json_response(list(id = 55L, message = "created"))
      }
    },
    {
      expect_equal(api$health_check(), "OK")
      expect_null(api$delete_media(1L))
      u <- api$get_union_example(1L)
      expect_s3_class(u, "CreateResponse")
      expect_equal(u$id, 55L)
    }
  )
})
