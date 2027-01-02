# An empty User-agent line directly below a rule with a value ends a `*` group
# for Bingbot. No row may advise a change of the line above that moves rules to
# another group. What each advice would do is put to robots_evaluate_text_v1().

skip_on_cran()

ba_body <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

ba_rows <- function(lines, at) {
  d <- robots_validate_text(ba_body(lines))$diagnostics
  d[d$line %in% at, , drop = FALSE]
}

ba_decision <- function(lines, path = "/private", token = "bingbot") {
  robots_evaluate_text_v1(ba_body(lines), paste0("https://example.test", path),
                          token, reader = "bing")$results$url_decision
}

ba_note <- paste(
  "An empty User-agent line can end a * group for Bingbot, so check what",
  "Bingbot reads before editing this file."
)

test_that("a repeated line that keeps the group open is not one to delete", {
  for (key in c("DisallowOther", "disallowother")) {
    lines <- c("User-agent: *", "Disallow: /a", paste0(key, ": /a"),
               "User-agent:", "Disallow: /private")
    expect_identical(ba_decision(lines), "disallow")
    expect_identical(ba_decision(lines[-3L]), "allow")
    row <- ba_rows(lines, 3L)
    row <- row[startsWith(row$code, "accepted_directive_prefix_"), ]
    expect_match(row$message, ba_note, fixed = TRUE)
    expect_no_match(row$message, "Delete the line", fixed = TRUE)
  }
  # A line that blocks more than any other gets the same note.
  lines <- c("User-agent: *", "Disallow: /a", "DisallowOther: /b",
             "User-agent:", "Disallow: /private")
  for (changed in list(lines[-3L], replace(lines, 3L, "Disallow: /b"))) {
    expect_identical(ba_decision(changed), "allow")
  }
  row <- ba_rows(lines, 3L)
  expect_identical(row$code, "accepted_directive_prefix_live")
  expect_match(row$message, ba_note, fixed = TRUE)
  expect_no_match(row$message, "delete|in its place")
  # The same caution applies throughout the file.
  for (last in list(character(), "Crawl-delay: 5", "Disallow: /private")) {
    lines <- c("User-agent: *", "Disallow: /a", "DisallowOther: /a",
               "Crawl-delay: 5", "User-agent:", last)
    expect_match(ba_rows(lines, 3L)$message, ba_note, fixed = TRUE)
  }
  # A space after the colon or a named group keeps the advice.
  for (lines in list(
    c("User-agent: *", "Disallow: /a", "DisallowOther: /a", "User-agent: ",
      "Disallow: /private"),
    c("User-agent: bingbot", "Disallow: /a", "DisallowOther: /a",
      "User-agent:", "Disallow: /private")
  )) {
    expect_identical(ba_decision(lines), ba_decision(lines[-3L]))
    expect_match(paste(ba_rows(lines, 3L)$message, collapse = " "),
                 "Delete the line", fixed = TRUE)
  }
})

test_that("a repeated rule that ends the group is not called idle", {
  lines <- c("User-agent: *", "Disallow: /", "Crawl-delay: 5", "Disallow: /",
             "", "# a comment", "User-agent:", "Allow: /private")
  expect_identical(ba_decision(lines), "disallow")
  expect_identical(ba_decision(lines[-4L]), "allow")
  expect_match(ba_rows(lines, 4L)$message, ba_note, fixed = TRUE)
  # Without the line between, the first rule ends the group just as well.
  expect_identical(ba_decision(lines[-3L]), ba_decision(lines[-c(3L, 4L)]))
  expect_true("duplicate_rule" %in% ba_rows(lines[-3L], 3L)$code)
  # Two repeats: one of them has to stay.
  lines <- c("User-agent: *", "Disallow: /", "Crawl-delay: 5", "Disallow: /",
             "Disallow: /", "User-agent:", "Allow: /private")
  expect_identical(ba_decision(lines[-4L]), "disallow")
  expect_identical(ba_decision(lines[-5L]), "disallow")
  expect_identical(ba_decision(lines[-(4:5)]), "allow")
  row <- ba_rows(lines, 4:5)
  row <- row[row$code == "duplicate_rule", ]
  expect_identical(row$line, 4:5)
  expect_match(row$message, ba_note, fixed = TRUE)
  expect_no_match(row$message, "no effect|in its place")
})

test_that("a file only Bing's crawlers group apart is said to be that", {
  lines <- c("User-agent: *", "User-agent: *", "Disallow: /a", "User-agent:",
             "Disallow: /x")
  row <- ba_rows(lines, 2L)
  row <- row[row$code == "user_agent_duplicate_in_group", ]
  expect_match(row$message, ba_note, fixed = TRUE)
  expect_no_match(row$message, "field name", fixed = TRUE)
})

test_that("AI-training notes carry the Bing caution when a bare line applies", {
  cs <- c("User-agent: *", "Disallow: /a", "Content-Signal: ai-train=no",
          "User-agent:", "Disallow: /private")
  expect_identical(ba_decision(cs), "disallow")
  expect_identical(
    ba_decision(replace(cs, 3L, "User-agent: __usage_ai-training")), "allow"
  )
  row <- ba_rows(cs, 3L)
  expect_identical(row$code, "content_signal_directive")
  expect_match(row$message, ba_note, fixed = TRUE)

  prefix <- c("User-agent: *", "Disallow: /a", "DisallowAITraining: no",
              "User-agent:", "Disallow: /private")
  row <- ba_rows(prefix, 3L)
  row <- row[row$code == "accepted_directive_prefix", ]
  expect_identical(nrow(row), 1L)
  expect_match(row$message, ba_note, fixed = TRUE)

  # A prefix-state row already has the caution once.
  state <- c("User-agent: *", "Disallow: /a", "DisallowAITraining: /a",
             "User-agent:", "Disallow: /private")
  row <- ba_rows(state, 3L)
  row <- row[row$code == "accepted_directive_prefix_redundant", ]
  expect_length(gregexpr(ba_note, row$message, fixed = TRUE)[[1L]], 1L)

  # Without a bare User-agent line the text stays unchanged.
  cs_plain <- paste0(
    "Content-Signal comes from an expired Internet-Draft and ",
    "no crawler operator documents honoring it; for an ",
    "AI-training preference use a separate ",
    "`User-agent: __usage_ai-training` group, not stacked ",
    "under another User-agent line."
  )
  expect_identical(ba_rows(cs[-4L], 3L)$message, cs_plain)
  expect_identical(ba_rows(replace(cs, 4L, "User-agent: "), 3L)$message,
                   cs_plain)
  row <- ba_rows(prefix[-4L], 3L)
  row <- row[row$code == "accepted_directive_prefix", ]
  expect_identical(
    row$message,
    paste(
      "Google reads key `DisallowAITraining` as Disallow (prefix match), so",
      "for Google this line is a Disallow rule; RFC 9309 defines no such",
      "record. Its value does not start with `/` or `*`, so it matches no",
      "path. Bing and Yandex may read this line differently. No crawler",
      "operator documents a `DisallowAITraining` directive. For an AI-training",
      "opt-out, use a separate `User-agent: __usage_ai-training` group, not",
      "stacked under another User-agent line."
    )
  )
})

test_that("a tied Disallow with a bare line uses neutral wording", {
  lines <- c("User-agent: *", "Allow: /a", "Crawl-delay: 5", "Disallow: /a",
             "User-agent:", "Disallow: /private")
  expect_identical(ba_decision(lines), "allow")
  expect_identical(ba_decision(lines[-4L]), "disallow")
  row <- ba_rows(lines, 4L)
  expect_identical(row$code, "disallow_tied_by_allow")
  expect_no_match(row$message, "never takes effect", fixed = TRUE)
  expect_match(row$message, ba_note, fixed = TRUE)
  expect_identical(
    row$message,
    paste(
      "The Allow on line 2 has the identical pattern, and Allow wins ties",
      "(RFC 9309 section 2.2.2).", ba_note
    )
  )

  # Without a bare User-agent line the text stays unchanged.
  tied_plain <- paste(
    "Disallow never takes effect: the Allow on line 2 has the identical",
    "pattern, and Allow wins ties (RFC 9309 section 2.2.2)."
  )
  expect_identical(ba_rows(lines[-5L], 4L)$message, tied_plain)
  expect_identical(ba_rows(replace(lines, 5L, "User-agent: "), 4L)$message,
                   tied_plain)
  root <- c("User-agent: *", "Allow: /", "Crawl-delay: 5", "Disallow: /",
            "User-agent:", "Disallow: /private")
  expect_no_match(ba_rows(root, 4L)$message, "never takes effect",
                  fixed = TRUE)
  expect_match(ba_rows(root, 4L)$message, ba_note, fixed = TRUE)
  expect_identical(
    ba_rows(root[-5L], 4L)$message,
    paste(
      "Disallow never takes effect: the Allow on line 2 has the identical",
      "pattern, and Allow wins ties (RFC 9309 section 2.2.2).",
      "With Allow: / this Disallow: / blocks nothing."
    )
  )
})

test_that("the bare lines are those at which the matcher ends a group", {
  # For each line above and each empty line: does /b stay in the group?
  above <- c("Disallow: /a", "Disallow:", "Allow: /a", "AllowAITraining: /a",
             "Disallow /x:/a", "Disallow /a", "AllowOther: /a", "Foo: /a",
             "Crawl-delay: 5", "Foobar", ": /a", "Disallow: /\u00e9")
  bare <- c("User-agent:", " user-agent :", "User-agent: ", "User-agent:#",
            "Useragent:", "User agent:", "User-agent")
  for (agent in c("User-agent: *", "User-agent: bingbot")) {
    for (line in above) {
      for (empty in bare) {
        lines <- c(agent, "Disallow: /c", line, "", empty, "Disallow: /b")
        bytes <- charToRaw(enc2utf8(ba_body(lines)))
        found <- bing_bare_lines(bing_parse_inventory(list(bytes),
                                                      "bingbot")[[1L]],
                                 google_body_split(bytes))
        expect_identical(5L %in% bing_bare_ends(found),
                         ba_decision(lines, "/b") == "allow",
                         info = paste(agent, line, empty, sep = " | "))
      }
    }
  }
})
