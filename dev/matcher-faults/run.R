# Puts one fault at a time into a matcher and looks whether a test notices
# (#213). Dev only: no gate runs it. Run it after a vendor update, or when a
# matcher changes.
#
#   job compare dev/matcher-faults -- \
#     'Rscript run.R "$after" "$after_src" "$OUT" bing'
#
# Arguments: a library with robotstxtr installed, its source tree, a folder for
# the output, and optionally a pattern for the ids of the faults (faults.R) and
# one for the names of the test files, to run only those.
# The tree and the library are copied first, so neither is changed.
#
# A C++ fault is compiled into the copy of the library; an R fault is read into
# the namespace of the process that tests it. For each fault:
#   1. its probes must change an answer, or the fault proves nothing;
#   2. the matcher tests below run, until one fails that passes without it.
#
# faults.tsv has a row per fault. Its `outcome`: `noticed`, `unnoticed`,
# `no change` (no probe changed), `no text` (the old text is not in the file
# once), `no build`, or `hangs` (it ran out of time). Exit status 1 when one
# is anything but `noticed` or `hangs`.

options(warn = 1)
args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 3L) stop("usage: run.R LIBRARY SOURCE OUT [PATTERN]")
library_dir <- normalizePath(args[[1L]])
source_dir <- normalizePath(args[[2L]])
out_dir <- normalizePath(args[[3L]])
pattern <- if (length(args) > 3L) args[[4L]] else ""

here <- dirname(sub("^--file=", "",
                    grep("^--file=", commandArgs(), value = TRUE)))
here <- normalizePath(here)
source(file.path(here, "faults.R"))
faults <- matcher_faults[grepl(pattern, names(matcher_faults))]
if (length(faults) == 0L) stop("no fault matches ", pattern)

# The tests of the matchers, the most telling ones first.
shared_tests <- c("test-matcher-rules.R", "test-spec-compliance.R",
                  "test-rfc9309-lone-percent.R", "test-rfc9309-refused-rule.R",
                  "test-spec-replay.R", "test-adversarial-limits.R",
                  "test-product-token-grammar.R", "test-projection.R")
matcher_tests <- list(
  rfc9309 = c("test-edge-decisions.R", shared_tests, "test-rfc9309-labels.R",
              "test-rfc9309-schemeless-target.R", "test-catch-all-mode.R",
              "test-r-encoding-locale.R", "test-user-agent-cut.R"),
  google = c("test-edge-decisions.R", "test-binding-google.R", shared_tests,
             "test-user-agent-cut.R", "test-reader-token-model.R",
             "test-crawler-near-miss.R"),
  bing = c("test-spec-vendor-corpora.R", "test-binding-bing.R",
           "test-spec-bing-fields.R", shared_tests, "test-bing-growth.R",
           "test-parse-inventory-edges.R"),
  yandex = c("test-spec-vendor-corpora.R", "test-binding-yandex.R",
             shared_tests, "test-parse-inventory-edges.R")
)

work <- tempfile("matcher-faults-")
dir.create(work)
lib <- file.path(work, "lib")
dir.create(lib)
stopifnot(
  file.copy(source_dir, work, recursive = TRUE, copy.date = TRUE),
  file.copy(file.path(library_dir, "robotstxtr"), lib, recursive = TRUE)
)
tree <- file.path(work, basename(source_dir))
matcher_tests <- lapply(matcher_tests, function(files) {
  files <- files[file.exists(file.path(tree, "tests", "testthat", files))]
  if (length(args) > 4L) grep(args[[5L]], files, value = TRUE) else files
})
.libPaths(c(library_dir, .libPaths()))
Sys.setenv(R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep),
           CLINK_CPPFLAGS = paste0("-I", system.file("include",
                                                     package = "cpp11")))
makevars <- file.path(work, "Makevars")
writeLines("CXX17FLAGS = -O1", makevars)
Sys.setenv(R_MAKEVARS_USER = makevars)
rscript <- file.path(R.home("bin"), "Rscript")
r_bin <- file.path(R.home("bin"), "R")

# Builds the shared object from the tree as it is, into the copied library.
build <- function(log) {
  old <- setwd(file.path(tree, "src"))
  on.exit(setwd(old))
  status <- system2(r_bin, c("CMD", "SHLIB", "-o", "robotstxtr.so"),
                    stdout = log, stderr = log)
  status == 0L && file.copy("robotstxtr.so",
                            file.path(lib, "robotstxtr", "libs"),
                            overwrite = TRUE)
}

# Puts the library's own shared object back, so that no fault outlives its turn.
restore <- function() {
  stopifnot(file.copy(file.path(lib, "robotstxtr", "sound.so"),
                      file.path(lib, "robotstxtr", "libs", "robotstxtr.so"),
                      overwrite = TRUE))
}

child <- function(id, job, timeout = 1200) {
  files <- file.path(work, paste0(id, c("-in.rds", "-out.rds")))
  job <- utils::modifyList(list(lib = lib, source = tree, all = FALSE), job)
  saveRDS(job, files[[1L]])
  log <- file.path(out_dir, paste0(id, ".log"))
  status <- suppressWarnings(system2(
    rscript, c(shQuote(file.path(here, "child.R")), shQuote(files)),
    stdout = log, stderr = log, timeout = timeout
  ))
  out <- if (file.exists(files[[2L]])) readRDS(files[[2L]]) else list()
  if (isTRUE(out$done)) unlink(log)
  c(out, status = status)
}

read_text <- function(path) readChar(path, file.size(path), useBytes = TRUE)
write_text <- function(text, path) {
  writeChar(text, path, eos = NULL, useBytes = TRUE)
}
# Puts a source text into the tree. make knows of no vendored header, so after
# a change to one the next build makes every object again.
write_source <- function(text, path) {
  write_text(text, path)
  if (endsWith(path, ".h")) {
    unlink(Sys.glob(file.path(tree, "src", "*.o")))
  }
}
# The text with every edit made, or NULL where an old text is not there once.
edited <- function(text, edits) {
  for (edit in edits) {
    at <- gregexpr(edit[[1L]], text, fixed = TRUE, useBytes = TRUE)[[1L]]
    if (length(at) != 1L || at < 0L) return(NULL)
    size <- nchar(edit[[1L]], "bytes")
    raw <- charToRaw(text)
    text <- rawToChar(c(raw[seq_len(at - 1L)], charToRaw(edit[[2L]]),
                        raw[seq_along(raw) >= at + size]))
  }
  text
}

message("without a fault")
if (!build(file.path(out_dir, "build.log"))) stop("the tree doesn't build")
stopifnot(file.copy(file.path(lib, "robotstxtr", "libs", "robotstxtr.so"),
                    file.path(lib, "robotstxtr", "sound.so")))
backends <- unique(vapply(faults, `[[`, "", "backend"))
known <- list()
sound <- list()
for (backend in backends) {
  mine <- faults[vapply(faults, `[[`, "", "backend") == backend]
  probes <- unlist(lapply(mine, `[[`, "probes"), recursive = FALSE)
  base <- child(paste0("sound-", backend), list(
    backend = backend, probes = probes, tests = matcher_tests[[backend]],
    all = TRUE
  ), timeout = 3600)
  if (!isTRUE(base$done)) stop("the sound matcher's run ended early")
  known[[backend]] <- base$failed
  owner <- rep(names(mine), lengths(lapply(mine, `[[`, "probes")))
  sound[names(mine)] <- split(base$answers, factor(owner, names(mine)))
  for (file in names(base$failed)) {
    if (length(base$failed[[file]]) > 0L) {
      message("fails without a fault: ", file, ": ",
              paste(base$failed[[file]], collapse = "; "))
    }
  }
}

one_line <- function(x) gsub("[\t\n]+", " ", paste(unlist(x), collapse = " / "))

run_fault <- function(f) {
  row <- function(outcome, before = "", after = "", file = "", test = "") {
    data.frame(id = f$id, backend = f$backend, rule = f$rule,
               outcome = outcome, before = one_line(before),
               after = one_line(after), file = file, test = one_line(test))
  }
  path <- file.path(tree, f$file)
  text <- read_text(path)
  new <- edited(text, f$edits)
  if (is.null(new)) return(row("no text"))
  job <- list(backend = f$backend, probes = f$probes,
              known = known[[f$backend]],
              tests = matcher_tests[[f$backend]])
  if (endsWith(f$file, ".R")) {
    job$r_file <- file.path(work, "fault.R")
    write_text(new, job$r_file)
  } else {
    on.exit({
      write_source(text, path)
      restore()
    })
    write_source(new, path)
    log <- file.path(out_dir, paste0(f$id, "-build.log"))
    if (!build(log)) return(row("no build"))
    unlink(log)
  }
  got <- child(f$id, job)
  before <- sound[[f$id]]
  if (is.null(got$answers)) {
    return(row(if (got$status == 124L) "hangs" else "no build", before))
  }
  if (identical(unname(got$answers), unname(before))) {
    return(row("no change", before, got$answers))
  }
  failed <- Filter(length, got$failed)
  if (length(failed) > 0L) {
    return(row("noticed", before, got$answers, names(failed)[[1L]],
               failed[[1L]]))
  }
  if (!isTRUE(got$done)) {
    return(row(if (got$status == 124L) "hangs" else "ended", before,
               got$answers))
  }
  row("unnoticed", before, got$answers)
}

rows <- NULL
for (f in faults) {
  row <- run_fault(f)
  message(format(Sys.time(), "%H:%M:%S "), f$id, ": ", row$outcome, " ",
          row$file)
  rows <- rbind(rows, row)
  utils::write.table(rows, file.path(out_dir, "faults.tsv"), sep = "\t",
                     quote = FALSE, row.names = FALSE)
}
unlink(work, recursive = TRUE)
print(table(rows$backend, rows$outcome))
quit(status = if (all(rows$outcome %in% c("noticed", "hangs"))) 0L else 1L)
