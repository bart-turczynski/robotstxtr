# What the validator says of Claude-User and a rule that ends in `/`, put to
# Claude-User's own reader (#235).

skip_on_cran()

slash_claude_said <- function(...) {
  d <- robots_validate_text(paste0(c(...), "\n", collapse = ""))$diagnostics
  d[grepl("Claude-User, Anthropic's fetcher", d$message, fixed = TRUE) &
      d$code == "rule_slash_split", , drop = FALSE]
}

slash_claude_answer <- function(txt, path) {
  robots_evaluate_text_v1(paste0(txt, "\n", collapse = ""),
                          paste0("https://example.com", path),
                          reader = "claude")$results$url_decision
}

# The paths a message says Claude-User may fetch, or is not let into.
slash_claude_paths <- function(message, pattern) {
  hit <- regmatches(message, regexec(pattern, message))[[1L]]
  if (length(hit) == 0L) NA_character_ else hit[[2L]]
}
may <- "Claude-User may fetch '([^']*)'"
shut <- "does not open '([^']*)' for it"

test_that("a Disallow with a `*` after or before its last `/` gets the row", {
  for (value in c("/a/*", "/*/a/", "/caf%C3%A9/", "/a/$", "/*/a/*", "/a/*$",
                  "*/a/", "*a/*")) {
    for (name in c("*", "Claude-User")) {
      txt <- c(paste("User-agent:", name), "Disallow: /tmp",
               paste("Disallow:", value))
      row <- slash_claude_said(txt)
      expect_identical(row$line, 3L, label = value)
      expect_identical(row$severity, if (name == "*") "info" else "warning")
      path <- slash_claude_paths(row$message, may)
      expect_identical(slash_claude_answer(txt, path), "allow", label = value)
      google <- robots_evaluate_text_v1(
        paste0(txt, "\n", collapse = ""), paste0("https://example.com", path),
        "examplebot", "google", "google"
      )
      if (name == "*") {
        expect_identical(google$results$url_decision, "disallow")
      }
      expect_identical(grepl("through `User-agent: *`", row$message,
                             fixed = TRUE), name == "*")
    }
  }
})

test_that("the usual `/wp-admin/` is said to need nothing (#267)", {
  done <- paste("For a crawler that keeps the '/', nothing needs doing where",
                "the URL without it only redirects to the one with it, as it",
                "does for most folders.")
  row <- function(name, rule = "Disallow: /wp-admin/") {
    d <- robots_validate_text(paste0(
      "User-agent: ", name, "\n", rule,
      "\nAllow: /wp-admin/admin-ajax.php\n"
    ))$diagnostics
    d[d$code == "rule_slash_split", ]
  }
  through <- row("*")
  expect_identical(through$severity, "info")
  expect_match(through$message, paste(
    "Such a rule still covers what is below the folder for it.", done
  ), fixed = TRUE)
  got <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /wp-admin/\n",
    paste0("https://a.example/wp-admin/", c("", "x", "x/")), reader = "claude"
  )$results$url_decision
  expect_identical(got, c("allow", "disallow", "disallow"))
  expect_match(row("Googlebot")$message, paste0(" ", done, "$"))
  # A group for Claude-User meant it, and an Allow may fail to open a folder.
  expect_no_match(row("Claude-User")$message, "nothing needs doing",
                  fixed = TRUE)
  expect_no_match(row("Googlebot", "Disallow: /\nAllow: /a/")$message,
                  "nothing needs doing", fixed = TRUE)
})

test_that("an Allow under `*` that does not open its folder says so", {
  txt <- c("User-agent: *", "Allow: /a/", "Disallow: /")
  row <- slash_claude_said(txt)
  expect_identical(row$line, 2L)
  expect_match(row$message, "^This Allow opens the URL '/a/'")
  expect_identical(slash_claude_paths(row$message, shut), "/a/")
  expect_identical(slash_claude_answer(txt, "/a/"), "disallow")
  for (value in c("/a/*", "/*/a/")) {
    txt[[2L]] <- paste("Allow:", value)
    row <- slash_claude_said(txt)
    expect_identical(c(row$line, row$severity), c("2", "info"))
    path <- slash_claude_paths(row$message, shut)
    expect_identical(slash_claude_answer(txt, path), "disallow")
  }
})

test_that("each kind is said once in a file", {
  txt <- c("User-agent: *", "Disallow: /", "Allow: /a/", "Allow: /b/",
           "Allow: /c/*", "Disallow: /c/d/*", "Disallow: /a/e/",
           "Disallow: /c/f/*")
  row <- slash_claude_said(txt)
  expect_identical(sum(!is.na(vapply(row$message, slash_claude_paths, "",
                                     shut))), 1L)
  expect_identical(sum(!is.na(vapply(row$message, slash_claude_paths, "",
                                     may))), 1L)
  # A row on a literal rule says it: no other row.
  row <- slash_claude_said("User-agent: *", "Disallow: /c/*", "Disallow: /a/")
  expect_identical(row$line, 1L)
})

test_that("Claude-User gets no sentence where nothing changes for it", {
  none <- function(...) expect_identical(nrow(slash_claude_said(...)), 0L)
  none("User-agent: *", "Disallow: /a", "Disallow: /a/*")
  none("User-agent: *", "Allow: /a/")
  none("User-agent: *", "Disallow: /a/*?x", "Disallow: /*?b/")
  none("User-agent: *", "Disallow: /", "Disallow: /*/")
  none("User-agent: Foo", "Disallow: /a/*")
  # No URL holds these paths as they are.
  none("User-agent: *", "Disallow: /100%/*", "Disallow: /a{b/*",
       "Disallow: /a/%2e/*")
  none("User-agent: *", "Disallow: /a/*", "User-agent: Claude-User", "Allow: /")
  # The Allow of a shorter path opens it too.
  none("User-agent: *", "Disallow: /", "Allow: /a", "Allow: /a/*")
})

test_that("a named group's rule counts, not the one of `*`", {
  row <- slash_claude_said("User-agent: *", "Disallow: /a/*",
                           "User-agent: Claude-User", "Disallow: /b",
                           "Disallow: /c/*")
  expect_identical(c(row$line, row$severity), c("5", "warning"))
})

test_that("repeated rules do not use up the search, and an end is told", {
  txt <- c("User-agent: *", rep("Disallow: /a/*", 200L), "Disallow: /a",
           "Disallow: /b/*")
  expect_identical(slash_claude_said(txt)$line, 203L)
  # None of these is one Claude-User reads otherwise, but for the last.
  long <- c("User-agent: *", "Disallow: /a",
            paste0("Disallow: ", strrep("/a", 1:400), "/*"), "Disallow: /b/*")
  body <- paste0(long, "\n", collapse = "")
  rows <- robots_validate_text(body, per_line = TRUE)$diagnostics
  stopped <- rows$message[rows$code == "rule_check_stopped"]
  expect_match(stopped, "whose path ends in '/'", fixed = TRUE, all = FALSE)
  full <- robots_validate_full(body, per_line = TRUE)$diagnostics
  full <- full[full$code == "rule_slash_split", ]
  expect_identical(full$line, 403L)
})
