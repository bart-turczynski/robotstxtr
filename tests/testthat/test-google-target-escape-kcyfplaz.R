# The opt-in Google target escape, `escape_high_bytes` (ROBO-kcyfplaz;
# design/adr/0003-url-readings-and-step-layer.md section 3;
# design/target-encoding-matrix.md, "Proposal for the maintainer").
#
# The body and the row ids are the local matrix's (target-encoding-matrix.md,
# "The local matrix"), on example.com. google/robotstxt escapes each rule
# byte at or above 0x80 as upper-case %HH (MaybeEscapePattern) and reads the
# target as given, so a raw non-ASCII target never matches a non-ASCII rule;
# its escaped spelling does.

ge_body <- paste0(
  "User-agent: *\n",
  "Disallow: /r/café\n",
  "Disallow: /e/caf%C3%A9\n",
  "Disallow: /c/café\n",
  "Disallow: /y/кат\n",
  "Disallow: /j/路\n",
  "Disallow: /h/a%3Cb\n",
  "Disallow: /l/a%3cb\n",
  "Disallow: /s/a%2Fb\n",
  "Disallow: /p/a/b\n",
  "Disallow: /t/~joe\n",
  "Disallow: /u/%7Ejoe\n",
  "Disallow: /w/a%20b\n",
  "Disallow: /v/a b\n",
  "Disallow: /k/\n",
  "Disallow: /d/a%252eb\n",
  "Disallow: /b/a/\n",
  "Disallow: /B/a\\b\n",
  "Disallow: /q?k=a%20b\n",
  "Disallow: /q?a='x'\n",
  "Disallow: /q?n=caf%C3%A9\n"
)

ge_url <- function(path) paste0("https://example.com", path)

# The raw rows the proposal names, and the upper-case escaped spelling each
# decides as (`line` is the rule that disallows the escaped spelling).
ge_raw <- data.frame(
  id = c("r1", "r2", "c1", "y1", "j1", "q3"),
  raw = c(
    "/r/café", "/e/café", "/c/café",
    "/y/кат", "/j/路", "/q?n=café"
  ),
  escaped = c(
    "/r/caf%C3%A9", "/e/caf%C3%A9", "/c/cafe%CC%81",
    "/y/%D0%BA%D0%B0%D1%82", "/j/%E8%B7%AF", "/q?n=caf%C3%A9"
  ),
  line = c(2L, 3L, 4L, 5L, 6L, 21L),
  stringsAsFactors = FALSE
)

ge_google <- function(url, ...) {
  robots_evaluate_text_v1(
    ge_body, url, "Googlebot", "google", "google", ...
  )$results
}

ge_decision <- function(rows) {
  ifelse(
    rows$url_decision == "disallow",
    paste0("D:", rows$matched_line),
    "A"
  )
}

# ---- Pins of the default reading (no recipe) ---------------------------------

test_that("raw non-ASCII targets match no non-ASCII rule by default", {
  rows <- ge_google(ge_url(ge_raw$raw))
  expect_identical(ge_decision(rows), rep("A", nrow(ge_raw)))
  # The default reading leaves the raw bytes and says why the URL is not a
  # valid RFC 3986 URI.
  expect_identical(rows$matcher_url, ge_url(ge_raw$raw))
  expect_identical(
    rows$url_preprocessing_note,
    rep("not a valid RFC 3986 URI: raw non-ASCII", nrow(ge_raw))
  )
})

test_that("the upper-case escaped spellings match the non-ASCII rules", {
  rows <- ge_google(ge_url(ge_raw$escaped))
  expect_identical(ge_decision(rows), paste0("D:", ge_raw$line))
  expect_identical(rows$matcher_url, ge_url(ge_raw$escaped))
  expect_identical(rows$url_preprocessing_note, rep(NA_character_, 6L))
})

test_that("c3, i1, w3, r5 and h1 decide as the matrix records by default", {
  i1 <- rawToChar(c(charToRaw(ge_url("/r/caf")), as.raw(0xe9)))
  urls <- c(
    ge_url("/c/café"), i1, ge_url("/v/a b"), ge_url("/r/caf%c3%a9"),
    ge_url("/h/a%3cb")
  )
  rows <- ge_google(urls)
  expect_identical(ge_decision(rows), c("A", "A", "D:14", "A", "A"))
  expect_identical(rows$matcher_url, urls)
})

test_that("neither v1 facade takes a URL step list yet", {
  expect_false("url_steps" %in% names(formals(robots_evaluate_text_v1)))
  expect_false("url_steps" %in% names(formals(robots_evaluate_url_v1)))
})
