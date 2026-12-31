# one.R LIBRARY FILE...: the rows of files, or of all files in a folder, and what each statement of theirs comes to, as rows.R
# asks it. `examples` holds files that random ones hit rarely. NEWR as in rows.R. Exit status 1 with any BAD.
here <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1]))
a <- commandArgs(TRUE); newr <- Sys.getenv("NEWR"); suppressMessages(library(robotstxtr, lib.loc = a[1]))
source(file.path(here, "files.R")); source(file.path(here, "says.R")); validate <- robots_validate_full
if (nzchar(newr)) { over <- new.env(parent = asNamespace("robotstxtr"))
  for (f in list.files(newr, "[.]R$", full.names = TRUE)) if (basename(f) != "cpp11.R") sys.source(f, over)
  validate <- over$robots_validate_full }
n <- bad <- 0
tell <- function(s) { n <<- n + 1; bad <<- bad + !s$ok; cat("    ", if (s$ok) "ok " else "BAD", s$what, "|", s$who, "|", s$more, "\n") }
for (f in unlist(lapply(a[-1], function(p) if (dir.exists(p)) list.files(p, full.names = TRUE) else p))) {
  x <- readLines(f, encoding = "UTF-8"); cat("=====", f, "\n"); file <- read_file(x); d <- as.data.frame(validate(bytes_of(x))$diagnostics)
  for (r in seq_len(nrow(d))) { said <- settle(function() statements(file, d$code[r], d$line[r], d$message[r])); if (!length(said)) next
    cat(d$line[r], d$code[r], ":", d$message[r], "\n"); for (s in said) tell(s) }
  for (s in settle(function() missing_rows(file, d))) if (!s$ok) tell(s)
}
cat("TOTAL", n, "compared,", bad, "differ\n"); quit(status = bad > 0)
