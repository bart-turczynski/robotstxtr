# The six print methods. Their formatted output is the public contract, so
# each is pinned by snapshot (the spec's written exception for print
# output). Every object is built offline or on a loopback server whose port
# the printed columns do not show. Eleven inputs show the ten-row preview
# and its "and 1 more row" line. What a display must leave out is in
# test-display.R.

refused <- paste0("http://169.254.169.254/p", 1:11)

test_that("print.robots_validations shows the documents", {
  # A body that draws no diagnostic, so no other check moves the counts.
  x <- robots_validate_text("User-agent: examplebot\nDisallow: /private\n")
  expect_identical(nrow(x$diagnostics), 0L)
  expect_snapshot(out <- print(x))
  expect_identical(out, x)
  expect_snapshot(print(robots_validate_url("http://169.254.169.254/latest")))
})

test_that("print.robots_decisions shows counts and a preview", {
  x <- allowed_by_robots_text(
    "User-agent: *\nDisallow: /private\n",
    paste0("https://example.com/", c("private", paste0("page", 1:10))),
    "my-bot"
  )
  expect_snapshot(out <- print(x))
  expect_identical(out, x)
})

test_that("print.robots_engine_decisions_v1 shows the decisions", {
  x <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /private\n",
    "https://example.com/private",
    robots_product_token = "Yandex",
    robots_policy_ruleset = "google",
    matcher_backend = "google"
  )
  expect_snapshot(out <- print(x))
  expect_identical(out, x)
})

test_that("print.robots_fetches shows the map", {
  x <- robots_fetch(refused)
  expect_snapshot(out <- print(x))
  expect_identical(out, x)
})

test_that("print.robots_fetch_comparison shows observations", {
  x <- robots_compare_fetches("http://127.0.0.1/", max_requests = 1)
  expect_snapshot(out <- print(x))
  expect_identical(out, x)

  skip_if_not_installed("webfakes")
  app <- webfakes::new_app()
  app$get("/robots.txt", function(req, res) {
    res$set_type("text/plain; charset=utf-8")
    res$send("User-agent: *\nDisallow: /private\n")
  })
  srv <- local_started_app(app)
  x <- robots_compare_fetches(srv$url("/page"), max_requests = 2,
                              fetch_allow_ranges = "127.0.0.0/8")
  expect_snapshot(print(x))
})

test_that("print.robotstxtr_document_comparison shows counts", {
  x <- robots_compare_documents(
    data.frame(
      document_id = c("old", "new"), order = 1:2,
      text = c("User-agent: *\nDisallow: /a\n", "User-agent: *\nDisallow: /b\n")
    ),
    tokens = "examplebot", readers = c("google", "bing"), urls = "/a"
  )
  expect_snapshot(out <- print(x))
  expect_identical(out, x)
  expect_snapshot(print(robots_compare_documents(
    data.frame(document_id = "only", text = "User-agent: *\n"),
    tokens = "examplebot", readers = "google", levels = "bytes",
    derive_probes = FALSE
  )))
})
