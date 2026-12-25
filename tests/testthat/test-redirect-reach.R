# How far each reader follows a redirect chain the fetch saw
# (R/redirect-reach.R). Google documents five, Bing was observed following
# ten, the claude and chatgpt readers six; RFC 9309 section 2.3.1.2 asks for
# at least five and sets no maximum. What the evaluator, the validator and
# the document comparison make of it on a real chain is in
# test-fetch-limits.R.

# One row per reader, with the redirects it follows (NA for no maximum).
rr_readers <- data.frame(
  ruleset = c("google", "yandex", "bing", "rfc9309", "assumed_rfc9309",
              "google", "google", "google"),
  reader = c(rep(NA, 5L), "chatgpt", "claude", "gemini"),
  follows = c(5L, 5L, 10L, NA, NA, 6L, 6L, 5L)
)

rr_reach <- function(count, reason, row) {
  redirect_reach_v1(
    redirect_count = count, terminal_redirect_reason = reason,
    ruleset = row$ruleset, reader = if (!is.na(row$reader)) row$reader
  )
}

test_that("a chain past a reader's limit is past it however it ended", {
  # Whether an ending adds the redirect the fetch stopped at.
  pending <- c(none = 0L, no_location = 0L, loop = 1L, empty_authority = 1L,
               downgrade = 1L, non_http_target = 1L)
  for (i in seq_len(nrow(rr_readers))) {
    row <- rr_readers[i, ]
    follows <- if (is.na(row$follows)) 100L else row$follows
    for (reason in names(pending)) {
      info <- paste(row$ruleset, row$reader, reason)
      at <- follows - pending[[reason]]
      expect_identical(rr_reach(0L, reason, row), "within_limit", info = info)
      expect_identical(rr_reach(at - 1L, reason, row), "within_limit",
                       info = info)
      expect_identical(rr_reach(at, reason, row), "within_limit", info = info)
      expect_identical(
        rr_reach(at + 1L, reason, row),
        if (is.na(row$follows)) "within_limit" else "past_engine_limit",
        info = info
      )
    }
  }
})

test_that("a fetch that ran out of redirects says why it knows no more", {
  for (i in seq_len(nrow(rr_readers))) {
    row <- rr_readers[i, ]
    info <- paste(row$ruleset, row$reader)
    # Under five followed, nothing is known of any reader.
    for (count in 0:4) {
      expect_identical(rr_reach(count, "over_budget", row), "cut_short",
                       info = info)
    }
    for (count in 5:12) {
      expect_identical(
        rr_reach(count, "over_budget", row),
        if (is.na(row$follows) || count < row$follows) {
          "fetch_exhausted"
        } else {
          "past_engine_limit"
        },
        info = paste(info, count)
      )
    }
  }
})

test_that("five followed and one pending is not six followed", {
  for (i in which(rr_readers$follows %in% c(6L, 10L, NA))) {
    row <- rr_readers[i, ]
    expect_identical(rr_reach(5L, "over_budget", row), "fetch_exhausted")
    expect_identical(rr_reach(6L, "none", row), "within_limit")
  }
})

test_that("a source with no fetch behind it is within every limit", {
  for (i in seq_len(nrow(rr_readers))) {
    expect_identical(rr_reach(NA_integer_, NA_character_, rr_readers[i, ]),
                     "within_limit")
  }
})

test_that("no reader stops short of five redirects", {
  # The document comparison's key keeps no count within five, so a reader
  # that stopped sooner would have files it reads differently grouped.
  limits <- robots_engine_contract_v1()$redirect_limits$redirects_followed
  expect_gte(min(limits, na.rm = TRUE), 5L)
})
