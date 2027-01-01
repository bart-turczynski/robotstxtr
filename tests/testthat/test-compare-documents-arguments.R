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

# Two documents whose decisions differ, and the comparison of a pair of them.
cd_id_docs <- function(id) {
  docs <- data.frame(order = 1:2)
  docs$document_id <- id
  docs$text <- c("User-agent: *\nDisallow: /a\n", "User-agent: *\nAllow: /a\n")
  docs
}
cd_id_pair <- function(id) {
  pair <- data.frame(row = 1L)
  pair$from_document_id <- id[1L]
  pair$to_document_id <- id[2L]
  pair[c("from_document_id", "to_document_id")]
}
cd_by_id <- function(docs, pairs = NULL) {
  robots_compare_documents(docs, "FooBot", readers = "google", urls = "/a",
                           pairs = pairs, derive_probes = FALSE,
                           levels = c("bytes", "decisions"))
}

cd_with_options <- function(opts, code) {
  old <- options(opts)
  on.exit(options(old))
  force(code)
}

test_that("a pair given by hand compares what the default pair compares", {
  local_no_fetch()
  ids <- list(
    text = c("a", "b"),
    accents = c("caf\u00e9", "cafe"),
    number_like_text = c("1e5", "100000"),
    factor = factor(c("b", "a")),
    whole = c(1L, 100000L),
    whole_doubles = c(1e5, 100001),
    large = c(2^53, 2^53 + 2),
    huge = c(1e22, 1e23),
    negative = c(-1.5, 0),
    decimal = c(0.1, 0.25),
    fifteen_digits_alike = c(1700000000.000001, 1700000000.000002),
    one_bit_apart = c(0.3, 0.1 + 0.2),
    tiny = c(5e-324, 1e-323),
    subnormal = c(1e-310, 2e-310),
    infinite = c(Inf, -Inf)
  )
  for (opts in list(list(), list(OutDec = ","),
                    list(digits = 3L, scipen = -9L),
                    list(OutDec = ",", digits = 22L, scipen = 999L))) {
    cd_with_options(opts, {
      for (name in names(ids)) {
        docs <- cd_id_docs(ids[[name]])
        made <- cd_by_id(docs)
        given <- cd_by_id(docs, cd_id_pair(ids[[name]]))
        expect_identical(given, made, info = name)
        expect_gt(nrow(given$decision_changes), 0L)
      }
    })
  }
})

test_that("a pair may name a number as text, and text as a number", {
  local_no_fetch()
  same <- list(
    list(c(1e5, 2.5), c("100000", "2.5")),
    list(c(0, -1.5), c("0", "-1.5")),
    list(c(1700000000.000001, 1700000000.000002),
         c("1700000000.000001", "1700000000.000002")),
    list(c(0.3, 0.1 + 0.2), c("0.3", "0.30000000000000004")),
    list(c(1e-310, 1e300),
         c(paste0("0.", strrep("0", 309L), "1"), sprintf("%.0f", 1e300)))
  )
  for (opts in list(list(), list(OutDec = ",", digits = 3L, scipen = -9L))) {
    cd_with_options(opts, {
      for (ids in same) {
        for (i in 1:2) {
          docs <- cd_id_docs(ids[[i]])
          expect_identical(cd_by_id(docs, cd_id_pair(ids[[3L - i]])),
                           cd_by_id(docs))
        }
      }
    })
  }
  docs <- cd_id_docs(c("1", "2"))
  expect_identical(cd_by_id(docs, cd_id_pair(factor(1:2))), cd_by_id(docs))
  docs <- cd_id_docs(c("2026-01-01", "2026-01-02"))
  dates <- as.Date(docs$document_id)
  expect_identical(cd_by_id(docs, cd_id_pair(dates)), cd_by_id(docs))
  expect_error(cd_by_id(cd_id_docs(dates)), "neither character nor numeric",
               class = "robotstxtr_invalid_documents")
})

test_that("an id that is only close to a document's is refused", {
  local_no_fetch()
  refused <- function(docs, pair) {
    expect_error(cd_by_id(cd_id_docs(docs), cd_id_pair(pair)),
                 "names a `document_id` not in `documents`",
                 class = "robotstxtr_invalid_pairs")
  }
  a <- 1700000000.000001
  refused(c(1700000000, 2), c(a, 2))
  refused(c("1700000000", "2"), c(a, 2))
  refused(c(a, 2), c("1700000000", "2"))
  refused(c(1.5, 2), c("1,5", "2"))
  refused(c(1, 2), c(NA, 2))
  refused(c("NaN", "2"), c(NaN, 2))
  refused(c("NA", "2"), c(NA_real_, 2))
  # No two numbers are written alike, but a clash would be refused.
  testthat::local_mocked_bindings(cd_number_text = function(x) rep("1", 2L))
  expect_error(cd_by_id(cd_id_docs(c(1, 2)), cd_id_pair(c("1", "2"))),
               "can't be told apart", class = "robotstxtr_invalid_pairs")
})

test_that("bit64 numbers are refused while bit64 is not loaded", {
  skip_if(isNamespaceLoaded("bit64"))
  local_no_fetch()
  # Without bit64, R reads the bits of 4607182418800017408 as the double 1.
  big <- structure(c(1, 2), class = "integer64")
  refused <- function(docs, pairs, argument) {
    expect_error(cd_by_id(docs, pairs), "load bit64 first",
                 class = paste0("robotstxtr_invalid_", argument))
  }
  refused(cd_id_docs(big), NULL, "documents")
  # big[1L] would drop the class.
  pair <- cd_id_pair(c(1, 2))
  pair$from_document_id <- structure(1, class = "integer64")
  refused(cd_id_docs(c(1, 2)), pair, "pairs")
  sets <- cd_id_docs(c("a", "b"))
  sets$comparison_set <- big
  refused(sets, NULL, "documents")
})

test_that("two sets that only print alike stay two sets", {
  local_no_fetch()
  docs <- cd_id_docs(c("a", "b"))
  docs$comparison_set <- as.difftime(c(1700000000.000001, 1700000000.000002),
                                     units = "secs")
  expect_identical(nrow(cd_by_id(docs)$pairs), 0L)
  docs$comparison_set <- docs$comparison_set[c(1L, 1L)]
  expect_identical(nrow(cd_by_id(docs)$pairs), 1L)
})
