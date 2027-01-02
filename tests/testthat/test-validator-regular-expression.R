# A rule that reads like a regular expression (#282).

skip_on_cran()

re_code <- "rule_regular_expression"

re_body <- function(...) paste0(c("User-agent: *", ...), "\n", collapse = "")

re_rows <- function(..., code = re_code) {
  d <- robots_validate_text(re_body(...))$diagnostics
  d[d$code %in% code, , drop = FALSE]
}

re_answers <- function(txt, path) {
  tokens <- c(google = "Googlebot", bing = "bingbot", yandex = "YandexBot",
              rfc9309 = "FooBot")
  vapply(names(tokens), function(engine) {
    robots_evaluate_text_v1(txt, paste0("https://example.test", path),
                            tokens[[engine]], engine,
                            engine)$results$url_decision
  }, "")
}

test_that("a warning needs a path all four matchers miss", {
  hex <- strrep("[a-f0-9]", 8L)
  rules <- c("/.*\\.pdf$", "/[0-9]+/", "/(a|b)/", "/[0-9]\\?q=test$",
             "/(red|blue)\\?lang=en$", "/x/[a-z]{2}/p$", "/.*\\.(pdf|doc)$",
             paste0("/shop/*-", hex, "-old"), "/shop/*-[a-f0-9]{8}-old")
  paths <- c("/x.pdf", "/0/", "/a/", "/0?q=test", "/red?lang=en", "/x/aa/p",
             "/x.pdf", "/shop/-aaaaaaaa-old", "/shop/-aaaaaaaa-old")
  expect_identical(regex_rule_sample(rules), paths)
  rows <- re_rows(paste("Disallow:", rules))
  expect_identical(rows$line, seq_along(rules) + 1L)
  expect_setequal(rows$severity, "warning")
  expect_setequal(rows$directive, "disallow")
  expect_true(all(grepl("Disallow may fail to block", rows$message,
                        fixed = TRUE)))
  for (i in seq_along(rules)) {
    txt <- re_body(paste("Disallow:", rules[i]))
    expect_setequal(re_answers(txt, paths[i]), "allow")
  }
})

test_that("a rule that may be meant as it stands stays silent", {
  rules <- c(
    "/.*", "*/.*", "/*/.*", "/.*/", "/index.*", "/*.*", "/*.", "*.", "/*.pdf$",
    "/a.b", "/?filter[price]=", "/*filter[10-20]", "/*[]=", "/[slug]/",
    "/Foo_(bar)", "/a(b)c|d", "/(", "/[", "/\\", "/\\temp\\.x", "/c++/",
    "/a+b", "/a?b", "/a{b}", "/^a", "/$", "/", "*",
    # `.*` after a name matches the files that start so, and words with a
    # hyphen are no range.
    "/setup.*", "/docs/setup.*", "/page-[in-work]/", "/*[data-name=x]*",
    "/a/.+", "/a.+b", "/my\\_page",
    # Nothing these steps can build a URL from.
    "/a\\.[^/]+/b", "/a.*\\.(?!png|svg).+$", "/a\\.(?:b|c)$"
  )
  rows <- re_rows(paste("Disallow:", rules), paste("Allow:", rules))
  expect_identical(rows$message, character())
  # No pattern of a path: rule_missing_leading_slash says that.
  rows <- re_rows("Disallow: ^/private/.*", "Disallow: .*\\.pdf$",
                  code = c(re_code, "rule_missing_leading_slash"))
  expect_setequal(rows$code, "rule_missing_leading_slash")
})

test_that("literal queries, hidden files and backslash paths stay quiet", {
  rules <- c("/?size=[0-9]", "/?opt=(a|b)", "/?next=/a/.*", "/a/.*css$",
             "/a/.*.js$", "/\\a\\.b", "/a/.*jpg", "/(a|b)*.html")
  expect_identical(re_rows(paste("Disallow:", rules))$line, integer())
})

test_that("the RFC matcher reads many rules together but decides each alone", {
  pattern <- c("/", "/a", "/a$", "/A", "/*.pdf$", "/.*\\.pdf$", "/robots.txt",
               "/%61", "/b", "/a*", "*", "/a", "/[0-9]+/")
  path <- c("/b", "/a", "/abc", "/a", "/x.pdf", "/x.pdf", "/robots.txt",
            "/a", "/a", "/abc", "/a", "/a", "/1/")
  bodies <- lapply(paste0("User-agent: *\nDisallow: ", pattern, "\n"),
                   charToRaw)
  expected <- !partial_allow_read("rfc9309", bodies, seq_along(path), path,
                                  rep("witness", length(path)))$allowed
  expect_identical(regex_rule_rfc(rep(pattern, 20L), rep(path, 20L)),
                   rep(expected, 20L))
})

test_that("an Allow gets the row in its own words", {
  txt <- re_body("Disallow: /", "Allow: /a/.*\\.html$")
  rows <- re_rows("Disallow: /", "Allow: /a/.*\\.html$")
  expect_identical(rows$line, 3L)
  expect_identical(rows$directive, "allow")
  expect_match(rows$message, "Allow may fail to open", fixed = TRUE)
  expect_setequal(re_answers(txt, "/a/x.html"), "disallow")
  # Even the straightforward PDF rewrite would change access.
  expect_setequal(re_answers(re_body("Disallow: /*.pdf$"), "/x.pdf"),
                  "disallow")
})

test_that("no other row advises on such a line as on a plain pattern", {
  other <- c("rule_end_anchor_query", "allow_end_anchor_query",
             "rule_slash_split", "allow_opens_for_some", "query_slash_encoded",
             "rule_query_parameter_position", "rule_query_parameter_valueless",
             "rule_check_stopped")
  for (rule in c("/.*\\.pdf$", "/a\\.html$", "/[0-9]+/", "/(a|b)/",
                 "/a/.*\\.html$", "/a\\.php\\?id=", "/(a|b)?/x\\.html",
                 # No row of its own, and still no plain pattern.
                 "/a\\.[^/]+/b$")) {
    for (lines in list(paste("Disallow:", rule),
                       c("Disallow: /", paste("Allow:", rule)))) {
      expect_identical(re_rows(lines, code = other)$code, character(),
                       info = rule)
    }
  }
  # A plain rule beside it keeps its row, which names it alone.
  rows <- re_rows("Disallow: /.*\\.pdf$", "Disallow: /*.doc$", code = other)
  expect_identical(rows$code, "rule_end_anchor_query")
  expect_match(rows$message, "The Disallow on line 3 blocks", fixed = TRUE)
})

test_that("only a line that some reader reads as a rule gets the row", {
  rule <- "Disallow: /.*\\.pdf$"
  rows <- function(txt, ...) {
    d <- validate_document_bytes(txt, "s", "network", max_bytes = length(txt),
                                 ...)$diagnostics
    d$line[d$code == re_code]
  }
  bytes <- charToRaw(re_body(rule))
  expect_identical(rows(bytes), 2L)
  expect_identical(rows(bytes, body_truncated = TRUE), 2L)
  # Before any group, and in a group that states a training preference.
  expect_identical(rows(charToRaw(paste0(rule, "\n", re_body(rule)))), 3L)
  token <- paste0("User-agent: __usage_ai-training\n", rule, "\n")
  expect_identical(rows(charToRaw(token)), integer())
  # What stood behind a NUL is unknown.
  at <- length(bytes) - 1L
  cut <- c(bytes[seq_len(at)], as.raw(0L), bytes[-seq_len(at)])
  expect_identical(rows(cut), integer())
})

test_that("each rule is asked about once, and a long line not at all", {
  asked <- new.env()
  asked$n <- 0L
  original <- partial_allow_read
  local_mocked_bindings(partial_allow_read = function(reader, bodies, ...) {
    asked$n <- asked$n + length(bodies)
    original(reader, bodies, ...)
  })
  groups <- function(txt) {
    validation_document(charToRaw(txt), charToRaw(txt), FALSE, NULL)$groups
  }
  many <- groups(re_body(rep("Disallow: /[0-9]+/", 200L)))
  expect_identical(nrow(regex_rule_diagnostics(many)), 200L)
  # One call for each of the three native readers.
  expect_identical(asked$n, 3L)
  asked$n <- 0L
  for (part in c("(a", "[0-9]", "\\.", ".*", "(a|b)")) {
    rule <- sprintf("Disallow: /%s", strrep(part, 4000L))
    long <- groups(re_body(rule))
    expect_identical(nrow(regex_rule_diagnostics(long)), 0L)
  }
  expect_identical(asked$n, 0L)
})

test_that("a folder wildcard never gets a regular expression warning", {
  for (dot in c("/*/.*", "/private/*/.*")) {
    lines <- c("Disallow: /private/", paste("Disallow:", dot),
               "User-agent: *", "Allow: /private/.*")
    expect_setequal(re_answers(re_body(lines), "/private/x"), "disallow")
    expect_identical(re_rows(lines)$line, integer())
  }
  expect_identical(re_rows("Disallow: /search/.*", "Allow: /search/",
                           "Allow: /a/.*/b$", "Disallow: /name.*")$line,
                   integer())
})

test_that("ambiguous queries and repeated groups get no guessed example", {
  for (rule in c("/[0-9]?filter.price=low$", "/([a-z][a-z]){2}/",
                 "/[0-9]?filter%5Bprice%5D=low$", "/(aa|bb){2}/")) {
    expect_identical(re_rows(paste("Disallow:", rule))$line, integer())
  }
})

test_that("the warning gives neither a replacement nor an example URL", {
  for (rule in c("/.*\\.pdf$", "/[0-9]\\?q=test$", "/(red|blue)\\?lang=en$",
                 "/%C3%A9\\.htm")) {
    rows <- re_rows("Disallow: /%c3%a9.htm", paste("Disallow:", rule),
                    paste("Allow:", rule))
    expect_identical(rows$line, 3:4)
    expect_false(any(grepl("It misses|plain form|already has|for example",
                           rows$message)))
  }
})

test_that("canonical message: rule_regular_expression", {
  rows <- re_rows("Disallow: /[0-9]+/")
  expect_snapshot(rows$message)
})
