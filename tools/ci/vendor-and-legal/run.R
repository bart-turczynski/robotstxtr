# Standalone runner for relocated vendor-manifest and legal-audit checks.
pkgload::load_all(".", quiet = TRUE)
# One process: a parallel one would not have the package loaded from source.
Sys.setenv(TESTTHAT_PARALLEL = "false")
testthat::test_dir("tools/ci/vendor-and-legal", stop_on_failure = TRUE)
