# Lexical validator codes: what robots_validate_text() reports about the
# bytes, lines and directive keys of a document, before groups and rules
# are read. Each code has one minimal canonical fixture, its expected rows
# (line, severity) written by hand from the fixture bytes and the code's
# documented meaning (the "Diagnostic codes" section of
# ?robots_validation_codes), one snapshot of its message, and property checks.
# Parser behavior is Google's robots.txt parser (google/robotstxt,
# robots.cc), which the package vendors; RFC 9309 where it decides.

skip_on_cran()

lex_bytes <- function(...) {
  parts <- lapply(list(...), function(p) if (is.raw(p)) p else charToRaw(p))
  unlist(parts, use.names = FALSE)
}

lex_head <- "User-agent: examplebot\n"
lex_bom <- as.raw(c(0xef, 0xbb, 0xbf))
lex_utf16le <- function(text) {
  c(as.raw(c(0xff, 0xfe)), as.vector(rbind(charToRaw(text), as.raw(0))))
}
lex_utf16be <- function(text) {
  c(as.raw(c(0xfe, 0xff)), as.vector(rbind(as.raw(0), charToRaw(text))))
}

# One case per code: `body` (raw), `rows` the expected rows of that code
# (line, severity), `raw` a substring the row's raw_text holds (line-level
# codes), `token` a bare word or count the message must hold when the
# message names what it found, and `twin` a body differing in that token,
# whose message must differ. The quotes and punctuation around a token are
# the canonical snapshot's to pin (spec section 6, Phase 2).
# These codes' messages are fixed text that names nothing from the input,
# so they have no `token` and skip the offending-token property; their
# row's line and raw_text are the evidence instead: invalid_utf8 outside a
# rule's value, invalid_utf8_comment, malformed_line, line_too_long,
# accepted_missing_colon, accepted_directive_typo, unsupported_directive,
# unknown_directive, xml_body and json_body.
lex_case <- function(body, line, severity, raw = NULL, token = NULL,
                     twin = NULL) {
  list(body = body,
       rows = data.frame(line = as.integer(line), severity = severity,
                         stringsAsFactors = FALSE),
       raw = raw, token = token, twin = twin)
}

lex_cases <- list(
  # gzip magic 1f 8b (RFC 1952 section 2.3.1); Zstandard 28 b5 2f fd
  # (RFC 8878 section 3.1.1). A whole-document row, so no line.
  compressed_body = lex_case(
    as.raw(c(0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00)), NA, "error",
    token = "gzip",
    twin = as.raw(c(0x28, 0xb5, 0x2f, 0xfd, 0x00, 0x00, 0x00))
  ),
  # A leading UTF-8 BOM: Google's parser skips it, Bing's tester does not
  # (divergence family 3); the message names the line-1 directive lost.
  byte_order_mark = lex_case(
    lex_bytes(lex_bom, lex_head, "Disallow: /a\n"), 1L, "warning",
    raw = "User-agent: examplebot", token = "User-agent",
    twin = lex_bytes(lex_bom, "Sitemap: https://example.com/s.xml\n",
                     lex_head, "Disallow: /a\n")
  ),
  # A BOM after byte 0 is part of the key, so the line is not read.
  misplaced_byte_order_mark = lex_case(
    lex_bytes(lex_head, lex_bom, "Disallow: /a\n"), 2L, "warning",
    raw = "Disallow: /a", token = "Disallow",
    twin = lex_bytes(lex_head, lex_bom, "Allow: /a\n")
  ),
  # Google's parser ends a line at its first NUL (divergence family 9).
  nul_byte = lex_case(
    lex_bytes(lex_head, "Disallow: /a", as.raw(0), "b\n"), 2L, "error",
    raw = "Disallow: /a", token = "1",
    twin = lex_bytes(lex_head, "Disallow: /a", as.raw(c(0, 0)), "b\n")
  ),
  # 0xE9 alone is not well-formed UTF-8 (RFC 3629 section 4); RFC 9309
  # section 2.3 requires UTF-8. In a rule's value the message names the
  # escaped value Google's parser keeps (robots.cc MaybeEscapePattern). The
  # twin puts the bad byte past a NUL, which the message tells apart.
  invalid_utf8 = lex_case(
    lex_bytes(lex_head, "Disallow: /caf", as.raw(0xe9), "\n"), 2L, "error",
    raw = "Disallow: /caf", token = "/caf%E9",
    twin = lex_bytes(lex_head, "Disallow: /a", as.raw(0), "caf",
                     as.raw(0xe9), "\n")
  ),
  invalid_utf8_comment = lex_case(
    lex_bytes(lex_head, "Disallow: /a # caf", as.raw(0xe9), "\n"), 2L,
    "warning", raw = "# caf",
    twin = lex_bytes(lex_head, "Disallow: /a", as.raw(0), "x # caf",
                     as.raw(0xe9), "\n")
  ),
  # Google's parser takes whitespace for a missing colon only between
  # exactly two runs of non-whitespace (robots.cc GetKeyAndValueFrom), so
  # three words are no key-value line.
  malformed_line = lex_case(
    lex_bytes(lex_head, "Disallow: /a\njust some words\n"), 3L, "error",
    raw = "just some words"
  ),
  # Google's line buffer holds 16,663 bytes of a line (robots.cc
  # kMaxLineLen, 2083 * 8 bytes less its terminator).
  line_too_long = lex_case(
    lex_bytes(lex_head, "Disallow: /", strrep("a", 17000L), "\n"), 2L,
    "error", raw = "Disallow: /aaaa"
  ),
  accepted_missing_colon = lex_case(
    lex_bytes(lex_head, "Disallow /a\n"), 2L, "warning", raw = "Disallow /a"
  ),
  # "disalow" is one of the typo spellings Google's parser accepts
  # (robots.cc KeyIsDisallow, kAllowFrequentTypos).
  accepted_directive_typo = lex_case(
    lex_bytes(lex_head, "Disalow: /a\n"), 2L, "warning", raw = "Disalow"
  ),
  # Google's parser matches directive keys by prefix (divergence family 12).
  accepted_directive_prefix = lex_case(
    lex_bytes(lex_head, "AllowFoo: /a\n"), 2L, "warning",
    raw = "AllowFoo", token = "AllowFoo",
    twin = lex_bytes(lex_head, "DisallowFoo:\n")
  ),
  # A Disallow read by prefix, by what it does: RFC 9309 section 2.2.2 lets
  # an equivalent Allow win.
  accepted_directive_prefix_live = lex_case(
    lex_bytes(lex_head, "DisallowAITraining: /a\n"), 2L, "warning",
    raw = "DisallowAITraining", token = "DisallowAITraining",
    twin = lex_bytes(lex_head, "DisallowFoo: /a\n")
  ),
  accepted_directive_prefix_canceled = lex_case(
    lex_bytes(lex_head, "Allow: /a\nDisallowAITraining: /a\n"), 3L,
    "warning", raw = "DisallowAITraining", token = "2",
    twin = lex_bytes(lex_head, "\nAllow: /a\nDisallowAITraining: /a\n")
  ),
  accepted_directive_prefix_redundant = lex_case(
    lex_bytes(lex_head, "Disallow: /a\nDisallowAITraining: /a\n"), 3L,
    "info", raw = "DisallowAITraining", token = "2",
    twin = lex_bytes(lex_head, "\nDisallow: /a\nDisallowAITraining: /a\n")
  ),
  # Noindex is a known directive that no reader here goes by.
  unsupported_directive = lex_case(
    lex_bytes(lex_head, "Disallow: /a\nNoindex: /b\n"), 3L, "warning",
    raw = "Noindex"
  ),
  unknown_directive = lex_case(
    lex_bytes(lex_head, "Disallow: /a\nFoo: bar\n"), 3L, "warning",
    raw = "Foo: bar"
  ),
  # A lost line break: Google reads the second key as part of the value.
  directive_in_value = lex_case(
    lex_bytes("User-agent: examplebot Disallow: /private/\n"), 1L,
    "warning", raw = "Disallow: /private/", token = "Disallow",
    twin = lex_bytes("User-agent: examplebot Allow: /private/\n")
  ),
  # The message counts the lines no reader acts on: two, then three.
  html_body = lex_case(
    lex_bytes("<!DOCTYPE html>\n<html><body>x</body></html>\n"), NA,
    "warning", token = "2",
    twin = lex_bytes("<!DOCTYPE html>\n<html><body>\nx</body></html>\n")
  ),
  # A User-agent line inside a page still opens a group (RFC 9309 section
  # 2.2.1); the message says what the line is read as.
  html_body_active_line = lex_case(
    lex_bytes("<html>\nUser-agent: *\n</html>\n"), 2L, "warning",
    raw = "User-agent: *", token = "User-agent",
    twin = lex_bytes("<html>\nSitemap: https://example.com/s.xml\n</html>\n")
  ),
  xml_body = lex_case(
    lex_bytes("<?xml version=\"1.0\"?>\n<urlset></urlset>\n"), NA, "warning"
  ),
  json_body = lex_case(
    lex_bytes("{\"error\": \"not found\"}\n"), NA, "warning"
  ),
  # The UTF-16 byte-order marks FF FE and FE FF (Unicode section 23.8);
  # RFC 9309 section 2.3 requires UTF-8.
  utf16_or_utf32_encoding = lex_case(
    lex_utf16le("User-agent: examplebot\nDisallow: /a\n"), NA, "warning",
    token = "UTF-16LE",
    twin = lex_utf16be("User-agent: examplebot\nDisallow: /a\n")
  ),
  # A NUL that leads line 3 ends it at once for Google, hiding its rule.
  rules_after_nul_removal = lex_case(
    lex_bytes(lex_head, "Disallow: /a\n", as.raw(0), "Disallow: /b\n"), NA,
    "warning", token = "1",
    twin = lex_bytes(lex_head, "Disallow: /a\n", as.raw(0), "Disallow: /b\n",
                     as.raw(0), "Disallow: /c\n")
  )
)

lex_diagnostics <- function(body) robots_validate_text(body)$diagnostics

lex_rows <- function(d, code) {
  out <- d[d$code == code, c("line", "severity"), drop = FALSE]
  rownames(out) <- NULL
  out
}

# The message as the snapshot stores it: ASCII, non-ASCII as <U+XXXX>, so
# the snapshot reads the same in every locale.
lex_show <- function(d, code) {
  row <- d[d$code == code, , drop = FALSE][1L, ]
  cat(sprintf("%s (%s, line %s)\n", row$code, row$severity, row$line))
  cat(iconv(row$message, "UTF-8", "ASCII", sub = "Unicode"), "\n", sep = "")
}

lex_props <- function(d, label) {
  for (i in seq_len(nrow(d))) {
    what <- sprintf("%s: %s row %d", label, d$code[[i]], i)
    msg <- d$message[[i]]
    expect_type(msg, "character")
    expect_false(is.na(msg), label = what)
    expect_true(nzchar(msg), label = what)
    expect_true(validUTF8(msg), label = what)
    # No unformatted sprintf() conversion and no NA pasted into the text.
    expect_false(grepl("%[sdif]\\b|\\bNA\\b", msg, perl = TRUE),
                 label = what)
  }
}

test_that("each lexical code is drawn by its fixture at its lines", {
  for (code in names(lex_cases)) {
    case <- lex_cases[[code]]
    d <- lex_diagnostics(case$body)
    expect_identical(lex_rows(d, code), case$rows, label = code)
    if (!is.null(case$raw)) {
      raws <- d$raw_text[d$code == code]
      expect_true(all(grepl(case$raw, raws, fixed = TRUE)), label = code)
    }
  }
})

test_that("each lexical message names what it found", {
  for (code in names(lex_cases)) {
    case <- lex_cases[[code]]
    if (is.null(case$token)) next
    d <- lex_diagnostics(case$body)
    msg <- d$message[d$code == code]
    # A bare word: not part of a longer word or number.
    word <- paste0("(?<![[:alnum:]_])\\Q", case$token, "\\E(?![[:alnum:]_])")
    expect_gt(length(msg), 0L, label = code)
    expect_true(all(grepl(word, msg, perl = TRUE)), label = code)
  }
})

test_that("a lexical code's twin input draws the code with another message", {
  for (code in names(lex_cases)) {
    case <- lex_cases[[code]]
    if (is.null(case$twin)) next
    one <- lex_diagnostics(case$body)
    two <- lex_diagnostics(case$twin)
    expect_true(code %in% two$code, label = code)
    expect_false(
      any(one$message[one$code == code] %in% two$message[two$code == code]),
      label = code
    )
  }
})

test_that("every row of every lexical fixture has a well-formed message", {
  for (code in names(lex_cases)) {
    case <- lex_cases[[code]]
    lex_props(lex_diagnostics(case$body), code)
    if (!is.null(case$twin)) {
      lex_props(lex_diagnostics(case$twin), paste(code, "twin"))
    }
  }
})

for (code in names(lex_cases)) {
  test_that(paste("canonical message:", code), {
    expect_snapshot(lex_show(lex_diagnostics(lex_cases[[code]]$body), code))
  })
}

test_that("a multi-rule lexical fixture draws exactly its rows", {
  # Each line breaks one lexical rule; the expected set is this fixture's
  # alone, sorted by code then line.
  body <- lex_bytes(
    lex_head,                         # 1
    "Disalow: /a\n",                  # 2 accepted typo
    "Disallow /b\n",                  # 3 missing colon
    "Crawl-delay: 5\n",               # 4 known, unsupported
    "Foo: bar\n",                     # 5 unknown key
    "just some words\n",              # 6 not key-value
    "Disallow: /c # caf", as.raw(0xe9), "\n" # 7 bad byte in comment
  )
  d <- lex_diagnostics(body)
  got <- d[order(d$code, d$line, method = "radix"), c("code", "line")]
  rownames(got) <- NULL
  want <- data.frame(
    code = c("accepted_directive_typo", "accepted_missing_colon",
             "invalid_utf8_comment", "malformed_line", "unknown_directive",
             "unsupported_directive"),
    line = c(2L, 3L, 7L, 6L, 5L, 4L),
    stringsAsFactors = FALSE
  )
  expect_identical(got, want)
  lex_props(d, "multi-rule")
})

test_that("a binary or compressed body draws no line rows", {
  # compressed_body replaces every line, group and rule check, no_rules
  # included.
  d <- lex_diagnostics(lex_cases$compressed_body$body)
  expect_identical(d$code, "compressed_body")
})

test_that("markup and JSON sniffing reports at most one body kind", {
  # html_body, xml_body and json_body: at most one per document, in that
  # order of precedence; a markup comment opens no xml_body.
  kinds <- c("html_body", "xml_body", "json_body")
  for (code in kinds) {
    d <- lex_diagnostics(lex_cases[[code]]$body)
    expect_identical(intersect(kinds, d$code), code, label = code)
  }
  d <- lex_diagnostics(lex_bytes("<!-- note -->\n", lex_head, "Disallow: /a\n"))
  expect_false(any(kinds %in% d$code))
})

# A rule holding a byte that is not well-formed UTF-8: Google's parser
# percent-encodes every byte over 0x7F (robots.cc MaybeEscapePattern), the
# package's Bing and Yandex matchers compare the raw byte, and its RFC 9309
# matcher skips a line that is not UTF-8 by default (RFC 9309 section 2.3).
lex_e9 <- as.raw(0xe9)
lex_utf8_rows <- function(body) {
  d <- lex_diagnostics(body)
  d[d$code %in% c("invalid_utf8", "invalid_utf8_comment"), , drop = FALSE]
}
lex_short_utf8 <- "Line bytes are not well-formed UTF-8."

test_that("only Google's matcher matches a rule with a stray byte", {
  # Each cell: the decisions for `paths`, on google, bing, yandex, rfc9309.
  decide <- function(body, paths, reader) {
    robots_evaluate_text_v1(body, paste0("https://example.com", paths), "Foo",
                            reader, reader)$results$url_decision
  }
  readers <- c("google", "bing", "yandex", "rfc9309")
  cases <- list(
    list(lex_bytes("User-agent: *\nDisallow: /caf", lex_e9, "\n"),
         c("/caf%E9", "/caf%C3%A9"),
         c("disallow allow", "allow allow", "allow allow", "allow allow")),
    list(lex_bytes("User-agent: *\nDisallow: /caf%E9\n"), "/caf%E9",
         rep("disallow", 4L)),
    # Only in a comment: the rule reads the same on Google, Bing and Yandex.
    list(lex_bytes("User-agent: *\nDisallow: /a # caf", lex_e9, "\n"), "/a",
         c("disallow", "disallow", "disallow", "allow")),
    # Only after a NUL: Google reads the rule as '/a'; Bing and Yandex read
    # the NUL and the rest as part of the rule.
    list(lex_bytes("User-agent: *\nDisallow: /a", as.raw(0), "caf", lex_e9,
                   "\n"), "/a",
         c("disallow", "allow", "allow", "allow")),
    # The stray byte last in Google's 16,663-byte line buffer.
    list(lex_bytes("User-agent: *\nDisallow: /", strrep("a", 16651L), lex_e9,
                   "bbb\n"), paste0("/", strrep("a", 16651L), "%E9"),
         c("disallow", "allow", "allow", "allow"))
  )
  for (k in seq_along(cases)) {
    case <- cases[[k]]
    got <- vapply(readers, function(reader) {
      paste(decide(case[[1L]], case[[2L]], reader), collapse = " ")
    }, "", USE.NAMES = FALSE)
    expect_identical(got, case[[3L]], info = k)
  }
})

test_that("invalid_utf8 in a rule's value names the escaped value", {
  rows <- lex_utf8_rows(lex_bytes(lex_head, "Disallow: /caf", lex_e9, "\n"))
  expect_identical(rows$code, "invalid_utf8")
  expect_identical(rows$severity, "error")
  expect_match(rows$message, paste0(
    "Google's matcher reads this Disallow value as '/caf%E9' and matches ",
    "URLs written that way; the package's Bing and Yandex matchers"
  ), fixed = TRUE)
  expect_match(rows$message, "RFC 9309 matcher, which skips the line",
               fixed = TRUE)
  # The value decides, whatever else the line holds.
  inputs <- list(
    allow = list(lex_bytes(lex_head, "Allow: /caf", lex_e9, "\n"),
                 "this Allow value as '/caf%E9'"),
    star = list(lex_bytes(lex_head, "Disallow: *", lex_e9, "\n"),
                "value as '*%E9'"),
    comment_too = list(lex_bytes(lex_head, "Disallow: /", lex_e9, " # ",
                                 lex_e9, "\n"), "value as '/%E9'"),
    nul_too = list(lex_bytes(lex_head, "Disallow: /", lex_e9, as.raw(0),
                             lex_e9, "\n"), "value as '/%E9'"),
    bom = list(lex_bytes(lex_bom, lex_head, "Disallow: /", lex_e9, "\n"),
               "value as '/%E9'"),
    missing_colon = list(lex_bytes(lex_head, "Disallow /", lex_e9, "\n"),
                         "value as '/%E9'"),
    typo = list(lex_bytes(lex_head, "Disalow: /", lex_e9, "\n"),
                "value as '/%E9'"),
    beside_valid = list(lex_bytes(lex_head, "Disallow: /\u00e9", lex_e9,
                                  "\n"), "value as '/%C3%A9%E9'"),
    truncated = list(lex_bytes(lex_head, "Disallow: /", as.raw(0xd0), "\n"),
                     "value as '/%D0'"),
    long = list(lex_bytes(lex_head, "Disallow: /", strrep("a", 100L), lex_e9,
                          "\n"),
                paste0("value as '/", strrep("a", 59L), "...'")),
    # The stray byte is the last of the 16,663 Google's line buffer keeps,
    # and ASCII follows it: no character is split, the byte stays bad.
    lead_at_cut = list(lex_bytes(lex_head, "Disallow: /",
                                 strrep("a", 16651L), lex_e9, "bbb\n"),
                       paste0("value as '/", strrep("a", 59L), "...'"))
  )
  for (name in names(inputs)) {
    rows <- lex_utf8_rows(inputs[[name]][[1L]])
    expect_identical(rows$code, "invalid_utf8", label = name)
    expect_match(rows$message, inputs[[name]][[2L]], fixed = TRUE,
                 label = name)
    lex_props(rows, name)
  }
})

test_that("a stray byte in a comment loses the line for RFC 9309 (#241)", {
  skips <- paste("no rule changes for Google, Bing or Yandex. The package's",
                 "RFC 9309 matcher skips the line.")
  decide <- function(body) {
    vapply(c("google", "bing", "yandex", "rfc9309"), function(reader) {
      robots_evaluate_text_v1(body, "https://example.com/a", "Foo", reader,
                              reader)$results$url_decision
    }, "", USE.NAMES = FALSE)
  }
  closed <- c("disallow", "disallow", "disallow")
  for (body in list(
    lex_bytes("User-agent: * # f", as.raw(0xfc), "r\nDisallow: /a\n"),
    lex_bytes("User-agent: *\nDisallow: /a # f", as.raw(0xfc), "r\n")
  )) {
    expect_identical(decide(body), c(closed, "allow"))
    expect_match(lex_utf8_rows(body)$message, skips, fixed = TRUE)
  }
  # A name lost that way joins two groups.
  joined <- lex_bytes("User-agent: *\nDisallow: /b\nUser-agent: Bad # f",
                      as.raw(0xfc), "r\nDisallow: /\n")
  expect_identical(decide(joined), c("allow", "allow", "allow", "disallow"))
  expect_match(lex_utf8_rows(joined)$message, skips, fixed = TRUE)
  # A line with nothing but a comment, or with no rule or name, loses none.
  for (line in c("# f", "Sitemap: https://example.com/s.xml # f")) {
    body <- lex_bytes("User-agent: *\n", line, as.raw(0xfc),
                      "r\nDisallow: /a\n")
    expect_identical(decide(body), c(closed, "disallow"), info = line)
    expect_match(lex_utf8_rows(body)$message, "; no rule changes.$",
                 info = line)
  }
})

test_that("invalid_utf8 outside a rule's value keeps its message", {
  nul_text <- lex_utf8_rows(lex_cases$invalid_utf8$twin)$message
  comment_text <- lex_utf8_rows(lex_cases$invalid_utf8_comment$body)$message
  inputs <- list(
    comment = list(lex_cases$invalid_utf8_comment$body, comment_text),
    past_nul = list(lex_cases$invalid_utf8$twin, nul_text),
    agent = list(lex_bytes("User-agent: a", lex_e9, "\nDisallow: /a\n"),
                 lex_short_utf8),
    key = list(lex_bytes(lex_head, "Dis", as.raw(0xff), "allow: /a\n"),
               lex_short_utf8),
    sitemap = list(lex_bytes(lex_head, "Disallow: /a\n",
                             "Sitemap: https://example.com/", lex_e9, "\n"),
                   lex_short_utf8),
    no_slash = list(lex_bytes(lex_head, "Disallow: ", lex_e9, "\n"),
                    lex_short_utf8),
    before_group = list(lex_bytes("Disallow: /", lex_e9, "\n", lex_head,
                                  "Disallow: /a\n"), lex_short_utf8),
    # Google's line buffer keeps 16,663 bytes; the stray byte lies past it.
    past_buffer = list(lex_bytes(lex_head, "Disallow: /", strrep("a", 16663L),
                                 lex_e9, "\n"), lex_short_utf8),
    # The buffer splits a valid character, which is no bad byte in the value.
    split_char = list(lex_bytes(lex_head, "Disallow: /", strrep("a", 16651L),
                                "\u00e9", lex_e9, "\n"), lex_short_utf8)
  )
  expect_match(nul_text, "after the line's first NUL", fixed = TRUE)
  expect_match(comment_text, "Only a comment holds", fixed = TRUE)
  for (name in names(inputs)) {
    rows <- lex_utf8_rows(inputs[[name]][[1L]])
    expect_identical(rows$message, inputs[[name]][[2L]], label = name)
  }
  expect_identical(nrow(lex_utf8_rows(raw(0))), 0L)
})

test_that("directive_in_value is only for a line Google reads", {
  # Google reads a line that ends within the first 512,000 bytes. Past them
  # neither code says what Google reads of such a value.
  window <- 512000L
  body <- function(line, end, ending) {
    head <- "User-agent: examplebot\nDisallow: /a\n"
    fill <- end - nchar(head) - nchar(line) - 2L
    lex_bytes(head, "#", strrep("p", fill), "\n", line, ending,
              "Disallow: /c\n")
  }
  codes <- c("directive_in_value", "user_agent_cut")
  drawn <- function(...) {
    rows <- robots_validate_text(body(...))$diagnostics
    rows$code[rows$code %in% codes & !is.na(rows$line) & rows$line == 4L]
  }
  agent <- "User-agent: Foo Disallow: /b"
  rule <- "Disallow: /b Sitemap: https://example.com/s.xml"
  for (ending in c("\n", "\r\n", "\r")) {
    for (line in c(agent, rule)) {
      label <- paste(encodeString(ending), line)
      expect_identical(drawn(line, window, ending), "directive_in_value",
                       label = label)
      # The second key's colon still lies inside the window.
      expect_identical(drawn(line, window + 1L, ending), character(),
                       label = label)
    }
  }
  expect_identical(drawn(agent, window + 100L, "\n"), character())
})

test_that("no row points to a directive_in_value row that is not there", {
  # The `*` rule on line 2 is not inherited by the group of line 4, whose
  # name Google cuts; the row that says so points to the cut line's own row.
  body <- function(end, agent) {
    head <- "User-agent: *\nDisallow: /a\n"
    fill <- end - nchar(head) - nchar(agent) - 2L
    lex_bytes(head, "#", strrep("p", fill), "\n", agent, "\nDisallow: /c\n")
  }
  row <- function(...) {
    rows <- robots_validate_text(body(...))$diagnostics
    rows$message[rows$code == "wildcard_disallows_not_inherited"]
  }
  agent <- "User-agent: Foo Disallow: /b"
  window <- 512000L
  expect_match(row(window, agent), "see the directive_in_value row.",
               fixed = TRUE)
  # Google reads no group on a line past the window, so none loses the `*`
  # rules there (#134).
  for (end in window + c(1L, 100L)) {
    expect_length(row(end, agent), 0L)
  }
  # Nor does the row on a rule repeated only where Google cuts two values.
  repeated <- function(end) {
    bytes <- c(body(end, agent),
               charToRaw("User-agent: Foo Allow: /d\nDisallow: /c\n"))
    rows <- robots_validate_text(bytes)$diagnostics
    rows$message[rows$code == "duplicate_rule"]
  }
  expect_match(repeated(window - 100L), "see the directive_in_value rows.",
               fixed = TRUE)
  expect_length(repeated(window + 1L), 0L)
  # A value that is only cut has its own row there, and none past the window.
  expect_match(row(window, "User-agent: Foo/1.0"),
               "see the user_agent_cut row.", fixed = TRUE)
  expect_length(row(window + 1L, "User-agent: Foo/1.0"), 0L)
})

test_that("directives are read in a file without a User-agent line (#267)", {
  delay <- "Crawl-delay: 3"
  files <- list(
    delay, c(delay, delay), c("Crawl-delay:", delay), c("# a", "", delay),
    c("Sitemap: https://a.example/s.xml", delay), c("Disallow: /a", delay),
    c("Host: a.example", "Clean-param: ref /a", delay),
    c("\u043f: 1", delay)
  )
  for (file in files) {
    for (end in c("\n", "\r\n", "")) {
      body <- paste0(paste(file, collapse = paste0(end, if (end == "") "\n")),
                     end)
      d <- robots_validate_text(body)$diagnostics
      d <- d[d$code == "unsupported_directive" & d$line == length(file), ]
      expect_identical(d$severity, "warning", info = body)
      expect_match(d$message, "so it is for no crawler.", fixed = TRUE,
                   info = body)
    }
  }
  # A line without a name opens a group all the same.
  d <- robots_validate_text("User-agent:\nCrawl-delay: 3\n")$diagnostics
  expect_identical(d$severity[d$code == "unsupported_directive"], "warning")
})

test_that("a directive another crawler reads is an info that says so (#267)", {
  row <- function(...) {
    d <- robots_validate_text(paste0(c(...), "\n", collapse = ""))$diagnostics
    d[d$code == "unsupported_directive", ]
  }
  says <- function(row, severity, ...) {
    expect_identical(row$severity, severity)
    expect_identical(row$message, paste(
      "`Crawl-delay` asks a crawler to wait between two fetches.", ...
    ))
  }
  ignored <- "Google's and Yandex's crawlers ignore it"
  says(row("User-agent: bingbot", "Crawl-delay: 10"), "info",
       "By its operator's own pages, Bingbot reads it.", paste0(ignored, "."))
  says(row("User-agent: AhrefsSiteAudit/6.1", "User-agent: googlebot",
           "User-agent: ahrefsbot", "Disallow: /a", "Crawl-delay: .5"), "info",
       "By their operators' own pages, AhrefsBot and AhrefsSiteAudit read it.",
       paste0(ignored, "."))
  says(row("User-agent: Pinterest", "Crawl-delay: 1"), "info",
       paste0(ignored, "."), "Whether `Pinterest` reads it is not known here.")
  says(row("User-agent: Googlebot", "User-agent: Yandex", "Crawl-delay: 1"),
       "warning", paste0(ignored, ", and its group names no other, so it"),
       "slows none down.")
  says(row("User-agent: *", "Crawl-delay: 1"), "warning", paste0(ignored, "."),
       "Under `User-agent: *` it is for the other crawlers that read it, such",
       "as Bingbot.")
  says(row("Crawl-delay: 1", "User-agent: bingbot", "Disallow: /a"), "warning",
       "No User-agent line comes before it, so it is for no crawler.")
  expect_match(row("User-agent: bingbot", "Crawl-delay: ten")$message,
               "Its value is not a number of seconds.", fixed = TRUE)
  expect_identical(row("User-agent: bingbot", "Crawl-delay: ten")$severity,
                   "warning")
  for (value in c("1.5", "0", "21", "3600")) {
    line <- paste("Crawl-delay:", value)
    says(row("User-agent: bingbot", line), "warning", paste0(ignored, "."),
         "Bingbot takes only a whole number from 1 to 20.")
    expect_identical(row("User-agent: bingbot", "User-agent: mj12bot",
                         line)$severity, "info")
  }
  expect_no_match(row("User-agent: *", "Crawl-delay: 1.5")$message, "Bingbot",
                  fixed = TRUE)
  lost <- paste("Its group names Bingbot, but Bing's matcher doesn't read the",
                "line as part of that group.")
  says(row("\ufeffUser-agent: bingbot", "Crawl-delay: 3"), "warning",
       paste0(ignored, "."), lost)
  # A line that ends Bing's group leaves Bingbot out of the next one.
  for (line in c("Host: a.example", "Clean-param: id", "Crawl-delay: 2")) {
    file <- c("User-agent: Bingbot", line, "User-agent: Googlebot",
              "Crawl-delay: 3", "Disallow: /")
    d <- row(file)
    expect_identical(d$severity, c("info", "warning"), info = line)
    says(d[2L, ], "warning", paste0(ignored, "."), lost)
    expect_no_match(d$message, "nothing", fixed = TRUE, info = line)
    expect_identical(row(file[-2L])$severity, "info", info = line)
    got <- vapply(list(file, file[-2L]), function(x) {
      robots_evaluate_text_v1(paste0(x, "\n", collapse = ""),
                              "https://a.example/", "Bingbot", "bing", "bing"
      )$results$url_decision
    }, "")
    expect_identical(got, c("allow", "disallow"), info = line)
  }
  # Each line goes by the names of its own group.
  many <- row("User-agent: Yandex", "Crawl-delay: 1", "Host: a.example",
              "Clean-param: ref /a", "", "User-agent: MJ12bot", "Disallow: /a",
              "Crawl-delay: 2", "User-agent: \u043fbot", "Crawl-delay: 2")
  expect_identical(many$severity,
                   c("warning", "info", "info", "info", "info"))
  expect_match(many$message[[2L]], "^`Host` .* Only Yandex ever read it")
  expect_match(many$message[[3L]], "^`Clean-param` .* Only Yandex reads it")
  expect_match(many$message[[4L]], "MJ12bot reads it", fixed = TRUE)
  expect_identical(robots_validate_text(
    "User-agent: bingbot\nDisallow: /a\nCrawl-delay: 1\n"
  )$documents$validation_status, "valid")
})
