# One request per origin (design/PRD.md section 6.5): which rows cause a
# request, in which order, and how the results map back. Each entry point
# decides eligibility by its own rules, so each is tested through itself.

ab_router <- function() {
  fake_router(list(
    "http://a.test/robots.txt" = fake_page(),
    "http://b.test/robots.txt" = fake_page("", 404L),
    "http://c.test/robots.txt" = function(req) fake_failure("timeout")
  ))
}

# A, B, A, B, with a first row that may cause no request.
ab_urls <- c("http://a.test/private", "http://b.test/x", "http://a.test/ok",
             "http://b.test/y")
ab_ids <- c(NA, "robots_1", "robots_2", "robots_1")
ab_requests <- c("http://b.test/robots.txt", "http://a.test/robots.txt")

test_that("an unusable agent or token leaves its row without a source", {
  router <- ab_router()
  local_fake_ssrfr(router$handler)
  out <- allowed_by_robots_url(ab_urls, c("", "bot", "bot", "bot"))
  expect_identical(router$seen$urls, ab_requests)
  expect_identical(out$results$source_id, ab_ids)
  expect_identical(out$robots$robots_url, ab_requests)
  expect_identical(out$results$robots_url,
                   ab_requests[c(NA, 1L, 2L, 1L)])
  expect_identical(out$results$http_status, c(NA, 404L, 200L, 404L))
  expect_identical(out$results$fetch_outcome,
                   c("input_invalid", "missing", "fetched", "missing"))
  expect_identical(out$results$error_class,
                   c("robots_invalid_user_agent", NA, NA, NA))

  router <- ab_router()
  local_fake_ssrfr(router$handler)
  out <- robots_evaluate_url_v1(ab_urls, c("no token", "bot", "bot", "bot"),
                                "google", "google")
  expect_identical(router$seen$urls, ab_requests)
  expect_identical(out$results$source_id, ab_ids)
  expect_identical(out$evidence$requested_url, ab_requests)
  expect_identical(out$evidence$source_id, c("robots_1", "robots_2"))
  expect_identical(is.na(out$results$url_decision), c(TRUE, rep(FALSE, 3L)))
})

test_that("robots_fetch() takes a source for every readable URL", {
  router <- ab_router()
  local_fake_ssrfr(router$handler)
  out <- robots_fetch(c("not-a-url", ab_urls[-1L]))
  expect_identical(router$seen$urls, ab_requests)
  expect_identical(out$map$source_id, ab_ids)
  expect_identical(out$robots$source_id, c("robots_1", "robots_2"))
})

test_that("no eligible input means no request and empty sources", {
  local_no_hop()
  for (urls in list(character(), c("not-a-url", NA, ""))) {
    n <- length(urls)
    fetched <- robots_fetch(urls)
    expect_identical(fetched$map$source_id, rep(NA_character_, n))
    expect_identical(nrow(fetched$robots), 0L)
    allowed <- allowed_by_robots_url(urls, "bot")
    expect_identical(allowed$results$source_id, rep(NA_character_, n))
    expect_identical(nrow(allowed$robots), 0L)
    v1 <- robots_evaluate_url_v1(urls, "bot", "google", "google")
    expect_identical(v1$results$source_id, rep(NA_character_, n))
    expect_identical(nrow(v1$evidence), 0L)
  }
})

test_that("one origin's failure is its own, and each is asked once", {
  urls <- c("http://c.test/1", "http://a.test/private", "http://c.test/2",
            "http://b.test/", "http://A.test:80/ok")
  want <- c("http://c.test/robots.txt", "http://a.test/robots.txt",
            "http://b.test/robots.txt")
  outcomes <- c("timeout", "fetched", "timeout", "missing", "fetched")
  calls <- list(
    function() robots_fetch(urls)$map$fetch_outcome,
    function() allowed_by_robots_url(urls, "bot")$results$fetch_outcome,
    function() {
      out <- robots_evaluate_url_v1(urls, "bot", "google", "google")
      out$evidence$legacy_fetch_outcome[
        match(out$results$source_id, out$evidence$source_id)
      ]
    }
  )
  for (call in calls) {
    router <- ab_router()
    local_fake_ssrfr(router$handler)
    expect_identical(call(), outcomes)
    expect_identical(router$seen$urls, want)
  }
})

test_that("an acquisition error stops the call at the first origin with one", {
  calls <- list(
    function(url) robots_fetch(url),
    function(url) allowed_by_robots_url(url, "bot"),
    function(url) robots_evaluate_url_v1(url, "bot", "google", "google")
  )
  for (call in calls) {
    seen <- new.env(parent = emptyenv())
    local_fake_ssrfr(function(req) {
      seen$urls <- c(seen$urls, req$url)
      if (length(seen$urls) > 1L) {
        stop(structure(
          class = c("ssrfr_error", "error", "condition"),
          list(message = paste("defect at", req$url), call = NULL)
        ))
      }
      fake_response(200L)
    })
    err <- expect_error(
      call(c("http://a.test/", "http://b.test/", "http://c.test/")),
      class = "robotstxtr_acquisition_error"
    )
    # The URL is in the `detail` field, never in the message (#83).
    expect_identical(err$detail, "defect at http://b.test/robots.txt")
    expect_no_match(conditionMessage(err), "http", fixed = TRUE)
    expect_length(seen$urls, 2L)
  }
})

# ssrfr checks each of the 65,535 ports when it builds a policy, so a call
# builds one for all its origins and destinations (#269).
local_policy_count <- function(env = parent.frame()) {
  build <- acquire_policy
  count <- new.env(parent = emptyenv())
  count$built <- 0L
  testthat::local_mocked_bindings(
    acquire_policy = function(settings) {
      count$built <- count$built + 1L
      build(settings)
    },
    .package = "robotstxtr", .env = env
  )
  count
}

test_that("a call builds its policy once, and none without a request", {
  routes <- list(
    "http://a.test/robots.txt" = fake_page(),
    "http://b.test/robots.txt" = fake_moved("http://d.test/"),
    "http://c.test/robots.txt" = fake_moved("http://e.test/"),
    "http://d.test/" = fake_page("<html></html>"),
    "http://e.test/" = fake_page("<html></html>"),
    "http://d.test/robots.txt" = fake_page(),
    "http://e.test/robots.txt" = fake_page()
  )
  urls <- c("http://a.test/", "http://b.test/", "http://c.test/")
  calls <- list(
    function(url) robots_fetch(url, destination_robots = TRUE),
    function(url) allowed_by_robots_url(url, "bot", destination_robots = TRUE),
    function(url) robots_evaluate_url_v1(url, "bot", "google", "google")
  )
  for (i in seq_along(calls)) {
    router <- fake_router(routes)
    local_fake_ssrfr(router$handler)
    count <- local_policy_count()
    calls[[i]](urls)
    expect_length(router$seen$urls, if (i == 3L) 5L else 7L)
    expect_identical(count$built, 1L)
    calls[[i]]("not-a-url")
    expect_identical(count$built, 1L)
  }
})

test_that("compared fetches share a policy only under the same User-Agent", {
  seen <- new.env(parent = emptyenv())
  local_fake_ssrfr(function(req) {
    seen$agents <- c(seen$agents, req$user_agent)
    fake_response(200L)
  })
  count <- local_policy_count()
  variants <- data.frame(
    url = "http://a.test/", fetch_user_agent = c("One/1", "Two/2", "One/1"),
    repeats = c(2, 2, 1)
  )
  out <- robots_compare_fetches(variants, max_requests = 10)
  expect_identical(count$built, 2L)
  agents <- seen$agents
  expect_identical(agents, c("One/1", "Two/2", "One/1", "One/1", "Two/2"))
  expect_identical(out$observations$http_user_agent, agents)
  # Past the limit each observation builds its own, and sends the same.
  local_mocked_bindings(compare_max_policies = 1L)
  again <- robots_compare_fetches(variants, max_requests = 10)
  expect_identical(count$built, 7L)
  again$observations$fetched_at <- out$observations$fetched_at
  expect_identical(again$observations, out$observations)
})
