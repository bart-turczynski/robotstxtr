library(testthat)
library(robotstxtr)

# ROBOTSTXTR_TEST_SUITE picks the suite R CMD check runs:
#   legacy  tests/testthat/ (the default, also when the variable is empty)
#   v2      tests/testthat-v2/, the rebuilt suite growing beside it
#   both    legacy first, then v2
# Any other value stops, so a typo can never run zero suites. The legacy
# suite stays the default until the cutover replaces it with v2.
robotstxtr_test_suite <- function(value) {
  if (!nzchar(value)) {
    return("legacy")
  }
  suites <- c("legacy", "v2", "both")
  if (!(value %in% suites)) {
    stop(
      "ROBOTSTXTR_TEST_SUITE must be one of ",
      toString(suites), ", not \"", value, "\"",
      call. = FALSE
    )
  }
  value
}

suite <- robotstxtr_test_suite(Sys.getenv("ROBOTSTXTR_TEST_SUITE"))

if (suite %in% c("legacy", "both")) {
  test_check("robotstxtr")
}
if (suite %in% c("v2", "both")) {
  test_dir(
    "testthat-v2",
    package = "robotstxtr",
    load_package = "installed",
    reporter = check_reporter(),
    stop_on_failure = TRUE
  )
}
