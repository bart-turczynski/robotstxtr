# ROBO-byybbdct: user_agent_joined_across_directive reads the whole group.
# The move-out advice names only the readings the move brings about, checked
# from the group's first line, not only between the two User-agent lines;
# and the Bing and Yandex sentence names no engine for an earlier crawler a
# break before the joined line's neighbor certainly cuts off there, as the
# row on that break says. Claims are about the package's Bing and Yandex
# models (stack_break_lines()). Every body is synthetic.

ja_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

ja_rows <- function(body) {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == "user_agent_joined_across_directive", , drop = FALSE]
}

ja_message <- function(body, line) {
  r <- ja_rows(body)
  r$message[r$line == line]
}

test_that("a blank line earlier in the group keeps Yandex out of the move", {
  # The issue's example: line 2 still splits the group for Yandex once the
  # colon-less Sitemap on line 4 is moved out.
  body <- ja_lines("User-agent: A", "", "User-agent: B", "Sitemap x",
                   "User-agent: C", "Disallow: /x")
  msg <- ja_message(body, 5L)
  expect_length(msg, 1L)
  expect_no_match(msg, "every parser", fixed = TRUE)
  expect_match(msg, paste("move line 4 out from between the `User-agent`",
                          "lines, so Google and Bing read one group."),
               fixed = TRUE)
  # Without the blank line the move does make one group everywhere.
  body <- ja_lines("User-agent: A", "User-agent: B", "Sitemap x",
                   "User-agent: C", "Disallow: /x")
  expect_match(ja_message(body, 4L), "so every parser reads one group.",
               fixed = TRUE)
})

test_that("a line left in the group that splits it for Bing drops the move", {
  bodies <- list(
    # A Crawl-delay between the earlier agents ends the run on Bing.
    crawl_delay = ja_lines("User-agent: A", "Crawl-delay: 5", "User-agent: B",
                           "Sitemap x", "User-agent: C", "Disallow: /x"),
    # A line Google reads as no field stays between once the Sitemap goes.
    left_behind = ja_lines("User-agent: A", "User-agent: B", "Sitemap x",
                           "foo", "User-agent: C", "Disallow: /x"),
    colon = ja_lines("User-agent: A", "User-agent: B",
                     "Sitemap: https://example.com/s.xml", "foo",
                     "User-agent: C", "Disallow: /x")
  )
  for (name in names(bodies)) {
    msg <- ja_message(bodies[[name]], 5L)
    expect_length(msg, 1L)
    expect_no_match(msg, "move line", fixed = TRUE, label = name)
    # The empty-Disallow advice stays.
    expect_match(msg, "end their group before line 5 with an empty",
                 fixed = TRUE, label = name)
  }
})

test_that("an earlier break that cuts a crawler off names no engine for it", {
  # Line 2 ends A's run on Bing and Yandex, as the row on line 3 says; Bing
  # ends B's run at the colon-less line 4 (rule 2a), and Yandex's reading of
  # it is untested.
  body <- ja_lines("User-agent: A", "Sitemap: https://example.com/s.xml",
                   "User-agent: B", "foo bar", "User-agent: C",
                   "Disallow: /x")
  expect_match(ja_message(body, 3L),
               "so neither gives these rules to A.", fixed = TRUE)
  msg <- ja_message(body, 5L)
  expect_match(msg, paste0(
    "Yandex's reading of line 4 is untested; Bing ends the group at line 4, ",
    "so it does not give these rules to B. Bing and Yandex end the group at ",
    "line 2, so neither gives them to A."
  ), fixed = TRUE)
  expect_no_match(msg, "may give these rules to A", fixed = TRUE)
})

test_that("a blank line cuts a crawler off on Yandex, a later line on Bing", {
  # Yandex ends A's run at the blank line 2; Bing reads across it and ends
  # the run at the colon-less line 4 (rule 2a).
  body <- ja_lines("User-agent: A", "", "User-agent: B", "foo bar",
                   "User-agent: C", "Disallow: /x")
  msg <- ja_message(body, 5L)
  expect_match(msg, paste0(
    "Yandex's reading of line 4 is untested; Bing ends the group at line 4, ",
    "so it does not give these rules to B. Bing ends the group at line 4, ",
    "and Yandex at line 2, so neither gives them to A."
  ), fixed = TRUE)
})

test_that("a joined line whose neighbor names no crawler reads each one", {
  # Line 3 repeats C, so the earlier crawler is A alone, above line 2's
  # break; prev is line 3, whose run line 4 leaves untested.
  body <- ja_lines("User-agent: A", "Sitemap: https://example.com/s.xml",
                   "User-agent: C", "foo bar", "User-agent: C",
                   "Disallow: /x")
  msg <- ja_message(body, 5L)
  expect_match(msg, "Bing and Yandex end the group at line 2, so neither ",
               fixed = TRUE)
  expect_no_match(msg, "may give", fixed = TRUE)
})

# Review findings (first pass): each read is pinned on the body that showed
# it wrong.

test_that("a crawler named again is read from its last line", {
  # Line 3 names A again after line 2's break, so line 4 decides: Bing ends
  # the run there (rule 2a), and Yandex's reading of it is untested.
  body <- ja_lines("User-agent: A", "Sitemap: https://example.com/s.xml",
                   "User-agent: A", "foo bar", "User-agent: C",
                   "Disallow: /x")
  msg <- ja_message(body, 5L)
  expect_match(msg, paste0(
    "Yandex's reading of line 4 is untested; Bing ends the group at line 4, ",
    "so it does not give these rules to A."
  ), fixed = TRUE)
  expect_no_match(msg, "neither gives", fixed = TRUE)
})

test_that("crawlers counted but not named get no claim a break belies", {
  # Botf, unnamed, is cut off at line 7; Botg, unnamed, is not.
  body <- ja_lines(sprintf("User-agent: Bot%s", letters[1:6]),
                   "Sitemap: https://example.com/s.xml", "User-agent: Botg",
                   "foo bar", "User-agent: Cbot", "Disallow: /x")
  msg <- ja_message(body, 10L)
  expect_no_match(msg, "may give these rules to 2 other", fixed = TRUE)
  expect_match(msg, paste("Whether Bing and Yandex give them to the 2 other",
                          "crawlers depends on where each is named."),
               fixed = TRUE)
  # With no break among them, they share the latest sentence.
  body <- ja_lines(sprintf("User-agent: Bot%s", letters[1:7]), "foo bar",
                   "User-agent: Cbot", "Disallow: /x")
  expect_match(ja_message(body, 9L),
               paste("Bing ends the group at line 8, so it does not give",
                     "these rules to Bota, Botb, Botc, Botd, Bote and 2",
                     "more."), fixed = TRUE)
})

test_that("a User-agent typo is a break on Bing", {
  # Bing reads `Useragent: Z` as an unknown field and ends the run there.
  body <- ja_lines("User-agent: A", "Useragent: Z", "User-agent: B",
                   "Sitemap x", "User-agent: C", "Disallow: /x")
  msg <- ja_message(body, 5L)
  expect_no_match(msg, "move line", fixed = TRUE)
  expect_match(msg, "end the group at line 2, so neither gives them to A.",
               fixed = TRUE)
  # With no colon it is untested on Bing, so the move claims nothing there.
  body <- ja_lines("User-agent: A", "User-agent B",
                   "Sitemap: https://example.com/s.xml", "User-agent: C",
                   "Disallow: /x")
  expect_no_match(ja_message(body, 4L), "move line", fixed = TRUE)
})

test_that("a break after the joined line keeps the move from one group", {
  for (line_4 in c("", "Sitemap: https://example.com/t.xml")) {
    body <- ja_lines("User-agent: A", "Sitemap x", "User-agent: B", line_4,
                     "User-agent: C", "Disallow: /x")
    msg <- ja_message(body, 3L)
    expect_no_match(msg, "every parser", fixed = TRUE, label = line_4)
    expect_no_match(msg, "Bing reads one group too", fixed = TRUE,
                    label = line_4)
  }
})

test_that("crawlers share a sentence only when it holds for each", {
  body <- ja_lines("User-agent: A", "Sitemap: https://example.com/s.xml",
                   "User-agent: B", "Sitemap: https://example.com/t.xml",
                   "User-agent: D", "foo bar", "User-agent: C",
                   "Disallow: /x")
  msg <- ja_message(body, 7L)
  expect_match(msg, "end the group at line 4, so neither gives them to B.",
               fixed = TRUE)
  expect_match(msg, "end the group at line 2, so neither gives them to A.",
               fixed = TRUE)
})
