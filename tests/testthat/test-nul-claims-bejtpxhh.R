# ROBO-bejtpxhh: no source says how Bing or Yandex read a NUL
# (design/robotstxtbing-v2-spec.md section 9.1 calls the Bing backend's
# NUL-as-payload project behavior; inst/yandex-corpus has no NUL case), so
# every message and help entry that says what happens past a NUL names the
# package's Bing and Yandex matchers, not the engines (ROBO-xvbrlqln).
# Only bytes can carry a NUL (an R string cannot), so each body is raw.

nc_bytes <- function(...) {
  unlist(lapply(list(...), function(part) {
    if (is.character(part)) charToRaw(part) else as.raw(part)
  }), use.names = FALSE)
}

nc_rows <- function(bytes) robots_validate_text(bytes)$diagnostics

# Bodies that reach every message making a claim past a NUL, and the edges
# that make none. Each carries the rows it gives, as code:severity. Every
# body but nul_after_colon (an empty Disallow) gives the `*` group's
# wildcard_group_not_obeyed info on line 1 (ROBO-frmysrfv); the other rows
# are on line 2.
nc_cases <- list(
  cut = list(
    nc_bytes("User-agent: *\nDisallow: /private", 0, "-drafts/\n"),
    c("nul_byte:error", "rule_cut_by_nul:warning",
      "wildcard_group_not_obeyed:info")
  ),
  utf8_past_nul = list(
    nc_bytes("User-agent: *\nDisallow: /x", 0, 0xff, "\n"),
    c("nul_byte:error", "invalid_utf8:error", "rule_cut_by_nul:warning",
      "wildcard_group_not_obeyed:info")
  ),
  utf8_comment_past_nul = list(
    nc_bytes("User-agent: *\nDisallow: /a", 0, "# ", 0xff, "\n"),
    c("nul_byte:error", "invalid_utf8_comment:warning",
      "rule_cut_by_nul:warning", "wildcard_group_not_obeyed:info")
  ),
  percent_cut = list(
    nc_bytes("User-agent: *\nDisallow: /a%zz", 0, "b\n"),
    c("nul_byte:error", "rule_cut_by_nul:warning",
      "rule_invalid_percent_escape:warning",
      "wildcard_group_not_obeyed:info")
  ),
  percent_open_cut = list(
    nc_bytes("User-agent: *\nDisallow: /a%", 0, "b\n"),
    c("nul_byte:error", "rule_cut_by_nul:warning",
      "rule_invalid_percent_escape:warning",
      "wildcard_group_not_obeyed:info")
  ),
  nul_at_value_end = list(
    nc_bytes("User-agent: *\nDisallow: /a", 0, "\n"),
    c("nul_byte:error", "rule_cut_by_nul:warning",
      "wildcard_group_not_obeyed:info")
  ),
  nul_in_comment = list(
    nc_bytes("User-agent: *\nDisallow: /a #x", 0, "y\n"),
    c("nul_byte:error", "wildcard_group_not_obeyed:info")
  ),
  nul_after_colon = list(
    nc_bytes("User-agent: *\nDisallow:", 0, "/a\n"),
    c("nul_byte:error", "empty_rule_value:warning")
  ),
  nul_splits_sequence = list(
    nc_bytes("User-agent: *\nDisallow: /", 0xc3, 0, 0xa9, "\n"),
    c("nul_byte:error", "invalid_utf8:error", "rule_cut_by_nul:warning",
      "wildcard_group_not_obeyed:info")
  ),
  nul_past_buffer = list(
    nc_bytes("User-agent: *\nDisallow: /", strrep("a", 17000L), 0, "zz\n"),
    c("nul_byte:error", "line_too_long:error",
      "wildcard_group_not_obeyed:info")
  )
)

test_that("each NUL body gives the same codes and severities", {
  for (name in names(nc_cases)) {
    d <- nc_rows(nc_cases[[name]][[1L]])
    expect_identical(paste0(d$code, ":", d$severity), nc_cases[[name]][[2L]],
                     label = name)
    wild <- d$code == "wildcard_group_not_obeyed"
    expect_identical(d$line, ifelse(wild, 1L, 2L), label = name)
  }
})

# Each sentence of `text` that speaks of a NUL or of bytes that are not
# well-formed UTF-8 and names Bing or Yandex. Every such sentence must say
# it is the package's matchers' reading: checked sentence by sentence, so a
# single entry put back the old way goes RED whatever the others say.
nc_sentences <- function(text) {
  unlist(strsplit(text, "(?<=\\.) ", perl = TRUE), use.names = FALSE)
}

nc_claims <- function(text) {
  s <- nc_sentences(text)
  s[grepl("NUL|UTF-8", s) & grepl("Bing|Yandex", s)]
}

nc_narrowed <- "the package's Bing and Yandex matchers"

nc_expect_narrowed <- function(claims) {
  for (claim in claims) {
    expect_true(grepl(nc_narrowed, claim, fixed = TRUE), label = claim)
  }
}

test_that("every NUL message says only how the package's matchers read it", {
  messages <- unlist(lapply(nc_cases, function(case) {
    nc_rows(case[[1L]])$message
  }), use.names = FALSE)
  # Every claim-making message is reached.
  codes <- sub(":.*", "", unlist(lapply(nc_cases, `[[`, 2L)))
  expect_true(all(c("rule_cut_by_nul", "invalid_utf8", "invalid_utf8_comment",
                    "rule_invalid_percent_escape") %in% codes))
  claims <- nc_claims(messages)
  expect_gte(length(claims), 7L)
  nc_expect_narrowed(claims)
})

test_that("the message tables state only the package's matchers' reading", {
  tables <- c(
    robotstxtr:::rule_percent_nul_sentence,
    robotstxtr:::rule_percent_open_sentence(TRUE)
  )
  claims <- nc_claims(tables)
  expect_length(claims, length(tables))
  nc_expect_narrowed(claims)
})

# The help of robots_validate_text() as plain text, whitespace collapsed so a
# claim wrapped across lines still reads as one, and typographic quotes made
# plain so the text is the same in every locale: from the source tree when
# the tests run there, else from the installed package.
nc_help_text <- function() {
  root <- testthat::test_path("..", "..")
  rd <- if (file.exists(file.path(root, "man", "robots_validate_text.Rd"))) {
    tools::parse_Rd(file.path(root, "man", "robots_validate_text.Rd"))
  } else {
    db <- tools::Rd_db("robotstxtr")
    db[["robots_validate_text.Rd"]]
  }
  if (is.null(rd)) {
    return(NULL)
  }
  out <- tempfile(fileext = ".txt")
  on.exit(unlink(out))
  tools::Rd2txt(rd, out = out, options = list(underline_titles = FALSE))
  text <- paste(readLines(out, encoding = "UTF-8"), collapse = " ")
  gsub("[‘’]", "'", gsub("\\s+", " ", text))
}

# The four help entries that say how a NUL is read, by exact text.
nc_help_pins <- c(
  invalid_utf8 = paste(
    "When every bad byte lies after the line's first NUL, the message says",
    "Google's matcher never reads them while the package's Bing and Yandex",
    "matchers do."
  ),
  invalid_utf8_comment = paste(
    "A '#' after a NUL counts: the package's Bing and Yandex matchers read",
    "past the NUL, and Google's matcher reads nothing after it, which the",
    "message then says."
  ),
  rule_cut_by_nul = paste(
    "A NUL byte inside an Allow or Disallow value: Google's matcher ends the",
    "line at its first NUL, so the rule is cut there, while the package's",
    "Bing and Yandex matchers read the NUL as a byte of the rule, even one at",
    "the value's end."
  ),
  rule_percent = paste(
    "When a NUL cuts the value, the message says that Google ends the rule",
    "there while the package's Bing and Yandex matchers read the NUL as a",
    "byte of the rule."
  )
)

# The one NUL sentence that names Bing for another reason: Bing does not
# read a User-agent line behind a byte-order mark.
nc_help_bom <- "(Bing does not read it as User-agent)."

test_that("the help says how only the package's matchers read a NUL", {
  help <- nc_help_text()
  expect_false(is.null(help), label = "robots_validate_text help not found")
  if (is.null(help)) {
    return(invisible())
  }
  for (name in names(nc_help_pins)) {
    expect_true(grepl(nc_help_pins[[name]], help, fixed = TRUE), label = name)
  }
  claims <- nc_claims(help)
  bom <- grepl(nc_help_bom, claims, fixed = TRUE)
  expect_identical(sum(bom), 1L)
  claims <- claims[!bom]
  expect_gte(length(claims), length(nc_help_pins))
  nc_expect_narrowed(claims)
})
