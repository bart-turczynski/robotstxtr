# user_agent_product_name: a User-agent value that is exactly `Claude`,
# Anthropic's product name, where the crawler is called ClaudeBot.

product_body <- function(value) {
  paste0("User-agent: *\nAllow: /\n\nUser-agent: ", value, "\nDisallow: /\n")
}

rows_of <- function(body, code = "user_agent_product_name", ...) {
  d <- robots_validate_text(body, ...)$diagnostics
  d[d$code == code, , drop = FALSE]
}

test_that("canonical message: user_agent_product_name", {
  row <- rows_of(product_body("Claude"))
  expect_identical(row$line, 4L)
  expect_identical(row$severity, "info")
  expect_identical(row$directive, "user-agent")
  expect_identical(row$raw_text, "User-agent: Claude")
  expect_snapshot(row$message)
})

test_that("`Claude` draws the row in any ASCII case, and no near miss", {
  for (value in c("Claude", "claude", "CLAUDE", "cLaUdE", "Claude # note",
                  " Claude\t")) {
    body <- product_body(value)
    expect_identical(rows_of(body)$line, 4L, label = value)
    expect_identical(nrow(rows_of(body, "user_agent_near_miss")), 0L,
                     label = value)
  }
  twice <- "User-agent: Claude\nUser-agent: claude\nDisallow: /\n"
  expect_identical(rows_of(twice)$line, 1:2)
})

test_that("crawler names, longer values and other products draw no row", {
  silent <- c(
    "ClaudeBot", "Claude-User", "Claude-SearchBot", "Claude-Web",
    "Claude-Agent", "Claude Something", "Claude/1.0", "Claude*", "Claude-",
    "Claude.", "Claud", "Claudee", "*", "", "Claude Disallow: /",
    "Clаude", "Claude\u00a0", "Anthropic", "ChatGPT", "ChatGPT Agent",
    "Amazon Kendra", "Gemini"
  )
  for (value in silent) {
    expect_identical(nrow(rows_of(product_body(value))), 0L, label = value)
  }
  # Google's value ends at the NUL; the line as written says more.
  nul <- c(charToRaw("User-agent: Claude"), as.raw(0L),
           charToRaw("Bot\nDisallow: /\n"))
  expect_identical(nrow(rows_of(nul)), 0L)
})

test_that("a byte that is not UTF-8 neither draws the row nor stops it", {
  bad <- c(charToRaw("User-agent: Claud"), as.raw(0xe9),
           charToRaw("\nDisallow: /\n"))
  expect_identical(nrow(rows_of(bad)), 0L)
  expect_identical(rows_of(c(bad, charToRaw(product_body("Claude"))))$line, 6L)
})

test_that("a file that names ClaudeBot gets its line, not the advice", {
  advice <- "add a `User-agent: ClaudeBot` line"
  named <- "The file also names `ClaudeBot`, at line "
  for (case in list(
    list(paste0(product_body("Claude"), "\nUser-agent: claudebot\nAllow: /\n"),
         "7."),
    list("User-agent: ClaudeBot\nUser-agent: Claude\nDisallow: /\n", "1.")
  )) {
    row <- rows_of(case[[1L]])
    expect_identical(nrow(row), 1L)
    expect_match(row$message, paste0(named, case[[2L]]), fixed = TRUE)
    expect_no_match(row$message, advice, fixed = TRUE)
  }
  # ClaudeBot was observed not to take a versioned value as its name.
  for (other in c("ClaudeBot/1.0", "Claude-User", "Claude-SearchBot")) {
    row <- rows_of(paste0(product_body("Claude"), "\nUser-agent: ", other,
                          "\nAllow: /\n"))
    expect_match(row$message, advice, fixed = TRUE, label = other)
    expect_no_match(row$message, named, fixed = TRUE, label = other)
  }
})

test_that("a line never gets this row and a near miss", {
  # `Claude` is one edit from this added name.
  body <- product_body("Claude")
  expect_identical(
    nrow(rows_of(body, "user_agent_near_miss", extra_crawlers = "Claudee")),
    1L
  )
  expect_identical(nrow(rows_of(body, extra_crawlers = "Claudee")), 0L)
  # The option is for the near-miss check only.
  expect_identical(nrow(rows_of(body, extra_crawlers = "Claude")), 1L)
})
