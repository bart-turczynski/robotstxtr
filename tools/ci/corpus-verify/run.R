# Standalone runner for focused Bing/Yandex corpus-verifier tamper tests.
pkgload::load_all(".", quiet = TRUE)
# One process: a parallel one would not have the package loaded from source.
Sys.setenv(TESTTHAT_PARALLEL = "false")
testthat::test_dir("tools/ci/corpus-verify", stop_on_failure = TRUE)
