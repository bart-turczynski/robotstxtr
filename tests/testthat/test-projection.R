# ADR 0002 sections 6 and 7. A primary row retains everything except
# the two comparison fields, including raw list columns and all notes.
primary_rows <- function(...) {
  evaluate_supplied_v1(..., decision_only = TRUE)
}

expect_primary_rows <- function(full, primary) {
  comparison <- c("preprocessing_disagreement", "disagreement_clients")
  expect_true(all(comparison %in% names(full)))
  expect_identical(primary, full[setdiff(names(full), comparison)])
}

check_projection <- function(...) {
  full <- robots_evaluate_text_v1(...)$results
  primary <- primary_rows(...)
  expect_primary_rows(full, primary)
  primary
}

test_that("only full evaluations compute the other target and match it", {
  calls <- new.env()
  observe <- function(name, f) {
    force(f)
    function(...) {
      calls[[name]] <- calls[[name]] + 1L
      f(...)
    }
  }
  local_mocked_bindings(
    rfc3986_matcher_urls_v1 = observe("rfc", rfc3986_matcher_urls_v1),
    whatwg_matcher_urls_v1 = observe("web", whatwg_matcher_urls_v1),
    url_disagreement_v1 = observe("compare", url_disagreement_v1),
    decide_urls_v1 = observe("again", decide_urls_v1)
  )
  # RFC 3986 section 5.2.4 keeps the encoded dots. WHATWG removes them.
  body <- "User-agent: *\nDisallow: /secret\n"
  urls <- rep("https://example.com/pub/%2e%2e/secret", 2L)
  for (web in c(FALSE, TRUE)) {
    args <- list(body, urls, "bot", reader = "google")
    if (web) args$url_steps <- "whatwg_serialize"
    calls$rfc <- calls$web <- calls$compare <- calls$again <- 0L
    primary <- do.call(primary_rows, args)
    expect_identical(c(calls$rfc, calls$web, calls$compare, calls$again),
                     if (web) c(0L, 1L, 0L, 0L) else c(1L, 0L, 0L, 0L))
    calls$rfc <- calls$web <- 0L
    full <- do.call(robots_evaluate_text_v1, args)$results
    expect_identical(c(calls$rfc, calls$web, calls$compare, calls$again),
                     rep(1L, 4L))
    expect_identical(full$preprocessing_disagreement, c(TRUE, TRUE))
    expect_primary_rows(full, primary)
  }
})

test_that("the supplied compliance cases keep decisions and their basis", {
  skip_if_not_installed("jsonlite")
  ids <- c(
    "stacked-agents-crawl-delay-bingbot", "query-slash-claude-encodes",
    "dot-segments-none", "nul-inside-rule-bingbot",
    "escaped-dot-segment-whatwg-vs-rfc3986",
    "escaped-dot-segment-rfc3986-stays-open",
    "claude-limit-500000-supplied", "google-window-lf-at-512001-supplied"
  )
  cases <- Filter(function(x) x$id %in% ids, spec_read_cases())
  expect_length(cases, length(ids))
  for (case in cases) {
    for (engine in names(case$expect)) {
      args <- c(list(spec_body(case), case$target),
                spec_engine_args(case, engine))
      row <- spec_quiet_refusal(do.call(check_projection, args))
      got <- list(decision = spec_row_decision(row), basis = row$reason)
      expect_identical(spec_expectation_mismatches(
        paste(case$id, engine), case$expect[[engine]], got
      ), character())
    }
  }
})

test_that("mixed rows keep their order, target limits and non-decisions", {
  # ADR 0002 caps comparison at 2048 bytes. Bing refuses request targets
  # over 65536 bytes. Neither limit changes the other rows in the batch.
  prefix <- "https://example.com/"
  at <- paste0(prefix, strrep("a", 2048L - nchar(prefix)))
  urls <- c(at, paste0(at, "a"), "", NA_character_, "/bad", at,
            paste0(prefix, strrep("a", 65536L)), "https://[bad/x")
  engines <- c("google", "bing", "yandex", "bing", "bing", "rfc9309",
               "bing", "google")
  tokens <- c("Googlebot", "bingbot", "bot", "bot", "bot", "bad token",
              "adidxbot", "bot")
  row <- check_projection("User-agent: *\ngarbage\nDisallow: /a\n",
                          urls, tokens, engines, engines, source_id = "batch")
  expect_identical(row$url, urls)
  expect_true(all(is.na(row$url_decision[3:7])))
  expect_identical(row$reason[7L], "request_target_limit_exceeded")
})

test_that("agent and custom URL readings retain primary notes and groups", {
  body <- "User-agent: OAI-SearchBot\nDisallow: /x\n"
  urls <- c("https://example.com/x/?q=/", "/x/%2e/y", "/a/..//b")
  for (reader in c("chatgpt", "claude", "gemini")) {
    check_projection(body, urls, reader = reader)
    check_projection(body, urls, reader = reader,
                     url_steps = c("uppercase_escapes", "encode_query_slash"))
  }
  check_projection(body, urls, "bot", reader = "google",
                   url_normalization = "whatwg")
})

test_that("Claude's whole-host refusal keeps the same warning and rows", {
  body <- rep(as.raw(0x20), 500001L)
  urls <- rep("https://example.com/x", 2L)
  tokens <- c("Claude-User", "other")
  full_warning <- expect_warning(
    full <- robots_evaluate_text_v1(body, urls, tokens, reader = "claude"),
    class = "robotstxtr_claude_host_refused"
  )
  primary_warning <- expect_warning(
    primary <- primary_rows(body, urls, tokens, reader = "claude"),
    class = "robotstxtr_claude_host_refused"
  )
  expect_identical(conditionMessage(primary_warning),
                   conditionMessage(full_warning))
  expect_primary_rows(full$results, primary)
  expect_identical(primary$reason, rep("policy_disallow_all", 2L))
})

test_that("explicit defaults still conflict with readers and recipes", {
  conflicts <- list(list(reader = "claude"),
                    list(reader = "google", url_steps = "uppercase_escapes"))
  for (extra in conflicts) {
    args <- c(list("User-agent: *\n", "https://example.com/",
                   url_normalization = "rfc3986"), extra)
    full <- expect_error(do.call(robots_evaluate_text_v1, args),
                         class = "robotstxtr_reader_conflict")
    primary <- expect_error(do.call(primary_rows, args),
                            class = "robotstxtr_reader_conflict")
    expect_identical(conditionMessage(primary), conditionMessage(full))
  }
})
