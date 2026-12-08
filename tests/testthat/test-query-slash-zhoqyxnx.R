# ROBO-zhoqyxnx: query_slash_encoded, the query-`/` half of R8 in
# design/ai-reader-validation-rules.md. Claude-User writes each `/` of a
# URL's query as `%2F` before matching (observed 2026-11-26), so a Disallow
# whose query holds `/` does not stop it. One warning per file, on the first
# such Disallow, with a count of the others.

qs_rows <- function(body) {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == "query_slash_encoded", , drop = FALSE]
}

qs_codes <- function(body) robots_validate_text(body)$diagnostics$code

qs_star <- paste0(
  "Claude-User, Anthropic's fetcher, gets this rule through `User-agent: *` ",
  "and checks a URL's query with each '/' written as '%2F' (observed ",
  "2026-11-26), so this Disallow, whose query holds '/', does not stop ",
  "Claude-User. ChatGPT-User keeps '/' in the query (observed, one case)."
)
qs_named <- paste0(
  "This group names Claude-User, Anthropic's fetcher, which checks a URL's ",
  "query with each '/' written as '%2F' (observed 2026-11-26), so this ",
  "Disallow, whose query holds '/', does not stop Claude-User. ChatGPT-User ",
  "keeps '/' in the query (observed, one case)."
)

test_that("a `*` Disallow with `/` in its query is a warning", {
  r <- qs_rows("User-agent: *\nDisallow: /search?path=/a\n")
  expect_identical(r$line, 2L)
  expect_identical(r$severity, "warning")
  expect_identical(r$directive, "disallow")
  expect_identical(r$message, qs_star)
  # The negative control: the same rule with no `/` after its `?`.
  expect_false("query_slash_encoded" %in%
                 qs_codes("User-agent: *\nDisallow: /search?path=a\n"))
  # The fix the observation points to: `%2F` written in the rule.
  expect_false("query_slash_encoded" %in%
                 qs_codes("User-agent: *\nDisallow: /search?path=%2Fa\n"))
})

test_that("a group naming Claude-User overrides `*`", {
  for (token in c("Claude-User", "claude-user")) {
    r <- qs_rows(sprintf("User-agent: %s\nDisallow: /s?u=/x\n", token))
    expect_identical(r$line, 2L, label = token)
    expect_identical(r$severity, "warning", label = token)
    expect_identical(r$message, qs_named, label = token)
  }
  # The `*` rule is not Claude-User's once a group names it.
  body <- paste0("User-agent: *\nDisallow: /s?u=/x\n\n",
                 "User-agent: Claude-User\nDisallow: /p\n")
  expect_false("query_slash_encoded" %in% qs_codes(body))
  body <- paste0("User-agent: *\nDisallow: /s?u=/x\n\n",
                 "User-agent: Claude-User\nDisallow: /t?v=/y\n")
  expect_identical(qs_rows(body)$line, 5L)
  # A group Claude-User does not read draws none.
  expect_false("query_slash_encoded" %in%
                 qs_codes("User-agent: Foo\nDisallow: /s?u=/x\n"))
  # A versioned value names Claude-User on Google's reading.
  expect_identical(
    qs_rows("User-agent: Claude-User/1.0\nDisallow: /s?u=/x\n")$message,
    qs_named
  )
})

test_that("the pattern edge cases", {
  one <- function(value) {
    qs_codes(sprintf("User-agent: *\nDisallow: %s\n", value))
  }
  # An empty Disallow holds no query.
  expect_false("query_slash_encoded" %in% one(""))
  # A `/` only before the `?`.
  expect_false("query_slash_encoded" %in% one("/a/b?c=d"))
  expect_false("query_slash_encoded" %in% one("/a/b?"))
  # A `?` inside a `*` pattern: the text after the first written `?` counts.
  expect_true("query_slash_encoded" %in% one("/*?*/b"))
  expect_true("query_slash_encoded" %in% one("/*?u=/"))
  expect_true("query_slash_encoded" %in% one("/a?b?c=/d$"))
  # A `*` that could span the URL's `?` makes no query.
  expect_false("query_slash_encoded" %in% one("/a*/b"))
  # A value not led by `/` or `*` never matches (rule_missing_leading_slash).
  expect_false("query_slash_encoded" %in% one("a?b=/c"))
  expect_false("query_slash_encoded" %in% one("https://e.example/a?b=/c"))
  # A `/` after a `#` is a comment, not the rule.
  expect_false("query_slash_encoded" %in% one("/a?b #/c"))
  # An Allow never counts.
  expect_false("query_slash_encoded" %in%
                 qs_codes("User-agent: *\nDisallow: /p\nAllow: /s?u=/x\n"))
  # A Disallow an identical Allow ties restricts nothing.
  expect_false("query_slash_encoded" %in%
                 qs_codes("User-agent: *\nAllow: /s?u=/x\nDisallow: /s?u=/x\n"))
})

test_that("one row per file, on the first line, with a count", {
  body <- paste0("User-agent: *\nDisallow: /p\nDisallow: /a?b=/c\n",
                 "Allow: /q?r=/s\nDisallow: /d?e=/f\n\n",
                 "User-agent: Foo\nUser-agent: *\nDisallow: /g?h=/i\n")
  r <- qs_rows(body)
  expect_identical(r$line, 3L)
  expect_identical(r$message, paste0(
    qs_star, " It reads 2 other Disallow lines of this file the same way."
  ))
  r <- qs_rows("User-agent: *\nDisallow: /a?b=/c\nDisallow: /d?e=/f\n")
  expect_identical(r$message, paste0(
    qs_star, " It reads 1 other Disallow line of this file the same way."
  ))
})

test_that("lines past Google's 512,000-byte window do not count", {
  pad <- paste0(paste(rep(strrep("#", 99), 5300L), collapse = "\n"), "\n")
  # The only matching rule lies past the window.
  expect_false("query_slash_encoded" %in%
                 qs_codes(paste0("User-agent: *\nDisallow: /p\n", pad,
                                 "Disallow: /a?b=/c\n")))
  # One inside it keeps its row, and the one past it is not counted.
  r <- qs_rows(paste0("User-agent: *\nDisallow: /a?b=/c\n", pad,
                      "Disallow: /d?e=/f\n"))
  expect_identical(r$line, 2L)
  expect_identical(r$message, qs_star)
  # A Claude-User line past the window leaves Claude-User to `*`.
  r <- qs_rows(paste0("User-agent: *\nDisallow: /a?b=/c\n", pad,
                      "User-agent: Claude-User\nDisallow: /p\n"))
  expect_identical(r$message, qs_star)
})

test_that("edge inputs", {
  # A NUL before the token: the group names no crawler on Google's reading.
  nul_before <- c(charToRaw("User-agent: "), as.raw(0L),
                  charToRaw("Claude-User\nDisallow: /a?b=/c\n"))
  expect_false("query_slash_encoded" %in%
                 robots_validate_text(nul_before)$diagnostics$code)
  # Invalid UTF-8 in the rule: Claude-User reads a body that is not valid
  # UTF-8 decoded, so the row, a statement about it, is left out
  # (ROBO-gjhhpmaf).
  bad <- c(charToRaw("User-agent: *\nDisallow: /a?b=/"), as.raw(0xff),
           charToRaw("\n"))
  expect_identical(nrow(qs_rows(bad)), 0L)
  # A cut body: a line past the cut could name Claude-User.
  body <- charToRaw("User-agent: *\nDisallow: /a?b=/c\n")
  cut <- validate_document_bytes(body, "s", "supplied",
                                 max_bytes = length(body),
                                 body_truncated = TRUE)$diagnostics
  expect_false("query_slash_encoded" %in% cut$code)
})

test_that("many matching lines give one row, linear in the rules", {
  skip_on_cran()
  shape <- function(n) {
    paste0("User-agent: *\n",
           paste0("Disallow: /p", seq_len(n), "?u=/x\n", collapse = ""))
  }
  groups_of <- function(body) {
    validation_groups(as.data.frame(
      robotstxtr_validation_parse_(charToRaw(body)), stringsAsFactors = FALSE
    ))
  }
  found <- query_slash_diagnostics(groups_of(shape(5000L)))
  expect_identical(nrow(found), 1L)
  expect_identical(found$line, 2L)
  expect_match(found$message,
               "It reads 4999 other Disallow lines of this file the same way.",
               fixed = TRUE)
  skip_timing_tier()
  small <- groups_of(shape(50000L))
  large <- groups_of(shape(400000L))
  expect_linear_time(
    function() query_slash_diagnostics(small),
    function() query_slash_diagnostics(large),
    "query_slash_diagnostics", floor = 0.005
  )
})

test_that("a Disallow already matching the URLs is named (ROBO-gsidvwio)", {
  clause <- function(line) {
    sprintf(paste0(" Still, the Disallow on line %d already matches every ",
                   "URL this rule is written for, and no Allow lets ",
                   "Claude-User back in, so it stays out of them."), line)
  }
  # A plain prefix, before or after the rule.
  r <- qs_rows("User-agent: *\nDisallow: /search\nDisallow: /search?q=/x\n")
  expect_identical(r$line, 3L)
  expect_identical(r$message, paste0(qs_star, clause(2L)))
  r <- qs_rows("User-agent: *\nDisallow: /search?q=/x\nDisallow: /sea*\n")
  expect_identical(r$message, paste0(qs_star, clause(3L)))
  # `Disallow: /` covers a rule whose stem is `/`, or that is led by `*`.
  for (rule in c("/*?q=/x", "*?q=/x")) {
    expect_identical(
      qs_rows(sprintf("User-agent: *\nDisallow: %s\nDisallow: /\n",
                      rule))$message,
      paste0(qs_star, clause(3L)),
      label = rule
    )
  }
  # A `*` cover, its pieces found left to right.
  expect_identical(
    qs_rows("User-agent: *\nDisallow: /a/b/c?q=/x\nDisallow: /*b*c\n")$message,
    paste0(qs_star, clause(3L))
  )
  # An Allow at least as long as the cover that can reach those URLs wins
  # them back on the longest match; a shorter one, or one off the stem, does
  # not.
  for (allow in c("/search", "/sear", "/search?q=", "/*q=x")) {
    body <- paste0("User-agent: *\nAllow: ", allow, "\nDisallow: /sear\n",
                   "Disallow: /search?q=/x\n")
    expect_identical(qs_rows(body)$message, qs_star, label = allow)
  }
  for (allow in c("/sea", "/other/long/path")) {
    body <- paste0("User-agent: *\nAllow: ", allow, "\nDisallow: /sear\n",
                   "Disallow: /search?q=/x\n")
    expect_identical(qs_rows(body)$message, paste0(qs_star, clause(3L)),
                     label = allow)
  }
  # A pattern that would make a backtracking regex give up raises nothing.
  body <- paste0("User-agent: *\nDisallow: /", strrep("a", 5000L),
                 "?q=/x\nDisallow: /*a*a*a*a*a*a*a*a*a*b\n")
  expect_no_warning(r <- qs_rows(body))
  expect_identical(r$message, qs_star)
  # Before the count sentence, and for the first line only.
  r <- qs_rows(paste0("User-agent: *\nDisallow: /s?q=/x\n",
                      "Disallow: /t?q=/y\nDisallow: /s\n"))
  expect_identical(
    r$message,
    paste0(qs_star, clause(4L),
           " It reads 1 other Disallow line of this file the same way.")
  )
  # The negative controls: a `$` rule, a longer rule, another pattern, `.`
  # matched as itself, a rule Claude-User does not read.
  for (other in c("/search$", "/searchx", "/*.php")) {
    r <- qs_rows(paste0("User-agent: *\nDisallow: /search?q=/x\n",
                        "Disallow: ", other, "\n"))
    expect_identical(r$message, qs_star, label = other)
  }
  expect_identical(
    qs_rows("User-agent: *\nDisallow: /axb?q=/x\nDisallow: /a.b*\n")$message,
    qs_star
  )
  body <- paste0("User-agent: Foo\nDisallow: /search\n\n",
                 "User-agent: *\nDisallow: /search?q=/x\n")
  expect_identical(qs_rows(body)$message, qs_star)
  # An Allow-tied Disallow restricts nothing, so it covers nothing.
  body <- paste0("User-agent: *\nAllow: /search\nDisallow: /search\n",
                 "Disallow: /search?q=/x\n")
  expect_identical(qs_rows(body)$message, qs_star)
})
