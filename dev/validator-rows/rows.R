# rows.R SEED N LIBRARY: does the validator say anything that robots_evaluate_text_v1() contradicts?
#
# Writes N random robots.txt files (files.R), validates each with the robotstxtr installed in LIBRARY, and puts every
# statement of its rows (says.R) to robots_evaluate_text_v1(), once for each crawler the row speaks of, on the matcher
# that speaks for that crawler:
# - Yandex's crawlers on Yandex's, Bingbot and AdIdxBot on Bing's, any other name on Google's;
# - `*`: a crawler no group names on Google's and Yandex's matcher, and YandexBot and Bingbot where no group names them.
# A row says which crawlers it does not hold for ("but not for ..."): each of those must contradict it, and one it does
# not leave out must not. Prints each kind of statement with how often it was checked, and each contradiction ("BAD")
# with its file. Rows that should be there and are not print as "BAD missing". Exit status 1 with any BAD.
#
# Environment: NEWR=<folder of R code>: the validator is that code over the installed build. ONLY=<regex>: only the kinds
# of statement that match. SHOW=<n>: how many of each BAD kind to print (3).
here <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1]))
a <- commandArgs(TRUE)
suppressMessages(library(robotstxtr, lib.loc = a[3]))
seed <- as.integer(a[1]); n <- as.integer(a[2]); set.seed(seed)
if (nzchar(Sys.getenv("NEWR"))) { over <- new.env(parent = asNamespace("robotstxtr"))
  for (f in list.files(Sys.getenv("NEWR"), "[.]R$", full.names = TRUE)) if (basename(f) != "cpp11.R") sys.source(f, over)
  robots_validate_full <- over$robots_validate_full }
source(file.path(here, "files.R")); source(file.path(here, "says.R"))
only_kinds <- Sys.getenv("ONLY"); show <- as.integer(Sys.getenv("SHOW", "3"))
count <- new.env()
tick <- function(what, bad, who = "", message = "", more = "") {
  if (nzchar(only_kinds) && !grepl(only_kinds, what)) return(invisible())
  key <- paste(if (bad) "BAD" else "ok ", what)
  count[[key]] <- (if (is.null(count[[key]])) 0 else count[[key]]) + 1
  if (bad && count[[key]] <= show) cat("\n#### BAD ", what, " | ", who, " | ", more, "\n", paste0(seq_along(x), " ", x, "\n"), "-- ", message, "\n", sep = "")
}
for (i in seq_len(n)) {
  x <- write_file(); file <- read_file(x)
  d <- as.data.frame(robots_validate_full(bytes_of(x))$diagnostics)
  said <- settle(function() c(
    unlist(lapply(seq_len(nrow(d)), function(r) statements(file, d$code[r], d$line[r], d$message[r])), recursive = FALSE),
    missing_rows(file, d)))
  for (s in said) tick(s$what, !s$ok, s$who, s$message, s$more)
}
out <- unlist(as.list(count)); out <- out[order(names(out))]
write.table(data.frame(n = out, what = names(out)), quote = FALSE, row.names = FALSE, col.names = FALSE)
bad <- startsWith(names(out), "BAD")
cat("TOTAL", sum(out), "compared,", sum(out[bad]), "differ\n")
quit(status = any(bad))
