# Validator group-structure contracts: missing/empty User-agent, orphan rules,
# duplicate/repeated/identical groups, stacked-group joins across blank or
# non-rule lines, wildcard inheritance, and partial agent-family coverage.

skip_on_cran()

vg_case <- function(body, code, line = NULL) {
  d <- robots_validate_text(body)$diagnostics
  rows <- d[d$code == code, , drop = FALSE]
  expect_gt(nrow(rows), 0L, label = code)
  expect_true(all(nzchar(rows$message, keepNA = TRUE)), label = code)
  expect_true(all(validUTF8(rows$message)), label = code)
  expect_false(anyNA(rows$severity), label = code)
  if (!is.null(line)) {
    expect_true(all(line %in% rows$line), label = code)
  }
  rows
}

test_that("missing, empty and orphan User-agent diagnostics trigger cleanly", {
  vg_case("Disallow: /orphan\n", "missing_user_agent")
  vg_case("User-agent:\nDisallow: /x\n", "empty_user_agent", line = 1L)
  vg_case("Disallow: /orphan\nUser-agent: *\nAllow: /\n",
          "rule_without_user_agent", line = 1L)
})

# --- A rule after an empty User-agent line ----------------------------------

# Google ends the group at a User-agent line after a rule, and an empty value
# names no crawler (src/robots.cc), so the rules after it bind nobody. The
# package's other readers form their own groups. Each row below is checked
# against robots_evaluate_text_v1() on every reader, for the rule's path.
# AdIdxBot obeys only a group that names it (design/engine-profiles.md,
# group selection on Bing), so it never follows the `*` group here.
vg_plain <- "Allow or Disallow appears before a non-empty User-agent group."
vg_orphan <- function(body) {
  d <- robots_validate_text(body)$diagnostics
  d <- d[d$code == "rule_without_user_agent", , drop = FALSE]
  stats::setNames(d$message, d$line)
}
# A body of `lines`, as raw bytes, behind the `lead` bytes, with each byte 1
# turned into a NUL and each byte 2 into 0xFF.
vg_lines <- function(lines, lead = raw()) {
  body <- c(lead, charToRaw(paste(c(lines, ""), collapse = "\n")))
  body[body == as.raw(1L)] <- as.raw(0L)
  body[body == as.raw(2L)] <- as.raw(0xff)
  body
}
vg_readers <- list(
  google = c("google", "Googlebot"), bing = c("bing", "Foo"),
  bingbot = c("bing", "bingbot"), adidxbot = c("bing", "adidxbot"),
  yandex = c("yandex", "Yandex"), rfc9309 = c("rfc9309", "Foo")
)
# Each reader's decision on `path`: "unread" where its parser refuses the
# body.
vg_reads <- function(body, path) {
  vapply(vg_readers, function(reader) {
    out <- robots_evaluate_text_v1(body, paste0("https://example.com", path),
                                   reader[[2L]], reader = reader[[1L]])
    decision <- out$results$url_decision
    if (is.na(decision)) "unread" else decision
  }, "")
}
vg_expect_reads <- function(body, path, disallow = character(),
                            unread = character()) {
  want <- stats::setNames(rep("allow", length(vg_readers)), names(vg_readers))
  want[disallow] <- "disallow"
  want[unread] <- "unread"
  expect_identical(vg_reads(body, path), want)
}
# The row's sentences.
vg_drop <- function(who, at) {
  sprintf(paste("For %s, this rule after the empty User-agent on line %d is",
                "in no group, so no crawler follows it."), who, at)
}
vg_none <- function(who) sprintf("For %s, this rule is in no group.", who)
vg_skip <- function(who, one = FALSE) {
  sprintf("%s %s not read this line as a rule.", who,
          if (one) "does" else "do")
}
vg_add <- function(who, at, one = FALSE) {
  sprintf("%s %s this rule to the group of line %d.", who,
          if (one) "adds" else "add", at)
}
vg_own <- function(who, at, one = FALSE) {
  sprintf(paste("%s %s line %d as a User-agent line with a value and %s",
                "this rule to its group."), who,
          if (one) "reads" else "read", at, if (one) "adds" else "add")
}
vg_advice <- function(at, cut = NULL, start = 1L) {
  paste0(sprintf("Name a crawler on line %d", at),
         if (!is.null(cut)) {
           sprintf(paste(", or delete %s if the rule belongs to the group",
                         "Google starts at line %d"), cut, start)
         }, ".")
}
vg_split <- function(at, advice = vg_advice(at, sprintf("line %d", at))) {
  paste(vg_drop("Google and the package's Yandex matcher", at),
        vg_add("The package's Bing and RFC 9309 matchers", 1L),
        advice)
}
vg_bare <- function(at) {
  paste(
    vg_drop(paste("Google, the package's Bing matcher for Bingbot and",
                  "the package's Yandex matcher"), at),
    vg_add(paste("The package's Bing matcher for crawlers other than Bingbot",
                 "and the package's RFC 9309 matcher"), 1L),
    bing_bare_note
  )
}
vg_after_rule <- c("User-agent: *", "Disallow: /a", "User-agent:",
                   "Disallow: /b")

test_that("a rule after an empty User-agent names each reader's group", {
  # The file of design/engine-disagreements.md class 12, after a rule.
  body <- vg_lines(c("User-agent: *", "Disallow:", "User-agent:",
                     "Disallow: /"))
  expect_identical(vg_orphan(body), c("4" = vg_split(3L, bing_bare_note)))
  vg_expect_reads(body, "/x", c("bing", "bingbot", "rfc9309"))
  body <- vg_lines(vg_after_rule)
  expect_identical(vg_orphan(body), c("4" = vg_bare(3L)))
  vg_expect_reads(body, "/b", c("bing", "rfc9309"))
  # Either edit gives the rule to a group on Google.
  vg_expect_reads(vg_lines(vg_after_rule[-3L]), "/b",
                  c("google", "bing", "bingbot", "yandex", "rfc9309"))
  named <- replace(vg_after_rule, 3L, "User-agent: Googlebot")
  vg_expect_reads(vg_lines(named), "/b", "google")
  # A value of only spaces or only a comment is empty too.
  for (agent in c("User-agent:   ", "User-agent: # none")) {
    body <- vg_lines(replace(vg_after_rule, 3L, agent))
    expect_identical(vg_orphan(body), c("4" = vg_split(3L)))
    vg_expect_reads(body, "/b", c("bing", "bingbot", "rfc9309"))
  }
  # Google and Bing's own crawlers also read the rule without a colon.
  # Only Bingbot ends the star group at the bare line among Bing's readings.
  body <- vg_lines(replace(vg_after_rule, 2L, "Disallow /a"))
  expect_identical(vg_orphan(body), c("4" = paste(
    vg_drop("Google and the package's Bing matcher for Bingbot", 3L),
    vg_add(paste("The package's Bing matcher for crawlers other than Bingbot,",
                 "the package's Yandex matcher and the package's RFC 9309",
                 "matcher"), 1L),
    bing_bare_note
  )))
  vg_expect_reads(body, "/b", c("bing", "yandex", "rfc9309"))
  vg_expect_reads(body, "/a", c("google", "bingbot"))
})

test_that("a non-rule before an empty agent can leave Yandex without a group", {
  split <- paste(
    vg_drop("the package's Yandex matcher", 3L),
    vg_add("Google and the package's Bing and RFC 9309 matchers", 1L),
    bing_bare_note
  )
  for (gap in c("Crawl-delay: 5", "", "# comment",
                "Sitemap: https://example.com/s.xml")) {
    lines <- replace(vg_after_rule, 2L, gap)
    body <- vg_lines(lines)
    expect_identical(vg_orphan(body), c("4" = split))
    vg_expect_reads(body, "/b", c("google", "bing", "bingbot", "rfc9309"))
    vg_expect_reads(vg_lines(lines[-3L]), "/b",
                    c("google", "bing", "bingbot", "yandex", "rfc9309"))
  }
  # The split lasts for every rule until another User-agent opens a group.
  lines <- c(vg_after_rule[1L], "Crawl-delay: 5", vg_after_rule[3:4],
             "Allow: /b/public", "Disallow: /c")
  body <- vg_lines(lines)
  expect_identical(vg_orphan(body), c("4" = split, "5" = split, "6" = split))
  vg_expect_reads(body, "/c", c("google", "bing", "bingbot", "rfc9309"))
  body <- vg_lines(c(lines, "User-agent: Foo", "Disallow: /d"))
  expect_named(vg_orphan(body), as.character(4:6))
  vg_expect_reads(body, "/d", c("bing", "rfc9309"))
})

test_that("a name Yandex ignores does not restore its group", {
  for (gap in c("", "# gap")) {
    body <- vg_lines(c("User-agent: *", gap, "User-agent:", "Useragent: Foo",
                       "Disallow: /x"))
    expect_identical(vg_orphan(body), c("5" = paste(
      vg_drop("the package's Yandex matcher", 3L),
      vg_add("Google and the package's Bing and RFC 9309 matchers", 1L),
      vg_advice(3L, "line 3")
    )))
    vg_expect_reads(body, "/x", c("google", "bing", "bingbot", "rfc9309"))
  }
  # Editing an empty value cannot help readers that ignore the key.
  body <- vg_lines(c("Useragent: *", "Useragent:", "Disallow: /x"))
  expect_identical(vg_orphan(body), c("3" = paste(
    vg_none(paste("the package's Bing matcher for crawlers other than Bingbot",
                  "and AdIdxBot, the package's Yandex matcher and the",
                  "package's RFC 9309 matcher")),
    vg_add("Google and the package's Bing matcher for Bingbot and AdIdxBot",
           1L)
  )))
  vg_expect_reads(body, "/x", c("google", "bingbot"))
})

test_that("repairs account for the keys each reader recognizes", {
  lines <- c("User-agentfoo: *", "User-agent:", "Crawl-delay: 5",
             "Useragent:", "Disallow: /x")
  msg <- vg_orphan(vg_lines(lines))
  expect_match(msg, "Name a crawler on lines 2 and 4.", fixed = TRUE)
  fixed <- replace(lines, c(2L, 4L), c("User-agent: *", "Useragent: *"))
  vg_expect_reads(vg_lines(fixed), "/x",
                  c("google", "bing", "bingbot", "yandex", "rfc9309"))

  lines <- c("Useragent: *", "User-agent:", "Disallow: /x")
  msg <- vg_orphan(vg_lines(lines))
  expect_match(msg, bing_bare_note, fixed = TRUE)
  expect_no_match(msg, "delete")
  vg_expect_reads(vg_lines(lines[-2L]), "/x", c("google", "bingbot"))
})

test_that("the message identifies the empty stack that would take the rule", {
  lines <- c("User-agent: *", "User-agent:", "", "User-agent:",
             "User-agent:", "Disallow: /b")
  body <- vg_lines(lines)
  expect_identical(vg_orphan(body), c("6" = paste(
    vg_drop("the package's Yandex matcher", 4L),
    vg_add("Google and the package's Bing and RFC 9309 matchers", 1L),
    bing_bare_note
  )))
  vg_expect_reads(body, "/b", c("google", "bing", "bingbot", "rfc9309"))
  named <- replace(lines, 4L, "User-agent: Yandex")
  expect_identical(vg_reads(vg_lines(named), "/b")[["yandex"]], "disallow")
  # A skipped rule does not count as a rule outside a group.
  body <- vg_lines(replace(lines, 6L, "disallow /b"))
  expect_length(vg_orphan(body), 0L)
  vg_expect_reads(body, "/b", "google")
})

test_that("an empty User-agent between stacked lines keeps its own row", {
  # The empty line ends no group here, so every reader applies the rule.
  body <- vg_lines(c("User-agent: *", "User-agent:", "Disallow: /private"))
  d <- robots_validate_text(body)$diagnostics
  expect_identical(d$line[d$code == "empty_user_agent"], 2L)
  expect_identical(d$message[d$code == "empty_user_agent"],
                   "User-agent directive has an empty value.")
  expect_identical(vg_orphan(body), stats::setNames(character(), character()))
  vg_expect_reads(body, "/private",
                  c("google", "bing", "bingbot", "yandex", "rfc9309"))
  # An empty line before a named one: the rule is Foo's for every reader.
  body <- vg_lines(c("User-agent:", "User-agent: Foo", "Disallow: /x"))
  expect_identical(vg_orphan(body), stats::setNames(character(), character()))
  vg_expect_reads(body, "/x", c("bing", "rfc9309"))
})

test_that("a rule no reader applies keeps the plain row", {
  # Before any User-agent, and after an empty one with no group above.
  for (lines in list(c("Disallow: /x", "User-agent: *", "Allow: /"),
                     c("User-agent:", "Disallow: /x"))) {
    body <- vg_lines(lines)
    expect_identical(unname(vg_orphan(body)), vg_plain)
    vg_expect_reads(body, "/x")
  }
})

test_that("readers named after an empty line come from their own parses", {
  # Yandex reads no User-agent in `Useragent:`, so it keeps line 4 too.
  body <- vg_lines(replace(vg_after_rule, 3L, "Useragent:"))
  expect_identical(vg_orphan(body), c("4" = paste(
    vg_drop("Google", 3L),
    vg_add("The package's Bing, Yandex and RFC 9309 matchers", 1L),
    vg_advice(3L, "line 3")
  )))
  vg_expect_reads(body, "/b", c("bing", "bingbot", "yandex", "rfc9309"))
  # Only Bing's own crawlers read `Useragent: *` as a User-agent line, so only
  # they have a group above line 3. The others have none, yet a crawler named
  # on line 3 would take the rule for each, so the empty line is why it is lost.
  lines <- replace(vg_after_rule, 1L, "Useragent: *")
  body <- vg_lines(lines)
  expect_identical(vg_orphan(body), c("4" = paste(
    vg_drop(paste("Google, the package's Bing matcher for crawlers other",
                  "than AdIdxBot, the package's Yandex matcher",
                  "and the package's RFC 9309 matcher"), 3L),
    vg_add("The package's Bing matcher for AdIdxBot", 1L, one = TRUE),
    bing_bare_note
  )))
  vg_expect_reads(body, "/b")
  vg_expect_reads(vg_lines(replace(lines, 3L, "User-agent: Foo")), "/b",
                  c("bing", "rfc9309"))
  vg_expect_reads(vg_lines(replace(lines, 3L, "User-agent: Yandex")), "/b",
                  "yandex")
  # Bing reads no User-agent on a line 1 led by a byte-order mark
  # (Bing Webmaster Tools' robots.txt Tester, 2026-11-13): it too would
  # give the rule to a crawler named on line 3.
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  body <- vg_lines(vg_after_rule, lead = bom)
  expect_identical(vg_orphan(body), c("4" = paste(
    vg_drop("Google and the package's Bing and Yandex matchers", 3L),
    vg_add("The package's RFC 9309 matcher", 1L, one = TRUE),
    vg_advice(3L, "line 3")
  )))
  vg_expect_reads(body, "/b", "rfc9309")
  vg_expect_reads(vg_lines(replace(vg_after_rule, 3L, "User-agent: Foo"),
                           lead = bom), "/b", c("bing", "rfc9309"))
})

test_that("a reader that reads no rule on the line is not tied to it", {
  # Only Google and Bing's two crawlers read `Disalow` as a rule. Yandex
  # keeps /b whether line 3 is deleted or names it, so line 3 is not why.
  skip <- vg_skip(paste("The package's Bing matcher for crawlers other than",
                        "Bingbot and AdIdxBot, the package's Yandex matcher",
                        "and the package's RFC 9309 matcher"))
  lines <- replace(vg_after_rule, 4L, "Disalow: /b")
  body <- vg_lines(lines)
  expect_identical(vg_orphan(body), c("4" = paste(
    vg_drop("Google and the package's Bing matcher for Bingbot", 3L), skip,
    vg_add("The package's Bing matcher for AdIdxBot", 1L, one = TRUE),
    bing_bare_note
  )))
  vg_expect_reads(body, "/b")
  vg_expect_reads(vg_lines(lines[-3L]), "/b", c("google", "bingbot"))
  vg_expect_reads(vg_lines(replace(lines, 3L, "User-agent: Yandex")), "/b")
  # Past a NUL the package's Bing and Yandex matchers read a value on line
  # 3; Bing's crawlers but Bingbot and AdIdxBot, and Yandex, read no rule.
  lines <- replace(lines, 3L, "User-agent:\001Foo")
  body <- vg_lines(lines)
  expect_identical(vg_orphan(body), c("4" = paste(
    vg_drop("Google", 3L), skip,
    vg_own("The package's Bing matcher for Bingbot and AdIdxBot", 3L,
           one = TRUE),
    vg_advice(3L)
  )))
  vg_expect_reads(body, "/b")
})

test_that("a User-agent line Google reads as empty may hold a value", {
  # The package's Bing and Yandex matchers read a value where Google reads
  # none, a NUL, a vertical tab or a form feed, so line 3 names a crawler for
  # them and its group takes the rule from `*`.
  own <- vg_own("The package's Bing and Yandex matchers", 3L)
  for (agent in c("User-agent:\001Foo", "User-agent:\v", "User-agent:\f")) {
    body <- vg_lines(replace(vg_after_rule, 3L, agent))
    expect_identical(vg_orphan(body), c("4" = paste(
      vg_drop("Google", 3L),
      vg_add("The package's RFC 9309 matcher", 1L, one = TRUE),
      own, vg_advice(3L, "line 3")
    )))
    vg_expect_reads(body, "/b", "rfc9309")
  }
  # An empty line after it joins its group for them: the row names line 3,
  # and following the advice puts the rule in the group of line 1.
  lines <- append(replace(vg_after_rule, 3L, "User-agent:\001Foo"),
                  "User-agent:", 3L)
  body <- vg_lines(lines)
  expect_identical(vg_orphan(body), c("5" = paste(
    vg_drop("Google", 3L),
    vg_add("The package's RFC 9309 matcher", 1L, one = TRUE),
    own, vg_advice(3L, "lines 3-4")
  )))
  vg_expect_reads(body, "/b", "rfc9309")
  vg_expect_reads(vg_lines(lines[-(3:4)]), "/b",
                  c("google", "bing", "bingbot", "yandex", "rfc9309"))
  # With no group above, the advice is only to name a crawler.
  body <- vg_lines(c("User-agent:\001Foo", "Disallow: /b"))
  expect_identical(vg_orphan(body), c("2" = paste(
    vg_drop("Google", 1L),
    vg_none("the package's RFC 9309 matcher"),
    vg_own("The package's Bing and Yandex matchers", 1L),
    vg_advice(1L)
  )))
  vg_expect_reads(body, "/b")
  # Nor is deleting offered where no reader adds the rule to the group above.
  lines <- replace(vg_after_rule, 3:4, c("User-agent:\001Foo",
                                         "Disallow: /b # \002"))
  body <- vg_lines(lines)
  expect_identical(vg_orphan(body), c("4" = paste(
    vg_drop("Google", 3L),
    vg_skip("The package's RFC 9309 matcher", one = TRUE),
    own, vg_advice(3L)
  )))
  vg_expect_reads(body, "/b")
})

test_that("rules after empty User-agent lines describe their groups", {
  # Two empty lines in a row: naming the first, or deleting both, gives the
  # rule to a group on Google; deleting one is not enough.
  lines <- append(vg_after_rule, "User-agent:", 3L)
  body <- vg_lines(lines)
  expect_identical(vg_orphan(body), c("5" = vg_bare(3L)))
  vg_expect_reads(body, "/b", c("bing", "rfc9309"))
  vg_expect_reads(vg_lines(lines[-4L]), "/b", c("bing", "rfc9309"))
  vg_expect_reads(vg_lines(lines[-(3:4)]), "/b",
                  c("google", "bing", "bingbot", "yandex", "rfc9309"))
  named <- replace(lines, 3L, "User-agent: Googlebot")
  vg_expect_reads(vg_lines(named), "/b", "google")
  # Empty lines in turn: each rule names the line right before it, and the
  # deletion takes every empty line since the group of line 1.
  lines <- c(vg_after_rule, "User-agent:", "Disallow: /c")
  body <- vg_lines(lines)
  expect_identical(vg_orphan(body), c(
    "4" = vg_bare(3L),
    "6" = vg_bare(5L)
  ))
  vg_expect_reads(body, "/c", c("bing", "rfc9309"))
  vg_expect_reads(vg_lines(lines[-c(3L, 5L)]), "/c",
                  c("google", "bing", "bingbot", "yandex", "rfc9309"))
  named <- replace(lines, 5L, "User-agent: Googlebot")
  vg_expect_reads(vg_lines(named), "/c", "google")
  # An empty line among the stacked lines of the group above ends nothing:
  # the group still starts on line 1, and only line 5 is to delete.
  lines <- c("User-agent: Foo", "User-agent: *", "User-agent:",
             "Disallow: /a", "User-agent:", "Disallow: /b")
  body <- vg_lines(lines)
  expect_identical(vg_orphan(body), c("6" = vg_split(5L)))
  vg_expect_reads(body, "/b", c("bing", "bingbot", "rfc9309"))
  vg_expect_reads(vg_lines(lines[-5L]), "/b",
                  c("google", "bing", "bingbot", "yandex", "rfc9309"))
  # A group named after line 3 ends the lines to delete there: the row of
  # line 8 names only line 7, and the group Google starts at line 5.
  lines <- c(vg_after_rule, "User-agent: Foo", "Disallow: /c", "User-agent:",
             "Disallow: /d")
  body <- vg_lines(lines)
  expect_identical(vg_orphan(body), c(
    "4" = vg_bare(3L),
    "8" = paste(vg_drop("Google and the package's Yandex matcher", 7L),
                vg_add("The package's Bing and RFC 9309 matchers", 5L),
                bing_bare_note)
  ))
  vg_expect_reads(body, "/d", c("bing", "rfc9309"))
  vg_expect_reads(vg_lines(lines[-7L]), "/d", c("bing", "rfc9309"))
  # An empty Disallow keeps its own row and blocks nothing.
  body <- vg_lines(replace(vg_after_rule, 4L, "Disallow:"))
  d <- robots_validate_text(body)$diagnostics
  expect_identical(d$line[d$code == "empty_rule_value"], 4L)
  expect_identical(vg_orphan(body), c("4" = vg_bare(3L)))
  expect_no_match(d$message[d$line == 4L], "block|disallow", perl = TRUE)
  vg_expect_reads(body, "/b")
})

test_that("the note stays short on a long run of empty lines", {
  vg_pairs <- function(n) {
    c(vg_after_rule[1:2], rep(c("User-agent:", "Disallow: /b"), n))
  }
  # A single note covers the whole run.
  rows <- vg_orphan(vg_lines(vg_pairs(5L)))
  expect_identical(rows[["10"]], vg_bare(9L))
  expect_identical(rows[["12"]], vg_bare(11L))
  # With spaces after the colons, deletion advice stays bounded.
  spaced <- sub("User-agent:$", "User-agent: ", vg_pairs(5L))
  rows <- vg_orphan(vg_lines(spaced))
  expect_match(rows[["12"]], paste(
    "or delete lines 3, 5, 7 and 2 other empty User-agent lines",
    "between line 9 and line 11"
  ), fixed = TRUE)
  # The caution also applies in a following group.
  rows <- vg_orphan(vg_lines(c(vg_pairs(5L), "User-agent: Foo",
                               "Disallow: /c", "User-agent:", "Disallow: /d")))
  expect_identical(rows[["16"]], paste(
    vg_drop("Google and the package's Yandex matcher", 15L),
    vg_add("The package's Bing and RFC 9309 matchers", 13L),
    bing_bare_note
  ))
  # Every row's message stays as long, so their total grows with the file.
  size <- vapply(c(200L, 400L), function(n) {
    d <- robots_validate_text(vg_lines(vg_pairs(n)), per_line = TRUE)
    sum(nchar(d$diagnostics$message[
      d$diagnostics$code == "rule_without_user_agent"
    ]))
  }, 0)
  expect_lt(size[[2L]] / size[[1L]], 2.5)
})

test_that("a reader that drops the rule for another reason is named so", {
  # Bing's parser refuses a line over 65,536 bytes.
  body <- vg_lines(c(vg_after_rule, paste0("#", strrep("x", 66000L))))
  expect_identical(vg_orphan(body), c("4" = paste(
    vg_drop("Google and the package's Yandex matcher", 3L),
    vg_add("The package's RFC 9309 matcher", 1L, one = TRUE),
    "The package's Bing matcher does not read this file.",
    vg_advice(3L, "line 3")
  )))
  vg_expect_reads(body, "/b", "rfc9309",
                  unread = c("bing", "bingbot", "adidxbot"))
  # The package's RFC 9309 matcher reads no rule from a line holding a byte
  # not valid UTF-8 or a NUL, even in a comment.
  for (agent in c("Disallow: /b # \002", "Disallow: /b # \001")) {
    body <- vg_lines(replace(vg_after_rule, 4L, agent))
    expect_identical(vg_orphan(body), c("4" = paste(
      vg_drop(paste("Google, the package's Bing matcher for Bingbot and",
                    "the package's Yandex matcher"), 3L),
      vg_skip("The package's RFC 9309 matcher", one = TRUE),
      vg_add("The package's Bing matcher for crawlers other than Bingbot",
             1L, one = TRUE),
      bing_bare_note
    )))
    vg_expect_reads(body, "/b", "bing")
  }
  # Google reads no line past its 512,000 bytes, nor do the package's Bing
  # (#238) and RFC 9309 matchers.
  filler <- rep(paste0("#", strrep("x", 998L)), 520L)
  body <- vg_lines(c(vg_after_rule[1:2], filler, vg_after_rule[3:4]))
  expect_identical(vg_orphan(body), c(
    "524" = "Allow or Disallow appears before a non-empty User-agent group."
  ))
  vg_expect_reads(body, "/b")
  # Yandex's does, and takes a value that starts with a NUL.
  body <- vg_lines(c(vg_after_rule[1:2], filler, "User-agent: \001x",
                     vg_after_rule[[4L]]))
  expect_identical(vg_orphan(body), c("524" = paste(
    "Google does not read this rule: its line ends past the first 512,000",
    "bytes.", vg_skip("The package's Bing and RFC 9309 matchers"),
    vg_own("The package's Yandex matcher", 523L, one = TRUE),
    vg_advice(523L)
  )))
})

test_that("duplicate, repeated and same-rules group diagnostics fire", {
  vg_case(
    "User-agent: FooBot\nUser-agent: FooBot\nDisallow: /a\n",
    "user_agent_duplicate_in_group", line = 2L
  )
  vg_case(
    "User-agent: FooBot\nDisallow: /a\n\nUser-agent: FooBot\nDisallow: /b\n",
    "user_agent_repeated_group", line = 4L
  )
  vg_case(
    paste0(
      "User-agent: BotA\nDisallow: /x\n\n",
      "User-agent: BotB\nDisallow: /x\n"
    ),
    "user_agent_groups_same_rules"
  )
})

test_that("stacked User-agent joins across blank or non-rule lines are noted", {
  vg_case(
    "User-agent: BotA\n\nUser-agent: BotB\nDisallow: /x\n",
    "user_agent_joined_across_blank"
  )
  vg_case(
    paste0(
      "User-agent: BotA\n",
      "Sitemap: https://example.com/s.xml\n",
      "User-agent: BotB\n",
      "Disallow: /x\n"
    ),
    "user_agent_joined_across_directive"
  )
})

test_that("Bing stack breaks use each token's native fields", {
  # robotstxtbing 0.4.0 section 9.2.4: its own crawlers alone read the
  # misspelled names. Damage and colonless spelling stay raw.
  body <- vg_lines(c("Useragent: adidxbot", "User agent: bingbot",
                     "Crawl-delay 5", "Crawl-delay  5", "Disallow a b",
                     "\002: bad", "Unknown: x", "User-agent:", "# note",
                     "Disalow: /x", "Dissallow: /y"))
  raw_lines <- google_body_split(body)
  for (token in c("bingbot", "adidxbot", "OtherBot")) {
    native <- bing_parse_inventory(list(body), token)[[1L]]
    kinds <- bing_inventory_kinds(native, raw_lines)
    expect_identical(kinds[3:9], c("end", "end", "no_colon_disallow",
                                   "malformed", "end", "agent", "blank"))
    expected <- if (token == "OtherBot") {
      rep("end", 4L)
    } else {
      c("agent", "agent", "rule", "rule")
    }
    expect_identical(kinds[c(1L, 2L, 10L, 11L)], expected)
  }
})

test_that("each Bing crawler's stack explanation comes from its own view", {
  lines <- c("Useragent: adidxbot", "Sitemap: https://example.com/s.xml",
             "User-agent: __usage_ai-training", "Disallow: /x")
  explanation <- function() {
    vg_case(vg_lines(lines), "ai_training_token_stacked", 3L)$message
  }
  expect_match(explanation(), "only Bingbot and AdIdxBot do", fixed = TRUE)
  # An AdIdxBot that read the names as any other token does.
  original <- native_read
  local_mocked_bindings(native_read = function(bytes, reader) {
    original(bytes, if (reader == "adidxbot") "bing" else reader)
  })
  expect_match(explanation(), "only Bingbot does", fixed = TRUE)
})

test_that("a cut keeps complete stack lines and a refusal supplies no group", {
  code <- "user_agent_joined_across_directive"
  body <- vg_lines(c("User-agent: bingbot", "Crawl-delay: 10",
                     "User-agent: *", "Disallow: /private"))
  cut <- validate_document_bytes(c(body, charToRaw("Useragent: Foo")),
                                 "s", "network", body_truncated = TRUE)
  d <- cut$diagnostics
  expect_identical(d$line[d$code == code], 3L)
  expect_match(d$message[d$code == code], "end the group at line 2",
               fixed = TRUE)
  expect_false("accepted_directive_typo" %in% d$code)

  # Bing refuses physical lines over 65,536 bytes. Google's join remains.
  for (prefix in c("#", "X: ")) {
    long <- paste0(prefix, strrep("x", 66000L))
    bytes <- vg_lines(c("User-agent: bingbot", long, "User-agent: *",
                        "Disallow: /private"))
    row <- vg_case(bytes, if (prefix == "#") "user_agent_joined_across_blank"
                   else code, 3L)
    expect_match(row$message, "Bing parser reached a limit", fixed = TRUE)
    expect_match(row$message, "Yandex ends the group at line 2", fixed = TRUE)
    expect_no_match(row$message, "Google and Bing read", fixed = TRUE)
    expect_null(cd_bing_view(bytes, "bingbot"))
  }
  # A byte-order mark on line 1: what follows the lost line is Bing's to say.
  bom <- charToRaw("\ufeff")
  tail <- c(paste0("#", strrep("x", 66000L)), "Disallow: /x")
  row <- vg_case(vg_lines(c("User-agent: bingbot", tail), lead = bom),
                 "byte_order_mark", 1L)
  expect_match(row$message, paste(
    "the User-agent line is lost. The package's Bing parser reached a limit,",
    "so its grouping is unavailable. Save"
  ), fixed = TRUE)
  row <- vg_case(vg_lines(c(paste0("User-agent: ", strrep("x", 66000L)),
                            "Disallow: /x"), lead = bom),
                 "byte_order_mark", 1L)
  expect_match(row$message, paste(
    "reached a limit, so what line 1 would be to it without the mark is",
    "unknown. Save"
  ), fixed = TRUE)
  policy <- vg_lines(c("User-agent: *", paste0("#", strrep("x", 66000L)),
                       "User-agent: __usage_ai-training", "Disallow: /x"))
  row <- vg_case(policy, "ai_training_token_stacked", 3L)
  expect_match(row$message, "Bing parser reached a limit", fixed = TRUE)
  expect_match(row$message, "Yandex ends the group at line 2", fixed = TRUE)
  tail_comment <- paste0("#", strrep("x", 66000L))
  for (mid in c("Crawl-delay: 10", "Crawl-delay 5")) {
    body <- vg_lines(c("User-agent: bingbot", mid, "User-agent: *",
                       "Disallow: /private", tail_comment))
    row <- vg_case(body, code, 3L)
    text <- if (mid == "Crawl-delay: 10") "Yandex ends the group at line 2" else
      "Yandex joins the lines too"
    expect_match(row$message, text, fixed = TRUE)
  }
})

test_that("a file Bing's parser refuses gets no advice to delete a line", {
  # Bingbot and AdIdxBot obey field names Google reads otherwise, and past a
  # parser limit the package cannot say what a line is to them.
  over <- paste0("#", strrep("x", 66000L))
  twice <- c("UserAgent: adidxbot", "User agent: AdIdxBot", "Disallow: /x")
  plain <- c("User-agent: Foo", "User-agent: foo", "Disallow: /x")
  canceled <- c("User-agent: bingbot", "Disallow-extra: /x", "Allow /x",
                "Disallow: /y")
  redundant <- c("User-agent: bingbot", "Disallow-extra: /x", "Disallow: /x")
  cases <- list(
    list(twice, "user_agent_duplicate_in_group", 2L),
    list(plain, "user_agent_duplicate_in_group", 2L),
    list(canceled, "accepted_directive_prefix_canceled", 2L),
    list(redundant, "accepted_directive_prefix_redundant", 2L)
  )
  for (case in cases) {
    label <- case[[2L]]
    row <- vg_case(vg_lines(c(case[[1L]], over)), label, case[[3L]])
    expect_match(row$message, paste(
      "The package's Bing parser reached a limit, so its grouping is",
      "unavailable; check what Bing does before you change this line."
    ), fixed = TRUE, label = label)
    expect_no_match(row$message, "delete", ignore.case = TRUE, label = label)
  }
  # Where another reader groups the lines apart too, the row speaks of all.
  apart <- c("User-agent: Foo", "Sitemap: https://example.com/s",
             "User-agent: Foo", "Disallow: /x")
  row <- vg_case(vg_lines(c(apart, over)), "user_agent_duplicate_in_group",
                 3L)
  expect_match(row$message, "Not every crawler groups the lines",
               fixed = TRUE)
  # Without the overlong line, Bing's reading of the names is known.
  row <- vg_case(vg_lines(plain), "user_agent_duplicate_in_group", 2L)
  expect_match(row$message, "the line can be deleted.", fixed = TRUE)
  row <- vg_case(vg_lines(twice), "user_agent_duplicate_in_group", 2L)
  expect_match(row$message, "check what Bingbot and AdIdxBot do", fixed = TRUE)
})

test_that("wildcard inheritance and partial family coverage diagnostics fire", {
  # Named group does not inherit * disallows or rules.
  vg_case(
    paste0(
      "User-agent: *\nDisallow: /secret\n\n",
      "User-agent: FooBot\nAllow: /pub\n"
    ),
    "wildcard_disallows_not_inherited"
  )
  vg_case(
    paste0(
      "User-agent: *\nAllow: /pub\nDisallow: /secret\n\n",
      "User-agent: FooBot\nDisallow: /other\n"
    ),
    "wildcard_rules_not_inherited"
  )
  # Blocking one crawler in an AI/search family while leaving siblings open.
  vg_case(
    "User-agent: GPTBot\nDisallow: /\n",
    "agent_family_partial"
  )
})

test_that("a `*` Disallow with a space is not reported as lost (#267)", {
  rows <- function(rule, star = "Disallow: /tmp/") {
    d <- robots_validate_text(paste0(
      "User-agent: *\n", star, "\n", rule,
      "\n\nUser-agent: Googlebot\nDisallow: /tmp/\n"
    ))$diagnostics
    d$message[grepl("^wildcard_(dis|rules)", d$code)]
  }
  for (path in c("/a b/", "/a/\t/b/", "/a/, /b/")) {
    rule <- paste("Disallow:", path)
    expect_identical(rows(rule), character(), info = rule)
    said <- rows(rule, "Disallow: /c/")
    expect_length(said, 1L)
    expect_match(said, "Disallow: /c/ (line 2)", fixed = TRUE, info = rule)
    expect_no_match(said, "line 3", info = rule)
  }
  expect_length(rows("Disallow: /a%20b/"), 1L)
  # None of the matchers matches such a rule with a URL as it is sent.
  for (engine in c("google", "bing", "yandex", "rfc9309")) {
    got <- robots_evaluate_text_v1(
      "User-agent: *\nDisallow: /a b/\nDisallow: /a/, /b/\n",
      paste0("https://a.example/", c("a", "a%20b/", "a/", "b/", "a/,%20/b/")),
      "examplebot", engine, engine
    )$results$url_decision
    expect_identical(unique(got), "allow", info = engine)
  }
})

test_that("a file that names one crawler of a vendor hears of the others", {
  rows <- function(...) {
    body <- paste(c(...), collapse = "\n")
    out <- robots_validate_text(body)$diagnostics
    out[out$code == "agent_family_partial", ]
  }
  one <- rows("User-agent: gptbot", "Disallow: /")
  expect_identical(one$line, 1L)
  expect_identical(one$severity, "info")
  expect_identical(one$message, paste(
    "This file names `GPTBot` and not `OAI-SearchBot` or `ChatGPT-User`,",
    "current names of OpenAI on this package's list of AI crawler names. What",
    "the evidence records for each one left out: `OAI-SearchBot` (search,",
    "current): untested; `ChatGPT-User` (user-triggered, current): obeys only",
    "a group naming `OAI-SearchBot`, never its own or `*` (observed). This is",
    "what the file covers, not advice to add a name;",
    "`robots_ai_crawlers_v1()` gives what OpenAI documents about each."
  ))
  # A complete family, one with a single name, and no family at all.
  expect_identical(nrow(rows(
    "User-agent: OAI-SearchBot", "User-agent: CHATGPT-USER",
    "User-agent: GPTBot", "User-agent: CCBot", "Disallow: /"
  )), 0L)
  expect_identical(nrow(rows("User-agent: *", "Disallow: /GPTBot")), 0L)
  # One row per vendor, on the first line that names one of its crawlers.
  many <- rows("User-agent: FooBot", "User-agent: PerplexityBot",
               "Disallow: /", "", "User-agent: meta-webindexer",
               "User-agent: Perplexity-User", "User-agent: ClaudeBot",
               "Allow: /")
  expect_identical(many$line, c(5L, 7L))
  expect_match(many$message[[1L]], paste(
    "names `meta-webindexer` and not `meta-externalagent` or",
    "`meta-externalfetcher`, current names of Meta"
  ), fixed = TRUE)
  expect_match(many$message[[1L]],
               "`meta-externalagent` (training, current): untested",
               fixed = TRUE)
  # The evidence on ClaudeBot and Claude-User is not Claude-Agent's.
  expect_match(many$message[[2L]],
               "`Claude-Agent` (user-triggered, current): untested.",
               fixed = TRUE)
})

test_that("lines that name no crawler do not move the family row", {
  row <- vg_case(paste("User-agent: *", "User-agent:", "Disallow: /a", "",
                       "User-agent: FooBotAllow: /", "User-agent: GPTBot",
                       "Disallow: /", sep = "\n"), "agent_family_partial", 6L)
  expect_match(row$message, "names `GPTBot` and not `OAI-SearchBot` or `Chat",
               fixed = TRUE)
  # A name past Google's 512,000 bytes does not count.
  row <- vg_case(paste("User-agent: *", "User-agent: GPTBot", "Disallow: /",
                       paste0("#", strrep("x", 512000L)),
                       "User-agent: OAI-SearchBot", "Disallow: /", sep = "\n"),
                 "agent_family_partial", 2L)
  expect_match(row$message, "names `GPTBot` and not `OAI-SearchBot` or `Chat",
               fixed = TRUE)
})

test_that("only a current name that can be obeyed is called left out", {
  rows <- function(...) {
    body <- paste(c(paste0("User-agent: ", c(...)), "Disallow: /"),
                  collapse = "\n")
    out <- robots_validate_text(body)$diagnostics
    out$message[out$code == "agent_family_partial"]
  }
  # A retired name still makes the file one that names the company.
  expect_match(rows("anthropic-ai"), paste(
    "names `anthropic-ai` and not `ClaudeBot`, `Claude-SearchBot`,",
    "`Claude-User` or `Claude-Agent`, current names of Anthropic"
  ), fixed = TRUE)
  current <- rows("ClaudeBot")
  expect_false(grepl("anthropic-ai|Claude-Web", current))
  expect_identical(
    rows("ClaudeBot", "Claude-SearchBot", "Claude-User", "Claude-Agent"),
    character()
  )
  # A group naming GoogleAgent-URLContext does not bind it.
  google <- rows("Googlebot", "Google-Extended", "Google-Agent")
  expect_match(google, "not `Google-GeminiNotebook`, a current name of Google",
               fixed = TRUE)
  # Cohere confirms no name, so none is missing.
  expect_identical(rows("cohere-ai"), character())
  # No message calls a name left out that is not current.
  names <- ai_vendor_tokens()
  silent <- c(names$token[names$status != "current"], "GoogleAgent-URLContext")
  for (vendor in unique(names$vendor)) {
    first <- names$token[names$vendor == vendor][1]
    left <- sub("^.* and not ", "", rows(first))
    for (token in silent) {
      expect_false(any(grepl(paste0("`", token, "` ("), left, fixed = TRUE)))
    }
  }
})

test_that("only a User-agent value that is the name counts as naming it", {
  rows <- function(value, more = NULL) {
    body <- c(charToRaw("User-agent: "), value, charToRaw(paste(
      c("", "Disallow: /", more, ""), collapse = "\n"
    )))
    out <- robots_validate_text(body)$diagnostics
    out[out$code == "agent_family_partial", ]
  }
  text <- function(...) rows(charToRaw(paste0(...)))
  for (value in c("GPTBot/1.0", "GPTBot, CCBot", "GPTBot Disallow: /x")) {
    expect_identical(nrow(text(value)), 0L, info = value)
  }
  expect_identical(nrow(rows(c(charToRaw("GPTBot"), as.raw(0L),
                               charToRaw("x")))), 0L)
  expect_identical(nrow(text("GPTBot \t# GPTBot/1.0")), 1L)
  # The group still applies to such a name, so the row points to its line.
  part <- text("GPTBot", "\nUser-agent: OAI-SearchBot/1.4")
  expect_match(part$message, paste(
    "and not `OAI-SearchBot` or `ChatGPT-User`"
  ), fixed = TRUE)
  expect_match(part$message, paste(
    "`OAI-SearchBot` (search, current, inside a longer value on line 2):",
    "untested"
  ), fixed = TRUE)
  # The report and the validator call the same names named.
  body <- c("User-agent: GPTBot/2", "User-agent: Claude-User", "Disallow: /")
  report <- robots_ai_crawlers_v1(paste(body, collapse = "\n"))$coverage
  expect_identical(report$token[report$named], "Claude-User")
  found <- robots_validate_text(paste(body, collapse = "\n"))$diagnostics
  expect_identical(found$line[found$code == "agent_family_partial"], 2L)
})

test_that("multi-rule group fixture emits sorted unique (code, line) rows", {
  body <- paste0(
    "Disallow: /orphan\n",
    "User-agent: FooBot\n",
    "User-agent: FooBot\n",
    "Disallow: /a\n\n",
    "User-agent: FooBot\n",
    "Disallow: /b\n"
  )
  d <- robots_validate_text(body)$diagnostics
  key <- paste(d$code, d$line, sep = ":")
  expect_identical(key[duplicated(key)], character())
  got <- d[order(d$code, d$line, method = "radix"), c("code", "line")]
  rownames(got) <- NULL
  want <- data.frame(
    code = c(
      "rule_without_user_agent",
      "user_agent_duplicate_in_group",
      "user_agent_repeated_group"
    ),
    line = c(1L, 3L, 6L),
    stringsAsFactors = FALSE
  )
  expect_identical(got, want)
})

# A body of `lines`, as raw bytes, behind the `lead` bytes. EF BB BF is the
# UTF-8 byte-order mark.
vg_bom <- as.raw(c(0xef, 0xbb, 0xbf))
vg_body <- function(lines, lead = vg_bom, end = "\n") {
  c(lead, charToRaw(paste(c(lines, ""), collapse = end)))
}
vg_rows <- function(body, code) {
  d <- robots_validate_text(body)$diagnostics
  d <- d[d$code == code, , drop = FALSE]
  rownames(d) <- NULL
  d
}
vg_dup <- "user_agent_duplicate_in_group"
vg_rep <- "user_agent_repeated_group"
vg_dup_lines <- c("User-agent: bingbot", "User-agent: BingBot",
                  "Disallow: /a")
vg_rep_lines <- c("User-agent: bingbot", "Disallow: /x", "",
                  "User-agent: bingbot", "Allow: /x/y")

test_that("the group notes' rewrites change Bing alone behind a BOM", {
  # Bing Webmaster Tools' robots.txt Tester (2026-11-13) reads no User-agent
  # on a line 1 led by EF BB BF. Google and Yandex skip the mark.
  decide <- function(lines, reader, token, path) {
    lines <- gsub("bingbot", token, lines, ignore.case = TRUE)
    robots_evaluate_text_v1(
      vg_body(lines), paste0("https://example.com", path), token,
      reader = reader
    )$results$url_decision
  }
  # Each note's advice: delete line 2; move the first group's rule down.
  dup_new <- vg_dup_lines[-2L]
  rep_new <- vg_rep_lines[c(1L, 3L, 4L, 2L, 5L)]
  expect_identical(decide(vg_dup_lines, "bing", "bingbot", "/a"), "disallow")
  expect_identical(decide(dup_new, "bing", "bingbot", "/a"), "allow")
  expect_identical(decide(vg_rep_lines, "bing", "bingbot", "/x"), "allow")
  expect_identical(decide(rep_new, "bing", "bingbot", "/x"), "disallow")
  for (engine in list(c("google", "Googlebot"), c("yandex", "Yandex"))) {
    for (lines in list(vg_dup_lines, dup_new)) {
      expect_identical(decide(lines, engine[[1L]], engine[[2L]], "/a"),
                       "disallow", info = engine[[1L]])
    }
    for (lines in list(vg_rep_lines, rep_new)) {
      expect_identical(decide(lines, engine[[1L]], engine[[2L]], "/x"),
                       "disallow", info = engine[[1L]])
    }
  }
})

test_that("a name on line 1 behind a BOM draws no group note", {
  # Character input keeps a leading U+FEFF; `*` and CR line ends act alike.
  for (token in c("bingbot", "*", "FooBot")) {
    for (end in c("\n", "\r", "\r\n")) {
      for (case in list(list(vg_dup_lines, vg_dup, 2L),
                        list(vg_rep_lines, vg_rep, 4L))) {
        info <- paste(token, encodeString(end), case[[2L]])
        lines <- gsub("bingbot", token, case[[1L]], ignore.case = TRUE)
        body <- vg_body(lines, end = end)
        text <- paste0("\ufeff", paste(c(lines, ""), collapse = end))
        expect_identical(nrow(vg_rows(body, case[[2L]])), 0L, info = info)
        expect_identical(nrow(vg_rows(text, case[[2L]])), 0L, info = info)
        plain <- vg_rows(vg_body(lines, raw(), end), case[[2L]])
        expect_identical(plain$line, case[[3L]], info = info)
      }
    }
  }
})

test_that("repeats after a BOM-led line 1 name the later lines only", {
  dup <- vg_rows(vg_body(c(vg_dup_lines[1:2], "User-agent: BINGBOT",
                           "Disallow: /a")), vg_dup)
  expect_identical(dup$line, 3L)
  expect_match(dup$message, "(line 2)", fixed = TRUE)
  expect_no_match(dup$message, "line 1)", fixed = TRUE)

  again <- vg_rows(vg_body(c(vg_rep_lines, "", "User-agent: bingbot",
                             "Disallow: /y")), vg_rep)
  expect_identical(again$line, 7L)
  expect_match(again$message, "as line 4 in an earlier group", fixed = TRUE)

  # Line 1's own name is dropped, not its group: line 2 still counts.
  stacked <- vg_rows(vg_body(c("User-agent: bingbot", "User-agent: FooBot",
                               "Disallow: /x", "", "User-agent: bingbot",
                               "User-agent: FooBot", "Allow: /x/y")), vg_rep)
  expect_identical(stacked$line, 6L)
  expect_match(stacked$message, "as line 2 in an earlier group", fixed = TRUE)
})

test_that("a lone, doubled or cut BOM line 1 takes the same path", {
  codes <- c(vg_dup, vg_rep)
  bodies <- list(
    raw(), vg_bom, vg_body(vg_dup_lines, c(vg_bom, vg_bom)),
    vg_body(c("User-agent: Foo Bot", "Disallow: /a", "", "User-agent: Foo",
              "Disallow: /b")),
    vg_body(c("User-agent: Foo Disallow: /x", "User-agent: Foo",
              "Disallow: /a"))
  )
  for (body in bodies) {
    expect_false(any(robots_validate_text(body)$diagnostics$code %in% codes))
  }
})

test_that("the group notes count line 1 when no full BOM leads it", {
  # No mark, and the partial marks EF and EF BB, which no Tester run covers.
  for (lead in list(raw(), vg_bom[1L], vg_bom[1:2])) {
    info <- paste(length(lead), "lead bytes")
    dup <- vg_rows(vg_body(vg_dup_lines, lead), vg_dup)
    expect_identical(dup$line, 2L, info = info)
    expect_match(dup$message, "(line 1)", fixed = TRUE, info = info)
    again <- vg_rows(vg_body(vg_rep_lines, lead), vg_rep)
    expect_identical(again$line, 4L, info = info)
    expect_match(again$message, "as line 1 in", fixed = TRUE, info = info)
  }
})

test_that("a BOM on a comment or blank line 1 leaves the group notes alone", {
  for (first in c("# note", "")) {
    for (case in list(list(vg_dup_lines, vg_dup), list(vg_rep_lines, vg_rep))) {
      lines <- c(first, case[[1L]])
      marked <- vg_rows(vg_body(lines), case[[2L]])
      expect_identical(nrow(marked), 1L, info = first)
      expect_identical(marked, vg_rows(vg_body(lines, raw()), case[[2L]]),
                       info = first)
    }
  }
})

test_that("byte_order_mark fires on every body a BOM leads", {
  for (lines in list(vg_dup_lines, vg_rep_lines, c("# note", vg_dup_lines),
                     character())) {
    expect_identical(vg_rows(vg_body(lines), "byte_order_mark")$line, 1L)
  }
})

# --- Misspelled field names Bing's crawlers obey ----------------------------

# The `code` message on one body, as one string.
vg_text <- function(lines, code) {
  vg_rows(vg_body(lines, lead = raw()), code)$message
}
vg_bing <- function(lines, token) {
  robots_evaluate_text_v1(vg_body(lines, lead = raw()),
                          "https://example.com/x", token,
                          reader = "bing")$results$url_decision
}

test_that("a joined row reads a misspelled line as the crawler it names does", {
  code <- "user_agent_joined_across_directive"
  tail <- c("Sitemap: https://example.com/s.xml", "User-agent: Foo",
            "Disallow: /x")
  # Each reads line 1, so its group ends at line 2; no other crawler does.
  for (token in c("bingbot", "adidxbot")) {
    lines <- c(paste("Useragent:", token), tail)
    expect_match(vg_text(lines, code), "Bing ends the group at line 2",
                 fixed = TRUE)
    expect_identical(vg_bing(lines, token), "allow", info = token)
  }
  expect_match(vg_text(c("Useragent: Other", tail), code), paste(
    "Bing reads line 1 as a User-agent line only for Bingbot and AdIdxBot"
  ), fixed = TRUE)
  # Here nothing comes between the two for Bingbot, and the typo does for
  # every other Bing token.
  lines <- c("User-agent: *", "Useragent: Bar", "User-agent: Foo",
             "Crawl-delay: 5", "Disallow: /x")
  expect_identical(vg_bing(lines, "bingbot"), "disallow")
  every <- paste("neither gives them to every other crawler that follows",
                 "`User-agent: *`")
  expect_match(vg_text(append(lines, "Crawl-delay 5", 2L), code), paste0(
    every, ". Bing ends the group at line 3, and Yandex at line 2, so neither",
    " gives them to Bingbot."
  ), fixed = TRUE)
  expect_match(vg_text(append(lines, "Sitemap x", 2L), code), paste0(
    every, ". Bing's reading of line 3 is untested; Yandex ends the group at",
    " line 2, so it does not give them to Bingbot."
  ), fixed = TRUE)
  lines <- c("Useragent: *", tail)
  text <- vg_text(lines, code)
  expect_match(text, "Bing ends the group at line 2", fixed = TRUE)
  expect_match(text, "neither gives them to Bingbot", fixed = TRUE)
  expect_match(text, "to every other crawler that follows `User-agent: *`",
               fixed = TRUE)
  # Once a line names bingbot, `*` is not its group.
  named <- c("Useragent: bingbot", "Disallow: /y", lines)
  expect_no_match(vg_text(named, code), "to Bingbot", fixed = TRUE)
  # Line 1 is named by a count alone. Bingbot reads line 9, so for it the
  # Sitemap cuts line 1 off; for every other Bing token nothing does.
  lines <- c(paste("User-agent:", c("bingbot", paste0("Bot", LETTERS[1:6]))),
             "Sitemap: https://example.com/s.xml", "Useragent: Foo",
             "Disallow: /x")
  expect_match(vg_text(lines, code),
               "Whether Bing and Yandex give them to the 2 other crawlers",
               fixed = TRUE)
})

test_that("an AI-training row says what Bingbot joins where it differs", {
  code <- "ai_training_token_stacked"
  policy <- c("User-agent: __usage_ai-training", "Disallow: /x")
  star <- c("User-agent: *", "Useragent: Bar", policy)
  text <- vg_text(star, code)
  expect_match(text, "Bing's parser ends the group at a line between",
               fixed = TRUE)
  expect_match(text, "For Bingbot, Bing's parser joins them too", fixed = TRUE)
  expect_identical(vg_bing(star, "bingbot"), "disallow")
  expect_identical(vg_bing(star, "examplebot"), "allow")
  # Without a misspelled line nothing is added.
  expect_no_match(vg_text(c("User-agent: *", policy), code), "For Bingbot")
  # A row naming Bingbot gives its reading alone.
  text <- vg_text(c("User-agent: bingbot", "Useragent: __usage_ai-training",
                    "Sitemap x", policy), code)
  expect_match(text, "For Bingbot, Bing's reading of line 3 is untested",
               fixed = TRUE)
  expect_no_match(text, "Bing's parser ends the group", fixed = TRUE)
  # `*` is not Bingbot's group once a line names it.
  text <- vg_text(c("User-agent: bingbot", "Disallow: /y", star), code)
  expect_match(text, "Bing's parser ends the group at a line between",
               fixed = TRUE)
  expect_no_match(text, "For Bingbot")
})

test_that("an AI-training row says which Bing crawlers read a line", {
  code <- "ai_training_token_stacked"
  sitemap <- "Sitemap: https://example.com/s.xml"
  policy <- c("User-agent: __usage_ai-training", "Disallow: /x")
  unread <- "Yandex's parser does not read line %d as a User-agent line, and "
  both <- paste0(unread, "of Bing's crawlers only Bingbot and AdIdxBot do.")
  joins <- " For Bingbot, Bing's parser joins them too."
  ends <- " Bing's parser ends the group at a line between the two."
  # list(lines, the line Yandex does not read, what follows)
  for (case in list(
    list(c("Useragent: *", policy), 1L, joins),
    list(c("User-agent: *", "Useragent: __usage_ai-training", "Disallow: /x"),
         2L, joins),
    list(c("User agent: *", policy), 1L, joins),
    list(c("Useragent: bingbot", sitemap, policy), 1L,
         paste0(" For Bingbot,", ends)),
    list(c("User agent: adidxbot", sitemap, policy), 1L,
         paste0(" For AdIdxBot,", ends)),
    # No Bing crawler that the row is about reads line 1.
    list(c("User agent: Foo", sitemap, policy), 1L, ""),
    # Bingbot reads line 1, and not line 3.
    list(c("Useragent: bingbot", sitemap, "UserAgent: __usage_ai-training",
           "Disallow: /x"), 1L,
         paste(" For Bingbot, Bing's parser does not read line 3 as a",
               "User-agent line."))
  )) {
    expect_match(vg_text(case[[1L]], code), paste0(
      ". ", sprintf(both, case[[2L]]), case[[3L]], " Give the policy"
    ), fixed = TRUE, info = paste(case[[1L]], collapse = " | "))
    read <- vapply(c("canonical", "bingbot", "adidxbot"), function(reading) {
      native <- bing_parse_inventory(list(vg_body(case[[1L]], lead = raw())),
                                     reading = reading)[[1L]]
      case[[2L]] %in% unlist(native$groups$agent_lines)
    }, NA, USE.NAMES = FALSE)
    expect_identical(read, c(FALSE, TRUE, TRUE))
  }
  # No Bing crawler reads this name.
  expect_match(vg_text(c("UserAgent: *", "Useragent: Foo", policy), code),
               "Bing's and Yandex's parsers do not read line 1 as",
               fixed = TRUE)
  # Two names in a row share one group on purpose.
  for (agent in c("Useragent: bingbot", "User agent: adidxbot")) {
    expect_identical(nrow(vg_rows(vg_body(c(agent, policy), lead = raw()),
                                  code)), 0L, info = agent)
  }
})

# --- Colon-less field lines between stacked User-agent lines ----------------

# A line with no colon between stacked User-agent lines. Bing's tester (Bing
# Webmaster Tools, bingbot and adidxbot stack-names-v1 captures, 2026-12-12
# and 2026-12-16) ended the run at `Disallow /x` and at `Crawl-delay 5`, and
# read through `Foobar`; the package's matcher does the same with the last two
# (robotstxtbing 0.5.0). A colon-less Disallow it reads through stays untested
# and names the similar captured line; every other line it reads through for
# its field name stays untested.
vg_joined <- function(mid) {
  c("User-agent: a", mid, "User-agent: b", "Disallow: /")
}
vg_stacked <- function(mid) {
  c("User-agent: *", mid, "User-agent: __usage_ai-training", "Disallow: /")
}
vg_sitemap <- "Sitemap: https://example.com/s.xml"
vg_bing_all <- function(lines) {
  vapply(c("a", "b", "examplebot"), function(token) vg_bing(lines, token),
         "", USE.NAMES = FALSE)
}
vg_yandex_all <- function(lines) {
  vapply(c("a", "b", "examplebot"), function(token) {
    robots_evaluate_text_v1(vg_body(lines, lead = raw()),
                            "https://example.com/x", token,
                            reader = "yandex")$results$url_decision
  }, "", USE.NAMES = FALSE)
}
# A colon-less Disallow read through: untested, naming the captured line.
vg_like <- function(line, whose = "Bing's") {
  sprintf(paste("%s reading of line %d is untested, though Bing's tester",
                "ended a stacked run at the similar `Disallow /x` on two",
                "capture dates"), whose, line)
}

test_that("a stacked colon-less Disallow names the similar captured line", {
  joined <- "user_agent_joined_across_directive"
  stacked <- "ai_training_token_stacked"
  like <- vg_like(2L, "its")
  # The captured shape is a rule to Google, which ends the run there: no
  # stack row reaches it.
  for (lines in list(vg_joined("Disallow /x"),
                     vg_joined(c("Disallow /x", vg_sitemap)),
                     vg_stacked("Disallow /x"))) {
    for (code in c(joined, stacked)) {
      expect_identical(vg_text(lines, code), character(),
                       info = paste(c(lines, code), collapse = " | "))
    }
  }
  for (mid in c("Disallow /a b", "DISALLOW /a b", "disallow\t/a b",
                "Disallow")) {
    lines <- vg_joined(c(mid, vg_sitemap))
    text <- vg_text(lines, joined)
    expect_match(text, paste0("Bing ends the group by line 3 (", like,
                              "), and Yandex at line 3, so neither gives"),
                 fixed = TRUE, info = mid)
    expect_no_match(text, "move line", fixed = TRUE)
    expect_identical(vg_bing_all(lines), c("allow", "disallow", "allow"),
                     info = mid)
  }
  text <- vg_text(vg_stacked("Disallow"), stacked)
  expect_match(text, paste0(vg_like(2L), "; Yandex's parser joins them."),
               fixed = TRUE)
  expect_identical(vg_bing_all(vg_stacked("Disallow")), rep("disallow", 3L))
  # CR-only line ends read the same.
  expect_identical(
    vg_rows(vg_body(vg_stacked("Disallow"), lead = raw(), end = "\r"),
            stacked)$message,
    text
  )
  text <- vg_text(vg_stacked(c("Disallow", vg_sitemap)), stacked)
  expect_match(text, paste0("Bing's parser ends the group by line 3 (", like,
                            "), and Yandex's at line 3."), fixed = TRUE)
  # Bing alone ends the group.
  lines <- vg_joined(c("Disallow /a b", "Foo bar"))
  expect_match(vg_text(lines, joined),
               paste0("Bing ends the group by line 3 (", like, "), so only",
                      " Yandex gives these rules to a."), fixed = TRUE)
  expect_identical(vg_bing_all(lines), c("allow", "disallow", "allow"))
  expect_identical(vg_yandex_all(lines), c("disallow", "disallow", "allow"))
  # Yandex does not read Bingbot's typo line 4 as User-agent: only Yandex
  # would give.
  lines <- c("User-agent: bingbot", "disallow /a b", vg_sitemap,
             "Useragent: b", "Disallow: /")
  expect_match(vg_text(lines, joined),
               paste0("Bing ends the group by line 3 (", like, "), so only",
                      " Yandex gives these rules to bingbot."), fixed = TRUE)
  expect_identical(vg_bing(lines, "bingbot"), "allow")
  # The spelling its own crawlers obey is a rule, which ends the run.
  lines[[2L]] <- "Disallow /a b"
  expect_match(vg_text(lines, joined), paste(
    "Bing ends the group at line 2, so only Yandex gives these rules to",
    "bingbot."
  ), fixed = TRUE)
  expect_identical(vg_bing(lines, "bingbot"), "allow")
  # Yandex does not read line 1, which Bingbot does.
  lines <- c("Useragent: bingbot", "disallow /a b", vg_sitemap,
             "User-agent: b", "Disallow: /")
  expect_match(vg_text(lines, joined),
               paste0("Bing ends the group by line 3 (", like, "), and",
                      " Yandex does not read line 1 as a User-agent line, so",
                      " neither gives these rules to bingbot."), fixed = TRUE)
  expect_identical(vg_bing(lines, "bingbot"), "allow")
  # A misspelled name is no field name: Bing ends the run there.
  expect_match(vg_text(vg_joined(c("Disalow /a b", vg_sitemap)), joined),
               "Bing ends the group at line 2, and Yandex at line 3, so",
               fixed = TRUE)
})

test_that("a second word lets Crawl-delay or an unknown word end the run", {
  joined <- "user_agent_joined_across_directive"
  stacked <- "ai_training_token_stacked"
  for (mid in c("Crawl-delay 5", "crawl-delay 5", "Crawl-delay\t1.5",
                " Crawl-delay 5 # note")) {
    lines <- vg_joined(mid)
    expect_match(vg_text(lines, joined),
                 paste("Bing ends the group at line 2, so only Yandex gives",
                       "these rules to a."), fixed = TRUE, info = mid)
    expect_identical(vg_bing_all(lines), c("allow", "disallow", "allow"),
                     info = mid)
    expect_identical(vg_yandex_all(lines), c("disallow", "disallow", "allow"),
                     info = mid)
    expect_match(vg_text(vg_stacked(mid), stacked),
                 paste("Bing's parser ends the group at a line between the",
                       "two; Yandex's joins them."),
                 fixed = TRUE, info = mid)
    # Only the two named lines get the rules on Bing.
    expect_identical(vg_bing_all(vg_stacked(mid)), rep("allow", 3L),
                     info = mid)
    expect_identical(vg_yandex_all(vg_stacked(mid)), rep("disallow", 3L),
                     info = mid)
  }
  # Yandex ends the run at line 3; Bing already did at line 2.
  expect_match(vg_text(vg_joined(c("Crawl-delay 5", vg_sitemap)), joined),
               paste("Bing ends the group at line 2, and Yandex at line 3, so",
                     "neither gives these rules to a."), fixed = TRUE)
  # Alone, `Crawl-delay` is read through, and no capture covers it.
  lines <- vg_joined(c("Crawl-delay", vg_sitemap))
  expect_match(vg_text(lines, joined),
               paste("Bing ends the group by line 3 (its reading of line 2 is",
                     "untested), and Yandex at line 3, so neither gives"),
               fixed = TRUE)
  expect_match(vg_text(vg_stacked("Crawl-delay"), stacked),
               paste("Bing's reading of line 2 is untested; Yandex's parser",
                     "joins them."),
               fixed = TRUE)
  expect_identical(vg_bing_all(vg_joined("Crawl-delay")),
                   c("disallow", "disallow", "allow"))
  # Google reads no field in `Foo bar baz` or in a single word, so the row
  # comes from the Sitemap line.
  lines <- vg_joined(c("Foo bar baz", vg_sitemap))
  expect_match(vg_text(lines, joined), "Bing ends the group at line 2, and",
               fixed = TRUE)
  lines <- vg_joined(c("Foobar", vg_sitemap))
  expect_match(vg_text(lines, joined),
               "Bing and Yandex end the group at line 3, so neither gives",
               fixed = TRUE)
  # A single unknown word joins the two for both.
  expect_match(vg_text(vg_stacked("Foobar"), stacked),
               "Bing's and Yandex's parsers join them too.", fixed = TRUE)
  expect_identical(vg_bing_all(vg_joined("Foobar")),
                   c("disallow", "disallow", "allow"))
})

test_that("other colon-less or malformed lines stay untested on Bing", {
  joined <- "user_agent_joined_across_directive"
  stacked <- "ai_training_token_stacked"
  lines <- vg_joined(c("Allow /a b", vg_sitemap))
  expect_match(vg_text(lines, joined),
               paste("Bing ends the group by line 3 (its reading of line 2 is",
                     "untested), and Yandex at line 3"), fixed = TRUE)
  expect_identical(vg_bing_all(lines), c("allow", "disallow", "allow"))
  lines <- vg_joined("Sitemap x")
  text <- vg_text(lines, joined)
  expect_match(text, paste("Bing's reading of line 2 is untested, so it may",
                           "give, and Yandex gives these rules to a."),
               fixed = TRUE)
  expect_match(text, paste("move line 2 out from between the `User-agent`",
                           "lines, so every parser reads one group"),
               fixed = TRUE)
  expect_identical(vg_bing_all(lines), c("disallow", "disallow", "allow"))
  expect_identical(vg_yandex_all(lines), c("disallow", "disallow", "allow"))
  for (mid in c("Sitemap x", "User-agent x y")) {
    expect_match(vg_text(vg_stacked(mid), stacked),
                 paste("Bing's reading of line 2 is untested; Yandex's parser",
                       "joins them."), fixed = TRUE, info = mid)
  }
  expect_match(vg_text(vg_stacked("Disé: /x"), stacked),
               paste("Bing's reading of line 2 is untested, and Yandex's",
                     "parser ends the group at line 2."), fixed = TRUE)
  # A byte-order mark leading line 1 is no User-agent line to Bing.
  lines <- c("User-agent: a", "User-agent: b", vg_sitemap, "User-agent: c",
             "Disallow: /y")
  expect_match(vg_rows(vg_body(lines), joined)$message,
               paste("Bing does not read line 1 as a User-agent line, and",
                     "Yandex ends the group at line 3, so neither gives them",
                     "to a."), fixed = TRUE)
})

test_that("a line whose colon proves nothing stays untested on Yandex", {
  # Yandex's tester skipped lines with no colon (2026-12-27 and 2026-12-30). No
  # capture has a line that starts with one, or one with a colon in its comment
  # alone, between two User-agent lines.
  joined <- "user_agent_joined_across_directive"
  stacked <- "ai_training_token_stacked"
  for (mid in c(": baz", "Sitemap x # a: b")) {
    expect_match(vg_text(vg_stacked(mid), stacked),
                 "Bing's and Yandex's readings of line 2 are untested.",
                 fixed = TRUE, info = mid)
    expect_match(vg_text(vg_joined(c(mid, vg_sitemap)), joined),
                 paste("Bing and Yandex end the group by line 3 (their",
                       "readings of line 2 are untested), so neither gives"),
                 fixed = TRUE, info = mid)
    text <- vg_text(vg_stacked(c(mid, vg_sitemap)), stacked)
    expect_match(text, paste("Bing's and Yandex's parsers end the group by",
                             "line 3 (their readings of line 2 are untested)."),
                 fixed = TRUE, info = mid)
  }
  expect_match(vg_text(vg_stacked("Foobar # a: b"), stacked),
               paste("Bing's parser joins them too; Yandex's reading of line",
                     "2 is untested."), fixed = TRUE)
  expect_match(vg_text(vg_joined("Crawl-delay 5 # a: b"), joined),
               paste("Yandex's reading of line 2 is untested; Bing ends the",
                     "group at line 2, so it does not give these rules to a."),
               fixed = TRUE)
  expect_match(vg_text(vg_joined("Sitemap x # a: b"), joined),
               paste("Bing's and Yandex's readings of line 2 are untested, so",
                     "either may give"), fixed = TRUE)
  expect_match(vg_text(vg_joined(c("Disallow /a b # a: b", vg_sitemap)),
                       joined),
               paste0("Bing ends the group by line 3 (", vg_like(2L, "its"),
                      "), and Yandex by line 3 (its reading of line 2 is",
                      " untested), so neither gives"), fixed = TRUE)
})

test_that("a line only Google reads as blank ends no list on Yandex", {
  # Google trims a form feed; to Yandex it is a line with no colon.
  code <- "user_agent_joined_across_blank"
  for (mid in c("\f", "\v")) {
    lines <- vg_joined(mid)
    text <- vg_text(lines, code)
    expect_match(text, paste(
      "line. Google, Bing and Yandex read one group, so the rules on line 4",
      "apply to both, including a full block (`Disallow: /`, line 4)."
    ), fixed = TRUE)
    expect_no_match(text, "Not every crawler", fixed = TRUE)
    expect_identical(vg_yandex_all(lines), c("disallow", "disallow", "allow"))
  }
  # With a colon in its comment it is untested, though Google sees a comment.
  stacked <- "ai_training_token_stacked"
  big <- paste0("#", strrep("x", 66000L))
  for (mid in c("\f # a: b", "\f# a: b")) {
    expect_match(vg_text(vg_joined(mid), code), paste(
      "line. Google and Bing read one group, so the rules on line 4 apply to",
      "both, including a full block (`Disallow: /`, line 4). Yandex's reading",
      "of line 2 is untested."
    ), fixed = TRUE)
    expect_match(vg_text(vg_joined(c(mid, "")), code), paste(
      "as at line 3 (its reading of line 2 is untested), and gives a no rules"
    ), fixed = TRUE)
    for (lines in list(vg_stacked(mid), c(vg_stacked(mid), big))) {
      text <- vg_text(lines, stacked)
      expect_match(text, "Yandex's reading of line 2 is untested",
                   fixed = TRUE)
      expect_no_match(text, "Yandex's ends the group", fixed = TRUE)
    }
  }
  body <- vg_body(vg_stacked("@ # a: b"), lead = raw())
  body[body == charToRaw("@")] <- as.raw(0L)
  expect_match(vg_rows(body, stacked)$message,
               "Yandex's reading of line 2 is untested", fixed = TRUE)
  # The line named is the one that ends the list.
  lines <- vg_joined(c("\f", ""))
  expect_match(vg_text(lines, code), "as at line 3, and gives a no rules",
               fixed = TRUE)
  expect_identical(vg_yandex_all(lines), c("allow", "disallow", "allow"))
  # The blank after `b` cuts `a` off, so no line between the two is named.
  lines <- c("User-agent: a", "\f", "User-agent: b", "", "User-agent: c",
             "Disallow: /")
  text <- vg_text(lines, code)[[1L]]
  expect_no_match(text, "NA", fixed = TRUE)
  expect_match(text, "Not every crawler groups the lines of this file",
               fixed = TRUE)
})

test_that("Bing's line kinds tell lines with no colon apart", {
  lines <- list(
    charToRaw("Disallow /x"), charToRaw("DISALLOW\t/x"),
    c(charToRaw("Disallow "), as.raw(0xff)), charToRaw("Crawl-delay 5"),
    charToRaw("Crawl-delay 10"), charToRaw("crawl-delay 5"),
    charToRaw("Crawl-delay  5"), charToRaw("Crawl-delay 5 "),
    charToRaw(" Crawl-delay 5"), charToRaw("Crawl-delay 5 # c"),
    charToRaw("Crawl-delay 1.5"), charToRaw("Crawl-delay 5x"),
    c(charToRaw("Crawl-delay 5"), as.raw(0xff)), charToRaw("Crawl-delay "),
    charToRaw("crawl-delay"), charToRaw("Sitemap x"), charToRaw("Allow /x"),
    charToRaw("User-agent x"), charToRaw(": baz"),
    as.raw(c(0x44, 0xe9, 0x3a, 0x20, 0x2f)),
    c(vg_bom, charToRaw("Disallow /x")), as.raw(c(0x44, 0x00, 0x20, 0x2f)),
    charToRaw("Disalow /x"), charToRaw("Foobar"), charToRaw("Disallow/x"),
    c(vg_bom, charToRaw("Disallow"))
  )
  # Each parsed alone, as a file of one line.
  kinds <- vapply(lines, function(line) {
    native <- bing_parse_inventory(list(line), reading = "canonical")[[1L]]
    bing_inventory_kinds(native, list(line))
  }, "")
  expect_identical(kinds, c(rep("no_colon_disallow", 3L), rep("end", 10L),
                            rep("malformed", 7L), rep("end", 3L),
                            rep("word", 3L)))
})

vg_note <- paste(
  "The package's Bing matcher does not read this file alike for all of",
  "Bing's crawlers, so check what Bingbot and AdIdxBot do before you change",
  "this line."
)

test_that("a repeated name beside a misspelled line gets facts, no advice", {
  code <- "user_agent_duplicate_in_group"
  # list(line 1, line 2, who reads only line 2); NULL where nobody does.
  for (case in list(
    list("UserAgent: adidxbot", "User agent: AdIdxBot", "AdIdxBot reads"),
    list("UserAgent: bingbot", "Useragent: bingbot", "Bingbot reads"),
    list("Useragent: bingbot", "User-agent: bingbot", "Yandex reads"),
    list("UserAgent: *", "Useragent: *", "Bingbot reads"),
    list("Useragent: *", "User-agent: *", paste(
      "Bing (for crawlers other than Bingbot and AdIdxBot) and Yandex read"
    )),
    list("User agent: Foo", "User-agent: Foo", paste(
      "Bing (for crawlers other than Bingbot and AdIdxBot) and Yandex read"
    )),
    list("User-agent: bingbot", "Useragent: bingbot", NULL),
    list("User agent: bingbot", "Useragent: bingbot", NULL),
    list("Useragent: adidxbot", "UserAgent: adidxbot", NULL)
  )) {
    lines <- c(case[[1L]], case[[2L]], "Disallow: /x")
    name <- sub(".*: ", "", lines[1:2])
    expect_identical(vg_text(lines, code), paste0(
      "`User-agent: ", name[[2L]], "` (line 2) repeats `User-agent: ",
      name[[1L]], "` (line 1) in the same group. Product tokens match ",
      "case-insensitively (RFC 9309 section 2.2.1), so for Google the group ",
      "names the same crawler with or without this line. ",
      if (!is.null(case[[3L]])) paste(
        case[[3L]], "this line as a User-agent line and not line 1. "
      ),
      vg_note
    ), info = paste(lines, collapse = " | "))
  }
  # A misspelled line anywhere in the file is enough.
  lines <- c("UserAgent: bingbot", "User-agent: bingbot",
             "User-agent: bingbot", "Disallow: /x", "Disalow: /y")
  text <- vg_text(lines, code)
  expect_identical(endsWith(text, vg_note), c(TRUE, TRUE))
  expect_match(text[[1L]], "Bingbot and Yandex read this line", fixed = TRUE)
  # Without one, and with both lines read by everyone, the line can go.
  expect_identical(vg_text(c("User-agent: bingbot", "User-agent: BingBot",
                             "Disallow: /x"), code), paste(
    "`User-agent: BingBot` (line 2) repeats `User-agent: bingbot` (line 1) in",
    "the same group. Product tokens match case-insensitively (RFC 9309",
    "section 2.2.1), so the group names the same crawler with or without this",
    "line, and the line can be deleted."
  ))
})

test_that("a rule a misspelled line takes from Bingbot is not said merged", {
  said <- "On Bing, Bingbot does not follow every one of these groups."
  for (agent in c("bingbot", "*")) {
    lines <- c(paste("User-agent:", agent), "Disallow: /y", "Useragent: Foo",
               paste("UserAgent:", agent), "Disallow: /x")
    text <- vg_text(lines, "user_agent_repeated_group")
    expect_match(text, said, fixed = TRUE, info = agent)
    expect_match(text, "so on Google ", fixed = TRUE, info = agent)
    expect_identical(vg_bing(lines, "bingbot"), "allow", info = agent)
    # A name nobody on Bing obeys takes nothing.
    lines[[3L]] <- "UserAgent: Foo"
    expect_no_match(vg_text(lines, "user_agent_repeated_group"), "On Bing")
    expect_identical(vg_bing(lines, "bingbot"), "disallow", info = agent)
  }
  for (agent in c("bingbot", "*")) {
    lines <- c(paste("User-agent:", agent), "Disallow:", "Useragent: Foo",
               paste("UserAgent:", agent), "Disallow: /")
    code <- "empty_disallow_with_full_block"
    expect_match(vg_text(lines, code), "but Bing does not for Bingbot",
                 fixed = TRUE, info = agent)
    expect_identical(vg_bing(lines, "bingbot"), "allow", info = agent)
    lines[[3L]] <- "UserAgent: Foo"
    expect_no_match(vg_text(lines, code), "but Bing does not")
    expect_identical(vg_bing(lines, "bingbot"), "disallow", info = agent)
  }
})

test_that("the byte-order mark row reads line 1 as the crawler it names", {
  text <- function(...) vg_rows(vg_body(c(...)), "byte_order_mark")$message
  lost <- "the User-agent line is lost"
  for (line in c("Useragent: bingbot", "Useragent: *", "User agent: bingbot",
                 "User agent: adidxbot", "Useragent: adidxbot",
                 "useragent: bingbot")) {
    expect_match(text(line, "Disallow: /x"), lost, fixed = TRUE, info = line)
    expect_match(text(line, "Disallow: /x"), paste(
      "Of Bing's crawlers, only Bingbot and AdIdxBot read this line as",
      "`User-agent`."
    ), fixed = TRUE, info = line)
  }
  for (line in c("User agent: Foo", "User-agent Other")) {
    expect_no_match(text(line, "Disallow: /x"), lost, fixed = TRUE)
    expect_match(text(line, "Disallow: /x"), paste(
      "only Bingbot and AdIdxBot read it as `User-agent`, and it names",
      "neither, but a User-agent or Sitemap line put there would be lost."
    ), fixed = TRUE, info = line)
  }
  # Bingbot reads line 2 as a User-agent line.
  expect_match(text("User-agent: bingbot", "Useragent: Foo", "Disallow: /x"),
               "its group names only the crawlers of the User-agent lines",
               fixed = TRUE)
  for (line in c("Disalow: /x", "Disallow /x", "Disallow\t/x")) {
    expect_match(text(line), "a Disallow line before any User-agent line",
                 fixed = TRUE, info = line)
  }
  for (line in c("Allowed: /x", "Allow\u00ba: /x", "Allow /x")) {
    expect_match(text(line), "an Allow line before any User-agent line",
                 fixed = TRUE, info = line)
  }
  expect_no_match(text("User-agent: bingbot", "Disalow: /x"),
                  "Of Bing's crawlers")
  expect_no_match(text("UserAgent: bingbot", "Disallow: /x"), lost)
})

test_that("a joined row names the Bing crawlers that read a misspelled line", {
  joined <- function(...) {
    body <- paste0(c(...), "\n", collapse = "")
    d <- robots_validate_text(body)$diagnostics
    d$message[d$code == "user_agent_joined_across_directive"]
  }
  after <- c("Crawl-delay: 5", "User-agent: Foo", "Disallow: /x")
  only <- function(line) {
    paste0("Bing reads line ", line, " as a User-agent line only for Bingbot ",
           "and AdIdxBot, and Yandex does not read line ", line)
  }
  for (key in c("Useragent", "User agent", "User-agents")) {
    bar <- paste0(key, ": Bar")
    expect_match(joined("User-agent: *", bar, after), only(2), fixed = TRUE)
    expect_match(joined(bar, after), only(1), fixed = TRUE)
  }
  # AdIdxBot reads a `Useragent` line that names it.
  expect_match(joined("User-agent: *", "Useragent: adidxbot", after), paste(
    "Bing ends the group at line 3, and Yandex does not read line 2 as a",
    "User-agent line, so neither gives these rules to adidxbot."
  ), fixed = TRUE)
  # No Bing crawler reads this spelling.
  expect_match(joined("User-agent: *", "UserAgent: Bar", after),
               "Bing and Yandex do not read line 2 as a User-agent line",
               fixed = TRUE)
})

test_that("a repeated group says where a Bing crawler follows fewer", {
  code <- "user_agent_repeated_group"
  said <- "On Bing, %s does not follow every one of these groups."
  # list(lines, crawler, whether it drops a rule line of the groups)
  for (case in list(
    # Bing matches no `adidxbot/2.0` and no `bingbot,2` to its crawlers, but
    # `bingbot2` and `adidxbot.x`.
    list(c("User-agent: adidxbot/2.0", "Disallow: /a",
           "User-agent: adidxbot", "Disalow: /b"), "AdIdxBot", TRUE),
    list(c("User-agent: adidxbot/2.0", "User-agent: adidxbot",
           "Disallow: /a", "User-agent: adidxbot", "Disalow: /b"),
         "AdIdxBot", FALSE),
    list(c("User-agent: bingbot,2", "Disallow: /a",
           "User-agent: bingbot", "Disalow: /b"), "Bingbot", TRUE),
    list(c("User-agent: bingbot2", "Disallow: /a",
           "User-agent: bingbot", "Disalow: /b"), "Bingbot", FALSE),
    list(c("User-agent: adidxbot.x", "Disallow: /a",
           "User-agent: adidxbot", "Disalow: /b"), "AdIdxBot", FALSE),
    # A misspelled rule counts too.
    list(c("User-agent: bingbot", "Disallow: /y", "Useragent: Foo",
           "UserAgent: bingbot", "Disalow: /x"), "Bingbot", TRUE),
    # So does one with no colon.
    list(c("User-agent: bingbot,2", "Disallow: /a",
           "User-agent: bingbot", "Disallow /b"), "Bingbot", TRUE),
    # AdIdxBot reads no `DisallowFoo`, so it drops no rule of line 3's group.
    list(c("User-agent: adidxbot", "Disallow: /y", "User agent: Foo",
           "UserAgent: adidxbot", "DisallowFoo: /x"), "AdIdxBot", FALSE),
    list(c("User-agent: bingbot", "Disallow: /y", "User-agent: bingbot",
           "Disalow: /x"), "Bingbot", FALSE)
  )) {
    info <- paste(case[[1L]], collapse = " | ")
    text <- vg_text(case[[1L]], code)
    expect_length(text, 1L)
    expect_identical(grepl(sprintf(said, case[[2L]]), text, fixed = TRUE),
                     case[[3L]], info = info)
    expect_identical(grepl("so on Google ", text, fixed = TRUE), case[[3L]],
                     info = info)
  }
  expect_identical(vg_text(c("User-agent: adidxbot/2.0", "Disallow: /a",
                             "User-agent: adidxbot", "Disalow: /b"), code),
    paste(
      "`User-agent: adidxbot` (line 3) names adidxbot, as line 1 in an earlier",
      "group already does. Google merges these groups, so on Google adidxbot",
      "follows the rules of both groups together. On Bing, AdIdxBot does not",
      "follow every one of these groups. Not every crawler groups the lines of",
      "this file as Google does, so check what each does before you change",
      "this line."
    )
  )
  # A later `bingbot2` has its own row, and this one leaves it out.
  expect_length(vg_text(c("User-agent: bingbot", "Disalow: /b",
                          "User-agent: bingbot2", "Disallow: /a"), code), 0L)
})

test_that("a full block can spare both Bing crawlers", {
  code <- "empty_disallow_with_full_block"
  for (agent in c("bingbot", "*")) {
    lines <- c(paste("User-agent:", agent), "User-agent: adidxbot",
               "Disallow:", "User agent: Foo", paste("UserAgent:", agent),
               "UserAgent: adidxbot", "Disallow: /")
    expect_match(vg_text(lines, code), paste(
      "block every path (but Bing does not for Bingbot or AdIdxBot, which",
      "reads the groups otherwise); Yandex"
    ), fixed = TRUE, info = agent)
    for (token in c("bingbot", "adidxbot")) {
      expect_identical(vg_bing(lines, token), "allow", info = agent)
    }
  }
})

test_that("a `*` rule that a Bing crawler does obey is not said lost there", {
  lost <- "wildcard_disallows_not_inherited"
  # list(lines, code, the readers of the main claim, what is added)
  for (case in list(
    list(c("User-agent: adidxbot", "Allow: /b", "UserAgent: *",
           "Disalow: /a"), lost, "On Google and Yandex, ",
         " On Bing, AdIdxBot does obey line 4."),
    # Yandex reads no `UserAgent: *` either, so it too gives bingbot line 4.
    list(c("User-agent: bingbot", "Allow: /b", "UserAgent: *",
           "Disallow: /a", "Disalow: /z"), lost, "On Google, ",
         " On Bing, Bingbot does obey lines 4-5."),
    list(c("User-agent: bingbot", "User-agent: adidxbot", "Allow: /b",
           "UserAgent: *", "Disalow: /a"), lost, "On Google and Yandex, ",
         paste(" On Bing, Bingbot does obey line 5. On Bing, AdIdxBot does",
               "obey line 5.")),
    list(c("User-agent: bingbot", "Disallow: /b", "UserAgent: *",
           "Dissallow: /b/c", "Allow: /b/d"), "wildcard_rules_not_inherited",
         "On Google, ", " On Bing, Bingbot does obey lines 4-5."),
    # Yandex reads neither of the last two lines, so there `*` blocks nothing.
    list(c("User-agent: bingbot", "Disallow: /", "Allow: /b", "UserAgent: *",
           "Disallowed: /b/c"), "allow_reopens_wildcard_disallow",
         "On Google, ", " On Bing, Bingbot does obey line 5."),
    list(c("User-agent: adidxbot", "Allow: /b", "UserAgent: *",
           "Disallow /a"), lost, "On Google and Yandex, ",
         " On Bing, AdIdxBot does obey line 4."),
    # AdIdxBot reads no `DisallowFoo`.
    list(c("User-agent: adidxbot", "Allow: /b", "UserAgent: *",
           "DisallowFoo: /a"), lost, "", NULL),
    # Bingbot reads line 3, so line 4 is not in its group.
    list(c("User-agent: bingbot", "Allow: /b", "Useragent: *",
           "Disallow: /a", "User-agent: Foo", "Allow: /"), lost, "", NULL),
    # The spelled-out Disallow too: Bing gives Bingbot line 4.
    list(c("User-agent: bingbot", "Allow: /b", "UserAgent: *",
           "Disallow: /a"), lost, "On Google, ",
         " On Bing, Bingbot does obey line 4.")
  )) {
    info <- paste(case[[1L]], collapse = " | ")
    text <- vg_text(case[[1L]], case[[2L]])
    text <- text[grepl("bingbot|adidxbot", text)]
    expect_length(text, 1L)
    expect_match(text, paste0("^", case[[3L]],
                              "(bingbot|adidxbot)( and adidxbot)? obeys? only"),
                 info = info)
    if (is.null(case[[4L]])) {
      expect_no_match(text, "does obey", info = info)
    } else {
      expect_true(endsWith(text, case[[4L]]), info = info)
    }
  }
  # What the rows rest on.
  lines <- c("User-agent: adidxbot", "Allow: /b", "UserAgent: *", "Disalow: /x")
  expect_identical(vg_bing(lines, "adidxbot"), "disallow")
  lines <- c("User-agent: bingbot", "Allow: /b", "UserAgent: *",
             "Disallow: /x", "Disalow: /z")
  for (reader in c("bing", "yandex")) {
    expect_identical(
      robots_evaluate_text_v1(paste0(lines, "\n", collapse = ""),
                              "https://example.com/x", "bingbot",
                              reader = reader)$results$url_decision,
      "disallow", info = reader
    )
  }
  lines <- c("User-agent: bingbot", "Disallow: /", "Allow: /b", "UserAgent: *",
             "Disallowed: /b/c")
  unnamed <- vapply(c("google", "yandex"), function(reader) {
    robots_evaluate_text_v1(paste0(lines, "\n", collapse = ""),
                            "https://example.com/b/c", "nobodysbot",
                            reader = reader)$results$url_decision
  }, "")
  expect_identical(unname(unnamed), c("disallow", "allow"))
})

# Files that Google's parser groups otherwise than Bing's, Yandex's or the RFC
# 9309 reader. No row may call a line one of them needs idle, or say that an
# engine merges or joins what its own parse keeps apart.
vg_apart <- paste(
  "Not every crawler groups the lines of this file as Google does, so check",
  "what each does before you change this line."
)
vg_split <- function(file) strsplit(file, " | ", fixed = TRUE)[[1L]]
vg_decide <- function(lines, reader, token,
                      paths = c("/", "/a", "/x", "/y")) {
  robots_evaluate_text_v1(
    paste(c(lines, ""), collapse = "\n"),
    paste0("https://example.com", paths), rep(token, length(paths)),
    reader = reader
  )$results$url_decision
}
# The `reader token` pairs that deleting line `at` gives another answer.
vg_changed <- function(lines, at, tokens) {
  who <- expand.grid(token = tokens, stringsAsFactors = FALSE,
                     reader = c("google", "bing", "yandex", "rfc9309"))
  hit <- vapply(seq_len(nrow(who)), function(i) {
    !identical(vg_decide(lines, who$reader[[i]], who$token[[i]]),
               vg_decide(lines[-at], who$reader[[i]], who$token[[i]]))
  }, NA)
  paste(who$reader, who$token)[hit]
}

test_that("a rule some reader still needs is not said to have no effect", {
  # list(file, code, line, who changes when the line goes)
  for (case in list(
    list(paste("User-agent: a | Sitemap: https://example.com/s.xml |",
               "User-agent: b | Disallow: /x | User-agent: a | Disallow: /x"),
         "duplicate_rule", 6L, c("bing a", "yandex a")),
    list(paste("User-agent: a | Crawl-delay: 1 | User-agent: b |",
               "Disallow: /x | User-agent: a | Disallow: /x"),
         "duplicate_rule", 6L, c("bing a", "yandex a")),
    list(paste("User-agent: a |  | User-agent: b | Disallow: /x |",
               "User-agent: a | Disallow: /x"),
         "duplicate_rule", 6L, "yandex a"),
    list(paste("User-agent: YandexBot/3.0 | Disallow: /x |",
               "User-agent: YandexBot | Allow: /x"),
         "disallow_tied_by_allow", 2L, "yandex YandexBot"),
    list(paste("User-agent: YandexBot | Disallow: /x |",
               "User-agent: YandexBot/3.0 | User-agent: YandexBot |",
               "Disallow: /x"),
         "duplicate_rule", 5L, "yandex YandexBot"),
    list(paste("User-agent: a | Disallow: /y | Useragent: b | Disallow: /x |",
               "User-agent: b | Disallow: /x"),
         "duplicate_rule", 6L, c("bing b", "yandex b", "rfc9309 b")),
    # Line 3 alone ends the run of `a` for Bing and Yandex: without it `a`
    # gets /y.
    list(paste("User-agent: a | Disallow /x | Disalow: /x | User-agent: b |",
               "Disallow: /y"),
         "duplicate_rule", 3L, c("bing a", "yandex a")),
    # Line 2, no rule to the RFC 9309 reader, is all that ends the first group
    # for the others.
    list(paste("User-agent: a | Disallawx: /x | User-agent: b |",
               "Disallow: /y | User-agent: a | Allow: /x"),
         "disallow_tied_by_allow", 2L, c("google a", "bing a", "yandex a")),
    # Bing and Yandex give `b` lines 7-8 and `*` line 4 as well.
    list(paste("User-agent: b | Sitemap: s | User-agent: * | Disallow: /x |",
               "User-agent: b | User-agent: * | Disallow: /y | Disallow: /x |",
               "User-agent: * | Disallow: /a"),
         "duplicate_rule", 8L, c("bing b", "yandex b"))
  )) {
    lines <- vg_split(case[[1L]])
    d <- robots_validate_text(paste(c(lines, ""), collapse = "\n"))$diagnostics
    expect_false(any(d$code == case[[2L]] & d$line == case[[3L]]),
                 info = case[[1L]])
    expect_identical(vg_changed(lines, case[[3L]], c("a", "b", "YandexBot")),
                     case[[4L]], info = case[[1L]])
  }
  for (file in c(
    "User-agent: a | Disallow: /x | User-agent: a | Disallow: /x",
    paste("User-agent: a | User-agent: b | Disallow: /x | User-agent: c |",
          "Disallow: /y | User-agent: a | Disallow: /x"),
    paste("User-agent: YandexBot | Disallow: /x | User-agent: YandexBot |",
          "Disallow: /x")
  )) {
    lines <- vg_split(file)
    expect_identical(
      vg_text(lines, "duplicate_rule"),
      sprintf("Rule has no effect: line %d already has the same Disallow.",
              which(lines == "Disallow: /x")[[1L]])
    )
    expect_identical(
      vg_changed(lines, length(lines), c("a", "b", "c", "YandexBot")),
      character(), info = file
    )
  }
  expect_identical(
    vg_text(vg_split(paste("User-agent: a | Disallow: /x | User-agent: a |",
                           "Allow: /x")), "disallow_tied_by_allow"),
    paste("Disallow never takes effect: the Allow on line 4 has the identical",
          "pattern, and Allow wins ties (RFC 9309 section 2.2.2).")
  )
  # Every reader has the same groups, so the row stays, though line 2 or 3
  # alone keeps `a` and `b` apart.
  for (file in c(
    paste("User-agent: a | Disallow: /x | User-agent: b | Disallow: /y |",
          "User-agent: a | Allow: /x"),
    paste("User-agent: a | # c | Disallow: /x | User-agent: b |",
          "Disallow: /y | User-agent: a | Allow: /x")
  )) {
    expect_match(vg_text(vg_split(file), "disallow_tied_by_allow"),
                 "Disallow never takes effect: the Allow on line [67] has")
  }
  # A service's text above the site's own file: its Allow cancels the full block
  # for `*`, also with another group between them.
  for (between in c("", " User-agent: GPTBot | Disallow: / |")) {
    lines <- vg_split(paste0("User-agent: * | Allow: / |", between,
                             " User-agent: * | Disallow: /"))
    expect_match(vg_text(lines, "disallow_tied_by_allow"),
                 paste("^Disallow never takes effect: the Allow on line 2 has",
                       ".* With Allow: / this Disallow: / blocks nothing[.]$"))
  }
  # A crawler its engine selects itself, named after another one.
  lines <- vg_split(paste(
    "User-agent: a | Disallow: /x | User-agent: a | User-agent: YandexBot |",
    "Allow: /x | Disallow: /x | User-agent: YandexBot | Disallow: /a"
  ))
  d <- robots_validate_text(paste(c(lines, ""), collapse = "\n"))$diagnostics
  expect_identical(d$line[d$code == "disallow_tied_by_allow"], c(2L, 6L))
})

test_that("a repeated name another reader needs is not offered for deletion", {
  code <- "user_agent_duplicate_in_group"
  said <- function(text) {
    c(apart = endsWith(text, paste("without this line.", vg_apart)),
      idle = endsWith(text, "this line, and the line can be deleted."))
  }
  # list(file, the repeated line, who changes when it goes)
  for (case in list(
    list(paste("User-agent: bingbot | UserAgent: Foo | User-agent: Bar |",
               "User-agent: bingbot | Disallow: /a"), 4L,
         c("bing bingbot", "yandex bingbot")),
    list(paste("User-agent: adidxbot | UserAgent: Foo | User-agent: Foo |",
               "User-agent: adidxbot | Disallow: /x"), 3:4,
         c("bing adidxbot", "bing Foo", "yandex adidxbot", "yandex Foo",
           "rfc9309 Foo")),
    # Yandex does not read line 1.
    list("UserAgent: a | User-agent: a | Disallow: /x", 2L,
         c("bing a", "yandex a", "rfc9309 a")),
    # Line 3, no User-agent line to Bing or Yandex, ends their run of `a`.
    list(paste("User-agent: a | User-agent: Foo | UserAgent: Foo |",
               "User-agent: b | Disallow: /x"), 3L,
         c("bing a", "bing Foo", "yandex a", "yandex Foo"))
  )) {
    lines <- vg_split(case[[1L]])
    for (text in vg_text(lines, code)) {
      expect_identical(said(text), c(apart = TRUE, idle = FALSE),
                       info = case[[1L]])
      expect_match(text, "so for Google the group names", fixed = TRUE)
    }
    d <- robots_validate_text(paste(c(lines, ""), collapse = "\n"))$diagnostics
    expect_identical(d$line[d$code == code], case[[2L]], info = case[[1L]])
    changed <- lapply(case[[2L]], function(at) {
      vg_changed(lines, at, c("a", "bingbot", "adidxbot", "Foo"))
    })
    expect_setequal(unlist(changed), case[[3L]])
  }
  lines <- vg_split("User-agent: a | User-agent: b | User-agent: A | Allow: /x")
  expect_identical(said(vg_text(lines, code)), c(apart = FALSE, idle = TRUE))
})

test_that("a repeated group names the engines that merge it", {
  code <- "user_agent_repeated_group"
  merge <- function(engines, name = "a") {
    paste0("already does. ", engines, " these groups, so there ", name,
           " follows the rules of both groups together. ", vg_apart)
  }
  for (case in list(
    # Yandex ends the run of `a` at the blank line.
    list("User-agent: a |  | User-agent: b | Disallow: /x",
         "User-agent: a | Disallow: /y", merge("Google and Bing merge")),
    # Bing ends it at two unknown words with no colon, not at one; Yandex
    # skips both lines.
    list("User-agent: a | noise here | User-agent: b | Disallow: /x",
         "User-agent: a | Disallow: /y", merge("Google and Yandex merge")),
    list("User-agent: a | noise | User-agent: b | Disallow: /x",
         "User-agent: a | Disallow: /y",
         paste("already does. Google, Bing and Yandex merge every group that",
               "names the same crawler, so a follows the rules of both groups",
               "together.")),
    # Neither reads the second line naming `a`.
    list("User-agent: a | Disallow: /x", "UserAgent: a | Disallow: /y",
         merge("Google merges")),
    # Yandex takes the group with the longer value alone.
    list("User-agent: YandexBot/3.0 | Disallow: /x",
         "User-agent: YandexBot | Disallow: /y",
         merge("Google merges", "YandexBot"))
  )) {
    lines <- c(vg_split(case[[1L]]), vg_split(case[[2L]]))
    expect_match(vg_text(lines, code), case[[3L]], fixed = TRUE,
                 info = case[[1L]])
  }
  # Neither Bingbot nor Yandex gives bingbot line 6.
  lines <- vg_split(paste(
    "User-agent: bingbot | Disallow: /x | User-agent: bingbot | Sitemap: s |",
    "User-agent: b | Disallow: /y | Disalow: /z"
  ))
  for (reader in c("bing", "yandex")) {
    expect_identical(vg_decide(lines, reader, "bingbot", c("/x", "/y")),
                     c("disallow", "allow"), info = reader)
  }
  expect_match(vg_text(lines, code), paste(
    "already does. Google merges these groups, so on Google bingbot follows",
    "the rules of both groups together. On Bing, Bingbot does not follow every",
    "one of these groups.", vg_apart
  ), fixed = TRUE)
  expect_match(
    vg_text(vg_split(paste("User-agent: a | Disallow: /x | User-agent: a |",
                           "Disallow: /y")), code),
    paste("already does. Google, Bing and Yandex merge every group that names",
          "the same crawler, so a follows the rules of both groups together.",
          "If the groups came from separate blocks, put their rules in one",
          "group."), fixed = TRUE
  )
})

test_that("a full block beside an empty Disallow names who blocks", {
  code <- "empty_disallow_with_full_block"
  # Neither Bing nor Yandex reads the line that names `a`.
  lines <- vg_split("UserAgent: a | Disallow: | Disallow: /")
  expect_identical(vg_decide(lines, "google", "a")[[2L]], "disallow")
  expect_identical(vg_decide(lines, "bing", "a")[[2L]], "allow")
  expect_identical(vg_text(lines, code), paste(
    "On Google, `Disallow: /` (line 3) covers every path for a, and the empty",
    "`Disallow:` on line 2 is in the same group. Google ignores an empty",
    "`Disallow:` and blocks every path.", vg_apart
  ))
  # Neither reads the empty line as a rule, so both block.
  blocks <- vg_split("User-agent: a | Disalow: | Disallow: /")
  expect_identical(vg_decide(blocks, "yandex", "a")[[2L]], "disallow")
  # Every reader has one group here, so the row does not say otherwise.
  expect_identical(vg_text(blocks, code), paste(
    "`Disallow: /` (line 3) covers every path for a, and the empty",
    "`Disallow:` on line 2 is in the same group. Google and Bing ignore an",
    "empty `Disallow:` and block every path."
  ))
  # Bing does not read line 2 as a rule.
  for (root in c("DisallowFoo: /", "Disallow /")) {
    lines <- c("User-agent: a", root, "Disallow:")
    expect_identical(vg_decide(lines, "bing", "a")[[2L]], "allow", info = root)
    expect_match(vg_text(lines, code), paste(
      "Google ignores an empty `Disallow:` and blocks every path; Yandex reads",
      "it as allowing every path and blocks nothing.$"
    ), info = root)
  }
  expect_match(vg_text(vg_split("User-agent: a | Disallow: | Disallow: /"),
                       code), paste(
    "Google and Bing ignore an empty `Disallow:` and block every path; Yandex",
    "reads it as allowing every path and blocks nothing. If a is meant to be",
    "let in, change line 3 to an empty `Disallow:`; if it is meant to be kept",
    "out, change line 2 to `Disallow: /`."
  ), fixed = TRUE)
})

test_that("an Allow of some paths leaves the row on a full block (#235)", {
  code <- "empty_disallow_with_full_block"
  answers <- function(lines, token = "a") {
    vapply(c("google", "bing", "yandex"), function(reader) {
      vg_decide(lines, reader, token, "/other")[[1L]]
    }, "", USE.NAMES = FALSE)
  }
  split <- c("disallow", "disallow", "allow")
  lines <- vg_split("User-agent: a | Disallow: | Allow: /open | Disallow: /")
  expect_identical(answers(lines), split)
  expect_identical(vg_text(lines, code), paste(
    "`Disallow: /` (line 4) covers every path for a, and the empty",
    "`Disallow:` on line 2 is in the same group. Google and Bing ignore an",
    "empty `Disallow:` and block every path that no `Allow` opens; Yandex",
    "reads it as allowing every path and blocks nothing. If a is meant to be",
    "let in, change line 4 to an empty `Disallow:`; if it is meant to be kept",
    "out of all other paths, change line 2 to `Disallow: /`."
  ))
  # In two groups that each reader merges.
  merged <- c("User-agent: *", "Disallow:", "", "User-agent: *",
              "Allow: /open/", "Disallow: /")
  expect_identical(answers(merged), split)
  expect_match(vg_text(merged, code), paste(
    "on line 2 reaches the same crawlers through the group merge. Google and",
    "Bing ignore an empty `Disallow:` and block every path that no `Allow`",
    "opens; Yandex"
  ), fixed = TRUE)
  # Bing's own crawlers read this Allow and its other crawlers do not, and
  # `/other` stays closed for all of them.
  for (agent in c("bingbot", "*")) {
    lines <- c(paste("User-agent:", agent), "Disallow:", "Allow /open",
               "Disallow: /")
    expect_identical(answers(lines, "bingbot"), split, info = agent)
    expect_match(vg_text(lines, code),
                 "block every path that no `Allow` opens; Yandex",
                 fixed = TRUE, info = agent)
  }
  # Crawlers with and without an Allow, whatever the number of rules.
  both <- vg_split(paste("User-agent: a | Disallow: | Allow: /open |",
                         "Disallow: / | User-agent: b | Disallow: |",
                         "Disallow: /"))
  expect_no_warning(text <- vg_text(both, code))
  expect_length(text, 2L)
  expect_match(text[[1L]], paste(
    "Google and Bing ignore an empty `Disallow:` and block every path that no",
    "`Allow` opens;"
  ), fixed = TRUE)
  expect_match(text[[2L]], "and block every path; Yandex", fixed = TRUE)
  for (token in c("a", "b")) {
    expect_identical(answers(both, token), split, info = token)
  }
  shared <- vg_split(paste("User-agent: a | User-agent: b | Disallow: |",
                           "Disallow: / | Allow: /open"))
  expect_no_warning(text <- vg_text(shared, code))
  expect_match(text, "for a and b, and the empty", fixed = TRUE)
  expect_match(text, "Google and Bing ignore", fixed = TRUE)
  # Letting a crawler in takes every Disallow of every path.
  two <- vg_split(paste("User-agent: a | Disallow: | Allow: /open |",
                        "Disallow: / | Disallow: /*$"))
  expect_match(vg_text(two, code),
               "let in, change lines 4-5 to an empty `Disallow:`;",
               fixed = TRUE)
  expect_identical(answers(replace(two, 4L, "Disallow:")), split)
  expect_identical(answers(replace(two, 4:5, "Disallow:")), rep("allow", 3L))
  # No advice where a reader has other groups: Yandex cuts `b` off at line 6.
  apart <- vg_split(paste("User-agent: a | Disallow: | Disallow: / |",
                          "User-agent: b | Foobar baz | # x | User-agent: a |",
                          "Disallow: | Disallow: /"))
  expect_match(vg_text(apart, code)[[1L]], paste("blocks nothing.", vg_apart),
               fixed = TRUE)
  # An Allow of every path opens the site for every reader.
  for (value in c("/", "/*", "*")) {
    lines <- c("User-agent: a", "Disallow:", paste("Allow:", value),
               "Disallow: /")
    expect_identical(answers(lines), rep("allow", 3L), info = value)
    expect_length(vg_text(lines, code), 0L)
  }
})

test_that("a joined row gives an engine only rules that it reads (#239)", {
  code <- "user_agent_joined_across_directive"
  unread <- paste(
    "Not every crawler reads all of these rules as Google does, so check what",
    "each does before you change this line."
  )
  gives <- "Bing and Yandex both give these rules to"
  own <- function(lines, reader) vg_decide(lines, reader, "c", "/own")[[1L]]
  for (agent in c("c", "*")) {
    for (rule in c("Disallow /own", "Disalow /own", "Disalow: /own")) {
      lines <- c(paste("User-agent:", agent), "Foo: bar", "Useragent: z", rule,
                 "User-agent: b", "Disallow: /x")
      info <- paste(agent, rule)
      expect_identical(own(lines, "google"), "disallow", info = info)
      expect_identical(own(lines, "bing"), "allow", info = info)
      expect_identical(own(lines, "yandex"), "allow", info = info)
      expect_match(vg_text(lines, code), unread, fixed = TRUE, info = info)
      expect_no_match(vg_text(lines, code), "give", fixed = TRUE, info = info)
    }
    lines[[4L]] <- "Disallow: /own"
    expect_identical(own(lines, "yandex"), "disallow", info = agent)
    expect_match(vg_text(lines, code), gives, fixed = TRUE, info = agent)
    # One rule of two is not read.
    lines <- append(lines, "Disalow: /p", 4L)
    expect_match(vg_text(lines, code), unread, fixed = TRUE, info = agent)
  }
  # Across a blank line, neither Bing nor Yandex is said to give the rules.
  blank <- "user_agent_joined_across_blank"
  lines <- c("User-agent: c", "", "User-agent: z", "Disalow /own")
  expect_identical(own(lines, "bing"), "allow")
  expect_match(vg_text(lines, blank), paste(
    "Google reads one group, so the rules on line 4 apply to both. Yandex ends",
    "a group at every blank or comment line, as at line 2, and gives c no",
    "rules.", unread
  ), fixed = TRUE)
  expect_no_match(vg_text(lines, blank), "remove the blank", fixed = TRUE)
  lines[[2L]] <- "\f"
  expect_match(vg_text(lines, blank), paste(
    "Google reads one group, so the rules on line 4 apply to both.", unread
  ), fixed = TRUE)
  # An engine that gives no rules at all is still named.
  lines <- vg_split(paste("User-agent: a | Crawl-delay: 5 | User-agent: z |",
                          "Disalow: /own"))
  expect_match(vg_text(lines, code), paste(
    "Bing and Yandex end the group at line 2, so neither gives these rules to",
    "a."
  ), fixed = TRUE)
})

test_that("a joined row says nothing of an engine whose groups it misreads", {
  sitemap <- "Sitemap: https://example.com/s.xml"
  # The policy token and `*` are joined, and then cut off from the rules.
  code <- "ai_training_token_stacked"
  lines <- c("User-agent: *", "User-agent: __usage_ai-training")
  joins <- "Bing's and Yandex's parsers join them too."
  later <- paste("For Bing and Yandex, a later User-agent line starts another",
                 "group, which takes rules from this one.")
  text <- vg_text(c(lines, sitemap, "User-agent: b", "Disallow: /x"), code)
  expect_match(text, paste(joins, later, "Give the policy"), fixed = TRUE)
  expect_match(vg_text(c(lines, "User-agent: b", "Disallow: /x"), code),
               paste(joins, "Give the policy"), fixed = TRUE)
  code <- "user_agent_joined_across_blank"
  lines <- c("User-agent: a", "", "User-agent: b", "Disallow: /x")
  kept <- paste("Google and Bing read one group, so the rules on line 4 apply",
                "to both. Yandex ends a group at every blank or comment line,",
                "as at line 2, and gives a no rules. If both are meant")
  expect_match(vg_text(lines, code), kept, fixed = TRUE)
  # Named again after the blank, `a` does get the rules on Yandex.
  again <- append(lines, "User-agent: a", 3L)
  expect_identical(vg_decide(again, "yandex", "a")[[3L]], "disallow")
  expect_match(vg_text(again, code)[[1L]], paste(
    "Google and Bing read one group, so the rules on line 5 apply to both.",
    vg_apart
  ), fixed = TRUE)
  # The same across a directive, where the last line naming `a` counts.
  code <- "user_agent_joined_across_directive"
  lines <- c("User-agent: a", sitemap, "User-agent: b", "Disallow: /x")
  expect_match(vg_text(lines, code), paste(
    "Bing and Yandex end the group at line 2, so neither gives these rules to",
    "a. If `a` was not meant to get these rules, end its group before"
  ), fixed = TRUE)
  again <- append(lines, "User-agent: a", 3L)
  expect_identical(vg_decide(again, "bing", "a")[[3L]], "disallow")
  expect_match(vg_text(again, code)[[1L]],
               paste("as well as to b.", vg_apart), fixed = TRUE)
})

test_that("a tied line that alone ends a run elsewhere has no tied row", {
  # Bing and Yandex read neither line 2 nor line 3 as a rule for `a`, but
  # line 3 ends their run.
  lines <- vg_split(paste("User-agent: a | Allow /x | Disalow: /x |",
                          "User-agent: b | Disallow: /y"))
  expect_length(vg_text(lines, "disallow_tied_by_allow"), 0L)
  expect_identical(vg_changed(lines, 3L, "a"), c("bing a", "yandex a"))
})

test_that("a repeat through a cut is not said Google's where it is not", {
  # Bing and the RFC 9309 reader give `a` lines 4 and 8: line 6 ends no run.
  lines <- vg_split(paste(
    "User-agent: Foo web | Disallow: /x | User-agent: a | Disallow: /x |",
    "User-agent: a | Disallow /z | User-agent: Foo bar | Disallow: /x"
  ))
  expect_identical(vg_decide(lines[-4L], "bing", "a")[[3L]], "disallow")
  expect_length(vg_text(lines, "duplicate_rule"), 0L)
  # Line 6 parts the two groups for everyone when it has its colon.
  lines[[6L]] <- "Disallow: /z"
  expect_match(vg_text(lines, "duplicate_rule"),
               "repeats line 2 only for Google's matcher", fixed = TRUE)
})

test_that("a repeat follows the names YandexAdditionalBot ranks alike", {
  # robotstxtyandex 0.5.0, docs/RELEASE_0_5_0.md: the first two names of each
  # pair have one rank, and `YandexAdditionalBot/1.0` one of its own.
  repeats <- function(first, second) {
    lines <- c(paste("User-agent:", first), "Disallow: /x",
               paste("User-agent:", second), "Disallow: /x")
    list(text = vg_text(lines, "duplicate_rule"),
         yandex = vg_decide(lines[-2L], "yandex", "YandexAdditionalBot",
                            "/x"))
  }
  for (names in list(c("YandexAdditionalBot", "YandexAdditionalBot/1"),
                     c("YandexAdditionalBot", "YandexAdditionalBot/1."),
                     c("YandexAdditional", "YandexAdditional/1.0"),
                     c("YandexAdditional", "YandexAdditional/"))) {
    row <- repeats(names[[1L]], names[[2L]])
    expect_match(row$text, "Rule has no effect: line 2", fixed = TRUE,
                 info = names[[2L]])
    expect_identical(row$yandex, "disallow", info = names[[2L]])
    # A crawler going by the bare name reads only the second line on Bing.
    expect_length(repeats(names[[2L]], names[[1L]])$text, 0L)
  }
  row <- repeats("YandexAdditionalBot/1", "YandexAdditionalBot/1.0")
  expect_match(row$text, paste(
    "The package's Yandex matcher does not read this group with the others, so",
    "there it is not a repeat"
  ), fixed = TRUE)
})

test_that("a lower-case twin is no earlier rule in another reader's groups", {
  # Bing gives YandexBot lines 2 and 9, not 6. Line 2 has a row of its own, and
  # without it line 9 is needed.
  lines <- vg_split(paste(
    "User-agent: YandexBot | Disallow: /%c3%a9 | Disalow: /%C3%A9 |",
    "User-agent: b | UserAgent: YandexBot | Disallow: /%C3%A9 |",
    "User-agent: YandexBot | Allow: /p | Disallow: /%C3%A9 |",
    "User-agent: YandexBot/3.0 | Allow: /q"
  ))
  expect_length(vg_text(lines, "rule_lowercase_escape_twin"), 1L)
  expect_length(vg_text(lines, "duplicate_rule"), 0L)
  bing <- function(lines) vg_decide(lines, "bing", "YandexBot", "/%C3%A9")
  expect_identical(bing(lines[-2L]), "disallow")
  expect_identical(bing(lines[-c(2L, 9L)]), "allow")
})

test_that("a line that ends a run for Bingbot alone has no duplicate row", {
  # Bingbot reads line 3 as User-agent, so only line 5 ends its run there.
  lines <- vg_split(paste(
    "User-agent: bingbot | Disallow: /x | Useragent: bingbot | disallow /z |",
    "Disalow: /x | User-agent: b | Disallow: /y"
  ))
  expect_length(vg_text(lines, "duplicate_rule"), 0L)
  expect_identical(vg_changed(lines, 5L, c("bingbot", "adidxbot")),
                   "bing bingbot")
})

test_that("a User-agent line with no name starts a run on Yandex", {
  # Line 2, not read by Yandex, keeps line 3 out of the run of `a`.
  lines <- vg_split("User-agent: a | UserAgent: a | User-agent: | Disallow: /x")
  text <- vg_text(lines, "user_agent_duplicate_in_group")
  expect_length(text, 1L)
  expect_match(text, "Not every crawler groups the lines of this file",
               fixed = TRUE)
  expect_true("yandex a" %in% vg_changed(lines, 2L, "a"))
})

# Who "every crawler that follows `User-agent: *`" is (#247) ------------------

test_that("the rows on `*` groups speak of the crawlers that follow them", {
  # Each file has a `*` group that closes /x, and a row that speaks of it.
  files <- c(
    empty_disallow_with_full_block =
      "User-agent: * | Disallow: | Disallow: /",
    user_agent_repeated_group =
      "User-agent: * | Disallow: /y | User-agent: * | Disallow: /x",
    user_agent_joined_across_directive =
      "User-agent: * | Crawl-delay 5 | User-agent: Foo | Disallow: /x",
    ai_training_token_stacked =
      "User-agent: * | User-agent: __usage_ai-training | Disallow: /x",
    directive_in_value =
      "User-agent: * Disallow: /y | User-agent: Foo | Disallow: /x",
    user_agent_cut = "User-agent: * (all) | Disallow: /x"
  )
  who <- "every crawler that follows `User-agent: *`"
  never <- c(AdIdxBot = "bing", YandexAdditionalBot = "yandex",
             "AdsBot-Google" = "google", "AdsBot-Google-Mobile" = "google",
             "Mediapartners-Google" = "google")
  for (code in names(files)) {
    lines <- vg_split(files[[code]])
    expect_match(vg_text(lines, code), who, fixed = TRUE, all = FALSE,
                 label = code)
    # The group doesn't reach a crawler that never follows `*`, so a sentence
    # about those that follow it says nothing of this one.
    closed <- function(reader, token) {
      vg_decide(lines, reader, token, "/x") == "disallow"
    }
    expect_true(closed("google", "Googlebot"), label = code)
    for (token in names(never)) {
      expect_false(closed(never[[token]], token), label = paste(code, token))
    }
    chatgpt <- robots_evaluate_text_v1(vg_body(lines, lead = raw()),
                                       "https://example.com/x",
                                       reader = "chatgpt")
    expect_identical(chatgpt$results$url_decision, "allow", label = code)
  }
})

test_that("an escape twin is one to Bing only where its crawlers read both", {
  row <- function(...) {
    vg_text(c("User-agent: *", "Disallow: /", ...),
            "rule_lowercase_escape_twin")
  }
  by <- function(...) {
    robots_evaluate_text_v1(
      paste(c("User-agent: *", "Disallow: /", ...), collapse = "\n"),
      "https://example.test/%2B", "bingbot", reader = "bing",
      url_normalization = "none"
    )$results$matched_line
  }
  same <- "so there this line is the same rule as line 4"
  apart <- paste(
    "To Google, this line is the same rule as line 4, but not to all of Bing's",
    "crawlers."
  )
  expect_match(row("Allow: /%2b", "Allow: /%2B"), same, fixed = TRUE)
  # Google reads `AllowOther` as an Allow, and Bing's matcher does not.
  for (first in c("AllowAITraining: /%2b", "Allow /a:/%2b", "Allow: /%2b")) {
    expect_identical(by(first, "AllowOther: /%2B"), 3L)
    expect_identical(by("AllowOther: /%2B"), 2L)
    expect_match(row(first, "AllowOther: /%2B"), apart, fixed = TRUE)
  }
  # AdIdxBot does not read line 3.
  expect_match(row("AllowAITraining: /%2b", "Allow: /%2B"), apart,
               fixed = TRUE)
})

test_that("a raw and an escaped rule are no escape twins to Bing (#286)", {
  text <- function(...) {
    vg_text(c("User-agent: *", "Disallow: /", ...),
            "rule_lowercase_escape_twin")
  }
  by <- function(path, reader, ...) {
    found <- robots_evaluate_text_v1(
      paste(c("User-agent: *", "Disallow: /", ...), collapse = "\n"),
      paste0("https://example.test", path),
      if (reader == "bing") "bingbot" else "x", reader = reader,
      url_normalization = "none"
    )$results
    paste(found$url_decision, found$matched_line)
  }
  apart <- "To Google, this line is the same rule as line 4, but not to all"
  raw <- "Allow: /\u044f%2b"
  escaped <- "Allow: /%D1%8F%2B"
  urls <- c("/\u044f%2B", "/%D1%8F%2B")
  # Each line opens a URL of its own on Bing, and line 2 blocks the raw one
  # without line 3. To Google both lines match the escaped URL alone.
  expect_identical(by(urls, "bing", raw, escaped), c("allow 3", "allow 4"))
  expect_identical(by(urls, "bing", escaped), c("disallow 2", "allow 3"))
  expect_identical(by(urls[[2L]], "google", raw), "allow 3")
  row <- text(raw, escaped)
  expect_match(row, apart, fixed = TRUE)
  expect_no_match(row, "so there this line is the same rule", fixed = TRUE)
  # The other way round, and with the raw character on both lines.
  expect_match(text("Allow: /%d1%8f%2B", "Allow: /%D1%8F%2B"),
               "so there this line is the same rule as line 4", fixed = TRUE)
  expect_match(text("Allow: /%D1%8F%2b", "Allow: /\u044f%2B"), apart,
               fixed = TRUE)
  expect_identical(
    by(urls, "bing", "Allow: /%D1%8F%2b", "Allow: /\u044f%2B"),
    c("allow 4", "allow 3")
  )
  expect_match(text(raw, "Allow: /\u044f%2B"),
               "so there this line is the same rule as line 4", fixed = TRUE)
  expect_identical(by(urls[[1L]], "bing", raw), "allow 3")
  # Bing reads neither line as a rule.
  expect_identical(by("/%2B", "bing", "AllowX: /%2b", "AllowX: /%2B"),
                   "disallow 2")
  expect_match(text("AllowX: /%2b", "AllowX: /%2B"), apart, fixed = TRUE)
})

test_that("a repeated group names Yandex only if it keeps the rules (#291)", {
  row <- function(lines) vg_text(lines, "user_agent_repeated_group")
  follows <- function(lines, reader, token) {
    paste(vg_decide(lines, reader, token, c("/x", "/a")), collapse = " ")
  }
  all_merge <- "Google, Bing and Yandex merge every group"
  two_merge <- "Google and Bing merge these groups, so there"
  for (name in c("*", "Foo")) {
    lines <- function(between) {
      c(paste("User-agent:", name), between, "Disallow: /x", "",
        paste("User-agent:", name), "Disallow: /a")
    }
    # Yandex ends the group at the line without a name after any line with a
    # colon, and after a blank line or a comment.
    for (field in c("Content-signal: search=yes", "Crawl-delay: 5",
                    "Sitemap: https://example.com/s.xml", "Other: b", "",
                    "# c")) {
      file <- lines(c(field, "User-agent:"))
      expect_match(row(file), two_merge, fixed = TRUE, info = field)
      expect_identical(follows(file, "yandex", "Foo"), "allow disallow",
                       info = field)
      for (reader in c("google", "bing")) {
        expect_identical(follows(file, reader, "Foo"), "disallow disallow",
                         info = field)
      }
    }
    for (between in list("Content-signal: search=yes", "User-agent:",
                         c("Other", "User-agent:"))) {
      file <- lines(between)
      expect_match(row(file), all_merge, fixed = TRUE, info = between[[1L]])
      for (reader in c("google", "bing", "yandex")) {
        expect_identical(follows(file, reader, "Foo"), "disallow disallow",
                         info = between[[1L]])
      }
    }
  }
  # The same in text marked as Cloudflare's.
  file <- c("# BEGIN Cloudflare Managed content", "User-agent: *",
            "Content-signal: search=yes,ai-train=no", "User-agent:",
            "Allow: /", "Disallow: /x",
            "# END Cloudflare Managed Content", "", "User-agent: *",
            "Disallow: /a")
  expect_identical(follows(file, "yandex", "Foo"), "allow disallow")
  expect_identical(follows(file, "google", "Foo"), "disallow disallow")
  expect_no_match(row(file), "Yandex merge|Yandex follow")
})
