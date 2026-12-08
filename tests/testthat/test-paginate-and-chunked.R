test_that("get_paginator and paginate_all walk cursor pages cleanly", {
  api <- make_mock_api()
  seen_urls <- character(0L)

  httr2::with_mocked_responses(
    function(req) {
      seen_urls <<- c(seen_urls, req$url)
      if (!grepl("after=", req$url, fixed = TRUE)) {
        json_response(list(
          list(id = 10L, name = "a.mp4", attributes = list(tag = "x")),
          list(id = 20L, name = "b.mp4", attributes = list(tag = "y"))
        ))
      } else if (grepl("after=20", req$url, fixed = TRUE)) {
        json_response(list(
          list(id = 30L, name = "c.mp4", attributes = list(tag = "z"))
        ))
      } else {
        json_response(list())
      }
    },
    {
      df <- paginate_all(
        api,
        "get_media_list",
        project = 1L,
        batch_size = 2L,
        as_df = TRUE,
        progress = FALSE
      )
      expect_equal(nrow(df), 3L)
      expect_equal(df$id, c(10L, 20L, 30L))
      expect_equal(df$tag, c("x", "y", "z"))
      expect_equal(length(seen_urls), 2L)
      expect_match(seen_urls[[2L]], "after=20")
    }
  )

  # Validation errors
  expect_error(get_paginator(api, "get_media"), class = "tator_validation_error")
  expect_error(get_paginator(api, "get_nonexistent_list"), class = "tator_validation_error")
})

test_that("chunked_create splits chunks, retries transient errors, and halves chunk_size on failure", {
  api <- make_mock_api()
  specs <- lapply(1:5, function(i) list(type = 1L, media_id = 2L, frame = i))

  # Case 1: Normal chunking with bound method
  chunk_sizes_seen <- integer(0L)
  httr2::with_mocked_responses(
    function(req) {
      parsed <- jsonlite::fromJSON(req_body_text(req), simplifyVector = FALSE)
      chunk_sizes_seen <<- c(chunk_sizes_seen, length(parsed))
      ids <- seq_along(parsed) + 100L * length(chunk_sizes_seen)
      json_response(list(id = as.list(ids), message = "ok"), status = 201L)
    },
    {
      res <- chunked_create(
        api$create_localization_list,
        project = 1L,
        body = specs,
        chunk_size = 2L,
        retry_wait = 0,
        progress = FALSE
      )
      expect_equal(chunk_sizes_seen, c(2L, 2L, 1L))
      expect_equal(length(res), 3L)
      expect_equal(length(unlist(lapply(res, `[[`, "id"))), 5L)
    }
  )

  # Case 2: Static wrapper + adaptive halving when chunk of size 4 fails
  attempt_sizes <- integer(0L)
  httr2::with_mocked_responses(
    function(req) {
      parsed <- jsonlite::fromJSON(req_body_text(req), simplifyVector = FALSE)
      n <- length(parsed)
      attempt_sizes <<- c(attempt_sizes, n)
      if (n > 2L) {
        json_response(list(message = "payload too large"), status = 500L)
      } else {
        json_response(list(id = as.list(seq_len(n)), message = "ok"), status = 201L)
      }
    },
    {
      expect_warning(
        res2 <- chunked_create(
          tator_create_localization_list,
          project = 1L,
          api = api,
          body = specs[1:4],
          chunk_size = 4L,
          retry_wait = 0,
          progress = FALSE
        ),
        "halving"
      )
      # Failed twice at size 4, then succeeded twice at size 2
      expect_equal(attempt_sizes, c(4L, 4L, 2L, 2L))
      expect_equal(length(unlist(lapply(res2, `[[`, "id"))), 4L)
    }
  )
})
