# Validator-wide contracts: the code inventory every rule file answers to,
# invariants every report keeps, parity of robots_validate_text(),
# robots_validate_full() and robots_validate_url() on one body, the work
# budget robots_validate_full() lifts, and the five-item lists messages
# elide. Expected values come from the "Diagnostic codes" section of
# ?robots_validate_text and the documentation of robots_validate_full() and
# robots_validate_url().

# Every code the validator documents, with its documented severity
# ("info|warning" where the table says "info or warning"), transcribed by
# hand from the "Diagnostic codes" table of ?robots_validate_text (105
# rows). `owner` is the v2 file whose snapshot holds the code's canonical
# message; "pending" marks a code no v2 file covers yet.
inventory <- data.frame(
  code = c(
    "compressed_body", "byte_order_mark", "misplaced_byte_order_mark",
    "nul_byte", "invalid_utf8", "invalid_utf8_comment", "malformed_line",
    "line_too_long", "accepted_missing_colon", "accepted_directive_typo",
    "accepted_directive_prefix", "unsupported_directive",
    "content_signal_directive", "rsl_license_directive",
    "unknown_directive", "empty_user_agent", "user_agent_cut",
    "directive_in_value", "rule_without_user_agent", "allow_all_disallow",
    "empty_rule_value", "rule_missing_leading_slash", "rule_cut_by_comment",
    "rule_cut_by_nul", "rule_inner_dollar", "rule_inner_whitespace",
    "rule_dot_segment", "rule_control_character",
    "rule_unencoded_character", "rule_escaped_unreserved",
    "rule_invalid_percent_escape", "rule_lowercase_escape",
    "rule_lowercase_escape_twin", "rule_replacement_character",
    "rule_invisible_character", "rule_trailing_invisible_character",
    "rule_possible_mojibake", "empty_sitemap_value", "invalid_sitemap_url",
    "unsupported_sitemap_scheme", "sitemap_internal_host",
    "sitemap_cross_site", "wildcard_disallows_not_inherited",
    "allow_reopens_wildcard_disallow", "wildcard_rules_not_inherited",
    "named_group_not_obeyed", "wildcard_group_not_obeyed",
    "agent_family_partial", "query_slash_encoded",
    "ai_training_preference", "ai_training_token_near_miss",
    "ai_training_group_extra_line", "ai_training_token_stacked",
    "user_agent_joined_across_directive", "user_agent_joined_across_blank",
    "user_agent_repeated_group", "user_agent_duplicate_in_group",
    "user_agent_groups_same_rules", "empty_disallow_with_full_block",
    "disallow_tied_by_allow", "duplicate_rule",
    "rule_query_parameter_position", "rule_query_parameter_valueless",
    "rule_query_crawl_not_index", "rule_star_led_pattern",
    "rule_slash_pair", "rule_slash_split", "rule_end_anchor_query",
    "allow_reopens_through_query", "rule_render_resource_blocked",
    "rule_prefix_sibling", "rule_check_stopped", "missing_user_agent",
    "html_body", "xml_body", "json_body", "utf16_or_utf32_encoding",
    "no_rules", "rules_after_nul_removal", "body_truncated",
    "acquisition_input_invalid", "acquisition_missing",
    "acquisition_http_4xx", "acquisition_http_429", "acquisition_http_5xx",
    "acquisition_http_protocol", "acquisition_http_other_2xx",
    "acquisition_limit_exceeded", "acquisition_partial_response",
    "acquisition_redirect_over_budget", "acquisition_redirect_no_location",
    "acquisition_redirect_loop", "acquisition_redirect_downgrade",
    "acquisition_redirect_non_http", "redirect_other_path",
    "redirect_same_site", "redirect_cross_site",
    "redirect_downgrade_followed", "content_type_malformed",
    "content_type_not_text_plain", "content_type_charset_unsupported",
    "content_type_charset_conflict", "acquisition_transport_failed",
    "acquisition_safety_refused", "acquisition_failed"
  ),
  severity = c(
    "error", "warning", "warning", "error", "error", "warning", "error",
    "error", "warning", "warning", "warning", "warning", "warning",
    "info|warning", "warning", "error", "info|warning", "warning", "error",
    "info", "warning", "warning", "warning", "warning", "warning",
    "warning", "warning", "warning", "warning", "warning", "warning",
    "warning", "info", "info", "info", "warning", "info", "warning",
    "warning", "warning", "warning", "info", "info|warning",
    "info|warning", "info", "warning", "info|warning", "info", "warning",
    "info", "warning", "warning", "warning", "warning", "info", "info",
    "info", "info", "warning", "warning", "info", "info", "info", "info",
    "info", "info", "info|warning", "info", "warning", "info", "info",
    "info", "error", "warning", "warning", "warning", "warning", "info",
    "warning", "warning", "error", "info", "warning", "error", "error",
    "error", "info", "error", "error", "error", "error", "error", "error",
    "error", "info", "info", "warning", "info", "warning", "warning",
    "warning", "warning", "error", "error", "error"
  ),
  owner = "pending",
  stringsAsFactors = FALSE
)
inventory$owner[inventory$code %in% c(
  "compressed_body", "byte_order_mark", "misplaced_byte_order_mark",
  "nul_byte", "invalid_utf8", "invalid_utf8_comment", "malformed_line",
  "line_too_long", "accepted_missing_colon", "accepted_directive_typo",
  "accepted_directive_prefix", "unsupported_directive", "unknown_directive",
  "directive_in_value", "html_body", "xml_body", "json_body",
  "utf16_or_utf32_encoding", "rules_after_nul_removal"
)] <- "validator-lexical-rules"

# A body that draws rows from many checks at once.
mixed_body <- paste0(
  "User-agent: examplebot\n",        # 1
  "Disallow: /private\n",            # 2
  "Disallow: /private\n",            # 3
  "Disalow: /typo\n",                # 4
  "Disallow: /search?q=\n",          # 5
  "Disallow: /*.js$\n",              # 6
  "Allow: /private\n",               # 7
  "Crawl-delay: 5\n",                # 8
  "\n",                              # 9
  "User-agent: *\n",                 # 10
  "Disallow: /tmp/\n",               # 11
  "Disallow: /tmp\n",                # 12
  "Disallow: /page$\n",              # 13
  "User-agent: examplebot\n",        # 14
  "Disallow: *.pdf\n"                # 15
)

# One group naming 150 crawlers that each have a group of their own, as in
# the example of ?robots_validate_full: too much work for
# robots_validate_text() to read every `$` rule. Then a late group whose one
# `$` rule lies past that work.
budget_body <- function() {
  k <- seq_len(150)
  paste0(
    paste0("User-agent: bot", k, "\n", collapse = ""),
    paste0("Disallow: /d", k, "$\n", collapse = ""), "\n",
    paste0("User-agent: bot", k, "\nDisallow: /z", k, "\n", collapse = "\n"),
    "\nUser-agent: latebot\nDisallow: /late$\n"
  )
}

line_of <- function(body, text) {
  at <- regexpr(text, body, fixed = TRUE)
  sum(charToRaw(substr(body, 1L, at)) == as.raw(0x0a)) + 1L
}

# Report invariants: what every robots_validations object keeps.
check_report <- function(x, label) {
  d <- x$diagnostics
  doc <- x$documents
  expect_s3_class(x, "robots_validations")
  expect_true(all(d$severity %in% c("error", "warning", "info")),
              label = label)
  # Every code is documented, at a documented severity.
  known <- match(d$code, inventory$code)
  expect_false(anyNA(known), label = paste(label, "unlisted code"))
  allowed <- strsplit(inventory$severity[known], "|", fixed = TRUE)
  ok <- mapply(function(s, a) s %in% a, d$severity, allowed)
  expect_true(all(ok), label = paste(label, "severity"))
  # No row twice; rule_check_stopped has no line and one row per check.
  key <- paste(d$code, d$line)[d$code != "rule_check_stopped"]
  expect_false(anyDuplicated(key) > 0L, label = paste(label, "duplicate"))
  stopped <- d$message[d$code == "rule_check_stopped"]
  expect_false(anyDuplicated(stopped) > 0L, label = label)
  # Lines are lines of the document.
  lines <- d$line[!is.na(d$line)]
  expect_true(all(lines >= 1L & lines <= doc$line_count), label = label)
  # The document row counts the rows; an info never changes the status.
  expect_identical(doc$diagnostic_count, nrow(d), label = label)
  expect_identical(doc$error_count, sum(d$severity == "error"),
                   label = label)
  expect_identical(doc$warning_count, sum(d$severity == "warning"),
                   label = label)
  status <- if (doc$error_count > 0L) {
    "error"
  } else if (doc$warning_count > 0L) {
    "warning"
  } else {
    "valid"
  }
  expect_identical(doc$validation_status, status, label = label)
  for (i in seq_len(nrow(d))) {
    msg <- d$message[[i]]
    what <- paste(label, d$code[[i]], i)
    expect_false(is.na(msg), label = what)
    expect_true(nzchar(msg), label = what)
    expect_true(validUTF8(msg), label = what)
    expect_false(grepl("%[sdif]\\b|\\bNA\\b", msg, perl = TRUE),
                 label = what)
  }
}

pool <- list(
  mixed = mixed_body,
  empty = "",
  rules_only = "Disallow: /a\n",
  bytes = c(as.raw(c(0xef, 0xbb, 0xbf)),
            charToRaw("User-agent: examplebot\nDisallow: /a"), as.raw(0),
            charToRaw("b\nDisallow: /caf"), as.raw(0xe9), charToRaw("\n"))
)

test_that("the code inventory lists each documented code once", {
  expect_identical(nrow(inventory), 105L)
  expect_false(anyDuplicated(inventory$code) > 0L)
  expect_true(all(grepl("^[a-z0-9_]+$", inventory$code)))
  expect_true(all(inventory$severity %in%
                    c("error", "warning", "info", "info|warning")))
})

test_that("each owned code has exactly one canonical snapshot in its file", {
  owners <- setdiff(unique(inventory$owner), "pending")
  for (owner in owners) {
    snaps <- readLines(test_path("_snaps", paste0(owner, ".md")),
                       encoding = "UTF-8")
    heads <- sub("^# canonical message: ", "",
                 grep("^# canonical message: ", snaps, value = TRUE))
    expect_identical(sort(heads, method = "radix"),
                     sort(inventory$code[inventory$owner == owner],
                          method = "radix"),
                     label = owner)
  }
})

test_that("the codes still pending are the reviewed list", {
  # Shrinks as the rule files land; a code leaves this list only when its
  # owner's snapshot holds its canonical message (test above).
  expect_identical(sum(inventory$owner == "pending"), 86L)
})

test_that("every report keeps the validator-wide invariants", {
  for (name in names(pool)) {
    check_report(robots_validate_text(pool[[name]]), name)
    check_report(robots_validate_full(pool[[name]]), paste(name, "full"))
  }
  body <- budget_body()
  check_report(robots_validate_text(body), "budget")
  check_report(robots_validate_full(body), "budget full")
})

test_that("validation is deterministic, rows in the same order each run", {
  for (name in names(pool)) {
    one <- robots_validate_text(pool[[name]])
    two <- robots_validate_text(pool[[name]])
    expect_identical(one, two, label = name)
  }
})

test_that("text, raw and full validation agree below the work limit", {
  # ?robots_validate_full: "Below the limit both give the same result."
  for (name in names(pool)) {
    body <- pool[[name]]
    text <- robots_validate_text(body)
    expect_identical(robots_validate_full(body), text, label = name)
    if (is.character(body)) {
      raw <- robots_validate_text(charToRaw(body))
      expect_identical(raw$diagnostics, text$diagnostics, label = name)
    }
  }
})

test_that("robots_validate_full() reads past the default work limit", {
  body <- budget_body()
  late <- line_of(body, "User-agent: latebot")
  # 150 shared `$` rules plus the late one: 151 candidates.
  text <- robots_validate_text(body)$diagnostics
  stopped <- text[text$code == "rule_check_stopped", ]
  expect_identical(nrow(stopped), 1L)
  expect_identical(stopped$line, NA_integer_)
  expect_match(stopped$message, "151", fixed = TRUE)
  expect_match(stopped$message, "may have the same problem", fixed = TRUE)
  expect_match(stopped$message, "robots_validate_full()", fixed = TRUE)
  expect_false(any(text$code == "rule_end_anchor_query"))

  full <- robots_validate_full(body)$diagnostics
  expect_false(any(full$code == "rule_check_stopped"))
  rows <- full[full$code == "rule_end_anchor_query", ]
  # One row per group of crawlers, on its first User-agent line.
  expect_identical(rows$line, c(1L, late))
  expect_match(rows$message[[2]], "Disallow: /late?", fixed = TRUE)
  # Every other code's rows are the same with and without the limit.
  limited <- c("rule_end_anchor_query", "rule_check_stopped")
  keep <- c("line", "severity", "code", "message")
  same <- function(d) {
    out <- d[!(d$code %in% limited), keep]
    rownames(out) <- NULL
    out
  }
  expect_identical(same(full), same(text))
})

test_that("lists in messages show five items, then a count", {
  shown <- function(msg, items, more) {
    for (item in items) expect_match(msg, item, fixed = TRUE)
    expect_match(msg, sprintf("and %d more", more), fixed = TRUE)
  }
  # rule_query_crawl_not_index and rule_star_led_pattern: one row per file,
  # five lines at most, then a count.
  body <- paste0("User-agent: examplebot\n",
                 paste0("Disallow: /p", 1:7, "?x=\n", collapse = ""))
  d <- robots_validate_text(body)$diagnostics
  msg <- d$message[d$code == "rule_query_crawl_not_index"]
  shown(msg, "2, 3, 4, 5, 6", 2L)
  expect_no_match(msg, "7, 8", fixed = TRUE)
  body <- paste0("User-agent: examplebot\n",
                 paste0("Disallow: *p", 1:7, "\n", collapse = ""))
  d <- robots_validate_text(body)$diagnostics
  shown(d$message[d$code == "rule_star_led_pattern"], "2, 3, 4, 5, 6", 2L)
  # rule_end_anchor_query: five rules, then a count, and the crawler list.
  d <- robots_validate_full(budget_body())$diagnostics
  msg <- d$message[d$code == "rule_end_anchor_query"][[1]]
  shown(msg, c("'/d1'", "'/d5'", "'bot1'", "'bot5'"), 145L)
  expect_no_match(msg, "'/d6'", fixed = TRUE)
  expect_no_match(msg, "'bot6'", fixed = TRUE)
})

serve_robots <- function(body, env = parent.frame()) {
  app <- webfakes::new_app()
  app$locals$body <- body
  app$get("/robots.txt", function(req, res) {
    res$set_type("text/plain; charset=utf-8")
    res$send(req$app$locals$body)
  })
  webfakes::local_app_process(app, .local_envir = env)
}

test_that("text, full and url validation agree on one served body", {
  srv <- serve_robots(mixed_body)
  url <- robots_validate_url(srv$url("/page"),
                             fetch_allow_ranges = "127.0.0.0/8")
  text <- robots_validate_text(mixed_body)
  full <- robots_validate_full(mixed_body)
  keep <- c("line", "severity", "code", "directive", "raw_text", "message")
  rows <- function(x) {
    out <- x$diagnostics[keep]
    rownames(out) <- NULL
    out
  }
  expect_identical(rows(url), rows(text))
  expect_identical(rows(full), rows(text))
  facts <- c("validation_status", "byte_size", "line_count",
             "warning_count", "error_count", "diagnostic_count")
  expect_identical(url$documents[facts], text$documents[facts])
})

test_that("a body cut at max_bytes gets no whole-document advice", {
  # Rules only past the cut: the lines read hold none, but no_rules is not
  # reported for a cut body, and body_truncated names the skipped note.
  body <- paste0("User-agent: examplebot\n# ", strrep("x", 60), "\n",
                 "Disallow: /private\n")
  srv <- serve_robots(body)
  cut <- 40L
  x <- robots_validate_url(srv$url("/page"), max_bytes = cut,
                           fetch_allow_ranges = "127.0.0.0/8")
  d <- x$diagnostics
  expect_false("no_rules" %in% d$code)
  row <- d[d$code == "body_truncated", ]
  expect_identical(row$severity, "warning")
  expect_identical(row$line, NA_integer_)
  expect_match(row$message, sprintf("max_bytes (%d)", cut), fixed = TRUE)
  # The same lines supplied whole are a document with no rules.
  read <- robots_validate_text("User-agent: examplebot\n")$diagnostics
  expect_true("no_rules" %in% read$code)
})
