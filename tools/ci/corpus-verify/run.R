# Standalone runner for focused Bing/Yandex corpus-verifier tamper tests.
pkgload::load_all(".", quiet = TRUE)
# One process: each parallel one would load the package from source again.
Sys.setenv(TESTTHAT_PARALLEL = "false")
testthat::test_dir("tools/ci/corpus-verify", stop_on_failure = TRUE)
