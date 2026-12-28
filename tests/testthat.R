library(testthat)
library(robotstxtr)

# DESCRIPTION lets testthat run the test files side by side. On CRAN they run
# one at a time: its check can report tests that take much more processor time
# than time on the clock, and the servers that the tests start count too.
if (!identical(Sys.getenv("NOT_CRAN"), "true")) {
  Sys.setenv(TESTTHAT_PARALLEL = "false")
}

test_check("robotstxtr")
