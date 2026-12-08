# A robots product token outside the RFC 9309 identifier rule (section
# 2.2.1: ASCII letters, `_` and `-`). Google's matcher cuts each
# `User-agent` value in the file at its first byte outside that grammar and
# compares the cut value with the caller's token as given, so such a token
# could never name a group. The v1 facades refuse it as input, before any
# fetch, on every backend and under every ruleset
# (design/reader-token-model.md section 2.1). The legacy functions keep
# reading it as before.

pt_body <- paste0(
  "User-agent: archive.org_bot\nDisallow: /\n\n",
  "User-agent: Googlebot/2.1\nDisallow: /g\n\n",
  "User-agent: *\nDisallow: /star\n"
)

pt_rulesets <- c("google", "yandex", "rfc9309", "bing", "assumed_rfc9309")

pt_refused <- c(
  "archive.org_bot", "Googlebot/2.1",
  "Mozilla/5.0 (compatible; Googlebot/2.1)", " Googlebot", "123", "*",
  "Googlebot ", "Googlebot\t", "Gooģlebot", "Googlebot\n"
)
# The hint each refused token gets: its leading run of grammar bytes.
pt_hints <- c(
  "archive", "Googlebot", "Mozilla", NA, NA, NA, "Googlebot", "Googlebot",
  "Goo", "Googlebot"
)
pt_valid <- c("Googlebot", "Googlebot-Image", "google_extended", "a-")
# Against pt_body on /g: Google cuts the `Googlebot/2.1` group label to
# `Googlebot`, so Googlebot reads `Disallow: /g`, and Googlebot-Image does
# through its parent (Google's common-crawler documentation); the other two
# read `*`, which does not cover /g.
pt_valid_decisions <- c("disallow", "disallow", "allow", "allow")

pt_text <- function(token, ruleset = "google", backend = "google",
                    url = "https://example.com/g", body = pt_body) {
  n <- length(token)
  robots_evaluate_text_v1(body, rep(url, n), token, ruleset, backend)$results
}

pt_expect_refused <- function(r, label = NULL) {
  n <- nrow(r)
  expect_identical(r$matcher_status, rep("not_evaluated", n), label = label)
  expect_identical(r$reason, rep("input_invalid", n), label = label)
  expect_identical(r$policy_reason, rep("input_invalid", n), label = label)
  expect_identical(r$error_stage, rep("input", n), label = label)
  expect_identical(
    r$error_class, rep("robots_invalid_product_token", n), label = label
  )
  expect_true(all(is.na(r$url_decision)), label = label)
  expect_true(all(is.na(r$group_token)), label = label)
  expect_true(all(is.na(r$source_id)), label = label)
}

pt_grammar_message <- "is not an RFC 9309 identifier (section 2.2.1"

test_that("Googlebot/2.1 on google/google is refused, with a hint", {
  r <- pt_text("Googlebot/2.1")
  pt_expect_refused(r)
  expect_match(r$error_message, pt_grammar_message, fixed = TRUE)
  expect_match(r$error_message, "and `*` names no crawler", fixed = TRUE)
  expect_match(r$error_message, "not the HTTP `User-Agent` string",
               fixed = TRUE)
  expect_match(r$error_message, "leading valid part is \"Googlebot\"",
               fixed = TRUE)
  # The token itself is not echoed.
  expect_false(grepl("Googlebot/2.1", r$error_message, fixed = TRUE))
})

test_that("a mixed vector refuses per row, with no throw, on both entries", {
  tokens <- c(pt_refused, pt_valid)
  n_bad <- length(pt_refused)
  r <- pt_text(tokens)
  pt_expect_refused(r[seq_len(n_bad), ])
  ok <- r[-seq_len(n_bad), ]
  expect_identical(ok$matcher_status, rep("evaluated", length(pt_valid)))
  expect_identical(ok$url_decision, pt_valid_decisions)
  expect_identical(r$robots_product_token, tokens)

  local_fake_ssrfr(function(req) fake_response(200L, body = pt_body))
  u <- robots_evaluate_url_v1(
    rep("http://example.test/g", length(tokens)), tokens, "google", "google"
  )$results
  pt_expect_refused(u[seq_len(n_bad), ])
  expect_identical(u$url_decision[-seq_len(n_bad)], pt_valid_decisions)
  expect_identical(u$error_message, r$error_message)
})

test_that("each refused token names its hint, or none", {
  r <- pt_text(pt_refused)
  for (k in seq_along(pt_refused)) {
    msg <- r$error_message[[k]]
    expect_match(msg, pt_grammar_message, fixed = TRUE)
    if (is.na(pt_hints[[k]])) {
      expect_false(grepl("leading valid part", msg, fixed = TRUE),
                   label = pt_refused[[k]])
    } else {
      expect_match(msg, sprintf("leading valid part is \"%s\",", pt_hints[[k]]),
                   fixed = TRUE, label = pt_refused[[k]])
    }
    expect_true(validUTF8(msg))
    expect_false(grepl("[^\\x01-\\x7F]", msg, perl = TRUE, useBytes = TRUE))
  }
})

test_that("every backend refuses under all five rulesets", {
  for (backend in c("google", "rfc9309")) {
    for (ruleset in pt_rulesets) {
      pt_expect_refused(pt_text(pt_refused, ruleset, backend),
                        label = paste(backend, ruleset))
    }
  }
  for (ruleset in pt_rulesets) {
    pt_expect_refused(pt_text(c("Yandex/1.0", "123"), ruleset, "yandex"),
                      label = paste("yandex", ruleset))
    pt_expect_refused(pt_text(c("Bingbot/2.0", "123"), ruleset, "bing"),
                      label = paste("bing", ruleset))
  }
  r <- pt_text(c("Googlebot/2.1", "Googlebot"), "rfc9309", "rfc9309")
  expect_identical(r$matcher_status, c("not_evaluated", "evaluated"))
})

test_that("an in-grammar unrecorded token reaches the bounded cores", {
  # No group in pt_body names these whole, and `*` does not block /g.
  r <- pt_text("YandexImages", "yandex", "yandex")
  expect_identical(r$reason, "default_allow")
  expect_identical(r$group_selection_provenance, "project_behavior")
  r <- pt_text("YandexBot", "yandex", "yandex")
  expect_identical(r$reason, "default_allow")
  r <- pt_text("msnbot", "bing", "bing")
  expect_identical(r$reason, "default_allow")
  expect_identical(r$group_selection_provenance, "project_behavior")
})

test_that("the legacy functions read Googlebot/2.1 as before", {
  # Google cuts the caller's token nowhere, so `Googlebot/2.1` names no
  # group and reads `*`: /g is allowed, /star is not.
  x <- allowed_by_robots_text(pt_body, "https://example.com/g",
                              "Googlebot/2.1")$results
  expect_true(x$allowed)
  x <- allowed_by_robots_text(pt_body, "https://example.com/star",
                              "Googlebot/2.1")$results
  expect_false(x$allowed)
  local_fake_ssrfr(function(req) fake_response(200L, body = pt_body))
  x <- allowed_by_robots_url("http://example.test/g", "Googlebot/2.1")$results
  expect_true(x$allowed)
})

test_that("empty and NA keep the missing-or-empty message", {
  r <- pt_text(c("", NA_character_))
  pt_expect_refused(r)
  expect_identical(
    r$error_message, rep("Robots product token is missing or empty.", 2L)
  )
})

test_that("an invalid URL wins over an invalid token", {
  r <- robots_evaluate_text_v1(
    pt_body, NA_character_, "Googlebot/2.1", "google", "google"
  )$results
  expect_identical(r$error_class, "robots_invalid_url")
  expect_identical(r$error_stage, "origin")
})

test_that("latin1 and invalid UTF-8 tokens are refused with no warning", {
  latin1 <- "G\xf6bot"
  Encoding(latin1) <- "latin1"
  bad <- rawToChar(as.raw(c(0x47, 0xff)))
  marked <- bad
  Encoding(marked) <- "bytes"
  tokens <- c(latin1, bad, marked)
  expect_no_warning(r <- pt_text(tokens))
  pt_expect_refused(r)
  # One at a time too: a bytes-marked element puts a whole vector in bytes
  # mode, so only an unmarked invalid token alone shows a screen that reads
  # characters instead of bytes.
  for (token in tokens) {
    expect_no_warning(one <- pt_text(token))
    pt_expect_refused(one)
  }
  expect_true(all(validUTF8(r$error_message)))
  expect_match(r$error_message, "leading valid part is \"G\",", fixed = TRUE)
})

# The screen in one locale: a letter outside ASCII and an invalid UTF-8 byte
# are refused with no warning, and ASCII tokens, `I` and `i` among them (the
# Turkish case pair), are kept.
pt_expect_locale_screen <- function(label) {
  expect_no_warning(
    r <- pt_text(c("Gooģlebot", rawToChar(as.raw(c(0x47, 0xff)))))
  )
  pt_expect_refused(r, label = label)
  expect_no_warning(r <- pt_text(rawToChar(as.raw(c(0x47, 0xff)))))
  pt_expect_refused(r, label = label)
  expect_no_warning(r <- pt_text("İbot"))
  pt_expect_refused(r, label = label)
  ok <- pt_text(c("Googlebot", "IBOT", "ibot", "google_extended"))
  expect_identical(ok$matcher_status, rep("evaluated", 4L), label = label)
}

# Run the screen under `categories` when this machine has that locale;
# TRUE when it ran. The previous locale is restored on exit, even after a
# failed expectation or a category that would not set.
pt_screen_in_locale <- function(categories) {
  old <- vapply(names(categories), Sys.getlocale, character(1L))
  on.exit(for (category in names(old)) {
    Sys.setlocale(category, old[[category]])
  }, add = TRUE)
  set <- vapply(names(categories), function(category) {
    suppressWarnings(Sys.setlocale(category, categories[[category]]))
  }, character(1L))
  if (!all(nzchar(set))) {
    return(FALSE)
  }
  pt_expect_locale_screen(toString(categories))
  TRUE
}

test_that("the grammar does not widen with the locale", {
  # The current locale always; then each other locale this machine has. A
  # leg whose locale is missing does not run: no gate leg runs this suite
  # under tr_TR (the gate's container has only C and C.UTF-8), so the
  # Turkish leg runs only where tr_TR.UTF-8 is installed. The C leg exists
  # everywhere and must run.
  pt_expect_locale_screen(Sys.getlocale("LC_CTYPE"))
  candidates <- list(
    en_us = c(LC_COLLATE = "en_US.UTF-8"),
    c = c(LC_CTYPE = "C", LC_COLLATE = "C"),
    tr_tr = c(LC_CTYPE = "tr_TR.UTF-8", LC_COLLATE = "tr_TR.UTF-8")
  )
  ran <- vapply(candidates, pt_screen_in_locale, logical(1L))
  expect_true(ran[["c"]], label = "the C locale leg ran")
})

test_that("an oversized token is screened in one linear pass", {
  long <- strrep("a", 100000L)
  r <- pt_text(c(long, paste0(long, "/")))
  expect_identical(r$matcher_status, c("evaluated", "not_evaluated"))
  expect_identical(r$error_class[[2L]], "robots_invalid_product_token")
})

test_that("a refused row has no disagreement, as an empty-token row", {
  r <- pt_text(c("Googlebot/2.1", ""))
  expect_identical(r$preprocessing_disagreement, c(FALSE, FALSE))
  expect_identical(r$disagreement_clients, rep(NA_character_, 2L))
  expect_identical(r$matcher_url, rep("https://example.com/g", 2L))
})

# --- The URL entry point: no request for a refused row ----------------------

pt_recorder <- function(status = 200L) {
  seen <- new.env(parent = emptyenv())
  seen$urls <- character()
  handler <- function(req) {
    seen$urls <- c(seen$urls, req$url)
    fake_response(status, body = if (status == 200L) pt_body else raw())
  }
  list(seen = seen, handler = handler)
}

test_that("an invalid-token row alone on its origin makes no request", {
  rec <- pt_recorder()
  local_fake_ssrfr(rec$handler)
  r <- robots_evaluate_url_v1(
    c("http://bad.test/g", "http://good.test/g"),
    c("Googlebot/2.1", "Googlebot"), "google", "google"
  )
  expect_identical(rec$seen$urls, "http://good.test/robots.txt")
  pt_expect_refused(r$results[1L, ])
  expect_identical(r$results$url_decision[[2L]], "disallow")
  expect_identical(nrow(r$evidence), 1L)
})

test_that("a valid and an invalid row on one origin make one request", {
  rec <- pt_recorder()
  local_fake_ssrfr(rec$handler)
  r <- robots_evaluate_url_v1(
    rep("http://one.test/g", 2L), c("Googlebot", "archive.org_bot"),
    "google", "google"
  )$results
  expect_identical(rec$seen$urls, "http://one.test/robots.txt")
  expect_identical(r$url_decision[[1L]], "disallow")
  pt_expect_refused(r[2L, ])
})

test_that("a 404 origin with an invalid token is refused, not allow_all", {
  # RFC 9309 section 2.3.1.3: a 4xx is allow-all for the valid row only.
  rec <- pt_recorder(404L)
  local_fake_ssrfr(rec$handler)
  r <- robots_evaluate_url_v1(
    rep("http://gone.test/g", 2L), c("Googlebot/2.1", "Googlebot"),
    "google", "google"
  )$results
  pt_expect_refused(r[1L, ])
  expect_identical(r$reason[[2L]], "policy_allow_all")
  expect_identical(rec$seen$urls, "http://gone.test/robots.txt")
})

# --- The published grammar --------------------------------------------------

test_that("every backend publishes the grammar, in both contracts", {
  for (contract in list(robots_engine_contract_v1(),
                        robots_engine_contract_v2())) {
    cap <- contract$matcher_capability
    for (backend in c("google", "rfc9309", "yandex", "bing")) {
      expect_identical(cap[[backend]]$product_token_grammar,
                       "rfc9309_identifier", info = backend)
    }
  }
})

test_that("resolve_matcher_profile keeps returning unbounded rows", {
  r <- robots_resolve_matcher_profile_v1("google", "Googlebot/2.1")
  expect_identical(r$robots_product_token, "Googlebot/2.1")
  expect_true(is.na(r$profile_id))
})

test_that("the legacy adapter carries the refusal; the legacy path answers", {
  v1 <- robots_evaluate_text_v1(
    pt_body, rep("https://example.com/g", 2L), c("Googlebot/2.1", "Googlebot"),
    "google", "google"
  )
  legacy <- as_legacy_robots_decisions_v1(v1)$results
  expect_identical(legacy$allowed, c(NA, FALSE))
  expect_identical(legacy$decision_source[[1L]], "input_unknown")
  direct <- allowed_by_robots_text(
    pt_body, "https://example.com/g", "Googlebot/2.1"
  )$results
  expect_true(direct$allowed)
})
