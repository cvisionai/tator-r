# tator 0.1.0

* Complete ground-up rewrite modeled on modern `tator-py`:
  * Dynamic runtime OpenAPI client (`get_api()`) fetching `{host}/schema` with
    ETag-based conditional caching (`304 Not Modified`), eliminating OpenAPI
    Generator / Docker / Java codegen drift.
  * Thin pipe-friendly static exported wrapper functions (`tator_*()`) generated
    directly from the OpenAPI schema for native `?` documentation and `|>`
    workflows.
  * Built on `httr2`, `jsonlite`, `yaml`, `rlang`, and `cli` with structured
    `tator_api_error` conditions and schema-aware JSON encoding (automatic
    length-1 array boxing and empty-object `{}` handling).
  * Modern presigned S3/Azure multipart upload and streaming download utilities
    (`upload_media()`, `upload_attachment()`, `upload_temporary_file()`,
    `upload_generic_file()`, `download_media()`, `download_attachment()`,
    `download_temporary_file()`), replacing the legacy TUS uploader.
  * Idiomatic R data helpers: `to_dataframe()` / `as.data.frame()` with
    attribute flattening, cursor pagination (`get_paginator()`,
    `paginate_all()`), and adaptive bulk writes (`chunked_create()`).
