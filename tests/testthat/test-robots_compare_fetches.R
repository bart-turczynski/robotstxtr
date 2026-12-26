# Budgeted fetch comparison: robots_compare_fetches().
# Covers max_requests accounting across redirects, round-robin repeats leaving
# not_requested on budget exhaustion, refused targets spending 0 requests vs
# redirect-to-refused spending 1, byte-identical body labels, truncated bodies
# never sharing labels, per-variant User-Agent, and raw cache metadata.

test_that("byte-identical bodies share a label; different or cut ones do not", {
  router <- fake_router(list(
    "http://a.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /x\n")
    },
    "http://b.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /x\n")
    },
    "http://c.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /y\n")
    }
  ))
  local_fake_ssrfr(router$handler)

  variants <- data.frame(
    label = c("a", "b", "c"),
    url = c("http://a.test/p", "http://b.test/p", "http://c.test/p"),
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_fetches(variants, max_requests = 5L)
  expect_s3_class(cmp, "robots_fetch_comparison")
  obs <- cmp$observations
  expect_identical(nrow(obs), 3L)
  expect_identical(obs$body_label[[1L]], obs$body_label[[2L]])
  expect_false(identical(obs$body_label[[1L]], obs$body_label[[3L]]))
  expect_length(router$seen$urls, 3L)

  # A truncated body never shares a label even with identical stored bytes.
  long_body <- paste0("User-agent: *\n# ", strrep("z", 2000L), "\n")
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = long_body)
  })
  v_cut <- data.frame(
    label = c("v1", "v2"),
    url = c("http://cut1.test/p", "http://cut2.test/p"),
    stringsAsFactors = FALSE
  )
  cmp_cut <- robots_compare_fetches(
    v_cut, max_requests = 4L, max_bytes = 200L
  )
  expect_true(all(cmp_cut$observations$body_truncated))
  expect_false(identical(
    cmp_cut$observations$body_label[[1L]],
    cmp_cut$observations$body_label[[2L]]
  ))
})

test_that("max_requests counts redirect hops and round-robin cuts cleanly", {
  router <- fake_router(list(
    "http://r1.test/robots.txt" = function(req) {
      fake_response(
        301L, headers = list(Location = "http://r1.test/final.txt")
      )
    },
    "http://r1.test/final.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nAllow: /\n")
    },
    "http://r2.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /\n")
    }
  ))
  local_fake_ssrfr(router$handler)

  # r1 spends 2 requests (redirect + target), leaving 1 for r2's first pass;
  # repeat 2 on both variants is cut as not_requested.
  variants <- data.frame(
    label = c("r1", "r2"),
    url = c("http://r1.test/a", "http://r2.test/a"),
    repeats = c(2L, 2L),
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_fetches(variants, max_requests = 3L)
  obs <- cmp$observations
  expect_identical(nrow(obs), 4L)
  expect_identical(
    obs$fetch_outcome[obs$repeat_index == 1L], c("fetched", "fetched")
  )
  expect_identical(
    obs$observation_status[obs$repeat_index == 2L],
    c("not_requested", "not_requested")
  )
  expect_true(all(is.na(obs$fetch_outcome[obs$repeat_index == 2L])))
  expect_length(router$seen$urls, 3L)
})

test_that("refused target spends 0 budget; redirect to refused spends 1", {
  router <- fake_router(list(
    "http://redir.test/robots.txt" = function(req) {
      fake_response(
        302L, headers = list(Location = "http://127.0.0.1/robots.txt")
      )
    },
    "http://ok.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nAllow: /\n")
    }
  ))
  local_fake_ssrfr(router$handler)

  variants <- data.frame(
    label = c("ssrf", "redir_ssrf", "ok"),
    url = c("http://127.0.0.1/a", "http://redir.test/a", "http://ok.test/a"),
    stringsAsFactors = FALSE
  )
  # Budget of 2: ssrf spends 0, redir_ssrf spends 1, ok spends 1 -> all run.
  cmp <- robots_compare_fetches(variants, max_requests = 2L)
  expect_identical(
    cmp$observations$fetch_outcome, c("ssrf_blocked", "ssrf_blocked", "fetched")
  )
  expect_length(router$seen$urls, 2L)
})

test_that("per-variant User-Agent and raw cache headers are preserved", {
  state <- new.env(parent = emptyenv())
  state$uas <- character()
  local_fake_ssrfr(function(req) {
    state$uas <- c(state$uas, req$user_agent)
    body <- if (grepl("BotA", req$user_agent, fixed = TRUE)) {
      "User-agent: *\nDisallow: /a\n"
    } else {
      "User-agent: *\nDisallow: /b\n"
    }
    fake_response(
      200L, url = req$url,
      headers = list(
        "Cache-Control" = "max-age=600",
        "ETag" = "\"v1\"",
        "Vary" = "User-Agent"
      ),
      body = body
    )
  })

  variants <- data.frame(
    label = c("a", "default"),
    url = c("http://ua.test/x", "http://ua.test/x"),
    fetch_user_agent = c("BotA/1.0", NA_character_),
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_fetches(variants, max_requests = 4L)
  obs <- cmp$observations
  expect_identical(state$uas[[1L]], "BotA/1.0")
  expect_false(is.na(state$uas[[2L]]))
  expect_true(nzchar(state$uas[[2L]], keepNA = TRUE))
  expect_false(identical(obs$body_label[[1L]], obs$body_label[[2L]]))
  expect_identical(obs$cache_control, c("max-age=600", "max-age=600"))
  expect_identical(obs$etag, c("\"v1\"", "\"v1\""))
  expect_identical(obs$vary, c("User-Agent", "User-Agent"))
})

test_that("invalid variants, repeats, user agents and budgets abort cleanly", {
  local_no_fetch()
  expect_error(
    robots_compare_fetches(list(url = "http://a.test/"), max_requests = 5L),
    class = "robotstxtr_invalid_variants"
  )
  expect_error(
    robots_compare_fetches(
      data.frame(label = "a", stringsAsFactors = FALSE), max_requests = 5L
    ),
    class = "robotstxtr_invalid_variants"
  )
  expect_error(
    robots_compare_fetches(
      data.frame(
        label = "a", url = 123, stringsAsFactors = FALSE
      ),
      max_requests = 5L
    ),
    class = "robotstxtr_invalid_variants"
  )
  expect_error(
    robots_compare_fetches(
      data.frame(
        label = "a", url = "http://a.test/", extra = 1,
        stringsAsFactors = FALSE
      ),
      max_requests = 5L
    ),
    class = "robotstxtr_invalid_variants"
  )
  expect_error(
    robots_compare_fetches(
      data.frame(
        label = "a", url = "http://a.test/", repeats = 0L,
        stringsAsFactors = FALSE
      ),
      max_requests = 5L
    ),
    class = "robotstxtr_invalid_variants"
  )
  expect_error(
    robots_compare_fetches(
      data.frame(
        label = "a", url = "http://a.test/", repeats = 20000L,
        stringsAsFactors = FALSE
      ),
      max_requests = 5L
    ),
    class = "robotstxtr_invalid_variants"
  )
  expect_error(
    robots_compare_fetches(
      data.frame(
        label = "a", url = "http://a.test/", fetch_user_agent = "Bad\r\nUA",
        stringsAsFactors = FALSE
      ),
      max_requests = 5L
    ),
    class = "robotstxtr_invalid_fetch_user_agent"
  )
  expect_error(
    robots_compare_fetches(
      data.frame(label = "a", url = "http://a.test/", stringsAsFactors = FALSE),
      max_requests = 0L
    ),
    class = "robotstxtr_error"
  )
  expect_error(
    robots_compare_fetches(
      data.frame(label = "a", url = "http://a.test/", stringsAsFactors = FALSE),
      max_requests = Inf
    ),
    class = "robotstxtr_error"
  )
  expect_error(
    robots_compare_fetches(
      data.frame(label = "a", url = "http://a.test/", stringsAsFactors = FALSE),
      max_requests = 5L,
      fetch_allow_ranges = "not-a-cidr"
    ),
    class = "robotstxtr_error"
  )
})

# One variant per HTTP User-Agent; `answers` holds what each one gets.
compare_agents_of <- function(answers, ...) {
  local_fake_ssrfr(function(req) answers[[req$user_agent]])
  robots_compare_fetches(
    data.frame(url = "https://a.test/", fetch_user_agent = names(answers)),
    max_requests = 10L, ...
  )
}

compare_n <- function(x, fields) {
  x$comparison$n_distinct[match(fields, x$comparison$field)]
}

compare_differs <- function(x) {
  grep("^Differs", capture.output(print(x)), value = TRUE)
}

test_that("two agents sent to different places differ (#148)", {
  to <- function(status, target) {
    fake_response(status, headers = list(Location = target))
  }
  # The chain ends at the redirect limit, so no answer shows the difference.
  x <- compare_agents_of(list(
    good = to(301L, "https://www.a.test/robots.txt"),
    evil = to(302L, "https://spam.test/x")
  ), redirect_limit = 0L)
  expect_identical(x$observations$http_status, c(NA_integer_, NA_integer_))
  hops <- x$comparison[x$comparison$field == "redirect_hops", ]
  expect_identical(hops$n_distinct, 2L)
  expect_identical(hops$values[[1L]], c(
    "301 https://www.a.test/robots.txt", "302 https://spam.test/x"
  ))
  expect_identical(compare_differs(x), "Differs: redirect_hops (2)")

  # At two refused targets.
  x <- compare_agents_of(list(
    good = to(301L, "http://127.0.0.1/robots.txt"),
    evil = to(301L, "http://10.0.0.1/robots.txt")
  ))
  expect_identical(x$observations$observation_status, c("refused", "refused"))
  expect_identical(compare_n(x, "redirect_hops"), 2L)
  expect_match(compare_differs(x), "redirect_hops (2)", fixed = TRUE)

  # A redirect without a target shows its status alone.
  x <- compare_agents_of(list(
    good = fake_response(301L), evil = fake_response(302L)
  ))
  expect_identical(
    x$comparison$values[[match("redirect_hops", x$comparison$field)]],
    c("301", "302")
  )
})

test_that("two agents given the same answer differ in nothing compared", {
  same <- fake_response(200L, body = "User-agent: *\n")
  x <- compare_agents_of(list(good = same, evil = same))
  expect_identical(compare_n(x, "redirect_hops"), 1L)
  expect_identical(x$comparison$values[[
    match("redirect_hops", x$comparison$field)
  ]], "")
  expect_identical(compare_differs(x),
                   "Differs: none of the compared fields")
  # Without a completed observation there is nothing to compare.
  x <- robots_compare_fetches("not-a-url", max_requests = 1L)
  expect_identical(compare_differs(x), character())
})

test_that("a timeout beside two equal answers is no second body (#148)", {
  same <- fake_response(200L, headers = list("Content-Type" = "text/plain"),
                        body = "User-agent: *\n")
  x <- compare_agents_of(list(
    one = same, late = fake_failure("timeout"), two = same
  ))
  expect_identical(x$observations$observation_status,
                   c("response", "acquisition_failure", "response"))
  answer <- c("effective_url", "body_label", "body_size", "content_type",
              "content_flag")
  expect_identical(compare_n(x, answer), rep(1L, 5L))
  expect_identical(compare_n(x, c("fetch_outcome", "http_status")), c(2L, 2L))
})
