# Many findings of one kind in one document: the per-line rows, and the one
# summary row that stands for them by default. Sources: the "Many rows of one
# code" section of ?robots_validate_text. The bodies are synthetic copies of
# the shapes that gave reports of hundreds to thousands of rows on
# 2026-12-06: an HTML page, a long list of query rules, prose, a long list of
# versioned crawler names, and many small groups beside a wildcard group.

skip_on_cran()

# Each shape takes `n`, how many times its repeated part is written.
html_shape <- function(n) {
  k <- seq_len(n)
  paste(c(
    "<!DOCTYPE html>", "<html>",
    paste0("<p>paragraph</p>", k),
    paste0("<span style=\"color: c", k, "\">"),
    paste0("<div id", k, ">"),
    "</html>", ""
  ), collapse = "\n")
}

query_shape <- function(n) {
  k <- seq_len(n)
  paste(c(
    "User-agent: *", paste0("Disallow: /list", k, "/*?sort="),
    paste0("Disallow: /dup", k), paste0("Disallow: /dup", k), ""
  ), collapse = "\n")
}

prose_shape <- function(n) {
  k <- seq_len(n)
  paste(c(
    paste0("word", k), paste0("Note ", k, ": some words"), ""
  ), collapse = "\n")
}

agent_shape <- function(n) {
  paste(c(paste0("User-agent: Reader", letters[(seq_len(n) - 1L) %% 26L + 1L],
                 strrep("x", (seq_len(n) - 1L) %/% 26L), "/1.", seq_len(n)),
          "Disallow: /private", ""), collapse = "\n")
}

group_shape <- function(n) {
  name <- paste0("Reader", letters[(seq_len(n) - 1L) %% 26L + 1L],
                 strrep("x", (seq_len(n) - 1L) %/% 26L))
  paste(c(
    "User-agent: *", "Disallow: /search", "",
    paste0("User-agent: ", name, "\nDisallow: /own", seq_len(n),
           "/\nDisallow: /own", seq_len(n), "/\nDisallow: /*?page",
           seq_len(n), "\n")
  ), collapse = "\n")
}

shapes <- list(
  html = html_shape, query = query_shape, prose = prose_shape,
  agents = agent_shape, groups = group_shape
)

# The rows each shape implies at `n`, as (line, severity, code, directive).
# They come from the shape's construction and the rule each code reports
# (?robots_validate_text, "Many rows of one code" and the code table), never
# from a recording. Line 1 is the body's first line; NA is a row about the
# whole document. A row's directive is the lower-cased key of its line: the
# text before the first colon, or before the first space with no colon.
# Codes that report no directive get NA.
implied_rows <- function(line, severity, code, directive) {
  data.frame(line = as.integer(line), severity = severity, code = code,
             directive = directive, stringsAsFactors = FALSE)
}

# The lower-cased key of each line in `line`, read from the body's `lines`.
key_at <- function(lines, line) {
  text <- lines[line]
  key <- ifelse(grepl(":", text, fixed = TRUE), sub(":.*$", "", text),
                sub(" .*$", "", text))
  chartr(paste(LETTERS, collapse = ""), paste(letters, collapse = ""), key)
}

html_rows <- function(n, lines) {
  k <- seq_len(n)
  para <- 2L + k          # `<p>paragraph</p>k`: no colon and no space
  span <- 2L + n + k      # `<span style="color: ck">`: a key with a colon
  div <- 2L + 2L * n + k  # `<div idk>`: a key and a space, no colon
  rbind(
    # The body is an HTML page, and no line sets a rule.
    implied_rows(NA, "warning", "html_body", NA_character_),
    implied_rows(NA, "info", "no_rules", NA_character_),
    # An active line with no colon and no space is no directive. The last
    # line is `</html>`.
    implied_rows(c(2L, para, 3L * n + 3L), "error", "malformed_line",
                 NA_character_),
    # A key the parser does not know: `<!doctype`, `<span style="color`, `<div`.
    implied_rows(c(1L, span, div), "warning", "unknown_directive",
                 key_at(lines, c(1L, span, div))),
    # A key and a space with no colon, which the parser accepts:
    # `<!DOCTYPE html>` and `<div idk>`.
    implied_rows(c(1L, div), "warning", "accepted_missing_colon",
                 key_at(lines, c(1L, div)))
  )
}

query_rows <- function(n, lines) {
  k <- seq_len(n)
  rules <- 1L + k            # `Disallow: /listk/*?sort=`
  first <- 1L + n + k        # `Disallow: /dupk`, its first copy
  second <- 1L + 2L * n + k  # the same rule again
  rbind(
    # The `*` group restricts only some paths, and no group names
    # OAI-SearchBot.
    implied_rows(1L, "info", "wildcard_group_not_obeyed",
                 key_at(lines, 1L)),
    # Each rule ends in `sort=`, and a URL without the value is allowed under
    # every rule: one row for the crawlers, on their first User-agent line.
    implied_rows(1L, "info", "rule_query_parameter_valueless",
                 key_at(lines, 1L)),
    # The first `?` is followed by `sort=`, and no `&` twin covers it.
    implied_rows(rules, "info", "rule_query_parameter_position",
                 key_at(lines, rules)),
    # One row per file, on the first rule with a `?`.
    implied_rows(2L, "info", "rule_query_crawl_not_index", key_at(lines, 2L)),
    # Each second copy repeats the first copy above it.
    implied_rows(second, "info", "duplicate_rule", key_at(lines, second)),
    # `/dup1` is a prefix of `/dup10`, `/dup11` and `/dup12` in the same
    # group: one row. It goes on the first copy of `/dup1`, because each rule
    # reads as the first line of its type and value.
    implied_rows(first[[1L]], "info", "rule_prefix_sibling",
                 key_at(lines, first[[1L]]))
  )
}

prose_rows <- function(n, lines) {
  k <- seq_len(n)
  rbind(
    implied_rows(NA, "info", "no_rules", NA_character_),
    # `wordk`: no colon and no space.
    implied_rows(k, "error", "malformed_line", NA_character_),
    # `Note k: some words`: a key with a colon that the parser does not know.
    implied_rows(n + k, "warning", "unknown_directive",
                 key_at(lines, n + k))
  )
}

agents_rows <- function(n, lines) {
  # `User-agent: ReaderX/1.k`: a version suffix follows the token, so each
  # line gets one info row. The documented info case is a version suffix, and
  # none of its four warning cases applies.
  implied_rows(seq_len(n), "info", "user_agent_cut",
               key_at(lines, seq_len(n)))
}

groups_rows <- function(n, lines) {
  k <- seq_len(n)
  # Block k starts at this line, on its User-agent line; its rules follow.
  block <- 4L + 5L * (k - 1L)
  rbind(
    # The `*` group's `Disallow: /search` restricts some paths, and no group
    # names OAI-SearchBot.
    implied_rows(1L, "info", "wildcard_group_not_obeyed", key_at(lines, 1L)),
    # Each named group has no `Disallow: /search` of its own, so it replaces
    # `*` for its crawlers, and its own Disallows make that a warning. An
    # explicit grant (`Allow: /`, or an empty `Disallow:`) would make it info;
    # this group names none.
    implied_rows(block, "warning", "wildcard_disallows_not_inherited",
                 key_at(lines, block)),
    # `Disallow: /ownk/` blocks `/ownk/` while `/ownk` stays allowed: one row
    # per group, on its first User-agent line.
    implied_rows(block, "info", "rule_slash_split", key_at(lines, block)),
    # The second `Disallow: /ownk/` repeats the first.
    implied_rows(block + 2L, "info", "duplicate_rule",
                 key_at(lines, block + 2L)),
    # `Disallow: /*?pagek` has no `=`, so it is no query-position candidate.
    # Its `?` makes the first such line, line 7.
    implied_rows(block[[1L]] + 3L, "info", "rule_query_crawl_not_index",
                 key_at(lines, block[[1L]] + 3L))
  )
}

implied <- list(
  html = html_rows, query = query_rows, prose = prose_rows,
  agents = agents_rows, groups = groups_rows
)

# Rows sorted by line, code and severity, with no row names. Sorted because
# ?robots_validate_text gives no row order: only the rows are pinned.
sorted_rows <- function(x) {
  x <- x[order(x$line, x$code, x$severity, method = "radix"),
         c("line", "severity", "code", "directive"), drop = FALSE]
  rownames(x) <- NULL
  x
}

test_that("per-line rows of each shape are the rows they imply", {
  for (name in names(shapes)) {
    body <- shapes[[name]](12L)
    lines <- strsplit(body, "\n", fixed = TRUE)[[1L]]
    d <- robots_validate_text(body, per_line = TRUE)$diagnostics
    expect_identical(sorted_rows(d),
                     sorted_rows(implied[[name]](12L, lines)), label = name)
    # raw_text is the body's own line; a row about the whole document has none.
    has_line <- !is.na(d$line)
    expect_identical(d$raw_text[has_line], lines[d$line[has_line]],
                     label = name)
    expect_true(all(is.na(d$raw_text[!has_line])), label = name)
    # Each repeated rule's message names its own earlier line.
    repeats <- d[d$code == "duplicate_rule", ]
    expect_identical(anyDuplicated(repeats$message), 0L, label = name)
    expect_false(anyNA(d$message), label = name)
  }
})

# `n` lines that are no directive, so one malformed_line row each.
bad_lines <- function(n) paste0("word", seq_len(n), "\n", collapse = "")

code_rows <- function(x, code) {
  x$diagnostics[x$diagnostics$code == code, , drop = FALSE]
}

facts <- function(x) {
  x$documents[setdiff(names(x$documents),
                      c("diagnostic_count", "warning_count", "error_count"))]
}

test_that("ten rows of one code stay, eleven become one", {
  ten <- robots_validate_text(bad_lines(10L))
  expect_identical(ten, robots_validate_text(bad_lines(10L), per_line = TRUE))
  expect_identical(nrow(code_rows(ten, "malformed_line")), 10L)

  one <- code_rows(robots_validate_text(bad_lines(11L)), "malformed_line")
  expect_identical(nrow(one), 1L)
  expect_identical(one$line, 1L)
  expect_identical(one$raw_text, "word1")
  # A second code after the dropped rows: the row names still run from 1.
  x <- robots_validate_text(paste0(bad_lines(11L), "Sitemap:\n"))
  expect_gt(nrow(x$diagnostics), 1L)
  expect_identical(attr(x$diagnostics, "row.names"),
                   seq_len(nrow(x$diagnostics)))
  expect_identical(one$severity, "error")
  expect_identical(one$message, paste(
    "Found on 11 lines: 1, 2, 3, 4, 5 and 6 more. Use `per_line = TRUE` for",
    "a row for each finding. The message for line 1: Active line is not a",
    "parseable key-value directive."
  ))
})

# `sizes[k]` crawlers stacked on group k, each with a later group of its own
# that repeats another of the group's rules, so each crawler loses another
# set of the `*` rules and draws a row of its own on the stack's first line.
stacked_body <- function(sizes) {
  agent <- paste0("Reader", letters[seq_len(sum(sizes))])
  stack <- rep(seq_along(sizes), sizes)
  paste(c(
    "User-agent: *", paste0("Disallow: /a", seq_along(agent)), "",
    vapply(seq_along(sizes), function(k) {
      paste0(paste0("User-agent: ", agent[stack == k], "\n", collapse = ""),
             "Disallow: /own", k, "\n")
    }, ""),
    paste0("User-agent: ", agent, "\nDisallow: /a", seq_along(agent), "\n")
  ), collapse = "\n")
}

test_that("a summary of more findings than lines gives both numbers", {
  code <- "wildcard_disallows_not_inherited"
  lead <- function(sizes) {
    body <- stacked_body(sizes)
    every <- code_rows(robots_validate_text(body, per_line = TRUE), code)
    expect_identical(nrow(every), as.integer(sum(sizes)))
    expect_length(unique(every$line), length(sizes))
    one <- code_rows(robots_validate_text(body), code)
    expect_identical(nrow(one), 1L)
    expect_identical(one$line, every$line[[1L]])
    expect_no_match(one$message, "\\bNA\\b")
    expect_true(endsWith(one$message, paste0(
      " Use `per_line = TRUE` for a row for each finding. Their messages can ",
      "say different things; the one for line ", one$line, ": ",
      every$message[[1L]]
    )))
    sub(" Use `per_line.*", "", one$message)
  }
  # Twelve crawlers on one stack, then two on each of six, and five lines.
  expect_identical(lead(12L), "Found 12 times on 1 line: 15.")
  expect_identical(lead(rep(2L, 6L)), paste(
    "Found 12 times on 6 lines: 15, 19, 23, 27, 31 and 1 more."
  ))
  expect_identical(lead(c(4L, 2L, 2L, 2L, 2L)),
                   "Found 12 times on 5 lines: 15, 21, 25, 29 and 33.")
})

test_that("each shape gives at most two dozen rows at any size", {
  # An HTML page's default report leaves rows out, not only sums them up
  # (?robots_validate_text, "HTML bodies"), so its codes and status differ.
  expect_identical(robots_validate_text(html_shape(300L))$diagnostics$code,
                   "html_body")
  for (name in setdiff(names(shapes), "html")) {
    body <- shapes[[name]](300L)
    x <- robots_validate_text(body)
    every <- robots_validate_text(body, per_line = TRUE)
    d <- x$diagnostics
    expect_lte(nrow(d), 24L, label = name)
    expect_gte(nrow(every$diagnostics), 300L, label = name)
    # The same codes at the same severities, in the same order.
    kinds <- function(d) unique(paste(d$code, d$severity))
    expect_identical(kinds(d), kinds(every$diagnostics), label = name)
    expect_identical(facts(x), facts(every), label = name)
    expect_identical(x$documents$diagnostic_count, nrow(d), label = name)
    # Each summary row counts its lines and names the first five of them.
    for (i in which(startsWith(d$message, "Found "))) {
      at <- every$diagnostics$line[
        paste(every$diagnostics$code, every$diagnostics$severity) ==
          paste(d$code[[i]], d$severity[[i]])
      ]
      expect_identical(d$line[[i]], min(at), label = name)
      expect_true(startsWith(d$message[[i]], paste0(
        "Found on ", length(at), " lines: ", toString(sort(at)[1:5]), " and ",
        length(at) - 5L, " more. Use `per_line = TRUE`"
      )), label = paste(name, d$code[[i]]))
    }
  }
})

test_that("two severities of one code are counted apart", {
  # A group that drops a `*` Disallow gets a warning, or an info where its
  # own `Allow: /` shows the opening is meant (?robots_validate_text).
  name <- paste0("reader", letters[1:15])
  body <- paste0(
    "User-agent: *\nDisallow: /a\n\n",
    paste0("User-agent: ", name, "\n",
           rep(c("Allow: /\n", "Disallow: /own"), c(3L, 12L)),
           c(rep("", 3L), paste0(1:12, "\n")), "\n", collapse = "")
  )
  code <- "wildcard_disallows_not_inherited"
  every <- code_rows(robots_validate_text(body, per_line = TRUE), code)
  rows <- code_rows(robots_validate_text(body), code)
  counts <- table(every$severity)
  expect_length(counts, 2L)
  expect_setequal(rows$severity, names(counts))
  few <- names(counts)[counts <= 10L]
  expect_identical(rows$message[rows$severity %in% few],
                   every$message[every$severity %in% few])
  expect_identical(
    robots_validate_text(body)$documents$validation_status,
    robots_validate_text(body, per_line = TRUE)$documents$validation_status
  )
})

test_that("rows about the whole document stand beside a summary row", {
  # One group naming 150 crawlers that each have a group of their own is too
  # much work for the limited checks (?robots_validate_full): each that stops
  # gives its own row, with no line.
  k <- seq_len(150L)
  name <- paste0("bot", letters[(k - 1L) %% 26L + 1L],
                 strrep("x", (k - 1L) %/% 26L))
  body <- paste0(
    bad_lines(12L), paste0("User-agent: ", name, "\n", collapse = ""),
    paste0("Disallow: /d", k, "$\nDisallow: /e", k, "/\n", collapse = ""),
    "\n", paste0("User-agent: ", name, "\nDisallow: /z", k, "\n",
                 collapse = "\n")
  )
  x <- robots_validate_text(body)
  every <- robots_validate_text(body, per_line = TRUE)
  expect_identical(nrow(code_rows(x, "malformed_line")), 1L)
  stopped <- code_rows(x, "rule_check_stopped")
  expect_gte(nrow(stopped), 2L)
  expect_true(all(is.na(stopped$line)))
  expect_identical(stopped$message,
                   code_rows(every, "rule_check_stopped")$message)
})

unicode_body <- function(n, after = character()) {
  paste(c("User-agent: *", paste0("Disallow: /a​b", seq_len(n)), after,
          ""), collapse = "\n")
}

test_that("Unicode advisories stop at 100 per-line rows", {
  every <- robots_validate_text(unicode_body(150L), per_line = TRUE)
  d <- code_rows(every, "rule_invisible_character")
  expect_identical(d$line, 2:101)
  expect_match(d$message[[100L]], "50 more were not reported.", fixed = TRUE)
  expect_no_match(d$message[-100L], "were not reported")
})

test_that("the summary counts the Unicode findings past the limit", {
  x <- robots_validate_text(unicode_body(150L))
  one <- code_rows(x, "rule_invisible_character")
  expect_identical(one$line, 2L)
  expect_match(one$message, paste(
    "Found on 150 lines: 2, 3, 4, 5, 6 and 145 more. Use `per_line = TRUE`",
    "for a row for each of the first 100. Their messages can say different",
    "things; the one for line 2: "
  ), fixed = TRUE)
  expect_match(one$message, paste(
    "Unicode advisories stop at 100 rows per document; 50 more were not",
    "reported."
  ), fixed = TRUE)
  # The Yandex rows have no such limit, and their summary says nothing of it.
  yandex <- code_rows(x, "yandex_rule_inert_unicode")
  expect_match(yandex$message, "Found on 150 lines: 2, 3, 4, 5, 6 and 145",
               fixed = TRUE)
  expect_no_match(yandex$message, "were not reported")

  # A second advisory code holds the last row kept: the note stays on it.
  body <- unicode_body(97L, paste0("Disallow: /�", 1:8))
  x <- robots_validate_text(body)
  kept <- code_rows(x, "rule_replacement_character")
  expect_identical(nrow(kept), 3L)
  expect_match(kept$message[[3L]], "5 more were not reported.", fixed = TRUE)
  one <- code_rows(x, "rule_invisible_character")
  expect_match(one$message, "^Found on 97 lines: ")
  expect_no_match(one$message, "were not reported")
})

test_that("edge inputs keep valid text and the same document facts", {
  nul <- unlist(lapply(1:12, function(k) c(charToRaw("a"), as.raw(0x00),
                                           as.raw(0x0a))))
  bad <- unlist(lapply(1:12, function(k) c(charToRaw("Disallow: /"),
                                           as.raw(c(0xe9, 0x0a)))))
  latin1 <- paste0("Disallow: /caf\xe9", 1:12, "\n", collapse = "")
  Encoding(latin1) <- "latin1"
  bodies <- list(empty = "", nul = nul, invalid = bad, latin1 = latin1)
  code <- c(nul = "nul_byte", invalid = "invalid_utf8",
            latin1 = "yandex_rule_inert_unicode")
  for (name in names(bodies)) {
    x <- robots_validate_text(bodies[[name]])
    every <- robots_validate_text(bodies[[name]], per_line = TRUE)
    expect_identical(facts(x), facts(every), label = name)
    expect_true(all(validUTF8(x$diagnostics$raw_text)), label = name)
    expect_true(all(validUTF8(x$diagnostics$message)), label = name)
    if (name %in% names(code)) {
      one <- code_rows(x, code[[name]])
      expect_identical(nrow(one), 1L, label = name)
      expect_identical(
        one$raw_text, code_rows(every, code[[name]])$raw_text[[1L]],
        label = name
      )
    }
  }
  # A compressed body is not read as lines, so both give its one row.
  gzip <- as.raw(c(0x1f, 0x8b, 0x08, 0x00))
  expect_identical(robots_validate_text(gzip),
                   robots_validate_text(gzip, per_line = TRUE))
})

test_that("500 KB of malformed lines give one row within the time limit", {
  body <- paste(rep("word word word word word word word word", 12800L),
                collapse = "\n")
  # CPU time, so that other work on the machine matters less.
  setTimeLimit(cpu = 15, transient = TRUE)
  on.exit(setTimeLimit(cpu = Inf, transient = TRUE), add = TRUE)
  x <- robots_validate_text(body)
  setTimeLimit(cpu = Inf, transient = TRUE)
  expect_identical(nrow(code_rows(x, "malformed_line")), 1L)
  expect_identical(x$documents$malformed_lines, 12800L)
})

test_that("text, full and URL validation agree, destinations included", {
  body <- bad_lines(40L)
  # example.com/robots.txt moves to example.net's home page, a second page of
  # the same lines, so example.net's own robots.txt is read as well.
  local_fake_ssrfr(fake_router(list(
    "http://example.com/robots.txt" = fake_moved("http://example.net/"),
    "http://example.net/" = fake_page(body),
    "http://example.net/robots.txt" = fake_page(body)
  ))$handler)
  keep <- c("line", "severity", "code", "directive", "raw_text", "message")
  bad <- function(d) {
    out <- d[d$code == "malformed_line", keep]
    rownames(out) <- NULL
    out
  }
  for (per_line in c(FALSE, TRUE)) {
    text <- robots_validate_text(body, per_line = per_line)$diagnostics
    full <- robots_validate_full(body, per_line = per_line)$diagnostics
    url <- robots_validate_url("http://example.com/page",
                               destination_robots = TRUE,
                               per_line = per_line)
    expect_identical(nrow(bad(text)), if (per_line) 40L else 1L)
    expect_identical(bad(full), bad(text))
    expect_identical(bad(url$diagnostics), bad(text))
    expect_identical(bad(url$destination_diagnostics), bad(text))
    expect_identical(url$documents$diagnostic_count, nrow(url$diagnostics))
  }
})

test_that("a body cut at max_bytes is summarized too", {
  body <- charToRaw(bad_lines(40L))
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = body)
  })
  x <- robots_validate_url("https://a.example/page", max_bytes = 120L)
  expect_true(x$documents$body_truncated)
  expect_true("body_truncated" %in% x$diagnostics$code)
  one <- code_rows(x, "malformed_line")
  expect_identical(nrow(one), 1L)
  expect_match(one$message, paste0("^Found on ", x$documents$malformed_lines,
                                   " lines: "))
})

test_that("robots_inspect_user_agents() keeps a row per line", {
  body <- agent_shape(12L)
  expect_identical(robots_inspect_user_agents(body)$diagnostics,
                   robots_validate_text(body, per_line = TRUE)$diagnostics)
})

test_that("`per_line` must be one logical value", {
  for (bad in list(NA, "yes", 1, c(TRUE, FALSE), NULL)) {
    expect_error(robots_validate_text("", per_line = bad),
                 class = "robotstxtr_invalid_per_line")
    expect_error(robots_validate_full("", per_line = bad),
                 class = "robotstxtr_invalid_per_line")
    expect_error(robots_validate_url("https://a.example/", per_line = bad),
                 class = "robotstxtr_invalid_per_line")
  }
})

test_that("the summary row says when the messages it stands for differ", {
  summary_of <- function(lines, code) {
    d <- robots_validate_text(paste(lines, collapse = "\n"))$diagnostics
    d$message[d$code == code]
  }
  same <- summary_of(rep("Zebra: x", 11L), "unknown_directive")
  expect_length(same, 1L)
  expect_match(same, "finding. The message for line 1: ", fixed = TRUE)
  expect_no_match(same, "different things", fixed = TRUE)

  # Line 12 is a Disallow disabled by a Cyrillic letter in its key.
  differ <- summary_of(c(rep("Zebra: x", 11L), "Dis\u0430llow: /secret"),
                       "unknown_directive")
  expect_length(differ, 1L)
  expect_match(
    differ,
    "Their messages can say different things; the one for line 1: ",
    fixed = TRUE
  )
})
