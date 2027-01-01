# Evidence: robotstxtbing 0.5.0 spec section 10, amendments 2026-12-03 and
# 2026-12-26 (U+0110, U+2019 and U+20AC);
# bingbot-latin1-sweep-served-v1 and adidxbot-latin1-sweep-served-v1,
# units u-0080..u-00ff, u-0300..u-036f and m-00e9/m-0301.
# The 2026-12-02 DECISIONS entry records the later-date 51-unit sample
# per profile; the 2026-12-03 entry adopts the set and inference labels.

skip_on_cran()

bing_unicode_rows <- function(report) {
  d <- report$diagnostics
  d[d$code == "bing_rule_inert_unicode", , drop = FALSE]
}

bing_raw_rows <- function(report) {
  d <- report$diagnostics
  d[d$code == "bing_rule_raw_non_ascii", , drop = FALSE]
}

test_that("the warning follows the adopted sweep set and keeps UTF-8 valid", {
  # Every Latin-1 and combining sweep unit, plus higher-scalar controls.
  points <- c(0x80:0x100, 0x10F:0x111, 0x300:0x370, 0x43F, 0x2018:0x201A,
              0x20AB:0x20AD, 0x4E00, 0x1F600)
  affected <- c(0x81, 0x8D, 0x8F, 0x90, 0x9D, 0xA0:0xFF, 0x110,
                0x301, 0x304, 0x305, 0x308, 0x30A, 0x327, 0x2019, 0x20AC)
  rules <- paste0("Disallow: /u/", sprintf("%04x", points), "/",
                  intToUtf8(points, multiple = TRUE), "/")
  body <- paste(c("User-agent: bingbot", rules, ""), collapse = "\n")
  report <- robots_validate_text(body, per_line = TRUE)
  rows <- bing_unicode_rows(report)
  expect_identical(rows$line, as.integer(which(points %in% affected) + 1L))
  expect_true(all(rows$severity == "warning"))
  expect_true(all(rows$directive == "disallow"))
  expect_identical(report$documents$encoding, "utf-8")
  expect_true(all(validUTF8(rows$message)))
  expect_true(all(grepl("Bing Tester", rows$message, fixed = TRUE)))
  expect_true(all(grepl("inferred", rows$message, fixed = TRUE)))
  expect_true(all(grepl("Live crawler behavior is not established",
                       rows$message, fixed = TRUE)))
  # Every other swept character gets the raw-rule row instead: one each.
  expect_identical(bing_raw_rows(report)$line,
                   as.integer(which(!points %in% affected) + 1L))
  raw_report <- robots_validate_text(charToRaw(body), per_line = TRUE)
  expect_identical(bing_unicode_rows(raw_report), rows)
})

test_that("canonical message: bing_rule_inert_unicode", {
  body <- paste0(
    "User-agent: adidxbot\nDisallow: /a\u00e9b\n",
    "Allow: /a\u00e9b\nDisallow: /*e\u0301$\n"
  )
  rows <- bing_unicode_rows(robots_validate_text(body))
  expect_identical(rows$line, 2:4)
  expect_identical(rows$directive, c("disallow", "allow", "disallow"))
  expect_match(rows$message[[1L]], "U+00E9 (UTF-8 C3 A9, line byte 13)",
               fixed = TRUE)
  expect_match(rows$message[[3L]], "U+0301 (UTF-8 CC 81, line byte 14)",
               fixed = TRUE)
  expect_match(rows$message[[2L]], "Allow, wildcard forms", fixed = TRUE)
  expect_snapshot(rows$message[[1L]])
  # Characters of one, two, three and four bytes before each of the set; the
  # second euro sign gets no entry of its own.
  rows <- bing_unicode_rows(robots_validate_text(paste0(
    "User-agent: bingbot\n",
    "Disallow: /\U0001f600\u2019s/\u0110\u20ac\u20ac\u00e9\n"
  )))
  expect_match(rows$message, fixed = TRUE, paste0(
    "contains U+2019 (UTF-8 E2 80 99, line byte 16), ",
    "U+0110 (UTF-8 C4 90, line byte 21), ",
    "U+20AC (UTF-8 E2 82 AC, line byte 23), ",
    "U+00E9 (UTF-8 C3 A9, line byte 29). "
  ))
})

test_that("Bing grammar, comments and encoded controls avoid false warnings", {
  body <- paste0(
    "User-agent: bingbot\n",
    "Disallow: /caf%C3%A9\nDisallow: /e%CC%81\n",
    "Disallow: /ok # \u00e9\n# Disallow: /\u00e9\n",
    "Disalow: /\u00e9\nDisallowAITraining: /\u00e9\n",
    "Disallow /\u00e9\nSitemap: https://example.com/\u00e9\n",
    "User-agent: \u00e9\nCrawl-delay: \u00e9\n",
    "User-agent: adidxbot\n",
    "\ufeffDisallow: /\u00e9\n",
    " \tDiSaLlOw \t: /caf\u00e9#comment\n"
  )
  report <- robots_validate_text(body)
  rows <- bing_unicode_rows(report)
  # Lines 6 to 8 are rules to Bing's own crawlers: two misspelled names and
  # one line with no colon (robotstxtbing 0.4.0).
  # Line 13, a key led by a mid-file byte-order mark, is no rule to Bing
  # though AdIdxBot selects its group.
  expect_identical(rows$line, c(6:8, 14L))
  expect_false(13L %in% bing_raw_rows(report)$line)
  expect_identical(rows$directive, rep("disallow", 4L))
  expect_match(rows$message[[1L]],
               "only Bingbot has this line as a rule: it reads `Disalow` as",
               fixed = TRUE)
  expect_match(rows$message[[2L]], "reads `DisallowAITraining` as `Disallow`",
               fixed = TRUE)
  expect_no_match(rows$message[[4L]], "has this line as a rule")
  # The same key in a group Bingbot selects gets no Bing row either.
  led <- robots_validate_text("User-agent: *\n\ufeffDisallow: /\u00e9\n")
  expect_identical(nrow(bing_unicode_rows(led)), 0L)
  expect_identical(nrow(bing_raw_rows(led)), 0L)
})

test_that("a misspelled Disallow warns only where a Bing crawler applies it", {
  # robotstxtbing 0.4.0: both obey a name as written, in lower case and in
  # upper case, and no other token does.
  who <- function(agent, key) {
    rows <- bing_unicode_rows(robots_validate_text(
      paste0(agent, "\n", key, ": /\u00e9\n")
    ))
    if (nrow(rows) == 0L) {
      return(character())
    }
    above <- strsplit(agent, "\n", fixed = TRUE)[[1L]]
    expect_identical(rows$line, length(above) + 1L)
    expect_identical(rows$directive, "disallow")
    names <- c("Bingbot", "AdIdxBot")
    lead <- sub("(has|have) this line as a rule.*", "", rows$message)
    names[vapply(names, grepl, NA, x = lead, fixed = TRUE)]
  }
  cases <- list(
    list("User-agent: bingbot", "Bingbot"),
    list("User-agent: *", "Bingbot"),
    list("Useragent: *", "Bingbot"),
    list("User-agent: adidxbot", "AdIdxBot"),
    list("User-agent: adidxbot\nUser-agent: bingbot",
         c("Bingbot", "AdIdxBot")),
    list("User-agent: Foo", character())
  )
  for (case in cases) {
    for (key in c("Disalow", "Dissallow", "disalow")) {
      expect_identical(who(case[[1L]], key), case[[2L]],
                       info = paste(case[[1L]], key))
    }
    expect_identical(who(case[[1L]], "DisAlow"), character(),
                     info = case[[1L]])
  }
  both <- "User-agent: adidxbot\nUser-agent: bingbot\n%s: /\u00e9\n"
  for (key in c("Disalow", "Dissallow")) {
    expect_match(bing_unicode_rows(robots_validate_text(
      sprintf(both, key)
    ))$message, "^Bingbot and AdIdxBot have this line as a rule: they read")
  }
  # A `*` group is no longer Bingbot's once a line names it.
  rows <- bing_unicode_rows(robots_validate_text(
    "User-agent: *\nDisalow: /\u00e9\n\nUseragent: bingbot\nDisallow: /a\n"
  ))
  expect_identical(nrow(rows), 0L)
})

test_that("malformed values keep encoding diagnostics without Unicode claims", {
  body <- c(charToRaw("User-agent: bingbot\nDisallow: /caf"),
            as.raw(0xe9), charToRaw("\nDisallow: /"),
            as.raw(c(0xc3, 0x28)), charToRaw("\u00e9\n"))
  report <- robots_validate_text(body)
  expect_identical(nrow(bing_unicode_rows(report)), 0L)
  expect_identical(report$documents$encoding, "invalid-utf-8")
  d <- report$diagnostics
  expect_identical(d$line[d$code == "invalid_utf8"], 2:3)

  comment <- c(charToRaw("User-agent: bingbot\nDisallow: /\u00e9 # "),
               as.raw(0xff), charToRaw("\n"))
  report <- robots_validate_text(comment)
  expect_identical(bing_unicode_rows(report)$line, 2L)
  expect_true("invalid_utf8_comment" %in% report$diagnostics$code)
})

test_that("Bing reads past Google's line buffer and NUL cut", {
  body <- c(charToRaw(paste0("User-agent: bingbot\nDisallow: /",
                             strrep("a", 16663L), "\u00e9\nAllow: /a")),
            as.raw(0), charToRaw("\u0301\n"))
  rows <- bing_unicode_rows(robots_validate_text(body))
  expect_identical(rows$line, 2:3)
  expect_match(rows$message[[2L]], "NUL handling here is package behavior",
               fixed = TRUE)
})

test_that("a raw rule outside the set matches the raw URL on Bing only", {
  # Google's matcher escapes the rule (MaybeEscapePattern); the package's Bing
  # matcher compares it as written, so it misses the escaped URL.
  # Each cell: the escaped URL path, then the raw one.
  decide <- function(rule, paths, reader) {
    robots_evaluate_text_v1(
      paste0("User-agent: *\nDisallow: ", rule, "\n"),
      paste0("https://example.com", paths), "Foo", reader, reader
    )$results$url_decision
  }
  readers <- c("google", "bing", "yandex", "rfc9309")
  cases <- list(
    list("/ж", c("/%D0%B6", "/ж"),
         c("disallow allow", "allow disallow", "allow allow",
           "disallow disallow")),
    list("/%D0%B6", c("/%D0%B6", "/ж"),
         c("disallow allow", "disallow allow", "disallow disallow",
           "disallow disallow")),
    # A character in the set: the package's Bing matcher drops the rule.
    list("/é", c("/%C3%A9", "/é"),
         c("disallow allow", "allow allow", "allow allow",
           "disallow disallow"))
  )
  for (case in cases) {
    got <- vapply(readers, function(reader) {
      paste(decide(case[[1L]], case[[2L]], reader), collapse = " ")
    }, "", USE.NAMES = FALSE)
    expect_identical(got, case[[3L]], info = case[[1L]])
  }
})

test_that("a raw character outside the set gets the raw-rule row instead", {
  report <- robots_validate_text("User-agent: *\nDisallow: /ж\n")
  expect_identical(nrow(bing_unicode_rows(report)), 0L)
  rows <- bing_raw_rows(report)
  expect_identical(rows$line, 2L)
  expect_identical(rows$severity, "warning")
  expect_identical(rows$directive, "disallow")
})

test_that("canonical message: bing_rule_raw_non_ascii", {
  rows <- bing_raw_rows(robots_validate_text(
    "User-agent: *\nDisallow: /ж\n"
  ))
  expect_match(rows$message, "raw U+0436 (UTF-8 D0 B6, line byte 12)",
               fixed = TRUE)
  expect_match(rows$message, "(%D0%B6 for U+0436)", fixed = TRUE)
  # Bing's tester measured both halves for a raw and an escaped Cyrillic
  # rule (bingbot-unicode-v1, p20 and p21): the advice keeps both forms.
  # The escaped-rule result is case-exact: the upper-case escaped rule
  # matched the upper-case target and not the lower-case one.
  expect_match(rows$message,
               "matched an escaped rule only to the identically escaped URL",
               fixed = TRUE)
  # Of the two recorded Bing crawlers, only Bingbot falls back to `*`.
  expect_match(rows$message, "^For Bingbot, the package's Bing matcher")
  expect_match(rows$message, "and keep the raw one", fixed = TRUE)
  expect_no_match(rows$message, "tester result", fixed = TRUE)
  expect_no_match(rows$message, "instead", fixed = TRUE)
  expect_no_match(rows$message, "ignores this rule", fixed = TRUE)
  expect_snapshot(rows$message)
})

test_that("the raw-rule row reads only rules a Bing crawler applies", {
  lines_of <- function(text) bing_raw_rows(robots_validate_text(text))$line
  # A group Bingbot and AdIdxBot pass over, and a rule before any group.
  expect_identical(lines_of(paste0(
    "User-agent: Yandex\nDisallow: /кат\nUser-agent: *\nDisallow: /tmp\n"
  )), integer())
  expect_identical(lines_of("User-agent: Googlebot\nDisallow: /ж\n"),
                   integer())
  expect_identical(lines_of("Disallow: /ж\n"), integer())
  # Groups either crawler selects keep the row.
  expect_identical(lines_of("User-agent: *\nDisallow: /ж\n"), 2L)
  expect_identical(lines_of("User-agent: bingbot\nDisallow: /ж\n"), 2L)
  adidx <- bing_raw_rows(robots_validate_text(paste0(
    "User-agent: adidxbot\nDisallow: /ж\nUser-agent: *\nDisallow: /a\n"
  )))
  expect_identical(adidx$line, 2L)
  # The message names only the crawlers that apply the rule.
  expect_match(adidx$message, "^For AdIdxBot, the package's Bing matcher")
  both <- bing_raw_rows(robots_validate_text(
    "User-agent: bingbot\nUser-agent: adidxbot\nDisallow: /ж\n"
  ))
  expect_match(both$message, "^For Bingbot and AdIdxBot, the package's Bing")
  # Bingbot and AdIdxBot are the only Bing crawlers the package records.
  # With a `bingbot` group in the file neither reads the `*` group, and the
  # Bing tokens that might (msnbot, BingPreview) are not recorded, so the
  # `*` rule gets no row.
  expect_identical(lines_of(paste0(
    "User-agent: bingbot\nDisallow: /a\n",
    "User-agent: *\nDisallow: /ж\n"
  )), integer())
  expect_identical(lines_of(paste0(
    "User-agent: bingbot\nDisallow: /a\n",
    "User-agent: adidxbot\nDisallow: /a\n",
    "User-agent: *\nDisallow: /ж\n"
  )), integer())
  # The same selection where a misspelled line gives the crawlers their own
  # reading of the file.
  expect_identical(lines_of(paste0(
    "User-agent: Yandex\nDisallow: /кат\n",
    "User-agent: bingbot\nDisalow: /x\nDisallow: /ж\n"
  )), 5L)
})

test_that("the inert-set row reads only rules a Bing crawler applies", {
  lines_of <- function(text) bing_unicode_rows(robots_validate_text(text))$line
  # A group Bingbot and AdIdxBot pass over, and a rule before any group.
  expect_identical(lines_of(paste0(
    "User-agent: Yandex\nDisallow: /e\u0301\nUser-agent: *\nDisallow: /tmp\n"
  )), integer())
  expect_identical(lines_of("User-agent: Googlebot\nDisallow: /e\u0301\n"),
                   integer())
  expect_identical(lines_of("Disallow: /e\u0301\n"), integer())
  expect_identical(lines_of("Allow: /\u00e9\nUser-agent: *\nDisallow: /a\n"),
                   integer())
  # Groups either crawler selects keep the row.
  expect_identical(lines_of("User-agent: *\nDisallow: /e\u0301\n"), 2L)
  expect_identical(lines_of("User-agent: Bingbot\nDisallow: /e\u0301\n"), 2L)
  expect_identical(lines_of(paste0(
    "User-agent: adidxbot\nDisallow: /e\u0301\nUser-agent: *\nDisallow: /a\n"
  )), 2L)
  # With a `bingbot` group in the file neither recorded crawler reads `*`.
  expect_identical(lines_of(paste0(
    "User-agent: bingbot\nDisallow: /a\n",
    "User-agent: *\nDisallow: /e\u0301\n"
  )), integer())
  # The same selection where a misspelled line gives the crawlers their own
  # reading of the file.
  expect_identical(lines_of(paste0(
    "User-agent: Yandex\nDisallow: /e\u0301\n",
    "User-agent: bingbot\nDisalow: /x\nDisallow: /\u00e9\n"
  )), 5L)
})

test_that("a value with a character from the set keeps the old row only", {
  for (value in c("/é", "/éж", "/жé")) {
    report <- robots_validate_text(paste0("User-agent: *\nDisallow: ",
                                          value, "\n"))
    expect_identical(bing_unicode_rows(report)$line, 2L, info = value)
    expect_identical(nrow(bing_raw_rows(report)), 0L, info = value)
  }
  latin1 <- "User-agent: *\nDisallow: /caf\xe9\n"
  Encoding(latin1) <- "latin1"
  report <- robots_validate_text(latin1)
  expect_identical(bing_unicode_rows(report)$line, 2L)
  expect_identical(nrow(bing_raw_rows(report)), 0L)
})

test_that("the raw-rule row covers every rule form Bing reads", {
  body <- paste0(
    "User-agent: *\n",
    "Disallow: /\u0080\n",          # U+0080, outside the set
    "Disallow: /Ā\n",          # U+0100, just past Latin-1
    "Disallow: /̀\n",          # a combining mark outside the six
    "Allow: /一\n",             # three bytes
    "Disallow: /*\U0001F600$\n",    # four bytes, wildcard and anchor
    "Disallow: *ж\n",          # led by `*`
    " \tDiSaLlOw \t: /ж \t# ж\n",
    "Disallow: /%D0%B6\n"           # the escaped twin: line 8 still warns
  )
  rows <- bing_raw_rows(robots_validate_text(body))
  expect_identical(rows$line, 2:8)
  expect_identical(rows$directive, c("disallow", "disallow", "disallow",
                                     "allow", "disallow", "disallow",
                                     "disallow"))
  expect_match(rows$message[[1L]], "U+0080 (UTF-8 C2 80, line byte 12)",
               fixed = TRUE)
  expect_match(rows$message[[2L]], "(%C4%80 for U+0100)", fixed = TRUE)
  expect_match(rows$message[[4L]], "U+4E00 (UTF-8 E4 B8 80, line byte 9)",
               fixed = TRUE)
  expect_match(rows$message[[5L]],
               "U+1F600 (UTF-8 F0 9F 98 80, line byte 13)", fixed = TRUE)
  expect_match(rows$message[[5L]], "(%F0%9F%98%80 for U+1F600)",
               fixed = TRUE)
  expect_match(rows$message[[7L]], "U+0436 (UTF-8 D0 B6, line byte 16)",
               fixed = TRUE)
  expect_match(rows$message[[7L]], "also holds the escaped form",
               fixed = TRUE)
})

test_that("an escaped twin in the group changes the advice to keep both", {
  message_of <- function(text) {
    bing_raw_rows(robots_validate_text(text))$message[[1L]]
  }
  twin <- message_of("User-agent: *\nDisallow: /ж\nDisallow: /%D0%B6\n")
  expect_match(twin, paste0(
    "The group also holds the escaped form (%D0%B6 for U+0436): keep both ",
    "rules, since each form matches only its own spelling."
  ), fixed = TRUE)
  expect_no_match(twin, "Add the escaped form", fixed = TRUE)
  # The whole value counts, and the twin may come first.
  expect_match(message_of(paste0(
    "User-agent: *\nDisallow: /a%D0%B6b%E4%B8%80\nDisallow: /aжb一\n"
  )), "also holds the escaped form (%D0%B6 for U+0436)", fixed = TRUE)
  # Bing's matcher upper-cases the escapes of a rule, and not those of a URL,
  # so a lower-case twin matches the same URLs (#287).
  lower <- "User-agent: *\nDisallow: /ж\nDisallow: /%d0%b6\n"
  expect_identical(
    robots_evaluate_text_v1(
      lower, paste0("https://example.test/", c("%D0%B6", "%d0%b6", "ж")),
      "bingbot", reader = "bing", url_normalization = "none"
    )$results$matched_line, c(3L, NA, 2L)
  )
  expect_match(message_of(lower), "also holds the escaped form", fixed = TRUE)
  # An escape of the raw rule's own, in any case.
  expect_match(message_of("User-agent: *\nAllow: /ж%2b\nAllow: /%d0%B6%2B\n"),
               "also holds the escaped form", fixed = TRUE)
  # A NUL is no `%00`.
  nul <- validate_document_bytes(
    c(charToRaw("User-agent: *\nDisallow: /ж%00\nDisallow: /%d0%b6"),
      as.raw(0L), charToRaw("\n")), "x", "supplied", "supplied"
  )$diagnostics
  expect_match(nul$message[nul$code == "bing_rule_raw_non_ascii"],
               "Add the escaped form", fixed = TRUE)
  # Not a twin: the other directive, another group, another value.
  for (text in c(
    "User-agent: *\nDisallow: /ж%2b\nDisallow: /%D0%B6+\n",
    "User-agent: *\nDisallow: /ж\nAllow: /%D0%B6\n",
    "User-agent: *\nDisallow: /ж\nUser-agent: x\nDisallow: /%D0%B6\n",
    "User-agent: *\nDisallow: /жx\nDisallow: /%D0%B6\n"
  )) {
    expect_match(message_of(text),
                 "Add the escaped form as a second rule (%D0%B6 for U+0436)",
                 fixed = TRUE, info = text)
  }
})

test_that("the raw-rule row lists ten distinct characters and counts more", {
  chars <- intToUtf8(c(0x410:0x41b, 0x410), multiple = TRUE)
  rows <- bing_raw_rows(robots_validate_text(paste0(
    "User-agent: *\nDisallow: /", paste(chars, collapse = ""), "\n"
  )))
  expect_identical(lengths(regmatches(rows$message,
                                      gregexpr("U\\+04[01]", rows$message))),
                   11L)
  expect_match(rows$message, "U+0419 (UTF-8 D0 99, line byte 30), and 2 more",
               fixed = TRUE)
})

test_that("rules that match no URL for another reason get no raw-rule row", {
  # Each value control sits in a `User-agent: *` group, which Bingbot and
  # AdIdxBot select, so only the value checks keep it silent.
  in_star <- function(...) {
    body <- c(charToRaw("User-agent: *\n"), ...)
    nrow(bing_raw_rows(robots_validate_text(body)))
  }
  expect_identical(in_star(charToRaw("Disallow: /ж\n")), 1L)
  # Not led by `/` or `*`.
  expect_identical(in_star(charToRaw("Disallow: ж\n")), 0L)
  # A NUL in the value.
  expect_identical(in_star(charToRaw("Disallow: /a"), as.raw(0),
                           charToRaw("ж\n")), 0L)
  # Malformed UTF-8 after a well-formed character.
  expect_identical(in_star(charToRaw("Disallow: /жcaf"), as.raw(0xd0),
                           charToRaw("\n")), 0L)
  expect_identical(in_star(charToRaw(paste0(
    "Disallow: /%D0%B6\n",
    "Disallow: /ok # ж\n# Disallow: /ж\n",
    "Sitemap: https://example.com/ж\n",
    "DisallowFoo: /ж\nDisallow:\n",
    "User-agent: ж\nDisallow: /a\n"
  ))), 0L)
  expect_identical(nrow(bing_raw_rows(robots_validate_text(""))), 0L)
  # Bing's parser keeps a leading BOM, and the rule has no User-agent line
  # above it, so no group holds it: a scope control, not a value one.
  first <- robots_validate_text("﻿Disallow: /ж\n")
  expect_identical(nrow(bing_raw_rows(first)), 0L)
})

test_that("the raw-rule row reads Bing's misspellings and long lines", {
  rows <- bing_raw_rows(robots_validate_text(
    "User-agent: bingbot\nDisalow: /ж\n"
  ))
  expect_identical(rows$line, 2L)
  expect_identical(rows$directive, "disallow")
  expect_match(rows$message,
               "^Of Bing's crawlers, only Bingbot has this line as a rule")
  both <- bing_raw_rows(robots_validate_text(
    "User-agent: adidxbot\nUser-agent: bingbot\nDisalow: /ж\n"
  ))
  expect_match(both$message, "^Bingbot and AdIdxBot have this line as a rule")
  expect_match(both$message, "`Disallow`. For Bingbot and AdIdxBot, the",
               fixed = TRUE)
  # A spelling only Bingbot obeys: the twin search skips AdIdxBot's reading,
  # which has no rule on that line.
  one <- bing_raw_rows(robots_validate_text(
    "User-agent: *\nDissallow: /ж\nDissallow: /%D0%B6\n"
  ))
  expect_identical(one$line, 2L)
  expect_match(one$message, "`Disallow`. For Bingbot, the", fixed = TRUE)
  expect_match(one$message, "also holds the escaped form", fixed = TRUE)
  none <- robots_validate_text("User-agent: Foo\nDisalow: /ж\n")
  expect_identical(nrow(bing_raw_rows(none)), 0L)

  long <- paste0("User-agent: *\nDisallow: /", strrep("a", 16663L),
                 "ж\n")
  rows <- bing_raw_rows(robots_validate_text(long))
  expect_identical(rows$line, 2L)
  expect_match(rows$message, "line byte 16675", fixed = TRUE)
})

test_that("URL validation preserves the fetched bytes and warning", {
  bytes <- charToRaw("User-agent: bingbot\nDisallow: /caf\u00e9\n")
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = bytes)
  })
  from_url <- robots_validate_url("https://example.com/page")
  from_text <- robots_validate_text(bytes)
  expect_identical(bing_unicode_rows(from_url)$message,
                   bing_unicode_rows(from_text)$message)
  expect_identical(bing_unicode_rows(from_url)$line, 2L)
  expect_identical(from_url$documents$encoding, "utf-8")
})

test_that("a body Bing's parser refuses gets neither Bing row", {
  # 16,384 access rules is the parser's cap: one more and it refuses the body.
  body <- function(n) {
    paste(c("User-agent: bingbot", "Disallow: /caf\u00e9", "Disallow: /\u0436",
            sprintf("Disallow: /p%d", seq_len(n))), collapse = "\n")
  }
  kept <- robots_validate_text(body(16382L))
  expect_identical(bing_unicode_rows(kept)$line, 2L)
  expect_identical(bing_raw_rows(kept)$line, 3L)
  refused <- robots_validate_text(body(16383L))
  expect_identical(nrow(bing_unicode_rows(refused)), 0L)
  expect_identical(nrow(bing_raw_rows(refused)), 0L)
})

test_that("the escaped form counts only in the raw rule's own group and kind", {
  advice <- function(text) {
    grepl("The group also holds the escaped form",
          bing_raw_rows(robots_validate_text(text))$message, fixed = TRUE)
  }
  expect_identical(advice(paste0(
    "User-agent: *\nDisallow: /ж\nDisallow: /б\nDisallow: /%D0%B6\n"
  )), c(TRUE, FALSE))
  # An Allow and another group's rule are no such form.
  expect_false(advice("User-agent: *\nDisallow: /ж\nAllow: /%D0%B6\n"))
  expect_false(advice(paste0(
    "User-agent: *\nDisallow: /ж\n\nUser-agent: Foo\nDisallow: /%D0%B6\n"
  )))
  # A rule only one of the two crawlers reads.
  expect_true(advice(paste0(
    "User-agent: bingbot\nDisalow: /ж\nDisallow: /%D0%B6\n",
    "\nUser-agent: adidxbot\nDisallow: /ж/\n"
  ))[[1L]])
})

test_that("each rule's escaped form is worked out once, not once per rule", {
  # The sibling search compared every raw rule with every other one (#132).
  spelled <- 0L
  form <- bing_escaped_form
  local_mocked_bindings(bing_escaped_form = function(value) {
    spelled <<- spelled + 1L # nolint: undesirable_operator_linter.
    form(value)
  })
  work <- function(n) {
    spelled <<- 0L # nolint: undesirable_operator_linter.
    x <- paste0("User-agent: *\n",
                paste0("Disallow: /ж", seq_len(n), "/\n", collapse = ""))
    rows <- bing_raw_rows(robots_validate_text(x, per_line = TRUE))
    expect_identical(nrow(rows), as.integer(n))
    spelled
  }
  # Two crawlers read the file, Bingbot and AdIdxBot.
  expect_identical(c(work(20L), work(40L)), c(40L, 80L))
})

test_that("a twin counts only where every crawler of the row reads it", {
  message_of <- function(text) {
    bing_raw_rows(robots_validate_text(text))$message[[1L]]
  }
  decides <- function(text, token) {
    robots_evaluate_text_v1(text, "https://example.test/%D1%8F", token,
                            reader = "bing")$results$matched_line
  }
  add <- "Add the escaped form as a second rule (%D1%8F for U+044F)"
  keep <- "The group also holds the escaped form (%D1%8F for U+044F)"
  # Bingbot's `*` group ends at the bare User-agent line.
  ended <- "User-agent: *\nDisallow: /\nAllow: /я\nUser-agent:\n%s: /%%D1%%8F\n"
  ended <- sprintf(ended, "Allow")
  expect_identical(decides(ended, "bingbot"), 2L)
  expect_match(message_of(ended), bing_bare_note, fixed = TRUE)
  expect_no_match(message_of(ended), "Add the escaped form", fixed = TRUE)
  # Only Bingbot reads AllowAITraining as an Allow.
  named <- function(...) {
    paste0(paste0("User-agent: ", c(...), "\n", collapse = ""),
           "Disallow: /\nAllow: /я\nAllowAITraining: /%D1%8F\n")
  }
  expect_identical(decides(named("adidxbot"), "adidxbot"), 2L)
  expect_match(message_of(named("adidxbot")), add, fixed = TRUE)
  expect_match(message_of(named("bingbot", "adidxbot")), add, fixed = TRUE)
  expect_identical(decides(named("bingbot"), "bingbot"), 4L)
  expect_match(message_of(named("bingbot")), keep, fixed = TRUE)
})

test_that("the rows show a name with the space it needs", {
  decides <- function(name) {
    robots_evaluate_text_v1(
      paste0("User-agent: *\n", name, ":/я\n"), "https://example.test/я",
      "bingbot", reader = "bing"
    )$results$url_decision
  }
  expect_identical(decides("Disallow some"), "disallow")
  expect_identical(decides("Disallowsome"), "allow")
  raw <- bing_raw_rows(robots_validate_text(
    "User-agent: *\n Disallow some : /я\n"
  ))
  expect_match(raw$message, "it reads `Disallow some` as `Disallow`",
               fixed = TRUE)
  inert <- bing_unicode_rows(robots_validate_text(
    "User-agent: *\nDisallow some:/é\n"
  ))
  expect_match(inert$message, "it reads `Disallow some` as `Disallow`",
               fixed = TRUE)
})

test_that("an Allow of an index page is said to open its folder too", {
  body <- "User-agent: *\nDisallow: /\nAllow: /d/index.htm%s\n"
  for (page in c("я", "%D1%8F")) {
    expect_identical(robots_evaluate_text_v1(
      sprintf(body, page), "https://example.test/d/", "bingbot",
      reader = "bing"
    )$results$url_decision, "allow")
  }
  said <- "it also applies to the folder '/d/', and so would its escaped form"
  expect_match(bing_raw_rows(robots_validate_text(sprintf(body, "я")))$message,
               said, fixed = TRUE)
  other <- bing_raw_rows(robots_validate_text(
    "User-agent: *\nDisallow: /d/index.htmя\nAllow: /d/я\n"
  ))
  expect_identical(nrow(other), 2L)
  expect_no_match(other$message, "also applies to the folder", fixed = TRUE)
})
