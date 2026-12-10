# Standalone runner for relocated dev/corpus/ tests.
pkgload::load_all(".", quiet = TRUE)
testthat::test_dir("dev/corpus/tests", stop_on_failure = TRUE)
