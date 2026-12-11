# AI-training, Content-Signal, RSL License, and AI-reader group diagnostics.

ai_rows <- function(body, code) {
  d <- robots_validate_text(body)$diagnostics
  rows <- d[d$code == code, , drop = FALSE]
  expect_gt(nrow(rows), 0L, label = code)
  expect_true(all(nzchar(rows$message, keepNA = TRUE)), label = code)
  expect_true(all(validUTF8(rows$message)), label = code)
  expect_false(anyNA(rows$severity), label = code)
  rows
}

test_that("draft-kelley-aipref __usage_ai-training rules trigger cleanly", {
  # Standalone AI-training preference group.
  ai_rows(
    "User-agent: __usage_ai-training\nDisallow: /\n",
    "ai_training_preference"
  )
  # Stacked with another crawler token.
  ai_rows(
    "User-agent: *\nUser-agent: __usage_ai-training\nDisallow: /\n",
    "ai_training_token_stacked"
  )
  # Near-miss spelling of __usage_ai-training.
  ai_rows(
    "User-agent: __usage_ai_training\nDisallow: /\n",
    "ai_training_token_near_miss"
  )
  # Extra non-rule directive inside an __usage_ai-training group.
  ai_rows(
    "User-agent: __usage_ai-training\nDisallow: /\nCrawl-delay: 5\n",
    "ai_training_group_extra_line"
  )
})

test_that("Content-Signal and RSL License directives are recognized cleanly", {
  r_cs <- ai_rows(
    "User-agent: *\nContent-Signal: ai-train=no, search=yes\nAllow: /\n",
    "content_signal_directive"
  )
  expect_identical(r_cs$line, 2L)

  r_rsl <- ai_rows(
    "License: https://example.com/rsl.xml\nUser-agent: *\nAllow: /\n",
    "rsl_license_directive"
  )
  expect_identical(r_rsl$line, 1L)
})

test_that("AI-reader wildcard_group_not_obeyed and named_group_not_obeyed", {
  # * group does not bind ChatGPT-User when OAI-SearchBot is absent.
  r_wc <- ai_rows(
    "User-agent: *\nDisallow: /private\n",
    "wildcard_group_not_obeyed"
  )
  expect_match(r_wc$message[[1L]], "ChatGPT-User", fixed = TRUE)

  # A ChatGPT-User group alone does not bind without OAI-SearchBot.
  r_nm <- ai_rows(
    "User-agent: ChatGPT-User\nDisallow: /private\n",
    "named_group_not_obeyed"
  )
  expect_match(r_nm$message[[1L]], "OAI-SearchBot", fixed = TRUE)
})
