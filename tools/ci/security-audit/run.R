# Standalone runner for the relocated security, allow-list, OSV and Guide
# tests, by hand and in the T1 cheap gates.
# The T2 and T3 audit jobs reach test-osv.R, and test-security-allowlist.R
# then test-security.R, through the entry files test-osv.R and
# test-security.R in tests/testthat/ (design/ci.md, "The dependency audits").
# Without NOT_CRAN=true the two live audits skip and only the offline tests run.
#
# Usage, from the package root:
#   Rscript tools/ci/security-audit/run.R [<file stem>]
# With a stem, only the file of that name runs (`guide` is test-guide.R). It
# must be one file's exact stem: a pattern, an empty string or an unknown name
# is an error before anything loads. The T1 cheap gates run `run.R guide` and
# `run.R security-allowlist`, so neither live audit loads there. With no stem,
# all four files run, and the live audits too: never put the bare form in a
# cheap gate. A run in which no expectation passed, an emptied file or one
# that only skips, fails.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) {
  stop("usage: run.R [<file stem>]", call. = FALSE)
}
dir <- "tools/ci/security-audit"
files <- list.files(dir, pattern = "^test-.*\\.R$")
stems <- sub("^test-(.*)\\.R$", "\\1", files)
filter <- NULL
if (length(args)) {
  if (!args[[1L]] %in% stems) {
    stop("'", args[[1L]], "' is not a test file stem in ", dir, "; one of: ",
         toString(stems), call. = FALSE)
  }
  # testthat reads `filter` as a regular expression.
  filter <- paste0("^", args[[1L]], "$")
}
pkgload::load_all(".", quiet = TRUE)
# One process: a parallel one would not have the package loaded from source.
Sys.setenv(TESTTHAT_PARALLEL = "false")
results <- testthat::test_dir(dir, filter = filter, stop_on_failure = TRUE)
passed <- vapply(results, function(test) {
  sum(vapply(test$results, inherits, NA, "expectation_success"))
}, 0L)
if (sum(passed) == 0L) {
  stop("no expectation ran in ", dir, call. = FALSE)
}
