# ROBO-nzcvlsvk: a Disallow whose pattern ends in `$` and holds no `?`
# blocks its path but not the same path with a query added, since the `$`
# ends the match at the end of the path and query together
# (`rule_end_anchor_query`, info). Every fixture is synthetic, and every
# control and witness is cross-checked on the Google, Bing and Yandex
# backends.

ea_diag <- function(body) {
  d <- robots_validate_text(body)$diagnostics
  # The crawl-not-index note (ROBO-jnnnkyat) has its own tests; leave it out.
  d[d$code != "rule_query_crawl_not_index", , drop = FALSE]
}

ea_codes <- function(body) {
  ea_diag(body)$code
}

ea_code <- "rule_end_anchor_query"

# A `User-agent: *` group with a Disallow gets wildcard_group_not_obeyed,
# ahead of this check's row (ROBO-frmysrfv).
ea_wild <- "wildcard_group_not_obeyed"
ea_wild_message <- paste0(
  "`User-agent: *` does not stop ChatGPT's page fetches (ChatGPT-User): ",
  "they follow only a group naming `OAI-SearchBot`, and this file has none."
)

# One rule line under the crawler token `%s`.
ea_one <- function(value) {
  paste0("User-agent: %s\nDisallow: ", value, "\n")
}

# Each fixture: a body (`%s` stands for the crawler token, so the backends
# can read it) and `today`, the codes it got before ROBO-nzcvlsvk.
ea_fixtures <- list(
  positive = list(
    body = paste0("User-agent: %s\nDisallow: /@me$\nDisallow: /*/edit$\n",
                  "Disallow: /*/*/edit$\n"),
    today = character(0)
  ),
  one = list(body = ea_one("/x/edit$"), today = character(0)),
  home = list(body = ea_one("/$"), today = character(0)),
  # A `*` lead also draws the grammar note (ROBO-ktmnbirm).
  star_led = list(body = ea_one("*/edit$"), today = "rule_star_led_pattern"),
  slash_end = list(body = ea_one("/x/$"), today = character(0)),
  escaped_dollar = list(body = ea_one("/a%24$"), today = character(0)),
  two_crawlers = list(
    body = "User-agent: %s\nUser-agent: Bar\nDisallow: /a$\n",
    today = character(0)
  ),
  shorter_allow = list(
    body = "User-agent: %s\nDisallow: /@me$\nAllow: /@me\n",
    today = character(0)
  ),
  # A second rule blocks the query variant.
  query_blocked = list(
    body = "User-agent: %s\nDisallow: /@me$\nDisallow: /@me?\n",
    today = character(0)
  ),
  star_query_blocked = list(
    body = "User-agent: %s\nDisallow: /@me$\nDisallow: /*?\n",
    today = character(0)
  ),
  # An Allow already permits the control: a tie, and a longer Allow.
  tie = list(
    body = "User-agent: %s\nDisallow: /@me$\nAllow: /@me$\n",
    today = "disallow_tied_by_allow"
  ),
  longer_allow = list(
    body = "User-agent: %s\nDisallow: /@me$\nAllow: /@*me*\n",
    today = character(0)
  ),
  # An internal or literal `$`, and a `$` that is no last byte.
  inner = list(body = ea_one("/a$b"), today = "rule_inner_dollar"),
  double = list(body = ea_one("/a$$"), today = "rule_inner_dollar"),
  escaped_only = list(body = ea_one("/a%24"), today = character(0)),
  # Query-bearing patterns are out of scope.
  query_value = list(body = ea_one("/search?q$"), today = character(0)),
  query_param = list(body = ea_one("/search?q=1$"), today = character(0)),
  # A `?` right before the final `$` matches only the empty query
  # (ROBO-yhkaugan).
  query_end = list(body = ea_one("/x?$"), today = character(0)),
  pdf_query_end = list(body = ea_one("/*.pdf?$"), today = character(0)),
  star_query_end = list(body = ea_one("/*?$"), today = character(0)),
  # Only a path of `/` or nothing, then `*`s, is left out; a path with a
  # later `/` is read (review of bd66ea4).
  bare_star_query_end = list(body = ea_one("*?$"),
                             today = "rule_star_led_pattern"),
  stars_query_end = list(body = ea_one("/**?$"), today = character(0)),
  slash_star_query_end = list(body = ea_one("/*/?$"), today = character(0)),
  # A dot segment the `?` ends: URL normalization removes it.
  dot_query_end = list(body = ea_one("/a/.?$"), today = "rule_dot_segment"),
  dot_dot_query_end = list(body = ea_one("/a/..?$"),
                           today = "rule_dot_segment"),
  # A second rule matches the witness with the query's `?` doubled
  # (`/a??x=1`), not the witness (`/a?x=1`).
  double_query = list(
    body = "User-agent: %s\nDisallow: /a?$\nDisallow: /a??\n",
    today = character(0)
  ),
  # An Allow keeps the query open: the line to add would not block it.
  allow_open = list(body = "User-agent: %s\nDisallow: /x$\nAllow: /x?\n",
                    today = character(0)),
  allow_open_value = list(
    body = "User-agent: %s\nDisallow: /x$\nAllow: /x?x\n",
    today = character(0)
  ),
  allow_open_empty = list(
    body = "User-agent: %s\nDisallow: /x?$\nAllow: /x?\n",
    today = character(0)
  ),
  # A `*` right before the `$` matches every extension: the `$` anchors
  # nothing.
  star_end = list(body = ea_one("/*$"), today = character(0)),
  bare_star_end = list(body = ea_one("*$"), today = "rule_star_led_pattern"),
  word_star_end = list(body = ea_one("/a*$"), today = character(0)),
  # URL normalization removes a dot segment from the control.
  dot = list(body = ea_one("/a/.$"), today = "rule_dot_segment"),
  dot_dot = list(body = ea_one("/a/..$"), today = "rule_dot_segment"),
  dot_escaped = list(body = ea_one("/a/%2E$"),
                     today = "rule_escaped_unreserved"),
  dot_star = list(body = ea_one("/*/../x$"), today = character(0)),
  empty = list(body = "User-agent: %s\nDisallow:\n",
               today = "allow_all_disallow"),
  no_lead = list(body = ea_one("x$"), today = "rule_missing_leading_slash"),
  dollar_only = list(body = ea_one("$"),
                     today = "rule_missing_leading_slash"),
  # An end-anchored Allow (ROBO-xcojrook's shape) is not this check's.
  allow_dollar = list(body = "User-agent: %s\nDisallow: /\nAllow: /x$\n",
                      today = character(0)),
  ai = list(body = "User-agent: __usage_ai-training\nDisallow: /x$\n",
            today = "ai_training_preference"),
  ai_anchor = list(
    body = "User-agent: __usage_ai-training\nUser-agent: %s\nDisallow: /x$\n",
    today = "ai_training_preference"
  ),
  repeated = list(
    body = "User-agent: %s\nDisallow: /a$\n\nUser-agent: %s\nDisallow: /b$\n",
    today = "user_agent_repeated_group"
  ),
  seven = list(
    body = paste0("User-agent: %s\n",
                  paste0("Disallow: /", letters[1:7], "$\n", collapse = "")),
    today = character(0)
  ),
  two_sets = list(
    body = "User-agent: *\nDisallow: /a$\n\nUser-agent: %s\nDisallow: /b$\n",
    today = c("wildcard_disallows_not_inherited", ea_wild)
  ),
  class_disagree = list(
    body = paste0("User-agent: A\nUser-agent: B\nDisallow: /a$\n\n",
                  "User-agent: B\nDisallow: /a?\n"),
    today = "user_agent_repeated_group"
  ),
  cut_uncut_fails = list(
    body = paste0("User-agent: Foo web\nDisallow: /a$\nDisallow: /a?\n\n",
                  "User-agent: Foo blog\nAllow: /a?x\n"),
    today = c("user_agent_cut", "user_agent_cut")
  ),
  cut_google_fails = list(
    body = paste0("User-agent: Foo web\nDisallow: /a$\n\n",
                  "User-agent: Foo blog\nDisallow: /a?\n"),
    today = c("user_agent_cut", "user_agent_cut")
  ),
  cut_both = list(
    body = paste0("User-agent: Foo web\nDisallow: /a$\n\n",
                  "User-agent: Foo blog\nDisallow: /b\n"),
    today = c("user_agent_cut", "user_agent_cut")
  ),
  dup = list(body = "User-agent: %s\nDisallow: /a$\nDisallow: /a$\n",
             today = "duplicate_rule"),
  lower = list(body = ea_one("/c%2f$"), today = "rule_lowercase_escape"),
  # A `%` that starts no escape: no correctly encoded URL is the control.
  stray = list(body = ea_one("/a%4$"), today = "rule_invalid_percent_escape")
)

ea_body <- function(name, token = "Foo") {
  gsub("%s", token, ea_fixtures[[name]]$body, fixed = TRUE)
}

test_that("ROBO-nzcvlsvk: today's codes on every candidate shape and skip", {
  for (name in names(ea_fixtures)) {
    codes <- ea_codes(ea_body(name))
    expect_identical(codes[codes != ea_code], ea_fixtures[[name]]$today,
                     label = name)
  }
})

# The lines of each fixture's new rows; a fixture not named gets none.
ea_rows <- list(
  positive = 1L, one = 1L, home = 1L, star_led = 1L, slash_end = 1L,
  escaped_dollar = 1L, two_crawlers = 1L, shorter_allow = 1L,
  ai_anchor = 2L, repeated = 1L, seven = 1L, two_sets = c(1L, 4L),
  cut_both = 1L, dup = 1L, lower = 1L, query_end = 1L, pdf_query_end = 1L,
  slash_star_query_end = 1L, double_query = 1L, allow_open = 1L,
  allow_open_value = 1L, allow_open_empty = 1L
)

test_that("ROBO-nzcvlsvk: each fixture's new rows are all the change", {
  expect_true(all(names(ea_rows) %in% names(ea_fixtures)))
  for (name in names(ea_fixtures)) {
    d <- ea_diag(ea_body(name))
    rows <- ea_rows[[name]]
    if (is.null(rows)) {
      rows <- integer(0)
    }
    # The check's rows come after every row the file had before.
    expect_identical(d$code, c(ea_fixtures[[name]]$today,
                               rep(ea_code, length(rows))), label = name)
    expect_identical(d$line[d$code == ea_code], rows, label = name)
  }
})

ea_why <- function(rule = "the rule") {
  paste0(" A final '$' ends the match at the end of the path and query ",
         "together, so the query shown takes the URL out of ", rule,
         ". The site may serve the same page with a query.")
}

# The sentence naming the line that closes the gap (ROBO-yhkaugan): one
# rule's, each listed rule's with its line, or the pattern once.
ea_fix_one <- function(fix) {
  if (is.na(fix)) {
    return("")
  }
  sprintf(
    " To block the path with every query, add 'Disallow: %s' to the group.",
    fix
  )
}

ea_fix_list <- function(fix, line) {
  items <- sprintf("'Disallow: %s' for line %d", fix, line)
  k <- length(items)
  paste0(" To block each path with every query, add ",
         paste(toString(items[-k]), "and", items[[k]]), " to the group.")
}

ea_fix_pattern <- paste0(" To block each path with every query, add the ",
                         "same pattern with '?' in place of the final '$' ",
                         "to the group.")

# One rule whose line would be cut past 40 bytes: the pattern in words.
ea_fix_pattern_one <- paste0(" To block the path with every query, add the ",
                             "same pattern with '?' in place of the final ",
                             "'$' to the group.")

# The sentence for a rule an Allow keeps open.
ea_fix_open <- function(allow, line, fix, rule = "") {
  sprintf(paste0(" 'Allow: %s' on line %d keeps the query open%s, so a ",
                 "'Disallow: %s' would not block it."), allow, line, rule, fix)
}

# `fix` defaults to the control with `?` after it, the line for a value
# with no `*` and no elision.
ea_one_message <- function(line, control, query = "?x=1",
                           fix = paste0(control, "?")) {
  paste0(sprintf("The Disallow on line %d blocks '%s' but not '%s%s'.%s",
                 line, control, control, query, ea_why()), ea_fix_one(fix))
}

ea_list_message <- function(listed, fix) {
  paste0("These Disallows block a path but not the same path with a query ",
         "added: ", listed, ".", ea_why("each rule"), fix)
}

ea_blocks <- function(line, control, query = "?x=1") {
  sprintf("line %d blocks '%s' but not '%s%s'", line, control, control, query)
}

ea_note <- function(names) {
  sprintf(" This holds for every crawler the group names: %s.", names)
}

ea_nul <- paste0(" This is Google's reading, which ends each line at its ",
                 "first NUL.")

test_that("ROBO-nzcvlsvk: one info row per group, on its User-agent line", {
  x <- robots_validate_text(ea_body("positive"))
  d <- x$diagnostics
  expect_identical(d$severity, "info")
  expect_identical(d$directive, "user-agent")
  expect_identical(d$raw_text, "User-agent: Foo")
  expect_identical(d$message, ea_list_message(paste0(
    ea_blocks(2L, "/@me"), ", ", ea_blocks(3L, "/x/edit"), " and ",
    ea_blocks(4L, "/x/x/edit")
  ), ea_fix_list(c("/@me?", "/*/edit?", "/*/*/edit?"), 2:4)))
  expect_identical(x$documents$validation_status, "valid")
  # No "broken" or "bypass" wording; "may" where the site decides.
  expect_false(grepl("broken|bypass", d$message))
  expect_match(d$message, "The site may serve", fixed = TRUE)
  expect_identical(ea_diag(ea_body("one"))$message,
                   ea_one_message(2L, "/x/edit"))
  # The home page alone, a `*`-led value, a final `/` and an escape.
  expect_identical(ea_diag(ea_body("home"))$message, ea_one_message(2L, "/"))
  d <- ea_diag(ea_body("star_led"))
  expect_identical(d$message[d$code == ea_code],
                   ea_one_message(2L, "/x/edit", fix = "*/edit?"))
  expect_identical(ea_diag(ea_body("slash_end"))$message,
                   ea_one_message(2L, "/x/"))
  expect_identical(ea_diag(ea_body("escaped_dollar"))$message,
                   ea_one_message(2L, "/a%24"))
  # A shorter Allow loses the control and wins the witness.
  expect_identical(ea_diag(ea_body("shorter_allow"))$message,
                   ea_one_message(2L, "/@me"))
  # A repeat decides nothing: only the first line is named.
  d <- ea_diag(ea_body("dup"))
  expect_identical(d$message[d$code == ea_code], ea_one_message(2L, "/a"))
})

test_that("ROBO-nzcvlsvk: rows group by crawler set, five rules listed", {
  d <- ea_diag(ea_body("seven"))
  expect_identical(d$message, ea_list_message(paste0(
    ea_blocks(2L, "/a"), ", ", ea_blocks(3L, "/b"), ", ", ea_blocks(4L, "/c"),
    ", ", ea_blocks(5L, "/d"), ", ", ea_blocks(6L, "/e"), " and 2 more"
  ), ea_fix_pattern))
  # Merged repeated groups give one row.
  d <- ea_diag(ea_body("repeated"))
  expect_identical(d$message[d$code == ea_code], ea_list_message(paste0(
    ea_blocks(2L, "/a"), " and ", ea_blocks(5L, "/b")
  ), ea_fix_list(c("/a?", "/b?"), c(2L, 5L))))
  # Two groups naming the same crawler share a row; other crawlers do not.
  d <- ea_diag(paste0("User-agent: Foo\nDisallow: /a$\n\nUser-agent: Bar\n",
                      "Disallow: /b$\n\nUser-agent: Foo\nDisallow: /c$\n"))
  d <- d[d$code == ea_code, , drop = FALSE]
  expect_identical(d$line, c(1L, 4L))
  expect_identical(d$message, c(
    ea_list_message(paste0(ea_blocks(2L, "/a"), " and ", ea_blocks(8L, "/c")),
                    ea_fix_list(c("/a?", "/c?"), c(2L, 8L))),
    ea_one_message(5L, "/b")
  ))
  d <- ea_diag(ea_body("two_sets"))
  expect_identical(d$message[d$code == ea_code],
                   c(ea_one_message(2L, "/a"), ea_one_message(5L, "/b")))
  # A group naming several crawlers names them.
  expect_identical(ea_diag(ea_body("two_crawlers"))$message,
                   paste0(ea_one_message(3L, "/a"), ea_note("'Foo' and 'Bar'")))
})

test_that("ROBO-nzcvlsvk: the AI-training policy token gets no row", {
  expect_identical(ea_codes(ea_body("ai")), "ai_training_preference")
  # The row sits on the first User-agent line the check reads.
  d <- ea_diag(ea_body("ai_anchor"))
  d <- d[d$code == ea_code, , drop = FALSE]
  expect_identical(d$raw_text, "User-agent: Foo")
  expect_identical(d$message, ea_one_message(3L, "/x"))
})

# The reading of each merge, as the shared reader gives it.
ea_groups <- function(body) {
  validation_groups(as.data.frame(
    robotstxtr_validation_parse_(charToRaw(body)),
    stringsAsFactors = FALSE
  ))
}

ea_ok <- function(body, key) {
  groups <- ea_groups(body)
  at <- end_anchor_candidates(groups$rules)
  control <- end_anchor_controls(groups$rules$value[at])
  witness_pair_reading(groups, at, groups$agents[[key]], control,
                       paste0(control, "?x=1"), "short")$ok
}

test_that("ROBO-nzcvlsvk: every class on both merges must agree", {
  # `B` also blocks the witness: no row for the group naming A and B.
  expect_identical(ea_codes(ea_body("class_disagree")),
                   "user_agent_repeated_group")
  # Google's merge reads `Foo web` and `Foo blog` as one crawler; the
  # whole-value merge keeps them apart. Each fixture fails on one merge.
  body <- ea_body("cut_uncut_fails")
  expect_false(ea_ok(body, "uncut"))
  expect_true(ea_ok(body, "key"))
  body <- ea_body("cut_google_fails")
  expect_true(ea_ok(body, "uncut"))
  expect_false(ea_ok(body, "key"))
  body <- ea_body("cut_both")
  expect_true(ea_ok(body, "uncut"))
  expect_true(ea_ok(body, "key"))
})

test_that("ROBO-nzcvlsvk: the scan makes each exclusion", {
  misses <- c("/a$b", "/a$$", "/a%24", "/search?q$", "/s?q=1$", "/*$", "*$",
              "/a*$", "/a/.$", "/a/..$", "/a/%2E$", "/*/../x$", "x$", "$",
              "/a", "/a*", "/a%$", "/a%4$", "/a%4*b$", "/%%41$", "/*?$",
              "*?$", "/**?$", "/x??$", "/x?y?$", "/a/.?$", "/a/..?$",
              "/a/%2E?$", "/*/.?$")
  groups <- ea_groups(paste0("User-agent: *\n",
                             paste0("Disallow: ", misses, "\n",
                                    collapse = ""),
                             "Disallow:\nAllow: /b$\n"))
  expect_identical(groups$rules$value[seq_along(misses)], misses)
  expect_identical(end_anchor_candidates(groups$rules), integer(0))
  # A `?` right before the `$` (ROBO-yhkaugan), on a path that is not `/`
  # or nothing followed only by `*`, and whose last segment is no dot
  # segment.
  hits <- c("/a$", "*/b$", "/$", "/a/$", "/a%24$", "/a.b$", "/a/.b$",
            "/a*b$", "/a/x..$", "/x?$", "/*.pdf?$", "/?$", "/x*?$", "/*/?$",
            "/*/*?$", "/a/...?$", "/a.?$")
  groups <- ea_groups(paste0("User-agent: *\n",
                             paste0("Disallow: ", hits, "\n", collapse = "")))
  expect_identical(end_anchor_candidates(groups$rules), seq_along(hits))
  expect_identical(end_anchor_controls(hits),
                   c("/a", "/x/b", "/", "/a/", "/a%24", "/a.b", "/a/.b",
                     "/axb", "/a/x..", "/x?", "/x.pdf?", "/?", "/xx?", "/x/?",
                     "/x/x?", "/a/...?", "/a.?"))
  # No candidate: an empty frame before any expander is built.
  local({
    local_mocked_bindings(validation_token_expander = function(...) {
      stop("expander built")
    })
    found <- end_anchor_diagnostics(ea_groups("User-agent: *\nDisallow: /a\n"))
    expect_identical(nrow(found), 0L)
    expect_named(found, c("line", "type", "message", "directive"))
  })
})

# A body cut at max_bytes, whose cut line could have blocked the witness.
ea_cut_text <- paste0("User-agent: *\nDisallow: /a$\nDisallow: /later-",
                      strrep("x", 200L), "\n")

test_that("ROBO-nzcvlsvk: a cut body is skipped, a NUL body is Google's", {
  body <- charToRaw(ea_cut_text)[seq_len(40L)]
  x <- validate_document_bytes(body, "s", "supplied", max_bytes = 40L,
                               body_truncated = TRUE)
  expect_identical(x$diagnostics$code, "body_truncated")
  # The same bytes, not marked cut, get the row.
  x <- validate_document_bytes(body, "s", "supplied")
  expect_identical(x$diagnostics$code, c(ea_wild, ea_code))
  expect_identical(x$diagnostics$message,
                   c(ea_wild_message, ea_one_message(2L, "/a")))
  # Not testable on Bing and Yandex: the NUL sentence is about the reading,
  # and the rule the row names holds no NUL.
  nul <- c(charToRaw("User-agent: *\nDisallow: /a"), as.raw(0),
           charToRaw("zz\nDisallow: /b$\n"))
  d <- ea_diag(nul)
  expect_identical(d$code, c("nul_byte", "rule_cut_by_nul", ea_wild, ea_code))
  expect_identical(d$message[[4L]], paste0(ea_one_message(3L, "/b"), ea_nul))
})

test_that("ROBO-nzcvlsvk: edge inputs", {
  # A latin1 byte and a UTF-8 character are escaped in the canonical value,
  # and the control shows the escape.
  for (byte in list(as.raw(0xe9), as.raw(c(0xc3, 0xa9)))) {
    body <- c(charToRaw("User-agent: *\nDisallow: /caf"), byte,
              charToRaw("$\n"))
    d <- ea_diag(body)
    escaped <- paste0("/caf", paste(sprintf("%%%02X", as.integer(byte)),
                                    collapse = ""))
    expect_identical(d$message[d$code == ea_code],
                     ea_one_message(2L, escaped))
  }
  # Every candidate value is printable ASCII, so the messages show it as
  # is: non-ASCII bytes are escaped, and control bytes leave the value out.
  body <- c(charToRaw("User-agent: *\nDisallow: /a"), as.raw(0xe9),
            charToRaw("$\nDisallow: /b"), as.raw(c(0xc3, 0xa9)),
            charToRaw("$\nDisallow: /c"), as.raw(0x7f), charToRaw("$\n"))
  rules <- validation_groups(as.data.frame(
    robotstxtr_validation_parse_(body), stringsAsFactors = FALSE
  ))$rules
  at <- end_anchor_candidates(rules)
  expect_identical(rules$value[at], c("/a%E9$", "/b%C3%A9$"))
  # An empty body gets no row.
  expect_identical(ea_codes(""), "no_rules")
  # A rule at the line buffer: `disalow:` and no space fill it, so a witness
  # line written `Disallow:` would lose the final `$`, match the witness and
  # silence the row.
  long <- strrep("a", 16653L)
  d <- ea_diag(sprintf("User-agent: *\ndisalow:/%s$\n", long))
  shown <- paste0("/", strrep("a", 35L), "...")
  expect_identical(d$code, c("accepted_directive_typo", ea_wild, ea_code))
  # A line to add past 40 bytes would be cut: the pattern in words.
  expect_identical(d$message[[3L]], paste0(ea_one_message(2L, shown, fix = NA),
                                           ea_fix_pattern_one))
  expect_lt(nchar(d$message[[3L]]), 500L)
})

test_that("ROBO-nzcvlsvk: robots_validate_url() gives the same rows", {
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = ea_body("positive"))
  })
  x <- robots_validate_url("https://e.example/page")
  d <- x$diagnostics
  expect_identical(d$code, ea_code)
  expect_identical(d$message,
                   ea_diag(ea_body("positive"))$message)
  expect_identical(x$documents$validation_status, "valid")
})

# The crossing check: how each backend decides the control and the witness.
# Default `url_normalization` ("rfc3986"): the paths hold no dot segment, so
# it removes nothing.
ea_engines <- list(google = "Googlebot", bing = "bingbot", yandex = "Yandex")

ea_decide <- function(body, paths, backend) {
  token <- ea_engines[[backend]]
  robots_evaluate_text_v1(
    gsub("%s", token, body, fixed = TRUE),
    paste0("https://example.com", paths), token, backend, backend
  )$results$url_decision
}

# Fixture, the paths and the decisions every backend gives them, with any
# backend that decides otherwise.
ea_blocked <- c("disallow", "allow")
ea_decisions <- list(
  list("positive", c("/@me", "/@me?x=1", "/x/edit", "/x/edit?x=1",
                     "/x/x/edit", "/x/x/edit?x=1"), rep(ea_blocked, 3L)),
  list("one", c("/x/edit", "/x/edit?x=1"), ea_blocked),
  list("home", c("/", "/?x=1"), ea_blocked),
  list("star_led", c("/x/edit", "/x/edit?x=1"), ea_blocked),
  list("slash_end", c("/x/", "/x/?x=1"), ea_blocked),
  list("escaped_dollar", c("/a%24", "/a%24?x=1"), ea_blocked),
  # A backend disagreement: the package's Yandex matcher lets `Allow: /@me`
  # win over `Disallow: /@me$` for `/@me`, where Google and Bing take the
  # longer `/@me$` (as in test-slash-pair-split-roypaoox.R). The check
  # decides on Google's matcher.
  list("shorter_allow", c("/@me", "/@me?x=1"), ea_blocked,
       list(yandex = c("allow", "allow"))),
  list("dup", c("/a", "/a?x=1"), ea_blocked),
  list("seven", c("/g", "/g?x=1"), ea_blocked),
  # The empty query survives URL preprocessing, so a `?$` rule blocks it
  # and no query with a value.
  list("query_end", c("/x?", "/x?x=1", "/x"), c(ea_blocked, "allow")),
  list("pdf_query_end", c("/x.pdf?", "/x.pdf?x=1", "/x.pdf"),
       c(ea_blocked, "allow")),
  # Silent: the witness is blocked too, or the control is allowed.
  list("query_blocked", c("/@me", "/@me?x=1"), c("disallow", "disallow")),
  list("star_query_blocked", c("/@me", "/@me?x=1"),
       c("disallow", "disallow")),
  list("tie", c("/@me", "/@me?x=1"), c("allow", "allow")),
  list("longer_allow", c("/@me", "/@me?x=1"), c("allow", "allow")),
  # `*` before the `$` matches the query too.
  list("star_end", c("/x", "/x?x=1"), c("disallow", "disallow")),
  list("word_star_end", c("/ab", "/ab?x=1"), c("disallow", "disallow")),
  # The package's Yandex matcher compares a lower-case escape as written,
  # so the upper-case control is not blocked there (rule_lowercase_escape).
  # The check decides on Google's matcher.
  list("lower", c("/c%2F", "/c%2F?x=1"), ea_blocked,
       list(yandex = c("allow", "allow")))
)

test_that("ROBO-nzcvlsvk: every backend decides the control and witness", {
  for (backend in names(ea_engines)) {
    for (case in ea_decisions) {
      expected <- case[[3L]]
      if (length(case) > 3L && !is.null(case[[4L]][[backend]])) {
        expected <- case[[4L]][[backend]]
      }
      expect_identical(ea_decide(ea_fixtures[[case[[1L]]]]$body, case[[2L]],
                                 backend),
                       expected, label = paste(backend, case[[1L]]))
    }
  }
})

test_that("ROBO-nzcvlsvk: a non-ASCII control on each backend", {
  # Google's matcher compares the pattern with each non-ASCII byte escaped,
  # as the canonical value writes it; the query escapes the `$`. Bing holds
  # a rule with U+00E9 inert and Yandex never matches a raw non-ASCII rule
  # (ROBO-spssfbdo), so neither blocks the raw path.
  body <- "User-agent: %s\nDisallow: /caf\u00e9$\n"
  expect_identical(ea_decide(body, c("/caf%C3%A9", "/caf%C3%A9?x=1"),
                             "google"), ea_blocked)
  for (backend in c("bing", "yandex")) {
    expect_identical(ea_decide(body, c("/caf\u00e9", "/caf\u00e9?x=1"),
                               backend), c("allow", "allow"), label = backend)
  }
})

# The counts a check that stopped hands out, as slash_stop() builds them.
ea_stopped <- function(found, checked, value) {
  list(found = found, checked = checked, skipped = found - checked,
       value = value)
}

test_that("ROBO-nzcvlsvk: candidates past the work budget get no row", {
  # Each candidate is one (candidate, class) read, the first also pays once
  # for its class's two rules, and each witness body holds one line: 3 and
  # 1 to plan, then 1 and 1 to read. Candidates are read in line order.
  groups <- ea_groups("User-agent: Foo\nDisallow: /a$\nDisallow: /b$\n")
  for (budget in list(NULL, 6)) {
    found <- end_anchor_diagnostics(groups, budget = budget)
    expect_identical(found$message, ea_list_message(paste0(
      ea_blocks(2L, "/a"), " and ", ea_blocks(3L, "/b")
    ), ea_fix_list(c("/a?", "/b?"), 2:3)))
    expect_null(attr(found, "stopped"))
  }
  found <- end_anchor_diagnostics(groups, budget = 5)
  expect_identical(found$message, ea_one_message(2L, "/a"))
  stop <- attr(found, "stopped")
  expect_identical(stop, ea_stopped(2L, 1L, "/b$"))
  expect_identical(slash_stop_message("end_anchor", stop), paste0(
    "This file has 2 Disallow rules that this check reads (a pattern that ",
    "ends in '$' with no '?' before it, or in '?$' with no other '?'), ",
    "such as '/b$'. For each one, the ",
    "validator checks whether the rule blocks '/b' but not '/b?x=1'. This ",
    "file is too ",
    "large to check them all quickly, so only the first was checked, in ",
    "line order. The other 1 was skipped, and it may have the same problem. ",
    "Run robots_validate_full() to check them all."
  ))
  # The plan fits, but no body line does: none checked.
  found <- end_anchor_diagnostics(groups, budget = 4)
  expect_identical(nrow(found), 0L)
  expect_identical(attr(found, "stopped"), ea_stopped(2L, 0L, "/a$"))
  # A cut value makes two readings, and they share the budget: each costs 2
  # to plan and 1 to read, so 6 reads both and 5 leaves the second short.
  groups <- ea_groups("User-agent: Foo web\nDisallow: /a$\n")
  expect_identical(end_anchor_diagnostics(groups, budget = 6)$line, 1L)
  found <- end_anchor_diagnostics(groups, budget = 5)
  expect_identical(nrow(found), 0L)
  stop <- attr(found, "stopped")
  expect_identical(stop, ea_stopped(1L, 0L, "/a$"))
  expect_identical(slash_stop_message("end_anchor", stop), paste0(
    "This file has 1 Disallow rule that this check reads (a pattern that ",
    "ends in '$' with no '?' before it, or in '?$' with no other '?'), ",
    "such as '/a$'. For each one, the ",
    "validator checks whether the rule blocks '/a' but not '/a?x=1'. This ",
    "file is too large to ",
    "check it quickly, so it was not checked. It was skipped, and it may ",
    "have the same problem. Run robots_validate_full() to check it."
  ))
  # A normal file gets no such row.
  for (name in names(ea_fixtures)) {
    expect_false("rule_check_stopped" %in% ea_codes(ea_body(name)),
                 label = name)
  }
})

# Shapes where the reads alone would grow faster than the input: rules
# whose head `/` or later fragment every control and witness share
# (`wild`, `gram`, `locale`), one group naming `n` crawlers that each have
# a group of their own, so every candidate is read once per class
# (`classes`), and rules of every kind in one group with a cut value, so
# both merges are read (`rules`).
ea_shape <- function(shape, n) {
  k <- seq_len(n)
  switch(
    shape,
    rules = paste0(
      "User-agent: *\n",
      paste0("Disallow: /d", k[k %% 4L == 0L], "$\nDisallow: /e", k, "\n",
             collapse = ""),
      "\nUser-agent: Foo web\nDisallow: /g$\n"
    ),
    wild = paste0("User-agent: *\n",
                  paste0("Disallow: /c", k, "$\n", collapse = ""),
                  paste0("Disallow: /*?f", k, "=\n", collapse = ""),
                  paste0("Allow: /*/f", k, "/\n", collapse = "")),
    gram = paste0("User-agent: *\n",
                  paste0("Disallow: /page", k, "$\n", collapse = ""),
                  paste0("Disallow: /*page", k, "-print\n", collapse = "")),
    locale = paste0("User-agent: *\n",
                    paste0("Disallow: /c", k, "$\n", collapse = ""),
                    paste0("Allow: /*/c", k, "\n", collapse = "")),
    classes = paste0(paste0("User-agent: bot", k, "\n", collapse = ""),
                     paste0("Disallow: /d", k, "$\n", collapse = ""), "\n",
                     paste0("User-agent: bot", k, "\nDisallow: /z", k, "\n",
                            collapse = "\n"))
  )
}

test_that("ROBO-nzcvlsvk: a file too large for the check gets the row", {
  d <- ea_diag(ea_shape("classes", 250L))
  stop <- d[d$code == "rule_check_stopped", , drop = FALSE]
  expect_identical(stop$line, NA_integer_)
  expect_identical(stop$severity, "info")
  expect_identical(stop$directive, NA_character_)
  expect_identical(stop$raw_text, NA_character_)
  expect_identical(stop$message, paste0(
    "This file has 250 Disallow rules that this check reads (a pattern ",
    "that ends in '$' with no '?' before it, or in '?$' with no other '?'), ",
    "such as '/d1$'. For each ",
    "one, the validator checks whether the rule blocks '/d1' but not ",
    "'/d1?x=1'. This file is too ",
    "large to check them all quickly, so none of them were checked. All ",
    "250 were skipped, and some of them may have the same problem. Run ",
    "robots_validate_full() to check them all."
  ))
  expect_false(ea_code %in% d$code)
})

# Best of five runs, so a loaded machine cannot fail the ratio
# (test-cut-note-zqyqbudf.R).
ea_best <- function(expr_fn) {
  min(vapply(1:5, function(i) system.time(expr_fn())[["elapsed"]], 0))
}

ea_time_check <- function(body, times = 1L) {
  groups <- ea_groups(body)
  ea_best(function() {
    for (k in seq_len(times)) {
      end_anchor_diagnostics(groups)
    }
  })
}

# The smaller input of each shape; the larger is four times it.
ea_sizes <- c(rules = 1000L, wild = 500L, gram = 500L, locale = 500L,
              classes = 250L)

test_that("ROBO-nzcvlsvk: the check stays linear on costly shapes", {
  skip_on_cran()
  # Each shape still reports: the guards time a check that does its work.
  expect_identical(nrow(end_anchor_diagnostics(ea_groups(
    ea_shape("rules", 400L)
  ))), 2L)
  for (shape in c("wild", "gram", "locale")) {
    expect_identical(nrow(end_anchor_diagnostics(ea_groups(
      ea_shape(shape, 100L)
    ))), 1L, label = shape)
  }
  skip_timing_tier()
  for (shape in names(ea_sizes)) {
    n <- ea_sizes[[shape]]
    small <- ea_time_check(ea_shape(shape, n), 2L)
    large <- ea_time_check(ea_shape(shape, 4L * n), 2L)
    expect_lt(large, 8 * max(small, 0.05), label = shape)
  }
  # The whole validator too.
  small <- ea_best(function() robots_validate_text(ea_shape("rules", 500L)))
  large <- ea_best(function() robots_validate_text(ea_shape("rules", 2000L)))
  expect_lt(large, 8 * max(small, 0.05))
})

# A value that carries the length, inside the 16,663-byte line buffer.
ea_value <- function(n) {
  sprintf("User-agent: *\nDisallow: /%s$\nAllow: /%sc\n", strrep("ab", n),
          strrep("ab", n))
}

test_that("ROBO-nzcvlsvk: the check is linear in the value's length", {
  skip_on_cran()
  expect_identical(nrow(end_anchor_diagnostics(ea_groups(ea_value(10L)))),
                   1L)
  skip_timing_tier()
  short <- ea_time_check(ea_value(1000L), 20L)
  long <- ea_time_check(ea_value(4000L), 20L)
  expect_lt(long, 8 * max(short, 0.05))
})

# Bytes no URL a crawler sends carries (rule_inner_whitespace,
# rule_control_character): a space, a tab, a control byte and DEL, built
# in code between `/a` and `b$`.
ea_odd_bytes <- list(space = as.raw(0x20), tab = as.raw(0x09),
                     control = as.raw(0x01), del = as.raw(0x7f))

ea_odd_body <- function(byte) {
  c(charToRaw("User-agent: *\nDisallow: /a"), byte, charToRaw("b$\n"))
}

ea_odd_today <- list(space = c("rule_inner_whitespace", ea_wild),
                     tab = c("rule_inner_whitespace", ea_wild),
                     control = c("rule_control_character", ea_wild),
                     del = ea_wild)

test_that("ROBO-nzcvlsvk: a value no URL carries gets no row", {
  for (name in names(ea_odd_bytes)) {
    expect_identical(ea_codes(ea_odd_body(ea_odd_bytes[[name]])),
                     ea_odd_today[[name]], label = name)
  }
})

# A value whose canonical escapes grow past the 16,663-byte line buffer:
# `n` e-acute characters, two bytes each written, six bytes escaped.
ea_long_utf8 <- function(n) {
  paste0("User-agent: *\nDisallow: /", strrep(intToUtf8(233L), n), "$\n")
}

test_that("ROBO-nzcvlsvk: a value escaped past the buffer keeps its row", {
  expect_identical(ea_codes(ea_long_utf8(10L)), c(ea_wild, ea_code))
  # The witness line copies the written bytes, so it stays inside the
  # buffer as its source line does.
  d <- ea_diag(ea_long_utf8(3000L))
  expect_identical(d$code, c(ea_wild, ea_code))
  # Elided with each escape whole (query_parameter_cap()).
  shown <- paste0("/", strrep("%C3%A9", 5L), "%C3...")
  expect_identical(d$message, c(ea_wild_message, paste0(
    ea_one_message(2L, shown, fix = NA), ea_fix_pattern_one
  )))
})

# The witness line Google's parser reads as it reads the file line: the key
# up to Google's key boundary, as written, and the value as the parser cuts
# it (NUL, `#`, line buffer).
ea_written <- function(lines, missing_colon) {
  slash_written_rules(lines, rep(2L, length(lines)), missing_colon,
                      rep(FALSE, length(lines)))
}

test_that("ROBO-nzcvlsvk: a witness line reads as its file line", {
  tab <- intToUtf8(9L)
  expect_identical(
    ea_written(lapply(c("Disallow: /a$", "  disalow :/b", "Allow /c",
                        paste0("Disallow:", tab, "/d # e"),
                        "Disallow foo: /a?"), charToRaw),
               c(FALSE, FALSE, TRUE, FALSE, FALSE)),
    c("Disallow: /a$", "disalow :/b", "Allow:/c",
      paste0("Disallow:", tab, "/d "), "Disallow foo: /a?")
  )
  expect_identical(ea_written(list(c(charToRaw("Disallow: /a"), as.raw(0),
                                     charToRaw("z"))), FALSE),
                   "Disallow: /a")
  # (a) A key with an inner space is still a Disallow (Google reads the key
  # up to the `:`), so `/a?` blocks the witness: no row.
  expect_identical(
    ea_codes("User-agent: Foo\nDisallow: /a$\nDisallow foo: /a?\n"),
    "accepted_directive_prefix"
  )
  # (b) The same for a slash split: `Allow foo: /p/` opens `/p/`.
  expect_false("rule_slash_split" %in%
                 ea_codes("User-agent: Foo\nDisallow: /p/\nAllow foo: /p/\n"))
  # (c) Such a key on the candidate keeps its row.
  expect_identical(ea_codes("User-agent: Foo\nDisallow foo: /a$\n"),
                   c("accepted_directive_prefix", ea_code))
  # (d) A padded line the buffer cuts right after `/a?`: Google reads
  # `/a?`, which blocks the witness, so no row.
  pad <- strrep(" ", 16663L - nchar("Disallow:") - nchar("/a?"))
  d <- ea_diag(paste0("User-agent: Foo\nDisallow: /a$\nDisallow:", pad,
                      "/a?", strrep("q", 50L), "\n"))
  expect_false(ea_code %in% d$code)
  # (e) A padded Allow the buffer cuts after `/p/` opens `/p/` under
  # `Disallow: /p`: the split row stays.
  pad <- strrep(" ", 16663L - nchar("Disallow:") - nchar("/p/"))
  d <- ea_diag(paste0("User-agent: Foo\nDisallow: /p\nAllow:", pad, "   /p/",
                      strrep("q", 50L), "\n"))
  expect_identical(d$line[d$code == "rule_slash_split"], 3L)
})

# A twin a NUL cuts: Google reads `Disallow: /a?`, which blocks the
# witness; the package's Bing and Yandex matchers read the value with the
# NUL and `zz`.
ea_nul_twin <- c(charToRaw("User-agent: *\nDisallow: /a$\nDisallow: /a?"),
                 as.raw(0), charToRaw("zz\n"))

test_that("ROBO-nzcvlsvk: a NUL-cut rule takes part as Google cuts it", {
  # The row speaks for Google's reading, so a rule is read with its value
  # cut at the NUL. The package's Bing and Yandex matchers are checked on
  # the body Google reads, cut at the NUL, since the evaluator takes a
  # string, which cannot hold it.
  expect_identical(ea_codes(ea_nul_twin),
                   c("nul_byte", "rule_cut_by_nul", ea_wild))
  # `Allow: /a$` ties the candidate for `/a`, and the Allow wins.
  tie <- c(charToRaw("User-agent: *\nDisallow: /a$\nAllow: /a$"), as.raw(0),
           charToRaw("zz\n"))
  expect_identical(ea_codes(tie), c("nul_byte", "rule_cut_by_nul",
                                    "disallow_tied_by_allow"))
  for (backend in names(ea_engines)) {
    expect_identical(
      ea_decide("User-agent: %s\nDisallow: /a$\nDisallow: /a?\n",
                c("/a", "/a?x=1"), backend),
      c("disallow", "disallow"), label = backend
    )
  }
  # A candidate a NUL cuts after its `$` is Google's `/a$`: it keeps its
  # row, which says it is Google's reading.
  d <- ea_diag(c(charToRaw("User-agent: *\nDisallow: /a$"), as.raw(0),
                 charToRaw("zz\n")))
  expect_identical(d$code, c("nul_byte", "rule_cut_by_nul", ea_wild, ea_code))
  # What the file meant past the NUL is unknown, so the row names no line
  # to add (ROBO-yhkaugan).
  expect_identical(d$message[[4L]],
                   paste0(ea_one_message(2L, "/a", fix = NA), ea_nul))
})

# Another rule that matches the filler bytes of the first control or
# witness: `/x/` the control `/x/edit`, `/*x=` the witness `/a?x=1`.
ea_filler <- list(
  path = "User-agent: %s\nDisallow: /*/edit$\nDisallow: /x/\n",
  query = "User-agent: %s\nDisallow: /a$\nDisallow: /*x=\n"
)

# `Disallow: /x/` alone also blocks `/x/` and not `/x` (ROBO-roypaoox).
ea_filler_today <- list(path = "rule_slash_split", query = character(0))

test_that("ROBO-nzcvlsvk: a rule matching the filler gets the next pair", {
  # Each row shows the pair it read: `y` and `?y=2`.
  shown <- list(path = ea_one_message(2L, "/y/edit", "?y=2", "/*/edit?"),
                query = ea_one_message(2L, "/a", "?y=2", "/a?"))
  for (name in names(ea_filler)) {
    d <- ea_diag(gsub("%s", "Foo", ea_filler[[name]], fixed = TRUE))
    expect_identical(d$code, c(ea_filler_today[[name]], ea_code),
                     label = name)
    expect_identical(d$message[d$code == ea_code], shown[[name]],
                     label = name)
  }
  # The pair after it, when `y` is matched too; a rule matching all three
  # silences the row.
  expect_identical(
    ea_diag("User-agent: *\nDisallow: /a$\nDisallow: /*x=\nDisallow: /*y=\n")$
      message,
    c(ea_wild_message, ea_one_message(2L, "/a", "?z=3"))
  )
  expect_identical(
    ea_codes("User-agent: *\nDisallow: /a$\nDisallow: /*=\n"), ea_wild
  )
  # A list shows each rule with its own pair.
  d <- ea_diag("User-agent: *\nDisallow: /a$\nDisallow: /b$\nDisallow: /a?x\n")
  expect_identical(d$message, c(ea_wild_message, ea_list_message(paste0(
    ea_blocks(2L, "/a", "?y=2"), " and ", ea_blocks(3L, "/b")
  ), ea_fix_list(c("/a?", "/b?"), 2:3))))
  # Each control writes its own filler for `*`.
  d <- ea_diag(paste0("User-agent: *\nDisallow: /*/a$\nDisallow: /*/b$\n",
                      "Disallow: /x/a\n"))
  expect_identical(d$message, c(ea_wild_message, ea_list_message(paste0(
    ea_blocks(2L, "/y/a", "?y=2"), " and ", ea_blocks(3L, "/x/b")
  ), ea_fix_list(c("/*/a?", "/*/b?"), 2:3))))
  expect_identical(end_anchor_controls(c("/*/a$", "*b$"), c("y", "z")),
                   c("/y/a", "/zb"))
  # Every backend decides each pair as the row says.
  for (backend in names(ea_engines)) {
    expect_identical(
      ea_decide(ea_filler$path, c("/y/edit", "/y/edit?y=2", "/x/edit"),
                backend),
      c(ea_blocked, "disallow"), label = backend
    )
    expect_identical(
      ea_decide(ea_filler$query, c("/a", "/a?y=2", "/a?x=1"), backend),
      c(ea_blocked, "disallow"), label = backend
    )
  }
})

# `n` crawlers named in one group of `n` candidates whose `x` and `y`
# witnesses another rule blocks, each crawler with a group of its own: the
# first pair reads every candidate within the budget, and the later pairs
# run short of it.
ea_classes3 <- function(n) {
  k <- seq_len(n)
  paste0(paste0("User-agent: bot", k, "\n", collapse = ""),
         paste0("Disallow: /d", k, "$\n", collapse = ""),
         "Disallow: /*x=\nDisallow: /*y=\n\n",
         paste0("User-agent: bot", k, "\nDisallow: /z", k, "\n",
                collapse = "\n"))
}

test_that("ROBO-nzcvlsvk: retries that run out of budget get the stop row", {
  groups <- ea_groups(ea_classes3(60L))
  found <- end_anchor_diagnostics(groups)
  # A candidate whose later pairs did not finish is not checked: no row,
  # and the stop row counts it.
  expect_identical(nrow(found), 0L)
  expect_identical(attr(found, "stopped"), ea_stopped(60L, 0L, "/d1$"))
  d <- ea_diag(ea_classes3(60L))
  expect_identical(sum(d$code == "rule_check_stopped"), 1L)
  expect_false(ea_code %in% d$code)
  # With room for every pair, the file reads whole: one row, no stop.
  found <- end_anchor_diagnostics(groups, budget = Inf)
  expect_identical(nrow(found), 1L)
  expect_null(attr(found, "stopped"))
  expect_match(found$message, "but not '/d1?z=3'", fixed = TRUE)
  # Rows stop at the first unfinished candidate: `/b$` passes on the first
  # pair, but `/a$` needs the second, which the budget cuts, so `/b$` is
  # counted skipped too and every candidate has a row or a count.
  groups <- ea_groups(paste0("User-agent: Foo\nDisallow: /a$\nDisallow: /b$\n",
                             "Disallow: /*a?x=\n"))
  for (budget in c(8, 12)) {
    found <- end_anchor_diagnostics(groups, budget = budget)
    expect_identical(attr(found, "stopped"), ea_stopped(2L, 0L, "/a$"))
    expect_identical(nrow(found), 0L)
  }
  found <- end_anchor_diagnostics(groups, budget = 13)
  expect_null(attr(found, "stopped"))
  expect_identical(found$message, ea_list_message(paste0(
    ea_blocks(2L, "/a", "?y=2"), " and ", ea_blocks(3L, "/b")
  ), ea_fix_list(c("/a?", "/b?"), 2:3)))
})

# ROBO-yhkaugan: the row names the line that closes the gap, and a pattern
# that ends in `?$` (it blocks only the empty query) joins the family.

ea_empty_message <- function(line, control, query = "x=1",
                             fix = control) {
  paste0(
    sprintf(paste0("The Disallow on line %d blocks only the URL with an ",
                   "empty query, '%s', but not '%s%s'."),
            line, control, control, query),
    " A '?' right before the final '$' matches only an empty query, so a ",
    "query with a value takes the URL out of the rule. The site may serve ",
    "the same page with a query.", ea_fix_one(fix)
  )
}

ea_fix_either <- paste0(" To block each path with every query, add the ",
                        "same pattern with '?' in place of the final '$' ",
                        "(without the '$' where '?$' ends it) to the group.")

test_that("ROBO-yhkaugan: a `?$` rule gets the row, its witness one `?`", {
  expect_identical(ea_diag(ea_body("query_end"))$message,
                   ea_empty_message(2L, "/x?"))
  expect_identical(ea_diag(ea_body("pdf_query_end"))$message,
                   ea_empty_message(2L, "/x.pdf?", fix = "/*.pdf?"))
  # A path of `/` and `*` alone: `/*?` would block every query on the site.
  expect_identical(ea_codes(ea_body("star_query_end")), character(0))
  # The next filler pair drops its `?` too.
  expect_identical(
    ea_diag("User-agent: *\nDisallow: /a?$\nDisallow: /*x=\n")$message,
    c(ea_wild_message, ea_empty_message(2L, "/a?", "y=2"))
  )
  # Listed with a `$` rule, each with its own line to add.
  d <- ea_diag("User-agent: *\nDisallow: /a$\nDisallow: /b?$\n")
  expect_identical(d$message, c(ea_wild_message, ea_list_message(
    paste0(ea_blocks(2L, "/a"), " and ", ea_blocks(3L, "/b?", "x=1")),
    ea_fix_list(c("/a?", "/b?"), 2:3)
  )))
  # Past the cap, the pattern once, with the `?$` case.
  d <- ea_diag(paste0("User-agent: *\n",
                      paste0("Disallow: /", letters[1:6], "$\n",
                             collapse = ""), "Disallow: /g?$\n"))
  expect_identical(d$message, c(ea_wild_message, ea_list_message(paste0(
    ea_blocks(2L, "/a"), ", ", ea_blocks(3L, "/b"), ", ", ea_blocks(4L, "/c"),
    ", ", ea_blocks(5L, "/d"), ", ", ea_blocks(6L, "/e"), " and 2 more"
  ), ea_fix_either)))
  # The stop row's value shows the `?$` witness.
  stop <- ea_stopped(1L, 0L, "/x?$")
  expect_match(slash_stop_message("end_anchor", stop),
               "blocks '/x?' but not '/x?x=1'", fixed = TRUE)
})

test_that("ROBO-yhkaugan: the line to add is the value as written", {
  # The key is always `Disallow`; the value keeps its written escapes and
  # loses the blanks and comment around it.
  d <- ea_diag("User-agent: *\ndisalow:   /c%2f$   # note\n")
  d <- d[d$code == ea_code, , drop = FALSE]
  expect_identical(d$message, ea_one_message(2L, "/c%2F", fix = "/c%2f?"))
  d <- ea_diag("User-agent: *\nDisallow: /a$ \t# note\n")
  expect_identical(d$message, c(ea_wild_message, ea_one_message(2L, "/a")))
  # A value led by `*` is written as it is.
  expect_match(ea_diag(ea_body("star_led"))$message[[2L]],
               "add 'Disallow: */edit?' to the group.", fixed = TRUE)
  # Bytes outside printable ASCII: the canonical value, valid UTF-8.
  for (byte in list(as.raw(0xe9), as.raw(c(0xc3, 0xa9)))) {
    body <- c(charToRaw("User-agent: *\nDisallow: /caf"), byte,
              charToRaw("$\n"))
    d <- ea_diag(body)
    escaped <- paste0("/caf", paste(sprintf("%%%02X", as.integer(byte)),
                                    collapse = ""))
    message <- d$message[d$code == ea_code]
    expect_identical(message, ea_one_message(2L, escaped))
    expect_true(validUTF8(message))
  }
  # A long value is elided as the control is (36 bytes, then "..."), and a
  # cut line would lose its `?`: the pattern in words instead.
  long <- strrep("ab", 30L)
  d <- ea_diag(sprintf("User-agent: *\nDisallow: /%s$\n", long))
  shown <- paste0("/", substr(long, 1L, 35L), "...")
  expect_identical(d$message, c(ea_wild_message, paste0(
    ea_one_message(2L, shown, fix = NA), ea_fix_pattern_one
  )))
  # At 40 bytes, the line is whole.
  d <- ea_diag(sprintf("User-agent: *\nDisallow: /%s$\n", strrep("a", 38L)))
  expect_identical(d$message, c(ea_wild_message,
                   ea_one_message(2L, paste0("/", strrep("a", 38L)))))
  # A `?$` rule past 40 bytes: the pattern without its `$`, and the witness
  # keeps its `?` in view.
  d <- ea_diag(paste0("User-agent: *\nDisallow: /", strrep("a", 50L), "?$\n"))
  shown <- paste0("/", strrep("a", 35L), "...")
  expect_identical(d$message, c(ea_wild_message, paste0(
    ea_empty_message(2L, shown, "?x=1", fix = NA),
    " To block the path with every query, add the same pattern without the ",
    "final '$' to the group."
  )))
  # Called without the written lines, the canonical value, which writes the
  # escape upper-case.
  groups <- ea_groups("User-agent: *\nDisallow: /c%2f$\n")
  expect_identical(end_anchor_diagnostics(groups)$message,
                   ea_one_message(2L, "/c%2F"))
  # The written value, when given, blanks trimmed.
  found <- end_anchor_diagnostics(groups, written = "disalow: \t/c%2f$ ")
  expect_identical(found$message, ea_one_message(2L, "/c%2F", fix = "/c%2f?"))
})

test_that("ROBO-yhkaugan: the line ends the check's text, before the notes", {
  # The crawler note follows it.
  expect_identical(ea_diag(ea_body("two_crawlers"))$message,
                   paste0(ea_one_message(3L, "/a"), ea_note("'Foo' and 'Bar'")))
  # A NUL elsewhere: the line, then the NUL note.
  nul <- c(charToRaw("User-agent: *\nDisallow: /a"), as.raw(0),
           charToRaw("zz\nDisallow: /b$\n"))
  d <- ea_diag(nul)
  expect_identical(d$message[[4L]], paste0(ea_one_message(3L, "/b"), ea_nul))
  # A NUL-cut rule in a list: the pattern once.
  nul <- c(charToRaw("User-agent: *\nDisallow: /a$"), as.raw(0),
           charToRaw("zz\nDisallow: /b$\n"))
  d <- ea_diag(nul)
  expect_identical(d$message[[4L]], paste0(ea_list_message(
    paste0(ea_blocks(2L, "/a"), " and ", ea_blocks(3L, "/b")), ea_fix_pattern
  ), ea_nul))
  # Every listed rule NUL-cut: no line at all.
  nul <- c(charToRaw("User-agent: *\nDisallow: /a$"), as.raw(0),
           charToRaw("zz\nDisallow: /b$"), as.raw(0), charToRaw("zz\n"))
  d <- ea_diag(nul)
  expect_identical(d$message[[length(d$message)]], paste0(ea_list_message(
    paste0(ea_blocks(2L, "/a"), " and ", ea_blocks(3L, "/b")), ""
  ), ea_nul))
})

# Review of bd66ea4: each finding's input, pinned.
test_that("ROBO-yhkaugan: an Allow that keeps the query open is named", {
  # The line to add would tie or lose to the Allow, so none is offered.
  expect_identical(ea_diag(ea_body("allow_open"))$message, paste0(
    ea_one_message(2L, "/x", fix = NA), ea_fix_open("/x?", 3L, "/x?")
  ))
  expect_identical(ea_diag(ea_body("allow_open_value"))$message, paste0(
    ea_one_message(2L, "/x", fix = NA), ea_fix_open("/x?x", 3L, "/x?")
  ))
  expect_identical(ea_diag(ea_body("allow_open_empty"))$message, paste0(
    ea_empty_message(2L, "/x?", fix = NA), ea_fix_open("/x?", 3L, "/x?")
  ))
  # Listed with a rule the line closes: the Allow, then that one's line,
  # which ends the text.
  d <- ea_diag("User-agent: *\nDisallow: /a$\nDisallow: /x$\nAllow: /x?\n")
  expect_identical(d$message, c(ea_wild_message, ea_list_message(
    paste0(ea_blocks(2L, "/a"), " and ", ea_blocks(3L, "/x")),
    paste0(ea_fix_open("/x?", 4L, "/x?", " for line 3"),
           " To block each path with every query, add 'Disallow: /a?' for ",
           "line 2 to the group.")
  )))
  # A shorter Allow loses to the line: the line is offered.
  expect_identical(
    ea_diag("User-agent: *\nDisallow: /x$\nAllow: /x\n")$message,
    c(ea_wild_message, ea_one_message(2L, "/x"))
  )
  # On Google's matcher, `Disallow: /x?` leaves the witness allowed under
  # each of the three groups.
  for (name in c("allow_open", "allow_open_value", "allow_open_empty")) {
    body <- paste0(ea_body(name, "Googlebot"), "Disallow: /x?\n")
    expect_identical(ea_decide(body, "/x?x=1", "google"), "allow",
                     label = name)
  }
})

test_that("ROBO-yhkaugan: a dot segment ended by `?` gets no row", {
  for (name in c("dot_query_end", "dot_dot_query_end")) {
    expect_identical(ea_codes(ea_body(name)), "rule_dot_segment",
                     label = name)
  }
})

test_that("ROBO-yhkaugan: the witness adds one `?` where the control has it", {
  # `Disallow: /a??` matches `/a??x=1`, not `/a?x=1`.
  expect_identical(ea_diag(ea_body("double_query"))$message,
                   ea_empty_message(2L, "/a?"))
  expect_identical(ea_decide(ea_fixtures$double_query$body,
                             c("/a?", "/a?x=1", "/a??x=1"), "google"),
                   c("disallow", "allow", "disallow"))
})

test_that("ROBO-yhkaugan: NUL-cut rules first, past the cap: the pattern", {
  body <- charToRaw("User-agent: *\n")
  for (l in letters[1:5]) {
    body <- c(body, charToRaw(sprintf("Disallow: /%s$", l)), as.raw(0),
              charToRaw("zz\n"))
  }
  body <- c(body, charToRaw("Disallow: /f$\nDisallow: /g$\n"))
  d <- ea_diag(body)
  expect_identical(d$message[d$code == ea_code], paste0(ea_list_message(
    paste0(ea_blocks(2L, "/a"), ", ", ea_blocks(3L, "/b"), ", ",
           ea_blocks(4L, "/c"), ", ", ea_blocks(5L, "/d"), ", ",
           ea_blocks(6L, "/e"), " and 2 more"), ea_fix_pattern
  ), ea_nul))
})

test_that("ROBO-yhkaugan: `/*/?$` is read, its line blocks `/x/` queries", {
  expect_identical(ea_diag(ea_body("slash_star_query_end"))$message,
                   ea_empty_message(2L, "/x/?", fix = "/*/?"))
  body <- "User-agent: Googlebot\nDisallow: /*/?$\nDisallow: /*/?\n"
  expect_identical(ea_decide(body, c("/a/?x=1", "/a?x=1", "/?x=1"), "google"),
                   c("disallow", "allow", "allow"))
  for (name in c("star_query_end", "bare_star_query_end", "stars_query_end")) {
    codes <- ea_codes(ea_body(name))
    expect_false(ea_code %in% codes, label = name)
  }
})

test_that("ROBO-yhkaugan: a line serving several rules is named once", {
  d <- ea_diag("User-agent: *\nDisallow: /a$\nDisallow: /a?$\n")
  expect_identical(d$message, c(ea_wild_message, ea_list_message(
    paste0(ea_blocks(2L, "/a"), " and ", ea_blocks(3L, "/a?", "x=1")),
    paste0(" To block each path with every query, add 'Disallow: /a?' for ",
           "lines 2 and 3 to the group.")
  )))
  d <- ea_diag(paste0("User-agent: *\nDisallow: /a$\nDisallow: /b$\n",
                      "Disallow: /a?$\n"))
  expect_identical(d$code, c(ea_wild, ea_code))
  expect_match(d$message[[2L]],
               paste0("add 'Disallow: /a?' for lines 2 and 4 and ",
                      "'Disallow: /b?' for line 3 to the group."),
               fixed = TRUE)
})

test_that("ROBO-yhkaugan: a list of `?$` rules only says the empty query", {
  d <- ea_diag("User-agent: *\nDisallow: /a?$\nDisallow: /b?$\n")
  expect_identical(d$message, c(ea_wild_message, paste0(
    "These Disallows block only the URL with an empty query: ",
    ea_blocks(2L, "/a?", "x=1"), " and ", ea_blocks(3L, "/b?", "x=1"), ".",
    " A '?' right before the final '$' matches only an empty query, so a ",
    "query with a value takes the URL out of each rule. The site may serve ",
    "the same page with a query.", ea_fix_list(c("/a?", "/b?"), 2:3)
  )))
})

# Each line to add and the rule lines it serves, read off a row's text: the
# lines the "add ..." sentence names, one row per (line, rule line); with
# `would`, the lines the open-Allow sentences name instead.
ea_fix_of <- function(message, would = FALSE) {
  one <- suppressWarnings(as.integer(
    sub("^The Disallow on line ([0-9]+) .*$", "\\1", message)
  ))
  pattern <- if (would) {
    "open( for line [0-9]+)?, so a 'Disallow: [^']*' would not block it"
  } else {
    "(?<!so a )'Disallow: [^']*'( for lines? [0-9]+((, | and )[0-9]+)*)?"
  }
  m <- regmatches(message, gregexpr(pattern, message, perl = TRUE))[[1L]]
  fix <- sub("^[^']*'Disallow: ([^']*)'.*$", "\\1", m)
  lines <- lapply(m, function(x) {
    if (!grepl("for line", x, fixed = TRUE)) {
      return(one)
    }
    x <- sub("^.* for lines? ([0-9, and]+).*$", "\\1", x)
    as.integer(strsplit(sub(",? *$", "", x), ", | and ")[[1L]])
  })
  data.frame(fix = rep(fix, lengths(lines)),
             line = as.integer(unlist(lines)), stringsAsFactors = FALSE)
}

# The lines, controls and witnesses a row's text shows.
ea_pairs_of <- function(message) {
  m <- regmatches(message, gregexpr(
    paste0("line [0-9]+ blocks (only the URL with an empty query, )?",
           "'[^']*',? but not '[^']*'"),
    message
  ))[[1L]]
  list(line = as.integer(sub("^line ([0-9]+) .*$", "\\1", m)),
       control = sub("^[^']*'([^']*)'.*$", "\\1", m),
       witness = sub("^.* but not '([^']*)'$", "\\1", m))
}

# `body` with each line in `fix` added once, after the first rule line it
# serves; its "added" attribute holds the added lines' numbers.
ea_add_lines <- function(body, fix) {
  fix <- fix[order(fix$line), , drop = FALSE]
  fix <- fix[!duplicated(fix$fix), , drop = FALSE]
  lines <- strsplit(body, "\n", fixed = TRUE)[[1L]]
  for (k in order(fix$line, decreasing = TRUE)) {
    lines <- append(lines, paste0("Disallow: ", fix$fix[[k]]),
                    after = fix$line[[k]])
  }
  structure(paste0(paste(lines, collapse = "\n"), "\n"),
            added = fix$line + seq_along(fix$line))
}

# Lines `line` of a body ea_add_lines() returned, as `body`'s line numbers.
ea_line_back <- function(line, after) {
  added <- attr(after, "added")
  line - vapply(line, function(l) sum(added < l), 0L)
}

# Whether Google's matcher matches each `url` with any of the patterns
# `fix`.
ea_matches <- function(fix, url) {
  if (length(url) == 0L) {
    return(logical())
  }
  body <- paste0("User-agent: *\n",
                 paste0("Disallow: ", unique(fix), "\n", collapse = ""))
  robots_evaluate_text_v1(body, url, "Googlebot", "google", "google")$
    results$url_decision == "disallow"
}

# The fixtures the oracle reads: a row each, every line named, or an Allow
# that keeps a rule's query open named instead.
ea_oracle_bodies <- c(
  lapply(c("positive", "one", "home", "star_led", "slash_end",
           "escaped_dollar", "two_crawlers", "shorter_allow", "dup", "lower",
           "query_end", "pdf_query_end", "slash_star_query_end",
           "double_query", "allow_open", "allow_open_value",
           "allow_open_empty"), ea_body),
  list(
    ticket = paste0("User-agent: Foo\nDisallow: /video/$\n",
                    "Disallow: /*.pdf$\nDisallow: /*index.php$\n"),
    mixed = "User-agent: Foo\nDisallow: /a$\nDisallow: /b/*?$\n",
    comment = "User-agent: Foo\nDisallow: /a$ # note\n",
    filler = "User-agent: Foo\nDisallow: /a$\nDisallow: /*x=\n",
    shared = "User-agent: Foo\nDisallow: /a$\nDisallow: /a?$\n",
    query_allow = paste0("User-agent: Foo\nDisallow: /a$\nDisallow: /x$\n",
                         "Allow: /x?\n")
  )
)

test_that("ROBO-yhkaugan: each line added closes the gap and nothing else", {
  skip_on_cran()
  for (body in ea_oracle_bodies) {
    d <- ea_diag(body)
    message <- d$message[d$code == ea_code]
    expect_length(message, 1L)
    fix <- ea_fix_of(message)
    open <- ea_fix_of(message, would = TRUE)
    pairs <- ea_pairs_of(message)
    # Each rule the row shows gets a line to add or an Allow named.
    expect_setequal(c(fix$line, open$line), pairs$line)
    expect_length(intersect(fix$line, open$line), 0L)
    k <- pairs$line %in% fix$line
    witness <- paste0("https://example.com", pairs$witness[k])
    control <- paste0("https://example.com", pairs$control)
    kept <- paste0("https://example.com", pairs$witness[!k])
    if (nrow(fix) > 0L) {
      after <- ea_add_lines(body, fix)
      bad <- rewrite_oracle(
        body, after, engines = "google",
        urls = unique(c(rw_urls(body), rw_urls(after), witness, control,
                        kept)),
        expect_change = function(engine, token, url) ea_matches(fix$fix, url)
      )
      expect_identical(nrow(bad), 0L, label = body)
      changed <- attr(bad, "changed")
      foo <- changed[changed$token == "Foo", , drop = FALSE]
      # Every witness of a rule with a line is now disallowed, and only URLs
      # with a query change.
      expect_true(all(witness %in% foo$url), label = body)
      expect_true(all(foo$after == "disallow"), label = body)
      expect_true(all(grepl("?", changed$url, fixed = TRUE)), label = body)
      expect_false(any(control %in% changed$url), label = body)
      # Those rules are no longer reported.
      left <- ea_diag(after)
      left <- ea_pairs_of(paste(left$message[left$code == ea_code],
                                collapse = " "))
      expect_length(intersect(ea_line_back(left$line, after), fix$line), 0L)
    }
    # The line an open-Allow sentence names, added, leaves the witness
    # allowed, as the sentence says.
    if (nrow(open) > 0L) {
      after <- ea_add_lines(body, open)
      expect_identical(
        robots_evaluate_text_v1(after, kept, "Foo", "google", "google")$
          results$url_decision,
        rep("allow", length(kept)), label = body
      )
    }
  }
})

test_that("ROBO-yhkaugan: past the cap, the pattern closes every gap", {
  skip_on_cran()
  body <- ea_body("seven")
  fix <- data.frame(fix = paste0("/", letters[1:7], "?"), line = 2:8,
                    stringsAsFactors = FALSE)
  witness <- paste0("https://example.com/", letters[1:7], "?x=1")
  after <- ea_add_lines(body, fix)
  bad <- rewrite_oracle(
    body, after, engines = "google",
    urls = unique(c(rw_urls(body), witness)),
    expect_change = function(engine, token, url) grepl("?", url, fixed = TRUE)
  )
  expect_identical(nrow(bad), 0L)
  changed <- attr(bad, "changed")
  expect_true(all(witness %in% changed$url[changed$token == "Foo"]))
  expect_false(ea_code %in% ea_codes(after))
})

# Review of 1cf24bc: each finding's input, pinned.
ea_two_crawlers_allow <- paste0("User-agent: %s\nUser-agent: Bar\n",
                                "Disallow: /x$\nUser-agent: Bar\n",
                                "Allow: /x?\n")

# An open-Allow sentence narrowed to the crawlers `who`.
ea_bar <- function(sentence, who = "'Bar'") {
  sub("[.]$", paste0(" for ", who, "."), sentence)
}

test_that("ROBO-yhkaugan: an Allow one crawler reads keeps the line", {
  # Only 'Bar' reads the Allow: the line closes the gap for 'Foo'. The
  # sentence naming 'Bar' comes before the line, so the crawler note that
  # follows the line reads on from the line, which 'Foo' gets, not from the
  # clause naming 'Bar' (review of ad288fc).
  d <- ea_diag(sprintf(ea_two_crawlers_allow, "Foo"))
  expect_identical(
    d$message[d$code == ea_code],
    paste0(ea_one_message(3L, "/x", fix = NA),
           ea_bar(ea_fix_open("/x?", 5L, "/x?")), ea_fix_one("/x?"),
           ea_note("'Foo' and 'Bar'"))
  )
})

test_that("ROBO-yhkaugan: the line an Allow leaves open, on every backend", {
  skip_on_cran()
  body <- sprintf(ea_two_crawlers_allow, "Foo")
  after <- sub("Disallow: /x$\n", "Disallow: /x$\nDisallow: /x?\n", body,
               fixed = TRUE)
  witness <- "https://example.com/x?x=1"
  bad <- rewrite_oracle(
    body, after, tokens = c("Foo", "Bar"),
    urls = unique(c(rw_urls(body), rw_urls(after), witness)),
    expect_change = function(engine, token, url) {
      token == "Foo" & ea_matches("/x?", url)
    }
  )
  expect_identical(nrow(bad), 0L)
  changed <- attr(bad, "changed")
  # 'Foo' gets the witness disallowed on Google, Bing and Yandex; 'Bar'
  # keeps it allowed on Google's matcher.
  foo <- changed[changed$token == "Foo" & changed$url == witness, ,
                 drop = FALSE]
  expect_setequal(foo$engine, c("google", "bing", "yandex"))
  expect_true(all(foo$after == "disallow"))
  expect_identical(
    robots_evaluate_text_v1(after, witness, "Bar", "google", "google")$
      results$url_decision, "allow"
  )
})

test_that("ROBO-yhkaugan: Google's cut-token merge reads the Allow", {
  # `Foo/1.0` alone has no Allow; Google merges it with `Foo`, which has.
  d <- ea_diag(paste0("User-agent: Foo/1.0\nDisallow: /x$\n",
                      "User-agent: Foo\nAllow: /x?\n"))
  expect_identical(d$message[d$code == ea_code], paste0(
    ea_one_message(2L, "/x", fix = NA), ea_fix_open("/x?", 4L, "/x?")
  ))
  # The merges' deciders differ: the whole-value merge's is named.
  d <- ea_diag(paste0("User-agent: Foo/1.0\nDisallow: /x$\nAllow: /x?\n",
                      "User-agent: Foo\nAllow: /x?x\n"))
  expect_identical(d$message[d$code == ea_code], paste0(
    ea_one_message(2L, "/x", fix = NA), ea_fix_open("/x?", 3L, "/x?")
  ))
})

test_that("ROBO-yhkaugan: a NUL-cut rule's Allow is not read", {
  d <- ea_diag(c(charToRaw("User-agent: *\nDisallow: /x$"), as.raw(0),
                 charToRaw("zz\nAllow: /x?\n")))
  expect_identical(d$message[d$code == ea_code],
                   paste0(ea_one_message(2L, "/x", fix = NA), ea_nul))
  # A NUL-cut `?$` rule gives no `?$` words to the pattern sentence.
  d <- ea_diag(c(charToRaw("User-agent: *\nDisallow: /a?$"), as.raw(0),
                 charToRaw("zz\nDisallow: /b$\n")))
  expect_identical(d$message[d$code == ea_code], paste0(ea_list_message(
    paste0(ea_blocks(2L, "/a?", "x=1"), " and ", ea_blocks(3L, "/b")),
    ea_fix_pattern
  ), ea_nul))
})

test_that("ROBO-yhkaugan: a long line an Allow keeps open is in words", {
  long <- strrep("ab", 30L)
  d <- ea_diag(sprintf("User-agent: *\nDisallow: /%s$\nAllow: /%s?\n", long,
                       long))
  shown <- paste0("/", substr(long, 1L, 35L), "...")
  expect_identical(d$message, c(ea_wild_message, paste0(
    ea_one_message(2L, shown, fix = NA),
    sprintf(paste0(" 'Allow: %s' on line 3 keeps the query open, so the same ",
                   "pattern with '?' in place of the final '$' would not ",
                   "block it."), shown)
  )))
})

test_that("ROBO-yhkaugan: `?$` on a path of `/` and `*` alone gets no row", {
  for (value in c("*/*?$", "**/*?$", "*/?$")) {
    expect_false(ea_code %in% ea_codes(sprintf(ea_one(value), "*")),
                 label = value)
  }
  expect_identical(ea_diag(sprintf(ea_one("/?$"), "*"))$message,
                   c(ea_wild_message, ea_empty_message(2L, "/?")))
})

test_that("ROBO-yhkaugan: the pattern sentence names the rules kept open", {
  # Past the cap, the open rule is not listed: its line is named.
  d <- ea_diag(paste0("User-agent: *\n",
                      paste0("Disallow: /", letters[1:5], "$\n",
                             collapse = ""),
                      "Disallow: /x$\nAllow: /x?\n"))
  expect_identical(d$message, c(ea_wild_message, ea_list_message(paste0(
    ea_blocks(2L, "/a"), ", ", ea_blocks(3L, "/b"), ", ", ea_blocks(4L, "/c"),
    ", ", ea_blocks(5L, "/d"), ", ", ea_blocks(6L, "/e"), " and 1 more"
  ), sub("[.]$", ", except for line 7, where an Allow keeps the query open.",
         ea_fix_pattern))))
  # A long rule and an open one: the pattern, but not for the open one.
  long <- strrep("ab", 30L)
  d <- ea_diag(sprintf(paste0("User-agent: *\nDisallow: /%s$\n",
                              "Disallow: /x$\nAllow: /x?\n"), long))
  expect_identical(d$message, c(ea_wild_message, ea_list_message(
    paste0(ea_blocks(2L, paste0("/", substr(long, 1L, 35L), "...")), " and ",
           ea_blocks(3L, "/x")),
    paste0(ea_fix_open("/x?", 4L, "/x?", " for line 3"),
           sub("[.]$", paste0(", except for line 3, where an Allow keeps ",
                              "the query open."), ea_fix_pattern))
  )))
})

# Review of ad288fc: each finding's input, pinned.
ea_long <- strrep("ab", 30L)
ea_long_shown <- paste0("/", substr(ea_long, 1L, 35L), "...")

# The first five rules `/a$`, `/b$`, ... from line `first` on, listed, then
# a count of `more`.
ea_listed_letters <- function(first, more) {
  paste0(toString(vapply(first + 0:4, function(l) {
    ea_blocks(l, paste0("/", letters[[l - first + 1L]]))
  }, "")), " and ", more, " more")
}

# Rows whose rules some crawlers still need closed: 'Bar' reads an Allow
# for each rule `open`, 'Foo' does not. `fix` holds every rule's line.
ea_partial <- list(
  seven = list(
    body = paste0("User-agent: Foo\nUser-agent: Bar\n",
                  paste0("Disallow: /", letters[1:7], "$\n", collapse = ""),
                  "User-agent: Bar\n",
                  paste0("Allow: /", letters[1:7], "?\n", collapse = "")),
    fix = data.frame(fix = paste0("/", letters[1:7], "?"), line = 3:9,
                     stringsAsFactors = FALSE),
    open = 3:9
  ),
  long = list(
    body = sprintf(paste0("User-agent: Foo\nUser-agent: Bar\n",
                          "Disallow: /%s$\nDisallow: /x$\nUser-agent: Bar\n",
                          "Allow: /x?\nAllow: /%s?\n"), ea_long, ea_long),
    fix = data.frame(fix = c(paste0("/", ea_long, "?"), "/x?"), line = 3:4,
                     stringsAsFactors = FALSE),
    open = 3:4
  ),
  unlisted = list(
    body = paste0("User-agent: Foo\nUser-agent: Bar\n",
                  paste0("Disallow: /", letters[1:5], "$\n", collapse = ""),
                  "Disallow: /x$\nUser-agent: Bar\nAllow: /x?\n"),
    fix = data.frame(fix = c(paste0("/", letters[1:5], "?"), "/x?"),
                     line = 3:8, stringsAsFactors = FALSE),
    open = 8L
  )
)

test_that("ROBO-yhkaugan: a line only some crawlers' Allow keeps is offered", {
  m <- function(name) {
    d <- ea_diag(ea_partial[[name]]$body)
    d$message[d$code == ea_code]
  }
  note <- ea_note("'Foo' and 'Bar'")
  # Seven rules, each kept open for 'Bar' alone: no rule is left out of the
  # pattern; past five, the rest are counted.
  expect_identical(m("seven"), paste0(ea_list_message(
    ea_listed_letters(3L, 2L),
    paste0(paste(vapply(3:7, function(l) {
      f <- paste0("/", letters[[l - 2L]], "?")
      ea_bar(ea_fix_open(f, l + 8L, f, sprintf(" for line %d", l)))
    }, ""), collapse = ""),
    " For 2 more lines, an Allow keeps the query open for some crawlers.",
    ea_fix_pattern)
  ), note))
  # A long rule and `/x$`, each with its Allow for 'Bar'.
  expect_identical(m("long"), paste0(ea_list_message(
    paste0(ea_blocks(3L, ea_long_shown), " and ", ea_blocks(4L, "/x")),
    paste0(ea_bar(sprintf(paste0(
      " 'Allow: %s' on line 7 keeps the query open for line 3, so the same ",
      "pattern with '?' in place of the final '$' would not block it."
    ), ea_long_shown)),
    ea_bar(ea_fix_open("/x?", 6L, "/x?", " for line 4")), ea_fix_pattern)
  ), note))
  # Past the cap, the unlisted `/x$` keeps its line and gets its sentence.
  expect_identical(m("unlisted"), paste0(ea_list_message(
    ea_listed_letters(3L, 1L),
    paste0(ea_bar(ea_fix_open("/x?", 10L, "/x?", " for line 8")),
           ea_fix_pattern)
  ), note))
})

test_that("ROBO-yhkaugan: those lines close the gap for 'Foo' everywhere", {
  skip_on_cran()
  for (name in names(ea_partial)) {
    x <- ea_partial[[name]]
    after <- ea_add_lines(x$body, x$fix)
    witness <- paste0("https://example.com", sub("[?]$", "?x=1", x$fix$fix))
    bad <- rewrite_oracle(
      x$body, after, tokens = c("Foo", "Bar"),
      urls = unique(c(rw_urls(x$body), rw_urls(after), witness)),
      # 'Bar' gets only the lines no Allow of its keeps open.
      expect_change = function(engine, token, url) {
        shut <- x$fix$fix[!x$fix$line %in% x$open]
        (token == "Foo" & ea_matches(x$fix$fix, url)) |
          (token == "Bar" & ea_matches(shut, url))
      }
    )
    expect_identical(nrow(bad), 0L, label = name)
    changed <- attr(bad, "changed")
    # 'Foo' gets every witness disallowed on Google, Bing and Yandex.
    for (engine in c("google", "bing", "yandex")) {
      foo <- changed[changed$token == "Foo" & changed$engine == engine, ,
                     drop = FALSE]
      expect_true(all(witness %in% foo$url[foo$after == "disallow"]),
                  label = paste(name, engine))
    }
    # 'Bar' keeps the witnesses of the rules its Allows keep open.
    open <- witness[x$fix$line %in% x$open]
    expect_identical(
      robots_evaluate_text_v1(after, open, "Bar", "google", "google")$
        results$url_decision, rep("allow", length(open)), label = name
    )
  }
})

ea_three_allows <- paste0("User-agent: Foo\nUser-agent: Bar\nUser-agent: Baz\n",
                          "Disallow: /x$\nUser-agent: Bar\nAllow: /x?\n",
                          "User-agent: Baz\nAllow: /x?x\n")

test_that("ROBO-yhkaugan: each Allow names the crawlers it keeps open", {
  d <- ea_diag(ea_three_allows)
  expect_identical(d$message[d$code == ea_code], paste0(
    ea_one_message(4L, "/x", fix = NA),
    ea_bar(ea_fix_open("/x?", 6L, "/x?")),
    ea_bar(ea_fix_open("/x?x", 8L, "/x?"), "'Baz'"),
    ea_fix_one("/x?"), ea_note("'Foo', 'Bar' and 'Baz'")
  ))
  skip_on_cran()
  after <- sub("Disallow: /x$\n", "Disallow: /x$\nDisallow: /x?\n",
               ea_three_allows, fixed = TRUE)
  witness <- "https://example.com/x?x=1"
  expect_identical(
    vapply(c("Foo", "Bar", "Baz"), function(token) {
      robots_evaluate_text_v1(after, witness, token, "google", "google")$
        results$url_decision
    }, "", USE.NAMES = FALSE),
    c("disallow", "allow", "allow")
  )
})

test_that("ROBO-yhkaugan: crawlers are named as the classes read them", {
  # A `*` line in the group reads the Allow: it is named.
  d <- ea_diag(paste0("User-agent: Foo\nUser-agent: *\nDisallow: /x$\n",
                      "User-agent: *\nAllow: /x?\n"))
  expect_identical(d$message[d$code == ea_code], paste0(
    ea_one_message(3L, "/x", fix = NA), ea_bar(ea_fix_open("/x?", 5L, "/x?"),
                                               "'*'"),
    ea_fix_one("/x?"), ea_note("'Foo' and '*'")
  ))
  # A `*` line in the group does not read it: the line is offered for it.
  d <- ea_diag(paste0("User-agent: *\nUser-agent: Bar\nDisallow: /x$\n",
                      "User-agent: Bar\nAllow: /x?\n"))
  expect_identical(d$message[d$code == ea_code], paste0(
    ea_one_message(3L, "/x", fix = NA), ea_bar(ea_fix_open("/x?", 5L, "/x?")),
    ea_fix_one("/x?"), ea_note("'*' and 'Bar'")
  ))
  # The crawler that reads it runs on into a directive key: no name.
  d <- ea_diag(paste0("User-agent: Foo\nUser-agent: BarDisallow: /y\n",
                      "Disallow: /x$\nUser-agent: BarDisallow: /y\n",
                      "Allow: /x?\n"))
  expect_identical(d$message[d$code == ea_code], paste0(
    ea_one_message(3L, "/x", fix = NA),
    ea_bar(ea_fix_open("/x?", 5L, "/x?"), "some of the group's crawlers"),
    ea_fix_one("/x?")
  ))
  # Names that differ only in ASCII case count once, as first written.
  d <- ea_diag(paste0("User-agent: Foo\nUser-agent: Bar\nUser-agent: bar\n",
                      "Disallow: /x$\nUser-agent: Bar\nAllow: /x?\n"))
  expect_identical(d$message[d$code == ea_code], paste0(
    ea_one_message(4L, "/x", fix = NA), ea_bar(ea_fix_open("/x?", 6L, "/x?")),
    ea_fix_one("/x?"), ea_note("'Foo' and 'Bar'")
  ))
})

test_that("ROBO-yhkaugan: past five open lines, the pattern counts the rest", {
  d <- ea_diag(paste0("User-agent: *\n",
                      paste0("Disallow: /", letters[1:7], "$\n",
                             collapse = ""),
                      "Disallow: /z$\n",
                      paste0("Allow: /", letters[1:7], "?\n", collapse = "")))
  expect_identical(d$message, c(ea_wild_message, ea_list_message(
    ea_listed_letters(2L, 3L),
    paste0(paste(vapply(2:6, function(l) {
      f <- paste0("/", letters[[l - 1L]], "?")
      ea_fix_open(f, l + 8L, f, sprintf(" for line %d", l))
    }, ""), collapse = ""),
    sub("[.]$", paste0(", except for lines 2, 3, 4, 5, 6 and 2 more, where ",
                       "an Allow keeps the query open."), ea_fix_pattern))
  )))
})

# One group of `n` crawlers and `n` rules, each kept open by its Allow.
ea_wide <- function(n) {
  paste0(paste0("User-agent: bot", seq_len(n), "\n", collapse = ""),
         paste0("Disallow: /p", seq_len(n), "$\n", collapse = ""),
         paste0("Allow: /p", seq_len(n), "?\n", collapse = ""))
}

test_that("ROBO-yhkaugan: reading the Allows is linear in crawlers + rules", {
  skip_on_cran()
  expect_identical(nrow(end_anchor_diagnostics(ea_groups(ea_wide(20L)))), 1L)
  skip_timing_tier()
  small <- ea_time_check(ea_wide(150L))
  large <- ea_time_check(ea_wide(600L))
  expect_lt(large, 8 * max(small, 0.05))
})

test_that("ROBO-yhkaugan: each body's rules are counted from its start", {
  # Rows of 2, 0, 3, 0 and 1 rules: a row with none has no start.
  expect_identical(end_anchor_body_rules(c(1L, NA, 3L, NA, 6L), 6L),
                   c(2L, 0L, 3L, 0L, 1L))
  expect_identical(end_anchor_body_rules(c(NA, NA), 0L), c(0L, 0L))
  expect_identical(end_anchor_body_rules(integer(), 0L), integer())
})

# Sets LC_CTYPE and LC_COLLATE to `locale` until `env` exits, or skips.
ea_local_locale <- function(locale, env = parent.frame()) {
  for (category in c("LC_CTYPE", "LC_COLLATE")) {
    old <- Sys.getlocale(category)
    do.call(base::on.exit,
            list(bquote(Sys.setlocale(.(category), .(old))), TRUE, FALSE),
            envir = env)
    if (!nzchar(suppressWarnings(Sys.setlocale(category, locale)))) {
      testthat::skip(sprintf("locale %s is not installed", locale))
    }
  }
}

for (locale in c("C", "tr_TR.UTF-8")) {
  test_that(paste("ROBO-yhkaugan: edge inputs under", locale), {
    ea_local_locale(locale)
    # A dotted or dotless I keeps its case in the line to add.
    expect_identical(ea_diag("User-agent: *\nDisallow: /I$\n")$message,
                     c(ea_wild_message, ea_one_message(2L, "/I")))
    expect_identical(ea_diag("User-agent: *\nDisallow: /i?$\n")$message,
                     c(ea_wild_message, ea_empty_message(2L, "/i?")))
    d <- ea_diag(c(charToRaw("User-agent: *\nDisallow: /İ"),
                   as.raw(0xe9), charToRaw("?$\n")))
    expect_identical(d$message[d$code == ea_code],
                     ea_empty_message(2L, "/%C4%B0%E9?"))
    expect_true(all(validUTF8(d$message)))
  })
}
