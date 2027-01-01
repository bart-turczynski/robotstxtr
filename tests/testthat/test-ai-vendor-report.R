# robots_ai_crawlers_v1(): what a robots.txt says to each documented AI
# crawler (R/robots_ai_crawlers_v1.R, #42).

skip_on_cran()

lines <- function(...) paste(c(...), collapse = "\n")

# The rows of one token, by default for `/` alone.
rows_of <- function(report, token, path = "/") {
  rows <- report$coverage
  rows[rows$token == token & rows$path %in% path, ]
}

# Every decision in the report is what the public evaluator says when asked
# for that token and path alone, and the report never fills a missing one.
# ChatGPT-User and GoogleAgent-URLContext are asked of the readers that know
# which group binds them.
expect_same_decisions <- function(report, body) {
  rows <- report$coverage
  columns <- c("url_decision", "reason", "matched_line", "matched_rule_type",
               "matched_rule_value", "matcher_status", "error_message",
               "group_selection", "group_selection_provenance",
               "group_selection_source", "group_note")
  readers <- c("ChatGPT-User" = "chatgpt", "GoogleAgent-URLContext" = "gemini")
  for (k in seq_len(nrow(rows))) {
    url <- paste0("https://news.test", rows$path[[k]])
    reader <- readers[rows$token[[k]]]
    alone <- if (!is.na(reader)) {
      robots_evaluate_text_v1(body, url, reader = unname(reader))$results
    } else {
      robots_evaluate_text_v1(body, url, rows$token[[k]], "google",
                              "google")$results
    }
    expect_identical(as.list(rows[k, columns]), as.list(alone[columns]))
  }
}

test_that("the report has one row per registry name and path", {
  report <- robots_ai_crawlers_v1("", c("/a", "/", "/a", "/b?c=1"))
  registry <- ai_vendor_tokens()
  expect_named(report, c("schema_version", "registry_revision", "contract_id",
                         "contract_schema_revision", "body_truncated",
                         "coverage", "registry"))
  expect_identical(report$coverage$token, rep(registry$token, each = 3L))
  expect_identical(report$coverage$path,
                   rep(c("/", "/a", "/b?c=1"), nrow(registry)))
  expect_identical(report$registry, registry[names(registry) != "revision"])
  expect_identical(report$registry_revision, "2026-12-27.1")
  expect_identical(report$contract_id, robots_engine_contract_v1()$contract_id)
  expect_identical(report$contract_schema_revision,
                   robots_engine_contract_v1()$schema_revision)
  expect_identical(vapply(report$coverage, is.atomic, logical(1L)),
                   stats::setNames(rep(TRUE, ncol(report$coverage)),
                                   names(report$coverage)))
})

test_that("a name in its own group, under `*` and under no group differ", {
  own <- lines("User-agent: *", "Disallow: /", "",
               "User-agent: GPTBot", "Disallow: /private")
  report <- robots_ai_crawlers_v1(own, "/private")
  named <- rows_of(report, "GPTBot", c("/", "/private"))
  # No rule of its own group matches `/`: that is no fallback to `*`.
  expect_identical(named$rules_from, c("specific", "specific"))
  expect_identical(named$url_decision, c("allow", "disallow"))
  expect_identical(named$reason, c("default_allow", "rule_disallow"))
  expect_identical(named$group_lines, c("4-5", "4-5"))
  other <- rows_of(report, "ClaudeBot")
  expect_false(other$named)
  expect_identical(other$rules_from, "wildcard")
  expect_identical(other$group_lines, "1-2")
  expect_identical(other$url_decision, "disallow")

  alone <- lines("User-agent: GPTBot", "Disallow: /")
  none <- rows_of(robots_ai_crawlers_v1(alone), "ClaudeBot")
  expect_identical(none$rules_from, "none")
  expect_identical(none$group_lines, NA_character_)
  expect_identical(none$url_decision, "allow")
  expect_same_decisions(report, own)
  expect_same_decisions(robots_ai_crawlers_v1(alone), alone)
})

test_that("a `*` group with no rules applies, and none applies without it", {
  star <- rows_of(robots_ai_crawlers_v1("User-agent: *"), "GPTBot")
  expect_identical(star$rules_from, "wildcard")
  expect_identical(star$group_lines, "1")
  expect_identical(star$url_decision, "allow")
  none <- rows_of(expect_no_warning(robots_ai_crawlers_v1("")), "GPTBot")
  expect_identical(none$rules_from, "none")
  expect_identical(none$url_decision, "allow")
})

test_that("text without a User-agent line is reported with a warning", {
  for (body in c("Disallow: /", "Sitemap: https://news.test/s.xml",
                 "~/sites/robots.txt", "https://news.test/robots.txt",
                 "<html><body>Not found</body></html>")) {
    expect_warning(report <- robots_ai_crawlers_v1(body),
                   "not its path or URL",
                   class = "robotstxtr_no_user_agent_line")
    expect_identical(unique(report$coverage$rules_from), "none")
    expect_identical(unique(report$coverage$url_decision), "allow")
  }
})

test_that("repeated and stacked groups are all reported", {
  body <- lines("User-agent: gptbot", "Disallow: /a", "User-agent: *",
                "User-agent: CCBot", "Disallow: /star",
                "User-agent: Other", "User-agent: GPTBOT", "Sitemap: /s.xml",
                "Disallow: /b", "User-agent: *", "Disallow: /c")
  report <- robots_ai_crawlers_v1(body, c("/a", "/b", "/star"))
  gpt <- rows_of(report, "GPTBot")
  expect_true(gpt$named)
  expect_identical(gpt$named_lines, "1; 7")
  expect_identical(gpt$named_as, "gptbot; GPTBOT")
  expect_identical(gpt$group_lines, "1-2; 6-9")
  # A `*` stacked with CCBot is CCBot's own group, and `*` for the others.
  expect_identical(rows_of(report, "CCBot")$rules_from, "specific")
  expect_identical(rows_of(report, "CCBot")$group_lines, "3-5")
  expect_identical(rows_of(report, "ClaudeBot")$group_lines, "3-5; 10-11")
  expect_same_decisions(report, body)
})

test_that("a value that only starts with a name matches but does not name it", {
  body <- lines("User-agent: ClaudeBot/1.0", "Disallow: /",
                "User-agent: CCBot (old)", "Disallow: /",
                "User-agent:\tGPTBot \t# GPTBot, OAI-SearchBot",
                "Disallow: /PerplexityBot", "# User-agent: PerplexityBot")
  report <- robots_ai_crawlers_v1(body)
  for (token in c("ClaudeBot", "CCBot")) {
    cut <- rows_of(report, token)
    expect_false(cut$named)
    expect_identical(cut$named_lines, NA_character_)
    expect_identical(cut$named_as, NA_character_)
    expect_identical(cut$rules_from, "specific")
    expect_identical(cut$url_decision, "disallow")
  }
  expect_identical(rows_of(report, "GPTBot")$named_as, "GPTBot")
  for (token in c("OAI-SearchBot", "PerplexityBot")) {
    expect_false(rows_of(report, token)$named)
    expect_identical(rows_of(report, token)$rules_from, "none")
  }
  expect_same_decisions(report, body)
})

test_that("a value holding a NUL never names, though it can match", {
  body <- c(charToRaw("User-agent: GPTBot"), as.raw(0L),
            charToRaw("x\nDisallow: /\nUser-agent: CC"), as.raw(0L),
            charToRaw("Bot\nDisallow: /\n"))
  report <- robots_ai_crawlers_v1(body)
  expect_false(rows_of(report, "GPTBot")$named)
  expect_identical(rows_of(report, "GPTBot")$rules_from, "specific")
  expect_identical(rows_of(report, "GPTBot")$url_decision, "disallow")
  expect_false(rows_of(report, "CCBot")$named)
  expect_identical(rows_of(report, "CCBot")$rules_from, "none")
  expect_same_decisions(report, body)
})

test_that("a value the parser's line buffer cuts to a name does not name it", {
  head <- "User-agent:"
  blanks <- strrep(" ", google_body_line_bytes - nchar(head) - nchar("GPTBot"))
  body <- lines(paste0(head, blanks, "GPTBot-Next"), "Disallow: /")
  report <- robots_ai_crawlers_v1(body)
  expect_false(rows_of(report, "GPTBot")$named)
  expect_identical(rows_of(report, "GPTBot")$rules_from, "specific")
  expect_same_decisions(report, body)
  # Nor does a line whose name, or all of it, lies past the buffer.
  far <- strrep(" ", google_body_line_bytes)
  for (line in c(paste0(head, far, "GPTBot"), paste0(head, blanks, "   GPTBot"),
                 paste0(far, "User-agent: GPTBot"))) {
    body <- lines("User-agent: *", "Allow: /", line, "Disallow: /")
    report <- robots_ai_crawlers_v1(body)
    expect_false(rows_of(report, "GPTBot")$named)
    expect_identical(rows_of(report, "GPTBot")$rules_from, "wildcard")
    expect_same_decisions(report, body)
  }
  # Blanks alone past the buffer cut nothing off.
  report <- robots_ai_crawlers_v1(paste0("User-agent: GPTBot", far))
  expect_true(rows_of(report, "GPTBot")$named)
})

test_that("a byte-order mark and a missing colon do not hide a name", {
  body <- c(as.raw(c(0xef, 0xbb, 0xbf)),
            charToRaw("User-agent: GPTBot\r\nDisallow: /\r"),
            charToRaw("User-agent CCBot\rDisallow: /\r"))
  report <- robots_ai_crawlers_v1(body)
  expect_identical(rows_of(report, "GPTBot")$named_lines, "1")
  expect_identical(rows_of(report, "CCBot")$named_lines, "3")
  expect_same_decisions(report, body)
})

test_that("lines past Google's window are not covered, and that is said", {
  body <- c(charToRaw("User-agent: GPTBot\nDisallow: /\n#"),
            rep(charToRaw("x"), 512000L),
            charToRaw("\nUser-agent: CCBot\nDisallow: /\n"))
  report <- robots_ai_crawlers_v1(body)
  expect_true(report$body_truncated)
  expect_true(rows_of(report, "GPTBot")$named)
  expect_false(rows_of(report, "CCBot")$named)
  expect_identical(rows_of(report, "CCBot")$rules_from, "none")
  expect_identical(rows_of(report, "CCBot")$url_decision, "allow")
  expect_false(robots_ai_crawlers_v1("")$body_truncated)
})

test_that("a root block with exceptions is reported path by path", {
  body <- lines("User-agent: ClaudeBot", "Disallow: /", "Allow: /ads/")
  report <- robots_ai_crawlers_v1(body, c("/ads/", "/news/"))
  rows <- rows_of(report, "ClaudeBot", c("/", "/ads/", "/news/"))
  expect_identical(rows$url_decision, c("disallow", "allow", "disallow"))
  expect_identical(rows$matched_line, c(2L, 3L, 2L))
  expect_identical(rows$matched_rule_type, c("disallow", "allow", "disallow"))
  expect_identical(rows$matched_rule_value, c("/", "/ads/", "/"))
  expect_same_decisions(report, body)
})

test_that("the status of a name changes nothing in its decision", {
  body <- lines("User-agent: anthropic-ai", "User-agent: ClaudeBot",
                "User-agent: Coherebot", "Disallow: /")
  report <- robots_ai_crawlers_v1(body)
  tokens <- c("ClaudeBot", "anthropic-ai", "Coherebot")
  rows <- lapply(tokens, rows_of, report = report)
  expect_identical(vapply(rows, `[[`, "", "status"),
                   c("current", "retired", "unconfirmed"))
  same <- c("named", "rules_from", "group_lines", "url_decision",
            "matched_line")
  for (row in rows) {
    expect_identical(as.list(row[same]), as.list(rows[[1L]][same]))
    expect_identical(row$url_decision, "disallow")
  }
})

test_that("GoogleAgent-URLContext obeys Google-Extended's group, not its own", {
  rules <- c("Disallow: /", "Allow: /open")
  paths <- c("/", "/open", "/a")
  own <- c("User-agent: GoogleAgent-URLContext", rules)
  extended <- c("User-agent: google-extended", "Disallow: /a", "")
  star <- c("User-agent: *", "Disallow: /open", "")
  bodies <- list(
    lines(own), lines(extended, own), lines(star, own),
    lines(star, extended, own), lines(own, "", star, extended),
    lines("User-agent: Google-Extended", own), lines(star), ""
  )
  from <- c("none", "specific", "wildcard", "specific", "specific", "specific",
            "wildcard", "none")
  for (k in seq_along(bodies)) {
    report <- robots_ai_crawlers_v1(bodies[[k]], paths)
    rows <- rows_of(report, "GoogleAgent-URLContext", paths)
    gemini <- robots_evaluate_text_v1(
      bodies[[k]], paste0("https://news.test", paths), reader = "gemini"
    )$results
    expect_identical(rows$url_decision, gemini$url_decision, label = k)
    expect_identical(rows$matched_line, gemini$matched_line, label = k)
    expect_identical(unique(rows$rules_from), from[[k]], label = k)
    # The groups the report names are those the reader takes: Google-Extended's.
    parent <- rows_of(report, "Google-Extended", paths)
    same <- c("rules_from", "group_lines", "url_decision", "matched_line")
    expect_identical(as.list(rows[same]), as.list(parent[same]), label = k)
    expect_identical(unique(rows$named), k <= 6L, label = k)
  }
})

test_that("ChatGPT-User obeys OAI-SearchBot's group alone", {
  rules <- c("Disallow: /", "Allow: /open")
  paths <- c("/", "/open", "/a%2f", "/a")
  own <- c("User-agent: ChatGPT-User", rules)
  search <- c("User-agent: oai-searchbot", "Disallow: /a", "")
  star <- c("User-agent: *", "Disallow: /open", "")
  bodies <- list(
    lines(own), lines(search, own), lines(star, own),
    lines(star, search, own), lines(own, "", star, search),
    lines("User-agent: OAI-SearchBot", own), lines(star), "",
    lines(search), lines("User-agent: *", "User-agent: OAI-SearchBot", rules)
  )
  bound <- c(2L, 4L, 5L, 6L, 9L, 10L)
  for (k in seq_along(bodies)) {
    report <- robots_ai_crawlers_v1(bodies[[k]], paths)
    rows <- rows_of(report, "ChatGPT-User", paths)
    chatgpt <- robots_evaluate_text_v1(
      bodies[[k]], paste0("https://news.test", paths), reader = "chatgpt"
    )$results
    same <- c("url_decision", "reason", "matched_line")
    expect_identical(as.list(rows[same]), as.list(chatgpt[same]), label = k)
    expect_identical(unique(rows$named), k <= 6L, label = k)
    if (k %in% bound) {
      search_rows <- rows_of(report, "OAI-SearchBot", paths)
      same <- c("rules_from", "group_lines", "url_decision", "matched_line")
      expect_identical(as.list(rows[same]), as.list(search_rows[same]),
                       label = k)
      expect_identical(unique(rows$rules_from), "specific", label = k)
    } else {
      expect_identical(unique(rows$rules_from), "none", label = k)
      expect_identical(unique(rows$group_lines), NA_character_, label = k)
      expect_identical(unique(rows$url_decision), "allow", label = k)
    }
  }
})

test_that("a decision the evaluator did not give is never an allow", {
  evaluate <- robots_evaluate_text_v1
  refused <- function(...) {
    out <- evaluate(...)
    out$results$url_decision <- NA_character_
    out$results$reason <- "input_invalid"
    out$results$matcher_status <- "not_evaluated"
    out$results$error_message <- "refused"
    out
  }
  local_mocked_bindings(robots_evaluate_text_v1 = refused)
  rows <- robots_ai_crawlers_v1("User-agent: *")$coverage
  expect_identical(unique(rows$url_decision), NA_character_)
  expect_identical(unique(rows$matcher_status), "not_evaluated")
  expect_identical(unique(rows$error_message), "refused")
})

test_that("a path with letters outside ASCII is refused, not allowed", {
  bytes <- "/caf\xe9/"
  Encoding(bytes) <- "bytes"
  for (path in c("/caf\u00e9/", "/caf\xe9/", bytes)) {
    expect_error(robots_ai_crawlers_v1("", path), "percent-encoded",
                 class = "robotstxtr_invalid_paths")
  }
  body <- lines("User-agent: *", "Disallow: /caf\u00e9/")
  report <- robots_ai_crawlers_v1(body, "/caf%C3%A9/")
  expect_identical(rows_of(report, "GPTBot", "/caf%C3%A9/")$url_decision,
                   "disallow")
})

test_that("bad arguments are refused", {
  for (paths in list("news/", "https://news.test/", NA_character_, "", 1,
                     NULL, c("/a", NA))) {
    expect_error(robots_ai_crawlers_v1("", paths),
                 class = "robotstxtr_invalid_paths")
  }
  expect_error(robots_ai_crawlers_v1(c("a", "b")),
               class = "robotstxtr_invalid_robots_txt")
  expect_identical(unique(robots_ai_crawlers_v1("", character())$
                            coverage$path), "/")
})

# The pinned public file: see its provenance beside it.
test_that("the Washington Post's file of 2026-12-25 is read as it stands", {
  file <- test_path("fixtures", "washingtonpost-robots-2026-12-25.txt")
  body <- readBin(file, "raw", file.size(file))
  expect_length(body, 5804L)
  report <- robots_ai_crawlers_v1(body, c("/advertising/", "/politics/"))
  expect_identical(report$registry_revision, "2026-12-27.1")
  home <- report$coverage[report$coverage$path == "/", ]
  named <- c("ClaudeBot", "anthropic-ai", "Claude-Web", "PerplexityBot",
             "meta-externalagent", "meta-externalfetcher", "Applebot-Extended",
             "Amazonbot", "Bytespider", "cohere-training-data-crawler", "CCBot")
  expect_identical(home$token[home$named], named)
  # The file has no group for OAI-SearchBot, the only one ChatGPT-User follows.
  expect_identical(home$rules_from[home$token == "ChatGPT-User"], "none")
  others <- home[home$token != "ChatGPT-User", ]
  expect_identical(others$rules_from,
                   ifelse(others$named, "specific", "wildcard"))
  expect_identical(home$url_decision,
                   ifelse(home$named, "disallow", "allow"))
  decisions <- function(token) {
    rows_of(report, token, c("/", "/advertising/", "/politics/"))$url_decision
  }
  # Amazonbot's group is a full block, without the exception the others have.
  for (token in named) {
    ads <- if (token == "Amazonbot") "disallow" else "allow"
    expect_identical(decisions(token), c("disallow", ads, "disallow"))
  }
  for (token in setdiff(home$token, named)) {
    expect_identical(decisions(token), c("allow", "allow", "allow"))
  }
  claude <- rows_of(report, "ClaudeBot")
  at <- which(readLines(file) == "User-agent: ClaudeBot")
  expect_identical(claude$named_lines, as.character(at))
  expect_identical(claude$group_lines, paste0(at, "-", at + 3L))
  expect_same_decisions(report, body)
})
