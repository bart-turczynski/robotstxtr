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

skip_slow_tier() # ROBO-vtckabwd: helper-slow-tier.R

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
# one; the rfc9309 backend takes any token.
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

# Since U4 the bing and yandex adapters report `group_token`, which was NA
# on every bing and yandex row when the digests were recorded. Resetting it
# to NA on those rows alone must give the recorded digest: every other
# column of a recorded token's row, its decision included, is unchanged
# (design/reader-token-model.md section 8, U4). The matrix below checks the
# values `group_token` now takes.
pin_digest <- function(frames) {
  parts <- vapply(frames, function(frame) {
    bounded <- frame$matcher_backend %in% c("bing", "yandex")
    frame$group_token[bounded] <- NA_character_
    seam_digest(seam_pre_matcher_view(frame)[pin_columns])
  }, character(1L))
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
# The bing and yandex pairs were re-pinned by ROBO-jtsmzesl for the new
# matcher_backend_revision (robotstxtbing 0.2.0, robotstxtyandex 0.3.1):
# with the old revision strings put back, each frame gives its old digest.
pin_expected_pairs <- c(
  `google/google` = "a20cb53980c806e41e5e0e198291a378",
  `yandex/google` = "84c1a988f03b8cceb5d0acaf380ebb97",
  `rfc9309/google` = "654a63b8eed73031db045802cef5cf63",
  `bing/google` = "2b8fcc10dda9d367bf93b21a64ae373c",
  `assumed_rfc9309/google` = "2ac96abdccb1fbc3d26bfa3dd1995a1d",
  `google/bing` = "eb62390544aa88b9bef7930a45f0ea56",
  `yandex/bing` = "c3cead841a2dff6e80bca5bb057c6cd2",
  `rfc9309/bing` = "c1ec17d24bd4b331135ce7b119cbcdac",
  `bing/bing` = "ea07cc7432fe231d306a98ec675e15cc",
  `assumed_rfc9309/bing` = "487dd3b24ee8d16ae1f0deef38e38d7c",
  `google/yandex` = "9e91bb25afe9e6650acd04ab083d2d54",
  `yandex/yandex` = "bbf67988d0fb9a67ccd6c1440fc2493b",
  `rfc9309/yandex` = "141be35ac3bdee713a5200ddc53e814c",
  `bing/yandex` = "6d328afe056ee05ad7546974b1242e68",
  `assumed_rfc9309/yandex` = "ec7eab5d917476709d49627b1e7c7906",
  `google/rfc9309` = "067e367cf0456bcc56be1129367ae228",
  `yandex/rfc9309` = "1b6b9d5ec80c2a7a9e91b4d2e6a933d7",
  `rfc9309/rfc9309` = "29cb2db41ee38a018a0f25db40988fe1",
  `bing/rfc9309` = "3d8f07cff3744d8fa339f6bc23cfe356",
  `assumed_rfc9309/rfc9309` = "b52735c324bc2df75dc7de703d22c567"
)

# December 2026: only the agent pins move for measured HTTP codes and
# measured-but-unmodeled raw-space notes. All engine-pair pins stay fixed.
pin_expected_presets <- c(
  chatgpt = "72748172434828f068b5ddc0f1a29452",
  claude = "bd09bcf95f139a39c14ce7495702ab4d"
)

pin_expected_legacy <- c(
  google = "783ae7355b056f81296de21deb17de2a",
  chatgpt = "38c16d51a40592925b56109b13a4c472",
  claude = "264558b6732cbf11dcec696807419a7a"
)

test_that("today's output on every (ruleset, backend) pair is pinned", {
  # The pins predate the rfc9309 matcher (ROBO-tcgppljp): see
  # seam_pre_matcher_view().
  local_pre_rfc9309_matcher()
  for (backend in names(pin_tokens)) {
    for (ruleset in engine_rulesets_v1()) {
      key <- file.path(ruleset, backend)
      expect_identical(
        pin_pair_digest(ruleset, backend), pin_expected_pairs[[key]],
        info = key
      )
    }
  }
})

test_that("each engine reader keeps its pair's pinned output", {
  local_pre_rfc9309_matcher()
  for (reader in c("google", "bing", "yandex", "rfc9309")) {
    key <- file.path(reader, reader)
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

# ---- The matrix: reader x token x fixture shape (section 8, item 2) -------

# The exact strings of section 4.2 and 4.3, as the spec gives them, and
# the matrix rows, one per line, kept whole for reading.
# nolint start: line_length_linter.
spec_sources <- c(
  S1 = "https://developers.google.com/crawling/docs/crawlers-fetchers/google-common-crawlers",
  S2 = "https://developers.google.com/crawling/docs/crawlers-fetchers/google-special-case-crawlers",
  S3 = "design/engine-profiles.md#group-selection",
  S4 = "design/engine-profiles.md#group-selection-bing",
  S5 = "design/engine-profiles.md#group-selection-yandex",
  S7 = "agent-view-research:converters/openai.md",
  S8 = "agent-view-research:access-and-blocklists/claude-blocklist.md",
  S9 = "agent-view-research:access-and-blocklists/claude-blocklist.md",
  S10 = "design/engine-profiles.md#agent-presets",
  S11 = "BING-qbleilcu",
  S12 = "YDX-vmsxfcsc",
  S13 = "design/rfc9309-matcher.md#group-selection",
  S14 = "agent-view-research:rendering/google.md"
)

spec_notes <- list(
  N1 = "ChatGPT-User obeys the OAI-SearchBot group, never its own or `*` (observed, agent-view-research:converters/openai.md, 2026-11-13 to 16 and 2026-12-02)",
  N2 = "ClaudeBot's own crawl left Google's parser on three recorded classes: a `Crawl-delay` line ending stacked `User-agent` lines (rl51), a group named `ClaudeBot/1.0` (rl53) and `DisallowAITraining` not read as `Disallow` (rl59) (observed 2026-11-22, AGEN-sutozgdb), and this reader applies Claude-User's parser to it (assumed)",
  N3 = "Yandex documents a `Yandex` group between a Yandex robot's own group and `*`, which this mode does not model",
  N4 = "msnbot is not a recorded Bing token: the 2012 tier in which bingbot falls back to a `msnbot` group is contradicted (robotstxtr backend-evidence-inventory row nc-msnbot), so this row reads msnbot as any other token",
  N5 = function(reader, measured_token) {
    sprintf("The %s reader's URL steps and status and size cells were measured on %s and are assumed for this token", reader, measured_token)
  },
  N7 = "Claude-User was observed obeying its own group, also over a `*` group (2026-10-31, 2026-11-08, 2026-12-02 and 2026-12-07), and `*` in a file naming no other crawler (2026-11-16), and not obeying a group naming only Claude-SearchBot, ClaudeBot, anthropic-ai, claude-web, Claude, Anthropic, Claude- or OAI-SearchBot in a file with no `*` group (2026-12-02 and 2026-12-07), and was not observed with a group naming another crawler, nor with one of those beside a `*` group: that such a group does not bind it is Google's rule, inferred",
  N8 = "ChatGPT-User was observed with groups naming OAI-SearchBot, ChatGPT-User, GPTBot and `*` (AGEN-anxylhbt, 2026-11-13 to 16, and AGEN-ypakknxh, 2026-12-07) and ChatGPT, OpenAI and OAI (AGEN-hpjulvuu, 2026-12-07, counting API refusals of unconfirmed wording, without which one chat ask about 80 min after the read supports it), not with a group naming another crawler: that such a group does not bind it is inferred",
  N9 = "GoogleAgent-URLContext was observed obeying a `Google-Extended` group (in any case, and beside a group naming itself) and `*` in a file naming no other crawler, and not obeying a group naming only OAI-SearchBot and Claude-User, or a lone GoogleAgent-URLContext, Google-Agent or Google group (the Gemini API only), in a file with no `*` group (2026-11-20, 2026-12-08 and 2026-12-09), and was not observed with a group naming another crawler, nor with one of those or a `Google-Extended` group beside a `*` group: that such a group does not bind it, and that a `Google-Extended` group binds it over a `*` group, are inferred"
)

spec_note <- function(ids, value = NULL) {
  measured <- c(chatgpt = "ChatGPT-User", claude = "Claude-User")
  out <- vapply(ids, function(id) {
    note <- spec_notes[[id]]
    if (id == "N5") note(value, measured[[value]]) else note
  }, character(1L))
  if (length(out) == 0L) NA_character_ else paste(out, collapse = "; ")
}

# One row per (reader, token): its mode, tier, source id and notes, and,
# per body (star, named, parent), the group that decides: for a google
# backend row the `group_token` ("NA" for none); for bing and yandex
# "own", "star" or "none", whose `group_token` is the caller's token, "*"
# or NA. Since U4 an unrecorded bing or yandex token is decided by the
# core's generic mode, which names a group by its whole value only: msnbot
# and YandexImages read `*` on the named body (its `Yandex` group does not
# widen to YandexImages).
matrix_expectations <- utils::read.csv(text = paste(
  "reader,token,mode,tier,src,notes,star,named,parent",
  "google,Googlebot,exact_else_wildcard,documented,S3,,*,Googlebot,Googlebot",
  "google,Googlebot-Image,exact_else_parent_else_wildcard,documented,S1,,*,Googlebot,Googlebot",
  "google,AdsBot-Google,exact_only,documented,S2,,NA,NA,NA",
  "google,bingbot,exact_else_wildcard,documented,S3,,*,bingbot,*",
  "google,RandomBot,exact_else_wildcard,documented,S3,,*,RandomBot,*",
  "bing,bingbot,exact_or_suffix_else_wildcard,tester_observed,S4,,star,own,star",
  "bing,adidxbot,exact_only,tester_observed,S4,,none,own,none",
  "bing,Yandex,exact_else_wildcard,project_behavior,S11,,star,own,star",
  "bing,Googlebot,exact_else_wildcard,project_behavior,S11,,star,own,own",
  "bing,RandomBot,exact_else_wildcard,project_behavior,S11,,star,own,star",
  "bing,msnbot,exact_else_wildcard,project_behavior,S11,N4,star,star,star",
  "yandex,Yandex,prefix_else_wildcard,tester_observed,S5,,star,own,star",
  "yandex,YandexAdditionalBot,exact_only,tester_observed,S5,,none,own,none",
  "yandex,bingbot,exact_else_wildcard,project_behavior,S12,,star,own,star",
  "yandex,Googlebot,exact_else_wildcard,project_behavior,S12,,star,own,own",
  "yandex,RandomBot,exact_else_wildcard,project_behavior,S12,,star,own,star",
  "yandex,YandexImages,exact_else_wildcard,project_behavior,S12,N3,star,star,star",
  "chatgpt,ChatGPT-User,exact_only,observed,S7,N1,NA,OAI-SearchBot,NA",
  "chatgpt,OAI-SearchBot,exact_else_wildcard,application_choice,S10,N5,*,OAI-SearchBot,*",
  "chatgpt,Googlebot,exact_else_wildcard,application_choice,S10,N5,*,Googlebot,Googlebot",
  "chatgpt,Googlebot-Image,exact_else_wildcard,application_choice,S10,N5,*,*,*",
  "chatgpt,RandomBot,exact_else_wildcard,application_choice,S10,N5,*,RandomBot,*",
  "claude,Claude-User,exact_else_wildcard,observed,S8,,*,Claude-User,*",
  "claude,ClaudeBot,exact_else_wildcard,assumed,S9,N2 N5,*,ClaudeBot,*",
  "claude,Googlebot,exact_else_wildcard,application_choice,S10,N5,*,Googlebot,Googlebot",
  "claude,RandomBot,exact_else_wildcard,application_choice,S10,N5,*,RandomBot,*",
  sep = "\n"
), colClasses = "character", na.strings = character())
# nolint end

matrix_check_paths <- c("/named", "/private", "/oai")

# The measured tokens' rows whose deciding case no probe covered
# (ROBO-wnctbqcu), per check path; every other row keeps the tier above.
# On the named body both measured tokens' rows are observed: Claude-User's
# own group, also where it allows beside `*` (ROBO-gcurzngy), and the
# OAI-SearchBot group beside a group naming ChatGPT-User and no
# OAI-SearchBot (ROBO-ljqhrlgx). On the parent body `*` or no group decides
# beside groups naming other crawlers.
matrix_inferred <- list(
  `claude Claude-User parent` = rep(TRUE, 3L),
  `chatgpt ChatGPT-User parent` = rep(TRUE, 3L)
)

matrix_tiers <- function(e, body) {
  inferred <- matrix_inferred[[paste(e$reader, e$token, body)]]
  if (is.null(inferred)) inferred <- rep(FALSE, 3L)
  notes <- strsplit(e$notes, " ", fixed = TRUE)[[1L]]
  extra <- if (e$reader == "claude") "N7" else "N8"
  list(
    tier = ifelse(inferred, "inferred", e$tier),
    note = vapply(inferred, function(x) {
      spec_note(if (x) c(notes, extra) else notes, e$reader)
    }, character(1L))
  )
}

# The paths a google-backend row disallows, from the group that decided.
google_disallowed <- function(body, group) {
  if (identical(group, "NA")) {
    return(character())
  }
  if (identical(group, "*")) {
    return("/private")
  }
  if (identical(group, "OAI-SearchBot")) {
    return("/oai")
  }
  "/named"
}

bounded_disallowed <- function(group) {
  switch(group, own = "/named", star = "/private", none = character())
}

matrix_frame <- function(reader, token, body) {
  robots_evaluate_text_v1(
    matrix_bodies[[body]], paste0("https://example.com", matrix_check_paths),
    token, reader = reader
  )$results
}

test_that("each reader x its tokens, another engine's and RandomBot", {
  for (k in seq_len(nrow(matrix_expectations))) {
    e <- matrix_expectations[k, ]
    for (body in names(matrix_bodies)) {
      info <- paste(e$reader, e$token, body)
      r <- matrix_frame(e$reader, e$token, body)
      expect_identical(r$reader, rep(e$reader, 3L), info = info)
      if (e$reader == "rfc9309") next
      expect_identical(r$group_selection, rep(e$mode, 3L), info = info)
      tiers <- matrix_tiers(e, body)
      expect_identical(r$group_selection_provenance, tiers$tier, info = info)
      expect_identical(r$group_selection_source,
                       rep(spec_sources[[e$src]], 3L), info = info)
      expect_identical(r$group_note, tiers$note, info = info)
      group <- e[[body]]
      if (e$reader %in% c("bing", "yandex")) {
        expect_identical(
          r$group_token,
          rep(switch(group, own = e$token, star = "*", none = NA_character_),
              3L),
          info = info
        )
        expect_true(all(is.na(r$error_class)), info = info)
        disallowed <- bounded_disallowed(group)
      } else {
        expect_identical(
          r$group_token,
          rep(if (group == "NA") NA_character_ else group, 3L),
          info = info
        )
        disallowed <- google_disallowed(body, group)
      }
      expect_identical(r$matcher_status, rep("evaluated", 3L), info = info)
      expect_identical(
        r$url_decision,
        ifelse(matrix_check_paths %in% disallowed, "disallow", "allow"),
        info = info
      )
    }
  }
})

# U4's discriminators (design/reader-token-model.md section 8, item 4): the
# recorded tokens keep their own profile, and the generic mode widens
# nothing. `/a` is disallowed by the named group and `/` by `*`.
u4_decide <- function(body, token, backend) {
  r <- robots_evaluate_text_v1(
    body, "https://example.com/a", token, reader = backend
  )$results
  c(r$matcher_status, r$url_decision, r$group_token)
}

test_that("exact_only recorded tokens never read `*` under EvaluateToken", {
  star <- "User-agent: *\nDisallow: /\n"
  cases <- list(c("bing", "adidxbot"), c("yandex", "YandexAdditionalBot"))
  for (case in cases) {
    expect_identical(
      u4_decide(star, case[[2L]], case[[1L]]),
      c("evaluated", "allow", NA_character_), info = case[[2L]]
    )
  }
  # An unrecorded token on the same body reads `*`.
  for (backend in c("bing", "yandex")) {
    expect_identical(u4_decide(star, "RandomBot", backend),
                     c("evaluated", "disallow", "*"), info = backend)
  }
})

test_that("B2 and the prefix rule stay recorded; the generic mode is exact", {
  b2 <- "User-agent: bingbot/2.0\nDisallow: /a\n\nUser-agent: *\nAllow: /\n"
  yx <- "User-agent: Yandex\nDisallow: /a\n\nUser-agent: *\nAllow: /\n"
  # The named tier reports the caller's token, not the group's value.
  expect_identical(u4_decide(b2, "bingbot", "bing"),
                   c("evaluated", "disallow", "bingbot"))
  expect_identical(u4_decide(yx, "YandexBot", "yandex"),
                   c("evaluated", "disallow", "YandexBot"))
  # A generic token has no suffix or prefix widening: `*` decides.
  expect_identical(u4_decide(b2, "bingbotx", "bing"),
                   c("evaluated", "allow", "*"))
  expect_identical(u4_decide(yx, "YandexImages", "yandex"),
                   c("evaluated", "allow", "*"))
  # The generic mode compares the whole value ASCII case-insensitively.
  named <- "User-agent: RANDOMBOT\nDisallow: /a\n\nUser-agent: *\nAllow: /\n"
  for (backend in c("bing", "yandex")) {
    expect_identical(u4_decide(named, "randombot", backend),
                     c("evaluated", "disallow", "randombot"), info = backend)
  }
  # A body with no group for the token and no `*` decides by default.
  other <- "User-agent: Googlebot\nDisallow: /\n"
  for (backend in c("bing", "yandex")) {
    expect_identical(u4_decide(other, "RandomBot", backend),
                     c("evaluated", "allow", NA_character_), info = backend)
  }
})

test_that("rfc9309 takes any token and routes no row to another matcher", {
  # The rfc9309 matcher decides since ROBO-tcgppljp (capability_unavailable,
  # with every selection column NA, before): RFC 9309 section 2.2.1's
  # selection, labeled application_choice from S13.
  for (token in c("RandomBot", "Googlebot", "bingbot", "ClaudeBot")) {
    for (body in names(matrix_bodies)) {
      info <- paste(token, body)
      r <- matrix_frame("rfc9309", token, body)
      expect_identical(r$matcher_status, rep("evaluated", 3L), info = info)
      expect_identical(r$matcher_backend, rep("rfc9309", 3L))
      expect_identical(r$robots_policy_ruleset, rep("rfc9309", 3L))
      own <- body == "named" || (body == "parent" && token == "Googlebot")
      expect_identical(r$group_token, rep(if (own) token else "*", 3L),
                       info = info)
      expect_identical(
        r$url_decision,
        if (own) c("disallow", "allow", "allow") else
          c("allow", "disallow", "allow"),
        info = info
      )
      expect_identical(r$group_selection, rep("exact_else_wildcard", 3L))
      expect_identical(r$group_selection_provenance,
                       rep("application_choice", 3L))
      expect_identical(r$group_selection_source,
                       rep(spec_sources[["S13"]], 3L))
      expect_true(all(is.na(r$group_note)), info = info)
    }
  }
  # A cell that decides before the matcher is not_needed, not routed; its
  # selection columns still say what the backend would apply.
  local_fake_ssrfr(function(req) fake_response(404L))
  r <- robots_evaluate_url_v1(
    "http://example.test/x", "RandomBot", reader = "rfc9309",
    fetch_user_agent = "reader-test/1.0"
  )$results
  expect_identical(r$matcher_status, "not_needed")
  expect_identical(r$url_decision, "allow")
  expect_identical(r$policy_action, "allow_all")
  expect_identical(r$group_selection, "exact_else_wildcard")
  expect_identical(r$rfc9309_basis, NA_character_)
})

test_that("a call without a reader on a reader's pair equals the reader's", {
  tokens <- list(
    google = c("Googlebot", "Googlebot-Image", "AdsBot-Google", "bingbot",
               "RandomBot"),
    bing = c("bingbot", "adidxbot", "Yandex", "RandomBot", "msnbot",
             "bingbot/2.0"),
    yandex = c("Yandex", "YandexAdditionalBot", "bingbot", "RandomBot",
               "YandexImages", "Yandex/1.0"),
    rfc9309 = c("RandomBot", "Googlebot", "*")
  )
  for (reader in names(tokens)) {
    for (body in matrix_bodies) {
      grid <- pin_grid(matrix_paths, tokens[[reader]])
      urls <- paste0("https://example.com", grid$path)
      with_reader <- robots_evaluate_text_v1(
        body, urls, grid$token, reader = reader
      )$results
      without <- robots_evaluate_text_v1(
        body, urls, grid$token, reader, reader
      )$results
      expect_identical(with_reader$reader, rep(reader, nrow(grid)))
      expect_true(all(is.na(without$reader)))
      with_reader$reader <- without$reader
      expect_identical(with_reader, without, info = reader)
    }
  }
})

# ---- Every line of the table in section 2.4 ---------------------------------

selection_of <- function(token, ruleset, backend, reader = NULL) {
  r <- if (is.null(reader)) {
    robots_evaluate_text_v1(matrix_bodies$named, "https://example.com/x",
                            token, ruleset, backend)$results
  } else {
    robots_evaluate_text_v1(matrix_bodies$named, "https://example.com/x",
                            token, reader = reader)$results
  }
  unlist(r[c("group_selection", "group_selection_provenance",
             "group_selection_source", "group_note")])
}

expect_selection <- function(got, mode, tier, source, note = NA_character_,
                             info = NULL) {
  expect_identical(
    unname(got), c(mode, tier, source, note), info = info
  )
}

test_that("the google backend's lines of the table in 2.4", {
  crawler <- google_crawler_tokens_v1()
  parents <- crawler$crawler_token[!is.na(crawler$parent_token)]
  ignore <- crawler$crawler_token[is.na(crawler$parent_token)]
  expect_length(parents, 7L)
  expect_length(ignore, 4L)
  for (reader in list(NULL, "google")) {
    for (token in parents) {
      expect_selection(
        selection_of(token, "google", "google", reader),
        "exact_else_parent_else_wildcard", "documented", spec_sources[["S1"]],
        info = token
      )
    }
    for (token in ignore) {
      expect_selection(
        selection_of(token, "google", "google", reader),
        "exact_only", "documented", spec_sources[["S2"]], info = token
      )
    }
    for (token in c("Googlebot", "RandomBot", "ClaudeBot", "Yandex")) {
      expect_selection(
        selection_of(token, "google", "google", reader),
        "exact_else_wildcard", "documented", spec_sources[["S3"]],
        info = token
      )
    }
  }
  # Without a reader, every other ruleset with the google backend: the
  # plain matcher's mode, the 11 table tokens included.
  for (ruleset in c("yandex", "rfc9309", "bing", "assumed_rfc9309")) {
    for (token in c(crawler$crawler_token, "RandomBot")) {
      expect_selection(
        selection_of(token, ruleset, "google"),
        "exact_else_wildcard", "documented", spec_sources[["S3"]],
        info = paste(ruleset, token)
      )
    }
  }
})

test_that("the agent readers' lines of the table in 2.4", {
  # The named body's own ChatGPT-User group is separate from its
  # OAI-SearchBot group, a deciding case observed on 2026-12-07
  # (ROBO-ljqhrlgx).
  expect_selection(
    selection_of("ChatGPT-User", reader = "chatgpt"),
    "exact_only", "observed", spec_sources[["S7"]], spec_note("N1")
  )
  expect_selection(
    selection_of("GPTBot", reader = "chatgpt"),
    "exact_else_wildcard", "application_choice", spec_sources[["S10"]],
    spec_note("N5", "chatgpt")
  )
  # On the named body Claude-User's own group allows /x beside a `*` group,
  # observed on 2026-12-07 (ROBO-gcurzngy); the deciding-case tests below
  # pin the inferred ones.
  expect_selection(
    selection_of("Claude-User", reader = "claude"),
    "exact_else_wildcard", "observed", spec_sources[["S8"]]
  )
  expect_selection(
    selection_of("ClaudeBot", reader = "claude"),
    "exact_else_wildcard", "assumed", spec_sources[["S9"]],
    spec_note(c("N2", "N5"), "claude")
  )
  expect_selection(
    selection_of("Claude-SearchBot", reader = "claude"),
    "exact_else_wildcard", "application_choice", spec_sources[["S10"]],
    spec_note("N5", "claude")
  )
})

test_that("the bing and yandex lines of the table in 2.4, under any ruleset", {
  for (ruleset in engine_rulesets_v1()) {
    expect_selection(
      selection_of("bingbot", ruleset, "bing"),
      "exact_or_suffix_else_wildcard", "tester_observed", spec_sources[["S4"]],
      info = ruleset
    )
    expect_selection(
      selection_of("adidxbot", ruleset, "bing"),
      "exact_only", "tester_observed", spec_sources[["S4"]], info = ruleset
    )
    expect_selection(
      selection_of("RandomBot", ruleset, "bing"),
      "exact_else_wildcard", "project_behavior", spec_sources[["S11"]],
      info = ruleset
    )
    expect_selection(
      selection_of("msnbot", ruleset, "bing"),
      "exact_else_wildcard", "project_behavior", spec_sources[["S11"]],
      spec_note("N4"), info = ruleset
    )
    # YandexBot and its alias Yandex (ROBO-hegmdbon).
    for (token in c("YandexBot", "yandexbot", "Yandex")) {
      expect_selection(
        selection_of(token, ruleset, "yandex"),
        "prefix_else_wildcard", "tester_observed", spec_sources[["S5"]],
        info = paste(ruleset, token)
      )
    }
    expect_selection(
      selection_of("YandexAdditionalBot", ruleset, "yandex"),
      "exact_only", "tester_observed", spec_sources[["S5"]], info = ruleset
    )
    expect_selection(
      selection_of("RandomBot", ruleset, "yandex"),
      "exact_else_wildcard", "project_behavior", spec_sources[["S12"]],
      info = ruleset
    )
    for (token in c("YandexImages", "YANDEXMOBILEBOT")) {
      expect_selection(
        selection_of(token, ruleset, "yandex"),
        "exact_else_wildcard", "project_behavior", spec_sources[["S12"]],
        spec_note("N3"), info = paste(ruleset, token)
      )
    }
    # N3 and N4 key on their own backend only.
    expect_selection(
      selection_of("msnbot", ruleset, "yandex"),
      "exact_else_wildcard", "project_behavior", spec_sources[["S12"]],
      info = ruleset
    )
    expect_selection(
      selection_of("YandexImages", ruleset, "bing"),
      "exact_else_wildcard", "project_behavior", spec_sources[["S11"]],
      info = ruleset
    )
    expect_selection(
      selection_of("RandomBot", ruleset, "rfc9309"),
      "exact_else_wildcard", "application_choice", spec_sources[["S13"]],
      info = ruleset
    )
  }
})

test_that("a token the screen refuses has no selection on any backend", {
  for (backend in engine_matchers_v1()) {
    for (ruleset in engine_rulesets_v1()) {
      for (token in c("bingbot/2.0", "*", "123", "Yandex Bot", "")) {
        expect_selection(
          selection_of(token, ruleset, backend),
          NA_character_, NA_character_, NA_character_,
          info = paste(backend, ruleset, token)
        )
      }
    }
  }
  r <- robots_evaluate_text_v1(
    matrix_bodies$named, NA_character_, "Googlebot", "google", "google"
  )$results
  expect_true(is.na(r$group_selection))
  expect_true(is.na(r$group_note))
})

test_that("the selection columns are set when the policy skips the matcher", {
  local_fake_ssrfr(function(req) {
    if (grepl("^http://gap\\.", req$url)) {
      fake_response(200L, body = matrix_star_group)
    } else {
      fake_response(404L)
    }
  })
  r <- robots_evaluate_url_v1(
    "http://gap.test/x", "bingbot", reader = "bing",
    fetch_user_agent = "reader-test/1.0"
  )$results
  expect_identical(r$policy_status, "documentation_gap")
  expect_identical(r$matcher_status, "not_evaluated")
  expect_identical(r$group_selection, "exact_or_suffix_else_wildcard")
  expect_identical(r$group_selection_provenance, "tester_observed")
  y <- robots_evaluate_url_v1(
    "http://missing.test/x", "YandexAdditionalBot", reader = "yandex",
    fetch_user_agent = "reader-test/1.0"
  )$results
  expect_identical(y$matcher_status, "not_needed")
  expect_identical(y$group_selection, "exact_only")
  expect_identical(y$group_selection_source, spec_sources[["S5"]])
  g <- robots_evaluate_url_v1(
    "http://missing.test/x", "AdsBot-Google", reader = "google",
    fetch_user_agent = "reader-test/1.0"
  )$results
  expect_identical(g$policy_action, "allow_all")
  expect_identical(g$group_selection, "exact_only")
  expect_identical(g$group_selection_source, spec_sources[["S2"]])
})

# ---- The redirect and its negative controls (4.3) ---------------------------

test_that("N1 keys on the caller's token, with or without an OAI group", {
  three <- paste0(
    "User-agent: OAI-SearchBot\nDisallow: /oai\n\n",
    "User-agent: ChatGPT-User\nDisallow: /own\n\n",
    "User-agent: *\nDisallow: /star\n"
  )
  urls <- paste0("https://example.com", c("/oai", "/own", "/star"))
  r <- robots_evaluate_text_v1(three, urls, reader = "chatgpt")$results
  expect_identical(r$group_token, rep("OAI-SearchBot", 3L))
  expect_identical(r$url_decision, c("disallow", "allow", "allow"))
  # The ChatGPT-User group beside the OAI-SearchBot group neither adds nor
  # lifts a block (AGEN-ypakknxh, ROBO-ljqhrlgx): every row is observed.
  expect_identical(r$group_note, rep(spec_note("N1"), 3L))
  expect_identical(r$group_selection_provenance, rep("observed", 3L))
  expect_identical(r$group_selection_source, rep(spec_sources[["S7"]], 3L))
  # No OAI-SearchBot group: allowed, no group, and the note still says why.
  none <- robots_evaluate_text_v1(
    "User-agent: ChatGPT-User\nDisallow: /\n\nUser-agent: *\nDisallow: /\n",
    "https://example.com/x", reader = "chatgpt"
  )$results
  expect_identical(none$url_decision, "allow")
  expect_true(is.na(none$group_token))
  expect_identical(none$group_note, spec_note("N1"))
  # The caller's OAI-SearchBot picks its own group: nothing is redirected.
  own <- robots_evaluate_text_v1(
    three, urls, "OAI-SearchBot", reader = "chatgpt"
  )$results
  expect_identical(own$group_token, rep("OAI-SearchBot", 3L))
  expect_identical(own$group_note, rep(spec_note("N5", "chatgpt"), 3L))
  expect_false(any(grepl("obeys the OAI-SearchBot group", own$group_note,
                         fixed = TRUE)))
  # A case variant of ChatGPT-User is ChatGPT-User.
  lower <- robots_evaluate_text_v1(
    three, urls[[1L]], "chatgpt-user", reader = "chatgpt"
  )$results
  expect_identical(lower$group_token, "OAI-SearchBot")
  expect_identical(lower$group_note, spec_note("N1"))
  # No N1 without the chatgpt reader, nor on another backend.
  plain <- robots_evaluate_text_v1(
    three, urls, "ChatGPT-User", "google", "google"
  )$results
  expect_identical(plain$group_token, rep("ChatGPT-User", 3L))
  expect_true(all(is.na(plain$group_note)))
})

test_that("N1 is set on chatgpt rows the status cell leaves undecided", {
  local_fake_ssrfr(function(req) fake_response(402L))
  r <- robots_evaluate_url_v1(
    "http://example.test/x", reader = "chatgpt",
    fetch_user_agent = "reader-test/1.0"
  )$results
  expect_identical(r$policy_status, "documentation_gap")
  expect_true(is.na(r$url_decision))
  expect_identical(r$group_note, spec_note("N1"))
})

# ---- The deciding case's tier (ROBO-wnctbqcu) -------------------------------

# Synthetic bodies, one per deciding case of the measured tokens. `window`
# names OAI-AdsBot only past Google's 512,000-byte window, which the
# matcher never reads.
deciding_bodies <- list(
  sibling = "User-agent: ClaudeBot\nDisallow: /\n",
  own_star = paste0(
    "User-agent: Claude-User\nDisallow: /a\n\n",
    "User-agent: *\nDisallow: /b\n"
  ),
  star = "User-agent: *\nDisallow: /b\n",
  own = "User-agent: Claude-User\nDisallow: /a\n",
  # A `*` stacked in Claude-User's group opens no `*` group; stacked with
  # another crawler it does.
  own_stacked_star = "User-agent: Claude-User\nUser-agent: *\nDisallow: /a\n",
  own_sibling_star = paste0(
    "User-agent: Claude-User\nDisallow: /a\n\n",
    "User-agent: ClaudeBot\nUser-agent: *\nDisallow: /b\n"
  ),
  # The tokens whose group alone was measured not to bind Claude-User
  # (ROBO-gcurzngy): the other three siblings, and the root tokens.
  siblings = paste0(
    "User-agent: Claude-SearchBot\nDisallow: /\n\n",
    "User-agent: anthropic-ai\nDisallow: /\n\n",
    "User-agent: claude-web\nDisallow: /\n"
  ),
  roots = paste0(
    "User-agent: Claude\nDisallow: /\n\nUser-agent: Anthropic\n",
    "Disallow: /\n\nUser-agent: Claude-\nDisallow: /\n"
  ),
  # A sibling's group beside a real `*` group, which no file paired, and
  # a measured sibling beside an unmeasured token.
  sibling_star = paste0(
    "User-agent: ClaudeBot\nDisallow: /\n\n",
    "User-agent: *\nDisallow: /b\n"
  ),
  sibling_google = paste0(
    "User-agent: ClaudeBot\nDisallow: /\n\n",
    "User-agent: Googlebot\nDisallow: /\n"
  ),
  empty = "",
  bom = "\xef\xbb\xbfUser-agent: ClaudeBot\nDisallow: /\n",
  oai = "User-agent: OAI-SearchBot\nDisallow: /\n",
  stacked = paste0(
    "User-agent: ChatGPT-User\nUser-agent: OAI-SearchBot\nDisallow: /\n"
  ),
  oai_star = paste0(
    "User-agent: OAI-SearchBot\nDisallow: /a\n\n",
    "User-agent: *\nDisallow: /\n"
  ),
  oai_gptbot = paste0(
    "User-agent: OAI-SearchBot\nDisallow: /a\n\n",
    "User-agent: GPTBot\nDisallow: /\n"
  ),
  oai_ads = paste0(
    "User-agent: OAI-SearchBot\nDisallow: /a\n\n",
    "User-agent: OAI-AdsBot\nDisallow: /\n"
  ),
  # A ChatGPT-User group that names no OAI-SearchBot, beside an OAI-SearchBot
  # group (ROBO-aqtwemee): the OAI-SearchBot group decides, observed on
  # 2026-12-07 (AGEN-ypakknxh, ROBO-ljqhrlgx).
  oai_sep = paste0(
    "User-agent: OAI-SearchBot\nDisallow: /a\n\n",
    "User-agent: ChatGPT-User\nDisallow: /b\n"
  ),
  oai_sep_lower = paste0(
    "user-agent: oai-searchbot\nDisallow: /a\n\n",
    "user-agent: chatgpt-user\nDisallow: /b\n"
  ),
  oai_sep_gptbot = paste0(
    "User-agent: OAI-SearchBot\nDisallow: /a\n\n",
    "User-agent: ChatGPT-User\nUser-agent: GPTBot\nDisallow: /b\n"
  ),
  oai_sep_window = paste0(
    "User-agent: OAI-SearchBot\nDisallow: /a\n",
    strrep("# pad\n", 100000L),
    "User-agent: ChatGPT-User\nDisallow: /b\n"
  ),
  chatgpt_own = "User-agent: ChatGPT-User\nDisallow: /\n",
  star_all = "User-agent: *\nDisallow: /\n",
  gptbot = "User-agent: GPTBot\nDisallow: /\n",
  measured_trio = paste0(
    "User-agent: ChatGPT-User\nDisallow: /\n\nUser-agent: GPTBot\n",
    "Disallow: /\n\nUser-agent: *\nDisallow: /\n"
  ),
  ads = "User-agent: OAI-AdsBot\nDisallow: /\n",
  agent = "User-agent: ChatGPT-Agent\nDisallow: /\n",
  # The root tokens measured not to bind ChatGPT-User (AGEN-hpjulvuu), and
  # one beside an unmeasured token.
  chatgpt_root = "User-agent: ChatGPT\nDisallow: /\n",
  openai = "User-agent: OpenAI\nDisallow: /\n",
  oai_root = "User-agent: OAI\nDisallow: /\n",
  chatgpt_ads = paste0(
    "User-agent: ChatGPT\nDisallow: /\n\n",
    "User-agent: OAI-AdsBot\nDisallow: /\n"
  ),
  window = paste0(
    "User-agent: *\nDisallow: /a\n", strrep("# pad\n", 100000L),
    "User-agent: OAI-AdsBot\nDisallow: /\n"
  )
)
Encoding(deciding_bodies$bom) <- "UTF-8"

# One row per case: the reader, its token ("" for the reader's default),
# the body, the path, and the decision, group and tier it gives.
# nolint start: line_length_linter.
deciding_cases <- utils::read.csv(text = paste(
  "reader,token,body,path,decision,group,tier",
  "claude,,sibling,/x,allow,*,observed",
  "claude,,siblings,/x,allow,*,observed",
  "claude,,roots,/x,allow,*,observed",
  "claude,,oai,/x,allow,*,observed",
  "claude,,sibling_star,/x,allow,*,inferred",
  "claude,,sibling_star,/b,disallow,*,inferred",
  "claude,,sibling_google,/x,allow,*,inferred",
  "claude,,gptbot,/x,allow,*,inferred",
  "claude,,own_star,/b,allow,Claude-User,observed",
  "claude,,own_star,/a,disallow,Claude-User,observed",
  "claude,,star,/b,disallow,*,observed",
  "claude,,own,/c,allow,Claude-User,observed",
  "claude,,own,/a,disallow,Claude-User,observed",
  "claude,,own_stacked_star,/x,allow,Claude-User,observed",
  "claude,,own_stacked_star,/a,disallow,Claude-User,observed",
  "claude,,own_sibling_star,/x,allow,Claude-User,observed",
  "claude,,empty,/x,allow,*,observed",
  "claude,,bom,/x,allow,*,observed",
  "claude,claude-user,sibling,/x,allow,*,observed",
  "claude,claude-user,sibling_star,/x,allow,*,inferred",
  "claude,ClaudeBot,sibling,/x,disallow,ClaudeBot,assumed",
  "claude,ClaudeBot,own_star,/b,disallow,*,assumed",
  "claude,RandomBot,sibling,/x,allow,*,application_choice",
  "claude,RandomBot,own_star,/b,disallow,*,application_choice",
  "chatgpt,,oai,/x,disallow,OAI-SearchBot,observed",
  "chatgpt,,stacked,/x,disallow,OAI-SearchBot,observed",
  "chatgpt,,oai_star,/x,allow,OAI-SearchBot,observed",
  "chatgpt,,oai_gptbot,/x,allow,OAI-SearchBot,observed",
  "chatgpt,,oai_ads,/x,allow,OAI-SearchBot,observed",
  "chatgpt,,oai_sep,/a,disallow,OAI-SearchBot,observed",
  "chatgpt,,oai_sep,/x,allow,OAI-SearchBot,observed",
  "chatgpt,,oai_sep_lower,/a,disallow,OAI-SearchBot,observed",
  "chatgpt,,oai_sep_gptbot,/a,disallow,OAI-SearchBot,observed",
  "chatgpt,,oai_sep_window,/x,allow,OAI-SearchBot,observed",
  "chatgpt,,chatgpt_own,/x,allow,NA,observed",
  "chatgpt,,star_all,/x,allow,NA,observed",
  "chatgpt,,gptbot,/x,allow,NA,observed",
  "chatgpt,,measured_trio,/x,allow,NA,observed",
  "chatgpt,,empty,/x,allow,NA,observed",
  "chatgpt,,window,/x,allow,NA,observed",
  "chatgpt,,ads,/x,allow,NA,inferred",
  "chatgpt,,agent,/x,allow,NA,inferred",
  "chatgpt,,chatgpt_root,/x,allow,NA,observed",
  "chatgpt,,openai,/x,allow,NA,observed",
  "chatgpt,,oai_root,/x,allow,NA,observed",
  "chatgpt,,chatgpt_ads,/x,allow,NA,inferred",
  "chatgpt,chatgpt-user,ads,/x,allow,NA,inferred",
  "chatgpt,GPTBot,ads,/x,allow,*,application_choice",
  "google,Claude-User,sibling,/x,allow,*,documented",
  "google,ChatGPT-User,ads,/x,allow,*,documented",
  sep = "\n"
), colClasses = "character", na.strings = character())
# nolint end

# The notes each case's row carries.
deciding_notes <- function(e) {
  if (e$reader == "google") {
    return(NA_character_)
  }
  token <- if (e$token == "") {
    agent_preset_measured_token_v1(e$reader)
  } else {
    e$token
  }
  ids <- switch(
    ascii_lower(token),
    `chatgpt-user` = "N1",
    `claude-user` = character(),
    claudebot = c("N2", "N5"),
    "N5"
  )
  # An inferred row says what was and was not measured, after the others.
  if (e$tier == "inferred") {
    ids <- c(ids, if (e$reader == "claude") "N7" else "N8")
  }
  spec_note(ids, e$reader)
}

deciding_row <- function(e) {
  url <- paste0("https://example.com", e$path)
  body <- deciding_bodies[[e$body]]
  if (e$token == "") {
    robots_evaluate_text_v1(body, url, reader = e$reader)$results
  } else {
    robots_evaluate_text_v1(body, url, e$token, reader = e$reader)$results
  }
}

test_that("each deciding case of a measured token carries its own tier", {
  for (k in seq_len(nrow(deciding_cases))) {
    e <- deciding_cases[k, ]
    info <- paste(e$reader, e$token, e$body, e$path)
    r <- deciding_row(e)
    expect_identical(r$matcher_status, "evaluated", info = info)
    expect_identical(r$url_decision, e$decision, info = info)
    expect_identical(
      r$group_token, if (e$group == "NA") NA_character_ else e$group,
      info = info
    )
    expect_identical(r$group_selection_provenance, e$tier, info = info)
    expect_identical(r$group_note, deciding_notes(e), info = info)
  }
})

test_that("the tier of a NUL or invalid UTF-8 group line follows the parse", {
  # The line is cut at its NUL (ClaudeBot) or names its leading run before
  # the invalid byte (Claude): either way another token, as the matcher
  # reads it, and one whose group was measured not to bind Claude-User
  # (ROBO-gcurzngy).
  nul <- c(charToRaw("User-agent: ClaudeBot"), as.raw(0L),
           charToRaw("x\nDisallow: /\n"))
  bad <- c(charToRaw("User-agent: Claude"), as.raw(0xffL),
           charToRaw("Bot\nDisallow: /\n"))
  for (body in list(nul, bad)) {
    r <- robots_evaluate_text_v1(body, "https://example.com/x",
                                 reader = "claude")$results
    expect_identical(r$url_decision, "allow")
    expect_identical(r$group_token, "*")
    expect_identical(r$group_selection_provenance, "observed")
    expect_true(is.na(r$group_note))
  }
  # Cut at its NUL, an unmeasured token stays one.
  google <- c(charToRaw("User-agent: Googlebot"), as.raw(0L),
              charToRaw("x\nDisallow: /\n"))
  r <- robots_evaluate_text_v1(google, "https://example.com/x",
                               reader = "claude")$results
  expect_identical(r$group_selection_provenance, "inferred")
  expect_identical(r$group_note, spec_note("N7"))
  # A value with no leading token character names nothing.
  none <- robots_evaluate_text_v1(
    "User-agent: /x\nDisallow: /\n\nUser-agent: *bot\nDisallow: /\n",
    "https://example.com/x", reader = "claude"
  )$results
  expect_identical(none$group_token, "*")
  expect_identical(none$group_selection_provenance, "observed")
})

test_that("a ChatGPT-User value cut at its NUL names ChatGPT-User", {
  # The group line is cut at its NUL, so the separate group names
  # ChatGPT-User and no OAI-SearchBot, as the parse reads it (ROBO-aqtwemee),
  # a case observed since 2026-12-07 (ROBO-ljqhrlgx).
  body <- c(
    charToRaw("User-agent: OAI-SearchBot\nDisallow: /a\n\n"),
    charToRaw("User-agent: ChatGPT-User"), as.raw(0L),
    charToRaw("x\nDisallow: /b\n")
  )
  r <- robots_evaluate_text_v1(
    body, c("https://example.com/a", "https://example.com/x"),
    reader = "chatgpt"
  )$results
  expect_identical(r$url_decision, c("disallow", "allow"))
  expect_identical(r$group_token, c("OAI-SearchBot", "OAI-SearchBot"))
  expect_identical(r$group_selection_provenance, c("observed", "observed"))
  expect_identical(r$group_note, rep(spec_note("N1"), 2L))
})

test_that("the structural scan reads Google's `*` rule and parses once", {
  agents <- google_body_agents_v1(charToRaw(paste0(
    "User-agent: * extra\nUser-agent: *bot\nUser-agent: ClaudeBot/1.0\n",
    "useragent: Claude-User\nUser-agent: ClaudeBot\n"
  )))
  expect_true(agents$global)
  expect_identical(agents$tokens, c("claudebot", "claude-user"))
  # Each named group's tokens, as the group is stacked in the body.
  apart_groups <- google_body_agents_v1(charToRaw(paste0(
    "User-agent: OAI-SearchBot\nDisallow: /a\n\n",
    "User-agent: ChatGPT-User\nUser-agent: GPTBot\nDisallow: /b\n"
  )))
  expect_identical(
    apart_groups$groups,
    list("oai-searchbot", c("chatgpt-user", "gptbot"))
  )
  expect_false(google_body_agents_v1(charToRaw("User-agent: *bot\n"))$global)
  # A `*` stacked with one of `own` opens no `*` group; a rule line before
  # the first agent line starts no group.
  stacked <- charToRaw(
    "Disallow: /q\nUser-agent: Claude-User\nUser-agent: *\nDisallow: /a\n"
  )
  expect_true(google_body_agents_v1(stacked)$global)
  expect_false(google_body_agents_v1(stacked, "claude-user")$global)
  apart <- charToRaw(paste0(
    "User-agent: Claude-User\nDisallow: /a\nUser-agent: *\nAllow: /\n"
  ))
  expect_true(google_body_agents_v1(apart, "claude-user")$global)
  seen <- new.env()
  seen$calls <- 0L
  real <- google_body_agents_v1
  local_mocked_bindings(google_body_agents_v1 = function(body, ...) {
    seen$calls <- seen$calls + 1L
    real(body, ...)
  })
  robots_evaluate_text_v1(
    deciding_bodies$sibling, paste0("https://example.com/", 1:5),
    reader = "claude"
  )
  expect_identical(seen$calls, 1L)
})

test_that("a Sitemap or Crawl-delay line keeps Claude-User and `*` stacked", {
  # Neither line ends the agent list, so the `*` rule binds Claude-User: the
  # rows are the stacked case's (observed), not Google's own-group rule.
  for (line in c("Sitemap: https://example.com/s.xml", "Crawl-delay: 5")) {
    body <- paste0(
      "User-agent: Claude-User\n", line, "\nUser-agent: *\nDisallow: /a\n"
    )
    expect_false(google_body_agents_v1(charToRaw(body), "claude-user")$global)
    r <- robots_evaluate_text_v1(
      body, paste0("https://example.com/", c("a", "b")), reader = "claude"
    )$results
    expect_identical(r$url_decision, c("disallow", "allow"))
    expect_identical(r$group_selection_provenance, c("observed", "observed"))
  }
})

test_that("a chatgpt row the matcher never read keeps the pair's tier", {
  # Both hosts serve the same body naming OAI-AdsBot. The 200 is read and
  # decided by Google's rule (inferred); the unmeasured 402 stays a gap
  # the matcher never reads, so its tier stays the pair's in the same call.
  local_fake_ssrfr(function(req) {
    code <- if (grepl("^http://read\\.", req$url)) 200L else 402L
    fake_response(code, body = deciding_bodies$ads)
  })
  r <- robots_evaluate_url_v1(
    c("http://read.test/x", "http://gap.test/x"), reader = "chatgpt",
    fetch_user_agent = "reader-test/1.0"
  )$results
  expect_identical(r$matcher_status, c("evaluated", "not_evaluated"))
  expect_identical(r$policy_status, c("evaluated", "documentation_gap"))
  expect_true(all(is.na(r$group_token)))
  expect_identical(r$group_selection_provenance, c("inferred", "observed"))
  expect_identical(
    r$group_note, c(spec_note(c("N1", "N8")), spec_note("N1"))
  )
})

# A control, not a proof: a refused row never reaches the matcher rows.
test_that("a claude size refusal keeps the pair's tier", {
  head <- "User-agent: ClaudeBot\nDisallow: /\n"
  body <- paste0(head, strrep("#", 500001L - nchar(head, type = "bytes")))
  r <- withCallingHandlers(
    robots_evaluate_text_v1(body, "https://example.com/x",
                            reader = "claude")$results,
    robotstxtr_claude_host_refused = function(w) invokeRestart("muffleWarning")
  )
  expect_identical(r$policy_action, "disallow_all")
  expect_identical(r$matcher_status, "not_needed")
  expect_identical(r$group_selection_provenance, "observed")
  expect_true(is.na(r$group_note))
})

# ---- The notes: exact strings and join order (4.3) --------------------------

test_that("each note is its exact string and splits back on \"; \"", {
  ids <- c("N1", "N2", "N3", "N4", "N7", "N8", "N9")
  for (id in ids) {
    expect_identical(reader_group_note_v1(id), spec_notes[[id]], info = id)
  }
  expect_identical(
    reader_group_note_v1("N5", "chatgpt"),
    spec_notes$N5("chatgpt", "ChatGPT-User")
  )
  expect_identical(
    reader_group_note_v1("N5", "claude"),
    spec_notes$N5("claude", "Claude-User")
  )
  # N6, the refusal note of an unrecorded bing or yandex token, was
  # retired by U4, when the generic mode was bound; its id is not reused.
  expect_null(reader_group_note_v1("N6", "bing"))
  all_notes <- c(
    vapply(ids, reader_group_note_v1, character(1L)),
    reader_group_note_v1("N5", "chatgpt"), reader_group_note_v1("N5", "claude")
  )
  expect_false(any(grepl(";", all_notes, fixed = TRUE)))
  expect_false(any(grepl("[.]$", all_notes)))
  joined <- paste(all_notes, collapse = "; ")
  expect_identical(strsplit(joined, "; ", fixed = TRUE)[[1L]],
                   unname(all_notes))
  # The join order on the rows: N2 before N5; N3 and N4 stand alone since
  # U4 (section 4.3: "After U4 they carry N3 or N4 alone").
  claudebot <- selection_of("ClaudeBot", reader = "claude")[["group_note"]]
  expect_identical(
    strsplit(claudebot, "; ", fixed = TRUE)[[1L]],
    c(spec_notes$N2, spec_notes$N5("claude", "Claude-User"))
  )
  family <- selection_of("YandexImages", "yandex", "yandex")[["group_note"]]
  expect_identical(family, spec_notes$N3)
  msnbot <- selection_of("msnbot", "bing", "bing")[["group_note"]]
  expect_identical(msnbot, spec_notes$N4)
  # N8 joins after N1 on an inferred ChatGPT-User row.
  ads <- robots_evaluate_text_v1(
    deciding_bodies$ads, "https://example.com/x", reader = "chatgpt"
  )$results$group_note
  expect_identical(strsplit(ads, "; ", fixed = TRUE)[[1L]],
                   c(spec_notes$N1, spec_notes$N8))
  # N1, N2 and N5 key on the reader: none without one.
  for (token in c("ChatGPT-User", "ClaudeBot", "RandomBot")) {
    expect_true(is.na(selection_of(token, "google", "google")[["group_note"]]))
  }
})

test_that("print shows each distinct group note once", {
  r <- robots_evaluate_text_v1(
    matrix_bodies$named, paste0("https://example.com", c("/a", "/b")),
    "ClaudeBot", reader = "claude"
  )
  out <- capture.output(print(r))
  notes <- grep("^Group note: ", out, value = TRUE)
  expect_identical(
    notes,
    paste0("Group note: ", spec_note(c("N2", "N5"), "claude"))
  )
  # An object built before the column prints no group note.
  r$results$group_note <- NULL
  expect_false(any(grepl("^Group note:", capture.output(print(r)))))
})

# ---- The claude refusal on another token (3.4) ------------------------------

claude_body <- function(bytes) {
  head <- "User-agent: *\nAllow: /\n"
  paste0(head, strrep("#", bytes - nchar(head, type = "bytes")))
}

claude_note_text <- function(size, tier) {
  sprintf(
    paste(
      "Claude's API refuses every URL on this host because robots.txt is",
      "%s bytes, over its 500,000-byte limit (%s in agent-view's probes,",
      "2026-11-12)"
    ),
    size, tier
  )
}

test_that("the claude size refusal is assumed on ClaudeBot and RandomBot", {
  tokens <- c("Claude-User", "ClaudeBot", "RandomBot", "claude-user")
  run <- function(bytes) {
    seen <- new.env()
    r <- withCallingHandlers(
      robots_evaluate_text_v1(
        claude_body(bytes), rep("https://example.com/x", 4L), tokens,
        reader = "claude"
      )$results,
      robotstxtr_claude_host_refused = function(w) {
        assign("message", conditionMessage(w), envir = seen)
        invokeRestart("muffleWarning")
      }
    )
    list(results = r, warning = seen$message)
  }
  observed <- run(500001L)
  expect_identical(observed$results$policy_action, rep("disallow_all", 4L))
  measured <- "observed for 500,001 to 600,051 bytes of plain text"
  assumed <- paste(
    "assumed: observed on Claude-User for 500,001 to 600,051 bytes of",
    "plain text"
  )
  expect_identical(
    observed$results$policy_note,
    claude_note_text("500,001", c(measured, assumed, assumed, measured))
  )
  inferred <- run(700000L)
  expect_identical(
    inferred$results$policy_note,
    claude_note_text("700,000", c(
      "inferred: observed for 500,001 to 600,051 bytes of plain text",
      rep(paste(
        "assumed: inferred on Claude-User, observed there for 500,001 to",
        "600,051 bytes of plain text"
      ), 2L),
      "inferred: observed for 500,001 to 600,051 bytes of plain text"
    ))
  )
  suffix <- paste0(
    " For a token other than Claude-User this is assumed: it was observed ",
    "on Claude-User."
  )
  expect_true(startsWith(observed$warning, "reader = \"claude\": "))
  expect_true(endsWith(observed$warning, paste0("see `policy_note`.", suffix)))
  expect_false(grepl("\n", observed$warning, fixed = TRUE))
  # Claude-User alone: today's message, with no suffix.
  expect_warning(
    alone <- robots_evaluate_text_v1(
      claude_body(500001L), "https://example.com/x", reader = "claude"
    ),
    class = "robotstxtr_claude_host_refused"
  )
  message <- tryCatch(
    robots_evaluate_text_v1(
      claude_body(500001L), "https://example.com/x", reader = "claude"
    ),
    robotstxtr_claude_host_refused = conditionMessage
  )
  expect_true(endsWith(message, "see `policy_note`."))
  expect_identical(alone$results$policy_note,
                   claude_note_text("500,001", measured))
})

# ---- The rename (3.4) and the `reader` argument (3.1) -----------------------

test_that("`preset` is gone and the old ids are not readers", {
  body <- "User-agent: *\nDisallow: /\n"
  expect_error(
    robots_evaluate_text_v1(body, "https://example.com/", preset = "chatgpt"),
    "unused argument"
  )
  expect_error(
    robots_evaluate_url_v1("https://example.com/", preset = "claude_user"),
    "unused argument"
  )
  for (old in c("chatgpt_user", "claude_user")) {
    expect_error(
      robots_evaluate_text_v1(body, "https://example.com/", reader = old),
      class = "robotstxtr_invalid_reader"
    )
  }
  # gemini joined in the unreleased 2026-12-07.1 (ROBO-vawdllds).
  expect_identical(agent_preset_ids_v1(), c("chatgpt", "claude", "gemini"))
  expect_identical(agent_preset_url_steps_v1("chatgpt"), "uppercase_escapes")
  expect_identical(
    agent_preset_url_steps_v1("claude"),
    c("uppercase_escapes", "strip_trailing_slash", "encode_query_slash")
  )
  expect_identical(agent_preset_url_steps_v1("gemini"), character())
  behaviors <- robots_engine_contract_v1()$readers$behaviors
  expect_identical(unique(behaviors$reader), c("chatgpt", "claude", "gemini"))
  expect_null(behaviors$preset)
  # The renamed strings of 3.4.
  r <- robots_evaluate_text_v1(
    body, "https://example.com/a b", reader = "claude"
  )$results
  expect_match(r$url_preprocessing_note,
               "left as given, measured but not modeled for claude: ",
               fixed = TRUE)
  expect_identical(r$disagreement_clients,
                   "not compared under the chatgpt or claude reader")
  r <- robots_evaluate_text_v1(
    body, "https://example.com/a b", reader = "chatgpt"
  )$results
  expect_match(r$url_preprocessing_note,
               "left as given, measured but not modeled for chatgpt: ",
               fixed = TRUE)
})

test_that("`reader` takes one exact reader id or NULL", {
  body <- "User-agent: *\nDisallow: /\n"
  bad <- list(NA_character_, NA, c("google", "bing"), character(), 1, TRUE,
              "Google", "", " google", list("google"), factor("google"))
  for (value in bad) {
    err <- expect_error(
      robots_evaluate_text_v1(body, "https://example.com/", "Googlebot",
                              reader = value),
      class = "robotstxtr_invalid_reader"
    )
    expect_match(
      conditionMessage(err),
      paste0("`reader` must be NULL or one of \"google\", \"bing\", ",
             "\"yandex\", \"rfc9309\", \"chatgpt\", \"claude\", \"gemini\"."),
      fixed = TRUE
    )
    expect_error(
      robots_evaluate_url_v1("https://example.com/", "Googlebot",
                             reader = value),
      class = "robotstxtr_invalid_reader"
    )
  }
  expect_identical(validate_reader_v1(c(a = "bing")), "bing")
})

test_that("a reader fills its arguments, or they agree, or the call aborts", {
  body <- "User-agent: *\nDisallow: /\n"
  url <- c("https://example.com/a", "https://example.com/b")
  r <- robots_evaluate_text_v1(body, url, "bingbot", reader = "bing")$results
  expect_identical(r$robots_policy_ruleset, rep("bing", 2L))
  expect_identical(r$matcher_backend, rep("bing", 2L))
  agree <- robots_evaluate_text_v1(
    body, url, "bingbot", c("BING", "bing"), "Bing", reader = "bing"
  )$results
  expect_identical(agree, r)
  expect_error(
    robots_evaluate_text_v1(body, url, "bingbot", "google", reader = "bing"),
    class = "robotstxtr_reader_conflict"
  )
  expect_error(
    robots_evaluate_text_v1(body, url, "bingbot",
                            matcher_backend = "google", reader = "bing"),
    class = "robotstxtr_reader_conflict"
  )
  expect_error(
    robots_evaluate_text_v1(body, url, "Googlebot", c("google", "bing"),
                            reader = "google"),
    class = "robotstxtr_reader_conflict"
  )
  expect_error(
    robots_evaluate_text_v1(body, url, "Googlebot", rep("google", 3L),
                            reader = "google"),
    class = "robotstxtr_reader_conflict"
  )
  expect_error(
    robots_evaluate_url_v1(url, "bingbot", "yandex", reader = "bing"),
    class = "robotstxtr_reader_conflict"
  )
  # The token: required under the engine readers, as without a reader.
  for (reader in c("google", "bing", "yandex", "rfc9309")) {
    expect_error(
      robots_evaluate_text_v1(body, url, reader = reader),
      "argument \"robots_product_token\" is missing"
    )
  }
  expect_error(
    robots_evaluate_text_v1(body, url, "Googlebot", "google"),
    "argument \"matcher_backend\" is missing"
  )
  # The agent readers default it and take any token.
  expect_identical(
    robots_evaluate_text_v1(body, url, reader = "chatgpt")$results$
      robots_product_token,
    rep("ChatGPT-User", 2L)
  )
  expect_identical(
    robots_evaluate_text_v1(body, url, reader = "claude")$results$
      robots_product_token,
    rep("Claude-User", 2L)
  )
  free <- robots_evaluate_text_v1(
    body, url, c("GPTBot", "RandomBot"), reader = "chatgpt"
  )$results
  expect_identical(free$robots_product_token, c("GPTBot", "RandomBot"))
  expect_identical(free$url_decision, rep("disallow", 2L))
  # `url_normalization`: free under the engine readers, refused under the
  # agent readers.
  none <- robots_evaluate_text_v1(
    body, "https://example.com/a/../b", "Googlebot",
    url_normalization = "none", reader = "google"
  )$results
  expect_identical(none$matcher_url, "https://example.com/a/../b")
  default <- robots_evaluate_text_v1(
    body, "https://example.com/a/../b", "Googlebot", reader = "google"
  )$results
  expect_identical(default$matcher_url, "https://example.com/b")
  expect_error(
    robots_evaluate_text_v1(body, url, "Googlebot",
                            url_normalization = "bogus", reader = "google"),
    class = "robotstxtr_invalid_url_normalization"
  )
  for (reader in c("chatgpt", "claude")) {
    expect_error(
      robots_evaluate_text_v1(body, url, url_normalization = "rfc3986",
                              reader = reader),
      class = "robotstxtr_reader_conflict"
    )
    expect_error(
      robots_evaluate_url_v1(url, url_normalization = "none",
                             reader = reader),
      class = "robotstxtr_reader_conflict"
    )
  }
})

# ---- The grammar edges (2.1) ------------------------------------------------

refused_row_check <- function(r, token, info) {
  expect_identical(r$evidence_status, "not_applicable", info = info)
  expect_identical(r$policy_status, "not_evaluated", info = info)
  expect_true(is.na(r$policy_action), info = info)
  expect_identical(r$policy_reason, "input_invalid", info = info)
  expect_identical(r$matcher_status, "not_evaluated", info = info)
  expect_true(is.na(r$url_decision), info = info)
  expect_identical(r$reason, "input_invalid", info = info)
  expect_identical(r$error_stage, "input", info = info)
  expect_identical(r$error_class, "robots_invalid_product_token", info = info)
  expect_identical(r$error_message, product_token_error_message_v1(token),
                   info = info)
  for (col in c("group_selection", "group_selection_provenance",
                "group_selection_source", "group_note")) {
    expect_true(is.na(r[[col]]), info = paste(info, col))
  }
}

grammar_edge_tokens <- function() {
  latin1 <- "Yandex\xe9"
  Encoding(latin1) <- "latin1"
  invalid <- rawToChar(as.raw(c(0x62, 0x69, 0x6e, 0x67, 0xff)))
  Encoding(invalid) <- "UTF-8"
  cyrillic <- "bingбot"
  c(
    "YandexBot/3.0", "Bingbot/2.0", "bing bot", " bingbot", "bingbot ",
    "*", "123", "Bot2", "Yandex/1.0", latin1, invalid, cyrillic, "bot\n"
  )
}

test_that("a token outside the grammar is refused on every backend", {
  body <- "User-agent: *\nDisallow: /\n"
  for (token in grammar_edge_tokens()) {
    for (backend in engine_matchers_v1()) {
      r <- robots_evaluate_text_v1(
        body, "https://example.com/x", token, backend, backend
      )$results
      refused_row_check(r, token, paste(backend, token))
    }
    for (reader in engine_readers_ids_v1()) {
      r <- robots_evaluate_text_v1(
        body, "https://example.com/x", token, reader = reader
      )$results
      refused_row_check(r, token, paste(reader, token))
    }
  }
  expect_match(
    product_token_error_message_v1("YandexBot/3.0"),
    "Its leading valid part is \"YandexBot\"", fixed = TRUE
  )
  # NA and empty stay input-invalid, as before.
  for (token in c(NA_character_, "")) {
    for (backend in engine_matchers_v1()) {
      r <- robots_evaluate_text_v1(
        body, "https://example.com/x", token, backend, backend
      )$results
      refused_row_check(r, token, paste(backend, token))
      expect_identical(r$error_message,
                       "Robots product token is missing or empty.")
    }
    # Under every reader too (2.1): a reader fills a left-out token, never
    # a given NA or empty one.
    for (reader in engine_readers_ids_v1()) {
      r <- robots_evaluate_text_v1(
        body, "https://example.com/x", token, reader = reader
      )$results
      refused_row_check(r, token, paste(reader, token))
      expect_identical(r$error_message,
                       "Robots product token is missing or empty.",
                       info = paste(reader, token))
    }
  }
})

test_that("case variants of recorded tokens keep their recorded mode", {
  cases <- list(
    list("BINGBOT", "bing", "exact_or_suffix_else_wildcard", "tester_observed",
         NULL),
    list("ADIDXBOT", "bing", "exact_only", "tester_observed", NULL),
    list("yandexadditionalbot", "yandex", "exact_only", "tester_observed",
         NULL),
    list("YANDEX", "yandex", "prefix_else_wildcard", "tester_observed", NULL),
    list("googlebot-image", "google", "exact_else_parent_else_wildcard",
         "documented", NULL),
    list("ADSBOT-GOOGLE", "google", "exact_only", "documented", NULL),
    list("CHATGPT-USER", "chatgpt", "exact_only", "observed", "N1"),
    list("claudebot", "claude", "exact_else_wildcard", "assumed",
         c("N2", "N5")),
    list("CLAUDE-USER", "claude", "exact_else_wildcard", "observed", NULL)
  )
  for (case in cases) {
    got <- selection_of(case[[1L]], reader = case[[2L]])
    expect_identical(got[["group_selection"]], case[[3L]], info = case[[1L]])
    expect_identical(got[["group_selection_provenance"]], case[[4L]],
                     info = case[[1L]])
    expect_identical(got[["group_note"]], spec_note(case[[5L]], case[[2L]]),
                     info = case[[1L]])
  }
  # The recorded token matches as the contract spells it.
  r <- robots_evaluate_text_v1(
    matrix_bodies$named, "https://example.com/named", "claudebot",
    reader = "claude"
  )$results
  expect_identical(r$group_token, "ClaudeBot")
  expect_identical(r$url_decision, "disallow")
  expect_identical(
    robots_evaluate_text_v1(
      matrix_bodies$named, "https://example.com/named", "BINGBOT",
      reader = "bing"
    )$results$url_decision,
    "disallow"
  )
})

# ---- The compatibility classes 1 to 4 of 3.3 --------------------------------

# A fake origin that records every request.
counting_handler <- function(status, body = matrix_star_group) {
  log <- new.env()
  log$seen <- character()
  list(
    handler = function(req) {
      log$seen <- c(log$seen, req$url)
      fake_response(status, body = body)
    },
    seen = function() log$seen
  )
}

test_that("class 1: an allow-all cell no longer decides such a row", {
  for (status in c(404L, 206L, 204L, 429L, 503L)) {
    origin <- counting_handler(status)
    local_fake_ssrfr(origin$handler)
    r <- robots_evaluate_url_v1(
      "https://example.com/", "YandexBot/3.0", "yandex", "yandex",
      fetch_user_agent = "reader-test/1.0"
    )$results
    refused_row_check(r, "YandexBot/3.0", status)
    expect_true(is.na(r$source_id))
    expect_identical(origin$seen(), character())
  }
  big <- counting_handler(200L, body = seam_big_body(600000L))
  local_fake_ssrfr(big$handler)
  r <- robots_evaluate_url_v1(
    "https://example.com/", "YandexBot/3.0", "yandex", "yandex",
    fetch_user_agent = "reader-test/1.0"
  )$results
  refused_row_check(r, "YandexBot/3.0", "yandex over the line")
  origin <- counting_handler(404L)
  local_fake_ssrfr(origin$handler)
  r <- robots_evaluate_url_v1(
    "https://example.com/", "bingbot/2.0", "rfc9309", "bing",
    fetch_user_agent = "reader-test/1.0"
  )$results
  refused_row_check(r, "bingbot/2.0", "rfc9309 on bing")
  # The same token on a valid row is still decided by the cell.
  valid <- robots_evaluate_url_v1(
    "https://example.com/", "Yandex", "yandex", "yandex",
    fetch_user_agent = "reader-test/1.0"
  )$results
  expect_identical(valid$reason, "policy_allow_all")
})

test_that("class 2: a use_rules cell refuses the row before the core", {
  for (backend in c("bing", "yandex")) {
    token <- if (backend == "bing") "bingbot/2.0" else "Yandex 2.0"
    r <- robots_evaluate_text_v1(
      "User-agent: *\nDisallow: /\n", "https://example.com/", token,
      backend, backend
    )$results
    refused_row_check(r, token, backend)
  }
})

test_that("class 3: a cell that decides nothing refuses the row too", {
  origin <- counting_handler(200L)
  local_fake_ssrfr(origin$handler)
  r <- robots_evaluate_url_v1(
    "https://example.com/x", "Bot2", "bing", "bing",
    fetch_user_agent = "reader-test/1.0"
  )$results
  refused_row_check(r, "Bot2", "documentation_gap")
  valid <- robots_evaluate_url_v1(
    "https://example.com/x", "bingbot", "bing", "bing",
    fetch_user_agent = "reader-test/1.0"
  )$results
  expect_identical(valid$policy_status, "documentation_gap")
})

test_that("class 4: a refused row is never fetched", {
  origin <- counting_handler(200L)
  local_fake_ssrfr(origin$handler)
  r <- robots_evaluate_url_v1(
    c("http://alone.test/x", "http://shared.test/x", "http://shared.test/y"),
    c("bingbot/2.0", "Bot2", "bingbot"), "bing", "bing",
    fetch_user_agent = "reader-test/1.0"
  )$results
  expect_identical(origin$seen(), "http://shared.test/robots.txt")
  expect_identical(is.na(r$source_id), c(TRUE, TRUE, FALSE))
  refused_row_check(r[1L, ], "bingbot/2.0", "alone")
  refused_row_check(r[2L, ], "Bot2", "shared")
  expect_identical(r$policy_status[[3L]], "documentation_gap")
})

# ---- The contract publication and the guard (6) -----------------------------

test_that("both accessors publish one `readers` object", {
  v1 <- robots_engine_contract_v1()
  v2 <- robots_engine_contract_v2()
  expect_null(v1$agent_presets)
  expect_null(v2$agent_presets)
  expect_identical(v1$readers, v2$readers)
  readers <- v1$readers
  expect_named(readers, c(
    "readers", "group_selection", "behaviors", "evidence_tiers",
    "group_selection_provenances"
  ))
  expect_identical(readers$evidence_tiers,
                   c("observed", "inferred", "unmeasured"))
  expect_identical(
    readers$group_selection_provenances,
    c("documented", "tester_observed", "observed", "assumed",
      "application_choice", "project_behavior", "inferred")
  )
  expect_identical(readers$readers, data.frame(
    reader = c("google", "bing", "yandex", "rfc9309", "chatgpt", "claude",
               "gemini"),
    robots_policy_ruleset = c("google", "bing", "yandex", "rfc9309",
                              "google", "google", "google"),
    matcher_backend = c("google", "bing", "yandex", "rfc9309", "google",
                        "google", "google"),
    default_product_token = c(rep(NA, 4L), "ChatGPT-User", "Claude-User",
                              "GoogleAgent-URLContext"),
    measured_token = c(rep(NA, 4L), "ChatGPT-User", "Claude-User",
                       "GoogleAgent-URLContext"),
    url_steps = c(
      rep(NA, 4L), "uppercase_escapes",
      "uppercase_escapes, strip_trailing_slash, encode_query_slash", ""
    ),
    body_limit_bytes = c(512000L, NA, 512000L, 512000L, 512000L, 500000L,
                         512000L),
    body_limit_source = c("google", NA, "yandex", "rfc9309", "google",
                          "claude", "google"),
    surface = c(rep(NA, 4L), "OpenAI Responses API web_search tool",
                "Claude API web_fetch tool (web_fetch_20260309)",
                "Gemini API url_context tool"),
    stringsAsFactors = FALSE
  ))
})

test_that("`readers$group_selection` holds the 27 rows of section 7", {
  # 25 since YandexBot joined the yandex rows (ROBO-hegmdbon), 27 since the
  # gemini reader's recorded and unrecorded rows (ROBO-vawdllds).
  for (contract in list(robots_engine_contract_v1(),
                        robots_engine_contract_v2())) {
    gs <- contract$readers$group_selection
    expect_named(gs, c(
      "reader", "token_class", "robots_product_token", "matcher_token",
      "parent_token", "group_selection", "group_selection_provenance",
      "group_selection_source", "measured"
    ))
    expect_identical(nrow(gs), 27L)
    # Rows are counted 1 to n, never named by a source id.
    expect_identical(rownames(gs), as.character(seq_len(27L)))
    expect_identical(.row_names_info(gs), -27L)
    prov <- gs$group_selection_provenance
    expect_true(all(prov[!is.na(prov)] %in%
                      engine_group_selection_provenances_v1()))
    counts <- table(factor(gs$reader, engine_readers_ids_v1()))
    expect_identical(
      as.vector(counts), c(12L, 3L, 4L, 1L, 2L, 3L, 2L)
    )
    recorded <- gs[gs$token_class == "recorded", ]
    expect_identical(
      recorded$robots_product_token,
      c(google_crawler_tokens_v1()$crawler_token, "bingbot", "adidxbot",
        "YandexBot", "Yandex", "YandexAdditionalBot", "ChatGPT-User",
        "Claude-User", "ClaudeBot", "GoogleAgent-URLContext")
    )
    expect_identical(
      recorded$measured,
      c(rep("2026-11-09", 11L), "2026-07-23 and 2026-11-16 to 2026-11-26",
        "2026-07-23", rep("2026-11-30 and 2026-12-04", 2L), "2026-07-17",
        "2026-11-13 to 2026-11-16, 2026-12-02 and 2026-12-07",
        "2026-11-12 to 2026-11-13, 2026-12-02 and 2026-12-07", "2026-11-22",
        "2026-11-20, 2026-12-08 and 2026-12-09")
    )
    chatgpt <- recorded[recorded$reader == "chatgpt", ]
    expect_identical(chatgpt$matcher_token, "OAI-SearchBot")
    expect_identical(chatgpt$group_selection, "exact_only")
    gemini <- recorded[recorded$reader == "gemini", ]
    expect_identical(gemini$matcher_token, "Google-Extended")
    expect_identical(gemini$group_selection, "exact_else_wildcard")
    expect_identical(gemini$group_selection_provenance, "observed")
    expect_identical(gemini$group_selection_source, spec_sources[["S14"]])
    claudebot <- recorded[recorded$robots_product_token == "ClaudeBot", ]
    expect_identical(claudebot$group_selection_provenance, "assumed")
    expect_identical(claudebot$group_selection_source, spec_sources[["S9"]])
    unrecorded <- gs[gs$token_class == "unrecorded", ]
    expect_identical(unrecorded$reader, c("google", "bing", "yandex",
                                          "chatgpt", "claude", "rfc9309",
                                          "gemini"))
    expect_true(all(is.na(unrecorded$robots_product_token)))
    expect_true(all(is.na(unrecorded$matcher_token)))
    expect_true(all(is.na(unrecorded$measured)))
    expect_identical(
      unrecorded$group_selection_provenance,
      c("documented", "project_behavior", "project_behavior",
        "application_choice", "application_choice", "application_choice",
        "application_choice")
    )
    expect_identical(
      unrecorded$group_selection_source,
      unname(spec_sources[c("S3", "S11", "S12", "S10", "S10", "S13", "S10")])
    )
    parents <- gs$parent_token[gs$reader == "google" &
                                 gs$token_class == "recorded"]
    expect_identical(parents, google_crawler_tokens_v1()$parent_token)
    expect_true(all(is.na(gs$parent_token[gs$reader != "google"])))
  }
})

test_that("a provenance outside the set aborts every call", {
  expect_error(
    validate_group_selection_provenance_v1(c("documented", "guessed")),
    class = "robotstxtr_group_selection_provenance_invariant"
  )
  expect_identical(
    validate_group_selection_provenance_v1(c(NA, "assumed", "inferred")),
    c(NA, "assumed", "inferred")
  )
  real <- reader_group_selection_v1
  local_mocked_bindings(
    reader_group_selection_v1 = function(...) {
      out <- real(...)
      out$group_selection_provenance[] <- "guessed"
      out
    }
  )
  expect_error(
    robots_evaluate_text_v1("User-agent: *\n", "https://example.com/",
                            "Googlebot", reader = "google"),
    class = "robotstxtr_group_selection_provenance_invariant"
  )
})

test_that("every backend publishes the grammar, and the validator needs it", {
  cap <- engine_backend_capability_v1()
  for (backend in names(cap)) {
    expect_identical(cap[[backend]]$product_token_grammar,
                     "rfc9309_identifier", info = backend)
  }
  expect_setequal(product_token_grammar_backends_v1(), engine_matchers_v1())
  for (backend in names(cap)) {
    broken <- cap
    broken[[backend]]$product_token_grammar <- NULL
    expect_error(validate_backend_capability_v1(broken),
                 class = "robotstxtr_matcher_capability_invariant",
                 info = backend)
  }
})

# ---- The legacy adapter (4.4) -----------------------------------------------

test_that("the legacy adapter converts chatgpt and claude rows only", {
  body <- "User-agent: *\nDisallow: /private\n"
  for (reader in c("chatgpt", "claude")) {
    legacy <- as_legacy_robots_decisions_v1(robots_evaluate_text_v1(
      body, "https://example.com/private", "RandomBot", reader = reader
    ))
    expect_false(legacy$results$allowed)
    expect_false(any(c("group_note", "group_selection", "reader") %in%
                       names(legacy$results)))
  }
  for (reader in c("bing", "yandex", "rfc9309")) {
    token <- if (reader == "yandex") "Yandex" else "bingbot"
    expect_error(
      as_legacy_robots_decisions_v1(robots_evaluate_text_v1(
        body, "https://example.com/private", token, reader = reader
      )),
      class = "robotstxtr_incompatible_legacy_adapter"
    )
  }
})

# ---- The columns (4.1), the URL facade's arguments and the resolver (3.5) ---

test_that("the five columns follow group_token, in order, as characters", {
  r <- robots_evaluate_text_v1(
    matrix_bodies$named, "https://example.com/x", "bingbot", reader = "bing"
  )$results
  k <- match("group_token", names(r))
  added <- c("reader", "group_selection", "group_selection_provenance",
             "group_selection_source", "group_note")
  expect_identical(names(r)[k + seq_along(added)], added)
  for (col in added) {
    expect_type(r[[col]], "character")
  }
  empty <- robots_evaluate_text_v1(
    matrix_bodies$named, character(), "bingbot", reader = "bing"
  )$results
  expect_identical(nrow(empty), 0L)
  expect_type(empty$group_note, "character")
})

test_that("the URL facade fills, agrees or aborts as the text one does", {
  local_fake_ssrfr(function(req) fake_response(200L, body = matrix_star_group))
  url <- "http://example.test/private"
  r <- robots_evaluate_url_v1(url, "bingbot", reader = "bing",
                              fetch_user_agent = "reader-test/1.0")$results
  expect_identical(c(r$robots_policy_ruleset, r$matcher_backend),
                   c("bing", "bing"))
  expect_identical(r$reader, "bing")
  expect_error(
    robots_evaluate_url_v1(url, reader = "yandex",
                           fetch_user_agent = "reader-test/1.0"),
    "argument \"robots_product_token\" is missing"
  )
  agent <- robots_evaluate_url_v1(url, reader = "claude",
                                  fetch_user_agent = "reader-test/1.0")$results
  expect_identical(agent$robots_product_token, "Claude-User")
  expect_identical(agent$url_decision, "disallow")
  free <- robots_evaluate_url_v1(url, "ClaudeBot", reader = "claude",
                                 fetch_user_agent = "reader-test/1.0")$results
  expect_identical(free$group_note, spec_note(c("N2", "N5"), "claude"))
  expect_error(
    robots_evaluate_url_v1(url, "Googlebot", url_normalization = "bogus",
                           reader = "google"),
    class = "robotstxtr_invalid_url_normalization"
  )
})

test_that("the resolver gives every in-grammar bing or yandex token a row", {
  # Section 3.5, from U4: an unrecorded token gets the generic mode's row.
  for (case in list(c("yandex", "YandexImages"), c("bing", "RandomBot"),
                    c("yandex", "RandomBot"), c("bing", "msnbot"))) {
    res <- robots_resolve_matcher_profile_v1(case[[1L]], case[[2L]])
    info <- paste(case, collapse = " ")
    expect_identical(res$token_policy, "recorded_profiles", info = info)
    expect_identical(res$group_selection, "exact_else_wildcard", info = info)
    expect_identical(res$group_selection_provenance, "project_behavior",
                     info = info)
    expect_true(is.na(res$profile_id), info = info)
    expect_true(is.na(res$accepted_token), info = info)
    expect_true(is.na(res$group_label), info = info)
    expect_true(is.na(res$profile_revision), info = info)
  }
  # The crawler-identity hint is the note where it applies, else NA. It
  # says the token resolves to no recorded profile, and on yandex carries
  # the facades' N3 caveat.
  yi <- robots_resolve_matcher_profile_v1("yandex", "YandexImages")$note
  expect_match(yi, "\"YandexImages\" looks like a crawler identity but is ",
               fixed = TRUE)
  expect_match(yi, "not a recorded profile", fixed = TRUE)
  expect_match(yi, reader_group_note_v1("N3"), fixed = TRUE)
  bx <- robots_resolve_matcher_profile_v1("bing", "bingbotx")$note
  expect_match(bx, "not a recorded profile", fixed = TRUE)
  expect_false(grepl(reader_group_note_v1("N3"), bx, fixed = TRUE))
  rb <- robots_resolve_matcher_profile_v1("bing", "RandomBot")
  expect_true(is.na(rb$note))
  # A token outside the grammar never gets the generic mode (3.5): its
  # abort carries the input message under both classes.
  for (case in list(c("yandex", "YandexBot/3.0"), c("bing", "Bingbot/2.0"),
                    c("bing", "*"), c("yandex", "123"))) {
    err <- expect_error(
      robots_resolve_matcher_profile_v1(case[[1L]], case[[2L]]),
      class = "robotstxtr_unresolvable_matcher_profile"
    )
    expect_identical(conditionMessage(err),
                     product_token_error_message_v1(case[[2L]]))
    expect_s3_class(err, "robots_invalid_product_token")
    expect_identical(
      class(err)[1:2],
      c("robots_invalid_product_token",
        "robotstxtr_unresolvable_matcher_profile")
    )
  }
  # The grammar guard runs before the lookup, so an invalid-UTF-8 token
  # gets the same classed abort instead of an encoding error.
  bad <- "bing\xffbot"
  Encoding(bad) <- "UTF-8"
  for (backend in c("bing", "yandex")) {
    expect_error(
      robots_resolve_matcher_profile_v1(backend, bad),
      class = "robots_invalid_product_token"
    )
  }
  err <- expect_error(
    robots_resolve_matcher_profile_v1("yandex", "YandexBot/3.0")
  )
  expect_match(conditionMessage(err),
               "Its leading valid part is \"YandexBot\"", fixed = TRUE)
  bingbot <- robots_resolve_matcher_profile_v1("bing", "bingbot")
  expect_identical(bingbot$profile_id, "bingbot")
  expect_identical(bingbot$group_selection_provenance, "tester_observed")
  expect_true(is.na(bingbot$note))
})

test_that("an NA token is not evaluated by the bing or yandex adapter", {
  # The binding would read NA as the string "NA", an in-grammar token the
  # generic mode decides; the adapters map it to the not-evaluated status.
  body <- list(charToRaw("User-agent: *\nDisallow: /\n"))
  url <- "https://example.com/"
  b <- match_bing_v1(body, url, NA_character_)
  expect_identical(b$native_evaluation_status, "unsupported_profile")
  expect_identical(b$matcher_status, "unsupported_profile")
  expect_identical(b$error_class, "robots_unsupported_profile")
  expect_true(is.na(b$url_decision))
  expect_true(is.na(b$group_token))
  y <- match_yandex_v1(body, url, NA_character_)
  expect_identical(y$native_evaluation_status, "unsupported_crawler")
  expect_identical(y$matcher_status, "not_evaluated")
  expect_identical(y$error_class, "robots_unsupported_product_token")
  expect_true(is.na(y$url_decision))
  expect_true(is.na(y$group_token))
  # The out-of-grammar message no longer lists selectors to resolve against.
  expect_false(grepl("Accepted selectors", b$error_message, fixed = TRUE))
  expect_false(grepl("Accepted selectors", y$error_message, fixed = TRUE))
  # The token spelled "NA" is in the grammar and is decided.
  expect_identical(match_bing_v1(body, url, "NA")$url_decision, "disallow")
  expect_identical(match_yandex_v1(body, url, "NA")$url_decision,
                   "disallow")
})
