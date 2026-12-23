# allowed_by_robots_text(): one supplied body matched against URLs by the
# vendored Google matcher, with no request, no URL rewriting and no size
# window. The expectations follow the function's documented contract and
# Google's open-source parser (RFC 9309 section 2.2; catalog families 9
# and 11 for NUL and token cutting).

at_results_columns <- c(
  "input_id", "url", "user_agent", "allowed", "decision_source",
  "source_id", "robots_url", "http_status", "fetch_outcome", "error_stage",
  "error_class", "error_message", "matched_line", "matched_rule_type",
  "matched_rule_value"
)

at_robots_columns <- c(
  "source_id", "source_type", "robots_url", "effective_url", "http_status",
  "fetch_outcome", "redirect_count", "body_size", "timeout", "max_bytes",
  "error_stage", "error_class", "error_message", "retry_after",
  "retry_after_seconds", "content_type", "content_flag", "content_encoding",
  "cache_control", "age", "date", "expires", "etag", "last_modified", "vary",
  "body_truncated", "terminal_redirect_reason", "safety_block_reason",
  "redirect_limit", "connect_timeout", "redirect_hops", "body"
)

at_body <- "user-agent: *\ndisallow: /x\nallow: /x/ok\n"

at_one <- function(body, url, ua = "bot") {
  allowed_by_robots_text(body, url, ua)$results
}

# --- Shape ------------------------------------------------------------------

test_that("the result carries the documented schema and types", {
  x <- allowed_by_robots_text(at_body, c("http://a/x", "http://a/y"), "bot")
  expect_s3_class(x, "robots_decisions")
  expect_named(x, c("results", "robots"))
  expect_named(x$results, at_results_columns)
  expect_named(x$robots, at_robots_columns)
  types <- vapply(x$results, typeof, character(1L))
  expect_identical(
    unname(types),
    c("integer", "character", "character", "logical", "character",
      "character", "character", "integer", "character", "character",
      "character", "character", "integer", "character", "character")
  )
  expect_identical(nrow(x$robots), 1L)
  expect_identical(x$robots$source_type, "supplied")
  expect_identical(x$robots$fetch_outcome, "supplied")
  expect_identical(x$robots$redirect_count, 0L)
  expect_identical(x$robots$terminal_redirect_reason, "none")
  expect_false(x$robots$body_truncated)
  expect_identical(x$robots$redirect_hops, list(list()))
  # No request: every fetch column is missing.
  expect_true(all(is.na(x$results$robots_url)))
  expect_true(all(is.na(x$results$http_status)))
})

# --- Decisions and their metadata -------------------------------------------

test_that("each decision source carries its own metadata", {
  r <- allowed_by_robots_text(
    at_body, c("http://a/x", "http://a/x/ok", "http://a/free", ""), "bot"
  )$results
  expect_identical(r$allowed, c(FALSE, TRUE, TRUE, NA))
  expect_identical(
    r$decision_source,
    c("rule_disallow", "rule_allow", "default_allow", "input_unknown")
  )
  expect_identical(r$matched_line, c(2L, 3L, NA, NA))
  expect_identical(r$matched_rule_type,
                   c("disallow", "allow", "none", "unknown"))
  expect_identical(r$matched_rule_value, c("/x", "/x/ok", NA, NA))
  expect_identical(r$fetch_outcome,
                   c("supplied", "supplied", "supplied", "input_invalid"))
  expect_identical(r$source_id, c(rep("supplied", 3L), NA))
})

test_that("comments, whitespace and a missing colon parse as Google's do", {
  body <- paste(
    "# leading comment", "user-agent: *", "disallow: /x  # trailing",
    "disallow:    /ws   ", "disallow /nc", sep = "\n"
  )
  r <- at_one(body, c("http://a/x", "http://a/ws", "http://a/nc"))
  expect_identical(r$allowed, c(FALSE, FALSE, FALSE))
  expect_identical(r$matched_line, c(3L, 4L, 5L))
  expect_identical(r$matched_rule_value, c("/x", "/ws", "/nc"))
})

test_that("the matched value is the rule as the matcher escaped it", {
  # Google's MaybeEscapePattern: raw non-ASCII bytes escaped as upper %XX,
  # existing escapes upper-cased (catalog families 5 and 6).
  r <- at_one("user-agent: *\ndisallow: /café\ndisallow: /p%2fq\n",
              c("http://a/caf%C3%A9", "http://a/p%2Fq", "http://a/café"))
  expect_identical(r$allowed, c(FALSE, FALSE, TRUE))
  expect_identical(r$matched_rule_value, c("/caf%C3%A9", "/p%2Fq", NA))
})

test_that("an empty Disallow is ignored, not a match", {
  r <- at_one("user-agent: *\ndisallow:\n", "http://a/x")
  expect_true(r$allowed)
  expect_identical(r$decision_source, "default_allow")
  expect_identical(r$matched_rule_type, "none")
  expect_true(is.na(r$matched_line))
})

# --- Group selection --------------------------------------------------------

test_that("a named group replaces `*`, and groups for one token combine", {
  # RFC 9309 section 2.2.1.
  body <- paste(
    "user-agent: *", "disallow: /star", "",
    "user-agent: bot", "disallow: /one", "",
    "user-agent: BOT", "disallow: /two", sep = "\n"
  )
  r <- at_one(body, c("http://a/star", "http://a/one", "http://a/two"))
  expect_identical(r$allowed, c(TRUE, FALSE, FALSE))
  r <- at_one(body, "http://a/star", "other")
  expect_false(r$allowed)
})

test_that("the token is matched alone: no parent and no `*` exemption", {
  child <- "user-agent: Googlebot\ndisallow: /p\n\nuser-agent: *\nallow: /\n"
  expect_true(at_one(child, "http://a/p", "Googlebot-Image")$allowed)
  expect_false(at_one(child, "http://a/p", "Googlebot")$allowed)
  expect_false(at_one("user-agent: *\ndisallow: /\n", "http://a/p",
                      "AdsBot-Google")$allowed)
})

test_that("an out-of-grammar user agent reads `*`, silently", {
  # Google cuts the file's labels, never the caller's token, so
  # `Googlebot/2.1` cannot name the `Googlebot/2.1` group (catalog family
  # 11), while `Googlebot` does.
  body <- paste0("user-agent: Googlebot/2.1\ndisallow: /g\n\n",
                 "user-agent: *\ndisallow: /star\n")
  expect_true(at_one(body, "http://a/g", "Googlebot/2.1")$allowed)
  expect_false(at_one(body, "http://a/star", "Googlebot/2.1")$allowed)
  expect_false(at_one(body, "http://a/g", "Googlebot")$allowed)
})

# --- Body bytes -------------------------------------------------------------

test_that("the exact supplied bytes are stored once and matched", {
  x <- allowed_by_robots_text(at_body, c("http://a/x", "http://a/y"), "bot")
  expect_identical(x$robots$body, list(charToRaw(at_body)))
  expect_identical(x$robots$body_size, nchar(at_body, type = "bytes"))
  raw_body <- charToRaw(at_body)
  y <- allowed_by_robots_text(raw_body, c("http://a/x", "http://a/y"), "bot")
  expect_identical(y$robots$body, list(raw_body))
  expect_identical(y$results, x$results)
})

test_that("a NUL ends a line for the Google parser", {
  # Catalog family 9: `Disallow: /priv\0-x` is `/priv`.
  body <- c(charToRaw("user-agent: *\ndisallow: /priv"), as.raw(0L),
            charToRaw("-x\nallow: /privacy\n"))
  x <- allowed_by_robots_text(body, c("http://a/private", "http://a/privacy"),
                              "bot")
  expect_identical(x$results$allowed, c(FALSE, TRUE))
  expect_identical(x$results$matched_rule_value, c("/priv", "/privacy"))
  expect_identical(x$robots$body[[1L]], body)
})

test_that("latin1 bodies are converted and bytes bodies used verbatim", {
  latin <- "user-agent: *\ndisallow: /caf\xe9\n"
  Encoding(latin) <- "latin1"
  x <- allowed_by_robots_text(latin, "http://a/caf%C3%A9", "bot")
  expect_false(x$results$allowed)
  expect_identical(x$robots$body[[1L]],
                   charToRaw(enc2utf8("user-agent: *\ndisallow: /café\n")))
  bytes <- "user-agent: *\ndisallow: /caf\xe9\n"
  Encoding(bytes) <- "bytes"
  y <- allowed_by_robots_text(bytes, "http://a/caf%E9", "bot")
  expect_false(y$results$allowed)
  expect_identical(y$results$matched_rule_value, "/caf%E9")
  expect_identical(y$robots$body[[1L]],
                   c(charToRaw("user-agent: *\ndisallow: /caf"), as.raw(0xe9),
                     charToRaw("\n")))
})

test_that("no size window applies to a supplied body", {
  # The other Google entry points stop at 512,000 bytes; this one matches a
  # rule past that byte.
  pad <- strrep("#", 520000L)
  body <- paste0("user-agent: *\n", pad, "\ndisallow: /late\n")
  r <- at_one(body, "http://a/late")
  expect_false(r$allowed)
  expect_identical(r$matched_line, 3L)
})

test_that("the URL is passed to the matcher unchanged", {
  body <- "user-agent: *\ndisallow: /b\n"
  expect_true(at_one(body, "http://a/a/../b")$allowed)
  expect_false(at_one(body, "http://a/b")$allowed)
})

# --- Vectorization and input validation -------------------------------------

test_that("a scalar user agent expands; an equal-length vector pairs by row", {
  body <- "user-agent: one\ndisallow: /\n\nuser-agent: *\nallow: /\n"
  urls <- c("http://a/1", "http://a/2", "http://a/3")
  r <- at_one(body, urls, "one")
  expect_identical(r$user_agent, rep("one", 3L))
  expect_identical(r$allowed, rep(FALSE, 3L))
  r <- at_one(body, urls, c("one", "two", "one"))
  expect_identical(r$allowed, c(FALSE, TRUE, FALSE))
  expect_identical(r$input_id, 1:3)
  expect_identical(r$url, urls)
})

test_that("zero URLs give an empty result, with any zero-length agent", {
  for (ua in list("bot", character())) {
    x <- allowed_by_robots_text(at_body, character(), ua)
    expect_identical(nrow(x$results), 0L)
    expect_named(x$results, at_results_columns)
    expect_identical(nrow(x$robots), 1L)
  }
})

test_that("invalid rows are detached, in input order, URL error first", {
  urls <- c("http://a/x", NA, "", "http://a/x", NA)
  uas <- c("bot", "bot", "bot", "", NA)
  r <- allowed_by_robots_text(at_body, urls, uas)$results
  expect_identical(r$allowed, c(FALSE, NA, NA, NA, NA))
  expect_identical(r$decision_source,
                   c("rule_disallow", rep("input_unknown", 4L)))
  # Stage and class follow the error metadata mapping of design/PRD.md
  # (invalid URL: origin; invalid user agent: input).
  expect_identical(r$error_stage, c(NA, "origin", "origin", "input", "origin"))
  expect_identical(
    r$error_class,
    c(NA, "robots_invalid_url", "robots_invalid_url",
      "robots_invalid_user_agent", "robots_invalid_url")
  )
  # The PRD calls error_message diagnostic text, not a stable value: only
  # its presence is asserted.
  expect_true(is.na(r$error_message[[1L]]))
  expect_true(all(nzchar(r$error_message[-1L])))
  expect_false(anyNA(r$error_message[-1L]))
  expect_identical(r$source_id, c("supplied", NA, NA, NA, NA))
  expect_identical(r$fetch_outcome, c("supplied", rep("input_invalid", 4L)))
})

test_that("a wrong type or shape is a call-level error", {
  expect_error(allowed_by_robots_text(at_body, 1, "bot"),
               class = "robotstxtr_invalid_url_type")
  expect_error(allowed_by_robots_text(at_body, "http://a/", 1),
               class = "robotstxtr_invalid_user_agent_type")
  expect_error(allowed_by_robots_text(at_body, c("http://a/", "http://b/"),
                                      c("a", "b", "c")),
               class = "robotstxtr_length_mismatch")
  for (bad in list(c("a", "b"), NA_character_, character(), 1L)) {
    expect_error(allowed_by_robots_text(bad, "http://a/", "bot"),
                 class = "robotstxtr_invalid_robots_txt")
  }
  for (bad in list("", NA_character_, c("a", "b"), 1L)) {
    expect_error(
      allowed_by_robots_text(at_body, "http://a/", "bot", source_id = bad),
      class = "robotstxtr_invalid_source_id"
    )
  }
  x <- allowed_by_robots_text(at_body, "http://a/", "bot", source_id = "mine")
  expect_identical(x$robots$source_id, "mine")
  expect_identical(x$results$source_id, "mine")
})

test_that("an empty body is valid and allows everything", {
  r <- at_one("", "http://a/x")
  expect_true(r$allowed)
  expect_identical(r$decision_source, "default_allow")
})
