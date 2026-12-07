# Size and status audit (ROBO-etlkvljs). A robots.txt cut at max_bytes, one
# over a size limit, and one answered by a non-200 status, under every
# ruleset and every matcher backend, checked against the documented
# contract: design/engine-profiles.md sections 2, 3, 4 and 7, and
# design/engine-contract-v1.md ("A robots.txt over `max_bytes`"). Every
# fixture is synthesized here; responses are scripted at the ssrfr boundary
# (helper-fake-ssrfr.R). The assertions pin current behavior.

ss_window <- 512000L
ss_rulesets <- c("rfc9309", "google", "yandex", "bing", "assumed_rfc9309")
ss_backends <- c("google", "yandex", "bing", "rfc9309")
ss_tokens <- c(
  google = "bot", yandex = "Yandex", bing = "bingbot", rfc9309 = "bot"
)
ss_grid <- expand.grid(
  ruleset = ss_rulesets, backend = ss_backends, stringsAsFactors = FALSE
)
ss_google <- ss_grid[ss_grid$ruleset == "google" &
                       ss_grid$backend == "google", ]
# The pairs a cut of `stored` bytes resolves (ceiling_cut_readable_v1()). Past
# 512,000, that is the yandex ruleset under every backend, and google with the
# google backend. Every other pair stays incomplete at any size, so the sizes
# past 512,000 run the readable pairs alone.
ss_readable_pairs <- function(stored, grid = ss_grid) {
  evidence <- list(body_truncated = TRUE, stored_bytes = stored)
  readable <- mapply(function(ruleset, backend) {
    ceiling_cut_readable_v1(evidence, ruleset, backend)
  }, grid$ruleset, grid$backend)
  grid[unname(readable), ]
}
# A supplied body is use_rules under every ruleset, so only the backend
# reads its size: one ruleset per backend.
ss_diagonal <- ss_grid[ss_grid$ruleset == ss_grid$backend, ]

# --- Fixtures -----------------------------------------------------------------

# `n` bytes of short comment lines, so no backend meets a line-length limit.
ss_pad <- function(n) {
  stopifnot(n >= 2L)
  line <- function(size) c(rep(charToRaw("#"), size - 1L), charToRaw("\n"))
  full <- n %/% 64L
  rest <- n %% 64L
  if (rest == 1L) {
    return(c(rep(line(64L), full - 1L), line(65L)))
  }
  c(rep(line(64L), full), if (rest > 0L) line(rest))
}

# "User-agent: *", comment lines up to byte `at`, then `tail` from byte
# `at + 1`, then comment lines cut to exactly `size` bytes.
ss_body <- function(tail, at, size = 600000L) {
  head <- c(charToRaw("User-agent: *\n"), ss_pad(at - 14L))
  stopifnot(length(head) == at)
  body <- c(head, tail)
  if (length(body) < size) {
    body <- c(body, ss_pad(size - length(body) + 64L))
  }
  body[seq_len(size)]
}

# Four rule lines and where each is split: `keep` is the number of the
# line's bytes left before the split.
# - rule: "Disallow: /" is all that is left of a longer rule.
# - escape: the split falls between "%" and "2F".
# - utf8: the split falls between the two bytes of "é" (C3 A9).
# - utf8_comment: the same split, in a comment after the rule `/private`.
# `probes` are paths and the decision each gets from the google backend when
# the line is read whole; `raw_probes`, where set, are the paths and
# decisions the yandex and bing backends give the whole line. The utf8 line
# is probed there with the raw "é" path, which neither now matches: Bing
# holds a rule with U+00E9 inert and Yandex never matches a raw non-ASCII
# rule (ROBO-spssfbdo). So utf8_comment splits the "é" of a comment after an
# ASCII rule, which every backend matches: on yandex and bing it shows that
# the line split inside a UTF-8 character is read whole.
ss_tails <- list(
  rule = list(
    bytes = charToRaw("Disallow: /private-drafts/\n"), keep = 11L,
    probes = c("/private-drafts/x" = "disallow", "/public" = "allow")
  ),
  escape = list(
    bytes = charToRaw("Disallow: /a%2Fb\n"), keep = 13L,
    probes = c("/a%2Fb" = "disallow", "/a" = "allow")
  ),
  utf8 = list(
    bytes = c(charToRaw("Disallow: /caf"), as.raw(c(0xc3, 0xa9)),
              charToRaw("\n")),
    keep = 15L,
    probes = c("/caf%C3%A9" = "disallow", "/cafe" = "allow"),
    raw_probes = stats::setNames(
      c("allow", "allow"), c("/caf\u00e9", "/cafe")
    )
  ),
  utf8_comment = list(
    bytes = c(charToRaw("Disallow: /private # caf"), as.raw(c(0xc3, 0xa9)),
              charToRaw("\n")),
    keep = 25L,
    probes = c("/private" = "disallow", "/public" = "allow")
  )
)

# The probes a backend is asked: `raw_probes` for yandex and bing when the
# tail has them, `probes` otherwise.
ss_probes <- function(tail, backend) {
  if (backend %in% c("yandex", "bing") && !is.null(tail$raw_probes)) {
    return(tail$raw_probes)
  }
  tail$probes
}

# A body whose `tail` line is split at byte `split` (`keep` bytes before it).
ss_split_body <- function(tail, split = ss_window, size = 600000L) {
  ss_body(tail$bytes, split - tail$keep, size)
}

ss_urls <- function(paths) paste0("http://example.com", paths)

ss_serve <- function(body, status = 200L, env = parent.frame()) {
  local_fake_ssrfr(
    function(req) fake_response(status, url = req$url, body = body),
    env = env
  )
}

# Every ruleset x backend pair, once per path.
ss_eval_url <- function(paths, max_bytes, grid = ss_grid) {
  rows <- grid[rep(seq_len(nrow(grid)), each = length(paths)), ]
  robots_evaluate_url_v1(
    ss_urls(rep(paths, nrow(grid))), unname(ss_tokens[rows$backend]),
    rows$ruleset, rows$backend, max_bytes = max_bytes
  )
}

# Supplied text marked as UTF-8: under LC_ALL=C an unmarked string with the
# bytes of "é" is native-encoded and gets re-encoded on its way in.
ss_text <- function(body) {
  text <- rawToChar(body)
  Encoding(text) <- "UTF-8"
  text
}

ss_eval_text <- function(body, paths, grid = ss_grid) {
  rows <- grid[rep(seq_len(nrow(grid)), each = length(paths)), ]
  robots_evaluate_text_v1(
    ss_text(body), ss_urls(rep(paths, nrow(grid))),
    unname(ss_tokens[rows$backend]), rows$ruleset, rows$backend
  )
}

# The expected rows as one data frame: `want(i)` gives row i's expected
# columns as a named list. Every row must carry the names of row 1 and one
# value per column, so a NULL or short field stops here instead of recycling
# onto other rows. Each column takes its type from row 1, since the callers
# mix logical, integer and character columns.
ss_want_rows <- function(r, want) {
  rows <- lapply(seq_len(nrow(r)), want)
  cols <- names(rows[[1L]])
  for (i in seq_along(rows)) {
    if (!identical(names(rows[[i]]), cols)) {
      stop("row ", i, " names differ from row 1", call. = FALSE)
    }
    for (col in cols) {
      if (length(rows[[i]][[col]]) != 1L) {
        stop("row ", i, ", column ", col, " is not one value", call. = FALSE)
      }
    }
  }
  data.frame(
    lapply(stats::setNames(nm = cols), function(col) {
      vapply(rows, `[[`, rows[[1L]][[col]], col)
    }),
    stringsAsFactors = FALSE
  )
}

# One expectation for a whole result: the columns of `want` (a data frame
# with one row per result row, rows named by ruleset, backend and URL); a
# failure's diff gives the row of `r`. One expectation per row and column
# cost more than the evaluations they check.
ss_expect_rows <- function(r, want, label) {
  key <- paste(r$robots_policy_ruleset, r$matcher_backend, r$url)
  got <- r[names(want)]
  rownames(got) <- key
  rownames(want) <- key
  expect_identical(got, want, label = label)
}

# --- What the documents say a cut 2xx resolves to ----------------------------

# design/engine-profiles.md section 7: yandex reads a ceiling cut of at
# least 512,000 stored bytes as a file over its 512,000-byte line
# (allow_all, whatever the backend); google with the google backend, and
# rfc9309 with the rfc9309 backend since ROBO-tcgppljp, read it as its
# uncut form and match the window; everything else, and both below 512,000,
# stays incomplete. The body is the rule tail split at byte 512,000, so the
# window holds no complete rule and both allow every probe by default.
ss_cut_expected <- function(ruleset, backend, stored, status) {
  incomplete <- list(
    evidence_status = "incomplete",
    policy_status = "not_evaluated", policy_action = NA_character_,
    policy_reason = "incomplete_evidence", matcher_status = "not_evaluated",
    reason = "incomplete_evidence", url_decision = NA_character_
  )
  if (stored < ss_window) {
    return(incomplete)
  }
  if (identical(ruleset, "yandex")) {
    return(list(
      evidence_status = "incomplete",
      policy_status = "evaluated", policy_action = "allow_all",
      policy_reason = if (status == 200L) {
        "yandex_file_over_512000_bytes"
      } else {
        "non_200_allow_all"
      },
      matcher_status = "not_needed", reason = "policy_allow_all",
      url_decision = "allow"
    ))
  }
  rfc <- identical(ruleset, "rfc9309") && identical(backend, "rfc9309")
  if (rfc && status != 200L) {
    # The rfc9309 ruleset's cell for a 2xx other than 200, read on the
    # uncut form: a documentation gap, unmatched.
    return(list(
      evidence_status = "incomplete",
      policy_status = "documentation_gap", policy_action = NA_character_,
      policy_reason = "policy_documentation_gap",
      matcher_status = "not_evaluated", reason = "policy_documentation_gap",
      url_decision = NA_character_
    ))
  }
  if ((identical(ruleset, "google") && identical(backend, "google")) || rfc) {
    return(list(
      evidence_status = "incomplete",
      policy_status = "evaluated", policy_action = "use_rules",
      policy_reason = if (status == 200L) {
        "http_200_use_rules"
      } else {
        "http_2xx_use_rules"
      },
      matcher_status = "evaluated", reason = "default_allow",
      url_decision = "allow"
    ))
  }
  incomplete
}

ss_expect_cut_rows <- function(x, stored, status) {
  e <- x$evidence
  expect_identical(e$evidence_status, "incomplete")
  expect_true(e$body_truncated)
  expect_identical(e$termination_reason, "ceiling")
  expect_identical(e$stored_bytes, as.integer(stored))
  r <- x$results
  want <- ss_want_rows(r, function(i) {
    ss_cut_expected(
      r$robots_policy_ruleset[[i]], r$matcher_backend[[i]], stored, status
    )
  })
  label <- paste("cut", stored, status)
  ss_expect_rows(r, want, label)
  matched <- want$matcher_status == "evaluated"
  expect_identical(r$matcher_body_truncated[matched], rep(TRUE, sum(matched)),
                   label = label)
}

# --- A fetched 2xx cut at max_bytes, every ruleset x backend ------------------

test_that("ROBO-etlkvljs: a cut 200 or 203 at each size, ruleset x backend", {
  # Every pair at 511,999 and 512,000, where the readable pairs turn; past
  # 512,000 the pairs ceiling_cut_readable_v1() resolves at that size.
  body <- ss_split_body(ss_tails$rule)
  sizes <- list(
    list(511999L, ss_grid), list(512000L, ss_grid),
    list(512001L, ss_readable_pairs(512001L)),
    list(524288L, ss_readable_pairs(524288L))
  )
  for (status in c(200L, 203L)) {
    for (size in sizes) {
      ss_serve(body, status)
      x <- ss_eval_url(names(ss_tails$rule$probes), size[[1L]], size[[2L]])
      ss_expect_cut_rows(x, size[[1L]], status)
    }
  }
})

test_that("ROBO-etlkvljs: the pairs read past 512,000 are named", {
  # engine-profiles.md section 7: the yandex ruleset under every backend,
  # google with the google backend, and rfc9309 with the rfc9309 backend
  # (ROBO-tcgppljp). A pair that starts to resolve here shows up as a new
  # row of ss_readable_pairs(), and this fails by name.
  named <- ss_grid[ss_grid$ruleset == "yandex" |
                     (ss_grid$ruleset == "google" &
                        ss_grid$backend == "google") |
                     (ss_grid$ruleset == "rfc9309" &
                        ss_grid$backend == "rfc9309"), ]
  for (size in c(512001L, 524288L)) {
    expect_identical(ss_readable_pairs(size), named, label = paste(size))
  }
})

test_that("ROBO-etlkvljs: a line split at 512,000 is never read in part", {
  # google with the google backend matches the complete lines of the first
  # 512,000 bytes; the split line, whether through a rule, a percent-escape
  # or a UTF-8 character, is dropped, so each probe is allowed.
  for (name in names(ss_tails)) {
    tail <- ss_tails[[name]]
    paths <- names(tail$probes)
    body <- ss_split_body(tail)
    for (max_bytes in c(512000L, 512001L, 524288L)) {
      ss_serve(body)
      r <- ss_eval_url(paths, max_bytes, ss_google)$results
      label <- paste(name, max_bytes)
      expect_identical(r$policy_reason, rep("http_200_use_rules", 2L),
                       label = label)
      expect_identical(r$url_decision, rep("allow", 2L), label = label)
      expect_identical(r$reason, rep("default_allow", 2L), label = label)
      expect_identical(
        r$matcher_input_bytes, rep(ss_window - tail$keep, 2L), label = label
      )
      expect_identical(r$matcher_body_truncated, rep(TRUE, 2L),
                       label = label)
    }
  }
})

test_that("ROBO-etlkvljs: the same lines inside the window are read", {
  # The positive control: each probe's decision when its line is whole.
  for (name in names(ss_tails)) {
    tail <- ss_tails[[name]]
    ss_serve(ss_split_body(tail, split = ss_window - 1000L))
    r <- ss_eval_url(names(tail$probes), 524288L, ss_google)$results
    expect_identical(r$url_decision, unname(tail$probes), label = name)
    expect_identical(r$matcher_body_truncated, rep(TRUE, 2L), label = name)
  }
})

test_that("ROBO-etlkvljs: a 3xx over max_bytes stays incomplete", {
  local_fake_ssrfr(function(req) {
    fake_response(
      302L, headers = list(Location = "http://example.com/moved"),
      body = ss_split_body(ss_tails$rule)
    )
  })
  x <- ss_eval_url("/x", 524288L)
  expect_identical(x$evidence$legacy_fetch_outcome, "body_too_large")
  expect_identical(x$evidence$evidence_status, "incomplete")
  expect_false(x$evidence$body_truncated)
  r <- x$results
  expect_identical(r$policy_reason, rep("incomplete_evidence", nrow(r)))
  expect_identical(r$url_decision, rep(NA_character_, nrow(r)))
})

# --- A supplied body around the limits, every ruleset x backend --------------

# A supplied body is `use_rules` under every ruleset (engine-profiles.md
# section 2), so the yandex 512,000-byte branch, which reads fetched
# evidence, never applies to it; only the google matcher's 512,000-byte
# window does, and the rfc9309 matcher's: its `p` reads the lines whose line
# end lies within the first 512,000 bytes (design/rfc9309-matcher.md 4.3,
# `parse_limit`; capability_unavailable until ROBO-tcgppljp), and a body past
# them is `choice`.
ss_expect_supplied <- function(x, size, google_bytes, decisions,
                               rfc_bytes = google_bytes) {
  r <- x$results
  expect_identical(x$evidence$stored_bytes, as.integer(size))
  expect_false(x$evidence$body_truncated)
  expect_identical(r$evidence_status, rep("usable_body", nrow(r)))
  expect_identical(r$policy_reason, rep("supplied_body_use_rules", nrow(r)))
  label <- paste("supplied", size)
  rfc <- r$matcher_backend == "rfc9309"
  if (any(rfc)) {
    expect_identical(
      r$rfc9309_basis[rfc] == "choice", rep(size > ss_window, sum(rfc)),
      label = label
    )
  }
  if (is.null(decisions$rfc9309)) decisions$rfc9309 <- decisions$google
  want <- ss_want_rows(r, function(i) {
    backend <- r$matcher_backend[[i]]
    windowed <- backend %in% c("google", "rfc9309")
    bytes <- switch(backend, google = google_bytes, rfc9309 = rfc_bytes, size)
    list(
      matcher_status = "evaluated",
      url_decision = decisions[[backend]][[r$url[[i]]]],
      matcher_body_truncated = windowed && size > ss_window,
      matcher_input_bytes = as.integer(bytes)
    )
  })
  ss_expect_rows(r, want, label)
}

ss_decisions <- function(google, other, rfc9309 = google) {
  list(google = google, yandex = other, bing = other, rfc9309 = rfc9309)
}

test_that("ROBO-etlkvljs: a supplied body whose last line ends at the limits", {
  # The rule line's LF is the body's last byte. Up to 512,001 bytes the
  # line's text lies inside the google window, so every matcher reads it:
  # at 512,001 only the LF is past the window, and the byte past it shows
  # the line is complete (google matches 512,000 bytes). At 512,002 the
  # window splits the text, so google drops the line; yandex and bing read
  # it.
  tail <- charToRaw("Disallow: /private\n")
  paths <- c("/private", "/public")
  read <- stats::setNames(c("disallow", "allow"), ss_urls(paths))
  dropped <- stats::setNames(c("allow", "allow"), ss_urls(paths))
  # One ruleset per backend at each size; at the first, every ruleset with
  # the google and rfc9309 backends too. yandex and bing rows on a body this
  # size cost the most, and a supplied body resolves use_rules before the
  # ruleset is read. Off-diagonal yandex and bing pairs (google/yandex,
  # rfc9309/bing and the like) therefore get no large supplied body here.
  wide <- ss_grid[ss_grid$backend %in% c("google", "rfc9309") |
                    ss_grid$ruleset == ss_grid$backend, ]
  for (size in c(511999L, 512000L, 512001L, 512002L)) {
    body <- ss_body(tail, size - length(tail), size)
    grid <- if (size == 511999L) wide else ss_diagonal
    x <- ss_eval_text(body, paths, grid)
    google <- if (size > ss_window + 1L) dropped else read
    google_bytes <- if (size > ss_window + 1L) {
      size - length(tail)
    } else {
      min(size, ss_window)
    }
    # The rfc9309 matcher drops the line from 512,001 bytes on: its LF lies
    # past the window (rfc9309-matcher.md 4.3, `p`).
    rfc <- if (size > ss_window) dropped else read
    rfc_bytes <- if (size > ss_window) size - length(tail) else size
    ss_expect_supplied(x, size, google_bytes,
                       ss_decisions(google, read, rfc), rfc_bytes)
  }
})

test_that("ROBO-etlkvljs: a supplied body over 512,000 bytes keeps use_rules", {
  # Under the yandex ruleset too: the size branch reads fetched evidence
  # (engine-profiles.md section 2: a supplied body is use_rules).
  # The yandex ruleset alone: the test above runs a 511,999-byte supplied
  # body through the google and rfc9309 backends and the diagonal, each
  # use_rules (supplied_body_use_rules).
  body <- ss_body(charToRaw("Disallow: /private\n"), 1000L, 512001L)
  x <- ss_eval_text(body, "/private", ss_grid[ss_grid$ruleset == "yandex", ])
  r <- x$results
  expect_identical(r$policy_action, rep("use_rules", nrow(r)))
  yandex <- r$robots_policy_ruleset == "yandex" &
    r$matcher_backend != "rfc9309"
  expect_identical(r$url_decision[yandex], rep("disallow", sum(yandex)))
})

test_that("ROBO-etlkvljs: a supplied line split at byte 512,000", {
  # google drops the line the window splits; yandex and bing read the whole
  # supplied body, so they apply it, each to the probes it is asked
  # (ss_probes()). One ruleset per backend: "a supplied body whose last line
  # ends at the limits" runs a body near the window through every pair.
  # Both sizes for the rule tail;
  # the other tails differ from it only in where the line is split.
  for (name in names(ss_tails)) {
    tail <- ss_tails[[name]]
    sizes <- if (identical(name, "rule")) c(524288L, 600000L) else 524288L
    for (size in sizes) {
      body <- ss_split_body(tail, size = size)
      for (backends in list(c("google", "rfc9309"), c("yandex", "bing"))) {
        probes <- ss_probes(tail, backends[[1L]])
        paths <- names(probes)
        read <- stats::setNames(unname(probes), ss_urls(paths))
        dropped <- stats::setNames(rep("allow", 2L), ss_urls(paths))
        grid <- ss_diagonal[ss_diagonal$backend %in% backends, ]
        x <- ss_eval_text(body, paths, grid)
        ss_expect_supplied(
          x, size, ss_window - tail$keep, ss_decisions(dropped, read)
        )
      }
    }
  }
})

# --- The legacy functions -----------------------------------------------------

test_that("ROBO-etlkvljs: allowed_by_robots_text() reads past byte 512,000", {
  # The legacy text path has no truncation flag and no google window: it
  # matches the whole supplied body, as Google's open-source engine does
  # (engine-profiles.md §7).
  for (name in names(ss_tails)) {
    tail <- ss_tails[[name]]
    x <- allowed_by_robots_text(
      ss_text(ss_split_body(tail)), ss_urls(names(tail$probes)), "bot"
    )
    expect_identical(
      x$results$allowed, unname(tail$probes == "allow"), label = name
    )
    expect_false(x$robots$body_truncated)
  }
})

test_that("ROBO-etlkvljs: allowed_by_robots_url() drops a split last line", {
  # engine-contract-v1.md: the legacy path matches a cut prefix up to its
  # last line break, with no separate 512,000-byte window: the rule tail
  # runs on either side of it, and every tail is cut at 512,000, the default
  # (ROBO-uwveumyp), passed explicitly.
  for (name in names(ss_tails)) {
    tail <- ss_tails[[name]]
    paths <- names(tail$probes)
    sizes <- if (identical(name, "rule")) {
      c(511999L, 512000L, 524288L)
    } else {
      512000L
    }
    for (max_bytes in sizes) {
      ss_serve(ss_split_body(tail, split = max_bytes))
      x <- allowed_by_robots_url(ss_urls(paths), "bot", max_bytes = max_bytes)
      label <- paste(name, max_bytes)
      expect_identical(x$results$allowed, c(TRUE, TRUE), label = label)
      expect_identical(x$results$decision_source, rep("default_allow", 2L),
                       label = label)
      expect_true(x$robots$body_truncated, label = label)
      expect_identical(x$robots$body_size, max_bytes, label = label)
    }
  }
})

test_that("ROBO-etlkvljs: legacy and v1 on a line past the window", {
  # A complete line between bytes 512,000 and 524,288: the legacy path's
  # default cut, 512,000 bytes (ROBO-uwveumyp), leaves it out as the google
  # ruleset's v1 reading does (documented); an explicit larger max_bytes
  # reads it.
  tail <- ss_tails$rule
  ss_serve(ss_split_body(tail, split = ss_window + 1000L))
  url <- ss_urls("/private-drafts/x")
  legacy <- allowed_by_robots_url(url, "bot")
  expect_true(legacy$results$allowed)
  expect_identical(legacy$results$decision_source, "default_allow")
  larger <- allowed_by_robots_url(url, "bot", max_bytes = 524288L)
  expect_false(larger$results$allowed)
  v1 <- robots_evaluate_url_v1(url, "bot", "google", "google")
  expect_identical(v1$results$url_decision, "allow")
  adapted <- as_legacy_robots_decisions_v1(v1)
  expect_true(adapted$results$allowed)
})

# --- robots_validate_url() on a cut body ------------------------------------

test_that("ROBO-etlkvljs: the validator reads a cut prefix to its last line", {
  # The validator has no 512,000-byte window: the rule tail runs on either
  # side of it, every tail at the default max_bytes.
  for (name in names(ss_tails)) {
    tail <- ss_tails[[name]]
    sizes <- if (identical(name, "rule")) c(511999L, 524288L) else 524288L
    for (max_bytes in sizes) {
      ss_serve(ss_split_body(tail, split = max_bytes))
      x <- robots_validate_url("http://example.com/", max_bytes = max_bytes)
      d <- x$documents
      label <- paste(name, max_bytes)
      expect_identical(d$fetch_outcome, "fetched", label = label)
      expect_true(d$body_truncated, label = label)
      expect_true(d$limit_exceeded, label = label)
      expect_identical(d$byte_size, max_bytes, label = label)
      expect_identical(d$disallow_directives, 0L, label = label)
      expect_identical(x$diagnostics$code, "body_truncated", label = label)
      expect_identical(x$diagnostics$severity, "warning", label = label)
    }
  }
})

test_that("ROBO-etlkvljs: the validator reads a supplied body past 512,000", {
  for (name in names(ss_tails)) {
    x <- robots_validate_text(ss_split_body(ss_tails[[name]]))
    expect_false(x$documents$body_truncated, label = name)
    expect_identical(x$documents$disallow_directives, 1L, label = name)
    expect_false("body_truncated" %in% x$diagnostics$code, label = name)
  }
})

# --- Status classes: the v1 policy -------------------------------------------

# engine-profiles.md sections 3 and 4, transcribed by hand (status, action)
# per ruleset, and checked cell for cell against engine_policy_table_v1() by
# the test after the status-class test, so a drift in either fails by name.
# assumed_rfc9309 is the RFC reading as an application choice (section 1), so
# it takes the rfc9309 cell.
ss_cell <- function(status, action = NA_character_) list(status, action)
ss_gap <- ss_cell("documentation_gap")
ss_open <- ss_cell("evaluated", "allow_all")
ss_rules <- ss_cell("evaluated", "use_rules")
ss_context <- ss_cell("context_required")
ss_row <- function(rfc9309, google, yandex, bing = ss_gap) {
  list(
    rfc9309 = rfc9309, google = google, yandex = yandex, bing = bing,
    assumed_rfc9309 = rfc9309
  )
}
ss_status_policy <- list(
  status_200 = ss_row(ss_rules, ss_rules, ss_rules),
  status_other_2xx = ss_row(ss_gap, ss_rules, ss_open),
  status_206 = ss_row(ss_gap, ss_rules, ss_open),
  status_4xx = ss_row(ss_open, ss_open, ss_open),
  status_429 = ss_row(ss_open, ss_gap, ss_open),
  status_5xx = ss_row(ss_context, ss_context, ss_open),
  transport = ss_row(ss_context, ss_context, ss_gap),
  unreachable_local = ss_row(ss_context, ss_context, ss_gap),
  redirect_over_budget = ss_row(ss_open, ss_open, ss_gap),
  protocol_error = ss_row(ss_gap, ss_gap, ss_gap)
)

# The table's cells in the shape of ss_status_policy: (status, action) per
# category and ruleset.
ss_table_policy <- function(policy) {
  by_category <- function(category) {
    rows <- policy[policy$category == category, ]
    cell <- function(ruleset) {
      row <- rows[rows$ruleset == ruleset, ]
      list(row$policy_status, row$policy_action)
    }
    lapply(stats::setNames(nm = names(ss_status_policy[[category]])), cell)
  }
  lapply(stats::setNames(nm = names(ss_status_policy)), by_category)
}

ss_over_budget <- function(req) {
  hop <- suppressWarnings(as.integer(sub("^.*/r", "", req$url)))
  hop <- if (is.na(hop)) 1L else hop + 1L
  fake_response(
    301L, url = req$url,
    headers = list(Location = paste0("http://example.com/r", hop))
  )
}

# Keyed by label. A body that disallows the probe "/x", so a `use_rules` row
# shows its matcher ran; `decision` is what a matcher gives "/x" from the
# full body (204 has none, so "/x" is allowed by default).
ss_rules_body <- "User-agent: *\nDisallow: /x\n"
ss_with_rules <- function(status) {
  force(status)
  function(req) fake_response(status, body = ss_rules_body)
}
ss_status_cases <- list(
  "200" = list(category = "status_200", evidence = "usable_body",
               decision = "disallow", handler = ss_with_rules(200L)),
  "203" = list(category = "status_other_2xx", evidence = "usable_body",
               decision = "disallow", handler = ss_with_rules(203L)),
  "204" = list(category = "status_other_2xx", evidence = "usable_body",
               decision = "allow",
               handler = function(req) fake_response(204L)),
  "206" = list(category = "status_206", evidence = "partial",
               handler = ss_with_rules(206L)),
  "302 no Location" = list(category = "protocol_error",
                           evidence = "http_protocol_error",
                           handler = function(req) fake_response(302L)),
  "301 loop" = list(category = "protocol_error",
                    evidence = "http_protocol_error",
                    handler = function(req) {
                      fake_response(301L, url = req$url,
                                    headers = list(Location = req$url))
                    }),
  "301 over budget" = list(category = "redirect_over_budget",
                           evidence = "redirect_over_budget",
                           handler = ss_over_budget),
  "400" = list(category = "status_4xx", evidence = "http_status",
               handler = function(req) fake_response(400L)),
  "401" = list(category = "status_4xx", evidence = "http_status",
               handler = function(req) fake_response(401L)),
  "403" = list(category = "status_4xx", evidence = "http_status",
               handler = function(req) fake_response(403L)),
  "404" = list(category = "status_4xx", evidence = "http_status",
               handler = function(req) fake_response(404L)),
  "410" = list(category = "status_4xx", evidence = "http_status",
               handler = function(req) fake_response(410L)),
  "429" = list(category = "status_429", evidence = "http_status",
               handler = function(req) fake_response(429L)),
  "500" = list(category = "status_5xx", evidence = "http_status",
               handler = function(req) fake_response(500L)),
  "503" = list(category = "status_5xx", evidence = "http_status",
               handler = function(req) fake_response(503L)),
  timeout = list(category = "transport", evidence = "transport_fail",
                 handler = function(req) fake_failure("timeout")),
  unresolvable = list(category = "transport", evidence = "transport_fail",
                      handler = function(req) fake_failure("unresolvable")),
  "102" = list(category = "protocol_error", evidence = "http_protocol_error",
               handler = function(req) fake_response(102L))
)

# The status case `label` names. An unknown label stops here: a misspelled
# one would otherwise hand the test a NULL handler.
ss_case <- function(label) {
  case <- ss_status_cases[[label]]
  if (is.null(case)) {
    stop("no status case ", label, call. = FALSE)
  }
  case
}

# What a row of `case` resolves to under `ruleset` and `backend`: the
# section 4 cell, and the matcher result that follows from it.
ss_status_want <- function(case, ruleset, backend) {
  cell <- ss_status_policy[[case$category]][[ruleset]]
  want <- list(
    policy_status = cell[[1L]], policy_action = cell[[2L]],
    matcher_status = "not_evaluated", url_decision = NA_character_
  )
  if (identical(cell[[2L]], "allow_all")) {
    want$matcher_status <- "not_needed"
    want$url_decision <- "allow"
  } else if (identical(cell[[2L]], "use_rules") &&
               !identical(case$evidence, "partial")) {
    # A partial body is not matched (section 2); a full one is, by the
    # rfc9309 backend too since ROBO-tcgppljp (capability_unavailable
    # before).
    want$matcher_status <- "evaluated"
    want$url_decision <- case$decision
  }
  want
}

test_that("ROBO-etlkvljs: each status class resolves as section 4 documents", {
  for (case_label in names(ss_status_cases)) {
    case <- ss_status_cases[[case_label]]
    local_fake_ssrfr(case$handler)
    x <- ss_eval_url("/x", 524288L)
    r <- x$results
    expect_identical(x$evidence$evidence_status, case$evidence,
                     label = case_label)
    want <- ss_want_rows(r, function(i) {
      ss_status_want(
        case, r$robots_policy_ruleset[[i]], r$matcher_backend[[i]]
      )
    })
    ss_expect_rows(r, want, case_label)
  }
})

test_that("ROBO-etlkvljs: the status policy equals engine_policy_table_v1()", {
  policy <- engine_policy_table_v1()
  expect_setequal(names(ss_status_policy), unique(policy$category))
  for (category in names(ss_status_policy)) {
    expect_setequal(
      names(ss_status_policy[[category]]), unique(policy$ruleset)
    )
  }
  expect_identical(ss_table_policy(policy), ss_status_policy)
})

test_that("ROBO-etlkvljs: a 4xx or 5xx over max_bytes keeps its status class", {
  # engine-profiles.md section 7: classified by its status (section 4).
  body <- ss_split_body(ss_tails$rule)
  for (status in c(403L, 503L)) {
    ss_serve(body, status)
    x <- ss_eval_url("/x", 524288L)
    expect_identical(x$evidence$evidence_status, "http_status")
    expect_false(x$evidence$body_truncated)
    expect_false(x$evidence$body_present)
    r <- x$results
    category <- if (status == 403L) "status_4xx" else "status_5xx"
    want <- ss_want_rows(r, function(i) {
      cell <- ss_status_policy[[category]][[r$robots_policy_ruleset[[i]]]]
      list(policy_status = cell[[1L]], policy_action = cell[[2L]])
    })
    ss_expect_rows(r, want, paste("HTTP", status))
  }
})

# --- Status classes: the validator -------------------------------------------

# The validator's code, severity and message per status class, from the
# robots_validate_text() code table and the section 3 and 4 cells above. A
# full message is checked where no other test pins it whole: 400, 401, 404,
# 410, 500, 503 and 206. test-validate-status-ybzbxfml.R pins the phrases of
# the first six and not the whole text, and no other test pins the 206 text.
# The 403, 429 and 102 messages are pinned whole in that file, and the
# timeout, 301 loop and 301 over budget messages whole in
# test-redirect-reason-bsloeclp.R, so those cases check code and severity
# alone. The 302 case checks the engine-readings tail of its message.
ss_no_robots <- paste0(
  "may treat it as no robots.txt, which places no restrictions on crawling"
)
ss_open_yandex <- "places no restrictions on crawling"
ss_context_phrase <- paste0(
  "context-dependent (may pause crawling or use its last cached copy)"
)
ss_readings <- function(google, yandex, bing = "not documented") {
  paste0("Google: ", google, "; Yandex: ", yandex, "; Bing: ", bing, ".")
}
ss_tail <- " See robots_engine_contract_v1()."
ss_firewall <- paste(
  "A 401 or 403 is often a firewall or bot filter answering this client,",
  "not the site's own robots.txt."
)
ss_validator_cases <- list(
  list(label = "400", code = "acquisition_http_4xx", severity = "warning",
       message = paste0("HTTP 400: ",
                        ss_readings(ss_no_robots, ss_open_yandex), ss_tail)),
  list(label = "401", code = "acquisition_http_4xx", severity = "warning",
       message = paste0("HTTP 401: ",
                        ss_readings(ss_no_robots, ss_open_yandex), " ",
                        ss_firewall, ss_tail)),
  list(label = "403", code = "acquisition_http_4xx", severity = "warning"),
  list(label = "404", code = "acquisition_missing", severity = "info",
       message = paste0("HTTP 404: ",
                        ss_readings(ss_no_robots, ss_open_yandex), ss_tail)),
  list(label = "410", code = "acquisition_missing", severity = "info",
       message = paste0("HTTP 410: ",
                        ss_readings(ss_no_robots, ss_open_yandex), ss_tail)),
  list(label = "429", code = "acquisition_http_429", severity = "error"),
  list(label = "500", code = "acquisition_http_5xx", severity = "error",
       message = paste0("HTTP 500: ",
                        ss_readings(ss_context_phrase, ss_open_yandex),
                        ss_tail)),
  list(label = "503", code = "acquisition_http_5xx", severity = "error",
       message = paste0("HTTP 503: ",
                        ss_readings(ss_context_phrase, ss_open_yandex),
                        ss_tail)),
  list(label = "102", code = "acquisition_http_protocol", severity = "error"),
  list(label = "timeout", code = "acquisition_transport_failed",
       severity = "error"),
  list(label = "302 no Location", code = "acquisition_redirect_no_location",
       severity = "error",
       tail = paste0(": ", ss_readings("not documented", "not documented"),
                     ss_tail)),
  list(label = "301 loop", code = "acquisition_redirect_loop",
       severity = "error"),
  list(label = "301 over budget", code = "acquisition_redirect_over_budget",
       severity = "error"),
  list(label = "206", code = "acquisition_partial_response",
       severity = "error",
       message = "Partial HTTP response was rejected; no body was validated.")
)

test_that("ROBO-etlkvljs: a misspelled label or a bad expected row stops", {
  expect_error(ss_case("4O4"), "no status case 4O4")
  expect_error(
    ss_want_rows(data.frame(a = 1:2), function(i) {
      if (i == 1L) list(x = "a") else list(x = NULL)
    }),
    "row 2, column x"
  )
  expect_error(
    ss_want_rows(data.frame(a = 1:2), function(i) list(x = c("a", "b"))),
    "row 1, column x"
  )
  expect_error(
    ss_want_rows(data.frame(a = 1:2), function(i) {
      if (i == 1L) list(x = "a") else list(y = "b")
    }),
    "row 2 names differ"
  )
})

test_that("ROBO-etlkvljs: the validator's code, severity and message", {
  for (case in ss_validator_cases) {
    local_fake_ssrfr(ss_case(case$label)$handler)
    x <- robots_validate_url("http://example.com/")
    d <- x$diagnostics
    expect_identical(nrow(d), 1L, label = case$label)
    expect_identical(d$code, case$code, label = case$label)
    expect_identical(d$severity, case$severity, label = case$label)
    expect_identical(x$documents$validation_status, "not_validated",
                     label = case$label)
    if (!is.null(case$message)) {
      expect_identical(d$message, case$message, label = case$label)
    }
    if (!is.null(case$tail)) {
      expect_true(endsWith(d$message, case$tail), label = case$label)
    }
  }
})

test_that("ROBO-etlkvljs: a non-200 2xx body is validated, with its code", {
  # Yandex reads a non-200 2xx as allow_all (section 4). The validator validates
  # the body like a 200's and names the status class (ROBO-yvhqvthd).
  for (status in c(203L, 204L)) {
    local_fake_ssrfr(function(req) {
      fake_response(status, body = ss_rules_body)
    })
    x <- robots_validate_url("http://example.com/")
    d <- x$documents
    status_label <- paste("HTTP", status)
    expect_identical(d$http_status, status)
    expect_identical(d$fetch_outcome, "fetched")
    expect_identical(d$validation_status, "valid", label = status_label)
    expect_identical(d$disallow_directives, 1L, label = status_label)
    expect_identical(x$diagnostics$code,
                     c("wildcard_group_not_obeyed",
                       "acquisition_http_other_2xx"),
                     label = status_label)
  }
})

test_that("ROBO-etlkvljs: a 2xx refused whole is acquisition_limit_exceeded", {
  # engine-profiles.md section 7: a status mismatch over the limit is
  # body_too_large, refused whole, as a 3xx is.
  local_fake_ssrfr(function(req) {
    fake_failure(
      "response-too-large",
      check = "decoded-bytes", limit = "max_response_size",
      status = 200L, observed_bytes = 600000L
    )
  })
  x <- robots_validate_url("http://example.com/")
  expect_identical(x$documents$fetch_outcome, "body_too_large")
  expect_identical(x$diagnostics$code, "acquisition_limit_exceeded")
  expect_identical(
    x$diagnostics$message,
    paste(
      "Decoded body exceeded max_bytes (524288); no truncated body was",
      "validated."
    )
  )
  expect_true(x$documents$limit_exceeded)
  expect_false(x$documents$body_truncated)
})
