# ROBO-xekipkgh: an accepted_directive_prefix row for a key Google reads as
# Disallow (`DisallowAITraining`) says what the line does on Google now:
# applied to its group's crawlers, or dormant because an earlier identical
# Disallow already gives it (duplicate_rule) or an identical Allow ties it
# (disallow_tied_by_allow). The warning keeps its severity in every state.
# Fixtures are synthetic.

xe_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

xe_rows <- function(body, code = "accepted_directive_prefix") {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == code, , drop = FALSE]
}

xe_head <- function(key) {
  paste0(
    "Google reads key `", key, "` as Disallow (prefix match), so for Google ",
    "this line is a Disallow rule; RFC 9309 defines no such record. "
  )
}

xe_tail <- paste0(
  "For an AI-training opt-out, use a separate ",
  "`User-agent: __usage_ai-training` group, not stacked under another ",
  "User-agent line."
)

# The message before ROBO-xekipkgh, in every state.
xe_message <- function(key = "DisallowAITraining") {
  paste0(xe_head(key), "Bing and Yandex may read this line differently. ",
         xe_tail)
}

xe_google <- function(body, path = "/x", token = "ExampleBot") {
  robots_evaluate_text_v1(body, paste0("https://example.com", path), token,
                          "google", "google")$results
}

xe_expect_row <- function(d, line, message) {
  expect_identical(nrow(d), 1L)
  expect_identical(d$severity, "warning")
  expect_identical(d$line, line)
  expect_identical(d$directive, "disallow")
  expect_identical(d$message, message)
}

test_that("a line in a group is applied on Google", {
  body <- xe_lines("User-agent: ExampleBot", "DisallowAITraining: /")
  xe_expect_row(xe_rows(body), 2L, xe_message())
  r <- xe_google(body)
  expect_identical(r$url_decision, "disallow")
  expect_identical(r$matched_line, 2L)
})

test_that("a line an earlier identical Disallow repeats is dormant", {
  body <- xe_lines("User-agent: ExampleBot", "Disallow: /",
                   "DisallowAITraining: /")
  xe_expect_row(xe_rows(body), 3L, xe_message())
  expect_identical(xe_rows(body, "duplicate_rule")$line, 3L)
})

test_that("a line an identical Allow ties is dormant until it goes", {
  # The robotstxt.com/ai template shape.
  body <- xe_lines("User-agent: *", "DisallowAITraining: /", "Allow: /")
  xe_expect_row(xe_rows(body), 2L, xe_message())
  expect_identical(xe_rows(body, "disallow_tied_by_allow")$line, 2L)
  expect_identical(xe_google(body)$url_decision, "allow")
  # Without the Allow, Google blocks.
  gone <- xe_lines("User-agent: *", "DisallowAITraining: /")
  xe_expect_row(xe_rows(gone), 2L, xe_message())
  expect_identical(xe_google(gone)$url_decision, "disallow")
})

test_that("an AllowAITraining line keeps its message", {
  d <- xe_rows(xe_lines("User-agent: *", "Disallow: /", "AllowAITraining: /x"))
  expect_identical(d$severity, "warning")
  expect_identical(d$line, 3L)
  expect_identical(d$directive, "allow")
  expect_identical(d$message, paste0(
    "Google reads key `AllowAITraining` as Allow (prefix match), so for ",
    "Google this line is an Allow rule; RFC 9309 defines no such record. ",
    "Bing and Yandex may read this line differently."
  ))
})

test_that("a line before any User-agent names no state", {
  body <- xe_lines("DisallowAITraining: /", "User-agent: ExampleBot")
  xe_expect_row(xe_rows(body), 1L, xe_message())
})

test_that("an empty or unled value names no crawler", {
  body <- xe_lines("User-agent: ExampleBot", "DisallowAITraining:")
  xe_expect_row(xe_rows(body), 2L, xe_message())
  expect_identical(xe_google(body)$url_decision, "allow")
  body <- xe_lines("User-agent: ExampleBot", "DisallowAITraining: x")
  xe_expect_row(xe_rows(body), 2L, xe_message())
  expect_identical(xe_google(body, "/x")$url_decision, "allow")
})

test_that("two identical Allows tie the line", {
  body <- xe_lines("User-agent: *", "Allow: /", "DisallowAITraining: /",
                   "Allow: /")
  xe_expect_row(xe_rows(body), 3L, xe_message())
  expect_identical(xe_rows(body, "disallow_tied_by_allow")$line, 3L)
})

test_that("a repeat only through Google's cut is not called dormant", {
  body <- xe_lines("User-agent: Foo web spider", "Disallow: /a",
                   "Disallow: /b", "", "User-agent: Foo blog",
                   "DisallowAITraining: /a")
  xe_expect_row(xe_rows(body), 6L, xe_message())
  dup <- xe_rows(body, "duplicate_rule")
  expect_identical(dup$line, 6L)
  expect_match(dup$message, "only for Google's matcher", fixed = TRUE)
})

test_that("a group of more than five crawlers is applied on Google", {
  agents <- sprintf("User-agent: Bot%d", 1:7)
  body <- xe_lines(agents, "DisallowAITraining: /")
  xe_expect_row(xe_rows(body), 8L, xe_message())
})

test_that("a NUL after the value keeps the state", {
  body <- c(charToRaw("User-agent: *\nDisallowAITraining: /"), as.raw(0),
            charToRaw("x\nAllow: /\n"))
  d <- robots_validate_text(body)$diagnostics
  d <- d[d$code == "accepted_directive_prefix", , drop = FALSE]
  xe_expect_row(d, 2L, xe_message())
})
