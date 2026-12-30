# url_plain_v1(): the URLs that the RFC 3986 reading (section 5.2.4, dot
# segments; 3.2.1, userinfo; 3.5, fragment) and the WHATWG serialization (URL
# Standard, sections 1.3 and 4.5) both leave exactly as given. For these no
# URL is read on its own, so the shortcut must never take one that either
# reading changes or has a note for.

skip_on_cran()

plain_base <- "https://a-b.c1.de/p/q.r?s=t"

test_that("a plain URL is one that both readings leave as given (#168)", {
  # Every ASCII byte, and three above, at every place of a plain URL.
  bytes <- charToRaw(plain_base)
  near <- unlist(lapply(seq_along(bytes), function(at) {
    vapply(c(1:127, 128L, 195L, 255L), function(byte) {
      rawToChar(replace(bytes, at, as.raw(byte)))
    }, "")
  }))
  words <- c(".", "..", "%2e", "%2E.", ".%2e", "%41", "%zz", "%4", "", "'",
             ":", "@", "a", "?", "#", "~", "1", "0x1", "xn--a", "a--b")
  joined <- expand.grid(
    host = c("a.test", "a.1", "1.2.3.4", "0x7f.1", "xn--a.test", "a.b.",
             "u@a.test", "a.test:443", "a..b", "-a.b", "a.test/x"),
    first = words, second = words, stringsAsFactors = FALSE
  )
  urls <- c(near, paste0("http://", joined$host, "/", joined$first, "/",
                         joined$second))
  plain <- url_plain_v1(urls)
  expect_gt(sum(plain), 1000L)
  expect_gt(sum(!plain), 1000L)
  given <- urls[plain]
  slow <- rep(FALSE, length(given))
  none <- rep(NA_character_, length(given))
  expect_identical(rfc3986_matcher_urls_v1(given, slow),
                   list(url = given, note = none))
  expect_identical(whatwg_matcher_urls_v1(given, slow),
                   list(url = given, note = none, failed = slow))
})

test_that("a port is plain where both readings keep it (#202)", {
  ports <- c("", "0", "00", "080", "08080", "0443", "+81", "-1", "8a", "a",
             " 81", "81 ", "81:82", "0x51", "8.1", "65536", "65540", "65600",
             "66000", "70000", "99999", "100000", "4294967377",
             as.character(1:65535))
  authority <- paste0("a-b.c1.de:", ports)
  number <- match(ports, as.character(1:65535))
  for (scheme in c("http", "https")) {
    default <- c(http = 80L, https = 443L)[[scheme]]
    urls <- paste0(scheme, "://", authority, "/p?s=t")
    plain <- url_plain_v1(urls)
    expect_identical(plain, !is.na(number) & number != default)
    given <- urls[plain & (number < 1100L | number > 64500L |
                             number %% 97L == 0L)]
    slow <- rep(FALSE, length(given))
    none <- rep(NA_character_, length(given))
    expect_identical(rfc3986_matcher_urls_v1(given, slow),
                     list(url = given, note = none))
    expect_identical(whatwg_matcher_urls_v1(given, slow),
                     list(url = given, note = none, failed = slow))
  }
  expect_identical(
    url_plain_v1(c("https://a.test:81", "https://a.test:81?q",
                   "https://u:81@a.test/", "https://[::1]:81/",
                   "https://1.2.3.4:81/", "https://a.test:81/../b",
                   "http://a.test:443/", "https://a.test:80/",
                   "http://a.test/:80/", "https://a.test/b:443/")),
    rep(c(FALSE, TRUE), c(6L, 4L))
  )
})

test_that("what a reading changes, names or refuses is not plain", {
  expect_true(url_plain_v1(plain_base))
  prefix <- "https://a.test/"
  expect_identical(
    url_plain_v1(paste0(prefix, strrep("a", c(2033L, 2034L)))), c(TRUE, FALSE)
  )
  expect_identical(url_plain_v1(character()), logical())
  others <- c(
    NA, "", "/a", "//a.test/a", "a.test/a", "HTTP://a.test/", "ftp://a.test/",
    "https://A.test/", "https://a.test", "https://a.test?q",
    "https://a.test:443/", "https://u@a.test/", "https://1.2.3.4/",
    "https://a.0x1/", "https://[::1]/",
    "https://xn--bcher-kva.test/", "https://a.test./", "https://a.test/a/../b",
    "https://a.test/a/.", "https://a.test/..?q", "https://a.test/%2e%2E/b",
    "https://a.test/%zz", "https://a.test/%4", "https://a.test/a b",
    "https://a.test/a|b", "https://a.test/a\\b", "https://a.test/[a]",
    "https://a.test/?'", "https://a.test/#", "https://a.test/a\n",
    "https://a.test/caf\u00e9"
  )
  expect_identical(url_plain_v1(others), rep(FALSE, length(others)))
})

test_that("plain URLs and rows of one source cost no step of their own", {
  calls <- new.env()
  calls$urls <- calls$policies <- 0L
  read <- rfc3986_matcher_url_v1
  serialize <- whatwg_serialize_v1
  resolve <- resolve_policy_v1
  local_mocked_bindings(
    rfc3986_matcher_url_v1 = function(url) {
      calls$urls <- calls$urls + 1L
      read(url)
    },
    whatwg_serialize_v1 = function(url) {
      calls$urls <- calls$urls + length(url)
      serialize(url)
    },
    resolve_policy_v1 = function(...) {
      calls$policies <- calls$policies + 1L
      resolve(...)
    }
  )
  urls <- paste0(
    rep(c("https://a.test/", "https://a.test:8443/"), c(3L, 2L)),
    c("a", "b", "c", "a", "private/x")
  )
  engines <- c("google", "bing", "google", "bing", "google")
  rows <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /private\n", urls, "bot", engines, engines
  )$results
  expect_identical(calls$urls, 0L)
  expect_identical(calls$policies, 2L)
  expect_identical(rows$url_decision, rep(c("allow", "disallow"), c(4L, 1L)))
  expect_identical(rows$matcher_url, urls)
  expect_identical(rows$url_preprocessing_note, rep(NA_character_, 5L))
  expect_identical(rows$preprocessing_disagreement, rep(FALSE, 5L))
  expect_identical(rows$disagreement_clients, rep(NA_character_, 5L))
})
