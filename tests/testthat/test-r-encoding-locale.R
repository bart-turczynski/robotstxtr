# R runtime encoding, locale invariance, raw-vs-character parity, and the
# hex fixture decoder self-checks.

rel_with_ctype <- function(locales, code, skip_msg = NULL) {
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  for (locale in locales) {
    set <- suppressWarnings(Sys.setlocale("LC_CTYPE", locale))
    if (identical(set, locale)) {
      return(force(code))
    }
  }
  msg <- if (is.null(skip_msg)) {
    paste("none of", toString(locales), "is available")
  } else {
    skip_msg
  }
  skip(msg)
}

rel_utf8_locales <- c("C.UTF-8", "en_US.UTF-8")

rel_cafe_raw <- c(
  charToRaw("User-agent: *\nDisallow: /caf"),
  as.raw(c(0xc3, 0xa9)),
  charToRaw("\n")
)
rel_cafe_url <- "http://example.com/caf%C3%A9"

rel_stored <- function(body) {
  list(
    evaluate = robots_evaluate_text_v1(
      body, "http://example.com/x", "bot", "google", "google"
    )$evidence$body[[1L]],
    allowed = allowed_by_robots_text(
      body, "http://example.com/x", "bot"
    )$robots$body[[1L]],
    validate = robots_validate_text(body)$documents$byte_size
  )
}

# --- edge_hex_bytes() self-checks -------------------------------------------

test_that("edge_hex_bytes decodes lowercase hex and refuses bad input", {
  expect_identical(
    edge_hex_bytes(c("ef bb bf", "55736572 00 0a")),
    as.raw(c(0xef, 0xbb, 0xbf, 0x55, 0x73, 0x65, 0x72, 0x00, 0x0a))
  )
  expect_error(edge_hex_bytes("ef bb b"), "odd number of hex digits")
  expect_error(edge_hex_bytes("EF BB BF"), "outside \\[0-9a-f\\]")
  expect_error(edge_hex_bytes("ef zz"), "outside \\[0-9a-f\\]")
})

# --- Unmarked UTF-8 strings under LC_CTYPE=C vs UTF-8 -----------------------

test_that("unmarked UTF-8 bodies keep identical bytes under C and UTF-8", {
  bodies <- list(
    cafe = rel_cafe_raw,
    bom = c(
      edge_hex_bytes("ef bb bf"), charToRaw("User-agent: *\nDisallow: /x\n")
    ),
    invalid = c(
      charToRaw("User-agent: *\nDisallow: /a"), as.raw(0xff), charToRaw("\n")
    ),
    empty = raw(0)
  )
  for (nm in names(bodies)) {
    raw_b <- bodies[[nm]]
    txt <- rawToChar(raw_b)
    expect_identical(Encoding(txt), "unknown", label = nm)
    in_c <- rel_with_ctype("C", rel_stored(txt))
    in_u <- rel_with_ctype(rel_utf8_locales, rel_stored(txt))
    expect_identical(in_c, in_u, label = nm)
    expect_identical(in_c$evaluate, raw_b, label = nm)
    expect_identical(in_c$allowed, raw_b, label = nm)
    expect_identical(in_c$validate, length(raw_b), label = nm)
  }

  # Under LC_CTYPE=C, all three text entry points match /caf%C3%A9 cleanly.
  rel_with_ctype("C", {
    txt <- rawToChar(rel_cafe_raw)
    ev <- robots_evaluate_text_v1(txt, rel_cafe_url, "bot", "google", "google")
    expect_identical(ev$evidence$stored_bytes, length(rel_cafe_raw))
    expect_identical(ev$results$url_decision, "disallow")
    al <- allowed_by_robots_text(txt, rel_cafe_url, "bot")
    expect_false(al$results$allowed)
    va <- robots_validate_text(txt)
    expect_identical(va$documents$byte_size, length(rel_cafe_raw))
  })
})

test_that("UTF-8/bytes bodies keep bytes under C; latin1 converts to UTF-8", {
  m_utf8 <- rawToChar(rel_cafe_raw)
  Encoding(m_utf8) <- "UTF-8"
  m_bytes <- rawToChar(rel_cafe_raw)
  Encoding(m_bytes) <- "bytes"
  for (b in list(m_utf8, m_bytes)) {
    st <- rel_with_ctype("C", rel_stored(b))
    expect_identical(st$evaluate, rel_cafe_raw)
    expect_identical(st$allowed, rel_cafe_raw)
    expect_identical(st$validate, length(rel_cafe_raw))
  }

  lat1 <- rawToChar(c(charToRaw("Disallow: /caf"), as.raw(0xe9)))
  Encoding(lat1) <- "latin1"
  expect_identical(
    rel_stored(lat1)$allowed,
    c(charToRaw("Disallow: /caf"), as.raw(c(0xc3, 0xa9)))
  )
})

test_that("native_text_as_written accepts UTF-8 and ASCII codesets only", {
  expect_true(native_text_as_written(list(`UTF-8` = TRUE, codeset = "UTF-8")))
  for (cs in c("US-ASCII", "ANSI_X3.4-1968", "ASCII")) {
    expect_true(native_text_as_written(list(`UTF-8` = FALSE, codeset = cs)))
  }
  for (cs in c("ISO-8859-1", "ISO8859-15", "ISO-8859-2", "KOI8-R")) {
    expect_false(native_text_as_written(list(`UTF-8` = FALSE, codeset = cs)))
  }
  expect_false(native_text_as_written(list(`UTF-8` = FALSE)))
  expect_false(
    native_text_as_written(list(`UTF-8` = FALSE, codeset = character()))
  )
})

test_that("an unmarked body in an 8-bit native locale converts to UTF-8", {
  rel_with_ctype(
    c("en_US.ISO8859-1", "en_US.ISO-8859-1", "en_US.iso88591"),
    {
      body <- rawToChar(c(
        charToRaw("User-agent: *\nDisallow: /caf"),
        as.raw(0xe9),
        charToRaw("\n")
      ))
      expect_identical(Encoding(body), "unknown")
      ev <- robots_evaluate_text_v1(
        body, rel_cafe_url, "bot", "google", "google"
      )
      expect_identical(ev$evidence$body[[1L]], rel_cafe_raw)
      expect_identical(ev$results$url_decision, "disallow")
      va <- robots_validate_text(body)
      expect_false("invalid_utf8" %in% va$diagnostics$code)
    },
    skip_msg = "no 8-bit native locale installed"
  )
})

# --- ASCII case folding (locale independence) -------------------------------

test_that("ascii_lower folds A-Z only and tokens stay locale-invariant", {
  expect_identical(ascii_lower("I"), "i")
  expect_identical(ascii_lower("BINGBOT"), "bingbot")
  expect_identical(ascii_lower("\u0130"), "\u0130")
  expect_identical(ascii_lower("\u0131"), "\u0131")
  expect_identical(ascii_lower("\u00c9cole"), "\u00c9cole")
  expect_identical(ascii_lower(c("A", NA)), c("a", NA))
  expect_identical(ascii_lower(character()), character())

  answers <- function() {
    local_no_fetch()
    v <- robots_validate_text(
      "USER-AGENT: *\nDISALLOW: /private\nNOINDEX: /x\n"
    )
    d <- allowed_by_robots_text(
      "USER-AGENT: BINGBOT\nDISALLOW: /PRIVATE\nUser-Agent: *\nAllow: /",
      c("https://example.com/PRIVATE/x", "https://example.com/public"),
      "bingbot"
    )
    list(
      bing = robots_resolve_matcher_profile_v1(
        "bing", c("BINGBOT", "ADIDXBOT")
      )$accepted_token,
      yandex = robots_resolve_matcher_profile_v1(
        "yandex", c("YANDEX", "YANDEXADDITIONALBOT")
      )$accepted_token,
      codes = sort(v$diagnostics$code),
      allowed = d$results$allowed,
      ssrf = robots_fetch(
        "HTTP://METADATA.GOOGLE.INTERNAL/x"
      )$robots$error_message
    )
  }

  base_ans <- answers()
  expect_identical(base_ans$bing, c("bingbot", "adidxbot"))
  expect_identical(base_ans$yandex, c("Yandex", "YandexAdditionalBot"))
  expect_true("unsupported_directive" %in% base_ans$codes)
  expect_identical(base_ans$allowed, c(FALSE, TRUE))
  expect_match(base_ans$ssrf, "cloud-metadata", fixed = TRUE)

  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  for (loc in c("C", "tr_TR.UTF-8")) {
    set <- suppressWarnings(Sys.setlocale("LC_CTYPE", loc))
    if (identical(set, loc)) {
      expect_identical(answers(), base_ans, info = loc)
      Sys.setlocale("LC_CTYPE", old)
    }
  }
})

# Per-locale case-folding legs checked by scripts/check-locale-legs.R.
rel_case_folding_locales <- readLines(
  test_path("fixtures", "case-folding-locales.txt")
)

rel_locale_answers <- function() {
  local_no_fetch()
  v <- robots_validate_text(paste(
    "USER-AGENT: *",
    "DISALLOW: /private",
    "NOINDEX: /x",
    "VISIT-TIME: 0600-0845",
    sep = "\n"
  ))
  d <- allowed_by_robots_text(
    "USER-AGENT: BINGBOT\nDISALLOW: /PRIVATE\nUser-Agent: *\nAllow: /",
    c("https://example.com/PRIVATE/x", "https://example.com/public"),
    "bingbot"
  )
  list(
    profile_bing = robots_resolve_matcher_profile_v1(
      "bing", c("BINGBOT", "BingBot", "ADIDXBOT")
    )$accepted_token,
    profile_yandex = robots_resolve_matcher_profile_v1(
      "yandex", c("YANDEX", "YANDEXADDITIONALBOT")
    )$accepted_token,
    validation_codes = sort(v$diagnostics$code),
    validation_directives = sort(v$diagnostics$directive),
    unsupported = v$documents$unsupported_directives,
    decisions = d$results$allowed,
    ssrf = robots_fetch(
      "HTTP://METADATA.GOOGLE.INTERNAL/x"
    )$robots$error_message
  )
}

for (rel_loc in rel_case_folding_locales) {
  local({
    loc <- rel_loc
    test_that(paste("ascii_lower() maps A-Z only under", loc), {
      rel_with_ctype(loc, {
        expect_identical(ascii_lower("I"), "i")
        expect_identical(ascii_lower("BINGBOT"), "bingbot")
        expect_identical(ascii_lower("\u0130"), "\u0130")
        expect_identical(ascii_lower("\u0131"), "\u0131")
        expect_identical(ascii_lower("\u00c9cole"), "\u00c9cole")
        expect_identical(ascii_lower(c("A", NA)), c("a", NA))
        expect_identical(ascii_lower(character()), character())
      })
    })

    test_that(paste("ASCII tokens match the same under", loc), {
      expected <- rel_locale_answers()
      expect_identical(
        expected$profile_bing, c("bingbot", "bingbot", "adidxbot")
      )
      expect_identical(
        expected$profile_yandex, c("Yandex", "YandexAdditionalBot")
      )
      expect_identical(expected$unsupported, 2L)
      expect_identical(expected$decisions, c(FALSE, TRUE))
      expect_identical(
        expected$ssrf, "Blocked by SSRF guard (cloud-metadata)."
      )
      rel_with_ctype(loc, expect_identical(rel_locale_answers(), expected))
    })
  })
}

# --- Bing & Yandex target extractors under LC_CTYPE=C -----------------------

test_that("Bing and Yandex extractors preserve unmarked UTF-8 under C", {
  raw_url <- c(charToRaw("https://example.com/caf"), as.raw(c(0xc3, 0xa9)))
  expected_target <- c(charToRaw("/caf"), as.raw(c(0xc3, 0xa9)))
  unmarked <- rawToChar(raw_url)
  expect_identical(Encoding(unmarked), "unknown")

  rel_with_ctype("C", {
    expect_identical(
      charToRaw(bing_extract_request_target(unmarked)), expected_target
    )
    expect_identical(
      charToRaw(yandex_extract_request_target(unmarked)), expected_target
    )
    expect_identical(bing_extract_request_target(""), NA_character_)
    expect_identical(yandex_extract_request_target(""), NA_character_)
    expect_identical(bing_extract_request_target(NA_character_), NA_character_)
    expect_identical(
      yandex_extract_request_target(NA_character_), NA_character_
    )
  })

  # A latin1-marked URL still converts to UTF-8 under C.
  lat1_url <- rawToChar(c(charToRaw("https://example.com/caf"), as.raw(0xe9)))
  Encoding(lat1_url) <- "latin1"
  rel_with_ctype("C", {
    expect_identical(
      charToRaw(bing_extract_request_target(lat1_url)), expected_target
    )
    expect_identical(
      charToRaw(yandex_extract_request_target(lat1_url)), expected_target
    )
  })
})

# --- Raw vs character parity & NUL bodies across all readers ----------------

test_that("raw and character bodies agree across all seven readers", {
  body_txt <- paste0(
    "User-agent: *\nDisallow: /star\n",
    "User-agent: OAI-SearchBot\nDisallow: /oai\n",
    "User-agent: Google-Extended\nDisallow: /gem\n"
  )
  body_raw <- charToRaw(body_txt)
  readers <- list(
    google = "FooBot", bing = "bingbot", yandex = "Yandex",
    rfc9309 = "FooBot", chatgpt = NULL, claude = NULL, gemini = NULL
  )
  for (rd in names(readers)) {
    tok <- readers[[rd]]
    ev_r <- if (is.null(tok)) {
      robots_evaluate_text_v1(body_raw, "https://example.com/star", reader = rd)
    } else {
      robots_evaluate_text_v1(
        body_raw, "https://example.com/star", tok, reader = rd
      )
    }
    ev_c <- if (is.null(tok)) {
      robots_evaluate_text_v1(body_txt, "https://example.com/star", reader = rd)
    } else {
      robots_evaluate_text_v1(
        body_txt, "https://example.com/star", tok, reader = rd
      )
    }
    expect_identical(ev_r, ev_c, info = rd)
  }
})

test_that("supplied raw NUL body decides identically to fetched bytes", {
  # "User-agent: *\nDisallow: /a<NUL>b\n"
  nul_body <- c(
    charToRaw("User-agent: *\nDisallow: /a"),
    edge_hex_bytes("00"),
    charToRaw("b\n")
  )
  # Attributes on raw vectors are stripped.
  named <- structure(nul_body, names = rep("x", length(nul_body)))
  expect_identical(
    robots_evaluate_text_v1(
      named, "https://example.com/ab", "FooBot", reader = "google"
    ),
    robots_evaluate_text_v1(
      nul_body, "https://example.com/ab", "FooBot", reader = "google"
    )
  )

  local_fake_ssrfr(function(req) {
    fake_response(status_code = 200L, url = req$url, body = nul_body)
  })
  cols <- c("url_decision", "reason", "matcher_status", "matcher_backend",
            "matched_line", "group_token", "group_selection")
  tokens <- c(
    google = "FooBot", bing = "bingbot", yandex = "Yandex", rfc9309 = "FooBot"
  )
  for (b in names(tokens)) {
    fetched <- robots_evaluate_url_v1(
      "http://example.test/ab", tokens[[b]], "google", b
    )$results
    supplied <- robots_evaluate_text_v1(
      nul_body, "http://example.test/ab", tokens[[b]], "google", b
    )$results
    expect_identical(fetched$matcher_status, "evaluated", info = b)
    expect_identical(supplied[cols], fetched[cols], info = b)
    expect_identical(
      supplied$matched_rule_value_raw, fetched$matched_rule_value_raw, info = b
    )
  }

  # Invalid robots_txt types still raise robotstxtr_invalid_robots_txt.
  for (bad in list(1L, NA_character_, c("a", "b"), list("a"), NULL)) {
    expect_error(
      robots_evaluate_text_v1(
        bad, "https://example.com/", "FooBot", reader = "google"
      ),
      class = "robotstxtr_invalid_robots_txt"
    )
    expect_error(
      allowed_by_robots_text(bad, "https://example.com/", "b"),
      class = "robotstxtr_invalid_robots_txt"
    )
  }
})
