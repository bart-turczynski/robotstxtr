# Claude-User's whole-host refusal of a robots.txt over 500,000 bytes
# (ROBO-osdvlmma; agent-view-research access-and-blocklists/claude-blocklist.md,
# AGEN-yrhoneml, observed 2026-11-12: 500,000 bytes fetched, 500,001
# refused, an allow-all file too).
#
# Every body is synthetic: a rule head, then comment lines of 64 bytes up to
# the exact size. Each size is built once and reused.

cs_pad <- function(n) {
  full <- n %/% 64L
  rest <- n %% 64L
  paste0(
    strrep(paste0(strrep("#", 63L), "\n"), full),
    if (rest > 0L) paste0(strrep("#", rest - 1L), "\n") else ""
  )
}

cs_body <- function(size, rules = "User-agent: *\nAllow: /\n") {
  body <- paste0(rules, cs_pad(size - nchar(rules, type = "bytes")))
  stopifnot(nchar(body, type = "bytes") == size)
  body
}

cs_allow_500000 <- cs_body(500000L)
cs_allow_500001 <- cs_body(500001L)
cs_urls <- c("https://example.com/", "https://example.com/x/y")

cs_preset <- function(body, reader = "claude", url = cs_urls) {
  robots_evaluate_text_v1(body, url, reader = reader)
}

# A call that must not warn: any warning fails it.
cs_quiet <- function(code) {
  expect_no_warning(out <- code)
  out
}

# A call that refuses: exactly one warning of the class, which is returned.
cs_refused <- function(code) {
  seen <- new.env(parent = emptyenv())
  seen$warnings <- list()
  out <- withCallingHandlers(
    code,
    warning = function(w) {
      seen$warnings <- c(seen$warnings, list(w))
      invokeRestart("muffleWarning")
    }
  )
  expect_length(seen$warnings, 1L)
  expect_s3_class(seen$warnings[[1L]], "robotstxtr_claude_host_refused")
  list(x = out, warning = seen$warnings[[1L]])
}

# The note's tier follows claude-blocklist.md: observed for an uncut file of
# 500,001 to 600,051 bytes, inferred for a cut or a larger file; a redirect
# is untested.
cs_note <- function(size, tier = "observed", redirect = FALSE) {
  paste0(
    "Claude's API refuses every URL on this host because robots.txt is ",
    size, " bytes, over its 500,000-byte limit (",
    if (identical(tier, "inferred")) "inferred: ",
    "observed for 500,001 to 600,051 bytes of plain text in agent-view's ",
    "probes, 2026-11-12",
    if (redirect) paste0("; untested: reached through a redirect to another",
                        " or unknown site"),
    ")"
  )
}

cs_expect_refused <- function(x, size, n = length(cs_urls), info = NULL,
                              tier = "observed", redirect = FALSE) {
  expect_identical(x$policy_status, rep("evaluated", n), info = info)
  expect_identical(x$policy_action, rep("disallow_all", n), info = info)
  expect_identical(x$policy_reason,
                   rep("claude_file_over_500000_bytes", n), info = info)
  expect_identical(x$policy_provenance, rep("application_choice", n),
                   info = info)
  expect_identical(x$policy_source,
                   rep("design/engine-profiles.md#agent-presets", n),
                   info = info)
  expect_identical(x$matcher_status, rep("not_needed", n), info = info)
  expect_identical(x$url_decision, rep("disallow", n), info = info)
  expect_identical(x$reason, rep("policy_disallow_all", n), info = info)
  expect_identical(x$matched_rule_type, rep("none", n), info = info)
  expect_identical(x$matched_line, rep(NA_integer_, n), info = info)
  expect_identical(x$matched_rule_value, rep(NA_character_, n), info = info)
  expect_identical(x$group_token, rep(NA_character_, n), info = info)
  expect_identical(x$policy_note, rep(cs_note(size, tier, redirect), n),
                   info = info)
  expect_identical(x$policy_body_limit_bytes, rep(500000L, n), info = info)
}

# ---- A supplied body --------------------------------------------------------

test_that("an allow-all body of 500,001 bytes refuses every URL", {
  got <- cs_refused(cs_preset(cs_allow_500001))
  cs_expect_refused(got$x$results, "500,001")
  expect_match(conditionMessage(got$warning), "`supplied` (500,001 bytes)",
               fixed = TRUE)
  expect_match(conditionMessage(got$warning), "500,000-byte limit",
               fixed = TRUE)
})

test_that("a body of exactly 500,000 bytes reads its rules", {
  x <- cs_quiet(cs_preset(cs_allow_500000))$results
  expect_identical(x$policy_action, rep("use_rules", 2L))
  expect_identical(x$policy_reason, rep("supplied_body_use_rules", 2L))
  expect_identical(x$url_decision, rep("allow", 2L))
  expect_identical(x$matcher_status, rep("evaluated", 2L))
  expect_identical(x$policy_note, rep(NA_character_, 2L))
  expect_identical(x$policy_body_limit_bytes, rep(500000L, 2L))
})

test_that("an empty or small body is not refused", {
  for (body in c("", "User-agent: *\nDisallow: /x\n")) {
    x <- cs_quiet(cs_preset(body))$results
    expect_identical(x$policy_action, rep("use_rules", 2L), info = body)
    expect_identical(x$policy_note, rep(NA_character_, 2L), info = body)
  }
})

test_that("the whole host is refused, not a rule match", {
  body <- cs_body(500001L, "User-agent: Claude-User\nDisallow: /x\n")
  x <- cs_refused(cs_preset(
    body, url = c("https://example.com/x", "https://example.com/y")
  ))$x$results
  # `/y` is disallowed too, with no line: the file's rules are not read.
  cs_expect_refused(x, "500,001")
})

test_that("the size is counted in bytes, after the text encoding", {
  rules <- "User-agent: *\nAllow: /\n"
  # 500,001 bytes in far fewer characters: refused.
  k <- (500001L - nchar(rules, type = "bytes") - 2L) %/% 2L
  multibyte <- paste0(rules, "#", strrep("é", k), "\n")
  expect_identical(nchar(multibyte, type = "bytes"), 500001L)
  expect_lt(nchar(multibyte), 500000L)
  cs_expect_refused(cs_refused(cs_preset(multibyte))$x$results, "500,001")
  # 250,001 two-byte characters, 500,002 bytes: refused.
  two_byte <- strrep("é", 250001L)
  expect_identical(nchar(two_byte, type = "bytes"), 500002L)
  cs_expect_refused(cs_refused(cs_preset(two_byte))$x$results, "500,002")
  # A latin1-marked body is converted to UTF-8 before it is counted
  # (text_body_bytes_v1()): 300,000 latin1 bytes are 600,000 UTF-8 bytes.
  latin1 <- iconv(strrep("é", 300000L), "UTF-8", "latin1")
  expect_identical(Encoding(latin1), "latin1")
  expect_identical(nchar(latin1, type = "bytes"), 300000L)
  cs_expect_refused(cs_refused(cs_preset(latin1))$x$results, "600,000")
  # 300,026 latin1 bytes are 600,052 UTF-8 bytes, past the observed range.
  latin1 <- iconv(strrep("é", 300026L), "UTF-8", "latin1")
  cs_expect_refused(cs_refused(cs_preset(latin1))$x$results, "600,052",
                    tier = "inferred")
  # Encoding "bytes" is counted as written.
  bytes <- multibyte
  Encoding(bytes) <- "bytes"
  cs_expect_refused(cs_refused(cs_preset(bytes))$x$results, "500,001")
})

test_that("the note's tier is observed up to 600,051 bytes, inferred beyond", {
  cs_expect_refused(cs_refused(cs_preset(cs_body(600051L)))$x$results,
                    "600,051")
  cs_expect_refused(cs_refused(cs_preset(cs_body(600052L)))$x$results,
                    "600,052", tier = "inferred")
})

test_that("a local body is refused like a supplied one", {
  ev <- as.list(supplied_evidence_v1(charToRaw(cs_allow_500001), "f"))
  ev <- lapply(ev, function(column) column[[1L]])
  ev$source_kind <- "local"
  table <- agent_preset_policy_table_v1(engine_policy_table_v1())
  policy <- resolve_policy_v1(ev, "google", table, "google", "claude")
  expect_identical(policy$policy_action, "disallow_all")
  ev$stored_bytes <- 500000L
  policy <- resolve_policy_v1(ev, "google", table, "google", "claude")
  expect_identical(policy$policy_reason, "supplied_body_use_rules")
})

# ---- Other presets and no preset --------------------------------------------

test_that("chatgpt and no preset read the same body's rules", {
  chatgpt <- cs_quiet(cs_preset(cs_allow_500001, "chatgpt"))$results
  expect_identical(chatgpt$policy_action, rep("use_rules", 2L))
  expect_identical(chatgpt$policy_note, rep(NA_character_, 2L))
  expect_identical(chatgpt$policy_body_limit_bytes, rep(512000L, 2L))
  for (engine in list(c("Claude-User", "google"), c("Yandex", "yandex"))) {
    x <- cs_quiet(robots_evaluate_text_v1(
      cs_allow_500001, cs_urls, engine[[1L]], engine[[2L]], engine[[2L]]
    ))$results
    info <- engine[[2L]]
    expect_identical(x$policy_action, rep("use_rules", 2L), info = info)
    expect_identical(x$policy_reason, rep("supplied_body_use_rules", 2L),
                     info = info)
    expect_identical(x$policy_note, rep(NA_character_, 2L), info = info)
  }
  # resolve_policy_v1() without a preset, as every internal caller passes.
  ev <- lapply(supplied_evidence_v1(charToRaw(cs_allow_500001), "s"),
               function(column) column[[1L]])
  for (preset in list(NULL, "chatgpt")) {
    policy <- resolve_policy_v1(ev, "google", engine_policy_table_v1(),
                                "google", preset)
    expect_identical(policy$policy_action, "use_rules")
  }
})

# ---- A fetched body (fake ssrfr) --------------------------------------------

cs_fetch <- function(status, body, reader = "claude",
                     max_bytes = 524288L) {
  local_fake_ssrfr(function(req) fake_response(status, body = body))
  robots_evaluate_url_v1(
    c("http://a/", "http://a/x/y"), reader = reader, max_bytes = max_bytes
  )
}

cs_allow_600000 <- cs_body(600000L)

test_that("a fetched 2xx over 500,000 bytes refuses every URL", {
  for (status in c(200L, 203L)) {
    got <- cs_refused(cs_fetch(status, cs_allow_500001))
    cs_expect_refused(got$x$results, "500,001", info = as.character(status))
    expect_identical(got$x$results$evidence_status, rep("usable_body", 2L))
    expect_match(conditionMessage(got$warning), "`robots_1` (500,001 bytes)",
                 fixed = TRUE)
  }
  x <- cs_quiet(cs_fetch(200L, cs_allow_500000))$results
  expect_identical(x$policy_reason, rep("http_200_use_rules", 2L))
  expect_identical(x$url_decision, rep("allow", 2L))
})

test_that("a ceiling cut that stored 500,000 bytes or more is refused", {
  # The default max_bytes stores 524,288 bytes; 505,000 stores less than
  # Google's window, which would otherwise be incomplete_evidence. A
  # ceiling cut of 500,000 bytes proves the file has at least 500,001.
  for (max_bytes in c(524288L, 505000L, 500001L, 500000L)) {
    got <- cs_refused(cs_fetch(200L, cs_allow_600000, max_bytes = max_bytes))
    size <- paste("more than", formatC(max_bytes, format = "d", big.mark = ","))
    info <- as.character(max_bytes)
    cs_expect_refused(got$x$results, size, info = info, tier = "inferred")
    expect_identical(got$x$results$evidence_status, rep("incomplete", 2L),
                     info = info)
    expect_match(conditionMessage(got$warning), size, fixed = TRUE)
  }
})

test_that("only a ceiling cut of exactly 500,000 bytes is refused", {
  table <- agent_preset_policy_table_v1(engine_policy_table_v1())
  ev <- list(
    source_kind = "fetched", evidence_status = "incomplete",
    stored_bytes = 500000L, body_truncated = TRUE,
    termination_reason = "ceiling", final_http_status = 200L,
    redirect_count = 0L
  )
  policy <- function(ev) {
    resolve_policy_v1(ev, "google", table, "google", "claude")
  }
  expect_identical(policy(ev)$policy_action, "disallow_all")
  expect_identical(claude_refusal_size_v1(ev), "more than 500,000")
  # A deadline cut says nothing of the file's length.
  deadline <- ev
  deadline$termination_reason <- "deadline"
  expect_identical(policy(deadline)$policy_reason, "incomplete_evidence")
  deadline$stored_bytes <- 500001L
  expect_identical(policy(deadline)$policy_action, "disallow_all")
  expect_identical(claude_refusal_size_v1(deadline), "at least 500,001")
  expect_match(claude_refusal_note_v1(deadline, "Claude-User"),
               "(inferred: observed", fixed = TRUE)
  # A ceiling cut below 500,000 bytes, or a 500,000-byte body not cut.
  below <- ev
  below$stored_bytes <- 499999L
  expect_identical(policy(below)$policy_reason, "incomplete_evidence")
  uncut <- ev
  uncut$evidence_status <- "usable_body"
  uncut$body_truncated <- FALSE
  uncut$termination_reason <- "none"
  expect_identical(policy(uncut)$policy_action, "use_rules")
})

test_that("a 200 reached through a redirect is refused, marked untested", {
  local_fake_ssrfr(function(req) {
    if (grepl("^http://a/", req$url)) {
      fake_response(301L, headers = list(location = "http://b/robots.txt"))
    } else {
      fake_response(200L, body = cs_allow_500001)
    }
  })
  got <- cs_refused(robots_evaluate_url_v1(
    c("http://a/", "http://a/x/y"), reader = "claude"
  ))
  expect_identical(got$x$evidence$redirect_count, 1L)
  cs_expect_refused(got$x$results, "500,001", redirect = TRUE)
})

test_that("a cut of fewer than 500,000 bytes stays incomplete_evidence", {
  for (max_bytes in c(400000L, 499999L)) {
    x <- cs_quiet(cs_fetch(200L, cs_allow_600000, max_bytes = max_bytes))
    row <- x$results
    expect_identical(row$policy_status, rep("not_evaluated", 2L),
                     info = as.character(max_bytes))
    expect_identical(row$policy_reason, rep("incomplete_evidence", 2L),
                     info = as.character(max_bytes))
    expect_identical(row$policy_note, rep(NA_character_, 2L))
  }
})

test_that("a 206 or a non-2xx stays documentation_gap", {
  for (status in c(206L, 402L, 501L)) {
    for (body in list(cs_allow_500001, cs_allow_600000)) {
      x <- cs_quiet(cs_fetch(status, body))$results
      info <- paste(status, nchar(body))
      expect_identical(x$policy_status, rep("documentation_gap", 2L),
                       info = info)
      expect_identical(x$url_decision, rep(NA_character_, 2L), info = info)
      expect_identical(x$policy_note, rep(NA_character_, 2L), info = info)
    }
  }
})

test_that("resolve_policy_v1() reads the status, not only the size", {
  table <- agent_preset_policy_table_v1(engine_policy_table_v1())
  ev <- list(
    source_kind = "fetched", evidence_status = "usable_body",
    stored_bytes = 600000L, body_truncated = FALSE, final_http_status = 200L
  )
  refuse <- function(ev) {
    resolve_policy_v1(ev, "google", table, "google", "claude")
  }
  expect_identical(refuse(ev)$policy_action, "disallow_all")
  for (status in c(206L, 199L, 300L, 404L, NA_integer_)) {
    ev$final_http_status <- status
    expect_false(identical(refuse(ev)$policy_action, "disallow_all"),
                 info = as.character(status))
  }
  ev$final_http_status <- 200L
  for (status in c("http_status", "partial", "transport_fail")) {
    ev$evidence_status <- status
    expect_false(identical(refuse(ev)$policy_action, "disallow_all"),
                 info = as.character(status))
  }
})

test_that("chatgpt and no preset read a fetched body over the limit", {
  x <- cs_quiet(cs_fetch(200L, cs_allow_500001, reader = "chatgpt"))
  expect_identical(x$results$policy_reason, rep("http_200_use_rules", 2L))
  local_fake_ssrfr(function(req) fake_response(200L, body = cs_allow_500001))
  plain <- cs_quiet(robots_evaluate_url_v1(
    "http://a/x", "Claude-User", "google", "google"
  ))
  expect_identical(plain$results$policy_reason, "http_200_use_rules")
  expect_identical(plain$results$url_decision, "allow")
})

# ---- One warning per call, the batch path and the print line ----------------

test_that("one warning per call names only the refused source", {
  local_fake_ssrfr(function(req) {
    body <- if (grepl("^http://big/", req$url)) cs_allow_500001 else
      "User-agent: *\nDisallow: /x\n"
    fake_response(200L, body = body)
  })
  urls <- c("http://big/", "http://small/x", "http://big/x", "http://small/y")
  got <- cs_refused(robots_evaluate_url_v1(urls, reader = "claude"))
  x <- got$x$results
  big <- c(TRUE, FALSE, TRUE, FALSE)
  cs_expect_refused(x[big, ], "500,001", n = 2L)
  expect_identical(x$url_decision[!big], c("disallow", "allow"))
  expect_identical(x$policy_note[!big], rep(NA_character_, 2L))
  message <- conditionMessage(got$warning)
  expect_match(message, "`robots_1` (500,001 bytes)", fixed = TRUE)
  expect_false(grepl("robots_2", message, fixed = TRUE))
  # The small source's rows equal its row-by-row reading.
  matcher <- reader_group_selection_v1(
    "claude", "Claude-User", "google", "google", TRUE
  )
  for (k in which(!big)) {
    row <- match_google_v1(
      charToRaw("User-agent: *\nDisallow: /x\n"), x$matcher_url[[k]],
      matcher$matcher_token[[1L]],
      as.list(matcher$profiles[1L, , drop = FALSE])
    )
    expect_identical(x$url_decision[[k]], row$url_decision)
  }
})

test_that("the print method shows the note once per refused source", {
  x <- cs_refused(cs_preset(cs_allow_500001))$x
  out <- capture.output(print(x))
  expect_identical(sum(grepl("^Note ", out)), 1L)
  expect_identical(out[[length(out)]],
                   paste0("Note (supplied): ", cs_note("500,001")))
  plain <- capture.output(print(cs_preset(cs_allow_500000)))
  expect_false(any(grepl("^Note ", plain)))
  # Two refused sources of the same size: one line each, by source.
  local_fake_ssrfr(function(req) fake_response(200L, body = cs_allow_500001))
  two <- cs_refused(robots_evaluate_url_v1(
    c("http://a/", "http://b/", "http://a/x"), reader = "claude"
  ))$x
  out <- capture.output(print(two))
  expect_identical(
    grep("^Note ", out, value = TRUE),
    paste0("Note (", c("robots_1", "robots_2"), "): ", cs_note("500,001"))
  )
  # An object built before the column prints no note.
  two$results$policy_note <- NULL
  expect_false(any(grepl("^Note ", capture.output(print(two)))))
})

# ---- The legacy adapter -----------------------------------------------------

test_that("the legacy adapter disallows a refused row", {
  x <- cs_refused(cs_preset(cs_allow_500001))$x
  legacy <- as_legacy_robots_decisions_v1(x)$results
  expect_identical(legacy$allowed, c(FALSE, FALSE))
  expect_identical(legacy$decision_source, rep("policy_disallow_all", 2L))
  expect_identical(legacy$matched_line, rep(NA_integer_, 2L))
  expect_identical(legacy$fetch_outcome, rep("supplied", 2L))
  fetched <- cs_refused(cs_fetch(200L, cs_allow_600000))$x
  legacy <- as_legacy_robots_decisions_v1(fetched)$results
  expect_identical(legacy$allowed, c(FALSE, FALSE))
  expect_identical(legacy$decision_source, rep("policy_disallow_all", 2L))
})

# ---- The contract -----------------------------------------------------------

test_that("the contract publishes Claude's refusal limit as modeled", {
  contract <- robots_engine_contract_v1()
  # The presets are the chatgpt and claude readers since 2026-11-28.3
  # (ROBO-bqfdoimn).
  expect_identical(contract$schema_revision, "2026-12-07.1")
  expect_identical(robots_engine_contract_v2()$schema_revision, "2026-12-07.1")
  readers <- contract$readers$readers
  presets <- readers[readers$reader %in% c("chatgpt", "claude"), ]
  expect_identical(presets$body_limit_bytes, c(512000L, 500000L))
  expect_identical(presets$body_limit_source, c("google", "claude"))
  behaviors <- contract$readers$behaviors
  pick <- function(preset) {
    behaviors[behaviors$reader == preset &
                behaviors$behavior == "body_limit", ]
  }
  cap <- pick("claude")
  expect_true(cap$modeled)
  expect_identical(cap$evidence_tier, "observed")
  expect_identical(cap$measured, "2026-11-12 and 2026-12-07")
  expect_match(cap$note, "500,001 decoded", fixed = TRUE)
  expect_match(cap$note,
    "bytes gzip, HTML and a same-site cross-host redirect", fixed = TRUE)
  expect_match(cap$note, "size counts after content decoding", fixed = TRUE)
  # The tier follows claude-blocklist.md, and the redirect path is open.
  expect_match(cap$note, "observed for 500,001 to 600,051 bytes of plain",
               fixed = TRUE)
  expect_match(cap$note, "inferred beyond", fixed = TRUE)
  expect_match(cap$note, "A cross-site redirect is",
               fixed = TRUE)
  expect_match(cap$note, "when cut at the ceiling", fixed = TRUE)
  chatgpt <- pick("chatgpt")
  expect_false(chatgpt$modeled)
  expect_identical(chatgpt$evidence_tier, "inferred")
  expect_false(any(behaviors$modeled & behaviors$evidence_tier == "unmeasured"))
  # The provenance set is unchanged: the refusal is an application choice.
  expect_true("application_choice" %in% contract$policy_table$policy_provenance)
})

test_that("policy_note follows policy_source in the results", {
  x <- cs_preset("User-agent: *\n")$results
  k <- match("policy_source", names(x))
  expect_identical(names(x)[[k + 1L]], "policy_note")
  expect_type(x$policy_note, "character")
})

# ---- The legacy adapter without a preset, which must not move ---------------

cs_legacy_columns <- c(
  "allowed", "decision_source", "fetch_outcome", "http_status",
  "matched_line", "matched_rule_type", "matched_rule_value",
  "error_stage", "error_class", "error_message"
)

test_that("pin: legacy output of a supplied google body over 500,000 bytes", {
  body <- cs_body(500001L, "User-agent: *\nDisallow: /x\n")
  engine <- robots_evaluate_text_v1(
    body, cs_urls, "Claude-User", "google", "google"
  )
  legacy <- as_legacy_robots_decisions_v1(engine)$results
  expect_identical(
    legacy[cs_legacy_columns],
    data.frame(
      allowed = c(TRUE, FALSE),
      decision_source = c("default_allow", "rule_disallow"),
      fetch_outcome = c("supplied", "supplied"),
      http_status = c(NA_integer_, NA_integer_),
      matched_line = c(NA_integer_, 2L),
      matched_rule_type = c("none", "disallow"),
      matched_rule_value = c(NA_character_, "/x"),
      error_stage = c(NA_character_, NA_character_),
      error_class = c(NA_character_, NA_character_),
      error_message = c(NA_character_, NA_character_),
      stringsAsFactors = FALSE
    )
  )
})

test_that("pin: legacy output of fetched google rows without a preset", {
  cases <- list(
    list(status = 200L, body = cs_allow_500001, allowed = TRUE,
         source = "rule_allow", outcome = "fetched"),
    list(status = 404L, body = "x", allowed = TRUE,
         source = "missing_allow", outcome = "missing"),
    list(status = 503L, body = "x", allowed = NA,
         source = "fetch_unknown", outcome = "http_error")
  )
  for (case in cases) {
    local_fake_ssrfr(function(req) fake_response(case$status, body = case$body))
    engine <- robots_evaluate_url_v1(
      "http://a/x", "Claude-User", "google", "google"
    )
    legacy <- as_legacy_robots_decisions_v1(engine)$results
    info <- as.character(case$status)
    expect_identical(legacy$allowed, case$allowed, info = info)
    expect_identical(legacy$decision_source, case$source, info = info)
    expect_identical(legacy$fetch_outcome, case$outcome, info = info)
    expect_identical(legacy$http_status, case$status, info = info)
  }
})
