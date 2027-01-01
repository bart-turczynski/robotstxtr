# What CRAN runs. All test files together take 36 to 49 minutes in one process,
# far more than CRAN accepts (#166). So CRAN runs the files listed here, about
# three minutes, and each other file starts with skip_on_cran(). The gate and
# every CI job that checks the package, but for t2-ascran, set NOT_CRAN and run
# them all (design/ci.md, "What CRAN runs").

# The files that run on CRAN: together they call each exported function and all
# compiled code but bing_native_contract_info(). Add a file only if it is quick
# and shows what these don't.
cran_core <- c(
  "acquire-batch", "ai-and-license-signals", "ai-vendor-tokens",
  "allowed_by_robots_text", "allowed_by_robots_url", "app-process",
  "binding-google", "binding-yandex", "bounded-profile-conformance",
  "catch-all-mode", "claude-malformed-bytes", "compare-documents-arguments",
  "content-type-header-grammar", "cran-core", "crawler-downgrade",
  "crawler-product-name", "crawler-purpose", "crawler-token-list",
  "crawler-tokens", "engine-contract", "engine-contract-invariants",
  "engine-dispatch", "escape-families", "evidence-schema", "exports",
  "fetch-ranges-fail-closed", "google-body", "http-cache-retry",
  "inspect-user-agents", "long-key-cache", "parse-inventory-edges",
  "print-methods", "product-token-grammar", "projection",
  "reader-limits", "reader-token-model", "redirect-reach",
  "resolve-matcher-profile", "rfc9309-refused-rule",
  "rfc9309-schemeless-target", "robots-capture", "robots-origin-vector",
  "robots_body", "robots_compare_documents", "robots_compare_fetches",
  "robots_parse_text", "robots_validate", "robots_validate_url",
  "sitemap-escaped-whitespace", "sitemap-host", "spec-bing-fields",
  "spec-reader-map", "spec-replay",
  "text-lookup", "time-limits", "unicode-advice", "url-dot-removal",
  "validation-checks", "validator-message-paths", "validator-url-rules",
  "vendor-manifest-check"
)

# These two hold no test, only the entry of a CI job. A run can leave them out.
audit_entries <- c("osv", "security")

test_that("each test file is in CRAN's short set or skipped there", {
  # The names that testthat takes for test files.
  files <- list.files(test_path(), "^test.*[.][Rr]$")
  skipped <- vapply(test_path(files), function(file) {
    first <- parse(file, keep.source = FALSE)[1L]
    identical(first, expression(skip_on_cran()))
  }, NA)
  runs <- sub("^test[-_]?(.*)[.][Rr]$", "\\1", files[!skipped])
  expect_setequal(setdiff(runs, audit_entries), cran_core)
})

test_that("a CI job runs every test file", {
  # Empty outside GitLab CI. The gate fails on any skip "On CRAN" by itself.
  few <- Sys.getenv("CI_JOB_NAME") %in% c("", "t2-ascran")
  expect_true(few || identical(Sys.getenv("NOT_CRAN"), "true"))
})

# --- One look at what only the skipped files test in full ---------------------

test_that("a file is fetched from a server and decided", {
  srv <- local_wire_server(list("/robots.txt" = list(
    body = "User-agent: *\nDisallow: /private\n"
  )))
  urls <- srv$url(c("/private/a", "/open"))
  x <- allowed_by_robots_url(urls, "Googlebot", timeout = 5,
                             fetch_allow_ranges = wire_ranges)
  expect_identical(x$results$allowed, c(FALSE, TRUE))
  expect_length(srv$requests(), 1L)
})

test_that("the AI crawler report tells a named crawler from the others", {
  report <- robots_ai_crawlers_v1(
    "User-agent: *\nDisallow: /\n\nUser-agent: GPTBot\nDisallow: /private\n",
    "/a"
  )$coverage
  report <- report[report$path == "/a", ]
  at <- match(c("GPTBot", "ClaudeBot"), report$token)
  expect_identical(report$url_decision[at], c("allow", "disallow"))
})

test_that("the validator names a body that is no text", {
  gzip <- as.raw(c(0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00))
  expect_true("compressed_body" %in%
                robots_validate_text(gzip)$diagnostics$code)
  html <- robots_validate_text("<!DOCTYPE html>\n<html></html>\n")
  expect_true("html_body" %in% html$diagnostics$code)
})

test_that("the validator reads crawlers and rules as each engine does", {
  codes <- robots_validate_text(paste(
    "User-agent: *", "Disallow: /all", "",
    "User-agent: Googlebott", "Disallow: /a", "Allow: /a", "",
    "User-agent: bingbot", "Disallow: /d\u0119/", "Disallow: /q$",
    "Disallow: /q$", "", sep = "\n"
  ))$diagnostics$code
  expect_true(all(c(
    "user_agent_near_miss", "disallow_tied_by_allow", "duplicate_rule",
    "wildcard_disallows_not_inherited", "bing_rule_raw_non_ascii"
  ) %in% codes))
})
