# Many findings of one kind in one document: the per-line rows, and the one
# summary row that stands for them by default. Sources: the "Many rows of one
# code" section of ?robots_validate_text. The bodies are synthetic copies of
# the shapes that gave reports of hundreds to thousands of rows on
# 2026-12-06: an HTML page, a long list of query rules, prose, a long list of
# versioned crawler names, and many small groups beside a wildcard group.

# Each shape takes `n`, how many times its repeated part is written.
html_shape <- function(n) {
  k <- seq_len(n)
  paste(c(
    "<!DOCTYPE html>", "<html>",
    paste0("<p>paragraph</p>", k),
    paste0("<span style=\"color: c", k, "\">"),
    paste0("<div id", k, ">"),
    "</html>", ""
  ), collapse = "\n")
}

query_shape <- function(n) {
  k <- seq_len(n)
  paste(c(
    "User-agent: *", paste0("Disallow: /list", k, "/*?sort="),
    paste0("Disallow: /dup", k), paste0("Disallow: /dup", k), ""
  ), collapse = "\n")
}

prose_shape <- function(n) {
  k <- seq_len(n)
  paste(c(
    paste0("word", k), paste0("Note ", k, ": some words"), ""
  ), collapse = "\n")
}

agent_shape <- function(n) {
  paste(c(paste0("User-agent: Reader", letters[(seq_len(n) - 1L) %% 26L + 1L],
                 strrep("x", (seq_len(n) - 1L) %/% 26L), "/1.", seq_len(n)),
          "Disallow: /private", ""), collapse = "\n")
}

group_shape <- function(n) {
  name <- paste0("Reader", letters[(seq_len(n) - 1L) %% 26L + 1L],
                 strrep("x", (seq_len(n) - 1L) %/% 26L))
  paste(c(
    "User-agent: *", "Disallow: /search", "",
    paste0("User-agent: ", name, "\nDisallow: /own", seq_len(n),
           "/\nDisallow: /own", seq_len(n), "/\nDisallow: /*?page",
           seq_len(n), "\n")
  ), collapse = "\n")
}

shapes <- list(
  html = html_shape, query = query_shape, prose = prose_shape,
  agents = agent_shape, groups = group_shape
)

# Every column but `message` of every row, one row a line, for a snapshot.
# Each code's own wording is pinned by the test file that owns the code.
show_rows <- function(name, d) {
  d <- d[setdiff(names(d), "message")]
  cat(name, do.call(paste, c(unname(as.list(d)), sep = " | ")), sep = "\n")
}

test_that("per-line rows of each shape", {
  for (name in names(shapes)) {
    d <- robots_validate_text(shapes[[name]](12L))$diagnostics
    expect_snapshot(show_rows(name, d))
    # Each repeated rule's message names its own earlier line.
    repeats <- d[d$code == "duplicate_rule", ]
    expect_identical(anyDuplicated(repeats$message), 0L)
    expect_false(anyNA(d$message))
  }
})

test_that("Unicode advisories stop at 100 per-line rows", {
  body <- paste(c(
    "User-agent: *", paste0("Disallow: /a​b", seq_len(150L)), ""
  ), collapse = "\n")
  d <- robots_validate_text(body)$diagnostics
  d <- d[d$code == "rule_invisible_character", ]
  expect_identical(d$line, 2:101)
  expect_match(d$message[[100L]], "50 more were not reported.", fixed = TRUE)
  expect_no_match(d$message[-100L], "were not reported")
})
