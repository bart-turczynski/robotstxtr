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
  "google", "claude", "yandex", "rfc9309", "bing"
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
    rfc9309 = "disallow", bing = "allow"
  ))
  row <- ix_rows(txt)
  expect_identical(row$line, 3L)
  expect_identical(row$severity, "info")
  expect_identical(row$directive, "allow")
  expect_identical(row$message, paste(
    "For Google's matcher, the package's Bing matcher and Claude-User, this",
    "Allow also opens its folder '/'. The package's Yandex and RFC 9309",
    "matchers keep it blocked by the Disallow on line 2. To open it for all",
    "of them, add `Allow: /$` to this group."
  ))
  fixed <- paste0(txt, "Allow: /$\n")
  expect_setequal(ix_answers(fixed, "/", readers = ix_every), "allow")
  expect_setequal(ix_answers(fixed, "/x", readers = ix_every), "disallow")
  expect_identical(nrow(ix_rows(fixed)), 0L)
  adv_none(strsplit(txt, "\n", fixed = TRUE)[[1L]], ix_code)
})

test_that("Claude-User, which asks for /d/ as /d, gets a rule of its own", {
  opens <- c("User-agent: *", "Disallow: /", "Allow: /d/index.html")
  row <- ix_rows(ix_body(opens))
  expect_match(row$message, paste(
    "^For Google's matcher and the package's Bing matcher, this Allow also",
    "opens its folder '/d/'[.]",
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
  # Here Claude-User is let in anyway, for `/d` is open: no word of it.
  bare <- c("User-agent: *", "Disallow: /d/", "Allow: /d/index.html")
  row <- ix_rows(ix_body(bare))
  expect_match(row$message, "all of them, add `Allow: /d/$` to this group.",
               fixed = TRUE)
  expect_no_match(row$message, "Claude-User")
  adv_none(bare, ix_code)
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

test_that("each reader is named on the Allow that it goes by", {
  bing_line <- function(txt, token) {
    robots_evaluate_text_v1(txt, "https://example.test/", token,
                            reader = "bing")$results$matched_line
  }
  # AdIdxBot does not read AllowAITraining.
  rules <- c("Disallow: /", "AllowAITraining: /index.html",
             "Allow: /index.html")
  txt <- ix_body("User-agent: adidxbot", "User-agent: Yandex", rules)
  row <- ix_rows(txt)
  expect_identical(bing_line(txt, "adidxbot"), 5L)
  expect_identical(row$line, 5L)
  expect_match(row$message, "^For the package's Bing matcher, this Allow")
  txt <- ix_body("User-agent: bingbot", "User-agent: Yandex", rules)
  expect_identical(bing_line(txt, "bingbot"), 4L)
  expect_identical(ix_rows(txt)$line, 4L)
  # No Allow opens the folder for both of Bing's crawlers.
  expect_identical(nrow(ix_rows(ix_body(
    "User-agent: bingbot", "User-agent: adidxbot", "User-agent: Yandex", rules
  ))), 0L)
  # Bing's matcher takes a rule with this character for none.
  txt <- ix_body("User-agent: *", "Disallow: /", "Allow: /index.html\u00e9",
                 "Allow: /index.html")
  row <- ix_rows(txt)
  expect_identical(bing_line(txt, "bingbot"), 4L)
  expect_identical(row$line, 3:4)
  expect_match(row$message[[1L]], "^For Google's matcher and Claude-User, this")
  expect_match(row$message[[2L]], "^For the package's Bing matcher, this")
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
    "^For Google's matcher and the package's Bing matcher, this .*[.]",
    "The package's RFC 9309 matcher keeps it"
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
  # A crawler with its own group does not get the star group's Allow.
  txt <- ix_body("User-agent: *", rules, "User-agent: bingbot", "Disallow: /")
  expect_no_match(ix_rows(txt)$message, "Bing")
  expect_identical(ix_answers(txt, "/")[["bing"]], "disallow")
  # A group can reach Bing and Yandex without reaching Google.
  for (token in c("bingbot", "adidxbot")) {
    txt <- ix_body(paste("User-agent:", token), "User-agent: Yandex", rules)
    row <- ix_rows(txt)
    expect_match(row$message, "^For the package's Bing matcher, this Allow")
    expect_no_match(row$message, "Google")
    expect_identical(robots_evaluate_text_v1(
      txt, "https://example.test/", token, reader = "bing"
    )$results$matched_line, 4L)
  }
})

test_that("folders with the same readers share a row", {
  dirs <- letters[1:7]
  txt <- ix_body("User-agent: *", "Disallow: /",
                 sprintf("Allow: /%s/index.html", dirs))
  row <- ix_rows(txt)
  expect_identical(row$line, 3L)
  expect_match(row$message, paste(
    "^For Google's matcher and the package's Bing matcher, these Allows also",
    "open their folders: line 3 opens",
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

test_that("a folder with a `*` is shown by an example, with no advice", {
  row <- ix_rows(ix_body("User-agent: *", "Disallow: /", "Allow: */index.htm"))
  expect_identical(row$message, paste(
    "For Google's matcher and the package's Bing matcher, this Allow also",
    "opens folders such as '/x/'.",
    "Claude-User and the package's Yandex and RFC 9309 matchers keep such a",
    "folder blocked by the Disallow on line 2."
  ))
})

test_that("only a folder with a plain path gets advice", {
  row_for <- function(folder) {
    ix_rows(ix_body("User-agent: *", "Disallow: /",
                    sprintf("Allow: %sindex.html", folder)))
  }
  plain <- c("/", "/d/", "/a-b_c.d/E9/", "/myindex.html/", "/index.ht/",
             sprintf("/%s/", strrep("a", 58L)))
  for (folder in plain) {
    expect_match(row_for(folder)$message, "To open it for all of them",
                 label = folder)
  }
  other <- c("/*/", "/d*/", "/a%2Fb/", "/a~b/", "/a+b/", "/index.html/",
             "/d/index.htm/", "/index.htmx/e/",
             sprintf("/%s/", strrep("a", 59L)))
  for (folder in other) {
    row <- row_for(folder)
    expect_identical(nrow(row), 1L, label = folder)
    expect_match(row$message, "blocked by the Disallow on line 2[.]$",
                 label = folder)
  }
  # They get a row of their own beside folders with advice.
  rows <- ix_rows(ix_body("User-agent: *", "Disallow: /",
                          "Allow: /d/index.html", "Allow: /a%2Fb/index.html"))
  expect_identical(grepl("To open", rows$message, fixed = TRUE), c(TRUE, FALSE))
})

test_that("no advice opens or closes more than the folder", {
  # What `adv_none()` cannot see: each file has a path whose answer a rule for
  # the folder once changed.
  files <- list(
    # Google's matcher takes `Allow: /index.html/$` for an Allow of `/` too.
    list(c("Disallow: /", "Allow: /index.html/index.html"), "/", FALSE),
    # `/%64` is `/d`, so it opens all that starts with it.
    list(c("Disallow: /", "Allow: /directory/index.html", "Allow: /%64"),
         "/directory/x", TRUE),
    # Not every reader takes line 2 for a rule.
    list(c("Disallow:\v/", "Allow: /d/index.html"), "/d/z", TRUE),
    # A longer Disallow keeps `/ab/` closed for some of them only.
    list(c("Disallow: /", "Allow: /*/index.html", "Disallow: /ab"), "/ab/",
         FALSE)
  )
  for (file in files) {
    lines <- c("User-agent: *", file[[1L]])
    message <- ix_rows(ix_body(lines))$message
    label <- file[[1L]][[2L]]
    expect_length(message, 1L)
    expect_no_match(message, "Disallow: ", fixed = TRUE, label = label)
    expect_identical(grepl("To open", message, fixed = TRUE), file[[3L]],
                     label = label)
    if (file[[3L]]) {
      said <- regmatches(message, gregexpr("(?<=`)Allow: [^`]*(?=`)", message,
                                           perl = TRUE))[[1L]]
      fixed <- ix_body(lines, said)
      folder <- sub("[$]$", "", sub("^Allow: ", "", said[[1L]]))
      expect_setequal(ix_answers(fixed, folder, readers = ix_every), "allow")
      expect_identical(ix_answers(fixed, file[[2L]], readers = ix_every),
                       ix_answers(ix_body(lines), file[[2L]],
                                  readers = ix_every), label = label)
      adv_none(lines, ix_code)
    }
  }
})

# `lines` after comment lines that make a file of `size` bytes.
ix_sized <- function(size, lines) {
  body <- ix_body(lines)
  left <- size - nchar(body, "bytes")
  pad <- c(rep(1000L, left %/% 1000L - 1L), 1000L + left %% 1000L)
  paste0(ix_body(paste0("#", strrep("x", pad - 2L))), body)
}

test_that("no advice takes the file past the rules Bing's matcher reads", {
  body <- function(n) {
    ix_body("User-agent: *", "Disallow: /", "Allow: /index.html",
            "User-agent: Other", rep("Allow:/a", n), "AllowAITraining: /a")
  }
  at_limit <- body(bing_rule_limit - 3L)
  expect_identical(ix_answers(at_limit, "/", readers = "bing"),
                   c(bing = "allow"))
  added <- sub("html\n", "html\nAllow: /$\n", at_limit, fixed = TRUE)
  expect_true(is.na(ix_answers(added, "/", readers = "bing")))
  expect_no_match(ix_rows(at_limit)$message, "add `", fixed = TRUE)
  expect_match(ix_rows(body(bing_rule_limit - 5L))$message, "add `Allow: /$`",
               fixed = TRUE)
})

test_that("a file of 160,000 bytes gets advice", {
  lines <- c("User-agent: *", "Disallow: /", "Allow: /d/index.html")
  txt <- ix_sized(160000L, lines)
  expect_identical(nchar(txt, "bytes"), 160000L)
  expect_match(ix_rows(txt)$message, "add `Allow: /d/$` and `Allow: /d$` to",
               fixed = TRUE)
  fixed <- paste0(txt, "Allow: /d/$\nAllow: /d$\n")
  expect_setequal(ix_answers(fixed, "/d/", readers = ix_every), "allow")
})

test_that("a file over 160,000 bytes gets the facts alone", {
  # Past 500,000 bytes, which two added lines can bring, Claude's API refuses
  # the whole site.
  lines <- c("User-agent: *", "Disallow: /", "Allow: /d/index.html")
  for (size in c(160001L, 500000L)) {
    row <- ix_rows(ix_sized(size, lines))
    expect_identical(nrow(row), 1L)
    expect_match(row$message, "blocked by the Disallow on line [0-9]+[.]$",
                 label = as.character(size))
  }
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
  n <- 200L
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

test_that("a row about a path no URL has names the folder Bing tries too", {
  note <- function(...) {
    d <- robots_validate_text(ix_body(...))$diagnostics
    d$message[d$code == "rule_inner_whitespace"]
  }
  google <- "Google's matcher also takes an Allow of an 'index.htm' page"
  txt <- c("User-agent: *", "Disallow: /", "Allow: /index.htm abc")
  expect_identical(ix_answers(ix_body(txt), "/", readers = "bing"),
                   c(bing = "allow"))
  expect_match(note(txt), paste(
    "Google's matcher and, for Bingbot, the package's Bing matcher also take",
    "an Allow of an 'index.htm' page as one of its folder, so it still applies",
    "to '/'."
  ), fixed = TRUE)
  # Bingbot has a group of its own, or does not read the line as a rule.
  expect_match(note(txt, "User-agent: bingbot", "Disallow: /x"), google,
               fixed = TRUE)
  txt[[3L]] <- "AllowOther: /index.htm abc"
  expect_identical(ix_answers(ix_body(txt), "/", readers = "bing"),
                   c(bing = "disallow"))
  expect_match(note(txt), google, fixed = TRUE)
})

test_that("a folder with an escape and a plain one each name their readers", {
  # The row on the escaped folder is made last (#257) and never names Bing's
  # matcher (#207); the rows still come in file order.
  rows <- ix_rows(ix_body("User-agent: *", "Disallow: /",
                          "Allow: /a%24b/index.html", "Allow: /d/index.html"))
  expect_identical(rows$line, 3:4)
  expect_identical(grepl("the package's Bing matcher", rows$message,
                         fixed = TRUE),
                   c(FALSE, TRUE))
  expect_identical(grepl("To open it", rows$message, fixed = TRUE),
                   c(FALSE, TRUE))
})
