# The readers decide which groups each crawler gets (#293).
skip_on_cran()

cb_body <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

cb_row <- function(body, code) {
  d <- robots_validate_text(body)$diagnostics
  d$message[d$code == code]
}

cb_read <- function(body, token, reader, path = "/x") {
  robots_evaluate_text_v1(body, paste0("https://example.test", path),
                          token, reader, reader)$results
}

test_that("a joined group's block takes in the crawler's other groups", {
  body <- cb_body("User-agent: *", "Allow: /", "", "User-agent: *",
                  "Crawl-delay: 5", "User-agent: foo", "Disallow: /")
  expect_identical(cb_read(body, "other", "google")$url_decision, "allow")
  row <- cb_row(body, "user_agent_joined_across_directive")
  expect_length(row, 1L)
  expect_no_match(row, "full block")

  body <- cb_body("User-agent: bingbot", "", "User-agent: foo", "Disallow: /",
                  "User-agent:", "Allow: /x")
  expect_identical(cb_read(body, "bingbot", "google")$url_decision, "disallow")
  expect_identical(cb_read(body, "bingbot", "bing")$url_decision, "allow")
  row <- cb_row(body, "user_agent_joined_across_blank")
  expect_length(row, 1L)
  expect_no_match(row, "full block")
})

test_that("Yandex can give an earlier name a rule from a later group", {
  body <- cb_body("User-agent: YandexBot", "", "User-agent: foo",
                  "Disallow: /", "User-agent: YandexBot", "Disallow: /x")
  expect_identical(cb_read(body, "YandexBot", "yandex")$matched_line, 6L)
  row <- cb_row(body, "user_agent_joined_across_blank")
  expect_length(row, 1L)
  expect_no_match(row, "gives YandexBot no rules")
})

test_that("an empty Disallow on Yandex leaves longer rules in effect", {
  body <- cb_body("User-agent: YandexAdditionalBot", "Disallow: /",
                  "Disallow:", "User-agent: YandexAdditional", "Disallow: /x")
  read <- cb_read(body, "YandexAdditionalBot", "yandex", c("/x", "/y"))
  expect_identical(read$url_decision, c("disallow", "allow"))
  row <- cb_row(body, "empty_disallow_with_full_block")
  expect_length(row, 1L)
  expect_no_match(row, "blocks nothing")
})

test_that("the rule that blocks a query is a Disallow of every path", {
  body <- cb_body("User-agent: YandexBot", "Disallow: /**", "Allow: /",
                  "Disallow: /a", "Allow: /a$")
  read <- cb_read(body, "YandexBot", "yandex", c("/a", "/a?x=1"))
  expect_identical(read$url_decision, c("allow", "disallow"))
  expect_identical(read$matched_line, c(5L, 4L))
  expect_length(cb_row(body, "allow_end_anchor_query"), 0L)
})

test_that("each crawler can have its own Disallow of every path", {
  for (rules in list(
    c("Disallow: /", "Disallow: **"),
    c("User-agent: bingbot", "Disallow: **", "User-agent: foo", "Disallow: /")
  )) {
    body <- cb_body("User-agent: foo", "User-agent: bingbot", "Allow: /a$",
                    rules)
    read <- cb_read(body, "bingbot", "bing", c("/a", "/a?x=1"))
    expect_identical(read$url_decision, c("allow", "disallow"))
    expect_identical(read$matched_line, c(3L, 5L))
    row <- cb_row(body, "allow_end_anchor_query")
    expect_length(row, 1L)
    expect_no_match(row, "but not for 'bingbot'")
  }
})

test_that("a name shortened by Google can fall back to star elsewhere", {
  body <- cb_body("User-agent: YandexAdditionalBot/1.0", "Disallow: /",
                  "Disallow:")
  expect_identical(cb_read(body, "YandexAdditionalBot", "bing")$url_decision,
                   "allow")
  row <- cb_row(body, "empty_disallow_with_full_block")
  expect_length(row, 1L)
  expect_no_match(row, "Google and Bing")

  body <- cb_body("User-agent: bingbot/2.0", "Disallow: /", "Disallow:",
                  "User-agent: *", "Disallow: /x")
  expect_identical(cb_read(body, "bingbot", "yandex")$matched_line, 5L)
  row <- cb_row(body, "empty_disallow_with_full_block")
  expect_length(row, 1L)
  expect_no_match(row, "blocks nothing")
})

test_that("a whole block and a delay below a nameless line go together", {
  # Bing keeps the delay in the group that it blocks, or for nobody (#292),
  # and the row on the block (#293) says the same with and without the delay.
  delay <- c("User-agent:", "Crawl-delay: 5")
  cases <- list(
    list(c("User-agent: bingbot", "Disallow: /"), TRUE, "Bingbot reads it."),
    list(c("User-agent: bingbot", "Disallow: /*", "Disallow:"), TRUE,
         "Bingbot reads it."),
    list(c("User-agent: *", "Disallow: */*"), FALSE, "slows none down"),
    list(c("User-agent: *", "Disallow: /", "Host: x"), TRUE, "such as Bingbot")
  )
  for (case in cases) {
    body <- paste0(c(case[[1L]], delay), "\n", collapse = "")
    expect_identical(
      robots_parse_text(body, "bing")$crawl_delays$used_by_reader, case[[2L]]
    )
    answer <- robots_evaluate_text_v1(
      body, paste0("https://example.com", c("/", "/a?x=1")), "bingbot",
      reader = "bing"
    )$results
    expect_identical(answer$url_decision, c("disallow", "disallow"))
    found <- robots_validate_text(body)$diagnostics
    row <- found$message[startsWith(found$message, "`Crawl-delay`")]
    expect_match(row, case[[3L]], fixed = TRUE)
    block <- function(body) {
      d <- robots_validate_text(body)$diagnostics
      d$message[d$code == "search_crawlers_blocked"]
    }
    expect_match(block(body), "Bingbot", fixed = TRUE)
    expect_identical(
      block(body), block(paste0(case[[1L]], "\n", collapse = ""))
    )
  }
})

test_that("the empty Disallow row leaves Bing out beside its own Allow", {
  code <- "empty_disallow_with_full_block"
  for (agent in c("bingbot", "Bingbot/2.0", "adidxbot")) {
    body <- cb_body(paste("User-agent:", agent), "Disallow: /*", "Disallow:",
                    "User-agent:", "Allow: /robots.txt$")
    token <- if (agent == "adidxbot") agent else "bingbot"
    read <- cb_read(body, token, "bing", c("/", "/robots.txt", "/robots.txt/"))
    expect_identical(read$url_decision, c("disallow", "allow", "disallow"))
    expect_match(cb_row(body, code), "^On Google, ")
  }
  body <- cb_body("User-agent: bingbot", "Disallow: /*", "Disallow:",
                  "User-agent:", "AllowAITraining: /a", "Disallow: /a*")
  read <- cb_read(body, "bingbot", "bing", c("/a", "/ab", "/b"))
  expect_identical(read$matched_line, c(6L, 6L, 2L))
  expect_identical(read$url_decision, rep("disallow", 3L))
  expect_match(cb_row(body, code), "^On Google, ")

  body <- cb_body("User-agent: bingbot", "Disallow: /**", "Disallow:",
                  "User-agent:", "AllowAITraining: abc")
  read <- cb_read(body, "bingbot", "bing", c("/a", "/abc", "/b"))
  expect_identical(read$url_decision, rep("disallow", 3L))
  expect_match(cb_row(body, code), "^On Google, ")
  expect_match(cb_row(body, "search_crawlers_blocked"), "Bingbot")
})

test_that("the empty Disallow row leaves the winning rule to Bingbot", {
  # Bingbot alone reads the last line in the group above it. The longer rule
  # wins, and the Allow where both are as long.
  for (allow in list(character(), "Allow: /a")) {
    for (block in c("/", "/*", "*/*")) {
      for (last in c("/", "/*")) {
        body <- cb_body("User-agent: *", paste("Disallow:", block), allow,
                        "Disallow:", "User-agent:",
                        paste("AllowAITraining:", last))
        shut <- cb_read(body, "bingbot", "bing")$url_decision == "disallow"
        expect_identical(shut, nchar(block) > nchar(last))
        row <- cb_row(body, "empty_disallow_with_full_block")
        expect_match(row, "^On Google, ")
        expect_no_match(row, "meant to be let in")
        # This row says so only where it is sure.
        search <- cb_row(body, "search_crawlers_blocked")
        expect_true(shut || !any(grepl("Bingbot", search, fixed = TRUE)))
      }
    }
  }
  # A longer Allow opens some page, so Bing does not block every path.
  row <- cb_row(
    cb_body("User-agent: *", "Disallow: /*", "Disallow:", "User-agent:",
            "AllowAITraining: /a/"), "empty_disallow_with_full_block"
  )
  expect_match(row, "^On Google, ")
})
