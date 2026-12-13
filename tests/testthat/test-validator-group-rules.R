# Validator group-structure contracts: missing/empty User-agent, orphan rules,
# duplicate/repeated/identical groups, stacked-group joins across blank or
# non-rule lines, wildcard inheritance, and partial agent-family coverage.

vg_case <- function(body, code, line = NULL) {
  d <- robots_validate_text(body)$diagnostics
  rows <- d[d$code == code, , drop = FALSE]
  expect_gt(nrow(rows), 0L, label = code)
  expect_true(all(nzchar(rows$message, keepNA = TRUE)), label = code)
  expect_true(all(validUTF8(rows$message)), label = code)
  expect_false(anyNA(rows$severity), label = code)
  if (!is.null(line)) {
    expect_true(all(line %in% rows$line), label = code)
  }
  rows
}

test_that("missing, empty and orphan User-agent diagnostics trigger cleanly", {
  vg_case("Disallow: /orphan\n", "missing_user_agent")
  vg_case("User-agent:\nDisallow: /x\n", "empty_user_agent", line = 1L)
  vg_case("Disallow: /orphan\nUser-agent: *\nAllow: /\n",
          "rule_without_user_agent", line = 1L)
})

test_that("duplicate, repeated and same-rules group diagnostics fire", {
  vg_case(
    "User-agent: FooBot\nUser-agent: FooBot\nDisallow: /a\n",
    "user_agent_duplicate_in_group", line = 2L
  )
  vg_case(
    "User-agent: FooBot\nDisallow: /a\n\nUser-agent: FooBot\nDisallow: /b\n",
    "user_agent_repeated_group", line = 4L
  )
  vg_case(
    paste0(
      "User-agent: BotA\nDisallow: /x\n\n",
      "User-agent: BotB\nDisallow: /x\n"
    ),
    "user_agent_groups_same_rules"
  )
})

test_that("stacked User-agent joins across blank or non-rule lines are noted", {
  vg_case(
    "User-agent: BotA\n\nUser-agent: BotB\nDisallow: /x\n",
    "user_agent_joined_across_blank"
  )
  vg_case(
    paste0(
      "User-agent: BotA\n",
      "Sitemap: https://example.com/s.xml\n",
      "User-agent: BotB\n",
      "Disallow: /x\n"
    ),
    "user_agent_joined_across_directive"
  )
})

test_that("wildcard inheritance and partial family coverage diagnostics fire", {
  # Named group does not inherit * disallows or rules.
  vg_case(
    paste0(
      "User-agent: *\nDisallow: /secret\n\n",
      "User-agent: FooBot\nAllow: /pub\n"
    ),
    "wildcard_disallows_not_inherited"
  )
  vg_case(
    paste0(
      "User-agent: *\nAllow: /pub\nDisallow: /secret\n\n",
      "User-agent: FooBot\nDisallow: /other\n"
    ),
    "wildcard_rules_not_inherited"
  )
  # Blocking one crawler in an AI/search family while leaving siblings open.
  vg_case(
    "User-agent: GPTBot\nDisallow: /\n",
    "agent_family_partial"
  )
})

test_that("multi-rule group fixture emits sorted unique (code, line) rows", {
  body <- paste0(
    "Disallow: /orphan\n",
    "User-agent: FooBot\n",
    "User-agent: FooBot\n",
    "Disallow: /a\n\n",
    "User-agent: FooBot\n",
    "Disallow: /b\n"
  )
  d <- robots_validate_text(body)$diagnostics
  key <- paste(d$code, d$line, sep = ":")
  expect_identical(key[duplicated(key)], character())
  got <- d[order(d$code, d$line, method = "radix"), c("code", "line")]
  rownames(got) <- NULL
  want <- data.frame(
    code = c(
      "rule_without_user_agent",
      "user_agent_duplicate_in_group",
      "user_agent_repeated_group"
    ),
    line = c(1L, 3L, 6L),
    stringsAsFactors = FALSE
  )
  expect_identical(got, want)
})

# A body of `lines`, as raw bytes, behind the `lead` bytes. EF BB BF is the
# UTF-8 byte-order mark.
vg_bom <- as.raw(c(0xef, 0xbb, 0xbf))
vg_body <- function(lines, lead = vg_bom, end = "\n") {
  c(lead, charToRaw(paste(c(lines, ""), collapse = end)))
}
vg_rows <- function(body, code) {
  d <- robots_validate_text(body)$diagnostics
  d <- d[d$code == code, , drop = FALSE]
  rownames(d) <- NULL
  d
}
vg_dup <- "user_agent_duplicate_in_group"
vg_rep <- "user_agent_repeated_group"
vg_dup_lines <- c("User-agent: bingbot", "User-agent: BingBot",
                  "Disallow: /a")
vg_rep_lines <- c("User-agent: bingbot", "Disallow: /x", "",
                  "User-agent: bingbot", "Allow: /x/y")

test_that("the group notes' rewrites change Bing alone behind a BOM", {
  # Bing Webmaster Tools' robots.txt Tester (2026-11-13) reads no User-agent
  # on a line 1 led by EF BB BF. Google and Yandex skip the mark.
  decide <- function(lines, reader, token, path) {
    lines <- gsub("bingbot", token, lines, ignore.case = TRUE)
    robots_evaluate_text_v1(
      vg_body(lines), paste0("https://example.com", path), token,
      reader = reader
    )$results$url_decision
  }
  # Each note's advice: delete line 2; move the first group's rule down.
  dup_new <- vg_dup_lines[-2L]
  rep_new <- vg_rep_lines[c(1L, 3L, 4L, 2L, 5L)]
  expect_identical(decide(vg_dup_lines, "bing", "bingbot", "/a"), "disallow")
  expect_identical(decide(dup_new, "bing", "bingbot", "/a"), "allow")
  expect_identical(decide(vg_rep_lines, "bing", "bingbot", "/x"), "allow")
  expect_identical(decide(rep_new, "bing", "bingbot", "/x"), "disallow")
  for (engine in list(c("google", "Googlebot"), c("yandex", "Yandex"))) {
    for (lines in list(vg_dup_lines, dup_new)) {
      expect_identical(decide(lines, engine[[1L]], engine[[2L]], "/a"),
                       "disallow", info = engine[[1L]])
    }
    for (lines in list(vg_rep_lines, rep_new)) {
      expect_identical(decide(lines, engine[[1L]], engine[[2L]], "/x"),
                       "disallow", info = engine[[1L]])
    }
  }
})

test_that("a name on line 1 behind a BOM draws no group note", {
  # Character input keeps a leading U+FEFF; `*` and CR line ends act alike.
  for (token in c("bingbot", "*", "FooBot")) {
    for (end in c("\n", "\r", "\r\n")) {
      for (case in list(list(vg_dup_lines, vg_dup, 2L),
                        list(vg_rep_lines, vg_rep, 4L))) {
        info <- paste(token, encodeString(end), case[[2L]])
        lines <- gsub("bingbot", token, case[[1L]], ignore.case = TRUE)
        body <- vg_body(lines, end = end)
        text <- paste0("\ufeff", paste(c(lines, ""), collapse = end))
        expect_identical(nrow(vg_rows(body, case[[2L]])), 0L, info = info)
        expect_identical(nrow(vg_rows(text, case[[2L]])), 0L, info = info)
        plain <- vg_rows(vg_body(lines, raw(), end), case[[2L]])
        expect_identical(plain$line, case[[3L]], info = info)
      }
    }
  }
})

test_that("repeats after a BOM-led line 1 name the later lines only", {
  dup <- vg_rows(vg_body(c(vg_dup_lines[1:2], "User-agent: BINGBOT",
                           "Disallow: /a")), vg_dup)
  expect_identical(dup$line, 3L)
  expect_match(dup$message, "(line 2)", fixed = TRUE)
  expect_no_match(dup$message, "line 1)", fixed = TRUE)

  again <- vg_rows(vg_body(c(vg_rep_lines, "", "User-agent: bingbot",
                             "Disallow: /y")), vg_rep)
  expect_identical(again$line, 7L)
  expect_match(again$message, "as line 4 in an earlier group", fixed = TRUE)

  # Line 1's own name is dropped, not its group: line 2 still counts.
  stacked <- vg_rows(vg_body(c("User-agent: bingbot", "User-agent: FooBot",
                               "Disallow: /x", "", "User-agent: bingbot",
                               "User-agent: FooBot", "Allow: /x/y")), vg_rep)
  expect_identical(stacked$line, 6L)
  expect_match(stacked$message, "as line 2 in an earlier group", fixed = TRUE)
})

test_that("a lone, doubled or cut BOM line 1 takes the same path", {
  codes <- c(vg_dup, vg_rep)
  bodies <- list(
    raw(), vg_bom, vg_body(vg_dup_lines, c(vg_bom, vg_bom)),
    vg_body(c("User-agent: Foo Bot", "Disallow: /a", "", "User-agent: Foo",
              "Disallow: /b")),
    vg_body(c("User-agent: Foo Disallow: /x", "User-agent: Foo",
              "Disallow: /a"))
  )
  for (body in bodies) {
    expect_false(any(robots_validate_text(body)$diagnostics$code %in% codes))
  }
})

test_that("the group notes count line 1 when no full BOM leads it", {
  # No mark, and the partial marks EF and EF BB, which no Tester run covers.
  for (lead in list(raw(), vg_bom[1L], vg_bom[1:2])) {
    info <- paste(length(lead), "lead bytes")
    dup <- vg_rows(vg_body(vg_dup_lines, lead), vg_dup)
    expect_identical(dup$line, 2L, info = info)
    expect_match(dup$message, "(line 1)", fixed = TRUE, info = info)
    again <- vg_rows(vg_body(vg_rep_lines, lead), vg_rep)
    expect_identical(again$line, 4L, info = info)
    expect_match(again$message, "as line 1 in", fixed = TRUE, info = info)
  }
})

test_that("a BOM on a comment or blank line 1 leaves the group notes alone", {
  for (first in c("# note", "")) {
    for (case in list(list(vg_dup_lines, vg_dup), list(vg_rep_lines, vg_rep))) {
      lines <- c(first, case[[1L]])
      marked <- vg_rows(vg_body(lines), case[[2L]])
      expect_identical(nrow(marked), 1L, info = first)
      expect_identical(marked, vg_rows(vg_body(lines, raw()), case[[2L]]),
                       info = first)
    }
  }
})

test_that("byte_order_mark fires on every body a BOM leads", {
  for (lines in list(vg_dup_lines, vg_rep_lines, c("# note", vg_dup_lines),
                     character())) {
    expect_identical(vg_rows(vg_body(lines), "byte_order_mark")$line, 1L)
  }
})

# --- Misspelled field names Bing's crawlers obey ----------------------------

# The `code` message on one body, as one string.
vg_text <- function(lines, code) {
  vg_rows(vg_body(lines, lead = raw()), code)$message
}
vg_bing <- function(lines, token) {
  robots_evaluate_text_v1(vg_body(lines, lead = raw()),
                          "https://example.com/x", token,
                          reader = "bing")$results$url_decision
}

test_that("a joined row reads a misspelled line as the crawler it names does", {
  code <- "user_agent_joined_across_directive"
  tail <- c("Sitemap: https://example.com/s.xml", "User-agent: Foo",
            "Disallow: /x")
  # Bingbot reads line 1, so its group ends at line 2; AdIdxBot does not.
  lines <- c("Useragent: bingbot", tail)
  expect_match(vg_text(lines, code), "Bing ends the group at line 2",
               fixed = TRUE)
  expect_match(vg_text(c("Useragent: adidxbot", tail), code),
               "Bing and Yandex do not read line 1 as a User-agent line",
               fixed = TRUE)
  for (token in c("bingbot", "adidxbot")) {
    expect_identical(vg_bing(lines, token), "allow", info = token)
  }
  # Here nothing comes between the two for Bingbot, and the typo does for
  # every other Bing token.
  lines <- c("User-agent: *", "Useragent: Bar", "User-agent: Foo",
             "Crawl-delay: 5", "Disallow: /x")
  expect_identical(vg_bing(lines, "bingbot"), "disallow")
  lines <- c("Useragent: *", tail)
  text <- vg_text(lines, code)
  expect_match(text, "Bing ends the group at line 2", fixed = TRUE)
  expect_match(text, "neither gives them to Bingbot", fixed = TRUE)
  expect_match(text, "to every other crawler without a group of its own",
               fixed = TRUE)
  # Once a line names bingbot, `*` is not its group.
  named <- c("Useragent: bingbot", "Disallow: /y", lines)
  expect_no_match(vg_text(named, code), "Bingbot", fixed = TRUE)
})

test_that("an AI-training row says what Bingbot joins where it differs", {
  code <- "ai_training_token_stacked"
  policy <- c("User-agent: __usage_ai-training", "Disallow: /x")
  star <- c("User-agent: *", "Useragent: Bar", policy)
  text <- vg_text(star, code)
  expect_match(text, "Bing's parser ends the group at a line between",
               fixed = TRUE)
  expect_match(text, "For Bingbot, Bing's parser joins them too", fixed = TRUE)
  expect_identical(vg_bing(star, "bingbot"), "disallow")
  expect_identical(vg_bing(star, "examplebot"), "allow")
  # Without a misspelled line nothing is added.
  expect_no_match(vg_text(c("User-agent: *", policy), code), "For Bingbot")
})

test_that("the byte-order mark row reads line 1 as the crawler it names", {
  text <- function(...) vg_rows(vg_body(c(...)), "byte_order_mark")$message
  lost <- "the User-agent line is lost"
  for (line in c("Useragent: bingbot", "Useragent: *", "User agent: bingbot",
                 "User agent: adidxbot")) {
    expect_match(text(line, "Disallow: /x"), lost, fixed = TRUE, info = line)
    expect_match(text(line, "Disallow: /x"), "this misspelled `User-agent`",
                 fixed = TRUE, info = line)
  }
  for (line in c("Useragent: adidxbot", "User agent: Foo")) {
    expect_no_match(text(line, "Disallow: /x"), lost, fixed = TRUE)
    expect_match(text(line, "Disallow: /x"), "nothing is lost now",
                 fixed = TRUE, info = line)
  }
  expect_match(text("Disalow: /x"),
               "a Disallow line before any User-agent line", fixed = TRUE)
  expect_no_match(text("User-agent: bingbot", "Disalow: /x"), "misspelled")
  expect_no_match(text("useragent: bingbot", "Disallow: /x"), lost)
})
