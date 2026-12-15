# The Content-Type header's grammar (RFC 9110 sections 8.3 and 5.6): quoted
# strings and their quoted-pairs, empty and nameless parameters, repeated
# charsets and a list of types, each read plain and as a compressed body's
# header.

ct_rows <- function(header, compressed = FALSE) {
  body <- charToRaw("User-agent: *\nDisallow: /\n")
  r <- content_type_diagnostics("s", header, body, "utf8", compressed)
  data.frame(code = vapply(r, `[[`, "", "code"),
             message = vapply(r, `[[`, "", "message"))
}

test_that("well-formed quoted and empty parameters raise no row", {
  for (header in c('text/plain; charset="utf\\-8"',
                   "text/plain;;charset=utf-8")) {
    for (compressed in c(FALSE, TRUE)) {
      expect_identical(nrow(ct_rows(header, compressed)), 0L, label = header)
    }
  }
})

test_that("a broken quoted string or parameter is malformed", {
  for (header in c('text/plain; charset="utf-8', 'text/plain; charset="a\\',
                   'text/plain; charset="\001"', "text/plain; charset=",
                   "text/plain; =x", 'text/plain; charset=""x')) {
    for (compressed in c(FALSE, TRUE)) {
      r <- ct_rows(header, compressed)
      expect_identical(r$code, "content_type_malformed", label = header)
      expect_match(r$message, paste(
        "It is not one type/subtype media type with name=value parameters",
        "(RFC 9110 section 8.3.1)."
      ), fixed = TRUE)
    }
  }
  r <- ct_rows("text/plain, text/html")
  expect_match(r$message, "It holds a comma outside a quoted string",
               fixed = TRUE)
})

test_that("an empty or unknown charset names what the header declares", {
  r <- ct_rows('text/plain; charset=""')
  expect_identical(r$code, "content_type_charset_unsupported")
  expect_match(r$message, paste(
    "declares an empty charset. Declare charset=utf-8 (RFC 9309 section",
    "2.3); the body is read as UTF-8 either way."
  ), fixed = TRUE)
  r <- ct_rows('text/plain; charset=""', compressed = TRUE)
  expect_match(r$message, paste(
    "declares an empty charset, not charset=utf-8, which RFC 9309 section",
    "2.3 asks for."
  ), fixed = TRUE)
  r <- ct_rows('text/plain; charset="x\\"y"', compressed = TRUE)
  expect_match(r$message, "declares charset x\"y, not charset=utf-8",
               fixed = TRUE)
})

test_that("another media type or a repeated charset is named", {
  for (compressed in c(FALSE, TRUE)) {
    r <- ct_rows("text/html; charset=utf-8", compressed)
    expect_identical(r$code, "content_type_not_text_plain")
    expect_match(r$message, "is text/html, not text/plain", fixed = TRUE)
    r <- ct_rows("text/plain; charset=utf-8; charset=latin1", compressed)
    expect_identical(r$code, "content_type_charset_unsupported")
    expect_match(r$message, "declares charset more than once", fixed = TRUE)
    expect_match(r$message, "Declare charset=utf-8 once (RFC 9309 section 2.3)",
                 fixed = TRUE)
  }
})
