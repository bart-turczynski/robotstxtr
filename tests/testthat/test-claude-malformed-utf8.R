# Malformed UTF-8 in a robots.txt body: byte-exact regressions of today's
# byte-preserving reading, under the `claude` and `chatgpt` readers and the
# google backend.
#
# The six bodies are the ones agent-view served in its malformed-bytes probe
# of 2026-12-07 (day one), inlined byte for byte; each is checked against
# the SHA-256 of the served file. Google's C++ parser (RFC 9309 matching,
# robots.cc) reads them as bytes: it skips any leading prefix of a byte-order
# mark (EF, EF BB) and matches a high byte in a rule as its %XX escape. That
# is the "raw bytes" column of the probe's predictions, and what robotstxtr
# returns today for every reader. Day one saw Claude-User behave as if each
# invalid sequence became U+FFFD before matching; one day is not a
# replication, so these tests pin today's output and nothing changes here.
# A later, separately approved decoding step for `claude` is meant to flip
# the `claude` pins deliberately and keep the `chatgpt` and google ones.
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

# A model of a decoder in front of Google's matching, on bytes: well-formed
# UTF-8 is kept; each invalid sequence becomes U+FFFD (EF BF BD), once per
# maximal subpart (Unicode section 3.9, WHATWG TextDecoder) or once per byte
# (iconv's `sub`), or is dropped. Test-local: the package has no such step.
mu_decode <- function(bytes, mode = c("maximal", "per_byte", "drop")) {
  mode <- match.arg(mode)
  b <- as.integer(bytes)
  n <- length(b)
  fffd <- c(0xef, 0xbf, 0xbd)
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
    out <- c(out, rep(fffd, reps))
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

test_that("each reader matches the malformed bytes as Google's C++ does", {
  for (host in names(mu_bodies)) {
    body <- mu_bodies[[host]]
    cells <- mu_cells[[host]]
    want <- mu_pred(cells, "raw")
    for (reader in mu_readers[[host]]) {
      r <- mu_eval(body, cells$path, reader = reader)
      info <- paste(host, reader)
      expect_identical(r$matcher_status, rep("evaluated", nrow(cells)),
                       info = info)
      expect_identical(mu_letters(r), want, info = info)
      expect_identical(r$matcher_input_bytes,
                       rep(length(body), nrow(cells)), info = info)
    }
    for (token in mu_tokens[[host]]) {
      r <- mu_eval(body, cells$path, token = token)
      info <- paste(host, token)
      expect_identical(r$matcher_status, rep("evaluated", nrow(cells)),
                       info = info)
      expect_identical(mu_letters(r), want, info = info)
    }
  }
})

test_that("a partial byte-order mark is skipped, keeping line 1's group", {
  for (host in c("rl204", "rl205")) {
    r <- mu_eval(mu_bodies[[host]], "/t/x/", reader = "claude")
    expect_identical(r$url_decision, "disallow", info = host)
    expect_identical(r$matched_line, 2L, info = host)
    expect_identical(r$matched_rule_value, "/t/", info = host)
    expect_identical(r$group_token, "Claude-User", info = host)
    expect_identical(r$group_selection_provenance, "observed", info = host)
  }
  for (host in c("rl202", "rl203")) {
    r <- mu_eval(mu_bodies[[host]], "/t/x/", reader = "chatgpt")
    expect_identical(r$url_decision, "disallow", info = host)
    expect_identical(r$matched_line, 2L, info = host)
    expect_identical(r$group_token, "OAI-SearchBot", info = host)
  }
})

test_that("a high byte in a rule is matched and reported as its escape", {
  ff <- mu_eval(mu_bodies$rl206, "/t/%FF/x/", reader = "claude")
  expect_identical(ff$matched_line, 4L)
  expect_identical(ff$matched_rule_value, "/t/%FF")
  c3 <- mu_eval(mu_bodies$rl207, c("/t/%C3%A9/x/", "/t/%C3%83/x/"),
                reader = "claude")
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
    # One U+FFFD per byte gives the same decisions on these bodies: day one
    # cannot tell the two replacement policies apart.
    per_byte <- mu_eval(mu_decode(body, "per_byte"), cells$path,
                        token = token)
    expect_identical(mu_letters(per_byte), mu_pred(cells, "replacement"),
                     info = host)
  }
})

test_that("a rule ending in EF BB would separate the replacement policies", {
  # Unmeasured: a candidate cell for a later probe, not live evidence.
  body <- c(charToRaw("User-agent: Claude-User\nDisallow: /t/"),
            as.raw(c(0xef, 0xbb, 0x0a)))
  paths <- c("/t/%EF%BF%BD/x/", "/t/%EF%BF%BD%EF%BF%BD/x/", "/t/%EF%BB/x/")
  model <- function(mode) {
    mu_letters(mu_eval(mu_decode(body, mode), paths, token = "Claude-User"))
  }
  expect_identical(model("maximal"), c("D", "D", "A"))
  expect_identical(model("per_byte"), c("A", "D", "A"))
  today <- mu_eval(body, paths, reader = "claude")
  expect_identical(mu_letters(today), c("A", "A", "D"))
})

test_that("valid UTF-8 controls read the same under every model", {
  # The malformed byte replaced by a valid sequence: no decoding step may
  # change these decisions.
  bom <- mu_partial_bom(c(0xef, 0xbb, 0xbf), "Claude-User")
  e_acute <- mu_both(c(0xc3, 0xa9))
  y_diaeresis <- mu_both(c(0xc3, 0xbf))
  for (body in list(bom, e_acute, y_diaeresis)) {
    expect_identical(mu_decode(body, "maximal"), body)
    expect_identical(mu_decode(body, "per_byte"), body)
  }
  expect_identical(
    mu_letters(mu_eval(bom, c("/ok/x/", "/dc/x/", "/t/x/"),
                       reader = "claude")),
    c("A", "D", "D")
  )
  for (reader in c("claude", "chatgpt")) {
    r <- mu_eval(e_acute, c("/t/%C3%A9/x/", "/t/%EF%BF%BD/x/", "/t/%C3/x/"),
                 reader = reader)
    expect_identical(mu_letters(r), c("D", "A", "A"), info = reader)
    r <- mu_eval(y_diaeresis, c("/t/%C3%BF/x/", "/t/%FF/x/"),
                 reader = reader)
    expect_identical(mu_letters(r), c("D", "A"), info = reader)
  }
})

test_that("unmeasured malformed inputs keep their bytes today", {
  # No live evidence covers these; they pin today's output only.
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
  expect_identical(mu_letters(r), c("D", "A", "D"))
  expect_identical(r$matcher_input_bytes, rep(79L, 3L))
  # A lone continuation byte in a rule.
  lone <- mu_both(0x80)
  r <- mu_eval(lone, c("/t/%80/x/", "/t/%EF%BF%BD/x/", "/t/x/"),
               reader = "claude")
  expect_identical(mu_letters(r), c("D", "A", "A"))
})
