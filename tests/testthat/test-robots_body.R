# robots_body(): preview or extract one stored robots.txt body from a
# robots_decisions object, by its documented contract: a single source is
# chosen by default, several need `source_id`, a preview is the first `n`
# bytes rendered as UTF-8 or marked "bytes", and `raw = TRUE` returns the
# stored raw vector unchanged.

rb_body <- "user-agent: *\ndisallow: /x"

rb_text <- function(body = rb_body) {
  allowed_by_robots_text(body, "http://a/x", "b")
}

# Two fetched sources, one per origin, through the public URL facade.
rb_two_sources <- function() {
  router <- fake_router(list(
    "http://one.test/robots.txt" = function(req) {
      fake_response(200L, body = "first body")
    },
    "http://two.test/robots.txt" = function(req) {
      fake_response(200L, body = "second body")
    }
  ))
  local_fake_ssrfr(router$handler, env = parent.frame())
  allowed_by_robots_url(c("http://one.test/x", "http://two.test/x"), "b")
}

# --- Preview ----------------------------------------------------------------

test_that("the default preview is the first 20 bytes as text", {
  out <- robots_body(rb_text())
  expect_type(out, "character")
  expect_length(out, 1L)
  expect_identical(out, "user-agent: *\ndisall")
  expect_identical(nchar(out, type = "bytes"), 20L)
})

test_that("n limits the preview; past the end it is the whole body", {
  expect_identical(robots_body(rb_text(), n = 10), "user-agent")
  expect_identical(robots_body(rb_text("user-agent: *"), n = 1000),
                   "user-agent: *")
  long <- paste(rep("user-agent: *\ndisallow: /very-long-path", 20),
                collapse = "\n")
  expect_identical(robots_body(rb_text(long), n = Inf), long)
})

test_that("a preview counts bytes, not characters", {
  # "café" is five bytes: a four-byte preview stops inside the e-acute
  # and is no longer valid UTF-8, so it is marked "bytes".
  x <- rb_text("café")
  expect_identical(robots_body(x, n = 5), "café")
  expect_identical(Encoding(robots_body(x, n = 5)), "UTF-8")
  four <- robots_body(x, n = 4)
  expect_identical(charToRaw(four), as.raw(c(0x63, 0x61, 0x66, 0xc3)))
  expect_identical(Encoding(four), "bytes")
})

test_that("invalid UTF-8 renders without error, marked bytes", {
  bytes <- as.raw(c(0xff, 0xfe, 0x41))
  x <- allowed_by_robots_text(bytes, "http://a/x", "b")
  out <- expect_no_error(robots_body(x))
  expect_identical(Encoding(out), "bytes")
  expect_identical(charToRaw(out), bytes)
  expect_identical(robots_body(x, raw = TRUE), bytes)
})

test_that("a NUL byte survives in the raw body", {
  body <- c(charToRaw("user-agent: *\ndisallow: /a"), as.raw(0L),
            charToRaw("b\n"))
  x <- allowed_by_robots_text(body, "http://a/x", "b")
  expect_identical(robots_body(x, raw = TRUE), body)
})

# --- Raw extraction ---------------------------------------------------------

test_that("raw = TRUE returns the stored vector byte for byte, ignoring n", {
  x <- rb_text()
  out <- robots_body(x, raw = TRUE)
  expect_type(out, "raw")
  expect_identical(out, x$robots$body[[1L]])
  expect_identical(out, charToRaw(rb_body))
  expect_identical(robots_body(x, n = 3, raw = TRUE), charToRaw(rb_body))
})

# --- Source selection -------------------------------------------------------

test_that("one source is chosen by default; several need a source_id", {
  x <- rb_two_sources()
  ids <- x$robots$source_id
  expect_length(ids, 2L)
  bodies <- vapply(ids, function(id) robots_body(x, source_id = id, n = Inf),
                   character(1L), USE.NAMES = FALSE)
  expect_identical(bodies, c("first body", "second body"))
  expect_identical(robots_body(x, source_id = ids[[2L]], raw = TRUE),
                   charToRaw("second body"))
  expect_error(robots_body(x), class = "robotstxtr_ambiguous_source")
  expect_error(robots_body(x), class = "robotstxtr_error")
  expect_identical(robots_body(rb_text(), source_id = "supplied", n = 4),
                   "user")
})

test_that("a result without any file says that it has none (#147)", {
  x <- allowed_by_robots_url("not-a-url", "b")
  expect_identical(nrow(x$robots), 0L)
  for (id in list(NULL, "robots_1")) {
    expect_error(robots_body(x, source_id = id), "holds no robots.txt file",
                 class = "robotstxtr_no_source")
  }
})

test_that("an unknown source_id is a package error", {
  expect_error(robots_body(rb_text(), source_id = "nope"),
               class = "robotstxtr_unknown_source")
})

test_that("a source that stored no body previews as NA and extracts NULL", {
  # A refused loopback fetch is decided before any request and stores no
  # body (RFC 6890).
  x <- allowed_by_robots_url("http://127.0.0.1/x", "b")
  expect_identical(x$robots$fetch_outcome, "ssrf_blocked")
  expect_identical(robots_body(x), NA_character_)
  expect_identical(robots_body(x, n = Inf), NA_character_)
  expect_null(robots_body(x, raw = TRUE))
})

# --- Argument validation ----------------------------------------------------

test_that("invalid n, raw, source_id and object arguments are refused", {
  x <- rb_text()
  for (n in list(0, -1, c(1, 2), NA_real_, "5")) {
    expect_error(robots_body(x, n = n), class = "robotstxtr_invalid_n")
  }
  for (raw in list(NA, c(TRUE, FALSE), "yes")) {
    expect_error(robots_body(x, raw = raw), class = "robotstxtr_invalid_raw")
  }
  for (id in list("", NA_character_, c("a", "b"))) {
    expect_error(robots_body(x, source_id = id),
                 class = "robotstxtr_invalid_source_id")
  }
  expect_error(robots_body(list()), class = "robotstxtr_invalid_object")
  expect_error(robots_body(robots_evaluate_text_v1(rb_body, "http://a/x",
                                                   "b", "google", "google")),
               class = "robotstxtr_invalid_object")
})
