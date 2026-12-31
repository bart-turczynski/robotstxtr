# validation_ordinary_rules(): the lines of a robots.txt whose rule value the
# line-by-line checks have nothing to say about (#221). The file's rows with
# every line checked say what is right.

skip_on_cran()

ordinary_lines <- function(lines, bytes = charToRaw(text), text = paste0(
  lines, "\n", collapse = ""
)) {
  validation_ordinary_rules(validation_document(bytes, bytes, FALSE))
}

test_that("skipping the checks of an ordinary rule changes no row (#221)", {
  set.seed(221)
  piece <- c(
    "a", "B", "7", "/", "/", "/", ".", "..", "/../", "/./", "*", "$", "?", "=",
    "&", "-", "_", "~", "%", "%2F", "%2f", "%41", "%2E", "%D0%BF", "%7E", "%40",
    "%60", "%5B", "%", "#", " #", " ", "\t", "\u00e9", "\u200b", "|", "{x}",
    "[", "\"", "'", "\\", "\001", "\177", "\u00a0", "//", "http://a.test/", "$?"
  )
  key <- c("Allow", "Disallow", "disallow", " Allow ", "Dissallow",
           "Disallow-x", "Sitemap")
  lines <- vapply(seq_len(1600L), function(i) {
    paste0(
      sample(key, 1L, prob = c(9, 9, 2, 1, 1, 1, 1)),
      sample(c(":", ": ", ":\t ", " "), 1L, prob = c(3, 9, 1, 1)),
      sample(c("/", "", "*", "a"), 1L, prob = c(12, 1, 1, 1)),
      paste(sample(piece, sample(0:5, 1L), TRUE), collapse = ""),
      sample(c("", " ", "\t", " # x|y", "#z"), 1L, prob = c(8, 1, 1, 1, 1))
    )
  }, "")
  files <- unname(split(lines, rep(1:40, each = 40L)))
  ordinary <- unlist(lapply(files, ordinary_lines))
  expect_gt(sum(ordinary), 250L)
  expect_gt(sum(!ordinary), 250L)
  rows <- function() {
    lapply(files, function(l) {
      text <- paste0(c("User-agent: *", l), "\n", collapse = "")
      robots_validate_text(text)$diagnostics
    })
  }
  quick <- rows()
  local_mocked_bindings(validation_ordinary_rules = function(doc) {
    logical(length(doc$raw_lines))
  })
  expect_identical(quick, rows())
})

test_that("an ordinary rule is one that no check of its value names (#221)", {
  long <- sprintf("Allow: /%s", strrep("a", c(1992L, 1993L)))
  ordinary <- c(
    "Allow: /", "Disallow:/a/b.html", " disallow :\t/a?b=c&d ", "Allow: /a$",
    # "/a/.." may go on, as in "/a/..b".
    "Allow: /*.php$", "Allow: /a..b/.c", "Allow: /a/..",
    "Allow: /%D0%BF%2F", "Allow: //a", "Allow: /a # b|c /../ \u00e9", long[[1L]]
  )
  others <- c(
    "Allow:", "Allow: a", "Allow: *", "Allow /a", "Sitemap: /a", "/a",
    "Allow: /a$b", "Allow: /a$$", "Allow: /a b", "Allow: /a|b", "Allow: /a#b",
    "Allow: /./a", "Allow: /a/..$", "Allow: /..?a", "Allow: /%2f",
    "Allow: /%41", "Allow: /%2E", "Allow: /%7E", "Allow: /%", "Allow: /%4",
    "Allow: /%zz", "Allow: /caf\u00e9", "Allow: /a\001", "Allow: /[a]",
    long[[2L]]
  )
  expect_identical(ordinary_lines(ordinary), rep(TRUE, length(ordinary)))
  expect_identical(ordinary_lines(others), rep(FALSE, length(others)))
  # A NUL ends the line for Google.
  expect_false(ordinary_lines(bytes = c(
    charToRaw("Allow: /a"), as.raw(0L), charToRaw("b\n")
  )))
  expect_false(ordinary_lines("User-agent: *"))
})

test_that("the checks of a rule's value run for no ordinary rule (#221)", {
  calls <- new.env()
  calls$rules <- 0L
  check <- report_rule_value
  local_mocked_bindings(report_rule_value = function(...) {
    calls$rules <- calls$rules + 1L
    check(...)
  })
  text <- paste0("User-agent: *\n", paste0(
    "Allow: /shop/", 1:50, "/item.html\n", collapse = ""
  ), "Disallow: /caf\u00e9\n")
  robots_validate_text(text)
  expect_identical(calls$rules, 1L)
})
