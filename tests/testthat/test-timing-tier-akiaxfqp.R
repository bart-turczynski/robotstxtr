# Every test that reads the clock is in the timing tier (ROBO-akiaxfqp): it
# calls skip_timing_tier() (helper-timing-guard.R), so the merge gate runs
# no wall-clock assertion. A test reads the clock when its code calls one of
# `tt_clock`, or a function its file defines that does.

tt_clock <- c("system.time", "proc.time", "Sys.time", "timing_best",
              "expect_linear_time", "expect_small_share")

# Tests that read the clock and assert nothing on it, with the reason.
tt_exempt <- c(
  "every generated cut row agrees with Google's reading" =
    "reports the sweep's duration under an option, asserts nothing on it"
)

# The names of the functions a call tree calls.
tt_calls <- function(x) {
  if (is.call(x)) {
    head <- if (is.symbol(x[[1L]])) as.character(x[[1L]]) else character()
    if (identical(head, "::") || identical(head, ":::")) {
      return(as.character(x[[3L]]))
    }
    c(head, unlist(lapply(as.list(x), tt_calls)))
  } else if (is.function(x)) {
    tt_calls(body(x))
  } else {
    character()
  }
}

# The test_that() calls in a call tree, `for` loops included.
tt_tests <- function(x) {
  if (!is.call(x)) {
    return(list())
  }
  if (is.symbol(x[[1L]]) && identical(as.character(x[[1L]]), "test_that")) {
    return(list(x))
  }
  unlist(lapply(as.list(x), tt_tests), recursive = FALSE)
}

# Each test in the file that reads the clock and does not skip the tier,
# by name; an exempt test is left out.
tt_unskipped <- function(path) {
  exprs <- as.list(parse(path, keep.source = FALSE))
  defs <- Filter(function(e) {
    is.call(e) && as.character(e[[1L]]) %in% c("<-", "=") &&
      is.symbol(e[[2L]])
  }, exprs)
  defined <- stats::setNames(lapply(defs, function(e) tt_calls(e[[3L]])),
                             vapply(defs, function(e) as.character(e[[2L]]),
                                    ""))
  clock <- tt_clock
  repeat {
    more <- names(defined)[vapply(defined, function(calls) {
      any(calls %in% clock)
    }, NA)]
    if (all(more %in% clock)) break
    clock <- union(clock, more)
  }
  out <- character()
  for (test in unlist(lapply(exprs, tt_tests), recursive = FALSE)) {
    calls <- tt_calls(test[[3L]])
    name <- deparse1(test[[2L]])
    if (any(calls %in% clock) && !"skip_timing_tier" %in% calls &&
        !gsub('^"|"$', "", name) %in% names(tt_exempt)) {
      out <- c(out, name)
    }
  }
  out
}

test_that("every test that reads the clock skips outside the timing tier", {
  files <- list.files(test_path(), "^test-.*[.][Rr]$", full.names = TRUE)
  expect_gt(length(files), 100L)
  unskipped <- unlist(lapply(files, function(f) {
    found <- tt_unskipped(f)
    if (length(found)) paste0(basename(f), ": ", found) else character()
  }))
  expect_identical(unskipped, character())
})

test_that("the clock check finds a direct call, a helper's and an exempt one", {
  path <- tempfile(fileext = ".R")
  on.exit(unlink(path))
  writeLines(c(
    "slow <- function(f) system.time(f())",
    "slower <- function(f) slow(f)",
    "test_that('direct', { expect_lt(system.time(1)[[3]], 1) })",
    "test_that('helper', { expect_lt(slower(identity), 1) })",
    "for (s in 1:2) test_that('loop', { stats::setNames(proc.time(), NULL) })",
    "test_that('skipped', { skip_timing_tier(); slow(identity) })",
    "test_that('no clock', { expect_true(TRUE) })",
    "test_that(\"every generated cut row agrees with Google's reading\", {",
    "  proc.time()",
    "})"
  ), path)
  expect_identical(tt_unskipped(path),
                   c('"direct"', '"helper"', '"loop"'))
})

test_that("the timing tier is off unless ROBOTSTXTR_TIMING is 1", {
  old <- Sys.getenv("ROBOTSTXTR_TIMING", NA_character_)
  on.exit(if (is.na(old)) {
    Sys.unsetenv("ROBOTSTXTR_TIMING")
  } else {
    Sys.setenv(ROBOTSTXTR_TIMING = old)
  })
  Sys.setenv(ROBOTSTXTR_TIMING = "true")
  expect_condition(skip_timing_tier(), class = "skip")
  expect_condition(timing_best(a = function() NULL), class = "skip")
  Sys.unsetenv("ROBOTSTXTR_TIMING")
  expect_condition(skip_timing_tier(), class = "skip")
  Sys.setenv(ROBOTSTXTR_TIMING = "1")
  expect_no_condition(skip_timing_tier())
})
