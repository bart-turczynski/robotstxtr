# The helper that starts the suite's local web servers (helper-app-process.R).

test_that("a started app is listening when the helper returns", {
  skip_if_not_installed("webfakes")
  process <- local_started_app(webfakes::new_app())
  expect_identical(process$get_state(), "live")
})

test_that("a failed start is tried again until the limit, then an error", {
  seen <- new.env(parent = emptyenv())
  fails <- function(times) {
    seen$tries <- 0L
    function(app, start, ...) {
      expect_true(start)
      seen$tries <- seen$tries + 1L
      if (seen$tries <= times) stop("did not start") else "started"
    }
  }
  expect_identical(local_started_app(NULL, launch = fails(5L)), "started")
  expect_identical(seen$tries, 6L)
  expect_error(local_started_app(NULL, limit = 0, launch = fails(Inf)),
               "did not start")
  expect_identical(seen$tries, 1L)
})
