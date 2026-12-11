# Standalone runner for relocated vendor-manifest and legal-audit checks.
pkgload::load_all(".", quiet = TRUE)
testthat::test_dir("tools/ci/vendor-and-legal", stop_on_failure = TRUE)
