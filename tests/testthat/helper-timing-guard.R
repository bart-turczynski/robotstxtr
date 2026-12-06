# The timing tier (ROBO-akiaxfqp): every wall-clock assertion in the suite
# runs only when ROBOTSTXTR_TIMING is exactly "1". The merge gate runs the
# suite twice on a laptop that other jobs load, and about fifty timing
# bounds there lost one now and then, each loss a full gate rerun. A claim
# about operations ("one call, not one per host") is asserted as a call
# count instead and stays in the gate; what only a clock can show (a check
# linear in the file) runs in x-macos on the weekly deep-check schedule and
# on demand (design/ci.md, "The timing tier"). A test calls
# skip_timing_tier() before its first timing assertion, after any it can
# check without a clock; test-timing-tier-akiaxfqp.R holds every test to
# that, for clock reads in the test or in a function its own file defines.
# timing_best() skips too, so a guard cannot run outside the tier.
skip_timing_tier <- function() {
  if (!identical(Sys.getenv("ROBOTSTXTR_TIMING"), "1")) {
    testthat::skip("timing tier off (ROBOTSTXTR_TIMING is not 1)")
  }
}

# Load-robust timing guards (ROBO-huaptwht), for tests that keep a check
# linear in the file (ROBO-dbvmxcfw). A guard compares two timings, so both
# are taken in one loop, interleaved, and each is the best of `runs`: load
# that slows one run slows its partner too, and one slow round does not
# count.
#
# timing_best(..., runs): named functions of no arguments, timed in turn
# each round, in reverse order every other round, so the garbage one run
# leaves is not always collected in the same partner's time; the best
# elapsed time of each, named as given.
#
# expect_linear_time(small, large, label, ratio, bound, floor, runs):
# `large` runs the check on `ratio` times the input of `small`, and must take
# under `bound` times as long. A check costing a * n plus a quadratic term
# b * n^2 has r = b * n / a at the small size, the quadratic cost over the
# linear one; at `ratio` k the large run takes (k + k^2 * r) / (1 + r) times
# the small one, so the guard fails once
#
#   r > (bound - k) / (k^2 - bound).
#
# For k = 8 the default bound 8^1.3 (about 14.9) fails at r > 0.141, and
# 8^1.5 (about 22.6, the geometric mean of linear and quadratic) at
# r > 0.354. The guards these replace failed at r > 0.5 (cut-note: 4x the
# file, an 8x bound) and r > 0.2 (qwfoyouo: 4x, 6x), both at n = 1000.
# r grows with n, so a guard whose small size is n fails at
# r_n * 1000 / n in their terms; each shape's comment gives that figure, no
# higher than the old guard's. Linear runs measure 8-10x at 8x on these
# shapes, 11x and once 13.8x under load, so a shape that runs near 10x sets
# 8^1.5.
# The small run must take at least twice `floor`: a shorter one is timed
# too coarsely to bound anything, and the guard fails naming `label` and the
# time, so that the size is raised rather than the bound loosened.
#
# expect_small_share(with, without, share, floor, runs): `with` and
# `without` run the check on one input, with and without the part under
# test. The part may cost up to `share - 1` times the rest, plus `floor`. A
# part that costs time per row of the file, for each row, outgrows that
# at the sizes the guards use.

timing_best <- function(..., runs = 5L) {
  skip_timing_tier()
  thunks <- list(...)
  stopifnot(length(thunks) > 0L, !is.null(names(thunks)),
            all(nzchar(names(thunks))), runs >= 1L)
  times <- matrix(NA_real_, length(thunks), runs)
  for (i in seq_len(runs)) {
    at <- seq_along(thunks)
    if (i %% 2L == 0L) at <- rev(at)
    for (j in at) times[j, i] <- system.time(thunks[[j]]())[["elapsed"]]
  }
  stats::setNames(apply(times, 1L, min), names(thunks))
}

expect_linear_time <- function(small, large, label, ratio = 8,
                               bound = ratio^1.3, floor = 0.01, runs = 5L) {
  times <- timing_best(small = small, large = large, runs = runs)
  if (times[["small"]] < 2 * floor) {
    fail(sprintf(paste0("%s: the small run took %.3f s, under twice the ",
                        "%.3f s floor; give it a larger input"),
                 label, times[["small"]], floor))
    return(invisible(times))
  }
  expect_lt(
    times[["large"]], bound * times[["small"]],
    label = sprintf("%s: the %gx run (%.3f s)", label, ratio,
                    times[["large"]]),
    expected.label = sprintf("%.1f x the small run (%.3f s)", bound,
                             times[["small"]])
  )
  invisible(times)
}

expect_small_share <- function(with, without, share = 3, floor = 0.05,
                               runs = 5L) {
  times <- timing_best(with = with, without = without, runs = runs)
  expect_lt(
    times[["with"]], share * times[["without"]] + floor,
    label = sprintf("the run with it (%.3f s)", times[["with"]]),
    expected.label = sprintf("%g x without (%.3f s) + %.3f s", share,
                             times[["without"]], floor)
  )
  invisible(times)
}

# rurl_call_counts(run, fns): how many times each named rurl function is
# called while `run()` runs, named as given: the counting form of a claim
# about operations (ROBO-akiaxfqp). "One call per document, not one per
# line" holds when a small input and a large one make the same counts; a
# regression to a call per line or per host shows on any machine, loaded or
# not, so these stay in the merge gate.
rurl_call_counts <- function(run, fns) {
  counts <- new.env(parent = emptyenv())
  ns <- asNamespace("rurl")
  mocks <- lapply(fns, function(fn) {
    real <- get(fn, envir = ns)
    assign(fn, 0L, envir = counts)
    function(...) {
      assign(fn, get(fn, envir = counts) + 1L, envir = counts)
      real(...)
    }
  })
  names(mocks) <- fns
  testthat::local_mocked_bindings(!!!mocks, .package = "rurl")
  run()
  vapply(fns, get, integer(1L), envir = counts)
}
