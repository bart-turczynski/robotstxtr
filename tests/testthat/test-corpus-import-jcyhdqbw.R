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

# The importer environment, with the harness functions it reuses in its
# parent. The importer's own main block is not run by sys.source().
load_importer <- function() {
  skip_if_not(
    file.exists(corpus_dev_file("import-cc.R")),
    "corpus harness dev/ not present (built package)"
  )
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

# One captures.csv (or reused.csv) row. A row with `bytes` gets its body
# written to `file` by ci_captures(); `sha` defaults to the digest of `bytes`.
ci_row <- function(url, crawl, time, status = 200L, file = NA_character_,
                   bytes = NULL, sha = NULL,
                   content_type = NA_character_) {
  if (is.null(sha)) {
    sha <- if (is.null(bytes)) NA_character_ else ci_sha(bytes)
  }
  list(url = url, crawl = crawl, time = time, status = as.integer(status),
       file = file, bytes = bytes, sha = sha, content_type = content_type)
}

ci_table <- function(rows, body) {
  cols <- list(
    url = vapply(rows, function(r) r$url, character(1)),
    crawl = vapply(rows, function(r) r$crawl, character(1)),
    capture_time = vapply(rows, function(r) r$time, character(1)),
    http_status = vapply(rows, function(r) r$status, integer(1)),
    body_sha256 = vapply(rows, function(r) r$sha, character(1))
  )
  if (body) {
    cols$body_file <- vapply(rows, function(r) r$file, character(1))
    cols$content_type <- vapply(rows, function(r) r$content_type,
                                character(1))
  }
  as.data.frame(cols, stringsAsFactors = FALSE)
}

# One synthetic captures directory under `root`: captures.csv from `rows`,
# reused.csv from `reused` when given, and each row's body bytes written to
# its body file. Empty fields are written empty, so they read back as NA.
ci_captures <- function(root, rows, reused = list()) {
  dir.create(root, recursive = TRUE)
  for (r in rows) {
    if (!is.na(r$file) && !is.null(r$bytes)) {
      path <- file.path(root, r$file)
      dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
      writeBin(r$bytes, path)
    }
  }
  utils::write.csv(ci_table(rows, body = TRUE),
                   file.path(root, "captures.csv"),
                   row.names = FALSE, na = "")
  if (length(reused)) {
    utils::write.csv(ci_table(reused, body = FALSE),
                     file.path(root, "reused.csv"),
                     row.names = FALSE, na = "")
  }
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
                   unavailable_reason = "character",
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

test_that("reused rows resolve to the stored body and count as occurrences", {
  i <- load_importer()
  d <- local_import_dir()
  cap <- ci_captures(
    file.path(d, "c1"),
    list(ci_row("https://a.example/robots.txt", "CC-1", "20220101000000",
                file = "robots/a.example/20220101000000.txt",
                bytes = A_BODY)),
    reused = list(
      ci_row("https://b.example/robots.txt", "CC-1", "20220201000000",
             sha = ci_sha(A_BODY)),
      ci_row("https://c.example/robots.txt", "CC-1", "20220301000000",
             sha = strrep("0", 64))
    )
  )
  out <- file.path(d, "snap")
  i$cc_main(c(cap, "--out", out))
  occ <- ci_occurrences(out)
  expect_identical(nrow(occ), 3L)
  resolved <- occ[occ$kind == "reused" & !occ$unavailable, ]
  expect_identical(resolved$sha256, ci_sha(A_BODY))
  expect_identical(
    occ$unavailable_reason[occ$kind == "reused" & occ$unavailable],
    "reused digest not stored"
  )
  expect_identical(ci_bodies(out)$times_seen, 2L)
  expect_identical(ci_body_dirs(out), ci_sha(A_BODY))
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
  rows <- list(
    ci_row(host, "CC-2", "20230101000000",
           file = "robots/t.example/20230101000000.txt", bytes = B_BODY),
    ci_row(host, "CC-1", "20230101000000",
           file = "robots/t.example/20230101000000.txt", bytes = A_BODY),
    ci_row(host, "CC-1", "20230101000000",
           file = "robots-extra/t.example/20230101000000.txt",
           bytes = C_BODY)
  )
  out <- file.path(d, "snap")
  i$cc_main(c(ci_captures(file.path(d, "c1"), rows), "--out", out))
  occ <- ci_occurrences(out)
  expect_identical(occ$crawl, c("CC-1", "CC-1", "CC-2"))
  expect_identical(
    occ$body_file[occ$crawl == "CC-1"],
    sort(occ$body_file[occ$crawl == "CC-1"], method = "radix")
  )
  # Each same-second row lists the other bodies captured in its second, in
  # occurrence order: the robots-extra row (C) sorts before the robots row (A).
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
           file = "robots-truncated/t.example/20220102000000.txt",
           bytes = cut),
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
    c(NA, NA, "non-2xx status", "body file missing", "no body file")
  )
  expect_identical(occ$truncated, c(FALSE, TRUE, FALSE, FALSE, FALSE))
  # Without --out-truncated the truncated body is recorded, not stored.
  bare <- file.path(d, "snap-bare")
  i$cc_main(c(cap, "--out", bare))
  expect_identical(ci_body_dirs(bare), ci_sha(full))
  bodies <- ci_bodies(bare)
  cut_row <- bodies[bodies$sha256 == ci_sha(cut), ]
  expect_true(cut_row$truncated)
  expect_false(cut_row$in_default)
  expect_false(cut_row$in_truncated)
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
           bytes = bodies[[k]],
           content_type = 'text/plain; charset="utf-8", x')
  })
  out <- file.path(d, "snap")
  i$cc_main(c(ci_captures(file.path(d, "c1"), rows), "--out", out))
  expect_length(ci_body_dirs(out), 4L)
  for (b in bodies) {
    rec <- readRDS(file.path(out, ci_sha(b), "robots.rds"))
    expect_identical(rec$body, b)
    expect_identical(rec$content_type, 'text/plain; charset="utf-8", x')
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
    c("url,crawl,capture_time,http_status,body_file",
      "https://a.example/robots.txt,CC-1,20220101000000,200,robots/a.txt"),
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
