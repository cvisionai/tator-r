---
name: tator-r
description: Write, debug, and run R code using the modern `tator` R client (`tator-r` v0.1+) for the Tator video and image annotation platform. Covers dynamic `get_api()` and static `tator_*()` calls, `tator_filter()`, `paginate_all()`, `stream_jsonl()`, `to_dataframe()`, `to_sf()`, `chunked_create()`, presigned `upload_*()` / `download_*()`, `get_images()`, and structured `tator_api_error` handling.
---

# Using the `tator` R Package (`tator-r`)

## Mental Model
- `tator` (v0.1+) is a **dynamic OpenAPI client** built on `httr2`, `jsonlite`, `yaml`, `rlang`, and `cli`.
- `get_api(host, token)` fetches `{host}/schema` with ETag caching and dynamically binds every endpoint on `api` with real R `formals()`.
- Every endpoint also has a generated pipe-friendly static wrapper `tator_<operation>(api, ...)` (e.g. `api |> tator_get_media_list(project = 1)`).
- Request bodies are plain named R `list()`s or `data.frame`s (or optional `api$models$ModelName(...)` validators). Do **not** generate legacy R6 `Model$new()` or TUS `/files/` code.

## Discovering Live Endpoints & Schemas
When unsure of exact parameter names or request body fields for an endpoint, inspect the live schema directly instead of guessing:
```r
api$operations("state")
cat(api$help("create_state_list", format = "json"))
# Or read the bundled offline table of all 239 endpoints:
tator_guide("endpoints")
```

## Canonical Recipes

### Connect
```r
library(tator)
api <- get_api(
  host = Sys.getenv("TATOR_HOST", "https://cloud.tator.io"),
  token = Sys.getenv("TATOR_TOKEN")
)
```

### Query + Attribute Filter + Paginate to Data Frame
```r
df <- paginate_all(
  api,
  "get_localization_list",
  project = project_id,
  filter = tator_filter(
    species == "Cod",
    confidence >= 0.8,
    contains(notes, "adult"),
    !is.na(reviewer)
  ),
  batch_size = 1000L,
  as_df = TRUE
)
```
- Use backticks for attribute names with spaces: `` tator_filter(`Common Name` == "Cod") ``.
- Use `related = TRUE` for `related_attribute*` queries.
- Use `encoded_search = tator_encode_search(spec)` for nested `AND`/`OR`/`NOT` `AttributeOperationSpec` filters.
- `to_dataframe()` flattens `attributes` by default, prefixes colliding attribute names with `attr_`, and converts ISO-8601 timestamps to UTC `POSIXct` (`parse_dates = TRUE`).

### High-Volume Streaming (100k+ records)
```r
stream_jsonl(
  api,
  "get_localization_list",
  project = project_id,
  filter = tator_filter(species == "Cod"),
  batch_size = 1000L,
  as_df = TRUE,
  callback = function(batch_df) {
    # process batch_df without holding full dataset in memory
  }
)
```

### Bulk Creation
```r
responses <- chunked_create(
  api$create_localization_list,
  project = project_id,
  body = specs, # list of named lists OR data.frame
  chunk_size = 500L
)
ids <- unlist(lapply(responses, function(r) r$id))
```

### Presigned Uploads & Downloads
```r
upload_media(api, type_id = media_type_id, path = "clip.mp4", section = "Survey")
download_media(api, media, out_path = "clip.mp4", quality = 720, media_type = "streaming")
upload_attachment(api, media = media_id, path = "meta.csv")
download_attachment(api, media, out_path = "meta.csv", name = "meta.csv")
upload_temporary_file(api, project = project_id, path = "out.csv", hours = 24L)
download_temporary_file(api, temp_file, out_path = "out.csv")
upload_generic_file(api, file_type = file_type_id, path = "data.bin", description = "desc")
```

### Frames, Tiled Graphics & Spatial Data
```r
# Single or tiled frames (returns saved file path)
strip_path <- api$get_frame(id = media_id, frames = c(0L, 30L, 60L))
# Slice tiled frames or state graphics (requires optional `magick` package)
frames <- get_images(strip_path, media, num_images = 3L)
crops <- full_state_graphic(api, state_id = state_id)

# Convert geopos [lon, lat] columns to sf points (requires optional `sf` package)
locs_sf <- to_sf(df, geopos_col = "position")
```

### Error Handling
```r
tryCatch(
  api$get_media(id = media_id),
  tator_api_error = function(e) {
    # Fields: e$status, e$reason, e$response_body, e$headers, e$url
    NULL
  }
)
```

## Critical Pitfalls to Avoid
- **Never** invent R6 constructors (`MediaSpec$new()`) or TUS upload code; pass plain R `list()`s.
- **1-based indexing:** R lists and `download_attachment(..., index = 1L)` are 1-based.
- **`geopos` vs `distance()`:** JSON `geopos` attributes are `[lon, lat]`, while `distance(attr, km, lat, lon)` / `tator_distance_filter()` take `lat` then `lon`.
- **Error body field:** Use `e$response_body`, not `e$body`.
- **Length-1 arrays:** Handled automatically by schema-aware encoding (`media_ids = c(42)` serializes as `[42]`). For untyped freeform fields, wrap explicit arrays with `I(c(42))`.
