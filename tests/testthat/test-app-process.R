# The helper that starts the suite's local web servers (helper-app-process.R).

test_that("a started app listens at once and stops with its caller", {
  skip_if_not_installed("webfakes")
  state <- NULL
  serve <- function() {
    process <- local_started_app(webfakes::new_app())
    state <<- process$get_state() # nolint: undesirable_operator_linter.
    process
  }
  process <- serve()
  expect_identical(state, "live")
  expect_identical(process$get_state(), "not running")
})

test_that("the limit reaches the wait for the R session", {
  skip_if_not_installed("webfakes")
  # No R session starts in a millisecond; callr's own limit would let it.
  utils::capture.output(
    expect_error(local_started_app(webfakes::new_app(), limit = 0.001),
                 "timed out")
  )
})

test_that("an app that cannot start fails with its own message", {
  skip_if_not_installed("webfakes")
  app <- webfakes::new_app()
  app$listen <- function(...) stop("no port for this app")
  expect_error(local_started_app(app), "no port for this app")
})
