# The sourced crawler token list and its loader (R/crawler_token_list.R).

fold_token <- function(x) gsub("[-_. ]", "", ascii_lower(x))

# A list file holding one good row, changed by `...`, and `again` after it.
token_file <- function(..., again = NULL) {
  row <- data.frame(
    token = "ExampleBot", operator = "Example", status = "current",
    role = "target", source = "https://example.com/bot", read = "2026-01-31",
    note = "", purpose = "unknown", stringsAsFactors = FALSE
  )
  changed <- list(...)
  row[names(changed)] <- changed
  if (!is.null(again)) {
    row <- rbind(row, row)
    row$token[[2L]] <- again
  }
  file <- tempfile(fileext = ".csv")
  utils::write.csv(row, file, row.names = FALSE)
  file
}

test_that("the shipped list loads with every column filled", {
  rows <- crawler_token_list()
  expect_named(rows, crawler_token_columns())
  expect_gt(nrow(rows), 150L)
  expect_false(anyNA(rows))
  expect_setequal(rows$status, c("current", "retired", "unconfirmed"))
  expect_setequal(rows$role, c("target", "silent"))
  retired <- rows$token[rows$status == "retired"]
  expect_true(all(c("Claude-Web", "anthropic-ai", "msnbot") %in% retired))
})

test_that("the list holds every crawler token the package already knows", {
  known <- c(
    validation_google_tokens(), ai_reader_tokens()$token,
    bing_supported_profiles_v1()$accepted_token,
    yandex_supported_profiles_v1()$accepted_token,
    vapply(agent_preset_ids_v1(), agent_preset_measured_token_v1,
           character(1L))
  )
  listed <- crawler_token_list()$token
  expect_identical(setdiff(known, listed), character(0))
})

test_that("no two targets are the same once separators are dropped", {
  rows <- crawler_token_list()
  folded <- fold_token(rows$token[rows$role == "target"])
  expect_identical(folded[duplicated(folded)], character(0))
})

test_that("only silent names are one edit from another crawler's token", {
  rows <- crawler_token_list()
  targets <- rows$token[rows$role == "target"]
  near <- vapply(rows$token, function(name) {
    others <- targets[fold_token(targets) != fold_token(name)]
    !is.null(validation_near_miss(name, others, fold_separators = TRUE,
                                  first_char = TRUE))
  }, logical(1L))
  expect_setequal(
    rows$token[near],
    c("antibot", "Echobot Bot", "Grobbot", "msrbot", "Roverbot",
      "SemrushBot-SA", "SlickBot")
  )
  expect_identical(unique(rows$role[near]), "silent")
})

test_that("misspellings resolve to the crawler they resemble", {
  rows <- crawler_token_list()
  targets <- rows$token[rows$role == "target"]
  nearest <- function(value) {
    validation_near_miss(value, targets, fold_separators = TRUE,
                         first_char = TRUE)
  }
  expect_identical(nearest("Googlebot-Imag"), "Googlebot-Image")
  expect_identical(nearest("Bingbto"), "bingbot")
  expect_identical(nearest("GTBot"), "GPTBot")
  expect_identical(nearest("claudeweb"), "Claude-Web")
  expect_identical(nearest("google_inspectiontool"), "Google-InspectionTool")
  expect_null(nearest("UnrelatedReader"))
})

test_that("a list file with a bad row is refused", {
  expect_identical(crawler_token_read(token_file())$token, "ExampleBot")
  refused <- function(message, ...) {
    expect_error(crawler_token_read(token_file(...)), message, fixed = TRUE)
  }
  refused("\"EXAMPLEbot\" is listed twice", again = "EXAMPLEbot")
  refused("\"ExampleBot\" has no operator", operator = "")
  refused("\"ExampleBot\" has no https source", source = "")
  refused("\"ExampleBot\" has no https source", source = "http://example.com")
  refused("\"ExampleBot\" has no read date", read = "")
  refused("\"ExampleBot\" has no read date", read = "2026-02-30")
  refused("has a status other than current, retired, unconfirmed",
          status = "old")
  refused("has a role other than target or silent", role = "other")
  refused("\"Example Bot\" is not a crawler token", token = "Example Bot")
  refused("must have the columns token, operator", extra = "x")
  spaced <- token_file(token = "Example Bot", role = "silent")
  expect_identical(crawler_token_read(spaced)$token, "Example Bot")
  apart <- token_file(again = "Example-Bot")
  expect_identical(nrow(crawler_token_read(apart)), 2L)
})

test_that("a caller's tokens are added after the shipped ones", {
  shipped <- crawler_token_list()
  rows <- crawler_token_list(data.frame(
    token = factor(c("ExampleBot", "Example Reader")),
    role = c(NA, "silent")
  ))
  expect_identical(rows[seq_len(nrow(shipped)), ], shipped)
  added <- rows[-seq_len(nrow(shipped)), ]
  expect_identical(added$token, c("ExampleBot", "Example Reader"))
  expect_identical(added$role, c("target", "silent"))
  expect_identical(added$status, c("current", "current"))
  expect_identical(added$source, c(NA_character_, NA_character_))
  expect_identical(crawler_token_list(data.frame(token = character())),
                   shipped)
})

test_that("a caller's bad token is refused by name", {
  refused <- function(extra, message) {
    expect_error(crawler_token_list(extra), message, fixed = TRUE)
  }
  refused("ExampleBot", "must be a data frame with a `token` column")
  refused(data.frame(name = "ExampleBot"), "with a `token` column")
  refused(data.frame(token = "ExampleBot", url = "x"), "only have the columns")
  twice <- stats::setNames(data.frame("ExampleBot", "OtherBot"),
                           c("token", "token"))
  refused(twice, "each once")
  refused(data.frame(token = "gptbot"), "\"gptbot\" is already on the list")
  refused(data.frame(token = c("ExampleBot", "examplebot")),
          "\"examplebot\" is listed twice")
  refused(data.frame(token = "ExampleBot", read = "yesterday"),
          "read date that is not YYYY-MM-DD")
  expect_no_warning(
    refused(data.frame(token = "ExampleBot", read = "2026-01-3\xe4"),
            "\"ExampleBot\" has a read date that is not YYYY-MM-DD")
  )
  bad <- c("", NA, "*", "--", "Example Bot", "ExampleBot/1.0", "ExampleBot\n",
           "ExämpleBot", "Ex\xe4mpleBot")
  for (token in bad) {
    refused(data.frame(token = token), "is not a crawler token")
  }
})
