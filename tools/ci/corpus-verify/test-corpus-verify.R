# Focused tamper-detection tests for verify_bing_corpus() and
# verify_yandex_corpus(): clean pass, modified body_sha256 digest value,
# tampered body file byte, and missing cases.json.

cv_copy_corpus <- function(src) {
  dst <- tempfile("corpus-verify-")
  dir.create(dst, recursive = TRUE)
  file.copy(
    list.files(src, full.names = TRUE),
    dst,
    recursive = TRUE
  )
  dst
}

cv_check_tamper <- function(src, verify_fn, label) {
  expect_true(nzchar(src), info = label)
  expect_true(dir.exists(src), info = label)

  clean <- cv_copy_corpus(src)
  on.exit(unlink(clean, recursive = TRUE), add = TRUE)
  res <- verify_fn(clean)
  expect_true(res$ok, info = paste(label, "clean"))

  # 1. Tamper the hex value of body_sha256 (not the JSON key name).
  cases_path <- file.path(clean, "cases.json")
  orig_cases <- readLines(cases_path, warn = FALSE)
  idx <- grep('"body_sha256"', orig_cases, fixed = TRUE)[[1L]]
  tampered <- orig_cases
  tampered[[idx]] <- sub(
    '("body_sha256":\\s*")([0-9a-f]{4})',
    "\\1ffff",
    tampered[[idx]]
  )
  expect_false(identical(tampered[[idx]], orig_cases[[idx]]), info = label)
  writeLines(tampered, cases_path)
  res_sha <- verify_fn(clean)
  expect_false(res_sha$ok, info = paste(label, "sha"))
  expect_true(
    any(grepl("sha256|hash|digest|mismatch", res_sha$errors,
              ignore.case = TRUE)),
    info = paste(label, "sha error:", paste(res_sha$errors, collapse = "; "))
  )

  # 2. Restore cases.json and tamper one byte of the first body file.
  writeLines(orig_cases, cases_path)
  body_files <- list.files(
    file.path(clean, "bodies"), full.names = TRUE
  )
  expect_gt(length(body_files), 0L, label = label)
  raw_b <- readBin(body_files[[1L]], "raw", file.info(body_files[[1L]])$size)
  writeBin(c(raw_b, as.raw(0x20)), body_files[[1L]])
  res_body <- verify_fn(clean)
  expect_false(res_body$ok, info = paste(label, "body"))

  # 3. Missing cases.json fails cleanly.
  unlink(cases_path)
  res_miss <- verify_fn(clean)
  expect_false(res_miss$ok, info = paste(label, "missing"))
}

test_that("verify_bing_corpus passes clean copy and catches tampering", {
  cv_check_tamper(
    system.file("bing-corpus", package = "robotstxtr"),
    robotstxtr:::verify_bing_corpus,
    "bing"
  )
})

test_that("verify_yandex_corpus passes clean copy and catches tampering", {
  cv_check_tamper(
    system.file("yandex-corpus", package = "robotstxtr"),
    robotstxtr:::verify_yandex_corpus,
    "yandex"
  )
})
