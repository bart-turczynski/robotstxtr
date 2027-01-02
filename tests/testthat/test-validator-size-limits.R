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

test_that("no rule to add where it takes the file past Bing's limit (#285)", {
  # `tail`, after filler rules of another group that bring the file to `rules`
  # Allow and Disallow lines. That group blocks the whole site, so that no row
  # says to add a rule to it.
  filled <- function(rules, tail) {
    own <- length(gregexpr("(Dis)?allow:", tail, ignore.case = TRUE)[[1L]])
    paste0("User-agent: filler\nDisallow: /\n",
           paste0("Disallow: /f", seq_len(rules - own - 1L), "/\n",
                  collapse = ""),
           "\n", tail)
  }
  # `added`: by how many rules the rows' advice makes the file longer. `gone`
  # and `kept`: what the rows say at most that many below the limit, and
  # always. `code`: theirs, where the name is another.
  cases <- list(
    bing_rule_raw_non_ascii = list(
      tail = "User-agent: *\nDisallow: /\u043f\nAllow: /\u017c\n", added = 2L,
      gone = "Add the escaped form", kept = "byte for byte"
    ),
    wildcard_disallows_not_inherited = list(
      tail = paste0("User-agent: *\nDisallow: /a\nDisallow: /b\n\n",
                    "User-agent: foo\nDisallow: /c\n"),
      added = 2L, gone = "was meant to add to `User-agent: *`, repeat",
      kept = "do not apply to it"
    ),
    allow_reopens_wildcard_disallow = list(
      tail = paste0("User-agent: *\nDisallow: /p/secret\n\n",
                    "User-agent: foo\nDisallow: /\nAllow: /p/\n"),
      added = 1L, gone = "was meant to stay blocked for it, repeat",
      kept = "so Allows there reopen this path"
    ),
    named_group_not_obeyed = list(
      tail = paste0("User-agent: *\nDisallow: /d\n\n",
                    "User-agent: ChatGPT-User\nDisallow: /e\n\n",
                    "User-agent: ChatGPT-User\nUser-agent: foo\n",
                    "Disallow: /g\n"),
      added = 2L, gone = "name `OAI-SearchBot` in this group",
      kept = "naming `OAI-SearchBot`"
    ),
    rule_end_anchor_query = list(
      tail = "User-agent: *\nDisallow: /a$\nDisallow: /b$\n", added = 2L,
      gone = "add 'Disallow: /a?'", kept = "blocks '/a' but not '/a?x=1'"
    ),
    rule_inner_whitespace = list(
      tail = "User-agent: *\nDisallow: /a/, /b/\n", added = 1L,
      gone = "Write one line for each path", kept = "This one lists several"
    ),
    # A list that may be split in two ways gets no lines written out.
    unclear_list = list(
      code = "rule_inner_whitespace",
      tail = "User-agent: *\nDisallow: /a|b /c\n", added = 1L,
      gone = "Write one line for each path", kept = "This one lists several"
    )
  )
  # The matcher reads the limit and no rule more.
  limit <- bing_rule_limit
  decide <- function(body) {
    suppressWarnings(robots_evaluate_text_v1(
      body, "https://example.com/a", "bingbot", reader = "bing"
    ))$results$url_decision
  }
  full <- filled(limit, "User-agent: bingbot\nDisallow: /a$\n")
  expect_identical(decide(full), "disallow")
  expect_false(identical(decide(paste0(full, "Disallow: /a?\n")), "disallow"))
  # The rows count against that limit, so a lower one shows the same sooner.
  local_mocked_bindings(bing_rule_limit = 60L)
  for (name in names(cases)) {
    case <- cases[[name]]
    code <- if (is.null(case$code)) name else case$code
    said <- function(rules) {
      rows <- robots_validate_text(filled(rules, case$tail),
                                   per_line = TRUE)$diagnostics
      rows <- rows[is.na(rows$line) | rows$line > rules - 10L, ]
      rows$message[rows$code == code]
    }
    most <- 60L - case$added
    advised <- said(most)
    expect_gt(length(advised), 0L)
    expect_match(advised, case$kept, fixed = TRUE)
    expect_true(any(grepl(case$gone, advised, fixed = TRUE)), label = name)
    bare <- said(most + 1L)
    expect_length(bare, length(advised))
    expect_match(bare, case$kept, fixed = TRUE)
    expect_false(any(grepl(case$gone, bare, fixed = TRUE)), label = name)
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

# A file of `size` bytes: `head`, complete comment lines of at most 100 bytes,
# and `tail`, which has no line break of its own. `eol` replaces each "\n".
sl_edge <- function(size, head, tail, eol = "\n", mark = FALSE) {
  head <- gsub("\n", eol, head, fixed = TRUE)
  tail <- gsub("\n", eol, tail, fixed = TRUE)
  line <- function(n) paste0("#", strrep("x", n - 1L - nchar(eol)), eol)
  left <- size - 3L * mark - nchar(head) - nchar(tail)
  pad <- strrep(line(100L), left %/% 100L - 1L)
  rest <- 100L + left %% 100L
  text <- paste0(head, pad, line(rest %/% 2L), line(rest - rest %/% 2L), tail)
  bytes <- c(if (mark) utf8_bom, charToRaw(text))
  stopifnot(length(bytes) == size)
  bytes
}
sl_eols <- c(LF = "\n", CR = "\r", CRLF = "\r\n")
sl_code <- function(bytes, code) {
  rows <- validate_document_bytes(bytes, "s", "supplied")$diagnostics
  rows[rows$code == code, ]
}
# How many lines of `bytes` are read as Google and as Bing.
sl_read <- function(bytes) {
  nrow(google_body_line_ranges(google_body_window(bytes)))
}
sl_fix <- function(bytes, value, name) {
  charToRaw(sub(value, name, rawToChar(bytes), fixed = TRUE))
}
sl_decide <- function(bytes, path, token = "bingbot", reader = "bing") {
  robots_evaluate_text_v1(bytes, paste0("https://example.com", path), token,
                          reader = reader)$results$url_decision
}
# The words of a user_agent_near_miss row whose correction changes the lines
# read, and those that say what a correction does.
sl_unsaid <- paste(
  "Correcting the name changes the file's length, and with it which lines lie",
  "in the first 512,000 bytes, all that is read of a file for it, so what the",
  "correction changes is not stated."
)
sl_said <- paste0("It may (not )?fetch|No difference was found|would open|",
                  "This line lies past|only part of it was tried")
sl_unread <- paste(
  "The mark also takes up three of the first 512,000 bytes, all that is read",
  "as Google and Bing: without it, they read further down the file, and what",
  "that changes is not stated."
)

test_that("google_body_edit_moves() counts the lines read (#244)", {
  # Each line of short files, made longer and shorter, against a window of 12
  # bytes.
  local_mocked_bindings(google_body_limit = function() 12L)
  shapes <- list(c(5, 4, 3), c(12, 0, 0), c(4, 0, 0, 0, 0, 4), 14,
                 c(0, 9, 2, 2), c(3, 7, 1), c(6, 4, 0, 0), c(9, 3, 3),
                 c(1, 1, 1, 1, 1, 1, 1, 1))
  cases <- expand.grid(shape = seq_along(shapes), end = c(FALSE, TRUE),
                       eol = unname(sl_eols), stringsAsFactors = FALSE)
  seen <- logical()
  for (k in seq_len(nrow(cases))) {
    eol <- cases$eol[[k]]
    bytes <- charToRaw(paste0(
      paste(strrep("x", shapes[[cases$shape[[k]]]]), collapse = eol),
      if (cases$end[[k]]) eol
    ))
    lines <- google_body_line_ranges(bytes)
    lines$inside <- google_body_inside(lines)
    size <- lines$last_byte - lines$first_byte + 1L
    for (line in which(size > 0L)) {
      shift <- (1L - size[[line]]):6L
      real <- vapply(shift, function(by) {
        edited <- c(bytes[seq_len(lines$first_byte[[line]] - 1L)],
                    rep(charToRaw("y"), size[[line]] + by),
                    bytes[-seq_len(lines$last_byte[[line]])])
        sl_read(edited) != sl_read(bytes)
      }, NA)
      expect_identical(
        google_body_edit_moves(lines, rep(line, length(shift)), shift), real,
        label = paste(c(cases[k, ], line), collapse = " ")
      )
      seen <- c(seen, real)
    }
  }
  expect_gt(sum(seen), 100L)
  expect_gt(sum(!seen), 100L)
})

test_that("a correction that moves the window's end predicts nothing (#244)", {
  near <- function(bytes) sl_code(bytes, "user_agent_near_miss")
  silent <- function(row, bytes, value, name = "bingbot") {
    expect_false(sl_read(sl_fix(bytes, value, name)) == sl_read(bytes))
    expect_identical(row$severity, "info")
    expect_match(row$message, sl_unsaid, fixed = TRUE)
    expect_no_match(row$message, sl_said)
    expect_match(row$message, "looks like a misspelling of `[BbG][a-z]+bot`")
    expect_match(row$message, "Write `[BbG][a-z]+bot` if that crawler is meant")
  }
  for (eol in sl_eols) {
    edge <- function(size, head, tail) sl_edge(size, head, tail, eol)
    # 1: line 1 keeps its length when corrected; line 2 grows by a byte, which
    # pushes the rule out.
    bytes <- edge(512000L, "User-agent: Bingbto\nUser-agent: Bingbt\n",
                  "Disallow:/")
    rows <- near(bytes)
    expect_identical(rows$line, 1:2)
    expect_no_match(rows$message[[1L]], sl_unsaid, fixed = TRUE)
    silent(rows[2L, ], bytes, paste0("Bingbt", eol), paste0("bingbot", eol))
    # 2: a byte less brings the rule in.
    bytes <- edge(512001L, "User-agent: Bingbott\n", "Disallow:/blocked")
    silent(near(bytes), bytes, "Bingbott")
    # 5a: the misspelled line itself crosses, with the rule below it.
    for (name in c("bing", "Google")) {
      bytes <- edge(512015L, "User-agent: *\nAllow: /\n", paste0(
        "User-agent: ", name, "----------------bot\nDisallow:/x"
      ))
      silent(near(bytes), bytes, "----------------bot", "bot")
    }
    # 5b: and alone, as the last line.
    bytes <- edge(512001L, "User-agent: *\nDisallow: /x\n",
                  "User-agent: Bingbott")
    silent(near(bytes), bytes, "Bingbott")
  }
  # What the corrections do in the LF files, as the evaluator reads them.
  fixed <- function(size, head, tail, value, name = "bingbot") {
    bytes <- sl_edge(size, head, tail)
    list(bytes, sl_fix(bytes, value, name))
  }
  decide <- function(files, path) {
    vapply(files, sl_decide, "", path = path)
  }
  expect_identical(decide(fixed(
    512000L, "User-agent: Bingbto\nUser-agent: Bingbt\n", "Disallow:/",
    "Bingbt\n", "bingbot\n"
  ), "/"), c("allow", "allow"))
  expect_identical(decide(fixed(
    512001L, "User-agent: Bingbott\n", "Disallow:/blocked", "Bingbott"
  ), "/blocked"), c("allow", "disallow"))
  expect_identical(decide(fixed(
    512001L, "User-agent: *\nDisallow: /x\n", "User-agent: Bingbott",
    "Bingbott"
  ), "/x"), c("disallow", "allow"))
})

test_that("a tied Allow's advice respects each line ending (#244)", {
  # Example 4: the colon that the advice adds would push the last line out.
  for (eol in sl_eols) {
    tied <- function(size) {
      sl_code(sl_edge(size, "User-agent: *\nDisallow: /ab\n", "Allow /ab", eol),
              "disallow_tied_for_some")$message
    }
    expect_match(tied(511999L), "write line [0-9]+ as `Allow: /ab`")
    expect_no_match(tied(512000L), "To open it for all of them")
    expect_length(tied(512000L), 1L)
  }
})

test_that("a correction inside the window is still described (#244)", {
  # On both sides of the byte where the last line goes in or out, by its last
  # byte and, for an empty line, by its first.
  for (eol in sl_eols) {
    for (case in list(c("Bingbott", "Disallow:/blocked"),
                      c("Bingbt", "Disallow:/blocked"),
                      c("Bingbott", "Disallow:/b\n\n"),
                      c("Bingbt", "Disallow:/b\n\n"))) {
      moves <- vapply(511998:512004, function(size) {
        bytes <- sl_edge(size, paste0("User-agent: ", case[[1L]], "\n"),
                         case[[2L]], eol)
        text <- sl_code(bytes, "user_agent_near_miss")$message
        found <- grepl(sl_unsaid, text, fixed = TRUE)
        expect_identical(grepl(sl_said, text), !found)
        expect_identical(
          found, sl_read(sl_fix(bytes, case[[1L]], "bingbot")) != sl_read(bytes)
        )
        found
      }, NA)
      expect_true(any(moves))
      expect_false(all(moves))
    }
  }
  # Yandex's matcher has no window.
  bytes <- sl_edge(512001L, "User-agent: YandexBott\n", "Disallow:/blocked")
  text <- sl_code(bytes, "user_agent_near_miss")$message
  expect_match(text, "It may fetch '/blocked' as written", fixed = TRUE)
})

test_that("a byte-order mark that keeps lines unread says so (#244)", {
  mark <- function(size, head, tail, eol = "\n") {
    sl_edge(size, head, tail, eol, mark = TRUE)
  }
  message <- function(bytes) sl_code(bytes, "byte_order_mark")$message
  same <- "no rule changes|stays allowed everything|nothing is lost"
  one <- "User-agent: bingbot\n"
  for (eol in sl_eols) {
    # 3, for both of Bing's crawlers and for `*`; 6; and 7, a line that Bing's
    # parser refuses.
    for (case in list(
      list(one, "Disallow:/blocked"),
      list("User-agent: adidxbot\n", "Disallow:/blocked"),
      list("User-agent: *\n", "Disallow:/blocked"),
      list("# header\nUser-agent: *\n", "Disallow:/x"),
      list(one, paste0("Disallow:/x#", strrep("a", 65537L)))
    )) {
      bytes <- mark(512003L, case[[1L]], case[[2L]], eol)
      expect_gt(sl_read(bytes[-(1:3)]), sl_read(bytes))
      expect_match(message(bytes), sl_unread, fixed = TRUE)
      expect_no_match(message(bytes), same)
    }
    # The last line stays in at 512,000 bytes and out from 512,004 on.
    says <- vapply(512000:512004, function(size) {
      grepl(sl_unread, message(mark(size, one, "Disallow:/blocked", eol)),
            fixed = TRUE)
    }, NA)
    expect_identical(says, c(FALSE, TRUE, TRUE, TRUE, FALSE))
  }
  expect_match(message(mark(512004L, one, "Disallow:/blocked")),
               "stays allowed everything and no rule changes. Save the file",
               fixed = TRUE)
  bytes <- mark(512003L, one, "Disallow:/blocked")
  expect_identical(sl_decide(bytes, "/blocked"), "allow")
  expect_identical(sl_decide(bytes[-(1:3)], "/blocked"), "disallow")
})

test_that("a cut that can hide a line the mark keeps out says so (#244)", {
  row <- function(file, size) {
    rows <- validate_document_bytes(
      file[seq_len(size)], "s", "network", max_bytes = size,
      body_truncated = TRUE
    )$diagnostics
    rows$message[rows$code == "byte_order_mark"]
  }
  same <- "no rule changes|stays allowed everything"
  cut <- "The body was cut, and lines past the cut were not read."
  for (eol in sl_eols) {
    for (head in c("User-agent: bingbot\n", "User-agent: adidxbot\n",
                   "User-agent: *\n")) {
      # The rule comes in without the mark; the cut hides its last bytes, or
      # only its line break.
      file <- c(sl_edge(512003L, head, "Disallow:/x", eol, mark = TRUE),
                charToRaw(eol))
      expect_gt(sl_read(file[-(1:3)]), sl_read(file))
      for (size in c(512000L, 512003L)) {
        expect_no_match(row(file, size), same)
        expect_match(row(file, size), cut, fixed = TRUE)
      }
      # A line that this cut leaves unfinished ends past the limit either way.
      longer <- c(sl_edge(512004L, head, "Disallow:/x", eol, mark = TRUE),
                  charToRaw(eol))
      expect_identical(sl_read(longer[-(1:3)]), sl_read(longer))
      expect_match(row(longer, 512004L), "no rule changes", fixed = TRUE)
    }
  }
})
