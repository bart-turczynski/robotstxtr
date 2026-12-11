# Google's crawler-token layer: 7 child tokens (own -> parent -> *, never
# merged) and 4 special-case tokens (AdsBot/Mediapartners/APIs: exact_only,
# ignore *), ASCII case-insensitive whole-token matching, and legacy facade
# contrast (single-token without inheritance).

ct_children <- c(
  "Googlebot-Image", "Googlebot-Video", "Googlebot-News",
  "Google-InspectionTool", "Google-CloudVertexBot",
  "GoogleOther-Image", "GoogleOther-Video"
)
ct_parents <- c(rep("Googlebot", 5L), rep("GoogleOther", 2L))
ct_special <- c(
  "AdsBot-Google", "AdsBot-Google-Mobile",
  "Mediapartners-Google", "APIs-Google"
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

test_that("special-case AdsBot/Mediapartners/APIs tokens ignore *", {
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
