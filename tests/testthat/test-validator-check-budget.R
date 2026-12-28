# The witness checks share a work budget, so a file too large for a check
# gets one rule_check_stopped info row (NA line and directive) naming the
# check, the file's count and its earliest skipped rule, and the checked
# rules keep their rows. The files here fit the budget each check gives itself
# (#132), so the tests set a smaller one.

skip_on_cran()

stopped_rows <- function(txt, budget) {
  validate_document_bytes(charToRaw(txt), "s", "supplied",
                          budget = budget)$diagnostics
}
stopped_row <- function(txt, budget, words) {
  d <- stopped_rows(txt, budget)
  d[d$code == "rule_check_stopped" & grepl(words, d$message, fixed = TRUE), ,
    drop = FALSE]
}

k <- seq_len(400L)

test_that("too many query-reopening Allows stop with a count", {
  txt <- paste0("User-agent: *\n",
                paste0("Disallow: /d", k, "/\n", collapse = ""),
                paste0("Allow: */aaaaaa", k, "/\n", collapse = ""))
  stop <- stopped_row(txt, 4500, "Allow rules that open with")
  expect_identical(stop$line, NA_integer_)
  expect_identical(stop$severity, "info")
  expect_identical(stop$directive, NA_character_)
  expect_match(stop$message, paste0(
    "This file has 400 Allow rules that open with '*' or '/*' and then name ",
    "a path, such as '*/aaaaaa120/'."
  ), fixed = TRUE)
  expect_match(stop$message, paste0(
    "only the first 119 were checked, in line order. The other 281 were ",
    "skipped, and some of them may do the same. Run robots_validate_full() ",
    "to check them all."
  ), fixed = TRUE)
  d <- stopped_rows(txt, 4500)
  reopen <- d[d$code == "allow_reopens_through_query", , drop = FALSE]
  expect_identical(reopen$line, 1L)
  expect_match(reopen$message,
               "lines 403, 404, 405, 406 and 114 more do the same.",
               fixed = TRUE)
  expect_false("rule_check_stopped" %in%
                 robots_validate_text(txt)$diagnostics$code)
})

test_that("too many end-anchored Disallows stop with a count", {
  stop <- stopped_row(paste0(
    "User-agent: *\n", paste0("Allow: /p", k, "?\n", collapse = ""),
    paste0("Disallow: /*.js", k, "$\n", collapse = "")
  ), 1500, "that this check reads")
  expect_identical(nrow(stop), 1L)
  expect_match(stop$message, paste0(
    "This file has 400 Disallow rules that this check reads (a pattern that ",
    "ends in '$' with no '?' before it, or in '?$' with no other '?')"
  ), fixed = TRUE)
  expect_match(stop$message, "Run robots_validate_full()", fixed = TRUE)
})

test_that("too many render-resource Disallows stop with a count", {
  for (txt in c(
    paste0("User-agent: *\n", paste0("Allow: /a", k, "/x\n", collapse = ""),
           paste0("Disallow: /a", k, "/*.js\n", collapse = "")),
    paste0("User-agent: *\n", paste0("Disallow: /a", k, "/*.css\n",
                                     collapse = ""))
  )) {
    stop <- stopped_row(txt, 2000, "end in a file type")
    expect_identical(nrow(stop), 1L)
    expect_match(stop$message, paste0(
      "This file has 400 Disallow rules that end in a file type a page may ",
      "load (.js, .css, .json and the like), such as '/a"
    ), fixed = TRUE)
    expect_match(stop$message, "is too large to check them all quickly",
                 fixed = TRUE)
  }
})

test_that("robots_validate_full() runs every check to the end", {
  txt <- paste0("User-agent: *\n", paste0("Disallow: /a", k, "/*.css\n",
                                          collapse = ""))
  d <- robots_validate_full(txt)$diagnostics
  expect_false("rule_check_stopped" %in% d$code)
  expect_true("rule_render_resource_blocked" %in% d$code)
})
