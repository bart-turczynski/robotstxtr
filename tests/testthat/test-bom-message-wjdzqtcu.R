# ROBO-wjdzqtcu: the byte_order_mark row for a leading UTF-8 BOM. It stays one
# warning on line 1, once per file, only for the full three-byte mark. These
# tests pin where the row appears and what it says. Fixtures are synthetic.

wj_bom <- as.raw(c(0xef, 0xbb, 0xbf))

wj_body <- function(...) {
  c(wj_bom, charToRaw(paste0(paste(c(...), collapse = "\n"), "\n")))
}

wj_rows <- function(body, code = "byte_order_mark") {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == code, , drop = FALSE]
}

wj_old <- paste0("A UTF-8 byte-order mark is present; the Google-compatible ",
                 "parser skips it.")

expect_bom_row <- function(body, message) {
  rows <- wj_rows(body)
  expect_identical(nrow(rows), 1L)
  expect_identical(rows$line, 1L)
  expect_identical(rows$severity, "warning")
  expect_identical(rows$directive, NA_character_)
  expect_identical(rows$message, message)
}

test_that("a BOM before a User-agent line gets one warning on line 1", {
  expect_bom_row(wj_body("User-agent: *", "Disallow: /private"), wj_old)
})

test_that("a BOM before a comment line gets one warning on line 1", {
  expect_bom_row(wj_body("# comment", "User-agent: *", "Disallow: /p"),
                 wj_old)
})

test_that("a BOM before a Sitemap line gets one warning on line 1", {
  expect_bom_row(wj_body("Sitemap: https://example.com/s.xml"), wj_old)
})

test_that("a BOM before an Allow or Disallow line gets one warning", {
  expect_bom_row(wj_body("Disallow: /p", "User-agent: *"), wj_old)
  expect_bom_row(wj_body("Allow: /p", "User-agent: *"), wj_old)
})

test_that("a BOM before an unknown or blank line gets one warning", {
  expect_bom_row(wj_body("Crawl-delay: 5", "User-agent: *", "Disallow: /p"),
                 wj_old)
  expect_bom_row(wj_body("", "User-agent: *", "Disallow: /p"), wj_old)
})

test_that("a BOM before stacked User-agent lines gets one warning", {
  expect_bom_row(
    wj_body("User-agent: *", "User-agent: bingbot", "Disallow: /p"), wj_old
  )
})

test_that("a doubled BOM keeps one row and its misplaced row beside it", {
  body <- c(wj_bom, wj_body("User-agent: *", "Disallow: /p"))
  expect_bom_row(body, wj_old)
  misplaced <- wj_rows(body, "misplaced_byte_order_mark")
  expect_identical(nrow(misplaced), 1L)
  expect_identical(misplaced$line, 1L)
  expect_identical(misplaced$directive, "user-agent")
  expect_true(startsWith(
    misplaced$message,
    "A UTF-8 byte-order mark starts this line; the Google-compatible parser "
  ))
})

test_that("a BOM-only body gets the row beside no_rules", {
  d <- robots_validate_text(wj_bom)$diagnostics
  expect_identical(d$code, c("byte_order_mark", "no_rules"))
  expect_bom_row(wj_bom, wj_old)
})

test_that("a BOM before invalid UTF-8 or a NUL on line 1 keeps the row", {
  invalid <- c(wj_bom, charToRaw("User-agent: *"), as.raw(0xff),
               charToRaw("\nDisallow: /p\n"))
  expect_bom_row(invalid, wj_old)
  nul <- c(wj_bom, charToRaw("User-agent: *"), as.raw(0),
           charToRaw("x\nDisallow: /p\n"))
  expect_bom_row(nul, wj_old)
})

test_that("character input with U+FEFF first gets the same row", {
  expect_bom_row(paste0("﻿", "User-agent: *\nDisallow: /p\n"), wj_old)
})

test_that("no full BOM, no row", {
  expect_identical(
    nrow(wj_rows(charToRaw("User-agent: *\nDisallow: /p\n"))), 0L
  )
  partial <- c(as.raw(c(0xef, 0xbb)), charToRaw("User-agent: *\n"))
  expect_identical(nrow(wj_rows(partial)), 0L)
})

test_that("a body cut at max_bytes keeps the row of its leading BOM", {
  body <- c(wj_bom, charToRaw(paste0("User-agent: *\n",
                                     strrep("Disallow: /x\n", 20L))))
  local_fake_ssrfr(function(req) fake_response(200L, url = req$url,
                                               body = body))
  d <- robots_validate_url("http://example.com/page",
                           max_bytes = 60L)$diagnostics
  rows <- d[d$code == "byte_order_mark", , drop = FALSE]
  expect_identical(nrow(rows), 1L)
  expect_identical(rows$message, wj_old)
  expect_true("body_truncated" %in% d$code)
})

test_that("Google skips the BOM and the bing backend keeps it", {
  body <- paste0("﻿", "User-agent: *\nDisallow: /private\n")
  url <- "https://example.com/private"
  google <- robots_evaluate_text_v1(body, url, "bingbot", "google",
                                    "google")$results
  expect_identical(google$url_decision, "disallow")
  bing <- robots_evaluate_text_v1(body, url, "bingbot", "bing",
                                  "bing")$results
  expect_identical(bing$url_decision, "allow")
})
