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

test_that("a full block names the crawlers that never follow `*` (#235)", {
  code <- "wildcard_group_not_obeyed"
  asked <- c("AdsBot-Google" = "google", "AdsBot-Google-Mobile" = "google",
             "Mediapartners-Google" = "google", AdIdxBot = "bing",
             YandexAdditionalBot = "yandex")
  fetches <- function(txt) {
    names(asked)[unlist(Map(function(token, reader) {
      robots_evaluate_text_v1(txt, "https://example.com/a", token, reader,
                              reader)$results$url_decision == "allow"
    }, names(asked), asked))]
  }
  said <- function(message) {
    names <- sub("^.*does not hold for (.*): (that|each).*$", "\\1", message)
    if (names == message) character() else strsplit(names, ", | and ")[[1L]]
  }
  star <- "User-agent: *\nDisallow: /\n"
  expect_identical(said(ai_rows(star, code)$message), names(asked))
  expect_identical(ai_rows(star, code)$severity, "warning")
  for (name in names(asked)) {
    txt <- paste0(star, "\nUser-agent: ", name, "\nDisallow: /\n")
    expect_setequal(said(ai_rows(txt, code)$message), fetches(txt))
    expect_false(name %in% fetches(txt))
  }
  # Beside a group for ChatGPT the row speaks of these alone.
  search <- "User-agent: OAI-SearchBot\nDisallow: /\n\n"
  row <- ai_rows(paste0(search, star), code)
  expect_identical(row$severity, "info")
  expect_identical(row$line, 4L)
  expect_match(row$message, "^The block of the whole site on line 5 does not")
  expect_identical(said(row$message), names(asked))
  one <- paste0("User-agent: ", names(asked)[-4L], "\n", collapse = "")
  row <- ai_rows(paste0(one, search, star), code)
  expect_match(row$message, paste(
    "does not hold for AdIdxBot: that crawler obeys only a group that names",
    "it, and this file has none."
  ), fixed = TRUE)
  all <- paste0("User-agent: ", names(asked), "\n", collapse = "")
  silent <- function(txt) {
    expect_false(code %in% robots_validate_text(txt)$diagnostics$code)
  }
  silent(paste0(all, search, star))
  # A block of some paths, or one that an Allow ties, says nothing of them.
  part <- ai_rows("User-agent: *\nDisallow: /private\n", code)
  expect_identical(said(part$message), character())
  silent(paste0(search, star, "Allow: /\n"))
})

test_that("a Google-Extended group is said to bind Gemini's fetcher (#235)", {
  code <- "agent_family_partial"
  txt <- "User-agent: *\nAllow: /\n\nUser-agent: Google-Extended\nDisallow: /\n"
  row <- ai_rows(txt, code)
  expect_match(row$message, paste(
    "The group that names `Google-Extended` on line 4 also applies to",
    "GoogleAgent-URLContext"
  ), fixed = TRUE)
  answer <- robots_evaluate_text_v1(txt, "https://example.com/a",
                                    reader = "gemini")$results
  expect_identical(answer$url_decision, "disallow")
  expect_identical(answer$matched_line, 5L)
  other <- ai_rows("User-agent: Googlebot\nDisallow: /\n", code)
  expect_no_match(other$message, "also applies to", fixed = TRUE)
})

test_that("the Google-Extended sentence speaks of the group only (#235)", {
  # Google resolves the `..` before matching and Gemini's fetcher does not, so
  # what is closed to one can be open to the other.
  txt <- "User-agent: Google-Extended\nDisallow: /private\n"
  url <- "https://example.com/a/../private"
  google <- robots_evaluate_text_v1(txt, url, "Google-Extended",
                                    reader = "google")$results
  gemini <- robots_evaluate_text_v1(txt, url, reader = "gemini")$results
  expect_identical(c(google$url_decision, gemini$url_decision),
                   c("disallow", "allow"))
  expect_match(ai_rows(txt, "agent_family_partial")$message,
               "2026-12-08 and 2026-12-09).", fixed = TRUE)
  expect_no_match(ai_rows(txt, "agent_family_partial")$message, "closed",
                  fixed = TRUE)
})

test_that("a name that only another matcher reads is not called absent", {
  # The group is past the 512,000 bytes Google reads of a file, and Bing's
  # matcher refuses the long line.
  txt <- paste0("User-agent: *\nDisallow: /\n#", strrep("a", 511972L),
                "\nUser-agent: YandexAdditionalBot\nUser-agent: AdIdxBot\n",
                "Disallow: /")
  answer <- robots_evaluate_text_v1(txt, "https://example.com/a",
                                    "YandexAdditionalBot", "yandex", "yandex")
  expect_identical(answer$results$url_decision, "disallow")
  message <- ai_rows(txt, "wildcard_group_not_obeyed")$message
  expect_no_match(message, "YandexAdditionalBot|AdIdxBot")
  expect_match(message, "and Mediapartners-Google: each", fixed = TRUE)
})
