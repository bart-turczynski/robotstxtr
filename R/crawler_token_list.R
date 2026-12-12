# The sourced list of crawler tokens (ROBO-zinrdljp), from
# inst/extdata/crawler-tokens.csv. How the list was chosen, and what was left
# out, is in design/crawler-token-list.md.

# The shipped list, with the caller's own tokens added. One row per token:
#   token     as the source spells it
#   operator  who runs the crawler
#   status    "current" or "retired"
#   role      "target": a misspelling of it is worth reporting. "silent": a
#             real name that is never itself a misspelling, and that nothing
#             is compared with
#   source    the page or registry revision the row was read from
#   read      the day it was read, YYYY-MM-DD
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
  c("token", "operator", "status", "role", "source", "read", "note")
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
  default <- c(token = NA, operator = NA, status = "current", role = "target",
               source = NA, read = NA, note = "")
  rows <- lapply(crawler_token_columns(), function(column) {
    value <- as.character(extra[[column]])
    if (!column %in% names(extra)) {
      value <- rep(NA_character_, nrow(extra))
    }
    value[is.na(value)] <- default[[column]]
    value
  })
  names(rows) <- crawler_token_columns()
  rows <- as.data.frame(rows, stringsAsFactors = FALSE)
  crawler_token_check(rows, "`extra`")
  crawler_token_refuse(!is.na(rows$read) & !crawler_token_is_date(rows$read),
                       rows$token, "`extra`",
                       "has a read date that is not YYYY-MM-DD")
  rows
}

# What a shipped row and a caller's row must both satisfy. A token holds ASCII
# letters, digits, `-`, `_` and `.`, with at least one letter. A silent name
# may also hold single spaces, as it only has to equal what publishers write.
crawler_token_check <- function(rows, what) {
  shaped <- grepl("^(?=.*[A-Za-z])[A-Za-z0-9._-]+\\z", rows$token,
                  perl = TRUE, useBytes = TRUE)
  spaced <- grepl("^(?=.*[A-Za-z])[A-Za-z0-9._-]+( [A-Za-z0-9._-]+)*\\z",
                  rows$token, perl = TRUE, useBytes = TRUE)
  crawler_token_refuse(!rows$status %in% c("current", "retired"), rows$token,
                       what, "has a status other than current or retired")
  crawler_token_refuse(!rows$role %in% c("target", "silent"), rows$token,
                       what, "has a role other than target or silent")
  crawler_token_refuse(!(shaped | (rows$role == "silent" & spaced)),
                       rows$token, what, "is not a crawler token")
  crawler_token_refuse(crawler_token_repeated(rows$token), rows$token, what,
                       "is listed twice")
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
