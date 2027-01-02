# Behavioral coverage for validator advisory families: versioned Claude
# tokens, directive-in-value shapes, near-miss directives, joined groups,
# render resources, query-parameter twins, BOM positions, allow-reopens
# witnesses, cut-token duplicate rules, URL placeholders, prefix-key states,
# end-anchor queries, lookalike cuts, full-URL rule values, RSL license
# scopes, repeated-group merges, percent-escape diagnostics, and Sitemap
# value diagnostics.

skip_on_cran()

val_codes <- function(txt, ...) {
  robots_validate_text(txt, ...)$diagnostics$code
}

test_that("versioned Claude tokens and lookalike cuts emit expected rows", {
  txt <- paste(
    "User-agent: ClaudeBot/1.0",
    "Disallow: /a",
    "",
    "User-agent: Claude-User/2.0",
    "Disallow: /b",
    "",
    "User-agent: Claude-SearchBot/1.0",
    "Allow: /",
    "",
    "User-agent: Googlebot/2.1",
    "Disallow: /g",
    "",
    "User-agent: GPTBot/1.0",
    "Disallow: /o",
    "",
    "User-agent: *",
    "Disallow: /star",
    sep = "\n"
  )
  d <- robots_validate_text(txt)$diagnostics
  expect_true("user_agent_cut" %in% d$code)
  expect_true("wildcard_disallows_not_inherited" %in% d$code)
})

test_that("directive-in-value, near-miss, and prefix-key shapes diagnose", {
  txt <- paste(
    "User-agent: * Disallow: /inline",
    "Disallow: /a Allow: /b",
    "Allow: /c Disallow: /d",
    "Disallow: /e User-agent: FooBot",
    "Disalow: /typo1",
    "Alow: /typo2",
    "User-agnet: BarBot",
    "Sitempa: https://example.com/s.xml",
    "Crawl-dealy: 5",
    "Noindxe: /x",
    "Disallow: /dup",
    "Disallow-extra: /dup",
    "Allow: /tie",
    "Disallow-extra: /tie",
    "Disallow-extra: /fresh",
    sep = "\n"
  )
  codes <- val_codes(txt)
  expect_true("directive_in_value" %in% codes)
  expect_true("accepted_directive_typo" %in% codes)
  expect_true("accepted_directive_prefix_redundant" %in% codes)
  expect_true("unknown_directive" %in% codes)
})

test_that("BOM before different first-line kinds emits byte_order_mark", {
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  bodies <- list(
    c(bom, charToRaw("User-agent: *\nDisallow: /a\n")),
    c(bom, charToRaw("# comment\nUser-agent: *\nDisallow: /a\n")),
    c(bom, charToRaw("\nUser-agent: *\nDisallow: /a\n")),
    c(bom, charToRaw("Sitemap: https://example.com/s.xml\nUser-agent: *\n")),
    c(bom, charToRaw("Disallow: /orphan\n"))
  )
  for (b in bodies) {
    expect_true("byte_order_mark" %in% val_codes(b))
  }
})

test_that("joined groups, repeated-group merges, and cut-duplicate rules", {
  txt_join <- paste(
    "User-agent: BotA",
    "Sitemap: https://example.com/s.xml",
    "User-agent: BotB",
    "Disallow: /a",
    "",
    "User-agent: BotC",
    "Crawl-delay: 5",
    "User-agent: BotD",
    "Disallow: /b",
    "",
    "User-agent: BotE",
    "",
    "User-agent: BotF",
    "Disallow: /c",
    sep = "\n"
  )
  codes_join <- val_codes(txt_join)
  expect_true("user_agent_joined_across_directive" %in% codes_join)
  expect_true("user_agent_joined_across_blank" %in% codes_join)

  txt_merge <- paste(
    "User-agent: Foo/1.0",
    "Disallow: /shared",
    "",
    "User-agent: *",
    "Disallow: /star",
    "",
    "User-agent: Foo/2.0",
    "Disallow: /shared",
    "Allow: /open",
    "",
    "User-agent: BarBot",
    "Disallow: /x",
    "",
    "User-agent: BarBot",
    "Allow: /x",
    sep = "\n"
  )
  codes_merge <- val_codes(txt_merge)
  expect_true("user_agent_repeated_group" %in% codes_merge)
  expect_true("duplicate_rule" %in% codes_merge)
})

test_that("render resources, query twins, allow-reopens, and end-anchors", {
  txt <- paste(
    "User-agent: *",
    "Disallow: /*.js",
    "Disallow: /*.css$",
    "Disallow: /assets/*.woff2",
    "Disallow: /*?utm_source=",
    "Disallow: /*&utm_source=",
    "Disallow: /*?sort=*",
    "Disallow: /c",
    "Allow: /*/x/",
    "Disallow: /search?*",
    "Allow: /search?page=1",
    "Disallow: /a?x=1",
    "Disallow: /a?y=2",
    "Allow: /a?x=1&y=2",
    "Disallow: /page$",
    "Disallow: /item?id=1$",
    "",
    "User-agent: Googlebot",
    "Disallow: /app.js",
    "Disallow: /docs$",
    "Allow: /docs?v=2",
    sep = "\n"
  )
  codes <- val_codes(txt)
  expect_true("rule_render_resource_blocked" %in% codes)
  expect_true("rule_query_parameter_position" %in% codes)
  expect_true("rule_query_parameter_valueless" %in% codes)
  expect_true("allow_reopens_through_query" %in% codes)
  expect_true("rule_end_anchor_query" %in% codes)
})

# Fails only where the session is not UTF-8, so the gate's short C run
# (.fleet-ci.yml, gate_locale_tests) is what guards it: there a witness line
# that holds a raw byte became `<c3>` text on its way into the matcher, no
# longer matched, and its rows were lost.
test_that("a rule with a raw non-ASCII byte keeps its rows in any locale", {
  body <- c(charToRaw("User-agent: *\nDisallow: /caf"), as.raw(c(0xc3, 0xa9)),
            charToRaw("$\n"))
  d <- robots_validate_text(body)$diagnostics
  expect_match(d$message[d$code == "rule_end_anchor_query"],
               "blocks '/caf%C3%A9' but not '/caf%C3%A9?x=1'", fixed = TRUE)
})

test_that("placeholders, full URLs, percent escapes, RSL, and sitemaps", {
  txt <- paste(
    "License: https://example.com/top-license.xml",
    "Sitemap:",
    "Sitemap: /relative.xml",
    "Sitemap: gopher://example.com/s.xml",
    "Sitemap: http://127.0.0.1/s.xml",
    "Sitemap: https://other.test/s.xml",
    "",
    "User-agent: *",
    "License: https://example.com/group-license.xml",
    "Disallow: /{id}",
    "Disallow: /:slug",
    "Disallow: /<page>",
    "Disallow: /[cat]",
    "Disallow: https://example.com/private",
    "Disallow: http://other.test/secret",
    "Disallow: //cdn.example.com/x",
    "Disallow: /bad%2",
    "Disallow: /bad%ZZ",
    "Disallow: /a%2Fb?url=https%3A%2F%2Fexample.com",
    "Disallow: /search?path=/x",
    "Disallow: /*?redir=https%3A%2F%2F",
    sep = "\n"
  )
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = txt)
  })
  val <- robots_validate_url("https://example.com/robots.txt")
  codes <- val$diagnostics$code
  expect_true("rsl_license_directive" %in% codes)
  expect_true("empty_sitemap_value" %in% codes)
  expect_true("invalid_sitemap_url" %in% codes)
  expect_true("unsupported_sitemap_scheme" %in% codes)
  expect_true("sitemap_internal_host" %in% codes)
  expect_true("sitemap_cross_site" %in% codes)
  expect_true("rule_missing_leading_slash" %in% codes)
  expect_true("rule_invalid_percent_escape" %in% codes)
  expect_true("query_slash_encoded" %in% codes)
})

test_that("encoded placeholders, slash pairs under cut merges, render rules", {
  txt <- paste(
    "User-agent: Foo/1.0",
    "Disallow: /dir",
    "Disallow: /dir/",
    "Disallow: /pref",
    "Disallow: /pref/sub",
    "Disallow: /%7bid%7d",
    "Disallow: /[%7bslug%7d]",
    "Disallow: /%7BID%7D",
    "Disallow: /*.js",
    "Allow: /ok.js",
    "Disallow: /*?k=",
    "Disallow: /*&k=",
    "Disallow: /end$",
    "Allow: /end?a=1",
    "",
    "User-agent: Foo/2.0",
    "Disallow: /other",
    "Allow: /dir/",
    "Allow: /pref/sub",
    "Disallow: /*?k=",
    "Disallow: /end$",
    sep = "\n"
  )
  codes <- val_codes(txt)
  expect_true("rule_slash_pair" %in% codes)
  expect_true("rule_query_parameter_position" %in% codes)
  expect_true("rule_render_resource_blocked" %in% codes)
  expect_true("rule_end_anchor_query" %in% codes)
  expect_true("rule_lowercase_escape" %in% codes)

  # Multibyte UTF-8 sequence in User-agent value right after ASCII token.
  raw_ua <- c(
    charToRaw("User-agent: Googlebot"),
    as.raw(c(0xe2, 0x80, 0x90)),
    charToRaw("Image\nDisallow: /a\n")
  )
  expect_true("user_agent_cut" %in% val_codes(raw_ua))
})

test_that("percent placeholders, multi-wildcard groups, partial end-anchors", {
  # Invalid percent escapes shaped like template placeholders (%s, [%s], %2f%s)
  txt_ph <- paste(
    "User-agent: *",
    "Disallow: /%s",
    "Disallow: /[%s]",
    "Disallow: /%2f%s",
    "Disallow: /[%2f%s]",
    "Disallow: /%2F%d",
    sep = "\n"
  )
  expect_true("rule_invalid_percent_escape" %in% val_codes(txt_ph))

  # Two separate User-agent: * groups plus a named group (wildcard_group_labels)
  txt_wc <- paste(
    "User-agent: *",
    "Disallow: /a",
    "",
    "User-agent: BotA",
    "Allow: /b",
    "",
    "User-agent: *",
    "Disallow: /c",
    sep = "\n"
  )
  codes_wc <- val_codes(txt_wc)
  expect_true("wildcard_rules_not_inherited" %in% codes_wc ||
                "wildcard_disallows_not_inherited" %in% codes_wc)

  # Stacked group with end-anchor where Allow opens only one of two crawlers
  txt_ea <- paste(
    "User-agent: BotA",
    "User-agent: BotB",
    "Disallow: /page$",
    "",
    "User-agent: BotA",
    "Allow: /page",
    sep = "\n"
  )
  expect_true("rule_end_anchor_query" %in% val_codes(txt_ea))

  # Render-resource rule alongside other rules in the same group
  txt_rr <- paste(
    "User-agent: *",
    "Disallow: /assets/",
    "Disallow: /*.js",
    "Disallow: /*.css",
    "Allow: /assets/public.css",
    sep = "\n"
  )
  expect_true("rule_render_resource_blocked" %in% val_codes(txt_rr))
})

test_that("multi-directive values, joined-engine splits, buffer-cut UTF-8", {
  # Multiple directive keys embedded in one value, with and without *
  txt_div <- paste(
    paste(
      "User-agent: FooBot Disallow: /a Allow: /b",
      "Sitemap: https://example.com/s.xml"
    ),
    "Sitemap: https://example.com/x.xml Disallow: /c",
    "Disallow: /d Disallow: /e Allow: /f",
    sep = "\n"
  )
  expect_true("directive_in_value" %in% val_codes(txt_div))

  # Joined-group cases separating Bing and Yandex breaks
  txt_je <- paste(
    "User-agent: BotA",
    "# comment between stacked agents",
    "User-agent: BotB",
    "Disallow: /a",
    "",
    "User-agent: BotC",
    "Host: example.com",
    "User-agent: BotD",
    "Disallow: /b",
    "",
    "User-agent: BotE",
    "UnrelatedLine",
    "User-agent: BotF",
    "Disallow: /c",
    sep = "\n"
  )
  expect_true("user_agent_joined_across_directive" %in% val_codes(txt_je) ||
                "malformed_line" %in% val_codes(txt_je))

  # Line exceeding Google's 16,664-byte line buffer with multibyte UTF-8 at cut
  pad <- paste0("User-agent: BotA ", strrep("x", 16645L))
  raw_cut <- c(
    charToRaw(pad), as.raw(c(0xe2, 0x80, 0x94)), charToRaw("z\nDisallow: /a\n")
  )
  codes_cut <- val_codes(raw_cut)
  expect_true("line_too_long" %in% codes_cut)
  expect_true("user_agent_cut" %in% codes_cut)
})

test_that("work-budget exhaustion emits rule_check_stopped across families", {
  grid <- expand.grid(letters[1:12], letters[1:13])
  bots <- sprintf("bot%s", apply(grid, 1, paste0, collapse = ""))
  k <- seq_len(150L)
  txt_big <- paste0(
    paste0("User-agent: ", bots, "\n", collapse = ""),
    paste0("Disallow: /d", k, "\nDisallow: /d", k, "/\n", collapse = ""),
    paste0("Disallow: /p", k, "\nDisallow: /p", k, "/s\n", collapse = ""),
    paste0("Disallow: /*/f", k, ".js\n", collapse = ""),
    paste0("Disallow: /c", k, "\nAllow: /*/x", k, "/\n", collapse = ""),
    paste0("Disallow: /e", k, "$\n", collapse = ""), "\n",
    paste0("User-agent: ", bots, "\nDisallow: /z", k, "\n", collapse = "\n")
  )
  codes_big <- val_codes(txt_big)
  expect_true("rule_check_stopped" %in% codes_big)
})

test_that("robots_validate_url records unavailable HTTP and transport rows", {
  router <- fake_router(list(
    "http://s404.test/robots.txt" = function(req) {
      fake_response(404L, body = "")
    },
    "http://s429.test/robots.txt" = function(req) {
      fake_response(429L, body = "")
    },
    "http://s500.test/robots.txt" = function(req) {
      fake_response(500L, body = "")
    },
    "http://s204.test/robots.txt" = function(req) {
      fake_response(204L, body = "")
    }
  ))
  local_fake_ssrfr(router$handler)

  urls <- c(
    "http://s404.test/robots.txt",
    "http://s429.test/robots.txt",
    "http://s500.test/robots.txt",
    "http://s204.test/robots.txt",
    "http://127.0.0.1/robots.txt"
  )
  v <- robots_validate_url(urls)
  expect_true("acquisition_missing" %in% v$diagnostics$code)
  expect_true("acquisition_http_429" %in% v$diagnostics$code)
  expect_true("acquisition_http_5xx" %in% v$diagnostics$code)
  expect_true("acquisition_http_other_2xx" %in% v$diagnostics$code)
  expect_true("acquisition_safety_refused" %in% v$diagnostics$code)
})

# --- Whole reports of odd bodies (design/edge-case-catalog.md) --------------

# Every row of the report, as `code@line` in the order given; a row about the
# whole document has the line NA.
val_rows <- function(body) {
  d <- robots_validate_text(body)$diagnostics
  sprintf("%s@%s", d$code, d$line)
}

val_bytes <- function(...) {
  parts <- lapply(list(...), function(p) if (is.raw(p)) p else charToRaw(p))
  unlist(parts, use.names = FALSE)
}

val_check_rows <- function(cases) {
  for (name in names(cases)) {
    expect_identical(val_rows(cases[[name]][[1L]]), cases[[name]][[2L]],
                     label = name)
  }
}

test_that("a body that holds no rule draws no_rules alone", {
  # RFC 9309 section 2.2.1: with no group, or an empty one, no rules apply.
  sitemap <- "Sitemap: https://example.com/sitemap.xml\n"
  val_check_rows(list(
    blank = list("  \n\t\n \r\n", "no_rules@NA"),
    comments = list("# nothing to see\n# still nothing\n", "no_rules@NA"),
    sitemap = list(sitemap, "no_rules@NA"),
    comments_and_sitemap = list(
      paste0("# site map below\n", sitemap, "# end\n"), "no_rules@NA"
    ),
    user_agent_only = list("User-agent: *\n", "no_rules@NA")
  ))
})

test_that("a byte that hides a directive is reported with what it costs", {
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  val_check_rows(list(
    bom_before_only_rule = list(
      val_bytes("User-agent: *\n", bom, "Disallow: /a\n"),
      c("misplaced_byte_order_mark@2", "unknown_directive@2", "no_rules@NA")
    ),
    bom_before_user_agent = list(
      val_bytes("User-agent: *\nDisallow: /a\n\n", bom,
                "User-agent: FooBot\nDisallow: /b\n"),
      c("misplaced_byte_order_mark@4", "unknown_directive@4",
        "wildcard_group_not_obeyed@1")
    ),
    bom_doubled = list(
      val_bytes(bom, bom, "User-agent: *\nDisallow: /a\n"),
      c("byte_order_mark@1", "misplaced_byte_order_mark@1",
        "unknown_directive@1", "rule_without_user_agent@2",
        "missing_user_agent@NA")
    ),
    invalid_utf8_key = list(
      val_bytes("User-agent: *\nDis", as.raw(0xff), "allow: /a\n"),
      c("invalid_utf8@2", "unknown_directive@2", "no_rules@NA")
    )
  ))
})

test_that("a UTF-16 body names its NULs, its encoding and the hidden rule", {
  text <- charToRaw("User-agent: *\nDisallow: /a\n")
  nul <- raw(length(text))
  le <- as.vector(rbind(text, nul))
  be <- as.vector(rbind(nul, text))
  hidden <- c("utf16_or_utf32_encoding@NA", "rules_after_nul_removal@NA")
  val_check_rows(list(
    le_bom = list(
      c(as.raw(c(0xff, 0xfe)), le),
      c(paste0("nul_byte@", 1:3), "invalid_utf8@1", "malformed_line@1", hidden)
    ),
    le = list(le, c(paste0("nul_byte@", 1:3), "malformed_line@1", hidden)),
    be_bom = list(
      c(as.raw(c(0xfe, 0xff)), be),
      c(paste0("nul_byte@", 1:2), "invalid_utf8@1", "malformed_line@1", hidden)
    )
  ))
})

test_that("a well-formed named group draws nothing", {
  # RFC 9309 section 2.2: stacked User-agent lines, a blank line inside a
  # group and (section 2.2.4) a Sitemap line between two rules are all valid.
  val_check_rows(list(
    shared = list(
      "User-agent: FooBot\nUser-agent: BarBot\nDisallow: /x\n", character()
    ),
    user_agent_after_rule = list(
      "User-agent: FooBot\nDisallow: /x\nUser-agent: BarBot\nDisallow: /y\n",
      character()
    ),
    blank_in_group = list("User-agent: FooBot\n\nDisallow: /x\n", character()),
    sitemap_in_group = list(
      paste0("User-agent: FooBot\nDisallow: /x\n",
             "Sitemap: https://example.com/sitemap.xml\nDisallow: /y\n"),
      character()
    )
  ))
})

test_that("valid spellings of a `*` group draw only the note on its readers", {
  # wildcard_group_not_obeyed is about who reads `*`, not how it is written.
  note <- "wildcard_group_not_obeyed@1"
  star <- function(...) {
    list(paste0("User-agent: *\n", paste0(c(...), "\n", collapse = "")), note)
  }
  val_check_rows(list(
    crlf = list("User-agent: *\r\nDisallow: /a\r\n", note),
    cr = list("User-agent: *\rDisallow: /a\rDisallow: /b\r", note),
    mixed = list("User-agent: *\r\nDisallow: /a\rDisallow: /b\nDisallow: /c",
                 note),
    no_final_newline = list("User-agent: *\nDisallow: /a", note),
    trailing_blanks = list("User-agent: * \nDisallow: /a \t\n", note),
    inline_comment = list(
      "User-agent: * # everyone\nDisallow: /a # private\n", note
    ),
    space_before_colon = list("User-agent : *\nDisallow : /a\n", note),
    indented = list("  User-agent: *\n\tDisallow: /a\n", note),
    upper_case_keys = list("USER-AGENT: *\nDISALLOW: /a\n", note),
    escaped_utf8 = star("Disallow: /caf%C3%A9"),
    escaped_slash = star("Disallow: /a%2Fb"),
    raw_slash = star("Disallow: /a/b"),
    tilde = star("Disallow: /~joe"),
    upper_case_path = star("Disallow: /Private"),
    double_star = star("Disallow: /a**b"),
    star_dollar = list(
      "User-agent: *\nDisallow: /*$\n", c("search_crawlers_blocked@2", note)
    ),
    longer_star = star("Disallow: /p", "Allow: /p*")
  ))
  last <- function(body) robots_validate_text(body)$documents$final_newline
  expect_false(last("User-agent: *\nDisallow: /a"))
  expect_true(last("User-agent: *\nDisallow: /a\n"))
})

test_that("odd `$` rules, agent names and joined groups keep their lines", {
  val_check_rows(list(
    lone_dollar = list(
      "User-agent: *\nDisallow: $\n",
      c("rule_missing_leading_slash@2", "wildcard_group_not_obeyed@1")
    ),
    dollar_then_star = list(
      "User-agent: *\nDisallow: /a$*\n",
      c("rule_inner_dollar@2", "wildcard_group_not_obeyed@1")
    ),
    digit_in_token = list("User-agent: Bot2\nDisallow: /x\n",
                          "user_agent_cut@1"),
    star_prefixed_token = list("User-agent: *bot\nDisallow: /x\n",
                               "user_agent_cut@1"),
    crawl_delay_between_agents = list(
      "User-agent: FooBot\nCrawl-delay: 5\nUser-agent: BarBot\nDisallow: /x\n",
      c("unsupported_directive@2", "user_agent_joined_across_directive@3")
    )
  ))
})

test_that("odd groups and a script-first page give the rows of their lines", {
  # The catalog's grouping cases that name two agents, or Googlebot alone of
  # Google's tokens, and its one-line page whose doctype stands mid-line.
  rule <- "\nDisallow: /x\n"
  val_check_rows(list(
    blank_between_agents = list(
      paste0("User-agent: FooBot\n\nUser-agent: BarBot", rule),
      "user_agent_joined_across_blank@3"
    ),
    googlebot_version = list(
      paste0("User-agent: Googlebot/2.1", rule),
      "user_agent_cut@1"
    ),
    googlebot_upper_case = list(
      paste0("User-agent: GOOGLEBOT", rule), "agent_family_partial@1"
    ),
    googlebot_beside_star = list(
      paste0("User-agent: Googlebot", rule, "\nUser-agent: *\nDisallow: /y\n"),
      c("wildcard_disallows_not_inherited@1", "agent_family_partial@1",
        "wildcard_group_not_obeyed@4")
    ),
    html_script_first = list(
      paste0("<script>var a={b:1};</script><style>p{color:red}</style>",
             "<!DOCTYPE html><html><body>x</body></html>\n"),
      "html_body@NA"
    )
  ))
})

# --- What a row says Google reads -------------------------------------------

val_lines <- function(...) paste0(c(...), "\n", collapse = "")

# The messages of the report's `code` rows.
val_says <- function(body, code) {
  d <- robots_validate_text(body)$diagnostics
  d$message[d$code == code]
}

# Google's decision for `token` on `path`.
val_google <- function(body, token, path) {
  robots_evaluate_text_v1(body, paste0("https://example.com", path), token,
                          reader = "google")$results$url_decision
}

test_that("a row naming a cut User-agent value says what Google reads", {
  # Google's parser keeps a value's leading letters, `_` and `-` (robots.cc
  # ExtractUserAgent), so the agent a row names as written is another token.
  reads <- "Google's matcher reads only a product token from "
  one <- " and takes the agent to be that token; see the user_agent_cut row."
  cases <- list(
    allow_reopens_wildcard_disallow = list(
      val_lines("User-agent: *", "Disallow: /private", "",
                "User-agent: GPT.Bot", "Disallow: /private",
                "Allow: /private/public"),
      paste0(reads, "`GPT.Bot` (line 4)", one)
    ),
    # Only the cut agent of a row that names two is in the sentence.
    wildcard_rules_not_inherited = list(
      val_lines("User-agent: *", "Allow: /x", "",
                "User-agent: Peer39_Crawler", "Disallow: /b", "",
                "User-agent: Spinbot", "Disallow: /c"),
      paste0(reads, "`Peer39_Crawler` (line 4)", one)
    ),
    wildcard_disallows_not_inherited = list(
      val_lines("User-agent: *", "Disallow: /a", "",
                "User-agent: Peer39_Crawler", "Disallow: /b", "",
                "User-agent: Peer42", "Disallow: /c"),
      paste0(reads, "`Peer39_Crawler` (line 4) and `Peer42` (line 7) and ",
             "takes each agent to be its token; see the user_agent_cut rows.")
    ),
    user_agent_joined_across_blank = list(
      val_lines("User-agent: Foo Bar", "", "User-agent: Baz", "Disallow: /"),
      paste0(reads, "`Foo Bar` (line 1)", one)
    ),
    user_agent_joined_across_directive = list(
      val_lines("User-agent: Foo Bar", "Crawl-delay: 1", "User-agent: Baz",
                "Disallow: /"),
      paste0(reads, "`Foo Bar` (line 1)", one)
    ),
    empty_disallow_with_full_block = list(
      val_lines("User-agent: Spinn3r", "Disallow:", "Disallow: /"),
      paste0(reads, "`Spinn3r` (line 1)", one)
    ),
    ai_training_token_stacked = list(
      val_lines("User-agent: Foo Bar", "Crawl-delay: 1",
                "User-agent: __usage_ai-training", "Disallow: /"),
      paste0(reads, "`Foo Bar` (line 1)", one)
    )
  )
  for (code in names(cases)) {
    said <- val_says(cases[[code]][[1L]], code)
    expect_length(said, 1L)
    expect_match(said, cases[[code]][[2L]], fixed = TRUE, label = code)
  }
  # A value Google reads whole gets no such sentence.
  whole <- val_says(
    val_lines("User-agent: *", "Disallow: /a", "", "User-agent: Spinbot",
              "Disallow: /b"),
    "wildcard_disallows_not_inherited"
  )
  expect_length(whole, 1L)
  expect_no_match(whole, reads, fixed = TRUE)
})

test_that("under a full block only the lost `*` Allow rules are listed", {
  # RFC 9309 section 2.2.1: the named group replaces `*`. It blocks every
  # path, so a `*` Disallow it lacks changes nothing.
  said <- function(star, named = "Disallow: /") {
    val_says(val_lines("User-agent: *", star, "User-agent: FooBot", named),
             "wildcard_rules_not_inherited")
  }
  one <- said(c("Allow: /a", "Disallow: /b"))
  expect_length(one, 1L)
  expect_match(one, paste(
    "FooBot obeys only this group, which disallows `/`, so this",
    "`User-agent: *` Allow rule may be meant as an exception and does not",
    "apply to it: Allow: /a (line 2). "
  ), fixed = TRUE)
  expect_no_match(one, "Disallow: /b", fixed = TRUE)

  two <- said(c("Allow: /a", "Disallow: /b", "Allow: /c"))
  expect_length(two, 1L)
  expect_match(two, paste(
    "these `User-agent: *` Allow rules may be meant as exceptions and do",
    "not apply to it: Allow: /a (line 2), Allow: /c (line 4). "
  ), fixed = TRUE)

  for (value in c("/*", "*", "/**")) {
    row <- said(c("Allow: /a", "Disallow: /b"), paste("Disallow:", value))
    expect_match(row, ": Allow: /a (line 2). ", fixed = TRUE, label = value)
  }
  # Nothing to list: no Allow, or one that allows every path.
  expect_length(said(c("Disallow: /a", "Disallow: /b")), 0L)
  expect_length(said(c("Allow: /", "Disallow: /b")), 0L)
  # An Allow of the group's own ends the full block: both rules are listed.
  expect_match(said(c("Allow: /a", "Disallow: /b"),
                    c("Disallow: /", "Allow: /x")),
               ": Allow: /a (line 2), Disallow: /b (line 3).", fixed = TRUE)
})

test_that("a key glued to a crawler's name says which group it falls to", {
  # `User-agent: ExampleBotAllow: /` names `ExampleBotAllow` for Google, so
  # the crawler meant goes to another group, or to none. Each sentence is
  # held against Google's decision on /x (its own group), /y (the `*` group)
  # and /a (the Googlebot group).
  glued <- function(word) paste0("User-agent: ", word, "Allow: /")
  star <- c("User-agent: *", "Disallow: /y", "")
  parent <- c("User-agent: Googlebot", "Disallow: /a", "")
  # Google's crawler pages: AdsBot-Google-Mobile ignores `*`;
  # Googlebot-Image also goes by `Googlebot`.
  by_parent <- paste("Unless another group names it by its token or its",
                     "parent's, a crawler going by `Googlebot-Image` ")
  cases <- list(
    falls_to_star = list(
      "ExampleBot", c(star, glued("ExampleBot"), "Disallow: /x"),
      paste("Unless another group names it, a crawler going by `ExampleBot`",
            "gets the `User-agent: *` group from Google's matcher."),
      c("allow", "disallow", "allow")
    ),
    ignores_star = list(
      "AdsBot-Google-Mobile",
      c(star, glued("AdsBot-Google-Mobile"), "Disallow: /x"),
      paste("a crawler going by `AdsBot-Google-Mobile` gets no rules from",
            "Google's matcher: Google's AdsBot-Google-Mobile ignores",
            "`User-agent: *`."),
      c("allow", "allow", "allow")
    ),
    ignores_star_in_its_group = list(
      "AdsBot-Google",
      c("User-agent: *", glued("AdsBot-Google"), "Disallow: /x"),
      paste("a crawler going by `AdsBot-Google` gets no rules from Google's",
            "matcher: Google's AdsBot-Google ignores `User-agent: *`."),
      c("allow", "allow", "allow")
    ),
    parent_before_star = list(
      "Googlebot-Image",
      c(parent, star, glued("Googlebot-Image"), "Disallow: /x"),
      paste0(by_parent, "gets the `User-agent: *` group from Google's ",
             "matcher."),
      c("allow", "allow", "disallow")
    ),
    parent_and_no_star = list(
      "Googlebot-Image",
      c(parent, glued("Googlebot-Image"), "Disallow: /x"),
      paste0(by_parent, "gets no rules from Google's matcher: the file has ",
             "no `User-agent: *` group."),
      c("allow", "allow", "disallow")
    ),
    parent_in_its_group = list(
      "Googlebot-Image",
      c("User-agent: Googlebot", glued("Googlebot-Image"), "Disallow: /x", "",
        star),
      paste("a crawler going by `Googlebot-Image` still gets this group from",
            "Google's matcher, since line 1 of the group names its parent",
            "token `Googlebot`."),
      c("disallow", "allow", "allow")
    )
  )
  for (name in names(cases)) {
    case <- cases[[name]]
    body <- val_lines(case[[2L]])
    said <- val_says(body, "directive_in_value")
    expect_length(said, 1L)
    expect_match(said, case[[3L]], fixed = TRUE, label = name)
    expect_identical(
      vapply(c("/x", "/y", "/a"), val_google, "", body = body,
             token = case[[1L]], USE.NAMES = FALSE),
      case[[4L]], label = name
    )
  }
})
