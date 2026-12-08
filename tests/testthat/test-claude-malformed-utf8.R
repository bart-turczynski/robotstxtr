# Malformed UTF-8 in a robots.txt body: the `claude` reader reads each
# invalid sequence as U+FFFD before parsing and matching, as Claude-User
# did; the `chatgpt` reader and the google backend keep Google's byte
# reading.
#
# The six bodies are the ones agent-view served in its malformed-bytes probe,
# inlined byte for byte; each is checked against the
# SHA-256 of the served file. Google's C++ parser (RFC 9309 matching,
# robots.cc) reads them as bytes: it skips any leading prefix of a byte-order
# mark (EF, EF BB) and matches a high byte in a rule as its %XX escape. That
# is the "raw bytes" column of the probe's predictions. Claude-User, through
# the Claude API `web_fetch_20250910` tool (claude-haiku-5-5), behaved as
# the "U+FFFD replacement" column on 4 of 4 files, on 2026-12-07 and again
# on 2026-12-08 UTC, after a new robots.txt read: `claude` follows that
# column, `chatgpt` and the google backend the raw one.
# design/claude-reader-malformed-utf8.md holds the per-case table and the
# decoding boundary.
#
# Every target has a slug after the cell's path, as the probe asked it
# (`/t/%FF/<slug>/`): `claude` strips a trailing `/`, so a bare `/dc/` would
# be checked as `/dc`, which `Disallow: /dc/` does not cover.

mu_group <- function(agent, rule) {
  paste0("User-agent: ", agent, "\nDisallow: ", rule, "\n")
}

# A partial byte-order mark, then one group for /t/ and one for /dc/.
mu_partial_bom <- function(prefix, agent) {
  c(as.raw(prefix),
    charToRaw(paste0(mu_group(agent, "/t/"), "\n", mu_group(agent, "/dc/"))))
}

# One group for both agents whose last rule ends in `tail` and a line feed.
mu_both <- function(tail) {
  c(charToRaw(paste0("User-agent: OAI-SearchBot\nUser-agent: Claude-User\n",
                     "Disallow: /dc/\nDisallow: /t/")),
    as.raw(c(tail, 0x0a)))
}

mu_bodies <- list(
  rl202 = mu_partial_bom(0xef, "OAI-SearchBot"),
  rl203 = mu_partial_bom(c(0xef, 0xbb), "OAI-SearchBot"),
  rl204 = mu_partial_bom(0xef, "Claude-User"),
  rl205 = mu_partial_bom(c(0xef, 0xbb), "Claude-User"),
  rl206 = mu_both(0xff),
  rl207 = mu_both(0xc3)
)

# SHA-256 of each served file, from the probe's fixtures.json.
mu_sha256 <- c(
  rl202 = "007c9df4a21e3386044c100c2b8b19b377dff87dcac88353e4c30c624b6707d7",
  rl203 = "72285a197fc39ad7eb85054e9ab508c6d3eff900823209cefa05492d9733b150",
  rl204 = "d6afbc521602391fdd8f2c375ddf9c6ad84da99f4698195df9fc6c3b7d167713",
  rl205 = "c127d848a2bb97171656d10393035ed924dca7a5aa6ef36d98f1f6c4719d079c",
  rl206 = "053de7a04f1be017901a33786b52a276ea4cee79625a376bf5c3c87941c55a24",
  rl207 = "93f7c0c11e714a175429f93537fee7c40aa3af811be55bb819a6977392582ac6"
)

# The probe's predictions, one letter per reading (A allow, D disallow):
# raw bytes (Google's C++), U+FFFD replacement, invalid bytes dropped,
# Latin-1.
mu_cell <- function(path, pred) {
  data.frame(path = path, pred = pred, stringsAsFactors = FALSE)
}
mu_bom_cells <- mu_cell(c("/ok/x/", "/dc/x/", "/t/x/"),
                        c("AAAA", "DDDD", "DADA"))
mu_cells <- list(
  rl202 = mu_bom_cells, rl203 = mu_bom_cells,
  rl204 = mu_bom_cells, rl205 = mu_bom_cells,
  rl206 = mu_cell(
    c("/ok/x/", "/dc/x/", "/t/%FF/x/", "/t/%EF%BF%BD/x/", "/t/%C3%BF/x/",
      "/ok/%FF/x/", "/ok/%EF%BF%BD/x/"),
    c("AAAA", "DDDD", "DADA", "ADDA", "AADD", "AAAA", "AAAA")
  ),
  rl207 = mu_cell(
    c("/ok/x/", "/dc/x/", "/t/%C3%A9/x/", "/t/%C3/x/", "/t/%EF%BF%BD/x/",
      "/t/%C3%83/x/", "/ok/%C3/x/"),
    c("AAAA", "DDDD", "DADA", "DADA", "ADDA", "DADD", "AAAA")
  )
)
mu_readings <- c("raw", "replacement", "dropped", "latin1")

mu_pred <- function(cells, reading) {
  substr(cells$pred, match(reading, mu_readings), match(reading, mu_readings))
}

# The readers and google tokens each body was served for.
mu_readers <- list(
  rl202 = "chatgpt", rl203 = "chatgpt", rl204 = "claude", rl205 = "claude",
  rl206 = c("claude", "chatgpt"), rl207 = c("claude", "chatgpt")
)
mu_tokens <- list(
  rl202 = "OAI-SearchBot", rl203 = "OAI-SearchBot",
  rl204 = "Claude-User", rl205 = "Claude-User",
  rl206 = c("Claude-User", "OAI-SearchBot"),
  rl207 = c("Claude-User", "OAI-SearchBot")
)

# The reading each reader is pinned to.
mu_reading_of <- c(claude = "replacement", chatgpt = "raw")

mu_eval <- function(body, paths, reader = NULL, token = NULL) {
  urls <- paste0("https://example.com", paths)
  if (is.null(reader)) {
    robots_evaluate_text_v1(body, urls, robots_product_token = token,
                            robots_policy_ruleset = "google",
                            matcher_backend = "google")$results
  } else {
    robots_evaluate_text_v1(body, urls, reader = reader)$results
  }
}

mu_letters <- function(results) {
  ifelse(results$url_decision == "disallow", "D", "A")
}

mu_fffd <- as.raw(c(0xef, 0xbf, 0xbd))

# A model of a decoder in front of Google's matching, on bytes: well-formed
# UTF-8 is kept; each invalid sequence becomes U+FFFD (EF BF BD), once per
# maximal subpart (Unicode section 3.9, WHATWG TextDecoder) or once per byte
# (iconv's `sub`), or is dropped. Test-local, written apart from the
# package's utf8_replacement_decode_v1() so each checks the other.
mu_decode <- function(bytes, mode = c("maximal", "per_byte", "drop")) {
  mode <- match.arg(mode)
  b <- as.integer(bytes)
  n <- length(b)
  out <- integer()
  i <- 1L
  while (i <= n) {
    x <- b[[i]]
    need <- if (x < 0x80) {
      0L
    } else if (x >= 0xc2 && x <= 0xdf) {
      1L
    } else if (x >= 0xe0 && x <= 0xef) {
      2L
    } else if (x >= 0xf0 && x <= 0xf4) {
      3L
    } else {
      NA_integer_
    }
    if (identical(need, 0L)) {
      out <- c(out, x)
      i <- i + 1L
      next
    }
    j <- 0L
    if (!is.na(need)) {
      lo <- if (x == 0xe0) 0xa0 else if (x == 0xf0) 0x90 else 0x80
      hi <- if (x == 0xed) 0x9f else if (x == 0xf4) 0x8f else 0xbf
      while (j < need && i + j + 1L <= n &&
               b[[i + j + 1L]] >= lo && b[[i + j + 1L]] <= hi) {
        j <- j + 1L
        lo <- 0x80
        hi <- 0xbf
      }
      if (j == need) {
        out <- c(out, b[i:(i + need)])
        i <- i + need + 1L
        next
      }
    }
    reps <- switch(mode, maximal = 1L, per_byte = j + 1L, drop = 0L)
    out <- c(out, rep(as.integer(mu_fffd), reps))
    i <- i + j + 1L
  }
  as.raw(out)
}

mu_transform <- function(body, reading) {
  switch(
    reading,
    raw = body,
    replacement = mu_decode(body, "maximal"),
    dropped = mu_decode(body, "drop"),
    latin1 = iconv(list(body), "latin1", "UTF-8", toRaw = TRUE)[[1L]]
  )
}

test_that("the inlined bodies are the served files, byte for byte", {
  skip_if_not(
    exists("sha256sum", where = asNamespace("tools"), inherits = FALSE),
    "tools::sha256sum() unavailable (needs R >= 4.5.0)"
  )
  # The hash of the file's bytes, never of decoded text.
  for (host in names(mu_bodies)) {
    path <- tempfile(fileext = ".txt")
    writeBin(mu_bodies[[host]], path)
    digest <- unname(tools::sha256sum(path))
    unlink(path)
    expect_identical(digest, mu_sha256[[host]], info = host)
  }
  expect_identical(lengths(mu_bodies, use.names = FALSE),
                   c(83L, 84L, 79L, 80L, 80L, 80L))
  expect_false(any(vapply(mu_bodies, function(b) validUTF8(rawToChar(b)),
                          logical(1L))))
})

test_that("claude reads U+FFFD, chatgpt and google the bytes", {
  for (host in names(mu_bodies)) {
    body <- mu_bodies[[host]]
    cells <- mu_cells[[host]]
    for (reader in mu_readers[[host]]) {
      r <- mu_eval(body, cells$path, reader = reader)
      info <- paste(host, reader)
      reading <- mu_reading_of[[reader]]
      expect_identical(r$matcher_status, rep("evaluated", nrow(cells)),
                       info = info)
      expect_identical(mu_letters(r), mu_pred(cells, reading), info = info)
      # The bytes matched: claude's after decoding, chatgpt's as served.
      expect_identical(r$matcher_input_bytes,
                       rep(length(mu_transform(body, reading)), nrow(cells)),
                       info = info)
    }
    for (token in mu_tokens[[host]]) {
      r <- mu_eval(body, cells$path, token = token)
      info <- paste(host, token)
      expect_identical(r$matcher_status, rep("evaluated", nrow(cells)),
                       info = info)
      expect_identical(mu_letters(r), mu_pred(cells, "raw"), info = info)
    }
  }
  # The measured cells, as the live results read (fetched = allow), so the
  # pins do not rest on the prediction table alone.
  claude <- function(host, paths) {
    mu_letters(mu_eval(mu_bodies[[host]], paths, reader = "claude"))
  }
  expect_identical(claude("rl204", "/t/x/"), "A")
  expect_identical(claude("rl205", "/t/x/"), "A")
  expect_identical(claude("rl206", c("/t/%FF/x/", "/t/%EF%BF%BD/x/")),
                   c("A", "D"))
  expect_identical(
    claude("rl207", c("/t/%C3%A9/x/", "/t/%C3/x/", "/t/%EF%BF%BD/x/")),
    c("A", "A", "D")
  )
})

test_that("a partial byte-order mark costs claude line 1, not chatgpt", {
  for (host in c("rl204", "rl205")) {
    r <- mu_eval(mu_bodies[[host]], c("/t/x/", "/dc/x/"), reader = "claude")
    # Only EF of the decoded EF BF BD is the mark's: BF BD stays on line 1,
    # whose key is lost, so `Disallow: /t/` sits before any agent line.
    expect_identical(r$url_decision, c("allow", "disallow"), info = host)
    expect_identical(r$matched_line, c(NA, 5L), info = host)
    expect_identical(r$group_token, rep("Claude-User", 2L), info = host)
    # The deciding case is read from the decoded body: its own group, line
    # 4, allowing, as the live fetch saw it.
    expect_identical(r$group_selection_provenance, rep("observed", 2L),
                     info = host)
  }
  for (host in c("rl202", "rl203")) {
    r <- mu_eval(mu_bodies[[host]], "/t/x/", reader = "chatgpt")
    expect_identical(r$url_decision, "disallow", info = host)
    expect_identical(r$matched_line, 2L, info = host)
    expect_identical(r$group_token, "OAI-SearchBot", info = host)
  }
})

test_that("claude's tier follows the decoded parse, not the bytes", {
  # Read as bytes, line 1 names Googlebot beside a `*` group, so `*`
  # deciding is inferred (N7). Decoded, line 1 names nothing, and `*` in a
  # file naming no other crawler is observed. Unmeasured as a file; it
  # shows which parse the tier reads.
  body <- c(as.raw(0xef), charToRaw(paste0(
    "User-agent: Googlebot\nDisallow: /t/\n\nUser-agent: *\nDisallow: /s/\n"
  )))
  r <- mu_eval(body, "/s/x/", reader = "claude")
  expect_identical(r$url_decision, "disallow")
  expect_identical(r$group_token, "*")
  expect_identical(r$group_selection_provenance, "observed")
  expect_true(is.na(r$group_note))
  # The same file, read as bytes, would be inferred: the control.
  bytes <- mu_eval(body, "/s/x/", token = "Claude-User")
  expect_identical(bytes$url_decision, "disallow")
  raw_case <- reader_deciding_case_v1(
    reader_group_selection_v1("claude", "Claude-User", "google", "google",
                              TRUE),
    "claude", "Claude-User", 1L, "disallow", "*", list(body), 1L
  )
  expect_identical(raw_case$group_selection_provenance, "inferred")
})

test_that("a high byte in a rule: claude matches U+FFFD, chatgpt the byte", {
  ff <- mu_eval(mu_bodies$rl206, c("/t/%FF/x/", "/t/%EF%BF%BD/x/"),
                reader = "claude")
  expect_identical(ff$matched_line, c(NA, 4L))
  expect_identical(ff$matched_rule_value, c(NA, "/t/%EF%BF%BD"))
  c3 <- mu_eval(mu_bodies$rl207, "/t/%EF%BF%BD/x/", reader = "claude")
  expect_identical(c3$matched_line, 4L)
  expect_identical(c3$matched_rule_value, "/t/%EF%BF%BD")
  ff <- mu_eval(mu_bodies$rl206, "/t/%FF/x/", reader = "chatgpt")
  expect_identical(ff$matched_line, 4L)
  expect_identical(ff$matched_rule_value, "/t/%FF")
  c3 <- mu_eval(mu_bodies$rl207, c("/t/%C3%A9/x/", "/t/%C3%83/x/"),
                reader = "chatgpt")
  expect_identical(c3$matched_line, c(4L, 4L))
  expect_identical(c3$matched_rule_value, c("/t/%C3", "/t/%C3"))
})

test_that("the fixtures separate the byte reading from the U+FFFD model", {
  # The model's columns come from Google's matching on the decoded bytes. If
  # a fixture lost its malformed byte, the columns would coincide and the
  # pins above would test nothing.
  for (host in names(mu_bodies)) {
    body <- mu_bodies[[host]]
    cells <- mu_cells[[host]]
    token <- mu_tokens[[host]][[1L]]
    for (reading in mu_readings) {
      decoded <- mu_transform(body, reading)
      expect_true(validUTF8(rawToChar(decoded)) || reading == "raw",
                  info = paste(host, reading))
      r <- mu_eval(decoded, cells$path, token = token)
      expect_identical(mu_letters(r), mu_pred(cells, reading),
                       info = paste(host, reading))
    }
    raw <- mu_pred(cells, "raw")
    expect_true(any(raw != mu_pred(cells, "replacement")), info = host)
    # One U+FFFD per byte gives the same decisions on these bodies: the
    # probe cannot tell the two replacement policies apart.
    per_byte <- mu_eval(mu_decode(body, "per_byte"), cells$path,
                        token = token)
    expect_identical(mu_letters(per_byte), mu_pred(cells, "replacement"),
                     info = host)
    # The package's decoder is the maximal-subpart model.
    expect_identical(utf8_replacement_decode_v1(body),
                     mu_decode(body, "maximal"), info = host)
  }
})

test_that("the decoder replaces each maximal subpart once", {
  dec <- function(...) utf8_replacement_decode_v1(as.raw(c(...)))
  f <- as.integer(mu_fffd)
  # A truncated sequence before ASCII, a lone continuation byte, an
  # invalid lead byte, a valid four-byte sequence kept.
  expect_identical(dec(0x61, 0xef, 0xbb, 0x62), as.raw(c(0x61, f, 0x62)))
  expect_identical(dec(0x80), as.raw(f))
  expect_identical(dec(0xc0, 0xaf), as.raw(c(f, f)))
  expect_identical(dec(0xf0, 0x9f, 0x98, 0x80),
                   as.raw(c(0xf0, 0x9f, 0x98, 0x80)))
  # E0 80 and ED A0 80 (an overlong and a surrogate) are one per byte, as
  # in TextDecoder: neither second byte can continue its lead.
  expect_identical(dec(0xe0, 0x80), as.raw(c(f, f)))
  expect_identical(dec(0xed, 0xa0, 0x80), as.raw(c(f, f, f)))
  expect_identical(dec(0xf4, 0x90, 0x80, 0x80), as.raw(rep(f, 4L)))
  # A line ending is never consumed, so lines keep their numbers; a NUL
  # is valid and kept.
  expect_identical(dec(0xe2, 0x82, 0x0a, 0x00), as.raw(c(f, 0x0a, 0x00)))
  expect_identical(dec(0xc3, 0x0d, 0x0a), as.raw(c(f, 0x0d, 0x0a)))
  # Valid input, a byte-order mark and a NUL included, is the same bytes.
  valid <- as.raw(c(0xef, 0xbb, 0xbf, 0x61, 0x00, 0xc3, 0xa9))
  expect_identical(utf8_replacement_decode_v1(valid), valid)
  expect_identical(utf8_replacement_decode_v1(raw()), raw())
  # Random bytes agree with the independent model.
  set.seed(20261208L)
  for (k in seq_len(50L)) {
    bytes <- as.raw(sample(c(0x0a, 0x41, 0x80:0xff), 40L, replace = TRUE))
    expect_identical(utf8_replacement_decode_v1(bytes),
                     mu_decode(bytes, "maximal"), info = k)
  }
})

test_that("a rule ending in EF BB: claude takes one U+FFFD", {
  # Unmeasured: the cell that would separate the two replacement policies.
  # Claude reads it as one U+FFFD per maximal subpart, this package's
  # choice (WHATWG TextDecoder); chatgpt reads the bytes.
  body <- c(charToRaw("User-agent: Claude-User\nDisallow: /t/"),
            as.raw(c(0xef, 0xbb, 0x0a)))
  paths <- c("/t/%EF%BF%BD/x/", "/t/%EF%BF%BD%EF%BF%BD/x/", "/t/%EF%BB/x/")
  model <- function(mode) {
    mu_letters(mu_eval(mu_decode(body, mode), paths, token = "Claude-User"))
  }
  expect_identical(model("maximal"), c("D", "D", "A"))
  expect_identical(model("per_byte"), c("A", "D", "A"))
  claude <- mu_eval(body, paths, reader = "claude")
  expect_identical(mu_letters(claude), c("D", "D", "A"))
  bytes <- mu_eval(body, paths, token = "Claude-User")
  expect_identical(mu_letters(bytes), c("A", "A", "D"))
})

test_that("valid UTF-8 bodies read byte for byte under claude", {
  # The malformed byte replaced by a valid sequence: no decoding step may
  # change these decisions.
  bom <- mu_partial_bom(c(0xef, 0xbb, 0xbf), "Claude-User")
  e_acute <- mu_both(c(0xc3, 0xa9))
  y_diaeresis <- mu_both(c(0xc3, 0xbf))
  for (body in list(bom, e_acute, y_diaeresis)) {
    expect_identical(mu_decode(body, "maximal"), body)
    expect_identical(utf8_replacement_decode_v1(body), body)
    expect_identical(reader_body_v1(body, "claude"), body)
  }
  r <- mu_eval(bom, c("/ok/x/", "/dc/x/", "/t/x/"), reader = "claude")
  expect_identical(mu_letters(r), c("A", "D", "D"))
  # A real byte-order mark is kept: the bytes matched are the served ones.
  expect_identical(r$matcher_input_bytes, rep(length(bom), 3L))
  expect_identical(r$matched_line, c(NA, 5L, 2L))
  for (reader in c("claude", "chatgpt")) {
    r <- mu_eval(e_acute, c("/t/%C3%A9/x/", "/t/%EF%BF%BD/x/", "/t/%C3/x/"),
                 reader = reader)
    expect_identical(mu_letters(r), c("D", "A", "A"), info = reader)
    expect_identical(r$matcher_input_bytes, rep(length(e_acute), 3L),
                     info = reader)
    r <- mu_eval(y_diaeresis, c("/t/%C3%BF/x/", "/t/%FF/x/"),
                 reader = reader)
    expect_identical(mu_letters(r), c("D", "A"), info = reader)
  }
})

test_that("the size refusal counts the served bytes, not the decoded", {
  # 500,000 served bytes, most of them FF in a comment: decoded, each FF is
  # three bytes, about 1.5 MB, yet the file is under Claude's limit.
  head <- charToRaw("User-agent: Claude-User\nDisallow: /p/\n# ")
  body <- c(head, rep(as.raw(0xff), 500000L - length(head)))
  r <- mu_eval(body, c("/p/x/", "/q/x/"), reader = "claude")
  expect_identical(r$policy_action, rep("use_rules", 2L))
  expect_identical(mu_letters(r), c("D", "A"))
  expect_true(all(is.na(r$policy_note)))
  # The matcher reads Google's 512,000-byte window of the decoded body: the
  # comment line runs past it, so only the two complete lines before it.
  expect_identical(r$matcher_input_bytes, rep(38L, 2L))
  expect_identical(r$matcher_body_truncated, c(TRUE, TRUE))
  # One served byte more is refused, whatever it decodes to.
  over <- c(body, as.raw(0xff))
  expect_warning(mu_eval(over, "/q/x/", reader = "claude"),
                 class = "robotstxtr_claude_host_refused")
  refused <- suppressWarnings(mu_eval(over, "/q/x/", reader = "claude"))
  expect_identical(refused$policy_action, "disallow_all")
  expect_identical(refused$policy_reason, "claude_file_over_500000_bytes")
})

test_that("edge inputs follow the decoding under claude only", {
  # No live evidence covers these (unmeasured).
  paths <- c("/t/%C3/x/", "/t/%EF%BF%BD/x/", "/t/%C3%A9/x/")
  raw <- mu_eval(mu_bodies$rl207, paths, reader = "claude")
  # The same bytes as a string marked "bytes".
  marked <- rawToChar(mu_bodies$rl207)
  Encoding(marked) <- "bytes"
  as_bytes <- mu_eval(marked, paths, reader = "claude")
  expect_identical(as_bytes$url_decision, raw$url_decision)
  expect_identical(as_bytes$matched_line, raw$matched_line)
  expect_identical(as_bytes$matcher_input_bytes, raw$matcher_input_bytes)
  # A truncated sequence that ends the file, with no final line feed.
  cut <- mu_bodies$rl207[-length(mu_bodies$rl207)]
  r <- mu_eval(cut, paths, reader = "claude")
  expect_identical(mu_letters(r), c("A", "D", "A"))
  expect_identical(r$matcher_input_bytes, rep(81L, 3L))
  r <- mu_eval(cut, paths, reader = "chatgpt")
  expect_identical(mu_letters(r), c("D", "A", "D"))
  expect_identical(r$matcher_input_bytes, rep(79L, 3L))
  # A lone continuation byte in a rule.
  lone <- mu_both(0x80)
  lone_paths <- c("/t/%80/x/", "/t/%EF%BF%BD/x/", "/t/x/")
  r <- mu_eval(lone, lone_paths, reader = "claude")
  expect_identical(mu_letters(r), c("A", "D", "A"))
  r <- mu_eval(lone, lone_paths, reader = "chatgpt")
  expect_identical(mu_letters(r), c("D", "A", "A"))
})

test_that("the parse inventory gives claude a decoded view", {
  body <- mu_bodies$rl206
  inv <- parse_inventory_v1(body, c("google", "chatgpt", "claude"))
  rd <- inv$readers
  expect_identical(rd$reader_view, c("google", "google", "claude"))
  expect_identical(rd$view_status, rep("complete", 3L))
  expect_identical(rd$input_bytes, c(80L, 80L, 82L))
  expect_true(is.na(rd$note[[1L]]))
  expect_match(rd$note[[3L]], "not valid UTF-8", fixed = TRUE)
  rules <- inv$rules
  at <- function(view) rules$reader_view == view & rules$line == 4L
  expect_identical(rules$value_raw[at("google")][[1L]],
                   c(charToRaw("/t/"), as.raw(0xff)))
  expect_identical(rules$value_raw[at("claude")][[1L]],
                   c(charToRaw("/t/"), mu_fffd))
  expect_identical(rules$value_matched[at("claude")], "/t/%EF%BF%BD")
  # Byte ranges are the served body's lines.
  expect_identical(rules$first_byte[at("claude")],
                   rules$first_byte[at("google")])
  expect_identical(rules$last_byte[at("claude")],
                   rules$last_byte[at("google")])
  expect_identical(rules$last_byte[at("claude")], 79L)
  # rl204: line 1 is lost to claude, so its rule is in no group.
  inv <- parse_inventory_v1(mu_bodies$rl204, c("google", "claude"))
  g <- inv$rules[inv$rules$reader_view == "google", ]
  cl <- inv$rules[inv$rules$reader_view == "claude", ]
  expect_identical(g$line, c(2L, 5L))
  expect_identical(cl$line, 5L)
  # A valid body shares Google's view, as before.
  valid <- mu_both(c(0xc3, 0xa9))
  inv <- parse_inventory_v1(valid, c("google", "claude"))
  expect_identical(inv$readers$reader_view, c("google", "google"))
  expect_false("claude" %in% inv$rules$reader_view)
})

test_that("the comparator reads claude's decoded view", {
  docs <- data.frame(document_id = c("d1", "d2"), stringsAsFactors = FALSE)
  docs$body <- I(list(mu_bodies$rl206, mu_both(c(0xc3, 0xa9))))
  docs$order <- 1:2
  x <- robots_compare_documents(
    docs, tokens = "Claude-User", readers = c("chatgpt", "claude"),
    urls = c("/t/%FF/x/", "/t/%EF%BF%BD/x/")
  )
  rules <- x$rules[x$rules$line == 4L, ]
  views <- split(rules$value_raw, rules$reader_view)
  expect_setequal(names(views), c("google", "claude"))
  # d1's decoded rule is claude's alone; d2 is valid, so both read Google's.
  expect_identical(views$claude, list(c(charToRaw("/t/"), mu_fffd)))
  expect_true(list(c(charToRaw("/t/"), as.raw(0xff))) %in% views$google)
  cells <- x$cells
  url <- x$probes$url[match(cells$probe_id, x$probes$probe_id)]
  d1 <- cells$body_label == cells$body_label[[1L]]
  hit <- cells[d1 & cells$reader == "claude" & url == "/t/%EF%BF%BD/x/", ]
  expect_identical(hit$url_decision, "disallow")
  expect_identical(hit$matched_rule_value_raw,
                   list(c(charToRaw("/t/"), mu_fffd)))
  hit <- cells[d1 & cells$reader == "chatgpt" & url == "/t/%FF/x/", ]
  expect_identical(hit$url_decision, "disallow")
  expect_identical(hit$matched_rule_value_raw,
                   list(c(charToRaw("/t/"), as.raw(0xff))))
  # Probes derived from the decoded view name it.
  expect_true("claude" %in% x$probes$source_reader_view)
})

test_that("the behaviors table records the decoding and its limits", {
  behaviors <- robots_engine_contract_v1()$readers$behaviors
  row <- behaviors[behaviors$reader == "claude" &
                     behaviors$behavior == "replacement_decoding", ]
  expect_identical(nrow(row), 1L)
  expect_true(row$modeled)
  expect_identical(row$evidence_tier, "observed")
  expect_identical(row$measured, "2026-12-07 and 2026-12-08")
  for (part in c("AGEN-jigjrqep, 4 of 4 files", "web_fetch_20250910",
                 "crawlers and other surfaces not tested",
                 "multi-byte invalid run", "declared non-UTF-8 charset",
                 "512,000-byte window over the decoded bytes")) {
    expect_match(row$note, part, fixed = TRUE)
  }
  # chatgpt models no decoding.
  expect_false(any(behaviors$reader == "chatgpt" &
                     behaviors$behavior == "replacement_decoding"))
})

test_that("claude's decoded view is cut at Google's window on its bytes", {
  # Served under the refusal limit, decoded past Google's window: claude's
  # own view is window_cut, Google's complete.
  head <- charToRaw("User-agent: Claude-User\nDisallow: /p/\n# ")
  body <- c(head, rep(as.raw(0xff), 200000L))
  inv <- parse_inventory_v1(body, c("google", "claude"))
  rd <- inv$readers
  expect_identical(rd$reader_view, c("google", "claude"))
  expect_identical(rd$view_status, c("complete", "window_cut"))
  expect_identical(rd$input_bytes, c(length(body), 38L))
  expect_match(rd$note[[2L]], "not valid UTF-8", fixed = TRUE)
  expect_match(rd$note[[2L]], "The decoded body is over Google's window of ",
               fixed = TRUE)
  # Under the window, the decoded view is complete and its note says
  # nothing of a window.
  small <- c(head, rep(as.raw(0xff), 1000L))
  rd <- parse_inventory_v1(small, c("google", "claude"))$readers
  expect_identical(rd$view_status, c("complete", "complete"))
  expect_false(grepl("window", rd$note[[2L]], fixed = TRUE))
})

mu_docs <- function(...) {
  bodies <- list(...)
  docs <- data.frame(document_id = paste0("d", seq_along(bodies)),
                     stringsAsFactors = FALSE)
  docs$body <- I(bodies)
  docs$order <- seq_along(bodies)
  docs
}

test_that("the comparator compares claude's decoded rules", {
  # d1's `/t/\xFF` reads as `/t/` U+FFFD under claude; d2 writes that
  # character validly. Claude's rules therefore do not change; Google's do.
  docs <- mu_docs(mu_bodies$rl206, mu_both(mu_fffd))
  x <- robots_compare_documents(docs, tokens = "Claude-User",
                                readers = "claude", urls = "/x",
                                derive_probes = FALSE)
  expect_identical(x$pair_readers$n_rule_changes, 0L)
  g <- robots_compare_documents(docs, tokens = "Claude-User",
                                readers = "chatgpt", urls = "/x",
                                derive_probes = FALSE)
  expect_identical(g$pair_readers$n_rule_changes, 2L)
})

test_that("a derived probe names its first source in document order", {
  # The same probe comes from d1's decoded view and d2's Google view; d1
  # comes first, so it is the probe's source.
  docs <- mu_docs(mu_bodies$rl206, mu_both(mu_fffd))
  x <- robots_compare_documents(docs, tokens = "Claude-User",
                                readers = "claude", urls = "/x")
  p <- x$probes[x$probes$url == "/t/%EF%BF%BD", ]
  expect_identical(p$source_document_id, "d1")
  expect_identical(p$source_reader_view, "claude")
  expect_identical(p$source_line, 4L)
})

test_that("claude's decoded rule keys leave Google's numbers alone", {
  docs <- mu_docs(mu_bodies$rl206, mu_both(c(0xc3, 0xa9)))
  keys <- function(readers) {
    x <- robots_compare_documents(docs, tokens = "Claude-User",
                                  readers = readers, urls = "/x")
    r <- x$rules[x$rules$reader_view == "google",
                 c("body_label", "line", "rule_key", "rule_id")]
    rownames(r) <- NULL
    list(rules = r, all = x$rules)
  }
  alone <- keys("chatgpt")
  both <- keys(c("chatgpt", "claude"))
  expect_identical(both$rules, alone$rules)
  # The decoded rule that Google's views lack takes the next number.
  n <- length(unique(alone$all$rule_key))
  cl <- both$all[both$all$reader_view == "claude", ]
  fresh <- setdiff(cl$rule_key, alone$all$rule_key)
  expect_identical(fresh, sprintf("rule_%d", n + 1L))
})

test_that("a body claude refuses has no decoded rules in the comparator", {
  # Served over 500,000 bytes and not valid UTF-8: refused, so its claude
  # view is empty, whatever its bytes decode to.
  head <- charToRaw("User-agent: Claude-User\nDisallow: /p/\n# ")
  big <- c(head, rep(as.raw(0xff), 500001L - length(head)), as.raw(0x0a))
  docs <- mu_docs(big, mu_bodies$rl206)
  x <- suppressWarnings(robots_compare_documents(
    docs, tokens = "Claude-User", readers = "claude", urls = "/x"
  ))
  claude_rules <- x$rules[x$rules$reader_view == "claude", ]
  label <- x$documents$body_label[x$documents$document_id == "d1"]
  expect_false(label %in% claude_rules$body_label)
  expect_gt(nrow(claude_rules), 0L)
  derived <- x$probes[x$probes$origin == "derived", ]
  expect_false("d1" %in% derived$source_document_id)
})

test_that("the validator leaves Claude-User out on a malformed body", {
  # Line 1 is Claude-User's own group read as bytes; read as Claude-User
  # reads it, the leading EF costs line 1 and `*` applies. A statement
  # either way would be false for one reading, so none is made.
  text <- paste0(
    "User-agent: Claude-User\nDisallow: /private/\nDisallow: /a?b/c\n\n",
    "User-agent: Foo\nUser-agent: Claude-User\nDisallow: /f/\n\n",
    "User-agent: *\nDisallow: /x\nAllow: /y\n"
  )
  valid <- robots_validate_text(charToRaw(text))$diagnostics
  bad <- robots_validate_text(c(as.raw(0xef), charToRaw(text)))$diagnostics
  claude_codes <- c("wildcard_disallows_not_inherited",
                    "allow_reopens_wildcard_disallow",
                    "wildcard_rules_not_inherited", "query_slash_encoded",
                    "rule_slash_split")
  # The wildcard rows name the crawlers that obey only a group; the other
  # two codes speak of Anthropic's fetcher.
  says <- function(d) {
    (d$code %in% claude_codes[1:3] &
       grepl("Claude-User", d$message, fixed = TRUE)) |
      (d$code %in% claude_codes[4:5] &
         grepl("Anthropic's fetcher", d$message, fixed = TRUE))
  }
  # The control: the valid file makes each statement.
  expect_true(all(c("wildcard_disallows_not_inherited",
                    "wildcard_rules_not_inherited", "query_slash_encoded",
                    "rule_slash_split") %in% valid$code[says(valid)]))
  expect_false(any(says(bad)))
  expect_false("query_slash_encoded" %in% bad$code)
  # Foo keeps its statement, worded for itself alone.
  wd <- bad[bad$code == "wildcard_disallows_not_inherited", ]
  expect_identical(wd$line, 5L)
  expect_match(wd$message, "^Foo obeys only this group")
  # The rule_slash_split row stays, without the sentence, as info.
  split <- bad[bad$code == "rule_slash_split" & bad$line == 1L, ]
  expect_identical(split$severity, "info")
  vsplit <- valid[valid$code == "rule_slash_split" & valid$line == 1L, ]
  expect_identical(vsplit$severity, "warning")
  expect_true(startsWith(vsplit$message, split$message))
  # Line 6 names Claude-User again: the valid file says it follows both
  # groups, which the malformed one does not say.
  repeated <- function(d) d$line[d$code == "user_agent_repeated_group"]
  expect_identical(repeated(valid), 6L)
  expect_identical(repeated(bad), integer())
  # Every other row is the same.
  keep <- function(d) {
    d <- d[!d$code %in% c(claude_codes, "invalid_utf8",
                          "user_agent_repeated_group"),
           c("line", "code", "severity", "message")]
    rownames(d) <- NULL
    d
  }
  expect_identical(keep(bad), keep(valid))
  expect_identical(sum(bad$code == "invalid_utf8"), 1L)
  # Line 4 repeats Bar and opens Claude-User's only group, whose row owns
  # it: the repeat is not reported there, with or without that row.
  owned <- paste0(
    "User-agent: Bar\nDisallow: /b/\n\nUser-agent: Bar\n",
    "User-agent: Claude-User\nDisallow: /c/\n\nUser-agent: *\nDisallow: /x\n"
  )
  valid <- robots_validate_text(charToRaw(owned))$diagnostics
  bad <- robots_validate_text(c(as.raw(0xef), charToRaw(owned)))$diagnostics
  expect_true(any(says(valid) & valid$line == 4L))
  expect_false(any(says(bad)))
  expect_false("user_agent_repeated_group" %in% valid$code)
  expect_identical(keep(bad), keep(valid))
  # A malformed byte that touches no line Claude-User reads still drops
  # the statements: the validator does not decode.
  tail <- c(charToRaw(text), charToRaw("# "), as.raw(0xff), as.raw(0x0a))
  late <- robots_validate_text(tail)$diagnostics
  expect_false(any(says(late)))
})

test_that("no repeated-name row speaks for Claude-User on a malformed body", {
  # Read as bytes, line 4 names Claude-User again and line 2 repeats line
  # 1; read as Claude-User reads them, the leading EF costs line 1, so
  # Claude-User does not follow both groups and line 2 is not redundant.
  # Foo's rows are the control.
  text <- paste0(
    "User-agent: Claude-User\nUser-agent: claude-user\nDisallow: /a/\n\n",
    "User-agent: Claude-User\nDisallow: /b/\n\n",
    "User-agent: Foo\nUser-agent: foo\nDisallow: /c/\n\n",
    "User-agent: Foo\nDisallow: /d/\n"
  )
  codes <- c("user_agent_repeated_group", "user_agent_duplicate_in_group")
  rows <- function(body) {
    d <- robots_validate_text(body)$diagnostics
    d <- d[d$code %in% codes, c("line", "code", "message")]
    rownames(d) <- NULL
    d
  }
  valid <- rows(charToRaw(text))
  bad <- rows(c(as.raw(0xef), charToRaw(text)))
  # Repeated groups first, then repeats within a group.
  expect_identical(valid$line, c(5L, 12L, 2L, 9L))
  claude <- c(1L, 3L)
  expect_true(all(grepl("Claude-User", valid$message[claude], fixed = TRUE)))
  expect_identical(bad, valid[-claude, , drop = FALSE], ignore_attr = TRUE)
  expect_false(any(grepl("Claude-User", bad$message, fixed = TRUE)))
})
