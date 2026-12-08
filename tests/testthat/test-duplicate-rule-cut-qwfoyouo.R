# ROBO-qwfoyouo: Google's matcher cuts a User-agent value at its first
# character outside letters, `_` and `-`, so `Foo web spider` and `Foo blog`
# both name `Foo` there and their groups merge. A duplicate_rule row that
# exists only through that merge says so; a duplicate across groups naming
# the same uncut crawler keeps today's row. Fixtures are synthetic.

dc_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

dc_rows <- function(body, code = "duplicate_rule") {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == code, , drop = FALSE]
}

dc_plain <- function(first_line, type = "Disallow") {
  sprintf("Rule has no effect: line %d already has the same %s.",
          first_line, type)
}

# Three groups whose values Google reads as `Foo`, sharing two rules.
dc_cut_shape <- dc_lines(
  "User-agent: Foo web spider", "Disallow: /a", "Disallow: /b", "",
  "User-agent: Foo blog", "Disallow: /a", "Disallow: /b", "",
  "User-agent: Foo News Spider", "Disallow: /a", "Disallow: /b"
)

test_that("groups merged by a cut draw duplicate_rule rows", {
  d <- dc_rows(dc_cut_shape)
  expect_identical(d$line, c(6L, 7L, 10L, 11L))
  expect_identical(d$severity, rep("info", 4L))
})

# `read_as` is the written values and the token, as the message lists them;
# `apart` names the engines whose backend evaluates the token, or none.
dc_apart <- c(
  none = paste("A matcher that compares the whole User-agent value keeps",
               "the groups apart"),
  bing = paste("The package's Bing matcher compares the whole value and",
               "keeps the groups apart"),
  yandex = paste("The package's Yandex matcher merges only groups with the",
                 "same whole value and keeps the groups apart"),
  both = paste("The package's Bing matcher compares the whole value, and its",
               "Yandex matcher merges only groups with the same whole value;",
               "both keep the groups apart")
)

dc_cut <- function(first_line, read_as, type = "Disallow", apart = "none") {
  sprintf(paste0(
    "This %s repeats line %d only for Google's matcher, which reads %s ",
    "and merges their groups. %s, so there it is not a repeat; see the ",
    "user_agent_cut rows."
  ), type, first_line, read_as, dc_apart[[apart]])
}

test_that("a repeat only through the cut merge says so", {
  d <- dc_rows(dc_cut_shape)
  two <- "'Foo web spider' and 'Foo blog' as one token, 'Foo',"
  three <- paste("'Foo web spider', 'Foo blog' and 'Foo News Spider' as",
                 "one token, 'Foo',")
  expect_identical(d$message, c(dc_cut(2L, two), dc_cut(3L, two),
                                dc_cut(2L, three), dc_cut(3L, three)))
  for (message in d$message) {
    expect_no_match(message, "no effect|delete|remove")
    expect_match(message, "^[ -~]*$")
  }
})

test_that("an Allow names its own directive", {
  d <- dc_rows(dc_lines(
    "User-agent: Foo/1.0", "Allow: /a", "Disallow: /", "",
    "User-agent: Foo/2.0", "Allow: /a", "Disallow: /"
  ))
  read_as <- "'Foo/1.0' and 'Foo/2.0' as one token, 'Foo',"
  expect_identical(d$line, c(6L, 7L))
  expect_identical(d$message, c(dc_cut(2L, read_as, "Allow"),
                                dc_cut(3L, read_as)))
})

test_that("at most five written values are named, then a count", {
  d <- dc_rows(dc_lines(
    sprintf("User-agent: Foo %d\nDisallow: /a\nDisallow: /b\n", 1:7)
  ))
  # Past five, the repeat's own value stays among those named.
  last <- d[d$line == max(d$line), , drop = FALSE]
  expect_identical(last$message, dc_cut(
    3L, paste("'Foo 1', 'Foo 2', 'Foo 3', 'Foo 4', 'Foo 7' and 2 more as",
              "one token, 'Foo',")
  ))
  six <- d[d$line == 22L, , drop = FALSE]
  expect_identical(six$message, dc_cut(
    2L, paste("'Foo 1', 'Foo 2', 'Foo 3', 'Foo 4', 'Foo 6' and 1 more as",
              "one token, 'Foo',")
  ))
  five <- d[d$line == 19L, , drop = FALSE]
  expect_identical(five$message, dc_cut(
    3L, paste("'Foo 1', 'Foo 2', 'Foo 3', 'Foo 4' and 'Foo 5' as",
              "one token, 'Foo',")
  ))
})

test_that("a group's other tokens are not named", {
  # `Baz x` and `Baz y` also cut to one token, but the repeat's group names
  # only `Foo b`.
  d <- dc_rows(dc_lines(
    "User-agent: Foo a", "User-agent: Baz x", "Disallow: /a", "Disallow: /z",
    "", "User-agent: Baz y", "Disallow: /a", "Disallow: /q", "",
    "User-agent: Foo b", "Disallow: /a"
  ))
  expect_identical(d$line, c(7L, 11L))
  expect_identical(d$message, c(
    dc_cut(3L, "'Baz x' and 'Baz y' as one token, 'Baz',"),
    dc_cut(3L, "'Foo a' and 'Foo b' as one token, 'Foo',")
  ))
})

test_that("values differing only in ASCII case are named once", {
  d <- dc_rows(dc_lines(
    "User-agent: Foo a", "Disallow: /a", "Disallow: /z", "",
    "User-agent: foo A", "Disallow: /q", "Disallow: /r", "",
    "User-agent: Foo b", "Disallow: /a"
  ))
  expect_identical(d$line, 10L)
  expect_identical(d$message,
                   dc_cut(2L, "'Foo a' and 'Foo b' as one token, 'Foo',"))
})

test_that("only the values of a token the cut merges are named", {
  # Both groups name `Bar` whole, so a whole-value reader merges them too:
  # the plain text.
  d <- dc_rows(dc_lines(
    "User-agent: Foo a", "User-agent: Bar", "Disallow: /a", "Disallow: /z",
    "", "User-agent: Foo b", "User-agent: Bar", "Disallow: /a"
  ))
  expect_identical(d$message, dc_plain(3L))
  # Both tokens are named when the cut merges both.
  d <- dc_rows(dc_lines(
    "User-agent: Foo a", "User-agent: Bar a", "Disallow: /a", "Disallow: /z",
    "", "User-agent: Foo b", "User-agent: Bar b", "Disallow: /a"
  ))
  expect_identical(d$message, dc_cut(3L, paste(
    "'Foo a', 'Bar a', 'Foo b' and 'Bar b' as the tokens 'Foo' and 'Bar',"
  )))
  # A line reading no token (`1bot`, `2bot`) names none.
  d <- dc_rows(dc_lines(
    "User-agent: Foo a", "User-agent: 2bot", "Disallow: /a", "Disallow: /z",
    "", "User-agent: Foo b", "User-agent: 1bot", "Disallow: /a"
  ))
  expect_identical(d$line, 8L)
  expect_identical(d$message,
                   dc_cut(3L, "'Foo a' and 'Foo b' as one token, 'Foo',"))
})

test_that("every token named shows one of the repeat group's values", {
  d <- dc_rows(dc_lines(
    sprintf("User-agent: Foo %d\nDisallow: /a\nDisallow: /q\n", 1:5),
    "User-agent: Bar a", "Disallow: /a", "Disallow: /q", "",
    "User-agent: Foo z", "User-agent: Bar b", "Disallow: /a"
  ))
  last <- d[d$line == 27L, , drop = FALSE]
  expect_identical(last$message, dc_cut(2L, paste(
    "'Foo 1', 'Foo 2', 'Foo 3', 'Foo z', 'Bar b' and 3 more as the tokens",
    "'Foo' and 'Bar',"
  )))
})

test_that("at most five tokens are named, then a count", {
  tokens <- c("Ta", "Tb", "Tc", "Td", "Te", "Tf")
  d <- dc_rows(dc_lines(
    paste("User-agent:", tokens, "x"), "Disallow: /a", "Disallow: /z", "",
    paste("User-agent:", tokens, "y"), "Disallow: /a"
  ))
  expect_identical(d$line, 16L)
  expect_identical(d$message, dc_cut(7L, paste(
    "'Ta y', 'Tb y', 'Tc y', 'Td y', 'Te y' and 7 more as the tokens 'Ta',",
    "'Tb', 'Tc', 'Td', 'Te' and 1 more,"
  )))
})

test_that("a written value is named as raw_text renders it", {
  body <- c(charToRaw("User-agent: Foo"), as.raw(0xe9),
            charToRaw("\nDisallow: /a\nDisallow: /z\n\nUser-agent: Foo bar\n"),
            charToRaw("Disallow: /a\n"))
  d <- dc_rows(body)
  expect_identical(d$line, 6L)
  expect_identical(d$message,
                   dc_cut(2L, "'Foo\\xE9' and 'Foo bar' as one token, 'Foo',"))
  # A value written as the text `\xE9` is another value than the byte.
  body <- c(charToRaw("User-agent: Foo"), as.raw(0xe9),
            charToRaw("\nDisallow: /a\nDisallow: /z\n\n"),
            charToRaw("User-agent: Foo\\xE9\nDisallow: /a\n"))
  expect_identical(dc_rows(body)$message,
                   dc_cut(2L, "'Foo\\xE9' and 'Foo\\xE9' as one token, 'Foo',"))
  # Values differing only in ASCII case are one whole value: the groups
  # share it and merge for a whole-value reader too.
  d <- dc_rows(dc_lines(
    "User-agent: Foo a", "Disallow: /a", "Disallow: /z", "",
    "User-agent: FOO A", "User-agent: Foo b", "Disallow: /a", "Disallow: /y",
    "", "User-agent: Foo a", "User-agent: Foo b", "Disallow: /a"
  ))
  expect_identical(d$line, c(7L, 12L))
  expect_identical(d$message, dc_plain(c(2L, 2L)))
})

test_that("a NUL in the file keeps Google's reading note", {
  body <- c(charToRaw(dc_cut_shape), as.raw(0), charToRaw("x\n"))
  d <- dc_rows(body)
  expect_identical(d$line, c(6L, 7L, 10L, 11L))
  expect_true(all(endsWith(d$message, paste0(
    "see the user_agent_cut rows. This is Google's reading, which ends each ",
    "line at its first NUL."
  ))))
})

test_that("a body cut at max_bytes is still checked", {
  body <- charToRaw(paste0(dc_cut_shape, "Disallow: /later-",
                           strrep("x", 200L), "\n"))
  n <- length(charToRaw(dc_cut_shape)) + 10L
  x <- validate_document_bytes(body[seq_len(n)], "s", "supplied",
                               max_bytes = n, body_truncated = TRUE)
  d <- x$diagnostics[x$diagnostics$code == "duplicate_rule", , drop = FALSE]
  expect_identical(d$line, c(6L, 7L, 10L, 11L))
  expect_match(d$message, "^This Disallow repeats line [23] only")
})

test_that("a large file of cut agents names every repeat", {
  rules <- sprintf("Disallow: /r%d", seq_len(20L))
  body <- dc_lines(unlist(lapply(seq_len(50L), function(i) {
    c(sprintf("User-agent: Foo %d", i), rules, "")
  })))
  d <- dc_rows(body)
  expect_identical(nrow(d), 49L * 20L)
  expect_match(d$message, "^This Disallow repeats line ")
  expect_identical(sum(grepl("and 45 more as one token, 'Foo',", d$message,
                             fixed = TRUE)), 20L)
})

test_that("the user_agent_cut rows do not depend on the repeated rules", {
  apart <- dc_lines(
    "User-agent: Foo web spider", "Disallow: /a", "Disallow: /b", "",
    "User-agent: Foo blog", "Disallow: /c", "Disallow: /d", "",
    "User-agent: Foo News Spider", "Disallow: /e", "Disallow: /f"
  )
  expect_identical(nrow(dc_rows(apart)), 0L)
  cut <- dc_rows(dc_cut_shape, "user_agent_cut")
  expect_identical(cut$line, c(1L, 5L, 9L))
  rownames(cut) <- NULL
  expect_identical(cut, dc_rows(apart, "user_agent_cut"))
})

test_that("a duplicate across uncut groups keeps today's text", {
  d <- dc_rows(dc_lines(
    "User-agent: Foo", "Disallow: /a", "", "User-agent: foo", "Disallow: /a"
  ))
  expect_identical(d$line, 5L)
  expect_identical(d$message, dc_plain(2L))
  # Within one group a cut value changes nothing: the line repeats there.
  d <- dc_rows(dc_lines("User-agent: Foo bar", "Disallow: /a",
                        "Disallow: /a"))
  expect_identical(d$line, 3L)
  expect_identical(d$message, dc_plain(2L))
  # The same cut value twice is the same crawler, cut or not.
  d <- dc_rows(dc_lines(
    "User-agent: Foo bar", "Disallow: /a", "", "User-agent: foo BAR",
    "Disallow: /a"
  ))
  expect_identical(d$line, 5L)
  expect_identical(d$message, dc_plain(2L))
})

test_that("a rule an uncut group already gives is a real duplicate", {
  # Line 9 repeats line 2 for `foo` with no cut, though the merge of
  # `Foo bar` into `foo` covers it too; line 5 repeats line 2 only through
  # that merge.
  d <- dc_rows(dc_lines(
    "User-agent: foo", "Disallow: /a", "", "User-agent: Foo bar",
    "Disallow: /a", "Disallow: /z", "", "User-agent: foo", "Disallow: /a"
  ))
  expect_identical(d$line, c(5L, 9L))
  expect_identical(d$message, c(
    dc_cut(2L, "'foo' and 'Foo bar' as one token, 'foo',"), dc_plain(2L)
  ))
})

test_that("Bing or Yandex is named only for a crawler its backend evaluates", {
  # The message's engine claim is checked on the backend it names: with line
  # 2's rule changed, the later group's rule does not reach that crawler.
  # Bing reads `bingbot.2` whole: a `.` is no B2 suffix.
  for (case in list(c("bingbot", "bingbot.2", "bing"),
                    c("AdIdxBot", "adidxbot 1.0", "bing"),
                    c("Yandex", "Yandex 2.0", "yandex"),
                    c("YandexBot", "YandexBot 2.0", "yandex"),
                    c("YandexAdditionalBot", "YandexAdditionalBot/1",
                      "yandex"))) {
    body <- function(first_rule) {
      dc_lines(paste("User-agent:", case[[1L]]), first_rule, "Disallow: /z",
               "", paste("User-agent:", case[[2L]]), "Disallow: /a",
               "Disallow: /q")
    }
    d <- dc_rows(body("Disallow: /a"))
    expect_identical(d$line, 6L, label = case[[2L]])
    expect_identical(d$message, dc_cut(2L, sprintf(
      "'%s' and '%s' as one token, '%s',", case[[1L]], case[[2L]], case[[1L]]
    ), apart = case[[3L]]), label = case[[2L]])
    for (rule in c("Disallow: /a", "Disallow: /zz")) {
      x <- robots_evaluate_text_v1(body(rule), "http://e.com/a", case[[1L]],
                                   case[[3L]], case[[3L]])$results
      expect_identical(x$matcher_status, "evaluated", label = case[[2L]])
      expect_identical(x$matched_line,
                       if (rule == "Disallow: /a") 2L else NA_integer_,
                       label = case[[2L]])
    }
  }
  # Yandex takes only the groups whose value is the longest prefix of
  # `YandexBot/3.0`: `YandexBot/3` here, so line 2's group is not merged in.
  body <- dc_lines("User-agent: YandexBot", "Disallow: /a", "Disallow: /z",
                   "", "User-agent: YandexBot/3", "Disallow: /a",
                   "Disallow: /q")
  d <- dc_rows(body)
  expect_identical(d$line, 6L)
  expect_identical(d$message, dc_cut(2L, paste(
    "'YandexBot' and 'YandexBot/3' as one token, 'YandexBot',"
  ), apart = "yandex"))
  x <- robots_evaluate_text_v1(body, c("http://e.com/a", "http://e.com/z"),
                               "YandexBot", "yandex", "yandex")$results
  expect_identical(x$url_decision, c("disallow", "allow"))
  expect_identical(x$matched_line, c(6L, NA_integer_))
  # Both engines, when the cut merges a token of each.
  d <- dc_rows(dc_lines(
    "User-agent: bingbot", "User-agent: Yandex", "Disallow: /a",
    "Disallow: /z", "", "User-agent: bingbot.2", "User-agent: Yandex 2.0",
    "Disallow: /a"
  ))
  expect_identical(d$message, dc_cut(3L, paste(
    "'bingbot', 'Yandex', 'bingbot.2' and 'Yandex 2.0' as the tokens",
    "'bingbot' and 'Yandex',"
  ), apart = "both"))
  # A crawler neither backend records gets the engine-neutral sentence.
  # Since ROBO-bqfdoimn both decide it by the core's generic mode, which
  # compares whole values as that sentence says: no group is `Foo` whole,
  # so none applies.
  for (backend in c("bing", "yandex")) {
    x <- robots_evaluate_text_v1(dc_cut_shape, "http://e.com/a", "Foo",
                                 backend, backend)$results
    expect_identical(x$matcher_status, "evaluated", label = backend)
    expect_identical(x$reason, "default_allow", label = backend)
    expect_identical(x$group_token, NA_character_, label = backend)
    expect_identical(x$group_selection_provenance, "project_behavior",
                     label = backend)
  }
  expect_true(all(endsWith(dc_rows(dc_cut_shape)$message, paste0(
    dc_apart[["none"]], ", so there it is not a repeat; see the ",
    "user_agent_cut rows."
  ))))
})

test_that("a group sharing a whole value merges for every matcher", {
  # The repeat's group also names `bingbot` (`Yandex`) whole, so the Bing
  # (Yandex) backend merges it with the earlier group: line 6 is a repeat
  # there too, and keeps the plain text. Without line 2's rule, line 6
  # decides.
  for (case in list(c("bingbot", "bingbot/2.0", "bing"),
                    c("Yandex", "Yandex 2.0", "yandex"))) {
    body <- function(first_rule) {
      dc_lines(paste("User-agent:", case[[1L]]), first_rule, "",
               paste("User-agent:", case[[1L]]),
               paste("User-agent:", case[[2L]]), "Disallow: /a")
    }
    d <- dc_rows(body("Disallow: /a"))
    expect_identical(d$line, 6L, label = case[[3L]])
    expect_identical(d$message, dc_plain(2L), label = case[[3L]])
    for (rule in c("Disallow: /a", "Disallow: /zz")) {
      x <- robots_evaluate_text_v1(body(rule), "http://e.com/a", case[[1L]],
                                   case[[3L]], case[[3L]])$results
      expect_identical(x$url_decision, "disallow", label = case[[3L]])
      expect_identical(x$matched_line,
                       if (rule == "Disallow: /a") 2L else 6L,
                       label = case[[3L]])
    }
  }
})

test_that("a bingbot value Bing reads through rule B2 merges for Bing too", {
  # `bingbot` then `/`, a space or `*` selects bingbot's group on Bing (rule
  # B2, ROBO-mtjcdmjm), so Google and Bing both merge the groups and line 6
  # repeats line 2 on each: the plain text, and no Google-only claim. With
  # line 2's rule changed, Bing reaches line 6's rule.
  for (second in c("bingbot/2.0", "bingbot spider", "bingbot*")) {
    body <- function(first_rule) {
      dc_lines("User-agent: bingbot", first_rule, "Disallow: /z", "",
               paste("User-agent:", second), "Disallow: /a", "Disallow: /q")
    }
    d <- dc_rows(body("Disallow: /a"))
    expect_identical(d$line, 6L, label = second)
    expect_identical(d$message, dc_plain(2L), label = second)
    expect_no_match(d$message, "only for Google", label = second)
    for (rule in c("Disallow: /a", "Disallow: /zz")) {
      x <- robots_evaluate_text_v1(body(rule), "http://e.com/a", "bingbot",
                                   "bing", "bing")$results
      expect_identical(x$matched_line,
                       if (rule == "Disallow: /a") 2L else 6L,
                       label = second)
    }
  }
  # Two B2 values merge with each other as well.
  d <- dc_rows(dc_lines(
    "User-agent: bingbot/1.0", "Disallow: /a", "Disallow: /z", "",
    "User-agent: BingBot spider", "Disallow: /a"
  ))
  expect_identical(d$message, dc_plain(2L))
})

test_that("a cut value Google reads no token from is a whole value", {
  d <- dc_rows(dc_lines(
    "User-agent: Foo", "Disallow: /a", "Disallow: /b", "", "User-agent: Foo",
    "User-agent: 1bot", "Disallow: /a"
  ))
  expect_identical(d$line, 7L)
  expect_identical(d$message, dc_plain(2L))
  # Shared only by `1bot`, the groups still merge for a whole-value reader.
  d <- dc_rows(dc_lines(
    "User-agent: Foo a", "User-agent: 1bot", "Disallow: /a", "Disallow: /b",
    "", "User-agent: Foo b", "User-agent: 1bot", "Disallow: /a"
  ))
  expect_identical(d$line, 8L)
  expect_identical(d$message, dc_plain(3L))
})

# The matchers, unchanged by this ticket. Each probe file has a second group
# whose value Google cuts to the first group's token and a rule only that
# group holds: `/y` is disallowed where the groups merge. The probed crawler
# token is letters only, as every backend refuses a value outside RFC 9309's
# identifier grammar, such as `bingbot/2.0`, as input.
dc_probe <- function(first, second, token, backend) {
  body <- dc_lines(paste("User-agent:", first), "Disallow: /x", "",
                   paste("User-agent:", second), "Disallow: /y")
  robots_evaluate_text_v1(body, c("http://e.com/x", "http://e.com/y"),
                          token, backend, backend)$results
}

test_that("Google's matcher merges groups whose values cut to one token", {
  for (pair in list(c("Googlebot", "Googlebot/2.1"),
                    c("bingbot", "bingbot/2.0"),
                    c("Yandex", "Yandex 2.0"))) {
    x <- dc_probe(pair[[1L]], pair[[2L]], pair[[1L]], "google")
    expect_identical(x$url_decision, c("disallow", "disallow"),
                     label = toString(pair))
    expect_identical(x$matched_line, c(2L, 5L), label = toString(pair))
  }
  x <- allowed_by_robots_text(dc_cut_shape, "http://e.com/a", "Foo")
  expect_false(x$results$allowed)
  expect_identical(x$results$matched_line, 2L)
})

test_that("Yandex keeps those groups apart; Bing merges a bingbot suffix", {
  # `bingbot` then `/`, a space or `*` selects bingbot's group (rule B2,
  # ROBO-mtjcdmjm), so Bing merges these and disallows /y too.
  for (second in c("bingbot/2.0", "bingbot spider", "bingbot*")) {
    x <- dc_probe("bingbot", second, "bingbot", "bing")
    expect_identical(x$url_decision, c("disallow", "disallow"),
                     label = second)
    expect_identical(x$matched_line, c(2L, 5L), label = second)
  }
  for (second in c("Yandex 2.0", "Yandex/2.0", "Yandex spider")) {
    x <- dc_probe("Yandex", second, "Yandex", "yandex")
    expect_identical(x$url_decision, c("disallow", "allow"), label = second)
    expect_identical(x$matched_line, c(2L, NA), label = second)
  }
  # Neither backend evaluates a crawler going by the full cut value: since
  # ROBO-bqfdoimn such a token is outside the RFC 9309 grammar and refused
  # as input before either core.
  for (probe in list(c("bingbot", "bingbot/2.0", "bing"),
                     c("Yandex", "Yandex 2.0", "yandex"))) {
    x <- dc_probe(probe[[1L]], probe[[2L]], probe[[2L]], probe[[3L]])
    expect_identical(x$matcher_status, rep("not_evaluated", 2L))
    expect_identical(x$reason, rep("input_invalid", 2L))
    expect_identical(x$error_class, rep("robots_invalid_product_token", 2L))
  }
})

# duplicate_rule_diagnostics() on `body`, as a function of no arguments for
# helper-timing-guard.R (ROBO-dbvmxcfw keeps the validator linear;
# ROBO-jbnizugl makes the guard robust to load). The body is parsed and
# grouped beforehand, so only the check is timed.
dc_time_check <- function(body) {
  groups <- validation_groups(as.data.frame(
    robotstxtr_validation_parse_(charToRaw(body)), stringsAsFactors = FALSE
  ))
  function() duplicate_rule_diagnostics(groups)
}

# Letter-only tokens: Ta, Tb, ..., Tba, ...
dc_letters <- function(n) {
  paste0("T", chartr("0123456789", "abcdefghij", seq_len(n)))
}

# Each shape's `body` at `n`: every repeat is one only through the cut. `n`
# is the small size of the linear-time guard, chosen so its run takes at
# least twice the 0.01 s floor. "Fails at" is where that guard fails, in
# helper-timing-guard.R's terms: r, the quadratic cost over the linear cost
# at the small size, and the same at n = 1000, where the guard this
# replaces (4x, a 6x bound) failed at 0.2.
dc_shapes <- list(
  # Two groups of `n` cut agents sharing `n` rules. Fails at r > 0.141,
  # 0.047 at 1000.
  two_groups = list(
    body = function(n) {
      agents <- function(tag) sprintf("User-agent: Foo %s%d", tag, seq_len(n))
      rules <- sprintf("Disallow: /r%d", seq_len(n))
      dc_lines(agents("a"), rules, "", agents("b"), rules)
    },
    n = 3000L
  ),
  # `n` groups whose values all cut to `Foo`. Fails at r > 0.141, 0.047 at
  # 1000: a quadratic count of each token's values up to each line, R-level
  # per line, costs about 0.06 here at 1000, under 0.141 at 2000.
  one_token = list(
    body = function(n) {
      dc_lines(sprintf("User-agent: Foo %d\nDisallow: /r\nDisallow: /s",
                       seq_len(n)))
    },
    n = 3000L
  ),
  # `n` tokens, each in groups `<token> a` and `<token> b`. Fails at
  # r > 0.141.
  many_tokens = list(
    body = function(n) {
      tokens <- dc_letters(n)
      dc_lines(sprintf(
        "User-agent: %s a\nDisallow: /r\nDisallow: /s\nUser-agent: %s b\n%s",
        tokens, tokens, "Disallow: /r\nDisallow: /s"
      ))
    },
    n = 1000L
  )
)

for (shape in names(dc_shapes)) {
  test_that(paste("cut-only rows cost time linear in the file:", shape), {
    skip_on_cran()
    skip_timing_tier()
    # Eight times the file, timed interleaved, best of five: linear is about
    # 8x the time and quadratic 64x; the bound is 8^1.3, about 14.9x.
    x <- dc_shapes[[shape]]
    expect_linear_time(dc_time_check(x$body(x$n)),
                       dc_time_check(x$body(8L * x$n)),
                       label = shape, ratio = 8)
  })
}

for (locale in readLines(test_path("fixtures", "case-folding-locales.txt"))) {
  test_that(paste("whole values compare the same under", locale), {
    old <- Sys.getlocale("LC_CTYPE")
    on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
    set <- suppressWarnings(Sys.setlocale("LC_CTYPE", locale))
    skip_if_not(identical(set, locale), paste(locale, "is not available"))
    same <- dc_rows(dc_lines(
      "User-agent: ID-Bot i", "Disallow: /x", "", "User-agent: id-bot I",
      "Disallow: /x"
    ))
    expect_identical(same$message, dc_plain(2L))
    apart <- dc_rows(dc_lines(
      "User-agent: ID-Bot i", "Disallow: /x", "", "User-agent: id-bot j",
      "Disallow: /x"
    ))
    expect_identical(apart$message, dc_cut(
      2L, "'ID-Bot i' and 'id-bot j' as one token, 'ID-Bot',"
    ))
  })
}
