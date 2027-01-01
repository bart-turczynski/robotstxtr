# What a row's text says holds for the file it is about (#135): one test for
# each corrected sentence.

skip_on_cran()

claims <- function(lines, code, ...) {
  body <- if (is.raw(lines)) lines else paste0(lines, "\n", collapse = "")
  d <- robots_validate_text(body, per_line = TRUE, ...)$diagnostics
  d$message[d$code %in% code]
}

test_that("the ChatGPT-User row says what naming OAI-SearchBot changes", {
  code <- "named_group_not_obeyed"
  own <- c("User-agent: ChatGPT-User", "Disallow: /")
  merged <- "Line 1 names it already: the groups are then read as one"
  star <- "OAI-SearchBot then no longer follows the `User-agent: *` group"
  beside <- c("User-agent: OAI-SearchBot", "Allow: /", "", own)
  expect_match(claims(beside, code), merged, fixed = TRUE)
  expect_no_match(claims(beside, code), "drops out of", fixed = TRUE)
  adv_none(beside, code)
  under <- c("User-agent: *", "Disallow: /b", "", own)
  expect_match(claims(under, code), star, fixed = TRUE)
  expect_match(claims(under, code), "drops out of", fixed = TRUE)
  adv_none(under, code)
  expect_no_match(claims(own, code), paste0(merged, "|", star))
  expect_match(claims(c(own, "Allow: /"), code),
               "so if they block the whole site, it drops out of", fixed = TRUE)
  # In a group that is for `*` too, OAI-SearchBot keeps its rules (#267).
  within <- append(own, "User-agent: *", 1L)
  expect_no_match(claims(within, code), star, fixed = TRUE)
  adv_none(within, code)
  expect_match(claims(c(within, "", under[1:2]), code), star, fixed = TRUE)
})

test_that("a ChatGPT-User group is an info where its rules hold (#267)", {
  code <- "named_group_not_obeyed"
  file <- function(user, search) {
    c("User-agent: GPTBot", "Disallow: /", "", "User-agent: ChatGPT-User", user,
      "", "User-agent: OAI-SearchBot", search)
  }
  severity <- function(user, search) {
    d <- robots_validate_text(paste0(file(user, search), "\n", collapse = "")
    )$diagnostics
    d$severity[d$code == code]
  }
  # What ChatGPT's fetcher gets, and what the group for it asks for.
  answers <- function(user, search, paths) {
    vapply(c("ChatGPT-User", "asks"), function(who) {
      body <- file(user, search)
      if (who == "asks") {
        body <- body[seq_len(4L + length(user))]
        body <- sub("ChatGPT-User", "OAI-SearchBot", body, fixed = TRUE)
      }
      robots_evaluate_text_v1(
        paste0(body, "\n", collapse = ""), paste0("https://a.example", paths),
        reader = "chatgpt"
      )$results$url_decision
    }, character(length(paths)))
  }
  paths <- c("/", "/a", "/a/", "/a/b", "/b", "/c?d", "/a$z")
  block <- "Disallow: /"
  same <- list(
    list(block, block),
    list(c("Disallow: /a/", "Disallow: /b"),
         c("Disallow: /b", "Disallow: /a/")),
    list(c("Disallow: /a/", block), block),
    list(c("Allow: /a", block), c(block, "Allow: /a")),
    list("Allow: /", "Allow: /"), list("Disallow:", "Allow: /a"),
    list(c("Disallow: /a*", "Disallow: /b"),
         c("Disallow: /b**", "Disallow: /a"))
  )
  for (x in same) {
    label <- toString(unlist(x))
    expect_identical(severity(x[[1L]], x[[2L]]), "info", info = label)
    expect_no_match(claims(file(x[[1L]], x[[2L]]), code), "To restrict them",
                    info = label)
    got <- answers(x[[1L]], x[[2L]], paths)
    expect_identical(got[, 1L], got[, 2L], info = label)
  }
  expect_match(claims(file(block, block), code), paste(
    "The rules for `OAI-SearchBot` (line 7) give ChatGPT-User the answers",
    "this group asks for, so nothing needs doing."
  ), fixed = TRUE)
  # Something meant to be closed is open, or the other way round.
  other <- list(
    list(block, "Disallow: /a/"), list("Disallow: /a/", block),
    list("Allow: /", block), list(block, c(block, "Allow: /a")),
    list(c("Disallow: /a*", "Disallow: /a*b"), "Disallow: /a*b"),
    # A `*` at the end counts beside an Allow, and after a `$`.
    list(c("Disallow: /a*", "Allow: /a"), c("Disallow: /a", "Allow: /a")),
    list("Disallow: /a$*", "Disallow: /a$")
  )
  for (x in other) {
    label <- toString(unlist(x))
    expect_identical(severity(x[[1L]], x[[2L]]), "warning", info = label)
    got <- answers(x[[1L]], x[[2L]], paths)
    expect_false(identical(got[, 1L], got[, 2L]), info = label)
  }
  # The AI crawler report says of ChatGPT-User what its fetcher gets.
  for (x in c(same, other)) {
    report <- robots_ai_crawlers_v1(
      paste0(file(x[[1L]], x[[2L]]), "\n", collapse = ""), paths
    )$coverage
    expect_identical(report$url_decision[report$token == "ChatGPT-User"],
                     unname(answers(x[[1L]], x[[2L]], paths)[, 1L]),
                     info = toString(unlist(x)))
  }
  expect_identical(within_a_prefix(c("/b", "/a/", "/", "/a*", "*")),
                   c(TRUE, TRUE, FALSE, TRUE, FALSE))
})

test_that("rules go into one group only where the groups name the same", {
  code <- "user_agent_repeated_group"
  one <- c("User-agent: GPTBot", "Disallow: /private/", "",
           "User-agent: GPTBot", "Disallow: /")
  expect_match(claims(one, code), "put their rules in one group.",
               fixed = TRUE)
  adv_none(one, code)
  shared <- append(one, "User-agent: CCBot", 1L)
  expect_match(claims(shared, code), "can change the rules of the others",
               fixed = TRUE)
  expect_no_match(claims(shared, code), "put their rules", fixed = TRUE)
  adv_none(shared, code)
})

test_that("an empty Disallow is said to win on Yandex where it does", {
  code <- "allow_all_disallow"
  said <- paste("In the package's Yandex matcher, an empty Disallow wins over",
                "a matching Disallow with at most one character besides `*`",
                "and a final `$`, for a crawler that follows both.")
  for (value in c("*?", "/*?", "*a", "*/p", "*p?", "/p", "*$")) {
    lines <- c("User-agent: *", "Disallow:", paste("Disallow:", value))
    wins <- match_yandex_v1(
      list(charToRaw(paste0(lines, "\n", collapse = ""))),
      "https://example.com/p?a=1", "YandexBot"
    )$url_decision == "allow"
    expect_identical(grepl(said, claims(lines, code), fixed = TRUE), wins,
                     label = value)
  }
  # Yandex reads these two names as one crawler.
  merged <- c("User-agent: YandexAdditional", "Disallow:", "",
              "User-agent: YandexAdditionalBot", "Disallow: *a")
  expect_identical(match_yandex_v1(
    list(charToRaw(paste0(merged, "\n", collapse = ""))),
    "https://example.com/a", "YandexAdditionalBot"
  )$url_decision, "allow")
  expect_match(claims(merged, code), said, fixed = TRUE)
  # A full block has a row of its own.
  expect_no_match(claims(c("User-agent: *", "Disallow:", "Disallow: /"), code),
                  "Yandex", fixed = TRUE)
})

test_that("a full block that Yandex lifts is not said to block it", {
  row <- claims(c("User-agent: Yandex", "Disallow: /", "Disallow:"),
                "empty_disallow_with_full_block")
  expect_match(row, "`Disallow: /` (line 2) covers every path for Yandex",
               fixed = TRUE)
  expect_no_match(row, "blocks every path for", fixed = TRUE)
})

test_that("the Claude-User sentence speaks of every Disallow it holds for", {
  said <- "It reads the file's other Disallows that end in '/' the same way."
  one <- c("User-agent: *", "Disallow: /wp-admin/")
  code <- "rule_slash_split"
  expect_no_match(claims(one, code), said, fixed = TRUE)
  # A pattern with a `*` has no such row of its own.
  expect_match(claims(c(one, "Disallow: /*/feed/"), code), said, fixed = TRUE)
  expect_no_match(claims(c(one, "Disallow: /", "Allow: /b/"), code), said,
                  fixed = TRUE)
})

test_that("rules not shown count in what a list of rules is said to do", {
  empty <- c("User-agent: *", paste0("Disallow: /", letters[1:5], "?$"))
  lead <- "block only the URL with an empty query"
  code <- "rule_end_anchor_query"
  expect_match(claims(empty, code), lead, fixed = TRUE)
  expect_no_match(claims(c(empty, "Disallow: /f$"), code), lead, fixed = TRUE)
})

test_that("a missed Allow is said to leave closed what a Disallow closes", {
  expect_match(claims(c("User-agent: *", "Allow: /*?page="),
                      "rule_query_parameter_position"),
               "This rule then does not reopen those that a Disallow matches.",
               fixed = TRUE)
})

test_that("a control token is not said to fetch", {
  code <- "user_agent_near_miss"
  for (name in c("GoogleExtended", "ApplebotExtended")) {
    row <- claims(c(paste("User-agent:", name), "Disallow: /"), code)
    expect_match(row, "The token fetches nothing itself.", fixed = TRUE)
    expect_no_match(row, "It may (not )?fetch")
    open <- claims(c(paste("User-agent:", name), "Allow: /", "",
                     "User-agent: *", "Disallow: /"), code)
    expect_match(open, "The use it controls may not take '/'", fixed = TRUE)
  }
  expect_match(claims(c("User-agent: GPTBott", "Disallow: /"), code),
               "It may fetch '/' as written", fixed = TRUE)
})

test_that("an Allow of an index page is said to open its folder on Google", {
  said <- "so it still applies to '/a/'."
  opens <- function(value) {
    body <- charToRaw(paste0("User-agent: *\nDisallow: /\nAllow: ", value))
    match_google_v1(body, "https://example.com/a/", "x")$url_decision == "allow"
  }
  values <- c(
    rule_trailing_invisible_character = "/a/index.html\u00a0",
    rule_inner_whitespace = "/a/index.html b",
    rule_control_character = "/a/index.html\001",
    rule_unencoded_character = "/a/index.html{b}",
    rule_invalid_percent_escape = "/a/index.html%zz"
  )
  for (code in names(values)) {
    value <- values[[code]]
    expect_true(opens(value), label = code)
    expect_match(claims(c("User-agent: *", "Disallow: /",
                          paste("Allow:", value)), code), said, fixed = TRUE)
    expect_no_match(claims(c("User-agent: *", paste("Disallow:", value)),
                           code), said, fixed = TRUE)
  }
  # The folder itself holds what no URL does.
  expect_false(any(grepl("still applies", claims(
    c("User-agent: *", "Allow: /a b/index.html"), "rule_inner_whitespace"
  ), fixed = TRUE)))
})

test_that("a rule that matches no path is not said to match URLs", {
  for (value in c("{{path}}", "%postname%", "100%")) {
    rows <- claims(c("User-agent: *", paste("Disallow:", value)),
                   c("rule_unencoded_character", "rule_invalid_percent_escape"))
    expect_length(rows, 1L)
    expect_no_match(rows, "match")
  }
})

test_that("the path of a full URL is suggested as browsers spell it", {
  row <- function(url) {
    claims(c("User-agent: *", paste("Disallow:", url)),
           "rule_missing_leading_slash")
  }
  expect_match(row("https://example.com/a?q='x"), "instead: '/a?q=%27x'.",
               fixed = TRUE)
  expect_match(row("https://example.com/a^b?c^d"), "instead: '/a%5Eb?c^d'.",
               fixed = TRUE)
})

test_that("a character that hides before the slash is named", {
  for (point in c(0xa0, 0xad, 0x202f, 0x2060, 0x3000, 0x200b)) {
    row <- claims(c("User-agent: *",
                    paste0("Disallow: ", intToUtf8(point), "/private/")),
                  "rule_missing_leading_slash")
    expect_match(row, sprintf("invisible character (U+%04X).", point),
                 fixed = TRUE)
  }
})

test_that("a bracket outside the host makes no License URI", {
  uri <- function(x) rsl_license_uri(x, lapply(x, charToRaw))
  bad <- c("https://e.test/[a]", "https://e.test/?a[]=1", "https://[::1/a",
           "https://e.test]/", "a", "https://e.test/%zz")
  good <- c("https://e.test/a", "https://[::1]:8080/a?b=c",
            "https://[2001:db8::1]", "https://u:p@e.test:80/",
            "urn:isbn:0451450523", "mailto:a@e.test",
            "https://e.test?a", "file:///a")
  expect_identical(uri(bad), logical(length(bad)))
  expect_identical(uri(good), !logical(length(good)))
})

test_that("no message holds a control character of the file", {
  odd <- as.raw(c(0x09, 0x1b, 0x07, 0x7f))
  add <- function(before, after) c(charToRaw(before), odd, charToRaw(after))
  body <- c(add("User-agent: Goo", "glebot\n"), add("Disallow: /a", "b\n"),
            charToRaw("Disallow: /p"), as.raw(0xe2), odd,
            as.raw(c(0x80, 0x0a)),
            add("Allow: /a", "b/\n"), add("Sitemap: /s", "\n"),
            add("Foo", ": x\n"), add("License: ", "\n"),
            add("User-agent: GPT", "Bott\n"), add("Disallow: /q?a", "=\n"),
            charToRaw("User-agent: *\nDisallow: /a\n"))
  rows <- robots_validate_text(body, per_line = TRUE)$diagnostics
  expect_true("invalid_utf8" %in% rows$code)
  expect_no_match(rows$message, "[\001-\037\177]", perl = TRUE)
})

test_that("a printed comparison says that its pairs are compared by bytes", {
  found <- robots_compare_documents(
    data.frame(document_id = c("a", "b"), order = 1:2,
               text = c("User-agent: *\nDisallow: /a",
                        "User-agent: *\nDisallow: /b")),
    tokens = "examplebot", readers = "google"
  )
  expect_output(print(found), "Pairs by bytes: ", fixed = TRUE)
})
