# Standalone runner for relocated dev/corpus/ tests.
pkgload::load_all(".", quiet = TRUE)
# One process: a parallel one would not have the package loaded from source.
Sys.setenv(TESTTHAT_PARALLEL = "false")
testthat::test_dir("dev/corpus/tests", stop_on_failure = TRUE)
