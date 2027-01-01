# One User-agent line that lists several crawlers (#267): the warning, and the
# rows that are left out because they go by the names on the line.

skip_on_cran()

several_body <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

several_rows <- function(body, ...) {
  robots_validate_full(body, ...)$diagnostics
}

several_message <- function(token, advice = TRUE) {
  paste0(
    "One User-agent line holds one crawler's name, and this one lists several ",
    "names. Google's matcher reads ",
    if (nzchar(token)) sprintf("only `%s`", token) else "no name",
    " from it. ",
    if (advice) {
      paste0("To name each crawler, write a User-agent line for each in place ",
             "of this one; that can change which rules a crawler gets. Rows ",
             "that go by the names on this line are left out, so validate the ",
             "file again after the change.")
    } else {
      "Rows that go by the names on this line are left out."
    }
  )
}

# How each matcher answers for `token` on `path`, in the order Google, Bing,
# Yandex, RFC 9309.
several_decisions <- function(body, token, path) {
  vapply(c("google", "bing", "yandex", "rfc9309"), function(matcher) {
    robots_evaluate_text_v1(body, paste0("https://a.test", path), token,
                            matcher, matcher)$results$url_decision
  }, "", USE.NAMES = FALSE)
}

# `robots_validate_full()`'s rows without the filter: what the checks say where
# they take the line for one crawler's name.
several_unfiltered <- function(body) {
  testthat::local_mocked_bindings(
    rows_without_lists = function(rows, renamed, lists) rows,
    .package = "robotstxtr"
  )
  several_rows(body)
}

test_that("the cases that earlier versions got wrong draw the warning alone", {
  cases <- list(
    list(x = c("User-agent: Googlebot", "Disallow: /secret",
               "Allow: /secret/public", "User-agent: GPTBot, Googlebot-Image",
               "Disallow: /secret"), line = 4L, reads = "GPTBot"),
    list(x = c("User-agent: Bingbot", "User-agent: GPTBot",
               "User-agent: GPTBot, AdIdxBot", "Disallow: /secret"),
         line = 3L, reads = "GPTBot"),
    list(x = c("User-agent: Bingbot", "Host: a.example",
               "User-agent: Bingbot, GPTBot", "Disallow: /secret"),
         line = 3L, reads = "Bingbot"),
    list(x = c("User-agent: GPTBot, CCBot, FooBot", "User-agent: GPTBot",
               "User-agent: CCBot", "Disallow: /secret"),
         line = 1L, reads = "GPTBot"),
    list(x = c("User-agent: YandexBot/3.0", "Disallow: /x",
               "User-agent: GPTBot, YandexBot", "Disallow: /secret"),
         line = 3L, reads = "GPTBot"),
    list(x = c("User-agent: Googlebot", "Disallow: /secret",
               "User-agent: CCBot, Googlebot-Image", "Disallow: /new"),
         line = 3L, reads = "CCBot")
  )
  for (case in cases) {
    body <- several_body(case$x)
    found <- robots_validate_text(body)
    expect_identical(found$documents$validation_status, "warning")
    rows <- found$diagnostics
    on_line <- rows[rows$line %in% case$line, ]
    expect_identical(on_line$code, "user_agent_cut")
    expect_identical(on_line$severity, "warning")
    expect_identical(on_line$message, several_message(case$reads))
    # No other row speaks of the line, by its value or by its number.
    others <- rows$message[!rows$line %in% case$line]
    value <- sub("User-agent: ", "", case$x[[case$line]], fixed = TRUE)
    expect_no_match(c("", others), value, fixed = TRUE)
  }
})

test_that("the advice stays out where its lines could pass a size limit", {
  start <- several_body("User-agent: GPTBot, CCBot, FooBot, BarBot, BazBot",
                        "Disallow: /secret")
  # As many bytes as `size`, in comment lines.
  body <- function(size) {
    left <- size - nchar(start)
    paste0(start, strrep(paste0("#", strrep("x", 98L), "\n"), left %/% 100L),
           strrep("#", left %% 100L))
  }
  row <- function(size) {
    rows <- several_rows(body(size))
    rows$message[rows$code == "user_agent_cut"]
  }
  # Split, this file has 500,002 bytes, and Claude-User's fetcher refuses it.
  expect_identical(nchar(body(499958L)), 499958L)
  expect_identical(row(499958L), several_message("GPTBot", advice = FALSE))
  expect_identical(row(499000L), several_message("GPTBot"))
  # The lines of all such values count together.
  start <- several_body("User-agent: GPTBot, CCBot", "Disallow: /a",
                        "User-agent: FooBot, MJ12bot", "Disallow: /b")
  both <- function(...) {
    c(several_message("GPTBot", ...), several_message("FooBot", ...))
  }
  expect_identical(row(499918L), both())
  expect_identical(row(499919L), both(advice = FALSE))
})

test_that("only `,`, `;` and `|` outside parentheses separate names", {
  row <- function(value) {
    rows <- several_rows(several_body(paste("User-agent:", value),
                                      "Disallow: /x"))
    rows[rows$code == "user_agent_cut", ]
  }
  lists <- c(
    "360Spider, GPTBot" = "", "FooBot, MJ12bot" = "FooBot",
    "GPTBot, Grok Bot" = "GPTBot",
    "Mediapartners-Google*, GPTBot" = "Mediapartners-Google",
    "GPTBot, Mediapartners-Google*" = "GPTBot",
    "GPTBot/1.0, CCBot/2.0" = "GPTBot",
    "Googlebot/2.1, CCBot (x)" = "Googlebot",
    "GPTBot, CCBot (AI)" = "GPTBot", "GPTBot, CCBot(AI)" = "GPTBot",
    "GPTBot, CCBot www.a.test" = "GPTBot", "GPTBot, FooBot, CCBot" = "GPTBot",
    "GPTBot (a; b), CCBot (c | d)" = "GPTBot",
    "GPTBot (a (b, c)), CCBot" = "GPTBot", "GPTBot (a)), CCBot" = "GPTBot",
    "*, GPTBot, CCBot" = "", "Foo Bot, GPTBot" = "Foo",
    "GPTBot, Google Bot" = "GPTBot", "GPTBot,\tCCBot" = "GPTBot",
    "archive.org_bot/1.0, CCBot" = "archive", ", GPTBot, CCBot" = "",
    "GPTBot, gptbot, CCBot" = "GPTBot"
  )
  for (by in c(",", ", ", ";", "; ", "|", " | ")) {
    lists[paste0("GPTBot", by, "ccBOT")] <- "GPTBot"
    lists[paste0("GPTBot/1.0", by, "CCBot/2.0 (AI)")] <- "GPTBot"
  }
  for (value in names(lists)) {
    got <- row(value)
    expect_identical(got$severity, "warning", info = value)
    expect_identical(got$message, several_message(lists[[value]]), info = value)
    # Google's matcher reads that name, and no matcher reads another one.
    body <- several_body(paste("User-agent:", value), "Disallow: /")
    for (name in c("GPTBot", "CCBot", "Googlebot", "FooBot", "Foo", "archive",
                   "Mediapartners-Google")) {
      reads <- several_decisions(body, name, "/") == "disallow"
      expect_identical(reads, c(name == lists[[value]], FALSE, FALSE, FALSE),
                       info = paste(value, name))
    }
  }
  single <- c(
    "GPTBot, gptbot", "GPTBot/1.0, GPTBot/2.0", "GrokBot, Grok Bot",
    "Yandex, YandexBot", "YandexAdditional, YandexAdditionalBot",
    "Googlebot-Image, Googlebot Image", "Claude, ClaudeBot",
    "GPTBot CCBot", "GPTBot/CCBot", "Googlebot/2.1", "Foo Bot", "Yahoo Slurp",
    "GPTBot, FooBot", "GPTBot, NotCCBot", "GPTBot CCBotExtra",
    "GPTBot, CCBotExtra", "GPTBot, CCBot-Extra", "GPTBot # CCBot",
    "GPTBot # , CCBot", "GPTBot (see CCBot)", "GPTBot (see CCBot; Bingbot)",
    "www.example.com/CCBot", "GPTBot www.example.com/CCBot",
    "GPTBot WWW.EXAMPLE.COM/CCBOT", "GPTBot, www.example.com/CCBot",
    "www.example.com, CCBot", "GPTBot +http:/example.com/CCBot",
    "GPTBot https://example.com/CCBot", "Foo/Bingbot (+https://example.com)",
    "Foo/CCBot (x)", "Mozilla/5.0 (compatible; Googlebot/2.1; CCBot)",
    "Mozilla/5.0 (compatible; Googlebot/2.1, CCBot", "Mozilla/5.0, Googlebot",
    "compatible; Googlebot/2.1; +http://www.google.com/bot.html",
    "GPTBot,", ",GPTBot", "GPTBot, *", "*, GPTBot", "GPTBot, CCBot\u00a0",
    "\u200bGPTBot, CCBot", "GPTBot, CC\u0411ot"
  )
  for (value in single) {
    expect_no_match(c("", row(value)$message), "lists several", fixed = TRUE,
                    info = value)
  }
})

test_that("the names count in any shape of line that Google reads", {
  says <- function(bytes, token = "GPTBot") {
    rows <- several_rows(bytes)
    rows <- rows[rows$code == "user_agent_cut", ]
    expect_identical(rows$message, several_message(token))
  }
  says("User-agent: GPTBot, CCBot")
  says("User-agent: GPTBot, CCBot\r\nDisallow: /x/\r\n")
  says("\rUser-agent: GPTBot, CCBot # all\rDisallow: /x/\r")
  says("  user-agent  :  GPTBot, CCBot  \nDisallow: /x/\n")
  says("User-agent GPTBot,CCBot\nDisallow: /x/\n")
  says("  UserAgent GPTBot,CCBot\nDisallow: /x/\n")
  says(c(utf8_bom, charToRaw("User-agent: GPTBot, CCBot\nDisallow: /x/\n")))
  says(c(charToRaw("User-agent: GPTBot, CCBot"), as.raw(0),
         charToRaw(", Bingbot\nDisallow: /x/\n")))
  odd <- c(charToRaw("User-agent: GPTBot, CCBot ("), as.raw(0xff),
           charToRaw(")\nDisallow: /x/\n"))
  says(odd)
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old))
  Sys.setlocale("LC_CTYPE", "C")
  says(odd)
})

test_that("a look-alike character is still named beside the warning", {
  rows <- several_rows(several_body("User-agent: GPTBot, CCBot, Bing\u00a0bot",
                                    "Disallow: /x"))
  message <- rows$message[rows$code == "user_agent_cut"]
  expect_true(startsWith(message, several_message("GPTBot")))
  expect_match(message, "U+00A0", fixed = TRUE)
})

test_that("a row that takes the list for one crawler is left out", {
  # Each file, and the code of a row that is false for the later name.
  star <- c("User-agent: *", "Disallow: /b")
  false_rows <- list(
    wildcard_disallows_not_inherited =
      c("User-agent: Googlebot, Bingbot", "Disallow: /a", star),
    wildcard_rules_not_inherited =
      c("User-agent: GPTBot, CCBot", "Disallow: /", "User-agent: *",
        "Allow: /b"),
    allow_reopens_wildcard_disallow =
      c("User-agent: ClaudeBot, CCBot", "Disallow: /b", "Allow: /b/x", star),
    rule_slash_split =
      c("User-agent: FooBot", "User-agent: GPTBot, CCBot", "Disallow: /x/"),
    rule_end_anchor_query =
      c("User-agent: GPTBot, CCBot", "User-agent: FooBot", "Disallow: /x$"),
    rule_render_resource_blocked =
      c("User-agent: GPTBot, CCBot", "User-agent: FooBot", "Disallow: /*.js"),
    rule_query_parameter_valueless =
      c("User-agent: GPTBot, CCBot", "User-agent: FooBot", "Disallow: /*?a="),
    user_agent_joined_across_blank =
      c("User-agent: GPTBot, CCBot", "", "User-agent: FooBot", "Disallow: /x"),
    user_agent_joined_across_directive =
      c("User-agent: GPTBot, CCBot", "Crawl-delay: 5", "User-agent: FooBot",
        "Disallow: /x"),
    empty_disallow_with_full_block =
      c("User-agent: GPTBot, CCBot", "Disallow: /", "Disallow:"),
    rsl_license_directive =
      c("User-agent: GPTBot, CCBot", "License: https://a.test/l",
        "Disallow: /x"),
    unsupported_directive =
      c("User-agent: GPTBot, CCBot", "Crawl-delay: 5", "Disallow: /x"),
    duplicate_rule =
      c("User-agent: GPTBot", "Disallow: /x", "User-agent: GPTBot, CCBot",
        "Disallow: /x")
  )
  for (code in names(false_rows)) {
    body <- several_body(false_rows[[code]])
    before <- several_unfiltered(body)
    value <- sub("^User-agent: ", "",
                 grep(", ", false_rows[[code]], fixed = TRUE, value = TRUE))
    expect_true(any(before$code == code & grepl(value, before$message,
                                                fixed = TRUE)), info = code)
    after <- several_rows(body)
    expect_false(code %in% after$code, info = code)
    expect_no_match(after$message, value, fixed = TRUE, info = code)
    # What is left was said before.
    expect_true(all(do.call(paste, after) %in% do.call(paste, before)),
                info = code)
  }
})

test_that("a row that rests on the name Google reads is left out too", {
  # Without the name there would be other rows, which are false on Google's
  # reading: a group names OAI-SearchBot, and one names Claude-User.
  rows <- several_rows(several_body("User-agent: OAI-SearchBot, GPTBot",
                                    "Disallow: /a", "User-agent: *",
                                    "Disallow: /b"))
  expect_false("wildcard_group_not_obeyed" %in% rows$code)
  rows <- several_rows(several_body("User-agent: Claude-User, GPTBot",
                                    "Disallow: /a", "User-agent: *",
                                    "Disallow: /x?a=/b"))
  expect_false("query_slash_encoded" %in% rows$code)
})

test_that("no row sends Bingbot to `*` where Bing's matcher reads the line", {
  for (value in c("bingbot/2.0, GPTBot", "Bingbot | GPTBot")) {
    body <- several_body(paste("User-agent:", value), "Disallow: /x", "",
                         "User-agent: Bignbot", "Disallow: /y", "",
                         "User-agent: *", "Disallow: /")
    expect_identical(several_decisions(body, "bingbot", "/x"),
                     c("disallow", "disallow", "disallow", "disallow"))
    expect_identical(several_decisions(body, "bingbot", "/z"),
                     c("allow", "allow", "disallow", "disallow"))
    rows <- several_rows(body)
    expect_identical(rows$message[which(rows$line == 1L)],
                     several_message(sub("[/ ].*$", "", value)))
    # The checks do say which group it gets, and that goes by the line.
    gets <- "bingbot gets"
    expect_true(any(grepl(gets, several_unfiltered(body)$message)))
    expect_no_match(rows$message, gets, ignore.case = TRUE)
  }
})

test_that("no row speaks of a later name as one the file lacks", {
  # Right, as nothing reads that name there, but no help next to the line.
  gone <- function(code, ...) {
    body <- several_body(...)
    expect_true(code %in% several_unfiltered(body)$code, info = code)
    expect_false(code %in% several_rows(body)$code, info = code)
  }
  gone("agent_family_partial", "User-agent: CCBot, ChatGPT-User",
       "Disallow: /x", "", "User-agent: GPTBot", "Disallow: /")
  gone("named_group_not_obeyed", "User-agent: CCBot, OAI SearchBot/1.0",
       "Disallow: /x", "", "User-agent: ChatGPT-User", "Disallow: /")
  gone("wildcard_group_not_obeyed", "User-agent: CCBot, adsbot-google",
       "Disallow: /x", "", "User-agent: *", "Disallow: /")
  # Other rows may mention it: Claude-User does get the `*` group.
  rows <- several_rows(several_body("User-agent: CCBot, Claude-User, Bingbot",
                                    "Disalow: /x", "", "User-agent: *",
                                    "Disallow: /a/"))
  expect_match(rows$message[rows$code == "rule_slash_split"], "Claude-User")
  expect_match(rows$message[rows$code == "accepted_directive_typo"], "Bingbot")
})

test_that("rows that don't go by the names stay as they are", {
  body <- several_body(
    "User-agent: Googlebot, Bingbot", "Disallow: /x/", "Disalow: /y", "",
    "User-agent: FooBot/1.0", "Disallow: /x y", "",
    "User-agent: BarBot", "Disallow: /a/", "Disallow: /*.js", "",
    "User-agent: *", "Disallow: /a/", "Disallow: /*.js", "Foo: 1",
    "Sitemap: /s.xml"
  )
  before <- several_unfiltered(body)
  after <- several_rows(body)
  key <- function(rows) paste(rows$line, rows$code, rows$message)
  gone <- before[!key(before) %in% key(after), ]
  expect_setequal(gone$code, "wildcard_disallows_not_inherited")
  expect_true(all(c("rule_slash_split", "rule_inner_whitespace",
                    "unknown_directive", "invalid_sitemap_url",
                    "rule_render_resource_blocked") %in% after$code))
  # The other cut line keeps its row, and that counts the list as a cut line.
  other <- after[after$line == 5L & after$code == "user_agent_cut", ]
  expect_match(other$message, "and 1 other cut User-agent line of this file")
})

test_that("two such lines, many of them and a long report are no trouble", {
  lines <- unlist(lapply(seq_len(25L), function(k) {
    c("User-agent: GPTBot, CCBot", paste0("Disallow: /", k, "/"))
  }))
  body <- several_body(lines, "User-agent: *", "Disallow: /b")
  rows <- several_rows(body, per_line = TRUE)
  lists <- rows[rows$code == "user_agent_cut", ]
  expect_identical(lists$line, seq(1L, 49L, by = 2L))
  expect_identical(unique(lists$message), several_message("GPTBot"))
  expect_no_match(rows$message, "GPTBot, CCBot", fixed = TRUE)
  # By default, one row stands for them.
  rows <- several_rows(body)
  expect_identical(sum(rows$code == "user_agent_cut"), 1L)
  found <- robots_validate_text(body)$documents
  expect_identical(found$validation_status, "warning")
  expect_identical(found$user_agent_directives, 26L)
})

test_that("a line past Google's window keeps the file's rows", {
  long <- strrep(paste0("#", strrep("x", 998L), "\n"), 513L)
  body <- several_body(paste0("User-agent: *\nDisallow: /b\n", long,
                              "User-agent: GPTBot, CCBot"), "Disallow: /a")
  rows <- several_rows(body)
  expect_false("user_agent_cut" %in% rows$code)
  # Inside it, the line counts, however long the file is.
  body <- several_body("User-agent: GPTBot, CCBot", "Disallow: /a",
                       paste0("User-agent: *\nDisallow: /b\n", long))
  rows <- several_rows(body)
  expect_identical(rows$message[rows$code == "user_agent_cut"],
                   several_message("GPTBot", advice = FALSE))
  expect_false("wildcard_disallows_not_inherited" %in% rows$code)
})

test_that("a body cut at max_bytes draws the warning too", {
  body <- charToRaw(several_body("User-agent: GPTBot, CCBot", "Disallow: /a",
                                 "User-agent: *", "Disallow: /b"))
  found <- validate_document_bytes(body, "s", "fetched", max_bytes = 62L,
                                   body_truncated = TRUE)
  rows <- found$diagnostics
  expect_identical(rows$message[rows$code == "user_agent_cut"],
                   several_message("GPTBot"))
  expect_true("body_truncated" %in% rows$code)
})

test_that("the note that a check stopped stays", {
  paths <- paste0("Disallow: /", seq_len(300L), "x$")
  body <- charToRaw(several_body("User-agent: GPTBot, CCBot",
                                 "User-agent: FooBot", paths,
                                 "User-agent: GPTBot", paths))
  rows <- validate_document_bytes(body, "s", "supplied", budget = 2000,
                                  per_line = TRUE)$diagnostics
  expect_true("rule_check_stopped" %in% rows$code)
  expect_true("user_agent_cut" %in% rows$code)
  expect_no_match(rows$message, "GPTBot, CCBot", fixed = TRUE)
})
