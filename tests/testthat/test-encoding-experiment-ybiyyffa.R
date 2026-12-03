# The encoding-variant experiment contract under dev/corpus/
# (ROBO-ybiyyffa): candidates from the inventory (ROBO-orajbfhj) evaluated
# per witness, URL preprocessing mode and backend, with spelling, target and
# decision changes kept apart, neutral-mask counterfactuals, explicit failure
# rows, capture states and the NUL path, on synthetic bodies only.
#
# dev/ is not in the built package, so under R CMD check these tests skip
# (.fleet-ci.yml allowed_skips); they run from the source tree.

ex_dev_file <- function(name) {
  testthat::test_path("..", "..", "dev", "corpus", name)
}

# The harness, then the inventory in a child environment, as the inventory's
# own test loads them (ei_load()). A missing dev/ skips (the built package).
ex_load_inventory <- function() {
  skip_if(
    !file.exists(ex_dev_file("harness.R")),
    "corpus harness dev/ not present (built package)"
  )
  if (!file.exists(ex_dev_file("encoding-inventory.R"))) {
    testthat::fail("dev/corpus/encoding-inventory.R is missing")
  }
  h <- new.env(parent = globalenv())
  sys.source(ex_dev_file("harness.R"), envir = h)
  e <- new.env(parent = h)
  sys.source(ex_dev_file("encoding-inventory.R"), envir = e)
  list(harness = h, inventory = e)
}

ex_bytes <- function(...) {
  charToRaw(enc2utf8(paste0(...)))
}

ex_tokens <- c(google = "Googlebot", bing = "bingbot", yandex = "Yandex")

# The twin body: one value raw, its twin percent-escaped, in one group, and
# an unrelated control rule.
ex_twin_body <- function() {
  ex_bytes("User-agent: *\nDisallow: /r/café\n",
           "Disallow: /r/caf%C3%A9\nAllow: /other\n")
}

test_that("today's inventory and evaluator read the twin body (pin)", {
  env <- ex_load_inventory()
  body <- ex_twin_body()
  scan <- env$inventory$ei_scan_body(body)
  expect_identical(scan$pairs$rule_a, 1L)
  expect_identical(scan$pairs$rule_b, 2L)
  expect_identical(scan$pairs$relation, "spelling")
  expect_identical(scan$pairs$kinds, "utf8_escape")
  expect_identical(scan$rules$candidate, c(TRUE, TRUE, FALSE))
  raw_target <- enc2utf8("https://example.com/r/café")
  esc_target <- "https://example.com/r/caf%C3%A9"
  backends <- names(ex_tokens)
  run <- function(mode) {
    robots_evaluate_text_v1(
      env$harness$evaluated_text(body),
      rep(c(raw_target, esc_target), times = 3L),
      rep(unname(ex_tokens), each = 2L), rep(backends, each = 2L),
      rep(backends, each = 2L), url_normalization = mode
    )$results
  }
  rfc <- run("rfc3986")
  # google, raw then escaped; bing; yandex.
  expect_identical(rfc$url_decision,
                   c("allow", "disallow", "disallow", "disallow",
                     "disallow", "disallow"))
  expect_identical(rfc$matched_line, c(NA, 2L, 2L, 3L, 2L, 3L))
  expect_null(rfc$matched_rule_value_raw[[1L]])
  expect_identical(rfc$matched_rule_value_raw[[4L]],
                   charToRaw("/r/caf%C3%A9"))
  expect_identical(rfc$matcher_url[c(2L, 4L, 6L)], rep(esc_target, 3L))
  # Relations, not literal bytes, for a raw non-ASCII target.
  expect_false(rfc$matcher_url[[1L]] == esc_target)
  none <- run("none")
  expect_identical(none$url_decision, rfc$url_decision)
  expect_identical(none$matcher_url, rfc$matcher_url)
  whatwg <- run("whatwg")
  expect_identical(whatwg$matcher_url[c(1L, 3L, 5L)],
                   whatwg$matcher_url[c(2L, 4L, 6L)])
  expect_identical(whatwg$url_decision, rep("disallow", 6L))
  expect_identical(unique(rfc$matcher_input_bytes), length(body))
  expect_identical(unique(rfc$matcher_body_truncated), FALSE)
})
