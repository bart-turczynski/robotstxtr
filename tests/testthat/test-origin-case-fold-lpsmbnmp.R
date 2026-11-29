# ROBO-lpsmbnmp: the origin key of an upper-case IDN host. rurl's default
# (legacy) parse punycodes an upper-case non-ASCII letter as written, so
# `BÜCHER.example` and `bücher.example` used to key as two origins.
# robots_host_fold() maps a non-ASCII host with UTS #46 (the WHATWG flags:
# no STD3 rules, no hyphen-position check, no DNS length check) before
# punycode, in robots_origin(), destination_origin() and redirect_url_parts().
# ASCII hosts are only lower-cased, and the URL parse is rurl's default.
#
# Hosts are synthetic and every non-ASCII character is written as an escape.

upper_url <- "https://BÜCHER.example/robots.txt"
lower_url <- "https://bücher.example/robots.txt"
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
    destination_origin("https://BÜCHER.example./robots.txt"),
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
    robots_origin("https://BüCHER.example/x"), folded_origin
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
})

test_that("UTS #46 runs without STD3 rules or a hyphen check", {
  expect_identical(
    robots_origin("https://bücher_x.example/x"),
    "https://xn--bcher_x-n2a.example/robots.txt"
  )
  expect_identical(
    robots_origin("https://r3---bücher.example/x"),
    robots_origin("https://R3---BÜCHER.example/x")
  )
})

test_that("a trailing ideographic full stop reads as a root dot", {
  expect_identical(
    robots_origin("https://bücher.example。/x"),
    "https://xn--bcher-kva.example./robots.txt"
  )
  expect_identical(
    destination_origin("https://bücher.example。/x"), folded_origin
  )
  expect_identical(
    redirect_url_parts("https://bücher.example。/x")$host,
    "xn--bcher-kva.example"
  )
})

test_that("a deviation character is kept (nontransitional)", {
  expect_identical(
    robots_origin("https://faß.de/x"), "https://xn--fa-hia.de/robots.txt"
  )
})

test_that("a host UTS #46 rejects is invalid input, with no fallback", {
  expect_identical(robots_origin("https://١1.example/x"), NA_character_)
  expect_identical(
    destination_origin("https://١1.example/x"), NA_character_
  )
  expect_null(redirect_url_parts("https://١1.example/x"))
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
    "https://evil.com／good.com/x",
    "https://example.com：8080/x",
    "https://user＠evil.com/x",
    "https://%EF%BC%8F.example/x",
    "https://evil.com%EF%BC%8Fgood.com/x",
    "https://example.com%EF%BC%9A8080/x",
    "https://user%EF%BC%A0evil.com/x"
  )
  delimiters <- c(
    "＠", "／", "：", "＃", "？", "％", "＼",
    "［", "］", " "
  )
  urls <- c(
    witnesses,
    paste0("https://a", delimiters, "b.example/x"),
    paste0("https://bücher", delimiters, "x.example/x")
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
    "https://evil.com／good.com/x",
    "https://user＠evil.com/x"
  ))
  expect_identical(x$map$fetch_outcome, c("input_invalid", "input_invalid"))
})

test_that("a Turkish locale does not change the fold", {
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  set <- suppressWarnings(Sys.setlocale("LC_CTYPE", "tr_TR.UTF-8"))
  skip_if(!nzchar(set), "tr_TR.UTF-8 locale not installed")
  expect_identical(robots_origin(upper_url), folded_origin)
  expect_identical(
    robots_origin("https://ÜBERLINGEN.EXAMPLE/x"),
    robots_origin("https://überlingen.example/x")
  )
  expect_identical(
    redirect_url_parts("https://ÜBERLINGEN.EXAMPLE/x")$host,
    redirect_url_parts("https://überlingen.example/x")$host
  )
})

# Tripwires: rurl's default parse is kept. A change to rurl's default reading
# (for example to the WHATWG one) turns these red.
test_that("the URL parse stays rurl's default reading", {
  expect_identical(
    robots_origin("https://evil.com\\@good.com/x"),
    "https://good.com/robots.txt"
  )
  expect_identical(
    redirect_url_parts("https://evil.com\\@good.com/x")$host, "good.com"
  )
  expect_identical(robots_origin("http://127.1/x"), NA_character_)
  expect_null(redirect_url_parts("http://127.1/x"))
  expect_identical(robots_origin("https:\\\\example.com\\x"), NA_character_)
  expect_null(redirect_url_parts("https:\\\\example.com\\x"))
})

test_that("fullwidth localhost and a dotted metadata variant are refused", {
  origin_no_fetch()
  x <- robots_fetch(c(
    "https://ＬＯＣＡＬＨＯＳＴ/x",
    "http://metadata。google。internal/x"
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
    "http://metadata。google。internal/x", "bot"
  )
  expect_true(is.na(y$results$allowed))
  expect_identical(y$results$decision_source, "fetch_unknown")
  expect_identical(
    robots_origin("http://metadata．google．internal/x"),
    "http://metadata.google.internal/robots.txt"
  )
})
