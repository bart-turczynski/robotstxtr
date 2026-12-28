# A `%` without two hex digits after it, in the rfc9309 reader (#126,
# design/rfc9309-matcher.md 4.5, `lone_percent`).

skip_on_cran()

lone_percent_ask <- function(rules, path, reader = "rfc9309") {
  suppressMessages(robots_evaluate_text_v1(
    paste0("User-agent: *\n", paste0(rules, "\n", collapse = "")),
    paste0("https://example.com", path), "FooBot", reader = reader,
    url_normalization = "none"
  ))$results
}

test_that("a lone `%` in a rule stays a plain `%`", {
  for (path in c("/e/%25", "/e/%25x", "/e/x")) {
    expect_identical(lone_percent_ask("Disallow: /e/%$", path)$url_decision,
                     "allow", info = path)
  }
  expect_identical(lone_percent_ask("Disallow: /e/%$", "/e/%")$url_decision,
                   "disallow")
  # The other reading stays listed.
  row <- lone_percent_ask("Disallow: /e/%$", "/e/%25")
  expect_identical(row$rfc9309_basis, "choice")
  expect_identical(row$rfc9309_basis_points, "lone_percent")
})

test_that("a lone `%` decides as in Google's, Bing's and Yandex's matcher", {
  rules <- c("/e/%$", "/e/%", "/e/%zz$", "/%", "/e/*%$", "/e/%2$")
  for (rule in paste("Disallow:", rules)) {
    for (path in c("/e/%", "/e/%25", "/e/%zz", "/e/%2F", "/e/%2", "/e/a")) {
      got <- vapply(c("rfc9309", "google", "bing", "yandex"), function(r) {
        lone_percent_ask(rule, path, r)$url_decision
      }, character(1L))
      expect_identical(unique(unname(got)), got[["rfc9309"]],
                       info = paste(rule, path))
    }
  }
})

test_that("only the lone `%` left `other_ascii`", {
  # A raw `|` and its escape are still one octet for the reader.
  row <- lone_percent_ask("Disallow: /a|b", "/a%7Cb")
  expect_identical(row$url_decision, "disallow")
  expect_identical(row$rfc9309_basis_points, "other_ascii")
  points <- engine_backend_capability_v1()$rfc9309$variant_points
  expect_identical(points$p[points$id == "lone_percent"], "as_written")
  expect_identical(points$p[points$id == "other_ascii"], "equal")
})
