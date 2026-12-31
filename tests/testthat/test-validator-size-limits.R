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
               "Google reads the first 512,000 bytes only, up to line 5122;",
               fixed = TRUE)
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
               "Google reads the first 512,000 bytes only, up to line 3;",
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

test_that("lines_fit_size_limits() counts every line and its end (#226)", {
  limit <- min(engine_reader_table_v1()$body_limit_bytes, na.rm = TRUE)
  expect_true(lines_fit_size_limits(limit - 7L, "abc"))
  expect_false(lines_fit_size_limits(limit - 6L, "abc"))
  expect_true(lines_fit_size_limits(limit - 12L, c("abc", "abc")))
  expect_false(lines_fit_size_limits(limit - 11L, c("abc", "abc")))
})

test_that("canonical message: file_over_size_limit", {
  body <- sl_body(520000L, "User-agent: *\nDisallow: /b\n", "Disallow: /a\n")
  expect_snapshot(sl_limit(sl_rows(body))$message)
})
