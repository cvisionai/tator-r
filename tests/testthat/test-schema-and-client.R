test_that("get_api loads local schema, binds operations, and hides token on print", {
  api <- make_mock_api()

  expect_s3_class(api, "tator_api")
  expect_equal(api$host, "https://mock.tator.local")
  expect_true("get_media_list" %in% api$operations())
  expect_true("get_media_list" %in% api$operations("media"))
  expect_true(is.function(api$get_media_list))
  expect_true("project" %in% names(formals(api$get_media_list)))
  expect_true("media_id" %in% names(formals(api$get_media_list)))

  out <- paste(capture.output(print(api), type = "message"), collapse = "\n")
  expect_match(out, "tator_api")
  expect_match(out, "authenticated")
  expect_false(grepl("secret-token", out, fixed = TRUE))
})

test_that("get_api uses ETag conditional caching on /schema", {
  clear_schema_cache()
  on.exit(clear_schema_cache(), add = TRUE)

  schema_text <- paste(readLines(test_schema_path(), warn = FALSE), collapse = "\n")
  calls <- 0L
  seen_etag <- NULL

  httr2::with_mocked_responses(
    function(req) {
      calls <<- calls + 1L
      seen_etag <<- req$headers[["If-None-Match"]]
      if (calls == 1L) {
        httr2::response(
          status_code = 200L,
          headers = list(`Content-Type` = "application/yaml", ETag = '"etag-v1"'),
          body = charToRaw(schema_text)
        )
      } else {
        httr2::response(status_code = 304L)
      }
    },
    {
      api1 <- get_api(host = "https://etag-test.tator.local", token = "tok", max_tries = 1L)
      expect_equal(calls, 1L)
      expect_null(seen_etag)
      expect_equal(api1$.state$etag, '"etag-v1"')

      api2 <- get_api(host = "https://etag-test.tator.local", token = "tok", max_tries = 1L)
      expect_equal(calls, 2L)
      expect_equal(seen_etag, '"etag-v1"')
      expect_equal(length(api2$operations()), length(api1$operations()))
    }
  )
})

test_that("dynamic api$op() and static tator_op(api, ...) dispatch identically", {
  api <- make_mock_api()
  captured <- list()

  httr2::with_mocked_responses(
    function(req) {
      hdrs <- httr2::req_get_headers(req, redacted = "reveal")
      captured[[length(captured) + 1L]] <<- list(
        url = req$url,
        method = req$method,
        auth = hdrs[["Authorization"]]
      )
      json_response(list(list(id = 10L, project = 7L, name = "clip.mp4")))
    },
    {
      res_dyn <- api$get_media_list(7L, stop = 5L)
      res_static <- api |> tator_get_media_list(project = 7L, stop = 5L)

      expect_s3_class(res_dyn, "tator_list")
      expect_s3_class(res_static, "tator_list")
      expect_s3_class(res_dyn[[1L]], "Media")
      expect_equal(res_dyn[[1L]]$name, "clip.mp4")
      expect_equal(captured[[1L]]$url, captured[[2L]]$url)
      expect_equal(captured[[1L]]$method, "GET")
      expect_equal(captured[[1L]]$auth, "Token secret-token")
    }
  )
})

test_that("HTTP errors raise structured tator_api_error and bad args raise tator_validation_error", {
  api <- make_mock_api()

  expect_error(
    api$get_media_list(),
    class = "tator_validation_error"
  )
  expect_error(
    api$get_media_list(project = 1L, bogus_param = 99L),
    class = "tator_validation_error"
  )
  expect_error(
    tator_get_media_list("not-an-api", project = 1L),
    class = "tator_validation_error"
  )

  httr2::with_mocked_responses(
    function(req) {
      json_response(list(message = "Media not found", details = "id=999"), status = 404L)
    },
    {
      err <- rlang::catch_cnd(api$get_media(999L))
      expect_s3_class(err, "tator_api_error")
      expect_s3_class(err, "tator_error")
      expect_equal(err$status, 404L)
      expect_match(conditionMessage(err), "Media not found")
      expect_match(err$response_body, "id=999")
    }
  )
})

test_that("api$models constructors validate fields and produce tator_object", {
  api <- make_mock_api()

  spec <- api$models$MediaSpec(type = 5L, name = "sample.jpg")
  expect_s3_class(spec, "MediaSpec")
  expect_s3_class(spec, "tator_object")
  expect_equal(spec$name, "sample.jpg")

  expect_error(
    api$models$MediaSpec(nonexistent_field = 1L),
    class = "tator_validation_error"
  )
  expect_error(
    api$models$MediaSpec(123L),
    class = "tator_validation_error"
  )
})

test_that("tator_help supports markdown and json formats and tator_guide reads bundled docs", {
  api <- make_mock_api()

  md_one <- api$help("get_media_list", format = "markdown")
  expect_type(md_one, "character")
  expect_match(md_one, "GET /rest/Medias/\\{project\\}")
  expect_match(md_one, "tator_get_media_list")

  json_one <- api$help("tator_create_media_list", format = "json")
  parsed <- jsonlite::fromJSON(json_one, simplifyVector = FALSE)
  expect_equal(parsed$operation, "create_media_list")
  expect_equal(parsed$method, "POST")
  expect_equal(parsed$path_params[[1L]], "project")

  json_all <- tator_help(api, format = "json")
  parsed_all <- jsonlite::fromJSON(json_all, simplifyVector = FALSE)
  expect_equal(length(parsed_all), length(api$operations()))

  expect_match(tator_guide("llms", print = FALSE), "tator_filter")
  expect_match(tator_guide("endpoints", print = FALSE), "tator_get_media_list")
  expect_match(tator_guide("skill", print = FALSE), "name: tator-r")
})

test_that("full repository OpenAPI schema binds all operations and matches exported static wrappers", {
  schema_file <- full_repo_schema_path()
  skip_if(is.null(schema_file), "Full repo schema.yaml not present in isolated check")

  api <- get_api(host = "https://full.tator.local", token = "tok", schema_path = schema_file)
  ops <- api$operations()
  expect_gte(length(ops), 200L)

  pkg_exports <- getNamespaceExports("tator")
  expected_wrappers <- paste0("tator_", ops)
  missing_wrappers <- setdiff(expected_wrappers, pkg_exports)
  expect_equal(missing_wrappers, character(0L))
})
