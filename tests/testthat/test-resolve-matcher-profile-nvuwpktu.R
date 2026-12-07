# robots_resolve_matcher_profile_v1() (ROBO-nvuwpktu, PT3; parent
# ROBO-pkpnvfzp).
#
# The construction-time guard. The contract publishes which selectors a
# recorded-profiles backend records, but a table only helps a consumer who
# reads it; sitemapr did not, and shipped "YandexBot" as its yandex preset.
# This function says what the backend will do with a token, on what
# evidence, where the configuration is made. Since ROBO-bqfdoimn (U4) every
# in-grammar token resolves on bing and yandex, an unrecorded one to the
# core's generic mode; only a token outside the grammar aborts.
#
# Uniquely prefixed (rp_) helpers -- avoid collision with sibling suites.
# ---------------------------------------------------------------------------

rp_resolve <- robotstxtr::robots_resolve_matcher_profile_v1

rp_cols <- c(
  "matcher_backend", "robots_product_token", "token_policy", "profile_id",
  "accepted_token", "group_label", "group_selection", "profile_revision",
  "group_selection_provenance", "note"
)

test_that("RP1 an accepted selector resolves to its published profile row", {
  res <- rp_resolve("yandex", "Yandex")

  expect_s3_class(res, "data.frame")
  expect_named(res, rp_cols)
  expect_identical(nrow(res), 1L)
  expect_identical(res$token_policy, "recorded_profiles")
  expect_identical(res$profile_id, "yandex")
  expect_identical(res$accepted_token, "Yandex")
  expect_identical(res$group_selection, "prefix_else_wildcard")
  expect_identical(res$profile_revision, "yandex-0.2.0")
  expect_identical(res$group_selection_provenance, "tester_observed")
  expect_true(is.na(res$note))
})

test_that("RP2 resolution reports selection behavior, not just acceptance", {
  # The whole reason the resolver returns a row rather than TRUE: two accepted
  # selectors on one backend do different things.
  res <- rp_resolve("yandex", c("Yandex", "YandexAdditionalBot"))

  expect_identical(nrow(res), 2L)
  expect_identical(
    res$group_selection, c("prefix_else_wildcard", "exact_only")
  )
  expect_false(res$group_selection[1] == res$group_selection[2])
})

test_that("RP3 selectors resolve ASCII case-insensitively to canonical form", {
  for (spelling in c("yandex", "YANDEX", "YaNdEx")) {
    res <- rp_resolve("yandex", spelling)
    # The supplied value is echoed; the canonical spelling is separate.
    expect_identical(res$robots_product_token, spelling)
    expect_identical(res$accepted_token, "Yandex")
  }
  # YandexBot is the canonical name, Yandex its alias on the same profile
  # (ROBO-hegmdbon).
  for (spelling in c("YandexBot", "yandexbot", "YANDEXBOT")) {
    res <- rp_resolve("yandex", spelling)
    expect_identical(res$accepted_token, "YandexBot")
    expect_identical(res$profile_id, "yandex")
  }
  for (spelling in c("bingbot", "BINGBOT", "BingBot")) {
    expect_identical(rp_resolve("bing", spelling)$accepted_token, "bingbot")
  }
})

test_that("RP4 a robot no profile records gets the generic mode, with a hint", {
  res <- rp_resolve("yandex", "YandexImages")

  expect_named(res, rp_cols)
  expect_identical(res$token_policy, "recorded_profiles")
  expect_identical(res$group_selection, "exact_else_wildcard")
  expect_identical(res$group_selection_provenance, "project_behavior")
  for (col in c("profile_id", "accepted_token", "group_label",
                "profile_revision")) {
    expect_true(is.na(res[[col]]), info = col)
  }
  # The note names the recorded set and the actual confusion, which is the
  # namespace, not a typo. The token resolves, so the note says to what: no
  # recorded profile, the generic mode; and on yandex, the N3 caveat.
  expect_match(res$note, "YandexAdditionalBot", fixed = TRUE)
  expect_match(res$note, "crawler identity", fixed = TRUE)
  expect_match(res$note, "not a recorded profile", fixed = TRUE)
  expect_match(res$note, "the generic mode decides it", fixed = TRUE)
  expect_false(grepl("not a matcher-profile selector", res$note,
                     fixed = TRUE))
  expect_match(res$note, "User-agent", fixed = TRUE)
  expect_match(res$note, reader_group_note_v1("N3"), fixed = TRUE)
})

test_that("RP5 an unrelated unrecorded selector gets no crawler hint", {
  res <- rp_resolve("yandex", "nonsense")
  expect_identical(res$group_selection, "exact_else_wildcard")
  expect_identical(res$group_selection_provenance, "project_behavior")
  # The crawler-identity sentence is a targeted hint, not boilerplate: it is
  # only earned by a token that extends a recorded selector.
  expect_true(is.na(res$note))
})

test_that("RP6 every backend's hint names that backend's own set", {
  y <- rp_resolve("yandex", "YandexMobileBot")$note
  b <- rp_resolve("bing", "bingbotx")$note

  expect_match(y, "YandexAdditionalBot", fixed = TRUE)
  expect_false(grepl("bingbot", y, fixed = TRUE))
  expect_match(b, "adidxbot", fixed = TRUE)
  expect_false(grepl("YandexAdditionalBot", b, fixed = TRUE))
  # The yandex family caveat (N3) is yandex's alone.
  expect_match(y, reader_group_note_v1("N3"), fixed = TRUE)
  expect_false(grepl("Yandex documents", b, fixed = TRUE))
  expect_match(b, "not a recorded profile", fixed = TRUE)
  # Another engine's token is any other token on these backends.
  expect_true(is.na(rp_resolve("yandex", "msnbot")$note))
  expect_true(is.na(rp_resolve("bing", "Yandex")$note))
})

test_that("RP13 a token outside the grammar aborts under both classes", {
  for (case in list(c("yandex", "YandexBot/3.0"), c("bing", "Bingbot/2.0"),
                    c("bing", "*"), c("yandex", "123"),
                    c("bing", "bing bot"))) {
    err <- tryCatch(rp_resolve(case[[1L]], case[[2L]]), error = function(e) e)
    info <- paste(case, collapse = " ")
    expect_s3_class(err, "robots_invalid_product_token")
    expect_s3_class(err, "robotstxtr_unresolvable_matcher_profile")
    expect_s3_class(err, "robotstxtr_error")
    expect_identical(conditionMessage(err),
                     product_token_error_message_v1(case[[2L]]), info = info)
  }
  # google and rfc9309 claim no mode there, and do not abort.
  for (backend in c("google", "rfc9309")) {
    res <- rp_resolve(backend, "YandexBot/3.0")
    expect_true(is.na(res$group_selection), info = backend)
    expect_true(is.na(res$group_selection_provenance), info = backend)
    expect_true(is.na(res$note), info = backend)
  }
})

test_that("RP7 an unbounded backend has nothing to resolve against", {
  # google accepts any valid token, so rejecting here would invent a boundary
  # the backend does not have. The profile columns are NA, not an error.
  res <- rp_resolve("google", "Googlebot")
  expect_identical(res$token_policy, "arbitrary_valid")
  expect_true(is.na(res$profile_id))
  expect_true(is.na(res$group_selection))
  expect_identical(res$robots_product_token, "Googlebot")
  expect_true(is.na(res$group_selection_provenance))
  expect_true(is.na(res$note))

  # Even a nonsense token is not the resolver's business on an unbounded
  # backend.
  expect_silent(rp_resolve("google", "not-a-real-crawler"))

  res <- rp_resolve("rfc9309", "anything")
  expect_identical(res$token_policy, "rfc9309")
  expect_true(is.na(res$profile_id))
})

test_that("RP8 the call is vectorized and recycles either argument", {
  res <- rp_resolve(c("yandex", "bing"), c("Yandex", "adidxbot"))
  expect_identical(nrow(res), 2L)
  expect_identical(res$matcher_backend, c("yandex", "bing"))
  expect_identical(res$group_selection, c("prefix_else_wildcard", "exact_only"))

  # Backend recycled across many tokens.
  res <- rp_resolve("bing", c("bingbot", "adidxbot"))
  expect_identical(res$matcher_backend, c("bing", "bing"))

  # Token recycled across many backends.
  res <- rp_resolve(c("google", "rfc9309"), "Googlebot")
  expect_identical(nrow(res), 2L)
  expect_identical(res$robots_product_token, c("Googlebot", "Googlebot"))

  # An unrecorded token resolves beside a recorded one.
  res <- rp_resolve("yandex", c("Yandex", "YandexImages"))
  expect_identical(res$group_selection_provenance,
                   c("tester_observed", "project_behavior"))

  # One bad selector in a batch fails the whole call: a configuration is valid
  # or it is not, and a partially resolved preset is not useful.
  expect_error(
    rp_resolve("yandex", c("Yandex", "YandexBot/3.0")),
    class = "robotstxtr_unresolvable_matcher_profile"
  )
})

test_that("RP9 malformed input is rejected as input, not as a bad profile", {
  expect_error(rp_resolve(1L, "Yandex"), class = "robotstxtr_invalid_input")
  expect_error(rp_resolve("yandex", 1L), class = "robotstxtr_invalid_input")
  expect_error(
    rp_resolve(NA_character_, "Yandex"), class = "robotstxtr_invalid_input"
  )
  expect_error(
    rp_resolve("yandex", NA_character_), class = "robotstxtr_invalid_input"
  )
  expect_error(
    rp_resolve(character(0), "Yandex"), class = "robotstxtr_invalid_input"
  )
  expect_error(
    rp_resolve("nosuchbackend", "Yandex"), class = "robotstxtr_invalid_input"
  )
  # Length mismatch that is not a clean recycle.
  expect_error(
    rp_resolve(c("yandex", "bing", "google"), c("Yandex", "bingbot")),
    class = "robotstxtr_invalid_input"
  )
})

test_that("RP10 the resolver agrees with the contract table it reads", {
  # The resolver must never accept something the published table omits, nor
  # reject something it lists. Driven from the table so the two cannot drift.
  cap <- robots_engine_contract_v1()$matcher_capability

  for (backend in c("yandex", "bing")) {
    profiles <- cap[[backend]]$supported_profiles
    res <- rp_resolve(backend, profiles$accepted_token)

    expect_identical(res$accepted_token, profiles$accepted_token)
    expect_identical(res$group_selection, profiles$group_selection)
    expect_identical(res$profile_revision, profiles$profile_revision)
    expect_identical(res$profile_id, profiles$profile_id)
  }
})

test_that("RP11 resolution predicts what evaluation actually does", {
  # The claim the resolver makes is behavioral, so check it against the
  # matcher rather than against the table a second time.
  skip_if_not(
    identical(engine_matcher_availability_v1()[["yandex"]], "available"),
    "yandex unavailable"
  )
  skip_if_not(
    identical(engine_matcher_availability_v1()[["bing"]], "available"),
    "bing unavailable"
  )

  wildcard <- "User-agent: *\nDisallow: /private"

  for (backend in c("yandex", "bing")) {
    # The recorded tokens, and since ROBO-bqfdoimn unrecorded ones.
    res <- rp_resolve(
      backend,
      c(robots_engine_contract_v1()$
          matcher_capability[[backend]]$supported_profiles$accepted_token,
        "RandomBot", "YandexImages", "msnbot")
    )
    n <- nrow(res)
    evaluated <- robots_evaluate_text_v1(
      robots_txt = wildcard,
      url = rep("https://example.test/private", n),
      robots_product_token = res$robots_product_token,
      robots_policy_ruleset = rep(backend, n),
      matcher_backend = rep(backend, n)
    )$results

    # Nothing the resolver accepted is rejected by the matcher.
    expect_identical(evaluated$matcher_status, rep("evaluated", n))
    # And group_selection predicts the wildcard outcome exactly.
    expected <- ifelse(
      res$group_selection != "exact_only", "disallow", "allow"
    )
    expect_identical(evaluated$url_decision, expected)
  }
})

test_that("RP12 an unrecorded token is decided, not left unsupported", {
  # Until ROBO-bqfdoimn such a row was the core's refusal, whose message
  # pointed at the resolver; the generic mode now decides it.
  skip_if_not(
    identical(engine_matcher_availability_v1()[["yandex"]], "available"),
    "yandex unavailable"
  )
  res <- robots_evaluate_text_v1(
    robots_txt = "User-agent: *\nDisallow: /private",
    url = "https://example.test/private",
    robots_product_token = "YandexImages",
    robots_policy_ruleset = "yandex",
    matcher_backend = "yandex"
  )$results

  expect_identical(res$matcher_status, "evaluated")
  expect_identical(res$url_decision, "disallow")
  expect_true(is.na(res$error_class))
  expect_identical(
    res$group_selection,
    rp_resolve("yandex", "YandexImages")$group_selection
  )
})
