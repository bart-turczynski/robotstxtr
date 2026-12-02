# ROBO-bdtxmqct: a line whose key (the text before its colon) is over 10,000
# bytes errored with "variable names are limited to 10000 bytes". The
# near-miss cache (ROBO-klmjfsvd) and the hidden-key cache (ROBO-jsecjjyo)
# named environment entries by that text. A key over the bound is parsed and
# checked as a short one is, without the cache. Fixtures are synthetic.

lk_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")
lk_rows <- function(x) {
  d <- x$diagnostics
  d[d$code == "unknown_directive", , drop = FALSE]
}
lk_plain <- "Directive is not recognized by this validation profile."
lk_nbsp <- " "

test_that("a plain key of 10,000 bytes or more keeps its row", {
  # 10,000 bytes is the longest name R takes; the first line over it errored.
  # The parser keeps 16,663 bytes of a line, so a key stays under that.
  for (n in c(10000L, 10001L, 16000L)) {
    x <- robots_validate_text(lk_lines("User-agent: *",
                                       paste0(strrep("a", n), ": x"),
                                       "Disallow: /p"))
    expect_identical(lk_rows(x)$line, 2L, label = as.character(n))
    expect_identical(lk_rows(x)$message, lk_plain, label = as.character(n))
  }
})

test_that("a long key with a later colon keeps its row", {
  x <- robots_validate_text(lk_lines("User-agent: *",
                                     paste0(strrep("a", 10001L), ": x:y")))
  expect_identical(lk_rows(x)$line, 2L)
})

test_that("a repeated long key keeps a row on each line", {
  key <- strrep("a", 10001L)
  x <- robots_validate_text(lk_lines("User-agent: *", paste0(key, ": x"),
                                     paste0(key, ": y")))
  expect_identical(lk_rows(x)$line, c(2L, 3L))
})

test_that("a long key with a hidden character keeps its row", {
  # Reached only when a space or invisible character leads the key or stands
  # before its colon (the hidden-key cache, ROBO-jsecjjyo).
  key <- strrep("a", 10001L)
  x <- robots_validate_text(lk_lines("User-agent: *",
                                     paste0(key, lk_nbsp, ": x")))
  expect_identical(lk_rows(x)$line, 2L)
  x <- robots_validate_text(lk_lines("User-agent: *",
                                     paste0(lk_nbsp, key, ": x")))
  expect_identical(lk_rows(x)$line, 2L)
})

test_that("a long key that resembles a directive is still reported", {
  # The bound skips the cache, not the check: leading slashes are stripped
  # before the near-miss test, so a long key can still resemble Disallow.
  for (n in c(12000L, 16000L)) {
    x <- robots_validate_text(lk_lines("User-agent: *",
                                       paste0(strrep("/", n), "disallow: /x")))
    expect_identical(nrow(lk_rows(x)), 1L, label = as.character(n))
    expect_true(grepl("resembles `Disallow`", lk_rows(x)$message, fixed = TRUE),
                label = as.character(n))
  }
})
