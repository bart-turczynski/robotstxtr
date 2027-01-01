# One row for each rule of the four matchers, on a file as small as the rule
# allows: a matcher that breaks the rule answers its row wrong. The answers
# come from design/engine-disagreements.md (its classes),
# design/reserved-escapes.md and design/rfc9309-matcher.md section 4, and never
# from a run. dev/matcher-faults/ breaks the rules one by one to check this.
#
# Google's index-page rule has its rows in tests/spec/compliance.jsonl (#206),
# most with Yandex's answer.

skip_on_cran()

# In a body, `|` ends a line and `<me>` stands for the crawler's own
# name.
mr_agents <- data.frame(
  reader = c("google", "bing", "yandex", "rfc9309"),
  token = c("FooBot", "bingbot", "YandexBot", "FooBot"),
  name = c("FooBot", "bingbot", "Yandex", "FooBot")
)

mr_bytes <- function(body, name) {
  if (is.raw(body)) return(body)
  body <- gsub("<me>", name, enc2utf8(body), fixed = TRUE)
  charToRaw(paste0(gsub("|", "\n", body, fixed = TRUE), "\n"))
}

mr_rows <- function(body, path, reader, token = NULL) {
  agent <- mr_agents[mr_agents$reader == reader, ]
  robots_evaluate_text_v1(
    mr_bytes(body, agent$name), paste0("https://example.com", path),
    if (is.null(token)) agent$token else token,
    reader = reader, url_normalization = "none"
  )$results
}

mr_upper <- function(x) {
  chartr(paste(letters, collapse = ""), paste(LETTERS, collapse = ""), x)
}

mr_letter <- function(rows) {
  unname(c(disallow = "D", allow = "A")[rows$url_decision])
}

# Each argument is c(body, path, answers): a letter for google, bing, yandex
# and rfc9309, `D` for disallow, `A` for allow and `.` for not asked here.
mr_check <- function(..., star = FALSE) {
  for (case in list(...)) {
    body <- if (star) paste0("User-agent: *|", case[[1L]]) else case[[1L]]
    want <- strsplit(case[[3L]], "", fixed = TRUE)[[1L]]
    ask <- want != "."
    got <- want
    got[ask] <- vapply(mr_agents$reader[ask], function(reader) {
      mr_letter(mr_rows(body, case[[2L]], reader))
    }, "")
    expect_identical(paste(got, collapse = ""), case[[3L]],
                     info = paste(body, "on", case[[2L]]))
  }
}

test_that("a rule matches from the start of the path, by its own case", {
  mr_check(
    star = TRUE,
    c("Disallow: /a", "/a", "DDDD"),
    c("Disallow: /a", "/ab", "DDDD"),
    c("Disallow: /a", "/b/a", "AAAA"),
    c("Disallow: /A", "/a", "AAAA"),
    c("Disallow: /a?x", "/a?xy", "DDDD"),
    c("Disallow: /a?x", "/a", "AAAA"),
    c("Disallow: *.pdf", "/x.pdf", "DDDD"),
    c("Disallow:", "/a", "AAAA"),
    c("Allow:|Disallow: /", "/a", "DDDD")
  )
})

test_that("`*` matches any run and a final `$` ends the match", {
  mr_check(
    star = TRUE,
    c("Disallow: /a*b", "/ab", "DDDD"),
    c("Disallow: /a*b", "/axb", "DDDD"),
    c("Disallow: /a*b", "/a/x/b", "DDDD"),
    c("Disallow: /a*b", "/ax", "AAAA"),
    # A later start can match where the first one fails.
    c("Disallow: /*aab", "/aaab", "DDDD"),
    c("Disallow: /*.php$", "/a.php/b.php", "DDDD"),
    # The texts between stars follow each other and share no byte.
    c("Disallow: /*b*a", "/ab", "AAAA"),
    c("Disallow: /ab*b$", "/ab", "AAAA"),
    c("Disallow: /ab*b$", "/abb", "DDDD"),
    c("Disallow: /a$", "/a", "DDDD"),
    c("Disallow: /a$", "/ab", "AAAA"),
    c("Disallow: /a$", "/a?x", "AAAA"),
    c("Disallow: /a*$", "/abc", "DDDD"),
    # rfc9309 reads an inner `$` as an end: see `inner_dollar` below.
    c("Disallow: /a$b", "/a$bc", "DDD."),
    c("Disallow: /a$b", "/a", "AAA.")
  )
})

test_that("the longest rule wins, and a tie allows", {
  for (name in c("*", "<me>")) {
    group <- function(rules) paste0("User-agent: ", name, "|", rules)
    mr_check(
      c(group("Disallow: /a|Allow: /ab"), "/ab", "AAAA"),
      c(group("Disallow: /abc|Allow: /ab|Disallow: /a"), "/abc", "DDDD"),
      c(group("Allow: /abc|Disallow: /ab|Allow: /a"), "/abc", "AAAA"),
      c(group("Disallow: /a|Allow: /a"), "/a", "AAAA"),
      c(group("Allow: /a|Disallow: /a"), "/a", "AAAA"),
      # Class 10: Yandex counts neither a `*` nor a final `$`, so this ties.
      c(group("Allow: /ab|Disallow: /ab*"), "/ab", "DDA."),
      c(group("Allow: /ab|Disallow: /ab$"), "/ab", "DDA.")
    )
  }
})

test_that("on Yandex an Allow of an index page does not open its folder", {
  # design/tester-shape-coverage.md: its tester prohibited `/` on 2026-07-12.
  for (name in c("*", "<me>")) {
    mr_check(c(paste0("User-agent: ", name, "|Disallow: /|Allow: /index.html"),
               "/", "..D."))
  }
})

test_that("of two rules that count the same, the first is reported", {
  first <- list(google = "/ab", bing = "/ab", yandex = "/a", rfc9309 = "/a")
  for (reader in names(first)) {
    body <- paste0("User-agent: *|Disallow: /a*|Disallow: ", first[[reader]])
    row <- mr_rows(body, "/ab", reader)
    expect_identical(row$matched_line, 2L, info = reader)
  }
})

test_that("a line ends at a CR, an LF or both, and `#` starts a comment", {
  mr_check(
    c("User-agent: *\rDisallow: /a\r", "/a", "DDDD"),
    c("User-agent: * # all|Disallow: /a # x", "/a", "DDDD"),
    c("User-agent: *|Disallow: /a#b", "/a", "DDDD"),
    c("User-agent: *|# Disallow: /a", "/a", "AAAA")
  )
  # Class 7: CR CR LF is two line ends, so the rule is line 3.
  for (reader in mr_agents$reader) {
    row <- mr_rows("User-agent: *\r\r|Disallow: /a\r\r", "/a", reader)
    expect_identical(row$matched_line, 3L, info = reader)
  }
  # A CRLF is one line end, and a blank line counts.
  for (reader in mr_agents$reader) {
    row <- mr_rows("User-agent: *\r||\r|Disallow: /a\r", "/a", reader)
    expect_identical(row$matched_line, 4L, info = reader)
  }
})

test_that("blanks and letter case around a key don't count", {
  mr_check(
    c("USER-AGENT: *|DISALLOW: /a", "/a", "DDDD"),
    c("User-agent : *|Disallow : /a", "/a", "DDDD"),
    c("User-agent:\t*|Disallow:\t/a", "/a", "DDDD"),
    c("User-agent: *|\tDisallow: /a", "/a", "DDDD"),
    c("User-agent: *|Disallow: /a$\t", "/a", "DDDD"),
    # Class 2: a byte-order mark before the first key.
    c("\ufeffUser-agent: *|Disallow: /a", "/a", "DADD")
  )
  # A vertical tab and a form feed are blanks for Google alone.
  for (blank in c("\v", "\f")) {
    row <- mr_rows(paste0("User-agent: *|Disallow: /a", blank), "/a", "google")
    expect_identical(row$url_decision, "disallow")
  }
})

test_that("Google reads a longer key by its start, Yandex a key as a whole", {
  # Classes 13 and 14. Bing obeys these spellings, as its tester does.
  mr_check(
    star = TRUE,
    c("Disallowed: /a", "/a", "DDAA"),
    c("DisallowAITraining: /a", "/a", "DDAA"),
    c("Disallow: /|Allowed: /a", "/a", "AADD"),
    c("Disallow /a", "/a", "DDAA"),
    c("Disallow /a b", "/a", "A.AA"),
    c("Disallow /a b", "/a b", "A.AA")
  )
  mr_check(c("User-agents: *|Disallow: /a", "/a", "DDAA"))
  # Google's own misspellings.
  for (key in c("dissallow", "dissalow", "disalow", "diasllow", "disallaw")) {
    row <- mr_rows(paste0("User-agent: *|", key, ": /a"), "/a", "google")
    expect_identical(row$url_decision, "disallow", info = key)
  }
  for (key in c("useragent", "user agent")) {
    row <- mr_rows(paste0(key, ": *|Disallow: /a"), "/a", "google")
    expect_identical(row$url_decision, "disallow", info = key)
  }
})

test_that("a crawler's own groups are one, and hide the `*` groups", {
  mr_check(
    c("User-agent: *|Disallow: /a||User-agent: *|Disallow: /b", "/a", "DDDD"),
    c("User-agent: *|Disallow: /a||User-agent: *|Disallow: /b", "/b", "DDDD"),
    c("User-agent: *|Allow: /||User-agent: *|Disallow: /b", "/b", "DDDD"),
    c("User-agent: <me>|Disallow: /a||User-agent: <me>|Disallow: /b",
      "/a", "DDDD"),
    c("User-agent: <me>|Disallow: /a||User-agent: <me>|Disallow: /b",
      "/b", "DDDD"),
    c("User-agent: *|Disallow: /a|User-agent: <me>|Disallow: /b", "/a", "AAAA"),
    c("User-agent: *|Disallow: /a|User-agent: <me>", "/a", "AAAA"),
    c("Disallow: /a|User-agent: *|Disallow: /b", "/a", "AAAA"),
    c("Allow: /a|User-agent: *|Disallow: /", "/a", "DDDD")
  )
})

test_that("what stands between two User-agent lines ends the list or not", {
  # Class 1. Blocked means that both crawlers share the rule.
  between <- function(line) {
    paste0("User-agent: <me>|", line, "|User-agent: Other|Disallow: /a")
  }
  mr_check(
    c("User-agent: <me>|User-agent: Other|Disallow: /a", "/a", "DDDD"),
    c(between("Disallow: /b"), "/a", "AAAA"),
    c(between("Allow: /b"), "/a", "AAAA"),
    c(between(""), "/a", "DDAD"),
    c(between("# x"), "/a", "DDAD"),
    c(between("Sitemap: https://example.com/s.xml"), "/a", "DAAD"),
    c(between("Crawl-delay: 5"), "/a", "DAAD"),
    c(between("Clean-param: x /"), "/a", "DAAD"),
    c(between("Foo: bar"), "/a", "DAAD"),
    # Class 1b: the same for a `*` list before a policy token.
    c(paste0("User-agent: *|Content-Signal: ai-train=no|",
             "User-agent: __usage_ai-training|Disallow: /"), "/", "DAAD"),
    # The group itself goes on.
    c("User-agent: <me>||Disallow: /a", "/a", "DDDD"),
    c("User-agent: <me>|Crawl-delay: 5|Disallow: /a", "/a", "DDDD")
  )
})

test_that("a name matches in any case, and Google cuts it to its token", {
  mr_check(
    c("User-agent: *x|Disallow: /a", "/a", "AAA."),
    c("User-agent: * x|Disallow: /a", "/a", "D..."),
    # Class 3.
    c("User-agent: <me>/2.1|Disallow: /a", "/a", "DD.."),
    c("User-agent: <me> x|Disallow: /a", "/a", "DD.."),
    c("User-agent: <me>-x|Disallow: /a", "/a", "AA.A")
  )
  for (reader in mr_agents$reader) {
    agent <- mr_agents[mr_agents$reader == reader, ]
    for (name in c(ascii_lower(agent$name), mr_upper(agent$name))) {
      body <- paste0("User-agent: ", name, "|Disallow: /a")
      expect_identical(mr_letter(mr_rows(body, "/a", reader)), "D",
                       info = name)
    }
  }
  for (reader in c("google", "rfc9309")) {
    for (name in c("Foo-Bot", "Foo_Bot")) {
      body <- paste0("User-agent: ", name, "|Disallow: /a")
      got <- c(mr_letter(mr_rows(body, "/a", reader, name)),
               mr_letter(mr_rows(body, "/a", reader, "Foo")))
      expect_identical(got, c("D", "A"), info = paste(reader, name))
    }
  }
})

# --- Rules of one engine alone ------------------------------------------------

# The answers of one matcher to the `lines`, each put into `body` for `<line>`.
mr_each <- function(body, lines, path, reader, token = NULL) {
  got <- vapply(lines, function(line) {
    text <- sub("<line>", line, body, fixed = TRUE)
    mr_letter(mr_rows(text, path, reader, token))
  }, "")
  split(lines, factor(got, c("D", "A")))
}

test_that("Google skips a part of a byte-order mark and cuts a line at a NUL", {
  body <- c(as.raw(c(0xef, 0xbb)), charToRaw("User-agent: *\nDisallow: /a\n"))
  expect_identical(mr_letter(mr_rows(body, "/a", "google")), "D")
  body <- c(charToRaw("User-agent: *\nDisallow: /a"), as.raw(0L),
            charToRaw("b\n"))
  expect_identical(mr_letter(mr_rows(body, "/ac", "google")), "D")
})

test_that("Bing: what ends a list of names, beyond the lines above", {
  body <- "User-agent: <me>|<line>|User-agent: Other|Disallow: /a"
  shared <- c("User-agent:", "Foobar", "Disallow x", ": x", "F\u00f6o: x")
  ended <- c("Foobar baz", "Crawl-delay 5")
  expect_identical(mr_each(body, c(shared, ended), "/a", "bing"),
                   list(D = shared, A = ended))
})

test_that("Bing obeys the listed spellings, as listed, for its own crawlers", {
  body <- "User-agent: <me>|<line>|"
  obeyed <- c("Disalow: /a", "Disallow-extra: /a", "Dissallow: /a",
              "Dissalow: /a", "Disallaw: /a", "Disalowed: /a",
              "Disallawx: /a", "Disaloww: /a", "Disallow\t/a",
              "Disallow   /a", "Disalow /a")
  ignored <- c("DISallow-Extra: /a", "Disallow  /a")
  expect_identical(mr_each(body, c(obeyed, ignored), "/a", "bing"),
                   list(D = obeyed, A = ignored))
  for (key in c("Allow /a", "Allow\u00ba: /a")) {
    row <- mr_rows(paste0("User-agent: *|Disallow: /|", key), "/a", "bing")
    expect_identical(mr_letter(row), "A", info = key)
  }
  for (key in c("User agent: *", "Useragent: *")) {
    row <- mr_rows(paste0(key, "|Disallow: /a"), "/a", "bing")
    expect_identical(mr_letter(row), "D", info = key)
  }
  row <- mr_rows("User-agent: *|Disallow: /b|User-agent Other|Disallow: /a",
                 "/a", "bing")
  expect_identical(mr_letter(row), "A")
  listed <- function(name, token) {
    body <- paste0("User-agent: ", name, "|Disalow: /a")
    mr_letter(mr_rows(body, "/a", "bing", token))
  }
  expect_identical(listed("adidxbot", "adidxbot"), "D")
  expect_identical(listed("*", "FooBot"), "A")
})

test_that("Bing reports the index Allow that opens the folder", {
  # The folder counts as if it ended in $ (one byte). The reported value
  # and line are the original Allow, including any suffix after index.htm.
  for (token in c("bingbot", "adidxbot")) {
    group <- paste0("User-agent: ", token, "|")
    cases <- list(
      c("/index.html", "/"), c("/index.htm", "/"), c("/d/index.html", "/d/"),
      c("/somewhere/index.html", "/somewhere/"), c("/a/b/index.html", "/a/b/"),
      c("/a?q=/index.html", "/a?q=/"), c("/index.html.bak", "/"),
      c("/d/index.html*", "/d/"), c("/d/index.html?q=x", "/d/"),
      c("/*/index.html", "/x/")
    )
    for (case in cases) {
      body <- paste0(group, "Disallow: /|Allow: ", case[[1L]])
      row <- mr_rows(body, case[[2L]], "bing", token)
      expect_identical(mr_letter(row), "A", info = body)
      expect_identical(row$matched_line, 3L)
      expect_identical(row$matched_rule_value, case[[1L]])
      expect_identical(row$matched_rule_value_raw[[1L]], charToRaw(case[[1L]]))
    }
    for (value in c("/d/Index.html", "/d/index.ht", "/d/index.html?q=/x")) {
      body <- paste0(group, "Disallow: /|Allow: ", value)
      expect_identical(mr_letter(mr_rows(body, "/d/", "bing", token)), "D")
    }
    body <- paste0(group, "Allow: /d/index.html|Disallow: /d/")
    expect_identical(mr_letter(mr_rows(paste0(body, "$"), "/d/", "bing",
                                       token)), "A")
    expect_identical(mr_letter(mr_rows(paste0(body, "*$"), "/d/", "bing",
                                       token)), "D")
  }
  body <- "User-agent: *|Disallow: /|Allow: /index.html"
  expect_identical(mr_letter(mr_rows(body, "/", "bing", "FooBot")), "D")
})

test_that("Bingbot reads AllowAITraining and a bare User-agent after a rule", {
  mr_check(
    c("Disallow: /|AllowAITraining: /t/", "/t/", ".A.."),
    c("Disallow: /a|User-agent:|Disallow: /b", "/b", ".A.."),
    c("Disallow: /a||# comment|User-agent:|Disallow: /b", "/b", ".A.."),
    c("Disallow: /a|Other: x|User-agent:|Disallow: /b", "/b", ".D.."),
    c("Disallow: /a|User-agent: |Disallow: /b", "/b", ".D.."),
    c("Disallow:|User-agent:|Disallow: /b", "/b", ".D.."),
    star = TRUE
  )
  body <- "User-agent: bingbot|Disallow: /a|User-agent:|Disallow: /b"
  expect_identical(mr_letter(mr_rows(body, "/b", "bing")), "D")
})

test_that("Bing reads the path after the first colon for its own crawlers", {
  for (token in c("bingbot", "adidxbot", "FooBot")) {
    group <- paste0("User-agent: ", token, "|")
    for (key in c("Disallow /a:", "Disalow /a:", "Disallow/a:")) {
      row <- mr_rows(paste0(group, key, "/b"), c("/a", "/b"), "bing", token)
      own <- token != "FooBot"
      expect_identical(mr_letter(row), c("A", if (own) "D" else "A"))
      if (own) expect_identical(row$matched_rule_value[[2L]], "/b")
    }
    body <- paste0(group, "Disallow: /|Allow /a:/b")
    expect_identical(mr_letter(mr_rows(body, "/b", "bing", token)),
                     if (token == "FooBot") "D" else "A")
  }
  mr_check(c("Disallow /a:/b", "/b", ".D.."),
           c("Disallow\t/a:/b", "/b", ".A.."), star = TRUE)
})

test_that("Bing: which names and groups are a crawler's own", {
  body <- "User-agent: <line>|Disallow: /a"
  own <- c("bingbot/2.0", "bingbot x", "bingbot*", "bingbot.x", "bingbot2", "*")
  other <- c("bingbot-x", "*x")
  expect_identical(mr_each(body, c(own, other), "/a", "bing"),
                   list(D = own, A = other))
  own <- c("adidxbot", "adidxbot.x", "adidxbot2")
  other <- c("adidxbot/2.0", "*")
  expect_identical(mr_each(body, c(own, other), "/a", "bing", "adidxbot"),
                   list(D = own, A = other))
  own <- c("FooBot", "*")
  other <- "FooBot/2.0"
  expect_identical(mr_each(body, c(own, other), "/a", "bing", "FooBot"),
                   list(D = own, A = other))
})

test_that("Bing: a rule with one of these characters matches nothing", {
  # C1, a Latin-1 sign and letter, D with stroke, a combining accent, an
  # apostrophe and the euro sign.
  for (char in c("\u008d", "\u00a9", "\u00e9", "\u0110", "\u0301", "\u2019",
                 "\u20ac")) {
    escape <- paste0("%", mr_upper(as.character(charToRaw(char))),
                     collapse = "")
    body <- paste0("User-agent: *|Disallow: /a", char)
    for (path in paste0("/a", c(char, escape))) {
      expect_identical(mr_letter(mr_rows(body, path, "bing")), "A",
                       info = escape)
    }
  }
})

test_that("Bing: matching stops at its work limit", {
  body <- paste0("User-agent: *|Disallow: /*", strrep("a", 3000L), "b")
  row <- mr_rows(body, paste0("/", strrep("a", 32000L)), "bing")
  expect_identical(row$reason, "work_limit_exceeded")
})

test_that("Yandex: a refused rule ends a list of names, a bare name joins it", {
  mr_check(
    # Class 12.
    c("User-agent: <me>|User-agent:|User-agent: Other|Disallow: /a",
      "/a", "..D."),
    c("User-agent: *|Disallow: /b|User-agent:|Disallow: /a", "/a", "..A."),
    c("User-agent: <me>|Disallow: b|User-agent: Other|Disallow: /a",
      "/a", "..A."),
    # An empty `Disallow` counts as `Allow: /`.
    c("User-agent: *|Disallow:|Disallow: /", "/a", "DDAD"),
    c("User-agent: *|Disallow:|Disallow: /a", "/a", "DDDD")
  )
})

test_that("Yandex skips a line without a colon in a list of names", {
  # Class 1: the five lines that its tester was seen to skip (#203).
  body <- "User-agent: <me>|<line>|User-agent: Other|Disallow: /a"
  skipped <- c("Foobar", "Foobar baz", "Crawl-delay 5", "Disallow /own",
               "Disalow /own")
  expect_identical(mr_each(body, skipped, "/a", "yandex", "FooBot"),
                   list(D = character(), A = skipped))
  body <- sub("<me>", "Yandex", body, fixed = TRUE)
  expect_identical(mr_each(body, skipped, "/a", "yandex"),
                   list(D = skipped, A = character()))
  # The library's own choice: a colon that starts the line ends the list, and
  # one in a comment doesn't count.
  expect_identical(mr_each(body, c("Foobar # a: b", ": x"), "/a", "yandex"),
                   list(D = "Foobar # a: b", A = ": x"))
  # An empty name after such a line stays in the list.
  mr_check(c("User-agent: *|Foobar|User-agent:|Disallow: /a", "/a", "..D."))
})

test_that("Yandex: which names are a crawler's own, and which name wins", {
  body <- "User-agent: <line>|Disallow: /a"
  own <- c("Yandex", "YandexBot", "yandexbot", "YandexBot/3.0", "*")
  other <- c("Yande", "Yandex/2.1", "*x")
  expect_identical(mr_each(body, c(own, other), "/a", "yandex"),
                   list(D = own, A = other))
  extra <- "YandexAdditionalBot"
  own <- c(extra, "YandexAdditional", "YandexAdditional/1.0",
           "YandexAdditionalBot/1", "YandexAdditionalBot/1.0")
  expect_identical(mr_each(body, c(own, "*"), "/a", "yandex", extra),
                   list(D = own, A = "*"))
  expect_identical(mr_each(body, "*", "/a", "yandex", "FooBot"),
                   list(D = "*", A = character()))
  # The longest name wins alone.
  for (pair in list(c("YandexBot", "Yandex", "YandexBot"),
                    c("YandexAdditionalBot/1.0", extra, extra))) {
    both <- paste0("User-agent: ", pair[[1L]], "|Disallow: /a||User-agent: ",
                   pair[[2L]], "|Disallow: /b")
    got <- vapply(c("/a", "/b"), function(path) {
      mr_letter(mr_rows(both, path, "yandex", pair[[3L]]))
    }, "", USE.NAMES = FALSE)
    expect_identical(got, c("D", "A"), info = pair[[1L]])
  }
})

# --- Escapes (design/reserved-escapes.md) -------------------------------------

mr_escape <- function(char) sprintf("%%%02X", as.integer(charToRaw(char)))

test_that("a reserved character and its escape are two different paths", {
  # RFC 3986 section 2.2's set and `%`, in a path and in a query. Every rule
  # has a path of its own, so that one file holds them all.
  char <- strsplit("/?=&:;,+$!*'()@#[]%", "", fixed = TRUE)[[1L]]
  cases <- expand.grid(char = char, start = c("/r%d%s/x", "/q%d%s?k=x"),
                       rule = c("plain", "escaped"), stringsAsFactors = FALSE)
  id <- as.integer(factor(cases$char, char))
  start <- sprintf(cases$start, id, substr(cases$rule, 1L, 1L))
  escape <- vapply(cases$char, mr_escape, "", USE.NAMES = FALSE)
  plain <- paste0(start, cases$char, "y")
  escaped <- paste0(start, escape, "y")
  is_plain <- cases$rule == "plain"
  body <- paste0("User-agent: *", paste0(
    "|Disallow: ", ifelse(is_plain, plain, escaped), collapse = ""
  ))
  # A rule's `*` matches the escape as well, and its `#` starts a comment.
  operator <- cases$char %in% c("*", "#")
  for (reader in mr_agents$reader) {
    # Nobody has asked Bing's tester about a plain rule and an escaped URL.
    ask <- !(reader == "bing" & is_plain & !operator)
    # RFC 9309 Figure 6: `%2A` and `%24` in a rule stand for `*` and `$`; a
    # plain inner `$` is an end there (`inner_dollar` below).
    figure6 <- reader == "rfc9309" & !is_plain & cases$char %in% c("*", "$")
    inner <- reader == "rfc9309" & is_plain & cases$char == "$"
    got_plain <- mr_letter(mr_rows(body, plain, reader))
    got_escaped <- mr_letter(mr_rows(body, escaped, reader))
    expect_identical(
      got_plain[!inner], ifelse(is_plain | figure6, "D", "A")[!inner],
      info = paste(reader, "plain")
    )
    expect_identical(
      got_escaped[ask & !inner],
      ifelse(!is_plain | operator, "D", "A")[ask & !inner],
      info = paste(reader, "escaped")
    )
  }
})

test_that("the case of an escape: whose side is upper-cased", {
  mr_check(
    star = TRUE,
    # Class 11: Google and Bing the rule's, Yandex the URL's, RFC 9309 both.
    c("Disallow: /a%3cb", "/a%3Cb", "DDAD"),
    c("Disallow: /a%3Cb", "/a%3cb", "AADD"),
    c("Disallow: /a%3cb", "/a%3cb", "AAAD"),
    c("Disallow: /q?k=%2f", "/q?k=%2F", "DDAD"),
    c("Disallow: /q?k=%2F", "/q?k=%2f", "AADD")
  )
})

test_that("only Yandex decodes a URL's letters, and RFC 9309 both sides'", {
  mr_check(
    star = TRUE,
    c("Disallow: /~a", "/%7Ea", "A.DD"),
    c("Disallow: /%7Ea", "/~a", "AAAD"),
    c("Disallow: /%7Ea", "/%7Ea", "DDAD"),
    c("Disallow: /%41", "/A", "AAAD"),
    # Class 6: letters outside ASCII.
    c("Disallow: /caf%C3%A9", "/caf\u00e9", "AADD"),
    c("Disallow: /caf\u00e9", "/caf%C3%A9", "DAAD"),
    c("Disallow: /caf\u00e9", "/caf\u00e9", "AAAD")
  )
})

test_that("a `%` that starts no escape stands for itself", {
  mr_check(
    star = TRUE,
    c("Disallow: /e/%$", "/e/%", "DDDD"),
    c("Disallow: /e/%$", "/e/%25", "AAAA"),
    c("Disallow: /e/%25$", "/e/%", "AAAA"),
    c("Disallow: /e/%G1", "/e/%G1", "DDDD"),
    c("Disallow: /e/%G1", "/e/%25G1", "AAAA"),
    # Decoding `%37` makes no new escape `%7E`.
    c("Disallow: /e/%7E", "/e/%%37E", "AAAA"),
    c("Disallow: /e/%00", "/e/%00", "DDDD")
  )
})

test_that("the fragment of a URL is not matched, and `%23` is no fragment", {
  mr_check(
    star = TRUE,
    c("Disallow: /e/x$", "/e/x#y", "DDDD"),
    c("Disallow: /e/x%23y", "/e/x#y", "AAAA"),
    c("Disallow: /e/x%23y", "/e/x%23y", "DDDD"),
    c("Disallow: /?x", "?x=1", "DDDD")
  )
})

test_that("a user name in the URL, `;` included, is no part of the path", {
  for (url in c("https://u;v@example.com/x", "https://u%3Bv@example.com/x")) {
    for (reader in mr_agents$reader) {
      agent <- mr_agents[mr_agents$reader == reader, ]
      row <- robots_evaluate_text_v1(
        mr_bytes("User-agent: *|Disallow: /x$", ""), url, agent$token,
        reader = reader
      )$results
      expect_identical(mr_letter(row), "D", info = paste(reader, url))
    }
  }
})

# --- The points that RFC 9309 leaves open -------------------------------------

test_that("rfc9309 reads 512,000 bytes and drops the line that this cuts", {
  # Section 4.3. A body of `size` bytes that ends in `rule`.
  read <- function(size, rule, path) {
    start <- "User-agent: *\n#"
    fill <- strrep("x", size - nchar(start) - nchar(rule))
    body <- charToRaw(paste0(start, fill, rule))
    expect_length(body, size)
    mr_rows(body, path, "rfc9309")
  }
  row <- read(512000L, "\nDisallow: /a\n", "/a")
  expect_identical(mr_letter(row), "D")
  expect_identical(row$rfc9309_basis, "required")
  row <- read(512004L, "\nDisallow: /abcdef\n", "/abcd")
  expect_identical(mr_letter(row), "A")
  expect_identical(row$rfc9309_basis, "choice")
  expect_match(row$rfc9309_basis_points, "parse_limit", fixed = TRUE)
  # Past the limit the answer is a choice, whatever stands there.
  row <- mr_rows(paste0("User-agent: *|Disallow: /a|#", strrep("x", 512000L)),
                 "/a", "rfc9309")
  expect_identical(mr_letter(row), "D")
  expect_match(row$rfc9309_basis_points, "parse_limit", fixed = TRUE)
})

test_that("rfc9309: a control octet in a comment changes nothing", {
  row <- mr_rows("User-agent: *|Disallow: /a # \001", "/a", "rfc9309")
  expect_identical(mr_letter(row), "D")
})

test_that("rfc9309: a rule's length is that of its decoded form", {
  # Section 4.6, `specificity`: `%2F` counts as three octets.
  body <- "User-agent: *|Disallow: /a%2F|Allow: /*bcd"
  expect_identical(mr_letter(mr_rows(body, "/a%2Fbcd", "rfc9309")), "D")
})

test_that("rfc9309 names the open point that its answer rests on", {
  # design/rfc9309-matcher.md section 4: the reader's own reading decides, and
  # the point is named where another reading would decide otherwise.
  star <- function(...) paste0("User-agent: *|", ...)
  cases <- list(
    encoding = list(c(charToRaw("User-agent: *\nDisallow: /caf"),
                      as.raw(233L), as.raw(10L)), "/caf%C3%A9", "A"),
    bom = list("\ufeffUser-agent: *|Disallow: /a", "/a", "D"),
    nul = list(c(charToRaw("User-agent: *\nDisallow: /1"), as.raw(0L),
                 charToRaw("2\n")), "/12", "A"),
    final_line = list(charToRaw("User-agent: *\nDisallow: /a"), "/a", "D"),
    pattern_ws = list(star("Disallow: /a b"), "/a", "A"),
    del_octet = list(star("Disallow: /a\177b"), "/a%7Fb", "D"),
    misspelling = list(star("Dissallow: /a"), "/a", "A"),
    ua_value = list(star("Disallow: /b|User-agent: FooBot/1.0|Disallow: /a"),
                    "/b", "D"),
    refused_rule = list(
      "User-agent: FooBot|Disallow: b|User-agent: *|Disallow: /", "/x", "A"
    ),
    pre_group_rule = list("Disallow: /a|User-agent: *", "/a", "A"),
    wildcard_groups = list(star("Disallow: /a|User-agent: *|Disallow: /b"),
                           "/b", "D"),
    slashless_star = list(star("Disallow: *.gif"), "/x.gif", "D"),
    slashless_other = list(star("Disallow: a"), "/a", "A"),
    inner_dollar = list(star("Disallow: /c$$"), "/c", "D"),
    empty_pattern = list(star("Disallow:"), "/a", "A"),
    rule_decoding = list(star("Disallow: /%7Ea"), "/~a", "D"),
    reserved_class = list(star("Disallow: /a?x=%2Fb"), "/a?x=/b", "A"),
    other_ascii = list(star("Disallow: /a%5Cb"), "/a\\b", "D"),
    lone_percent = list(star("Disallow: /e/%$"), "/e/%25", "A"),
    star_unit = list(star("Disallow: /a*3Cb"), "/a%3Cb", "D"),
    path_case = list(star("Disallow: /A"), "/a", "A"),
    specificity = list(star("Allow: /a*z|Disallow: /abc"), "/abcz", "D"),
    tie = list(star("Disallow: /a*|Allow: /a$"), "/a", "A"),
    robots_txt_query = list(star("Disallow: /"), "/robots.txt?x=1", "D")
  )
  for (point in names(cases)) {
    case <- cases[[point]]
    row <- mr_rows(case[[1L]], case[[2L]], "rfc9309")
    expect_identical(mr_letter(row), case[[3L]], info = point)
    named <- strsplit(row$rfc9309_basis_points, "; ", fixed = TRUE)[[1L]]
    expect_true(point %in% named, info = point)
  }
})
