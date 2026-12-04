# ROBO-cycexjvg: a browser-style User-agent value, such as
# `Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)`,
# where a product token belongs. Google's matcher reads only the leading
# token (`Mozilla`), so the crawler the author meant misses the group.

bua_text <- function(...) {
  robots_validate_text(paste0(paste(c(...), collapse = "\n"), "\n"))
}

bua_rows <- function(...) {
  d <- bua_text(...)$diagnostics
  d[d$code == "user_agent_cut", , drop = FALSE]
}

bua_read_as <- function(token) {
  sprintf(paste0(
    "User-agent value is read as '%s' by Google's matcher, which stops at ",
    "the first character outside letters, '_' and '-'. There the full ",
    "written value does not match this record, and a crawler whose token ",
    "is '%s' matches it instead."
  ), token, token)
}

bua_no_star <- paste0("Unless another group names it, a crawler going by the ",
                      "full value gets no rules from Google's matcher: the ",
                      "file has no `User-agent: *` group.")

bua_unknown <- paste0("Only Google's parser shortens the value, and Google's ",
                      "crawlers do not go by it, so nothing changes for ",
                      "them; how the named crawler's own parser reads it is ",
                      "unknown.")

bua_names <- function(token) {
  sprintf(paste0("'%s' is the Google crawler token the value names, so ",
                 "nothing changes for that crawler."), token)
}

bua_google_ua <- paste0("Mozilla/5.0 (compatible; Googlebot/2.1; ",
                        "+http://www.google.com/bot.html)")
bua_webkit_ua <- paste0("Mozilla/5.0 (Windows NT 10.0; Win64; x64) ",
                        "AppleWebKit/537.36")

bua_one <- function(value, ...) {
  rows <- bua_rows(paste0("User-agent: ", value), "Disallow: /x", ...)
  expect_identical(nrow(rows), 1L, label = value)
  rows
}

test_that("a Mozilla value naming Googlebot is read as Mozilla, at info", {
  rows <- bua_one(bua_google_ua)
  expect_identical(rows$severity, "info")
  expect_identical(rows$message,
                   paste(bua_read_as("Mozilla"), bua_no_star))
})

test_that("a Mozilla value naming no crawler keeps the unknown effect", {
  rows <- bua_one(bua_webkit_ua)
  expect_identical(rows$severity, "info")
  expect_identical(rows$message,
                   paste(bua_read_as("Mozilla"), bua_no_star, bua_unknown))
})

test_that("Googlebot/2.1 and its comment form keep their rows", {
  for (value in c("Googlebot/2.1",
                  "Googlebot/2.1 (+http://www.google.com/bot.html)")) {
    rows <- bua_one(value)
    expect_identical(rows$severity, "info", label = value)
    expect_identical(rows$message,
                     paste(bua_read_as("Googlebot"), bua_no_star,
                           bua_names("Googlebot")),
                     label = value)
  }
})

test_that("Foo Bot and Foo/1.0 keep their rows", {
  for (value in c("Foo Bot", "Foo/1.0")) {
    rows <- bua_one(value)
    expect_identical(rows$severity, "info", label = value)
    expect_identical(rows$message,
                     paste(bua_read_as("Foo"), bua_no_star, bua_unknown),
                     label = value)
  }
})

test_that("a comment form naming bingbot is read as Foo, at info", {
  rows <- bua_one("Foo/1.0 (compatible; bingbot/2.0)")
  expect_identical(rows$severity, "info")
  expect_identical(rows$message,
                   paste(bua_read_as("Foo"), bua_no_star, bua_unknown))
})
