# Standalone runner for the backend comparison's tests, from the package root:
#   Rscript dev/backend-comparison/tests/run.R
# No gate runs this file. It needs git, and neither a sibling checkout, the
# network nor a build of the package.
testthat::test_dir("dev/backend-comparison/tests", stop_on_failure = TRUE)
