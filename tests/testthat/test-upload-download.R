test_that("tator_md5sum matches tator-py salted MD5 algorithm", {
  tf <- withr::local_tempfile(fileext = ".bin")
  payload <- charToRaw("hello tator")
  writeBin(payload, tf)

  # Expected: md5(md5("hello tator") + "11")
  first_md5 <- unname(tools::md5sum(tf))
  expected_file <- withr::local_tempfile()
  writeBin(charToRaw(paste0(first_md5, "11")), expected_file)
  expected <- unname(tools::md5sum(expected_file))

  expect_equal(tator_md5sum(tf), expected)
})

test_that("upload_media performs single-part presigned upload for images and videos (with Azure SAS header)", {
  api <- make_mock_api()
  img_file <- withr::local_tempfile(fileext = ".jpg")
  writeBin(as.raw(1:64), img_file)
  vid_file <- withr::local_tempfile(fileext = ".mp4")
  writeBin(as.raw(1:128), vid_file)

  seen_calls <- list()
  httr2::with_mocked_responses(
    function(req) {
      seen_calls[[length(seen_calls) + 1L]] <<- list(
        method = req$method,
        url = req$url,
        blob_header = req$headers[["x-ms-blob-type"]]
      )
      if (grepl("/rest/MediaType/", req$url)) {
        json_response(list(id = 7L, project = 42L))
      } else if (grepl("/rest/UploadInfo/", req$url)) {
        json_response(list(
          urls = list("https://storage.example/upload/obj?sig=azuretoken"),
          key = "42/obj",
          upload_id = "uid-1"
        ))
      } else if (grepl("storage\\.example/upload", req$url)) {
        httr2::response(200L, headers = list(ETag = '"etag-1"'))
      } else if (grepl("/rest/DownloadInfo/", req$url)) {
        json_response(list(list(key = "42/obj", url = "https://storage.example/dl/obj")))
      } else if (grepl("/rest/Medias/42", req$url)) {
        json_response(list(id = list(501L), message = "Image created"), status = 201L)
      } else if (grepl("/rest/Transcode/42", req$url)) {
        json_response(list(message = "Transcode started"), status = 201L)
      } else {
        stop("Unexpected URL: ", req$url)
      }
    },
    {
      res_img <- upload_media(api, type_id = 7L, path = img_file, progress = FALSE)
      expect_equal(res_img$id, 501L)

      res_vid <- upload_media(api, type_id = 7L, path = vid_file, progress = FALSE)
      expect_equal(res_vid$message, "Transcode started")
    }
  )

  put_calls <- Filter(function(x) x$method == "PUT", seen_calls)
  expect_equal(length(put_calls), 2L)
  expect_equal(put_calls[[1L]]$blob_header, "BlockBlob")
})

test_that("upload_file_parts handles multipart uploads and calls complete_upload with sorted parts", {
  api <- make_mock_api()
  f <- withr::local_tempfile(fileext = ".bin")
  writeBin(as.raw(seq_len(25L)), f)

  completion_payload <- NULL
  httr2::with_mocked_responses(
    function(req) {
      if (grepl("/rest/UploadInfo/", req$url)) {
        json_response(list(
          urls = list(
            "https://s3.example/part1",
            "https://s3.example/part2",
            "https://s3.example/part3"
          ),
          key = "1/big.bin",
          upload_id = "up-123"
        ))
      } else if (grepl("s3\\.example/part([0-9]+)", req$url)) {
        pnum <- sub("^.*part([0-9]+)$", "\\1", req$url)
        httr2::response(200L, headers = list(ETag = paste0('"etag-', pnum, '"')))
      } else if (grepl("/rest/UploadCompletion/", req$url)) {
        completion_payload <<- jsonlite::fromJSON(req_body_text(req), simplifyVector = FALSE)
        json_response(list(message = "Completed"))
      } else {
        stop("Unexpected URL: ", req$url)
      }
    },
    {
      # Force sequential batch_size = 1 so mocked responses work deterministically across httr2
      info <- tator:::upload_file_parts(
        api,
        project = 1L,
        path = f,
        chunk_size = 10L,
        max_workers = 1L,
        retry_delay = 0,
        progress = FALSE
      )
      expect_equal(info$key, "1/big.bin")
    }
  )

  expect_equal(completion_payload$upload_id, "up-123")
  expect_equal(length(completion_payload$parts), 3L)
  expect_equal(completion_payload$parts[[1L]]$PartNumber, 1L)
  expect_equal(completion_payload$parts[[2L]]$ETag, '"etag-2"')
  expect_equal(completion_payload$parts[[3L]]$PartNumber, 3L)
})

test_that("upload_attachment, upload_temporary_file, and upload_generic_file call expected endpoints", {
  api <- make_mock_api()
  f <- withr::local_tempfile(fileext = ".txt")
  writeLines("hello attachment", f)

  httr2::with_mocked_responses(
    function(req) {
      if (grepl("/rest/Media/10$", req$url)) {
        json_response(list(id = 10L, project = 3L))
      } else if (grepl("/rest/FileType/9$", req$url)) {
        json_response(list(id = 9L, project = 3L))
      } else if (grepl("/rest/Files/3$", req$url)) {
        json_response(list(id = 88L, message = "created"), status = 201L)
      } else if (grepl("/rest/File/88$", req$url) && req$method == "PATCH") {
        json_response(list(message = "updated"))
      } else if (grepl("/rest/File/88$", req$url) && req$method == "GET") {
        json_response(list(id = 88L, path = "3/file.txt", name = "notes.txt"))
      } else if (grepl("/rest/UploadInfo/", req$url)) {
        json_response(list(urls = list("https://s3.example/one"), key = "3/file.txt", upload_id = "u"))
      } else if (grepl("s3\\.example/one", req$url)) {
        httr2::response(200L, headers = list(ETag = '"e1"'))
      } else if (grepl("/rest/DownloadInfo/", req$url)) {
        json_response(list(list(key = "3/file.txt", url = "https://s3.example/dl")))
      } else if (grepl("/rest/AuxiliaryFiles/10", req$url)) {
        json_response(list(message = "Attachment created"), status = 201L)
      } else if (grepl("/rest/TemporaryFiles/3", req$url)) {
        json_response(list(id = 77L, message = "Temp created"), status = 201L)
      } else {
        stop("Unexpected URL: ", req$url)
      }
    },
    {
      a <- upload_attachment(api, media = 10L, path = f, progress = FALSE)
      expect_equal(a$message, "Attachment created")

      tf_res <- upload_temporary_file(api, project = 3L, path = f, progress = FALSE)
      expect_equal(tf_res$id, 77L)

      gf_res <- upload_generic_file(api, file_type = 9L, path = f, description = "desc", name = "notes.txt", progress = FALSE)
      expect_equal(gf_res$id, 88L)
      expect_equal(gf_res$path, "3/file.txt")
    }
  )
})

test_that("download_media selects best quality/codec and streams presigned downloads without leaking auth to S3", {
  api <- make_mock_api()
  media <- structure(
    list(
      id = 5L,
      project = 1L,
      media_files = list(
        streaming = list(
          list(path = "s3/key_360_h264.mp4", codec = "h264", resolution = c(360L, 640L)),
          list(path = "s3/key_720_hevc.mp4", codec = "hevc", resolution = c(720L, 1280L)),
          list(path = "s3/key_720_h264.mp4", codec = "h264", resolution = c(720L, 1280L))
        ),
        attachment = list(
          list(path = "s3/att1.csv", name = "first.csv"),
          list(path = "s3/att2.csv", name = "second.csv")
        )
      )
    ),
    class = c("Media", "tator_object", "list")
  )

  requested_keys <- character(0L)
  s3_auth_header <- NULL
  out_vid <- withr::local_tempfile(fileext = ".mp4")
  out_att <- withr::local_tempfile(fileext = ".csv")

  httr2::with_mocked_responses(
    function(req) {
      if (grepl("/rest/DownloadInfo/", req$url)) {
        body <- jsonlite::fromJSON(req_body_text(req), simplifyVector = FALSE)
        k <- body$keys[[1L]]
        requested_keys <<- c(requested_keys, k)
        json_response(list(list(key = k, url = paste0("https://s3.example/presigned/", k))))
      } else if (grepl("s3\\.example/presigned/", req$url)) {
        s3_auth_header <<- req$headers[["Authorization"]]
        httr2::response(200L, body = charToRaw("FILEDATA"))
      } else {
        stop("Unexpected URL: ", req$url)
      }
    },
    {
      download_media(api, media, out_vid, quality = 720L, media_type = "streaming", codec_or_mime = "h264", progress = FALSE)
      download_attachment(api, media, out_att, name = "second.csv", progress = FALSE)
    }
  )

  expect_equal(requested_keys, c("s3/key_720_h264.mp4", "s3/att2.csv"))
  expect_null(s3_auth_header)
  expect_equal(readLines(out_vid, warn = FALSE), "FILEDATA")
  expect_equal(readLines(out_att, warn = FALSE), "FILEDATA")
})
