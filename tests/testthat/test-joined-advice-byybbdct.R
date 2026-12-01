# ROBO-byybbdct: user_agent_joined_across_directive reads the whole group.
# The move-out advice names only the readings the move brings about, checked
# from the group's first line, not only between the two User-agent lines;
# and the Bing and Yandex sentence names no engine for an earlier crawler a
# break before the joined line's neighbor certainly cuts off there, as the
# row on that break says. Claims are about the package's Bing and Yandex
# models (stack_break_lines(), stacked_bing_lines()). Every body is
# synthetic.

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
  # Line 2 ends A's run on Bing and Yandex, as the row on line 3 says; line
  # 4's reading is untested on both, so only B may get the rules there.
  body <- ja_lines("User-agent: A", "Sitemap: https://example.com/s.xml",
                   "User-agent: B", "foo bar", "User-agent: C",
                   "Disallow: /x")
  expect_match(ja_message(body, 3L),
               "so neither gives these rules to A.", fixed = TRUE)
  msg <- ja_message(body, 5L)
  expect_match(msg, paste0(
    "Bing's and Yandex's readings of line 4 are untested, so either may ",
    "give these rules to B. Bing and Yandex end the group at line 2, so ",
    "neither gives them to A."
  ), fixed = TRUE)
  expect_no_match(msg, "may give these rules to A", fixed = TRUE)
})

test_that("a blank line cuts a crawler off on Yandex only", {
  # Yandex ends A's run at the blank line 2; Bing reads across it.
  body <- ja_lines("User-agent: A", "", "User-agent: B", "foo bar",
                   "User-agent: C", "Disallow: /x")
  msg <- ja_message(body, 5L)
  expect_match(msg, paste0(
    "Bing's and Yandex's readings of line 4 are untested, so either may ",
    "give these rules to B. Bing's reading of line 4 is untested; Yandex ",
    "ends the group at line 2, so it does not give them to A."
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
