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
