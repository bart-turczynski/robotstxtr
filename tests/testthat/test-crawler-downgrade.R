# `safety_level = "crawler"` follows an https to http redirect as an
# ordinary hop within the five-redirect budget (ADR 0001 section 3; RFC 9309
# section 2.3.1.2); `strict` refuses the downgrade. The fake checks each hop
# with ssrfr's own ssrf_inspect_url() under the policy production built, so
# it honors the downgrade flag as ssrfr does.

cd_body <- "user-agent: *\ndisallow: /private\n"

cd_downgrade_chain <- function() {
  fake_router(list(
    "https://a/robots.txt" = function(req) {
      fake_response(301L, headers = list(Location = "http://a/robots.txt"))
    },
    "http://a/robots.txt" = function(req) fake_response(200L, body = cd_body)
  ))
}

test_that("crawler follows https -> 301 -> http -> 200 as one hop", {
  chain <- cd_downgrade_chain()
  local_fake_ssrfr(chain$handler)
  x <- robots_evaluate_url_v1(
    "https://a/private/x", "Googlebot", "google", "google",
    safety_level = "crawler"
  )
  expect_identical(chain$seen$urls,
                   c("https://a/robots.txt", "http://a/robots.txt"))
  e <- x$evidence
  expect_identical(e$evidence_status, "usable_body")
  expect_identical(e$redirect_count, 1L)
  expect_identical(e$terminal_redirect_reason, "none")
  expect_true(is.na(e$safety_block_reason))
  expect_identical(e$final_http_status, 200L)
  expect_identical(e$safety_level, "crawler")
  expect_false(e$https_downgrade_guard)
  expect_false(x$results$https_downgrade_guard)
  hops <- e$redirect_hops[[1L]]
  expect_length(hops, 1L)
  expect_identical(hops[[1L]]$from_url, "https://a/robots.txt")
  expect_identical(hops[[1L]]$status, 301L)
  expect_identical(hops[[1L]]$location_target, "http://a/robots.txt")
  expect_identical(x$results$url_decision, "disallow")
})

test_that("strict refuses the same chain as https_downgrade", {
  chain <- cd_downgrade_chain()
  local_fake_ssrfr(chain$handler)
  x <- robots_evaluate_url_v1(
    "https://a/private/x", "Googlebot", "google", "google",
    safety_level = "strict"
  )
  # The http hop is never requested.
  expect_identical(chain$seen$urls, "https://a/robots.txt")
  e <- x$evidence
  expect_identical(e$evidence_status, "safety_refused")
  expect_identical(e$safety_block_reason, "https_downgrade")
  expect_identical(e$terminal_redirect_reason, "downgrade")
  expect_identical(e$redirect_count, 0L)
  expect_true(e$https_downgrade_guard)
  expect_true(is.na(x$results$url_decision))
})

test_that("the legacy entry points follow the downgrade under crawler", {
  local_fake_ssrfr(cd_downgrade_chain()$handler)
  f <- robots_fetch("https://a/x", safety_level = "crawler")
  expect_identical(f$robots$fetch_outcome, "fetched")
  expect_identical(f$robots$redirect_count, 1L)
  expect_identical(f$robots$effective_url, "http://a/robots.txt")
  expect_identical(f$robots$terminal_redirect_reason, "none")

  d <- allowed_by_robots_url(
    "https://a/private/x", "Googlebot", safety_level = "crawler"
  )
  expect_false(d$results$allowed)

  v <- robots_validate_url("https://a/x", safety_level = "crawler")
  expect_false("acquisition_redirect_downgrade" %in% v$diagnostics$code)
  v <- robots_validate_url("https://a/x")
  expect_true("acquisition_redirect_downgrade" %in% v$diagnostics$code)

  strict <- robots_fetch("https://a/x")
  expect_identical(strict$robots$fetch_outcome, "redirect_error")
  expect_identical(strict$robots$terminal_redirect_reason, "downgrade")
})

test_that("a downgrade spends the five-redirect budget like any hop", {
  # https://a/robots.txt -> http://a/1 -> ... -> http://a/6: the sixth
  # redirect is over the five-hop budget (RFC 9309 section 2.3.1.2).
  routes <- list(
    "https://a/robots.txt" = function(req) {
      fake_response(301L, headers = list(Location = "http://a/1"))
    }
  )
  for (i in 1:5) {
    routes[[sprintf("http://a/%d", i)]] <- local({
      next_url <- sprintf("http://a/%d", i + 1L)
      function(req) fake_response(301L, headers = list(Location = next_url))
    })
  }
  #
  # The budget asserted here is production's own count, not the fake's.
  # Production hands ssrfr `max_redirects` one over the budget (six), so
  # the fake's "redirect-limit" refusal could fire only on a seventh hop,
  # which this chain never reaches: the sixth 3xx ends the chain in
  # production's loop, with its Location recorded. Each hop's policy is
  # captured to show the fake's limit stays out of reach.
  router <- fake_router(routes)
  local_fake_ssrfr(router$handler)
  policies <- new.env(parent = emptyenv())
  policies$max_redirects <- integer()
  testthat::local_mocked_bindings(
    acquire_prepare_hop = function(url, policy, request = NULL, from = NULL) {
      policies$max_redirects <- c(policies$max_redirects,
                                  as.integer(policy$max_redirects))
      fake_prepare_hop(url, policy, from)
    },
    .package = "robotstxtr"
  )
  e <- robots_evaluate_url_v1(
    "https://a/x", "Googlebot", "google", "google", safety_level = "crawler"
  )$evidence
  expect_identical(policies$max_redirects, rep(6L, 6L))
  expect_identical(e$evidence_status, "redirect_over_budget")
  expect_identical(e$terminal_redirect_reason, "over_budget")
  expect_identical(e$redirect_count, 5L)
  expect_length(router$seen$urls, 6L)
  hops <- e$redirect_hops[[1L]]
  expect_length(hops, 6L)
  expect_identical(hops[[6L]]$location_target, "http://a/6")
})

test_that("crawler still refuses a loopback target, as unreachable_local", {
  # Never dialed (RFC 6890 loopback), and recorded as an address a public
  # crawler could not reach either.
  router <- fake_router(list(
    "https://a/robots.txt" = function(req) {
      fake_response(301L, headers = list(Location = "http://127.0.0.1/r"))
    }
  ))
  local_fake_ssrfr(router$handler)
  e <- robots_evaluate_url_v1(
    "https://a/x", "Googlebot", "google", "google", safety_level = "crawler"
  )$evidence
  expect_identical(router$seen$urls, "https://a/robots.txt")
  expect_identical(e$safety_block_reason, "loopback")
  expect_identical(e$evidence_status, "unreachable_local")
  expect_identical(e$legacy_fetch_outcome, "ssrf_blocked")
})
