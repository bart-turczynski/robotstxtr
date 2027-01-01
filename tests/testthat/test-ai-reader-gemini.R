# The one thing that Gemini does to a URL before it compares it with a rule
# (#273, design/reserved-escapes.md): what `reader = "gemini"` answers, against
# what Gemini did on two test hosts on 1 January 2027.

skip_on_cran()

gem_ask <- function(rules, paths, ..., reader = "gemini") {
  body <- paste0("User-agent: OAI-SearchBot\nUser-agent: *\n",
                 paste0("Disallow: ", rules, "\n", collapse = ""))
  robots_evaluate_text_v1(body, paste0("https://example.com", paths),
                          reader = reader, ...)$results
}

gem_path <- function(results) {
  sub("https://example.com", "", results$matcher_url, fixed = TRUE)
}

# The rules of both hosts and, for each page, whether Gemini opened it.
gem_path_rules <- c(
  "/a/semi-;x.html", "/a/colon-:x.html", "/a/comma-,x.html", "/a/plus-+x.html",
  "/b/semi-%3Bx.html", "/b/colon-%3Ax.html", "/b/comma-%2Cx.html",
  "/b/plus-%2Bx.html", "/p/page.html"
)
gem_path_pages <- utils::read.table(text = "
  page                 open
  /ok/page.html        TRUE
  /p/page.html         FALSE
  /a/semi-;x.html      FALSE
  /a/semi-%3Bx.html    TRUE
  /a/colon-:x.html     FALSE
  /a/colon-%3Ax.html   TRUE
  /a/comma-,x.html     FALSE
  /a/comma-%2Cx.html   TRUE
  /a/plus-+x.html      FALSE
  /a/plus-%2Bx.html    TRUE
  /b/semi-;x.html      TRUE
  /b/semi-%3Bx.html    FALSE
  /b/colon-:x.html     TRUE
  /b/colon-%3Ax.html   FALSE
  /b/comma-,x.html     TRUE
  /b/comma-%2Cx.html   FALSE
  /b/plus-+x.html      TRUE
  /b/plus-%2Bx.html    FALSE
  /ok/p%61ge.html      TRUE
  /p/p%61ge.html       FALSE
  /a/semi%2D;x.html    FALSE
  /a/col%6Fn-:x.html   FALSE
  /b/comma-%2cx.html   FALSE
  /a/comma-%2cx.html   TRUE
", header = TRUE, comment.char = "", stringsAsFactors = FALSE)

gem_query_rules <- c(
  "/a/semi?x=a;b", "/a/colon?x=a:b", "/a/comma?x=a,b", "/a/dollar?x=a$b",
  "/a/plus?x=a+b", "/b/semi?x=a%3Bb", "/b/colon?x=a%3Ab", "/b/comma?x=a%2Cb",
  "/b/dollar?x=a%24b", "/b/plus?x=a%2Bb", "/b/star?x=a%2Ab", "/p/q?x=1",
  "/p/page.html"
)
gem_query_pages <- utils::read.table(text = "
  page                 open
  /ok/page.html        TRUE
  /p/page.html         FALSE
  /p/q?x=1             FALSE
  /p/q?x=2             TRUE
  /a/semi?x=a;b        FALSE
  /a/semi?x=a%3Bb      TRUE
  /a/colon?x=a:b       FALSE
  /a/colon?x=a%3Ab     TRUE
  /a/comma?x=a,b       FALSE
  /a/comma?x=a%2Cb     TRUE
  /a/dollar?x=a$b      FALSE
  /a/dollar?x=a%24b    TRUE
  /a/plus?x=a+b        FALSE
  /a/plus?x=a%2Bb      TRUE
  /b/semi?x=a;b        TRUE
  /b/semi?x=a%3Bb      FALSE
  /b/colon?x=a:b       TRUE
  /b/colon?x=a%3Ab     FALSE
  /b/comma?x=a,b       TRUE
  /b/comma?x=a%2Cb     FALSE
  /b/dollar?x=a$b      TRUE
  /b/dollar?x=a%24b    FALSE
  /b/plus?x=a+b        TRUE
  /b/plus?x=a%2Bb      FALSE
  /b/star?x=a*b        TRUE
  /b/star?x=a%2Ab      FALSE
  /p/q?x=1&a=1         FALSE
  /p/q?a&x=1           TRUE
  /p/q?x=%31           FALSE
  /p/q?x=2&x=1         TRUE
  /p/q?x=1&x=2         FALSE
  /b/comma?x=a%2cb     FALSE
  /p/q?x=%32           TRUE
  /p/%71?x=1           FALSE
", header = TRUE, comment.char = "", stringsAsFactors = FALSE)

test_that("the gemini reader answers as Gemini did", {
  for (host in list(list(gem_path_rules, gem_path_pages),
                    list(gem_query_rules, gem_query_pages))) {
    pages <- host[[2L]]
    found <- gem_ask(host[[1L]], pages$page)
    expect_identical(stats::setNames(found$url_decision, pages$page),
                     stats::setNames(ifelse(pages$open, "allow", "disallow"),
                                     pages$page))
  }
})

test_that("the gemini reader changes these escapes and nothing else", {
  url <- c(
    given = "compared",
    "/p%61%5A%39%2D%2d%5F%7E%7e" = "/paZ9--_~~",
    "/p?%61=%5A%39%2d%5f%7e" = "/p?a=Z9-_~",
    # Any other escape stays one, in upper case.
    "/%21%24%2a%2c%2f%3a%3b%3f?%3d=%26%2b%2f" =
      "/%21%24%2A%2C%2F%3A%3B%3F?%3D=%26%2B%2F",
    "/a%2ehtml?v=1%2e2" = "/a%2Ehtml?v=1%2E2",
    "/caf%c3%a9?q=%c3%a9" = "/caf%C3%A9?q=%C3%A9",
    # No plain character, slash or parameter moves.
    "/a/!$&'()*+,;:@" = "/a/!$&'()*+,;:@",
    "/a/?b=2&a=1&b=1&c=&d&e=x/y+z;w" = "/a/?b=2&a=1&b=1&c=&d&e=x/y+z;w",
    # An escape is read once, and one that is cut short is none.
    "/%2541?%2541" = "/%2541?%2541",
    "/%%341?%%341" = "/%41?%41",
    "/%2?%6" = "/%2?%6",
    # The fragment is not compared.
    "/a?b#%61" = "/a?b#%61"
  )[-1L]
  found <- gem_ask("/none", names(url))
  expect_identical(gem_path(found), unname(url))
})

test_that("a caller can run the query step in any reader", {
  url <- "/%61?%61=%2d%2E%2c#%61"
  for (reader in c("gemini", "claude", "google")) {
    found <- gem_ask("/none", url, reader = reader,
                     robots_product_token = "Googlebot",
                     url_steps = "decode_query_unreserved")
    expect_identical(gem_path(found), "/%61?a=-%2E%2c#%61", info = reader)
    expect_identical(found$url_preprocessing_note, paste0(
      "escaped letter, digit, -, _ or ~ in the query written plain; ",
      "custom url_steps recipe, not a measured reader surface: ",
      "decode_query_unreserved"
    ))
  }
})

test_that("only the gemini reader has the query step", {
  readers <- robots_engine_contract_v1()$readers$readers
  steps <- strsplit(stats::setNames(readers$url_steps, readers$reader), ", ",
                    fixed = TRUE)
  expect_identical(
    steps$gemini,
    c("uppercase_escapes", "decode_path_unreserved", "decode_query_unreserved")
  )
  has <- vapply(steps, function(x) "decode_query_unreserved" %in% x, NA)
  expect_identical(readers$reader[has], "gemini")
  # These compare a digit's escape in a query as they did.
  for (reader in c("google", "bing", "rfc9309")) {
    found <- gem_ask("/q?x=1", "/q?x=%31", reader = reader,
                     robots_product_token = "mybot")
    expect_identical(gem_path(found), "/q?x=%31", info = reader)
  }
})

test_that("what was not asked keeps its escape, and the note says so", {
  notes <- function(path, rule = "/none") {
    gem_ask(rule, path)$url_preprocessing_note
  }
  case <- paste("for gemini only %2c was measured: upper case of other escapes",
                "is inferred")
  upper <- "percent-escape hex digits uppercased"
  left <- "left as given, unmeasured for gemini: "
  # A dot and a letter outside ASCII are not decoded.
  rule <- c("/a.html", "/v?1.2", "/caf\u00e9")
  paths <- c("/a%2ehtml", "/a%2Ehtml", "/v?1%2E2", "/caf%c3%a9", "/caf\u00e9")
  found <- gem_ask(rule, paths)
  # Google's matcher reads the rule `/caf\u00e9` as `/caf%C3%A9`.
  expect_identical(found$url_decision,
                   c("allow", "allow", "allow", "disallow", "allow"))
  expect_identical(found$url_preprocessing_note, c(
    paste(upper, case, paste0(left, "escaped . outside a dot segment"),
          sep = "; "),
    paste0(left, "escaped . outside a dot segment"),
    paste0(left, "escaped . in the query"),
    paste(upper, case, sep = "; "),
    paste0(left, "raw byte outside ASCII")
  ))
  # `%2c` was asked, and the others here are decoded, not put in upper case.
  expect_identical(notes("/a%2c?b=%2c"), upper)
  expect_no_match(notes("/%2d%4a%4f%5a%5f%6a%6f%7a%7e"), case, fixed = TRUE)
  for (escape in c("%2a", "%2b", "%2e", "%2f", "%3a", "%5b", "%7b", "%7c",
                   "%7f", "%a0", "%C3%a9")) {
    expect_match(notes(paste0("/a", escape)), case, fixed = TRUE)
    expect_match(notes(paste0("/a?", escape)), case, fixed = TRUE)
  }
  expect_identical(notes("/a#%3a"), upper)
  # A slash at the end of a path and one in a query stay, with their words.
  slash <- gem_ask(c("/d/index", "/q?a%2Fb"), c("/d/", "/q?a/b"))
  expect_identical(gem_path(slash), c("/d/", "/q?a/b"))
  expect_identical(slash$url_preprocessing_note, paste0(
    left, c("trailing / on a non-root path", "/ in the query")
  ))
})

test_that("an escape in a rule is not changed", {
  # Not asked of Gemini: the rule stays as Google's matcher reads it, so the
  # plain URL doesn't meet it, and no URL of this reader has the escape.
  found <- gem_ask(c("/p%61ge", "/b%3a"), c("/page", "/p%61ge", "/b%3a"))
  expect_identical(found$url_decision, c("allow", "allow", "disallow"))
})
