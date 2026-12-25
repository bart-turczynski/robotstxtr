# What the two shipped conformance corpora check alike (R/bing-corpus.R and
# R/yandex-corpus.R): cases.json is readable, each record is whole, its body
# file is the one it names, and the file is in its canonical form. Each check
# returns the errors it found, as text, in the order it found them.

# The records of a corpus directory, or the one `error` that stops the
# verification: `records` is NULL then, and `error` is NULL otherwise.
corpus_read_records <- function(dir) {
  if (!dir.exists(dir)) {
    return(list(error = sprintf("Corpus directory not found: %s", dir)))
  }
  cases_path <- file.path(dir, "cases.json")
  if (!file.exists(cases_path)) {
    return(list(error = sprintf("cases.json not found: %s", cases_path)))
  }
  records <- tryCatch(
    jsonlite::fromJSON(cases_path, simplifyVector = FALSE),
    error = function(e) e
  )
  if (inherits(records, "error")) {
    return(list(error = sprintf("cases.json is not valid JSON: %s",
                                conditionMessage(records))))
  }
  if (!is.list(records)) {
    return(list(error = "cases.json must be a JSON array of records."))
  }
  list(records = records)
}

# Why record `i` cannot be checked further: it is no object, or lacks one of
# the `required` fields. Nothing for a whole record.
corpus_record_gaps <- function(rec, i, required) {
  if (!is.list(rec)) {
    return(sprintf("Record %d is not an object.", i))
  }
  missing <- setdiff(required, names(rec))
  if (length(missing) > 0L) {
    return(sprintf("Record %d is missing field(s): %s", i, toString(missing)))
  }
  character(0)
}

# Every record's errors: `check` runs on the whole ones only. `whole` holds
# those, which the counts are taken over.
corpus_check_records <- function(records, required, check) {
  gaps <- lapply(seq_along(records), function(i) {
    corpus_record_gaps(records[[i]], i, required)
  })
  whole <- lengths(gaps) == 0L
  errors <- gaps
  errors[whole] <- lapply(records[whole], check)
  list(errors = as.character(unlist(errors, use.names = FALSE)),
       whole = records[whole])
}

corpus_field <- function(records, field) {
  as.character(unlist(
    lapply(records, function(rec) as.character(rec[[field]])),
    use.names = FALSE
  ))
}

# Body file presence, SHA-256 and byte size.
corpus_body_errors <- function(rec, dir, sha256_file) {
  body_file <- as.character(rec[["body_file"]])
  body_path <- file.path(dir, body_file)
  if (!file.exists(body_path)) {
    return(sprintf("Record %s references missing body file %s.",
                   as.character(rec[["case_id"]]), body_file))
  }
  got_sha <- sha256_file(body_path)
  want_sha <- ascii_lower(as.character(rec[["body_sha256"]]))
  got_size <- as.integer(file.size(body_path))
  want_size <- as.integer(rec[["byte_size"]])
  c(
    if (!identical(got_sha, want_sha)) {
      sprintf("Body %s SHA-256 mismatch: file %s vs recorded %s.",
              body_file, got_sha, want_sha)
    },
    if (!identical(got_size, want_size)) {
      sprintf("Body %s byte size mismatch: file %d vs recorded %d.",
              body_file, got_size, want_size)
    }
  )
}

corpus_duplicate_errors <- function(case_ids) {
  if (anyDuplicated(case_ids) > 0L) {
    dups <- unique(case_ids[duplicated(case_ids)])
    sprintf("Duplicate case_id(s): %s", toString(dups))
  }
}

# Determinism: re-serialize and compare bytes with the committed file.
corpus_canonical_errors <- function(records, dir, serialize) {
  reserialized <- tryCatch(serialize(records), error = function(e) e)
  if (inherits(reserialized, "error")) {
    return(sprintf("Re-serialization failed: %s",
                   conditionMessage(reserialized)))
  }
  cases_path <- file.path(dir, "cases.json")
  committed <- readBin(cases_path, "raw", n = file.size(cases_path))
  if (!identical(committed, charToRaw(enc2utf8(reserialized)))) {
    "cases.json is not byte-identical to its canonical serialization."
  }
}
