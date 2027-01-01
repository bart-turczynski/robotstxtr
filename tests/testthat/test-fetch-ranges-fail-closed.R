# The provider-endpoint check on `fetch_allow_ranges` fails closed: an
# ssrfr probe that neither refuses the endpoint as `cloud-metadata` nor
# denies it by range proves nothing, so the entry is refused. ssrfr is
# faked here to give each such answer; test-safety-policy.R checks the
# real ssrfr's answers.

fake_ssrfr <- function(inspect, env = parent.frame()) {
  # Ranges that passed before don't count here, nor these anywhere else.
  testthat::local_mocked_bindings(
    fetch_ranges_passed = new.env(parent = emptyenv()),
    .package = "robotstxtr", .env = env
  )
  testthat::local_mocked_bindings(
    ssrf_policy = function(allow_ranges = character(),
                           deny_ranges = character()) {
      list(allow = allow_ranges, deny = deny_ranges)
    },
    ssrf_inspect_url = function(url, policy) list(code = inspect(policy)),
    .package = "ssrfr", .env = env
  )
}

expect_range_refused <- function(ranges, pattern) {
  expect_error(validate_fetch_allow_ranges(ranges), pattern,
               class = "robotstxtr_invalid_fetch_allow_ranges")
}

test_that("an entry whose policy admits an endpoint is refused", {
  fake_ssrfr(function(policy) NA_character_)
  expect_range_refused("10.0.0.0/8", "Entry 1 unexpectedly admits")
})

test_that("entries that admit an endpoint only together are refused", {
  fake_ssrfr(function(policy) {
    if (length(policy$allow) > 1L) NA_character_ else "cloud-metadata"
  })
  expect_identical(validate_fetch_allow_ranges("10.0.0.0/8"),
                   "10.0.0.0/8")
  expect_range_refused(c("10.0.0.0/8", "fd00::/8"),
                       "together would reopen a cloud provider metadata")
})

test_that("an exact host range ssrfr cannot compare is refused", {
  fake_ssrfr(function(policy) "private-address")
  expect_range_refused("10.0.0.1/32",
                       "Cannot check an exact range against ssrfr")
})

test_that("an ssrfr error during the check is a refusal, not a pass", {
  fake_ssrfr(function(policy) stop("resolver offline"))
  expect_range_refused("10.0.0.0/8", paste(
    "Cannot check `fetch_allow_ranges` against ssrfr's provider endpoints,",
    "so no range is accepted: resolver offline"
  ))
})

test_that("only ranges that passed, the same and in order, skip the check", {
  seen <- new.env(parent = emptyenv())
  fake_ssrfr(function(policy) {
    seen$asked <- TRUE
    if ("fd00::/8" %in% policy$allow) NA_character_ else "cloud-metadata"
  })
  checks <- function(ranges) {
    seen$asked <- FALSE
    try(validate_fetch_allow_ranges(ranges), silent = TRUE)
    seen$asked
  }
  two <- c("10.0.0.0/8", "127.0.0.0/8")
  expect_true(checks(two))
  expect_false(checks(two))
  # Bytes, so a caller who changes `two` in place doesn't change what is kept.
  expect_type(fetch_ranges_passed$bytes, "raw")
  expect_identical(validate_fetch_allow_ranges(c(a = two[[1L]], b = two[[2L]])),
                   two)
  for (other in list(rev(two), two[[1L]], c(two, two[[1L]]))) {
    expect_true(checks(other))
  }
  # A refused set is asked about each time, and does not replace what passed.
  expect_true(checks("fd00::/8"))
  expect_true(checks("fd00::/8"))
  expect_range_refused("fd00::/8", "Entry 1 unexpectedly admits")
  expect_false(checks(c(two, two[[1L]])))
  expect_range_refused(c(two, NA), "Entry 3 is missing or empty")
})
