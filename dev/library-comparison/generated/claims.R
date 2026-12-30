# claims.R BODIES OUT_DIR: what the validator says about each body, one row per finding, and the report on AI crawlers.
suppressPackageStartupMessages(library(robotstxtr))
args <- commandArgs(TRUE)
bodies <- read.delim(args[[1]], header = FALSE, quote = "", colClasses = "character", col.names = c("id", "body"))
flat <- function(x) gsub("[\t\r\n]", " ", ifelse(is.na(x), "NA", iconv(x, "UTF-8", "ASCII", sub = "byte")))
one <- function(b) {
  body <- base64enc::base64decode(bodies$body[[b]])
  d <- robots_validate_text(body, per_line = TRUE)$diagnostics
  a <- suppressWarnings(robots_ai_crawlers_v1(body, c("/a", "/b/", "/a/b?a=b")))$coverage
  list(if (nrow(d)) paste(bodies$id[[b]], d$line, d$code, d$severity, flat(d$message), sep = "\t"),
       paste(bodies$id[[b]], a$token, a$path, a$url_decision, a$matched_line, a$named, flat(a$named_lines), a$rules_from, flat(a$group_lines), sep = "\t"))
}
got <- parallel::mclapply(seq_len(nrow(bodies)), one, mc.cores = as.integer(Sys.getenv("CORES", "4")))
bad <- !vapply(got, is.list, NA)
if (any(bad)) { print(got[bad][[1]]); stop("a body failed: ", bodies$id[bad][[1]], ", ", sum(bad), " in all") }
writeLines(unlist(lapply(got, `[[`, 1)), file.path(args[[2]], "claims.tsv"))
writeLines(unlist(lapply(got, `[[`, 2)), file.path(args[[2]], "ai.tsv"))
