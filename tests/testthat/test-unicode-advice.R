test_that("both engine warnings ask about suspect text before any repair", {
  rules <- c(
    "Disallow: /a\u200bb",
    "Disallow: /a\ufffdb",
    "Allow: /\u0080x",
    "Disallow: /a\u200b$",
    "Disallow: /a%E2%80%8B$",
    paste0("Disallow: /", intToUtf8(0x430:0x439), "\ufffd"),
    "Allow: /\u2003$ \t# trailing space",
    "Disallow: /\u0436 # \u200b"
  )
  d <- robots_validate_text(paste(c("User-agent: *", rules), collapse = "\n"),
                            per_line = TRUE)$diagnostics
  expect_identical(d$line[d$code == "rule_replacement_character"], c(3L, 7L))
  expect_identical(d$line[d$code == "rule_invisible_character"], c(2L, 4L))
  expect_identical(d$line[d$code == "rule_trailing_invisible_character"],
                   c(5L, 8L))
  for (code in c("bing_rule_raw_non_ascii", "yandex_rule_inert_unicode")) {
    rows <- d[d$code == code, ]
    expect_identical(rows$line, c(2:5, 7:9))
    suspect <- rows$message[rows$line != 9L]
    expect_true(all(grepl("Check the intended URL", suspect, fixed = TRUE)))
    expect_false(any(grepl("Add the escaped|keep both|To match URLs|%",
                           suspect)))
    expect_match(suspect[[1L]], "U+200B (UTF-8 E2 80 8B, line byte 13)",
                 fixed = TRUE)
    expect_match(suspect[[5L]], "1 more distinct", fixed = TRUE)
    expect_match(rows$message[rows$line == 9L], "%D0%B6 for U+0436",
                 fixed = TRUE)
  }
})

test_that("Yandex keeps other escape warnings and checks possible mojibake", {
  unit <- "\u00c3\u00a9"
  text <- paste0("User-agent: *\nDisallow: /\u200b%41\n",
                 "Disallow: /", unit, "/", unit, "\n",
                 "Disallow: /", unit, "\n")
  d <- robots_validate_text(text)$diagnostics
  expect_identical(d$line[d$code == "rule_possible_mojibake"], 3L)
  messages <- d$message[d$code == "yandex_rule_inert_unicode"]
  expect_match(messages[[1L]], "escaped unreserved character", fixed = TRUE)
  expect_no_match(messages[[1L]], "%E2%80%8B", fixed = TRUE)
  expect_match(messages[[2L]], "Check the intended URL", fixed = TRUE)
  expect_match(messages[[3L]], "To match URLs", fixed = TRUE)
})
