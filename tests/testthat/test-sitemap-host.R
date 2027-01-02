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

test_that("a Sitemap host that is a number is the IPv4 address it means", {
  # The WHATWG URL Standard's IPv4 parser: hexadecimal, octal and decimal parts,
  # and a last part that fills the bytes that are left.
  hosts <- c(
    "127.1" = "127.0.0.1", "127.0.1" = "127.0.0.1", "0x7f.1" = "127.0.0.1",
    "0177.0.0.1" = "127.0.0.1", "2130706433" = "127.0.0.1",
    "0x7f000001" = "127.0.0.1", "10.1" = "10.0.0.1", "0" = "0.0.0.0",
    "169.254.43518" = "169.254.169.254", "0xa9fea9fe" = "169.254.169.254"
  )
  values <- sprintf("http://%s/s.xml", names(hosts))
  rows <- sm_rows(
    paste0("User-agent: *\nAllow: /\n",
           paste0("Sitemap: ", values, "\n", collapse = "")),
    "sitemap_internal_host"
  )
  expect_identical(rows$line, seq_along(hosts) + 2L)
  for (i in seq_along(hosts)) {
    said <- sprintf("host '%s' is an IP address", hosts[[i]])
    expect_match(rows$message[[i]], said, fixed = TRUE)
    # The check of one value reads it as the check of all of them does.
    one <- sitemap_value_diagnostic(values[[i]])
    expect_identical(one$code, "sitemap_internal_host", info = values[[i]])
    expect_match(one$message, said, fixed = TRUE)
  }
  # A number that is no address is no host.
  for (host in c("256.1.1.1", "4294967296", "1.2.3.4.5", "foo.0x10")) {
    sm_rows(paste0("User-agent: *\nAllow: /\nSitemap: http://", host,
                   "/s.xml\n"), "invalid_sitemap_url")
  }
})

test_that("a Sitemap URL with its scheme twice says so", {
  skip_on_cran()
  said <- function(values) {
    vapply(values, function(value) {
      row <- sm_rows(paste0("User-agent: *\nAllow: /\nSitemap: ", value, "\n"),
                     "sitemap_internal_host")
      expect_identical(row$severity, "warning")
      expect_identical(sitemap_value_diagnostic(value)$message, row$message)
      row$message
    }, "", USE.NAMES = FALSE)
  }
  rest <- "www.example.com:8443/a/s.xml?b=1"
  for (start in c("https://https://", "http://https://", "https://http://",
                  "http://http://", "https://https//", "http://http//",
                  "HTTPS://Https://")) {
    second <- sub("^.*//(.+?):?//$", "\\1", start, perl = TRUE)
    expect_identical(said(paste0(start, rest)), sprintf(paste(
      "Sitemap URL starts with its scheme twice ('%s'), so '%s' is read as",
      "its host. It was probably meant to be '%s://%s'."
    ), start, ascii_lower(second), second, rest))
  }
  # An address that a row can't show whole.
  for (address in c(sprintf("example.com/%0200d", 0L),
                    "example.com/caf\u00e9.xml", "exampl\u00e9.fr/s.xml")) {
    expect_match(said(paste0("https://https://", address)),
                 "host[.] It probably has to start with 'https://' alone[.]$")
  }
  for (address in c("example.com./s.xml", "example.com:65535/s.xml",
                    "[2606:4700::1]/s.xml", "example.com/a%20b.xml")) {
    expect_match(said(paste0("http://https://", address)),
                 sprintf("meant to be 'https://%s'.", address), fixed = TRUE)
  }
  # Any other single-label host keeps its message, and so does a second address
  # that is invalid or on an internal host.
  for (value in c("https://https/s.xml", "https://intranet/s.xml",
                  "https://https:8080/s.xml", "https://https://intranet/s.xml",
                  "https://https://127.0.0.1/s.xml", "https://https:///s.xml",
                  "https://https://a.localhost/s.xml",
                  "https://https://A.LocalHost./s.xml",
                  "https://https://example.com:65536/s.xml",
                  "https://https://a..b%/s.xml",
                  "https://https://https://example.com/s.xml")) {
    expect_match(said(value), "is a single-label host", fixed = TRUE)
  }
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
