# ROBO-xekipkgh: an accepted_directive_prefix row for a key Google reads as
# Disallow (`DisallowAITraining`) says what the line does on Google now:
# applied to its group's crawlers, or dormant because an earlier identical
# Disallow already gives it (duplicate_rule) or an identical Allow ties it
# (disallow_tied_by_allow). The warning keeps its severity in every state.
# Only Google's reading is stated; no AI reader is named. Fixtures are
# synthetic.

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

xe_tail <- function(key) {
  paste0(
    "No crawler operator documents a `", key, "` directive. ",
    "For an AI-training opt-out, use a separate ",
    "`User-agent: __usage_ai-training` group, not stacked under another ",
    "User-agent line."
  )
}

# The message, with `state` (the sentence on the line's effect) or none.
xe_message <- function(state = NULL, key = "DisallowAITraining") {
  paste0(xe_head(key), if (!is.null(state)) paste0(state, " "),
         "Bing and Yandex may read this line differently. ", xe_tail(key))
}

xe_applied <- function(value, names) {
  sprintf(paste0("Google applies it as `Disallow: %s` to the crawlers of ",
                 "its group: %s."), value, names)
}

xe_duplicate <- function(first) {
  sprintf(paste0("It has no effect now: line %d already has the same ",
                 "Disallow for these crawlers; without line %d it would ",
                 "block."), first, first)
}

xe_tied <- function(allow, more = FALSE) {
  sprintf(paste0("It has no effect now: the Allow on line %d has the ",
                 "identical pattern and Allow wins ties; removing %s would ",
                 "make it block."), allow,
          if (more) "that Allow and any other identical one" else
            "that Allow")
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

test_that("a line in a group is applied on Google, naming its crawlers", {
  body <- xe_lines("User-agent: ExampleBot", "DisallowAITraining: /")
  xe_expect_row(xe_rows(body), 2L,
                xe_message(xe_applied("/", "`ExampleBot`")))
  r <- xe_google(body)
  expect_identical(r$url_decision, "disallow")
  expect_identical(r$matched_line, 2L)
})

test_that("a line an earlier identical Disallow repeats is dormant", {
  body <- xe_lines("User-agent: ExampleBot", "Disallow: /",
                   "DisallowAITraining: /")
  xe_expect_row(xe_rows(body), 3L, xe_message(xe_duplicate(2L)))
  expect_identical(xe_rows(body, "duplicate_rule")$line, 3L)
  # Without line 2, line 3 blocks.
  gone <- xe_lines("User-agent: ExampleBot", "DisallowAITraining: /")
  r <- xe_google(gone)
  expect_identical(r$url_decision, "disallow")
  expect_identical(r$matched_line, 2L)
})

test_that("a line an identical Allow ties is dormant until it goes", {
  # The robotstxt.com/ai template shape.
  body <- xe_lines("User-agent: *", "DisallowAITraining: /", "Allow: /")
  xe_expect_row(xe_rows(body), 2L, xe_message(xe_tied(3L)))
  expect_identical(xe_rows(body, "disallow_tied_by_allow")$line, 2L)
  expect_identical(xe_google(body)$url_decision, "allow")
  # Without the Allow, Google blocks, and the row says it applies.
  gone <- xe_lines("User-agent: *", "DisallowAITraining: /")
  xe_expect_row(xe_rows(gone), 2L, xe_message(xe_applied("/", "`*`")))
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

test_that("a line before any User-agent states no effect", {
  body <- xe_lines("DisallowAITraining: /", "User-agent: ExampleBot")
  xe_expect_row(xe_rows(body), 1L, xe_message())
})

test_that("an empty or unled value blocks nothing", {
  body <- xe_lines("User-agent: ExampleBot", "DisallowAITraining:")
  xe_expect_row(xe_rows(body), 2L, xe_message(
    "Its value is empty, so it blocks nothing."
  ))
  expect_identical(xe_google(body)$url_decision, "allow")
  body <- xe_lines("User-agent: ExampleBot", "DisallowAITraining: x")
  xe_expect_row(xe_rows(body), 2L, xe_message(
    "Its value does not start with `/` or `*`, so it matches no path."
  ))
  expect_identical(xe_google(body, "/x")$url_decision, "allow")
})

test_that("two identical Allows are named in general terms", {
  body <- xe_lines("User-agent: *", "Allow: /", "DisallowAITraining: /",
                   "Allow: /")
  xe_expect_row(xe_rows(body), 3L, xe_message(xe_tied(2L, more = TRUE)))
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

test_that("a group of more than five crawlers is named five, then a count", {
  agents <- sprintf("User-agent: Bot%d", 1:7)
  body <- xe_lines(agents, "User-agent: bot1", "DisallowAITraining: /")
  xe_expect_row(xe_rows(body), 9L, xe_message(xe_applied(
    "/", "`Bot1`, `Bot2`, `Bot3`, `Bot4`, `Bot5` and 2 more"
  )))
})

test_that("a backtick and a long value are written as other rows write them", {
  rule <- sprintf("DisallowAITraining: /%s", strrep("x", 70L))
  body <- xe_lines("User-agent: a`b", rule)
  xe_expect_row(xe_rows(body), 2L, xe_message(xe_applied(
    paste0("/", strrep("x", 59L), "..."), "`a\\x60b`"
  )))
})

test_that("a NUL after the value keeps the state", {
  body <- c(charToRaw("User-agent: *\nDisallowAITraining: /"), as.raw(0),
            charToRaw("x\nAllow: /\n"))
  d <- robots_validate_text(body)$diagnostics
  expect_identical(
    d$line[d$code == "disallow_tied_by_allow"], 2L
  )
  d <- d[d$code == "accepted_directive_prefix", , drop = FALSE]
  xe_expect_row(d, 2L, xe_message(xe_tied(3L)))
})

test_that("a body cut at max_bytes keeps the state", {
  body <- charToRaw(xe_lines("User-agent: *", "Disallow: /",
                             "DisallowAITraining: /", "Allow: /x"))
  n <- length(body) - 4L
  x <- validate_document_bytes(body[seq_len(n)], "s", "supplied",
                               max_bytes = n, body_truncated = TRUE)
  d <- x$diagnostics[x$diagnostics$code == "accepted_directive_prefix", ,
                     drop = FALSE]
  xe_expect_row(d, 3L, xe_message(xe_duplicate(2L)))
})

test_that("a group naming no crawler states no effect", {
  # The only User-agent line's token runs on into a glued `Allow:` key, so
  # it names no crawler anyone meant (ROBO-bkzqgvai) and none is listed.
  body <- "User-agent: ExampleBotAllow: /\nDisallowAITraining: /x\n"
  xe_expect_row(xe_rows(body), 2L, xe_message())
})

test_that("a line past Google's 512,000 bytes is not said to apply", {
  # Google reads only the first 512,000 bytes, so line 5203 is unread.
  body <- xe_lines("User-agent: Other",
                   rep(paste0("#", strrep("x", 98L)), 5200L),
                   "User-agent: ExampleBot", "DisallowAITraining: /")
  expect_gt(nchar(body, "bytes"), 512000L)
  xe_expect_row(xe_rows(body), 5203L, xe_message(paste0(
    "The file is over 512,000 bytes, past what Google reads, so what the ",
    "line does on Google is not stated."
  )))
  r <- xe_google(body)
  expect_identical(r$url_decision, "allow")
  expect_identical(r$matched_line, NA_integer_)
})

test_that("a repeat of several earlier Disallows names them in general", {
  body <- xe_lines("User-agent: ExampleBot", "Disallow: /", "Disallow: /",
                   "DisallowAITraining: /")
  xe_expect_row(xe_rows(body), 4L, xe_message(paste0(
    "It has no effect now: line 2 already has the same Disallow for these ",
    "crawlers; without line 2 and any other identical one it would block."
  )))
  # Without line 2, line 3 still blocks.
  gone <- xe_lines("User-agent: ExampleBot", "Disallow: /",
                   "DisallowAITraining: /")
  expect_identical(xe_google(gone)$matched_line, 2L)
})

test_that("a tied line an earlier Disallow repeats names no removal", {
  body <- xe_lines("User-agent: ExampleBot", "Disallow: /",
                   "DisallowAITraining: /", "Allow: /")
  xe_expect_row(xe_rows(body), 3L, xe_message(paste0(
    "It has no effect now: the Allow on line 4 has the identical pattern ",
    "and Allow wins ties."
  )))
  expect_identical(xe_rows(body, "disallow_tied_by_allow")$line, c(2L, 3L))
  # Without the Allow, Google matches line 2, not line 3.
  gone <- xe_lines("User-agent: ExampleBot", "Disallow: /",
                   "DisallowAITraining: /")
  expect_identical(xe_google(gone)$matched_line, 2L)
})

test_that("an applied line on a cut body says the rest was not read", {
  # The cut drops `Allow: /`, which would tie the line.
  body <- charToRaw(xe_lines("User-agent: *", "DisallowAITraining: /",
                             "Allow: /"))
  n <- length(body) - 9L
  x <- validate_document_bytes(body[seq_len(n)], "s", "supplied",
                               max_bytes = n, body_truncated = TRUE)
  d <- x$diagnostics[x$diagnostics$code == "accepted_directive_prefix", ,
                     drop = FALSE]
  xe_expect_row(d, 2L, xe_message(paste(
    xe_applied("/", "`*`"),
    "The body was cut, and lines past the cut were not read."
  )))
})
