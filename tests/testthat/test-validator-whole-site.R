# Which rule values match every path: one definition for all checks (#283).
# whole_site_value() in R/validate-blocked-crawlers.R.

skip_on_cran()

ws_spellings <- c("*/", "*/*", "*/*$", "**/")

ws_body <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

ws_answers <- function(body, agent, matcher,
                       paths = c("/", "/a", "/a/b.html?x=1", "/?q=/")) {
  robots_evaluate_text_v1(
    body, paste0("https://example.test", paths), agent, matcher, matcher
  )$results$url_decision
}

ws_agents <- c(google = "Googlebot", bing = "Bingbot", yandex = "YandexBot",
               rfc9309 = "foo")

test_that("the definition is what every matcher answers", {
  # Every value of up to four of these characters.
  parts <- c("/", "*", "$")
  values <- unlist(lapply(1:4, function(n) {
    do.call(paste0, expand.grid(rep(list(parts), n), stringsAsFactors = FALSE))
  }))
  whole <- whole_site_value(values)
  expect_identical(whole_site_value(lapply(values, charToRaw)), whole)
  blocks <- vapply(names(ws_agents), function(matcher) {
    vapply(values, function(value) {
      body <- ws_body("User-agent: *", paste("Disallow:", value))
      all(ws_answers(body, ws_agents[[matcher]], matcher) == "disallow")
    }, NA, USE.NAMES = FALSE)
  }, logical(length(values)))
  expect_identical(values[whole & !apply(blocks, 1L, all)], character())
  # `/*$*` and the like: the matchers read a `$` before the end apart.
  missed <- values[!whole & apply(blocks, 1L, all)]
  expect_identical(missed[!grepl("$", missed, fixed = TRUE)], character())
  expect_true(all(whole_site_value(c("/", "/*", "*", "*$", "/*$",
                                     ws_spellings))))
  expect_false(any(whole_site_value(c("", "/$", "*/$", "/*$*", "//", "/a",
                                      "*/a", "$", "/*a", "/\xe9"))))
})

# The rows of a file with each of `ws_spellings` in the place of `@`, compared
# with those of the same file with `/*` there. Two notes on a spelling itself
# are left out: the one on a leading `*`, and the one on what Yandex's matcher
# counts.
ws_same_rows <- function(...) {
  rows <- function(value) {
    body <- gsub("@", value, ws_body(...), fixed = TRUE)
    d <- robots_validate_text(body)$diagnostics
    d <- d[d$code != "rule_star_led_pattern", ]
    message <- gsub(value, "@", d$message, fixed = TRUE)
    message <- sub(" In the package's Yandex matcher.*follows both[.]", "",
                   message)
    paste(d$line, d$severity, d$code, message)
  }
  want <- rows("/*")
  for (value in ws_spellings) {
    expect_identical(rows(value), want, info = value)
  }
  want
}

test_that("a block of the whole site for `*` names whom it does not stop", {
  rows <- ws_same_rows("User-agent: *", "Disallow: @")
  expect_match(rows, paste("1 warning wildcard_group_not_obeyed .*The block of",
                           "the whole site on line 2 does not hold for AdsBot"),
               all = FALSE)
  for (value in ws_spellings) {
    body <- ws_body("User-agent: *", paste("Disallow:", value))
    expect_identical(unique(ws_answers(body, "foo", "google")), "disallow")
    expect_identical(unique(ws_answers(body, "AdsBot-Google", "google")),
                     "allow")
  }
  # An Allow of every path that is as long lifts the block.
  body <- ws_body("User-agent: *", "Disallow: */", "Allow: /*")
  expect_identical(unique(ws_answers(body, "foo", "google")), "allow")
  d <- robots_validate_text(body)$diagnostics
  expect_no_match(d$message, "block of the whole site")
  expect_identical(d$severity[d$code == "wildcard_group_not_obeyed"], "info")
  # One exception in another group is enough.
  body <- ws_body("User-agent: *", "Disallow: */", "User-agent: *",
                  "Allow: /a")
  expect_identical(ws_answers(body, "foo", "google", "/a"), "allow")
  expect_no_match(robots_validate_text(body)$diagnostics$message,
                  "block of the whole site")
  # A shorter one does not.
  body <- ws_body("User-agent: *", "Disallow: */", "Allow: /")
  expect_identical(unique(ws_answers(body, "foo", "google")), "disallow")
  expect_match(robots_validate_text(body)$diagnostics$message,
               "block of the whole site on line 2", all = FALSE)
})

test_that("an Allow of every path is a grant, however it is spelled", {
  rows <- ws_same_rows("User-agent: Googlebot", "Allow: @", "",
                       "User-agent: *", "Disallow: /a")
  expect_match(rows, "1 info wildcard_disallows_not_inherited", all = FALSE)
  # It is no rule that a named crawler lacks.
  ws_same_rows("User-agent: Googlebot", "Disallow: /b", "", "User-agent: *",
               "Allow: @")
  # A group that also repeats the `*` Disallow.
  rows <- ws_same_rows("User-agent: Googlebot", "Disallow: /b", "Allow: @", "",
                       "User-agent: *", "Disallow: /a")
  expect_match(rows, "allow_reopens_wildcard_disallow|disallows_not_inherited",
               all = FALSE)
})

test_that("a group of a full block, and one beside it, are known", {
  rows <- ws_same_rows("User-agent: Googlebot", "Disallow: @", "",
                       "User-agent: *", "Disallow: /a", "Allow: /a/b")
  expect_no_match(rows, "disallows_not_inherited")
  expect_match(rows, "only this group, which disallows `/`", all = FALSE)
  rows <- ws_same_rows("User-agent: Googlebot", "Disallow: /b", "",
                       "User-agent: *", "Disallow: @")
  expect_match(rows, "info wildcard_disallows_not_inherited.*lets a crawler in",
               all = FALSE)
})

test_that("a block of the whole site beside an empty Disallow is known", {
  rows <- ws_same_rows("User-agent: foo", "Disallow:", "Disallow: @")
  expect_match(rows, "3 warning empty_disallow_with_full_block", all = FALSE)
  for (value in c(ws_spellings, "/*$")) {
    body <- ws_body("User-agent: *", "Disallow:", paste("Disallow:", value))
    said <- robots_validate_text(body)$diagnostics
    said <- said$message[said$code == "empty_disallow_with_full_block"]
    expect_match(said, "Google and Bing ignore an empty", info = value)
    expect_match(said, "and blocks nothing", info = value)
    answer <- vapply(names(ws_agents)[1:3], function(matcher) {
      unique(ws_answers(body, ws_agents[[matcher]], matcher))
    }, "")
    expect_identical(unname(answer), c("disallow", "disallow", "allow"),
                     info = value)
  }
  # An Allow of every path: no such split.
  rows <- ws_same_rows("User-agent: foo", "Disallow:", "Disallow: /",
                       "Allow: @")
  expect_no_match(rows, "empty_disallow_with_full_block")
})

test_that("the note on Yandex stays where the row on the block is silent", {
  body <- ws_body("User-agent: *", "Disallow: */", "Allow: *", "Disallow:")
  expect_identical(unique(ws_answers(body, "foo", "google")), "disallow")
  expect_identical(unique(ws_answers(body, "YandexBot", "yandex")), "allow")
  d <- robots_validate_text(body)$diagnostics
  expect_false("empty_disallow_with_full_block" %in% d$code)
  expect_match(d$message[d$code == "allow_all_disallow"],
               "In the package's Yandex matcher, an empty Disallow wins")
})

test_that("an anchored Allow is set against a block that its crawler has", {
  # Yandex's matcher counts no `*`, so there `Allow: /` or the empty Disallow
  # wins over `*/*`, and only `Disallow: /a` blocks the query.
  says <- function(...) {
    d <- robots_validate_text(ws_body(...))$diagnostics
    d$message[d$code == "allow_end_anchor_query"]
  }
  rules <- c("Disallow: /a", "Allow: /a$")
  for (value in c(ws_spellings, "/**")) {
    for (more in c("Allow: /", "Disallow:")) {
      file <- c("User-agent: YandexBot", paste("Disallow:", value), more)
      yandex <- function(lines) {
        ws_answers(ws_body(lines), "YandexBot", "yandex", c("/a", "/a?x=1"))
      }
      expect_identical(yandex(c(file, rules)), c("allow", "disallow"))
      expect_identical(yandex(c(file, rules[2L])), c("allow", "allow"))
      expect_identical(says(file, rules), character(), info = value)
      # Google's matcher goes by length: the row stands for the others. There
      # `*/*$` wins over the anchored Allow too, so that has no row.
      both <- c(file[1L], "User-agent: foo", file[-1L], rules[2L])
      answer <- ws_answers(ws_body(both), "foo", "google", c("/a", "/a?x=1"))
      if (value == "*/*$") {
        expect_identical(answer, c("disallow", "disallow"))
        expect_identical(says(both), character())
      } else {
        expect_identical(answer, c("allow", "disallow"), info = value)
        expect_match(says(both), "holds for 'foo', but not for 'YandexBot'",
                     info = value)
      }
    }
  }
  # Without these, the block of the whole site does it for all.
  expect_match(says("User-agent: YandexBot", "User-agent: bingbot",
                    "User-agent: *", "Disallow: */*", "Allow: /a$"),
               "holds for every crawler the group names")
  # The block can stand in another group of the crawler.
  expect_length(says("User-agent: bingbot", "Allow: /a$", "",
                     "User-agent: bingbot", "Disallow: /*"), 1L)
})

test_that("a joined group has no full block where another rule lifts it", {
  says <- function(...) {
    d <- robots_validate_text(ws_body(...))$diagnostics
    d$message[startsWith(d$code, "user_agent_joined_across")]
  }
  for (value in c("/", "/*", ws_spellings)) {
    block <- c("User-agent: foo", "", "User-agent: bar",
               paste("Disallow:", value))
    expect_match(says(block), "including a full block", info = value)
    # An Allow in another group of both.
    file <- c(block, "User-agent: foo", "User-agent: bar", "Allow: /***")
    for (agent in c("foo", "bar")) {
      expect_identical(unique(ws_answers(ws_body(file), agent, "google")),
                       "allow")
    }
    said <- says(file)
    expect_gt(length(said), 0L)
    expect_no_match(said, "full block", info = value)
    # An empty Disallow, which Yandex's matcher lets win.
    file <- c("User-agent: foo", "\f", block[-(1:2)], "Disallow:")
    expect_identical(unique(ws_answers(ws_body(file), "foo", "yandex")),
                     "allow")
    said <- says(file)
    expect_gt(length(said), 0L)
    expect_no_match(said, "full block", info = value)
    # One in a group of another crawler changes nothing.
    expect_match(says(block, "User-agent: baz", "Allow: /a"),
                 "including a full block", info = value)
  }
})

test_that("the other checks know these spellings", {
  # A joined User-agent line.
  rows <- ws_same_rows("User-agent: foo", "", "User-agent: bar", "Disallow: @")
  expect_match(rows, "including a full block", all = FALSE)
  # An anchored Allow beside the block.
  rows <- ws_same_rows("User-agent: *", "Disallow: @", "Allow: /about$")
  expect_match(rows, "allow_end_anchor_query", all = FALSE)
  # Two groups that refuse the same.
  rows <- ws_same_rows("User-agent: ChatGPT-User", "Disallow: @", "",
                       "User-agent: OAI-SearchBot", "Disallow: /")
  expect_match(rows, "info named_group_not_obeyed.*nothing needs doing",
               all = FALSE)
  for (value in ws_spellings) {
    expect_identical(unique(robots_evaluate_text_v1(
      ws_body("User-agent: OAI-SearchBot", paste("Disallow:", value)),
      "https://example.test/a", reader = "chatgpt"
    )$results$url_decision), "disallow")
  }
  # A key that Google alone reads as Disallow.
  rows <- ws_same_rows("User-agent: foo", "Disallowed: @")
  expect_match(rows, "the whole site", all = FALSE)
})
