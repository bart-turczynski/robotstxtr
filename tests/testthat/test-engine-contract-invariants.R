# The engine contract's fail-closed guards: the published capability table,
# the matcher registry, an adapter's decision frame and the v2 status and
# provenance vocabularies. Each guard aborts on a package bug, never on user
# input, so each case breaks one published value and expects its abort.

# ASCII upper case, whatever the locale.
ascii_upper_test <- function(x) {
  chartr("abcdefghijklmnopqrstuvwxyz", "ABCDEFGHIJKLMNOPQRSTUVWXYZ", x)
}

cap_broken <- function(edit) {
  cap <- engine_backend_capability_v1()
  edit(cap)
}

expect_cap_abort <- function(cap, pattern) {
  expect_error(validate_backend_capability_v1(cap), pattern,
               class = "robotstxtr_matcher_capability_invariant")
}

test_that("the published capability table passes its own guard", {
  cap <- engine_backend_capability_v1()
  expect_identical(validate_backend_capability_v1(cap), cap)
})

test_that("a bounded backend publishes its profile table, an unbounded none", {
  expect_cap_abort(cap_broken(function(cap) {
    cap$yandex$supported_profiles <- NULL
    cap
  }), "yandex is recorded_profiles but omits: supported_profiles")
  expect_cap_abort(cap_broken(function(cap) {
    cap$rfc9309$product_token_role <- "group_selector"
    cap
  }), "rfc9309 is not recorded_profiles but publishes: product_token_role")
  expect_cap_abort(cap_broken(function(cap) {
    cap$bing$supported_profiles <- cap$bing$supported_profiles[0L, ]
    cap
  }), "bing must publish a non-empty supported_profiles frame")
})

test_that("a profile table keeps its columns, modes, tokens and revisions", {
  edit_profiles <- function(f) {
    cap_broken(function(cap) {
      cap$yandex$supported_profiles <- f(cap$yandex$supported_profiles)
      cap
    })
  }
  expect_cap_abort(edit_profiles(function(p) p[, -1L]),
                   "supported_profiles columns must be exactly")
  expect_cap_abort(edit_profiles(function(p) {
    p$group_selection[[1L]] <- "longest_match"
    p
  }), "unknown group_selection: longest_match")
  expect_cap_abort(edit_profiles(function(p) {
    p$accepted_token[[2L]] <- ascii_upper_test(p$accepted_token[[1L]])
    p
  }), "case-duplicate accepted_token")
  expect_cap_abort(edit_profiles(function(p) {
    p$profile_revision[[1L]] <- ""
    p
  }), "empty profile_revision")
})

test_that("only Google publishes crawler tokens, in their declared shape", {
  edit_tokens <- function(f) {
    cap_broken(function(cap) {
      cap$google$crawler_tokens <- f(cap$google$crawler_tokens)
      cap
    })
  }
  expect_cap_abort(cap_broken(function(cap) {
    cap$rfc9309$crawler_tokens <- cap$google$crawler_tokens
    cap
  }), "rfc9309 is not arbitrary_valid but publishes crawler_tokens")
  expect_cap_abort(edit_tokens(function(t) t[0L, ]),
                   "crawler_tokens must be a non-empty frame")
  expect_cap_abort(edit_tokens(function(t) {
    t$group_selection[[1L]] <- "prefix_else_wildcard"
    t
  }), "unknown crawler group_selection: prefix_else_wildcard")
  expect_cap_abort(edit_tokens(function(t) {
    t$parent_token[[1L]] <- NA_character_
    t
  }), "must name a parent token exactly on the")
  expect_cap_abort(edit_tokens(function(t) {
    t$crawler_token[[2L]] <- ascii_upper_test(t$crawler_token[[1L]])
    t
  }), "must compare tokens ascii_case_insensitive_exact, each once")
  expect_cap_abort(edit_tokens(function(t) {
    parent <- which(!is.na(t$parent_token) & nzchar(t$parent_token))[[1L]]
    t$crawler_token[[nrow(t)]] <- t$parent_token[[parent]]
    t
  }), "chains parent tokens: Googlebot")
})

test_that("every backend publishes the one product-token grammar", {
  expect_cap_abort(cap_broken(function(cap) {
    cap$bing$product_token_grammar <- NULL
    cap
  }), "bing must publish product_token_grammar")
})

test_that("only rfc9309 publishes variant points, each inside its readings", {
  expect_cap_abort(cap_broken(function(cap) {
    cap$google$variant_points <- cap$rfc9309$variant_points
    cap
  }), "google must publish variant_points exactly when it is rfc9309")
  expect_cap_abort(cap_broken(function(cap) {
    vp <- cap$rfc9309$variant_points
    cap$rfc9309$variant_points <- rbind(vp, vp[1L, ])
    cap
  }), "each id once and no NA")
  expect_cap_abort(cap_broken(function(cap) {
    cap$rfc9309$variant_points$p[[1L]] <- "no-such-reading"
    cap
  }), "p outside R or R outside C")
})

expect_registry_abort <- function(edit, pattern) {
  registry <- engine_matcher_registry_v1()
  expect_error(validate_matcher_registry_v1(edit(registry)), pattern,
               class = "robotstxtr_matcher_registry_invariant")
}

test_that("the matcher registry names each backend with a coherent entry", {
  expect_identical(validated_matcher_registry_v1(),
                   engine_matcher_registry_v1())
  expect_registry_abort(function(r) r[rev(names(r))],
                        "registry names must be exactly")
  expect_registry_abort(function(r) {
    r$google$callable <- NULL
    r
  }, "`google` must define revision, availability, and callable")
  expect_registry_abort(function(r) {
    r$bing$revision <- ""
    r
  }, "`bing` must have one non-empty revision")
  expect_registry_abort(function(r) {
    r$yandex$availability <- "maybe"
    r
  }, "`yandex` has an invalid availability state")
  expect_registry_abort(function(r) {
    r$rfc9309$callable <- "match_rfc9309_v1"
    r
  }, "available backend `rfc9309` must have a registered callable")
  expect_registry_abort(function(r) {
    r$bing$availability <- "capability_unavailable"
    r
  }, "unavailable backend `bing` must not have a registered callable")
  expect_registry_abort(function(r) {
    r$bing$revision <- "capability-unavailable-v1"
    r
  }, "`bing` revision and availability disagree")
})

test_that("an adapter's decision frame must keep the contract's shape", {
  good <- data.frame(
    matcher_status = "ok", url_decision = "allow", reason = "default_allow",
    matched_line = NA_integer_, matched_rule_type = NA_character_,
    matched_rule_value = NA_character_, matcher_input_bytes = 0L,
    matcher_body_truncated = FALSE, error_stage = NA_character_,
    error_class = NA_character_, error_message = NA_character_,
    stringsAsFactors = FALSE
  )
  good$matched_rule_value_raw <- list(NULL)
  expect_identical(check_matcher_output_v1(good, 1L, "fake"), good)
  cls <- "robotstxtr_matcher_output_invariant"
  expect_error(check_matcher_output_v1(list(), 1L, "fake"),
               "`fake` broke its output contract: it returned no data frame",
               class = cls)
  expect_error(check_matcher_output_v1(good, 2L, "fake"),
               "1 row\\(s\\) for 2 input row\\(s\\)", class = cls)
  expect_error(check_matcher_output_v1(good[, -1L], 1L, "fake"),
               "missing column\\(s\\): matcher_status", class = cls)
  flat <- good
  flat$matched_rule_value_raw <- "x"
  expect_error(check_matcher_output_v1(flat, 1L, "fake"),
               "is not a list column", class = cls)
})

test_that("statuses and provenances outside the published sets abort", {
  expect_error(validate_matcher_status_v2(c("allowed", NA)),
               "outside the engine-aware/v2 set: allowed, NA",
               class = "robotstxtr_matcher_status_invariant")
  expect_identical(validate_group_selection_provenance_v1(NA_character_),
                   NA_character_)
  expect_error(validate_group_selection_provenance_v1("guessed"),
               "provenance outside the published set: guessed",
               class = "robotstxtr_group_selection_provenance_invariant")
})

test_that("a reader is NULL or one published id", {
  expect_null(validate_reader_v1(NULL))
  expect_error(validate_reader_v1(c("google", "bing")), "`reader` must be NULL",
               class = "robotstxtr_invalid_reader")
  expect_error(validate_reader_v1("altavista"), "`reader` must be NULL",
               class = "robotstxtr_invalid_reader")
})

test_that("a matched line the parse collector never saw aborts", {
  lookups <- list(s = list(line = 2L, type = "disallow", value = "/x"))
  got <- correlate_match_metadata(c(2L, 0L), c("s", "s"), c(NA, NA),
                                  c(NA, NA), lookups)
  expect_identical(got$matched_rule_type, c("disallow", NA))
  expect_error(
    correlate_match_metadata(3L, "s", NA, NA, lookups),
    "matched line 3 for source \"s\" has no collected directive",
    class = "robotstxtr_missing_collected_line"
  )
})
