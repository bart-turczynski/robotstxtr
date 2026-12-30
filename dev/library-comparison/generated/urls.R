# urls.R URLS OUT: origin key and the URL each reading gives the matcher, hex, then the flag and what a one-URL call answers.
suppressPackageStartupMessages(library(robotstxtr))
args <- commandArgs(TRUE)
x <- read.delim(args[[1]], header = FALSE, quote = "", colClasses = "character", col.names = c("id", "url"))
library(parallel); url <- vapply(x$url, function(u) { s <- rawToChar(base64enc::base64decode(u)); Encoding(s) <- "UTF-8"; s }, "", USE.NAMES = FALSE)
hex <- function(x) vapply(x, function(v) if (is.na(v)) "NA" else paste0("x", paste(as.character(charToRaw(enc2utf8(v))), collapse = "")), "", USE.NAMES = FALSE)
body <- "User-agent: *\nDisallow: /a\nDisallow: /*%2F\nAllow: /a/b\nDisallow: /*?*b\nDisallow: /*..\n"
ask <- function(url, how) robots_evaluate_text_v1(body, url, "FooBot", "google", "google", url_normalization = how)$results
batch <- lapply(c(rfc3986 = "rfc3986", whatwg = "whatwg", none = "none"), function(how) ask(url, how))
cols <- setdiff(names(batch[[1]]), c("input_id"))
single <- function(b, how) {
  at <- seq(1, length(url), length.out = min(length(url), 3000)) |> as.integer() |> unique()
  same <- unlist(parallel::mclapply(at, function(i) {
    one <- ask(url[[i]], how); a <- b[i, cols]; o <- one[cols]
    rownames(a) <- rownames(o) <- NULL
    isTRUE(all.equal(a, o))
  }, mc.cores = 4))
  message(how, ": ", sum(!same), " of ", length(at), " single calls differ from the batch")
  for (i in head(at[!same], 5)) message("  ", encodeString(url[[i]]))
}
for (how in names(batch)) single(batch[[how]], how)
key <- robots_origin_key(url)
key1 <- unlist(parallel::mclapply(seq_len(min(3000, length(url))), function(i) robots_origin_key(url[[i]]), mc.cores = 4))
message("origin key: ", sum(!mapply(identical, key[seq_along(key1)], key1, USE.NAMES = FALSE)), " single calls differ from the batch")
b <- batch
writeLines(paste(x$id, hex(key), hex(b$rfc3986$matcher_url), hex(b$whatwg$matcher_url), b$rfc3986$url_decision, b$whatwg$url_decision, b$rfc3986$preprocessing_disagreement, b$rfc3986$error_class, b$whatwg$error_class, sep = "\t"), args[[2]])
print(names(b$rfc3986))
