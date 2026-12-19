# canonical message: bing_rule_inert_unicode

    Code
      rows$message[[1L]]
    Output
      [1] "The package's Bing backend ignores this rule because its value contains U+00E9 (UTF-8 C3 A9, line byte 13). The affected set comes from Bing Tester Disallow observations for Bingbot and AdIdxBot (one or two dates per character); Allow, wildcard forms and generic-token behavior are inferred. Live crawler behavior is not established."

# canonical message: bing_rule_raw_non_ascii

    Code
      rows$message
    Output
      [1] "The package's Bing matcher compares this rule byte for byte, so it does not match URLs that carry its non-ASCII characters percent-encoded, as crawlers request them: raw U+0436 (UTF-8 D0 B6, line byte 12). Write the characters as escapes instead (%D0%B6 for U+0436). Bing's tester matched a raw Cyrillic rule to its raw URL, as this matcher does; that the rule misses the escaped URL is package behavior, not a tester result."

