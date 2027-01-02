# The URL reading API of the v1 facades: `url_normalization` and the
# experimental `url_steps` override (design/adr/0003-url-readings-and-step-
# layer.md sections 3, 5 and 9).
#
# A recipe replaces the reader's URL steps with names from one catalog, run
# in the catalog's order. No recipe, or one equal to the reader's default,
# changes nothing. The disagreement flag is computed only for the "rfc3986"
# and "whatwg" readings alone; any other recipe's flag is not available.
# Every row read through a recipe other than its reader's default carries
# the custom-recipe notice, in place of an agent reader's evidence note.

skip_on_cran()

us_body <- paste0(
  "User-agent: *\n",
  "Allow: /dir/index.html\n",
  "Disallow: /dir/\n",
  "Disallow: /r/café\n",
  "Disallow: /k/\n"
)

us_urls <- c(
  "https://example.com/dir/", "https://example.com/r/café",
  "https://example.com/d/%2e%2e/k/x", "https://example.com/a/./b?q=/x",
  "https://u@example.com/esc/%3cb#f", NA_character_, ""
)

us_text <- function(...) {
  robots_evaluate_text_v1(us_body, us_urls, ...)$results
}

us_notice <- function(steps) {
  paste0("custom url_steps recipe, not a measured reader surface: ", steps)
}

us_custom_clients <- paste0(
  "not available: the url_steps recipe is neither the rfc3986 nor the ",
  "whatwg reading"
)

# The step catalog, in its fixed order (ADR 0003 section 5).
us_catalog <- c(
  "whatwg_serialize", "remove_dot_segments", "escape_high_bytes",
  "uppercase_escapes", "decode_path_escapes", "decode_path_semicolon",
  "decode_path_dot", "decode_path_unreserved", "decode_query_unreserved",
  "encode_path_plus", "strip_trailing_slash", "encode_query_slash",
  "rebuild_query_claude", "rebuild_query_chatgpt"
)

# A refused origin is decided before any request, so the URL facade runs
# offline on it (RFC 6890: a unique-local IPv6 literal).
us_offline_url <- "http://[fd00:ec2::254]/x"

# --- No recipe: the default path, unchanged ---------------------------------

test_that("url_steps = NULL is the call without it, on every reader", {
  expect_identical(
    us_text("Googlebot", "google", "google", url_steps = NULL),
    us_text("Googlebot", "google", "google")
  )
  tokens <- c(google = "Googlebot", bing = "bingbot", yandex = "Yandex",
              rfc9309 = "mybot")
  for (reader in names(tokens)) {
    expect_identical(
      us_text(tokens[[reader]], reader = reader, url_steps = NULL),
      us_text(tokens[[reader]], reader = reader)
    )
  }
  for (reader in c("chatgpt", "claude")) {
    expect_identical(
      us_text(reader = reader, url_steps = NULL), us_text(reader = reader)
    )
  }
})

test_that("a recipe equal to the reader's default changes nothing", {
  # The engine readers' default is the "rfc3986" reading.
  expect_identical(
    us_text("Googlebot", "google", "google",
            url_steps = "remove_dot_segments"),
    us_text("Googlebot", "google", "google")
  )
  # The agent readers keep their own note, the evidence note included,
  # whatever order the caller gives the steps in.
  claude <- us_text(reader = "claude")
  expect_identical(
    us_text(reader = "claude", url_steps = c(
      "rebuild_query_claude", "encode_query_slash", "strip_trailing_slash",
      "uppercase_escapes",
      "decode_path_unreserved", "decode_path_escapes", "uppercase_escapes"
    )),
    claude
  )
  expect_true(any(grepl("unmeasured for claude", claude$url_preprocessing_note,
                        fixed = TRUE)))
  expect_identical(
    us_text(reader = "chatgpt", url_steps = c(
      "uppercase_escapes", "decode_path_escapes", "decode_path_semicolon",
      "decode_path_unreserved", "encode_path_plus", "rebuild_query_chatgpt"
    )),
    us_text(reader = "chatgpt")
  )
})

# --- The catalog and its validation -----------------------------------------

test_that("the contract publishes the catalog in its fixed order", {
  expect_identical(robots_engine_contract_v1()$url_steps, us_catalog)
  expect_identical(robots_engine_contract_v2()$url_steps, us_catalog)
  expect_identical(robots_engine_contract_v1()$url_normalizations,
                   c("rfc3986", "whatwg", "none"))
})

test_that("an unknown, missing or non-character step aborts", {
  for (bad in list("escape_raw_bytes", c("remove_dot_segments", NA),
                   NA_character_, 1L, TRUE, "Escape_High_Bytes")) {
    expect_error(
      us_text("Googlebot", "google", "google", url_steps = bad),
      class = "robotstxtr_invalid_url_steps"
    )
  }
  expect_error(
    robots_evaluate_url_v1(us_offline_url, "mybot", "google", "google",
                           url_steps = "x"),
    class = "robotstxtr_invalid_url_steps"
  )
})

test_that("url_steps beside url_normalization is refused, on any reader", {
  for (norm in c("rfc3986", "whatwg", "none")) {
    expect_error(
      us_text("Googlebot", "google", "google", url_normalization = norm,
              url_steps = "escape_high_bytes"),
      class = "robotstxtr_reader_conflict"
    )
    expect_error(
      us_text("Googlebot", reader = "google", url_normalization = norm,
              url_steps = character()),
      class = "robotstxtr_reader_conflict"
    )
  }
  expect_error(
    us_text(reader = "claude", url_normalization = "none",
            url_steps = "escape_high_bytes"),
    class = "robotstxtr_reader_conflict"
  )
  expect_error(
    robots_evaluate_url_v1(us_offline_url, "mybot", "google", "google",
                           url_normalization = "rfc3986",
                           url_steps = "escape_high_bytes"),
    class = "robotstxtr_reader_conflict"
  )
})

test_that("the steps run in catalog order, whatever order is given", {
  url <- "https://example.com/a/#f"
  for (steps in list(c("strip_trailing_slash", "remove_dot_segments"),
                     c("remove_dot_segments", "strip_trailing_slash"))) {
    row <- robots_evaluate_text_v1(
      "User-agent: *\n", url, "Googlebot", "google", "google",
      url_steps = steps
    )$results
    # remove_dot_segments drops the fragment first, so the slash is then
    # stripped (ADR 0003, "Order").
    expect_identical(row$matcher_url, "https://example.com/a")
    expect_identical(
      row$url_preprocessing_note,
      paste0(
        "fragment dropped (RFC 3986 §3.5); trailing / removed; ",
        us_notice("remove_dot_segments, strip_trailing_slash")
      )
    )
  }
})

# --- The disagreement flag under a recipe -----------------------------------

test_that("a custom recipe's flag is not available, never agreement", {
  for (steps in list(character(), "escape_high_bytes",
                     c("remove_dot_segments", "escape_high_bytes"),
                     c("whatwg_serialize", "remove_dot_segments"))) {
    rows <- us_text("Googlebot", "google", "google", url_steps = steps)
    decided <- !is.na(rows$url_decision)
    expect_identical(sum(decided), 5L)
    expect_true(all(is.na(rows$preprocessing_disagreement[decided])))
    expect_identical(
      rows$disagreement_clients[decided],
      rep(us_custom_clients, sum(decided))
    )
    expect_identical(rows$preprocessing_disagreement[!decided], c(FALSE, FALSE))
  }
})

test_that("the rfc3986 and whatwg readings alone keep the flag", {
  whatwg <- us_text("Googlebot", "google", "google",
                    url_steps = "whatwg_serialize")
  plain <- us_text("Googlebot", "google", "google",
                   url_normalization = "whatwg")
  expect_identical(whatwg$matcher_url, plain$matcher_url)
  expect_identical(whatwg$url_decision, plain$url_decision)
  expect_identical(whatwg$preprocessing_disagreement,
                   plain$preprocessing_disagreement)
  expect_identical(whatwg$disagreement_clients, plain$disagreement_clients)
  expect_true(any(whatwg$preprocessing_disagreement, na.rm = TRUE))
  # Not the reader's default, so the notice follows the reading's note.
  rows <- 1:5
  expected <- ifelse(
    is.na(plain$url_preprocessing_note[rows]),
    us_notice("whatwg_serialize"),
    paste0(plain$url_preprocessing_note[rows], "; ",
           us_notice("whatwg_serialize"))
  )
  expect_identical(whatwg$url_preprocessing_note[rows], expected)
  expect_identical(whatwg$url_preprocessing_note[6:7], c(NA_character_, NA))

  # Under an agent reader the rfc3986 reading alone is compared too.
  chatgpt <- us_text(reader = "chatgpt", url_steps = "remove_dot_segments")
  decided <- !is.na(chatgpt$url_decision)
  expect_false(anyNA(chatgpt$preprocessing_disagreement[decided]))
  expect_false(any(grepl("not compared", chatgpt$disagreement_clients,
                         fixed = TRUE)))
})

# --- The note under a recipe ------------------------------------------------

test_that("an agent reader's evidence note gives way to the notice", {
  rows <- us_text(reader = "claude", url_steps = "escape_high_bytes")
  notes <- rows$url_preprocessing_note[1:5]
  expect_false(any(grepl("unmeasured", notes, fixed = TRUE)))
  expect_true(all(endsWith(notes, us_notice("escape_high_bytes"))))
  # Claude-User's trailing-slash step no longer runs.
  expect_identical(rows$matcher_url[[1L]], "https://example.com/dir/")
  expect_identical(rows$matcher_url[[2L]], "https://example.com/r/caf%C3%A9")
  expect_identical(rows$url_decision[1:2], c("allow", "disallow"))
  expect_identical(rows$disagreement_clients[1:2],
                   rep(us_custom_clients, 2L))
})

test_that("an empty recipe reads the URL as given, with the notice", {
  rows <- us_text("Googlebot", "google", "google", url_steps = character())
  expect_identical(rows$matcher_url, us_urls)
  expect_identical(
    rows$url_preprocessing_note,
    c(rep(us_notice("none, the URL as given"), 5L), NA, NA)
  )
})

test_that("the URL facade passes url_steps to the matcher URL", {
  # Refused before any request; the row still carries the URL a matcher
  # would have read.
  url <- "http://[fd00:ec2::254]/café"
  steps <- robots_evaluate_url_v1(url, "mybot", "google", "google",
                                  url_steps = "escape_high_bytes")$results
  plain <- robots_evaluate_url_v1(url, "mybot", "google", "google")$results
  expect_identical(steps$matcher_url, "http://[fd00:ec2::254]/caf%C3%A9")
  expect_identical(plain$matcher_url, url)
  expect_identical(steps$url_decision, plain$url_decision)
})

test_that("the agent byte steps run under any reader", {
  row <- robots_evaluate_text_v1(
    "User-agent: *\n", "https://example.com/a/b/?q=%3c/x",
    "Googlebot", reader = "google",
    url_steps = c("uppercase_escapes", "encode_query_slash")
  )$results
  expect_identical(row$matcher_url, "https://example.com/a/b/?q=%3C%2Fx")
  expect_identical(
    row$url_preprocessing_note,
    paste0(
      "percent-escape hex digits uppercased; / in the query encoded as %2F; ",
      us_notice("uppercase_escapes, encode_query_slash")
    )
  )
})

test_that("a URL whatwg cannot parse says only that step left it as given", {
  # Later steps still change it, so the note must not say "evaluated as
  # given" while matcher_url differs from the input.
  urls <- c("https://example.com/r/caf\xe9", "http://[::1/é")
  rows <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /r/caf%E9\n", urls, "Googlebot", "google",
    "google", url_steps = c("whatwg_serialize", "escape_high_bytes")
  )$results
  expect_identical(
    rows$matcher_url,
    c("https://example.com/r/caf%E9", "http://[::1/%C3%A9")
  )
  expect_identical(
    rows$url_preprocessing_note,
    rep(paste0(
      "not a valid WHATWG URL: whatwg_serialize left it as given; ",
      "raw bytes at or above 0x80 escaped as upper-case %HH; ",
      us_notice("whatwg_serialize, escape_high_bytes")
    ), 2L)
  )
  expect_false(any(grepl("evaluated as given", rows$url_preprocessing_note,
                         fixed = TRUE)))
})

test_that("a clause two steps both write appears once in the note", {
  row <- robots_evaluate_text_v1(
    "User-agent: *\n", "/r/café", "Googlebot", "google", "google",
    url_steps = us_catalog
  )$results
  expect_identical(row$matcher_url, "/r/caf%C3%A9")
  expect_identical(
    row$url_preprocessing_note,
    paste0(
      "no authority: path read from the first /; ",
      "WHATWG URL serialization changed the URL; ",
      us_notice(toString(us_catalog))
    )
  )
})

# --- 2048-byte URL length cap for disagreement comparison --------------------

test_that("URLs over 2048 bytes skip rfc3986-vs-whatwg disagreement check", {
  # Include /%2e%2e/no so WHATWG collapses the escaped dot-segment to /no and
  # flips the decision against Disallow: /no, proving comparison actually runs
  # at 2048 B and WHATWG serialization still runs above 2048 B.
  prefix <- "https://example.com/"
  suffix <- "/%2e%2e/no"
  at_cap <- paste0(
    prefix, strrep("a", 2048L - nchar(prefix) - nchar(suffix)), suffix
  )
  over_cap <- paste0(
    prefix, strrep("a", 2049L - nchar(prefix) - nchar(suffix)), suffix
  )
  expect_identical(nchar(at_cap, type = "bytes"), 2048L)
  expect_identical(nchar(over_cap, type = "bytes"), 2049L)

  res <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /no\n", c(at_cap, over_cap),
    "FooBot", "google", "google"
  )$results
  expect_identical(res$preprocessing_disagreement, c(TRUE, NA))
  expect_identical(
    res$disagreement_clients[[2L]],
    "not compared: URL longer than 2048 bytes"
  )

  # Under explicit url_normalization = "whatwg", even >2048 B is serialized.
  w <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /no\n", over_cap,
    "FooBot", "google", "google", url_normalization = "whatwg"
  )$results
  expect_identical(w$matcher_url, "https://example.com/no")
  expect_identical(w$url_decision, "disallow")
})

# --- Per-batch URL preprocessing deduplication --------------------------------

test_that("repeated URLs in a batch match single-row evaluation across modes", {
  utf8_cafe <- "https://example.com/r/caf\u00e9"
  latin1_cafe <- iconv(utf8_cafe, from = "UTF-8", to = "latin1")
  Encoding(latin1_cafe) <- "latin1"
  urls <- c(
    "https://example.com/a/./b",
    "https://example.com/d/%2e%2e/no",
    utf8_cafe,
    latin1_cafe,
    "http://[::1/bad",
    "",
    NA_character_
  )
  rep_idx <- c(1L, 3L, 4L, 2L, 1L, 5L, 3L, 6L, 7L, 2L, 4L, 1L)
  batch_urls <- urls[rep_idx]
  body <- paste0(
    "User-agent: *\n",
    "Disallow: /no\n",
    "Disallow: /r/caf%C3%A9\n"
  )

  for (mode in c("rfc3986", "whatwg", "none")) {
    batched <- robots_evaluate_text_v1(
      body, batch_urls, "Googlebot", "google", "google",
      url_normalization = mode
    )$results
    singles <- do.call(rbind, lapply(urls, function(u) {
      robots_evaluate_text_v1(
        body, u, "Googlebot", "google", "google", url_normalization = mode
      )$results
    }))
    expected <- singles[rep_idx, , drop = FALSE]
    expected$input_id <- seq_len(nrow(expected))
    rownames(expected) <- NULL
    rownames(batched) <- NULL
    expect_identical(batched, expected, info = mode)
    expect_identical(
      Encoding(batched$matcher_url),
      Encoding(expected$matcher_url),
      info = paste(mode, "encoding")
    )
  }

  for (reader in c("claude", "chatgpt", "gemini")) {
    batched <- robots_evaluate_text_v1(
      body, batch_urls, reader = reader
    )$results
    singles <- do.call(rbind, lapply(urls, function(u) {
      robots_evaluate_text_v1(body, u, reader = reader)$results
    }))
    expected <- singles[rep_idx, , drop = FALSE]
    expected$input_id <- seq_len(nrow(expected))
    rownames(expected) <- NULL
    rownames(batched) <- NULL
    expect_identical(batched, expected, info = reader)
  }
})

test_that("repeated URLs preprocess once per distinct URL in a batch", {
  # None of them has the shortcut of url_readings_v1().
  urls <- rep(c(
    "https://example.com/a/./b%2e",
    "https://example.com/d/%2e%2e/no",
    "https://example.com/r/caf\u00e9\\b"
  ), 20L)
  body <- "User-agent: *\nDisallow: /no\n"
  counts <- new.env(parent = emptyenv())
  counts$rfc3986 <- 0L
  counts$whatwg <- 0L

  orig_rfc <- rfc3986_matcher_url_v1
  orig_whatwg <- whatwg_matcher_url_v1
  local_mocked_bindings(
    rfc3986_matcher_url_v1 = function(url) {
      counts$rfc3986 <- counts$rfc3986 + 1L
      orig_rfc(url)
    },
    whatwg_matcher_url_v1 = function(url, serialized) {
      counts$whatwg <- counts$whatwg + 1L
      orig_whatwg(url, serialized)
    },
    .package = "robotstxtr"
  )

  res <- robots_evaluate_text_v1(
    body, urls, "Googlebot", "google", "google", url_normalization = "rfc3986"
  )$results
  expect_identical(nrow(res), 60L)
  expect_identical(counts$rfc3986, 3L)
  expect_identical(counts$whatwg, 3L)
})

test_that("the matchers agree on what a URL without a scheme is (#141)", {
  # A "://" after the first `/` or `?` belongs to the path or the query.
  urls <- c(
    "/go", "/go?u=https://b.test/private",
    "a.test/go?u=https://b.test/private", "/go/https://b.test/private",
    "//a.test/private", "a.test?next=/private",
    "a.test/go#https://b.test/private"
  )
  n <- length(urls)
  read <- function(backend, mode) {
    robots_evaluate_text_v1(
      "User-agent: *\nDisallow: /private\n", urls, "FooBot",
      robots_policy_ruleset = "rfc9309", matcher_backend = backend,
      url_normalization = mode
    )$results
  }
  for (mode in c("none", "rfc3986", "whatwg")) {
    google <- read("google", mode)
    expect_identical(google$url_decision,
                     replace(rep("allow", n), 5L, "disallow"), info = mode)
    for (backend in c("bing", "yandex")) {
      rows <- read(backend, mode)
      info <- paste(backend, mode)
      expect_identical(rows$reason, rep("invalid_request_target", n),
                       info = info)
      expect_identical(rows$url_decision, rep(NA_character_, n), info = info)
    }
  }
})

test_that("\"whatwg\" keeps the case of an escape in the query (#142)", {
  body <- "User-agent: *\nDisallow: /s?u=%2fprivate\n"
  url <- "https://a.test/s?u=%2fprivate"
  for (mode in c("rfc3986", "whatwg", "none")) {
    for (backend in c("google", "bing", "yandex")) {
      row <- robots_evaluate_text_v1(
        body, url, "FooBot", "google", backend, url_normalization = mode
      )$results
      info <- paste(mode, backend)
      expect_identical(row$url_decision, "allow", info = info)
      expect_identical(row$matcher_url, url, info = info)
      expect_identical(row$url_preprocessing_note, NA_character_, info = info)
      expect_false(isTRUE(row$preprocessing_disagreement), info = info)
    }
  }
  # As Node 26 serializes them: https://url.spec.whatwg.org/#query-state. Not a
  # named vector: R would translate the names, and the C locale has no "\u00e9".
  given <- c(
    "http://a.test/%2f?q=%2f%2F&r=%aB",
    "http://a.test/?q=100%private",
    "http://a.test/?a b%e9'\u00e9\"",
    "http://a.test/?%\tae \n#%ff",
    "http://a.test/?%ae \n",
    "http://a.test/?%2f?%3f#a?%3f",
    "http://a.test/#?%2f",
    "http://a.test/?"
  )
  serialized <- c(
    "http://a.test/%2f?q=%2f%2F&r=%aB",
    "http://a.test/?q=100%private",
    "http://a.test/?a%20b%e9%27%C3%A9%22",
    "http://a.test/?%ae%20#%ff",
    "http://a.test/?%ae",
    "http://a.test/?%2f?%3f#a?%3f",
    "http://a.test/#?%2f",
    "http://a.test/?"
  )
  expect_identical(sub("#.*$", "", whatwg_serialize_v1(given)),
                   sub("#.*$", "", serialized))
})
