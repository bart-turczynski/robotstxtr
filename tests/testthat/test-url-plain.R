# url_plain_v1(): the URLs that the RFC 3986 reading (section 5.2.4, dot
# segments; 3.2.1, userinfo; 3.5, fragment) and the WHATWG serialization (URL
# Standard, sections 1.3 and 4.5) both leave exactly as given. For these no
# URL is read on its own, so the shortcut must never take one that either
# reading changes or has a note for.

skip_on_cran()

# The readings with no shortcut: every URL is read on its own.
one_by_one <- function(url) {
  as_given <- list(url = url, note = rep(NA_character_, length(url)))
  slow <- rep(FALSE, length(url))
  list(known = slow, alike = slow, rfc3986 = as_given, whatwg = as_given)
}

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
  expect_identical(rfc3986_matcher_urls_v1(given, one_by_one(given)),
                   list(url = given, note = none))
  expect_identical(whatwg_matcher_urls_v1(given, one_by_one(given)),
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
    expect_identical(rfc3986_matcher_urls_v1(given, one_by_one(given)),
                     list(url = given, note = none))
    expect_identical(whatwg_matcher_urls_v1(given, one_by_one(given)),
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

test_that("the shortcut reads a common URL as each reading does (#202)", {
  # RFC 3986 sections 3.2.1, 3.5 and 5.2.4; URL Standard sections 4.4 and 4.5.
  set.seed(202)
  pick <- function(x) sample(x, 6000L, TRUE)
  often <- function(x, rest) c(rep(x, length.out = 2L * length(rest)), rest)
  piece <- c("", "", ".", "..", "a", "B", "...", ".a", "%41", "%2e", "%2E.",
             "%zz", "a'b", "a b", "a;b", "\u00e9", "[", "\\", "\u6771|", "<b>",
             "{\"^`}", "%", "e\u0301 ", "\u2028:", "a\tb", "\U1F600")
  piece <- often(c("a", ".", "..", "B", ""), piece)
  path <- vapply(pick(0:5), function(k) {
    paste(c("", sample(piece, k, TRUE)), collapse = "/")
  }, "")
  urls <- paste0(
    pick(c("http://", "https://", "https://", "HTTPS://", "Http://", "ftp://",
           "//")),
    pick(c("", "", "", "u@", "u:p@", "@", ":@", "u%40b@", "u%4@", "a@b@")),
    pick(often(c("a.test", "A.Test", "a-B.c1.de", "I.test"), c(
      "a--b.test", "1.2.3.4", "0X7f.1", "XN--a.test", "xn--bcher-kva.test",
      "a.test.", "[::1]", "a_b.test", "", "b\u00fccher.test",
      "B\u00dccher.Test",
      "\u0130.test", "a%41.test", "a%.test", "a..b", "1.2.3.999", "a b.test"
    ))),
    pick(c("", "", "", ":", ":80", ":443", ":080", ":8443", ":65536")),
    path,
    pick(c("", "", "?", "?q=/../a", "?a=%2e", "?a='", "?A=%c3%A9", "?a?b",
           "?q=\u00e9 <\"", "?[^`{|}]\\", "?%", "?a ")),
    pick(c("", "", "#", "#f", "#/../a?b", "#a#b", "#%2e", "#%4", "#a b",
           "#\u00e9", "#a'b", "#:~:text=a%20b", "#\\<{ "))
  )
  # Without a scheme, and mostly without a host.
  bare <- sample.int(length(urls), 1500L)
  urls[bare] <- sub("^[A-Za-z]*:?//[^/?#]*", "", urls[bare])
  long <- strrep("a", 2028L)
  urls <- unique(c(urls, paste0("https://a.test/", long, c("#abcd", "#abcde")),
                   NA, "", "/a#b", "//a.test/#b", "https://a.test/a\n#b",
                   "https://a.test/\xff", "https://a.test/caf\xc3\xa9",
                   iconv("https://a.test/caf\u00e9", "UTF-8", "latin1")))
  short <- url_readings_v1(urls)
  slow <- one_by_one(urls)
  rfc3986 <- rfc3986_matcher_urls_v1(urls, slow)
  whatwg <- whatwg_matcher_urls_v1(urls, slow)
  expect_gt(sum(short$alike & !url_plain_v1(urls)), 300L)
  expect_gt(sum(short$known & !short$alike), 300L)
  is_like <- function(pattern) grepl(pattern, urls, useBytes = TRUE)
  expect_gt(sum(short$known[is_like("^/[^/]")]), 300L)
  expect_gt(sum(short$known[is_like("^[Hh][a-zTPS]+://(b\u00fc|0X7f)")]), 10L)
  expect_gt(sum(!short$known), 300L)
  read <- rfc3986_matcher_urls_v1(urls, short)
  expect_identical(read, rfc3986)
  expect_identical(Encoding(read$url), Encoding(rfc3986$url))
  expect_identical(whatwg_matcher_urls_v1(urls, short), whatwg)
  known <- short$known
  expect_false(any(whatwg$failed[known]))
  expect_identical(url_targets_alike_v1(rfc3986$url[known], whatwg$url[known]),
                   short$alike[known])
})

test_that("the shortcut takes the common forms and leaves the rest (#202)", {
  known <- function(url) url_readings_v1(url)$known
  common <- c(
    "https://a.test/#", "https://a.test/a?b=c#d", "https://a.test",
    "https://a.test?q", "http://a.test:80/", "https://a.test:443",
    "HTTP://A.test/", "https://u:p@a.test/", "https://a.test/a/../b/./c",
    paste0("https://a.test/", strrep("a", 2028L), "#abcd"),
    "https://a.test/caf\u00e9", "https://a.test/?q=\u6771#\u4eac",
    "https://a.test/a b", "https://a.test/a|b[c]?{d}", "https://a.test/#%zz",
    "https://a.test/%zz/../b", "https://a.test/?\\", "https://1.2.3.4/#b",
    "http://0x7f.1", "https://xn--bcher-kva.test/#b", "https://a.test:080/",
    "https://b\u00fccher.test/", "/a#b", "/a/../b?u=https://c.test/"
  )
  expect_identical(known(common), rep(TRUE, length(common)))
  others <- c(
    NA, "", "//a.test/#b", "ftp://a.test/#b", "https://[::1]/#b",
    "https://a%zz.test/", "https://1.2.3.999/", "a.test/a", "/a//b", "/a #b",
    "https://a.test/a/%2e%2e/../b",
    "https://a.test/a\\b", "https://a.test/a ", "https://a.test/caf\xe9",
    iconv("https://a.test/caf\u00e9", "UTF-8", "latin1"),
    "https://a.test/a\u2028b", "https://a.test/a\n#b",
    paste0("https://a.test/", strrep("a", 2028L), "#abcde")
  )
  expect_identical(known(others), rep(FALSE, length(others)))
  expect_identical(known(character()), logical())
})

test_that("a long URL that the shortcut refuses costs it little (#202)", {
  # 2,000 of these took 8 s with a pattern that tried every "/" in turn.
  urls <- sprintf("https://a.test/%s%d\\", strrep("a%41/", 400L), 1:2000)
  time <- system.time(known <- url_readings_v1(urls)$known)
  expect_false(any(known))
  expect_lt(time[["user.self"]], 3)
})

test_that("rurl reads each host once (#202)", {
  read <- new.env()
  read$urls <- character()
  serialize <- whatwg_serialize_v1
  local_mocked_bindings(whatwg_serialize_v1 = function(url) {
    read$urls <- c(read$urls, unique(url))
    serialize(url)
  })
  rows <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /3\n",
    c(paste0("https://b\u00fccher.test/", 1:50), paste0("/", 1:50)),
    "bot", reader = "google", url_normalization = "whatwg"
  )$results
  expect_identical(read$urls, "https://b\u00fccher.test/")
  # The disagreement check takes the reading that is there.
  robots_evaluate_text_v1("User-agent: *\nDisallow: /3\n",
                          paste0("https://b\u00fccher.test/", 1:50),
                          "bot", reader = "google")
  expect_identical(read$urls, rep("https://b\u00fccher.test/", 2L))
  # Without that check, the RFC 3986 reading needs no rurl.
  url <- "https://b\u00fccher.test/a/../b"
  got <- preprocess_matcher_url_v1(url, "rfc3986", decision_only = TRUE)
  expect_identical(read$urls, rep("https://b\u00fccher.test/", 2L))
  expect_identical(got$matcher_url, "https://b\u00fccher.test/b")
  expect_identical(
    rows$matcher_url,
    c(paste0("https://xn--bcher-kva.test/", 1:50), paste0("/", 1:50))
  )
  expect_identical(which(rows$url_decision == "disallow"),
                   c(3L, 30:39, 53L, 80:89))
})

test_that("each character is escaped as rurl escapes it (#202)", {
  # RFC 3986 section 2; URL Standard section 1.3. One character of each kind and
  # length, in the path, the query and the fragment.
  code <- c(0x20:0x7e, 0x80:0x17f, 0x300:0x310, 0x7ff:0x810, 0x2000:0x2030,
            0xd7ff, 0xe000, 0xfdd0, 0xfeff, 0xfffd:0xffff, 0x10000, 0x1f600,
            0x10ffff)
  char <- vapply(code, intToUtf8, "")
  urls <- c(paste0("https://u@A.test:81/", char, ":b/../c", char, "d?e", char,
                   "f#g", char, "h"),
            paste0("http://a.test/", char))
  short <- url_readings_v1(urls)
  slow <- one_by_one(urls)
  # Not known: a backslash in the path, a space at the end, and the three
  # separators that rurl refuses before a ":" in a URL with a port.
  expect_gt(sum(short$known), 2L * length(char) - 20L)
  expect_identical(rfc3986_matcher_urls_v1(urls, short),
                   rfc3986_matcher_urls_v1(urls, slow))
  expect_identical(whatwg_matcher_urls_v1(urls, short),
                   whatwg_matcher_urls_v1(urls, slow))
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

test_that("common URLs and rows of one source cost no step of their own", {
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
    rep(c("https://a.test/", "https://a.test:8443/", "https://u@A.test:443"),
        c(3L, 2L, 2L)),
    c("a", "b", "c", "a", "private/x", "?q#f", "/a/../private#f")
  )
  read_as <- replace(
    urls, 6:7, c("https://A.test:443?q", "https://A.test:443/private")
  )
  notes <- c(
    "userinfo removed (RFC 3986 \u00a73.2.1)",
    "fragment dropped (RFC 3986 \u00a73.5)"
  )
  notes <- c(rep(NA, 5L), paste(notes, collapse = "; "), paste(
    c("RFC 3986 \u00a75.2.4 removed dot segments", notes), collapse = "; "
  ))
  engines <- rep_len(c("google", "bing"), 7L)
  rows <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /private\n", urls, "bot", engines, engines
  )$results
  expect_identical(calls$urls, 0L)
  expect_identical(calls$policies, 2L)
  expect_identical(rows$url_decision,
                   replace(rep("allow", 7L), c(5L, 7L), "disallow"))
  expect_identical(rows$matcher_url, read_as)
  expect_identical(rows$url_preprocessing_note, notes)
  expect_identical(rows$preprocessing_disagreement, rep(FALSE, 7L))
  expect_identical(rows$disagreement_clients, rep(NA_character_, 7L))
})
