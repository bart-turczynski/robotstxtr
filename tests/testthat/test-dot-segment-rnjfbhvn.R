# ROBO-rnjfbhvn: an Allow or Disallow pattern with a literal `.` or `..` path
# segment. Most URL handling removes dot segments before a request (RFC 3986
# section 5.2.4), so such a pattern matches only a client that sends the path
# unnormalized. The scan reads the canonical value up to its first `?` and
# stops at its first `*`; a hit is `.` or `..` after a `/`, followed by `/`,
# by `?` or by a `$` that is the value's last byte. One row per rule line.

# The validator's codes for one rule line, after a User-agent line.
ds_codes <- function(type, value) {
  robots_validate_text(
    paste0("User-agent: *\n", type, ": ", value, "\n")
  )$diagnostics$code
}

# Patterns with a bounded dot segment.
ds_hits <- c(
  "/a/./b", "/a/../b", "/a/.$", "/a/..$", "/a/..?q=x", "/./b", "/../b",
  "/a/./"
)

# Patterns that get no rule_dot_segment row, each with the codes it gets
# today, which must not move.
ds_misses <- list(
  "/a/." = character(0),
  "/a/.." = character(0),
  "/a/..foo" = character(0),
  "/file.html" = character(0),
  "/a..b/" = character(0),
  "/a./b" = character(0),
  "/a../b" = character(0),
  "/v1.$" = character(0),
  "/a./b?x" = character(0),
  "/.well-known/" = character(0),
  "/?q=/../z" = "rule_query_parameter_position",
  "/*/../x" = character(0),
  # A `*` lead draws the grammar note (ROBO-ktmnbirm).
  "*/./b" = "rule_star_led_pattern",
  "/a/..$x" = "rule_inner_dollar",
  "/a/%2e/b" = c("rule_escaped_unreserved", "rule_lowercase_escape"),
  "/a/%2E%2E/b" = "rule_escaped_unreserved",
  "a/../b" = "rule_missing_leading_slash"
)

# A `User-agent: *` group with a Disallow draws wildcard_group_not_obeyed on
# line 1 (ROBO-frmysrfv). It follows these values' own codes and precedes
# every other value's.
ds_wild <- "wildcard_group_not_obeyed"
ds_wild_after <- c("/a/..$x", "/a/%2e/b", "/a/%2E%2E/b", "a/../b")
ds_wild_message <- paste0(
  "`User-agent: *` does not stop ChatGPT's page fetches (ChatGPT-User): ",
  "they follow only a group naming `OAI-SearchBot`, and this file has none."
)

ds_message <- paste0(
  "Pattern holds a '.' or '..' path segment. Some URL parsers remove dot ",
  "segments before requesting (RFC 3986 section 5.2.4), so this rule may ",
  "never match."
)

test_that("ROBO-rnjfbhvn: a dot segment in a rule value is one warning row", {
  x <- robots_validate_text("User-agent: *\nDisallow: /a/./b\n")
  expect_identical(x$diagnostics$code, c("rule_dot_segment", ds_wild))
  expect_identical(x$diagnostics$line, c(2L, 1L))
  expect_identical(x$diagnostics$severity, c("warning", "info"))
  expect_identical(x$diagnostics$directive, c("disallow", "user-agent"))
  expect_identical(x$diagnostics$raw_text,
                   c("Disallow: /a/./b", "User-agent: *"))
  expect_identical(x$diagnostics$message, c(ds_message, ds_wild_message))
  expect_identical(x$documents$validation_status, "warning")
})

test_that("ROBO-rnjfbhvn: a bounded dot segment is flagged", {
  for (type in c("Allow", "Disallow")) {
    for (value in ds_hits) {
      expected <- "rule_dot_segment"
      if (type == "Disallow") {
        expected <- c(expected, ds_wild)
      }
      # A Disallow holding `?` also gets the crawl-not-index note
      # (ROBO-jnnnkyat).
      if (type == "Disallow" && value == "/a/..?q=x") {
        expected <- c(expected, "rule_query_crawl_not_index")
      }
      expect_identical(
        ds_codes(type, value), expected,
        label = paste(type, value)
      )
    }
  }
})

test_that("ROBO-rnjfbhvn: other dots keep their codes", {
  for (type in c("Allow", "Disallow")) {
    for (value in names(ds_misses)) {
      expected <- ds_misses[[value]]
      if (type == "Disallow") {
        expected <- if (value %in% ds_wild_after) c(expected, ds_wild) else
          c(ds_wild, expected)
      }
      # A Disallow `P/` alone blocks `P/` and leaves `P` allowed
      # (ROBO-roypaoox).
      if (type == "Disallow" && value %in% c("/a..b/", "/.well-known/")) {
        expected <- c(expected, "rule_slash_split")
      }
      # A Disallow `P$` alone blocks `P` and not `P?x=1` (ROBO-nzcvlsvk).
      if (type == "Disallow" && value == "/v1.$") {
        expected <- c(expected, "rule_end_anchor_query")
      }
      # A Disallow holding `?` also gets the crawl-not-index note
      # (ROBO-jnnnkyat).
      if (type == "Disallow" && value %in% c("/a./b?x", "/?q=/../z")) {
        expected <- c(expected, "rule_query_crawl_not_index")
      }
      # A `*` Disallow with `/` in its query, which Claude-User reads as
      # `%2F` (ROBO-zhoqyxnx).
      if (type == "Disallow" && value == "/?q=/../z") {
        expected <- append(expected, "query_slash_encoded",
                           after = match(ds_wild, expected))
      }
      expect_identical(
        ds_codes(type, value), expected,
        label = paste(type, value)
      )
    }
  }
})

test_that("ROBO-rnjfbhvn: several dot segments on one line are one row", {
  expect_identical(ds_codes("Disallow", "/a/./b/../c"),
                   c("rule_dot_segment", ds_wild))
})

test_that("ROBO-rnjfbhvn: a NUL or a `#` cuts the value before the check", {
  nul <- c(
    charToRaw("User-agent: *\nDisallow: /a/"), as.raw(0),
    charToRaw("/./b\n")
  )
  expect_identical(
    robots_validate_text(nul)$diagnostics$code,
    c("nul_byte", "rule_cut_by_nul", ds_wild, "rule_slash_split")
  )
  expect_identical(ds_codes("Disallow", "/a#/./b"),
                   c("rule_cut_by_comment", ds_wild))
})

# The parser keeps 16,663 bytes of a line, so a value cut right after `/.`
# has no bound, while one cut right after `/./` keeps its bound.
ds_cut <- function(tail_bytes) {
  pre <- "Disallow: /"
  filler <- strrep("a", 16663L - nchar(pre) - tail_bytes)
  robots_validate_text(
    paste0("User-agent: *\n", pre, filler, "/./b\n")
  )$diagnostics$code
}

test_that("ROBO-rnjfbhvn: the line buffer bounds the check", {
  expect_identical(ds_cut(2L), c("line_too_long", ds_wild))
  expect_identical(ds_cut(3L), c("line_too_long", "rule_dot_segment", ds_wild))
})

test_that("ROBO-rnjfbhvn: a byte the parser escapes leaves the check intact", {
  body <- c(charToRaw("User-agent: *\nDisallow: /a/./b"), as.raw(0xe9),
            charToRaw("\n"))
  expect_identical(
    robots_validate_text(body)$diagnostics$code,
    c("invalid_utf8", "rule_dot_segment", ds_wild)
  )
})

# Best of five runs, so a loaded machine cannot fail the ratio
# (test-cut-note-zqyqbudf.R).
ds_time <- function(body) {
  min(vapply(1:5, function(i) {
    system.time(robots_validate_text(body))[["elapsed"]]
  }, 0))
}

ds_rules <- function(n) {
  paste0(
    "User-agent: *\n",
    paste0("Disallow: /p", seq_len(n), "/./b\n", collapse = "")
  )
}

test_that("ROBO-rnjfbhvn: the check stays linear (ROBO-dbvmxcfw)", {
  skip_on_cran()
  skip_timing_tier()
  small <- ds_time(ds_rules(1000L))
  large <- ds_time(ds_rules(4000L))
  expect_lt(large, 8 * max(small, 0.05))

  # About 16,000 bytes of `/..a`, a near miss at every `/`, so the scan
  # reads the whole value; against a same-length value with no dot.
  dots <- ds_time(paste0("User-agent: *\nDisallow: ", strrep("/..a", 4000L),
                         "\n"))
  plain <- ds_time(paste0("User-agent: *\nDisallow: ", strrep("/aaa", 4000L),
                          "\n"))
  expect_lt(dots, 8 * max(plain, 0.05))
})

# The helper on one value, 20 calls per run so a cost that grows with the
# value's length clears the floor; best of five, as ds_time().
ds_time_value <- function(value) {
  min(vapply(1:5, function(i) {
    system.time(for (k in 1:20) rule_dot_segment_diagnostic(value))[[
      "elapsed"
    ]]
  }, 0))
}

test_that("ROBO-rnjfbhvn: the check is linear in the value's length", {
  skip_on_cran()
  skip_timing_tier()
  # About 4,000 and 16,000 bytes of `/..a`, inside the 16,663-byte buffer.
  short <- ds_time_value(strrep("/..a", 1000L))
  long <- ds_time_value(strrep("/..a", 4000L))
  expect_lt(long, 8 * max(short, 0.05))
})

# The message's claim and the code table's ADR 0002 clause, on google, bing
# and yandex alike, and on rfc9309 since ROBO-tcgppljp: the matchers compare
# the dot segment as written, and the
# v1 default `url_normalization = "rfc3986"` removes it from the URL.
ds_engines <- list(google = "Googlebot", bing = "bingbot", yandex = "Yandex",
                   rfc9309 = "FooBot")
ds_urls <- c("https://example.com/a/./b", "https://example.com/a/b")

test_that("ROBO-rnjfbhvn: a dot-segment rule matches only a raw URL", {
  for (backend in names(ds_engines)) {
    none <- robots_evaluate_text_v1(
      "User-agent: *\nDisallow: /a/./b\n", ds_urls, ds_engines[[backend]],
      backend, backend, url_normalization = "none"
    )$results
    expect_identical(none$url_decision, c("disallow", "allow"), label = backend)
    default <- robots_evaluate_text_v1(
      "User-agent: *\nDisallow: /a/./b\n", ds_urls, ds_engines[[backend]],
      backend, backend
    )$results
    expect_identical(
      default$url_decision, c("allow", "allow"), label = backend
    )
  }
})
