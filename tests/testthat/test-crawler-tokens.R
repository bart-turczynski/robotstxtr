# Google's crawler-token layer: 7 child tokens (own -> parent -> *, never
# merged) and 3 special-case tokens (AdsBot/Mediapartners: exact_only,
# ignore *), ASCII case-insensitive whole-token matching, and legacy facade
# contrast (single-token without inheritance).

ct_children <- c(
  "Googlebot-Image", "Googlebot-Video", "Googlebot-News",
  "Google-InspectionTool", "Google-CloudVertexBot",
  "GoogleOther-Image", "GoogleOther-Video"
)
ct_parents <- c(rep("Googlebot", 5L), rep("GoogleOther", 2L))
ct_special <- c(
  "AdsBot-Google", "AdsBot-Google-Mobile", "Mediapartners-Google"
)

test_that("child tokens inherit own -> parent -> * without merging groups", {
  # Parent blocks /p, * blocks /s; no own group -> child follows parent only.
  parent_body <- paste0(
    "User-agent: Googlebot\nDisallow: /p\n\n",
    "User-agent: GoogleOther\nDisallow: /p\n\n",
    "User-agent: *\nDisallow: /s\n"
  )
  for (i in seq_along(ct_children)) {
    ch <- ct_children[[i]]
    r <- robots_evaluate_text_v1(
      parent_body,
      c("https://example.com/p", "https://example.com/s"),
      ch, "google", "google"
    )$results
    expect_identical(r$url_decision, c("disallow", "allow"), info = ch)
    expect_identical(r$group_token, rep(ct_parents[[i]], 2L), info = ch)
  }

  # Own group wins over parent and does NOT merge parent rules.
  own_body <- paste0(
    "User-agent: Googlebot-Image\nDisallow: /img\n\n",
    "User-agent: Googlebot\nDisallow: /p\n"
  )
  r_own <- robots_evaluate_text_v1(
    own_body,
    c("https://example.com/img", "https://example.com/p"),
    "Googlebot-Image", "google", "google"
  )$results
  expect_identical(r_own$url_decision, c("disallow", "allow"))
  expect_identical(r_own$group_token, rep("Googlebot-Image", 2L))

  # No own or parent group -> falls back to *.
  star_body <- "User-agent: *\nDisallow: /s\n"
  r_star <- robots_evaluate_text_v1(
    star_body, "https://example.com/s", "Googlebot-Image", "google", "google"
  )$results
  expect_identical(r_star$url_decision, "disallow")
  expect_identical(r_star$group_token, "*")
})

test_that("special-case AdsBot and Mediapartners tokens ignore *", {
  star_body <- "User-agent: *\nDisallow: /\n"
  for (tok in ct_special) {
    r <- robots_evaluate_text_v1(
      star_body, "https://example.com/any", tok, "google", "google"
    )$results
    expect_identical(r$url_decision, "allow", info = tok)
    expect_identical(r$reason, "default_allow", info = tok)
    expect_identical(r$matched_line, NA_integer_, info = tok)
  }

  # Own group still binds them (ASCII case-insensitively).
  own <- "User-agent: adsbot-google\nDisallow: /ad\n\nUser-agent: *\nAllow: /\n"
  r_ad <- robots_evaluate_text_v1(
    own, "https://example.com/ad", "AdsBot-Google", "google", "google"
  )$results
  expect_identical(r_ad$url_decision, "disallow")
})

test_that("crawler-token layer applies only to google/google, not legacy", {
  body <- "User-agent: Googlebot\nDisallow: /p\n\nUser-agent: *\nAllow: /\n"
  # Legacy allowed_by_robots_text() reads the single token literally.
  leg <- allowed_by_robots_text(
    body, "https://example.com/p", "Googlebot-Image"
  )
  expect_true(leg$results$allowed)

  # Non-google ruleset or non-google backend does not apply Google's layer.
  rfc <- robots_evaluate_text_v1(
    body, "https://example.com/p", "Googlebot-Image", "rfc9309", "rfc9309"
  )$results
  expect_identical(rfc$url_decision, "allow")

  # Unrelated token starting with Googlebot- does not inherit Googlebot.
  other <- robots_evaluate_text_v1(
    body, "https://example.com/p", "Googlebot-Custom", "google", "google"
  )$results
  expect_identical(other$url_decision, "allow")
})

# --- Crawlers that do not follow robots.txt as read (#144) --------------------

plain_rows <- function(body, tokens, ruleset = "google") {
  robots_evaluate_text_v1(
    body, rep("https://a.test/hook", length(tokens)), tokens, ruleset, "google"
  )$results
}

test_that("a crawler listed as ignoring robots.txt obeys no group", {
  ignoring <- crawler_token_ignoring()
  expect_true(all(c("APIs-Google", "Google-Safety", "Slackbot", "GoogleDocs",
                    "pageburst", "Google-Site-Verification") %in% ignoring))
  # What inst/extdata/crawler-tokens.csv notes of a crawler agrees.
  listed <- crawler_token_list()
  noted <- listed$token[
    grepl("(ignores?|does not honor) robots.txt", listed$note)
  ]
  expect_length(setdiff(noted, ignoring), 0L)
  # None is published as a crawler that obeys its own group.
  contract <- robots_engine_contract_v1()
  expect_length(intersect(
    ascii_lower(ignoring),
    ascii_lower(contract$matcher_capability$google$crawler_tokens$crawler_token)
  ), 0L)
  groups <- contract$readers$group_selection
  expect_length(intersect(ascii_lower(ignoring),
                          ascii_lower(groups$robots_product_token)), 0L)

  body <- paste0(paste0("User-agent: ", ignoring, "\n", collapse = ""),
                 "Disallow: /\n")
  for (ruleset in c("google", "rfc9309")) {
    rows <- plain_rows(body, ignoring, ruleset)
    # What Google's matcher reads for the token, not the crawler's behavior.
    expect_setequal(rows$url_decision, "disallow")
    expect_setequal(rows$group_selection_provenance, "application_choice")
    said <- crawler_token_statements()
    operator <- said$operator[match(ignoring, said$token)]
    pattern <- paste0("^", operator, " says (the retired )?", ignoring, " ")
    expect_true(all(mapply(grepl, pattern, rows$group_note)), info = ruleset)
    expect_true(all(grepl("not what the crawler does", rows$group_note,
                          fixed = TRUE)),
                info = ruleset)
  }
})

test_that("APIs-Google's row is the matcher's reading of `*` too", {
  star <- "User-agent: *\nDisallow: /\n"
  rows <- plain_rows(star, c("APIs-Google", "apis-google", "Google-Agent"))
  expect_setequal(rows$group_selection, "exact_else_wildcard")
  expect_setequal(rows$url_decision, "disallow")
  expect_identical(rows$group_note[[1L]], rows$group_note[[2L]])
  expect_identical(rows$group_note[[1L]], paste(
    "Google says APIs-Google ignores robots.txt: this row is how Google's",
    "matcher reads the file for the token, not what the crawler does"
  ))
  expect_match(rows$group_note[[3L]],
               "Google says Google-Agent generally ignores robots.txt",
               fixed = TRUE)
  # An agent reader already calls such a row its own choice.
  row <- robots_evaluate_text_v1(star, "https://a.test/hook", "APIs-Google",
                                 reader = "chatgpt")$results
  expect_identical(row$group_selection_provenance, "application_choice")
})

test_that("a crawler that may not follow the file keeps its row, with a note", {
  body <- "User-agent: Googlebot\nDisallow: /\n"
  tokens <- c("ChatGPT-User", "Amzn-User", "Storebot-Google", "Applebot",
              "Googlebot", "GPTBot")
  rows <- plain_rows(body, tokens)
  expect_identical(rows$url_decision,
                   c("allow", "allow", "allow", "allow", "disallow", "allow"))
  # Apple says another group binds Applebot than the one read here.
  expect_identical(rows$group_selection_provenance,
                   ifelse(tokens == "Applebot", "application_choice",
                          "documented"))
  expect_identical(is.na(rows$group_note), tokens %in% c("Googlebot", "GPTBot"))
  expect_match(rows$group_note[[1L]], "may not apply to ChatGPT-User",
               fixed = TRUE)
  expect_match(rows$group_note[[2L]], "may not follow all", fixed = TRUE)
  expect_match(rows$group_note[[3L]], "Merchant Center", fixed = TRUE)
  expect_match(rows$group_note[[4L]], "follows the Googlebot group",
               fixed = TRUE)
})

test_that("a retired crawler of Google's has its statement too", {
  rows <- plain_rows("User-agent: *\nDisallow: /\n", c(
    "AdsBot-Google-Mobile-Apps", "googleweblight", "DuplexWeb-Google"
  ))
  expect_setequal(rows$url_decision, "disallow")
  expect_identical(rows$group_selection_provenance, c(
    "application_choice", "application_choice", "documented"
  ))
  expect_match(rows$group_note[[1L]], "obeyed the AdsBot-Google rules and",
               fixed = TRUE)
  expect_match(rows$group_note[[2L]], "ignored robots.txt: this row is how",
               fixed = TRUE)
  expect_match(rows$group_note[[3L]], "may ignore the `*` group",
               fixed = TRUE)
})

test_that("every operator's statement is of one crawler, listed or Google's", {
  said <- crawler_token_statements()
  expect_false(anyDuplicated(ascii_lower(said$token)) > 0L)
  expect_true(all(product_token_valid_v1(said$token, "google")))
  listed <- crawler_token_list()
  at <- match(said$token, listed$token)
  expect_setequal(said$operator[is.na(at)], "Google")
  expect_identical(said$operator[!is.na(at)], listed$operator[at[!is.na(at)]])
  # Joined with "; " into one `group_note`, each must split back out.
  expect_false(any(grepl(";", said$says, fixed = TRUE)))
  expect_false(any(grepl("  |\\.$", said$says)))
})
