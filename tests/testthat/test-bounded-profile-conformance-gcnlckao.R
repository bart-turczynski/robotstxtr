# Conformance gate for the published bounded-profile selectors (ROBO-gcnlckao,
# PT2; parent ROBO-pkpnvfzp).
#
# The contract publishes, per `recorded_profiles` backend (`bounded_profiles`
# until ROBO-bqfdoimn), which selectors are recorded AND how each one selects
# a user-agent group. Since ROBO-bqfdoimn every other in-grammar token gets
# the core's generic mode, `exact_else_wildcard`, which BP8 and BP11 pin.
# Both halves have to be true of the matcher, so this suite asserts
# SELECTION BEHAVIOR rather than `matcher_status` alone.
#
# Why status alone is not enough: a suite that only checks "every published
# token evaluates" proves the table has no false POSITIVES and nothing else. It
# cannot see changed case-folding, a `group_selection` value that no longer
# matches what the core does, or an accidental broadening in which every token
# starts evaluating. The published behavior is the contract, so the behavior
# is what gets pinned here.
#
# KNOWN LIMIT, deliberate. This direction catches false positives only. A token
# newly accepted by a vendored core but absent from the published table will not
# surface here, because nothing enumerates the core's accepted set -- that is
# what option (a), a native enumeration binding, would have bought. An
# unpublished-but-accepted token is a conservative false negative: it makes the
# contract understate the backend, which cannot cause the sitemapr-class failure
# this table exists to prevent. Revisit if a profile library ever gains tokens
# out of step with a package release.
#
# Uniquely prefixed (bp_) helpers -- avoid collision with sibling suites.
# ---------------------------------------------------------------------------

bp_target <- "https://example.test/private"

# Evaluate `tokens` against one robots.txt body on one backend, forcing the
# supplied-body use_rules path. An allow_all, transport or other policy
# short-circuit never invokes the matcher, which would make every assertion
# below vacuously true, so the caller asserts policy_action too.
bp_eval <- function(backend, body, tokens, url = bp_target) {
  n <- length(tokens)
  robots_evaluate_text_v1(
    robots_txt = body,
    url = rep(url, n),
    robots_product_token = tokens,
    robots_policy_ruleset = rep(backend, n),
    matcher_backend = rep(backend, n)
  )$results
}

# Evaluate and assert the matcher was actually reached, then return the rows.
bp_eval_matched <- function(backend, body, tokens, url = bp_target) {
  res <- bp_eval(backend, body, tokens, url)
  expect_identical(
    unique(res$policy_action), "use_rules",
    info = "policy short-circuited; the matcher never ran"
  )
  res
}

bp_profiles <- function(backend) {
  robots_engine_contract_v1()$matcher_capability[[backend]]$supported_profiles
}

bp_available <- function(backend) {
  identical(engine_matcher_availability_v1()[[backend]], "available")
}

# The per-backend vocabulary for a selector the core refuses. The two backends
# do NOT report it identically and are deliberately not normalized: Yandex
# folds it into the generic not_evaluated status, Bing raises a v2 status of
# its own. Since ROBO-bqfdoimn the cores refuse only a token outside RFC
# 9309's identifier grammar, which the facades refuse first, so only a direct
# adapter call (BP9) reaches this vocabulary.
bp_unsupported <- list(
  yandex = list(
    matcher_status = "not_evaluated",
    reason = "unsupported_product_token",
    error_class = "robots_unsupported_product_token"
  ),
  bing = list(
    matcher_status = "unsupported_profile",
    reason = "unsupported_profile",
    error_class = "robots_unsupported_profile"
  )
)

# Selectors that must stay unsupported on each backend: real crawler identities
# (the sitemapr trap), affixed and partial spellings, whitespace-bearing values,
# and the wildcard, which is a group label but never a selector. A non-ASCII
# look-alike (Cyrillic U+0445 and U+043E) and digits only are here too, the
# rows the google and rfc9309 backends refuse as not RFC 9309 identifiers
# before any fetch (ROBO-mtmkpwuf).
# The near misses inside the RFC 9309 identifier grammar reach the core,
# which decides them by its generic token mode since ROBO-bqfdoimn (U4):
# the groups naming the token whole, else `*`, never the recorded profile
# they resemble. Those outside it are refused as input before any core
# (design/reader-token-model.md sections 2.1 and 5). `YandexBot` left this
# list with robotstxtyandex 0.3.0, which accepts it (ROBO-hegmdbon).
bp_near_misses <- list(
  yandex = c(
    "YandexImages", "YandexMobileBot", "YandexAccessibilityBot",
    "YandexComBot", "YandexAdditional"
  ),
  bing = c("msnbot", "BingPreview", "bing", "adidx")
)

bp_out_of_grammar <- list(
  yandex = c(
    "Yandex/1.0", "Yandex Additional Bot", " Yandex", "Yandex ", "*",
    "Yandeх", "123"
  ),
  bing = c(
    "Bingbot/2.0", "bingbot2", "bing bot", " bingbot", "bingbot ", "*",
    "bingbоt", "123"
  )
)

bp_backends <- c("yandex", "bing")

# ---------------------------------------------------------------------------
# The published table itself
# ---------------------------------------------------------------------------

test_that("BP1 the published profile tables are exactly the frozen sets", {
  expect_identical(
    bp_profiles("yandex")[, c("accepted_token", "group_selection")],
    data.frame(
      accepted_token = c("YandexBot", "Yandex", "YandexAdditionalBot"),
      group_selection = c(
        "prefix_else_wildcard", "prefix_else_wildcard", "exact_only"
      ),
      stringsAsFactors = FALSE
    )
  )
  expect_identical(
    bp_profiles("bing")[, c("accepted_token", "group_selection")],
    data.frame(
      accepted_token = c("bingbot", "adidxbot"),
      group_selection = c("exact_or_suffix_else_wildcard", "exact_only"),
      stringsAsFactors = FALSE
    )
  )

  # `YandexBot` is the main indexing robot's canonical name and `Yandex` its
  # alias: both name one profile (ROBO-hegmdbon). A robot no profile models
  # never appears as a published selector.
  expect_identical(
    bp_profiles("yandex")$profile_id[1:2], c("yandex", "yandex")
  )
  expect_false("YandexImages" %in% bp_profiles("yandex")$accepted_token)
  expect_false("msnbot" %in% bp_profiles("bing")$accepted_token)
})

test_that("BP2 only recorded-profile backends publish selector data", {
  cap <- robots_engine_contract_v1()$matcher_capability
  fields <- c(
    "product_token_role", "product_token_comparison", "supported_profiles"
  )

  for (backend in bp_backends) {
    expect_identical(cap[[backend]]$token_policy, "recorded_profiles")
    expect_true(all(fields %in% names(cap[[backend]])))
    expect_identical(
      cap[[backend]]$product_token_role, "matcher_profile_selector"
    )
    expect_identical(
      cap[[backend]]$product_token_comparison, "ascii_case_insensitive_exact"
    )
  }

  # An unbounded backend has no closed set, so it publishes none of the three.
  for (backend in c("google", "rfc9309")) {
    expect_false(any(fields %in% names(cap[[backend]])))
  }
})

# ---------------------------------------------------------------------------
# Selection behavior, driven from the published table
# ---------------------------------------------------------------------------

test_that("BP3 each published selector is selected by its own exact group", {
  for (backend in bp_backends) {
    skip_if_not(bp_available(backend), sprintf("%s unavailable", backend))
    profiles <- bp_profiles(backend)

    for (i in seq_len(nrow(profiles))) {
      token <- profiles$accepted_token[i]
      body <- sprintf("User-agent: %s\nDisallow: /private", token)
      res <- bp_eval_matched(backend, body, token)

      expect_identical(res$matcher_status, "evaluated", info = token)
      expect_identical(res$url_decision, "disallow", info = token)
      expect_identical(res$reason, "rule_disallow", info = token)
    }
  }
})

test_that("BP4 a sibling profile's group never selects another profile", {
  for (backend in bp_backends) {
    skip_if_not(bp_available(backend), sprintf("%s unavailable", backend))
    # One selector per profile: an alias (`Yandex` for `YandexBot`) names the
    # same profile, so it is not a sibling.
    profiles <- bp_profiles(backend)
    tokens <- profiles$accepted_token[!duplicated(profiles$profile_id)]
    expect_length(tokens, 2L)

    # Each token addressed by the OTHER token's group only. With no group of its
    # own and no wildcard present, nothing constrains it.
    for (i in seq_along(tokens)) {
      other <- tokens[setdiff(seq_along(tokens), i)]
      body <- sprintf("User-agent: %s\nDisallow: /private", other)
      res <- bp_eval_matched(backend, body, tokens[i])

      expect_identical(res$matcher_status, "evaluated", info = tokens[i])
      expect_identical(res$url_decision, "allow", info = tokens[i])
      expect_identical(res$reason, "default_allow", info = tokens[i])
    }
  }
})

test_that("BP5 wildcard fallback follows the published group_selection", {
  wildcard_body <- "User-agent: *\nDisallow: /private"

  for (backend in bp_backends) {
    skip_if_not(bp_available(backend), sprintf("%s unavailable", backend))
    profiles <- bp_profiles(backend)

    for (i in seq_len(nrow(profiles))) {
      token <- profiles$accepted_token[i]
      mode <- profiles$group_selection[i]
      res <- bp_eval_matched(backend, wildcard_body, token)

      expect_identical(res$matcher_status, "evaluated", info = token)
      if (mode %in% c("exact_else_wildcard", "exact_or_suffix_else_wildcard",
                      "prefix_else_wildcard")) {
        # No group names it, so the wildcard group applies.
        expect_identical(res$url_decision, "disallow", info = token)
        expect_identical(res$reason, "rule_disallow", info = token)
      } else {
        # exact_only: the wildcard group is invisible to this profile.
        expect_identical(res$url_decision, "allow", info = token)
        expect_identical(res$reason, "default_allow", info = token)
      }
    }
  }
})

test_that("BP6 an exact group beats a wildcard group for both modes", {
  # Both modes merge exactly-named groups; they differ only in the FALLBACK.
  # With both groups present, every profile must take its own.
  for (backend in bp_backends) {
    skip_if_not(bp_available(backend), sprintf("%s unavailable", backend))

    for (token in bp_profiles(backend)$accepted_token) {
      body <- sprintf(
        "User-agent: *\nDisallow: /private\n\nUser-agent: %s\nAllow: /private",
        token
      )
      res <- bp_eval_matched(backend, body, token)
      expect_identical(res$matcher_status, "evaluated", info = token)
      expect_identical(res$url_decision, "allow", info = token)
    }
  }
})

# ---------------------------------------------------------------------------
# Comparison mode
# ---------------------------------------------------------------------------

test_that("BP7 selectors resolve ASCII case-insensitively and identically", {
  for (backend in bp_backends) {
    skip_if_not(bp_available(backend), sprintf("%s unavailable", backend))

    for (token in bp_profiles(backend)$accepted_token) {
      upper <- chartr(
        paste(letters, collapse = ""), paste(LETTERS, collapse = ""), token
      )
      spellings <- unique(c(token, ascii_lower(token), upper))
      # The group is written in the canonical spelling; only the SELECTOR case
      # varies, so any difference is the comparison mode and nothing else.
      body <- sprintf("User-agent: %s\nDisallow: /private", token)
      res <- bp_eval_matched(backend, body, spellings)

      expect_identical(
        res$matcher_status, rep("evaluated", length(spellings)), info = token
      )
      expect_identical(
        res$url_decision, rep("disallow", length(spellings)), info = token
      )
      # Case folding is total: every spelling gives one distinct outcome.
      expect_length(unique(res$reason), 1L)
    }
  }
})

# ---------------------------------------------------------------------------
# Rejection, with each backend's own vocabulary
# ---------------------------------------------------------------------------

test_that("BP8 in-grammar near misses get the generic mode, not a profile", {
  # Each backend's body names its recorded profile, then `*`. A near miss
  # never reads the recorded group (no prefix, suffix or alias widening): it
  # reads `*`, as project behavior.
  bodies <- c(
    yandex = paste0("User-agent: Yandex\nAllow: /\n\n",
                    "User-agent: *\nDisallow: /private"),
    bing = paste0("User-agent: bingbot\nAllow: /\n\n",
                  "User-agent: *\nDisallow: /private")
  )
  for (backend in bp_backends) {
    skip_if_not(bp_available(backend), sprintf("%s unavailable", backend))
    tokens <- bp_near_misses[[backend]]
    n <- length(tokens)

    res <- bp_eval_matched(backend, bodies[[backend]], tokens)

    expect_identical(res$matcher_status, rep("evaluated", n), info = backend)
    expect_identical(res$url_decision, rep("disallow", n), info = backend)
    expect_identical(res$reason, rep("rule_disallow", n), info = backend)
    expect_identical(res$group_token, rep("*", n), info = backend)
    expect_true(all(is.na(res$error_class)), info = backend)
    expect_identical(res$group_selection, rep("exact_else_wildcard", n),
                     info = backend)
    expect_identical(res$group_selection_provenance,
                     rep("project_behavior", n), info = backend)

    # Its own group, named whole, decides it.
    for (token in tokens) {
      own <- bp_eval_matched(
        backend,
        sprintf("User-agent: %s\nDisallow: /private\n\nUser-agent: *\nAllow: /",
                token),
        token
      )
      expect_identical(own$url_decision, "disallow", info = token)
      expect_identical(own$group_token, token, info = token)
    }
  }
})

test_that("BP8 out-of-grammar near misses are refused as input", {
  for (backend in bp_backends) {
    skip_if_not(bp_available(backend), sprintf("%s unavailable", backend))
    tokens <- bp_out_of_grammar[[backend]]
    res <- bp_eval(backend, "User-agent: *\nDisallow: /private", tokens)
    n <- length(tokens)
    expect_identical(res$matcher_status, rep("not_evaluated", n),
                     info = backend)
    expect_identical(res$reason, rep("input_invalid", n), info = backend)
    expect_identical(res$error_stage, rep("input", n), info = backend)
    expect_identical(
      res$error_class, rep("robots_invalid_product_token", n), info = backend
    )
    expect_true(all(is.na(res$url_decision)))
    expect_true(all(is.na(res$group_selection)))
  }
})

test_that("BP8b an empty selector is invalid input, not an unknown profile", {
  # The empty string is rejected one layer EARLIER than an unknown selector, at
  # input validation, and both backends agree there. Kept separate from BP8 so
  # the two layers cannot be conflated: an unaccepted-but-well-formed token is a
  # profile question, an empty one never reaches the profile lookup at all.
  for (backend in bp_backends) {
    skip_if_not(bp_available(backend), sprintf("%s unavailable", backend))
    res <- bp_eval(backend, "User-agent: *\nDisallow: /private", "")

    expect_identical(res$matcher_status, "not_evaluated", info = backend)
    expect_identical(res$reason, "input_invalid", info = backend)
    expect_identical(
      res$error_class, "robots_invalid_product_token", info = backend
    )
    expect_identical(res$error_stage, "input", info = backend)
    expect_true(is.na(res$url_decision))
  }
})

test_that("BP9 the two backends do not share a rejection vocabulary", {
  skip_if_not(bp_available("yandex"), "yandex unavailable")
  skip_if_not(bp_available("bing"), "bing unavailable")

  # Guards against a well-meaning future normalization of the two shapes. If
  # they are ever deliberately unified, this test is the place that records the
  # decision -- it must not be deleted silently. Since ROBO-bqfdoimn only a
  # token outside the grammar reaches a core's refusal, and the facades refuse
  # such a token first, so the adapters are called directly.
  body <- list(charToRaw("User-agent: *\nDisallow: /private"))
  y <- match_yandex_v1(body, bp_target, "Yandex/1.0")
  b <- match_bing_v1(body, bp_target, "Bingbot/2.0")

  expect_false(identical(y$matcher_status, b$matcher_status))
  expect_false(identical(y$error_class, b$error_class))
  for (backend in bp_backends) {
    got <- if (backend == "yandex") y else b
    expected <- bp_unsupported[[backend]]
    expect_identical(got$matcher_status, expected$matcher_status,
                     info = backend)
    expect_identical(got$reason, expected$reason, info = backend)
    expect_identical(got$error_class, expected$error_class, info = backend)
    expect_true(is.na(got$url_decision), info = backend)
    expect_true(is.na(got$group_token), info = backend)
  }
})

# ---------------------------------------------------------------------------
# Table-vs-matcher agreement, the property the publication actually claims
# ---------------------------------------------------------------------------

test_that("BP10 every published selector is accepted by its own backend", {
  for (backend in bp_backends) {
    skip_if_not(bp_available(backend), sprintf("%s unavailable", backend))
    tokens <- bp_profiles(backend)$accepted_token

    res <- bp_eval_matched(
      backend, "User-agent: *\nDisallow: /private", tokens
    )
    # None of them is rejected: whatever the decision, the matcher ran.
    expect_identical(res$matcher_status, rep("evaluated", length(tokens)))
    expect_false(any(res$reason %in% c(
      "unsupported_product_token", "unsupported_profile"
    )))
  }
})

test_that("BP11 a published selector gets no profile on the other backend", {
  skip_if_not(bp_available("yandex"), "yandex unavailable")
  skip_if_not(bp_available("bing"), "bing unavailable")

  # The recorded sets do not leak across vendors: on the other backend a
  # recorded token is any other token, decided by the generic mode. On a
  # `*`-only body that reads `*`, so `adidxbot` and `YandexAdditionalBot`
  # lose their exact_only profile there.
  body <- "User-agent: *\nDisallow: /private"
  crossed <- list(
    yandex = bp_eval("yandex", body, bp_profiles("bing")$accepted_token),
    bing = bp_eval("bing", body, bp_profiles("yandex")$accepted_token)
  )
  for (backend in bp_backends) {
    got <- crossed[[backend]]
    n <- nrow(got)
    expect_identical(got$matcher_status, rep("evaluated", n), info = backend)
    expect_identical(got$url_decision, rep("disallow", n), info = backend)
    expect_identical(got$group_token, rep("*", n), info = backend)
    expect_identical(got$group_selection_provenance,
                     rep("project_behavior", n), info = backend)
  }
  # Nor do the recorded widenings: on yandex, bingbot reads no `bingbot/2.0`
  # group (B2), and on bing, YandexBot reads no `Yandex` group (the prefix
  # rule).
  b2 <- "User-agent: bingbot/2.0\nDisallow: /private\n\nUser-agent: *\nAllow: /"
  expect_identical(bp_eval("yandex", b2, "bingbot")$url_decision, "allow")
  expect_identical(bp_eval("bing", b2, "bingbot")$url_decision, "disallow")
  yx <- "User-agent: Yandex\nDisallow: /private\n\nUser-agent: *\nAllow: /"
  expect_identical(bp_eval("bing", yx, "YandexBot")$url_decision, "allow")
  expect_identical(bp_eval("yandex", yx, "YandexBot")$url_decision, "disallow")
})
