# Offline projection of the accepted Yandex conformance corpus.
#
# Introduced by ROBO-novczgii (YI6a). This unit ships a compact, byte-pinned,
# provenance-recorded copy of the 564 accepted Yandex conformance cases (and
# the 108 body files they reference) under inst/yandex-corpus/, plus a
# fail-closed offline validator. It adds test data and a validator only, and
# changes neither the Yandex matcher backend nor the public engine schema
# revision.
#
# Everything here is fully offline. No sibling checkout and no network access
# are required at build, test, or install time; the corpus files are consumed
# from the installed package tree (with a dev/testthat source-tree fallback).
#
# The canonical JSON writer (`yandex_corpus_serialize`) is the single
# serializer shared with the offline generator dev/gen-yandex-corpus.R. Sharing
# one writer is what makes the validator's determinism check meaningful: the
# generator emits cases.json with this function, and the validator re-emits the
# parsed records with the very same function and asserts the bytes are equal.

# The allowed value sets, kept as small internal helpers so the validator and
# generator agree on them.
yandex_corpus_crawlers <- function() {
  c("Yandex", "YandexAdditionalBot")
}

yandex_corpus_sources <- function() {
  c("default_allow", "rule_allow", "rule_disallow", "effective_empty_disallow")
}

yandex_corpus_decisions <- function() {
  c("allow", "disallow")
}

# Frozen shape of the shipped projection: the accepted expectations of the
# robotstxtyandex corpus at the pinned revision (contract v2 §1), and the
# distinct bodies they reference. The validator is fail-closed against them.
yandex_corpus_expected_counts <- function() {
  list(cases = 564L, bodies = 108L)
}

# Directory that holds the installed corpus. Prefers the installed package
# tree; falls back to the source tree for dev/testthat runs.
yandex_corpus_dir <- function() {
  installed <- system.file("yandex-corpus", package = "robotstxtr")
  if (nzchar(installed) && dir.exists(installed)) {
    return(installed)
  }
  candidates <- c(
    file.path("inst", "yandex-corpus"),
    file.path("..", "..", "inst", "yandex-corpus"),
    file.path("..", "..", "..", "inst", "yandex-corpus")
  )
  for (cand in candidates) {
    if (dir.exists(cand)) {
      return(normalizePath(cand, winslash = "/"))
    }
  }
  installed
}

# SHA-256 of a single file, lower-case hex, using base `tools::sha256sum`
# (R >= 4.5.0), matching the approach in R/vendor-manifest-verify.R. No
# external package and no system call are required.
yandex_corpus_sha256_file <- function(path) {
  if (!exists("sha256sum", where = asNamespace("tools"), inherits = FALSE)) {
    stop("tools::sha256sum() is required (R >= 4.5.0) to verify files.")
  }
  # Looked up at run time: a literal `tools::sha256sum` reference makes
  # R CMD check warn "Missing or unexported object" on R < 4.5.0.
  sha256sum <- get("sha256sum", envir = asNamespace("tools"))
  digest <- unname(sha256sum(path))
  if (is.na(digest)) {
    stop(sprintf("Could not read file for hashing: %s", path))
  }
  ascii_lower(digest)
}

# Canonicalise a single parsed record into a named list with a fixed key order
# and normalized scalar types. Deterministic serialization depends on this: it
# is the one place that decides key order, integer coercion, the null-versus-
# object shape of `matched_rule`, and the array-ness of `sources`.
yandex_corpus_build_record <- function(rec) {
  expected <- rec[["expected"]]
  matched_rule <- expected[["matched_rule"]]
  if (is.null(matched_rule)) {
    # default_allow: a genuine JSON null, distinct from an object carrying an
    # empty value string (effective_empty_disallow).
    expected_out <- list(
      decision = as.character(expected[["decision"]]),
      source = as.character(expected[["source"]]),
      matched_rule = NULL
    )
  } else {
    expected_out <- list(
      decision = as.character(expected[["decision"]]),
      source = as.character(expected[["source"]]),
      matched_rule = list(
        line = as.integer(matched_rule[["line"]]),
        type = as.character(matched_rule[["type"]]),
        # value is preserved exactly as the upstream string, including "" for
        # effective_empty_disallow.
        value = as.character(matched_rule[["value"]])
      )
    )
  }

  out <- list(
    case_id = as.character(rec[["case_id"]]),
    body_id = as.character(rec[["body_id"]]),
    body_file = as.character(rec[["body_file"]]),
    body_sha256 = as.character(rec[["body_sha256"]]),
    byte_size = as.integer(rec[["byte_size"]]),
    crawler = as.character(rec[["crawler"]]),
    request_target = as.character(rec[["request_target"]]),
    expected = expected_out,
    # I() forces jsonlite to keep this as a JSON array even at length 1.
    sources = I(vapply(rec[["sources"]], as.character, character(1)))
  )

  obs <- rec[["observation_case_ids"]]
  if (!is.null(obs) && length(obs) > 0L) {
    obs_out <- lapply(obs, as.character)
    names(obs_out) <- names(obs)
    out[["observation_case_ids"]] <- obs_out
  }
  out
}

# The single canonical JSON writer. Produces a deterministic, byte-stable
# rendering of the records: stable key order (via build_record), records sorted
# by case_id under a locale-independent radix sort, UTF-8, LF line endings, and
# a final newline. Returns a single character string.
yandex_corpus_serialize <- function(records) {
  if (!requireNamespace("jsonlite", quietly = TRUE)) {
    stop("The 'jsonlite' package is required to serialize the Yandex corpus.")
  }
  canon <- lapply(records, yandex_corpus_build_record)
  case_ids <- vapply(canon, function(r) r[["case_id"]], character(1))
  canon <- canon[order(case_ids, method = "radix")]
  json <- jsonlite::toJSON(canon, auto_unbox = TRUE, null = "null", pretty = 2)
  paste0(json, "\n")
}

#' Read the installed Yandex conformance corpus.
#'
#' Parses cases.json into a structured list of records (one per accepted case).
#' Fully offline; consumes the installed package tree by default.
#'
#' @param dir Corpus directory. Defaults to the installed corpus.
#' @return A list of parsed case records.
#' @keywords internal
#' @noRd
read_yandex_corpus <- function(dir = yandex_corpus_dir()) {
  if (!requireNamespace("jsonlite", quietly = TRUE)) {
    stop("The 'jsonlite' package is required to read the Yandex corpus.")
  }
  cases_path <- file.path(dir, "cases.json")
  if (!file.exists(cases_path)) {
    stop(sprintf("Yandex corpus cases.json not found: %s", cases_path))
  }
  jsonlite::fromJSON(cases_path, simplifyVector = FALSE)
}

#' Fail-closed offline validator for the Yandex conformance corpus.
#'
#' Verifies the installed corpus without any sibling checkout or network
#' access. Returns `ok = FALSE` (never errors) on any violation, except when
#' jsonlite is genuinely unavailable. Checks: exactly 564 records; unique
#' case_ids; every crawler in the allowed set; every expected.source in the
#' allowed set; every decision in the allowed set; `matched_rule` is null if
#' and only if source == "default_allow"; every referenced body file is present
#' with a SHA-256 and byte size matching the record; and deterministic
#' serialization (re-serializing the parsed records with the shared canonical
#' writer reproduces the committed cases.json bytes exactly).
#'
#' @param dir Corpus directory. Defaults to the installed corpus.
#' @return A list with `ok` (logical) plus diagnostics.
#' @keywords internal
#' @noRd
verify_yandex_corpus <- function(dir = yandex_corpus_dir()) {
  if (!requireNamespace("jsonlite", quietly = TRUE)) {
    stop("The 'jsonlite' package is required to verify the Yandex corpus.")
  }
  read <- corpus_read_records(dir)
  n_records <- NA_integer_
  n_bodies <- NA_integer_
  errors <- as.character(read$error)
  if (is.null(read$error)) {
    checked <- corpus_check_records(
      read$records, yandex_corpus_required_fields(),
      function(rec) yandex_corpus_record_errors(rec, dir)
    )
    n_records <- length(read$records)
    n_bodies <- length(unique(corpus_field(checked$whole, "body_id")))
    want_records <- yandex_corpus_expected_counts()$cases
    errors <- c(
      if (n_records != want_records) {
        sprintf("Expected exactly %d records, found %d.", want_records,
                n_records)
      },
      checked$errors,
      corpus_duplicate_errors(corpus_field(checked$whole, "case_id")),
      corpus_canonical_errors(read$records, dir, yandex_corpus_serialize)
    )
  }
  list(
    ok = length(errors) == 0L,
    dir = dir,
    n_records = n_records,
    n_bodies = n_bodies,
    errors = errors
  )
}

yandex_corpus_required_fields <- function() {
  c(
    "case_id", "body_id", "body_file", "body_sha256", "byte_size",
    "crawler", "request_target", "expected", "sources"
  )
}

# Everything verify_yandex_corpus() asks of one whole record.
yandex_corpus_record_errors <- function(rec, dir) {
  cid <- as.character(rec[["case_id"]])
  crawler <- as.character(rec[["crawler"]])
  c(
    if (!crawler %in% yandex_corpus_crawlers()) {
      sprintf("Record %s has unknown crawler '%s'.", cid, crawler)
    },
    yandex_corpus_expected_errors(cid, rec[["expected"]]),
    corpus_body_errors(rec, dir, yandex_corpus_sha256_file)
  )
}

yandex_corpus_expected_errors <- function(cid, expected) {
  src <- as.character(expected[["source"]])
  dec <- as.character(expected[["decision"]])
  mr_null <- is.null(expected[["matched_rule"]])
  c(
    if (!src %in% yandex_corpus_sources()) {
      sprintf("Record %s has unknown expected.source '%s'.", cid, src)
    },
    if (!dec %in% yandex_corpus_decisions()) {
      sprintf("Record %s has unknown decision '%s'.", cid, dec)
    },
    if (mr_null != identical(src, "default_allow")) {
      sprintf(
        paste0(
          "Record %s violates the matched_rule rule: matched_rule is %s ",
          "but source is '%s' (matched_rule must be null iff default_allow)."
        ),
        cid, if (mr_null) "null" else "non-null", src
      )
    }
  )
}
