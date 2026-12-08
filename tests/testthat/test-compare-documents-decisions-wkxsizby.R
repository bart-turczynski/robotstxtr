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
  # bing supplies every capability since ROBO-clmquwuo; yandex's selected
  # group still waits (ROBO-yvcpayax).
  expect_identical(x$pair_readers$status,
                   c("compared", "compared", "partial"))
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
  # Since ROBO-bqfdoimn the siblings decide Googlebot by their generic token
  # mode, from their own matcher: each side is its own reader's cell.
  x <- cmp_decisions(docs, urls = "/p", tokens = "Googlebot",
                     pairs = pairs)
  cells <- x$cells
  sibling <- cells[cells$reader != "google", ]
  expect_true(all(sibling$url_decision == "disallow"))
  expect_true(all(sibling$reader_status == "available"))
  expect_true(all(sibling$group_selection_provenance == "project_behavior"))
  expect_true(all(sibling$group_token == "*"))
  expect_identical(cells$url_decision[cells$reader == "google"], "disallow")
  # The selected group's lines are never filled from google's: yandex's
  # wait, bing's come from its own selection and inventory.
  yandex <- sibling[sibling$reader == "yandex", ]
  expect_true(all(vapply(yandex$selected_group_lines, is.character,
                         logical(1L))))
  bing <- sibling[sibling$reader == "bing", ]
  expect_true(all(vapply(bing$selected_group_lines, identical, logical(1L),
                         1:2)))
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
  # google against bing is compared since ROBO-clmquwuo; yandex's selected
  # group still waits.
  expect_identical(pr$status, c("compared", "partial"))
  # Since ROBO-bqfdoimn each sibling decides both tokens (the other one by
  # its generic mode); all agree with google here.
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
  # No open ticket supplies rfc9309's group lines (spec section 7).
  expect_identical(cells$selected_group_lines,
                   rep(list("not_available: reserved"), 2L))
  expect_identical(x$readers$decisions, "available")
  # The matcher decides now (ROBO-tcgppljp landed): no note says otherwise.
  expect_match(x$readers$note, "ROBO-tcgppljp", fixed = TRUE)
  expect_match(x$readers$fidelity_note, "rfc9309 matcher", fixed = TRUE)
  expect_no_match(x$readers$note, "no rfc9309 matcher", fixed = TRUE)
  expect_no_match(x$readers$fidelity_note, "no matcher", fixed = TRUE)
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
    "not_available: ROBO-bqfdoimn", "not_available: reserved",
    "not_evaluated"
  ))
})

test_that("raw rule value and group lines are never google's value", {
  x <- cmp_decisions(text_docs(d_block), urls = "/p",
                     readers = c("google", "chatgpt", "claude", "bing",
                                 "yandex"))
  cells <- x$cells
  google_like <- cells[cells$reader %in% c("google", "chatgpt", "claude"), ]
  # Joined from the parse inventory (unit 4): the matched line's raw bytes
  # and the selected `*` group's lines.
  expect_true(all(vapply(google_like$matched_rule_value_raw, identical,
                         logical(1L), charToRaw("/p"))))
  expect_true(all(vapply(google_like$selected_group_lines, identical,
                         logical(1L), 1:2)))
  sib <- own_token(cells[cells$reader %in% c("bing", "yandex"), ])
  expect_identical(sib$matched_rule_value_raw,
                   list(charToRaw("/p"), charToRaw("/p")))
  # bing joins its own selected group's lines (ROBO-clmquwuo); yandex's
  # wait on its parse inventory.
  expect_identical(sib$selected_group_lines,
                   list(1:2, "not_available: ROBO-yvcpayax"))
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

test_that(paste("url_normalization none keeps a raw and an escaped probe",
                "apart, but the yandex library normalizes the target"), {
  docs <- text_docs("User-agent: *\nDisallow: /caf%C3%A9\n")
  x <- cmp_decisions(docs, urls = c("/caf%C3%A9", "/caf\u00e9"),
                     url_normalization = "none")
  cells <- own_token(x$cells)
  expect_identical(cells$reader, rep(c("google", "bing", "yandex"), each = 2L))
  # robotstxtyandex 0.3.0 writes the raw probe's bytes >= 0x80 as %HH inside
  # the library (Y4/Y7), so the raw probe matches the escaped rule there; the
  # package's url_normalization does not reach that step (ROBO-oxllshcb).
  expect_identical(cells$url_decision, c("disallow", "allow",
                                         "disallow", "allow",
                                         "disallow", "disallow"))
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
  # An absolute probe uses no placeholder, so it assumes no scope.
  expect_identical(dc$scope_assumed,
                   c(FALSE, FALSE, FALSE, FALSE, TRUE, FALSE))
  expect_identical(x$probes$origin, c("given", "given"))
  # Three scopes, so no pair and no component: no cut to report.
  expect_identical(attr(x$probes, "dropped"), integer())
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
  # With the rules level the default call derives them (unit 4).
  x <- robots_compare_documents(text_docs(d_block, d_none),
                                tokens = "ExampleBot")
  expect_true("derived" %in% x$probes$origin)
})

test_that("without probes the decision tables are empty and typed", {
  x <- cmp_decisions(text_docs(d_block, d_allow), urls = NULL)
  expect_identical(nrow(x$cells), 0L)
  expect_named(x$cells, cd_cell_columns)
  expect_identical(nrow(x$document_cells), 0L)
  expect_identical(nrow(x$decision_changes), 0L)
  # Nothing was evaluated, so nothing is claimed equal (review M2).
  expect_identical(x$pair_readers$status, rep("not_compared", 3L))
  expect_identical(x$pair_readers$n_decision_changes, rep(NA_integer_, 3L))
  expect_identical(x$pair_readers$n_rule_changes, rep(NA_integer_, 3L))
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
  path <- tempfile()
  on.exit(unlink(path), add = TRUE)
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
  path <- tempfile()
  on.exit(unlink(path), add = TRUE)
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

# --- Review round 1 (MR 3) ----------------------------------------------------
#
# Where the live engine decides a fetch, the comparator decides the same
# bytes, status and cut the same way (owner principle, 2026-12-05).

dc_readers_tokens <- c(dc_tokens, claude = "Claude-User")

# The live engine's answer on a fetched evidence row, built as a fetch builds
# it: source_evidence_status_v1() reads the termination reason, the outcome
# and the status. `body = NULL` is a fetch that stored nothing.
live_fetched <- function(body, reader, token, status = 200L,
                         truncated = FALSE,
                         termination = if (truncated) "ceiling" else "none",
                         outcome = NULL, terminal = "none",
                         url = "https://scope.invalid/p") {
  if (is.null(outcome)) {
    outcome <- if (status == 206L) {
      "partial_response"
    } else if (status >= 200L && status <= 299L) {
      "fetched"
    } else {
      "http_error"
    }
  }
  ev <- supplied_evidence_v1(if (is.null(body)) raw() else body, "f")
  ev$source_kind <- "fetched"
  ev$body_present <- !is.null(body)
  ev$final_http_status <- status
  ev$body_truncated <- truncated
  ev$termination_reason <- termination
  ev$evidence_status <- source_evidence_status_v1(list(
    safety_block_reason = NA_character_, termination_reason = termination,
    terminal_redirect_reason = terminal, fetch_outcome = outcome,
    http_status = status
  ))
  table <- engine_reader_table_v1()
  row <- table[table$reader == reader, , drop = FALSE]
  res <- suppressWarnings(evaluate_rows_v1(
    url, token, row$robots_policy_ruleset, row$matcher_backend, "f", ev,
    TRUE, TRUE, NA_character_, NA_real_, NA_integer_, NA, NA_character_,
    url_normalization = "rfc3986", reader = reader
  ))
  res[, c("url_decision", "reason", "matcher_status", "matched_line")]
}

# The comparator's one cell for a one-document frame under `reader`.
cmp_cell <- function(docs, reader, ...) {
  x <- suppressWarnings(cmp_decisions(
    docs, urls = "/p", tokens = dc_readers_tokens[[reader]],
    readers = reader, ...
  ))
  cells <- x$cells
  expect_identical(nrow(cells), 1L)
  rownames(cells) <- NULL
  cells[, c("url_decision", "reason", "matcher_status", "matched_line")]
}

body_doc <- function(body, ...) {
  docs <- data.frame(document_id = "a", order = 1, ...,
                     stringsAsFactors = FALSE)
  docs$body <- I(list(body))
  docs
}

big_body <- charToRaw(paste0(
  "User-agent: *\nDisallow: /p\n", strrep("# padding line\n", 36000L)
))
small_body <- charToRaw(d_block)

test_that("a cut capture over 512,000 bytes is decided as a fetch decides it", {
  expect_length(big_body, 540027L)
  # No http_status, cut: a fetched 2xx body (status 200) whose cut has no
  # known cause, which the engine reads as it reads a deadline cut.
  docs <- body_doc(big_body, capture_state = "truncated")
  for (reader in c("google", "bing", "yandex")) {
    expect_identical(
      cmp_cell(docs, reader),
      live_fetched(big_body, reader, dc_tokens[[reader]], truncated = TRUE,
                   termination = "deadline"),
      info = reader
    )
  }
  # Yandex ignores a file over 512,000 bytes; google reads its window.
  expect_identical(cmp_cell(docs, "yandex")$reason, "policy_allow_all")
  expect_identical(cmp_cell(docs, "google")$url_decision, "disallow")
})

test_that("a stored 200 over 512,000 bytes is decided as a fetch decides it", {
  docs <- body_doc(big_body, http_status = 200)
  for (reader in c("google", "bing", "yandex")) {
    expect_identical(
      cmp_cell(docs, reader),
      live_fetched(big_body, reader, dc_tokens[[reader]]),
      info = reader
    )
  }
  expect_identical(cmp_cell(docs, "yandex")$reason, "policy_allow_all")
  # A supplied body of the same bytes reads its rules (spec section 2).
  supplied <- body_doc(big_body)
  expect_identical(cmp_cell(supplied, "yandex")$reason, "rule_disallow")
})

test_that("a stored 206 and 204 go through each reader's status policy", {
  for (status in c(206L, 204L)) {
    docs <- body_doc(small_body, http_status = status)
    for (reader in c("google", "bing", "yandex", "claude")) {
      expect_identical(
        cmp_cell(docs, reader),
        live_fetched(small_body, reader, dc_readers_tokens[[reader]],
                     status = status),
        info = paste(status, reader)
      )
    }
  }
  no_content <- body_doc(small_body, http_status = 204)
  expect_identical(cmp_cell(no_content, "yandex")$reason, "policy_allow_all")
})

test_that("a stored 3xx reads the policy table's protocol-error cell", {
  docs <- body_doc(small_body, http_status = 301)
  for (reader in c("google", "bing", "yandex")) {
    # A 3xx that is not followed is a redirect without a usable target.
    expect_identical(
      cmp_cell(docs, reader),
      live_fetched(NULL, reader, dc_tokens[[reader]], status = 301L,
                   outcome = "redirect_error", terminal = "no_location"),
      info = reader
    )
    expect_false(identical(cmp_cell(docs, reader)$reason,
                           "evidence_not_applicable"))
  }
})

# A fetch that refused a body over max_bytes: nothing stored, the status kept.
mock_too_large <- function(status, env = parent.frame()) {
  local_mocked_bindings(cd_fetch = function(urls, agents, controls) {
    n <- length(urls)
    frame <- cd_fetch_frame(n)
    frame$fetch_outcome[] <- "body_too_large"
    frame$terminal_redirect_reason[] <- "none"
    frame$body_truncated[] <- FALSE
    list(status = rep("ok", n), frame = frame, bodies = vector("list", n),
         http_status = rep(status, n), truncated = rep(FALSE, n),
         requests_made = n)
  }, .env = env)
}

test_that("a URL row over max_bytes no body stored is incomplete, as live", {
  mock_too_large(200L)
  docs <- data.frame(document_id = "a", url = "https://a.example/",
                     stringsAsFactors = FALSE)
  for (reader in c("google", "bing", "yandex")) {
    expect_identical(
      cmp_cell(docs, reader, max_requests = 1),
      live_fetched(NULL, reader, dc_tokens[[reader]],
                   outcome = "body_too_large", termination = "ceiling"),
      info = reader
    )
    expect_identical(cmp_cell(docs, reader, max_requests = 1)$reason,
                     "incomplete_evidence")
  }
  x <- cmp_decisions(docs, urls = "/p", tokens = "ExampleBot",
                     readers = "google", max_requests = 1)
  expect_identical(x$cells$body_label, "status_200")
  expect_identical(x$cells$termination_reason, "ceiling")
  # A refused 3xx body is the fetch's own outcome, not a stored 3xx.
  mock_too_large(301L)
  for (reader in c("google", "bing", "yandex")) {
    expect_identical(cmp_cell(docs, reader, max_requests = 1)$reason,
                     "incomplete_evidence", info = reader)
  }
})

test_that("a URL row cut at the ceiling is decided as the live fetch", {
  # Every request is a.example's robots.txt: one 200 over max_bytes.
  serve_big <- function(req) {
    stopifnot(identical(req$url, "https://a.example/robots.txt"))
    fake_response(status_code = 200L, url = req$url, body = big_body)
  }
  docs <- data.frame(document_id = "a", url = "https://a.example/",
                     stringsAsFactors = FALSE)
  for (reader in c("google", "bing", "yandex")) {
    local_fake_ssrfr(serve_big)
    got <- cmp_cell(docs, reader, max_requests = 1)
    live <- suppressWarnings(robots_evaluate_url_v1(
      "https://a.example/p", dc_tokens[[reader]], reader = reader
    ))$results
    expect_identical(got$url_decision, live$url_decision, info = reader)
    expect_identical(got$reason, live$reason, info = reader)
    expect_identical(got$matcher_status, live$matcher_status, info = reader)
  }
  local_fake_ssrfr(serve_big)
  x <- suppressWarnings(cmp_decisions(docs, urls = "/p", tokens = "Yandex",
                                      readers = "yandex", max_requests = 1))
  expect_identical(x$documents$capture_state, "truncated")
  expect_identical(x$cells$termination_reason, "ceiling")
  expect_identical(x$cells$reason, "policy_allow_all")
})

test_that("cells keep apart what their evidence keeps apart", {
  docs <- data.frame(document_id = c("s", "f", "c"), order = 1:3,
                     http_status = c(NA, 200, NA),
                     capture_state = c("complete", "complete", "truncated"),
                     stringsAsFactors = FALSE)
  docs$body <- I(list(big_body, big_body, big_body))
  x <- cmp_decisions(docs, urls = "/p", tokens = "Yandex", readers = "yandex")
  cells <- x$cells
  expect_identical(cells$body_label, rep("body_1", 3L))
  expect_identical(cells$http_status, c(NA, 200L, 200L))
  expect_identical(cells$termination_reason, c("none", "none", NA))
  expect_identical(cells$reason,
                   c("rule_disallow", "policy_allow_all", "policy_allow_all"))
  dc <- x$document_cells
  expect_identical(dc$http_status, c(NA, 200L, 200L))
  expect_identical(dc$termination_reason, c("none", "none", NA))
  changes <- x$decision_changes
  expect_identical(changes$from_http_status, NA_integer_)
  expect_identical(changes$to_http_status, 200L)
  expect_identical(changes$to_termination_reason, "none")
})

test_that("the claude refusal warning names documents, not internal keys", {
  docs <- data.frame(document_id = c("big_doc", "small_doc"), order = 1:2,
                     stringsAsFactors = FALSE)
  docs$body <- I(list(big_body, small_body))
  seen <- new.env(parent = emptyenv())
  x <- withCallingHandlers(
    cmp_decisions(docs, urls = "/p", tokens = "Claude-User",
                  readers = "claude"),
    robotstxtr_claude_host_refused = function(cnd) {
      seen$w <- cnd
      invokeRestart("muffleWarning")
    }
  )
  expect_s3_class(seen$w, "robotstxtr_claude_host_refused")
  msg <- conditionMessage(seen$w)
  expect_match(msg, "`big_doc`", fixed = TRUE)
  expect_match(msg, "540,027 bytes", fixed = TRUE)
  expect_no_match(msg, "small_doc", fixed = TRUE)
  expect_no_match(msg, "body_", fixed = TRUE)
  expect_no_match(msg, "policy_note", fixed = TRUE)
  expect_no_match(msg, "assumed", fixed = TRUE)
  expect_identical(x$cells$reason, c("policy_disallow_all", "rule_disallow"))
  # Measured on Claude-User only: for another token it is assumed.
  expect_warning(
    cmp_decisions(docs, urls = "/p", tokens = "ExampleBot",
                  readers = "claude"),
    "token other than Claude-User this is assumed",
    class = "robotstxtr_claude_host_refused"
  )
})

# --- Review round 1: comparison lines no other test proves --------------------

test_that("a change of selected group alone is a selected_group change", {
  own <- paste0(
    "User-agent: ExampleBot\nUser-agent: bingbot\nUser-agent: Yandex\n",
    "Disallow: /x\n"
  )
  star <- "User-agent: *\nDisallow: /x\n"
  x <- cmp_decisions(text_docs(own, star), urls = "/p")
  changes <- x$decision_changes
  # google and bing (since ROBO-clmquwuo) report their group; yandex's
  # selected_group capability is not_available (ROBO-yvcpayax), so the same
  # bytes give it no change row.
  expect_identical(unique(changes$from_reader), c("google", "bing"))
  expect_identical(changes$change, rep(list("selected_group"), 6L))
  expect_identical(changes$from_group_token,
                   rep(c("ExampleBot", "bingbot", "Yandex"), 2L))
  expect_identical(changes$to_group_token, rep("*", 6L))
  expect_identical(x$pair_readers$n_decision_changes, c(3L, 3L, 0L))
})

test_that("a change of matcher_status alone is a reason change", {
  real <- evaluate_rows_v1
  local_mocked_bindings(evaluate_rows_v1 = function(url, product_token,
                                                    ruleset, matcher_backend,
                                                    source_id, ...) {
    res <- real(url, product_token, ruleset, matcher_backend, source_id, ...)
    second <- !is.na(res$source_id) & startsWith(res$source_id, "body_2")
    res$matcher_status[second] <- "mocked_status"
    res
  })
  x <- cmp_decisions(text_docs(d_block, paste0(d_block, "# note\n")),
                     urls = "/p")
  changes <- own_token(x$decision_changes, "to_reader")
  expect_identical(changes$to_reader, c("google", "bing", "yandex"))
  expect_identical(changes$change, rep(list("reason"), 3L))
  expect_identical(changes$from_reason, changes$to_reason)
})

test_that("a reader-level gap alone makes a pair partial", {
  # Each reader's own token only, so every cell is supplied: yandex is
  # partial for its selected_group capability alone; bing supplies it
  # since ROBO-clmquwuo.
  for (reader in c("google", "bing", "yandex")) {
    x <- cmp_decisions(text_docs(d_block, d_none), urls = "/p",
                       tokens = dc_tokens[[reader]], readers = reader)
    expect_true(all(x$cells$reader_status == "available"), info = reader)
    expected <- if (reader == "yandex") "partial" else "compared"
    expect_identical(x$pair_readers$status, expected, info = reader)
    expect_identical(x$pair_readers$n_decision_changes, 1L, info = reader)
  }
})

test_that("a cell-level gap alone makes a pair partial", {
  # google's capabilities are never not_available, so only a cell it
  # cannot supply makes its pair partial; no real input gives one, hence
  # the mock. Not testable under yandex: its selected_group capability
  # already makes every pair partial.
  real <- evaluate_rows_v1
  local_mocked_bindings(evaluate_rows_v1 = function(...) {
    res <- real(...)
    res$matcher_status[2L] <- "capability_unavailable"
    res$url_decision[2L] <- NA_character_
    res
  })
  x <- cmp_decisions(text_docs(d_block, d_none), urls = c("/p", "/q"),
                     tokens = "ExampleBot", readers = "google")
  expect_identical(x$cells$reader_status[[2L]], "not_available: reserved")
  expect_identical(x$pair_readers$status, "partial")
  # The unsupplied (token, probe) is not compared; /p still is.
  expect_identical(x$pair_readers$n_decision_changes, 1L)
})

test_that("a change row carries both sides' rule type, group and status", {
  x <- cmp_decisions(text_docs(d_none, d_allow), urls = "/p",
                     tokens = "ExampleBot", readers = "google")
  changes <- x$decision_changes
  expect_identical(changes$from_matched_rule_type, "none")
  expect_identical(changes$to_matched_rule_type, "allow")
  expect_identical(changes$from_group_token, "*")
  expect_identical(changes$to_group_token, "*")
  expect_identical(changes$from_reader_status, "available")
  expect_identical(changes$to_reader_status, "available")
  expect_identical(x$pair_readers$n_rule_changes, NA_integer_)
})

test_that("a document_cells URL leaves out an https default port", {
  docs <- data.frame(
    document_id = c("s", "h"), text = d_block, scheme = c("https", "http"),
    host = "example.com", port = c(443, 80), stringsAsFactors = FALSE
  )
  x <- cmp_decisions(docs, urls = "/p", tokens = "ExampleBot",
                     readers = "google")
  expect_identical(x$document_cells$url,
                   c("https://example.com/p", "http://example.com/p"))
})

test_that("an absolute probe is http or https and assumes no scope", {
  for (bad in c("ftp://x/p", "localhost:80/p")) {
    expect_error(cmp_decisions(text_docs(d_block), urls = bad),
                 class = "robotstxtr_invalid_urls")
  }
  x <- cmp_decisions(text_docs(d_block), urls = c("HTTPS://Other.test/p", "/p"),
                     tokens = "ExampleBot", readers = "google")
  dc <- x$document_cells
  expect_identical(dc$url, c("HTTPS://Other.test/p", "https://scope.invalid/p"))
  expect_identical(dc$scope_assumed, c(FALSE, TRUE))
})

test_that("document_cells is typed with no row", {
  docs <- data.frame(document_id = "a", file = tempfile(),
                     stringsAsFactors = FALSE)
  for (urls in list(NULL, "/p")) {
    dc <- cmp_decisions(docs, urls = urls, tokens = "ExampleBot",
                        readers = "google")$document_cells
    expect_identical(nrow(dc), 0L)
    expect_type(dc$url, "character")
    expect_type(dc$scope_assumed, "logical")
    expect_type(dc$http_status, "integer")
  }
})

# --- Review round 1: the recurrence walk -------------------------------------

# a1, a2, a3 share one set and scope; `other` sits in another scope and is
# paired with a3 only, so a3's change row carries a3's `returning`.
walk_docs <- function(texts, files = c(NA, NA, NA), status = c(NA, NA, NA),
                      order = 1:3) {
  docs <- data.frame(
    document_id = c("a1", "a2", "a3", "other"),
    text = c(texts, d_none), file = c(files, NA),
    http_status = c(status, NA), order = c(order, 1),
    scheme = c(NA, NA, NA, "https"), host = c(NA, NA, NA, "other.test"),
    stringsAsFactors = FALSE
  )
  docs
}
walk_pairs <- data.frame(from_document_id = "other", to_document_id = "a3")

test_that("a document that is not ok stays in the decision walk", {
  docs <- walk_docs(c(d_block, NA, d_block), files = c(NA, tempfile(), NA))
  x <- cmp_decisions(docs, urls = "/p", pairs = walk_pairs)
  expect_identical(x$documents$document_status[[2L]], "read_error")
  changes <- own_token(x$decision_changes, "to_reader")
  expect_identical(changes$to_reader, c("google", "bing", "yandex"))
  expect_identical(changes$returning, rep("uncertain", 3L))
})

test_that("a status cell is a complete version in the decision walk", {
  # A file row: its capture_state is unknown, yet a status cell is sure.
  gone <- tempfile()
  on.exit(unlink(gone), add = TRUE)
  writeBin(charToRaw("gone"), gone)
  docs <- walk_docs(c(d_block, NA, d_block), files = c(NA, gone, NA),
                    status = c(NA, 404, NA))
  x <- cmp_decisions(docs, urls = "/p", pairs = walk_pairs)
  changes <- own_token(x$decision_changes, "to_reader")
  # The 404 cell (allow_all, or bing's documentation gap) is a sure version
  # unlike a1's, so a3 returning to a1's decision is TRUE, not uncertain.
  expect_identical(changes$to_reader, c("google", "bing", "yandex"))
  expect_identical(changes$returning, rep("TRUE", 3L))
})

test_that("a tied order leaves the decision walk NA", {
  docs <- walk_docs(c(d_block, d_none, d_block), order = c(1, 1, 2))
  expect_warning(
    x <- cmp_decisions(docs, urls = "/p", pairs = walk_pairs),
    class = "robotstxtr_recurrence_unordered"
  )
  changes <- own_token(x$decision_changes, "to_reader")
  expect_identical(changes$to_reader, c("google", "bing", "yandex"))
  expect_identical(changes$returning, rep(NA_character_, 3L))
})

# --- Review round 2 -----------------------------------------------------------

test_that("an input_invalid version is never a sure version in the walk", {
  # a2's http_status 999 is rejected: the row is input_invalid with a
  # capture_state of complete, yet its bytes were never evaluated.
  docs <- walk_docs(c(d_block, d_none, d_block), status = c(NA, 999, NA))
  x <- cmp_decisions(docs, urls = "/p", pairs = walk_pairs)
  expect_identical(x$documents$document_status[[2L]], "input_invalid")
  changes <- own_token(x$decision_changes, "to_reader")
  expect_identical(changes$to_reader, c("google", "bing", "yandex"))
  expect_identical(changes$returning, rep("uncertain", 3L))
})

test_that("a fetched 2xx that stored no body is not a sure version", {
  # a2 is a URL row whose 200 body was refused at max_bytes: its evidence is
  # incomplete, so a3 returning to a1's decision through it is uncertain.
  mock_too_large(200L)
  docs <- data.frame(
    document_id = c("a1", "a2", "a3", "other"),
    text = c(d_block, NA, d_block, d_none),
    url = c(NA, "https://a.example/", NA, NA),
    order = c(1, 2, 3, 1),
    scheme = c("https", NA, "https", "https"),
    host = c("a.example", NA, "a.example", "other.test"),
    stringsAsFactors = FALSE
  )
  x <- cmp_decisions(docs, urls = "/p", pairs = walk_pairs, max_requests = 1)
  expect_identical(x$documents$document_status, rep("ok", 4L))
  changes <- own_token(x$decision_changes, "to_reader")
  expect_identical(changes$to_reader, c("google", "bing", "yandex"))
  expect_identical(changes$returning, rep("uncertain", 3L))
})

# A server whose every robots.txt answer is a 301: to the next URL
# (`over_budget` after five hops), to itself (`loop`), or to nowhere
# (`no_location`).
redirect_server <- function(terminal) {
  function(req) {
    location <- switch(terminal,
      over_budget = list(Location = paste0(req$url, "x")),
      loop = list(Location = req$url),
      no_location = list()
    )
    fake_response(status_code = 301L, url = req$url, headers = location)
  }
}

test_that("a URL row ending in a redirect error is decided as live", {
  docs <- data.frame(document_id = "a", url = "https://a.example/",
                     stringsAsFactors = FALSE)
  tokens <- c(dc_readers_tokens, rfc9309 = "ExampleBot")
  cols <- c("url_decision", "reason", "matcher_status", "matched_line")
  for (terminal in c("over_budget", "loop", "no_location")) {
    for (reader in c("google", "bing", "yandex", "claude", "rfc9309")) {
      local_fake_ssrfr(redirect_server(terminal))
      x <- suppressWarnings(cmp_decisions(
        docs, urls = "/p", tokens = tokens[[reader]], readers = reader,
        max_requests = 10
      ))
      info <- paste(terminal, reader)
      expect_identical(x$documents$document_status, "ok", info = info)
      expect_identical(nrow(x$cells), 1L, info = info)
      live <- suppressWarnings(robots_evaluate_url_v1(
        "https://a.example/p", tokens[[reader]], reader = reader
      ))$results
      got <- x$cells[, cols]
      rownames(got) <- NULL
      expect_identical(got, live[, cols], info = info)
      expect_identical(x$cells$http_status, 301L, info = info)
      expect_identical(x$cells$terminal_redirect_reason, terminal,
                       info = info)
    }
  }
  # Live decides these: over_budget is google's allow_all, no_location a
  # documentation gap.
  local_fake_ssrfr(redirect_server("over_budget"))
  x <- cmp_decisions(docs, urls = "/p", tokens = "ExampleBot",
                     readers = "google", max_requests = 10)
  expect_identical(x$cells$reason, "policy_allow_all")
  local_fake_ssrfr(redirect_server("no_location"))
  x <- cmp_decisions(docs, urls = "/p", tokens = "ExampleBot",
                     readers = "google", max_requests = 10)
  expect_identical(x$cells$reason, "policy_documentation_gap")
})

test_that("a redirect error's evidence carries what the live fetch's does", {
  # No reader's policy reads the final status of a redirect error today, so
  # the decision pins above cannot see it: compare the evidence itself.
  cols <- c("legacy_fetch_outcome", "legacy_http_status", "final_http_status",
            "terminal_redirect_reason", "redirect_count", "body_present",
            "termination_reason", "evidence_status")
  docs <- data.frame(document_id = "a", url = "https://a.example/",
                     stringsAsFactors = FALSE)
  seen <- new.env(parent = emptyenv())
  real <- evaluate_rows_v1
  local_mocked_bindings(evaluate_rows_v1 = function(url, product_token,
                                                    ruleset, matcher_backend,
                                                    source_id, evidence,
                                                    ...) {
    seen$evidence <- evidence
    real(url, product_token, ruleset, matcher_backend, source_id, evidence,
         ...)
  })
  for (terminal in c("over_budget", "loop", "no_location")) {
    local_fake_ssrfr(redirect_server(terminal))
    cmp_decisions(docs, urls = "/p", tokens = "ExampleBot",
                  readers = "google", max_requests = 10)
    got <- seen$evidence[, cols]
    live <- robots_evaluate_url_v1("https://a.example/p", "ExampleBot",
                                   reader = "google")$evidence
    rownames(got) <- NULL
    rownames(live) <- NULL
    expect_identical(got, live[, cols], info = terminal)
    expect_identical(got$final_http_status, 301L, info = terminal)
  }
})

test_that("a URL over_budget 301 and a stored 301 land in two cells", {
  local_fake_ssrfr(redirect_server("over_budget"))
  docs <- data.frame(document_id = c("u", "s"), order = 1:2,
                     url = c("https://a.example/", NA),
                     http_status = c(NA, 301), stringsAsFactors = FALSE)
  docs$body <- I(list(NULL, small_body))
  for (reader in c("google", "bing", "yandex")) {
    x <- cmp_decisions(docs, urls = "/p", tokens = dc_tokens[[reader]],
                       readers = reader, max_requests = 10)
    cells <- x$cells
    expect_identical(nrow(cells), 2L, info = reader)
    expect_identical(cells$body_label, rep("status_301", 2L), info = reader)
    expect_identical(cells$terminal_redirect_reason,
                     c("over_budget", "no_location"), info = reader)
    expect_identical(x$document_cells$terminal_redirect_reason,
                     c("over_budget", "no_location"), info = reader)
    expect_identical(cells$reason[[2L]], "policy_documentation_gap",
                     info = reader)
  }
})

test_that("a stored 300 is a redirect without a usable target, as live", {
  docs <- body_doc(small_body, http_status = 300)
  for (reader in c("google", "bing", "yandex")) {
    expect_identical(
      cmp_cell(docs, reader),
      live_fetched(NULL, reader, dc_tokens[[reader]], status = 300L,
                   outcome = "redirect_error", terminal = "no_location"),
      info = reader
    )
    expect_identical(cmp_cell(docs, reader)$reason,
                     "policy_documentation_gap", info = reader)
  }
  x <- cmp_decisions(docs, urls = "/p", tokens = "ExampleBot",
                     readers = "google")
  expect_identical(x$cells$terminal_redirect_reason, "no_location")
})

test_that("rfc9309's unreported capabilities cite no ticket", {
  caps <- cd_capabilities()
  rfc <- caps[caps$reader == "rfc9309", ]
  for (col in c("selected_group", "rules", "groups", "other_lines")) {
    expect_identical(rfc[[col]], "not_available: reserved", info = col)
  }
  # A build without the rfc9309 matcher keeps the wording ticket-free.
  real <- robots_engine_contract_v1
  local_mocked_bindings(robots_engine_contract_v1 = function() {
    contract <- real()
    contract$matcher_availability[["rfc9309"]] <- "capability_unavailable"
    contract
  })
  r <- cd_readers_table("rfc9309")
  expect_identical(r$decisions, "not_available: reserved")
})

# --- MR 4b decision (b): A, B, 404, A -----------------------------------------

test_that("A, B, 404, A returns past the 404 at the decisions level", {
  # The 404 is a complete version in the decision walk (RFC 9309 section
  # 2.3.1.3: allow all), unlike B's decision and A's, so the last A
  # returns to the first A's decision.
  docs <- text_docs(d_block, d_none, "gone", d_block)
  docs$http_status <- c(NA, NA, 404, NA)
  pairs <- data.frame(from_document_id = "d2", to_document_id = "d4")
  x <- cmp_decisions(docs, urls = "/p", pairs = pairs)
  changes <- own_token(x$decision_changes, "to_reader")
  expect_identical(changes$to_reader, c("google", "bing", "yandex"))
  expect_identical(changes$returning, rep("TRUE", 3L))
})

test_that("derived probes handle a rule value too long for a variable name", {
  long <- paste0("/", strrep("a", 6000))
  docs <- data.frame(
    document_id = c("old", "new"), order = 1:2,
    text = c(paste0("User-agent: *\nDisallow: ", long, "\n"),
             "User-agent: *\nDisallow: /b\n")
  )
  x <- robots_compare_documents(docs, tokens = "ExampleBot",
                                readers = "google")
  expect_true(any(endsWith(x$probes$url, long)))
  expect_true(any(endsWith(x$probes$url, "/b")))
})
