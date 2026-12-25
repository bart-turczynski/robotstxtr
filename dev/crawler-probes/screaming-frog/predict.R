# Predictions for cases.py from robotstxtr's four matchers (robotstxtr#37). From the repository's root:
#   Rscript dev/crawler-probes/screaming-frog/predict.R COMMONS.tsv
# It adds the crawler-commons answers from Predict.java and writes expected.tsv beside the table.
# Google and RFC 9309 are asked with the crawler's own token. The Bing and Yandex matchers accept only
# their own, so for them the rule files are written for bingbot and YandexBot. A token cannot hold a
# space, so for Screaming Frog's name Google and RFC 9309 are asked for "Screaming".
commons <- utils::read.delim(commandArgs(TRUE)[[1]],
  header = FALSE, col.names = c("crawler", "case", "target", "reader", "decision", "line")
)
if (!requireNamespace("robotstxtr", quietly = TRUE) || nzchar(Sys.getenv("LOAD_ALL"))) {
  pkgload::load_all(quiet = TRUE)
}
here <- "dev/crawler-probes/screaming-frog"
cases <- function(agent) {
  json <- system2("python3", c(file.path(here, "cases.py"), "json", agent), stdout = TRUE)
  jsonlite::fromJSON(paste(json, collapse = ""), simplifyVector = FALSE)
}
readers <- list(
  google = c("google", "google"), rfc9309 = c("rfc9309", "rfc9309"),
  bing = c("google", "bing"), yandex = c("google", "yandex")
)
ask <- function(case, reader, crawler) {
  url <- sprintf("http://127.0.0.1:%d%s", case$port, unlist(case$targets))
  res <- tryCatch(
    unclass(robotstxtr::robots_evaluate_text_v1(
      case$robots, url, sub(" .*", "", case$token), readers[[reader]][1], readers[[reader]][2]
    ))$results,
    error = function(e) {
      message(case$id, " ", reader, ": ", conditionMessage(e))
      list(url_decision = rep("error", length(url)), matched_line = rep(NA, length(url)))
    }
  )
  data.frame(
    crawler = crawler, case = case$id, target = unlist(case$targets), reader = reader,
    decision = res$url_decision, line = res$matched_line
  )
}
rows <- list()
for (crawler in c("frog", "googlebot")) {
  for (reader in names(readers)) {
    agent <- switch(reader, bing = "bingbot", yandex = "yandexbot", crawler)
    use <- Filter(function(x) x$set == "rules" || x$id %in% c("f200", "f-big"), cases(agent))
    rows <- c(rows, lapply(use, ask, reader = reader, crawler = crawler))
  }
}
long <- rbind(do.call(rbind, rows), commons)
long$key <- paste(long$crawler, long$case, long$target, sep = "\t")
wide <- unique(long[c("key", "crawler", "case", "target")])
for (reader in unique(long$reader)) {
  one <- long[long$reader == reader, ]
  at <- match(wide$key, one$key)
  wide[[gsub("-", "_", reader)]] <- one$decision[at]
  if (reader == "google") wide$google_line <- one$line[at]
}
wide$key <- NULL
write.table(wide, file.path(here, "expected.tsv"), sep = "\t", quote = FALSE, row.names = FALSE)
