# canonical message: bing_rule_inert_unicode

    Code
      rows$message[[1L]]
    Output
      [1] "The package's Bing backend ignores this rule because its value contains U+00E9 (UTF-8 C3 A9, line byte 13). The affected set comes from Bing Tester Disallow observations for Bingbot and AdIdxBot (one or two dates per character); Allow, wildcard forms and generic-token behavior are inferred. Live crawler behavior is not established."

# canonical message: bing_rule_raw_non_ascii

    Code
      rows$message
    Output
      [1] "For Bingbot, the package's Bing matcher compares this rule byte for byte, so it matches URLs that carry its non-ASCII characters raw, not percent-encoded: raw U+0436 (UTF-8 D0 B6, line byte 12). Bing's tester did the same for a raw rule above U+00FF, and matched an escaped rule only to the identically escaped URL. Add the escaped form as a second rule (%D0%B6 for U+0436) and keep the raw one: each form matches only its own spelling."

