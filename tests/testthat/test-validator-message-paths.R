# One body per branch of a validator message that no other test reaches:
# placeholders, BOM positions, invisible keys, joined and cut groups, query
# slashes, escaped unreserved characters, Unicode advisories and internal
# Sitemap hosts. Each case names the row it expects (line, code) and a part
# of its wording that only that branch writes.

branch_case <- function(body, line, code, ...) {
  list(body = body, line = line, code = code, says = c(...))
}

bom <- "\ufeff"
ab <- strrep("ab", 30L)

branch_cases <- list(
  # Placeholders (rule_placeholder_sentences()).
  branch_case(
    "User-agent: *\nDisallow: /[%date%]\n", 2L,
    "rule_invalid_percent_escape",
    "'[%date%]' looks like an unfilled template placeholder",
    "so they match '[%DAte%]' and not the placeholder as written"
  ),
  branch_case(
    "User-agent: *\nDisallow: /*hashid=%subscriber_hash%\n", 2L,
    "rule_invalid_percent_escape",
    paste("The package's Google, Bing and Yandex matchers compare it as",
          "written, so the rule matches only a URL that carries the raw",
          "placeholder.")
  ),
  branch_case(
    "User-agent: *\nAllow: /p?u={{name}}\n", 2L, "rule_unencoded_character",
    "'{{name}}' looks like an unfilled template placeholder"
  ),
  # Escapes of unreserved characters, more than ten.
  branch_case(
    sprintf("user-agent: *\nDisallow: /%s\nallow: /\n",
            "%41%42%43%44%45%46%47%48%49%4A%4B%4C"),
    2L, "rule_escaped_unreserved",
    "'%49' for 'I', '%4A' for 'J', and 2 more."
  ),
  # Byte-order marks: at the start of the file, read by Bing's tester as
  # part of line 1, and before a later comment line.
  branch_case(
    paste0(bom, "User-agent: bingbot\nSitemap: https://example.com/s.xml\n",
           "User-agent: *\nDisallow: /p\n"),
    1L, "byte_order_mark",
    "its group holds no rule there, but `bingbot` now falls to the `*` group."
  ),
  branch_case(
    paste0(bom, "User-agent: *\n"), 1L, "byte_order_mark",
    paste0(
      "the User-agent line is lost, but its group holds no rule ",
      "there, so no rule changes."
    )
  ),
  branch_case(
    paste0("User-agent: *\nDisallow: /x\n", bom, "# x\n"), 3L,
    "misplaced_byte_order_mark",
    "This comment line is read as an active line."
  ),
  # An invisible mark in a key (validation_hidden_key()).
  branch_case(
    "User-agent: *\n\u200eDisallow: /private/\n", 2L, "unknown_directive",
    "The key holds U+200E LEFT-TO-RIGHT MARK at byte 1",
    paste0(
      "Without it, this is a Disallow line; Google does not read ",
      "it as Disallow, so Google does not apply this rule."
    )
  ),
  branch_case(
    "User-agent: *\nDisallow: \u200b/a\n", 2L, "rule_missing_leading_slash",
    "It starts with an invisible character (U+200B)."
  ),
  # Unicode advisories in a value and in a User-agent.
  branch_case(
    "User-agent: *\nDisallow: /it\u00e2\u0080\u0099s/\u00c3\u00bc\n", 2L,
    "rule_possible_mojibake",
    "U+00E2 U+0080 U+0099 at byte 4, U+00C3 U+00BC at byte 12."
  ),
  branch_case(
    "User-agent: *\nDisallow: /it\u00e2\u0080\u0099s/\u00c3\u00bc\n", 2L,
    "yandex_rule_inert_unicode",
    "An invisible or formatting character may have slipped into the rule.",
    "Check the intended URL before changing the rule."
  ),
  branch_case(
    "User-agent: a\u00adb\u2011c\u00e9\nDisallow: /x\n", 1L, "user_agent_cut",
    "User-agent value is read as 'a' by Google's matcher"
  ),
  branch_case(
    "User-agent: Yande\u0445\nDisallow: /x\n", 1L, "user_agent_cut",
    "User-agent value is read as 'Yande' by Google's matcher"
  ),
  # Groups joined across a non-group line, named per engine.
  branch_case(
    paste0(
      "User-agent: A\nUseragent: Z\nUser-agent: B\nSitemap x\n",
      "User-agent: C\nDisallow: /x\n"
    ),
    5L, "user_agent_joined_across_directive",
    "So the rules on line 6 apply to A, Z and B as well as to C.",
    "Bing's reading of line 4 is untested, so it may give, and Yandex gives"
  ),
  branch_case(
    paste0(
      "User-agent: A\nUser-agent: B\nSitemap x\nfoo bar\n",
      "User-agent: C\nDisallow: /x\n"
    ),
    5L, "user_agent_joined_across_directive",
    "Bing ends the group by line 4 (its reading of line 3 is untested)",
    "so only Yandex gives these rules to A and B"
  ),
  branch_case(
    "User-agent: a\nUser-agnet: b\nUser-agent: c\nDisallow: /\n", 2L,
    "unknown_directive",
    paste0(
      "Google keeps the User-agent run across it, so the rules ",
      "after the next User-agent line (line 3) apply to the ",
      "agents above it too (`a`)."
    )
  ),
  branch_case(
    "User-agnet: b\nDisallow: /\n", 1L, "unknown_directive",
    paste0(
      "The rules after it, up to the next User-agent line (line ",
      "2), are in no group on Google, so Google applies none of ",
      "them."
    )
  ),
  # Cut and versioned tokens that merge groups.
  branch_case(
    paste0("User-agent: bingbot\nUser-agent: Yandex\nDisallow: /a\n",
           "Disallow: /z\n\nUser-agent: bingbot:2\nUser-agent: Yandex 2.0\n",
           "Disallow: /a\n"),
    8L, "duplicate_rule",
    "This Disallow repeats line 3 only for Google's matcher"
  ),
  branch_case(
    paste0("User-agent: ClaudeBot/1.0\nUser-agent: ClaudeBot\n",
           "Disallow: /t\n\nUser-agent: ClaudeBot\nAllow: /t\n"),
    1L, "user_agent_cut",
    "ClaudeBot still gets this group, through line 2, which names `ClaudeBot`"
  ),
  branch_case(
    paste0("User-agent: ClaudeBot/1.0\nDisallow: /t\n\n",
           strrep(paste0(strrep("#", 99L), "\n"), 5300L),
           "User-agent: ClaudeBot\nDisallow: /\n"),
    1L, "user_agent_cut",
    paste0(
      "ClaudeBot gets no rules instead, as no group in the first ",
      "512,000 bytes, all Google reads, names it or is ",
      "`User-agent: *`, which allows '/t' that this group ",
      "disallows."
    )
  ),
  # A query-reopening Allow across groups that cut tokens merge.
  branch_case(
    paste0("User-agent: Foo extra\nDisallow: /my/\nAllow: */ssssss/\n",
           "Allow: /my/?\n\nUser-agent: Foo\nDisallow: /my/*$\n",
           "Disallow: /my/?q=\n"),
    1L, "allow_reopens_through_query",
    paste0(
      "Google cuts a User-agent value at its first character that a ",
      "crawler name cannot hold, so it merges these groups; a reader that ",
      "compares the whole value does not."
    )
  ),
  branch_case(
    paste0("User-agent: *\nDisallow: /my/\nAllow: */s/\n\n",
           "User-agent: AdsBot-Google\nDisallow: /my/\n"),
    5L, "wildcard_rules_not_inherited",
    "this `User-agent: *` rule never applied to it: Allow: */s/ (line 3)."
  ),
  # A query slash another Disallow already covers.
  branch_case(
    "User-agent: *\nDisallow: /a/b/c?q=/x\nDisallow: /*b*c\n", 2L,
    "query_slash_encoded",
    paste0(
      "Still, the Disallow on line 3 already matches every URL ",
      "this rule is written for, and no Allow lets Claude-User ",
      "back in, so it stays out of them."
    )
  ),
  # End-anchored Disallows an Allow keeps open, for some crawlers or all.
  branch_case(
    paste0("User-agent: Foo\nUser-agent: Bar\nDisallow: /", ab, "$\n",
           "Disallow: /x$\nUser-agent: Bar\nAllow: /x?\nAllow: /", ab, "?\n"),
    1L, "rule_end_anchor_query",
    paste0(
      "'Allow: /x?' on line 6 keeps the query open for line 4, ",
      "so a 'Disallow: /x?' would not block it for 'Bar'."
    ),
    "This holds for every crawler the group names: 'Foo' and 'Bar'."
  ),
  branch_case(
    "User-agent: Foo\nDisallow: /x?$\nAllow: /x?\n", 1L,
    "rule_end_anchor_query",
    paste0(
      "'Allow: /x?' on line 3 keeps the query open, so a ",
      "'Disallow: /x?' would not block it."
    )
  ),
  branch_case(
    paste0("User-agent: *\n", paste0("Disallow: /", letters[1:5], "$\n",
                                      collapse = ""),
           "Disallow: /x$\nAllow: /x?\n"),
    1L, "rule_end_anchor_query",
    "line 6 blocks '/e' but not '/e?x=1' and 1 more.",
    "except for line 7, where an Allow keeps the query open."
  ),
  branch_case(
    paste0("User-agent: *\nDisallow: /", strrep("a", 50L), "?$\n"), 1L,
    "rule_end_anchor_query",
    paste0(
      "To block the path with every query except those an Allow still ",
      "opens, add the same pattern without the final '$' to the group."
    )
  ),
  # A full URL as a rule value, its dot segments removed.
  branch_case(
    "User-agent: *\nDisallow: https://e.example/a/../*/./b$\n", 2L,
    "rule_missing_leading_slash",
    paste0(
      "write its path and query instead: '/*/./b$'. Dot segments ",
      "removed (RFC 3986 section 5.2.4)."
    )
  ),
  # A full User-Agent header as a User-agent value.
  branch_case(
    "User-agent: Foo/1.0 (compatible; bingbot/2.0)\nDisallow: /x\n", 1L,
    "user_agent_cut",
    paste0(
      "It names `bingbot`, likely the crawler token meant: write ",
      "`User-agent: bingbot` alone."
    )
  ),
  # A NUL right after the colon, and a run of control bytes.
  branch_case(
    c(charToRaw("User-agent: *\nDisallow:"), as.raw(0),
      charToRaw("/a\n")),
    2L, "empty_rule_value",
    "The first NUL ends this line, so the value is empty"
  ),
  branch_case(
    c(charToRaw("User-agent: *\nDisallow: /a"),
      as.raw(c(1:8, 0x0e:0x1f)), charToRaw("b\n")),
    2L, "rule_control_character",
    "\\x07, \\x08, \\x0E, \\x0F, and 16 more."
  ),
  # Internal Sitemap hosts, by kind of host.
  branch_case(
    "User-agent: *\nDisallow: /p/\nSitemap: https://intranet:8080/s.xml\n",
    3L, "sitemap_internal_host",
    "Sitemap URL host 'intranet' on port 8080 is a single-label host"
  ),
  branch_case(
    "User-agent: *\nDisallow: /p/\nSitemap: http://api.localhost/s.xml\n",
    3L, "sitemap_internal_host",
    "Sitemap URL host 'api.localhost' is a `localhost` name"
  ),
  branch_case(
    "User-agent: *\nDisallow: /p/\nSitemap: http://8.8.8.8:8080/s.xml\n",
    3L, "sitemap_internal_host",
    "Sitemap URL host '8.8.8.8' on port 8080 is an IP address"
  )
)

test_that("each branch writes its own row", {
  for (case in branch_cases) {
    d <- robots_validate_text(case$body)$diagnostics
    row <- d[d$code == case$code & d$line %in% case$line, , drop = FALSE]
    label <- paste(case$code, case$line)
    expect_identical(nrow(row), 1L, label = label)
    for (part in case$says) {
      expect_match(row$message, part, fixed = TRUE, label = label)
    }
  }
})
