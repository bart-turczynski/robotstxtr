# Public legacy URL facade: allowed_by_robots_url().
# Covers RFC 9309 status mapping (200, 404/410 missing_allow, 500/timeout
# fetch_unknown), per-origin fetch reuse, input-validation precedence (URL
# before UA), 512,000-byte default max_bytes window, and row-order stability.

test_that("200, 404/410, 500 and timeout map to legacy decision sources", {
  router <- fake_router(list(
    "http://rules.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /priv\n")
    },
    "http://gone404.test/robots.txt" = function(req) fake_response(404L),
    "http://gone410.test/robots.txt" = function(req) fake_response(410L),
    "http://err500.test/robots.txt" = function(req) fake_response(500L),
    "http://slow.test/robots.txt" = function(req) fake_failure("timeout")
  ))
  local_fake_ssrfr(router$handler)

  urls <- c(
    "http://rules.test/priv/a",
    "http://rules.test/pub",
    "http://gone404.test/any",
    "http://gone410.test/any",
    "http://err500.test/any",
    "http://slow.test/any"
  )
  out <- allowed_by_robots_url(urls, "FooBot")
  expect_s3_class(out, "robots_decisions")
  expect_identical(out$results$allowed, c(FALSE, TRUE, TRUE, TRUE, NA, NA))
  expect_identical(
    out$results$decision_source,
    c("rule_disallow", "default_allow", "missing_allow", "missing_allow",
      "fetch_unknown", "fetch_unknown")
  )
  expect_identical(out$results$input_id, seq_along(urls))
  # rules.test was fetched once and reused across its two URLs.
  expect_identical(nrow(out$robots), 5L)
  expect_length(router$seen$urls, 5L)
})

test_that("invalid URLs and UAs detach cleanly with URL precedence over UA", {
  router <- fake_router(list(
    "http://ok.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /no\n")
    }
  ))
  local_fake_ssrfr(router$handler)

  # Standalone invalid UA (empty/NA) never fetches.
  lone <- allowed_by_robots_url("http://ok.test/a", "")
  expect_identical(lone$results$allowed, NA)
  expect_identical(lone$results$decision_source, "input_unknown")
  expect_identical(nrow(lone$robots), 0L)
  expect_length(router$seen$urls, 0L)

  # Mixed batch: valid sibling fetches; bad URL beats bad UA; order preserved.
  mixed <- allowed_by_robots_url(
    c("not-a-url", "http://ok.test/no", "http://ok.test/yes", "ftp://x/a"),
    c("", "FooBot", NA_character_, "FooBot")
  )
  expect_identical(mixed$results$input_id, 1:4)
  expect_identical(mixed$results$allowed, c(NA, FALSE, NA, NA))
  expect_identical(
    mixed$results$decision_source,
    c("input_unknown", "rule_disallow", "input_unknown", "input_unknown")
  )
  expect_match(
    mixed$results$error_message[[1L]], "URL|scheme", ignore.case = TRUE
  )
  expect_length(router$seen$urls, 1L)
})

test_that("allowed_by_robots_url defaults to Google's 512,000-byte window", {
  expect_identical(formals(allowed_by_robots_url)$max_bytes, 512000L)

  # Place a Disallow rule right past byte 512,000: default max_bytes drops it.
  head <- charToRaw("User-agent: *\nAllow: /ok\n")
  tail <- charToRaw("Disallow: /late\n")
  pad <- rep(charToRaw("#"), 512000L - length(head) - 1L)
  body <- c(head, pad, charToRaw("\n"), tail)

  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = body)
  })
  out <- allowed_by_robots_url("http://big.test/late", "FooBot")
  expect_true(out$robots$body_truncated)
  expect_length(out$robots$body[[1L]], 512000L)
  expect_true(out$results$allowed)
})

test_that("full path, query, case and escapes reach the matcher by origin", {
  router <- fake_router(list(
    "http://a.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /Case?k=1\n")
    },
    "http://b.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /x%2Fy\n")
    }
  ))
  local_fake_ssrfr(router$handler)

  urls <- c(
    "http://b.test/x%2Fy",
    "http://a.test/Case?k=1",
    "http://a.test/case?k=1",
    "http://b.test/x/y"
  )
  out <- allowed_by_robots_url(urls, "FooBot")
  expect_identical(out$results$allowed, c(FALSE, FALSE, TRUE, TRUE))
  expect_identical(out$results$input_id, 1:4)
  expect_length(router$seen$urls, 2L)
})
