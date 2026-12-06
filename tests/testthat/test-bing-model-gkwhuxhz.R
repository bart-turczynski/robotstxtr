# ROBO-gkwhuxhz: the stacked and joined User-agent checks read each line as
# the package's Bing matcher does (bing_line_kinds(), after its lexer,
# design/robotstxtbing-v2-spec.md section 9.2): a field other than
# User-agent, Allow or Disallow ends a stacked run (section 9.3, rule 2a), and
# since robotstxtbing 0.2.0 so does a line with no colon led by a word that
# names no field; one with no colon after a known field name, an empty name
# or a name outside ASCII is malformed,
# which the matcher reads through and Bing's tester has not been probed on
# in that place, so the rows call it untested; a byte-order mark is never
# stripped (section 9.1). Every body is synthetic.

bm_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

bm_message <- function(body, code) {
  d <- robots_validate_text(body)$diagnostics
  d$message[d$code == code]
}

# The package's bing backend's decision for `token` on `url`.
bm_bing <- function(body, token, url = "https://example.com/x") {
  robots_evaluate_text_v1(rw_rename(body, token, "bingbot"), url, "bingbot",
                          "bing", "bing")$results$url_decision
}

stacked <- "ai_training_token_stacked"
joined <- "user_agent_joined_across_directive"

test_that("a User-agent typo with a name outside ASCII is untested on Bing", {
  body <- bm_lines("User-agent: *", "Useragent\xe9: x",
                   "User-agent: __usage_ai-training", "Disallow: /")
  msg <- bm_message(body, stacked)
  expect_match(msg, paste("Bing's reading of line 2 is untested, and",
                          "Yandex's parser ends the group at line 2."),
               fixed = TRUE)
  expect_no_match(msg, "Bing's parser ends", fixed = TRUE)
  # The matcher reads through it: `*` gets the token's rules there.
  expect_identical(bm_bing(body, "OtherBot"), "disallow")
})

test_that("a colon-less line Google reads as no field ends a run on Bing", {
  # Since robotstxtbing 0.2.0 a line with no colon whose first word is no
  # field name Bing knows ends a stacked run (rule 2a); its reading on
  # Yandex's tester is still untested.
  body <- bm_lines("User-agent: *", "garbage",
                   "User-agent: __usage_ai-training", "Disallow: /")
  expect_match(bm_message(body, stacked), paste(
    "Bing's parser ends the group at the directive line between the two;",
    "Yandex's reading of line 2 is untested."
  ), fixed = TRUE)
  expect_identical(bm_bing(body, "OtherBot"), "allow")
  body <- bm_lines("User-agent: A", "garbage", "Sitemap: https://e.com/s",
                   "User-agent: B", "Disallow: /x")
  expect_match(bm_message(body, joined), paste(
    "Bing ends the group at line 2, and Yandex by line 3 (its reading of",
    "line 2 is untested), so neither gives these rules to A."
  ), fixed = TRUE)
})

test_that("an empty name is malformed and a spaced one ends a run on Bing", {
  # `: x` is no field to Google; Bing reads it as malformed.
  body <- bm_lines("User-agent: *", ": x",
                   "User-agent: __usage_ai-training", "Disallow: /")
  expect_match(bm_message(body, stacked),
               "Bing's and Yandex's readings of line 2 are untested.",
               fixed = TRUE)
  expect_identical(bm_bing(body, "OtherBot"), "disallow")
  # `Crawl delay` is an unknown field to Bing, which ends the run there.
  body <- bm_lines("User-agent: *", "Crawl delay: 5",
                   "User-agent: __usage_ai-training", "Disallow: /")
  expect_match(bm_message(body, stacked),
               "Bing's parser ends the group at the directive line between",
               fixed = TRUE)
  expect_identical(bm_bing(body, "OtherBot"), "allow")
})

test_that("a crawler on a line no engine reads as User-agent gets nothing", {
  # `Useragent: Z` is an unknown field to Bing and Yandex alike: neither
  # names Z, so neither gives Z the rules, whatever lies after.
  body <- bm_lines("User-agent: A", "Useragent: Z", "User-agent: B",
                   "Sitemap x", "User-agent: C", "Disallow: /x")
  msg <- bm_message(body, joined)
  expect_match(msg, paste("Bing and Yandex do not read line 2 as a",
                          "User-agent line, so neither gives them to Z."),
               fixed = TRUE)
  expect_no_match(msg, "may give these rules to Z", fixed = TRUE)
  expect_no_match(msg, "move line", fixed = TRUE)
  expect_identical(bm_bing(body, "Z"), "allow")
})

test_that("a byte-order mark keeps line 1 from Bing, not from Yandex", {
  bom <- "﻿"
  body <- paste0(bom, bm_lines("User-agent: *",
                               "User-agent: __usage_ai-training",
                               "Disallow: /"))
  expect_match(bm_message(body, stacked), paste(
    "Bing's parser does not read line 1 as a User-agent line, and Yandex's",
    "joins them."
  ), fixed = TRUE)
  expect_identical(bm_bing(body, "OtherBot"), "allow")
  # The joined check: A's line is no User-agent line to Bing, so Bing gives
  # A nothing and the move would not make Bing read one group.
  body <- paste0(bom, bm_lines("User-agent: A", "Sitemap x",
                               "User-agent: B", "Disallow: /x"))
  msg <- bm_message(body, joined)
  expect_match(msg, paste(
    "Yandex's reading of line 2 is untested; Bing does not read line 1 as a",
    "User-agent line, so it does not give these rules to A."
  ), fixed = TRUE)
  expect_no_match(msg, "every parser reads one group", fixed = TRUE)
  expect_identical(bm_bing(body, "A"), "allow")
})

test_that("a User-agent typo earlier in the group keeps the move from Bing", {
  # Line 2 ends A's run on Bing; moving line 4 out leaves it, so the move
  # is not said to make Bing read one group (as ROBO-byybbdct pins too).
  body <- bm_lines("User-agent: A", "Useragent: Z", "User-agent: B",
                   "Sitemap: https://e.com/s", "User-agent: C",
                   "Disallow: /x")
  msg <- bm_message(body, joined)
  expect_no_match(msg, "Bing reads one group too", fixed = TRUE)
  expect_no_match(msg, "every parser reads one group", fixed = TRUE)
})

# Review findings (first pass): each read is pinned on the body that showed
# it wrong, against the package's bing backend.

test_that("a break with no User-agent line after it cuts no crawler off", {
  # Line 3 is no User-agent line to Bing (no colon) or Yandex, so nothing
  # starts a new group: line 4's rules reach A's run, sealed at line 2.
  body <- bm_lines("User-agent: A", "Sitemap: https://e.com/s",
                   "User-agent B", "Disallow: /x")
  msg <- bm_message(body, joined)
  expect_match(msg, "Bing and Yandex both give these rules to A.",
               fixed = TRUE)
  expect_no_match(msg, "neither gives", fixed = TRUE)
  expect_identical(bm_bing(body, "A"), "disallow")
  # A User-agent line after the break does start one: A is cut off.
  body <- bm_lines("User-agent: A", "Sitemap: https://e.com/s",
                   "User-agent B", "User-agent: C", "Disallow: /x")
  expect_match(bm_message(body, joined),
               "Bing and Yandex end the group at line 2, so neither gives",
               fixed = TRUE)
  expect_identical(bm_bing(body, "A"), "allow")
})

test_that("the blank-line info counts only the crawlers Bing joins", {
  # The typo on line 2 ends A's run on Bing: the info names B alone.
  body <- bm_lines("User-agent: A", "Useragent: Z", "User-agent: B", "",
                   "User-agent: C", "Disallow: /x")
  msg <- bm_message(body, "user_agent_joined_across_blank")
  expect_match(msg, "shares a group with `User-agent: B` (line 3):",
               fixed = TRUE)
  expect_no_match(msg, "line 1", fixed = TRUE)
  expect_identical(bm_bing(body, "A"), "allow")
  expect_identical(bm_bing(body, "B"), "disallow")
  # A line Google reads as no field is untested on Bing: the info does not
  # claim Bing joins across it.
  body <- bm_lines("User-agent: A", "garbage", "User-agent: B", "",
                   "User-agent: C", "Disallow: /x")
  msg <- bm_message(body, "user_agent_joined_across_blank")
  expect_match(msg, "shares a group with `User-agent: B` (line 3):",
               fixed = TRUE)
  # Bing reads no User-agent on a line led by a byte-order mark, so it joins
  # nothing there; no info claims it does.
  body <- paste0("﻿", bm_lines("User-agent: A", "", "User-agent: C",
                                    "Disallow: /x"))
  expect_length(bm_message(body, "user_agent_joined_across_blank"), 0L)
  expect_identical(bm_bing(body, "A"), "allow")
})
