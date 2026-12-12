# Standalone runner for the relocated security, OSV and Guide tests, by hand.
# The T2 jobs reach test-osv.R and test-security.R through the entry files of
# the same names in tests/testthat/ (design/ci.md, "The dependency audits").
# Without NOT_CRAN=true the two live audits skip and only the offline tests run.
pkgload::load_all(".", quiet = TRUE)
testthat::test_dir("tools/ci/security-audit", stop_on_failure = TRUE)
