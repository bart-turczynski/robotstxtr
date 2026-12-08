# ROBO-fbbmvbob: Google crawler tokens on the v1 `google` ruleset with the
# `google` matcher backend.
#
# A crawler that Google's common-crawlers page lists with a parent token
# (Googlebot-Image -> Googlebot) obeys its own group, else its parent's,
# else `*`; the groups are never merged. AdsBot-Google, AdsBot-Google-Mobile,
# Mediapartners-Google and APIs-Google ignore `*` (special-case crawlers).
# `group_token` records whose group decided. The table is
# google_crawler_tokens_v1() (design/engine-profiles.md section 5a). Before
# this layer the binding read the caller's one token, so Googlebot-Image
# with only a Googlebot group obeyed `*`, and AdsBot-Google obeyed a
# `*`-only body; the legacy functions still do, pinned below and in
# test-token-fallback-mxsphtoo.R.

ct_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

ct_parent_and_star <- function(parent = "Googlebot") {
  ct_lines(
    paste("User-agent:", parent),
    "Disallow: /g/",
    "",
    "User-agent: *",
    "Disallow: /s/"
  )
}

ct_star_only <- ct_lines("User-agent: *", "Disallow: /")

ct_gs_urls <- c("https://x.com/g/a.jpg", "https://x.com/s/a.jpg")

ct_eval <- function(body, url, token, ruleset = "google",
                    backend = "google") {
  robots_evaluate_text_v1(
    body, url,
    robots_product_token = token,
    robots_policy_ruleset = ruleset,
    matcher_backend = backend
  )$results
}

ct_children <- c(
  `Googlebot-Image` = "Googlebot",
  `Googlebot-Video` = "Googlebot",
  `Googlebot-News` = "Googlebot",
  `Google-InspectionTool` = "Googlebot",
  `Google-CloudVertexBot` = "Googlebot",
  `GoogleOther-Image` = "GoogleOther",
  `GoogleOther-Video` = "GoogleOther"
)

ct_ignore_star <- c(
  "AdsBot-Google", "AdsBot-Google-Mobile", "Mediapartners-Google",
  "APIs-Google"
)

test_that("the token table is the seven children and the AdsBot family", {
  table <- google_crawler_tokens_v1()
  expect_identical(
    table$crawler_token, c(names(ct_children), ct_ignore_star)
  )
  expect_identical(
    table$parent_token,
    c(unname(ct_children), rep(NA_character_, 4L))
  )
  expect_identical(
    table$group_selection,
    c(rep("exact_else_parent_else_wildcard", 7L), rep("exact_only", 4L))
  )
  expect_identical(
    unique(table$token_comparison), "ascii_case_insensitive_exact"
  )
  # The retired crawlers are not rows.
  expect_false(any(c("AdsBot-Google-Mobile-Apps", "Googlebot-Favicon") %in%
                     table$crawler_token))
  expect_true(all(startsWith(
    table$source, "https://developers.google.com/crawling/docs/"
  )))
})

test_that("the contract publishes the table and the moved revisions", {
  for (contract in list(robots_engine_contract_v1(),
                        robots_engine_contract_v2())) {
    cap <- contract$matcher_capability
    expect_identical(cap$google$crawler_tokens, google_crawler_tokens_v1())
    expect_identical(cap$google$token_policy, "arbitrary_valid")
    expect_identical(contract$schema_revision, "2026-12-07.1")
    expect_identical(
      contract$policy_revisions[["google"]], "google-robots-policy-2026-11-12"
    )
    # Only Google publishes one; the bounded backends keep their profiles.
    for (backend in c("yandex", "bing", "rfc9309")) {
      expect_null(cap[[backend]]$crawler_tokens, label = backend)
    }
  }
  # The parent mode is Google's alone: no bounded backend may publish it.
  expect_false("exact_else_parent_else_wildcard" %in%
                 supported_profile_selection_modes_v1())
  expect_identical(
    google_crawler_selection_modes_v1(),
    c("exact_else_parent_else_wildcard", "exact_only")
  )
})

test_that("the validator refuses a malformed crawler_tokens table", {
  base <- engine_backend_capability_v1()
  invalid <- function(cap) {
    expect_error(
      validate_backend_capability_v1(cap),
      class = "robotstxtr_matcher_capability_invariant"
    )
  }
  cap <- base
  cap$google$crawler_tokens$group_selection[[1L]] <- "exact_else_wildcard"
  invalid(cap)
  cap <- base
  cap$google$crawler_tokens$parent_token[[1L]] <- NA_character_
  invalid(cap)
  cap <- base
  cap$google$crawler_tokens$parent_token[[8L]] <- "Googlebot"
  invalid(cap)
  cap <- base
  cap$google$crawler_tokens$crawler_token[[2L]] <- "GOOGLEBOT-IMAGE"
  invalid(cap)
  cap <- base
  cap$google$crawler_tokens$token_comparison[[1L]] <- "prefix"
  invalid(cap)
  cap <- base
  cap$google$crawler_tokens$source <- NULL
  invalid(cap)
  # An NA comparison fails through the invariant, not an R error.
  cap <- base
  cap$google$crawler_tokens$token_comparison[[3L]] <- NA_character_
  invalid(cap)
  # An empty table.
  cap <- base
  cap$google$crawler_tokens <- cap$google$crawler_tokens[0L, ]
  invalid(cap)
  # A parent chain: a parent that is itself a listed crawler token.
  cap <- base
  cap$google$crawler_tokens$parent_token[[1L]] <- "googlebot-news"
  invalid(cap)
  # A bounded backend may publish neither the table nor the parent mode.
  cap <- base
  cap$bing$crawler_tokens <- google_crawler_tokens_v1()
  invalid(cap)
  cap <- base
  cap$bing$supported_profiles$group_selection[[1L]] <-
    "exact_else_parent_else_wildcard"
  invalid(cap)
  expect_identical(validate_backend_capability_v1(base), base)
})

test_that("a child with no group of its own follows its parent's group", {
  for (token in names(ct_children)) {
    parent <- ct_children[[token]]
    r <- ct_eval(ct_parent_and_star(parent), ct_gs_urls, token)
    expect_identical(r$url_decision, c("disallow", "allow"), label = token)
    expect_identical(r$matched_line, c(2L, NA_integer_), label = token)
    expect_identical(
      r$reason, c("rule_disallow", "default_allow"), label = token
    )
    expect_identical(r$group_token, c(parent, parent), label = token)
  }
})

test_that("an own group wins over the parent's, never merged", {
  body <- ct_lines(
    "User-agent: Googlebot",
    "Disallow: /g/",
    "",
    "User-agent: Googlebot-Image",
    "Disallow: /i/",
    "",
    "User-agent: *",
    "Disallow: /s/"
  )
  urls <- c(ct_gs_urls, "https://x.com/i/a.jpg")
  r <- ct_eval(body, urls, "Googlebot-Image")
  expect_identical(r$url_decision, c("allow", "allow", "disallow"))
  expect_identical(r$matched_line, c(NA_integer_, NA_integer_, 5L))
  expect_identical(r$group_token, rep("Googlebot-Image", 3L))
})

test_that("an own group with no matching rule keeps the parent out", {
  body <- ct_lines(
    "User-agent: Googlebot-Image",
    "Allow: /nothing",
    "",
    "User-agent: Googlebot",
    "Disallow: /"
  )
  r <- ct_eval(body, "https://x.com/x", "Googlebot-Image")
  expect_identical(r$url_decision, "allow")
  expect_identical(r$reason, "default_allow")
  expect_identical(r$group_token, "Googlebot-Image")
})

test_that("no own and no parent group falls back to *", {
  r <- ct_eval(ct_parent_and_star("Googlebot"), ct_gs_urls, "Storebot-Google")
  expect_identical(r$url_decision, c("allow", "disallow"))
  expect_identical(r$group_token, c("*", "*"))
  r <- ct_eval(ct_star_only, "https://x.com/a", "Googlebot-Image")
  expect_identical(r$url_decision, "disallow")
  expect_identical(r$matched_line, 2L)
  expect_identical(r$group_token, "*")
  # A token with its own group reports itself, as the caller spelled it.
  r <- ct_eval(ct_parent_and_star("Googlebot"), ct_gs_urls, "googlebot")
  expect_identical(r$url_decision, c("disallow", "allow"))
  expect_identical(r$group_token, c("googlebot", "googlebot"))
  # An empty body: no specific group, so `*`.
  r <- ct_eval("", "https://x.com/a", "Googlebot-Image")
  expect_identical(r$url_decision, "allow")
  expect_identical(r$group_token, "*")
})

test_that("the AdsBot family ignores * and reports no * line", {
  for (token in ct_ignore_star) {
    r <- ct_eval(ct_star_only, "https://x.com/page", token)
    expect_identical(r$url_decision, "allow", label = token)
    expect_identical(r$reason, "default_allow", label = token)
    expect_identical(r$matched_line, NA_integer_, label = token)
    expect_identical(r$matched_rule_type, "none", label = token)
    expect_identical(r$matched_rule_value, NA_character_, label = token)
    expect_identical(r$group_token, NA_character_, label = token)
  }
  # An Allow in `*` is not reported either.
  r <- ct_eval(
    ct_lines("User-agent: *", "Allow: /page"), "https://x.com/page",
    "AdsBot-Google"
  )
  expect_identical(r$reason, "default_allow")
  expect_identical(r$matched_line, NA_integer_)
})

test_that("an AdsBot crawler with its own group obeys only that group", {
  body <- ct_lines(
    "User-agent: *",
    "Disallow: /",
    "",
    "User-agent: AdsBot-Google",
    "Disallow: /a/"
  )
  urls <- c("https://x.com/a/x", "https://x.com/b")
  r <- ct_eval(body, urls, "AdsBot-Google")
  expect_identical(r$url_decision, c("disallow", "allow"))
  expect_identical(r$matched_line, c(5L, NA_integer_))
  expect_identical(r$reason, c("rule_disallow", "default_allow"))
  expect_identical(r$group_token, c("AdsBot-Google", "AdsBot-Google"))
  # The plain matcher answers the same with an own group.
  legacy <- allowed_by_robots_text(body, urls, "AdsBot-Google")$results
  expect_identical(legacy$allowed, c(FALSE, TRUE))
  expect_identical(legacy$matched_line, c(5L, NA_integer_))
})

test_that("the token matches whole and ASCII case-insensitively", {
  r <- ct_eval(ct_parent_and_star(), ct_gs_urls, "googlebot-IMAGE")
  expect_identical(r$url_decision, c("disallow", "allow"))
  expect_identical(r$group_token, c("Googlebot", "Googlebot"))
  r <- ct_eval(ct_star_only, "https://x.com/page", "ADSBOT-GOOGLE")
  expect_identical(r$url_decision, "allow")
  for (token in c("Googlebot-Imagex", "Googlebot-Imag")) {
    r <- ct_eval(ct_parent_and_star(), ct_gs_urls, token)
    expect_identical(r$url_decision, c("allow", "disallow"), label = token)
    expect_identical(r$group_token, c("*", "*"), label = token)
  }
  r <- ct_eval(ct_star_only, "https://x.com/page", "AdsBot-Google-Mobilex")
  expect_identical(r$url_decision, "disallow")
  # A token outside the RFC 9309 identifier rule never reaches the layer: the v1
  # facades refuse it as input (ROBO-mtmkpwuf).
  bad <- rawToChar(c(charToRaw("Googlebot-"), as.raw(0xff), charToRaw("Image")))
  for (token in c("Googlebot-Image/1.0", "Googlebot Image", bad)) {
    r <- ct_eval(ct_parent_and_star(), ct_gs_urls, token)
    expect_identical(r$reason, rep("input_invalid", 2L))
    expect_identical(r$group_token, rep(NA_character_, 2L))
  }
  # The layer's own lookup still matches no row on a byte outside ASCII,
  # and is not an error.
  profiles <- google_crawler_profiles_v1(bad, TRUE)
  expect_identical(profiles$parent_token, NA_character_)
  expect_false(profiles$ignore_global)
})

test_that("the legacy functions keep the single-token answer", {
  x <- allowed_by_robots_text(ct_parent_and_star(), ct_gs_urls,
                              "Googlebot-Image")
  expect_identical(x$results$allowed, c(TRUE, FALSE))
  expect_false("group_token" %in% names(x$results))
  x <- allowed_by_robots_text(ct_star_only, "https://x.com/page",
                              "AdsBot-Google")
  expect_false(x$results$allowed)
  expect_identical(x$results$matched_line, 2L)
})

test_that("only the google ruleset with the google backend is layered", {
  for (ruleset in c("rfc9309", "assumed_rfc9309", "bing", "yandex")) {
    r <- ct_eval(ct_parent_and_star(), ct_gs_urls, "Googlebot-Image",
                 ruleset = ruleset)
    expect_identical(r$url_decision, c("allow", "disallow"), label = ruleset)
    expect_identical(r$group_token, c("*", "*"), label = ruleset)
    r <- ct_eval(ct_star_only, "https://x.com/page", "AdsBot-Google",
                 ruleset = ruleset)
    expect_identical(r$url_decision, "disallow", label = ruleset)
    expect_identical(r$group_token, "*", label = ruleset)
  }
})

test_that("every group-reporting adapter names the group that decided", {
  # The bing and yandex adapters report the core's tier since ROBO-bqfdoimn
  # (U4): the `*` group decides here.
  r <- ct_eval(ct_star_only, "https://x.com/page", "Yandex",
               ruleset = "yandex", backend = "yandex")
  expect_identical(r$matcher_status, "evaluated")
  expect_identical(r$group_token, "*")
  r <- ct_eval(ct_star_only, "https://x.com/page", "bingbot",
               ruleset = "bing", backend = "bing")
  expect_identical(r$matcher_status, "evaluated")
  expect_identical(r$group_token, "*")
  r <- ct_eval(ct_star_only, c("", "https://x.com/page"), "Googlebot-Image",
               backend = "rfc9309")
  # The rfc9309 matcher reports its group too (ROBO-tcgppljp): the `*`
  # group decides; the input-invalid row has none.
  expect_identical(r$matcher_status, c("not_evaluated", "evaluated"))
  expect_identical(r$group_token, c(NA_character_, "*"))
})

test_that("the legacy adapter carries the crawler answer, not group_token", {
  engine <- robots_evaluate_text_v1(
    ct_parent_and_star(), ct_gs_urls,
    robots_product_token = "Googlebot-Image",
    robots_policy_ruleset = "google", matcher_backend = "google"
  )
  legacy <- as_legacy_robots_decisions_v1(engine)
  expect_identical(legacy$results$allowed, c(FALSE, TRUE))
  expect_false("group_token" %in% names(legacy$results))
  # allowed_by_robots_text() on the same inputs answers otherwise.
  expect_identical(
    allowed_by_robots_text(
      ct_parent_and_star(), ct_gs_urls, "Googlebot-Image"
    )$results$allowed,
    c(TRUE, FALSE)
  )
})

test_that("group_token follows error_message, before the URL columns", {
  # Schema 2026-11-21.1 put matcher_url and url_preprocessing_note between
  # group_token and matched_rule_value_raw, and 2026-11-21.2 the
  # disagreement flag and its clients after them (ROBO-bnvdmdjr);
  # 2026-11-28.3 the reader and the group selection columns right after
  # group_token (ROBO-bqfdoimn); 2026-12-04.1 the rfc9309 basis columns
  # after group_note (ROBO-tcgppljp).
  r <- ct_eval(ct_star_only, "https://x.com/page", "Googlebot-Image")
  k <- match("group_token", names(r))
  expect_identical(names(r)[k - 1L], "error_message")
  expect_identical(
    names(r)[k + 1:12],
    c(
      "reader", "group_selection", "group_selection_provenance",
      "group_selection_source", "group_note", "rfc9309_basis",
      "rfc9309_basis_points", "matcher_url", "url_preprocessing_note",
      "preprocessing_disagreement", "disagreement_clients",
      "matched_rule_value_raw"
    )
  )
  expect_identical(k + 12L, ncol(r))
})

test_that("the window applies before the layer", {
  head <- ct_lines("User-agent: *", "Disallow: /s/")
  filler <- strrep("#", 512000L - nchar(head) + 100L)
  body <- paste0(head, filler, "\n", ct_lines("User-agent: Googlebot",
                                              "Disallow: /g/"))
  r <- ct_eval(body, ct_gs_urls, "Googlebot-Image")
  expect_identical(r$url_decision, c("allow", "disallow"))
  expect_identical(r$group_token, c("*", "*"))
  expect_true(all(r$matcher_body_truncated))
})

test_that("a User-agent line ends at its first NUL before the layer", {
  body <- c(
    charToRaw("User-agent: Googlebot-Image"), as.raw(0L),
    charToRaw("x\nDisallow: /i/\n\nUser-agent: Googlebot\nDisallow: /g/\n")
  )
  r <- ct_eval(rawToChar(body[body != as.raw(0L)]), "https://x.com/i/a",
               "Googlebot-Image")
  # Without the NUL the value reads `Googlebot-Imagex`: the parent decides.
  expect_identical(r$group_token, "Googlebot")
  expect_identical(r$url_decision, "allow")
  urls <- c("https://x.com/i/a", "https://x.com/g/a")
  r <- evaluate_rows_v1(
    urls, rep("Googlebot-Image", 2L), rep("google", 2L), rep("google", 2L),
    rep("supplied", 2L), supplied_evidence_v1(body, "supplied"),
    rep(TRUE, 2L), rep(TRUE, 2L), NA_character_, NA_real_, NA_integer_, NA,
    NA_character_
  )
  expect_identical(r$group_token, rep("Googlebot-Image", 2L))
  expect_identical(r$url_decision, c("disallow", "allow"))
})

# Mixed crawler and plain rows sharing bodies, through the batch adapter
# and the row oracle.
ct_batch_rows <- function() {
  bodies <- lapply(
    list(
      ct_parent_and_star(), ct_star_only,
      ct_lines("User-agent: AdsBot-Google", "Disallow: /a/", "",
               "User-agent: *", "Disallow: /"),
      ct_lines("User-agent: Googlebot-Image", "Allow: /nothing", "",
               "User-agent: Googlebot", "Disallow: /"),
      ""
    ),
    charToRaw
  )
  tokens <- c(
    "Googlebot-Image", "googlebot-news", "Googlebot", "Storebot-Google",
    "AdsBot-Google", "mediapartners-google", "GoogleOther-Video", "FooBot"
  )
  urls <- c("https://x.com/g/a", "https://x.com/s/a", "https://x.com/a/b",
            "https://x.com/b")
  g <- expand.grid(
    body = seq_along(bodies), token = seq_along(tokens), url = seq_along(urls)
  )
  list(
    bodies = bodies[g$body], tokens = tokens[g$token], urls = urls[g$url],
    n_bodies = length(bodies)
  )
}

test_that("the batch adapter equals the row oracle on crawler rows", {
  g <- ct_batch_rows()
  for (layered in c(TRUE, FALSE)) {
    profiles <- google_crawler_profiles_v1(
      g$tokens, rep(layered, length(g$tokens))
    )
    batch <- match_google_batch_v1(g$bodies, g$urls, g$tokens,
                                   crawler_profiles = profiles)
    expect_identical(attr(batch, "n_parse_calls"), g$n_bodies)
    attr(batch, "n_parse_calls") <- NULL
    oracle <- row_matcher_frame_v1(
      match_google_v1, g$bodies, g$urls, g$tokens, profiles
    )
    expect_identical(batch, oracle, label = paste("layered", layered))
    if (layered) {
      expect_setequal(
        unique(batch$group_token),
        c("Googlebot", "*", NA, "Googlebot-Image", "AdsBot-Google")
      )
    } else {
      expect_false(anyNA(batch$group_token))
    }
  }
})

test_that("the evaluator's batch path equals its row path", {
  g <- ct_batch_rows()
  body <- rawToChar(g$bodies[[1L]])
  urls <- unique(g$urls)
  tokens <- unique(g$tokens)
  grid <- expand.grid(url = urls, token = tokens, stringsAsFactors = FALSE)
  rows <- robots_evaluate_text_v1(
    body, grid$url,
    robots_product_token = grid$token,
    robots_policy_ruleset = "google", matcher_backend = "google"
  )$results
  row_registry <- fake_matcher_registry(
    google = function(bodies, urls, product_tokens, crawler_profiles) {
      row_matcher_frame_v1(
        match_google_v1, bodies, urls, product_tokens, crawler_profiles
      )
    }
  )
  local_matcher_registry(row_registry)
  oracle <- robots_evaluate_text_v1(
    body, grid$url,
    robots_product_token = grid$token,
    robots_policy_ruleset = "google", matcher_backend = "google"
  )$results
  expect_identical(rows, oracle)
})

test_that("crawler profiles go by the callable's formals, not its name", {
  # A three-argument Google fake is called as before, and its rows carry
  # no group.
  three <- fake_matcher_registry(google = fake_row_adapter(match_google_v1))
  r <- evaluate_supplied_rows(
    ct_star_only, "https://x.com/page", "AdsBot-Google", "google", "google",
    three
  )
  expect_identical(r$url_decision, "disallow")
  expect_identical(r$group_token, NA_character_)

  # A Yandex entry whose callable names `crawler_profiles` receives them:
  # the dispatch reads the entry, so the backend's name decides nothing.
  calls <- new.env()
  recording <- function(bodies, urls, product_tokens, crawler_profiles) {
    calls$profiles <- crawler_profiles
    fake_decision_frame(urls)
  }
  r <- evaluate_supplied_rows(
    ct_star_only, "https://x.com/page", "Googlebot-Image", "google", "yandex",
    fake_matcher_registry(yandex = recording)
  )
  expect_identical(r$matcher_status, "evaluated")
  # Not the google backend, so the profile is empty, but it was passed.
  expect_identical(calls$profiles$parent_token, NA_character_)
  expect_false(calls$profiles$ignore_global)

  # The real Google adapter receives the resolved profile.
  calls <- new.env()
  spy <- function(bodies, urls, product_tokens, crawler_profiles) {
    calls$profiles <- crawler_profiles
    match_google_batch_v1(bodies, urls, product_tokens, crawler_profiles)
  }
  evaluate_supplied_rows(
    ct_star_only, rep("https://x.com/page", 2L),
    c("Googlebot-Image", "AdsBot-Google"), "google", "google",
    fake_matcher_registry(google = spy)
  )
  expect_identical(calls$profiles$parent_token, c("Googlebot", NA))
  expect_identical(calls$profiles$ignore_global, c(FALSE, TRUE))
})

test_that("a row with no parent token never reads a `User-agent: NA` group", {
  # No parent is NA in the profile; it must reach the matcher as no token,
  # never as the string "NA", on the batch path and on the row path.
  body <- ct_lines("User-agent: NA", "Disallow: /")
  tokens <- c("FooBot", "AdsBot-Google", "Storebot-Google")
  urls <- rep("https://x.com/a", 3L)
  want_group <- c("*", NA, "*")
  r <- ct_eval(body, urls, tokens)
  expect_identical(r$url_decision, rep("allow", 3L))
  expect_identical(r$group_token, want_group)
  row_registry <- fake_matcher_registry(
    google = function(bodies, urls, product_tokens, crawler_profiles) {
      row_matcher_frame_v1(
        match_google_v1, bodies, urls, product_tokens, crawler_profiles
      )
    }
  )
  local_matcher_registry(row_registry)
  r <- ct_eval(body, urls, tokens)
  expect_identical(r$url_decision, rep("allow", 3L))
  expect_identical(r$group_token, want_group)
})
