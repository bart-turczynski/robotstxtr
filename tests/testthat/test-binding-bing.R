# Bing C++ binding seam: parse-once batching, native ParseStatus and
# EvaluationStatus contracts, EvaluateToken profile/tier selection, byte
# preservation, parse inventory, and public facade dispatch.

skip_on_cran()

bb_eval_one <- function(body, product_token, target) {
  body_raw <- if (is.raw(body)) body else charToRaw(body)
  target_raw <- if (is.raw(target)) target else charToRaw(target)
  res <- bing_evaluate_batch(
    bodies = list(body_raw),
    body_index = 1L,
    product_tokens = product_token,
    targets = list(target_raw)
  )
  lapply(res, function(col) col[[1L]])
}

# --- Parse-once batching ----------------------------------------------------

test_that("a shared body parses once and distinct bodies each parse once", {
  b1 <- charToRaw("User-agent: bingbot\nDisallow: /a\n")
  b2 <- charToRaw("User-agent: bingbot\nDisallow: /b\n")

  shared <- bing_evaluate_batch(
    bodies = list(b1),
    body_index = c(1L, 1L, 1L),
    product_tokens = rep("bingbot", 3L),
    targets = list(charToRaw("/a"), charToRaw("/b"), charToRaw("/a/x"))
  )
  expect_identical(shared$n_parse_calls, 1L)
  expect_identical(shared$url_decision, c(FALSE, TRUE, FALSE))

  mixed <- bing_evaluate_batch(
    bodies = list(b1, b2),
    body_index = c(1L, 2L, 1L),
    product_tokens = rep("bingbot", 3L),
    targets = list(charToRaw("/a"), charToRaw("/b"), charToRaw("/b"))
  )
  expect_identical(mixed$n_parse_calls, 2L)
  expect_identical(mixed$url_decision, c(FALSE, FALSE, TRUE))
  expect_identical(mixed$matcher_input_bytes[c(1L, 3L)], rep(length(b1), 2L))
})

# --- Evaluated outcomes & EvaluateToken profiles ----------------------------

test_that("disallow, allow, default_allow and empty Disallow map cleanly", {
  dis <- bb_eval_one(
    "User-agent: bingbot\nDisallow: /priv", "bingbot", "/priv/x"
  )
  expect_identical(dis$native_parse_status, "parsed")
  expect_identical(dis$native_evaluation_status, "evaluated")
  expect_false(dis$url_decision)
  expect_identical(dis$decision_source, "rule")
  expect_identical(dis$matched_line, 2L)
  expect_identical(dis$matched_rule_type, "disallow")
  expect_identical(dis$matched_rule_value, "/priv")
  expect_identical(dis$matched_rule_value_raw, charToRaw("/priv"))

  alw <- bb_eval_one(
    "User-agent: bingbot\nAllow: /pub\nDisallow: /", "bingbot", "/pub"
  )
  expect_true(alw$url_decision)
  expect_identical(alw$matched_rule_type, "allow")

  def <- bb_eval_one(
    "User-agent: bingbot\nDisallow: /priv", "bingbot", "/pub"
  )
  expect_true(def$url_decision)
  expect_identical(def$decision_source, "default_allow")
  expect_identical(def$matched_line, NA_integer_)
  expect_identical(def$matched_rule_type, "none")
  expect_identical(def$matched_rule_value, NA_character_)
  expect_null(def$matched_rule_value_raw)

  # Shipped Bing profile treats empty Disallow as inert (default_allow).
  emp <- bb_eval_one("User-agent: bingbot\nDisallow:", "bingbot", "/any")
  expect_true(emp$url_decision)
  expect_identical(emp$decision_source, "default_allow")
  expect_null(emp$matched_rule_value_raw)
})

test_that("EvaluateToken reports profile, tier and group token", {
  body <- paste0(
    "User-agent: bingbot/2.0\nDisallow: /b\n\n",
    "User-agent: Googlebot\nDisallow: /g\n\n",
    "User-agent: *\nDisallow: /s\n"
  )
  cases <- list(
    list("bingbot", "/b", "bingbot_profile", "named", "bingbot", FALSE),
    list("adidxbot", "/s", "adidxbot_profile", "none", NA_character_, TRUE),
    list("Googlebot", "/g", "generic_token", "named", "Googlebot", FALSE),
    list("RandomBot", "/s", "generic_token", "wildcard", "*", FALSE),
    list("bingbotx", "/b", "generic_token", "wildcard", "*", TRUE)
  )
  for (cs in cases) {
    r <- bb_eval_one(body, cs[[1L]], cs[[2L]])
    expect_identical(r$native_evaluation_status, "evaluated", info = cs[[1L]])
    expect_identical(r$selection_profile, cs[[3L]], info = cs[[1L]])
    expect_identical(r$selection_tier, cs[[4L]], info = cs[[1L]])
    expect_identical(r$group_token, cs[[5L]], info = cs[[1L]])
    expect_identical(r$url_decision, cs[[6L]], info = cs[[1L]])
  }
})

# --- Non-evaluated statuses, ceilings & precedence --------------------------

test_that("non-evaluated statuses never fabricate a decision", {
  # Unsupported token (outside RFC 9309 identifier grammar).
  u <- bb_eval_one("User-agent: bingbot\nDisallow: /", "Googlebot/2.1", "/x")
  expect_identical(u$native_evaluation_status, "unsupported_profile")
  expect_identical(u$url_decision, NA)
  expect_null(u$matched_rule_value_raw)

  # Invalid request target (no leading slash).
  t <- bb_eval_one("User-agent: bingbot\nDisallow: /", "bingbot", "no-slash")
  expect_identical(t$native_evaluation_status, "invalid_request_target")
  expect_identical(t$url_decision, NA)

  # unsupported_profile precedes invalid_request_target.
  both <- bb_eval_one(
    "User-agent: bingbot\nDisallow: /", "Googlebot/2.1", "no-slash"
  )
  expect_identical(both$native_evaluation_status, "unsupported_profile")

  # Over-limit request target (>65,536 bytes).
  big_target <- sprintf("/%s", strrep("a", 70000L))
  lim <- bb_eval_one("User-agent: bingbot\nDisallow: /a", "bingbot", big_target)
  expect_identical(lim$native_parse_status, "parsed")
  expect_identical(
    lim$native_evaluation_status, "request_target_limit_exceeded"
  )
  expect_identical(lim$url_decision, NA)

  # Parse ceiling: physical line >65,536 bytes yields no Policy.
  long_line <- sprintf(
    "User-agent: bingbot\nDisallow: /%s", strrep("a", 70000L)
  )
  plim <- bb_eval_one(long_line, "bingbot", "/x")
  expect_identical(plim$native_parse_status, "line_length_limit_exceeded")
  expect_identical(plim$native_evaluation_status, NA_character_)
  expect_identical(plim$url_decision, NA)
})

test_that("parse-limit and good bodies mix cleanly in one adapter batch", {
  bad <- charToRaw(
    sprintf("User-agent: bingbot\nDisallow: /%s", strrep("a", 70000L))
  )
  good <- charToRaw("User-agent: bingbot\nDisallow: /x\n")
  out <- match_bing_v1(
    list(bad, good),
    c("https://example.com/x", "https://example.com/x"),
    c("bingbot", "bingbot")
  )
  expect_identical(
    out$matcher_status, c("matcher_input_limit_exceeded", "evaluated")
  )
  expect_identical(out$url_decision, c(NA_character_, "disallow"))
  expect_identical(out$reason[[1L]], "line_length_limit_exceeded")
})

test_that("empty batch returns zero-row shape and non-list bodies abort", {
  empty <- match_bing_v1(list(), character(), character())
  non_empty <- match_bing_v1(
    list(charToRaw("User-agent: bingbot\nDisallow: /x\n")),
    "https://example.com/x", "bingbot"
  )
  expect_identical(nrow(empty), 0L)
  expect_named(empty, names(non_empty))
  expect_error(
    match_bing_v1("User-agent: bingbot\n", "https://example.com/x", "bingbot"),
    class = "robotstxtr_invalid_bing_bodies"
  )
})

# --- Byte preservation ------------------------------------------------------

test_that("Bing preserves NUL/invalid-UTF-8 and keeps U+00E9 rules inert", {
  # Embedded NUL + invalid UTF-8 in a comment must not truncate later rules.
  body <- c(charToRaw("# c"), as.raw(c(0x00, 0xfe)),
            charToRaw("\nUser-agent: bingbot\nDisallow: /priv\n"))
  r <- bb_eval_one(body, "bingbot", "/priv/a")
  expect_false(r$url_decision)
  expect_identical(r$matcher_input_bytes, length(body))

  # Raw U+00E9 (C3 A9) in a rule is inert on Bing (Bing Webmaster tester B3);
  # a CJK UTF-8 rule outside the inert set still matches byte-exactly.
  e_acute <- c(
    charToRaw("User-agent: bingbot\nDisallow: /caf"), as.raw(c(0xc3, 0xa9))
  )
  r_e <- bb_eval_one(
    e_acute, "bingbot", c(charToRaw("/caf"), as.raw(c(0xc3, 0xa9)))
  )
  expect_true(r_e$url_decision)
  expect_identical(r_e$decision_source, "default_allow")

  cjk <- charToRaw("User-agent: bingbot\nDisallow: /\u65e5\n")
  cjk_target <- charToRaw("/\u65e5")
  r_cjk <- bb_eval_one(cjk, "bingbot", cjk_target)
  expect_false(r_cjk$url_decision)
  expect_identical(r_cjk$matched_rule_value_raw, cjk_target)
})

# --- Bing parse inventory ---------------------------------------------------

test_that("Bing parse inventory uses Bing grouping and declines over-limit", {
  # Sitemap between two User-agent lines seals the group on Bing (family 2),
  # unlike Google which keeps them stacked.
  body <- charToRaw(paste0(
    "User-agent: BotA\n",
    "Sitemap: https://example.com/s.xml\n",
    "User-agent: BotB\n",
    "Disallow: /x\n"
  ))
  inv <- parse_inventory_v1(body, readers = c("google", "bing"))
  expect_identical(inv$readers$view_status, c("complete", "complete"))
  g_groups <- inv$groups[inv$groups$reader_view == "google", ]
  b_groups <- inv$groups[inv$groups$reader_view == "bing", ]
  expect_identical(nrow(g_groups), 1L)
  expect_identical(nrow(b_groups), 2L)

  over <- charToRaw(
    sprintf("User-agent: bingbot\nDisallow: /%s", strrep("a", 70000L))
  )
  inv_over <- parse_inventory_v1(over, readers = "bing")
  expect_identical(inv_over$readers$view_status, "not_parsed")
  expect_identical(
    nrow(inv_over$rules[inv_over$rules$status == "available", ]), 0L
  )
})

# --- Public facade dispatch -------------------------------------------------

test_that("public facade evaluates Bing on supplied and fetched 200 bodies", {
  res <- robots_evaluate_text_v1(
    "User-agent: bingbot\nDisallow: /priv\n",
    c("https://example.test/priv/1", "https://example.test/pub"),
    "bingbot", "google", "bing"
  )$results
  expect_identical(res$matcher_status, c("evaluated", "evaluated"))
  expect_identical(res$url_decision, c("disallow", "allow"))
  expect_null(res$matched_rule_value_raw[[2L]])

  local_fake_ssrfr(function(req) {
    fake_response(
      200L, url = req$url, body = "User-agent: bingbot\nDisallow: /priv\n"
    )
  })
  fetched <- robots_evaluate_url_v1(
    "http://example.test/priv/1", "bingbot", "google", "bing"
  )$results
  expect_identical(fetched$matcher_status, "evaluated")
  expect_identical(fetched$url_decision, "disallow")
})

# --- Names and colon-less lines Bing's crawlers obey (robotstxtbing 0.6.0) ---

# robotstxtbing 0.4.0 spec 9.2.4, written out here as the second source beside
# the vendored parser: Bing Webmaster Tools tester readings on two dates, not
# crawler logs. Both Bing crawlers obey these, AllowAITraining only Bingbot,
# and no other token does.
bb_upper <- function(x) chartr(paste(letters, collapse = ""),
                               paste(LETTERS, collapse = ""), x)
bb_cased <- function(x) c(x, ascii_lower(x), bb_upper(x))
bb_disallow <- c(bb_cased(c("Disalow", "Disallow-extra", "Dissallow",
                            "Dissalow", "Diasllow", "Disallaw", "Disallowed",
                            "Disalowed", "Disallawx")),
                 "DisallowAITraining", "Disaloww")
bb_allow <- c(bb_cased("Allowed"), "Allow\u00ba", "AllowAITraining")
bb_agent <- c(bb_cased(c("User agent", "Useragent")), "User-agents")
bb_names <- c(bb_disallow, bb_allow, bb_agent)
bb_rule_lines <- c("Disallow /x", "Disallow\t/x", "Disallow   /x",
                   "Disalow /x", "Allow /x")
bb_unread_lines <- c("Disallow", "Disallow x", "Disallow  /x", "disallow /x",
                     "DISALLOW /x", "Disalow\t/x", "Disalow  /x",
                     "Allow\t/x", "Allow  /x", "allow /x", "Allowed /x",
                     "Dissallow /x", "User-agent bingbot", "User-agent *",
                     "User-agent  Other", "User-agent other",
                     "Useragent Other")
bb_decides <- function(body, token, path = "/x") {
  row <- robots_evaluate_text_v1(body, paste0("https://example.com", path),
                                 token, reader = "bing")$results
  stopifnot(identical(row$matcher_status, "evaluated"))
  row$url_decision
}
# A file in which `line` decides /x: under `group`, after the opposite rule
# when it is an Allow.
bb_rule_file <- function(line, group, allow) {
  paste0("User-agent: ", group, "\n", if (allow) "Disallow: /x\n", line, "\n")
}

test_that("each listed name is obeyed by Bing's own crawlers alone", {
  for (token in c("bingbot", "AdIdxBot", "examplebot")) {
    for (group in c(token, "*")) {
      # AdIdxBot takes no `*` group.
      selects <- group != "*" || token != "AdIdxBot"
      for (name in bb_names) {
        info <- paste(token, group, name)
        obeys <- token == "bingbot" ||
          (token == "AdIdxBot" && name != "AllowAITraining")
        allow <- name %in% bb_allow
        body <- if (name %in% bb_agent) {
          paste0(name, ": ", group, "\nDisallow: /x\n")
        } else {
          bb_rule_file(paste0(name, ": /x"), group, allow)
        }
        blocks <- selects && (if (allow) !obeys else obeys)
        expect_identical(bb_decides(body, token),
                         if (blocks) "disallow" else "allow", info = info)
        # The fields of one inventory agree with the decision.
        inv <- bing_parse_inventory(list(charToRaw(body)), token)[[1L]]
        hit <- bb_eval_one(body, token, "/x")
        line <- if (allow) 3L else 2L
        if (obeys && selects) {
          expect_identical(hit$matched_line, line, info = info)
          expect_identical(inv$selected[[1L]], 1L, info = info)
        }
        expect_identical(line %in% inv$rules$line,
                         obeys || name %in% bb_agent, info = info)
      }
    }
  }
})

# robotstxtbing 0.5.0 spec 9.3 rule 2a, 8 and 10, from tester readings on two
# dates (`Foobar`, `Crawl-delay 5`, `2`, `.x` and a Disallow with each
# character); the other cases are the library's inference.
test_that("a line with no colon ends a run of names only with a second word", {
  ends <- c("Foobar baz" = TRUE, "Crawl-delay 5" = TRUE,
            "crawl-delay\t5" = TRUE, Foobar = FALSE, "Foobar # baz" = FALSE,
            "Disallow/x" = FALSE, "Crawl-delay" = FALSE, "Sitemap x" = FALSE,
            "Disallow x" = FALSE)
  for (token in c("bingbot", "AdIdxBot", "examplebot")) {
    for (line in names(ends)) {
      body <- paste0("User-agent: ", token, "\n", line,
                     "\nUser-agent: other\nDisallow: /x\n")
      expect_identical(bb_decides(body, token),
                       if (ends[[line]]) "allow" else "disallow",
                       info = paste(token, line))
    }
  }
})

test_that("a dot or a digit after its name still names a Bing crawler", {
  names_it <- function(token, suffix) {
    body <- paste0("User-agent: ", token, suffix, "\nDisallow: /own\n\n",
                   "User-agent: *\nDisallow: /star\n")
    own <- bb_decides(body, token, "/own") == "disallow"
    if (token != "adidxbot") {
      # Its own group and the `*` group never both apply.
      expect_identical(bb_decides(body, token, "/star"),
                       if (own) "allow" else "disallow",
                       info = paste0(token, suffix))
    }
    expect_identical(
      bing_agent_reading(charToRaw(paste0(token, suffix))) == token,
      own, info = paste0(token, suffix)
    )
    own
  }
  for (suffix in c("2", "0", "9", ".", ".x", "2.0", "2 beta")) {
    expect_true(names_it("bingbot", suffix), info = suffix)
    expect_true(names_it("adidxbot", suffix), info = suffix)
    expect_identical(bb_decides(paste0("User-agent: examplebot", suffix,
                                       "\nDisallow: /x\n"), "examplebot"),
                     "allow", info = suffix)
  }
  for (suffix in c("/2.0", " 2.0", "*", "/")) {
    expect_true(names_it("bingbot", suffix), info = suffix)
    expect_false(names_it("adidxbot", suffix), info = suffix)
  }
  for (suffix in c("x", "-2", "_2", ",2", "\u0662")) {
    expect_false(names_it("bingbot", suffix), info = suffix)
    expect_false(names_it("adidxbot", suffix), info = suffix)
  }
  expect_identical(bb_decides("User-agent: ADIDXBOT2\nDisallow: /x\n",
                              "adidxbot"), "disallow")
})

test_that("a rule with one of three more characters matches nothing on Bing", {
  blocks <- function(char, token) {
    path <- paste0("/c/", char, "/")
    row <- bb_eval_one(paste0("User-agent: ", token, "\nDisallow: ", path),
                       token, path)
    !row$url_decision
  }
  for (token in c("bingbot", "adidxbot", "examplebot")) {
    for (char in c("\u20ac", "\u2019", "\u0110")) {
      expect_false(blocks(char, token), info = paste(token, char))
    }
    # Their neighbors still match as written.
    for (char in c("\u20ab", "\u20ad", "\u2018", "\u201a", "\u010f",
                   "\u0111")) {
      expect_true(blocks(char, token), info = paste(token, char))
    }
  }
})

test_that("no other spelling of a listed name is obeyed", {
  ignored <- c(ascii_lower(c("DisallowAITraining", "Disaloww", "User-agents")),
               bb_upper(c("DisallowAITraining", "Disaloww", "User-agents")),
               "DisaLow", "Disallow-Extra", "UserAgent", "User Agent",
               "Disallows", "Disalowwx", "Dis allow", "User  agent",
               "User_agent", "Useragents")
  for (name in ignored) {
    for (body in c(paste0("User-agent: bingbot\n", name, ": /x\n"),
                   paste0(name, ": bingbot\nDisallow: /x\n"))) {
      expect_identical(bb_decides(body, "bingbot"), "allow", info = name)
    }
  }
  for (name in c("allowaitraining", "ALLOWAITRAINING", "ALLOW\u00ba",
                 "Allowe", "ALLOWEd")) {
    body <- bb_rule_file(paste0(name, ": /x"), "bingbot", TRUE)
    expect_identical(bb_decides(body, "bingbot"), "disallow", info = name)
  }
  # Blanks around the name are trimmed, as for an exact one.
  expect_identical(
    bb_decides(" Useragent\t : bingbot\n\tDisalow : /x\n", "bingbot"),
    "disallow"
  )
})

test_that("Bing's own crawlers obey the listed lines with no colon", {
  for (token in c("bingbot", "AdIdxBot", "examplebot")) {
    obeys <- bing_token_reading(token) != "canonical"
    decides <- function(lines) {
      bb_decides(paste0(paste(lines, collapse = "\n"), "\n"), token)
    }
    group <- paste("User-agent:", token)
    for (line in c(bb_rule_lines, " Disallow /x # note")) {
      allow <- grepl("Allow", line, fixed = TRUE)
      expect_identical(decides(bb_rule_file(line, token, allow)),
                       if (allow != obeys) "disallow" else "allow",
                       info = paste(token, line))
    }
    # Tied rules, in either order, and a shorter Disallow: the Allow wins.
    for (rules in list(c("Allow /x", "Disallow: /x"),
                       c("Disallow: /x", "Allow /x"),
                       c("Disallow: /", "Allow /x"))) {
      expect_identical(decides(c(group, rules)),
                       if (obeys) "allow" else "disallow",
                       info = paste(token, toString(rules)))
    }
    # Such a line ends a run of User-agent lines, as a rule does, and
    # `User-agent Other` opens a group of its own after one.
    stacked <- c(group, "Disallow /a", "User-agent: Foo", "Disallow: /x")
    expect_identical(decides(stacked), if (obeys) "allow" else "disallow",
                     info = token)
    expect_identical(decides(c(group, "Disallow: /a", "User-agent Other",
                               "Disallow: /x")),
                     if (obeys) "allow" else "disallow", info = token)
  }
})

test_that("no other line without a colon is a rule or a User-agent line", {
  for (line in bb_unread_lines) {
    body <- paste0("User-agent: bingbot\n", line, "\nDisallow: /y\n")
    expect_identical(bb_decides(body, "bingbot"), "allow", info = line)
    expect_identical(bb_decides(body, "bingbot", "/y"), "disallow",
                     info = line)
  }
  expect_identical(
    bb_decides("User-agent: bingbot\nDisallow: /x\nAllowed /x\n", "bingbot"),
    "disallow"
  )
})

test_that("the validator's line kinds are the parser's, per reading", {
  # What each line is for Bing's own crawlers. Only the correct names are read
  # by the canonical reading too.
  named <- function(names) rep(c("rule", "agent"),
                               c(length(c(bb_disallow, bb_allow)),
                                 length(bb_agent)))[match(names, bb_names)]
  exact <- c("User-agent" = "agent", Disallow = "rule", Allow = "rule")
  unread <- c("DisaLow", "User Agent", "Disallows", "allowaitraining",
              "User_agent", "Disalow\u00e9", "", "Sitemap")
  cases <- rbind(
    data.frame(line = paste0(bb_names, ": /x"), kind = named(bb_names),
               exact = FALSE),
    data.frame(line = paste0(" ", bb_names, "\t: /x #"),
               kind = named(bb_names), exact = FALSE),
    data.frame(line = paste0(names(exact), ": /x"), kind = unname(exact),
               exact = TRUE),
    data.frame(line = c(bb_rule_lines, "Disallow /a:/b", "User-agent Other"),
               kind = c(rep("rule", length(bb_rule_lines) + 1L), "agent"),
               exact = FALSE),
    data.frame(line = c(paste0(unread, ": /x"), bb_names, bb_unread_lines),
               kind = "other", exact = FALSE)
  )
  for (reading in c("canonical", "bingbot", "adidxbot")) {
    for (k in seq_len(nrow(cases))) {
      raw <- charToRaw(cases$line[[k]])
      inv <- bing_parse_inventory(list(raw), reading = reading)[[1L]]
      kind <- if (length(inv$groups$line) > 0L) {
        "agent"
      } else if (length(inv$rules$line) > 0L) {
        "rule"
      } else {
        "other"
      }
      info <- paste(reading, cases$line[[k]])
      bingbot_only <- grepl("AllowAITraining", cases$line[[k]], fixed = TRUE)
      expected <- if ((reading == "canonical" && !cases$exact[[k]]) ||
                        (reading == "adidxbot" && bingbot_only)) {
        "other"
      } else {
        cases$kind[[k]]
      }
      expect_identical(kind, expected, info = info)
      got <- bing_inventory_kinds(inv, list(raw))
      expect_identical(if (got %in% c("agent", "rule")) got else "other",
                       kind, info = info)
    }
  }
})

test_that("a body Bing's parser refuses has no line kinds", {
  # Its limits: 65,536 bytes a line, 65,536 records, 16,384 rules. No body
  # reaches the fourth, 2 MiB: the window ends before it.
  bodies <- list(
    c("User-agent: *", paste0("#", strrep("x", 65536L))),
    c("User-agent: *", rep("X: y", 65536L)),
    c("User-agent: *", rep("Disallow: /x", 16385L))
  )
  for (lines in bodies) {
    raw <- lapply(lines, charToRaw)
    inv <- bing_parse_inventory(
      list(charToRaw(paste(lines, collapse = "\n"))), reading = "canonical"
    )[[1L]]
    expect_null(inv$groups)
    expect_null(bing_inventory_kinds(inv, raw))
  }
})

test_that("an inventory is of one reading and refuses tokens of another", {
  body <- list(charToRaw("Useragent: bingbot\nDisalow: /x\n"))
  expect_identical(bing_token_reading(c("BingBot", "ADIDXBOT", "Foo", "*")),
                   c("bingbot", "adidxbot", "canonical", "canonical"))
  for (tokens in list(c("bingbot", "adidxbot"), c("bingbot", "Foo"),
                      c("Foo", "adidxbot"))) {
    expect_error(bing_parse_inventory(body, tokens),
                 class = "robotstxtr_bing_reading_mismatch")
  }
  expect_error(bing_parse_inventory(body, "Foo", reading = "bingbot"),
               class = "robotstxtr_bing_reading_mismatch")
  # The native routine refuses a mix on its own.
  expect_error(robotstxtr_bing_inventory_(body, "Foo", "bingbot"))
  expect_error(robotstxtr_bing_inventory_(body, "bingbot", "canonical"))
  # With no token the reading is Bingbot's, and so is the public inventory.
  expect_identical(bing_parse_inventory(body)[[1L]]$rules$line, 2L)
  expect_length(bing_parse_inventory(body, "Foo")[[1L]]$rules$line, 0L)
  inv <- parse_inventory_v1(body[[1L]], readers = "bing")
  expect_identical(inv$groups$line[inv$groups$reader_view == "bing"], 1L)
  expect_identical(inv$rules$line[inv$rules$status == "available"], 2L)
})

test_that("the binding refuses a reading it does not know", {
  for (reading in c("Bingbot", "generic", "")) {
    expect_error(robotstxtr_bing_inventory_(list(raw()), character(), reading),
                 "reading must be", fixed = TRUE, info = reading)
  }
})

test_that("a NUL in a field name is no misspelled name", {
  # `Dis<NUL>low` is as long as `Disalow`; line 4 makes the validator ask how
  # each reader takes the rules.
  body <- charToRaw(paste0("User-agent: bingbot\nDis~low: /\nDisalow: /x\n",
                           "Disalow: /x\n"))
  body[body == charToRaw("~")] <- as.raw(0L)
  d <- robots_validate_text(body)$diagnostics
  expect_identical(d$line[d$code == "duplicate_rule"], 4L)
  expect_identical(
    robots_evaluate_text_v1(body, "https://example.com/a", "bingbot",
                            reader = "bing")$results$url_decision, "allow"
  )
})

test_that("a file over Bing's rule limit tells the caller why", {
  # 16,384 rules are read; misspelled and colon-less ones count for every
  # token.
  file <- function(...) {
    keys <- c(...)
    paste0("User-agent: *\n", paste0(keys, ": /a\n", collapse = ""))
  }
  ask <- function(body, token) {
    robots_evaluate_text_v1(body, "https://example.com/a", token,
                            reader = "bing")$results
  }
  at_limit <- file(rep(c("Disallow", "Disalow"), 8192L))
  over <- list(file(rep("Disallow", 16385L)), file(rep("Dissallow", 16385L)),
               file(rep("Disallow", 16384L), "Disalow"),
               file(rep("Disallow", 16384L), "Allowed"),
               file(rep("Disallow", 16384L), "AllowAITraining"),
               file(rep("Disallow", 16384L), "Disallow /b"),
               paste0(file(rep("Disallow", 16384L)), "Allow /a\n"))
  for (token in c("bingbot", "adidxbot", "examplebot")) {
    expect_identical(ask(at_limit, token)$matcher_status, "evaluated",
                     info = token)
    for (body in over) {
      row <- ask(body, token)
      expect_identical(row$matcher_status, "matcher_input_limit_exceeded",
                       info = token)
      expect_identical(row$reason, "rule_limit_exceeded", info = token)
      expect_identical(row$error_class,
                       "robots_matcher_input_limit_exceeded", info = token)
      expect_identical(row$url_decision, NA_character_, info = token)
    }
  }
})

test_that("allowed_by_robots_text() keeps Google's answer for these names", {
  # It always runs Google's matcher, whose typo list is its own and folds case.
  ask <- function(body, token) {
    allowed_by_robots_text(body, "https://example.com/x",
                           token)$results$allowed
  }
  for (name in c(bb_disallow, bb_agent)) {
    body <- if (name %in% bb_agent) {
      paste0(name, ": *\nDisallow: /x\n")
    } else {
      paste0("User-agent: *\n", name, ": /x\n")
    }
    for (token in c("bingbot", "examplebot")) {
      expect_false(ask(body, token), info = name)
      expect_false(ask(ascii_lower(body), token), info = name)
    }
  }
})

# --- Compiled identity ------------------------------------------------------

test_that("the recorded Bing identity is the compiled library's", {
  compiled <- bing_native_contract_info()
  recorded <- bing_matcher_identity_v1()
  # The library doesn't know the commit it was taken from.
  expect_setequal(names(recorded), c(names(compiled), "payload_commit"))
  expect_identical(unlist(recorded[names(compiled)]), compiled)
})

# --- The window (#238) -------------------------------------------------------

# `head`, comment lines, and `tail`, whose first byte is at offset `at`
# (counted from 0, as design/crawler-fetch-probes.md counts).
bb_at <- function(at, tail, head = "User-agent: *\n") {
  left <- at - nchar(head)
  line <- paste0("#", strrep("x", 998L), "\n")
  pad <- paste0(strrep(line, left %/% 1000L - 1L))
  charToRaw(paste0(head, pad, "#", strrep("x", left - nchar(pad) - 2L), "\n",
                   tail))
}
bb_row <- function(body, path, token = "bingbot", reader = "bing") {
  robots_evaluate_text_v1(body, paste0("https://example.com", path), token,
                          reader = reader)$results
}

test_that("Bing obeys the rule at byte 500,100 and none past 512,000 (#238)", {
  # The rules Bingbot was seen to keep and to break on `rl299`.
  expect_identical(bb_row(bb_at(500100L, "Disallow: /s3/\n"), "/s3/x"
                          )$url_decision, "disallow")
  for (at in c(512000L, 530029L, 1099985L)) {
    body <- bb_at(at, "Disallow: /s4/\n")
    expect_identical(which(body == charToRaw("D")), at + 1L)
    for (token in c("bingbot", "adidxbot", "examplebot")) {
      # AdIdxBot does not read `*`, so its own group holds the rule.
      body <- bb_at(at, "Disallow: /s4/\n",
                    paste0("User-agent: ", token, "\n"))
      row <- bb_row(body, "/s4/x", token)
      expect_identical(row$url_decision, "allow", info = paste(at, token))
      expect_true(row$matcher_body_truncated)
      expect_lte(row$matcher_input_bytes, 512000L)
      expect_identical(row$policy_body_limit_bytes, 512000L)
    }
  }
})

test_that("a line the 512,000 bytes cut is dropped, as Google's is (#238)", {
  # `Disallow: /abc` ends at byte `end`, its line end left out.
  for (ending in c("", "\n", "\r\n", "\r")) {
    for (end in 511999:512003) {
      body <- bb_at(end - 14L, paste0("Disallow: /abc", ending))
      label <- paste(encodeString(ending), end)
      kept <- end <= 512000L
      row <- bb_row(body, c("/abc", "/a"))
      expect_identical(row$url_decision,
                       c(if (kept) "disallow" else "allow", "allow"),
                       label = label)
      expect_identical(row$matcher_body_truncated,
                       rep(length(body) > 512000L, 2L), label = label)
      google <- bb_row(body, "/abc", "examplebot", "google")
      same <- c("url_decision", "matcher_input_bytes",
                "matcher_body_truncated", "policy_body_limit_bytes")
      expect_identical(row[1L, same], google[same], label = label)
    }
  }
})

test_that("the other bodies of a batch keep their own length (#238)", {
  long <- bb_at(512000L, "Disallow: /\n")
  short <- charToRaw("User-agent: *\nDisallow: /\n")
  got <- match_bing_v1(list(short, long, short), "https://example.com/a",
                       "bingbot")
  expect_identical(got$url_decision, c("disallow", "allow", "disallow"))
  expect_identical(got$matcher_body_truncated, c(FALSE, TRUE, FALSE))
  expect_identical(got$matcher_input_bytes, c(26L, 512000L, 26L))
  expect_identical(attr(got, "n_parse_calls"), 2L)
})

test_that("Bing's other limits count only what it reads (#238)", {
  rules <- strrep("Disallow: /x\n", 16384L)
  tail <- c(rules = "Disallow: /x\n", line = strrep("a", 70000L),
            megabytes = strrep("#\n", 1100000L))
  for (what in names(tail)) {
    row <- bb_row(bb_at(512000L, tail[[what]],
                        paste0("User-agent: *\n", rules)), "/x")
    expect_identical(row$matcher_status, "evaluated", info = what)
    expect_identical(row$url_decision, "disallow", info = what)
  }
})

test_that("every list of Bing's lines stops at the window (#238)", {
  tail <- "User-agent: late\nDisallow: /late\nSitemap: https://e.test/s\n"
  body <- bb_at(512000L, tail, "User-agent: *\nDisallow: /a\n")
  inv <- parse_inventory_v1(body, "bing")
  expect_identical(inv$readers$view_status, "window_cut")
  expect_identical(inv$readers$body_limit_bytes, 512000L)
  expect_identical(inv$readers$input_bytes, 512000L)
  expect_match(inv$readers$note, "the package's window for Bing of 512,000")
  expect_identical(inv$rules$line, 2L)
  expect_identical(inv$groups$line, 1L)
  expect_identical(nrow(inv$other_lines), 0L)
  # The largest whole file has no such note.
  whole <- parse_inventory_v1(body[seq_len(512000L)], "bing")
  expect_identical(whole$readers$view_status, "complete")
  expect_identical(whole$readers$note, NA_character_)
  text <- robots_parse_text(body, "bing")
  expect_identical(text$rules$value, "/a")
  expect_identical(text$readers$view_status, "window_cut")
  seen <- robots_inspect_user_agents(body, backend = "bing")
  expect_identical(seen$declarations$interpretation_status,
                   c("parsed", "outside_window"))
  # Two files that differ only past the window are one file to Bing.
  same <- robots_compare_documents(
    data.frame(document_id = c("a", "b"), order = 1:2,
               text = c(rawToChar(body),
                        rawToChar(bb_at(512000L, "Disallow: /other\n",
                                        "User-agent: *\nDisallow: /a\n")))),
    tokens = "bingbot", readers = c("bing", "yandex"),
    urls = c("/late", "/other")
  )
  rules <- same$rule_changes
  expect_false(any(rules$from_reader == "bing"))
  expect_true(any(rules$from_reader == "yandex"))
})

test_that("a fetched cut that holds Bing's window reads as the whole file", {
  # The bing ruleset answers no fetched file of any length (#238).
  whole <- bb_at(600000L, "Disallow: /late\n",
                 "User-agent: *\nDisallow: /a\n")
  local_fake_ssrfr(function(req) fake_response(200L, body = whole))
  ask <- function(max_bytes, ...) {
    robots_evaluate_url_v1("https://example.com/a", "bingbot",
                           max_bytes = max_bytes, ...)$results
  }
  for (max_bytes in c(512000L, 524288L, 700000L)) {
    row <- ask(max_bytes, reader = "bing")
    expect_identical(row$policy_reason, "policy_documentation_gap",
                     info = max_bytes)
    expect_identical(row$url_decision, NA_character_, info = max_bytes)
  }
  expect_identical(ask(511999L, reader = "bing")$policy_reason,
                   "incomplete_evidence")
  # So does the bing ruleset with a matcher that has another window or none.
  expect_identical(ask(524288L, robots_policy_ruleset = "bing",
                       matcher_backend = "yandex")$policy_reason,
                   "incomplete_evidence")
  # The pair that takes the statuses as RFC 9309 does keeps a cut undecided.
  pair <- function(max_bytes) {
    ask(max_bytes, robots_policy_ruleset = "assumed_rfc9309",
        matcher_backend = "bing")
  }
  expect_identical(pair(700000L)$url_decision, "disallow")
  expect_identical(pair(524288L)$policy_reason, "incomplete_evidence")
})
