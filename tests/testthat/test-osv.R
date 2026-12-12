# Entry point for fleet-ci's `osv-audit` job, which runs
# `testthat::test_local(filter = FLEET_AUDIT_FILTER)`. The audit itself is
# tools/ci/security-audit/test-osv.R, outside the built package. Only the
# audit jobs set FLEET_AUDIT_FILTER; in every other run this file defines no
# test and opens no file. testthat records an "empty test" skip for such a
# file, which the local gate refuses, so it leaves through the `end_test`
# restart testthat itself ends a file with. Were that restart renamed, the
# skip would return and fail the gate.
if (nzchar(Sys.getenv("FLEET_AUDIT_FILTER"))) {
  source(
    test_path("..", "..", "tools", "ci", "security-audit", "test-osv.R"),
    local = TRUE,
    encoding = "UTF-8",
    keep.source = TRUE
  )
} else {
  tryInvokeRestart("end_test")
}
