# The v1 evidence frame: one schema for empty, supplied and fetched evidence,
# with the values that differ between them kept apart. The column types are in
# test-fetch-http-contract.R. check_evidence_v1(), the check both builders end
# with, is called directly on malformed frames, which no public call can make
# (design/test-refactor-spec.md, "Internal `:::` calls").

es_fetched <- function() {
  local_fake_ssrfr(fake_router(list(
    "http://a/robots.txt" = fake_moved("/r"),
    "http://a/r" = fake_page("user-agent: *\ndisallow: /\u017c\n"),
    "http://b/robots.txt" = fake_page(raw(0)),
    "http://c/robots.txt" = fake_page("", 404L),
    "http://d/robots.txt" = function(req) fake_failure("timeout")
  ))$handler)
  robots_evaluate_url_v1(
    c("http://a/", "http://b/", "http://c/", "http://a/2", "http://d/"),
    "bot", "google", "google"
  )$evidence
}

es_supplied <- function(body) {
  robots_evaluate_text_v1(body, "http://a/", "bot", "google",
                          "google")$evidence
}

test_that("empty, supplied and fetched evidence share one plain frame", {
  fetched <- es_fetched()
  empty <- robots_evaluate_url_v1("bad", "bot", "google", "google")$evidence
  supplied <- es_supplied("user-agent: *\n")
  for (frame in list(empty, supplied, fetched)) {
    expect_named(frame, names(fetched))
    expect_identical(vapply(frame, typeof, character(1L)),
                     vapply(fetched, typeof, character(1L)))
    expect_s3_class(frame, "data.frame", exact = TRUE)
    expect_setequal(names(attributes(frame)), c("names", "class", "row.names"))
    expect_identical(attr(frame, "row.names"), seq_len(nrow(frame)))
  }
  expect_identical(c(nrow(empty), nrow(supplied), nrow(fetched)), c(0L, 1L, 4L))
})

test_that("list columns tell an absent value from an empty one", {
  fetched <- es_fetched()
  expect_identical(fetched$requested_url,
                   sprintf("http://%s/robots.txt", c("a", "b", "c", "d")))
  text <- charToRaw("user-agent: *\ndisallow: /\u017c\n")
  expect_identical(fetched$body, list(text, raw(0), NULL, NULL))
  expect_identical(fetched$body_present, c(TRUE, TRUE, FALSE, FALSE))
  hop <- list(from_url = "http://a/robots.txt", status = 301L,
              location_target = "http://a/r")
  expect_identical(fetched$redirect_hops,
                   list(list(hop), list(), list(), list()))
  # No range listed is not the same as no fetch.
  expect_identical(fetched$fetch_allow_ranges, rep(list(character()), 4L))
  expect_identical(es_supplied("")$fetch_allow_ranges, list(NA_character_))
  expect_identical(es_supplied("")$body, list(raw(0)))
  expect_identical(es_supplied(text)$body, list(text))
  expect_identical(es_supplied(text)$redirect_hops, list(list()))
})

test_that("supplied evidence has a typed NA for every fetch setting", {
  e <- es_supplied("user-agent: *\n")
  settings <- list(
    http_user_agent = NA_character_, acquisition_timeout_seconds = NA_real_,
    acquisition_connect_timeout_seconds = NA_real_,
    acquisition_max_bytes = NA_integer_, redirect_limit = NA_integer_,
    safety_level = NA_character_, https_downgrade_guard = NA
  )
  expect_identical(as.list(e)[names(settings)], settings)
})

test_that("a frame that breaks the schema is refused, never repaired", {
  good <- es_fetched()
  expect_identical(check_evidence_v1(good), good)
  expect_identical(check_evidence_v1(rev(good)), good)

  refused <- function(frame, detail) {
    expect_error(check_evidence_v1(frame), detail, fixed = TRUE,
                 class = "robotstxtr_evidence_invariant")
  }
  for (column in c("https_downgrade_guard", "safety_level", "body")) {
    refused(good[names(good) != column], "missing")
  }
  extra <- good
  extra$note <- "x"
  refused(extra, "unknown")
  renamed <- good
  names(renamed)[names(renamed) == "https_downgrade_guard"] <- "safety_level"
  refused(renamed, "duplicated")
  typed <- good
  typed$redirect_limit <- as.double(typed$redirect_limit)
  refused(typed, "type")
  typed <- good
  typed$https_downgrade_guard <- NA_character_
  refused(typed, "type")
  short <- unclass(good)
  short$body <- short$body[-1L]
  refused(structure(short, class = "data.frame"), "length")
  refused(short, "not a data frame")
})

test_that("a supplied body past the integer range keeps its byte counts", {
  # raw(2^31) in a public call would show it, at two gigabytes.
  big <- es_supplied("")
  big$observed_bytes <- big$stored_bytes <- 2^31
  expect_identical(check_evidence_v1(big), big)
})
