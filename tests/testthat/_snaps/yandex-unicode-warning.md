# canonical message: yandex_rule_inert_unicode

    Code
      rows$message
    Output
      [1] "The package's Yandex backend matches this rule to no URL because its value contains raw U+00E9 (UTF-8 C3 A9, line byte 13). To match URLs holding these characters, write their UTF-8 bytes as upper-case escapes (%C3%A9 for U+00E9), and any other character URLs carry escaped, such as a space, the same way; a lower-case escape matches no URL either. In Yandex's robots.txt analyzer, Disallow rules holding raw Cyrillic letters (seven tested), U+00E9, U+0301 or U+1F600 matched nothing and their upper-case escapes matched, on two dates each; other characters, Allow rules and wildcards are inferred. Live crawler behavior is not established."

