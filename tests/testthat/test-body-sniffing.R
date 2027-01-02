# Body sniffing contracts: compressed bodies (gzip/zlib/zstd), UTF-16/UTF-32
# BOM and heuristic identification, and HTML/XML/JSON body kinds.
# Canonical diagnostic message snapshots for compressed_body, html_body,
# xml_body, json_body and utf16_or_utf32_encoding are owned by
# test-validator-lexical-rules.R; this file asserts detection rules, windows,
# precedence and fetch integration without duplicating snapshots.

skip_on_cran()

bs_utf16le <- function(text) {
  bytes <- charToRaw(text)
  as.raw(as.vector(rbind(bytes, rep(as.raw(0x00), length(bytes)))))
}

bs_utf16be <- function(text) {
  bytes <- charToRaw(text)
  as.raw(as.vector(rbind(rep(as.raw(0x00), length(bytes)), bytes)))
}

bs_utf32le <- function(text) {
  bytes <- charToRaw(text)
  z <- rep(as.raw(0x00), length(bytes))
  as.raw(as.vector(rbind(bytes, z, z, z)))
}

bs_gzip_body <- function() {
  gzip_file_bytes(charToRaw("User-agent: *\nDisallow: /private\n"))
}

bs_zstd_body <- function() {
  c(edge_hex_bytes("28 b5 2f fd"), as.raw(rep(0x00, 16L)))
}

# --- Compressed bodies (gzip / zlib / zstd) ---------------------------------

test_that("gzip, zlib and zstd signatures each emit only compressed_body", {
  gz <- bs_gzip_body()
  # memCompress(type = "gzip") produces an RFC 1950 zlib stream (78 9c).
  zl <- memCompress(
    charToRaw("User-agent: *\nDisallow: /private\n"), type = "gzip"
  )
  zs <- bs_zstd_body()

  for (item in list(
    list(bytes = gz, label = "gzip"),
    list(bytes = zl, label = "zlib"),
    list(bytes = zs, label = "Zstandard")
  )) {
    v <- robots_validate_text(item$bytes)
    expect_identical(v$diagnostics$code, "compressed_body", info = item$label)
    expect_identical(v$diagnostics$severity, "error", info = item$label)
    expect_match(
      v$diagnostics$message, item$label, fixed = TRUE, info = item$label
    )
    expect_identical(
      v$documents$byte_size, length(item$bytes), info = item$label
    )
    expect_identical(v$documents$recognized_directives, 0L, info = item$label)
  }
})

test_that("text like zlib, short signatures and split UTF-8 stay text", {
  for (b in list(
    as.raw(0x1f), edge_hex_bytes("28 b5 2f"), charToRaw("x: 1\n")
  )) {
    v <- robots_validate_text(b)
    expect_false("compressed_body" %in% v$diagnostics$code)
  }

  # A valid UTF-8 character split at the end of a cut body is still text.
  split_utf8 <- c(charToRaw("User-agent: *\nDisallow: /caf"), as.raw(0xc3))
  v_split <- robots_validate_text(split_utf8)
  expect_false("compressed_body" %in% v_split$diagnostics$code)
})

test_that("Content-Encoding is recorded on fetches and NA when absent", {
  local_fake_ssrfr(function(req) {
    fake_response(
      200L, url = req$url,
      headers = list("Content-Encoding" = "gzip"),
      body = charToRaw("User-agent: *\nDisallow: /\n")
    )
  })
  f <- robots_fetch("http://example.test/x")
  expect_identical(f$robots$content_encoding, "gzip")

  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = charToRaw("User-agent: *\n"))
  })
  expect_identical(
    robots_fetch("http://example.test/x")$robots$content_encoding, NA_character_
  )
})

test_that("loopback gzip with header is decoded; raw gzip bytes are flagged", {
  gz_bytes <- bs_gzip_body()
  srv_dec <- local_wire_server(list(
    "/robots.txt" = list(
      status = 200L,
      headers = list(
        "Content-Type" = "text/plain", "Content-Encoding" = "gzip"
      ),
      body = gz_bytes
    )
  ))
  srv_raw <- local_wire_server(list(
    "/robots.txt" = list(
      status = 200L,
      headers = list("Content-Type" = "text/plain"),
      body = gz_bytes
    )
  ))

  v_dec <- robots_validate_url(
    srv_dec$url("/x"), fetch_allow_ranges = wire_ranges
  )
  expect_false("compressed_body" %in% v_dec$diagnostics$code)
  expect_identical(v_dec$documents$disallow_directives, 1L)
  v_raw <- robots_validate_url(
    srv_raw$url("/x"), fetch_allow_ranges = wire_ranges
  )
  expect_identical(v_raw$diagnostics$code, "compressed_body")
})

# --- UTF-16 and UTF-32 identification ---------------------------------------

test_that("UTF-16/UTF-32 BOMs name encoding; UTF-32LE beats UTF-16LE", {
  cases <- list(
    list(
      b = c(edge_hex_bytes("ff fe"), bs_utf16le("User-agent: *\n")),
      enc = "utf-16le"
    ),
    list(
      b = c(edge_hex_bytes("fe ff"), bs_utf16be("User-agent: *\n")),
      enc = "utf-16be"
    ),
    list(
      b = c(edge_hex_bytes("ff fe 00 00"), bs_utf32le("User-agent: *\n")),
      enc = "utf-32le"
    ),
    list(
      b = c(edge_hex_bytes("00 00 fe ff"), rep(as.raw(0x00), 12L)),
      enc = "utf-32be"
    )
  )
  for (cs in cases) {
    v <- robots_validate_text(cs$b)
    expect_true(
      "utf16_or_utf32_encoding" %in% v$diagnostics$code, info = cs$enc
    )
    expect_identical(v$documents$encoding_signature, cs$enc, info = cs$enc)
    expect_identical(v$documents$encoding_signature_basis, "bom", info = cs$enc)
  }

  # UTF-8 BOM emits byte_order_mark only, never utf16_or_utf32_encoding.
  u8 <- c(
    edge_hex_bytes("ef bb bf"), charToRaw("User-agent: *\nDisallow: /x\n")
  )
  v8 <- robots_validate_text(u8)
  expect_true("byte_order_mark" %in% v8$diagnostics$code)
  expect_false("utf16_or_utf32_encoding" %in% v8$diagnostics$code)
  expect_identical(v8$documents$encoding_signature, "utf-8-bom")
})

test_that("BOM-less UTF-16/UTF-32 heuristic enforces length and exclusions", {
  # >= 8 ASCII code units in UTF-16LE, UTF-16BE, UTF-32LE are named.
  for (cs in list(
    list(b = bs_utf16le("User-agent: *\n"), enc = "utf-16le"),
    list(b = bs_utf16be("User-agent: *\n"), enc = "utf-16be"),
    list(b = bs_utf32le("User-agent: *\n"), enc = "utf-32le")
  )) {
    v <- robots_validate_text(cs$b)
    expect_identical(v$documents$encoding_signature, cs$enc, info = cs$enc)
    expect_identical(
      v$documents$encoding_signature_basis, "byte_pattern", info = cs$enc
    )
  }

  # Short (< 8 units), odd-length, NUL-cut rules, and plain UTF-8 are not named.
  short_u16 <- bs_utf16le("User")
  odd_u16 <- c(bs_utf16le("User-agent: *"), as.raw(0x0a))
  nul_rule <- c(
    charToRaw("User-agent: *\nDisallow: /a"), as.raw(0x00), charToRaw("b\n")
  )
  for (b in list(
    short_u16, odd_u16, nul_rule, charToRaw("User-agent: *\nDisallow: /x\n")
  )) {
    expect_identical(
      robots_validate_text(b)$documents$encoding_signature, NA_character_
    )
  }

  # Character input cannot contain NULs and names no wide encoding.
  expect_identical(
    robots_validate_text("User-agent: *\nDisallow: /x\n")$
      documents$encoding_signature,
    NA_character_
  )
})

# --- HTML, XML and JSON body kinds ------------------------------------------

test_that("HTML, XML and JSON bodies emit one kind in html > xml > json", {
  html_doc <- "<!DOCTYPE html>\n<html><body>404 Not Found</body></html>\n"
  xml_doc <- "<?xml version=\"1.0\"?>\n<Error><Code>Denied</Code></Error>\n"
  json_doc <- "{\"error\": \"not found\", \"status\": 404}\n"
  json_arr <- "[{\"user_agent\": \"*\"}]\n"

  expect_true("html_body" %in% robots_validate_text(html_doc)$diagnostics$code)
  expect_true("xml_body" %in% robots_validate_text(xml_doc)$diagnostics$code)
  expect_true("json_body" %in% robots_validate_text(json_doc)$diagnostics$code)
  expect_true("json_body" %in% robots_validate_text(json_arr)$diagnostics$code)

  # Precedence: HTML before XML/JSON; at most one kind per document.
  mixed <- "<!DOCTYPE html>\n<html><script>{\"a\":1}</script></html>\n"
  d_mixed <- robots_validate_text(mixed)$diagnostics$code
  expect_identical(
    intersect(d_mixed, c("html_body", "xml_body", "json_body")), "html_body"
  )
})

test_that("ordinary files, comments, empty and past-window markup draw none", {
  past_window <- paste0(
    "# ", strrep("a", 4200L), "\n<!DOCTYPE html><html></html>\n"
  )
  for (b in list(
    "User-agent: *\nDisallow: /private\n",
    "# <!DOCTYPE html>\nUser-agent: *\nDisallow: /\n",
    "# <?xml version=\"1.0\"?>\nUser-agent: *\nDisallow: /\n",
    "User-agent: *\nDisallow: /<html>\n",
    "",
    past_window
  )) {
    codes <- robots_validate_text(b)$diagnostics$code
    expect_identical(
      intersect(codes, c("html_body", "xml_body", "json_body")), character()
    )
  }
})

test_that("fetched 200 HTML/JSON draws kind; errors and cut HTML behave well", {
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = "<html><body>oops</body></html>")
  })
  v200 <- robots_validate_url("http://example.test/x")
  expect_true("html_body" %in% v200$diagnostics$code)

  local_fake_ssrfr(function(req) {
    fake_response(404L, url = req$url, body = "{\"error\": 404}")
  })
  v404 <- robots_validate_url("http://example.test/x")
  expect_false("json_body" %in% v404$diagnostics$code)

  # Minified one-line HTML cut at max_bytes draws html_body, not no_rules.
  long_html <- paste0(
    "<!DOCTYPE html><html><body>", strrep("x", 2000L), "</body></html>"
  )
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = long_html)
  })
  v_cut <- robots_validate_url("http://example.test/x", max_bytes = 500L)
  expect_true("html_body" %in% v_cut$diagnostics$code)
  expect_false("no_rules" %in% v_cut$diagnostics$code)
})

# --- The rows of an HTML body -----------------------------------------------

# A page of markup and prose with `inside` from line 6 on. Google's parser
# reads a colon, or two words with none, as a key and a value (robots.cc
# GetKeyAndValueFrom), so line 3 is an unknown key with a colon and line 4
# one without; the other lines hold neither.
bs_page <- function(inside = character()) {
  paste(c("<!DOCTYPE html>", "<html>", "<p>Read this: now</p>", "two words",
          "some plain prose here", inside, "</html>", ""), collapse = "\n")
}

bs_rows <- function(d) paste(d$line, d$severity, d$code)

test_that("`per_line = TRUE` keeps every row of an HTML body", {
  x <- robots_validate_text(
    bs_page(c("User-agent: *", "Disallow: /", "Disalow: /x", "Disallow /y")),
    per_line = TRUE
  )
  rows <- bs_rows(x$diagnostics)
  expect_identical(rows[!grepl("html_body_active_line", rows, fixed = TRUE)], c(
    "2 error malformed_line", "5 error malformed_line",
    "10 error malformed_line", "1 warning accepted_missing_colon",
    "1 warning unknown_directive", "3 warning unknown_directive",
    "4 warning accepted_missing_colon", "4 warning unknown_directive",
    "8 warning accepted_directive_typo", "9 warning accepted_missing_colon",
    "7 info search_crawlers_blocked", "6 warning wildcard_group_not_obeyed",
    "NA warning html_body"
  ))
  expect_identical(x$documents$validation_status, "error")
})

test_that("the same lines in a plain robots.txt keep their rows", {
  body <- paste(c("User-agent: *", "Disallow: /", "Disalow: /x",
                  "Disallow /y", "two words", "some plain prose here", ""),
                collapse = "\n")
  for (per_line in c(FALSE, TRUE)) {
    x <- robots_validate_text(body, per_line = per_line)
    expect_identical(bs_rows(x$diagnostics), c(
      "6 error malformed_line", "3 warning accepted_directive_typo",
      "4 warning accepted_missing_colon", "5 warning accepted_missing_colon",
      "5 warning unknown_directive", "2 info search_crawlers_blocked",
      "1 warning wildcard_group_not_obeyed"
    ))
    expect_identical(x$documents$validation_status, "error")
  }
})

test_that("an HTML body with no acted-on line gives the html_body row alone", {
  x <- robots_validate_text(bs_page())
  expect_identical(bs_rows(x$diagnostics), "NA warning html_body")
  expect_identical(x$documents$validation_status, "warning")
  expect_identical(x$documents$diagnostic_count, 1L)
  # Six lines, none blank and none a comment; the counts of the document row
  # are those of the whole page.
  expect_match(x$diagnostics$message, paste(
    "No robots.txt reader acts on any line of it. 6 lines set no rule for",
    "any reader (blank and comment lines not counted), though such a line",
    "can still keep two User-agent groups apart. This report leaves out",
    "those lines and 1 other finding. Use `per_line = TRUE` to see every",
    "finding on every line."
  ), fixed = TRUE)
  expect_identical(x$documents$malformed_lines, 3L)
  blank <- robots_validate_text(bs_page(c("", "# a comment", "  ")))
  expect_identical(blank$diagnostics$message, x$diagnostics$message)
})

# The readers an html_body_active_line message names for the line `line`;
# "Bing's Bingbot" and "Bing's AdIdxBot" count as Bing.
bs_readers <- c(
  google = "Google", bing = "Bing", yandex = "Yandex",
  rfc9309 = "the RFC 9309 matcher", chatgpt = "ChatGPT", claude = "Claude",
  gemini = "Gemini"
)

# Those a rule in a `User-agent: *` group binds.
bs_star <- setdiff(names(bs_readers), "chatgpt")

bs_named <- function(x, line) {
  d <- x$diagnostics
  message <- d$message[d$code == "html_body_active_line" & d$line %in% line]
  if (length(message) == 0L) {
    return(character())
  }
  expect_length(message, 1L)
  said <- vapply(bs_readers, grepl, logical(1L), x = message, fixed = TRUE)
  names(bs_readers)[said]
}

# The readers whose matcher says the Disallow on `line` decides the URL. The
# first four read any crawler's groups, so they are asked as `token`, and Bing
# also as its own crawlers, which obey misspelled field names no other token
# does; each agent reader is asked as itself.
bs_decided <- function(body, line, token = "examplebot",
                       url = "https://example.com/x") {
  hit <- vapply(names(bs_readers), function(reader) {
    args <- list(body, url, reader = reader)
    if (reader %in% c("google", "bing", "yandex", "rfc9309")) {
      args$robots_product_token <- if (reader == "bing") {
        unique(c(token, "bingbot", "adidxbot"))
      } else {
        token
      }
      args[[2L]] <- rep(url, length(args$robots_product_token))
    }
    row <- do.call(robots_evaluate_text_v1, args)$results
    any(paste(row$url_decision, row$matched_line) == paste("disallow", line))
  }, logical(1L))
  names(bs_readers)[hit]
}

test_that("a grouped rule in a page is reported with the readers it binds", {
  # Google takes typos, a missing colon and a longer key (robots.cc
  # KeyIsDisallow); which other reader does is its own matcher's decision.
  seen <- list()
  for (rule in c("Disallow: /x", "Disalow: /x", "disalow: /x", "Disallow /x",
                 "disallow /x", "DisallowAITraining: /x",
                 "  disallow : /x # note")) {
    body <- bs_page(c("User-agent: *", rule))
    x <- robots_validate_text(body)
    decided <- bs_decided(body, 7L)
    expect_identical(bs_named(x, 7L), decided, label = rule)
    expect_identical(bs_rows(x$diagnostics), c(
      "NA warning html_body", "6 warning html_body_active_line",
      "7 warning html_body_active_line"
    ), label = rule)
    expect_identical(x$diagnostics$directive,
                     c(NA, "user-agent", "disallow"), label = rule)
    expect_identical(x$documents$validation_status, "warning", label = rule)
    seen[[rule]] <- decided
  }
  # ChatGPT's fetcher obeys no `*` group (observed 2026-11-13 to 2026-12-07).
  expect_identical(seen[["Disallow: /x"]], bs_star)
  expect_identical(seen[["disallow /x"]], c("google", "claude", "gemini"))
  for (rule in c("Disalow: /x", "disalow: /x", "Disallow /x",
                 "DisallowAITraining: /x")) {
    expect_identical(seen[[rule]], c("google", "bing", "claude", "gemini"),
                     label = rule)
  }
})

test_that("a line only some of Bing's crawlers use names them", {
  said <- function(lines, line) {
    d <- robots_validate_text(bs_page(lines))$diagnostics
    text <- d$message[d$code == "html_body_active_line" & d$line %in% line]
    regmatches(text, gregexpr("Bing's [A-Za-z]+|Bing(?=,| and| read)", text,
                              perl = TRUE))[[1L]]
  }
  both <- c("Bing's Bingbot", "Bing's AdIdxBot")
  # list(lines, who reads line 6, who applies line 7)
  for (case in list(
    list(c("Useragent: *", "Disallow: /x"), both[[1L]], both[[1L]]),
    list(c("User-agent: *", "Disalow: /x"), "Bing", both[[1L]]),
    list(c("User-agent: adidxbot", "Disalow: /x"), "Bing", both[[2L]]),
    list(c("User-agent: adidxbot", "Dissallow: /x"), "Bing", both[[2L]]),
    list(c("User-agent: adidxbot", "Allow /x"), "Bing", both[[2L]]),
    list(c("User agent: adidxbot", "Disalow: /x"), both[[2L]], both[[2L]]),
    list(c("Useragent: adidxbot", "Disalow: /x"), both[[2L]], both[[2L]]),
    list(c("User-agent: bingbot/2.0", "Dissallow: /x"), "Bing", both[[1L]]),
    list(c("User-agent: Foo", "Disalow: /x"), "Bing", character()),
    list(c("Useragent: Foo", "Disalow: /x"), character(), character())
  )) {
    info <- paste(case[[1L]], collapse = " | ")
    expect_identical(said(case[[1L]], 6L), case[[2L]], info = info)
    expect_identical(said(case[[1L]], 7L), case[[3L]], info = info)
  }
  lines <- c("User-agent: adidxbot", "User-agent: *", "Disalow: /x")
  expect_identical(said(lines, 8L), both)
})

test_that("an agent reader is named only for a group that binds it", {
  for (token in c("OAI-SearchBot", "ChatGPT-User", "Claude-User", "ClaudeBot",
                  "Google-Extended", "Googlebot", "examplebot")) {
    # Alone, then beside a `*` group, which some readers then do not use.
    own <- c(paste("User-agent:", token), "Disallow: /x")
    for (inside in list(own, c("User-agent: *", "Disallow: /y", own))) {
      body <- bs_page(inside)
      at <- 5L + length(inside)
      x <- robots_validate_text(body)
      decided <- bs_decided(body, at, token)
      expect_identical(bs_named(x, at), decided, label = token)
      expect_identical(bs_named(x, at - 1L), decided, label = token)
      if (length(inside) > 2L) {
        expect_identical(
          bs_named(x, 7L),
          bs_decided(body, 7L, "otherbot", "https://example.com/y"),
          label = token
        )
      }
    }
  }
})

test_that("a User-agent line is reported for the readers that group by it", {
  for (agent in c("User-agent: *", "User-agent *", "Useragent: *",
                  "user agent: *", "User-agent:*")) {
    body <- bs_page(c(agent, "Disallow: /x"))
    x <- robots_validate_text(body)
    # A reader that reads no User-agent line here applies no rule.
    decided <- bs_decided(body, 7L)
    expect_identical(bs_named(x, 6L), decided, label = agent)
    expect_identical(bs_named(x, 7L), decided, label = agent)
  }
})

test_that("a rule with no User-agent line before it is only counted", {
  # RFC 9309 section 2.2.2: a rule belongs to a group. No reader applies it.
  body <- bs_page("Disallow: /x")
  expect_identical(bs_decided(body, 6L), character())
  x <- robots_validate_text(body)
  expect_identical(bs_rows(x$diagnostics), "NA warning html_body")
  expect_match(x$diagnostics$message, " 7 lines set no rule", fixed = TRUE)

  # The same rule counts again once a group is open.
  body <- bs_page(c("Disallow: /x", "User-agent: *", "Disallow: /x"))
  x <- robots_validate_text(body)
  expect_identical(x$diagnostics$line, c(NA, 7L, 8L))
  expect_match(x$diagnostics$message[[1L]], "act on 2 lines", fixed = TRUE)
  expect_match(x$diagnostics$message[[1L]], " 7 other lines set no rule",
               fixed = TRUE)
})

test_that("Sitemap and other non-rule lines name the readers that use them", {
  x <- robots_validate_text(bs_page(c(
    "Sitemap: https://example.com/s.xml", "Clean-param: ref /shop",
    "User-agent: *", "Crawl-delay: 5", "Host: example.com",
    "Content-Signal: search=yes"
  )))
  expect_identical(x$diagnostics$line, c(NA, 6:9))
  expect_identical(
    x$diagnostics$directive,
    c(NA, "sitemap", "clean-param", "user-agent", "crawl-delay")
  )
  expect_identical(
    bs_named(x, 6L),
    c("google", "bing", "yandex")
  )
  # Yandex ignores Crawl-delay and Host (both announced in 2018).
  expect_identical(bs_named(x, 9L), "bing")
  expect_identical(bs_named(x, 7L), "yandex")
  expect_match(x$diagnostics$message[[3L]],
               "Yandex reads it as a Clean-param line.", fixed = TRUE)

  # A value the reader does not accept is ignored. Google wants a full
  # Sitemap URL; Bing and Yandex take any value but an empty one.
  bad <- bs_page(c("User-agent: *", "Sitemap:", "Crawl-delay: soon",
                   "Crawl-delay:", "Clean-param:", "Clean-param: ref shop"))
  only_agent <- c("NA warning html_body", "6 warning html_body_active_line")
  expect_identical(bs_rows(robots_validate_text(bad)$diagnostics), only_agent)
  for (value in c("our pages", "javascript:x")) {
    x <- robots_validate_text(bs_page(paste("Sitemap:", value)))
    expect_identical(bs_named(x, 6L), c("bing", "yandex"), label = value)
  }
  # Bing's parser rejects a delay too large for the number it stores.
  x <- robots_validate_text(bs_page(c("User-agent: *",
                                      "Crawl-delay: 99999999999999999999")))
  expect_identical(bs_rows(x$diagnostics), only_agent)
})

test_that("a Crawl-delay line counts only in a group Bing can select", {
  # Bing's parser gives a Crawl-delay the agents of its group, and none
  # before the first (design/robotstxtbing-v2-spec.md, section 11.2). No
  # evaluator reports a delay, so the spec is the evidence here.
  x <- robots_validate_text(bs_page(c(
    "Crawl-delay: 5", "User-agent: *", "Crawl-delay: 5", "Disallow: /x",
    "Crawl-delay: 6", "User-agent: 1bot", "Crawl-delay: 7"
  )))
  expect_identical(bs_named(x, 6L), character())
  expect_identical(bs_named(x, 8L), "bing")
  expect_identical(bs_named(x, 10L), "bing")
  expect_identical(bs_named(x, 12L), character())
})

test_that("a group no crawler can select is only counted", {
  # RFC 9309 section 2.2.1: a product token holds letters, `_` and `-`.
  for (agent in c("", "1bot", "* x")) {
    body <- bs_page(c(paste("User-agent:", agent), "Disallow: /x"))
    expect_identical(bs_decided(body, 7L), if (agent == "* x") {
      c("google", "claude", "gemini")
    } else {
      character()
    }, label = agent)
    x <- robots_validate_text(body)
    expect_identical(bs_named(x, 6L), bs_decided(body, 7L), label = agent)
    expect_identical(bs_named(x, 7L), bs_decided(body, 7L), label = agent)
  }
  # Beside a line that names a crawler, the group's rules count.
  body <- bs_page(c("User-agent: 1bot", "User-agent: *", "Disallow: /x"))
  x <- robots_validate_text(body)
  expect_identical(x$diagnostics$line, c(NA, 7L, 8L))
  expect_identical(bs_named(x, 8L), bs_star)
  x <- robots_validate_text(bs_page(c("User-agent: *", "User-agent:",
                                      "Disallow: /x")))
  expect_identical(x$diagnostics$line, c(NA, 6L, 8L))
  # Bing and Yandex select some values of their own crawlers that are no
  # whole token.
  for (case in list(c("bingbot/2.0", "bingbot"),
                    c("YandexBot/3.0", "YandexBot"),
                    c("YandexBot/4", "YandexBot"))) {
    body <- bs_page(c(paste("User-agent:", case[[1L]]), "Disallow: /x"))
    x <- robots_validate_text(body)
    decided <- bs_decided(body, 7L, case[[2L]])
    expect_identical(bs_named(x, 6L), decided, label = case[[1L]])
    expect_identical(bs_named(x, 7L), decided, label = case[[1L]])
  }
})

test_that("a User-agent line the RFC 9309 matcher skips does not name it", {
  # RFC 9309 section 2.3 wants UTF-8, so the comment's byte loses the line.
  body <- c(charToRaw("<html>\nUser-agent: * # "), as.raw(0xe9),
            charToRaw("\nDisallow: /x\n"))
  x <- robots_validate_text(body)
  expect_identical(bs_decided(body, 3L), setdiff(bs_star, "rfc9309"))
  expect_identical(bs_named(x, 2L), bs_decided(body, 3L))
  expect_identical(bs_named(x, 3L), bs_decided(body, 3L))
})

test_that("a reader is not named for a rule it can match to no URL", {
  cases <- list(
    c("Disallow: cookies", "https://example.com/cookies"),
    c("Disallow: https://example.com/x", "https://example.com/x"),
    c("Disallow: /caf\u00e9", "https://example.com/caf%C3%A9",
      "https://example.com/caf\u00e9"),
    c("Disallow: /\u0142", "https://example.com/%C5%82",
      "https://example.com/\u0142"),
    c("Disallow: /%c3%a9", "https://example.com/%C3%A9",
      "https://example.com/%c3%a9"),
    c("Disallow: /%41", "https://example.com/A",
      "https://example.com/%41"),
    c("Disallow: *x", "https://example.com/x"),
    c("Disallow: /%7e", "https://example.com/~",
      "https://example.com/%7e", "https://example.com/%7E"),
    c("Disallow: /%2e", "https://example.com/%2e",
      "https://example.com/%2E"),
    c("Disallow: /q?x=%2531", "https://example.com/q?x=%2531")
  )
  seen <- lapply(cases, function(case) {
    body <- bs_page(c("User-agent: *", case[[1L]]))
    decided <- unlist(lapply(case[-1L], function(url) {
      bs_decided(body, 7L, url = url)
    }))
    named <- bs_named(robots_validate_text(body), 7L)
    expect_setequal(named, decided)
    named
  })
  expect_identical(seen[[1L]], character())
  expect_false(any(c("bing", "yandex") %in% seen[[3L]]))
  expect_false("yandex" %in% seen[[4L]])
  # Gemini decodes these in a URL, and no dot segment and no `%25` (#273).
  has_gemini <- vapply(seen, function(named) "gemini" %in% named, NA)
  expect_identical(which(!has_gemini), c(1L, 2L, 6L, 8L))
  expect_false("yandex" %in% seen[[6L]])
  expect_identical(seen[[7L]], bs_star)
})

test_that("an AI reader is not named for a rule its URL steps miss (#277)", {
  # The rule on line 9, with one that blocks every URL after an Allow.
  body <- function(rule) {
    bs_page(c("User-agent: OAI-SearchBot", "User-agent: Claude-User",
              "User-agent: Google-Extended", rule,
              if (startsWith(rule, "Allow")) "Disallow: /"))
  }
  agents <- c("chatgpt", "claude", "gemini")
  named <- function(rule) {
    intersect(agents, bs_named(robots_validate_text(body(rule)), 9L))
  }
  # The agents that give one of `urls` the decision of `rule` on its line.
  decided <- function(rule, urls) {
    decision <- if (startsWith(rule, "Allow")) "allow" else "disallow"
    Filter(function(reader) {
      rows <- robots_evaluate_text_v1(body(rule), urls, reader = reader)$results
      9L %in% rows$matched_line[rows$url_decision == decision]
    }, agents)
  }
  host <- "https://example.com"
  # Each rule, and the URLs that could meet it: with the plain character, and
  # with the escape in both cases.
  missed <- list(
    c("/%41", "/A", "/%41"),
    c("/a%24b", "/a$b", "/a%24b"),
    c("/a%3bb", "/a;b", "/a%3bb", "/a%3Bb"),
    c("/a+b", "/a+b", "/a%2Bb", "/a%2bb"),
    c("/%41/index.html", "/A/", "/%41/", "/%41/index.html"),
    c("/index.html/%41", "/", "/index.html/A", "/index.html/%41")
  )
  # These stay as they are in every reader, or can be in a query, which has
  # steps of its own.
  met <- list(
    c("/%C3%A9", "/%C3%A9", "/%c3%a9"),
    c("/a%2Fb", "/a%2Fb", "/a%2fb"),
    c("/a%2Bb", "/a%2Bb", "/a+b"),
    c("/a%2Eb", "/a%2Eb", "/a.b"),
    c("/a/%2E", "/a/%2E/b", "/a/%2Eb"),
    c("/a/%2E$", "/a/%2E"),
    c("/a$", "/a"),
    # Claude drops a parameter without a value (#251).
    c("/q?a+b", "/q?a+b", "/q?a+b=", "/q?a+b=1")
  )
  for (type in c("Disallow:", "Allow:")) {
    for (case in c(missed, met)) {
      rule <- paste(type, case[[1L]])
      found <- decided(rule, paste0(host, case[-1L]))
      # Claude checks a URL as written too, so each rule can act there. An
      # Allow has to open both forms, which one rule that blocks all hides.
      expect_identical(named(rule), intersect(agents, c(found, "claude")),
                       label = rule)
      if (type == "Disallow:") expect_true("claude" %in% found, label = rule)
    }
    for (case in missed) {
      expect_false("chatgpt" %in% named(paste(type, case[[1L]])))
    }
    for (rule in c("/q?x=%41", "/*%41", vapply(met, `[[`, "", 1L))) {
      expect_true("chatgpt" %in% named(paste(type, rule)))
    }
    # Google's matcher starts the path at a `;` before the host.
    for (rule in c("/;b%41", "/;b+")) {
      url <- paste0("https://a", substring(rule, 2L), "@example.com/d")
      expect_true("chatgpt" %in% decided(paste(type, rule), url))
      expect_true("chatgpt" %in% named(paste(type, rule)))
    }
  }
  # An Allow of an index page opens its folder, whatever follows `index.htm`.
  for (page in c("/d/index.html%41", "/d/index.htm+")) {
    allow <- paste("Allow:", page)
    expect_identical(decided(allow, "https://example.com/d/"),
                     c("chatgpt", "gemini"))
    expect_true("chatgpt" %in% named(allow))
    expect_false("chatgpt" %in% named(paste("Disallow:", page)))
  }
  # Gemini decodes a query too, but no reader what a `*` can take from before
  # the host (#273).
  expect_false("gemini" %in% named("Disallow: /q?x=%31"))
  expect_true("gemini" %in% named("Disallow: /q?x=%3A"))
  expect_true("gemini" %in% decided("Disallow: /*%41",
                                    "https://a;b%41@example.com/d"))
  expect_true("gemini" %in% named("Disallow: /*%41"))
  # An Allow that matches only the URL as written acts for Claude.
  claude <- function(...) {
    robots_evaluate_text_v1(bs_page(c("User-agent: Claude-User", ...)),
                            "https://example.com/%41b",
                            reader = "claude")$results$url_decision
  }
  expect_identical(claude("Disallow: /%41"), "disallow")
  expect_identical(claude("Disallow: /%41", "Allow: /%41b"), "allow")
  # The page's User-agent line stays named without its rule.
  expect_true("chatgpt" %in%
                bs_named(robots_validate_text(body("Disallow: /%41")), 6L))
})

test_that("Bing is named for a rule of stray bytes only if a URL can match", {
  # A URL is valid UTF-8, and Bing compares a rule's bytes with it as
  # written. list(bytes after `Disallow: /`, a URL the rule matches or "").
  l_stroke <- "https://example.com/\u0142" # C5 82
  cjk <- "https://example.com/\u4e00" # E4 B8 80
  emoji <- "https://example.com/\U0001F600" # F0 9F 98 80
  cases <- list(
    list("c5", l_stroke), list("c5 2a", l_stroke), list("2a 82", l_stroke),
    list("2a 82 24", l_stroke), list("c5 2a 82", l_stroke),
    list("c5 2a 24", l_stroke), list("e4", cjk), list("e4 b8", cjk),
    list("2a b8 80", cjk), list("f0", emoji), list("f0 9f 98", emoji),
    list("2a 9f 98 80 24", emoji), list("2a 98 2a 80", emoji),
    list("24 c5", "https://example.com/$\u0142"),
    # The narrow ranges after E0, ED and F4.
    list("e0", "https://example.com/\u0800"),
    list("ed", "https://example.com/\ud7ff"),
    list("f4", "https://example.com/\U0010FFFF"),
    # Cut characters that no URL goes on to complete.
    list("63 61 66 e9 2e", ""), list("82", ""), list("c5 24", ""),
    list("c5 78", ""), list("ff", ""), list("e0 80", ""), list("ed a0", ""),
    list("2a 80 80 80 80", ""), list("2a c5 78", ""), list("2a c5 24", "")
  )
  for (case in cases) {
    body <- c(charToRaw("<html>\nUser-agent: *\nDisallow: /"),
              edge_hex_bytes(case[[1L]]), as.raw(0x0a))
    named <- "bing" %in% bs_named(robots_validate_text(body), 3L)
    expect_identical(named, nzchar(case[[2L]]), info = case[[1L]])
    urls <- if (named) case[[2L]] else c(l_stroke, cjk, emoji)
    decided <- vapply(urls, function(url) {
      "bing" %in% bs_decided(body, 3L, url = url)
    }, logical(1L), USE.NAMES = FALSE)
    expect_identical(decided, rep(named, length(urls)), info = case[[1L]])
  }
})

test_that("the RFC 9309 matcher is not named for text after a `$`", {
  # RFC 9309 section 2.2.3: `$` designates the end of the match pattern.
  urls <- paste0("https://example.com/", c("a", "a$b", "a%24b", "a$"))
  for (case in list(c("/a$b", FALSE), c("/a$*b", FALSE), c("/a$$b", FALSE),
                    c("/$a", FALSE), c("/a$b$", FALSE), c("/a$*", TRUE),
                    c("/a$$", TRUE), c("/a$", TRUE), c("/*a$", TRUE),
                    c("/a%24b", TRUE))) {
    body <- bs_page(c("User-agent: *", paste("Disallow:", case[[1L]])))
    named <- "rfc9309" %in% bs_named(robots_validate_text(body), 7L)
    expect_identical(named, as.logical(case[[2L]]), info = case[[1L]])
    decided <- vapply(urls, function(url) {
      "rfc9309" %in% bs_decided(body, 7L, url = url)
    }, logical(1L))
    expect_identical(any(decided), named, info = case[[1L]])
  }
})

test_that("an empty rule counts only for Yandex's Disallow", {
  # RFC 9309 section 2.2.2: an empty pattern matches nothing. Yandex reports
  # an empty Disallow as the rule that allows the URL.
  x <- robots_validate_text(bs_page(c("User-agent: *", "Disallow:")))
  expect_identical(bs_named(x, 7L), "yandex")
  x <- robots_validate_text(bs_page(c("User-agent: *", "Allow:")))
  expect_identical(bs_named(x, 7L), character())
})

test_that("a line that only keeps two groups apart is left out and counted", {
  # RFC 9309 section 2.1: a rule ends its group's User-agent lines, so line 3
  # keeps the rule for foo off every other crawler, yet matches no URL itself.
  x <- robots_validate_text(paste0(
    "<html>\nUser-agent: *\nDisallow: private\nUser-agent: foo\nDisallow: /\n"
  ))
  expect_identical(x$diagnostics$line, c(NA, 2L, 4L, 5L))
  expect_match(x$diagnostics$message[[1L]], paste(
    "2 other lines set no rule for any reader (blank and comment lines not",
    "counted), though such a line can still keep two User-agent groups apart."
  ), fixed = TRUE)
})

test_that("`per_line = TRUE` adds the acted-on rows to every other row", {
  body <- bs_page(c("User-agent: *", "Disallow: /x"))
  by_default <- robots_validate_text(body)
  every <- robots_validate_text(body, per_line = TRUE)
  acted <- function(x) {
    out <- x$diagnostics[x$diagnostics$code == "html_body_active_line", ]
    rownames(out) <- NULL
    out
  }
  expect_identical(acted(every), acted(by_default))
  expect_identical(by_default$documents$validation_status, "warning")
  expect_identical(every$documents$validation_status, "error")
  message <- every$diagnostics$message[every$diagnostics$code == "html_body"]
  expect_match(message, " 6 other lines set no rule for any reader",
               fixed = TRUE)
  expect_no_match(message, "leaves out")
  expect_identical(robots_validate_full(body), by_default)

  # More than ten acted-on lines share one row, as any code's do.
  many <- bs_page(c("User-agent: *", paste0("Disallow: /x", 1:20)))
  x <- robots_validate_text(many)
  expect_identical(bs_rows(x$diagnostics),
                   c("NA warning html_body", "6 warning html_body_active_line"))
  expect_match(x$diagnostics$message[[2L]], "^Found on 21 lines: 6, 7, 8")
  expect_identical(nrow(acted(robots_validate_text(many, per_line = TRUE))),
                   21L)
})

test_that("an XML or JSON body keeps its per-line rows", {
  for (open in c("<?xml version=\"1.0\"?>", "{\"a\": 1}")) {
    d <- robots_validate_text(paste0(
      open, "\nsome plain prose here\nUser-agent: *\nDisallow: /x\n"
    ))$diagnostics
    expect_true("2 error malformed_line" %in% bs_rows(d), label = open)
    expect_false("html_body_active_line" %in% d$code, label = open)
  }
})

test_that("rows about an HTML body's bytes stay, on acted-on lines only", {
  # A NUL past the sniffed 4,096 bytes leaves the page HTML. Line 6 is
  # padding, lines 8 and 9 a group, line 10 prose.
  pad <- strrep("a", 4200L)
  page <- function(prose, rule) {
    c(charToRaw(bs_page(pad)), charToRaw("User-agent: *\nDisallow: /x"), rule,
      charToRaw("\nprose"), prose, charToRaw(" here too\n"))
  }
  nul <- as.raw(0x00)
  x <- robots_validate_text(page(nul, raw()))
  expect_identical(x$diagnostics$line, c(NA, 8L, 9L))
  expect_identical(x$documents$nul_byte_count, 1L)
  x <- robots_validate_text(page(raw(), c(nul, charToRaw("y"))))
  expect_identical(bs_rows(x$diagnostics), c(
    "9 error nul_byte", "NA warning html_body",
    "8 warning html_body_active_line", "9 warning html_body_active_line"
  ))
  expect_true("google" %in% bs_named(x, 9L))

  # Bytes that are not UTF-8: no row of their own, and Claude reads the
  # replaced bytes, which still hold the rule.
  x <- robots_validate_text(page(as.raw(0xe9), as.raw(0xe9)))
  expect_identical(x$diagnostics$code,
                   c("html_body", rep("html_body_active_line", 2L)))
  expect_identical(x$documents$encoding, "invalid-utf-8")
  expect_true(all(validUTF8(x$diagnostics$raw_text[-1L])))
  expect_true("claude" %in% bs_named(x, 9L))
  # RFC 9309 section 2.3 wants UTF-8: its matcher skips the line.
  expect_false("rfc9309" %in% bs_named(x, 9L))

  # A byte-order mark on line 1 hides that line from Bing alone.
  bom <- c(as.raw(c(0xef, 0xbb, 0xbf)),
           charToRaw("User-agent: *\nDisallow: /x\n<html>\n"))
  x <- robots_validate_text(bom)
  expect_identical(bs_rows(x$diagnostics), c(
    "1 warning byte_order_mark", "NA warning html_body",
    "1 warning html_body_active_line", "2 warning html_body_active_line"
  ))
  expect_identical(bs_named(x, 2L), bs_decided(bom, 2L))
  expect_identical(bs_named(x, 2L), setdiff(bs_star, "bing"))

  # A NUL in the first 4,096 bytes makes the body binary, not HTML.
  x <- robots_validate_text(c(charToRaw("<html>\n"), nul,
                              charToRaw("\nsome plain prose here\n")))
  expect_false("html_body" %in% x$diagnostics$code)
  expect_true("malformed_line" %in% x$diagnostics$code)
})

test_that("a long page names only the readers that still read its end", {
  # `size` bytes, with a group on the last two lines.
  long <- function(size) {
    tail <- "\nUser-agent: *\nDisallow: /x\n"
    room <- size - nchar(tail) - 7L
    fill <- substr(strrep(paste0(strrep("a", 999L), "\n"),
                          room %/% 1000L + 1L), 1L, room)
    paste0("<html>\n", fill, tail)
  }
  last <- function(x) x$documents$line_count
  # Claude refuses a file over 500,000 bytes (observed 2026-11-12).
  x <- robots_validate_text(long(500000L))
  expect_identical(bs_named(x, last(x)), bs_star)
  x <- robots_validate_text(long(500001L))
  expect_identical(bs_named(x, last(x)), setdiff(bs_star, "claude"))
  # Google and RFC 9309 section 2.5 stop at 512,000 bytes, and so does the
  # package's Bing matcher (#238). A fetched file over that size is ignored by
  # Yandex; supplied text is read whole.
  over <- long(513000L)
  x <- robots_validate_text(over)
  expect_identical(bs_named(x, last(x)), "yandex")
  x <- robots_validate_text(paste0(over, "Sitemap: https://example.com/s\n"))
  expect_identical(bs_named(x, last(x)), "yandex")
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = over)
  })
  x <- robots_validate_url("https://example.com/x")
  expect_identical(bs_named(x, last(x)), character())

  # A line over 65,536 bytes is past a parse limit of the Bing matcher, which
  # then reads no line of the file.
  body <- bs_page(c(strrep("a", 70000L), "User-agent: *", "Disallow: /x"))
  x <- robots_validate_text(body)
  expect_identical(bs_named(x, 8L), bs_decided(body, 8L))
  expect_identical(bs_named(x, 8L), setdiff(bs_star, "bing"))
})

test_that("a page cut at max_bytes is filtered on the lines it kept", {
  page <- bs_page(c("User-agent: *", "Disallow: /x", "more plain prose here"))
  at <- regexpr("more plain", page, fixed = TRUE) + 3L
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = page)
  })
  x <- robots_validate_url("https://example.com/x", max_bytes = at)
  expect_identical(bs_rows(x$diagnostics), c(
    "NA warning html_body", "6 warning html_body_active_line",
    "7 warning html_body_active_line", "NA warning body_truncated"
  ))
  # Cut inside its first line, the page has no line to read.
  x <- robots_validate_url("https://example.com/x", max_bytes = 15L)
  expect_identical(x$diagnostics$code, c("html_body", "body_truncated"))
  expect_no_match(x$diagnostics$message[[1L]], "leaves out")
})

test_that("a fetched page keeps its redirect and Content-Type rows", {
  local_fake_ssrfr(fake_router(list(
    "http://example.com/robots.txt" = fake_moved("http://example.net/home"),
    "http://example.net/home" = fake_page(
      bs_page(), headers = list("Content-Type" = "text/html")
    )
  ))$handler)
  x <- robots_validate_url("http://example.com/x")
  expect_identical(x$diagnostics$code, c(
    "html_body", "redirect_cross_site", "content_type_not_text_plain"
  ))
  expect_identical(x$map$validation_status, "warning")
})

test_that("only readers that use a 2xx file's rules are named", {
  page <- bs_page(c("User-agent: *", "Disallow: /x",
                    "User-agent: OAI-SearchBot", "Disallow: /x",
                    "Clean-param: ref /shop"))
  served <- function(status) {
    local_fake_ssrfr(function(req) {
      fake_response(status, url = req$url, body = page)
    })
    robots_validate_url("https://example.com/x")
  }
  x <- served(200L)
  expect_identical(bs_named(x, 7L), bs_star)
  expect_identical(bs_named(x, 10L), "yandex")
  # Google documents that it uses a 2xx file; Yandex only a 200. The
  # package's policy for Bing and RFC 9309 covers no 2xx but 200.
  for (status in c(202L, 203L)) {
    x <- served(status)
    expect_identical(bs_rows(x$diagnostics), c(
      "NA warning html_body", "6 warning html_body_active_line",
      "7 warning html_body_active_line", "8 warning html_body_active_line",
      "9 warning html_body_active_line", "NA info acquisition_http_other_2xx"
    ))
    expect_identical(bs_named(x, 7L), c("google", "claude", "gemini"))
    expect_identical(bs_named(x, 9L), c("google", "chatgpt"))
  }
  # Nor for the two crawlers that obey a misspelled name.
  page <- bs_page(c("User-agent: *", "User-agent: adidxbot", "Disalow: /x"))
  expect_match(served(200L)$diagnostics$message, "Bing's Bingbot",
               fixed = TRUE, all = FALSE)
  for (status in c(202L, 203L)) {
    d <- served(status)$diagnostics
    expect_true(8L %in% d$line[d$code == "html_body_active_line"])
    expect_no_match(d$message, "Bing's (Bingbot|AdIdxBot)")
  }
})

test_that("the html_body row says when findings were left out", {
  # Cut after its group, the page keeps only acted-on lines, yet line 2 has a
  # finding of its own (accepted_directive_typo).
  page <- "User-agent: *\nDisalow: /admin/\n<html><p>some text</p></html>\n"
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = page)
  })
  left <- function(per_line) {
    x <- robots_validate_url("https://example.com/x", max_bytes = 45L,
                             per_line = per_line)
    expect_identical(x$documents$line_count, 2L)
    x$diagnostics
  }
  every <- left(TRUE)
  kept <- left(FALSE)
  n <- nrow(every) - nrow(kept)
  expect_gt(n, 0L)
  message <- kept$message[kept$code == "html_body"]
  expect_match(message, sprintf(
    "leaves out %d %s. Use `per_line = TRUE` to see every finding", n,
    if (n == 1L) "finding" else "findings"
  ), fixed = TRUE)
  expect_no_match(every$message[every$code == "html_body"], "leaves out")

  # Beside other lines the two are counted apart: no_rules is on no line.
  x <- robots_validate_text("<html>\n")
  expect_match(x$diagnostics$message, paste(
    " 1 line sets no rule for any reader (blank and comment lines not",
    "counted), though such a line can still keep two User-agent groups apart.",
    "This report leaves out that line and 1 other finding. Use"
  ), fixed = TRUE)
})

test_that("a page cut at a reader's size limit does not name that reader", {
  # The cut proves the file longer than the bytes kept.
  page <- paste0(bs_page(c("User-agent: *", "Disallow: /x")),
                 strrep(paste0(strrep("a", 99L), "\n"), 5300L))
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = page)
  })
  named <- function(max_bytes) {
    x <- robots_validate_url("https://example.com/x", max_bytes = max_bytes)
    expect_identical(x$documents$byte_size, max_bytes)
    expect_true("body_truncated" %in% x$diagnostics$code)
    bs_named(x, 7L)
  }
  expect_identical(named(499999L), bs_star)
  expect_identical(named(500000L), setdiff(bs_star, "claude"))
  expect_identical(named(511999L), setdiff(bs_star, "claude"))
  expect_identical(named(512000L), setdiff(bs_star, c("claude", "yandex")))
})

test_that("Claude's window counts the bytes it reads, not those served", {
  # Claude reads each invalid byte as the three of U+FFFD, so this page is
  # 513,895 bytes to it, over the 512,000 it reads, and 489,995 to Google.
  tail <- charToRaw("\nUser-agent: *\nDisallow: /x\n")
  bad <- rep(c(rep(as.raw(0x61), 39L), as.raw(0xe9)), 11950L)
  bad[seq.int(1L, length(bad), 400L)] <- as.raw(0x0a)
  head <- charToRaw(paste0("<html>\n", strrep("a", 4200L), "\n"))
  fill <- rep(as.raw(0x61), 489995L - length(head) - length(bad) -
                length(tail))
  fill[seq.int(1L, length(fill), 400L)] <- as.raw(0x0a)
  body <- c(head, bad, fill, tail)
  x <- robots_validate_text(body)
  expect_identical(x$documents$byte_size, 489995L)
  at <- x$documents$line_count
  expect_identical(bs_named(x, at), bs_decided(body, at))
  expect_identical(bs_named(x, at), setdiff(bs_star, "claude"))
})

test_that("many comments on one line do not hide an HTML page (#147)", {
  page <- function(n) {
    paste0("PHP notice\n", strrep("<!-- ad -->", n), "<div>x</div>\n",
           strrep("<!-- ad -->", n), "<html><body>x</body></html>\n")
  }
  for (n in c(3L, 40L, 150L)) {
    expect_no_warning(found <- robots_validate_text(page(n))$diagnostics$code)
    expect_true("html_body" %in% found, label = as.character(n))
  }
  # A run that no tag ends is given up as fast, however short its parts.
  for (run in c(strrep("<!-- ad -->", 300L), strrep("<??>", 22L),
                strrep("<??>", 5000L))) {
    body <- paste0("User-agent: *\n", run)
    expect_no_warning(found <- robots_validate_text(body)$diagnostics$code)
    expect_false("html_body" %in% found)
  }
})
