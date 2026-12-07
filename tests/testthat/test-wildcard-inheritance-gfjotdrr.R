# ROBO-gfjotdrr: a named User-agent group does not inherit the
# `User-agent: *` rules. A crawler obeys only the groups that name it.
# ROBO-pbwijkdq: a lost `*` Disallow that blocks a path the named group
# allows is the warning wildcard_disallows_not_inherited, and leaves the
# info row; fixtures below that lose Disallows pin that warning.

wi_tidio <- paste0(
  "User-agent: *\n",
  "Disallow: /wp-admin/*\n",
  "Disallow: /tickets/satisfaction/*\n",
  "Disallow: /conversations/satisfaction/*\n",
  "Disallow: /a/*\n",
  "Disallow: /b/*\n",
  "\n",
  "User-agent: Bingbot\n",
  "Disallow: /blog/search/\n"
)

wi_tail <- paste0(
  " A crawler obeys only the groups that name it and ignores ",
  "`User-agent: *` once any group does; `User-agent: *` applies only to ",
  "crawlers no group names."
)

# The rows of a document's validation reporting lost `*` rules: the info
# row and, since ROBO-pbwijkdq, the warning for lost Disallows.
wi_rows <- function(body, code = c("wildcard_rules_not_inherited",
                                   "wildcard_disallows_not_inherited")) {
  x <- robots_validate_text(body)
  x$diagnostics[x$diagnostics$code %in% code, , drop = FALSE]
}

# Its wildcard_disallows_not_inherited rows (ROBO-pbwijkdq).
wi_warn <- function(body) wi_rows(body, "wildcard_disallows_not_inherited")

wi_warn_tail <- function(k = 2L, one = TRUE) {
  paste0(
    " A named group replaces `User-agent: *` for the crawlers it names ",
    "instead of adding to it (RFC 9309 section 2.2.1). If ",
    if (one) "the group was" else "the groups were",
    " meant to add to `User-agent: *`, repeat ",
    if (k == 1L) "this Disallow" else "these Disallows", " in ",
    if (one) "it." else "them."
  )
}

wi_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

wi_found <- function(...) {
  wildcard_inheritance_diagnostics(validation_groups(as.data.frame(
    robotstxtr_validation_parse_(charToRaw(wi_lines(...))),
    stringsAsFactors = FALSE
  )))
}

test_that("the matcher lets Bingbot ignore the * rules", {
  x <- allowed_by_robots_text(
    wi_tidio, rep("https://x.com/wp-admin/x", 2L), c("TestBot", "Bingbot")
  )
  expect_identical(x$results$allowed, c(FALSE, TRUE))
  expect_identical(
    x$results$decision_source, c("rule_disallow", "default_allow")
  )
})

test_that("a named group dropping the * Disallows gets one warning", {
  x <- robots_validate_text(wi_tidio)
  expect_identical(x$documents$validation_status, "warning")
  expect_identical(x$documents$warning_count, 1L)
  expect_identical(x$documents$error_count, 0L)
  # The group's `Disallow: /blog/search/` also gets the bare-allowed
  # rule_slash_split info on the same line (ROBO-roypaoox). The
  # `User-agent: *` group gets the wildcard_group_not_obeyed info
  # (ROBO-frmysrfv).
  expect_identical(x$diagnostics$code,
                   c("wildcard_disallows_not_inherited",
                     "wildcard_group_not_obeyed", "rule_slash_split"))
  expect_identical(x$diagnostics$severity, c("warning", "info", "info"))
  expect_identical(x$diagnostics$line, c(8L, 1L, 8L))
  expect_identical(x$diagnostics$directive, rep("user-agent", 3L))
  expect_identical(x$diagnostics$raw_text,
                   c("User-agent: Bingbot", "User-agent: *",
                     "User-agent: Bingbot"))
  expect_identical(x$diagnostics$message, c(paste0(
    "Bingbot obeys only this group, so these `User-agent: *` Disallows ",
    "do not apply to it: Disallow: /wp-admin/* (line 2), ",
    "Disallow: /tickets/satisfaction/* (line 3), ",
    "Disallow: /conversations/satisfaction/* (line 4), ",
    "Disallow: /a/* (line 5), Disallow: /b/* (line 6).", wi_warn_tail()
  ), paste0(
    "`User-agent: *` does not stop ChatGPT's page fetches (ChatGPT-User): ",
    "they follow only a group naming `OAI-SearchBot`, and this file has ",
    "none. This is inferred for this file: ChatGPT-User was probed beside ",
    "groups naming `ChatGPT-User`, `GPTBot`, `ChatGPT`, `OpenAI`, `OAI` and ",
    "`*`, not beside a group naming another crawler."
  ), paste0(
    "The Disallow on line 9 blocks the URL '/blog/search/', but ",
    "'/blog/search' stays allowed. A server redirect between the two URLs ",
    "changes what a crawler reaches."
  )))
  expect_false(any(grepl("probably|mistake|intend", x$diagnostics$message)))
})

test_that("a rule-free named group lists every * rule", {
  rows <- wi_warn("User-agent: *\nDisallow: /x\nUser-agent: Bingbot\n")
  expect_identical(rows$line, 3L)
  expect_identical(rows$message, paste0(
    "Bingbot obeys only this group, so this `User-agent: *` Disallow ",
    "does not apply to it: Disallow: /x (line 2). This group holds no ",
    "Disallow, so it blocks nothing for it.", wi_warn_tail(1L)
  ))
  # Directly before `User-agent: *` it is a mixed group, not a rule-free one.
  expect_identical(
    nrow(wi_rows("User-agent: Bingbot\nUser-agent: *\nDisallow: /x\n")), 0L
  )
})

test_that("a named group holding every * rule gets no row", {
  for (body in c(
    wi_lines("User-agent: *", "Disallow: /a", "Allow: /a/b",
             "User-agent: Bingbot", "Disallow: /a", "Allow: /a/b"),
    wi_lines("User-agent: *", "Disallow: /a",
             "User-agent: Bingbot", "Disallow: /a", "Disallow: /extra"),
    wi_lines("User-agent: Bingbot", "Disallow: /a",
             "User-agent: msnbot", "Disallow: /b")
  )) {
    expect_identical(nrow(wi_rows(body)), 0L, label = body)
  }
})

test_that("a missing Allow is listed", {
  rows <- wi_rows(wi_lines(
    "User-agent: *", "Disallow: /a", "Allow: /a/b",
    "User-agent: Bingbot", "Disallow: /a"
  ))
  expect_match(rows$message, paste0(
    "so this `User-agent: *` rule does not apply to it: Allow: /a/b ",
    "(line 3)."
  ), fixed = TRUE)
})

test_that("agents of one group with the same loss share one row", {
  rows <- wi_warn(wi_lines(
    "User-agent: *", "Disallow: /a",
    "User-agent: Bingbot", "User-agent: msnbot", "User-agent: Slurp",
    "Disallow: /x"
  ))
  expect_identical(rows$line, 3L)
  expect_match(rows$message, "^Bingbot, msnbot and Slurp obey only this ")
  expect_match(rows$message, "does not apply to them: Disallow: /a",
               fixed = TRUE)
  expect_match(wi_warn(wi_lines(
    "User-agent: *", "Disallow: /a",
    "User-agent: Bingbot", "User-agent: msnbot", "Disallow: /x"
  ))$message, "^Bingbot and msnbot obey ")
})

test_that("groups naming the same agent merge", {
  together <- wi_lines(
    "User-agent: *", "Disallow: /a", "Disallow: /b",
    "User-agent: Bingbot", "Disallow: /a",
    "User-agent: Other", "Disallow: /a", "Disallow: /b",
    "User-agent: Bingbot", "Disallow: /b"
  )
  expect_identical(nrow(wi_rows(together)), 0L)

  partial <- wi_warn(wi_lines(
    "User-agent: *", "Disallow: /a", "Disallow: /b", "Disallow: /c",
    "User-agent: Bingbot", "Disallow: /a",
    "User-agent: Bingbot", "Disallow: /b"
  ))
  expect_identical(partial$line, 5L)
  expect_identical(partial$message, paste0(
    "Bingbot obeys only the groups that name it, so this ",
    "`User-agent: *` Disallow does not apply to it: Disallow: /c (line 4).",
    wi_warn_tail(1L, one = FALSE)
  ))
})

test_that("agents first named together with different losses get a row each", {
  found <- wi_found(
    "User-agent: *", "Disallow: /a", "Disallow: /b",
    "User-agent: Bingbot", "User-agent: msnbot", "Disallow: /x",
    "User-agent: msnbot", "Disallow: /a"
  )
  expect_length(found, 2L)
  expect_identical(vapply(found, `[[`, 1L, "line"), c(4L, 4L))
  expect_identical(vapply(found, `[[`, "", "agents"), c("Bingbot", "msnbot"))
  expect_identical(found[[1L]]$missing, 2:3)
  expect_identical(found[[2L]]$missing, 3L)
})

test_that("a mixed group gives its rules to the named agent too", {
  rows <- wi_warn(wi_lines(
    "User-agent: *", "User-agent: Bingbot", "Disallow: /a",
    "User-agent: *", "Disallow: /b"
  ))
  expect_identical(rows$line, 1L)
  expect_identical(rows$raw_text, "User-agent: *")
  expect_match(rows$message, paste0(
    "so this `User-agent: *` Disallow does not apply to it: Disallow: /b ",
    "(line 5)."
  ), fixed = TRUE)
})

test_that("global and named lines follow the Google matcher", {
  # `* foo` is global; `*bot` names no crawler, so its group is skipped.
  rows <- wi_warn(wi_lines(
    "User-agent: * foo", "Disallow: /a",
    "User-agent: *bot", "Disallow: /z",
    "User-agent: Googlebot/2.1", "Disallow: /x",
    "User-agent: googlebot", "Disallow: /y"
  ))
  expect_identical(rows$line, 5L)
  # Named as written, by the value the token spells whole (ROBO-txnzyugl).
  expect_match(rows$message, "^googlebot obeys only the groups that name it")
  expect_match(rows$message, "this `User-agent: *` Disallow does not ",
               fixed = TRUE)
})

test_that("`*` followed by any isspace byte is global, as in the matcher", {
  for (space in c("\t", "\v", "\f")) {
    body <- wi_lines(paste0("User-agent: *", space, "foo"), "Disallow: /q",
                     "User-agent: Bingbot", "Disallow: /x")
    rows <- wi_warn(body)
    expect_identical(rows$line, 3L, label = body)
    expect_match(rows$message, "to it: Disallow: /q (line 2).", fixed = TRUE,
                 label = body)
    x <- allowed_by_robots_text(body, "https://x.com/q", "foo")
    expect_false(x$results$allowed, label = body)
  }
})

test_that("agents named together in several groups are named as them", {
  rows <- wi_rows(wi_lines(
    "User-agent: *", "Disallow: /a", "Disallow: /b",
    "User-agent: Bingbot", "User-agent: msnbot", "Disallow: /x",
    "User-agent: msnbot", "User-agent: Bingbot", "Disallow: /a"
  ))
  expect_identical(rows$line, 4L)
  expect_identical(rows$message, paste0(
    "Bingbot and msnbot obey only the groups that name them, so this ",
    "`User-agent: *` Disallow does not apply to them: Disallow: /b ",
    "(line 3).", wi_warn_tail(1L, one = FALSE)
  ))
})

test_that("rule values in the message show control bytes escaped", {
  body <- c(charToRaw("User-agent: *\nDisallow: /a"), as.raw(c(0x01, 0x1b)),
            charToRaw("[31mb\tc\nUser-agent: Bingbot\nDisallow: /x\n"))
  rows <- robots_validate_text(body)$diagnostics
  # The tab is inside the value, so rule_inner_whitespace (ROBO-dlgeqluf)
  # flags the line too, ahead of the group check. The 0x01 and 0x1B bytes add
  # rule_control_character (ROBO-rrzsktxc) on the same line. The
  # `User-agent: *` group gets wildcard_group_not_obeyed (ROBO-frmysrfv).
  expect_identical(
    rows$code,
    c("rule_inner_whitespace", "rule_control_character",
      "wildcard_disallows_not_inherited", "wildcard_group_not_obeyed")
  )
  expect_match(rows$message, "^[ -~]*$")
  wildcard <- rows[rows$code == "wildcard_disallows_not_inherited", ,
                   drop = FALSE]
  expect_match(wildcard$message, "Disallow: /a\\x01\\x1B[31mb\\tc (line 2)",
               fixed = TRUE)
})

test_that("case folds under ascii_lower and a non-ASCII token is skipped", {
  rows <- wi_rows(wi_lines(
    "User-agent: *", "Disallow: /a",
    "User-agent: BINGBOT", "Disallow: /x",
    "User-agent: bingbot", "Disallow: /a"
  ))
  expect_identical(nrow(rows), 0L)

  body <- c(charToRaw("User-agent: *\nDisallow: /a\nUser-agent: "),
            as.raw(0xff), charToRaw("bot\nDisallow: /x\n"))
  expect_no_warning(x <- robots_validate_text(body))
  expect_false("wildcard_rules_not_inherited" %in% x$diagnostics$code)

  body <- c(charToRaw("User-agent: *\nDisallow: /a\nUser-agent: Bot"),
            as.raw(0xff), charToRaw("\nDisallow: /x\n"))
  expect_no_warning(x <- robots_validate_text(body))
  # The inheritance row, not the `User-agent: *` group's
  # wildcard_group_not_obeyed row (ROBO-frmysrfv).
  rows <- x$diagnostics[x$diagnostics$code %in% c(
    "wildcard_rules_not_inherited", "wildcard_disallows_not_inherited"
  ), , drop = FALSE]
  expect_identical(rows$code, "wildcard_disallows_not_inherited")
  # Named as written, ASCII-safe (ROBO-txnzyugl).
  expect_match(rows$message, "^Bot\\\\xFF obeys only this group")
})

test_that("a latin1 agent name is cut where the matcher cuts it", {
  body <- "User-agent: *\nDisallow: /a\nUser-agent: Bingb\xf6t\nDisallow: /x\n"
  Encoding(body) <- "latin1"
  rows <- wi_rows(body)
  expect_match(rows$message, "^Bingb\\\\xC3\\\\xB6t obeys only this group")
  x <- allowed_by_robots_text(body, "https://x.com/a", "Bingb")
  expect_true(x$results$allowed)
})

test_that("an explicit allow-all group gets no info row", {
  # ROBO-pbwijkdq: it lifts every `*` Disallow, so it gets the warning.
  for (rules in list("Disallow:", "Allow: /", c("Disallow:", "Allow: /"),
                     "Allow: /*", "Allow: /**", "Allow: *", "Allow: **",
                     "Allow: /*$", "Allow: *$", c("Disallow:", "Allow:"))) {
    body <- wi_lines("User-agent: *", "Disallow: /a", "User-agent: Bingbot",
                     rules)
    expect_identical(nrow(wi_rows(body, "wildcard_rules_not_inherited")), 0L,
                     label = body)
    expect_identical(nrow(wi_warn(body)), 1L, label = body)
  }
  for (rules in list("Allow:", "Allow: /$", "Allow: /*$*", "Allow: *$*",
                     c("Allow:", "Disallow: /z"))) {
    body <- wi_lines("User-agent: *", "Disallow: /a", "User-agent: Bingbot",
                     rules)
    expect_identical(nrow(wi_rows(body)), 1L, label = body)
  }
  x <- robots_validate_text(
    wi_lines("User-agent: *", "Disallow: /a", "User-agent: Bingbot", "Allow:")
  )
  expect_true("empty_rule_value" %in% x$diagnostics$code)
  # The exemption looks at the merged rules.
  rows <- wi_rows(wi_lines(
    "User-agent: *", "Disallow: /a", "Disallow: /b",
    "User-agent: Bingbot", "Disallow:",
    "User-agent: Bingbot", "Disallow: /a"
  ))
  expect_identical(rows$line, 4L)
  expect_match(rows$message, "Disallow: /b (line 3).", fixed = TRUE)
})

test_that("a trailing * is ignored in the comparison and $ is not", {
  for (value in c("/x*", "/x**")) {
    body <- wi_lines("User-agent: *", "Disallow: /x", "User-agent: Bingbot",
                     paste("Disallow:", value))
    expect_identical(nrow(wi_rows(body)), 0L, label = body)
  }
  rows <- wi_rows(wi_lines("User-agent: *", "Disallow: /x",
                           "User-agent: Bingbot", "Disallow: /x$"))
  expect_match(rows$message, "Disallow: /x (line 2).", fixed = TRUE)
  rows <- wi_rows(wi_lines("User-agent: *", "Disallow: *",
                           "User-agent: Bingbot", "Disallow:",
                           "Disallow: /y"))
  expect_match(rows$message, "Disallow: * (line 2).", fixed = TRUE)
  for (value in c("**", "/", "/*")) {
    body <- wi_lines("User-agent: *", "Disallow: *", "User-agent: Bingbot",
                     paste("Disallow:", value))
    expect_identical(nrow(wi_rows(body)), 0L, label = body)
  }
  # Bingbot disallows `/` but keeps a non-empty Allow, so it is not a full
  # block and `*$` is not moot: it must not be keyed as `/`. The Allow
  # reopens `/y`, so the lost rule is reported by
  # allow_reopens_wildcard_disallow (ROBO-cufxicmz), not this row.
  x <- robots_validate_text(wi_lines("User-agent: *", "Disallow: *$",
                                     "User-agent: Bingbot", "Disallow: /",
                                     "Allow: /y"))
  d <- x$diagnostics
  expect_match(d$message[d$code == "allow_reopens_wildcard_disallow"],
               "Disallow: *$ on line 2", fixed = TRUE)
  expect_false("wildcard_rules_not_inherited" %in% d$code)
  # Bingbot disallows `/` in full, and that lost Disallow adds nothing
  # (ROBO-bwpacxtq).
  expect_identical(nrow(wi_rows(wi_lines(
    "User-agent: *", "Disallow: *$", "User-agent: Bingbot", "Disallow: /"
  ))), 0L)
})

test_that("excluded rules are never listed", {
  rows <- wi_rows(wi_lines(
    "Disallow: /before", "User-agent: *", "Disallow:", "Disallow: /a",
    "Disallow: /a*", "User-agent: Bingbot", "Disallow: /x"
  ))
  expect_match(rows$message, paste0(
    "so this `User-agent: *` Disallow does not apply to it: Disallow: /a ",
    "(line 4)."
  ), fixed = TRUE)
  # A * group with only empty rules has nothing to lose.
  expect_identical(nrow(wi_rows(wi_lines(
    "User-agent: *", "Disallow:", "User-agent: Bingbot", "Disallow: /x"
  ))), 0L)
})

test_that("at most ten rules are listed", {
  star <- sprintf("Disallow: /r%02d", 1:12)
  found <- wi_found("User-agent: *", star, "User-agent: Bingbot",
                    "Disallow: /x")
  expect_length(found, 1L)
  expect_identical(found[[1L]]$missing, 2:13)
  expect_identical(found[[1L]]$agents, "Bingbot")
  expect_identical(found[[1L]]$line, 14L)
  expect_identical(found[[1L]]$message, paste0(
    "Bingbot obeys only this group, so these `User-agent: *` Disallows ",
    "do not apply to it: ",
    toString(sprintf("Disallow: /r%02d (line %d)", 1:10, 2:11)),
    ", and 2 more.", wi_warn_tail()
  ))
})

test_that("validation_groups() keeps the rules contract", {
  rules <- validation_groups(as.data.frame(
    robotstxtr_validation_parse_(charToRaw(wi_lines(
      "Disallow: /before", "User-agent: *", "Disallow:", "Allow: *",
      "Disallow: /**", "Disallow: /x*", "Disallow: /x*$", "Allow: /y"
    ))),
    stringsAsFactors = FALSE
  ))$rules
  expect_identical(rules$group, rep(1L, 6L))
  expect_identical(rules$line, 3:8)
  expect_identical(rules$empty, c(TRUE, rep(FALSE, 5L)))
  expect_identical(rules$key, c(
    NA, "allow /", "disallow /", "disallow /x", "disallow /x*$", "allow /y"
  ))
  expect_identical(rules$value[2:3], c("*", "/**"))
})

test_that("a body cut at max_bytes is not checked", {
  x <- validate_document_bytes(
    charToRaw(wi_tidio), "s", "supplied", max_bytes = 100L,
    body_truncated = TRUE
  )
  expect_identical(x$diagnostics$code, "body_truncated")
})

test_that("the check sits beside no_rules without overlapping it", {
  x <- robots_validate_text("User-agent: *\nDisallow: /x\nUser-agent: b\n")
  expect_identical(x$diagnostics$code, c("wildcard_disallows_not_inherited",
                                         "wildcard_group_not_obeyed"))
  x <- robots_validate_text("User-agent: Bingbot\n\nUser-agent: *\n")
  expect_identical(x$diagnostics$code, "no_rules")
  for (body in list(raw(), "# only a comment\n")) {
    x <- robots_validate_text(body)
    expect_identical(x$diagnostics$code, "no_rules")
  }
})

test_that("a NUL inside a * rule lists Google's reading of it", {
  # The parser and Google's matcher read `/a` (ROBO-pvqrfvol); the
  # package's Bing and Yandex matchers read `/a\0b`, so the finding names
  # Google (ROBO-xuusttbp).
  body <- c(charToRaw("User-agent: *\nDisallow: /a"), as.raw(0),
            charToRaw("b\nUser-agent: Bingbot\nDisallow: /x\n"))
  d <- robots_validate_text(body)$diagnostics
  expect_identical(paste0(d$code, "@", d$line),
                   c("nul_byte@2", "rule_cut_by_nul@2",
                     "wildcard_disallows_not_inherited@3",
                     "wildcard_group_not_obeyed@1"))
  expect_match(d$message[[3L]], "/a", fixed = TRUE)
  expect_match(d$message[[3L]], "This is Google's reading", fixed = TRUE)
})

test_that("a large document keeps every message capped", {
  star <- sprintf("Disallow: /s%03d", 1:500)
  tokens <- paste0("bot", outer(letters[1:20], letters[1:10], paste0))
  named <- as.vector(rbind(paste("User-agent:", tokens), "Disallow: /x"))
  found <- wi_found("User-agent: *", star, named)
  expect_length(found, 200L)
  for (item in found) {
    expect_length(item$missing, 500L)
    expect_match(item$message, ", and 490 more.", fixed = TRUE)
  }
})

test_that("a * group's blanket Allow is not listed as lost (ROBO-gkuuwbgc)", {
  # A `*` Allow matching every path is not listed, because the named group's
  # own rules are what the crawler follows (the tie case is below).
  rows <- wi_rows(wi_lines(
    "User-agent: *", "Allow: /", "User-agent: ExampleBot",
    "Disallow: /private/"
  ))
  expect_identical(nrow(rows), 0L)
  for (value in c("Allow: /*", "Allow: /**", "Allow: *", "Allow: **",
                  "Allow: /*$", "Allow: *$", "Allow: /**$")) {
    body <- wi_lines("User-agent: *", value, "User-agent: ExampleBot",
                     "Disallow: /private/")
    expect_identical(nrow(wi_rows(body)), 0L, label = body)
  }
  # An empty Allow in the named group changes nothing, so nothing is listed.
  rows <- wi_rows(wi_lines("User-agent: *", "Allow: /",
                           "User-agent: ExampleBot", "Allow:"))
  expect_identical(nrow(rows), 0L)
  # `/$` matches only `/`, so it is still compared.
  body <- wi_lines("User-agent: *", "Allow: /$", "User-agent: ExampleBot",
                   "Disallow: /private/")
  rows <- wi_rows(body)
  expect_identical(nrow(rows), 1L)
  expect_match(rows$message, "Allow: /$ (line 2).", fixed = TRUE)
  # A `$` before the end is literal, so these match only paths containing `$`.
  for (value in c("Allow: /*$*", "Allow: *$*")) {
    body <- wi_lines("User-agent: *", value, "User-agent: ExampleBot",
                     "Disallow: /private/")
    rows <- wi_rows(body)
    expect_identical(nrow(rows), 1L, label = body)
    expect_match(rows$message, paste0(value, " (line 2)."), fixed = TRUE,
                 label = body)
  }
})

test_that("a named group whose only rule is a $-anchored every-path Allow", {
  # No info row, like `Allow: /`; it lifts the `*` Disallow, so it warns
  # (ROBO-pbwijkdq).
  body <- wi_lines("User-agent: *", "Disallow: /x", "User-agent: ExampleBot",
                   "Allow: /*$")
  expect_identical(nrow(wi_rows(body, "wildcard_rules_not_inherited")), 0L)
  expect_identical(nrow(wi_warn(body)), 1L)
  # `/*$*` is not every path, so the group is not exempt.
  body <- wi_lines("User-agent: *", "Disallow: /x", "User-agent: ExampleBot",
                   "Allow: /*$*")
  expect_identical(nrow(wi_rows(body)), 1L)
})

test_that("a named Disallow: / keeps a * blanket Allow silent", {
  # Inherited, `Allow: /` would win the tie with `Disallow: /` and open every
  # path. ExampleBot does not inherit it, so its own block holds: nothing is
  # listed and the path stays blocked.
  for (value in c("Allow: /", "Allow: /*$")) {
    body <- wi_lines("User-agent: *", value, "User-agent: ExampleBot",
                     "Disallow: /")
    expect_identical(nrow(wi_rows(body)), 0L, label = body)
    x <- allowed_by_robots_text(body, "https://x.com/abc", "ExampleBot")
    expect_false(x$results$allowed, label = body)
  }
})

test_that("a real * rule beside a blanket * Allow is still listed", {
  body <- wi_lines("User-agent: *", "Allow: /", "Disallow: /tmp/",
                   "User-agent: ExampleBot", "Disallow: /private/")
  rows <- wi_rows(body)
  expect_identical(rows$line, 4L)
  expect_identical(rows$message, paste0(
    "ExampleBot obeys only this group, so this `User-agent: *` Disallow ",
    "does not apply to it: Disallow: /tmp/ (line 3).", wi_warn_tail(1L)
  ))
  found <- wi_found(
    "User-agent: *", "Allow: /", "Disallow: /tmp/",
    "User-agent: ExampleBot", "Disallow: /private/"
  )
  expect_length(found, 1L)
  expect_identical(found[[1L]]$missing, 3L)
})

test_that("a real * Allow exception beside a blanket * Allow is listed", {
  rows <- wi_rows(wi_lines(
    "User-agent: *", "Allow: /", "Disallow: /a", "Allow: /a/b",
    "User-agent: ExampleBot", "Disallow: /a"
  ))
  expect_identical(rows$line, 5L)
  expect_match(rows$message, paste0(
    "so this `User-agent: *` rule does not apply to it: Allow: /a/b ",
    "(line 4)."
  ), fixed = TRUE)
})

for (locale in readLines(test_path("fixtures", "case-folding-locales.txt"))) {
  test_that(paste("agent names merge the same under", locale), {
    old <- Sys.getlocale("LC_CTYPE")
    on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
    set <- suppressWarnings(Sys.setlocale("LC_CTYPE", locale))
    skip_if_not(identical(set, locale), paste(locale, "is not available"))
    rows <- wi_rows(wi_lines(
      "User-agent: *", "Disallow: /a", "Disallow: /b",
      "User-agent: ID-Bot", "Disallow: /a",
      "User-agent: id-bot", "Disallow: /b"
    ))
    expect_identical(nrow(rows), 0L)
  })
}
