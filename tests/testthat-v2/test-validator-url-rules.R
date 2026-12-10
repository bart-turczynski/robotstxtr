# Validator URL-pattern, encoding, and rule-interaction contracts.
# Structured (code, line) triggers and message property checks across all
# rule-level diagnostics without copy-pasted prose builders.

vu_check <- function(body, code, line = NULL) {
  d <- robots_validate_text(body)$diagnostics
  rows <- d[d$code == code, , drop = FALSE]
  expect_gt(nrow(rows), 0L, label = code)
  expect_true(all(nzchar(rows$message, keepNA = TRUE)), label = code)
  expect_true(all(validUTF8(rows$message)), label = code)
  if (!is.null(line)) {
    expect_true(all(line %in% rows$line), label = code)
  }
  rows
}

test_that("path syntax, dot-segment, escape and character diagnostics fire", {
  cases <- list(
    list(b = "User-agent: *\nDisallow: no-slash\n",
         code = "rule_missing_leading_slash", line = 2L),
    list(b = "User-agent: *\nDisallow: /a/../b\n",
         code = "rule_dot_segment", line = 2L),
    list(b = "User-agent: *\nDisallow: /%7Euser\n",
         code = "rule_escaped_unreserved", line = 2L),
    list(b = "User-agent: *\nDisallow: /a%2G\n",
         code = "rule_invalid_percent_escape", line = 2L),
    list(b = "User-agent: *\nDisallow: /a%2fb\n",
         code = "rule_lowercase_escape", line = 2L),
    list(b = "User-agent: *\nDisallow: /a%2fb\nDisallow: /a%2Fb\n",
         code = "rule_lowercase_escape_twin"),
    list(b = "User-agent: *\nDisallow: /a{b\n",
         code = "rule_unencoded_character", line = 2L),
    list(b = "User-agent: *\nDisallow: /a$b\n",
         code = "rule_inner_dollar", line = 2L),
    list(b = "User-agent: *\nDisallow: /a b\n",
         code = "rule_inner_whitespace", line = 2L),
    list(b = "User-agent: *\nDisallow: /a\x07b\n",
         code = "rule_control_character", line = 2L),
    list(b = "User-agent: *\nDisallow: /a\u200bb\n",
         code = "rule_invisible_character", line = 2L),
    list(b = "User-agent: *\nDisallow: /a\u200b\n",
         code = "rule_trailing_invisible_character", line = 2L),
    list(b = "User-agent: *\nDisallow: /a\ufffdb\n",
         code = "rule_replacement_character", line = 2L),
    list(b = "User-agent: *\nDisallow: /a#b\n",
         code = "rule_cut_by_comment", line = 2L),
    list(b = c(charToRaw("User-agent: *\nDisallow: /a"),
               as.raw(0x00), charToRaw("b\n")),
         code = "rule_cut_by_nul", line = 2L),
    list(b = "User-agent: *\nDisallow: *foo\n",
         code = "rule_star_led_pattern", line = 2L)
  )
  for (cs in cases) {
    vu_check(cs$b, cs$code, cs$line)
  }
})

test_that("query, slash, prefix-sibling and render-resource diagnostics fire", {
  cases <- list(
    list(b = "User-agent: *\nDisallow: /page$\n",
         code = "rule_end_anchor_query"),
    list(b = "User-agent: *\nDisallow: /*?sort=\n",
         code = "rule_query_crawl_not_index", line = 2L),
    list(b = "User-agent: *\nDisallow: /search?a=1\n",
         code = "rule_query_parameter_position", line = 2L),
    list(b = "User-agent: *\nDisallow: /x?s=\n",
         code = "rule_query_parameter_valueless"),
    list(b = "User-agent: *\nDisallow: /assets/*.css\n",
         code = "rule_render_resource_blocked"),
    list(b = "User-agent: *\nDisallow: /search?path=/x\n",
         code = "query_slash_encoded", line = 2L),
    list(b = "User-agent: *\nDisallow: /dir\nDisallow: /dir/\n",
         code = "rule_slash_pair"),
    list(b = "User-agent: *\nDisallow: /dir/\n",
         code = "rule_slash_split"),
    list(b = "User-agent: *\nDisallow: /feed\nDisallow: /feeds\n",
         code = "rule_prefix_sibling")
  )
  for (cs in cases) {
    vu_check(cs$b, cs$code, cs$line)
  }
})

test_that("empty, duplicate, tie, and reopen rule interactions fire cleanly", {
  cases <- list(
    list(b = "User-agent: *\nAllow:\n", code = "empty_rule_value", line = 2L),
    list(b = "User-agent: *\nDisallow: /a\nDisallow: /a\n",
         code = "duplicate_rule", line = 3L),
    list(b = "User-agent: *\nDisallow: /a\nAllow: /a\n",
         code = "disallow_tied_by_allow"),
    list(b = "User-agent: *\nDisallow:\n",
         code = "allow_all_disallow", line = 2L),
    list(b = "User-agent: *\nDisallow: /c\nAllow: /*/x/\n",
         code = "allow_reopens_through_query"),
    list(b = paste0(
      "User-agent: *\nDisallow: /company/search/\n\n",
      "User-agent: FooBot\nDisallow: /\nAllow: /company\n"
    ), code = "allow_reopens_wildcard_disallow"),
    list(b = "User-agent: *\nDisallow:\nDisallow: /\n",
         code = "empty_disallow_with_full_block")
  )
  for (cs in cases) {
    vu_check(cs$b, cs$code, cs$line)
  }
})

test_that("robots_validate_full finds late issues past the default budget", {
  # Build a body with enough duplicate pairs to exhaust the default work
  # budget on robots_validate_text() while robots_validate_full() completes.
  rules <- paste0("Disallow: /item", seq_len(600L))
  body <- paste(c("User-agent: *", rules, "Disallow: /item600"),
                collapse = "\n")
  v_full <- robots_validate_full(body)
  expect_false("rule_check_stopped" %in% v_full$diagnostics$code)
  expect_true("duplicate_rule" %in% v_full$diagnostics$code)
})
