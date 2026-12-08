# ROBO-dbvmxcfw: validate_document_bytes() gathers its diagnostics as column
# chunks and builds the frame once. These pins fix what the frame holds before
# that change, for bodies that reach every emission path: values, column
# types, encoding marks, row names and row order. seam_digest() reduces a
# frame to an MD5 of its canonical text (helper-matcher-seam-pin-bukqpjli.R);
# `paste0(code, "@", line)` lists the same rows in order.

linear_join <- function(lines) {
  unlist(lapply(lines, function(line) c(line, as.raw(0x0a))),
         use.names = FALSE)
}

# Every emission path in one document: a leading BOM, a misplaced BOM, invalid
# UTF-8 in a comment and in rules (the batch), the per-line checks, the
# AI-training batch, the wildcard and tied-disallow checks, a duplicate_rule
# batch, a non-ASCII value and a line past the parser's buffer.
linear_body_main <- function() {
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  e9 <- as.raw(0xe9)
  linear_join(list(
    c(bom, charToRaw("User-agent: *")),
    charToRaw("Disallow: /private"),
    c(bom, charToRaw("Disallow: /misplaced")),
    c(charToRaw("# caf"), e9, charToRaw(" comment")),
    c(charToRaw("# more"), e9, charToRaw(" comment")),
    c(charToRaw("Disallow: /caf"), e9),
    c(charToRaw("Allow: /bad"), e9, charToRaw("x")),
    charToRaw("Disallow /missing-colon"),
    charToRaw("Dissallow: /typo"),
    charToRaw("Disalow: /typo2"),
    charToRaw("Disallowed: /prefix"),
    charToRaw("Crawl-delay: 5"),
    charToRaw("Content-Signal: search=yes"),
    charToRaw("Host: example.com"),
    charToRaw("Foo: bar"),
    charToRaw("malformed line here"),
    charToRaw("User-agent:"),
    charToRaw("Disallow: "),
    charToRaw("Allow: /a#b"),
    charToRaw("Disallow: missing-slash"),
    charToRaw("Allow: /a%2fb"),
    charToRaw("Sitemap:"),
    charToRaw("Sitemap: not a url"),
    charToRaw("Disallow: café"),
    charToRaw("User-agent: Foo.Bot"),
    charToRaw("Disallow: /dup"),
    charToRaw("Disallow: /dup"),
    charToRaw("Disallow: /dup"),
    charToRaw("Disallow: /same"),
    charToRaw("Allow: /same"),
    charToRaw("User-agent: __usage_ai_training"),
    charToRaw("User-agent: __usage_ai-training"),
    charToRaw("Disallow: /ai"),
    charToRaw("User-agent: Bot-A"),
    charToRaw("Allow: /x"),
    charToRaw("User-agent:"),
    charToRaw("Disallow: /after-empty-agent"),
    charToRaw("User-agent: Bot-C"),
    charToRaw("User-agent: __usage_ai-training"),
    charToRaw("Disallow: /z"),
    c(charToRaw("Disallow: /"), rep(charToRaw("a"), 17000L))
  ))
}

# UTF-16 text: a NUL after each character, so the rules appear only once the
# NULs are dropped (nul_byte, malformed_line and rules_after_nul_removal).
linear_body_utf16 <- function() {
  chars <- strsplit("User-agent: *\nDisallow: /x\n", "", fixed = TRUE)[[1L]]
  unlist(lapply(chars, function(ch) c(charToRaw(ch), as.raw(0L))),
         use.names = FALSE)
}

# An HTML page with a rule and no User-agent line: missing_user_agent and
# html_body are document-level rows (line NA).
linear_body_html <- function() {
  charToRaw("<!DOCTYPE html>\nDisallow: /x\n")
}

# A Disallow under `*` draws wildcard_group_not_obeyed (ROBO-frmysrfv), so
# the clean body allows everything.
linear_body_clean <- function() {
  charToRaw("User-agent: *\nAllow: /\n")
}

# The frame's row names and attribute names, as seam_digest()'s extra lines.
# identical() compares attributes as a set, so their names are sorted: the
# stored order is an implementation detail, not part of the frame's value.
linear_frame_extra <- function(frame) {
  c(
    paste("row.names", paste(.row_names_info(frame, 0L), collapse = ",")),
    paste("attributes", paste(sort(names(attributes(frame))), collapse = ","))
  )
}

linear_rows <- function(frame) {
  paste0(frame$code, "@", frame$line)
}

# robots_fetch() handlers: a redirect to another site, a 2xx body cut at
# max_bytes, and a 203 (another 2xx, which keeps its body).
linear_redirect_handler <- function(req) {
  if (identical(req$url, "http://example.com/robots.txt")) {
    fake_response(301L, url = req$url,
                  headers = list(Location = "http://example.net/robots.txt"))
  } else {
    fake_response(200L, url = req$url,
                  headers = list(`Content-Type` = "text/plain"),
                  body = charToRaw("User-agent: *\nDisallow: private\n"))
  }
}

linear_cut_body <- function() {
  charToRaw(paste0("User-agent: *\n", strrep("Disallow: x\n", 20L)))
}

linear_fetch_body <- function(status, body) {
  function(req) fake_response(status, url = req$url, body = body)
}

test_that("the frame of a body on every emission path is pinned", {
  d <- robots_validate_text(linear_body_main())$diagnostics
  expect_identical(
    linear_rows(d),
    c(
      "byte_order_mark@1",
      "misplaced_byte_order_mark@3",
      "invalid_utf8_comment@4",
      "invalid_utf8_comment@5",
      "invalid_utf8@6",
      "invalid_utf8@7",
      "malformed_line@16",
      "line_too_long@41",
      "unknown_directive@3",
      "accepted_missing_colon@8",
      "accepted_directive_typo@9",
      "accepted_directive_typo@10",
      "accepted_directive_prefix@11",
      "unsupported_directive@12",
      "content_signal_directive@13",
      "unsupported_directive@14",
      "unknown_directive@15",
      "empty_user_agent@17",
      "rule_without_user_agent@18",
      "empty_rule_value@18",
      "rule_without_user_agent@19",
      "rule_cut_by_comment@19",
      "rule_without_user_agent@20",
      "rule_missing_leading_slash@20",
      "rule_without_user_agent@21",
      "rule_lowercase_escape@21",
      "empty_sitemap_value@22",
      "invalid_sitemap_url@23",
      "rule_without_user_agent@24",
      "rule_missing_leading_slash@24",
      "empty_user_agent@36",
      "rule_without_user_agent@37",
      "user_agent_cut@25",
      "ai_training_token_near_miss@31",
      "ai_training_preference@32",
      "ai_training_preference@39",
      "wildcard_disallows_not_inherited@25",
      "wildcard_rules_not_inherited@25",
      "wildcard_disallows_not_inherited@31",
      "wildcard_disallows_not_inherited@34",
      "wildcard_disallows_not_inherited@38",
      "wildcard_group_not_obeyed@1",
      "disallow_tied_by_allow@29",
      "duplicate_rule@27",
      "duplicate_rule@28",
      "rule_prefix_sibling@9"
    )
  )
  # ROBO-otomgbge: `/typo` (line 9) also matches `/typo2` (line 10); without
  # that row the frame is the one pinned before.
  # ROBO-lgoehhhq: the three digests here moved only with the message of
  # accepted_directive_prefix@11, which no longer says Bing and Yandex
  # ignore the key.
  # ROBO-dkkbwzur: the first digest moved only with the message of
  # rule_prefix_sibling@9, which no longer advises a narrower spelling.
  # ROBO-xekipkgh: the three digests here moved only with the message of
  # accepted_directive_prefix@11, which now says Google applies it to `*`
  # and that no crawler operator documents the key.
  # ROBO-wjdzqtcu: the three digests here moved with the message of
  # byte_order_mark@1, which now says what Bing Webmaster Tools' tester lost
  # (the User-agent line on line 1, with its group's rules). The check below
  # puts the old message back and gets the first digest pinned before, which
  # proves that row's message is the only change to the frame; the second
  # and third digests are taken from that same frame, with rows dropped or a
  # sentence trimmed that the change does not touch, so they moved with it.
  # Then with ROBO-frmysrfv: the four digests here moved only with its
  # wildcard_group_not_obeyed@1 row and the sentence user_agent_cut@25
  # gains on RFC 9309's product token; without them each frame gives the
  # digest pinned before.
  # ROBO-ljqhrlgx: the four digests here moved only with the message of
  # wildcard_group_not_obeyed@1, whose inferred sentence now lists the
  # `ChatGPT`, `OpenAI` and `OAI` groups probed on 2026-12-07; with the old
  # sentence put back the frame gives the digest pinned before.
  expect_identical(seam_digest(d, linear_frame_extra(d)),
                   "94c77efad28a677ee43721fe73283b67")
  star <- d$code == "wildcard_group_not_obeyed"
  expect_identical(linear_rows(d)[star], "wildcard_group_not_obeyed@1")
  probed <- paste0("`ChatGPT-User`, `GPTBot`, `ChatGPT`, `OpenAI`, `OAI` ",
                   "and `*`")
  unprobed <- d
  unprobed$message[star] <- sub(probed, "`ChatGPT-User`, `GPTBot` and `*`",
                                d$message[star], fixed = TRUE)
  expect_identical(seam_digest(unprobed, linear_frame_extra(unprobed)),
                   "4bd35edcb12586bea8c47bfac125af4f")
  bom <- d$code == "byte_order_mark"
  expect_identical(linear_rows(d)[bom], "byte_order_mark@1")
  before <- d
  before$message[bom] <- paste0("A UTF-8 byte-order mark is present; the ",
                                "Google-compatible parser skips it.")
  expect_identical(seam_digest(before, linear_frame_extra(before)),
                   "c5e31e8a01caf0cb8f79bc8d5eb076da")
  d <- d[d$code != "rule_prefix_sibling", , drop = FALSE]
  rownames(d) <- NULL
  expect_identical(
    # ROBO-txnzyugl: user_agent_cut@25 is info with the effect stated, and
    # wildcard_rules_not_inherited@25 names `Foo.Bot` as written.
    # ROBO-pbwijkdq: the lost `*` Disallows are warnings at 25, 31, 34 and
    # 38, and the four groups share one info row for the lost Allow.
    # ROBO-zqyqbudf: both rows at 25 name the cut `Foo.Bot`, and only they
    # gain a sentence on Google's reading of it.
    seam_digest(d, linear_frame_extra(d)),
    "219463a0e5463c904022ae9b9371a194"
  )
  # Without that sentence the frame is the one ROBO-zqyqbudf started from,
  # but for the byte_order_mark@1 message (ROBO-wjdzqtcu) and the
  # wildcard_group_not_obeyed@1 message (ROBO-ljqhrlgx): the two rows at
  # 25 are the only change, and only their message changed.
  note <- paste0(" Google's matcher reads only a product token from ",
                 "`Foo.Bot` (line 25) and takes the agent to be that token; ",
                 "see the user_agent_cut row.")
  noted <- endsWith(d$message, note)
  expect_identical(linear_rows(d)[noted],
                   c("wildcard_disallows_not_inherited@25",
                     "wildcard_rules_not_inherited@25"))
  old <- d
  old$message[noted] <- substr(old$message[noted], 1L,
                               nchar(old$message[noted]) - nchar(note))
  expect_identical(
    seam_digest(old, linear_frame_extra(old)),
    "e178daf1d667fcdb4aa5d3dc956b0f2e"
  )
})

test_that("the frame of a NUL-bearing UTF-16 body is pinned", {
  d <- robots_validate_text(linear_body_utf16())$diagnostics
  expect_identical(
    linear_rows(d),
    c("nul_byte@1", "nul_byte@2", "nul_byte@3", "malformed_line@1",
      "utf16_or_utf32_encoding@NA", "rules_after_nul_removal@NA")
  )
  # The rules_after_nul_removal wording moved with ROBO-pvqrfvol, and
  # ROBO-cvpkzckn added the utf16_or_utf32_encoding row; without it, the
  # frame is the one pinned before.
  expect_identical(
    seam_digest(d, linear_frame_extra(d)),
    "1f6656374fa8267032d988e722fba5ff"
  )
  old <- d[d$code != "utf16_or_utf32_encoding", , drop = FALSE]
  rownames(old) <- NULL
  expect_identical(
    seam_digest(old, linear_frame_extra(old)),
    "87e9c2a1fdbd59ad78f1279e885c5a60"
  )
})

test_that("an HTML page with rules and no User-agent is pinned", {
  d <- robots_validate_text(linear_body_html())$diagnostics
  expect_identical(
    linear_rows(d),
    c("accepted_missing_colon@1", "unknown_directive@1",
      "rule_without_user_agent@2", "missing_user_agent@NA",
      "html_body@NA")
  )
  expect_identical(
    seam_digest(d, linear_frame_extra(d)),
    "0e6edea3cb111180a2ab31dffb2b50c9"
  )
})

test_that("a body with no diagnostics gives the empty frame", {
  d <- robots_validate_text(linear_body_clean())$diagnostics
  expect_identical(d, empty_validation_diagnostics())
})

test_that("the former clean body gives one wildcard_group_not_obeyed info", {
  # `User-agent: *` with a Disallow of some paths (ROBO-frmysrfv R2).
  d <- robots_validate_text(
    charToRaw("User-agent: *\nDisallow: /private\n")
  )$diagnostics
  expect_identical(linear_rows(d), "wildcard_group_not_obeyed@1")
  expect_identical(d$severity, "info")
  expect_identical(d$line, 1L)
})

test_that("an empty body's no_rules row is pinned", {
  d <- robots_validate_text(raw())$diagnostics
  expect_identical(linear_rows(d), "no_rules@NA")
  expect_identical(
    seam_digest(d, linear_frame_extra(d)),
    "145d3aa3cfa14341c11f1443547549ab"
  )
})

test_that("a fetch through a redirect keeps its redirect row in place", {
  local_fake_ssrfr(linear_redirect_handler)
  d <- robots_validate_url("http://example.com/page")$diagnostics
  expect_identical(
    linear_rows(d),
    c("rule_missing_leading_slash@2", "wildcard_group_not_obeyed@1",
      "redirect_cross_site@NA")
  )
  # Then with ROBO-frmysrfv's wildcard_group_not_obeyed@1 row; without it
  # the digest is the one pinned before.
  expect_identical(
    seam_digest(d, linear_frame_extra(d)),
    "a088b3f9f2137bb14370912b94c6cb23"
  )
})

test_that("a 2xx body cut at max_bytes keeps its document-level row", {
  local_fake_ssrfr(linear_fetch_body(200L, linear_cut_body()))
  d <- robots_validate_url("http://example.com/page",
                           max_bytes = 60L)$diagnostics
  expect_identical(
    linear_rows(d),
    c("rule_missing_leading_slash@2", "rule_missing_leading_slash@3",
      "rule_missing_leading_slash@4", "body_truncated@NA")
  )
  # ROBO-aswiwvuu: body_truncated names one more skipped check; only its
  # message moved. ROBO-frmysrfv: it names three more (the AI-reader group
  # checks); again only its message moved. ROBO-zhoqyxnx: it names
  # query_slash_encoded; only its message moved.
  expect_identical(
    seam_digest(d, linear_frame_extra(d)),
    "186ea5abb02425f417c1782c5d40f54d"
  )
})

test_that("a 203 robots.txt keeps its info row beside its rules", {
  local_fake_ssrfr(linear_fetch_body(
    203L, charToRaw("User-agent: *\nDisallow: x\n")
  ))
  d <- robots_validate_url("http://example.com/page")$diagnostics
  expect_identical(
    linear_rows(d),
    c("rule_missing_leading_slash@2", "wildcard_group_not_obeyed@1",
      "acquisition_http_other_2xx@NA")
  )
  # Then with ROBO-frmysrfv's wildcard_group_not_obeyed@1 row; without it
  # the digest is the one pinned before.
  expect_identical(
    seam_digest(d, linear_frame_extra(d)),
    "93445194de02c11da0b5c70eb73a44eb"
  )
})

test_that("a non-ASCII directive name keeps its UTF-8 encoding mark", {
  # The only value of the pinned frames marked UTF-8: the directive is
  # `action`, read through validation_ascii_action(), and keeps its mark.
  body <- charToRaw("User-agent: *\nCafé: /x\n")
  d <- robots_validate_text(body)$diagnostics
  expect_identical(linear_rows(d), c("unknown_directive@2", "no_rules@NA"))
  expect_identical(Encoding(d$directive), c("UTF-8", "unknown"))
  expect_identical(
    seam_digest(d, linear_frame_extra(d)),
    "29b7356bf39d00ceaff21bf1903a32b4"
  )
})

# Counts the calls to validation_diagnostic(), each passed to the real builder.
linear_count_builds <- function(env = parent.frame()) {
  built <- validation_diagnostic
  calls <- new.env(parent = emptyenv())
  calls$n <- 0L
  local_mocked_bindings(
    validation_diagnostic = function(...) {
      calls$n <- calls$n + 1L
      built(...)
    },
    .package = "robotstxtr",
    .env = env
  )
  calls
}

test_that("the frame is built once, however many warnings there are", {
  # One builder call per body, whatever the number of rows (ROBO-dbvmxcfw).
  calls <- linear_count_builds()
  n <- 2000L
  rules <- paste0("Disallow: x", seq_len(n), collapse = "\n")
  d <- robots_validate_text(charToRaw(paste0("User-agent: *\n", rules, "\n")))
  expect_identical(calls$n, 1L)
  # The last row is ROBO-frmysrfv's wildcard_group_not_obeyed, on line 1.
  expect_identical(nrow(d$diagnostics), n + 1L)
  expect_identical(d$diagnostics$code,
                   c(rep("rule_missing_leading_slash", n),
                     "wildcard_group_not_obeyed"))
  expect_identical(d$diagnostics$line, c(seq.int(2L, n + 1L), 1L))
})

test_that("the batches and document-level rows share that one build", {
  calls <- linear_count_builds()
  d <- robots_validate_text(linear_body_main())$diagnostics
  expect_identical(calls$n, 1L)
  # 45 with ROBO-otomgbge's rule_prefix_sibling row, 46 with
  # ROBO-frmysrfv's wildcard_group_not_obeyed row.
  expect_identical(nrow(d), 46L)
})

# ROBO-aswiwvuu: the valueless-key check's worst case. `n` `?name=`
# Disallows in one group naming `n / 10` crawlers, each with a group of its
# own, so every candidate is read once per class: the reads alone would
# grow with `n` squared, and slash_budget() keeps them linear.
linear_valueless <- function(n) {
  k <- seq_len(n)
  bots <- seq_len(n %/% 10L)
  paste0(paste0("User-agent: bot", bots, "\n", collapse = ""),
         paste0("Disallow: /*?p", k, "=\n", collapse = ""), "\n",
         paste0("User-agent: bot", bots, "\nDisallow: /z", bots, "\n",
                collapse = "\n"))
}

# Best of five runs, so a loaded machine cannot fail the ratio.
linear_best <- function(expr_fn) {
  min(vapply(1:5, function(i) system.time(expr_fn())[["elapsed"]], 0))
}

linear_groups <- function(body) {
  validation_groups(as.data.frame(
    robotstxtr_validation_parse_(charToRaw(body)), stringsAsFactors = FALSE
  ))
}

test_that("the valueless-key check stays linear across many classes", {
  skip_on_cran()
  # Past the budget the check stops: one stop row, no row of its own.
  d <- robots_validate_text(linear_valueless(1000L))$diagnostics
  stop <- d$message[d$code == "rule_check_stopped"]
  expect_length(grep("query parameter name and '='", stop, fixed = TRUE), 1L)
  expect_false("rule_query_parameter_valueless" %in% d$code)
  skip_timing_tier()
  # The check alone: the whole validator also runs other checks on this
  # shape.
  small_groups <- linear_groups(linear_valueless(1000L))
  large_groups <- linear_groups(linear_valueless(4000L))
  small <- linear_best(function() query_valueless_diagnostics(small_groups))
  large <- linear_best(function() query_valueless_diagnostics(large_groups))
  expect_lt(large, 8 * max(small, 0.05))
})
