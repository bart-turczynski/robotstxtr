# Many findings of one kind in one document: the per-line rows, and the one
# summary row that stands for them by default. Sources: the "Many rows of one
# code" section of ?robots_validate_text. The bodies are synthetic copies of
# the shapes that gave reports of hundreds to thousands of rows on
# 2026-12-06: an HTML page, a long list of query rules, prose, a long list of
# versioned crawler names, and many small groups beside a wildcard group.

# Each shape takes `n`, how many times its repeated part is written.
html_shape <- function(n) {
  k <- seq_len(n)
  paste(c(
    "<!DOCTYPE html>", "<html>",
    paste0("<p>paragraph</p>", k),
    paste0("<span style=\"color: c", k, "\">"),
    paste0("<div id", k, ">"),
    "</html>", ""
  ), collapse = "\n")
}

query_shape <- function(n) {
  k <- seq_len(n)
  paste(c(
    "User-agent: *", paste0("Disallow: /list", k, "/*?sort="),
    paste0("Disallow: /dup", k), paste0("Disallow: /dup", k), ""
  ), collapse = "\n")
}

prose_shape <- function(n) {
  k <- seq_len(n)
  paste(c(
    paste0("word", k), paste0("Note ", k, ": some words"), ""
  ), collapse = "\n")
}

agent_shape <- function(n) {
  paste(c(paste0("User-agent: Reader", letters[(seq_len(n) - 1L) %% 26L + 1L],
                 strrep("x", (seq_len(n) - 1L) %/% 26L), "/1.", seq_len(n)),
          "Disallow: /private", ""), collapse = "\n")
}

group_shape <- function(n) {
  name <- paste0("Reader", letters[(seq_len(n) - 1L) %% 26L + 1L],
                 strrep("x", (seq_len(n) - 1L) %/% 26L))
  paste(c(
    "User-agent: *", "Disallow: /search", "",
    paste0("User-agent: ", name, "\nDisallow: /own", seq_len(n),
           "/\nDisallow: /own", seq_len(n), "/\nDisallow: /*?page",
           seq_len(n), "\n")
  ), collapse = "\n")
}

shapes <- list(
  html = html_shape, query = query_shape, prose = prose_shape,
  agents = agent_shape, groups = group_shape
)

# Every column but `message` of every row, one row a line, for a snapshot.
# Each code's own wording is pinned by the test file that owns the code.
show_rows <- function(name, d) {
  d <- d[setdiff(names(d), "message")]
  cat(name, do.call(paste, c(unname(as.list(d)), sep = " | ")), sep = "\n")
}

test_that("per-line rows of each shape", {
  for (name in names(shapes)) {
    d <- robots_validate_text(shapes[[name]](12L), per_line = TRUE)$diagnostics
    expect_snapshot(show_rows(name, d))
    # Each repeated rule's message names its own earlier line.
    repeats <- d[d$code == "duplicate_rule", ]
    expect_identical(anyDuplicated(repeats$message), 0L)
    expect_false(anyNA(d$message))
  }
})

# `n` lines that are no directive, so one malformed_line row each.
bad_lines <- function(n) paste0("word", seq_len(n), "\n", collapse = "")

code_rows <- function(x, code) {
  x$diagnostics[x$diagnostics$code == code, , drop = FALSE]
}

facts <- function(x) {
  x$documents[setdiff(names(x$documents),
                      c("diagnostic_count", "warning_count", "error_count"))]
}

test_that("ten rows of one code stay, eleven become one", {
  ten <- robots_validate_text(bad_lines(10L))
  expect_identical(ten, robots_validate_text(bad_lines(10L), per_line = TRUE))
  expect_identical(nrow(code_rows(ten, "malformed_line")), 10L)

  one <- code_rows(robots_validate_text(bad_lines(11L)), "malformed_line")
  expect_identical(nrow(one), 1L)
  expect_identical(one$line, 1L)
  expect_identical(one$raw_text, "word1")
  # A second code after the dropped rows: the row names still run from 1.
  x <- robots_validate_text(paste0(bad_lines(11L), "Sitemap:\n"))
  expect_gt(nrow(x$diagnostics), 1L)
  expect_identical(attr(x$diagnostics, "row.names"),
                   seq_len(nrow(x$diagnostics)))
  expect_identical(one$severity, "error")
  expect_identical(one$message, paste(
    "Found on 11 lines: 1, 2, 3, 4, 5 and 6 more. Use `per_line = TRUE` for",
    "a row for each finding. The message for line 1: Active line is not a",
    "parseable key-value directive."
  ))
})

# `sizes[k]` crawlers stacked on group k, each with a later group of its own
# that repeats another of the group's rules, so each crawler loses another
# set of the `*` rules and draws a row of its own on the stack's first line.
stacked_body <- function(sizes) {
  agent <- paste0("Reader", letters[seq_len(sum(sizes))])
  stack <- rep(seq_along(sizes), sizes)
  paste(c(
    "User-agent: *", paste0("Disallow: /a", seq_along(agent)), "",
    vapply(seq_along(sizes), function(k) {
      paste0(paste0("User-agent: ", agent[stack == k], "\n", collapse = ""),
             "Disallow: /own", k, "\n")
    }, ""),
    paste0("User-agent: ", agent, "\nDisallow: /a", seq_along(agent), "\n")
  ), collapse = "\n")
}

test_that("a summary of more findings than lines gives both numbers", {
  code <- "wildcard_disallows_not_inherited"
  lead <- function(sizes) {
    body <- stacked_body(sizes)
    every <- code_rows(robots_validate_text(body, per_line = TRUE), code)
    expect_identical(nrow(every), as.integer(sum(sizes)))
    expect_length(unique(every$line), length(sizes))
    one <- code_rows(robots_validate_text(body), code)
    expect_identical(nrow(one), 1L)
    expect_identical(one$line, every$line[[1L]])
    expect_no_match(one$message, "\\bNA\\b")
    expect_true(endsWith(one$message, paste0(
      " Use `per_line = TRUE` for a row for each finding. The message for ",
      "line ", one$line, ": ", every$message[[1L]]
    )))
    sub(" Use `per_line.*", "", one$message)
  }
  # Twelve crawlers on one stack, then two on each of six, and five lines.
  expect_identical(lead(12L), "Found 12 times on 1 line: 15.")
  expect_identical(lead(rep(2L, 6L)), paste(
    "Found 12 times on 6 lines: 15, 19, 23, 27, 31 and 1 more."
  ))
  expect_identical(lead(c(4L, 2L, 2L, 2L, 2L)),
                   "Found 12 times on 5 lines: 15, 21, 25, 29 and 33.")
})

test_that("each shape gives at most two dozen rows at any size", {
  for (name in names(shapes)) {
    body <- shapes[[name]](300L)
    x <- robots_validate_text(body)
    every <- robots_validate_text(body, per_line = TRUE)
    d <- x$diagnostics
    expect_lte(nrow(d), 24L, label = name)
    expect_gte(nrow(every$diagnostics), 300L, label = name)
    # The same codes at the same severities, in the same order.
    kinds <- function(d) unique(paste(d$code, d$severity))
    expect_identical(kinds(d), kinds(every$diagnostics), label = name)
    expect_identical(facts(x), facts(every), label = name)
    expect_identical(x$documents$diagnostic_count, nrow(d), label = name)
    # Each summary row counts its lines and names the first five of them.
    for (i in which(startsWith(d$message, "Found "))) {
      at <- every$diagnostics$line[
        paste(every$diagnostics$code, every$diagnostics$severity) ==
          paste(d$code[[i]], d$severity[[i]])
      ]
      expect_identical(d$line[[i]], min(at), label = name)
      expect_true(startsWith(d$message[[i]], paste0(
        "Found on ", length(at), " lines: ", toString(sort(at)[1:5]), " and ",
        length(at) - 5L, " more. Use `per_line = TRUE`"
      )), label = paste(name, d$code[[i]]))
    }
  }
})

test_that("two severities of one code are counted apart", {
  # A group that drops a `*` Disallow gets a warning, or an info where its
  # own `Allow: /` shows the opening is meant (?robots_validate_text).
  name <- paste0("reader", letters[1:15])
  body <- paste0(
    "User-agent: *\nDisallow: /a\n\n",
    paste0("User-agent: ", name, "\n",
           rep(c("Allow: /\n", "Disallow: /own"), c(3L, 12L)),
           c(rep("", 3L), paste0(1:12, "\n")), "\n", collapse = "")
  )
  code <- "wildcard_disallows_not_inherited"
  every <- code_rows(robots_validate_text(body, per_line = TRUE), code)
  rows <- code_rows(robots_validate_text(body), code)
  counts <- table(every$severity)
  expect_length(counts, 2L)
  expect_setequal(rows$severity, names(counts))
  few <- names(counts)[counts <= 10L]
  expect_identical(rows$message[rows$severity %in% few],
                   every$message[every$severity %in% few])
  expect_identical(
    robots_validate_text(body)$documents$validation_status,
    robots_validate_text(body, per_line = TRUE)$documents$validation_status
  )
})

test_that("rows about the whole document stand beside a summary row", {
  # One group naming 150 crawlers that each have a group of their own is too
  # much work for the limited checks (?robots_validate_full): each that stops
  # gives its own row, with no line.
  k <- seq_len(150L)
  name <- paste0("bot", letters[(k - 1L) %% 26L + 1L],
                 strrep("x", (k - 1L) %/% 26L))
  body <- paste0(
    bad_lines(12L), paste0("User-agent: ", name, "\n", collapse = ""),
    paste0("Disallow: /d", k, "$\nDisallow: /e", k, "/\n", collapse = ""),
    "\n", paste0("User-agent: ", name, "\nDisallow: /z", k, "\n",
                 collapse = "\n")
  )
  x <- robots_validate_text(body)
  every <- robots_validate_text(body, per_line = TRUE)
  expect_identical(nrow(code_rows(x, "malformed_line")), 1L)
  stopped <- code_rows(x, "rule_check_stopped")
  expect_gte(nrow(stopped), 2L)
  expect_true(all(is.na(stopped$line)))
  expect_identical(stopped$message,
                   code_rows(every, "rule_check_stopped")$message)
})

unicode_body <- function(n, after = character()) {
  paste(c("User-agent: *", paste0("Disallow: /a​b", seq_len(n)), after,
          ""), collapse = "\n")
}

test_that("Unicode advisories stop at 100 per-line rows", {
  every <- robots_validate_text(unicode_body(150L), per_line = TRUE)
  d <- code_rows(every, "rule_invisible_character")
  expect_identical(d$line, 2:101)
  expect_match(d$message[[100L]], "50 more were not reported.", fixed = TRUE)
  expect_no_match(d$message[-100L], "were not reported")
})

test_that("the summary counts the Unicode findings past the limit", {
  x <- robots_validate_text(unicode_body(150L))
  one <- code_rows(x, "rule_invisible_character")
  expect_identical(one$line, 2L)
  expect_match(one$message, paste(
    "Found on 150 lines: 2, 3, 4, 5, 6 and 145 more. Use `per_line = TRUE`",
    "for a row for each of the first 100. The message for line 2: "
  ), fixed = TRUE)
  expect_match(one$message, paste(
    "Unicode advisories stop at 100 rows per document; 50 more were not",
    "reported."
  ), fixed = TRUE)
  # The Yandex rows have no such limit, and their summary says nothing of it.
  yandex <- code_rows(x, "yandex_rule_inert_unicode")
  expect_match(yandex$message, "Found on 150 lines: 2, 3, 4, 5, 6 and 145",
               fixed = TRUE)
  expect_no_match(yandex$message, "were not reported")

  # A second advisory code holds the last row kept: the note stays on it.
  body <- unicode_body(97L, paste0("Disallow: /�", 1:8))
  x <- robots_validate_text(body)
  kept <- code_rows(x, "rule_replacement_character")
  expect_identical(nrow(kept), 3L)
  expect_match(kept$message[[3L]], "5 more were not reported.", fixed = TRUE)
  one <- code_rows(x, "rule_invisible_character")
  expect_match(one$message, "^Found on 97 lines: ")
  expect_no_match(one$message, "were not reported")
})

# The default report of `body` (text or bytes) has one row of `code`, which
# gives whole the message of the first row holding each of `texts`. No such
# row is the first line's, and no other message is given but that line's.
expect_carried <- function(body, code, texts, severity = NULL) {
  label <- paste(code, texts[[1L]])
  every <- code_rows(robots_validate_text(body, per_line = TRUE), code)
  one <- code_rows(robots_validate_text(body), code)
  if (!is.null(severity)) {
    every <- every[every$severity == severity, ]
    one <- one[one$severity == severity, ]
  }
  every <- every[order(every$line), ]
  expect_gt(nrow(every), 10L, label = label)
  expect_identical(nrow(one), 1L, label = label)
  at <- vapply(texts, function(text) {
    match(TRUE, grepl(text, every$message, fixed = TRUE))
  }, 0L, USE.NAMES = FALSE)
  expect_false(anyNA(at), label = label)
  expect_true(all(at > 1L), label = label)
  at <- sort(unique(c(1L, at)))
  expect_identical(
    sub("^.*? for a row for each finding[.] ", "", one$message, perl = TRUE),
    paste0(ifelse(duplicated(every$line[at]), "Another", "The"),
           " message for line ", every$line[at], ": ", every$message[at],
           collapse = " "),
    label = label
  )
}

# `n` groups of one crawler each, with `rules` (recycled) as their lines.
named_groups <- function(n, rules, names = paste0("Reader", letters[1:n])) {
  paste0("User-agent: ", names, "\n", rules, "\n\n", collapse = "")
}

test_that("a statement given once per document survives in the summary", {
  expect_carried(
    paste0("User-agent: Googlebot/2.1\n",
           paste0("User-agent: Foo", LETTERS[1:11], " Bot\n", collapse = ""),
           "Disallow: /x\n"),
    "user_agent_cut", "so a reader that holds to it ignores this line", "info"
  )
  expect_carried(
    paste0(named_groups(12L, paste0("Disallow: /q", 1:12, "/")),
           "User-agent: *\nDisallow: /x/\n"),
    "rule_slash_split", "so Claude-User may fetch '/x/'"
  )
})

test_that("statements about a crawler on some cut lines survive", {
  expect_carried(
    paste0("User-agent: *\nDisallow: /a\n\n",
           paste0("User-agent: Googlebot Image", 1:11, "\n", collapse = ""),
           "User-agent: ClaudeBot/1.0\nUser-agent: ClaudeBot/2.0\n",
           "User-agent: Googlebot Im\u0430ge\n",
           "User-agent: Foo\u0430\nUser-agent: Foo\u00a0x\n",
           "User-agent: Mozilla/5.0 (compatible; Storebot-Google/1.0)\n",
           "User-agent: *bot\nUser-agent: \u200bAdsBot-Google\n",
           "User-agent: \"*\"\nDisallow: /x\n"),
    "user_agent_cut",
    c("ClaudeBot compares the whole value",
      "which no byte compare matches to this value",
      "so a reader that holds to it ignores this line",
      "Bing and Yandex may read this value differently",
      "It names `Storebot-Google`",
      "Google does not read this line as `User-agent: *`",
      "If this line was meant as `AdsBot-Google`"),
    "warning"
  )
  # A browser-style value has a wording for each kind of crawler it names.
  browser <- function(name) {
    paste0("User-agent: Mozilla/5.0 (compatible; ", name, ")\n",
           collapse = "")
  }
  expect_carried(
    paste0(browser(sprintf("Storebot-Google/%d", 1:11)),
           browser(sprintf("%s/2.0;\u00a0x",
                           c("Storebot-Google", "bingbot", "Googlebot"))),
           "User-agent: Googlebot\nDisallow: /x\n"),
    "user_agent_cut",
    c("Bing and Yandex may read this value differently",
      "The package's Bing matcher compares the whole value",
      "It names `Googlebot`"),
    "warning"
  )
  expect_carried(
    paste0(named_groups(11L, "Disallow: /a", rep("__usage_ai_training", 11L)),
           named_groups(1L, "Disallow: /b", "__usage_ai-training/1.0")),
    "ai_training_token_near_miss", "Google's matcher still reads it as"
  )
  expect_carried(
    paste0(named_groups(1L, paste0(
      paste0("Disallow: /d", 1:11, "\n", collapse = ""),
      paste0("Disallow: /d", 1:11, "\n", collapse = "")
    )), named_groups(2L, "Disallow: /z", c("Foo One", "Foo Two"))),
    "duplicate_rule", "only for Google's matcher"
  )
})

test_that("statements on cut lines that are no warning survive", {
  expect_carried(
    paste0(paste0("User-agent: Reader/", 1:11, "\n", collapse = ""),
           "User-agent: Googlebot/2.1\nUser-agent: 1bot\n",
           "User-agent: Mozilla/5.0 (compatible; bingbot/2.0)\n",
           "User-agent: Mozilla/5.0 (compatible; Googlebot/2.1)\n",
           "Disallow: /x\n\nUser-agent: *\nUser-agent: Foo Bot\n",
           "Disallow: /y\n"),
    "user_agent_cut",
    c("so nothing changes for that crawler", "names no crawler for Google's",
      "The package's Bing matcher compares the whole value",
      "probably the crawler token meant", "still gets this group"),
    "info"
  )
})

test_that("statements about Claude-User on some Allow lines survive", {
  expect_carried(
    named_groups(12L, paste0("Disallow: /p", 1:12, "\nAllow: /p", 1:12, "/"),
                 c(paste0("Reader", letters[1:11]), "Claude-User")),
    "rule_slash_split", "so this Allow does not open '/p12/' for it"
  )
})

test_that("statements on what an engine does with a key survive", {
  expect_carried(
    paste0("User-agent: *\n", paste0("Zebra", 1:11, ": x\n", collapse = ""),
           "Dsallow: /a\nDsallow: /b\n\u00a0Disallow: /c\nUsr-agent: x\n",
           "\u00a0User-agent: y\n\u00a0Sitemap: https://e.example/s.xml\n",
           "Disallow: /d\n"),
    "unknown_directive",
    c("so no engine applies this rule.", "so Google does not apply this rule.",
      "resembles `User-agent`", "this is a User-agent line",
      "Google does not read it as Sitemap.")
  )
  expect_carried(
    paste0("User-agent: *\n",
           paste0("Allow-x: /a", 1:11, "\n", collapse = ""),
           "Disallow-x: /b\nDisallow-x: /c\nDisallow-x: /b\nDisallow-x: c\n",
           "User-agent-x: Foo\nDisallow: /d\n"),
    "accepted_directive_prefix",
    c("Google applies it as `Disallow: /b`", "It has no effect now",
      "so it matches no path", "for Google this line is a User-agent line")
  )
  bom <- "\ufeff"
  expect_carried(
    paste0("User-agent: *\n",
           paste0(bom, "Disallow: /a", 1:11, "\n", collapse = ""),
           bom, "# note\n", bom, "User-agent: x\nDisallow: /d\n"),
    "misplaced_byte_order_mark",
    c("is read as an active line", "the parser starts no group here")
  )
  expect_carried(
    paste0("User-agent: *\n", strrep(paste0(bom, "# note\n"), 11L), bom,
           "Disallow: /a\n"),
    "misplaced_byte_order_mark", "This Disallow line is not read."
  )
  expect_carried(
    paste0("User-agent: *\n",
           paste0("Disallow: /a", 1:11, " Allow: /b\n", collapse = ""),
           "Sitemap: https://e.example/s.xml Allow: /b\n",
           "User-agent: Foo Allow: /b\nUser-agent: Bar Allow: /b\n",
           "User-agent: * Allow: /b\nUser-agent: Googlebot Image Allow: /b\n",
           "Disallow: /d\n"),
    "directive_in_value",
    c("as the sitemap URL.", "Google joins the User-agent line after it",
      "Google reads this line as `User-agent: *`.",
      "so that Google crawler follows this group")
  )
})

test_that("statements on what an engine does with a value survive", {
  expect_carried(
    paste0("User-agent: *\n", strrep("Disallow:\n", 11L),
           "User-agent: Foo\nDisallow:\nUser-agent: Bar\nDisallow:\n"),
    "allow_all_disallow", "The crawlers this group names follow it"
  )
  expect_carried(
    paste0("User-agent: *\n",
           paste0("Disallow: /%7Ea", 1:11, "\n", collapse = ""),
           "Disallow: /a/%2E%2E/b\n"),
    "rule_escaped_unreserved", "curl/libcurl 8.13.0 and later remove it"
  )
  expect_carried(
    paste0("User-agent: *\n",
           paste0("Disallow: /%zz", 1:11, "\n", collapse = ""),
           "Disallow: /b%\nDisallow: /c%a\nDisallow: /%name%/\n"),
    "rule_invalid_percent_escape",
    c("cut short by a '*'", "A lower-case hex digit there",
      "looks like an unfilled template placeholder")
  )
  # A NUL ends a line on Google only.
  expect_carried(
    c(charToRaw(paste0("User-agent: *\n", strrep("Allow:\n", 11L), "Allow:")),
      as.raw(0x00), charToRaw("/x\n")),
    "empty_rule_value", "The first NUL ends this line"
  )
  expect_carried(
    c(charToRaw("User-agent: *\n"),
      rep(c(charToRaw("Disallow: /"), as.raw(c(0xe9, 0x0a))), 11L),
      charToRaw("Disallow: /a"), as.raw(c(0x00, 0xe9, 0x0a))),
    "invalid_utf8", "ends the line at the NUL and never reads them"
  )
  license <- "License: https://e.example/l.xml\n"
  expect_carried(
    paste0(strrep(license, 11L), "User-agent: *\n", license, license,
           "Disallow: /a\n\nUser-agent:\n", license, "Disallow: /b\n"),
    "rsl_license_directive",
    c("only to the crawlers that select the group on line 12",
      "so no crawler selects that group"), "info"
  )
})

test_that("statements about the crawlers of some groups survive", {
  star <- paste0("User-agent: *\n",
                 paste0("Allow: /a", 1:14, "\n", collapse = ""), "\n")
  expect_carried(
    paste0(star, named_groups(
      14L, paste0(rep(c("Disallow: /own\n", "Disallow: /\n"), c(13L, 1L)),
                  c(paste0("Allow: /a", 1:13), "")),
      c(paste0("Reader", letters[1:11]), "AdsBot-Google", "Foo Bot", "Zed")
    )),
    "wildcard_rules_not_inherited",
    c("Google's special-case crawlers",
      "Google's matcher reads only a product token from",
      "may be meant as exceptions")
  )
  expect_carried(
    paste0(sub("Allow", "Disallow", star, fixed = TRUE),
           "User-agent: *\nDisallow: /b\n\n",
           named_groups(13L, rep(c("Disallow: /own", "Allow: /z"),
                                 c(12L, 1L)),
                        c(paste0("Reader", letters[1:11]), "Foo Bot", "Zed"))),
    "wildcard_disallows_not_inherited",
    c("Google's matcher reads only a product token from",
      "so it blocks nothing for it")
  )
  expect_carried(
    paste0("User-agent: *\nDisallow: /b\n\n",
           named_groups(12L, "Disallow: /\nAllow: /b/c",
                        c(paste0("Reader", letters[1:11]), "Foo Bot"))),
    "allow_reopens_wildcard_disallow",
    "Google's matcher reads only a product token from"
  )
  expect_carried(
    named_groups(13L, rep(c("Disallow: /\nDisallow:",
                            "Disallow: /\nDisallow: /x\nDisallow:",
                            "Disallow: /\nDisallow:"), c(11L, 1L, 1L)),
                 c(paste0("Reader", letters[1:12]), "Foo Bot")),
    "empty_disallow_with_full_block",
    c("every path that no longer `Disallow` matches",
      "Google's matcher reads only a product token from")
  )
})

test_that("the note on a cut value survives on joined lines", {
  cut <- "Google's matcher reads only a product token from"
  names <- c(paste0("Reader", letters[1:12]), "Foo Bot")
  agents <- paste0("User-agent: ", names)
  gap <- c(user_agent_joined_across_directive =
             "\nSitemap: https://e.example/s.xml\n",
           user_agent_joined_across_blank = "\n\n")
  for (code in names(gap)) {
    expect_carried(paste0(paste(agents, collapse = gap[[code]]),
                          "\nDisallow: /x\n"), code, cut)
  }
  expect_carried(
    paste0("User-agent: __usage_x", gap[[1L]], agents, "\nDisallow: /x",
           seq_along(agents), "\n\n", collapse = ""),
    "ai_training_token_stacked", cut
  )
})

test_that("the note on groups only Google and Bing merge survives", {
  expect_carried(
    paste0(named_groups(11L, "Disallow: /c\nAllow: */x/"),
           named_groups(2L, c("Disallow: /c", "Allow: */x/"),
                        c("Foo/1", "Foo/2"))),
    "allow_reopens_through_query", "Google and Bing cut a User-agent value"
  )
})

test_that("a message that differs only by line is not repeated", {
  one <- code_rows(robots_validate_text(query_shape(12L)), "duplicate_rule")
  expect_length(strsplit(one$message, "message for line",
                         fixed = TRUE)[[1L]], 2L)
})

test_that("edge inputs keep valid text and the same document facts", {
  nul <- unlist(lapply(1:12, function(k) c(charToRaw("a"), as.raw(0x00),
                                           as.raw(0x0a))))
  bad <- unlist(lapply(1:12, function(k) c(charToRaw("Disallow: /"),
                                           as.raw(c(0xe9, 0x0a)))))
  latin1 <- paste0("Disallow: /caf\xe9", 1:12, "\n", collapse = "")
  Encoding(latin1) <- "latin1"
  bodies <- list(empty = "", nul = nul, invalid = bad, latin1 = latin1)
  code <- c(nul = "nul_byte", invalid = "invalid_utf8",
            latin1 = "yandex_rule_inert_unicode")
  for (name in names(bodies)) {
    x <- robots_validate_text(bodies[[name]])
    every <- robots_validate_text(bodies[[name]], per_line = TRUE)
    expect_identical(facts(x), facts(every), label = name)
    expect_true(all(validUTF8(x$diagnostics$raw_text)), label = name)
    expect_true(all(validUTF8(x$diagnostics$message)), label = name)
    if (name %in% names(code)) {
      one <- code_rows(x, code[[name]])
      expect_identical(nrow(one), 1L, label = name)
      expect_identical(
        one$raw_text, code_rows(every, code[[name]])$raw_text[[1L]],
        label = name
      )
    }
  }
  # A compressed body is not read as lines, so both give its one row.
  gzip <- as.raw(c(0x1f, 0x8b, 0x08, 0x00))
  expect_identical(robots_validate_text(gzip),
                   robots_validate_text(gzip, per_line = TRUE))
})

test_that("500 KB of malformed lines give one row within the time limit", {
  body <- paste(rep("word word word word word word word word", 12800L),
                collapse = "\n")
  setTimeLimit(elapsed = 15, transient = TRUE)
  on.exit(setTimeLimit(elapsed = Inf, transient = TRUE), add = TRUE)
  x <- robots_validate_text(body)
  setTimeLimit(elapsed = Inf, transient = TRUE)
  expect_identical(nrow(code_rows(x, "malformed_line")), 1L)
  expect_identical(x$documents$malformed_lines, 12800L)
})

test_that("text, full and URL validation agree, destinations included", {
  body <- bad_lines(40L)
  # example.com/robots.txt moves to example.net's home page, a second page of
  # the same lines, so example.net's own robots.txt is read as well.
  local_fake_ssrfr(fake_router(list(
    "http://example.com/robots.txt" = fake_moved("http://example.net/"),
    "http://example.net/" = fake_page(body),
    "http://example.net/robots.txt" = fake_page(body)
  ))$handler)
  keep <- c("line", "severity", "code", "directive", "raw_text", "message")
  bad <- function(d) {
    out <- d[d$code == "malformed_line", keep]
    rownames(out) <- NULL
    out
  }
  for (per_line in c(FALSE, TRUE)) {
    text <- robots_validate_text(body, per_line = per_line)$diagnostics
    full <- robots_validate_full(body, per_line = per_line)$diagnostics
    url <- robots_validate_url("http://example.com/page",
                               destination_robots = TRUE,
                               per_line = per_line)
    expect_identical(nrow(bad(text)), if (per_line) 40L else 1L)
    expect_identical(bad(full), bad(text))
    expect_identical(bad(url$diagnostics), bad(text))
    expect_identical(bad(url$destination_diagnostics), bad(text))
    expect_identical(url$documents$diagnostic_count, nrow(url$diagnostics))
  }
})

test_that("a body cut at max_bytes is summarized too", {
  body <- charToRaw(bad_lines(40L))
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = body)
  })
  x <- robots_validate_url("https://a.example/page", max_bytes = 120L)
  expect_true(x$documents$body_truncated)
  expect_true("body_truncated" %in% x$diagnostics$code)
  one <- code_rows(x, "malformed_line")
  expect_identical(nrow(one), 1L)
  expect_match(one$message, paste0("^Found on ", x$documents$malformed_lines,
                                   " lines: "))
})

test_that("robots_inspect_user_agents() keeps a row per line", {
  body <- agent_shape(12L)
  expect_identical(robots_inspect_user_agents(body)$diagnostics,
                   robots_validate_text(body, per_line = TRUE)$diagnostics)
})

test_that("`per_line` must be one logical value", {
  for (bad in list(NA, "yes", 1, c(TRUE, FALSE), NULL)) {
    expect_error(robots_validate_text("", per_line = bad),
                 class = "robotstxtr_invalid_per_line")
    expect_error(robots_validate_full("", per_line = bad),
                 class = "robotstxtr_invalid_per_line")
    expect_error(robots_validate_url("https://a.example/", per_line = bad),
                 class = "robotstxtr_invalid_per_line")
  }
})
