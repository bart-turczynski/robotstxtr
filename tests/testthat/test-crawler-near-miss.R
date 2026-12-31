# user_agent_near_miss: a User-agent value that misspells a listed crawler.
# The matching and severity rules are the owner's, in
# design/crawler-token-list.md ("How the check uses it"). Every claim that a
# crawler may or may not fetch a path is checked with
# robots_evaluate_text_v1(), never read off the validator.

skip_on_cran()

near_rows <- function(body, ...) {
  d <- robots_validate_text(body, ...)$diagnostics
  d[d$code == "user_agent_near_miss", , drop = FALSE]
}

# A `*` group holding `star`, then a group for `value` that blocks all.
near_body <- function(value, star = "Allow: /") {
  paste0("User-agent: *\n", star, "\n\nUser-agent: ", value,
         "\nDisallow: /\n")
}

near_one <- function(value, ...) near_rows(near_body(value), ...)

# The row on `value`, with its crawler's decisions on `path` in the file as
# written and in the file with that value replaced by `token`, both read by
# robots_evaluate_text_v1().
near_effect <- function(body, value, token, path, reader = "google") {
  corrected <- sub(value, token, body, fixed = TRUE)
  expect_false(identical(corrected, body))
  row <- near_rows(body)
  row <- row[grepl(paste0("'", value, "'"), row$message, fixed = TRUE), ]
  expect_identical(nrow(row), 1L, label = value)
  list(row = row, written = decision(body, token, path, reader),
       corrected = decision(corrected, token, path, reader))
}

# A warning naming `path`, which correcting the name does block.
expect_closes <- function(body, value, token, path, reader = "google") {
  found <- near_effect(body, value, token, path, reader)
  expect_identical(c(found$written, found$corrected), c("allow", "disallow"),
                   label = value)
  expect_identical(found$row$severity, "warning", label = value)
  says(found$row, paste0("It may fetch '", path, "' as written"))
}

# The decision for `token` on `path`, read by its own engine.
decision <- function(body, token, path, reader = "google") {
  robots_evaluate_text_v1(
    body, paste0("https://example.com", path), token, reader = reader
  )$results$url_decision
}

says <- function(row, ...) {
  for (text in c(...)) {
    expect_true(grepl(text, row$message, fixed = TRUE), label = text)
  }
}

test_that("canonical message: user_agent_near_miss", {
  body <- "User-agent: *\nAllow: /\n\nUser-agent: Googlebot-Imag\nDisallow: /\n"
  row <- near_rows(body)
  expect_identical(row$line, 4L)
  expect_identical(row$severity, "warning")
  expect_identical(row$directive, "user-agent")
  expect_identical(row$raw_text, "User-agent: Googlebot-Imag")
  expect_snapshot(row$message)
  expect_identical(decision(body, "Googlebot-Image", "/page"), "allow")
  expect_identical(decision(body, "Googlebot-Image", "/"), "allow")
})

test_that("the same file is info when `*` blocks as much", {
  body <- near_body("Googlebot-Imag", "Disallow: /")
  row <- near_rows(body)
  expect_identical(row$severity, "info")
  says(row, "`User-agent: *` group at line 1", "No difference was found")
  expect_identical(decision(body, "Googlebot-Image", "/page"), "disallow")
})

test_that("separator, case and one-edit variants name their crawler", {
  cases <- c(
    ChatGPTUser = "ChatGPT-User",
    google_inspectiontool = "Google-InspectionTool",
    `GOOGLEBOT.IMAGE` = "Googlebot-Image", `Apple Bot` = "Applebot",
    Bingbto = "bingbot", GTBot = "GPTBot", `MJ12-bot` = "MJ12bot",
    Bytespyder = "Bytespider", ClaudeBott = "ClaudeBot"
  )
  for (value in names(cases)) {
    row <- near_one(value)
    expect_identical(nrow(row), 1L, label = value)
    says(row, paste0("'", value, "'"), paste0("`", cases[[value]], "`"))
  }
})

test_that("listed names, versions and unrelated names draw no row", {
  silent <- c(
    "googlebot", "GPTBOT", "KimiBot", "Claude", "UnrelatedReader", "*",
    "__usage_ai_training", "AI2Bot", "ai2-bot", "Grok Bot", "Grok-Bot",
    "Amazon Kendra", "ChatGPT Agent", "-", "GTBot/1.0", "Apple-Bot/1.0.0",
    "GPTBot 1", "MJ12bot 1", "GPTBot*", "GPTBot+", "GPTBot/", "GTBotAllow: /",
    # Two edits, and one edit at the first letter.
    "Baidoospider", "xGPTBot"
  )
  for (value in silent) {
    expect_identical(nrow(near_one(value)), 0L, label = value)
  }
})

test_that("version and odd-character rows stay, and come first", {
  version <- robots_validate_text(near_body("Googlebot/2.1"))$diagnostics
  expect_true("user_agent_cut" %in% version$code)
  expect_false("user_agent_near_miss" %in% version$code)
  hidden <- robots_validate_text(near_body("GTBotAllow: /"))$diagnostics
  expect_true("directive_in_value" %in% hidden$code)
  # One edit from an added name, but the line hides an Allow.
  hidden <- robots_validate_text("User-agent: ExampleAllow:\nDisallow: /\n",
                                 extra_crawlers = "ExampleAllow")$diagnostics
  expect_true("directive_in_value" %in% hidden$code)
  expect_false("user_agent_near_miss" %in% hidden$code)
  # The same where Google reads the line as `Example-Allow`.
  expect_identical(nrow(near_rows("User-agent: Example-Allow:\nDisallow: /\n",
                                  extra_crawlers = "ExampleAllow")), 0L)

  dash <- robots_validate_text(near_body("Perplexity‑User"))$diagnostics
  dash <- dash[which(dash$line == 4L), ]
  expect_identical(dash$code, c("user_agent_cut", "user_agent_near_miss"))
  expect_match(dash$message[[1L]], "U+2011", fixed = TRUE)
  expect_match(dash$message[[2L]],
               "'Perplexity\\xE2\\x80\\x91User' looks like a misspelling of",
               fixed = TRUE)
  # A no-break space is dropped as a space is.
  expect_identical(nrow(near_one("Meta ExternalAgent")), 1L)
})

test_that("any other non-ASCII byte means no row and no error", {
  bytes <- list(
    latin1 = c(charToRaw("GPTB"), as.raw(0xf6), charToRaw("t")),
    cut = c(charToRaw("GTBot"), as.raw(c(0xe2, 0x80))),
    cyrillic = charToRaw("Gоoglebot-Image"),
    soft_hyphen = charToRaw("GT­Bot"),
    letter = charToRaw("GPTBöt")
  )
  for (name in names(bytes)) {
    body <- c(charToRaw("User-agent: "), bytes[[name]],
              charToRaw("\nDisallow: /\n"))
    expect_identical(nrow(near_rows(body)), 0L, label = name)
    # Without the odd bytes it is a near miss, so they are what stops it.
    plain <- bytes[[name]][bytes[[name]] < as.raw(0x80)]
    expect_identical(nrow(near_one(rawToChar(plain))), 1L, label = name)
  }
})

test_that("a first letter that differs is no near miss", {
  crawlers <- crawler_token_list()
  crawlers <- crawlers[crawlers$token != "xAI-SearchBot", ]
  match_one <- function(value) {
    crawlers$token[user_agent_near_miss_match(value, crawlers)]
  }
  # `xAI-SearchBot` is one edit from `OAI-SearchBot`.
  expect_identical(match_one("xAI-SearchBot"), NA_character_)
  expect_identical(match_one("OAI-SearchBo"), "OAI-SearchBot")
})

test_that("a value its crawler does read as its name draws no row", {
  cases <- list(
    c("YandexBo", "YandexBot", "yandex"), c("YandexB", "Yandex", "yandex"),
    c("bingbot*", "bingbot", "bing"), c("bingbot/2.0", "bingbot", "bing"),
    c("bingbot2", "bingbot", "bing"), c("adidxbot.x", "adidxbot", "bing"),
    c("Googlebot.", "Googlebot", "google"),
    c("Claude-User.", "Claude-User", "claude")
  )
  for (case in cases) {
    body <- near_body(case[[1L]])
    expect_identical(decision(body, case[[2L]], "/a", case[[3L]]), "disallow",
                     label = case[[1L]])
    expect_identical(nrow(near_rows(body)), 0L, label = case[[1L]])
  }
  # One that no Yandex robot takes does draw one.
  body <- near_body("Yandex-Bot")
  expect_identical(decision(body, "YandexBot", "/a", "yandex"), "allow")
  expect_identical(near_rows(body)$severity, "warning")
})

test_that("a retired name is info, whatever opens", {
  body <- near_body("claudeweb")
  row <- near_rows(body)
  expect_identical(row$severity, "info")
  says(row, "`Claude-Web`", "It may fetch '/' as written", "retired name")
})

test_that("a name its company does not confirm is info, whatever opens", {
  row <- near_rows(near_body("Coherebott"))
  expect_identical(row$severity, "info")
  says(row, "`Coherebot`", "Cohere confirms no crawler named `Coherebot`")
})

test_that("a crawler falls back to its parent's group before `*`", {
  body <- paste0("User-agent: Googlebot\nDisallow: /a\n\n",
                 "User-agent: Googlebot-Imag\nDisallow: /b\n\n",
                 "User-agent: *\nDisallow: /\n")
  row <- near_rows(body)
  expect_identical(row$severity, "warning")
  says(row, "the group naming `Googlebot` at line 1", "fetch '/b' as written")
  expect_identical(decision(body, "Googlebot-Image", c("/a", "/b")),
                   c("disallow", "allow"))

  # Google reads `Googlebot Image` as `Googlebot`, the parent.
  body <- near_body("Googlebot Image")
  row <- near_rows(body)
  expect_identical(row$severity, "info")
  says(row, "the group naming `Googlebot` at line 4", "No difference")
  expect_identical(decision(body, "Googlebot-Image", "/b"), "disallow")

  yandex <- paste0("User-agent: Yandex\nDisallow: /a\n\n",
                   "User-agent: YandexImage\nDisallow: /b\n")
  says(near_rows(yandex), "naming `Yandex` at line 1, as Yandex documents")
  # So for a name of the caller's own.
  yandex <- sub("YandexImage", "YandexDirct", yandex, fixed = TRUE)
  row <- near_rows(yandex, extra_crawlers = "YandexDirect")
  says(row, "`YandexDirect`", "naming `Yandex` at line 1, as Yandex documents")
  # The package's matcher reads `Yandex` as YandexBot, so it cannot say what
  # a `Yandex` group does for another robot beside a YandexBot one.
  row <- near_rows(paste0(yandex, "\nUser-agent: YandexBot\nDisallow: /\n"),
                   extra_crawlers = "YandexDirect")
  expect_identical(row$severity, "info")
  says(row, "both `Yandex` and YandexBot", "is not stated")
  # So for any name the matcher reads as YandexBot, short or long.
  for (name in c("YandexB", "YandexBot/3.0")) {
    row <- near_rows(paste0(yandex, "\nUser-agent: ", name, "\nAllow: /\n"),
                     extra_crawlers = "YandexDirect")
    row <- row[grepl("YandexDirct", row$message, fixed = TRUE), ]
    says(row, "both `Yandex` and YandexBot", "is not stated")
  }
  # A group of the robot's own wins over the `Yandex` one.
  row <- near_rows(paste0("User-agent: Yandex\nDisallow: /a\n\n",
                          "User-agent: YandexImages\nDisallow: /b\n\n",
                          "User-agent: YandexImage\nDisallow: /c\n"))
  says(row, "YandexImages gets its own group at line 4")
  # A YandexBot group alone is not a `Yandex` one.
  row <- near_rows(paste0("User-agent: YandexBot\nDisallow: /\n\n",
                          "User-agent: YandexImage\nDisallow: /b\n"))
  expect_identical(row$severity, "warning")
  says(row, "YandexImages gets no rules")
})

test_that("a crawler that ignores `*` gets no rules", {
  for (case in list(c("AdsBotGoogle", "AdsBot-Google", "google"),
                    c("Adidx-bot", "adidxbot", "bing"),
                    c("YandexAdditional-Bot", "YandexAdditionalBot",
                      "yandex"))) {
    body <- near_body(case[[1L]], "Disallow: /")
    row <- near_rows(body)
    expect_identical(row$severity, "warning", label = case[[1L]])
    says(row, paste(case[[2L]], "gets no rules"), "ignores `User-agent: *`")
    expect_identical(decision(body, case[[2L]], "/a", case[[3L]]), "allow",
                     label = case[[1L]])
  }
})

test_that("the crawler's own groups count, this one included", {
  apart <- paste0("User-agent: GTBot\nDisallow: /a\n\n",
                  "User-agent: GPTBot\nDisallow: /b\n\n",
                  "User-agent: gptbot\nDisallow: /c\n")
  row <- near_rows(apart)
  expect_identical(row$severity, "warning")
  says(row, "the group naming `GPTBot` at line 4, merged", "'/a'")
  expect_identical(decision(apart, "GPTBot", c("/a", "/b", "/c")),
                   c("allow", "disallow", "disallow"))

  together <- "User-agent: GPTBot\nUser-agent: GTBot\nDisallow: /a\n"
  row <- near_rows(together)
  expect_identical(row$severity, "info")
  says(row, "the group naming `GPTBot` at line 1", "No difference")
  expect_identical(decision(together, "GPTBot", "/a"), "disallow")

  bing <- paste0("User-agent: bingbot\nDisallow: /b\n\n",
                 "User-agent: Bingbto\nDisallow: /a\n")
  row <- near_rows(bing)
  expect_identical(row$severity, "warning")
  says(row, "its own group at line 1", "'/a'")
  expect_identical(decision(bing, "bingbot", c("/a", "/b"), "bing"),
                   c("allow", "disallow"))
})

test_that("a crawler that goes by another name is told apart", {
  body <- near_body("ChatGPTUser")
  row <- near_rows(body)
  # The right name changes nothing for it either.
  expect_identical(row$severity, "info")
  says(row, "no group names `OAI-SearchBot`", "No difference was found",
       "would not bind it either")
  expect_identical(decision(body, "ChatGPT-User", "/", "chatgpt"), "allow")
  # A file with no `*` group: nothing to say about one.
  expect_no_match(near_rows("User-agent: ChatGPTUser\nDisallow: /\n")$message,
                  "User-agent: *", fixed = TRUE)
  named <- near_body("ChatGPT-User")
  expect_identical(decision(named, "ChatGPT-User", "/", "chatgpt"), "allow")

  blocked <- paste0(body, "\nUser-agent: OAI-SearchBot\nDisallow: /\n")
  expect_identical(near_rows(blocked)$severity, "info")
  expect_identical(decision(blocked, "ChatGPT-User", "/", "chatgpt"),
                   "disallow")

  gemini <- paste0(near_body("GoogleAgent-URLContex"),
                   "\nUser-agent: Google-Extended\nDisallow: /\n")
  row <- near_rows(gemini)
  expect_identical(row$severity, "info")
  says(row, "the group naming `Google-Extended` at line 7")
  expect_identical(decision(gemini, "GoogleAgent-URLContext", "/", "gemini"),
                   "disallow")
})

test_that("a group with no Disallow is info", {
  row <- near_rows("User-agent: GTBot\nAllow: /a\n")
  expect_identical(row$severity, "info")
  says(row, "No difference was found")
})

test_that("a crawler in the same merged group can still lose a block", {
  body <- paste0("User-agent: *\nUser-agent: GTBot\nDisallow: /\n\n",
                 "User-agent: *\nAllow: /\n")
  expect_closes(body, "GTBot", "GPTBot", "/")
  body <- paste0("User-agent: Googlebot\nAllow: /\n\n",
                 "User-agent: Googlebot Image\nDisallow: /\n")
  expect_closes(body, "Googlebot Image", "Googlebot-Image", "/")
})

test_that("the paths tried cover Allows, anchors and suffixes", {
  expect_closes(paste0("User-agent: *\nDisallow: /\nAllow: /public/\n\n",
                       "User-agent: GTBot\nDisallow: /\n"),
                "GTBot", "GPTBot", "/public/")
  expect_closes("User-agent: GTBot\nDisallow: /\nAllow: /$\n",
                "GTBot", "GPTBot", "/x")
  expect_closes(paste0("User-agent: *\nDisallow: /b$\n\n",
                       "User-agent: GTBot\nDisallow: /b\n"),
                "GTBot", "GPTBot", "/bx")
})

test_that("a name that would open a path is info, and the path is named", {
  body <- paste0("User-agent: *\nDisallow: /\n\n",
                 "User-agent: GTBot\nAllow: /\n")
  found <- near_effect(body, "GTBot", "GPTBot", "/")
  expect_identical(c(found$written, found$corrected), c("disallow", "allow"))
  expect_identical(found$row$severity, "info")
  says(found$row, "It may not fetch '/' as written",
       "correcting the name would open that path to it")
  # A path that closes is named first, whatever else opens.
  body <- paste0("User-agent: *\nDisallow: /a\n\n",
                 "User-agent: GTBot\nDisallow: /b\n")
  expect_closes(body, "GTBot", "GPTBot", "/b")
})

test_that("each crawler is read as its own reader reads", {
  # Yandex opens a group with an empty Disallow after `Disallow: /`.
  body <- "User-agent: YandxBot\nDisallow: /\nDisallow:\n"
  found <- near_effect(body, "YandxBot", "YandexBot", "/", "yandex")
  expect_identical(c(found$written, found$corrected), c("allow", "allow"))
  expect_identical(found$row$severity, "info")
  # Claude drops a trailing `/`, so `/a/` itself stays open.
  body <- "User-agent: ClaudeUser\nDisallow: /a/\n"
  expect_identical(
    decision(sub("ClaudeUser", "Claude-User", body, fixed = TRUE),
             "Claude-User", "/a/", "claude"), "allow"
  )
  expect_closes(body, "ClaudeUser", "Claude-User", "/a/x", "claude")
  expect_closes(sub("ClaudeUser", "ClaudeBott", body, fixed = TRUE),
                "ClaudeBott", "ClaudeBot", "/a/x", "claude")
  expect_closes("User-agent: ClaudeUser\nDisallow: /a/$\n", "ClaudeUser",
                "Claude-User", "/a//", "claude")
  # Yandex ends the `*` group at the blank line; Google does not.
  body <- paste0("User-agent: *\n\n",
                 "User-agent: YandexImage\nDisallow: /a\n")
  expect_closes(body, "YandexImage", "YandexImages", "/a", "yandex")
})

test_that("a rule with a byte outside ASCII is no trouble", {
  body <- c(charToRaw("Disallow: /z\nUser-agent: GTBot\nDisallow: /caf"),
            as.raw(0xe9), charToRaw("/*\n"))
  expect_no_warning(row <- near_rows(body))
  expect_identical(nrow(row), 1L)
  expect_no_error(row <- near_rows("User-agent: GTBot\n"))
  expect_identical(row$severity, "info")
})

test_that("a path no URL reaches is never named", {
  # A client sends `/b` for `/a/../b`.
  body <- "User-agent: GTBot\nDisallow: /a/../b\n"
  found <- near_effect(body, "GTBot", "GPTBot", c("/a/../b", "/a/../b/x"))
  expect_identical(c(found$written, found$corrected), rep("allow", 4L))
  expect_identical(found$row$severity, "info")
})

test_that("only the value's own bytes are corrected", {
  body <- paste0("# GTBot\r\nUser-agent : GTBot # GTBot\r\nDisallow: /a\r\n",
                 "User-agent GTBot\rDisallow: /b\r")
  rows <- near_rows(body)
  expect_identical(rows$line, c(2L, 4L))
  expect_identical(rows$severity, rep("warning", 2L))
  says(rows[1L, ], "fetch '/a' as written")
  says(rows[2L, ], "fetch '/b' as written")
  # The first colon ends the key, whatever blank comes before it; one in a
  # comment does not.
  body <- "User-agent GTBot: GTBot\nDisallow: /\n"
  row <- near_rows(body)
  expect_identical(row$severity, "warning")
  says(row, "fetch '/' as written")
  expect_identical(decision(body, "GPTBot", "/"), "allow")
  expect_identical(decision(sub(": GTBot", ": GPTBot", body, fixed = TRUE),
                            "GPTBot", "/"), "disallow")
  row <- near_rows("User-agent GTBot # GTBot: GTBot\nDisallow: /\n")
  expect_identical(row$severity, "warning")
  row <- near_rows("User agent: agen\nDisallow: /a\n",
                   extra_crawlers = "agent")
  expect_identical(row$severity, "warning")
  row <- near_rows("User-agent agen\nDisallow: /a\n",
                   extra_crawlers = "agent")
  expect_identical(row$severity, "warning")
  # A name that also occurs in the key.
  row <- near_rows("User-agent: agen\nDisallow: /a\n",
                   extra_crawlers = "agent")
  expect_identical(row$severity, "warning")
})

test_that("a crawler that ignores robots.txt gets no group and no path", {
  ignoring <- intersect(crawler_token_ignoring(), crawler_token_list()$token)
  expect_length(ignoring, 9L)
  for (name in ignoring) {
    value <- paste0(name, "x")
    row <- near_one(value)
    expect_identical(row$severity, "info", label = name)
    says(row, paste0("misspelling of `", name, "`"),
         "states that this crawler generally ignores robots.txt",
         "a correct name may change nothing")
    expect_no_match(row$message, "group|fetch '")
  }
  says(near_one("Slackbott"), "Slack states")
})

test_that("a name no matcher takes has no group stated", {
  row <- near_one("MJ12-bot")
  expect_identical(row$severity, "info")
  says(row, "outside RFC 9309's product token", "MJ12bot gets is not stated")
})

test_that("the RFC 9309 sentence is for crawlers with no record only", {
  none <- "no record of how it reads a file"
  says(near_one("GTBot"), none, "RFC 9309's choice of group (section 2.2.1)")
  for (value in c("Googlebot-Imag", "Google-Extendd", "Bingbto", "YandxBot",
                  "YandexImage", "ClaudeBott", "ClaudeUser")) {
    expect_no_match(near_one(value)$message, "RFC 9309")
  }
  expect_no_match(near_rows(paste0("User-agent: Yandex\nDisallow: /a\n\n",
                                   "User-agent: YandexImage\nDisallow: /\n"))$
                    message, "RFC 9309")
})

test_that("a line the crawler's engine does not read is said to be unread", {
  star <- "User-agent: *\nAllow: /\n\n"
  for (case in list(c("USER-AGENTS: Bingbto", "bingbot", "Bing", "bing"),
                    c("User-agent Bingbto", "bingbot", "Bing", "bing"),
                    c("Useragent: YandxBot", "YandexBot", "Yandex",
                      "yandex"))) {
    body <- paste0(star, case[[1L]], "\nDisallow: /private\n")
    row <- near_rows(body)
    expect_identical(row$severity, "info", label = case[[1L]])
    says(row, paste(case[[3L]], "does not read this line at all"))
    expect_no_match(row$message, "No difference|fetch '")
    # The wrong name or the right one, the decision is the same.
    fixed <- sub("Bingbto|YandxBot", case[[2L]], body)
    expect_identical(decision(body, case[[2L]], "/private", case[[4L]]),
                     decision(fixed, case[[2L]], "/private", case[[4L]]))
  }
  # Two such lines in two groups.
  rows <- near_rows(paste0("USER-AGENTS: Bingbto\nDisallow: /\n\n",
                           "USER-AGENTS: Bingbto\nDisallow: /a\n"))
  expect_identical(nrow(rows), 2L)
  expect_true(all(grepl("does not read this line at all", rows$message,
                        fixed = TRUE)))
  # And beside one that Bing does read.
  rows <- near_rows(paste0("User-agent: Bingbto\nDisallow: /b\n\n", strrep(
    "USER-AGENTS: Bingbto\nDisallow: /\n\n", 2L
  )))
  expect_identical(rows$severity, c("warning", "info", "info"))
  # Google reads that key.
  body <- paste0(star, "Useragent: GTBot\nDisallow: /private\n")
  expect_closes(body, "GTBot", "GPTBot", "/private")
})

test_that("a misspelled field name is read as the crawler meant reads it", {
  # robotstxtbing 0.4.0: Bingbot and AdIdxBot obey these names.
  star <- "User-agent: *\nAllow: /\n\n"
  body <- function(line) paste0(star, line, "\nDisallow: /private\n")
  for (case in list(c("Useragent: Bingbto", "Bingbto", "bingbot"),
                    c("User agent: Bingbto", "Bingbto", "bingbot"),
                    c("User-agents: Bingbto", "Bingbto", "bingbot"),
                    c("User agent: AdIdxBt", "AdIdxBt", "adidxbot"),
                    c("Useragent: AdIdxBt", "AdIdxBt", "adidxbot"))) {
    expect_closes(body(case[[1L]]), case[[2L]], case[[3L]], "/private", "bing")
  }
  # Both crawlers asked about one file, each on its own reading.
  rows <- near_rows(paste0(star, "Useragent: AdIdxBt\nUseragent: Bingbto\n",
                           "Disallow: /private\n"))
  expect_identical(rows$severity, c("warning", "warning"))
  # No accepted misspelling is itself a near miss, nor hides the right name.
  for (key in c("Useragent", "User agent")) {
    expect_identical(nrow(near_rows(paste0(key, ": bingbot\nDisallow: /\n"))),
                     0L)
  }
})

test_that("a cut body names the crawler but no group", {
  cut <- validate_document_bytes(
    charToRaw(paste0(near_body("GTBot"), "User-ag")), "s", "network",
    max_bytes = 60L, body_truncated = TRUE
  )$diagnostics
  row <- cut[cut$code == "user_agent_near_miss", ]
  expect_identical(row$severity, "info")
  says(row, "`GPTBot`", "cut at max_bytes", "is not stated")
})

test_that("Claude-User's group is not stated on invalid UTF-8", {
  body <- c(charToRaw("# "), as.raw(0xff), charToRaw("\n"),
            charToRaw(near_body("ClaudeUser")))
  row <- near_rows(body)
  expect_identical(row$severity, "info")
  says(row, "not valid UTF-8, so which group Claude-User gets")
})

test_that("no group is stated for a file the crawler's reader refuses", {
  filler <- strrep(paste0("#", strrep("x", 998), "\n"), 501)
  row <- near_rows(paste0(near_body("ClaudeUser"), filler))
  expect_identical(row$severity, "info")
  says(row, "over 500,000 bytes", "group Claude-User gets is not stated")
  # Another crawler's reader goes on.
  expect_identical(near_rows(paste0(near_body("GTBot"), filler))$severity,
                   "warning")
  # Bing's parser refuses a line over 65,536 bytes.
  body <- paste0(near_body("Bingbto"), "#", strrep("x", 66000), "\n")
  expect_null(bing_parse_inventory(list(charToRaw(body)))[[1L]]$groups)
  row <- near_rows(body)
  expect_identical(row$severity, "info")
  says(row, "Bing parser refuses this body", "group bingbot gets is not stated")
})

test_that("Yandex allows all of a fetched file over 512,000 bytes", {
  body <- charToRaw(paste0(
    near_body("YandxBot"), strrep(paste0("#", strrep("x", 998), "\n"), 513)
  ))
  validate <- function(type, bytes = body) {
    d <- validate_document_bytes(bytes, "s", type)$diagnostics
    d[d$code == "user_agent_near_miss", ]
  }
  row <- validate("network")
  expect_identical(row$severity, "info")
  says(row, "fetched file over 512,000 bytes", "is not stated")
  # A supplied body is read whole.
  expect_identical(validate("supplied")$severity, "warning")
  expect_identical(decision(body, "YandexBot", "/", "yandex"), "allow")
  # Nor is a small fetched one left out.
  small <- charToRaw(near_body("YandxBot"))
  expect_identical(validate("network", small)$severity, "warning")
})

test_that("a NUL ends the value, on Google's reading", {
  body <- c(charToRaw("User-agent: GTBot"), as.raw(0),
            charToRaw("x\nDisallow: /\n"))
  row <- near_rows(body)
  expect_identical(nrow(row), 1L)
  says(row, "'GTBot'", "ends each line at its first NUL")
  # Bing's and Yandex's cores read past it, so the note is not theirs.
  body <- c(charToRaw("User-agent: x"), as.raw(0), charToRaw("\nDisallow: /\n"),
            charToRaw("User-agent: Bingbto\nUser-agent: YandxBot\n"),
            charToRaw("Disallow: /\n"))
  rows <- near_rows(body)
  expect_identical(nrow(rows), 2L)
  expect_false(any(grepl("NUL", rows$message, fixed = TRUE)))
})

test_that("a line with a NUL is a question of its own", {
  body <- c(charToRaw("User-agent: Bingbto"), as.raw(0),
            charToRaw("x\nUser-agent: Bingbto\nDisallow: /\n"))
  rows <- near_rows(body)
  expect_identical(rows$line, 1:2)
  # Bing's core reads `bingbot<NUL>x` on line 1 once it is corrected.
  token <- function(line) {
    lines <- list(charToRaw("User-agent: Bingbto"), as.raw(0),
                  charToRaw("x\nUser-agent: Bingbto\nDisallow: /\n"))
    k <- if (line == 1L) 1L else 3L
    lines[[k]] <- charToRaw(sub("Bingbto", "bingbot", rawToChar(lines[[k]]),
                                fixed = TRUE))
    decision(unlist(lines), "bingbot", "/", "bing")
  }
  expect_identical(rows$severity == "warning",
                   c(token(1L), token(2L)) == "disallow")
})

test_that("a NUL that keeps a Yandex robot unnamed opens and closes nothing", {
  body <- function(value, tail) {
    c(charToRaw("User-agent: Yandex\nDisallow: /a\n\nUser-agent: "),
      charToRaw(value), tail, charToRaw("\nDisallow: /b\n"))
  }
  # Corrected, the line still does not name YandexNews, so `Yandex` stays its
  # group.
  tail <- c(as.raw(0), charToRaw("x"))
  held <- robots_evaluate_text_v1(
    body("YandexNews", tail), "https://example.com/b", "YandexNews",
    reader = "yandex"
  )$results$selection_tier
  expect_false(identical(held, "named"))
  row <- near_rows(body("YandeNxews", tail))
  expect_identical(row$severity, "info")
  expect_false(grepl("correcting the name would open", row$message,
                     fixed = TRUE))
  # In a comment the NUL is not part of the value.
  row <- near_rows(body("YandeNxews", c(charToRaw(" # "), as.raw(0))))
  expect_identical(row$severity, "warning")
  says(row, "It may fetch '/b' as written")
})

test_that("an HTML body leaves the row out unless every row is asked for", {
  body <- paste0("<html>\n", near_body("GTBot"), "</html>\n")
  expect_identical(nrow(near_rows(body)), 0L)
  expect_identical(nrow(near_rows(body, per_line = TRUE)), 1L)
})

test_that("a group past the engine's window does not count", {
  filler <- strrep(paste0("#", strrep("x", 998), "\n"), 513)
  late <- function(value) {
    paste0("User-agent: ", value, "\nDisallow: /a\n", filler,
           "\nUser-agent: *\nDisallow: /\n")
  }
  body <- late("GTBot")
  row <- near_rows(body)
  expect_identical(row$severity, "warning")
  says(row, "no rules, as no group in the first 512,000 bytes")
  past <- paste0(filler, "User-agent: GTBot\nDisallow: /\n")
  row <- near_rows(past)
  expect_identical(row$severity, "info")
  says(row, "This line lies past the first 512,000 bytes")
  expect_identical(decision(sub("GTBot", "GPTBot", past, fixed = TRUE),
                            "GPTBot", "/"), "allow")
  expect_identical(decision(body, "GPTBot", "/a"), "allow")
  # Nor does a rule that the window's end cuts short.
  head <- "User-agent: GTBot\nAllow: /x\n"
  head <- paste0(head, strrep(paste0("#", strrep("x", 998), "\n"), 511))
  head <- paste0(head, "#", strrep("x", 512000 - nchar(head) - 14), "\n")
  cut <- paste0(head, "Disallow: /abc\n")
  # Once the name is corrected, the window ends after `Disallow: /`.
  expect_identical(substr(cut, 511989, 511999), "Disallow: /")
  row <- near_rows(cut)
  expect_identical(row$severity, "info")
  says(row, "No difference was found")
  expect_identical(decision(sub("GTBot", "GPTBot", cut, fixed = TRUE),
                            "GPTBot", c("/", "/abc")), c("allow", "allow"))
  # The package's Bing matcher stops there too (#238).
  body <- late("Bingbto")
  row <- near_rows(body)
  expect_identical(row$severity, "warning")
  says(row, paste("no rules, as no group in the first 512,000 bytes, all the",
                  "package's Bing matcher reads, names it"))
  expect_identical(decision(body, "bingbot", "/a", "bing"), "allow")
  row <- near_rows(sub("GTBot", "Bingbto", past, fixed = TRUE))
  expect_identical(row$severity, "info")
  says(row, "This line lies past the first 512,000 bytes")
  expect_identical(decision(sub("GTBot", "bingbot", past, fixed = TRUE),
                            "bingbot", "/", "bing"), "allow")
  # Yandex's core has no such window.
  row <- near_rows(sub("GTBot", "YandexBto", past, fixed = TRUE))
  expect_no_match(row$message, "512,000")
})

test_that("a long file is tried in part, and the row says so", {
  partial <- "only part of it was tried"
  rules <- paste0("Disallow: /q", 1:1500, "\n", collapse = "")
  body <- paste0("User-agent: *\n", rules, "\nUser-agent: GTBot\n", rules,
                 "Disallow: /zzzzzzz\n")
  row <- near_rows(body)
  expect_identical(row$severity, "info")
  says(row, "No difference was found", partial)
  expect_identical(
    decision(sub("GTBot", "GPTBot", body, fixed = TRUE), "GPTBot",
             "/zzzzzzz"),
    "disallow"
  )
  # A warning needs no such note.
  row <- near_rows(paste0("User-agent: GTBot\n", rules))
  expect_identical(row$severity, "warning")
  expect_no_match(row$message, partial)
  # Fewer files than questions: each group is a file of its own.
  filler <- paste0("#", strrep("x", 998), "\n")
  many <- paste0("User-agent: GTBot\nDisallow: /a", 1:20, "\n\n",
                 collapse = "")
  rows <- near_rows(paste0(many, strrep(filler, 499)))
  expect_identical(rows$severity, rep(c("warning", "info"), each = 10L))
  expect_identical(grepl(partial, rows$message),
                   rep(c(FALSE, TRUE), each = 10L))
})

# The rows put to the matchers while `body` is validated: how many, and the
# paths, by matcher; and the most bytes of files in one call.
near_asked <- function(body, run = near_rows) {
  seen <- new.env()
  seen$bytes <- 0
  ask <- user_agent_near_miss_ask
  local_mocked_bindings(
    user_agent_near_miss_ask = function(kind, bodies, ids, readers, token,
                                        url, ...) {
      seen$kinds <- c(seen$kinds, rep(kind, length(url)))
      seen$paths <- c(seen$paths,
                      sub("https://example.com", "", url, fixed = TRUE))
      seen$bytes <- max(seen$bytes, sum(lengths(bodies)))
      ask(kind, bodies, ids, readers, token, url, ...)
    }
  )
  row <- run(body)
  list(kinds = seen$kinds, paths = seen$paths, bytes = seen$bytes, row = row)
}

test_that("the paths tried are bounded by the bytes to match", {
  stars <- function(n, count) {
    paste0("Disallow: /", strrep("*a", count), seq_len(n) + 100, "\n",
           collapse = "")
  }
  # Google's matcher costs a rule's length times the path's: only `/` fits.
  for (value in c("GTBot", "ClaudeUser")) {
    found <- near_asked(paste0("User-agent: ", value, "\n", stars(8, 3000)))
    expect_identical(unique(found$paths), "/", label = value)
    expect_identical(found$row$severity, "info", label = value)
    says(found$row, "only part of it was tried")
  }
  # Bing's tries a literal after a `*` at each position of the path.
  literal <- paste0("Disallow: /*", strrep("a", 4000), "b", 1:8, "\n",
                    collapse = "")
  found <- near_asked(paste0("User-agent: Bingbto\n", literal))
  expect_identical(unique(found$paths), "/")
  # A rule that costs too much does not keep a short one from being tried.
  row <- near_rows(paste0("User-agent: GTBot\n", stars(8, 3000),
                          "Disallow: /b\n"))
  expect_identical(row$severity, "warning")
  says(row, "fetch '/b' as written")
  # Bing's and Yandex's cost each `*` of each rule for each path. All of them
  # would be 1,200 paths, each read twice.
  for (value in c("Bingbto", "YandxBot")) {
    found <- near_asked(paste0("User-agent: ", value, "\n", stars(200, 100)))
    expect_lt(length(found$paths), 500L, label = value)
    expect_gt(length(found$paths), 4L, label = value)
  }
  # An ordinary file is tried whole.
  rules <- paste0("Disallow: /*/shop", 1:100, "/*?sort=\n", collapse = "")
  for (value in c("GTBot", "Bingbto", "YandxBot", "ClaudeUser")) {
    row <- near_rows(paste0("User-agent: *\n", rules, "\nUser-agent: ", value,
                            "\n", rules))
    expect_no_match(row$message, "only part of it was tried")
  }
})

test_that("the work is shared by the questions and the matchers", {
  # Ten groups, each a question, of 300 rules: 900 paths each in all.
  rules <- paste0("Disallow: /r", 101:400, "\n", collapse = "")
  star <- paste0("User-agent: *\n", rules, "\n")
  many <- strrep(paste0("User-agent: GTBot\n", rules, "\n"), 10L)
  found <- near_asked(paste0(star, many))
  expect_lt(length(found$paths), 5000L)
  # The lines of a file count too.
  one <- paste0("User-agent: GTBot\n",
                paste0("Disallow: /r", 1001:1700, "\n", collapse = ""))
  asked <- function(head) length(near_asked(paste0(head, one))$paths)
  comments <- asked(strrep("#\n", 5000L))
  expect_lt(asked(strrep("#\n", 20000L)), comments)
  agents <- asked(paste0(strrep("User-agent: x\n", 5000L), "Allow: /\n"))
  expect_lt(agents, comments)
  long <- paste0("User-agent: ", strrep("x", 10000), "\n")
  expect_lt(asked(paste0(strrep(long, 20L), "Allow: /\n")), comments)
  # So do the steps for a path with a dot segment.
  steps <- function(head) {
    length(near_asked(paste0("User-agent: GTBot\n", paste0(
      "Disallow: /", head, 1001:1900, "\n", collapse = ""
    )))$paths)
  }
  expect_lt(steps("./b/../"), steps("b/bbbb/"))
  # Google's matcher matches the `*` rules even for a crawler with a group of
  # its own, and once more for a parent's name.
  star <- function(value, own) {
    length(near_asked(paste0(
      "User-agent: *\n", strrep(paste0("Disallow: /", strrep("*a", 4000),
                                       "\n"), 16L),
      "\nUser-agent: ", own, "\nDisallow: /a\n\nUser-agent: ", value, "\n",
      paste0("Disallow: /p", 101:200, "\n", collapse = "")
    ))$paths)
  }
  alone <- star("GTBot", "GPTBot")
  expect_lt(alone, 450L)
  expect_lt(star("Googlebot-Imag", "Googlebot-Image"), alone)
  # Where `/` alone costs much, fewer files are read.
  costly <- paste0("User-agent: *\n", strrep(
    paste0("Disallow: /", strrep("*a", 4000), "\n"), 8L
  ), "\n", strrep("User-agent: Bingbto\nDisallow: /b\n\n", 40L))
  expect_lt(sum(near_asked(costly)$paths == "/"), 30L)
  # With a second matcher to ask, each gets half of the units and the files.
  two <- paste0(strrep("#\n", 5000L), one,
                "\nUser-agent: Bingbto\nDisallow: /\n")
  expect_lt(sum(near_asked(two)$kinds == "google"), 0.7 * comments)
  filler <- strrep(paste0("#", strrep("x", 998), "\n"), 499)
  many <- paste0("User-agent: GTBot\nDisallow: /a", 1:20, "\n\n",
                 collapse = "")
  rows <- near_rows(paste0(many, "User-agent: Bingbto\nDisallow: /\n", filler),
                    per_line = TRUE)
  expect_identical(rows$severity, rep(c("warning", "info", "warning"),
                                      c(5L, 15L, 1L)))
})

test_that("both groups' rules are tried in turn", {
  body <- paste0(
    "User-agent: *\nDisallow: /\nAllow: /public/ab\n\n",
    "User-agent: GTBot\nDisallow: /\n",
    paste0("Disallow: /q", 10000001:10002000, "\n", collapse = "")
  )
  expect_closes(body, "GTBot", "GPTBot", "/public/ab")
})

test_that("a path a matcher gives up on leaves the file partly tried", {
  # Bing's core stops at 67 million compared bytes.
  body <- paste0("User-agent: Bingbto\nAllow: /", strrep("a", 20000),
                 "\nAllow: /*", strrep("a", 9000), "b\n")
  url <- paste0("https://example.com/", strrep("a", 20000))
  expect_identical(
    robots_evaluate_text_v1(sub("Bingbto", "bingbot", body, fixed = TRUE), url,
                            "bingbot", reader = "bing")$results$url_decision,
    NA_character_
  )
  full <- robots_validate_full(body)$diagnostics
  row <- full[full$code == "user_agent_near_miss", ]
  says(row, "No difference was found", "only part of it was tried")
})

test_that("with no limit the files are still read a few at a time", {
  filler <- strrep(paste0("#", strrep("x", 998), "\n"), 490)
  body <- paste0(strrep("User-agent: GTBot\nDisallow: /\n\n", 45L), filler)
  found <- near_asked(body, function(body) {
    d <- robots_validate_full(body, per_line = TRUE)$diagnostics
    d[d$code == "user_agent_near_miss", ]
  })
  expect_identical(found$row$severity, rep("warning", 45L))
  expect_lt(found$bytes, 2.1e7)
  expect_gt(found$bytes, 1e7)
})

test_that("each crawler's own reading of a path counts", {
  body <- paste0("User-agent: CCBot\nDisallow: /\n\n",
                 "User-agent: CCBo\nUser-agent: GTBot\nDisallow: /\n")
  expect_closes(body, "GTBot", "GPTBot", "/")
  expect_identical(decision(body, "CCBot", "/"), "disallow")
  rows <- near_rows(body)
  expect_identical(rows$severity, c("info", "warning"))
})

test_that("ClaudeBot's group is not stated beside a versioned name", {
  body <- paste0("User-agent: ClaudeBot/1.0\nAllow: /\n\n",
                 "User-agent: *\nDisallow: /\n\n",
                 "User-agent: ClaudBot\nDisallow: /a\n")
  row <- near_rows(body)
  expect_identical(row$line, 7L)
  expect_identical(row$severity, "info")
  says(row, "The file also names ClaudeBot with a version",
       "observed not to take as its name, so which group ClaudeBot gets is not",
       "`ClaudeBot`")
  # A warning without that line, or with another value after the name.
  alone <- "User-agent: ClaudBot\nDisallow: /a\n"
  expect_identical(near_rows(alone)$severity, "warning")
  other <- paste0("User-agent: ClaudeBot/x\nAllow: /\n\n", alone)
  expect_no_match(near_rows(other)$message, "with a version")
  # Claude-User is stated as before.
  body <- paste0("User-agent: Claude-User/1.0\nAllow: /\n\n",
                 "User-agent: ClaudeBot/1.0\nAllow: /\n\n",
                 "User-agent: ClaudeUsr\nDisallow: /a\n")
  row <- near_rows(body)
  says(row, "Claude-User gets the group naming `Claude-User` at line 1")
})

test_that("robots_validate_full() tries every path", {
  rules <- paste0("Disallow: /q", 1:1200, "\n", collapse = "")
  body <- paste0("User-agent: *\n", rules, "\nUser-agent: GTBot\n", rules,
                 "Disallow: /zzzzzzz\n")
  says(near_rows(body), "only part of it was tried")
  full <- robots_validate_full(body)$diagnostics
  row <- full[full$code == "user_agent_near_miss", ]
  expect_identical(row$severity, "warning")
  says(row, "It may fetch '/zzzzzzz' as written")
})

test_that("a long or empty value is no trouble", {
  expect_identical(nrow(near_one(strrep("a", 20000L))), 0L)
  expect_identical(nrow(near_one("")), 0L)
  # Only the separators are long; the value shown is cut.
  row <- near_one(paste0("GPT", strrep("-", 300L), "Bot"))
  expect_identical(nrow(row), 1L)
  expect_lt(nchar(row$message), 500L)
})

test_that("every misspelled line gets a row, each with its own group", {
  body <- paste0("User-agent: GTBot\nDisallow: /a\n\n",
                 "User-agent: GTBot\nAllow: /\n\n",
                 "User-agent: Bingbto\nDisallow: /c\n\n",
                 "User-agent: Yandex-Bot\nDisallow: /d\n")
  rows <- near_rows(body)
  expect_identical(rows$line, c(1L, 4L, 7L, 10L))
  expect_identical(rows$severity, c("warning", "info", "warning", "warning"))
  says(rows[1L, ], "'/a'")
  says(rows[3L, ], "'/c'")
  says(rows[4L, ], "'/d'")
})

test_that("an added name is a target, and is itself silent", {
  body <- near_body("ExampleShpBot")
  expect_identical(nrow(near_rows(body)), 0L)
  row <- near_rows(body, extra_crawlers = "ExampleShopBot")
  expect_identical(row$severity, "warning")
  says(row, "`ExampleShopBot`")
  named <- near_body("exampleshopbot")
  expect_identical(
    nrow(near_rows(named, extra_crawlers = "ExampleShopBot")), 0L
  )
  # One edit from GPTBot, but a name of its own once it is added.
  expect_identical(nrow(near_one("GTBot", extra_crawlers = "GTBot")), 0L)
  full <- robots_validate_full(body, extra_crawlers = "ExampleShopBot")
  expect_true("user_agent_near_miss" %in% full$diagnostics$code)
})

test_that("names that fold alike count once, the nearest one named", {
  extra <- c("Example-ShopBot", "Example-Shop-Bot")
  says(near_one("ExampleShopBot", extra_crawlers = extra),
       "misspelling of `Example-ShopBot`")
  says(near_one("ExampleShopBot", extra_crawlers = rev(extra)),
       "misspelling of `Example-ShopBot`")
  # A tie goes to the first listed.
  tied <- c("Example-Bot", "ExampleB-ot")
  says(near_one("ExampleBot", extra_crawlers = tied), "of `Example-Bot`")
  says(near_one("ExampleBot", extra_crawlers = rev(tied)),
       "of `ExampleB-ot`")
  says(near_one("Example_Shop-Bot", extra_crawlers = extra),
       "misspelling of `Example-Shop-Bot`")
  # Two names that fold differently: neither is meant for certain.
  apart <- c("ExampleCat", "ExampleCar")
  expect_identical(nrow(near_one("ExampleCab", extra_crawlers = apart)), 0L)
})

test_that("robots_validate_url() takes the added names too", {
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = near_body("ExampleShpBot"))
  })
  url <- "http://example.com/page"
  expect_false("user_agent_near_miss" %in%
                 robots_validate_url(url)$diagnostics$code)
  added <- robots_validate_url(url, extra_crawlers = "ExampleShopBot")
  expect_true("user_agent_near_miss" %in% added$diagnostics$code)
})

test_that("a redirect destination's file is checked for them too", {
  local_fake_ssrfr(fake_router(list(
    "http://example.com/robots.txt" = fake_moved("http://example.net/"),
    "http://example.net/" = fake_page("<html></html>"),
    "http://example.net/robots.txt" = fake_page(near_body("ExampleShpBot"))
  ))$handler)
  codes <- function(...) {
    robots_validate_url("http://example.com/page", destination_robots = TRUE,
                        ...)$destination_diagnostics$code
  }
  expect_false("user_agent_near_miss" %in% codes())
  expect_true("user_agent_near_miss" %in%
                codes(extra_crawlers = "ExampleShopBot"))
})

test_that("no added name, or a listed one, changes nothing", {
  body <- near_body("GTBot")
  plain <- robots_validate_text(body)
  for (extra in list(NULL, character(), "GPTBot", c("gptbot", "AI2BOT"))) {
    expect_identical(robots_validate_text(body, extra_crawlers = extra),
                     plain)
  }
  expect_identical(validate_extra_crawlers(c("ExampleBot", "examplebot")),
                   "ExampleBot")
})

test_that("a bad added name is refused, naming the argument", {
  local_no_fetch()
  bad <- list(NA_character_, "", c("ExampleBot", "Example Bot"), "Exämple",
              "ExampleBot/1.0", "123", "*", 1L, TRUE, list("ExampleBot"))
  for (extra in bad) {
    for (run in list(
      function() robots_validate_text("", extra_crawlers = extra),
      function() robots_validate_full("", extra_crawlers = extra),
      function() {
        robots_validate_url("http://example.com/", extra_crawlers = extra)
      }
    )) {
      expect_error(run(), "`extra_crawlers`", fixed = TRUE,
                   class = "robotstxtr_invalid_extra_crawlers")
    }
  }
})

test_that("a misspelled YandexAdditional gets no `*` group (#133)", {
  priv <- function(body) {
    robots_evaluate_text_v1(
      body, "https://example.com/priv", "YandexAdditionalBot", "yandex",
      "yandex"
    )$results$url_decision
  }
  body <- function(name) {
    paste0("User-agent: *\nDisallow: /priv\n\nUser-agent: ", name,
           "\nDisallow: /priv\n")
  }
  # The second name binds the crawler, `*` does not.
  expect_identical(priv(body("Yandex-Additional")), "allow")
  expect_identical(priv(body("YandexAdditional")), "disallow")
  d <- robots_validate_text(body("Yandex-Additional"))$diagnostics
  row <- d[d$code == "user_agent_near_miss", ]
  expect_identical(row$line, 4L)
  expect_identical(row$severity, "warning")
  expect_match(row$message, paste(
    "YandexAdditional gets no rules, as no group names it and it ignores",
    "`User-agent: *`. It may fetch '/priv' as written, and may not once the",
    "name is corrected. Write `YandexAdditional` if that crawler is meant."
  ), fixed = TRUE)
  adv_none(strsplit(body("Yandex-Additional"), "\n", fixed = TRUE)[[1L]],
           "user_agent_near_miss")
})
