# parse.R BODIES TESTS: robots_parse_text() against the package's parse inventory, for each generated body and each reader. TESTS is the
# package's tests/testthat folder, whose helper holds the comparison.
suppressPackageStartupMessages(library(robotstxtr))
args <- commandArgs(TRUE)
source(file.path(args[[2]], "helper-parse-text.R"))
inventory <- asNamespace("robotstxtr")$parse_inventory_v1
bodies <- read.delim(args[[1]], header = FALSE, quote = "", colClasses = "character", col.names = c("id", "body"), na.strings = character(), comment.char = "")
stopifnot(nrow(bodies) > 0L, !anyDuplicated(bodies$id))
rows <- expand.grid(body = seq_len(nrow(bodies)), reader = c("google", "bing", "yandex"), stringsAsFactors = FALSE)
one <- function(k) toString(parse_text_faults(base64enc::base64decode(bodies$body[[rows$body[[k]]]]), rows$reader[[k]], inventory))
got <- parallel::mclapply(seq_len(nrow(rows)), function(k) tryCatch(one(k), error = function(e) paste("error:", conditionMessage(e))),
                          mc.cores = as.integer(Sys.getenv("CORES", "4")))
stopifnot(all(vapply(got, is.character, NA)))
bad <- which(nzchar(unlist(got)))
for (k in head(bad, 20L)) cat(bodies$id[[rows$body[[k]]]], rows$reader[[k]], got[[k]], "\n", sep = "\t")
cat(nrow(bodies), "files, 3 readers:", length(bad), "that differ\n")
quit(status = as.integer(length(bad) > 0L))
