# canonical message: compressed_body

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      compressed_body (error, line NA)
      The body starts with a gzip signature: it is compressed data, not a robots.txt, and its bytes were not read as rules. Validate the decoded file: fetch it with decoding (such as `curl --compressed`) or decompress the saved copy first.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      compressed_body (error, line NA)
      The body starts with a gzip signature: it is compressed data, not a robots.txt, and its bytes were not read as rules. Validate the decoded file: fetch it with decoding (such as `curl --compressed`) or decompress the saved copy first.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      compressed_body (error, line NA)
      The body starts with a gzip signature: it is compressed data, not a robots.txt, and its bytes were not read as rules. Validate the decoded file: fetch it with decoding (such as `curl --compressed`) or decompress the saved copy first.

# canonical message: byte_order_mark

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      byte_order_mark (warning, line 1)
      A UTF-8 byte-order mark starts the file. Google's parser skips it, but Bing Webmaster Tools' tester, given the mark as text, read it as part of line 1, so for that tester the User-agent line is lost: its group names no crawler and its rules apply to none. Save the file as UTF-8 without a byte-order mark.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      byte_order_mark (warning, line 1)
      A UTF-8 byte-order mark starts the file. Google's parser skips it, but Bing Webmaster Tools' tester, given the mark as text, read it as part of line 1, so for that tester the User-agent line is lost: its group names no crawler and its rules apply to none. Save the file as UTF-8 without a byte-order mark.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      byte_order_mark (warning, line 1)
      A UTF-8 byte-order mark starts the file. Google's parser skips it, but Bing Webmaster Tools' tester, given the mark as text, read it as part of line 1, so for that tester the User-agent line is lost: its group names no crawler and its rules apply to none. Save the file as UTF-8 without a byte-order mark.

# canonical message: misplaced_byte_order_mark

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      misplaced_byte_order_mark (warning, line 2)
      A UTF-8 byte-order mark starts this line; the Google-compatible parser skips one only at the start of the file, so here it is part of the key. This Disallow line is not read.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      misplaced_byte_order_mark (warning, line 2)
      A UTF-8 byte-order mark starts this line; the Google-compatible parser skips one only at the start of the file, so here it is part of the key. This Disallow line is not read.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      misplaced_byte_order_mark (warning, line 2)
      A UTF-8 byte-order mark starts this line; the Google-compatible parser skips one only at the start of the file, so here it is part of the key. This Disallow line is not read.

# canonical message: nul_byte

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      nul_byte (error, line 2)
      Line contains 1 NUL byte(s), which can truncate parsing.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      nul_byte (error, line 2)
      Line contains 1 NUL byte(s), which can truncate parsing.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      nul_byte (error, line 2)
      Line contains 1 NUL byte(s), which can truncate parsing.

# canonical message: invalid_utf8

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      invalid_utf8 (error, line 2)
      Line bytes are not well-formed UTF-8. Google's matcher reads this Disallow value as '/caf%E9' and matches URLs written that way; the package's Bing and Yandex matchers, which compare the raw bytes, and its RFC 9309 matcher, which skips the line, do not. Save the file as UTF-8 and write the path's non-ASCII characters as the percent-escapes your URLs use.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      invalid_utf8 (error, line 2)
      Line bytes are not well-formed UTF-8. Google's matcher reads this Disallow value as '/caf%E9' and matches URLs written that way; the package's Bing and Yandex matchers, which compare the raw bytes, and its RFC 9309 matcher, which skips the line, do not. Save the file as UTF-8 and write the path's non-ASCII characters as the percent-escapes your URLs use.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      invalid_utf8 (error, line 2)
      Line bytes are not well-formed UTF-8. Google's matcher reads this Disallow value as '/caf%E9' and matches URLs written that way; the package's Bing and Yandex matchers, which compare the raw bytes, and its RFC 9309 matcher, which skips the line, do not. Save the file as UTF-8 and write the path's non-ASCII characters as the percent-escapes your URLs use.

# canonical message: invalid_utf8_comment

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      invalid_utf8_comment (warning, line 2)
      Only a comment holds bytes that are not well-formed UTF-8; no rule changes for Google, Bing or Yandex. The package's RFC 9309 matcher skips the line.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      invalid_utf8_comment (warning, line 2)
      Only a comment holds bytes that are not well-formed UTF-8; no rule changes for Google, Bing or Yandex. The package's RFC 9309 matcher skips the line.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      invalid_utf8_comment (warning, line 2)
      Only a comment holds bytes that are not well-formed UTF-8; no rule changes for Google, Bing or Yandex. The package's RFC 9309 matcher skips the line.

# canonical message: malformed_line

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      malformed_line (error, line 3)
      Active line is not a parseable key-value directive.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      malformed_line (error, line 3)
      Active line is not a parseable key-value directive.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      malformed_line (error, line 3)
      Active line is not a parseable key-value directive.

# canonical message: line_too_long

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      line_too_long (error, line 2)
      Line exceeds the parser's 16,663-byte buffer and is truncated.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      line_too_long (error, line 2)
      Line exceeds the parser's 16,663-byte buffer and is truncated.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      line_too_long (error, line 2)
      Line exceeds the parser's 16,663-byte buffer and is truncated.

# canonical message: accepted_missing_colon

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_missing_colon (warning, line 2)
      Missing colon was accepted by the Google-compatible parser.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_missing_colon (warning, line 2)
      Missing colon was accepted by the Google-compatible parser.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_missing_colon (warning, line 2)
      Missing colon was accepted by the Google-compatible parser.

# canonical message: accepted_directive_typo

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_typo (warning, line 2)
      Directive spelling is an accepted Google-parser typo variant.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_typo (warning, line 2)
      Directive spelling is an accepted Google-parser typo variant.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_typo (warning, line 2)
      Directive spelling is an accepted Google-parser typo variant.

# canonical message: accepted_directive_prefix

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_prefix (warning, line 2)
      Google reads key `AllowFoo` as Allow (prefix match), so for Google this line is an Allow rule; RFC 9309 defines no such record. Bing and Yandex may read this line differently.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_prefix (warning, line 2)
      Google reads key `AllowFoo` as Allow (prefix match), so for Google this line is an Allow rule; RFC 9309 defines no such record. Bing and Yandex may read this line differently.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_prefix (warning, line 2)
      Google reads key `AllowFoo` as Allow (prefix match), so for Google this line is an Allow rule; RFC 9309 defines no such record. Bing and Yandex may read this line differently.

# canonical message: accepted_directive_prefix_live

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_prefix_live (warning, line 2)
      `DisallowAITraining` is not a standard directive: Google reads the line as `Disallow: /a`, other parsers may ignore it, and Bing and Yandex may read this line differently. Google now blocks paths matching `/a` for User-agent `examplebot`, except where an Allow rule wins. If you did not mean to block this, delete the line. If its group has no other line that starts with exactly `Allow:` or `Disallow:`, colon included, write an empty `Allow:` in its place, which keeps the next User-agent line out of the group. If you did, write `Disallow: /a`. No crawler operator documents a `DisallowAITraining` directive. For an AI-training opt-out, use a separate `User-agent: __usage_ai-training` group, not stacked under another User-agent line.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_prefix_live (warning, line 2)
      `DisallowAITraining` is not a standard directive: Google reads the line as `Disallow: /a`, other parsers may ignore it, and Bing and Yandex may read this line differently. Google now blocks paths matching `/a` for User-agent `examplebot`, except where an Allow rule wins. If you did not mean to block this, delete the line. If its group has no other line that starts with exactly `Allow:` or `Disallow:`, colon included, write an empty `Allow:` in its place, which keeps the next User-agent line out of the group. If you did, write `Disallow: /a`. No crawler operator documents a `DisallowAITraining` directive. For an AI-training opt-out, use a separate `User-agent: __usage_ai-training` group, not stacked under another User-agent line.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_prefix_live (warning, line 2)
      `DisallowAITraining` is not a standard directive: Google reads the line as `Disallow: /a`, other parsers may ignore it, and Bing and Yandex may read this line differently. Google now blocks paths matching `/a` for User-agent `examplebot`, except where an Allow rule wins. If you did not mean to block this, delete the line. If its group has no other line that starts with exactly `Allow:` or `Disallow:`, colon included, write an empty `Allow:` in its place, which keeps the next User-agent line out of the group. If you did, write `Disallow: /a`. No crawler operator documents a `DisallowAITraining` directive. For an AI-training opt-out, use a separate `User-agent: __usage_ai-training` group, not stacked under another User-agent line.

# canonical message: accepted_directive_prefix_canceled

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_prefix_canceled (warning, line 3)
      `DisallowAITraining` is not a standard directive: Google reads the line as `Disallow: /a`, other parsers may ignore it, and Bing and Yandex may read this line differently. It blocks nothing on Google today only because of the Allow on line 2; without it, Google would block paths matching `/a` for User-agent `examplebot`, except where an Allow rule wins. The package's Bing matcher reads a line of this file as a rule or User-agent line for Bingbot and AdIdxBot only, for its field name or missing colon, so check what those two do before you change this line. No crawler operator documents a `DisallowAITraining` directive. For an AI-training opt-out, use a separate `User-agent: __usage_ai-training` group, not stacked under another User-agent line.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_prefix_canceled (warning, line 3)
      `DisallowAITraining` is not a standard directive: Google reads the line as `Disallow: /a`, other parsers may ignore it, and Bing and Yandex may read this line differently. It blocks nothing on Google today only because of the Allow on line 2; without it, Google would block paths matching `/a` for User-agent `examplebot`, except where an Allow rule wins. The package's Bing matcher reads a line of this file as a rule or User-agent line for Bingbot and AdIdxBot only, for its field name or missing colon, so check what those two do before you change this line. No crawler operator documents a `DisallowAITraining` directive. For an AI-training opt-out, use a separate `User-agent: __usage_ai-training` group, not stacked under another User-agent line.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_prefix_canceled (warning, line 3)
      `DisallowAITraining` is not a standard directive: Google reads the line as `Disallow: /a`, other parsers may ignore it, and Bing and Yandex may read this line differently. It blocks nothing on Google today only because of the Allow on line 2; without it, Google would block paths matching `/a` for User-agent `examplebot`, except where an Allow rule wins. The package's Bing matcher reads a line of this file as a rule or User-agent line for Bingbot and AdIdxBot only, for its field name or missing colon, so check what those two do before you change this line. No crawler operator documents a `DisallowAITraining` directive. For an AI-training opt-out, use a separate `User-agent: __usage_ai-training` group, not stacked under another User-agent line.

# canonical message: accepted_directive_prefix_redundant

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_prefix_redundant (info, line 3)
      `DisallowAITraining` is not a standard directive: Google reads the line as `Disallow: /a`, other parsers may ignore it, and Bing and Yandex may read this line differently. It changes nothing on Google: line 2 already gives these crawlers the same rule. The package's Bing matcher reads a line of this file as a rule or User-agent line for Bingbot and AdIdxBot only, for its field name or missing colon, so check what those two do before you change this line. No crawler operator documents a `DisallowAITraining` directive. For an AI-training opt-out, use a separate `User-agent: __usage_ai-training` group, not stacked under another User-agent line.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_prefix_redundant (info, line 3)
      `DisallowAITraining` is not a standard directive: Google reads the line as `Disallow: /a`, other parsers may ignore it, and Bing and Yandex may read this line differently. It changes nothing on Google: line 2 already gives these crawlers the same rule. The package's Bing matcher reads a line of this file as a rule or User-agent line for Bingbot and AdIdxBot only, for its field name or missing colon, so check what those two do before you change this line. No crawler operator documents a `DisallowAITraining` directive. For an AI-training opt-out, use a separate `User-agent: __usage_ai-training` group, not stacked under another User-agent line.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      accepted_directive_prefix_redundant (info, line 3)
      `DisallowAITraining` is not a standard directive: Google reads the line as `Disallow: /a`, other parsers may ignore it, and Bing and Yandex may read this line differently. It changes nothing on Google: line 2 already gives these crawlers the same rule. The package's Bing matcher reads a line of this file as a rule or User-agent line for Bingbot and AdIdxBot only, for its field name or missing colon, so check what those two do before you change this line. No crawler operator documents a `DisallowAITraining` directive. For an AI-training opt-out, use a separate `User-agent: __usage_ai-training` group, not stacked under another User-agent line.

# canonical message: unsupported_directive

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      unsupported_directive (warning, line 3)
      Directive is known but ignored by this validation profile; another crawler may use it.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      unsupported_directive (warning, line 3)
      Directive is known but ignored by this validation profile; another crawler may use it.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      unsupported_directive (warning, line 3)
      Directive is known but ignored by this validation profile; another crawler may use it.

# canonical message: unknown_directive

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      unknown_directive (warning, line 3)
      Directive is not recognized by this validation profile.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      unknown_directive (warning, line 3)
      Directive is not recognized by this validation profile.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      unknown_directive (warning, line 3)
      Directive is not recognized by this validation profile.

# canonical message: directive_in_value

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      directive_in_value (warning, line 1)
      The value holds the directive key `Disallow:` at byte column 24. Google reads the text from `Disallow:` on as part of this line's value, so Google does not apply `Disallow: /private/`. Google's matcher reads the User-agent value as `examplebot`, the text before `Disallow:`. Bing and Yandex may read the line differently.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      directive_in_value (warning, line 1)
      The value holds the directive key `Disallow:` at byte column 24. Google reads the text from `Disallow:` on as part of this line's value, so Google does not apply `Disallow: /private/`. Google's matcher reads the User-agent value as `examplebot`, the text before `Disallow:`. Bing and Yandex may read the line differently.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      directive_in_value (warning, line 1)
      The value holds the directive key `Disallow:` at byte column 24. Google reads the text from `Disallow:` on as part of this line's value, so Google does not apply `Disallow: /private/`. Google's matcher reads the User-agent value as `examplebot`, the text before `Disallow:`. Bing and Yandex may read the line differently.

# canonical message: html_body

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      html_body (warning, line NA)
      The body looks like an HTML page, not a robots.txt. No robots.txt reader acts on any line of it. 2 lines set no rule for any reader (blank and comment lines not counted), though such a line can still keep two User-agent groups apart. This report leaves out those lines and 1 other finding. Use `per_line = TRUE` to see every finding on every line.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      html_body (warning, line NA)
      The body looks like an HTML page, not a robots.txt. No robots.txt reader acts on any line of it. 2 lines set no rule for any reader (blank and comment lines not counted), though such a line can still keep two User-agent groups apart. This report leaves out those lines and 1 other finding. Use `per_line = TRUE` to see every finding on every line.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      html_body (warning, line NA)
      The body looks like an HTML page, not a robots.txt. No robots.txt reader acts on any line of it. 2 lines set no rule for any reader (blank and comment lines not counted), though such a line can still keep two User-agent groups apart. This report leaves out those lines and 1 other finding. Use `per_line = TRUE` to see every finding on every line.

# canonical message: html_body_active_line

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      html_body_active_line (warning, line 2)
      The body looks like an HTML page, but this line is not ignored: Google, Bing, Yandex, the RFC 9309 matcher, Claude and Gemini read it as a User-agent line.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      html_body_active_line (warning, line 2)
      The body looks like an HTML page, but this line is not ignored: Google, Bing, Yandex, the RFC 9309 matcher, Claude and Gemini read it as a User-agent line.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      html_body_active_line (warning, line 2)
      The body looks like an HTML page, but this line is not ignored: Google, Bing, Yandex, the RFC 9309 matcher, Claude and Gemini read it as a User-agent line.

# canonical message: xml_body

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      xml_body (warning, line NA)
      The body starts with markup (`<`), such as XML, not a robots.txt; its lines were read as directives anyway.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      xml_body (warning, line NA)
      The body starts with markup (`<`), such as XML, not a robots.txt; its lines were read as directives anyway.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      xml_body (warning, line NA)
      The body starts with markup (`<`), such as XML, not a robots.txt; its lines were read as directives anyway.

# canonical message: json_body

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      json_body (warning, line NA)
      The body looks like a JSON object or array, such as an API error, not a robots.txt; its lines were read as directives anyway.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      json_body (warning, line NA)
      The body looks like a JSON object or array, such as an API error, not a robots.txt; its lines were read as directives anyway.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      json_body (warning, line NA)
      The body looks like a JSON object or array, such as an API error, not a robots.txt; its lines were read as directives anyway.

# canonical message: utf16_or_utf32_encoding

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      utf16_or_utf32_encoding (warning, line NA)
      The body starts with a UTF-16LE byte-order mark; robots.txt must be UTF-8, so re-save it as UTF-8 (RFC 9309 section 2.3).

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      utf16_or_utf32_encoding (warning, line NA)
      The body starts with a UTF-16LE byte-order mark; robots.txt must be UTF-8, so re-save it as UTF-8 (RFC 9309 section 2.3).

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      utf16_or_utf32_encoding (warning, line NA)
      The body starts with a UTF-16LE byte-order mark; robots.txt must be UTF-8, so re-save it as UTF-8 (RFC 9309 section 2.3).

# canonical message: rules_after_nul_removal

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      rules_after_nul_removal (warning, line NA)
      The NUL bytes hide 1 Allow or Disallow rule(s) or move them to another group: Google's matcher ends each line at its first NUL; remove the NUL bytes.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      rules_after_nul_removal (warning, line NA)
      The NUL bytes hide 1 Allow or Disallow rule(s) or move them to another group: Google's matcher ends each line at its first NUL; remove the NUL bytes.

---

    Code
      lex_show(lex_diagnostics(lex_cases[[code]]$body), code)
    Output
      rules_after_nul_removal (warning, line NA)
      The NUL bytes hide 1 Allow or Disallow rule(s) or move them to another group: Google's matcher ends each line at its first NUL; remove the NUL bytes.

