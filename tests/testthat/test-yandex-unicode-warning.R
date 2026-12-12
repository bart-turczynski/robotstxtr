# Evidence: Yandex Webmaster's robots.txt analyzer, submitted bodies, crawler
# label Yandex, Disallow rules only. The accepted cases and their observation
# IDs are in inst/yandex-corpus/cases.json:
# - ydx-y4-raw-non-ascii-rules and ydx-y4-escaped-rule-control, observed
#   2026-11-24 and 2026-11-30;
# - ydx-20-literal-unicode-rules and ydx-21-escaped-unicode-rules, observed
#   2026-07-17 and 2026-11-24.
# Expected lines are written by hand from those bodies. Allow, wildcards and
# any other character are inferred from the package's Yandex backend.
yandex_unicode_body <- function(id) {
  path <- file.path(yandex_corpus_dir(), "bodies", paste0(id, ".txt"))
  readBin(path, "raw", file.size(path))
}

yandex_unicode_decisions <- function(rule, paths, token = "Yandex",
                                     reader = "yandex") {
  body <- paste0("User-agent: ", token, "\nDisallow: ", rule, "\n")
  robots_evaluate_text_v1(
    body, paste0("https://example.com", paths), token, reader, reader
  )$results$url_decision
}

test_that("the backend matches escaped rules only, whatever the target", {
  # Raw, upper-case and lower-case spellings of one target; the first three
  # characters are measured, U+4E00 is not.
  spellings <- list(
    c("/x/п", "/x/%D0%BF", "/x/%d0%bf"),
    c("/x/é", "/x/%C3%A9", "/x/%c3%a9"),
    c("/x/\U0001F600", "/x/%F0%9F%98%80", "/x/%f0%9f%98%80"),
    c("/x/一", "/x/%E4%B8%80", "/x/%e4%b8%80")
  )
  for (s in spellings) {
    expect_identical(yandex_unicode_decisions(s[[1L]], s), rep("allow", 3L),
                     info = s[[2L]])
    expect_identical(yandex_unicode_decisions(s[[2L]], s),
                     rep("disallow", 3L), info = s[[2L]])
    expect_identical(yandex_unicode_decisions(s[[3L]], s), rep("allow", 3L),
                     info = s[[2L]])
  }
})

test_that("Google matches a raw rule against the escaped URL", {
  # Google, "How Google interprets the robots.txt specification": UTF-8 rule
  # values are compared in percent-encoded form.
  expect_identical(
    yandex_unicode_decisions("/café", "/caf%C3%A9", "Googlebot",
                             "google"),
    "disallow"
  )
})

yandex_unicode_rows <- function(body) {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == "yandex_rule_inert_unicode", , drop = FALSE]
}

# The rows for one rule line after a `User-agent: Yandex` line.
yandex_unicode_line <- function(...) {
  yandex_unicode_rows(paste0("User-agent: Yandex\n", ..., "\n"))
}

test_that("canonical message: yandex_rule_inert_unicode", {
  rows <- yandex_unicode_line("Disallow: /a\u00e9b")
  expect_identical(rows$line, 2L)
  expect_identical(rows$severity, "warning")
  expect_identical(rows$directive, "disallow")
  expect_snapshot(rows$message)
})

test_that("measured raw rules warn, their controls and repairs do not", {
  y4 <- yandex_unicode_body("ydx-y4-raw-non-ascii-rules")
  p20 <- yandex_unicode_body("ydx-20-literal-unicode-rules")
  expect_identical(yandex_unicode_rows(y4)$line, c(3L, 5L))
  expect_identical(yandex_unicode_rows(p20)$line, 3:6)
  expect_identical(
    robots_validate_text(y4)$documents$encoding, "utf-8"
  )
  # Character input gives the same rows as raw input.
  text <- rawToChar(p20)
  Encoding(text) <- "UTF-8"
  expect_identical(yandex_unicode_rows(text), yandex_unicode_rows(p20))

  for (id in c("ydx-y4-escaped-rule-control",
               "ydx-21-escaped-unicode-rules")) {
    expect_identical(nrow(yandex_unicode_rows(yandex_unicode_body(id))), 0L,
                     info = id)
  }
})

test_that("each distinct character is named once, at its first byte", {
  rows <- yandex_unicode_line("Disallow: /\u043f\u00e9\u043fe\u0301\U0001F600")
  expect_match(
    rows$message,
    paste0("raw U+043F (UTF-8 D0 BF, line byte 12), ",
           "U+00E9 (UTF-8 C3 A9, line byte 14), ",
           "U+0301 (UTF-8 CC 81, line byte 19), ",
           "U+1F600 (UTF-8 F0 9F 98 80, line byte 21). "),
    fixed = TRUE
  )
  expect_match(rows$message, "(%D0%BF for U+043F)", fixed = TRUE)

  three <- yandex_unicode_line("Disallow: /\u4e00")
  expect_match(three$message, "raw U+4E00 (UTF-8 E4 B8 80, line byte 12).",
               fixed = TRUE)

  many <- intToUtf8(0x430:0x43B)
  rows <- yandex_unicode_line("Disallow: /", many)
  expect_match(rows$message, "line byte 30), and 2 more distinct characters.",
               fixed = TRUE)
  expect_no_match(rows$message, "U+043A", fixed = TRUE)
})

test_that("Allow and wildcard rules warn as inferred", {
  rows <- yandex_unicode_rows(paste0(
    "User-agent: Yandex\nAllow: /\u043f\nDisallow: *\u043f\n",
    "Disallow: /*\u043f$\n"
  ))
  expect_identical(rows$line, 2:4)
  expect_identical(rows$directive, c("allow", "disallow", "disallow"))
  expect_true(all(grepl("other characters, Allow rules and wildcards are",
                        rows$message, fixed = TRUE)))
})

test_that("the line is read with Yandex's field names and comments", {
  silent <- c(
    "Disallow: /ok # \u00e9", "# Disallow: /\u00e9", "Disalow: /\u00e9",
    "DisallowAITraining: /\u00e9", "Disallow /\u00e9",
    "Sitemap: https://example.com/\u00e9", "User-agent: \u00e9",
    "Crawl-delay: \u00e9", ": /\u00e9", "\u00e9", "\u00e9Disallow: /a",
    "Disallow:", "Disallow: # \u00e9",
    # ASCII characters the analyzer flags as suspect in rules that match.
    "Disallow: /a<b", "Disallow: /a$b",
    # The backend drops a value led by neither `/` nor `*`.
    "Disallow: caf\u00e9", "Disallow: \u00e9/"
  )
  for (line in silent) {
    expect_identical(nrow(yandex_unicode_line(line)), 0L, info = line)
  }
  for (line in c("Disallow : /\u00e9", " \tDiSaLlOw\t:\t /\u00e9 \t#x")) {
    expect_identical(yandex_unicode_line(line)$directive, "disallow",
                     info = line)
  }
  # A rule before any User-agent line, and CR line ends.
  expect_identical(
    yandex_unicode_rows("Disallow: /\u00e9\rAllow: /\r\rAllow: /\u00e9")$line,
    c(1L, 4L)
  )
})

test_that("a byte-order mark is skipped at the start of line 1 only", {
  rows <- yandex_unicode_rows(
    "\ufeffDisallow: /\u00e9\n\ufeffDisallow: /\u00e9\n"
  )
  expect_identical(rows$line, 1L)
  # The column counts the mark's three bytes.
  expect_match(rows$message, "line byte 15)", fixed = TRUE)
})

test_that("malformed values keep their encoding diagnostics only", {
  body <- c(charToRaw("User-agent: Yandex\nDisallow: /caf"), as.raw(0xe9),
            charToRaw("\nDisallow: /\u00e9"), as.raw(c(0xc3, 0x28)),
            charToRaw("\nDisallow: /\u00e9 # "), as.raw(0xff),
            charToRaw("\n"))
  report <- robots_validate_text(body)
  d <- report$diagnostics
  expect_identical(d$line[d$code == "invalid_utf8"], 2:3)
  expect_identical(d$line[d$code == "invalid_utf8_comment"], 4L)
  expect_identical(d$line[d$code == "yandex_rule_inert_unicode"], 4L)
  expect_identical(report$documents$encoding, "invalid-utf-8")
})

test_that("the line is read past a NUL and past Google's line buffer", {
  body <- c(charToRaw("User-agent: Yandex\nDisallow: /a"), as.raw(0),
            charToRaw(paste0("\u00e9\nDisallow: /", strrep("a", 16663L),
                             "\u00e9\n")))
  rows <- yandex_unicode_rows(body)
  expect_identical(rows$line, 2:3)
  nul <- grepl("NUL handling here is package behavior", rows$message,
               fixed = TRUE)
  expect_identical(nul, c(TRUE, FALSE))
  expect_identical(grepl("To match URLs", rows$message, fixed = TRUE), !nul)
})

test_that("the repair is not promised when another escape is dead", {
  dead <- c("/\u00e9%c3", "/\u00e9%3c", "/%7E\u00e9", "/%41\u00e9")
  live <- c("/\u00e9%C3", "/\u00e9%3C", "/%zz\u00e9", "/\u00e9%2")
  for (rule in dead) {
    message <- yandex_unicode_line("Disallow: ", rule)$message
    expect_match(message, "is not enough here", fixed = TRUE, info = rule)
    expect_no_match(message, "To match URLs", fixed = TRUE, info = rule)
  }
  for (rule in live) {
    expect_match(yandex_unicode_line("Disallow: ", rule)$message,
                 "To match URLs", fixed = TRUE, info = rule)
  }
  # The backend agrees: encoding the raw bytes alone revives only `live`.
  for (rule in c(dead, live)) {
    fixed <- gsub("\u00e9", "%C3%A9", rule, fixed = TRUE)
    expect_identical(
      yandex_unicode_decisions(fixed, fixed),
      if (rule %in% live) "disallow" else "allow", info = rule
    )
  }
})

test_that("the check agrees with the backend's own diagnostic", {
  lines <- c("Disallow: /\u043f", "Allow: /*\u4e00$", "Disallow : /\u00e9",
             "Disallow: caf\u00e9", "Disallow: /a # \u00e9",
             "Disallow: /%C3%A9", "Disalow: /\u00e9")
  body <- paste(c("User-agent: Yandex", lines, ""), collapse = "\n")
  found <- parse_inventory_v1(charToRaw(body), "yandex")$diagnostics
  expect_identical(found$line[found$code == "unmatchable_rule"], 2:4)
  expect_identical(yandex_unicode_rows(body)$line, 2:4)
})

test_that("the Yandex and Bing checks are independent, and Google has none", {
  inert <- function(rule) {
    d <- robots_validate_text(
      paste0("User-agent: Googlebot\nDisallow: ", rule, "\n")
    )$diagnostics
    d <- d[endsWith(d$code, "_inert_unicode"), , drop = FALSE]
    expect_no_match(d$message, "Google", fixed = TRUE)
    d$code
  }
  expect_identical(inert("/\u043f"), "yandex_rule_inert_unicode")
  expect_setequal(inert("/\u00e9"), c("bing_rule_inert_unicode",
                                      "yandex_rule_inert_unicode"))
})

test_that("URL validation preserves the fetched bytes and warning", {
  bytes <- yandex_unicode_body("ydx-y4-raw-non-ascii-rules")
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = bytes)
  })
  from_url <- robots_validate_url("https://example.com/page")
  d <- from_url$diagnostics
  rows <- d[d$code == "yandex_rule_inert_unicode", , drop = FALSE]
  expect_identical(rows$line, c(3L, 5L))
  expect_identical(rows$message, yandex_unicode_rows(bytes)$message)
  expect_identical(from_url$documents$encoding, "utf-8")
})
