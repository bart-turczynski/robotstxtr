# ROBO-fdhmlvwm: a Disallow whose pattern an Allow repeats never applies.

at_block_all <- "User-agent: *\nAllow: /\nDisallow: /\n"

at_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

at_tied <- function(body) {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == "disallow_tied_by_allow", , drop = FALSE]
}

at_message <- function(allow_line, root = FALSE) {
  message <- sprintf(
    paste0(
      "Disallow never takes effect: the Allow on line %d has the identical ",
      "pattern, and Allow wins ties (RFC 9309 section 2.2.2)."
    ),
    allow_line
  )
  if (root) {
    message <- paste(message, "With Allow: / this Disallow: / blocks nothing.")
  }
  message
}

# A `*` group with a non-empty Disallow draws wildcard_group_not_obeyed on
# its User-agent line: a warning with `Disallow: /`, else info
# (ROBO-frmysrfv).
at_wild_message <- paste0(
  "`User-agent: *` does not stop ChatGPT's page fetches (ChatGPT-User): ",
  "they follow only a group naming `OAI-SearchBot`, and this file has none."
)

test_that("a block-all file with Allow: / warns on the Disallow", {
  x <- robots_validate_text(at_block_all)
  expect_identical(x$documents$validation_status, "warning")
  expect_identical(x$documents$warning_count, 2L)
  d <- x$diagnostics
  expect_identical(d$code, c("wildcard_group_not_obeyed", "disallow_tied_by_allow"))
  expect_identical(d$severity, c("warning", "warning"))
  expect_identical(d$line, c(1L, 3L))
  expect_identical(d$directive, c("user-agent", "disallow"))
  expect_identical(d$raw_text, c("User-agent: *", "Disallow: /"))
  expect_identical(d$message,
                   c(at_wild_message, at_message(2L, root = TRUE)))
  expect_no_match(d$message, "crawlable", fixed = TRUE)
})

test_that("the matcher lets the identical Allow win the tie", {
  x <- allowed_by_robots_text(
    at_block_all, c("http://e/", "http://e/a/b"), "Googlebot"
  )
  expect_identical(x$results$allowed, c(TRUE, TRUE))
  expect_identical(x$results$decision_source, c("rule_allow", "rule_allow"))
  expect_identical(x$results$matched_line, c(2L, 2L))
})

test_that("a deeper identical pair warns without the / sentence", {
  x <- robots_validate_text(at_lines(
    "User-agent: *", "Allow: /x/", "Disallow: /private", "Disallow: /x/"
  ))
  expect_identical(x$diagnostics$code,
                   c("wildcard_group_not_obeyed", "disallow_tied_by_allow"))
  expect_identical(x$diagnostics$line, c(1L, 4L))
  expect_identical(x$diagnostics$message,
                   c(at_wild_message, at_message(2L)))
})

test_that("an Allow under a different agent cancels nothing", {
  x <- robots_validate_text(at_lines(
    "User-agent: a", "Allow: /x", "", "User-agent: b", "Disallow: /x"
  ))
  expect_identical(x$documents$validation_status, "valid")
  expect_identical(nrow(x$diagnostics), 0L)
})

test_that("groups naming the same agent merge, as Google does", {
  d <- at_tied(at_lines(
    "User-agent: *", "Allow: /", "", "User-agent: *", "Disallow: /"
  ))
  expect_identical(d$line, 5L)
  expect_identical(d$message, at_message(2L, root = TRUE))
  d <- at_tied(at_lines(
    "User-agent: Googlebot", "Disallow: /x", "",
    "User-agent: googlebot/2.1", "Allow: /x"
  ))
  expect_identical(d$line, 2L)
  expect_identical(d$message, at_message(5L))
})

test_that("a Disallow dead for only some of its agents is not reported", {
  d <- at_tied(at_lines(
    "User-agent: a", "User-agent: b", "Disallow: /x", "",
    "User-agent: a", "Allow: /x"
  ))
  expect_identical(nrow(d), 0L)
})

test_that("a * Allow never cancels a named agent's Disallow", {
  d <- at_tied(at_lines(
    "User-agent: *", "Allow: /x", "", "User-agent: bot", "Disallow: /x"
  ))
  expect_identical(nrow(d), 0L)
  d <- at_tied(at_lines(
    "User-agent: bot", "Allow: /x", "", "User-agent: *", "Disallow: /x"
  ))
  expect_identical(nrow(d), 0L)
})

test_that("a group naming * and an agent needs the Allow for both", {
  d <- at_tied(at_lines(
    "User-agent: *", "User-agent: bot", "Allow: /x", "Disallow: /x"
  ))
  expect_identical(d$line, 4L)
  d <- at_tied(at_lines(
    "User-agent: *", "User-agent: bot", "Disallow: /x", "",
    "User-agent: *", "Allow: /x"
  ))
  expect_identical(nrow(d), 0L)
})

test_that("values compare in the parser's canonical form", {
  d <- at_tied(at_lines("User-agent: *", "Allow: /%aa", "Disallow: /%AA"))
  expect_identical(d$line, 3L)
  d <- at_tied(at_lines(
    "User-agent: *", "Allow: /é", "Disallow: /%C3%A9"
  ))
  expect_identical(d$line, 3L)
  latin1 <- c(
    charToRaw("User-agent: *\nAllow: /"), as.raw(0xe9),
    charToRaw("\nDisallow: /"), as.raw(0xe9), charToRaw("\n")
  )
  x <- robots_validate_text(latin1)
  expect_identical(x$diagnostics$code,
                   c("invalid_utf8", "invalid_utf8", "wildcard_group_not_obeyed",
                     "disallow_tied_by_allow"))
  expect_identical(x$diagnostics$line, c(2L, 3L, 1L, 3L))
})

test_that("no stripping beyond the parser's canonical form", {
  for (pair in list(
    c("Allow: /a", "Disallow: /a*"),
    c("Allow: /a*", "Disallow: /a"),
    c("Allow: *", "Disallow: /"),
    c("Allow: /*", "Disallow: /"),
    c("Allow: /a$", "Disallow: /a"),
    c("Allow: /a", "Disallow: /a$"),
    c("Allow: /%61", "Disallow: /a"),
    c("Allow: /A", "Disallow: /a")
  )) {
    d <- at_tied(at_lines("User-agent: *", pair))
    expect_identical(nrow(d), 0L, label = toString(pair))
  }
  d <- at_tied(at_lines("User-agent: *", "Allow: /a*", "Disallow: /a*"))
  expect_identical(d$line, 3L)
  d <- at_tied(at_lines("User-agent: *", "Allow: /a$", "Disallow: /a$"))
  expect_identical(d$line, 3L)
})

test_that("several identical Allows name the first one", {
  d <- at_tied(at_lines(
    "User-agent: *", "Disallow: /x", "Allow: /x", "Allow: /x"
  ))
  expect_identical(d$line, 2L)
  expect_identical(d$message, at_message(3L))
})

test_that("several identical Disallows get one warning each", {
  d <- at_tied(at_lines(
    "User-agent: *", "Allow: /x", "Disallow: /x", "Disallow: /x"
  ))
  expect_identical(d$line, c(3L, 4L))
  expect_identical(d$message, rep(at_message(2L), 2L))
})

test_that("agents tied by different Allows name the smallest line", {
  d <- at_tied(at_lines(
    "User-agent: b", "Allow: /x", "", "User-agent: a", "Allow: /x", "",
    "User-agent: a", "User-agent: b", "Disallow: /x"
  ))
  expect_identical(d$line, 9L)
  expect_identical(d$message, at_message(2L))
})

test_that("empty values and rules outside any group are skipped", {
  x <- robots_validate_text(at_lines("User-agent: *", "Allow:", "Disallow:"))
  # An empty Disallow is the allow-all info code since ROBO-vyystald.
  expect_identical(x$diagnostics$code,
                   c("empty_rule_value", "allow_all_disallow"))
  x <- robots_validate_text(at_lines(
    "Allow: /", "Disallow: /", "User-agent: *", "Disallow: /x"
  ))
  expect_identical(
    x$diagnostics$code, c(rep("rule_without_user_agent", 2L), "wildcard_group_not_obeyed")
  )
  x <- robots_validate_text(at_lines("Allow: /", "Disallow: /"))
  expect_identical(
    x$diagnostics$code,
    c(rep("rule_without_user_agent", 2L), "missing_user_agent")
  )
})

test_that("a group naming no usable agent is skipped", {
  x <- robots_validate_text(at_lines("User-agent:", "Allow: /", "Disallow: /"))
  expect_identical(
    x$diagnostics$code,
    c("empty_user_agent", rep("rule_without_user_agent", 2L),
      "missing_user_agent")
  )
  d <- at_tied(at_lines("User-agent: *bot", "Allow: /x", "Disallow: /x"))
  expect_identical(nrow(d), 0L)
})

test_that("a pattern that never matches is left to its own warning", {
  x <- robots_validate_text(at_lines(
    "User-agent: *", "Allow: private", "Disallow: private"
  ))
  expect_identical(x$diagnostics$code,
                   c(rep("rule_missing_leading_slash", 2L), "wildcard_group_not_obeyed"))
})

test_that("a tie on an inner-dollar pattern keeps both warnings", {
  x <- robots_validate_text(at_lines(
    "User-agent: *", "Allow: /a$b", "Disallow: /a$b"
  ))
  expect_identical(
    x$diagnostics$code,
    c("rule_inner_dollar", "rule_inner_dollar", "wildcard_group_not_obeyed",
      "disallow_tied_by_allow")
  )
})

# The parser and Google's matcher stop a line at a NUL (ROBO-pvqrfvol). The
# group checks run on Google's lines and say so (ROBO-xuusttbp), naming no
# other engine (ROBO-xvbrlqln).
at_nul <- function(...) {
  parts <- list(...)
  out <- charToRaw(parts[[1L]])
  for (part in parts[-1L]) {
    out <- c(out, as.raw(0), charToRaw(part))
  }
  out
}

at_codes <- function(x) {
  paste0(x$diagnostics$code, "@", x$diagnostics$line)
}

test_that("a NUL leaves the tie check on Google's reading of each line", {
  cases <- list(
    # A NUL after the Disallow's path: Google reads `Disallow: /`.
    list(at_nul("User-agent: *\nAllow: /\nDisallow: /", "x\n"),
         c("nul_byte@3", "rule_cut_by_nul@3", "wildcard_group_not_obeyed@1",
           "disallow_tied_by_allow@3")),
    list(at_nul("User-agent: *\nAllow: /", "x\nDisallow: /\n"),
         c("nul_byte@2", "rule_cut_by_nul@2", "wildcard_group_not_obeyed@1",
           "disallow_tied_by_allow@3")),
    # The NUL starts line 5, an empty line for Google: no Disallow to tie.
    list(at_nul("User-agent: bot\nAllow: /x\n\nUser-agent: bot", "x\n",
                "Disallow: /x\n"),
         c("nul_byte@4", "nul_byte@5", "rules_after_nul_removal@NA")),
    # The issue's case: Google reads `Disallow: /a`, which Allow: /a ties.
    list(at_nul("User-agent: *\nAllow: /a\nDisallow: /a", "b\n"),
         c("nul_byte@3", "rule_cut_by_nul@3", "wildcard_group_not_obeyed@1",
           "disallow_tied_by_allow@3"))
  )
  for (case in cases) {
    x <- robots_validate_text(case[[1L]])
    expect_identical(at_codes(x), case[[2L]])
    tie <- x$diagnostics$message[x$diagnostics$code ==
                                   "disallow_tied_by_allow"]
    for (message in tie) {
      expect_match(message, "Google's reading", fixed = TRUE)
      expect_true(endsWith(
        message,
        " This is Google's reading, which ends each line at its first NUL."
      ))
    }
  }
})

test_that("a NUL in a User-agent leaves Google's group name", {
  # Without the NUL the second group is `botx`; Google reads `bot`. Either
  # way the named group drops the * rule.
  plain <- robots_validate_text(
    "User-agent: *\nDisallow: /a\n\nUser-agent: botx\nAllow: /b\n"
  )
  # An allow-only group loses the * Disallow: a warning (ROBO-pbwijkdq).
  expect_identical(plain$diagnostics$code,
                   c("wildcard_disallows_not_inherited", "wildcard_group_not_obeyed"))
  expect_no_match(plain$diagnostics$message, "Google's reading", fixed = TRUE)
  x <- robots_validate_text(at_nul(
    "User-agent: *\nDisallow: /a\n\nUser-agent: bot", "x\nAllow: /b\n"
  ))
  expect_identical(at_codes(x), c(
    "nul_byte@4", "wildcard_disallows_not_inherited@4",
    "wildcard_group_not_obeyed@1", "rules_after_nul_removal@NA"
  ))
  inherited <- x$diagnostics$message[[2L]]
  expect_match(inherited, "^bot obeys only this group")
  expect_match(inherited, "This is Google's reading", fixed = TRUE)
})

test_that("edge inputs compare without error", {
  x <- robots_validate_text("")
  expect_identical(x$diagnostics$code, "no_rules")

  # Both lines are cut at the same byte, so the read values tie.
  long <- paste0("/", strrep("a", 16652L))
  x <- robots_validate_text(at_lines(
    "User-agent: *", paste0("Allow:    ", long, "tail"),
    paste("Disallow:", long)
  ))
  expect_identical(x$diagnostics$code[x$diagnostics$code != "line_too_long"],
                   c("wildcard_group_not_obeyed", "disallow_tied_by_allow"))
  expect_identical(x$diagnostics$line[x$diagnostics$code != "line_too_long"],
                   c(1L, 3L))
  # Cut at different lengths, they do not.
  long <- paste0("/", strrep("a", 17000L))
  x <- robots_validate_text(at_lines(
    "User-agent: *", paste("Allow:", long), paste("Disallow:", long)
  ))
  expect_true("line_too_long" %in% x$diagnostics$code)
  expect_false("disallow_tied_by_allow" %in% x$diagnostics$code)

  body <- c(charToRaw("User-agent: *\nAllow: /\nDisallow: /\n# "),
            as.raw(0xff), charToRaw("\n"))
  x <- robots_validate_text(body)
  expect_identical(x$diagnostics$code,
                   c("invalid_utf8_comment", "wildcard_group_not_obeyed",
                     "disallow_tied_by_allow"))
})

test_that("a body cut at max_bytes is still checked", {
  body <- charToRaw(paste0(
    at_block_all, "Disallow: /later-", strrep("x", 200L), "\n"
  ))[seq_len(60L)]
  x <- validate_document_bytes(
    body, "s", "supplied", max_bytes = 60L, body_truncated = TRUE
  )
  expect_identical(x$diagnostics$code,
                   c("disallow_tied_by_allow", "body_truncated"))
  expect_identical(x$diagnostics$line, c(3L, NA_integer_))
})

test_that("the tie warning sits beside wildcard_rules_not_inherited", {
  x <- robots_validate_text(at_lines(
    "User-agent: *", "Allow: /", "Disallow: /",
    "User-agent: Bingbot", "Disallow: /x"
  ))
  expect_identical(x$diagnostics$code,
                   c("wildcard_rules_not_inherited", "wildcard_group_not_obeyed",
                     "disallow_tied_by_allow"))
  expect_identical(x$diagnostics$line, c(4L, 1L, 3L))
  expect_identical(x$documents$validation_status, "warning")
})

for (locale in readLines(test_path("fixtures", "case-folding-locales.txt"))) {
  test_that(paste("agent tokens merge the same under", locale), {
    old <- Sys.getlocale("LC_CTYPE")
    on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
    set <- suppressWarnings(Sys.setlocale("LC_CTYPE", locale))
    skip_if_not(identical(set, locale), paste(locale, "is not available"))
    d <- at_tied(at_lines(
      "User-agent: ID-Bot", "Allow: /x", "", "User-agent: id-bot",
      "Disallow: /x"
    ))
    expect_identical(d$line, 5L)
  })
}
