# Reader limits and the normalization boundary, from dated public probes and
# the Google matcher input contract, Bing/Yandex tester cases, RFC 9309 §2.2.2.
test_that("raw Unicode obeys each reader's target and rule encoding boundary", {
  body <- "User-agent: *\nDisallow: /caf\u00e9\n"
  target <- "https://example.com/caf\u00e9"
  for (normalization in c("none", "rfc3986")) {
    for (reader in c("google", "bing", "yandex", "rfc9309")) {
      row <- robots_evaluate_text_v1(body, target, "FooBot", reader = reader,
                          url_normalization = normalization)$results
      expect_identical(row$url_decision,
                       if (reader == "rfc9309") "disallow" else "allow",
                       info = paste(reader, normalization))
    }
  }
  for (mode in c("whatwg", "escape_high_bytes")) {
    args <- list(body, target, "FooBot", reader = "google")
    args[[if (mode == "whatwg") "url_normalization" else "url_steps"]] <- mode
    got <- do.call(robots_evaluate_text_v1, args)$results
    expect_identical(got$url_decision, "disallow")
    expect_match(got$matcher_url, "/caf%C3%A9", fixed = TRUE)
  }
})

test_that("Claude's observed large sizes stay distinct from inference", {
  for (size in c(1048576L, 5242880L, 1048577L)) {
    body <- rep(as.raw(0x20), size)
    expect_warning(x <- robots_evaluate_text_v1(body, "https://example.com/x",
                      reader = "claude"),
                        class = "robotstxtr_claude_host_refused")
    expect_identical(x$results$url_decision, "disallow")
    expect_match(x$results$policy_note,
                 if (size == 1048577L) "inferred: observed" else {
                   "observed refusal at"
                 },
                 fixed = TRUE)
  }
})

test_that("Claude size notes distinguish same-site and cross-site redirects", {
  body <- c(charToRaw("User-agent: *\n"), rep(as.raw(0x20), 500001L - 14L))
  for (landing in c("http://b.example.com/robots.txt",
    "http://b.example.org/robots.txt")) {
    local_fake_ssrfr(function(req) {
      if (req$url == "http://a.example.com/robots.txt") {
        fake_response(301L, headers = list(location = landing))
      } else fake_response(200L, body = body)
    })
    expect_warning(x <- robots_evaluate_url_v1("http://a.example.com/x",
                      reader = "claude"),
                        class = "robotstxtr_claude_host_refused")
    expect_match(x$results$policy_note,
                 if (grepl("example.com", landing, fixed = TRUE)) {
                   "same-site redirect target measured 2026-12-07"
                 } else "untested: reached through a redirect",
                 fixed = TRUE)
  }
})

test_that("AI metadata separates measured and unmeasured URL classes", {
  for (reader in c("claude", "chatgpt")) {
    x <- robots_evaluate_text_v1("User-agent: *\n", "https://example.com/a b",
                                 reader = reader)$results
    expect_match(x$url_preprocessing_note, "measured but not modeled",
      fixed = TRUE)
    behavior <- agent_preset_behaviors_v1()
    b <- behavior[behavior$reader == reader &
                    behavior$behavior == "raw_space", ]
    expect_identical(b$evidence_tier, "observed")
    expect_identical(b$measured, "2026-11-29")
    expect_false(b$modeled)
  }
  readers <- robots_engine_contract_v1()$readers$readers
  expect_identical(readers$body_limit_bytes[readers$reader == "chatgpt"],
    512000L)
  expect_identical(readers$body_limit_source[readers$reader == "chatgpt"],
    "google")
})

test_that("nocache is an unsupported robots.txt directive", {
  d <- robots_validate_text("User-agent: *\nNoCache: /\n")$diagnostics
  expect_true(any(d$code == "unsupported_directive" & d$line == 2L))
  expect_false(any(d$code == "unknown_directive" & d$line == 2L))
})

test_that("invalid UTF-8 keeps Claude-specific byte-check statements silent", {
  shapes <- c(
    "User-agent: *\nDisallow: /x\n\nUser-agent: Claude-User\nAllow: /x\n",
    "User-agent: Claude-User\nDisallow: /a?q=/\n",
    "User-agent: Claude-User\nDisallow: /dir/\n",
    paste0("User-agent: Claude-User\nDisallow: /a\n\n",
           "User-agent: Claude-User\nDisallow: /b\n"),
    "User-agent: Claude-User\nUser-agent: Claude-User\nDisallow: /a\n"
  )
  for (shape in shapes) {
    body <- c(charToRaw(shape), charToRaw("# "), as.raw(0xff), charToRaw("\n"))
    d <- robots_validate_text(body)$diagnostics
    expect_false(any(d$code == "query_slash_encoded"))
    at <- d$code %in% c("wildcard_disallows_not_inherited",
                        "allow_reopens_wildcard_disallow",
                          "wildcard_rules_not_inherited",
                        "user_agent_repeated_group",
                          "user_agent_duplicate_in_group")
    expect_false(any(grepl("Claude-User", d$message[at], fixed = TRUE)))
  }
  # Replacement decoding makes the partial BOM cost line 1 to Claude.
  body <- c(as.raw(c(0xef, 0xbb)), charToRaw(paste0(
    "User-agent: *\nDisallow: /a\n\nUser-agent: *\nDisallow: /b\n")))
  d <- robots_validate_text(body)$diagnostics
  row <- d[d$code == "user_agent_repeated_group", ]
  expect_equal(nrow(row), 1L)
  expect_match(row$message, "except Claude-User", fixed = TRUE)
})


test_that("unprobed dot spellings retain unmeasured result notes", {
  for (reader in c("claude", "chatgpt")) {
    for (path in c("/a/%2e/b", "/a/.%2e/b", "/a/./b",
                   "/%2e%2e/a/.%2e/b")) {
      x <- robots_evaluate_text_v1("User-agent: *\n", path,
                                    reader = reader)$results
      expect_match(x$url_preprocessing_note, "left as given, unmeasured",
                   fixed = TRUE, info = path)
      expect_false(grepl("measured but not modeled", x$url_preprocessing_note,
                        fixed = TRUE), info = path)
    }
    x <- robots_evaluate_text_v1("User-agent: *\n", "/a/%2e%2e/b",
                                  reader = reader)$results
    expect_match(x$url_preprocessing_note, "measured but not modeled",
                 fixed = TRUE)
  }
})


test_that("raw Unicode notes stay within the measured path characters", {
  for (reader in c("claude", "chatgpt")) {
    for (path in c("/caf\u00e9", "/a\u00a0b", "/ae\u0301b")) {
      x <- robots_evaluate_text_v1("User-agent: *\n", path,
                                    reader = reader)$results
      expect_match(x$url_preprocessing_note, "measured but not modeled",
                   fixed = TRUE, info = path)
    }
    unknown <- c("/\u043a\u0430\u0442\u0430\u043b\u043e\u0433",
                 "/\u6f22\u5b57", "/\U0001f600", "/\u00e9/\u6f22",
                 "https://example.com/a?q=\u00e9",
                 "https://\u00e9.example/a")
    for (url in unknown) {
      x <- robots_evaluate_text_v1("User-agent: *\n", url,
                                    reader = reader)$results
      # A query is measured (#246), but not a raw byte in it.
      expect_match(x$url_preprocessing_note, paste0(
        "left as given, unmeasured for ", reader, ": raw byte outside ASCII"
      ), fixed = TRUE, info = url)
      expect_false(grepl("modeled for [a-z]+: raw byte",
                         x$url_preprocessing_note), info = url)
    }
  }
})
