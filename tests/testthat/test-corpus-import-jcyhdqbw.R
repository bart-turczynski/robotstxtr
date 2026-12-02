# The Common Crawl importer under dev/corpus/ (ROBO-jcyhdqbw): its index
# reading, byte deduplication, chronology, scopes, truncation and refusal
# rules, on synthetic captures directories only (example hosts, built in
# tempfile()).
#
# dev/ is not in the built package, so under R CMD check these tests skip
# (.fleet-ci.yml allowed_skips); they run from the source tree.

corpus_dev_file <- function(name) {
  testthat::test_path("..", "..", "dev", "corpus", name)
}

# Where the corpus harness stands under `root`: "absent" when dev/corpus/
# harness.R is missing (the built package, which skips), "partial" when
# harness.R is there but import-cc.R is not (a deleted importer, which fails),
# and "present".
corpus_dev_state <- function(root) {
  corpus <- file.path(root, "dev", "corpus")
  if (!file.exists(file.path(corpus, "harness.R"))) {
    return("absent")
  }
  if (!file.exists(file.path(corpus, "import-cc.R"))) {
    return("partial")
  }
  "present"
}

# The importer environment, with the harness functions it reuses in its
# parent. The importer's own main block is not run by sys.source().
load_importer <- function() {
  state <- corpus_dev_state(testthat::test_path("..", ".."))
  skip_if(
    identical(state, "absent"),
    "corpus harness dev/ not present (built package)"
  )
  if (identical(state, "partial")) {
    testthat::fail("dev/corpus/import-cc.R is missing beside harness.R")
  }
  skip_if_not(
    exists("sha256sum", where = asNamespace("tools"), inherits = FALSE),
    "tools::sha256sum() unavailable (needs R >= 4.5.0)"
  )
  h <- new.env(parent = globalenv())
  sys.source(corpus_dev_file("harness.R"), envir = h)
  i <- new.env(parent = h)
  sys.source(corpus_dev_file("import-cc.R"), envir = i)
  i
}

expect_refusal <- function(expr, pattern) {
  expect_error(expr, pattern, class = "corpus_harness_refusal")
}

# Base-R stand-in for withr: a temporary directory removed when `env` exits.
defer_in <- function(expr, env) {
  do.call(base::on.exit, list(expr, TRUE, FALSE), envir = env)
}

local_import_dir <- function(env = parent.frame()) {
  dir <- tempfile("corpus-import-")
  dir.create(dir)
  defer_in(bquote(unlink(.(dir), recursive = TRUE)), env)
  dir
}

ci_sha <- function(bytes) {
  tools::sha256sum(bytes = bytes)
}

# The real captures.csv and reused.csv columns (the pull's history/captures).
CC_CAPTURE_HEADER <- c("host", "url", "crawl", "captured_at", "captured",
                       "http_status", "warc_filename", "warc_record_offset",
                       "warc_record_length", "warc_record_id",
                       "warc_payload_digest", "content_truncated",
                       "body_bytes", "body_sha256", "body_file",
                       "source_class", "retrieved_at", "error")
CC_REUSED_HEADER <- c("host", "url", "crawl", "fetch_time", "fetch_status",
                      "content_digest", "warc_filename", "warc_record_offset",
                      "body_path", "body_crawl")

# "20220101000000" as "2022-01-01T00:00:00Z": the captured_at form.
ci_iso <- function(compact) {
  sub(
    "^([0-9]{4})([0-9]{2})([0-9]{2})([0-9]{2})([0-9]{2})([0-9]{2})$",
    "\\1-\\2-\\3T\\4:\\5:\\6Z", compact
  )
}

ci_host <- function(url) {
  sub("^[^:]+://([^/:]+).*$", "\\1", url)
}

# One captures.csv row. Tests give the compact capture time; the table writes
# it as `captured` and the ISO form as `captured_at`. A row with `bytes` gets
# its body written to `file` by ci_captures(); `sha` defaults to the digest of
# `bytes`.
ci_row <- function(url, crawl, time, status = 200L, file = NA_character_,
                   bytes = NULL, sha = NULL, truncated = NA_character_,
                   error = NA_character_) {
  if (is.null(sha)) {
    sha <- if (is.null(bytes)) NA_character_ else ci_sha(bytes)
  }
  list(url = url, crawl = crawl, time = time, status = as.integer(status),
       file = file, bytes = bytes, sha = sha, truncated = truncated,
       error = error)
}

# One reused.csv row: its bytes are those of the capture body_path names.
ci_reused_row <- function(url, crawl, time, status = 200L, body_path,
                          body_crawl = "CC-1") {
  list(url = url, crawl = crawl, time = time, status = as.integer(status),
       body_path = body_path, body_crawl = body_crawl)
}

ci_capture_table <- function(rows) {
  n <- length(rows)
  pick <- function(name) {
    vapply(rows, function(r) as.character(r[[name]]), character(1),
           USE.NAMES = FALSE)
  }
  time <- pick("time")
  data.frame(
    host = vapply(pick("url"), ci_host, character(1), USE.NAMES = FALSE),
    url = pick("url"),
    crawl = pick("crawl"),
    captured_at = ci_iso(time),
    captured = time,
    http_status = pick("status"),
    warc_filename = rep("example.warc.gz", n),
    warc_record_offset = rep("1", n),
    warc_record_length = rep("1", n),
    warc_record_id = rep("<urn:uuid:00000000-0000-0000-0000-000000000000>", n),
    warc_payload_digest = rep("sha1:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", n),
    content_truncated = pick("truncated"),
    body_bytes = vapply(rows, function(r) {
      if (is.null(r$bytes)) NA_character_ else as.character(length(r$bytes))
    }, character(1), USE.NAMES = FALSE),
    body_sha256 = pick("sha"),
    body_file = pick("file"),
    source_class = rep("robots", n),
    retrieved_at = ci_iso(time),
    error = pick("error"),
    stringsAsFactors = FALSE
  )
}

ci_reused_table <- function(rows) {
  n <- length(rows)
  pick <- function(name) {
    vapply(rows, function(r) as.character(r[[name]]), character(1),
           USE.NAMES = FALSE)
  }
  data.frame(
    host = vapply(pick("url"), ci_host, character(1), USE.NAMES = FALSE),
    url = pick("url"),
    crawl = pick("crawl"),
    fetch_time = ci_iso(pick("time")),
    fetch_status = pick("status"),
    content_digest = rep("AAAAAAAAAAAAAAAAAAAAAAAAAAAA", n),
    warc_filename = rep("example.warc.gz", n),
    warc_record_offset = rep("1", n),
    body_path = pick("body_path"),
    body_crawl = pick("body_crawl"),
    stringsAsFactors = FALSE
  )
}

# One synthetic captures directory at `root`: captures.csv from `rows`,
# reused.csv from `reused` when given, and each row's body bytes written to its
# body file. Empty fields are written empty, so they read back as NA.
ci_captures <- function(root, rows, reused = list()) {
  dir.create(root, recursive = TRUE)
  for (r in rows) {
    if (!is.na(r$file) && !is.null(r$bytes)) {
      path <- file.path(root, r$file)
      dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
      writeBin(r$bytes, path)
    }
  }
  utils::write.csv(ci_capture_table(rows),
                   file.path(root, "captures.csv"),
                   row.names = FALSE, na = "")
  if (length(reused)) {
    utils::write.csv(ci_reused_table(reused),
                     file.path(root, "reused.csv"),
                     row.names = FALSE, na = "")
  }
  root
}

# Replaces the byte just after the first `prefix` in a file with 0xff. The
# file is ASCII before this, so the result is a byte sequence that is not valid
# UTF-8 at that place.
ci_invalid_after <- function(path, prefix) {
  raw <- readBin(path, "raw", n = file.size(path))
  pos <- regexpr(prefix, rawToChar(raw), fixed = TRUE)
  raw[[pos + nchar(prefix)]] <- as.raw(0xff)
  writeBin(raw, path)
}

# A CSV with its header and no rows, written as `name` under `root`.
ci_header_only <- function(root, name, header) {
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  writeLines(paste(header, collapse = ","), file.path(root, name))
  root
}

# The snapshot's body directories: their names only, sorted.
ci_body_dirs <- function(snapshot) {
  if (!dir.exists(snapshot)) {
    return(character())
  }
  sort(list.dirs(snapshot, full.names = FALSE, recursive = FALSE),
       method = "radix")
}

ci_occurrences <- function(snapshot) {
  utils::read.csv(
    file.path(snapshot, "occurrences.csv"), stringsAsFactors = FALSE,
    colClasses = c(scope = "character", port = "character",
                   sha256 = "character", body_file = "character",
                   body_path = "character",
                   unavailable_reason = "character",
                   content_digest = "character", body_crawl = "character",
                   same_second_sha256 = "character")
  )
}

ci_bodies <- function(snapshot) {
  utils::read.csv(file.path(snapshot, "bodies.csv"),
                  stringsAsFactors = FALSE)
}

# A function that runs dev/corpus/import-cc.R in a child R process and returns
# its exit status.
import_runner <- function() {
  script <- normalizePath(corpus_dev_file("import-cc.R"))
  rscript <- file.path(R.home("bin"), "Rscript")
  function(...) {
    args <- vapply(c(...), shQuote, character(1), USE.NAMES = FALSE)
    suppressWarnings(system2(
      rscript, c(shQuote(script), args),
      stdout = FALSE, stderr = FALSE
    ))
  }
}

A_BODY <- charToRaw("User-agent: *\nDisallow: /a\n")
B_BODY <- charToRaw("User-agent: *\nDisallow: /b\n")
C_BODY <- charToRaw("User-agent: *\nDisallow: /c\n")

test_that("a body seen on two hosts in two crawls is stored once", {
  i <- load_importer()
  d <- local_import_dir()
  one <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  ))
  two <- ci_captures(file.path(d, "c2"), list(
    ci_row("https://b.example/robots.txt", "CC-2", "20220202000000",
           file = "robots/b.example/20220202000000.txt", bytes = A_BODY)
  ))
  out <- file.path(d, "snap")
  i$cc_main(c(one, two, "--out", out))
  expect_identical(ci_body_dirs(out), ci_sha(A_BODY))
  bodies <- ci_bodies(out)
  expect_identical(bodies$times_seen, 2L)
  expect_identical(bodies$crawls, "CC-1;CC-2")
  rec <- readRDS(file.path(out, ci_sha(A_BODY), "robots.rds"))
  expect_identical(rec$body, A_BODY)
})

test_that("BOM, line-ending and final-newline variants stay distinct", {
  i <- load_importer()
  d <- local_import_dir()
  base <- "User-agent: *\nDisallow: /a\n"
  variants <- list(
    plain = charToRaw(base),
    bom = c(as.raw(c(0xef, 0xbb, 0xbf)), charToRaw(base)),
    crlf = charToRaw(gsub("\n", "\r\n", base, fixed = TRUE)),
    no_final_newline = charToRaw(sub("\n$", "", base)),
    invalid_utf8 = c(charToRaw("User-agent: *\n# "), as.raw(0xff),
                     charToRaw("\nDisallow: /a\n"))
  )
  rows <- lapply(seq_along(variants), function(k) {
    ci_row(paste0("https://v", k, ".example/robots.txt"), "CC-1",
           sprintf("2022010%d000000", k),
           file = sprintf("robots/v%d.example/x.txt", k),
           bytes = variants[[k]])
  })
  out <- file.path(d, "snap")
  i$cc_main(c(ci_captures(file.path(d, "c1"), rows), "--out", out))
  expect_identical(
    ci_body_dirs(out),
    sort(unname(vapply(variants, ci_sha, character(1))), method = "radix")
  )
  for (v in variants) {
    rec <- readRDS(file.path(out, ci_sha(v), "robots.rds"))
    expect_identical(rec$body, v)
  }
})

test_that("reused rows resolve to the named capture and count as occurrences", {
  i <- load_importer()
  d <- local_import_dir()
  hist <- "data/raw/cc/CC-1/history/captures"
  own <- "data/raw/cc/CC-2/captures"
  a_file <- "robots/a.example/20220101000000.txt"
  z_file <- "robots/z.example/20220301000000.txt"
  # The bytes sit in a history/captures directory; a second pull's directory
  # (captures/ shape) reuses them, one row by the history path and one by its
  # own directory.
  ci_captures(file.path(d, "data", "raw", "cc", "CC-1", "history", "captures"),
              list(ci_row("https://a.example/robots.txt", "CC-1",
                          "20220101000000",
                          file = "robots/a.example/20220101000000.txt",
                          bytes = A_BODY)))
  reusing <- ci_captures(
    file.path(d, "data", "raw", "cc", "CC-2", "captures"),
    list(ci_row("https://z.example/robots.txt", "CC-2", "20220301000000",
                file = "robots/z.example/20220301000000.txt",
                bytes = B_BODY)),
    reused = list(
      ci_reused_row("https://b.example/robots.txt", "CC-2", "20220201000000",
                    body_path = file.path(hist, a_file)),
      ci_reused_row("https://c.example/robots.txt", "CC-2", "20220202000000",
                    body_path = file.path(hist, "robots/a.example/gone.txt")),
      ci_reused_row("https://d.example/robots.txt", "CC-2", "20220302000000",
                    body_path = file.path(own, z_file),
                    body_crawl = "CC-2")
    )
  )
  out <- file.path(d, "snap")
  i$cc_main(c(
    file.path(d, "data", "raw", "cc", "CC-1", "history", "captures"),
    reusing, "--out", out
  ))
  occ <- ci_occurrences(out)
  expect_identical(nrow(occ), 5L)
  expect_identical(
    occ$sha256,
    c(ci_sha(A_BODY), ci_sha(A_BODY), NA, ci_sha(B_BODY), ci_sha(B_BODY))
  )
  # Chronology is per scope, scopes in string order: a, b, c, d, z.
  expect_identical(occ$kind, c("robots", "reused", "reused", "reused",
                               "robots"))
  expect_identical(
    occ$unavailable_reason[3L],
    "reused body not among the named captures"
  )
  expect_identical(occ$content_digest[[2L]], "AAAAAAAAAAAAAAAAAAAAAAAAAAAA")
  expect_identical(occ$body_crawl[[4L]], "CC-2")
  bodies <- ci_bodies(out)
  expect_identical(bodies$times_seen, c(2L, 2L))
  expect_identical(ci_body_dirs(out), sort(c(ci_sha(A_BODY), ci_sha(B_BODY)),
                                           method = "radix"))
})

test_that("A to B to C to A for one host keeps four ordered occurrences", {
  i <- load_importer()
  d <- local_import_dir()
  host <- "https://a.example/robots.txt"
  # Written out of time order, with crawl names that do not follow time.
  rows <- list(
    ci_row(host, "CC-3", "20240104000000",
           file = "robots/a.example/20240104000000.txt", bytes = A_BODY),
    ci_row(host, "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY),
    ci_row(host, "CC-0", "20230103000000",
           file = "robots/a.example/20230103000000.txt", bytes = C_BODY),
    ci_row(host, "CC-2", "20220601000000",
           file = "robots/a.example/20220601000000.txt", bytes = B_BODY)
  )
  out <- file.path(d, "snap")
  i$cc_main(c(ci_captures(file.path(d, "c1"), rows), "--out", out))
  occ <- ci_occurrences(out)
  expect_identical(
    occ$sha256,
    c(ci_sha(A_BODY), ci_sha(B_BODY), ci_sha(C_BODY), ci_sha(A_BODY))
  )
  expect_identical(occ$seq, 1:4)
  expect_length(ci_body_dirs(out), 3L)
})

test_that("a delayed reversal with unrelated edits keeps every observation", {
  i <- load_importer()
  d <- local_import_dir()
  host <- "https://r.example/robots.txt"
  a_prime <- charToRaw("User-agent: *\nDisallow: /a\nDisallow: /z\n")
  b_prime <- charToRaw(paste0(
    "User-agent: *\nDisallow: /a\nDisallow: /z\nAllow: /q\n"
  ))
  rows <- list(
    ci_row(host, "CC-1", "20220101000000",
           file = "robots/r.example/20220101000000.txt", bytes = A_BODY),
    ci_row(host, "CC-2", "20220201000000",
           file = "robots/r.example/20220201000000.txt", bytes = a_prime),
    ci_row(host, "CC-3", "20220301000000",
           file = "robots/r.example/20220301000000.txt", bytes = b_prime),
    ci_row(host, "CC-4", "20220401000000",
           file = "robots/r.example/20220401000000.txt", bytes = A_BODY)
  )
  out <- file.path(d, "snap")
  i$cc_main(c(ci_captures(file.path(d, "c1"), rows), "--out", out))
  occ <- ci_occurrences(out)
  expect_identical(
    occ$sha256,
    c(ci_sha(A_BODY), ci_sha(a_prime), ci_sha(b_prime), ci_sha(A_BODY))
  )
  expect_identical(which(occ$sha256 == ci_sha(A_BODY)), c(1L, 4L))
  expect_length(ci_body_dirs(out), 3L)
})

test_that("equal timestamps tie-break by crawl, then body file", {
  i <- load_importer()
  d <- local_import_dir()
  host <- "https://t.example/robots.txt"
  # Three distinct files holding three distinct bodies, so the order is seen.
  rows <- list(
    ci_row(host, "CC-2", "20230101000000",
           file = "robots/t.example/20230101000000-b.txt", bytes = B_BODY),
    ci_row(host, "CC-1", "20230101000000",
           file = "robots/t.example/20230101000000-a.txt", bytes = A_BODY),
    ci_row(host, "CC-1", "20230101000000",
           file = "robots-extra/t.example/20230101000000-c.txt",
           bytes = C_BODY)
  )
  out <- file.path(d, "snap")
  i$cc_main(c(ci_captures(file.path(d, "c1"), rows), "--out", out))
  occ <- ci_occurrences(out)
  expect_identical(occ$crawl, c("CC-1", "CC-1", "CC-2"))
  # Same crawl: the body file decides, and "robots-extra/" sorts before
  # "robots/" ("-" before "/"). CC-2 comes last by crawl.
  expect_identical(
    occ$body_file,
    c("robots-extra/t.example/20230101000000-c.txt",
      "robots/t.example/20230101000000-a.txt",
      "robots/t.example/20230101000000-b.txt")
  )
  expect_identical(occ$sha256, c(ci_sha(C_BODY), ci_sha(A_BODY),
                                 ci_sha(B_BODY)))
  # Each same-second row lists the other bodies captured in its second, in
  # occurrence order: the robots-extra row (C) before the robots row (A).
  expect_identical(occ$same_second_sha256[occ$crawl == "CC-2"],
                   paste(c(ci_sha(C_BODY), ci_sha(A_BODY)), collapse = ";"))
})

test_that("http, https and port-qualified scopes stay separate rows", {
  i <- load_importer()
  d <- local_import_dir()
  rows <- list(
    ci_row("http://s.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/s.example/a.txt", bytes = A_BODY),
    ci_row("https://s.example/robots.txt", "CC-1", "20220102000000",
           file = "robots/s.example/b.txt", bytes = A_BODY),
    ci_row("https://s.example:8443/robots.txt", "CC-1", "20220103000000",
           file = "robots/s.example/c.txt", bytes = A_BODY)
  )
  out <- file.path(d, "snap")
  i$cc_main(c(ci_captures(file.path(d, "c1"), rows), "--out", out))
  occ <- ci_occurrences(out)
  expect_identical(
    occ$scope,
    c("http://s.example", "https://s.example", "https://s.example:8443")
  )
  expect_identical(occ$port, c(NA, NA, "8443"))
  bodies <- ci_bodies(out)
  expect_identical(bodies$times_seen, 3L)
  expect_identical(bodies$scopes_seen, 3L)
})

test_that("truncated bodies stay out of the default snapshot", {
  i <- load_importer()
  d <- local_import_dir()
  full <- A_BODY
  cut <- charToRaw("User-agent: *\nDisallow: /cut")
  rows <- list(
    ci_row("https://t.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/t.example/20220101000000.txt", bytes = full),
    ci_row("https://t.example/robots.txt", "CC-1", "20220102000000",
           file = "robots/t.example/20220102000000.txt", bytes = cut,
           truncated = "length"),
    ci_row("https://t.example/robots.txt", "CC-1", "20220103000000",
           status = 503L, file = "robots/t.example/20220103000000.txt",
           bytes = B_BODY),
    ci_row("https://t.example/robots.txt", "CC-1", "20220104000000",
           file = "robots/t.example/20220104000000.txt"),
    ci_row("https://t.example/robots.txt", "CC-1", "20220105000000")
  )
  cap <- ci_captures(file.path(d, "c1"), rows)
  out <- file.path(d, "snap")
  trunc <- file.path(d, "snap-truncated")
  i$cc_main(c(cap, "--out", out, "--out-truncated", trunc))
  expect_identical(ci_body_dirs(out), ci_sha(full))
  expect_identical(ci_body_dirs(trunc), ci_sha(cut))
  rec <- readRDS(file.path(trunc, ci_sha(cut), "robots.rds"))
  expect_true(rec$body_truncated)
  full_rec <- readRDS(file.path(out, ci_sha(full), "robots.rds"))
  expect_false(full_rec$body_truncated)
  occ <- ci_occurrences(out)
  expect_identical(
    occ$unavailable_reason,
    c(NA, NA, "non-2xx status 503", "body file missing", "no body file")
  )
  expect_identical(occ$truncated, c(FALSE, TRUE, FALSE, FALSE, FALSE))
  # Without --out-truncated the truncated body is not stored: its rows are
  # unavailable, and the run message says how many bodies were held back.
  bare <- file.path(d, "snap-bare")
  expect_message(
    i$cc_main(c(cap, "--out", bare)),
    "truncated bodies not stored \\(no --out-truncated\\): 1 occurrences"
  )
  expect_identical(ci_body_dirs(bare), ci_sha(full))
  bare_occ <- ci_occurrences(bare)
  expect_identical(bare_occ$unavailable, c(FALSE, TRUE, TRUE, TRUE, TRUE))
  expect_identical(bare_occ$unavailable_reason[[2L]],
                   "truncated, not stored (no --out-truncated)")
  bodies <- ci_bodies(bare)
  cut_row <- bodies[bodies$sha256 == ci_sha(cut), ]
  expect_true(cut_row$truncated)
  expect_false(cut_row$in_default)
  expect_false(cut_row$in_truncated)
})

test_that("a truncated body is default-stored only with a twin", {
  i <- load_importer()
  d <- local_import_dir()
  cut <- charToRaw("User-agent: *\nDisallow: /cut")
  other <- charToRaw("User-agent: *\nDisallow: /other")
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://t.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/t.example/20220101000000.txt", bytes = cut,
           truncated = "length"),
    ci_row("https://u.example/robots.txt", "CC-1", "20220102000000",
           file = "robots/u.example/20220102000000.txt", bytes = cut),
    ci_row("https://v.example/robots.txt", "CC-1", "20220103000000",
           file = "robots/v.example/20220103000000.txt", bytes = other,
           truncated = "time")
  ))
  out <- file.path(d, "snap")
  i$cc_main(c(cap, "--out", out))
  expect_identical(ci_body_dirs(out), ci_sha(cut))
  occ <- ci_occurrences(out)
  # The truncated twin of an untruncated body is available; the lone truncated
  # body is held back, its digest recorded.
  expect_identical(occ$unavailable, c(FALSE, FALSE, TRUE))
  expect_identical(occ$unavailable_reason[[3L]],
                   "truncated, not stored (no --out-truncated)")
  expect_identical(occ$sha256[[3L]], ci_sha(other))
  bodies <- ci_bodies(out)
  expect_true(bodies$in_default[bodies$sha256 == ci_sha(cut)])
  expect_false(bodies$in_default[bodies$sha256 == ci_sha(other)])
})

test_that("a header-only captures.csv with nothing else is refused", {
  i <- load_importer()
  d <- local_import_dir()
  empty <- ci_header_only(file.path(d, "empty"), "captures.csv",
                          CC_CAPTURE_HEADER)
  ci_header_only(empty, "reused.csv", CC_REUSED_HEADER)
  out <- file.path(d, "snap")
  expect_refusal(i$cc_main(c(empty, "--out", out)), "hold no rows")
  expect_false(dir.exists(out))
})

test_that("a header-only reused.csv is fine beside captures", {
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  ))
  ci_header_only(cap, "reused.csv", CC_REUSED_HEADER)
  out <- file.path(d, "snap")
  expect_identical(i$cc_main(c(cap, "--out", out))$occurrences, 1L)
  expect_false(ci_occurrences(out)$unavailable)
  # A captures.csv with no rows, beside one with rows, is fine too.
  empty <- ci_header_only(file.path(d, "empty"), "captures.csv",
                          CC_CAPTURE_HEADER)
  out2 <- file.path(d, "snap2")
  expect_identical(i$cc_main(c(empty, cap, "--out", out2))$occurrences, 1L)
})

test_that("a reused row with a failing status is unavailable", {
  i <- load_importer()
  d <- local_import_dir()
  held <- file.path(d, "data", "raw", "cc", "CC-1", "history", "captures")
  ci_captures(held, list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  ))
  body_path <- file.path("data/raw/cc/CC-1/history/captures",
                         "robots/a.example/20220101000000.txt")
  reusing <- ci_captures(
    file.path(d, "data", "raw", "cc", "CC-2", "captures"), list(),
    reused = list(
      ci_reused_row("https://b.example/robots.txt", "CC-2", "20220201000000",
                    status = 404L, body_path = body_path),
      ci_reused_row("https://c.example/robots.txt", "CC-2", "20220202000000",
                    status = NA, body_path = body_path),
      ci_reused_row("https://d.example/robots.txt", "CC-2", "20220203000000",
                    status = 200L, body_path = body_path)
    )
  )
  out <- file.path(d, "snap")
  i$cc_main(c(held, reusing, "--out", out))
  occ <- ci_occurrences(out)
  expect_identical(
    occ$unavailable_reason,
    c(NA, "non-2xx status 404", "no http status", NA)
  )
  expect_identical(occ$sha256,
                   c(ci_sha(A_BODY), NA, NA, ci_sha(A_BODY)))
  expect_identical(ci_bodies(out)$times_seen, 2L)
})

test_that("edge bytes pass through unchanged", {
  i <- load_importer()
  d <- local_import_dir()
  bodies <- list(
    empty = raw(0),
    nul = as.raw(c(0x55, 0x73, 0x00, 0x65, 0x72)),
    latin1 = as.raw(c(0x55, 0xe9, 0x0a)),
    oversized = charToRaw(strrep("Disallow: /a\n", 40000L))
  )
  rows <- lapply(seq_along(bodies), function(k) {
    ci_row(paste0("https://e", k, ".example/robots.txt"), "CC-1",
           sprintf("2022010%d000000", k),
           file = sprintf("robots/e%d.example/x.txt", k),
           bytes = bodies[[k]])
  })
  out <- file.path(d, "snap")
  i$cc_main(c(ci_captures(file.path(d, "c1"), rows), "--out", out))
  expect_length(ci_body_dirs(out), 4L)
  for (b in bodies) {
    rec <- readRDS(file.path(out, ci_sha(b), "robots.rds"))
    expect_identical(rec$body, b)
    expect_identical(rec$content_type, NA_character_)
  }
  stored <- ci_bodies(out)
  big <- stored$sha256 == ci_sha(bodies$oversized)
  expect_identical(stored$bytes[big], length(bodies$oversized))
})

test_that("a stored body reads back with the harness's record fields", {
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  ))
  out <- file.path(d, "snap")
  i$cc_main(c(cap, "--out", out))
  path <- file.path(out, ci_sha(A_BODY), "robots.rds")
  read <- get("read_corpus_record", envir = i)(path)
  expect_type(read$record, "list")
  expect_setequal(
    names(read$record),
    c("fetch_outcome", "http_status", "content_type", "content_flag",
      "body_truncated", "body")
  )
  row <- get("file_row", envir = i)(1L, ci_sha(A_BODY), read)
  expect_true(row$readable)
  expect_true(row$body_present)
  expect_identical(row$body_bytes, length(A_BODY))
})

test_that("the harness manifest mode accepts the imported snapshot", {
  skip_on_os("windows")
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY),
    ci_row("https://b.example/robots.txt", "CC-2", "20220202000000",
           file = "robots/b.example/20220202000000.txt", bytes = B_BODY)
  ))
  snap <- file.path(d, "snap")
  i$cc_main(c(cap, "--out", snap))
  store <- file.path(d, "store")
  dir.create(store)
  run_r <- normalizePath(corpus_dev_file("run.R"))
  rscript <- file.path(R.home("bin"), "Rscript")
  status <- suppressWarnings(system2(
    rscript, c(shQuote(run_r), "manifest", "--run-id", "imported"),
    env = c(paste0("ROBOTSTXTR_CORPUS=", shQuote(snap)),
            paste0("ROBOTSTXTR_CORPUS_OUT=", shQuote(store))),
    stdout = FALSE, stderr = FALSE
  ))
  expect_identical(status, 0L)
  record <- readRDS(file.path(store, "imported", "record.rds"))
  expect_identical(record$status, "finished")
})

test_that("the importer refuses an output directory inside a git work tree", {
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  ))
  repo <- file.path(d, "repo")
  dir.create(file.path(repo, ".git"), recursive = TRUE)
  out <- file.path(repo, "snap")
  expect_refusal(i$cc_main(c(cap, "--out", out)), "inside the git work tree")
  expect_false(dir.exists(out))
  # A worktree's .git is a file, and still marks a work tree.
  wt <- file.path(d, "wt")
  dir.create(wt)
  writeLines("gitdir: elsewhere", file.path(wt, ".git"))
  expect_refusal(
    i$cc_main(c(cap, "--out", file.path(wt, "snap"))),
    "inside the git work tree"
  )
  expect_refusal(
    i$cc_main(c(cap, "--out", file.path(d, "snap"),
                "--out-truncated", file.path(wt, "trunc"))),
    "inside the git work tree"
  )
})

test_that("the importer creates its outputs owner-only (ROBO-eppzsfql)", {
  skip_on_os("windows")
  # A loose umask, so only the importer's own mode makes the outputs 0700.
  old <- Sys.umask("022")
  on.exit(Sys.umask(old), add = TRUE)
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  ))
  out <- file.path(d, "snap")
  trunc <- file.path(d, "trunc")
  suppressMessages(i$cc_main(c(cap, "--out", out, "--out-truncated", trunc)))
  expect_identical(format(file.info(out)$mode), "700")
  expect_identical(format(file.info(trunc)$mode), "700")
})

test_that("the importer re-checks for a git work tree once it has created", {
  # A `.git` that appears between the check and the creation (ROBO-eppzsfql):
  # the importer refuses and removes both outputs, as harness.R's
  # create_run_dir() does.
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  ))
  repo <- file.path(d, "repo")
  dir.create(repo)
  checked <- i$cc_check_outputs
  i$cc_check_outputs <- function(...) {
    checked(...)
    dir.create(file.path(repo, ".git"))
  }
  out <- file.path(d, "snap")
  trunc <- file.path(repo, "trunc")
  expect_refusal(
    i$cc_main(c(cap, "--out", out, "--out-truncated", trunc)),
    "resolved into the git work tree"
  )
  expect_false(dir.exists(out))
  expect_false(dir.exists(trunc))
})

test_that("the importer refuses to overwrite or nest its outputs", {
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  ))
  out <- file.path(d, "snap")
  dir.create(out)
  writeLines("keep", file.path(out, "keep.txt"))
  expect_refusal(i$cc_main(c(cap, "--out", out)), "already exists")
  expect_identical(list.files(out), "keep.txt")
  expect_refusal(
    i$cc_main(c(cap, "--out", file.path(d, "a"),
                "--out-truncated", file.path(d, "a", "b"))),
    "must not nest"
  )
  expect_refusal(
    i$cc_main(c(cap, "--out", file.path(cap, "snap"))),
    "inside a captures directory"
  )
  expect_refusal(i$cc_main(c(cap)), "--out is required")
  expect_refusal(i$cc_main(c(cap, "--out", file.path(d, "x"), "--bogus")),
                 "unknown argument")
})

test_that("a captures directory without captures.csv is refused", {
  i <- load_importer()
  d <- local_import_dir()
  empty <- file.path(d, "empty")
  dir.create(empty)
  out <- file.path(d, "snap")
  expect_refusal(i$cc_main(c(empty, "--out", out)), "has no captures.csv")
  expect_false(dir.exists(out))
  expect_refusal(
    i$cc_main(c(file.path(d, "missing"), "--out", out)),
    "does not exist"
  )
})

test_that("a body file that escapes its captures directory is refused", {
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/../../escape.txt", bytes = A_BODY)
  ))
  out <- file.path(d, "snap")
  expect_refusal(i$cc_main(c(cap, "--out", out)), "escapes its directory")
  expect_false(dir.exists(out))
  cap2 <- ci_captures(file.path(d, "c2"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "other/a.txt", bytes = A_BODY)
  ))
  expect_refusal(i$cc_main(c(cap2, "--out", out)), "outside robots/")
  expect_false(dir.exists(out))
})

test_that("a captures file missing a required column is refused", {
  i <- load_importer()
  d <- local_import_dir()
  cap <- file.path(d, "c1")
  dir.create(cap)
  writeLines(
    paste(setdiff(CC_CAPTURE_HEADER, "body_sha256"), collapse = ","),
    file.path(cap, "captures.csv")
  )
  out <- file.path(d, "snap")
  expect_refusal(i$cc_main(c(cap, "--out", out)), "body_sha256")
  expect_false(dir.exists(out))
})

test_that("the importer refuses a non-digest and an unknown body directory", {
  i <- load_importer()
  d <- local_import_dir()
  bad_digest <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY,
           sha = "not-a-digest")
  ))
  out <- file.path(d, "snap")
  expect_refusal(i$cc_main(c(bad_digest, "--out", out)), "SHA-256")
  expect_false(dir.exists(out))
  other <- ci_captures(file.path(d, "c2"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "elsewhere/a.example/x.txt", bytes = A_BODY)
  ))
  expect_refusal(i$cc_main(c(other, "--out", out)), "outside robots/")
  expect_false(dir.exists(out))
})

test_that("run from the command line, the importer exits 2 on a refusal", {
  load_importer()
  run_import <- import_runner()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  ))
  repo <- file.path(d, "repo")
  dir.create(file.path(repo, ".git"), recursive = TRUE)
  out_in_repo <- file.path(repo, "snap")
  expect_identical(run_import(cap, "--out", out_in_repo), 2L)
  expect_false(dir.exists(out_in_repo))
  expect_identical(run_import(cap), 2L)
  out <- file.path(d, "snap")
  expect_identical(run_import(cap, "--out", out), 0L)
  expect_length(ci_body_dirs(out), 1L)
})

test_that("the same capture in two directories is counted once", {
  i <- load_importer()
  d <- local_import_dir()
  row <- ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
                file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  one <- ci_captures(file.path(d, "c1"), list(row))
  two <- ci_captures(file.path(d, "c2"), list(row))
  out <- file.path(d, "snap")
  expect_message(
    i$cc_main(c(one, two, "--out", out)),
    "1 duplicate occurrences dropped"
  )
  occ <- ci_occurrences(out)
  expect_identical(nrow(occ), 1L)
  expect_identical(ci_bodies(out)$times_seen, 1L)
  expect_true(is.na(occ$same_second_sha256))
})

test_that("two bodies in the same second in two directories are kept", {
  i <- load_importer()
  d <- local_import_dir()
  one <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  ))
  two <- ci_captures(file.path(d, "c2"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots-extra/a.example/20220101000000.txt", bytes = B_BODY)
  ))
  out <- file.path(d, "snap")
  i$cc_main(c(one, two, "--out", out))
  occ <- ci_occurrences(out)
  expect_identical(occ$sha256, c(ci_sha(B_BODY), ci_sha(A_BODY)))
  expect_identical(occ$same_second_sha256,
                   c(ci_sha(A_BODY), ci_sha(B_BODY)))
})

test_that("capture times are ISO 8601 or the compact form, and nothing else", {
  i <- load_importer()
  got <- i$cc_capture_time(c("2022-09-24T18:29:12Z", "2022-09-24 18:29:12",
                             "2022-09-24T18:29:12", "20220924182912",
                             "2022-02-30T00:00:00Z", "2022-09-24"))
  expect_identical(got, c(rep("2022-09-24T18:29:12Z", 4L), NA, NA))
})

test_that("a captures directory named twice is refused", {
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  ))
  out <- file.path(d, "snap")
  expect_refusal(i$cc_main(c(cap, cap, "--out", out)), "named twice")
  expect_refusal(i$cc_main(c(cap, paste0(cap, "/"), "--out", out)),
                 "named twice")
  expect_false(dir.exists(out))
})

test_that("a row with an empty crawl is refused", {
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY)
  ))
  out <- file.path(d, "snap")
  expect_refusal(i$cc_main(c(cap, "--out", out)), "crawl is empty")
  expect_false(dir.exists(out))
})

test_that("a body_sha256 that differs from its file is counted, not used", {
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY,
           sha = ci_sha(B_BODY)),
    ci_row("https://b.example/robots.txt", "CC-1", "20220102000000",
           file = "robots/b.example/20220102000000.txt", bytes = B_BODY)
  ))
  out <- file.path(d, "snap")
  expect_message(i$cc_main(c(cap, "--out", out)),
                 "1 body_sha256 values differ from their body file")
  occ <- ci_occurrences(out)
  expect_identical(occ$digest_match, c(FALSE, TRUE))
  expect_identical(occ$sha256, c(ci_sha(A_BODY), ci_sha(B_BODY)))
})

test_that("a missing importer fails the suite; only a missing dev/ skips", {
  root <- local_import_dir()
  expect_identical(corpus_dev_state(root), "absent")
  corpus <- file.path(root, "dev", "corpus")
  dir.create(corpus, recursive = TRUE)
  writeLines("", file.path(corpus, "harness.R"))
  expect_identical(corpus_dev_state(root), "partial")
  writeLines("", file.path(corpus, "import-cc.R"))
  expect_identical(corpus_dev_state(root), "present")
})

test_that("a URL that is not valid UTF-8 is unavailable, not a refusal", {
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY),
    ci_row("https://b.example/robots.txt", "CC-1", "20220102000000",
           file = "robots/b.example/20220102000000.txt", bytes = B_BODY)
  ))
  # The first capture's URL becomes "https://" then 0xff, not valid UTF-8.
  ci_invalid_after(file.path(cap, "captures.csv"), "https://")
  out <- file.path(d, "snap")
  expect_identical(i$cc_main(c(cap, "--out", out))$occurrences, 2L)
  occ <- ci_occurrences(out)
  # The bad row has no scope, sorts last, and its body is not read.
  expect_identical(occ$unavailable, c(FALSE, TRUE))
  expect_identical(occ$unavailable_reason, c(NA, "url is not valid UTF-8"))
  expect_identical(occ$scope[[2L]], NA_character_)
  expect_identical(occ$sha256, c(ci_sha(B_BODY), NA))
  expect_identical(ci_body_dirs(out), ci_sha(B_BODY))
})

test_that("a body file that resolves outside its captures directory is held", {
  skip_on_os("windows")
  i <- load_importer()
  d <- local_import_dir()
  outside <- file.path(d, "outside")
  dir.create(outside)
  writeBin(B_BODY, file.path(outside, "20220102000000.txt"))
  writeBin(B_BODY, file.path(outside, "body.txt"))
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY),
    ci_row("https://s.example/robots.txt", "CC-1", "20220102000000",
           file = "robots/s.example/20220102000000.txt"),
    ci_row("https://f.example/robots.txt", "CC-1", "20220103000000",
           file = "robots/f.example/20220103000000.txt")
  ))
  # robots/s.example is a directory link out of the captures directory;
  # robots/f.example/<file> is a file link to a file outside it.
  file.symlink(outside, file.path(cap, "robots", "s.example"))
  dir.create(file.path(cap, "robots", "f.example"))
  file.symlink(file.path(outside, "body.txt"),
               file.path(cap, "robots", "f.example",
                         "20220103000000.txt"))
  out <- file.path(d, "snap")
  i$cc_main(c(cap, "--out", out))
  occ <- ci_occurrences(out)
  reason_of <- function(host) {
    occ$unavailable_reason[occ$host == host]
  }
  expect_identical(reason_of("s.example"),
                   "body file outside its captures directory")
  expect_identical(reason_of("f.example"),
                   "body file outside its captures directory")
  expect_identical(reason_of("a.example"), NA_character_)
  # The bytes behind the links are not stored.
  expect_identical(ci_body_dirs(out), ci_sha(A_BODY))
})

test_that("a robots-truncated body is truncated and held in --out-truncated", {
  i <- load_importer()
  d <- local_import_dir()
  cut <- charToRaw("User-agent: *\nDisallow: /cut")
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://t.example/robots.txt", "CC-1", "20220101000000",
           file = "robots-truncated/t.example/20220101000000.txt",
           bytes = cut, truncated = "disconnect")
  ))
  out <- file.path(d, "snap")
  trunc <- file.path(d, "snap-truncated")
  i$cc_main(c(cap, "--out", out, "--out-truncated", trunc))
  expect_identical(ci_body_dirs(out), character())
  expect_identical(ci_body_dirs(trunc), ci_sha(cut))
  rec <- readRDS(file.path(trunc, ci_sha(cut), "robots.rds"))
  expect_true(rec$body_truncated)
  occ <- ci_occurrences(out)
  expect_false(occ$unavailable)
  expect_true(occ$truncated)
  expect_identical(occ$sha256, ci_sha(cut))
})

test_that("a robots-truncated body without --out-truncated is unavailable", {
  i <- load_importer()
  d <- local_import_dir()
  cut <- charToRaw("User-agent: *\nDisallow: /cut")
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://t.example/robots.txt", "CC-1", "20220101000000",
           file = "robots-truncated/t.example/20220101000000.txt",
           bytes = cut, truncated = "disconnect")
  ))
  out <- file.path(d, "snap")
  expect_message(
    i$cc_main(c(cap, "--out", out)),
    "truncated bodies not stored \\(no --out-truncated\\): 1 occurrences"
  )
  expect_identical(ci_body_dirs(out), character())
  occ <- ci_occurrences(out)
  expect_true(occ$unavailable)
  expect_identical(occ$unavailable_reason,
                   "truncated, not stored (no --out-truncated)")
  expect_identical(occ$sha256, ci_sha(cut))
})

test_that("a robots-truncated body with no content_truncated is counted", {
  i <- load_importer()
  d <- local_import_dir()
  cut <- charToRaw("User-agent: *\nDisallow: /cut")
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://t.example/robots.txt", "CC-1", "20220101000000",
           file = "robots-truncated/t.example/20220101000000.txt",
           bytes = cut)
  ))
  out <- file.path(d, "snap")
  trunc <- file.path(d, "snap-truncated")
  expect_message(
    i$cc_main(c(cap, "--out", out, "--out-truncated", trunc)),
    "1 occurrences under robots-truncated/ have an empty content_truncated"
  )
  expect_identical(ci_body_dirs(trunc), ci_sha(cut))
  occ <- ci_occurrences(out)
  expect_true(occ$truncated)
  expect_false(occ$unavailable)
})

test_that("a robots-truncated body that links outside its directory is held", {
  skip_on_os("windows")
  i <- load_importer()
  d <- local_import_dir()
  outside <- file.path(d, "outside")
  dir.create(outside)
  writeBin(B_BODY, file.path(outside, "body.txt"))
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://t.example/robots.txt", "CC-1", "20220101000000",
           file = "robots-truncated/t.example/20220101000000.txt",
           truncated = "disconnect", sha = ci_sha(B_BODY))
  ))
  dir.create(file.path(cap, "robots-truncated", "t.example"), recursive = TRUE)
  file.symlink(file.path(outside, "body.txt"),
               file.path(cap, "robots-truncated", "t.example",
                         "20220101000000.txt"))
  out <- file.path(d, "snap")
  trunc <- file.path(d, "snap-truncated")
  i$cc_main(c(cap, "--out", out, "--out-truncated", trunc))
  occ <- ci_occurrences(out)
  expect_identical(occ$unavailable_reason,
                   "body file outside its captures directory")
  expect_identical(ci_body_dirs(trunc), character())
  expect_identical(ci_body_dirs(out), character())
})

test_that("a row with no body file and a non-2xx status is unavailable", {
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(file.path(d, "c1"), list(
    ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
           file = "robots/a.example/20220101000000.txt", bytes = A_BODY),
    ci_row("https://r.example/robots.txt", "CC-1", "20220102000000",
           status = 301L, sha = ci_sha(B_BODY)),
    ci_row("https://s.example/robots.txt", "CC-1", "20220103000000",
           status = 404L, sha = ci_sha(C_BODY))
  ))
  out <- file.path(d, "snap")
  expect_identical(i$cc_main(c(cap, "--out", out))$occurrences, 3L)
  occ <- ci_occurrences(out)
  expect_identical(occ$unavailable_reason,
                   c(NA, "non-2xx status 301", "non-2xx status 404"))
  expect_identical(occ$sha256, c(ci_sha(A_BODY), NA, NA))
  expect_identical(ci_body_dirs(out), ci_sha(A_BODY))
})
