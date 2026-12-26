# The recorded-profile selectors the contract publishes for the bing and
# yandex backends, checked against what the matcher does with them
# (design/reader-token-model.md sections 2.1, 5 and 7). The published table
# says which tokens are recorded and how each selects a User-agent group;
# every other token inside the RFC 9309 identifier grammar (section 2.2.1)
# gets the cores' generic mode, `exact_else_wildcard`. Both halves are
# claims about behavior, so selection behavior is asserted here, never
# `matcher_status` alone.
#
# Known limit: this catches a published selector the matcher does not honor
# (a false positive). A token a vendored core accepts but the table omits
# only understates the backend and does not surface here.

bp_target <- "https://example.test/private"

# Evaluate `tokens` against one supplied body on one backend.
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

# Evaluate and assert the matcher was reached: a policy short-circuit never
# runs it, which would make every selection assertion vacuous.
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

# In-grammar spellings near a recorded selector, and an unrelated crawler's
# token: the generic mode decides them, never the profile they resemble.
bp_near_misses <- list(
  yandex = c(
    "YandexImages", "YandexMobileBot", "YandexAccessibilityBot",
    "YandexComBot", "YandexAdditional"
  ),
  bing = c("msnbot", "BingPreview", "bing", "adidx")
)

# Outside the identifier grammar: version suffixes, spaces, `*`, a Cyrillic
# look-alike letter (U+0445, U+043E) and digits. Refused as input.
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

# --- The published table ----------------------------------------------------

test_that("the published profile tables are exactly the recorded sets", {
  # design/reader-token-model.md section 7: bingbot and adidxbot
  # exact-or-suffix, adidxbot without `*`; YandexBot and its alias Yandex
  # prefix-matching, YandexAdditionalBot by ranked names.
  expect_identical(
    bp_profiles("yandex")[, c("accepted_token", "group_selection")],
    data.frame(
      accepted_token = c("YandexBot", "Yandex", "YandexAdditionalBot"),
      group_selection = c(
        "prefix_else_wildcard", "prefix_else_wildcard", "ranked_names_only"
      ),
      stringsAsFactors = FALSE
    )
  )
  expect_identical(
    bp_profiles("bing")[, c("accepted_token", "group_selection")],
    data.frame(
      accepted_token = c("bingbot", "adidxbot"),
      group_selection = c("exact_or_suffix_else_wildcard",
                          "exact_or_suffix_only"),
      stringsAsFactors = FALSE
    )
  )
  # YandexBot and Yandex name one profile.
  expect_identical(
    bp_profiles("yandex")$profile_id[1:2], c("yandex", "yandex")
  )
  expect_false("YandexImages" %in% bp_profiles("yandex")$accepted_token)
  expect_false("msnbot" %in% bp_profiles("bing")$accepted_token)
})

test_that("only the recorded-profile backends publish selector data", {
  contract <- robots_engine_contract_v1()
  cap <- contract$matcher_capability
  fields <- c(
    "product_token_role", "product_token_comparison", "supported_profiles"
  )
  for (backend in bp_backends) {
    # Every selection case below needs the backend compiled in.
    expect_identical(contract$matcher_availability[[backend]], "available")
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

# --- Selection behavior, driven from the published table --------------------

test_that("each published selector is selected by its own exact group", {
  for (backend in bp_backends) {
    profiles <- bp_profiles(backend)
    for (token in profiles$accepted_token) {
      body <- sprintf("User-agent: %s\nDisallow: /private", token)
      res <- bp_eval_matched(backend, body, token)
      expect_identical(res$matcher_status, "evaluated", info = token)
      expect_identical(res$url_decision, "disallow", info = token)
      expect_identical(res$reason, "rule_disallow", info = token)
    }
  }
})

test_that("a sibling profile's group never selects another profile", {
  for (backend in bp_backends) {
    # One selector per profile: an alias names the same profile.
    profiles <- bp_profiles(backend)
    tokens <- profiles$accepted_token[!duplicated(profiles$profile_id)]
    expect_length(tokens, 2L)
    # Each token addressed by the other's group only, with no `*` group:
    # nothing constrains it.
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

test_that("the wildcard fallback follows the published group_selection", {
  wildcard_body <- "User-agent: *\nDisallow: /private"
  for (backend in bp_backends) {
    profiles <- bp_profiles(backend)
    for (i in seq_len(nrow(profiles))) {
      token <- profiles$accepted_token[i]
      res <- bp_eval_matched(backend, wildcard_body, token)
      expect_identical(res$matcher_status, "evaluated", info = token)
      if (profiles$group_selection[i] %in%
            c("exact_or_suffix_only", "ranked_names_only")) {
        # The `*` group is invisible to such a profile.
        expect_identical(res$url_decision, "allow", info = token)
        expect_identical(res$reason, "default_allow", info = token)
      } else {
        expect_identical(res$url_decision, "disallow", info = token)
        expect_identical(res$reason, "rule_disallow", info = token)
      }
    }
  }
})

test_that("an exact group beats a wildcard group in every mode", {
  for (backend in bp_backends) {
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

# --- Comparison mode --------------------------------------------------------

test_that("selectors resolve ASCII case-insensitively and identically", {
  for (backend in bp_backends) {
    for (token in bp_profiles(backend)$accepted_token) {
      upper <- chartr(
        paste(letters, collapse = ""), paste(LETTERS, collapse = ""), token
      )
      lower <- chartr(
        paste(LETTERS, collapse = ""), paste(letters, collapse = ""), token
      )
      spellings <- unique(c(token, lower, upper))
      # The group keeps the canonical spelling; only the selector's case
      # varies, so any difference is the comparison mode.
      body <- sprintf("User-agent: %s\nDisallow: /private", token)
      res <- bp_eval_matched(backend, body, spellings)
      n <- length(spellings)
      expect_identical(res$matcher_status, rep("evaluated", n), info = token)
      expect_identical(res$url_decision, rep("disallow", n), info = token)
      expect_length(unique(res$reason), 1L)
    }
  }
})

# --- Tokens outside the recorded set ----------------------------------------

test_that("in-grammar near misses get the generic mode, not a profile", {
  # Each body names the recorded profile, then `*`. A near miss never reads
  # the recorded group (no prefix, suffix or alias widening): it reads `*`.
  bodies <- c(
    yandex = paste0("User-agent: Yandex\nAllow: /\n\n",
                    "User-agent: *\nDisallow: /private"),
    bing = paste0("User-agent: bingbot\nAllow: /\n\n",
                  "User-agent: *\nDisallow: /private")
  )
  for (backend in bp_backends) {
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

test_that("out-of-grammar tokens are refused as input on both backends", {
  for (backend in bp_backends) {
    tokens <- bp_out_of_grammar[[backend]]
    n <- length(tokens)
    res <- bp_eval(backend, "User-agent: *\nDisallow: /private", tokens)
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

test_that("an empty selector is invalid input, not an unknown profile", {
  for (backend in bp_backends) {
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

# --- Table against matcher --------------------------------------------------

test_that("every published selector is accepted by its own backend", {
  for (backend in bp_backends) {
    tokens <- bp_profiles(backend)$accepted_token
    res <- bp_eval_matched(
      backend, "User-agent: *\nDisallow: /private", tokens
    )
    expect_identical(res$matcher_status, rep("evaluated", length(tokens)))
    expect_false(any(res$reason %in% c(
      "unsupported_product_token", "unsupported_profile"
    )))
  }
})

test_that("a published selector gets no profile on the other backend", {
  # On the other vendor a recorded token is any other token: on a `*`-only
  # body it reads `*`, so adidxbot and YandexAdditionalBot lose their
  # `*`-ignoring profile there.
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
  # Nor do the recorded widenings: bing's suffix rule (a `bingbot/2.0`
  # group selects bingbot) is not yandex's, and yandex's prefix rule (a
  # `Yandex` group selects YandexBot) is not bing's.
  b2 <- "User-agent: bingbot/2.0\nDisallow: /private\n\nUser-agent: *\nAllow: /"
  expect_identical(bp_eval("yandex", b2, "bingbot")$url_decision, "allow")
  expect_identical(bp_eval("bing", b2, "bingbot")$url_decision, "disallow")
  yx <- "User-agent: Yandex\nDisallow: /private\n\nUser-agent: *\nAllow: /"
  expect_identical(bp_eval("bing", yx, "YandexBot")$url_decision, "allow")
  expect_identical(bp_eval("yandex", yx, "YandexBot")$url_decision, "disallow")
})
