# Dated public API/chat probes, imported with byte hashes and provenance.
# No live HTTP or inference from unconfirmed tool refusals.

skip_on_cran()

skip_if_not_installed("jsonlite")
evidence_dir <- file.path(spec_dir(), "ai-readers")
evidence_pin <- jsonlite::fromJSON(file.path(evidence_dir, "provenance.json"))
lab_cases <- lapply(readLines(file.path(evidence_dir, "lab-cases.jsonl"),
                            warn = FALSE), jsonlite::fromJSON)
bindings <- utils::read.delim(file.path(evidence_dir, "bindings.tsv"),
                            quote = "", stringsAsFactors = FALSE,
                            check.names = FALSE)

test_that("the imported exports retain their pinned bytes and row counts", {
  for (name in names(evidence_pin$exports)) {
    path <- file.path(evidence_dir, name)
    expect_identical(spec_sha256_file(path),
                     evidence_pin$exports[[name]]$import_sha256)
  }
  expect_length(lab_cases, evidence_pin$exports$`lab-cases.jsonl`$rows)
  expect_equal(nrow(bindings), evidence_pin$exports$`bindings.tsv`$rows)
  expect_identical(anyDuplicated(vapply(lab_cases, `[[`, "", "id")), 0L)
  expect_setequal(unique(bindings$tier), c("O", "I", "U"))
})

for (case in lab_cases) {
  local({
    case <- case
    test_that(paste("dated lab ask", case$id, "retains its verdict"), {
      expect_true(case$agent %in% c("claude", "chatgpt", "gemini"))
      expect_true(case$verdict %in% c("read", "refused", "inconclusive",
                                    "refused_unconfirmed"))
      body <- edge_hex_bytes(case$body_hex)
      if (case$verdict %in% c("read", "refused")) {
        got <- robots_evaluate_text_v1(body, case$target,
                                      reader = case$agent)$results
        want <- if (case$verdict == "read") "allow" else "disallow"
        expect_identical(got$url_decision, want,
                         info = paste(case$surface, case$asked, case$source))
      } else {
        # Preserve these rows, without treating no request as a refusal.
        expect_true(case$verdict %in% c("inconclusive", "refused_unconfirmed"))
      }
    })
  })
}

test_that("unconfirmed and inconclusive asks are never scored as refusals", {
  verdicts <- vapply(lab_cases, `[[`, "", "verdict")
  expect_equal(sum(verdicts == "refused_unconfirmed"), 17L)
  expect_equal(sum(verdicts == "inconclusive"), 1L)
  expect_equal(sum(verdicts %in% c("read", "refused")), 186L)
})

test_that("primary API rules agree with reader and validator metadata", {
  rule <- bindings[bindings$case == "rule" &
                     bindings$surface %in% c("claude-api", "openai-api",
                                             "gemini-api"), ]
  expect_setequal(rule$agent, c("claude", "chatgpt", "gemini"))
  behavior <- agent_preset_behaviors_v1()
  tokens <- ai_reader_tokens()
  token <- c(claude = "Claude-User", chatgpt = "ChatGPT-User",
             gemini = "Google-Extended")
  fragments <- c(claude = "own.*group.*else", chatgpt = "OAI-SearchBot",
                 gemini = "Google-Extended")
  for (i in seq_len(nrow(rule))) {
    row <- rule[i, ]
    field <- if (row$agent == "claude") "group_selection" else "group_binding"
    metadata <- behavior[behavior$reader == row$agent &
                           behavior$behavior == field, ]
    expect_equal(nrow(metadata), 1L)
    expect_true(metadata$modeled)
    expect_identical(metadata$evidence_tier,
                     if (row$tier == "O") "observed" else "inferred")
    expect_match(metadata$note, fragments[[row$agent]])
    expect_match(row$value, fragments[[row$agent]])
    explanation <- tokens$behavior[tokens$token == token[[row$agent]]]
    expect_length(explanation, 1L)
    expect_match(explanation, fragments[[row$agent]])
  }
  # Every additional source cell is classified; a new behavior needs a mapping.
  expect_setequal(unique(bindings$behavior), c("group_binding", "status_policy",
                      "body_limit", "redirect", "html_body", "change_delay"))
  expect_setequal(unique(bindings$surface), c(
    "claude-api", "claude-ai", "claude-api-code-exec", "claude-code-cli",
    "claude-code-web", "claude-desktop", "claude-code-desktop",
      "claude-code-sdk",
    "openai-api", "chatgpt-chat", "chatgpt-work", "chatgpt-desktop",
    "codex-cli", "codex-cloud", "gemini-api", "gemini-desktop", "gemini-web",
    "gemini-mobile"
  ))
})

test_that("binding failure rows are projected without generalizing transport", {
  rows <- bindings[bindings$behavior == "status_policy" &
                      bindings$surface %in% c("claude-api", "openai-api"), ]
  expect_equal(nrow(rows), 12L)
  for (reader in c("claude", "chatgpt")) {
    b <- agent_preset_behaviors_v1()
    b <- b[b$reader == reader & b$behavior == "status_policy", ]
    expect_identical(b$evidence_tier, "observed")
    expect_identical(b$measured, "2026-12-07")
    for (status in c(401L, 403L, 404L, 410L, 429L, 500L, 503L, 402L, 501L,
                      206L)) {
      local_fake_ssrfr(function(req) fake_response(status,
        body = "Disallow: /"))
      result <- robots_evaluate_url_v1("http://a/p", reader = reader)
      got <- result$results
      legacy <- as_legacy_robots_decisions_v1(result)$results
      if (status %in% c(402L, 501L, 206L)) {
        expect_identical(got$policy_status, "documentation_gap")
        expect_true(is.na(got$url_decision))
        expect_true(is.na(legacy$allowed))
      } else {
        refuse <- reader == "claude" && status %in% c(429L, 500L, 503L)
        expect_identical(got$url_decision, if (refuse) "disallow" else "allow")
        expect_identical(got$policy_provenance, "application_choice")
        expect_true(is.na(got$policy_note))
        expect_identical(legacy$allowed, !refuse)
        expect_identical(legacy$decision_source,
                         if (refuse) "policy_disallow_all" else {
                           "policy_allow_all"
                         })
      }
    }
    for (cause in c("timeout", "unresolvable", "tls-failed",
      "connect-failed")) {
      local_fake_ssrfr(function(req) fake_failure(cause))
      got <- robots_evaluate_url_v1("http://a/p", reader = reader)$results
      expect_true(is.na(got$url_decision))
    }
  }
})

test_that("each primary API group cell executes its exported meaning", {
  rows <- bindings[bindings$behavior == "group_binding" &
                   bindings$surface %in% c("claude-api", "openai-api",
                     "gemini-api") &
                   bindings$case != "rule", ]
  expect_equal(nrow(rows), 20L)
  for (i in seq_len(nrow(rows))) {
    row <- rows[i, ]
    expect_true(row$value %in% c("binds", "does not bind"))
    tokens <- regmatches(row$case, gregexpr("`[^`]+`", row$case))[[1L]]
    tokens <- gsub("`", "", tokens, fixed = TRUE)
    if (row$case == "groups naming only other vendors' agents") {
      tokens <- c("Claude-User", "OAI-SearchBot")
    }
    beside <- grepl("beside", row$case, fixed = TRUE)
    if (beside) tokens <- tokens[[1L]]
    expect_gt(length(tokens), 0L)
    for (token in tokens) {
      body <- paste0("User-agent: ", token, "\nDisallow: /probe\n")
      if (beside) {
        own <- if (row$agent == "claude") "Claude-User" else "Google-Extended"
        body <- paste0(body, "\nUser-agent: ", own, "\nAllow: /\n")
      }
      got <- robots_evaluate_text_v1(body, "https://example.com/probe",
                                    reader = row$agent)$results
      expect_identical(got$url_decision,
                       if (row$value == "binds") "disallow" else "allow",
                       info = paste(row$agent, row$case, token))
    }
  }
})

test_that("other source behaviors retain explicit model boundaries", {
  b <- agent_preset_behaviors_v1()
  pick <- function(reader, behavior) {
    b[b$reader == reader & b$behavior == behavior, , drop = FALSE]
  }
  size <- bindings[bindings$behavior == "body_limit" &
                    bindings$surface %in% c("claude-api", "openai-api"), ]
  expect_equal(nrow(size), 4L)
  for (i in seq_len(nrow(size))) {
    row <- size[i, ]
    model <- pick(row$agent, "body_limit")
    if (row$agent == "claude") {
      expect_true(model$modeled)
      expect_match(row$value, "whole host refused", fixed = TRUE)
      expect_match(row$case, "500,000", fixed = TRUE)
      expect_match(model$note, "500,000", fixed = TRUE)
    } else {
      expect_false(model$modeled)
      expect_match(model$note, "Intentional divergence", fixed = TRUE)
      expect_match(model$note, "1,040,000", fixed = TRUE)
    }
  }
  # Redirect source cells distinguish five/six hops from cross-site unknowns.
  redirects <- bindings[bindings$behavior == "redirect" &
                          bindings$surface %in% c("claude-api", "openai-api"), ]
  expect_equal(nrow(redirects), 6L)
  expect_true(all(redirects$tier[redirects$value == "unmeasured"] == "U"))
  for (reader in c("claude", "chatgpt")) {
    expect_match(pick(reader, "status_policy")$note, "five-hop budget",
      fixed = TRUE)
    timing <- if (reader == "chatgpt") "refusal_onset" else "stored_copy"
    expect_false(pick(reader, timing)$modeled)
    expect_match(pick(reader, "status_policy")$note,
                 "good file later failing untested", fixed = TRUE)
  }
  html <- bindings[bindings$behavior == "html_body" &
                    bindings$surface %in% c("claude-api", "openai-api"), ]
  expect_equal(nrow(html), 3L)
  for (i in seq_len(nrow(html))) {
    row <- html[i, ]
    body <- if (row$value == "allow all") "<html>no rules</html>" else paste0(
      "<html><p>\nUser-agent: ",
      if (row$agent == "claude") "Claude-User" else "OAI-SearchBot",
      "\nDisallow: /probe\n</p></html>"
    )
    got <- robots_evaluate_text_v1(body, "https://example.com/probe",
                                  reader = row$agent)$results
    expect_identical(got$url_decision,
                     if (row$value == "allow all") "allow" else "disallow")
  }
})
