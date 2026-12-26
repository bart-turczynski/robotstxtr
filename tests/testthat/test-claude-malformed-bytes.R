# A robots.txt body that is not valid UTF-8. The `claude` reader reads each
# invalid sequence as U+FFFD before parsing and matching; the `chatgpt` reader
# and the google backend match the bytes, as Google's C++ parser does.
#
# Measured for Claude-User on four of the bodies below, rl204 to rl207, through
# the Claude API `web_fetch_20250910` tool, 2026-12-07 and 2026-12-08: the same
# on 4 of 4 files both days. rl202 and rl203 name OAI-SearchBot alone and were
# asked about through OpenAI only. design/claude-reader-malformed-utf8.md holds
# the cases, the predictions and what is this package's choice rather than a
# measurement.

fffd <- as.raw(c(0xef, 0xbf, 0xbd))

# A partial byte-order mark, then one group for /t/ and one for /dc/.
partial_bom <- function(prefix, agent) {
  group <- paste0("User-agent: ", agent, "\nDisallow: ")
  c(as.raw(prefix), charToRaw(paste0(group, "/t/\n\n", group, "/dc/\n")))
}

# One group for both agents; line 4 is `Disallow: /t/` and the bytes `tail`.
high_byte_rule <- function(tail) {
  c(charToRaw(paste0("User-agent: OAI-SearchBot\nUser-agent: Claude-User\n",
                     "Disallow: /dc/\nDisallow: /t/")),
    as.raw(tail), charToRaw("\n"))
}

probe_bodies <- list(
  rl202 = partial_bom(0xef, "OAI-SearchBot"),
  rl203 = partial_bom(c(0xef, 0xbb), "OAI-SearchBot"),
  rl204 = partial_bom(0xef, "Claude-User"),
  rl205 = partial_bom(c(0xef, 0xbb), "Claude-User"),
  rl206 = high_byte_rule(0xff),
  rl207 = high_byte_rule(0xc3)
)

decisions <- function(body, paths, ...) {
  robots_evaluate_text_v1(body, paste0("https://example.com", paths),
                          ...)$results
}

letters_of <- function(results) {
  unname(c(allow = "A", disallow = "D")[results$url_decision])
}

# A file under Claude's limit as served, whose `n` bytes are mostly FF in a
# comment: decoded, each FF is three bytes.
mostly_ff <- function(n) {
  head <- charToRaw("User-agent: Claude-User\nDisallow: /p/\n# ")
  c(head, rep(as.raw(0xff), n - length(head)))
}

documents <- function(...) {
  bodies <- list(...)
  docs <- data.frame(document_id = paste0("d", seq_along(bodies)),
                     stringsAsFactors = FALSE)
  docs$body <- I(bodies)
  docs$order <- seq_along(bodies)
  docs
}

test_that("the six probe bodies are the served files", {
  expect_identical(lengths(probe_bodies, use.names = FALSE),
                   c(83L, 84L, 79L, 80L, 80L, 80L))
  # The first eight and last six digits of each served file's SHA-256.
  served <- c("007c9df4 6707d7", "72285a19 33b150", "d6afbc52 167713",
              "c127d848 9d079c", "053de7a0 c55a24", "93f7c0c1 582ac6")
  ends <- vapply(probe_bodies, function(body) {
    path <- tempfile(fileext = ".txt")
    on.exit(unlink(path))
    writeBin(body, path)
    sha <- spec_sha256_file(path)
    paste(substr(sha, 1L, 8L), substr(sha, 59L, 64L))
  }, character(1L), USE.NAMES = FALSE)
  expect_identical(ends, served)
})

test_that("claude decides the probe bodies on U+FFFD, the others on bytes", {
  # One letter per path, A allow and D disallow.
  check <- function(host, paths, claude = NULL, bytes = NULL) {
    body <- probe_bodies[[host]]
    if (!is.null(claude)) {
      r <- decisions(body, paths, reader = "claude")
      expect_identical(letters_of(r), claude, info = host)
    }
    if (!is.null(bytes)) {
      r <- decisions(body, paths, reader = "chatgpt")
      expect_identical(letters_of(r), bytes, info = host)
      r <- decisions(body, paths, robots_product_token = "OAI-SearchBot",
                     reader = "google")
      expect_identical(letters_of(r), bytes, info = host)
    }
  }
  bom_paths <- c("/ok/x/", "/dc/x/", "/t/x/")
  for (host in c("rl202", "rl203")) {
    check(host, bom_paths, bytes = c("A", "D", "D"))
  }
  for (host in c("rl204", "rl205")) {
    check(host, bom_paths, claude = c("A", "D", "A"))
  }
  check("rl206",
        c("/ok/x/", "/dc/x/", "/t/%FF/x/", "/t/%EF%BF%BD/x/", "/t/%C3%BF/x/",
          "/ok/%FF/x/", "/ok/%EF%BF%BD/x/"),
        claude = c("A", "D", "A", "D", "A", "A", "A"),
        bytes = c("A", "D", "D", "A", "A", "A", "A"))
  check("rl207",
        c("/ok/x/", "/dc/x/", "/t/%C3%A9/x/", "/t/%C3/x/", "/t/%EF%BF%BD/x/",
          "/t/%C3%83/x/", "/ok/%C3/x/"),
        claude = c("A", "D", "A", "A", "D", "A", "A"),
        bytes = c("A", "D", "D", "D", "A", "D", "A"))
})

test_that("claude's match facts describe the decoded body", {
  # rl206 is 80 bytes served, 82 with FF as the three bytes of U+FFFD.
  claude <- decisions(probe_bodies$rl206, "/t/%EF%BF%BD/x/", reader = "claude")
  expect_identical(claude$matcher_input_bytes, 82L)
  expect_identical(claude$matched_line, 4L)
  expect_identical(claude$matched_rule_value, "/t/%EF%BF%BD")
  bytes <- decisions(probe_bodies$rl206, "/t/%FF/x/", reader = "chatgpt")
  expect_identical(bytes$matcher_input_bytes, 80L)
  expect_identical(bytes$matched_line, 4L)
  expect_identical(bytes$matched_rule_value, "/t/%FF")
  # BF BD stays on line 1 of rl204, so its key is lost and only the group of
  # line 4 is Claude-User's.
  r <- decisions(probe_bodies$rl204, c("/t/x/", "/dc/x/"), reader = "claude")
  expect_identical(r$matched_line, c(NA, 5L))
  expect_identical(r$group_token, rep("Claude-User", 2L))
})

test_that("claude's group evidence is read from the decoded body", {
  # `*` deciding beside a group for another crawler is inferred; in a file
  # naming no other crawler it is observed. The leading EF costs claude the
  # line that names Googlebot.
  text <- charToRaw(paste0("User-agent: Googlebot\nDisallow: /t/\n\n",
                           "User-agent: *\nDisallow: /s/\n"))
  served <- decisions(c(as.raw(0xef), text), "/s/x/", reader = "claude")
  expect_identical(served$url_decision, "disallow")
  expect_identical(served$group_token, "*")
  expect_identical(served$group_selection_provenance, "observed")
  valid <- decisions(text, "/s/x/", reader = "claude")
  expect_identical(valid$group_selection_provenance, "inferred")
})

test_that("claude takes one U+FFFD per maximal subpart", {
  # The WHATWG Encoding Standard's UTF-8 decoder and Unicode section 3.9;
  # unmeasured for a run of more than one byte. A rule of `n` replacements
  # covers a path of `n`, not one of `n - 1`.
  cases <- list(
    "lone continuation byte" = list(0x80, 1L),
    "two-byte sequence cut short" = list(0xc3, 1L),
    "three-byte sequence cut short" = list(c(0xef, 0xbb), 1L),
    "four-byte sequence cut short" = list(c(0xf0, 0x9f, 0x98), 1L),
    "overlong, two bytes" = list(c(0xc0, 0xaf), 2L),
    "overlong, three bytes" = list(c(0xe0, 0x80, 0xaf), 3L),
    "overlong, four bytes" = list(c(0xf0, 0x80, 0x80, 0xaf), 4L),
    "surrogate" = list(c(0xed, 0xa0, 0x80), 3L),
    "past U+10FFFF" = list(c(0xf4, 0x90, 0x80, 0x80), 4L),
    "lead byte past F4" = list(c(0xf5, 0x80), 2L)
  )
  for (case in names(cases)) {
    n <- cases[[case]][[2L]]
    escapes <- strrep("%EF%BF%BD", c(n, n - 1L))
    r <- decisions(high_byte_rule(cases[[case]][[1L]]),
                   sprintf("/t/%s/x/", escapes), reader = "claude")
    expect_identical(letters_of(r), c("D", "A"), info = case)
    expect_identical(r$matched_rule_value[[1L]],
                     sprintf("/t/%s", escapes[[1L]]), info = case)
  }
  # The byte readers match the lone continuation byte itself.
  lone <- high_byte_rule(0x80)
  paths <- c("/t/%80/x/", "/t/%EF%BF%BD/x/", "/t/x/")
  expect_identical(letters_of(decisions(lone, paths, reader = "claude")),
                   c("A", "D", "A"))
  expect_identical(letters_of(decisions(lone, paths, reader = "chatgpt")),
                   c("D", "A", "A"))
})

test_that("a line ending inside a sequence still ends the line", {
  for (ending in c("\n", "\r", "\r\n")) {
    body <- c(charToRaw("User-agent: Claude-User\nDisallow: /t/"),
              as.raw(c(0xe2, 0x82)), charToRaw(paste0(ending, "Disallow: /u/")))
    r <- decisions(body, c("/t/%EF%BF%BD/x/", "/u/x/"), reader = "claude")
    info <- encodeString(ending)
    expect_identical(r$matched_line, 2:3, info = info)
    expect_identical(r$matched_rule_value, c("/t/%EF%BF%BD", "/u/"),
                     info = info)
  }
  # A sequence cut short by the end of the file: 79 bytes served, 81 decoded.
  cut <- probe_bodies$rl207[-80L]
  paths <- c("/t/%C3/x/", "/t/%EF%BF%BD/x/", "/t/%C3%A9/x/")
  r <- decisions(cut, paths, reader = "claude")
  expect_identical(letters_of(r), c("A", "D", "A"))
  expect_identical(r$matcher_input_bytes, rep(81L, 3L))
  r <- decisions(cut, paths, reader = "chatgpt")
  expect_identical(letters_of(r), c("D", "A", "D"))
  expect_identical(r$matcher_input_bytes, rep(79L, 3L))
})

test_that("a string marked bytes reads as the raw vector does", {
  marked <- rawToChar(probe_bodies$rl207)
  Encoding(marked) <- "bytes"
  r <- decisions(marked, c("/t/%C3/x/", "/t/%EF%BF%BD/x/"), reader = "claude")
  expect_identical(letters_of(r), c("A", "D"))
  expect_identical(r$matched_line, c(NA, 4L))
  expect_identical(r$matcher_input_bytes, rep(82L, 2L))
})

test_that("a valid UTF-8 body reads byte for byte under claude", {
  # A whole byte-order mark is skipped, so line 1 is kept.
  bom <- partial_bom(c(0xef, 0xbb, 0xbf), "Claude-User")
  r <- decisions(bom, c("/dc/x/", "/t/x/"), reader = "claude")
  expect_identical(r$matched_line, c(5L, 2L))
  expect_identical(r$matcher_input_bytes, rep(length(bom), 2L))
  # `/t/` and U+00E9, a well-formed two-byte sequence.
  accent <- high_byte_rule(c(0xc3, 0xa9))
  r <- decisions(accent, c("/t/%C3%A9/x/", "/t/%EF%BF%BD/x/"),
                 reader = "claude")
  expect_identical(letters_of(r), c("D", "A"))
  expect_identical(r$matcher_input_bytes, rep(length(accent), 2L))
})

test_that("claude's size refusal counts the served bytes, not the decoded", {
  # Decoded, 500,000 served bytes are about 1.5 MB. The matcher's 512,000-byte
  # window cuts the decoded comment, leaving the two complete lines, 38 bytes.
  body <- mostly_ff(500000L)
  r <- decisions(body, c("/p/x/", "/q/x/"), reader = "claude")
  expect_identical(r$policy_action, rep("use_rules", 2L))
  expect_identical(letters_of(r), c("D", "A"))
  expect_identical(r$matcher_input_bytes, rep(38L, 2L))
  expect_identical(r$matcher_body_truncated, c(TRUE, TRUE))
  expect_warning(
    refused <- decisions(mostly_ff(500001L), "/q/x/", reader = "claude"),
    class = "robotstxtr_claude_host_refused"
  )
  expect_identical(refused$policy_reason, "claude_file_over_500000_bytes")
  expect_identical(refused$url_decision, "disallow")
})

test_that("the parse inventory gives claude a decoded view", {
  inv <- parse_inventory_v1(probe_bodies$rl206,
                            c("google", "chatgpt", "claude"))
  expect_identical(inv$readers$reader_view, c("google", "google", "claude"))
  expect_identical(inv$readers$view_status, rep("complete", 3L))
  expect_identical(inv$readers$input_bytes, c(80L, 80L, 82L))
  expect_match(inv$readers$note[[3L]], "not valid UTF-8", fixed = TRUE)
  line4 <- inv$rules[inv$rules$line == 4L, ]
  google <- line4[line4$reader_view == "google", ]
  claude <- line4[line4$reader_view == "claude", ]
  expect_identical(google$value_raw[[1L]], c(charToRaw("/t/"), as.raw(0xff)))
  expect_identical(claude$value_raw[[1L]], c(charToRaw("/t/"), fffd))
  expect_identical(claude$value_matched, "/t/%EF%BF%BD")
  # Byte ranges are the served body's: line 4 ends before its line feed.
  expect_identical(google$last_byte, 79L)
  expect_identical(claude$last_byte, 79L)
  expect_identical(claude$first_byte, google$first_byte)
  # rl204: the rule of the lost line 1 is in no group.
  rules <- parse_inventory_v1(probe_bodies$rl204, c("google", "claude"))$rules
  expect_identical(rules$line[rules$reader_view == "google"], c(2L, 5L))
  expect_identical(rules$line[rules$reader_view == "claude"], 5L)
  # A valid body shares Google's view.
  valid <- parse_inventory_v1(high_byte_rule(c(0xc3, 0xa9)),
                              c("google", "claude"))
  expect_identical(valid$readers$reader_view, c("google", "google"))
})

test_that("the inventory refuses on served bytes and windows decoded ones", {
  # 200,000 bytes served are about 600,000 decoded: over both limits, but
  # only the window counts decoded bytes.
  readers <- parse_inventory_v1(mostly_ff(200000L),
                                c("google", "claude"))$readers
  expect_identical(readers$reader_view, c("google", "claude"))
  expect_identical(readers$view_status, c("complete", "window_cut"))
  expect_identical(readers$input_bytes, c(200000L, 38L))
  # The note says which limit cut the view, and only where one did.
  window <- "The decoded body is over Google's window of 512,000 bytes"
  expect_match(readers$note[[2L]], window, fixed = TRUE)
  whole <- parse_inventory_v1(mostly_ff(1000L), "claude")$readers
  expect_identical(whole$view_status, "complete")
  expect_no_match(whole$note, "window", fixed = TRUE)
})

test_that("the comparator reads claude's decoded rules", {
  # d2 writes U+FFFD where d1 has FF: the same rule to claude, another to the
  # byte readers.
  docs <- documents(probe_bodies$rl206, high_byte_rule(fffd))
  compare <- function(reader, ...) {
    robots_compare_documents(docs, tokens = "Claude-User", readers = reader,
                             ...)
  }
  x <- compare("claude", urls = "/t/%EF%BF%BD/x/")
  expect_identical(x$pair_readers$n_rule_changes, 0L)
  expect_identical(x$cells$url_decision[x$cells$probe_id ==
                                          x$probes$probe_id[[1L]]],
                   c("disallow", "disallow"))
  rule <- x$rules[x$rules$reader_view == "claude" & x$rules$line == 4L, ]
  expect_identical(rule$value_raw, list(c(charToRaw("/t/"), fffd)))
  # The probe derived from that rule names d1's decoded view.
  derived <- x$probes[x$probes$url == "/t/%EF%BF%BD", ]
  expect_identical(derived$source_document_id, "d1")
  expect_identical(derived$source_reader_view, "claude")
  expect_identical(derived$source_line, 4L)
  # One rule removed and one added.
  x <- compare("chatgpt", urls = "/x", derive_probes = FALSE)
  expect_identical(x$pair_readers$n_rule_changes, 2L)
  expect_false("claude" %in% x$rules$reader_view)
})

test_that("the comparator's claude cells join the decoded view", {
  docs <- documents(probe_bodies$rl206, probe_bodies$rl204)
  cell <- function(reader, document, url) {
    x <- robots_compare_documents(docs, tokens = "Claude-User",
                                  readers = reader, urls = url,
                                  derive_probes = FALSE)
    label <- x$documents$body_label[x$documents$document_id == document]
    x$cells[x$cells$body_label == label, ]
  }
  # rl206: the rule's bytes are the ones claude matched.
  hit <- cell("claude", "d1", "/t/%EF%BF%BD/x/")
  expect_identical(hit$matched_rule_value_raw,
                   list(c(charToRaw("/t/"), fffd)))
  # rl204: line 1 names no agent once decoded, so claude's group is lines 4
  # and 5; the bytes give google both groups.
  expect_identical(cell("claude", "d2", "/dc/x/")$selected_group_lines,
                   list(4:5))
  expect_identical(cell("google", "d2", "/dc/x/")$selected_group_lines,
                   list(c(1L, 2L, 4L, 5L)))
})

test_that("the comparator decodes no body claude refuses", {
  docs <- documents(c(mostly_ff(500001L), charToRaw("\n")),
                    probe_bodies$rl206)
  x <- suppressWarnings(robots_compare_documents(
    docs, tokens = "Claude-User", readers = "claude", urls = "/x"
  ))
  labels <- x$documents$body_label[match(c("d1", "d2"),
                                         x$documents$document_id)]
  read <- x$rules$body_label[x$rules$reader_view == "claude"]
  expect_identical(unique(read), labels[[2L]])
  expect_false("d1" %in% x$probes$source_document_id)
})

test_that("the validator says nothing of Claude-User on a malformed body", {
  # Read as Claude-User reads it, a leading EF costs line 1, so a statement
  # drawn from the bytes could be false. Foo's rows are the control.
  text <- charToRaw(paste0(
    "User-agent: Claude-User\nDisallow: /private/\nDisallow: /a?b/c\n\n",
    "User-agent: Foo\nUser-agent: Claude-User\nDisallow: /f/\n\n",
    "User-agent: Foo\nDisallow: /g\n\n",
    "User-agent: *\nDisallow: /x\nAllow: /y\n"
  ))
  codes <- c("wildcard_disallows_not_inherited", "wildcard_rules_not_inherited",
             "query_slash_encoded", "rule_slash_split",
             "user_agent_repeated_group")
  about_claude <- function(d) {
    # A slash row may name Claude-User only to except it ("every crawler the
    # group names except Claude-User"); its sentence names the fetcher.
    named <- ifelse(d$code == "rule_slash_split",
                    grepl("Anthropic's fetcher", d$message, fixed = TRUE),
                    grepl("Claude-User", d$message, fixed = TRUE))
    sort(unique(d$code[named & d$code %in% codes]))
  }
  about_foo <- function(d) {
    d$line[d$code == "user_agent_repeated_group" &
             grepl("Foo", d$message, fixed = TRUE)]
  }
  inherited <- codes[1:2]
  # The rows that say nothing of Claude-User. Its own are on lines 1, 3 and 6;
  # the info inheritance row is one row for both crawlers, checked below.
  others <- function(d) {
    d <- d[!(d$code %in% codes & d$line %in% c(1L, 3L, 6L)) &
             !d$code %in% c("wildcard_rules_not_inherited", "invalid_utf8",
                            "invalid_utf8_comment"),
           c("line", "code", "severity", "message")]
    rownames(d) <- NULL
    d
  }
  valid <- robots_validate_text(text)$diagnostics
  expect_identical(about_claude(valid), sort(codes))
  both <- valid$message[valid$code == inherited[[2L]]]
  expect_match(both, "Claude-User (line 1); and Foo (line 5)", fixed = TRUE)
  expect_identical(about_foo(valid), 9L)
  split <- valid$code == "rule_slash_split" & valid$line == 1L
  expect_identical(valid$severity[split], "warning")
  bodies <- list(
    "line 1 lost" = c(as.raw(0xef), text),
    "a comment only" = c(text, charToRaw("# "), as.raw(c(0xff, 0x0a)))
  )
  for (case in names(bodies)) {
    d <- robots_validate_text(bodies[[case]])$diagnostics
    expect_identical(about_claude(d), character(), info = case)
    expect_identical(about_foo(d), 9L, info = case)
    # The slash row on line 1 is for Claude-User alone. The one for Foo stays,
    # without the Claude-User sentence, as info.
    split <- d[d$code == "rule_slash_split", ]
    expect_identical(split$line, 5L, info = case)
    expect_identical(split$severity, "info", info = case)
    # Foo keeps both inheritance rows, on its own line and in its name alone.
    foo <- d[d$code %in% inherited, ]
    expect_setequal(foo$code, inherited)
    expect_identical(foo$line, c(5L, 5L), info = case)
    expect_match(foo$message, "^Foo obeys only ", info = case)
    expect_identical(others(d), others(valid), info = case)
  }
})

test_that("a line of Claude-User's dropped row is not reported instead", {
  # Line 4 repeats Bar and opens Claude-User's only group, whose inheritance
  # row owns the line: one line, one report. Without that row the repeat still
  # stays unreported.
  text <- charToRaw(paste0(
    "User-agent: Bar\nDisallow: /b/\n\n",
    "User-agent: Bar\nUser-agent: Claude-User\nDisallow: /c/\n\n",
    "User-agent: *\nDisallow: /x\n"
  ))
  on_line4 <- function(body) {
    d <- robots_validate_text(body)$diagnostics
    d$code[d$line == 4L & d$code %in% c("wildcard_disallows_not_inherited",
                                        "user_agent_repeated_group")]
  }
  expect_identical(on_line4(text), "wildcard_disallows_not_inherited")
  expect_identical(on_line4(c(as.raw(0xef), text)), character())
})

test_that("the contract lists the decoding as claude's observed behavior", {
  behaviors <- robots_engine_contract_v1()$readers$behaviors
  row <- behaviors[behaviors$behavior == "replacement_decoding", ]
  # One row: no other reader, chatgpt included, models a decoding.
  expect_identical(row$reader, "claude")
  expect_true(row$modeled)
  expect_identical(row$evidence_tier, "observed")
  expect_identical(row$measured, "2026-12-07 and 2026-12-08")
  # What was measured, then what is this package's choice.
  for (part in c("4 of 4 files", "web_fetch_20250910",
                 "other surfaces not tested", "multi-byte invalid run",
                 "declared non-UTF-8 charset",
                 "512,000-byte window over the decoded bytes")) {
    expect_match(row$note, part, fixed = TRUE)
  }
})
