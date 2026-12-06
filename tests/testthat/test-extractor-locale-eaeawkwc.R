# The Bing and Yandex request-target extractors under LC_CTYPE C
# (ROBO-eaeawkwc).
#
# A URL string with no declared encoding (Encoding "unknown", as rawToChar()
# gives) crosses the cpp11 boundary of each extractor, which translates it
# from the native encoding to UTF-8. Under LC_CTYPE C the native charset is
# ASCII, so each non-ASCII byte becomes a "<xx>" escape, the target grows, and
# the decision changes. The locale is switched in-process, so these tests bite
# on any machine, not only on the gate's LC_ALL=C leg.

skip_if_not(
  is.function(tryCatch(robotstxtr_bing_eval_batch_, error = function(e) NULL)),
  "native bing binding not built (pure-R install)"
)

# Run `code` with LC_CTYPE set to the first of `locales` that the platform
# accepts; skip when it has none of them.
el_with_ctype <- function(locales, code) {
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  for (locale in locales) {
    set <- suppressWarnings(Sys.setlocale("LC_CTYPE", locale))
    if (identical(set, locale)) {
      return(force(code))
    }
  }
  skip(paste("none of", toString(locales), "is available"))
}

el_utf8_locales <- c("C.UTF-8", "en_US.UTF-8")

# The ticket's reproduction: a URL whose path ends in U+00E9 as the two UTF-8
# bytes C3 A9, in an unmarked string, and a body disallowing that path.
el_url <- function() {
  rawToChar(c(charToRaw("https://example.com/caf"), as.raw(c(0xc3, 0xa9))))
}
el_body <- function() {
  rawToChar(c(
    charToRaw("User-agent: *\nDisallow: /caf"), as.raw(c(0xc3, 0xa9)),
    charToRaw("\n")
  ))
}
el_target <- as.raw(c(0x2f, 0x63, 0x61, 0x66, 0xc3, 0xa9))

el_bing <- function(url) charToRaw(bing_extract_request_target(url))
# The Yandex extractor as match_yandex_v1() calls it.
el_yandex <- function(url) charToRaw(yandex_extract_request_target(url))

el_decision <- function(backend) {
  token <- switch(backend, bing = "bingbot", yandex = "Yandex")
  ruleset <- switch(backend, bing = "assumed_rfc9309", yandex = "yandex")
  robots_evaluate_text_v1(
    el_body(), el_url(), token, ruleset, backend
  )$results$url_decision
}

test_that("the reproduction URL is unmarked", {
  expect_identical(Encoding(el_url()), "unknown")
})

# Bing holds the café rule inert and Yandex never matches a raw non-ASCII
# rule (ROBO-spssfbdo), so both allow the path whatever the locale.
test_that("a UTF-8 locale hands both extractors the URL's bytes", {
  el_with_ctype(el_utf8_locales, {
    expect_identical(el_bing(el_url()), el_target)
    expect_identical(el_yandex(el_url()), el_target)
    expect_identical(el_decision("bing"), "allow")
    expect_identical(el_decision("yandex"), "allow")
  })
})

test_that("under C the Bing extractor sees the URL's bytes", {
  el_with_ctype("C", {
    expect_identical(el_bing(el_url()), el_target)
  })
})

test_that("under C the Yandex extractor sees the URL's bytes", {
  el_with_ctype("C", {
    expect_identical(el_yandex(el_url()), el_target)
  })
})

test_that("under C Bing and Yandex allow the path, as in UTF-8", {
  el_with_ctype("C", {
    expect_identical(el_decision("bing"), "allow")
    expect_identical(el_decision("yandex"), "allow")
  })
})

# A decision that a "<xx>" target would change on both backends: the path
# ends in U+4E2D (E4 B8 AD), outside Bing's inert set, so Bing matches the
# raw rule on line 2; Yandex writes the target's bytes as `%E4%B8%AD` and
# matches the escaped rule on line 3. The target "/caf<e4><b8><ad>" matches
# neither.
el_mb <- as.raw(c(0xe4, 0xb8, 0xad))
el_mb_url <- function() {
  rawToChar(c(charToRaw("https://example.com/caf"), el_mb))
}
el_mb_decision <- function(backend, url = el_mb_url()) {
  body <- rawToChar(c(
    charToRaw("User-agent: *\nDisallow: /caf"), el_mb,
    charToRaw("\nDisallow: /caf%E4%B8%AD\n")
  ))
  token <- switch(backend, bing = "bingbot", yandex = "Yandex")
  ruleset <- switch(backend, bing = "assumed_rfc9309", yandex = "yandex")
  r <- robots_evaluate_text_v1(body, url, token, ruleset, backend)$results
  c(r$url_decision, as.character(r$matched_line))
}

test_that("Bing and Yandex match a multibyte path in every locale", {
  expect_identical(Encoding(el_mb_url()), "unknown")
  want <- list(bing = c("disallow", "2"), yandex = c("disallow", "3"))
  for (locales in list("C", el_utf8_locales)) {
    el_with_ctype(locales, {
      for (backend in names(want)) {
        expect_identical(el_mb_decision(backend), want[[backend]],
                         label = paste(backend, locales[[1L]]))
      }
    })
  }
  # The escaped text a locale bug would hand the cores matches neither rule.
  for (backend in names(want)) {
    expect_identical(
      el_mb_decision(backend, "https://example.com/caf<e4><b8><ad>"),
      c("allow", NA_character_), label = backend
    )
  }
})

test_that("match_yandex_v1() reads an unmarked URL's bytes under C", {
  in_c <- el_with_ctype(
    "C", match_yandex_v1(list(charToRaw(el_body())), el_url(), "Yandex")
  )
  in_utf8 <- el_with_ctype(
    el_utf8_locales,
    match_yandex_v1(list(charToRaw(el_body())), el_url(), "Yandex")
  )
  expect_identical(in_c$url_decision, "allow")
  expect_identical(in_c, in_utf8)
})

test_that("unmarked invalid UTF-8 reaches both extractors as its bytes", {
  url <- rawToChar(c(charToRaw("https://example.com/a"), as.raw(0xff)))
  expect_identical(Encoding(url), "unknown")
  want <- as.raw(c(0x2f, 0x61, 0xff))
  for (locales in list("C", el_utf8_locales)) {
    el_with_ctype(locales, {
      expect_identical(el_bing(url), want)
      expect_identical(el_yandex(url), want)
    })
  }
})

test_that("an ASCII URL is unchanged in every locale", {
  url <- "https://example.com/caf%C3%A9?q=1"
  for (locales in list("C", el_utf8_locales)) {
    el_with_ctype(locales, {
      expect_identical(el_bing(url), charToRaw("/caf%C3%A9?q=1"))
      expect_identical(el_yandex(url), charToRaw("/caf%C3%A9?q=1"))
    })
  }
})

test_that("a URL marked latin1 is still converted to UTF-8 under C", {
  url <- rawToChar(c(charToRaw("https://example.com/caf"), as.raw(0xe9)))
  Encoding(url) <- "latin1"
  el_with_ctype("C", {
    expect_identical(el_bing(url), el_target)
    expect_identical(el_yandex(url), el_target)
  })
})

test_that("a URL marked UTF-8 keeps its bytes under C", {
  url <- el_url()
  Encoding(url) <- "UTF-8"
  el_with_ctype("C", {
    expect_identical(el_bing(url), el_target)
    expect_identical(el_yandex(url), el_target)
  })
})

test_that("a bytes-marked URL still raises the translation error", {
  url <- rawToChar(c(charToRaw("https://example.com/caf"), as.raw(0xe9)))
  Encoding(url) <- "bytes"
  el_with_ctype("C", {
    msg <- "\"bytes\" encoding is not allowed"
    expect_error(bing_extract_request_target(url), msg, fixed = TRUE)
    expect_error(yandex_extract_request_target(url), msg, fixed = TRUE)
  })
})

# matcher_target_bytes_v1() answers raw(0) for an empty or NA URL before it
# calls the extractor, so neither extractor nor the helper is reached there.
test_that("the batch target of an empty or NA URL is raw(0)", {
  el_with_ctype("C", {
    for (url in c("", NA_character_)) {
      for (extract in list(bing_extract_request_target,
                           yandex_extract_request_target)) {
        expect_identical(matcher_target_bytes_v1(url, extract), raw(0))
      }
    }
  })
})

test_that("both extractors give NA for an empty or NA URL under C", {
  el_with_ctype("C", {
    for (url in c("", NA_character_)) {
      expect_identical(url_native_as_utf8_v1(url), url)
      expect_identical(bing_extract_request_target(url), NA_character_)
      expect_identical(yandex_extract_request_target(url), NA_character_)
    }
  })
})

# In an 8-bit native locale an unmarked URL is native text, so the boundary
# still converts it: the helper leaves it unmarked. The stand-ins run
# everywhere, including the fleet image, which installs no 8-bit locale.
test_that("the helper re-marks unmarked URLs only for UTF-8 or ASCII", {
  as_utf8 <- url_native_as_utf8_v1
  for (info in list(list(`UTF-8` = TRUE, codeset = "UTF-8"),
                    list(`UTF-8` = FALSE, codeset = "ANSI_X3.4-1968"))) {
    expect_identical(Encoding(as_utf8(el_url(), info)), "UTF-8")
  }
  for (codeset in c("ISO-8859-1", "ISO8859-15")) {
    info <- list(`UTF-8` = FALSE, codeset = codeset)
    expect_identical(Encoding(as_utf8(el_url(), info)), "unknown")
  }
  latin1 <- rawToChar(c(charToRaw("https://example.com/caf"), as.raw(0xe9)))
  Encoding(latin1) <- "latin1"
  bytes <- latin1
  Encoding(bytes) <- "bytes"
  utf8_info <- list(`UTF-8` = TRUE, codeset = "UTF-8")
  expect_identical(Encoding(as_utf8(latin1, utf8_info)), "latin1")
  expect_identical(Encoding(as_utf8(bytes, utf8_info)), "bytes")
  expect_identical(
    as_utf8(c("https://example.com/", NA), utf8_info),
    c("https://example.com/", NA)
  )
})

# The extractors in a real 8-bit locale. The fleet image installs none, so
# this skips there with one reason that .fleet-ci.yml allows.
el_with_8bit_ctype <- function(code) {
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  for (locale in c("en_US.ISO8859-1", "en_US.ISO-8859-1", "en_US.iso88591")) {
    set <- suppressWarnings(Sys.setlocale("LC_CTYPE", locale))
    if (identical(set, locale)) {
      return(force(code))
    }
  }
  skip("no 8-bit native locale installed")
}

test_that("an unmarked URL in an 8-bit locale is converted as native text", {
  el_with_8bit_ctype({
    url <- rawToChar(c(charToRaw("https://example.com/caf"), as.raw(0xe9)))
    expect_identical(Encoding(url), "unknown")
    expect_identical(el_bing(url), el_target)
    expect_identical(el_yandex(url), el_target)
  })
})

# Google is out of scope: its target keeps the cpp11 translation, as its row
# path does (e52bd33), so under C it is the escape text it was before.
test_that("the Google request target under C is unchanged", {
  el_with_ctype("C", {
    expect_identical(
      charToRaw(google_request_target_v1(el_url())),
      charToRaw("https://example.com/caf<c3><a9>")
    )
  })
})
