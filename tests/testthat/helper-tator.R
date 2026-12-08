# Shared helpers for tator unit tests

test_schema_path <- function() {
  testthat::test_path("fixtures", "test-schema.yaml")
}

full_repo_schema_path <- function() {
  candidates <- c(
    file.path("..", "..", "..", "..", "..", "api", "main", "schema", "schema.yaml"),
    file.path("..", "..", "..", "api", "main", "schema", "schema.yaml")
  )
  for (p in candidates) {
    if (file.exists(p)) {
      return(normalizePath(p))
    }
  }
  NULL
}

make_mock_api <- function(host = "https://mock.tator.local", token = "secret-token", ...) {
  get_api(
    host = host,
    token = token,
    schema_path = test_schema_path(),
    max_tries = 1L,
    ...
  )
}

json_response <- function(data, status = 200L, headers = list()) {
  hdrs <- c(list(`Content-Type` = "application/json"), headers)
  body_txt <- as.character(jsonlite::toJSON(data, auto_unbox = TRUE, null = "null", digits = NA))
  httr2::response(
    status_code = status,
    headers = hdrs,
    body = charToRaw(body_txt)
  )
}

req_body_text <- function(req) {
  d <- req$body$data
  if (is.raw(d)) rawToChar(d) else as.character(d)
}
