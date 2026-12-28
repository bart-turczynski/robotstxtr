# Standalone runner for relocated vendor-manifest and legal-audit checks.
pkgload::load_all(".", quiet = TRUE)
# One process: each parallel one would load the package from source again.
Sys.setenv(TESTTHAT_PARALLEL = "false")
testthat::test_dir("tools/ci/vendor-and-legal", stop_on_failure = TRUE)
