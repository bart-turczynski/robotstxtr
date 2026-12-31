# A spelling row reports a reading of one line, independent of which rules
# decide a URL or which group a crawler follows.
skip_on_cran()

spelling_codes <- c("accepted_missing_colon", "accepted_directive_typo")

spelling_rows <- function(...) {
  body <- paste0(c(...), "\n", collapse = "")
  d <- robots_validate_text(body)$diagnostics
  d[d$code %in% spelling_codes, ]
}

test_that("a longer name gets no advice about what to write", {
  for (key in c("DisalowAITraining /", "DissallowImages: /")) {
    rows <- spelling_rows("User-agent: *", key)
    expect_identical(rows$line, rep(2L, nrow(rows)))
    expect_identical(rows$message[[1L]], paste(
      "Google reads line 2 as a Disallow rule.",
      "Bingbot, AdIdxBot, Yandex and the package's RFC 9309 matcher do not."
    ), label = key)
    expect_identical(rows$code[[nrow(rows)]], "accepted_directive_typo")
  }
})

test_that("the row stops at the rule even between User-agent lines", {
  row <- spelling_rows("User-agent: YandexBot", "Disallow /a", "User-agent: b",
                       "", "User-agent: c", "Disallow: /other")
  expect_identical(row$line, 2L)
  expect_identical(row$message, paste(
    "Google, Bingbot and AdIdxBot read line 2 as a Disallow rule.",
    "Yandex and the package's RFC 9309 matcher do not."
  ))
})

test_that("a misspelled User-agent line says nothing about later rules", {
  for (key in c("Useragent: BadBot", "User agent: BadBot")) {
    row <- spelling_rows("User-agent: *", "Disallow: /tmp", key, "Disallow: /")
    expect_identical(row$line, 3L)
    expect_identical(row$message, paste(
      "Google, Bingbot and AdIdxBot read line 3 as a User-agent line.",
      "Yandex and the package's RFC 9309 matcher do not."
    ))
  }
})

test_that("two warnings on one line name its readers once", {
  rows <- spelling_rows("User-agent: *", "Disalow /a")
  expect_identical(rows$code, c("accepted_missing_colon",
                                "accepted_directive_typo"))
  expect_identical(rows$message, c(paste(
    "Google, Bingbot and AdIdxBot read line 2 as a Disallow rule.",
    "Yandex and the package's RFC 9309 matcher do not."
  ), "Google's parser also accepts this spelling."))
})

test_that("a reader that refuses the file is left out", {
  # Bing's parser refuses a line longer than 65,536 bytes.
  rows <- spelling_rows("User-agent: *", "Allow /a", strrep("#", 65537L))
  expect_identical(rows$message, paste(
    "Google reads line 2 as an Allow rule.",
    "Yandex and the package's RFC 9309 matcher do not."
  ))
})

test_that("only the parser is named beyond Google's window", {
  rows <- spelling_rows("User-agent: *", strrep("#", 512000L), "Disalow /a")
  expect_identical(rows$message, c(
    "Missing colon was accepted by the Google-compatible parser.",
    "Directive spelling is an accepted Google-parser typo variant."
  ))
})

test_that("Bing reads even an empty name and a rule before any group", {
  rows <- spelling_rows("Disalow: /x", "Useragent:")
  expect_identical(rows$line, 1:2)
  expect_match(rows$message, "Google, Bingbot and AdIdxBot read line",
               fixed = TRUE)
})

test_that("a line read as no rule or name can still separate groups", {
  check <- function(reader, crawler, key, gap = NULL) {
    head <- paste("User-agent:", crawler)
    tail <- c(gap, "User-agent: b", "Disallow: /x")
    decide <- function(line) {
      body <- paste0(c(head, line, tail), "\n", collapse = "")
      robots_evaluate_text_v1(body, "https://example.test/x", crawler,
                              reader = reader)$results$url_decision
    }
    expect_identical(decide(key), "allow")
    expect_identical(decide(NULL), "disallow")
    row <- spelling_rows(head, key, tail)
    expect_match(row$message[[1L]], "RFC 9309 matcher do not.", fixed = TRUE)
  }
  for (key in c("Disalow: /a", "Useragent: a", "DissallowImages: /")) {
    check("yandex", "YandexBot", key)
  }
  for (key in c("DissallowImages: /", "Dissalow /")) {
    check("bing", "bingbot", key, "")
  }
})

test_that("a cut body reports only the complete lines, without advice", {
  bytes <- charToRaw(paste("User-agent: *", "DisallowAITraining /",
                           "DisalowAITraining /", "DissallowImages: /",
                           "Useragent: b", sep = "\n"))
  d <- validate_document_bytes(bytes, "s", "network", body_truncated = TRUE,
                               max_bytes = length(bytes))$diagnostics
  rows <- d[d$code %in% spelling_codes, ]
  expect_identical(rows$line, c(2L, 3L, 3L, 4L))
  rule <- function(line) {
    paste("Google reads line", line, "as a Disallow rule.",
          "Bingbot, AdIdxBot, Yandex and the package's RFC 9309 matcher",
          "do not.")
  }
  expect_identical(rows$message, c(
    rule(2), rule(3), "Google's parser also accepts this spelling.", rule(4)
  ))
})
