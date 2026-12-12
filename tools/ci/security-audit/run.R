# Standalone runner for the relocated security, OSV and Guide tests, by hand.
# The T2 jobs reach test-osv.R and test-security.R through the entry files of
# the same names in tests/testthat/ (design/ci.md, "The dependency audits").
# Without NOT_CRAN=true the two live audits skip and only the offline tests run.
#
# Usage, from the package root:
#   Rscript tools/ci/security-audit/run.R [<file stem>]
# With a stem, only the file of that name runs (`guide` is test-guide.R), and
# test_dir() stops when nothing matches. The T1 cheap gate runs `run.R guide`,
# so neither live audit loads there. With no stem, all three files run, and
# the live audits too: never put the bare form in a cheap gate.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) {
  stop("usage: run.R [<file stem>]", call. = FALSE)
}
filter <- if (length(args)) args[[1L]] else NULL
pkgload::load_all(".", quiet = TRUE)
testthat::test_dir(
  "tools/ci/security-audit",
  filter = filter,
  stop_on_failure = TRUE
)
