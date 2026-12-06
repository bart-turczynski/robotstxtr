# Every test that reads the clock is in the timing tier (ROBO-akiaxfqp): it
# calls skip_timing_tier() (helper-timing-guard.R) as a statement of its own
# body, before its first timing assertion, so the merge gate runs no
# wall-clock assertion. A test reads the clock when its code calls one of
# `tt_clock`, or a function its file defines that does. A timing assertion
# is a body statement that calls one of `tt_assert` (or a function its file
# defines that does) and either reads the clock or names a variable an
# earlier statement assigned from the clock. Measuring before the skip is
# allowed, so a test can still check what the timed call returned.

tt_clock <- c("system.time", "proc.time", "Sys.time", "timing_best",
              "expect_linear_time", "expect_small_share")

tt_assert <- c("expect_lt", "expect_lte", "expect_gt", "expect_gte",
               "expect_linear_time", "expect_small_share", "fail")

# Tests that read the clock and assert nothing on it, with the reason.
tt_exempt <- c(
  "every generated cut row agrees with Google's reading" =
    "reports the sweep's duration under an option, asserts nothing on it",
  "the timing tier is off unless ROBOTSTXTR_TIMING is 1" =
    "calls timing_best() only to see it skip"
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

# The names `fns` grows to with the functions `defined` (name -> the names
# its body calls) that call one of them, however deep.
tt_closure <- function(fns, defined) {
  repeat {
    more <- names(defined)[vapply(defined, function(calls) {
      any(calls %in% fns)
    }, NA)]
    if (all(more %in% fns)) {
      return(fns)
    }
    fns <- union(fns, more)
  }
}

# The variables a statement assigns, `x` of `x <- ...` and `x[[i]] <- ...`.
tt_assigned <- function(x) {
  if (!is.call(x) || !as.character(x[[1L]])[[1L]] %in% c("<-", "=")) {
    return(character())
  }
  target <- x[[2L]]
  while (is.call(target)) target <- target[[2L]]
  if (is.symbol(target)) as.character(target) else character()
}

# Whether a test body, read with the file's clock and assert sets, skips
# the tier before its first timing assertion; NA when it reads no clock.
tt_skips_first <- function(body, clock, assert) {
  if (!any(tt_calls(body) %in% clock)) {
    return(NA)
  }
  stmts <- if (is.call(body) && identical(body[[1L]], as.name("{"))) {
    as.list(body)[-1L]
  } else {
    list(body)
  }
  timed <- character()
  for (stmt in stmts) {
    calls <- tt_calls(stmt)
    if (is.call(stmt) && identical(calls[[1L]], "skip_timing_tier")) {
      return(TRUE)
    }
    reads <- any(calls %in% clock)
    if (any(calls %in% assert) &&
          (reads || any(all.names(stmt) %in% timed))) {
      return(FALSE)
    }
    if (reads) timed <- c(timed, tt_assigned(stmt))
  }
  FALSE
}

# Each test in the file that reads the clock and does not skip the tier
# before its first timing assertion, by name; an exempt test is left out.
tt_unskipped <- function(path) {
  exprs <- as.list(parse(path, keep.source = FALSE))
  defs <- Filter(function(e) {
    is.call(e) && as.character(e[[1L]]) %in% c("<-", "=") &&
      is.symbol(e[[2L]])
  }, exprs)
  defined <- stats::setNames(lapply(defs, function(e) tt_calls(e[[3L]])),
                             vapply(defs, function(e) as.character(e[[2L]]),
                                    ""))
  clock <- tt_closure(tt_clock, defined)
  assert <- tt_closure(tt_assert, defined)
  out <- character()
  for (test in unlist(lapply(exprs, tt_tests), recursive = FALSE)) {
    name <- deparse1(test[[2L]])
    first <- tt_skips_first(test[[3L]], clock, assert)
    if (identical(first, FALSE) &&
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

test_that("the clock check finds unskipped and late-skipped tests", {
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
    "test_that('late', {",
    "  t <- system.time(1)[[3]]; expect_lt(t, 1); skip_timing_tier()",
    "})",
    "test_that('nested', {",
    "  if (TRUE) skip_timing_tier(); expect_lt(slow(identity), 1)",
    "})",
    "test_that('measured', {",
    "  t <- system.time(x <- 1)[[3]]; expect_identical(x, 1)",
    "  skip_timing_tier(); expect_lt(t, 1)",
    "})",
    "test_that(\"every generated cut row agrees with Google's reading\", {",
    "  proc.time()",
    "})"
  ), path)
  expect_identical(tt_unskipped(path),
                   c('"direct"', '"helper"', '"loop"', '"late"', '"nested"'))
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
