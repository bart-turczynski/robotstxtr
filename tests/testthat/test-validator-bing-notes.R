# The validator describes the file as each crawler reads it.
skip_on_cran()

bn_rows <- function(..., code) {
  text <- paste0(c(...), "\n", collapse = "")
  d <- robots_validate_text(text, per_line = TRUE)$diagnostics
  d[d$code == code, , drop = FALSE]
}

bn_start <- c("User-agent: *", "Disallow: /a", "DisallowOther: /a")
bn_prefix <- "accepted_directive_prefix_redundant"

test_that("a file with several prefix lines gets the same note on each", {
  lines <- c(bn_start, "DisallowFoo: /a", "User-agent:", "Disallow: /b")
  rows <- bn_rows(lines, code = bn_prefix)
  expect_identical(rows$line, 3:4)
  expect_no_match(rows$message, "delete|in its place", ignore.case = TRUE)
  expect_match(rows$message, "check what Bingbot", fixed = TRUE)
})

test_that("a Crawl-delay can be the last line after an empty User-agent", {
  lines <- c(bn_start, "User-agent:", "Crawl-delay: 5")
  delay <- robots_parse_text(paste(lines, collapse = "\n"), "bing")$crawl_delays
  expect_true(delay$used_by_reader)
  row <- bn_rows(lines, code = bn_prefix)
  expect_identical(row$line, 3L)
  expect_no_match(row$message, "delete", ignore.case = TRUE)
  expect_match(row$message, "check what Bingbot", fixed = TRUE)
})

test_that("the index row uses the deciding line across groups", {
  lines <- c("User-agent: adidxbot", "Allow: /index.html%C3%A9",
             "User-agent: adidxbot", "User-agent: Yandex", "Disallow: /",
             "Allow: /index.html\u00e9")
  result <- robots_evaluate_text_v1(paste(lines, collapse = "\n"),
                                    "https://example.test/", "adidxbot",
                                    reader = "bing")$results
  expect_identical(result$matched_line, 2L)
  row <- bn_rows(lines, code = "allow_index_opens_folder")
  expect_false(any(row$line == 6L & grepl("Bing", row$message, fixed = TRUE)))
})

test_that("a folder with a percent sign gets no Bing reading", {
  for (folder in c("/%2b/", "/%2B/")) {
    lines <- c("User-agent: *", "Disallow: /")
    index <- paste0("Allow: ", folder, "index.htm")
    raw <- bn_rows(lines, paste0(index, "\u044f"),
                   code = "bing_rule_raw_non_ascii")
    expect_identical(raw$line, 3L)
    expect_no_match(raw$message, "folder", fixed = TRUE)
    space <- bn_rows(lines, paste0(index, " x"), code = "rule_inner_whitespace")
    expect_no_match(space$message, "Bing")
    main <- bn_rows(lines, index, code = "allow_index_opens_folder")
    expect_false(any(grepl("Bing", main$message, fixed = TRUE)))
  }
})

test_that("only the deciding Allow gets the folder note for Bing", {
  lines <- c("User-agent: *", "Disallow: /", "Allow: /index.html")
  raw <- bn_rows(lines, "Allow: /index.htm\u044f",
                 code = "bing_rule_raw_non_ascii")
  expect_no_match(raw$message, "folder", fixed = TRUE)
  space <- bn_rows(lines, "Allow: /index.htm x", code = "rule_inner_whitespace")
  expect_no_match(space$message, "Bing")
})

test_that("a bare line also limits advice about other groups and values", {
  lines <- c("User-agent: *", "Disallow: /", "Disallow:", "User-agent:",
             "Allow: /a", "User-agent: Foo", "User-agent: Foo",
             "Allow: /x /y", "Allow: /%2b", "Allow: /a%")
  codes <- c("empty_disallow_with_full_block", "rule_without_user_agent",
             "user_agent_duplicate_in_group", "rule_inner_whitespace",
             "rule_lowercase_escape", "rule_invalid_percent_escape")
  for (code in codes) {
    row <- bn_rows(lines, code = code)
    expect_gt(nrow(row), 0L, label = code)
    expect_match(row$message, "check what Bingbot", fixed = TRUE, label = code)
    expect_no_match(row$message, "delete|write |in its place|change line",
                    ignore.case = TRUE, label = code)
  }
})

test_that("advice about raw and escaped index pages considers both paths", {
  lines <- c("User-agent: *", "Disallow: /", "Allow: /index.htm\u044f")
  for (code in c("bing_rule_raw_non_ascii", "yandex_rule_inert_unicode")) {
    row <- bn_rows(lines, code = code)
    expect_identical(row$line, 3L)
    expect_match(row$message, "Check both paths", fixed = TRUE)
    expect_no_match(row$message, "Add the escaped|write their UTF-8")
  }
})

test_that("a reopened index path gets a note about the directory", {
  lines <- c("User-agent: *", "Disallow: /a/", "User-agent: Bingbot",
             "Disallow: /", "Allow: /a/index.html")
  row <- bn_rows(lines, code = "allow_reopens_wildcard_disallow")
  expect_identical(row$line, 3L)
  expect_match(row$message, "Check both paths", fixed = TRUE)
  expect_no_match(row$message, "remove the Allow", fixed = TRUE)
  adv_none(lines, row$code)
})
