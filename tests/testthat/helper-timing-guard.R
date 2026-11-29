# Load-robust timing guards (ROBO-huaptwht), for tests that keep a check
# linear in the file (ROBO-dbvmxcfw). A guard compares two timings, so both
# are taken in one loop, interleaved, and each is the best of `runs`: load
# that slows one run slows its partner too, and one slow round does not
# count.
#
# timing_best(..., runs): named functions of no arguments, timed in turn
# each round; the best elapsed time of each, named as given.
#
# expect_linear_time(small, large, ratio, floor, runs): `large` runs the
# check on `ratio` times the input of `small`. Linear time takes about
# `ratio` times as long and quadratic `ratio^2`; the bound is their
# geometric mean, `ratio^1.5` (about 22.6 for 8x), times the small run or
# `floor`, whichever is longer. The guard fails once a quadratic term costs
# about a third of the linear cost at the small size, so choose the sizes
# to make the small run at least twice `floor`: below it, the floor sets the
# bound and hides a quadratic term.
#
# expect_small_share(with, without, share, floor, runs): `with` and
# `without` run the check on one input, with and without the part under
# test. The part may cost up to `share - 1` times the rest, plus `floor`. A
# part that costs time per row of the file, for each row, outgrows that
# at the sizes the guards use.

timing_best <- function(..., runs = 5L) {
  thunks <- list(...)
  stopifnot(length(thunks) > 0L, !is.null(names(thunks)),
            all(nzchar(names(thunks))), runs >= 1L)
  rounds <- vapply(seq_len(runs), function(i) {
    vapply(thunks, function(f) system.time(f())[["elapsed"]], 0)
  }, numeric(length(thunks)))
  times <- apply(matrix(rounds, nrow = length(thunks)), 1L, min)
  names(times) <- names(thunks)
  times
}

expect_linear_time <- function(small, large, ratio = 8, floor = 0.01,
                               runs = 5L) {
  times <- timing_best(small = small, large = large, runs = runs)
  factor <- ratio^1.5
  base <- max(times[["small"]], floor)
  expect_lt(
    times[["large"]], factor * base,
    label = sprintf("the %gx run (%.3f s)", ratio, times[["large"]]),
    expected.label = sprintf("%.1f x max(small %.3f s, floor %.3f s)",
                             factor, times[["small"]], floor)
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
