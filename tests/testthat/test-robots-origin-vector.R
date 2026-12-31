# robots_origin_key() reads all its addresses together (#121). Each keeps the
# answer it gets alone, and `NA` marks exactly the ones an evaluation refuses.

# Addresses whose authority is ordinary, odd or refused, with their keys.
origin_cases <- function() {
  # In pairs, not as names: R turns the name of an argument into the session's
  # encoding, and in a C session that changes the text.
  cases <- list(
    list("https://news.test/a/1", "https://news.test/robots.txt"),
    list("HTTPS://News.Test:443/a%20b?x=1,2+3#f",
         "https://news.test/robots.txt"),
    list("http://news.test:8080", "http://news.test:8080/robots.txt"),
    list("http://news.test:80?q=\\", "http://news.test/robots.txt"),
    list("http://news.test:443/", "http://news.test:443/robots.txt"),
    list("https://user:pw@news.test/", "https://news.test/robots.txt"),
    list("https://news.test/a;b", "https://news.test/robots.txt"),
    list("http://127.1/x", "http://127.0.0.1/robots.txt"),
    list("https://[2001:DB8::1]:8443/",
         "https://[2001:db8::1]:8443/robots.txt"),
    list("https://news.test/caf\u00e9", "https://news.test/robots.txt"),
    list("https://B\u00dcCHER.test/", "https://xn--bcher-kva.test/robots.txt"),
    list("https://b%C3%BCcher.test/%zz",
         "https://xn--bcher-kva.test/robots.txt"),
    list("https://\uff4eews.test/", "https://news.test/robots.txt"),
    list("https://news.test\\@evil.test/x", NA),
    list("https://news.test/a\tb", NA),
    list("https://a@b@news.test/", NA),
    list("https://user;@news.test/", NA),
    list("https:///news.test/", NA),
    list("https://news.test:99999/", NA),
    list("https://news.test\uff0fevil.test/", NA),
    list("https://a b.test/", NA),
    list("https://[::1/", NA),
    list("https://", NA),
    list("//news.test/", NA),
    list("news.test/a", NA),
    list("ftp://news.test/", NA),
    list(" https://news.test/", NA)
  )
  list(
    url = vapply(cases, `[[`, "", 1L),
    key = vapply(cases, function(case) as.character(case[[2L]]), "")
  )
}

test_that("addresses read together keep the keys they have alone", {
  cases <- origin_cases()
  url <- c(cases$url, NA, "")
  want <- c(cases$key, NA, NA)
  expect_identical(robots_origin_key(url), want)
  expect_identical(
    vapply(url, robots_origin_key, "", USE.NAMES = FALSE), want
  )
  # Their order and their duplicates don't matter either.
  mixed <- c(rev(seq_along(url)), seq_along(url))
  expect_identical(robots_origin_key(url[mixed]), want[mixed])
  expect_identical(robots_origin_key(character()), character())
})

test_that("text in another encoding keeps its key beside other addresses", {
  invalid <- "https://news.test/caf\xe9"
  latin1 <- invalid
  Encoding(latin1) <- "latin1"
  marked <- invalid
  Encoding(marked) <- "UTF-8"
  url <- c("https://news.test/a", latin1, marked, enc2utf8(latin1))
  key <- "https://news.test/robots.txt"
  expect_identical(robots_origin_key(url), c(key, key, NA, key))
  # The odd letter in the host or the userinfo, one marked as bytes, which is
  # read as the bytes it holds (#143), and an address whose bytes no character
  # set reads one way.
  latin1 <- iconv(
    c("https://b\u00fccher.test/", "https://\u00e9@news.test/"),
    "UTF-8", "latin1"
  )
  odd <- c("https://news.test/caf\xc3\xa9", "https://news.test/caf\x81")
  Encoding(odd) <- c("bytes", "latin1")
  want <- c("https://xn--bcher-kva.test/robots.txt", key, key, NA, key)
  expect_identical(robots_origin_key(c(latin1, odd, url[[1L]])), want)
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old))
  Sys.setlocale("LC_CTYPE", "C")
  expect_identical(robots_origin_key(c(latin1, odd, url[[1L]])), want)
})

test_that("an address marked as bytes that is no text is refused alone", {
  odd <- "https://news.test/caf\xe9"
  Encoding(odd) <- "bytes"
  local_fake_ssrfr(fake_page())
  out <- robots_evaluate_url_v1(
    c("https://news.test/a", odd), "FooBot",
    robots_policy_ruleset = "google", matcher_backend = "google"
  )$results
  expect_identical(out$error_class, c(NA, "robots_invalid_url"))
  expect_identical(out$url_decision[[1L]], "allow")
})

test_that("one address rurl stops on does not take the others with it", {
  real <- rurl::safe_parse_urls
  # Stops on a `bad.test` in the host readings, as one bad URL can.
  local_mocked_bindings(
    safe_parse_urls = function(url, host_encoding, ...) {
      if (host_encoding == "keep" && any(grepl("bad.test", url))) {
        stop("cannot read this one")
      }
      real(url, host_encoding = host_encoding, ...)
    },
    .package = "rurl"
  )
  expect_identical(
    robots_origin_key(c("https://a.test/", "https://bad.test/")),
    c("https://a.test/robots.txt", NA)
  )
})

test_that("a missing key is exactly an address the evaluation refuses", {
  url <- c(origin_cases()$url, NA, "")
  refused <- function(out) {
    !is.na(out$error_class) & out$error_class == "robots_invalid_url"
  }
  local_fake_ssrfr(fake_page())
  out <- robots_evaluate_url_v1(
    url, "FooBot",
    robots_policy_ruleset = "google", matcher_backend = "google"
  )$results
  expect_identical(refused(out), is.na(robots_origin_key(url)))
  # A refused crawler name does not hide a refused address.
  out <- robots_evaluate_url_v1(
    url, "Foo Bot/1",
    robots_policy_ruleset = "google", matcher_backend = "google"
  )$results
  expect_identical(refused(out), is.na(robots_origin_key(url)))
})

test_that("rurl reads a site once, however many addresses it has", {
  real <- rurl::safe_parse_urls
  read <- 0L
  local_mocked_bindings(
    safe_parse_urls = function(url, ...) {
      read <<- read + length(url) # nolint: undesirable_operator_linter.
      real(url, ...)
    },
    safe_parse_url = function(...) stop("one address at a time"),
    .package = "rurl"
  )
  url <- sprintf(
    c("https://news.test/a/%d", "https://news.test/%%20,+/%d",
      "https://news.test/caf\u00e9?%d"), 1:300
  )
  expect_identical(
    robots_origin_key(url), rep("https://news.test/robots.txt", 300L)
  )
  # Its host is asked for four times at most: as WHATWG reads it, as RFC 3986
  # does, that again as WHATWG does, and before punycode.
  expect_lte(read, 4L)
})

# --- The reading of an address ------------------------------------------------

test_that("redirect_url_parts() reads the host as the WHATWG URL Standard", {
  hosts <- list(
    # `\` ends the host of an http or https URL, so the `@` is in the path.
    c("https://evil.test\\@good.test/x", "evil.test"),
    c("https:\\\\news.test\\x", "news.test"),
    c("http:\\\\localhost\\x", "localhost"),
    c("http:news.test/x", "news.test"), c("http:/news.test/x", "news.test"),
    # The last `@` ends the userinfo, and a tab is no part of a URL.
    c("http://a@b@news.test/x", "news.test"),
    c("http://ne\tws.test/x", "news.test"),
    c("http://\tnews.test/x", "news.test"),
    # The IPv4 parser: a number is the address it means.
    c("http://127.1/x", "127.0.0.1"), c("http://0x7f.1/x", "127.0.0.1"),
    c("http://2130706433/x", "127.0.0.1"),
    c("http://[::ffff:127.0.0.1]/x", "[::ffff:7f00:1]"),
    # One key for each spelling of a name, and none for its root dot.
    c("https://B\u00dcCHER.test/x", "xn--bcher-kva.test"),
    c("https://b%C3%BCcher.test/x", "xn--bcher-kva.test"),
    c("https://News.Test./x", "news.test")
  )
  for (case in hosts) {
    expect_identical(redirect_url_parts(case[[1L]])$host, case[[2L]],
                     info = encodeString(case[[1L]]))
  }
  expect_identical(redirect_url_parts("https://news.test/s.xml\\..\\x")$path,
                   "/x")
  # No host: a forbidden character, also after UTS #46, a last label that is a
  # number but no address, an empty authority, and bytes that are no text.
  for (url in c("https://exa|mple.test/x", "https://exa mple.test/x",
                "https://news.test\uff0fevil.test/", "http://foo.0x10/x",
                "http://256.1.1.1/x", "https:///news.test/x",
                "https://b\xffcher.test/x", "", NA)) {
    expect_null(redirect_url_parts(url), info = encodeString(url))
  }
})
