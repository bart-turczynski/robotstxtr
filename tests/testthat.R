library(testthat)
library(robotstxtr)

# DESCRIPTION lets testthat run the test files side by side. On CRAN they run
# one at a time: its check can report tests that take much more processor time
# than time on the clock, and the servers that the tests start count too.
if (!identical(Sys.getenv("NOT_CRAN"), "true")) {
  Sys.setenv(TESTTHAT_PARALLEL = "false")
}

# The coverage job shows only the end of a failed run, so there every failed
# test goes to this file as well (.gitlab-ci.yml, `coverage`).
failures <- Sys.getenv("ROBOTSTXTR_TEST_REPORT")
reporter <- if (nzchar(failures)) {
  MultiReporter$new(list(CheckReporter$new(), CheckReporter$new(failures)))
} else {
  check_reporter()
}

test_check("robotstxtr", reporter = reporter)
