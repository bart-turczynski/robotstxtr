# ROBO-wjdzqtcu: the byte_order_mark row for a leading UTF-8 BOM. It stays one
# warning on line 1, once per file, only for the full three-byte mark. Its
# message says what the mark costs: Google's parser skips it, while Bing
# Webmaster Tools' tester, given the mark as text, read it as part of line 1
# (design/engine-disagreements.md, "A leading UTF-8 BOM"), so what is lost
# depends on what line 1 holds as Google reads it. Yandex is not named.
# Fixtures are synthetic.

wj_bom <- as.raw(c(0xef, 0xbb, 0xbf))

wj_body <- function(...) {
  c(wj_bom, charToRaw(paste0(paste(c(...), collapse = "\n"), "\n")))
}

wj_rows <- function(body, code = "byte_order_mark") {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == code, , drop = FALSE]
}

wj_lead <- paste0(
  "A UTF-8 byte-order mark starts the file. Google's parser skips it, but ",
  "Bing Webmaster Tools' tester, given the mark as text, read it as part of ",
  "line 1"
)
wj_advice <- " Save the file as UTF-8 without a byte-order mark."

wj_lost <- function(label, tail = ".") {
  paste0(wj_lead, ", so for that tester the ", label, " line is lost", tail,
         wj_advice)
}

wj_user_agent <- wj_lost(
  "User-agent", ": its group names no crawler and its rules apply to none."
)
wj_stacked <- wj_lost(
  "User-agent",
  ": its group names only the crawlers of the User-agent lines after it."
)
wj_none <- paste0(
  wj_lead, "; line 1 holds no User-agent, Allow, Disallow or Sitemap line, ",
  "so nothing is lost now, but one put there would be.", wj_advice
)

expect_bom_row <- function(body, message) {
  rows <- wj_rows(body)
  expect_identical(nrow(rows), 1L)
  expect_identical(rows$line, 1L)
  expect_identical(rows$severity, "warning")
  expect_identical(rows$directive, NA_character_)
  expect_identical(rows$message, message)
}

test_that("a BOM before a User-agent line says the tester lost its group", {
  expect_bom_row(wj_body("User-agent: *", "Disallow: /private"),
                 wj_user_agent)
  # Google's reading of a key decides the case: a typo it accepts counts.
  expect_bom_row(wj_body("Useragent: *", "Disallow: /private"),
                 wj_user_agent)
})

test_that("a BOM before a comment line says nothing is lost now", {
  expect_bom_row(wj_body("# comment", "User-agent: *", "Disallow: /p"),
                 wj_none)
})

test_that("a BOM before a Sitemap line names it", {
  expect_bom_row(wj_body("Sitemap: https://example.com/s.xml"),
                 wj_lost("Sitemap"))
})

test_that("a BOM before an Allow or Disallow line names it", {
  expect_bom_row(wj_body("Disallow: /p", "User-agent: *"),
                 wj_lost("Disallow"))
  expect_bom_row(wj_body("Allow: /p", "User-agent: *"), wj_lost("Allow"))
})

test_that("a BOM before an unknown or blank line says nothing is lost now", {
  expect_bom_row(wj_body("Crawl-delay: 5", "User-agent: *", "Disallow: /p"),
                 wj_none)
  expect_bom_row(wj_body("", "User-agent: *", "Disallow: /p"), wj_none)
})

test_that("a BOM before stacked User-agent lines keeps the later names", {
  expect_bom_row(
    wj_body("User-agent: *", "User-agent: bingbot", "Disallow: /p"),
    wj_stacked
  )
  # A comment or blank line between them does not end the stack for Google.
  expect_bom_row(
    wj_body("User-agent: *", "# c", "", "User-agent: bingbot", "Disallow: /p"),
    wj_stacked
  )
  # A rule after line 1 is what Google reads next: no later name.
  expect_bom_row(
    wj_body("User-agent: *", "Disallow: /p", "User-agent: bingbot"),
    wj_user_agent
  )
})

test_that("a doubled BOM keeps one row and its misplaced row beside it", {
  body <- c(wj_bom, wj_body("User-agent: *", "Disallow: /p"))
  # Google reads line 1 as the misplaced row's hidden key, not as User-agent.
  expect_bom_row(body, wj_none)
  misplaced <- wj_rows(body, "misplaced_byte_order_mark")
  expect_identical(nrow(misplaced), 1L)
  expect_identical(misplaced$line, 1L)
  expect_identical(misplaced$directive, "user-agent")
  expect_true(startsWith(
    misplaced$message,
    "A UTF-8 byte-order mark starts this line; the Google-compatible parser "
  ))
})

test_that("a BOM-only body gets the row beside no_rules", {
  d <- robots_validate_text(wj_bom)$diagnostics
  expect_identical(d$code, c("byte_order_mark", "no_rules"))
  expect_bom_row(wj_bom, wj_none)
})

test_that("a BOM before invalid UTF-8 or a NUL on line 1 keeps the row", {
  invalid <- c(wj_bom, charToRaw("User-agent: *"), as.raw(0xff),
               charToRaw("\nDisallow: /p\n"))
  expect_bom_row(invalid, wj_user_agent)
  nul <- c(wj_bom, charToRaw("User-agent: *"), as.raw(0),
           charToRaw("x\nDisallow: /p\n"))
  expect_bom_row(nul, wj_user_agent)
})

test_that("character input with U+FEFF first gets the same row", {
  expect_bom_row(paste0("﻿", "User-agent: *\nDisallow: /p\n"),
                 wj_user_agent)
})

test_that("no full BOM, no row", {
  expect_identical(
    nrow(wj_rows(charToRaw("User-agent: *\nDisallow: /p\n"))), 0L
  )
  partial <- c(as.raw(c(0xef, 0xbb)), charToRaw("User-agent: *\n"))
  expect_identical(nrow(wj_rows(partial)), 0L)
})

test_that("a body cut at max_bytes keeps the row of its leading BOM", {
  body <- c(wj_bom, charToRaw(paste0("User-agent: *\n",
                                     strrep("Disallow: /x\n", 20L))))
  local_fake_ssrfr(function(req) fake_response(200L, url = req$url,
                                               body = body))
  d <- robots_validate_url("http://example.com/page",
                           max_bytes = 60L)$diagnostics
  rows <- d[d$code == "byte_order_mark", , drop = FALSE]
  expect_identical(nrow(rows), 1L)
  expect_identical(rows$message, wj_user_agent)
  expect_true("body_truncated" %in% d$code)
})

test_that("Google skips the BOM and the bing backend keeps it", {
  # The bing backend agrees with the tester here: `*` names no crawler, so
  # the Disallow does not reach bingbot.
  body <- paste0("﻿", "User-agent: *\nDisallow: /private\n")
  url <- "https://example.com/private"
  google <- robots_evaluate_text_v1(body, url, "bingbot", "google",
                                    "google")$results
  expect_identical(google$url_decision, "disallow")
  bing <- robots_evaluate_text_v1(body, url, "bingbot", "bing",
                                  "bing")$results
  expect_identical(bing$url_decision, "allow")
})

test_that("the BOM row and a Google-only prefix sentence sit side by side", {
  d <- robots_validate_text(
    wj_body("User-agent: *", "DisallowAITraining: /")
  )$diagnostics
  expect_identical(d$message[d$code == "byte_order_mark"], wj_user_agent)
  prefix <- d$message[d$code == "accepted_directive_prefix"]
  expect_length(prefix, 1L)
  expect_match(prefix, "to the crawlers of its group: `*`.", fixed = TRUE)
})

test_that("the message is ASCII", {
  for (message in c(wj_user_agent, wj_stacked, wj_none)) {
    expect_true(all(charToRaw(message) < as.raw(0x80)))
  }
})
