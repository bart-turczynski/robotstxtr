# Gemini's user fetcher (ROBO-vawdllds): GoogleAgent-URLContext, bound by a
# `Google-Extended` group, else `*` (agent-view-research rendering/google.md,
# "Which robots.txt group binds Gemini's fetcher", and
# access-and-blocklists/robots-bindings/bindings.tsv's gemini rows).
#
# Every body is synthetic, on example.com, rebuilt from the probe shapes the
# record names (rl266, rl124, rl279 to rl282, rl96, and news-ai-access's
# own-site file of 2026-11-20); the lab files are not in this repository.

gm_url <- c("https://example.com/dc/x", "https://example.com/ok/x")

# The probe shapes, each with `Disallow: /dc/` in the group under test.
gm_shapes <- list(
  a = "User-agent: Google-Extended\nDisallow: /dc/\n",
  b = "User-agent: *\nDisallow: /dc/\n",
  c = "User-agent: GoogleAgent-URLContext\nDisallow: /dc/\n",
  d = "User-agent: Google-Agent\nDisallow: /dc/\n",
  e = "User-agent: Google\nDisallow: /dc/\n",
  f = "User-agent: google-extended\nDisallow: /dc/\n",
  g = paste0(
    "User-agent: GoogleAgent-URLContext\nDisallow: /ok/\n\n",
    "User-agent: Google-Extended\nDisallow: /dc/\n"
  ),
  h = "User-agent: OAI-SearchBot\nUser-agent: Claude-User\nDisallow: /dc/\n"
)

# What the plain google reading of the `Google-Extended` token gives on
# each shape: the decision on `/dc/x` and `/ok/x`, and the group that
# decided. `*` is the group token where no group names the token, a `*`
# group or not (exact_else_wildcard).
gm_expected <- list(
  a = list(c("disallow", "allow"), "Google-Extended"),
  b = list(c("disallow", "allow"), "*"),
  c = list(c("allow", "allow"), "*"),
  d = list(c("allow", "allow"), "*"),
  e = list(c("allow", "allow"), "*"),
  f = list(c("disallow", "allow"), "Google-Extended"),
  g = list(c("disallow", "allow"), "Google-Extended"),
  h = list(c("allow", "allow"), "*")
)

gm_google <- function(body, url = gm_url) {
  robots_evaluate_text_v1(
    body, url, "Google-Extended", "google", "google",
    url_normalization = "none"
  )$results
}

gm_gemini <- function(body, url = gm_url, ...) {
  robots_evaluate_text_v1(body, url, ..., reader = "gemini")$results
}

# The deciding columns the gemini reader must share with the plain google
# reading of Google-Extended.
gm_deciding <- c("url_decision", "reason", "matched_line",
                 "matched_rule_type", "matched_rule_value", "group_token")

gm_n9 <- paste(
  "GoogleAgent-URLContext was observed obeying a `Google-Extended` group",
  "(in any case, and beside a group naming itself) and `*` in a file",
  "naming no other crawler, and not obeying a group naming only",
  "OAI-SearchBot and Claude-User, or a lone GoogleAgent-URLContext,",
  "Google-Agent or Google group (the Gemini API only), in a file with no",
  "`*` group (2026-11-20, 2026-12-08 and 2026-12-09), and was not",
  "observed with a group naming another crawler, nor with one of those or",
  "a `Google-Extended` group beside a `*` group: that such a group does",
  "not bind it, and that a `Google-Extended` group binds it over a `*`",
  "group, are inferred"
)

gm_source <- "agent-view-research:rendering/google.md"

test_that("the plain google reading of Google-Extended on the probe shapes", {
  for (k in names(gm_shapes)) {
    r <- gm_google(gm_shapes[[k]])
    expect_identical(r$url_decision, gm_expected[[k]][[1L]], info = k)
    expect_identical(r$group_token, rep(gm_expected[[k]][[2L]], 2L),
                     info = k)
    expect_identical(r$group_selection, rep("exact_else_wildcard", 2L),
                     info = k)
  }
})

test_that("gemini reads each probe shape as Google-Extended, observed", {
  for (k in names(gm_shapes)) {
    r <- gm_gemini(gm_shapes[[k]])
    google <- gm_google(gm_shapes[[k]])
    for (col in gm_deciding) {
      expect_identical(r[[col]], google[[col]], info = paste(k, col))
    }
    expect_identical(r$url_decision, gm_expected[[k]][[1L]], info = k)
    expect_identical(r$robots_product_token,
                     rep("GoogleAgent-URLContext", 2L), info = k)
    expect_identical(r$reader, rep("gemini", 2L), info = k)
    expect_identical(r$robots_policy_ruleset, rep("google", 2L), info = k)
    expect_identical(r$matcher_backend, rep("google", 2L), info = k)
    expect_identical(r$group_selection, rep("exact_else_wildcard", 2L),
                     info = k)
    expect_identical(r$group_selection_provenance, rep("observed", 2L),
                     info = k)
    expect_identical(r$group_selection_source, rep(gm_source, 2L), info = k)
    expect_identical(r$group_note, rep(NA_character_, 2L), info = k)
  }
  # The token matches whole and case-insensitively, as given or not.
  lower <- gm_gemini(gm_shapes$a, robots_product_token =
                       "googleagent-urlcontext")
  expect_identical(lower$url_decision, c("disallow", "allow"))
  expect_identical(lower$group_token, rep("Google-Extended", 2L))
})

test_that("an unmeasured deciding case is inferred, with N9", {
  cases <- list(
    # `*` beside a group naming another crawler.
    list(body = paste0("User-agent: Googlebot\nDisallow: /x\n\n",
                       "User-agent: *\nDisallow: /dc/\n"),
         decision = "disallow"),
    # `*` beside a group naming the fetcher itself.
    list(body = paste0("User-agent: GoogleAgent-URLContext\nDisallow: /x\n\n",
                       "User-agent: *\nDisallow: /dc/\n"),
         decision = "disallow"),
    # No `*` group, and a group naming a token outside the measured set.
    list(body = "User-agent: GPTBot\nDisallow: /dc/\n", decision = "allow"),
    list(body = paste0("User-agent: OAI-SearchBot\nDisallow: /dc/\n\n",
                       "User-agent: Bingbot\nDisallow: /dc/\n"),
         decision = "allow")
  )
  for (case in cases) {
    r <- gm_gemini(case$body, gm_url[[1L]])
    expect_identical(r$url_decision, case$decision, info = case$body)
    expect_identical(r$group_token, "*", info = case$body)
    expect_identical(r$group_selection_provenance, "inferred",
                     info = case$body)
    expect_identical(r$group_note, gm_n9, info = case$body)
  }
  # The note is a fixed string that joins on "; ".
  expect_identical(reader_group_note_v1("N9"), gm_n9)
  expect_false(grepl(";", gm_n9, fixed = TRUE))
  expect_false(grepl("[.]$", gm_n9))
  # A Google-Extended group beside a `*` group was never probed (rl266 has
  # no `*` group): inferred, with N9, whatever else the file names.
  for (body in c(
    paste0("User-agent: Googlebot\nDisallow: /x\n\n",
           "User-agent: *\nAllow: /\n\n",
           "User-agent: Google-Extended\nDisallow: /dc/\n"),
    paste0("User-agent: *\nAllow: /\n\n",
           "User-agent: Google-Extended\nDisallow: /dc/\n")
  )) {
    beside <- gm_gemini(body, gm_url[[1L]])
    expect_identical(beside$url_decision, "disallow", info = body)
    expect_identical(beside$group_token, "Google-Extended", info = body)
    expect_identical(beside$group_selection_provenance, "inferred",
                     info = body)
    expect_identical(beside$group_note, gm_n9, info = body)
  }
  # Measured: a Google-Extended group alone, or beside groups naming only
  # unbinding tokens (rl96's OAI-SearchBot and Claude-User), with no `*`.
  for (body in c(
    gm_shapes$a,
    paste0(gm_shapes$h, "\n", gm_shapes$a),
    paste0("User-agent: OAI-SearchBot\nDisallow: /x\n\n",
           "User-agent: Claude-User\nDisallow: /x\n\n", gm_shapes$a)
  )) {
    alone <- gm_gemini(body, gm_url[[1L]])
    expect_identical(alone$url_decision, "disallow", info = body)
    expect_identical(alone$group_token, "Google-Extended", info = body)
    expect_identical(alone$group_selection_provenance, "observed",
                     info = body)
    expect_identical(alone$group_note, NA_character_, info = body)
  }
  # A `*` stacked with a Google-Extended line opens no `*` group of its own.
  stacked <- gm_gemini(
    "User-agent: *\nUser-agent: Google-Extended\nDisallow: /dc/\n",
    gm_url[[1L]]
  )
  expect_identical(stacked$group_token, "Google-Extended")
  expect_identical(stacked$group_selection_provenance, "observed")
  expect_identical(gemini_unbinding_tokens_v1(), c(
    "googleagent-urlcontext", "google-agent", "google", "oai-searchbot",
    "claude-user"
  ))
})

test_that("another token under gemini is application_choice, with no N5", {
  r <- gm_gemini(gm_shapes$b, gm_url, robots_product_token = "Googlebot")
  expect_identical(r$url_decision, c("disallow", "allow"))
  expect_identical(r$group_selection_provenance,
                   rep("application_choice", 2L))
  expect_identical(r$group_selection_source,
                   rep("design/engine-profiles.md#agent-presets", 2L))
  expect_identical(r$group_note, rep(NA_character_, 2L))
  # Google-Extended itself is any other token here: its own group, else `*`.
  ge <- gm_gemini(gm_shapes$a, gm_url, robots_product_token = "Google-Extended")
  expect_identical(ge$url_decision, c("disallow", "allow"))
  expect_identical(ge$group_selection_provenance,
                   rep("application_choice", 2L))
  expect_true(all(is.na(ge$group_note)))
})

test_that("the contract publishes the gemini reader", {
  contract <- robots_engine_contract_v1()$readers
  readers <- contract$readers
  row <- readers[readers$reader == "gemini", ]
  expect_identical(as.list(row), list(
    reader = "gemini", robots_policy_ruleset = "google",
    matcher_backend = "google",
    default_product_token = "GoogleAgent-URLContext",
    measured_token = "GoogleAgent-URLContext", url_steps = "",
    body_limit_bytes = 512000L, body_limit_source = "google",
    surface = "Gemini API url_context tool"
  ))
  expect_identical(agent_preset_url_steps_v1("gemini"), character())
  gs <- contract$group_selection
  recorded <- gs[gs$reader == "gemini" & gs$token_class == "recorded", ]
  expect_identical(as.list(recorded), list(
    reader = "gemini", token_class = "recorded",
    robots_product_token = "GoogleAgent-URLContext",
    matcher_token = "Google-Extended", parent_token = NA_character_,
    group_selection = "exact_else_wildcard",
    group_selection_provenance = "observed",
    group_selection_source = gm_source,
    measured = "2026-11-20, 2026-12-08 and 2026-12-09"
  ))
  expect_identical(reader_selection_sources_v1()[["S14"]], gm_source)
  unrecorded <- gs[gs$reader == "gemini" & gs$token_class == "unrecorded", ]
  expect_identical(unrecorded$group_selection_provenance, "application_choice")
  expect_identical(unrecorded$group_selection_source,
                   "design/engine-profiles.md#agent-presets")
})

test_that("gemini reads the URL as given and names the unmeasured inputs", {
  rule <- "User-agent: *\nDisallow: /esc1/%3cb\n"
  escape <- gm_gemini(rule, "https://example.com/esc1/%3cb")
  # Google escapes the rule to `%3Cb` and reads the target as given.
  expect_identical(escape$url_decision, "allow")
  expect_identical(escape$matcher_url, "https://example.com/esc1/%3cb")
  expect_identical(
    escape$url_preprocessing_note,
    "left as given, unmeasured for gemini: lower-case hex in a %HH escape"
  )
  both <- gm_gemini("User-agent: *\n", "https://example.com/d/?q=/")
  expect_identical(both$matcher_url, "https://example.com/d/?q=/")
  expect_identical(
    both$url_preprocessing_note,
    paste0("left as given, unmeasured for gemini: ",
           "trailing / on a non-root path, / in the query")
  )
  # Upper-case escapes, the root `/` and a plain path are measured enough.
  for (url in c("https://example.com/a%3Cb", "https://example.com/",
                "https://example.com/a?b=1")) {
    expect_identical(gm_gemini("User-agent: *\n", url)$url_preprocessing_note,
                     NA_character_, info = url)
  }
  # An encoded `/` keeps its case: nothing is uppercased under gemini.
  slash <- gm_gemini("User-agent: *\n", "https://example.com/a%2fb")
  expect_identical(slash$matcher_url, "https://example.com/a%2fb")
  expect_match(slash$url_preprocessing_note, "encoded / (%2F) in the path",
               fixed = TRUE)
  expect_identical(slash$preprocessing_disagreement, NA)
  expect_identical(slash$disagreement_clients,
                   "not compared under the gemini reader")
  # url_normalization is the reader's to fix.
  expect_error(
    robots_evaluate_text_v1("User-agent: *\n", "/x", reader = "gemini",
                            url_normalization = "none"),
    class = "robotstxtr_reader_conflict"
  )
})

test_that("gemini's behaviors carry the evidence tiers of the record", {
  behaviors <- robots_engine_contract_v1()$readers$behaviors
  pick <- function(behavior) {
    as.list(behaviors[behaviors$reader == "gemini" &
                        behaviors$behavior == behavior, ])
  }
  binding <- pick("group_binding")
  expect_true(binding$modeled)
  expect_identical(binding$evidence_tier, "inferred")
  expect_identical(binding$measured, "2026-11-20, 2026-12-08 and 2026-12-09")
  expect_identical(binding$source, gm_source)
  expect_match(binding$note, "rl279 to rl282", fixed = TRUE)
  fetch <- pick("fetch_before_refusal")
  expect_false(fetch$modeled)
  expect_identical(fetch$evidence_tier, "observed")
  expect_identical(fetch$measured, "2026-11-20, 2026-12-08 and 2026-12-09")
  stored <- pick("stored_copy")
  expect_false(stored$modeled)
  expect_identical(stored$evidence_tier, "inferred")
  expect_identical(stored$measured, "2026-12-09")
  onset <- pick("refusal_onset")
  expect_false(onset$modeled)
  expect_identical(onset$evidence_tier, "observed")
  expect_identical(onset$measured, "2026-11-20")
  expect_match(onset$note, "between about 2 minutes and 41 hours",
               fixed = TRUE)
  for (b in c("matcher", "body_limit", "uppercase_escapes", "trailing_slash",
              "query_slash")) {
    row <- pick(b)
    expect_identical(row$evidence_tier, "unmeasured", info = b)
    expect_identical(row$source, "none", info = b)
    expect_identical(row$measured, NA_character_, info = b)
  }
  other <- pick("other_access_paths")
  expect_identical(other$evidence_tier, "unmeasured")
  expect_identical(other$source, gm_source)
  expect_identical(other$measured, NA_character_)
})

test_that("the encoded `/` note names no uppercase step under gemini", {
  behaviors <- robots_engine_contract_v1()$readers$behaviors
  note <- function(reader) {
    behaviors$note[behaviors$reader == reader &
                     behaviors$behavior == "encoded_slash_in_path"]
  }
  shared <- paste(
    "an encoded `/` in the path (`%2f`, also in `%2e%2e%2f` and",
    "`..%2f`) is not decoded; only its hex digits are uppercased"
  )
  expect_identical(note("chatgpt"), shared)
  expect_identical(note("claude"), shared)
  expect_identical(note("gemini"), paste(
    "an encoded `/` in the path (`%2f`, also in `%2e%2e%2f` and",
    "`..%2f`) is left as given"
  ))
})

test_that("a non-2xx cell is documentation_gap under gemini (fake ssrfr)", {
  for (status in c(206L, 404L, 503L)) {
    local_fake_ssrfr(function(req) fake_response(status, body = "x"))
    row <- robots_evaluate_url_v1("http://a/x", reader = "gemini")$results
    expect_identical(row$policy_status, "documentation_gap", info = status)
    expect_identical(row$url_decision, NA_character_, info = status)
  }
  local_fake_ssrfr(function(req) {
    fake_response(200L, body = gm_shapes$a)
  })
  ok <- robots_evaluate_url_v1(c("http://a/dc/x", "http://a/ok/x"),
                               reader = "gemini")$results
  expect_identical(ok$policy_reason, rep("http_200_use_rules", 2L))
  expect_identical(ok$url_decision, c("disallow", "allow"))
  expect_identical(ok$policy_body_limit_bytes, rep(512000L, 2L))
})

test_that("gemini's edge inputs read as the plain google reading does", {
  same <- function(body, url, info) {
    r <- gm_gemini(body, url)
    google <- gm_google(body, url)
    for (col in gm_deciding) {
      expect_identical(r[[col]], google[[col]], info = paste(info, col))
    }
    r
  }
  # Invalid UTF-8: the bytes, never replacement-decoded (claude's alone).
  ff <- c(charToRaw("User-agent: *\nDisallow: /t/"), as.raw(0xff),
          charToRaw("\n"))
  invalid <- same(ff, c("https://example.com/t/%FF",
                        "https://example.com/t/%EF%BF%BD"), "invalid")
  expect_identical(invalid$url_decision, c("disallow", "allow"))
  # A NUL ends a User-agent line, as Google's parser reads it.
  nul <- c(charToRaw("User-agent: Google-Extended"), as.raw(0L),
           charToRaw("junk\nDisallow: /dc/\n"))
  expect_identical(same(nul, gm_url[[1L]], "nul")$url_decision, "disallow")
  # An empty body allows.
  expect_identical(same(raw(0), gm_url, "empty")$url_decision,
                   c("allow", "allow"))
  # Over 512,000 bytes: a rule past Google's window is not read, and no
  # whole host is refused.
  pad <- strrep("#", 600000L)
  big <- paste0("User-agent: *\n", pad, "\nDisallow: /dc/\n")
  over <- same(big, gm_url[[1L]], "big")
  expect_identical(over$url_decision, "allow")
  expect_false(identical(over$policy_action, "disallow_all"))
  # A latin1-marked URL keeps its bytes and its mark.
  latin <- "/caf\xe9/"
  Encoding(latin) <- "latin1"
  row <- gm_gemini("User-agent: *\n", latin)
  expect_identical(Encoding(row$matcher_url), "latin1")
  expect_identical(charToRaw(row$matcher_url), charToRaw(latin))
  expect_identical(
    row$url_preprocessing_note,
    paste0("left as given, unmeasured for gemini: raw byte outside ASCII, ",
           "trailing / on a non-root path")
  )
})

test_that("the validator names Google-Extended's binding of Gemini", {
  tokens <- ai_reader_tokens()
  expect_false("GoogleAgent-URLContext" %in% tokens$token)
  ge <- tokens[tokens$token == "Google-Extended", ]
  expect_identical(ge$role, "control")
  # The group that binds is named outright, and the rule is inferred from
  # observed cases: a group naming the fetcher was measured not to bind it.
  expect_false(grepl("group naming it", ge$behavior, fixed = TRUE))
  expect_false(grepl("(observed", ge$behavior, fixed = TRUE))
  expect_false(grepl("naming GoogleAgent-URLContext", ge$behavior,
                     fixed = TRUE))
  d <- robots_validate_text("User-agent: Googlebot\nDisallow: /x\n")$diagnostics
  r <- d[d$code == "agent_family_partial", ]
  expect_identical(nrow(r), 1L)
  expect_match(r$message, paste0(
    "`Google-Extended` (control): is a control token with no crawler of its ",
    "own (documented by Google); Gemini's user fetcher, ",
    "GoogleAgent-URLContext, obeys a `Google-Extended` group, else `*` ",
    "(inferred from cases observed 2026-11-20, 2026-12-08 and 2026-12-09)."
  ), fixed = TRUE)
  expect_false(grepl("`GoogleAgent-URLContext` (", r$message, fixed = TRUE))
  # Naming both Google tokens draws none.
  both <- robots_validate_text(paste0(
    "User-agent: Googlebot\nDisallow: /x\n\n",
    "User-agent: Google-Extended\nDisallow: /\n"
  ))$diagnostics
  expect_false("agent_family_partial" %in% both$code)
})

test_that("robots_compare_documents reads the gemini reader", {
  docs <- data.frame(document_id = c("d1", "d2"), stringsAsFactors = FALSE)
  docs$body <- I(lapply(c(gm_shapes$b, gm_shapes$a), charToRaw))
  docs$order <- 1:2
  x <- robots_compare_documents(
    docs, tokens = "GoogleAgent-URLContext", readers = "gemini",
    urls = "/dc/x", levels = c("bytes", "decisions"), derive_probes = FALSE
  )
  expect_identical(x$readers$reader, "gemini")
  expect_identical(x$readers$backend, "google")
  expect_identical(x$readers$selected_group, "available")
  expect_match(x$readers$fidelity_note, "Google-Extended", fixed = TRUE)
  # The cells join Google's parse inventory, as the google reader's do.
  expect_setequal(x$cells$group_token, c("*", "Google-Extended"))
  expect_identical(x$cells$selected_group_lines, list(1:2, 1:2))
  cell <- x$cells[x$cells$group_token == "Google-Extended", , drop = FALSE]
  expect_identical(cell$matched_rule_value_raw[[1L]], charToRaw("/dc/"))
  inv <- parse_inventory_v1(charToRaw(gm_shapes$a), readers = "gemini")
  expect_identical(inv$readers$reader_view, "google")
})
