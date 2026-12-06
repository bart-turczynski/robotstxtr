# ROBO-ndiuemji: a target oracle for six older notes whose advice changes
# decisions on purpose. Each note's advice is applied as the message words
# it (rewrite_oracle(), helper-rewrite-oracle.R), and the changes on the
# package's google, bing and yandex backends must be the ones the advice
# states, and no other: `expect_change` names those that may change, and the
# "changed" attribute must hold the ones that must. Agreement shows
# consistency with this package's backends only. Since robotstxtyandex
# 0.3.0 the yandex backend ends a stacked User-agent run at any line that is
# not User-agent, as Yandex's tester ends it at a blank, comment or directive
# line with a colon (Y5 and the ydx-sgb captures,
# design/engine-disagreements.md class 1; ROBO-akmpmvht), so the yandex leg
# now reads what the messages say Yandex does. Every body is synthetic.

skip_slow_tier() # ROBO-vtckabwd: helper-slow-tier.R

nd_lines <- function(...) paste0(paste(c(...), collapse = "\n"), "\n")

nd_rows <- function(body, code) {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == code, , drop = FALSE]
}

# Line `n`'s own line end, LF when it has none.
nd_end <- function(chunk) {
  end <- regmatches(chunk, regexpr("(\r\n|\r|\n)$", chunk, useBytes = TRUE))
  if (length(end) == 0L) "\n" else end
}

# A body's lines (rw_chunks()) with line `n` replaced by `new`, each new line
# taking line `n`'s line end. No new lines deletes line `n`. A byte-order
# mark on line 1 stays at byte 0 (rw_mark()).
nd_replace <- function(body, n, new) {
  mark <- rw_mark(body)
  chunks <- rw_chunks(rw_drop(body, nchar(mark, "bytes")))
  end <- nd_end(chunks[[n]])
  chunks[[n]] <- if (length(new) == 0L) "" else paste0(new, end, collapse = "")
  paste0(mark, paste(chunks, collapse = ""))
}

nd_text <- function(body, n) {
  mark <- rw_mark(body)
  chunks <- rw_chunks(rw_drop(body, nchar(mark, "bytes")))
  sub("(\r\n|\r|\n)$", "", chunks[[n]], useBytes = TRUE)
}

# `new` lines inserted before line `n` (after it with `after = TRUE`).
nd_insert <- function(body, n, new, after = FALSE) {
  old <- nd_text(body, n)
  nd_replace(body, n, if (after) c(old, new) else c(new, old))
}

# Lines `ns` deleted, in one pass.
nd_delete <- function(body, ns) {
  mark <- rw_mark(body)
  chunks <- rw_chunks(rw_drop(body, nchar(mark, "bytes")))
  paste0(mark, paste(chunks[-ns], collapse = ""))
}

# Lines `ns` moved to the end of the body, each with its own line end.
nd_move_to_end <- function(body, ns) {
  mark <- rw_mark(body)
  chunks <- rw_chunks(rw_drop(body, nchar(mark, "bytes")))
  last <- chunks[[length(chunks)]]
  if (!grepl("(\r\n|\r|\n)$", last, useBytes = TRUE)) {
    chunks[[length(chunks)]] <- paste0(last, "\n")
  }
  moved <- vapply(chunks[ns], function(x) {
    if (grepl("(\r\n|\r|\n)$", x, useBytes = TRUE)) x else paste0(x, "\n")
  }, "")
  paste0(mark, paste(c(chunks[-ns], moved), collapse = ""))
}

# Each line's Google reading: key kind and group (a group starts at a
# User-agent line after a rule line, or at the first one; 0 before it).
nd_layout <- function(body) {
  mark <- rw_mark(body)
  chunks <- rw_chunks(rw_drop(body, nchar(mark, "bytes")))
  s <- rw_split(chunks, first = FALSE)
  agent <- rw_is_agent(s$key)
  rule <- rw_is_rule(s$key)
  group <- integer(length(chunks))
  g <- 0L
  after_rule <- TRUE
  for (k in seq_along(chunks)) {
    if (agent[[k]] && after_rule) g <- g + 1L
    if (agent[[k]]) after_rule <- FALSE
    if (rule[[k]]) after_rule <- TRUE
    group[[k]] <- g
  }
  token <- ifelse(agent, sub("^([A-Za-z_-]*).*$", "\\1", s$value,
                             useBytes = TRUE), NA_character_)
  star <- agent & grepl("^\\*", s$value, useBytes = TRUE)
  list(agent = agent, rule = rule, group = group, token = token, star = star,
       key = s$key)
}

# The oracle's tokens that a list of names covers: each name's token, and
# for `*` every token the body names on no User-agent line.
nd_covered <- function(body, names, tokens = rw_tokens(body)) {
  lay <- nd_layout(body)
  named <- ascii_lower(lay$token[lay$agent & !lay$star & nzchar(lay$token)])
  out <- tokens[ascii_lower(tokens) %in% ascii_lower(names)]
  if ("*" %in% names) {
    out <- c(out, tokens[!ascii_lower(tokens) %in% named])
  }
  unique(out)
}

# `expect_change` for the tokens `tokens` on `engines`.
nd_only <- function(tokens, engines = c("google", "bing", "yandex")) {
  force(tokens)
  function(engine, token, url) engine %in% engines & token %in% tokens
}

# Decisions on `engine` of `body`, for `tokens` and `urls`, reading each
# token under the backend's own token as the oracle does (rw_rename()).
nd_read <- function(body, engine, tokens, urls) {
  unlist(lapply(tokens, function(t) {
    if (is.na(rw_selector[engine])) {
      return(robots_evaluate_text_v1(body, urls, t, engine, engine)$results$
               url_decision)
    }
    sel <- rw_selector[[engine]]
    robots_evaluate_text_v1(rw_rename(body, t, sel), urls, sel, engine,
                            engine)$results$url_decision
  }))
}

nd_changed <- function(found) attr(found, "changed")

# The tokens of the changed rows on `engine`.
nd_changed_on <- function(found, engine) {
  ch <- nd_changed(found)
  unique(ch$token[ch$engine == engine])
}

# The names a message's earlier agents give, by the text the note uses.
nd_int <- function(message, pattern) {
  hit <- regmatches(message, regexec(pattern, message))[[1L]]
  if (length(hit) < 2L) NA_integer_ else as.integer(hit[[2L]])
}

# ---------------------------------------------------------------------------
# 1. user_agent_joined_across_blank: "If both are meant to share these
# rules, remove the blank or comment lines; if not, give X its own rules
# before line N." Google and Bing read one group already, so removing the
# lines keeps every decision there; giving the earlier crawlers their own
# rules changes their decisions only. The message's Yandex sentence
# (Y5: Yandex ends the group at the blank or comment line) says removing the
# lines hands those crawlers the rules on Yandex, and the yandex backend
# reads that change (ROBO-akmpmvht).

bl_code <- "user_agent_joined_across_blank"

# The earlier agents' names and lines, and the joined line.
bl_parts <- function(message) {
  hit <- regmatches(message, gregexpr("`User-agent: ([^`]*)` \\(line [0-9]+\\)",
                                      message))[[1L]]
  names <- sub("^`User-agent: ([^`]*)`.*$", "\\1", hit)
  lines <- as.integer(sub("^.*\\(line ([0-9]+)\\)$", "\\1", hit))
  list(cur = lines[[1L]], names = names[-1L], lines = lines[-1L])
}

# Remove every blank or comment line between the earlier agents and line N.
bl_share <- function(body, message) {
  p <- bl_parts(message)
  lay <- nd_layout(body)
  span <- seq.int(min(p$lines) + 1L, p$cur - 1L)
  nd_delete(body, span[is.na(lay$key[span])])
}

# Give the earlier crawlers rules of their own before line N.
bl_own <- function(body, message) {
  nd_insert(body, bl_parts(message)$cur, "Disallow: /own")
}

bl_fixtures <- list(
  blank = nd_lines("User-agent: Foo", "", "User-agent: Bar", "Disallow: /x"),
  comment = nd_lines("User-agent: Foo", "# Bar", "User-agent: Bar",
                     "Disallow: /x"),
  two = nd_lines("User-agent: Foo", "", "# Bar", "", "User-agent: Bar",
                 "Disallow: /x", "Allow: /x/y"),
  star = nd_lines("User-agent: *", "", "User-agent: Bar", "Disallow: /x"),
  several = nd_lines("User-agent: Foo", "User-agent: Baz", "",
                     "User-agent: Bar", "Disallow: /x"),
  block = nd_lines("User-agent: Foo", "", "User-agent: Bar", "Disallow: /"),
  crlf = gsub("\n", "\r\n", nd_lines("User-agent: Foo", "", "User-agent: Bar",
                                     "Disallow: /x"), fixed = TRUE)
)

test_that("ROBO-ndiuemji: removing the blank lines keeps google and bing", {
  for (name in names(bl_fixtures)) {
    body <- bl_fixtures[[name]]
    rows <- nd_rows(body, bl_code)
    expect_gt(nrow(rows), 0L, label = name)
    for (msg in rows$message) {
      gainers <- nd_covered(body, bl_parts(msg)$names)
      found <- rewrite_oracle(body, function(b) bl_share(b, msg),
                              expect_change = nd_only(gainers, "yandex"))
      expect_identical(nrow(found), 0L, label = name)
      # Y5: the yandex backend hands the earlier crawlers the rules, as the
      # message says Yandex does (ROBO-akmpmvht); nothing else changes.
      expect_setequal(nd_changed_on(found, "yandex"), gainers)
      expect_identical(unique(nd_changed(found)$engine), "yandex",
                       label = name)
    }
  }
})

test_that("ROBO-ndiuemji: own rules for earlier crawlers change only them", {
  for (name in names(bl_fixtures)) {
    body <- bl_fixtures[[name]]
    for (msg in nd_rows(body, bl_code)$message) {
      gainers <- nd_covered(body, bl_parts(msg)$names)
      expect_gt(length(gainers), 0L, label = name)
      found <- rewrite_oracle(body, function(b) bl_own(b, msg),
                              expect_change = nd_only(gainers))
      expect_identical(nrow(found), 0L, label = name)
      for (engine in c("google", "bing")) {
        expect_setequal(nd_changed_on(found, engine), gainers)
      }
      # The yandex backend ends the earlier crawlers' run at the blank or
      # comment line, and the new rule joins their own group: they change
      # there too (ROBO-akmpmvht).
      expect_setequal(nd_changed_on(found, "yandex"), gainers)
    }
  }
})

# The message says Yandex gives the earlier crawler no rules (Y5), and so
# does the yandex backend since robotstxtyandex 0.3.0 (ROBO-akmpmvht).
test_that("ROBO-ndiuemji: the yandex backend ends the group at a blank", {
  body <- bl_fixtures$blank
  expect_match(nd_rows(body, bl_code)$message,
               paste("Yandex ends a group at every blank or comment line, as",
                     "at line 2, and gives Foo no rules."),
               fixed = TRUE)
  url <- "https://example.com/x"
  expect_identical(nd_read(body, "google", "Foo", url), "disallow")
  expect_identical(nd_read(body, "bing", "Foo", url), "disallow")
  expect_identical(nd_read(body, "yandex", "Foo", url), "allow")
})

# ---------------------------------------------------------------------------
# 2. user_agent_joined_across_directive. Three branches:
# - "end its group before line N with an empty `Disallow:` line": on Google
#   the earlier crawlers lose the rules and nothing else changes; Bing
#   already ends the group at the directive, so it reads no change, and the
#   inserted line lands in no other group there.
# - "delete line M if it is there only to hold the X": the earlier crawlers
#   lose the rules on Google; Bing reads no change.
# - "move line D out from between the `User-agent` lines, so Bing reads one
#   group too": Google reads no change, and Bing then reads as Google does.
# The message names a Yandex end at each line with a colon that is no
# User-agent line to Yandex (Crawl-delay, Sitemap, Host, Clean-param, an
# unknown field, a Google typo), and since robotstxtyandex 0.3.0 the yandex
# backend ends the run there too (ROBO-akmpmvht): the first two branches
# change nothing on the yandex leg, and the third joins Yandex as well when
# no other line that is not User-agent stays between. A line with no colon
# is untested on Yandex's tester, and no Yandex leg is pinned for it.

dr_code <- "user_agent_joined_across_directive"

dr_gainers <- function(body, message) {
  text <- regmatches(message, regexec("apply to (.*) as well as to ",
                                      message))[[1L]][[2L]]
  text <- gsub("every crawler without a group of its own", "*", text,
               fixed = TRUE)
  names <- strsplit(sub(" and ", ", ", text, fixed = TRUE), ", ",
                    fixed = TRUE)[[1L]]
  nd_covered(body, names)
}

# The gainers Yandex reads at all: a token named only on a line Yandex does
# not read as User-agent (a Google typo, `Useragent:`) is in no group there.
dr_yandex_gainers <- function(body, gainers) {
  s <- rw_split(rw_chunks(body))
  exact <- !is.na(s$key) & ascii_lower(s$key) == "user-agent"
  token <- sub("^([A-Za-z_-]*).*$", "\\1", s$value[exact], useBytes = TRUE)
  typo <- rw_is_agent(s$key) & !exact
  only_typo <- sub("^([A-Za-z_-]*).*$", "\\1", s$value[typo], useBytes = TRUE)
  setdiff(gainers, setdiff(only_typo, token))
}

dr_empty <- function(body, message) {
  nd_insert(body, nd_int(message, "before line ([0-9]+) with an empty"),
            "Disallow:")
}

dr_delete_line <- function(message) {
  nd_int(message, "delete line ([0-9]+) if it is there only")
}

dr_delete <- function(body, message) {
  nd_delete(body, dr_delete_line(message))
}

dr_move_lines <- function(message) {
  hit <- regmatches(message, regexec("move (lines? [0-9, and]+) out from",
                                     message))[[1L]]
  if (length(hit) < 2L) return(integer())
  as.integer(regmatches(hit[[2L]], gregexpr("[0-9]+", hit[[2L]]))[[1L]])
}

dr_move <- function(body, message) {
  nd_move_to_end(body, dr_move_lines(message))
}

sitemap <- "Sitemap: https://example.com/s.xml"

# Bodies with a colon line between, which the message names as Yandex's end.
dr_fixtures <- list(
  crawl_delay = nd_lines("User-agent: Foo", "Crawl-delay: 1",
                         "User-agent: Bar", "Disallow: /x"),
  sitemap = nd_lines("User-agent: *", sitemap, "User-agent: Bar",
                     "Disallow: /x"),
  sitemap_blank = nd_lines("User-agent: *", "", sitemap, "User-agent: Bar",
                           "Disallow: /x"),
  host = nd_lines("User-agent: Yandex", "Host: example.com",
                  "User-agent: HelperBot", "Disallow: /ck-page"),
  clean_param = nd_lines("User-agent: Foo", "Clean-param: id",
                         "User-agent: Bar", "Disallow: /x"),
  unknown = nd_lines("User-agent: Foo", "Foobar: baz", "User-agent: Bar",
                     "Disallow: /x"),
  typo = nd_lines("User-agent: Foo", "Useragent: Baz", "Crawl-delay: 1",
                  "User-agent: Bar", "Disallow: /x"),
  several = nd_lines("User-agent: Foo", "User-agent: *", "Crawl-delay: 5",
                     sitemap, "User-agent: Bar", "Disallow: /x",
                     "Allow: /x/y"),
  star_group = nd_lines("User-agent: Foo", "Crawl-delay: 1",
                        "User-agent: Bar", "Disallow: /x", "",
                        "User-agent: *", "Disallow: /z"),
  block = nd_lines("User-agent: *", "Crawl-delay: 10", "",
                   "User-agent: AhrefsBot", "Disallow: /"),
  crlf = gsub("\n", "\r\n", nd_lines("User-agent: *", sitemap,
                                     "User-agent: Bar", "Disallow: /x"),
              fixed = TRUE)
)

test_that("ROBO-ndiuemji: an empty Disallow ends the group on Google only", {
  for (name in names(dr_fixtures)) {
    body <- dr_fixtures[[name]]
    rows <- nd_rows(body, dr_code)
    expect_gt(nrow(rows), 0L, label = name)
    for (msg in rows$message) {
      gainers <- dr_gainers(body, msg)
      expect_gt(length(gainers), 0L, label = name)
      found <- rewrite_oracle(body, function(b) dr_empty(b, msg),
                              expect_change = nd_only(gainers, "google"))
      expect_identical(nrow(found), 0L, label = name)
      expect_setequal(nd_changed_on(found, "google"), gainers)
      # The message has Yandex end the group at the colon line, and so does
      # the yandex backend (ROBO-akmpmvht): no change there.
      expect_length(nd_changed_on(found, "yandex"), 0L)
    }
  }
})

test_that("ROBO-ndiuemji: moving a file-level line out joins Bing to Google", {
  moved <- 0L
  for (name in names(dr_fixtures)) {
    body <- dr_fixtures[[name]]
    for (msg in nd_rows(body, dr_code)$message) {
      lines <- dr_move_lines(msg)
      if (length(lines) == 0L) next
      moved <- moved + 1L
      after <- dr_move(body, msg)
      found <- rewrite_oracle(body, after,
                              expect_change = nd_only(dr_gainers(body, msg),
                                                      c("bing", "yandex")))
      expect_identical(nrow(found), 0L, label = name)
      expect_setequal(nd_changed_on(found, "bing"), dr_gainers(body, msg))
      # Yandex ends the run at the line too (Y5, ROBO-akmpmvht), so moving it
      # out joins Yandex as well, unless a blank line or a Crawl-delay stays
      # between (sitemap_blank, several).
      yandex <- if (name %in% c("sitemap", "host", "clean_param", "crlf")) {
        dr_yandex_gainers(body, dr_gainers(body, msg))
      } else {
        character()
      }
      expect_setequal(nd_changed_on(found, "yandex"), yandex)
      tokens <- unique(c(rw_tokens(body), rw_tokens(after)))
      urls <- unique(c(rw_urls(body), rw_urls(after)))
      expect_identical(nd_read(after, "bing", tokens, urls),
                       nd_read(after, "google", tokens, urls), label = name)
    }
  }
  expect_gt(moved, 3L)
})

test_that("ROBO-ndiuemji: deleting a `*` line that holds a Sitemap", {
  deleted <- 0L
  for (name in names(dr_fixtures)) {
    body <- dr_fixtures[[name]]
    for (msg in nd_rows(body, dr_code)$message) {
      if (is.na(dr_delete_line(msg))) next
      deleted <- deleted + 1L
      gainers <- dr_gainers(body, msg)
      found <- rewrite_oracle(body, function(b) dr_delete(b, msg),
                              expect_change = nd_only(gainers, "google"))
      expect_identical(nrow(found), 0L, label = name)
      expect_setequal(nd_changed_on(found, "google"), gainers)
      # As for the empty Disallow: no change on yandex (ROBO-akmpmvht).
      expect_length(nd_changed_on(found, "yandex"), 0L)
    }
  }
  expect_gt(deleted, 1L)
})

# A lone CR: Google ends line 1 at the CR, so the Crawl-delay is line 2 and
# the empty Disallow ends Foo's group. Since robotstxtbing 0.2.0 and
# robotstxtyandex 0.3.0 the bing and yandex backends end a line at the CR
# too (ROBO-gwmdrbrv), and both end Foo's run at the Crawl-delay, so neither
# reads a change, as on the LF form above.
test_that("ROBO-ndiuemji: a directive ended by a lone CR", {
  body <- "User-agent: Foo\rCrawl-delay: 1\nUser-agent: Bar\nDisallow: /x\n"
  msg <- nd_rows(body, dr_code)$message
  expect_length(msg, 1L)
  found <- rewrite_oracle(body, function(b) dr_empty(b, msg),
                          expect_change = nd_only("Foo", "google"))
  expect_identical(nrow(found), 0L)
  expect_identical(unique(nd_changed(found)$engine), "google")
})

# A byte-order mark (design/engine-disagreements.md class 2): the bing
# backend reads no User-agent line behind it on line 1, so `*` names no
# group there, before or after the deletion; Google skips the mark, and so
# does the yandex backend since robotstxtyandex 0.3.0 (ROBO-kuxdvvpi), which
# ends `*`'s run at the Sitemap, so it reads no change either. Deleting line
# 1 keeps the mark at byte 0.
test_that("ROBO-ndiuemji: deleting a `*` line behind a byte-order mark", {
  body <- paste0("\xef\xbb\xbf", nd_lines("User-agent: *", sitemap,
                                          "User-agent: Bar", "Disallow: /x"))
  msg <- nd_rows(body, dr_code)$message
  expect_length(msg, 1L)
  after <- dr_delete(body, msg)
  expect_identical(rw_mark(after), "\xef\xbb\xbf")
  expect_false(grepl("User-agent: *", after, fixed = TRUE))
  gainers <- dr_gainers(body, msg)
  found <- rewrite_oracle(body, after, expect_change = nd_only(gainers,
                                                                "google"))
  expect_identical(nrow(found), 0L)
  expect_setequal(nd_changed_on(found, "google"), gainers)
})

# ---------------------------------------------------------------------------
# The delete branch with a named crawler on line M (ROBO-ndiuemji). Deleting
# `User-agent: Foo` leaves Foo with no group of its own, so a `User-agent: *`
# group then applies to it on every engine: the delete branch handed Foo the
# `*` rules, where the empty-Disallow branch leaves it with none, and Bing,
# which the message says reads no change, read one. The delete branch is now
# offered only for a `*` line, which leaves nothing to fall back to.

dr_named_star <- nd_lines("User-agent: Foo", sitemap, "User-agent: Bar",
                          "Disallow: /x", "", "User-agent: *", "Disallow: /z")

test_that("ROBO-ndiuemji: deleting a named opener is not offered", {
  msg <- nd_rows(dr_named_star, dr_code)$message
  expect_length(msg, 1L)
  expect_no_match(msg, "or delete line", fixed = TRUE)
  expect_match(msg, paste0(
    "end its group before line 3 with an empty `Disallow:` line, which ",
    "blocks nothing; if it was meant to, move line 2 out"
  ), fixed = TRUE)
  # Deleting the line would hand Foo the `*` rules on Bing.
  found <- rewrite_oracle(dr_named_star, nd_delete(dr_named_star, 1L),
                          expect_change = nd_only("Foo",
                                                  c("google", "yandex")))
  expect_identical(unique(found$engine), "bing")
  expect_identical(unique(found$token), "Foo")
  expect_identical(unique(found$after), "disallow")
  # The empty-Disallow branch keeps Bing as it is.
  found <- rewrite_oracle(dr_named_star, function(b) dr_empty(b, msg),
                          expect_change = nd_only("Foo",
                                                  c("google", "yandex")))
  expect_identical(nrow(found), 0L)
  # Without a `*` group as well (a Yandex-only Host line, the ydx-sgb shape).
  host <- dr_fixtures$host
  expect_no_match(nd_rows(host, dr_code)$message, "or delete line",
                  fixed = TRUE)
})

# Bing's end at a line Bing reads as malformed (ROBO-ndiuemji). Bing's tester
# ends a stacked run at Crawl-delay, Sitemap and an unknown field
# (design/robotstxtbing-v2-spec.md section 9.3 rule 2a, stacked-ctl-v1); a
# line with a name outside ASCII, or with no colon after a field name Bing
# knows, is malformed to Bing and "not yet probed" there, and the bing
# backend keeps the run across it. The message named a Bing end at such a
# line all the same; it now says Bing's reading of the line is untested,
# and the bing leg pins only the backend's reading. Since robotstxtbing
# 0.2.0 a colon-less line led by any other word (`Foo bar`) ends the run
# (rule 2a), and the message names that end.
dr_malformed <- c("Crawl-delay 5", "Café: x")

test_that("ROBO-ndiuemji: a line Bing reads as malformed is untested there", {
  for (between in dr_malformed) {
    body <- nd_lines("User-agent: Foo", between, "User-agent: Bar",
                     "Disallow: /x")
    msg <- nd_rows(body, dr_code)$message
    expect_length(msg, 1L)
    expect_no_match(msg, "Bing (ends|and Yandex end) the group",
                    label = between)
    expect_match(msg, "Bing's (reading|and Yandex's readings) of line 2",
                 label = between)
    found <- rewrite_oracle(body, function(b) dr_empty(b, msg),
                            engines = c("google", "bing"),
                            expect_change = nd_only("Foo", "google"))
    # The bing backend reads through the line, so it changes as Google does.
    expect_identical(unique(found$engine), "bing", label = between)
    expect_identical(unique(found$token), "Foo", label = between)
  }
  body <- nd_lines("User-agent: A", "Crawl-delay 5", sitemap, "User-agent: B",
                   "Disallow: /x")
  expect_match(nd_rows(body, dr_code)$message, paste0(
    "Bing and Yandex end the group by line 3 (their readings of line 2 are ",
    "untested), so neither gives these rules to A."
  ), fixed = TRUE)
  # `Foo bar`: Bing ends the group at it (rule 2a), and the bing backend
  # reads no change from the empty Disallow.
  body <- nd_lines("User-agent: A", "Foo bar", sitemap, "User-agent: B",
                   "Disallow: /x")
  expect_match(nd_rows(body, dr_code)$message, paste0(
    "Bing ends the group at line 2, and Yandex by line 3 (its reading of ",
    "line 2 is untested), so neither gives these rules to A."
  ), fixed = TRUE)
  body <- nd_lines("User-agent: Foo", "Foo bar", "User-agent: Bar",
                   "Disallow: /x")
  msg <- nd_rows(body, dr_code)$message
  expect_match(msg, "Bing ends the group at line 2, so it does not give",
               fixed = TRUE)
  found <- rewrite_oracle(body, function(b) dr_empty(b, msg),
                          engines = c("google", "bing"),
                          expect_change = nd_only("Foo", "google"))
  expect_identical(nrow(found), 0L)
  expect_length(nd_changed_on(found, "bing"), 0L)
  body <- nd_lines("User-agent: A", "Café: x", sitemap, "User-agent: B",
                   "Disallow: /x")
  expect_match(nd_rows(body, dr_code)$message, paste0(
    "Bing ends the group by line 3 (its reading of line 2 is untested), and ",
    "Yandex at line 2, so neither gives these rules to A."
  ), fixed = TRUE)
})

# Two lines between, both with no colon: `garbage` is no directive to
# Google, and since robotstxtbing 0.2.0 Bing ends the run at it as at
# `Foo bar` (design/robotstxtbing-v2-spec.md section 9.3, rule 2a), so line
# 2 is named as Bing's end; Yandex's reading of it is untested
# (ROBO-gkwhuxhz).
test_that("ROBO-ndiuemji: a line Google reads as no field ends the run on Bing", {
  body <- nd_lines("User-agent: A", "garbage", "Foo bar", "User-agent: B",
                   "Disallow: /x")
  expect_match(nd_rows(body, dr_code)$message, paste0(
    "Yandex's reading of line 2 is untested; Bing ends the group at line 2, ",
    "so it does not give these rules to A."
  ), fixed = TRUE)
})

# The empty-`Disallow:` advice withheld for a crawler named twice
# (ROBO-ndiuemji, reviews M1). Yandex reads an empty `Disallow:` ending the
# earlier group as allowing every path, which lifts a block any other group
# naming the crawler holds, however it is spelled (`Disallow: /`, `/$`,
# `/*$`; empty_disallow_with_full_block), and a line of the same Google
# group that names the crawler again, after the split, takes the empty one
# too. So the advice is never offered for an earlier crawler whose name is
# on any other `User-agent` line, or for `*` when another `User-agent: *`
# line exists. Where no block would lift, that withholds it all the same,
# which is accepted. The deletion of a lone `*` line and the move-out branch
# are still offered; with neither, the row gives no advice.

# Applies each branch the message offers and checks that it changes only
# what it says. The empty Disallow and the deletion change no crawler but
# the earlier ones on Google and nothing on Bing (or, where Bing's reading
# is untested, only what Google changes), and the yandex backend, which
# ends the run at the line (ROBO-akmpmvht), changes no decision Google
# keeps; the move-out changes no crawler but the earlier ones, on Bing, and
# on Yandex only as Bing does. Returns the branches applied.
dr_neutral <- function(body, msg, label = "") {
  gainers <- dr_gainers(body, msg)
  key <- function(ch, engine) {
    ch <- ch[ch$engine == engine, , drop = FALSE]
    paste(ch$token, ch$url, ch$before, ch$after)
  }
  # Where the message calls Bing's reading of a line between untested, the
  # bing backend reads through it and may change as Google does.
  untested <- grepl("Bing's (reading|and Yandex's readings) of line", msg)
  google_only <- function(after) {
    engines <- c("google", "yandex", if (untested) "bing")
    found <- rewrite_oracle(body, after,
                            expect_change = nd_only(gainers, engines))
    expect_identical(nrow(found), 0L, label = label)
    ch <- nd_changed(found)
    expect_true(all(key(ch, "yandex") %in% key(ch, "google")), label = label)
    expect_true(all(key(ch, "bing") %in% key(ch, "google")), label = label)
  }
  applied <- character()
  if (grepl("empty `Disallow:`", msg, fixed = TRUE)) {
    google_only(dr_empty(body, msg))
    applied <- c(applied, "empty")
  }
  if (!is.na(dr_delete_line(msg))) {
    google_only(dr_delete(body, msg))
    applied <- c(applied, "delete")
  }
  if (length(dr_move_lines(msg)) > 0L) {
    found <- rewrite_oracle(body, dr_move(body, msg),
                            expect_change = nd_only(gainers,
                                                    c("bing", "yandex")))
    expect_identical(nrow(found), 0L, label = label)
    ch <- nd_changed(found)
    expect_true(all(key(ch, "yandex") %in% key(ch, "bing")), label = label)
    applied <- c(applied, "move")
  }
  applied
}

dr_twice <- list(
  later_group = nd_lines("User-agent: foo", "Crawl-delay: 5",
                         "User-agent: bar", "Disallow: /x", "User-agent: foo",
                         "Disallow: /"),
  star = nd_lines("User-agent: *", sitemap, "User-agent: bar", "Disallow: /x",
                  "User-agent: *", "Disallow: /"),
  star_allow = nd_lines("User-agent: *", sitemap, "User-agent: bar",
                        "Disallow: /x", "User-agent: *", "Allow: /x/y",
                        "Disallow: /"),
  earlier_group = nd_lines("User-agent: foo", "Disallow: /", "User-agent: foo",
                           "Crawl-delay: 5", "User-agent: bar",
                           "Disallow: /x"),
  case = nd_lines("User-agent: foo", "Crawl-delay: 5", "User-agent: bar",
                  "Disallow: /x", "User-agent: FOO", "Disallow: /"),
  same_group = nd_lines("User-agent: Foo", "Crawl-delay: 1", "User-agent: Bar",
                        "User-agent: Foo", "Disallow: /"),
  same_group_twice = nd_lines("User-agent: foo", "User-agent: bar",
                              "Crawl-delay: 5", "User-agent: foo",
                              "Disallow: /", "User-agent: foo",
                              "Disallow: /y"),
  end_anchor = nd_lines("User-agent: foo", "Crawl-delay: 5", "User-agent: bar",
                        "Disallow: /x", "User-agent: foo", "Disallow: /$"),
  star_end_anchor = nd_lines("User-agent: foo", "Crawl-delay: 5",
                             "User-agent: bar", "Disallow: /x",
                             "User-agent: foo", "Disallow: /*$"),
  star_opener_end_anchor = nd_lines("User-agent: *", "Crawl-delay: 5",
                                    "User-agent: bar", "Disallow: /x",
                                    "User-agent: *", "Disallow: /$"),
  fallback = nd_lines("User-agent: foo", sitemap, "User-agent: bar",
                      "Disallow: /x", "User-agent: foo", "Disallow: /"),
  # No block to lift: withheld all the same.
  partial = nd_lines("User-agent: foo", "Crawl-delay: 5", "User-agent: bar",
                     "Disallow: /x", "User-agent: foo", "Disallow: /private")
)

test_that("ROBO-ndiuemji: no empty Disallow for a crawler named twice", {
  for (name in names(dr_twice)) {
    body <- dr_twice[[name]]
    rows <- nd_rows(body, dr_code)
    expect_gt(nrow(rows), 0L, label = name)
    for (msg in rows$message) {
      expect_no_match(msg, "empty `Disallow:`", fixed = TRUE, label = name)
      dr_neutral(body, msg, label = name)
      if (name == "partial") next
      # The advice no longer given: an empty Disallow before the joined
      # line lifts a block on the yandex leg that Google keeps.
      cur <- nd_int(msg, "\\(line ([0-9]+)\\) joins")
      found <- rewrite_oracle(body, nd_insert(body, cur, "Disallow:"))
      ch <- nd_changed(found)
      lifted <- ch[ch$engine == "yandex" & ch$after == "allow", , drop = FALSE]
      google <- ch[ch$engine == "google", , drop = FALSE]
      expect_false(all(paste(lifted$token, lifted$url) %in%
                         paste(google$token, google$url)), label = name)
    }
  }
  # Without the empty Disallow, a `*` line still offers its deletion and the
  # move-out, a named opener the move-out only.
  msg <- nd_rows(dr_twice$star, dr_code)$message
  expect_match(msg, paste0(
    "If `*` was not meant to get these rules, delete line 1 if it is there ",
    "only to hold the `Sitemap`; if it was meant to, move line 2 out "
  ), fixed = TRUE)
  expect_identical(dr_neutral(dr_twice$star, msg), c("delete", "move"))
  msg <- nd_rows(dr_twice$later_group, dr_code)$message
  expect_match(msg, "so neither gives these rules to foo.$")
})

# A crawler named on one `User-agent` line only keeps the empty-Disallow
# advice, beside a full block for another crawler or for `*`, and it is
# neutral.
test_that("ROBO-ndiuemji: a crawler named once keeps the empty Disallow", {
  bodies <- list(
    other = nd_lines("User-agent: foo", "Crawl-delay: 5", "User-agent: bar",
                     "Disallow: /x", "User-agent: baz", "Disallow: /"),
    star = nd_lines("User-agent: foo", "Crawl-delay: 5", "User-agent: bar",
                    "Disallow: /x", "User-agent: *", "Disallow: /")
  )
  for (name in names(bodies)) {
    msg <- nd_rows(bodies[[name]], dr_code)$message
    expect_length(msg, 1L)
    expect_match(msg, paste("end its group before line 3 with an empty",
                            "`Disallow:` line"), fixed = TRUE, label = name)
    expect_identical(dr_neutral(bodies[[name]], msg, label = name), "empty")
  }
})

# The fallback clause (review M2): with the empty Disallow withheld and no
# `*` line to delete, a file-level line between gets the move-out advice
# alone, which changes the earlier crawler on Bing only.
test_that("ROBO-ndiuemji: the move-out alone when the empty one is withheld", {
  advice <- paste0(
    "neither gives these rules to foo. If `foo` was meant to get these ",
    "rules, move line 2 out from between the `User-agent` lines, so Bing ",
    "reads one group too.$"
  )
  # The reviewer's body: foo's full block elsewhere already decides every
  # path, so the move changes nothing.
  body <- dr_twice$fallback
  msg <- nd_rows(body, dr_code)$message
  expect_length(msg, 1L)
  expect_match(msg, advice)
  expect_identical(dr_neutral(body, msg), "move")
  # With a partial block elsewhere the move hands foo line 4 on Bing.
  body <- nd_lines("User-agent: foo", sitemap, "User-agent: bar",
                   "Disallow: /x", "User-agent: foo", "Disallow: /y")
  msg <- nd_rows(body, dr_code)$message
  expect_length(msg, 1L)
  expect_match(msg, advice)
  expect_identical(dr_neutral(body, msg), "move")
  found <- rewrite_oracle(body, dr_move(body, msg),
                          expect_change = nd_only("foo", "bing"))
  expect_setequal(ascii_lower(nd_changed_on(found, "bing")), "foo")
})

# A colon-less file-level line between (review m1): Bing's reading of the
# line is untested and the bing backend reads one group already, so the
# move-out advice no longer says "so Bing reads one group too", which
# implied that Bing splits the group now.
test_that("ROBO-ndiuemji: moving an untested line claims no Bing split", {
  body <- nd_lines("User-agent: *", "Sitemap /s.xml", "User-agent: Bar",
                   "Disallow: /x")
  msg <- nd_rows(body, dr_code)$message
  expect_match(msg, "Bing's and Yandex's readings of line 2 are untested",
               fixed = TRUE)
  expect_match(msg, paste("move line 2 out from between the `User-agent`",
                          "lines, so every parser reads one group."),
               fixed = TRUE)
  found <- rewrite_oracle(body, dr_move(body, msg), engines = "bing")
  expect_identical(nrow(nd_changed(found)), 0L)
})

# A blank or comment line between as well (review 2 m1): Yandex still ends
# the group there once the line is moved out, so the advice does not name
# Yandex as reading one group. `Host example.com` has no colon and `Host`
# is no Bing field, so since robotstxtbing 0.2.0 Bing ends the group at it
# (rule 2a), and the move joins Bing.
test_that("ROBO-ndiuemji: a move-out across a blank line names no Yandex", {
  body <- nd_lines("User-agent: *", "", "Host example.com", "User-agent: Bar",
                   "Disallow: /x")
  msg <- nd_rows(body, dr_code)$message
  expect_length(msg, 1L)
  expect_no_match(msg, "every parser", fixed = TRUE)
  expect_match(msg, paste("move line 3 out from between the `User-agent`",
                          "lines, so Bing reads one group too."),
               fixed = TRUE)
  expect_true("move" %in% dr_neutral(body, msg))
  # The blank line still splits the group for the yandex note.
  after <- dr_move(body, msg)
  expect_gt(nrow(nd_rows(after, bl_code)), 0L)
})

# ---------------------------------------------------------------------------
# 3. ai_training_token_stacked: "Give the policy token a separate group,
# after a group that ends in an Allow or Disallow line." The token line
# leaves the shared group and heads a group of its own at the end of the
# body (its rule a sentinel, so the token's decisions show the move): no
# other crawler's decision may change on Google, and the token's must. Where
# Bing or Yandex ended the run between the two, the shared rules were the
# token's alone there; once the token line goes, they belong to the other
# crawler's group on every engine. So on bing and yandex the other crawlers
# may change, but only to Google's reading.

ai_code <- "ai_training_token_stacked"

ai_rewrite <- function(body, line) {
  lay <- nd_layout(body)
  stopifnot(lay$rule[[length(lay$rule)]])
  token_line <- nd_text(body, line)
  if (line == 1L) token_line <- rw_drop(token_line, nchar(rw_mark(body),
                                                          "bytes"))
  out <- nd_delete(body, line)
  paste0(out, token_line, "\n", "Disallow: /ai-only\n")
}

ai_token <- function(body, line) {
  lay <- nd_layout(body)
  lay$token[[line]]
}

ai_fixtures <- list(
  star = nd_lines("User-agent: *", "User-agent: __usage_ai-training",
                  "Disallow: /x"),
  host = nd_lines("User-agent: GPTBot", "Host: example.com",
                  "User-agent: __usage_ai-training", "Disallow: /x"),
  token_first = nd_lines("User-agent: __usage_ai-training", "Crawl-delay: 1",
                         "User-agent: GPTBot", "Disallow: /x"),
  near_miss = nd_lines("User-agent: *", "User-agent: __usage_ai_training",
                       "Disallow: /x"),
  untested = nd_lines("User-agent: GPTBot", "Foo bar",
                      "User-agent: __usage_ai-training", "Disallow: /x"),
  star_after = nd_lines("User-agent: GPTBot", "",
                        "User-agent: __usage_ai-training", "User-agent: *",
                        "Disallow: /"),
  crlf = gsub("\n", "\r\n", nd_lines("User-agent: *",
                                     "User-agent: __usage_ai-training",
                                     "Disallow: /x"), fixed = TRUE)
)

test_that("ROBO-ndiuemji: a separate group changes the policy token only", {
  for (name in names(ai_fixtures)) {
    body <- ai_fixtures[[name]]
    rows <- nd_rows(body, ai_code)
    expect_gt(nrow(rows), 0L, label = name)
    for (line in rows$line) {
      token <- ai_token(body, line)
      after <- ai_rewrite(body, line)
      found <- rewrite_oracle(body, after, expect_change = function(e, t, u) {
        t == token | e != "google"
      })
      expect_identical(nrow(found), 0L, label = name)
      expect_identical(nd_changed_on(found, "google"), token, label = name)
      others <- setdiff(unique(c(rw_tokens(body), rw_tokens(after))), token)
      urls <- unique(c(rw_urls(body), rw_urls(after)))
      google <- nd_read(body, "google", others, urls)
      for (engine in c("bing", "yandex")) {
        # star_after: the blank line still ends GPTBot's run on yandex (Y5,
        # ROBO-akmpmvht), so the other crawlers keep their yandex reading.
        want <- if (engine == "yandex" && name == "star_after") {
          nd_read(body, "yandex", others, urls)
        } else {
          google
        }
        expect_identical(nd_read(after, engine, others, urls), want,
                         label = paste(name, engine))
      }
    }
  }
})

# The message names a Yandex end at a colon line between the two, and the
# yandex backend ends the run there (ROBO-akmpmvht).
test_that("ROBO-ndiuemji: the yandex backend ends the token run", {
  body <- ai_fixtures$host
  expect_match(nd_rows(body, ai_code)$message, "and Yandex's at line 2.",
               fixed = TRUE)
  url <- "https://example.com/x"
  expect_identical(nd_read(body, "google", "GPTBot", url), "disallow")
  expect_identical(nd_read(body, "bing", "GPTBot", url), "allow")
  expect_identical(nd_read(body, "yandex", "GPTBot", url), "allow")
})

# As in section 2: a line between that Bing reads as malformed (no colon
# after a field name it knows, a name outside ASCII) has no Bing record, and
# the bing backend joins the run across it. The message named Bing's end
# there; it now says Bing's reading of the line is untested. A colon-less
# line led by any other word ends the run on Bing (rule 2a, robotstxtbing
# 0.2.0), and the message names that end.
test_that("ROBO-ndiuemji: a stacked token's line Bing reads as malformed", {
  want <- c("Bing's and Yandex's readings of line 2 are untested.",
            paste("Bing's reading of line 2 is untested, and Yandex's parser",
                  "ends the group at line 2."))
  for (k in seq_along(dr_malformed)) {
    body <- nd_lines("User-agent: GPTBot", dr_malformed[[k]],
                     "User-agent: __usage_ai-training", "Disallow: /x")
    msg <- nd_rows(body, ai_code)$message
    expect_length(msg, 1L)
    expect_no_match(msg, "Bing's parser ends the group", fixed = TRUE)
    expect_match(msg, want[[k]], fixed = TRUE, label = dr_malformed[[k]])
    expect_identical(nd_read(body, "bing", "GPTBot", "https://example.com/x"),
                     "disallow", label = dr_malformed[[k]])
  }
  body <- nd_lines("User-agent: GPTBot", "Crawl-delay 5", sitemap,
                   "User-agent: __usage_ai-training", "Disallow: /x")
  expect_match(nd_rows(body, ai_code)$message, paste0(
    "Bing's and Yandex's parsers end the group by line 3 (their readings ",
    "of line 2 are untested)."
  ), fixed = TRUE)
  body <- nd_lines("User-agent: GPTBot", "Foo bar", sitemap,
                   "User-agent: __usage_ai-training", "Disallow: /x")
  expect_match(nd_rows(body, ai_code)$message, paste0(
    "Bing's parser ends the group at the directive line between the two, ",
    "and Yandex's by line 3 (its reading of line 2 is untested)."
  ), fixed = TRUE)
  expect_identical(nd_read(body, "bing", "GPTBot", "https://example.com/x"),
                   "allow")
})

# The branches of ai_training_stacked_engines() that name Bing's lines
# (review M2). A Sitemap first, then a no-colon line: Bing ends the group at
# the Sitemap, so the later line's reading is not named for Bing. Two
# no-colon lines: Bing ends the group at the first (rule 2a, robotstxtbing
# 0.2.0), and Yandex's reading of it is untested (ROBO-gkwhuxhz).
test_that("ROBO-ndiuemji: a stacked token's Bing end and untested lines", {
  body <- nd_lines("User-agent: GPTBot", sitemap, "Foo bar",
                   "User-agent: __usage_ai-training", "Disallow: /x")
  expect_match(nd_rows(body, ai_code)$message, paste(
    "Bing's parser ends the group at the directive line between the two,",
    "and Yandex's at line 2."
  ), fixed = TRUE)
  body <- nd_lines("User-agent: A", "garbage", "Foo bar",
                   "User-agent: __usage_ai-training", "Disallow: /x")
  expect_match(nd_rows(body, ai_code)$message, paste(
    "Bing's parser ends the group at the directive line between the two;",
    "Yandex's reading of line 2 is untested."
  ), fixed = TRUE)
})

# A Google-accepted User-agent typo between `*` and the token (review m2):
# Bing reads `Useragent:` as an unknown field, which ends a stacked run
# (design/robotstxtbing-v2-spec.md section 9.3, rule 2a), and the bing
# backend gives `*` no rules. The message said Bing joins them; it now
# names Bing's end there.
test_that("ROBO-ndiuemji: a User-agent typo between `*` and the token", {
  body <- nd_lines("User-agent: *", "Useragent: X",
                   "User-agent: __usage_ai-training", "Disallow: /")
  expect_match(nd_rows(body, ai_code)$message, paste(
    "Bing's parser ends the group at the directive line between the two,",
    "and Yandex's at line 2."
  ), fixed = TRUE)
  url <- "https://example.com/x"
  expect_identical(nd_read(body, "google", "OtherBot", url), "disallow")
  expect_identical(nd_read(body, "bing", "OtherBot", url), "allow")
})

# The same typo with a name outside ASCII (review 2 m2): Bing reads such a
# line as malformed, untested in that place (bing_line_kinds(), from the
# line's bytes), so the message names no Bing end there (ROBO-gkwhuxhz; it
# was pinned here as a known gap).
test_that("ROBO-ndiuemji: a non-ASCII User-agent typo is untested on Bing", {
  body <- nd_lines("User-agent: *", "Useragent\xe9: x",
                   "User-agent: __usage_ai-training", "Disallow: /")
  msg <- nd_rows(body, ai_code)$message
  expect_length(msg, 1L)
  expect_match(msg, paste("Bing's reading of line 2 is untested, and",
                          "Yandex's parser ends the group at line 2."),
               fixed = TRUE)
})

# ---------------------------------------------------------------------------
# 4. empty_disallow_with_full_block: "If X is meant to be let in, delete the
# `Disallow: /` lines (or give it a group of its own without them); if it is
# meant to be kept out, delete the empty `Disallow:` lines (or the same)."
# Either way the three engines must agree for the named crawlers afterwards,
# and no other crawler's decision may change.

ed_code <- "empty_disallow_with_full_block"

ed_names <- function(message) {
  text <- regmatches(message, regexec("blocks every path for (.*), and the ",
                                      message))[[1L]][[2L]]
  if (identical(text, "every crawler without a group of its own")) {
    return("*")
  }
  text <- sub("every crawler without a group of its own", "*", text,
              fixed = TRUE)
  strsplit(sub(" and ", ", ", text, fixed = TRUE), ", ", fixed = TRUE)[[1L]]
}

ed_lines_of <- function(text) {
  nums <- as.integer(regmatches(text, gregexpr("[0-9]+", text))[[1L]])
  if (grepl("-", text, fixed = TRUE)) {
    stop("a line range is not read here")
  }
  nums
}

# The two advices of a message, each as list(kind, lines): kind "delete" or
# "own" (a group of its own without the lines).
ed_advice <- function(message) {
  parts <- regmatches(message, regexec(
    paste0("meant to be let in, (.*); if (?:it is|they are) meant to be ",
           "kept out, (.*?)\\.( |$)"),
    message, perl = TRUE
  ))[[1L]]
  lapply(parts[2:3], function(text) {
    if (startsWith(text, "delete ")) {
      list(kind = "delete", lines = ed_lines_of(text))
    } else {
      list(kind = "own", lines = ed_lines_of(sub("^.* without ", "", text)))
    }
  })
}

# Named crawlers `names` get a group of their own at the end, holding the
# rules of every group that names them but `drop`; their User-agent lines
# leave groups that name other crawlers too.
ed_own <- function(body, names, drop) {
  lay <- nd_layout(body)
  stopifnot(lay$rule[[length(lay$rule)]], !"*" %in% names)
  mine <- lay$agent & ascii_lower(lay$token) %in% ascii_lower(names) & !lay$star
  shared <- vapply(seq_along(mine), function(k) {
    mine[[k]] && any(lay$agent & !mine & lay$group == lay$group[[k]])
  }, NA)
  groups <- unique(lay$group[mine])
  keep <- setdiff(which(lay$rule & lay$group %in% groups), drop)
  new <- c(paste("User-agent:", names),
           vapply(keep, function(k) nd_text(body, k), ""))
  out <- if (any(shared)) nd_delete(body, which(shared)) else body
  # Lines `drop` in a group naming only these crawlers go too.
  alone <- drop[!lay$group[drop] %in% lay$group[shared]]
  if (length(alone) > 0L) {
    out <- nd_delete(body, sort(c(which(shared), alone)))
  }
  paste0(out, paste0(new, "\n", collapse = ""))
}

ed_apply <- function(body, names, advice) {
  if (identical(advice$kind, "delete")) {
    nd_delete(body, advice$lines)
  } else {
    ed_own(body, names, advice$lines)
  }
}

ed_fixtures <- list(
  same = nd_lines("User-agent: Foo", "Disallow: /", "Disallow:", "",
                  "User-agent: *", "Disallow: /z"),
  longer = nd_lines("User-agent: Foo", "Disallow: /", "Disallow:",
                    "Disallow: /x"),
  merged = nd_lines("User-agent: Foo", "Disallow: /", "", "User-agent: Foo",
                    "Disallow:"),
  shared = nd_lines("User-agent: Foo", "Disallow: /", "", "User-agent: Foo",
                    "User-agent: Bar", "Disallow:"),
  two = nd_lines("User-agent: Foo", "User-agent: Bar", "Disallow: /",
                 "Disallow:"),
  star = nd_lines("User-agent: *", "Disallow: /", "Disallow:", "Disallow: /x"),
  crlf = gsub("\n", "\r\n", nd_lines("User-agent: Foo", "Disallow: /",
                                     "Disallow:"), fixed = TRUE)
)

test_that("ROBO-ndiuemji: either advice leaves the engines agreeing", {
  for (name in names(ed_fixtures)) {
    body <- ed_fixtures[[name]]
    rows <- nd_rows(body, ed_code)
    expect_gt(nrow(rows), 0L, label = name)
    for (msg in rows$message) {
      names <- ed_names(msg)
      named <- nd_covered(body, names)
      advices <- ed_advice(msg)
      # Let in: `/` is open afterwards; kept out: it is blocked.
      root <- c("allow", "disallow")
      for (j in 1:2) {
        advice <- advices[[j]]
        label <- paste(name, advice$kind, toString(advice$lines))
        after <- ed_apply(body, names, advice)
        for (engine in c("google", "bing", "yandex")) {
          expect_true(all(nd_read(after, engine, named,
                                  "https://example.com/") == root[[j]]),
                      label = paste(label, engine))
        }
      }
      for (advice in advices) {
        label <- paste(name, advice$kind, toString(advice$lines))
        after <- ed_apply(body, names, advice)
        found <- rewrite_oracle(body, after, expect_change = nd_only(named))
        expect_identical(nrow(found), 0L, label = label)
        expect_gt(nrow(nd_changed(found)), 0L, label = label)
        urls <- unique(c(rw_urls(body), rw_urls(after)))
        google <- nd_read(after, "google", named, urls)
        expect_identical(nd_read(after, "bing", named, urls), google,
                         label = label)
        expect_identical(nd_read(after, "yandex", named, urls), google,
                         label = label)
      }
    }
  }
})

# ---------------------------------------------------------------------------
# 5. wildcard_disallows_not_inherited: "repeat this Disallow in it". The
# lost `*` Disallows go after the named group's last rule: the named
# crawlers may only gain blocks, on every engine, and no other crawler's
# decision may change.

wd_code <- "wildcard_disallows_not_inherited"

wd_lost <- function(message) {
  first <- sub("\\. A named group replaces.*$", "", message)
  first <- sub("^.*not apply to (it|them): ", "", first)
  as.integer(regmatches(first, gregexpr("(?<=\\(line )[0-9]+", first,
                                        perl = TRUE))[[1L]])
}

wd_names <- function(message) {
  text <- sub(" (obey|obeys) only .*$", "", message)
  strsplit(sub(" and ", ", ", text, fixed = TRUE), ", ", fixed = TRUE)[[1L]]
}

# The lost lines, as written, after the last rule of the group that line
# `at` opens.
wd_rewrite <- function(body, at, lost) {
  lay <- nd_layout(body)
  g <- lay$group[[at]]
  last <- max(which(lay$rule & lay$group == g))
  nd_insert(body, last, vapply(lost, function(k) nd_text(body, k), ""),
            after = TRUE)
}

wd_fixtures <- list(
  one = nd_lines("User-agent: *", "Disallow: /private", "",
                 "User-agent: Foo", "Disallow: /tmp"),
  several = nd_lines("User-agent: *", "Disallow: /a", "Disallow: /b$",
                     "Disallow: /*.pdf", "Allow: /a/ok", "",
                     "User-agent: Foo", "User-agent: Bar", "Disallow: /tmp"),
  allow_only = nd_lines("User-agent: *", "Disallow: /a", "",
                        "User-agent: Foo", "Allow: /a/b"),
  merged = nd_lines("User-agent: *", "Disallow: /a", "", "User-agent: Foo",
                    "Disallow: /tmp", "", "User-agent: Foo", "Allow: /x"),
  crlf = gsub("\n", "\r\n", nd_lines("User-agent: *", "Disallow: /private",
                                     "", "User-agent: Foo", "Disallow: /tmp"),
              fixed = TRUE)
)

test_that("ROBO-ndiuemji: repeating a lost Disallow only adds blocks", {
  for (name in names(wd_fixtures)) {
    body <- wd_fixtures[[name]]
    rows <- nd_rows(body, wd_code)
    expect_gt(nrow(rows), 0L, label = name)
    for (k in seq_len(nrow(rows))) {
      msg <- rows$message[[k]]
      lost <- wd_lost(msg)
      expect_gt(length(lost), 0L, label = name)
      named <- nd_covered(body, wd_names(msg))
      found <- rewrite_oracle(body, function(b) wd_rewrite(b, rows$line[[k]],
                                                           lost),
                              expect_change = nd_only(named))
      expect_identical(nrow(found), 0L, label = name)
      ch <- nd_changed(found)
      for (engine in c("google", "bing", "yandex")) {
        expect_setequal(nd_changed_on(found, engine), named)
      }
      expect_true(all(ch$before == "allow" & ch$after == "disallow"),
                  label = name)
      # Each lost Disallow now blocks its own path for them.
      after <- wd_rewrite(body, rows$line[[k]], lost)
      s <- rw_split(vapply(lost, function(n) nd_text(body, n), ""),
                    first = FALSE)
      urls <- rw_url(rw_plain(s$value))
      for (engine in c("google", "bing", "yandex")) {
        expect_true(all(nd_read(after, engine, named, urls) == "disallow"),
                    label = paste(name, engine))
      }
    }
  }
})

# ---------------------------------------------------------------------------
# 6. allow_reopens_wildcard_disallow: "add a Disallow to this group longer
# than the Allow matching the path". The rewriter writes `Disallow: <path>`
# when the path is strictly longer than the Allow, else `Disallow: <path>$`.
# Google and Bing must then block the path. Yandex counts neither `*` nor a
# final `$` in a rule's length (design/engine-disagreements.md class 10), so
# the `$` form ties with the Allow there and Allow wins: the path stays open
# on Yandex.

ar_code <- "allow_reopens_wildcard_disallow"

ar_found <- function(message) {
  m <- regmatches(message, gregexpr(paste0(
    "([^ ,:]+) \\(allowed by Allow: ([^ ]+) on line ([0-9]+); ",
    "disallowed for `\\*` by Disallow: ([^ ]+) on line ([0-9]+)\\)"
  ), message))[[1L]]
  parts <- regmatches(m, regexec(paste0(
    "([^ ,:]+) \\(allowed by Allow: ([^ ]+) on line ([0-9]+); ",
    "disallowed for `\\*` by Disallow: ([^ ]+) on line ([0-9]+)\\)"
  ), m))
  data.frame(path = vapply(parts, `[[`, "", 2L),
             allow = vapply(parts, `[[`, "", 3L),
             allow_line = as.integer(vapply(parts, `[[`, "", 4L)),
             stringsAsFactors = FALSE)
}

ar_rule <- function(path, allow) {
  if (nchar(path, "bytes") > nchar(allow, "bytes")) {
    paste("Disallow:", path)
  } else {
    paste0("Disallow: ", path, "$")
  }
}

ar_rewrite <- function(body, found) {
  for (k in rev(order(found$allow_line))) {
    body <- nd_insert(body, found$allow_line[[k]],
                      ar_rule(found$path[[k]], found$allow[[k]]),
                      after = TRUE)
  }
  body
}

ar_names <- function(message) wd_names(message)

ar_fixtures <- list(
  longer = nd_lines("User-agent: *", "Disallow: /company/search/", "",
                    "User-agent: ClaudeBot", "Disallow: /",
                    "Allow: /company"),
  two = nd_lines("User-agent: *", "Disallow: /*/edit$",
                 "Disallow: /*/search?q=", "", "User-agent: GPTBot",
                 "Disallow: /", "Allow: /about"),
  star_led = nd_lines("User-agent: *", "Disallow: /*_print.html", "",
                      "User-agent: ClaudeBot", "Disallow: /",
                      "Allow: /creativegroup/"),
  restated = nd_lines("User-agent: *", "Disallow: /private", "",
                      "User-agent: GPTBot", "Disallow: /private",
                      "Allow: /private/public"),
  crlf = gsub("\n", "\r\n", nd_lines("User-agent: *",
                                     "Disallow: /company/search/", "",
                                     "User-agent: ClaudeBot", "Disallow: /",
                                     "Allow: /company"), fixed = TRUE)
)

# Every reopened path's URL, for the crawlers named, is blocked on google
# and bing after the rewrite, and nothing else changes. On yandex the
# literal form blocks too, and the `$` form ties (class 10) and stays open.
ar_check <- function(body, label) {
  rows <- nd_rows(body, ar_code)
  expect_gt(nrow(rows), 0L, label = label)
  for (msg in rows$message) {
    found <- ar_found(msg)
    expect_gt(nrow(found), 0L, label = label)
    named <- nd_covered(body, ar_names(msg))
    after <- ar_rewrite(body, found)
    bad <- rewrite_oracle(body, after, expect_change = nd_only(named))
    expect_identical(nrow(bad), 0L, label = label)
    ch <- nd_changed(bad)
    expect_true(all(ch$before == "allow" & ch$after == "disallow"),
                label = label)
    dollar <- endsWith(vapply(seq_len(nrow(found)), function(k) {
      ar_rule(found$path[[k]], found$allow[[k]])
    }, ""), "$")
    for (k in seq_len(nrow(found))) {
      url <- rw_url(found$path[[k]])
      yandex <- if (dollar[[k]]) "allow" else "disallow"
      for (engine in c("google", "bing", "yandex")) {
        want <- if (engine == "yandex") yandex else "disallow"
        expect_true(all(nd_read(after, engine, named, url) == want),
                    label = paste(label, engine, found$path[[k]]))
      }
    }
  }
  invisible(found)
}

test_that("ROBO-ndiuemji: a longer Disallow blocks a reopened path", {
  for (name in names(ar_fixtures)) {
    ar_check(ar_fixtures[[name]], name)
  }
})

test_that("ROBO-ndiuemji: a `$` Disallow ties with the Allow on Yandex", {
  body <- nd_lines("User-agent: *", "Disallow: /p", "", "User-agent: Foo",
                   "Disallow: /", "Allow: /p")
  ar_check(body, "dollar")
  msg <- nd_rows(body, ar_code)$message
  after <- ar_rewrite(body, ar_found(msg))
  expect_match(after, "Disallow: /p$", fixed = TRUE)
  url <- "https://example.com/p"
  expect_identical(nd_read(after, "yandex", "Foo", url), "allow")
})

# An Allow holding `*` or ending in `$` that is as long as the path: the
# `$` form is then no longer than the Allow, which the note asks for, and
# Google gives the tie to Allow. A form longer on Google's count blocks there
# and on Bing; Yandex counts neither `*` nor `$`, so it still ties.
test_that("ROBO-ndiuemji: a Disallow must be longer than a `*` or `$` Allow", {
  for (allow in c("/p*", "/p$")) {
    body <- nd_lines("User-agent: *", "Disallow: /p", "", "User-agent: Foo",
                     "Disallow: /", paste("Allow:", allow))
    msg <- nd_rows(body, ar_code)$message
    expect_length(msg, 1L)
    found <- ar_found(msg)
    expect_identical(found$path, "/p")
    url <- "https://example.com/p"
    tie <- ar_rewrite(body, found)
    expect_identical(nd_read(tie, "google", "Foo", url), "allow", label = allow)
    longer <- nd_insert(body, 6L, "Disallow: /p*$", after = TRUE)
    expect_identical(nd_read(longer, "google", "Foo", url), "disallow",
                     label = allow)
    expect_identical(nd_read(longer, "bing", "Foo", url), "disallow",
                     label = allow)
    expect_identical(nd_read(longer, "yandex", "Foo", url), "allow",
                     label = allow)
  }
})
