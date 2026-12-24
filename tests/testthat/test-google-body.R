# The Google body reading (R/google-body.R): the lines, names, values, agent
# tokens and groups Google's parser and matcher take from a robots.txt body,
# and which lines lie inside its 512,000-byte window. A module entry point,
# tested directly (design/test-refactor-spec.md, "Module entry points").

gb_window <- 512000L

# A body over the window, whose fourth line is `Allow: /edge`, ended by
# `ending` and with its last byte at `end`, after a comment that fills the
# space. Without it `Disallow: /` blocks every path.
gb_edge_body <- function(end, ending) {
  head <- charToRaw("User-agent: *\nDisallow: /\n")
  rule <- charToRaw("Allow: /edge")
  # The comment's own line ending is one byte.
  fill <- end - length(head) - length(rule) - 1L
  c(head, as.raw(0x23), rep(as.raw(0x70), fill - 1L), as.raw(0x0a), rule,
    charToRaw(ending), charToRaw("Disallow: /tail\n"))
}

gb_read <- function(text, ...) {
  body <- if (is.raw(text)) text else charToRaw(text)
  google_body_reading(body, ...)
}

gb_text <- function(lines) vapply(lines, rawToChar, "")

test_that("LF, CR LF and a lone CR each end a line", {
  body <- charToRaw("a\nb\r\nc\rd\n\r\n\r\re")
  reading <- gb_read(body)
  expect_identical(gb_text(google_body_split(body, reading$lines)),
                   c("a", "b", "c", "d", "", "", "", "e"))
  expect_identical(reading$lines$first_byte,
                   c(1L, 3L, 6L, 8L, 10L, 12L, 13L, 14L))
  expect_identical(reading$lines$last_byte,
                   c(1L, 3L, 6L, 8L, 9L, 11L, 12L, 14L))
  # Google's own parser numbers the lines alike.
  expect_identical(reading$parsed$line, 1:8)
})

test_that("a final line ending starts no line, and no bytes are no lines", {
  expect_identical(nrow(gb_read("a\n")$lines), 1L)
  expect_identical(nrow(gb_read("a\n")$parsed), 1L)
  expect_identical(nrow(gb_read("a")$lines), 1L)
  empty <- gb_read(raw())
  expect_identical(nrow(empty$lines), 0L)
  expect_identical(nrow(empty$parsed), 0L)
  expect_identical(vapply(empty$groups, nrow, 0L),
                   c(groups = 0L, agents = 0L, rules = 0L))
})

test_that("Google reads a line that ends by byte 512,000, whatever ends it", {
  for (ending in c("\n", "\r\n", "\r")) {
    for (end in gb_window + -2:2) {
      read <- end <= gb_window
      body <- gb_edge_body(end, ending)
      label <- sprintf("%s ending at %d", encodeString(ending), end)

      whole <- gb_read(body, all = TRUE)
      expect_identical(whole$lines$last_byte[[4L]], end, label = label)
      expect_identical(whole$lines$inside, c(TRUE, TRUE, TRUE, read, FALSE),
                       label = label)

      # By default only the lines Google reads.
      seen <- gb_read(body)
      expect_identical(nrow(seen$lines), if (read) 4L else 3L, label = label)
      expect_true(all(seen$lines$inside), label = label)
      expect_identical(seen$groups$rules$line, if (read) c(2L, 4L) else 2L,
                       label = label)
      expect_identical(seen$bytes, google_body_window(body), label = label)
      expect_lte(length(seen$bytes), gb_window)

      # The matcher's winning rule says the same.
      found <- robots_evaluate_text_v1(body, "https://example.com/edge",
                                       "Foo", "google", "google")$results
      expect_identical(found$matched_line, if (read) 4L else 2L,
                       label = label)
    }
  }
})

test_that("a body of up to 512,000 bytes is read whole, its last line too", {
  body <- c(rep(as.raw(0x0a), gb_window - 12L), charToRaw("Allow: /edge"))
  expect_length(body, gb_window)
  expect_identical(google_body_window(body), body)
  expect_true(all(gb_read(body)$lines$inside))
  # One byte more, and the unfinished last line is past the window.
  longer <- c(body, charToRaw("s"))
  expect_identical(google_body_window(longer), body[seq_len(gb_window - 12L)])
  expect_identical(sum(!gb_read(longer, all = TRUE)$lines$inside), 1L)
})

test_that("a first line longer than the window leaves nothing to read", {
  body <- c(charToRaw("Disallow: /"), rep(as.raw(0x61), gb_window))
  expect_identical(google_body_window(body), raw())
  expect_identical(nrow(gb_read(body)$lines), 0L)
  expect_false(gb_read(body, all = TRUE)$lines$inside)
})

test_that("a value is what the parser keeps of the line", {
  value <- function(line, first = FALSE, missing_colon = FALSE) {
    google_body_value(line, first, missing_colon)
  }
  nul <- as.raw(0x00)
  allow <- charToRaw("Allow: /a")
  expect_identical(value(allow), charToRaw("/a"))
  # A `#` or a NUL ends it, and blanks around it go.
  expect_identical(value(charToRaw("Allow :\t /a b \f# c")),
                   charToRaw("/a b"))
  expect_identical(value(c(allow, nul, charToRaw("b"))), charToRaw("/a"))
  expect_identical(value(charToRaw("Allow: #/a")), raw())
  # With no colon the first blank parts name and value.
  expect_identical(value(charToRaw(" Allow /a b"), missing_colon = TRUE),
                   charToRaw("/a b"))
  # Bytes over 0x7F are kept as written; only the parser escapes them.
  expect_identical(value(c(allow, as.raw(c(0xc3, 0xa9)))),
                   as.raw(c(0x2f, 0x61, 0xc3, 0xa9)))
  expect_identical(gb_read("Allow: /\u00e9")$parsed$value, "/%C3%A9")
})

test_that("a byte-order mark, or the start of one, is skipped on line 1", {
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  agent <- charToRaw("User-agent: Foo")
  for (kept in 0:3) {
    line <- c(bom[seq_len(kept)], agent)
    expect_identical(google_body_name(line, TRUE, FALSE),
                     charToRaw("User-agent"))
    expect_identical(gb_read(line)$groups$agents$token, "Foo")
  }
  marked <- c(charToRaw("\n"), bom, agent)
  expect_identical(google_body_name(c(bom, agent), FALSE, FALSE),
                   c(bom, charToRaw("User-agent")))
  expect_identical(nrow(gb_read(marked)$groups$agents), 0L)
})

test_that("an overlong line keeps its first 16,663 bytes", {
  line <- c(charToRaw("Allow: /"), rep(as.raw(0x61), 20000L))
  kept <- google_body_value(line, FALSE, FALSE)
  expect_length(kept, 16663L - 7L)
  reading <- gb_read(c(charToRaw("User-agent: *\n"), line))
  expect_identical(reading$groups$rules$value, rawToChar(kept))
  expect_true(reading$parsed$line_too_long[[2L]])
  # The mark on line 1 is not counted.
  marked <- c(as.raw(c(0xef, 0xbb, 0xbf)), line)
  expect_identical(google_body_value(marked, TRUE, FALSE), kept)
})

test_that("an agent token is the leading run of letters, `_` and `-`", {
  values <- c("Foo", "Foo-Bar_x", "Foo/1.0", "Foo Bar", "1bot", "", "*",
              "* x", "*x", "**", "F\u00f6o")
  tokens <- c("Foo", "Foo-Bar_x", "Foo", "Foo", "", "", "*", "*", "", "", "F")
  expect_identical(google_body_agent_tokens(values), tokens)
  expect_identical(google_body_agent_tokens(lapply(values, charToRaw)),
                   tokens)
  # As the groups carry them: whole, cut, or the `*` group.
  agents <- gb_read(paste0("User-agent: ", values[1:9], "\n",
                           collapse = ""))$groups$agents
  expect_identical(agents$global, tokens[1:9] == "*")
  expect_identical(agents$token, ifelse(agents$global, "", tokens[1:9]))
  expect_identical(agents$key, c("foo", "foo-bar_x", "foo", "foo", "", "",
                                 "", "", ""))
  expect_identical(agents$cut, c(FALSE, FALSE, TRUE, TRUE, TRUE, FALSE,
                                 FALSE, FALSE, TRUE))
})

test_that("a rule closes a run of User-agent lines, and nothing else does", {
  groups <- gb_read(paste(
    "Disallow: /lost", "User-agent: Foo", "Sitemap: https://example.com/s",
    "Crawl-delay: 5", "", "User-agent: *", "Disallow: /a*", "Allow:",
    "Unknown: x", "Allow: **", "User-agent: Bar", "User-agent: Baz",
    sep = "\n"
  ))$groups
  expect_identical(groups$groups, data.frame(
    group = 1:2, first_line = c(2L, 11L), global = c(TRUE, FALSE)
  ))
  expect_identical(groups$agents$line, c(2L, 6L, 11L, 12L))
  expect_identical(groups$agents$group, c(1L, 1L, 2L, 2L))
  # A rule before the first User-agent line is in no group.
  expect_identical(groups$rules$line, c(7L, 8L, 10L))
  expect_identical(groups$rules$group, c(1L, 1L, 1L))
  expect_identical(groups$rules$value, c("/a*", "", "**"))
  expect_identical(groups$rules$empty, c(FALSE, TRUE, FALSE))
  # Rules that match the same paths share a key.
  expect_identical(groups$rules$key, c("disallow /a", NA, "allow /"))
})
