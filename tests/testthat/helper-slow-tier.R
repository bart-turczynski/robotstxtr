# The slow tier (ROBO-vtckabwd): nine test files, the generated sweeps,
# rewrite oracles and fixture sweeps, that take tens of seconds each. The
# whole file skips, its quick tests too. The local fleet-ci gate runs them
# on every push. The check legs that share one CI runner under a one-hour
# limit set ROBOTSTXTR_SLOW_TESTS to exactly "false" (.gitlab-ci.yml;
# design/ci.md, "The slow test tier"). No skip_on_cran(): covr sets no
# NOT_CRAN, and the coverage job's floor counts the tier's lines. A file in
# the tier calls skip_slow_tier() before its first test.
skip_slow_tier <- function() {
  if (identical(Sys.getenv("ROBOTSTXTR_SLOW_TESTS"), "false")) {
    testthat::skip("slow tier off (ROBOTSTXTR_SLOW_TESTS=false)")
  }
}
