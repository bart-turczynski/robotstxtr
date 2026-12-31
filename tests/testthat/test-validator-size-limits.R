# Files longer than Google or Claude's fetcher takes (#134): the
# file_over_size_limit row, and no row about a rule nobody reads.

skip_on_cran()

sl_pad <- function(n) strrep(paste0("# ", strrep("x", 97L), "\n"), n)
sl_rows <- function(body, ...) {
  validate_document_bytes(charToRaw(body), "s", "supplied", ...)$diagnostics
}
sl_limit <- function(rows) rows[rows$code == "file_over_size_limit", ]
# `head`, a comment line that fills the file up to `size` bytes, and `tail`.
sl_body <- function(size, head, tail = "") {
  fill <- size - nchar(head) - nchar(tail) - 2L
  paste0(head, "#", strrep("x", fill), "\n", tail)
}
# `tail` after comment lines that fill the file up to `size` bytes: no line is
# too long for a reader, which would take some advice away.
sl_lines <- function(size, tail) {
  left <- size - nchar(tail, "bytes") - 2L
  pad <- sl_pad(left %/% 100L)
  charToRaw(enc2utf8(paste0(pad, "#", strrep("x", left %% 100L), "\n", tail)))
}

test_that("a rule past what Google reads draws and hides no row (#134)", {
  body <- paste0("User-agent: *\nDisallow: /a$\nDisallow: /q/\n",
                 sl_pad(5120L),
                 "Disallow: /a?\nDisallow: /q\nDisallow: /z$\n")
  decide <- function(path) {
    robots_evaluate_text_v1(body, paste0("https://example.com", path),
                            "Googlebot", "google", "google"
                            )$results$url_decision
  }
  # Lines 5124 to 5126 count for nothing.
  expect_identical(vapply(c("/z", "/a", "/a?x=1", "/q/", "/q"), decide, "",
                          USE.NAMES = FALSE),
                   c("allow", "disallow", "allow", "disallow", "allow"))
  rows <- sl_rows(body)
  expect_false(any(rows$line > 5122L, na.rm = TRUE))
  expect_match(rows$message[rows$code == "rule_end_anchor_query"],
               "The Disallow on line 2 blocks '/a' but not '/a?x=1'",
               fixed = TRUE)
  expect_match(rows$message[rows$code == "rule_slash_split"],
               "The Disallow on line 3 blocks the URL '/q/', but '/q' stays",
               fixed = TRUE)
  expect_identical(nrow(sl_limit(rows)), 1L)
  expect_match(sl_limit(rows)$message,
               "Google reads the first 512,000 bytes only, up to line 5122.",
               fixed = TRUE)
})

test_that("no row takes a line past the window for one Bing reads (#238)", {
  tail <- paste0("User-agent: bingbot\nDisalow: /p\nDisallow: /caf\u00e9\n",
                 "Disallow:/\u200bx\nAllow /q\nDisallow: /q\n")
  # In a file Bing reads whole, each of these rows speaks of it.
  bing <- c("bing_rule_raw_non_ascii", "bing_rule_inert_unicode",
            "disallow_tied_for_some")
  short <- robots_validate_text(paste0("User-agent: *\nDisallow: /a\n\n",
                                       tail))$diagnostics
  expect_true(all(bing %in% short$code))
  body <- paste0("User-agent: *\nDisallow: /a\n\n", sl_pad(5120L), tail)
  rows <- robots_validate_text(body, per_line = TRUE)$diagnostics
  expect_false(any(bing %in% rows$code))
  late <- rows$message[!is.na(rows$line) & rows$line > 5123L]
  expect_gt(length(late), 0L)
  expect_no_match(late, "Bing")
  expect_match(sl_limit(rows)$message, paste(
    "The package's Bing matcher stops there too: Bing documents no limit, but",
    "Bingbot was observed to stop somewhere from 500,100 to 512,000 bytes."
  ), fixed = TRUE)
  # The evaluator agrees: Bingbot follows the `*` group.
  read <- robots_evaluate_text_v1(
    body, paste0("https://example.com", c("/a", "/p", "/q", "/caf%C3%A9")),
    "bingbot", reader = "bing"
  )$results
  expect_identical(read$url_decision, c("disallow", "allow", "allow", "allow"))
  expect_identical(unique(read$group_token), "*")
})

test_that("no advice to rewrite an Allow moves it past the window (#238)", {
  fill <- function(size, head, tail) {
    left <- size - nchar(head) - nchar(tail)
    paste0(head, sl_pad(left %/% 100L - 1L), "#",
           strrep("x", 98L + left %% 100L), "\n", tail)
  }
  # The colon would push the last line out of what Google and Bing read.
  tied <- function(size) {
    rows <- sl_rows(fill(size, "User-agent: *\nDisallow: /ab\n", "Allow /ab"))
    rows$message[rows$code == "disallow_tied_for_some"]
  }
  expect_match(tied(511999L), "write line [0-9]+ as `Allow: /ab`")
  expect_no_match(tied(512000L), "To open it for all of them")
})

test_that("the file made of a Bing group's rules fits Bing's window (#238)", {
  # 16,000 rules of 31 bytes: a blank more in each would pass the limit.
  rules <- paste0("Allow:/", sprintf("%023d", 1:16000), "\n", collapse = "")
  bytes <- charToRaw(paste0("User-agent:*\n", rules, "Disallow:/zz\n"))
  read <- reader_star_rules(validation_document(bytes, bytes, FALSE), "bing")
  expect_identical(read$allows, 16000L)
  expect_gt(length(read$text), 495000L)
  expect_identical(bing_body_window(read$text), read$text)
})

test_that("a group past what Google reads replaces no `*` group (#134)", {
  tail <- "User-agent: Googlebot\nDisallow: /tmp/\n"
  body <- paste0("User-agent: *\nDisallow: /private/\n\n", sl_pad(5200L), tail)
  lost <- c("wildcard_disallows_not_inherited",
            "wildcard_rules_not_inherited")
  expect_false(any(lost %in% sl_rows(body)$code))
  # The same groups in a file Google reads whole draw the row.
  expect_true("wildcard_disallows_not_inherited" %in% sl_rows(
    paste0("User-agent: *\nDisallow: /private/\n\n", tail)
  )$code)
  # Nor does a name, an Allow or a full block there join the rows above it.
  others <- c(
    allow_reopens_wildcard_disallow =
      "User-agent: Googlebot\nDisallow: /\nAllow: /private/x\n",
    user_agent_repeated_group =
      "User-agent: foo\nDisallow: /b\n\nUser-agent: foo\nDisallow: /c\n",
    empty_disallow_with_full_block = "User-agent: foo\nDisallow:\nDisallow: /\n"
  )
  for (code in names(others)) {
    head <- "User-agent: *\nDisallow: /private/\n\n"
    expect_true(code %in% sl_rows(paste0(head, others[[code]]))$code,
                label = code)
    expect_false(
      code %in% sl_rows(paste0(head, sl_pad(5200L), others[[code]]))$code,
      label = code
    )
  }
  # A `*` line there does not make a group above it one for every crawler.
  joined <- paste0("User-agent: foo\n", sl_pad(5200L),
                   "User-agent: *\nDisallow: /p\n")
  expect_false("user_agent_joined_across_blank" %in% sl_rows(joined)$code)
  cut <- sl_rows(sub("foo", "Foo/1.0", joined, fixed = TRUE))
  expect_match(cut$message[cut$code == "user_agent_cut"], paste(
    "gets no rules from Google's matcher: no `User-agent: *` line ends inside",
    "the first 512,000 bytes, all Google reads."
  ), fixed = TRUE)
})

test_that("the row comes with the first byte over a limit (#134)", {
  head <- "User-agent: *\nDisallow: /b\n"
  tail <- "Disallow: /a\n"
  said <- function(size, ...) sl_limit(sl_rows(sl_body(size, head, tail), ...))
  expect_identical(nrow(said(500000L)), 0L)
  row <- said(500001L)
  expect_identical(row$severity, "warning")
  expect_identical(row$line, NA_integer_)
  expect_match(row$message, "^The file is 500,001 bytes long[.] Claude-User")
  # Google reads a file of 512,000 bytes whole, and one byte more loses it
  # the last line, unless that byte is only the line's end.
  expect_no_match(said(512000L)$message, "Google")
  expect_match(said(512002L)$message,
               "Google reads the first 512,000 bytes only, up to line 3.",
               fixed = TRUE)
  whole <- said(512001L)$message
  expect_no_match(whole, "Google")
  expect_match(whole, "over 500 KB", fixed = TRUE)
  # A cut body of 500,000 bytes is a longer file.
  expect_match(said(500000L, max_bytes = 500000L,
                    body_truncated = TRUE)$message,
               "^The file is more than 500,000 bytes long[.] Claude-User")
})

test_that("no row says what Claude-User may fetch in such a file (#134)", {
  head <- paste0("User-agent: Claude-User\nDisallow: /a/\nDisallow: /b?c=/\n",
                 "\nUser-agent: *\nDisallow: /d\n")
  fits <- sl_rows(sl_body(500000L, head))
  expect_match(fits$message[fits$code == "rule_slash_split"][[1L]],
               "Claude-User may fetch '/a/'", fixed = TRUE)
  expect_true("query_slash_encoded" %in% fits$code)
  long <- sl_rows(sl_body(500001L, head))
  expect_false("query_slash_encoded" %in% long$code)
  long <- long[!long$code %in% c("file_over_size_limit", "agent_family_partial",
                                 "wildcard_group_not_obeyed"), ]
  expect_length(grep("Claude", long$message, fixed = TRUE), 0L)
  # The evaluator agrees: that reader refuses every URL.
  decide <- function(size) {
    robots_evaluate_text_v1(sl_body(size, head), "https://example.com/open",
                            "Claude-User", reader = "claude"
                            )$results$url_decision
  }
  expect_identical(decide(500000L), "allow")
  expect_warning(refused <- decide(500001L), "over its 500,000-byte limit")
  expect_identical(refused, "disallow")
})

test_that("no line to add where it takes the file past a size limit (#226)", {
  # Only the smallest limit counts, and the readers' table holds it.
  limit <- min(engine_reader_table_v1()$body_limit_bytes, na.rm = TRUE)
  tail <- "User-agent: *\nAllow: /x\nDisallow: /a$\nDisallow: /b$\n"
  added <- "Disallow: /a?\r\nDisallow: /b?\r\n"
  row <- function(size) {
    rows <- sl_rows(sl_body(size, "", tail))
    rows$message[rows$code == "rule_end_anchor_query"]
  }
  decide <- function(body, path) {
    robots_evaluate_text_v1(body, paste0("https://example.com", path),
                            "Claude-User", reader = "claude"
                            )$results$url_decision
  }
  # The largest file with the lines in the row: they may end in CRLF, after a
  # line end the file lacked.
  most <- limit - nchar(added) - 2L
  expect_match(row(most), "add 'Disallow: /a?' for line 4 and", fixed = TRUE)
  longer <- paste0(sl_body(most, "", tail), "\r\n", added)
  expect_identical(nchar(longer), limit)
  expect_identical(decide(longer, "/x"), "allow")
  expect_identical(decide(longer, "/a?x=1"), "disallow")
  # Past that, the row says what is wrong and names no line.
  for (size in c(most + 1L, limit, 512000L, 512001L)) {
    said <- row(size)
    expect_match(said, "blocks '/a' but not '/a?x=1'", fixed = TRUE)
    expect_no_match(said, "Disallow: |[Aa]dd ")
  }
  full <- sl_body(limit, "", tail)
  expect_identical(decide(full, "/x"), "allow")
  expect_warning(refused <- decide(paste0(full, added), "/x"),
                 "over its 500,000-byte limit")
  expect_identical(refused, "disallow")
})

test_that("the other rows that say to add lines count them too (#229)", {
  limit <- min(engine_reader_table_v1()$body_limit_bytes, na.rm = TRUE)
  # `added`: what a reader of the row adds, for all rows of the code. `gone`:
  # what the row no longer says. `kept`: what it still says.
  cases <- list(
    # A rule copied with its comment, one that the message shows longer than it
    # is written, and the `*` Allow it takes along.
    wildcard_disallows_not_inherited = list(
      tail = paste0("User-agent: *\nDisallow: /a # all of it\n",
                    "Disallow:/\u00e9\nAllow: /a/b\n\n",
                    "User-agent: foo\nDisallow: /c\n"),
      added = c("Disallow: /a # all of it", "Disallow: /%C3%A9",
                "Allow: /a/b"),
      gone = " If the group was meant to add to `User-agent: *`, repeat",
      kept = "foo obeys only this group"
    ),
    allow_reopens_wildcard_disallow = list(
      tail = paste0("User-agent: *\nDisallow: /p/secret\n\n",
                    "User-agent: foo\nDisallow: /\nAllow: /p/\n"),
      added = "Disallow: /p/secret",
      gone = " If this path was meant to stay blocked for it, repeat",
      kept = "so Allows there reopen this path"
    ),
    # Two groups, each with the name and the rules of the `*` group.
    named_group_not_obeyed = list(
      tail = paste0("User-agent: *\nDisallow: /d\n\n",
                    "User-agent: ChatGPT-User\nDisallow: /d\nDisallow: /e\n",
                    "\nUser-agent: ChatGPT-User\nUser-agent: foo\n",
                    "Disallow: /d\nDisallow: /f\n"),
      added = rep(c("User-agent: OAI-SearchBot", "Disallow: /d"), 2L),
      gone = " To restrict them, name `OAI-SearchBot` in this group",
      kept = "naming `OAI-SearchBot`. The same holds the other way"
    ),
    user_agent_product_name = list(
      tail = paste0("User-agent: Claude\nDisallow: /a\n\n",
                    "User-agent: claude\nDisallow: /b\n"),
      added = rep("User-agent: ClaudeBot", 2L),
      gone = " add a `User-agent: ClaudeBot` line",
      kept = "`ClaudeBot`. Whether ClaudeBot takes `Claude` as its name"
    ),
    bing_rule_raw_non_ascii = list(
      tail = "User-agent: *\nDisallow: /\u043f\nAllow:/\u017c # x\n",
      added = c("Disallow: /%D0%BF", "Allow:/%C5%BC # x"),
      gone = " Add the escaped form as a second rule",
      kept = "only to the identically escaped URL."
    )
  )
  for (code in names(cases)) {
    case <- cases[[code]]
    said <- function(size) {
      rows <- robots_validate_text(sl_lines(size, case$tail),
                                   per_line = TRUE)$diagnostics
      rows$message[rows$code == code]
    }
    most <- limit - sum(nchar(case$added, "bytes") + 2L) - 2L
    advised <- said(most)
    expect_gt(length(advised), 0L)
    expect_true(all(grepl(case$gone, advised, fixed = TRUE)), label = code)
    # The rows stay, without the advice, also past the limits.
    for (size in c(most + 1L, 512001L)) {
      bare <- said(size)
      expect_length(bare, length(advised))
      expect_true(all(grepl(case$kept, bare, fixed = TRUE)), label = code)
      expect_false(any(grepl("repeat |[Aa]dd |, name `", bare)), label = code)
    }
  }
})

test_that("a repeated rule counts as long as it is copied or shown (#229)", {
  rules <- data.frame(type = c("disallow", "allow", "disallow"),
                      value = c("/a\001b\tc", "/%C3%A9", "/d"),
                      line = c(2L, 3L, 5L))
  # "Disallow: /a\\x01b\\tc", "Allow: /%C3%A9", and line 5 with its comment.
  expect_equal(repeated_rule_bytes(rules, c(13L, 9L, 9L, 0L, 30L)),
               c(20, 14, 30))
})

test_that("advice that adds no line stays at a size limit (#229)", {
  limit <- min(engine_reader_table_v1()$body_limit_bytes, na.rm = TRUE)
  row <- function(tail, code) {
    rows <- robots_validate_text(sl_lines(limit, tail))$diagnostics
    rows$message[rows$code == code]
  }
  expect_match(row(paste0("User-agent: *\nDisallow: /p\n\n",
                          "User-agent: foo\nDisallow: /\nAllow: /p/x\n"),
                   "allow_reopens_wildcard_disallow"),
               "it, remove the Allow on line", fixed = TRUE)
  expect_match(row("User-agent: *\nDisallow: /\u043f\nDisallow: /%D0%BF\n",
                   "bing_rule_raw_non_ascii"),
               "keep both rules", fixed = TRUE)
})

test_that("lines_fit_size_limits() counts every line and its end (#226)", {
  limit <- min(engine_reader_table_v1()$body_limit_bytes, na.rm = TRUE)
  expect_true(lines_fit_size_limits(limit - 7L, "abc"))
  expect_false(lines_fit_size_limits(limit - 6L, "abc"))
  expect_true(lines_fit_size_limits(limit - 12L, c("abc", "abc")))
  expect_false(lines_fit_size_limits(limit - 11L, c("abc", "abc")))
  # Lines given by their length, past what an integer holds.
  expect_true(lines_fit_size_limits(limit - 12L, bytes = c(3L, 3L)))
  expect_false(lines_fit_size_limits(0L, bytes = rep(.Machine$integer.max, 2L)))
})

test_that("canonical message: file_over_size_limit", {
  body <- sl_body(520000L, "User-agent: *\nDisallow: /b\n", "Disallow: /a\n")
  expect_snapshot(sl_limit(sl_rows(body))$message)
})
