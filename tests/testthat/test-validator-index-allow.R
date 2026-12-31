# allow_index_opens_folder (#207): an Allow of an index page opens its folder on
# Google's matcher and not on others. What each row says is put to
# robots_evaluate_text_v1().

skip_on_cran()

ix_code <- "allow_index_opens_folder"

ix_body <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

ix_rows <- function(txt, validate = robots_validate_text) {
  d <- validate(txt)$diagnostics
  d[d$code %in% ix_code, , drop = FALSE]
}

# What each reader answers about `path`: "allow" or "disallow", by reader.
ix_answers <- function(txt, path, token = "FooBot", readers = c(
  "google", "claude", "yandex", "rfc9309"
)) {
  vapply(readers, function(reader) {
    url <- paste0("https://example.com", path)
    found <- if (reader %in% c("claude", "chatgpt")) {
      robots_evaluate_text_v1(txt, url, reader = reader)
    } else {
      robots_evaluate_text_v1(txt, url, switch(
        reader, yandex = "YandexBot", bing = "bingbot", token
      ), reader, reader)
    }
    found$results$url_decision
  }, "")
}

ix_every <- c("google", "claude", "yandex", "rfc9309", "bing")

test_that("the home page is open to some readers and closed to others", {
  txt <- ix_body("User-agent: *", "Disallow: /", "Allow: /index.html")
  expect_identical(ix_answers(txt, "/"), c(
    google = "allow", claude = "allow", yandex = "disallow",
    rfc9309 = "disallow"
  ))
  row <- ix_rows(txt)
  expect_identical(row$line, 3L)
  expect_identical(row$severity, "info")
  expect_identical(row$directive, "allow")
  expect_identical(row$message, paste(
    "For Google's matcher and Claude-User, this Allow also opens its folder",
    "'/'. The package's Yandex and RFC 9309 matchers keep it blocked by the",
    "Disallow on line 2. To open it for all of them, add `Allow: /$` to this",
    "group; to keep it closed, add `Disallow: /*$` to this group."
  ))
  for (rule in c("Allow: /$", "Disallow: /*$")) {
    fixed <- paste0(txt, rule, "\n")
    want <- if (startsWith(rule, "Allow")) "allow" else "disallow"
    expect_setequal(ix_answers(fixed, "/", readers = ix_every), want)
    expect_setequal(ix_answers(fixed, "/index.html", readers = ix_every),
                    "allow")
    expect_identical(nrow(ix_rows(fixed)), 0L, label = rule)
  }
  adv_none(strsplit(txt, "\n", fixed = TRUE)[[1L]], ix_code)
})

test_that("Claude-User, which asks for /d/ as /d, gets a rule of its own", {
  opens <- c("User-agent: *", "Disallow: /", "Allow: /d/index.html")
  row <- ix_rows(ix_body(opens))
  expect_match(row$message, paste(
    "^For Google's matcher, this Allow also opens its folder '/d/'[.]",
    "Claude-User and the package's Yandex and RFC 9309 matchers keep it"
  ))
  expect_match(row$message, paste(
    "add `Allow: /d/$` and `Allow: /d$` to this group (Claude-User asks for",
    "'/d/' without its last '/')"
  ), fixed = TRUE)
  one <- ix_answers(ix_body(opens, "Allow: /d/$"), "/d/")
  expect_identical(one[["claude"]], "disallow")
  two <- ix_body(opens, "Allow: /d/$", "Allow: /d$")
  expect_setequal(ix_answers(two, "/d/", readers = ix_every), "allow")
  adv_none(opens, ix_code)
  # Here Claude-User is let in anyway, for `/d` is open: no word of it, but the
  # rule to close the folder is no use to it alone.
  closes <- c("User-agent: *", "Disallow: /d/", "Allow: /d/index.html")
  row <- ix_rows(ix_body(closes))
  expect_match(row$message, paste(
    "add `Allow: /d/$` to this group; to keep it closed, add",
    "`Disallow: /d/*$` and `Disallow: /d$` to this group"
  ), fixed = TRUE)
  adv_none(closes, ix_code)
})

test_that("an Allow of another page than the index page is a warning", {
  ends <- c("index.htm" = "info", "index.html" = "info", "index.html$" = "info",
            "index.html*" = "info", "index.html.bak" = "warning",
            "index.html?x=1" = "warning", "index.html?" = "warning",
            "index.htmx" = "warning")
  for (end in names(ends)) {
    txt <- ix_body("User-agent: *", "Disallow: /", sprintf("Allow: /d/%s", end))
    row <- ix_rows(txt)
    expect_identical(row$severity, ends[[end]], label = end)
    expect_identical(grepl("whatever follows 'index.htm'", row$message),
                     ends[[end]] == "warning", label = end)
  }
  # Google's matcher goes by the first of two equal rules, and the author of
  # these did name the index page.
  row <- ix_rows(ix_body("User-agent: *", "Disallow: /",
                         "Allow: /d/index.html.bak", "Allow: /d/index.html"))
  expect_identical(row$line, 3L)
  expect_identical(row$severity, "info")
  expect_no_match(row$message, "whatever follows")
})

test_that("the row is about the Allow that decides in the whole file", {
  # `/***/$` is longer than `/d/$`, so line 4 opens `/d/`, not line 3.
  txt <- ix_body("User-agent: *", "Disallow: /", "Allow: /d/index.html",
                 "Allow: /***/index.htm")
  got <- robots_evaluate_text_v1(txt, "https://example.com/d/", "FooBot",
                                 "google", "google")
  expect_identical(got$results$matched_line, 4L)
  expect_identical(ix_rows(txt)$line, 4L)
})

test_that("a folder of any length can be asked about", {
  row <- ix_rows(ix_body("User-agent: *", "Disallow: /", sprintf(
    "Allow: /%s/index.html", strrep("a", 10002L)
  )))
  expect_identical(row$line, 3L)
  expect_match(row$message, "10004 bytes, cut here")
})

test_that("there is no row where the readers agree", {
  rules <- list(
    # The folder has an Allow of its own.
    c("Disallow: /", "Allow: /index.html", "Allow: /$"),
    c("Disallow: /", "Allow: /d/index.html", "Allow: /d/$"),
    c("Disallow: /", "Allow: /d/index.html", "Allow: /d/"),
    # Nothing blocks it, or a longer Disallow does for everyone.
    c("Disallow: /e/", "Allow: /d/index.html"),
    c("Disallow: /d/*$", "Allow: /d/index.html"),
    # Google's matcher blocks nothing here, so the Allow opens nothing.
    c("Disallow: /%64/", "Allow: /d/index.html"),
    # It takes no such page for the index page.
    c("Disallow: /", "Allow: /d/Index.html"),
    c("Disallow: /", "Allow: /d/index.ht"),
    c("Disallow: /", "Allow: /d/index.html/x"),
    c("Disallow: /", "Allow: /d/myindex.html"),
    # Another row says what these do to the folder.
    c("Disallow: /", "Allow: /d/index.html now"),
    c("Disallow: /", "Allow: /d/index.html{x}")
  )
  for (own in rules) {
    txt <- ix_body("User-agent: *", own)
    expect_identical(nrow(ix_rows(txt)), 0L, label = txt)
  }
})

test_that("a group is read by the readers of its own crawlers", {
  rules <- c("Disallow: /", "Allow: /index.html")
  silent <- c("Googlebot", "Googlebot-Image", "AdsBot-Google", "YandexBot",
              "Bingbot", "Claude-User")
  for (name in silent) {
    txt <- ix_body(paste("User-agent:", name), rules)
    expect_identical(nrow(ix_rows(txt)), 0L, label = name)
  }
  # Claude-User and Yandex's crawlers have groups of their own.
  txt <- ix_body("User-agent: *", rules, "", "User-agent: Claude-User",
                 "User-agent: Yandex", "Disallow: /x")
  expect_match(ix_rows(txt)$message, paste(
    "^For Google's matcher, this .*[.] The package's RFC 9309 matcher keeps it"
  ))
  # ChatGPT-User obeys a group for OAI-SearchBot, and no other.
  for (name in c("*", "ChatGPT-User", "GPTBot")) {
    txt <- ix_body(paste("User-agent:", name), rules)
    expect_no_match(ix_rows(txt)$message, "ChatGPT", label = name)
  }
  txt <- ix_body("User-agent: OAI-SearchBot", rules)
  expect_match(ix_rows(txt)$message,
               "^For Google's matcher and ChatGPT-User, this Allow")
  expect_identical(ix_answers(txt, "/", "OAI-SearchBot",
                              c("google", "chatgpt", "rfc9309")),
                   c(google = "allow", chatgpt = "allow",
                     rfc9309 = "disallow"))
  # Bing's reading is not settled (#81).
  txt <- ix_body("User-agent: *", rules)
  expect_no_match(ix_rows(txt)$message, "Bing")
})

test_that("folders with the same readers share a row", {
  dirs <- letters[1:7]
  txt <- ix_body("User-agent: *", "Disallow: /",
                 sprintf("Allow: /%s/index.html", dirs))
  row <- ix_rows(txt)
  expect_identical(row$line, 3L)
  expect_match(row$message, paste(
    "^For Google's matcher, these Allows also open their folders: line 3 opens",
    "'/a/', line 4 opens '/b/', .* line 7 opens '/e/' and 2 more[.]"
  ))
  expect_match(row$message, "keep them blocked by the Disallow on line 2[.]")
  expect_match(row$message, "add rules such as `Allow: /a/$`", fixed = TRUE)
  adv_none(strsplit(txt, "\n", fixed = TRUE)[[1L]], ix_code)
  # One crawler in two groups is told once.
  txt <- ix_body("User-agent: foo", "Disallow: /", "Allow: /index.html", "",
                 "User-agent: foo", "Allow: /index.html")
  expect_identical(ix_rows(txt)$line, 3L)
})

test_that("a folder with a `*` is shown by an example", {
  lines <- c("User-agent: *", "Disallow: /", "Allow: */index.htm")
  row <- ix_rows(ix_body(lines))
  expect_match(row$message, "also opens folders such as '/x/'", fixed = TRUE)
  # No rule opens them for Claude-User, which sends no `/` at the end.
  expect_match(row$message, paste(
    "To open such folders for all of them but Claude-User, add `Allow: */$`",
    "to this group."
  ), fixed = TRUE)
  adv_none(lines, ix_code)
  # The rule fits a query too, which Google's matcher lets in already.
  expect_match(row$message, "also opens a URL whose query ends in '/', as this",
               fixed = TRUE)
  page <- "/a/b?next=/"
  expect_identical(ix_answers(ix_body(lines), page)[["google"]], "allow")
  expect_identical(ix_answers(ix_body(lines), page)[["yandex"]], "disallow")
  fixed <- ix_answers(ix_body(lines, "Allow: */$"), page)
  expect_setequal(fixed[names(fixed) != "claude"], "allow")
})

test_that("the rule that closes a folder closes nothing else", {
  close <- "to keep it closed"
  no <- list(
    # A shorter Allow opens some of the folder.
    c("Disallow: /", "Allow: /assets/index.html", "Allow: /*.css$"),
    c("Disallow: /", "Allow: /index.html", "Allow: /a"),
    # Google's matcher tries it as `/*/$`, which is shorter than `/long/*$`.
    c("Disallow: /", "Allow: /long/index.html", "Allow: /*/index.html"),
    # The folder is blocked, and what is in it is not.
    c("Disallow: /d/$", "Allow: /d/index.html"),
    # Not every reader takes these for a Disallow.
    c("Disalow: /", "Allow: /d/index.html"),
    c("Disallow /", "Allow: /d/index.html"),
    # An empty one opens the site to Yandex's matcher.
    c("Disallow: /", "Allow: /d/index.html", "Disallow:")
  )
  for (own in no) {
    lines <- c("User-agent: *", own)
    messages <- ix_rows(ix_body(lines))$message
    expect_gt(length(messages), 0L)
    expect_no_match(messages, close, label = own[[2L]])
    adv_none(lines, ix_code)
  }
  lines <- c("User-agent: *", "Disallow: /", "Allow: /d/index.html",
             "Allow: /a", "Allow: /d/more")
  expect_match(ix_rows(ix_body(lines))$message, close)
  adv_none(lines, ix_code)
})

test_that("a file the readers read apart gets no row", {
  lines <- c("User-agent: *", "Disallow: /", "Allow: /index.html")
  nul <- c(charToRaw(ix_body(lines)), charToRaw("Allow: /x"), as.raw(0L),
           charToRaw("\n"))
  expect_identical(nrow(ix_rows(nul)), 0L)
  long <- ix_body(lines, rep(paste0("#", strrep("x", 998L)), 520L))
  expect_identical(nrow(ix_rows(long)), 0L)
})

test_that("past its work limit the check says how far it got", {
  n <- 1500L
  txt <- ix_body("User-agent: *", "Disallow: /",
                 sprintf("Allow: /d%d/index.html", seq_len(n)))
  d <- robots_validate_text(txt)$diagnostics
  stopped <- d$message[d$code == "rule_check_stopped"]
  stopped <- grep("for an index page", stopped, value = TRUE,
                  fixed = TRUE)
  expect_length(stopped, 1L)
  expect_match(stopped, "^This file has 1500 Allow rules for an index page")
  read <- as.integer(sub("^.*only the first ([0-9]+) were.*$", "\\1", stopped))
  row <- d[d$code == ix_code, ]
  expect_gt(read, 5L)
  expect_match(row$message, sprintf("and %d more[.]", read - 5L))
})

test_that("robots_validate_full() reads every folder", {
  # More than the limit takes, and one crawler of the group has another group.
  n <- 90L
  txt <- ix_body("User-agent: foo", "User-agent: bar", "Disallow: /",
                 sprintf("Allow: /d%d/index.html", seq_len(n)), "",
                 "User-agent: bar", "Disallow: /own")
  some <- robots_validate_text(txt)$diagnostics
  expect_in("rule_check_stopped", some$code)
  all <- robots_validate_full(txt)$diagnostics
  expect_false("rule_check_stopped" %in% all$code)
  expect_match(all$message[all$code == ix_code],
               sprintf("and %d more[.]", n - 5L))
})

test_that("canonical message: allow_index_opens_folder", {
  rows <- ix_rows(ix_body("User-agent: *", "Disallow: /",
                          "Allow: /d/index.html.bak"))
  expect_snapshot(rows$message)
})
