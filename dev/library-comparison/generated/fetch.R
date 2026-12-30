# fetch.R BODIES CASES PORTS: robots_evaluate_url_v1() for many origins in one call against one call for each row, a fetched 200 against
# robots_evaluate_text_v1() on the same bytes, and the policy by status, to be read against RFC 9309 (2.3.1) and Google's page.
suppressPackageStartupMessages(library(robotstxtr))
args <- commandArgs(TRUE)
read <- function(f, cols) read.delim(f, header = FALSE, quote = "", colClasses = "character", col.names = cols, na.strings = character(), comment.char = "")
bodies <- read(args[[1]], c("id", "body")); cases <- read(args[[2]], c("id", "body", "url", "token")); ports <- read(args[[3]], c("port", "kind", "body"))
text <- function(u) { s <- rawToChar(base64enc::base64decode(u)); if (validUTF8(s)) Encoding(s) <- "UTF-8"; s }
set.seed(1)
q <- do.call(rbind, lapply(seq_len(nrow(ports)), function(i) {
  mine <- cases[cases$body == ports$body[[i]], ]
  mine <- mine[validUTF8(vapply(mine$url, function(u) rawToChar(base64enc::base64decode(u)), "")), ]
  mine <- mine[sample(nrow(mine), min(4, nrow(mine))), ]
  data.frame(i = i, url = paste0("http://127.0.0.1:", ports$port[[i]], sub("^https?://[^/]*", "", vapply(mine$url, text, ""))), token = mine$token)
}))
q <- q[sample(nrow(q)), ]
quiet <- suppressWarnings
time_columns <- "fetched|date|expires|age|elapsed|time|input_id|source_id"
same <- function(a, b) { k <- grep(time_columns, names(a), invert = TRUE, value = TRUE); a <- a[k]; b <- b[k]; rownames(a) <- rownames(b) <- NULL; k[!mapply(identical, a, b)] }
bad <- 0
# With a backslash before the query, or a tab, robots_evaluate_url_v1() asks for no file, as its help says.
apart <- grepl("^[^?]*\\\\|\t", q$url)
readers <- if (nzchar(Sys.getenv("BREAK"))) "google" else c("google", "bing", "yandex", "rfc9309", "assumed", "chatgpt", "claude", "gemini")
for (rd in readers) for (limit in c(5L, 12L)) {
  one <- function(u, t) quiet(if (rd == "assumed") robots_evaluate_url_v1(u, t, "assumed_rfc9309", "google", fetch_allow_ranges = "127.0.0.0/8", redirect_limit = limit) else
    robots_evaluate_url_v1(u, t, reader = rd, fetch_allow_ranges = "127.0.0.0/8", redirect_limit = limit))
  all <- one(q$url, q$token)$results
  stopifnot(nrow(all) == nrow(q))
  if (Sys.getenv("BREAK") == "batch") all$policy_reason[] <- "broken"
  if (Sys.getenv("BREAK") == "text") all$matched_line[] <- 99L
  part <- sample(nrow(q), 60)
  for (i in part) {
    d <- same(all[i, ], one(q$url[[i]], q$token[[i]])$results)
    if (length(d)) { bad <- bad + 1; if (bad < 12) cat("DIFF", rd, limit, ports$kind[[q$i[[i]]]], encodeString(q$url[[i]]), d, "\n") }
  }
  good <- which(ports$kind[q$i] == "200" & !apart)
  if (rd != "bing") for (i in good) {
    b <- base64enc::base64decode(bodies$body[bodies$id == ports$body[[q$i[[i]]]]])
    x <- quiet(if (rd == "assumed") robots_evaluate_text_v1(b, q$url[[i]], q$token[[i]], "assumed_rfc9309", "google") else robots_evaluate_text_v1(b, q$url[[i]], q$token[[i]], reader = rd))$results
    for (col in c("url_decision", "matched_line", "matched_rule_value", "reason", "group_token", "rfc9309_basis"))
      if (!identical(all[[col]][[i]], x[[col]][[1]])) { bad <- bad + 1; cat("TEXT", rd, col, encodeString(q$url[[i]]), q$token[[i]], all[[col]][[i]], x[[col]][[1]], "\n") }
  }
  p <- tapply(paste(all$policy_action, all$policy_reason), ports$kind[q$i], function(x) paste(unique(x), collapse = " / "))
  cat("##", rd, "redirect_limit", limit, "\n"); cat(paste0("  ", names(p), ": ", p), sep = "\n")
}
cat(bad, "differences\n")
quit(status = as.integer(bad > 0))
