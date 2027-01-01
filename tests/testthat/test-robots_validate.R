# Validator-wide contracts: the code inventory every rule file answers to,
# invariants every report keeps, parity of robots_validate_text(),
# robots_validate_full() and robots_validate_url() on one body, the work
# budget robots_validate_full() lifts, and the five-item lists messages
# elide. Expected values come from the "Diagnostic codes" section of
# ?robots_validation_codes and the documentation of robots_validate_full() and
# robots_validate_url().

# Every code the validator documents, with its documented severity
# ("info|warning" where the list says "info or warning"), transcribed by
# hand from the "Diagnostic codes" list of ?robots_validation_codes (124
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
    "sitemap_cross_site", "sitemap_escaped_whitespace",
    "wildcard_disallows_not_inherited",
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
    "error", "warning", "warning", "warning", "info|warning", "warning",
    "info|warning", "warning", "error", "info|warning", "warning", "error",
    "info", "warning", "warning", "warning", "warning", "warning", "warning",
    "warning", "warning", "warning", "warning", "warning", "warning", "info",
    "info", "info", "warning", "info", "warning", "warning", "warning",
    "warning", "info", "info", "info|warning", "info|warning", "info",
    "info|warning", "info|warning", "info", "warning", "info", "warning",
    "warning", "warning", "warning", "info", "info|warning", "info", "info",
    "warning", "warning", "info", "info", "info", "info", "info", "info",
    "info|warning", "info", "warning", "info", "info", "info", "error",
    "warning", "warning", "warning", "warning", "info", "warning", "warning",
    "error", "info", "warning", "error", "error", "error", "info", "error",
    "error", "error", "error", "error", "error", "error", "info|warning",
    "info|warning", "warning", "info", "warning", "warning", "warning",
    "warning", "error", "error", "error"
  ),
  owner = "pending",
  stringsAsFactors = FALSE
)
inventory <- rbind(inventory, data.frame(
  code = "bing_rule_inert_unicode", severity = "warning",
  owner = "bing-unicode-warning", stringsAsFactors = FALSE
), data.frame(
  code = "bing_rule_raw_non_ascii", severity = "warning",
  owner = "bing-unicode-warning", stringsAsFactors = FALSE
), data.frame(
  code = "yandex_rule_inert_unicode", severity = "warning",
  owner = "yandex-unicode-warning", stringsAsFactors = FALSE
), data.frame(
  code = "html_body_active_line", severity = "warning",
  owner = "validator-lexical-rules", stringsAsFactors = FALSE
), data.frame(
  code = c("accepted_directive_prefix_live",
           "accepted_directive_prefix_canceled",
           "accepted_directive_prefix_redundant"),
  severity = c("warning", "warning", "info"),
  owner = "validator-lexical-rules", stringsAsFactors = FALSE
), data.frame(
  code = "user_agent_near_miss", severity = "info|warning",
  owner = "crawler-near-miss", stringsAsFactors = FALSE
), data.frame(
  code = "user_agent_product_name", severity = "info",
  owner = "crawler-product-name", stringsAsFactors = FALSE
), data.frame(
  code = "rule_wildcard_length_split", severity = "warning",
  owner = "validator-rule-length", stringsAsFactors = FALSE
), data.frame(
  code = "rule_regular_expression", severity = "warning",
  owner = "validator-regular-expression", stringsAsFactors = FALSE
), data.frame(
  code = "allow_end_anchor_query", severity = "info",
  owner = "validator-allow-anchor", stringsAsFactors = FALSE
), data.frame(
  code = "allow_index_opens_folder", severity = "info|warning",
  owner = "validator-index-allow", stringsAsFactors = FALSE
), data.frame(
  code = c("search_crawlers_blocked", "ai_answers_blocked_training_open"),
  severity = "info",
  owner = "validator-blocked-crawlers", stringsAsFactors = FALSE
), data.frame(
  code = "cloudflare_managed_text", severity = "info",
  owner = "validator-cloudflare", stringsAsFactors = FALSE
), data.frame(
  code = "file_over_size_limit", severity = "warning",
  owner = "validator-size-limits", stringsAsFactors = FALSE
), data.frame(
  code = c("disallow_tied_for_some", "allow_opens_for_some"),
  severity = "warning",
  owner = "validator-partial-allow", stringsAsFactors = FALSE
), data.frame(
  code = "acquisition_redirect_empty_authority", severity = "error",
  owner = "pending", stringsAsFactors = FALSE
), data.frame(
  code = "redirect_past_engine_limit", severity = "warning",
  owner = "pending", stringsAsFactors = FALSE
))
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

# Crawler names of letters only (bota, botb, ..., botz, botaa, ...): Google
# cuts a product token at its first character outside [a-zA-Z_-], so
# `bot1` and `bot2` would both be read as the one crawler `bot`.
budget_names <- function(n) {
  vapply(seq_len(n), function(i) {
    s <- ""
    while (i > 0L) {
      s <- paste0(letters[(i - 1L) %% 26L + 1L], s)
      i <- (i - 1L) %/% 26L
    }
    paste0("bot", s)
  }, character(1L))
}

# One group naming 150 crawlers that each have a group of their own, as in
# the example of ?robots_validate_full: too much work for
# robots_validate_text() to read every `$` rule. Then a late group whose one
# `$` rule lies past that work.
budget_body <- function() {
  k <- seq_len(150)
  bots <- budget_names(150L)
  paste0(
    paste0("User-agent: ", bots, "\n", collapse = ""),
    paste0("Disallow: /d", k, "$\n", collapse = ""), "\n",
    paste0("User-agent: ", bots, "\nDisallow: /z", k, "\n", collapse = "\n"),
    "\nUser-agent: latebot\nDisallow: /late$\n"
  )
}

# A message holds `token` as a bare word: not inside a longer word, and
# without the quotes or punctuation around it, which only the code's
# canonical snapshot pins (spec section 6, Phase 2).
has_token <- function(msg, token) {
  grepl(paste0("(?<![[:alnum:]_])\\Q", token, "\\E(?![[:alnum:]_])"), msg,
        perl = TRUE)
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
            charToRaw("b\nDisallow: /caf"), as.raw(0xe9), charToRaw("\n")),
  # More than ten rows of one code, which the default gives as one.
  bulk = paste0("note ", 1:12, ": text\n", collapse = ""),
  # An HTML page with a group in it, whose other lines the default leaves out.
  html = "<html>\nsome plain prose\nUser-agent: *\nDisallow: /a\n</html>\n"
)

test_that("self-check: the hand-copied inventory has 127 distinct codes", {
  # Checks the transcription above, not the package; the package is held to
  # it by check_report(), which fails on a code or severity it lacks.
  expect_identical(nrow(inventory), 127L)
  expect_false(anyDuplicated(inventory$code) > 0L)
  expect_true(all(grepl("^[a-z0-9_]+$", inventory$code)))
  expect_true(all(inventory$severity %in%
                    c("error", "warning", "info", "info|warning")))
})

test_that("each owned code has exactly one canonical snapshot in its file", {
  # testthat removes the snapshots of a file that CRAN skips.
  skip_on_cran()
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

test_that("self-check: 89 codes are still marked pending", {
  # Checks the owner marks above, not the package. The count shrinks as the
  # rule files land; a code leaves it only when its owner's snapshot holds
  # its canonical message (test above).
  expect_identical(sum(inventory$owner == "pending"), 89L)
})

test_that("every report keeps the validator-wide invariants", {
  for (name in names(pool)) {
    check_report(robots_validate_text(pool[[name]]), name)
    check_report(robots_validate_full(pool[[name]]), paste(name, "full"))
    check_report(robots_validate_text(pool[[name]], per_line = TRUE),
                 paste(name, "per line"))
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
    expect_identical(robots_validate_full(body, per_line = TRUE),
                     robots_validate_text(body, per_line = TRUE),
                     label = name)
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
  expect_true(has_token(stopped$message, "151"))
  expect_false(any(text$code == "rule_end_anchor_query"))

  full <- robots_validate_full(body)$diagnostics
  expect_false(any(full$code == "rule_check_stopped"))
  rows <- full[full$code == "rule_end_anchor_query", ]
  # One row per group of crawlers, on its first User-agent line.
  expect_identical(rows$line, c(1L, late))
  expect_true(has_token(rows$message[[2]], "/late"))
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
  # Each item and the count are checked as bare words; how they are joined
  # is the snapshot's to pin.
  shown <- function(msg, items, hidden, label) {
    for (item in items) expect_true(has_token(msg, item), label = label)
    for (item in hidden) expect_false(has_token(msg, item), label = label)
  }
  # rule_query_crawl_not_index and rule_star_led_pattern: one row per file,
  # five lines at most, then a count. Twelve rules on lines 2 to 13: lines
  # 2 to 6 shown, then the count 7; lines 8 to 13 not shown.
  rules <- list(rule_query_crawl_not_index = paste0("/p", 1:12, "?x="),
                rule_star_led_pattern = paste0("*p", 1:12))
  for (code in names(rules)) {
    body <- paste0("User-agent: examplebot\n",
                   paste0("Disallow: ", rules[[code]], "\n", collapse = ""))
    d <- robots_validate_text(body)$diagnostics
    shown(d$message[d$code == code], as.character(c(2:6, 7L)),
          as.character(8:13), code)
  }
  # rule_end_anchor_query: five rules, then a count, and the crawler list.
  d <- robots_validate_full(budget_body())$diagnostics
  msg <- d$message[d$code == "rule_end_anchor_query"][[1]]
  shown(msg, c("/d1", "/d5", "bota", "bote", "145"), c("/d6", "botf"),
        "rule_end_anchor_query")
})

serve_robots <- function(body, env = parent.frame()) {
  testthat::skip_if_not_installed("webfakes")
  app <- webfakes::new_app()
  app$locals$body <- body
  app$get("/robots.txt", function(req, res) {
    res$set_type("text/plain; charset=utf-8")
    res$send(req$app$locals$body)
  })
  local_started_app(app, env)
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
  expect_true(has_token(row$message, as.character(cut)))
  # The same lines supplied whole are a document with no rules.
  read <- robots_validate_text("User-agent: examplebot\n")$diagnostics
  expect_true("no_rules" %in% read$code)
})
