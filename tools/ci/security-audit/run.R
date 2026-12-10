# Standalone runner for relocated security/OSV/Guide tests (T2 CI jobs).
pkgload::load_all(".", quiet = TRUE)
testthat::test_dir("tools/ci/security-audit", stop_on_failure = TRUE)
