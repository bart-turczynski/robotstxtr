# Document comparison: robots_compare_documents().
# Covers offline dedup & body_label, A->B->A recurrence, levels (bytes,
# decisions, rules), cross-reader rule/decision diffs (including Bing-only
# regrouping and Gemini joining Google's parse), derived probes with long
# rule-value safety, budgeted remote URL rows, and under each reader: moved
# and reordered rules, A->B->C->A, one rule returning alone, slash
# boundaries and relocation; U+2028 under Google.

test_that("offline comparison deduplicates bodies and detects A->B->A", {
  local_no_fetch()
  a <- "User-agent: *\nDisallow: /a\n"
  b <- "User-agent: *\nDisallow: /b\n"
  docs <- data.frame(
    document_id = c("t1", "t2", "t3"),
    text = c(a, b, a),
    order = 1:3,
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_documents(
    docs,
    tokens = "FooBot",
    readers = "google",
    urls = c("https://example.com/a", "https://example.com/b"),
    derive_probes = FALSE
  )
  expect_s3_class(cmp, "robotstxtr_document_comparison")
  expect_identical(
    cmp$documents$body_label[[1L]], cmp$documents$body_label[[3L]]
  )
  expect_false(identical(
    cmp$documents$body_label[[1L]], cmp$documents$body_label[[2L]]
  ))
  expect_identical(cmp$documents$body_returning, c("FALSE", "FALSE", "TRUE"))
  expect_identical(cmp$pairs$bytes_equal, c(FALSE, FALSE))
  expect_gte(nrow(cmp$decision_changes), 2L)
  expect_gte(nrow(cmp$rule_changes), 2L)
})

test_that("Bing-only regrouping shows as a Bing change, not Google", {
  local_no_fetch()
  # Sitemap between two User-agent lines seals the group on Bing (family 2)
  # but stays one stacked group on Google.
  stacked <- paste0(
    "User-agent: BotA\nUser-agent: BotB\nDisallow: /x\n",
    "Sitemap: https://example.com/s.xml\n"
  )
  split_bing <- paste0(
    "User-agent: BotA\nSitemap: https://example.com/s.xml\n",
    "User-agent: BotB\nDisallow: /x\n"
  )
  docs <- data.frame(
    document_id = c("before", "after"),
    text = c(stacked, split_bing),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_documents(
    docs,
    tokens = c("BotA", "BotB"),
    readers = c("google", "bing"),
    urls = "https://example.com/x",
    derive_probes = FALSE
  )
  pr <- cmp$pair_readers
  g_row <- pr[pr$from_reader == "google" & pr$to_reader == "google", ]
  b_row <- pr[pr$from_reader == "bing" & pr$to_reader == "bing", ]
  dc <- cmp$decision_changes
  g_flips <- dc[
    dc$from_reader == "google" & dc$to_reader == "google" &
      dc$from_url_decision != dc$to_url_decision,
  ]
  b_flips <- dc[
    dc$from_reader == "bing" & dc$to_reader == "bing" &
      dc$from_url_decision != dc$to_url_decision,
  ]
  expect_identical(nrow(g_flips), 0L)
  expect_gt(nrow(b_flips), 0L)
  expect_identical(g_row$n_rule_changes, 0L)
  expect_gt(b_row$n_rule_changes, 0L)
})

test_that("gemini joins Google's parse and detects Google-Extended diffs", {
  local_no_fetch()
  v1 <- "User-agent: *\nAllow: /\n"
  v2 <- paste0(
    "User-agent: Google-Extended\nDisallow: /ai\n\nUser-agent: *\nAllow: /\n"
  )
  docs <- data.frame(
    document_id = c("v1", "v2"),
    text = c(v1, v2),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_documents(
    docs,
    tokens = c("Googlebot", "GoogleAgent-URLContext"),
    readers = c("google", "gemini"),
    urls = "https://example.com/ai",
    derive_probes = FALSE
  )
  dc <- cmp$decision_changes
  gem_flip <- dc[
    dc$from_reader == "gemini" & dc$to_reader == "gemini" &
      dc$token == "GoogleAgent-URLContext" &
      dc$from_url_decision != dc$to_url_decision,
  ]
  expect_identical(nrow(gem_flip), 1L)
  expect_identical(gem_flip$from_url_decision, "allow")
  expect_identical(gem_flip$to_url_decision, "disallow")
  g_flip <- dc[
    dc$from_reader == "google" & dc$to_reader == "google" &
      dc$token == "Googlebot" &
      dc$from_url_decision != dc$to_url_decision,
  ]
  expect_identical(nrow(g_flip), 0L)
})

test_that("derive_probes handles rule values over 5,000 bytes safely", {
  local_no_fetch()
  long_val <- sprintf("/%s", strrep("a", 6000L))
  docs <- data.frame(
    document_id = c("v1", "v2"),
    text = c(
      paste0("User-agent: *\nDisallow: ", long_val, "\n"),
      "User-agent: *\nAllow: /\n"
    ),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  cmp <- expect_no_error(robots_compare_documents(
    docs, tokens = "FooBot", readers = "google", derive_probes = TRUE
  ))
  expect_s3_class(cmp, "robotstxtr_document_comparison")
  expect_gte(nrow(cmp$probes), 1L)
})

test_that("remote URL rows obey max_requests and mark budget_exhausted", {
  router <- fake_router(list(
    "http://one.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /a\n")
    },
    "http://two.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /b\n")
    }
  ))
  local_fake_ssrfr(router$handler)

  docs <- data.frame(
    document_id = c("d1", "d2"),
    url = c("http://one.test/robots.txt", "http://two.test/robots.txt"),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_documents(
    docs,
    tokens = "FooBot",
    readers = "google",
    levels = "bytes",
    derive_probes = FALSE,
    max_requests = 1L
  )
  expect_identical(cmp$documents$document_status, c("ok", "budget_exhausted"))
  expect_length(router$seen$urls, 1L)
})

test_that("input validation aborts before any fetch on bad input", {
  local_no_fetch()
  expect_error(
    robots_compare_documents(
      data.frame(id = "a", text = "User-agent: *\n"),
      tokens = "FooBot"
    ),
    class = "robotstxtr_error"
  )
  expect_error(
    robots_compare_documents(
      data.frame(document_id = "a", text = "User-agent: *\n"),
      tokens = "FooBot",
      levels = "nonsense"
    ),
    class = "robotstxtr_error"
  )
  expect_error(
    robots_compare_documents(
      data.frame(document_id = "a", text = "User-agent: *\n"),
      tokens = "FooBot",
      levels = c("bytes", "diagnostics"),
      derive_probes = FALSE
    ),
    class = "robotstxtr_level_not_built"
  )
  expect_error(
    robots_compare_documents(
      data.frame(document_id = "a", text = "User-agent: *\n"),
      tokens = character()
    ),
    class = "robotstxtr_error"
  )
  expect_error(
    robots_compare_documents(
      data.frame(document_id = "a", text = "User-agent: *\n"),
      tokens = "Bad/1.0"
    ),
    class = "robotstxtr_error"
  )
  expect_error(
    robots_compare_documents(
      data.frame(document_id = "a", text = "User-agent: *\n"),
      tokens = "FooBot",
      readers = "claude",
      url_normalization = "none"
    ),
    class = "robotstxtr_error"
  )
  expect_error(
    robots_compare_documents(
      data.frame(document_id = "a", text = "User-agent: *\n"),
      tokens = "FooBot",
      readers = "google",
      url_normalization = "bogus_mode"
    ),
    class = "robotstxtr_error"
  )
  expect_error(
    robots_compare_documents(
      data.frame(
        document_id = c("a", "b"),
        text = c("User-agent: *\n", "User-agent: *\n"),
        order = c(1, 1),
        stringsAsFactors = FALSE
      ),
      tokens = "FooBot",
      derive_probes = FALSE
    ),
    class = "robotstxtr_error"
  )
})

test_that("explicit pairs support cross-reader diffs and reject bad pairs", {
  local_no_fetch()
  docs <- data.frame(
    document_id = c("d1", "d2"),
    text = c(
      "User-agent: *\nDisallow: /a\n",
      "User-agent: *\nDisallow: /b\n"
    ),
    stringsAsFactors = FALSE
  )
  pairs <- data.frame(
    from_document_id = "d1",
    to_document_id = "d2",
    from_reader = "google",
    to_reader = "bing",
    stringsAsFactors = FALSE
  )
  expect_warning(
    cmp <- robots_compare_documents(
      docs,
      tokens = "bingbot",
      readers = c("google", "bing"),
      urls = c("https://example.com/a", "https://example.com/b"),
      pairs = pairs,
      derive_probes = FALSE,
      url_normalization = "none"
    ),
    "order"
  )
  expect_identical(nrow(cmp$pairs), 1L)
  expect_identical(cmp$pair_readers$from_reader, "google")
  expect_identical(cmp$pair_readers$to_reader, "bing")

  expect_error(
    robots_compare_documents(
      docs,
      tokens = "FooBot",
      pairs = data.frame(from_document_id = "missing", to_document_id = "d2")
    ),
    class = "robotstxtr_error"
  )
  expect_error(
    robots_compare_documents(
      docs,
      tokens = "FooBot",
      readers = "google",
      pairs = data.frame(
        from_document_id = "d1",
        to_document_id = "d2",
        from_reader = "bing",
        to_reader = "google"
      )
    ),
    class = "robotstxtr_error"
  )
})

test_that("file, raw body, scope, non-2xx captures and read errors work", {
  local_no_fetch()
  f1 <- tempfile(fileext = ".txt")
  on.exit(unlink(f1), add = TRUE)
  writeBin(charToRaw("User-agent: *\nDisallow: /secret\n"), f1)

  docs <- data.frame(
    document_id = c("from_file", "missing_file", "stored_404"),
    file = c(f1, file.path(tempdir(), "does-not-exist-xyz.txt"), NA_character_),
    text = c(NA_character_, NA_character_, "Not Found"),
    http_status = c(200L, NA_integer_, 404L),
    scheme = c("https", "https", "https"),
    host = c("Example.COM", "Example.COM", "Example.COM"),
    port = c(8443L, 8443L, 8443L),
    order = 1:3,
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_documents(
    docs,
    tokens = "FooBot",
    readers = "google",
    urls = "/secret",
    derive_probes = FALSE
  )
  expect_identical(cmp$documents$document_status, c("ok", "read_error", "ok"))
  expect_true(is.na(cmp$documents$body_label[[3L]]))
  expect_true(all(is.na(cmp$pairs$bytes_equal)))
  expect_true(any(grepl("https://example.com:8443/secret",
                        cmp$document_cells$url, fixed = TRUE)))

  raw_docs <- data.frame(
    document_id = c("r1", "r2"),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  raw_docs$body <- list(
    raw(0), charToRaw("User-agent: *\nDisallow: /caf\xc3\xa9\n")
  )
  cmp_raw <- robots_compare_documents(
    raw_docs,
    tokens = "FooBot",
    readers = c("google", "yandex", "rfc9309"),
    derive_probes = TRUE
  )
  expect_identical(cmp_raw$documents$source_kind, c("body", "body"))
  expect_gte(nrow(cmp_raw$probes), 1L)
  expect_true(any(grepl("not_available", cmp_raw$readers$rules, fixed = TRUE)))
})

test_that("Claude refusal emits warning and fetched URL rows run full levels", {
  oversized <- charToRaw(
    paste0("User-agent: *\nAllow: /\n# ", strrep("a", 500100L), "\n")
  )
  docs_claude <- data.frame(
    document_id = c("ok", "big"),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  docs_claude$body <- list(charToRaw("User-agent: *\nAllow: /\n"), oversized)
  local_no_fetch()
  expect_warning(
    cmp_c <- robots_compare_documents(
      docs_claude,
      tokens = "Claude-User",
      readers = "claude",
      urls = "https://example.com/a",
      derive_probes = FALSE
    ),
    class = "robotstxtr_claude_host_refused"
  )
  expect_gte(nrow(cmp_c$decision_changes), 1L)

  bad_utf8 <- c(
    charToRaw("User-agent: *\nDisallow: /a"), as.raw(0xff), charToRaw("\n")
  )
  docs_u8 <- data.frame(
    document_id = c("ok", "bad_u8"),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  docs_u8$body <- list(charToRaw("User-agent: *\nAllow: /\n"), bad_utf8)
  cmp_u8 <- robots_compare_documents(
    docs_u8,
    tokens = "Claude-User",
    readers = c("google", "claude"),
    urls = "https://example.com/a",
    derive_probes = TRUE
  )
  expect_s3_class(cmp_u8, "robotstxtr_document_comparison")

  router <- fake_router(list(
    "http://one.test/robots.txt" = function(req) {
      fake_response(200L, body = "User-agent: *\nDisallow: /a?x=1*\n")
    },
    "http://two.test/robots.txt" = function(req) {
      fake_response(404L, body = "missing")
    }
  ))
  local_fake_ssrfr(router$handler)

  url_docs <- data.frame(
    document_id = c("u1", "u2"),
    url = c("http://one.test/robots.txt", "http://two.test/robots.txt"),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  cmp_off <- robots_compare_documents(
    url_docs,
    tokens = "FooBot",
    readers = "google",
    levels = "bytes",
    derive_probes = FALSE,
    max_requests = 0L
  )
  expect_identical(
    cmp_off$documents$document_status, c("not_requested", "not_requested")
  )

  cmp_live <- robots_compare_documents(
    url_docs,
    tokens = "FooBot",
    readers = "google",
    urls = "http://one.test/a?x=12",
    pairs = data.frame(
      from_document_id = "u1",
      to_document_id = "u2",
      stringsAsFactors = FALSE
    ),
    levels = c("bytes", "decisions", "rules"),
    derive_probes = TRUE,
    max_requests = 5L
  )
  expect_identical(cmp_live$documents$document_status, c("ok", "ok"))
  expect_identical(cmp_live$documents$http_status, c(200L, 404L))
  expect_gte(nrow(cmp_live$decision_changes), 1L)
})

test_that("a refused older version in no pair is named in the warning", {
  big <- c(charToRaw("User-agent: *\nDisallow: /b\n#"),
           rep(charToRaw("x"), 500000L))
  docs <- data.frame(document_id = c("first", "second", "third"), order = 1:3)
  docs$body <- list(
    big, charToRaw("User-agent: *\nDisallow: /a\n"),
    charToRaw("User-agent: *\nAllow: /a\n")
  )
  # No probe of the caller's, which every document would be asked. The ones
  # derived are the pair's, so only `third`'s walk back reads `first`.
  pairs <- data.frame(from_document_id = "second", to_document_id = "third")
  expect_warning(
    cmp <- robots_compare_documents(
      docs, tokens = "Claude-User", readers = "claude", pairs = pairs
    ),
    "cells of document row 1 (500,028 bytes) read", fixed = TRUE,
    class = "robotstxtr_claude_host_refused"
  )
  expect_identical(unique(cmp$decision_changes$to_document_id), "third")
  expect_false("first" %in% cmp$document_cells$document_id)
})

test_that("Yandex parse inventory reaches full comparator parity", {
  local_no_fetch()
  # Comment line between two User-agent lines breaks the stack on Yandex
  # (BotA loses /x), while Google keeps one stacked group.
  stacked <- "User-agent: BotA\nUser-agent: BotB\nDisallow: /x\n"
  split_ydx <- "User-agent: BotA\n# note\nUser-agent: BotB\nDisallow: /x\n"
  docs <- data.frame(
    document_id = c("before", "after"),
    text = c(stacked, split_ydx),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  cmp <- robots_compare_documents(
    docs,
    tokens = c("BotA", "BotB"),
    readers = c("google", "yandex"),
    urls = "https://example.com/x",
    derive_probes = FALSE
  )
  y_cap <- cmp$readers[cmp$readers$reader == "yandex", ]
  expect_identical(y_cap$decisions, "available")
  expect_identical(y_cap$selected_group, "available")
  expect_identical(y_cap$rules, "available")
  expect_identical(y_cap$groups, "available")
  expect_identical(y_cap$other_lines, "available")

  pr <- cmp$pair_readers
  g_row <- pr[pr$from_reader == "google" & pr$to_reader == "google", ]
  y_row <- pr[pr$from_reader == "yandex" & pr$to_reader == "yandex", ]
  expect_identical(y_row$status, "compared")
  expect_identical(g_row$n_rule_changes, 0L)
  expect_gt(y_row$n_rule_changes, 0L)

  y_cells <- cmp$cells[
    cmp$cells$reader == "yandex" & cmp$cells$token == "BotA",
  ]
  expect_identical(y_cells$url_decision, c("disallow", "allow"))
  expect_identical(y_cells$selected_group_lines[[1L]], c(1L, 2L, 3L))
  expect_identical(y_cells$selected_group_lines[[2L]], 1L)

  # Over Yandex's 512,000-byte limit on a fetched 200, the evaluator returns
  # policy_allow_all without reading rules, so the comparator declines a
  # Yandex rules view.
  big <- paste0("User-agent: *\nDisallow: /x\n#", strrep("a", 512100L), "\n")
  big_docs <- data.frame(
    document_id = c("small", "big"),
    text = c("User-agent: *\nDisallow: /x\n", big),
    http_status = c(200L, 200L),
    order = 1:2,
    stringsAsFactors = FALSE
  )
  cmp_big <- robots_compare_documents(
    big_docs,
    tokens = "Yandex",
    readers = "yandex",
    urls = "https://example.com/x",
    derive_probes = FALSE
  )
  expect_true(is.na(cmp_big$pair_readers$n_rule_changes))
  expect_identical(
    sum(cmp_big$rules$body_label == cmp_big$documents$body_label[[2L]]), 0L
  )
})

# Versions of one robots.txt held as text, compared under each reader against
# itself for one token no reader has a profile for.
compare_versions <- function(..., readers = c("google", "bing", "yandex")) {
  versions <- c(...)
  robots_compare_documents(
    data.frame(
      document_id = sprintf("v%d", seq_along(versions)),
      text = versions, order = seq_along(versions), stringsAsFactors = FALSE
    ),
    tokens = "ExampleBot", readers = readers
  )
}

# One reader's own rows of a change table, or of `pair_readers`.
rows_under <- function(table, reader) {
  table[table$from_reader == reader & table$to_reader == reader, ,
        drop = FALSE]
}

# One reader's decision flips as "<probe> <from> <to>", sorted.
flips_under <- function(cmp, reader) {
  dc <- rows_under(cmp$decision_changes, reader)
  dc <- dc[dc$from_url_decision != dc$to_url_decision, ]
  url <- cmp$probes$url[match(dc$probe_id, cmp$probes$probe_id)]
  sort(paste(url, dc$from_url_decision, dc$to_url_decision), method = "radix")
}

as_text <- function(values) vapply(values, rawToChar, character(1L))

test_that("U+2028 after a value changes Google's rules and decisions", {
  local_no_fetch()
  # robots.cc reads `*` as global only alone or before isspace(), which
  # U+2028 (E2 80 A8) is not, so the group names no one.
  cmp <- compare_versions(
    "User-agent: *\u2028\nDisallow: /private/\u2028\n",
    "User-agent: *\nDisallow: /private/\n",
    readers = "google"
  )
  rc <- cmp$rule_changes
  expect_identical(rc$change, c("removed", "added"))
  expect_identical(rc$from_group_key, c("", NA))
  expect_identical(rc$to_group_key, c(NA, "*"))
  plain <- charToRaw("/private/")
  expect_identical(rc$value_raw,
                   list(c(plain, as.raw(c(0xe2, 0x80, 0xa8))), plain))
  expect_true("/private/x allow disallow" %in% flips_under(cmp, "google"))
})

test_that("a moved rule is one row and a reordered one is none", {
  local_no_fetch()
  before <- paste0("User-agent: a\nDisallow: /x\nDisallow: /y\n\n",
                   "User-agent: b\nAllow: /z\n")
  moved <- compare_versions(before, paste0(
    "User-agent: a\nDisallow: /y\n\nUser-agent: b\nAllow: /z\nDisallow: /x\n"
  ))
  # Within a group, and the groups among themselves.
  reordered <- compare_versions(before, paste0(
    "User-agent: b\nAllow: /z\n\nUser-agent: a\nDisallow: /y\nDisallow: /x\n"
  ))
  for (reader in c("google", "bing", "yandex")) {
    rc <- rows_under(moved$rule_changes, reader)
    expect_identical(rc$change, "moved", info = reader)
    expect_identical(as_text(rc$value_raw), "/x", info = reader)
    expect_identical(c(rc$from_group_key, rc$to_group_key), c("a", "b"),
                     info = reader)
    expect_identical(c(rc$from_lines, rc$to_lines), list(2L, 6L),
                     info = reader)
    pr <- rows_under(reordered$pair_readers, reader)
    expect_identical(pr$status, "compared", info = reader)
    expect_identical(pr$n_rule_changes, 0L, info = reader)
  }
  expect_identical(nrow(moved$group_changes), 0L)
  expect_identical(nrow(reordered$rule_changes), 0L)
  expect_identical(nrow(reordered$group_changes), 0L)
})

test_that("A, B, C, A returns as a body, and one rule returns alone", {
  local_no_fetch()
  a <- "User-agent: *\nDisallow: /a\n"
  b <- "User-agent: *\nDisallow: /b\n"
  whole <- compare_versions(a, b, "User-agent: *\nDisallow: /c\n", a)
  expect_identical(whole$documents$body_returning,
                   c("FALSE", "FALSE", "FALSE", "TRUE"))
  # /r is back in the third version, beside a line no version had.
  single <- compare_versions("User-agent: *\nDisallow: /r\nDisallow: /a\n", b,
                             "User-agent: *\nDisallow: /r\nDisallow: /c\n")
  expect_identical(single$documents$body_returning, rep("FALSE", 3L))
  expect_identical(nrow(whole$group_changes), 0L)
  for (reader in c("google", "bing", "yandex")) {
    rc <- rows_under(whole$rule_changes, reader)
    back <- rc$pair_id == "pair_3" & rc$change == "added"
    expect_identical(as_text(rc$value_raw[back]), "/a", info = reader)
    expect_identical(rc$returning, ifelse(back, "TRUE", "FALSE"),
                     info = reader)
    dc <- rows_under(whole$decision_changes, reader)
    at_a <- dc$probe_id == whole$probes$probe_id[whole$probes$url == "/a"]
    expect_identical(dc$pair_id[at_a], c("pair_1", "pair_3"), info = reader)
    expect_identical(dc$returning[at_a], c("FALSE", "TRUE"), info = reader)

    rc <- rows_under(single$rule_changes, reader)
    rc <- rc[rc$pair_id == "pair_2" & rc$change == "added", ]
    expect_identical(as_text(rc$value_raw), c("/r", "/c"), info = reader)
    expect_identical(rc$returning, c("TRUE", "FALSE"), info = reader)
  }
})

test_that("a rule's return is told for each version that has a row", {
  local_no_fetch()
  rule <- function(x) paste0("User-agent: *\n", paste0("Disallow: /", x, "\n",
                                                       collapse = ""))
  docs <- data.frame(
    document_id = sprintf("v%d", 1:6), order = 1:6,
    text = c(rule(c("r", "s")), rule("b"), rule(c("r", "c")), rule("d"),
             rule("s"), rule("r")),
    capture_state = c(rep("complete", 3L), "incomplete", rep("complete", 2L)),
    stringsAsFactors = FALSE
  )
  # Two pairs end at the third version: both rows have its verdict.
  pairs <- data.frame(
    from_document_id = c("v2", "v1", "v3", "v5"),
    to_document_id = c("v3", "v3", "v5", "v6")
  )
  cmp <- robots_compare_documents(
    docs, tokens = "ExampleBot", readers = "google", pairs = pairs
  )
  rc <- cmp$rule_changes
  rc <- rc[rc$change == "added", ]
  expect_identical(
    paste(rc$from_document_id, rc$to_document_id, as_text(rc$value_raw),
          rc$returning),
    c("v2 v3 /r TRUE", "v2 v3 /c FALSE", "v1 v3 /c FALSE",
      "v3 v5 /s uncertain", "v5 v6 /r TRUE")
  )
})

test_that("derived probes show slash-boundary and relocation changes", {
  local_no_fetch()
  readers <- c("google", "bing", "yandex")
  # RFC 9309 section 2.2.2: a value matches from the start of the path, `*`
  # any run of characters, `$` the end.
  boundary <- c("/P", "/P?q", "/Px")
  cases <- list(
    list("/P", "/P/", boundary),
    list("/P*", "/P/*", boundary),
    list("/P", "/P*", character()),
    list("/P/", "/P/*", character()),
    list("/P$", "/P/$", c("/P", "/P/"))
  )
  for (type in c("Disallow", "Allow")) {
    lead <- if (type == "Allow") "User-agent: *\nDisallow: /\n" else
      "User-agent: *\n"
    for (case in cases) {
      cmp <- compare_versions(paste0(lead, type, ": ", case[[1L]], "\n"),
                              paste0(lead, type, ": ", case[[2L]], "\n"))
      for (reader in readers) {
        url <- sub(" .*", "", flips_under(cmp, reader))
        expect_identical(url, case[[3L]],
                         info = paste(type, case[[1L]], case[[2L]], reader))
      }
    }
  }
  moved <- compare_versions("User-agent: *\nDisallow: /blocked/\n",
                            "User-agent: *\nDisallow: /prefix/blocked/\n")
  # The bare form too, though neither version decides it differently.
  expect_true(all(c("/blocked", "/prefix/blocked") %in% moved$probes$url))
  for (reader in readers) {
    expect_identical(rows_under(moved$rule_changes, reader)$change,
                     c("removed", "added"), info = reader)
    expect_identical(flips_under(moved, reader), c(
      "/blocked/ disallow allow", "/blocked/?q disallow allow",
      "/blocked/x disallow allow", "/prefix/blocked/ allow disallow",
      "/prefix/blocked/?q allow disallow", "/prefix/blocked/x allow disallow"
    ), info = reader)
  }
})

test_that("stacked Bing cells include only the rules their token reads", {
  # robotstxtbing 0.4.0 section 9.2.4. All three agents are named, so
  # AdIdxBot's lack of wildcard fallback cannot explain a missing rule.
  local_no_fetch()
  tokens <- c("bingbot", "adidxbot", "OtherBot")
  fields <- c("Disallow", "Disalow", "Dissallow")
  agents <- paste0("User-agent: ", tokens, "\n", collapse = "")
  bodies <- paste0(agents, fields, ": /x\n")
  cmp <- robots_compare_documents(
    data.frame(document_id = fields, order = 1:3, text = bodies),
    tokens = tokens, readers = "bing", urls = "https://example.com/x",
    derive_probes = FALSE
  )
  expect_equal(nrow(cmp$cells), 9L)
  for (i in seq_along(fields)) {
    cells <- cmp$cells[cmp$cells$body_label == paste0("body_", i), ]
    cells <- cells[match(tokens, cells$token), ]
    reads <- list(c(TRUE, TRUE, TRUE), c(TRUE, TRUE, FALSE),
                  c(TRUE, TRUE, FALSE))[[i]]
    expect_identical(cells$url_decision, ifelse(reads, "disallow", "allow"))
    expect_identical(cells$matched_line, ifelse(reads, 4L, NA_integer_))
    expect_identical(cells$selected_group_lines,
                     lapply(reads, function(hit) if (hit) 1:4 else 1:3))
  }
})

test_that("a Bing cell follows its own token through misspelled names", {
  # robotstxtbing 0.4.0: `Useragent` opens a group, and `Dissallow` and
  # `Disalow` are rules, for bingbot and adidxbot alone.
  local_no_fetch()
  body <- paste0("User-agent: a\nDisallow: /a\n\n",
                 "Useragent: bingbot\nDisalow: /x\n\n",
                 "User-agent: adidxbot\nDissallow: /x\nDisalow: /y\n")
  cmp <- robots_compare_documents(
    data.frame(document_id = c("before", "after"), order = 1:2,
               text = c(body, paste0(body, "Disallow: /z\n"))),
    tokens = c("bingbot", "adidxbot", "a"), readers = "bing",
    urls = paste0("https://example.com", c("/x", "/y")),
    derive_probes = FALSE
  )
  cells <- cmp$cells[cmp$cells$body_label == "body_1", ]
  url <- cmp$probes$url[match(cells$probe_id, cmp$probes$probe_id)]
  cell <- function(token, path) {
    cells[cells$token == token & endsWith(url, path), ]
  }
  expect_identical(nrow(cells), 6L)
  expect_identical(cell("bingbot", "/x")$url_decision, "disallow")
  expect_identical(cell("bingbot", "/x")$matched_line, 5L)
  expect_identical(cell("bingbot", "/x")$selected_group_lines[[1L]], 4:5)
  expect_identical(cell("adidxbot", "/x")$matched_line, 8L)
  expect_identical(cell("adidxbot", "/y")$matched_line, 9L)
  expect_identical(cell("adidxbot", "/y")$selected_group_lines[[1L]], 7:9)
  expect_identical(cell("a", "/x")$url_decision, "allow")
  expect_identical(cell("a", "/x")$selected_group_lines[[1L]], 1:2)
  # The document-level rows follow the token too: `Dissallow` is no rule to it.
  lone <- robots_compare_documents(
    data.frame(document_id = c("before", "after"), order = 1:2,
               text = c("User-agent: *\n", "User-agent: *\nDissallow: /x\n")),
    tokens = "a", readers = "bing", urls = "https://example.com/x",
    derive_probes = FALSE
  )
  expect_identical(nrow(lone$rule_changes), 0L)
  expect_identical(lone$other_line_changes$change, "added")
  expect_identical(nrow(lone$decision_changes), 0L)
})

test_that("Bing's rule tables follow the crawler asked about", {
  # design/robotstxtbing-v2-spec.md section 9.2.4: each body holds a line that
  # Bing's own crawlers obey and any other token does not.
  local_no_fetch()
  stacked <- "User-agent: bingbot\nUser-agent: adidxbot\nUser-agent: Other\n"
  bodies <- c(
    rule = paste0(stacked, "Disallow: /a\nDissallow: /x\n"),
    agent = paste0(stacked, "Disallow: /a\n\nUseragent: ThirdBot\n",
                   "Disallow: /x\n"),
    colonless = paste0(stacked, "Disallow: /a\nDisallow /x\n")
  )
  plain <- paste0(stacked, "Disallow: /a\n")
  labels <- c(bingbot = "bing", adidxbot = "bing_adidxbot",
              Other = "bing_other")
  compare <- function(body, tokens, from = plain) {
    robots_compare_documents(
      data.frame(document_id = c("before", "after"), order = 1:2,
                 text = c(from, body)),
      tokens = tokens, readers = "bing",
      urls = paste0("https://example.com", c("/a", "/x")),
      derive_probes = FALSE
    )
  }
  asked <- c(as.list(names(labels)), list(names(labels)))
  for (name in names(bodies)) {
    for (tokens in asked) {
      info <- paste(name, toString(tokens))
      cmp <- compare(bodies[[name]], tokens)
      expect_identical(unique(cmp$rules$reader_view), unname(labels[tokens]),
                       info = info)
      # A rule of its own crawlers' readings only, for them alone.
      added <- cmp$rule_changes
      expect_identical(added$from_reader_view, added$to_reader_view,
                       info = info)
      x <- added[as_text(added$value_raw) == "/x", ]
      expect_identical(cmp$pair_readers$n_rule_changes, nrow(added),
                       info = info)
      own <- unname(labels[setdiff(tokens, "Other")])
      if (name == "agent") {
        # `Useragent` opens a group for Bing's crawlers; to any other token
        # the rule stays in the group before.
        expect_setequal(x$to_reader_view, unname(labels[tokens]))
        expect_identical(
          x$to_group_key == "thirdbot", x$to_reader_view != "bing_other",
          info = info
        )
        expect_setequal(cmp$group_changes$to_reader_view, own)
      } else {
        expect_identical(x$to_reader_view, own, info = info)
      }
      expect_setequal(
        cmp$other_line_changes$to_reader_view,
        unname(labels[intersect(tokens, "Other")])
      )
      # Each cell's line is one its own reading lists.
      cells <- cmp$cells[!is.na(cmp$cells$matched_line), ]
      expect_gt(nrow(cells), 0L)
      listed <- paste(cmp$rules$body_label, cmp$rules$reader_view,
                      cmp$rules$line)
      expect_true(all(paste(cells$body_label, labels[cells$token],
                            cells$matched_line) %in% listed), info = info)
    }
  }
})

test_that("two Bing readings of one file are never a change of it", {
  local_no_fetch()
  body <- paste0("Useragent: bingbot\nDissallow: /x\nDisallow /y\n",
                 "User-agent: *\nDisallow: /z\n")
  docs <- data.frame(document_id = c("a", "b"), order = 1:2,
                     text = c(body, body))
  tokens <- c("bingbot", "adidxbot", "Other")
  cmp <- robots_compare_documents(
    docs, tokens = tokens, readers = c("google", "bing"),
    urls = "https://example.com/x", derive_probes = FALSE
  )
  expect_identical(unique(cmp$rules$reader_view),
                   c("google", "bing", "bing_adidxbot", "bing_other"))
  for (table in c("rule_changes", "group_changes", "other_line_changes")) {
    expect_identical(nrow(cmp[[table]]), 0L, info = table)
  }
  expect_identical(cmp$pair_readers$n_rule_changes, c(0L, 0L))

  # Against another reader, each reading is compared with that reader.
  cross <- robots_compare_documents(
    docs, tokens = tokens, readers = c("google", "bing"),
    pairs = data.frame(from_document_id = "a", to_document_id = "b",
                       from_reader = "google", to_reader = "bing"),
    urls = "https://example.com/x", derive_probes = FALSE
  )
  expect_identical(unique(cross$rule_changes$from_reader_view), "google")
  expect_identical(cross$pair_readers$n_rule_changes,
                   nrow(cross$rule_changes))
  gone <- cross$rule_changes[cross$rule_changes$change == "removed", ]
  expect_identical(unique(gone$to_reader_view), "bing_other")
})

test_that("a URL's fragment goes, also with a line feed in it (#228)", {
  expect_identical(
    cd_probe_target(cd_validate_urls(c(
      "/#\nx", "/##\nx", "/a?b#c\r\n#d", "https://example.com/p#\nq", "/a\n#b"
    ))),
    c("/", "/", "/a?b", "/p", "/a\n")
  )
})
