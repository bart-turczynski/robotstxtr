# URL validation contracts: robots_validate_url().
# Covers acquisition status diagnostics (404/410, 429, 4xx, 5xx, 206, other
# 2xx, transport, safety refusal, redirects, downgrade, Content-Type) and
# parity with robots_validate_text() on a fetched 200 body.

rvu_check_props <- function(d, label) {
  expect_true(all(nzchar(d$message, keepNA = TRUE)), info = label)
  expect_true(all(validUTF8(d$message)), info = label)
  expect_false(anyNA(d$severity), info = label)
}

test_that("fetched 200 body produces the same rule diagnostics as text", {
  body <- "User-agent: *\nDisallow: /private\nCrawl-delay: 5\n"
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = body)
  })
  u <- robots_validate_url("http://example.com/page")
  t <- robots_validate_text(body)
  expect_s3_class(u, "robots_validations")
  expect_identical(u$documents$validation_status, t$documents$validation_status)
  expect_identical(u$diagnostics$code, t$diagnostics$code)
  expect_identical(u$diagnostics$line, t$diagnostics$line)
  rvu_check_props(u$diagnostics, "fetched 200")
})

test_that("non-200 HTTP statuses emit their acquisition diagnostic codes", {
  cases <- list(
    list(status = 404L, code = "acquisition_missing"),
    list(status = 410L, code = "acquisition_missing"),
    list(status = 429L, code = "acquisition_http_429"),
    list(status = 403L, code = "acquisition_http_4xx"),
    list(status = 503L, code = "acquisition_http_5xx"),
    list(status = 206L, code = "acquisition_partial_response"),
    list(status = 204L, code = "acquisition_http_other_2xx")
  )
  for (cs in cases) {
    local_fake_ssrfr(function(req) fake_response(cs$status, url = req$url))
    v <- robots_validate_url("http://example.test/page")
    expect_true(cs$code %in% v$diagnostics$code, info = cs$code)
    rvu_check_props(v$diagnostics, cs$code)
  }
})

test_that("transport, safety refusal and bad URL emit acquisition rows", {
  local_fake_ssrfr(function(req) fake_failure("timeout"))
  v_to <- robots_validate_url("http://example.com/page")
  expect_true("acquisition_transport_failed" %in% v_to$diagnostics$code)
  rvu_check_props(v_to$diagnostics, "timeout")

  local_no_fetch()
  v_ssrf <- robots_validate_url("http://127.0.0.1/page")
  expect_true("acquisition_safety_refused" %in% v_ssrf$diagnostics$code)
  rvu_check_props(v_ssrf$diagnostics, "ssrf")

  v_bad <- robots_validate_url("not-a-url")
  expect_true("acquisition_input_invalid" %in% v_bad$diagnostics$code)
  rvu_check_props(v_bad$diagnostics, "invalid-url")
})

test_that("redirects emit same-site, cross-site, other-path and loop rows", {
  # Same-site redirect to another host on the same PSL registrable domain.
  router <- fake_router(list(
    "http://a.example.com/robots.txt" = fake_moved(
      "http://b.example.com/robots.txt"
    ),
    "http://b.example.com/robots.txt" = fake_page("User-agent: *\nAllow: /\n")
  ))
  local_fake_ssrfr(router$handler)
  v_same <- robots_validate_url("http://a.example.com/x")
  expect_true("redirect_same_site" %in% v_same$diagnostics$code)
  rvu_check_props(v_same$diagnostics, "same-site")

  # Cross-site redirect.
  router_x <- fake_router(list(
    "http://one.test/robots.txt" = fake_moved("http://two.org/robots.txt"),
    "http://two.org/robots.txt" = fake_page("User-agent: *\nAllow: /\n")
  ))
  local_fake_ssrfr(router_x$handler)
  v_cross <- robots_validate_url("http://one.test/x")
  expect_true("redirect_cross_site" %in% v_cross$diagnostics$code)
  rvu_check_props(v_cross$diagnostics, "cross-site")

  # Redirect to a non-/robots.txt path on the same origin.
  router_p <- fake_router(list(
    "http://one.test/robots.txt" = fake_moved("http://one.test/other.txt"),
    "http://one.test/other.txt" = fake_page("User-agent: *\nAllow: /\n")
  ))
  local_fake_ssrfr(router_p$handler)
  v_path <- robots_validate_url("http://one.test/x")
  expect_true("redirect_other_path" %in% v_path$diagnostics$code)
  rvu_check_props(v_path$diagnostics, "other-path")

  # Redirect loop.
  router_l <- fake_router(list(
    "http://loop.test/robots.txt" = fake_moved("http://loop.test/robots.txt")
  ))
  local_fake_ssrfr(router_l$handler)
  v_loop <- robots_validate_url("http://loop.test/x")
  expect_true("acquisition_redirect_loop" %in% v_loop$diagnostics$code)
  rvu_check_props(v_loop$diagnostics, "loop")
})

test_that("HTTPS downgrade is refused in strict mode and noted in crawler", {
  router <- fake_router(list(
    "https://sec.test/robots.txt" = fake_moved("http://sec.test/robots.txt"),
    "http://sec.test/robots.txt" = fake_page("User-agent: *\nAllow: /\n")
  ))
  local_fake_ssrfr(router$handler)
  v_strict <- robots_validate_url(
    "https://sec.test/x", safety_level = "strict"
  )
  expect_true("acquisition_redirect_downgrade" %in% v_strict$diagnostics$code)
  rvu_check_props(v_strict$diagnostics, "downgrade-strict")

  v_crawl <- robots_validate_url(
    "https://sec.test/x", safety_level = "crawler"
  )
  expect_true("redirect_downgrade_followed" %in% v_crawl$diagnostics$code)
  rvu_check_props(v_crawl$diagnostics, "downgrade-crawler")
})

test_that("Content-Type diagnostics fire on bad media types and charsets", {
  local_fake_ssrfr(function(req) {
    fake_response(
      200L, url = req$url,
      headers = list("Content-Type" = "text/html; charset=iso-8859-1"),
      body = "User-agent: *\nDisallow: /x\n"
    )
  })
  v <- robots_validate_url("http://ct.test/x")
  expect_true("content_type_not_text_plain" %in% v$diagnostics$code)
  expect_true("content_type_charset_unsupported" %in% v$diagnostics$code)
  rvu_check_props(v$diagnostics, "content-type")
})
