# ROBO-xepnhfgs: Google's parser starts a new group only after an Allow or
# Disallow line (src/robots.cc, RobotsMatcher::HandleUserAgent and
# seen_separator_), so a User-agent line after a Sitemap, Crawl-delay or
# blank line joins the open group, and that group's rules reach the earlier
# agents too. Bing ends the run at any directive it does not read as
# malformed (ROBO-ndiuemji) and Yandex at a blank,
# comment or directive line (design/engine-disagreements.md class 1;
# Yandex tester Y5, ROBO-bpywsjwv, and the ydx-sgb captures;
# ROBO-qezwufjc). The shapes come from four of
# news-ai-access's stored files (NEWS-caacyart), study files A to D, with
# their hosts and distinctive paths replaced (ROBO-hgbqedwt).

uaj_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

uaj_rows <- function(body, code) {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == code, , drop = FALSE]
}

uaj_file_a <- uaj_lines(
  "",
  "User-agent: *", "Disallow: /click/", "Disallow: /ad/",
  "Disallow: /partner_feed/", "",
  "User-agent: *", "Sitemap: https://example.com/xml/sitemap_index.xml", "",
  "User-agent: bingbot", "Disallow: /news/", "Allow: /news/article/"
)

uaj_file_b <- uaj_lines(
  "User-agent: *", "Crawl-delay: 10", "", "User-agent: AhrefsBot", "Disallow: /"
)

test_that("study file A: a Sitemap between the lines warns on bingbot", {
  x <- robots_validate_text(uaj_file_a)
  d <- x$diagnostics
  r <- d[d$code == "user_agent_joined_across_directive", , drop = FALSE]
  expect_identical(r$line, 10L)
  expect_identical(r$severity, "warning")
  expect_identical(r$directive, "user-agent")
  expect_identical(r$raw_text, "User-agent: bingbot")
  expect_identical(r$message, paste0(
    "`User-agent: bingbot` (line 10) joins the group that `User-agent: *` ",
    "opened on line 7. For Google, a `User-agent` line starts a new group ",
    "only after an `Allow` or `Disallow` line, and lines 7-10 have none; the ",
    "`Sitemap` on line 8 does not end a group. So the rules on lines 11-12 ",
    "apply to every crawler without a group of its own as well as to ",
    "bingbot. Bing and Yandex end the group at line 8, so neither gives ",
    "these rules to every crawler without a group of its own. ",
    "If `*` was not meant to get these rules, delete line 7 if it is there ",
    "only to hold the `Sitemap`; if it was meant to, move line 8 out from ",
    "between the `User-agent` lines, so Bing reads one group too."
  ))
  # No empty `Disallow:`: line 2 names `*` too (ROBO-ndiuemji).
  # One report per line: no blank-line info on bingbot as well.
  expect_false("user_agent_joined_across_blank" %in% d$code)
  # The inheritance report anchors on the joined group's first User-agent
  # line, the `*` on line 7 (ROBO-gfjotdrr); the lost `*` Disallows make it
  # the warning (ROBO-pbwijkdq).
  expect_identical(d$line[d$code == "wildcard_disallows_not_inherited"], 7L)
})

test_that("study file B: Crawl-delay before a full block names both engines", {
  r <- uaj_rows(uaj_file_b, "user_agent_joined_across_directive")
  expect_identical(r$line, 4L)
  expect_identical(r$message, paste0(
    "`User-agent: AhrefsBot` (line 4) joins the group that `User-agent: *` ",
    "opened on line 1. For Google, a `User-agent` line starts a new group ",
    "only after an `Allow` or `Disallow` line, and lines 1-4 have none; the ",
    "`Crawl-delay` on line 2 does not end a group. So the rules on line 5 ",
    "apply to every crawler without a group of its own as well as to ",
    "AhrefsBot, including a full block (`Disallow: /`, line 5). Bing and ",
    "Yandex end the group at line 2, so neither gives these rules to every ",
    "crawler without a group of its own. If `*` was not meant to get these ",
    "rules, end its group before line 4 with an empty `Disallow:` line, ",
    "which blocks nothing."
  ))
})

test_that("the joined reading is the matcher's", {
  # The warning's premise, on the vendored Google parser: `*` gets AhrefsBot's
  # full block.
  r <- allowed_by_robots_text(uaj_file_b, "https://example.com/a",
                              user_agent = "SomeBot")
  expect_false(r$results$allowed)
  expect_identical(r$results$matched_line, 5L)
})

test_that("a Sitemap with no blank line names both engines", {
  # ROBO-qezwufjc: Yandex ends the run at a Sitemap line too
  # (robotstxtyandex ydx-sgb-sitemap, 2026-07-23).
  r <- uaj_rows(uaj_lines(
    "User-agent: *", "Sitemap: https://example.com/s.xml",
    "User-agent: bingbot", "Disallow: /news/"
  ), "user_agent_joined_across_directive")
  expect_identical(r$line, 3L)
  expect_match(r$message, paste0(
    "Bing and Yandex end the group at line 2, so neither gives these rules ",
    "to every crawler without a group of its own."
  ), fixed = TRUE)
})

# ROBO-qezwufjc: the main Y5 shape, a blank or comment line before the
# directive. Yandex ends the run at the blank or comment line (Y5,
# robotstxtyandex ydx-y5-stack-ended-by-non-agent-line, 2026-11-24 and
# 2026-11-30), Bing at the directive after it.
test_that("a blank or comment line before the directive names both ends", {
  for (first in c("", "# c")) {
    r <- uaj_rows(uaj_lines(
      "User-agent: *", first, "Sitemap: https://example.com/s.xml",
      "User-agent: bingbot", "Disallow: /news/"
    ), "user_agent_joined_across_directive")
    expect_identical(r$line, 4L, info = first)
    expect_identical(r$message, paste0(
      "`User-agent: bingbot` (line 4) joins the group that `User-agent: *` ",
      "opened on line 1. For Google, a `User-agent` line starts a new group ",
      "only after an `Allow` or `Disallow` line, and lines 1-4 have none; the ",
      "`Sitemap` on line 3 does not end a group. So the rules on line 5 apply ",
      "to every crawler without a group of its own as well as to bingbot. ",
      "Bing ends the group at line 3, and Yandex at line 2, so neither gives ",
      "these rules to every crawler without a group of its own. If `*` was ",
      "not meant to get these rules, end its group before line 4 with an ",
      "empty `Disallow:` line, which blocks nothing, or delete line 1 if it ",
      "is there only to hold the `Sitemap`; if it was meant to, move line 3 ",
      "out from between the `User-agent` lines, so Bing reads one group too."
    ), info = first)
  }
})

# ROBO-qezwufjc: the Yandex stacked-group-boundary captures (robotstxtyandex
# ydx-sgb-host, -clean-param-valid, -unknown-field, 2026-07-23) show Yandex
# ending the run at each of these lines, as Bing does; the bodies are
# theirs. The message named Bing only before.
test_that("Host, Clean-param and an unknown field name both engines", {
  for (between in c("Host: example.com", "Clean-param: id",
                    "Foobar: baz")) {
    r <- uaj_rows(uaj_lines(
      "User-agent: Yandex", between, "User-agent: HelperBot",
      "Disallow: /ck-page"
    ), "user_agent_joined_across_directive")
    expect_identical(r$line, 3L, info = between)
    expect_match(r$message, paste0(
      "Bing and Yandex end the group at line 2, so neither gives these rules ",
      "to Yandex."
    ), fixed = TRUE, info = between)
  }
  # The captured unknown field has an ASCII key; `Café: x` extrapolates the
  # capture to a non-ASCII key, which Yandex knows no more than `Foobar`.
  # Bing reads a name outside ASCII as malformed, a line its tester was not
  # probed on (design/robotstxtbing-v2-spec.md section 9.3, rule 2a), so its
  # reading is untested (ROBO-ndiuemji).
  r <- uaj_rows(uaj_lines(
    "User-agent: Yandex", "Café: x", "User-agent: HelperBot",
    "Disallow: /ck-page"
  ), "user_agent_joined_across_directive")
  expect_match(r$message, paste0(
    "Bing's reading of line 2 is untested; Yandex ends the group at line 2, ",
    "so it does not give these rules to Yandex."
  ), fixed = TRUE)
  # A line of no captured kind before the directive: Bing ends the group at
  # it (a colon-less line led by no field name, rule 2a, robotstxtbing
  # 0.2.0), and Yandex by the directive, the line untested there
  # (ROBO-gkwhuxhz).
  r <- uaj_rows(uaj_lines(
    "User-agent: Yandex", "Foobar", "Host: example.com",
    "User-agent: HelperBot", "Disallow: /ck-page"
  ), "user_agent_joined_across_directive")
  expect_match(r$message, paste0(
    "Bing ends the group at line 2, and Yandex by line 3 (its reading of ",
    "line 2 is untested), so neither gives these rules to Yandex."
  ), fixed = TRUE)
})

# ROBO-qezwufjc: Google reads a line with no colon as a directive; Yandex
# reports it as a syntax error (ydx-parser-missing-colon, 2026-07-17), and
# no capture shows whether that ends a stacked run, so the message names no
# Yandex end at it. Bing reads it as malformed, which its tester was not
# probed on in that place (design/robotstxtbing-v2-spec.md section 9.3, rule
# 2a), so the message names no Bing end at it either (ROBO-ndiuemji).
test_that("a colon-less directive ends the group on Bing, untested on Yandex", {
  # `Foo` names no Bing field, so rule 2a ends the run there (robotstxtbing
  # 0.2.0); Yandex's tester was not seen on such a line.
  r <- uaj_rows(uaj_lines(
    "User-agent: A", "Foo bar", "User-agent: B", "Disallow: /x"
  ), "user_agent_joined_across_directive")
  expect_identical(r$line, 3L)
  expect_match(r$message, paste0(
    "So the rules on line 4 apply to A as well as to B. Yandex's reading of ",
    "line 2 is untested; Bing ends the group at line 2, so it does not give ",
    "these rules to A. If"
  ), fixed = TRUE)
  expect_no_match(r$message, "Bing and Yandex", fixed = TRUE)
  # A captured line after it: Yandex ends the group by that line.
  r <- uaj_rows(uaj_lines(
    "User-agent: A", "Foo bar", "Sitemap: https://example.com/s.xml",
    "User-agent: B", "Disallow: /x"
  ), "user_agent_joined_across_directive")
  expect_match(r$message, paste0(
    "Bing ends the group at line 2, and Yandex by line 3 (its reading of ",
    "line 2 is untested), so neither gives these rules to A."
  ), fixed = TRUE)
  # A known field name with no colon stays malformed to Bing, untested.
  r <- uaj_rows(uaj_lines(
    "User-agent: A", "Crawl-delay 5", "User-agent: B", "Disallow: /x"
  ), "user_agent_joined_across_directive")
  expect_match(r$message, paste0(
    "Bing's and Yandex's readings of line 2 are untested, so either may ",
    "give these rules to A."
  ), fixed = TRUE)
})

test_that("study file C: the policy token keeps its own warning", {
  # One line gets one report: ai_training_token_stacked (ROBO-kzyfejcv)
  # already covers a token line stacked across a directive.
  d <- robots_validate_text(uaj_lines(
    "User-agent: Googlebot", "Allow: /", "",
    "User-agent: facebookexternalhit", "Allow: /", "",
    "User-agent: *",
    "Content-Signal: ai-train=no, search=yes, ai-input=yes",
    "Sitemap: https://www.example.com/sitemap", "", "", "",
    "User-agent: __usage_ai-training", "Disallow: /"
  ))$diagnostics
  expect_identical(d$line[d$code == "ai_training_token_stacked"], 13L)
  expect_false(any(startsWith(d$code, "user_agent_joined")))
  # Nor is a crawler line joined after a token line reported: the token's
  # warning already names the stack.
  d <- robots_validate_text(uaj_lines(
    "User-agent: __usage_ai-training", "Crawl-delay: 5",
    "User-agent: GPTBot", "Disallow: /"
  ))$diagnostics
  expect_false(any(startsWith(d$code, "user_agent_joined")))
})

test_that("study file D: a repeat of the same agent is silent", {
  d <- robots_validate_text(uaj_lines(
    "User-agent: *", "Disallow: /wp-admin/", "",
    "# crawl rate", "User-agent: *", "Crawl-delay: 10", "",
    "User-agent: *", "Disallow: /?trap", "",
    "# crawl rate", "User-agent: *", "Crawl-delay: 10", "",
    "User-agent: OAI-SearchBot", "Disallow: /"
  ))$diagnostics
  r <- d[d$code == "user_agent_joined_across_directive", , drop = FALSE]
  # Line 8 joins `*` to `*`, which changes nothing; line 15 gives `*` the
  # full block.
  expect_identical(r$line, 15L)
  expect_match(r$message, "including a full block (`Disallow: /`, line 16)",
               fixed = TRUE)
})

# The agent_family_partial row a file naming Googlebot alone draws
# (ROBO-frmysrfv).
uaj_google_family <- paste0(
  "This file names `Googlebot` and not `Google-Extended`, the other ",
  "robots.txt token of Google. What the evidence records for each one left ",
  "out: `Google-Extended` (control): is a control token with no crawler of ",
  "its own (documented by Google); Gemini's user fetcher, ",
  "GoogleAgent-URLContext, obeys a `Google-Extended` group, else `*` ",
  "(inferred from cases observed 2026-11-20, 2026-12-08 and 2026-12-09)."
)

test_that("a blank-line stack draws the info, naming Yandex's split", {
  x <- robots_validate_text(uaj_lines(
    "User-agent: Googlebot", "", "User-agent: Bingbot", "Disallow: /private"
  ))
  d <- x$diagnostics
  # Naming Googlebot without Google-Extended adds agent_family_partial on
  # line 1 (ROBO-frmysrfv).
  expect_identical(d$code,
                   c("user_agent_joined_across_blank", "agent_family_partial"))
  expect_identical(d$severity, c("info", "info"))
  expect_identical(d$line, c(3L, 1L))
  expect_identical(x$documents$validation_status, "valid")
  expect_identical(d$message, c(paste0(
    "`User-agent: Bingbot` (line 3) shares a group with ",
    "`User-agent: Googlebot` (line 1): only blank or comment lines come ",
    "between them, and a `User-agent` line starts a new group only after an ",
    "`Allow` or `Disallow` line. Google and Bing read one group, so the rules ",
    "on line 4 apply to both. Yandex ends a group at every blank or comment ",
    "line, as at line 2, and gives Googlebot no rules. If both are meant to ",
    "share these rules, remove the blank or comment lines; if not, give ",
    "Googlebot its own rules before line 3."
  ), uaj_google_family))
})

test_that("a comment line alone draws the info too", {
  r <- uaj_rows(uaj_lines(
    "# Google", "User-agent: Googlebot", "# Bing", "User-agent: Bingbot",
    "Disallow: /"
  ), "user_agent_joined_across_blank")
  expect_identical(r$line, 4L)
  expect_match(r$message, "comment line, as at line 3,", fixed = TRUE)
  expect_match(r$message, "including a full block (`Disallow: /`, line 5)",
               fixed = TRUE)
})

test_that("consecutive User-agent lines stay silent", {
  d <- robots_validate_text(uaj_lines(
    "User-agent: Googlebot", "User-agent: Bingbot", "Disallow: /private"
  ))$diagnostics
  # Silent on the join; the one row is agent_family_partial for Googlebot
  # (ROBO-frmysrfv).
  expect_identical(nrow(d), 1L)
  expect_identical(d$code, "agent_family_partial")
  expect_identical(d$message, uaj_google_family)
})

test_that("a run with no rules is silent", {
  d <- robots_validate_text(uaj_lines(
    "User-agent: *", "Disallow: /x", "",
    "User-agent: a", "Crawl-delay: 5", "User-agent: b"
  ))$diagnostics
  expect_false(any(startsWith(d$code, "user_agent_joined")))
})

test_that("several earlier agents and directives are all named", {
  r <- uaj_rows(uaj_lines(
    "User-agent: a", "User-agent: *", "Crawl-delay: 5",
    "Sitemap: https://example.com/s.xml", "User-agent: c",
    "Disallow: /1", "Disallow: /2", "Disallow: /4", "Disallow: /5",
    "Disallow: /6", "Disallow: /7"
  ), "user_agent_joined_across_directive")
  expect_identical(r$line, 5L)
  expect_match(r$message, paste0(
    "`User-agent: c` (line 5) joins the group that `User-agent: a` opened ",
    "on line 1."
  ), fixed = TRUE)
  expect_match(r$message, paste0(
    "the `Crawl-delay` on line 3 and the `Sitemap` on line 4 do not end a ",
    "group. So the rules on lines 6-11 (6 rules) apply to a and every ",
    "crawler without a group of its own as well as to c."
  ), fixed = TRUE)
  expect_match(r$message, paste0(
    "If `a` and `*` were not meant to get these rules, end their group ",
    "before line 5"
  ), fixed = TRUE)
})

test_that("the joined agent is not named among the agents it joins", {
  r <- uaj_rows(uaj_lines(
    "User-agent: a", "User-agent: b", "Sitemap: https://example.com/s.xml",
    "User-agent: a", "Disallow: /"
  ), "user_agent_joined_across_directive")
  expect_identical(r$line, 4L)
  expect_match(r$message, paste0(
    "apply to b as well as to a, including a full block (`Disallow: /`, ",
    "line 5)."
  ), fixed = TRUE)
  # Two lines before the break: deleting one would not unjoin the other. No
  # empty `Disallow:` either: it would end a's line 1 too, beside the full
  # block line 4 gives a, which Yandex reads as lifted (ROBO-ndiuemji).
  expect_match(r$message, paste0(
    "If `b` was meant to get these rules, move line 3 out from between the ",
    "`User-agent` lines, so Bing reads one group too."
  ), fixed = TRUE)
  expect_no_match(r$message, "empty `Disallow:`", fixed = TRUE)
})

test_that("each break in a run is reported on its own line", {
  d <- robots_validate_text(uaj_lines(
    "User-agent: a", "Crawl-delay: 1", "User-agent: b", "",
    "User-agent: c", "Disallow: /"
  ))$diagnostics
  j <- d[startsWith(d$code, "user_agent_joined"), , drop = FALSE]
  expect_identical(j$line, c(3L, 5L))
  expect_identical(j$code, c("user_agent_joined_across_directive",
                             "user_agent_joined_across_blank"))
  # Bing ended `a`'s group at the Crawl-delay; the warning on line 3 names it.
  expect_match(j$message[[2L]],
               "shares a group with `User-agent: b` (line 3):", fixed = TRUE)
})

test_that("the info names only the agents since the last directive", {
  # Bing ends `a`'s group at the Sitemap, so only `b` shares `c`'s group on
  # Bing; the warning on line 3 already says `a` gains the rules on Google.
  d <- robots_validate_text(uaj_lines(
    "User-agent: a", "Sitemap: https://example.com/s.xml", "User-agent: b",
    "", "User-agent: c", "Disallow: /"
  ))$diagnostics
  j <- d[startsWith(d$code, "user_agent_joined"), , drop = FALSE]
  expect_identical(j$line, c(3L, 5L))
  expect_match(j$message[[2L]], paste0(
    "`User-agent: c` (line 5) shares a group with `User-agent: b` (line 3):"
  ), fixed = TRUE)
  expect_match(j$message[[2L]], "gives b no rules", fixed = TRUE)
})

test_that("moving a Sitemap out is offered only to agents meant to share", {
  # Moving it out of the run makes the User-agent lines adjacent, which
  # every engine joins (branch review): it is the fix for sharing, never
  # for keeping the rules away.
  r <- uaj_rows(uaj_file_a, "user_agent_joined_across_directive")
  expect_no_match(r$message, "not meant to get these rules, move",
                  fixed = TRUE)
  # A group-level line such as Crawl-delay keeps its group, so moving it is
  # not offered at all.
  r <- uaj_rows(uaj_file_b, "user_agent_joined_across_directive")
  expect_no_match(r$message, "move line", fixed = TRUE)
})

test_that("a blank-line join before a later directive is left to its warning", {
  # Bing ends `a` and `b`'s group at the Sitemap, so an info saying Google
  # and Bing give them line 6 would be wrong; the warning on line 5 names
  # them.
  d <- robots_validate_text(uaj_lines(
    "User-agent: a", "", "User-agent: b",
    "Sitemap: https://example.com/s.xml", "User-agent: c", "Disallow: /"
  ))$diagnostics
  j <- d[startsWith(d$code, "user_agent_joined"), , drop = FALSE]
  expect_identical(j$code, "user_agent_joined_across_directive")
  expect_identical(j$line, 5L)
  expect_match(j$message, "apply to a and b as well as to c", fixed = TRUE)
})

test_that("rules that restrict nothing are not reported as shared", {
  d <- robots_validate_text(uaj_lines(
    "User-agent: *", "Crawl-delay: 10", "User-agent: b", "Disallow:"
  ))$diagnostics
  expect_false(any(startsWith(d$code, "user_agent_joined")))
})

test_that("an opening line that names no crawler is quoted as written", {
  r <- uaj_rows(uaj_lines(
    "User-agent: 123", "User-agent: a", "Crawl-delay: 1", "User-agent: b",
    "Disallow: /"
  ), "user_agent_joined_across_directive")
  # ROBO-txnzyugl: agents are named as written, not as Google cuts them.
  expect_match(r$message,
               "joins the group that `User-agent: 123` opened on line 1.",
               fixed = TRUE)
})

test_that("a long run keeps each message bounded", {
  n <- 2000L
  body <- uaj_lines(
    # Digits end a product token, so each name spells its number in letters.
    unlist(lapply(seq_len(n), function(i) {
      c(paste0("User-agent: bot", chartr("0123456789", "abcdefghij", i)), "")
    })),
    "Disallow: /"
  )
  r <- uaj_rows(body, "user_agent_joined_across_blank")
  expect_identical(nrow(r), n - 1L)
  expect_lt(max(nchar(r$message)), 1000L)
  expect_match(r$message[[n - 1L]], "and 1994 more", fixed = TRUE)
})
