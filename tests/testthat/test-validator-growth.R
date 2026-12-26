# The validator's own work grows with the file, not with its square (#132).
# Each test counts work at two small sizes instead of timing a large file: a
# test that needs a large file to fail could take down the machine it runs on.

growth_words <- function(n) {
  vapply(seq_len(n), function(i) {
    paste(letters[(i %/% c(676, 26, 1)) %% 26 + 1], collapse = "")
  }, "")
}

growth_lines <- function(...) paste0(..., "\n", collapse = "")

# How much Google's matcher is asked to read by the `*` comparisons for the
# file `text`: rule lines put to a path, over all paths.
growth_wildcard_work <- function(text) {
  read <- 0
  decide <- wildcard_witness_decide
  local_mocked_bindings(wildcard_witness_decide = function(bodies, ids, paths) {
    lines <- lengths(gregexpr("\n", bodies, fixed = TRUE))
    read <<- read + sum(lines[ids]) # nolint: undesirable_operator_linter.
    decide(bodies, ids, paths)
  })
  bytes <- charToRaw(text)
  groups <- validation_document(bytes, bytes, FALSE)$groups
  invisible(wildcard_inheritance_diagnostics(
    groups, who = list(key = character(), other = logical(), withheld = list())
  ))
  read
}

test_that("many groups beside many `*` rules cost in line with the file", {
  star <- function(w) growth_lines("User-agent: *\n", growth_lines(
    "Disallow: /", w, "/"
  ))
  shapes <- list(
    other_paths = function(w) paste0(star(w), growth_lines(
      "User-agent: n", w, "\nDisallow: /x", w, "\n"
    )),
    opened_again = function(w) paste0(star(w), growth_lines(
      "User-agent: n", w, "\nDisallow: /\nAllow: /", w, "/a\n"
    )),
    one_large = function(w) paste0(star(w), "User-agent: foo\n", growth_lines(
      "Disallow: /x", w
    )),
    star_allows = function(w) paste0(
      "User-agent: *\n", growth_lines("Allow: /", w, "/a"),
      growth_lines("Disallow: /", w), "\nUser-agent: foo\nDisallow: /q\n"
    )
  )
  for (shape in names(shapes)) {
    small <- growth_wildcard_work(shapes[[shape]](growth_words(30L)))
    large <- growth_wildcard_work(shapes[[shape]](growth_words(60L)))
    expect_gt(small, 0)
    expect_lt(large, 2.6 * small, label = shape)
  }
})

test_that("patterns that share their parts are not paired with every path", {
  pairs <- function(patterns, paths) {
    n <- length(patterns)
    near <- slash_near_rules(
      rep("disallow", n), patterns,
      list(rule = seq_len(n), class = rep(1L, n)), paths, rep(1L, n),
      seq_len(n), Inf
    )
    # Its own rule is always among those of a path.
    expect_true(all(seq_len(n) %in% near$rule[near$row == near$rule]))
    length(near$row)
  }
  w <- growth_words(40L)
  # The end is every pattern's: found by the head.
  expect_identical(pairs(paste0("/", w, "*q="), paste0("/", w, "?q=1")), 40L)
  # The head is every pattern's: found by the end.
  expect_identical(pairs(paste0("/shop/*", w, "="),
                         paste0("/shop/?", w, "=1")), 40L)
  # The head and the start of the fragment are: found by the rest of it.
  expect_identical(pairs(sprintf("/*/shop/%s", w), sprintf("/x/shop/%s", w)),
                   40L)
})
