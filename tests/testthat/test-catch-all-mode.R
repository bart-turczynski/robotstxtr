# `catch_all = TRUE` on the v1 facades (#50): what may a crawler do that no
# group of the file names?

ca_readers <- setdiff(engine_readers_ids_v1(), "chatgpt")
ca_url <- c("https://example.com/", "https://example.com/private/x")

# The rows of each reader that takes the mode, for one body.
ca_ask <- function(body, reader, url = ca_url) {
  robots_evaluate_text_v1(body, url, reader = reader, catch_all = TRUE)$results
}

test_that("the `*` groups decide on every backend, whatever groups there are", {
  star <- "User-agent: *\nDisallow: /private\n"
  named <- c(
    "Sitemapr-Catch-All", "sitemapr-catch-all", "Googlebot", "bingbot",
    "adidxbot", "Yandex", "YandexBot", "YandexAdditionalBot",
    "Claude-User", "Google-Extended", "aaaaa", "AAAAA", "", "NA", "a", "-"
  )
  groups <- paste0("User-agent: ", named, "\nDisallow: /\n", collapse = "\n")
  for (reader in ca_readers) {
    alone <- ca_ask(star, reader)
    expect_identical(alone$url_decision, c("allow", "disallow"), info = reader)
    expect_identical(alone$group_token, c("*", "*"), info = reader)
    expect_identical(alone$robots_product_token, rep(NA_character_, 2L))
    expect_identical(alone$group_selection, rep("wildcard_only", 2L))
    for (body in c(paste0(groups, "\n", star), paste0(star, "\n", groups))) {
      beside <- ca_ask(body, reader)
      expect_identical(beside$url_decision, alone$url_decision, info = reader)
      expect_identical(beside$group_token, alone$group_token, info = reader)
    }
  }
})

test_that("a line that rfc9309 reads as no group stays in the `*` group", {
  body <- paste0(
    "User-agent: *\nDisallow: /private\n\n",
    "User-agent: MJ12bot\nDisallow: /"
  )
  for (reader in ca_readers) {
    rows <- ca_ask(body, reader, "https://example.com/")
    joins <- reader == "rfc9309"
    expect_identical(
      rows$url_decision, if (joins) "disallow" else "allow", info = reader
    )
    expect_identical(
      grepl("ua_value", rows$rfc9309_basis_points, fixed = TRUE), joins,
      info = reader
    )
  }
})

test_that("without a `*` group no group applies, on every backend", {
  named <- "User-agent: Sitemapr-Catch-All\nUser-agent: aaaaa\nDisallow: /\n"
  for (reader in ca_readers) {
    for (body in c(named, "", "Disallow: /\n# aaaaa\n")) {
      # A rule before any group is Yandex's and RFC 9309's to read, not ours.
      if (startsWith(body, "Dis") && reader %in% c("yandex", "rfc9309")) next
      rows <- ca_ask(body, reader)
      expect_identical(rows$url_decision, c("allow", "allow"), info = reader)
      expect_identical(rows$reason, rep("default_allow", 2L), info = reader)
      expect_identical(rows$matched_line, c(NA_integer_, NA_integer_))
    }
  }
})

test_that("the answer is an unnamed crawler's, on every ruleset and backend", {
  body <- paste0(
    "User-agent: Googlebot\nAllow: /\n\nUser-agent: *\nDisallow: /private\n",
    "Allow: /private/x/open\n\nuser-agent: *\ndisallow: /tmp*.html$\n"
  )
  urls <- paste0("https://example.com", c(
    "/", "/private/x", "/private/x/open", "/tmp/a.html", "/tmp/a.html?q"
  ))
  pairs <- expand.grid(
    ruleset = engine_rulesets_v1(), backend = engine_matchers_v1(),
    stringsAsFactors = FALSE
  )
  for (i in seq_len(nrow(pairs))) {
    ask <- function(...) {
      robots_evaluate_text_v1(
        body, urls, robots_policy_ruleset = pairs$ruleset[[i]],
        matcher_backend = pairs$backend[[i]], ...
      )$results
    }
    got <- ask(catch_all = TRUE)
    named <- ask(robots_product_token = "NoSuchCrawler")
    differs <- c("robots_product_token", "group_selection")
    same <- setdiff(names(got), differs)
    expect_identical(got[same], named[same], info = paste(pairs[i, ]))
    expect_identical(got$group_selection, rep("wildcard_only", 5L))
  }
})

test_that("a crawler that reads no `*` group is refused, not answered", {
  conflict <- "robotstxtr_catch_all_conflict"
  for (reader in engine_readers_ids_v1()) {
    expect_error(
      robots_evaluate_text_v1(
        "", ca_url, "adidxbot", reader = reader, catch_all = TRUE
      ),
      "leave `robots_product_token` out", class = conflict
    )
  }
  local_no_fetch()
  expect_error(
    robots_evaluate_text_v1("", ca_url, reader = "chatgpt", catch_all = TRUE),
    "Reader \"chatgpt\" has no catch-all mode", class = conflict
  )
  expect_error(
    robots_evaluate_url_v1(ca_url, reader = "chatgpt", catch_all = TRUE),
    "Reader \"chatgpt\" has no catch-all mode", class = conflict
  )
  expect_error(
    robots_evaluate_url_v1(
      ca_url, "Googlebot", reader = "google", catch_all = TRUE
    ),
    class = conflict
  )
  for (bad in list(NA, "yes", 1, NULL, c(TRUE, TRUE))) {
    expect_error(
      robots_evaluate_text_v1("", ca_url, reader = "google", catch_all = bad),
      "must be one TRUE or FALSE", class = "robotstxtr_invalid_catch_all"
    )
  }
  # A wrapper may pass NULL for "left out".
  expect_identical(
    robots_evaluate_text_v1("", ca_url, NULL, reader = "google",
                            catch_all = TRUE)$results,
    ca_ask("", "google")
  )
  # Without the mode a token is still required.
  expect_error(robots_evaluate_text_v1("", ca_url, reader = "google"))
  readers <- robots_engine_contract_v1()$readers$readers
  expect_identical(readers$reader[!readers$catch_all], "chatgpt")
})

test_that("a fetched file answers as the same text supplied", {
  body <- paste0(
    "User-agent: Sitemapr-Catch-All\nDisallow: /\n\n",
    "User-agent: *\nDisallow: /private\n"
  )
  local_fake_ssrfr(function(req) fake_response(200L, body = body))
  # Bing's reader decides nothing here, for a named crawler either.
  for (reader in setdiff(ca_readers, "bing")) {
    got <- robots_evaluate_url_v1(
      c(ca_url, "not a url"), reader = reader, catch_all = TRUE
    )
    expect_identical(
      got$results$url_decision, c("allow", "disallow", NA), info = reader
    )
    expect_identical(
      got$results$group_selection, c("wildcard_only", "wildcard_only", NA)
    )
    expect_identical(got$results$error_class[[3L]], "robots_invalid_url")
  }
  got <- robots_evaluate_url_v1(ca_url, reader = "google", catch_all = TRUE)
  expect_identical(
    as_legacy_robots_decisions_v1(got)$results$allowed, c(TRUE, FALSE)
  )
})

test_that("the word a body is matched with stands nowhere in it", {
  word <- function(text) unnamed_token_v1(charToRaw(text))
  expect_identical(word(""), "aaaaa")
  expect_identical(word("User-agent: b"), "aaaaa")
  # In any case, and across the bytes a reading may drop.
  expect_identical(word("AAAAA"), "aaaab")
  expect_identical(word("aa-a\u00e9a\naaab [\\]^_`{"), "aaaac")
  expect_identical(unnamed_token_v1(as.raw(c(0x61, 0, 0x61, 0x61, 0x61,
                                             0x61))), "aaaab")
  # A file that holds the first thousand words gets the next one.
  digits <- outer(0:999, 26^(4:0), function(n, unit) n %/% unit %% 26)
  words <- apply(digits + 1, 1, function(d) paste(letters[d], collapse = ""))
  taken <- charToRaw(paste(words, collapse = ""))
  free <- unnamed_token_v1(taken)
  expect_match(free, "^[a-z]{5}$")
  expect_length(grepRaw(free, taken, fixed = TRUE), 0L)
  expect_gt(free, words[[1000L]])
})
