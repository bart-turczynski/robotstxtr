# ROBO-zaiepmdx: an escaped `%2E` that is a whole path segment, as in
# `/a/%2E/b`. rule_escaped_unreserved reports each escape once; the sentence
# that URL parsers remove such a segment is added only where the segment is
# bounded as rule_dot_segment bounds a literal dot (ROBO-rnjfbhvn).

ez_rows <- function(directive, value) {
  x <- robots_validate_text(
    paste0("User-agent: *\n", directive, ": ", value, "\n")
  )
  x$diagnostics[x$diagnostics$code == "rule_escaped_unreserved", ,
                drop = FALSE]
}

# rule_escaped_unreserved's message for one escape.
ez_single <- function(escape, char) {
  sprintf(
    paste0(
      "'%s' escapes the unreserved character '%s'. Google matches it only ",
      "against '%s' in the URL, never against '%s', though RFC 9309 ",
      "section 2.2.2 decodes it."
    ),
    escape, char, escape, char
  )
}

# The sentence a bounded escaped dot segment adds to that message.
ez_sentence <- paste0(
  "An escaped '%2E' that is a whole path segment is a dot segment: Chrome, ",
  "Node fetch and curl/libcurl 8.13.0 and later remove it before requesting, ",
  "so they never send it; the v1 evaluators' url_normalization = \"whatwg\" ",
  "removes it too, while their default \"rfc3986\" keeps it."
)

# A whole bounded segment: `/`, the escape, then `/`, `?` or a final `$`.
ez_bounded <- c(
  "/a/%2E/b", "/a/%2E%2E/b", "/a/.%2E/b", "/a/%2E?q=x", "/a/%2E$",
  "/a/.%2E$", "/a/%2E.$"
)

# An escaped `%2E` with no whole bounded segment: an unbounded end, a letter
# after it, a part of a longer segment, a `*` or `?` before it, a value not
# led by `/`, a three-dot run, or a `$` that does not end the value.
ez_silent <- c(
  "/a/%2E", "/a/%2Ex/", "/a%2E/b", "/%2E%2E%2E/", "/*/%2E/b", "/?q=/%2E/b",
  "*/%2E/b", "a/%2E/b", "/a/%2E$x"
)

test_that("ROBO-zaiepmdx: a bounded escaped dot segment keeps one row", {
  for (directive in c("Allow", "Disallow")) {
    for (value in ez_bounded) {
      found <- ez_rows(directive, value)
      label <- paste(directive, value)
      expect_identical(nrow(found), 1L, label = label)
      expect_identical(found$line, 2L, label = label)
      expect_identical(found$severity, "warning", label = label)
      expect_identical(
        found$message, paste(ez_single("%2E", "."), ez_sentence),
        label = label
      )
    }
  }
})

test_that("ROBO-zaiepmdx: an unbounded or partial escaped dot keeps its row", {
  for (directive in c("Allow", "Disallow")) {
    for (value in ez_silent) {
      found <- ez_rows(directive, value)
      label <- paste(directive, value)
      expect_identical(nrow(found), 1L, label = label)
      expect_identical(found$message, ez_single("%2E", "."), label = label)
    }
    found <- ez_rows(directive, "/%7E/%2E")
    expect_identical(
      found$message,
      paste0(
        "These escapes stand for unreserved characters: '%7E' for '~', ",
        "'%2E' for '.'. Google matches each only against the same escape in ",
        "the URL, never against the character, though RFC 9309 section ",
        "2.2.2 decodes them."
      ),
      label = paste(directive, "/%7E/%2E")
    )
  }
})

test_that("ROBO-zaiepmdx: several escapes on a bounded segment list once", {
  for (directive in c("Allow", "Disallow")) {
    found <- ez_rows(directive, "/a/%2E/%7E/")
    expect_identical(nrow(found), 1L, label = directive)
    expect_identical(
      found$message,
      paste(
        paste0(
          "These escapes stand for unreserved characters: '%2E' for '.', ",
          "'%7E' for '~'. Google matches each only against the same escape ",
          "in the URL, never against the character, though RFC 9309 section ",
          "2.2.2 decodes them."
        ),
        ez_sentence
      ),
      label = directive
    )
  }
})

test_that("ROBO-zaiepmdx: a lower-case escape is read as a dot", {
  # The parser upper-cases hex, so the rule reaches the check as '%2E'.
  x <- robots_validate_text("User-agent: *\nDisallow: /a/%2e/b\n")
  expect_identical(
    x$diagnostics$message[x$diagnostics$code == "rule_escaped_unreserved"],
    paste(ez_single("%2E", "."), ez_sentence)
  )
  # The helper sees the raw lower-case escape.
  found <- rule_escaped_unreserved_diagnostic("/a/%2e/b")
  expect_identical(found$message, paste(ez_single("%2e", "."), ez_sentence))
  expect_null(rule_escaped_unreserved_diagnostic(""))
})

test_that("ROBO-zaiepmdx: the scan reads either case and each shape", {
  for (value in c("/a/%2e/b", "/a/%2E%2e/b", "/a/.%2e/b", "/a/%2e.$")) {
    expect_true(rule_escaped_dot_segment(value), label = value)
  }
  for (value in c("/a/%2E%2E%2E/", "/a/%2Ex/", "a/%2E/b", "/a/%2E", "/a/./b")) {
    expect_false(rule_escaped_dot_segment(value), label = value)
  }
})

# The `*` group's own info row, last (ROBO-frmysrfv).
ez_wild <- "wildcard_group_not_obeyed"

test_that("ROBO-zaiepmdx: a literal dot beside an escaped one gets both rows", {
  x <- robots_validate_text("User-agent: *\nDisallow: /a/./%2E/b\n")
  expect_identical(
    x$diagnostics$code,
    c("rule_escaped_unreserved", "rule_dot_segment", ez_wild)
  )
  expect_identical(
    x$diagnostics$message[1L], paste(ez_single("%2E", "."), ez_sentence)
  )
})

# The line buffer keeps 16,663 bytes of a line, counting `Disallow: `. With the
# fill of 16,647 bytes the value's last byte is the segment's closing `/`; with
# 16,648 it is the `E`.
ez_cut <- function(fill) {
  robots_validate_text(
    sprintf("User-agent: *\nDisallow: /%s/%%2E/b\n", strrep("a", fill))
  )
}

test_that("ROBO-zaiepmdx: the line buffer bounds the check", {
  bounded <- ez_cut(16647L)
  expect_identical(bounded$diagnostics$code,
                   c("line_too_long", "rule_escaped_unreserved", ez_wild))
  expect_identical(
    bounded$diagnostics$message[2L], paste(ez_single("%2E", "."), ez_sentence)
  )
  unbounded <- ez_cut(16648L)
  expect_identical(unbounded$diagnostics$code,
                   c("line_too_long", "rule_escaped_unreserved", ez_wild))
  expect_identical(
    unbounded$diagnostics$message[2L], ez_single("%2E", ".")
  )
})

# Best of five runs, as test-dot-segment-rnjfbhvn.R does.
ez_time_value <- function(value) {
  min(vapply(1:5, function(i) {
    system.time(for (k in 1:20) rule_escaped_dot_segment(value))[["elapsed"]]
  }, 0))
}

test_that("ROBO-zaiepmdx: the scan is linear in the value's length", {
  skip_on_cran()
  skip_timing_tier()
  # Near misses at every `/`: an escape with a letter after it, so the scan
  # reads the whole value.
  short <- ez_time_value(strrep("/%2Ea", 1000L))
  long <- ez_time_value(strrep("/%2Ea", 4000L))
  expect_lt(long, 8 * max(short, 0.05))
})

test_that("ROBO-zaiepmdx: a NUL cuts the value before the check", {
  after <- robots_validate_text(c(
    charToRaw("User-agent: *\nDisallow: /%2E"), as.raw(0),
    charToRaw("/b\n")
  ))
  expect_identical(
    after$diagnostics$code,
    c("nul_byte", "rule_cut_by_nul", "rule_escaped_unreserved", ez_wild)
  )
  expect_identical(
    after$diagnostics$message[3L], ez_single("%2E", ".")
  )
  inside <- robots_validate_text(c(
    charToRaw("User-agent: *\nDisallow: /a/%2E/"), as.raw(0),
    charToRaw("b\n")
  ))
  expect_identical(
    inside$diagnostics$code,
    c("nul_byte", "rule_cut_by_nul", "rule_escaped_unreserved", ez_wild)
  )
  expect_identical(
    inside$diagnostics$message[3L], paste(ez_single("%2E", "."), ez_sentence)
  )
})

test_that("ROBO-zaiepmdx: a raw byte the parser escapes leaves the check", {
  before <- as.raw(c(
    charToRaw("User-agent: *\nDisallow: /"), 0xe9, charToRaw("/%2E/b\n")
  ))
  x <- robots_validate_text(before)
  expect_identical(x$diagnostics$code,
                   c("invalid_utf8", "rule_escaped_unreserved", ez_wild))
  expect_identical(
    x$diagnostics$message[2L], paste(ez_single("%2E", "."), ez_sentence)
  )
  inside <- as.raw(c(
    charToRaw("User-agent: *\nDisallow: /a/%2E"), 0xe9, charToRaw("/b\n")
  ))
  y <- robots_validate_text(inside)
  expect_identical(y$diagnostics$code,
                   c("invalid_utf8", "rule_escaped_unreserved", ez_wild))
  expect_identical(y$diagnostics$message[2L], ez_single("%2E", "."))
})
