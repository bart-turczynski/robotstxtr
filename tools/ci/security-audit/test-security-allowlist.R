# Offline tests of the OSS Index allow-list and its rules (helper-security.R):
# the rows' format, rules A, B and C, `reported_from`, and the hard-dependency
# closure the live audit queries. Nothing here touches the network or needs a
# credential, and nothing skips.
#
# The T1 cheap gate runs this file alone, as
# `Rscript tools/ci/security-audit/run.R security-allowlist`, so a broken
# allow-list row or rule fails the local gate before a push. fleet-ci's
# `security-audit` job (T2 and T3) runs it too, through
# tests/testthat/test-security.R, ahead of the credentialed audit, which stays
# in test-security.R (design/ci.md, "The dependency audits").

test_that("the OSS Index allow-list is well formed", {
  # No `expect_gt(length(oss_index_allowlist), 0)` here, although this repo
  # has rows. Emptiness is not a malformation: when curl ships a fix, rule B
  # deletes the rows and an empty list is the correct state. The other way
  # round -- rows removed while the advisories are still reported -- rule A
  # catches in the credentialed audit (test-security.R), so a non-empty
  # assertion would guard nothing and would have to be remembered and deleted
  # along with the last row.
  expect_equal(oss_index_allowlist_violations(oss_index_allowlist), character())
})

test_that("the allow-list validator rejects rows that are not decisions", {
  sound <- list(
    id = "CVE-2026-18924",
    package = "curl",
    version_seen = "8.0.0",
    review = as.Date("2026-12-01"),
    reason = paste(
      "A rationale long enough to be an argument rather than a placeholder,",
      "naming the advisory, the exposure assessed and why it is accepted."
    )
  )
  expect_equal(oss_index_allowlist_violations(list(sound)), character())

  broken <- function(field, value) {
    row <- sound
    row[[field]] <- value
    oss_index_allowlist_violations(list(row))
  }

  expect_match(
    broken("id", "GHSA-xxxx"),
    "single CVE identifier",
    fixed = TRUE
  )
  expect_match(broken("package", ""), "single package name", fixed = TRUE)
  expect_match(
    broken("package", NA_character_),
    "single package name",
    fixed = TRUE
  )
  expect_match(
    broken("package", "lib curl"),
    "single package name",
    fixed = TRUE
  )
  expect_match(
    broken("version_seen", "not-a-version"),
    "parseable version",
    fixed = TRUE
  )
  expect_match(
    broken("version_seen", NA_character_),
    "parseable version",
    fixed = TRUE
  )
  expect_match(broken("review", "2026-12-01"), "single Date", fixed = TRUE)
  expect_match(broken("review", as.Date(NA)), "single Date", fixed = TRUE)
  expect_match(
    broken("reason", "unfixable"),
    "too short to be an argument",
    fixed = TRUE
  )

  from <- function(value) broken("reported_from", value)
  expect_identical(from("8.0.0"), character())
  expect_match(from("soon"), "`reported_from` is not a parseable", fixed = TRUE)
  expect_match(
    from(NA_character_),
    "`reported_from` is not a parseable",
    fixed = TRUE
  )
  expect_match(
    from("8.0.1"),
    "`reported_from` is later than `version_seen`",
    fixed = TRUE
  )

  expect_match(
    oss_index_allowlist_violations(list(sound[-5])),
    "missing field(s): reason",
    fixed = TRUE
  )
  expect_match(
    oss_index_allowlist_violations(list(c(sound, list(owner = "me")))),
    "unknown field(s): owner",
    fixed = TRUE
  )
  expect_match(
    oss_index_allowlist_violations(list(sound, sound)),
    "duplicate allow-list row",
    fixed = TRUE
  )
})

test_that("the fixture row is itself well formed", {
  expect_equal(
    oss_index_allowlist_violations(list(oss_index_fixture_row("CVE-2026-1"))),
    character()
  )
})

test_that("rules A and B pass every allow-listed advisory as reported", {
  field <- function(name) {
    vapply(oss_index_allowlist, function(row) row[[name]], character(1))
  }
  found <- data.frame(
    package = field("package"),
    version = field("version_seen"),
    id = field("id")
  )
  expect_equal(
    oss_index_rule_findings(found, oss_index_allowlist),
    list(unexpected = character(), stale = character())
  )
})

test_that("rules A and B report unexpected and stale advisories", {
  rows <- list(
    oss_index_fixture_row("CVE-2026-18924"),
    oss_index_fixture_row("CVE-2026-3783")
  )
  found <- data.frame(
    package = "curl",
    version = "8.1.0",
    id = c("CVE-2026-18924", "CVE-2026-99999")
  )
  findings <- oss_index_rule_findings(found, rows)
  expect_equal(findings$unexpected, "curl CVE-2026-99999")
  expect_equal(findings$stale, "curl CVE-2026-3783")

  # An audit that reported nothing leaves every row stale.
  none <- data.frame(
    package = character(),
    version = character(),
    id = character()
  )
  findings <- oss_index_rule_findings(none, rows)
  expect_equal(findings$unexpected, character())
  expect_equal(
    findings$stale,
    c("curl CVE-2026-18924", "curl CVE-2026-3783")
  )
})

test_that("a row with `reported_from` applies from that version on", {
  every <- oss_index_fixture_row("CVE-2026-18924")
  later <- c(
    oss_index_fixture_row("CVE-2026-87863"),
    list(reported_from = "8.2.0")
  )
  rows <- list(every, later)
  findings <- function(version, ids) {
    audit <- data.frame(package = c("curl", "rurl"), version = c(version, "9"))
    found <- data.frame(
      package = rep("curl", length(ids)),
      version = rep(version, length(ids)),
      id = ids
    )
    oss_index_rule_findings(found, oss_index_rows_at(rows, audit))
  }
  clean <- list(unexpected = character(), stale = character())
  both <- c("CVE-2026-18924", "CVE-2026-87863")

  # Below the boundary the advisory is not reported, and the row is not stale.
  expect_identical(findings("8.1.0", "CVE-2026-18924"), clean)
  # From the boundary on, compared as versions and not as text, it is covered.
  expect_identical(findings("8.2.0", both), clean)
  expect_identical(findings("8.10.0", both), clean)

  # Rule A still holds below the boundary: the row excuses nothing there.
  expect_identical(
    findings("8.1.0", both),
    list(unexpected = "curl CVE-2026-87863", stale = character())
  )
  # Rule B still holds from the boundary on, and for every other row always.
  expect_identical(
    findings("8.2.0", "CVE-2026-18924"),
    list(unexpected = character(), stale = "curl CVE-2026-87863")
  )
  expect_identical(
    findings("8.1.0", character()),
    list(unexpected = character(), stale = "curl CVE-2026-18924")
  )

  # An audit that does not say which curl it read leaves the row in.
  absent <- data.frame(package = "rurl", version = "9")
  unversioned <- data.frame(package = "curl", version = NA_character_)
  expect_identical(oss_index_rows_at(rows, absent), rows)
  expect_identical(oss_index_rows_at(rows, unversioned), rows)
})

test_that("the live rows' `reported_from` split the audit by curl version", {
  # The live rows, not fixtures: helper-security.R's WHICH curl table. A row
  # that loses its `reported_from` fails here, offline, and not only in the
  # credentialed audit at an older curl, as a stale row. The counts are the
  # whole live list: a row added, removed under rule B or re-dated changes
  # them on purpose, and this test makes someone record that decision here.
  ids <- function(rows) vapply(rows, function(row) row$id, character(1))
  dropped_at <- function(version) {
    audit <- data.frame(package = "curl", version = version)
    kept <- oss_index_rows_at(oss_index_allowlist, audit)
    list(
      kept = length(kept),
      dropped = sort(
        setdiff(ids(oss_index_allowlist), ids(kept)),
        method = "radix"
      )
    )
  }

  expect_equal(
    dropped_at("8.1.0"),
    list(kept = 7L, dropped = c("CVE-2026-125700", "CVE-2026-87863"))
  )
  expect_equal(
    dropped_at("8.2.0"),
    list(kept = 8L, dropped = "CVE-2026-125700")
  )
  expect_equal(dropped_at("8.3.0"), list(kept = 9L, dropped = character()))
})

test_that("a row covers its advisory in its own package only", {
  rows <- list(oss_index_fixture_row("CVE-2026-18924"))
  found <- data.frame(
    package = "otherbinding",
    version = "1.0.0",
    id = "CVE-2026-18924"
  )
  findings <- oss_index_rule_findings(found, rows)
  expect_equal(findings$unexpected, "otherbinding CVE-2026-18924")
  expect_equal(findings$stale, "curl CVE-2026-18924")

  # A reported advisory with no package names nothing a row could cover.
  found$package <- NA_character_
  findings <- oss_index_rule_findings(found, rows)
  expect_equal(findings$unexpected, "NA CVE-2026-18924")
  expect_equal(findings$stale, "curl CVE-2026-18924")

  # Not even a row whose package or id is the string "NA".
  literal <- list(
    oss_index_fixture_row("CVE-2026-18924", "NA"),
    oss_index_fixture_row("NA", "curl")
  )
  found <- data.frame(
    package = c(NA, "curl"),
    version = "8.1.0",
    id = c("CVE-2026-18924", NA)
  )
  findings <- oss_index_rule_findings(found, literal)
  expect_equal(findings$unexpected, c("NA CVE-2026-18924", "curl NA"))
  expect_equal(findings$stale, c("NA CVE-2026-18924", "curl NA"))

  # A malformed row covers nothing and is stale as NA.
  malformed <- list(oss_index_fixture_row("CVE-2026-18924", NA_character_))
  findings <- oss_index_rule_findings(found[1, ], malformed)
  expect_equal(findings$unexpected, "NA CVE-2026-18924")
  expect_equal(findings$stale, NA_character_)
})

test_that("one advisory allow-listed for two packages is two decisions", {
  rows <- list(
    oss_index_fixture_row("CVE-2026-18924", "curl"),
    oss_index_fixture_row("CVE-2026-18924", "otherbinding")
  )
  found <- data.frame(
    package = c("curl", "otherbinding"),
    version = "8.1.0",
    id = "CVE-2026-18924"
  )
  expect_equal(oss_index_allowlist_violations(rows), character())
  expect_equal(
    oss_index_rule_findings(found, rows),
    list(unexpected = character(), stale = character())
  )

  expect_match(
    oss_index_allowlist_violations(rows[c(1, 1)]),
    "duplicate allow-list row(s): curl CVE-2026-18924",
    fixed = TRUE
  )
})

test_that("rule C warns on drift and never fails", {
  row <- list(oss_index_fixture_row("CVE-2026-18924"))
  before_review <- as.Date("2026-11-30")
  at <- function(version) {
    data.frame(package = "curl", version = version, id = "CVE-2026-18924")
  }

  expect_silent(oss_index_warn_drift(at("8.1.0"), row, before_review))
  expect_silent(oss_index_warn_drift(at(NA_character_), row, before_review))
  expect_warning(
    oss_index_warn_drift(at("8.2.0"), row, before_review),
    "was written against curl 8.1.0; the audit now reports 8.2.0",
    fixed = TRUE
  )
  expect_warning(
    oss_index_warn_drift(at("8.1.0"), row, as.Date("2026-12-02")),
    "is past its 2026-12-01 review date",
    fixed = TRUE
  )

  # Another package reporting the same advisory at a later version is not
  # drift in this row.
  other <- data.frame(
    package = c("otherbinding", "curl"),
    version = c("9.0.0", "8.1.0"),
    id = "CVE-2026-18924"
  )
  expect_silent(oss_index_warn_drift(other, row, before_review))
})

# A fixture shaped like `installed.packages()`: robotstxtr imports ssrfr,
# ssrfr imports curl and links a header-only package, and robotstxtr also
# depends on a base package. It is the shape of the real closure since
# 0b78b5d, in which curl is reachable only through ssrfr. httr2 and openssl
# are installed but unreachable, as they are once robotstxtr dropped httr2;
# `root_imports` sets the installed robotstxtr's Imports, to model an
# installed build older than the source.
oss_index_fixture_db <- function(drop = character(), root_imports = "ssrfr") {
  rows <- list(
    c("robotstxtr", "0.0.0.9000", NA, "R (>= 4.1), utils", root_imports, NA),
    c("ssrfr", "1.0.0.9001", NA, NA, "curl (>= 7.0.0)", "hdronly"),
    c("httr2", "1.3.0", NA, NA, "curl, openssl", NA),
    c("curl", "8.1.0", NA, NA, NA, NA),
    c("openssl", "2.4.2", NA, NA, NA, NA),
    c("hdronly", "1.2.3", NA, NA, NA, NA),
    c("utils", "4.6.2", "base", NA, NA, NA)
  )
  db <- do.call(rbind, rows)
  colnames(db) <- c(
    "Package",
    "Version",
    "Priority",
    "Depends",
    "Imports",
    "LinkingTo"
  )
  rownames(db) <- db[, "Package"]
  db[!rownames(db) %in% drop, , drop = FALSE]
}

# robotstxtr's DESCRIPTION as read.dcf() returns it: one row, no Priority.
oss_index_fixture_description <- function() {
  db <- oss_index_fixture_db()
  db["robotstxtr", c("Package", "Depends", "Imports"), drop = FALSE]
}

test_that("the audit targets are the installed hard-dependency closure", {
  description <- oss_index_fixture_description()
  targets <- oss_index_audit_targets(description, db = oss_index_fixture_db())

  # curl is two hops away, through a package CRAN does not serve. The
  # expansion has to be recursive and has to read the installed db.
  expect_equal(
    targets[order(targets$package), ],
    data.frame(
      package = c("curl", "hdronly", "ssrfr"),
      version = c("8.1.0", "1.2.3", "1.0.0.9001"),
      stringsAsFactors = FALSE
    ),
    ignore_attr = "row.names"
  )

  # Base packages and R itself are not audited.
  expect_false(any(c("utils", "R", "robotstxtr") %in% targets$package))

  # What a CRAN-only `available.packages()` amounted to: a db that cannot
  # expand ssrfr. ssrfr is still named, as a direct import, but nothing it
  # imports is, and it is reported as not installed rather than dropped.
  blind <- oss_index_audit_targets(
    description,
    db = oss_index_fixture_db(drop = "ssrfr")
  )
  expect_false("curl" %in% blind$package)
  expect_equal(blind$package[is.na(blind$version)], "ssrfr")

  # The root's own dependencies come from the DESCRIPTION, never from an
  # installed robotstxtr, which may be an older build: one still importing
  # httr2 reaches curl by the old path and leaves ssrfr unaudited.
  stale <- oss_index_audit_targets(
    description,
    db = oss_index_fixture_db(root_imports = "httr2")
  )
  expect_equal(sort(stale$package), c("curl", "hdronly", "ssrfr"))

  # A DESCRIPTION that names no package is an error, not an empty closure.
  db <- oss_index_fixture_db()
  expect_error(
    oss_index_audit_targets(description[, "Imports", drop = FALSE], db = db),
    "single package",
    fixed = TRUE
  )
  expect_error(
    oss_index_audit_targets(description[0, , drop = FALSE], db = db),
    "single package",
    fixed = TRUE
  )
})

test_that("the coverage check names every package the audit did not see", {
  targets <- oss_index_audit_targets(
    oss_index_fixture_description(),
    db = oss_index_fixture_db()
  )
  curl_row <- list(list(package = "curl"))
  audit <- function(package, version = rep("1", length(package))) {
    data.frame(package = package, version = version, stringsAsFactors = FALSE)
  }
  complete <- audit(c("ssrfr", "hdronly", "curl"))

  expect_equal(oss_index_unaudited(complete, targets, curl_row), character())
  # The shape of this ticket: curl absent from the audit while allow-list
  # rows name it.
  expect_equal(
    oss_index_unaudited(audit(c("ssrfr", "hdronly")), targets, curl_row),
    "curl"
  )
  # An allow-listed package outside the closure is reported too, so a row can
  # never be kept alive, or retired, by an audit that never looked.
  expect_equal(
    oss_index_unaudited(complete, targets, list(list(package = "openssl"))),
    "openssl"
  )
  # A row with no version was not checked against any advisory range.
  expect_equal(
    oss_index_unaudited(
      audit(c("ssrfr", "hdronly", "curl"), c("1", "1", NA)),
      targets,
      curl_row
    ),
    "curl"
  )
})
