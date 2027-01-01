# Files that the random row checker (dev/validator-rows) found without a row
# that they need (#284).

skip_on_cran()

mr_body <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

mr_rows <- function(body, code) {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == code, c("line", "severity", "message")]
}

mr_answers <- function(body, agent, matcher, paths) {
  robots_evaluate_text_v1(body, paste0("https://example.test", paths), agent,
                          matcher, matcher)$results$url_decision
}

test_that("crawlers of one group can have `/x` allowed by different rules", {
  file <- c("User-agent: *", "Allow: /x/$", "Disallow: ", "",
            "User-agent: otherbot", "User-agent: YandexImages",
            "Disallow: /x/", "", "User-agent: YandexAdditionalBot",
            "User-agent: yandeximages", "Disallow: /", "Disallow: /y",
            "Allow: /x")
  for (body in list(mr_body(file), mr_body(file[5:10], "Allow: /x"))) {
    for (who in list(c("otherbot", "google"), c("YandexImages", "yandex"),
                     c("YandexImages", "google"))) {
      expect_identical(mr_answers(body, who[[1L]], who[[2L]], c("/x/", "/x")),
                       c("disallow", "allow"), info = who)
    }
    row <- mr_rows(body, "rule_slash_split")
    expect_match(row$message, paste("^The Disallow on line [37] blocks the",
                                    "URL '/x/', but '/x' stays allowed"))
    expect_match(row$message, "'otherbot' and 'YandexImages'", fixed = TRUE)
  }
})

test_that("a crawler for which `/x` is blocked too still takes the row away", {
  body <- mr_body("User-agent: otherbot", "User-agent: ExampleBot",
                  "Disallow: /x/", "", "User-agent: ExampleBot",
                  "Disallow: /x")
  expect_identical(mr_answers(body, "ExampleBot", "google", "/x"), "disallow")
  expect_identical(mr_answers(body, "otherbot", "google", "/x"), "allow")
  expect_identical(nrow(mr_rows(body, "rule_slash_split")), 0L)
  # An Allow names the line that blocks `/x`, so that has to be one line.
  body <- mr_body("User-agent: otherbot", "User-agent: ExampleBot",
                  "Allow: /x/", "", "User-agent: otherbot", "Disallow: /",
                  "", "User-agent: ExampleBot", "Disallow: /x")
  for (agent in c("otherbot", "ExampleBot")) {
    expect_identical(mr_answers(body, agent, "google", c("/x/", "/x")),
                     c("allow", "disallow"))
  }
  expect_identical(nrow(mr_rows(body, "rule_slash_split")), 0L)
})

test_that("the other slash files of the ticket have their row", {
  bing <- mr_body("User-agent: bingbot", "User-agent: *", "Disallow: /a/",
                  "Disallow: /a/*.css$")
  expect_identical(mr_answers(bing, "bingbot", "bing", c("/a/", "/a")),
                   c("disallow", "allow"))
  expect_match(mr_rows(bing, "rule_slash_split")$message, "'bingbot' and '*'",
               fixed = TRUE)
  star <- mr_body("User-agent: *", "User-agent: other", "Allow: /%c3%a9/",
                  "Disallow: /x/")
  expect_identical(mr_answers(star, "other", "google", c("/x/", "/x")),
                   c("disallow", "allow"))
  expect_match(mr_rows(star, "rule_slash_split")$message, "'*' and 'other'",
               fixed = TRUE)
})

test_that("of two spellings of a folder, the one that Bing reads is named", {
  raw <- "Disallow: /\u00e9/*.css"
  escaped <- "Disallow: /%C3%A9/*.css"
  says <- function(line) {
    sprintf("^The Disallow on line %d .* blocks '/%%C3%%A9/x.css'[.] A page",
            line)
  }
  for (agents in list("User-agent: bingbot",
                      c("User-agent: bingbot", "User-agent: YandexBot"))) {
    n <- length(agents)
    body <- mr_body(agents, raw, escaped)
    read <- robots_evaluate_text_v1(
      body, "https://example.test/%C3%A9/x.css", "bingbot", "bing", "bing"
    )$results
    expect_identical(read$url_decision, "disallow")
    expect_identical(read$matched_line, n + 2L)
    expect_match(mr_rows(body, "rule_render_resource_blocked")$message,
                 says(n + 2L))
  }
  # The raw rule alone blocks nothing for it.
  alone <- mr_body("User-agent: bingbot", raw)
  expect_identical(mr_answers(alone, "bingbot", "bing", "/%C3%A9/x.css"),
                   "allow")
  expect_identical(nrow(mr_rows(alone, "rule_render_resource_blocked")), 0L)
  # Beside another crawler, which reads both, the row names both rules and
  # leaves Bingbot out.
  mixed <- mr_rows(mr_body("User-agent: bingbot", "User-agent: otherbot", raw,
                           escaped), "rule_render_resource_blocked")$message
  expect_match(mixed, "Disallow on line 3 .* The Disallow on line 4 does the")
  expect_match(mixed, "holds for 'otherbot', but not for 'bingbot'",
               fixed = TRUE)
})
