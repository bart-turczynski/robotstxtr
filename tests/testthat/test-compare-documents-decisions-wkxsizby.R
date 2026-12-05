# ROBO-wkxsizby: robots_compare_documents(), delivery unit 3 of
# design/document-comparison.md (decisions across readers): `cells`,
# `document_cells`, `pair_readers`, `decision_changes` and caller probes.
# Offline: every document is a `body` or `text` row.

# --- Pin: evaluate_rows_v1() reads each row's own evidence row ----------------

# Three evidence rows, listed in an order unlike the rows' source order, so a
# row that read the evidence by its own position would read another body.
test_that("evaluate_rows_v1() matches each row to its own source's body", {
  bodies <- list(
    s3 = "User-agent: *\nAllow: /\nDisallow: /c\n",
    s1 = "User-agent: *\nDisallow: /a\n",
    s2 = "User-agent: *\nDisallow: /b\n"
  )
  evidence <- do.call(rbind, lapply(names(bodies), function(id) {
    supplied_evidence_v1(charToRaw(bodies[[id]]), id)
  }))
  source_id <- c("s2", "s1", "s3", "s1", NA, "s2", "s3")
  url <- paste0("https://x.test/", c("b", "a", "c", "b", "a", "a", "b"))
  url_valid <- !is.na(source_id)
  n <- length(url)
  res <- evaluate_rows_v1(
    url, rep("ExampleBot", n), rep("google", n), rep("google", n), source_id,
    evidence, url_valid, rep(TRUE, n), NA_character_, NA_real_, NA_integer_,
    NA, NA_character_, url_normalization = "rfc3986"
  )
  expect_identical(res$source_id, source_id)
  expect_identical(
    res$url_decision,
    c("disallow", "disallow", "disallow", "allow", NA, "allow", "allow")
  )
  expect_identical(
    res$matched_line, c(2L, 2L, 3L, NA, NA, NA, 2L)
  )
  expect_identical(
    res$matched_rule_type,
    c("disallow", "disallow", "disallow", "none", "unknown", "none", "allow")
  )
})

# --- Helpers ------------------------------------------------------------------
#
# Symmetry rule (design/backend-alignment.md, "Symmetric edge-case checks"):
# each decision fixture runs under google, bing and yandex, each with a token
# its backend decides (`ExampleBot`, `bingbot`, `Yandex`), unless the test
# says why it cannot.

dc_tokens <- c(google = "ExampleBot", bing = "bingbot", yandex = "Yandex")

# A documents frame of `text` rows, in order.
text_docs <- function(..., ids = NULL) {
  texts <- c(...)
  n <- length(texts)
  data.frame(
    document_id = if (is.null(ids)) sprintf("d%d", seq_len(n)) else ids,
    text = texts, order = seq_len(n), stringsAsFactors = FALSE
  )
}

# The comparison at the decisions level, caller probes only.
cmp_decisions <- function(documents, urls, tokens = unname(dc_tokens),
                          ...) {
  robots_compare_documents(
    documents, tokens = tokens, urls = urls,
    levels = c("bytes", "decisions"), derive_probes = FALSE, ...
  )
}

# The rows of `x` (cells or decision_changes) whose token is the one each
# sibling reader decides; `reader_col` names the reader column.
own_token <- function(x, reader_col = "reader") {
  x[x$token == dc_tokens[x[[reader_col]]], , drop = FALSE]
}

d_allow <- "User-agent: *\nAllow: /p\n"
d_none <- "User-agent: *\nDisallow: /x\n"
d_block <- "User-agent: *\nDisallow: /p\n"

# --- One batch per reader -----------------------------------------------------

test_that("each reader is one evaluate_rows_v1() batch over every body", {
  real <- evaluate_rows_v1
  calls <- new.env(parent = emptyenv())
  calls$readers <- character()
  calls$rows <- integer()
  local_mocked_bindings(evaluate_rows_v1 = function(url, ..., reader) {
    calls$readers <- c(calls$readers, reader)
    calls$rows <- c(calls$rows, length(url))
    real(url, ..., reader = reader)
  })
  docs <- text_docs(
    sprintf("User-agent: *\nDisallow: /p%d\n", 1:6), d_block
  )
  x <- cmp_decisions(docs, urls = c("/p1", "/p2"))
  expect_identical(calls$readers, c("google", "bing", "yandex"))
  # 7 distinct bodies x 3 tokens x 2 probes.
  expect_identical(calls$rows, rep(42L, 3L))
  expect_identical(nrow(x$cells), 126L)
})

# --- Decision changes ---------------------------------------------------------

test_that("a default allowance against a matched Allow is a reason change", {
  x <- cmp_decisions(text_docs(d_none, d_allow), urls = "/p")
  changes <- own_token(x$decision_changes, "to_reader")
  expect_identical(changes$to_reader, c("google", "bing", "yandex"))
  for (k in seq_len(nrow(changes))) {
    expect_true("reason" %in% changes$change[[k]])
    expect_false("decision" %in% changes$change[[k]])
  }
  expect_identical(changes$from_reason, rep("default_allow", 3L))
  expect_identical(changes$to_reason, rep("rule_allow", 3L))
  expect_identical(changes$from_url_decision, rep("allow", 3L))
  expect_identical(changes$to_url_decision, rep("allow", 3L))
})

test_that("the U+2028 control from the ticket is a decision change", {
  with_ls <- "User-agent: *\u2028\nDisallow: /private/\u2028\n"
  without <- "User-agent: *\nDisallow: /private/\n"
  x <- cmp_decisions(text_docs(with_ls, without), urls = "/private/x")
  changes <- own_token(x$decision_changes, "to_reader")
  expect_identical(changes$to_reader, c("google", "bing", "yandex"))
  expect_identical(changes$from_url_decision, rep("allow", 3L))
  expect_identical(changes$to_url_decision, rep("disallow", 3L))
  for (k in seq_len(nrow(changes))) {
    expect_true("decision" %in% changes$change[[k]])
  }
})

test_that("equal decisions give no decision_changes row", {
  x <- cmp_decisions(text_docs(d_block, paste0(d_block, "# note\n")),
                     urls = c("/p", "/q"))
  expect_identical(nrow(x$decision_changes), 0L)
  expect_identical(x$pair_readers$n_decision_changes, rep(0L, 3L))
  expect_identical(x$pair_readers$status,
                   c("compared", "partial", "partial"))
})

# --- Readers ------------------------------------------------------------------

test_that("a cross-reader pair never fills a side from the other reader", {
  docs <- text_docs(d_block, d_block)
  pairs <- data.frame(
    from_document_id = "d1", to_document_id = "d2",
    from_reader = c("google", "google", "bing"),
    to_reader = c("bing", "yandex", "yandex"),
    stringsAsFactors = FALSE
  )
  x <- cmp_decisions(docs, urls = "/p", tokens = "Googlebot",
                     pairs = pairs)
  cells <- x$cells
  sibling <- cells[cells$reader != "google", ]
  expect_true(all(is.na(sibling$url_decision)))
  expect_true(all(sibling$reader_status == "not_available: ROBO-bqfdoimn"))
  expect_identical(cells$url_decision[cells$reader == "google"], "disallow")
  expect_identical(x$pair_readers$status, rep("partial", 3L))
  expect_identical(x$pair_readers$n_decision_changes, rep(0L, 3L))
  expect_identical(nrow(x$decision_changes), 0L)
})

test_that("a cross-reader pair compares both readers' own cells", {
  docs <- text_docs(d_block, d_block)
  pairs <- data.frame(
    from_document_id = "d1", to_document_id = "d2",
    from_reader = "google", to_reader = c("bing", "yandex"),
    stringsAsFactors = FALSE
  )
  # A probe every reader reads alike: the pair is compared, but equal.
  x <- cmp_decisions(docs, urls = "/p", tokens = c("bingbot", "Yandex"),
                     pairs = pairs)
  pr <- x$pair_readers
  expect_identical(pr$status, c("partial", "partial"))
  # Only the token each sibling decides is compared: bingbot against bing,
  # Yandex against yandex; both agree with google here.
  expect_identical(pr$n_decision_changes, c(0L, 0L))
})

test_that("an agent reader runs its own URL steps against google's", {
  body <- "User-agent: *\nDisallow: /x/./y\n"
  docs <- text_docs(body, body)
  pairs <- data.frame(
    from_document_id = "d1", to_document_id = "d2",
    from_reader = "google", to_reader = "claude", stringsAsFactors = FALSE
  )
  x <- cmp_decisions(docs, urls = "/x/./y", tokens = "ExampleBot",
                     readers = c("google", "claude"), pairs = pairs)
  cells <- x$cells
  # rfc3986 removes the dot segment; Claude's measured steps keep it.
  expect_identical(cells$url_decision[cells$reader == "google"], "allow")
  expect_identical(cells$url_decision[cells$reader == "claude"], "disallow")
  expect_identical(x$decision_changes$change, list(c(
    "decision", "reason", "deciding_line"
  )))
  expect_identical(x$pair_readers$status, "compared")
  expect_error(
    cmp_decisions(docs, urls = "/x", readers = c("google", "claude"),
                  url_normalization = "none"),
    class = "robotstxtr_reader_conflict"
  )
})

test_that("rfc9309 cells carry the engine's basis columns as they come", {
  docs <- text_docs(d_block)
  x <- cmp_decisions(docs, urls = c("/p", "/q"), tokens = "ExampleBot",
                     readers = "rfc9309")
  direct <- robots_evaluate_text_v1(
    d_block, c("https://scope.invalid/p", "https://scope.invalid/q"),
    "ExampleBot", reader = "rfc9309"
  )$results
  cells <- x$cells
  expect_identical(cells$url_decision, direct$url_decision)
  expect_identical(cells$rfc9309_basis, direct$rfc9309_basis)
  expect_identical(cells$rfc9309_basis_points, direct$rfc9309_basis_points)
  expect_identical(cells$matched_rule_value_raw,
                   direct$matched_rule_value_raw)
  expect_identical(cells$selected_group_lines,
                   rep("not_available: ROBO-tcgppljp", 2L))
  expect_identical(x$readers$decisions, "available")
})

test_that("reader_status maps what a reader cannot supply to its ticket", {
  res <- data.frame(
    url_decision = c("allow", NA, NA, NA, NA),
    matcher_status = c("evaluated", "unsupported_profile", "not_evaluated",
                       "capability_unavailable", "not_evaluated"),
    reason = c("rule_allow", "unsupported_profile",
               "unsupported_product_token",
               "matcher_capability_unavailable", "incomplete_evidence"),
    stringsAsFactors = FALSE
  )
  expect_identical(cd_reader_status(res), c(
    "available", "not_available: ROBO-bqfdoimn",
    "not_available: ROBO-bqfdoimn", "not_available: ROBO-tcgppljp",
    "not_evaluated"
  ))
})

test_that("raw rule value and group lines are never google's value", {
  x <- cmp_decisions(text_docs(d_block), urls = "/p",
                     readers = c("google", "chatgpt", "claude", "bing",
                                 "yandex"))
  cells <- x$cells
  google_like <- cells[cells$reader %in% c("google", "chatgpt", "claude"), ]
  expect_true(all(vapply(google_like$matched_rule_value_raw, identical,
                         logical(1L), "not_available: ROBO-itlyjgav")))
  expect_true(all(google_like$selected_group_lines ==
                    "not_available: ROBO-itlyjgav"))
  sib <- own_token(cells[cells$reader %in% c("bing", "yandex"), ])
  expect_identical(sib$matched_rule_value_raw,
                   list(charToRaw("/p"), charToRaw("/p")))
  expect_true(all(sib$selected_group_lines ==
                    "not_available: ROBO-bqfdoimn"))
})

# --- Capture state and status rows --------------------------------------------

test_that("identical bytes cut and complete share a label, not their cells", {
  docs <- text_docs(d_block, d_block)
  docs$capture_state <- c("complete", "truncated")
  x <- cmp_decisions(docs, urls = "/p")
  expect_identical(x$documents$body_label, c("body_1", "body_1"))
  cells <- own_token(x$cells)
  expect_identical(cells$body_label, rep("body_1", 6L))
  complete <- cells[cells$capture_state == "complete", ]
  cut <- cells[cells$capture_state == "truncated", ]
  expect_identical(complete$reader, c("google", "bing", "yandex"))
  expect_identical(complete$url_decision, rep("disallow", 3L))
  expect_identical(cut$reader, c("google", "bing", "yandex"))
  expect_identical(cut$url_decision, rep(NA_character_, 3L))
  expect_identical(cut$reason, rep("incomplete_evidence", 3L))
  expect_identical(cut$reader_status, rep("not_evaluated", 3L))
  expect_identical(x$document_cells$capture_state, c("complete", "truncated"))
  changes <- own_token(x$decision_changes, "to_reader")
  expect_identical(changes$to_reader, c("google", "bing", "yandex"))
})

test_that("a non-2xx row is decided by each reader's status policy", {
  docs <- data.frame(
    document_id = c("a", "b"), text = c("ignored", d_block),
    http_status = c(404, NA), order = 1:2, stringsAsFactors = FALSE
  )
  x <- cmp_decisions(docs, urls = "/p")
  cells <- own_token(x$cells)
  status <- cells[cells$body_label == "status_404", ]
  expect_identical(status$reader, c("google", "bing", "yandex"))
  expect_true(all(is.na(status$capture_state)))
  # The policy table's 4xx cell per ruleset: allow_all for google and
  # yandex; bing's is a documentation gap.
  expect_identical(status$url_decision, c("allow", NA, "allow"))
  expect_identical(status$reason, c(
    "policy_allow_all", "policy_documentation_gap", "policy_allow_all"
  ))
  expect_identical(x$document_cells$body_label, c("status_404", "body_1"))
})

test_that("a document that is not ok has no cells and is not compared", {
  docs <- data.frame(
    document_id = c("a", "b"), file = c(tempfile(), NA),
    text = c(NA, d_block), order = 1:2, stringsAsFactors = FALSE
  )
  x <- cmp_decisions(docs, urls = "/p")
  expect_identical(x$documents$document_status, c("read_error", "ok"))
  expect_identical(unique(x$cells$body_label), "body_1")
  expect_identical(x$document_cells$document_id, "b")
  expect_identical(x$pair_readers$status, rep("not_compared", 3L))
  expect_identical(x$pair_readers$n_decision_changes, rep(NA_integer_, 3L))
  expect_identical(nrow(x$decision_changes), 0L)
})

# --- URL normalization and probes ---------------------------------------------

test_that("url_normalization none keeps a raw and an escaped probe apart", {
  docs <- text_docs("User-agent: *\nDisallow: /caf%C3%A9\n")
  x <- cmp_decisions(docs, urls = c("/caf%C3%A9", "/caf\u00e9"),
                     url_normalization = "none")
  cells <- own_token(x$cells)
  expect_identical(cells$reader, rep(c("google", "bing", "yandex"), each = 2L))
  expect_identical(cells$url_decision, rep(c("disallow", "allow"), 3L))
})

test_that("a path probe is evaluated once per body, joined per scope", {
  docs <- data.frame(
    document_id = c("http", "https", "bare"),
    text = d_block, scheme = c("http", "https", NA),
    host = c("Example.com", "example.com", NA), port = c(NA, 8443, NA),
    stringsAsFactors = FALSE
  )
  x <- cmp_decisions(docs, urls = c("/p", "https://other.test/p?q"),
                     tokens = "ExampleBot", readers = "google")
  expect_identical(nrow(x$cells), 2L)
  expect_identical(x$cells$url_decision, c("disallow", "disallow"))
  dc <- x$document_cells
  expect_identical(dc$document_id, rep(c("http", "https", "bare"), each = 2L))
  expect_identical(dc$body_label, rep("body_1", 6L))
  expect_identical(dc$url, c(
    "http://example.com/p", "https://other.test/p?q",
    "https://example.com:8443/p", "https://other.test/p?q",
    "https://scope.invalid/p", "https://other.test/p?q"
  ))
  expect_identical(dc$scope_assumed, rep(c(FALSE, FALSE, TRUE), each = 2L))
  expect_identical(x$probes$origin, c("given", "given"))
  expect_identical(attr(x$probes, "dropped"), 0L)
  expect_identical(attr(x$probes, "max_probes"), 256L)
})

test_that("a probe is an absolute URL or a path starting with a slash", {
  expect_error(
    cmp_decisions(text_docs(d_block), urls = "p"),
    class = "robotstxtr_invalid_urls"
  )
  x <- cmp_decisions(text_docs(d_block), urls = c("/p", "/p"))
  expect_identical(x$probes$probe_id, "probe_1")
})

test_that("derived probes need the rules level", {
  expect_error(
    robots_compare_documents(text_docs(d_block), tokens = "ExampleBot",
                             levels = c("bytes", "decisions")),
    class = "robotstxtr_invalid_levels"
  )
  expect_error(
    robots_compare_documents(text_docs(d_block), tokens = "ExampleBot"),
    class = "robotstxtr_level_not_built"
  )
})

test_that("without probes the decision tables are empty and typed", {
  x <- cmp_decisions(text_docs(d_block, d_allow), urls = NULL)
  expect_identical(nrow(x$cells), 0L)
  expect_named(x$cells, cd_cell_columns)
  expect_identical(nrow(x$document_cells), 0L)
  expect_identical(nrow(x$decision_changes), 0L)
  expect_identical(x$pair_readers$n_decision_changes, rep(0L, 3L))
  bytes <- robots_compare_documents(
    text_docs(d_block), tokens = "ExampleBot", levels = "bytes",
    derive_probes = FALSE
  )
  expect_null(bytes$cells)
})

# --- Returning ----------------------------------------------------------------

test_that("a decision that returns after a different one is TRUE", {
  x <- cmp_decisions(text_docs(d_block, d_none, d_block), urls = "/p")
  changes <- own_token(x$decision_changes, "to_reader")
  back <- changes[changes$to_document_id == "d3", ]
  expect_identical(back$to_reader, c("google", "bing", "yandex"))
  expect_identical(back$returning, rep("TRUE", 3L))
  first <- changes[changes$to_document_id == "d2", ]
  expect_identical(first$returning, rep("FALSE", 3L))
})

test_that("A, A, A is not returning, though the pair differs", {
  spelled <- paste0(d_block, "# same rules\n")
  docs <- text_docs(d_block, spelled, d_block, d_none,
                    ids = c("a1", "a2", "a3", "other"))
  docs$scheme <- c(NA, NA, NA, "https")
  docs$host <- c(NA, NA, NA, "other.test")
  pairs <- data.frame(from_document_id = "other", to_document_id = "a3")
  x <- cmp_decisions(docs, urls = "/p", pairs = pairs)
  changes <- own_token(x$decision_changes, "to_reader")
  expect_identical(changes$to_reader, c("google", "bing", "yandex"))
  expect_identical(changes$returning, rep("FALSE", 3L))
})

test_that("a recurrence through an unknown capture is uncertain", {
  path <- withr::local_tempfile()
  writeBin(charToRaw(d_none), path)
  docs <- data.frame(
    document_id = c("d1", "d2", "d3"), text = c(d_block, NA, d_block),
    file = c(NA, path, NA), order = 1:3, stringsAsFactors = FALSE
  )
  x <- cmp_decisions(docs, urls = "/p")
  expect_identical(x$documents$capture_state,
                   c("complete", "unknown", "complete"))
  # `unknown` is evaluated as complete.
  expect_identical(unique(x$document_cells$capture_state), "complete")
  changes <- own_token(x$decision_changes, "to_reader")
  back <- changes[changes$to_document_id == "d3", ]
  expect_identical(back$to_reader, c("google", "bing", "yandex"))
  expect_identical(back$returning, rep("uncertain", 3L))
})

test_that("a recurrence with an unknown first occurrence is uncertain", {
  path <- withr::local_tempfile()
  writeBin(charToRaw(d_block), path)
  docs <- data.frame(
    document_id = c("d1", "d2", "d3"), text = c(NA, d_none, d_block),
    file = c(path, NA, NA), order = 1:3, stringsAsFactors = FALSE
  )
  x <- cmp_decisions(docs, urls = "/p")
  changes <- own_token(x$decision_changes, "to_reader")
  back <- changes[changes$to_document_id == "d3", ]
  expect_identical(back$returning, rep("uncertain", 3L))
})

# --- Edge bodies --------------------------------------------------------------

test_that("edge bodies go through the one batch per reader", {
  docs <- data.frame(document_id = c("nul", "bad_utf8", "empty", "status"),
                     order = 1:4, stringsAsFactors = FALSE)
  docs$body <- I(list(
    c(charToRaw("User-agent: *\nDisallow: /p"), as.raw(0), charToRaw("q\n")),
    c(charToRaw("User-agent: *\nDisallow: /p"), as.raw(0xff),
      charToRaw("\n")),
    raw(),
    charToRaw("gone")
  ))
  docs$http_status <- c(NA, NA, NA, 410)
  x <- cmp_decisions(docs, urls = "/p")
  cells <- own_token(x$cells)
  expect_identical(
    unique(cells$body_label), c("body_1", "body_2", "body_3", "status_410")
  )
  empty <- cells[cells$body_label == "body_3", ]
  expect_identical(empty$url_decision, rep("allow", 3L))
  expect_identical(empty$reason, rep("default_allow", 3L))
  expect_true(all(cells$reader_status[cells$body_label != "status_410"] ==
                    "available"))
})

test_that("a body over 512,000 bytes: Google's window, Claude's refusal", {
  big <- paste0(
    "User-agent: *\nDisallow: /p\n", strrep("# padding line\n", 36000L),
    "Disallow: /late\n"
  )
  expect_gt(nchar(big, type = "bytes"), 512000L)
  expect_warning(
    x <- cmp_decisions(text_docs(big), urls = c("/p", "/late"),
                       tokens = "ExampleBot",
                       readers = c("google", "chatgpt", "claude")),
    class = "robotstxtr_claude_host_refused"
  )
  cells <- x$cells
  expect_identical(cells$url_decision[cells$reader == "google"],
                   c("disallow", "allow"))
  expect_identical(cells$url_decision[cells$reader == "chatgpt"],
                   c("disallow", "allow"))
  expect_identical(cells$reason[cells$reader == "claude"],
                   rep("policy_disallow_all", 2L))
})
