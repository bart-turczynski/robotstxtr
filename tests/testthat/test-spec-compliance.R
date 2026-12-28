# Layer 1: tests/spec/compliance.jsonl, validated against tests/spec/
# schema.json and run through the public entry points under every engine
# each case names (design/test-refactor-spec.md section 4, Layer 1).

skip_on_cran()

skip_if_not_installed("jsonlite")

spec_schema <- spec_read_json(file.path(spec_dir(), "schema.json"))
spec_cases <- spec_read_cases()

test_that("every case line is valid against schema.json", {
  errors <- unlist(lapply(spec_cases, function(case) {
    found <- spec_validate(case, spec_schema)
    if (length(found) > 0L) paste0(case$id, ": ", found) else character()
  }))
  expect_identical(errors, character())
  shape <- unlist(lapply(spec_cases, spec_case_shape_errors))
  expect_identical(shape, character())
})

test_that("case ids are unique", {
  ids <- vapply(spec_cases, function(case) case$id, character(1L))
  expect_identical(ids[duplicated(ids)], character())
})

test_that("the validator rejects malformed cases", {
  good <- spec_cases[[1L]]
  unknown_kind <- good
  unknown_kind$kind <- "matcher"
  expect_match(spec_validate(unknown_kind, spec_schema), "kind: not in enum")

  both_bodies <- good
  both_bodies$body_gen <- list(pad_to = 10L)
  expect_match(
    spec_validate(both_bodies, spec_schema),
    "matches 2 of the oneOf branches"
  )

  no_body <- good
  no_body$body_hex <- NULL
  expect_match(
    spec_validate(no_body, spec_schema), "matches 0 of the oneOf branches"
  )

  odd_engine <- good
  odd_engine$expect$duckduckgo <- good$expect[[1L]]
  expect_match(
    spec_validate(odd_engine, spec_schema), "unknown property 'duckduckgo'"
  )

  bad_decision <- good
  bad_decision$expect[[1L]]$decision <- "maybe"
  expect_match(spec_validate(bad_decision, spec_schema), "matches 0 of")

  bad_family <- good
  bad_family$families <- list(16L)
  expect_match(spec_validate(bad_family, spec_schema), "above maximum")

  bad_status <- good
  bad_status$http_status <- 99L
  expect_match(spec_validate(bad_status, spec_schema), "below minimum")
})

test_that("max_bytes and http_status are refused where they mean nothing", {
  find_case <- function(id) {
    Filter(function(case) identical(case$id, id), spec_cases)[[1L]]
  }
  supplied <- find_case("google-window-lf-at-512001-supplied")
  fetched <- find_case("yandex-at-512000-fetched")
  cut <- find_case("ceiling-cut-fetched-yandex")
  origin <- find_case("origin-dot-segments-loopback")
  for (case in list(supplied, fetched, cut, origin)) {
    expect_identical(spec_case_shape_errors(case), character())
  }
  shape <- function(case, field, value) {
    case[[field]] <- value
    spec_case_shape_errors(case)
  }

  expect_match(shape(supplied, "max_bytes", 512000L),
               "`max_bytes` is set only on fetched or cut cases")
  expect_match(shape(origin, "max_bytes", 512000L),
               "`max_bytes` is set only on fetched or cut cases")
  expect_match(shape(supplied, "http_status", 404L),
               "`http_status` is set only on fetched cases")
  expect_match(shape(cut, "http_status", 404L),
               "`http_status` is set only on fetched cases")
  expect_match(shape(origin, "http_status", 404L),
               "`http_status` is set only on fetched cases")
  expect_identical(shape(fetched, "http_status", 404L), character())
  expect_match(shape(fetched, "http_status", 304L),
               "a 3xx `http_status` is one the fetcher follows")
  # A bad value is a shape error, not an R error in the size checks.
  bad <- fetched
  bad$max_bytes <- "big"
  bad$http_status <- 1e10
  expect_identical(spec_case_shape_errors(bad), paste0(fetched$id, ": ", c(
    "`max_bytes` is a whole number from 1 to 2097152",
    "`http_status` is a whole number from 200 to 599"
  )))

  # max_bytes moves the ceiling the cut and fetched checks read.
  expect_match(shape(fetched, "max_bytes", 511999L),
               "a fetched body must fit the fetch ceiling")
  expect_identical(shape(fetched, "max_bytes", 512000L), character())
  expect_match(shape(cut, "max_bytes", 600000L),
               "a cut body must exceed the fetch ceiling")
})

test_that("a schema keyword the validator does not implement is an error", {
  schema <- spec_schema
  schema$properties$id$format <- "slug"
  expect_error(
    spec_validate(spec_cases[[1L]], schema), "not implemented.*format"
  )
})

test_that("generated bodies have exactly pad_to bytes, tail last", {
  case <- list(body_gen = list(
    head = "User-agent: *\n", tail = "Disallow: /private\n", pad_to = 512001L
  ))
  body <- spec_body(case)
  expect_length(body, 512001L)
  tail <- charToRaw("Disallow: /private\n")
  expect_identical(body[(512001L - length(tail) + 1L):512001L], tail)
  for (n in c(1L, 2L, 99L, 100L, 101L, 201L)) {
    expect_length(spec_padding(n), n)
  }
})

test_that("every family 1..15 has a case on which two engines disagree", {
  expect_identical(spec_families_without_disagreement(spec_cases), integer())
})

test_that("the disagreement meta-test fails when a family loses its case", {
  dropped <- Filter(function(case) !1L %in% unlist(case$families),
                    spec_cases)
  expect_true(1L %in% spec_families_without_disagreement(dropped))
})

test_that("every kind and every input surface has a case", {
  kinds <- vapply(spec_cases, function(case) case$kind, character(1L))
  expect_setequal(unique(kinds), c(
    "match", "url_escape", "lexical", "size_status", "origin_key",
    "ua_lookalike"
  ))
  inputs <- unlist(lapply(spec_cases, function(case) case$input))
  expect_setequal(unique(inputs), c("supplied", "fetched", "cut"))
  statuses <- unlist(lapply(spec_cases, function(case) case$http_status))
  expect_true(all(c(206L, 301L, 404L, 429L, 503L) %in% statuses))
  ceilings <- unlist(lapply(spec_cases, function(case) case$max_bytes))
  expect_true(512000L %in% ceilings)
  engines <- unique(unlist(lapply(spec_cases, function(case) {
    names(case$expect)
  })))
  expect_setequal(engines, spec_engines())
})

test_that("every supplied case matches every engine it names", {
  supplied <- Filter(function(case) !spec_is_fetched(case), spec_cases)
  mismatches <- unlist(lapply(supplied, spec_case_mismatches))
  expect_identical(mismatches, character())
})

test_that("a missing or renamed result column is a mismatch", {
  out <- robots_evaluate_text_v1(
    charToRaw("User-agent: *\nDisallow: /private\n"),
    "https://example.com/private",
    reader = "rfc9309", robots_product_token = "examplebot"
  )
  pinned <- list(decision = "disallow", basis = "rule_disallow")
  either <- list(allowed = list("allow", "disallow"))
  expect_identical(
    spec_expectation_mismatches("[t]", pinned, spec_outcome(out)),
    character()
  )

  renamed <- out
  names(renamed$results)[names(renamed$results) == "reason"] <- "why"
  expect_identical(
    spec_expectation_mismatches("[t]", pinned, spec_outcome(renamed)),
    "[t] basis: expected rule_disallow, got <length 0>"
  )

  dropped <- out
  dropped$results$url_decision <- NULL
  dropped$results$policy_status <- NULL
  expect_identical(
    spec_expectation_mismatches("[t]", either, spec_outcome(dropped)),
    "[t] decision <length 0> is not one of allow, disallow"
  )
})

test_that("every fetched case matches every engine it names", {
  skip_if_not_installed("webfakes")
  server <- spec_local_server()
  fetched <- Filter(spec_is_fetched, spec_cases)
  mismatches <- unlist(lapply(fetched, spec_case_mismatches, server = server))
  expect_identical(mismatches, character())
})
