# ROBO-cebntmjs: every typo form Google's parser accepts (src/robots.cc,
# KeyIsUserAgent, KeyIsDisallow and KeyIsSitemap under kAllowFrequentTypos)
# gets its access outcome pinned on the Google backend, and the Bing and
# Yandex answers beside it. `Site-map` gets its validator pin. Each prefix
# form (`Disallowed`, ...) is matched the same way as its typo. Fixtures are
# synthetic.

cbt_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")
cbt_url <- "https://example.com/t/x"

# "decision reason line" for one backend and crawler token on cbt_url, as
# dg_outcome() in test-engine-disagreements-glssaxva.R reads them.
cbt_decision <- function(body, backend, token) {
  r <- robots_evaluate_text_v1(body, cbt_url, token, "google", backend)$results
  paste(r$url_decision, r$reason, r$matched_line)
}

# Bing and Yandex compare the whole field name (design/engine-disagreements.md
# class 13), so each Disallow typo or prefix is an unknown field there and its
# rule applies to no crawler. These Bing answers flip when the re-vendor
# brings BING-rmlmuqxr. Yandex's tester was observed ignoring these forms
# (robotstxtyandex's field-name differentials, pinned there by YDX-urtluhij),
# so the Yandex answers are not expected to change.
cbt_disallow_typos <- c("Disalow", "Dissallow", "Dissalow", "Diasllow",
                        "Disallaw")
cbt_disallow_prefixes <- c("Disallowed", "Disalowed", "Disallawx")

test_that("each Disallow typo and prefix blocks on Google only", {
  for (key in c(cbt_disallow_typos, cbt_disallow_prefixes)) {
    body <- cbt_lines("User-agent: *", paste0(key, ": /t"))
    expect_identical(cbt_decision(body, "google", "FooBot"),
                     "disallow rule_disallow 2", info = key)
    expect_identical(cbt_decision(body, "bing", "bingbot"),
                     "allow default_allow NA", info = key)
    expect_identical(cbt_decision(body, "yandex", "Yandex"),
                     "allow default_allow NA", info = key)
  }
})

test_that("the same body with a key outside the register allows on Google", {
  # The control for every block above: the same body with the key swapped for
  # `Disallo` or `Dissalo`, which no typo or prefix in the register matches,
  # allows, so the disallow above comes from the typo's key.
  for (key in c("Disallo", "Dissalo")) {
    body <- cbt_lines("User-agent: *", paste0(key, ": /t"))
    expect_identical(cbt_decision(body, "google", "FooBot"),
                     "allow default_allow NA", info = key)
  }
})

# Bing and Yandex answer only for their own crawler tokens; FooBot is not a
# profile on either, so each refuses it with an error reason rather than a
# decision. With their own token the typo line starts no group, so its rule
# applies to no crawler there.
test_that("each User-agent typo selects FooBot's group on Google only", {
  for (key in c("Useragent", "User agent")) {
    body <- cbt_lines(paste0(key, ": FooBot"), "Disallow: /t")
    expect_identical(cbt_decision(body, "google", "FooBot"),
                     "disallow rule_disallow 2", info = key)
    expect_identical(cbt_decision(body, "google", "Otherbot"),
                     "allow default_allow NA", info = key)
    expect_identical(cbt_decision(body, "bing", "FooBot"),
                     "NA unsupported_profile NA", info = key)
    expect_identical(cbt_decision(body, "yandex", "FooBot"),
                     "NA unsupported_product_token NA", info = key)
    expect_identical(cbt_decision(body, "bing", "bingbot"),
                     "allow default_allow NA", info = key)
    expect_identical(cbt_decision(body, "yandex", "Yandex"),
                     "allow default_allow NA", info = key)
  }
})

test_that("Site-map is an accepted typo of Sitemap, with a warning", {
  x <- robots_validate_text(cbt_lines("Site-map: https://example.com/s.xml"))
  typo <- x$diagnostics[x$diagnostics$code == "accepted_directive_typo", ,
                        drop = FALSE]
  expect_identical(nrow(typo), 1L)
  expect_identical(typo$line, 1L)
  expect_identical(typo$severity, "warning")
  expect_false("unknown_directive" %in% x$diagnostics$code)
  expect_identical(x$documents$validation_status, "warning")
})
