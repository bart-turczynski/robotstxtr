test_that("inspection and AI readers agree on every shared purpose", {
  readers <- ai_vendor_tokens()
  expect_identical(setdiff(ai_reader_tokens()$token, readers$token),
                   character())
  readers <- readers[match(ai_reader_tokens()$token, readers$token), ]
  body <- paste("User-agent:", readers$token, collapse = "\n")
  rows <- robots_inspect_user_agents(body)$annotations
  expect_identical(rows$canonical, readers$token)
  expect_identical(rows$purpose, readers$role)
  extra <- data.frame(token = "ShopBot", purpose = "control")
  expect_identical(robots_inspect_user_agents(
    "User-agent: ShopBot", extra_crawlers = extra
  )$annotations$purpose, "control")
})

test_that("near misses report purposes from the suggested record", {
  message_for <- function(value, extra = NULL) {
    body <- paste0("User-agent: ", value, "\nDisallow: /")
    rows <- robots_validate_text(body, extra_crawlers = extra)$diagnostics
    rows$message[rows$code == "user_agent_near_miss"]
  }
  expect_match(message_for("GTBot"), "Its listed purpose is training")
  expected <- c(search = "Its listed purpose is search.",
                training = "Its listed purpose is training.",
                "search|seo" = "Its listed purposes are search, seo.")
  for (purpose in names(expected)) {
    extra <- data.frame(token = "ShopBot", purpose = purpose)
    expect_match(message_for("ShopBto", extra), expected[[purpose]],
                 fixed = TRUE)
  }
})

test_that("coverage counts distinct literal names and excludes suggestions", {
  body <- paste("User-agent: GPTBot", "User-agent: gptbot",
                "User-agent: GTBot", "User-agent: UnrelatedReader",
                "User-agent: GPTBot/1", "User-agent: *", "User-agent:",
                "Disallow: /", sep = "\n")
  x <- robots_inspect_user_agents(body)
  a <- x$annotations
  expect_identical(a$declaration_id, x$declarations$declaration_id)
  expect_identical(a$literal, x$declarations$literal)
  expect_identical(a$evidence[1:3], c("exact", "case_variant", "near_miss"))
  expect_identical(a$canonical[1:2], rep("GPTBot", 2))
  expect_identical(a$suggestion[3], "GPTBot")
  expect_true(all(is.na(a$operator[-(1:2)])))
  expect_identical(a$operator[2], "OpenAI")
  expect_identical(a$purpose[2], "training")
  expect_identical(a$status[2], "current")
  expect_identical(a$source[3], a$source[1])
  expect_true(crawler_token_is_date(a$read[1]))
  expect_identical(x$coverage, data.frame(listed = 1L, unlisted = 3L))
  expect_true(nzchar(x$crawler_revision))
})

test_that("a local record joins to raw evidence and leaves decisions alone", {
  body <- "User-agent: ShopBot\nDisallow: /private"
  url <- "https://example.test/private"
  extra <- data.frame(token = "ShopBot", operator = "Example",
                      purpose = "search|seo", status = "retired",
                      source = "Team handbook v2", read = "2026-01-31")
  before <- allowed_by_robots_text(body, url, "ShopBot")
  x <- robots_inspect_user_agents(body, extra_crawlers = extra)
  joined <- merge(x$declarations, x$annotations, by = "declaration_id")
  expect_identical(joined$line_raw[[1]], charToRaw("User-agent: ShopBot"))
  expect_identical(joined$origin, "user")
  expect_identical(joined$purpose, "search|seo")
  expect_identical(joined$status, "retired")
  expect_identical(joined$source, "Team handbook v2")
  expect_identical(allowed_by_robots_text(body, url, "ShopBot"), before)
  expect_identical(robots_inspect_user_agents(
    body, extra_crawlers = "ShopBot"
  )$annotations$purpose, "unknown")
  typo <- "User-agent: ShopBto\nDisallow: /"
  report <- robots_validate_text(typo, extra_crawlers = extra)
  expect_true("user_agent_near_miss" %in% report$diagnostics$code)
})

test_that("empty input still rejects invalid or conflicting annotations", {
  inspect <- function(...) {
    robots_inspect_user_agents("", extra_crawlers = data.frame(...))
  }
  expect_error(inspect(token = "gptbot"), "already on the list")
  expect_error(inspect(token = c("ShopBot", "Shopbot")), "listed twice")
  expect_error(inspect(token = "ShopBot", read = "2026-02-29"), "read date")
  expect_error(inspect(token = "ShopBot", source = " "), "blank source")
  expect_error(inspect(token = "ShopBot", operator = 42), "text value")
  for (bad in c("", "other", "search|", "unknown|seo", "seo|seo")) {
    expect_error(inspect(token = "ShopBot", purpose = bad), "invalid purpose")
  }
})
