# ROBO-zaiepmdx: an escaped `%2E` that is a whole path segment, as in
# `/a/%2E/b`. rule_escaped_unreserved reports each escape once; the sentence
# that URL parsers remove such a segment is added only where the segment is
# bounded as rule_dot_segment bounds a literal dot (ROBO-rnjfbhvn). These pins
# hold the messages as they stood before that sentence.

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

# A whole bounded segment: `/`, the escape, then `/`, `?` or a final `$`.
ez_bounded <- c(
  "/a/%2E/b", "/a/%2E%2E/b", "/a/.%2E/b", "/a/%2E?q=x", "/a/%2E$",
  "/a/.%2E$", "/a/%2E.$"
)

# An escaped `%2E` with no whole bounded segment: an unbounded end, a letter
# after it, a part of a longer segment, a `*` or `?` before it, a value not
# led by `/`, or a three-dot run.
ez_silent <- c(
  "/a/%2E", "/a/%2Ex/", "/a%2E/b", "/%2E%2E%2E/", "/*/%2E/b", "/?q=/%2E/b",
  "*/%2E/b", "a/%2E/b"
)

test_that("ROBO-zaiepmdx: a bounded escaped dot segment keeps one row", {
  for (directive in c("Allow", "Disallow")) {
    for (value in ez_bounded) {
      found <- ez_rows(directive, value)
      label <- paste(directive, value)
      expect_identical(nrow(found), 1L, label = label)
      expect_identical(found$line, 2L, label = label)
      expect_identical(found$severity, "warning", label = label)
      expect_identical(found$message, ez_single("%2E", "."), label = label)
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
      paste0(
        "These escapes stand for unreserved characters: '%2E' for '.', ",
        "'%7E' for '~'. Google matches each only against the same escape in ",
        "the URL, never against the character, though RFC 9309 section ",
        "2.2.2 decodes them."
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
    ez_single("%2E", ".")
  )
  # The helper sees the raw lower-case escape.
  found <- rule_escaped_unreserved_diagnostic("/a/%2e/b")
  expect_identical(found$message, ez_single("%2e", "."))
  expect_null(rule_escaped_unreserved_diagnostic(""))
})

# The line buffer keeps 16,663 bytes of a line, counting `Disallow: `. With the
# fill of 16,647 bytes the value's last byte is the segment's closing `/`; with
# 16,648 it is the `E`.
ez_cut <- function(fill) {
  robots_validate_text(paste0(
    "User-agent: *\nDisallow: /", strrep("a", fill), "/%2E/b\n"
  ))
}

test_that("ROBO-zaiepmdx: the line buffer bounds the check", {
  bounded <- ez_cut(16647L)
  expect_identical(bounded$diagnostics$code,
                   c("line_too_long", "rule_escaped_unreserved"))
  expect_identical(
    bounded$diagnostics$message[2L], ez_single("%2E", ".")
  )
  unbounded <- ez_cut(16648L)
  expect_identical(unbounded$diagnostics$code,
                   c("line_too_long", "rule_escaped_unreserved"))
  expect_identical(
    unbounded$diagnostics$message[2L], ez_single("%2E", ".")
  )
})

test_that("ROBO-zaiepmdx: a NUL cuts the value before the check", {
  after <- robots_validate_text(c(
    charToRaw("User-agent: *\nDisallow: /%2E"), as.raw(0),
    charToRaw("/b\n")
  ))
  expect_identical(
    after$diagnostics$code,
    c("nul_byte", "rule_cut_by_nul", "rule_escaped_unreserved")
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
    c("nul_byte", "rule_cut_by_nul", "rule_escaped_unreserved")
  )
  expect_identical(
    inside$diagnostics$message[3L], ez_single("%2E", ".")
  )
})

test_that("ROBO-zaiepmdx: a raw byte the parser escapes leaves the check", {
  before <- as.raw(c(
    charToRaw("User-agent: *\nDisallow: /"), 0xe9, charToRaw("/%2E/b\n")
  ))
  x <- robots_validate_text(before)
  expect_identical(x$diagnostics$code,
                   c("invalid_utf8", "rule_escaped_unreserved"))
  expect_identical(x$diagnostics$message[2L], ez_single("%2E", "."))
  inside <- as.raw(c(
    charToRaw("User-agent: *\nDisallow: /a/%2E"), 0xe9, charToRaw("/b\n")
  ))
  y <- robots_validate_text(inside)
  expect_identical(y$diagnostics$code,
                   c("invalid_utf8", "rule_escaped_unreserved"))
  expect_identical(y$diagnostics$message[2L], ez_single("%2E", "."))
})
