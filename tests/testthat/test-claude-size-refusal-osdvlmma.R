# Claude-User's whole-host refusal of a robots.txt over 500,000 bytes
# (ROBO-osdvlmma; agent-view-research access-and-blocklists/claude-blocklist.md,
# AGEN-yrhoneml, observed 2026-11-12: 500,000 bytes fetched, 500,001
# refused, an allow-all file too).
#
# Every body is synthetic: a rule head, then comment lines of 64 bytes up to
# the exact size. Each size is built once and reused.

cs_pad <- function(n) {
  full <- n %/% 64L
  rest <- n %% 64L
  paste0(
    strrep(paste0(strrep("#", 63L), "\n"), full),
    if (rest > 0L) paste0(strrep("#", rest - 1L), "\n") else ""
  )
}

cs_body <- function(size, rules = "User-agent: *\nAllow: /\n") {
  body <- paste0(rules, cs_pad(size - nchar(rules, type = "bytes")))
  stopifnot(nchar(body, type = "bytes") == size)
  body
}

cs_allow_500000 <- cs_body(500000L)
cs_allow_500001 <- cs_body(500001L)
cs_urls <- c("https://example.com/", "https://example.com/x/y")

cs_preset <- function(body, preset = "claude_user", url = cs_urls) {
  robots_evaluate_text_v1(body, url, preset = preset)
}

# ---- Today's behavior -------------------------------------------------------

test_that("pin: a claude_user body over 500,000 bytes reads its rules today", {
  x <- cs_preset(cs_allow_500001)$results
  expect_identical(x$policy_action, rep("use_rules", 2L))
  expect_identical(x$policy_reason, rep("supplied_body_use_rules", 2L))
  expect_identical(x$url_decision, rep("allow", 2L))
  expect_identical(x$matcher_status, rep("evaluated", 2L))
  expect_identical(x$policy_body_limit_bytes, rep(512000L, 2L))
})

test_that("pin: the claude_user body limit is published as not modeled", {
  presets <- robots_engine_contract_v1()$agent_presets$presets
  expect_identical(presets$body_limit_bytes, c(512000L, 512000L))
  behaviors <- robots_engine_contract_v1()$agent_presets$behaviors
  cap <- behaviors[behaviors$preset == "claude_user" &
                     behaviors$behavior == "body_limit", ]
  expect_false(cap$modeled)
})

# ---- The legacy adapter without a preset, which must not move ---------------

cs_legacy_columns <- c(
  "allowed", "decision_source", "fetch_outcome", "http_status",
  "matched_line", "matched_rule_type", "matched_rule_value",
  "error_stage", "error_class", "error_message"
)

test_that("pin: legacy output of a supplied google body over 500,000 bytes", {
  body <- cs_body(500001L, "User-agent: *\nDisallow: /x\n")
  engine <- robots_evaluate_text_v1(
    body, cs_urls, "Claude-User", "google", "google"
  )
  legacy <- as_legacy_robots_decisions_v1(engine)$results
  expect_identical(
    legacy[cs_legacy_columns],
    data.frame(
      allowed = c(TRUE, FALSE),
      decision_source = c("default_allow", "rule_disallow"),
      fetch_outcome = c("supplied", "supplied"),
      http_status = c(NA_integer_, NA_integer_),
      matched_line = c(NA_integer_, 2L),
      matched_rule_type = c("none", "disallow"),
      matched_rule_value = c(NA_character_, "/x"),
      error_stage = c(NA_character_, NA_character_),
      error_class = c(NA_character_, NA_character_),
      error_message = c(NA_character_, NA_character_),
      stringsAsFactors = FALSE
    )
  )
})

test_that("pin: legacy output of fetched google rows without a preset", {
  cases <- list(
    list(status = 200L, body = cs_allow_500001, allowed = TRUE,
         source = "rule_allow", outcome = "fetched"),
    list(status = 404L, body = "x", allowed = TRUE,
         source = "missing_allow", outcome = "missing"),
    list(status = 503L, body = "x", allowed = NA,
         source = "fetch_unknown", outcome = "http_error")
  )
  for (case in cases) {
    local_fake_ssrfr(function(req) fake_response(case$status, body = case$body))
    engine <- robots_evaluate_url_v1(
      "http://a/x", "Claude-User", "google", "google"
    )
    legacy <- as_legacy_robots_decisions_v1(engine)$results
    info <- as.character(case$status)
    expect_identical(legacy$allowed, case$allowed, info = info)
    expect_identical(legacy$decision_source, case$source, info = info)
    expect_identical(legacy$fetch_outcome, case$outcome, info = info)
    expect_identical(legacy$http_status, case$status, info = info)
  }
})
