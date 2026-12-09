# ROBO-lpsmbnmp: the origin key of an upper-case IDN host. rurl's legacy
# parse punycoded an upper-case non-ASCII letter as written, so
# `B\u00dcCHER.example` and `b\u00fccher.example` used to key as two origins.
# robots_host_fold() maps a non-ASCII host with UTS #46 (the WHATWG flags:
# no STD3 rules, no hyphen-position check, no DNS length check) before
# punycode, in robots_origin(), destination_origin() and redirect_url_parts().
# ASCII hosts are only lower-cased. The URL parse names the WHATWG URL
# Standard (ROBO-bbnrfsky), not rurl's default.
#
# Hosts are synthetic and every non-ASCII character is written as an escape.

upper_url <- "https://B\u00dcCHER.example/robots.txt"
lower_url <- "https://b\u00fccher.example/robots.txt"
percent_url <- "https://B%C3%9CCHER.example/robots.txt"
folded_origin <- "https://xn--bcher-kva.example/robots.txt"

origin_no_fetch <- function(env = parent.frame()) {
  local_mocked_bindings(
    acquire_fetch = function(binding) stop("must not fetch: ", binding$url),
    .env = env
  )
}

test_that("robots_origin() folds an upper-case IDN host", {
  expect_identical(robots_origin(lower_url), folded_origin)
  expect_identical(robots_origin(upper_url), folded_origin)
  expect_identical(robots_origin(percent_url), folded_origin)
})

test_that("destination_origin() folds an upper-case IDN host", {
  expect_identical(destination_origin(lower_url), folded_origin)
  expect_identical(destination_origin(upper_url), folded_origin)
  expect_identical(destination_origin(percent_url), folded_origin)
  expect_identical(
    destination_origin("https://B\u00dcCHER.example./robots.txt"),
    folded_origin
  )
})

test_that("redirect_url_parts() folds an upper-case IDN host", {
  expect_identical(redirect_url_parts(lower_url)$host, "xn--bcher-kva.example")
  expect_identical(redirect_url_parts(upper_url)$host, "xn--bcher-kva.example")
  expect_identical(
    redirect_url_parts(percent_url)$host, "xn--bcher-kva.example"
  )
  expect_identical(redirect_url_parts(upper_url)$path, "/robots.txt")
})

test_that("an ASCII-only or A-label spelling already folds", {
  expect_identical(
    robots_origin("https://XN--BCHER-KVA.EXAMPLE/x"), folded_origin
  )
  expect_identical(
    robots_origin("https://B\u00fcCHER.example/x"), folded_origin
  )
})

test_that("an ASCII host is only lower-cased, as before", {
  expect_identical(
    robots_origin("https://FOO_BAR.example.com/x"),
    "https://foo_bar.example.com/robots.txt"
  )
  expect_identical(
    robots_origin("https://r3---sn-4g5e6nzz.googlevideo.com/x"),
    "https://r3---sn-4g5e6nzz.googlevideo.com/robots.txt"
  )
  long_label <- strrep("a", 64L)
  expect_identical(
    robots_origin(paste0("https://", long_label, ".example.com/x")),
    paste0("https://", long_label, ".example.com/robots.txt")
  )
  expect_identical(
    redirect_url_parts("https://FOO_BAR.example.com/x")$host,
    "foo_bar.example.com"
  )
  expect_identical(
    robots_origin("https://%31%32%37.0.0.1/x"),
    "https://127.0.0.1/robots.txt"
  )
  # An invalid A-label is ASCII: it is not run through UTS #46.
  expect_identical(
    robots_origin("https://XN--ZZ.example/x"),
    "https://xn--zz.example/robots.txt"
  )
  # A %-encoded host that decodes to ASCII is ASCII too: it is not run
  # through UTS #46, which would refuse the invalid A-label.
  expect_identical(
    robots_origin("https://%78n--zz.example/x"),
    "https://xn--zz.example/robots.txt"
  )
  expect_identical(
    redirect_url_parts("https://%78n--zz.example/x")$host, "xn--zz.example"
  )
  # A `%` or non-ASCII byte in the path, query or fragment leaves an ASCII
  # host as it was.
  expect_identical(
    robots_origin("https://FOO_BAR.example.com/%41?q=%42#%43"),
    "https://foo_bar.example.com/robots.txt"
  )
  expect_identical(
    robots_origin("https://XN--ZZ.example/r\u00fc?\u00fc#\u00fc"),
    "https://xn--zz.example/robots.txt"
  )
  expect_identical(
    redirect_url_parts("https://XN--ZZ.example/%41")$host, "xn--zz.example"
  )
})

test_that("a host after an extra slash is no host, folded or not", {
  # rurl reads the host of `https:///` after the extra slash. That authority
  # is empty, so the URL has no origin key whatever the host's case
  # (ROBO-ujuviczh); the fold and the fullwidth `/` check of a host written
  # in the authority are pinned above and below.
  expect_identical(
    robots_origin("https:///B\u00dcCHER.example/x"), NA_character_
  )
  expect_identical(
    robots_origin("https:///b\u00fccher.example/x"), NA_character_
  )
  expect_identical(
    robots_origin("https:///evil.com\uff0fgood.com/x"), NA_character_
  )
})

test_that("UTS #46 runs without STD3 rules or a hyphen check", {
  expect_identical(
    robots_origin("https://b\u00fccher_x.example/x"),
    "https://xn--bcher_x-n2a.example/robots.txt"
  )
  expect_identical(
    robots_origin("https://r3---b\u00fccher.example/x"),
    robots_origin("https://R3---B\u00dcCHER.example/x")
  )
})

test_that("a trailing ideographic full stop reads as a root dot", {
  expect_identical(
    robots_origin("https://b\u00fccher.example\u3002/x"),
    "https://xn--bcher-kva.example./robots.txt"
  )
  expect_identical(
    destination_origin("https://b\u00fccher.example\u3002/x"), folded_origin
  )
  expect_identical(
    redirect_url_parts("https://b\u00fccher.example\u3002/x")$host,
    "xn--bcher-kva.example"
  )
  # The fullwidth and halfwidth full stops too (CRAN punycoder 1.3.0 refuses
  # all three at the end of a host unless they are mapped to `.` first).
  for (stop in c("\uff0e", "\uff61")) {
    url <- paste0("https://b\u00fccher.example", stop, "/x")
    expect_identical(destination_origin(url), folded_origin, info = url)
  }
})

test_that("a deviation character is kept (nontransitional)", {
  expect_identical(
    robots_origin("https://fa\u00df.de/x"), "https://xn--fa-hia.de/robots.txt"
  )
})

test_that("a host UTS #46 rejects is invalid input, with no fallback", {
  expect_identical(robots_origin("https://\u{0661}1.example/x"), NA_character_)
  expect_identical(
    destination_origin("https://\u{0661}1.example/x"), NA_character_
  )
  expect_null(redirect_url_parts("https://\u{0661}1.example/x"))
  # The scheme guard's grepl() warns on the invalid byte, as before.
  expect_identical(
    suppressWarnings(robots_origin("https://b\xffcher.example/x")),
    NA_character_
  )
})

test_that("a folded host holding a URL delimiter is invalid input", {
  # Without STD3 rules UTS #46 maps a fullwidth delimiter or NBSP to its
  # ASCII form; WHATWG's forbidden-domain-code-point check refuses the host.
  witnesses <- c(
    "https://evil.com\uff0fgood.com/x",
    "https://example.com\uff1a8080/x",
    "https://user\uff20evil.com/x",
    "https://%EF%BC%8F.example/x",
    "https://evil.com%EF%BC%8Fgood.com/x",
    "https://example.com%EF%BC%9A8080/x",
    "https://user%EF%BC%A0evil.com/x"
  )
  delimiters <- c(
    "\uff20", "\uff0f", "\uff1a", "\uff03", "\uff1f", "\uff05", "\uff3c",
    "\uff3b", "\uff3d", "\u00a0"
  )
  urls <- c(
    witnesses,
    paste0("https://a", delimiters, "b.example/x"),
    paste0("https://b\u00fccher", delimiters, "x.example/x")
  )
  for (url in urls) {
    expect_identical(robots_origin(url), NA_character_, info = url)
    expect_identical(destination_origin(url), NA_character_, info = url)
    expect_null(redirect_url_parts(url), info = url)
  }
})

test_that("a fullwidth delimiter never reaches a fetch", {
  origin_no_fetch()
  x <- robots_fetch(c(
    "https://evil.com\uff0fgood.com/x",
    "https://user\uff20evil.com/x"
  ))
  expect_identical(x$map$fetch_outcome, c("input_invalid", "input_invalid"))
})

test_that("a full URL rule on an invalid host draws no full-URL advice", {
  # destination_origin() is NA, so the validator keeps the plain message, as
  # it does for an invalid ASCII host.
  d <- robots_validate_text(enc2utf8(
    "User-agent: *\nDisallow: https://evil.com\uff0fgood.com/private\n"
  ))$diagnostics
  rows <- d[d$line == 2L, , drop = FALSE]
  expect_identical(rows$code, "rule_missing_leading_slash")
  expect_identical(
    rows$message,
    paste0(
      "Pattern does not start with '/' or '*'; URL paths always start ",
      "with '/', so this rule never matches."
    )
  )
  expect_false(grepl("path and query instead", rows$message, fixed = TRUE))
})

test_that("a leading empty label is refused, not fetched", {
  # CRAN punycoder 1.3.0 rejects the empty label (input_invalid); a later
  # one keeps it and the SSRF guard refuses the host (ssrf_blocked).
  origin_no_fetch()
  x <- robots_fetch("https://.b\u00fc.example/x")
  expect_true(x$map$fetch_outcome %in% c("input_invalid", "ssrf_blocked"))
})

test_that("a Turkish locale does not change the fold", {
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  set <- suppressWarnings(Sys.setlocale("LC_CTYPE", "tr_TR.UTF-8"))
  skip_if(!nzchar(set), "tr_TR.UTF-8 locale not installed")
  expect_identical(robots_origin(upper_url), folded_origin)
  expect_identical(
    robots_origin("https://\u00dcBERLINGEN.EXAMPLE/x"),
    robots_origin("https://\u00fcberlingen.example/x")
  )
  expect_identical(
    redirect_url_parts("https://\u00dcBERLINGEN.EXAMPLE/x")$host,
    redirect_url_parts("https://\u00fcberlingen.example/x")$host
  )
})

# Tripwires (ROBO-bbnrfsky): the URL parse is the WHATWG URL Standard's,
# named in every rurl call rather than left to rurl's default. `\` ends the
# host, so `evil.com\@good.com` is `evil.com`, and `127.1` is `127.0.0.1`.
# robots_origin() refuses `evil.com\@good.com` all the same: the raw `\`
# splits it from the matcher's path (origin_reading_split()). Each value is
# the same on rurl 3.1.0 and on rurl's development version.
test_that("the URL parse is the WHATWG URL Standard's", {
  expect_identical(
    robots_origin("https://evil.com\\@good.com/x"), NA_character_
  )
  expect_identical(
    redirect_url_parts("https://evil.com\\@good.com/x")$host, "evil.com"
  )
  expect_identical(
    robots_origin("http://127.1/x"), "http://127.0.0.1/robots.txt"
  )
  expect_identical(redirect_url_parts("http://127.1/x")$host, "127.0.0.1")
  expect_identical(
    redirect_url_parts("https:\\\\example.com\\x")$host, "example.com"
  )
  # robots_origin() still refuses it: its scheme guard wants `://`.
  expect_identical(robots_origin("https:\\\\example.com\\x"), NA_character_)
})

# The verdicts the WHATWG reading moved (ROBO-bbnrfsky; ADR 0003 §9). Each
# value is the same on rurl 3.1.0 and on rurl's development version.
test_that("only the redirect log strips a tab in the host or after `//`", {
  # The redirect log reads it stripped; the origin key refuses any raw tab
  # (origin_reading_split(), arm b), and so does the Sitemap check's byte
  # precheck (ROBO-ujuviczh, which reverses ROBO-bbnrfsky's stripped reading).
  for (url in c("http://exa\tmple.com/x", "http://\texample.com/x")) {
    expect_identical(robots_origin(url), NA_character_,
                     label = encodeString(url))
    expect_identical(redirect_url_parts(url)$host, "example.com")
    expect_identical(sitemap_value_diagnostic(url)$code, "invalid_sitemap_url",
                     label = encodeString(url))
  }
})

test_that("a numeric IPv4 host is the address it names", {
  cases <- c(
    "http://0x7f.1/x" = "127.0.0.1", "http://0177.0.0.1/x" = "127.0.0.1",
    "http://2130706433/x" = "127.0.0.1", "http://0x7f000001/x" = "127.0.0.1",
    "http://127.0.1/x" = "127.0.0.1", "http://10.1/x" = "10.0.0.1",
    "http://0/x" = "0.0.0.0", "http://169.254.43518/x" = "169.254.169.254",
    "http://0xa9fea9fe/x" = "169.254.169.254"
  )
  for (url in names(cases)) {
    host <- cases[[url]]
    expect_identical(robots_origin(url),
                     paste0("http://", host, "/robots.txt"), label = url)
    expect_identical(redirect_url_parts(url)$host, host, label = url)
    expect_identical(sitemap_value_diagnostic(url)$code,
                     "sitemap_internal_host", label = url)
    expect_identical(sitemap_value_diagnostics(url)[[1L]]$code,
                     "sitemap_internal_host", label = url)
  }
})

test_that("the last `@` ends the userinfo", {
  # The redirect log and the Sitemap check read host c.example; the origin
  # key refuses it, as RFC 3986 refuses that authority (arm c).
  url <- "http://a@b@c.example/x"
  expect_identical(robots_origin(url), NA_character_)
  expect_identical(redirect_url_parts(url)$host, "c.example")
  expect_null(sitemap_value_diagnostic(url))
})

test_that("a numeric last label or a forbidden host code point is invalid", {
  for (url in c("http://foo.0x10/x", "http://exa|mple.com/x",
                "http://\u2488.example/x")) {
    label <- encodeString(url)
    expect_identical(robots_origin(url), NA_character_, label = label)
    expect_null(redirect_url_parts(url), label = label)
    expect_identical(sitemap_value_diagnostic(url)$code,
                     "invalid_sitemap_url", label = label)
    expect_identical(sitemap_value_diagnostics(url)[[1L]]$code,
                     "invalid_sitemap_url", label = label)
  }
})

test_that("an IPv4-mapped IPv6 host keys in hex pieces", {
  url <- "http://[::ffff:127.0.0.1]/x"
  expect_identical(robots_origin(url), "http://[::ffff:7f00:1]/robots.txt")
  expect_identical(redirect_url_parts(url)$host, "[::ffff:7f00:1]")
})

test_that("redirect_url_parts() reads a slashless or backslashed authority", {
  # None of these authorities is empty, so empty_authority() lets each through
  # (ROBO-ujuviczh). robots_origin() refuses each through its `://` guard, and
  # the Sitemap check through its scheme precheck.
  cases <- list(
    "http:example.com/s.xml" = c("example.com", "/s.xml"),
    "http:/example.com/s.xml" = c("example.com", "/s.xml"),
    "http:\\\\localhost\\x" = c("localhost", "/x")
  )
  for (url in names(cases)) {
    label <- encodeString(url)
    parts <- redirect_url_parts(url)
    expect_identical(c(parts$host, parts$path), cases[[url]], label = label)
    expect_identical(robots_origin(url), NA_character_, label = label)
    expect_identical(sitemap_value_diagnostic(url)$code,
                     "invalid_sitemap_url", label = label)
  }
})

test_that("dot segments are dropped from the path", {
  expect_identical(
    redirect_url_parts("https://example.com/s.xml\\..\\x")$path, "/x"
  )
  expect_identical(robots_url_key("https://example.com/a/../robots.txt"),
                   "https://example.com/robots.txt")
})

# ROBO-bbnrfsky, owner's rule A-narrow: robots_origin() refuses a URL whose
# WHATWG reading and the raw string the matcher reads split apart (the arms
# of origin_reading_split(), pinned below). A URL that differs between the
# two only in percent-encoding or dot segments keys as before. Arm c also
# refuses an authority RFC 3986 refuses, so an RFC-invalid userinfo such as
# `https://u x:p@good.com/x` has no key, though the WHATWG reading would only
# have percent-encoded it. A `;` in the path or query keeps its key; one in
# the authority does not (arm d).
test_that("a URL both readings split alike keeps its origin key", {
  cases <- c(
    "https://example.com/x" = "https://example.com/robots.txt",
    "https://example.com/a?b=c" = "https://example.com/robots.txt",
    "https://example.com/search?name=O'Brien" =
      "https://example.com/robots.txt",
    "https://example.com/a/./b" = "https://example.com/robots.txt",
    "https://example.com/a/../b" = "https://example.com/robots.txt",
    "https://example.com/%2e%2e/x" = "https://example.com/robots.txt",
    "https://example.com/a\"<>{}^b" = "https://example.com/robots.txt",
    "https://example.com/a b" = "https://example.com/robots.txt",
    "https://example.com/%7e" = "https://example.com/robots.txt",
    "https://example.com:8080/x" = "https://example.com:8080/robots.txt",
    "https://user:pw@example.com/x" = "https://example.com/robots.txt",
    "https://a%40b@example.com/x" = "https://example.com/robots.txt",
    "https://example.com/x?" = "https://example.com/robots.txt",
    "https://example.com/x?a=b\\c" = "https://example.com/robots.txt",
    "https://example.com/x#a\\b" = "https://example.com/robots.txt",
    "https://example.com/a;b" = "https://example.com/robots.txt",
    "https://example.com/x?x=;" = "https://example.com/robots.txt",
    "https://example.com/x#;" = "https://example.com/robots.txt"
  )
  for (url in names(cases)) {
    expect_identical(robots_origin(url), cases[[url]],
                     label = encodeString(url))
  }
  # Non-ASCII URLs stay out of the names above: R translates names to the
  # native encoding, so a C locale would turn them into `<U+00FC>` text.
  non_ascii <- list(
    c("https://example.com/caf\u00e9?q=\u00e9",
      "https://example.com/robots.txt"),
    c("https://b\u00fccher.example/x",
      "https://xn--bcher-kva.example/robots.txt"),
    c("https://\uff21.example/x", "https://a.example/robots.txt")
  )
  for (case in non_ascii) {
    expect_identical(robots_origin(case[[1L]]), case[[2L]],
                     label = encodeString(case[[1L]]))
  }
  expect_identical(robots_url_key("https://example.com/a/../robots.txt"),
                   "https://example.com/robots.txt")
})

test_that("a URL the readings split apart has no origin key", {
  # One arm each of origin_reading_split(): (a) a raw `\` before the query,
  # (b) a raw tab, LF or CR, (c) an authority RFC 3986 reads apart or
  # refuses, (d) a raw `;` in the authority, where Google's matcher starts
  # the path.
  arms <- list(
    a = c("https://evil.com\\@good.com/x", "https://example.com/a\\b"),
    b = c("http://example.com/a\tb", "http://example.com/a\nb",
          "http://example.com/x?q=\r", "http://exa\tmple.com/x"),
    c = c("http://a@b@c.example/x", "https://user:p@ss@example.com/x",
          "https://u x:p@good.com/x"),
    d = c("https://user;@good.com/private", "https://good.com;@evil.com/x",
          "https://exa;mple.com/x", "https://a;b@example.com/x",
          "https://example.com;/x")
  )
  for (url in unlist(arms)) {
    label <- encodeString(url)
    expect_identical(robots_origin(url), NA_character_, label = label)
    expect_identical(destination_origin(url), NA_character_, label = label)
  }
  # Arm c's comparison, on its own: once the RFC 3986 host is read again the
  # WHATWG way, no URL tried here reaches it with an authority RFC 3986
  # accepts, so it is pinned against a WHATWG host that differs.
  expect_false(origin_reading_split("https://example.com/x", "example.com"))
  expect_true(origin_reading_split("https://example.com/x", "other.example"))
  # An empty raw authority has no RFC 3986 host, so arm c refuses it as well
  # (ROBO-ujuviczh; robots_origin() refuses it before, by empty_authority()).
  expect_true(origin_reading_split("https:///example.com/x", "example.com"))
})

test_that("a non-ASCII authority keys alike when rurl's rfc3986 is strict", {
  # rurl after 3.1.0 refuses a non-ASCII character as written under
  # "rfc3986" (RFC 3986 section 2). The mock does so on 3.1.0 too, so the
  # gate holds the encoding step whichever rurl it installs (ROBO-srbvuidu).
  real <- rurl::safe_parse_url
  seen <- new.env()
  seen$strict <- 0L
  local_mocked_bindings(
    safe_parse_url = function(url, ..., url_standard) {
      if (identical(url_standard, "rfc3986")) {
        seen$strict <- seen$strict + 1L
        if (grepl("[^\\x01-\\x7F]", url, perl = TRUE, useBytes = TRUE)) {
          return(NULL)
        }
      }
      real(url, ..., url_standard = url_standard)
    },
    .package = "rurl"
  )
  kept <- list(
    c(lower_url, folded_origin),
    c(upper_url, folded_origin),
    c(percent_url, folded_origin),
    c(iconv(lower_url, "UTF-8", "latin1"), folded_origin),
    c("https://\u00fc:\u00e9@b\u00fccher.example:8443/x",
      "https://xn--bcher-kva.example:8443/robots.txt"),
    c("https://\u00fc@example.com/x", "https://example.com/robots.txt"),
    c("https://b\u00fccher\u3002example/x", folded_origin),
    c("https://example.com\u3002/x", "https://example.com./robots.txt"),
    # rurl 3.1.0 refused this one as written, though not without the port.
    c("https://\ufeffh.example:8080/x", "https://h.example:8080/robots.txt")
  )
  for (case in kept) {
    expect_identical(robots_origin(case[[1L]]), case[[2L]],
                     label = encodeString(case[[1L]]))
  }
  expect_identical(seen$strict, length(kept))
  split <- c("https://b\u00fccher.example\\@good.com/x",
             "https://b\u00fccher.example;@good.com/x",
             "https://\u00fc;@good.com/x",
             "https://\u00fc@b@good.com/x",
             "https://a@b@b\u00fccher.example/x",
             "https://\u00fc x@good.com/x",
             "https://evil.com\uff0fgood.com/x",
             "https://evil.com\uff20good.com/x")
  for (url in split) {
    expect_identical(robots_origin(url), NA_character_,
                     label = encodeString(url))
  }
})

test_that("only a host's escaped non-ASCII octets are decoded", {
  expect_identical(decode_high_octets("example.com"), "example.com")
  expect_identical(decode_high_octets("b%C3%BCcher.example%e3%80%82"),
                   "b\u00fccher.example\u3002")
  # An escaped delimiter or percent sign stays escaped.
  expect_identical(decode_high_octets("%C3%BC%2F%40%25C3"), "\u00fc%2F%40%25C3")
  # Not UTF-8 once decoded: left as it was.
  expect_identical(decode_high_octets("b%FCcher.example"), "b%FCcher.example")
})

test_that("a split URL is invalid input to every caller keying an origin", {
  # No request is made: every row is refused before the fetch.
  urls <- c("https://user;@good.com/private", "https://good.com;@evil.com/x",
            "https://evil.com\\@good.com/x", "http://example.com/a\tb")
  got <- allowed_by_robots_url(urls, "Googlebot")$results
  expect_identical(got$fetch_outcome, rep("input_invalid", length(urls)))
  expect_identical(got$decision_source, rep("input_unknown", length(urls)))
  expect_identical(got$error_class, rep("robots_invalid_url", length(urls)))
  v1 <- robots_evaluate_url_v1(urls, "Googlebot", "google", "google")$results
  expect_identical(v1$reason, rep("input_invalid", length(urls)))
  expect_identical(v1$error_class, rep("robots_invalid_url", length(urls)))
})

test_that("under the whatwg reading the v1 facade keys the serialized URL", {
  # The matcher reads the WHATWG serialization under "whatwg", so the raw
  # string splits nothing there: the row keys the serialization's origin,
  # as robots_evaluate_text_v1() matches it. A loopback host keeps every
  # row offline: the SSRF guard refuses it before any request.
  urls <- c("http://127.0.0.1/a\\b", "http://127.0.0.1/a\tb")
  as_given <- robots_evaluate_url_v1(urls, "Googlebot", "google", "google",
                                     url_normalization = "rfc3986")$results
  expect_identical(as_given$reason, rep("input_invalid", 2L))
  expect_identical(as_given$source_id, rep(NA_character_, 2L))
  for (whatwg in list(list(url_normalization = "whatwg"),
                      list(url_steps = "whatwg_serialize"))) {
    rows <- do.call(robots_evaluate_url_v1, c(
      list(urls, "Googlebot", "google", "google"), whatwg
    ))$results
    expect_identical(rows$matcher_url,
                     c("http://127.0.0.1/a/b", "http://127.0.0.1/ab"))
    expect_identical(rows$reason, rep("safety_refused", 2L))
    expect_identical(rows$source_id, rep("robots_1", 2L))
  }
  text <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /a/b\n", urls, "Googlebot", "google",
    "google", url_normalization = "whatwg"
  )$results
  expect_identical(text$reason, c("rule_disallow", "default_allow"))
})

test_that("edge input gets its pinned origin, host and Sitemap code", {
  # Each row: the origin key, redirect_url_parts()'s host (NA for NULL) and
  # the Sitemap check's code (NA for no row). Invalid input is NA, NULL and
  # `invalid_sitemap_url`, never an error. A latin1-marked upper-case IDN
  # host reads as its UTF-8 spelling and folds (rurl's legacy reading made
  # it invalid input).
  invalid_utf8 <- "https://b\xffcher.example/x"
  latin1 <- "https://B\xdcCHER.example/x"
  Encoding(latin1) <- "latin1"
  cases <- list(
    list(NA_character_, NA_character_, NA_character_, "invalid_sitemap_url"),
    list("", NA_character_, NA_character_, "invalid_sitemap_url"),
    list(invalid_utf8, NA_character_, NA_character_, "invalid_sitemap_url"),
    list("https://exa mple.com/x", NA_character_, NA_character_,
         "invalid_sitemap_url"),
    list("https://exa<mple.com/x", NA_character_, NA_character_,
         "invalid_sitemap_url"),
    list(latin1, "https://xn--bcher-kva.example/robots.txt",
         "xn--bcher-kva.example", NA_character_)
  )
  for (case in cases) {
    url <- case[[1L]]
    label <- encodeString(url)
    got_origin <- expect_no_error(suppressWarnings(robots_origin(url)))
    expect_identical(got_origin, case[[2L]], label = label)
    parts <- expect_no_error(suppressWarnings(redirect_url_parts(url)))
    host <- if (is.null(parts)) NA_character_ else parts$host
    expect_identical(host, case[[3L]], label = label)
    found <- expect_no_error(suppressWarnings(sitemap_value_diagnostic(url)))
    code <- if (is.null(found)) NA_character_ else found$code
    expect_identical(code, case[[4L]], label = label)
  }
})

# The rurl functions that take a URL reading, each with the argument that
# names it: `url_standard`, or `standard` for serialize_url() and its kin.
rurl_reading_args <- function() {
  rurl_ns <- asNamespace("rurl")
  out <- character()
  for (name in getNamespaceExports("rurl")) {
    f <- get(name, envir = rurl_ns)
    if (is.function(f) && !is.primitive(f)) {
      arg <- intersect(c("url_standard", "standard"), names(formals(f)))
      if (length(arg)) out[[name]] <- arg[[1L]]
    }
  }
  out
}

# The findings of the source guard below in the functions `fns`: a direct
# call to a reading function of `readers` that does not name its reading
# argument, and any other reference to one (an alias, `do.call()`,
# `lapply(x, rurl::...)`, a string handed to do.call() or match.fun()).
# Bodies and formals are both walked. `calls` counts the direct calls seen.
rurl_reading_findings <- function(fns, readers) {
  colon <- list(as.name("::"), as.name(":::"))
  rurl_ref <- function(e) {
    is.call(e) && any(vapply(colon, identical, NA, e[[1L]])) &&
      identical(e[[2L]], as.name("rurl")) &&
      as.character(e[[3L]]) %in% names(readers)
  }
  by_name <- c("do.call", "match.fun", "get", "getExportedValue", "get0")
  # An environment, so the recursive walk adds to it in place.
  out <- new.env()
  out$findings <- character()
  out$calls <- 0L
  # Walk each part of `parts`, skipping an empty argument (`x[, 1]`), the
  # missing symbol, which cannot even be bound to a loop variable.
  walk_parts <- function(parts) {
    for (i in seq_along(parts)) {
      if (!identical(parts[[i]], quote(expr = ))) walk(parts[[i]])
    }
  }
  walk <- function(e) {
    if (is.call(e)) {
      fn <- e[[1L]]
      args <- as.list(e)[-1L]
      direct <- if (rurl_ref(fn)) {
        as.character(fn[[3L]])
      } else if (is.name(fn) && as.character(fn) %in%
                   c("safe_parse_url", "safe_parse_urls")) {
        as.character(fn)
      } else {
        NA_character_
      }
      if (!is.na(direct)) {
        out$calls <- out$calls + 1L
        if (!readers[[direct]] %in% names(args)) {
          out$findings <- c(out$findings, deparse1(e))
        }
      } else if (rurl_ref(e)) {
        out$findings <- c(out$findings, deparse1(e))
        return(invisible())
      } else if (is.name(fn) && as.character(fn) %in% by_name) {
        for (i in seq_along(args)) {
          if (is.character(args[[i]]) && any(args[[i]] %in% names(readers))) {
            out$findings <- c(out$findings, deparse1(e))
            break
          }
        }
      }
      if (!is.na(direct)) {
        # The callee is fine; walk its arguments only.
        walk_parts(args)
        return(invisible())
      }
    }
    if (is.call(e) || is.pairlist(e) || is.expression(e)) {
      walk_parts(as.list(e))
    }
    invisible()
  }
  for (f in fns) {
    walk(formals(f))
    walk(body(f))
  }
  list(findings = out$findings, calls = out$calls)
}

test_that("every rurl URL parse in R/ names its URL standard", {
  # Walk every function of the package namespace, body and formals: each
  # call to a rurl function that takes a URL reading must name it, and none
  # may be reached another way, so a change to rurl's default reading cannot
  # move robotstxtr's (ROBO-bbnrfsky).
  readers <- rurl_reading_args()
  expect_true(all(c("safe_parse_url", "safe_parse_urls", "resolve_url",
                    "get_domain", "serialize_url") %in% names(readers)))
  ns <- asNamespace("robotstxtr")
  fns <- list()
  for (name in ls(ns, all.names = TRUE)) {
    f <- get(name, envir = ns)
    if (is.function(f) && !is.primitive(f)) fns[[name]] <- f
  }
  got <- rurl_reading_findings(fns, readers)
  expect_gte(got$calls, 9L)
  expect_identical(got$findings, character())
})

test_that("the source guard flags a reading reached any other way", {
  readers <- rurl_reading_args()
  flagged <- function(f) {
    length(rurl_reading_findings(list(f), readers)$findings)
  }
  expect_identical(flagged(function(u) {
    rurl::safe_parse_url(u, url_standard = "whatwg")
  }), 0L)
  expect_identical(flagged(function(u) rurl::safe_parse_url(u)), 1L)
  expect_identical(flagged(function(u) rurl::get_domain(u)), 1L)
  expect_identical(flagged(function(u) {
    rurl::serialize_url(u, url_standard = "whatwg")
  }), 1L)
  expect_identical(flagged(function(u) {
    p <- rurl::safe_parse_url
    p(u, url_standard = "whatwg")
  }), 1L)
  expect_identical(flagged(function(u) {
    do.call(rurl::safe_parse_url, list(u, url_standard = "whatwg"))
  }), 1L)
  expect_identical(flagged(function(u) lapply(u, rurl::safe_parse_urls)), 1L)
  expect_identical(flagged(function(u) {
    do.call("resolve_url", list(u))
  }), 1L)
  expect_identical(flagged(function(u, parse = rurl::safe_parse_url) {
    parse(u)
  }), 1L)
})

test_that("fullwidth localhost and a dotted metadata variant are refused", {
  origin_no_fetch()
  x <- robots_fetch(c(
    "https://\uff2c\uff2f\uff23\uff21\uff2c\uff28\uff2f\uff33\uff34/x",
    "http://metadata\u3002google\u3002internal/x"
  ))
  expect_identical(
    x$robots$robots_url,
    c(
      "https://localhost/robots.txt",
      "http://metadata.google.internal/robots.txt"
    )
  )
  expect_identical(x$robots$fetch_outcome, c("ssrf_blocked", "ssrf_blocked"))
  expect_identical(
    x$robots$error_message,
    c(
      "Blocked by SSRF guard (loopback).",
      "Blocked by SSRF guard (cloud-metadata)."
    )
  )
  y <- allowed_by_robots_url(
    "http://metadata\u3002google\u3002internal/x", "bot"
  )
  expect_true(is.na(y$results$allowed))
  expect_identical(y$results$decision_source, "fetch_unknown")
  expect_identical(
    robots_origin("http://metadata\uff0egoogle\uff0einternal/x"),
    "http://metadata.google.internal/robots.txt"
  )
})
