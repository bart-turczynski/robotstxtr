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

# Both v1 facades now take `url_steps` (ROBO-kcyfplaz), NULL by default: the
# pins above are the default path, which it leaves unchanged.
test_that("both v1 facades take a URL step list, NULL by default", {
  expect_null(formals(robots_evaluate_text_v1)$url_steps)
  expect_null(formals(robots_evaluate_url_v1)$url_steps)
  expect_true("url_steps" %in% names(formals(robots_evaluate_text_v1)))
  expect_true("url_steps" %in% names(formals(robots_evaluate_url_v1)))
})

# ---- escape_high_bytes -------------------------------------------------------

ge_label <- "raw bytes at or above 0x80 escaped as upper-case %HH"

test_that("raw targets decide as their upper-case escaped spellings", {
  for (steps in list("escape_high_bytes",
                     c("remove_dot_segments", "escape_high_bytes"))) {
    raw <- ge_google(ge_url(ge_raw$raw), url_steps = steps)
    escaped <- ge_google(ge_url(ge_raw$escaped))
    expect_identical(ge_decision(raw), paste0("D:", ge_raw$line))
    expect_identical(ge_decision(raw), ge_decision(escaped))
    expect_identical(raw$matcher_url, ge_url(ge_raw$escaped))
    expect_identical(raw$url, ge_url(ge_raw$raw))
  }
})

test_that("c3 and i1 are rewritten and stay allowed", {
  i1 <- rawToChar(c(charToRaw(ge_url("/r/caf")), as.raw(0xe9)))
  rows <- ge_google(c(ge_url("/c/café"), i1),
                    url_steps = "escape_high_bytes")
  expect_identical(rows$matcher_url, ge_url(c("/c/caf%C3%A9", "/r/caf%E9")))
  expect_identical(ge_decision(rows), c("A", "A"))
})

test_that("the escape leaves a raw space, escapes and their case alone", {
  urls <- ge_url(c(
    "/v/a b", "/r/caf%c3%a9", "/h/a%3cb", "/s/a%2Fb", "/s/a%2fb",
    "/u/%7Ejoe", "/u/%7ejoe", "/q?k=a b&x=%zz%", "/t/~joe"
  ))
  rows <- ge_google(urls, url_steps = "escape_high_bytes")
  expect_identical(rows$matcher_url, urls)
  # w3 stays raw and keeps its decision.
  expect_identical(ge_decision(rows)[[1L]], "D:14")
  expect_false(any(grepl(ge_label, rows$url_preprocessing_note, fixed = TRUE)))
})

test_that("the escape touches the path and query only", {
  url <- "https://bücher.example/r/café?n=café#café"
  row <- ge_google(url, url_steps = "escape_high_bytes")
  expect_identical(
    row$matcher_url,
    "https://bücher.example/r/caf%C3%A9?n=caf%C3%A9#café"
  )
  # Userinfo and a URL with no authority: the bytes before the first `/`
  # stay as given.
  rows <- ge_google(
    c("https://é@example.com/é", "bücher.example/é",
      "café"),
    url_steps = "escape_high_bytes"
  )
  expect_identical(
    rows$matcher_url,
    c("https://é@example.com/%C3%A9", "bücher.example/%C3%A9",
      "café")
  )
})

test_that("the escape's label follows the validity note of the input", {
  row <- ge_google(ge_url("/r/./café"),
                   url_steps = c("escape_high_bytes", "remove_dot_segments"))
  expect_identical(row$matcher_url, ge_url("/r/caf%C3%A9"))
  expect_identical(
    row$url_preprocessing_note,
    paste0(
      "not a valid RFC 3986 URI: raw non-ASCII; ",
      "dot segments removed as given; ", ge_label, "; ",
      "custom url_steps recipe, not a measured reader surface: ",
      "remove_dot_segments, escape_high_bytes"
    )
  )
  alone <- ge_google(ge_url("/r/café"), url_steps = "escape_high_bytes")
  expect_identical(
    alone$url_preprocessing_note,
    paste0(
      ge_label, "; custom url_steps recipe, not a measured reader surface: ",
      "escape_high_bytes"
    )
  )
})

test_that("a latin1 URL is escaped as its UTF-8 twin, the bytes matched", {
  latin <- ge_url("/r/caf\xe9")
  Encoding(latin) <- "latin1"
  rows <- ge_google(c(latin, ge_url("/r/café")),
                    url_steps = "escape_high_bytes")
  expect_identical(rows$matcher_url, rep(ge_url("/r/caf%C3%A9"), 2L))
  expect_identical(ge_decision(rows), c("D:2", "D:2"))
})

test_that("NA and empty URLs pass with no note", {
  rows <- ge_google(c(NA_character_, ""), url_steps = "escape_high_bytes")
  expect_identical(rows$matcher_url, c(NA_character_, ""))
  expect_identical(rows$url_preprocessing_note, c(NA_character_, NA))
})

test_that("a URL over the disagreement cap is still escaped", {
  long <- ge_url(paste0(
    "/r/", strrep("a", url_disagreement_max_bytes_v1()), "é"
  ))
  row <- ge_google(long, url_steps = "escape_high_bytes")
  expect_identical(
    row$matcher_url,
    ge_url(paste0(
      "/r/", strrep("a", url_disagreement_max_bytes_v1()), "%C3%A9"
    ))
  )
})

test_that("the escape is one pass over the bytes", {
  path <- function(n) charToRaw(ge_url(paste0("/", strrep("éa", n))))
  small <- path(25000L)
  large <- path(200000L)
  expect_length(escape_high_bytes_v1(small), length(small) + 4L * 25000L)
  skip_timing_tier()
  expect_linear_time(
    function() escape_high_bytes_v1(small),
    function() escape_high_bytes_v1(large),
    "escape_high_bytes_v1"
  )
})

test_that("escape_high_bytes writes upper-case hex for every high byte", {
  bytes <- c(charToRaw("http://h/"), as.raw(0x80:0xff))
  out <- rawToChar(escape_high_bytes_v1(bytes))
  hex <- chartr("abcdef", "ABCDEF", as.character(as.raw(0x80:0xff)))
  expect_identical(out, paste0("http://h/", paste0("%", hex, collapse = "")))
  ascii <- c(charToRaw("http://h/"), as.raw(0x01:0x7f))
  ascii <- ascii[ascii != as.raw(0x23)]
  expect_identical(escape_high_bytes_v1(ascii), ascii)
})
