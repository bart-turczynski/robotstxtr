# RFC 9309 section 2.2.1: identifiers and '*' differ from HTTP headers.
# Google's robots.txt specification accepts googlebot/1.2 as googlebot.
test_that("literal syntax stays separate from Google interpretation", {
  names <- c("Googlebot", "Googlebot/1.2", "Googlebot 1.2", "Multi Word",
             "/Bot", "360Spider", "MJ12bot", "https://example.test/bot",
             "Mozilla/5.0 (compatible; Bot/1.0)", "*", "__usage_ai-training",
             "\tBot\t# comment", "")
  body <- paste(paste0("User-agent: ", names), collapse = "\n")
  result <- robots_inspect_user_agents(body, source_id = "example")
  rows <- result$declarations
  expect_identical(rows$literal, c(names[1:11], "Bot", ""))
  expect_identical(rows$rfc_valid,
                   c(TRUE, rep(FALSE, 8L), TRUE, TRUE, TRUE, FALSE))
  expect_identical(rows$matcher_token,
                   c("Googlebot", "Googlebot", "Googlebot", "Multi", "",
                     "", "MJ", "https", "Mozilla", "*",
                     "__usage_ai-training", "Bot", ""))
  expect_identical(rows$suffix_candidate[2:5],
                   c("Googlebot", "Googlebot", "Multi", ""))
  expect_identical(rows$kind[10:11],
                   c("wildcard", "usage_control_candidate"))
  expect_identical(result$body, charToRaw(body))
  expect_identical(rows$source_id, rep("example", length(names)))
  expect_identical(rows$line, seq_along(names))
  expect_type(result$matcher_revision, "character")
  expect_length(result$matcher_revision, 1L)
  expect_false(is.na(result$matcher_revision))
})

test_that("raw evidence survives invalid UTF-8, NUL, BOM and line endings", {
  body <- c(as.raw(c(239, 187, 191)), charToRaw("User-agent: Bot\r\n"),
            charToRaw("User-agent: "), as.raw(255), charToRaw("\r"),
            charToRaw("User-agent: Bot"), as.raw(0), charToRaw("Tail\n"))
  result <- robots_inspect_user_agents(body)
  rows <- result$declarations
  expect_identical(rows$literal, c("Bot", NA_character_, NA_character_))
  expect_identical(rows$literal_raw[[2L]], as.raw(255))
  expect_identical(rows$literal_raw[[3L]],
                   c(charToRaw("Bot"), as.raw(0), charToRaw("Tail")))
  for (k in seq_len(nrow(rows))) {
    expect_identical(body[rows$first_byte[[k]]:rows$last_byte[[k]]],
                     rows$line_raw[[k]])
  }
  expect_true(all(c("invalid_utf8", "nul_byte") %in%
                    result$diagnostics$code))
  # The full NUL-containing field survives even though Google stops at NUL.
  expect_identical(rows$matcher_token[[3L]], "Bot")
})

test_that("every count view retains its denominator and excluded evidence", {
  result <- robots_inspect_user_agents(paste(
    "User-agent: Bot", "User-agent: bot", "User-agent: /Bot",
    "User-agent: Multi Word", "User-agent: Bot/1.2", sep = "\n"
  ))
  expect_identical(result$counts$denominator, rep(5L, 5L))
  expect_identical(result$counts$included, c(5L, 3L, 5L, 2L, 2L))
  expect_identical(result$counts$distinct_values, c(5L, 3L, 4L, 2L, 1L))
  for (operation in result$counts$operation) {
    v <- result$views[result$views$operation == operation, ]
    expect_identical(v$declaration_id, seq_len(5L))
    expect_true(all(nzchar(v$reason)))
    expect_identical(v$value_raw[!v$included],
                     result$declarations$literal_raw[!v$included])
    if (operation == "exclude_slash_or_whitespace") {
      expect_identical(v$value_raw, result$declarations$literal_raw)
      expect_identical(v$reason[3:4],
                       c("leading_slash", "internal_whitespace"))
    }
  }
})

test_that("Bing interpretation uses its own groups and full fields", {
  body <- paste("User-agent: Bot/1.2", "Disallow: /one",
                "User-agent: Other", "Disallow: /", sep = "\n")
  rows <- robots_inspect_user_agents(body, backend = "bing")$declarations
  expect_identical(rows$literal, c("Bot/1.2", "Other"))
  expect_identical(rows$matcher_token, c("Bot/1.2", "Other"))
  expect_identical(rows$interpretation_status, rep("parsed", 2L))
  expect_identical(rows$group_id, c(1L, 2L))
})

test_that("Bing interpretation is Bingbot's reading of misspelled names", {
  # One `parsed` row per User-agent line Bingbot reads, and no other.
  body <- paste("Useragent: bingbot", "Disallow: /one", "User agent: Other",
                "Disallow: /two", "User Agent: Mixed", "User-agent: Last",
                "Disallow: /", sep = "\n")
  rows <- robots_inspect_user_agents(body, backend = "bing")$declarations
  parsed <- rows[rows$interpretation_status == "parsed", ]
  expect_identical(parsed$matcher_token, c("bingbot", "Other", "Last"))
  expect_identical(parsed$group_id, 1:3)
  expect_false("Mixed" %in% parsed$literal)
  expect_identical(
    robots_inspect_user_agents(body)$declarations$matcher_token,
    c("bingbot", "Other", "Mixed", "Last")
  )
})

test_that("an unavailable backend never borrows Google interpretation", {
  result <- robots_inspect_user_agents("User-agent: Bot/1.2", "rfc9309")
  expect_identical(result$declarations$interpretation_status, "not_available")
  expect_true(is.na(result$declarations$matcher_token))
  expect_identical(result$declarations$parser_value_raw, list(NULL))
  expect_identical(result$declarations$literal, "Bot/1.2")
})

test_that("parser aliases, empty declarations and missing colons survive", {
  body <- paste("User-agents: Bot/1.2", "User-agent Other",
                "User-agent:", "Disallow: /", "User-agent Other/1.2",
                sep = "\n")
  rows <- robots_inspect_user_agents(body)$declarations
  expect_identical(rows$literal,
                   c("Bot/1.2", "Other", "", "Other/1.2"))
  expect_identical(rows$matcher_token, c("Bot", "Other", "", "Other"))
})

test_that("inspection preserves all declarations beyond Google's window", {
  body <- paste0("#", strrep("a", 512000L), "\nUser-agent: Bot\n")
  result <- robots_inspect_user_agents(body)
  expect_identical(result$declarations$literal, "Bot")
  expect_identical(result$declarations$interpretation_status, "outside_window")
  expect_true(is.na(result$declarations$group_id))
  expect_true(is.na(result$declarations$matcher_token))
})

test_that("inspection does not change evaluator decisions", {
  body <- "User-agent: Googlebot/1.2\nDisallow: /private\n"
  before <- allowed_by_robots_text(body, "https://example.test/private",
                                   "Googlebot")
  robots_inspect_user_agents(body)
  after <- allowed_by_robots_text(body, "https://example.test/private",
                                  "Googlebot")
  expect_identical(after, before)
})

test_that("empty bodies and invalid arguments have explicit outcomes", {
  for (body in list("", raw(), "# comment\n")) {
    result <- robots_inspect_user_agents(body)
    expect_equal(nrow(result$declarations), 0L)
    expect_equal(nrow(result$views), 0L)
    expect_identical(result$counts$denominator, rep(0L, 5L))
  }
  expect_error(robots_inspect_user_agents(NA_character_))
  expect_error(robots_inspect_user_agents("", c("google", "bing")))
  expect_error(robots_inspect_user_agents("", "unknown"))
  expect_error(robots_inspect_user_agents("", source_id = NA_character_))
})

test_that("accepted wildcard suffixes do not become RFC identifiers", {
  rows <- robots_inspect_user_agents(paste(
    "User-agent: googlebot*", "User-agent: * extra", sep = "\n"
  ))$declarations
  expect_identical(rows$matcher_token, c("googlebot", "*"))
  expect_identical(rows$rfc_valid, c(FALSE, FALSE))
  expect_identical(rows$no_leading_product_token, c(FALSE, TRUE))
})
