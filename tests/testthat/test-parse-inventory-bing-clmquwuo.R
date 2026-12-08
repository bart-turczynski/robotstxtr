# ROBO-clmquwuo: Bing's parse inventory, bound from the vendored core
# (robotstxtbing's Policy::inventory(), inventory.h) through
# robotstxtr_bing_inventory_(), in parse_inventory_v1() and the document
# comparator. Bing's view is the core's own parse, grouped by Bing's rules:
# it is never Google's view, and its lines map 1:1 onto the shared `lines`
# table. Yandex still waits (ROBO-yvcpayax).

bi_bytes <- function(...) {
  unlist(lapply(list(...), function(p) {
    if (is.character(p)) charToRaw(p) else as.raw(p)
  }))
}

bi_view <- function(inv, name, view = "bing") {
  table <- inv[[name]]
  table[table$reader_view == view, , drop = FALSE]
}

bi_slice <- function(bytes, first, last) {
  if (last < first) raw(0L) else bytes[first:last]
}

# Every Bing row's line indexes the shared lines table, and every rule's
# value range holds exactly its `value_raw`, inside its line.
bi_expect_lines <- function(body, info) {
  inv <- parse_inventory_v1(body, readers = "bing")
  lines <- inv$lines
  expect_identical(lines$line, seq_len(nrow(lines)), info = info)
  for (name in c("groups", "rules", "other_lines", "diagnostics")) {
    rows <- bi_view(inv, name)
    expect_true(all(rows$line %in% lines$line), info = paste(info, name))
  }
  rules <- bi_view(inv, "rules")
  for (k in seq_len(nrow(rules))) {
    expect_identical(
      bi_slice(body, rules$value_first_byte[[k]], rules$value_last_byte[[k]]),
      rules$value_raw[[k]], info = paste(info, k)
    )
    at <- rules$line[[k]]
    expect_gte(rules$value_first_byte[[k]], lines$first_byte[[at]])
    expect_lte(rules$value_last_byte[[k]], lines$last_byte[[at]])
    expect_identical(rules$first_byte[[k]], lines$first_byte[[at]])
    expect_identical(rules$last_byte[[k]], lines$last_byte[[at]])
  }
  inv
}

test_that("Bing's lines and value bytes map onto the shared lines table", {
  bodies <- list(
    lf = bi_bytes("User-agent: a\nDisallow: /lf\nAllow: /b\n"),
    crlf = bi_bytes("User-agent: a\r\nDisallow: /crlf\r\nAllow: /b\r\n"),
    cr = bi_bytes("User-agent: a\rDisallow: /cr\rAllow: /b\r"),
    crcrlf = bi_bytes("User-agent: a\r\r\nDisallow: /x\r\r\nAllow: /y\n"),
    no_final = bi_bytes("User-agent: a\nDisallow: /last"),
    bytes = bi_bytes(
      "User-agent: a\n",
      "Disallow: /nu", 0x00, "l\n",
      "Disallow: /bad", c(0xc3, 0x28), "\n",
      "Disallow: /lat", 0xe9, "n\n",
      "Allow:   /pad   # comment\n",
      "Allow:\n"
    )
  )
  for (name in names(bodies)) {
    inv <- bi_expect_lines(bodies[[name]], name)
    expect_gt(nrow(bi_view(inv, "rules")), 0L)
  }
  # CR CR LF is two line ends: the rules sit on lines 3 and 5.
  crcrlf <- parse_inventory_v1(bodies$crcrlf, readers = "bing")
  expect_identical(bi_view(crcrlf, "rules")$line, c(3L, 5L))
  expect_identical(nrow(crcrlf$lines), 5L)
  # NUL, invalid UTF-8 and Latin-1 bytes stay raw; a blank-padded value is
  # trimmed and cut at `#`; an empty value has an empty range.
  rules <- bi_view(parse_inventory_v1(bodies$bytes, readers = "bing"),
                   "rules")
  expect_identical(rules$value_raw, list(
    bi_bytes("/nu", 0x00, "l"), bi_bytes("/bad", c(0xc3, 0x28)),
    bi_bytes("/lat", 0xe9, "n"), charToRaw("/pad"), raw(0L)
  ))
  expect_identical(rules$value_last_byte[[5L]],
                   rules$value_first_byte[[5L]] - 1L)
  # A character value cannot carry a NUL or invalid bytes: NA there.
  expect_identical(rules$value_matched, c(NA, NA, NA, "/pad", NA))

  # A BOM stays in line 1, so `<BOM>User-agent: x` starts no group.
  bom <- bi_expect_lines(
    bi_bytes(c(0xef, 0xbb, 0xbf), "User-agent: x\nDisallow: /y\n"), "bom"
  )
  expect_identical(nrow(bi_view(bom, "groups")), 0L)
  other <- bi_view(bom, "other_lines")
  expect_identical(other$type, "unknown")
  expect_identical(other$line, 1L)
  expect_identical(bi_view(bom, "rules")$group_id, NA_integer_)
  # Google's view skips the BOM and groups the rule.
  expect_identical(bi_view(parse_inventory_v1(
    bi_bytes(c(0xef, 0xbb, 0xbf), "User-agent: x\nDisallow: /y\n"), "google"
  ), "groups", "google")$group_key, "x")

  empty <- bi_expect_lines(raw(0L), "empty")
  expect_identical(nrow(empty$lines), 0L)
  for (name in c("groups", "rules", "other_lines", "diagnostics")) {
    expect_identical(nrow(bi_view(empty, name)), 0L)
  }
  expect_identical(empty$readers$view_status, "complete")
  expect_identical(empty$readers$input_bytes, 0L)
})

test_that("Bing groups by its own rules, never Google's", {
  # Rule 2a: a colon-less word ends a stacked User-agent run, so Bing reads
  # two groups where Google reads one.
  run <- charToRaw("User-agent: a\nfoo\nUser-agent: b\nDisallow: /x\n")
  inv <- parse_inventory_v1(run, readers = c("google", "bing"))
  expect_identical(bi_view(inv, "groups", "google")$group_key, "a,b")
  groups <- bi_view(inv, "groups")
  expect_identical(groups$group_id, 1:2)
  expect_identical(groups$group_key, c("a", "b"))
  expect_identical(groups$line, c(1L, 3L))
  expect_identical(groups$lines, list(1L, c(3L, 4L)))
  rules <- bi_view(inv, "rules")
  expect_identical(rules$group_id, 2L)
  expect_identical(rules$group_key, "b")
  expect_identical(bi_view(inv, "other_lines")$type, "unknown")
  expect_identical(bi_view(inv, "diagnostics")$code, "missing_colon")

  # A Crawl-delay between User-agent lines ends the run too.
  delay <- charToRaw("User-agent: a\nCrawl-delay: 1\nUser-agent: b\nAllow: /\n")
  inv <- parse_inventory_v1(delay, readers = c("google", "bing"))
  expect_identical(bi_view(inv, "groups", "google")$group_key, "a,b")
  expect_identical(bi_view(inv, "groups")$group_key, c("a", "b"))
  expect_identical(bi_view(inv, "other_lines")$type, "crawl_delay")

  # An empty User-agent starts no group; duplicate agents are kept raw, the
  # key folded and deduplicated.
  dup <- charToRaw(paste0(
    "User-agent:\nUser-agent: A\nUser-agent: a\nUser-agent: B\n",
    "Disallow: /x\n"
  ))
  inv <- parse_inventory_v1(dup, readers = "bing")
  groups <- bi_view(inv, "groups")
  expect_identical(groups$group_key, "a,b")
  expect_identical(groups$line, 2L)
  expect_identical(groups$group_agents,
                   list(lapply(c("A", "a", "B"), charToRaw)))
  other <- bi_view(inv, "other_lines")
  expect_identical(other$type, "user_agent")
  expect_identical(other$value_raw, list(raw(0L)))
  expect_identical(bi_view(inv, "diagnostics")$code, "empty_user_agent")
})

test_that("group keys escape `%`, `,`, controls and high bytes", {
  body <- bi_bytes(
    "User-agent: a,b\n", "User-agent: 5%\n", "User-agent: caf", 0xe9, "\n",
    "User-agent: t", 0x01, "x\n", "Disallow: /x\n"
  )
  inv <- parse_inventory_v1(body, readers = "bing")
  key <- bi_view(inv, "groups")$group_key
  expect_identical(key, "5%25,a%2Cb,caf%E9,t%01x")
  expect_true(validUTF8(key))
  expect_identical(bi_view(inv, "groups")$group_agents[[1L]][[3L]],
                   bi_bytes("caf", 0xe9))
})

test_that("orphan, empty, inert, slashless and duplicate rules are listed", {
  body <- charToRaw(paste0(
    "Disallow: /orphan\n",
    "User-agent: a\n",
    "Disallow:\n",
    "Allow: / x\n",
    "Disallow: nos\n",
    "Disallow: /%2e%2F\n",
    "Disallow: /%2e%2F\n"
  ))
  inv <- parse_inventory_v1(body, readers = c("google", "bing"))
  rules <- bi_view(inv, "rules")
  expect_identical(rules$line, c(1L, 3:7))
  expect_identical(rules$group_id, c(NA, rep(1L, 5L)))
  expect_identical(rules$rule_status, c(
    "matchable", "empty", "inert_member", "missing_leading_slash",
    "matchable", "matchable"
  ))
  expect_null(rules$group_agents[[1L]])
  expect_true(is.na(rules$group_key[[1L]]))
  # Only a grouped candidate has a matched value; `%HH` is upper-cased.
  expect_identical(rules$value_matched,
                   c(NA, NA, NA, "nos", "/%2E%2F", "/%2E%2F"))
  expect_identical(rules$value_raw[[5L]], charToRaw("/%2e%2F"))
  expect_identical(bi_view(inv, "diagnostics")$code, c(
    "orphan_access_rule", "empty_access_rule", "access_value_missing_slash"
  ))
  # Google's view drops the orphan and has none of Bing's columns.
  google <- bi_view(inv, "rules", "google")
  expect_identical(google$line, 3:7)
  expect_true(all(is.na(google$rule_status)))
  expect_true(all(is.na(google$value_first_byte)))
})

test_that("each matched Bing rule joins exactly one inventory rule", {
  bodies <- list(
    charToRaw(paste0("User-agent: bingbot\nDisallow: /a\nAllow: /a/b\n",
                     "User-agent: *\nDisallow: /\n")),
    charToRaw("User-agent: a\nfoo\nUser-agent: bingbot\nDisallow: /x\n"),
    bi_bytes("User-agent: *\r\nDisallow: /nu", 0x00, "l\r\nAllow: /%2e\r"),
    charToRaw("Disallow: /o\nUser-agent: bingbot\nDisallow: /o\n")
  )
  urls <- c("https://e.x/a", "https://e.x/a/b", "https://e.x/x",
            "https://e.x/nu%00l", "https://e.x/%2E", "https://e.x/o",
            "https://e.x/z")
  joined <- 0L
  for (b in seq_along(bodies)) {
    rules <- bi_view(parse_inventory_v1(bodies[[b]], readers = "bing"),
                     "rules")
    got <- match_bing_v1(rep(list(bodies[[b]]), length(urls)), urls,
                         rep("bingbot", length(urls)))
    for (k in which(!is.na(got$matched_line))) {
      hit <- rules$line == got$matched_line[[k]] &
        rules$type == got$matched_rule_type[[k]] &
        vapply(rules$value_raw, identical, logical(1L),
               got$matched_rule_value_raw[[k]])
      expect_identical(sum(hit), 1L, info = paste(b, urls[[k]]))
      expect_false(is.na(rules$group_id[hit]))
      joined <- joined + 1L
    }
  }
  expect_gt(joined, 4L)
})

test_that("a body over a Bing parse limit is not parsed, with no rows", {
  long <- c(charToRaw("User-agent: *\nDisallow: /"),
            rep(charToRaw("a"), 65537L), charToRaw("\n"))
  inv <- parse_inventory_v1(long, readers = c("google", "bing"))
  bing <- inv$readers[inv$readers$reader == "bing", , drop = FALSE]
  expect_identical(bing$reader_view, "bing")
  expect_identical(bing$view_status, "not_parsed")
  expect_identical(bing$input_bytes, 0L)
  for (cap in c("groups", "rules", "other_lines", "diagnostics")) {
    expect_identical(bing[[cap]], "not_parsed", info = cap)
    expect_false(any(inv[[cap]]$reader_view == "bing"), info = cap)
  }
  expect_identical(bing$note, paste0(
    "Bing's parser refuses the body (line_length_limit_exceeded), so it has ",
    "no inventory; Google's view is not a substitute."
  ))
  # Google still reads its own view.
  expect_identical(nrow(bi_view(inv, "rules", "google")), 1L)
})

test_that("yandex waits on ROBO-yvcpayax, rfc9309 stays reserved", {
  body <- charToRaw("User-agent: *\nDisallow: /x\n")
  inv <- parse_inventory_v1(body, readers = c("bing", "yandex", "rfc9309"))
  cell <- c(yandex = "not_available: ROBO-yvcpayax",
            rfc9309 = "not_available: reserved")
  for (reader in names(cell)) {
    row <- inv$readers[inv$readers$reader == reader, , drop = FALSE]
    expect_identical(row$rules, cell[[reader]])
    expect_identical(bi_view(inv, "rules", reader)$status, cell[[reader]])
  }
  expect_identical(inv$readers$rules[inv$readers$reader == "bing"],
                   "available")
  x <- robots_compare_documents(
    data.frame(document_id = c("a", "b"), text = c("User-agent: *\n", ""),
               order = 1:2),
    tokens = "ExampleBot", readers = c("bing", "yandex"), max_requests = 0
  )
  expect_identical(x$readers$rules, c("available", cell[["yandex"]]))
  held <- x$rules[x$rules$reader_view == "yandex", , drop = FALSE]
  expect_true(all(held$status == cell[["yandex"]]))
})

# --- The comparator -----------------------------------------------------------

bi_cmp <- function(a, b, readers = c("google", "bing"), ...) {
  robots_compare_documents(
    data.frame(document_id = c("a", "b"), text = c(a, b), order = 1:2),
    tokens = "ExampleBot", readers = readers, max_requests = 0, ...
  )
}

bi_count <- function(x, reader) {
  x$pair_readers$n_rule_changes[x$pair_readers$from_reader == reader]
}

test_that("a Bing-only regrouping is a Bing rule change, not a Google one", {
  a <- "User-agent: a\nUser-agent: b\nDisallow: /x\n"
  b <- "User-agent: a\nCrawl-delay: 1\nUser-agent: b\nDisallow: /x\n"
  x <- bi_cmp(a, b)
  expect_identical(bi_count(x, "google"), 0L)
  rc <- x$rule_changes[x$rule_changes$to_reader == "bing", ]
  expect_identical(rc$change, "moved")
  expect_identical(rc$from_group_key, "a,b")
  expect_identical(rc$to_group_key, "b")
  expect_identical(bi_count(x, "bing"), 1L)
  expect_identical(
    x$pair_readers$status[x$pair_readers$from_reader == "bing"], "compared"
  )
  gc <- x$group_changes[x$group_changes$to_reader == "bing", ]
  expect_setequal(gc$group_key, c("a,b", "a", "b"))
  expect_identical(nrow(x$group_changes[x$group_changes$to_reader ==
                                          "google", ]), 0L)
  # Bing's rows in `rules` are its own view, grouped its own way, but a rule
  # of one type and value has one `rule_key` in every reader view, so a
  # pair across readers matches it.
  rules <- x$rules[x$rules$reader_view == "bing", ]
  expect_identical(rules$group_key, c("a,b", "b"))
  google <- x$rules[x$rules$reader_view == "google", ]
  expect_identical(rules$rule_key, google$rule_key)
  expect_identical(rules$rule_id[[1L]], google$rule_id[[1L]])
  expect_false(rules$rule_id[[2L]] == google$rule_id[[2L]])
})

bi_cross <- function(body) {
  robots_compare_documents(
    data.frame(document_id = c("d1", "d2"), text = c(body, body),
               order = 1:2),
    tokens = "bingbot", readers = c("google", "bing"), levels = "rules",
    pairs = data.frame(from_document_id = "d1", to_document_id = "d2",
                       from_reader = "google", to_reader = "bing"),
    derive_probes = FALSE, max_requests = 0
  )
}

test_that("google against bing on one document is no rule change", {
  x <- bi_cross("User-agent: a\nUser-agent: b\nDisallow: /x\nAllow: /y\n")
  expect_identical(x$pair_readers$n_rule_changes, 0L)
  expect_identical(nrow(x$rule_changes), 0L)
})

test_that("google against bing on a Bing regrouping is one moved rule", {
  x <- bi_cross("User-agent: a\nCrawl-delay: 1\nUser-agent: b\nDisallow: /x\n")
  expect_identical(x$pair_readers$n_rule_changes, 1L)
  rc <- x$rule_changes
  expect_identical(rc$change, "moved")
  expect_identical(rc$from_reader, "google")
  expect_identical(rc$to_reader, "bing")
  expect_identical(rc$from_group_key, "a,b")
  expect_identical(rc$to_group_key, "b")
})

test_that("a Google-only rule change is no Bing rule change", {
  # Google reads the typo `Disalow` as a rule; Bing reads an unknown line.
  x <- bi_cmp("User-agent: a\nDisalow: /x\n", "User-agent: a\nDisalow: /y\n")
  expect_identical(bi_count(x, "google"), 2L)
  expect_identical(bi_count(x, "bing"), 0L)
  oc <- x$other_line_changes[x$other_line_changes$to_reader == "bing", ]
  expect_setequal(oc$change, c("added", "removed"))
})

test_that("bing's selected group lines come from its own selection", {
  body <- "User-agent: a\nfoo\nUser-agent: examplebot\nDisallow: /x\n"
  # Identical bodies share one evaluation key, so one cell per reader.
  x <- bi_cmp(body, body, urls = "/x", derive_probes = FALSE)
  cells <- x$cells[x$cells$reader == "bing", ]
  expect_identical(cells$group_token, "ExampleBot")
  expect_identical(cells$selected_group_lines, list(3:4))
  expect_identical(cells$matched_rule_value_raw, list(charToRaw("/x")))
  google <- x$cells[x$cells$reader == "google", ]
  expect_identical(google$selected_group_lines, list(c(1L, 3L, 4L)))
  # A status cell has no group.
  docs <- data.frame(document_id = "a", text = body, http_status = 404L)
  y <- robots_compare_documents(docs, tokens = "ExampleBot",
                                readers = "bing", urls = "/x",
                                max_requests = 0, derive_probes = FALSE)
  expect_identical(y$cells$selected_group_lines, list(integer()))
})

test_that("a body Bing cannot parse is declined at the rules level", {
  long <- paste0("User-agent: *\nDisallow: /", strrep("a", 65537L), "\n")
  x <- bi_cmp(long, "User-agent: *\nDisallow: /b\n", derive_probes = FALSE)
  expect_false(any(x$rules$reader_view == "bing" & x$rules$body_label ==
                     x$documents$body_label[[1L]]))
  expect_true(is.na(bi_count(x, "bing")))
  expect_identical(bi_count(x, "google"), 2L)
})
