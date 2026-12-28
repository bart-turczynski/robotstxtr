# The text "NA" is a name like any other, and not a missing value, also beside
# text that isn't ASCII (R/matching.R).

accented <- "\u00e9"

compared_sets <- function(set) {
  documents <- data.frame(
    document_id = paste0("d", seq_along(set)),
    text = "User-agent: *\nDisallow: /", comparison_set = set,
    order = seq_along(set)
  )
  robots_compare_documents(documents, tokens = "x")$pairs
}

test_that("a comparison set can have the name NA (#162)", {
  # Two documents share a set only where both name it, or neither does.
  expect_identical(nrow(compared_sets(c("NA", NA, accented))), 0L)
  expect_identical(nrow(compared_sets(c(NA, "NA", accented))), 0L)
  expect_identical(nrow(compared_sets(c("NA", accented, "NA"))), 1L)
  # The pairs are those of the same sets under other names.
  called <- function(name) c(name, NA, accented, name, NA, accented, name, NA)
  pairs <- compared_sets(called("NA"))
  named <- compared_sets(called("other"))
  expect_gt(nrow(pairs), 3L)
  ids <- grep("document_id", names(pairs), fixed = TRUE, value = TRUE)
  expect_length(ids, 2L)
  expect_identical(pairs[ids], named[ids])
})

test_that("a user agent can have the name NA (#162)", {
  body <- "User-agent: *\nDisallow: /a\n\nUser-agent: NA\nDisallow: /b"
  urls <- rep(paste0("https://example.com/", c("a", "b")), each = 3L)
  agents <- rep(c("NA", accented, "other"), 2L)
  found <- allowed_by_robots_text(body, urls, agents)$results
  expect_identical(found$allowed, c(TRUE, FALSE, FALSE, FALSE, TRUE, TRUE))
  alone <- allowed_by_robots_text(body, urls[c(1L, 4L)], "NA")$results
  expect_identical(found$decision_source[c(1L, 4L)], alone$decision_source)
  expect_identical(found$allowed[c(1L, 4L)], alone$allowed)
})

test_that("the package's lookups keep a missing value apart from NA (#162)", {
  x <- c("NA", accented, NA, "b", "NA")
  # Written out, as factor() looks its levels up in base R.
  as_factor <- structure(
    c(1L, 2L, NA, 3L, 1L), levels = c("NA", accented, "b"), class = "factor"
  )
  # The functions of R/matching.R, and what a call in the package reaches:
  # those or base R's.
  own <- list(match = text_match, is_in = text_in,
              setdiff = text_setdiff, intersect = text_intersect)
  used <- list(match = match, is_in = `%in%`,
               setdiff = setdiff, intersect = intersect)
  for (f in list(own, used)) {
    expect_identical(f$match(x, x), c(1L, 2L, 3L, 4L, 1L))
    expect_identical(f$match(x, c(NA, accented)), c(NA, 2L, 1L, NA, NA))
    expect_identical(f$match(x, c(NA, accented), 0L), c(0L, 2L, 1L, 0L, 0L))
    expect_identical(
      f$match(x, c(NA, "NA", accented), incomparables = NA),
      c(2L, 3L, NA, NA, 2L)
    )
    expect_identical(f$match(x, c(NA, "NA", accented), incomparables = FALSE),
                     c(2L, 3L, 1L, NA, 2L))
    expect_identical(f$match(as_factor, c("NA", accented)),
                     c(1L, 2L, NA, NA, 1L))
    expect_identical(f$match(c("b", NA), as_factor), c(4L, 3L))
    expect_identical(f$match(c(NA, NA), c("NA", accented)),
                     c(NA, NA_integer_))
    expect_identical(f$match(NA, 1:2), NA_integer_)
    expect_identical(f$match(character(0), NA), integer(0))
    expect_identical(f$is_in(x, c(NA, accented)),
                     c(FALSE, TRUE, TRUE, FALSE, FALSE))
    expect_identical(f$setdiff(x, c(NA, accented)), c("NA", "b"))
    expect_identical(f$intersect(x, c(NA, accented)), c(accented, NA))
    # Other types.
    expect_identical(f$match(c(NaN, NA, 1), c(1, NA, NaN)), c(3L, 2L, 1L))
    expect_identical(f$setdiff(1:3, 2L), c(1L, 3L))
    expect_identical(f$intersect(1:3, 2:5), 2:3)
  }
})
