# user_agent_near_miss: a User-agent value that misspells a listed crawler.
# The matching and severity rules are the owner's, in
# design/crawler-token-list.md ("How the check uses it"). Every claim that a
# crawler may or may not fetch a path is checked with
# robots_evaluate_text_v1(), never read off the validator.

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
  says(row, "`User-agent: *` group at line 1", "no path this group disallows")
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
    "GPTBot 1", "GPTBot*", "GPTBot+", "GPTBot/", "GTBotAllow: /",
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
    cyrillic = charToRaw("Gоoglebot-Imag"),
    soft_hyphen = charToRaw("GT­Bot"),
    letter = charToRaw("GPTBöt")
  )
  for (name in names(bytes)) {
    body <- c(charToRaw("User-agent: "), bytes[[name]],
              charToRaw("\nDisallow: /\n"))
    expect_identical(nrow(near_rows(body)), 0L, label = name)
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
  says(row, "`Claude-Web`", "that allows '/'", "retired name")
})

test_that("a crawler falls back to its parent's group before `*`", {
  body <- paste0("User-agent: Googlebot\nDisallow: /a\n\n",
                 "User-agent: Googlebot-Imag\nDisallow: /b\n\n",
                 "User-agent: *\nDisallow: /\n")
  row <- near_rows(body)
  expect_identical(row$severity, "warning")
  says(row, "the group naming `Googlebot` at line 1", "that allows '/b'")
  expect_identical(decision(body, "Googlebot-Image", c("/a", "/b")),
                   c("disallow", "allow"))

  # Google reads `Googlebot Image` as `Googlebot`, the parent.
  body <- near_body("Googlebot Image")
  row <- near_rows(body)
  expect_identical(row$severity, "info")
  says(row, "still gets this group")
  expect_identical(decision(body, "Googlebot-Image", "/b"), "disallow")

  yandex <- paste0("User-agent: Yandex\nDisallow: /a\n\n",
                   "User-agent: YandexImage\nDisallow: /b\n")
  says(near_rows(yandex), "naming `Yandex` at line 1, as Yandex documents")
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
  says(row, "GPTBot still gets this group")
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
  expect_identical(row$severity, "warning")
  says(row, "no group names `OAI-SearchBot`", "would not bind it either")
  expect_identical(decision(body, "ChatGPT-User", "/", "chatgpt"), "allow")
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
  says(row, "this group disallows nothing")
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

test_that("a NUL ends the value, on Google's reading", {
  body <- c(charToRaw("User-agent: GTBot"), as.raw(0),
            charToRaw("x\nDisallow: /\n"))
  row <- near_rows(body)
  expect_identical(nrow(row), 1L)
  says(row, "'GTBot'", "ends each line at its first NUL")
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
  expect_identical(decision(body, "GPTBot", "/a"), "allow")
  # Bing's core has no such window.
  body <- late("Bingbto")
  expect_identical(near_rows(body)$severity, "info")
  expect_identical(decision(body, "bingbot", "/a", "bing"), "disallow")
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
