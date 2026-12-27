# The registry of documented AI crawler names (#42), from
# inst/extdata/ai-vendor-tokens.csv: which company documents a name, what for,
# and whether the name is still in use. The owner approves its rows. What is
# in, what was left out and why is in design/ai-vendor-tokens.md.
#
# It holds identity only. How a crawler was observed to behave is recorded
# elsewhere (design/ai-reader-validation-rules.md), and nothing here adds a
# token to the engine contract.

# The registry, one row per name, in the file's order:
#   revision  the registry's revision, the same on every row
#   vendor    the company that documents the name
#   token     the name, spelled as the company spells it
#   role      one or more documented uses separated by |, or "unknown" alone
#   status    "current", "retired" (the company says, with a date, that the name
#             is no longer in use) or "unconfirmed" (its page confirms no
#             crawler of that name)
#   note      what the other columns do not say, "" for none
# and for each of the assertions "identity" (the name is the company's),
# "role" and "status":
#   <assertion>_source_url      the company's page, or an article that quotes it
#   <assertion>_source_date     the date of that page
#   <assertion>_date_basis      "stated": the page or entry shows that date;
#                               "saved": it shows none, so the date is the day
#                               the page was saved
#   <assertion>_retrieved_date  the day the page was read
ai_vendor_tokens <- function() {
  ai_vendor_token_read(
    system.file("extdata", "ai-vendor-tokens.csv", package = "robotstxtr",
                mustWork = TRUE)
  )
}

ai_vendor_token_assertions <- function() {
  c("identity", "role", "status")
}

ai_vendor_token_roles <- function() {
  c("training", "search", "user-triggered", "control", "unknown")
}

ai_vendor_token_statuses <- function() {
  c("current", "retired", "unconfirmed")
}

ai_vendor_token_columns <- function() {
  sources <- outer(c("source_url", "source_date", "date_basis",
                     "retrieved_date"),
                   ai_vendor_token_assertions(),
                   function(field, assertion) paste0(assertion, "_", field))
  c("revision", "vendor", "token", "role", "status", as.vector(sources),
    "note")
}

# Reads and checks a registry file. The first bad row stops the load, named by
# its token.
ai_vendor_token_read <- function(file) {
  rows <- utils::read.csv(file, colClasses = "character",
                          na.strings = character(), encoding = "UTF-8")
  what <- basename(file)
  if (!identical(names(rows), ai_vendor_token_columns())) {
    stop(what, " must have the columns ",
         toString(ai_vendor_token_columns()), ".", call. = FALSE)
  }
  revision <- unique(rows$revision)
  day <- sub("[.][0-9]+$", "", revision)
  if (length(revision) != 1L || day == revision ||
        !crawler_token_is_date(day)) {
    stop(what, " must carry one revision (YYYY-MM-DD.n) on every row.",
         call. = FALSE)
  }
  ai_vendor_token_check_identity(rows, what)
  for (assertion in ai_vendor_token_assertions()) {
    ai_vendor_token_check_source(rows, assertion, what)
  }
  crawler_token_refuse(
    rows$status == "retired" & rows$status_date_basis != "stated",
    rows$token, what, "is retired without a dated statement"
  )
  for (assertion in ai_vendor_token_assertions()) {
    crawler_token_refuse(
      as.Date(rows[[paste0(assertion, "_retrieved_date")]]) > as.Date(day),
      rows$token, what, paste("has a", assertion, "read after the revision")
    )
  }
  rows
}

ai_vendor_token_check_identity <- function(rows, what) {
  refuse <- function(bad, why) {
    crawler_token_refuse(bad, rows$token, what, why)
  }
  refuse(!product_token_in_grammar_v1(rows$token),
         "is not a robots.txt product token")
  refuse(crawler_token_repeated(rows$token), "is listed twice")
  refuse(!nzchar(trimws(rows$vendor)), "has no vendor")
  known <- vapply(strsplit(rows$role, "|", fixed = TRUE), function(roles) {
    length(roles) > 0L && all(roles %in% ai_vendor_token_roles()) &&
      !anyDuplicated(roles) && (length(roles) == 1L || !"unknown" %in% roles)
  }, logical(1L))
  refuse(!known | endsWith(rows$role, "|"),
         paste0("has an unknown role, expected ",
                toString(ai_vendor_token_roles())))
  refuse(!rows$status %in% ai_vendor_token_statuses(),
         paste("has a status other than", toString(ai_vendor_token_statuses())))
}

# One assertion's source: an https page, the date it carries, where that date
# comes from, and the day the page was read.
ai_vendor_token_check_source <- function(rows, assertion, what) {
  field <- function(name) rows[[paste0(assertion, "_", name)]]
  refuse <- function(bad, why) {
    crawler_token_refuse(bad, rows$token, what,
                         paste0("has no ", assertion, " ", why))
  }
  dated <- field("source_date")
  read <- field("retrieved_date")
  basis <- field("date_basis")
  refuse(!grepl("^https://[[:alnum:]][^[:space:][:cntrl:]]*$",
                field("source_url")), "https source")
  refuse(!crawler_token_is_date(dated), "source date (YYYY-MM-DD)")
  refuse(!crawler_token_is_date(read), "retrieval date (YYYY-MM-DD)")
  refuse(!basis %in% c("stated", "saved"), "date basis (stated or saved)")
  refuse(as.Date(dated) > as.Date(read),
         "source dated on or before the day it was read")
  refuse(basis == "saved" & dated != read,
         "saved date equal to the day it was read")
}
