# Layer 1: the vendored Bing and Yandex conformance corpora. Each cases.json
# is checked against the SHA-256 and record count tests/spec/
# corpus-index.json pins, verified by its package verifier, and replayed
# once through robots_evaluate_text_v1(), with the expectations taken from
# the upstream records (Bing: `matcher_expected` and the tester's
# `tester_observed`; Yandex: `expected`).

skip_on_cran()

skip_if_not_installed("jsonlite")

corpus_index <- spec_read_json(file.path(spec_dir(), "corpus-index.json"))

corpus_entry <- function(engine) {
  Filter(function(x) identical(x$engine, engine), corpus_index$corpora)[[1L]]
}

# inst/<dir>/cases.json is installed as <dir>/cases.json; under
# pkgload::load_all() system.file() reads inst/ itself.
corpus_dir <- function(entry) {
  parts <- strsplit(entry$path, "/", fixed = TRUE)[[1L]]
  system.file(parts[[2L]], package = "robotstxtr", mustWork = TRUE)
}

# Returns a character vector naming each way `path` departs from `entry`.
corpus_pin_errors <- function(path, entry) {
  errors <- character()
  sha <- spec_sha256_file(path)
  if (!identical(sha, entry$sha256)) {
    errors <- c(errors, sprintf("sha256 %s, pinned %s", sha, entry$sha256))
  }
  count <- length(spec_read_json(path))
  if (!identical(count, as.integer(entry$case_count))) {
    errors <- c(errors, sprintf(
      "%d records, pinned %d", count, as.integer(entry$case_count)
    ))
  }
  errors
}

corpus_body <- function(dir, rec) {
  path <- file.path(dir, rec$body_file)
  readBin(path, "raw", n = as.integer(rec$byte_size))
}

corpus_hex_raw <- function(hex) {
  if (nzchar(hex)) edge_hex_bytes(hex) else raw(0)
}

# The row's matched rule against a record's (NULL for no rule): line, type,
# value and the exact rule bytes.
rule_mismatches <- function(row, rule, want_raw) {
  out <- character()
  got_raw <- row$matched_rule_value_raw[[1L]]
  if (is.null(rule)) {
    if (!is.na(row$matched_line) || !identical(row$matched_rule_type, "none") ||
          !is.null(got_raw)) {
      out <- "a matched rule where the record has none"
    }
    return(out)
  }
  if (!identical(row$matched_line, as.integer(rule$line))) {
    out <- c(out, sprintf("line %s, want %s", row$matched_line, rule$line))
  }
  if (!identical(row$matched_rule_type, rule$type)) {
    out <- c(out, sprintf("type %s, want %s", row$matched_rule_type,
                          rule$type))
  }
  if (!identical(row$matched_rule_value, rule$value)) {
    out <- c(out, "rule value differs")
  }
  if (!identical(got_raw, want_raw)) {
    out <- c(out, "rule bytes differ")
  }
  out
}

for (engine in c("bing", "yandex")) {
  test_that(sprintf("the %s corpus matches its pinned sha256 and count",
                    engine), {
    entry <- corpus_entry(engine)
    path <- file.path(corpus_dir(entry), "cases.json")
    expect_identical(corpus_pin_errors(path, entry), character())
  })
}

test_that("the pin fails on one changed byte and on a changed count", {
  entry <- corpus_entry("yandex")
  copy <- tempfile("cases-", fileext = ".json")
  file.copy(file.path(corpus_dir(entry), "cases.json"), copy)
  bytes <- readBin(copy, "raw", n = file.size(copy))
  # One byte inside a case id: still valid JSON, still 564 records.
  at <- grepRaw("ydx-", bytes, fixed = TRUE)
  bytes[[at + 2L]] <- charToRaw("y")
  writeBin(bytes, copy)
  expect_match(corpus_pin_errors(copy, entry), "^sha256 ")

  recount <- entry
  recount$case_count <- entry$case_count + 1L
  path <- file.path(corpus_dir(entry), "cases.json")
  expect_match(corpus_pin_errors(path, recount), "records, pinned 565")
})

test_that("the package verifiers accept both corpora at the pinned counts", {
  # Both verifiers hash files with tools::sha256sum(), added in R 4.5.0.
  skip_if(getRversion() < "4.5.0", "tools::sha256sum() requires R >= 4.5.0")
  bing_entry <- corpus_entry("bing")
  bing <- robotstxtr:::verify_bing_corpus(corpus_dir(bing_entry))
  expect_true(bing$ok)
  expect_identical(bing$n_records, as.integer(bing_entry$case_count))
  yandex_entry <- corpus_entry("yandex")
  yandex <- robotstxtr:::verify_yandex_corpus(corpus_dir(yandex_entry))
  expect_true(yandex$ok)
  expect_identical(yandex$n_records, as.integer(yandex_entry$case_count))
})

test_that("every Bing corpus record matches the public facade once", {
  dir <- corpus_dir(corpus_entry("bing"))
  mismatches <- character()
  for (rec in spec_read_json(file.path(dir, "cases.json"))) {
    x <- robots_evaluate_text_v1(
      corpus_body(dir, rec), paste0("https://example.test", rec$request_target),
      robots_product_token = rec$profile, reader = "bing"
    )
    row <- x$results[1L, , drop = FALSE]
    want <- rec$matcher_expected
    found <- character()
    if (!identical(row$matcher_backend, "bing")) {
      found <- c(found, sprintf("backend %s", row$matcher_backend))
    }
    if (!identical(row$matcher_status, want$matcher_status)) {
      found <- c(found, sprintf("status %s", row$matcher_status))
    }
    if (!identical(row$url_decision, want$url_decision) ||
          !identical(row$url_decision, rec$tester_observed$decision)) {
      found <- c(found, sprintf("decision %s", row$url_decision))
    }
    if (!identical(row$reason, want$reason)) {
      found <- c(found, sprintf("reason %s", row$reason))
    }
    rule <- want$matched_rule
    found <- c(found, rule_mismatches(
      row, rule, if (!is.null(rule)) corpus_hex_raw(rule$value_raw_hex)
    ))
    if (length(found) > 0L) {
      mismatches <- c(mismatches, paste0(rec$case_id, ": ", found))
    }
  }
  expect_identical(mismatches, character())
})

test_that("every Yandex corpus record matches the public facade once", {
  dir <- corpus_dir(corpus_entry("yandex"))
  mismatches <- character()
  for (rec in spec_read_json(file.path(dir, "cases.json"))) {
    x <- robots_evaluate_text_v1(
      corpus_body(dir, rec), paste0("https://example.test", rec$request_target),
      robots_product_token = rec$crawler, reader = "yandex"
    )
    row <- x$results[1L, , drop = FALSE]
    want <- rec$expected
    found <- character()
    if (!identical(row$matcher_backend, "yandex")) {
      found <- c(found, sprintf("backend %s", row$matcher_backend))
    }
    if (!identical(row$matcher_status, "evaluated")) {
      found <- c(found, sprintf("status %s", row$matcher_status))
    }
    if (!identical(row$url_decision, want$decision)) {
      found <- c(found, sprintf("decision %s", row$url_decision))
    }
    if (!identical(row$reason, want$source)) {
      found <- c(found, sprintf("reason %s", row$reason))
    }
    rule <- want$matched_rule
    found <- c(found, rule_mismatches(
      row, rule, if (!is.null(rule)) charToRaw(enc2utf8(rule$value))
    ))
    if (length(found) > 0L) {
      mismatches <- c(mismatches, paste0(rec$case_id, ": ", found))
    }
  }
  expect_identical(mismatches, character())
})
