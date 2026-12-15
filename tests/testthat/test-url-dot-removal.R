# RFC 3986 section 5.2.4 remove_dot_segments, on raw bytes: each of the
# algorithm's steps A to E, the section's two worked examples, and `%2e`,
# which is no dot.

test_that("remove_dot_segments follows RFC 3986 section 5.2.4", {
  rds <- function(x) rawToChar(remove_dot_segments_v1(charToRaw(x)))
  cases <- c(
    "/a/b/c/./../../g" = "/a/g", "mid/content=5/../6" = "mid/6",
    "../a" = "a", "./a" = "a", "/./a" = "/a", "/a/." = "/a/",
    "/a/b/../c" = "/a/c", "/a/b/.." = "/a/", "/../a" = "/a", "/.." = "/",
    "." = "", ".." = "", "/a/%2e/b" = "/a/%2e/b", "/a//b" = "/a//b"
  )
  for (input in names(cases)) {
    expect_identical(rds(input), cases[[input]], label = input)
  }
  expect_identical(remove_dot_segments_v1(raw(0)), raw(0))
})

test_that("url_normalization is one of the published modes", {
  expect_identical(validate_url_normalization_v1("whatwg"), "whatwg")
  for (bad in list(NA_character_, c("rfc3986", "none"), "RFC3986", 1)) {
    expect_error(validate_url_normalization_v1(bad),
                 "`url_normalization` must be one of",
                 class = "robotstxtr_invalid_url_normalization")
  }
})
