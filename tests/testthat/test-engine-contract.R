# The published engine contract: robots_engine_contract_v1() and _v2(), the
# status policy table against design/engine-profiles.md sections 3 and 4,
# the v2 matcher status set, and as_legacy_robots_decisions_v1(), the
# documented bridge from a v1 Google result back to the legacy schema.

ec_v1 <- robots_engine_contract_v1()
ec_v2 <- robots_engine_contract_v2()

# --- Identity and axes ------------------------------------------------------

test_that("both contracts name themselves and share one schema revision", {
  expect_s3_class(ec_v1, "robots_engine_contract_v1")
  expect_s3_class(ec_v2, "robots_engine_contract_v2")
  expect_identical(ec_v1$contract_id, "robotstxtr.engine-aware/v1")
  expect_identical(ec_v2$contract_id, "robotstxtr.engine-aware/v2")
  expect_identical(ec_v1$schema_revision, "2026-12-26.2")
  expect_identical(ec_v2$schema_revision, ec_v1$schema_revision)
})

test_that("v2 is v1 plus the matcher status set, field for field", {
  expect_identical(
    setdiff(names(ec_v2), names(ec_v1)), "matcher_status_set"
  )
  expect_identical(setdiff(names(ec_v1), names(ec_v2)), character())
  shared <- setdiff(names(ec_v1), "contract_id")
  for (field in shared) {
    expect_identical(ec_v2[[field]], ec_v1[[field]], info = field)
  }
})

test_that("the selection axes are the published closed sets", {
  expect_identical(
    ec_v1$robots_policy_rulesets,
    c("google", "yandex", "rfc9309", "bing", "assumed_rfc9309")
  )
  expect_identical(
    ec_v1$matcher_backends, c("google", "yandex", "rfc9309", "bing")
  )
  expect_identical(ec_v1$safety_levels, c("strict", "crawler"))
  expect_identical(ec_v1$url_normalizations, c("rfc3986", "whatwg", "none"))
  expect_named(ec_v1$policy_revisions, ec_v1$robots_policy_rulesets)
  # A changed cell of the Bing rows needs a new revision here.
  expect_identical(
    ec_v1$policy_revisions[["bing"]], "bing-robots-policy-2026-12-26"
  )
  expect_named(ec_v1$matcher_revisions, ec_v1$matcher_backends)
  expect_identical(
    ec_v1$sibling_versions,
    c(sitemapr = ">= 0.0.0.9000, < 0.1.0",
      "sitemap-validator" = ">= 1.0.0, < 2.0.0")
  )
})

test_that("every backend is available and names its vendored revision", {
  expect_identical(
    ec_v1$matcher_availability,
    c(google = "available", yandex = "available", rfc9309 = "available",
      bing = "available")
  )
  # The vendored google/robotstxt commit (src/ PROVENANCE).
  expect_identical(
    ec_v1$matcher_revisions[["google"]],
    "google-robotstxt-22b355ff855419e6a3ff8ff09c0ad7fdb17116f9"
  )
  # The bounded backends' revisions spell out their published identity.
  yandex <- ec_v1$matcher_identity$yandex
  for (part in c(yandex$library_version, yandex$payload_commit,
                 yandex$profile_id)) {
    expect_match(ec_v1$matcher_revisions[["yandex"]], part, fixed = TRUE)
  }
  bing <- ec_v1$matcher_identity$bing
  for (part in c(bing$library_version, bing$payload_commit,
                 bing$contract_id)) {
    expect_match(ec_v1$matcher_revisions[["bing"]], part, fixed = TRUE)
  }
  expect_named(ec_v1$matcher_identity, c("yandex", "bing"))
})

# --- Capability: the token/semantics boundary --------------------------------

test_that("each backend publishes its own token policy and semantics", {
  cap <- ec_v1$matcher_capability
  expect_setequal(names(cap), ec_v1$matcher_backends)
  policies <- vapply(cap, function(entry) entry$token_policy, character(1L))
  expect_identical(
    policies[ec_v1$matcher_backends],
    c(google = "arbitrary_valid", yandex = "recorded_profiles",
      rfc9309 = "rfc9309", bing = "recorded_profiles")
  )
  for (backend in names(cap)) {
    # No backend is relabeled as another's semantics.
    expect_identical(cap[[backend]]$matcher_semantics, backend)
    expect_true(nzchar(cap[[backend]]$note))
  }
})

test_that("google publishes the crawler-token layer of its documentation", {
  # Google's common-crawler page: seven child tokens read their own group,
  # then the parent's, then `*`. Its special-case page: three tokens ignore
  # `*` (catalog family 14). APIs-Google, which was the fourth, ignores
  # robots.txt altogether, so the table does not list it (#144).
  tokens <- ec_v1$matcher_capability$google$crawler_tokens
  children <- c(
    "Googlebot-Image", "Googlebot-Video", "Googlebot-News",
    "Google-InspectionTool", "Google-CloudVertexBot", "GoogleOther-Image",
    "GoogleOther-Video"
  )
  special <- c(
    "AdsBot-Google", "AdsBot-Google-Mobile", "Mediapartners-Google"
  )
  expect_identical(tokens$crawler_token, c(children, special))
  expect_identical(
    tokens$parent_token,
    c(rep("Googlebot", 5L), rep("GoogleOther", 2L), rep(NA, 3L))
  )
  expect_identical(
    tokens$group_selection,
    c(rep("exact_else_parent_else_wildcard", 7L), rep("exact_only", 3L))
  )
  expect_true(all(startsWith(
    tokens$source, "https://developers.google.com/crawling/docs/"
  )))
})

# --- The status policy table ------------------------------------------------

# design/engine-profiles.md section 4 (status rows) and section 3
# (over-budget redirects, malformed redirects, empty-authority redirects,
# chains past the engine's own limit),
# written out per cell as
# action and provenance. "context" is `context_required` with no action;
# "gap" is `documentation_gap`.
ec_doc_policy <- list(
  google = c(
    status_200 = "use_rules documented",
    status_other_2xx = "use_rules documented",
    status_206 = "use_rules documented",
    status_4xx = "allow_all documented",
    status_429 = "context documented",
    status_5xx = "context documented",
    transport = "context documented",
    unreachable_local = "context documented",
    redirect_over_budget = "allow_all documented",
    protocol_error = "gap",
    redirect_empty_authority = "allow_all observed",
    redirect_past_engine_limit = "allow_all documented",
    tls_failure = "context inferred",
    client_limit = "context application_choice"
  ),
  yandex = c(
    status_200 = "use_rules documented",
    status_other_2xx = "allow_all documented",
    status_206 = "allow_all documented",
    status_4xx = "allow_all documented",
    status_429 = "allow_all documented",
    status_5xx = "allow_all documented",
    transport = "gap",
    unreachable_local = "gap",
    redirect_over_budget = "gap",
    protocol_error = "gap",
    redirect_empty_authority = "gap",
    redirect_past_engine_limit = "gap",
    tls_failure = "gap",
    client_limit = "gap"
  ),
  rfc9309 = c(
    status_200 = "use_rules documented",
    status_other_2xx = "gap",
    status_206 = "gap",
    status_4xx = "allow_all application_choice",
    status_429 = "allow_all application_choice",
    status_5xx = "context documented",
    transport = "context documented",
    unreachable_local = "context documented",
    redirect_over_budget = "allow_all application_choice",
    protocol_error = "gap",
    redirect_empty_authority = "gap",
    redirect_past_engine_limit = "allow_all application_choice",
    tls_failure = "context documented",
    client_limit = "context application_choice"
  ),
  bing = c(
    stats::setNames(
      rep("gap", 11L),
      c("status_200", "status_other_2xx", "status_206", "status_4xx",
        "status_429", "status_5xx", "transport", "unreachable_local",
        "redirect_over_budget", "protocol_error",
        "redirect_empty_authority")
    ),
    redirect_past_engine_limit = "allow_all observed",
    tls_failure = "gap",
    client_limit = "gap"
  ),
  assumed_rfc9309 = c(
    status_200 = "use_rules application_choice",
    status_other_2xx = "gap",
    status_206 = "gap",
    status_4xx = "allow_all application_choice",
    status_429 = "allow_all application_choice",
    status_5xx = "context application_choice",
    transport = "context application_choice",
    unreachable_local = "context application_choice",
    redirect_over_budget = "allow_all application_choice",
    protocol_error = "gap",
    redirect_empty_authority = "gap",
    redirect_past_engine_limit = "allow_all application_choice",
    tls_failure = "context application_choice",
    client_limit = "context application_choice"
  )
)

ec_cell <- function(row) {
  if (identical(row$policy_status, "documentation_gap")) {
    return("gap")
  }
  action <- if (identical(row$policy_status, "context_required")) {
    "context"
  } else {
    row$policy_action
  }
  paste(action, row$policy_provenance)
}

test_that("the policy table is the design document's table, cell by cell", {
  table <- ec_v1$policy_table
  expect_setequal(names(ec_doc_policy), ec_v1$robots_policy_rulesets)
  for (ruleset in names(ec_doc_policy)) {
    doc <- ec_doc_policy[[ruleset]]
    rows <- table[table$ruleset == ruleset, ]
    expect_identical(rows$category, names(doc), info = ruleset)
    got <- vapply(seq_len(nrow(rows)), function(i) ec_cell(rows[i, ]),
                  character(1L))
    expect_identical(got, unname(doc), info = ruleset)
  }
})

test_that("only Bing reads a chain past its own limit in its own way", {
  # Bing's own limit is ten; its `redirect_over_budget` cell also covers a
  # fetch that stopped at five, where Bingbot would go on (#125).
  table <- ec_v1$policy_table
  columns <- setdiff(names(table), "category")
  cells <- function(category) {
    rows <- table[table$category == category, columns]
    rows[order(rows$ruleset), ]
  }
  over <- cells("redirect_over_budget")
  past <- cells("redirect_past_engine_limit")
  same <- vapply(seq_len(nrow(over)), function(i) {
    identical(as.list(over[i, ]), as.list(past[i, ]))
  }, logical(1L))
  expect_identical(over$ruleset[!same], "bing")
  bing <- past[past$ruleset == "bing", ]
  expect_identical(bing$policy_reason, "redirect_past_limit_allow_all")
  expect_identical(
    bing$policy_source, "design/engine-profiles.md#redirect-handling"
  )
})

test_that("no policy cell fabricates an action it does not document", {
  table <- ec_v1$policy_table
  # Only `evaluated` cells carry an action (section 4: lifecycle-dependent
  # cells never get a single verdict).
  expect_true(all(is.na(table$policy_action[
    table$policy_status != "evaluated"
  ])))
  expect_false(anyNA(table$policy_action[table$policy_status == "evaluated"]))
  gap <- table$policy_status == "documentation_gap"
  expect_true(all(table$policy_provenance[gap] == "documentation_gap"))
  # Every cell cites the design document, except Google's reading of an
  # empty-authority redirect, which cites the probe that observed it.
  probed <- table$category == "redirect_empty_authority" &
    table$ruleset == "google"
  expect_true(all(startsWith(table$policy_source[!probed],
                             "design/engine-profiles.md")))
  expect_identical(
    table$policy_source[probed],
    "design/sitemap-url-crawler-readings.md#empty-authority-redirect"
  )
  expect_identical(unique(table$ruleset), ec_v1$robots_policy_rulesets)
})

# --- The v2 matcher status set -----------------------------------------------

test_that("the v2 status set is the ordered eight-member vocabulary", {
  expect_identical(
    ec_v2$matcher_status_set,
    c("evaluated", "not_needed", "not_evaluated", "capability_unavailable",
      "invalid_request_target", "unsupported_profile",
      "matcher_input_limit_exceeded", "matcher_work_limit_exceeded")
  )
})

test_that("a result with no rows has the column types of one with rows", {
  body <- "User-agent: *\nDisallow: /x\n"
  ask <- list(
    text = function(url) {
      robots_evaluate_text_v1(body, url, "Googlebot", "google", "google")
    },
    url = function(url) {
      robots_evaluate_url_v1(url, "Googlebot", "google", "google")
    },
    legacy_text = function(url) allowed_by_robots_text(body, url, "Foo"),
    legacy_url = function(url) allowed_by_robots_url(url, "Foo"),
    as_legacy = function(url) as_legacy_robots_decisions_v1(ask$url(url))
  )
  router <- fake_router(list(
    "https://a.test/robots.txt" = function(req) fake_response(200L, body = body)
  ))
  local_fake_ssrfr(router$handler)
  for (name in names(ask)) {
    types <- lapply(
      list(none = character(), one = "https://a.test/x", bad = "nope"),
      function(url) {
        tables <- Filter(is.data.frame, unclass(ask[[name]](url)))
        lapply(tables, vapply, typeof, "")
      }
    )
    expect_gt(length(types$none), 1L)
    expect_identical(types$none, types$one, info = name)
    expect_identical(types$none, types$bad, info = name)
  }
})

test_that("real evaluations emit only members of the v2 status set", {
  long_target <- paste0("https://example.test/", strrep("a", 70000L))
  r <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /a\n",
    c(rep("https://example.test/a", 4L), long_target, NA_character_),
    c("bot", "bot", "bot", "bot", "bot", "bot"),
    c("google", "yandex", "rfc9309", "bing", "bing", "google"),
    c("google", "yandex", "rfc9309", "bing", "bing", "google")
  )$results
  expect_true(all(r$matcher_status %in% ec_v2$matcher_status_set))
  # The bing row over the 65,536-byte request-target limit is the one row
  # that reaches a limit status.
  expect_identical(
    r$matcher_status,
    c(rep("evaluated", 4L), "matcher_input_limit_exceeded", "not_evaluated")
  )
})

# --- as_legacy_robots_decisions_v1() -----------------------------------------

ec_legacy_columns <- c(
  "input_id", "url", "user_agent", "allowed", "decision_source",
  "source_id", "robots_url", "http_status", "fetch_outcome", "error_stage",
  "error_class", "error_message", "matched_line", "matched_rule_type",
  "matched_rule_value"
)

ec_body <- "User-agent: *\nAllow: /p/public\nDisallow: /p\n"
ec_urls <- c(
  "https://example.com/", "https://example.com/p/x",
  "https://example.com/p/public", ""
)

test_that("a Google result converts to the legacy schema and decisions", {
  v1 <- robots_evaluate_text_v1(ec_body, ec_urls, "bot", "google", "google")
  legacy <- as_legacy_robots_decisions_v1(v1)
  expect_s3_class(legacy, "robots_decisions")
  expect_named(legacy, c("results", "robots"))
  expect_named(legacy$results, ec_legacy_columns)
  expect_identical(legacy$results$allowed, c(TRUE, FALSE, TRUE, NA))
  expect_identical(
    legacy$results$decision_source,
    c("default_allow", "rule_disallow", "rule_allow", "input_unknown")
  )
  expect_identical(legacy$results$matched_line, c(NA, 3L, 2L, NA))
  expect_identical(
    legacy$results$matched_rule_type,
    c("none", "disallow", "allow", "unknown")
  )
  expect_identical(legacy$results$matched_rule_value,
                   c(NA, "/p", "/p/public", NA))
  expect_identical(legacy$results$user_agent, rep("bot", 4L))
  expect_identical(legacy$robots$body[[1L]], charToRaw(ec_body))
})

test_that("on a plain token the adapter answers as allowed_by_robots_text", {
  # Adapter check: two independent paths, the legacy matcher and the v1
  # result converted, give the same object on a body and token where no
  # documented difference applies. (An invalid URL row is left out: the
  # two paths word its error message differently.)
  urls <- ec_urls[nzchar(ec_urls)]
  v1 <- robots_evaluate_text_v1(ec_body, urls, "bot", "google", "google")
  expect_identical(
    as_legacy_robots_decisions_v1(v1),
    allowed_by_robots_text(ec_body, urls, "bot")
  )
})

test_that("the adapter keeps the documented differences from the legacy path", {
  # The v1 google ruleset carries Google's crawler-token layer; the legacy
  # matcher reads the token alone (both documented on the adapter).
  child <- "User-agent: Googlebot\nDisallow: /p\n\nUser-agent: *\nAllow: /\n"
  v1 <- robots_evaluate_text_v1(child, "https://example.com/p",
                                "Googlebot-Image", "google", "google")
  expect_false(as_legacy_robots_decisions_v1(v1)$results$allowed)
  expect_true(allowed_by_robots_text(child, "https://example.com/p",
                                     "Googlebot-Image")$results$allowed)

  star <- "User-agent: *\nDisallow: /\n"
  v1 <- robots_evaluate_text_v1(star, "https://example.com/p",
                                "AdsBot-Google", "google", "google")
  expect_true(as_legacy_robots_decisions_v1(v1)$results$allowed)
  expect_false(allowed_by_robots_text(star, "https://example.com/p",
                                      "AdsBot-Google")$results$allowed)

  # The v1 result's URL reading (rfc3986 removes dot segments); the legacy
  # matcher reads the URL as given.
  dots <- "User-agent: *\nDisallow: /b\n"
  url <- "https://example.com/a/../b"
  v1 <- robots_evaluate_text_v1(dots, url, "bot", "google", "google")
  expect_false(as_legacy_robots_decisions_v1(v1)$results$allowed)
  expect_true(allowed_by_robots_text(dots, url, "bot")$results$allowed)
})

test_that("only Google rows convert; other rows are refused whole", {
  pairs <- list(c("yandex", "yandex"), c("google", "yandex"),
                c("yandex", "google"), c("bing", "bing"),
                c("rfc9309", "rfc9309"), c("assumed_rfc9309", "google"))
  for (pair in pairs) {
    v1 <- robots_evaluate_text_v1(ec_body, "https://example.com/p", "bot",
                                  pair[[1L]], pair[[2L]])
    expect_error(as_legacy_robots_decisions_v1(v1),
                 class = "robotstxtr_incompatible_legacy_adapter",
                 info = toString(pair))
  }
  # One non-Google row refuses the whole result.
  mixed <- robots_evaluate_text_v1(
    ec_body, rep("https://example.com/p", 2L), "bot",
    c("google", "yandex"), c("google", "yandex")
  )
  expect_error(as_legacy_robots_decisions_v1(mixed),
               class = "robotstxtr_incompatible_legacy_adapter")
  expect_error(as_legacy_robots_decisions_v1(list()),
               class = "robotstxtr_invalid_engine_result")
  expect_error(as_legacy_robots_decisions_v1(allowed_by_robots_text(
    ec_body, "https://example.com/p", "bot"
  )), class = "robotstxtr_invalid_engine_result")
})

test_that("agent and google reader rows convert; other readers' don't", {
  # ChatGPT-User obeys only an OAI-SearchBot group, never `*`; Claude-User
  # reads `*` here (catalog family 14; group notes N1 and N7), and so does
  # GoogleAgent-URLContext with no `Google-Extended` group.
  expected <- c(chatgpt = "default_allow", claude = "rule_disallow",
                gemini = "rule_disallow", google = "rule_disallow")
  for (reader in names(expected)) {
    v1 <- if (reader == "google") {
      robots_evaluate_text_v1(ec_body, "https://example.com/p/x", "bot",
                              reader = reader)
    } else {
      robots_evaluate_text_v1(ec_body, "https://example.com/p/x",
                              reader = reader)
    }
    legacy <- as_legacy_robots_decisions_v1(v1)$results
    expect_identical(legacy$decision_source, expected[[reader]],
                     info = reader)
    expect_identical(legacy$allowed, reader == "chatgpt", info = reader)
  }
  for (reader in c("bing", "yandex", "rfc9309")) {
    v1 <- robots_evaluate_text_v1(ec_body, "https://example.com/p/x", "bot",
                                  reader = reader)
    expect_error(as_legacy_robots_decisions_v1(v1),
                 class = "robotstxtr_incompatible_legacy_adapter",
                 info = reader)
  }
})

test_that("an out-of-grammar token converts to input_unknown", {
  v1 <- robots_evaluate_text_v1(ec_body, "https://example.com/p/x",
                                "Googlebot/2.1", "google", "google")
  legacy <- as_legacy_robots_decisions_v1(v1)$results
  expect_identical(legacy$allowed, NA)
  expect_identical(legacy$decision_source, "input_unknown")
  expect_identical(legacy$fetch_outcome, "input_invalid")
})

test_that("Claude's whole-host refusal converts to a disallow", {
  # Over 500,000 UTF-8 bytes the Claude reader refuses the whole host, even
  # on `Allow: /` (catalog family 10, live probe).
  body <- paste0("User-agent: *\nAllow: /\n", strrep("#", 500001L))
  expect_warning(
    v1 <- robots_evaluate_text_v1(body, "https://example.com/p",
                                  reader = "claude"),
    "over its 500,000-byte limit", fixed = TRUE
  )
  expect_identical(v1$results$policy_action, "disallow_all")
  legacy <- as_legacy_robots_decisions_v1(v1)$results
  expect_false(legacy$allowed)
  expect_identical(legacy$decision_source, "policy_disallow_all")
  expect_identical(legacy$matched_line, NA_integer_)
})

test_that("fetch outcomes with no legacy verdict stay unknown", {
  # Google allows all on a generic 4xx (section 4), but the legacy schema
  # keeps such a fetch unknown; a 404 or 410 is its `missing_allow`.
  router <- fake_router(list(
    "http://a.test/robots.txt" = function(req) fake_response(403L),
    "http://b.test/robots.txt" = function(req) fake_response(404L),
    "http://c.test/robots.txt" = function(req) fake_response(410L)
  ))
  local_fake_ssrfr(router$handler)
  v1 <- robots_evaluate_url_v1(
    c("http://a.test/p", "http://b.test/p", "http://c.test/p"), "bot",
    "google", "google"
  )
  expect_identical(v1$results$url_decision, rep("allow", 3L))
  legacy <- as_legacy_robots_decisions_v1(v1)$results
  expect_identical(legacy$allowed, c(NA, TRUE, TRUE))
  expect_identical(legacy$decision_source,
                   c("fetch_unknown", "missing_allow", "missing_allow"))
  expect_identical(legacy$fetch_outcome,
                   c("http_error", "missing", "missing"))
  expect_identical(legacy$http_status, c(403L, 404L, 410L))
})

test_that("a result saved by 0.3.1 converts to the legacy schema (#146)", {
  # Made by data-raw/engine-results-0.3.1.R.
  stored <- readRDS(test_path("fixtures", "engine-results-0.3.1.rds"))
  # Every column the adapter reads is there, or has its NA.
  fresh <- as_legacy_robots_decisions_v1(robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /private\n",
    c("https://a.test/", "https://a.test/private", ""), "ExampleBot",
    "google", "google"
  ))
  text <- as_legacy_robots_decisions_v1(stored$text)
  expect_identical(text$results, fresh$results)
  expect_identical(text$robots, fresh$robots)

  url <- as_legacy_robots_decisions_v1(stored$url)
  expect_identical(url$results$allowed, c(FALSE, TRUE, TRUE, NA))
  expect_identical(
    url$results$decision_source,
    c("rule_disallow", "default_allow", "missing_allow", "input_unknown")
  )
  expect_identical(names(url$robots), names(fresh$robots))
  expect_identical(url$robots$http_status, c(200L, 404L))
  expect_identical(url$robots$connect_timeout, c(NA_real_, NA_real_))
  expect_identical(url$robots$redirect_hops, stored$url$evidence$redirect_hops)
  # It still prints.
  expect_output(print(stored$url), "robots_engine_decisions_v1")
})
