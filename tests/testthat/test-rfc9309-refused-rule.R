# A rule the rfc9309 reader can't read ends the list of User-agent lines (#136,
# design/rfc9309-matcher.md 4.3, `refused_rule`).

refused_ask <- function(lines, path = "/", token = "Googlebot",
                        reader = "rfc9309") {
  body <- unlist(lapply(lines, function(l) {
    c(if (is.raw(l)) l else charToRaw(l), as.raw(0x0A))
  }))
  suppressMessages(robots_evaluate_text_v1(
    body, paste0("https://example.com", path), token, reader = reader
  ))$results
}

refused_rules <- list(
  "Disallow: /my folder/", "Disallow: foo",
  "Disallow: https://example.com/private/", "Allow: private/",
  c(charToRaw("Disallow: /caf"), as.raw(0xE9)),
  c(charToRaw("Disallow: /a"), as.raw(0x00), charToRaw("b"))
)

test_that("a rule that can't be read parts two crawlers' groups", {
  for (rule in refused_rules) {
    lines <- list("User-agent: Googlebot", rule, "", "User-agent: BadBot",
                  "Disallow: /")
    label <- if (is.raw(rule)) paste(rule, collapse = " ") else rule
    got <- refused_ask(lines)
    expect_identical(got$url_decision, "allow", info = label)
    # The RFC doesn't settle it, so the other reading is named.
    expect_identical(got$rfc9309_basis, "choice", info = label)
    expect_match(got$rfc9309_basis_points, "refused_rule", info = label)
    expect_identical(refused_ask(lines, token = "BadBot")$url_decision,
                     "disallow", info = label)
  }
})

test_that("the reader parts groups there as the engines' matchers do", {
  for (rule in refused_rules[1:4]) {
    lines <- list("User-agent: Googlebot", rule, "User-agent: BadBot",
                  "Disallow: /")
    got <- vapply(c("rfc9309", "google", "bing", "yandex"), function(r) {
      refused_ask(lines, "/x", reader = r)$url_decision
    }, character(1L))
    expect_identical(unique(unname(got)), "allow", info = rule)
  }
})

test_that("only a line with a rule's key ends the list of agents", {
  for (line in c("Sitemap: https://example.com/s.xml", "Noindex: /a b",
                 "Disallow /a b", "Dissalow: /a b", "# Disallow: /a b")) {
    got <- refused_ask(list("User-agent: Googlebot", line,
                            "User-agent: BadBot", "Disallow: /"))
    expect_identical(got$url_decision, "disallow", info = line)
  }
  # One edit away from a rule's key, `misspelling` can read it as one.
  got <- refused_ask(list("User-agent: Googlebot", "Disalow: /a b",
                          "User-agent: BadBot", "Disallow: /"))
  expect_identical(got$url_decision, "disallow")
  expect_identical(got$rfc9309_basis, "choice")
})

test_that("a refused rule beside one that is read changes no group", {
  got <- refused_ask(list("User-agent: Googlebot", "Disallow: /my folder/",
                          "Disallow: /b", "User-agent: BadBot", "Disallow: /"),
                     "/b")
  expect_identical(got$url_decision, "disallow")
  expect_identical(got$matched_line, 3L)
  expect_false(grepl("refused_rule", got$rfc9309_basis_points,
                     fixed = TRUE))
})
