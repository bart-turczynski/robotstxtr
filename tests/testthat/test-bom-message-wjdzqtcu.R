# ROBO-wjdzqtcu: the byte_order_mark row for a leading UTF-8 BOM. It stays one
# warning on line 1, once per file, only for the full three-byte mark. Its
# message says what the mark costs: Google's parser skips it, while Bing
# Webmaster Tools' tester, given the mark as text, read it as part of line 1
# (design/engine-disagreements.md, "A leading UTF-8 BOM"). The message says
# what that tester did, so what is lost is read from Bing's line kinds, and
# each loss it names is checked here against the package's bing backend,
# which reads the BOM as that tester did. Yandex is not named. Fixtures are
# synthetic.

wj_bom <- as.raw(c(0xef, 0xbb, 0xbf))

wj_body <- function(...) {
  c(wj_bom, charToRaw(paste0(paste(c(...), collapse = "\n"), "\n")))
}

wj_rows <- function(body, code = "byte_order_mark") {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == code, , drop = FALSE]
}

# The bing backend's decision for `ua` (bingbot by default) on `path`, with
# and without the BOM.
wj_bing <- function(..., bom = TRUE, ua = "bingbot", path = "/p") {
  body <- paste0(if (bom) "\ufeff", paste(c(...), collapse = "\n"), "\n")
  robots_evaluate_text_v1(body, paste0("https://example.com", path), ua,
                          "bing", "bing")$results$url_decision
}

# Both Bing profiles' decisions on `path`, without then with the BOM.
expect_bing_both <- function(lines, bingbot, adidxbot, path = "/p") {
  for (ua in c("bingbot", "adidxbot")) {
    expected <- if (ua == "bingbot") bingbot else adidxbot
    expect_identical(
      c(wj_bing(lines, bom = FALSE, ua = ua, path = path),
        wj_bing(lines, ua = ua, path = path)),
      expected,
      info = paste(ua, path)
    )
  }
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
wj_no_rule <- wj_lost(
  "User-agent", ", but its group holds no rule there, so no rule changes."
)
# Line 1 named `bingbot` alone, and the file has a `*` group it now falls to.
wj_falls <- ", and `bingbot` now falls to the `*` group."
wj_user_agent_falls <- wj_lost(
  "User-agent",
  paste0(": its group names no crawler and its rules apply to none", wj_falls)
)
wj_stacked_falls <- wj_lost(
  "User-agent",
  paste0(": its group names only the crawlers of the User-agent lines after ",
         "it", wj_falls)
)
wj_no_rule_falls <- wj_lost(
  "User-agent",
  ": its group holds no rule there, but `bingbot` now falls to the `*` group."
)
# Line 1 named a crawler Bing's tester does not evaluate: no claim about it.
wj_no_rule_other <- wj_lost(
  "User-agent", ", but its group holds no rule there."
)
# Line 1 named `AdIdxBot` alone: Bing gives it no `*` fallback.
wj_exact_only <- paste0(
  ", and `AdIdxBot` takes no group's rules (Bing gives it no `*` ",
  "fallback), so it is allowed everything."
)
wj_adidx_rule <- wj_lost(
  "User-agent",
  paste0(": its group names no crawler and its rules apply to none",
         wj_exact_only)
)
wj_adidx_stacked <- wj_lost(
  "User-agent",
  paste0(": its group names only the crawlers of the User-agent lines after ",
         "it", wj_exact_only)
)
wj_adidx_no_rule <- wj_lost(
  "User-agent",
  paste0(", but its group holds no rule there and Bing gives `AdIdxBot` no ",
         "`*` fallback, so it stays allowed everything and no rule changes.")
)
wj_no_rule_alone <- wj_lost(
  "User-agent",
  paste0(", but its group holds no rule there and the file has no `*` ",
         "group, so `bingbot` stays allowed everything and no rule changes.")
)
wj_cut <- " The body was cut, and lines past the cut were not read."
wj_hedged <- function(message) {
  sub(wj_advice, paste0(wj_cut, wj_advice), message, fixed = TRUE)
}
wj_none <- paste0(
  wj_lead, "; even without the mark, that tester would read no crawler ",
  "name, rule or sitemap on line 1, so nothing is lost now, but a ",
  "User-agent or Sitemap line put there would be.", wj_advice
)
wj_orphan <- function(label) {
  paste0(
    wj_lead, "; line 1 holds ", label, " line before any User-agent line, ",
    "which applies to no crawler with or without the mark ",
    "(rule_without_user_agent), so the mark loses nothing now, but a ",
    "User-agent or Sitemap line put there would be lost.", wj_advice
  )
}
wj_second <- paste0(
  wj_lead, ", where a second byte-order mark follows it; the ",
  "misplaced_byte_order_mark row says what that line loses.", wj_advice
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
  lines <- c("User-agent: *", "Disallow: /p")
  expect_bom_row(wj_body(lines), wj_user_agent)
  expect_identical(wj_bing(lines, bom = FALSE), "disallow")
  expect_identical(wj_bing(lines), "allow")
  # The group's rules are lost too when the only User-agent line names
  # bingbot itself.
  lines <- c("User-agent: bingbot", "Disallow: /p")
  expect_bom_row(wj_body(lines), wj_user_agent)
  expect_identical(wj_bing(lines, bom = FALSE), "disallow")
  expect_identical(wj_bing(lines), "allow")
})

test_that("line 1 Bing would not read as User-agent anyway loses nothing", {
  # Google reads each of these as User-agent (a typo it accepts, a missing
  # colon, an empty value); Bing reads none of them as naming a crawler,
  # with or without the mark.
  for (line1 in c("Useragent: *", "User-agent *", "User-agent:")) {
    lines <- c(line1, "Disallow: /p")
    expect_bom_row(wj_body(lines), wj_none)
    expect_identical(wj_bing(lines, bom = FALSE), "allow")
    expect_identical(wj_bing(lines), "allow")
  }
})

test_that("a BOM before a comment line says nothing is lost now", {
  expect_bom_row(wj_body("# comment", "User-agent: *", "Disallow: /p"),
                 wj_none)
})

test_that("a BOM before a Sitemap line names it", {
  expect_bom_row(wj_body("Sitemap: https://example.com/s.xml"),
                 wj_lost("Sitemap"))
  # Bing's lexer trims blanks before the colon, so `Sitemap :` is a Sitemap
  # line to it. The backend reports no sitemaps; what shows it reads the line
  # as a field is that the line ends the stacked run (rule 2a).
  expect_bom_row(wj_body("Sitemap : https://example.com/s.xml"),
                 wj_lost("Sitemap"))
  expect_identical(
    wj_bing("User-agent: bingbot", "Sitemap : https://example.com/s.xml",
            "User-agent: *", "Disallow: /p", bom = FALSE),
    "allow"
  )
})

test_that("an empty Sitemap line on line 1 loses nothing", {
  # It names no sitemap with or without the mark.
  expect_bom_row(wj_body("Sitemap:", "User-agent: *", "Disallow: /p"),
                 wj_none)
  expect_bom_row(wj_body("Sitemap:  # x"), wj_none)
})

test_that("a BOM before an Allow or Disallow line adds no loss to its row", {
  # Had the orphan line on line 1 been read into the file's later `*` group,
  # bingbot's decision on /p would change: in case 1 that group holds only
  # `Allow: /q`, so the orphan Disallow would block /p; in case 2 it holds
  # the opposite rule for /p, which the orphan Allow would override. It is
  # not read into it, with or without the mark.
  for (case in list(c("Disallow", "a Disallow", "Allow: /q", "allow"),
                    c("allow", "an Allow", "Disallow: /p", "disallow"))) {
    lines <- c(paste0(case[[1L]], ": /p"), "User-agent: *", case[[3L]])
    body <- wj_body(lines)
    expect_bom_row(body, wj_orphan(case[[2L]]))
    orphan <- wj_rows(body, "rule_without_user_agent")
    expect_identical(orphan$line, 1L)
    expect_identical(wj_bing(lines, bom = FALSE), case[[4L]])
    expect_identical(wj_bing(lines), case[[4L]])
  }
})

test_that("a comment after User-agent on line 1 leaves it naming nothing", {
  # Bing's lexer cuts the line at `#`, so the value is empty: no crawler is
  # named with or without the mark.
  lines <- c("User-agent: # x", "Disallow: /p")
  expect_bom_row(wj_body(lines), wj_none)
  expect_identical(wj_bing(lines, bom = FALSE), "allow")
  expect_identical(wj_bing(lines), "allow")
})

test_that("a crawler line 1 names alone falls to the `*` group", {
  # Its run ends before any rule, so its own group was empty: without the
  # mark bingbot is allowed /p; with it, bingbot falls to `*`. AdIdxBot,
  # named by no group, has none either way.
  for (line2 in c("Sitemap: https://example.com/s.xml", "Crawl-delay: 5",
                  "Unknown: x")) {
    lines <- c("User-agent: bingbot", line2, "User-agent: *", "Disallow: /p")
    expect_bom_row(wj_body(lines), wj_no_rule_falls)
    expect_bing_both(lines, c("allow", "disallow"), c("allow", "allow"))
  }
  # Case and padding do not matter to Bing's comparison.
  lines <- c("User-agent: BingBot", "Sitemap: https://example.com/s.xml",
             "User-agent:  *  ", "Disallow: /p")
  expect_bom_row(
    wj_body(lines), sub("`bingbot`", "`BingBot`", wj_no_rule_falls,
                        fixed = TRUE)
  )
  expect_bing_both(lines, c("allow", "disallow"), c("allow", "allow"))
  # With its group's rules lost.
  lines <- c("User-agent: bingbot", "Disallow: p", "User-agent: *",
             "Disallow: /p")
  expect_bom_row(wj_body(lines), wj_user_agent_falls)
  expect_bing_both(lines, c("allow", "disallow"), c("allow", "allow"))
  # With a later crawler keeping the group.
  lines <- c("User-agent: bingbot", "User-agent: foo", "Disallow: /q",
             "User-agent: *", "Disallow: /p")
  expect_bom_row(wj_body(lines), wj_stacked_falls)
  expect_bing_both(lines, c("allow", "disallow"), c("allow", "allow"))
})

test_that("a crawler named again, or not a token, falls nowhere new", {
  for (lines in list(
    # Another group names bingbot, so it keeps that group's rules.
    c("User-agent: bingbot", "Sitemap: https://example.com/s.xml",
      "User-agent: BINGBOT", "Allow: /p", "User-agent: *", "Disallow: /p")
  )) {
    expect_bom_row(wj_body(lines), wj_no_rule)
    expect_identical(wj_bing(lines, bom = FALSE), wj_bing(lines))
  }
  # `bingbot/2.0` names bingbot since robotstxtbing 0.2.0 (rule B2,
  # ROBO-mtjcdmjm), so losing line 1 hands bingbot the `*` group, as for
  # `bingbot` itself; adidxbot compares its token whole.
  lines <- c("User-agent: bingbot/2.0", "Sitemap: https://example.com/s.xml",
             "User-agent: *", "Disallow: /p")
  expect_bom_row(wj_body(lines), wj_no_rule_falls)
  expect_bing_both(lines, c("allow", "disallow"), c("allow", "allow"))
  # With no `*` group, bingbot is allowed everything either way; `* x` is
  # not `*` to Bing.
  for (star in c("User-agent: foo", "User-agent: * x")) {
    lines <- c("User-agent: bingbot", "Sitemap: https://example.com/s.xml",
               star, "Disallow: /p")
    expect_bom_row(wj_body(lines), wj_no_rule_alone)
    expect_identical(wj_bing(lines, bom = FALSE), "allow")
    expect_identical(wj_bing(lines), "allow")
  }
})

test_that("AdIdxBot, given no `*` fallback, takes no group's rules", {
  # Bing's AdIdxBot profile is exact_only (bing_supported_profiles_v1()), so
  # a lost group of its own leaves it no group at all: allowed everything.
  # Its own group's rules on /q are the change; `*`'s rule on /p never
  # reached it. bingbot, named by no group, takes `*` either way.
  sitemap <- "Sitemap: https://example.com/s.xml"
  for (lines in list(
    c("User-agent: AdIdxBot", "Crawl-delay: 5", "User-agent: *",
      "Disallow: /p"),
    # With no `*` group at all.
    c("User-agent: AdIdxBot", sitemap, "User-agent: foo", "Disallow: /p")
  )) {
    expect_bom_row(wj_body(lines), wj_adidx_no_rule)
    star <- if (any(lines == "User-agent: *")) "disallow" else "allow"
    expect_bing_both(lines, c(star, star), c("allow", "allow"))
    expect_bing_both(lines, c("allow", "allow"), c("allow", "allow"),
                     path = "/q")
  }
  lines <- c("User-agent: AdIdxBot", "Disallow: /q", "User-agent: *",
             "Disallow: /p")
  expect_bom_row(wj_body(lines), wj_adidx_rule)
  expect_bing_both(lines, c("disallow", "disallow"), c("allow", "allow"))
  expect_bing_both(lines, c("allow", "allow"), c("disallow", "allow"),
                   path = "/q")
  lines <- c("User-agent: AdIdxBot", "User-agent: foo", "Disallow: /q",
             "User-agent: *", "Disallow: /p")
  expect_bom_row(wj_body(lines), wj_adidx_stacked)
  expect_bing_both(lines, c("disallow", "disallow"), c("allow", "allow"))
  expect_bing_both(lines, c("allow", "allow"), c("disallow", "allow"),
                   path = "/q")
})

test_that("a crawler Bing's tester does not evaluate gets no claim", {
  # Googlebot is a product token, `bot2` one with a digit; neither is a Bing
  # profile, so the row says nothing about it falling or its rules changing.
  # Neither Bing profile's decision moves with the mark.
  sitemap <- "Sitemap: https://example.com/s.xml"
  for (name in c("Googlebot", "bot2")) {
    lines <- c(paste("User-agent:", name), sitemap, "User-agent: *",
               "Disallow: /p")
    expect_bom_row(wj_body(lines), wj_no_rule_other)
    expect_bing_both(lines, c("disallow", "disallow"), c("allow", "allow"))
    lines <- c(paste("User-agent:", name), "Disallow: /q", "User-agent: *",
               "Disallow: /p")
    expect_bom_row(wj_body(lines), wj_user_agent)
    expect_bing_both(lines, c("disallow", "disallow"), c("allow", "allow"))
    expect_bing_both(lines, c("allow", "allow"), c("allow", "allow"),
                     path = "/q")
  }
})

test_that("a BOM before an unknown or blank line says nothing is lost now", {
  expect_bom_row(wj_body("Crawl-delay: 5", "User-agent: *", "Disallow: /p"),
                 wj_none)
  expect_bom_row(wj_body("", "User-agent: *", "Disallow: /p"), wj_none)
})

test_that("a later User-agent line Bing reads keeps the group named", {
  for (lines in list(
    c("User-agent: *", "User-agent: bingbot", "Disallow: /p"),
    # Blank, comment and malformed lines do not end the stack for Bing.
    c("User-agent: *", "# c", "", "User-agent: bingbot", "Disallow: /p"),
    c("User-agent: *", "Crawl-delay 5", "User-agent: bingbot", "Disallow: /p")
  )) {
    expect_bom_row(wj_body(lines), wj_stacked)
    expect_identical(wj_bing(lines), "disallow")
  }
  # A colon-less line led by a word that names no field ends the stack for
  # Bing since robotstxtbing 0.2.0 (rule 2a): line 1's group holds no rule.
  lines <- c("User-agent: *", "no colon here", "User-agent: bingbot",
             "Disallow: /p")
  expect_bom_row(wj_body(lines), wj_no_rule)
  expect_identical(wj_bing(lines), "disallow")
})

test_that("a later line only Google reads as User-agent names nothing", {
  # Bing reads a typo or a space as an unknown field and a missing colon as
  # malformed: no User-agent line follows, so the rules apply to none.
  for (line2 in c("Useragent: bingbot", "User agent: bingbot",
                  "User-agent bingbot", "User-agent:")) {
    lines <- c("User-agent: *", line2, "Disallow: /p")
    expect_bom_row(wj_body(lines), wj_user_agent)
    expect_identical(wj_bing(lines, bom = FALSE), "disallow")
    expect_identical(wj_bing(lines), "allow")
  }
  # A rule after line 1 is what Bing reads next: no later name.
  expect_bom_row(
    wj_body("User-agent: *", "Disallow: /p", "User-agent: bingbot"),
    wj_user_agent
  )
})

test_that("a run Bing ends before any rule loses no rule with line 1", {
  # Sitemap and Crawl-delay end the stacked run for Bing (rule 2a), so the
  # group line 1 starts holds no rule; the next User-agent starts its own.
  for (line2 in c("Sitemap: https://example.com/s.xml", "Crawl-delay: 5")) {
    lines <- c("User-agent: *", line2, "User-agent: bingbot", "Disallow: /p")
    expect_bom_row(wj_body(lines), wj_no_rule)
    expect_identical(wj_bing(lines, bom = FALSE), "disallow")
    expect_identical(wj_bing(lines), "disallow")
  }
  expect_bom_row(wj_body("User-agent: *"), wj_no_rule)
  # A rule after the end line, before any User-agent line, is still the
  # group's, and is lost with it.
  lines <- c("User-agent: *", "Sitemap: https://example.com/s.xml",
             "Disallow: /p")
  expect_bom_row(wj_body(lines), wj_user_agent)
  expect_identical(wj_bing(lines, bom = FALSE), "disallow")
  expect_identical(wj_bing(lines), "allow")
})

test_that("a doubled BOM defers to the misplaced row beside it", {
  body <- c(wj_bom, wj_body("User-agent: *", "Disallow: /p"))
  expect_bom_row(body, wj_second)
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

test_that("a cut body hedges what the lines read do not hold", {
  # Each cut falls inside line 3 (inside line 5 in the last case), so the
  # rule or the `*` group past it is not read.
  wj_cut_row <- function(lines, max_bytes) {
    body <- wj_body(lines)
    local_fake_ssrfr(function(req) fake_response(200L, url = req$url,
                                                 body = body))
    d <- robots_validate_url("http://example.com/page",
                             max_bytes = max_bytes)$diagnostics
    expect_true("body_truncated" %in% d$code)
    d$message[d$code == "byte_order_mark"]
  }
  sitemap <- "Sitemap: https://example.com/s.xml"
  expect_identical(
    wj_cut_row(c("User-agent: *", sitemap, "Disallow: /p",
                 "User-agent: bingbot"), 58L),
    wj_hedged(wj_no_rule)
  )
  lines <- c("User-agent: bingbot", sitemap, "User-agent: *", "Disallow: /p")
  expect_identical(wj_cut_row(lines, 62L), wj_hedged(wj_no_rule_alone))
  # Read to line 4, the same file names the `*` group bingbot falls to;
  # a later line naming bingbot could still lie past the cut.
  expect_identical(wj_cut_row(c(lines, "Allow: /q"), 90L),
                   wj_hedged(wj_no_rule_falls))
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
  # Bing reads `DisallowAITraining` as an unknown field, not a rule: the
  # group line 1 starts holds no rule there, while Google applies the
  # prefix as `Disallow: /`.
  expect_identical(d$message[d$code == "byte_order_mark"], wj_no_rule)
  prefix <- d$message[d$code == "accepted_directive_prefix"]
  expect_length(prefix, 1L)
  expect_match(prefix, "to the crawlers of its group: `*`.", fixed = TRUE)
})

test_that("the message is ASCII", {
  for (message in c(wj_user_agent, wj_stacked, wj_no_rule, wj_none,
                     wj_orphan("a Disallow"), wj_second,
                     wj_lost("Sitemap"), wj_user_agent_falls,
                     wj_stacked_falls, wj_no_rule_falls, wj_no_rule_alone,
                     wj_no_rule_other, wj_adidx_rule, wj_adidx_stacked,
                     wj_adidx_no_rule, wj_hedged(wj_no_rule))) {
    expect_true(all(charToRaw(message) < as.raw(0x80)))
  }
})
