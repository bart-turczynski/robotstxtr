# ROBO-frmysrfv: the AI-reader rules of design/ai-reader-validation-rules.md
# §8, each on a minimal synthetic body with a negative control. Tokens are
# matched ASCII case-insensitively (RFC 9309 section 2.2.1), pinned with
# chatgpt-user, oai-searchbot and claudebot. Edge inputs: a NUL before the
# token, invalid UTF-8 in a User-agent value and a body cut at max_bytes.

ar_diag <- function(body) {
  robots_validate_text(body)$diagnostics
}

ar_rows <- function(body, code) {
  d <- ar_diag(body)
  d[d$code == code, , drop = FALSE]
}

# The body read as cut at its end (body_truncated), as test-cut-skips does.
ar_cut <- function(text) {
  body <- if (is.raw(text)) text else charToRaw(text)
  validate_document_bytes(body, "s", "supplied", max_bytes = length(body),
                          body_truncated = TRUE)$diagnostics
}

# About 530,000 bytes of comment lines, past Google's 512,000-byte window,
# built in one call.
ar_pad <- function() {
  paste0(paste(rep(strrep("#", 99), 5300L), collapse = "\n"), "\n")
}

ar_r1 <- paste0(
  "ChatGPT does not obey a `User-agent: ChatGPT-User` group: its page ",
  "fetches follow only a group naming `OAI-SearchBot`. To restrict them, ",
  "name `OAI-SearchBot` in this group; its rules then also apply to ",
  "OAI-SearchBot's search crawling, so with `Disallow: /` the site drops ",
  "out of ChatGPT search."
)
ar_r1_observed <- paste(ar_r1, paste0(
  "The same holds the other way: whatever a group naming `OAI-SearchBot` ",
  "disallows, ChatGPT's page fetches are refused too, so robots.txt cannot ",
  "give the two different rules."
))
ar_r2 <- paste0(
  "`User-agent: *` does not stop ChatGPT's page fetches (ChatGPT-User): ",
  "they follow only a group naming `OAI-SearchBot`, and this file has none."
)
ar_r2_inferred <- paste0(
  " This is inferred for this file: ChatGPT-User was probed beside groups ",
  "naming `ChatGPT-User`, `GPTBot`, `ChatGPT`, `OpenAI`, `OAI` and `*`, ",
  "not beside a group naming another crawler."
)

test_that("R1: a ChatGPT-User group without OAI-SearchBot is a warning", {
  r <- ar_rows("User-agent: ChatGPT-User\nDisallow: /\n",
               "named_group_not_obeyed")
  expect_identical(r$line, 1L)
  expect_identical(r$severity, "warning")
  expect_identical(r$directive, "user-agent")
  expect_identical(r$message, ar_r1_observed)
  # The negative control: the OAI-SearchBot group ChatGPT-User obeys.
  expect_identical(
    nrow(ar_rows("User-agent: OAI-SearchBot\nDisallow: /\n",
                 "named_group_not_obeyed")), 0L
  )
  # One group naming both (C3, C11) is consistent.
  expect_identical(nrow(ar_rows(
    "User-agent: OAI-SearchBot\nUser-agent: ChatGPT-User\nDisallow: /p\n",
    "named_group_not_obeyed"
  )), 0L)
  # No Disallow condition (O4): an Allow-only group fires too (C9).
  expect_identical(
    ar_rows("User-agent: ChatGPT-User\nAllow: /\n",
            "named_group_not_obeyed")$line, 1L
  )
})

test_that("R1: tokens match case-insensitively", {
  expect_identical(
    ar_rows("User-agent: chatgpt-user\nDisallow: /\n",
            "named_group_not_obeyed")$line, 1L
  )
  expect_identical(nrow(ar_rows(
    "User-agent: chatgpt-user\nUser-agent: oai-searchbot\nDisallow: /\n",
    "named_group_not_obeyed"
  )), 0L)
})

test_that("R1: one row per file, on the first group's first line, counted", {
  body <- paste0(
    "User-agent: Foo\nUser-agent: ChatGPT-User\nUser-agent: CHATGPT-USER\n",
    "Disallow: /a\n\nUser-agent: ChatGPT-User\nDisallow: /b\n"
  )
  r <- ar_rows(body, "named_group_not_obeyed")
  expect_identical(r$line, 2L)
  expect_identical(r$message, paste0(
    ar_r1_observed, " This holds for 1 other group of this file that names ",
    "`ChatGPT-User` and not `OAI-SearchBot`."
  ))
  body <- paste0(body, "\nUser-agent: chatgpt-user\nDisallow: /c\n")
  r <- ar_rows(body, "named_group_not_obeyed")
  expect_identical(r$line, 2L)
  expect_identical(r$message, paste0(
    ar_r1_observed, " This holds for 2 other groups of this file that name ",
    "`ChatGPT-User` and not `OAI-SearchBot`."
  ))
  # A group naming OAI-SearchBot too is not counted.
  body <- paste0(body, "\nUser-agent: ChatGPT-User\n",
                 "User-agent: OAI-SearchBot\nDisallow: /d\n")
  r <- ar_rows(body, "named_group_not_obeyed")
  expect_identical(r$message, paste0(
    ar_r1_observed, " This holds for 2 other groups of this file that name ",
    "`ChatGPT-User` and not `OAI-SearchBot`."
  ))
})

test_that("R1: beside an OAI-SearchBot group the last sentence is observed", {
  # C2 (rl133, AGEN-ypakknxh, 2026-12-07): the ChatGPT-User group's Allow
  # does not lift the OAI-SearchBot group's Disallow (ROBO-ljqhrlgx).
  body <- paste0("User-agent: OAI-SearchBot\nDisallow: /p\n\n",
                 "User-agent: ChatGPT-User\nAllow: /p\n")
  r <- ar_rows(body, "named_group_not_obeyed")
  expect_identical(r$line, 4L)
  expect_identical(r$message, ar_r1_observed)
})

test_that("R1: edge inputs", {
  # A NUL before the token: Google's parser reads an empty value.
  nul_before <- c(charToRaw("User-agent: "), as.raw(0L),
                  charToRaw("ChatGPT-User\nDisallow: /\n"))
  expect_false("named_group_not_obeyed" %in% ar_diag(nul_before)$code)
  # A NUL after it leaves the token, and the row names Google's reading.
  nul_after <- c(charToRaw("User-agent: ChatGPT-User"), as.raw(0L),
                 charToRaw("x\nDisallow: /\n"))
  r <- ar_rows(nul_after, "named_group_not_obeyed")
  expect_identical(r$line, 1L)
  expect_match(r$message, "Google's reading, which ends each line at its ",
               fixed = TRUE)
  # Invalid UTF-8 after the token: Google's matcher still reads it.
  bad <- c(charToRaw("User-agent: ChatGPT-User"), as.raw(0xff),
           charToRaw("\nDisallow: /\n"))
  r <- ar_rows(bad, "named_group_not_obeyed")
  expect_identical(r$line, 1L)
  expect_true(validUTF8(r$message))
  # A cut body: a line past the cut could name OAI-SearchBot.
  expect_false("named_group_not_obeyed" %in%
                 ar_cut("User-agent: ChatGPT-User\nDisallow: /\n")$code)
})

test_that("R2: `*` restricting with no OAI-SearchBot group", {
  r <- ar_rows("User-agent: *\nDisallow: /\n", "wildcard_group_not_obeyed")
  expect_identical(r$line, 1L)
  expect_identical(r$severity, "warning")
  expect_identical(r$directive, "user-agent")
  expect_identical(r$message, ar_r2)
  # Some paths only: info.
  r <- ar_rows("User-agent: *\nDisallow: /private\n",
               "wildcard_group_not_obeyed")
  expect_identical(r$severity, "info")
  expect_identical(r$message, ar_r2)
  # `/*` is `/`.
  expect_identical(ar_rows("User-agent: *\nDisallow: /*\n",
                           "wildcard_group_not_obeyed")$severity, "warning")
  # Negative controls: a group naming OAI-SearchBot, an empty Disallow, an
  # Allow only.
  for (body in c(
    "User-agent: *\nDisallow: /\n\nUser-agent: OAI-SearchBot\nDisallow: /x\n",
    "User-agent: *\nDisallow:\n",
    "User-agent: *\nAllow: /x\n"
  )) {
    expect_false("wildcard_group_not_obeyed" %in% ar_diag(body)$code,
                 label = body)
  }
})

test_that("R2: OAI-SearchBot is matched case-insensitively", {
  body <- "User-agent: *\nDisallow: /\n\nUser-agent: oai-searchbot\nAllow: /\n"
  expect_false("wildcard_group_not_obeyed" %in% ar_diag(body)$code)
})

test_that("R2: anchored on the `*` line of the first restricting group", {
  body <- paste0("User-agent: *\nAllow: /a\n\nUser-agent: Foo\n",
                 "User-agent: *\nDisallow: /b\n")
  r <- ar_rows(body, "wildcard_group_not_obeyed")
  expect_identical(r$line, 5L)
})

test_that("R2: beside a group naming another crawler the row is inferred", {
  r <- ar_rows("User-agent: *\nDisallow: /x\n\nUser-agent: Foo\nAllow: /\n",
               "wildcard_group_not_obeyed")
  expect_identical(r$message, paste0(ar_r2, ar_r2_inferred))
  # ChatGPT-User and GPTBot were probed (C10, note N8).
  r <- ar_rows(paste0("User-agent: *\nDisallow: /x\n\n",
                      "User-agent: GPTBot\nUser-agent: chatgpt-user\n",
                      "Allow: /\n"),
               "wildcard_group_not_obeyed")
  expect_identical(r$message, ar_r2)
  # So were ChatGPT, OpenAI and OAI (AGEN-hpjulvuu, ROBO-ljqhrlgx), as the
  # chatgpt reader reads them; another crawler beside them still is not.
  roots <- paste0("User-agent: *\nDisallow: /x\n\n",
                  "User-agent: OpenAI\nUser-agent: ChatGPT\n",
                  "User-agent: oai\nAllow: /\n")
  r <- ar_rows(roots, "wildcard_group_not_obeyed")
  expect_identical(r$message, ar_r2)
  r <- ar_rows(paste0(roots, "\nUser-agent: Googlebot\nAllow: /\n"),
               "wildcard_group_not_obeyed")
  expect_identical(r$message, paste0(ar_r2, ar_r2_inferred))
})

test_that("R2: edge inputs", {
  nul_before <- c(charToRaw("User-agent: *\nDisallow: /\n\nUser-agent: "),
                  as.raw(0L), charToRaw("OAI-SearchBot\nAllow: /\n"))
  # The NUL hides the token: Google's reading has no OAI-SearchBot group.
  expect_true("wildcard_group_not_obeyed" %in% ar_diag(nul_before)$code)
  bad <- c(charToRaw("User-agent: *\nDisallow: /\n\nUser-agent: OAI-SearchBot"),
           as.raw(0xe9), charToRaw("\nAllow: /\n"))
  expect_false("wildcard_group_not_obeyed" %in% ar_diag(bad)$code)
  expect_false("wildcard_group_not_obeyed" %in%
                 ar_cut("User-agent: *\nDisallow: /\n")$code)
})

test_that("R1, R2, R6: a User-agent line past 512,000 bytes is not counted", {
  pad <- ar_pad()
  lead <- paste0("User-agent: ChatGPT-User\nDisallow: /p\n\n",
                 "User-agent: *\nDisallow: /\n\n")
  body <- paste0(lead, pad, "User-agent: OAI-SearchBot\nAllow: /\n")
  expect_gt(nchar(body, "bytes"), 512000L)
  d <- ar_diag(body)
  r <- d[d$code == "wildcard_group_not_obeyed", , drop = FALSE]
  expect_identical(r$line, 4L)
  expect_identical(r$severity, "warning")
  expect_identical(r$message, ar_r2)
  # Google reads no OAI-SearchBot group, so R1's last sentence is observed.
  r <- d[d$code == "named_group_not_obeyed", , drop = FALSE]
  expect_identical(r$line, 1L)
  expect_identical(r$message, ar_r1_observed)
  # R6 lists OAI-SearchBot as left out.
  r <- d[d$code == "agent_family_partial", , drop = FALSE]
  expect_match(r$message, paste0(
    "This file names `ChatGPT-User` and not `GPTBot` or `OAI-SearchBot`, the ",
    "other robots.txt tokens of OpenAI."
  ), fixed = TRUE)
  # The control: the same line inside the window.
  d <- ar_diag(paste0(lead, "User-agent: OAI-SearchBot\nAllow: /\n", pad))
  expect_false("wildcard_group_not_obeyed" %in% d$code)
  # A `*` line past the window is no `*` group either.
  d <- ar_diag(paste0("User-agent: GPTBot\nAllow: /\n\n", pad,
                      "User-agent: *\nDisallow: /\n"))
  expect_false("wildcard_group_not_obeyed" %in% d$code)
})

ar_rl53 <- paste0("User-agent: ClaudeBot/1.0\nDisallow: /t/\nDisallow: /dc/\n",
                  "\nUser-agent: *\nDisallow: /dc/\n")

ar_claude_base <- paste0(
  "Only Google's parser shortens the value, and Google's crawlers do not go ",
  "by it, so nothing changes for them. ClaudeBot compares the whole value, ",
  "so this line does not give it this group: its crawl did not take a ",
  "`ClaudeBot/1.0` group as its own and followed `User-agent: *` (observed ",
  "2026-11-22), and RFC 9309's product token holds only letters, '_' and ",
  "'-' (section 2.2.1)."
)

test_that("R4: a versioned ClaudeBot value warns where ClaudeBot gains", {
  r <- ar_rows(ar_rl53, "user_agent_cut")
  expect_identical(r$line, 1L)
  expect_identical(r$severity, "warning")
  expect_true(endsWith(r$message, paste0(
    ar_claude_base, " ClaudeBot gets the `User-agent: *` group instead, ",
    "which allows '/t/' that this group disallows."
  )))
  # The negative control: ClaudeBot written as its token.
  expect_false("user_agent_cut" %in%
                 ar_diag(sub("ClaudeBot/1.0", "ClaudeBot", ar_rl53,
                             fixed = TRUE))$code)
  # No other group: ClaudeBot gets no rules.
  r <- ar_rows("User-agent: ClaudeBot/1.0\nDisallow: /t\n", "user_agent_cut")
  expect_identical(r$severity, "warning")
  expect_match(r$message, paste0(
    "ClaudeBot gets no rules instead, as no group names it and the file has ",
    "no `User-agent: *` group, which allows '/t' that this group disallows."
  ), fixed = TRUE)
})

test_that("R4: lower case and other versions are read the same way", {
  for (value in c("claudebot/1.0", "ClaudeBot/2", "CLAUDEBOT/v3.1")) {
    r <- ar_rows(sub("ClaudeBot/1.0", value, ar_rl53, fixed = TRUE),
                 "user_agent_cut")
    expect_identical(r$severity, "warning", label = value)
    expect_match(r$message, "ClaudeBot compares the whole value",
                 fixed = TRUE, label = value)
  }
})

ar_claude_shared <- paste0(
  "Only Google's parser shortens the value, and Google's crawlers do not go ",
  "by it, so nothing changes for them. ClaudeBot compares the whole value, ",
  "so this line does not name it: its crawl did not take a `ClaudeBot/1.0` ",
  "group as its own and followed `User-agent: *` (observed 2026-11-22), and ",
  "RFC 9309's product token holds only letters, '_' and '-' (section 2.2.1)."
)

test_that("R4: a versioned value warns with no more access too", {
  # The owner's decision of 2026-12-02: a warning whichever way the access
  # moves; the sentence claims more access only where it finds a path.
  # Stacked with `ClaudeBot`: the group still reaches ClaudeBot, through
  # that line, and the row says so.
  r <- ar_rows(paste0("User-agent: ClaudeBot/1.0\nUser-agent: ClaudeBot\n",
                      "Disallow: /t\n"), "user_agent_cut")
  expect_identical(r$severity, "warning")
  expect_true(endsWith(r$message, paste0(
    ar_claude_shared, " ClaudeBot still gets this group, through line 2, ",
    "which names `ClaudeBot`; its access is the same as if this line named it."
  )))
  # Stacked with `*` and no group naming ClaudeBot: the same.
  r <- ar_rows("User-agent: ClaudeBot/1.0\nUser-agent: *\nDisallow: /t\n",
               "user_agent_cut")
  expect_identical(r$severity, "warning")
  expect_true(endsWith(r$message, paste0(
    ar_claude_shared, " ClaudeBot still gets this group, through its ",
    "`User-agent: *` line; its access is the same as if this line named it."
  )))
  # Stacked with `ClaudeBot` beside another `ClaudeBot` group: merged.
  r <- ar_rows(paste0("User-agent: ClaudeBot/1.0\nUser-agent: ClaudeBot\n",
                      "Disallow: /t\n\nUser-agent: ClaudeBot\nAllow: /t\n"),
               "user_agent_cut")
  expect_identical(r$severity, "warning")
  expect_true(endsWith(r$message, paste0(
    ar_claude_shared, " ClaudeBot still gets this group, through line 2, ",
    "which names `ClaudeBot`, merged with the other groups naming ",
    "`ClaudeBot`; together they allow '/t' that this group disallows."
  )))
  # `*` disallows everything the group does: less access, no path named.
  r <- ar_rows(paste0("User-agent: ClaudeBot/1.0\nDisallow: /t/\n\n",
                      "User-agent: *\nDisallow: /\n"), "user_agent_cut")
  expect_identical(r$severity, "warning")
  expect_true(endsWith(r$message, paste0(
    ar_claude_base, " ClaudeBot gets the `User-agent: *` group instead; no ",
    "path this group disallows was found open to it there."
  )))
  # A group that disallows nothing.
  r <- ar_rows("User-agent: ClaudeBot/1.0\nAllow: /\n", "user_agent_cut")
  expect_identical(r$severity, "warning")
  expect_true(endsWith(r$message, "this group disallows nothing."))
  r <- ar_rows(paste0("User-agent: ClaudeBot/1.0\nAllow: /\n\n",
                      "User-agent: *\nDisallow: /\n"), "user_agent_cut")
  expect_identical(r$severity, "warning")
  expect_true(endsWith(r$message, paste0(
    ar_claude_base, " ClaudeBot gets the `User-agent: *` group instead; this ",
    "group disallows nothing."
  )))
})

test_that("R4: a `ClaudeBot` line past Google's 512,000 bytes is not counted", {
  body <- paste0("User-agent: ClaudeBot/1.0\nDisallow: /t\n\n", ar_pad(),
                 "User-agent: ClaudeBot\nDisallow: /\n")
  r <- ar_rows(body, "user_agent_cut")
  expect_identical(r$line, 1L)
  expect_identical(r$severity, "warning")
  expect_true(endsWith(r$message, paste0(
    ar_claude_base, " ClaudeBot gets no rules instead, as no group in the ",
    "first 512,000 bytes, all Google reads, names it or is `User-agent: *`, ",
    "which allows '/t' that this group disallows."
  )))
})

ar_unknown <- paste0(
  "how the named crawler's own parser reads it is unknown. RFC 9309's ",
  "product token holds only letters, '_' and '-' (section 2.2.1), so a ",
  "reader that holds to it ignores this line, as the package's `rfc9309` ",
  "reader does."
)

test_that("R4: a crawler with no evidence stays info and cites RFC 9309", {
  r <- ar_rows("User-agent: Foo/1.0\nDisallow: /t\n", "user_agent_cut")
  expect_identical(r$severity, "info")
  expect_true(endsWith(r$message, ar_unknown))
  # A ClaudeBot value that is no version suffix keeps that wording.
  for (value in c("ClaudeBot 1.0", "ClaudeBot/1.0x", "ClaudeBot*")) {
    r <- ar_rows(paste0("User-agent: ", value, "\nDisallow: /t\n"),
                 "user_agent_cut")
    expect_identical(r$severity, "info", label = value)
    expect_true(endsWith(r$message, ar_unknown), label = value)
  }
  # A Google token keeps its own effect sentence, without RFC 9309's.
  r <- ar_rows("User-agent: Googlebot/2.1\nDisallow: /t\n", "user_agent_cut")
  expect_no_match(r$message, "RFC 9309", fixed = TRUE)
})

ar_unknown_bare <- "how the named crawler's own parser reads it is unknown."

test_that("R4: RFC 9309's sentence is given once per file, with a count", {
  body <- paste0("User-agent: Googlebot/2.1\nDisallow: /g\n\n",
                 "User-agent: Foo/1.0\nUser-agent: Bar 2\nDisallow: /t\n\n",
                 "User-agent: Baz/3\nDisallow: /u\n")
  r <- ar_rows(body, "user_agent_cut")
  expect_identical(r$line, c(1L, 4L, 5L, 8L))
  rfc <- grepl("RFC 9309", r$message, fixed = TRUE)
  expect_identical(rfc, c(FALSE, TRUE, FALSE, FALSE))
  expect_true(endsWith(r$message[[2L]], paste0(
    "how the named crawler's own parser reads it is unknown. RFC 9309's ",
    "product token holds only letters, '_' and '-' (section 2.2.1), so a ",
    "reader that holds to it ignores this line, as the package's `rfc9309` ",
    "reader does, and 2 other cut User-agent lines of this file."
  )))
  expect_true(all(endsWith(r$message[3:4], ar_unknown_bare)))
  # Two such lines: the singular.
  r <- ar_rows("User-agent: Foo/1.0\nUser-agent: Bar 2\nDisallow: /t\n",
               "user_agent_cut")
  expect_true(endsWith(r$message[[1L]], paste0(
    "reader does, and 1 other cut User-agent line of this file."
  )))
  # The ClaudeBot sentence stays on its own row; it takes no RFC count.
  r <- ar_rows(paste0("User-agent: Foo/1.0\nDisallow: /t\n\n", ar_rl53),
               "user_agent_cut")
  expect_true(endsWith(r$message[[1L]], ar_unknown))
  expect_match(r$message[[2L]], "ClaudeBot compares the whole value",
               fixed = TRUE)
})

test_that("R4: edge inputs", {
  nul_before <- c(charToRaw("User-agent: "), as.raw(0L),
                  charToRaw("ClaudeBot/1.0\nDisallow: /t\n"))
  expect_false("user_agent_cut" %in% ar_diag(nul_before)$code)
  # Invalid UTF-8 after the version: no version suffix, so no ClaudeBot
  # sentence.
  bad <- c(charToRaw("User-agent: ClaudeBot/1.0"), as.raw(0xff),
           charToRaw("\nDisallow: /t\n"))
  r <- ar_rows(bad, "user_agent_cut")
  expect_identical(r$severity, "info")
  expect_no_match(r$message, "ClaudeBot compares", fixed = TRUE)
  # A cut body: the reading is stated, the access is not; still a warning.
  r <- ar_cut(ar_rl53)
  r <- r[r$code == "user_agent_cut", , drop = FALSE]
  expect_identical(r$severity, "warning")
  expect_true(endsWith(r$message, paste0(
    ar_claude_base, " The body was cut at max_bytes, so which group ClaudeBot ",
    "gets instead is not stated."
  )))
  # Stacked with `ClaudeBot` on a cut body: the line does not name it.
  r <- ar_cut(paste0("User-agent: ClaudeBot/1.0\nUser-agent: ClaudeBot\n",
                     "Disallow: /t\n"))
  r <- r[r$code == "user_agent_cut", , drop = FALSE]
  expect_identical(r$severity, "warning")
  expect_true(endsWith(r$message, paste0(
    ar_claude_shared, " The body was cut at max_bytes, so which group ",
    "ClaudeBot gets is not stated."
  )))
})

test_that("R4: the matcher reads are two batches however many groups", {
  calls <- new.env(parent = emptyenv())
  calls$n <- 0L
  real <- wildcard_witness_decide
  local_mocked_bindings(
    wildcard_witness_decide = function(...) {
      calls$n <- calls$n + 1L
      real(...)
    }
  )
  body <- function(k) {
    paste0(paste0("User-agent: ClaudeBot/1.0\nDisallow: /t", seq_len(k),
                  "/\n", collapse = "\n"), "\nUser-agent: *\nDisallow: /x\n")
  }
  groups <- validation_groups(as.data.frame(
    robotstxtr_validation_parse_(charToRaw(body(3L))),
    stringsAsFactors = FALSE
  ))
  small <- claudebot_versioned_rows(groups)
  expect_identical(calls$n, 2L)
  expect_identical(small$warn, rep(TRUE, 3L))
  calls$n <- 0L
  groups <- validation_groups(as.data.frame(
    robotstxtr_validation_parse_(charToRaw(body(500L))),
    stringsAsFactors = FALSE
  ))
  large <- claudebot_versioned_rows(groups)
  expect_identical(calls$n, 2L)
  expect_identical(nrow(large), 500L)
})

test_that("R6: a vendor's tokens named in part", {
  r <- ar_rows("User-agent: GPTBot\nDisallow: /\n", "agent_family_partial")
  expect_identical(r$line, 1L)
  expect_identical(r$severity, "info")
  expect_identical(r$message, paste0(
    "This file names `GPTBot` and not `OAI-SearchBot` or `ChatGPT-User`, the ",
    "other robots.txt tokens of OpenAI. What the evidence records for each ",
    "one left out: `OAI-SearchBot` (search): untested; `ChatGPT-User` ",
    "(user-triggered): obeys only a group naming `OAI-SearchBot`, never its ",
    "own or `*` (observed)."
  ))
  # The negative control: every OpenAI token named.
  expect_false("agent_family_partial" %in% ar_diag(paste0(
    "User-agent: GPTBot\nUser-agent: OAI-SearchBot\nUser-agent: ChatGPT-User\n",
    "Disallow: /\n"
  ))$code)
  # Google's control token is a sibling of Googlebot.
  r <- ar_rows("User-agent: Googlebot\nDisallow: /x\n", "agent_family_partial")
  expect_identical(r$message, paste0(
    "This file names `Googlebot` and not `Google-Extended`, the other ",
    "robots.txt token of Google. What the evidence records for each one ",
    "left out: `Google-Extended` (control): is a control token with no ",
    "crawler of its own (documented by Google); Gemini's user fetcher, ",
    "GoogleAgent-URLContext, obeys a `Google-Extended` group, else `*` ",
    "(inferred from cases observed 2026-11-20, 2026-12-08 and 2026-12-09)."
  ))
  expect_false("agent_family_partial" %in% ar_diag(paste0(
    "User-agent: Googlebot\nDisallow: /x\n\n",
    "User-agent: Google-Extended\nDisallow: /\n"
  ))$code)
  # A crawler of no listed vendor draws none.
  expect_false("agent_family_partial" %in%
                 ar_diag("User-agent: Foo\nDisallow: /\n")$code)
})

test_that("R6: one row per vendor, on its first line, case-insensitive", {
  body <- paste0("User-agent: Foo\nDisallow: /a\n\nUser-agent: claudebot\n",
                 "Disallow: /\n\nUser-agent: Claude-SearchBot\n",
                 "User-agent: gptbot\nDisallow: /\n")
  r <- ar_rows(body, "agent_family_partial")
  expect_identical(r$line, c(4L, 8L))
  expect_match(r$message[[1L]], paste0(
    "This file names `ClaudeBot` and `Claude-SearchBot` and not ",
    "`Claude-User`, the other robots.txt token of Anthropic."
  ), fixed = TRUE)
  expect_match(r$message[[1L]], "`Claude-User` (user-triggered): obeys its ",
               fixed = TRUE)
})

test_that("R6: the token table is data", {
  tokens <- ai_reader_tokens()
  expect_named(tokens, c("vendor", "token", "role", "behavior"))
  expect_false(anyDuplicated(ascii_lower(tokens$token)) > 0L)
  # A row added with no recorded behavior is listed as untested.
  local_mocked_bindings(ai_reader_tokens = function() {
    rbind(tokens, data.frame(vendor = "OpenAI", token = "Example-Agent",
                             role = "search", behavior = NA_character_))
  })
  r <- ar_rows(paste0("User-agent: GPTBot\nUser-agent: OAI-SearchBot\n",
                      "User-agent: ChatGPT-User\nDisallow: /\n"),
               "agent_family_partial")
  expect_match(r$message, "`Example-Agent` (search): untested.",
               fixed = TRUE)
})

test_that("R6: edge inputs", {
  nul_before <- c(charToRaw("User-agent: "), as.raw(0L),
                  charToRaw("GPTBot\nDisallow: /\n"))
  expect_false("agent_family_partial" %in% ar_diag(nul_before)$code)
  bad <- c(charToRaw("User-agent: GPTBot"), as.raw(0xff),
           charToRaw("\nDisallow: /\n"))
  r <- ar_rows(bad, "agent_family_partial")
  expect_identical(r$line, 1L)
  expect_true(validUTF8(r$message))
  expect_false("agent_family_partial" %in%
                 ar_cut("User-agent: GPTBot\nDisallow: /\n")$code)
})

ar_claude_star <- paste0(
  " Claude-User, Anthropic's fetcher, gets this rule through `User-agent: *` ",
  "and strips a trailing '/' from a path before matching (observed ",
  "2026-11-26): it checks '/private/' as '/private', which the Disallow on ",
  "line 2 does not match, so Claude-User may fetch '/private/'."
)

test_that("R8: a trailing `/` through `*` is an info sentence", {
  r <- ar_rows("User-agent: *\nDisallow: /private/\n", "rule_slash_split")
  expect_identical(r$severity, "info")
  expect_true(endsWith(r$message, ar_claude_star))
  # The negative control: a group Claude-User does not read.
  r <- ar_rows("User-agent: Foo\nDisallow: /private/\n", "rule_slash_split")
  expect_identical(r$severity, "info")
  expect_no_match(r$message, "Claude-User", fixed = TRUE)
  # A group naming Claude-User takes it away from `*`.
  r <- ar_rows(paste0("User-agent: *\nDisallow: /private/\n\n",
                      "User-agent: Claude-User\nDisallow: /x\n"),
               "rule_slash_split")
  expect_no_match(r$message, "Claude-User", fixed = TRUE)
})

test_that("R8: a trailing `/` in a group naming Claude-User is a warning", {
  for (token in c("Claude-User", "claude-user")) {
    r <- ar_rows(sprintf("User-agent: %s\nDisallow: /private/\n", token),
                 "rule_slash_split")
    expect_identical(r$severity, "warning", label = token)
    expect_true(endsWith(r$message, paste0(
      " This group names Claude-User, Anthropic's fetcher, which strips a ",
      "trailing '/' from a path before matching (observed 2026-11-26): it ",
      "checks '/private/' as '/private', which the Disallow on line 2 does ",
      "not match, so Claude-User may fetch '/private/'."
    )), label = token)
  }
})

test_that("R8: once per file, on the first line, with a count", {
  body <- paste0("User-agent: *\nDisallow: /private/\nDisallow: /b/\n\n",
                 "User-agent: Foo\nUser-agent: *\nDisallow: /c/\n")
  r <- ar_rows(body, "rule_slash_split")
  claude <- grepl("Claude-User", r$message, fixed = TRUE)
  expect_identical(sum(claude), 1L)
  expect_identical(r$line[claude], 1L)
  expect_true(endsWith(r$message[claude], paste0(
    ar_claude_star, " It reads 2 other Disallow lines of this file the same ",
    "way."
  )))
  r <- ar_rows("User-agent: *\nDisallow: /private/\nDisallow: /b/\n",
               "rule_slash_split")
  expect_true(endsWith(r$message, paste0(
    ar_claude_star, " It reads 1 other Disallow line of this file the same ",
    "way."
  )))
})

test_that("R8: edge inputs", {
  # A NUL before the token: the group names no crawler on Google's reading.
  nul_before <- c(charToRaw("User-agent: "), as.raw(0L),
                  charToRaw("Claude-User\nDisallow: /private/\n"))
  expect_false("rule_slash_split" %in% ar_diag(nul_before)$code)
  # Invalid UTF-8 after the token: Google still reads Claude-User, but
  # Claude-User reads a body that is not valid UTF-8 decoded, so the row
  # makes no Claude-User statement and stays info (ROBO-gjhhpmaf).
  bad <- c(charToRaw("User-agent: Claude-User"), as.raw(0xff),
           charToRaw("\nDisallow: /private/\n"))
  r <- ar_rows(bad, "rule_slash_split")
  expect_identical(r$severity, "info")
  expect_false(grepl("Anthropic's fetcher", r$message, fixed = TRUE))
  expect_true(validUTF8(r$message))
  # A cut body: rule_slash_split is not run.
  expect_false("rule_slash_split" %in%
                 ar_cut("User-agent: Claude-User\nDisallow: /private/\n")$code)
})

test_that("the group checks stay linear in crawlers and groups", {
  skip_on_cran()
  shape <- function(n) {
    k <- seq_len(n)
    paste0(
      paste0("User-agent: ChatGPT-User\nUser-agent: Bot", k,
             "\nDisallow: /a", k, "\n", collapse = "\n"),
      "\nUser-agent: *\nDisallow: /x\n\nUser-agent: GPTBot\nAllow: /\n"
    )
  }
  groups_of <- function(body) {
    validation_groups(as.data.frame(
      robotstxtr_validation_parse_(charToRaw(body)), stringsAsFactors = FALSE
    ))
  }
  found <- ai_reader_group_diagnostics(groups_of(shape(2000L)))
  # One row per file, however many groups (no flood).
  r1 <- found[found$code == "named_group_not_obeyed", , drop = FALSE]
  expect_identical(nrow(r1), 1L)
  expect_match(r1$message, "This holds for 1999 other groups of this file",
               fixed = TRUE)
  skip_timing_tier()
  small <- groups_of(shape(20000L))
  large <- groups_of(shape(160000L))
  # One call on the small input took 0.006 s on a quiet machine, under the
  # guard's floor, so each timed run makes five calls; the ratio is unchanged.
  five <- function(groups) {
    function() for (i in 1:5) ai_reader_group_diagnostics(groups)
  }
  expect_linear_time(five(small), five(large),
                     "ai_reader_group_diagnostics", floor = 0.005)
})

test_that("R2: a Disallow tied by an identical `*` Allow restricts nothing", {
  codes <- function(body) robots_validate_text(body)$diagnostics$code
  tied <- "User-agent: *\nAllow: /\nDisallow: /\n"
  expect_false("wildcard_group_not_obeyed" %in% codes(tied))
  d <- robots_validate_text(
    "User-agent: *\nAllow: /\nDisallow: /\nDisallow: /p\n"
  )$diagnostics
  d <- d[d$code == "wildcard_group_not_obeyed", , drop = FALSE]
  expect_identical(nrow(d), 1L)
  expect_identical(d$severity, "info")
  expect_identical(d$line, 1L)
})

test_that("rule_slash_split claims nothing false about Claude-User", {
  messages <- function(text) {
    ar_rows(text, "rule_slash_split")$message
  }
  except <- "every crawler the group names except Claude-User: 'Foo'."
  opens <- "so this Allow does not open '/a/' for it."
  agents <- "User-agent: Claude-User\nUser-agent: Foo\n"

  allow <- messages(paste0(agents, "Disallow: /a\nAllow: /a/\n"))
  expect_match(allow, except, fixed = TRUE)
  expect_match(allow, opens, fixed = TRUE)

  block <- messages(paste0(agents, "Disallow: /a/\n"))
  expect_match(block, except, fixed = TRUE)

  star <- messages("User-agent: *\nDisallow: /a\nAllow: /a/\n")
  expect_no_match(star, "Claude-User", fixed = TRUE)

  spellings <- "User-agent: Claude-User\nUser-agent: Claude-User/1.0\n"
  for (rules in c("Disallow: /a\nAllow: /a/\n", "Disallow: /a/\n")) {
    expect_no_match(messages(paste0(spellings, rules)),
                    "every crawler the group names", fixed = TRUE)
  }

  other <- messages(paste0(
    "User-agent: Bar\nUser-agent: Foo\nDisallow: /a\nAllow: /a/\n"
  ))
  expect_match(other, "the group names: 'Bar' and 'Foo'.", fixed = TRUE)
  expect_no_match(other, "Claude-User", fixed = TRUE)
})
