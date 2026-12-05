# A raw vector as `robots_txt` (ROBO-fgapczut): a supplied body reaches each
# reader as the same bytes fetched do, NULs included.

skip_slow_tier() # ROBO-vtckabwd: helper-slow-tier.R

raw_edge_dir <- test_path("fixtures", "edge-cases")

raw_edge_manifest <- utils::read.csv(
  file.path(raw_edge_dir, "manifest.csv"),
  colClasses = "character", na.strings = character(),
  encoding = "UTF-8", check.names = FALSE
)

raw_edge_body <- function(file) {
  path <- file.path(raw_edge_dir, file)
  if (endsWith(file, ".hex")) {
    return(edge_hex_bytes(readLines(path), file))
  }
  readBin(path, "raw", file.size(path))
}

# The six readers, each with a token it takes; chatgpt and claude fix theirs.
raw_reader_tokens <- list(
  google = "FooBot", bing = "bingbot", yandex = "Yandex",
  rfc9309 = "FooBot", chatgpt = NULL, claude = NULL
)

raw_evaluate <- function(body, url, reader) {
  token <- raw_reader_tokens[[reader]]
  if (is.null(token)) {
    return(robots_evaluate_text_v1(body, url, reader = reader))
  }
  robots_evaluate_text_v1(body, url, token, reader = reader)
}

# "User-agent: *", then "Disallow: /a<NUL>b".
nul_body <- as.raw(c(
  charToRaw("User-agent: *\nDisallow: /a"), 0x00, charToRaw("b\n")
))

test_that("a raw body equals its character form on every fixture and reader", {
  checked <- 0L
  for (i in seq_len(nrow(raw_edge_manifest))) {
    row <- raw_edge_manifest[i, ]
    bytes <- raw_edge_body(row$body_file)
    if (any(bytes == as.raw(0L))) {
      next
    }
    text <- rawToChar(bytes)
    Encoding(text) <- "bytes"
    url <- paste0("https://example.com", row$path)
    Encoding(url) <- "UTF-8"
    for (reader in names(raw_reader_tokens)) {
      expect_identical(
        raw_evaluate(bytes, url, reader), raw_evaluate(text, url, reader),
        label = paste(row$id, reader)
      )
      checked <- checked + 1L
    }
  }
  expect_gt(checked, 500L)
})

test_that("a NUL body reaches bing and yandex with its NUL", {
  stripped <- rawToChar(nul_body[nul_body != as.raw(0L)])
  url <- "https://example.com/ab"
  # The rfc9309 matcher (ROBO-tcgppljp) reads a line holding a NUL as
  # malformed under `p` (rfc9309-matcher.md 4.2, `nul`), so it allows too.
  for (reader in c("bing", "yandex", "rfc9309")) {
    with_nul <- raw_evaluate(nul_body, url, reader)$results
    without <- raw_evaluate(stripped, url, reader)$results
    expect_identical(with_nul$matcher_status, "evaluated", label = reader)
    expect_identical(with_nul$url_decision, "allow", label = reader)
    expect_identical(without$url_decision, "disallow", label = reader)
  }
  # The Google parser ends the line at its NUL, so the rule is "/a": it
  # disallows /ac too, which the NUL-stripped rule "/ab" would allow.
  # ChatGPT-User obeys only the OAI-SearchBot group, so the group names both.
  stacked <- as.raw(c(
    charToRaw("User-agent: *\nUser-agent: OAI-SearchBot\nDisallow: /a"),
    0x00, charToRaw("b\n")
  ))
  stacked_stripped <- rawToChar(stacked[stacked != as.raw(0L)])
  for (reader in c("google", "chatgpt", "claude")) {
    cut <- raw_evaluate(stacked, "https://example.com/ac", reader)$results
    expect_identical(cut$url_decision, "disallow", label = reader)
    expect_identical(cut$matched_line, 3L, label = reader)
    expect_identical(
      raw_evaluate(stacked_stripped, "https://example.com/ac", reader)$
        results$url_decision,
      "allow", label = reader
    )
  }
})

test_that("a raw body's attributes are not stored with its bytes", {
  named <- structure(nul_body, names = rep("x", length(nul_body)))
  x <- robots_evaluate_text_v1(named, "https://example.com/ab", "FooBot",
                               reader = "google")
  y <- robots_evaluate_text_v1(nul_body, "https://example.com/ab", "FooBot",
                               reader = "google")
  expect_identical(x, y)
})

test_that("a supplied raw body decides as the same bytes fetched", {
  local_fake_ssrfr(function(req) {
    fake_response(status_code = 200L, url = req$url, body = nul_body)
  })
  columns <- c(
    "url_decision", "reason", "matcher_status", "matcher_backend",
    "matched_line", "group_token", "group_selection"
  )
  # The google ruleset uses a fetched 200's rules (the bing ruleset leaves a
  # 200 undecided), so each parser is compared under it.
  for (backend in c("google", "bing", "yandex", "rfc9309")) {
    token <- raw_reader_tokens[[backend]]
    fetched <- robots_evaluate_url_v1(
      "http://example.test/ab", token, "google", backend
    )$results
    supplied <- robots_evaluate_text_v1(
      nul_body, "http://example.test/ab", token, "google", backend
    )$results
    expect_identical(fetched$matcher_status, "evaluated", label = backend)
    expect_identical(supplied[columns], fetched[columns], label = backend)
    expect_identical(
      supplied$matched_rule_value_raw, fetched$matched_rule_value_raw,
      label = backend
    )
  }
})

test_that("the evidence stores the raw body's bytes and size", {
  x <- robots_evaluate_text_v1(nul_body, "https://example.com/ab", "FooBot",
                               reader = "google")
  expect_identical(x$evidence$stored_bytes, length(nul_body))
  expect_identical(robots_evaluate_text_v1(
    raw(), "https://example.com/a", "FooBot", reader = "google"
  )$results$url_decision, "allow")
})

test_that("allowed_by_robots_text() takes a raw body as Google reads it", {
  x <- allowed_by_robots_text(nul_body, "https://example.com/ab", "FooBot")
  expect_false(x$results$allowed)
  expect_identical(x$robots$body[[1L]], nul_body)
  text <- "User-agent: *\nDisallow: /x\n"
  expect_identical(
    allowed_by_robots_text(charToRaw(text), "https://example.com/x", "b"),
    allowed_by_robots_text(text, "https://example.com/x", "b")
  )
})

test_that("a robots_txt that is neither raw nor one string still errors", {
  for (bad in list(1L, NA_character_, c("a", "b"), list("a"), NULL)) {
    expect_error(
      robots_evaluate_text_v1(bad, "https://example.com/", "FooBot",
                              reader = "google"),
      class = "robotstxtr_invalid_robots_txt"
    )
    expect_error(
      allowed_by_robots_text(bad, "https://example.com/", "b"),
      class = "robotstxtr_invalid_robots_txt"
    )
  }
})
