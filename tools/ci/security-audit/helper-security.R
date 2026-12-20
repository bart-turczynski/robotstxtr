# Allow-list and helpers for the OSS Index dependency audit in
# test-security.R. The list lives here rather than in a test file because two
# files read it: test-security-allowlist.R, the offline tests the T1 cheap
# gate and `security-audit` run, and test-security.R, the network audit itself.
#
# Narrowing the audit to hard dependencies cleared five of the seven repos in
# this fleet. It does NOT clear robotstxtr: `curl` is a genuine hard
# dependency here, reached through ssrfr (which is why the audit's input is
# resolved from the installed library: see oss_index_audit_targets()).
# Sonatype matches the R package's version number against libcurl's affected
# ranges, so no available version clears the advisories below and no local
# change makes the audit clean.
#
# WHICH curl. The audit reads the installed curl, and that differs by place:
# CI's `security-audit` job installs from the dated CRAN snapshot its image
# froze (fleet-ci's pin), which lags CRAN, and a developer's library may hold
# CRAN's current release. Measured 2026-12-13 (ROBO-qvtkjuun):
#
#     curl 8.1.0 (CI's snapshot, 2026-10-28)   7 advisories
#     curl 8.2.0                               those and CVE-2026-87863
#     curl 8.3.0 (CRAN's current release)      those and CVE-2026-125700
#
# A row for an advisory that starts at a later curl carries `reported_from`,
# the first version of its package Sonatype reports it on. Below that version
# the row does not apply: oss_index_rows_at() leaves it out before rules A and
# B run, so it is not stale there, and it excuses nothing there either. From
# that version on it is an ordinary row, and stale once it is not reported.
# Set it only from a measurement on both sides of the boundary.
#
# Most reasons cite the CVE's section in seor's
# design/oss-index-advisories.md, which holds the libcurl facts shared across
# the fleet (weakness, affected range, prerequisites, why R's curl can or
# cannot reach it); one with no section there cites curl.se. Each argues only
# robotstxtr's own route to curl (SEOR-syhraigk).
# Suppressing the whole gate to get past them would retire it for every OTHER
# dependency too, so each advisory is allow-listed BY PACKAGE AND ID with the
# reason it is permitted (ROBO-oykjiyjj, deciding SEOR-feqgnbwt route (a)).
#
# Three rules keep the list honest. test-security.R enforces them against the
# live audit, and test-security-allowlist.R tests them offline. Each matches
# a row to a reported advisory on the pair (`package`, `id`), never on the id
# alone, so a row covers its CVE in its own package and nowhere else:
#
#   A  UNEXPECTED  an advisory reported and not allow-listed FAILS. This is
#                  the gate still doing its job: a new vulnerability in ssrfr,
#                  rurl or anything else stops the push.
#   B  STALE       an allow-listed advisory NO LONGER reported FAILS. An
#                  allow-list may not over-permit; a row that has outlived its
#                  justification is deleted, not left to widen the exemption
#                  silently. Same rule as C0 in rurl's tools/curl-zero-gate.R.
#   C  DRIFT       past its review date, or audited at a package version later
#                  than `version_seen`, a row WARNS. Deliberately not a
#                  failure: a calendar date that turns every push red is how a
#                  gate teaches people to reach for --no-verify. The warning
#                  is visible in the testthat summary and in CI logs.
#
# Adding a row is a decision, not a formality. Rule B is what keeps it one.

oss_index_allowlist <- list(
  list(
    id = "CVE-2026-18924",
    package = "curl",
    version_seen = "8.3.0",
    review = as.Date("2027-03-01"),
    reason = paste(
      "libcurl facts: seor design/oss-index-advisories.md#cve-2026-18924.",
      "robotstxtr fetches only through ssrfr's transport; like any R caller",
      "that route cannot set CURLMOPT_PUSHFUNCTION, so server push stays",
      "off. Re-check the record's two curl calls before renewing this row."
    )
  ),
  list(
    id = "CVE-2026-3783",
    package = "curl",
    version_seen = "8.3.0",
    review = as.Date("2027-03-01"),
    reason = paste(
      "libcurl facts: seor design/oss-index-advisories.md#cve-2026-3783.",
      "ssrfr's transport sets followlocation = 0L, so libcurl follows no",
      "redirect itself, and robotstxtr sends no Authorization header at",
      "all: acquire_robots()",
      "prepares every chain with an empty request plan, R/ exposes no",
      "credential argument, and ssrfr's transport sets netrc = 0L, so the",
      ".netrc precondition is off even under options(netrc =)",
      "(ROBO-jbralthm). Re-check with `grep -rn",
      "'req_auth\\|httpauth\\|userpwd\\|username\\|password\\|req_headers'",
      "R/` (no hits) and `grep -n 'request = list()' R/acquire.R` (one hit)",
      "before renewing this row."
    )
  ),
  list(
    id = "CVE-2026-86410",
    package = "curl",
    version_seen = "8.3.0",
    review = as.Date("2027-03-01"),
    reason = paste(
      "libcurl facts: seor design/oss-index-advisories.md#cve-2026-86410.",
      "robotstxtr never runs the curl tool and requests http/https only.",
      "Re-check before renewing this row: `grep -rn",
      "'system2\\|system(\\|processx' R/` (no hits), `grep -n 'https?://'",
      "R/robots_origin.R` (the scheme guard), `grep -n 'allow_schemes'",
      "R/acquire.R` (no hits: the policy keeps ssrfr's http/https default,",
      "which refuses any other redirect target as \"scheme\") and `grep -n",
      "'ssrf_prepare_hop' R/acquire.R` (one hit: every hop, redirects",
      "included, is checked by ssrfr)."
    )
  ),
  list(
    id = "CVE-2026-86414",
    package = "curl",
    version_seen = "8.3.0",
    review = as.Date("2027-03-01"),
    reason = paste(
      "libcurl facts: seor design/oss-index-advisories.md#cve-2026-86414.",
      "robotstxtr uses no proxy and holds no origin credentials to leak:",
      "ssrfr's transport sets proxy = \"\" and noproxy = \"*\" whatever the",
      "environment says, and netrc = 0L; robots_origin() drops the caller's",
      "URL userinfo; R/ sets no auth option. A redirect Location carrying",
      "userinfo is refused as \"userinfo\". Re-check with the two greps in",
      "the CVE-2026-3783 row and ssrfr's R/transport.R options before",
      "renewing this row."
    )
  ),
  list(
    id = "CVE-2026-87865",
    package = "curl",
    version_seen = "8.3.0",
    review = as.Date("2027-03-01"),
    reason = paste(
      "libcurl facts: seor design/oss-index-advisories.md#cve-2026-87865.",
      "robotstxtr makes no SFTP or SCP request and sets no SSH option.",
      "Re-check with `grep -rni 'ssh' R/` (no hits) and the scheme greps",
      "(https?://, allow_schemes, ssrf_prepare_hop) in the CVE-2026-86410",
      "row before renewing this row."
    )
  ),
  list(
    id = "CVE-2026-87864",
    package = "curl",
    version_seen = "8.3.0",
    review = as.Date("2027-03-01"),
    reason = paste(
      "libcurl facts: seor design/oss-index-advisories.md#cve-2026-87864.",
      "robotstxtr makes no IMAP request, uploads nothing and never sets",
      "crlf. Re-check with `grep -rniE 'crlf *=|imap' R/` and `grep -rniE",
      "'upload|readfunction|postfield' R/` (no hits each) and the scheme",
      "greps (https?://, allow_schemes, ssrf_prepare_hop) in the",
      "CVE-2026-86410 row before renewing this row."
    )
  ),
  list(
    id = "CVE-2026-87863",
    package = "curl",
    reported_from = "8.2.0",
    version_seen = "8.3.0",
    review = as.Date("2027-03-01"),
    reason = paste(
      "libcurl facts: seor design/oss-index-advisories.md#cve-2026-87863.",
      "The flaw needs an HSTS cache file (CURLOPT_HSTS), which libcurl",
      "never writes by default. robotstxtr reaches curl only through",
      "ssrfr's transport, which lists hsts and hsts_ctrl among the options",
      "it never sets (R/transport.R) and builds each handle from its fixed",
      "options, the policy and the request plan, with no pass-through of",
      "caller curl options. robotstxtr sets no HSTS option, calls no curl",
      "function, and hands ssrfr only policy fields and an empty request",
      "plan; R curl 8.3.0's handle.c sets no HSTS option either. Re-check",
      "with `grep -rni 'hsts' R/` and `grep -rn 'curl::' R/` (no hits",
      "each), the `request = list()` grep in the CVE-2026-3783 row, and",
      "ssrfr's R/transport.R options before renewing this row."
    )
  ),
  list(
    id = "CVE-2026-111482",
    package = "curl",
    version_seen = "8.3.0",
    review = as.Date("2027-03-01"),
    reason = paste(
      "libcurl facts: https://curl.se/docs/CVE-2026-111482.html. A prefix",
      "match in the known hosts file picks the wrong SSH host-key type; it",
      "concerns only SFTP and SCP transfers with libssh2. robotstxtr makes",
      "neither and sets no SSH option, and ssrfr's transport limits every",
      "fetch, redirects included, to http,https (R/transport.R). Re-check",
      "with `grep -rni 'ssh' R/` (no hits), the scheme greps (https?://,",
      "allow_schemes, ssrf_prepare_hop) in the CVE-2026-86410 row, and",
      "ssrfr's R/transport.R before renewing this row."
    )
  ),
  list(
    id = "CVE-2026-125700",
    package = "curl",
    reported_from = "8.3.0",
    version_seen = "8.3.0",
    review = as.Date("2027-03-01"),
    reason = paste(
      "libcurl facts: https://curl.se/docs/CVE-2026-125700.html. The",
      "use-after-free needs a mail sent over SMTP or IMAP with",
      "CURLOPT_MIMEPOST and then curl_easy_duphandle(). robotstxtr sends no",
      "mail, and ssrfr's transport limits every fetch to http,https",
      "(R/transport.R) and makes a new handle for each attempt",
      "(R/dependencies.R); R curl 8.3.0's sources call neither the MIME API",
      "nor curl_easy_duphandle(). Re-check with `grep -rniE 'smtp|imap' R/`",
      "(no hits), those two ssrfr files, and curl's src/ for duphandle",
      "before renewing this row."
    )
  )
)

# The fields every allow-list row carries, in the order they are documented.
oss_index_allowlist_fields <- c(
  "id",
  "package",
  "version_seen",
  "review",
  "reason"
)

# The field a row may also carry: the first version of `package` the advisory
# is reported on (the header, "WHICH curl").
oss_index_allowlist_optional <- "reported_from"

# A well-formed allow-list row for the offline tests, which must not depend on
# what the live list happens to hold.
oss_index_fixture_row <- function(id, package = "curl") {
  list(
    id = id,
    package = package,
    version_seen = "8.1.0",
    review = as.Date("2026-12-01"),
    reason = paste(
      "A fixture rationale long enough to be an argument rather than a",
      "placeholder, so that the validator accepts the row."
    )
  )
}

# Whether `x` is one version string. package_version(NA) parses, so NA is
# refused before it is tried.
oss_index_is_version <- function(x) {
  is.character(x) &&
    length(x) == 1L &&
    !is.na(x) &&
    tryCatch(
      {
        package_version(x)
        TRUE
      },
      error = function(e) FALSE,
      warning = function(w) FALSE
    )
}

# Problems with a set of allow-list rows, as a character vector; empty when the
# set is well formed. Written as a function returning findings rather than as a
# block of expectations so that it can be exercised against fixtures: a loop of
# expectations over `oss_index_allowlist` only ever tests the rows that happen
# to be live, and would assert nothing at all once the curl rows above are
# retired under rule B. The fixtures in test-security-allowlist.R prove each
# check fires.
oss_index_allowlist_violations <- function(rows) {
  out <- character()

  for (i in seq_along(rows)) {
    row <- rows[[i]]
    label <- sprintf("row %d", i)

    absent <- setdiff(oss_index_allowlist_fields, names(row))
    unknown <- setdiff(
      names(row),
      c(oss_index_allowlist_fields, oss_index_allowlist_optional)
    )
    if (length(absent) > 0) {
      out <- c(
        out,
        sprintf("%s: missing field(s): %s", label, toString(absent))
      )
    }
    if (length(unknown) > 0) {
      out <- c(
        out,
        sprintf("%s: unknown field(s): %s", label, toString(unknown))
      )
    }
    if (length(absent) > 0) {
      next
    }

    label <- sprintf("row %d (%s)", i, paste(row$id, collapse = " "))
    if (
      !is.character(row$id) ||
        length(row$id) != 1L ||
        !grepl("^CVE-[0-9]{4}-[0-9]+$", row$id)
    ) {
      out <- c(out, sprintf("%s: `id` is not a single CVE identifier", label))
    }
    if (!oss_index_is_package_name(row$package)) {
      out <- c(
        out,
        sprintf("%s: `package` is not a single package name", label)
      )
    }
    if (!oss_index_is_version(row$version_seen)) {
      out <- c(
        out,
        sprintf("%s: `version_seen` is not a parseable version", label)
      )
    }
    if ("reported_from" %in% names(row)) {
      if (!oss_index_is_version(row$reported_from)) {
        out <- c(
          out,
          sprintf("%s: `reported_from` is not a parseable version", label)
        )
      } else if (
        oss_index_is_version(row$version_seen) &&
          package_version(row$reported_from) > package_version(row$version_seen)
      ) {
        # The row would claim a start nobody has measured.
        out <- c(
          out,
          sprintf("%s: `reported_from` is later than `version_seen`", label)
        )
      }
    }
    if (
      !inherits(row$review, "Date") ||
        length(row$review) != 1L ||
        anyNA(row$review)
    ) {
      out <- c(out, sprintf("%s: `review` is not a single Date", label))
    }
    # A reason long enough to be an argument rather than a placeholder.
    if (
      !is.character(row$reason) ||
        length(row$reason) != 1L ||
        nchar(row$reason) <= 80
    ) {
      out <- c(
        out,
        sprintf("%s: `reason` is missing or too short to be an argument", label)
      )
    }
  }

  duplicates <- oss_index_allowlist_duplicates(rows)
  if (length(duplicates) > 0) {
    out <- c(
      out,
      sprintf("duplicate allow-list row(s): %s", toString(duplicates))
    )
  }

  out
}

# An advisory is keyed by the pair (package, id), never by id alone: a row
# argues one package's exposure, so the same CVE reported against a second
# package (another libcurl binding, say) needs a row of its own
# (SEOR-hzjslawq). A space appears in neither a package name nor a CVE id.
oss_index_key <- function(package, id) {
  paste(package, id)
}

# A single R package name: no NA, and no space for the key to trip on.
oss_index_is_package_name <- function(x) {
  is.character(x) &&
    length(x) == 1L &&
    !is.na(x) &&
    grepl("^[A-Za-z][A-Za-z0-9.]*$", x)
}

# An allow-list row's key, or NA for a row whose `package` or `id` is
# malformed; the validator reports such a row.
oss_index_row_key <- function(row) {
  id_ok <- is.character(row$id) && length(row$id) == 1L && !is.na(row$id)
  if (id_ok && oss_index_is_package_name(row$package)) {
    oss_index_key(row$package, row$id)
  } else {
    NA_character_
  }
}

# The keys that more than one allow-list row carries.
oss_index_allowlist_duplicates <- function(rows) {
  keys <- vapply(rows, oss_index_row_key, character(1))
  unique(keys[duplicated(keys) & !is.na(keys)])
}

# The rows of `rows` that apply to the versions in `audit`, a data frame with
# `package` and `version` such as guide_audit() returns: all but those whose
# `reported_from` is later than the audited version of their package. A
# package the audit does not cover, or covers with no version, leaves its rows
# in, where oss_index_unaudited() and rule B report them.
oss_index_rows_at <- function(rows, audit) {
  applies <- function(row) {
    if (is.null(row$reported_from)) {
      return(TRUE)
    }
    version <- audit$version[which(audit$package == row$package)]
    version <- version[!is.na(version)]
    length(version) == 0L ||
      any(package_version(version) >= package_version(row$reported_from))
  }
  Filter(applies, rows)
}

# Rules A and B of the header, as findings rather than expectations, so that
# they can be exercised against fixtures. `found` is shaped like
# oss_index_reported(), `rows` like `oss_index_allowlist`. Returns the keys
# reported and not allow-listed (`unexpected`, rule A) and the keys
# allow-listed and not reported (`stale`, rule B), each sorted. A reported
# advisory with a missing package or id matches no row, even one whose
# package or id is the string "NA"; a malformed row is stale as NA.
oss_index_rule_findings <- function(found, rows) {
  allowed <- vapply(rows, oss_index_row_key, character(1))
  reported <- oss_index_key(found$package, found$id)
  known <- !is.na(found$package) & !is.na(found$id)
  # Radix sorting is in C-locale order, so findings read the same everywhere.
  list(
    unexpected = sort(
      unique(reported[!(known & reported %in% allowed)]),
      method = "radix"
    ),
    stale = sort(
      setdiff(allowed, reported[known]),
      na.last = TRUE,
      method = "radix"
    )
  )
}

# Rule C of the header: a row past its review date, or reported at a version
# later than `version_seen`, warns. Never fails. A reported version that is
# missing is no evidence of drift, so it neither warns nor errors.
oss_index_warn_drift <- function(found, rows, today = Sys.Date()) {
  for (row in rows) {
    if (today > row$review) {
      warning(
        sprintf(
          "OSS Index allow-list row %s is past its %s review date.",
          row$id,
          format(row$review)
        ),
        call. = FALSE
      )
    }
    hit <- found[which(found$package == row$package & found$id == row$id), ]
    if (
      nrow(hit) > 0 &&
        !is.na(hit$version[1]) &&
        package_version(hit$version[1]) > package_version(row$version_seen)
    ) {
      warning(
        sprintf(
          paste(
            "OSS Index allow-list row %s was written against %s %s;",
            "the audit now reports %s. Re-read the advisory."
          ),
          row$id,
          row$package,
          row$version_seen,
          hit$version[1]
        ),
        call. = FALSE
      )
    }
  }
  invisible(NULL)
}

# What the audit queries: the recursive Depends + Imports + LinkingTo closure
# of the package `description` describes, resolved against `db`, without base
# packages, one row per package with its version. LinkingTo is followed at
# every level, the root's included (so header-only packages such as cpp11 are
# audited too); oysteR's audit_description() took only Depends and Imports
# from the root and added LinkingTo below it.
#
# `description` is the package's DESCRIPTION as read.dcf() returns it. Its row
# goes ahead of `db`'s and only the first of duplicate rows is kept, so the
# root's own dependencies are the DESCRIPTION's. The duplicates are dropped
# here: current R's package_dependencies() keeps the first row itself, but
# R 4.1.3's uses every duplicate (ROBO-obxdzade). An
# installed robotstxtr can be an older build (one still importing httr2
# reaches curl by the old path and never audits ssrfr).
#
# `db` is `installed.packages()` in the live test, not CRAN's
# `available.packages()`. oysteR's audit_description() expands dependencies
# with `tools::package_dependencies()` and no `db`, which means the CRAN
# index. ssrfr is not on CRAN (DESCRIPTION reaches it through Remotes), so
# that expansion stops at ssrfr and never sees curl, pslr or raddr. Once
# httr2 was dropped (0b78b5d) that took curl out of the audit, and rule B
# failed on all six curl rows then listed above, for an audit that had stopped
# looking (ROBO-jvcpjstv). The installed library is what the user's robotstxtr
# actually loads, and it needs no network.
#
# A package the closure names but `db` lacks keeps its row with an NA
# version, so the caller can fail on it instead of auditing less silently.
oss_index_audit_targets <- function(description, db) {
  if (
    nrow(description) != 1L ||
      !"Package" %in% colnames(description) ||
      is.na(description[1L, "Package"])
  ) {
    stop(
      "`description` must be one DESCRIPTION row naming a single package.",
      call. = FALSE
    )
  }
  pkg <- unname(description[1L, "Package"])
  fields <- c(
    "Package",
    "Version",
    "Priority",
    "Depends",
    "Imports",
    "LinkingTo"
  )
  root <- matrix(
    NA_character_,
    nrow = 1L,
    ncol = length(fields),
    dimnames = list(pkg, fields)
  )
  given <- intersect(fields, colnames(description))
  root[1L, given] <- description[1L, given]
  db <- rbind(root, db[, fields, drop = FALSE])
  db <- db[!duplicated(db[, "Package"]), , drop = FALSE]

  priority <- db[, "Priority"]
  base_pkgs <- rownames(db)[!is.na(priority) & priority == "base"]
  closure <- tools::package_dependencies(
    pkg,
    db = db,
    which = c("Depends", "Imports", "LinkingTo"),
    recursive = TRUE
  )[[1]]
  deps <- sort(setdiff(unique(closure), base_pkgs))
  data.frame(
    package = deps,
    version = unname(db[match(deps, rownames(db)), "Version"]),
    stringsAsFactors = FALSE
  )
}

# Packages the audit should have checked and did not: every target, and every
# package an allow-list row names, that is absent from `audit$package` or
# present only with an NA version (a purl with no version matches no advisory
# range). Run it before rules A and B: a package missing from the audit
# satisfies rule A vacuously and fails rule B for the wrong reason, which is
# how this file came to report six live advisories as stale.
#
# What it does not catch: guide_audit() (helper-guide.R), like the
# oysteR::audit() it replaced, builds `audit$package` from the packages it is
# given, so against the live audit the targets half cannot fail. The live
# check is the allow-list half (an allow-listed package that dropped out of
# the closure); that the closure itself is complete rests on
# oss_index_audit_targets() and its fixtures.
oss_index_unaudited <- function(audit, targets, allowlist) {
  wanted <- unique(c(
    targets$package,
    vapply(allowlist, function(row) row$package, character(1))
  ))
  seen <- as.character(audit$package)[!is.na(audit$version)]
  setdiff(wanted, seen)
}

# Flatten a guide_audit() result (helper-guide.R; the shape oysteR::audit()
# returned) to one row per reported advisory. The `vulnerabilities` column is
# a list of per-package lists, empty for a clean package, so the
# zero-advisory case has to survive unlist().
oss_index_reported <- function(audit) {
  ids <- lapply(audit$vulnerabilities, function(v) {
    if (length(v) == 0) {
      return(character())
    }
    vapply(v, function(x) as.character(x$id), character(1))
  })
  data.frame(
    package = rep(as.character(audit$package), lengths(ids)),
    version = rep(as.character(audit$version), lengths(ids)),
    id = as.character(unlist(ids, use.names = FALSE)),
    stringsAsFactors = FALSE
  )
}
