# The suite switch of tests/testthat.R, read from that file: an empty
# ROBOTSTXTR_TEST_SUITE runs the legacy suite, and any value other than
# legacy, v2 or both stops before a suite runs, so a typo can never run
# zero suites.
suite_switch <- function() {
  exprs <- parse(test_path("..", "testthat.R"), keep.source = FALSE)
  is_definition <- vapply(exprs, function(e) {
    is.call(e) && identical(e[[1L]], as.name("<-")) &&
      identical(e[[2L]], as.name("robotstxtr_test_suite"))
  }, logical(1L))
  expect_identical(sum(is_definition), 1L)
  env <- new.env(parent = baseenv())
  eval(exprs[[which(is_definition)]], env)
  env$robotstxtr_test_suite
}

test_that("an empty ROBOTSTXTR_TEST_SUITE runs the legacy suite", {
  expect_identical(suite_switch()(""), "legacy")
})

test_that("each named suite is taken as given", {
  switch_fn <- suite_switch()
  for (suite in c("legacy", "v2", "both")) {
    expect_identical(switch_fn(suite), suite)
  }
})

test_that("any other ROBOTSTXTR_TEST_SUITE value stops", {
  switch_fn <- suite_switch()
  for (value in c("bogus", "V2", " v2", "legacy,v2")) {
    expect_error(
      switch_fn(value),
      "must be one of legacy, v2, both",
      fixed = TRUE
    )
  }
})
