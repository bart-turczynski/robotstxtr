# User-agent truncation (user_agent_cut) and browser-UA validator rules.
# Google cuts a User-agent value at the first byte outside [a-zA-Z_-]; the
# validator flags cut tokens and browser UAs (Mozilla/5.0 ... Googlebot) with
# severity reflecting whether a crawler actually reads the intended group.

skip_on_cran()

uac_rows <- function(body, code = NULL) {
  d <- robots_validate_text(body)$diagnostics
  if (is.null(code)) d else d[d$code == code, , drop = FALSE]
}

test_that("values cut at space or slash emit user_agent_cut with cut token", {
  d <- uac_rows("User-agent: Foo Bot\nDisallow: /x\n", "user_agent_cut")
  expect_identical(nrow(d), 1L)
  expect_identical(d$line, 1L)
  expect_identical(d$severity, "info")
  expect_match(d$message, "Foo", fixed = TRUE)

  # Two cut lines in one group produce one row each at its own line.
  d2 <- uac_rows(
    "User-agent: Bot/1.0\nUser-agent: Other/2.0\nDisallow: /x\n",
    "user_agent_cut"
  )
  expect_identical(d2$line, c(1L, 2L))
  expect_match(d2$message[[1L]], "Bot", fixed = TRUE)
  expect_match(d2$message[[2L]], "Other", fixed = TRUE)

  # Plain valid tokens and * draw no user_agent_cut.
  expect_identical(
    nrow(uac_rows("User-agent: *\nUser-agent: Foo_Bot-1\nDisallow: /\n",
                  "user_agent_cut")),
    1L
  )
  expect_identical(
    nrow(uac_rows("User-agent: *\nUser-agent: Foo_Bot\nDisallow: /\n",
                  "user_agent_cut")),
    0L
  )
})

test_that("cut line still forms its group for the Google matcher", {
  body <- "User-agent: FooBot/2.0\nDisallow: /priv\n\nUser-agent: *\nAllow: /\n"
  r <- robots_evaluate_text_v1(
    body, "https://example.com/priv", "FooBot", "google", "google"
  )$results
  expect_identical(r$url_decision, "disallow")
  expect_identical(r$group_token, "FooBot")
})

test_that("non-UTF-8 byte cuts cleanly without error; NUL leaves nul_byte", {
  bad_utf8 <- c(charToRaw("User-agent: Foo"), as.raw(0xff),
                charToRaw("Bot\nDisallow: /x\n"))
  d <- uac_rows(bad_utf8, "user_agent_cut")
  expect_identical(nrow(d), 1L)
  expect_match(d$message, "Foo", fixed = TRUE)

  nul_ua <- c(charToRaw("User-agent: Foo"), as.raw(0x00),
              charToRaw("Bot\nDisallow: /x\n"))
  codes <- robots_validate_text(nul_ua)$diagnostics$code
  expect_true("nul_byte" %in% codes)
  expect_false("user_agent_cut" %in% codes)
})

test_that("Mozilla browser UA naming Googlebot is a warning unless covered", {
  moz <- paste0(
    "User-agent: Mozilla/5.0 (compatible; Googlebot/2.1; ",
    "+http://www.google.com/bot.html)\nDisallow: /priv\n"
  )
  d <- uac_rows(moz, "user_agent_cut")
  expect_identical(nrow(d), 1L)
  expect_identical(d$severity, "warning")
  expect_match(d$message, "Googlebot", fixed = TRUE)

  # Adding User-agent: Googlebot in the same group downgrades to info.
  covered <- paste0("User-agent: Googlebot\n", moz)
  d_cov <- uac_rows(covered, "user_agent_cut")
  expect_identical(nrow(d_cov), 1L)
  expect_identical(d_cov$severity, "info")

  # A Mozilla value naming no crawler is info, not warning.
  plain_moz <- "User-agent: Mozilla/5.0 (X11; Linux x86_64)\nDisallow: /x\n"
  d_plain <- uac_rows(plain_moz, "user_agent_cut")
  expect_identical(nrow(d_plain), 1L)
  expect_identical(d_plain$severity, "info")
})

test_that("browser UA naming bingbot or Yandex mentions that engine", {
  bing_moz <- paste0(
    "User-agent: Mozilla/5.0 (compatible; bingbot/2.0)\nDisallow: /x\n"
  )
  d_b <- uac_rows(bing_moz, "user_agent_cut")
  expect_identical(nrow(d_b), 1L)
  expect_match(d_b$message, "Bing", fixed = TRUE)

  ydx_moz <- paste0(
    "User-agent: Mozilla/5.0 (compatible; YandexBot/3.0)\nDisallow: /x\n"
  )
  d_y <- uac_rows(ydx_moz, "user_agent_cut")
  expect_identical(nrow(d_y), 1L)
  expect_match(d_y$message, "Yandex", fixed = TRUE)

  # YandexAdditionalBot takes listed names, no prefix, and this is none.
  d_a <- uac_rows(sub("YandexBot/3.0", "YandexAdditionalBot/1.0", ydx_moz,
                      fixed = TRUE), "user_agent_cut")
  expect_match(d_a$message, paste(
    "only when its value is one of the names it lists, such as",
    "`YandexAdditionalBot/1.0`, which this value is not"
  ), fixed = TRUE)
  d_l <- uac_rows("User-agent: Yandex\u0410dditionalBot\nDisallow: /x\n",
                  "user_agent_cut")
  expect_match(d_l$message, paste(
    "takes a group only when its value, as written, is a name it lists"
  ), fixed = TRUE)
})

test_that("user_agent_cut is only for a line Google reads", {
  # Google reads a line that ends within the first 512,000 bytes.
  window <- 512000L
  drawn <- function(value, end, ending) {
    head <- "User-agent: examplebot\nDisallow: /a\n"
    line <- paste0("User-agent: ", value)
    fill <- end - nchar(head) - nchar(line) - 2L
    body <- paste0(head, "#", strrep("p", fill), "\n", line, ending,
                   "Disallow: /c\n")
    uac_rows(charToRaw(body), "user_agent_cut")$line
  }
  # One value each: a plain cut, ClaudeBot's own sentence, a value read as no
  # crawler, and a browser header.
  for (value in c("Bar/1.0", "ClaudeBot/1.0", "*bot",
                  "Mozilla/5.0 (compatible; bingbot/2.0)")) {
    for (ending in c("\n", "\r\n", "\r")) {
      label <- paste(encodeString(ending), value)
      expect_identical(drawn(value, window, ending), 4L, label = label)
      expect_identical(drawn(value, window + 1L, ending), integer(),
                       label = label)
    }
  }
  expect_identical(drawn("Bar/1.0", window + 100L, "\n"), integer())
})

# --- What the other matchers make of the value (#133) -----------------------

# The decision each of `crawlers` (their engines as names) gets for `/priv`.
uac_priv <- function(body, crawlers) {
  mapply(function(token, engine) {
    robots_evaluate_text_v1(
      body, "https://example.com/priv", token, engine, engine
    )$results$url_decision
  }, crawlers, names(crawlers), USE.NAMES = FALSE)
}

test_that("a `*` with text after it says who reads it as `*` (#133)", {
  crawlers <- c(google = "Googlebot", bing = "bingbot", yandex = "YandexBot")
  for (value in c("* (all robots)", "* Googlebot", "*\tall", "* \u00a0")) {
    body <- enc2utf8(paste0("User-agent: ", value, "\nDisallow: /priv\n"))
    label <- encodeString(value)
    expect_identical(uac_priv(body, crawlers),
                     c("disallow", "allow", "allow"), label = label)
    row <- uac_rows(body, "user_agent_cut")
    expect_identical(row$line, 1L, label = label)
    expect_identical(row$severity, "warning", label = label)
    expect_match(row$message, paste(
      "Google's matcher reads this User-agent value as `*`, as white space",
      "follows the `*`, so there the group applies to every crawler that",
      "follows `User-agent: *`. The package's Bing, Yandex and RFC 9309",
      "matchers do not, so for them this line does not name those crawlers."
    ), fixed = TRUE, label = label)
    expect_match(row$message, paste(
      "For a group for every crawler, write `User-agent: *` alone."
    ), fixed = TRUE, label = label)
    adv_none(strsplit(sub("\n$", "", body), "\n", fixed = TRUE)[[1L]],
             "user_agent_cut")
  }
  # The no-break space nobody sees is named.
  expect_match(row$message, "holds U+00A0 NO-BREAK SPACE at byte 3",
               fixed = TRUE)
  expect_no_match(row$message, "written in ASCII", fixed = TRUE)
})

test_that("a plain `*` beside it, or after it, makes the row an info (#133)", {
  crawlers <- c(google = "Googlebot", bing = "bingbot", yandex = "YandexBot")
  for (agents in list(c("*", "* (all)"), c("* (all)", "*"))) {
    body <- paste0(paste0("User-agent: ", agents, "\n", collapse = ""),
                   "Disallow: /priv\n")
    expect_identical(uac_priv(body, crawlers), rep("disallow", 3L))
    row <- uac_rows(body, "user_agent_cut")
    expect_identical(row$line, which(agents != "*"))
    expect_identical(row$severity, "info")
  }
  # Every matcher drops these.
  for (value in c("*", "* ", "*\t", "* # all", "*# all")) {
    expect_identical(
      nrow(uac_rows(paste0("User-agent: ", value, "\nDisallow: /priv\n"),
                    "user_agent_cut")), 0L, label = encodeString(value)
    )
  }
})

test_that("the row says what Bing's and Yandex's matchers obey (#133)", {
  cases <- list(
    list("bingbot/2.0", "bing", "bingbot", "Bingbot", TRUE),
    list("AdIdxBot/2", "bing", "adidxbot", "AdIdxBot", FALSE),
    list("YandexBot/3.0", "yandex", "YandexBot", "YandexBot", TRUE),
    list("Yandex/1.0", "yandex", "YandexBot", "YandexBot", FALSE),
    list("YandexAdditional/1.0", "yandex", "YandexAdditionalBot",
         "YandexAdditionalBot", TRUE)
  )
  for (case in cases) {
    body <- paste0("User-agent: ", case[[1L]], "\nDisallow: /priv\n")
    obeys <- uac_priv(body, stats::setNames(case[[3L]], case[[2L]]))
    expect_identical(obeys == "disallow", case[[5L]], label = case[[1L]])
    row <- uac_rows(body, "user_agent_cut")
    expect_identical(nrow(row), 1L, label = case[[1L]])
    expect_match(row$message, if (case[[5L]]) {
      paste0(" matcher takes this value as a name of ", case[[4L]],
             ", so there ", case[[4L]], " follows this group.")
    } else {
      paste0(" matcher does not take this value as a name of ", case[[4L]],
             ", so there this line does not give ", case[[4L]], " the group.")
    }, fixed = TRUE, label = case[[1L]])
    expect_no_match(row$message, "parser reads it is unknown", fixed = TRUE)
  }
})

test_that("the first row counts every line the RFC reader ignores (#133)", {
  agents <- c("Foo/1.0", "Googlebot/2.1", "ClaudeBot/1.0", "Bar/2")
  body <- paste0("User-agent: ", agents, "\nDisallow: /priv\n", collapse = "\n")
  # The reader ignores all four lines: no crawler gets a group.
  for (token in c("Foo", "Googlebot", "ClaudeBot", "Bar")) {
    expect_identical(uac_priv(body, c(rfc9309 = token)), "allow",
                     label = token)
  }
  rows <- uac_rows(body, "user_agent_cut")
  expect_identical(rows$line, c(1L, 4L, 7L, 10L))
  expect_match(rows$message[[1L]],
               "reader does, and 3 other cut User-agent lines of this file.",
               fixed = TRUE)
  expect_length(grep("other cut User-agent line", rows$message, fixed = TRUE),
                1L)
})

# --- A name that is not valid UTF-8 beside a rule without effect (#234) -------

# Groups of names, each a name or its bytes, with one rule each.
uac_bytes <- function(...) {
  line <- function(name) {
    c(charToRaw("User-agent: "), if (is.raw(name)) name else charToRaw(name),
      as.raw(0x0a))
  }
  unlist(lapply(list(...), function(group) {
    names <- group[-length(group)]
    c(unlist(lapply(names, line)), charToRaw(group[[length(group)]]),
      as.raw(0x0a))
  }))
}

test_that("a name that is not valid UTF-8 does not stop the validator", {
  foo <- function(byte, name = "Foo") c(charToRaw(name), as.raw(byte))
  # The Disallow in the first group loses to the Allow in the second one. The
  # row says to keep the line where the two groups name other crawlers.
  three <- function(a, b) {
    uac_bytes(list(a, "Foo", "Disallow: /"), list("Foo", b, "Allow: /"),
              list("Foo", "Foo\u00fc", "Disallow: /"))
  }
  cases <- list(
    one = list(uac_bytes(list(foo(0xff), "Foo", "Disallow: /"),
                         list("Foo", "Allow: /")), keep = TRUE),
    same = list(three(foo(0xff), foo(0xff)), keep = FALSE),
    other_case = list(three(foo(0xff), foo(0xff, "FOO")), keep = FALSE),
    other_byte = list(three(foo(0xff), foo(0xfe)), keep = TRUE),
    # The bytes of a character, and one of its bytes alone.
    valid = list(three(foo(0xc3), foo(c(0xc3, 0xbc))), keep = TRUE)
  )
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old))
  for (locale in c(old, "C")) {
    Sys.setlocale("LC_CTYPE", locale)
    for (name in names(cases)) {
      body <- cases[[name]][[1L]]
      d <- robots_validate_text(body)$diagnostics
      row <- d[d$code == "disallow_tied_by_allow" & d$line == 3L, ]
      expect_identical(nrow(row), 1L, info = name)
      expect_identical(grepl("Keep the line", row$message, fixed = TRUE),
                       cases[[name]]$keep, info = name)
      expect_identical(robots_inspect_user_agents(body)$body, body, info = name)
    }
  }
})

test_that("a name, a key or a rule can hold U+FFFE or U+FFFF", {
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old))
  for (locale in c(old, "C")) {
    Sys.setlocale("LC_CTYPE", locale)
    for (last in as.raw(c(0xbe, 0xbf))) {
      odd <- c(as.raw(c(0xef, 0xbf)), last)
      body <- c(charToRaw("User-agent: GPTBot"), odd,
                charToRaw("\nDisallow: /\nX"), odd,
                charToRaw(": abc\nDisallow: /A"), odd, as.raw(0x0a))
      expect_true("user_agent_cut" %in%
                    robots_validate_text(body)$diagnostics$code)
      expect_identical(nrow(robots_inspect_user_agents(body)$declarations), 1L)
      expect_identical(robots_parse_text(body)$other_lines$line, 3L)
      ai <- robots_ai_crawlers_v1(body)$coverage
      expect_identical(ai$url_decision[ai$token == "GPTBot"], "disallow")
    }
  }
})
