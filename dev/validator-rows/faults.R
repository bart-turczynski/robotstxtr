# faults.R LIBRARY R_FOLDER [PATTERN]: does the rows script notice a wrong row, or one that is gone?
#
# Puts one mistake at a time into a copy of R_FOLDER, runs rows.R or one.R with that code over the robotstxtr installed in
# LIBRARY, and prints CAUGHT or MISSED. A mistake counts as caught when a statement comes out BAD that is not BAD without
# it. PATTERN picks mistakes by name. Exit status 1 with any MISSED.
here <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1])); a <- commandArgs(TRUE)
own <- "validate-own-readers.R"; main <- "robots_validate.R"; slash <- "validate-slash-claude.R"; checks <- "validation-checks.R"
random <- c("rows.R", "5", "300"); fixed <- "one.R"
faults <- list(
  list("a check gives no rows", checks, 'run_check("rule_end_anchor_query", check_frame(end_anchor_diagnostics(', 'run_check("rule_end_anchor_query", check_frame((function(...) NULL)(', random),
  list("what the crawlers' own readers answer is ignored", own, "own_wrong_ids(asked[which(!confirmed), ", "own_wrong_ids(asked[integer(), ", random),
  list("no reader for Bing's crawlers", own, 'reader[key %in% names(bing_crawler_labels)] <- "bing"', 'reader[key %in% "bingbot/2"] <- "bing"', random),
  list("an empty Disallow counts as a Disallow", own, 'allow <- rules$type == "allow" | rules$empty', 'allow <- rules$type == "allow"', fixed),
  list("one Allow for every crawler", main, 'ifelse(is.na(by$crawlers), "", paste0(" for ", by$crawlers))', '""', fixed),
  list("Claude-User reads every slash rule otherwise", slash, "hit <- which(read$ok)", "hit <- which(!read$ok)", random),
  list("a crawler that follows `*` is said not to", main, '"Mediapartners-Google")', '"Mediapartners-Google", "Googlebot-Image")', random)
)
if (length(a) > 2L) faults <- faults[grepl(a[3], vapply(faults, `[[`, "", 1L))]
code <- file.path(tempfile("rows-"), "R"); dir.create(code, recursive = TRUE); invisible(file.copy(list.files(a[2], full.names = TRUE), code))
bad <- function(how) {
  how <- if (how[1] == "one.R") c(how, a[1], file.path(here, "examples")) else c(how, a[1])
  out <- suppressWarnings(system2("Rscript", shQuote(c(file.path(here, how[1]), how[-1])), stdout = TRUE, stderr = TRUE, env = paste0("NEWR=", shQuote(code))))
  end <- grep("^TOTAL ", out, value = TRUE); if (!length(end)) stop(paste(utils::tail(out, 5), collapse = "\n"))
  as.integer(sub("^.*compared, ([0-9]+) differ$", "\\1", end[length(end)]))
}
before <- list(random = bad(random), fixed = bad(fixed)); missed <- 0
for (f in faults) {
  at <- file.path(code, f[[2]]); text <- readLines(at, encoding = "UTF-8"); hit <- grep(f[[3]], text, fixed = TRUE)
  if (length(hit) != 1L) stop(f[[1]], ": the text to change is on ", length(hit), " lines")
  put <- text; put[hit] <- sub(f[[3]], f[[4]], put[hit], fixed = TRUE); writeLines(put, at, useBytes = TRUE)
  n <- bad(f[[5]]) - if (f[[5]][1] == "one.R") before$fixed else before$random
  writeLines(text, at, useBytes = TRUE); missed <- missed + (n <= 0); cat(if (n > 0) "CAUGHT" else "MISSED", f[[1]], n, "\n")
}
quit(status = missed > 0)
