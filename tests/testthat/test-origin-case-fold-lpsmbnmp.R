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

test_that("a host after an extra slash is folded and checked too", {
  # rurl reads the host of `https:///` after the extra slash, so the test for
  # a second read covers the whole URL, not a guessed authority.
  expect_identical(
    robots_origin("https:///B\u00dcCHER.example/x"), folded_origin
  )
  expect_identical(
    robots_origin("https:///b\u00fccher.example/x"), folded_origin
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
# Each value is the same on rurl 3.1.0 and on rurl's development version.
test_that("the URL parse is the WHATWG URL Standard's", {
  expect_identical(
    robots_origin("https://evil.com\\@good.com/x"),
    "https://evil.com/robots.txt"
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

test_that("every rurl URL parse in R/ names its URL standard", {
  # Walk every function of the package namespace: each safe_parse_url() or
  # safe_parse_urls() call must pass `url_standard`, so a change to rurl's
  # default reading cannot move robotstxtr's (ROBO-bbnrfsky).
  ns <- asNamespace("robotstxtr")
  # The safe_parse_url() and safe_parse_urls() calls in `e`, nested ones too.
  parse_calls <- function(e) {
    if (!is.call(e) && !is.pairlist(e)) {
      return(list())
    }
    found <- list()
    if (is.call(e)) {
      fn <- e[[1L]]
      name <- if (is.call(fn) && identical(fn[[1L]], as.name("::"))) {
        as.character(fn[[3L]])
      } else if (is.name(fn)) {
        as.character(fn)
      } else {
        ""
      }
      if (name %in% c("safe_parse_url", "safe_parse_urls")) found <- list(e)
    }
    parts <- as.list(e)
    for (i in seq_along(parts)) {
      # An empty argument (`x[, 1]`) is the missing symbol: skip it.
      if (!identical(parts[[i]], quote(expr = ))) {
        found <- c(found, parse_calls(parts[[i]]))
      }
    }
    found
  }
  calls <- list()
  for (name in ls(ns, all.names = TRUE)) {
    f <- get(name, envir = ns)
    if (is.function(f) && !is.primitive(f)) {
      calls <- c(calls, parse_calls(body(f)))
    }
  }
  expect_gte(length(calls), 5L)
  for (call in calls) {
    expect_true("url_standard" %in% names(call), label = deparse1(call))
  }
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
