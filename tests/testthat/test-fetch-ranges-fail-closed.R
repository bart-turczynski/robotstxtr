# The provider-endpoint check on `fetch_allow_ranges` fails closed: an
# ssrfr probe that neither refuses the endpoint as `cloud-metadata` nor
# denies it by range proves nothing, so the entry is refused. ssrfr is
# faked here to give each such answer; test-safety-policy.R checks the
# real ssrfr's answers.

fake_ssrfr <- function(inspect, env = parent.frame()) {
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
  expect_error(validate_fetch_allow_ranges(ranges, TRUE), pattern,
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
  expect_identical(validate_fetch_allow_ranges("10.0.0.0/8", TRUE),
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
