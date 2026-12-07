# ROBO-zqyqbudf: Google's matcher reads only a product token from a cut
# User-agent value (ROBO-zvhrayhx), and rows that name such a value as an
# agent name it as written (ROBO-txnzyugl). Each such row keeps that text
# (`cn_*_today`) and adds one sentence: Google's matcher reads only a product
# token from the values, which are named as written with their lines, and the
# user_agent_cut rows say what follows. Uncut controls keep today's text.
# Fixtures are synthetic.

cn_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

cn_rows <- function(body, code) {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == code, , drop = FALSE]
}

# The added sentence, for values given as "`Value` (line N)", with `more`
# values left out.
cn_note <- function(values, more = 0L) {
  several <- length(values) + more > 1L
  if (more > 0L) {
    values <- c(values, sprintf("%d more", more))
  }
  k <- length(values)
  listed <- if (k == 1L) values else
    paste(toString(values[-k]), "and", values[[k]])
  sprintf(paste0(" Google's matcher reads only a product token from %s and ",
                 "takes %s; see the user_agent_cut %s."),
          listed,
          if (several) "each agent to be its token" else
            "the agent to be that token",
          if (several) "rows" else "row")
}

# `*` Disallows /a; Peer39_Crawler (line 4) and Peer42 (line 7) are both read
# as `Peer` by Google's matcher.
cn_peer <- cn_lines(
  "User-agent: *", "Disallow: /a", "",
  "User-agent: Peer39_Crawler", "Disallow: /b", "",
  "User-agent: Peer42", "Disallow: /c"
)

cn_disallows_tail <- paste0(
  "A named group replaces `User-agent: *` for the crawlers it names instead ",
  "of adding to it (RFC 9309 section 2.2.1). If the groups were meant to ",
  "add to `User-agent: *`, repeat this Disallow in them."
)

cn_peer_today <- paste(
  "Peer39_Crawler and Peer42 obey only the groups that name them, so this",
  "`User-agent: *` Disallow does not apply to them: Disallow: /a (line 2).",
  cn_disallows_tail
)

test_that("wildcard_disallows_not_inherited names cut values as written", {
  d <- cn_rows(cn_peer, "wildcard_disallows_not_inherited")
  expect_identical(d$line, 4L)
  expect_identical(d$message, paste0(
    cn_peer_today, cn_note(c("`Peer39_Crawler` (line 4)", "`Peer42` (line 7)"))
  ))
})

# A merged info row: a cut agent (line 4) and an uncut one (line 7).
cn_merged <- cn_lines(
  "User-agent: *", "Allow: /x", "",
  "User-agent: Peer39_Crawler", "Disallow: /b", "",
  "User-agent: Spinbot", "Disallow: /c"
)

cn_inherit_tail <- paste0(
  "A crawler obeys only the groups that name it and ignores `User-agent: *` ",
  "once any group does; `User-agent: *` applies only to crawlers no group ",
  "names."
)

cn_merged_today <- paste(
  "Peer39_Crawler (line 4); and Spinbot (line 7) each obey only the groups",
  "that name them, so this `User-agent: *` rule does not apply to them:",
  "Allow: /x (line 2).", cn_inherit_tail
)

test_that("a merged wildcard_rules_not_inherited row names both groups", {
  d <- cn_rows(cn_merged, "wildcard_rules_not_inherited")
  expect_identical(d$line, 4L)
  # Only the cut agent of the merged row is named in the sentence.
  expect_identical(d$message, paste0(
    cn_merged_today, cn_note("`Peer39_Crawler` (line 4)")
  ))
})

cn_reopen <- cn_lines(
  "User-agent: *", "Disallow: /private", "",
  "User-agent: GPT.Bot", "Disallow: /private", "Allow: /private/public"
)

cn_reopen_today <- paste(
  paste0("GPT.Bot obeys only this group, so Allows there reopen this path, ",
         "which `User-agent: *` disallows: /private/public (allowed by ",
         "Allow: /private/public on line 6; disallowed for `*` by ",
         "Disallow: /private on line 2)."),
  paste0("A named group replaces `User-agent: *` for the crawlers it names ",
         "instead of adding to it (RFC 9309 section 2.2.1). If this path ",
         "was meant to stay blocked for it, add a Disallow to this group ",
         "longer than the Allow matching the path.")
)

test_that("allow_reopens_wildcard_disallow names a cut value as written", {
  d <- cn_rows(cn_reopen, "allow_reopens_wildcard_disallow")
  expect_identical(d$line, 4L)
  expect_identical(d$message, paste0(cn_reopen_today,
                                     cn_note("`GPT.Bot` (line 4)")))
})

cn_blank <- cn_lines("User-agent: Foo Bar", "", "User-agent: Baz",
                     "Disallow: /")

cn_blank_today <- paste(
  "`User-agent: Baz` (line 3) shares a group with `User-agent: Foo Bar`",
  "(line 1): only blank or comment lines come between them, and a",
  "`User-agent` line starts a new group only after an `Allow` or `Disallow`",
  "line. Google and Bing read one group, so the rules on line 4 apply to",
  "both, including a full block (`Disallow: /`, line 4). Yandex ends a group",
  "at every blank or comment line, as at line 2, and gives Foo Bar no rules.",
  "If both are meant to share these rules, remove the blank or comment",
  "lines; if not, give Foo Bar its own rules before line 3."
)

test_that("user_agent_joined_across_blank names a cut value as written", {
  d <- cn_rows(cn_blank, "user_agent_joined_across_blank")
  expect_identical(d$line, 3L)
  expect_identical(d$message, paste0(cn_blank_today,
                                     cn_note("`Foo Bar` (line 1)")))
})

cn_directive <- cn_lines("User-agent: Foo Bar", "Crawl-delay: 1",
                         "User-agent: Baz", "Disallow: /")

cn_directive_today <- paste(
  "`User-agent: Baz` (line 3) joins the group that `User-agent: Foo Bar`",
  "opened on line 1. For Google, a `User-agent` line starts a new group only",
  "after an `Allow` or `Disallow` line, and lines 1-3 have none; the",
  "`Crawl-delay` on line 2 does not end a group. So the rules on line 4",
  "apply to Foo Bar as well as to Baz, including a full block (`Disallow:",
  "/`, line 4). Bing and Yandex end the group at line 2, so neither gives",
  "these rules to Foo Bar. If `Foo Bar` was not meant to get these rules,",
  "end its group before line 3 with an empty `Disallow:` line, which blocks",
  "nothing."
)

test_that("user_agent_joined_across_directive names a cut value as written", {
  d <- cn_rows(cn_directive, "user_agent_joined_across_directive")
  expect_identical(d$line, 3L)
  expect_identical(d$message, paste0(cn_directive_today,
                                     cn_note("`Foo Bar` (line 1)")))
})

cn_empty <- cn_lines("User-agent: Spinn3r", "Disallow:", "Disallow: /")

cn_empty_today <- paste(
  "`Disallow: /` (line 3) blocks every path for Spinn3r, and the empty",
  "`Disallow:` on line 2 is in the same group. Google and Bing ignore an",
  "empty `Disallow:` and block every path; Yandex reads it as allowing every",
  "path and blocks nothing. If Spinn3r is meant to be let in, delete line 3;",
  "if it is meant to be kept out, delete line 2."
)

test_that("empty_disallow_with_full_block names a cut value as written", {
  d <- cn_rows(cn_empty, "empty_disallow_with_full_block")
  expect_identical(d$line, 3L)
  expect_identical(d$message, paste0(cn_empty_today,
                                     cn_note("`Spinn3r` (line 1)")))
})

cn_stacked <- cn_lines("User-agent: Foo Bar", "Crawl-delay: 1",
                       "User-agent: __usage_ai-training", "Disallow: /")

cn_stacked_today <- paste(
  "`User-agent: __usage_ai-training` shares a group with `User-agent: Foo",
  "Bar` (line 1): Google's parser joins User-agent lines that no Allow or",
  "Disallow line separates, so this group's rules also apply to Foo Bar.",
  "Bing's parser ends the group at the directive line between the two, and",
  "Yandex's at line 2. Give the policy token a separate group, after a group",
  "that ends in an Allow or Disallow line."
)

test_that("ai_training_token_stacked names a cut value as written", {
  d <- cn_rows(cn_stacked, "ai_training_token_stacked")
  expect_identical(d$line, 3L)
  expect_identical(d$message, paste0(cn_stacked_today,
                                     cn_note("`Foo Bar` (line 1)")))
})

# Uncut controls: their text must not change.
cn_uncut <- cn_lines(
  "User-agent: *", "Disallow: /a", "",
  "User-agent: Spinbot", "Disallow: /b", "",
  "User-agent: Baz", "Disallow: /c"
)

cn_uncut_today <- function(agent) {
  paste(
    agent, "obeys only this group, so this `User-agent: *` Disallow does not",
    "apply to it: Disallow: /a (line 2). A named group replaces",
    "`User-agent: *` for the crawlers it names instead of adding to it (RFC",
    "9309 section 2.2.1). If the group was meant to add to `User-agent: *`,",
    "repeat this Disallow in it."
  )
}

test_that("uncut agents keep today's wildcard text", {
  d <- cn_rows(cn_uncut, "wildcard_disallows_not_inherited")
  expect_identical(d$line, c(4L, 7L))
  expect_identical(d$message, c(cn_uncut_today("Spinbot"),
                                cn_uncut_today("Baz")))
})

test_that("a cut value beside its uncut name keeps today's text", {
  # written_agent_names() names `googlebot`, the value the token spells
  # whole, so the row names no cut value.
  d <- cn_rows(cn_lines("User-agent: *", "Disallow: /a", "",
                        "User-agent: googlebot", "User-agent: Googlebot/2.1",
                        "Disallow: /b"),
               "wildcard_disallows_not_inherited")
  expect_identical(d$message, sub("^Spinbot", "googlebot",
                                  cn_uncut_today("Spinbot")))
})

test_that("a merged row of uncut agents keeps today's text", {
  d <- cn_rows(cn_lines("User-agent: *", "Allow: /x", "",
                        "User-agent: Spinbot", "Disallow: /b", "",
                        "User-agent: Baz", "Disallow: /c"),
               "wildcard_rules_not_inherited")
  expect_identical(d$message, paste(
    "Spinbot (line 4); and Baz (line 7) each obey only the groups that name",
    "them, so this `User-agent: *` rule does not apply to them: Allow: /x",
    "(line 2).", cn_inherit_tail
  ))
})

test_that("uncut joined and stacked rows keep today's text", {
  blank <- cn_rows(sub("Foo Bar", "Spinbot", cn_blank, fixed = TRUE),
                   "user_agent_joined_across_blank")
  expect_identical(blank$message,
                   gsub("Foo Bar", "Spinbot", cn_blank_today, fixed = TRUE))
  stacked <- cn_rows(sub("Foo Bar", "Spinbot", cn_stacked, fixed = TRUE),
                     "ai_training_token_stacked")
  expect_identical(stacked$message, gsub("Foo Bar", "Spinbot",
                                         cn_stacked_today, fixed = TRUE))
  empty <- cn_rows(sub("Spinn3r", "Spinbot", cn_empty, fixed = TRUE),
                   "empty_disallow_with_full_block")
  expect_identical(empty$message,
                   gsub("Spinn3r", "Spinbot", cn_empty_today, fixed = TRUE))
})

test_that("on Google a cut value is read as its token", {
  # The premise: a crawler going by the full value `Peer39_Crawler` gets the
  # `*` rule on Google's matcher; one whose token is `Peer` gets the named
  # groups. The v1 facade refuses the full value as input, since it is
  # not an RFC 9309 identifier (ROBO-mtmkpwuf); the legacy path shows the
  # matcher's reading.
  decide <- function(token) {
    robots_evaluate_text_v1(
      robots_txt = cn_peer, url = "https://example.com/a",
      robots_product_token = token, robots_policy_ruleset = "google",
      matcher_backend = "google"
    )$results
  }
  expect_identical(decide("Peer39_Crawler")$reason, "input_invalid")
  expect_identical(decide("Peer")$url_decision, "allow")
  allowed <- function(token) {
    allowed_by_robots_text(cn_peer, "https://example.com/a",
                           token)$results$allowed
  }
  expect_false(allowed("Peer39_Crawler"))
  expect_true(allowed("Peer"))
  # Bing and Yandex: not testable here. Their backends evaluate only their
  # own crawlers' tokens, and the sentence speaks of Google's reading only.
  for (backend in c("bing", "yandex")) {
    x <- robots_evaluate_text_v1(cn_peer, "https://example.com/a",
                                 "Peer39_Crawler", backend, backend)$results
    expect_false(identical(x$matcher_status, "evaluated"), label = backend)
  }
})

test_that("the sentence names five values at most, then a count", {
  body <- cn_lines("User-agent: *", "Disallow: /a", "",
                   sprintf("User-agent: Peer%d\nDisallow: /b\n", 1:7))
  d <- cn_rows(body, "wildcard_disallows_not_inherited")
  expect_identical(d$line, 4L)
  shown <- sprintf("`Peer%d` (line %d)", 1:5, seq(4L, 16L, by = 3L))
  expect_true(endsWith(d$message, cn_note(shown, more = 2L)))
})

test_that("a joined row names its cut opener and earlier agents", {
  # Peer39_Crawler opens the group (line 1); Zork.Bot and Spinbot join it;
  # Baz (line 5) joins across the Crawl-delay and gets the warning naming
  # all three.
  body <- cn_lines("User-agent: Peer39_Crawler", "User-agent: Zork.Bot",
                   "User-agent: Spinbot", "Crawl-delay: 1",
                   "User-agent: Baz", "Disallow: /")
  d <- cn_rows(body, "user_agent_joined_across_directive")
  expect_identical(d$line, 5L)
  expect_true(endsWith(d$message, cn_note(c("`Peer39_Crawler` (line 1)",
                                            "`Zork.Bot` (line 2)"))))
})

test_that("the sentence comes before the NUL note", {
  bytes <- charToRaw(cn_peer)
  at <- grepRaw("Disallow: /a", bytes) + nchar("Disallow: /a") - 1L
  body <- c(bytes[seq_len(at)], as.raw(0), charToRaw("x"),
            bytes[-seq_len(at)])
  d <- robots_validate_text(body)$diagnostics
  d <- d[d$code == "wildcard_disallows_not_inherited", , drop = FALSE]
  expect_identical(d$message, paste0(
    cn_peer_today,
    cn_note(c("`Peer39_Crawler` (line 4)", "`Peer42` (line 7)")),
    " This is Google's reading, which ends each line at its first NUL."
  ))
})

test_that("a cut value with invalid UTF-8 is named as rendered", {
  body <- c(charToRaw("User-agent: *\nDisallow: /a\n\nUser-agent: Peer"),
            as.raw(0xe9), charToRaw("x\nDisallow: /b\n"))
  d <- robots_validate_text(body)$diagnostics
  d <- d[d$code == "wildcard_disallows_not_inherited", , drop = FALSE]
  expect_length(d$message, 1L)
  expect_match(d$message, "^[ -~]*$")
  expect_true(endsWith(d$message, cn_note("`Peer\\xE9x` (line 4)")))
})

test_that("a value naming no token draws no wildcard row to annotate", {
  # `*bot` reads no token, so Google names no crawler and the line is left
  # out of the wildcard check.
  body <- cn_lines("User-agent: *", "Disallow: /a", "", "User-agent: *bot",
                   "Disallow: /b")
  d <- robots_validate_text(body)$diagnostics
  # The `*` group's own wildcard_group_not_obeyed row (ROBO-frmysrfv) is the
  # only wildcard row.
  expect_identical(grep("^wildcard_", d$code, value = TRUE),
                   "wildcard_group_not_obeyed")
  expect_false(any(grepl("product token from", d$message, fixed = TRUE)))
})

test_that("a body cut at max_bytes still annotates joined and stacked rows", {
  body <- charToRaw(paste0(cn_lines(
    "User-agent: Foo.Bot", "Crawl-delay: 1", "User-agent: Baz",
    "Disallow: /", "", "User-agent: Spinn3r", "Crawl-delay: 1",
    "User-agent: __usage_ai-training", "Disallow: /"
  ), "Disallow: /more"))
  d <- validate_document_bytes(body, "s", "supplied",
                               body_truncated = TRUE)$diagnostics
  joined <- d[d$code == "user_agent_joined_across_directive", ]
  stacked <- d[d$code == "ai_training_token_stacked", ]
  expect_true(endsWith(joined$message, cn_note("`Foo.Bot` (line 1)")))
  expect_true(endsWith(stacked$message, cn_note("`Spinn3r` (line 6)")))
  expect_false(any(grepl("^wildcard_|^empty_disallow", d$code)))
})

test_that("a cut policy token is not named as an agent", {
  # The opener is the policy token, which Google reads as
  # `__usage_ai-training`; it is no crawler, so no sentence names it.
  d <- cn_rows(cn_lines("User-agent: __usage_ai-training/1.0",
                        "User-agent: Spinbot", "Crawl-delay: 1",
                        "User-agent: Baz", "Disallow: /"),
               "user_agent_joined_across_directive")
  expect_length(d$message, 1L)
  expect_no_match(d$message, "product token from", fixed = TRUE)
})

test_that("a cut value written in two cases names each line", {
  # The row names `Foo Bar` once; each line has its own user_agent_cut row.
  body <- cn_lines("User-agent: *", "Disallow: /a", "",
                   "User-agent: Foo Bar", "Disallow: /b", "", "",
                   "User-agent: foo bar", "Disallow: /c")
  d <- cn_rows(body, "wildcard_disallows_not_inherited")
  expect_identical(d$line, 4L)
  expect_match(d$message, "^Foo Bar obeys only the groups that name it,")
  expect_true(endsWith(d$message, cn_note(c("`Foo Bar` (line 4)",
                                            "`foo bar` (line 8)"))))
  empty <- cn_rows(cn_lines("User-agent: Foo Bar", "Disallow:", "",
                            "User-agent: foo bar", "Disallow: /"),
                   "empty_disallow_with_full_block")
  expect_true(endsWith(empty$message, cn_note(c("`Foo Bar` (line 1)",
                                                "`foo bar` (line 4)"))))
})

test_that("a merged row names its cut values in line order", {
  # The crawlers come in key order (`peer` at lines 4 and 10, then `zork` at
  # line 7); the sentence lists the lines in file order.
  body <- cn_lines("User-agent: *", "Allow: /x", "",
                   "User-agent: Peer1", "Disallow: /b", "",
                   "User-agent: Zork.Bot", "Disallow: /c", "",
                   "User-agent: Peer2", "Disallow: /d")
  d <- cn_rows(body, "wildcard_rules_not_inherited")
  expect_length(d$message, 1L)
  expect_true(endsWith(d$message, cn_note(c(
    "`Peer1` (line 4)", "`Zork.Bot` (line 7)", "`Peer2` (line 10)"
  ))))
})

test_that("a cut policy token stacked beside the token is not named", {
  # `__usage_foo/1` is another policy token, no crawler, so the stacked row
  # on line 3 names it without the sentence.
  d <- cn_rows(cn_lines("User-agent: __usage_foo/1", "Crawl-delay: 1",
                        "User-agent: __usage_ai-training", "Disallow: /"),
               "ai_training_token_stacked")
  row <- d[d$line == 3L, , drop = FALSE]
  expect_match(row$message, "`User-agent: __usage_foo/1` (line 1)",
               fixed = TRUE)
  expect_no_match(row$message, "product token from", fixed = TRUE)
})

test_that("a cut value on the joining line is named", {
  # The row is anchored on `Foo Bar` (line 3), the agent that joins.
  for (between in c("Crawl-delay: 1", "")) {
    code <- if (nzchar(between)) "user_agent_joined_across_directive" else
      "user_agent_joined_across_blank"
    d <- cn_rows(cn_lines("User-agent: Baz", between, "User-agent: Foo Bar",
                          "Disallow: /x"), code)
    expect_identical(d$line, 3L, label = code)
    expect_true(endsWith(d$message, cn_note("`Foo Bar` (line 3)")),
                label = code)
  }
})

test_that("a cut opener sharing the joining agent's key is named", {
  # `Foo/1` (line 1) and `Foo` (line 4) share the key `foo`, so `Foo/1` is
  # not among the earlier agents; the message names it as the opener.
  d <- cn_rows(cn_lines("User-agent: Foo/1", "User-agent: Bar",
                        "Crawl-delay: 1", "User-agent: Foo", "Disallow: /x"),
               "user_agent_joined_across_directive")
  expect_identical(d$line, 4L)
  expect_match(d$message, "`User-agent: Foo/1` opened", fixed = TRUE)
  expect_true(endsWith(d$message, cn_note("`Foo/1` (line 1)")))
})

test_that("an opener Google reads no token from is not named as an agent", {
  # `1bot` and `*bot` name no crawler for Google's matcher (their
  # user_agent_cut rows say so), so the sentence does not name them.
  for (opener in c("1bot", "*bot")) {
    body <- sprintf(paste0("User-agent: %s\nUser-agent: Bar\n",
                           "Sitemap: https://e.com/s.xml\nUser-agent: Foo\n",
                           "Disallow: /x\n"), opener)
    d <- cn_rows(body, "user_agent_joined_across_directive")
    expect_identical(d$line, 4L, label = opener)
    expect_no_match(d$message, "product token from", fixed = TRUE)
  }
})

# A cut-heavy file: every row family that names an agent, on values whose
# tokens (`Peer`, `Zork`, `Spinn`, `GPT`) are never a word of the written
# value.
cn_heavy <- cn_lines(
  "User-agent: *", "Disallow: /a", "Allow: /x", "",
  "User-agent: Peer39_Crawler", "Crawl-delay: 1", "User-agent: Baz",
  "Disallow: /b", "",
  "User-agent: Peer42", "", "User-agent: Qux", "Disallow: /c", "",
  "User-agent: Zork.Bot", "Disallow:", "Disallow: /", "",
  "User-agent: Spinn3r", "Crawl-delay: 1",
  "User-agent: __usage_ai-training", "Disallow: /", "",
  "User-agent: Peer7", "Disallow: /b", "", "User-agent: GPT.Bot",
  "Disallow: /a", "Allow: /a/b"
)

cn_named_codes <- c(
  "wildcard_disallows_not_inherited", "allow_reopens_wildcard_disallow",
  "wildcard_rules_not_inherited", "user_agent_joined_across_directive",
  "user_agent_joined_across_blank", "empty_disallow_with_full_block",
  "ai_training_token_stacked"
)

test_that("no row but user_agent_cut names a cut token as an agent", {
  d <- robots_validate_text(cn_heavy)$diagnostics
  expect_true(all(cn_named_codes %in% d$code))
  # The token as a word of its own: not `Zork.Bot`, which is the value. A
  # quoted token (duplicate_rule's `as one token, 'Peer'`) names it as a
  # token, and the quote keeps it out of the pattern.
  for (token in c("Peer", "Zork", "Spinn", "GPT")) {
    word <- sprintf("(^|[ (`*])%s([ ,;:)`]|[.]( |$)|$)", token)
    hit <- grepl(word, d$message) & d$code != "user_agent_cut"
    expect_false(any(hit), label = paste(token, toString(d$code[hit])))
  }
  # A row naming a cut value ends with the sentence; one naming none (Qux
  # alone) has none.
  family <- d[d$code %in% cn_named_codes, , drop = FALSE]
  cut <- grepl("Peer39_Crawler|Peer42|Peer7|Zork[.]Bot|Spinn3r|GPT[.]Bot",
               family$message)
  expect_false(all(cut))
  expect_identical(grepl("see the user_agent_cut rows?\\.$", family$message),
                   cut)
})

# Timing guards (ROBO-dbvmxcfw keeps the validator linear), robust to
# machine load (ROBO-huaptwht): helper-timing-guard.R times the two runs a
# guard compares in one loop, interleaved, best of five each. Only the
# builder is timed; the input is parsed and grouped beforehand.
cn_prepare <- function(body) {
  parsed <- as.data.frame(robotstxtr_validation_parse_(charToRaw(body)),
                          stringsAsFactors = FALSE)
  list(groups = validation_groups(parsed), parsed = parsed)
}

# Each shape's prepared input at `n`, built once: the share guard reuses the
# linear-time guard's large input.
cn_inputs <- new.env(parent = emptyenv())
cn_input <- function(shape, n) {
  key <- paste(shape, n)
  if (is.null(cn_inputs[[key]])) {
    cn_inputs[[key]] <- cn_prepare(cn_shapes[[shape]]$body(n))
  }
  cn_inputs[[key]]
}

# The builder on a prepared input, `times` over, as a function of no
# arguments.
cn_run <- function(x, check, times = 1L) {
  force(x)
  function() for (i in seq_len(times)) check(x$groups, x$parsed)
}

# The same, with the sentence left out.
cn_run_without <- function(x, check, times = 1L) {
  force(x)
  function() {
    with_mocked_bindings(
      for (i in seq_len(times)) check(x$groups, x$parsed),
      cut_agent_note = function(...) ""
    )
  }
}

# Letter-only tokens: Ta, Tb, ..., Tba, ...
cn_letters <- function(n) {
  paste0("T", chartr("0123456789", "abcdefghij", seq_len(n)))
}

# Each shape at `n`: `n` groups of cut agents, every row of the family
# carrying the sentence. `scale_n` is the small size of the linear-time
# guard and `times` how often each timed run repeats the check, so that the
# small run takes at least twice the 0.01 s floor; the large size, eight
# times it, is also the share guard's. "Fails at" is where the linear-time
# guard fails, in helper-timing-guard.R's terms: r, the quadratic cost over
# the linear cost at the small size, and the same at n = 1000, where the
# guard this replaces (4x, an 8x bound over a 0.05 s floor) failed at 0.5,
# or about 9 for a shape whose run at 1000 took under that floor.
cn_shapes <- list(
  # One merged wildcard row naming `n` cut values of one token.
  wildcard = list(
    body = function(n) {
      cn_lines("User-agent: *", "Disallow: /a", "Allow: /x",
               sprintf("User-agent: Peer%d\nDisallow: /b", seq_len(n)))
    },
    check = function(groups, parsed) wildcard_inheritance_diagnostics(groups),
    # Fails at r > 0.141, 0.028 at 1000 (was about 9).
    scale_n = 5000L, times = 3L
  ),
  # `n` joined warnings, each naming a cut opener.
  joined = list(
    body = function(n) {
      tokens <- cn_letters(n)
      cn_lines(sprintf(
        "User-agent: %s 1\nCrawl-delay: 1\nUser-agent: U%s\nDisallow: /",
        tokens, tokens
      ))
    },
    check = function(groups, parsed) {
      joined_user_agent_diagnostics(groups, parsed)
    },
    # Fails at r > 0.141, 0.282 at 1000 (was 0.5).
    scale_n = 500L
  ),
  # One empty_disallow_with_full_block row naming `n` cut values.
  empty = list(
    body = function(n) {
      cn_lines(sprintf("User-agent: Peer%d\nDisallow:\nDisallow: /",
                       seq_len(n)))
    },
    check = function(groups, parsed) {
      empty_disallow_full_block_diagnostics(groups)
    },
    # Linear runs take about 10x at 8x, so the bound is 8^1.5. Fails at
    # r > 0.354, 0.044 at 1000 (was about 9).
    scale_n = 8000L, times = 3L, bound = 8^1.5
  ),
  # `n` stacked policy tokens, each beside a cut crawler.
  stacked = list(
    body = function(n) {
      cn_lines(sprintf(paste0("User-agent: %s 1\nCrawl-delay: 1\n",
                              "User-agent: __usage_ai-training\nDisallow: /"),
                       cn_letters(n)))
    },
    check = function(groups, parsed) ai_training_diagnostics(groups, parsed),
    # Fails at r > 0.141 (was 0.5).
    scale_n = 1000L
  ),
  # `n` distinct cut crawlers, each its own wildcard row. The check reads
  # each crawler's own rows by index (ROBO-hmpzayxr), so it is linear in
  # them too.
  wildcard_rows = list(
    body = function(n) {
      cn_lines("User-agent: *", "Disallow: /a", "Allow: /x",
               sprintf("User-agent: %s 1\nDisallow: /b", cn_letters(n)))
    },
    check = function(groups, parsed) wildcard_inheritance_diagnostics(groups),
    # Fails at r > 0.141, 0.282 at 1000 (was 0.5).
    scale_n = 500L
  )
)

for (shape in names(cn_shapes)) {
  test_that(paste("the sentence costs time linear in the file:", shape), {
    skip_on_cran()
    skip_timing_tier()
    # Eight times the file: linear is about 8x the time and quadratic 64x;
    # the bound is 8^1.3, about 14.9x, unless the shape sets one.
    x <- cn_shapes[[shape]]
    times <- if (is.null(x$times)) 1L else x$times
    expect_linear_time(
      cn_run(cn_input(shape, x$scale_n), x$check, times),
      cn_run(cn_input(shape, 8L * x$scale_n), x$check, times),
      label = shape, ratio = 8,
      bound = if (is.null(x$bound)) 8^1.3 else x$bound
    )
  })
}

for (shape in names(cn_shapes)) {
  test_that(paste("the sentence adds a small share of the time:", shape), {
    skip_on_cran()
    skip_timing_tier()
    # The same input with and without the sentence: load moves both alike.
    # With the sentence, stacked takes about 1.7x the time, 2x under load;
    # a sentence costing time per row of the file, for each row, would
    # dominate.
    x <- cn_shapes[[shape]]
    times <- if (is.null(x$times)) 1L else x$times
    input <- cn_input(shape, 8L * x$scale_n)
    expect_small_share(cn_run(input, x$check, times),
                       cn_run_without(input, x$check, times), share = 3)
  })
}
