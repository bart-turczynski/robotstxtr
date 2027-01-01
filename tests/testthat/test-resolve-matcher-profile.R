# robots_resolve_matcher_profile_v1(): what a backend will do with a
# product token, on what evidence, said where a configuration is made
# (design/reader-token-model.md sections 2.1, 4.3 and 7). Every in-grammar
# token resolves on bing and yandex, an unrecorded one to the cores' generic
# mode; only a token outside the RFC 9309 identifier grammar (section 2.2.1)
# aborts.

rp_resolve <- robotstxtr::robots_resolve_matcher_profile_v1

rp_cols <- c(
  "matcher_backend", "robots_product_token", "token_policy", "profile_id",
  "accepted_token", "group_label", "group_selection", "profile_revision",
  "group_selection_provenance", "note"
)

# Group note N3 (design/reader-token-model.md section 4.3).
rp_note_n3 <- paste(
  "Yandex documents a `Yandex` group between a Yandex robot's own group",
  "and `*`, which this mode does not model"
)

rp_grammar_message <- "is not an RFC 9309 identifier (section 2.2.1"

test_that("an accepted selector resolves to its published profile row", {
  res <- rp_resolve("yandex", "Yandex")
  expect_s3_class(res, "data.frame")
  expect_named(res, rp_cols)
  expect_identical(nrow(res), 1L)
  expect_identical(res$token_policy, "recorded_profiles")
  expect_identical(res$profile_id, "yandex")
  expect_identical(res$accepted_token, "Yandex")
  expect_identical(res$group_selection, "prefix_else_wildcard")
  expect_identical(res$profile_revision, "yandex-0.4.0")
  expect_identical(res$group_selection_provenance, "tester_observed")
  expect_true(is.na(res$note))
})

test_that("resolution reports selection behavior, not just acceptance", {
  # Two accepted selectors on one backend select groups differently.
  res <- rp_resolve("yandex", c("Yandex", "YandexAdditionalBot"))
  expect_identical(nrow(res), 2L)
  expect_identical(
    res$group_selection, c("prefix_else_wildcard", "ranked_names_only")
  )
})

test_that("selectors resolve ASCII case-insensitively to canonical form", {
  for (spelling in c("yandex", "YANDEX", "YaNdEx")) {
    res <- rp_resolve("yandex", spelling)
    # The supplied value is echoed; the canonical spelling is separate.
    expect_identical(res$robots_product_token, spelling)
    expect_identical(res$accepted_token, "Yandex")
  }
  # YandexBot is the canonical name, Yandex its alias on the same profile.
  for (spelling in c("YandexBot", "yandexbot", "YANDEXBOT")) {
    res <- rp_resolve("yandex", spelling)
    expect_identical(res$accepted_token, "YandexBot")
    expect_identical(res$profile_id, "yandex")
  }
  for (spelling in c("bingbot", "BINGBOT", "BingBot")) {
    expect_identical(rp_resolve("bing", spelling)$accepted_token, "bingbot")
  }
})

test_that("a robot no profile records gets the generic mode, with a hint", {
  res <- rp_resolve("yandex", "YandexImages")
  expect_named(res, rp_cols)
  expect_identical(res$token_policy, "recorded_profiles")
  expect_identical(res$group_selection, "exact_else_wildcard")
  expect_identical(res$group_selection_provenance, "project_behavior")
  for (col in c("profile_id", "accepted_token", "group_label",
                "profile_revision")) {
    expect_true(is.na(res[[col]]), info = col)
  }
  # The note names the recorded set and the confusion (a crawler identity,
  # not a typo), says the generic mode decides it, and adds N3.
  expect_match(res$note, "YandexAdditionalBot", fixed = TRUE)
  expect_match(res$note, "crawler identity", fixed = TRUE)
  expect_match(res$note, "not a recorded profile", fixed = TRUE)
  expect_match(res$note, "the generic mode decides it", fixed = TRUE)
  expect_false(grepl("not a matcher-profile selector", res$note,
                     fixed = TRUE))
  expect_match(res$note, "User-agent", fixed = TRUE)
  expect_match(res$note, rp_note_n3, fixed = TRUE)
})

test_that("an unrelated unrecorded selector gets no crawler hint", {
  res <- rp_resolve("yandex", "nonsense")
  expect_identical(res$group_selection, "exact_else_wildcard")
  expect_identical(res$group_selection_provenance, "project_behavior")
  expect_true(is.na(res$note))
})

test_that("every backend's hint names that backend's own set", {
  y <- rp_resolve("yandex", "YandexMobileBot")$note
  b <- rp_resolve("bing", "bingbotx")$note
  expect_match(y, "YandexAdditionalBot", fixed = TRUE)
  expect_false(grepl("bingbot", y, fixed = TRUE))
  expect_match(b, "adidxbot", fixed = TRUE)
  expect_false(grepl("YandexAdditionalBot", b, fixed = TRUE))
  # N3 is yandex's alone, and not for a robot that ignores `*` (#147).
  expect_match(rp_resolve("yandex", "YandexImages")$note, rp_note_n3,
               fixed = TRUE)
  expect_match(y, "does not take the `User-agent: *` rules into account",
               fixed = TRUE)
  expect_false(grepl("Yandex documents", y, fixed = TRUE))
  expect_false(grepl("Yandex documents", b, fixed = TRUE))
  expect_match(b, "not a recorded profile", fixed = TRUE)
  # Another engine's token is any other token on these backends.
  expect_true(is.na(rp_resolve("yandex", "msnbot")$note))
  expect_true(is.na(rp_resolve("bing", "Yandex")$note))
})

test_that("a token outside the grammar aborts under both classes", {
  # The hint is the token's leading run of identifier bytes, if any.
  cases <- list(
    list("yandex", "YandexBot/3.0", "YandexBot"),
    list("bing", "Bingbot/2.0", "Bingbot"),
    list("bing", "*", NA),
    list("yandex", "123", NA),
    list("bing", "bing bot", "bing")
  )
  for (case in cases) {
    info <- paste(case[[1L]], case[[2L]])
    err <- tryCatch(rp_resolve(case[[1L]], case[[2L]]), error = function(e) e)
    expect_s3_class(err, "robots_invalid_product_token")
    expect_s3_class(err, "robotstxtr_unresolvable_matcher_profile")
    expect_s3_class(err, "robotstxtr_error")
    msg <- conditionMessage(err)
    expect_match(msg, rp_grammar_message, fixed = TRUE, info = info)
    if (is.na(case[[3L]])) {
      expect_false(grepl("leading valid part", msg, fixed = TRUE), info = info)
    } else {
      expect_match(msg, sprintf("leading valid part is \"%s\"", case[[3L]]),
                   fixed = TRUE, info = info)
    }
  }
  # google and rfc9309 claim no mode there, and do not abort.
  for (backend in c("google", "rfc9309")) {
    res <- rp_resolve(backend, "YandexBot/3.0")
    expect_true(is.na(res$group_selection), info = backend)
    expect_true(is.na(res$group_selection_provenance), info = backend)
    expect_true(is.na(res$note), info = backend)
  }
})

test_that("an unbounded backend has nothing to resolve against", {
  res <- rp_resolve("google", "Googlebot")
  expect_identical(res$token_policy, "arbitrary_valid")
  expect_true(is.na(res$profile_id))
  expect_true(is.na(res$group_selection))
  expect_identical(res$robots_product_token, "Googlebot")
  expect_true(is.na(res$group_selection_provenance))
  expect_true(is.na(res$note))
  expect_silent(rp_resolve("google", "not-a-real-crawler"))
  res <- rp_resolve("rfc9309", "anything")
  expect_identical(res$token_policy, "rfc9309")
  expect_true(is.na(res$profile_id))
})

test_that("the call is vectorized and recycles either argument", {
  res <- rp_resolve(c("yandex", "bing"), c("Yandex", "adidxbot"))
  expect_identical(nrow(res), 2L)
  expect_identical(res$matcher_backend, c("yandex", "bing"))
  expect_identical(res$group_selection,
                   c("prefix_else_wildcard", "exact_or_suffix_only"))
  res <- rp_resolve("bing", c("bingbot", "adidxbot"))
  expect_identical(res$matcher_backend, c("bing", "bing"))
  res <- rp_resolve(c("google", "rfc9309"), "Googlebot")
  expect_identical(nrow(res), 2L)
  expect_identical(res$robots_product_token, c("Googlebot", "Googlebot"))
  res <- rp_resolve("yandex", c("Yandex", "YandexImages"))
  expect_identical(res$group_selection_provenance,
                   c("tester_observed", "project_behavior"))
  # One bad selector fails the whole call: a configuration is valid or not.
  expect_error(
    rp_resolve("yandex", c("Yandex", "YandexBot/3.0")),
    class = "robotstxtr_unresolvable_matcher_profile"
  )
})

test_that("malformed input is rejected as input, not as a bad profile", {
  bad <- list(
    list(1L, "Yandex"), list("yandex", 1L), list(NA_character_, "Yandex"),
    list("yandex", NA_character_), list(character(0), "Yandex"),
    list("nosuchbackend", "Yandex"),
    # A length mismatch that is not a clean recycle.
    list(c("yandex", "bing", "google"), c("Yandex", "bingbot"))
  )
  for (args in bad) {
    expect_error(rp_resolve(args[[1L]], args[[2L]]),
                 class = "robotstxtr_invalid_input")
  }
})

test_that("the resolver agrees with the contract table it reads", {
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

test_that("resolution predicts what evaluation actually does", {
  # Checked against the matcher, not against the table a second time.
  wildcard <- "User-agent: *\nDisallow: /private"
  for (backend in c("yandex", "bing")) {
    tokens <- c(
      robots_engine_contract_v1()$
        matcher_capability[[backend]]$supported_profiles$accepted_token,
      "RandomBot", "YandexImages", "msnbot"
    )
    res <- rp_resolve(backend, tokens)
    n <- nrow(res)
    evaluated <- robots_evaluate_text_v1(
      robots_txt = wildcard,
      url = rep("https://example.test/private", n),
      robots_product_token = res$robots_product_token,
      robots_policy_ruleset = rep(backend, n),
      matcher_backend = rep(backend, n)
    )$results
    expect_identical(evaluated$matcher_status, rep("evaluated", n))
    # These two never read `*`; every other mode falls back to it.
    expected <- ifelse(
      res$group_selection %in% c("exact_or_suffix_only", "ranked_names_only"),
      "allow", "disallow"
    )
    expect_identical(evaluated$url_decision, expected, info = backend)
    expect_true(all(is.na(evaluated$error_class)), info = backend)
    expect_identical(evaluated$group_selection, res$group_selection,
                     info = backend)
    # An unrecorded token is decided by the `*` group, not left
    # unsupported: written out literally, not through the resolver.
    images <- res$robots_product_token == "YandexImages"
    expect_identical(evaluated$url_decision[images], "disallow",
                     info = backend)
  }
})

test_that("the names of the inputs change nothing", {
  backends <- c("yandex", "bing")
  tokens <- c("YandexImages", "bingbotx")
  want <- rp_resolve(backends, tokens)
  expect_match(want$note[[1L]], rp_note_n3, fixed = TRUE)
  for (names in list(c("a", "b"), c("a", "a"), c("", ""), c("a", NA))) {
    expect_identical(rp_resolve(stats::setNames(backends, names), tokens), want)
    expect_identical(rp_resolve(backends, stats::setNames(tokens, names)), want)
    expect_identical(
      rp_resolve(stats::setNames("yandex", names[[2L]]), tokens[[1L]]),
      rp_resolve("yandex", tokens[[1L]])
    )
  }
})
