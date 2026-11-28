# The reader x token model (ROBO-bqfdoimn, design/reader-token-model.md).
#
# The pin of today's output comes first (section 5): the results of today's
# supported pairs, restricted to the column set the results had before the
# reader model, digested with the seam pin's canonical form
# (helper-matcher-seam-pin-bukqpjli.R). Every backend is crossed with every
# ruleset, each with its recorded tokens (google: every token), on the three
# matrix bodies and on fetched status cells, and the two agent presets read
# ChatGPT-User and Claude-User. The legacy adapter's output on the google
# pairs and the presets is pinned the same way. The digests were recorded
# before any source change; after it they hold on calls with no reader and
# with the matching reader, and for `reader = "chatgpt"` and `"claude"`
# after the one normalization that undoes the rename (pin_unrename()).

# The results columns before the reader model, in their order.
pin_columns <- c(
  "input_id", "url", "robots_product_token", "robots_policy_ruleset",
  "policy_ruleset_revision", "matcher_backend", "matcher_backend_revision",
  "matcher_availability", "http_user_agent", "acquisition_timeout_seconds",
  "acquisition_max_bytes", "redirect_limit", "ssrf_guard",
  "https_downgrade_guard", "policy_body_limit_bytes", "source_id",
  "evidence_status", "policy_status", "policy_action", "policy_reason",
  "policy_provenance", "policy_source", "policy_note", "matcher_status",
  "url_decision", "reason", "matched_line", "matched_rule_type",
  "matched_rule_value", "matcher_input_bytes", "matcher_body_truncated",
  "error_stage", "error_class", "error_message", "group_token",
  "matcher_url", "url_preprocessing_note", "preprocessing_disagreement",
  "disagreement_clients", "matched_rule_value_raw"
)

# The `*` group every body ends with. `Allow: /dir/index.html` allows
# `/dir/` through Google's index.html shortcut, unless a reader strips the
# trailing slash; `Disallow: /q?x=/` stops matching once a reader encodes
# the query's `/`.
matrix_star_group <- paste0(
  "User-agent: *\nDisallow: /private\nAllow: /dir/index.html\n",
  "Disallow: /dir\nDisallow: /q?x=/\n"
)

# The three fixture shapes: a `*`-only file; a file naming every recorded
# token (and RandomBot) in one group, OAI-SearchBot in another, then `*`;
# and Googlebot (and GoogleOther) plus `*`, where Googlebot-Image's parent
# group decides under the google layer.
matrix_bodies <- list(
  star = matrix_star_group,
  named = paste0(
    "User-agent: Googlebot\nUser-agent: bingbot\nUser-agent: adidxbot\n",
    "User-agent: Yandex\nUser-agent: YandexAdditionalBot\n",
    "User-agent: ChatGPT-User\nUser-agent: Claude-User\n",
    "User-agent: ClaudeBot\nUser-agent: RandomBot\nDisallow: /named\n\n",
    "User-agent: OAI-SearchBot\nDisallow: /oai\n\n",
    matrix_star_group
  ),
  parent = paste0(
    "User-agent: Googlebot\nDisallow: /named\n\n",
    "User-agent: GoogleOther\nDisallow: /oai\n\n",
    matrix_star_group
  )
)

matrix_paths <- c(
  "/named", "/private", "/oai", "/public", "/dir/", "/q?x=/a", "/%7euser/",
  "/a b"
)

# Today's supported tokens per backend, with a case variant of a recorded
# one; the rfc9309 backend has no matcher, so any token.
pin_tokens <- list(
  google = c(
    "Googlebot", "Googlebot-Image", "AdsBot-Google", "RandomBot",
    "googlebot-image"
  ),
  bing = c("bingbot", "adidxbot", "BINGBOT"),
  yandex = c("Yandex", "YandexAdditionalBot", "yandexadditionalbot"),
  rfc9309 = c("RandomBot", "Googlebot")
)

# Fetched cells: the named body on a 200, the `*` body on 206, 404, 429 and
# 503, and a 600,000-byte body cut at the default `max_bytes`.
pin_hosts <- c("s200", "s206", "s404", "s429", "s503", "big")

pin_handler <- function(req) {
  host <- sub("^http://([^.]+)\\..*$", "\\1", req$url)
  switch(
    host,
    s200 = fake_response(200L, body = matrix_bodies$named),
    big = fake_response(200L, body = seam_big_body(600000L)),
    fake_response(as.integer(sub("^s", "", host)), body = matrix_star_group)
  )
}

pin_grid <- function(paths, tokens) {
  expand.grid(path = paths, token = tokens, stringsAsFactors = FALSE)
}

# `...` is passed to both facades: the ruleset and backend, or a preset.
pin_text_frames <- function(tokens, ...) {
  lapply(matrix_bodies, function(body) {
    grid <- pin_grid(matrix_paths, tokens)
    robots_evaluate_text_v1(
      body, paste0("https://example.com", grid$path), grid$token, ...
    )$results
  })
}

pin_url_frame <- function(tokens, ...) {
  local_fake_ssrfr(pin_handler)
  grid <- expand.grid(
    host = pin_hosts, path = c("/named", "/private", "/dir/"),
    token = tokens, stringsAsFactors = FALSE
  )
  withCallingHandlers(
    robots_evaluate_url_v1(
      paste0("http://", grid$host, ".test", grid$path), grid$token, ...,
      fetch_user_agent = "reader-pin/1.0"
    )$results,
    robotstxtr_claude_host_refused = function(w) invokeRestart("muffleWarning")
  )
}

pin_digest <- function(frames) {
  parts <- vapply(
    frames, function(frame) seam_digest(frame[pin_columns]), character(1L)
  )
  seam_digest(data.frame(part = unname(parts), stringsAsFactors = FALSE))
}

# The pair's frames without a reader, or, with `reader`, the reader's call
# leaving the ruleset and backend to it.
pin_pair_frames <- function(ruleset, backend, reader = NULL) {
  tokens <- pin_tokens[[backend]]
  if (is.null(reader)) {
    return(c(
      pin_text_frames(tokens, ruleset, backend),
      list(url = pin_url_frame(tokens, ruleset, backend))
    ))
  }
  c(
    pin_text_frames(tokens, reader = reader),
    list(url = pin_url_frame(tokens, reader = reader))
  )
}

pin_pair_digest <- function(ruleset, backend, reader = NULL) {
  pin_digest(pin_pair_frames(ruleset, backend, reader))
}

# The one normalization of section 5, on the agent reader rows only: the
# two columns that carry the renamed name read as before the rename.
pin_unrename <- function(frame) {
  note <- frame$url_preprocessing_note
  note <- gsub("unmeasured for chatgpt:", "unmeasured for chatgpt_user:",
               note, fixed = TRUE)
  note <- gsub("unmeasured for claude:", "unmeasured for claude_user:",
               note, fixed = TRUE)
  frame$url_preprocessing_note <- note
  frame$disagreement_clients <- gsub(
    "not compared under the chatgpt or claude reader",
    "not compared under an agent preset", frame$disagreement_clients,
    fixed = TRUE
  )
  frame
}

pin_preset_frames <- function(reader, token) {
  frames <- c(
    lapply(matrix_bodies, function(body) {
      robots_evaluate_text_v1(
        body, paste0("https://example.com", matrix_paths), reader = reader
      )$results
    }),
    list(
      lower = robots_evaluate_text_v1(
        matrix_bodies$named, paste0("https://example.com", matrix_paths),
        robots_product_token = ascii_lower(token), reader = reader
      )$results,
      url = pin_url_frame(token, reader = reader)
    )
  )
  lapply(frames, pin_unrename)
}

pin_preset_digest <- function(reader, token) {
  pin_digest(pin_preset_frames(reader, token))
}

# The legacy adapter's results, on the named body and the fetched cells.
pin_legacy_digest <- function(...) {
  local_fake_ssrfr(pin_handler)
  text <- robots_evaluate_text_v1(
    matrix_bodies$named, paste0("https://example.com", matrix_paths), ...
  )
  url <- withCallingHandlers(
    robots_evaluate_url_v1(
      paste0("http://", pin_hosts, ".test/dir/"), ...,
      fetch_user_agent = "reader-pin/1.0"
    ),
    robotstxtr_claude_host_refused = function(w) invokeRestart("muffleWarning")
  )
  frames <- list(
    as_legacy_robots_decisions_v1(text)$results,
    as_legacy_robots_decisions_v1(url)$results
  )
  parts <- vapply(frames, seam_digest, character(1L))
  seam_digest(data.frame(part = parts, stringsAsFactors = FALSE))
}

# Recorded before any source change of ROBO-bqfdoimn, at origin/main 116de66.
pin_expected_pairs <- c(
  `google/google` = "a20cb53980c806e41e5e0e198291a378",
  `yandex/google` = "84c1a988f03b8cceb5d0acaf380ebb97",
  `rfc9309/google` = "654a63b8eed73031db045802cef5cf63",
  `bing/google` = "2b8fcc10dda9d367bf93b21a64ae373c",
  `assumed_rfc9309/google` = "2ac96abdccb1fbc3d26bfa3dd1995a1d",
  `google/bing` = "8754d09da6426fe05a051dbb7e6fc73b",
  `yandex/bing` = "6bbbd9265d4f28cb9570b2e1c6a8e139",
  `rfc9309/bing` = "d14c5d18ae3701f658b81b545381b683",
  `bing/bing` = "ad9ca0a19b58fbf62b66ffd00c135600",
  `assumed_rfc9309/bing` = "0da027452b08cd9486525f88becf14ef",
  `google/yandex` = "7121340aa410eea10f9df3312a421b84",
  `yandex/yandex` = "25e146f9f59a7c520aa0aad6b39bafc5",
  `rfc9309/yandex` = "6dfdcbad81e5394f03e6b896afbe0223",
  `bing/yandex` = "6cc5e51388e24965209d4826deeb3a3c",
  `assumed_rfc9309/yandex` = "4323c97b675397731092842dc749f2fe",
  `google/rfc9309` = "067e367cf0456bcc56be1129367ae228",
  `yandex/rfc9309` = "1b6b9d5ec80c2a7a9e91b4d2e6a933d7",
  `rfc9309/rfc9309` = "29cb2db41ee38a018a0f25db40988fe1",
  `bing/rfc9309` = "3d8f07cff3744d8fa339f6bc23cfe356",
  `assumed_rfc9309/rfc9309` = "b52735c324bc2df75dc7de703d22c567"
)

pin_expected_presets <- c(
  chatgpt = "55b5100a9526cd7d04952bb22018b185",
  claude = "2c06d4270860507905c68a91451cad00"
)

pin_expected_legacy <- c(
  google = "783ae7355b056f81296de21deb17de2a",
  chatgpt = "00654870da8a8f1f1e76ffb4ec173cdf",
  claude = "29e0c297f27931e9af423204e28691a0"
)

test_that("today's output on every (ruleset, backend) pair is pinned", {
  for (backend in names(pin_tokens)) {
    for (ruleset in engine_rulesets_v1()) {
      key <- paste(ruleset, backend, sep = "/")
      expect_identical(
        pin_pair_digest(ruleset, backend), pin_expected_pairs[[key]],
        info = key
      )
    }
  }
})

test_that("each engine reader keeps its pair's pinned output", {
  for (reader in c("google", "bing", "yandex", "rfc9309")) {
    key <- paste(reader, reader, sep = "/")
    expect_identical(
      pin_pair_digest(reader, reader, reader = reader),
      pin_expected_pairs[[key]], info = key
    )
  }
})

test_that("the chatgpt and claude readers keep the presets' pinned output", {
  expect_identical(
    pin_preset_digest("chatgpt", "ChatGPT-User"),
    pin_expected_presets[["chatgpt"]]
  )
  expect_identical(
    pin_preset_digest("claude", "Claude-User"),
    pin_expected_presets[["claude"]]
  )
})

test_that("today's legacy adapter output is pinned", {
  expect_identical(
    pin_legacy_digest(
      robots_product_token = "Googlebot-Image",
      robots_policy_ruleset = "google", matcher_backend = "google"
    ),
    pin_expected_legacy[["google"]]
  )
  expect_identical(
    pin_legacy_digest(reader = "chatgpt"), pin_expected_legacy[["chatgpt"]]
  )
  expect_identical(
    pin_legacy_digest(reader = "claude"), pin_expected_legacy[["claude"]]
  )
})
