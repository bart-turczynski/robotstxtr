# ROBO-ujuviczh: a URL with an empty authority, such as
# `https:///example.com/page`. The WHATWG URL Standard skips the extra
# slashes of a special URL (and reads `\` as `/`, and drops a tab, LF or CR
# anywhere), so rurl reads a host from what is really the path.
#
# These pins record today's readings: the origin key and the redirect parts
# name the host after the extra slash.

# Empty authorities WHATWG recovers a host from, and the host it recovers.
ea_recovered <- c(
  "https:///example.com/page" = "example.com",
  "http:///x.example/" = "x.example",
  "HTTPS:///X.EXAMPLE/" = "x.example",
  "https:////example.com/" = "example.com",
  "https://\\example.com/" = "example.com",
  "https://\t/example.com/x" = "example.com",
  "https://\n/example.com/x" = "example.com",
  "https://\r/example.com/x" = "example.com"
)

test_that("an empty authority keys the host after the extra slash", {
  for (url in names(ea_recovered)) {
    scheme <- if (startsWith(tolower(url), "https")) "https" else "http"
    expect_identical(
      robots_origin(url),
      paste0(scheme, "://", ea_recovered[[url]], "/robots.txt"),
      info = url
    )
  }
})

test_that("redirect_url_parts() reads the host after the extra slash", {
  for (url in names(ea_recovered)) {
    expect_identical(
      redirect_url_parts(url)$host, ea_recovered[[url]], info = url
    )
  }
  # Three backslashes, and a leading blank the WHATWG parse strips.
  expect_identical(
    redirect_url_parts("https:\\\\\\example.com")$host, "example.com"
  )
  expect_identical(
    redirect_url_parts("\t https:///example.com/")$host, "example.com"
  )
})

# rurl's WHATWG parse refuses `https://?q`, `https://#f` and `https://`; the
# mock reads a host there, as a lenient rurl would.
ea_mock_lenient <- function(env = parent.frame()) {
  local_mocked_bindings(
    safe_parse_url = function(...) {
      list(scheme = "https", host = "s.xml", port = NA, path = "/")
    },
    .package = "rurl",
    .env = env
  )
}

test_that("an authority ended by '?', '#' or the end follows rurl", {
  ea_mock_lenient()
  for (url in c("https://?q", "https://#f", "https://")) {
    expect_identical(robots_origin(url), "https://s.xml/robots.txt",
                     info = url)
    expect_identical(redirect_url_parts(url)$host, "s.xml", info = url)
  }
})

test_that("a Sitemap value whose authority is a backslash is clean", {
  x <- robots_validate_text("user-agent: *\nSitemap: https://\\s.xml\n")
  expect_false("invalid_sitemap_url" %in% x$diagnostics$code)
})

test_that("a non-empty authority keeps its host", {
  keep <- c(
    "https://example.com/page" = "https://example.com/robots.txt",
    "https://user@example.com/" = "https://example.com/robots.txt",
    "https://[::1]/" = "https://[::1]/robots.txt",
    "https://example.com:8080/" = "https://example.com:8080/robots.txt",
    "https://example.com//s.xml" = "https://example.com/robots.txt"
  )
  for (url in names(keep)) {
    expect_identical(robots_origin(url), keep[[url]], info = url)
    expect_false(is.null(redirect_url_parts(url)), info = url)
  }
  # bbnrfsky's tripwire: `https:\\` opens the authority, which is not empty.
  expect_identical(
    redirect_url_parts("https:\\\\example.com\\x")$host, "example.com"
  )
  expect_identical(robots_origin("https:\\\\example.com\\x"), NA_character_)
})

test_that("odd input is NA or NULL, not an error", {
  bad <- "https:///b\xffcher.example/x"
  latin <- "https:///b\xfccher.example/x"
  Encoding(latin) <- "latin1"
  for (url in list(NA_character_, "", bad)) {
    expect_identical(suppressWarnings(robots_origin(url)), NA_character_)
    expect_null(redirect_url_parts(url))
  }
  expect_no_error(suppressWarnings(robots_origin(latin)))
  expect_no_error(redirect_url_parts(latin))
})
