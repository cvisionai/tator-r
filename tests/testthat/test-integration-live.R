# Live integration tests against a running Tator server.
# Skipped automatically unless TATOR_RUN_LIVE_TESTS=true, TATOR_HOST, and TATOR_TOKEN are set.

skip_if_no_live_tator <- function() {
  enabled <- tolower(Sys.getenv("TATOR_RUN_LIVE_TESTS", unset = ""))
  host <- Sys.getenv("TATOR_HOST", unset = "")
  token <- Sys.getenv("TATOR_TOKEN", unset = "")
  testthat::skip_if(
    !(enabled %in% c("1", "true", "yes")) || !nzchar(host) || !nzchar(token),
    "Live integration tests require TATOR_RUN_LIVE_TESTS=true, TATOR_HOST, and TATOR_TOKEN."
  )
}

# Minimal valid 1x1 red PNG image bytes (67 bytes, zero external dependencies)
make_tiny_png <- function(path) {
  png_hex <- c(
    "89","50","4e","47","0d","0a","1a","0a","00","00","00","0d","49","48","44","52",
    "00","00","00","01","00","00","00","01","08","02","00","00","00","90","77","53",
    "de","00","00","00","0c","49","44","41","54","08","d7","63","f8","cf","c0","00",
    "00","03","01","01","00","18","dd","8d","b0","00","00","00","00","49","45","4e",
    "44","ae","42","60","82"
  )
  writeBin(as.raw(strtoi(png_hex, 16L)), path)
  path
}

test_that("live server schema, auth, and project listing work", {
  skip_if_no_live_tator()

  api <- get_api(host = Sys.getenv("TATOR_HOST"), token = Sys.getenv("TATOR_TOKEN"))
  expect_s3_class(api, "tator_api")
  expect_gte(length(api$operations()), 150L)

  user <- api$whoami()
  expect_true(!is.null(user$id))

  projects <- api |> tator_get_project_list()
  expect_s3_class(projects, "tator_list")
  df <- to_dataframe(projects)
  expect_s3_class(df, "data.frame")
})

test_that("end-to-end disposable project workflow (upload, download, chunked_create, paginate, filter, attachments, temp files)", {
  skip_if_no_live_tator()
  allow_write <- tolower(Sys.getenv("TATOR_RUN_LIVE_WRITE_TESTS", unset = "true"))
  skip_if(allow_write %in% c("0", "false", "no"), "Live write tests disabled via TATOR_RUN_LIVE_WRITE_TESTS=false")

  api <- get_api(host = Sys.getenv("TATOR_HOST"), token = Sys.getenv("TATOR_TOKEN"))
  orgs <- api |> tator_get_organization_list()
  skip_if(length(orgs) == 0L, "Authenticated user has no accessible organization to create a test project.")

  proj_name <- paste0("tator_r_test_", format(Sys.time(), "%Y%m%d_%H%M%S"))
  created_proj <- api$create_project(project_spec = list(
    name = proj_name,
    summary = "Disposable project created by tator-r live integration tests",
    organization = orgs[[1L]]$id
  ))
  project_id <- created_proj$id
  withr::defer(try(api$delete_project(id = project_id), silent = TRUE))

  # 1. Create image MediaType and box LocalizationType with diverse attributes
  img_type <- api$create_media_type(
    project = project_id,
    media_type_spec = list(name = "Test Images", dtype = "image")
  )
  loc_type <- api$create_localization_type(
    project = project_id,
    localization_type_spec = list(
      name = "Test Boxes",
      dtype = "box",
      media_types = c(img_type$id),
      attribute_types = list(
        list(name = "species", dtype = "string", default = "unknown"),
        list(name = "confidence", dtype = "float", default = 0.0),
        list(name = "verified", dtype = "bool", default = FALSE),
        list(name = "observed_at", dtype = "datetime", use_current = TRUE),
        list(name = "position", dtype = "geopos", default = c(-71.06, 42.36))
      )
    )
  )

  # 2. Upload image via presigned URL, verify download_media & get_frame
  img_src <- make_tiny_png(withr::local_tempfile(fileext = ".png"))
  upload_res <- upload_media(api, type_id = img_type$id, path = img_src, section = "Integration", progress = FALSE)
  media_id <- upload_res$id[[1L]]
  expect_true(is.numeric(media_id) && media_id > 0)

  media_obj <- api$get_media(id = media_id)
  expect_equal(media_obj$id, media_id)

  img_dst <- withr::local_tempfile(fileext = ".png")
  download_media(api, media_obj, out_path = img_dst, progress = FALSE)
  expect_equal(unname(tools::md5sum(img_dst)), unname(tools::md5sum(img_src)))

  frame_path <- api$get_frame(id = media_id, frames = c(0L))
  withr::defer(unlink(frame_path))
  expect_true(file.exists(frame_path) && file.info(frame_path)$size > 0)

  # 3. Bulk create localizations via chunked_create() and paginate + filter back
  versions <- api |> tator_get_version_list(project = project_id)
  version_id <- versions[[1L]]$id
  specs <- lapply(seq_len(12L), function(i) {
    list(
      type = loc_type$id,
      media_id = media_id,
      version = version_id,
      frame = 0L,
      x = 0.1,
      y = 0.1,
      width = 0.2,
      height = 0.2,
      attributes = list(
        species = if (i %% 2L == 0L) "Cod" else "Haddock",
        confidence = i / 12,
        verified = (i %% 2L == 0L),
        position = c(-71.06, 42.36)
      )
    )
  })

  chunk_res <- chunked_create(
    api$create_localization_list,
    project = project_id,
    body = specs,
    chunk_size = 5L,
    progress = FALSE
  )
  created_ids <- unlist(lapply(chunk_res, function(r) r$id))
  expect_equal(length(created_ids), 12L)

  locs_df <- paginate_all(
    api,
    "get_localization_list",
    project = project_id,
    batch_size = 5L,
    filter = tator_filter(species == "Cod", confidence >= 0.5),
    as_df = TRUE,
    progress = FALSE
  )
  expect_equal(nrow(locs_df), 4L)
  expect_true(all(locs_df$species == "Cod"))
  expect_s3_class(locs_df$observed_at, "POSIXct")

  # 4. Attachment & TemporaryFile round-trips
  att_src <- withr::local_tempfile(fileext = ".txt")
  writeLines("tator-r attachment test payload", att_src)
  upload_attachment(api, media = media_id, path = att_src, name = "notes.txt", progress = FALSE)
  media_with_att <- api$get_media(id = media_id)
  att_dst <- withr::local_tempfile(fileext = ".txt")
  download_attachment(api, media_with_att, out_path = att_dst, name = "notes.txt", progress = FALSE)
  expect_equal(unname(tools::md5sum(att_dst)), unname(tools::md5sum(att_src)))

  tf_created <- upload_temporary_file(api, project = project_id, path = att_src, name = "temp.txt", hours = 1L, progress = FALSE)
  tf_obj <- api$get_temporary_file(id = tf_created$id)
  tf_dst <- withr::local_tempfile(fileext = ".txt")
  download_temporary_file(api, tf_obj, out_path = tf_dst, progress = FALSE)
  expect_equal(unname(tools::md5sum(tf_dst)), unname(tools::md5sum(att_src)))
})
