# The path the rfc9309 matcher takes from a URL without a scheme (#141, ADR 0002
# section 4: `//h` holds an authority, and `?` or `#` ends the path).

test_that("the rfc9309 matcher finds the path of a URL without a scheme", {
  path_of <- function(url) rawToChar(rfc9309_request_target_v1(url))
  cases <- c(
    "/go" = "/go",
    "/go?u=https://b.test/private" = "/go?u=https://b.test/private",
    "a.test/go?u=https://b.test/private" = "/go?u=https://b.test/private",
    "/go/https://b.test/private" = "/go/https://b.test/private",
    "//a.test/private" = "/private", "//a.test" = "/",
    "a.test?next=/private" = "/?next=/private", "a.test#/private" = "/",
    "a.test" = "/", "a.test/b/c#d" = "/b/c", "?a=/b" = "/?a=/b",
    # With a scheme nothing moved.
    "https://a.test" = "/", "https://a.test?x=/y" = "/?x=/y",
    "https://a.test/b?c#/d" = "/b?c", "https://u:p@a.test:8/b//c" = "/b//c"
  )
  for (url in names(cases)) {
    expect_identical(path_of(url), cases[[url]], info = url)
  }
  expect_identical(path_of(""), "/")
})

test_that("rfc9309 and Google agree on URLs without a scheme", {
  urls <- c("/go", "/go?u=https://b.test/private",
            "a.test/go?u=https://b.test/private", "/go/https://b.test/private",
            "//a.test/private", "a.test?next=/private")
  for (mode in c("none", "rfc3986", "whatwg")) {
    ask <- function(reader) {
      suppressMessages(robots_evaluate_text_v1(
        "User-agent: *\nDisallow: /private\n", urls, "FooBot", reader = reader,
        url_normalization = mode
      ))$results$url_decision
    }
    expect_identical(ask("rfc9309"), rep(c("allow", "disallow", "allow"),
                                         c(4L, 1L, 1L)), info = mode)
    expect_identical(ask("google"), ask("rfc9309"), info = mode)
  }
})
