# Standalone runner for relocated dev/corpus/ tests.
pkgload::load_all(".", quiet = TRUE)
# One process: each parallel one would load the package from source again.
Sys.setenv(TESTTHAT_PARALLEL = "false")
testthat::test_dir("dev/corpus/tests", stop_on_failure = TRUE)
