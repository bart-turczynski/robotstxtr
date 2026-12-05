# A robots.txt cut at max_bytes under the yandex ruleset (ROBO-arrtietl,
# ADR 0001 slice 8). The evidence of a cut 2xx stays `incomplete` (an L0
# fact); the yandex ruleset reads a cut at or above 512,000 stored bytes as a
# file over Yandex's 500 KB limit, which is its documented allow_all.
# Responses are scripted at the ssrfr boundary (helper-fake-ssrfr.R).

ac_url <- "http://example.test/private"

# A 600,000-byte robots.txt that disallows everything, with a NUL and invalid
# UTF-8 / latin1 bytes early on: a cut body is never decoded on this path.
ac_body <- function(size = 600000L) {
  head <- c(
    charToRaw("User-agent: *\nDisallow: /\n# "),
    as.raw(c(0x00, 0xff, 0xfe, 0xe9, 0xc3)), charToRaw("\n")
  )
  c(head, rep(charToRaw("#"), size - length(head)))
}

ac_serve <- function(status = 200L, body = ac_body(), env = parent.frame()) {
  local_fake_ssrfr(function(req) fake_response(status, body = body), env = env)
}

# Fail any matcher call: an allow_all or incomplete row must not reach one.
# Every adapter in the registry is a forbidden fake
# (helper-matcher-registry-bukqpjli.R).
ac_forbid_matchers <- function(env = parent.frame()) {
  calls <- new.env(parent = emptyenv())
  local_matcher_registry(forbidden_matcher_registry(calls), env = env)
  calls
}

ac_expect_no_matcher <- function(calls) {
  expect_identical(
    c(calls$google, calls$yandex, calls$bing), c(0L, 0L, 0L)
  )
}

ac_eval <- function(ruleset = "yandex", backend = ruleset,
                    max_bytes = 524288L) {
  robots_evaluate_url_v1(
    ac_url, "bot", ruleset, backend, max_bytes = max_bytes
  )
}

# The evidence row of a cut 2xx: incomplete, flagged, `max_bytes` stored.
ac_expect_cut_evidence <- function(x, max_bytes) {
  e <- x$evidence
  expect_identical(e$evidence_status, "incomplete")
  expect_identical(e$termination_reason, "ceiling")
  expect_identical(e$legacy_fetch_outcome, "fetched")
  expect_true(e$body_truncated)
  expect_identical(e$stored_bytes, as.integer(max_bytes))
  expect_identical(x$results$evidence_status, "incomplete")
}

ac_expect_incomplete <- function(x) {
  r <- x$results
  expect_identical(r$policy_status, rep("not_evaluated", nrow(r)))
  expect_identical(r$policy_action, rep(NA_character_, nrow(r)))
  expect_identical(r$policy_reason, rep("incomplete_evidence", nrow(r)))
  expect_identical(r$reason, rep("incomplete_evidence", nrow(r)))
  expect_identical(r$url_decision, rep(NA_character_, nrow(r)))
  expect_identical(r$matcher_status, rep("not_evaluated", nrow(r)))
}

ac_size_source <- "design/engine-profiles.md#policy-matcher-limits"

ac_expect_open <- function(x, reason = "yandex_file_over_512000_bytes",
                           source = ac_size_source) {
  r <- x$results
  expect_identical(r$policy_status, "evaluated")
  expect_identical(r$policy_action, "allow_all")
  expect_identical(r$policy_reason, reason)
  expect_identical(r$policy_provenance, "documented")
  expect_identical(r$policy_source, source)
  expect_identical(r$matcher_status, "not_needed")
  expect_identical(r$url_decision, "allow")
  expect_identical(r$reason, "policy_allow_all")
  expect_identical(r$matcher_input_bytes, NA_integer_)
}

# A hand-built evidence row of a body cut at `stored_bytes`. A fetch's cut
# is a ceiling cut (`termination_reason` "ceiling"); NULL leaves the field
# out.
ac_cut_ev <- function(stored_bytes, body_truncated = TRUE, status = 200L,
                      termination_reason = NULL) {
  ev <- list(
    evidence_status = "incomplete",
    source_kind = "fetched",
    final_http_status = status,
    stored_bytes = stored_bytes
  )
  ev["body_truncated"] <- list(body_truncated)
  if (!is.null(termination_reason)) {
    ev$termination_reason <- termination_reason
  }
  ev
}

ac_resolve <- function(ev, ruleset = "yandex") {
  resolve_policy_v1(ev, ruleset, engine_policy_table_v1())
}

# --- The facade ---------------------------------------------------------------

test_that("ROBO-arrtietl: a yandex 200 cut at the default 512 KiB", {
  ac_serve()
  calls <- ac_forbid_matchers()
  x <- ac_eval()
  ac_expect_cut_evidence(x, 524288L)
  ac_expect_open(x)
  ac_expect_no_matcher(calls)
})

test_that("ROBO-arrtietl: a yandex 200 cut at exactly 512,000 bytes", {
  ac_serve()
  calls <- ac_forbid_matchers()
  x <- ac_eval(max_bytes = 512000L)
  ac_expect_cut_evidence(x, 512000L)
  ac_expect_open(x)
  ac_expect_no_matcher(calls)
})

test_that("ROBO-arrtietl: a yandex 200 cut at 511,999 bytes stays incomplete", {
  ac_serve()
  x <- ac_eval(max_bytes = 511999L)
  ac_expect_cut_evidence(x, 511999L)
  ac_expect_incomplete(x)
})

test_that("ROBO-arrtietl: a yandex 203 cut at the default 512 KiB", {
  # A non-200 2xx is allow_all from the table, as when uncut.
  ac_serve(status = 203L)
  x <- ac_eval()
  ac_expect_cut_evidence(x, 524288L)
  table <- engine_policy_table_v1()
  row <- table[
    table$category == "status_other_2xx" & table$ruleset == "yandex", ,
    drop = FALSE
  ]
  ac_expect_open(x, "non_200_allow_all", row$policy_source[[1L]])
})

test_that("ROBO-arrtietl: a yandex 203 cut under 512,000 stays incomplete", {
  ac_serve(status = 203L)
  x <- ac_eval(max_bytes = 511999L)
  ac_expect_cut_evidence(x, 511999L)
  ac_expect_incomplete(x)
})

test_that("ROBO-arrtietl: other rulesets keep a cut body incomplete", {
  ac_serve()
  calls <- ac_forbid_matchers()
  # google has its own reading of the cut (ROBO-ptibdnvy,
  # test-google-cut-prefix-ptibdnvy.R), and so has rfc9309 with its own
  # backend (ROBO-tcgppljp, below).
  x <- robots_evaluate_url_v1(
    rep(ac_url, 2L), "bot",
    c("assumed_rfc9309", "bing"),
    c("bing", "bing")
  )
  expect_identical(x$evidence$evidence_status, "incomplete")
  expect_true(x$evidence$body_truncated)
  ac_expect_incomplete(x)
  ac_expect_no_matcher(calls)
  expect_identical(calls$rfc9309, 0L)
})

test_that("ROBO-arrtietl: rfc9309 matches a cut under p (ROBO-tcgppljp)", {
  # design/rfc9309-matcher.md 4.3, "A cut fetched body": the readable body
  # is decided under `p`, and the cut forces a `choice` basis on
  # parse_limit. The real rfc9309 adapter runs; every other is forbidden.
  ac_serve()
  calls <- new.env(parent = emptyenv())
  local_matcher_registry(fake_matcher_registry(
    google = forbidden_adapter(calls, "google"),
    yandex = forbidden_adapter(calls, "yandex"),
    bing = forbidden_adapter(calls, "bing")
  ))
  x <- ac_eval("rfc9309")
  ac_expect_cut_evidence(x, 524288L)
  r <- x$results
  expect_identical(r$policy_status, "evaluated")
  expect_identical(r$policy_action, "use_rules")
  expect_identical(r$matcher_status, "evaluated")
  # `Disallow: /` on line 2; the run after the head has no line break, so
  # it is never read.
  expect_identical(r$url_decision, "disallow")
  expect_identical(r$reason, "rule_disallow")
  expect_identical(r$matched_line, 2L)
  expect_identical(r$rfc9309_basis, "choice")
  points <- strsplit(r$rfc9309_basis_points, "; ", fixed = TRUE)[[1L]]
  expect_true("parse_limit" %in% points)
  ac_expect_no_matcher(calls)
})

test_that("ROBO-arrtietl: a 3xx over max_bytes stays incomplete", {
  local_fake_ssrfr(function(req) {
    fake_response(
      302L, headers = list(Location = "http://example.test/moved"),
      body = ac_body()
    )
  })
  x <- ac_eval()
  e <- x$evidence
  expect_identical(e$legacy_fetch_outcome, "body_too_large")
  expect_identical(e$evidence_status, "incomplete")
  expect_false(e$body_truncated)
  expect_identical(e$stored_bytes, 0L)
  ac_expect_incomplete(x)
})

test_that("ROBO-arrtietl: a 2xx ssrfr refused whole stays incomplete", {
  # ssrfr fails a 2xx whose status libcurl and the status line disagree on.
  local_fake_ssrfr(function(req) {
    fake_failure(
      "response-too-large",
      check = "decoded-bytes", limit = "max_response_size",
      status = 200L, observed_bytes = 600000L
    )
  })
  x <- ac_eval()
  e <- x$evidence
  expect_identical(e$legacy_fetch_outcome, "body_too_large")
  expect_identical(e$evidence_status, "incomplete")
  expect_false(e$body_truncated)
  ac_expect_incomplete(x)
})

test_that("ROBO-arrtietl: an uncut yandex file over 512,000 bytes", {
  ac_serve(body = ac_body(512001L))
  x <- ac_eval()
  expect_identical(x$evidence$evidence_status, "usable_body")
  expect_false(x$evidence$body_truncated)
  ac_expect_open(x)
})

test_that("ROBO-arrtietl: the yandex policy revision", {
  ac_serve(body = ac_body(1000L))
  x <- ac_eval()
  expect_identical(
    x$results$policy_ruleset_revision, "yandex-robots-policy-2026-11-28"
  )
  expect_identical(
    engine_policy_revisions_v1()[["yandex"]], "yandex-robots-policy-2026-11-28"
  )
})

# --- resolve_policy_v1() ------------------------------------------------------

test_that("ROBO-arrtietl: resolve_policy_v1() on cut evidence", {
  expect_identical(
    ac_resolve(ac_cut_ev(511999L))$policy_reason, "incomplete_evidence"
  )
  for (bytes in c(512000L, 524288L)) {
    policy <- ac_resolve(ac_cut_ev(bytes, termination_reason = "ceiling"))
    expect_identical(policy$policy_status, "evaluated")
    expect_identical(policy$policy_action, "allow_all")
    expect_identical(policy$policy_reason, "yandex_file_over_512000_bytes")
    expect_identical(policy$policy_provenance, "documented")
  }
  expect_true(ceiling_cut_readable_v1(
    ac_cut_ev(512000L, termination_reason = "ceiling"), "yandex"
  ))
  expect_false(ceiling_cut_readable_v1(ac_cut_ev(511999L), "yandex"))
  # Only a ceiling cut proves the file over the line at 512,000 bytes
  # (ROBO-cikvvnrg).
  expect_false(ceiling_cut_readable_v1(ac_cut_ev(512000L), "yandex"))
  expect_false(ceiling_cut_readable_v1(
    ac_cut_ev(512000L, termination_reason = "deadline"), "yandex"
  ))
})

test_that("ROBO-arrtietl: resolve_policy_v1() needs the cut flag", {
  # Incomplete but not cut (a deadline, or body_too_large), or no flag at all.
  for (flag in list(FALSE, NA, NULL)) {
    ev <- ac_cut_ev(524288L, body_truncated = flag)
    expect_identical(ac_resolve(ev)$policy_reason, "incomplete_evidence")
  }
  ev <- ac_cut_ev(524288L)
  ev$body_truncated <- NULL
  expect_false("body_truncated" %in% names(ev))
  expect_identical(ac_resolve(ev)$policy_reason, "incomplete_evidence")
})

test_that("ROBO-arrtietl: resolve_policy_v1() under other rulesets", {
  for (ruleset in c("rfc9309", "assumed_rfc9309", "bing")) {
    policy <- ac_resolve(ac_cut_ev(524288L), ruleset)
    expect_identical(policy$policy_status, "not_evaluated")
    expect_identical(policy$policy_reason, "incomplete_evidence")
  }
})
