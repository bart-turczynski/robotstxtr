# ROBO-wkxsizby: robots_compare_documents(), delivery unit 4 of
# design/document-comparison.md without the export (MR 4a): the `rules`
# level (`rules`, `group_changes`, `rule_changes`, `other_lines`,
# `other_line_changes`), derived probes, and the parse-inventory joins of
# `matched_rule_value_raw` and `selected_group_lines`. Offline: every
# document is a `body`, `text` or `file` row.
#
# Symmetry rule (design/backend-alignment.md, "Symmetric edge-case checks"):
# every rules fixture runs under google, bing and yandex. Bing reads its
# core's own inventory since ROBO-clmquwuo: each fixture checks its rows are
# its own and its counts agree with its change rows; Bing-specific grouping
# is pinned in test-parse-inventory-bing-clmquwuo.R. Yandex rules are not
# testable until its inventory is bound (ROBO-yvcpayax): each fixture pins
# them to `not_available: ROBO-yvcpayax` (rl_expect_siblings_held()).

# --- Helpers ------------------------------------------------------------------

rl_readers <- c("google", "bing", "yandex")
rl_tokens <- c("ExampleBot", "bingbot", "Yandex")

# A documents frame of `body` rows, in order; character bodies as written.
rl_docs <- function(..., ids = NULL) {
  bodies <- lapply(list(...), function(b) if (is.raw(b)) b else charToRaw(b))
  n <- length(bodies)
  docs <- data.frame(
    document_id = if (is.null(ids)) sprintf("d%d", seq_len(n)) else ids,
    stringsAsFactors = FALSE
  )
  docs$body <- I(bodies)
  docs$order <- seq_len(n)
  docs
}

rl_cmp <- function(documents, readers = rl_readers, tokens = rl_tokens,
                   urls = NULL, ...) {
  robots_compare_documents(documents, tokens = tokens, readers = readers,
                           urls = urls, ...)
}

# The rows of a change table under one reader against itself.
rl_under <- function(table, reader = "google") {
  table[table$from_reader == reader & table$to_reader == reader, ,
        drop = FALSE]
}

# Yandex: a placeholder row per view in `rules` and `other_lines`, never
# Google's rows, no change row, no rule count, and pairs `partial` (the
# decisions level compared something) or `not_compared` (nothing did).
# Bing: its own available rows only (never a placeholder, never Google's
# reader view), and each compared pair's count equal to its change rows.
rl_expect_siblings_held <- function(x) {
  for (name in c("rules", "other_lines")) {
    held <- x[[name]][x[[name]]$reader_view == "yandex", , drop = FALSE]
    expect_gt(nrow(held), 0L)
    expect_true(all(held$status == "not_available: ROBO-yvcpayax"),
                info = paste("yandex", name))
    expect_true(all(is.na(held$line)), info = paste("yandex", name))
    own <- x[[name]][x[[name]]$reader_view == "bing", , drop = FALSE]
    expect_true(all(own$status == "available"), info = paste("bing", name))
    expect_false(anyNA(own$line), info = paste("bing", name))
  }
  for (name in c("rule_changes", "group_changes", "other_line_changes")) {
    expect_identical(nrow(rl_under(x[[name]], "yandex")), 0L,
                     info = paste("yandex", name))
  }
  pr <- x$pair_readers[x$pair_readers$from_reader == "yandex", ]
  expect_true(all(is.na(pr$n_rule_changes)), info = "yandex")
  expect_true(all(pr$status %in% c("partial", "not_compared")),
              info = "yandex")
  pr <- x$pair_readers[x$pair_readers$from_reader == "bing", ]
  rc <- rl_under(x$rule_changes, "bing")
  counted <- !is.na(pr$n_rule_changes)
  expect_identical(
    pr$n_rule_changes[counted],
    vapply(pr$pair_id[counted], function(p) sum(rc$pair_id == p),
           integer(1L), USE.NAMES = FALSE),
    info = "bing"
  )
  expect_false(any(pr$status == "partial"), info = "bing")
}

rl_google_rules <- function(x, label = NULL) {
  r <- x$rules[x$rules$reader_view == "google", , drop = FALSE]
  if (!is.null(label)) r <- r[r$body_label == label, , drop = FALSE]
  r
}

rl_text <- function(raw_list) {
  vapply(raw_list, function(b) if (is.null(b)) NA_character_ else
    rawToChar(b), character(1L))
}

# A body of `size` bytes: `head`, then 100-byte comment lines, then `tail`.
rl_padded <- function(size, head, tail = "") {
  h <- charToRaw(head)
  t <- charToRaw(tail)
  line <- c(rep(charToRaw("#"), 99L), charToRaw("\n"))
  k <- (size - length(h) - length(t)) %/% 100L
  fill <- size - length(h) - length(t) - 100L * k
  c(h, rep(line, k), rep(charToRaw("#"), fill), t)
}

# --- The default call and the section 10 moved row ----------------------------

test_that("the default call returns the rules tables and the probes", {
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /a\n",
                      "User-agent: *\nDisallow: /b\n"))
  expect_identical(attr(x, "levels"), c("bytes", "decisions", "rules"))
  for (name in c("rules", "group_changes", "rule_changes", "other_lines",
                 "other_line_changes", "probes", "cells")) {
    expect_s3_class(x[[name]], "data.frame")
  }
  expect_named(x$rule_changes, c(
    "pair_id", "from_document_id", "to_document_id", "from_reader",
    "to_reader", "change", "rule_key", "from_rule_id", "to_rule_id", "type",
    "value_raw", "from_group_key", "to_group_key", "from_lines", "to_lines",
    "returning"
  ))
  expect_named(x$rules, c(
    "body_label", "capture_state", "reader_view", "status", "group_id",
    "group_agents", "group_key", "type", "value_raw", "value_matched",
    "line", "rule_key", "rule_id"
  ))
  expect_named(x$probes, c(
    "probe_id", "url", "origin", "source_document_id", "source_line",
    "source_reader_view", "component"
  ))
  # Bing reads its own inventory (ROBO-clmquwuo): the same two changes.
  expect_identical(x$pair_readers$n_rule_changes, c(2L, 2L, NA))
  expect_identical(x$pair_readers$status,
                   c("compared", "compared", "partial"))
  rl_expect_siblings_held(x)
})

test_that("moving a rule to another group is one moved row", {
  a <- "User-agent: a\nDisallow: /x\n\nUser-agent: b\nDisallow: /z\n"
  b <- "User-agent: a\nAllow: /k\n\nUser-agent: b\nDisallow: /z\nDisallow: /x\n"
  x <- rl_cmp(rl_docs(a, b))
  rc <- rl_under(x$rule_changes)
  expect_identical(sort(rc$change), c("added", "moved"))
  moved <- rc[rc$change == "moved", ]
  expect_identical(moved$from_group_key, "a")
  expect_identical(moved$to_group_key, "b")
  expect_identical(rl_text(moved$value_raw), "/x")
  expect_identical(moved$from_lines, list(2L))
  expect_identical(moved$to_lines, list(6L))
  expect_false(moved$from_rule_id == moved$to_rule_id)
  expect_identical(x$pair_readers$n_rule_changes[[1L]], 2L)
  rl_expect_siblings_held(x)
})

# --- Rule identity ------------------------------------------------------------

test_that("reordering within unchanged membership is no change", {
  a <- paste0("User-agent: a\nDisallow: /x\nDisallow: /y\n\n",
              "User-agent: b\nAllow: /z\n")
  b <- paste0("User-agent: b\nAllow: /z\n\n",
              "User-agent: a\nDisallow: /y\nDisallow: /x\n")
  x <- rl_cmp(rl_docs(a, b))
  expect_identical(nrow(rl_under(x$rule_changes)), 0L)
  expect_identical(nrow(rl_under(x$group_changes)), 0L)
  expect_identical(x$pair_readers$n_rule_changes[[1L]], 0L)
  expect_identical(x$pair_readers$status[[1L]], "compared")
  rl_expect_siblings_held(x)
})

test_that("a permutation that moves rules between agents is moved", {
  a <- "User-agent: a\nDisallow: /x\nUser-agent: b\nDisallow: /y\n"
  b <- "User-agent: a\nDisallow: /y\nUser-agent: b\nDisallow: /x\n"
  x <- rl_cmp(rl_docs(a, b))
  rc <- rl_under(x$rule_changes)
  expect_identical(rc$change, c("moved", "moved"))
  expect_setequal(paste(rl_text(rc$value_raw), rc$from_group_key,
                        rc$to_group_key),
                  c("/x a b", "/y b a"))
  rl_expect_siblings_held(x)
})

test_that("moves of one rule_key pair one to one in group_key order", {
  a <- "User-agent: b\nDisallow: /x\nUser-agent: a\nDisallow: /x\n"
  b <- "User-agent: d\nDisallow: /x\nUser-agent: c\nDisallow: /x\n"
  x <- rl_cmp(rl_docs(a, b))
  rc <- rl_under(x$rule_changes)
  expect_identical(rc$change, c("moved", "moved"))
  expect_identical(paste(rc$from_group_key, rc$to_group_key),
                   c("a c", "b d"))
  rl_expect_siblings_held(x)
})

test_that("a duplicated identical line is no rule change", {
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /d\nDisallow: /d\n",
                      "User-agent: *\nDisallow: /d\n"))
  expect_identical(nrow(rl_under(x$rule_changes)), 0L)
  expect_identical(x$pairs$lexical_kinds[[1L]], "content")
  dup <- rl_google_rules(x, "body_1")
  expect_identical(dup$line, 2:3)
  expect_identical(dup$rule_id[[1L]], dup$rule_id[[2L]])
  rl_expect_siblings_held(x)
})

test_that("merged groups of one key are one unit; agents decide", {
  a <- "User-agent: a\nDisallow: /x\n\nUser-agent: a\nDisallow: /y\n"
  b <- "User-agent: a\nUser-agent: A\nDisallow: /x\nDisallow: /y\n"
  x <- rl_cmp(rl_docs(a, b))
  gc <- rl_under(x$group_changes)
  # One unit `a` on both sides; its raw agents went from {a, a} to {a, A}.
  expect_identical(gc$change, "agents_changed")
  expect_identical(gc$group_key, "a")
  expect_identical(lapply(gc$from_group_agents[[1L]], rawToChar),
                   list("a", "a"))
  expect_identical(lapply(gc$to_group_agents[[1L]], rawToChar),
                   list("a", "A"))
  rc <- rl_under(x$rule_changes)
  expect_identical(rc$change, c("agents_changed", "agents_changed"))
  expect_identical(rc$from_rule_id, rc$to_rule_id)
  rl_expect_siblings_held(x)
})

test_that("value_raw keeps raw and escaped apart; value_matched does not", {
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /café\n",
                      "User-agent: *\nDisallow: /caf%C3%A9\n"))
  r <- rl_google_rules(x)
  expect_identical(r$value_raw, list(charToRaw("/café"),
                                     charToRaw("/caf%C3%A9")))
  expect_identical(r$value_matched, c("/caf%C3%A9", "/caf%C3%A9"))
  expect_false(r$rule_key[[1L]] == r$rule_key[[2L]])
  rc <- rl_under(x$rule_changes)
  expect_identical(rc$change, c("removed", "added"))
  rl_expect_siblings_held(x)
})

# --- Reader views -------------------------------------------------------------

test_that("a rule past Google's window is absent from its view", {
  big <- rl_padded(600000L, "User-agent: *\nDisallow: /head\n",
                   "\nDisallow: /tail\n")
  x <- rl_cmp(rl_docs(big, "User-agent: *\nDisallow: /head\n"))
  r <- rl_google_rules(x, "body_1")
  expect_identical(rl_text(r$value_raw), "/head")
  expect_identical(nrow(rl_under(x$rule_changes)), 0L)
  rl_expect_siblings_held(x)
})

test_that("claude refuses a ceiling-sized cut the inventory cannot see", {
  # 500,001 bytes stored, cut: the file is over Claude's limit, though its
  # complete lines, all the inventory reads, are under it.
  cut <- rl_padded(500001L, "User-agent: *\nDisallow: /head\n")
  expect_lt(length(complete_lines_prefix(cut)), 500000L)
  small <- "User-agent: *\nDisallow: /head\n"
  docs <- rl_docs(cut, small)
  docs$capture_state <- c("truncated", "complete")
  x <- suppressWarnings(rl_cmp(docs, readers = c("google", "claude"),
                               tokens = "ExampleBot"))
  # Google declines a cut short of its window, so it compares nothing;
  # claude refuses the host, so its view of the cut is empty.
  expect_identical(nrow(rl_under(x$rule_changes, "google")), 0L)
  expect_identical(x$pair_readers$n_rule_changes, c(NA, 1L))
  claude <- rl_under(x$rule_changes, "claude")
  expect_identical(claude$change, "added")
  expect_identical(rl_text(claude$value_raw), "/head")
  only <- suppressWarnings(rl_cmp(docs, readers = "claude",
                                  tokens = "ExampleBot"))
  expect_false("body_1" %in% only$rules$body_label)
  expect_true("body_2" %in% only$rules$body_label)
  # Symmetry: yandex reads no inventory at all; bing declines the cut.
  rl_expect_siblings_held(rl_cmp(docs))
})

test_that("identical bytes cut and complete: the cut side is not compared", {
  # A cut short of Google's window: its google cells read
  # incomplete_evidence, so it has no rules view to compare (F1).
  body <- "User-agent: *\nDisallow: /a\nDisallow: /b"
  docs <- rl_docs(body, body)
  docs$capture_state <- c("complete", "truncated")
  x <- rl_cmp(docs)
  expect_identical(x$documents$body_label, c("body_1", "body_1"))
  cut <- x$cells[!is.na(x$cells$capture_state) &
                   x$cells$capture_state == "truncated" &
                   x$cells$reader == "google", ]
  expect_gt(nrow(cut), 0L)
  expect_true(all(cut$reason == "incomplete_evidence"))
  r <- rl_google_rules(x)
  expect_identical(r$capture_state, c("complete", "complete"))
  expect_identical(rl_text(r$value_raw), c("/a", "/b"))
  expect_identical(nrow(rl_under(x$rule_changes)), 0L)
  expect_identical(x$pair_readers$n_rule_changes, rep(NA_integer_, 3L))
  # The decisions level compared the pair, so it reads compared.
  expect_identical(x$pair_readers$status, c("compared", "compared", "partial"))
  rl_expect_siblings_held(x)
})

# --- Returning ----------------------------------------------------------------

test_that("a whole-body A, B, A returns at every level", {
  a <- "User-agent: a\nDisallow: /x\n"
  b <- "User-agent: b\nDisallow: /x\n"
  x <- rl_cmp(rl_docs(a, b, a))
  expect_identical(x$documents$body_returning, c("FALSE", "FALSE", "TRUE"))
  rc <- rl_under(x$rule_changes)
  expect_identical(rc$change, c("moved", "moved"))
  expect_identical(rc$returning, c("FALSE", "TRUE"))
  gc <- rl_under(x$group_changes)
  back <- gc[gc$pair_id == "pair_2", ]
  expect_identical(back$change, c("removed", "added"))
  # A removed unit is absent on the `to` side: nothing returns there.
  expect_identical(back$returning, c("FALSE", "TRUE"))
  expect_identical(gc$returning[gc$pair_id == "pair_1"], c("FALSE", "FALSE"))
  rl_expect_siblings_held(x)
})

test_that("A, B, C, A returns; adjacent changes alone never do", {
  a <- "User-agent: *\nDisallow: /a\n"
  b <- "User-agent: *\nDisallow: /b\n"
  cc <- "User-agent: *\nDisallow: /c\n"
  x <- rl_cmp(rl_docs(a, b, cc, a))
  expect_identical(x$documents$body_returning[[4L]], "TRUE")
  rc <- rl_under(x$rule_changes)
  last <- rc[rc$pair_id == "pair_3", ]
  expect_identical(last$returning[last$change == "added"], "TRUE")
  expect_true(all(rc$returning[rc$pair_id != "pair_3"] == "FALSE"))
  rl_expect_siblings_held(x)
})

test_that("one rule reverting while other lines change returns alone", {
  a <- "User-agent: *\nDisallow: /r\nDisallow: /a\n"
  b <- "User-agent: *\nDisallow: /b\n"
  cc <- "User-agent: *\nDisallow: /r\nDisallow: /c\n"
  x <- rl_cmp(rl_docs(a, b, cc))
  expect_identical(x$documents$body_returning[[3L]], "FALSE")
  rc <- rl_under(x$rule_changes)
  back <- rc[rc$pair_id == "pair_2" & rc$change == "added", ]
  expect_identical(rl_text(back$value_raw), c("/r", "/c"))
  expect_identical(back$returning, c("TRUE", "FALSE"))
  rl_expect_siblings_held(x)
})

test_that("a recurrence through a file row without a state is uncertain", {
  a <- "User-agent: *\nDisallow: /a\n"
  path <- tempfile()
  on.exit(unlink(path), add = TRUE)
  writeBin(charToRaw(a), path)
  docs <- data.frame(
    document_id = c("f", "t2", "t3"), file = c(path, NA, NA),
    text = c(NA, "User-agent: *\nDisallow: /b\n", a), order = 1:3,
    stringsAsFactors = FALSE
  )
  x <- rl_cmp(docs)
  expect_identical(x$documents$capture_state[[1L]], "unknown")
  expect_identical(x$documents$body_returning[[3L]], "uncertain")
  rc <- rl_under(x$rule_changes)
  back <- rc[rc$pair_id == "pair_2", ]
  expect_identical(back$change, c("removed", "added"))
  expect_identical(back$returning, c("FALSE", "uncertain"))
  rl_expect_siblings_held(x)
})

# --- Slash boundaries and relocation (2026-11-27 cases) -----------------------

test_that("derived probes separate the slash-boundary forms", {
  forms <- c("/P", "/P/", "/P*", "/P/*", "/P$", "/P/$", "P", "//P")
  for (type in c("Disallow", "Allow")) {
    bodies <- paste0("User-agent: *\nDisallow: /\n", type, ": ", forms,
                     "\n")
    x <- do.call(rl_cmp, c(list(do.call(rl_docs, as.list(bodies)))))
    expect_true(all(c("/P", "/P/", "/P/x", "/Px", "/P?q", "/P/?q",
                      "//P") %in% x$probes$url), info = type)
    rl_expect_siblings_held(x)
  }
  dc_urls <- function(a, b) {
    x <- rl_cmp(rl_docs(paste0("User-agent: *\nDisallow: ", a, "\n"),
                        paste0("User-agent: *\nDisallow: ", b, "\n")),
                readers = "google", tokens = "ExampleBot")
    x$probes$url[match(x$decision_changes$probe_id, x$probes$probe_id)]
  }
  # A scope change: /P* reaches /P and /Px, /P/* does not.
  expect_identical(dc_urls("/P*", "/P/*"), c("/P", "/P?q", "/Px"))
  # The same scope: no decision change on these probes.
  expect_identical(dc_urls("/P", "/P*"), character())
  expect_identical(dc_urls("/P$", "/P/$"), c("/P", "/P/"))
  # Competing Allow and Disallow.
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /P\nAllow: /P/\n",
                      "User-agent: *\nDisallow: /P\nAllow: /P$\n"),
              readers = "google", tokens = "ExampleBot")
  dc <- x$decision_changes
  expect_identical(
    paste(x$probes$url[match(dc$probe_id, x$probes$probe_id)],
          dc$to_url_decision),
    c("/P allow", "/P/ disallow", "/P/?q disallow", "/P/x disallow")
  )
})

test_that("a relocated rule is added and removed, its decisions change", {
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /blocked/\n",
                      "User-agent: *\nDisallow: /prefix/blocked/\n"))
  rc <- rl_under(x$rule_changes)
  expect_identical(rc$change, c("removed", "added"))
  expect_true(all(c("/blocked/x", "/prefix/blocked/x") %in% x$probes$url))
  dc <- x$decision_changes
  dc <- dc[dc$to_reader == "google" & dc$token == "ExampleBot", ]
  at <- match(dc$probe_id, x$probes$probe_id)
  hit <- dc[x$probes$url[at] == "/blocked/x", ]
  expect_identical(hit$from_url_decision, "disallow")
  expect_identical(hit$to_url_decision, "allow")
  # /blocked/, /blocked/?q and /blocked/x, and their /prefix/ forms.
  expect_identical(nrow(dc), 6L)
  rl_expect_siblings_held(x)
})

# --- Probes -------------------------------------------------------------------

test_that("caller probes survive the cap; the derived list is sorted", {
  docs <- rl_docs("User-agent: *\nDisallow: /b\n",
                  "User-agent: *\nDisallow: /a\n")
  x <- rl_cmp(docs, urls = c("/zz", "/b"), max_probes = 1)
  p <- x$probes
  expect_identical(p$url, c("/zz", "/b", "/a"))
  expect_identical(p$origin, c("given", "given", "derived"))
  expect_identical(p$source_document_id, c(NA, NA, "d2"))
  expect_identical(p$source_line, c(NA, NA, 2L))
  expect_identical(p$source_reader_view, c(NA, NA, "google"))
  # /b, a caller probe, is not derived again; 11 more forms of /a and /b.
  expect_identical(attr(p, "max_probes"), 1L)
  expect_identical(attr(p, "dropped"), 10L)
  full <- rl_cmp(docs)$probes$url
  expect_identical(full, sort(full, method = "radix"))
  expect_length(full, 12L)
  # The same list whatever the input order.
  rev <- docs[2:1, ]
  rev$order <- 2:1
  expect_identical(rl_cmp(rev)$probes$url, full)
  none <- rl_cmp(docs, urls = "/zz", max_probes = 0)$probes
  expect_identical(none$url, "/zz")
  expect_identical(attr(none, "dropped"), 12L)
  rl_expect_siblings_held(x)
})

test_that("probes derive from both sides of pairs only, the first source", {
  docs <- rl_docs("User-agent: *\nDisallow: /a\n",
                  "User-agent: *\nDisallow: /a\nDisallow: /b\n")
  x <- rl_cmp(docs)
  p <- x$probes
  expect_identical(p$source_document_id[p$url == "/a"], "d1")
  expect_identical(p$source_document_id[p$url == "/b"], "d2")
  expect_identical(p$source_line[p$url == "/b"], 3L)
  # A document in no pair derives nothing.
  alone <- rl_cmp(rl_docs("User-agent: *\nDisallow: /a\n"))
  expect_identical(nrow(alone$probes), 0L)
  rl_expect_siblings_held(x)
})

test_that("star, dollar, double-slash and non-ASCII values derive forms", {
  x <- rl_cmp(rl_docs(
    "User-agent: *\nDisallow: /a*b$\nDisallow: //d\nDisallow: /café\n",
    "User-agent: *\nDisallow: /\xe9t\xe9\nDisallow: /n\001m\n",
    "User-agent: *\nDisallow: /q?k=1\nDisallow: *\nDisallow:\n"
  ))
  u <- x$probes$url
  expect_true(all(c("/ab", "/axb", "/ab/x", "//d", "/d", "/d/x",
                    "/café", "/caf%C3%A9", "/caf%C3%A9/x",
                    "/%E9t%E9", "/n%01m", "/q?k=1", "/q?q", "/",
                    "/x") %in% u))
  # Invalid UTF-8 and an ASCII control are spelled escaped only.
  expect_false(any(grepl("\xe9t", u, fixed = TRUE, useBytes = TRUE)))
  expect_false(any(grepl("\001", u, fixed = TRUE, useBytes = TRUE)))
  expect_true(all(startsWith(u, "/")))
  expect_true(all(validUTF8(u)))
  rl_expect_siblings_held(x)
  # An empty value (`Disallow:`) derives nothing.
  empty <- rl_cmp(rl_docs("User-agent: *\nDisallow:\n",
                          "User-agent: *\nAllow:\n"))
  expect_identical(nrow(empty$probes), 0L)
  expect_identical(nrow(rl_google_rules(empty)), 2L)
})

test_that("with rules and no decisions the probes are still returned", {
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /a\n",
                      "User-agent: *\nDisallow: /b\n"),
              levels = c("bytes", "rules"))
  expect_null(x$cells)
  expect_gt(nrow(x$probes), 0L)
  expect_identical(x$pair_readers$n_decision_changes, rep(NA_integer_, 3L))
  expect_identical(x$pair_readers$n_rule_changes, c(2L, 2L, NA))
  # A waiting reader's placeholder views compare nothing (ROBO-jzwxwgjd).
  expect_identical(x$pair_readers$status,
                   c("compared", "compared", "not_compared"))
  rl_expect_siblings_held(x)
})

# --- Joins --------------------------------------------------------------------

test_that("google cells join the raw matched value and the group lines", {
  body <- paste0(
    "User-agent: googlebot\nDisallow: /g\n\n",
    "User-agent: *\nDisallow: /café\n\n",
    "User-agent: Googlebot\nAllow: /g2\n"
  )
  x <- rl_cmp(rl_docs(body), readers = c("google", "bing", "yandex"),
              tokens = c("Googlebot-News", "googlebot", "ExampleBot"),
              urls = c("/g", "/caf%C3%A9"), derive_probes = FALSE)
  cells <- x$cells[x$cells$reader == "google", ]
  at <- function(token, probe) {
    cells[cells$token == token & cells$probe_id == probe, ]
  }
  # Own token and parent token read the two merged googlebot groups.
  for (token in c("googlebot", "Googlebot-News")) {
    hit <- at(token, "probe_1")
    expect_identical(hit$selected_group_lines, list(c(1L, 2L, 7L, 8L)),
                     info = token)
    expect_identical(hit$matched_rule_value_raw, list(charToRaw("/g")),
                     info = token)
  }
  star <- at("ExampleBot", "probe_2")
  expect_identical(star$group_token, "*")
  expect_identical(star$selected_group_lines, list(4:5))
  expect_identical(star$matched_line, 5L)
  # The raw bytes, never the escaped matched_rule_value.
  expect_identical(star$matched_rule_value_raw,
                   list(charToRaw("/café")))
  # No matched rule: no raw value, the group still selected.
  miss <- at("ExampleBot", "probe_1")
  expect_null(miss$matched_rule_value_raw[[1L]])
  expect_identical(miss$selected_group_lines, list(4:5))
  sib <- x$cells[x$cells$reader == "yandex", ]
  expect_true(all(vapply(sib$selected_group_lines, identical, logical(1L),
                         "not_available: ROBO-yvcpayax")))
  # bing joins the groups its own selection used (ROBO-clmquwuo): the
  # generic mode names no group for Googlebot-News, which reads `*`.
  bing <- x$cells[x$cells$reader == "bing", ]
  want <- list(`Googlebot-News` = 4:5, googlebot = c(1L, 2L, 7L, 8L),
               ExampleBot = 4:5)
  for (k in seq_len(nrow(bing))) {
    expect_identical(bing$selected_group_lines[[k]],
                     want[[bing$token[[k]]]], info = bing$token[[k]])
  }
  expect_identical(bing$matched_rule_value_raw[
    bing$token == "googlebot" & bing$probe_id == "probe_1"
  ], list(charToRaw("/g")))
  # A group naming the token among others is read too, merged in order.
  shared <- paste0("User-agent: googlebot\nDisallow: /a\n\n",
                   "User-agent: *\nUser-agent: googlebot\nDisallow: /b\n")
  y <- rl_cmp(rl_docs(shared), readers = "google", tokens = "googlebot",
              urls = "/b", derive_probes = FALSE)
  expect_identical(y$cells$selected_group_lines, list(c(1L, 2L, 4L, 5L, 6L)))
})

test_that("claude's refused cells and status cells join no line", {
  cut <- rl_padded(500001L, "User-agent: *\nDisallow: /head\n")
  docs <- rl_docs(cut, "ignored")
  docs$capture_state <- c("truncated", "complete")
  docs$http_status <- c(NA, 404)
  x <- suppressWarnings(rl_cmp(docs, readers = "claude",
                               tokens = "ExampleBot", urls = "/head",
                               derive_probes = FALSE))
  expect_identical(x$cells$reason[[1L]], "policy_disallow_all")
  expect_null(x$cells$matched_rule_value_raw[[1L]])
  expect_identical(x$cells$selected_group_lines, list(integer(), integer()))
})

# --- Not-available strings ----------------------------------------------------

test_that("rfc9309 reads not_available: reserved everywhere", {
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /a\nSitemap: /s\n",
                      "User-agent: *\nDisallow: /b\n"),
              readers = c("google", "rfc9309"), tokens = "ExampleBot")
  rfc <- x$readers[x$readers$reader == "rfc9309", ]
  for (cap in c("selected_group", "rules", "groups", "other_lines")) {
    expect_identical(rfc[[cap]], "not_available: reserved", info = cap)
  }
  for (name in c("rules", "other_lines")) {
    held <- x[[name]][x[[name]]$reader_view == "rfc9309", ]
    expect_identical(held$status, rep("not_available: reserved", 2L))
  }
  inv <- parse_inventory_v1(charToRaw("User-agent: *\n"), "rfc9309")
  expect_identical(inv$readers$rules, "not_available: reserved")
  cells <- x$cells[x$cells$reader == "rfc9309", ]
  expect_true(all(vapply(cells$selected_group_lines, identical, logical(1L),
                         "not_available: reserved")))
  pr <- x$pair_readers
  expect_identical(pr$n_rule_changes, c(2L, NA))
  expect_identical(pr$status[[2L]], "partial")
})

# --- Other lines --------------------------------------------------------------

test_that("non-access lines are kept apart from rules", {
  a <- paste0("User-agent: *\nDisallow: /a\nSitemap: https://e.test/s.xml\n",
              "Crawl-delay: 4\nHost: e.test\n")
  b <- paste0("User-agent: *\nDisallow: /a\nCrawl-delay: 5\n",
              "Sitemap: https://e.test/s.xml\nHost: e.test\n")
  x <- rl_cmp(rl_docs(a, b))
  o <- x$other_lines[x$other_lines$reader_view == "google" &
                       x$other_lines$body_label == "body_1", ]
  expect_identical(o$type, c("sitemap", "unknown", "unknown"))
  expect_identical(rl_text(o$name_raw), c("Sitemap", "Crawl-delay", "Host"))
  expect_identical(rl_text(o$value_raw),
                   c("https://e.test/s.xml", "4", "e.test"))
  oc <- rl_under(x$other_line_changes)
  expect_identical(oc$change, c("removed", "added"))
  expect_identical(rl_text(oc$name_raw), c("Crawl-delay", "Crawl-delay"))
  expect_identical(rl_text(oc$value_raw), c("4", "5"))
  expect_identical(oc$from_lines, list(4L, NULL))
  expect_identical(oc$to_lines, list(NULL, 3L))
  expect_identical(nrow(rl_under(x$rule_changes)), 0L)
  expect_identical(x$pair_readers$n_rule_changes[[1L]], 0L)
  rl_expect_siblings_held(x)
})

# --- The U+2028 control (section 10) ------------------------------------------

test_that("the U+2028 control differs at the rules level under google", {
  with_ls <- "User-agent: * \nDisallow: /private/ \n"
  without <- "User-agent: *\nDisallow: /private/\n"
  x <- rl_cmp(rl_docs(with_ls, without))
  # Google reads `*<U+2028>` as no token, so the rule sits in a group of no
  # key; without the control it is the global group's.
  rc <- rl_under(x$rule_changes)
  expect_identical(rc$change, c("removed", "added"))
  expect_identical(rc$from_group_key, c("", NA))
  expect_identical(rc$to_group_key, c(NA, "*"))
  expect_identical(rc$value_raw, list(charToRaw("/private/ "),
                                      charToRaw("/private/")))
  gc <- rl_under(x$group_changes)
  expect_identical(paste(gc$change, gc$group_key), c("removed ", "added *"))
  dc <- x$decision_changes
  dc <- dc[dc$to_reader == "google" & dc$token == "ExampleBot", ]
  url <- x$probes$url[match(dc$probe_id, x$probes$probe_id)]
  expect_true("/private/x" %in% url)
  expect_identical(unique(paste(dc$from_url_decision, dc$to_url_decision)),
                   "allow disallow")
  rl_expect_siblings_held(x)
})

# --- Edge bodies --------------------------------------------------------------

test_that("an empty body has no rules and derives no probe", {
  x <- rl_cmp(rl_docs(raw(0), ""))
  expect_identical(nrow(rl_google_rules(x)), 0L)
  expect_identical(nrow(x$probes), 0L)
  expect_identical(x$pair_readers$n_rule_changes, c(0L, 0L, NA))
  rl_expect_siblings_held(x)
})

test_that("NUL, BOM, CRLF and a rule before any group read as Google does", {
  nul <- c(charToRaw("User-agent: *\nDisallow: /a"), as.raw(0),
           charToRaw("b\n"))
  bom <- c(as.raw(c(0xef, 0xbb, 0xbf)),
           charToRaw("User-agent: *\r\nDisallow: /c\r\n"))
  early <- "Disallow: /early\nUser-agent: *\nDisallow: /late\n"
  x <- rl_cmp(rl_docs(nul, bom, early))
  r <- rl_google_rules(x)
  expect_identical(r$body_label, c("body_1", "body_2", "body_3"))
  expect_identical(rl_text(r$value_raw), c("/a", "/c", "/late"))
  expect_identical(r$line, c(2L, 2L, 3L))
  rl_expect_siblings_held(x)
})

test_that("latin1 bytes in a value stay raw, their probe escaped", {
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /caf\xe9\n",
                      "User-agent: *\nDisallow: /café\n"))
  r <- rl_google_rules(x)
  expect_identical(r$value_raw[[1L]], charToRaw("/caf\xe9"))
  expect_true("/caf%E9" %in% x$probes$url)
  rc <- rl_under(x$rule_changes)
  expect_identical(rc$change, c("removed", "added"))
  rl_expect_siblings_held(x)
})

test_that("a non-2xx document has no rules and its pair is not compared", {
  docs <- data.frame(
    document_id = c("a", "b"), text = c("User-agent: *\nDisallow: /a\n",
                                        "User-agent: *\nDisallow: /b\n"),
    http_status = c(404, NA), order = 1:2, stringsAsFactors = FALSE
  )
  x <- rl_cmp(docs, urls = "/a")
  expect_false("status_404" %in% x$rules$body_label)
  expect_identical(unique(x$rules$body_label), "body_1")
  expect_identical(nrow(x$rule_changes), 0L)
  expect_identical(x$pair_readers$n_rule_changes, rep(NA_integer_, 3L))
  # Decisions compared, rules not: compared where no side waits (F2).
  expect_identical(x$pair_readers$status, c("compared", "compared", "partial"))
  rules_only <- rl_cmp(docs, levels = c("bytes", "rules"))
  expect_identical(rules_only$pair_readers$status,
                   rep("not_compared", 3L))
})

# --- Review round 1: declined views (F1) --------------------------------------

test_that("a cut short of the window is declined at the rules level", {
  docs <- rl_docs("User-agent: *\nDisallow: /a\nDisallow: /b\n",
                  "User-agent: *\nDisallow: /a\nDisa")
  docs$capture_state <- c("complete", "truncated")
  x <- rl_cmp(docs, readers = c("google", "claude"), tokens = "ExampleBot")
  expect_true(all(x$cells$reason[x$cells$body_label == "body_2"] ==
                    "incomplete_evidence"))
  expect_false("body_2" %in% x$rules$body_label)
  expect_false("body_2" %in% x$other_lines$body_label)
  expect_identical(nrow(x$rule_changes), 0L)
  expect_identical(nrow(x$group_changes), 0L)
  expect_identical(x$pair_readers$n_rule_changes, c(NA_integer_, NA))
  # No derived probe comes from the declined side's rules.
  expect_false("d2" %in% x$probes$source_document_id)
  rl_expect_siblings_held(rl_cmp(docs))
})

test_that("a stored 206 is declined at the rules level", {
  docs <- rl_docs("User-agent: *\nDisallow: /a\nDisallow: /b\n",
                  "User-agent: *\nDisallow: /a\n")
  docs$http_status <- c(200, 206)
  x <- rl_cmp(docs, readers = c("google", "claude"), tokens = "ExampleBot",
              levels = c("bytes", "rules"))
  expect_false("body_2" %in% x$rules$body_label)
  expect_identical(nrow(x$rule_changes), 0L)
  expect_identical(x$pair_readers$status, rep("not_compared", 2L))
  expect_identical(x$pair_readers$n_rule_changes, c(NA_integer_, NA))
  rl_expect_siblings_held(rl_cmp(docs))
})

test_that("a 206 over Claude's limit is declined, not refused", {
  # Claude's cells for a 206 read policy_documentation_gap, not the
  # refusal, so its rules view follows them: none, rather than empty.
  big <- rl_padded(500001L, "User-agent: *\nDisallow: /head\n")
  docs <- rl_docs("User-agent: *\nDisallow: /head\n", big)
  docs$http_status <- c(200, 206)
  x <- rl_cmp(docs, readers = "claude", tokens = "ExampleBot",
              urls = "/head", derive_probes = FALSE)
  big_cells <- x$cells[x$cells$body_label == "body_2", ]
  expect_identical(big_cells$reason, "policy_documentation_gap")
  expect_identical(nrow(x$rule_changes), 0L)
  expect_identical(x$pair_readers$n_rule_changes, NA_integer_)
  expect_false("body_2" %in% x$rules$body_label)
})

test_that("returning is uncertain through a declined cut version", {
  docs <- rl_docs("User-agent: *\nDisallow: /x\n",
                  "User-agent: *\nDisallow: /y\n",
                  "User-agent: *\nDisallow: /x\nDisa",
                  "User-agent: *\nDisallow: /x\n")
  docs$capture_state <- c("complete", "complete", "truncated", "complete")
  pairs <- data.frame(from_document_id = "d2", to_document_id = "d4",
                      stringsAsFactors = FALSE)
  x <- rl_cmp(docs, readers = "google", tokens = "ExampleBot", pairs = pairs)
  rc <- x$rule_changes[x$rule_changes$change == "added", ]
  expect_identical(rl_text(rc$value_raw), "/x")
  # The decisions level reads d3's not_evaluated cells as a version that
  # is not complete, so a recurrence through it is uncertain there too.
  expect_identical(rc$returning, "uncertain")
})

test_that("the rules and decisions levels agree on returning", {
  # d3 declined either way: a cut short of Google's window (not complete)
  # or a stored 206 (complete, its cells another decision than d2's).
  cases <- list(
    cut = list(body = "User-agent: *\nDisallow: /x\nDisa",
               capture_state = "truncated", http_status = 200,
               want = "uncertain"),
    partial = list(body = "User-agent: *\nDisallow: /z\n",
                   capture_state = "complete", http_status = 206,
                   want = "TRUE")
  )
  for (name in names(cases)) {
    k <- cases[[name]]
    docs <- rl_docs("User-agent: *\nDisallow: /x\n",
                    "User-agent: *\nDisallow: /y\n", k$body,
                    "User-agent: *\nDisallow: /x\n")
    docs$capture_state <- c("complete", "complete", k$capture_state,
                            "complete")
    docs$http_status <- c(200, 200, k$http_status, 200)
    pairs <- data.frame(from_document_id = "d2", to_document_id = "d4",
                        stringsAsFactors = FALSE)
    x <- rl_cmp(docs, readers = "google", tokens = "ExampleBot",
                urls = "/x", pairs = pairs)
    given <- x$probes$probe_id[x$probes$url == "/x"]
    back <- x$decision_changes[x$decision_changes$probe_id %in% given, ]
    expect_gt(nrow(back), 0L)
    expect_identical(unique(back$returning), k$want, info = name)
    rc <- x$rule_changes[x$rule_changes$change == "added", ]
    expect_identical(rc$returning, k$want, info = name)
  }
})

# --- Review round 1: pair_readers status (F2) ---------------------------------

test_that("a pair is compared where one level compared, else not_compared", {
  docs <- rl_docs("User-agent: *\nDisallow: /a\n",
                  "User-agent: *\nDisallow: /b\n")
  # No probe: the decisions level compared nothing, the rules level did.
  x <- rl_cmp(docs, readers = "google", tokens = "ExampleBot",
              derive_probes = FALSE)
  expect_identical(x$pair_readers$status, "compared")
  expect_identical(x$pair_readers$n_decision_changes, NA_integer_)
  expect_identical(x$pair_readers$n_rule_changes, 2L)
  zero <- rl_cmp(docs, max_probes = 0)
  expect_identical(nrow(zero$probes), 0L)
  # No probe: bing's rules level compared (ROBO-clmquwuo); yandex's
  # placeholder views compared nothing.
  expect_identical(zero$pair_readers$status,
                   c("compared", "compared", "not_compared"))
  rl_expect_siblings_held(zero)
})

# --- Review round 1: returning is presence only (F3) --------------------------

test_that("a rule_id back under other agents returns", {
  x <- rl_cmp(rl_docs("User-agent: a\nDisallow: /x\n",
                      "User-agent: a\nDisallow: /y\n",
                      "User-agent: A\nDisallow: /x\n"))
  rc <- rl_under(x$rule_changes)
  back <- rc[rc$pair_id == "pair_2" & rc$change == "added", ]
  expect_identical(back$to_rule_id, "rule_id_1")
  expect_identical(back$returning, "TRUE")
  rl_expect_siblings_held(x)
})

test_that("agents changing back is no return of a present rule", {
  x <- rl_cmp(rl_docs("User-agent: a\nDisallow: /x\n",
                      "User-agent: a\nUser-agent: A\nDisallow: /x\n",
                      "User-agent: a\nDisallow: /x\n"))
  rc <- rl_under(x$rule_changes)
  back <- rc[rc$pair_id == "pair_2", ]
  expect_identical(back$change, "agents_changed")
  # Present in every version: the walk sees no absence.
  expect_identical(back$returning, "FALSE")
  gc <- rl_under(x$group_changes)
  expect_identical(gc$returning[gc$pair_id == "pair_2"], "FALSE")
  rl_expect_siblings_held(x)
})

# --- Review round 1: surviving mutations (F4) ---------------------------------

test_that("selected_group_lines merge interleaved units in line order", {
  body <- paste0("User-agent: googlebot\nDisallow: /a\n\n",
                 "User-agent: *\nUser-agent: googlebot\nDisallow: /b\n\n",
                 "User-agent: googlebot\nDisallow: /c\n")
  x <- rl_cmp(rl_docs(body), readers = "google", tokens = "googlebot",
              urls = "/b", derive_probes = FALSE)
  expect_identical(x$cells$selected_group_lines,
                   list(c(1L, 2L, 4L, 5L, 6L, 8L, 9L)))
})

test_that("a derived probe names its first source in document order", {
  docs <- rl_docs("User-agent: *\nDisallow: /a\n",
                  "User-agent: *\nDisallow: /a\nDisallow: /b\n")
  pairs <- data.frame(from_document_id = "d2", to_document_id = "d1",
                      stringsAsFactors = FALSE)
  x <- rl_cmp(docs, readers = "google", tokens = "ExampleBot", pairs = pairs)
  p <- x$probes
  expect_identical(p$source_document_id[p$url == "/a"], "d1")
  expect_identical(p$source_line[p$url == "/a"], 2L)
})

test_that("a refused claude view derives no probe", {
  cut <- rl_padded(500001L, "User-agent: *\nDisallow: /head\n")
  docs <- rl_docs(cut, "User-agent: *\nDisallow: /other\n")
  docs$capture_state <- c("truncated", "complete")
  x <- suppressWarnings(rl_cmp(docs, readers = "claude",
                               tokens = "ExampleBot"))
  expect_true("/other" %in% x$probes$url)
  expect_false(any(startsWith(x$probes$url, "/head")))
})

test_that("a slashless value derives its slash form", {
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: P\n",
                      "User-agent: *\nDisallow: Q\n"))
  expect_true(all(c("/P", "/P/x", "/Q") %in% x$probes$url))
  rl_expect_siblings_held(x)
})

test_that("an inner space is spelled escaped too", {
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /a b\n",
                      "User-agent: *\nDisallow: /c\n"))
  expect_true(all(c("/a b", "/a%20b") %in% x$probes$url))
  rl_expect_siblings_held(x)
})

test_that("returning passes over a non-2xx version", {
  docs <- data.frame(
    document_id = c("d1", "d2", "d3", "d4"),
    text = c("User-agent: *\nDisallow: /x\n", "User-agent: *\nDisallow: /y\n",
             "gone", "User-agent: *\nDisallow: /x\n"),
    http_status = c(NA, NA, 404, NA), order = 1:4, stringsAsFactors = FALSE
  )
  pairs <- data.frame(from_document_id = "d2", to_document_id = "d4",
                      stringsAsFactors = FALSE)
  x <- rl_cmp(docs, readers = "google", tokens = "ExampleBot", pairs = pairs)
  rc <- x$rule_changes[x$rule_changes$change == "added", ]
  expect_identical(rc$returning, "TRUE")
})

test_that("returning is NA where the order is tied", {
  docs <- rl_docs("User-agent: *\nDisallow: /x\n",
                  "User-agent: *\nDisallow: /y\n")
  docs$order <- c(1L, 1L)
  pairs <- data.frame(from_document_id = "d1", to_document_id = "d2",
                      stringsAsFactors = FALSE)
  expect_warning(
    x <- rl_cmp(docs, readers = "google", tokens = "ExampleBot",
                pairs = pairs),
    class = "robotstxtr_recurrence_unordered"
  )
  rc <- x$rule_changes
  expect_identical(rc$change, c("removed", "added"))
  expect_identical(rc$returning, c("FALSE", NA))
})

test_that("chatgpt reads Google's view", {
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /a\n",
                      "User-agent: *\nDisallow: /b\n"),
              readers = "chatgpt", tokens = "ExampleBot")
  expect_identical(unique(x$rules$reader_view), "google")
  expect_identical(x$rule_changes$change, c("removed", "added"))
  expect_identical(x$pair_readers$status, "compared")
})

test_that("a duplicated non-access line is one set member", {
  x <- rl_cmp(rl_docs("User-agent: *\nSitemap: /s\nSitemap: /s\n",
                      "User-agent: *\n"))
  oc <- rl_under(x$other_line_changes)
  expect_identical(oc$change, "removed")
  expect_identical(oc$from_lines, list(2:3))
  rl_expect_siblings_held(x)
})

# --- Review round 1: minors (m1, m2, m3, n2) ----------------------------------

test_that("empty change tables keep their column types", {
  body <- "User-agent: *\nDisallow: /a\nSitemap: /s\n"
  x <- rl_cmp(rl_docs(body, body))
  for (name in c("rule_changes", "group_changes", "other_line_changes")) {
    expect_identical(nrow(x[[name]]), 0L, info = name)
  }
  expect_type(x$rule_changes$rule_key, "character")
  expect_type(x$rule_changes$type, "character")
  expect_type(x$rule_changes$value_raw, "list")
  expect_type(x$group_changes$group_key, "character")
  expect_type(x$other_line_changes$type, "character")
  expect_type(x$other_line_changes$name_raw, "list")
  rl_expect_siblings_held(x)
})

test_that("rules and other_lines carry the documents' capture_state", {
  path <- tempfile()
  on.exit(unlink(path), add = TRUE)
  writeBin(charToRaw("User-agent: *\nDisallow: /a\nSitemap: /s\n"), path)
  docs <- data.frame(document_id = c("f", "t"), file = c(path, NA),
                     text = c(NA, "User-agent: *\nDisallow: /a\nSitemap: /s\n"),
                     capture_state = c(NA, "complete"), order = 1:2,
                     stringsAsFactors = FALSE)
  x <- rl_cmp(docs)
  expect_identical(x$documents$capture_state, c("unknown", "complete"))
  r <- rl_google_rules(x)
  expect_identical(r$capture_state, c("unknown", "complete"))
  o <- x$other_lines[x$other_lines$reader_view == "google", ]
  expect_identical(o$capture_state, c("unknown", "complete"))
  rl_expect_siblings_held(x)
})

test_that("a decisions-only call without probes reads no inventory", {
  local_mocked_bindings(parse_inventory_v1 = function(...) {
    stop("parse_inventory_v1() was called")
  })
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /a\n",
                      "User-agent: *\nDisallow: /b\n"),
              levels = c("bytes", "decisions"), derive_probes = FALSE)
  expect_identical(nrow(x$cells), 0L)
  expect_null(x$rules)
})

test_that("an absolute caller probe dedupes its derived path", {
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /a\n",
                      "User-agent: *\nDisallow: /b\n"),
              urls = "https://e.com/a")
  p <- x$probes
  expect_identical(p$url[[1L]], "https://e.com/a")
  expect_false("/a" %in% p$url[p$origin == "derived"])
  expect_true("/b" %in% p$url)
  rl_expect_siblings_held(x)
})

test_that("a path caller probe dedupes its derived path past a fragment", {
  # A match reads the path and query only (RFC 9309 section 2.2.2), so
  # "/a#f" targets "/a", as an absolute probe's fragment is dropped.
  x <- rl_cmp(rl_docs("User-agent: *\nDisallow: /a\n",
                      "User-agent: *\nDisallow: /b\n"),
              urls = "/a#f")
  p <- x$probes
  expect_identical(p$url[[1L]], "/a#f")
  expect_false("/a" %in% p$url[p$origin == "derived"])
  expect_true("/b" %in% p$url)
  rl_expect_siblings_held(x)
})

# --- MR 4b decision (a): the derived-probe cap --------------------------------

rl_rule <- function(value) paste0("User-agent: *\nDisallow: ", value, "\n")

# Two comparison sets of two documents each, so two connected components of
# the default pairs: d1 and d2, then d3 and d4. Each value derives six forms.
rl_two_sets <- function(one, two) {
  docs <- rl_docs(rl_rule(one[[1L]]), rl_rule(one[[2L]]),
                  rl_rule(two[[1L]]), rl_rule(two[[2L]]))
  docs$comparison_set <- c("one", "one", "two", "two")
  docs$order <- c(1L, 2L, 1L, 2L)
  docs
}

test_that("(a) each component keeps its own cut; none starves", {
  x <- rl_cmp(rl_two_sets(c("/a", "/b"), c("/y", "/z")), max_probes = 6)
  p <- x$probes
  forms <- function(v) paste0(v, c("", "/", "/?q", "/x", "?q", "x"))
  expect_identical(p$url, c(forms("/a"), forms("/y")))
  expect_identical(p$component, rep(1:2, each = 6L))
  expect_identical(p$source_document_id, rep(c("d1", "d3"), each = 6L))
  # Each component's cut: the six forms of /b, and of /z.
  expect_identical(attr(p, "dropped"), c(6L, 6L))
  rl_expect_siblings_held(x)
})

test_that("(a) a component under the cap keeps all; the other is cut", {
  x <- rl_cmp(rl_two_sets(c("/a", "/a"), c("/y", "/z")), max_probes = 8)
  p <- x$probes
  expect_identical(as.vector(table(p$component)), c(6L, 8L))
  expect_identical(attr(p, "dropped"), c(0L, 4L))
  # Caller probes carry no component, never count against a cap, and
  # apply to every pair.
  given <- rl_cmp(rl_two_sets(c("/a", "/a"), c("/y", "/z")),
                  urls = c("/q", "/a"), max_probes = 8)$probes
  expect_identical(given$component[1:2], c(NA_integer_, NA_integer_))
  expect_identical(attr(given, "dropped"), c(0L, 4L))
  expect_false("/a" %in% given$url[given$origin == "derived"])
  # No cut, no drop; no derivation, no drop in either component.
  cut_none <- rl_cmp(rl_two_sets(c("/a", "/b"), c("/y", "/z")))$probes
  expect_identical(attr(cut_none, "dropped"), c(0L, 0L))
  none <- rl_cmp(rl_two_sets(c("/a", "/b"), c("/y", "/z")),
                 derive_probes = FALSE)$probes
  expect_identical(attr(none, "dropped"), c(0L, 0L))
  expect_identical(nrow(none), 0L)
})

test_that("(a) a value two components derive is a probe of each", {
  docs <- rl_two_sets(c("/a", "/b"), c("/a", "/c"))
  docs$body[[3L]] <- charToRaw("User-agent: *\nDisallow: /a\n# set two\n")
  x <- rl_cmp(docs, readers = "google", tokens = "ExampleBot")
  p <- x$probes
  # Ties: /a once per component, each naming its own first source.
  expect_identical(p$component[p$url == "/a"], 1:2)
  expect_identical(p$source_document_id[p$url == "/a"], c("d1", "d3"))
  expect_identical(nrow(p), 24L)
  expect_false(anyDuplicated(paste(p$component, p$url)) > 0L)
  # A derived probe is evaluated and joined only within its component.
  dc <- x$document_cells
  comp <- p$component[match(dc$probe_id, p$probe_id)]
  expect_identical(comp, rep(rep(1:2, each = 12L), each = 2L))
  expect_identical(as.vector(table(dc$document_id)), rep(12L, 4L))
  label <- x$documents$body_label
  cells_comp <- p$component[match(x$cells$probe_id, p$probe_id)]
  expect_true(all(cells_comp[x$cells$body_label %in% label[1:2]] == 1L))
  expect_true(all(cells_comp[x$cells$body_label %in% label[3:4]] == 2L))
  expect_identical(nrow(x$cells), 48L)
  # Each pair compares its own component's probes.
  dch <- x$decision_changes
  expect_true(all(p$component[match(dch$probe_id[dch$pair_id == "pair_1"],
                                    p$probe_id)] == 1L))
  expect_true(all(p$component[match(dch$probe_id[dch$pair_id == "pair_2"],
                                    p$probe_id)] == 2L))
  expect_gt(sum(dch$pair_id == "pair_2"), 0L)
})

test_that("(a) two sets of the same bytes share cells, not probes", {
  x <- rl_cmp(rl_two_sets(c("/a", "/b"), c("/a", "/b")),
              readers = "google", tokens = "ExampleBot")
  p <- x$probes
  expect_identical(as.vector(table(p$component)), c(12L, 12L))
  # One key per body, each evaluated on both components' probes.
  expect_identical(nrow(x$cells), 48L)
  dch <- x$decision_changes
  comp <- p$component[match(dch$probe_id, p$probe_id)]
  expect_identical(comp, rep(1:2, each = sum(dch$pair_id == "pair_1")))
  expect_identical(comp[dch$pair_id == "pair_2"],
                   rep(2L, sum(dch$pair_id == "pair_2")))
  pr <- x$pair_readers
  expect_identical(pr$n_decision_changes[[1L]], pr$n_decision_changes[[2L]])
  expect_identical(pr$n_decision_changes[[1L]], sum(dch$pair_id == "pair_1"))
})

# Set s: d1 (/x, with a comment), d2 (/y), d3 (/x); d4 in another set. The
# one explicit pair, d4 -> d3, leaves d1 and d2 in no pair.
rl_peer_docs <- function() {
  docs <- rl_docs(paste0(rl_rule("/x"), "# one\n"), rl_rule("/y"),
                  rl_rule("/x"), "User-agent: b\nDisallow: /y\n")
  docs$comparison_set <- c("s", "s", "s", "other")
  docs
}

rl_peer_cmp <- function(docs, pairs) {
  pairs <- data.frame(from_document_id = pairs[[1L]],
                      to_document_id = pairs[[2L]], stringsAsFactors = FALSE)
  rl_cmp(docs, readers = "google", tokens = "ExampleBot", pairs = pairs)
}

test_that("(a) the decision walk reads versions in no pair from their bytes", {
  # d1 and d2 are in no pair, yet they are versions of d3's set and scope:
  # the probes d3's component derives are evaluated on their keys for the
  # walk, so d3 returns to d1's decisions.
  x <- rl_peer_cmp(rl_peer_docs(), list("d4", "d3"))
  dch <- x$decision_changes
  expect_identical(dch$returning, rep("TRUE", 6L))
  # Those cells feed the walk only: no row of `cells` or `document_cells`
  # for a document in no pair under a derived probe.
  expect_false(any(c("d1", "d2") %in% x$document_cells$document_id))
  label <- x$documents$body_label
  expect_false(any(label[1:2] %in% x$cells$body_label))
  expect_identical(nrow(x$cells), nrow(x$document_cells))
})

test_that("(a) a version in no pair is known where it shares bytes", {
  # d1 shares d3's bytes, so it has d3's cells; d2, in no pair, is still a
  # stored version of known bytes, never "uncertain" for want of a cell.
  docs <- rl_peer_docs()
  docs$body[[1L]] <- docs$body[[3L]]
  x <- rl_peer_cmp(docs, list("d4", "d3"))
  expect_identical(x$decision_changes$returning, rep("TRUE", 6L))
  expect_identical(x$documents$body_returning[[3L]], "TRUE")
})

test_that("(a) the walk reuses a URL another component of the set derives", {
  # One set: d1 (/a), d2 (/b), each with a comment, then d3 (/b), d4 (/a);
  # pairs (d1, d2) and (d3, d4), two components deriving the same URLs
  # under their own probe ids. d4 returns to d1's decisions.
  docs <- rl_docs(paste0(rl_rule("/a"), "# c\n"),
                  paste0(rl_rule("/b"), "# c\n"), rl_rule("/b"), rl_rule("/a"))
  x <- rl_peer_cmp(docs, list(c("d1", "d3"), c("d2", "d4")))
  dch <- x$decision_changes
  expect_identical(dch$returning[dch$pair_id == "pair_2"], rep("TRUE", 12L))
  expect_identical(dch$returning[dch$pair_id == "pair_1"], rep("FALSE", 12L))
  # Each pair still compares only its own component's probes.
  p <- x$probes
  comp <- p$component[match(dch$probe_id, p$probe_id)]
  expect_identical(comp, rep(1:2, each = 12L))
})

test_that("(a) orders apart only past 15 digits are no tie for the walk", {
  # Exact order values, as the walk itself reads them: these differ in the
  # sixteenth significant digit, so set s is ordered and d3 returns to d1.
  docs <- rl_peer_docs()
  docs$order <- c(1733400000.123456, 1733400000.123457, 1733400000.123458, 1)
  x <- rl_peer_cmp(docs, list("d4", "d3"))
  expect_identical(x$decision_changes$returning, rep("TRUE", 6L))
})

# rl_peer_docs() with d1 over claude's 500,000-byte limit: d1 is in no
# pair, so no row of `cells` is d1's.
rl_big_peer_docs <- function() {
  docs <- rl_peer_docs()
  docs$body[[1L]] <- c(charToRaw(rl_rule("/x")),
                       rep(charToRaw(paste0(strrep("#", 99L), "\n")), 6000L))
  docs
}

test_that("(a) a refused peer the walk reads warns, one it never reads not", {
  pairs <- data.frame(from_document_id = "d4", to_document_id = "d3",
                      stringsAsFactors = FALSE)
  expect_warning(
    x <- rl_cmp(rl_big_peer_docs(), readers = c("claude", "google"),
                tokens = "ClaudeBot", pairs = pairs),
    "`d1` (600,027 bytes)", fixed = TRUE,
    class = "robotstxtr_claude_host_refused"
  )
  expect_false("d1" %in% x$document_cells$document_id)
  dch <- x$decision_changes
  expect_identical(dch$returning[dch$to_reader == "claude"],
                   rep("FALSE", 6L))
  # d1 after d3: the walk to d3 stops at d3 and never reads d1.
  docs <- rl_big_peer_docs()
  docs$order <- c(3L, 1L, 2L, 1L)
  expect_no_warning(
    rl_cmp(docs, readers = c("claude", "google"), tokens = "ClaudeBot",
           pairs = pairs)
  )
})

# --- MR 4b decision (c): an ok 2xx fetch that stored no body ------------------

# A fetch that refused a 200 body over max_bytes: nothing stored.
rl_too_large <- function(env = parent.frame()) {
  local_mocked_bindings(cd_fetch = function(urls, agents, controls) {
    n <- length(urls)
    frame <- cd_fetch_frame(n)
    frame$fetch_outcome[] <- "body_too_large"
    frame$terminal_redirect_reason[] <- "none"
    frame$body_truncated[] <- FALSE
    list(status = rep("ok", n), frame = frame, bodies = vector("list", n),
         http_status = rep(200L, n), truncated = rep(FALSE, n),
         requests_made = n)
  }, .env = env)
}

rl_a <- "User-agent: *\nDisallow: /x\n"
rl_b <- "User-agent: c\nDisallow: /y\n"

# a1, a2, ... in one set and scope, `NA` marking the URL row whose 200
# stored no body; `other`, in another scope, paired with the last one, so
# the last one's change rows carry its `returning`.
rl_walk <- function(texts) {
  n <- length(texts)
  url <- is.na(texts)
  docs <- data.frame(
    document_id = c(sprintf("a%d", seq_len(n)), "other"),
    text = c(texts, "User-agent: b\nDisallow: /y\n"),
    url = c(ifelse(url, "https://a.example/", NA), NA),
    order = c(seq_len(n), 1L),
    scheme = c(ifelse(url, NA, "https"), "https"),
    host = c(ifelse(url, NA, "a.example"), "other.test"),
    stringsAsFactors = FALSE
  )
  pairs <- data.frame(from_document_id = "other",
                      to_document_id = sprintf("a%d", n),
                      stringsAsFactors = FALSE)
  x <- robots_compare_documents(
    docs, tokens = "ExampleBot", readers = "google", urls = "/x",
    pairs = pairs, derive_probes = FALSE, max_requests = 1
  )
  added <- function(table) table$returning[table$change == "added"]
  list(
    body = x$documents$body_returning[[n]],
    rule = added(x$rule_changes),
    group = added(x$group_changes),
    decision = x$decision_changes$returning,
    x = x
  )
}

test_that("(c) every level's returning is uncertain through a bodyless 2xx", {
  # The bodyless version is unknown bytes: uncertain wherever it lies
  # between the versions a recurrence compares, at every level, as the
  # decisions walk reads its incomplete status cell. Before the first
  # occurrence, or before a complete version just before, it decides
  # nothing.
  rl_too_large()
  cases <- list(
    `A, -, A` = list(texts = c(rl_a, NA, rl_a), body = "uncertain",
                     rule = "uncertain", decision = "uncertain"),
    `A, B, -, A` = list(texts = c(rl_a, rl_b, NA, rl_a), body = "uncertain",
                        rule = "uncertain", decision = "uncertain"),
    `A, -, B, A` = list(texts = c(rl_a, NA, rl_b, rl_a), body = "TRUE",
                        rule = "TRUE", decision = "TRUE"),
    `-, A, A` = list(texts = c(NA, rl_a, rl_a), body = "FALSE",
                     rule = "FALSE", decision = "FALSE")
  )
  for (name in names(cases)) {
    k <- cases[[name]]
    got <- rl_walk(k$texts)
    expect_identical(got$x$documents$document_status,
                     rep("ok", length(k$texts) + 1L), info = name)
    expect_identical(got$body, k$body, info = name)
    expect_identical(got$rule, k$rule, info = name)
    expect_identical(got$group, k$rule, info = name)
    expect_identical(got$decision, k$decision, info = name)
    # The bodyless version itself has no label, so no body_returning.
    bodyless <- which(is.na(k$texts))
    expect_identical(got$x$documents$body_returning[bodyless], NA_character_,
                     info = name)
  }
})
