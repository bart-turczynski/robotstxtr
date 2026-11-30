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
# that make none. Each carries the rows it gives, as code:severity.
nc_cases <- list(
  cut = list(
    nc_bytes("User-agent: *\nDisallow: /private", 0, "-drafts/\n"),
    c("nul_byte:error", "rule_cut_by_nul:warning")
  ),
  utf8_past_nul = list(
    nc_bytes("User-agent: *\nDisallow: /x", 0, 0xff, "\n"),
    c("nul_byte:error", "invalid_utf8:error", "rule_cut_by_nul:warning")
  ),
  utf8_comment_past_nul = list(
    nc_bytes("User-agent: *\nDisallow: /a", 0, "# ", 0xff, "\n"),
    c("nul_byte:error", "invalid_utf8_comment:warning",
      "rule_cut_by_nul:warning")
  ),
  percent_cut = list(
    nc_bytes("User-agent: *\nDisallow: /a%zz", 0, "b\n"),
    c("nul_byte:error", "rule_cut_by_nul:warning",
      "rule_invalid_percent_escape:warning")
  ),
  percent_open_cut = list(
    nc_bytes("User-agent: *\nDisallow: /a%", 0, "b\n"),
    c("nul_byte:error", "rule_cut_by_nul:warning",
      "rule_invalid_percent_escape:warning")
  ),
  nul_at_value_end = list(
    nc_bytes("User-agent: *\nDisallow: /a", 0, "\n"),
    c("nul_byte:error", "rule_cut_by_nul:warning")
  ),
  nul_in_comment = list(
    nc_bytes("User-agent: *\nDisallow: /a #x", 0, "y\n"),
    "nul_byte:error"
  ),
  nul_after_colon = list(
    nc_bytes("User-agent: *\nDisallow:", 0, "/a\n"),
    c("nul_byte:error", "empty_rule_value:warning")
  ),
  nul_splits_sequence = list(
    nc_bytes("User-agent: *\nDisallow: /", 0xc3, 0, 0xa9, "\n"),
    c("nul_byte:error", "invalid_utf8:error", "rule_cut_by_nul:warning")
  ),
  nul_past_buffer = list(
    nc_bytes("User-agent: *\nDisallow: /", strrep("a", 17000L), 0, "zz\n"),
    c("nul_byte:error", "line_too_long:error")
  )
)

test_that("each NUL body gives the same codes and severities", {
  for (name in names(nc_cases)) {
    d <- nc_rows(nc_cases[[name]][[1L]])
    expect_identical(paste0(d$code, ":", d$severity), nc_cases[[name]][[2L]],
                     label = name)
    expect_true(all(d$line == 2L), label = name)
  }
})

# A claim about how Bing or Yandex read a NUL, not said as the package's
# matchers' reading.
nc_unnarrowed <- "(?<!package's )Bing and Yandex (read|matchers read)"

test_that("no NUL message says how Bing or Yandex read a NUL", {
  messages <- unlist(lapply(nc_cases, function(case) {
    nc_rows(case[[1L]])$message
  }), use.names = FALSE)
  # Every claim-making message is reached.
  codes <- sub(":.*", "", unlist(lapply(nc_cases, `[[`, 2L)))
  expect_true(all(c("rule_cut_by_nul", "invalid_utf8", "invalid_utf8_comment",
                    "rule_invalid_percent_escape") %in% codes))
  claims <- grep("Bing and Yandex", messages, value = TRUE, fixed = TRUE)
  expect_gte(length(claims), 7L)
  expect_false(any(grepl(nc_unnarrowed, claims, perl = TRUE)))
  expect_true(all(grepl("the package's Bing and Yandex matchers", claims,
                        fixed = TRUE)))
})

test_that("the message tables state only the package's matchers' reading", {
  tables <- c(
    robotstxtr:::rule_percent_nul_sentence,
    robotstxtr:::rule_percent_open_sentence(TRUE)
  )
  expect_false(any(grepl(nc_unnarrowed, tables, perl = TRUE)))
  expect_true(all(grepl("the package's Bing and Yandex matchers", tables,
                        fixed = TRUE)))
})

# The help of robots_validate_text() as plain text, whitespace collapsed so a
# claim wrapped across lines still reads as one: from the source tree when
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
  gsub("\\s+", " ", paste(readLines(out, encoding = "UTF-8"), collapse = " "))
}

test_that("the help says how only the package's matchers read a NUL", {
  help <- nc_help_text()
  skip_if(is.null(help), "robots_validate_text help not found")
  sentences <- strsplit(help, "(?<=\\.) ", perl = TRUE)[[1L]]
  nul <- grep("NUL", sentences, value = TRUE, fixed = TRUE)
  expect_gte(length(nul), 4L)
  expect_identical(grep(nc_unnarrowed, nul, value = TRUE, perl = TRUE),
                   character(0))
  # The four entries that make the claim, narrowed.
  narrowed <- grep("package's Bing and Yandex matchers", nul, value = TRUE,
                   fixed = TRUE)
  expect_gte(length(narrowed), 4L)
})
