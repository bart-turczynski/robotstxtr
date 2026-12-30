# r.R robotstxt|spiderbar BODIES CASES OUT
args <- commandArgs(TRUE)
lib <- args[[1]]
read <- function(f, cols) read.delim(f, header = FALSE, quote = "", colClasses = "character", col.names = cols, na.strings = character(), comment.char = "")
bodies <- read(args[[2]], c("id", "body"))
cases <- read(args[[3]], c("id", "body", "url", "token"))
bytes <- function(x) base64enc::base64decode(x)
text <- function(raw) { t <- rawToChar(raw[raw != as.raw(0)]); Encoding(t) <- "UTF-8"; t }
answers <- character(nrow(cases))
for (rows in split(seq_len(nrow(cases)), factor(cases$body, unique(cases$body)))) {
  body <- text(bytes(bodies$body[[match(cases$body[[rows[[1]]]], bodies$id)]]))
  parsed <- tryCatch(suppressMessages(suppressWarnings(
    if (lib == "robotstxt") robotstxt::robotstxt(domain = "example.com", text = body) else spiderbar::robxp(body)
  )), error = function(e) NULL)
  for (i in rows) {
    answers[[i]] <- if (is.null(parsed)) "E:parse" else tryCatch({
      path <- sub("#.*$", "", sub("^[a-zA-Z][a-zA-Z0-9+.-]*://[^/?#]*", "", text(bytes(cases$url[[i]])), useBytes = TRUE), useBytes = TRUE)
      if (!nzchar(path)) path <- "/"
      got <- suppressMessages(suppressWarnings(
        if (lib == "robotstxt") parsed$check(paths = path, bot = cases$token[[i]]) else spiderbar::can_fetch(parsed, path, cases$token[[i]])
      ))
      if (identical(unname(got), TRUE)) "1" else if (identical(unname(got), FALSE)) "0" else "E:value"
    }, error = function(e) "E:error")
  }
}
writeLines(paste(cases$id, answers, sep = "\t"), args[[4]])
