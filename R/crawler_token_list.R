# The sourced list of crawler tokens (ROBO-zinrdljp), from
# inst/extdata/crawler-tokens.csv. How the list was chosen, and what was left
# out, is in design/crawler-token-list.md.

# The shipped list, with the caller's own tokens added. One row per token:
#   token     as the source spells it
#   operator  who runs the crawler
#   status    "current", "retired" or "unconfirmed" (ai_vendor_tokens())
#   role      "target": a misspelling of it is worth reporting. "silent": a
#             real name that is never itself a misspelling, and that nothing
#             is compared with
#   source    the page or registry revision the row was read from
#   read      the day it was read, YYYY-MM-DD
#   purpose   one or more documented uses separated by |, or unknown
#   note      free text, "" for none
# `extra` is NULL or a data frame with a `token` column and any of the others;
# a column it leaves out, or an NA, takes the default (status "current", role
# "target", the rest NA or ""). Extra rows follow the shipped ones. A
# malformed row is an error, and so is a token listed twice in any ASCII case:
# robots.txt tokens are compared without case (RFC 9309 section 2.2.1). Two
# tokens that differ only in separators are both kept.
crawler_token_list <- function(extra = NULL) {
  file <- system.file("extdata", "crawler-tokens.csv", package = "robotstxtr",
                      mustWork = TRUE)
  rows <- crawler_token_read(file)
  if (!is.null(extra)) {
    rows <- rbind(rows, crawler_token_extra(extra))
    crawler_token_refuse(crawler_token_repeated(rows$token), rows$token,
                         "`extra`", "is already on the list")
  }
  rows
}

crawler_token_columns <- function() {
  c("token", "operator", "status", "role", "source", "read", "note", "purpose")
}

# The rows of a list file. Every row must name its operator, its source and
# the day it was read.
crawler_token_read <- function(file) {
  rows <- utils::read.csv(file, colClasses = "character",
                          na.strings = character(), encoding = "UTF-8")
  what <- basename(file)
  if (!identical(names(rows), crawler_token_columns())) {
    stop(what, " must have the columns ",
         toString(crawler_token_columns()), ".", call. = FALSE)
  }
  crawler_token_check(rows, what)
  crawler_token_refuse(!nzchar(rows$operator), rows$token, what,
                       "has no operator")
  crawler_token_refuse(!grepl("^https://[^ ]+$", rows$source), rows$token,
                       what, "has no https source")
  crawler_token_refuse(!crawler_token_is_date(rows$read), rows$token, what,
                       "has no read date (YYYY-MM-DD)")
  rows
}

crawler_token_extra <- function(extra) {
  if (!is.data.frame(extra) || !"token" %in% names(extra)) {
    stop("`extra` must be a data frame with a `token` column.", call. = FALSE)
  }
  unknown <- setdiff(names(extra), crawler_token_columns())
  if (length(unknown) > 0L || anyDuplicated(names(extra)) > 0L) {
    stop("`extra` may only have the columns ",
         toString(crawler_token_columns()), ", each once.",
         call. = FALSE)
  }
  rows <- lapply(crawler_token_columns(), crawler_token_extra_column,
                 extra = extra)
  names(rows) <- crawler_token_columns()
  rows <- as.data.frame(rows, stringsAsFactors = FALSE)
  crawler_token_check(rows, "`extra`")
  for (column in c("operator", "source")) {
    value <- rows[[column]]
    crawler_token_refuse(!is.na(value) & !nzchar(trimws(value)), rows$token,
                         "`extra`", paste("has a blank", column))
  }
  crawler_token_refuse(!is.na(rows$read) & !crawler_token_is_date(rows$read),
                       rows$token, "`extra`",
                       "has a read date that is not YYYY-MM-DD")
  rows
}

# One column of the list as text, from the caller's table: a column it lacks,
# or a missing cell, takes the column's default.
crawler_token_extra_column <- function(extra, column) {
  default <- c(token = NA, operator = NA, status = "current", role = "target",
               source = NA, read = NA, note = "", purpose = "unknown")
  if (!column %in% names(extra)) {
    return(rep(default[[column]], nrow(extra)))
  }
  field <- extra[[column]]
  if (!is.null(dim(field)) || !crawler_token_is_text(field, column)) {
    stop("`extra` needs one text value per row in ", column, ".",
         call. = FALSE)
  }
  value <- as.character(field)
  value[is.na(value)] <- default[[column]]
  value
}

# Text as a caller's table may hold it: a factor, a column with nothing filled
# in, and dates in the `read` column all count.
crawler_token_is_text <- function(field, column) {
  is.character(field) || is.factor(field) ||
    (is.logical(field) && all(is.na(field))) ||
    (column == "read" && inherits(field, "Date"))
}

# What a shipped row and a caller's row must both satisfy. A token holds ASCII
# letters, digits, `-`, `_` and `.`, with at least one letter. A silent name
# may also hold single spaces, as it only has to equal what publishers write.
crawler_token_check <- function(rows, what) {
  allowed <- c("search", "training", "user-triggered", "control",
               "seo", "news", "archiving", "monitoring", "advertising",
               "unknown")
  purposes <- unique(rows$purpose)
  valid <- vapply(strsplit(purposes, "|", fixed = TRUE), function(parts) {
    length(parts) > 0L && all(parts %in% allowed) && !anyDuplicated(parts) &&
      (length(parts) == 1L || !"unknown" %in% parts)
  }, logical(1L))
  crawler_token_refuse(!rows$purpose %in% purposes[valid] |
                         endsWith(rows$purpose, "|"), rows$token, what,
                       paste0("has an invalid purpose, expected ",
                              toString(allowed)))
  shaped <- crawler_token_shaped(rows$token)
  spaced <- grepl("^(?=.*[A-Za-z])[A-Za-z0-9._-]+( [A-Za-z0-9._-]+)*\\z",
                  rows$token, perl = TRUE, useBytes = TRUE)
  crawler_token_refuse(!rows$status %in% ai_vendor_token_statuses(),
                       rows$token, what,
                       paste("has a status other than",
                             toString(ai_vendor_token_statuses())))
  crawler_token_refuse(!rows$role %in% c("target", "silent"), rows$token,
                       what, "has a role other than target or silent")
  crawler_token_refuse(!(shaped | (rows$role == "silent" & spaced)),
                       rows$token, what, "is not a crawler token")
  crawler_token_refuse(crawler_token_repeated(rows$token), rows$token, what,
                       "is listed twice")
}

crawler_token_shaped <- function(token) {
  grepl("^(?=.*[A-Za-z])[A-Za-z0-9._-]+\\z", token, perl = TRUE,
        useBytes = TRUE)
}

crawler_token_repeated <- function(token) {
  duplicated(ascii_lower(token))
}

crawler_token_is_date <- function(x) {
  shaped <- grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", x, useBytes = TRUE)
  shaped & !is.na(as.Date(ifelse(shaped, x, NA), format = "%Y-%m-%d"))
}

# Stops on the first bad row, named by its token with any odd byte escaped.
crawler_token_refuse <- function(bad, token, what, why) {
  if (any(bad)) {
    first <- which(bad)[[1L]]
    stop(what, ": ", encodeString(token[[first]], quote = "\""), " ", why,
         ".", call. = FALSE)
  }
  invisible()
}

# The crawlers whose operator says that they do not follow robots.txt as a
# group naming them, or `*`, would tell. `ignores` is "always", "generally" or
# "may" for one that ignores it, and NA for one that follows another crawler's
# group. `says` is that statement, for a result row's note
# (reader_group_note_v1(), N10 to N12). The operators' own words and
# addresses, read 2026-12-26, are in design/crawler-token-list.md. The names
# of google_unlisted_statements() are not on the shipped list, so no
# misspelling of one is looked for.
crawler_token_statements <- function() {
  constant_once("crawler_token_statements", crawler_token_statements_build)
}

crawler_token_statements_build <- function() {
  row <- function(token, operator, ignores, says = NULL) {
    data.frame(
      token = token, operator = operator, ignores = ignores,
      says = if (is.null(says)) {
        paste(operator, "says", token, if (ignores == "generally") "generally",
              "ignores robots.txt")
      } else {
        says
      },
      stringsAsFactors = FALSE
    )
  }
  unlisted <- google_unlisted_statements()
  out <- rbind(
    row("APIs-Google", "Google", "always"),
    row("Google-Safety", "Google", "always"),
    row("Slackbot", "Slack", "always",
        "Slack says Slackbot does not honor robots.txt"),
    row("FeedFetcher-Google", "Google", "generally"),
    row("Google-Agent", "Google", "generally"),
    row("Google-GeminiNotebook", "Google", "generally"),
    row("Google-Read-Aloud", "Google", "generally"),
    row("Perplexity-User", "Perplexity", "generally"),
    row("Amzn-User", "Amazon", "may",
        "Amazon says Amzn-User may not follow all robots.txt directives"),
    row("ChatGPT-User", "OpenAI", "may",
        "OpenAI says robots.txt rules may not apply to ChatGPT-User"),
    row("Storebot-Google", "Google", "may", paste(
      "Google says Storebot-Google may ignore robots.txt rules, the `*` group",
      "included, when it crawls merchant sites under Google Merchant Center",
      "agreements"
    )),
    row("Applebot", "Apple", NA_character_, paste(
      "Apple says Applebot follows the Googlebot group of a file that names",
      "Googlebot and not Applebot, which this mode does not model"
    )),
    row("AdsBot-Google-Mobile-Apps", "Google", NA_character_, paste(
      "Google says the retired AdsBot-Google-Mobile-Apps obeyed the",
      "AdsBot-Google rules and ignored `*`, which this mode does not model"
    )),
    row("googleweblight", "Google", "always",
        "Google says the retired googleweblight ignored robots.txt"),
    row("DuplexWeb-Google", "Google", "may",
        "Google says the retired DuplexWeb-Google may ignore the `*` group"),
    do.call(rbind, Map(row, unlisted$token, "Google", unlisted$ignores,
                       USE.NAMES = FALSE))
  )
  out$says <- gsub("  ", " ", out$says, fixed = TRUE)
  out
}

# Google's other names for what "ignores robots.txt rules", by its page of
# special-case crawlers, and for the user-triggered fetchers that "generally
# ignore" them (two are former names there). Google Web Preview is left out:
# a name with spaces is no token.
google_unlisted_statements <- function() {
  always <- c(
    "Google-analytics-postbacks", "Google-Calendar-Importer", "GoogleDocs",
    "Google-Edu", "pageburst", "PlayStore-Google"
  )
  generally <- c(
    "AppEngine-Google", "Chrome-Lighthouse", "Google-Apps-Script",
    "Google-Cloud-Tasks", "Google-CWS", "GoogleImageProxy", "Google-Lens",
    "GoogleMessages", "Google-NotebookLM", "Google-Pinpoint",
    "GoogleProducer", "Google-Site-Verification", "google-speakr"
  )
  data.frame(
    token = c(always, generally),
    ignores = rep(c("always", "generally"),
                  c(length(always), length(generally))),
    stringsAsFactors = FALSE
  )
}

# Those that always or generally ignore robots.txt, so a group naming one
# changes little or nothing.
crawler_token_ignoring <- function() {
  said <- crawler_token_statements()
  said$token[said$ignores %in% c("always", "generally")]
}

# The `extra_crawlers` argument of the validators: the names to add to the
# shipped list, NULL for none. A name already on it, or given twice, in any
# ASCII case, is dropped quietly for vectors. Tables must be conflict-free.
validate_extra_crawlers <- function(extra_crawlers) {
  if (is.null(extra_crawlers)) {
    return(NULL)
  }
  refuse <- function(...) {
    robots_abort(paste0("`extra_crawlers` ", ...),
                 "robotstxtr_invalid_extra_crawlers")
  }
  if (is.data.frame(extra_crawlers)) {
    catch_error(crawler_token_list(extra_crawlers),
                function(e) refuse(conditionMessage(e)))
    return(extra_crawlers)
  }
  if (!is.character(extra_crawlers)) {
    refuse("must be a character vector, a crawler data frame or NULL.")
  }
  extra_crawlers <- bare_strings(extra_crawlers)
  bad <- is.na(extra_crawlers) | !crawler_token_shaped(extra_crawlers)
  if (any(bad)) {
    first <- which(bad)[[1L]]
    refuse("holds ", encodeString(extra_crawlers[[first]], quote = "\""),
           " (element ", first, "), which is not a crawler name: use ASCII ",
           "letters, digits, `-`, `_` and `.`, with at least one letter.")
  }
  if (length(extra_crawlers) == 0L) {
    return(NULL)
  }
  listed <- ascii_lower(crawler_token_list()$token)
  extra_crawlers[!ascii_lower(extra_crawlers) %in% listed &
                   !crawler_token_repeated(extra_crawlers)]
}

# The list a file is checked against: the shipped one and the caller's names
# (`extra_crawlers`, as validate_extra_crawlers() returns them).
validation_crawler_list <- function(extra_crawlers = NULL) {
  if (is.data.frame(extra_crawlers)) {
    return(crawler_token_list(extra_crawlers))
  }
  if (length(extra_crawlers) == 0L) {
    return(crawler_token_list())
  }
  crawler_token_list(data.frame(token = extra_crawlers,
                                stringsAsFactors = FALSE))
}
