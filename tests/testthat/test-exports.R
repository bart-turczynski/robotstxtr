# The public surface every v2 test file is built around. Each name below has
# an owning v2 test file; adding or removing an export or a print method
# fails here, so the ownership map is updated in the same change.

test_that("the namespace exports exactly the public functions", {
  expected <- c(
    "allowed_by_robots_text",
    "allowed_by_robots_url",
    "as_legacy_robots_decisions_v1",
    "robots_ai_crawlers_v1",
    "robots_body",
    "robots_capture",
    "robots_capture_data",
    "robots_compare_documents",
    "robots_compare_fetches",
    "robots_engine_contract_v1",
    "robots_engine_contract_v2",
    "robots_evaluate_text_v1",
    "robots_evaluate_url_v1",
    "robots_fetch",
    "robots_inspect_user_agents",
    "robots_origin_key",
    "robots_parse_text",
    "robots_resolve_matcher_profile_v1",
    "robots_validate_full",
    "robots_validate_text",
    "robots_validate_url"
  )
  exports <- getNamespaceExports("robotstxtr")
  expect_identical(sort(exports, method = "radix"), expected)
})

test_that("only the documented display methods are registered", {
  expected <- c(
    "format.robots_capture",
    "format.robots_decisions",
    "format.robots_engine_decisions_v1",
    "format.robots_fetch_comparison",
    "format.robots_fetches",
    "format.robots_validations",
    "format.robotstxtr_document_comparison",
    "print.robots_capture",
    "print.robots_decisions",
    "print.robots_engine_decisions_v1",
    "print.robots_fetch_comparison",
    "print.robots_fetches",
    "print.robots_validations",
    "print.robotstxtr_document_comparison",
    "str.robots_capture",
    "str.robots_decisions",
    "str.robots_engine_decisions_v1",
    "str.robots_fetch_comparison",
    "str.robots_fetches",
    "str.robots_validations",
    "str.robotstxtr_document_comparison",
    "summary.robots_capture"
  )
  methods <- getNamespaceInfo("robotstxtr", "S3methods")
  registered <- paste(methods[, 1L], methods[, 2L], sep = ".")
  expect_identical(sort(registered, method = "radix"), expected)
})
