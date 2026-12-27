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
  expect_identical(unique(rows$revision), "2026-12-27.1")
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
      "Anthropic anthropic-ai unknown retired",
      "Anthropic Claude-Web unknown retired",
      "Google Googlebot search current",
      "Google Google-Extended control current",
      "Google Google-Agent user-triggered current",
      "Google Google-GeminiNotebook user-triggered current",
      "Google GoogleAgent-URLContext user-triggered current",
      "Microsoft bingbot search current",
      "Perplexity PerplexityBot search current",
      "Perplexity Perplexity-User user-triggered current",
      "Meta meta-externalagent training current",
      "Meta meta-webindexer search current",
      "Meta meta-externalfetcher user-triggered current",
      "Apple Applebot search|training current",
      "Apple Applebot-Extended control current",
      "Amazon Amazonbot training current",
      "Amazon Amzn-SearchBot search current",
      "Amazon Amzn-User user-triggered current",
      "ByteDance Bytespider search current",
      "Mistral AI MistralAI-Training training current",
      "Mistral AI MistralAI-Index search current",
      "Mistral AI MistralAI-User user-triggered current",
      "Cohere cohere-ai unknown unconfirmed",
      "Cohere cohere-training-data-crawler training unconfirmed",
      "Cohere Coherebot training unconfirmed",
      "Exa ExaSearchBot search current",
      "Exa ExaUser user-triggered current",
      "DuckDuckGo DuckAssistBot user-triggered current",
      "You.com YouBot search current",
      "Parallel Web Systems ShapBot search current",
      "Parallel Web Systems Shap-User user-triggered current",
      "Common Crawl CCBot training current"
    )
  )
})

test_that("only pages that show no date carry the day they were saved", {
  rows <- ai_vendor_tokens()
  undated <- c(
    "GoogleAgent-URLContext", "PerplexityBot", "Perplexity-User",
    "meta-externalagent", "meta-webindexer", "meta-externalfetcher",
    "Bytespider", "MistralAI-Training", "MistralAI-Index", "MistralAI-User",
    "cohere-ai", "cohere-training-data-crawler", "Coherebot", "DuckAssistBot",
    "YouBot", "ShapBot", "Shap-User"
  )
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
  told <- grepl(paste0("may not apply|ignores? robots.txt|bypass robots.txt|",
                       "may not follow all robots.txt|not to be managed"),
                rows$note)
  # The pages on Claude-User, MistralAI-User and DuckAssistBot say that they
  # follow robots.txt. Those on Claude-Agent and GoogleAgent-URLContext name no
  # robots.txt token.
  expect_identical(rows$token[asked & !told],
                   c("Claude-User", "Claude-Agent", "GoogleAgent-URLContext",
                     "MistralAI-User", "DuckAssistBot"))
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
  read <- rows$vendor != "Meta"
  expect_identical(unique(listed$purpose[at][!read]), "unknown")
  expect_identical(listed$purpose[at][read], rows$role[read])
})

test_that("every name selects one set of groups, else `*`, under Google", {
  # ai_crawlers_groups() reads the groups that way. A name on Google's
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
  for (status in c("retired", "unconfirmed")) {
    rows <- ai_vendor_token_read(registry_file(status = status))
    expect_identical(rows$status, status)
  }
  rows <- ai_vendor_token_read(registry_file(role = "unknown"))
  expect_identical(rows$role, "unknown")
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
  for (role in c("", "seo", "training|training", "training|", "Training",
                 "training|unknown")) {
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
