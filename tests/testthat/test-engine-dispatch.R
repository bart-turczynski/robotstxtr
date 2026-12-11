# Engine dispatch in robots_evaluate_text_v1() and robots_evaluate_url_v1():
# each row reaches the matcher its `matcher_backend` names and the policy
# its `robots_policy_ruleset` names, and nothing else. The sentinels are
# bodies on which the engines documentably disagree (test-refactor spec
# section 3, the divergence catalog), so a row routed to the wrong engine,
# or rows scattered back out of order, changes a decision.

ed_eval <- function(body, url, token, backend, ruleset = backend) {
  n <- max(length(url), length(backend), length(ruleset))
  robots_evaluate_text_v1(
    body, rep_len(url, n), token, rep_len(ruleset, n), rep_len(backend, n)
  )$results
}

test_that("an empty Disallow before Disallow: / separates yandex", {
  # Catalog family 1 (RFC 9309 section 2.2.2; Bing and Yandex testers): the
  # empty Disallow is inert for RFC 9309, Google and Bing, so `/` blocks;
  # Yandex reads the group as effectively empty and allows.
  body <- "User-agent: *\nDisallow:\nDisallow: /\n"
  backends <- c("yandex", "google", "yandex", "bing", "rfc9309", "yandex")
  r <- ed_eval(body, "https://example.com/x", "bot", backends)
  expect_identical(r$matcher_backend, backends)
  expect_identical(
    r$url_decision,
    c("allow", "disallow", "allow", "disallow", "disallow", "allow")
  )
  expect_identical(
    r$reason,
    c("effective_empty_disallow", "rule_disallow", "effective_empty_disallow",
      "rule_disallow", "rule_disallow", "effective_empty_disallow")
  )
  expect_identical(r$matched_rule_value[backends != "yandex"], rep("/", 3L))
  expect_identical(r$matched_rule_value[backends == "yandex"], rep("", 3L))
})

test_that("a leading BOM separates bing from google and yandex", {
  # Catalog family 3, as design/engine-disagreements.md records it (class
  # 2): Google skips one leading UTF-8 BOM (src/robots.cc), and so does the
  # Yandex analyzer (served-file probes of 2026-11-27 and 2026-11-28); Bing
  # keeps it in line 1, which hides the `User-agent` line, so the rules
  # have no group (robotstxtbing v2 spec section 9.1). The yandex
  # "disallow" follows the dated served-file probes of
  # design/engine-disagreements.md (row Y1), not catalog row 3 of
  # design/test-refactor-spec.md, which still says Yandex keeps the BOM and
  # is stale on this point.
  body <- c(as.raw(c(0xef, 0xbb, 0xbf)),
            charToRaw("User-agent: *\nDisallow: /\n"))
  backends <- c("bing", "google", "yandex")
  r <- ed_eval(body, "https://example.com/x", "bot", backends)
  expect_identical(r$url_decision, c("allow", "disallow", "disallow"))
  expect_identical(r$matcher_status, rep("evaluated", 3L))
})

test_that("wildcard length separates yandex from google and bing", {
  # Catalog family 4: Google and Bing count `*` in a rule's length, so
  # `/a*` ties `/ab` and the Allow wins; Yandex excludes `*`, so `/ab` is
  # longer and the Disallow wins.
  body <- "User-agent: *\nDisallow: /ab\nAllow: /a*\n"
  backends <- c("google", "yandex", "bing")
  r <- ed_eval(body, "https://example.com/ab", "bot", backends)
  expect_identical(r$url_decision, c("allow", "disallow", "allow"))
  expect_identical(r$matched_rule_type, c("allow", "disallow", "allow"))
})

test_that("a version-suffixed group separates google from the cores", {
  # Catalog family 11: Google cuts a group label at its first byte outside
  # [a-zA-Z_-], so `googlebot/2.1` names googlebot's group; Bing and Yandex
  # compare the whole token, so googlebot reads `*`.
  body <- "User-agent: googlebot/2.1\nDisallow: /a\n\nUser-agent: *\nAllow: /\n"
  backends <- c("bing", "google", "yandex")
  r <- ed_eval(body, "https://example.com/a", "googlebot", backends)
  expect_identical(r$url_decision, c("allow", "disallow", "allow"))
  expect_identical(r$group_token, c("*", "googlebot", "*"))
})

test_that("only bing refuses a request target over its input limit", {
  # robotstxtbing's 65,536-byte request-target limit; Google and Yandex
  # decide the same row.
  target <- paste0("https://example.com/", strrep("a", 70000L))
  backends <- c("google", "bing", "yandex")
  r <- ed_eval("User-agent: *\nDisallow: /a\n", target, "bot", backends)
  expect_identical(
    r$matcher_status,
    c("evaluated", "matcher_input_limit_exceeded", "evaluated")
  )
  expect_identical(r$url_decision, c("disallow", NA, "disallow"))
  expect_identical(r$reason[[2L]], "request_target_limit_exceeded")
  expect_identical(r$error_class[[2L]], "robots_matcher_input_limit_exceeded")
})

test_that("interleaved rows scatter back to their own input positions", {
  # Two bodies' worth of sentinels in one call: each row keeps its URL,
  # token, backend and decision in input order.
  body <- "User-agent: *\nDisallow:\nDisallow: /\nAllow: /open\n"
  backends <- rep(c("yandex", "google", "bing"), 3L)
  # Each backend's rows are asymmetric (one /x, then two /open), so a
  # backend's decisions written back in the wrong order show.
  urls <- rep(c("https://example.com/x", "https://example.com/open",
                "https://example.com/open"), each = 3L)
  r <- ed_eval(body, urls, "bot", backends)
  expect_identical(r$input_id, seq_len(9L))
  expect_identical(r$url, urls)
  expect_identical(r$matcher_backend, backends)
  # Yandex allows everything here; Google and Bing allow only /open.
  expect_identical(
    r$url_decision,
    c("allow", "disallow", "disallow", rep("allow", 6L))
  )
  expect_identical(
    r$matched_rule_value[backends != "yandex"],
    c("/", "/", rep("/open", 4L))
  )
})

test_that("each row carries its own axes' revisions", {
  contract <- robots_engine_contract_v1()
  rulesets <- c("google", "yandex", "rfc9309", "bing", "assumed_rfc9309")
  backends <- c("yandex", "bing", "google", "rfc9309", "google")
  r <- ed_eval("User-agent: *\nDisallow: /a\n", "https://example.com/a",
               "bot", backends, rulesets)
  expect_identical(r$robots_policy_ruleset, rulesets)
  expect_identical(r$matcher_backend, backends)
  expect_identical(r$policy_ruleset_revision,
                   unname(contract$policy_revisions[rulesets]))
  expect_identical(r$matcher_backend_revision,
                   unname(contract$matcher_revisions[backends]))
})

test_that("the matcher follows the backend, never the ruleset", {
  # The BOM body under crossed axes: the decision is the backend's reading
  # whatever the ruleset (a supplied body is a 200 for every ruleset that
  # documents one). The yandex backend skips the BOM per the served-file
  # probes (design/engine-disagreements.md row Y1), against the stale
  # catalog row 3 of design/test-refactor-spec.md.
  body <- c(as.raw(c(0xef, 0xbb, 0xbf)),
            charToRaw("User-agent: *\nDisallow: /\n"))
  r <- ed_eval(body, "https://example.com/x", "bot",
               backend = c("google", "bing", "yandex", "bing"),
               ruleset = c("yandex", "google", "rfc9309", "yandex"))
  expect_identical(r$policy_action, rep("use_rules", 4L))
  expect_identical(r$url_decision,
                   c("disallow", "allow", "disallow", "allow"))
  expect_identical(r$policy_ruleset_revision[c(1L, 4L)],
                   rep(robots_engine_contract_v1()$policy_revisions[["yandex"]],
                       2L))
})

test_that("the policy follows the ruleset, never the backend", {
  # A 500: Google and RFC 9309 need lifecycle context, Yandex allows every
  # non-200, Bing documents nothing (design/engine-profiles.md section 4).
  router <- fake_router(list(
    "http://example.test/robots.txt" = function(req) fake_response(500L)
  ))
  local_fake_ssrfr(router$handler)
  rulesets <- c("yandex", "google", "rfc9309", "bing")
  backends <- c("google", "yandex", "bing", "yandex")
  r <- robots_evaluate_url_v1(
    rep("http://example.test/p", 4L), "bot", rulesets, backends
  )$results
  # One origin, one request, whatever the rows' axes.
  expect_identical(router$seen$urls, "http://example.test/robots.txt")
  expect_identical(
    r$policy_status,
    c("evaluated", "context_required", "context_required", "documentation_gap")
  )
  expect_identical(r$url_decision, c("allow", NA, NA, NA))
  expect_identical(
    r$matcher_status,
    c("not_needed", "not_evaluated", "not_evaluated", "not_evaluated")
  )
})

test_that("an unknown backend or ruleset never falls through", {
  expect_error(
    ed_eval("", "http://a/", "bot", backend = "unknown", ruleset = "google"),
    class = "robotstxtr_invalid_matcher_backend"
  )
  expect_error(
    ed_eval("", "http://a/", "bot", backend = "google", ruleset = "unknown"),
    class = "robotstxtr_invalid_robots_policy_ruleset"
  )
  for (bad in list(NA_character_, 1L, "Google", character())) {
    expect_error(
      ed_eval("", "http://a/", "bot", backend = bad, ruleset = "google"),
      class = "robotstxtr_invalid_matcher_backend"
    )
  }
})

test_that("argument vectors recycle from one, or match the URLs exactly", {
  urls <- rep("https://example.com/a", 3L)
  r <- robots_evaluate_text_v1("User-agent: *\nDisallow: /a\n", urls, "bot",
                               "google", c("google", "bing", "yandex"))
  expect_identical(r$results$matcher_backend, c("google", "bing", "yandex"))
  expect_error(
    robots_evaluate_text_v1("", urls, "bot", c("google", "bing"), "google"),
    class = "robotstxtr_length_mismatch"
  )
  expect_error(
    robots_evaluate_text_v1("", urls, c("a", "b"), "google", "google"),
    class = "robotstxtr_length_mismatch"
  )
  expect_error(
    robots_evaluate_text_v1("", urls, 1L, "google", "google"),
    class = "robotstxtr_invalid_robots_product_token_type"
  )
  # Zero URLs: an empty result, not an error.
  empty <- robots_evaluate_text_v1("", character(), "bot", "google", "google")
  expect_identical(nrow(empty$results), 0L)
})
