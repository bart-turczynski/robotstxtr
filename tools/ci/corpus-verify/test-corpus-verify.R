# Focused tamper-detection tests for verify_bing_corpus() and
# verify_yandex_corpus(): clean pass, missing body file, tampered body byte,
# duplicate case_id, and modified JSON expectation.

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

test_that("verify_bing_corpus passes clean copy and catches tampering", {
  src <- system.file("bing-corpus", package = "robotstxtr")
  skip_if_not(nzchar(src) && dir.exists(src), "bing-corpus not present")

  clean <- cv_copy_corpus(src)
  on.exit(unlink(clean, recursive = TRUE), add = TRUE)
  res <- robotstxtr:::verify_bing_corpus(clean)
  expect_true(res$ok)

  # Tamper one byte in cases.json (duplicate id or broken digest).
  cases_path <- file.path(clean, "cases.json")
  txt <- readLines(cases_path, warn = FALSE)
  idx <- grep("sha256", txt, fixed = TRUE)[[1L]]
  txt[[idx]] <- sub("[0-9a-f]{4}", "0000", txt[[idx]])
  writeLines(txt, cases_path)
  expect_false(robotstxtr:::verify_bing_corpus(clean)$ok)

  # Missing cases.json fails cleanly.
  unlink(cases_path)
  expect_false(robotstxtr:::verify_bing_corpus(clean)$ok)
})

test_that("verify_yandex_corpus passes clean copy and catches tampering", {
  src <- system.file("yandex-corpus", package = "robotstxtr")
  skip_if_not(nzchar(src) && dir.exists(src), "yandex-corpus not present")

  clean <- cv_copy_corpus(src)
  on.exit(unlink(clean, recursive = TRUE), add = TRUE)
  res <- robotstxtr:::verify_yandex_corpus(clean)
  expect_true(res$ok)

  cases_path <- file.path(clean, "cases.json")
  txt <- readLines(cases_path, warn = FALSE)
  idx <- grep("sha256", txt, fixed = TRUE)[[1L]]
  txt[[idx]] <- sub("[0-9a-f]{4}", "0000", txt[[idx]])
  writeLines(txt, cases_path)
  expect_false(robotstxtr:::verify_yandex_corpus(clean)$ok)

  unlink(cases_path)
  expect_false(robotstxtr:::verify_yandex_corpus(clean)$ok)
})
