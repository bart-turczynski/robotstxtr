# The RFC 9309 matcher and its decision basis (ROBO-tcgppljp,
# design/rfc9309-matcher.md).

# --- Today's behavior, before the matcher (spec section 9, commit 1) --------

test_that("every rfc9309 row that reaches matching is capability_unavailable", {
  body <- "User-agent: *\nDisallow: /a\n"
  out <- robots_evaluate_text_v1(
    body, c("https://example.com/a", "https://example.com/b"),
    "FooBot", reader = "rfc9309"
  )$results
  expect_identical(out$matcher_status, rep("capability_unavailable", 2L))
  expect_identical(out$reason, rep("matcher_capability_unavailable", 2L))
  expect_identical(out$url_decision, rep(NA_character_, 2L))
  expect_identical(out$matcher_availability, rep("capability_unavailable", 2L))
  expect_identical(out$matcher_backend_revision,
                   rep("capability-unavailable-v1", 2L))
  expect_identical(out$group_selection, rep(NA_character_, 2L))
})
