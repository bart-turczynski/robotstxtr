# The yandex ruleset's size line (ROBO-wjgpdpcv; design/engine-profiles.md
# section 7). Yandex documents "500 KB" with no unit and an open site over
# it; its tester (robotstxtyandex run `YDX-zhkgttrw`, 2026-07-17) showed no
# size message up to 512,000 bytes and its first at 512,001. A fetched 2xx
# over the line, or a ceiling cut that stored the line or more, is the
# documented allow_all; at or under it the rules are read.
# Responses are scripted at the ssrfr boundary (helper-fake-ssrfr.R).

sl_line <- 512000L
sl_limit <- 512000L
sl_reason <- "yandex_file_over_512000_bytes"
sl_revision <- "yandex-robots-policy-2026-11-28"
sl_source <- "design/engine-profiles.md#policy-matcher-limits"
sl_url <- "http://example.test/private"

# A robots.txt of exactly `size` bytes that disallows everything, with a NUL
# and invalid UTF-8 / latin1 bytes early on, as in
# test-yandex-cut-file-arrtietl.R.
sl_body <- function(size) {
  head <- c(
    charToRaw("User-agent: *\nDisallow: /\n# "),
    as.raw(c(0x00, 0xff, 0xfe, 0xe9, 0xc3)), charToRaw("\n")
  )
  c(head, rep(charToRaw("#"), size - length(head)))
}

sl_serve <- function(size, status = 200L, env = parent.frame()) {
  body <- sl_body(size)
  local_fake_ssrfr(function(req) fake_response(status, body = body), env = env)
}

sl_forbid_matchers <- function(env = parent.frame()) {
  calls <- new.env(parent = emptyenv())
  local_matcher_registry(forbidden_matcher_registry(calls), env = env)
  calls
}

sl_fetched_ev <- function(stored_bytes, status = 200L) {
  list(
    evidence_status = "usable_body", source_kind = "fetched",
    final_http_status = status, stored_bytes = stored_bytes,
    body_truncated = FALSE, termination_reason = "none"
  )
}

sl_cut_ev <- function(stored_bytes, termination_reason = "ceiling",
                      status = 200L) {
  list(
    evidence_status = "incomplete", source_kind = "fetched",
    final_http_status = status, stored_bytes = stored_bytes,
    body_truncated = TRUE, termination_reason = termination_reason
  )
}

sl_given_ev <- function(stored_bytes, source_kind) {
  list(
    evidence_status = "usable_body", source_kind = source_kind,
    final_http_status = NA_integer_, stored_bytes = stored_bytes,
    body_truncated = FALSE
  )
}

sl_resolve <- function(ev, ruleset = "yandex") {
  resolve_policy_v1(ev, ruleset, engine_policy_table_v1())
}

sl_expect_open <- function(policy, info, reason = sl_reason,
                           source = sl_source) {
  expect_identical(policy$policy_status, "evaluated", info = info)
  expect_identical(policy$policy_action, "allow_all", info = info)
  expect_identical(policy$policy_reason, reason, info = info)
  expect_identical(policy$policy_provenance, "documented", info = info)
  expect_identical(policy$policy_source, source, info = info)
}

sl_expect_rules <- function(policy, info) {
  expect_identical(policy$policy_status, "evaluated", info = info)
  expect_identical(policy$policy_action, "use_rules", info = info)
  expect_identical(policy$policy_reason, "http_200_use_rules", info = info)
}

# --- resolve_policy_v1() --------------------------------------------------

test_that("ROBO-wjgpdpcv: a fetched uncut 200 around the line", {
  for (size in c(500000L, 500001L, 511999L, 512000L, 512001L, 600000L)) {
    info <- paste("fetched", size)
    policy <- sl_resolve(sl_fetched_ev(size))
    if (size > sl_line) {
      sl_expect_open(policy, info)
    } else {
      sl_expect_rules(policy, info)
    }
  }
})

test_that("ROBO-wjgpdpcv: a ceiling cut proves the file is over the line", {
  # A ceiling cut of 512,000 bytes holds a file of at least 512,001.
  for (size in c(512000L, 524288L, 600000L)) {
    sl_expect_open(sl_resolve(sl_cut_ev(size)), paste("cut", size))
  }
  # A smaller cut cannot tell a file of at most 512,000 bytes from a larger
  # one, so it stays incomplete.
  for (size in c(500001L, 511999L)) {
    expect_identical(
      sl_resolve(sl_cut_ev(size))$policy_reason, "incomplete_evidence",
      info = paste("cut", size)
    )
  }
})

test_that("ROBO-wjgpdpcv: only a ceiling cut proves the file at the line", {
  # body_truncated with another termination_reason (a deadline-style cut)
  # says nothing of the file's length: at 512,000 bytes the file may be
  # exactly 512,000, so it stays incomplete; past that it is over the line.
  for (size in c(511999L, 512000L)) {
    expect_identical(
      sl_resolve(sl_cut_ev(size, "deadline"))$policy_reason,
      "incomplete_evidence", info = paste("deadline", size)
    )
  }
  sl_expect_open(sl_resolve(sl_cut_ev(512001L, "deadline")), "deadline 512001")
})

# The full cut matrix of design/engine-profiles.md section 7
# (ROBO-cikvvnrg): a ceiling cut of 512,000 bytes or more is over the line,
# any other cut only past 512,000; a cut 203 over the line takes the table's
# non_200_allow_all, a cut 200 the yandex size reason.
sl_cut_matrix_want <- function(reason, size, status) {
  over <- size > sl_line || (identical(reason, "ceiling") && size >= sl_line)
  if (!over) {
    return("incomplete_evidence")
  }
  if (identical(status, 200L)) sl_reason else "non_200_allow_all"
}

test_that("ROBO-cikvvnrg: the yandex cut matrix", {
  for (reason in c("ceiling", "deadline")) {
    for (size in c(511999L, 512000L, 512001L)) {
      for (status in c(200L, 203L)) {
        info <- paste(reason, size, status)
        want <- sl_cut_matrix_want(reason, size, status)
        # WRONG at base, fixed in the next commit: ceiling_cut_readable_v1()
        # lets a deadline cut of a 203 at 512,000 bytes through.
        if (identical(info, "deadline 512000 203")) {
          want <- "non_200_allow_all"
        }
        policy <- sl_resolve(sl_cut_ev(size, reason, status))
        expect_identical(policy$policy_reason, want, info = info)
      }
    }
  }
})

test_that("ROBO-cikvvnrg: ceiling_cut_readable_v1() reads the yandex line", {
  ev <- sl_cut_ev(512000L)
  expect_true(ceiling_cut_readable_v1(ev, "yandex"))
  expect_false(ceiling_cut_readable_v1(sl_cut_ev(511999L), "yandex"))
  expect_true(ceiling_cut_readable_v1(sl_cut_ev(512001L, "deadline"),
                                      "yandex"))
  # WRONG at base, fixed in the next commit: a cut at the line that is not
  # a ceiling cut does not prove the file over it.
  expect_true(ceiling_cut_readable_v1(sl_cut_ev(512000L, "deadline"),
                                      "yandex"))
  ev$termination_reason <- NULL
  expect_true(ceiling_cut_readable_v1(ev, "yandex"))
})

test_that("ROBO-wjgpdpcv: supplied and local bodies keep their rules", {
  for (kind in c("supplied", "local")) {
    for (size in c(500001L, 511999L, 512000L, 512001L, 600000L)) {
      policy <- sl_resolve(sl_given_ev(size, kind))
      expect_identical(policy$policy_action, "use_rules", info = kind)
      expect_identical(
        policy$policy_reason, "supplied_body_use_rules", info = kind
      )
    }
  }
})

test_that("ROBO-wjgpdpcv: a non-200 2xx is allow_all from the table", {
  for (ev in list(sl_fetched_ev(500001L, 203L), sl_fetched_ev(512001L, 203L),
                  sl_cut_ev(512000L, status = 203L))) {
    policy <- sl_resolve(ev)
    expect_identical(policy$policy_action, "allow_all")
    expect_identical(policy$policy_reason, "non_200_allow_all")
  }
})

test_that("ROBO-wjgpdpcv: other rulesets ignore the yandex line", {
  # bing has no documented 200 policy (policy_documentation_gap).
  table <- engine_policy_table_v1()
  for (ruleset in c("google", "bing", "rfc9309", "assumed_rfc9309")) {
    want <- table[
      table$category == "status_200" & table$ruleset == ruleset, ,
      drop = FALSE
    ]$policy_reason[[1L]]
    for (size in c(500001L, 512000L, 512001L)) {
      expect_identical(sl_resolve(sl_fetched_ev(size), ruleset)$policy_reason,
                       want, info = paste(ruleset, size))
    }
  }
})

test_that("ROBO-wjgpdpcv: the limit and the policy revision", {
  expect_identical(policy_limit_v1("yandex"), sl_limit)
  expect_identical(policy_limit_v1("google"), 512000L)
  expect_identical(engine_policy_revisions_v1()[["yandex"]], sl_revision)
  # ROBO-wnctbqcu moved the schema to 2026-11-29.1; this line moved none.
  expect_identical(engine_schema_revision_v1(), "2026-11-29.1")
})

# --- The facade -------------------------------------------------------------

test_that("ROBO-wjgpdpcv: a fetched yandex 200 up to the line reads rules", {
  # The yandex backend reads only its own tokens.
  for (size in c(500001L, 511999L, 512000L)) {
    sl_serve(size)
    x <- robots_evaluate_url_v1(sl_url, "Yandex", "yandex", "yandex")
    info <- paste("fetched", size)
    r <- x$results
    expect_identical(x$evidence$evidence_status, "usable_body", info = info)
    expect_false(x$evidence$body_truncated, info = info)
    expect_identical(x$evidence$stored_bytes, size, info = info)
    sl_expect_rules(r, info)
    expect_identical(r$matcher_status, "evaluated", info = info)
    expect_identical(r$url_decision, "disallow", info = info)
    expect_identical(r$matcher_input_bytes, size, info = info)
    expect_identical(r$policy_body_limit_bytes, sl_limit, info = info)
    expect_identical(r$policy_ruleset_revision, sl_revision, info = info)
  }
})

test_that("ROBO-wjgpdpcv: a fetched yandex 200 over the line runs no matcher", {
  sl_serve(512001L)
  calls <- sl_forbid_matchers()
  x <- robots_evaluate_url_v1(sl_url, "bot", "yandex", "yandex")
  expect_identical(x$evidence$stored_bytes, 512001L)
  sl_expect_open(x$results, "fetched 512001")
  expect_identical(x$results$matcher_status, "not_needed")
  expect_identical(x$results$url_decision, "allow")
  expect_identical(x$results$reason, "policy_allow_all")
  expect_identical(c(calls$google, calls$yandex, calls$bing), c(0L, 0L, 0L))
})

test_that("ROBO-wjgpdpcv: other readers are unchanged at the line", {
  sl_serve(512000L)
  x <- robots_evaluate_url_v1(
    rep(sl_url, 2L), "bot", c("google", "bing"), c("google", "bing")
  )
  expect_identical(
    x$results$policy_reason, c("http_200_use_rules", "policy_documentation_gap")
  )
  expect_identical(x$results$url_decision, c("disallow", NA_character_))
  expect_identical(x$results$policy_body_limit_bytes, c(512000L, NA_integer_))

  # ChatGPT-User ignores the `*` group, so the google matcher allows.
  sl_serve(500001L)
  chatgpt <- robots_evaluate_url_v1(sl_url, reader = "chatgpt")
  expect_identical(chatgpt$results$robots_policy_ruleset, "google")
  expect_identical(chatgpt$results$policy_action, "use_rules")
  expect_identical(chatgpt$results$matcher_status, "evaluated")
  expect_identical(chatgpt$results$reason, "default_allow")
  claude <- suppressWarnings(
    robots_evaluate_url_v1(sl_url, reader = "claude")
  )
  expect_identical(claude$results$policy_action, "disallow_all")
  expect_identical(
    claude$results$policy_reason, "claude_file_over_500000_bytes"
  )
  expect_identical(claude$results$policy_body_limit_bytes, 500000L)
})
