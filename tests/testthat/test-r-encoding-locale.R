# R runtime encoding, locale invariance, raw-vs-character parity, and the
# hex fixture decoder self-checks.

skip_on_cran()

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

# The sessions whose charset is ASCII. On Windows, R drops the top bit of an
# unmarked byte in both of these (#119), and only the first is called "C".
rel_ascii_locales <- c(
  "C", if (.Platform$OS.type == "windows") "English_United States.20127"
)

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
  for (info in list(
    list(`UTF-8` = FALSE), list(`UTF-8` = FALSE, codeset = character())
  )) {
    expect_false(native_text_as_written(info, drops_top_bit = FALSE))
  }
})

test_that("a session with no codeset is asked whether it drops the top bit", {
  # Windows' shape: its C session and code page 20127 drop it, 1252 does not.
  for (page in c(0L, 20127L, 1252L)) {
    info <- list(MBCS = FALSE, `UTF-8` = FALSE, codepage = page)
    expect_true(native_text_as_written(info, drops_top_bit = TRUE))
    expect_false(native_text_as_written(info, drops_top_bit = FALSE))
  }
  windows <- .Platform$OS.type == "windows"
  for (loc in rel_ascii_locales) {
    rel_with_ctype(loc, {
      expect_identical(native_drops_top_bit(), windows, info = loc)
      expect_true(native_text_as_written(), info = loc)
    })
  }
  rel_with_ctype(rel_utf8_locales, expect_false(native_drops_top_bit()))
})

test_that("only a path whose bytes name another file is refused", {
  stray <- rawToChar(as.raw(c(0x61, 0xb1)))
  cafe <- rawToChar(as.raw(c(0x61, 0xc3, 0xa9)))
  for (path in c("a1", stray, cafe)) {
    expect_identical(Encoding(file_path_v1(path, FALSE)), "unknown")
    expect_identical(file_path_v1(path, FALSE), path)
  }
  expect_identical(file_path_v1("a1", TRUE), "a1")
  expect_identical(file_path_v1(stray, TRUE), NA_character_)
  expect_identical(Encoding(file_path_v1(cafe, TRUE)), "UTF-8")
  expect_identical(charToRaw(file_path_v1(cafe, TRUE)), charToRaw(cafe))
})

test_that("an unmarked body in an 8-bit native locale converts to UTF-8", {
  rel_with_ctype(
    c("en_US.ISO8859-1", "en_US.ISO-8859-1", "en_US.iso88591",
      "English_United States.1252"),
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

# --- The same bytes in every session (#119) ---------------------------------

# A string of the given parts, text or byte values, with no encoding mark.
rel_unmarked <- function(...) {
  rawToChar(unlist(lapply(list(...), function(part) {
    if (is.character(part)) charToRaw(part) else as.raw(part)
  })))
}

# Every value of `x` as the bytes it holds, so an answer from one session
# compares with one from another whatever their strings are marked.
rel_as_bytes <- function(x) {
  if (is.character(x)) {
    return(lapply(unname(x), function(s) if (is.na(s)) NA else charToRaw(s)))
  }
  if (is.list(x)) {
    return(lapply(unclass(x), rel_as_bytes))
  }
  x
}

# An e-acute in UTF-8 and in Latin-1, a byte Windows' C session reads as "1",
# and one that stops iconv() there; then the ASCII text each could turn into.
rel_odd_bytes <- list(
  cafe = c(0xc3, 0xa9), latin1 = 0xe9, one = 0xb1, x80 = 0x80
)
rel_look_alikes <- c("C)", "i", "1", "")

rel_same_in_every_session <- function(answers) {
  expected <- rel_with_ctype(rel_utf8_locales, answers())
  for (loc in rel_ascii_locales) {
    got <- rel_with_ctype(loc, answers())
    for (nm in names(expected)) {
      expect_identical(got[[nm]], expected[[nm]], label = paste(loc, nm))
    }
  }
  expected
}

rel_reader_tokens <- list(
  google = "FooBot", bing = "bingbot", yandex = "Yandex", rfc9309 = "FooBot",
  chatgpt = "ChatGPT-User", claude = "Claude-User", gemini = "Gemini"
)

test_that("every reader decides the same bytes alike in every session", {
  for (nm in names(rel_odd_bytes)) {
    odd <- rel_odd_bytes[[nm]]
    body <- rel_unmarked("User-agent: *\nDisallow: /p", odd, "\n")
    escaped <- paste(sprintf("%%%02X", odd), collapse = "")
    urls <- paste0("https://example.com/p", c(escaped, rel_look_alikes), "x")
    urls <- c(rel_unmarked("https://example.com/p", odd, "x"), urls)
    expect_identical(unique(Encoding(c(body, urls))), "unknown")
    answers <- function() {
      out <- lapply(names(rel_reader_tokens), function(reader) {
        rel_as_bytes(robots_evaluate_text_v1(
          body, urls, rel_reader_tokens[[reader]], reader = reader
        )[c("results", "evidence")])
      })
      names(out) <- names(rel_reader_tokens)
      out$legacy <- rel_as_bytes(allowed_by_robots_text(body, urls, "FooBot"))
      out
    }
    expected <- rel_same_in_every_session(answers)
    # The rule never blocks an ASCII look-alike. Google's matcher escapes the
    # rule and not the URL, so it blocks the escaped spelling alone.
    alike <- seq_along(rel_look_alikes) + 2L
    for (reader in names(rel_reader_tokens)) {
      decided <- vapply(
        expected[[reader]]$results$url_decision, rawToChar, character(1L)
      )
      expect_identical(
        unique(decided[alike]), "allow", label = paste(nm, reader)
      )
      if (reader == "google") {
        expect_identical(decided[1:2], c("allow", "disallow"), label = nm)
      }
    }
    expect_identical(
      expected$legacy$results$allowed, c(TRUE, FALSE, TRUE, TRUE, TRUE, TRUE),
      label = nm
    )
  }
})

# The other way round: a rule for the ASCII text an odd URL could turn into,
# "1" on Windows and "<b1>" elsewhere, never blocks that URL.
test_that("an odd URL is never read as its ASCII look-alike", {
  body <- "User-agent: *\nDisallow: /p1\nDisallow: /p<b1>\nDisallow: /p%3Cb1"
  url <- rel_unmarked("https://example.com/p", 0xb1, "x")
  answers <- function() {
    out <- lapply(rel_reader_tokens, function(token) {
      reader <- names(rel_reader_tokens)[match(token, rel_reader_tokens)]
      robots_evaluate_text_v1(body, url, token, reader = reader)$results
    })
    out$legacy <- allowed_by_robots_text(body, url, "FooBot")$results
    lapply(out, rel_as_bytes)
  }
  expected <- rel_same_in_every_session(answers)
  expect_true(expected$legacy$allowed)
  expect_identical(rawToChar(expected$rfc9309$url_decision[[1L]]), "allow")
})

test_that("a URL marked latin1 is decided as the same URL in UTF-8", {
  utf8 <- "https://example.com/caf\u00e9"
  latin1 <- iconv(utf8, "UTF-8", "latin1")
  body <- "User-agent: *\nDisallow: /caf\u00e9"
  for (reader in names(rel_reader_tokens)) {
    out <- robots_evaluate_text_v1(
      body, c(utf8, latin1), rel_reader_tokens[[reader]], reader = reader
    )$results
    expect_identical(out$url_decision[[2L]], out$url_decision[[1L]],
                     info = reader)
    if (reader == "rfc9309") {
      expect_identical(out$url_decision, c("disallow", "disallow"))
    }
  }
  # An unmarked one is converted only in a session of another encoding.
  unmarked <- rel_unmarked("/caf", 0xc3, 0xa9)
  expect_identical(url_as_boundary_v1(unmarked, TRUE), unmarked)
  expect_identical(
    url_as_boundary_v1(c("/a", latin1, NA), FALSE), c("/a", utf8, NA)
  )
  bytes <- "/caf\xc3\xa9"
  Encoding(bytes) <- "bytes"
  expect_identical(url_as_boundary_v1(bytes, FALSE), bytes)
})

test_that("rfc9309 reads an unmarked URL of an 8-bit session as text", {
  rel_with_ctype(
    c("en_US.ISO8859-1", "en_US.ISO-8859-1", "en_US.iso88591",
      "English_United States.1252"),
    for (reader in c("google", "bing", "yandex", "rfc9309")) {
      out <- robots_evaluate_text_v1(
        "User-agent: *\nDisallow: /caf\u00e9",
        c("https://example.com/caf\u00e9",
          rel_unmarked("https://example.com/caf", 0xe9)),
        rel_reader_tokens[[reader]], reader = reader
      )$results
      expect_identical(out$url_decision[[2L]], out$url_decision[[1L]],
                       info = reader)
      if (reader == "rfc9309") {
        expect_identical(out$url_decision, c("disallow", "disallow"))
      }
    },
    skip_msg = "no 8-bit native locale installed"
  )
})

test_that("a result holds the caller's own strings in every session", {
  cafe <- c(0xc3, 0xa9)
  ids <- c("doc1", rel_unmarked("doc", cafe))
  urls <- c(rel_unmarked("/p", cafe), "/p")
  full <- paste0("https://example.com", urls)
  body <- "User-agent: *\nDisallow: /p"
  for (loc in c(rel_ascii_locales, rel_utf8_locales[[2L]])) {
    rel_with_ctype(loc, {
      for (mode in c("none", "rfc3986")) {
        out <- robots_evaluate_text_v1(
          body, full, "FooBot", "google", "google", url_normalization = mode
        )$results
        expect_identical(match(full, out$matcher_url), 1:2, label = loc)
        expect_identical(Encoding(out$matcher_url), Encoding(out$url))
      }
      cmp <- robots_compare_documents(
        data.frame(document_id = ids, order = 1:2, text = c(body, "")),
        tokens = "FooBot", urls = urls
      )
      expect_identical(match(ids, cmp$documents$document_id), 1:2, label = loc)
      expect_identical(match(urls, cmp$probes$url), 1:2, label = loc)
    })
  }
})

# One text is one name, whichever mark it has.
test_that("names and URLs are compared as text in every session", {
  plain <- rel_unmarked("s", c(0xc3, 0xa9))
  marked <- "s\u00e9"
  # Joined here: paste0() in a C session writes latin1 text as "<e9>".
  as_latin1 <- function(x) iconv(x, "UTF-8", "latin1")
  paths <- as_latin1(c("/s\u00e9", "https://example.com/s\u00e9"))
  names <- c(rel_unmarked(plain, ".test"), as_latin1("s\u00e9.test"))
  pages <- c(rel_unmarked("https://example.com/", plain),
             "https://example.com/s\u00e9")
  body <- "User-agent: *\nDisallow: /s\u00e9"
  local_fake_ssrfr(fake_page())
  answers <- function() {
    compare <- function(...) {
      robots_compare_documents(
        data.frame(document_id = 1:2, order = 1:2, text = c(body, ""), ...),
        tokens = "FooBot", readers = c("google", "bing", "rfc9309"),
        urls = paths
      )
    }
    sets <- compare(comparison_set = c(plain, marked))
    hosts <- compare(scheme = "https", host = names)
    fetched <- allowed_by_robots_url("https://example.com/", "FooBot")
    fetched$robots$source_id <- plain
    lapply(list(
      sets = sets$pairs, probes = sets$probes, cells = sets$document_cells,
      changes = sets$decision_changes, hosts = hosts$pairs,
      body = robots_body(fetched, marked),
      whatwg = robots_evaluate_url_v1(
        pages, "FooBot", "google", "google", url_normalization = "whatwg"
      )$results
    ), rel_as_bytes)
  }
  expected <- rel_same_in_every_session(answers)
  expect_length(expected$sets$from_document_id, 1L)
  expect_length(expected$hosts$from_document_id, 1L)
})

test_that("a rule's path adds no probe beside the same path in latin1", {
  docs <- data.frame(
    document_id = 1:2, order = 1:2,
    text = c("User-agent: *\nDisallow: /p\u00e9", "")
  )
  probes <- function(...) {
    robots_compare_documents(docs, tokens = "FooBot", ...)$probes$url
  }
  latin1 <- iconv("https://example.com/p\u00e9", "UTF-8", "latin1")
  expect_false("/p\u00e9" %in% probes(urls = latin1))
  expect_true("/p\u00e9" %in% probes(urls = "/other"))
  # The probes hold plain text, whatever class `urls` has.
  expect_identical(
    probes(urls = I(c("/a", "/b", "/a")), derive_probes = FALSE), c("/a", "/b")
  )
})

test_that("no other text argument is read as other bytes in any session", {
  bot <- rel_unmarked("bot", 0xb1)
  site <- rel_unmarked("https://b", 0xb1, ".example/")
  idn <- rel_unmarked("https://caf", c(0xc3, 0xa9), ".example/p")
  ids <- c("doc1", rel_unmarked("doc", 0xb1), "doc\u00e9")
  answers <- function() {
    seen <- new.env(parent = emptyenv())
    local_fake_ssrfr(function(req) {
      seen$all <- c(seen$all, req$url, req$user_agent)
      if (grepl("/robots.txt", req$url, fixed = TRUE)) {
        return(fake_response(
          302L, headers = list(Location = rel_unmarked("/r", c(0xc3, 0xa9)))
        ))
      }
      fake_response(200L, body = rel_unmarked("User-agent: *\nDisallow: /p"))
    })
    # In a C session on Windows, the third byte would turn into a control
    # character, which no agent may hold.
    agent <- rel_unmarked("caf", c(0xc3, 0x9c), " ", 0xb1)
    out <- list(
      agents = allowed_by_robots_text(
        "User-agent: bot1\nDisallow: /", "https://example.com/", c(bot)
      ),
      origins = robots_origin_key(c(site, idn)),
      fetch = allowed_by_robots_url(c(site, idn), "FooBot"),
      evaluate = robots_evaluate_url_v1(
        c(site, idn), "FooBot", reader = "google"
      )[c("results", "evidence")],
      sent = robots_fetch("https://sent.example/", fetch_user_agent = agent),
      compare = unclass(robots_compare_documents(
        data.frame(document_id = ids, order = 1:3, text = c(
          "User-agent: *\nDisallow: /p1", rel_unmarked(
            "User-agent: *\nDisallow: /p", 0xb1
          ), rel_unmarked("User-agent: *\nDisallow: /p", c(0xc3, 0xa9))
        )),
        tokens = "FooBot", readers = c("google", "bing"),
        # The last one is also a probe the third document's rule gives.
        urls = c(
          "/p1", rel_unmarked("/p", 0xb1),
          rel_unmarked("https://example.com/p", c(0xc3, 0xa9), "#x")
        )
      ))
    )
    out$seen <- seen$all
    lapply(out, rel_as_bytes)
  }
  # R warns of the stray byte in the refused host, in every session.
  expected <- suppressWarnings(rel_same_in_every_session(answers))
  expect_true(expected$agents$results$allowed)
  expect_identical(expected$origins, rel_as_bytes(
    c(NA, "https://xn--caf-dma.example/robots.txt")
  ))
})

# In a session of several bytes per character that is not UTF-8, sub() and
# dirname() stop at unmarked text the session cannot read. No entry point may
# hand them any, and marked text means there what it means in every session.
# The second name is Windows' own.
for (loc in list("ja_JP.eucJP", c("ja_JP.SJIS", "Japanese_Japan.932"))) {
  local({
    loc <- loc
    test_that(paste("no text argument stops a session in", loc[[1L]]), {
      odd <- c(0xe6, 0x97, 0xa5, 0xe6, 0x9c, 0xac)
      marked <- function(...) {
        x <- rel_unmarked(...)
        Encoding(x) <- "UTF-8"
        x
      }
      answers <- function(text) {
        body <- text("User-agent: *\nDisallow: /", odd, "\n")
        urls <- c(
          text("https://example.com/", odd), text("https://", odd, ".example/")
        )
        local_fake_ssrfr(function(req) {
          if (grepl("/robots.txt", req$url, fixed = TRUE)) {
            return(fake_response(
              302L, headers = list(Location = rel_unmarked("/", odd))
            ))
          }
          fake_response(200L, body = rel_unmarked("User-agent: *\nAllow: /"))
        })
        out <- lapply(names(rel_reader_tokens), function(reader) {
          robots_evaluate_text_v1(
            body, urls, rel_reader_tokens[[reader]], reader = reader
          )$results
        })
        out$legacy <- allowed_by_robots_text(body, urls, text("bot", odd))
        out$origins <- robots_origin_key(urls)
        out$fetch <- allowed_by_robots_url(urls, "FooBot")
        out$sent <- robots_fetch(
          "https://sent.example/", fetch_user_agent = text("bot", odd)
        )
        out$compare <- unclass(robots_compare_documents(
          data.frame(
            document_id = c("a", text(odd)), order = 1:2,
            text = c(body, "User-agent: *\nAllow: /")
          ),
          tokens = "FooBot", readers = "google", urls = urls
        ))
        # Absolute URLs and a path, marked as bytes.
        given <- c(urls, rel_unmarked("/", odd))
        Encoding(given) <- "bytes"
        out$bytes <- unclass(robots_compare_documents(
          data.frame(document_id = 1, text = body),
          tokens = "FooBot", readers = "google", urls = given
        ))
        out$advice <- robots_validate_text(text(
          "User-agent: *\nDisallow: https://", odd, ".example/", odd, "\n"
        ))$diagnostics$message
        cd_read_file(text(tempdir(), "/", odd, ".txt"))
        lapply(out, rel_as_bytes)
      }
      expected <- rel_with_ctype(rel_utf8_locales, answers(marked))
      rel_with_ctype(
        loc,
        {
          expect_identical(answers(marked), expected)
          expect_no_error(suppressWarnings(answers(rel_unmarked)))
        },
        skip_msg = "no 8-bit native locale installed"
      )
    })
  })
}

# The field values are the server's bytes, never the session's text: ssrfr
# marks them, so trimws() and regexec() can read them in any session.
test_that("a server's header bytes read alike in every session", {
  server <- raw_server()
  odd <- list(
    utf8 = as.raw(c(0xe6, 0x97, 0xa5, 0xe6, 0x9c, 0xac)),
    invalid = as.raw(c(0xb1, 0xff, 0x41))
  )
  reply <- function(status, names, value) {
    lines <- lapply(names, function(name) {
      c(charToRaw(paste0(name, ": ")), value, as.raw(c(0x0d, 0x0a)))
    })
    raw_reply(c(
      charToRaw(paste0("HTTP/1.1 ", status, "\r\nContent-Length: 0\r\n")),
      unlist(lines), as.raw(c(0x0d, 0x0a))
    ))
  }
  fields <- c(
    "Retry-After", "Date", "Content-Type", "Cache-Control", "ETag",
    "Last-Modified", "Expires", "Age"
  )
  answers <- function() {
    lapply(odd, function(value) {
      server$play(list(
        reply("302 Found", "Location", c(charToRaw("/"), value)),
        reply("503 Busy", fields, value)
      ))
      out <- robots_fetch(
        server$url(1L, "/x"), fetch_allow_ranges = wire_ranges
      )
      out$robots$fetched_at <- NULL
      rel_as_bytes(unclass(out))
    })
  }
  expected <- rel_with_ctype(rel_utf8_locales, answers())
  for (loc in rel_ascii_locales) {
    rel_with_ctype(loc, expect_identical(answers(), expected, label = loc))
  }
  # Two sessions of several bytes per character, and Windows' own names.
  for (loc in list(c("ja_JP.eucJP", "Japanese_Japan.932"),
                   c("zh_TW.Big5", "Chinese (Traditional)_Taiwan.950"))) {
    rel_with_ctype(
      loc, expect_identical(answers(), expected, label = loc[[1L]]),
      skip_msg = "no 8-bit native locale installed"
    )
  }
})

test_that("a document is read from the file its path names, or not at all", {
  dir <- tempfile("paths-")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  writeLines("User-agent: *\nDisallow: /", file.path(dir, "list1.txt"))
  # Not file.path(), which stops at such a byte itself on R 4.1.
  stray <- paste0(file.path(dir, "list"), rel_unmarked(0xb1, ".txt"))
  named <- file.path(dir, "caf\u00e9.txt")
  rel_with_ctype(rel_utf8_locales, writeLines("User-agent: *", named))
  for (loc in rel_ascii_locales) {
    rel_with_ctype(loc, {
      expect_type(cd_read_file(rel_unmarked(named)), "raw")
      expect_null(cd_read_file(stray), label = loc)
      expect_type(cd_read_file(file.path(dir, "list1.txt")), "raw")
    })
  }
  rel_with_ctype(rel_utf8_locales, expect_null(cd_read_file(stray)))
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
