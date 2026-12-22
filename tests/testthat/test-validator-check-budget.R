# The witness checks share a work budget, so a file too large for a check
# gets one rule_check_stopped info row (NA line and directive) naming the
# check, the file's count and its earliest skipped rule, and the checked
# rules keep their rows.

stopped_row <- function(txt) {
  d <- robots_validate_text(txt)$diagnostics
  d[d$code == "rule_check_stopped", , drop = FALSE]
}

k <- seq_len(400L)

test_that("too many query-reopening Allows stop with a count", {
  txt <- paste0("User-agent: *\n",
                paste0("Disallow: /d", k, "/\n", collapse = ""),
                paste0("Allow: */aaaaaa", k, "/\n", collapse = ""))
  d <- robots_validate_text(txt)$diagnostics
  stop <- d[d$code == "rule_check_stopped", , drop = FALSE]
  expect_identical(stop$line, NA_integer_)
  expect_identical(stop$severity, "info")
  expect_identical(stop$directive, NA_character_)
  expect_match(stop$message, paste0(
    "This file has 400 Allow rules that open with '*' or '/*' and then name ",
    "a path, such as '*/aaaaaa86/'."
  ), fixed = TRUE)
  expect_match(stop$message, paste0(
    "only the first 85 were checked, in line order. The other 315 were ",
    "skipped, and some of them may do the same. Run robots_validate_full() ",
    "to check them all."
  ), fixed = TRUE)
  reopen <- d[d$code == "allow_reopens_through_query", , drop = FALSE]
  expect_identical(reopen$line, 1L)
  expect_match(reopen$message,
               "lines 403, 404, 405, 406 and 80 more do the same.",
               fixed = TRUE)
})

test_that("too many end-anchored Disallows stop with a count", {
  stop <- stopped_row(paste0(
    "User-agent: *\n", paste0("Allow: /p", k, "?\n", collapse = ""),
    paste0("Disallow: /*.js", k, "$\n", collapse = "")
  ))
  # `/*.js1$` also outranks `/p100?` on `/p100?.js1` only where `*` and `$`
  # count, which stops the rule-length check too.
  stop <- stop[!grepl("rank apart", stop$message, fixed = TRUE), ,
               drop = FALSE]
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
    stop <- stopped_row(txt)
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
