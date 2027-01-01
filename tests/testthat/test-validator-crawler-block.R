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
