# Entry point for fleet-ci's `security-audit` job, which runs
# `testthat::test_local(filter = FLEET_AUDIT_FILTER)`. The audit itself is
# tools/ci/security-audit/test-security.R, outside the built package; its
# helpers load first, then the offline allow-list tests
# (test-security-allowlist.R), which the T1 cheap gate also runs, so a server
# pipeline runs them too. Inert unless FLEET_AUDIT_FILTER is set, and ended
# through the `end_test` restart, for the reasons test-osv.R gives.
if (nzchar(Sys.getenv("FLEET_AUDIT_FILTER"))) {
  files <- c(
    "helper-guide.R",
    "helper-security.R",
    "test-security-allowlist.R",
    "test-security.R"
  )
  for (file in files) {
    source(
      test_path("..", "..", "tools", "ci", "security-audit", file),
      local = TRUE,
      encoding = "UTF-8",
      keep.source = TRUE
    )
  }
} else {
  tryInvokeRestart("end_test")
}
