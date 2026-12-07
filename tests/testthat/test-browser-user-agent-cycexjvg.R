# ROBO-cycexjvg: a browser-style User-agent value, such as
# `Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)`,
# where a product token belongs. Google's matcher reads only the leading
# token (`Mozilla`), so the crawler the author meant misses the group. The
# user_agent_cut row (one per line, a "browser" case of
# user_agent_cut_decide()) says the value looks like a browser-style
# header, names a listed crawler token it holds as the one likely meant and
# the line to write instead. A Google token whose crawler the group does not
# reach is a warning; everything else stays info. Matching is unchanged.

bua_text <- function(...) {
  robots_validate_text(paste0(paste(c(...), collapse = "\n"), "\n"))
}

bua_rows <- function(...) {
  d <- bua_text(...)$diagnostics
  d[d$code == "user_agent_cut", , drop = FALSE]
}

bua_read_as <- function(token) {
  sprintf(paste0(
    "User-agent value is read as '%s' by Google's matcher, which stops at ",
    "the first character outside letters, '_' and '-'. There the full ",
    "written value does not match this record, and a crawler whose token ",
    "is '%s' matches it instead."
  ), token, token)
}

bua_no_star <- paste0("Unless another group names it, a crawler going by the ",
                      "full value gets no rules from Google's matcher: the ",
                      "file has no `User-agent: *` group.")
bua_star <- paste0("Unless another group names it, a crawler going by the ",
                   "full value gets the `User-agent: *` group from Google's ",
                   "matcher.")
bua_kept <- paste0("Unless another group names it, a crawler going by the ",
                   "full value still gets this group from Google's matcher, ",
                   "since the group also names `User-agent: *`. Google's ",
                   "crawlers that ignore `*` (AdsBot-Google, ",
                   "AdsBot-Google-Mobile, Mediapartners-Google and ",
                   "APIs-Google) do not get it through its `User-agent: *` ",
                   "line.")

bua_unknown <- paste0("Only Google's parser shortens the value, and Google's ",
                      "crawlers do not go by it, so nothing changes for ",
                      "them; how the named crawler's own parser reads it is ",
                      "unknown.")
# Follows bua_unknown on the file's only such row (ROBO-frmysrfv).
bua_rfc <- paste0("RFC 9309's product token holds only letters, '_' and '-' ",
                  "(section 2.2.1), so a reader that holds to it ignores this ",
                  "line, as the package's `rfc9309` reader does.")

bua_names <- function(token) {
  sprintf(paste0("'%s' is the Google crawler token the value names, so ",
                 "nothing changes for that crawler."), token)
}

bua_base <- paste0("The value looks like a browser-style User-Agent header, ",
                   "not a product token.")
# A value led by any other token than `Mozilla` (rule (b)).
bua_full <- paste0("The value looks like a full User-Agent header (a ",
                   "product, a version and a comment), not a product token.")

# A browser value naming no listed token keeps the plain row's effect
# sentence (`effect`, FALSE where the value holds a Google token's name) and
# adds the header sentence.
bua_none <- function(token = "Mozilla", base = bua_base, effect = TRUE) {
  paste(c(bua_read_as(token), bua_no_star,
          if (effect) c(bua_unknown, bua_rfc), base),
        collapse = " ")
}

# The browser sentence for a Google token whose crawler misses the group.
bua_missed <- function(token, goes, base = bua_base) {
  sprintf(paste0(
    "%s It names `%s`, likely the crawler token meant: write ",
    "`User-agent: %s` alone. Google's %s does not get this group through ",
    "this line; %s"
  ), base, token, token, token, goes)
}

# The weaker sentence where another line of the group reaches it.
bua_weak <- function(token) {
  sprintf(paste0(
    "%s It names `%s`, probably the crawler token meant: write ",
    "`User-agent: %s` alone. Google does not read this line so, though ",
    "another line of the group still reaches %s."
  ), bua_base, token, token, token)
}

bua_other <- function(token, engine, base = bua_base) {
  how <- if (engine == "Yandex" && token %in% c("Yandex", "YandexBot")) {
    paste0("Yandex matcher selects a group only when its value is a prefix ",
           "of `YandexBot/3.0`, which this value is not")
  } else {
    paste(engine, "matcher compares the whole value")
  }
  sprintf(paste0(
    "%s It names `%s`, likely the crawler token meant: write ",
    "`User-agent: %s` alone. The package's %s, so there `%s` does not get ",
    "this group through this line."
  ), base, token, token, how, token)
}

# The package's Yandex decision on /x for `token`.
bua_yandex <- function(token, ...) {
  body <- paste0(paste(c(...), collapse = "\n"), "\n")
  robots_evaluate_text_v1(body, "https://example.com/x", token, "yandex",
                          "yandex")$results$url_decision
}

bua_google_ua <- paste0("Mozilla/5.0 (compatible; Googlebot/2.1; ",
                        "+http://www.google.com/bot.html)")
bua_webkit_ua <- paste0("Mozilla/5.0 (Windows NT 10.0; Win64; x64) ",
                        "AppleWebKit/537.36")

bua_one <- function(value, ...) {
  rows <- bua_rows(paste0("User-agent: ", value), "Disallow: /x", ...)
  expect_identical(nrow(rows), 1L, label = value)
  rows
}

# Google's decision on /x for `token`, the matcher the rows describe.
bua_google <- function(token, ...) {
  body <- paste0(paste(c(...), collapse = "\n"), "\n")
  robots_evaluate_text_v1(body, "https://example.com/x", token, "google",
                          "google")$results$url_decision
}

test_that("a Mozilla value naming Googlebot is one warning naming it", {
  rows <- bua_one(bua_google_ua)
  expect_identical(rows$severity, "warning")
  expect_identical(rows$message, paste(
    bua_read_as("Mozilla"), bua_no_star,
    bua_missed("Googlebot", "it gets no rules.")
  ))
  # The plain cut sentence is not added as well.
  expect_false(grepl("nothing changes", rows$message, fixed = TRUE))
})

test_that("with a `*` group Googlebot gets that group, still a warning", {
  rows <- bua_one(bua_google_ua, "", "User-agent: *", "Disallow: /")
  expect_identical(rows$severity, "warning")
  expect_identical(rows$message, paste(
    bua_read_as("Mozilla"), bua_star,
    bua_missed("Googlebot", "it gets the `User-agent: *` group.")
  ))
  expect_identical(
    bua_google("Googlebot", paste0("User-agent: ", bua_google_ua),
               "Disallow: /x", "", "User-agent: *", "Allow: /"),
    "allow"
  )
})

test_that("a Mozilla value naming no crawler is info with no suggestion", {
  rows <- bua_one(bua_webkit_ua)
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, bua_none())
  expect_false(grepl("likely|probably", rows$message))
})

test_that("a Mozilla version with no comment is a browser value too", {
  rows <- bua_one("Mozilla/5.0")
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, bua_none())
  rows <- bua_one("Mozilla/5.0 Googlebot/2.1")
  expect_identical(rows$severity, "warning")
  expect_true(endsWith(rows$message,
                       bua_missed("Googlebot", "it gets no rules.")))
})

test_that("Googlebot/2.1 and its comment form keep their rows", {
  # The comment form is no browser value: the token read is listed.
  for (value in c("Googlebot/2.1",
                  "Googlebot/2.1 (+http://www.google.com/bot.html)")) {
    rows <- bua_one(value)
    expect_identical(rows$severity, "info", label = value)
    expect_identical(rows$message,
                     paste(bua_read_as("Googlebot"), bua_no_star,
                           bua_names("Googlebot")),
                     label = value)
  }
})

test_that("Foo Bot, Foo/1.0 and Mozilla with no version keep their rows", {
  for (value in c("Foo Bot", "Foo/1.0", "Mozilla/", "Mozilla/x")) {
    rows <- bua_one(value)
    token <- sub("[^A-Za-z].*$", "", value)
    expect_identical(rows$severity, "info", label = value)
    expect_identical(rows$message,
                     paste(bua_read_as(token), bua_no_star, bua_unknown,
                           bua_rfc),
                     label = value)
  }
})

test_that("a comment form naming bingbot is info naming the Bing matcher", {
  # Info, not warning: raising a cut row on a non-Google crawler's own
  # parser is the owner's call (design/ai-reader-validation-rules.md, R4
  # framing).
  rows <- bua_one("Foo/1.0 (compatible; bingbot/2.0)")
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, paste(
    bua_read_as("Foo"), bua_no_star, bua_other("bingbot", "Bing", bua_full)
  ))
})

test_that("a Mozilla value naming Yandex is info naming the Yandex matcher", {
  rows <- bua_one("Mozilla/5.0 (compatible; Yandex/3.0)")
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, paste(
    bua_read_as("Mozilla"), bua_no_star, bua_other("Yandex", "Yandex")
  ))
  # YandexBot is a Yandex selector since robotstxtyandex 0.3.0, and the value
  # is no prefix of `YandexBot/3.0`, so Yandex ignores the group.
  value <- "Mozilla/5.0 (compatible; YandexBot/3.0)"
  rows <- bua_one(value)
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, paste(
    bua_read_as("Mozilla"), bua_no_star, bua_other("YandexBot", "Yandex")
  ))
  for (token in c("YandexBot", "Yandex")) {
    expect_identical(bua_yandex(token, paste0("User-agent: ", value),
                                "Disallow: /x"),
                     "allow", label = token)
    expect_identical(bua_yandex(token, "User-agent: YandexBot",
                                "Disallow: /x"),
                     "disallow", label = token)
  }
  # YandexAdditionalBot is matched whole.
  rows <- bua_one("Mozilla/5.0 (compatible; YandexAdditionalBot/3.0)")
  expect_identical(rows$message, paste(
    bua_read_as("Mozilla"), bua_no_star,
    bua_other("YandexAdditionalBot", "Yandex")
  ))
})

test_that("a Googlebot line in the same group makes the row info", {
  rows <- bua_rows(paste0("User-agent: ", bua_google_ua),
                   "User-agent: Googlebot", "Disallow: /x")
  expect_identical(nrow(rows), 1L)
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, paste(
    bua_read_as("Mozilla"), bua_no_star, bua_weak("Googlebot")
  ))
  expect_identical(
    bua_google("Googlebot", paste0("User-agent: ", bua_google_ua),
               "User-agent: Googlebot", "Disallow: /x"),
    "disallow"
  )
})

test_that("a `*` line in the same group makes the row info", {
  rows <- bua_rows(paste0("User-agent: ", bua_google_ua), "User-agent: *",
                   "Disallow: /x")
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, paste(
    bua_read_as("Mozilla"), bua_kept, bua_weak("Googlebot")
  ))
})

test_that("a group of its own for Googlebot keeps the warning, naming it", {
  rows <- bua_rows(paste0("User-agent: ", bua_google_ua), "User-agent: *",
                   "Disallow: /x", "", "User-agent: Googlebot", "Allow: /")
  expect_identical(nrow(rows), 1L)
  expect_identical(rows$severity, "warning")
  expect_identical(rows$message, paste(
    bua_read_as("Mozilla"), bua_kept,
    bua_missed("Googlebot", "it gets the group that names `Googlebot`.")
  ))
  expect_identical(
    bua_google("Googlebot", paste0("User-agent: ", bua_google_ua),
               "User-agent: *", "Disallow: /x", "", "User-agent: Googlebot",
               "Allow: /"),
    "allow"
  )
})

test_that("a child token goes to the group naming its parent", {
  rows <- bua_rows("User-agent: Mozilla/5.0 (compatible; Googlebot-Image/1.0)",
                   "Disallow: /x", "", "User-agent: Googlebot", "Allow: /")
  expect_identical(rows$severity, "warning")
  expect_identical(rows$message, paste(
    bua_read_as("Mozilla"), bua_no_star,
    bua_missed("Googlebot-Image",
               "it gets the group that names its parent token `Googlebot`.")
  ))
})

test_that("a crawler that ignores `*` gets no rules beside a `*` line", {
  rows <- bua_rows("User-agent: Mozilla/5.0 (compatible; AdsBot-Google)",
                   "User-agent: *", "Disallow: /x")
  expect_identical(rows$severity, "warning")
  expect_true(endsWith(rows$message,
                       bua_missed("AdsBot-Google", "it gets no rules.")))
})

test_that("a comment form led by an unlisted token names Googlebot", {
  rows <- bua_one("Foo/1.0 (compatible; Googlebot/2.1)")
  expect_identical(rows$severity, "warning")
  expect_true(endsWith(rows$message,
                       bua_missed("Googlebot", "it gets no rules.", bua_full)))
})

test_that("only a whole run names a token", {
  # Each holds a Google token's name, so the effect sentence is left out.
  for (value in c("Mozilla/5.0 (compatible; NotGooglebotX/1.0)",
                  "Mozilla/5.0 (compatible; Googlebot2)",
                  "Mozilla/5.0 (compatible; Googlebot-Imagex/1.0)")) {
    rows <- bua_one(value)
    expect_identical(rows$severity, "info", label = value)
    expect_identical(rows$message, bua_none(effect = FALSE), label = value)
  }
  rows <- bua_one("Mozilla/5.0 (+http://www.google.com/bot.html)")
  expect_identical(rows$message, bua_none())
  # A listed child token is named whole, not as its parent.
  rows <- bua_one("Mozilla/5.0 (compatible; Googlebot-Image/1.0)")
  expect_true(grepl("It names `Googlebot-Image`", rows$message, fixed = TRUE))
})

test_that("the first listed token in the value is the one named", {
  rows <- bua_one("Mozilla/5.0 (compatible; bingbot/2.0; Googlebot)")
  expect_identical(rows$severity, "info")
  expect_true(endsWith(rows$message, bua_other("bingbot", "Bing")))
})

bua_upper <- function() {
  rows <- bua_one("MOZILLA/5.0 (COMPATIBLE; GOOGLEBOT/2.1)")
  expect_identical(rows$severity, "warning")
  expect_identical(rows$message, paste(
    bua_read_as("MOZILLA"), bua_no_star,
    bua_missed("Googlebot", "it gets no rules.")
  ))
}

test_that("an upper-case value folds in ASCII, named as documented", {
  bua_upper()
})

test_that("an upper-case value folds the same under tr_TR", {
  # ascii_lower(), not tolower(): under tr_TR `I` would not fold to `i`.
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  set <- suppressWarnings(Sys.setlocale("LC_CTYPE", "tr_TR.UTF-8"))
  skip_if_not(identical(set, "tr_TR.UTF-8"), "tr_TR.UTF-8 is not available")
  bua_upper()
})

test_that("invalid UTF-8 and Latin-1 bytes only split runs", {
  value <- "Mozilla/5.0 (\xff; Googlebot/2.1)"
  rows <- bua_rows(paste0("User-agent: ", value), "Disallow: /x")
  expect_identical(nrow(rows), 1L)
  expect_identical(rows$severity, "warning")
  expect_true(grepl("It names `Googlebot`", rows$message, fixed = TRUE))
  rows <- bua_rows("User-agent: Mozilla/5.0 (\xe9Googlebot\xe9)",
                   "Disallow: /x")
  expect_identical(nrow(rows), 1L)
  expect_true(grepl("It names `Googlebot`", rows$message, fixed = TRUE))
  rows <- bua_rows("User-agent: Mozilla/5.0 (Google\xe9bot)", "Disallow: /x")
  expect_identical(nrow(rows), 1L)
  expect_false(grepl("It names", rows$message, fixed = TRUE))
})

test_that("a NUL ends a browser value before the token it names", {
  # The parser ends the line at the NUL, so `Googlebot` is never read.
  body <- as.raw(c(charToRaw("User-agent: Mozilla/5.0 (compatible;"), 0x00,
                   charToRaw(" Googlebot/2.1)\nDisallow: /x\n")))
  d <- robots_validate_text(body)$diagnostics
  expect_true("nul_byte" %in% d$code)
  rows <- d[d$code == "user_agent_cut", , drop = FALSE]
  expect_identical(nrow(rows), 1L)
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, bua_none())
})

test_that("an empty value gets empty_user_agent and no cut row", {
  codes <- bua_text("User-agent:", "Disallow: /x")$diagnostics$code
  expect_true("empty_user_agent" %in% codes)
  expect_false("user_agent_cut" %in% codes)
})

test_that("a no-break space before Mozilla is no browser value", {
  # Google reads no token from it; the look-alike suffix stays.
  rows <- bua_one(paste0(intToUtf8(0xA0L),
                         "Mozilla/5.0 (compatible; Googlebot/2.1)"))
  expect_false(grepl("browser-style", rows$message, fixed = TRUE))
  expect_true(grepl("U+00A0", rows$message, fixed = TRUE))
  expect_true(endsWith(rows$message,
                       "Bing and Yandex may read this value differently."))
})

test_that("a long browser value names a token only within the buffer", {
  # About 16,000 bytes: under the parser's line buffer, read whole.
  value <- paste0("Mozilla/5.0 (", strrep("x; ", 5000L), "Googlebot/2.1)")
  rows <- bua_one(value)
  expect_identical(rows$severity, "warning")
  expect_true(grepl("It names `Googlebot`", rows$message, fixed = TRUE))
  # About 100 KB: the parser truncates the line (line_too_long) before
  # `Googlebot`, so the row names no token.
  value <- paste0("Mozilla/5.0 (", strrep("x; ", 33000L), "Googlebot/2.1)")
  d <- bua_text(paste0("User-agent: ", value), "Disallow: /x")$diagnostics
  expect_true("line_too_long" %in% d$code)
  rows <- d[d$code == "user_agent_cut", , drop = FALSE]
  expect_identical(nrow(rows), 1L)
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, bua_none())
})

bua_best <- function(expr_fn) {
  min(vapply(1:5, function(i) system.time(expr_fn())[["elapsed"]], 0))
}

test_that("the browser facts stay linear in value length and line count", {
  skip_on_cran()
  skip_timing_tier()
  long <- function(n) paste0("Mozilla/5.0 (", strrep("x; ", n), "Googlebot)")
  small <- bua_best(function() user_agent_cut_facts(long(8000L)))
  large <- bua_best(function() user_agent_cut_facts(long(32000L)))
  expect_lt(large, 8 * max(small, 0.05))
  many <- function(n) rep(bua_google_ua, n)
  small <- bua_best(function() user_agent_cut_facts(many(500L)))
  large <- bua_best(function() user_agent_cut_facts(many(2000L)))
  expect_lt(large, 8 * max(small, 0.05))
})

# Review round 1 (ROBO-cycexjvg).

# Over Google's 512,000 bytes another group naming the token may lie past
# what Google reads, so the row states no place the crawler ends up.
bua_pad <- paste(rep(paste0("# ", strrep("p", 200)), 3000L), collapse = "\n")
bua_unstated <- function(token) {
  sprintf(paste0(" The file runs past Google's 512,000-byte window, so ",
                 "where %s ends up is not stated."), token)
}
bua_over <- function(...) {
  c(..., bua_pad)
}

test_that("over the window a Googlebot group first keeps the warning", {
  lines <- bua_over("User-agent: Googlebot", "Allow: /", "",
                    paste0("User-agent: ", bua_google_ua), "Disallow: /x", "",
                    "User-agent: *", "Disallow: /")
  rows <- do.call(bua_rows, as.list(lines))
  expect_identical(nrow(rows), 1L)
  expect_identical(rows$severity, "warning")
  expect_identical(rows$message, paste0(
    paste(bua_read_as("Mozilla"), bua_star, bua_base),
    " It names `Googlebot`, likely the crawler token meant: write ",
    "`User-agent: Googlebot` alone. Google's Googlebot does not get this ",
    "group through this line.", bua_unstated("Googlebot")
  ))
  expect_false(grepl("it gets", rows$message, fixed = TRUE))
  # Google gives Googlebot its own group, not the `*` group.
  expect_identical(do.call(bua_google, as.list(c("Googlebot", lines))),
                   "allow")
})

test_that("over the window a `*` line in the group does not make it info", {
  lines <- bua_over("User-agent: Googlebot", "Allow: /", "",
                    paste0("User-agent: ", bua_google_ua), "User-agent: *",
                    "Disallow: /x")
  rows <- do.call(bua_rows, as.list(lines))
  expect_identical(rows$severity, "warning")
  expect_true(endsWith(rows$message, paste0(
    "Google's Googlebot does not get this group through this line.",
    bua_unstated("Googlebot")
  )))
  expect_false(grepl("still reaches", rows$message, fixed = TRUE))
  expect_identical(do.call(bua_google, as.list(c("Googlebot", lines))),
                   "allow")
})

test_that("over the window a Googlebot line in the group keeps it info", {
  lines <- bua_over(paste0("User-agent: ", bua_google_ua),
                    "User-agent: Googlebot", "Disallow: /x")
  rows <- do.call(bua_rows, as.list(lines))
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, paste0(
    paste(bua_read_as("Mozilla"), bua_no_star, bua_base),
    " It names `Googlebot`, probably the crawler token meant: write ",
    "`User-agent: Googlebot` alone. Google does not read this line so.",
    bua_unstated("Googlebot")
  ))
  expect_identical(do.call(bua_google, as.list(c("Googlebot", lines))),
                   "disallow")
})

test_that("a token with an empty version keeps today's plain row", {
  # Rule (b) needs a version: `Foo/` then a blank is no header. The value
  # holds `Googlebot`, so the effect sentence is left out, as before.
  rows <- bua_one("Foo/ (compatible; Googlebot)")
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, paste(bua_read_as("Foo"), bua_no_star))
})

test_that("a run inside a URL names no token", {
  # `yandex.com` names no `Yandex`: Yandex's own crawlers would be widened.
  # The run `YandexBot` outside the URL is the token named.
  rows <- bua_one(paste0("Mozilla/5.0 (compatible; YandexBot/3.0; ",
                         "+http://yandex.com/bots)"))
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, paste(
    bua_read_as("Mozilla"), bua_no_star, bua_other("YandexBot", "Yandex")
  ))
  rows <- bua_one("Mozilla/5.0 (compatible; +http://yandex.com/bots)")
  expect_identical(rows$message, bua_none())
  rows <- bua_one("YandexImages/3.0 (+http://yandex.com/bots)")
  expect_identical(rows$severity, "info")
  expect_identical(rows$message, bua_none("YandexImages", bua_full))
  # A part starting with `www.` or `+http` is a URL too.
  for (value in c("Mozilla/5.0 (compatible; www.yandex.com)",
                  "Mozilla/5.0 (compatible; +http:/yandex.com)")) {
    rows <- bua_one(value)
    expect_identical(rows$message, bua_none(), label = value)
  }
  # The run outside the URL still names Googlebot.
  rows <- bua_one(bua_google_ua)
  expect_true(grepl("It names `Googlebot`", rows$message, fixed = TRUE))
})

test_that("Mozilla with a version that is no digit falls to rule (b)", {
  for (value in c("Mozilla/beta (compatible; Googlebot/2.1)",
                  "Foo/beta (compatible; Googlebot/2.1)")) {
    rows <- bua_one(value)
    expect_identical(rows$severity, "warning", label = value)
    base <- if (startsWith(value, "Mozilla")) bua_base else bua_full
    expect_true(endsWith(rows$message,
                         bua_missed("Googlebot", "it gets no rules.", base)),
                label = value)
  }
})

test_that("a crawler's own header is a full header, not browser-style", {
  for (value in c("MyBot/2 (contact)", "Foo/1.0 (+http://foo.example/bot)")) {
    rows <- bua_one(value)
    token <- sub("/.*$", "", value)
    expect_identical(rows$severity, "info", label = value)
    expect_identical(rows$message, bua_none(token, bua_full), label = value)
    expect_false(grepl("browser", rows$message, fixed = TRUE), label = value)
  }
})
