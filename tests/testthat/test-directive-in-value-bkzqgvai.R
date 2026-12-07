# ROBO-bkzqgvai: a line whose value holds a second directive key, after a
# blank (`User-agent: * Disallow: /`) or glued on (`ExampleBotAllow: /`),
# from line breaks lost when the file was saved. `directive_in_value` states
# Google's reading only, then that Bing and Yandex may read the line
# differently. Fixtures are synthetic.

skip_slow_tier() # ROBO-vtckabwd: helper-slow-tier.R

dv_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")
dv_text <- function(...) robots_validate_text(dv_lines(...))
dv_codes <- function(x) {
  d <- x$diagnostics
  paste(d$line, d$code)
}
dv_rows <- function(x, code = "directive_in_value") {
  d <- x$diagnostics
  d[d$code == code, , drop = FALSE]
}

# Google's decision for `token` on `path`, the reading the rows state.
dv_google <- function(body, token, path) {
  r <- robots_evaluate_text_v1(body, paste0("https://example.com", path),
                               token, "google", "google")$results
  paste(r$url_decision, r$matched_line)
}

dv_ex1 <- dv_lines("User-agent: * Disallow: /private/",
                   "User-agent: ExampleBot", "Disallow: /")
dv_a <- dv_lines("User-agent: *", "Disallow: /", "",
                 "User-agent: ExampleBotAllow: /")
dv_b <- dv_lines("User-agent: *Disallow: /private/")
dv_c <- dv_lines("User-agent: *", "Disallow: /admin/Crawl-delay: 10")

dv_others <- " Bing and Yandex may read the line differently."
dv_lead <- function(key, column, rest, apply = TRUE) {
  sprintf(paste0("The value holds the directive key `%s` at byte column %d. ",
                 "Google reads the text from `%s` on as part of this line's ",
                 "value, so Google does not %s."), key, column, key,
          if (apply) sprintf("apply `%s`", rest) else
            sprintf("read `%s` as a line of its own", rest))
}
dv_star <- " Google reads this line as `User-agent: *`."
dv_path <- function(whole) {
  sprintf(" Google reads the whole value, `%s`, as the rule's path.", whole)
}
dv_stack <- function(line, rules, who) {
  sprintf(paste0(" Google joins the User-agent line after it (line %d) to ",
                 "this group, so the group's rules (%s) apply to %s."),
          line, rules, who)
}
dv_every <- "`*` too, so to every crawler without a group of its own"

# The Google claims each message makes, on the Google backend.
test_that("Google's reading of the ticket's examples", {
  # Line 1 is `User-agent: *` with no rule of its own; line 2 joins its
  # group, so line 3 applies to every crawler.
  expect_identical(dv_google(dv_ex1, "OtherBot", "/private/x"), "disallow 3")
  expect_identical(dv_google(dv_ex1, "ExampleBot", "/private/x"),
                   "disallow 3")
  # The hidden rule is not applied.
  expect_identical(
    dv_google(dv_lines("User-agent: * Disallow: /"), "OtherBot", "/page"),
    "allow NA"
  )
  expect_identical(
    dv_google(dv_lines("User-agent: ExampleBot Disallow: /"), "ExampleBot",
              "/page"),
    "allow NA"
  )
  # ExampleBot gets the `*` group: line 4 names `ExampleBotAllow` only.
  expect_identical(dv_google(dv_a, "ExampleBot", "/page"), "disallow 2")
  # No rules at all: `*Disallow` is no `*` line.
  expect_identical(dv_google(dv_b, "ExampleBot", "/private/x"), "allow NA")
  # The path is `/admin/Crawl-delay: 10`, which `/admin/x` does not match.
  expect_identical(dv_google(dv_c, "ExampleBot", "/admin/x"), "allow NA")
})

test_that("Google's reading of the stacks and rule values", {
  # The token read on a spaced line joins the next group.
  body <- dv_lines("User-agent: Foo Disallow: /x", "User-agent: Bar",
                   "Disallow: /y")
  expect_identical(dv_google(body, "Foo", "/y"), "disallow 3")
  expect_identical(dv_google(body, "Foo", "/x"), "allow NA")
  # On a glued line the token read is `FooAllow`; `Foo` gets no rules.
  body <- dv_lines("User-agent: FooAllow: /x", "User-agent: Bar",
                   "Disallow: /y")
  expect_identical(dv_google(body, "FooAllow", "/y"), "disallow 3")
  expect_identical(dv_google(body, "Foo", "/y"), "allow NA")
  # A rule's whole value is its path.
  body <- dv_lines("User-agent: *", "Disallow: /a Allow: /b")
  expect_identical(dv_google(body, "Foo", "/b"), "allow NA")
  expect_identical(dv_google(body, "Foo", "/a Allow: /b"), "disallow 2")
  # The sitemap URL is the whole value on Google's parser.
  parsed <- robotstxtr_validation_parse_(charToRaw(
    "Sitemap: https://example.com/s.xml Crawl-delay: 5\n"
  ))
  expect_identical(parsed$value[[1L]],
                   "https://example.com/s.xml Crawl-delay: 5")
})

test_that("consistency with the package's backend", {
  # Not evidence of what Bing or Yandex do; no message text depends on it.
  run <- function(body, path, backend, token) {
    r <- robots_evaluate_text_v1(body, paste0("https://example.com", path),
                                 token, "google", backend)$results
    paste(r$url_decision, r$matched_line)
  }
  expect_identical(run(dv_ex1, "/private/x", "bing", "bingbot"), "allow NA")
  expect_identical(run(dv_ex1, "/private/x", "yandex", "Yandex"), "allow NA")
  expect_identical(run(dv_a, "/page", "bing", "bingbot"), "disallow 2")
  expect_identical(run(dv_a, "/page", "yandex", "Yandex"), "disallow 2")
})

test_that("the ticket's examples get one row on the line", {
  expect_identical(dv_codes(robots_validate_text(dv_ex1)),
                   c("1 directive_in_value", "1 wildcard_group_not_obeyed"))
  # no_rules stays.
  expect_identical(dv_codes(dv_text("User-agent: * Disallow: /")),
                   c("1 directive_in_value", "NA no_rules"))
  # It replaces the user_agent_cut row.
  expect_identical(dv_codes(dv_text("User-agent: ExampleBot Disallow: /")),
                   c("1 directive_in_value", "NA no_rules"))
  expect_identical(dv_codes(robots_validate_text(dv_a)),
                   c("4 directive_in_value", "1 wildcard_group_not_obeyed"))
  expect_identical(dv_codes(robots_validate_text(dv_b)),
                   c("1 directive_in_value", "NA no_rules"))
  # rule_inner_whitespace stays.
  expect_identical(dv_codes(robots_validate_text(dv_c)),
                   c("2 rule_inner_whitespace", "2 directive_in_value",
                     "1 wildcard_group_not_obeyed"))
  row <- dv_rows(robots_validate_text(dv_ex1))
  expect_identical(row$severity, "warning")
  expect_identical(row$directive, "user-agent")
  expect_identical(row$raw_text, "User-agent: * Disallow: /private/")
})

test_that("example 1 names the hidden rule and Google's stack", {
  expect_identical(
    dv_rows(robots_validate_text(dv_ex1))$message,
    paste0(dv_lead("Disallow:", 15L, "Disallow: /private/"), dv_star,
           dv_stack(2L, "line 3", dv_every), dv_others)
  )
})

test_that("`User-agent: * Disallow: /` alone names the rule Google drops", {
  expect_identical(
    dv_rows(dv_text("User-agent: * Disallow: /"))$message,
    paste0(dv_lead("Disallow:", 15L, "Disallow: /"), dv_star, dv_others)
  )
  expect_identical(
    dv_rows(dv_text("User-agent: ExampleBot Disallow: /"))$message,
    paste0(dv_lead("Disallow:", 24L, "Disallow: /"),
           " Google's matcher reads the User-agent value as `ExampleBot`, ",
           "the text before `Disallow:`.", dv_others)
  )
})

test_that("example A names ExampleBot and the lost Allow, no such crawler", {
  message <- dv_rows(robots_validate_text(dv_a))$message
  expect_identical(message, paste0(
    dv_lead("Allow:", 23L, "Allow: /"),
    " Google's matcher reads the User-agent value only up to its first ",
    "character outside letters, '_' and '-', as `ExampleBotAllow`, not as ",
    "`ExampleBot`, the text before `Allow:`. Unless another group names it, ",
    "a crawler going by `ExampleBot` gets the `User-agent: *` group from ",
    "Google's matcher.", dv_others
  ))
  expect_false(grepl("crawler[^.]*ExampleBotAllow", message))
  # Without a `*` group, and in a `*` group.
  expect_match(
    dv_rows(dv_text("User-agent: ExampleBotAllow: /"))$message,
    paste0("a crawler going by `ExampleBot` gets no rules from Google's ",
           "matcher: the file has no `User-agent: *` group."), fixed = TRUE
  )
  # With the exception for Google's crawlers that ignore `*` (ROBO-nevtpzhe).
  expect_true(endsWith(
    dv_rows(dv_text("User-agent: *", "User-agent: ExampleBotAllow: /",
                    "Disallow: /x"))$message,
    paste0("a crawler going by `ExampleBot` still gets this group from ",
           "Google's matcher, since the group also names `User-agent: *`. ",
           "Google's crawlers that ignore `*` (AdsBot-Google, ",
           "AdsBot-Google-Mobile, Mediapartners-Google and APIs-Google) do ",
           "not get it through its `User-agent: *` line.", dv_others)
  ))
})

test_that("example B names no crawler and no `*` line", {
  expect_identical(
    dv_rows(robots_validate_text(dv_b))$message,
    paste0(dv_lead("Disallow:", 14L, "Disallow: /private/"),
           " Google's matcher reads no product token from the User-agent ",
           "value, as it reads one only from a leading run of letters, '_' ",
           "and '-', so on Google this line names no crawler and `*`, the ",
           "text before `Disallow:`, is not read as `User-agent: *`.",
           dv_others)
  )
})

test_that("example C names the lost Crawl-delay and the rule's path", {
  expect_identical(
    dv_rows(robots_validate_text(dv_c))$message,
    paste0(dv_lead("Crawl-delay:", 18L, "Crawl-delay: 10", apply = FALSE),
           dv_path("/admin/Crawl-delay: 10"), dv_others)
  )
})

test_that("each value type and each key is read", {
  x <- dv_text("User-agent: *", "Allow: /a Disallow: /b",
               "Disallow: /c allow: /d",
               "Sitemap: https://example.com/s.xml Crawl-delay: 5",
               "Crawl-delay: 5 Host: example.com",
               "Host: example.com User-agent: x",
               "Disallow: /e Sitemap: https://example.com/s.xml",
               "User-agent: Foo DISALLOW: /")
  row <- dv_rows(x)
  expect_identical(row$line, 2:8)
  expect_identical(row$directive, c("allow", "disallow", "sitemap",
                                    "crawl-delay", "host", "disallow",
                                    "user-agent"))
  expect_identical(
    sub(paste0("^The value holds the directive key `([^`]*)` at byte ",
               "column ([0-9]+).*"), "\\1 \\2", row$message),
    c("Disallow: 11", "allow: 14", "Crawl-delay: 36", "Host: 16",
      "User-agent: 19", "Sitemap: 14", "DISALLOW: 17")
  )
  expect_identical(
    row$message[[3L]],
    paste0(dv_lead("Crawl-delay:", 36L, "Crawl-delay: 5", apply = FALSE),
           " Google reads the whole value, `https://example.com/s.xml ",
           "Crawl-delay: 5`, as the sitemap URL.", dv_others)
  )
  expect_identical(
    row$message[[4L]],
    paste0(dv_lead("Host:", 16L, "Host: example.com", apply = FALSE),
           dv_others)
  )
  # The Sitemap value keeps invalid_sitemap_url: the byte precheck refuses
  # its raw spaces (ROBO-ujuviczh), which the WHATWG URL Standard would
  # escape as `%20`. Both rows fire; the row above still names the key.
  expect_true("4 invalid_sitemap_url" %in% dv_codes(x))
})

test_that("a spaced key in any case, a glued key in its usual spelling", {
  x <- dv_text("User-agent: *", "Disallow: /c allow: /d",
               "Disallow: /eDisallow: /f", "Disallow: /swallow:x",
               "Disallow: /gdisallow: /h", "Disallow: /i Allow : /j",
               "Disallow: /k\tSITEMAP:/l")
  expect_identical(dv_rows(x)$line, c(2L, 3L, 6L, 7L))
  expect_match(dv_rows(x)$message[[3L]], "`Allow :` at byte column 14",
               fixed = TRUE)
})

test_that("a key needs its colon", {
  x <- dv_text("User-agent: ExampleBot Disallow /", "User-agent: Bar",
               "Disallow: /x Allow /y", "Disallow: /allowance/",
               "Disallow: /a:b")
  expect_identical(nrow(dv_rows(x)), 0L)
  expect_true("1 user_agent_cut" %in% dv_codes(x))
})

test_that("the hidden line's user_agent_cut row is replaced, no other", {
  x <- dv_text("User-agent: *", "Disallow: /", "",
               "User-agent: ExampleBotAllow: /", "User-agent: Other/1.0",
               "Disallow: /x")
  codes <- dv_codes(x)
  expect_true("4 directive_in_value" %in% codes)
  expect_false("4 user_agent_cut" %in% codes)
  expect_true("5 user_agent_cut" %in% codes)
})

test_that("a pointer to the line's cut names directive_in_value", {
  # A joined row naming the hidden line.
  x <- dv_text("User-agent: *", "Disallow: /x", "User-agent: Foo Allow: /a",
               "Sitemap: https://example.com/s.xml", "User-agent: Bar",
               "Disallow: /")
  joined <- dv_rows(x, "user_agent_joined_across_directive")$message
  expect_match(joined, paste0("Google's matcher reads only a product token ",
                              "from `Foo Allow: /a` (line 3) and takes the ",
                              "agent to be that token; see the ",
                              "directive_in_value row."), fixed = TRUE)
  # The hidden row points to the joined row of the line after it.
  expect_match(dv_rows(x)$message,
               "See the user_agent_joined_across_directive row on line 5.",
               fixed = TRUE)
  # Beside a cut line without a hidden key.
  x <- dv_text("User-agent: *", "Disallow: /x", "User-agent: Foo Allow: /a",
               "User-agent: Baz/1.0", "Sitemap: https://example.com/s.xml",
               "User-agent: Bar", "Disallow: /")
  joined <- dv_rows(x, "user_agent_joined_across_directive")$message
  expect_match(joined, "see the user_agent_cut and directive_in_value rows.",
               fixed = TRUE)
})

test_that("rows naming agents leave a hidden User-agent line out", {
  # A group whose only agent line hides a key draws no wildcard row; the
  # one wildcard-named row is wildcard_group_not_obeyed on the `*` group
  # (ROBO-frmysrfv).
  d <- robots_validate_text(dv_a)$diagnostics
  expect_identical(
    paste(d$line, d$code)[grepl("^wildcard|^allow_reopens_wildcard", d$code)],
    "1 wildcard_group_not_obeyed"
  )
  # In a mixed group the glued name is dropped.
  x <- dv_text("User-agent: *", "Disallow: /", "", "User-agent: GoodBot",
               "User-agent: ExampleBotAllow: /", "Disallow: /tmp")
  wild <- dv_rows(x, "wildcard_disallows_not_inherited")
  expect_identical(wild$line, 4L)
  expect_match(wild$message, "^GoodBot obeys only this group")
  expect_false(grepl("ExampleBot", wild$message, fixed = TRUE))
  # A repeated `*` group: the hidden line is owned.
  x <- dv_text("User-agent: *", "Disallow: /a",
               "User-agent: * Disallow: /b", "Disallow: /c")
  expect_identical(dv_codes(x),
                   c("3 directive_in_value", "1 wildcard_group_not_obeyed"))
  # The same with a plain `*` line draws the repeat.
  x <- dv_text("User-agent: *", "Disallow: /a", "User-agent: *",
               "Disallow: /c")
  expect_identical(dv_codes(x), c("3 user_agent_repeated_group",
                                  "1 wildcard_group_not_obeyed"))
  # A duplicate in one group.
  x <- dv_text("User-agent: Foo", "User-agent: Foo Allow: /", "Disallow: /")
  expect_identical(dv_codes(x), "2 directive_in_value")
})

test_that("Google's stack follows the line's group", {
  # No rules in the group.
  expect_identical(
    dv_rows(dv_text("User-agent: * Disallow: /x", "User-agent: Foo"))$message,
    paste0(dv_lead("Disallow:", 15L, "Disallow: /x"), dv_star,
           " Google joins the User-agent line after it (line 2) to this ",
           "group.", dv_others)
  )
  # The token Google reads, spaced and glued.
  expect_identical(
    dv_rows(dv_text("User-agent: Foo Disallow: /x", "User-agent: Bar",
                    "Disallow: /y"))$message,
    paste0(dv_lead("Disallow:", 17L, "Disallow: /x"),
           " Google's matcher reads the User-agent value as `Foo`, the text ",
           "before `Disallow:`.",
           dv_stack(2L, "line 3",
                    "the token `Foo` Google reads from this line too"),
           dv_others)
  )
  expect_match(
    dv_rows(dv_text("User-agent: FooAllow: /x", "User-agent: Bar",
                    "Disallow: /y"))$message,
    dv_stack(2L, "line 3",
             "the token `FooAllow` Google reads from this line too"),
    fixed = TRUE
  )
  # No token: the line adds no crawler.
  expect_match(
    dv_rows(dv_text("User-agent: *Allow: /x", "User-agent: Bar",
                    "Disallow: /y"))$message,
    paste0(" Google joins the User-agent line after it (line 2) to this ",
           "group, to which this line adds no crawler."), fixed = TRUE
  )
  # A rule between: the next User-agent line starts a group of its own.
  expect_identical(
    dv_rows(dv_text("User-agent: * Disallow: /x", "Disallow: /z",
                    "User-agent: Foo", "Disallow: /"))$message,
    paste0(dv_lead("Disallow:", 15L, "Disallow: /x"), dv_star, dv_others)
  )
  # The group's rules, listed as joined rows list them.
  expect_match(
    dv_rows(dv_text("User-agent: * Disallow: /x", "User-agent: Foo",
                    paste0("Disallow: /p", 1:7)))$message,
    dv_stack(2L, "lines 3-9 (7 rules)", dv_every), fixed = TRUE
  )
})

test_that("the row states no Bing or Yandex reading", {
  bodies <- list(
    dv_ex1, dv_a, dv_b, dv_c, dv_lines("User-agent: * Disallow: /"),
    dv_lines("User-agent: *", "Allow: /a Disallow: /b",
             "Sitemap: https://example.com/s.xml Host: x",
             "Crawl-delay: 5 Host: x", "Host: x Allow: /")
  )
  for (body in bodies) {
    for (message in dv_rows(robots_validate_text(body))$message) {
      expect_true(endsWith(message, dv_others), label = message)
      expect_false(grepl("no engine", message, fixed = TRUE), label = message)
      # The generic clause is the only sentence naming either engine.
      expect_identical(
        lengths(regmatches(message, gregexpr("Bing|Yandex", message))), 2L,
        label = message
      )
    }
  }
})

test_that("values without a directive key and its colon draw nothing new", {
  for (body in list(
    dv_lines("User-agent: *", "Disallow: /a:b", "Disallow: /allowance/",
             "Disallow: /swallow:x", "Disallow: /x?user-agent=y"),
    dv_lines("User-agent: ExampleBot/1.0", "Disallow: /"),
    dv_lines("User-agent: Example Bot", "Disallow: /"),
    dv_lines("User-agent: *", "Disallow: /",
             "Sitemap: https://example.com/sitemap.xml"),
    dv_lines("Host: example.com", "Crawl-delay: 10"),
    dv_lines("User-agent: * # Disallow: /", "Disallow: /q"),
    dv_lines("User-agent: *", "Disallow:", "Allow:")
  )) {
    expect_identical(nrow(dv_rows(robots_validate_text(body))), 0L,
                     label = body)
  }
})

test_that("the value is read as bytes, as Google's parser reads it", {
  # Invalid UTF-8 and Latin-1 before the key: still found, columns in bytes.
  for (byte in list(as.raw(0xe9), as.raw(c(0xc3, 0x28)))) {
    body <- c(charToRaw("User-agent: *\nDisallow: /caf"), byte,
              charToRaw(" Allow: /\n"))
    row <- dv_rows(robots_validate_text(body))
    expect_identical(row$line, 2L)
    expect_match(row$message, sprintf("at byte column %d.",
                                      16L + length(byte)), fixed = TRUE)
  }
  # A NUL before the key: Google never reads it.
  body <- c(charToRaw("User-agent: *\nDisallow: /a"), as.raw(0),
            charToRaw(" Allow: /\n"))
  expect_identical(nrow(dv_rows(robots_validate_text(body))), 0L)
  # Past the line buffer: Google never reads it.
  x <- dv_text("User-agent: *",
               paste0("Disallow: /", strrep("a", 16700L), " Allow: /"))
  expect_identical(nrow(dv_rows(x)), 0L)
  # CR-only line ends are Google's lines.
  x <- robots_validate_text(
    "User-agent: * Disallow: /x\rUser-agent: Foo\rDisallow: /\r"
  )
  expect_identical(dv_rows(x)$message,
                   paste0(dv_lead("Disallow:", 15L, "Disallow: /x"), dv_star,
                          dv_stack(2L, "line 3", dv_every), dv_others))
  # A BOM on line 1 counts in the column.
  body <- c(as.raw(c(0xef, 0xbb, 0xbf)),
            charToRaw("User-agent: * Disallow: /x\n"))
  expect_match(dv_rows(robots_validate_text(body))$message,
               "at byte column 18.", fixed = TRUE)
  # Leading blanks and a blank before the line's own colon.
  x <- dv_text("User-agent: *", "  Disallow : /x Allow: /y")
  expect_match(dv_rows(x)$message, "`Allow:` at byte column 17.",
               fixed = TRUE)
})

test_that("several keys: the first is named, the rest counted", {
  x <- dv_text("User-agent: *", "Disallow: /k Allow: /l Disallow: /m Host: n")
  expect_identical(
    dv_rows(x)$message,
    paste0(dv_lead("Allow:", 14L, "Allow: /l Disallow: /m Host: n"),
           " The value holds 2 more directive keys after it.",
           dv_path("/k Allow: /l Disallow: /m Host: n"), dv_others)
  )
  x <- dv_text("User-agent: *", "Disallow: /k Allow: /l Host: n")
  expect_match(dv_rows(x)$message,
               " The value holds 1 more directive key after it.",
               fixed = TRUE)
})

test_that("a backtick is escaped and a long value cut", {
  x <- dv_text("User-agent: *", "Disallow: /a`b Allow: /`c")
  expect_identical(dv_rows(x)$message,
                   paste0(dv_lead("Allow:", 16L, "Allow: /\\x60c"),
                          dv_path("/a\\x60b Allow: /\\x60c"), dv_others))
  long <- strrep("b", 100L)
  x <- dv_text("User-agent: *", sprintf("Disallow: /x Allow: /%s", long))
  expect_match(dv_rows(x)$message,
               paste0("apply `Allow: /", strrep("b", 52L), "...`."),
               fixed = TRUE)
})

# Upper-case keys holding `I`, which a Turkish locale would not fold to `i`.
dv_upper <- dv_lines("User-agent: *", "Disallow: /a DISALLOW: /b",
                     "Disallow: /c SITEMAP: /d",
                     "Disallow: /e CRAWL-DELAY: 1",
                     "Disallow: /f USER-AGENT: x")

test_that("upper-case keys fold byte by byte", {
  expect_identical(dv_rows(robots_validate_text(dv_upper))$line, 2:5)
})

# The suite's locale legs run every test under these LC_CTYPEs too; this
# test also sets them where the platform has them.
for (locale in readLines(test_path("fixtures", "case-folding-locales.txt"))) {
  test_that(paste("upper-case keys fold the same under", locale), {
    old <- Sys.getlocale("LC_CTYPE")
    on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
    set <- suppressWarnings(Sys.setlocale("LC_CTYPE", locale))
    skip_if_not(identical(set, locale), paste(locale, "is not available"))
    expect_identical(dv_rows(robots_validate_text(dv_upper))$line, 2:5)
  })
}

test_that("a body over 512,000 bytes leaves out the effect after the line", {
  body <- paste0("User-agent: * Disallow: /x\n",
                 strrep("# filler\n", 57000L), "User-agent: Foo\n",
                 "Disallow: /\n")
  expect_gt(nchar(body, "bytes"), 512000L)
  expect_identical(
    dv_rows(robots_validate_text(body))$message,
    paste0(dv_lead("Disallow:", 15L, "Disallow: /x"), dv_star,
           " The file is over 512,000 bytes, past what Google reads, so ",
           "what the line does to the lines after it is not stated.",
           dv_others)
  )
})

test_that("a cut body says lines past the cut were not read", {
  bytes <- charToRaw(dv_ex1)
  x <- validate_document_bytes(bytes, "supplied", "text",
                               body_truncated = TRUE)
  row <- x$diagnostics[x$diagnostics$code == "directive_in_value", ]
  expect_match(row$message, paste0(" The body was cut, and lines past the ",
                                   "cut were not read.", dv_others, "$"))
})

# Best of five; bodies with a hidden key against the same bodies with a key
# that is none, so only the row's own cost is compared. The limits are over
# twice today's ratios (about 1.5 stacked and 1.3 for rules).
dv_time <- function(body) {
  min(vapply(1:5, function(i) {
    system.time(robots_validate_text(body))[["elapsed"]]
  }, 0))
}

# The messages of `hidden` hidden User-agent lines stacked above one run of
# `rules` rules, timed on their own, best of five: each names the same run,
# so its cost must not grow with the run.
dv_time_messages <- function(rules, hidden = 2000L) {
  bytes <- charToRaw(paste0(
    strrep("User-agent: x Disallow: /y\n", hidden),
    paste0("Disallow: /p", seq_len(rules), "\n", collapse = "")
  ))
  parsed <- as.data.frame(robotstxtr_validation_parse_(bytes),
                          stringsAsFactors = FALSE)
  raw_lines <- split_validation_lines(bytes)
  groups <- validation_groups(parsed, raw_lines)
  found <- directive_in_value_rows(parsed, raw_lines)
  groups$agents$hidden <- groups$agents$line %in% found$line
  min(vapply(1:5, function(k) {
    system.time(
      directive_in_value_messages(found, groups, FALSE, integer(), FALSE,
                                  FALSE)
    )[["elapsed"]]
  }, 0))
}

test_that("the row stays linear (ROBO-dbvmxcfw)", {
  skip_on_cran()
  skip_timing_tier()
  # Stacked hidden User-agent lines, all one group on Google.
  stacked <- function(key) {
    paste0(paste0("User-agent: a", 1:6000, " ", key, ": /x\n",
                  collapse = ""), "Disallow: /\n")
  }
  expect_lt(dv_time(stacked("Disallow")),
            3.25 * max(dv_time(stacked("Dxsallow")), 0.05))
  # One group of rules each hiding a key.
  rules <- function(key) {
    paste0("User-agent: *\n", paste0("Disallow: /p", 1:6000, " ", key,
                                     ": /q\n", collapse = ""))
  }
  expect_lt(dv_time(rules("Allow")),
            2.75 * max(dv_time(rules("Alxow")), 0.05))
  # Many hidden lines above one long run of rules: 32 times the rules,
  # about the same time.
  expect_lt(dv_time_messages(16000L),
            2.5 * max(dv_time_messages(500L), 0.05))
})

# Fix round 1 (review 1 of ROBO-bkzqgvai).

test_that("the fallback names this group when a line of it names the token", {
  for (name in c("ExampleBot", "examplebot")) {
    body <- dv_lines("User-agent: *", "Disallow: /", "",
                     paste("User-agent:", name),
                     "User-agent: ExampleBotAllow: /", "Disallow: /x")
    row <- dv_rows(robots_validate_text(body))
    expect_identical(row$line, 5L)
    expect_match(row$message, paste0(
      "`ExampleBot`, the text before `Allow:`. A crawler going by ",
      "`ExampleBot` still gets this group from Google's matcher, since ",
      "line 4 of the group names it.", dv_others, "$"
    ))
    expect_false(grepl("User-agent: *` group", row$message, fixed = TRUE))
    # Google gives ExampleBot this group, not the `*` group.
    expect_identical(dv_google(body, "ExampleBot", "/x"), "disallow 6")
    expect_identical(dv_google(body, "ExampleBot", "/page"), "allow NA")
  }
})

test_that("Google's reading of the other fallback variants", {
  # No `*` group: ExampleBot gets no rules; the group is FooAllow's.
  body <- dv_lines("User-agent: ExampleBotAllow: /", "Disallow: /x")
  expect_match(dv_rows(robots_validate_text(body))$message,
               "gets no rules from Google's matcher", fixed = TRUE)
  expect_identical(dv_google(body, "ExampleBot", "/x"), "allow NA")
  expect_identical(dv_google(body, "ExampleBotAllow", "/x"), "disallow 2")
  # A `*` line in the group: ExampleBot gets this group.
  body <- dv_lines("User-agent: *", "User-agent: ExampleBotAllow: /",
                   "Disallow: /x")
  expect_match(dv_rows(robots_validate_text(body))$message,
               "still gets this group from Google's matcher, since the group",
               fixed = TRUE)
  expect_identical(dv_google(body, "ExampleBot", "/x"), "disallow 3")
  # A line that adds no crawler to the group it joins: a second `*` line,
  # and a line with no token.
  body <- dv_lines("User-agent: * Disallow: /a", "User-agent: *",
                   "Disallow: /b")
  expect_identical(dv_google(body, "OtherBot", "/b"), "disallow 3")
  expect_identical(dv_google(body, "OtherBot", "/a"), "allow NA")
  body <- dv_lines("User-agent: *Allow: /x", "User-agent: Bar", "Disallow: /y")
  expect_identical(dv_google(body, "Bar", "/y"), "disallow 3")
  expect_identical(dv_google(body, "OtherBot", "/y"), "allow NA")
})

test_that("a hidden line is not the name it looks like in the group checks", {
  # Not a duplicate: no advice to delete the only clean `*` line.
  x <- dv_text("User-agent: * Disallow: /a", "User-agent: *", "Disallow: /b")
  expect_identical(dv_codes(x),
                   c("1 directive_in_value", "1 wildcard_group_not_obeyed"))
  # A `*` line joined to a `*` group adds no crawler.
  expect_identical(dv_rows(x)$message, paste0(
    dv_lead("Disallow:", 15L, "Disallow: /a"), dv_star,
    " Google joins the User-agent line after it (line 2) to this group, to ",
    "which this line adds no crawler.", dv_others
  ))
  # Not an earlier group: no repeated-group row naming the hidden line.
  x <- dv_text("User-agent: Foo Allow: /a", "Disallow: /x", "",
               "User-agent: Foo", "Disallow: /y")
  expect_identical(dv_codes(x), "1 directive_in_value")
})

test_that("every pointer to a hidden line's cut names directive_in_value", {
  note <- paste0("Google's matcher reads only a product token from ",
                 "`Foo Allow: /a` (line %d) and takes the agent to be that ",
                 "token; see the directive_in_value row.")
  # ai_training_token_stacked.
  x <- dv_text("User-agent: Foo Allow: /a", "Crawl-delay: 1",
               "User-agent: __usage_ai-training", "Disallow: /")
  expect_true(endsWith(dv_rows(x, "ai_training_token_stacked")$message,
                       sprintf(note, 1L)))
  # empty_disallow_with_full_block.
  x <- dv_text("User-agent: *", "Disallow: /", "", "User-agent: Foo Allow: /a",
               "Disallow:", "Disallow: /")
  expect_true(endsWith(dv_rows(x, "empty_disallow_with_full_block")$message,
                       sprintf(note, 4L)))
  # user_agent_joined_across_blank.
  x <- dv_text("User-agent: Foo Allow: /a", "", "User-agent: Bar",
               "Disallow: /x")
  expect_true(endsWith(dv_rows(x, "user_agent_joined_across_blank")$message,
                       sprintf(note, 1L)))
  # duplicate_rule, all cut lines hidden, and beside a plain cut line.
  x <- dv_text("User-agent: Foo Allow: /a", "Disallow: /x", "",
               "User-agent: Foo Disallow: /b", "Disallow: /x")
  expect_true(endsWith(dv_rows(x, "duplicate_rule")$message,
                       "see the directive_in_value rows."))
  x <- dv_text("User-agent: Foo Allow: /a", "Disallow: /x", "",
               "User-agent: Foo Bar", "Disallow: /x")
  expect_true(endsWith(dv_rows(x, "duplicate_rule")$message,
                       "see the user_agent_cut and directive_in_value rows."))
  # A value Google reads whole has no cut row to point to.
  x <- dv_text("User-agent: Foo Allow: /a", "Disallow: /x", "",
               "User-agent: Foo", "Disallow: /x")
  expect_true(endsWith(dv_rows(x, "duplicate_rule")$message,
                       "see the directive_in_value rows."))
})

test_that("where the key sits and which is first", {
  # A key at the value's start.
  x <- dv_text("User-agent: *", "Disallow:Allow: /x")
  expect_identical(dv_rows(x)$message, paste0(
    dv_lead("Allow:", 10L, "Allow: /x"), dv_path("Allow: /x"), dv_others
  ))
  # The first key by position, glued before spaced.
  x <- dv_text("User-agent: *", "Disallow: /aAllow: /b Host: c")
  expect_identical(dv_rows(x)$message, paste0(
    dv_lead("Allow:", 13L, "Allow: /b Host: c"),
    " The value holds 1 more directive key after it.",
    dv_path("/aAllow: /b Host: c"), dv_others
  ))
  # Blanks around the text shown are trimmed: tab, VT, FF, CR.
  for (end in c("\t", "\v", "\f", "\r")) {
    x <- robots_validate_text(c(
      charToRaw("User-agent: *\nDisallow: /x Allow: /y"), charToRaw(end),
      charToRaw("\n")
    ))
    expect_match(dv_rows(x)$message, "apply `Allow: /y`.", fixed = TRUE)
  }
  # A Clean-param value is not read.
  expect_identical(
    nrow(dv_rows(dv_text("User-agent: *", "Clean-param: a Disallow: /x"))), 0L
  )
})

test_that("the fallback needs a token before the key", {
  message <- dv_rows(dv_text("User-agent: *", "Disallow: /", "",
                             "User-agent: Foo/1.0Allow: /"))$message
  expect_match(message, "as `Foo`, not as `Foo/1.0`, the text before `Allow:`.",
               fixed = TRUE)
  expect_false(grepl("crawler going by", message, fixed = TRUE))
})

test_that("a look-alike character in the hidden line is named", {
  x <- dv_text("User-agent: bingbоt Allow: /", "Disallow: /x")
  expect_match(dv_rows(x)$message,
               "U+043E CYRILLIC SMALL LETTER O at byte 6", fixed = TRUE)
})

test_that("a glued key needs what its value starts with, not URL text", {
  for (value in c("/search?q=Allow:x", "/Host:8080", "/LocalHost:8080/",
                  "/Crawl-delay:/x", "/a.Allow: /b", "/a&Allow: /b",
                  "/a=Allow: /b", "/a:Allow: /b", "/a?Allow: /b",
                  "/aSitemap:/x", "/aUser-agent:x", "/aAllow:x",
                  "/aDisallow:q")) {
    expect_identical(nrow(dv_rows(dv_text("User-agent: *",
                                          paste("Disallow:", value)))),
                     0L, label = value)
  }
  expect_identical(nrow(dv_rows(dv_text(
    "User-agent: *", "Disallow: /",
    "Sitemap: https://example.com/s.xml?x=Host:1"
  ))), 0L)
  x <- dv_text("User-agent: *", "Disallow: /aDisallow:/b",
               "Disallow: /cAllow:*d", "Disallow: /eCrawl-delay:600",
               "Disallow: /fAllow:", "Disallow: /gHost: example.com",
               "User-agent: *Sitemap: https://example.com/s.xml")
  expect_identical(dv_rows(x)$line, 2:7)
  # The ticket's examples A, B and C still match.
  for (body in list(dv_a, dv_b, dv_c)) {
    expect_identical(nrow(dv_rows(robots_validate_text(body))), 1L)
  }
})

test_that("a spaced key keeps the wildcard row of the crawler meant", {
  body <- dv_lines("User-agent: *", "Disallow: /a", "",
                   "User-agent: Foo Disallow: /x", "Allow: /a")
  x <- robots_validate_text(body)
  wild <- dv_rows(x, "wildcard_disallows_not_inherited")
  expect_identical(wild$line, 4L)
  # Named by the token Google reads; the note quotes the line as written.
  expect_match(wild$message, "^Foo obeys only this group")
  expect_true(endsWith(wild$message, paste0(
    "`Foo Disallow: /x` (line 4) and takes the agent to be that token; see ",
    "the directive_in_value row."
  )))
  expect_identical(dv_rows(x)$line, 4L)
  # On Google, Foo follows line 4's group only.
  expect_identical(dv_google(body, "Foo", "/a"), "allow 5")
  expect_identical(dv_google(body, "Foo", "/x"), "allow NA")
  # A glued key: the token is no crawler meant, so no wildcard row.
  expect_identical(
    dv_codes(robots_validate_text(sub("Foo Disallow", "FooDisallow", body,
                                      fixed = TRUE))),
    c("4 directive_in_value", "1 wildcard_group_not_obeyed")
  )
})

# A body whose line `line_text` starts at byte `at`.
dv_at <- function(at, line_text) {
  head <- "User-agent: *\n"
  pad <- at - 1L - nchar(head)
  full <- pad %/% 100L - 1L
  last <- pad - 100L * full
  paste0(head, strrep(paste0("#", strrep("x", 98L), "\n"), full),
         "#", strrep("y", last - 2L), "\n", line_text, "\n")
}

test_that("no row for a key past Google's 512,000-byte window", {
  # `Allow:`'s colon is the line's 19th byte.
  line <- "Disallow: /a Allow: /b"
  within <- dv_at(512000L - 18L, line)
  past <- dv_at(512000L - 17L, line)
  expect_identical(nchar(within) - nchar(past), -1L)
  expect_identical(dv_rows(robots_validate_text(within))$line, 5121L)
  expect_identical(nrow(dv_rows(robots_validate_text(past))), 0L)
  # Lines that end at a lone CR count the same.
  cr <- function(body) gsub("\n", "\r", body, fixed = TRUE)
  expect_identical(dv_rows(robots_validate_text(cr(within)))$line, 5121L)
  expect_identical(nrow(dv_rows(robots_validate_text(cr(past)))), 0L)
  # A whole line past the window.
  body <- paste0(dv_at(512100L, "User-agent: Foo Disallow: /x"),
                 "Disallow: /y\n")
  x <- robots_validate_text(body)
  expect_identical(nrow(dv_rows(x)), 0L)
})

test_that("a key is counted once however it is cased", {
  x <- dv_text("User-agent: *", "Disallow: /x DisAllow: /y")
  expect_identical(dv_rows(x)$message, paste0(
    dv_lead("DisAllow:", 14L, "DisAllow: /y"), dv_path("/x DisAllow: /y"),
    dv_others
  ))
})

test_that("the key shown is bounded, cut before a backtick is escaped", {
  x <- dv_text(paste0("User-agent: * Disallow", strrep(" ", 3000L), ": /"))
  message <- dv_rows(x)$message
  expect_lt(nchar(message), 800L)
  expect_match(message, paste0("key `Disallow", strrep(" ", 52L), "...` at"),
               fixed = TRUE)
  x <- dv_text("User-agent: *", paste0("Disallow: /x Allow: /",
                                       strrep("b", 51L), "`cccccccc"))
  expect_match(dv_rows(x)$message,
               paste0("apply `Allow: /", strrep("b", 51L), "\\x60...`."),
               fixed = TRUE)
})

# The messages of 6,000 hidden User-agent lines, then `pad` plain ones in
# the same group, timed on their own, best of five: a row's own cost must
# not grow with the body. Today the ratio is about 1.2; a lookup rebuilt or
# a match() run per row makes it about 4 or more.
dv_time_padded <- function(pad) {
  bytes <- charToRaw(paste0(
    strrep("User-agent: x Disallow: /y\n", 6000L),
    paste0("User-agent: p", seq_len(pad), "\n", collapse = ""),
    "Disallow: /\n"
  ))
  parsed <- as.data.frame(robotstxtr_validation_parse_(bytes),
                          stringsAsFactors = FALSE)
  raw_lines <- split_validation_lines(bytes)
  groups <- validation_groups(parsed, raw_lines)
  found <- directive_in_value_rows(parsed, raw_lines, bytes)
  groups$agents$hidden <- groups$agents$line %in% found$line
  min(vapply(1:5, function(k) {
    system.time(
      directive_in_value_messages(found, groups, FALSE, integer(), FALSE,
                                  FALSE)
    )[["elapsed"]]
  }, 0))
}

test_that("a row's cost does not grow with the body (ROBO-dbvmxcfw)", {
  skip_on_cran()
  skip_timing_tier()
  expect_lt(dv_time_padded(200000L), 2.5 * max(dv_time_padded(1L), 0.05))
})

# Fix round 3 (review 2 of ROBO-bkzqgvai).

# A `*` group, then one group naming Googlebot and a glued hidden line, with
# an empty `Disallow:` and a full block: Google's decisions, which no change
# of this round may move.
dv_guard <- dv_lines("User-agent: *", "Allow: /public", "",
                     "User-agent: Googlebot", "User-agent: ExampleBotAllow: /",
                     "Disallow:", "Disallow: /")

test_that("the guard fixture's Google decisions stay", {
  decisions <- vapply(
    c("Googlebot", "ExampleBotAllow", "ExampleBot", "OtherBot"),
    function(token) {
      paste(dv_google(dv_guard, token, "/"),
            dv_google(dv_guard, token, "/public"), sep = ", ")
    }, ""
  )
  expect_identical(unname(decisions), c(
    "disallow 7, disallow 7", "disallow 7, disallow 7",
    "allow NA, allow 2", "allow NA, allow 2"
  ))
})

test_that("a Google crawler token the value did not mean is named", {
  body <- dv_lines("User-agent: Googlebot Image Disallow: /", "Disallow: /x")
  expect_identical(dv_rows(robots_validate_text(body))$message, paste0(
    dv_lead("Disallow:", 29L, "Disallow: /"),
    " Google's matcher reads the User-agent value only up to its first ",
    "character outside letters, '_' and '-', as `Googlebot`, not as ",
    "`Googlebot Image`, the text before `Disallow:`. 'Googlebot' is a Google ",
    "crawler token, so that Google crawler follows this group.", dv_others
  ))
  # On Google, Googlebot follows the group.
  expect_identical(dv_google(body, "Googlebot", "/x"), "disallow 2")
  # A version suffix is meant, and a token Google does not document names
  # no Google crawler: neither says so.
  for (value in c("Googlebot/2.1", "Googlebot/", "ExampleBot Image")) {
    message <- dv_rows(dv_text(paste("User-agent:", value, "Disallow: /"),
                               "Disallow: /x"))$message
    expect_false(grepl("Google crawler", message, fixed = TRUE), label = value)
  }
  # The same sentence as the user_agent_cut row of the line without the key.
  cut <- dv_rows(dv_text("User-agent: Googlebot Image", "Disallow: /x"),
                 "user_agent_cut")
  expect_match(cut$message, paste0("'Googlebot' is a Google crawler token, so ",
                                   "that Google crawler follows this group."),
               fixed = TRUE)
  expect_identical(cut$severity, "warning")
})

test_that("the fallback reads only the hidden line's own group", {
  body <- dv_lines("User-agent: *", "Disallow: /", "", "User-agent: ExampleBot",
                   "Disallow: /y", "", "User-agent: ExampleBotAllow: /",
                   "Disallow: /x")
  message <- dv_rows(robots_validate_text(body))$message
  expect_identical(message, paste0(
    dv_lead("Allow:", 23L, "Allow: /"),
    " Google's matcher reads the User-agent value only up to its first ",
    "character outside letters, '_' and '-', as `ExampleBotAllow`, not as ",
    "`ExampleBot`, the text before `Allow:`. Unless another group names it, ",
    "a crawler going by `ExampleBot` gets the `User-agent: *` group from ",
    "Google's matcher.", dv_others
  ))
  expect_false(grepl("of the group names it", message, fixed = TRUE))
  # Line 4 is another group: ExampleBot does not get line 7's group.
  expect_identical(dv_google(body, "ExampleBot", "/page"), "allow NA")
  expect_identical(dv_google(body, "ExampleBot", "/x"), "allow NA")
})

test_that("a duplicate_rule with no hidden line points to user_agent_cut", {
  names5 <- c("Foo", "Bar", "Baz", "Qux", "Quux")
  x <- dv_text(paste0("User-agent: ", names5, "/1"), "Disallow: /x", "",
               paste0("User-agent: ", names5), "Disallow: /x")
  expect_true(endsWith(dv_rows(x, "duplicate_rule")$message,
                       "; see the user_agent_cut rows."))
})

test_that("a hyphen in the token before a glued key", {
  body <- dv_lines("User-agent: *", "Disallow: /", "",
                   "User-agent: Example-BotAllow: /", "Allow: /a")
  x <- robots_validate_text(body)
  expect_identical(dv_codes(x),
                   c("4 directive_in_value", "1 wildcard_group_not_obeyed"))
  expect_match(dv_rows(x)$message, paste0(
    "as `Example-BotAllow`, not as `Example-Bot`, the text before `Allow:`. ",
    "Unless another group names it, a crawler going by `Example-Bot` gets ",
    "the `User-agent: *` group from Google's matcher."
  ), fixed = TRUE)
  expect_identical(dv_google(body, "Example-Bot", "/page"), "disallow 2")
})

test_that("a token over 64 bytes is cut in every sentence", {
  long <- strrep("a", 70L)
  cut <- paste0(strrep("a", 60L), "...")
  expect_identical(
    dv_rows(dv_text(paste0("User-agent: ", long, " Disallow: /")))$message,
    paste0(dv_lead("Disallow:", 84L, "Disallow: /"),
           " Google's matcher reads the User-agent value as `", cut,
           "`, the text before `Disallow:`.", dv_others)
  )
  x <- dv_text(paste0("User-agent: ", long, "/1 Disallow: /"),
               "User-agent: Bar", "Disallow: /y")
  expect_identical(dv_rows(x)$message, paste0(
    dv_lead("Disallow:", 86L, "Disallow: /"),
    " Google's matcher reads the User-agent value only up to its first ",
    "character outside letters, '_' and '-', as `", cut, "`, not as `", cut,
    "`, the text before `Disallow:`.",
    dv_stack(2L, "line 3",
             sprintf("the token `%s` Google reads from this line too", cut)),
    dv_others
  ))
})

test_that("a glued User-agent or Sitemap key at the value's end", {
  for (value in c("/xUser-agent:", "/xSitemap:")) {
    expect_identical(dv_rows(dv_text("User-agent: *",
                                     paste("Disallow:", value)))$line, 2L,
                     label = value)
  }
})

test_that("a misnamed agent is named as no crawler", {
  x <- robots_validate_text(dv_guard)
  d <- x$diagnostics
  expect_false(any(grepl("ExampleBotAllow",
                         d$message[d$code != "directive_in_value"],
                         fixed = TRUE)))
  expect_identical(dv_rows(x, "empty_disallow_with_full_block")$message, paste0(
    "`Disallow: /` (line 7) blocks every path for Googlebot, and the empty ",
    "`Disallow:` on line 6 is in the same group. Google and Bing ignore an ",
    "empty `Disallow:` and block every path; Yandex reads it as allowing ",
    "every path and blocks nothing. If Googlebot is meant to be let in, ",
    "delete line 7; if it is meant to be kept out, delete line 6."
  ))
  # A group of only such a line draws no empty-Disallow row.
  x <- dv_text("User-agent: ExampleBotAllow: /", "Disallow: /", "Disallow:")
  expect_identical(nrow(dv_rows(x, "empty_disallow_with_full_block")), 0L)
  # Joined rows: such a line is neither the joined agent nor an earlier one.
  x <- dv_text("User-agent: ExampleBotAllow: /", "", "User-agent: Bar",
               "Disallow: /x")
  expect_identical(nrow(dv_rows(x, "user_agent_joined_across_blank")), 0L)
  x <- dv_text("User-agent: Foo", "User-agent: ExampleBotAllow: /", "",
               "User-agent: Bar", "Disallow: /x")
  blank <- dv_rows(x, "user_agent_joined_across_blank")$message
  expect_match(blank, paste0("^`User-agent: Bar` \\(line 4\\) shares a group ",
                             "with `User-agent: Foo` \\(line 1\\): "))
  expect_false(grepl("ExampleBotAllow", blank, fixed = TRUE))
  x <- dv_text("User-agent: Foo", "Crawl-delay: 1",
               "User-agent: ExampleBotAllow: /", "Disallow: /")
  expect_identical(nrow(dv_rows(x, "user_agent_joined_across_directive")), 0L)
  # The opener is quoted as the line it is, and named as no crawler.
  x <- dv_text("User-agent: ExampleBotAllow: /", "User-agent: Foo",
               "Crawl-delay: 1", "User-agent: Bar", "Disallow: /")
  joined <- dv_rows(x, "user_agent_joined_across_directive")$message
  expect_match(joined, paste0("joins the group that `User-agent: ",
                              "ExampleBotAllow: /` opened on line 1."),
               fixed = TRUE)
  expect_match(joined, "So the rules on line 5 apply to Foo as well as to Bar",
               fixed = TRUE)
  expect_match(joined, "If `Foo` was not meant to get these rules",
               fixed = TRUE)
  # The policy token stacked with such a line only.
  x <- dv_text("User-agent: ExampleBotAllow: /", "Crawl-delay: 1",
               "User-agent: __usage_ai-training", "Disallow: /")
  expect_identical(nrow(dv_rows(x, "ai_training_token_stacked")), 0L)
  # License scope.
  x <- dv_text("User-agent: Googlebot", "User-agent: ExampleBotAllow: /",
               "License: https://example.com/l", "Disallow: /")
  expect_match(dv_rows(x, "rsl_license_directive")$message,
               "select the group on line 1 (Googlebot).", fixed = TRUE)
  x <- dv_text("User-agent: *", "Disallow: /a", "",
               "User-agent: ExampleBotAllow: /",
               "License: https://example.com/l", "Disallow: /")
  rsl <- dv_rows(x, "rsl_license_directive")$message
  expect_match(rsl, paste0("Under RSL it applies only to the crawlers that ",
                           "select the group on line 4. "), fixed = TRUE)
  expect_false(grepl("ExampleBotAllow|all empty", rsl))
  # A near-miss User-agent key below such a line.
  x <- dv_text("User-agent: ExampleBotAllow: /", "User-agnet: Foo",
               "Disallow: /x")
  expect_match(dv_rows(x, "unknown_directive")$message,
               "stay with the group above it on Google. Bing", fixed = TRUE)
  # The slash and prefix rows' crawler lists.
  x <- dv_text("User-agent: Googlebot", "User-agent: ExampleBotAllow: /",
               "Disallow: /dir/")
  expect_false(grepl("ExampleBotAllow",
                     dv_rows(x, "rule_slash_split")$message, fixed = TRUE))
  x <- dv_text("User-agent: Bar", "User-agent: ExampleBotAllow: /",
               "Disallow: /feed", "Disallow: /feeds")
  expect_false(grepl("ExampleBotAllow",
                     dv_rows(x, "rule_prefix_sibling")$message, fixed = TRUE))
})

test_that("a spaced hidden agent is named by the token Google reads", {
  note <- paste0(" Google's matcher reads only a product token from ",
                 "`Foo Allow: /a` (line %d) and takes the agent to be that ",
                 "token; see the directive_in_value row.")
  x <- dv_text("User-agent: *", "Disallow: /", "", "User-agent: Foo Allow: /a",
               "Disallow:", "Disallow: /")
  expect_match(dv_rows(x, "empty_disallow_with_full_block")$message,
               "^`Disallow: /` \\(line 6\\) blocks every path for Foo, ")
  x <- dv_text("User-agent: Foo Allow: /a", "", "User-agent: Bar",
               "Disallow: /x")
  blank <- dv_rows(x, "user_agent_joined_across_blank")$message
  # The line is quoted as written, and the crawler named by its token.
  expect_match(blank, "with `User-agent: Foo Allow: /a` (line 1):",
               fixed = TRUE)
  expect_match(blank, "and gives Foo no rules.", fixed = TRUE)
  expect_match(blank, "give Foo its own rules before line 3.", fixed = TRUE)
  expect_true(endsWith(blank, sprintf(note, 1L)))
  x <- dv_text("User-agent: Foo Allow: /a", "Crawl-delay: 1",
               "User-agent: __usage_ai-training", "Disallow: /")
  stacked <- dv_rows(x, "ai_training_token_stacked")$message
  expect_match(stacked, "shares a group with `User-agent: Foo Allow: /a`",
               fixed = TRUE)
  expect_match(stacked, "so this group's rules also apply to Foo.",
               fixed = TRUE)
  x <- dv_text("User-agent: Googlebot", "User-agent: Foo Allow: /a",
               "License: https://example.com/l", "Disallow: /")
  expect_match(dv_rows(x, "rsl_license_directive")$message,
               "select the group on line 1 (Googlebot and Foo).", fixed = TRUE)
  x <- dv_text("User-agent: Foo Allow: /a", "User-agnet: Bar", "Disallow: /x")
  expect_match(dv_rows(x, "unknown_directive")$message,
               "stay with the group above it on Google, for `Foo`.",
               fixed = TRUE)
  x <- dv_text("User-agent: Googlebot", "User-agent: Foo Allow: /a",
               "Disallow: /dir/")
  expect_match(dv_rows(x, "rule_slash_split")$message,
               "every crawler the group names: 'Googlebot' and 'Foo'.",
               fixed = TRUE)
  # On Google, Foo follows the group: the token is the crawler.
  body <- dv_lines("User-agent: Foo Allow: /a", "", "User-agent: Bar",
                   "Disallow: /x")
  expect_identical(dv_google(body, "Foo", "/x"), "disallow 4")
})

test_that("the cut note's pointer names the rows of the lines it names", {
  x <- dv_text(paste0("User-agent: ", c("A", "B", "C", "D", "E"), "/1"),
               "User-agent: F/1 Disallow: /", "Disallow: /", "Disallow:")
  expect_true(endsWith(dv_rows(x, "empty_disallow_with_full_block")$message,
                       paste0("`E/1` (line 5) and 1 more and takes each agent ",
                              "to be its token; see the user_agent_cut rows.")))
})

test_that("glued Sitemap and Host keys need a URL or a host name", {
  for (value in c("/xSitemap:https://example.com/s.xml",
                  "/xSitemap:HTTP://example.com/s.xml", "/xHost:example.com",
                  "/xHost: www.example.com", "/xHost:example.com:8080",
                  "/xHost:example.com/a")) {
    expect_identical(dv_rows(dv_text("User-agent: *",
                                     paste("Disallow:", value)))$line, 2L,
                     label = value)
  }
  x <- dv_text("User-agent: *Sitemap:https://e.com/s.xml", "Disallow: /a")
  expect_identical(dv_rows(x)$line, 1L)
  expect_identical(nrow(dv_rows(x, "user_agent_cut")), 0L)
  for (value in c("/xHost:", "/xHost:localhost", "/xHost:8080",
                  "/xSitemap:ftp://example.com/s.xml", "/xSitemap:/s.xml",
                  "/Host:8080", "/LocalHost:8080/", "/Crawl-delay:/x",
                  "/search?q=allow:x", "/aUser-agent:x",
                  "/xUser-agent:Googlebot")) {
    expect_identical(nrow(dv_rows(dv_text("User-agent: *",
                                          paste("Disallow:", value)))),
                     0L, label = value)
  }
  expect_identical(nrow(dv_rows(dv_text("User-agent: LocalHost: x"))), 0L)
})

test_that("Google's reading of the glued Sitemap and Host keys", {
  # `*Sitemap:...` is no `*` line: no crawler gets line 2.
  body <- dv_lines("User-agent: *Sitemap:https://e.com/s.xml", "Disallow: /a")
  expect_identical(dv_google(body, "OtherBot", "/a"), "allow NA")
  expect_match(dv_rows(robots_validate_text(body))$message, paste0(
    "so Google does not read `Sitemap:https://e.com/s.xml` as a line of its ",
    "own. Google's matcher reads no product token from the User-agent value"
  ), fixed = TRUE)
  # The rule's path is the whole value; no sitemap line is read.
  for (value in c("/xSitemap:https://example.com/s.xml",
                  "/xHost:example.com")) {
    body <- dv_lines("User-agent: *", paste("Disallow:", value))
    expect_identical(dv_google(body, "OtherBot", value), "disallow 2")
    expect_identical(dv_google(body, "OtherBot", "/x"), "allow NA")
    type <- robotstxtr_validation_parse_(charToRaw(body))$type
    expect_identical(type[type != "none"], c("user-agent", "disallow"))
    expect_match(dv_rows(robots_validate_text(body))$message,
                 sprintf("Google reads the whole value, `%s`, as the rule's",
                         value), fixed = TRUE)
  }
})

test_that("joined and prefix rows name crawlers as Google reads them", {
  # The directive-joined row names a spaced hidden opener by its token.
  x <- dv_text("User-agent: Foo Allow: /a", "Crawl-delay: 1", "User-agent: Bar",
               "Disallow: /")
  joined <- dv_rows(x, "user_agent_joined_across_directive")$message
  expect_match(joined,
               "joins the group that `User-agent: Foo Allow: /a` opened",
               fixed = TRUE)
  expect_match(joined, "So the rules on line 4 apply to Foo as well as to Bar,",
               fixed = TRUE)
  expect_match(joined, "so neither gives these rules to Foo. If `Foo` was not",
               fixed = TRUE)
  # A sibling's crawlers: the token Google reads, and none for a group of
  # only glued hidden lines.
  x <- dv_text("User-agent: Foo", "User-agent: Bar Allow: /a",
               "Disallow: /feed", "", "User-agent: Bar Allow: /a",
               "Disallow: /feeds")
  expect_match(dv_rows(x, "rule_prefix_sibling")$message,
               "'/feeds' (line 6, for 'Bar'), which", fixed = TRUE)
  x <- dv_text("User-agent: Foo", "User-agent: ExampleBotAllow: /",
               "Disallow: /feed", "", "User-agent: ExampleBotAllow: /",
               "Disallow: /feeds")
  expect_match(dv_rows(x, "rule_prefix_sibling")$message,
               "'/feeds' (line 6), which", fixed = TRUE)
  x <- dv_text("User-agent: Foo", "User-agent: Baz",
               "User-agent: ExampleBotAllow: /", "Disallow: /feed", "",
               "User-agent: Baz", "User-agent: ExampleBotAllow: /",
               "Disallow: /feeds")
  expect_match(dv_rows(x, "rule_prefix_sibling")$message,
               "'/feeds' (line 8, for 'Baz'), which", fixed = TRUE)
})

test_that("the crawler effect reads the whole text before the key", {
  # Past 64 bytes the text shown is cut, but the effect reads all of it: a
  # version ending in a letter is not one, as the user_agent_cut row says.
  value <- paste0("Googlebot/", strrep("1", 70L), "a")
  hidden <- dv_rows(dv_text(paste("User-agent:", value, "Disallow: /"),
                            "Disallow: /x"))$message
  cut <- dv_rows(dv_text(paste("User-agent:", value), "Disallow: /x"),
                 "user_agent_cut")$message
  effect <- paste0("'Googlebot' is a Google crawler token, so that Google ",
                   "crawler follows this group.")
  expect_match(hidden, effect, fixed = TRUE)
  expect_match(cut, effect, fixed = TRUE)
})

test_that("a hidden line with no token keeps its text where a row lists it", {
  x <- dv_text("User-agent: *", "Disallow: /", "", "User-agent: 1bot Allow: /a",
               "License: https://example.com/l", "Disallow: /")
  expect_match(dv_rows(x, "rsl_license_directive")$message,
               "select the group on line 4 (1bot Allow: /a).", fixed = TRUE)
})

# ROBO-nevtpzhe: the kept fallback in a `*` group, and Google's crawlers
# that ignore `*`.
dv_ignore <- c("AdsBot-Google", "AdsBot-Google-Mobile", "Mediapartners-Google",
               "APIs-Google")
dv_kept_star <- dv_lines("User-agent: *", "User-agent: ExampleBotAllow: /",
                         "Disallow: /x")
dv_kept_ads <- dv_lines("User-agent: *", "User-agent: AdsBot-Google",
                        "User-agent: ExampleBotAllow: /", "Disallow: /x")
dv_kept_three <- dv_lines("User-agent: *", "User-agent: AdsBot-Google",
                          "User-agent: AdsBot-Google-Mobile",
                          "User-agent: Mediapartners-Google",
                          "User-agent: ExampleBotAllow: /", "Disallow: /x")
# The group's AdsBot-Google line lies past Google's 512,000-byte window.
dv_kept_big <- paste0(
  "User-agent: *\nUser-agent: ExampleBotAllow: /\n",
  strrep("# filler\n", 57000L), "User-agent: AdsBot-Google\nDisallow: /x\n"
)

test_that("Google's reading of the kept fallback's exception", {
  # A crawler that follows `*` gets the group; those that ignore it do not.
  expect_identical(dv_google(dv_kept_star, "ExampleBot", "/x"), "disallow 3")
  for (token in dv_ignore) {
    expect_identical(dv_google(dv_kept_star, token, "/x"), "allow NA",
                     label = token)
  }
  # A line of the group naming AdsBot-Google reaches it.
  expect_identical(dv_google(dv_kept_ads, "AdsBot-Google", "/x"),
                   "disallow 4")
  for (token in dv_ignore[-1L]) {
    expect_identical(dv_google(dv_kept_ads, token, "/x"), "allow NA",
                     label = token)
  }
  for (token in dv_ignore[-4L]) {
    expect_identical(dv_google(dv_kept_three, token, "/x"), "disallow 6",
                     label = token)
  }
  expect_identical(dv_google(dv_kept_three, "APIs-Google", "/x"), "allow NA")
  # Past the 512,000-byte window the AdsBot-Google line is not read.
  expect_gt(nchar(dv_kept_big, "bytes"), 512000L)
  expect_identical(dv_google(dv_kept_big, "AdsBot-Google", "/x"), "allow NA")
})

dv_kept <- function(crawlers) {
  paste0("Unless another group names it, a crawler going by `ExampleBot` ",
         "still gets this group from Google's matcher, since the group also ",
         "names `User-agent: *`.", crawlers, dv_others)
}

test_that("the kept fallback excepts Google's crawlers that ignore `*`", {
  all_four <- paste0(" Google's crawlers that ignore `*` (AdsBot-Google, ",
                     "AdsBot-Google-Mobile, Mediapartners-Google and ",
                     "APIs-Google) do not get it through its `User-agent: *` ",
                     "line.")
  row <- dv_rows(robots_validate_text(dv_kept_star))
  expect_true(endsWith(row$message, dv_kept(all_four)))
  expect_identical(row$severity, "warning")
  # Filtered by the group's own lines, as user_agent_cut_rows() words it.
  expect_true(endsWith(dv_rows(robots_validate_text(dv_kept_ads))$message,
                       dv_kept(paste0(
                         " Google's crawlers that ignore `*` ",
                         "(AdsBot-Google-Mobile, Mediapartners-Google and ",
                         "APIs-Google) do not get it through its ",
                         "`User-agent: *` line."
                       ))))
  # One left: the singular.
  expect_true(endsWith(dv_rows(robots_validate_text(dv_kept_three))$message,
                       dv_kept(paste0(
                         " Google's crawler that ignores `*` (APIs-Google) ",
                         "does not get it through its `User-agent: *` line."
                       ))))
  # All four read by the group's lines: no exception.
  body <- dv_lines("User-agent: *", "User-agent: AdsBot-Google",
                   "User-agent: AdsBot-Google-Mobile",
                   "User-agent: Mediapartners-Google",
                   "User-agent: APIs-Google",
                   "User-agent: ExampleBotAllow: /", "Disallow: /x")
  for (token in dv_ignore) {
    expect_identical(dv_google(body, token, "/x"), "disallow 7",
                     label = token)
  }
  expect_true(endsWith(dv_rows(robots_validate_text(body))$message,
                       dv_kept("")))
  # Past the 512,000-byte window the group's lines are not counted: all four.
  # The row then also says it leaves out the effect on the lines after it.
  row <- dv_rows(robots_validate_text(dv_kept_big))
  expect_true(grepl(paste0(sub(dv_others, "", dv_kept(all_four), fixed = TRUE),
                           " The file is over 512,000 bytes"),
                    row$message, fixed = TRUE))
  # The same list as the user_agent_cut row of a cut line in that group.
  cut <- dv_rows(dv_text("User-agent: *", "User-agent: AdsBot-Google",
                         "User-agent: Foo Bar", "Disallow: /x"),
                 "user_agent_cut")
  expect_true(grepl(paste0(
    "names `User-agent: *`. Google's crawlers that ignore `*` ",
    "(AdsBot-Google-Mobile, Mediapartners-Google and APIs-Google) do not ",
    "get it through its `User-agent: *` line."
  ), cut$message, fixed = TRUE))
  # Outside a `*` group the other fallbacks carry no exception.
  for (body in c(dv_a, dv_lines("User-agent: ExampleBotAllow: /"))) {
    message <- dv_rows(robots_validate_text(body))$message
    expect_false(grepl("ignore `*`", message, fixed = TRUE))
  }
})

test_that("the exception is computed once per group", {
  # Several hidden lines in two `*` groups, each its own list.
  body <- dv_lines("User-agent: *", "User-agent: ExampleBotAllow: /",
                   "User-agent: OtherBotAllow: /", "Disallow: /x", "",
                   "User-agent: *", "User-agent: APIs-Google",
                   "User-agent: ThirdBotAllow: /", "Disallow: /y")
  rows <- dv_rows(robots_validate_text(body))
  expect_identical(rows$line, c(2L, 3L, 8L))
  listed <- vapply(rows$message, function(message) {
    sum(vapply(dv_ignore, function(token) {
      grepl(paste0("[(, ]", token, "[,) ]"), message)
    }, logical(1L)))
  }, 0L, USE.NAMES = FALSE)
  expect_identical(listed, c(4L, 4L, 3L))
  expect_identical(dv_google(body, "APIs-Google", "/y"), "disallow 9")
  expect_identical(dv_google(body, "AdsBot-Google", "/y"), "allow NA")
})

# ROBO-vcyuktrf: the fallback for a text before the key that is one of
# Google's crawlers that ignore `*`, or a crawler whose parent token a
# group names.
dv_reading <- function(word, column) {
  paste0(dv_lead("Allow:", column, "Allow: /"), " Google's matcher reads the ",
         "User-agent value only up to its first character outside letters, ",
         "'_' and '-', as `", word, "Allow`, not as `", word, "`, the text ",
         "before `Allow:`.")
}
dv_ignores <- function(word) {
  paste0(" Unless another group names it, a crawler going by `", word,
         "` gets no rules from Google's matcher: Google's ", word,
         " ignores `User-agent: *`.", dv_others)
}

test_that("a crawler that ignores `*` gets no rules through a `*` line", {
  # In a `*` group: not this group.
  for (word in c("APIs-Google", "AdsBot-Google")) {
    body <- dv_lines("User-agent: *", paste0("User-agent: ", word, "Allow: /"),
                     "Disallow: /x")
    expect_identical(dv_google(body, word, "/x"), "allow NA", label = word)
    expect_identical(dv_google(body, "ExampleBot", "/x"), "disallow 3")
    expect_identical(dv_rows(robots_validate_text(body))$message,
                     paste0(dv_reading(word, 13L + nchar(word)),
                            dv_ignores(word)), label = word)
  }
  # Beside another `*` group: not that one either.
  body <- dv_lines("User-agent: *", "Disallow: /y", "",
                   "User-agent: APIs-GoogleAllow: /", "Disallow: /x")
  expect_identical(dv_google(body, "APIs-Google", "/y"), "allow NA")
  expect_identical(dv_google(body, "APIs-Google", "/x"), "allow NA")
  expect_identical(dv_google(body, "ExampleBot", "/y"), "disallow 2")
  expect_identical(dv_rows(robots_validate_text(body))$message,
                   paste0(dv_reading("APIs-Google", 24L),
                          dv_ignores("APIs-Google")))
  # With no `*` group: the same sentence, still true.
  body <- dv_lines("User-agent: APIs-GoogleAllow: /", "Disallow: /x")
  expect_identical(dv_google(body, "APIs-Google", "/x"), "allow NA")
  expect_true(endsWith(dv_rows(robots_validate_text(body))$message,
                       dv_ignores("APIs-Google")))
  # Another group naming it gives it that group, as the sentence allows.
  body <- dv_lines("User-agent: APIs-Google", "Disallow: /a", "",
                   "User-agent: *", "User-agent: APIs-GoogleAllow: /",
                   "Disallow: /x")
  expect_identical(dv_google(body, "APIs-Google", "/a"), "disallow 2")
  expect_true(endsWith(dv_rows(robots_validate_text(body))$message,
                       dv_ignores("APIs-Google")))
  # Named in the value's case, the crawler as Google documents it.
  body <- dv_lines("User-agent: *", "User-agent: apis-googleAllow: /",
                   "Disallow: /x")
  expect_identical(dv_google(body, "apis-google", "/x"), "allow NA")
  expect_match(dv_rows(robots_validate_text(body))$message, paste0(
    "a crawler going by `apis-google` gets no rules from Google's matcher: ",
    "Google's APIs-Google ignores"
  ), fixed = TRUE)
})

test_that("a group naming the parent token takes the crawler first", {
  # Another group names Googlebot: Googlebot-Image gets it, not `*`.
  body <- dv_lines("User-agent: Googlebot", "Disallow: /a", "",
                   "User-agent: *", "User-agent: Googlebot-ImageAllow: /",
                   "Disallow: /x")
  expect_identical(dv_google(body, "Googlebot-Image", "/x"), "allow NA")
  expect_identical(dv_google(body, "Googlebot-Image", "/a"), "disallow 2")
  parent <- paste0(" Unless another group names it by its token or its ",
                   "parent's, a crawler going by `Googlebot-Image` ")
  expect_identical(dv_rows(robots_validate_text(body))$message, paste0(
    dv_reading("Googlebot-Image", 28L), parent, "still gets this group from ",
    "Google's matcher, since the group also names `User-agent: *`. Google's ",
    "crawlers that ignore `*` (AdsBot-Google, AdsBot-Google-Mobile, ",
    "Mediapartners-Google and APIs-Google) do not get it through its ",
    "`User-agent: *` line.", dv_others
  ))
  # Beside another `*` group, and with no `*` group.
  body <- dv_lines("User-agent: Googlebot", "Disallow: /a", "",
                   "User-agent: *", "Disallow: /y", "",
                   "User-agent: Googlebot-ImageAllow: /", "Disallow: /x")
  expect_identical(dv_google(body, "Googlebot-Image", "/a"), "disallow 2")
  expect_identical(dv_google(body, "Googlebot-Image", "/y"), "allow NA")
  expect_true(endsWith(dv_rows(robots_validate_text(body))$message, paste0(
    parent, "gets the `User-agent: *` group from Google's matcher.", dv_others
  )))
  body <- dv_lines("User-agent: Googlebot", "Disallow: /a", "",
                   "User-agent: Googlebot-ImageAllow: /", "Disallow: /x")
  expect_identical(dv_google(body, "Googlebot-Image", "/a"), "disallow 2")
  expect_true(endsWith(dv_rows(robots_validate_text(body))$message, paste0(
    parent, "gets no rules from Google's matcher: the file has no ",
    "`User-agent: *` group.", dv_others
  )))
  # A line of the hidden line's own group naming the parent: this group.
  body <- dv_lines("User-agent: Googlebot",
                   "User-agent: Googlebot-ImageAllow: /", "Disallow: /x", "",
                   "User-agent: *", "Disallow: /y")
  expect_identical(dv_google(body, "Googlebot-Image", "/x"), "disallow 3")
  expect_identical(dv_google(body, "Googlebot-Image", "/y"), "allow NA")
  expect_true(endsWith(dv_rows(robots_validate_text(body))$message, paste0(
    " Unless another group names it, a crawler going by `Googlebot-Image` ",
    "still gets this group from Google's matcher, since line 1 of the group ",
    "names its parent token `Googlebot`.", dv_others
  )))
  # A crawler with no parent keeps the plain wording.
  expect_true(endsWith(dv_rows(robots_validate_text(dv_a))$message, paste0(
    " Unless another group names it, a crawler going by `ExampleBot` gets the ",
    "`User-agent: *` group from Google's matcher.", dv_others
  )))
})

# ROBO-vcyuktrf review 2: over Google's 512,000-byte window the fallback
# counts no line of the group as naming the crawler or its parent, and
# states the `*` group only where a `User-agent: *` line ends inside the
# window. `dv_pad_to()` puts the first of `post` at byte `start`, padding
# with 100-byte comment lines after `pre`.
dv_pad_to <- function(pre, post, start) {
  head <- dv_lines(pre)
  need <- start - 1L - nchar(head, "bytes")
  pad <- character()
  while (need > 0L) {
    n <- min(need, 100L)
    if (n < 3L) {
      pad[[length(pad)]] <- paste0(pad[[length(pad)]], strrep("x", n))
      need <- 0L
    } else {
      pad <- c(pad, paste0("#", strrep("x", n - 2L)))
      need <- need - n
    }
  }
  paste0(head, dv_lines(pad), dv_lines(post))
}
dv_big <- paste0(" The file is over 512,000 bytes, past what Google reads, so ",
                 "what the line does to the lines after it is not stated.")

test_that("over the window no line of the group names the crawler", {
  # The group's Googlebot line starts at byte 512,000: Google never reads
  # it, so Googlebot-Image gets the `*` group, not this one.
  body <- dv_pad_to(c("User-agent: *", "Disallow: /y", ""),
                    c("User-agent: Googlebot-ImageAllow: /",
                      "User-agent: Googlebot", "Disallow: /x"),
                    512000L - 36L)
  expect_identical(nchar(body, "bytes"), 512034L)
  expect_identical(dv_google(body, "Googlebot-Image", "/x"), "allow NA")
  expect_identical(dv_google(body, "Googlebot-Image", "/y"), "disallow 2")
  row <- dv_rows(robots_validate_text(body))
  expect_identical(row$line, 5124L)
  expect_false(grepl("names its parent token", row$message, fixed = TRUE))
  expect_true(endsWith(row$message, paste0(
    " Unless another group names it by its token or its parent's, a crawler ",
    "going by `Googlebot-Image` gets the `User-agent: *` group from Google's ",
    "matcher.", dv_big, dv_others
  )))
  # The group's APIs-Google line likewise: APIs-Google gets no rules.
  body <- dv_pad_to(c("User-agent: *", "Disallow: /y", ""),
                    c("User-agent: APIs-GoogleAllow: /",
                      "User-agent: APIs-Google", "Disallow: /x"),
                    512000L - 32L)
  expect_identical(nchar(body, "bytes"), 512036L)
  expect_identical(dv_google(body, "APIs-Google", "/x"), "allow NA")
  expect_identical(dv_google(body, "APIs-Google", "/y"), "allow NA")
  row <- dv_rows(robots_validate_text(body))
  expect_identical(row$line, 5124L)
  expect_false(grepl("of the group names it", row$message, fixed = TRUE))
  expect_true(endsWith(row$message, paste0(
    sub(dv_others, "", dv_ignores("APIs-Google"), fixed = TRUE), dv_big,
    dv_others
  )))
})

test_that("over the window the `*` fallback needs a `*` line Google reads", {
  # The only `*` group lies past the window: ExampleBot gets no rules.
  pre <- c("User-agent: ExampleBotAllow: /", "Disallow: /x", "")
  star <- c("User-agent: *", "Disallow: /y")
  none <- paste0(
    " Unless another group names it, a crawler going by `ExampleBot` gets no ",
    "rules from Google's matcher: no `User-agent: *` line ends inside the ",
    "first 512,000 bytes, all Google reads.", dv_big, dv_others
  )
  body <- dv_pad_to(pre, star, 512010L)
  expect_identical(nchar(body, "bytes"), 512036L)
  for (path in c("/x", "/y")) {
    expect_identical(dv_google(body, "ExampleBot", path), "allow NA",
                     label = path)
  }
  row <- dv_rows(robots_validate_text(body))
  expect_identical(row$line, 1L)
  expect_true(endsWith(row$message, none))
  # The `*` group's lines ending by byte 512,000 are read: ExampleBot gets
  # the group.
  body <- dv_pad_to(pre, star, 512000L - 25L)
  expect_gt(nchar(body, "bytes"), 512000L)
  expect_identical(dv_google(body, "ExampleBot", "/y"), "disallow 5125")
  expect_true(endsWith(dv_rows(robots_validate_text(body))$message, paste0(
    " Unless another group names it, a crawler going by `ExampleBot` gets the ",
    "`User-agent: *` group from Google's matcher.", dv_big, dv_others
  )))
  # One byte later the `*` line ends at byte 512,001: not read.
  body <- dv_pad_to(pre, star, 512000L - 11L)
  expect_identical(dv_google(body, "ExampleBot", "/y"), "allow NA")
  expect_true(endsWith(dv_rows(robots_validate_text(body))$message, none))
})
