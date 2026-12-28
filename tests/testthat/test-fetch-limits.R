# The caller's `redirect_limit` and `connect_timeout`: what the fetch does with
# them, where they are recorded, and that a chain longer than an engine
# follows is never read as that engine's (ADR 0001 section 4; RFC 9309
# section 2.3.1.2). The default limits are in test-redirect-policy.R and
# test-fetch-http-contract.R.

skip_on_cran()

# http://a/robots.txt -> http://a/1 -> ... with `n` redirects, then `end`.
fl_chain <- function(n, end = fake_page()) {
  from <- c("http://a/robots.txt", sprintf("http://a/%d", seq_len(n)))
  routes <- lapply(sprintf("/%d", seq_len(n)), fake_moved)
  fake_router(stats::setNames(c(routes, list(end)), from))
}

fl_evaluate <- function(router, ruleset = "google", backend = "google",
                        token = "Googlebot", url = "http://a/private", ...) {
  local_fake_ssrfr(router$handler)
  if (is.null(ruleset)) {
    return(robots_evaluate_url_v1(url, token, ...))
  }
  robots_evaluate_url_v1(url, token, ruleset, backend, ...)
}

fl_validate <- function(router, ...) {
  local_fake_ssrfr(router$handler)
  robots_validate_url("http://a/", ...)$diagnostics
}

fl_calls <- list(
  robots_fetch = function(...) robots_fetch("http://a/x", ...),
  robots_validate_url = function(...) robots_validate_url("http://a/x", ...),
  allowed_by_robots_url = function(...) {
    allowed_by_robots_url("http://a/x", "examplebot", ...)
  },
  robots_evaluate_url_v1 = function(...) {
    robots_evaluate_url_v1("http://a/x", "examplebot", "google", "google", ...)
  },
  robots_compare_fetches = function(...) {
    robots_compare_fetches("http://a/x", max_requests = 50, ...)
  },
  robots_compare_documents = function(...) {
    robots_compare_documents(
      data.frame(document_id = "a", url = "http://a/x"), "examplebot",
      max_requests = 50, ...
    )
  }
)

# Refuse every hop, and keep the policy handed to ssrfr for each in
# `policies`.
fl_local_policies <- function(env = parent.frame()) {
  seen <- new.env(parent = emptyenv())
  seen$policies <- list()
  testthat::local_mocked_bindings(
    acquire_prepare_hop = function(url, policy, request = NULL, from = NULL) {
      seen$policies[[length(seen$policies) + 1L]] <- unclass(policy)
      fake_refusal("private")
    },
    .package = "robotstxtr", .env = env
  )
  seen
}

# --- The fetch ----------------------------------------------------------------

test_that("a higher limit follows 6 to 20 redirects, and stops past itself", {
  for (n in c(6L, 10L, 20L)) {
    router <- fl_chain(n)
    local_fake_ssrfr(router$handler)
    row <- robots_fetch("http://a/", redirect_limit = n)$robots
    expect_identical(row$fetch_outcome, "fetched", info = n)
    expect_identical(row$redirect_count, n, info = n)
    expect_length(row$redirect_hops[[1L]], n)
    expect_identical(row$effective_url, sprintf("http://a/%d", n))
    expect_length(router$seen$urls, n + 1L)

    over <- robots_fetch("http://a/", redirect_limit = n - 1L)$robots
    expect_identical(over$terminal_redirect_reason, "over_budget", info = n)
    expect_identical(over$redirect_count, n - 1L, info = n)
    expect_length(over$redirect_hops[[1L]], n)
  }
})

test_that("a lower limit stops sooner, and 0 follows nothing", {
  for (limit in 0:4) {
    router <- fl_chain(5L)
    local_fake_ssrfr(router$handler)
    row <- robots_fetch("http://a/", redirect_limit = limit)$robots
    expect_identical(row$terminal_redirect_reason, "over_budget", info = limit)
    expect_identical(row$redirect_count, limit, info = limit)
    expect_length(router$seen$urls, limit + 1L)
  }
  local_fake_ssrfr(fake_page())
  expect_identical(
    robots_fetch("http://a/", redirect_limit = 0)$robots$fetch_outcome,
    "fetched"
  )
})

test_that("the over-budget message names the limit that applied", {
  message_at <- function(limit) {
    local_fake_ssrfr(fl_chain(12L)$handler)
    robots_fetch("http://a/", redirect_limit = limit)$robots$error_message
  }
  expect_identical(message_at(5), "Exceeded the maximum of five redirects.")
  expect_identical(message_at(8),
                   "Exceeded the maximum of 8 redirects (redirect_limit).")
  expect_identical(message_at(1),
                   "Exceeded the maximum of 1 redirect (redirect_limit).")
  local_fake_ssrfr(function(req) fake_refusal("redirect-limit"))
  expect_identical(
    robots_fetch("http://a/", redirect_limit = 9)$robots$error_message,
    "Exceeded the maximum of 9 redirects (redirect_limit)."
  )
})

test_that("the guard and the loop check judge every hop past five", {
  routes <- list(private = "http://10.0.0.1/",
                 metadata = "http://169.254.169.254/", scheme = "ftp://b/",
                 loop = "/2")
  want <- c(private = "private", metadata = "cloud-metadata",
            scheme = "scheme", loop = NA)
  for (case in names(routes)) {
    router <- fl_chain(7L, end = fake_moved(routes[[case]]))
    local_fake_ssrfr(router$handler)
    row <- robots_fetch("http://a/", redirect_limit = 20)$robots
    expect_identical(row$safety_block_reason, want[[case]], info = case)
    expect_length(router$seen$urls, 8L)
    if (case == "loop") {
      expect_identical(row$terminal_redirect_reason, "loop")
      expect_identical(row$redirect_count, 7L)
    }
  }
})

test_that("ssrfr itself follows ten redirects under a higher limit", {
  # On the wire, so ssrfr's own `max_redirects` bookkeeping is the real one.
  routes <- lapply(1:10, function(i) {
    list(status = 302L, headers = list(Location = sprintf("/%d", i)))
  })
  routes[[11L]] <- list(body = "user-agent: *\ndisallow: /private\n")
  names(routes) <- c("/robots.txt", sprintf("/%d", 1:10))
  server <- local_wire_server(routes)
  row <- robots_fetch(server$url("/"), redirect_limit = 10,
                      fetch_allow_ranges = wire_ranges)$robots
  expect_identical(row$fetch_outcome, "fetched")
  expect_identical(row$redirect_count, 10L)
  expect_length(server$requests(), 11L)
  over <- robots_fetch(server$url("/"), redirect_limit = 9,
                       fetch_allow_ranges = wire_ranges)$robots
  expect_identical(over$terminal_redirect_reason, "over_budget")
  expect_identical(over$redirect_count, 9L)
})

test_that("the policy carries both limits, the connect timeout capped", {
  seen <- new.env(parent = emptyenv())
  testthat::local_mocked_bindings(
    acquire_prepare_hop = function(url, policy, request = NULL, from = NULL) {
      seen$policy <- policy
      fake_refusal("private")
    },
    .package = "robotstxtr"
  )
  cases <- list(
    list(timeout = 30, connect = 12, used = 12),
    list(timeout = 30, connect = 4.2, used = 5),
    list(timeout = 30, connect = 0.1, used = 1),
    list(timeout = 6, connect = 60, used = 6),
    list(timeout = 30, connect = NULL, used = 3),
    list(timeout = 2, connect = NULL, used = 2)
  )
  for (case in cases) {
    row <- robots_fetch("http://a/", timeout = case$timeout,
                        connect_timeout = case$connect)$robots
    expect_equal(seen$policy$connect_timeout, case$used)
    expect_equal(seen$policy$total_timeout, case$timeout)
    expect_identical(row$connect_timeout, case$used)
  }
  robots_fetch("http://a/", redirect_limit = .Machine$integer.max)
  expect_equal(seen$policy$max_redirects, .Machine$integer.max + 1)
})

test_that("each setting reaches the request of every fetching function", {
  # The policy handed to ssrfr for each hop, under one changed setting. Every
  # other field must stay as it is without the change.
  policies <- function(call, args) {
    seen <- fl_local_policies()
    suppressWarnings(do.call(call, args))
    seen$policies
  }
  changes <- list(
    timeout = list(20, c(total_timeout = 20)),
    max_bytes = list(4096, c(max_response_size = 4096)),
    fetch_user_agent = list("mine/1", c(user_agent = "mine/1")),
    safety_level = list("crawler", c(allow_downgrade = TRUE)),
    fetch_allow_ranges = list("10.0.0.0/8", c(allow_ranges = "10.0.0.0/8")),
    redirect_limit = list(9, c(max_redirects = 10)),
    connect_timeout = list(2, c(connect_timeout = 2))
  )
  # The comparisons take the user agent per variant.
  calls <- fl_calls
  calls$robots_compare_fetches <- function(..., fetch_user_agent = NA) {
    robots_compare_fetches(
      data.frame(url = "http://a/x", fetch_user_agent = fetch_user_agent),
      max_requests = 5, ...
    )
  }
  calls$robots_compare_documents <- function(..., fetch_user_agent = NA) {
    robots_compare_documents(
      data.frame(document_id = "a", url = "http://a/x",
                 fetch_user_agent = fetch_user_agent),
      "examplebot", max_requests = 5, ...
    )
  }
  for (entry in names(calls)) {
    default <- policies(calls[[entry]], list())
    expect_length(default, 1L)
    for (arg in names(changes)) {
      change <- changes[[arg]]
      got <- policies(calls[[entry]], stats::setNames(change[1L], arg))
      want <- default[[1L]]
      want[names(change[[2L]])] <- as.list(change[[2L]])
      expect_equal(got, list(want), info = paste(entry, arg))
    }
  }
})

test_that("every variant sends its own agent under the call's settings", {
  seen <- fl_local_policies()
  robots_compare_fetches(
    data.frame(url = "http://a/", fetch_user_agent = c("one", NA, "two"),
               repeats = c(2, 1, 1)),
    max_requests = 9, timeout = 20, redirect_limit = 1
  )
  agents <- vapply(seen$policies, function(p) p$user_agent, character(1L))
  expect_identical(agents[c(1L, 3L, 4L)], c("one", "two", "one"))
  expect_match(agents[[2L]], "^robotstxtr/")
  for (policy in seen$policies) {
    expect_equal(policy$total_timeout, 20)
    expect_equal(policy$max_redirects, 2)
  }

  # A classed column whose own as.list() reorders it.
  registerS3method("as.list", "fl_reversed", function(x, ...) {
    as.list(rev(unclass(x)))
  })
  variants <- data.frame(url = c("http://a/", "http://b/"))
  variants$fetch_user_agent <- structure(
    c("one", "two"), class = c("fl_reversed", "AsIs")
  )
  expect_identical(as.list(variants$fetch_user_agent), list("two", "one"))
  seen <- fl_local_policies()
  out <- robots_compare_fetches(variants, max_requests = 9)
  agents <- vapply(seen$policies, function(p) unclass(p$user_agent),
                   character(1L))
  expect_identical(agents, c("one", "two"))
  expect_identical(as.vector(unclass(out$observations$http_user_agent)),
                   agents)
})

# --- Arguments and records ----------------------------------------------------

test_that("every fetching function refuses a bad limit before any request", {
  local_no_hop()
  bad <- list(
    redirect_limit = list(-1, 5.5, NA_integer_, NaN, Inf, c(5, 6), "5", TRUE,
                          NULL, .Machine$integer.max + 1),
    connect_timeout = list(0, -1, NA_real_, NaN, Inf, c(1, 2), "3", TRUE)
  )
  for (entry in names(fl_calls)) {
    for (arg in names(bad)) {
      for (value in bad[[arg]]) {
        expect_error(
          do.call(fl_calls[[entry]], stats::setNames(list(value), arg)),
          class = paste0("robotstxtr_invalid_", arg),
          info = paste(entry, arg, deparse1(value))
        )
      }
    }
  }
})

test_that("every fetching function uses and records the limits", {
  # The defaults, then a pair of its own; each reaches the file at 7 hops
  # only under the second.
  given <- list(list(), list(redirect_limit = 8, connect_timeout = 6))
  want <- list(list(5L, 3), list(8L, 6))
  for (k in 1:2) {
    local_fake_ssrfr(fl_chain(7L)$handler)
    out <- lapply(fl_calls, do.call, args = given[[k]])
    records <- list(
      out$robots_fetch$robots, out$allowed_by_robots_url$robots,
      as_legacy_robots_decisions_v1(out$robots_evaluate_url_v1)$robots,
      attributes(out$robots_validate_url),
      attributes(out$robots_compare_fetches),
      attributes(out$robots_compare_documents)
    )
    for (i in seq_along(records)) {
      expect_identical(records[[i]]$redirect_limit, want[[k]][[1L]], info = i)
      expect_identical(records[[i]]$connect_timeout, want[[k]][[2L]], info = i)
    }
    for (part in c("results", "evidence")) {
      frame <- out$robots_evaluate_url_v1[[part]]
      expect_identical(frame$redirect_limit, want[[k]][[1L]])
      expect_identical(frame$acquisition_connect_timeout_seconds,
                       want[[k]][[2L]])
    }
    count <- c(5L, 7L)[[k]]
    expect_identical(out$robots_fetch$robots$redirect_count, count)
    expect_identical(out$robots_compare_fetches$observations$redirect_count,
                     count)
    expect_identical(out$robots_compare_documents$documents$redirect_count,
                     count)
  }
  text <- robots_evaluate_text_v1("", "http://a/", "x", "google", "google")
  expect_identical(text$results$redirect_limit, NA_integer_)
  expect_identical(text$evidence$acquisition_connect_timeout_seconds, NA_real_)
})

test_that("a destination read uses the call's settings too", {
  router <- fake_router(list(
    "http://a.com/robots.txt" = fake_moved("http://b.net/home"),
    "http://b.net/home" = fake_page("hi"),
    "http://b.net/robots.txt" = fake_moved("/r1"),
    "http://b.net/r1" = fake_moved("/r2"),
    "http://b.net/r2" = fake_page()
  ))
  local_fake_ssrfr(router$handler)
  out <- robots_fetch("http://a.com/", destination_robots = TRUE,
                      redirect_limit = 1, connect_timeout = 2)
  expect_identical(out$destinations$terminal_redirect_reason, "over_budget")
  expect_identical(out$destinations$redirect_limit, 1L)
  expect_identical(out$destinations$connect_timeout, 2)

  # The destination's own policy, the second one built, is the origin's.
  seen <- new.env(parent = emptyenv())
  handler <- fake_router(list(
    "http://a.com/robots.txt" = fake_moved("http://b.net/home"),
    "http://b.net/home" = fake_page("hi"),
    "http://b.net/robots.txt" = fake_page()
  ))$handler
  testthat::local_mocked_bindings(
    acquire_prepare_hop = function(url, policy, request = NULL, from = NULL) {
      seen[[url]] <- unclass(policy)
      fake_prepare_hop(url, policy, from)
    },
    acquire_fetch = function(binding) fake_fetch(binding, handler),
    .package = "robotstxtr"
  )
  for (call in list(robots_fetch, function(...) {
    allowed_by_robots_url(..., user_agent = "bot")
  })) {
    rm(list = names(seen), envir = seen)
    call("http://a.com/", destination_robots = TRUE, timeout = 20,
         max_bytes = 99, fetch_user_agent = "mine/1", safety_level = "crawler",
         fetch_allow_ranges = "10.0.0.0/8", redirect_limit = 3,
         connect_timeout = 2)
    expect_identical(seen[["http://b.net/robots.txt"]],
                     seen[["http://a.com/robots.txt"]])
    expect_identical(seen[["http://b.net/robots.txt"]]$allow_ranges,
                     "10.0.0.0/8")
  }
})

test_that("the private capture records the limits used", {
  x <- robots_capture("id", include_sensitive = TRUE)
  robots_fetch("http://127.0.0.1/", redirect_limit = 12, connect_timeout = 7,
               capture = x)
  data <- robots_capture_data(x)
  expect_identical(data$controls$redirect_limit, 12L)
  expect_identical(data$controls$connect_timeout, 7)
  expect_equal(data$policy$max_redirects, 13)
  expect_equal(data$policy$connect_timeout, 7)
  evidence <- data$acquisitions[[1L]]$evidence
  expect_identical(evidence$redirect_limit, 12L)
  expect_identical(evidence$acquisition_connect_timeout_seconds, 7)
})

test_that("the validator records the connect timeout the fetch used", {
  # A class with its own reading as a number of seconds.
  registerS3method("as.double", "fl_milliseconds", function(x, ...) {
    unclass(x) / 1000
  })
  given <- structure(2500, class = "fl_milliseconds")
  seen <- fl_local_policies()
  out <- robots_validate_url("http://a/", connect_timeout = given)
  expect_equal(seen$policies[[1L]]$connect_timeout, 3)
  expect_identical(attr(out, "connect_timeout"), 3)
})

test_that("evidence, results and capture record the settings used", {
  # Every setting away from its default.
  args <- list(timeout = 20, max_bytes = 4096, fetch_user_agent = "mine/1",
               safety_level = "crawler", redirect_limit = 9,
               connect_timeout = 2, fetch_allow_ranges = "10.0.0.0/8")
  local_fake_ssrfr(fake_page())
  v1 <- do.call(fl_calls$robots_evaluate_url_v1, args)
  for (frame in v1[c("results", "evidence")]) {
    expect_identical(frame$http_user_agent, "mine/1")
    expect_identical(frame$acquisition_timeout_seconds, 20)
    expect_identical(frame$acquisition_connect_timeout_seconds, 2)
    expect_identical(frame$acquisition_max_bytes, 4096L)
    expect_identical(frame$redirect_limit, 9L)
    expect_false(frame$https_downgrade_guard)
    # Removed with its argument in schema revision 2026-12-24.1.
    expect_false("ssrf_guard" %in% names(frame))
  }
  expect_identical(v1$evidence$safety_level, "crawler")
  expect_identical(v1$evidence$fetch_allow_ranges, list("10.0.0.0/8"))

  x <- robots_capture("id", include_sensitive = TRUE)
  # Refused under every policy, so nothing is dialed.
  do.call(robots_fetch, c(list("http://169.254.169.254/", capture = x), args))
  data <- robots_capture_data(x)
  want <- list(
    fetch_ua = "mine/1", timeout = 20, max_bytes = 4096L,
    safety_level = "crawler", fetch_allow_ranges = "10.0.0.0/8",
    destination_robots = FALSE, method = "GET", protocol = "HTTP/1.1",
    redirect_limit = 9L, connect_timeout = 2
  )
  expect_identical(data$controls, want)
  expect_identical(data$acquisitions[[1L]]$evidence$fetch_allow_ranges,
                   list("10.0.0.0/8"))
})

# --- What an engine would have read -------------------------------------------

test_that("google decides a long chain as it does at its own limit", {
  # Whatever lies past the fifth redirect, Google never got there.
  ends <- list(
    rules = fake_page(), missing = fake_page("", 404L),
    server_error = fake_page("", 503L),
    timeout = function(req) fake_failure("timeout"),
    private = fake_moved("http://10.0.0.1/"), loop = fake_moved("/1"),
    no_location = fake_moved(""), empty = fake_moved("https:///b/x"),
    cut = fake_page(strrep("a", 200))
  )
  columns <- c("policy_status", "policy_action", "policy_reason",
               "policy_provenance", "matcher_status", "url_decision", "reason",
               "matched_line")
  for (end in names(ends)) {
    for (n in c(6L, 9L)) {
      default <- fl_evaluate(fl_chain(n, ends[[end]]), max_bytes = 100)
      raised <- fl_evaluate(fl_chain(n, ends[[end]]), max_bytes = 100,
                            redirect_limit = 20)
      expect_identical(raised$results[columns], default$results[columns],
                       info = paste(end, n))
      expect_identical(raised$results$policy_reason,
                       "redirect_over_budget_as_404", info = paste(end, n))
    }
  }
  # The evidence still says what the fetch reached.
  raised <- fl_evaluate(fl_chain(6L), redirect_limit = 20)
  expect_identical(raised$evidence$evidence_status, "usable_body")
  expect_identical(raised$evidence$redirect_count, 6L)
  legacy <- as_legacy_robots_decisions_v1(raised)$results
  expect_identical(legacy$allowed, NA)
  expect_identical(legacy$decision_source, "fetch_unknown")
})

test_that("a 404 past Google's limit is no legacy missing_allow", {
  for (limit in c(5, 20)) {
    row <- as_legacy_robots_decisions_v1(
      fl_evaluate(fl_chain(6L, fake_page("", 404L)), redirect_limit = limit)
    )$results
    expect_identical(row$allowed, NA)
    expect_identical(row$decision_source, "fetch_unknown")
  }
  row <- as_legacy_robots_decisions_v1(
    fl_evaluate(fl_chain(5L, fake_page("", 404L)), redirect_limit = 20)
  )$results
  expect_identical(row$decision_source, "missing_allow")
})

test_that("a chain within an engine's limit is read whatever the limit", {
  for (limit in c(5, 20)) {
    row <- fl_evaluate(fl_chain(5L), redirect_limit = limit)$results
    expect_identical(row$reason, "rule_disallow")
  }
  # A sixth 3xx that names no target is no sixth redirect.
  row <- fl_evaluate(fl_chain(5L, fake_moved("")), redirect_limit = 20)
  expect_identical(row$results$policy_reason, "policy_documentation_gap")
})

test_that("each ruleset reads a long chain up to its own engine's limit", {
  reason <- function(n, ...) {
    fl_evaluate(fl_chain(n), redirect_limit = 20, ...)$results$policy_reason
  }
  expect_identical(reason(6L, "yandex", "yandex", "YandexBot"),
                   "policy_documentation_gap")
  expect_identical(reason(5L, "yandex", "yandex", "YandexBot"),
                   "http_200_use_rules")
  for (ruleset in c("rfc9309", "assumed_rfc9309")) {
    expect_identical(reason(20L, ruleset, "rfc9309"), "http_200_use_rules")
  }
  for (reader in c("claude", "chatgpt")) {
    token <- c(claude = "Claude-User", chatgpt = "ChatGPT-User")[[reader]]
    expect_identical(reason(6L, NULL, token = token, reader = reader),
                     "http_200_use_rules")
    expect_identical(reason(7L, NULL, token = token, reader = reader),
                     "policy_documentation_gap")
  }
  expect_identical(
    reason(6L, NULL, token = "GoogleAgent-URLContext", reader = "gemini"),
    "policy_documentation_gap"
  )
  expect_identical(reason(10L, "bing", "bing", "bingbot"),
                   "policy_documentation_gap")
  expect_identical(reason(11L, "bing", "bing", "bingbot"),
                   "redirect_past_limit_allow_all")
})

test_that("bing reads a chain past its ten redirects as no robots.txt (#125)", {
  # Bingbot stopped after the tenth of twenty and then fetched a page that the
  # file behind them blocks (design/crawler-fetch-probes.md).
  columns <- c("policy_status", "policy_action", "policy_reason",
               "policy_provenance", "url_decision", "reason")
  want <- c("evaluated", "allow_all", "redirect_past_limit_allow_all",
            "observed", "allow", "policy_allow_all")
  bing <- function(n, limit, end = fake_page()) {
    fl_evaluate(fl_chain(n, end), "bing", "bing", "bingbot",
                redirect_limit = limit)$results[columns]
  }
  ends <- list(
    rules = fake_page(), server_error = fake_page("", 503L),
    timeout = function(req) fake_failure("timeout"),
    private = fake_moved("http://10.0.0.1/"), loop = fake_moved("/1")
  )
  for (end in names(ends)) {
    # Reached past ten, or stopped by the fetch once ten were followed.
    for (limit in c(20, 10)) {
      expect_identical(unlist(bing(11L, limit, ends[[end]]), use.names = FALSE),
                       want, info = paste(end, limit))
    }
  }
})

test_that("a fetch that stops within Bing's ten keeps its answer (#125)", {
  # The fetch's own limit stopped it, and Bingbot would go on.
  for (n in c(11L, 20L)) {
    for (limit in 5:9) {
      row <- fl_evaluate(fl_chain(n), "bing", "bing", "bingbot",
                         redirect_limit = limit)$results
      info <- paste(n, limit)
      expect_identical(row$policy_status, "documentation_gap", info = info)
      expect_identical(row$policy_reason, "policy_documentation_gap",
                       info = info)
      expect_identical(row$url_decision, NA_character_, info = info)
    }
  }
})

test_that("a limit under five leaves every ruleset undecided", {
  for (ruleset in c("google", "yandex", "bing", "rfc9309",
                    "assumed_rfc9309")) {
    row <- fl_evaluate(fl_chain(4L), ruleset, redirect_limit = 3)$results
    expect_identical(row$policy_status, "not_evaluated", info = ruleset)
    expect_identical(row$reason, "redirect_limit_below_five", info = ruleset)
    expect_identical(row$url_decision, NA_character_, info = ruleset)
  }
})

test_that("the contract publishes a limit for every ruleset and AI reader", {
  limits <- robots_engine_contract_v1()$redirect_limits
  expect_setequal(limits$ruleset[is.na(limits$reader)], engine_rulesets_v1())
  expect_setequal(stats::na.omit(limits$reader), agent_preset_ids_v1())
  expect_identical(robots_engine_contract_v2()$redirect_limits, limits)
})

test_that("compared documents keep a file past Google's limit apart", {
  # One body, three redirects away and seven: Google reads only the first.
  routes <- c(lapply(sprintf("/%d", 1:7), fake_moved), list(fake_page()))
  names(routes) <- c("http://a/robots.txt", sprintf("http://a/%d", 1:7))
  routes[["http://b/robots.txt"]] <- fake_moved("http://a/5")
  local_fake_ssrfr(fake_router(routes)$handler)
  out <- robots_compare_documents(
    data.frame(document_id = c("a", "b"), url = c("http://a/", "http://b/")),
    "Googlebot",
    readers = c("google", "yandex"), urls = "/private",
    derive_probes = FALSE, max_requests = 50, redirect_limit = 10
  )
  expect_identical(out$documents$redirect_count, c(7L, 3L))
  google <- out$cells[out$cells$reader == "google", ]
  google <- google[order(google$redirects_past_five), ]
  expect_identical(google$redirects_past_five, c(0L, 2L))
  expect_identical(google$reason, c("rule_disallow", "policy_allow_all"))
  expect_identical(anyDuplicated(out$cells[c(
    "body_label", "redirects_past_five", "reader", "token", "probe_id"
  )]), 0L)
})

test_that("compared documents show where Bing stops reading a file (#125)", {
  # One body, ten redirects away and eleven: Bing reads only the first.
  routes <- c(lapply(sprintf("/%d", 1:11), fake_moved), list(fake_page()))
  names(routes) <- c("http://a/robots.txt", sprintf("http://a/%d", 1:11))
  routes[["http://b/robots.txt"]] <- fake_moved("http://a/2")
  local_fake_ssrfr(fake_router(routes)$handler)
  out <- robots_compare_documents(
    data.frame(document_id = c("a", "b"), url = c("http://a/", "http://b/")),
    "bingbot", readers = "bing", urls = "/private",
    derive_probes = FALSE, max_requests = 50, redirect_limit = 20
  )
  expect_identical(out$documents$redirect_count, c(11L, 10L))
  cells <- out$cells[order(out$cells$redirects_past_five), ]
  expect_identical(cells$redirects_past_five, c(5L, 6L))
  expect_identical(cells$reason,
                   c("policy_documentation_gap", "policy_allow_all"))
})

test_that("neither a grouping nor a reading follows the default limit", {
  # The default is the fetch's own; five in the key and in the readings is
  # not. The same calls, with an explicit limit, under another default.
  read <- function() {
    routes <- c(lapply(sprintf("/%d", 1:7), fake_moved), list(fake_page()))
    names(routes) <- c("http://a/robots.txt", sprintf("http://a/%d", 1:7))
    routes[["http://b/robots.txt"]] <- fake_moved("http://a/5")
    local_fake_ssrfr(fake_router(routes)$handler)
    urls <- c("http://a/private", "http://b/private")
    validated <- lapply(c(3, 6, 10), function(limit) {
      robots_validate_url(urls, redirect_limit = limit)$diagnostics
    })
    compared <- robots_compare_documents(
      data.frame(document_id = c("a", "b"), url = urls), "Googlebot",
      readers = c("google", "yandex"), urls = "/private",
      derive_probes = FALSE, max_requests = 50, redirect_limit = 10
    )
    evaluated <- robots_evaluate_url_v1(urls, "Googlebot", "google", "google",
                                        redirect_limit = 10)$results
    list(validated, compared$cells, evaluated$policy_reason)
  }
  want <- read()
  expect_identical(want[[2L]]$redirects_past_five, c(2L, 0L, 2L, 0L))
  expect_identical(want[[3L]],
                   c("redirect_over_budget_as_404", "http_200_use_rules"))
  testthat::local_mocked_bindings(acquire_redirect_limit = 20L,
                                  .package = "robotstxtr")
  expect_identical(read(), want)
})

test_that("evaluator and validator agree on where Google stops", {
  # The validator's own row for a file, or its message for a failure, names
  # Google's stop exactly when the evaluator reads the chain as a 404.
  stops <- "Google: stops after five redirects and treats it as a 404"
  ends <- list(fake_page(), fake_page("", 503L), fake_moved("/1"))
  for (end in ends) {
    for (n in 4:7) {
      for (limit in c(5, 6, 20)) {
        router <- fl_chain(n, end)
        reason <- fl_evaluate(router, redirect_limit = limit)$results
        d <- fl_validate(router, redirect_limit = limit)
        expect_identical(
          any(grepl(stops, d$message)),
          identical(reason$policy_reason, "redirect_over_budget_as_404"),
          info = paste(n, limit)
        )
      }
    }
  }
})

# --- The validator ------------------------------------------------------------

test_that("the validator says a file lies past the redirects Google follows", {
  d <- fl_validate(fl_chain(7L), redirect_limit = 10)
  row <- d[d$code == "redirect_past_engine_limit", ]
  expect_identical(row$severity, "warning")
  expect_match(row$message, "followed 7 redirects", fixed = TRUE)
  expect_match(row$message, "Google: stops after five", fixed = TRUE)
  expect_match(row$message, "observed following ten", fixed = TRUE)
  expect_match(d$message[d$code == "redirect_other_path"],
               "follows the whole chain", fixed = TRUE)
  d <- fl_validate(fl_chain(11L), redirect_limit = 20)
  expect_match(d$message[d$code == "redirect_past_engine_limit"],
               paste("Bing: observed to stop after ten redirects and to crawl",
                     "as if there were no robots.txt"), fixed = TRUE)
  d <- fl_validate(fl_chain(5L), redirect_limit = 10)
  expect_false("redirect_past_engine_limit" %in% d$code)
})

test_that("an outcome past five redirects gets no Google reading of its own", {
  stopped <- "Google: stops after five redirects and treats it as a 404"
  ends <- list(
    acquisition_http_5xx = fake_page("", 503L),
    acquisition_transport_failed = function(req) fake_failure("timeout"),
    acquisition_redirect_loop = fake_moved("/1"),
    acquisition_redirect_empty_authority = fake_moved("https:///b/x"),
    acquisition_redirect_non_http = fake_moved("ftp://b/"),
    acquisition_http_other_2xx = fake_page(status = 203L),
    acquisition_partial_response = fake_page(status = 206L),
    acquisition_safety_refused = function(req) fake_refusal("private")
  )
  for (code in names(ends)) {
    d <- fl_validate(fl_chain(6L, ends[[code]]), redirect_limit = 10)
    expect_match(d$message[d$code == code], stopped, fixed = TRUE, info = code)
    d <- fl_validate(fl_chain(2L, ends[[code]]), redirect_limit = 10)
    expect_no_match(d$message[d$code == code], stopped, fixed = TRUE,
                    info = code)
  }
})

test_that("a refused address past five redirects is not called unread", {
  refused <- function(req) fake_refusal("private")
  d <- fl_validate(fl_chain(6L, refused), redirect_limit = 10)
  expect_no_match(d$message, "no engine reading applies", fixed = TRUE)
  expect_match(d$message, "The chain met 6 redirects.", fixed = TRUE)
  d <- fl_validate(fl_chain(2L, refused), redirect_limit = 10)
  expect_match(d$message, "so no engine reading applies.", fixed = TRUE)
})

test_that("a fetch out of redirects says which engine could go on", {
  # Bing was observed following ten: at nine followed the tenth is still its
  # to follow, at ten the eleventh is not. What lies there is never claimed.
  message_at <- function(limit) {
    d <- fl_validate(fl_chain(12L), redirect_limit = limit)
    expect_identical(d$code, "acquisition_redirect_over_budget")
    expect_identical(d$severity, "error")
    d$message
  }
  expect_identical(message_at(5), paste(
    "Exceeded the maximum of five redirects: the fetch followed 5 and stopped",
    "before testing the next target, so what is there is unknown. Google:",
    "stops after five redirects and treats it as a 404, which places no",
    "restrictions on crawling; Yandex: not documented past five redirects;",
    "Bing: observed following ten redirects, so it may go on to that target.",
    "See robots_engine_contract_v1()."
  ))
  expect_match(message_at(9), "followed 9 and stopped", fixed = TRUE)
  expect_match(message_at(9), "Bing: observed following ten redirects, so",
               fixed = TRUE)
  expect_match(message_at(10), "followed 10 and stopped", fixed = TRUE)
  expect_match(message_at(10), paste(
    "Bing: observed to stop after ten redirects and to crawl as if there were",
    "no robots.txt, which places no restrictions on crawling."
  ), fixed = TRUE)
})

test_that("evaluator and validator agree on where Bing stops (#125)", {
  stops <- "Bing: observed to stop after ten redirects"
  for (n in 9:12) {
    for (limit in c(5, 9, 10, 11, 20)) {
      router <- fl_chain(n)
      row <- fl_evaluate(router, "bing", "bing", "bingbot",
                         redirect_limit = limit)$results
      d <- fl_validate(router, redirect_limit = limit)
      expect_identical(
        any(grepl(stops, d$message, fixed = TRUE)),
        identical(row$policy_reason, "redirect_past_limit_allow_all"),
        info = paste(n, limit)
      )
    }
  }
})

test_that("a limit under five gives the validator no engine reading", {
  d <- fl_validate(fl_chain(3L), redirect_limit = 2)
  expect_identical(d$code, "acquisition_redirect_over_budget")
  expect_match(d$message, "Exceeded the maximum of 2 redirects", fixed = TRUE)
  expect_match(d$message, paste(
    "the fetch's own limit, under the five redirects RFC 9309 asks crawlers",
    "to follow at least, so no engine reading applies."
  ), fixed = TRUE)
  expect_no_match(d$message, "Google", fixed = TRUE)
})
