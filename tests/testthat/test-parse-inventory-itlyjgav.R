# The parse inventory, one shape for every reader, Google's view filled
# (ROBO-itlyjgav; design/document-comparison.md sections 5 and 7).
#
# Google's view keeps each rule's value bytes exactly as the parser reads
# them (rule_raw_value(), blanks stripped as the parser strips them) beside
# the canonical, post-MaybeEscapePattern value the matcher uses. Yandex and
# rfc9309 report `not_available: <ticket>` and never Google's value; Bing's
# own view is pinned in test-parse-inventory-bing-clmquwuo.R. Lines follow
# Google's split (LF, CR LF, lone CR) with byte ranges.

pi_bytes <- function(...) {
  unlist(lapply(list(...), function(p) {
    if (is.character(p)) charToRaw(p) else as.raw(p)
  }))
}

pi_google <- function(inv, name) {
  table <- inv[[name]]
  table[table$reader_view == "google", , drop = FALSE]
}

pi_waiting <- c(
  # Yandex's inventory is not vendored yet (YDX-erlregdy); ROBO-yvcpayax
  # binds it. Bing's is bound (ROBO-clmquwuo).
  yandex = "not_available: ROBO-yvcpayax",
  # ROBO-tcgppljp landed, and its matcher reports no groups: no open ticket
  # would supply them (ROBO-wkxsizby, MR 4a).
  rfc9309 = "not_available: reserved"
)

# A body of `size` bytes: a group, then a comment run, then `tail` at the end.
pi_padded <- function(size, tail) {
  head <- charToRaw("User-agent: *\nDisallow: /head\n")
  tail <- charToRaw(tail)
  fill <- size - length(head) - length(tail) - 1L
  c(head, rep(charToRaw("#"), fill), charToRaw("\n"), tail)
}

test_that("raw value bytes are kept exactly beside the canonical value", {
  body <- pi_bytes("User-agent: *\nDisallow: /caf", c(0xc3, 0xa9), "*\n")
  rules <- pi_google(parse_inventory_v1(body), "rules")
  expect_identical(nrow(rules), 1L)
  expect_identical(rules$value_raw[[1L]],
                   pi_bytes("/caf", c(0xc3, 0xa9), "*"))
  expect_identical(rules$value_matched, "/caf%C3%A9*")
  expect_identical(rules$type, "disallow")
  expect_identical(rules$line, 2L)
  # The canonical value is the one the matcher reports for the same line.
  match <- match_google_v1(body, "https://example.com/caf%C3%A9x",
                           "Googlebot")
  expect_identical(match$matched_line, rules$line)
  expect_identical(match$matched_rule_value, rules$value_matched)
})

test_that("escapes, `$`, invalid UTF-8, latin1 and NUL keep their bytes", {
  body <- pi_bytes(
    "User-agent: *\n",
    "Disallow: /a%2fb$\n",
    "Disallow: /lat", 0xe9, "n\n",
    "Allow: /bad", c(0xc3, 0x28), "\n",
    "Disallow: /nu", 0x00, "l/rest\n",
    "Disallow:   /pad   # comment\n",
    "Disallow:\n"
  )
  rules <- pi_google(parse_inventory_v1(body), "rules")
  expect_identical(rules$value_raw, list(
    charToRaw("/a%2fb$"),
    pi_bytes("/lat", 0xe9, "n"),
    pi_bytes("/bad", c(0xc3, 0x28)),
    charToRaw("/nu"),
    charToRaw("/pad"),
    raw(0L)
  ))
  expect_identical(rules$value_matched, c(
    "/a%2Fb$", "/lat%E9n", "/bad%C3(", "/nu", "/pad", ""
  ))
  expect_identical(rules$line, 2:7)
})

test_that("yandex and rfc9309 read not_available, never Google's", {
  body <- charToRaw("User-agent: *\nDisallow: /x\nSitemap: https://e.x/s\n")
  inv <- parse_inventory_v1(body)
  readers <- inv$readers
  for (reader in names(pi_waiting)) {
    row <- readers[readers$reader == reader, , drop = FALSE]
    expect_identical(row$reader_view, reader)
    expect_identical(row$view_status, "not_available")
    expect_true(is.na(row$input_bytes))
    for (cap in c("groups", "rules", "other_lines", "diagnostics")) {
      expect_identical(row[[cap]], pi_waiting[[reader]])
      table <- inv[[cap]]
      held <- table[table$reader_view == reader, , drop = FALSE]
      expect_identical(nrow(held), 1L)
      expect_identical(held$status, pi_waiting[[reader]])
    }
    rule <- inv$rules[inv$rules$reader_view == reader, , drop = FALSE]
    expect_null(rule$value_raw[[1L]])
    expect_true(is.na(rule$value_matched))
    expect_true(is.na(rule$line))
    expect_true(is.na(rule$group_key))
  }
  for (reader in c("google", "chatgpt", "claude")) {
    row <- readers[readers$reader == reader, , drop = FALSE]
    expect_identical(row$reader_view, "google")
    expect_identical(row$rules, "available")
  }
  expect_identical(unique(inv$rules$status[inv$rules$reader_view == "google"]),
                   "available")
})

test_that("only requested readers are listed, and readers are checked", {
  body <- charToRaw("User-agent: *\nDisallow: /x\n")
  inv <- parse_inventory_v1(body, readers = "chatgpt")
  expect_identical(inv$readers$reader, "chatgpt")
  expect_identical(inv$readers$reader_view, "google")
  expect_identical(unique(inv$rules$reader_view), "google")
  inv <- parse_inventory_v1(body, readers = "yandex")
  expect_identical(inv$rules$status, pi_waiting[["yandex"]])
  inv <- parse_inventory_v1(body, readers = "bing")
  expect_identical(unique(inv$rules$reader_view), "bing")
  expect_error(parse_inventory_v1(body, readers = "msnbot"),
               class = "robotstxtr_invalid_reader")
  expect_error(parse_inventory_v1("User-agent: *"),
               class = "robotstxtr_invalid_inventory_body")
  inv <- parse_inventory_v1(body, readers = c("google", "google"))
  expect_identical(inv$readers$reader, "google")
  expect_identical(nrow(inv$rules), 1L)
})

test_that("Google's window and Claude's refusal limit cut the views", {
  # The last rule starts past 512,000 bytes: Google's matcher never reads it.
  over <- pi_padded(512100L, "Disallow: /late\n")
  inv <- parse_inventory_v1(over)
  rules <- pi_google(inv, "rules")
  expect_false(any(vapply(rules$value_raw, identical, logical(1L),
                          charToRaw("/late"))))
  expect_identical(rules$value_matched, "/head")
  google <- inv$readers[inv$readers$reader == "google", , drop = FALSE]
  expect_identical(google$view_status, "window_cut")
  expect_lte(google$input_bytes, 512000L)
  cut_note <- paste0("The body is over Google's window of 512,000 bytes: ",
                     "lines past the window are not read.")
  for (reader in c("google", "chatgpt")) {
    expect_identical(inv$readers$note[inv$readers$reader == reader], cut_note)
  }
  match <- match_google_v1(over, "https://example.com/late", "Googlebot")
  expect_identical(match$url_decision, "allow")

  # Between Claude's 500,000 and Google's 512,000 bytes: Google reads the
  # last rule, Claude refuses the host and applies none.
  mid <- pi_padded(505000L, "Disallow: /late\n")
  inv <- parse_inventory_v1(mid)
  expect_identical(pi_google(inv, "rules")$value_matched, c("/head", "/late"))
  claude <- inv$readers[inv$readers$reader == "claude", , drop = FALSE]
  expect_identical(claude$reader_view, "claude")
  expect_identical(claude$view_status, "refused")
  expect_identical(claude$input_bytes, 0L)
  for (cap in c("groups", "rules", "other_lines", "diagnostics")) {
    expect_identical(claude[[cap]], "refused")
    expect_false(any(inv[[cap]]$reader_view == "claude"))
  }
  # A complete view needs no note.
  expect_true(is.na(inv$readers$note[inv$readers$reader == "chatgpt"]))
  expect_identical(claude$note, paste0(
    "The body is over Claude's refusal limit of 500,000 bytes: ",
    "the whole host is refused, so no rule applies."
  ))
  expect_false(any(inv$rules$reader_view == "claude"))
  chatgpt <- inv$readers[inv$readers$reader == "chatgpt", , drop = FALSE]
  expect_identical(chatgpt$reader_view, "google")
  expect_identical(chatgpt$view_status, "complete")

  # At Claude's limit, Claude reads Google's view.
  at <- pi_padded(500000L, "Disallow: /late\n")
  readers <- parse_inventory_v1(at)$readers
  expect_identical(readers$reader_view[readers$reader == "claude"], "google")
})

test_that("Google's window ends at byte 512,000", {
  # The rule's text ends at byte 512,000 and its LF is byte 512,001: the
  # window keeps the text and drops the LF, as the matcher does.
  edge <- pi_padded(512001L, "Disallow: /late\n")
  inv <- parse_inventory_v1(edge, readers = "google")
  expect_identical(inv$readers$view_status, "window_cut")
  expect_identical(inv$readers$input_bytes, 512000L)
  expect_identical(pi_google(inv, "rules")$value_matched, c("/head", "/late"))
  match <- match_google_v1(edge, "https://example.com/late", "Googlebot")
  expect_identical(match$url_decision, "disallow")

  # The last complete line ends at byte 512,000 exactly.
  exact <- c(pi_padded(512000L, "Disallow: /late\n"),
             charToRaw("Disallow: /after\n"))
  inv <- parse_inventory_v1(exact, readers = "google")
  expect_identical(inv$readers$input_bytes, 512000L)
  expect_identical(pi_google(inv, "rules")$value_matched, c("/head", "/late"))
  match <- match_google_v1(exact, "https://example.com/after", "Googlebot")
  expect_identical(match$url_decision, "allow")
})

test_that("lines split at LF, CR LF and a lone CR, with byte ranges", {
  body <- pi_bytes(
    c(0xef, 0xbb, 0xbf), "User-agent: *\r\n",
    "Disallow: /crlf\r",
    "Disallow: /cr\n",
    "\r\n",
    "Allow: /last"
  )
  inv <- parse_inventory_v1(body)
  lines <- inv$lines
  split <- split_validation_lines(body)
  expect_identical(nrow(lines), length(split))
  expect_identical(lines$line, seq_along(split))
  for (k in seq_along(split)) {
    expect_identical(
      validation_raw_slice(body, lines$first_byte[[k]], lines$last_byte[[k]]),
      split[[k]]
    )
  }
  expect_identical(lines$first_byte[[1L]], 1L)
  expect_identical(lines$last_byte[[4L]], lines$first_byte[[4L]] - 1L)
  rules <- pi_google(inv, "rules")
  expect_identical(rules$line, c(2L, 3L, 5L))
  expect_identical(rules$value_raw,
                   lapply(c("/crlf", "/cr", "/last"), charToRaw))
  expect_identical(rules$first_byte, lines$first_byte[rules$line])
  expect_identical(rules$last_byte, lines$last_byte[rules$line])
  # The BOM is not part of a value on line 1.
  groups <- pi_google(inv, "groups")
  expect_identical(groups$group_agents[[1L]], list(charToRaw("*")))
  # The line numbers are the matcher's.
  match <- match_google_v1(body, "https://example.com/cr", "Googlebot")
  expect_identical(match$matched_line, 3L)
})

test_that("groups carry raw agents, a reader key and their lines", {
  body <- charToRaw(paste0(
    "Disallow: /orphan\n",
    "User-agent: Googlebot-News/2.1\n",
    "User-agent: *\n",
    "User-agent: googlebot-news\n",
    "Disallow: /news\n",
    "Sitemap: https://example.com/s.xml\n",
    "Allow: /news/ok\n",
    "User-agent: 1bot\n",
    "Disallow: /one\n"
  ))
  inv <- parse_inventory_v1(body)
  groups <- pi_google(inv, "groups")
  expect_identical(groups$group_id, 1:2)
  expect_identical(groups$group_key, c("*,googlebot-news", ""))
  expect_identical(groups$group_agents[[1L]], lapply(
    c("Googlebot-News/2.1", "*", "googlebot-news"), charToRaw
  ))
  expect_identical(groups$line, c(2L, 8L))
  expect_identical(groups$lines, list(c(2L, 3L, 4L, 5L, 7L), c(8L, 9L)))
  rules <- pi_google(inv, "rules")
  # The rule before any User-agent is in no group.
  expect_identical(rules$line, c(5L, 7L, 9L))
  expect_identical(rules$group_id, c(1L, 1L, 2L))
  expect_identical(rules$group_key, c("*,googlebot-news", "*,googlebot-news",
                                      ""))
  expect_identical(rules$group_agents[[3L]], list(charToRaw("1bot")))
  diag <- pi_google(inv, "diagnostics")
  expect_identical(diag$code[diag$line == 1L], "rule_outside_group")
})

test_that("a User-agent naming no token adds no key to its group", {
  body <- charToRaw("User-agent: *\nUser-agent: 1bot\nDisallow: /y\n")
  groups <- pi_google(parse_inventory_v1(body), "groups")
  expect_identical(groups$group_key, "*")
})

test_that("group keys sort bytewise, whatever the collation", {
  body <- charToRaw("User-agent: *\nUser-agent: -x\nDisallow: /\n")
  old <- Sys.getlocale("LC_COLLATE")
  set <- suppressWarnings(Sys.setlocale("LC_COLLATE", "en_US.UTF-8"))
  key <- tryCatch({
    # Under this collation the default sort puts `-x` before `*`.
    skip_if_not(nzchar(set), "the en_US.UTF-8 locale is not installed")
    skip_if_not(identical(sort(c("*", "-x")), c("-x", "*")),
                "en_US.UTF-8 collates `*` before `-x` here")
    pi_google(parse_inventory_v1(body), "groups")$group_key
  }, finally = Sys.setlocale("LC_COLLATE", old))
  expect_identical(key, "*,-x")
})

test_that("other lines keep their key and value bytes apart from rules", {
  body <- pi_bytes(
    "Sitemap: https://example.com/s.xml\n",
    "User-agent: *\n",
    "Crawl-delay: 5\n",
    "Clean-param: ref /x\n",
    "Content-Signal: search=yes\n",
    "Ho", 0xe9, "st :  example.com  \n",
    "Disallow: /x\n"
  )
  other <- pi_google(parse_inventory_v1(body), "other_lines")
  expect_identical(other$type, c("sitemap", rep("unknown", 4L)))
  expect_identical(other$line, c(1L, 3L, 4L, 5L, 6L))
  expect_identical(other$name_raw, list(
    charToRaw("Sitemap"), charToRaw("Crawl-delay"), charToRaw("Clean-param"),
    charToRaw("Content-Signal"), pi_bytes("Ho", 0xe9, "st")
  ))
  expect_identical(other$value_raw, lapply(c(
    "https://example.com/s.xml", "5", "ref /x", "search=yes", "example.com"
  ), charToRaw))
})

test_that("other lines carry their own lines' byte ranges", {
  body <- charToRaw(paste0(
    "Sitemap: https://example.com/s.xml\n",
    "User-agent: *\n",
    "Crawl-delay: 5\n",
    "Disallow: /x\n",
    "Host: example.com"
  ))
  inv <- parse_inventory_v1(body)
  other <- pi_google(inv, "other_lines")
  expect_identical(other$line, c(1L, 3L, 5L))
  expect_identical(other$first_byte, c(1L, 50L, 78L))
  expect_identical(other$last_byte, c(34L, 63L, 94L))
  expect_identical(other$first_byte, inv$lines$first_byte[other$line])
  expect_identical(other$last_byte, inv$lines$last_byte[other$line])
})

test_that("a key's bytes: BOM, leading blanks and a missing colon", {
  # The BOM on line 1 is not part of the key.
  other <- pi_google(
    parse_inventory_v1(pi_bytes(c(0xef, 0xbb, 0xbf), "Sitemap: x\n")),
    "other_lines"
  )
  expect_identical(other$name_raw, list(charToRaw("Sitemap")))
  expect_identical(other$value_raw, list(charToRaw("x")))

  # Without a colon, the key ends at the first blank after the leading ones.
  inv <- parse_inventory_v1(charToRaw(paste0(
    "User-agent: *\n",
    "Crawl-delay 5\n",
    " \tClean-param ref\n",
    "   Host: example.com\n"
  )))
  other <- pi_google(inv, "other_lines")
  expect_identical(other$line, 2:4)
  expect_identical(other$name_raw,
                   lapply(c("Crawl-delay", "Clean-param", "Host"), charToRaw))
  expect_identical(other$value_raw,
                   lapply(c("5", "ref", "example.com"), charToRaw))
  diag <- pi_google(inv, "diagnostics")
  expect_identical(diag$line, 2:3)
  expect_identical(diag$code, rep("missing_colon", 2L))
})

test_that("a NUL, a `#` or the line buffer before the colon leaves no key", {
  # The parser cuts the line at a NUL, at its first `#` and at 16,663 bytes
  # before it looks for the separator. A key cut that way loses its
  # separator, so the line is no directive and has no other_lines row; a cut
  # after the separator leaves the key whole.
  inv <- parse_inventory_v1(pi_bytes(
    "User-agent: *\n",
    "Crawl", 0x00, "-delay: 5\n",
    "Foo#bar: x\n",
    strrep("a", 17000L), ": x\n",
    "Crawl-delay: 5", 0x00, ": 6\n",
    "Clean-param: ref # c: d\n"
  ))
  other <- pi_google(inv, "other_lines")
  expect_identical(other$line, 5:6)
  expect_identical(other$name_raw,
                   lapply(c("Crawl-delay", "Clean-param"), charToRaw))
  expect_identical(other$value_raw, lapply(c("5", "ref"), charToRaw))
  diag <- pi_google(inv, "diagnostics")
  expect_identical(diag$line, c(2L, 3L, 4L, 4L))
  expect_identical(diag$code, c("no_directive", "no_directive",
                                "line_too_long", "no_directive"))
})

test_that("the parser's blanks, VT, FF, CR and LF among them, are stripped", {
  for (blank in c(0x0b, 0x0c)) {
    body <- pi_bytes("User-agent: *\nDisallow: /x", blank, "\n")
    rules <- pi_google(parse_inventory_v1(body), "rules")
    expect_identical(rules$value_raw, list(charToRaw("/x")))
    match <- match_google_v1(body, "https://example.com/x", "Googlebot")
    expect_identical(match$matched_rule_value, "/x")
    expect_identical(rawToChar(rules$value_raw[[1L]]),
                     match$matched_rule_value)
  }
  # A CR or LF ends a line before the parser sees it, so only the helper
  # meets them.
  expect_identical(
    parse_inventory_strip_v1(pi_bytes(c(0x0d, 0x0a, 0x0b), "/x",
                                      c(0x0c, 0x0d, 0x0a, 0x20, 0x09))),
    charToRaw("/x")
  )
  expect_identical(parse_inventory_strip_v1(as.raw(c(0x0d, 0x0a))), raw(0L))
})

test_that("blank and comment lines raise no diagnostic", {
  inv <- parse_inventory_v1(charToRaw("User-agent: *\n\n# c\nDisallow: /y\n"))
  diag <- pi_google(inv, "diagnostics")
  expect_identical(nrow(diag), 0L)
  expect_identical(pi_google(inv, "rules")$line, 4L)
})

test_that("missing colon, an overlong line and an empty body", {
  long <- strrep("a", 20000L)
  body <- charToRaw(paste0(
    "User-agent: *\n",
    "Disallow /nocolon\n",
    "Disallow: /", long, "\n",
    "Disalow: /typo\n",
    "just words here\n"
  ))
  inv <- parse_inventory_v1(body)
  rules <- pi_google(inv, "rules")
  expect_identical(rules$line, 2:4)
  expect_identical(rules$value_raw[[1L]], charToRaw("/nocolon"))
  # The parser keeps 16,663 bytes of the line; the key, colon and blank go.
  expect_length(rules$value_raw[[2L]], 16663L - 10L)
  expect_identical(rules$value_matched[[2L]],
                   rawToChar(rules$value_raw[[2L]]))
  expect_identical(rules$value_raw[[3L]], charToRaw("/typo"))
  diag <- pi_google(inv, "diagnostics")
  expect_identical(diag$line, 2:5)
  expect_identical(diag$code, c("missing_colon", "line_too_long",
                                "accepted_typo", "no_directive"))

  empty <- parse_inventory_v1(raw())
  expect_identical(nrow(empty$lines), 0L)
  for (name in c("groups", "rules", "other_lines", "diagnostics")) {
    expect_identical(nrow(pi_google(empty, name)), 0L)
    expect_identical(sum(empty[[name]]$reader_view %in% names(pi_waiting)),
                     2L)
  }
  expect_identical(
    empty$readers$view_status[empty$readers$reader == "google"], "complete"
  )
})
