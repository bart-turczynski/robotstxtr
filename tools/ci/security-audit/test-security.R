# OSS Index dependency vulnerability audit (Sonatype Guide).
#
# `guide_audit()` (helper-guide.R) checks robotstxtr's installed
# hard-dependency closure against Sonatype Guide's OSS Index compatibility
# endpoint. Until SEOR-xrxmvpnd this file called `oysteR::audit()`, whose CRAN
# release (0.1.4) is fixed to the OSS Index endpoint Sonatype shuts down on
# 2026-12-31; guide_audit() takes the same packages and versions and returns
# the same shape. It is a network test that requires the credentials
# OSSINDEX_USER / OSSINDEX_TOKEN (a Guide personal access token): the API
# rejects unauthenticated requests with HTTP 401.
#
# Scope: hard dependencies only -- the recursive `Depends` + `Imports` +
# `LinkingTo` closure (LinkingTo at every level, the root's included), never
# `Suggests`.
#
# The audit once ran through `oysteR::expect_secure()`, which audits
# `Suggests` as well, and that drags in the recursive dependency trees of the
# dev tooling -- including oysteR's own. A vulnerability in the auditor is not
# a vulnerability in what robotstxtr makes users install, and a package's
# security posture is the latter. Measured 2026-09-10, under the former
# audit_description() scope: 25 packages, the Suggests-inclusive scope 84.
# Measured 2026-11-11, the current scope: 15 packages, curl, pslr, raddr and
# ssrfr among them. Neither `expect_secure()` nor `audit_description()` (nor
# the fleet's guide_audit_description()) is used: each expands dependencies
# against CRAN's index, which does not carry ssrfr, so they stopped auditing
# curl (ROBO-jvcpjstv). oss_index_audit_targets() in helper-security.R
# resolves the closure from the installed library instead.
#
# The allow-list and rules A/B/C live in helper-security.R, next to the data
# they govern. Read that file before adding a row. Their offline tests, and
# the closure's, are in test-security-allowlist.R; this file holds only the
# credentialed audit.
#
# WHERE THIS RUNS, AND WHY THE PRECONDITIONS ARE NOT ALWAYS SKIPS.
#
# In a run by hand (tools/ci/security-audit/run.R) a missing precondition is a
# skip. That is right: a developer without OSS Index credentials is not a
# security regression.
#
# A job that exists to run this audit is different. If it lacks credentials,
# `skip_if()` fires, the job reports success, and nothing has been audited --
# the failure `PUNY-rsxtbbln` records in punycoder. A green job that audited
# nothing is worse than no job, because it answers the question it was never
# asked. So under OSSINDEX_AUDIT_REQUIRED=true every precondition below
# becomes a hard failure with a message naming what is missing.
#
# That job is fleet-ci's T2 `security-audit` (the weekly deep-check schedule,
# or a T3 run). It cannot go green on nothing because it sets
# OSSINDEX_AUDIT_REQUIRED=true (SEOR-fftbjnpl). Everywhere else the flag is
# unset and the preconditions stay skips.
#
# NOTE ON THE PRE-PUSH GATE. Nothing in this file runs on push; the T1 cheap
# gate runs test-security-allowlist.R. The job reaches this file through
# tests/testthat/test-security.R, which is inert unless FLEET_AUDIT_FILTER is
# set (design/ci.md, "The dependency audits").

test_that("hard dependencies report only allow-listed OSS Index advisories", {
  # The dedicated, credentialed audit job. A precondition it cannot meet is a
  # failure there, never a skip -- see the header.
  required <- identical(Sys.getenv("OSSINDEX_AUDIT_REQUIRED"), "true")
  no_credentials <- Sys.getenv("OSSINDEX_USER") == "" ||
    Sys.getenv("OSSINDEX_TOKEN") == ""

  client <- c("curl", "jsonlite")

  if (required) {
    missing <- client[!vapply(client, requireNamespace, NA, quietly = TRUE)]
    if (length(missing) > 0) {
      stop(
        "OSSINDEX_AUDIT_REQUIRED is set but the audit client's packages ",
        "are not installed (",
        toString(missing),
        "), so this job cannot audit anything. Install them or unset the ",
        "flag; do not let the job report success."
      )
    }
    if (no_credentials) {
      stop(
        "OSSINDEX_AUDIT_REQUIRED is set but OSSINDEX_USER / OSSINDEX_TOKEN ",
        "are absent, so Sonatype Guide would reject every request with HTTP ",
        "401 and this job would report success having audited nothing. Add ",
        "both as CI/CD variables (project Settings > CI/CD > Variables) to ",
        "the job that sets the flag."
      )
    }
    # Deliberately no skip_if_offline() on this path: a network the job cannot
    # reach is the same vacuous green as a credential it does not have, so let
    # the audit attempt the call and fail on the transport error.
  } else {
    skip_on_cran()
    for (package in client) {
      skip_if_not_installed(package)
    }
    skip_if_offline()
    skip_if(
      no_credentials,
      "OSS Index credentials (OSSINDEX_USER / OSSINDEX_TOKEN) not set"
    )
  }

  # The closure comes from the installed library, not from CRAN's index: see
  # oss_index_audit_targets() for why audit_description() stopped seeing curl.
  # The root's own dependencies come from the DESCRIPTION system.file() finds:
  # the source tree under devtools::test(), the installed one under
  # R CMD check. Never from installed.packages()' robotstxtr row, which may be
  # an older build.
  targets <- oss_index_audit_targets(
    read.dcf(system.file("DESCRIPTION", package = "robotstxtr")),
    db = utils::installed.packages() # nolint: installed_packages_linter.
  )

  # A hard dependency that is not installed cannot be audited at its version.
  # Fail rather than audit less: that is the vacuous green this file exists to
  # refuse.
  expect_equal(targets$package[is.na(targets$version)], character())
  targets <- targets[!is.na(targets$version), ]

  audit <- guide_audit(targets$package, targets$version)
  found <- oss_index_reported(audit)
  findings <- oss_index_rule_findings(
    found,
    oss_index_rows_at(oss_index_allowlist, audit)
  )

  # An audit that resolved nothing is not a clean audit, and a package an
  # allow-list row names but the audit never queried satisfies rule A
  # vacuously and fails rule B for the wrong reason (ROBO-jvcpjstv). So
  # coverage is checked first, by name. guide_audit() returns a row for each
  # package it is given (it stops when Guide leaves one out), so here the live
  # check is the allow-list half; that the closure itself is complete rests on
  # oss_index_audit_targets() and its fixtures in test-security-allowlist.R.
  expect_gt(nrow(audit), 0)
  expect_equal(
    oss_index_unaudited(audit, targets, oss_index_allowlist),
    character()
  )

  # Rule A -- an advisory reported and not allow-listed.
  expect_equal(findings$unexpected, character())

  # Rule B -- an allow-listed advisory no longer reported. The list may not
  # over-permit, so a row that has outlived its justification fails here. A
  # row whose `reported_from` is later than the audited version is not in
  # force, so it is neither stale here nor an excuse under rule A.
  expect_equal(findings$stale, character())

  # Rule C -- drift warns, never fails. See helper-security.R.
  oss_index_warn_drift(found, oss_index_allowlist)
})
