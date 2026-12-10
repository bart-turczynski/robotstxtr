# Document comparison: robots_compare_documents().
# Covers offline dedup & body_label, A->B->A recurrence, levels (bytes,
# decisions, rules), cross-reader rule/decision diffs (including Bing-only
# regrouping and Gemini joining Google's parse), derived probes with long
# rule-value safety, and budgeted remote URL rows.

test_that("offline comparison deduplicates bodies and detects A->B->A", {
  local_no_fetch()
  a <- "User-agent: *\nDisallow: /a\n"
  b <- "User-agent: *\nDisallow: /b\n"
  docs <- data.frame(
    document_id = c("t1", "t2", "t3"),
    text = c(a, b, a),
    order = 1:3,
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_documents(
    docs,
    tokens = "FooBot",
    readers = "google",
    urls = c("https://example.com/a", "https://example.com/b"),
    derive_probes = FALSE
  )
  expect_s3_class(cmp, "robotstxtr_document_comparison")
  expect_identical(
    cmp$documents$body_label[[1L]], cmp$documents$body_label[[3L]]
  )
  expect_false(identical(
    cmp$documents$body_label[[1L]], cmp$documents$body_label[[2L]]
  ))
  expect_identical(cmp$documents$body_returning, c("FALSE", "FALSE", "TRUE"))
  expect_identical(cmp$pairs$bytes_equal, c(FALSE, FALSE))
  expect_gte(nrow(cmp$decision_changes), 2L)
  expect_gte(nrow(cmp$rule_changes), 2L)
})

test_that("Bing-only regrouping shows as a Bing change, not Google", {
  local_no_fetch()
  # Sitemap between two User-agent lines seals the group on Bing (family 2)
  # but stays one stacked group on Google.
  stacked <- paste0(
    "User-agent: BotA\nUser-agent: BotB\nDisallow: /x\n",
    "Sitemap: https://example.com/s.xml\n"
  )
  split_bing <- paste0(
    "User-agent: BotA\nSitemap: https://example.com/s.xml\n",
    "User-agent: BotB\nDisallow: /x\n"
  )
  docs <- data.frame(
    document_id = c("before", "after"),
    text = c(stacked, split_bing),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_documents(
    docs,
    tokens = c("BotA", "BotB"),
    readers = c("google", "bing"),
    urls = "https://example.com/x",
    derive_probes = FALSE
  )
  pr <- cmp$pair_readers
  g_row <- pr[pr$from_reader == "google" & pr$to_reader == "google", ]
  b_row <- pr[pr$from_reader == "bing" & pr$to_reader == "bing", ]
  dc <- cmp$decision_changes
  g_flips <- dc[
    dc$from_reader == "google" & dc$to_reader == "google" &
      dc$from_url_decision != dc$to_url_decision,
  ]
  b_flips <- dc[
    dc$from_reader == "bing" & dc$to_reader == "bing" &
      dc$from_url_decision != dc$to_url_decision,
  ]
  expect_identical(nrow(g_flips), 0L)
  expect_gt(nrow(b_flips), 0L)
  expect_identical(g_row$n_rule_changes, 0L)
  expect_gt(b_row$n_rule_changes, 0L)
})

test_that("gemini joins Google's parse and detects Google-Extended diffs", {
  local_no_fetch()
  v1 <- "User-agent: *\nAllow: /\n"
  v2 <- paste0(
    "User-agent: Google-Extended\nDisallow: /ai\n\nUser-agent: *\nAllow: /\n"
  )
  docs <- data.frame(
    document_id = c("v1", "v2"),
    text = c(v1, v2),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_documents(
    docs,
    tokens = c("Googlebot", "GoogleAgent-URLContext"),
    readers = c("google", "gemini"),
    urls = "https://example.com/ai",
    derive_probes = FALSE
  )
  dc <- cmp$decision_changes
  gem_flip <- dc[
    dc$from_reader == "gemini" & dc$to_reader == "gemini" &
      dc$token == "GoogleAgent-URLContext" &
      dc$from_url_decision != dc$to_url_decision,
  ]
  expect_identical(nrow(gem_flip), 1L)
  expect_identical(gem_flip$from_url_decision, "allow")
  expect_identical(gem_flip$to_url_decision, "disallow")
  g_flip <- dc[
    dc$from_reader == "google" & dc$to_reader == "google" &
      dc$token == "Googlebot" &
      dc$from_url_decision != dc$to_url_decision,
  ]
  expect_identical(nrow(g_flip), 0L)
})

test_that("derive_probes handles rule values over 5,000 bytes safely", {
  local_no_fetch()
  long_val <- sprintf("/%s", strrep("a", 6000L))
  docs <- data.frame(
    document_id = c("v1", "v2"),
    text = c(
      paste0("User-agent: *\nDisallow: ", long_val, "\n"),
      "User-agent: *\nAllow: /\n"
    ),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  cmp <- expect_no_error(robots_compare_documents(
    docs, tokens = "FooBot", readers = "google", derive_probes = TRUE
  ))
  expect_s3_class(cmp, "robotstxtr_document_comparison")
  expect_gte(nrow(cmp$probes), 1L)
})

test_that("remote URL rows obey max_requests and mark budget_exhausted", {
  router <- fake_router(list(
    "http://one.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /a\n")
    },
    "http://two.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /b\n")
    }
  ))
  local_fake_ssrfr(router$handler)

  docs <- data.frame(
    document_id = c("d1", "d2"),
    url = c("http://one.test/robots.txt", "http://two.test/robots.txt"),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_documents(
    docs,
    tokens = "FooBot",
    readers = "google",
    levels = "bytes",
    derive_probes = FALSE,
    max_requests = 1L
  )
  expect_identical(cmp$documents$document_status, c("ok", "budget_exhausted"))
  expect_length(router$seen$urls, 1L)
})

test_that("input validation aborts before any fetch on bad input", {
  local_no_fetch()
  expect_error(
    robots_compare_documents(
      data.frame(id = "a", text = "User-agent: *\n"),
      tokens = "FooBot"
    ),
    class = "robotstxtr_error"
  )
  expect_error(
    robots_compare_documents(
      data.frame(document_id = "a", text = "User-agent: *\n"),
      tokens = "FooBot",
      levels = "nonsense"
    ),
    class = "robotstxtr_error"
  )
})
