# batch.R BODIES CASES N: one call for many rows against one call for each row, for every reader; the evaluator against
# robots_compare_documents(). All columns must be identical. Prints each kind of difference.
suppressPackageStartupMessages(library(robotstxtr))
args <- commandArgs(TRUE)
read <- function(f, cols) read.delim(f, header = FALSE, quote = "", colClasses = "character", col.names = cols, na.strings = character(), comment.char = "")
bodies <- read(args[[1]], c("id", "body")); cases <- read(args[[2]], c("id", "body", "url", "token"))
n <- as.integer(args[[3]])
text <- function(u) { s <- rawToChar(base64enc::base64decode(u)); if (validUTF8(s)) Encoding(s) <- "UTF-8"; s }
odd_urls <- c("https://example.com/a?b#c", "https://example.com", "https://u:p@example.com/a", "/a/b", "example.com/a", "", NA,
              "https://example.com/a/../b", "https://example.com/é", "HTTPS://EXAMPLE.com:443/a//b", "https://example.com/robots.txt")
tokens <- c("FooBot", "foobot", "BarBot", "Googlebot", "Googlebot-Image", "AdsBot-Google", "bingbot", "adidxbot", "YandexBot", "Yandex",
            "ChatGPT-User", "Claude-User", "GoogleAgent-URLContext", "Foo Bot", "FooBot/1", NA)
readers <- c("google", "bing", "yandex", "rfc9309", "chatgpt", "claude", "gemini")
# BREAK=batch, order, mixed, documents or changes damages one answer, to see that the difference is reported.
broken <- Sys.getenv("BREAK"); dent <- function(what, x, column) { if (broken == what) x[[column]][[1]] <- "broken"; x }
key <- function(x, i) { x <- x[i, setdiff(names(x), "input_id"), drop = FALSE]; rownames(x) <- NULL; x }
one <- function(b) {
  set.seed(b)
  body <- base64enc::base64decode(bodies$body[[b]])
  mine <- cases[cases$body == bodies$id[[b]], ]
  # Names of the group tokens are also used as Google, Bing, Yandex and AI tokens.
  if (b %% 2 == 0 && !any(body == 0)) body <- charToRaw(gsub("FooBot", sample(tokens[4:13], 1), rawToChar(body), fixed = TRUE, useBytes = TRUE))
  urls <- c(vapply(mine$url, text, "", USE.NAMES = FALSE), sample(odd_urls, 4))
  token <- sample(tokens, length(urls), TRUE)
  out <- character(); changes <- 0
  quiet <- function(e) suppressWarnings(e)
  for (rd in readers) {
    how <- if (rd %in% c("chatgpt", "claude", "gemini")) NULL else sample(c("rfc3986", "whatwg", "none"), 1)
    ask <- function(u, t) quiet(if (is.null(how)) robots_evaluate_text_v1(body, u, t, reader = rd) else robots_evaluate_text_v1(body, u, t, reader = rd, url_normalization = how))$results
    all <- dent("batch", ask(urls, token), "group_token")
    again <- dent("order", ask(rev(urls), rev(token)), "reason")
    if (!identical(key(all, seq_along(urls)), key(again, rev(seq_along(urls))))) out <- c(out, paste(b, rd, "reversed order"))
    for (i in seq_along(urls)) {
      a <- key(all, i); o <- key(ask(urls[[i]], token[[i]]), 1)
      if (!identical(a, o)) out <- c(out, paste(b, rd, how, i, encodeString(urls[[i]]), token[[i]], paste(names(a)[!mapply(identical, a, o)], collapse = ",")))
    }
  }
  # Another ruleset and matcher in each row of one call.
  rs <- sample(c("google", "bing", "yandex", "rfc9309", "assumed_rfc9309"), length(urls), TRUE)
  mb <- sample(c("google", "bing", "yandex", "rfc9309"), length(urls), TRUE)
  all <- dent("mixed", quiet(robots_evaluate_text_v1(body, urls, token, rs, mb))$results, "policy_status")
  for (i in seq_along(urls)) {
    a <- key(all, i); o <- key(quiet(robots_evaluate_text_v1(body, urls[[i]], token[[i]], rs[[i]], mb[[i]]))$results, 1)
    if (!identical(a, o)) out <- c(out, paste(b, "mixed", rs[[i]], mb[[i]], i, encodeString(urls[[i]]), token[[i]], paste(names(a)[!mapply(identical, a, o)], collapse = ",")))
  }
  # Two documents, compared by the package and by hand.
  other <- base64enc::base64decode(bodies$body[[b %% nrow(bodies) + 1]])
  good <- unique(urls[seq_len(nrow(mine))]); tk <- c("FooBot", "bingbot")
  docs <- data.frame(document_id = c("x", "y"), order = 1:2); docs$body <- list(body, other)
  cmp <- quiet(robots_compare_documents(docs, tk, readers, urls = good, derive_probes = FALSE))
  cmp$cells <- dent("documents", cmp$cells, "url_decision")
  if (broken == "changes") cmp$decision_changes <- cmp$decision_changes[0, ]
  given <- merge(cmp$document_cells, cmp$cells)
  for (rd in readers) for (t in tk) {
    e <- lapply(list(x = body, y = other), function(z) quiet(robots_evaluate_text_v1(z, good, t, reader = rd))$results)
    for (d in names(e)) {
      g <- given[given$document_id == d & given$reader == rd & given$token == t, ]
      g <- g[match(good, g$url), ]
      for (col in c("url_decision", "matched_line", "reason")) if (!identical(as.character(g[[col]]), as.character(e[[d]][[col]]))) out <- c(out, paste(b, "documents", rd, t, d, col))
    }
    probe <- cmp$probes$probe_id[match(good, cmp$probes$url)]
    ch <- cmp$decision_changes; ch <- ch[ch$from_reader == rd & ch$to_reader == rd & ch$token == t, ]
    said <- ch$probe_id[vapply(ch$change, function(k) "decision" %in% k, NA)]
    want <- probe[!mapply(identical, e$x$url_decision, e$y$url_decision)]
    changes <- changes + length(want)
    if (!setequal(said, want)) out <- c(out, paste(b, "documents", rd, t, "decision changes", length(said), "said,", length(want), "found"))
  }
  list(rows = length(urls) * (length(readers) + 1), changes = changes, out = out)
}
got <- parallel::mclapply(seq_len(min(n, nrow(bodies))), function(b) tryCatch(one(b), error = function(e) list(rows = 0, changes = 0, out = paste(b, "ERROR", conditionMessage(e)))), mc.cores = 4)
if (!all(vapply(got, is.list, NA))) stop("a worker died")
out <- unlist(lapply(got, `[[`, "out"))
cat(sum(vapply(got, `[[`, 0, "rows")), "rows,", sum(vapply(got, `[[`, 0, "changes")), "changed decisions between two documents,", length(got), "files,", length(out), "differences\n")
kind <- sub("^\\d+ (\\S+).*?(\\S+)$", "\\1 \\2", out, perl = TRUE)
print(sort(table(kind), decreasing = TRUE))
writeLines(head(out[!duplicated(kind)], 40)); writeLines(head(out, 40))
