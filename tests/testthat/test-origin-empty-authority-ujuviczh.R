# ROBO-ujuviczh: a URL with an empty authority, such as
# `https:///example.com/page`. The WHATWG URL Standard skips the extra
# slashes of a special URL (and reads `\` as `/`, and drops a tab, LF or CR
# anywhere), so rurl reads a host from what is really the path. An http(s)
# URI with an empty host is invalid (RFC 9110 section 4.2.1), so
# empty_authority() refuses it before the parse: robots_origin() is NA and
# redirect_url_parts() is NULL. Before this, both named the host after the
# extra slash.

# Empty authorities WHATWG recovers a host from.
ea_recovered <- c(
  "https:///example.com/page", "http:///x.example/", "HTTPS:///X.EXAMPLE/",
  "https:////example.com/", "https://\\example.com/",
  "https://\t/example.com/x", "https://\n/example.com/x",
  "https://\r/example.com/x"
)

test_that("an empty authority has no origin key", {
  for (url in ea_recovered) {
    expect_identical(robots_origin(url), NA_character_, info = url)
    expect_identical(destination_origin(url), NA_character_, info = url)
  }
})

test_that("an empty authority before a userinfo or host has no origin key", {
  # WHATWG reads `https:///@good.com/private` as good.com with an empty
  # userinfo; Google's matcher reads the raw path `/@good.com/private`. The
  # empty authority is refused before either reading (ROBO-ujuviczh), and
  # origin_reading_split() no longer carves it out (ROBO-bbnrfsky).
  urls <- c("https:///@good.com/private", "https:///x@good.com/private",
            "https:///example.com/x")
  for (url in urls) {
    expect_identical(robots_origin(url), NA_character_, info = url)
    expect_identical(destination_origin(url), NA_character_, info = url)
    expect_true(origin_reading_split(url, "good.com"), info = url)
  }
  local_mocked_bindings(
    acquire_fetch = function(binding) stop("must not fetch: ", binding$url)
  )
  got <- allowed_by_robots_url(urls[[1L]], "Googlebot")$results
  expect_identical(got$fetch_outcome, "input_invalid")
  expect_identical(got$decision_source, "input_unknown")
  expect_identical(got$error_class, "robots_invalid_url")
  v1 <- robots_evaluate_url_v1(urls[[1L]], "Googlebot", "google",
                               "google")$results
  expect_identical(v1$reason, "input_invalid")
  expect_identical(v1$error_class, "robots_invalid_url")
})

test_that("the whatwg reading keeps WHATWG's slash folding", {
  # Under url_normalization = "whatwg" the facade keys the serialization,
  # https://good.com/private, which its matcher reads too: no split, so the
  # empty authority is not refused there (lead decision, ROBO-ujuviczh).
  local_mocked_bindings(
    acquire_fetch = function(binding) stop("would fetch: ", binding$url)
  )
  expect_error(
    robots_evaluate_url_v1("https:///@good.com/private", "Googlebot",
                           "google", "google", url_normalization = "whatwg"),
    "would fetch: https://good.com/robots.txt", fixed = TRUE
  )
})

test_that("redirect_url_parts() reads no host from an empty authority", {
  for (url in ea_recovered) {
    expect_null(redirect_url_parts(url), info = url)
  }
  # Three backslashes, and a leading blank the WHATWG parse strips.
  expect_null(redirect_url_parts("https:\\\\\\example.com"))
  expect_null(redirect_url_parts("\t https:///example.com/"))
  # The fold of an IDN host after the extra slash is never reached
  # (ROBO-lpsmbnmp pinned it there before).
  expect_null(redirect_url_parts("https:///BÜCHER.example/x"))
})

test_that("an empty authority is never fetched", {
  local_mocked_bindings(
    acquire_fetch = function(binding) stop("must not fetch: ", binding$url)
  )
  x <- robots_fetch(c("https:///example.com/page", "https://\\example.com/"))
  expect_identical(x$map$fetch_outcome, c("input_invalid", "input_invalid"))
})

# rurl's WHATWG parse refuses `https://?q`, `https://#f` and `https://`; the
# mock reads a host there, as a lenient rurl would, so the byte check is what
# refuses them.
ea_mock_lenient <- function(env = parent.frame()) {
  local_mocked_bindings(
    safe_parse_url = function(...) {
      list(scheme = "https", host = "s.xml", port = NA, path = "/")
    },
    .package = "rurl",
    .env = env
  )
}

test_that("an authority ended by '?', '#' or the end is refused", {
  ea_mock_lenient()
  for (url in c("https://?q", "https://#f", "https://")) {
    expect_identical(robots_origin(url), NA_character_, info = url)
    expect_null(redirect_url_parts(url), info = url)
  }
  # The mock passes a well-formed URL, so the byte check is what refuses the
  # above.
  expect_identical(
    robots_origin("https://s.xml/q"), "https://s.xml/robots.txt"
  )
  expect_identical(redirect_url_parts("https://s.xml/q")$host, "s.xml")
})

test_that("a Sitemap value whose authority is a backslash is invalid", {
  x <- robots_validate_text(
    "user-agent: *\nSitemap: https://\\s.xml\nallow: /\n"
  )
  expect_identical(x$diagnostics$code, "invalid_sitemap_url")
  expect_identical(sitemap_value_diagnostic("https://\\s.xml")$code,
                   "invalid_sitemap_url")
})

test_that("empty_authority() reads bytes as WHATWG does", {
  yes <- c(
    "https:///x", "https://\\x", "https:\\/\\x", "https://?q", "https://#f",
    "https://", "ftp:///x", " \001https:///x", "https:/\t/\n/x",
    "https:///b\xffcher.example/x"
  )
  no <- c(
    "https://x/", "https:\\\\x\\y", "https://x///y", "https:/x", "https:x",
    "//x/", "x", "", NA_character_
  )
  for (url in yes) expect_true(empty_authority(url), info = url)
  for (url in no) expect_false(empty_authority(url), info = url)
  expect_false(empty_authority(c("https:///x", "https:///y")))
  expect_false(empty_authority(1L))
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
  for (url in list(NA_character_, "", bad, latin)) {
    expect_identical(suppressWarnings(robots_origin(url)), NA_character_)
    expect_null(redirect_url_parts(url))
  }
})
