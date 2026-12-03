# The encoding-variant candidate inventory under dev/corpus/ (ROBO-orajbfhj):
# its record schema, capture states, NUL ordering, group provenance and
# relationship kinds, on synthetic bodies and synthetic captures directories
# only (example hosts, built in tempfile()).
#
# dev/ is not in the built package, so under R CMD check these tests skip
# (.fleet-ci.yml allowed_skips); they run from the source tree.

ei_dev_file <- function(name) {
  testthat::test_path("..", "..", "dev", "corpus", name)
}

# The harness, then the importer, each in its own environment: the importer
# reuses the harness functions from its parent.
ei_load <- function() {
  skip_if(
    !file.exists(ei_dev_file("harness.R")),
    "corpus harness dev/ not present (built package)"
  )
  skip_if_not(
    exists("sha256sum", where = asNamespace("tools"), inherits = FALSE),
    "tools::sha256sum() unavailable (needs R >= 4.5.0)"
  )
  h <- new.env(parent = globalenv())
  sys.source(ei_dev_file("harness.R"), envir = h)
  i <- new.env(parent = h)
  sys.source(ei_dev_file("import-cc.R"), envir = i)
  list(harness = h, importer = i)
}

# Base-R stand-in for withr: a temporary directory removed when `env` exits.
ei_defer <- function(expr, env) {
  do.call(base::on.exit, list(expr, TRUE, FALSE), envir = env)
}

ei_tmp_dir <- function(env = parent.frame()) {
  dir <- tempfile("encoding-inventory-")
  dir.create(dir)
  ei_defer(bquote(unlink(.(dir), recursive = TRUE)), env)
  dir
}

ei_sha <- function(bytes) {
  tools::sha256sum(bytes = bytes)
}

EI_CAPTURE_HEADER <- c("host", "url", "crawl", "captured_at", "captured",
                       "http_status", "warc_filename", "warc_record_offset",
                       "warc_record_length", "warc_record_id",
                       "warc_payload_digest", "content_truncated",
                       "body_bytes", "body_sha256", "body_file",
                       "source_class", "retrieved_at", "error")

# One captures.csv row. `time` is the compact capture time; `truncated` is
# the content_truncated field ("" when the capture is complete).
ei_row <- function(host, time, file, bytes, truncated = "") {
  list(host = host, time = time, file = file, bytes = bytes,
       truncated = truncated)
}

# A synthetic captures directory at `root`, in the layout import-cc.R reads.
ei_captures <- function(root, rows) {
  dir.create(root, recursive = TRUE)
  iso <- function(t) {
    sub("^([0-9]{4})([0-9]{2})([0-9]{2})([0-9]{2})([0-9]{2})([0-9]{2})$",
        "\\1-\\2-\\3T\\4:\\5:\\6Z", t)
  }
  for (r in rows) {
    path <- file.path(root, r$file)
    dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
    writeBin(r$bytes, path)
  }
  pick <- function(name) {
    vapply(rows, function(r) as.character(r[[name]]), character(1))
  }
  n <- length(rows)
  tbl <- data.frame(
    host = pick("host"),
    url = paste0("https://", pick("host"), "/robots.txt"),
    crawl = rep("CC-1", n),
    captured_at = iso(pick("time")),
    captured = pick("time"),
    http_status = rep("200", n),
    warc_filename = rep("example.warc.gz", n),
    warc_record_offset = rep("1", n),
    warc_record_length = rep("1", n),
    warc_record_id = rep("<urn:uuid:00000000-0000-0000-0000-000000000000>", n),
    warc_payload_digest = rep("sha1:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", n),
    content_truncated = pick("truncated"),
    body_bytes = vapply(rows, function(r) as.character(length(r$bytes)),
                        character(1)),
    body_sha256 = vapply(rows, function(r) ei_sha(r$bytes), character(1)),
    body_file = pick("file"),
    source_class = rep("robots", n),
    retrieved_at = iso(pick("time")),
    error = rep("", n),
    stringsAsFactors = FALSE
  )
  stopifnot(identical(names(tbl), EI_CAPTURE_HEADER))
  utils::write.csv(tbl, file.path(root, "captures.csv"), row.names = FALSE,
                   na = "")
  root
}

# Runs import-cc.R in-process on `rows` and returns the snapshot paths.
ei_snapshot <- function(env, dir, rows) {
  cap <- ei_captures(file.path(dir, "captures"), rows)
  out <- file.path(dir, "snap")
  trunc <- file.path(dir, "snap-truncated")
  suppressMessages(env$importer$cc_main(
    c(cap, "--out", out, "--out-truncated", trunc)
  ))
  list(out = out, truncated = trunc)
}

# The record schema the inventory reads, as import-cc.R writes it today.
test_that("import-cc writes the occurrence columns the inventory reads", {
  env <- ei_load()
  d <- ei_tmp_dir()
  body <- charToRaw("User-agent: *\nDisallow: /a\n")
  snap <- ei_snapshot(env, d, list(
    ei_row("a.example", "20220101000000", "robots/a.example/1.txt", body)
  ))
  occ <- utils::read.csv(file.path(snap$out, "occurrences.csv"),
                         stringsAsFactors = FALSE)
  expect_true(all(c("seq", "scope", "capture_time", "crawl", "kind",
                    "sha256", "truncated", "same_second_sha256") %in%
                    names(occ)))
  rec <- readRDS(file.path(snap$out, ei_sha(body), "robots.rds"))
  expect_identical(rec$body, body)
  expect_false(rec$body_truncated)
})

# The harness's evaluation order: NULs leave the whole body first, then the
# value is trimmed, so a NUL beside whitespace never survives in a value.
test_that("rule_values removes NULs before it trims", {
  env <- ei_load()
  nul <- as.raw(0L)
  body <- c(charToRaw("Disallow: /a"), nul, charToRaw(" \n"),
            charToRaw("Disallow:"), nul, charToRaw(" /b\n"),
            charToRaw("Disallow: /c "), nul, charToRaw("\r\n"))
  expect_identical(env$harness$rule_values(body),
                   lapply(c("/a", "/b", "/c"), charToRaw))
})
