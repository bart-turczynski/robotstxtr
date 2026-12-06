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
ar_r1_inferred <- paste(ar_r1, paste0(
  "The same holds the other way, inferred here, as no probe covered a ",
  "separate `OAI-SearchBot` group beside a `ChatGPT-User` group: whatever a ",
  "group naming `OAI-SearchBot` disallows, ChatGPT's page fetches are ",
  "refused too, so robots.txt cannot give the two different rules."
))
ar_r2 <- paste0(
  "`User-agent: *` does not stop ChatGPT's page fetches (ChatGPT-User): ",
  "they follow only a group naming `OAI-SearchBot`, and this file has none."
)
ar_r2_inferred <- paste0(
  " This is inferred for this file: ChatGPT-User was probed beside groups ",
  "naming `ChatGPT-User`, `GPTBot` and `*`, not beside a group naming ",
  "another crawler."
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

test_that("R1: one row per group, on its first ChatGPT-User line", {
  body <- paste0(
    "User-agent: Foo\nUser-agent: ChatGPT-User\nUser-agent: CHATGPT-USER\n",
    "Disallow: /a\n\nUser-agent: ChatGPT-User\nDisallow: /b\n"
  )
  expect_identical(ar_rows(body, "named_group_not_obeyed")$line, c(2L, 6L))
})

test_that("R1: beside an OAI-SearchBot group the last sentence is inferred", {
  # C2 (note N8): no probe covered this shape.
  body <- paste0("User-agent: OAI-SearchBot\nDisallow: /p\n\n",
                 "User-agent: ChatGPT-User\nAllow: /p\n")
  r <- ar_rows(body, "named_group_not_obeyed")
  expect_identical(r$line, 4L)
  expect_identical(r$message, ar_r1_inferred)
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

test_that("R4: no more access stays info", {
  # Stacked with `ClaudeBot`: the group still reaches ClaudeBot.
  r <- ar_rows(paste0("User-agent: ClaudeBot/1.0\nUser-agent: ClaudeBot\n",
                      "Disallow: /t\n"), "user_agent_cut")
  expect_identical(r$severity, "info")
  expect_true(endsWith(r$message, paste0(
    ar_claude_base, " ClaudeBot gets the group naming `ClaudeBot` at line 2 ",
    "instead; no path this group disallows was found open to it there."
  )))
  # `*` disallows everything the group does.
  r <- ar_rows(paste0("User-agent: ClaudeBot/1.0\nDisallow: /t/\n\n",
                      "User-agent: *\nDisallow: /\n"), "user_agent_cut")
  expect_identical(r$severity, "info")
  # A group that disallows nothing.
  r <- ar_rows("User-agent: ClaudeBot/1.0\nAllow: /\n", "user_agent_cut")
  expect_identical(r$severity, "info")
  expect_true(endsWith(r$message, "this group disallows nothing."))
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
  # A cut body: the reading is stated, the access is not.
  r <- ar_cut(ar_rl53)
  r <- r[r$code == "user_agent_cut", , drop = FALSE]
  expect_identical(r$severity, "info")
  expect_true(endsWith(r$message, paste0(
    "The body was cut at max_bytes, so which group ClaudeBot gets instead ",
    "is not stated."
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
    "crawler of its own (documented by Google)."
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
  # Invalid UTF-8 after the token: Google still reads Claude-User.
  bad <- c(charToRaw("User-agent: Claude-User"), as.raw(0xff),
           charToRaw("\nDisallow: /private/\n"))
  r <- ar_rows(bad, "rule_slash_split")
  expect_identical(r$severity, "warning")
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
  expect_identical(sum(found$code == "named_group_not_obeyed"), 2000L)
  skip_timing_tier()
  small <- groups_of(shape(20000L))
  large <- groups_of(shape(160000L))
  expect_linear_time(
    function() ai_reader_group_diagnostics(small),
    function() ai_reader_group_diagnostics(large),
    "ai_reader_group_diagnostics", floor = 0.005
  )
})
