# The registry of documented AI crawler names and its loader
# (R/ai_vendor_tokens.R, #42).

# A registry file holding one good row, changed by `...`, and `again` after it.
registry_file <- function(..., again = NULL) {
  row <- as.list(rep("2026-01-31", length(ai_vendor_token_columns())))
  names(row) <- ai_vendor_token_columns()
  row[endsWith(names(row), "_source_url")] <- "https://example.com/bots"
  row[endsWith(names(row), "_date_basis")] <- "stated"
  row[c("revision", "vendor", "token", "role", "status", "note")] <-
    list("2026-01-31.1", "Example", "ExampleBot", "training", "current", "")
  changed <- list(...)
  row[names(changed)] <- changed
  rows <- as.data.frame(row, stringsAsFactors = FALSE)
  if (!is.null(again)) {
    rows <- rbind(rows, rows)
    rows[2L, names(again)] <- again
  }
  file <- tempfile(fileext = ".csv")
  utils::write.csv(rows, file, row.names = FALSE)
  file
}

test_that("the shipped registry holds the approved names, roles and statuses", {
  rows <- ai_vendor_tokens()
  expect_identical(unique(rows$revision), "2026-12-25.1")
  expect_identical(
    paste(rows$vendor, rows$token, rows$role, rows$status),
    c(
      "OpenAI GPTBot training current",
      "OpenAI OAI-SearchBot search current",
      "OpenAI ChatGPT-User user-triggered current",
      "Anthropic ClaudeBot training current",
      "Anthropic Claude-SearchBot search current",
      "Anthropic Claude-User user-triggered current",
      "Anthropic Claude-Agent user-triggered current",
      "Google Googlebot search current",
      "Google Google-Extended control current",
      "Google Google-Agent user-triggered current",
      "Google Google-GeminiNotebook user-triggered current",
      "Google Google-NotebookLM user-triggered retired",
      "Perplexity PerplexityBot search current",
      "Perplexity Perplexity-User user-triggered current",
      "Meta meta-externalagent training current",
      "Meta meta-webindexer search current",
      "Meta meta-externalfetcher user-triggered current",
      "Common Crawl CCBot training current"
    )
  )
})

test_that("only pages that show no date carry the day they were saved", {
  rows <- ai_vendor_tokens()
  undated <- c("PerplexityBot", "Perplexity-User", "meta-externalagent",
               "meta-webindexer", "meta-externalfetcher")
  saved <- function(assertion) {
    rows$token[rows[[paste0(assertion, "_date_basis")]] == "saved"]
  }
  expect_identical(saved("identity"), undated)
  expect_identical(saved("role"), c("ChatGPT-User", undated))
  expect_identical(saved("status"), undated)
})

test_that("a user-triggered name has the company's word on robots.txt", {
  rows <- ai_vendor_tokens()
  asked <- rows$role == "user-triggered"
  told <- grepl("may not apply|ignores? robots.txt|bypass robots.txt",
                rows$note)
  # Anthropic's page says that Claude-User follows robots.txt, and the page on
  # Claude-Agent names no robots.txt token.
  expect_identical(rows$token[asked & !told], c("Claude-User", "Claude-Agent"))
  expect_false(any(told & !asked))
})

test_that("the registry agrees with the crawler token list", {
  rows <- ai_vendor_tokens()
  listed <- crawler_token_list()
  at <- match(ascii_lower(rows$token), ascii_lower(listed$token))
  expect_false(anyNA(at))
  expect_identical(listed$operator[at], rows$vendor)
  expect_identical(listed$status[at], rows$status)
  # The list has not read Meta's page: it says so in a note.
  read <- listed$purpose[at] != "unknown"
  expect_identical(unique(rows$vendor[!read]), "Meta")
  expect_identical(listed$purpose[at][read], rows$role[read])
})

test_that("every name selects its own groups, else `*`, under Google", {
  # vendor_coverage_groups() reads the groups that way. A name on Google's
  # table of crawlers with a parent token would need that step there first.
  special <- google_crawler_tokens_v1()$crawler_token
  expect_identical(
    intersect(ascii_lower(ai_vendor_tokens()$token), ascii_lower(special)),
    character(0)
  )
})

test_that("a good registry file loads as written", {
  rows <- ai_vendor_token_read(registry_file(role = "training|search"))
  expect_named(rows, ai_vendor_token_columns())
  expect_identical(rows$role, "training|search")
  retired <- ai_vendor_token_read(registry_file(status = "retired"))
  expect_identical(retired$status, "retired")
})

test_that("a bad row stops the load and is named", {
  refused <- function(pattern, ...) {
    expect_error(ai_vendor_token_read(registry_file(...)), pattern)
  }
  refused("\"examplebot\" is listed twice", again = list(token = "examplebot"))
  refused("one revision", again = list(revision = "2026-01-31.2",
                                       token = "OtherBot"))
  for (revision in c("draft", "2026-01-31", "2026-99-99.1")) {
    refused("one revision", revision = revision)
  }
  for (token in c("ExampleBot/1.0", "Example Bot", "*", "", "MJ12bot")) {
    refused("is not a robots.txt product token", token = token)
  }
  refused("has no vendor", vendor = " ")
  for (role in c("", "seo", "training|training", "training|", "Training")) {
    refused("has an unknown role", role = role)
  }
  refused("has a status other than", status = "former")
})

test_that("an assertion without a dated source stops the load", {
  for (assertion in ai_vendor_token_assertions()) {
    refused <- function(field, value, pattern) {
      cell <- stats::setNames(list(value), paste0(assertion, "_", field))
      expect_error(
        ai_vendor_token_read(do.call(registry_file, cell)),
        paste0("\"ExampleBot\" has no ", assertion, " ", pattern)
      )
    }
    refused("source_url", "", "https source")
    refused("source_url", "http://example.com/", "https source")
    refused("source_url", "https://\t", "https source")
    refused("source_url", "https://#", "https source")
    refused("source_url", "https:///bots", "https source")
    refused("source_date", "", "source date")
    refused("source_date", "2026-02-30", "source date")
    refused("retrieved_date", "", "retrieval date")
    refused("date_basis", "", "date basis")
    refused("source_date", "2026-02-01", "source dated on or before")
  }
})

test_that("a page read after the revision stops the load", {
  file <- registry_file(role_retrieved_date = "2026-02-01")
  expect_error(ai_vendor_token_read(file), "has a role read after the revision")
})

test_that("a saved date is the day the page was read", {
  file <- registry_file(role_date_basis = "saved",
                        role_source_date = "2026-01-30")
  expect_error(ai_vendor_token_read(file), "saved date equal to the day")
})

test_that("a name is retired only by a dated statement", {
  file <- registry_file(status = "retired", status_date_basis = "saved")
  expect_error(ai_vendor_token_read(file), "retired without a dated statement")
})

test_that("a file with other columns is refused", {
  file <- tempfile(fileext = ".csv")
  writeLines(c("vendor,token", "Example,ExampleBot"), file)
  expect_error(ai_vendor_token_read(file), "must have the columns")
})
