# What robots_fetch(), allowed_by_robots_url() and robots_evaluate_url_v1()
# publish for one HTTP exchange: the status taxonomy (RFC 9309 section 2.3.1,
# RFC 9110 section 15), transport failures, the body bytes, the `max_bytes`
# ceiling (RFC 9309 section 2.5), one request per origin, and the argument
# checks. Responses are scripted at the ssrfr boundary (helper-fake-ssrfr.R);
# test-fetch-wire.R holds the fake to what a real server does. Redirects are
# in test-redirect-policy.R, refusals in test-safety-policy.R.

skip_on_cran()

hc_rules <- "user-agent: *\ndisallow: /private\n"

hc_evaluate <- function(url, ...) {
  robots_evaluate_url_v1(url, "Googlebot", "google", "google", ...)
}

# --- The status taxonomy ------------------------------------------------------

# `outcome` is the fetch row's, `evidence` the v1 evidence status, `allowed`
# and `source` the legacy decision for /private. Any 2xx but 206 is a body
# (RFC 9309 section 2.3.1.1); 206 is part of one (RFC 9110 section 15.3.7).
# 404 and 410 say there is no file, and only they are a legacy allow: the
# other 4xx, which section 2.3.1.3 lets a crawler read as allow, and the 5xx,
# which section 2.3.1.4 reads as disallow, stay undecided on that surface.
hc_statuses <- data.frame(
  status = c(199L, 200L, 203L, 204L, 206L, 299L, 401L, 403L, 404L, 408L,
             410L, 429L, 500L, 503L, 599L),
  outcome = c("http_error", "fetched", "fetched", "fetched",
              "partial_response", "fetched", "http_error", "http_error",
              "missing", "http_error", "missing", "http_error", "http_error",
              "http_error", "http_error"),
  evidence = c("http_protocol_error", "usable_body", "usable_body",
               "usable_body", "partial", "usable_body", rep("http_status", 9L)),
  stringsAsFactors = FALSE
)
hc_by_outcome <- list(
  fetched = list(allowed = FALSE, source = "rule_disallow",
                 stage = NA_character_, class = NA_character_),
  missing = list(allowed = TRUE, source = "missing_allow",
                 stage = NA_character_, class = NA_character_),
  http_error = list(allowed = NA, source = "fetch_unknown",
                    stage = "response", class = "robots_http_error"),
  partial_response = list(allowed = NA, source = "fetch_unknown",
                          stage = "response",
                          class = "robots_partial_response")
)

test_that("each final status has its outcome, evidence and decision", {
  for (i in seq_len(nrow(hc_statuses))) {
    want <- hc_statuses[i, ]
    row <- hc_by_outcome[[want$outcome]]
    info <- as.character(want$status)
    local_fake_ssrfr(fake_page(hc_rules, status = want$status))
    d <- allowed_by_robots_url("http://a/private", "examplebot")
    expect_identical(d$robots$fetch_outcome, want$outcome, info = info)
    expect_identical(d$robots$http_status, want$status, info = info)
    expect_identical(d$robots$effective_url, "http://a/robots.txt",
                     info = info)
    expect_identical(d$robots$error_stage, row$stage, info = info)
    expect_identical(d$robots$error_class, row$class, info = info)
    expect_identical(d$results$allowed, row$allowed, info = info)
    expect_identical(d$results$decision_source, row$source, info = info)

    e <- hc_evaluate("http://a/private")$evidence
    expect_identical(e$evidence_status, want$evidence, info = info)
    expect_identical(e$final_http_status, want$status, info = info)
    expect_identical(e$terminal_redirect_reason, "none", info = info)
    expect_identical(e$termination_reason, "none", info = info)

    # Only a fetched row stores a body; the others had one and drop it.
    if (want$outcome == "fetched") {
      expect_identical(d$robots$body[[1L]], charToRaw(hc_rules), info = info)
      expect_identical(d$robots$body_size, nchar(hc_rules), info = info)
      expect_true(e$body_present, info = info)
    } else {
      expect_null(d$robots$body[[1L]], info = info)
      expect_identical(d$robots$body_size, NA_integer_, info = info)
      expect_false(e$body_present, info = info)
    }
  }
})

# --- Transport failures -------------------------------------------------------

# Every failure cause ssrfr publishes, by hand. A cause it adds fails the
# first expectation until someone says what it means here.
hc_causes <- c(
  "unresolvable" = "network_error", "pin-mismatch" = "network_error",
  "connect-failed" = "network_error", "protocol-error" = "network_error",
  "response-too-large" = "network_error", "tls-failed" = "tls_error",
  "timeout" = "timeout"
)

# The causes that name a limit or check of our own, not the network's doing.
hc_own_causes <- c("pin-mismatch", "response-too-large")

test_that("each transport failure is classified and decides nothing", {
  expect_setequal(names(hc_causes), ssrfr::ssrf_vocabulary("causes")$cause)
  for (cause in names(hc_causes)) {
    kind <- hc_causes[[cause]]
    class <- if (cause %in% hc_own_causes) "client_limit" else kind
    local_fake_ssrfr(function(req) fake_failure(cause, check = "header"))
    d <- allowed_by_robots_url("http://a/private", "examplebot")
    expect_identical(d$robots$fetch_outcome, kind, info = cause)
    expect_identical(d$robots$error_stage, "request", info = cause)
    expect_identical(d$robots$error_class, paste0("robots_", class),
                     info = cause)
    expect_identical(d$robots$http_status, NA_integer_, info = cause)
    expect_identical(d$robots$effective_url, NA_character_, info = cause)
    expect_null(d$robots$body[[1L]], info = cause)
    expect_identical(d$results$allowed, NA, info = cause)
    expect_identical(d$results$decision_source, "fetch_unknown", info = cause)

    x <- hc_evaluate("http://a/private")
    expect_identical(x$evidence$evidence_status, "transport_fail",
                     info = cause)
    expect_identical(x$evidence$transport_error_kind, kind, info = cause)
    expect_identical(x$evidence$safety_block_reason, NA_character_,
                     info = cause)
    expect_identical(x$results$url_decision, NA_character_, info = cause)
  }
})

# What Google's robots.txt page, changed on 2 December 2026, says of a file it
# can't fetch (design/engine-profiles.md, section 4): 429 as 5xx, and a network
# failure without a cached copy (#139). Each row is a failure, the provenance
# of its `google` cell and the words of the validator's message.
hc_google_failures <- list(
  list(cause = "unresolvable", check = NULL, tier = "documented",
       says = "network"),
  list(cause = "connect-failed", check = NULL, tier = "documented",
       says = "network"),
  list(cause = "timeout", check = "total", tier = "documented",
       says = "network"),
  # A connection that breaks off inside the body.
  list(cause = "protocol-error", check = "transport", tier = "documented",
       says = "network"),
  # The page doesn't name a TLS failure.
  list(cause = "tls-failed", check = NULL, tier = "inferred", says = "tls"),
  # Our own limits: Google may well read such a file.
  list(cause = "response-too-large", check = "header",
       tier = "application_choice", says = "own"),
  list(cause = "response-too-large", check = "compressed-bytes",
       tier = "application_choice", says = "own"),
  list(cause = "protocol-error", check = "content-coding",
       tier = "application_choice", says = "own"),
  list(cause = "protocol-error", check = "unpack-error",
       tier = "application_choice", says = "own"),
  list(cause = "pin-mismatch", check = NULL,
       tier = "application_choice", says = "own")
)

test_that("the google ruleset tells apart whose failure it was", {
  for (row in hc_google_failures) {
    info <- paste(row$cause, row$check)
    local_fake_ssrfr(function(req) fake_failure(row$cause, check = row$check))
    x <- hc_evaluate("http://a/private")$results
    expect_identical(x$policy_status, "context_required", info = info)
    expect_identical(x$policy_action, NA_character_, info = info)
    expect_identical(x$policy_provenance, row$tier, info = info)
    expect_identical(x$url_decision, NA_character_, info = info)

    d <- robots_validate_url("http://a/private")$diagnostics
    expect_identical(d$code, "acquisition_transport_failed", info = info)
    google <- sub(";.*$", "", sub("^.*Google: ", "", d$message))
    # No network failure makes Google fall back to a cached copy.
    expect_no_match(d$message, "use its last cached copy", fixed = TRUE,
                    info = info)
    if (row$says == "own") {
      expect_match(d$message, "of robotstxtr's own", fixed = TRUE, info = info)
      expect_no_match(d$message, "Google:", fixed = TRUE, info = info)
    } else {
      expect_match(google, "generally stops crawling until the problem is",
                   fixed = TRUE, info = info)
      expect_match(google, "without using a cached copy", fixed = TRUE,
                   info = info)
      expect_identical(grepl("inferred", google, fixed = TRUE),
                       row$says == "tls", info = info)
    }
  }
})

test_that("Google reads a 429 as it reads a 5xx", {
  said <- list()
  for (status in c(429L, 500L, 503L)) {
    local_fake_ssrfr(function(req) fake_response(status, url = req$url))
    x <- hc_evaluate("http://a/private")$results
    expect_identical(x$policy_status, "context_required", info = status)
    expect_identical(x$policy_provenance, "documented", info = status)
    expect_identical(x$reason, "crawler_lifecycle_context_required",
                     info = status)
    said[[as.character(status)]] <- sub(
      "^HTTP [0-9]+: ", "",
      robots_validate_url("http://a/private")$diagnostics$message
    )
  }
  # Yandex reads all three as no restrictions, and Bing documents none.
  expect_identical(said[["429"]], said[["503"]])
  expect_identical(said[["500"]], said[["503"]])
  expect_match(said[["429"]], "use its last cached copy", fixed = TRUE)
})

test_that("an address no public crawler reaches is read as a DNS failure", {
  local_no_fetch()
  x <- hc_evaluate("http://127.0.0.1/private", safety_level = "crawler")
  expect_identical(x$evidence$evidence_status, "unreachable_local")
  expect_identical(x$results$policy_provenance, "documented")
  d <- robots_validate_url("http://127.0.0.1/private",
                           safety_level = "crawler")$diagnostics
  expect_match(d$message, "without using a cached copy", fixed = TRUE)
})

test_that("an unknown failure, or a misused ssrfr, is an error", {
  # Neither may pass for a result: there is no outcome to give it.
  local_fake_ssrfr(function(req) fake_failure("no-such-cause"))
  expect_error(robots_fetch("http://a/"),
               class = "robotstxtr_acquisition_invariant")
  local_fake_ssrfr(function(req) {
    structure(list(), class = c("unheard_of", "ssrfr_outcome"))
  })
  expect_error(robots_fetch("http://a/"),
               class = "robotstxtr_acquisition_invariant")
  local_fake_ssrfr(function(req) {
    stop(structure(
      class = c("ssrfr_error_invalid_from", "ssrfr_error", "error",
                "condition"),
      list(message = "bad binding", call = NULL)
    ))
  })
  expect_error(robots_fetch("http://a/"),
               class = "robotstxtr_acquisition_error")
})

# --- Body bytes ---------------------------------------------------------------

test_that("the stored body is the response's bytes, unchanged", {
  bodies <- list(
    empty = raw(0),
    nul = as.raw(c(0x41, 0x00, 0x0a)),
    invalid_utf8 = as.raw(c(0xff, 0xfe, 0x0a)),
    crlf_no_final_newline = charToRaw("user-agent: *\r\ndisallow: /x")
  )
  for (name in names(bodies)) {
    local_fake_ssrfr(fake_page(bodies[[name]]))
    x <- robots_fetch("http://a/")$robots
    expect_identical(x$fetch_outcome, "fetched", info = name)
    expect_identical(x$body[[1L]], bodies[[name]], info = name)
    expect_identical(x$body_size, length(bodies[[name]]), info = name)
  }
})

test_that("a body over max_bytes is its first max_bytes bytes", {
  # RFC 9309 section 2.5 lets a crawler read a prefix; the evidence says so.
  body <- charToRaw(strrep("disallow: /a\n", 10L))
  local_fake_ssrfr(fake_page(body))
  at <- robots_fetch("http://a/", max_bytes = 130L)$robots
  expect_false(at$body_truncated)
  expect_identical(at$body[[1L]], body)

  over <- robots_fetch("http://a/", max_bytes = 129L)$robots
  expect_identical(over$fetch_outcome, "fetched")
  expect_identical(over$http_status, 200L)
  expect_true(over$body_truncated)
  expect_identical(over$body[[1L]], body[1:129])
  expect_identical(over$max_bytes, 129L)

  e <- hc_evaluate("http://a/", max_bytes = 129L)$evidence
  expect_identical(e$evidence_status, "incomplete")
  expect_identical(e$termination_reason, "ceiling")
  expect_identical(e$stored_bytes, 129L)
  expect_identical(e$observed_bytes, 130L)
})

test_that("a rule cut by max_bytes is not read as a shorter rule", {
  # 34 bytes end inside "Disallow: /private/": "Disallow: /pri" would block
  # /prices, and "Disallow: /" the whole site.
  body <- "User-agent: *\nAllow: /\nDisallow: /private/\n"
  local_fake_ssrfr(fake_page(body))
  for (cut in c(34L, 37L)) {
    d <- allowed_by_robots_url(c("http://a/prices", "http://a/private/x"),
                               "examplebot", max_bytes = cut)
    expect_true(d$robots$body_truncated, info = cut)
    expect_identical(d$results$allowed, c(TRUE, TRUE), info = cut)
    expect_identical(d$results$matched_line, c(2L, 2L), info = cut)
  }
  whole <- allowed_by_robots_url("http://a/private/x", "examplebot")
  expect_false(whole$results$allowed)
})

test_that("an error status over max_bytes keeps its status", {
  # Its body is never read, so its size changes nothing.
  for (status in c(403L, 404L, 410L, 503L)) {
    small <- hc_statuses$outcome[hc_statuses$status == status]
    local_fake_ssrfr(fake_page(strrep("x", 2000L), status = status))
    x <- robots_fetch("http://a/", max_bytes = 1000L)$robots
    expect_identical(x$fetch_outcome, small, info = status)
    expect_identical(x$http_status, status, info = status)
    expect_identical(x$effective_url, "http://a/robots.txt", info = status)
    expect_false(x$body_truncated, info = status)
  }
})

# What ssrfr says of a body that it could not unpack, or that was too large as
# sent: the cause and the check.
hc_unreadable <- data.frame(
  cause = c("protocol-error", "protocol-error", "response-too-large"),
  check = c("content-coding", "unpack-error", "compressed-bytes"),
  stringsAsFactors = FALSE
)

test_that("an error status keeps its status when its body cannot be read", {
  # A 404 taken for an unreachable host would keep a crawler out of a site
  # that lets it in (RFC 9309 sections 2.3.1.3 and 2.3.1.4).
  for (status in c(403L, 404L, 410L, 503L)) {
    local_fake_ssrfr(fake_page("x", status = status))
    plain <- allowed_by_robots_url("http://a/private", "examplebot")
    expect_identical(plain$robots$http_status, status, info = status)
    for (i in seq_len(nrow(hc_unreadable))) {
      row <- hc_unreadable[i, ]
      local_fake_ssrfr(function(req) {
        fake_failure(row$cause, check = row$check, status = status)
      })
      d <- allowed_by_robots_url("http://a/private", "examplebot")
      info <- paste(status, row$check)
      expect_identical(d$robots, plain$robots, info = info)
      expect_identical(d$results, plain$results, info = info)
    }
  }
})

test_that("a body that cannot be read is an error under any other status", {
  # 200 needs its body. A redirect has no Location here to follow. An ssrfr
  # that records no status for these failures leaves nothing to classify, and
  # a header it refused says nothing that can be trusted.
  unread <- function(cause, ...) {
    local_fake_ssrfr(function(req) fake_failure(cause, ...))
    x <- robots_fetch("http://a/")$robots
    expect_identical(x$fetch_outcome, "network_error")
    expect_identical(x$http_status, NA_integer_)
    expect_null(x$body[[1L]])
  }
  for (i in seq_len(nrow(hc_unreadable))) {
    row <- hc_unreadable[i, ]
    unread(row$cause, check = row$check, status = 200L)
    unread(row$cause, check = row$check, status = 302L)
    unread(row$cause, check = row$check)
  }
  unread("response-too-large", check = "header", status = 404L)
  unread("protocol-error", check = "location", status = 404L)
})

test_that("a redirect over max_bytes is body_too_large, not followed", {
  router <- fake_router(list(
    "http://a/robots.txt" = function(req) {
      fake_response(302L, headers = list(Location = "/next"),
                    body = strrep("x", 100L))
    }
  ))
  local_fake_ssrfr(router$handler)
  x <- robots_fetch("http://a/", max_bytes = 50L)$robots
  expect_identical(x$fetch_outcome, "body_too_large")
  expect_identical(x$error_class, "robots_body_too_large")
  expect_identical(x$error_stage, "response")
  expect_identical(x$http_status, 302L)
  expect_null(x$body[[1L]])
  e <- hc_evaluate("http://a/", max_bytes = 50L)$evidence
  expect_identical(e$evidence_status, "incomplete")
  expect_identical(e$observed_bytes, 100L)
  expect_identical(e$stored_bytes, 0L)
  expect_identical(router$seen$urls, rep("http://a/robots.txt", 2L))
})

# --- One request per origin, rows in input order ------------------------------

test_that("a mixed batch keeps every row in place", {
  # Four origins in first-occurrence order, two bad inputs, one shared
  # origin. Each row's values differ, so a swap or a drop shows.
  router <- fake_router(list(
    "http://a/robots.txt" = fake_page("user-agent: *\ndisallow: /\n"),
    "http://b/robots.txt" = fake_page(status = 404L),
    "http://c/robots.txt" = function(req) fake_failure("timeout"),
    "https://a/robots.txt" = fake_page("user-agent: *\nallow: /\n")
  ))
  local_fake_ssrfr(router$handler)
  url <- c("http://a/1", "not-a-url", "http://b/2", "http://A:80/3", NA,
           "http://c/4", "https://a/5")
  x <- robots_fetch(url)
  expect_identical(router$seen$urls, c(
    "http://a/robots.txt", "http://b/robots.txt", "http://c/robots.txt",
    "https://a/robots.txt"
  ))
  expect_identical(x$robots$robots_url, router$seen$urls)
  expect_identical(x$robots$source_id, sprintf("robots_%d", 1:4))
  expect_identical(x$map$input_id, 1:7)
  expect_identical(x$map$url, url)
  expect_identical(x$map$source_id, c(
    "robots_1", NA, "robots_2", "robots_1", NA, "robots_3", "robots_4"
  ))
  expect_identical(x$map$fetch_outcome, c(
    "fetched", "input_invalid", "missing", "fetched", "input_invalid",
    "timeout", "fetched"
  ))
  expect_identical(x$map$http_status, c(200L, NA, 404L, 200L, NA, NA, 200L))
  expect_identical(x$map$error_class, c(
    NA, "robots_invalid_url", NA, NA, "robots_invalid_url", "robots_timeout",
    NA
  ))

  d <- allowed_by_robots_url(url, "examplebot")
  expect_identical(d$results$url, url)
  expect_identical(d$results$allowed, c(FALSE, NA, TRUE, FALSE, NA, NA, TRUE))
  expect_identical(d$results$decision_source, c(
    "rule_disallow", "input_unknown", "missing_allow", "rule_disallow",
    "input_unknown", "fetch_unknown", "rule_allow"
  ))
  e <- hc_evaluate(url)$results
  expect_identical(e$url_decision, c(
    "disallow", NA, "allow", "disallow", NA, NA, "allow"
  ))
})

test_that("nothing is cached between calls", {
  router <- fake_router(list("http://a/robots.txt" = fake_page()))
  local_fake_ssrfr(router$handler)
  robots_fetch("http://a/x")
  robots_fetch("http://a/x")
  expect_length(router$seen$urls, 2L)
})

# --- The schema ---------------------------------------------------------------

hc_map_types <- c(
  input_id = "integer", url = "character", source_id = "character",
  robots_url = "character", http_status = "integer",
  fetch_outcome = "character", error_stage = "character",
  error_class = "character", error_message = "character"
)
hc_robots_types <- c(
  source_id = "character", source_type = "character",
  robots_url = "character", effective_url = "character",
  http_status = "integer", fetch_outcome = "character",
  redirect_count = "integer", body_size = "integer", timeout = "double",
  max_bytes = "integer", error_stage = "character",
  error_class = "character", error_message = "character",
  retry_after = "character", retry_after_seconds = "double",
  content_type = "character", content_flag = "character",
  content_encoding = "character", cache_control = "character",
  age = "character", date = "character", expires = "character",
  etag = "character", last_modified = "character", vary = "character",
  body_truncated = "logical", terminal_redirect_reason = "character",
  safety_block_reason = "character", redirect_limit = "integer",
  connect_timeout = "double", redirect_hops = "list", body = "list"
)

hc_evidence_types <- c(
  source_id = "character", source_kind = "character",
  requested_url = "character", effective_url = "character",
  redirect_count = "integer", terminal_redirect_reason = "character",
  final_http_status = "integer", location_header = "character",
  body_present = "logical", observed_bytes = "integer",
  stored_bytes = "integer", body_truncated = "logical",
  transport_error_kind = "character", safety_block_reason = "character",
  termination_reason = "character", evidence_status = "character",
  http_user_agent = "character", acquisition_timeout_seconds = "double",
  acquisition_connect_timeout_seconds = "double",
  acquisition_max_bytes = "integer", redirect_limit = "integer",
  safety_level = "character", https_downgrade_guard = "logical",
  legacy_fetch_outcome = "character", legacy_http_status = "integer",
  error_stage = "character", error_class = "character",
  error_message = "character",
  fetch_allow_ranges = "list", redirect_hops = "list", body = "list"
)

test_that("the v1 evidence has one schema, fetched, failed or empty", {
  local_fake_ssrfr(fake_router(list(
    "http://a/robots.txt" = fake_page(),
    "http://b/robots.txt" = function(req) fake_failure("timeout")
  ))$handler)
  for (url in list("http://a/", "http://b/", "http://127.0.0.1/",
                   "not-a-url")) {
    e <- hc_evaluate(url)$evidence
    expect_identical(vapply(e, typeof, character(1L)), hc_evidence_types,
                     info = url)
  }
})

test_that("every robots frame has one schema, whatever the outcome", {
  types <- function(frame) vapply(frame, typeof, character(1L))
  local_fake_ssrfr(fake_router(list(
    "http://a/robots.txt" = fake_page(),
    "http://b/robots.txt" = function(req) fake_failure("timeout")
  ))$handler)
  fetched <- robots_fetch(c("http://a/", "http://b/", "http://127.0.0.1/"))
  empty <- robots_fetch(character())
  expect_s3_class(fetched, "robots_fetches", exact = TRUE)
  expect_named(fetched, c("map", "robots"))
  expect_identical(types(fetched$map), hc_map_types)
  expect_identical(types(empty$map), hc_map_types)
  expect_identical(nrow(empty$map), 0L)
  expect_identical(nrow(empty$robots), 0L)

  v1 <- hc_evaluate("http://a/")
  frames <- list(
    fetched = fetched$robots,
    empty = empty$robots,
    url = allowed_by_robots_url("http://a/", "examplebot")$robots,
    text = allowed_by_robots_text(hc_rules, "http://a/", "examplebot")$robots,
    legacy = as_legacy_robots_decisions_v1(v1)$robots
  )
  for (name in names(frames)) {
    expect_identical(types(frames[[name]]), hc_robots_types, info = name)
  }
  expect_identical(fetched$robots$source_type, rep("fetched", 3L))
  expect_identical(fetched$robots$max_bytes, rep(524288L, 3L))
  expect_identical(fetched$robots$timeout, rep(10, 3L))
  # The legacy decision path reads Google's 512,000-byte window.
  expect_identical(frames$url$max_bytes, 512000L)
})

# --- Arguments ----------------------------------------------------------------

hc_calls <- list(
  robots_fetch = function(...) robots_fetch("http://a/x", ...),
  robots_validate_url = function(...) robots_validate_url("http://a/x", ...),
  allowed_by_robots_url = function(...) {
    allowed_by_robots_url("http://a/x", "examplebot", ...)
  },
  robots_evaluate_url_v1 = function(...) hc_evaluate("http://a/x", ...)
)

test_that("every entry point checks the fetch controls before any request", {
  local_no_hop()
  bad <- list(
    timeout = list(-1, 0, c(1, 2), Inf, NA_real_, "10", NULL),
    max_bytes = list(0, -1, 0.5, 100.25, c(1, 2), NA_integer_, Inf, "1000",
                     .Machine$integer.max + 1, NULL),
    # A field value may hold no control byte and no outer white space
    # (RFC 9110 section 5.5): CR LF would add a header of the caller's.
    fetch_user_agent = list("", NA_character_, c("a", "b"), 1,
                            "bot\r\nX-Injected: 1", "bot\n", " bot", "bot\t",
                            "a\001b"),
    safety_level = list("lax", "STRICT", NA_character_,
                        c("strict", "strict"), character(), 1, NULL, TRUE)
  )
  for (entry in names(hc_calls)) {
    for (arg in names(bad)) {
      for (value in bad[[arg]]) {
        expect_error(
          do.call(hc_calls[[entry]], stats::setNames(list(value), arg)),
          class = paste0("robotstxtr_invalid_", arg),
          info = paste(entry, arg, deparse1(value))
        )
      }
    }
  }
  expect_error(robots_fetch(123), class = "robotstxtr_invalid_url_type")
  expect_error(robots_validate_url(123), class = "robotstxtr_invalid_url_type")
})

test_that("a whole-number double is a max_bytes", {
  local_fake_ssrfr(fake_page())
  expect_identical(robots_fetch("http://a/", max_bytes = 1e5)$robots$max_bytes,
                   100000L)
})

test_that("the chain's policy carries the caller's controls", {
  # Seen where production hands the policy to ssrfr. `timeout` is whole
  # seconds, rounded up, and a connection attempt never outlasts it. The
  # header limits let a 20 KB, 150-field response through.
  seen <- new.env(parent = emptyenv())
  testthat::local_mocked_bindings(
    acquire_prepare_hop = function(url, policy, request = NULL, from = NULL) {
      seen$policy <- policy
      fake_refusal("private")
    },
    .package = "robotstxtr"
  )
  robots_fetch("http://a/", timeout = 2.5, max_bytes = 4096L,
               fetch_user_agent = "my-crawler/9 (+https://example.com)")
  expect_equal(seen$policy$total_timeout, 3)
  expect_equal(seen$policy$connect_timeout, 3)
  expect_equal(seen$policy$max_response_size, 4096)
  expect_identical(seen$policy$user_agent,
                   "my-crawler/9 (+https://example.com)")
  expect_equal(seen$policy$max_header_bytes, 65536)
  expect_equal(seen$policy$max_header_fields, 256)
  robots_fetch("http://a/")
  expect_equal(seen$policy$total_timeout, 10)
  expect_equal(seen$policy$connect_timeout, 3)
  robots_fetch("http://a/", timeout = 0.2)
  expect_equal(seen$policy$total_timeout, 1)
  expect_equal(seen$policy$connect_timeout, 1)
})

test_that("origin host folding handles IDNA, full stops, and split readings", {
  state <- new.env(parent = emptyenv())
  state$seen <- character()
  local_fake_ssrfr(function(req) {
    state$seen <- c(state$seen, req$url)
    fake_response(200L, url = req$url, body = "User-agent: *\nAllow: /\n")
  })

  # Case-folded Unicode host and ideographic full stop U+3002 deduplicate.
  res <- robots_fetch(c(
    "https://B\u00dcCHER.example/a",
    "https://b\u00fccher.example/b",
    "https://example\u3002test/c"
  ))
  expect_identical(res$map$source_id[[1L]], res$map$source_id[[2L]])
  expect_false(is.na(res$map$source_id[[1L]]))
  expect_identical(res$robots$fetch_outcome, c("fetched", "fetched"))
  expect_length(state$seen, 2L)

  # Fullwidth delimiter in host or RFC 3986 / WHATWG split readings are refused.
  bad <- robots_fetch(c(
    "https://evil.com\uff0fgood.com/x",
    "https://example.com\t/x",
    "https://example.com\\x",
    "https://a;b.example.com/x"
  ))
  expect_true(is.na(bad$map$source_id[[1L]]))
  expect_false(is.na(bad$map$error_message[[1L]]))
})

test_that("a header value that is not valid UTF-8 can be written out (#147)", {
  # As ?robots_fetch says under "Header values".
  odd <- "text/plain\xff"
  Encoding(odd) <- "bytes"
  local_fake_ssrfr(function(req) {
    type <- if (grepl("odd", req$url, fixed = TRUE)) odd else "text/plain"
    fake_response(200L, headers = c("Content-Type" = type), body = "")
  })
  x <- robots_fetch(c("https://odd.test/", "https://plain.test/"))
  expect_identical(charToRaw(x$robots$content_type[[1L]]), charToRaw(odd))
  plain <- iconv(x$robots$content_type, "UTF-8", "UTF-8", sub = "byte")
  expect_identical(plain, c("text/plain<ff>", "text/plain"))
  expect_match(capture.output(write.csv(data.frame(plain))), "<ff>",
               fixed = TRUE, all = FALSE)
})
