# The slow tier (ROBO-vtckabwd): generated sweeps, rewrite oracles and
# fixture sweeps that take tens of seconds each. They run in the local
# fleet-ci gate, which has no time limit and gates every push. The weekly
# CI legs set ROBOTSTXTR_SLOW_TESTS to "false" (.gitlab-ci.yml), where
# five legs share one runner under a one-hour limit, and CRAN skips them
# too. A file in the tier calls skip_slow_tier() before its first test.
skip_slow_tier <- function() {
  if (identical(Sys.getenv("ROBOTSTXTR_SLOW_TESTS"), "false")) {
    testthat::skip("slow tier off (ROBOTSTXTR_SLOW_TESTS=false)")
  }
  testthat::skip_on_cran()
}
