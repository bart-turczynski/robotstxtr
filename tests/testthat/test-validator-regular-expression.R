# rule_regular_expression (#282): a rule written as a regular expression
# matches practically nothing, as robots.txt knows only `*` and a final `$`.

skip_on_cran()

re_code <- "rule_regular_expression"

re_body <- function(...) paste0(c("User-agent: *", ...), "\n", collapse = "")

re_rows <- function(..., code = re_code, validate = robots_validate_text) {
  d <- validate(re_body(...))$diagnostics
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

re_part <- function(pattern, message) {
  hit <- regmatches(message, regexec(pattern, message))[[1L]]
  if (length(hit) == 0L) NA_character_ else hit[[2L]]
}

# The rule on line 2 gets the warning, every reader lets the URL it names pass,
# and blocks it with the plain form in its place, `plain`, NA for none.
expect_regular <- function(rule, url, plain = NA_character_) {
  rows <- re_rows(paste("Disallow:", rule))
  expect_identical(rows$line, 2L, label = rule)
  expect_identical(rows$severity, "warning", label = rule)
  expect_identical(rows$directive, "disallow", label = rule)
  expect_match(rows$message, "blocks practically nothing", fixed = TRUE)
  expect_identical(re_part("It misses '([^']*)'", rows$message), url)
  expect_identical(
    re_part("The plain form is 'Disallow: ([^']*)'", rows$message), plain,
    label = rule
  )
  expect_setequal(re_answers(re_body(paste("Disallow:", rule)), url), "allow")
  if (!is.na(plain)) {
    expect_setequal(re_answers(re_body(paste("Disallow:", plain)), url),
                    "disallow")
  }
}

test_that("the four rules of the ticket get the warning", {
  expect_regular("/.*\\.pdf$", "/x.pdf", "/*.pdf$")
  expect_regular("/search/.*", "/search/x", "/search/")
  expect_regular("/[0-9]+/", "/1/")
  expect_regular("/(a|b)/", "/a/")
})

test_that("the plain form is there where each part has one reading", {
  expect_regular("/search/.*$", "/search/x", "/search/")
  expect_regular("/a/.*/b$", "/a/x/b", "/a/*/b$")
  expect_regular("/*\\.pdf$", "/x.pdf", "/*.pdf$")
  expect_regular("/\\.git/", "/.git/", "/.git/")
  expect_regular("/a\\.php\\?id=.*", "/a.php?id=x", "/a.php?id=")
  # One more reading, or nothing robots.txt can say.
  expect_regular("/a*\\.pdf", "/ax.pdf")
  expect_regular("/a\\.*", "/a.")
  expect_regular("/a\\.b?c", "/a.b?c")
  # An escaped `?`, and one before a parameter, is a `?` in the URL.
  expect_regular("/[0-9]\\?q=b$", "/1?q=b")
  expect_regular("/(red|blue)\\?lang=en$", "/red?lang=en")
  expect_regular("/[0-9]?q=b", "/1?q=b")
  expect_regular("/[0-9]?/b", "/1/b")
  expect_regular("/a/.+\\.pdf", "/a/x.pdf")
  expect_regular("/.*\\.(pdf|doc)$", "/x.pdf")
  expect_regular("/x/[a-z]{2}/p$", "/x/aa/p")
  expect_regular("/[a-z0-9_-]+\\.html", "/a.html")
  expect_regular("/(.*)\\.html", "/x.html")
})

test_that("one range written once per character gets the row", {
  hex <- strrep("[a-f0-9]", 8L)
  expect_regular(paste0("/shop/*-", hex, "-old"), "/shop/x-aaaaaaaa-old")
  expect_regular(paste0("/*/shop/*-", hex, "-old"), "/x/shop/x-aaaaaaaa-old")
  expect_regular("/shop/*-[a-f0-9]{8}-old", "/shop/x-aaaaaaaa-old")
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

test_that("a rule for dot files keeps the folder form silent in every group", {
  for (dot in c("/.*", "/*/.*", "*/.*", "/.", "/*/.*$")) {
    rows <- re_rows(paste("Disallow:", dot), "Disallow: /folder/.*",
                    "Disallow: /.*\\.pdf$", "User-agent: *",
                    "Allow: /folder/.*")
    expect_identical(rows$line, 4L, info = dot)
  }
  # The advice would open what is blocked now: merged groups, one crawler.
  txt <- re_body("Disallow: /folder/", "Disallow: /*/.*", "User-agent: *",
                 "Allow: /folder/.*")
  expect_setequal(re_answers(txt, "/folder/.env"), "allow")
  expect_setequal(re_answers(txt, "/folder/x"), "disallow")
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
  expect_match(rows$message, paste(
    "this Allow opens practically nothing. It misses '/a/x.html', for example."
  ), fixed = TRUE)
  expect_match(rows$message, "The plain form is 'Allow: /a/*.html$'",
               fixed = TRUE)
  expect_setequal(re_answers(txt, "/a/x.html"), "disallow")
  expect_setequal(re_answers(re_body("Disallow: /", "Allow: /a/*.html$"),
                             "/a/x.html"), "allow")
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

test_that("the row says what the plain form does on its own", {
  # Beside this Allow it blocks nothing.
  lines <- c("Disallow: /search/", "Allow: /search/")
  expect_setequal(re_answers(re_body(lines), "/search/x"), "allow")
  rows <- re_rows("Disallow: /search/.*", "Allow: /search/")
  expect_match(rows$message,
               "On its own, that line blocks URLs such as '/search/x'",
               fixed = TRUE)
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

test_that("following the advice changes only what the row says", {
  # Without a `$`, as Claude-User reads `/x.pdf/` as `/x.pdf`.
  adv_none(c("User-agent: *", "Disallow: /.*\\.pdf", "Disallow: /search/.*",
             "Disallow: /[0-9]+/"), re_code)
  adv_none(c("User-agent: foo", "Disallow: /", "Allow: /a/.*\\.html$", "",
             "User-agent: *", "Disallow: /b/.*"), re_code)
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
  many <- groups(re_body(rep("Disallow: /search/.*", 200L)))
  expect_identical(nrow(regex_rule_diagnostics(many)), 200L)
  # The rule and its plain form, by the three native readers.
  expect_identical(asked$n, 6L)
  asked$n <- 0L
  for (part in c("(a", "[0-9]", "\\.", ".*", "(a|b)")) {
    rule <- sprintf("Disallow: /%s", strrep(part, 4000L))
    long <- groups(re_body(rule))
    expect_identical(nrow(regex_rule_diagnostics(long)), 0L)
  }
  expect_identical(asked$n, 0L)
})

test_that("canonical message: rule_regular_expression", {
  rows <- re_rows("Disallow: /.*\\.pdf$", "Disallow: /[0-9]+/", "Allow: /a/",
                  "Allow: /a/.*")
  expect_snapshot(rows$message)
})
