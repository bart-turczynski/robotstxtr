# robots_compare_documents()'s call-level checks (design/
# document-comparison.md section 2): each bad argument or `documents` column
# aborts with its own class before any work, and never fetches.

cd_doc <- function(...) {
  data.frame(document_id = "a", text = "User-agent: *\nDisallow: /x\n", ...,
             stringsAsFactors = FALSE)
}

expect_cd_abort <- function(class, pattern, documents = cd_doc(), ...) {
  expect_error(
    robots_compare_documents(documents, ...),
    pattern, class = paste0("robotstxtr_", class)
  )
}

test_that("each call argument is checked before any work", {
  local_no_fetch()
  expect_error(robots_compare_documents(tokens = "FooBot"), "It is missing",
               class = "robotstxtr_invalid_documents")
  expect_error(robots_compare_documents(cd_doc()), "non-empty character",
               class = "robotstxtr_invalid_tokens")
  expect_cd_abort("invalid_reader", "`readers` must name distinct readers",
                  tokens = "FooBot", readers = c("google", "google"))
  expect_cd_abort("invalid_reader", "`readers` must name distinct readers",
                  tokens = "FooBot", readers = character())
  expect_cd_abort("invalid_urls", "`urls` must be `NULL`", tokens = "FooBot",
                  urls = c("/ok", "relative/path"))
  expect_cd_abort("invalid_urls", "`urls` must be `NULL`", tokens = "FooBot",
                  urls = NA_character_)
  expect_cd_abort("invalid_derive_probes", "`derive_probes` must be a single",
                  tokens = "FooBot", derive_probes = NA)
  for (bad in list(-1, 1.5, "8", c(1, 2), NA_real_)) {
    expect_cd_abort("invalid_max_probes", "`max_probes` must be a single",
                    tokens = "FooBot", max_probes = bad)
  }
  expect_cd_abort("invalid_url_normalization",
                  "`url_normalization` must be `NULL` or one of",
                  tokens = "FooBot", url_normalization = c("a", "b"))
  expect_cd_abort("invalid_levels", "derives probes from the `rules` level",
                  tokens = "FooBot", levels = c("bytes", "decisions"))
  for (bad in list(-1, 2.5, "1", NA_real_)) {
    expect_cd_abort("invalid_max_requests", "`max_requests` must be a single",
                    tokens = "FooBot", max_requests = bad)
  }
})

test_that("the documents frame is read column by column", {
  local_no_fetch()
  bad <- function(documents, pattern) {
    expect_cd_abort("invalid_documents", pattern, documents = documents,
                    tokens = "FooBot", derive_probes = FALSE,
                    levels = c("bytes", "decisions"))
  }
  bad(list(document_id = "a", text = "x"), "It is not a data frame")
  bad(cd_doc(extra = 1, more = 2), "Unknown columns `extra`, `more`")
  bad(data.frame(text = "x"), "It has no `document_id` column")
  bad(data.frame(document_id = TRUE, text = "x"),
      "`document_id` is neither character nor numeric")
  bad(data.frame(document_id = c("a", ""), text = c("x", "y")),
      "`document_id` is missing on row 2")
  bad(data.frame(document_id = c(7, 7), text = c("x", "y")),
      "`document_id` on row 2 repeats an earlier row")
  bad(data.frame(document_id = "a", text = 1), "Column `text` is not character")
  bad(cd_doc(port = "80"), "Column `port` is not numeric")
  bad(cd_doc(order = "first"), "Column `order` is not numeric")
  body <- data.frame(document_id = "a")
  body$body <- "User-agent: *"
  bad(body, "Column `body` is not a list column of raw vectors")
  body$body <- list(1:3)
  bad(body, "Column `body` row 1 is neither a raw vector nor `NULL`")
  bad(data.frame(document_id = c("a", "b"), text = c("x", NA),
                 stringsAsFactors = FALSE), "Row 2 names no source")
  bad(cd_doc(url = "https://example.com/robots.txt"),
      "Row 1 names more than one source")
  set <- cd_doc()
  set$comparison_set <- list(1)
  bad(set, "Column `comparison_set` is not atomic")
})

test_that("factor, all-NA and POSIXct columns are read as their values", {
  local_no_fetch()
  docs <- data.frame(
    document_id = factor(c("a", "b")),
    text = factor(c("User-agent: *\nDisallow: /x\n",
                    "User-agent: *\nDisallow: /y\n")),
    order = as.POSIXct(c("2026-01-01", "2026-01-02"), tz = "UTC"),
    port = NA, scheme = NA
  )
  cmp <- robots_compare_documents(docs, tokens = "FooBot",
                                  derive_probes = FALSE,
                                  levels = c("bytes", "decisions"))
  expect_identical(as.character(cmp$documents$document_id), c("a", "b"))
})
