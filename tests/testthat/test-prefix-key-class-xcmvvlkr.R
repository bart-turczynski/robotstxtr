# ROBO-xcmvvlkr: a key Google reads as Allow, Disallow or User-agent by prefix,
# with an invisible, space or separator character before its colon. The
# accepted_directive_prefix message names that character with lookalike_note(),
# between the RFC 9309 sentence and the Bing and Yandex clause. The byte offset
# counts from the key's first byte. Each copy of the key is shortened past 64
# bytes, and a backtick is written as \x60. A key of 64 bytes or fewer that is
# ASCII or not valid UTF-8 keeps its message, and a key past the line buffer
# draws no row.

xc_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

xc_codes <- function(body) robots_validate_text(body)$diagnostics$code

xc_rows <- function(body) {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == "accepted_directive_prefix", , drop = FALSE]
}

# The message validation_prefix_key_message() builds: `note` (the sentence of
# lookalike_note() for the key, or NULL) sits between the RFC 9309 sentence and
# the Bing and Yandex clause. A Disallow key's line then states what Google
# does with it (ROBO-xekipkgh): every Disallow fixture here is the only rule
# of a `User-agent: *` group, so Google applies `value` to `*`.
xc_message <- function(key, type, note = NULL, value = "/x") {
  name <- c(disallow = "Disallow", allow = "Allow",
            "user-agent" = "User-agent")[[type]]
  what <- c(disallow = "a Disallow rule", allow = "an Allow rule",
            "user-agent" = "a User-agent line")[[type]]
  state <- if (identical(type, "disallow")) {
    paste0("Google applies it as `Disallow: ", value, "` to the crawlers of ",
           "its group: `*`. ")
  }
  message <- paste0(
    "Google reads key `", key, "` as ", name, " (prefix match), so for ",
    "Google this line is ", what, "; RFC 9309 defines no such record. ",
    if (!is.null(note)) paste0(note, ". "), state,
    "Bing and Yandex may read this line differently."
  )
  if (identical(type, "disallow")) {
    message <- paste0(
      message, " No crawler operator documents a `", key, "` directive.",
      " For an AI-training opt-out, use a separate ",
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

test_that("a User-agent key with U+2028 before its colon names the separator", {
  d <- xc_rows(xc_lines("User-agent\u2028: *", "Disallow: /x"))
  expect_identical(d$code, "accepted_directive_prefix")
  expect_identical(d$severity, "warning")
  expect_identical(d$line, 1L)
  expect_identical(d$directive, "user-agent")
  expect_identical(d$message, xc_message(
    "User-agent\\xE2\\x80\\xA8", "user-agent",
    paste0("The key holds U+2028 LINE SEPARATOR at byte 11 of the key, ",
           "which is a line or paragraph separator; written in ASCII the key ",
           "is 'User-agent '")
  ))
})

test_that("a Disallow key with a no-break space names it", {
  d <- xc_rows(xc_lines("User-agent: *", "Disallow\u00a0: /x"))
  expect_identical(d$line, 2L)
  expect_identical(d$directive, "disallow")
  expect_identical(d$message, xc_message(
    "Disallow\\xC2\\xA0", "disallow",
    paste0("The key holds U+00A0 NO-BREAK SPACE at byte 9 of the key, which ",
           "is a no-break space; written in ASCII the key is 'Disallow '")
  ))
})

test_that("an Allow key with a zero-width space names it as invisible", {
  d <- xc_rows(xc_lines("User-agent: *", "Allow\u200b: /x"))
  expect_identical(d$line, 2L)
  expect_identical(d$directive, "allow")
  expect_identical(d$message, xc_message(
    "Allow\\xE2\\x80\\x8B", "allow",
    paste0("The key holds U+200B ZERO WIDTH SPACE at byte 6 of the key, ",
           "which is invisible; without it the key is 'Allow'")
  ))
})

test_that("two class characters before the colon are both named, as them", {
  d <- xc_rows(xc_lines("User-agent: *", "Disallow\u200b\u2060: /x"))
  expect_identical(d$message, xc_message(
    "Disallow\\xE2\\x80\\x8B\\xE2\\x81\\xA0", "disallow",
    paste0("The key holds characters that are invisible: U+200B ZERO WIDTH ",
           "SPACE at byte 9 of the key (invisible), U+2060 WORD JOINER at ",
           "byte 12 of the key (invisible); without them the key is ",
           "'Disallow'")
  ))
})

test_that("a line-1 BOM is skipped, and the offset counts after it", {
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  body <- c(bom, charToRaw(xc_lines("Allow\u200b: /x", "User-agent: *")))
  d <- xc_rows(body)
  expect_identical(d$line, 1L)
  expect_identical(d$message, xc_message(
    "Allow\\xE2\\x80\\x8B", "allow",
    paste0("The key holds U+200B ZERO WIDTH SPACE at byte 6 of the key, ",
           "which is invisible; without it the key is 'Allow'")
  ))
})

test_that("a U+FEFF inside the key and a U+00AD before the colon are named", {
  expect_identical(
    xc_rows(xc_lines("User-agent: *", "Disallow\ufeff: /x"))$message,
    xc_message("Disallow\\xEF\\xBB\\xBF", "disallow", paste0(
      "The key holds U+FEFF ZERO WIDTH NO-BREAK SPACE at byte 9 of the key, ",
      "which is invisible; without it the key is 'Disallow'"))
  )
  expect_identical(
    xc_rows(xc_lines("User-agent: *", "Disallow\u00ad: /x"))$message,
    xc_message("Disallow\\xC2\\xAD", "disallow", paste0(
      "The key holds U+00AD SOFT HYPHEN at byte 9 of the key, which is ",
      "invisible; without it the key is 'Disallow'"))
  )
})

test_that("a look-alike letter before the colon is named as its ASCII", {
  d <- xc_rows(xc_lines("User-agent: *", "Disallow\u0430: /x"))
  expect_identical(d$message, xc_message(
    "Disallow\\xD0\\xB0", "disallow",
    paste0("The key holds U+0430 CYRILLIC SMALL LETTER A at byte 9 of the ",
           "key, which looks like 'a'; written in ASCII the key is ",
           "'Disallowa'")
  ))
})

test_that("a backtick in the key is written as \\x60 in both copies", {
  d <- xc_rows(xc_lines("User-agent: *", "Disallow`x\u200b: /y"))
  expect_identical(d$message, xc_message(
    "Disallow\\x60x\\xE2\\x80\\x8B", "disallow",
    paste0("The key holds U+200B ZERO WIDTH SPACE at byte 11 of the key, ",
           "which is invisible; without it the key is 'Disallow\\x60x'"),
    value = "/y"
  ))
})

test_that("a class character near the end of the line buffer is still named", {
  # The key and its colon lie inside the 16,663-byte line buffer. Each copy of
  # the key is shortened to its first 60 bytes and "...".
  key <- paste0("Disallow", strrep("a", 16640L), "\u2028")
  d <- xc_rows(xc_lines("User-agent: *", paste0(key, ": /x")))
  expect_identical(d$line, 2L)
  expect_identical(d$message, xc_message(
    paste0("Disallow", strrep("a", 52L), "..."), "disallow",
    paste0("The key holds U+2028 LINE SEPARATOR at byte 16649 of the key, ",
           "which is a line or paragraph separator; written in ASCII the key ",
           "is 'Disallow", strrep("a", 52L), "...'")
  ))
})

test_that("a prefix key past 64 bytes is shortened, one of 64 is shown whole", {
  key64 <- paste0("Disallow", strrep("a", 56L))
  expect_identical(
    xc_rows(xc_lines("User-agent: *", paste0(key64, ": /x")))$message,
    xc_message(key64, "disallow")
  )
  key65 <- paste0("Disallow", strrep("a", 57L))
  expect_identical(
    xc_rows(xc_lines("User-agent: *", paste0(key65, ": /x")))$message,
    xc_message(paste0("Disallow", strrep("a", 52L), "..."), "disallow")
  )
})

# ROBO-tduiyzhi: the cut counts the key's bytes, not its escaped rendering,
# never splits a UTF-8 character, and comes before the escapes, so none is
# split.
test_that("a short non-ASCII key is shown whole, its repeat named first", {
  # Six U+200B: 26 bytes, past 64 characters once escaped.
  key <- paste0("Disallow", strrep("\u200b", 6L))
  expect_identical(
    xc_rows(xc_lines("User-agent: *", paste0(key, ": /x")))$message,
    xc_message(
      paste0("Disallow", strrep("\\xE2\\x80\\x8B", 6L)), "disallow",
      paste0("The key holds U+200B ZERO WIDTH SPACE first at byte 9 of the ",
             "key, which is invisible; without it the key is 'Disallow'")
    )
  )
})

test_that("the cut keeps a UTF-8 character whole", {
  # 72 bytes: byte 60 starts a two-byte U+00E9, so the cut keeps 59.
  key <- paste0("Disallowa", strrep("\u00e9", 30L), "\u200b")
  shown <- paste0("Disallowa", strrep("\\xC3\\xA9", 25L), "...")
  expect_identical(
    xc_rows(xc_lines("User-agent: *", paste0(key, ": /x")))$message,
    xc_message(shown, "disallow", paste0(
      "The key holds U+200B ZERO WIDTH SPACE at byte 70 of the key, which ",
      "is invisible; without it the key is 'Disallowa",
      strrep("\\xC3\\xA9", 25L), "...'"
    ))
  )
})

test_that("the cut comes before a backtick is written as \\x60", {
  key <- paste0("Disallow", strrep("`", 70L))
  message <- xc_rows(xc_lines("User-agent: *", paste0(key, ": /x")))$message
  expect_identical(
    message,
    xc_message(paste0("Disallow", strrep("\\x60", 52L), "..."), "disallow")
  )
})

test_that("a sentence that does not end with the spelling is kept", {
  # The guard degrades rather than aborting the validation.
  note <- list(sentence = "The key holds X at byte 3; without it 'zz'",
               spelled = "yy")
  expect_identical(validation_prefix_key_sentence(note),
                   "The key holds X at byte 3 of the key; without it 'zz'")
})

test_that("Google reads each class-character key as its directive", {
  # A User-agent key with U+2028 starts a group, so the rule on line 2 is its.
  expect_identical(
    xc_google(xc_lines("User-agent\u2028: *", "Disallow: /x"), "Googlebot",
              "/x"),
    "disallow 2"
  )
  expect_identical(
    xc_google(xc_lines("User-agent: *", "Disallow\u00a0: /x"), "Googlebot",
              "/x"),
    "disallow 2"
  )
  # An Allow key with a zero-width space still allows /x over the Disallow.
  expect_identical(
    xc_google(xc_lines("User-agent: *", "Disallow: /", "Allow\u200b: /x"),
              "Googlebot", "/x"),
    "allow 3"
  )
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  body <- c(bom, charToRaw(xc_lines("User-agent: *", "Disallow\u200b: /x")))
  expect_identical(xc_google(body, "Googlebot", "/x"), "disallow 2")
})

test_that("an ASCII prefix key keeps its message", {
  d <- xc_rows(xc_lines("User-agent: *", "Disallow-x: /a"))
  expect_identical(d$message,
                   xc_message("Disallow-x", "disallow", value = "/a"))
  # A NUL after the key: the key is found before it, and the message stays.
  body <- c(charToRaw("User-agent: *\nDisallow-x: /a"), as.raw(0),
            charToRaw("b\n"))
  expect_identical(xc_codes(body),
                   c("nul_byte", "accepted_directive_prefix",
                     "rule_cut_by_nul", "wildcard_group_not_obeyed"))
  expect_identical(xc_rows(body)$message,
                   xc_message("Disallow-x", "disallow", value = "/a"))
})

test_that("a Latin-1 byte before the colon keeps its message", {
  body <- c(charToRaw("User-agent: *\nDisallow"), as.raw(0xa0),
            charToRaw(": /x\n"))
  expect_identical(xc_codes(body),
                   c("invalid_utf8", "accepted_directive_prefix",
                     "wildcard_group_not_obeyed"))
  expect_identical(xc_rows(body)$message,
                   xc_message("Disallow\\xA0", "disallow"))
})

test_that("a non-ASCII letter before the colon names no character", {
  # U+00E9 is in no class and no look-alike row, so no sentence.
  d <- xc_rows(xc_lines("User-agent: *", "Disallow\u00e9: /x"))
  expect_identical(d$message, xc_message("Disallow\\xC3\\xA9", "disallow"))
})

test_that("a class character past the line buffer draws no prefix row", {
  # The colon lies past the 16,663-byte buffer, so the parser finds no key
  # there and the line is malformed, as today.
  body <- xc_lines("User-agent: *",
                   paste0("Disallow", strrep("a", 16655L), "\u2028 : /x"))
  expect_false("accepted_directive_prefix" %in% xc_codes(body))
})
