# A line whose key (the text before its colon) is over 10,000 bytes must not
# crash the validator: R limits variable names to 10,000 bytes, and the
# validator's per-key caches named environment entries by the key. A key
# over that bound is parsed and checked as a short one is. The parser keeps
# 16,663 bytes of a line (Google robots.cc kMaxLineLen), so a key stays
# under that. Fixtures are synthetic.

lk_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")
lk_rows <- function(x) {
  d <- x$diagnostics
  d[d$code == "unknown_directive", , drop = FALSE]
}
# The message names `word` as a bare word; quotes and punctuation around it
# are the canonical snapshot's to pin.
lk_names <- function(msg, word) {
  grepl(paste0("(?<![[:alnum:]_])\\Q", word, "\\E(?![[:alnum:]_])"), msg,
        perl = TRUE)
}
lk_nbsp <- " "

test_that("a plain key of 10,000 bytes or more keeps its row", {
  short <- lk_rows(robots_validate_text(lk_lines("User-agent: *", "aaa: x",
                                                 "Disallow: /p")))
  for (n in c(10000L, 10001L, 16000L)) {
    x <- robots_validate_text(lk_lines("User-agent: *",
                                       paste0(strrep("a", n), ": x"),
                                       "Disallow: /p"))
    expect_identical(lk_rows(x)$line, 2L, label = as.character(n))
    # Checked as a short unknown key is: the same message.
    expect_identical(lk_rows(x)$message, short$message,
                     label = as.character(n))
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
  # A no-break space leading the key or before its colon takes the path
  # that names hidden characters.
  key <- strrep("a", 10001L)
  x <- robots_validate_text(lk_lines("User-agent: *",
                                     paste0(key, lk_nbsp, ": x")))
  expect_identical(lk_rows(x)$line, 2L)
  x <- robots_validate_text(lk_lines("User-agent: *",
                                     paste0(lk_nbsp, key, ": x")))
  expect_identical(lk_rows(x)$line, 2L)
})

test_that("a long key that resembles a directive is still reported", {
  # Leading slashes are stripped before the near-miss test, so a long key
  # can still resemble Disallow; the message names the directive, as for a
  # short key.
  short <- lk_rows(robots_validate_text(lk_lines("User-agent: *",
                                                 "/disallow: /x")))
  expect_true(lk_names(short$message, "Disallow"))
  for (n in c(12000L, 16000L)) {
    x <- robots_validate_text(lk_lines("User-agent: *",
                                       paste0(strrep("/", n), "disallow: /x")))
    expect_identical(nrow(lk_rows(x)), 1L, label = as.character(n))
    expect_true(lk_names(lk_rows(x)$message, "Disallow"),
                label = as.character(n))
  }
})
