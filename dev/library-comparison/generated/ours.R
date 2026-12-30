# ours.R BODIES CASES OUT_DIR: robotstxtr's answers, one row per case, and Google's lines as the package lists them.
suppressPackageStartupMessages(library(robotstxtr))
args <- commandArgs(TRUE)
out <- args[[3]]
read <- function(f, cols) read.delim(f, header = FALSE, quote = "", colClasses = "character", col.names = cols, na.strings = character(), comment.char = "")
bodies <- read(args[[1]], c("id", "body"))
cases <- read(args[[2]], c("id", "body", "url", "token"))
raw_of <- function(x) base64enc::base64decode(x)
hex <- function(x) vapply(x, function(v) paste(as.character(if (is.raw(v)) v else charToRaw(v)), collapse = ""), "", USE.NAMES = FALSE)
urls <- vapply(cases$url, function(u) { s <- rawToChar(raw_of(u)); if (validUTF8(s)) Encoding(s) <- "UTF-8"; s }, "", USE.NAMES = FALSE)
show <- function(x) ifelse(is.na(x), "NA", as.character(x))
answer <- function(d) c(allow = "1", disallow = "0")[d]
by_body <- split(seq_len(nrow(cases)), factor(cases$body, bodies$id))
inventory <- asNamespace("robotstxtr")$parse_inventory_google_v1
one <- function(b) {
  body <- raw_of(bodies$body[[b]])
  rows <- by_body[[b]]
  text <- NULL
  v1 <- function(engine) {
    x <- robots_evaluate_text_v1(body, urls[rows], cases$token[rows], engine, engine, url_normalization = "none")$results
    stopifnot(nrow(x) == length(rows), identical(x$url, urls[rows]))
    x
  }
  g <- v1("google"); f <- v1("rfc9309")
  if (!any(body == as.raw(0))) {
    s <- rawToChar(body); Encoding(s) <- "bytes"
    t <- allowed_by_robots_text(s, urls[rows], cases$token[rows])$results
    text <- list(ifelse(is.na(t$allowed), "NA", ifelse(t$allowed, "1", "0")), show(t$matched_line))
  }
  cell <- function(x) { a <- answer(x$url_decision); a[is.na(a)] <- paste0("NA:", show(x$error_class)[is.na(a)], ":", show(x$reason)[is.na(a)]); a }
  i <- inventory(body)
  r <- i$rules; o <- i$other_lines
  a <- lapply(seq_along(i$groups$group_id), function(k) i$groups$group_agents[[k]])
  agents <- unlist(a, recursive = FALSE)
  agent_lines <- unlist(lapply(seq_along(a), function(k) setdiff(i$groups$lines[[k]], r$line)))
  list(
    paste(cases$id[rows], cell(g), show(g$matched_line), if (is.null(text)) "-" else text[[1]], if (is.null(text)) "-" else text[[2]],
          cell(f), show(f$matched_line), show(f$rfc9309_basis), show(f$rfc9309_basis_points), sep = "\t"),
    c(if (length(agent_lines)) paste(bodies$id[[b]], agent_lines, "user-agent", "", hex(agents), sep = "\t"),
      if (length(r$line)) paste(bodies$id[[b]], r$line, r$type, "", hex(r$value_matched), sep = "\t"),
      if (length(o$line)) paste(bodies$id[[b]], o$line, o$type, ifelse(o$type == "unknown", hex(o$name_raw), ""), hex(o$value_raw), sep = "\t"),
      paste(bodies$id[[b]], 0, "end", "", "", sep = "\t"))
  )
}
got <- parallel::mclapply(seq_len(nrow(bodies)), one, mc.cores = as.integer(Sys.getenv("CORES", "4")), mc.preschedule = TRUE)
bad <- vapply(got, function(x) !is.list(x), NA)
if (any(bad)) { print(got[bad][[1]]); stop("a body failed: ", bodies$id[bad][[1]], ", ", sum(bad), " in all") }
writeLines(unlist(lapply(got, `[[`, 1)), file.path(out, "ours.tsv"))
writeLines(unlist(lapply(got, `[[`, 2)), file.path(out, "ours-lines.tsv"))
