# Sitemap values whose path holds an escaped whitespace byte: a valid URL
# (RFC 3986 section 2.1 percent-encoding), so it draws an info note, never
# invalid_sitemap_url, and the host checks outrank it.

sm_codes <- function(value) {
  body <- paste0("User-agent: *\nAllow: /\nSitemap: ", value, "\n")
  d <- robots_validate_text(body)$diagnostics
  d[d$line == 3L, , drop = FALSE]
}

sm_sitemap_codes <- function(rows) {
  grep("sitemap", rows$code, value = TRUE, fixed = TRUE)
}

test_that("an escaped space in the path draws one info note", {
  rows <- sm_codes("https://example.com/a%20b.xml")
  expect_identical(sm_sitemap_codes(rows), "sitemap_escaped_whitespace")
  note <- rows[rows$code == "sitemap_escaped_whitespace", ]
  expect_identical(note$severity, "info")
  expect_identical(
    note$message,
    paste0("Sitemap URL path holds an escaped space ('%20'). It is a valid ",
           "URL, but a space in a sitemap URL is unusual and often left ",
           "from a file name; check the URL is intended.")
  )
  # The note is info, so it leaves the status alone.
  v <- robots_validate_text(
    "User-agent: *\nAllow: /\nSitemap: https://example.com/a%20b.xml\n"
  )
  expect_identical(v$documents$validation_status, "valid")
})

test_that("a raw space stays invalid_sitemap_url, with no note", {
  rows <- sm_codes("https://example.com/a b.xml")
  expect_identical(sm_sitemap_codes(rows), "invalid_sitemap_url")
})

test_that("each escaped whitespace byte is named, hex in either case", {
  cases <- c(
    "https://example.com/a%09b.xml" = "escaped tab ('%09')",
    "https://example.com/a%0ab.xml" = "escaped line feed ('%0a')",
    "https://example.com/a%0Bb.xml" = "escaped vertical tab ('%0B')",
    "https://example.com/a%0cb.xml" = "escaped form feed ('%0c')",
    "https://example.com/a%0Db.xml" = "escaped carriage return ('%0D')",
    "https://example.com/sitemap.xml%20" = "escaped space ('%20')",
    "https://example.com/a%0Ab%20c%09.xml" = "escaped line feed ('%0A')"
  )
  for (value in names(cases)) {
    rows <- sm_codes(value)
    expect_identical(sm_sitemap_codes(rows), "sitemap_escaped_whitespace",
                     label = value)
    note <- rows$message[rows$code == "sitemap_escaped_whitespace"]
    expect_true(grepl(cases[[value]], note, fixed = TRUE), label = value)
  }
})

test_that("escapes outside the path, or of other bytes, draw no note", {
  for (value in c(
    "https://example.com/s.xml?q=a%20b",
    "https://example.com/s.xml#a%20b",
    "https://example.com/s.xml?%0A",
    "https://a%20b@example.com/s.xml",
    "https://example.com/a%2520b.xml",
    "https://example.com/a%2Bb.xml",
    "https://example.com/a+b.xml",
    "https://example.com/a%C2%A0b.xml",
    "https://example.com/a%2b.xml",
    "https://example.com/sitemap.xml"
  )) {
    expect_length(sm_sitemap_codes(sm_codes(value)), 0L)
  }
})

test_that("the host findings outrank the note", {
  rows <- sm_codes("http://localhost/a%20b.xml")
  expect_identical(sm_sitemap_codes(rows), "sitemap_internal_host")

  sm_fetch <- function(sitemap) {
    local_fake_ssrfr(function(req) {
      fake_response(
        200L, url = req$url,
        body = paste0("User-agent: *\nAllow: /\nSitemap: ", sitemap, "\n")
      )
    })
    d <- robots_validate_url("https://example.com/robots.txt")$diagnostics
    grep("sitemap", d$code, value = TRUE, fixed = TRUE)
  }
  expect_identical(sm_fetch("https://other.org/a%20b.xml"),
                   "sitemap_cross_site")
  expect_identical(sm_fetch("https://www.example.com/a%20b.xml"),
                   "sitemap_escaped_whitespace")
})

test_that("edge values keep at most one Sitemap finding", {
  expect_identical(sm_sitemap_codes(sm_codes("")), "empty_sitemap_value")
  expect_identical(sm_sitemap_codes(sm_codes("ftp://example.com/a%20b.xml")),
                   "sitemap_escaped_whitespace")
  expect_identical(sm_sitemap_codes(sm_codes("gopher://example.com/a%20b")),
                   "unsupported_sitemap_scheme")
  # A long value: the message names the escape, never the value.
  long <- paste0("https://example.com/", strrep("a", 5000L), "%20.xml")
  rows <- sm_codes(long)
  expect_identical(sm_sitemap_codes(rows), "sitemap_escaped_whitespace")
  expect_lt(nchar(rows$message[rows$code == "sitemap_escaped_whitespace"]),
            200L)
  # A byte that is not valid UTF-8 before the escape.
  body <- c(charToRaw("User-agent: *\nAllow: /\nSitemap: https://example.com/"),
            as.raw(0xe9), charToRaw("%20.xml\n"))
  d <- robots_validate_text(body)$diagnostics
  expect_lte(length(grep("sitemap", d$code[d$line == 3L], fixed = TRUE)), 1L)
})

test_that("the batch, scalar and fallback paths agree", {
  values <- c("https://example.com/a%20b.xml", "https://example.com/s.xml",
              "http://localhost/a%20b.xml", "https://example.com/a%0Db?x",
              "https://example.com/s.xml?a%20b", "/relative%20.xml")
  scalar <- lapply(values, sitemap_value_diagnostic)
  expect_identical(sitemap_value_diagnostics(values), scalar)
  expect_identical(scalar[[1L]]$code, "sitemap_escaped_whitespace")
  expect_identical(scalar[[4L]]$code, "sitemap_escaped_whitespace")
  expect_null(scalar[[5L]])
  # A batch parse that throws sends every value down the scalar path.
  local_mocked_bindings(sitemap_parse_batch = function(values) stop("boom"))
  expect_identical(sitemap_value_diagnostics(values), scalar)
  rows <- sm_codes("https://example.com/a%20b.xml")
  expect_identical(sm_sitemap_codes(rows), "sitemap_escaped_whitespace")
})
