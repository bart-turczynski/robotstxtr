# ROBO-kzyfejcv: draft-kelley-aipref-training-preference-signal-00 (an
# Internet-Draft dated 2026-10-30) keys an AI-training preference on the
# policy token `__usage_ai-training` in a User-agent line, matched exactly
# apart from case, and a `User-agent: *` group never applies to it. The
# validator recognizes the token (ai_training_preference), warns on near
# misses, on lines the token group cannot use and on a token line stacked
# onto another crawler's group, and drops the token from
# wildcard_rules_not_inherited. Vendor statements on the token:
# design/engine-profiles.md section 7a. All fixtures are synthesized on
# example.com.

ai_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

ai_diags <- function(body) robots_validate_text(body)$diagnostics

ai_rows <- function(body, code) {
  d <- ai_diags(body)
  d[d$code == code, , drop = FALSE]
}

ai_new_codes <- function(d) d$code[startsWith(d$code, "ai_training_")]

ai_exempt <- ai_lines(
  "User-agent: *", "Disallow: /private", "",
  "User-agent: __usage_ai-training", "Disallow: /", "Allow: /press-kit/"
)

ai_stacked <- ai_lines(
  "User-agent: *", "Content-Signal: ai-train=no",
  "User-agent: __usage_ai-training", "Disallow: /"
)

test_that("a token group draws the info and no wildcard info", {
  x <- robots_validate_text(ai_exempt)
  d <- x$diagnostics
  # The `*` group's wildcard_group_not_obeyed info is ROBO-frmysrfv's.
  expect_identical(d$code,
                   c("ai_training_preference", "wildcard_group_not_obeyed"))
  expect_identical(d$severity, c("info", "info"))
  expect_identical(d$line, c(4L, 1L))
  expect_identical(d$directive, c("user-agent", "user-agent"))
  expect_identical(d$raw_text,
                   c("User-agent: __usage_ai-training", "User-agent: *"))
  expect_identical(x$documents$validation_status, "valid")
  expect_identical(d$message, c(paste0(
    "`User-agent: __usage_ai-training` states an AI-training preference ",
    "(draft-kelley-aipref-training-preference-signal-00, an Internet-Draft): ",
    "a disallowed path is a preference against training on it, an allowed ",
    "one a preference for it. This group's rules: Disallow: / (line 5), ",
    "Allow: /press-kit/ (line 6). `User-agent: *` rules never apply to the ",
    "token."
  ), paste0(
    "`User-agent: *` does not stop ChatGPT's page fetches (ChatGPT-User): ",
    "they follow only a group naming `OAI-SearchBot`, and this file has none."
  )))
})

test_that("a named crawler beside the token keeps only its lost * Allow", {
  # GPTBot's group disallows `/` in full (ROBO-bwpacxtq): the lost `*`
  # Disallow is moot, so only the token's info is due.
  d <- ai_diags(ai_lines(
    "User-agent: *", "Disallow: /private", "",
    "User-agent: GPTBot", "User-agent: __usage_ai-training", "Disallow: /"
  ))
  expect_identical(d$code, c("ai_training_preference",
                             "wildcard_group_not_obeyed",
                             "agent_family_partial"))
  # An Allow the `*` group keeps is still lost to GPTBot.
  d <- ai_diags(ai_lines(
    "User-agent: *", "Disallow: /private", "Allow: /press/", "",
    "User-agent: GPTBot", "User-agent: __usage_ai-training", "Disallow: /"
  ))
  expect_identical(d$code,
                   c("ai_training_preference", "wildcard_rules_not_inherited",
                     "wildcard_group_not_obeyed", "agent_family_partial"))
  expect_identical(d$line, c(6L, 5L, 1L, 5L))
  expect_match(d$message[[2L]], "^GPTBot obeys only this group")
  expect_match(d$message[[2L]], "Allow: /press/ (line 3)", fixed = TRUE)
  expect_no_match(d$message[[2L]], "/private", fixed = TRUE)
  expect_no_match(d$message[[2L]], "__usage", fixed = TRUE)
})

test_that("the info lists the group's own rules only, never the * rules", {
  d <- ai_rows(ai_lines(
    "User-agent: __usage_ai-training", "Disallow: /drafts/", "Disallow:",
    "User-agent: *", "Disallow: /private"
  ), "ai_training_preference")
  expect_identical(d$line, 1L)
  expect_match(d$message, paste0(
    "This group's rules: Disallow: /drafts/ (line 2), ",
    "Disallow: (empty; no restriction) (line 3)."
  ), fixed = TRUE)
  expect_no_match(d$message, "/private", fixed = TRUE)
  d <- ai_rows(ai_lines("User-agent: __usage_ai-training", "Allow:",
                        "Disallow: /x"), "ai_training_preference")
  expect_match(d$message, "Allow: (empty; ignored) (line 2), Disallow: /x",
               fixed = TRUE)
  d <- ai_rows(ai_lines("User-agent: __usage_ai-training"),
               "ai_training_preference")
  expect_match(d$message, "This group has no Allow or Disallow rule.",
               fixed = TRUE)
  rules <- sprintf("Disallow: /p%d", 1:12)
  d <- ai_rows(ai_lines("User-agent: __usage_ai-training", rules),
               "ai_training_preference")
  expect_match(d$message, "Disallow: /p10 (line 11), and 2 more.",
               fixed = TRUE)
})

test_that("each group naming the token gets one info, on its first line", {
  d <- ai_rows(ai_lines(
    "User-agent: __usage_ai-training", "User-agent: __USAGE_AI-TRAINING",
    "Disallow: /a", "User-agent: __usage_ai-training", "Disallow: /b"
  ), "ai_training_preference")
  expect_identical(d$line, c(1L, 4L))
  # Each info lists only its own group's rules, naming no other group.
  expect_true(endsWith(d$message[[1L]], paste0(
    "This group's rules: Disallow: /a (line 3). `User-agent: *` rules never ",
    "apply to the token."
  )))
  expect_true(endsWith(d$message[[2L]], paste0(
    "This group's rules: Disallow: /b (line 5). `User-agent: *` rules never ",
    "apply to the token."
  )))
})

test_that("the token is matched apart from ASCII case only", {
  for (value in c("__USAGE_AI-TRAINING", "__Usage_AI-Training")) {
    d <- ai_diags(ai_lines("User-agent: *", "Disallow: /private",
                           paste("User-agent:", value), "Disallow: /"))
    expect_identical(d$code,
                     c("ai_training_preference", "wildcard_group_not_obeyed"),
                     info = value)
  }
})

for (locale in readLines(test_path("fixtures", "case-folding-locales.txt"))) {
  test_that(paste("the token is recognized the same under", locale), {
    old <- Sys.getlocale("LC_CTYPE")
    on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
    set <- suppressWarnings(Sys.setlocale("LC_CTYPE", locale))
    skip_if_not(identical(set, locale), paste(locale, "is not available"))
    d <- ai_diags(ai_lines("User-agent: *", "Disallow: /private",
                           "User-agent: __USAGE_AI-TRAINING", "Disallow: /"))
    expect_identical(d$code,
                     c("ai_training_preference", "wildcard_group_not_obeyed"))
  })
}

test_that("the token draws no user_agent_cut", {
  for (value in c("__usage_ai-training", "__USAGE_AI-Training",
                  "__usage_ai-training   # trailing comment")) {
    codes <- ai_diags(ai_lines(paste("User-agent:", value),
                               "Disallow: /"))$code
    expect_identical(codes, "ai_training_preference", info = value)
  }
})

test_that("each near miss draws one warning and no info", {
  for (value in c("__usage_ai_training", "usage_ai-training",
                  "__usage-ai-training", "__USAGE-AI_TRAINING")) {
    x <- robots_validate_text(ai_lines(paste("User-agent:", value),
                                       "Disallow: /"))
    d <- x$diagnostics
    expect_identical(d$code, "ai_training_token_near_miss", info = value)
    expect_identical(d$severity, "warning", info = value)
    expect_identical(d$line, 1L, info = value)
    expect_identical(x$documents$validation_status, "warning")
    expect_match(d$message, paste0(
      "is not the AI-training policy token `__usage_ai-training`, which ",
      "matches only exactly, apart from ASCII case ",
      "(draft-kelley-aipref-training-preference-signal-00, an ",
      "Internet-Draft)"
    ), fixed = TRUE, info = value)
    expect_no_match(d$message, "still reads", fixed = TRUE, info = value)
  }
})

test_that("a token with a suffix is a near miss that Google still reads", {
  for (value in c("__usage_ai-training/1.0", "__usage_ai-training x")) {
    d <- ai_diags(ai_lines("User-agent: *", "Disallow: /private",
                           paste("User-agent:", value), "Disallow: /"))
    expect_identical(d$code,
                     c("user_agent_cut", "ai_training_token_near_miss",
                       "wildcard_group_not_obeyed"),
                     info = value)
    expect_identical(d$line, c(3L, 3L, 1L), info = value)
    expect_match(d$message[[2L]],
                 "Google's matcher still reads it as `__usage_ai-training`.",
                 fixed = TRUE, info = value)
  }
})

test_that("a value that only starts with the token is not the token", {
  # Neither exact nor a near miss: an unknown crawler name.
  d <- ai_diags(ai_lines("User-agent: __usage_ai-trainingx", "Disallow: /"))
  expect_identical(nrow(d), 0L)
  d <- ai_diags(ai_lines("User-agent: __usage_ai-training-extra",
                         "Disallow: /"))
  expect_identical(nrow(d), 0L)
})

test_that("non-ASCII or invalid UTF-8 values draw no near miss", {
  latin1 <- c(charToRaw("User-agent: __usage"), as.raw(0xe9),
              charToRaw("ai-training\nDisallow: /\n"))
  d <- robots_validate_text(latin1)$diagnostics
  expect_identical(d$code, c("invalid_utf8", "user_agent_cut"))
  utf8 <- ai_lines("User-agent: __usage_aï-training", "Disallow: /")
  expect_identical(ai_new_codes(ai_diags(utf8)), character())
})

ai_extra_message <- paste0(
  "Line has no defined meaning in a group that names only the AI-training ",
  "policy token `__usage_ai-training`: ",
  "draft-kelley-aipref-training-preference-signal-00 (an Internet-Draft) ",
  "adds no directive and keeps RFC 9309's group structure, so only Allow ",
  "and Disallow state the preference."
)

test_that("a token-only group warns on each line it cannot use", {
  d <- ai_diags(ai_lines(
    "User-agent: __usage_ai-training", "Crawl-delay: 5", "Foo: bar",
    "Sitemap: https://example.com/sitemap.xml",
    "Content-Signal: ai-train=no", "Host: example.com", "Clean-param: ref",
    "Disallow: /", "Allow: /press-kit/"
  ))
  extra <- d[d$code == "ai_training_group_extra_line", , drop = FALSE]
  expect_identical(extra$line, c(2L, 3L, 5L))
  expect_identical(extra$directive, c("crawl-delay", "foo", "content-signal"))
  expect_identical(unique(extra$severity), "warning")
  expect_identical(unique(extra$message), ai_extra_message)
  # The per-line codes stay.
  per_line <- d$line %in% c(2L, 3L, 5L) &
    d$code != "ai_training_group_extra_line"
  expect_identical(
    d$code[per_line],
    c("unsupported_directive", "unknown_directive", "content_signal_directive")
  )
})

test_that("a line that may head the next group draws no extra-line", {
  # Trailing file-level lines stay silent; at the end of the file nothing
  # follows, so a Crawl-delay there is the token group's.
  d <- ai_diags(ai_lines(
    "User-agent: __usage_ai-training", "Disallow: /",
    "Host: example.com", "Clean-param: ref", "Crawl-delay: 5"
  ))
  expect_identical(d$line[d$code == "ai_training_group_extra_line"], 5L)
  d <- ai_diags(ai_lines(
    "User-agent: __usage_ai-training", "Disallow: /",
    "Content-Signal: ai-train=no", "User-agent: *", "Allow: /"
  ))
  expect_identical(ai_new_codes(d), "ai_training_preference")
  d <- ai_diags(ai_lines(
    "User-agent: __usage_ai-training", "Disallow: /", "",
    "Content-Signal: ai-train=no", "User-agent: *", "Allow: /"
  ))
  expect_identical(ai_new_codes(d), "ai_training_preference")
  # A rule-less token group is the last group: its lines are its own.
  d <- ai_diags(ai_lines("User-agent: __usage_ai-training", "Crawl-delay: 5"))
  expect_identical(d$line[d$code == "ai_training_group_extra_line"], 2L)
  # A trailing line before a later group's User-agent line may head it.
  d <- ai_diags(ai_lines(
    "User-agent: __usage_ai-training", "Disallow: /", "Crawl-delay: 5",
    "User-agent: GPTBot", "Disallow: /x"
  ))
  expect_identical(ai_new_codes(d), "ai_training_preference")
})

test_that("a value Google reads as the token keeps a group token-only", {
  d <- ai_diags(ai_lines(
    "User-agent: __usage_ai-training", "User-agent: __usage_ai-training/1.0",
    "Crawl-delay: 5", "Disallow: /"
  ))
  expect_identical(d$line[d$code == "ai_training_group_extra_line"], 3L)
})

test_that("lines outside a token-only group draw no extra-line warning", {
  d <- ai_diags(ai_lines(
    "Crawl-delay: 1",
    "User-agent: GPTBot", "Crawl-delay: 2", "Disallow: /x",
    "User-agent: __usage_ai-training", "User-agent: Foo", "Crawl-delay: 3",
    "Disallow: /",
    "User-agent: __usage_ai-training", "Disallow: /",
    "User-agent: Bar", "Crawl-delay: 4", "Disallow: /y"
  ))
  expect_identical(ai_new_codes(d),
                   c("ai_training_preference", "ai_training_preference"))
})

test_that("a line before the first group is in no group", {
  d <- ai_diags(ai_lines(
    "Crawl-delay: 1", "User-agent: __usage_ai-training", "Disallow: /",
    "User-agent: GPTBot", "Crawl-delay: 2", "Disallow: /x"
  ))
  expect_identical(ai_new_codes(d), "ai_training_preference")
  d <- ai_diags(ai_lines(
    "Crawl-delay: 1", "User-agent: __usage_ai-training", "Crawl-delay: 9",
    "Disallow: /"
  ))
  expect_identical(d$line[d$code == "ai_training_group_extra_line"], 3L)
})

test_that("a User-agent line naming no crawler keeps a group token-only", {
  for (agent in c("User-agent:", "User-agent: 123bot")) {
    d <- ai_rows(ai_lines("User-agent: __usage_ai-training", agent,
                          "Crawl-delay: 5", "Disallow: /"),
                 "ai_training_group_extra_line")
    expect_identical(d$line, 3L, info = agent)
  }
})

test_that("the issue's stacked shape warns on the token line", {
  x <- robots_validate_text(ai_stacked)
  d <- x$diagnostics
  expect_identical(
    d$code,
    c("content_signal_directive", "ai_training_token_stacked",
      "ai_training_preference", "wildcard_group_not_obeyed")
  )
  expect_identical(d$line, c(2L, 3L, 3L, 1L))
  expect_identical(x$documents$validation_status, "warning")
  expect_identical(d$message[[2L]], paste0(
    "`User-agent: __usage_ai-training` shares a group with ",
    "`User-agent: *` (line 1): Google's parser joins User-agent lines that ",
    "no Allow or Disallow line separates, so this group's rules also apply ",
    "to every crawler no group names. Bing's parser ends the group at a ",
    "line between the two, and Yandex's at line 2. Give the ",
    "policy token a separate group, after a group that ends in an Allow or ",
    "Disallow line."
  ))
  # Nothing but blank lines between: Bing joins the lines too, Yandex ends
  # the group at the blank line (Y5).
  d <- ai_rows(ai_lines("User-agent: *", "", "User-agent: __usage_ai-training",
                        "Disallow: /"), "ai_training_token_stacked")
  expect_match(d$message, paste0(
    "every crawler no group names. Bing's parser joins them too, and ",
    "Yandex's ends the group at line 2. Give"
  ), fixed = TRUE)
  # Why: under Google the token's Disallow reaches every crawler.
  r <- allowed_by_robots_text(ai_stacked, "https://example.com/a",
                              "Googlebot")$results
  expect_false(r$allowed)
})

# ROBO-qezwufjc: Yandex ends a stacked run at a blank, comment or directive
# line (tester Y5, robotstxtyandex ydx-y5-stack-ended-by-non-agent-line,
# 2026-11-24 and 2026-11-30; ydx-sgb-*, 2026-07-23), so the warning names
# Yandex as joining the lines only when nothing else lies between. The
# message said "Google's and Yandex's parsers join" for every shape before.
test_that("the stacked warning names Yandex as joining only an unbroken run", {
  splits <- paste0("Bing's parser joins them too, and Yandex's ends the ",
                   "group at line 2.")
  shapes <- list(
    list("Crawl-delay: 5", paste0(
      "Bing's parser ends the group at a line between the two, ",
      "and Yandex's at line 2.")),
    list("", splits),
    list(c("", "# c"), splits),
    list("# c", splits),
    # A line with no colon led by a word that names no field ends the run
    # on Bing since robotstxtbing 0.2.0 (rule 2a); Yandex's tester was not
    # seen on one (ROBO-gkwhuxhz).
    list(c("Foobar", "Crawl-delay: 5"), paste0(
      "Bing's parser ends the group at a line between the two, ",
      "and Yandex's by line 3 (its reading of line 2 is untested).")),
    list("Foobar", paste0("Bing's parser ends the group at a ",
                          "line between the two; Yandex's reading of line 2 ",
                          "is untested.")),
    list(character(), "Bing's and Yandex's parsers join them too.")
  )
  for (shape in shapes) {
    between <- shape[[1L]]
    d <- ai_rows(ai_lines("User-agent: *", between,
                          "User-agent: __usage_ai-training", "Disallow: /"),
                 "ai_training_token_stacked")
    info <- paste(between, collapse = "|")
    expect_identical(d$line, length(between) + 2L, info = info)
    expect_match(d$message, paste0(
      "(line 1): Google's parser joins User-agent lines that no Allow or ",
      "Disallow line separates, so this group's rules also apply to every ",
      "crawler no group names. ", shape[[2L]]
    ), fixed = TRUE, info = info)
    expect_no_match(d$message, "Google's and Yandex's", fixed = TRUE,
                    info = info)
  }
  # The token before `*`, a crawler across a directive, and a near miss.
  d <- ai_rows(ai_lines("User-agent: __usage_ai-training", "User-agent: *",
                        "Disallow: /"), "ai_training_token_stacked")
  expect_match(d$message, "Bing's and Yandex's parsers join them too.",
               fixed = TRUE)
  d <- ai_rows(ai_lines("User-agent: __usage_ai-training", "",
                        "Sitemap: https://example.com/s.xml",
                        "User-agent: GPTBot", "Disallow: /"),
               "ai_training_token_stacked")
  expect_match(d$message, paste0(
    "Bing's parser ends the group at a line between the two, ",
    "and Yandex's at line 2."
  ), fixed = TRUE)
  d <- ai_rows(ai_lines("User-agent: *", "Host: example.com",
                        "User-agent: __usage_ai_training", "Disallow: /"),
               "ai_training_token_stacked")
  expect_match(d$message, "and Yandex's at line 2.", fixed = TRUE)
})

# ROBO-qezwufjc: a line Google reads as User-agent is one to Yandex only
# when its key is `User-agent` itself (the yandex backend's ClassifyField;
# a blank before the colon trimmed, Y3). Yandex reports `Useragent` as an
# unknown directive (ydx-parser-typo-useragent, 2026-08-05) and ends a run
# at an unknown field (ydx-sgb-unknown-field, 2026-07-23); a line with no
# colon is a syntax error to it (ydx-parser-missing-colon, 2026-07-17),
# whose effect on a run no capture shows. Bing reads the same lines as an
# unknown field, which ends a stacked run there
# (design/robotstxtbing-v2-spec.md section 9.3, rule 2a), or, with no
# colon, as malformed and untested (ROBO-ndiuemji).
test_that("a User-agent line Yandex does not read ends or leaves its run", {
  ends <- paste("Bing's parser ends the group at a line between",
                "the two, and Yandex's at line 2.")
  shapes <- list(
    list("Useragent: foo", ends),
    list("User agent: foo", ends),
    list("User-agent foo: bar", ends),
    # No colon, and `Useragent` names no Bing field: rule 2a ends the run.
    list("Useragent foo", paste("Bing's parser ends the group at a",
                                "line between the two; Yandex's",
                                "reading of line 2 is untested.")),
    list("User-agent : foo", "Bing's and Yandex's parsers join them too."),
    list("USER-AGENT:\tfoo", "Bing's and Yandex's parsers join them too.")
  )
  for (shape in shapes) {
    d <- ai_rows(ai_lines("User-agent: *", shape[[1L]],
                          "User-agent: __usage_ai-training", "Disallow: /"),
                 "ai_training_token_stacked")
    expect_identical(d$line, 3L, info = shape[[1L]])
    expect_match(d$message, paste0("crawler no group names. ", shape[[2L]],
                                   " Give"),
                 fixed = TRUE, info = shape[[1L]])
  }
  # Either line of the pair a typo: neither Bing nor Yandex reads a
  # User-agent line there (ROBO-ndiuemji).
  d <- ai_rows(ai_lines("User-agent: *", "Useragent: __usage_ai-training",
                        "Disallow: /"), "ai_training_token_stacked")
  expect_match(d$message, paste0(
    "crawler no group names. Bing's and Yandex's parsers do not read line 2 ",
    "as a User-agent line. Give"
  ), fixed = TRUE)
  d <- ai_rows(ai_lines("Useragent: *", "Crawl-delay: 5",
                        "User-agent: __usage_ai-training", "Disallow: /"),
               "ai_training_token_stacked")
  expect_match(d$message, paste0(
    "Bing's and Yandex's parsers do not read line 1 as a User-agent line. ",
    "Give"
  ), fixed = TRUE)
  # A byte-order mark before line 1 is skipped, as Yandex's analyzer does
  # (design/engine-disagreements.md class 2); Bing never strips one
  # (design/robotstxtbing-v2-spec.md section 9.1), so the line is malformed
  # to it (ROBO-gkwhuxhz).
  d <- ai_rows(paste0("﻿", ai_lines("User-agent: *",
                                         "User-agent: __usage_ai-training",
                                         "Disallow: /")),
               "ai_training_token_stacked")
  expect_match(d$message, paste(
    "Bing's parser does not read line 1 as a User-agent line, and Yandex's",
    "joins them."
  ), fixed = TRUE)
})

test_that("a lone-CR body names Yandex's end on Google's line numbers", {
  body <- paste0("User-agent: *\rCrawl-delay: 5\n",
                 "User-agent: __usage_ai-training\nDisallow: /\n")
  d <- ai_rows(body, "ai_training_token_stacked")
  expect_identical(d$line, 3L)
  expect_match(d$message, "and Yandex's at line 2.", fixed = TRUE)
})

test_that("every class 1b fixture warns on its token line", {
  # design/engine-disagreements.md class 1b, all three fixtures.
  for (between in list(
    c("Content-Signal: ai-train=no",
      "Sitemap: https://example.com/sitemap.xml", "", ""),
    c("Content-Signal: ai-train=no", "", ""),
    c("", "")
  )) {
    body <- ai_lines("User-agent: *", between,
                     "User-agent: __usage_ai-training", "Disallow: /")
    d <- ai_rows(body, "ai_training_token_stacked")
    expect_identical(d$line, length(between) + 2L, info = body)
  }
})

test_that("User-agent lines a blank or comment separates stay silent", {
  for (body in list(
    ai_lines("User-agent: GPTBot", "User-agent: __usage_ai-training",
             "Disallow: /"),
    ai_lines("User-agent: __usage_ai-training", "User-agent: GPTBot",
             "Disallow: /"),
    ai_lines("User-agent: GPTBot", "", "User-agent: __usage_ai-training",
             "Disallow: /"),
    # The comment-headed per-vendor layout.
    ai_lines("User-agent: *", "Disallow: /private", "",
             "# OpenAI", "User-agent: GPTBot", "",
             "# AI training preference (aipref draft)",
             "User-agent: __usage_ai-training", "", "# Rules",
             "Disallow: /")
  )) {
    expect_false("ai_training_token_stacked" %in% ai_diags(body)$code,
                 info = body)
  }
})

test_that("a named crawler with a directive between it and the token warns", {
  for (between in c("Crawl-delay: 5",
                    "Sitemap: https://example.com/sitemap.xml",
                    "Foo: bar")) {
    d <- ai_rows(ai_lines("User-agent: GPTBot", "", between, "# c",
                          "User-agent: __usage_ai-training", "Disallow: /"),
                 "ai_training_token_stacked")
    expect_identical(d$line, 5L, info = between)
    expect_match(d$message, paste0(
      "shares a group with `User-agent: GPTBot` (line 1)"
    ), fixed = TRUE, info = between)
    expect_match(d$message, paste0(
      "also apply to GPTBot. Bing's parser ends the group at a ",
      "line between the two, and Yandex's at line 2."
    ), fixed = TRUE, info = between)
  }
  # After the token too, and the nearest crawler is named.
  d <- ai_rows(ai_lines("User-agent: FarBot", "Crawl-delay: 1",
                        "User-agent: __usage_ai-training", "Crawl-delay: 2",
                        "User-agent: NearBot", "Disallow: /"),
               "ai_training_token_stacked")
  expect_identical(d$line, 3L)
  expect_match(d$message, "`User-agent: FarBot` (line 1)", fixed = TRUE)
  d <- ai_rows(ai_lines("User-agent: __usage_ai-training", "Crawl-delay: 1",
                        "User-agent: GPTBot", "Disallow: /"),
               "ai_training_token_stacked")
  expect_identical(d$line, 1L)
  expect_match(d$message, "`User-agent: GPTBot` (line 3)", fixed = TRUE)
  d <- ai_rows(ai_lines("User-agent: FarBot", "Crawl-delay: 1",
                        "User-agent: CloseBot", "Crawl-delay: 2",
                        "User-agent: __usage_ai-training", "Crawl-delay: 3",
                        "User-agent: AfterBot", "Disallow: /"),
               "ai_training_token_stacked")
  expect_match(d$message, "`User-agent: CloseBot` (line 3)", fixed = TRUE)
})

test_that("a * line is named before any crawler", {
  d <- ai_rows(ai_lines("User-agent: GPTBot", "",
                        "User-agent: __usage_ai-training", "User-agent: *",
                        "Disallow: /"), "ai_training_token_stacked")
  expect_identical(d$line, 3L)
  expect_match(d$message, paste0(
    "^`User-agent: __usage_ai-training` shares a group with ",
    "`User-agent: \\*` \\(line 4\\): .* also apply to every crawler no ",
    "group names\\."
  ))
  d <- ai_rows(ai_lines("User-agent: GPTBot", "Crawl-delay: 5",
                        "User-agent: __usage_ai-training", "User-agent: *",
                        "Disallow: /"), "ai_training_token_stacked")
  expect_match(d$message, "shares a group with `User-agent: *` (line 4)",
               fixed = TRUE)
})

test_that("a User-agent line naming no crawler is never named", {
  for (agent in c("User-agent:", "User-agent: 123bot")) {
    d <- ai_diags(ai_lines(agent, "Crawl-delay: 5",
                           "User-agent: __usage_ai-training", "Disallow: /"))
    expect_false("ai_training_token_stacked" %in% d$code, info = agent)
  }
})

test_that("a * line in the token's group warns even with nothing between", {
  for (body in list(
    ai_lines("User-agent: *", "User-agent: __usage_ai-training",
             "Disallow: /"),
    ai_lines("User-agent: __usage_ai-training", "User-agent: GPTBot",
             "User-agent: *", "Disallow: /")
  )) {
    d <- ai_rows(body, "ai_training_token_stacked")
    expect_identical(nrow(d), 1L, info = body)
    expect_match(d$message, "shares a group with `User-agent: *`",
                 fixed = TRUE, info = body)
  }
})

test_that("the stacked warning is keyed on the __usage_ prefix", {
  d <- ai_diags(ai_lines("User-agent: *", "User-agent: __usage_ai_training",
                         "Disallow: /"))
  expect_identical(
    d$code, c("ai_training_token_near_miss", "ai_training_token_stacked",
              "wildcard_group_not_obeyed")
  )
  d <- ai_rows(ai_lines("User-agent: *", "User-agent: __usage_search",
                        "Disallow: /"), "ai_training_token_stacked")
  expect_match(d$message, "^`User-agent: __usage_search` shares a group")
  # Two policy tokens a directive separates merge under Google (Bing and
  # Yandex end the group at the directive), so each is stacked onto the
  # other.
  d <- ai_rows(ai_lines("User-agent: __usage_search", "Crawl-delay: 5",
                        "User-agent: __usage_ai-training", "Disallow: /"),
               "ai_training_token_stacked")
  expect_identical(d$line, c(1L, 3L))
  expect_match(d$message[[1L]], paste0(
    "`User-agent: __usage_search` shares a group with ",
    "`User-agent: __usage_ai-training` (line 3)"
  ), fixed = TRUE)
  expect_match(d$message[[2L]],
               "shares a group with `User-agent: __usage_search` (line 1)",
               fixed = TRUE)
  # Consecutive, they share a group by choice.
  d <- ai_diags(ai_lines("User-agent: __usage_search",
                         "User-agent: __usage_ai-training", "Disallow: /"))
  expect_identical(ai_new_codes(d), "ai_training_preference")
})

test_that("the same token repeated across a directive is not stacking", {
  d <- ai_diags(ai_lines("User-agent: __usage_ai-training", "Crawl-delay: 5",
                         "User-agent: __USAGE_AI-TRAINING", "Disallow: /"))
  expect_false("ai_training_token_stacked" %in% d$code)
  # A repeat is skipped when naming the nearest crawler.
  d <- ai_rows(ai_lines("User-agent: GPTBot", "Crawl-delay: 1",
                        "User-agent: __usage_ai-training", "Crawl-delay: 2",
                        "User-agent: __usage_ai-training", "Crawl-delay: 3",
                        "User-agent: ClaudeBot", "Crawl-delay: 4",
                        "User-agent: __usage_ai-training", "Disallow: /"),
               "ai_training_token_stacked")
  expect_identical(d$line, c(3L, 5L, 9L))
  expect_match(d$message[[1L]], "`User-agent: GPTBot` (line 1)", fixed = TRUE)
  expect_match(d$message[[2L]], "`User-agent: ClaudeBot` (line 7)",
               fixed = TRUE)
  expect_match(d$message[[3L]], "`User-agent: ClaudeBot` (line 7)",
               fixed = TRUE)
})

test_that("a near miss without the __usage_ prefix is a policy token too", {
  # Stacked under GPTBot it warns, and it is never named as a crawler.
  d <- ai_rows(ai_lines("User-agent: GPTBot", "Crawl-delay: 5",
                        "User-agent: usage_ai-training", "Disallow: /"),
               "ai_training_token_stacked")
  expect_identical(d$line, 3L)
  expect_match(d$message, "^`User-agent: usage_ai-training` shares a group")
  d <- ai_diags(ai_lines("User-agent: usage_ai-training", "Crawl-delay: 5",
                         "User-agent: __usage_ai-training", "Disallow: /"))
  expect_false("ai_training_token_stacked" %in% d$code)
})

test_that("a file without the token draws no new code", {
  bodies <- list(
    ai_lines("User-agent: *", "Disallow: /private", "User-agent: b",
             "Disallow: /x"),
    ai_lines("User-agent: GPTBot", "Crawl-delay: 5", "User-agent: Foo",
             "Disallow: /"),
    ai_lines("User-agent: *", "Content-Signal: ai-train=no", "Disallow: /x"),
    ""
  )
  for (body in bodies) {
    expect_identical(ai_new_codes(ai_diags(body)), character(), info = body)
  }
})

test_that("a body with a NUL gets the AI-training codes on Google's reading", {
  body <- c(charToRaw(paste0(
    "User-agent: *\nContent-Signal: x\nUser-agent: __usage_ai_training\n",
    "Crawl-delay: 5\nUser-agent: __usage_ai-training\nDisallow: /"
  )), as.raw(0), charToRaw("a\n"))
  d <- robots_validate_text(body)$diagnostics
  expect_true("nul_byte" %in% d$code)
  # Google ends line 6 at the NUL (`Disallow: /`); the checks run on that
  # reading and say so, since the package's Bing and Yandex matchers read
  # past it (ROBO-xuusttbp).
  expect_identical(ai_new_codes(d), c(
    "ai_training_token_near_miss", "ai_training_token_stacked",
    "ai_training_token_stacked", "ai_training_preference"
  ))
  ai <- d$message[d$code %in% ai_new_codes(d)]
  expect_true(all(grepl("This is Google's reading", ai, fixed = TRUE)))
})

test_that("a cut body keeps every check and says the info may be partial", {
  body <- ai_lines(
    "User-agent: *", "User-agent: __usage_ai_training", "Disallow: /x",
    "User-agent: __usage_ai-training", "Crawl-delay: 5", "Disallow: /"
  )
  x <- validate_document_bytes(charToRaw(body), "s", "supplied",
                               max_bytes = 200L, body_truncated = TRUE)
  d <- x$diagnostics
  expect_identical(
    ai_new_codes(d),
    c("ai_training_token_near_miss", "ai_training_token_stacked",
      "ai_training_preference", "ai_training_group_extra_line")
  )
  info <- d[d$code == "ai_training_preference", , drop = FALSE]
  expect_match(info$message, "Lines past the max_bytes cut were not read.",
               fixed = TRUE)
  d <- robots_validate_text(body)$diagnostics
  expect_no_match(d$message[d$code == "ai_training_preference"],
                  "max_bytes", fixed = TRUE)
  plain <- ai_lines("User-agent: *", "Disallow: /x")
  x <- validate_document_bytes(charToRaw(plain), "s", "supplied",
                               max_bytes = 200L,
                               body_truncated = TRUE)
  expect_identical(x$diagnostics$code, "body_truncated")
})

test_that("a group of thousands of agents is checked in one pass", {
  skip_on_cran()
  agents <- paste0("User-agent: Bot-", outer(letters, LETTERS, paste0))
  agents <- rep(agents, 5L)
  body <- ai_lines("User-agent: *", "Content-Signal: x", agents,
                   "User-agent: __usage_ai-training", "Disallow: /")
  elapsed <- system.time(d <- ai_diags(body))[["elapsed"]]
  expect_identical(
    ai_new_codes(d), c("ai_training_token_stacked", "ai_training_preference")
  )
  skip_timing_tier()
  expect_lt(elapsed, 30)
})

test_that("the stacked check is linear: 4000 crawlers and 4000 tokens", {
  skip_on_cran()
  # A pair table here is 16 million rows; the check must stay linear.
  named <- rep(paste0("User-agent: Bot-", outer(letters, LETTERS, paste0)),
               length.out = 4000L)
  body <- ai_lines(named, "Crawl-delay: 5",
                   rep("User-agent: __usage_ai-training", 4000L),
                   "Disallow: /")
  elapsed <- system.time(d <- ai_diags(body))[["elapsed"]]
  stacked <- d[d$code == "ai_training_token_stacked", , drop = FALSE]
  expect_identical(nrow(stacked), 4000L)
  expect_identical(stacked$line, 4002:8001)
  expect_match(stacked$message[[1L]], "`User-agent: Bot-",
               fixed = TRUE)
  skip_timing_tier()
  expect_lt(elapsed, 30)
})

test_that("info messages grow linearly with the number of token groups", {
  # Each info names only its own group, so the text per group is bounded
  # however many groups repeat the token.
  for (n in c(10L, 3000L)) {
    body <- ai_lines(rep(c("User-agent: __usage_ai-training", "Disallow: /"),
                         n))
    d <- ai_rows(body, "ai_training_preference")
    expect_identical(nrow(d), n)
    expect_lt(max(nchar(d$message)), 500)
    expect_lt(sum(nchar(d$message)), 500 * n)
  }
})

test_that("agent names in messages are elided past 64 characters", {
  long <- strrep("a", 20000L)
  body <- ai_lines(paste("User-agent:", long), "Crawl-delay: 1",
                   rep("User-agent: __usage_ai-training", 1000L),
                   "Disallow: /")
  d <- ai_diags(body)
  d <- d[startsWith(d$code, "ai_training_"), , drop = FALSE]
  stacked <- d[d$code == "ai_training_token_stacked", , drop = FALSE]
  expect_identical(nrow(stacked), 1000L)
  expect_match(stacked$message[[1L]],
               paste0("`User-agent: ", strrep("a", 60L), "...` (line 1)"),
               fixed = TRUE)
  expect_match(stacked$message[[1L]],
               paste0("also apply to ", strrep("a", 60L), "...."),
               fixed = TRUE)
  expect_lt(max(nchar(d$message)), 600)
  expect_lt(sum(nchar(d$message)), 600 * nrow(d))
  # A name of 64 characters is kept whole.
  name <- strrep("b", 64L)
  d <- ai_rows(ai_lines(paste("User-agent:", name), "Crawl-delay: 1",
                        "User-agent: __usage_ai-training", "Disallow: /"),
               "ai_training_token_stacked")
  expect_match(d$message, paste0("`User-agent: ", name, "` (line 1)"),
               fixed = TRUE)
  # The policy-token line's own name is elided too.
  token <- paste0("__usage_", strrep("c", 100L))
  d <- ai_rows(ai_lines("User-agent: *", paste("User-agent:", token),
                        "Disallow: /"), "ai_training_token_stacked")
  expect_match(d$message, paste0("^`User-agent: ", substr(token, 1L, 60L),
                                 "\\.\\.\\.` shares a group"))
})

test_that("a * line in the token's own segment is named over an earlier one", {
  d <- ai_rows(ai_lines("User-agent: *", "Crawl-delay: 1", "User-agent: *",
                        "User-agent: __usage_ai-training", "Disallow: /"),
               "ai_training_token_stacked")
  expect_identical(d$line, 4L)
  expect_match(d$message, paste0(
    "shares a group with `User-agent: *` (line 3)"
  ), fixed = TRUE)
  expect_match(d$message, "Bing's and Yandex's parsers join them too.",
               fixed = TRUE)
})

test_that("a cut body's last group is not taken as the file's last", {
  body <- paste0(
    "User-agent: __usage_ai-training\nDisallow: /\n",
    "Content-Signal: ai-train=no\nUser-agent: *\nDisallow: /private\n"
  )
  x <- validate_document_bytes(charToRaw(body)[1:72], "s", "supplied",
                               max_bytes = 72L, body_truncated = TRUE)
  d <- x$diagnostics
  expect_true("content_signal_directive" %in% d$code)
  expect_false("ai_training_group_extra_line" %in% d$code)
  # Read whole, the line heads the `*` group and is exempt too.
  expect_false("ai_training_group_extra_line" %in% ai_diags(body)$code)
  # Uncut, the same three lines end the file and the line warns.
  short <- substr(body, 1L, 72L)
  expect_true("ai_training_group_extra_line" %in% ai_diags(short)$code)
})

test_that("a near miss beside the exact token says the token line carries it", {
  d <- ai_rows(ai_lines("User-agent: __usage_ai-training",
                        "User-agent: __usage_ai_training", "Disallow: /"),
               "ai_training_token_near_miss")
  expect_identical(d$line, 2L)
  expect_no_match(d$message, "states no AI-training preference",
                  fixed = TRUE)
  expect_match(d$message, paste0(
    "so this line names no policy token; the group's ",
    "`User-agent: __usage_ai-training` line (line 1) carries the preference."
  ), fixed = TRUE)
  # Alone, the group states none.
  d <- ai_rows(ai_lines("User-agent: __usage_ai_training", "Disallow: /"),
               "ai_training_token_near_miss")
  expect_match(d$message, "so this group states no AI-training preference.",
               fixed = TRUE)
})
