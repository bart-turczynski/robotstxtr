# Sitemap directive validation contracts: empty value, invalid URL,
# unsupported scheme, cross-site sitemap, and internal/private host.

sm_rows <- function(body, code) {
  d <- robots_validate_text(body)$diagnostics
  rows <- d[d$code == code, , drop = FALSE]
  expect_gt(nrow(rows), 0L, label = code)
  expect_true(all(nzchar(rows$message, keepNA = TRUE)), label = code)
  expect_true(all(validUTF8(rows$message)), label = code)
  expect_false(anyNA(rows$severity), label = code)
  rows
}

test_that("empty, malformed and non-HTTP Sitemap URLs trigger diagnostics", {
  sm_rows("User-agent: *\nAllow: /\nSitemap:\n", "empty_sitemap_value")
  sm_rows("User-agent: *\nAllow: /\nSitemap: /relative.xml\n",
          "invalid_sitemap_url")
  sm_rows("User-agent: *\nAllow: /\nSitemap: https:///example.com/s.xml\n",
          "invalid_sitemap_url")
  sm_rows("User-agent: *\nAllow: /\nSitemap: gopher://example.com/s.xml\n",
          "unsupported_sitemap_scheme")
})

test_that("internal/private Sitemap hosts and cross-site sitemaps fire", {
  for (host in c("http://127.0.0.1/s.xml", "http://localhost/s.xml",
                 "http://10.0.0.1/s.xml")) {
    sm_rows(
      paste0("User-agent: *\nAllow: /\nSitemap: ", host, "\n"),
      "sitemap_internal_host"
    )
  }

  # Cross-site sitemap detected when fetched against a known origin.
  local_fake_ssrfr(function(req) {
    fake_response(
      200L, url = req$url,
      body = "User-agent: *\nAllow: /\nSitemap: https://other.org/s.xml\n"
    )
  })
  v <- robots_validate_url("http://example.com/page")
  expect_true("sitemap_cross_site" %in% v$diagnostics$code)
  expect_true(all(nzchar(v$diagnostics$message, keepNA = TRUE)))
  expect_false(anyNA(v$diagnostics$severity))

  # Same-site sitemap on a PSL registrable domain draws no sitemap_cross_site.
  local_fake_ssrfr(function(req) {
    fake_response(
      200L, url = req$url,
      body = "User-agent: *\nAllow: /\nSitemap: https://sub.example.com/s.xml\n"
    )
  })
  v_same <- robots_validate_url("http://example.com/page")
  expect_false("sitemap_cross_site" %in% v_same$diagnostics$code)
})
