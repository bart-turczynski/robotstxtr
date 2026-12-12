# Behavioral coverage for validator advisory families: versioned Claude
# tokens, directive-in-value shapes, near-miss directives, joined groups,
# render resources, query-parameter twins, BOM positions, allow-reopens
# witnesses, cut-token duplicate rules, URL placeholders, prefix-key states,
# end-anchor queries, lookalike cuts, full-URL rule values, RSL license
# scopes, repeated-group merges, percent-escape diagnostics, and Sitemap
# value diagnostics.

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
