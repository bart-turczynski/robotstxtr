# parse_inventory_v1() on edge bytes: its argument checks, the key of a line
# read as the parser reads it (a BOM on line 1 skipped, a comment cut, no
# colon), and Bing's matched value, which upper-cases a lower-case escape
# and holds none for a value with a NUL.

test_that("the body is raw and the readers are reader ids", {
  expect_error(parse_inventory_v1("User-agent: *"), "`body` must be a raw",
               class = "robotstxtr_invalid_inventory_body")
  for (bad in list(character(), NA_character_, "altavista")) {
    expect_error(parse_inventory_v1(raw(0), bad),
                 "`readers` must hold reader ids",
                 class = "robotstxtr_invalid_reader")
  }
})

test_that("an other line's key is read as the parser reads it", {
  body <- c(as.raw(c(0xef, 0xbb, 0xbf)),
            charToRaw("Sitemap: https://e.com/s.xml\nBaz: y # c\nQux z\n"))
  o <- parse_inventory_v1(body, "google")$other_lines
  expect_identical(o$type, c("sitemap", "unknown", "unknown"))
  expect_identical(vapply(o$name_raw, rawToChar, ""),
                   c("Sitemap", "Baz", "Qux"))
  expect_identical(vapply(o$value_raw, rawToChar, ""),
                   c("https://e.com/s.xml", "y", "z"))
})

test_that("Bing's matched value upper-cases escapes and skips a NUL value", {
  body <- c(charToRaw("User-agent: *\nDisallow: /a%2fb\nDisallow: /n"),
            as.raw(0), charToRaw("x\nAllow: /c\n"))
  r <- parse_inventory_v1(body, c("bing", "google"))$rules
  expect_identical(r$value_matched[r$reader_view == "bing"],
                   c("/a%2Fb", NA, "/c"))
  expect_identical(r$value_matched[r$reader_view == "google"],
                   c("/a%2Fb", "/n", "/c"))
})
