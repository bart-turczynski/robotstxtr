# differences.R LIBRARY LIST: on how many robots.txt files do the package's matchers and Claude-User's reader answer
# otherwise than Google's matcher (#235)?
#
# And on how many does no row of the validator explain it?
#
# LIST: a text file with the path of one saved robots.txt a line. Prints counts only, so that nothing of a private file or
# its site leaves the machine: keep it that way. For each file it makes paths out of the file's own rules (wildcards
# filled, a longer path, a query, an Allow and a Disallow joined) and asks each reader about them: YandexBot, Bingbot,
# a crawler that follows `*` on the RFC 9309 matcher, and Claude-User. A file with the two deciding rules alone then
# tells a difference in matching from one in parsing. A lower bound: a path that is not made is not seen.
# A row explains a difference when it names the reader and one of the two lines that decide; what Claude-User does with a
# last `/` is said once for the whole file. DROP=<code>: as if the validator had no rows of that code, to see that this
# script notices.
a <- commandArgs(TRUE); suppressMessages(library(robotstxtr, lib.loc = a[1])); ns <- asNamespace("robotstxtr")
url_of <- function(p) { b <- lapply(p, charToRaw); paste0("https://example.com", vapply(b, function(x) { v <- as.integer(x); odd <- v < 33 | v > 126 | v %in% utf8ToInt("\"<>`{}^#")
  o <- rawToChar(x, multiple = TRUE); o[odd] <- sprintf("%%%02X", v[odd]); paste(o, collapse = "") }, "")) }
fill <- function(v, z = "x") gsub("[*]+", z, sub("[$]$", "", v))
paths_of <- function(rules, most = 1500) {
  r <- rules[nzchar(rules$value) & !grepl("[^\t -~\x80-\xff]", rules$value, useBytes = TRUE), ]; r <- utils::head(r[!duplicated(paste(r$type, r$value)), ], 400)
  if (!nrow(r)) return(c("/", "/zq")); p <- fill(r$value); bare <- fill(r$value, ""); two <- character()
  for (k in which(grepl("*", r$value, fixed = TRUE))) { other <- r$type != r$type[k]; rest <- fill(sub("^[^*]*[*]+", "", r$value[k]), "z")
    if (any(other)) two <- c(two, paste0(p[other], "z", rest), paste0(bare[other], rest)); if (length(two) > 3000) break }
  out <- unique(c("/", "/zq", p, bare, paste0(p, "z"), paste0(p, "/z"), paste0(p, "?z=1"), two)); out <- ifelse(startsWith(out, "/"), out, paste0("/", out))
  utils::head(unique(out[!startsWith(out, "//")]), most)
}
answer <- function(reader, body, url, token) { n <- length(url); f <- switch(reader, google = ns$match_google_batch_v1, bing = ns$match_bing_v1, yandex = ns$match_yandex_v1, rfc9309 = ns$match_rfc9309_v1)
  if (reader == "claude") { r <- robots_evaluate_text_v1(body, url, reader = "claude")$results; return(data.frame(d = r$url_decision, l = r$matched_line)) }
  r <- f(rep(list(body), n), url, rep(token, n)); data.frame(d = r$url_decision, l = r$matched_line) }
differ <- function(x, y) which(x$d %in% c("allow", "disallow") & y$d %in% c("allow", "disallow") & x$d != y$d)
reader_names <- c(yandex = "Yandex", bing = "Bing", rfc9309 = "RFC 9309|rfc9309", claude = "Claude-User")
explained <- function(rows, reader, lines) {
  own <- rows[grepl(reader_names[[reader]], rows$message), ]; if (reader == "claude" && any(grepl("strips a trailing '/'", own$message, fixed = TRUE))) return(TRUE)
  lines <- lines[!is.na(lines)]; any(own$line %in% lines) || any(vapply(lines, function(l) any(grepl(paste0("\\b(lines?|and|,) ", l, "\\b"), own$message)), NA))
}
look <- function(body) {
  rows <- robots_validate_text(body, per_line = TRUE)$diagnostics; rows <- rows[rows$code != Sys.getenv("DROP"), ]
  read <- robots_parse_text(body); rules <- read$rules; url <- url_of(paths_of(rules))
  named <- sub("[^a-z_-].*$", "", tolower(unlist(read$groups$group_agents))); as_named <- function(x) if (any(x %in% named)) x[x %in% named][1] else "nobodysbot"
  text <- function(l) { k <- match(l, rules$line); if (is.na(k)) "" else paste0(if (rules$type[k] == "allow") "Allow: " else "Disallow: ", rules$value[k], "\n") }
  one <- function(reader, token, google) { x <- answer("google", body, url, as_named(google)); y <- answer(reader, body, url, token); k <- differ(x, y); if (!length(k)) return("same")
    k <- utils::head(k[!duplicated(paste(x$l[k], y$l[k]))], 20)
    alone <- vapply(k, function(i) { b <- charToRaw(paste0("User-agent: *\n", text(x$l[i]), text(y$l[i]))); length(differ(answer("google", b, url[i], "nobodysbot"), answer(reader, b, url[i], token))) > 0 }, NA)
    known <- vapply(k, function(i) explained(rows, reader, c(x$l[i], y$l[i])), NA)
    paste0(if (any(alone)) "matching" else "parsing", if (!all(known)) ", no row") }
  c(yandex = one("yandex", "YandexBot", c("yandexbot", "yandex")), bing = one("bing", "bingbot", "bingbot"), rfc9309 = one("rfc9309", "nobodysbot", "nobodysbot"), claude = one("claude", "", "claude-user"))
}
files <- readLines(a[2]); out <- lapply(files, function(f) tryCatch(look(readBin(f, "raw", file.size(f))), error = function(e) NULL))
kept <- lengths(out) > 0; cat(sum(kept), "files read,", sum(!kept), "not\n"); if (any(kept)) { m <- do.call(rbind, out[kept]); print(vapply(colnames(m), function(r) vapply(c("same", "matching", "matching, no row", "parsing", "parsing, no row"), function(k) sum(m[, r] == k), 0), numeric(5))) }
