# Bing C++ binding seam: parse-once batching, native ParseStatus and
# EvaluationStatus contracts, EvaluateToken profile/tier selection, byte
# preservation, parse inventory, and public facade dispatch.

bb_eval_one <- function(body, product_token, target) {
  body_raw <- if (is.raw(body)) body else charToRaw(body)
  target_raw <- if (is.raw(target)) target else charToRaw(target)
  res <- bing_evaluate_batch(
    bodies = list(body_raw),
    body_index = 1L,
    product_tokens = product_token,
    targets = list(target_raw)
  )
  lapply(res, function(col) col[[1L]])
}

# --- Parse-once batching ----------------------------------------------------

test_that("a shared body parses once and distinct bodies each parse once", {
  b1 <- charToRaw("User-agent: bingbot\nDisallow: /a\n")
  b2 <- charToRaw("User-agent: bingbot\nDisallow: /b\n")

  shared <- bing_evaluate_batch(
    bodies = list(b1),
    body_index = c(1L, 1L, 1L),
    product_tokens = rep("bingbot", 3L),
    targets = list(charToRaw("/a"), charToRaw("/b"), charToRaw("/a/x"))
  )
  expect_identical(shared$n_parse_calls, 1L)
  expect_identical(shared$url_decision, c(FALSE, TRUE, FALSE))

  mixed <- bing_evaluate_batch(
    bodies = list(b1, b2),
    body_index = c(1L, 2L, 1L),
    product_tokens = rep("bingbot", 3L),
    targets = list(charToRaw("/a"), charToRaw("/b"), charToRaw("/b"))
  )
  expect_identical(mixed$n_parse_calls, 2L)
  expect_identical(mixed$url_decision, c(FALSE, FALSE, TRUE))
  expect_identical(mixed$matcher_input_bytes[c(1L, 3L)], rep(length(b1), 2L))
})

# --- Evaluated outcomes & EvaluateToken profiles ----------------------------

test_that("disallow, allow, default_allow and empty Disallow map cleanly", {
  dis <- bb_eval_one(
    "User-agent: bingbot\nDisallow: /priv", "bingbot", "/priv/x"
  )
  expect_identical(dis$native_parse_status, "parsed")
  expect_identical(dis$native_evaluation_status, "evaluated")
  expect_false(dis$url_decision)
  expect_identical(dis$decision_source, "rule")
  expect_identical(dis$matched_line, 2L)
  expect_identical(dis$matched_rule_type, "disallow")
  expect_identical(dis$matched_rule_value, "/priv")
  expect_identical(dis$matched_rule_value_raw, charToRaw("/priv"))

  alw <- bb_eval_one(
    "User-agent: bingbot\nAllow: /pub\nDisallow: /", "bingbot", "/pub"
  )
  expect_true(alw$url_decision)
  expect_identical(alw$matched_rule_type, "allow")

  def <- bb_eval_one(
    "User-agent: bingbot\nDisallow: /priv", "bingbot", "/pub"
  )
  expect_true(def$url_decision)
  expect_identical(def$decision_source, "default_allow")
  expect_identical(def$matched_line, NA_integer_)
  expect_identical(def$matched_rule_type, "none")
  expect_identical(def$matched_rule_value, NA_character_)
  expect_null(def$matched_rule_value_raw)

  # Shipped Bing profile treats empty Disallow as inert (default_allow).
  emp <- bb_eval_one("User-agent: bingbot\nDisallow:", "bingbot", "/any")
  expect_true(emp$url_decision)
  expect_identical(emp$decision_source, "default_allow")
  expect_null(emp$matched_rule_value_raw)
})

test_that("EvaluateToken reports profile, tier and group token", {
  body <- paste0(
    "User-agent: bingbot/2.0\nDisallow: /b\n\n",
    "User-agent: Googlebot\nDisallow: /g\n\n",
    "User-agent: *\nDisallow: /s\n"
  )
  cases <- list(
    list("bingbot", "/b", "bingbot_profile", "named", "bingbot", FALSE),
    list("adidxbot", "/s", "adidxbot_profile", "none", NA_character_, TRUE),
    list("Googlebot", "/g", "generic_token", "named", "Googlebot", FALSE),
    list("RandomBot", "/s", "generic_token", "wildcard", "*", FALSE),
    list("bingbotx", "/b", "generic_token", "wildcard", "*", TRUE)
  )
  for (cs in cases) {
    r <- bb_eval_one(body, cs[[1L]], cs[[2L]])
    expect_identical(r$native_evaluation_status, "evaluated", info = cs[[1L]])
    expect_identical(r$selection_profile, cs[[3L]], info = cs[[1L]])
    expect_identical(r$selection_tier, cs[[4L]], info = cs[[1L]])
    expect_identical(r$group_token, cs[[5L]], info = cs[[1L]])
    expect_identical(r$url_decision, cs[[6L]], info = cs[[1L]])
  }
})

# --- Non-evaluated statuses, ceilings & precedence --------------------------

test_that("non-evaluated statuses never fabricate a decision", {
  # Unsupported token (outside RFC 9309 identifier grammar).
  u <- bb_eval_one("User-agent: bingbot\nDisallow: /", "Googlebot/2.1", "/x")
  expect_identical(u$native_evaluation_status, "unsupported_profile")
  expect_identical(u$url_decision, NA)
  expect_null(u$matched_rule_value_raw)

  # Invalid request target (no leading slash).
  t <- bb_eval_one("User-agent: bingbot\nDisallow: /", "bingbot", "no-slash")
  expect_identical(t$native_evaluation_status, "invalid_request_target")
  expect_identical(t$url_decision, NA)

  # unsupported_profile precedes invalid_request_target.
  both <- bb_eval_one(
    "User-agent: bingbot\nDisallow: /", "Googlebot/2.1", "no-slash"
  )
  expect_identical(both$native_evaluation_status, "unsupported_profile")

  # Over-limit request target (>65,536 bytes).
  big_target <- sprintf("/%s", strrep("a", 70000L))
  lim <- bb_eval_one("User-agent: bingbot\nDisallow: /a", "bingbot", big_target)
  expect_identical(lim$native_parse_status, "parsed")
  expect_identical(
    lim$native_evaluation_status, "request_target_limit_exceeded"
  )
  expect_identical(lim$url_decision, NA)

  # Parse ceiling: physical line >65,536 bytes yields no Policy.
  long_line <- sprintf(
    "User-agent: bingbot\nDisallow: /%s", strrep("a", 70000L)
  )
  plim <- bb_eval_one(long_line, "bingbot", "/x")
  expect_identical(plim$native_parse_status, "line_length_limit_exceeded")
  expect_identical(plim$native_evaluation_status, NA_character_)
  expect_identical(plim$url_decision, NA)
})

test_that("parse-limit and good bodies mix cleanly in one adapter batch", {
  bad <- charToRaw(
    sprintf("User-agent: bingbot\nDisallow: /%s", strrep("a", 70000L))
  )
  good <- charToRaw("User-agent: bingbot\nDisallow: /x\n")
  out <- match_bing_v1(
    list(bad, good),
    c("https://example.com/x", "https://example.com/x"),
    c("bingbot", "bingbot")
  )
  expect_identical(
    out$matcher_status, c("matcher_input_limit_exceeded", "evaluated")
  )
  expect_identical(out$url_decision, c(NA_character_, "disallow"))
  expect_identical(out$reason[[1L]], "line_length_limit_exceeded")
})

test_that("empty batch returns zero-row shape and non-list bodies abort", {
  empty <- match_bing_v1(list(), character(), character())
  non_empty <- match_bing_v1(
    list(charToRaw("User-agent: bingbot\nDisallow: /x\n")),
    "https://example.com/x", "bingbot"
  )
  expect_identical(nrow(empty), 0L)
  expect_named(empty, names(non_empty))
  expect_error(
    match_bing_v1("User-agent: bingbot\n", "https://example.com/x", "bingbot"),
    class = "robotstxtr_invalid_bing_bodies"
  )
})

# --- Byte preservation ------------------------------------------------------

test_that("Bing preserves NUL/invalid-UTF-8 and keeps U+00E9 rules inert", {
  # Embedded NUL + invalid UTF-8 in a comment must not truncate later rules.
  body <- c(charToRaw("# c"), as.raw(c(0x00, 0xfe)),
            charToRaw("\nUser-agent: bingbot\nDisallow: /priv\n"))
  r <- bb_eval_one(body, "bingbot", "/priv/a")
  expect_false(r$url_decision)
  expect_identical(r$matcher_input_bytes, length(body))

  # Raw U+00E9 (C3 A9) in a rule is inert on Bing (Bing Webmaster tester B3);
  # a CJK UTF-8 rule outside the inert set still matches byte-exactly.
  e_acute <- c(
    charToRaw("User-agent: bingbot\nDisallow: /caf"), as.raw(c(0xc3, 0xa9))
  )
  r_e <- bb_eval_one(
    e_acute, "bingbot", c(charToRaw("/caf"), as.raw(c(0xc3, 0xa9)))
  )
  expect_true(r_e$url_decision)
  expect_identical(r_e$decision_source, "default_allow")

  cjk <- charToRaw("User-agent: bingbot\nDisallow: /\u65e5\n")
  cjk_target <- charToRaw("/\u65e5")
  r_cjk <- bb_eval_one(cjk, "bingbot", cjk_target)
  expect_false(r_cjk$url_decision)
  expect_identical(r_cjk$matched_rule_value_raw, cjk_target)
})

# --- Bing parse inventory ---------------------------------------------------

test_that("Bing parse inventory uses Bing grouping and declines over-limit", {
  # Sitemap between two User-agent lines seals the group on Bing (family 2),
  # unlike Google which keeps them stacked.
  body <- charToRaw(paste0(
    "User-agent: BotA\n",
    "Sitemap: https://example.com/s.xml\n",
    "User-agent: BotB\n",
    "Disallow: /x\n"
  ))
  inv <- parse_inventory_v1(body, readers = c("google", "bing"))
  expect_identical(inv$readers$view_status, c("complete", "complete"))
  g_groups <- inv$groups[inv$groups$reader_view == "google", ]
  b_groups <- inv$groups[inv$groups$reader_view == "bing", ]
  expect_identical(nrow(g_groups), 1L)
  expect_identical(nrow(b_groups), 2L)

  over <- charToRaw(
    sprintf("User-agent: bingbot\nDisallow: /%s", strrep("a", 70000L))
  )
  inv_over <- parse_inventory_v1(over, readers = "bing")
  expect_identical(inv_over$readers$view_status, "not_parsed")
  expect_identical(
    nrow(inv_over$rules[inv_over$rules$status == "available", ]), 0L
  )
})

# --- Public facade dispatch -------------------------------------------------

test_that("public facade evaluates Bing on supplied and fetched 200 bodies", {
  res <- robots_evaluate_text_v1(
    "User-agent: bingbot\nDisallow: /priv\n",
    c("https://example.test/priv/1", "https://example.test/pub"),
    "bingbot", "google", "bing"
  )$results
  expect_identical(res$matcher_status, c("evaluated", "evaluated"))
  expect_identical(res$url_decision, c("disallow", "allow"))
  expect_null(res$matched_rule_value_raw[[2L]])

  local_fake_ssrfr(function(req) {
    fake_response(
      200L, url = req$url, body = "User-agent: bingbot\nDisallow: /priv\n"
    )
  })
  fetched <- robots_evaluate_url_v1(
    "http://example.test/priv/1", "bingbot", "google", "bing"
  )$results
  expect_identical(fetched$matcher_status, "evaluated")
  expect_identical(fetched$url_decision, "disallow")
})
