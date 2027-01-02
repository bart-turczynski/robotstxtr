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
             "of this one; that can change which rules a crawler gets. This ",
             "report can lack rows that go by the names on this line, or that ",
             "count crawlers, so ",
             "validate the file again after the change.")
    } else {
      paste("This report can lack rows that go by the names on this line,",
            "or that count crawlers.")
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
    "GPTBot, gptbot, CCBot" = "GPTBot", "*,GPTBot,CCBot" = "",
    "GPTBot(AI),CCBot" = "GPTBot", "GPTBot,Grok Bot" = "GPTBot",
    "GPTBot (a \\) b), CCBot" = "GPTBot", "GPTBot (\\\\), CCBot" = "GPTBot",
    "GPTBot +https://a.test/a;b; CCBot" = "GPTBot",
    "Yahoo Slurp, Slurp, CCBot" = "Yahoo"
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
    "\u200bGPTBot, CCBot", "GPTBot, CC\u0411ot", "Yahoo Slurp, Slurp",
    "GPTBot https://example.com/docs;CCBot/index.html",
    "GPTBot https://example.com/docs,,CCBot",
    "GPTBot https://example.com/docs(x);CCBot/index.html",
    "GPTBot/1.0 +https://example.com/bots?names=A,CCBot",
    "GPTBot example.com/a;CCBot", "https://a.test/?x=GPTBot,CCBot",
    "GPTBot/1.0 (literal \\); CCBot is unrelated)"
  )
  for (value in single) {
    expect_no_match(c("", row(value)$message), "lists several", fixed = TRUE,
                    info = value)
  }
})

test_that("every name on the package's list counts, with or without spaces", {
  known <- crawler_token_list()$token
  # Two of them hold a period, as a host name does.
  expect_true(all(c("archive.org_bot", "bigsur.ai") %in% known))
  known <- setdiff(known, c("GPTBot", "CCBot"))
  for (form in c("GPTBot,CCBot,%s", "GPTBot, CCBot, %s", "GPTBot,%s",
                 "GPTBot/1.0;%s/2.0 (AI)", "%s,CCBot", "%s/1.0|CCBot")) {
    values <- sprintf(form, known)
    expect_identical(values[!user_agent_lists_names(values)], character(),
                     info = form)
  }
  for (value in c("GPTBot,CCBot,archive.org_bot", "GPTBot,bigsur.ai")) {
    body <- several_body(paste("User-agent:", value), "Disallow: /x")
    found <- robots_validate_text(body)
    expect_identical(found$documents$validation_status, "warning")
    expect_identical(found$diagnostics$message, several_message("GPTBot"))
    expect_identical(several_decisions(body, "GPTBot", "/x"),
                     c("disallow", "allow", "allow", "allow"))
    for (name in c("CCBot", "archive", "bigsur")) {
      expect_identical(several_decisions(body, name, "/x"), rep("allow", 4L),
                       info = name)
    }
  }
  # Such a name in a URL, and another text with a period, are no names.
  single <- c("GPTBot https://bigsur.ai/docs;CCBot", "GPTBot bigsur.ai/a;CCBot",
              "GPTBot https://bigsur.ai,CCBot", "GPTBot www.bigsur.ai;CCBot",
              "GPTBot bigsur.ai.example;CCBot", "GPTBot archive.org/x;CCBot",
              "GPTBot +https://archive.org_bot/?a=GPTBot,CCBot",
              "GPTBot bigsurxai/a;CCBot", "GPTBot example.com/a;bigsur.ai")
  expect_identical(single[user_agent_lists_names(single)], character())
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

test_that("a row that only the second reading gives stays out", {
  # It is false on Google's reading: a group names OAI-SearchBot, and one names
  # Claude-User. With other names on the line, the file does give it.
  only_second <- function(code, name, disallow) {
    star <- c("User-agent: *", paste("Disallow:", disallow))
    rows <- several_rows(several_body(paste0("User-agent: ", name, ", GPTBot"),
                                      "Disallow: /a", star))
    expect_false(code %in% rows$code, info = code)
    rows <- several_rows(several_body("User-agent: bbbbbb, bbb",
                                      "Disallow: /a", star))
    expect_true(code %in% rows$code, info = code)
  }
  only_second("wildcard_group_not_obeyed", "OAI-SearchBot", "/b")
  only_second("query_slash_encoded", "Claude-User", "/x?a=/b")
})

test_that("no row counts the line as a crawler", {
  gone <- function(text, ...) {
    body <- several_body(...)
    expect_true(any(grepl(text, several_unfiltered(body)$message,
                          fixed = TRUE)), info = text)
    expect_no_match(several_rows(body)$message, text, fixed = TRUE,
                    info = text)
  }
  for (value in c("*, GPTBot, CCBot", "360Spider, GPTBot", "GPTBot, CCBot")) {
    gone("and 1 more", paste0("User-agent: ", LETTERS[1:5]),
         paste("User-agent:", value), "Disallow: /x/")
  }
  # Bing's matcher reads no name, so Bingbot follows `*` there.
  gone("The crawlers this group names follow it",
       "User-agent: Googlebot, Bingbot", "Disallow: /", "Disallow:",
       "User-agent: *", "Disallow: /b/")
  gone("do not all name the same crawlers", "User-agent: FooBot",
       "Disallow: /a", "", "User-agent: FooBot", "User-agent: GPTBot, CCBot",
       "Disallow: /b")
})

test_that("a row that counts something else stays", {
  list_line <- c("User-agent: GPTBot, CCBot", "Disallow: /", "")
  # `text` stands in a row of the rest of the file, and that row stays.
  stays <- function(text, ...) {
    body <- several_body(list_line, ...)
    before <- several_unfiltered(body)$message
    at <- grep(text, before)
    expect_length(at, 1L)
    expect_true(before[at] %in% several_rows(body)$message, info = text)
  }
  numbered <- function(form, n) sprintf(form, seq_len(n))
  foo <- "User-agent: FooBot"
  stays("%4A' for 'J', and 2 more\\.", foo,
        "Disallow: /%41%42%43%44%45%46%47%48%49%4A%4B%4C")
  stays("and 1 more\\. This is a heuristic", foo,
        sprintf("Disallow: /%s", strrep("\u00c3\u00a9", 11L)))
  stays("^Googlebot obeys only this group.*, and 1 more\\.",
        "User-agent: Googlebot", "Disallow: /b", "", "User-agent: *",
        numbered("Disallow: /a%d", 11L))
  stays("line 9 blocks '/a5' but not '/a5[?]x=1' and 2 more\\.", foo,
        numbered("Disallow: /a%d$", 7L))
  stays("'/a5/' \\(line 9\\) and 2 more\\.", foo,
        numbered("Disallow: /a%d/", 7L))
  parameters <- numbered("Disallow: /*?a%d=", 8L)
  stays("lines 5, 6, 7, 8, 9 and 3 more", foo, parameters)
  stays("but not '/x[?]a5' and 3 more", foo, parameters)
})

test_that("counts of crawlers are told from other counts", {
  crawlers <- c(
    "This holds for 'A', 'B', 'C', 'D', 'E' and 1 more.",
    "It still blocks b, c, d, e, f and 2 more. The Disallow on line 15 loses",
    "for User-agent `a`, `b`, `c`, `d`, `e` and 2 more, except",
    "with `User-agent: A` (line 1), `User-agent: B` (line 2) and 1 more",
    "reads only a token from `A/1` (line 1), `B/1` (line 2) and 1 more",
    "the group on line 9 (a, b, c, d, e and 10 more).",
    "A and B (line 5); C (line 9); and 2 more groups",
    "`User-agent: A`, `User-agent: B` and 2 more User-agent lines, then",
    "matches '/ab' (line 5, for 'A', 'B', 'C', 'D' and 1 more) and 2 more.",
    "blocks '/a' but not '/a?x=1' and 1 more, for 'A', '/b' and 1 more.",
    "'A', 'B' and '*' and 1 more", "'A', 'B', 'Foo lines' and 1 more"
  )
  expect_identical(crawlers[!messages_count_crawlers(crawlers)], character())
  other <- c(
    "on lines 1, 2, 3, 4, 5 and 2 more (the first '/*?a=')",
    "the groups on lines 1, 2, 3, 4, 5 and 12 more)",
    "line 5 blocks '/a' but not '/a?x=1', line 6 blocks '/b' and 2 more.",
    "line 4 opens '/b/', line 7 opens '/e/' and 2 more.",
    "line 5 ('/a') matches '/ab' (line 6), line 7 ('/b') matches '/bc'",
    "line 5 ('/a') matches '/ab' (line 6, for 'A' and 'B') and 2 more.",
    "in its place: `Disallow: /a`, `Disallow: /b` and 2 more.",
    "`User-agent: A`, then `Disallow: /a`, `Allow: /b` and 2 more rules.",
    "the `Noindex` on line 7 and 5 more lines do not end a group",
    "Disallow: /a (line 1), and 3 more. A named group replaces",
    "U+200B first at byte 5, and 1 more.",
    "(UTF-8 D0 99, line byte 30), and 2 more distinct characters.",
    "stop at 100 rows per document; 96 more were not reported.",
    "The value holds 2 more directive keys after it.", "Nothing more.", "",
    "'GPTBot' and 'CCBot'"
  )
  expect_identical(other[messages_count_crawlers(other)], character())
})

test_that("a summary goes by all the rows that `per_line` gives", {
  # The first of twelve messages counts characters, and its row stays.
  twice <- function(text, more) {
    values <- c(strrep(text, 11L), rep(strrep(text, 2L), 11L))
    if (length(more)) values[[1L]] <- paste(more, collapse = "")
    several_body("User-agent: GPTBot, CCBot",
                 paste0("Disallow: /", values, seq_along(values)))
  }
  invisible <- intToUtf8(c(0x200B:0x200F, 0x202A:0x202E, 0x2060:0x2062),
                         multiple = TRUE)
  bodies <- list(rule_possible_mojibake = twice("\u00c3\u00a9", NULL),
                 rule_invisible_character = twice("\u200b", invisible))
  for (code in names(bodies)) {
    expect_match(several_unfiltered(bodies[[code]])$message, "and [13] more[.]",
                 all = FALSE)
    for (validate in list(robots_validate_text, robots_validate_full)) {
      rows <- validate(bodies[[code]], per_line = TRUE)$diagnostics
      expect_identical(rows$line[rows$code == code], 2:13, info = code)
      rows <- validate(bodies[[code]])$diagnostics
      expect_match(rows$message[rows$code == code],
                   paste("^Found on 12 lines: 2, 3, 4, 5, 6 and 7 more[.] Use",
                         "`per_line = TRUE` for a row for each finding[.]"),
                   info = code)
    }
  }
  # Past the limit, the last row kept says how many have none.
  body <- several_body("User-agent: GPTBot, CCBot",
                       sprintf("Disallow: /\u200b%d", 1:101))
  rows <- several_rows(body, per_line = TRUE)
  rows <- rows[rows$code == "rule_invisible_character", ]
  expect_identical(rows$line, 2:101)
  expect_match(rows$message[[100L]], "1 more were not reported.", fixed = TRUE)
  rows <- several_rows(body)
  expect_match(rows$message, paste("^Found on 101 lines: 2, 3, 4, 5, 6 and 96",
                                   "more[.] Use `per_line = TRUE` for a row",
                                   "for each of the first 100[.]"),
               all = FALSE)
})

test_that("the second reading changes the letters of the line's value only", {
  renamed <- function(text) {
    doc <- validation_document(charToRaw(text), charToRaw(text), FALSE, Inf)
    lines <- user_agent_list_lines(doc$groups$agents)$line
    rawToChar(user_agent_lists_renamed(doc, lines))
  }
  expect_identical(
    renamed(paste0("User-agent: GPTBot, CCBot # x\r\nDisallow: /x\r\n",
                   "user-agent : DotBot/1.0; CCBot (x)\n",
                   "User-agent: b, GPTBot\n")),
    paste0("User-agent: dddddd, ddddd # x\r\nDisallow: /x\r\n",
           "user-agent : ffffff/1.0; fffff (f)\n", "User-agent: c, cccccc\n")
  )
  # Every line gets its own letter, and when none is left, one it doesn't hold.
  values <- paste0(LETTERS, ", GPTBot")
  out <- renamed(several_body(paste("User-agent:", values)))
  first <- substr(strsplit(out, "\n", fixed = TRUE)[[1]], 13L, 13L)
  expect_identical(anyDuplicated(first[1:16]), 0L)
  expect_false(any(first == letters | first %in% c("g", "p", "t", "b", "o")))
  all <- paste0(paste(letters, collapse = ""), ", GPTBot")
  expect_match(renamed(several_body(paste("User-agent:", all))),
               "b{26}, b{6}")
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
  gone("ai_answers_blocked_training_open", "User-agent: CCBot, GPTBot",
       "Disallow: /", "", "User-agent: OAI-SearchBot", "Disallow: /")
  gone("ai_answers_blocked_training_open", "User-agent: CCBot, ClaudeBot",
       "Disallow: /", "", "User-agent: Claude-User", "Disallow: /")
  # Other rows may mention it: Claude-User does get the `*` group.
  rows <- several_rows(several_body("User-agent: CCBot, Claude-User, Bingbot",
                                    "Disalow: /x", "", "User-agent: *",
                                    "Disallow: /a/"))
  expect_match(rows$message[rows$code == "rule_slash_split"], "Claude-User")
  expect_match(rows$message[rows$code == "accepted_directive_typo"], "Bingbot")
})

test_that("the caution about Bingbot hides no row beside a list", {
  # bing_bare_note names Bingbot in rows that have nothing to do with it.
  code <- "ai_answers_blocked_training_open"
  for (later in c("Bingbot", "CCBot")) {
    d <- robots_validate_text(paste0(c(
      "User-agent: *", "Disallow: /a", "User-agent:",
      "User-agent: OAI-SearchBot", "Disallow: /",
      paste("User-agent: Foo,", later), "Disallow: /b"
    ), "\n", collapse = ""))$diagnostics
    expect_identical(d$line[d$code == code], 5L)
    expect_match(d$message[d$code == code], bing_bare_note, fixed = TRUE)
  }
  # When one rule blocks both companies, each gets the caution.
  body <- several_body("User-agent: *", "Disallow: /a", "User-agent:",
                       "User-agent: OAI-SearchBot", "User-agent: Claude-User",
                       "Disallow: /", "User-agent: Foo, Bingbot",
                       "Disallow: /b")
  rows <- several_rows(body)
  expect_identical(rows$line[rows$code == code], 6L)
  expect_match(rows$message[rows$code == code], "OpenAI")
  expect_match(rows$message[rows$code == code], "Anthropic")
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
  # How long the whole file is, nobody knows, so the row gives no advice.
  expect_identical(rows$message[rows$code == "user_agent_cut"],
                   several_message("GPTBot", advice = FALSE))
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
