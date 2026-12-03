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

# The harness, then the importer and the inventory, each in its own
# environment: both reuse the harness functions from their parent. A missing
# dev/ skips (the built package); an inventory missing beside the harness
# fails.
ei_load <- function() {
  skip_if(
    !file.exists(ei_dev_file("harness.R")),
    "corpus harness dev/ not present (built package)"
  )
  if (!file.exists(ei_dev_file("encoding-inventory.R"))) {
    testthat::fail("dev/corpus/encoding-inventory.R is missing")
  }
  skip_if_not(
    exists("sha256sum", where = asNamespace("tools"), inherits = FALSE),
    "tools::sha256sum() unavailable (needs R >= 4.5.0)"
  )
  h <- new.env(parent = globalenv())
  sys.source(ei_dev_file("harness.R"), envir = h)
  i <- new.env(parent = h)
  sys.source(ei_dev_file("import-cc.R"), envir = i)
  e <- new.env(parent = h)
  sys.source(ei_dev_file("encoding-inventory.R"), envir = e)
  list(harness = h, importer = i, inventory = e)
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

# ---------------------------------------------------------------------------
# The inventory

# Bytes from pieces: character strings (UTF-8 escapes allowed) and raw vectors.
ei_bytes <- function(...) {
  parts <- list(...)
  unlist(lapply(parts, function(p) if (is.raw(p)) p else charToRaw(p)))
}

# A hand-made snapshot at `dir`: one robots.rds per record (`records`, named
# by digest, each a list written as is) and an occurrences.csv from `occ`.
ei_handmade <- function(dir, records, occ) {
  dir.create(dir)
  for (sha in names(records)) {
    dir.create(file.path(dir, sha))
    saveRDS(records[[sha]], file.path(dir, sha, "robots.rds"))
  }
  utils::write.csv(occ, file.path(dir, "occurrences.csv"), row.names = FALSE,
                   na = "")
  dir
}

# Every rule's value is the NUL-free bytes of its span in the body.
ei_expect_spans <- function(body, rules) {
  for (k in seq_len(nrow(rules))) {
    if (!length(rules$value[[k]])) {
      expect_true(is.na(rules$value_start[[k]]))
      next
    }
    span <- body[rules$value_start[[k]]:rules$value_end[[k]]]
    expect_identical(span[span != as.raw(0L)], rules$value[[k]])
  }
}

# The relation, kinds and uncertainty of the one pair two values make in a
# group, or NULL when they make none.
ei_kinds_of <- function(e, a, b) {
  body <- ei_bytes("User-agent: *\nDisallow: ", a, "\nDisallow: ", b, "\n")
  pairs <- e$ei_scan_body(body)$pairs
  if (!nrow(pairs)) {
    return(NULL)
  }
  as.list(pairs[1L, c("relation", "kinds", "uncertain")])
}

PAIR_BODY <- ei_bytes(
  "User-agent: ExampleBot\nUser-agent: *\n",
  "Disallow: /caf\u00e9\nAllow: /caf%C3%A9\n"
)

test_that("every candidate carries bytes, span, group and occurrence dates", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  snap <- ei_snapshot(env, d, list(
    ei_row("a.example", "20220101000000", "robots/a.example/1.txt", PAIR_BODY),
    ei_row("a.example", "20220301000000", "robots/a.example/2.txt", PAIR_BODY),
    ei_row("b.example", "20220201000000", "robots/b.example/1.txt", PAIR_BODY)
  ))
  inv <- e$ei_inventory(e$ei_read_snapshot(c(snap$out, snap$truncated)))
  cand <- inv$candidates
  expect_true(all(c("sha256", "scope", "first_capture", "last_capture",
                    "occurrences", "state", "rule", "line", "line_start",
                    "line_end", "value_start", "value_end", "directive",
                    "value", "value_hex", "group", "group_line", "agents",
                    "agents_show", "agent_kinds") %in% names(cand)))
  expect_identical(nrow(cand), 4L)
  expect_identical(cand$scope,
                   rep(c("https://a.example", "https://b.example"),
                       each = 2L))
  expect_identical(cand$first_capture,
                   rep(c("2022-01-01T00:00:00Z", "2022-02-01T00:00:00Z"),
                       each = 2L))
  expect_identical(cand$last_capture,
                   rep(c("2022-03-01T00:00:00Z", "2022-02-01T00:00:00Z"),
                       each = 2L))
  expect_identical(cand$occurrences, c(2L, 2L, 1L, 1L))
  expect_identical(cand$directive[1:2], c("disallow", "allow"))
  expect_identical(cand$value[[1L]], charToRaw("/caf\u00e9"))
  expect_identical(cand$value[[2L]], charToRaw("/caf%C3%A9"))
  expect_identical(cand$line[1:2], c(3L, 4L))
  expect_identical(cand$line_start[1:2], c(38L, 55L))
  expect_identical(cand$value_start[1:2], c(48L, 62L))
  ei_expect_spans(PAIR_BODY, cand[1:2, ])
  expect_identical(cand$group[1:2], c(1L, 1L))
  expect_identical(cand$group_line[1:2], c(1L, 1L))
  expect_identical(cand$agents[[1L]],
                   list(charToRaw("ExampleBot"), charToRaw("*")))
  expect_identical(cand$agents_show[[1L]], "ExampleBot|*")
  expect_identical(cand$agent_kinds[[1L]], "token|wildcard")
  expect_identical(unique(cand$state), "complete")
  expect_identical(inv$pairs$kinds, "utf8_escape")
  expect_false(inv$pairs$same_directive)
  occ <- inv$occurrences
  expect_identical(occ$capture_time,
                   c("2022-01-01T00:00:00Z", "2022-03-01T00:00:00Z",
                     "2022-02-01T00:00:00Z"))
})

test_that("missing, NA and mixed truncation metadata read as unknown", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  body <- function(tag) ei_bytes(PAIR_BODY, "Disallow: /", tag, "\n")
  bodies <- lapply(c("absent", "na", "nana", "mixed", "trunc", "full"), body)
  shas <- vapply(bodies, ei_sha, character(1))
  rec <- function(b, ...) c(list(fetch_outcome = "ok", body = b), list(...))
  records <- stats::setNames(list(
    rec(bodies[[1L]]),
    rec(bodies[[2L]], body_truncated = NA),
    rec(bodies[[3L]], body_truncated = c(NA, NA)),
    rec(bodies[[4L]], body_truncated = FALSE),
    rec(bodies[[5L]], body_truncated = FALSE),
    rec(bodies[[6L]], body_truncated = FALSE)
  ), shas)
  occ <- data.frame(
    seq = 1:9,
    scope = "https://a.example",
    capture_time = sprintf("2022-01-0%dT00:00:00Z", 1:9),
    sha256 = shas[c(1L, 2L, 3L, 4L, 4L, 5L, 5L, 6L, 6L)],
    truncated = c(FALSE, FALSE, FALSE, FALSE, NA, TRUE, NA, FALSE, FALSE),
    stringsAsFactors = FALSE
  )
  snap <- ei_handmade(file.path(d, "snap"), records, occ)
  inv <- e$ei_inventory(e$ei_read_snapshot(snap))
  state <- stats::setNames(inv$bodies$state, inv$bodies$sha256)[shas]
  expect_identical(unname(state), c("unknown", "unknown", "unknown",
                                    "unknown", "truncated", "complete"))
  cand_state <- tapply(inv$candidates$state, inv$candidates$sha256, unique)
  expect_identical(as.vector(cand_state[shas]), unname(state))
  occ_state <- inv$occurrences$state[order(inv$occurrences$seq)]
  expect_identical(occ_state, c("unknown", "unknown", "unknown", "complete",
                                "unknown", "truncated", "unknown", "complete",
                                "complete"))
  # occurrences.csv without a truncated column: every state is unknown.
  bare <- ei_handmade(file.path(d, "bare"), records[6L],
                      occ[8:9, setdiff(names(occ), "truncated")])
  bare_inv <- e$ei_inventory(e$ei_read_snapshot(bare))
  expect_identical(bare_inv$bodies$state, "unknown")
  expect_identical(unique(bare_inv$occurrences$state), "unknown")
  # A body with no occurrence at all is unknown too.
  lone <- ei_handmade(file.path(d, "lone"), records[6L], occ[0L, ])
  expect_identical(e$ei_inventory(e$ei_read_snapshot(lone))$bodies$state,
                   "unknown")
})

test_that("values follow the harness's NUL-removal-before-trimming order", {
  env <- ei_load()
  e <- env$inventory
  nul <- as.raw(0L)
  body <- ei_bytes(
    "User-agent: *\n",
    "Disallow: /caf\u00e9", nul, " \n",
    "Disallow:", nul, " /caf%C3%A9\n",
    "Disallow: /caf%c3%a9 ", nul, "\r\n",
    "Disallow: /x", nul, "y\n",
    "Dis", nul, "allow: /z #", nul, "c\n"
  )
  rules <- e$ei_scan_body(body)$rules
  expect_identical(unclass(rules$value), env$harness$rule_values(body))
  expect_identical(unclass(rules$value)[1:3],
                   lapply(c("/caf\u00e9", "/caf%C3%A9", "/caf%c3%a9"),
                          charToRaw))
  ei_expect_spans(body, rules)
  expect_identical(rules$value_end[[1L]], 30L)
  expect_true(all(rules$candidate[1:3]))
  expect_identical(rules$family[1:3], c(1L, 1L, 1L))
})

test_that("groups with no product token are kept and labeled", {
  env <- ei_load()
  e <- env$inventory
  twins <- "Disallow: /caf\u00e9\nDisallow: /caf%C3%A9\n"
  body <- ei_bytes("User-agent:\n", twins, "User-agent: 123\n", twins,
                   "User-agent: /bot\n", twins)
  scan <- e$ei_scan_body(body)
  rules <- scan$rules
  expect_identical(rules$group, rep(1:3, each = 2L))
  expect_true(all(rules$group_tokenless))
  expect_identical(unique(rules$agent_kinds), "no_token")
  expect_identical(rules$agents_show, rep(c("", "123", "/bot"), each = 2L))
  expect_identical(scan$pairs$group, 1:3)
  expect_true(all(rules$candidate))
})

test_that("two bodies captured in one second each keep their occurrence", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  other <- ei_bytes(PAIR_BODY, "Disallow: /extra\n")
  one <- ei_captures(file.path(d, "c1"), list(
    ei_row("a.example", "20220101000000", "robots/a.example/1.txt", PAIR_BODY)
  ))
  two <- ei_captures(file.path(d, "c2"), list(
    ei_row("a.example", "20220101000000", "robots-extra/a.example/1.txt",
           other)
  ))
  out <- file.path(d, "snap")
  suppressMessages(env$importer$cc_main(c(one, two, "--out", out)))
  inv <- e$ei_inventory(e$ei_read_snapshot(out))
  occ <- inv$occurrences
  expect_identical(nrow(occ), 2L)
  expect_setequal(occ$sha256, c(ei_sha(PAIR_BODY), ei_sha(other)))
  expect_identical(unique(occ$capture_time), "2022-01-01T00:00:00Z")
  expect_false(anyNA(occ$same_second_sha256))
  expect_setequal(unique(inv$candidates$sha256), occ$sha256)
})

test_that("each relationship kind is labeled, from a closed set", {
  env <- ei_load()
  e <- env$inventory
  cases <- list(
    utf8_escape = list("/caf\u00e9", "/caf%C3%A9"),
    hex_case = list("/caf%C3%A9", "/caf%c3%a9"),
    unreserved_escape = list("/a~b", "/a%7Eb"),
    reserved_escape = list("/p/q", "/p%2Fq"),
    unsafe_escape = list("/a\"b", "/a%22b"),
    double_encoding = list("/dA", "/d%2541"),
    mixed_escape = list(ei_bytes("/caf", as.raw(0xc3), "%A9"), "/caf%C3%A9"),
    dot_segment = list("/x/../y", "/x/%2E%2E/y"),
    nfc_nfd = list("/caf\u00e9", "/cafe\u0301"),
    malformed_escape = list(ei_bytes("/caf", as.raw(0xe9)), "/caf%E9"),
    transliteration = list("/stra\u00dfe", "/strasse"),
    confusable = list("/\u0430pple", "/apple")
  )
  got <- lapply(cases, function(x) ei_kinds_of(e, x[[1L]], x[[2L]]))
  first <- vapply(got, function(g) {
    strsplit(g$kinds, ";", fixed = TRUE)[[1L]][[1L]]
  }, character(1))
  expect_identical(unname(first), names(cases))
  expect_setequal(names(cases), e$EI_KINDS)
  relation <- vapply(got, `[[`, character(1), "relation")
  lookalike <- c("transliteration", "confusable")
  expect_true(all(relation[lookalike] == "lookalike"))
  expect_true(all(relation[setdiff(names(cases), lookalike)] == "spelling"))
  uncertain <- vapply(got, `[[`, logical(1), "uncertain")
  expect_named(which(uncertain),
                   c("mixed_escape", "malformed_escape"))
})

test_that("an NFC/NFD pair written as escapes is nfc_nfd, not hex_case", {
  env <- ei_load()
  e <- env$inventory
  expect_identical(ei_kinds_of(e, "/caf%C3%A9", "/cafe%cc%81")$kinds,
                   "nfc_nfd")
  expect_identical(ei_kinds_of(e, "/caf%c3%a9", "/caf%65%CC%81")$kinds,
                   "nfc_nfd")
})

test_that("lookalikes never join a spelling family", {
  env <- ei_load()
  e <- env$inventory
  body <- ei_bytes("User-agent: *\n",
                   "Disallow: /caf\u00e9\nDisallow: /caf%C3%A9\n",
                   "Disallow: /cafe\nDisallow: /c\u0430fe\n")
  scan <- e$ei_scan_body(body)
  expect_identical(scan$rules$family, c(1L, 1L, NA, NA))
  look <- scan$pairs[scan$pairs$relation == "lookalike", ]
  look_kinds <- unlist(strsplit(look$kinds, ";", fixed = TRUE))
  expect_true(all(look_kinds %in% c("transliteration", "confusable")))
  expect_identical(sum(scan$pairs$relation == "spelling"), 1L)
  # An accent swap, raw `*` against `%2A`, and `$` against `%24` are no pair.
  expect_null(ei_kinds_of(e, "/caf\u00e9", "/caf\u00e8"))
  expect_null(ei_kinds_of(e, "/a*", "/a%2A"))
  expect_null(ei_kinds_of(e, "/a$", "/a%24"))
})

test_that("malformed escapes are kept as written and never decoded", {
  env <- ei_load()
  e <- env$inventory
  body <- ei_bytes("User-agent: *\n", "Disallow: /a%zz\nDisallow: /a%25zz\n",
                   "Disallow: /b%\nDisallow: /c%C3\nDisallow: /c%c3\n")
  rules <- e$ei_scan_body(body)$rules
  expect_identical(unclass(rules$value),
                   lapply(c("/a%zz", "/a%25zz", "/b%", "/c%C3", "/c%c3"),
                          charToRaw))
  expect_identical(rules$malformed, c(TRUE, FALSE, TRUE, TRUE, TRUE))
  # `%zz` is not `%25zz` decoded; `%C3` alone pairs only with its own
  # spellings, labeled malformed and uncertain.
  expect_identical(rules$candidate, c(FALSE, FALSE, FALSE, TRUE, TRUE))
  got <- ei_kinds_of(e, "/c%C3", "/c%c3")
  expect_identical(got$kinds, "hex_case;malformed_escape")
  expect_true(got$uncertain)
})

test_that("edge bodies scan with exact offsets", {
  env <- ei_load()
  e <- env$inventory
  empty <- e$ei_scan_body(raw())
  expect_identical(nrow(empty$rules), 0L)
  expect_identical(nrow(empty$pairs), 0L)
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  bodies <- list(
    ei_bytes(bom, "Disallow: /caf\u00e9\nDisallow: /caf%C3%A9\n"),
    ei_bytes("User-agent: *\rDisallow: /caf\u00e9\rDisallow: /caf%C3%A9\r"),
    ei_bytes("User-agent: *\nDisallow: /x", as.raw(0xff), "y\n",
             "Disallow: /x%FFy\n"),
    ei_bytes("User-agent: *\nDisallow: /*.caf\u00e9$\n",
             "Disallow: /*.caf%C3%A9$\n")
  )
  scans <- lapply(bodies, e$ei_scan_body)
  for (k in seq_along(bodies)) {
    ei_expect_spans(bodies[[k]], scans[[k]]$rules)
    expect_identical(nrow(scans[[k]]$pairs), 1L)
  }
  expect_true(scans[[1L]]$bom)
  expect_identical(scans[[1L]]$rules$line_start, c(1L, 21L))
  expect_identical(scans[[1L]]$rules$value_start, c(14L, 31L))
  expect_identical(scans[[1L]]$rules$group, c(0L, 0L))
  expect_identical(scans[[2L]]$rules$line, 2:3)
  expect_identical(scans[[2L]]$rules$line_start, c(15L, 32L))
  expect_identical(scans[[2L]]$rules$line_end, c(30L, 51L))
  expect_identical(scans[[3L]]$pairs$kinds, "malformed_escape")
  expect_identical(scans[[4L]]$rules$value[[1L]],
                   charToRaw("/*.caf\u00e9$"))
  expect_identical(scans[[4L]]$pairs$kinds, "utf8_escape")
})

test_that("the source list reads with unknown states and no dates", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  sha <- ei_sha(PAIR_BODY)
  saveRDS(data.frame(sha256 = sha, host = "a.example", snapshot = "s1",
                     kind = "robots", stringsAsFactors = FALSE),
          file.path(d, "source-list.rds"))
  saveRDS(stats::setNames(list(PAIR_BODY), sha), file.path(d, "bodies.rds"))
  inv <- e$ei_inventory(e$ei_read_source(file.path(d, "source-list.rds"),
                                         file.path(d, "bodies.rds")))
  expect_identical(inv$bodies$state, "unknown")
  expect_identical(unique(inv$candidates$state), "unknown")
  expect_identical(unique(inv$candidates$scope), "a.example")
  expect_true(all(is.na(inv$candidates$first_capture)))
  expect_true(all(is.na(inv$occurrences$capture_time)))
})

test_that("the command line writes private tables and refuses a git tree", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  snap <- ei_snapshot(env, d, list(
    ei_row("a.example", "20220101000000", "robots/a.example/1.txt", PAIR_BODY)
  ))
  out <- file.path(d, "inventory")
  expect_message(e$ei_main(c("--snapshot", snap$out, "--out", out)),
                 paste0("1 bodies \\(0 unread\\), 2 candidate rows, 1 pairs ",
                        "\\(0 uncertain\\); 0 occurrences without a sha256 ",
                        "dropped"))
  expect_setequal(list.files(out),
                  c("bodies.csv", "candidates.csv", "pairs.csv",
                    "occurrences.csv", "inventory.rds"))
  cand <- utils::read.csv(file.path(out, "candidates.csv"),
                          stringsAsFactors = FALSE)
  expect_identical(cand$value_hex[[1L]], "2f636166c3a9")
  expect_error(e$ei_main(c("--snapshot", snap$out, "--out", out)),
               "already exists", class = "corpus_harness_refusal")
  # A fake work tree in the temporary directory, as the jcyhdqbw tests build.
  repo <- file.path(d, "repo")
  dir.create(file.path(repo, ".git"), recursive = TRUE)
  inside <- file.path(repo, "never-written")
  expect_error(e$ei_main(c("--snapshot", snap$out, "--out", inside)),
               "git work tree", class = "corpus_harness_refusal")
  expect_false(file.exists(inside))
})

# ROBO-eppzsfql: a `..` in the tail of --out that does not exist yet must not
# carry it past a refusal.
test_that("a .. in a missing --out tail is resolved before the refusals", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  snap <- ei_snapshot(env, d, list(
    ei_row("a.example", "20220101000000", "robots/a.example/1.txt", PAIR_BODY)
  ))
  repo <- file.path(d, "repo")
  dir.create(file.path(repo, ".git"), recursive = TRUE)
  into_repo <- file.path(d, "missing2", "..", "repo", "inv")
  expect_error(e$ei_main(c("--snapshot", snap$out, "--out", into_repo)),
               "git work tree", class = "corpus_harness_refusal")
  expect_false(file.exists(file.path(repo, "inv")))
  expect_false(file.exists(file.path(d, "missing2")))
  into_snap <- file.path(d, "missing1", "..", "snap", "out")
  expect_error(e$ei_main(c("--snapshot", snap$out, "--out", into_snap)),
               "inside an input", class = "corpus_harness_refusal")
  expect_false(file.exists(file.path(snap$out, "out")))
  expect_false(file.exists(file.path(d, "missing1")))
  # A `..` that stays outside every refusal still writes, where it points.
  ok <- file.path(d, "missing3", "..", "inv")
  suppressMessages(e$ei_main(c("--snapshot", snap$out, "--out", ok)))
  expect_true(file.exists(file.path(d, "inv", "inventory.rds")))
  expect_false(file.exists(file.path(d, "missing3")))
})

test_that("the created --out is checked again on its real path", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  repo <- file.path(d, "repo")
  dir.create(file.path(repo, ".git"), recursive = TRUE)
  expect_error(e$ei_write(file.path(repo, "a", "inv"), list()),
               "resolved into the git work tree",
               class = "corpus_harness_refusal")
  expect_identical(list.files(repo, all.files = TRUE, no.. = TRUE), ".git")
  snap <- file.path(d, "snap")
  dir.create(snap)
  expect_error(e$ei_write(file.path(snap, "a", "inv"), list(), snap),
               "resolved into an input", class = "corpus_harness_refusal")
  expect_identical(list.files(snap), character())
})

test_that("a snapshot without occurrences.csv is refused", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  snap <- file.path(d, "snap")
  dir.create(snap)
  expect_error(e$ei_main(c("--snapshot", snap, "--out", file.path(d, "o"))),
               "no occurrences.csv in", class = "corpus_harness_refusal")
  expect_false(file.exists(file.path(d, "o")))
})

test_that("--out under the --source or the --bodies directory is refused", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  sha <- ei_sha(PAIR_BODY)
  src <- file.path(d, "src")
  bod <- file.path(d, "bod")
  dir.create(src)
  dir.create(bod)
  saveRDS(data.frame(sha256 = sha), file.path(src, "s.rds"))
  saveRDS(stats::setNames(list(PAIR_BODY), sha), file.path(bod, "b.rds"))
  args <- c("--source", file.path(src, "s.rds"), "--bodies",
            file.path(bod, "b.rds"), "--out")
  for (dir in c(src, bod)) {
    out <- file.path(dir, "inv")
    expect_error(e$ei_main(c(args, out)), "inside an input",
                 class = "corpus_harness_refusal")
    expect_false(file.exists(out))
  }
})

test_that("a body the source list does not name is listed, as in a snapshot", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  a <- ei_bytes("User-agent: *\nDisallow: /a\nDisallow: /%61\n")
  b <- ei_bytes("User-agent: *\nDisallow: /b\nDisallow: /%62\n")
  inp <- file.path(d, "in")
  dir.create(inp)
  saveRDS(data.frame(sha256 = ei_sha(a), host = "a.example"),
          file.path(inp, "s.rds"))
  saveRDS(stats::setNames(list(a, b), c(ei_sha(a), ei_sha(b))),
          file.path(inp, "b.rds"))
  expect_message(
    inv <- e$ei_main(c("--source", file.path(inp, "s.rds"), "--bodies",
                       file.path(inp, "b.rds"), "--out",
                       file.path(d, "out"))),
    "^2 bodies \\(0 unread\\)"
  )
  orphan <- inv$bodies[inv$bodies$sha256 == ei_sha(b), ]
  expect_identical(nrow(orphan), 1L)
  expect_true(orphan$read)
  expect_identical(orphan$occurrences, 0L)
  expect_identical(orphan$state, "unknown")
  expect_identical(inv$candidates$scope[inv$candidates$sha256 == ei_sha(b)],
                   c(NA_character_, NA_character_))
})

test_that("a snapshot sha256 or directory not a digest is never read", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  sha <- ei_sha(PAIR_BODY)
  rec <- list(fetch_outcome = "ok", body = PAIR_BODY, body_truncated = FALSE)
  # A sha256 that names a path outside the snapshot is refused.
  outside <- file.path(d, "x")
  dir.create(outside)
  saveRDS(rec, file.path(outside, "robots.rds"))
  bad <- ei_handmade(file.path(d, "bad"), stats::setNames(list(rec), sha),
                     data.frame(seq = 1:2, sha256 = c(sha, "../x"),
                                stringsAsFactors = FALSE))
  expect_error(e$ei_read_snapshot(bad), "not a digest: \\.\\./x",
               class = "corpus_harness_refusal")
  # A stray subdirectory is listed as an unread body; its robots.rds is not
  # read.
  stray <- ei_handmade(file.path(d, "stray"),
                       stats::setNames(list(rec, rec), c(sha, "notes")),
                       data.frame(seq = 1L, sha256 = sha,
                                  stringsAsFactors = FALSE))
  inv <- e$ei_inventory(e$ei_read_snapshot(stray))
  read <- stats::setNames(inv$bodies$read, inv$bodies$sha256)
  expect_identical(read[c(sha, "notes")],
                   stats::setNames(c(TRUE, FALSE), c(sha, "notes")))
  expect_identical(unique(inv$candidates$sha256), sha)
})

test_that("occurrences are ordered by scope, then capture time", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  sha <- ei_sha(PAIR_BODY)
  records <- stats::setNames(
    list(list(fetch_outcome = "ok", body = PAIR_BODY, body_truncated = FALSE)),
    sha
  )
  occ <- data.frame(
    seq = c(1L, 2L, 3L, 4L),
    scope = c("https://b.example", "https://a.example", "https://b.example",
              "https://a.example"),
    capture_time = c("2022-03-01T00:00:00Z", "2022-02-01T00:00:00Z",
                     "2022-01-01T00:00:00Z", "2022-01-15T00:00:00Z"),
    sha256 = sha, truncated = FALSE, stringsAsFactors = FALSE
  )
  snap <- ei_handmade(file.path(d, "snap"), records, occ)
  got <- e$ei_inventory(e$ei_read_snapshot(snap))$occurrences
  expect_identical(got$seq, c(4L, 2L, 3L, 1L))
})

test_that("a pair with more than one kind is uncertain", {
  env <- ei_load()
  e <- env$inventory
  two <- ei_kinds_of(e, "/café~", "/caf%C3%A9%7E")
  expect_identical(two$kinds, "utf8_escape;unreserved_escape")
  expect_true(two$uncertain)
  # A confusable that is also a transliteration carries both kinds.
  both <- ei_kinds_of(e, "/strаße", "/strasse")
  expect_identical(both$relation, "lookalike")
  expect_identical(both$kinds, "transliteration;confusable")
  expect_true(both$uncertain)
  expect_false(ei_kinds_of(e, "/a~b", "/a%7Eb")$uncertain)
})

test_that("a group whose agents all have a token is not tokenless", {
  env <- ei_load()
  e <- env$inventory
  body <- ei_bytes("User-agent: ExampleBot\nUser-agent: *\n",
                   "Disallow: /a\nUser-agent:\nDisallow: /b\n")
  rules <- e$ei_scan_body(body)$rules
  expect_identical(rules$group_tokenless, c(FALSE, TRUE))
})

test_that("duplicate values make no pair and stop nothing", {
  env <- ei_load()
  e <- env$inventory
  body <- ei_bytes("User-agent: *\n", "Disallow: /café\n",
                   "Allow: /café\n", "Disallow: /caf%C3%A9\n")
  pairs <- e$ei_scan_body(body)$pairs
  expect_identical(pairs$rule_a, c(1L, 2L))
  expect_identical(pairs$rule_b, c(3L, 3L))
})

test_that("nothing after a raw ? is a dot segment", {
  env <- ei_load()
  e <- env$inventory
  expect_identical(ei_kinds_of(e, "/p?/../q", "/p?/%2E%2E/q")$kinds,
                   "unreserved_escape")
  expect_identical(ei_kinds_of(e, "/p/../q", "/p/%2E%2E/q")$kinds,
                   "dot_segment")
})

test_that("a non-UTF-8 key scans and matches the harness values", {
  env <- ei_load()
  e <- env$inventory
  body <- ei_bytes("Caf", as.raw(0xe9), ": x\nUser-agent: *\n",
                   "Disallow: /a\nDisallow: /%61\n")
  scan <- e$ei_scan_body(body)
  expect_identical(unclass(scan$rules$value), env$harness$rule_values(body))
  expect_identical(scan$pairs$kinds, "unreserved_escape")
})

test_that("raw non-UTF-8 bytes are never transliterated", {
  env <- ei_load()
  e <- env$inventory
  expect_null(ei_kinds_of(e, ei_bytes("/stra", as.raw(0xdf), "e"),
                          "/strasse"))
  expect_null(ei_kinds_of(e, ei_bytes("/", as.raw(0xd8), "l"), "/Ol"))
  expect_identical(ei_kinds_of(e, "/Øl", "/Ol")$kinds,
                   "transliteration")
})

test_that("line numbers count the lines the harness sees", {
  env <- ei_load()
  e <- env$inventory
  nul <- as.raw(0L)
  body <- ei_bytes("User-agent: *\r", nul, "\nDisallow: /a\r", nul,
                   "\nDisallow: /%61\n")
  rules <- e$ei_scan_body(body)$rules
  expect_identical(unclass(rules$value), env$harness$rule_values(body))
  expect_identical(rules$line, 2:3)
  expect_identical(rules$line_start, c(17L, 32L))
  expect_identical(rules$line_end, c(28L, 45L))
  ei_expect_spans(body, rules)
})

test_that("an NA seq is filled without renumbering the others", {
  env <- ei_load()
  e <- env$inventory
  occ <- e$ei_occ_frame(data.frame(seq = c(5L, NA, 7L),
                                   sha256 = c("x", "y", "z"),
                                   stringsAsFactors = FALSE))
  expect_identical(occ$seq, c(5L, 8L, 7L))
  bare <- e$ei_occ_frame(data.frame(sha256 = c("x", "y"),
                                    stringsAsFactors = FALSE))
  expect_identical(bare$seq, 1:2)
})

test_that("each occurrence and scope keeps its own capture state", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  sha <- ei_sha(PAIR_BODY)
  rec <- function(flag) {
    stats::setNames(list(list(fetch_outcome = "ok", body = PAIR_BODY,
                              body_truncated = flag)), sha)
  }
  occ <- data.frame(
    seq = 1:2, scope = c("https://a.example", "https://b.example"),
    capture_time = c("2022-01-01T00:00:00Z", "2022-02-01T00:00:00Z"),
    sha256 = sha, truncated = c(TRUE, FALSE), stringsAsFactors = FALSE
  )
  def <- ei_handmade(file.path(d, "def"), rec(FALSE), occ)
  tr <- ei_handmade(file.path(d, "tr"), rec(TRUE), occ[0L, ])
  inv <- e$ei_inventory(e$ei_read_snapshot(c(def, tr)))
  expect_identical(inv$occurrences$state, c("truncated", "complete"))
  scope_state <- unique(inv$candidates[, c("scope", "state")])
  expect_identical(scope_state$state, c("truncated", "complete"))
  expect_identical(inv$bodies$state, "truncated")
})

test_that("unread bodies and dropped occurrences are counted, not skipped", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  sha <- ei_sha(PAIR_BODY)
  other <- ei_bytes(PAIR_BODY, "Disallow: /x\n")
  sha_other <- ei_sha(other)
  inp <- file.path(d, "in")
  dir.create(inp)
  saveRDS(data.frame(sha256 = c(sha, sha_other, strrep("0", 64L), ""),
                     stringsAsFactors = FALSE),
          file.path(inp, "source-list.rds"))
  # One bare body, one with an attribute, and a digest with no body.
  saveRDS(stats::setNames(list(PAIR_BODY, structure(other, note = "x")),
                          c(sha, sha_other)),
          file.path(inp, "bodies.rds"))
  out <- file.path(d, "inventory")
  expect_message(
    inv <- e$ei_main(c("--source", file.path(inp, "source-list.rds"),
                       "--bodies", file.path(inp, "bodies.rds"),
                       "--out", out)),
    paste0("3 bodies \\(2 unread\\), 2 candidate rows, 1 pairs ",
           "\\(0 uncertain\\); 1 occurrences without a sha256 dropped")
  )
  read <- stats::setNames(inv$bodies$read, inv$bodies$sha256)
  expect_identical(unname(read[c(sha, sha_other)]), c(TRUE, FALSE))
  # A robots.rds body with attributes is unread too.
  snap <- ei_handmade(
    file.path(d, "snap"),
    stats::setNames(list(list(body = structure(PAIR_BODY, note = "x"),
                              body_truncated = FALSE)), sha),
    data.frame(seq = 1L, sha256 = sha, stringsAsFactors = FALSE)
  )
  expect_false(e$ei_inventory(e$ei_read_snapshot(snap))$bodies$read)
})

test_that("--snapshot must be a directory and --out no input's child", {
  env <- ei_load()
  e <- env$inventory
  d <- ei_tmp_dir()
  snap <- ei_snapshot(env, d, list(
    ei_row("a.example", "20220101000000", "robots/a.example/1.txt", PAIR_BODY)
  ))
  csv <- file.path(snap$out, "occurrences.csv")
  expect_error(e$ei_main(c("--snapshot", csv, "--out", file.path(d, "o1"))),
               "not a directory", class = "corpus_harness_refusal")
  inside <- file.path(snap$out, "inventory")
  expect_error(e$ei_main(c("--snapshot", snap$out, "--out", inside)),
               "inside an input", class = "corpus_harness_refusal")
  expect_false(file.exists(inside))
  src <- file.path(d, "src")
  dir.create(src)
  saveRDS(data.frame(sha256 = ei_sha(PAIR_BODY)), file.path(src, "s.rds"))
  saveRDS(stats::setNames(list(PAIR_BODY), ei_sha(PAIR_BODY)),
          file.path(src, "b.rds"))
  expect_error(e$ei_main(c("--source", file.path(src, "s.rds"), "--bodies",
                           file.path(src, "b.rds"), "--out",
                           file.path(src, "inv"))),
               "inside an input", class = "corpus_harness_refusal")
  # An --out under a regular file cannot be created: refused, not ignored.
  blocker <- file.path(d, "blocker")
  writeLines("x", blocker)
  expect_error(e$ei_write(file.path(blocker, "inv"), list()),
               "could not create", class = "corpus_harness_refusal")
})
