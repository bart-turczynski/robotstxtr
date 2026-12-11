# Response fields on the fetch row: Retry-After (RFC 9110 section 10.2.3) and
# the cache fields (RFC 9111 section 5, RFC 9110 sections 8.8 and 12.5.5).
# Each is the final response's value, unparsed; only Retry-After also has a
# number. Scripted at the ssrfr boundary; test-fetch-wire.R reads the same
# fields from a real server, and shows that none is sent back.

cr_fields <- c(
  cache_control = "Cache-Control", age = "Age", date = "Date",
  expires = "Expires", etag = "ETag", last_modified = "Last-Modified",
  vary = "Vary", retry_after = "Retry-After"
)
cr_columns <- names(cr_fields)

cr_row <- function(headers = list(), status = 200L, ...) {
  local_fake_ssrfr(fake_page(status = status, headers = headers))
  robots_fetch("http://a/", ...)$robots
}

cr_values <- function(robots) {
  vapply(robots[cr_columns], identity, character(nrow(robots)))
}

cr_headers <- function(values) {
  stats::setNames(as.list(values), cr_fields[names(values)])
}

# The clock the package reads when a response has no usable Date.
cr_now <- as.double(as.POSIXct("2026-11-05 12:00:00", tz = "UTC"))
cr_local_now <- function(env = parent.frame()) {
  testthat::local_mocked_bindings(
    acquire_now = function() cr_now, .package = "robotstxtr", .env = env
  )
}

# --- Every field, as received -------------------------------------------------

test_that("each field is kept as received, at any final status", {
  # Distinct values, so a field stored in another's column shows. Half are
  # not valid for their field: the row reports, it does not judge.
  sent <- c(cache_control = "max-age=abc", age = "-1",
            date = "Thu, 05 Nov 2026 12:00:00 GMT", expires = "0",
            etag = "\"v1-abc\"", last_modified = "not a date",
            vary = "Accept-Encoding", retry_after = "soon")
  for (status in c(200L, 404L, 503L)) {
    row <- cr_row(cr_headers(sent), status)
    expect_identical(cr_values(row), sent, info = status)
  }
})

test_that("an absent field is NA and an empty one is empty", {
  absent <- stats::setNames(rep(NA_character_, 8L), cr_columns)
  empty <- stats::setNames(rep("", 8L), cr_columns)
  expect_identical(cr_values(cr_row()), absent)
  row <- cr_row(cr_headers(empty))
  expect_identical(cr_values(row), empty)
  expect_identical(row$retry_after_seconds, NA_real_)
})

test_that("a repeated field is one value, joined by a comma", {
  # RFC 9110 section 5.3.
  row <- cr_row(stats::setNames(
    list("max-age=60", "public", "120", "60"),
    c("Cache-Control", "Cache-Control", "Retry-After", "Retry-After")
  ))
  expect_identical(row$cache_control, "max-age=60, public")
  expect_identical(row$retry_after, "120, 60")
  # Two delays are no delay.
  expect_identical(row$retry_after_seconds, NA_real_)
})

test_that("only the final response's fields count", {
  hop <- stats::setNames(rep("5", 8L), cr_columns)
  moved <- function(to) {
    do.call(fake_moved, c(list(to, 302L), cr_headers(hop)))
  }
  local_fake_ssrfr(fake_router(list(
    "http://a/robots.txt" = moved("http://a/end"),
    "http://a/end" = fake_page(),
    "http://b/robots.txt" = moved("http://b/end"),
    "http://b/end" = fake_page(headers = list(ETag = "\"final\"")),
    # No final response: a loop, a failure and a refusal after a hop.
    "http://c/robots.txt" = moved("http://c/robots.txt"),
    "http://d/robots.txt" = moved("http://d/end"),
    "http://d/end" = function(req) fake_failure("timeout"),
    "http://e/robots.txt" = moved("http://10.0.0.1/")
  ))$handler)
  x <- robots_fetch(sprintf("http://%s/", c("a", "b", "c", "d", "e")))$robots
  expect_identical(x$fetch_outcome, c("fetched", "fetched", "redirect_error",
                                      "timeout", "ssrf_blocked"))
  expect_identical(x$etag, c(NA, "\"final\"", NA, NA, NA))
  for (column in setdiff(cr_columns, "etag")) {
    expect_identical(x[[column]], rep(NA_character_, 5L), info = column)
  }
  expect_identical(x$retry_after_seconds, rep(NA_real_, 5L))
})

test_that("an error page over max_bytes has no fields to report", {
  # ssrfr returns no header for it; NA means not available.
  local_fake_ssrfr(fake_page(strrep("x", 64L), 503L,
                             list("Retry-After" = "120", ETag = "\"v\"")))
  row <- robots_fetch("http://a/", max_bytes = 8L)$robots
  expect_identical(row$http_status, 503L)
  expect_identical(unname(cr_values(row)), rep(NA_character_, 8L))
})

test_that("a text has no response, so every field is NA", {
  text <- allowed_by_robots_text("user-agent: *\n", "http://a/", "examplebot")
  v1 <- robots_evaluate_text_v1("user-agent: *\n", "http://a/", "Googlebot",
                                "google", "google")
  for (row in list(text$robots, as_legacy_robots_decisions_v1(v1)$robots)) {
    expect_identical(unname(cr_values(row)), rep(NA_character_, 8L))
    expect_identical(row$retry_after_seconds, NA_real_)
  }
})

# --- Retry-After as seconds ---------------------------------------------------

# With no Date, against the fixed clock: Thu, 05 Nov 2026 12:00:00 GMT.
cr_delays <- list(
  # delay-seconds is digits only, with no upper bound.
  "120" = 120, " \t0 " = 0, "99999999999" = 99999999999,
  # HTTP-date, RFC 9110 section 5.6.7: the fixed form and the two old ones.
  "Thu, 05 Nov 2026 12:02:00 GMT" = 120,
  "Thursday, 05-Nov-26 12:02:00 GMT" = 120,
  "Thu Nov  5 12:02:00 2026" = 120,
  # A date that has passed means now.
  "Thu, 05 Nov 2026 11:00:00 GMT" = 0,
  # A two-digit year more than 50 years ahead is in the last century: one
  # month past the limit is 1976, one hour short of it is 2076.
  "Saturday, 05-Dec-76 12:00:00 GMT" = 0,
  "Thursday, 05-Nov-76 11:00:00 GMT" =
    as.double(as.POSIXct("2076-11-05 11:00:00", tz = "UTC")) - cr_now,
  # Neither form.
  "soon" = NA_real_, "-5" = NA_real_, "1.5" = NA_real_,
  "120 seconds" = NA_real_, "thu, 05 Nov 2026 12:02:00 GMT" = NA_real_,
  "Thu, 31 Feb 2026 12:02:00 GMT" = NA_real_,
  "Thu, 05 Nov 2026 24:00:00 GMT" = NA_real_,
  "Thu, 05 Nov 2026 12:02:00 UTC" = NA_real_
)

test_that("Retry-After is read as seconds from the fetch", {
  cr_local_now()
  for (value in names(cr_delays)) {
    for (status in c(200L, 429L, 503L)) {
      row <- cr_row(list("Retry-After" = value), status)
      expect_identical(row$retry_after, value)
      expect_identical(row$retry_after_seconds, cr_delays[[value]],
                       info = paste(status, value))
    }
  }
})

test_that("a date is relative to the response's own Date, when valid", {
  # A server whose clock is a day ahead still means two minutes.
  cr_local_now()
  row <- cr_row(list("Retry-After" = "Fri, 06 Nov 2026 08:49:37 GMT",
                     Date = "Fri, 06 Nov 2026 08:47:37 GMT"), 503L)
  expect_identical(row$retry_after_seconds, 120)
  row <- cr_row(list("Retry-After" = "Thu, 05 Nov 2026 12:02:00 GMT",
                     Date = "yesterday"), 503L)
  expect_identical(row$retry_after_seconds, 120)
})
