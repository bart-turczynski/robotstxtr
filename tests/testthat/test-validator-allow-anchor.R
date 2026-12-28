# allow_end_anchor_query (#41): an Allow for one path that ends in `$`, beside
# a Disallow for the whole site, shuts out the same path with a query.

skip_on_cran()

aa_code <- "allow_end_anchor_query"

aa_body <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

aa_rows <- function(txt, code = aa_code, validate = robots_validate_text) {
  d <- validate(txt)$diagnostics
  d[d$code %in% code, , drop = FALSE]
}

aa_answers <- function(txt, path, token, engine) {
  found <- robots_evaluate_text_v1(txt, paste0("https://example.com", path),
                                   token, engine, engine)$results
  found$url_decision
}

# Google, Bing and Yandex all open `path` and block it with each `query`.
expect_shut_out <- function(txt, path, query, token = NULL) {
  tokens <- c(google = "Googlebot", bing = "bingbot", yandex = "YandexBot")
  if (!is.null(token)) {
    tokens[] <- token
  }
  for (engine in names(tokens)) {
    expect_identical(aa_answers(txt, path, tokens[[engine]], engine), "allow",
                     label = paste(engine, path))
    for (q in query) {
      expect_identical(aa_answers(txt, paste0(path, q), tokens[[engine]],
                                  engine),
                       "disallow", label = paste0(engine, " ", path, q))
    }
  }
}

test_that("an Allow for the bare home page gets a note under a full block", {
  shared <- "?utm_source=x"
  for (rules in list(
    c("Disallow: /", "Allow: /$"),
    c("Allow: /$", "Disallow: *"),
    c("Allow: /$", "Disallow: /*"),
    # A query opened by itself leaves the others shut out.
    c("Disallow: /", "Allow: /$", "Allow: /?debug="),
    c("Disallow: /", "Allow: /$", "Allow: /?$"),
    # So does an Allow for another page.
    c("Disallow: /", "Allow: /$", "Allow: /about?")
  )) {
    txt <- aa_body("User-agent: *", rules)
    rows <- aa_rows(txt)
    expect_identical(rows$line, 1L, label = txt)
    expect_identical(rows$severity, "info", label = txt)
    expect_match(rows$message, sprintf(
      "The Allow on line %d opens '/' but not '/?x=1'.",
      match("Allow: /$", rules) + 1L
    ), fixed = TRUE, label = txt)
    expect_match(
      rows$message,
      "This end-anchored Allow may exclude URLs with query strings",
      fixed = TRUE
    )
    expect_shut_out(txt, "/", c("?x=1", shared))
  }
})

test_that("an Allow of the folder's index page does not hide the note", {
  # Google's matcher reads the page's Allow as `Allow: /$` too, and the first of
  # two equal rules decides.
  for (rules in list(c("Allow: /index.html", "Allow: /$"),
                     c("Allow: /$", "Allow: /index.html"))) {
    txt <- aa_body("User-agent: *", "Disallow: /", rules)
    expect_match(aa_rows(txt)$message, fixed = TRUE, sprintf(
      "The Allow on line %d opens '/' but not '/?x=1'",
      2L + which(rules == "Allow: /$")
    ))
    expect_shut_out(txt, "/", "?x=1")
  }
  # Google's matcher joins the groups of one crawler, so the page's Allow can
  # stand in another one. Each of two crawlers keeps its own row.
  txt <- aa_body("User-agent: a", "User-agent: b", "Allow: /index.html", "",
                 "User-agent: a", "Disallow: /", "Allow: /$", "Allow: /$", "",
                 "User-agent: b", "Disallow: /", "Allow: /$")
  rows <- aa_rows(txt)
  expect_identical(rows$line, c(5L, 10L))
  expect_match(rows$message[[1L]], "^The Allow on line 7 opens '/' but not")
  expect_match(rows$message[[2L]], "^The Allow on line 12 opens '/' but not")
  expect_shut_out(txt, "/", "?x=1", token = "a")
})

test_that("the note is left out where the file already deals with queries", {
  for (rules in list(
    # Any query is open.
    c("Disallow: /", "Allow: /$", "Allow: /?"),
    c("Disallow: /", "Allow: /$", "Allow: /?*"),
    c("Disallow: /", "Allow: /$", "Allow: /*?"),
    c("Disallow: /", "Allow: /$", "Allow: /"),
    # A rule about queries, or about this part of the site, blocks them.
    c("Disallow: /", "Allow: /$", "Disallow: /*?"),
    c("Disallow: /", "Allow: /search$", "Disallow: /search"),
    # The Allow opens nothing: the path is open or blocked without it.
    c("Disallow: /", "Allow: /a$", "Allow: /a"),
    # Not one literal path.
    c("Disallow: /", "Allow: /*$"),
    c("Disallow: /", "Allow: /a*b$"),
    c("Disallow: /", "Allow: /a?b=1$"),
    # No URL a crawler asks for.
    c("Disallow: /", "Allow: /a/../b$"),
    c("Disallow: /", "Allow: /100%$"),
    # No block of the whole site.
    c("Disallow: /b", "Allow: /$"),
    "Allow: /$",
    c("Disallow:", "Allow: /$")
  )) {
    txt <- aa_body("User-agent: *", rules)
    expect_identical(nrow(aa_rows(txt)), 0L, label = txt)
  }
})

test_that("a longer Disallow for one query is no reason to be silent", {
  # `/?session=` is blocked twice over; every other query by line 2 alone.
  txt <- aa_body("User-agent: *", "Disallow: /", "Allow: /$",
                 "Allow: /?ref=", "Disallow: /?ref=ads")
  expect_match(aa_rows(txt)$message, "opens '/' but not '/?x=1'",
               fixed = TRUE)
  expect_shut_out(txt, "/", c("?x=1", "?ref=ads"))
  # Where the first query tried is the one with a rule, another one is shown.
  txt <- aa_body("User-agent: *", "Disallow: /", "Allow: /$", "Allow: /?x=")
  expect_match(aa_rows(txt)$message, "opens '/' but not '/?y=2'",
               fixed = TRUE)
  expect_shut_out(txt, "/", "?y=2")
})

test_that("each group is judged by the rules its crawlers have", {
  # An Allow for queries in another group helps nobody here.
  txt <- aa_body("User-agent: a", "Disallow: /", "Allow: /$", "",
                 "User-agent: b", "Allow: /?", "", "User-agent: *",
                 "Allow: /?")
  expect_identical(aa_rows(txt)$line, 1L)
  expect_shut_out(txt, "/", "?x=1", token = "a")
  # In a second group of the same crawler it does.
  txt <- aa_body("User-agent: a", "Disallow: /", "Allow: /$", "",
                 "User-agent: a", "Allow: /?")
  expect_identical(nrow(aa_rows(txt)), 0L)
  # The block can stand in the second group, and be another line for each.
  txt <- aa_body("User-agent: a", "User-agent: b", "Allow: /$", "Allow: /p$",
                 "", "User-agent: a", "Disallow: /", "", "User-agent: b",
                 "Disallow: /*")
  rows <- aa_rows(txt)
  expect_identical(rows$line, 1L)
  expect_match(rows$message, paste(
    "These Allows open a path but not the same path with a query added:",
    "line 3 opens '/' but not '/?x=1' and line 4 opens '/p' but not '/p?x=1'."
  ), fixed = TRUE)
  for (token in c("a", "b")) {
    expect_shut_out(txt, "/p", "?x=1", token = token)
  }
})

test_that("a crawler whose own matcher opens the query is left out (#113)", {
  # Yandex ends the first group at the blank line, so YandexBot follows `*`.
  txt <- aa_body("User-agent: YandexBot", "", "User-agent: a", "Disallow: /",
                 "Allow: /$", "", "User-agent: *", "Allow: /")
  rows <- aa_rows(txt)
  expect_match(rows$message, "YandexBot", fixed = TRUE)
  expect_identical(aa_answers(txt, "/?x=1", "a", "google"), "disallow")
  expect_identical(aa_answers(txt, "/?x=1", "YandexBot", "yandex"), "allow")
  alone <- aa_body("User-agent: YandexBot", "Disallow: /", "Allow: /$", "",
                   "User-agent: YandexBot/3.0", "Allow: /")
  expect_identical(nrow(aa_rows(alone)), 0L)
  expect_identical(aa_answers(alone, "/?x=1", "YandexBot", "yandex"), "allow")
})

test_that("many such Allows are listed up to five, then counted", {
  txt <- aa_body("User-agent: *", "Disallow: /", sprintf("Allow: /p%d$", 1:7))
  rows <- aa_rows(txt)
  expect_identical(nrow(rows), 1L)
  expect_match(rows$message, "line 7 opens '/p5' but not '/p5?x=1'",
               fixed = TRUE)
  expect_match(rows$message, "2 more", fixed = TRUE)
  expect_no_match(rows$message, "/p6", fixed = TRUE)
})

test_that("a file past the work limit says so", {
  # A group of 120 crawlers, each with a group of its own too: every Allow is
  # read once for each of them.
  n <- 120L
  bots <- sprintf("User-agent: bot%s%s", rep(letters, each = 5L)[1:n],
                  rep(letters[1:5], 26L)[1:n])
  txt <- aa_body(bots, "Disallow: /", sprintf("Allow: /p%d$", 1:n),
                 rbind("", bots, sprintf("Disallow: /z%d", 1:n)))
  rows <- aa_rows(txt, "rule_check_stopped")
  rows <- rows[grepl("Disallow for the whole site", rows$message,
                     fixed = TRUE), ]
  expect_identical(nrow(rows), 1L)
  expect_match(rows$message, "This file has 120 Allow rules", fixed = TRUE)
  expect_match(rows$message, "open '/p[0-9]+' but not '/p[0-9]+[?]x=1'")
  full <- aa_rows(txt, c(aa_code, "rule_check_stopped"), robots_validate_full)
  expect_identical(full$code, aa_code)
  expect_match(full$message, "115 more", fixed = TRUE)
})

test_that("canonical message: allow_end_anchor_query", {
  rows <- aa_rows(aa_body("User-agent: *", "Disallow: /", "Allow: /$"))
  expect_snapshot(rows$message)
})
