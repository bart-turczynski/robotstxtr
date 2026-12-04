# ROBO-wkxsizby: robots_compare_documents(), delivery unit 2 of
# design/document-comparison.md (documents, bytes, capabilities). Offline:
# URL rows go through the fake at the ssrfr boundary (helper-fake-ssrfr.R),
# or never reach robots_compare_fetches() at all.
#
# Symmetry rule: not testable per engine for bytes. Body labels,
# `bytes_equal` and `lexical_kinds` read bytes only, reader-neutral, so the
# google, bing and yandex profiles have nothing to differ on. The `readers`
# table is per reader and is tested for google, bing and yandex alike.

# --- Helpers ------------------------------------------------------------------

# A documents frame of `body` rows from character bodies (bytes as written).
body_docs <- function(..., order = NULL, ids = NULL) {
  bodies <- lapply(list(...), function(b) if (is.raw(b)) b else charToRaw(b))
  n <- length(bodies)
  docs <- data.frame(
    document_id = if (is.null(ids)) sprintf("d%d", seq_len(n)) else ids,
    stringsAsFactors = FALSE
  )
  docs$body <- I(bodies)
  docs$order <- if (is.null(order)) seq_len(n) else order
  docs
}

# The comparison at the only level this unit builds.
cmp_bytes <- function(documents, ...) {
  robots_compare_documents(
    documents, tokens = "Googlebot", levels = "bytes",
    derive_probes = FALSE, ...
  )
}

# The lexical kinds of the one pair between two bodies.
kinds_of <- function(a, b) {
  x <- cmp_bytes(body_docs(a, b))
  x$pairs$lexical_kinds[[1L]]
}

cd_router <- function(routes, recorder) {
  function(req) {
    recorder$urls <- c(recorder$urls, req$url)
    handler <- routes[[req$url]]
    if (is.null(handler)) {
      stop(sprintf("unexpected request URL in mock: %s", req$url))
    }
    handler(req)
  }
}

cd_recorder <- function() {
  e <- new.env(parent = emptyenv())
  e$urls <- character()
  e
}

cd_ok <- function(body) {
  force(body)
  function(req) {
    fake_response(status_code = 200L, url = req$url, body = charToRaw(body))
  }
}

ab <- "User-agent: *\nDisallow: /a\n"
bb <- "User-agent: *\nDisallow: /b\n"

# --- Pin: the contract of the new function -------------------------------------

test_that("two body rows with identical bytes share one body_label", {
  x <- cmp_bytes(body_docs(ab, ab))
  expect_s3_class(x, "robotstxtr_document_comparison")
  expect_identical(x$documents$body_label, c("body_1", "body_1"))
  expect_identical(x$documents$document_status, c("ok", "ok"))
  expect_identical(x$pairs$bytes_equal, TRUE)
  expect_identical(x$pairs$lexical_kinds, list(character()))
})

# --- Call-level input errors abort before any work -----------------------------

test_that("input errors abort before any file read or fetch", {
  local_mocked_bindings(
    robots_compare_fetches = function(...) stop("network reached"),
    cd_read_file = function(...) stop("file read reached")
  )
  docs <- data.frame(
    document_id = c("a", "b"), url = "https://example.com/",
    order = 1:2, stringsAsFactors = FALSE
  )
  run <- function(d = docs, ...) {
    robots_compare_documents(
      d, tokens = "Googlebot", levels = "bytes", derive_probes = FALSE,
      max_requests = 1, ...
    )
  }
  dup <- docs
  dup$document_id <- c("a", "a")
  expect_error(run(dup), class = "robotstxtr_invalid_documents")
  na_id <- docs
  na_id$document_id <- c("a", NA)
  expect_error(run(na_id), class = "robotstxtr_invalid_documents")
  expect_error(run(docs[, c("url", "order")]),
               class = "robotstxtr_invalid_documents")
  two <- docs
  two$text <- c("x", NA)
  expect_error(run(two), class = "robotstxtr_invalid_documents")
  none <- docs
  none$url <- NA_character_
  expect_error(run(none), class = "robotstxtr_invalid_documents")
  typo <- docs
  typo$capture_sate <- "complete"
  expect_error(run(typo), class = "robotstxtr_invalid_documents")
  expect_error(run(readers = "googel"), class = "robotstxtr_invalid_reader")
  expect_error(
    run(readers = c("google", "google")), class = "robotstxtr_invalid_reader"
  )
  expect_error(
    robots_compare_documents(docs, tokens = "*", levels = "bytes",
                             derive_probes = FALSE, max_requests = 1),
    class = "robotstxtr_invalid_tokens"
  )
  expect_error(
    robots_compare_documents(docs, tokens = "Googlebot/2.1", levels = "bytes",
                             derive_probes = FALSE, max_requests = 1),
    class = "robotstxtr_invalid_tokens"
  )
  expect_error(
    robots_compare_documents(docs, levels = "bytes", derive_probes = FALSE),
    class = "robotstxtr_invalid_tokens"
  )
  expect_error(
    run(readers = c("google", "chatgpt"), url_normalization = "none"),
    class = "robotstxtr_reader_conflict"
  )
  expect_error(
    run(readers = "claude", url_normalization = "rfc3986"),
    class = "robotstxtr_reader_conflict"
  )
  expect_error(run(url_normalization = "nfc"),
               class = "robotstxtr_invalid_url_normalization")
  expect_error(run(max_probes = -1), class = "robotstxtr_invalid_max_probes")
  expect_error(
    robots_compare_documents(docs, tokens = "Googlebot", levels = "bytes",
                             derive_probes = NA),
    class = "robotstxtr_invalid_derive_probes"
  )
  expect_error(run(urls = NA_character_), class = "robotstxtr_invalid_urls")
  expect_error(run(timeout = 0), class = "robotstxtr_invalid_timeout")
  expect_error(run(safety_level = "off"),
               class = "robotstxtr_invalid_safety_level")
  expect_error(run(max_bytes = 0), class = "robotstxtr_invalid_max_bytes")
  expect_error(run(fetch_allow_ranges = "nope"),
               class = "robotstxtr_invalid_fetch_allow_ranges")
  expect_error(
    robots_compare_documents(docs, tokens = "Googlebot", levels = "bytes",
                             derive_probes = FALSE, max_requests = -1),
    class = "robotstxtr_invalid_max_requests"
  )
  expect_error(
    robots_compare_documents(docs, tokens = "Googlebot", levels = "bytes",
                             derive_probes = FALSE, max_requests = 1.5),
    class = "robotstxtr_invalid_max_requests"
  )
  expect_error(
    run(pairs = data.frame(from_document_id = "a", to_document_id = "z")),
    class = "robotstxtr_invalid_pairs"
  )
  expect_error(
    run(pairs = data.frame(from_document_id = "a", to_document_id = "b",
                            from_reader = "claude")),
    class = "robotstxtr_invalid_pairs"
  )
  offline <- robots_compare_documents(
    docs, tokens = "Googlebot", levels = "bytes", derive_probes = FALSE,
    url_normalization = "none"
  )
  expect_identical(offline$documents$document_status,
                   c("not_requested", "not_requested"))
})

test_that("levels: bytes is always on, an unbuilt level aborts", {
  docs <- body_docs(ab, bb)
  expect_error(
    robots_compare_documents(docs, tokens = "Googlebot"),
    class = "robotstxtr_level_not_built"
  )
  expect_error(
    robots_compare_documents(docs, tokens = "Googlebot",
                             levels = c("bytes", "decisions"),
                             derive_probes = FALSE),
    class = "robotstxtr_level_not_built"
  )
  expect_error(
    robots_compare_documents(docs, tokens = "Googlebot",
                             levels = "diagnostics", derive_probes = FALSE),
    class = "robotstxtr_level_not_built"
  )
  expect_error(
    robots_compare_documents(docs, tokens = "Googlebot", levels = "bytes"),
    class = "robotstxtr_invalid_levels"
  )
  expect_error(
    robots_compare_documents(docs, tokens = "Googlebot", levels = "decision",
                             derive_probes = FALSE),
    class = "robotstxtr_invalid_levels"
  )
  x <- cmp_bytes(docs)
  expect_identical(attr(x, "levels"), "bytes")
})

# --- Row faults never abort -----------------------------------------------------

test_that("row faults are reported on their row and the rest compare", {
  missing_file <- tempfile(fileext = ".txt")
  docs <- data.frame(
    document_id = c("f", "b1", "b2", "s"),
    file = c(missing_file, NA, NA, NA),
    order = 1:4, stringsAsFactors = FALSE
  )
  docs$body <- I(list(NULL, charToRaw(ab), charToRaw(ab), charToRaw(bb)))
  docs$http_status <- c(NA, 200, NA, 700)
  docs$capture_state <- c(NA, "complete", "partial", NA)
  x <- cmp_bytes(docs)
  d <- x$documents
  expect_identical(
    d$document_status, c("read_error", "ok", "input_invalid", "input_invalid")
  )
  expect_identical(d$body_label, c(NA, "body_1", NA, NA))
  # Given bytes are kept on an invalid row.
  expect_identical(d$body[[4]], charToRaw(bb))
  expect_null(d$body[[1]])
  expect_identical(x$pairs$from_document_id, c("f", "b1", "b2"))
  expect_identical(x$pairs$bytes_equal, c(NA, NA, NA))
})

test_that("a non-2xx row stays ok with its body but has no body label", {
  docs <- body_docs(ab, ab)
  docs$http_status <- c(404, 200)
  x <- cmp_bytes(docs)
  expect_identical(x$documents$document_status, c("ok", "ok"))
  expect_identical(x$documents$http_status, c(404L, 200L))
  expect_identical(x$documents$body_label, c(NA, "body_1"))
  expect_identical(x$documents$body[[1]], charToRaw(ab))
  expect_identical(x$pairs$bytes_equal, NA)
  expect_identical(x$pairs$lexical_kinds, list(NA_character_))
})

# --- URL rows -------------------------------------------------------------------

test_that("an offline call never reaches robots_compare_fetches()", {
  local_mocked_bindings(
    robots_compare_fetches = function(...) stop("network reached"),
    acquire_robots = function(...) stop("network reached")
  )
  docs <- data.frame(
    document_id = c("u1", "u2", "bad"),
    url = c("https://example.com/", "http://example.com/", "not a url"),
    stringsAsFactors = FALSE
  )
  x <- cmp_bytes(docs)
  expect_identical(
    x$documents$document_status,
    c("not_requested", "not_requested", "input_invalid")
  )
  expect_identical(attr(x, "requests_made"), 0L)
  expect_identical(attr(x, "max_requests"), 0L)
  # http and https are two scopes: no default pair across them.
  expect_identical(nrow(x$pairs), 0L)
  expect_true(all(c("fetch_outcome", "effective_url", "redirect_hops") %in%
                    names(x$documents)))
})

test_that("URL rows never exceed max_requests; unreached rows are budget_exhausted", {
  rec <- cd_recorder()
  local_fake_ssrfr(cd_router(list(
    "https://a.example/robots.txt" = cd_ok(ab),
    "https://b.example/robots.txt" = cd_ok(ab),
    "https://c.example/robots.txt" = cd_ok(bb)
  ), rec))
  docs <- data.frame(
    document_id = c("a", "b", "c"),
    url = c("https://a.example/", "https://b.example/", "https://c.example/"),
    stringsAsFactors = FALSE
  )
  x <- cmp_bytes(docs, max_requests = 1)
  expect_length(rec$urls, 1L)
  expect_identical(attr(x, "requests_made"), 1L)
  expect_identical(
    x$documents$document_status, c("ok", "budget_exhausted", "budget_exhausted")
  )
  expect_identical(x$documents$body[[1]], charToRaw(ab))
  expect_identical(x$documents$capture_state, c("complete", NA, NA))
  expect_identical(x$documents$http_status, c(200L, NA, NA))
  expect_identical(x$documents$fetch_outcome, c("fetched", NA, NA))

  rec2 <- cd_recorder()
  local_fake_ssrfr(cd_router(list(
    "https://a.example/robots.txt" = cd_ok(ab),
    "https://b.example/robots.txt" = cd_ok(ab),
    "https://c.example/robots.txt" = cd_ok(bb)
  ), rec2))
  y <- cmp_bytes(docs, max_requests = 5)
  expect_length(rec2$urls, 3L)
  expect_identical(y$documents$body_label, c("body_1", "body_1", "body_2"))
})

test_that("a bad fetch_user_agent marks its row and other URL rows still fetch", {
  rec <- cd_recorder()
  local_fake_ssrfr(cd_router(list(
    "https://a.example/robots.txt" = cd_ok(ab)
  ), rec))
  docs <- data.frame(
    document_id = c("a", "bad"),
    url = c("https://a.example/", "https://b.example/"),
    fetch_user_agent = c(NA, "bad\nagent"),
    stringsAsFactors = FALSE
  )
  x <- cmp_bytes(docs, max_requests = 2)
  expect_identical(x$documents$document_status, c("ok", "input_invalid"))
  expect_identical(rec$urls, "https://a.example/robots.txt")
})

test_that("a refused URL row is fetch_failed", {
  docs <- data.frame(
    document_id = "lo", url = "http://127.0.0.1/", stringsAsFactors = FALSE
  )
  x <- cmp_bytes(docs, max_requests = 1)
  expect_identical(x$documents$document_status, "fetch_failed")
  expect_identical(attr(x, "requests_made"), 0L)
})

test_that("URL rows past the plan cap go in batches under one budget", {
  local_mocked_bindings(compare_max_observations = 2L)
  calls <- new.env(parent = emptyenv())
  calls$budgets <- integer()
  real <- robots_compare_fetches
  local_mocked_bindings(robots_compare_fetches = function(variants,
                                                          max_requests, ...) {
    calls$budgets <- c(calls$budgets, max_requests)
    real(variants, max_requests, ...)
  })
  hosts <- sprintf("https://h%d.example/", 1:5)
  routes <- lapply(seq_along(hosts), function(i) cd_ok(sprintf("b%d", i)))
  names(routes) <- paste0(hosts, "robots.txt")
  rec <- cd_recorder()
  local_fake_ssrfr(cd_router(routes, rec))
  docs <- data.frame(document_id = 1:5, url = hosts, stringsAsFactors = FALSE)
  x <- cmp_bytes(docs, max_requests = 3)
  expect_identical(calls$budgets, c(3L, 1L))
  expect_length(rec$urls, 3L)
  expect_identical(attr(x, "requests_made"), 3L)
  expect_identical(
    x$documents$document_status,
    c("ok", "ok", "ok", "budget_exhausted", "budget_exhausted")
  )
})

# --- Labels, capture state, returning ---------------------------------------------

test_that("a truncated capture shares the label of the same bytes, not the verdict", {
  docs <- body_docs(ab, ab, ab)
  docs$capture_state <- c("complete", "truncated", "complete")
  x <- cmp_bytes(docs)
  expect_identical(x$documents$body_label, rep("body_1", 3L))
  expect_identical(x$pairs$bytes_equal, c(NA, NA))
  expect_identical(x$pairs$lexical_kinds, list(NA_character_, NA_character_))
})

test_that("labels come from one distinct-body grouping pass", {
  calls <- new.env(parent = emptyenv())
  calls$n <- 0L
  real <- matcher_body_groups_v1
  local_mocked_bindings(matcher_body_groups_v1 = function(bodies) {
    calls$n <- calls$n + 1L
    real(bodies)
  })
  x <- cmp_bytes(body_docs(ab, bb, ab, bb))
  expect_identical(calls$n, 1L)
  expect_identical(x$documents$body_label,
                   c("body_1", "body_2", "body_1", "body_2"))
})

test_that("a local A -> B -> A returns; through a file row it is uncertain", {
  x <- cmp_bytes(body_docs(ab, bb, ab, ab))
  expect_identical(x$documents$body_returning,
                   c("FALSE", "FALSE", "TRUE", "FALSE"))

  path <- tempfile(fileext = ".txt")
  on.exit(unlink(path), add = TRUE)
  writeBin(charToRaw(ab), path)
  docs <- data.frame(
    document_id = c("f", "b", "a"), file = c(path, NA, NA), order = 1:3,
    stringsAsFactors = FALSE
  )
  docs$body <- I(list(NULL, charToRaw(bb), charToRaw(ab)))
  y <- cmp_bytes(docs)
  expect_identical(y$documents$capture_state,
                   c("unknown", "complete", "complete"))
  expect_identical(y$documents$body_label, c("body_1", "body_2", "body_1"))
  expect_identical(y$documents$body_returning,
                   c("FALSE", "FALSE", "uncertain"))
  expect_identical(y$pairs$bytes_equal, c(NA, FALSE))

  docs$capture_state <- c("complete", NA, NA)
  z <- cmp_bytes(docs)
  expect_identical(z$documents$body_returning, c("FALSE", "FALSE", "TRUE"))
})

test_that("A -> B -> C -> A returns at the last version, by order not row", {
  cc <- "User-agent: *\nDisallow: /c\n"
  x <- cmp_bytes(body_docs(ab, cc, bb, ab, order = c(4, 2, 3, 1)))
  expect_identical(x$documents$body_returning,
                   c("TRUE", "FALSE", "FALSE", "FALSE"))
  expect_identical(x$pairs$from_document_id, c("d4", "d2", "d3"))
  expect_identical(x$pairs$to_document_id, c("d2", "d3", "d1"))
})

# --- Pairs ----------------------------------------------------------------------

test_that("default pairs run within each set and scope; ties abort", {
  expect_error(cmp_bytes(body_docs(ab, bb, order = c(1, 1))),
               class = "robotstxtr_ambiguous_order")
  docs <- body_docs(ab, bb)
  docs$order <- NULL
  expect_error(cmp_bytes(docs), class = "robotstxtr_ambiguous_order")
  # One document per set and scope needs no order.
  docs$comparison_set <- c("x", "y")
  expect_identical(nrow(cmp_bytes(docs)$pairs), 0L)

  scoped <- body_docs(ab, bb, ab, bb)
  scoped$scheme <- c("HTTPS", "https", "http", NA)
  scoped$host <- c("Example.COM", "example.com", "example.com", NA)
  scoped$port <- c(NA, 443, NA, NA)
  x <- cmp_bytes(scoped)
  # https (default port filled) pairs with itself; http and no scope stand
  # alone.
  expect_identical(x$pairs$from_document_id, "d1")
  expect_identical(x$pairs$to_document_id, "d2")

  bad_scope <- body_docs(ab, bb)
  bad_scope$host <- c("example.com", NA)
  y <- cmp_bytes(bad_scope)
  expect_identical(y$documents$document_status, c("input_invalid", "ok"))
  expect_identical(nrow(y$pairs), 0L)
})

test_that("explicit pairs cross scopes and sets", {
  docs <- body_docs(ab, ab, order = c(NA, NA))
  docs$comparison_set <- c("x", "y")
  x <- cmp_bytes(docs, pairs = data.frame(
    from_document_id = c("d1", "d1"), to_document_id = c("d2", "d2"),
    from_reader = c("google", "bing"), to_reader = c("bing", "bing")
  ))
  expect_identical(x$pairs$pair_id, "pair_1")
  expect_identical(x$pairs$bytes_equal, TRUE)
  expect_identical(x$documents$body_returning, c("FALSE", "FALSE"))
  plan <- cd_plan(1L, 2L, NA_character_, NA_character_, c("google", "bing"))
  expect_identical(plan$reader_pairs$from_reader, c("google", "bing"))
  expect_identical(plan$reader_pairs$to_reader, c("google", "bing"))
})

# --- Many documents -----------------------------------------------------------------

test_that("a 2,000-document manifest reports its failing row and compares the rest", {
  calls <- new.env(parent = emptyenv())
  calls$n <- 0L
  real <- matcher_body_groups_v1
  local_mocked_bindings(matcher_body_groups_v1 = function(bodies) {
    calls$n <- calls$n + 1L
    real(bodies)
  })
  n <- 2000L
  pool <- lapply(sprintf("User-agent: *\nDisallow: /p%d\n", 1:7), charToRaw)
  docs <- data.frame(
    document_id = sprintf("doc%04d", seq_len(n)),
    comparison_set = rep(c("s1", "s2", "s3"), length.out = n),
    order = seq_len(n),
    file = NA_character_,
    stringsAsFactors = FALSE
  )
  bodies <- pool[(seq_len(n) %% 7L) + 1L]
  bodies[1000] <- list(NULL)
  docs$file[1000] <- tempfile(fileext = ".txt")
  docs$body <- I(bodies)
  x <- cmp_bytes(docs)
  expect_identical(calls$n, 1L)
  expect_identical(sum(x$documents$document_status == "read_error"), 1L)
  expect_identical(sum(x$documents$document_status == "ok"), n - 1L)
  expect_identical(length(unique(na.omit(x$documents$body_label))), 7L)
  expect_identical(nrow(x$pairs), n - 3L)
  expect_identical(sum(is.na(x$pairs$bytes_equal)), 2L)
})

# --- Edge bodies and lexical kinds ------------------------------------------------

test_that("edge bodies keep their exact bytes", {
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  invalid_utf8 <- as.raw(c(0x55, 0x3a, 0x20, 0xff, 0xfe, 0x0a))
  nul <- as.raw(c(0x61, 0x00, 0x62, 0x0a))
  bodies <- list(raw(0), bom, invalid_utf8, nul, charToRaw("a\rb\r"))
  docs <- data.frame(document_id = seq_along(bodies), order = seq_along(bodies))
  docs$body <- I(bodies)
  x <- cmp_bytes(docs)
  expect_identical(x$documents$body, bodies)
  expect_identical(x$documents$body_size, c(0L, 3L, 6L, 4L, 4L))
  expect_identical(x$documents$body_label, sprintf("body_%d", 1:5))
  expect_identical(x$pairs$bytes_equal, rep(FALSE, 4L))
  expect_identical(x$pairs$lexical_kinds[[1L]], "bom")

  # A NUL never merges with its neighbors' bytes.
  expect_false(identical(kinds_of(nul, charToRaw("ab\n")), character()))
  expect_identical(kinds_of(nul, as.raw(c(0x61, 0x01, 0x62, 0x0a))),
                   "content")
})

test_that("a latin1-marked text row has the bytes of its UTF-8 spelling", {
  latin <- "Disallow: /caf\xe9\n"
  Encoding(latin) <- "latin1"
  docs <- data.frame(
    document_id = c("t", "b"), text = c(latin, NA), order = 1:2,
    stringsAsFactors = FALSE
  )
  docs$body <- I(list(NULL, charToRaw("Disallow: /café\n")))
  x <- cmp_bytes(docs)
  expect_identical(x$documents$body[[1]],
                   as.raw(c(charToRaw("Disallow: /caf"), 0xc3, 0xa9, 0x0a)))
  expect_identical(x$documents$body_label, c("body_1", "body_1"))
  expect_identical(x$documents$capture_state, c("complete", "complete"))
})

test_that("a body over the reader's limit is labeled by all its bytes", {
  head <- strrep("#", 512000L)
  long_a <- paste0(head, "\nDisallow: /a\n")
  long_b <- paste0(head, "\nDisallow: /b\n")
  x <- cmp_bytes(body_docs(long_a, long_b, long_a))
  expect_identical(x$documents$body_label, c("body_1", "body_2", "body_1"))
  expect_identical(x$pairs$bytes_equal, c(FALSE, FALSE))
  expect_identical(x$pairs$lexical_kinds, list("content", "content"))
  expect_identical(x$documents$body_returning, c("FALSE", "FALSE", "TRUE"))
})

test_that("each lexical kind is found on its own", {
  base <- "User-agent: *\nDisallow: /a\n"
  bom <- c(as.raw(c(0xef, 0xbb, 0xbf)), charToRaw(base))
  expect_identical(kinds_of(base, bom), "bom")
  expect_identical(kinds_of(base, "User-agent: *\r\nDisallow: /a\r\n"),
                   "line_endings")
  expect_identical(kinds_of(base, "User-agent: *\rDisallow: /a\r"),
                   "line_endings")
  expect_identical(kinds_of(base, "User-agent: *\nDisallow: /a"),
                   "line_endings")
  expect_identical(kinds_of(base, "User-agent: *\n\nDisallow: /a\n"),
                   "blank_lines")
  expect_identical(kinds_of(base, "User-agent: *\nDisallow : /a\n"),
                   "whitespace")
  expect_identical(kinds_of(base, "User-agent: *\nDisallow:  /a  \n"),
                   "whitespace")
  expect_identical(kinds_of(base, "User-agent: *\nDisallow: /a # x\n"),
                   "comments")
  expect_identical(kinds_of(base, "# hello\nUser-agent: *\nDisallow: /a\n"),
                   "comments")
  expect_identical(kinds_of(base, "User-agent: *\nDisallow: /b\n"), "content")
  expect_identical(kinds_of(base, "Disallow: /a\nUser-agent: *\n"), "content")
  expect_identical(
    kinds_of(base, "User-agent: *\r\n\r\nDisallow : /a # x\r\n"),
    c("line_endings", "blank_lines", "whitespace", "comments")
  )
  expect_identical(kinds_of("", "\n"), "blank_lines")
})

# --- Readers ------------------------------------------------------------------------

test_that("the readers table has every capability column per reader", {
  x <- cmp_bytes(body_docs(ab), readers = engine_readers_ids_v1())
  r <- x$readers
  expect_identical(r$reader, engine_readers_ids_v1())
  expect_named(r, c(
    "reader", "backend", "revision", "availability", "decisions",
    "selected_group", "rules", "groups", "other_lines", "diagnostics", "note",
    "fidelity_note"
  ))
  contract <- robots_engine_contract_v1()
  expect_identical(r$backend,
                   c("google", "bing", "yandex", "rfc9309", "google", "google"))
  expect_identical(r$revision, unname(contract$matcher_revisions[r$backend]))
  row <- function(id) r[r$reader == id, , drop = FALSE]
  # google, bing and yandex alike: each cell is the reader's own.
  expect_identical(row("google")$decisions, "available")
  expect_identical(row("google")$selected_group, "limited")
  expect_identical(row("google")$other_lines, "not_available: ROBO-itlyjgav")
  expect_identical(row("bing")$decisions, "limited")
  expect_identical(row("bing")$selected_group, "not_available: ROBO-bqfdoimn")
  expect_identical(row("bing")$rules, "not_available: ROBO-itlyjgav")
  expect_identical(row("yandex")$decisions, "limited")
  expect_identical(row("yandex")$groups, "not_available: ROBO-itlyjgav")
  expect_match(row("yandex")$fidelity_note, "class 1")
  expect_identical(r$diagnostics, rep("not_available: reserved", 6L))
  rfc_expected <- if (contract$matcher_availability[["rfc9309"]] ==
                        "available") {
    "available"
  } else {
    "not_available: ROBO-tcgppljp"
  }
  expect_identical(row("rfc9309")$decisions, rfc_expected)
  # Never filled from Google's view.
  for (id in c("bing", "yandex", "rfc9309")) {
    cells <- unlist(row(id)[c("selected_group", "rules", "groups",
                              "other_lines")])
    expect_true(all(startsWith(cells, "not_available: ")))
  }
  default <- cmp_bytes(body_docs(ab))$readers
  expect_identical(default$reader, c("google", "bing", "yandex"))
})

test_that("rfc9309 decisions follow the matcher registry", {
  real <- robots_engine_contract_v1
  local_mocked_bindings(robots_engine_contract_v1 = function() {
    contract <- real()
    contract$matcher_availability[["rfc9309"]] <- "available"
    contract
  })
  r <- cmp_bytes(body_docs(ab), readers = "rfc9309")$readers
  expect_identical(r$decisions, "available")
  expect_identical(r$availability, "available")
  expect_identical(r$selected_group, "not_available: ROBO-tcgppljp")
})
