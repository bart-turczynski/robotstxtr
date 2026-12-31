# Who wins where one group allows a crawler what another blocks (#212). Each
# sentence is checked with robots_evaluate_text_v1() for the readers it names.

skip_on_cran()

rt_rows <- function(lines, code = "user_agent_repeated_group", ...) {
  body <- if (is.raw(lines)) lines else paste0(lines, "\n", collapse = "")
  d <- robots_validate_text(body, ...)$diagnostics
  d[d$code %in% code, , drop = FALSE]
}

# What `reader` decides for `token` on `path`, and by which line.
rt_ask <- function(lines, token, reader, path = "/") {
  got <- robots_evaluate_text_v1(
    paste0(lines, "\n", collapse = ""), paste0("https://example.com", path),
    token, reader = reader
  )$results
  paste(got$url_decision, got$matched_line)
}

rt_engines <- c("google", "bing", "yandex", "rfc9309")

rt_split <- c("User-agent: GPTBot", "Allow: /", "",
              "User-agent: GPTBot", "User-agent: CCBot", "Disallow: /")

test_that("the row says whom the Disallow blocks and whom it does not", {
  row <- rt_rows(rt_split)
  expect_identical(row$line, 4L)
  expect_identical(row$severity, "warning")
  expect_match(row$message, paste(
    "so GPTBot follows the rules of both groups together. The Allow on line 2",
    "has the same pattern as the Disallow on line 6 ('/') and wins the tie, so",
    "that Disallow does not block GPTBot. It still blocks CCBot. These groups"
  ), fixed = TRUE)
  expect_identical(nrow(rt_rows(rt_split, "disallow_tied_by_allow")), 0L)
  # The other order: the block first.
  turned <- rt_split[c(4:6, 3L, 1:2)]
  expect_match(rt_rows(turned)$message, paste(
    "The Allow on line 6 has the same pattern as the Disallow on line 3 ('/')",
    "and wins the tie, so that Disallow does not block GPTBot. It still blocks",
    "CCBot."
  ), fixed = TRUE)
  for (reader in rt_engines) {
    expect_identical(rt_ask(rt_split, "GPTBot", reader), "allow 2")
    expect_identical(rt_ask(rt_split, "CCBot", reader), "disallow 6")
    expect_identical(rt_ask(turned, "GPTBot", reader), "allow 6")
    expect_identical(rt_ask(turned, "CCBot", reader), "disallow 3")
  }
})

test_that("a Disallow tied for its whole group keeps its own row alone", {
  alone <- rt_split[-5L]
  row <- rt_rows(alone)
  expect_identical(row$severity, "info")
  expect_no_match(row$message, "tie", fixed = TRUE)
  expect_identical(rt_rows(alone, "disallow_tied_by_allow")$line, 5L)
  # No Allow with the same pattern: nothing is tied.
  other <- replace(rt_split, 2L, "Allow: /a")
  expect_identical(rt_rows(other)$severity, "info")
})

test_that("the `*` crawlers can stand on either side", {
  open <- c("User-agent: *", "Allow: /a", "", "User-agent: *",
            "User-agent: CCBot", "Disallow: /a")
  expect_match(rt_rows(open)$message, paste(
    "so that Disallow does not block those crawlers. It still blocks CCBot."
  ), fixed = TRUE)
  shut <- c("User-agent: Foo", "Allow: /a", "", "User-agent: Foo",
            "User-agent: *", "User-agent: Bar", "Disallow: /a")
  expect_match(rt_rows(shut)$message, paste(
    "does not block Foo. It still blocks the crawlers that follow",
    "`User-agent: *` and Bar."
  ), fixed = TRUE)
  for (reader in rt_engines) {
    expect_identical(rt_ask(open, "QuxBot", reader, "/a"), "allow 2")
    expect_identical(rt_ask(open, "CCBot", reader, "/a"), "disallow 6")
    expect_identical(rt_ask(shut, "Foo", reader, "/a"), "allow 2")
    expect_identical(rt_ask(shut, "QuxBot", reader, "/a"), "disallow 7")
  }
})

test_that("a crawler with an Allow of its own is not said to be blocked", {
  for (rule in c("Allow: /public/", "Disallow:")) {
    lines <- append(rt_split, rule, 5L)
    text <- rt_rows(lines)$message
    expect_match(text, "It still applies to CCBot.", fixed = TRUE)
    expect_no_match(text, "still blocks", fixed = TRUE)
  }
  # Yandex reads an empty Disallow as an Allow of every path.
  expect_match(rt_ask(lines, "CCBot", "yandex"), "^allow")
})

test_that("more pairs are counted, and names past five", {
  lines <- c("User-agent: a", "Allow: /x", "Allow: /y", "Allow: /z", "",
             paste("User-agent:", letters[1:8]), "Disallow: /x",
             "Disallow: /y")
  text <- rt_rows(lines)$message
  expect_match(text, paste(
    "It still blocks b, c, d, e, f and 2 more. The Disallow on line 15 loses",
    "to an Allow in the same way."
  ), fixed = TRUE)
  expect_match(rt_rows(c(lines, "Disallow: /z"))$message,
               "The Disallows on lines 15-16 lose to an Allow in the same way.",
               fixed = TRUE)
})

test_that("only the engines that merge the groups are spoken for", {
  # Yandex ends the group of `Foo` at the blank line.
  lines <- c("User-agent: Foo", "Allow: /", "", "User-agent: Foo", "",
             "User-agent: CCBot", "Disallow: /")
  expect_match(rt_rows(lines)$message, paste(
    "Google and Bing merge these groups, so there Foo follows the rules of",
    "both groups together. There, the Allow on line 2 has the same pattern as",
    "the Disallow on line 7 ('/') and wins the tie, so that Disallow does not",
    "block Foo. It still blocks CCBot."
  ), fixed = TRUE)
  for (reader in c("google", "bing")) {
    expect_identical(rt_ask(lines, "Foo", reader), "allow 2")
    expect_identical(rt_ask(lines, "CCBot", reader), "disallow 7")
  }
  # Where a reader takes the two rules otherwise, another row speaks.
  escape <- c("User-agent: Foo", "Allow: /%c3", "", "User-agent: Foo",
              "User-agent: CCBot", "Disallow: /%C3")
  expect_identical(rt_rows(escape)$severity, "info")
  expect_match(rt_ask(escape, "Foo", "yandex", "/%C3"), "^disallow")
})

test_that("a crawler with another reader is not named among the others", {
  lines <- append(rt_split, c("User-agent: ChatGPT-User", "User-agent: Foo web",
                              "User-agent: bingbot", "User-agent: YandexBot"),
                  5L)
  expect_match(rt_rows(lines)$message,
               "It still blocks CCBot, bingbot and YandexBot. These",
               fixed = TRUE)
  expect_identical(rt_ask(lines, "bingbot", "bing"), "disallow 10")
  expect_identical(rt_ask(lines, "YandexBot", "yandex"), "disallow 10")
})

test_that("the sentence stands alone where no other crawler can be named", {
  # ChatGPT-User has a reader of its own.
  lines <- c("User-agent: Foo", "User-agent: ChatGPT-User", "Disallow: /a", "",
             "User-agent: Foo", "Allow: /a")
  expect_match(rt_rows(lines)$message, "does not block Foo. These groups",
               fixed = TRUE)
})

test_that("a crawler with an Allow on Bing or Yandex is not called blocked", {
  # Neither reads line 7 as User-agent, so line 9 is in the group above.
  lines <- c("User-agent: Foo", "Allow: /", "", "User-agent: CCBot",
             "User-agent: Foo", "Disallow: /", "Useragent: Bar",
             "Disallow: /b", "Allow: /")
  text <- rt_rows(lines)$message
  expect_match(text, "It still applies to CCBot.", fixed = TRUE)
  expect_match(rt_ask(lines, "CCBot", "google"), "^disallow")
  for (reader in c("bing", "yandex")) {
    expect_identical(rt_ask(lines, "CCBot", reader), "allow 9")
  }
})

test_that("the row is drawn on a line the `*` rules' row owns too", {
  star <- c("User-agent: *", "Disallow: /b", "Allow: /b/c", "")
  lines <- c(star, rt_split)
  tied <- rt_rows(lines)
  expect_identical(tied$severity, "warning")
  expect_identical(tied$line, 8L)
  expect_match(tied$message, "It still blocks CCBot.", fixed = TRUE)
})

test_that("a pattern that no URL matches is not said to block", {
  lines <- replace(rt_split, c(2L, 6L), c("Allow: /a/../", "Disallow: /a/../"))
  text <- rt_rows(lines)$message
  expect_match(text, "It still applies to CCBot.", fixed = TRUE)
  expect_identical(rt_ask(lines, "CCBot", "google", "/a/../"), "allow NA")
})

test_that("a file longer than Google reads is not said to block the others", {
  # Yandex's matcher reads the Allow at the end, Google's and Bing's do not.
  lines <- c(rt_split, rep(strrep("#", 1000L), 512L), "User-agent: CCBot",
             "Allow: /")
  text <- rt_rows(lines)$message
  expect_match(text, "does not block GPTBot. These", fixed = TRUE)
  expect_match(rt_ask(lines, "CCBot", "google"), "^disallow")
  expect_match(rt_ask(lines, "CCBot", "bing"), "^disallow")
  expect_match(rt_ask(lines, "CCBot", "yandex"), "^allow")
})

test_that("a cut file is not said to block the others", {
  body <- charToRaw(paste0(rt_split, "\n", collapse = ""))
  d <- validate_document_bytes(body, "x", "text", max_bytes = length(body),
                               body_truncated = TRUE)
  d <- d$diagnostics[d$diagnostics$code == "user_agent_repeated_group", ]
  expect_match(d$message, "does not block GPTBot. These", fixed = TRUE)
})
