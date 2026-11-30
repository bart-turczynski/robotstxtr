# ROBO-xcmvvlkr: a key Google reads as Allow, Disallow or User-agent by prefix,
# with an invisible, space or separator character before its colon. The
# accepted_directive_prefix message names no such character today. The next
# change names it with lookalike_note(), between the RFC 9309 sentence and the
# Bing and Yandex clause. The tests marked TODAY pin today's wording, which is
# wrong for a class-character key, and are changed by that commit. The rest
# hold on both.

xc_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

xc_codes <- function(body) robots_validate_text(body)$diagnostics$code

xc_rows <- function(body) {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == "accepted_directive_prefix", , drop = FALSE]
}

# The message validation_prefix_key_message() builds: `note` (a sentence, or
# NULL) sits between the RFC 9309 sentence and the Bing and Yandex clause.
xc_message <- function(key, type, note = NULL) {
  name <- c(disallow = "Disallow", allow = "Allow",
            "user-agent" = "User-agent")[[type]]
  what <- c(disallow = "a Disallow rule", allow = "an Allow rule",
            "user-agent" = "a User-agent line")[[type]]
  message <- paste0(
    "Google reads key `", key, "` as ", name, " (prefix match), so for ",
    "Google this line is ", what, "; RFC 9309 defines no such record. ",
    if (!is.null(note)) paste0(note, ". "),
    "Bing and Yandex may read this line differently."
  )
  if (identical(type, "disallow")) {
    message <- paste0(
      message, " For an AI-training opt-out, use a separate ",
      "`User-agent: __usage_ai-training` group, not stacked under another ",
      "User-agent line."
    )
  }
  message
}

# Google's decision for `token` on `path`, the reading each fixture states.
xc_google <- function(body, token, path) {
  r <- robots_evaluate_text_v1(body, paste0("https://example.com", path),
                               token, "google", "google")$results
  paste(r$url_decision, r$matched_line)
}

test_that("TODAY: a User-agent key with U+2028 before its colon names no character", {
  d <- xc_rows(xc_lines("User-agent : *", "Disallow: /x"))
  expect_identical(d$code, "accepted_directive_prefix")
  expect_identical(d$severity, "warning")
  expect_identical(d$line, 1L)
  expect_identical(d$directive, "user-agent")
  expect_identical(d$message,
                   xc_message("User-agent\\xE2\\x80\\xA8", "user-agent"))
})

test_that("TODAY: a Disallow key with a no-break space names no character", {
  d <- xc_rows(xc_lines("User-agent: *", "Disallow : /x"))
  expect_identical(d$line, 2L)
  expect_identical(d$directive, "disallow")
  expect_identical(d$message, xc_message("Disallow\\xC2\\xA0", "disallow"))
})

test_that("TODAY: an Allow key with a zero-width space names no character", {
  d <- xc_rows(xc_lines("User-agent: *", "Allow​: /x"))
  expect_identical(d$line, 2L)
  expect_identical(d$directive, "allow")
  expect_identical(d$message, xc_message("Allow\\xE2\\x80\\x8B", "allow"))
})

test_that("TODAY: two class characters before the colon name neither", {
  d <- xc_rows(xc_lines("User-agent: *", "Disallow​⁠: /x"))
  expect_identical(d$message,
                   xc_message("Disallow\\xE2\\x80\\x8B\\xE2\\x81\\xA0",
                              "disallow"))
})

test_that("TODAY: a line-1 BOM is skipped, and the key keeps its class character", {
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  body <- c(bom, charToRaw(xc_lines("Allow​: /x", "User-agent: *")))
  d <- xc_rows(body)
  expect_identical(d$line, 1L)
  expect_identical(d$message, xc_message("Allow\\xE2\\x80\\x8B", "allow"))
})

test_that("TODAY: a U+FEFF inside the key and a U+00AD before the colon name neither", {
  expect_identical(
    xc_rows(xc_lines("User-agent: *", "Disallow﻿: /x"))$message,
    xc_message("Disallow\\xEF\\xBB\\xBF", "disallow")
  )
  expect_identical(
    xc_rows(xc_lines("User-agent: *", "Disallow­: /x"))$message,
    xc_message("Disallow\\xC2\\xAD", "disallow")
  )
})

test_that("Google reads each class-character key as its directive", {
  # A User-agent key with U+2028 starts a group, so the rule on line 2 is its.
  expect_identical(
    xc_google(xc_lines("User-agent : *", "Disallow: /x"), "Googlebot",
              "/x"),
    "disallow 2"
  )
  expect_identical(
    xc_google(xc_lines("User-agent: *", "Disallow : /x"), "Googlebot",
              "/x"),
    "disallow 2"
  )
  # An Allow key with a zero-width space still allows /x over the Disallow.
  expect_identical(
    xc_google(xc_lines("User-agent: *", "Disallow: /", "Allow​: /x"),
              "Googlebot", "/x"),
    "allow 3"
  )
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  body <- c(bom, charToRaw(xc_lines("User-agent: *", "Disallow​: /x")))
  expect_identical(xc_google(body, "Googlebot", "/x"), "disallow 2")
})

test_that("an ASCII prefix key keeps today's message", {
  d <- xc_rows(xc_lines("User-agent: *", "Disallow-x: /a", "b"))
  expect_identical(d$message, xc_message("Disallow-x", "disallow"))
  # A NUL after the key: the key is found before it, and the message stays.
  body <- c(charToRaw("User-agent: *\nDisallow-x: /a"), as.raw(0),
            charToRaw("b\n"))
  expect_identical(xc_codes(body),
                   c("nul_byte", "accepted_directive_prefix",
                     "rule_cut_by_nul"))
  expect_identical(xc_rows(body)$message,
                   xc_message("Disallow-x", "disallow"))
})

test_that("a Latin-1 byte before the colon is invalid UTF-8 and keeps today's message", {
  body <- c(charToRaw("User-agent: *\nDisallow"), as.raw(0xa0),
            charToRaw(": /x\n"))
  expect_identical(xc_codes(body),
                   c("invalid_utf8", "accepted_directive_prefix"))
  expect_identical(xc_rows(body)$message,
                   xc_message("Disallow\\xA0", "disallow"))
})

test_that("a non-ASCII letter before the colon names no character", {
  # U+00E9 is in no class and no look-alike row, so no note.
  d <- xc_rows(xc_lines("User-agent: *", "Disallowé: /x"))
  expect_identical(d$message, xc_message("Disallow\\xC3\\xA9", "disallow"))
})

test_that("a key cut past the line buffer draws no prefix row", {
  # The colon lies past the 16,663-byte buffer, so the parser finds no key
  # there and the line is malformed, as today.
  body <- xc_lines("User-agent: *",
                   paste0("Disallow", strrep("a", 16655L), " : /x"))
  expect_false("accepted_directive_prefix" %in% xc_codes(body))
})
