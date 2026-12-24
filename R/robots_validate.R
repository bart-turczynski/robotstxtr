# Validation profile implemented by the exported validation APIs. Keep this a
# stable machine-readable token; prose documentation explains its boundaries.
robots_validation_profile <- "google-parser-compatible"

validation_unsupported <- c(
  "clean-param", "content-signal", "content-usage", "crawl-delay", "domain",
  "host", "license", "noarchive", "nocache", "nofollow", "noindex",
    "request-rate",
  "revisit-after", "visit-time"
)

#' Validate a supplied robots.txt document
#'
#' Parses a supplied document with the package's pinned Google-compatible
#' parser and returns byte evidence, directive counts, and stable
#' diagnostics. This validates document syntax and structure; it does not
#' decide whether a URL is allowed, infer webmaster intent, or fetch sitemap
#' resources declared by the document.
#'
#' The validation profile is explicitly `"google-parser-compatible"`. It
#' reports what the vendored parser recognizes (including the parser's accepted
#' typo and missing-colon variants) and adds conservative structural checks. It
#' is not a claim of universal crawler behavior or complete RFC 9309 validity.
#'
#' `robots_txt` may be text or a raw vector. Raw input is useful when validating
#' acquisition bytes that contain malformed UTF-8, a byte-order mark, or NUL
#' bytes. Character input marked UTF-8 is used as written. Unmarked input (as
#' `rawToChar()` gives) is taken as UTF-8 bytes as written when the session's
#' native encoding is UTF-8 or ASCII (the C locale), and converted from the
#' native encoding otherwise; input marked `"latin1"` is converted, and input
#' marked `Encoding = "bytes"` is used verbatim.
#'
#' The result contains three typed data frames: `map` (the validation target),
#' `documents` (one summary row per document), and `diagnostics` (zero or more
#' findings). Diagnostic severities are `"info"`, `"warning"`, and `"error"`;
#' document statuses are `"valid"`, `"warning"`, `"error"`, and
#' `"not_validated"`. An info never changes the status, so a document whose
#' only finding is `no_rules` is `"valid"`.
#'
#' Most findings are about one line and get a row each, but a code with more
#' than ten rows of one severity gets one summary row by default; see "Many
#' rows of one code" below, and `per_line` for a row per finding. An HTML
#' page served as a robots.txt gets only the rows that matter; see "HTML
#' bodies" below.
#'
#' In `documents`, `encoding` says only whether the bytes are valid UTF-8
#' (`"utf-8"` or `"invalid-utf-8"`); a NUL byte counts as valid, so UTF-16
#' ASCII text can read `"utf-8"`. `encoding_signature` names the encoding the
#' bytes point to: `"utf-8-bom"`, `"utf-16le"`, `"utf-16be"`, `"utf-32le"`,
#' `"utf-32be"`, or `NA`. `encoding_signature_basis` says how: `"bom"` for a
#' byte-order mark, `"byte_pattern"` for the heuristic that reads the zero
#' bytes of ASCII text in UTF-16 or UTF-32. The signature describes a raw or
#' fetched body; character input, even marked `"bytes"`, is text the caller
#' already decoded, so both are `NA` for it. `has_bom` can still flag a
#' leading byte-order mark character in character input while
#' `encoding_signature` stays `NA`.
#'
#' @section Many rows of one code:
#' By default, where one code gives more than ten rows of one severity in a
#' document, one row stands for them all. Its `line`, `directive` and
#' `raw_text` are those of the first line, and its message says how many lines
#' there are, names the first five, and ends with the first line's own
#' message. The other messages can say something different, and not only name
#' another line: one unknown key can be a misspelled Disallow. The row says so
#' where they are not all the same. Several findings can
#' be about one line, as where crawlers stacked on one group each lose other
#' `*` rules; the message then gives both numbers. Ten rows or fewer stay
#' as they are. A code with two severities, such as `user_agent_cut`, is
#' counted for each apart, so `validation_status` is the same either way,
#' except on an HTML body (see "HTML bodies" below). A row with no `line` is
#' never summarized.
#'
#' `per_line = TRUE` gives every row. Use it to count the rows of a code or
#' to read each finding's own message. `diagnostic_count`, `warning_count` and
#' `error_count` in `documents` count the rows returned, so they are smaller
#' where a summary row is given; the other columns do not change, but for
#' `validation_status` on an HTML body. The limit of
#' 100 rows on the Unicode advisories (see "Diagnostic codes") holds with
#' `per_line = TRUE` too, and the summary row counts the lines past it.
#'
#' @section HTML bodies:
#' A site can answer `/robots.txt` with an HTML page.
#' Nearly every line of it sets no rule for any reader, but a line that reads
#' as a directive can. So where `html_body` is reported, the default report
#' holds the `html_body` row, which counts the lines, one
#' `html_body_active_line` row for each line a reader acts on, and the rows
#' about the bytes or the fetch: `byte_order_mark`, `nul_byte` on an acted-on
#' line, `utf16_or_utf32_encoding`, `body_truncated` and the `acquisition_`,
#' `redirect_` and `content_type_` codes. A line is acted on when it is a
#' User-agent line that can name a crawler, an Allow or Disallow line in such
#' a line's group, a Sitemap line or, for Bing, a `Crawl-delay` line in such a
#' group or, for Yandex, a `Clean-param` line, and the reader accepts its
#' value. A reader is left out where the package knows its rule matches no URL,
#' such as `Disallow: private`, for Bing and Yandex one holding a raw accented
#' letter, for Bing one holding bytes no UTF-8 URL can hold or, for the RFC
#' 9309 matcher, one with text after a `$`. Yandex alone is named for an empty
#' `Disallow`, which it reads as allowing every URL. Every other line sets no
#' rule for any reader (blank and comment lines not counted) and is only
#' counted, though such a line can still keep two User-agent groups apart. The
#' readers are those of
#' [robots_engine_contract_v1()], each with its own parser and groups: Google,
#' Bing, Yandex and the RFC 9309 matcher are named for a group of any crawler,
#' ChatGPT, Claude and Gemini only for a group that binds their own page
#' fetcher. On a fetched page, a reader whose policy does not use the rules of
#' a file with that HTTP status, as Yandex with any but 200, is not named.
#'
#' `per_line = TRUE` adds every other finding back: the lines that set no
#' rule for any reader, the findings on the acted-on lines, and `no_rules` or
#' `missing_user_agent`. `validation_status` follows the rows returned, so an
#' HTML body is `"warning"` by default (`"error"` only where a line a reader
#' acts on holds a NUL byte) and can be `"error"` with `per_line = TRUE`. To
#' catch an HTML page, test for the `html_body` code, not for the status.
#'
#' @section Diagnostic codes:
#' Every `code` the validator emits, by the order a document is read. The
#' checks describe the Google-compatible parser; the package's Bing and Yandex
#' matchers agree on both pattern effects (a pattern not led by `/` or `*`
#' never matches, and `$` anchors only as the last character). The sitemap
#' checks read the value and its host only: no sitemap is fetched, which is
#' the `sitemapr` package's job. `body_truncated`, `sitemap_cross_site` and
#' the codes starting `acquisition_` or `redirect_` come only from
#' [robots_validate_url()]; a `redirect_` row follows the body's own rows.
#'
#' \tabular{lll}{
#'   \strong{Code} \tab \strong{Severity} \tab \strong{Meaning} \cr
#'   \code{compressed_body} \tab error \tab
#'     The body starts with a compression signature: gzip (\code{1f 8b}),
#'     Zstandard (\code{28 b5 2f fd}), or a zlib header (\code{78} then
#'     \code{01}, \code{5e}, \code{9c} or \code{da}) whose second byte and
#'     the 16 after it are not well-formed UTF-8, so text that starts
#'     \code{x^} is not flagged, even with a Latin-1 byte after its first 18
#'     bytes. A zlib header \code{78 01} that opens a stored deflate block,
#'     its length then that length's ones' complement (RFC 1951 section
#'     3.2.4), is flagged whatever those bytes read as.
#'     Its bytes are not read as
#'     lines: this row replaces every line, group and rule check,
#'     \code{no_rules} included, and only \code{body_truncated},
#'     \code{acquisition_http_other_2xx} and the \code{redirect_} and
#'     \code{content_type_} rows (except
#'     \code{content_type_charset_conflict}) can join it. In
#'     \code{documents}, the byte facts (\code{byte_size}, \code{line_count},
#'     \code{encoding}, \code{has_bom}, \code{nul_byte_count},
#'     \code{final_newline}) are kept, and every directive count,
#'     \code{active_line_count} and \code{malformed_lines} are 0; on a body
#'     cut at \code{max_bytes}, the byte facts describe the stored bytes as
#'     cut, no partial line dropped. Decode the body first; the body is not
#'     decompressed, and raw deflate and brotli bodies are not detected. \cr
#'   \code{byte_order_mark} \tab warning \tab
#'     The document starts with a UTF-8 byte-order mark. The parser skips it;
#'     the message says Bing Webmaster Tools' tester read it as part of line
#'     1, and names the directive there that the tester lost, if any. \cr
#'   \code{misplaced_byte_order_mark} \tab warning \tab
#'     A UTF-8 byte-order mark after the start of the file begins a line, so
#'     the parser reads it as part of the key and ignores that line's
#'     directive. A hidden User-agent line starts no group: the lines after
#'     it stay with the group before it until the next User-agent line. \cr
#'   \code{nul_byte} \tab error \tab
#'     A line holds NUL bytes, which can truncate parsing. \cr
#'   \code{invalid_utf8} \tab error \tab
#'     A line holds bytes that are not well-formed UTF-8 before the line's
#'     first \code{#}. A NUL byte counts as a character of its own, so a
#'     NUL inside a multi-byte sequence breaks it. When every bad byte lies
#'     after the line's first NUL, the message says Google's matcher never
#'     reads them while the package's Bing and Yandex matchers do. When the
#'     bad bytes sit in the value Google's parser reads of an Allow or
#'     Disallow in a group, led by \code{/} or \code{*}, the message gives
#'     the percent-escaped value Google's matcher compares, and says that
#'     the package's Bing, Yandex and RFC 9309 matchers do not match URLs
#'     written that way. \cr
#'   \code{invalid_utf8_comment} \tab warning \tab
#'     A line's bytes that are not well-formed UTF-8 all sit in its comment,
#'     after the first \code{#}; no rule changes. A \code{#} after a NUL
#'     counts: the package's Bing and Yandex matchers read past the NUL, and
#'     Google's matcher reads nothing after it, which the message then
#'     says. \cr
#'   \code{bing_rule_inert_unicode} \tab warning \tab
#'     A well-formed UTF-8 Allow or Disallow value holds a character in
#'     the package's Bing backend's adopted inert set: U+0081, U+008D,
#'     U+008F, U+0090, U+009D, U+00A0--U+00FF, U+0301, U+0304, U+0305,
#'     U+0308, U+030A or U+0327. Names the code point, UTF-8 bytes and
#'     byte column. The set follows Bing Tester Disallow observations for
#'     Bingbot and AdIdxBot, on one or two dates per character; Allow,
#'     wildcard forms and generic-token behavior are inferred. This is
#'     not verified crawler behavior. Only for a rule in a group Bingbot or
#'     AdIdxBot selects, as for \code{bing_rule_raw_non_ascii}: a rule in
#'     a group neither selects, or before any User-agent line, gets no
#'     row, and neither does any rule of a body the package's Bing parser
#'     refuses, such as one over 2 MiB or 16,384 access rules. Reads Bing's
#'     field names (a
#'     misspelled one such as \code{Disalow} only where Bingbot or AdIdxBot
#'     obeys it, in a group that crawler follows; the message names it),
#'     comment boundaries and full physical lines; values with malformed
#'     UTF-8 keep their existing encoding diagnostics. No automatic
#'     percent-encoding repair is recommended. \cr
#'   \code{bing_rule_raw_non_ascii} \tab warning \tab
#'     A well-formed UTF-8 Allow or Disallow value led by \code{/} or
#'     \code{*}, without a NUL, holds a raw non-ASCII character and none
#'     from \code{bing_rule_inert_unicode}'s set, in a group Bingbot or
#'     AdIdxBot selects: the two Bing crawlers the package records, so a
#'     rule only another Bing token reads gets no row, and so does a body
#'     the package's Bing parser refuses. For them the
#'     package's Bing matcher compares the rule byte for byte, so it matches
#'     the raw URL but not the percent-encoded one, which Google's matcher
#'     blocks; Bing's tester did the same for a raw rule above U+00FF, and
#'     matched an escaped rule only to the identically escaped URL. Names
#'     the crawlers and each character's code point, UTF-8 bytes and byte
#'     column, and advises adding the escaped form while keeping the raw
#'     one, or keeping both where the group holds it. For a replacement
#'     character, invisible or formatting character, trailing space or
#'     separator, or possible mojibake, it asks you to check the intended
#'     URL before changing the rule instead. Reads Bing's field
#'     names, misspellings its crawlers obey included. \cr
#'   \code{yandex_rule_inert_unicode} \tab warning \tab
#'     A well-formed UTF-8 Allow or Disallow value led by \code{/} or
#'     \code{*} holds a raw non-ASCII character. The package's Yandex
#'     backend matches such a rule to no URL. Names each character's code
#'     point, UTF-8 bytes and byte column, and shows the upper-case
#'     percent-encoding to write instead. The same signs of stray text
#'     as for \code{bing_rule_raw_non_ascii} prompt a check of the intended
#'     URL in place of that advice. Yandex's robots.txt analyzer
#'     showed both effects, on two dates each, in Disallow rules holding
#'     Cyrillic letters, U+00E9, U+0301 or U+1F600; other characters, Allow
#'     and wildcard forms are inferred. This is not verified crawler
#'     behavior. Reads Yandex's field names, comment boundaries and full
#'     physical lines; values with malformed UTF-8 keep their existing
#'     encoding diagnostics. \cr
#'   \code{malformed_line} \tab error \tab
#'     An active line is not a key-value directive. \cr
#'   \code{line_too_long} \tab error \tab
#'     A line exceeds the parser's 16,663-byte buffer and is truncated. \cr
#'   \code{accepted_missing_colon} \tab warning \tab
#'     A directive without a colon, which the parser accepts. \cr
#'   \code{accepted_directive_typo} \tab warning \tab
#'     A directive name in an accepted typo spelling. \cr
#'   \code{accepted_directive_prefix} \tab warning \tab
#'     A key such as \code{DisallowAITraining} or \code{User-agents} that
#'     only starts with \code{allow}, \code{disallow} or \code{user-agent},
#'     which the parser reads as that directive. A Disallow key gets one of
#'     the next three codes instead where what it does on Google is known. \cr
#'   \code{accepted_directive_prefix_live} \tab warning \tab
#'     A key read as \code{Disallow} by prefix, such as
#'     \code{DisallowAITraining: /}, whose rule Google applies now. \cr
#'   \code{accepted_directive_prefix_canceled} \tab warning \tab
#'     Such a key whose rule only an identical Allow cancels: without that
#'     Allow, the line would block. \cr
#'   \code{accepted_directive_prefix_redundant} \tab info \tab
#'     Such a key whose rule a \code{Disallow} line (or a typo of one),
#'     before or after it, or an earlier such key already gives the same
#'     crawlers. \cr
#'   \code{unsupported_directive} \tab warning \tab
#'     A known directive this profile ignores, such as \code{crawl-delay}. \cr
#'   \code{content_signal_directive} \tab warning \tab
#'     A \code{Content-Signal} line, from an expired Internet-Draft that no
#'     crawler operator documents honoring; it counts as an unsupported
#'     directive. \cr
#'   \code{rsl_license_directive} \tab info or warning \tab
#'     A \code{License} line, the directive of Really Simple Licensing (RSL
#'     1.0 section 4.4) that points to licensing terms; it counts as an
#'     unsupported directive. The message says the line changes no crawl
#'     access, that no crawler operator is documented as reading it, and its
#'     scope: before the first User-agent line it is global, otherwise it
#'     applies only to the crawlers that select the group it sits in (blank
#'     lines end no group), a group's own License lines replace the global
#'     ones, and a group of only empty User-agent lines reaches no crawler.
#'     A warning only when the value is not an absolute URI
#'     (RFC 3986 section 4.3); the value is read up to the line's first
#'     \code{#}, so it holds no fragment. \code{X-RSL} and other keys stay
#'     \code{unknown_directive}. \cr
#'   \code{unknown_directive} \tab warning \tab
#'     A directive this profile does not recognize. A key that is valid
#'     UTF-8 and holds a look-alike character, as \code{user_agent_cut}
#'     lists them, names it and gives the ASCII spelling
#'     (\code{Disallow} for a key written with a Cyrillic a). An ASCII key
#'     that is a near miss of \code{User-agent}, \code{Allow} or
#'     \code{Disallow} (one edit from \code{allow}, two from the others,
#'     such as \code{Disavow}; equal to one once the run of non-letters
#'     leading it is removed, such as \code{/Disallow} or
#'     \code{///Disallow}; or \code{Deny}; not a key in range of both
#'     \code{allow} and \code{disallow}, such as \code{Dallow}) names the
#'     directive it resembles and what the line does: a rule near miss
#'     applies on no engine; for a User-agent near miss it gives Google's
#'     reading only (the line starts no group, so the rules after it stay
#'     with the group above, naming its crawlers, are in no group before
#'     the first User-agent line, or, between stacked User-agent lines,
#'     join the next group) and adds that Bing and Yandex may read the
#'     following lines differently. In a body over 512,000 bytes it leaves
#'     out what the line does to the rules after it. That sentence stays
#'     for ASCII keys. A key led by an invisible, space or separator
#'     character, as \code{user_agent_cut} defines them, names it, and when
#'     the key without them (and without any before its colon) is
#'     \code{User-agent}, \code{Allow}, \code{Disallow} or \code{Sitemap},
#'     says so and gives Google's reading: Google does not apply the rule,
#'     or, for \code{User-agent}, the line starts no group, worded as for a
#'     near miss and ending the same way. One only before the colon of
#'     those four keys is no unknown key, as Google reads them by their
#'     start. A U+FEFF that starts the line is named by
#'     \code{misplaced_byte_order_mark}, and the key is read past it. \cr
#'   \code{empty_user_agent} \tab error \tab
#'     A User-agent line with an empty value. \cr
#'   \code{user_agent_cut} \tab warning or info \tab
#'     A User-agent value Google's matcher reads only up to its first
#'     character outside letters, \code{_} and \code{-}, such as
#'     \code{Foo Bot} or \code{Googlebot/2.1}; the message names the token
#'     read, or says it names no crawler (\code{*bot}), and states the
#'     effect: there the written value does not match its own record, so a
#'     crawler going by it gets another group naming it, else
#'     \code{User-agent: *}, else no rules. A warning in four cases: the
#'     value holds a look-alike character (below), whatever the token, as
#'     no byte compare matches it; the token read is a documented Google
#'     crawler token the value did not mean (\code{Googlebot Image}, read
#'     as \code{Googlebot}); the value is led by \code{*} (below); or it is
#'     a User-Agent header naming a Google token (below).
#'     Otherwise info: a version suffix
#'     (\code{Googlebot/2.1}) or a trailing \code{*}, as the token read is
#'     the crawler the value names, and any other token, as Google's
#'     crawlers do not go by it (said only for a value that holds no
#'     Google token's name, even split by bytes Google does not read or
#'     spelled with a look-alike letter, so not for \code{"Googlebot"} or
#'     for \code{Googlebot} after or holding U+2028 or a Latin-1 byte, or
#'     with a Cyrillic o, and not for a value Google reads no token from
#'     that holds a \code{*}, such as \code{"*"}); once per file, the first
#'     row with that sentence adds that a reader holding to RFC 9309's
#'     product token (letters, \code{_} and \code{-}, section 2.2.1) ignores
#'     the line, as the package's \code{rfc9309} reader does, with a count
#'     of the other cut lines it holds for. A versioned ClaudeBot value
#'     (\code{ClaudeBot/1.0}, \code{claudebot/2}: \code{/} and a version
#'     after the token) is a warning, and says instead that ClaudeBot
#'     compares the whole value, as its crawl showed (observed 2026-11-22),
#'     so the line does not name it, and which group it gets: the groups
#'     whose value is \code{ClaudeBot} whole, else \code{User-agent: *},
#'     else no rules, counting in a body over Google's 512,000 bytes only
#'     the lines that end inside them. That may be the line's own group,
#'     through another of its lines. Where those groups allow a path the
#'     line's group disallows, as Google's matcher reads both, the row names
#'     the path; on a body cut at \code{max_bytes} it states no group. The
#'     Bing and Yandex
#'     matchers do not cut the value. A value that is valid UTF-8 and holds
#'     a look-alike character, from a closed list of common ones (Unicode
#'     hyphens and dashes such as U+2011, U+2212 and U+FF0D, U+FF3F
#'     FULLWIDTH LOW LINE, and some Cyrillic and Greek letters that look
#'     like one ASCII letter, such as U+0430 and U+03BF)
#'     adds a sentence naming each by code point and name with its byte
#'     offset, at most ten, and giving the ASCII spelling, which no byte
#'     compare matches; U+00AD SOFT HYPHEN is named as invisible and dropped
#'     from the spelling. The sentence names the package's Bing or Yandex
#'     matcher only when the spelling is a crawler that backend evaluates
#'     (\code{bingbot} written with a Cyrillic o). An invisible, space or
#'     separator character, chosen by Unicode property (Unicode 17.0.0):
#'     a non-ASCII space (Zs, such as U+00A0 NO-BREAK SPACE), a line or
#'     paragraph separator (U+2028, U+2029), a format character (Cf, such
#'     as U+200B, U+200E and the bidi controls, other than the prepended
#'     concatenation marks such as U+0600, which show a glyph), any other
#'     default-ignorable code point (such as a variation selector) or a C1
#'     control (U+0080 to U+009F), counts too and is named the same way,
#'     as a space or separator or as invisible, spelled as an ASCII space
#'     or dropped; an unassigned default-ignorable one is named as such,
#'     with no name. Google's parser
#'     strips ASCII whitespace only, so a value padded with no-break spaces
#'     before a comment looks right but is cut there. Such a sentence names
#'     no package matcher, and the row then ends saying that Bing and
#'     Yandex may read the value differently. A value that, without such
#'     characters and U+00AD, reads as a documented Google crawler token
#'     Google does not read here (\code{<U+200B>Googlebot}) is a warning,
#'     and in place of the effect sentence the row says, on condition, that
#'     Google's crawler of that token does not get the group through the
#'     line, or, when another line of the group can still reach it, only
#'     that Google does not read the line so: a line naming its parent
#'     token reaches it only when no other group names the token itself.
#'     In a group that also has \code{User-agent: *}, the fallback
#'     sentence excepts Google's crawlers that ignore \code{*} and that no
#'     line of the group reads. A cut value led by \code{*}
#'     once ASCII blanks and non-ASCII bytes before it are set aside, such
#'     as \code{*bot}, a \code{*} padded or followed by such a character,
#'     or a \code{*} after U+00AD or a Latin-1 A0 byte, is not read as
#'     \code{User-agent: *}: the row says so, and that on Google no
#'     crawler, Google's included, gets the group through the line, in
#'     place of the fallback and effect sentences, and, when another line
#'     of the group is \code{User-agent: *}, that the group still reaches
#'     every crawler no other group names by its token or its parent's,
#'     with the same exception, or else what a crawler no group names by its
#'     token or its parent's gets, excepting from the other
#'     \code{User-agent: *} group Google's crawlers that ignore \code{*} and
#'     that no group names. It is a warning, but
#'     info when another line of the group is \code{User-agent: *} and the
#'     value is valid UTF-8 holding no character this row names
#'     (\code{*bot}).
#'     A value that looks like a User-Agent header, the token read being
#'     \code{Mozilla} in any ASCII case followed by \code{/} and a digit
#'     (a browser-style header), or any other token but a listed one
#'     followed by \code{/}, a version and a comment that opens with
#'     \code{(} (a full header: \code{Foo/1.0 (compatible; bingbot/2.0)};
#'     not \code{Googlebot/2.1 (+http://...)}), is said to be one. When a
#'     whole run of ASCII letters, digits, \code{_} and \code{-} in it,
#'     outside a URL (a part between \code{;} and blanks holding
#'     \code{://} or starting with \code{+http} or \code{www.}), is a
#'     listed crawler token in any ASCII case, the first such token is
#'     named, as documented spelled, as the one likely meant, with the line
#'     to write instead (\code{User-agent: Googlebot}), in place of the
#'     effect sentence; a value naming none keeps it. The listed tokens are
#'     the documented Google tokens and the package's Bing (\code{bingbot},
#'     \code{adidxbot}) and Yandex (\code{YandexBot}, \code{Yandex},
#'     \code{YandexAdditionalBot}) tokens only, so \code{GPTBot} is not
#'     named. A Google token is a warning, saying
#'     where Google's crawler goes instead (the group naming the token or
#'     its parent, else \code{User-agent: *}, else no rules), but info, saying
#'     only "probably", when another line of the group still reaches it. In
#'     a file over Google's 512,000 bytes the row says where the crawler
#'     ends up is not stated, and only a line of the group naming the token
#'     itself makes it info. A Bing or Yandex token is info and says how
#'     the package's matcher selects the group: Bing and
#'     \code{YandexAdditionalBot} compare the whole value, and
#'     \code{YandexBot} (alias \code{Yandex}) takes a group only when its
#'     value is a prefix of \code{YandexBot/3.0}, which such a value is
#'     not; a value naming none is info. No matcher reads the named token
#'     from the value.
#'     Latin letters with
#'     diacritics are not look-alikes. Every other code names the agent as
#'     written, and a code that names a cut value adds a sentence pointing
#'     to this row; \code{duplicate_rule} names the token read. A line
#'     whose value holds a second directive key gets
#'     \code{directive_in_value} instead, and the sentence points there. \cr
#'   \code{directive_in_value} \tab warning \tab
#'     A User-agent, Allow, Disallow, Sitemap, Crawl-delay or Host value
#'     that holds a second directive key followed by a colon, as when a
#'     line break was lost (\code{User-agent: * Disallow: /private/}):
#'     after a space or tab in any ASCII case, or glued onto the text before
#'     it in its usual spelling only (\code{ExampleBotAllow: /}, not the
#'     \code{allow:} of \code{/swallow:x}), and then only before a blank,
#'     the value's end, \code{/} or \code{*} (Allow, Disallow), a digit
#'     (Crawl-delay), \code{http://} or \code{https://} (Sitemap), and for
#'     Host only before a dotted host name, and not after \code{?},
#'     \code{&}, \code{=}, \code{.} or \code{:} (not
#'     \code{/search?q=Allow:x} or \code{/Host:8080}). The value is read
#'     as Google's parser reads it, so a key in a comment, after a NUL,
#'     past the line buffer or with its colon past the first 512,000 bytes
#'     is not found. The message names the key and its byte
#'     column and states Google's reading only: the text from the key on is
#'     part of the value, so its directive is lost; on a User-agent line, the
#'     token Google's matcher reads, as \code{user_agent_cut} would say
#'     (and that a Google crawler the value did not mean follows the
#'     group), which group a crawler going by the text before the key gets
#'     (a group naming its parent token counts; in a group that also has
#'     \code{User-agent: *}, with the exception \code{user_agent_cut} gives
#'     for Google's crawlers that ignore \code{*}; and no rules for such a
#'     crawler unless a group names it), and,
#'     when the next User-agent line joins the group, whose rules then apply
#'     to this line's agent; then that Bing and Yandex may read the line
#'     differently. \code{user_agent_repeated_group} and
#'     \code{user_agent_duplicate_in_group} leave such a line out. When the
#'     key is glued onto the token Google reads (\code{ExampleBotAllow:}),
#'     the rows that name crawlers (the wildcard codes,
#'     \code{empty_disallow_with_full_block}, \code{user_agent_joined_*},
#'     \code{ai_training_token_stacked} and the crawler lists of other rows)
#'     name it as no crawler; otherwise they name the token Google reads
#'     (\code{Foo} for \code{Foo Disallow: /x}). \cr
#'   \code{user_agent_near_miss} \tab warning or info \tab
#'     A User-agent value that looks like a misspelling of a listed crawler
#'     (\code{Googlebot-Imag}, \code{ChatGPTUser}), so the group does not
#'     name that crawler. The list is the package's own, read from the
#'     operators' pages and public directories, plus the names in
#'     \code{extra_crawlers}; it is not every crawler there is. Both sides
#'     are compared with ASCII case, \code{-}, \code{_}, \code{.}, spaces
#'     and Unicode dashes and spaces dropped: the value equals a listed name
#'     then, or is one edit from exactly one (a character added, dropped or
#'     changed, or two neighbors swapped) with the same first character. A
#'     listed name in any ASCII case draws no row, nor does a value holding
#'     \code{/}, ending in \code{*}, \code{+} or a space and a version, or
#'     holding any other non-ASCII character, nor one the crawler takes as
#'     its name all the same (\code{YandexBo} for YandexBot). The message
#'     says which group the crawler gets instead and what correcting the
#'     name would change for it. Both are its own reader's, as the package
#'     records it for Google's, Bing's and Yandex's crawlers and the measured
#'     AI fetchers; any other crawler is read by Google's matcher, with the
#'     groups naming it, else \code{User-agent: *}, else no rules (RFC 9309
#'     section 2.2.1). A warning when a path it may fetch in the file as
#'     written is blocked once the name is corrected; the message names the
#'     path. Otherwise info: correcting the name would open a path, which is
#'     named, or no difference was found. The paths tried come from the rules
#'     of the two groups. The work is limited by the bytes to match, so on a
#'     file with many rules, long ones or many \code{*} the shorter paths are
#'     tried first, and the message of an info row says when only part was
#'     tried. Always info for a retired name (\code{claudeweb}); for
#'     a crawler whose operator says it generally ignores robots.txt
#'     (\code{FeedFetcher-Google}), where no group is stated; and where the
#'     group cannot be stated, such as on a body cut at \code{max_bytes}, or
#'     for ClaudeBot in a file that also names it with a version
#'     (\code{ClaudeBot/1.0}).
#'     The line keeps its \code{user_agent_cut} row, and one holding a second
#'     directive key gets \code{directive_in_value} only. \cr
#'   \code{user_agent_product_name} \tab info \tab
#'     A User-agent value that is exactly \code{Claude}, in any ASCII case:
#'     Anthropic's product name, not a crawler's. The crawler is called
#'     \code{ClaudeBot}, and \code{Claude-User} and \code{Claude-SearchBot} are
#'     separate names. The message suggests adding a
#'     \code{User-agent: ClaudeBot} line, or gives the line that already names
#'     it. Claude-User was observed not to take \code{Claude} as its name;
#'     whether ClaudeBot or Claude-SearchBot does is not known, so the message
#'     says to keep the line. One row per group, on its first such line. No
#'     other product name is reported. A line holding a NUL byte before any
#'     comment does not get this row, and neither does one that
#'     gets \code{user_agent_near_miss}, which only a name in
#'     \code{extra_crawlers} can cause here. \cr
#'   \code{rule_without_user_agent} \tab error \tab
#'     An Allow or Disallow outside a group for Google, or one that some
#'     readers keep and others leave outside a group after an empty User-agent.
#'     For example, a Crawl-delay before the empty line ends the Yandex
#'     matcher's stack while Google keeps its group. Where readers differ
#'     after an empty User-agent, the message says, from each reader's own
#'     parse, which group it adds the rule to (one above, or that of a line
#'     the package's Bing and Yandex matchers read a value on that Google
#'     reads as empty:
#'     a NUL, vertical tab or form feed), which puts it in no group (tied to
#'     the empty line only where a crawler named there would take the rule),
#'     which reads no rule on the line, and which does not read the file. It
#'     suggests naming a crawler or deleting empty User-agent lines when
#'     a reader leaves the rule outside a group because of an empty line. \cr
#'   \code{allow_all_disallow} \tab info \tab
#'     An empty Disallow value, the allow-all idiom: the line adds no
#'     restriction. In a group that names a crawler and not \code{*}, the
#'     message adds that those crawlers follow this group, merged with any
#'     other group naming them, and not the \code{User-agent: *} group
#'     when the file has one. \cr
#'   \code{empty_rule_value} \tab warning \tab
#'     An empty Allow value, which the matcher ignores, or an empty Disallow
#'     value outside any group or on a line holding a NUL byte. When a NUL
#'     byte right after the colon hides the path, the message says that the
#'     first NUL ends the line, so the directive imposes no restriction and
#'     the text after the NUL is ignored. \cr
#'   \code{rule_missing_leading_slash} \tab warning \tab
#'     A pattern not led by \code{/} or \code{*}; it never matches. A full
#'     \code{http} or \code{https} URL gets a message naming the path and
#'     query to write instead; under [robots_validate_url()] it also says
#'     when the URL's origin differs from the robots.txt origin, naming a
#'     non-ASCII host by its A-label (punycode). \cr
#'   \code{rule_cut_by_comment} \tab warning \tab
#'     A \code{#} with no space or tab before it starts a comment inside an
#'     Allow or Disallow value, cutting the rule at the \code{#}. A vertical
#'     tab or form feed before the \code{#} still counts as no space. \cr
#'   \code{rule_cut_by_nul} \tab warning \tab
#'     A NUL byte inside an Allow or Disallow value: Google's matcher ends
#'     the line at its first NUL, so the rule is cut there, while the
#'     package's Bing and Yandex matchers read the NUL as a byte of the rule,
#'     even one at the value's end. A NUL in a comment, which every engine
#'     ignores, right after the colon (\code{empty_rule_value}) or past the
#'     line buffer is not reported. \cr
#'   \code{rule_inner_dollar} \tab warning \tab
#'     A \code{$} before a pattern's end; it matches a literal \code{$}. \cr
#'   \code{rule_inner_whitespace} \tab warning \tab
#'     A pattern holds a space, tab, vertical tab or form feed; crawlers
#'     request URLs with it percent-encoded, so the rule never matches. \cr
#'   \code{rule_dot_segment} \tab warning \tab
#'     A pattern holds a \code{.} or \code{..} path segment, after a
#'     \code{/} and before a \code{/}, a \code{?} or a final \code{$}. Some
#'     URL parsers remove dot segments before requesting (RFC 3986 section
#'     5.2.4), so the rule may never match; the v1 evaluators' default
#'     \code{url_normalization = "rfc3986"} removes the segment from the URL
#'     too (ADR 0002). Not checked past a \code{?} or a \code{*}; an escaped
#'     \code{\%2E} is not a dot here; \code{rule_escaped_unreserved} notes a
#'     whole escaped segment instead. One per rule line. \cr
#'   \code{rule_control_character} \tab warning \tab
#'     A pattern holds an ASCII control byte, 0x01 to 0x08 or 0x0E to 0x1F.
#'     RFC 9309 section 2.2 excludes it from a path pattern and RFC 3986 bars
#'     it from a URL, so crawlers request it percent-encoded, and Google's
#'     matcher, which compares the pattern as written, matches no URL they
#'     send. NUL, tab, VT and FF have their own codes; DEL (0x7F) is allowed
#'     and gets none. One per rule line; a byte the parser never reads, such
#'     as one after a NUL or in a comment, is not reported. \cr
#'   \code{rule_unencoded_character} \tab warning \tab
#'     A pattern holds a raw \code{\{}, \code{|} or \code{\}}. RFC 3986 bars
#'     them from a URI, so a client that encodes one sends \code{\%7B},
#'     \code{\%7C} or \code{\%7D}, which the matchers do not match: the
#'     package's Google, Bing and Yandex matchers compare the rule as written,
#'     so it matches only a URL that carries the raw character. One per rule
#'     line, naming each byte with its escape. A value shaped like an unfilled
#'     \code{\{\{name\}\}} or \code{*|NAME|*} placeholder says so, naming the
#'     first one. A value written as a full URL gets its
#'     \code{rule_missing_leading_slash} row alone, which says it matches no
#'     URL. \cr
#'   \code{rule_escaped_unreserved} \tab warning \tab
#'     A pattern percent-escapes an unreserved character, such as \code{\%7E}
#'     for \code{~}. Google matches only the escape, never the character,
#'     though RFC 9309 section 2.2.2 decodes it. An escaped \code{\%2E} that is
#'     a whole path segment, bounded as \code{rule_dot_segment} bounds a
#'     literal dot, also gets a sentence on the URL parsers that remove it.
#'     One per rule line. \cr
#'   \code{rule_invalid_percent_escape} \tab warning \tab
#'     A pattern holds a \code{\%} that starts no two-hex-digit escape. The
#'     package's Google, Bing and Yandex matchers compare it as written, and
#'     a URL writes a literal \code{\%} as \code{\%25}, so the rule matches
#'     only URLs that carry the raw \code{\%}. A value holding a
#'     \code{\%name\%} or \code{[\% name \%]} placeholder, read as written in
#'     the file, gets that message with the placeholder named, whatever the
#'     hex digits: Google
#'     and Bing upper-case a name led by an escape, so \code{\%date\%} matches
#'     \code{\%DAte\%} there, and nothing on Yandex, which upper-cases the
#'     URL's escapes but not the pattern's. A name led by an upper-case
#'     escape of an unreserved character (\code{[\%41bc\%]}) matches nothing
#'     on Yandex either, which decodes that escape in the URL. A name of only
#'     two hex digits, as in \code{\%A9\%}, is an escape and no placeholder. A
#'     \code{\%}, or \code{\%} and one hex digit, at the pattern's end or
#'     before a \code{*} matches any escape it begins on Google and Bing,
#'     which may be meant, and gets its own message. The package's Yandex
#'     matcher upper-cases the URL's escapes and decodes those of unreserved
#'     characters first, so there such a rule misses an escape like
#'     \code{\%7E}. Google and Bing compare the digit's case, so a lower-case
#'     digit matches only lower-case escapes there, which RFC 3986 section
#'     2.1 advises against, and none on Yandex. When a NUL cuts the value,
#'     the message says that Google ends the rule there while the package's
#'     Bing and Yandex matchers read the NUL as a byte of the rule. One per
#'     rule line, naming up to ten \code{\%} with the two bytes after each,
#'     quoted as
#'     written in the file; a control or non-ASCII byte, or a single quote,
#'     is shown by its hex code. \cr
#'   \code{rule_lowercase_escape} \tab warning \tab
#'     A pattern holds a lower-case percent-escape, such as \code{\%3c}.
#'     Google upper-cases the escape in a pattern but not in the URL, so a URL
#'     written with it never matches the rule; Bing upper-cases it too, and
#'     the package's Yandex matcher compares the pattern as written but
#'     upper-cases the URL's escapes, so there the rule matches no URL. One per
#'     rule line. A line whose group already has the rule in upper case gets
#'     \code{rule_lowercase_escape_twin} instead, and a line reported as
#'     \code{accepted_directive_prefix_redundant} gets neither. \cr
#'   \code{rule_lowercase_escape_twin} \tab info \tab
#'     A pattern with a lower-case percent-escape whose own group has the
#'     same rule with the escape in upper case, as Shopify's default writes
#'     \code{\%2b} beside \code{\%2B}. Google and Bing upper-case the escape,
#'     so the line repeats that rule and a URL written with the lower-case
#'     escape matches neither; the package's Yandex matcher compares the
#'     pattern as written but upper-cases the URL's escapes, so there the line
#'     matches no URL. The message names the twin's line, and the line
#'     gets no \code{duplicate_rule} row. Not reported for a line holding a
#'     NUL byte, nor for or against a key such as \code{DisallowAITraining},
#'     whose own row says what it repeats. \cr
#'   \code{rule_replacement_character} \tab info \tab
#'     A pattern holds U+FFFD, the
#'     replacement character a decoder writes for bytes it could not read.
#'     One per rule line. \cr
#'   \code{rule_invisible_character} \tab info \tab
#'     A pattern holds an
#'     invisible or formatting character, such as U+200B or U+2066. One per
#'     rule line, naming up to ten. One that ends a pattern led by \code{/}
#'     or \code{*} is left to \code{rule_trailing_invisible_character}. \cr
#'   \code{rule_trailing_invisible_character} \tab warning \tab
#'     A pattern that starts with \code{/} or \code{*} ends, after the ASCII
#'     whitespace the parser trims and before a final \code{$}, in an
#'     invisible, space or separator character as \code{user_agent_cut}
#'     defines them, U+00AD included (\code{Disallow: /private/} followed by
#'     U+00A0). Google's parser keeps it and percent-encodes it
#'     (\code{\%C2\%A0}), so the rule matches only URLs holding it there:
#'     such a Disallow does not block \code{/private/x}. The message names
#'     each distinct such character once by code point and first byte, up
#'     to ten, and says that Bing and
#'     Yandex may read the rule differently. Not for a value that is not
#'     valid UTF-8 or that the line buffer cuts. \cr
#'   \code{rule_possible_mojibake} \tab info \tab
#'     A pattern holds two or
#'     more sequences that read like UTF-8 decoded as Latin-1 and encoded
#'     again. One per rule line, naming up to ten. \cr
#'   \code{empty_sitemap_value} \tab warning \tab
#'     A Sitemap line with an empty value. \cr
#'   \code{invalid_sitemap_url} \tab warning \tab
#'     A Sitemap value that is not a valid absolute URL, or holds a space,
#'     tab or control byte. \cr
#'   \code{unsupported_sitemap_scheme} \tab warning \tab
#'     A Sitemap scheme other than \code{http}, \code{https} or \code{ftp}. \cr
#'   \code{sitemap_internal_host} \tab warning \tab
#'     A valid Sitemap URL whose host is probably an internal one left in
#'     the file: a single-label host (not an IPv6 literal) or
#'     \code{localhost} or a name under it, which the public cannot reach,
#'     or an IPv4 literal of four decimal octets, any address, public ones
#'     included (its message says only a private or loopback one cannot be
#'     reached). Read on the host case-folded, its root dot dropped; other
#'     names of two or more labels, such as under \code{.internal},
#'     \code{.local} or \code{.lan}, are not flagged. A port alone never
#'     raises it; the message names an internal host's port. \cr
#'   \code{sitemap_cross_site} \tab info \tab
#'     A valid Sitemap URL on another registrable domain than the robots.txt
#'     URL as requested (the Public Suffix List, as for
#'     \code{redirect_cross_site}); another host of the same site, the scheme
#'     and the port are not compared. A host under no listed suffix is
#'     compared whole, as redirects are (\code{www.shop.example} is another
#'     site than \code{shop.example}). Hosting a sitemap elsewhere is
#'     allowed, but Google documents that a robots.txt reference lets it
#'     list only the referring site's URLs. Only from
#'     [robots_validate_url()]: supplied text has no robots.txt URL. Not on a
#'     line that has \code{sitemap_internal_host}. \cr
#'   \code{sitemap_escaped_whitespace} \tab info \tab
#'     A valid Sitemap URL whose path, as written, holds an escaped space or
#'     other whitespace byte (\code{\%20}, \code{\%09} to \code{\%0D}, hex in
#'     either case); the message names the first. A valid URL, but unusual
#'     in a sitemap URL. The query, the fragment, \code{+},
#'     \code{\%2520} and \code{\%C2\%A0} are not read. Not on a line that has
#'     \code{sitemap_internal_host} or \code{sitemap_cross_site}. \cr
#'   \code{wildcard_disallows_not_inherited} \tab warning or info \tab
#'     A named User-agent group lacks \code{User-agent: *} Disallows that
#'     block a path its own rules allow, so its crawlers may crawl it: the
#'     group replaces \code{User-agent: *} for them instead of adding to it.
#'     Says so when the group holds no Disallow. Info, not a warning, for an
#'     explicit grant: \code{Allow: /} or an empty \code{Disallow:} and no
#'     other Disallow. Not for a full block, nor for
#'     \code{AdsBot-Google}, \code{AdsBot-Google-Mobile},
#'     \code{Mediapartners-Google} and \code{APIs-Google}, which ignore
#'     \code{User-agent: *} anyway. Anchored on the group's first User-agent
#'     line. Not reported for a body cut at \code{max_bytes}. \cr
#'   \code{allow_reopens_wildcard_disallow} \tab warning or info \tab
#'     An Allow in a named User-agent group reopens a path that
#'     \code{User-agent: *} disallows and the group's own Disallows block
#'     (\code{Disallow: /} with \code{Allow: /company}, where
#'     \code{User-agent: *} disallows \code{/company/search/}). Names each
#'     path with the Allow and the \code{User-agent: *} Disallow, ten at
#'     most. Info, not a warning, when only an every-path Allow such as
#'     \code{Allow: /} reopens them (an explicit grant). Not for
#'     \code{AdsBot-Google}, \code{AdsBot-Google-Mobile},
#'     \code{Mediapartners-Google} and \code{APIs-Google}. Anchored on the
#'     group's first User-agent line. Not reported for a body cut at
#'     \code{max_bytes}. \cr
#'   \code{wildcard_rules_not_inherited} \tab info \tab
#'     A named User-agent group lacks some \code{User-agent: *} rules, which
#'     its crawlers therefore do not obey; rules
#'     \code{wildcard_disallows_not_inherited} and
#'     \code{allow_reopens_wildcard_disallow} report are left out. Where
#'     the merged named groups disallow \code{/} and hold no non-empty
#'     \code{Allow}, only the lost \code{User-agent: *} Allow rules are
#'     listed. Groups with the same remaining rules share one row, anchored
#'     on the earliest group's first User-agent line. Not reported for a body
#'     cut at \code{max_bytes}. On a body that is not valid UTF-8, which
#'     Claude-User reads with each invalid sequence as U+FFFD, none of these
#'     three codes names Claude-User. \cr
#'   \code{named_group_not_obeyed} \tab warning \tab
#'     A group names a crawler token whose reader obeys another group: a
#'     group naming \code{ChatGPT-User} and not \code{OAI-SearchBot}, as
#'     ChatGPT's page fetches follow only a group naming
#'     \code{OAI-SearchBot} (observed). The message says how to restrict
#'     them, that the rules then also apply to OpenAI's search crawling, and
#'     that whatever a group naming \code{OAI-SearchBot} disallows is refused
#'     to ChatGPT's fetches too (observed, also beside a separate
#'     \code{OAI-SearchBot} group). Tokens are read as
#'     Google's matcher reads them, ignoring ASCII case; a User-agent line
#'     that ends past Google's 512,000 bytes is not counted. One per file,
#'     on the first such group's first \code{ChatGPT-User} line, with a
#'     count of the other such groups. Not reported for a body cut at
#'     \code{max_bytes}. \cr
#'   \code{wildcard_group_not_obeyed} \tab warning or info \tab
#'     The \code{User-agent: *} groups hold a non-empty Disallow and no group
#'     names \code{OAI-SearchBot}, so they do not stop ChatGPT's page
#'     fetches (\code{ChatGPT-User}), which follow only such a group. A
#'     warning when a \code{*} group has \code{Disallow: /}, info when it
#'     restricts only some paths. Labeled inferred when the file names a
#'     crawler other than \code{ChatGPT-User}, \code{GPTBot},
#'     \code{ChatGPT}, \code{OpenAI} and \code{OAI}, a shape no probe
#'     covered. A User-agent line that ends past Google's 512,000
#'     bytes is not counted. One per file, on the \code{User-agent: *} line
#'     of the group holding the first such Disallow. Not reported for a body
#'     cut at \code{max_bytes}. \cr
#'   \code{agent_family_partial} \tab info \tab
#'     The file names some of one vendor's robots.txt tokens and not the
#'     others: Anthropic's \code{ClaudeBot}, \code{Claude-SearchBot} and
#'     \code{Claude-User}, OpenAI's \code{GPTBot}, \code{OAI-SearchBot} and
#'     \code{ChatGPT-User}, or Google's \code{Googlebot} and its control
#'     token \code{Google-Extended}, whose group also binds Gemini's user
#'     fetcher. The message lists each token left out,
#'     its role (training, search, user-triggered or control) and what the
#'     evidence records it doing with groups, or "untested". A User-agent
#'     line that ends past Google's 512,000 bytes is not counted. One per
#'     vendor, on the first line naming one of its tokens. Not reported for a
#'     body cut at \code{max_bytes}. \cr
#'   \code{query_slash_encoded} \tab warning \tab
#'     A Disallow whose query, the pattern text after its first written
#'     \code{?}, holds \code{/} (\code{/a?b=/c}, \code{/*?*/c}), in a group
#'     that applies to Claude-User: a group naming it when any group does,
#'     else \code{User-agent: *}. Claude-User checks a URL's query with each
#'     \code{/} written as \code{\%2F} (observed 2026-11-26), so the rule
#'     does not stop it; ChatGPT-User keeps \code{/} (observed, one case).
#'     When another of those Disallows already matches every URL the rule is
#'     written for (\code{Disallow: /a} beside \code{/a?b=/c}), the message
#'     names its line.
#'     A \code{/} only before the \code{?}, a \code{*} that could span the
#'     URL's \code{?} (\code{/a*/c}), a value not led by \code{/} or
#'     \code{*}, an empty Disallow, an Allow and a Disallow an identical
#'     Allow ties draw none. A User-agent or rule line
#'     that ends past Google's 512,000 bytes is not counted. One per file,
#'     on the first such Disallow, with a count of the other such lines. Not
#'     reported for a body cut at \code{max_bytes}, nor for a body that is
#'     not valid UTF-8, which Claude-User reads with each invalid sequence
#'     as U+FFFD (\code{reader = "claude"} of
#'     [robots_evaluate_text_v1()]). \cr
#'   \code{ai_training_preference} \tab info \tab
#'     A User-agent line names the AI-training policy token
#'     \code{__usage_ai-training}; the message lists its group's own rules.
#'     One per group, on its first such line. \cr
#'   \code{ai_training_token_near_miss} \tab warning \tab
#'     A User-agent value close to the policy token that does not match it
#'     exactly, such as \code{__usage_ai_training} or
#'     \code{__usage_ai-training/1.0}. \cr
#'   \code{ai_training_group_extra_line} \tab warning \tab
#'     A directive such as \code{Crawl-delay} in a group that names only the
#'     policy token, before its last rule or anywhere in the file's last
#'     group; file-level Sitemap, Host and \code{Clean-param} lines are left
#'     out.
#'     \cr
#'   \code{ai_training_token_stacked} \tab warning \tab
#'     A policy-token User-agent line (\code{__usage_}, or a near miss)
#'     shares a group with \code{User-agent: *}, or with a crawler or other
#'     policy token from which a directive line separates it, so the group's
#'     rules reach them too. \cr
#'   \code{user_agent_joined_across_directive} \tab warning \tab
#'     A User-agent line joins the open group across a directive such as
#'     Sitemap or Crawl-delay, so that group's rules also reach the agents
#'     before it; the message names those agents, the rule lines, a full
#'     block, and where Bing and Yandex end the group, or that their reading
#'     of a line is untested (for a colon-less `Crawl-delay 5`, what Bing's
#'     tester did with one there; for another colon-less Disallow or
#'     Crawl-delay, the similar line the tester saw).
#'     Anchored on the joined line. \cr
#'   \code{user_agent_joined_across_blank} \tab info \tab
#'     A User-agent line shares a group with the agents before it across
#'     blank or comment lines only: Google and Bing join them, Yandex ends
#'     the group at the first such line. Anchored on the joined line. \cr
#'   \code{user_agent_repeated_group} \tab info \tab
#'     A crawler (or \code{*}) is named in a later group as well as an
#'     earlier one, so Google, Bing and Yandex merge the groups. Anchored on
#'     the later group's first line naming it; the message lists the earlier
#'     lines. A name on line 1 behind a UTF-8 byte-order mark is left out,
#'     since Bing does not read that line as User-agent. \cr
#'   \code{user_agent_duplicate_in_group} \tab info \tab
#'     A User-agent line repeats a name, in any case or \code{*}, already in
#'     its own group, which changes nothing (RFC 9309 section 2.2.1). Anchored
#'     on the repeated line; the message names the first line naming it and,
#'     in a file with a misspelled field name that Bingbot obeys, which of
#'     Bing, its crawlers and Yandex read only the repeat as a User-agent
#'     line. Blank,
#'     comment, Crawl-delay and unknown-field lines between the two names were
#'     checked against the Bing and Yandex testers (2026-11-21). A name on
#'     line 1 behind a UTF-8 byte-order mark is left out, as for
#'     \code{user_agent_repeated_group}. On a body that is not valid UTF-8,
#'     which Claude-User reads with each invalid sequence as U+FFFD and so may
#'     read a line fewer, neither this code nor
#'     \code{user_agent_repeated_group} reports a line naming Claude-User. \cr
#'   \code{user_agent_groups_same_rules} \tab info \tab
#'     Separate groups written in plain User-agent, Allow and Disallow lines
#'     give their crawlers the same rules, as written, so their User-agent
#'     lines could be stacked in one group (RFC 9309 section 2.2.1).
#'     Optional cleanup. Anchored on the first group's first line; the
#'     message names the other groups and the stacked group. Not reported
#'     for a body cut at \code{max_bytes}. \cr
#'   \code{empty_disallow_with_full_block} \tab warning \tab
#'     The rules one crawler follows hold an empty \code{Disallow:} and a
#'     full block (\code{Disallow: /}, no non-empty Allow): Google and Bing
#'     block every path, Yandex allows the paths no longer Disallow matches.
#'     Anchored on the full-block line. Not reported for a body cut at
#'     \code{max_bytes}. \cr
#'   \code{disallow_tied_by_allow} \tab warning \tab
#'     A Disallow never takes effect: an Allow with the identical pattern
#'     applies to the same crawlers and wins the tie. Anchored on the
#'     Disallow line; the message names the Allow line. Not reported for a
#'     line with an \code{accepted_directive_prefix_canceled} or
#'     \code{accepted_directive_prefix_redundant} row. \cr
#'   \code{duplicate_rule} \tab info \tab
#'     An Allow or Disallow repeats an earlier rule of the same type and
#'     pattern for the same crawlers, so it has no effect. Anchored on the
#'     repeat; the message names the earlier line. When the groups share
#'     the crawler only because Google's matcher cuts two written User-agent
#'     values to one token, the message says the repeat is Google's only and
#'     names the values, and that a matcher comparing the whole value keeps
#'     those groups apart. No other line is said to repeat a key such as
#'     \code{DisallowAITraining}, whose own row says what it repeats. \cr
#'   \code{rule_query_parameter_position} \tab info \tab
#'     An Allow or Disallow pattern names a query parameter right after its
#'     first \code{?} (\code{/items/*?sort=}), so it may miss URLs where that
#'     parameter follows another one (\code{/items/x?a=1&sort=}); for an
#'     Allow, the gap can leave such URLs restricted. The message shows one
#'     such URL. Not reported when the same crawlers also have the rule
#'     with that \code{?} written \code{*&}, or written \code{&} when a
#'     \code{*} stands right before that \code{?} (\code{/*?sort=}, not
#'     \code{/a*b?sort=}). Not reported for a body cut at \code{max_bytes}.
#'     \cr
#'   \code{rule_query_parameter_valueless} \tab info \tab
#'     A Disallow pattern ends in a query parameter and its \code{=}, with
#'     nothing after the \code{=} but \code{*} (\code{/*?s=},
#'     \code{/*?s=*}, \code{/*&s=}), so it blocks the parameter with a value
#'     (\code{/x?s=1}) but not the same parameter written without one
#'     (\code{/x?s}): the pattern matches the \code{=} literally (RFC 9309
#'     section 2.2.2). Reported only when the rule decides the URL with a
#'     value and the URL without one comes out allowed under every rule the
#'     crawlers have, so a sibling such as \code{Disallow: /*?s} silences
#'     it. The row also appears where the file's own Allow opens the URL
#'     without a value (\code{Allow: /*?s$}), since the file may mean it.
#'     One row per set of crawlers, on its first User-agent line,
#'     listing five rules at most, then a count; the message shows both
#'     URLs and suggests no rewrite. A line can also get
#'     \code{rule_query_parameter_position}: the two gaps differ, and both
#'     rows stand. Past a fixed amount of work, as for
#'     \code{rule_slash_split}, candidates get no row and
#'     \code{rule_check_stopped} says so. Not reported for a body cut at
#'     \code{max_bytes}. \cr
#'   \code{rule_query_crawl_not_index} \tab info \tab
#'     A Disallow pattern holds \code{?}, \code{=} or \code{&}, so it may
#'     target URL parameters. The note says robots.txt controls crawling,
#'     not indexing: a blocked URL may still be indexed without its content,
#'     a page-level noindex works only on a page the crawler may fetch, and
#'     \code{rel=canonical} consolidates rather than excludes. One row per
#'     file, on the first such line, listing five lines at most, then a
#'     count. A heuristic on the pattern text. \cr
#'   \code{rule_star_led_pattern} \tab info \tab
#'     An Allow or Disallow pattern starts with \code{*} (\code{*.pdf}),
#'     outside RFC 9309's path-pattern grammar, \code{path-pattern = "/"
#'     *UTF8-char-noctl} (section 2.2). Google's matcher lets a \code{*}
#'     match any run of bytes, none included, from the path's first byte
#'     on, and counts each \code{*} as one byte of the rule's length when
#'     the longest matching rule decides. Bing and Yandex may read it
#'     differently. Only rules of a group with a non-empty User-agent
#'     count. One row per file, on the first such line, listing five lines
#'     at most, then a count; it suggests no rewrite, since the added byte
#'     of a \code{/*} form can change which rule wins. A body cut at
#'     \code{max_bytes} is checked on the lines read. \cr
#'   \code{rule_wildcard_length_split} \tab warning \tab
#'     An Allow and a Disallow of one group that Yandex's crawlers select
#'     decide a path one way for Google and Bing and the other for Yandex
#'     (\code{Allow: /} with \code{Disallow: /*} blocks \code{/} on Google
#'     and Bing and opens it on Yandex): Google and Bing count each
#'     \code{*} and a final \code{$} in a rule's length, Yandex neither.
#'     Anchored on the Disallow line; the message names the first Allow that
#'     shows it, a path, and which of the package's Google, Bing, Yandex and
#'     RFC 9309 matchers allow it and which block it. Past a fixed amount of
#'     work, as for \code{rule_slash_split}, Disallows get no row and
#'     \code{rule_check_stopped} says so. Not reported for a body cut at
#'     \code{max_bytes}. \cr
#'   \code{rule_slash_pair} \tab info \tab
#'     The same crawlers have a literal Allow or Disallow pattern both
#'     without and with a trailing \code{/} (\code{/notes} and
#'     \code{/notes/}). The bare pattern also matches every path the slash
#'     pattern matches, the bare URL and paths that go on without a
#'     \code{/}. Anchored on the later line; the message names the earlier
#'     one and calls neither redundant. \cr
#'   \code{rule_slash_split} \tab info or warning \tab
#'     A crawler gets a different decision for the bare URL \code{P} than
#'     for the slash URL \code{P/} of a literal rule \code{P/}, which a
#'     server redirect between them makes matter. An Allow that opens
#'     \code{P/} while \code{P} stays disallowed is anchored on the Allow
#'     line; Disallows that block \code{P/} while \code{P} stays allowed get
#'     one row per group of crawlers, on its first User-agent line, listing
#'     five rules at most, then a count. Once per file, the row listing the
#'     first such Disallow that applies to Claude-User (a group naming it,
#'     else \code{User-agent: *}) adds that Claude-User strips a trailing
#'     \code{/} from a path before matching (observed 2026-11-26), so it may
#'     fetch \code{P/}, with a count of the other Disallow lines it reads the
#'     same way; that row is a warning when a group names Claude-User, and
#'     stays info through \code{*}. An Allow row in a group naming
#'     Claude-User says the Allow does not open \code{P/} for it. A body
#'     that is not valid UTF-8, which Claude-User reads with each invalid
#'     sequence as U+FFFD, gets neither sentence. Where a row of a group
#'     naming Claude-User lists the crawlers it holds for, it excepts
#'     Claude-User. On a file whose rules and crawlers
#'     would make the check costly, candidates past a fixed amount of work,
#'     linear in the file's rules, get no row, and
#'     \code{rule_check_stopped} says so. Not reported for a body cut at
#'     \code{max_bytes}. \cr
#'   \code{rule_end_anchor_query} \tab info \tab
#'     A Disallow whose pattern ends in \code{$} and holds no \code{?}
#'     (\code{/x/edit$}) blocks its path but not the same path with a query
#'     added (\code{/x/edit?x=1}): the \code{$} ends the match at the end of
#'     the path and query together. One that ends in \code{?$}
#'     (\code{/x?$}) blocks only the URL with an empty query (\code{/x?}).
#'     Reported only when the rule decides the
#'     path and the query URL comes out allowed under every rule the
#'     crawlers have. One row per group of crawlers, on its first User-agent
#'     line, listing five rules at most, then a count. The row's own text
#'     ends with the line to add (\code{Disallow: /x/edit?}, or
#'     \code{Disallow: /x?}), after any Allow that keeps the query open for
#'     some crawlers, or with that Allow where the line would not block it
#'     for any, before any note on the crawlers or a NUL.
#'     Past a fixed amount
#'     of work, as for \code{rule_slash_split}, candidates get no row and
#'     \code{rule_check_stopped} says so. Not reported for a body cut at
#'     \code{max_bytes}. \cr
#'   \code{allow_reopens_through_query} \tab warning \tab
#'     An Allow that opens with \code{*} or \code{/*} and then names a path
#'     (\code{*/x/}) also matches inside a query, so it allows
#'     \code{/c?q=/x/} while a Disallow blocks \code{/c}. Reported only when
#'     the Allow decides the query URL while the path stays blocked, and
#'     with every such Allow left out the query URL would be blocked too,
#'     under every rule the crawlers have. One row per group of crawlers, on
#'     its first User-agent line: the first Allow with the URL it allows and
#'     the Disallow that blocks the path, then the lines of the other
#'     Allows, four at most, then a count. Where this holds only because
#'     Google and Bing cut a User-agent value such as \code{bot*} to its
#'     token and so merge its group with another, the Allows get a row of
#'     their own that says so. A warning, as it reopens access the file
#'     tried to close, whatever its frequency.
#'     Past a fixed amount of work, as for \code{rule_slash_split}, Allows
#'     get no row and \code{rule_check_stopped} says so. Not reported for a
#'     body cut at \code{max_bytes}. \cr
#'   \code{rule_render_resource_blocked} \tab info \tab
#'     A Disallow whose pattern ends in a file type a page may load
#'     (\code{.js}, \code{.mjs}, \code{.cjs}, \code{.css}, \code{.json},
#'     \code{.wasm}) for every file of that type, such as \code{/*.js} or
#'     \code{/assets/*.css}, blocks the scripts, styles or data a page may
#'     need to show its content; an exact or named file such as
#'     \code{/app.js} is not read. Reported only when the
#'     rule decides such a file and, with every such rule left out, the
#'     file would be allowed, under every rule the crawlers have. One row
#'     per group of crawlers, on its first User-agent line: the first rule
#'     with a file it blocks, then the lines of the other rules, four at
#'     most, then a count. Past a fixed amount of work, as for
#'     \code{rule_slash_split}, rules get no row and
#'     \code{rule_check_stopped} says so. Not reported for a body cut at
#'     \code{max_bytes}. \cr
#'   \code{rule_prefix_sibling} \tab info \tab
#'     A literal rule with no trailing \code{/} or \code{$}
#'     (\code{Disallow: /feed}) also matches a longer path the same
#'     crawlers' rules list separately with the same type
#'     (\code{Disallow: /feeds}), which goes on from it without a
#'     \code{/}. Reported only when, with that line left out, the shorter
#'     rule decides its path, under every rule the crawlers have. The
#'     message says what the shorter rule matches, calls neither rule
#'     wrong and suggests no rewrite. One row per set of crawlers of the
#'     shorter rule's group, on its line, listing five pairs at most, then a
#'     count;
#'     a sibling listed for fewer crawlers names them. Past a
#'     fixed amount of work, as for \code{rule_slash_split}, rules get no
#'     row and \code{rule_check_stopped} says so. Not reported for a body
#'     cut at \code{max_bytes}. \cr
#'   \code{rule_check_stopped} \tab info \tab
#'     The file is too large for \code{rule_wildcard_length_split},
#'     \code{rule_slash_pair},
#'     \code{rule_slash_split}, \code{rule_end_anchor_query},
#'     \code{rule_query_parameter_valueless},
#'     \code{allow_reopens_through_query},
#'     \code{rule_render_resource_blocked} or
#'     \code{rule_prefix_sibling} to check
#'     every candidate quickly, so the check
#'     read only the first ones, in line order. The message gives the counts
#'     found, checked and skipped and names the earliest skipped rule; the
#'     skipped ones may have the same problem. At most one row per check,
#'     for the whole file (no line); each row's message says which check
#'     stopped by saying what that check looks for, and ends by naming
#'     \code{\link[=robots_validate_full]{robots_validate_full()}}, which
#'     checks them all. \cr
#'   \code{missing_user_agent} \tab error \tab
#'     Allow or Disallow rules exist but no line names a non-empty
#'     User-agent. \cr
#'   \code{html_body} \tab warning \tab
#'     The body looks like an HTML page, not a robots.txt. The message counts
#'     the lines a robots.txt reader acts on and the other lines, which set
#'     no rule for any reader (blank and comment lines not counted) and are
#'     left out of the report unless \code{per_line = TRUE}. Such a line can
#'     still keep two User-agent groups apart. See "HTML bodies". \cr
#'   \code{html_body_active_line} \tab warning \tab
#'     A line of an HTML body that at least one robots.txt reader acts on; the
#'     message names the readers and what they read the line as. \cr
#'   \code{xml_body} \tab warning \tab
#'     The body starts with markup (\code{<}), such as XML, not a robots.txt;
#'     its lines are still read and reported one by one. A body that opens
#'     with a markup comment (\code{<!--}) is treated as a robots.txt that
#'     starts with a comment, so it draws no \code{xml_body}; the comment line
#'     keeps its own \code{malformed_line} row. Only the first 4,096 bytes are
#'     sniffed. A body whose reads are binary (a NUL byte, or mostly invalid
#'     UTF-8, in those bytes) draws neither \code{xml_body} nor
#'     \code{json_body}; a body cut at \code{max_bytes} is also sniffed on its
#'     stored bytes: binary bytes in the cut-off part alone do not hide markup
#'     or JSON in the readable lines. \cr
#'   \code{json_body} \tab warning \tab
#'     The body looks like a JSON object or array, such as an API error, not a
#'     robots.txt; its lines are still read and reported one by one. Only the
#'     first 4,096 bytes are sniffed, and a binary read draws neither
#'     \code{json_body} nor \code{xml_body}, as described for \code{xml_body}.
#'     At most one of \code{html_body}, \code{xml_body} and \code{json_body} is
#'     reported per document, in that order of precedence. \cr
#'   \code{utf16_or_utf32_encoding} \tab warning \tab
#'     A raw or fetched body is UTF-16 or UTF-32, not UTF-8 (RFC 9309 section
#'     2.3): it starts with the byte-order mark of that encoding (a UTF-32
#'     mark is tested before the UTF-16 mark it starts with), or, with no
#'     mark, its first 4,096 bytes hold at least 8 code units, 90 percent or
#'     more of them one ASCII character each, and no byte but zero, printable
#'     ASCII, tab, carriage return or line feed. The message says which
#'     basis it is; the byte
#'     pattern is a heuristic and cannot know the intended encoding. Not
#'     reported for character input. \cr
#'   \code{no_rules} \tab info \tab
#'     The parser read no Allow or Disallow rule, so the document restricts
#'     nothing; when NUL bytes hide rules, \code{rules_after_nul_removal} is
#'     reported instead.
#'     Not reported for a body cut at \code{max_bytes}. \cr
#'   \code{rules_after_nul_removal} \tab warning \tab
#'     The NUL bytes hide Allow or Disallow rules: with them removed, the
#'     body holds rules that the parser and Google's matcher, which both end
#'     a line at its first NUL, never read. When the parser read no rule,
#'     every NUL-free rule is counted; UTF-16 text does this, and should be
#'     re-saved as UTF-8; reported in place of \code{no_rules}. Otherwise
#'     only grouped rules (after a User-agent line) on lines the parser does
#'     not read as rules, or in a group the NUL changes, are counted; a value
#'     the NUL only shortens is not. Reported even for a body cut at
#'     \code{max_bytes}. \cr
#'   \code{body_truncated} \tab warning \tab
#'     The body exceeded \code{max_bytes}; only lines before the cut were read
#'     (beside \code{compressed_body}, none was, and the row says so). The
#'     message also names, in plain words, every check skipped on such a
#'     body because lines past the cut could change its result: the codes
#'     above marked as not reported for a body cut at \code{max_bytes}. \cr
#'   \code{acquisition_input_invalid} \tab error \tab
#'     An input URL could not be turned into a robots.txt origin. \cr
#'   \code{acquisition_missing} \tab info \tab
#'     A 404 or 410: no robots.txt; what that means for crawling is in
#'     \code{message}. \cr
#'   \code{acquisition_http_4xx} \tab warning \tab
#'     Another 4xx; \code{message} names the status and what Google, Yandex
#'     and Bing may do. \cr
#'   \code{acquisition_http_429} \tab error \tab
#'     A 429 Too Many Requests, with each engine's reading in
#'     \code{message}. \cr
#'   \code{acquisition_http_5xx} \tab error \tab
#'     A 5xx, with each engine's reading in \code{message}. \cr
#'   \code{acquisition_http_protocol} \tab error \tab
#'     A 1xx or a status outside 100 to 599. \cr
#'   \code{acquisition_http_other_2xx} \tab info \tab
#'     A 2xx other than 200, such as 203 or 204; the body is still validated.
#'     \code{message} names how Google, Yandex and Bing read the status. \cr
#'   \code{acquisition_limit_exceeded} \tab error \tab
#'     A body with a 3xx status, an unknown status, or a 2xx whose libcurl and
#'     status-line statuses disagree exceeded \code{max_bytes} and was refused
#'     whole. \cr
#'   \code{acquisition_partial_response} \tab error \tab
#'     A partial HTTP response was rejected. \cr
#'   \code{acquisition_redirect_over_budget} \tab error \tab
#'     The redirect chain went past \code{redirect_limit}, five by default;
#'     \code{message} says what Google, Yandex and Bing may do, unless the
#'     limit was under five. \cr
#'   \code{acquisition_redirect_no_location} \tab error \tab
#'     A 3xx named no target to follow; no engine documents what it does. \cr
#'   \code{acquisition_redirect_loop} \tab error \tab
#'     A redirect led back to a URL already requested; no engine documents
#'     what it does. \cr
#'   \code{acquisition_redirect_empty_authority} \tab error \tab
#'     A 3xx named a Location with an empty authority followed by a path,
#'     such as \code{https:///host/robots.txt}, which was not followed;
#'     Google was observed to crawl as if there were no robots.txt. \cr
#'   \code{acquisition_redirect_downgrade} \tab error \tab
#'     An \code{https} to \code{http} redirect was refused for safety, which
#'     no engine documents doing. \cr
#'   \code{acquisition_redirect_non_http} \tab error \tab
#'     A redirect to a scheme other than \code{http} or \code{https} was
#'     refused for safety. \cr
#'   \code{redirect_past_engine_limit} \tab warning \tab
#'     Under a \code{redirect_limit} above five, the fetch followed more than
#'     five redirects to this file. Google stops after five and reads the
#'     site as having no robots.txt; \code{message} says what is known of
#'     Yandex and Bing. \cr
#'   \code{redirect_other_path} \tab info \tab
#'     The fetch redirected to another path on the same host, such as the
#'     home page; a warning when the page reached is HTML. \cr
#'   \code{redirect_same_site} \tab info \tab
#'     The fetch redirected to another host of the same registrable domain,
#'     such as \code{www} and the bare domain; a warning when the page
#'     reached is HTML. \cr
#'   \code{redirect_cross_site} \tab warning \tab
#'     The fetch redirected to another registrable domain, whose file is
#'     applied to this host. \cr
#'   \code{redirect_downgrade_followed} \tab info \tab
#'     Under \code{safety_level = "crawler"}, the fetch followed an
#'     \code{https} to \code{http} redirect, so part of the redirect chain
#'     went over plain \code{http}; \code{message} names each such hop. \cr
#'   \code{content_type_malformed} \tab warning \tab
#'     The fetched response's \code{Content-Type} is not one
#'     \code{type/subtype} media type with \code{name=value} parameters (RFC
#'     9110 section 8.3.1), or holds a comma outside a quoted string, as
#'     repeated fields joined with \code{", "} do (the same media type sent
#'     twice gets advice to send one field). \code{raw_text} holds the
#'     header as received. A missing header gives no row. \cr
#'   \code{content_type_not_text_plain} \tab warning \tab
#'     The fetched response's media type is not \code{text/plain} (RFC 9309
#'     section 2.3), compared ignoring ASCII case. The body is still read and
#'     validated (beside \code{compressed_body}, it was not, and the row says
#'     so); crawlers may still read it as a robots.txt. \cr
#'   \code{content_type_charset_unsupported} \tab warning \tab
#'     The \code{Content-Type} declares a \code{charset} other than
#'     \code{utf-8} or \code{us-ascii} and its aliases (a nonstandard UTF-8
#'     label such as \code{utf8} included), an empty one, or two different
#'     ones. The body is read as UTF-8 regardless, without conversion (beside
#'     \code{compressed_body}, it was not read, and the row says so). \cr
#'   \code{content_type_charset_conflict} \tab warning \tab
#'     The \code{Content-Type} declares \code{charset=us-ascii}, or one of its
#'     registered aliases such as \code{ascii}, over a body holding a byte of
#'     0x80 or above. Not reported for a UTF-16 or UTF-32 body, which
#'     \code{utf16_or_utf32_encoding} reports. \cr
#'   \code{acquisition_transport_failed} \tab error \tab
#'     A timeout, TLS, network or malformed-response failure, with each
#'     engine's reading in
#'     \code{message}. \cr
#'   \code{acquisition_safety_refused} \tab error \tab
#'     The guard refused the origin or a redirect target; \code{message}
#'     names the \code{safety_block_reason}. \cr
#'   \code{acquisition_failed} \tab error \tab
#'     Any other outcome that left no body; the reason is in
#'     \code{message}.
#' }
#'
#' For `accepted_directive_prefix`, Google's parser accepts any key that
#' starts with `allow`, `disallow` or `user-agent`, ignoring ASCII case, so
#' `DisallowAITraining: /` is read as `Disallow: /` and blocks the group's
#' crawlers, and `User-agents: *` heads a group as `User-agent: *` does
#' (ROBO-lgoehhhq). RFC 9309's grammar (section 2.2) has only `user-agent`,
#' `allow` and `disallow` records, leaving other records to the crawler
#' (section 2.2.4). The message names the key as written, shortened past 64
#' bytes, states Google's reading of it, names a look-alike, invisible or space
#' character in the key by code point and byte of the key (ROBO-xcmvvlkr) and
#' says that Bing and Yandex may
#' read the line differently. For a Disallow key it then says no crawler
#' operator documents the key as a directive, and points to a separate
#' `User-agent: __usage_ai-training` group, not stacked under another
#' User-agent line, as the AI-training opt-out.
#'
#' A Disallow key, whatever follows `disallow` in it, gets one row, whose code
#' says what the line does on Google now, read from the rules alone
#' (ROBO-xdzgtkmm). `accepted_directive_prefix_live` names the crawlers the
#' line blocks and what it blocks. `accepted_directive_prefix_canceled` names
#' the identical Allow without which the line would block.
#' `accepted_directive_prefix_redundant` names the line that already gives the
#' same crawlers the same rule: one written `Disallow` or an accepted typo of
#' it, before or after it, or, where there is none, an earlier key of this
#' kind. Groups that name the
#' same crawler are combined, and values are compared as for
#' `disallow_tied_by_allow`. Where the crawlers of one group differ, the line
#' is live when it blocks any of them, and the message names those. The
#' message advises deleting the line and, if that leaves its group with no
#' rule, writing an empty `Allow:` there, since without one the group joins
#' the next one (an empty `Disallow:` can open the whole site on Yandex). For
#' a live line it advises the empty `Allow:` wherever the group has no other
#' line that starts with exactly `Allow:` or `Disallow:`, colon included,
#' since the package's Bing matcher reads no rule in a line such as
#' `Disallow /z`; for one meant to block, it advises a plain `Disallow`.
#' In a file with a
#' misspelled field name that Bingbot obeys (below), a canceled or redundant
#' line gets no advice, since what Bing does without it depends on the lines
#' around it: the message says whether Bingbot or AdIdxBot obeys the line and
#' gets the same rule from no other, or follows no identical Allow, and asks
#' to check what the two do before changing it. Such a line gets no advice
#' either where following it would join or part groups for the package's Bing,
#' Yandex or RFC 9309 matcher. A line with one
#' of these three codes gets no `disallow_tied_by_allow`, `duplicate_rule` or
#' `rule_lowercase_escape_twin` row, and no other line is said to repeat it.
#'
#' `accepted_directive_prefix` stays for the other Disallow keys: an empty
#' value, or one not led by `/` or `*`, which blocks nothing; a line before
#' any User-agent line or in a group naming no crawler; a file over 512,000
#' bytes; and a body cut at `max_bytes`, where a later line could change the
#' state, unless the line is redundant already.
#'
#' An accepted typo such as `Dissallow` or `Useragents` is reported as
#' `accepted_directive_typo` only. A prefix-key line can draw a
#' `user_agent_cut` or `directive_in_value` row as well.
#'
#' For `wildcard_rules_not_inherited`, a crawler obeys only the groups that
#' name it (combined when several do) and ignores the `User-agent: *` group,
#' as RFC 9309 section 2.2.1 says. Each `*` Allow or Disallow is compared
#' with the named crawler's rules by type and value, except that a `*` Allow
#' matching every path is not listed, because the named group's own rules are
#' what the crawler follows. Such an Allow is `/` with any `*`s after it, or a
#' run of `*`s with an optional `/` before and an optional final `$` (`/`,
#' `/*`, `*`, `/*$`, `*$`; `/$` is not one). A trailing `*` is ignored (`/x`
#' equals `/x*`, and `*` and `/*` equal `/`), `$` is not, and empty values are
#' left out. The message lists the missing `*` rules, ten at most. A crawler
#' whose rules are all explicit allow-all (an empty `Disallow:` or an
#' every-path `Allow`, as above) is not reported; an empty `Allow:` is ignored,
#' and a crawler whose groups have no other rule is reported. A crawler whose
#' merged groups disallow `/` (a `Disallow` of `/`, `/*`, `*`, `**` or `/**`,
#' not one ending in `$`) and hold no non-empty `Allow` is in a full block:
#' the `*` Disallows it lacks add nothing, so only its lost `*` Allow rules are
#' listed, as rules that may be meant as exceptions. An empty `Allow:` does not
#' cancel a full block.
#'
#' In a file with a misspelled field name that Bingbot obeys (below), Bingbot
#' or AdIdxBot may obey a `*` rule that one of these three rows names; the row
#' then says so and keeps the rest to Google and Yandex.
#'
#' A lost `*` Disallow is a `wildcard_disallows_not_inherited` warning when a
#' path it matches (the pattern with each `*` as nothing or `x`, and unless it
#' ends in `$`, with `x` or `/x` appended) is disallowed under the `*` groups
#' and allowed by the Disallows of the crawler's merged groups alone, as
#' Google's matcher reads both; a `*` Allow that reopens every such path
#' leaves no warning, and a path only the crawler's own Allow reopens (an
#' `Allow: /company` under `Disallow: /`) is left to
#' `allow_reopens_wildcard_disallow`. A group
#' of only Allows warns too. An explicit grant (`Allow: /`, or an empty
#' `Disallow:`, with no other Disallow) lifts every `*` Disallow but is almost
#' always deliberate, so it is reported as info. The crawlers that ignore
#' `User-agent: *` whether or not a group names them get no warning, and
#' their info row says the `*` rules never applied to them.
#'
#' `allow_reopens_wildcard_disallow` reports a `*` Disallow when a path is
#' disallowed by it under the `*` groups, allowed under the crawler's merged
#' groups, and disallowed by those groups' Disallows alone, so an Allow of
#' the crawler's reopens it. The candidate paths are the witness paths of
#' the `*` Disallow, those of the crawler's Allows, and the `*` Disallow read
#' under the literal prefix of each Allow (`/creativegroup/_print.html` for
#' `Allow: /creativegroup/` and `Disallow: /*_print.html`). Google's matcher
#' decides every read, so a reported path is exact; an overlap no candidate
#' shows is skipped. A `*` Disallow the crawler loses outright is
#' `wildcard_disallows_not_inherited`'s, not this code's. When every path is
#' reopened by an every-path Allow (`Disallow: /` with `Allow: /`), the group
#' grants everything on purpose, so the row is info.
#'
#' The three wildcard codes name each crawler by its value as written. When
#' Google's matcher cuts that value (`Peer39_Crawler`, read as `Peer`), the
#' message adds a sentence naming the cut values and their lines, five at
#' most, and pointing to their `user_agent_cut` rows: on Google's matcher a
#' crawler going by the full value does not match the group the row names.
#' A merged row names only its cut values there.
#'
#' The `ai_training_` codes follow
#' draft-kelley-aipref-training-preference-signal-00 (dated 2026-10-30), an
#' Internet-Draft: a `User-agent: __usage_ai-training` group states an
#' AI-training preference, a disallowed path one against training on it and
#' an allowed path one in favor. The draft matches the token exactly, apart
#' from ASCII case, and a `User-agent: *` group never applies to it, so the
#' token is never reported as `wildcard_rules_not_inherited`, nor is a value
#' Google's matcher reads as the token (`__usage_ai-training/1.0`). A near
#' miss is a value whose leading run of letters, `_` and `-`, with the `_`
#' and `-` removed, is `usageaitraining` in any case. Google's parser joins
#' User-agent lines that no Allow or Disallow line separates into one group;
#' the Bing parser joins them across blank and comment lines and ends the
#' group at a `Sitemap`, `Crawl-delay` or unknown field line (a Google
#' `User-agent` typo among them, but for the two that Bingbot or AdIdxBot
#' obeys, below), and the Yandex parser joins only
#' consecutive User-agent lines, ending the group at a blank or comment line
#' or one with a colon that is not `User-agent` to it, such as a typo
#' (`design/engine-disagreements.md` classes 1 and 1b). So a training
#' opt-out after a `*` group that holds no rule can become a Disallow for
#' every crawler, and `ai_training_token_stacked` says so, naming which
#' parsers join the lines and the line where Yandex ends the group. A line
#' of a kind the Yandex tester was not seen on, such as one with no colon,
#' is named as untested on Yandex instead, and one the package's Bing
#' matcher reads as malformed (an empty name, a name outside ASCII, or no
#' colon after a recognized field name; a byte-order mark leading line 1
#' among them; `design/robotstxtbing-v2-spec.md` section 9.2) as untested on
#' Bing. On one capture date (2026-12-12), Bing's tester ended a run of
#' stacked User-agent lines at a colon-less `Disallow /x` and at a
#' colon-less `Crawl-delay 5`, the second for a cause the capture leaves
#' open, though the package's Bing matcher reads through both. A line of
#' exactly `Crawl-delay 5`, byte for byte, is said to end the run there
#' instead; any other colon-less Disallow or
#' Crawl-delay line stays untested, and the message names the similar line
#' the tester saw. (A colon-less `Disallow /x` is a rule to Google, so no
#' stack message reaches it.) A line with no colon led by any other word ends
#' the
#' group on Bing (rule 2a, robotstxtbing 0.2.0). A
#' User-agent line Bing or Yandex does not read as one is said to be so, and so
#' is a parser that joins the lines but, at a later User-agent line, starts
#' another group that takes rules from theirs. Another
#' policy token or crawler a directive line
#' separates from the token is reported too. Blank and comment lines
#' separate nothing, and the draft lets a group mix tokens, so consecutive
#' or comment-headed User-agent lines that name crawlers stay silent. A
#' line after a token group's last rule may head the next group, so
#' `ai_training_group_extra_line` leaves it out unless the group is the
#' file's last. A key such as `DisallowAITraining` is
#' reported by the `accepted_directive_prefix` codes. A body cut at
#' `max_bytes` is checked, and
#' the info then says the lines past the cut were not read. On a document
#' holding a NUL byte they follow Google's reading, as the other group
#' checks do.
#' Which crawler operators read the token, and from when, is recorded with
#' dates in `design/engine-profiles.md` section 7a.
#'
#' For `user_agent_joined_across_directive` and
#' `user_agent_joined_across_blank`, Google's parser starts a new group only
#' after an Allow or Disallow line, so every User-agent line before a group's
#' first rule joins that group, and its rules reach every agent named there.
#' Consecutive User-agent lines are the deliberate way to share rules and stay
#' silent. A break between two User-agent lines of one group is reported on
#' the later line: a warning when a directive (`Sitemap`, `Crawl-delay`,
#' `Host`, `Clean-param`, `Content-Signal` or any unknown field) lies between,
#' since the package's Bing matcher ends the group at any field with a
#' colon and an ASCII name but User-agent, Allow and Disallow, a
#' `User-agent` typo among them, but for the two that Bingbot or AdIdxBot
#' obeys, below (`design/engine-disagreements.md` class 1; a
#' line it reads as malformed, an empty name, a name outside ASCII or no
#' colon after a recognized field name, is named as untested on Bing instead
#' (a colon-less `Crawl-delay 5` with what Bing's tester did with one, and
#' another colon-less Disallow or Crawl-delay with the similar line, as
#' above),
#' a line with no colon led by any other word ends the group there (rule
#' 2a), and a crawler on a line Bing
#' or Yandex does not read as User-agent gets nothing there, while one
#' whose break is followed by no line it reads as User-agent before the
#' rules still gets them); an info when only blank or comment lines do,
#' which Google and Bing join and Yandex's tester splits, counted from the
#' last line the package's Bing matcher reads as anything but User-agent,
#' blank or comment; it names only the agents since the last
#' directive, where Bing ends the group if it reads the line, and whose
#' warning names the agents before it. Both name
#' the line where Yandex ends the group: the first blank, comment or
#' directive line between, as its tester shows for blank, comment,
#' `Crawl-delay`, `Sitemap`, `Host`, `Clean-param` and unknown lines. A
#' line of another kind, such as a directive with no colon, is named as
#' untested on Yandex instead. A
#' policy-token line is
#' left to `ai_training_token_stacked` and is never named as an earlier agent;
#' a line naming no crawler, a line whose only earlier agents share its name
#' and a group with no rule or only empty ones draw nothing, and the info is
#' left out when a directive follows later in the run. For agents not meant
#' to get the rules, the message suggests an empty `Disallow:` ending their
#' group, or deleting a lone `User-agent: *` line that only holds a
#' file-level line (a named crawler's line is not offered: deleting it would
#' leave the crawler to a `User-agent: *` group). The empty `Disallow:` is
#' not offered when an earlier agent is also named on another User-agent
#' line (for `*`, another `User-agent: *` line), in any group, since Yandex
#' reads it as lifting any block that line brings
#' (`empty_disallow_with_full_block`). Moving a Sitemap out of the
#' run is offered only to agents meant to
#' share them, since it makes the User-agent lines adjacent, and only when
#' no other line left in the group, from its first line to its first rule,
#' still ends it on Bing, is untested there or, as `Crawl-delay 5`, ended one
#' on Bing's tester; it
#' names Yandex as reading
#' one group only when no blank, comment or other line left does so there.
#' What Bing and Yandex give is read from the last line naming each earlier
#' agent, so an agent an earlier break cuts off is said to get nothing from
#' that engine, and agents counted but not named get no engine claim unless
#' all of them read alike. Where the engine's own parse of the file shows
#' otherwise, the message makes no such claim and gives no advice. Each message
#' names at most five earlier agents and three directive lines, and counts
#' the rest. An agent whose value Google's matcher cuts (`Foo Bar`, read as
#' `Foo`) is named as written, and the message adds a sentence pointing to
#' its `user_agent_cut` row, as `ai_training_token_stacked` does for the
#' crawler it names. On a document
#' holding a NUL byte the check follows Google's reading, as the other group
#' checks do.
#'
#' For `user_agent_repeated_group` and `empty_disallow_with_full_block`, every
#' engine merges the groups that name one crawler (`design/engine-profiles.md`
#' section 5e), each as it reads their lines: in a file with a misspelled
#' field name that Bingbot obeys, the message says where Bingbot or AdIdxBot
#' does not follow every one of the groups, or is not blocked. Where Bing or
#' Yandex, as it parses the file, does not give the crawler the rules of those
#' groups, or the full block and the empty `Disallow:`, the message leaves that
#' engine out and gives no advice. A repeat is
#' reported once per later group with a rule and
#' crawler, and a line a `user_agent_joined_*`, `user_agent_cut` or
#' `wildcard_rules_not_inherited` report already owns, or a policy-token
#' line, draws nothing but still counts for later groups. The warning fires
#' within one group too, where the engines split the same way. An every-path
#' Allow beside `Disallow: /` is no split (every engine allows) and draws
#' neither. A `user_agent_repeated_group` row never counts a User-agent on
#' line 1 behind a full UTF-8 byte-order mark: Bing's tester does not read
#' that line as User-agent (2026-11-13), so moving its group's rules would
#' change what Bing follows. `byte_order_mark` reports the mark, and the
#' repeat is reported once the mark is removed. A cut line draws no
#' `user_agent_repeated_group` row; an `empty_disallow_with_full_block` row
#' naming a cut value adds the sentence pointing to its `user_agent_cut` row,
#' as the wildcard codes do.
#'
#' For `user_agent_duplicate_in_group`, a User-agent line that repeats a name
#' already in its own group, in any case (`*` included), is reported on the
#' repeated line; the row is info, so `validation_status` is unchanged. RFC
#' 9309 section 2.2.1 matches a product token case-insensitively, so the repeat
#' changes nothing and the line can be deleted. In a file with a misspelled
#' field name that Bingbot obeys, the message gives no such advice: it says
#' which of Bing, its crawlers and Yandex read the repeat as a User-agent line
#' and not the first line with that name, if any does, and asks to check what
#' Bingbot and AdIdxBot do before changing it. Nor does it where the package's
#' Bing, Yandex or RFC 9309 matcher reads the repeat and not the first line, or
#' has the two in separate groups, or would join two groups without the
#' repeat. Blank, comment,
#' Crawl-delay and unknown-field lines between the two names were checked
#' against the Bing and Yandex testers (2026-11-21). Names are compared as
#' written, folded to ASCII lowercase, so `Foo Bot` and `foo` stay apart:
#' Google reads only `Foo` from the first. A line that a `user_agent_joined_*`,
#' `user_agent_cut` or `wildcard_rules_not_inherited` report already owns draws
#' nothing but still counts as an earlier name; a policy-token line is left to
#' `ai_training_*` and never counts as an earlier name, and neither does line 1
#' behind a full UTF-8 byte-order mark, as for `user_agent_repeated_group`:
#' Bing reads the name only from the repeat. A group with no rule line draws
#' nothing. A repeat across a blank or a directive that still joins the group
#' counts as in-group, unless a join row owns that line.
#'
#' For `user_agent_groups_same_rules`, separate groups whose sets of rules
#' are equal as written could share one group, with their User-agent lines
#' stacked and nothing between them: every engine reads each User-agent
#' line on its own, and Google, Bing and Yandex merge the groups naming one
#' crawler, so each crawler keeps its rules. A rule is compared by its key,
#' in any case, and its value as the parser reads it, blanks around them
#' dropped; order and exact repeats are ignored (an exact repeat is
#' `duplicate_rule`'s), an empty value counts, and `/x` and `/x*`, or `%7E`
#' and `~`, stay apart, since Yandex compares the pattern as written. Only
#' groups written in the plain form take part: every line from a group's
#' first User-agent line to the next group, and the next group's first
#' line, must be a blank or comment-only line, a Sitemap after the group's
#' last rule, or a plain User-agent, Allow or Disallow line: optional
#' leading spaces or tabs, the key exactly `User-agent`, `Allow` or
#' `Disallow` in any case, then its colon at once, and for User-agent a
#' value. Any other spelling Google's parser accepts (a typo, a longer key
#' such as `User-agent foo` or `Disallow foo`, a blank before the colon, a
#' missing colon, an empty User-agent value, a control byte other than tab
#' outside a comment) leaves the group out, since
#' the package's Bing or Yandex backend may read it otherwise; so does a
#' `Crawl-delay`, `Clean-param`, `Host` or unknown line (Yandex ends a
#' stacked group at each). The suggestion is also withheld for a `*` group, a
#' policy-token or token-less User-agent line, a line a
#' `user_agent_joined_*` or `user_agent_cut` row reports, a line a NUL
#' cuts, a line past the parser's buffer, and a User-agent line on line 1
#' behind a byte-order mark, full or partial (Bing does not read it as
#' User-agent). Groups that name one set of crawlers only are
#' `user_agent_repeated_group`'s. One row per set of equal groups, on the
#' first group's first line, naming the other groups' first lines and the
#' stacked group (five of each, then a count). A byte outside printable
#' ASCII is shown as an escape, and a name or rule over 64 bytes is
#' shortened, so the stacked group in the message is a guide, not a
#' byte-exact copy. Google and the package's Bing and Yandex backends all
#' end a line at LF, CR LF or a lone CR, so a body with CR line ends is
#' checked like any other. The check is skipped for a body cut at
#' `max_bytes` and a body over 512,000 bytes (the package's `yandex`
#' ruleset reads a fetched file over 512,000 bytes as allow-all, where
#' Yandex documents
#' 500 KB, and Google reads only its first 512,000).
#'
#' The package's Bing matcher obeys eleven misspelled field names, each in
#' this spelling and capitalization only, before a colon. Bingbot and AdIdxBot
#' both read `Disalow` and `Disallow-extra` as `Disallow`, and `User agent` as
#' `User-agent`. Bingbot alone also reads
#' `Dissallow`, `Dissalow`, `Diasllow`, `Disallaw`, `Disallowed`, `Disalowed`
#' and `Disallawx` as `Disallow`, and `Useragent` as `User-agent`. For any
#' other crawler Bing's reading has none of them. They rest on Bing Webmaster
#' Tools tester readings on two dates, not on crawler logs. Where such a line
#' makes the two crawlers read a file otherwise, the rows about Bing read each
#' in the groups it follows and name it.
#'
#' For `disallow_tied_by_allow`, an Allow and a Disallow with the same
#' pattern match the same paths with the same priority, and Allow wins the
#' tie (RFC 9309 section 2.2.2), so the Disallow never applies; with
#' `Allow: /`, a `Disallow: /` blocks nothing. The comparison runs on the
#' Google parser's canonical form of each value (`%aa` equals `%AA`, and a
#' raw non-ASCII byte equals its `%XX` escape), with no `*` or `$` stripping.
#' Groups that name the same crawler are combined, a `User-agent: *` Allow
#' never cancels a named crawler's Disallow, and a Disallow is reported only
#' when every crawler its group names has the identical Allow. Bing and
#' Yandex also let Allow win an identical-pattern tie. The Allow counts only
#' when every one of the four readers named under `duplicate_rule` below that
#' applies the Disallow applies that Allow too, as the same rule, to every
#' crawler that follows the Disallow in that reader's own groups. The check
#' also runs on a body cut at `max_bytes`: lines past the cut cannot revive
#' the Disallow.
#'
#' For `rule_wildcard_length_split`, the longest matching rule decides a path
#' on every reader, but they measure it differently. Google's matcher counts a
#' rule's bytes as written, each `*` and a final `$` among them, and the Bing
#' tester agrees; the Yandex tester counts neither (observed July 2026). The
#' package's RFC 9309 matcher counts literal characters only, by its default
#' reading: RFC 9309 does not say. A pair is a candidate when the winner
#' (Allow on a tie) changes once `*` and a final `$` are left out of both
#' lengths, and both rules match a common path, as Google's matcher reads each
#' alone. The row needs such a path, with no dot segment, that Google's
#' matcher, for every crawler the group names, decides by one line of the
#' pair, and Yandex's crawlers (`YandexBot`, `Yandex`, `YandexAdditionalBot`)
#' by the other, under every rule of the file; a Yandex crawler that selects
#' another group decides by neither and is left out, and with none left the
#' group gets no row. Bing's crawlers (Bingbot, AdIdxBot) that decide by the
#' pair must side with Google; the message names Bing's matcher only then.
#' Both lines must be ones each reader applies: a line some reader skips gets
#' no row here. The RFC 9309 matcher's answer on that path, for the group's
#' crawlers, is named on its side when it decides by one of the two lines.
#' Pairs from two groups for one crawler are not compared. The message gives
#' no fix: which reading is meant is the site's choice.
#'
#' For `duplicate_rule`, two rules are the same when type and canonical
#' value are byte-identical, as for `disallow_tied_by_allow`, so `/x` and
#' `/x*` are not duplicates. Groups that name the same crawler are combined,
#' `*` and named crawlers are kept apart, and a rule is reported only when
#' every crawler its group names already has it from an earlier line. Empty
#' values and patterns that never match are skipped, and a body cut at
#' `max_bytes` is checked too. A group's only Allow or Disallow line is not
#' reported when a User-agent line follows it: that line keeps the next
#' User-agent line from joining its group. The canonical value has its
#' escapes in upper case, so a line that differs only by a lower-case escape
#' from a line in the same group that writes the escape in upper case is the
#' same rule. It is reported as `rule_lowercase_escape_twin` instead (or, for
#' a key such as `DisallowAITraining`, by that key's own row), and it
#' neither gets a `duplicate_rule` row nor counts as the earlier rule of
#' one. In other groups, such a line keeps `rule_lowercase_escape` and may
#' get `duplicate_rule`. An earlier line counts only when each of the
#' package's Google, Bing, Yandex and RFC 9309 matchers that applies the later
#' line applies the earlier one too, as the same rule, to every crawler that
#' follows the later line in that matcher's own groups, and none would join two
#' groups without the later line: otherwise deleting it would change what one
#' of them decides (a repeat through a cut
#' User-agent value, below, speaks of Google alone). Of these matchers, only
#' Google's applies a line with a missing colon, a longer key or an accepted
#' typo, but for the misspelled names Bingbot and AdIdxBot obey, above, which
#' count in the groups that crawler follows. Yandex
#' ignores a value holding a raw non-ASCII byte, a lower-case escape or an
#' escaped unreserved character. Bing ignores some raw non-ASCII characters
#' (`bing_rule_inert_unicode`) and does not read the others as their escapes
#' (`bing_rule_raw_non_ascii`).
#' Only Google cuts a long line (`line_too_long`) and trims a vertical tab or
#' form feed, so rules that differ only there are not the same.
#' Groups merge as
#' Google's matcher merges them, so `Foo web spider` and `Foo blog`, both
#' read as `Foo`, share their rules. A
#' repeat that exists only through such a cut (no earlier line with the rule
#' sits in a group that shares a whole User-agent value, folded to ASCII
#' lower case, with the repeat's group) does not say the rule has no effect:
#' its message says the repeat is Google's only, names the tokens read (five
#' at most, then a count) and the values written for them up to the
#' repeat's group (five at most, one of that group's for each token named,
#' then a count), says a matcher comparing the whole
#' value keeps the groups apart, and points to the `user_agent_cut` rows.
#' It names the package's Bing matcher only when the token is a crawler the
#' Bing backend evaluates (`bingbot`, `adidxbot`), and its Yandex matcher
#' only for `YandexBot`, `Yandex` or `YandexAdditionalBot`, saying it merges
#' only groups with the same whole value: it takes the groups naming the
#' token whole, or for `YandexBot` and `Yandex` those whose value is the
#' longest prefix of `YandexBot/3.0`. When an earlier group with the
#' rule shares a whole value with the repeat's group, as `User-agent: Foo`
#' beside `User-agent: Foo` and `User-agent: 1bot` does, a matcher that
#' compares the whole value merges them too, and the row keeps the plain
#' message. A value the package's Bing matcher reads as bingbot (rule B2:
#' the token followed by `/`, a space or `*`, as in `bingbot/2.0`) shares
#' bingbot's whole value here, so `bingbot` beside `bingbot/2.0` also keeps
#' the plain message.
#'
#' For `rule_query_parameter_position`, the scan reads the canonical value:
#' led by `/` or `*`, not ending in `$`, with its first `?` followed by a
#' parameter name (letters, digits, `_`, `.` and `-`) and `=`. The package's
#' Google, Bing and Yandex matchers read `?` as a literal byte and `*` as
#' any run, so `/items/*?sort=` matches `/items/x?sort=a` and misses
#' `/items/x?a=1&sort=a`. Only the first `?` counts: in `/items?back=?sort=`
#' the parameter is `back`, and a later `?` does not stop the check
#' (`/p?q=?` is reported). Not reported: a `*` before the `=` (`/*?*sort=`),
#' a first `?` with no parameter name and `=` after it (`/p?`), and a
#' `$`-anchored value. Also not reported: a value whose path before the
#' first `?` holds a `.` or `..` segment, written as is or as `%2E` in
#' either case, wherever it sits, since URL normalization removes such a
#' segment from a request. A rule is not reported when every crawler its
#' group names also has a twin, a rule of the same type whose value is the
#' same with that `?` written `*&` (`/search?page=` beside `/search*&page=`), or
#' written `&` when a `*` stands right before that `?` (`/*?page=` beside
#' `/*&page=`). Without that `*`, the `&` rule needs `&` right after the
#' text before it (`/search&page=` misses `/search?a=1&page=1` on all three
#' matchers), so it is no twin and the row stays. Nor is a rule that gets
#' `rule_cut_by_nul`: the NUL cuts it on Google's reading only, and the
#' rule the package's Bing and Yandex matchers read still misses the URL.
#' The message says only what the rule may miss, with its example, and
#' suggests no rewrite.
#' Groups merge here on the whole User-agent value, folded to ASCII lower
#' case, so a twin only Google's cut merge supplies keeps the row, as a
#' matcher that compares the whole value, such as the package's Yandex
#' matcher, misses the URL. A value Bing reads as bingbot (rule B2: the
#' token followed by `/`, a space or `*`, as in `bingbot/1.0`) merges with
#' bingbot's groups, as the package's Bing matcher merges them. `*`
#' and named crawlers are kept apart. A group no crawler reads, as under an
#' empty `User-agent:` line, gets no row, as a rule before any User-agent
#' line gets none. The example path writes each `*` as `x` and adds `a=1&`
#' after the `?`, or `b=2&` or `c=3&` where the parameter is named `a` or
#' the last byte before the `?` other than `*` is `1`, so that an `&` rule
#' with the same head cannot match the example either: the pattern matches
#' the path without the addition and misses the example. The example is
#' built from the canonical value, so an escape shows in upper case, and
#' its parameter name, the text before the `?` and the text after the `=`
#' are each cut to their first 36 characters and "..." past 40, or one or
#' two fewer where the cut would split a `%XX` escape. A
#' lower-case-escape twin gets no row, and a body cut at `max_bytes` is not
#' checked: a twin past the cut could silence the rule.
#'
#' `rule_query_crawl_not_index` reads a non-empty Disallow whose canonical
#' value, already cut at `#`, is led by `/` or `*` and holds `?`, `=` or
#' `&`. It is a heuristic on the pattern text: no list of parameter names
#' is read, so `/collections/*sort_by*` gets no row, and the check claims
#' nothing about which URLs the rule blocks or whether any is indexed. Left
#' out: Allow rules, values not led by `/` or `*`
#' (`rule_missing_leading_slash`), a Disallow an identical Allow ties
#' (`disallow_tied_by_allow`), a lower-case-escape twin, rules before any
#' User-agent line and rules of a group no crawler reads, such as one
#' naming only `User-agent: __usage_ai-training`. A group whose User-agent
#' Google cuts to no token, such as `360Spider`, still counts: Bing and
#' Yandex read the whole value. The note does not depend on group
#' selection, so a rule repeated across groups or in a repeated group adds
#' only its line, and the file gets one row, which also stands beside
#' `rule_query_parameter_position` on the same line. The statements about
#' indexing follow Google's documentation on blocking indexing, faceted
#' navigation and duplicate URLs: a URL robots.txt blocks may still be
#' indexed without its content; a noindex meta tag or `X-Robots-Tag` header
#' is read only on a page the crawler may fetch, so robots.txt is no place
#' for it; `rel=canonical` is a consolidation hint, not an exclusion; and
#' blocking faceted, sort or filter URLs can be deliberate crawl control.
#' Other search engines may differ. A body cut at `max_bytes` is checked on
#' the bytes read: a line past the cut that would tie a Disallow, such as
#' an identical Allow, is not seen.
#'
#' `rule_slash_pair` and `rule_slash_split` read only literal patterns: led
#' by `/`, of printable ASCII other than space, with no `*`, `$`, `?` or
#' `%`, and no `.` or `..` segment anywhere, the end included (`/a/.`),
#' since URL normalization would remove it from the bare URL. The root `/`,
#' a value ending in `//`, and wildcard, `$`-anchored, query, percent-encoded
#' and dot-segment values are left for a later version; they still take part
#' in the decisions. Only the first line of each type and value is read for
#' a crawler, so a `duplicate_rule` repeat is neither a pair's later line
#' nor a separate split. Google's matcher makes the decisions: for the split,
#' the rule `P/` must itself decide `P/`, and only the two URLs `P` and `P/`
#' are compared, so a deeper rule (`Allow: /x/y`) changes nothing. Groups
#' merge as the matchers merge them, every row keeps the original line
#' numbers, and a row is reported only where every crawler the group names
#' agrees. `rule_slash_pair` merges on the whole User-agent value, a value
#' the package's Bing matcher reads as bingbot (rule B2, as in
#' `bingbot/2.0`) merging with `bingbot`, so a pair only Google's cut merge
#' forms gets no row; `rule_slash_split` is
#' reported only where the whole-value merge and Google's merge give the
#' same decisions and deciding lines. A body cut at `max_bytes` gets
#' `rule_slash_pair`, which a later line cannot undo, but not
#' `rule_slash_split`, which a later Allow could change. Both checks read
#' their candidates in line order within a fixed amount of work, linear in
#' the file's rules and candidates; when a check stops before the last one,
#' one `rule_check_stopped` row says how many it found, checked and
#' skipped, names the earliest skipped rule, and names
#' [robots_validate_full()], which runs every such check with no limit. A
#' `User-agent: __usage_ai-training` group gets neither: it states a training
#' preference, not crawl access.
#'
#' `rule_end_anchor_query` reads a non-empty Disallow whose canonical value
#' is led by `/` or `*`, ends in its only `$` and holds no `?`, or holds
#' one `?`, right before the `$` (`/x?$`). A value
#' ending in `*$` is left out, since the `*` matches every ending, and so is
#' one ending in `?$` whose path is `/` or nothing followed only by `*`
#' (`/*?$`, `*?$`, `/**?$`), or is led by `*` and holds only `/` and `*`
#' (`*/*?$`, `*/?$`), since the line that closes its gap would block
#' every URL with a query on the site, or nearly (`/*/?$` and `/?$` are
#' read), and so is
#' one whose path holds a `.` or `..` segment, written as is or as `%2E`,
#' also one the `?` of `?$` ends (`/a/.?$`),
#' since URL normalization would remove it, or a `%` that starts no
#' two-hex-digit escape, which no correctly encoded URL carries, or a space,
#' a tab, another control byte or DEL, which no URL a crawler sends carries.
#' The path the rule blocks is the
#' value without the `$`, each `*` written `x`, and the query URL is that
#' path with `?x=1` added (`x=1` after a path that ends in `?`, so `/x?$`
#' gets `/x?x=1`); where another rule matches those filler bytes,
#' the check tries `y` with `?y=2`, then `z` with `?z=3`, and the row shows
#' the pair it found. Google's matcher makes the decisions over every
#' rule of the crawler's merged groups, so a second rule that blocks the
#' query URL (`Disallow: /x/edit?`, `Disallow: /*?`), or an Allow that wins
#' the path, silences the row. A row is reported only where every crawler
#' the group names agrees, on the whole-value merge and on Google's merge.
#' The paths are built from the canonical value, so a non-ASCII byte shows
#' as its upper-case `%XX` escape, the form Google's matcher compares. The
#' package's Bing matcher compares a non-ASCII byte as written, and makes a
#' rule holding a listed Latin-1, C1 or combining character inert; it
#' upper-cases a lower-case escape as Google does. The package's Yandex
#' matcher writes the URL's bytes over 0x7F as upper-case `%XX` escapes and
#' upper-cases the URL's escapes, so a rule holding a raw non-ASCII byte or a
#' lower-case escape matches no URL there; it also lets an Allow `/x` win
#' over a Disallow `/x$` for `/x`. A rule that gets `rule_cut_by_nul` takes
#' part with its value cut at the NUL, as Google's parser reads it. A body
#' cut at `max_bytes` is not checked: a later Disallow could block the
#' query URL. The check reads its candidates within a fixed amount of work,
#' as the slash checks do, and a `User-agent: __usage_ai-training` group
#' gets no row.
#'
#' The fix is mechanical, so the row names it (ROBO-yhkaugan): keep the
#' rule and add the same pattern with `?` in place of the final `$`
#' (`Disallow: /*.pdf?` for `/*.pdf$`), or, for a value ending in `?$`, the
#' pattern without its `$` (`Disallow: /x?`). The added line blocks every
#' query on the path and leaves the paths the `$` kept open (`/x.pdf.bak`)
#' as they were. Its value is the rule's value as written, with the blanks
#' and comment around it dropped, when that is printable ASCII, and the
#' canonical value otherwise, and its key is always `Disallow`. A line past
#' 40 bytes is not cut, which would drop its `?`: the row gives the pattern
#' in words instead. The sentence ends the check's own text,
#' before the note on the group's crawlers and the NUL sentence. A row
#' listing several rules names each line once, with the rules it serves
#' (`'Disallow: /a?' for lines 2 and 3`); past five rules, or where
#' a listed rule has no line to show, it gives the pattern once. A rule
#' that gets `rule_cut_by_nul` gets no line, since what the file meant past
#' the NUL is unknown, and a row of such rules alone names none. A line is
#' named where Google's matcher, reading the merged rules of a crawler the
#' group names with that line added, disallows the rule's query URL for at
#' least one of those crawlers. Where an Allow at least as long keeps it
#' allowed (`Allow: /x?` with `Disallow: /x$`), the row names that Allow
#' and its line and says the line would not block the query, before the
#' line to add: instead of the line, when that holds for every crawler the
#' group names, or, when the line closes the gap for others, alongside it,
#' naming under each such Allow the crawlers it keeps open (a name that
#' differs from another only in ASCII case once). Where the row gives the
#' pattern, it names as left out the lines of the rules an Allow keeps open
#' for every crawler; a rule an Allow keeps open for some crawlers only
#' stays in the pattern and gets its sentence even when it is not listed,
#' five such sentences at most, then a count. A list of rules that all end
#' in `?$` says that each blocks only the URL with an empty query. The
#' package's tests add each line to the group and check on
#' Google's matcher that every query URL the row shows becomes disallowed
#' and that only URLs the added pattern matches change.
#'
#' `rule_query_parameter_valueless` reads a non-empty Disallow whose
#' canonical value is led by `/` or `*` and ends in a parameter name
#' (letters, digits, `_`, `.` and `-`), its `=` and only a run of `*`. The
#' name follows the value's first `?`, as for
#' `rule_query_parameter_position` (`/*?s=`, `/search?q=*`), or an `&` right
#' after a `*` that is its first `?name=` or `&name=` (`/*&s=`, `/*?*&s=`).
#' A value after the `=` (`/*?s=shoes`) blocks one value, not the
#' parameter, and is not read; nor is a value ending in `$`, one whose path
#' holds a `.` or `..` segment, or one holding a `%` that starts no escape
#' or a byte no URL carries, as for `rule_end_anchor_query`. The URL with a
#' value is the pattern as a path, each `*` written `x`, the final run of
#' `*` dropped and `1` after the `=` (`/x?s=1`); a `*&` is written
#' `x?a=1&` (`/x?a=1&s=1`), or `x&` where a `?` comes before it
#' (`/x?x&s=1`), and the added parameter is `c=1` where the rule's own is
#' `a`. The URL without one is that URL up to the name (`/x?s`,
#' `/x?a=1&s`). The check tries `y`, `2` and `b=2` (`c=2` where the rule's
#' own name is `b`) where another rule matches the first pair's bytes.
#' Google's matcher makes the decisions over every rule of the crawler's
#' merged groups: the rule must decide the URL with a value, so an Allow
#' that wins it silences the row, and the URL without one must come out
#' allowed, so a rule that blocks it (`Disallow: /*?s`, `Disallow: /*?s$`)
#' silences it too. The row also appears where the file's own Allow opens
#' the URL without a value (`Allow: /*?s$`), since the file may mean it, and
#' where a broad Allow (`Allow: /`) decides it. A row is reported only where
#' every crawler the group names agrees, on the whole-value merge and on
#' Google's merge. The row states what the pattern matches; it suggests no
#' rewrite, since `?s` alone also matches every parameter whose name starts
#' with `s`. An Allow is never a candidate. A lower-case-escape twin gets no
#' row, and one written before its upper-case line silences that line's row
#' too. A rule that gets `rule_cut_by_nul` takes part with its value cut at
#' the NUL, as Google's parser reads it. A body cut at `max_bytes` is not
#' checked: a later Disallow could block the URL without a value. The check
#' reads its candidates within a fixed amount of work, as the slash checks
#' do, and a `User-agent: __usage_ai-training` group gets no row.
#'
#' `allow_reopens_through_query` reads an Allow whose pattern is led by `*`
#' or `/*` and whose rest after that run of `*` is a path: a `/` and at
#' least one more byte before any final `*` or `$` (`*/x/`, `/*/x/`,
#' `/**/x$`, `*/x/$`), so not `/*/` or `/*/*` alone, `/*.css` or
#' `*?next=`. It pairs the Allow with each non-empty
#' Disallow the same crawlers have that is led by `/` or `*` and holds no
#' `?` and no final `$`. The path the Disallow blocks is its value with each
#' `*` written `x`, and the query URL is that path, `?q=` and the path the
#' Allow names, its inner `*` written `x`. A value with a dot segment, a `%`
#' that starts no escape or a byte no URL carries is left out, as for
#' `rule_end_anchor_query`. Google's merge decides: Google's matcher, over
#' every rule of the crawler's groups as Google merges them (a cut
#' User-agent value read by its token), must find the Allow deciding the
#' query URL while the path stays disallowed, every crawler the group names
#' agreeing on the line that blocks the path; read again with every Allow
#' of this shape left out, that line must block the query URL too, so an
#' Allow of another shape that opens it (`Allow: /c?`) silences the row.
#' The row names that line, which may be another Disallow (`/c$`). The
#' Disallows of the whole-value merge pair with the Allow too. A pair that
#' also holds on the whole-value merge, through that line or another, gets
#' the plain row; one that holds on Google's merge alone
#' (`User-agent: zzqbot*` with an Allow, a `User-agent: zzqbot` group with
#' the Disallow) gets a row of its own, which says that Google and Bing
#' merge these groups and readers that compare the whole value, such as
#' Yandex, do not; one that holds on the whole-value merge alone gets no
#' row. The code is a warning because the maintainer decided so
#' (ROBO-vuippbam), not by the measured frequency of its shape. The pairs
#' of each Allow are read in line order up to the first that holds on both
#' merges, or else the first that holds on Google's, within a fixed amount
#' of work; an Allow shorter than a Disallow cannot win over it. The
#' package's Yandex matcher gives a tie of pattern lengths to the Disallow,
#' where Google gives it to the Allow. An Allow such as
#' `*/x?p=` can also get `rule_query_parameter_position`; both rows stand. A
#' body cut at `max_bytes` is not checked, and a
#' `User-agent: __usage_ai-training` group gets no row.
#'
#' `rule_render_resource_blocked` reads a non-empty Disallow whose
#' canonical value is led by `/` or `*` and ends in `.js`, `.mjs`, `.cjs`,
#' `.css`, `.json` or `.wasm`, in any case, then only a run of `*`, a final
#' `$`, or a query with no `/`, and only where the rule covers the whole
#' type: its file name, the text after its last `/` (or the whole value
#' when it has none) up to the type's dot, is only a run of `*` (`/*.js`,
#' `/*.js$`, `*.json$`, `/assets/*.css`, `/*.css?*`, `*/*.mjs`). An exact
#' file (`/push-worker.js`, `/a/b/c.json`) or a named stem
#' (`/js/main-*.js`, `/*.min.js`) is left out. The file type must sit in
#' the path, so no `?`, `=` or `&` comes before it: `/*?*.js`,
#' `/q?f=*.css` and `/*a&b/*.js` name query text and are left out.
#' The file it blocks is the value without a final `$` and
#' the run of `*` before it, each other `*` written `x` (`/*.css*` blocks
#' `/x.css`); where another rule matches that filler, the check tries `y`,
#' then `z`. A value with a dot segment, a `%` that starts no escape or a
#' byte no URL carries is left out, as for `rule_end_anchor_query`.
#' Google's matcher makes the decisions over every rule of the crawler's
#' merged groups: the rule must decide the file, so an Allow that wins it
#' (`Allow: /*.js` beside `Disallow: /*.js`) silences the
#' row, and, read again with every such rule left out, the file must come
#' out allowed, so a broader rule that blocks it anyway (`Disallow: /`,
#' `Disallow: /assets/`) silences it too. Beside the rule that decides the
#' file, the row names every other such Disallow the same crawlers have that
#' blocks it by itself, read with the others left out, so
#' `Disallow: /*.js` beside `Disallow: /*.js$` names both lines and leaving
#' out every line a row names lets the file through. The named lines are
#' read on both merges, so a named line can be one that blocks the file
#' only when the crawler's whole User-agent value is read (`Foo/1.0`), not
#' Google's shortened one (`Foo`). A row is reported only
#' where
#' every crawler the group names agrees, on the whole-value merge and on
#' Google's merge. The row is Google's reading: the package's Yandex
#' matcher counts a pattern's length without its `*`, so where an Allow and
#' a Disallow come close in length and one holds a `*` (`Disallow: /*.js`
#' beside `Allow: /x.j`), Yandex can decide the file the other way. The
#' check does not read folder rules (`Disallow: /js/`), endpoints with no
#' file type (`/api/data`), exact or named files, fonts, images or source
#' maps. A rule such as `/*.js$` can also get `rule_end_anchor_query`, and
#' `/*.json?v=*` `rule_query_parameter_position`; both rows stand. A body
#' cut at `max_bytes` is not checked, and a
#' `User-agent: __usage_ai-training` group gets no row.
#'
#' `rule_prefix_sibling` reads a literal rule `P`, as the slash checks do,
#' that does not end in `/`, and another rule of the same type, `M`, also a
#' literal, whose value goes on from `P` with a byte other than `/`
#' (`/feed` and `/feeds`, `/login` and `/login.php`). Every crawler `M`'s
#' group names must have both. Pairs form on the whole User-agent value
#' merge only: two groups with the same value count as one, two naming
#' different crawlers give none, and a pair that only Google's cut merge
#' joins (`Foo/1.0` beside `Foo`) gets no row; its `user_agent_cut` row
#' covers it, or its `directive_in_value` row for a line whose value holds
#' a second directive key. `P` is the longest such rule; a sibling
#' that goes on with `/` (`/feed/rss`), one holding `*`, `$`, `?` or `%`,
#' and a pair of opposite type (`Disallow: /search` beside
#' `Allow: /searchx`) are not read. Google's matcher reads `M`'s path with
#' `M` left out, over every rule of the crawler's merged groups, on the
#' whole-value merge and on Google's merge: `P`, or a rule of the same type
#' and value in another of the merged groups, must decide it, so an Allow
#' that would take over (`Allow: /feeds` beside the pair) silences the row.
#' A later repeat of `M` is not named. The check reads its candidates in
#' line order within a fixed amount of work, as the slash checks do. A body
#' cut at `max_bytes` is not checked, and a
#' `User-agent: __usage_ai-training` group gets no row.
#'
#' On a document holding a NUL byte, `wildcard_rules_not_inherited`,
#' `wildcard_disallows_not_inherited`, `allow_reopens_wildcard_disallow`,
#' `disallow_tied_by_allow`, `duplicate_rule`,
#' `user_agent_joined_across_directive`, `user_agent_joined_across_blank`,
#' `user_agent_repeated_group`, `user_agent_duplicate_in_group`,
#' `empty_disallow_with_full_block`,
#' `rule_query_parameter_position`, `rule_query_crawl_not_index`,
#' `rule_slash_pair`, `rule_slash_split`,
#' `rule_end_anchor_query`, `rule_query_parameter_valueless`,
#' `allow_reopens_through_query`, `rule_render_resource_blocked`,
#' `rule_prefix_sibling`,
#' `user_agent_groups_same_rules` and the AI-training codes follow Google's
#' reading: the parser and Google's matcher end a line at its
#' first NUL, so each such message says it is Google's reading, unless every
#' NUL sits in a comment. `user_agent_cut` runs too; its message already names
#' Google's matcher.
#'
#' The validator adds three info codes for text that may have
#' been damaged on its way into the file. They are advisories, not validity
#' findings: they change no status, no parse and no match, and each message
#' says the character may be meant. Some damage is already visible without
#' them: mixed UTF-8 and Latin-1 bytes are usually malformed UTF-8, which
#' `invalid_utf8` reports. Text that is valid UTF-8 can neither prove nor
#' disprove corruption, so the check reads only a closed set of indicators
#' in the raw value of an active Allow or Disallow line, as the parser reads
#' it (cut at the first `#`, at a NUL and at the line buffer):
#' `rule_replacement_character` for U+FFFD; `rule_invisible_character` for
#' U+00AD, U+200B to U+200F, U+202A to U+202E, U+2060 to U+2064, U+2066 to
#' U+2069, U+FEFF and the C1 controls U+0080 to U+009F; and
#' `rule_possible_mojibake` for two or more sequences of a Latin-1
#' character U+00C2 to U+00F4 followed by the U+0080 to U+00BF characters
#' that, read back as bytes, make one well-formed UTF-8 character (U+00C3
#' U+00A9 for an e-acute). The mojibake check is a heuristic and can flag
#' intended text: `2` U+00D7 U+00BD (a multiplication sign and a vulgar
#' half) twice in one value, or capitals such as U+00C9 each followed by a
#' no-break space U+00A0, read the same way. A single such sequence is not
#' reported as mojibake; one whose second character is U+0080 to U+009F is
#' still a C1 control and gets `rule_invisible_character`. No other
#' non-ASCII character is matched, so most paths with accented letters, a
#' path in Japanese, or a Latin-1 string converted to UTF-8 on input stay
#' silent, as do a typed escape such as `%E2%80%8B`, a comment, a
#' User-agent value (a cut one names its look-alike, space and zero-width
#' characters on its `user_agent_cut` row instead, or on its
#' `directive_in_value` row for a line whose value holds a second directive
#' key), a Sitemap value, and a
#' rule value that is not valid UTF-8
#' (bytes after the cut, in a comment or past a NUL, do not count; a
#' character the line buffer splits is dropped). Each message quotes code
#' points as `U+XXXX` with byte offsets counted from 1 at the value's first
#' byte after the blanks that follow the colon, listing at most ten, and a
#' line gets at most one row per code. A U+200B or U+FEFF that leads the
#' value is left to `rule_missing_leading_slash`, which names it. A document
#' gets at most 100 such rows, even with `per_line = TRUE`; the last one, or
#' the summary row that stands for it, counts the rest. Only the
#' Latin-1 mojibake pattern is read: a Windows-1252 decoding, NFC or NFD
#' normalization and the intended original text are out of scope, and
#' nothing is repaired.
#'
#' @param robots_txt A single non-missing character string or a raw vector.
#' @param source_id A single non-empty character string identifying the supplied
#'   document. Defaults to `"supplied"`.
#' @param per_line `FALSE` (default) gives one summary row for a code with
#'   more than ten rows of one severity in a document, and leaves out the
#'   lines of an HTML page that set no rule for any reader; `TRUE` gives every
#'   row. See "Many rows of one code" and "HTML bodies" in
#'   [robots_validate_text()].
#' @param extra_crawlers `NULL` (default), or a character vector of crawler
#'   names to add to the package's list for the `user_agent_near_miss` check:
#'   a misspelling of one is reported, and the name itself is not. The
#'   package's list holds about 200 names, read from the operators' own pages
#'   and public directories. Use this for crawlers it lacks, such as your
#'   own: `extra_crawlers = "ExampleShopBot"`. A name holds ASCII letters,
#'   digits, `-`, `_` and `.`, with at least one letter; any other is an
#'   error. A name already listed, in any ASCII case, changes nothing.
#'   Alternatively supply a data frame with one `token` per row. Duplicate
#'   names within the table or against the shipped list are errors, ignoring
#'   ASCII case. Optional columns are `operator`, `source` (a reference),
#'   `read` (`YYYY-MM-DD`), `note`, `status` (`current` by default, or
#'   `retired`), `role` (`target` by default, or `silent` to suppress spelling
#'   suggestions) and `purpose` (`unknown` by default, or distinct values
#'   separated by `|` from `search`, `training`, `user-triggered`, `control`,
#'   `seo`, `news`, `archiving`, `monitoring` and `advertising`).
#'   Silent tokens may contain single spaces.
#'   Missing values take the defaults. Inspection reports these annotations
#'   offline. Near-miss messages include the suggested name's known purposes.
#'
#' @return An S3 object of class `robots_validations`, containing `map`,
#'   `documents`, and `diagnostics` data frames.
#'
#' @examples
#' report <- robots_validate_text(
#'   "user-agent: *\ndisallow: /private\n"
#' )
#' report$documents
#' report$diagnostics
#'
#' malformed <- robots_validate_text(charToRaw(
#'   "disallow: /before-agent\nunknown-field: value"
#' ))
#' malformed$diagnostics
#'
#' # Twenty lines with one finding: one summary row, or a row for each.
#' bulk <- paste0("note ", 1:20, ": text", collapse = "\n")
#' nrow(robots_validate_text(bulk)$diagnostics)
#' nrow(robots_validate_text(bulk, per_line = TRUE)$diagnostics)
#'
#' # A misspelling of a crawler the package does not list.
#' typo <- robots_validate_text(
#'   "User-agent: ExampleShpBot\nDisallow: /\n",
#'   extra_crawlers = "ExampleShopBot"
#' )
#' typo$diagnostics[c("line", "severity", "code")]
#'
#' @seealso [robots_validate_url()] to fetch and validate, [robots_fetch()] for
#'   acquisition evidence, and [allowed_by_robots_text()] for URL decisions.
#' @export
robots_validate_text <- function(robots_txt, source_id = "supplied",
                                 per_line = FALSE, extra_crawlers = NULL) {
  validate_supplied_text(robots_txt, source_id, per_line = per_line,
                         extra_crawlers = extra_crawlers)
}

#' Validate a robots.txt document with no work limit
#'
#' Validates `robots_txt` as [robots_validate_text()] does, but runs the
#' eight checks that [robots_validate_text()] reads within a fixed amount
#' of work (`rule_wildcard_length_split`, `rule_slash_pair`,
#' `rule_slash_split`, `rule_end_anchor_query`,
#' `rule_query_parameter_valueless`, `allow_reopens_through_query`,
#' `rule_render_resource_blocked` and `rule_prefix_sibling`) with no limit.
#' Where [robots_validate_text()] gives a `rule_check_stopped` row, this
#' function gives no such row and reads every candidate, so it gives the
#' rows the limit skipped. A `user_agent_near_miss` row that says only part of
#' a long file was tried is also settled here, by trying every path. Below the
#' limits both give the same result. Above them, the other checks' rows and the
#' map are the same, and the document row's `diagnostic_count` counts the rows
#' each function gives.
#'
#' The checks are linear in the file only because of the limit. With no
#' limit, a check can take much longer than linear time on files with many
#' wildcard rules or crawler groups, for example one group that names many
#' crawlers which each also have a group of their own. Use it on a file
#' whose `rule_check_stopped` row you want answered, and expect a long run.
#'
#' For a fetched file, pass its stored body:
#' `robots_validate_full(fetch$robots$body[[1]])` for a [robots_fetch()] result
#' `fetch`, or `robots_validate_full(robots_body(decisions, raw = TRUE))` for an
#' [allowed_by_robots_url()] result `decisions`. A body cut at `max_bytes` is
#' then read as complete text: its partial last line is read as a line, and the
#' checks [robots_validate_url()] skips on a cut body are run. To read the whole
#' file, fetch it again with a larger `max_bytes`.
#'
#' @inheritParams robots_validate_text
#'
#' @return An S3 object of class `robots_validations`, as from
#'   [robots_validate_text()].
#'
#' @examples
#' # One group naming 150 crawlers that each have a group of their own:
#' # too much work for robots_validate_text() to read every `$` rule.
#' k <- seq_len(150)
#' body <- paste0(
#'   paste0("User-agent: bot", k, "\n", collapse = ""),
#'   paste0("Disallow: /d", k, "$\n", collapse = ""), "\n",
#'   paste0("User-agent: bot", k, "\nDisallow: /z", k, "\n", collapse = "\n")
#' )
#' codes <- c("rule_end_anchor_query", "rule_check_stopped")
#' fast <- robots_validate_text(body)$diagnostics
#' fast[fast$code %in% codes, "code"]
#' full <- robots_validate_full(body)$diagnostics
#' full[full$code %in% codes, "code"]
#'
#' @seealso [robots_validate_text()], which keeps the limit, and
#'   [robots_body()] for a fetched body.
#' @export
robots_validate_full <- function(robots_txt, source_id = "supplied",
                                 per_line = FALSE, extra_crawlers = NULL) {
  validate_supplied_text(robots_txt, source_id, budget = Inf,
                         per_line = per_line,
                         extra_crawlers = extra_crawlers)
}

# The report of robots_validate_text() and robots_validate_full(), which
# differ only in the budget of the checks that stop at one (ROBO-zaefexrc).
validate_supplied_text <- function(robots_txt, source_id, budget = NULL,
                                   per_line = FALSE,
                                   extra_crawlers = NULL) {
  validate_source_id(source_id)
  validate_per_line(per_line)
  extra_crawlers <- validate_extra_crawlers(extra_crawlers)
  bytes <- validation_body_bytes(robots_txt)
  validated <- validate_document_bytes(
    bytes = bytes,
    source_id = source_id,
    source_type = "supplied",
    fetch_outcome = "supplied",
    raw_input = is.raw(robots_txt),
    budget = budget,
    per_line = per_line,
    extra_crawlers = extra_crawlers
  )
  map <- validation_map_row(
    input_id = 1L,
    url = NA_character_,
    source_id = source_id,
    robots_url = NA_character_,
    http_status = NA_integer_,
    fetch_outcome = "supplied",
    error_stage = NA_character_,
    error_class = NA_character_,
    error_message = NA_character_,
    validation_status = validated$document$validation_status
  )
  new_robots_validations(map, validated$document, validated$diagnostics)
}

#' Fetch and validate robots.txt documents for URLs
#'
#' Uses [robots_fetch()] unchanged, then validates each distinct stored raw body
#' exactly once. Shared origins therefore remain shared and no second HTTP path
#' or refetch is introduced; the one exception is the opt-in
#' `destination_robots = TRUE`, which reads a cross-site redirect
#' destination's own robots.txt as [robots_fetch()] describes and validates
#' each destination row apart, so a destination that reuses an origin's
#' result has that body validated once more, under its own `source_id`.
#' Acquisition failures are retained as evidence and
#' produce `"not_validated"` document rows. A 2xx body over `max_bytes` is cut
#' at the limit: its first `max_bytes` bytes are read up to their last
#' complete line (the partial line after the last line break is not read), as
#' RFC 9309 section 2.5 allows a crawler to parse. The document row reports
#' the cut with `body_truncated` and `limit_exceeded` both `TRUE` and
#' `final_newline = NA` (the file's end was never read), `byte_size` is the
#' stored size, and a warning diagnostic with code `body_truncated` says how
#' many bytes were read and names the checks that were not run, since lines
#' past the cut could change their result. A body over `max_bytes` with a 3xx
#' status, an unknown status, or a 2xx whose libcurl and status-line statuses
#' disagree is refused whole and reported as `acquisition_limit_exceeded`, and a
#' 4xx or 5xx keeps its status outcome whatever its body size.
#'
#' A status that leaves no body gets a code for its class (404 and 410
#' `acquisition_missing`, another 4xx `acquisition_http_4xx`, 429
#' `acquisition_http_429`, 5xx `acquisition_http_5xx`, 1xx
#' `acquisition_http_protocol`). Its message names the status, what Google,
#' Yandex and Bing may do with it, and any `Retry-After` delay; the policy
#' behind it is in [robots_engine_contract_v1()]. The document stays
#' `"not_validated"`, so an `acquisition_http_4xx` row (a 4xx other than 404,
#' 410 and 429) has `warning_count` 1 and `error_count` 0. A 2xx other than 200
#' (203 or 204, say) keeps its body, which is validated as a 200's is, and also
#' gets `acquisition_http_other_2xx`, an info whose message names how Google,
#' Yandex and Bing read that status. A 206 is a partial response with no body,
#' so it keeps `acquisition_partial_response`.
#'
#' A redirect, transport or safety outcome gets a code of its own too, read
#' from the source row's `terminal_redirect_reason` and `safety_block_reason`
#' (see [robots_fetch()]): `acquisition_redirect_over_budget`,
#' `acquisition_redirect_no_location`, `acquisition_redirect_loop`,
#' `acquisition_redirect_empty_authority`,
#' `acquisition_redirect_downgrade`, `acquisition_redirect_non_http`,
#' `acquisition_transport_failed` (a timeout, TLS, network or malformed-response
#' failure) and
#' `acquisition_safety_refused`. The message names the outcome and what
#' Google, Yandex and Bing may do, or says that an engine's behavior is not
#' documented. A refusal is robotstxtr's own safety choice, so its message
#' gives no engine verdict for it. The exception is a refusal of an internal
#' address (loopback, private, link-local and the like) under
#' `safety_level = "crawler"`: a public crawler could not reach that address
#' either, so the message reads it as an unreachable file and names each
#' engine's reading of an unreachable file.
#'
#' A fetch that succeeded after redirecting away from the robots.txt URL is
#' reported beside the body's own diagnostics, from the source row's
#' `robots_url`, `effective_url` and `content_flag`: `redirect_other_path`
#' (same host, another path; info, or a warning when the page reached is
#' HTML), `redirect_same_site` (another host of the same registrable domain;
#' info, or a warning when the page reached is HTML) and
#' `redirect_cross_site` (another registrable domain; warning). A
#' change of scheme or port alone, such as `http` to `https`, is not
#' reported by these, but an `https` to `http` redirect that was followed
#' (only `safety_level = "crawler"` follows one), anywhere in the chain, is
#' reported as `redirect_downgrade_followed` (info), naming each such hop,
#' from the source row's `redirect_hops`. The registrable domain comes from
#' the Public Suffix List through `rurl::get_domain()`, so
#' `a.example.co.uk` and `b.example.co.uk` are one site; an IP literal, or a
#' host with no registrable domain, is compared whole. RFC 9309 section
#' 2.3.1.2 and Yandex document applying the file reached to the requested
#' host, Google is inferred to, and Bing
#' does not document it; when the page reached is HTML, the message says
#' the robots.txt is effectively missing. The fetch itself is unchanged,
#' unless `destination_robots = TRUE` asks for the destination's own
#' robots.txt as well.
#'
#' A `redirect_limit` above five can reach a file no engine is documented to
#' read. Such a document gets `redirect_past_engine_limit` (warning), and an
#' engine's reading of an outcome met past its own limit says that it stopped
#' before it.
#'
#' With `destination_robots = TRUE`, each destination robots.txt read (see
#' "Destination robots.txt" in [robots_fetch()]) is validated as an origin
#' body is, the same redirect and `Content-Type` rows included, and reported
#' in its own components: `destination_documents` and
#' `destination_diagnostics`, keyed by the destination's `source_id`
#' (`destination_1` and so on), and `destination_map`, linking each origin
#' followed up to its destination. `map`, `documents` and `diagnostics` stay
#' the origin's: a destination's findings never change its origin's
#' `validation_status`.
#'
#' After those rows, a fetched body's `Content-Type` (the source row's
#' `content_type`) is checked: `content_type_malformed`,
#' `content_type_not_text_plain`, `content_type_charset_unsupported` and
#' `content_type_charset_conflict` (`charset=us-ascii` or an alias of it over
#' bytes of 0x80 or above, except a UTF-16 or UTF-32 body), all warnings that
#' change no parse or decision. Every response whose body is validated is
#' checked, an empty 2xx body (a 203 or 204, say) included; a response with
#' no `Content-Type` gets no row, and an outcome left with no body (a 4xx,
#' 5xx, or failed or refused fetch) is not checked.
#'
#' A fetched body that is still compressed draws `compressed_body` (see
#' [robots_validate_text()]) in place of its line rows, and no
#' `content_type_charset_conflict`; its `body_truncated` and `Content-Type`
#' rows then say the body was not read as rules. libcurl decodes a gzip or
#' deflate body it asked for, so this happens when the server compressed a
#' body the fetch did not ask to be compressed, as with a libcurl built
#' without zlib, or served gzip bytes with no `Content-Encoding` at all, as
#' a `.gz` file served as the robots.txt. The response's `Content-Encoding`
#' is on the source row of [robots_fetch()] as `content_encoding`; the
#' validator does not read it. Only the validator reports such a body: the
#' matchers, [allowed_by_robots_url()] among them, still read its bytes as
#' rules. Raw deflate and brotli bodies are not detected.
#'
#' This function validates the acquired robots.txt document. It does not answer
#' whether any target URL is allowed; use [allowed_by_robots_url()] for that
#' separate question. It also does not infer webmaster intent or check whether
#' declared remote sitemaps exist.
#'
#' Each validated body is also read for the info codes
#' [robots_validate_text()] describes; their rows come before the redirect and
#' `Content-Type` rows. One of them needs the robots.txt URL, so only this
#' function reports it: `sitemap_cross_site`, a Sitemap URL on another
#' registrable domain than the robots.txt URL as requested, before any
#' redirect (a destination body is compared with its own robots.txt URL).
#'
#' @inheritParams robots_fetch
#' @inheritParams robots_validate_text
#'
#' @return An S3 object of class `robots_validations`, containing `map` (one row
#'   per input URL), `documents` (one row per distinct fetch source), and
#'   `diagnostics` data frames. With `destination_robots = TRUE` it also has
#'   `destination_documents`, `destination_diagnostics` (the columns of
#'   `documents` and `diagnostics`) and `destination_map`. The attributes
#'   `redirect_limit` and `connect_timeout` record the limits used.
#'
#' @examples
#' # A refused origin is never fetched, so its document is not validated.
#' # This runs offline.
#' refused <- robots_validate_url("http://169.254.169.254/latest")
#' refused$documents[c("source_id", "validation_status")]
#'
#' \dontrun{
#' # A live fetch of https://example.com/robots.txt, then validation.
#' fetched_validation <- robots_validate_url("https://example.com/private")
#' fetched_validation$documents
#' }
#'
#' @seealso [robots_validate_text()] for supplied bytes and [robots_fetch()] for
#'   acquisition without document validation.
#' @export
robots_validate_url <- function(url, timeout = 10, max_bytes = 524288L,
                                fetch_user_agent = NULL, ssrf_guard = TRUE,
                                safety_level = "strict",
                                fetch_allow_ranges = character(),
                                destination_robots = FALSE,
                                per_line = FALSE, extra_crawlers = NULL,
                                redirect_limit = 5L,
                                connect_timeout = NULL) {
  # destination_robots first, as robots_fetch() checks it (ROBO-ybhwztid).
  validate_destination_robots(destination_robots)
  validate_per_line(per_line)
  extra_crawlers <- validate_extra_crawlers(extra_crawlers)
  safety_level <- validate_safety_level(safety_level)
  fetched <- robots_fetch(
    url = url,
    timeout = timeout,
    max_bytes = max_bytes,
    fetch_user_agent = fetch_user_agent,
    ssrf_guard = ssrf_guard,
    safety_level = safety_level,
    fetch_allow_ranges = fetch_allow_ranges,
    destination_robots = destination_robots,
    redirect_limit = redirect_limit,
    connect_timeout = connect_timeout
  )
  validations <- validate_fetched_documents(
    fetched, safety_level = safety_level, per_line = per_line,
    extra_crawlers = extra_crawlers
  )
  # Valid by now: robots_fetch() has checked all three.
  limits <- acquire_limits(timeout, redirect_limit, connect_timeout)
  attr(validations, "redirect_limit") <- limits$redirect_limit
  attr(validations, "connect_timeout") <- limits$connect_timeout
  validations
}

# `per_line` must be one non-missing logical value.
validate_per_line <- function(per_line) {
  if (!is.logical(per_line) || length(per_line) != 1L || is.na(per_line)) {
    robots_abort(
      "`per_line` must be a single, non-missing logical (`TRUE`/`FALSE`).",
      "robotstxtr_invalid_per_line"
    )
  }
  invisible(per_line)
}

#' Print a robots.txt validation result
#'
#' Prints a header (document and diagnostic counts) and one row per document:
#' its row number, status and counts. Source IDs, URLs and robots.txt text are
#' never shown.
#'
#' @param x A `robots_validations` object.
#' @param ... Additional arguments, currently ignored.
#'
#' @return `x`, invisibly.
#' @examples
#' # A robots_validations object comes from robots_validate_url() or
#' # robots_validate_text(); validating supplied text needs no network.
#' validations <- robots_validate_text("user-agent: *\nDisallow: /private\n")
#' print(validations)
#' # The findings are in the diagnostics.
#' validations$diagnostics
#' @seealso [robots_display] for what a display leaves out and how to see it.
#' @export
print.robots_validations <- function(x, ...) {
  documents <- x$documents
  display_header(x)
  if (nrow(documents) > 0L) {
    print(
      cbind(
        document = seq_len(nrow(documents)),
        documents[c(
          "validation_status", "byte_size", "line_count",
          "recognized_directives", "warning_count", "error_count"
        )]
      ),
      row.names = FALSE
    )
  }
  if (nrow(documents) > 0L || nrow(x$diagnostics) > 0L) {
    display_hint(x, "documents", "diagnostics", "map")
  }
  invisible(x)
}

validation_body_bytes <- function(robots_txt) {
  if (is.raw(robots_txt)) {
    return(robots_txt)
  }
  if (!is.character(robots_txt) || length(robots_txt) != 1L ||
        is.na(robots_txt)) {
    robots_abort(
      "`robots_txt` must be a single non-missing string or a raw vector.",
      "robotstxtr_invalid_validation_document"
    )
  }
  text_body_bytes_v1(robots_txt)
}

new_robots_validations <- function(map, documents, diagnostics,
                                   destinations = NULL) {
  structure(
    c(
      list(map = map, documents = documents, diagnostics = diagnostics),
      destinations
    ),
    class = "robots_validations",
    package_version = as.character(getNamespaceVersion("robotstxtr")),
    validation_profile = robots_validation_profile
  )
}

validation_map_row <- function(input_id, url, source_id, robots_url,
                               http_status, fetch_outcome, error_stage,
                               error_class, error_message, validation_status) {
  data.frame(
    input_id = as.integer(input_id),
    url = as.character(url),
    source_id = as.character(source_id),
    robots_url = as.character(robots_url),
    http_status = as.integer(http_status),
    fetch_outcome = as.character(fetch_outcome),
    error_stage = as.character(error_stage),
    error_class = as.character(error_class),
    error_message = as.character(error_message),
    validation_status = as.character(validation_status),
    stringsAsFactors = FALSE
  )
}

empty_validation_diagnostics <- function() {
  data.frame(
    source_id = character(),
    input_id = integer(),
    line = integer(),
    severity = character(),
    code = character(),
    directive = character(),
    raw_text = character(),
    message = character(),
    stringsAsFactors = FALSE
  )
}

validation_diagnostic <- function(source_id, line, severity, code, directive,
                                  raw_text, message, input_id = NA_integer_) {
  data.frame(
    source_id = as.character(source_id),
    input_id = as.integer(input_id),
    line = as.integer(line),
    severity = as.character(severity),
    code = as.character(code),
    directive = as.character(directive),
    raw_text = as.character(raw_text),
    message = as.character(message),
    stringsAsFactors = FALSE
  )
}

validation_status <- function(diagnostics, validated = TRUE) {
  if (!validated) {
    return("not_validated")
  }
  if (any(diagnostics$severity == "error")) {
    return("error")
  }
  if (any(diagnostics$severity == "warning")) {
    return("warning")
  }
  "valid"
}

# The message of the XML and JSON body-kind advisories (ROBO-ccfsanhq,
# ROBO-mgtngbpm), keyed by the kind the content sniffer reads. Each says the
# lines were read anyway. An HTML body's message counts its lines
# (html_body_message()).
body_kind_messages <- c(
  xml = paste0("The body starts with markup (`<`), such as XML, not a ",
               "robots.txt; its lines were read as directives anyway."),
  json = paste0("The body looks like a JSON object or array, such as an API ",
                "error, not a robots.txt; its lines were read as directives ",
                "anyway.")
)

# A body that opens with a markup comment is treated as a robots.txt that starts
# with a comment (ROBO-isbpzgqn), so the sniffer's "xml" read for it draws no
# xml_body (ROBO-mgtngbpm). The check reads the bytes the read came from, after
# an optional UTF-8 BOM, with the sniffer's own `^\s*<` whitespace and flags
# (R/content-check.R), so the two agree in every locale.
body_opens_with_comment <- function(body) {
  window <- body[seq_len(min(length(body), content_check_bytes))]
  if (length(window) >= 3L &&
        identical(window[1:3], as.raw(c(0xef, 0xbb, 0xbf)))) {
    window <- window[-(1:3)]
  }
  grepl("^\\s*<!--", rawToChar(window), perl = TRUE, useBytes = TRUE)
}

# One read of a body as an advisory kind: the content flag, except that an
# "xml" read of a body opening with a markup comment is no kind (ROBO-mgtngbpm).
body_read_kind <- function(body) {
  flag <- robots_content_flag(body)
  if (identical(flag, "xml") && body_opens_with_comment(body)) {
    return(NA_character_)
  }
  flag
}

# The body-kind advisory a document draws, or NA (ROBO-mgtngbpm). Both reads of
# the content sniffer count: the stored bytes, so a body cut mid-line keeps its
# kind, and the validated bytes, so a NUL or invalid UTF-8 in the partial line a
# cut drops does not hide it. The first of html, xml and json that either read
# gives is the advisory, so a document draws at most one. A "binary" read is
# none of these: a body whose reads are binary draws none, and nul_byte or
# invalid_utf8 reports it.
body_kind_advisory <- function(stored_flag, flag) {
  kinds <- intersect(c("html", "xml", "json"), c(stored_flag, flag))
  if (length(kinds) == 0L) {
    return(NA_character_)
  }
  kinds[[1L]]
}

# --- The lines of an HTML body that a reader acts on (ROBO-xwldycai) ---------

# The name each reader goes by in an html_body_active_line message.
html_reader_labels <- c(
  google = "Google", bing = "Bing", bingbot = "Bing's Bingbot",
  adidxbot = "Bing's AdIdxBot", yandex = "Yandex",
  rfc9309 = "the RFC 9309 matcher", chatgpt = "ChatGPT", claude = "Claude",
  gemini = "Gemini"
)

# What a reader reads an acted-on line as, by the row's `directive`.
html_active_kinds <- c(
  "user-agent" = "a User-agent line",
  allow = "an Allow rule in a User-agent group",
  disallow = "a Disallow rule in a User-agent group",
  sitemap = "a Sitemap line",
  "crawl-delay" = "a Crawl-delay line",
  "clean-param" = "a Clean-param line"
)

# The lines of `bytes` a reader acts on: a User-agent line some crawler's
# token can select, an Allow or Disallow line that can match a path in a group
# with such a line, a Sitemap line, Bing's Crawl-delay and Yandex's
# Clean-param lines, each with a value the reader accepts, and Yandex's empty
# Disallow, which its matcher reports as the matched line. Any other line sets
# no rule for any reader, though it can still keep two User-agent groups apart.
# Returns a character matrix, one row per line in file order (row names the
# line numbers) and one column per reader, holding the directive the reader
# reads the line as, NA where it takes nothing from the line.
#
# Each reader's lines are its own, never another's. Google, Bing and Yandex
# get the lines their parse_inventory_v1() views list, read here from the same
# parses (building the inventory's value columns takes seconds on a page with
# thousands of groups), less those their parse or matcher drops. rfc9309 has
# no inventory, so its lines come from its matcher's own stages. These four
# read the groups of any crawler. The agent readers are one crawler each, so
# each gets only the lines of the groups that bind it (html_agent_lines()).
# A line only some of Bing's crawlers read, for its misspelled field name,
# goes to columns of their own, `bingbot` and `adidxbot`, not to `bing`
# (html_bing_lines()).
# `sitemaps`: the lines whose Sitemap value the validator accepts.
# `stored_size` and `cut` (the body was cut at max_bytes) decide whether the
# file is over Claude's refusal limit, where no rule applies, or, when
# fetched, over the size past which Yandex ignores the file. `http_status` (NA
# for supplied text) drops the readers that do not use a body so served.
html_active_lines <- function(bytes, parsed, groups, sitemaps, stored_size,
                              cut = FALSE, http_status = NA_integer_) {
  over <- function(limit) stored_size > limit || (cut && stored_size >= limit)
  google <- html_google_view(bytes, parsed, groups, sitemaps)
  decoded <- reader_body_v1(bytes, "claude")
  claude <- if (identical(decoded, bytes)) {
    google
  } else {
    read <- as.data.frame(robotstxtr_validation_parse_(decoded),
                          stringsAsFactors = FALSE)
    html_google_view(decoded, read, validation_groups(read))
  }
  views <- c(
    list(google = html_line_kinds(
      c(google$agents$line, google$rules$line, google$sitemap),
      c(rep("user-agent", nrow(google$agents)), google$rules$type,
        rep("sitemap", length(google$sitemap)))
    )),
    html_bing_lines(bytes),
    list(
      yandex = html_yandex_lines(bytes),
      rfc9309 = html_rfc9309_lines(bytes),
      chatgpt = html_agent_lines(google, "chatgpt"),
      claude = html_agent_lines(claude, "claude"),
      gemini = html_agent_lines(google, "gemini")
    )
  )
  unused <- c(
    if (over(claude_refusal_limit_v1())) "claude",
    if (!is.na(http_status)) {
      c(if (over(512000L)) "yandex", html_status_unused(http_status))
    }
  )
  if ("bing" %in% unused) {
    unused <- c(unused, intersect(c("bingbot", "adidxbot"), names(views)))
  }
  views[unused] <- list(character())
  lines <- sort(unique(as.integer(unlist(lapply(views, names),
                                         use.names = FALSE))))
  out <- vapply(views, function(view) {
    unname(view[match(lines, as.integer(names(view)))])
  }, character(length(lines)))
  matrix(out, nrow = length(lines), ncol = length(views),
         dimnames = list(as.character(lines), names(views)))
}

# The readers whose policy does not use the rules of a body served with
# `http_status` (engine_policy_table_v1()). Bing's own ruleset covers no
# status, so its reader goes by the one its rules are evaluated under.
html_status_unused <- function(http_status) {
  readers <- engine_reader_table_v1()
  ruleset <- readers$robots_policy_ruleset
  ruleset[ruleset == "bing"] <- "assumed_rfc9309"
  policy <- engine_policy_table_v1()
  used <- which(policy$category == http_status_category_v1(http_status) &
                  policy$policy_action == "use_rules")
  readers$reader[!ruleset %in% policy$ruleset[used]]
}

# Directives named by line number, as html_active_lines() joins them.
html_line_kinds <- function(line, kind) {
  structure(as.character(kind), names = as.character(line))
}

# The User-agent, grouped rule and Sitemap lines Google uses: of a body over
# its 512,000-byte window, only those that end inside it.
html_google_view <- function(bytes, parsed, groups, sitemaps = integer()) {
  inside <- function(line) {
    if (length(bytes) <= 512000L) {
      return(rep(TRUE, length(line)))
    }
    validation_line_last_byte(bytes, line) <= 512000L
  }
  agents <- groups$agents[inside(groups$agents$line), , drop = FALSE]
  rules <- groups$rules[inside(groups$rules$line), , drop = FALSE]
  used <- vapply(lapply(rules$value, charToRaw), rule_value_leads,
                 logical(1L))
  # A value Google reads no token from (`1bot`) names no crawler.
  agents <- agents[agents$global | nzchar(agents$token), , drop = FALSE]
  list(
    agents = agents,
    rules = rules[used & rules$group %in% agents$group, , drop = FALSE],
    sitemap = sitemaps[inside(sitemaps)]
  )
}

# The lines of `view` (html_google_view()) that bind the agent reader
# `reader`, as its matcher selects them: the groups naming the token it
# answers to, else, unless it ignores them, the `*` groups. Its lines are the
# User-agent lines that select those groups, and their rules. No Sitemap line:
# no probe saw an agent use one.
html_agent_lines <- function(view, reader) {
  table <- engine_reader_group_selection_v1()
  row <- table[table$reader == reader & table$robots_product_token %in%
                 agent_preset_measured_token_v1(reader), , drop = FALSE]
  agents <- view$agents
  binds <- agents$key == ascii_lower(row$matcher_token)
  if (!any(binds) && row$group_selection != "exact_only") {
    binds <- agents$global
  }
  rules <- view$rules[view$rules$group %in% agents$group[binds], ,
                      drop = FALSE]
  html_line_kinds(c(agents$line[binds], rules$line),
                  c(rep("user-agent", sum(binds)), rules$type))
}

# The lines of Bing's own parse inventory that it uses, as a list of views to
# join as html_active_lines() does. A body its parser refuses has none. Where
# no crawler obeys a misspelled field name of the file, that is one view,
# `bing`. Where one does (bing_crawler_inventories()), Bingbot and AdIdxBot
# are read each on its own, in the groups it selects, and any other token on
# the canonical reading; `bing` then holds the lines the canonical reading
# uses too, and `bingbot` and `adidxbot` those only that crawler uses.
html_bing_lines <- function(bytes) {
  native <- bing_parse_inventory(list(bytes), reading = "canonical")[[1L]]
  crawlers <- bing_crawler_inventories(bytes, native)
  canonical <- html_bing_canonical_lines(native)
  if (is.null(crawlers)) {
    return(list(bing = canonical))
  }
  # Sitemap and Crawl-delay lines are the same for every token (robotstxtbing
  # spec 9.2.4).
  bing <- canonical[canonical %in% c("sitemap", "crawl-delay")]
  generic <- html_bing_canonical_lines(native, names_agent = function(values) {
    named <- vapply(values, function(value) {
      bing_agent_reading(value) != "canonical"
    }, logical(1L))
    html_whole_tokens(values) & !named
  })
  bing <- c(bing, generic[!names(generic) %in% names(bing)])
  own <- lapply(crawlers, html_bing_crawler_lines)
  for (view in own) {
    shared <- names(view) %in% names(canonical) &
      !names(view) %in% names(bing)
    bing <- c(bing, view[shared])
  }
  c(list(bing = bing),
    lapply(own, function(view) view[!names(view) %in% names(canonical)]))
}

# The lines every Bing reader uses in the canonical inventory `native`.
# `any_group` and `names_agent` as in html_native_lines(); by default a line
# naming bingbot with a suffix (`bingbot/2.0`) counts too.
html_bing_canonical_lines <- function(native, any_group = FALSE,
                                      names_agent = NULL) {
  if (is.null(native$groups)) {
    return(character())
  }
  if (is.null(names_agent)) {
    names_agent <- function(values) {
      html_whole_tokens(values) |
        vapply(values, bing_agent_reading, "") != "canonical"
    }
  }
  html_native_lines(native, html_bing_rules_used(native$rules), names_agent,
                    any_group)
}

# Which rules of a Bing inventory can match a URL. Bing compares a rule's
# bytes with the URL's as written, and a URL is valid UTF-8
# (url_utf8_for_rurl_v1()), so a rule holding bytes no such URL can hold is
# not used.
html_bing_rules_used <- function(rules) {
  used <- rules$rule_status == "matchable" |
    (rules$rule_status == "missing_leading_slash" &
       vapply(rules$value_raw, rule_value_leads, logical(1L)))
  used[used] <- vapply(rules$value_raw[used], html_bing_fits_utf8, logical(1L))
  used
}

# The lines one Bing crawler uses in its own inventory (an element of
# bing_crawler_inventories()): the rules of the groups it selects, and the
# User-agent lines that make it select them, its own name or, where no group
# names it, `*`.
html_bing_crawler_lines <- function(native) {
  groups <- native$groups
  held <- which(groups$line %in% native$selected[[1L]])
  values <- unlist(groups$group_agents[held], recursive = FALSE)
  lines <- as.integer(unlist(groups$agent_lines[held]))
  star <- vapply(values, identical, NA, charToRaw("*"))
  own <- vapply(values, bing_agent_reading, "") == native$reading
  live <- if (any(own)) own else star
  rules <- native$rules
  used <- html_bing_rules_used(rules) &
    rules$group_id %in% groups$group_id[held]
  html_line_kinds(c(lines[live], rules$line[used]),
                  c(rep("user-agent", sum(live)), rules$type[used]))
}

# How Bing's crawlers read `bytes` where they differ from the canonical
# inventory `canonical`: a list of their own inventories, `bingbot` and
# `adidxbot`, each with its `reading` and the groups it selects; NULL where
# no line holds a misspelled field name one obeys (bing_misspelled_fields())
# or Bing's parser refuses the body.
bing_crawler_inventories <- function(bytes, canonical) {
  known <- bing_misspelled_fields()$name
  names <- canonical$other_lines$name_raw[
    canonical$other_lines$type == "unknown"
  ]
  names <- names[lengths(names) %in% nchar(known)]
  names <- names[!vapply(names, function(b) any(b == as.raw(0L)), NA)]
  if (!any(vapply(names, rawToChar, "") %in% known)) {
    return(NULL)
  }
  crawlers <- c(bingbot = "bingbot", adidxbot = "adidxbot")
  out <- lapply(crawlers, function(token) {
    c(bing_parse_inventory(list(bytes), token)[[1L]], reading = token)
  })
  same <- identical(out$bingbot[c("groups", "rules")],
                    canonical[c("groups", "rules")])
  if (same) NULL else out
}

# The canonical inventory of `bytes` and, as `crawlers`, those of
# bing_crawler_inventories(), read once for the checks that name Bingbot or
# AdIdxBot; NULL where the two read the file as any other token does.
bing_crawler_views <- function(bytes, groups) {
  if (is.null(groups$bing_crawlers)) {
    return(NULL)
  }
  canonical <- bing_parse_inventory(list(bytes), reading = "canonical")[[1L]]
  crawlers <- bing_crawler_inventories(bytes, canonical)
  if (!is.null(crawlers)) list(canonical = canonical, crawlers = crawlers)
}

# The rule lines each of Bing's crawlers follows (`views`,
# bing_crawler_views()), as html_bing_crawler_lines() gives them: `own`, by
# its own reading, and `exact`, as if it obeyed no misspelled field name. A
# misspelled User-agent line can take a rule from a crawler, so a line in
# `exact` may be missing from `own`. `dropped`: the rule lines it reads in no
# group it selects.
bing_crawler_follows <- function(views) {
  canonical <- views$canonical
  agents <- canonical$groups$group_agents
  # The groups holding a value that `test` accepts, by their start lines.
  holding <- function(test) {
    canonical$groups$line[vapply(agents, function(values) {
      any(vapply(values, test, NA))
    }, NA)]
  }
  lapply(views$crawlers, function(own) {
    held <- holding(function(value) bing_agent_reading(value) == own$reading)
    if (length(held) == 0L && own$reading == "bingbot") {
      held <- holding(function(value) identical(value, charToRaw("*")))
    }
    exact <- c(canonical[c("groups", "rules")],
               list(selected = list(held), reading = own$reading))
    selected <- own$groups$group_id[own$groups$line %in% own$selected[[1L]]]
    list(own = html_bing_crawler_lines(own),
         exact = html_bing_crawler_lines(exact),
         dropped = own$rules$line[!own$rules$group_id %in% selected])
  })
}

# By Bing crawler, the lines of the rules it obeys on Bing (`bing`, from
# bing_crawler_follows()) and those Yandex's matcher gives its token
# (`yandex`).
bing_yandex_rule_lines <- function(bytes, follows) {
  tokens <- names(follows)
  yandex <- yandex_parse_inventory(list(bytes), tokens)[[1L]]
  lapply(stats::setNames(nm = tokens), function(token) {
    own <- follows[[token]]$own
    held <- yandex$groups$group_id[
      yandex$groups$line %in% yandex$selected[[match(token, tokens)]]
    ]
    list(bing = as.integer(names(own)[own %in% c("allow", "disallow")]),
         yandex = yandex$rules$line[yandex$rules$group_id %in% held])
  })
}

# Which of Bing's crawlers the User-agent value `value` (raw) names, as its
# reading (bing_token_reading()): a name in any ASCII case, and for Bingbot
# also one followed by `/`, a space or `*` (rule B2, robotstxtbing 0.2.0,
# ROBO-mtjcdmjm). "canonical" for any other value, `*` among them.
bing_agent_reading <- function(value) {
  low <- ascii_lower_raw_v1(value)
  bingbot <- charToRaw("bingbot")
  n <- length(bingbot)
  if (length(low) >= n && identical(low[seq_len(n)], bingbot) &&
        (length(low) == n || low[[n + 1L]] %in% charToRaw("/ *"))) {
    "bingbot"
  } else if (identical(low, charToRaw("adidxbot"))) {
    "adidxbot"
  } else {
    "canonical"
  }
}

# Whether some valid UTF-8 text can match the Bing rule value `value`: every
# literal between its `*`s must fit inside one. A match can start within a
# character only after a `*`, and end within one unless a final `$` follows,
# which no tail below can complete.
html_bing_fits_utf8 <- function(value) {
  if (validation_utf8_line(value)) {
    return(TRUE)
  }
  part <- cumsum(value == charToRaw("*"))
  literals <- split(value, factor(part, levels = 0:max(part)))
  # What can complete a cut character: one continuation byte of each end of
  # the range, as E0, ED, F0 and F4 each allow one end only, then any others.
  tails <- lapply(list(integer(), 0x80, 0xbf, c(0x80, 0x80), c(0xbf, 0x80),
                       c(0x80, 0x80, 0x80), c(0xbf, 0x80, 0x80)), as.raw)
  all(vapply(seq_along(literals), function(k) {
    bytes <- literals[[k]]
    if (k > 1L) {
      # The `*`, then the continuation bytes of a character it starts; no
      # first byte makes a run of more than three valid.
      bytes <- bytes[-1L]
      lead <- match(FALSE, bytes >= as.raw(0x80) & bytes < as.raw(0xc0),
                    nomatch = length(bytes) + 1L) - 1L
      bytes <- c(as.raw(c(0xc3, 0xe1, 0xf1))[lead], bytes)
    }
    any(vapply(tails, function(tail) {
      validation_utf8_line(c(bytes, tail))
    }, logical(1L)))
  }, logical(1L)))
}

# The lines of Yandex's own parse inventory that it uses. Its matcher reports
# an empty Disallow as the rule that allows a URL, and skips an empty Allow.
html_yandex_lines <- function(
  bytes, native = yandex_parse_inventory(list(bytes))[[1L]], any_group = FALSE
) {
  # A value that is no whole token counts when the core selects it for one of
  # its own crawlers.
  names_agent <- function(values) {
    live <- html_whole_tokens(values)
    live[!live] <- vapply(
      yandex_parse_inventory(lapply(values[!live], function(value) {
        c(charToRaw("User-agent: "), value)
      }), yandex_supported_profiles_v1()$accepted_token),
      function(read) any(lengths(read$selected) > 0L), logical(1L)
    )
    live
  }
  html_native_lines(
    native, native$rules$type == "disallow" |
      lengths(native$rules$value_raw) > 0L,
    names_agent, any_group
  )
}

# Whether each raw User-agent value is a whole product token or `*`.
html_whole_tokens <- function(values) {
  lengths(values) > 0L &
    nchar(validation_agent_readings(values), "bytes") == lengths(values)
}

# The lines of a vendored core's inventory `native`, with the rules `used`,
# less those its own diagnostics reject. A User-agent line counts when its
# value names a crawler (`names_agent`, from the raw values to flags). A
# Crawl-delay line belongs to a group, as a rule does; Sitemap and Clean-param
# lines stand anywhere. `any_group` counts every User-agent line.
html_native_lines <- function(native, used, names_agent, any_group = FALSE) {
  values <- unlist(native$groups$group_agents, recursive = FALSE)
  live <- if (any_group) rep(TRUE, length(values)) else names_agent(values)
  agents <- as.integer(unlist(native$groups$agent_lines))[live]
  rules <- native$rules
  in_group <- findInterval(agents, native$groups$line)
  used <- used & rules$group_id %in% in_group
  other <- native$other_lines
  acted <- other$type %in% c("sitemap", "clean_param") |
    (other$type == "crawl_delay" &
       findInterval(other$line, native$groups$line) %in% in_group)
  out <- html_line_kinds(
    c(agents, rules$line[used], other$line[acted]),
    c(rep("user-agent", length(agents)), rules$type[used],
      gsub("_", "-", other$type[acted], fixed = TRUE))
  )
  rejected <- native$diagnostics$line[native$diagnostics$code %in% c(
    "unmatchable_rule", "invalid_rule", "ignored_directive", "empty_sitemap",
    "empty_crawl_delay", "invalid_crawl_delay", "crawl_delay_overflow"
  )]
  out[!names(out) %in% rejected]
}

# The RFC 9309 matcher's lines under its reading `p`, from its own line and
# group stages: exact keys with a colon. Its rule records carry their line;
# a User-agent line opens or joins a group unless its value is skipped. `p`
# reads every `$` as the end of the URL, so a pattern with literal text after
# one matches nothing.
html_rfc9309_lines <- function(bytes) {
  used <- html_rfc9309_used(bytes)
  html_line_kinds(
    c(used$agents, vapply(used$rules, `[[`, integer(1L), "line")),
    c(rep("user-agent", length(used$agents)),
      vapply(used$rules, `[[`, "", "type"))
  )
}

# Those lines as the matcher holds them: the numbers of the User-agent lines
# and the records of the rules, and the matcher's groups with every rule.
html_rfc9309_used <- function(bytes) {
  p <- rfc9309_reading_p_v1()
  stage <- rfc9309_stage_lines_v1(rfc9309_window_v1(bytes), p)
  pre <- rfc9309_preparse_v1(stage$lines)
  agent <- vapply(seq_along(pre), function(k) {
    line <- pre[[k]]
    !stage$malformed[[k]] && identical(line$exact, "user-agent") &&
      !is.null(rfc9309_agent_v1(line$value, p[["ua_value"]])$agent)
  }, logical(1L))
  groups <- rfc9309_stage_groups_v1(stage$lines, stage$malformed, p, pre)$groups
  rules <- unlist(lapply(groups, `[[`, "rules"), recursive = FALSE)
  used <- vapply(rules, function(rule) {
    if (!any(rule$pattern == charToRaw("$"))) {
      return(length(rule$pattern) > 0L)
    }
    op <- vapply(rfc9309_rule_tokens_v1(rule$pattern, p), `[[`, "", "op")
    !any(op[-seq_len(match("end", op, nomatch = length(op)))] == "lit")
  }, logical(1L))
  list(agents = which(agent), rules = rules[used], groups = groups)
}

# The message of each row of `active` (html_active_lines()): what the line is
# read as, and by which readers.
html_active_messages <- function(active) {
  key <- do.call(paste, c(lapply(seq_len(ncol(active)),
                                 function(k) active[, k]), sep = "\r"))
  first <- which(!duplicated(key))
  text <- vapply(first, function(k) {
    read <- active[k, ]
    read <- read[!is.na(read)]
    clauses <- vapply(unique(read), function(kind) {
      readers <- html_reader_labels[names(read)[read == kind]]
      paste(joined_and(unname(readers), 0L),
            if (length(readers) == 1L) "reads it as" else "read it as",
            html_active_kinds[[kind]])
    }, "")
    paste0("The body looks like an HTML page, but this line is not ignored: ",
           paste(clauses, collapse = "; "), ".")
  }, "")
  text[match(key, key[first])]
}

# The html_body row's message: how many lines a reader acts on and how many
# others set no rule for any reader (blank and comment lines not counted).
# `left_out` is NULL where the report keeps every row, else the number of rows
# it leaves out that are on none of those other lines; the message then says
# what is left out and how to see it.
html_body_message <- function(n_active, n_other, left_out = NULL) {
  count <- function(n, noun) paste0(n, " ", noun, if (n != 1L) "s")
  more <- if (!is.null(left_out) && left_out > 0L) {
    count(left_out, if (n_other > 0L) "other finding" else "finding")
  }
  paste0(
    "The body looks like an HTML page, not a robots.txt. ",
    if (n_active == 0L) {
      "No robots.txt reader acts on any line of it."
    } else {
      paste0("Robots.txt readers still act on ", count(n_active, "line"),
             " of it (`html_body_active_line`).")
    },
    if (n_other > 0L) {
      paste0(" ", count(n_other, if (n_active > 0L) "other line" else "line"),
             if (n_other == 1L) " sets" else " set",
             " no rule for any reader (blank and comment lines not counted), ",
             "though such a line can still keep two User-agent groups apart.")
    },
    if (!is.null(left_out)) {
      those <- if (n_other == 1L) "that line" else "those lines"
      paste0(" This report leaves out ",
             paste(c(if (n_other > 0L) those, more), collapse = " and "),
             ". Use `per_line = TRUE` to see every finding on every line.")
    }
  )
}

# Which rows of an HTML body the default report keeps: the html_body row, one
# row per line a reader acts on, and the rows about the bytes or the fetch.
# Every other finding is left out, and the html_body row says so.
html_body_kept <- function(rows, active_lines) {
  rows$code %in% c("html_body", "html_body_active_line", "byte_order_mark",
                   "utf16_or_utf32_encoding", "body_truncated") |
    startsWith(rows$code, "acquisition_") |
    (rows$code == "nul_byte" & rows$line %in% active_lines)
}

validate_document_bytes <- function(bytes, source_id, source_type,
                                    robots_url = NA_character_,
                                    effective_url = NA_character_,
                                    http_status = NA_integer_,
                                    fetch_outcome = "supplied",
                                    max_bytes = NA_integer_,
                                    body_truncated = FALSE,
                                    raw_input = TRUE,
                                    redirects = 0L,
                                    budget = NULL,
                                    per_line = FALSE,
                                    extra_crawlers = NULL) {
  # `per_line`: keep every row of a code however many there are; FALSE gives
  # summarize_bulk_rows()'s one row for many (ROBO-nvifltak) and, on an HTML
  # body, html_body_kept()'s rows only (ROBO-xwldycai).
  # `budget` is the work budget of the eight checks that stop at one and
  # say so in a rule_check_stopped row: NULL gives each its default
  # (slash_budget(), rule_length_budget()), Inf none (robots_validate_full(),
  # ROBO-zaefexrc). Inf also lifts the near-miss rows' limits
  # (user_agent_near_miss_compare()).
  # `redirects`: how many the fetch met (redirects_met_v1()).
  # `extra_crawlers`: the caller's own crawler names for the near-miss
  # rows (ROBO-zinrdljp), as validate_extra_crawlers() returns them.
  # A 2xx body cut at max_bytes (RFC 9309 section 2.5, ROBO-ldpahknv) is
  # validated up to its last complete line: the partial line after it is not
  # the site's. `byte_size` stays the stored size; the file's real end was
  # never read, so `final_newline` is NA.
  stored_size <- length(bytes)
  stored_bytes <- bytes
  bytes <- readable_body(bytes, body_truncated)
  # A compressed body (ROBO-rozvglkd) is not read as lines at all: its bytes
  # would give noise rows and a false no_rules. It gets one error and the
  # acquisition rows only.
  compressed <- compressed_body_signature(stored_bytes, cut = body_truncated)
  if (!is.null(compressed)) {
    return(compressed_body_validation(
      compressed, stored_bytes, source_id, source_type, robots_url,
      effective_url, http_status, fetch_outcome, max_bytes, body_truncated,
      redirects
    ))
  }
  parsed <- as.data.frame(
    robotstxtr_validation_parse_(bytes),
    stringsAsFactors = FALSE
  )
  raw_lines <- split_validation_lines(bytes)
  line_count <- length(raw_lines)
  if (nrow(parsed) > 0L) {
    parsed <- parsed[parsed$line <= line_count, , drop = FALSE]
  }

  # The diagnostics are kept as chunks of column vectors, in emission order:
  # one chunk per row or batch. The frame is built once, at the end
  # (ROBO-dbvmxcfw), so the cost stays linear in the number of rows. Each chunk
  # is bound under its index: appending to a list held in the environment
  # would copy the whole list on every append.
  diag_env <- new.env(parent = emptyenv())
  diag_env$n_chunks <- 0L
  add_chunk <- function(line, severity, code, directive, raw_text, message) {
    n <- length(line)
    # Each column is one value per row or one value for the whole chunk;
    # rep_len() would silently cut or pad any other length.
    stopifnot(all(lengths(list(severity, code, directive, raw_text, message))
                  %in% c(1L, n)))
    diag_env$n_chunks <- diag_env$n_chunks + 1L
    assign(as.character(diag_env$n_chunks), list(
      line = rep_len(as.integer(line), n),
      severity = rep_len(as.character(severity), n),
      code = rep_len(as.character(code), n),
      directive = rep_len(as.character(directive), n),
      raw_text = rep_len(as.character(raw_text), n),
      message = rep_len(as.character(message), n)
    ), envir = diag_env)
  }
  add_diagnostic <- function(line, severity, code, directive, message) {
    raw_text <- if (!is.na(line) && line <= line_count) {
      render_validation_line(raw_lines[[line]])
    } else {
      NA_character_
    }
    add_chunk(line, severity, code, directive, raw_text, message)
  }

  # Computed once here: the byte_order_mark row reads Bing's line kinds
  # (`groups$bing`), the empty-Disallow note (ROBO-vyystald) reads it in the
  # loop below, and the group checks after it.
  groups <- validation_groups(parsed, raw_lines)
  has_bom <- length(bytes) >= 3L && identical(bytes[1:3], validation_bom)
  if (has_bom) {
    add_diagnostic(
      1L, "warning", "byte_order_mark", NA_character_,
      byte_order_mark_message(
        raw_lines, groups$bing, groups$bing_crawlers,
        line_count > 0L && misplaced_bom_offset(raw_lines[[1L]], TRUE) > 0L,
        body_truncated
      )
    )
  }
  # ROBO-atkmqcov: only the BOM at byte 0 is skipped; one that starts a
  # line's content anywhere else stays at the front of the key.
  bom_lines <- misplaced_bom_lines(raw_lines, has_bom)
  # By line, for the unknown_directive rows below (a lookup, not a scan).
  bom_line <- logical(line_count)
  bom_line[bom_lines] <- TRUE
  for (line in bom_lines) {
    hidden <- misplaced_bom_hidden(raw_lines[[line]], line == 1L && has_bom)
    add_diagnostic(
      line, "warning", "misplaced_byte_order_mark", hidden$directive,
      hidden$message
    )
  }

  nul_counts <- if (line_count == 0L) {
    integer()
  } else {
    vapply(raw_lines, function(line) sum(line == as.raw(0)), integer(1L))
  }
  nul_lines <- which(nul_counts > 0L)
  for (line in nul_lines) {
    add_diagnostic(
      line, "error", "nul_byte", NA_character_,
      sprintf("Line contains %d NUL byte(s), which can truncate parsing.",
              nul_counts[[line]])
    )
  }

  # RFC 9309 section 2.3: the file MUST be UTF-8. LF and CR are ASCII, so the
  # document is well-formed exactly when every line is. NUL is a one-byte
  # UTF-8 character (nul_byte reports it), so a line is checked as it is
  # written: each run of bytes between NULs must be well-formed, and a
  # sequence a NUL splits (`\xC3\0\xA9`) is not (ROBO-xuusttbp). The parser
  # cuts a line at its first `#` (GetKeyAndValueFrom), and `#` is never part
  # of a multi-byte sequence, so bad bytes only after it change no rule
  # (ROBO-sniltuap). Google's parser and matcher end a line at its first NUL
  # (ROBO-pvqrfvol) and never read bytes after it; the package's Bing and
  # Yandex matchers read past the NUL and cut at `#` too (no source says how
  # Bing or Yandex read a NUL, ROBO-bejtpxhh). So the code follows the line
  # as written, as the package's Bing and Yandex matchers read it, and the
  # message says when every bad byte lies after the first NUL, where Google
  # reads nothing.
  # Its rows go in as one frame: a file can hold thousands of bad lines.
  nul_free_lines <- lapply(raw_lines, nul_free_bytes)
  bad_lines <- which(!vapply(raw_lines, validation_utf8_line, logical(1L)))
  encoding_valid <- length(bad_lines) == 0L
  if (!encoding_valid) {
    in_comment <- vapply(raw_lines[bad_lines], function(line_bytes) {
      hash <- match(as.raw(0x23), line_bytes)
      !is.na(hash) &&
        validation_utf8_line(validation_raw_slice(line_bytes, 1L, hash - 1L))
    }, logical(1L))
    # Indexed by 1 + in_comment + 2 * past_nul.
    utf8_messages <- c(
      "Line bytes are not well-formed UTF-8.",
      paste0("Only a comment holds bytes that are not well-formed UTF-8; ",
             "no rule changes."),
      paste0("Bytes after the line's first NUL are not well-formed ",
             "UTF-8: Google's matcher ends the line at the NUL and never ",
             "reads them; the package's Bing and Yandex matchers read past ",
             "it."),
      paste0("Only bytes after the line's first NUL are not well-formed ",
             "UTF-8, in a comment as the package's Bing and Yandex matchers ",
             "read the line; ",
             "Google's matcher ends the line at the NUL and never reads ",
             "them; no rule changes.")
    )
    # A `#` before the first NUL is a comment Google reads too, so only a
    # NUL before any `#` makes the message name the engines.
    past_nul <- vapply(raw_lines[bad_lines], function(line_bytes) {
      nul <- match(as.raw(0x00), line_bytes)
      hash <- match(as.raw(0x23), line_bytes)
      !is.na(nul) && (is.na(hash) || nul < hash) &&
        validation_utf8_line(validation_raw_slice(line_bytes, 1L, nul - 1L))
    }, logical(1L))
    # A rule whose value holds the bad bytes says which matchers still match
    # it: only Google's, on the escaped URL.
    messages <- utf8_messages[1L + in_comment + 2L * past_nul]
    rule_messages <- invalid_utf8_rule_messages(bad_lines, raw_lines, parsed,
                                                groups$rules)
    messages[!is.na(rule_messages)] <- rule_messages[!is.na(rule_messages)]
    add_chunk(
      bad_lines, ifelse(in_comment, "warning", "error"),
      ifelse(in_comment, "invalid_utf8_comment", "invalid_utf8"),
      NA_character_,
      vapply(raw_lines[bad_lines], render_validation_line, "",
             USE.NAMES = FALSE),
      messages
    )
  }
  encoding <- if (encoding_valid) "utf-8" else "invalid-utf-8"

  # Bing has its own field grammar and no Google line-buffer or NUL cut.
  # A prefix key, typo or missing colon Google accepts is no rule to the
  # package's Bing matcher, but for the misspelled names its crawlers obey,
  # each in its own groups (ROBO-tteivedo).
  bing_views <- bing_crawler_views(bytes, groups)
  bing_rules <- bing_rule_crawlers(bing_views)
  exact <- which(groups$bing == "rule")
  bing_lines <- c(exact, bing_rules$line)
  bing_whose <- c(vector("list", length(exact)), bing_rules$crawlers)
  bing_reads <- bing_selected <- NULL
  # Both rows cover only a rule Bingbot or AdIdxBot, the two Bing crawlers
  # the package records, applies: a misspelled line is one already, an exact
  # one when a group either crawler selects holds it. Other Bing tokens
  # (msnbot, BingPreview) are not recorded, so a rule only they read, or no
  # crawler does (before any User-agent line), gets no row.
  for (k in order(bing_lines)) {
    line <- bing_lines[[k]]
    inert <- bing_unicode_rule_diagnostic(raw_lines[[line]], bing_whose[[k]])
    # Only when no character from the inert set already drops the rule.
    found <- if (is.null(inert)) {
      bing_raw_rule_diagnostic(raw_lines[[line]], bing_whose[[k]])
    }
    if (is.null(inert) && is.null(found)) {
      next
    }
    if (is.null(bing_reads)) {
      bing_reads <- bing_crawler_reads(bytes, bing_views)
      bing_selected <- bing_rule_selection(bing_reads, length(raw_lines))
    }
    readers <- bing_whose[[k]]
    if (is.null(readers)) readers <- bing_rule_readers(bing_selected, line)
    if (length(readers) == 0L) {
      next
    }
    if (!is.null(inert)) {
      add_diagnostic(line, "warning", "bing_rule_inert_unicode",
                     inert$directive, inert$message)
      next
    }
    found <- bing_raw_rule_diagnostic(raw_lines[[line]], bing_whose[[k]],
                                      readers,
                                      bing_rule_siblings(bing_reads, line))
    add_diagnostic(line, "warning", "bing_rule_raw_non_ascii",
                   found$directive, found$message)
  }

  # Yandex's lexer knows its own field names, so it reads every line itself.
  for (line in seq_along(raw_lines)) {
    found <- yandex_unicode_rule_diagnostic(raw_lines[[line]], line == 1L)
    if (!is.null(found)) {
      add_diagnostic(line, "warning", "yandex_rule_inert_unicode",
                     found$directive, found$message)
    }
  }

  active <- !parsed$is_empty & !parsed$is_comment
  malformed <- active & !parsed$has_directive
  for (i in which(malformed)) {
    add_diagnostic(
      parsed$line[[i]], "error", "malformed_line", NA_character_,
      "Active line is not a parseable key-value directive."
    )
  }
  for (i in which(parsed$line_too_long)) {
    add_diagnostic(
      parsed$line[[i]], "error", "line_too_long", parsed$type[[i]],
      "Line exceeds the parser's 16,663-byte buffer and is truncated."
    )
  }

  group_open <- FALSE
  group_has_rule <- FALSE
  # For the rule_without_user_agent rows: the first and last empty
  # User-agent line since the last rule or shared named agent (`empty_run`),
  # those to delete to keep the rule in `group_start` (the first four in
  # `empty_cut`, `cut_count` of them up to `cut_last`), and whether the last
  # User-agent or rule line was a rule. Kept bounded, so that a file of
  # thousands of them takes linear time.
  empty_run <- integer()
  shared_agent <- NULL
  empty_cut <- integer()
  cut_count <- 0L
  cut_last <- NA_integer_
  group_start <- NA_integer_
  after_rule <- FALSE
  nonempty_user_agents <- 0L
  # Values holding a second directive key (ROBO-bkzqgvai), found once here:
  # the rows below that name a User-agent line's agent read `hidden`,
  # `misnamed` (the token Google reads runs into the key, so the rows that
  # name crawlers leave the line out) and `crawler` (the token Google reads,
  # for a crawler named by such a line).
  hidden <- directive_in_value_rows(parsed, raw_lines, bytes)
  groups$agents$hidden <- groups$agents$line %in% hidden$line
  groups$agents$misnamed <- groups$agents$line %in%
    hidden$line[hidden$misnamed]
  by_token <- groups$agents$hidden & nzchar(groups$agents$token)
  groups$agents$crawler[by_token] <- groups$agents$token[by_token]
  # The other readers' own groups (ROBO-krwiccrm), each parsed only where a
  # row needs them.
  views <- engine_views(bytes, groups)
  orphan_message <- orphan_rule_messages(
    bytes, groups, views,
    parsed$line[parsed$type == "user-agent" & !nzchar(parsed$value)]
  )
  # The User-agent lines Google joins to the open group (ROBO-xepnhfgs):
  # read here for the near-miss sentence (ROBO-klmjfsvd), and below for
  # their own rows.
  stack_groups <- bing_stack_groups(groups, parsed, views, bing_views)
  joined_found <- joined_user_agent_diagnostics(stack_groups, parsed, views)
  near_neighbors <- NULL
  near_cache <- new.env(hash = TRUE, parent = emptyenv())
  # By ASCII key: the directive a key led by a space or invisible character
  # hides (ROBO-jsecjjyo), parsed once per key.
  hidden_key_cache <- new.env(hash = TRUE, parent = emptyenv())
  # Groups not naming `*` whose User-agent lines name at least one crawler
  # (a token Google reads), and whether the file has a `*` group.
  named_groups <- setdiff(groups$agents$group[nzchar(groups$agents$key)],
                          groups$groups$group[groups$groups$global])
  has_global_group <- any(groups$groups$global)
  # By line: TRUE for a rule line in such a group (a lookup, not a scan per
  # line, so the loop stays linear).
  rule_in_named_group <- logical(max(c(0L, parsed$line)))
  rule_in_named_group[groups$rules$line] <- groups$rules$group %in%
    named_groups
  # The lower-case escapes of each Allow or Disallow line, by line
  # (ROBO-kormmfyg), and, for a line holding any, the first line of its group
  # with the same rule written without one: Google and Bing upper-case the
  # escape, so the line repeats that twin (ROBO-nvzzjubl).
  rule_escapes <- vector("list", max(c(0L, parsed$line)))
  for (i in which(parsed$has_directive &
                    parsed$type %in% c("allow", "disallow"))) {
    line <- parsed$line[[i]]
    rule_escapes[line] <- list(rule_lowercase_escapes(
      raw_lines[[line]], line == 1L, parsed$missing_colon[[i]]
    ))
  }
  # The keys Google reads by prefix, by row of `parsed`, and the Disallow
  # lines written with one, by line (ROBO-xdzgtkmm).
  prefix_keys <- vector("list", nrow(parsed))
  for (i in which(parsed$has_directive & !parsed$is_typo &
                    parsed$type %in% c("allow", "disallow", "user-agent"))) {
    line <- parsed$line[[i]]
    prefix_keys[i] <- list(validation_prefix_key(
      raw_lines[[line]], line, parsed$type[[i]], parsed$missing_colon[[i]]
    ))
  }
  is_prefix <- logical(max(c(0L, parsed$line)))
  is_prefix[parsed$line[parsed$type == "disallow" &
                          lengths(prefix_keys) > 0L]] <- TRUE
  # Such a line's own row names the line it repeats, so it is no twin.
  escape_twin <- rule_lowercase_escape_twins(
    groups$rules[!is_prefix[groups$rules$line], ], rule_escapes, raw_lines,
    nul_counts
  )
  # The Disallows an identical Allow ties (ROBO-fdhmlvwm) and the rules an
  # earlier identical rule repeats (ROBO-xexjgecr); their rows are added
  # after the loop below, which reads the ties for a prefix-key Disallow's
  # state (ROBO-xekipkgh).
  # The prefix-key state is Google's reading and the query-slash check
  # Claude-User's, so both read the ties by canonical value alone; the rows
  # also need each reader that applies the later rule to apply the earlier.
  tied_canonical <- tied_disallow_diagnostics(groups)
  prefix_states <- prefix_rule_states(groups, tied_canonical,
                                      max(c(0L, parsed$line)))
  prefix_effects <- prefix_rule_effects(
    groups, is_prefix, body_truncated, stored_size > 512000L,
    if (any(is_prefix)) bing_crawler_readings(groups, bing_views$crawlers),
    views
  )
  prefix_stated <- lengths(prefix_effects) > 0L
  tied <- tied_canonical
  # No other rule is said to repeat a prefix-key line. Such a line has a
  # repeat row itself only in a file past Google's window, where its own
  # row does not say it.
  find_duplicates <- function(...) {
    found <- duplicate_rule_diagnostics(
      groups, skip = which(!is.na(escape_twin) | is_prefix), ...
    )
    if (stored_size > 512000L && any(is_prefix)) {
      own <- duplicate_rule_diagnostics(
        groups, skip = which(!is.na(escape_twin)), ...
      )
      found <- rbind(found, own[is_prefix[own$line], ])
      found <- found[order(found$line), ]
    }
    found
  }
  duplicates <- find_duplicates()
  # The readers' own parses can only drop rows, so a file with none needs
  # no other parse.
  if (length(tied) + nrow(duplicates) > 0L) {
    readings <- rule_readings(bytes, parsed, groups, views)
    if (anyNA(readings) || any(readings != 1L)) {
      tied <- tied_disallow_diagnostics(groups, readings)
      duplicates <- find_duplicates(readings = readings)
    }
    tied <- tied[tied_everywhere(groups, views, readings, tied)]
    duplicates <- duplicates[repeated_everywhere(
      groups, views, readings, duplicates, which(!is.na(escape_twin))
    ), ]
  }
  # RSL License lines (ROBO-ahqpndzq): their scope needs every License line
  # and the groups, so the rows are built once here and looked up by line.
  # A known key's action is its type, never "license".
  is_license <- which(parsed$has_directive & vapply(
    seq_len(nrow(parsed)), function(i) {
      identical(validation_ascii_action(parsed$action[[i]], "unknown"),
                "license")
    }, logical(1L)
  ))
  rsl <- rsl_license_rows(
    parsed$line[is_license], parsed$value[is_license],
    lapply(is_license, function(i) {
      line <- parsed$line[[i]]
      rule_raw_value(raw_lines[[line]], line == 1L, parsed$missing_colon[[i]])
    }),
    groups
  )
  # The finding of each non-empty Sitemap value, by row of `parsed`: one URL
  # parse for the document, not one per line (ROBO-qjynmmzw). Its host is
  # compared with the robots.txt URL as requested, before any redirect
  # (ROBO-xhoqzawz); supplied text has none.
  sitemap_found <- vector("list", nrow(parsed))
  is_sitemap <- which(parsed$has_directive & parsed$type == "sitemap" &
                        nzchar(parsed$value))
  sitemap_found[is_sitemap] <- sitemap_value_diagnostics(
    parsed$value[is_sitemap], robots_url
  )
  unsupported <- logical(nrow(parsed))
  advisory_count <- 0L
  advisory_chunk <- 0L
  advisory_found <- integer()
  advisory_note <- NULL
  for (i in which(parsed$has_directive)) {
    line <- parsed$line[[i]]
    type <- parsed$type[[i]]
    value <- parsed$value[[i]]
    action <- validation_ascii_action(parsed$action[[i]], type)

    if (parsed$missing_colon[[i]]) {
      add_diagnostic(
        line, "warning", "accepted_missing_colon", action,
        "Missing colon was accepted by the Google-compatible parser."
      )
    }
    if (parsed$is_typo[[i]]) {
      add_diagnostic(
        line, "warning", "accepted_directive_typo", action,
        "Directive spelling is an accepted Google-parser typo variant."
      )
    }
    prefix_key <- prefix_keys[[i]]
    if (!is.null(prefix_key)) {
      # The key as the parser holds it, so a look-alike, space or invisible
      # character in it is named (ROBO-xcmvvlkr). No NUL lies in the key:
      # the parser ends a line at one, after the separator.
      key_note <- lookalike_note(rawToChar(prefix_key$bytes), "key")
      effect <- if (identical(type, "disallow")) prefix_effects[[line]]
      if (!is.null(effect)) {
        add_diagnostic(
          line, effect$severity, effect$code, action,
          prefix_rule_effect_message(prefix_key$shown, value, effect,
                                     key_note)
        )
      } else {
        # What a Disallow-type key's line does on Google now (ROBO-xekipkgh).
        state <- NULL
        if (identical(type, "disallow")) {
          if (is.null(near_neighbors)) {
            near_neighbors <- near_miss_neighbors(
              parsed, groups,
              joined_found$line[joined_found$code ==
                                  "user_agent_joined_across_directive"]
            )
          }
          state <- prefix_rule_state_sentence(
            line, i, prefix_states, near_neighbors, body_truncated,
            stored_size > 512000L
          )
        }
        add_diagnostic(
          line, "warning", "accepted_directive_prefix", action,
          validation_prefix_key_message(prefix_key$shown, type, key_note,
                                        state)
        )
      }
    }

    if (identical(type, "unknown")) {
      unsupported[[i]] <- !is.na(action) &&
        action %in% validation_unsupported
      if (identical(action, "content-signal")) {
        add_diagnostic(
          line, "warning", "content_signal_directive", action,
          paste0("Content-Signal comes from an expired Internet-Draft and ",
                 "no crawler operator documents honoring it; for an ",
                 "AI-training preference use a separate ",
                 "`User-agent: __usage_ai-training` group, not stacked ",
                 "under another User-agent line.")
        )
      } else if (identical(action, "license")) {
        k <- match(line, rsl$line)
        add_diagnostic(line, rsl$severity[[k]], "rsl_license_directive",
                       action, rsl$message[[k]])
      } else if (unsupported[[i]]) {
        add_diagnostic(
          line, "warning", "unsupported_directive", action,
          paste0("Directive is known but ignored by this validation profile; ",
                 "another crawler may use it.")
        )
      } else {
        # A key holding a look-alike (`Dis<U+0430>llow`) names it and the
        # ASCII spelling (ROBO-wtixhwlo). A U+FEFF that starts the line is
        # misplaced_byte_order_mark's, and is read as written here.
        bom_owned <- line <= line_count && bom_line[[line]]
        key_note <- lookalike_note(parsed$action[[i]], "key",
                                   skip = if (bom_owned) 0xFEFF)
        # A space or invisible character before the key or before its
        # colon (ROBO-jsecjjyo): the directive the line would be without
        # it, and what Google then does with it. On a line that starts with
        # a misplaced U+FEFF, the key is read past it too, and the sentence
        # names it as the byte-order mark its own row reports.
        hidden_key <- if (!is.null(key_note) && key_note$unseen) {
          validation_hidden_key(parsed$action[[i]], hidden_key_cache,
                                skip = if (bom_owned) 0xFEFF)
        }
        hidden_note <- NULL
        if (!is.null(hidden_key)) {
          lead <- sprintf(
            "Without %s%s, this is %s %s line; Google does not read it as %s",
            if (hidden_key$count == 1L) "it" else "them",
            if (bom_owned) " and the byte-order mark" else "",
            if (identical(hidden_key$label, "Allow")) "an" else "a",
            hidden_key$label, hidden_key$label
          )
          hidden_note <- if (identical(hidden_key$type, "user-agent")) {
            if (is.null(near_neighbors)) {
              near_neighbors <- near_miss_neighbors(
                parsed, groups,
                joined_found$line[joined_found$code ==
                                    "user_agent_joined_across_directive"]
              )
            }
            near_miss_sentence(
              "user-agent", i, parsed, near_neighbors,
              body_truncated, stored_size > 512000L, lead = lead
            )
          } else if (hidden_key$type %in% c("allow", "disallow")) {
            paste0(lead, ", so Google does not apply this rule.")
          } else {
            paste0(lead, ".")
          }
        }
        # A key near User-agent, Allow or Disallow names it and what the
        # line does (ROBO-klmjfsvd).
        # Looked up once per folded ASCII key: a file can repeat one
        # thousands of times. A non-ASCII key is no near miss, and is kept
        # out of the cache, whose names R translates to the native encoding.
        # A key not valid UTF-8 folds to "unknown", no near miss either.
        # A key over validation_key_cache_bytes is checked uncached, well
        # below R's 10,000-byte limit on a name (ROBO-bdtxmqct).
        cacheable <- nzchar(action) &&
          !any(charToRaw(action) > as.raw(0x7f)) &&
          nchar(action, "bytes") <= validation_key_cache_bytes
        near <- if (cacheable) near_cache[[action]]
        if (is.null(near)) {
          near <- validation_near_miss_key(parsed$action[[i]])
          near <- if (is.null(near)) "" else near
          if (cacheable) {
            assign(action, near, envir = near_cache)
          }
        }
        near_note <- NULL
        if (nzchar(near)) {
          if (is.null(near_neighbors)) {
            near_neighbors <- near_miss_neighbors(
              parsed, groups,
              joined_found$line[joined_found$code ==
                                  "user_agent_joined_across_directive"]
            )
          }
          near_note <- near_miss_sentence(
            near, i, parsed, near_neighbors, body_truncated,
            stored_size > 512000L
          )
        }
        add_diagnostic(
          line, "warning", "unknown_directive", action,
          paste0("Directive is not recognized by this validation profile.",
                 if (!is.null(key_note)) paste0(" ", key_note$sentence, "."),
                 if (!is.null(near_note)) paste0(" ", near_note),
                 if (!is.null(hidden_note)) paste0(" ", hidden_note))
        )
      }
    }

    if (identical(type, "user-agent")) {
      if (group_has_rule) {
        group_open <- FALSE
        group_has_rule <- FALSE
        if (!nzchar(value)) {
          # Only this new empty line closes Google's previous group.
          empty_cut <- integer()
          cut_count <- 0L
        }
      }
      if (nzchar(value)) {
        # A name Google accepts (e.g. Useragent: Foo) need not restore a
        # group for every reader. Only a shared name ends the check early.
        if (length(empty_run)) {
          if (is.null(shared_agent)) {
            named_lines <- lapply(engine_readers(groups), function(reader) {
              view <- views(reader)
              view$agent_line[view$agent_group > 0L]
            })
            shared_agent <- parsed$line %in% Reduce(intersect, named_lines)
          }
          if (shared_agent[[i]]) {
            empty_run <- integer()
            empty_cut <- integer()
            cut_count <- 0L
          }
        }
        if (!group_open) {
          group_start <- line
        }
        group_open <- TRUE
        nonempty_user_agents <- nonempty_user_agents + 1L
      } else {
        empty_run <- c(if (after_rule) line else c(empty_run, line)[[1L]],
                       line)
        cut_count <- cut_count + 1L
        if (cut_count <= 4L) {
          empty_cut <- c(empty_cut, line)
        }
        cut_last <- line
        add_diagnostic(
          line, "error", "empty_user_agent", type,
          "User-agent directive has an empty value."
        )
      }
      after_rule <- FALSE
    } else if (type %in% c("allow", "disallow")) {
      if (group_open) {
        group_has_rule <- TRUE
      }
      # A non-rule line can end Yandex's stack while Google keeps its
      # group open. Check each rule against the readers' own groups.
      if (!group_open || length(empty_run) > 0L) {
        message <- orphan_message(
          line, empty_run, empty_cut, cut_count, cut_last, group_start,
          group_open
        )
        if (!is.null(message)) {
          add_diagnostic(line, "error", "rule_without_user_agent",
                         type, message)
        }
      }
      after_rule <- TRUE
      if (!nzchar(value) && identical(type, "disallow") && group_open &&
            nul_counts[[line]] == 0L) {
        # An empty Disallow is the allow-all idiom (robotstxt.org's original
        # standard; RFC 9309 section 2.2 admits an empty pattern), so it is
        # info, not a warning (ROBO-vyystald). It still ends the User-agent
        # run, so a named group's crawlers leave `*` for it (section 2.2.1).
        # A line holding a NUL, and one outside any group, keep
        # empty_rule_value below.
        add_diagnostic(
          line, "info", "allow_all_disallow", type,
          paste0(
            "An empty Disallow value adds no restriction; the group's other ",
            "rules still apply.",
            if (rule_in_named_group[[line]]) {
              paste0(" The crawlers this group names follow it, merged with ",
                     "any other group naming them",
                     if (has_global_group) {
                       ", and not the `User-agent: *` group"
                     },
                     ".")
            }
          )
        )
      } else if (!nzchar(value)) {
        # A NUL right after the colon empties the value: the parser and
        # Google's matcher both end the line at its first NUL (ROBO-pvqrfvol),
        # so the path after it is never read. The message says so, quotes no
        # value and names no decision; raw_text keeps the line.
        add_diagnostic(
          line, "warning", "empty_rule_value", type,
          if (nul_counts[[line]] > 0L &&
                nul_hidden_rule(nul_free_lines[[line]], type)) {
            paste0("The first NUL ends this line, so the value is empty and ",
                   "the directive imposes no restriction; the text after the ",
                   "NUL is ignored.")
          } else {
            "Empty Allow or Disallow value is ignored by the matcher."
          }
        )
      }
      # The parser cuts the line at its first `#` (ROBO-gjhpykcj), so
      # `Disallow: /a#b` is the wider rule `/a`. Gated on has_comment: the
      # parser, like Google's matcher, never sees a `#` after a NUL
      # (ROBO-pvqrfvol) or past its line buffer.
      if (parsed$has_comment[[i]] && nzchar(value) &&
            rule_cut_by_comment(raw_lines[[line]])) {
        add_diagnostic(
          line, "warning", "rule_cut_by_comment", type,
          paste0("A '#' with no space or tab before it starts a comment, ",
                 "so the rule is cut at the '#'.")
        )
      }
      # A NUL inside the value cuts it the same way, on Google's reading
      # only: the package's Bing and Yandex matchers read the NUL as a byte
      # of the rule (ROBO-xuusttbp), which is said as the package's
      # behavior, as no source says how Bing or Yandex read a NUL
      # (ROBO-bejtpxhh).
      if (nzchar(value) && nul_counts[[line]] > 0L &&
            rule_cut_by_nul(raw_lines[[line]])) {
        add_diagnostic(
          line, "warning", "rule_cut_by_nul", type,
          paste0("Google's matcher ends this line at its first NUL, so the ",
                 "rule is cut at the NUL; the package's Bing and Yandex ",
                 "matchers read the NUL as a byte of the rule. Remove the ",
                 "NUL.")
        )
      }
    } else if (identical(type, "sitemap") && !nzchar(value)) {
      add_diagnostic(
        line, "warning", "empty_sitemap_value", type,
        "Sitemap directive has an empty value."
      )
    }
    # A rule value written as a full URL names the path to write
    # (ROBO-jdnluzbb). One read of the value as written serves this and the
    # stray-% check below. A value cut at the line buffer keeps the plain
    # message; one a `#` cut inside the buffer, on a longer line, does not.
    full_url <- NULL
    if (type %in% c("allow", "disallow")) {
      written <- rule_written_value(raw_lines[[line]], line == 1L,
                                    parsed$missing_colon[[i]])
      if (!isTRUE(attr(written, "buffer_cut"))) {
        # A NUL or a glued `#` that cut the value: its rule_cut_by_nul or
        # rule_cut_by_comment row explains the cut.
        cut <- (nul_counts[[line]] > 0L &&
                  rule_cut_by_nul(raw_lines[[line]])) ||
          (parsed$has_comment[[i]] && nzchar(value) &&
             rule_cut_by_comment(raw_lines[[line]]))
        full_url <- rule_full_url_message(written, robots_url, cut)
      }
    }
    for (found in directive_value_diagnostics(type, value,
                                              sitemap_found[[i]], written)) {
      message <- found$message
      if (!is.null(full_url) &&
            identical(found$code, "rule_missing_leading_slash")) {
        message <- full_url
      }
      # A value finding is a warning unless it says otherwise, as the
      # sitemap_cross_site note does (ROBO-xhoqzawz).
      severity <- if (is.null(found$severity)) "warning" else found$severity
      add_diagnostic(line, severity, found$code, type, message)
    }
    # Google upper-cases a rule's escapes but never the URL's, so a
    # lower-case one misses the path written (ROBO-kormmfyg). The parser's
    # value is already upper-cased, so the check reads the raw line. When
    # the group already has the rule in upper case, the line is that rule's
    # twin: info naming it, not advice to write it (ROBO-nvzzjubl).
    if (type %in% c("allow", "disallow")) {
      # A `%` that starts no escape (ROBO-rswdwrnp), after the value's other
      # warnings; the placeholder is read on the value as written.
      percent <- rule_invalid_percent_escape_diagnostic(
        written,
        nul_counts[[line]] > 0L && rule_cut_by_nul(raw_lines[[line]])
      )
      if (!is.null(percent)) {
        add_diagnostic(line, "warning", percent$code, type, percent$message)
      }
      escapes <- rule_escapes[[line]]
      if (length(escapes) > 0L && !is.na(escape_twin[[line]])) {
        add_diagnostic(
          line, "info", "rule_lowercase_escape_twin", type,
          rule_lowercase_escape_twin_message(escapes, escape_twin[[line]])
        )
      } else if (length(escapes) > 0L &&
                   !identical(prefix_effects[[line]]$code,
                              "accepted_directive_prefix_redundant")) {
        # No advice to rewrite a line whose own row says to delete it.
        add_diagnostic(
          line, "warning", "rule_lowercase_escape", type,
          rule_lowercase_escape_message(escapes)
        )
      }
    }
    # Info advisories on the raw value (ROBO-qxcwxtbm), capped per document;
    # the last row kept is noted with the count left out. A class character
    # that ends the value first gets its own warning (ROBO-uphlyomt), which
    # the cap does not count, and the advisory leaves it out.
    if (type %in% c("allow", "disallow") && nzchar(value)) {
      raw_value <- rule_raw_value(raw_lines[[line]], line == 1L,
                                  parsed$missing_colon[[i]])
      trailing <- rule_trailing_invisible_diagnostic(raw_value, type)
      if (!is.null(trailing)) {
        add_diagnostic(line, "warning", trailing$code, type, trailing$message)
      }
      for (found in rule_unicode_advisories(raw_value, trailing$from)) {
        advisory_count <- advisory_count + 1L
        advisory_found[found$code] <- sum(advisory_found[found$code], 1L,
                                          na.rm = TRUE)
        if (advisory_count <= validation_unicode_advisory_cap) {
          add_diagnostic(line, "info", found$code, type, found$message)
          advisory_chunk <- diag_env$n_chunks
        }
      }
    }
  }
  if (advisory_count > validation_unicode_advisory_cap) {
    key <- as.character(advisory_chunk)
    chunk <- get(key, envir = diag_env)
    advisory_note <- paste0(
      " Unicode advisories stop at ",
      validation_unicode_advisory_cap, " rows per document; ",
      advisory_count - validation_unicode_advisory_cap,
      " more were not reported."
    )
    chunk$message <- paste0(chunk$message, advisory_note)
    assign(key, chunk, envir = diag_env)
  }

  # The group checks read the parser's groups. With a NUL in the file (already
  # a `nul_byte` error) those are Google's groups only: the parser and
  # Google's matcher end a line at its first NUL (ROBO-pvqrfvol, after
  # Google's robots.cc). So each such finding names Google's reading
  # (ROBO-xuusttbp), and only that: no source says how Bing or Yandex read
  # a NUL. The package's Bing backend keeps it as payload, but
  # design/robotstxtbing-v2-spec.md section 9.1 calls that project
  # behavior, and inst/yandex-corpus has no NUL case (ROBO-xvbrlqln).
  # A NUL after a line's first `#` sits in a comment every engine ignores,
  # so it changes no group and needs no note.
  nul_active <- vapply(raw_lines[nul_lines], function(line_bytes) {
    hash <- match(as.raw(0x23), line_bytes)
    is.na(hash) || match(as.raw(0x00), line_bytes) < hash
  }, logical(1L))
  nul_reading <- if (any(nul_active)) {
    " This is Google's reading, which ends each line at its first NUL."
  } else {
    ""
  }
  # Google's matcher reads a User-agent value only up to its first byte
  # outside [A-Za-z_-], so the group names another crawler than written,
  # or none (ROBO-zvhrayhx); the row states the effect and is a warning
  # only when a Google crawler reads the cut (ROBO-txnzyugl).
  agents <- groups$agents
  # A `*` group Google reads (ROBO-vcyuktrf): in a body over its 512,000
  # bytes, only one whose `User-agent: *` line ends inside them, for the
  # rows' sentences on where a crawler no group names goes.
  # `agent_read`: each User-agent line ends inside them, for the AI-reader
  # rows, which count only those lines (ROBO-frmysrfv).
  agent_read <- if (stored_size > 512000L) {
    validation_line_last_byte(bytes, agents$line) <= 512000L
  } else {
    rep(TRUE, nrow(agents))
  }
  global_read <- has_global_group && any(agent_read[agents$global])
  # A versioned ClaudeBot value is a warning: ClaudeBot reads the whole
  # value, so the line does not name it (ROBO-frmysrfv).
  found <- user_agent_cut_rows(agents, has_global_group,
                               groups$groups$group[groups$groups$global],
                               stored_size > 512000L,
                               global_read = global_read,
                               whole_value = claudebot_versioned_rows(
                                 groups, truncated = body_truncated,
                                 read = agent_read
                               ))
  if (nrow(found) > 0L) {
    add_chunk(
      found$line, found$severity, found$code, found$directive,
      vapply(raw_lines[found$line], render_validation_line, "",
             USE.NAMES = FALSE),
      found$message
    )
  }
  # A value holding a second directive key (ROBO-bkzqgvai): on a User-agent
  # line it takes the user_agent_cut row's place.
  if (nrow(hidden) > 0L) {
    add_chunk(
      hidden$line, "warning", "directive_in_value", hidden$directive,
      vapply(raw_lines[hidden$line], render_validation_line, "",
             USE.NAMES = FALSE),
      directive_in_value_messages(
        hidden, groups, has_global_group,
        joined_found$line[joined_found$code ==
                            "user_agent_joined_across_directive"],
        body_truncated, stored_size > 512000L, global_read = global_read
      )
    )
  }
  # A value that looks like a misspelling of a listed crawler
  # (ROBO-zinrdljp), after the rows on its odd characters.
  claude_user <- claude_reads_bytes(bytes)
  found <- user_agent_near_miss_rows(
    groups, raw_lines, bytes, agent_read, extra_crawlers,
    truncated = body_truncated, fetched = source_type != "supplied",
    claude_user = claude_user, nul_reading = nul_reading, budget = budget
  )
  if (nrow(found) > 0L) {
    add_chunk(
      found$line, found$severity, found$code, found$directive,
      vapply(raw_lines[found$line], render_validation_line, "",
             USE.NAMES = FALSE),
      found$message
    )
  }
  # `Claude`, a product name and not a crawler's (#55).
  found <- user_agent_product_name_rows(groups$agents, raw_lines, found$line,
                                        truncated = body_truncated)
  if (nrow(found) > 0L) {
    add_chunk(
      found$line, found$severity, found$code, found$directive,
      vapply(raw_lines[found$line], render_validation_line, "",
             USE.NAMES = FALSE),
      found$message
    )
  }
  # The AI-training policy token (ROBO-kzyfejcv). A cut body is checked on
  # the lines before the cut: a User-agent line past it could still join
  # the last group (stacking the token, or making a token-only group
  # mixed), and rules past it are unread, which the info says.
  found <- ai_training_diagnostics(stack_groups, parsed, views,
                                   truncated = body_truncated)
  if (nrow(found) > 0L) {
    add_chunk(
      found$line, found$severity, found$code, found$directive,
      vapply(raw_lines[found$line], render_validation_line, "",
             USE.NAMES = FALSE),
      paste0(found$message, nul_reading)
    )
  }
  # A User-agent line Google joins to the open group across a directive, or
  # across blank and comment lines only (ROBO-xepnhfgs).
  found <- joined_found
  joined_lines <- found$line
  if (nrow(found) > 0L) {
    add_chunk(
      found$line, found$severity, found$code, found$directive,
      vapply(raw_lines[found$line], render_validation_line, "",
             USE.NAMES = FALSE),
      paste0(found$message, nul_reading)
    )
  }
  # A named group drops the `*` rules for its crawlers (ROBO-gfjotdrr). On
  # a cut body a group's rules may lie past the cut, so it is skipped. Its
  # rows are added below; its lines are known here for the repeat check.
  # Every check a cut body skips asks cut_runs() (validation_cut_skips).
  # Claude-User reads a body that is not valid UTF-8 otherwise than these
  # checks do, so its statements are left out there (`claude_user`, above).
  bing_follows <- if (!is.null(bing_views)) bing_crawler_follows(bing_views)
  inheritance <- if (cut_runs("wildcard_disallows_not_inherited",
                              body_truncated)) {
    wildcard_inheritance_diagnostics(
      groups, claude_user = claude_user,
      obeyed = if (!is.null(bing_follows)) {
        bing_yandex_rule_lines(bytes, bing_follows)
      }
    )
  } else {
    list()
  }
  inheritance_owned <- attr(inheritance, "owned")
  if (is.null(inheritance_owned)) {
    inheritance_owned <- unlist(lapply(inheritance, `[[`, "owned"))
  }
  # A crawler named again in a later group (ROBO-vnhirero); a line a join,
  # cut, hidden-directive or inheritance report owns is skipped (one line,
  # one report).
  owned_lines <- c(joined_lines, agents$line[agents$cut | agents$hidden],
                   inheritance_owned)
  found <- repeated_group_diagnostics(groups, skip = owned_lines,
                                      claude_user = claude_user,
                                      has_bom = has_bom,
                                      bing_follows = bing_follows,
                                      views = views)
  if (nrow(found) > 0L) {
    add_chunk(
      found$line, found$severity, found$code, found$directive,
      vapply(raw_lines[found$line], render_validation_line, "",
             USE.NAMES = FALSE),
      paste0(found$message, nul_reading)
    )
  }
  # A name repeated within one group (ROBO-wnuttuit), skipping the same lines.
  found <- user_agent_duplicate_in_group_diagnostics(groups,
                                                     skip = owned_lines,
                                                     claude_user = claude_user,
                                                     has_bom = has_bom,
                                                     views = views)
  if (nrow(found) > 0L) {
    add_chunk(
      found$line, found$severity, found$code, found$directive,
      vapply(raw_lines[found$line], render_validation_line, "",
             USE.NAMES = FALSE),
      paste0(found$message, nul_reading)
    )
  }
  # Separate groups with the same rules as written, which could share one
  # group (ROBO-rdxgnqhw). A line past a cut could still join a group, so a
  # cut body is skipped. A joined or cut User-agent line, and a line a NUL
  # cuts on Google's reading only, keep their group out. The rules as
  # written are read here once; the trailing-slash checks below reuse them.
  # These lines are Google's, and Google and the package's Bing and Yandex
  # backends all end a line at a lone CR too (robotstxtbing 0.2.0,
  # robotstxtyandex 0.3.0; ROBO-gwmdrbrv), so a body with CR line ends
  # runs. The whole check is skipped for a body over 512,000 bytes, the
  # engine window: the
  # package's `yandex` ruleset reads a fetched file over 512,000 bytes as
  # allow-all (ROBO-wjgpdpcv; Yandex documents 500 KB,
  # design/engine-profiles.md section 7, [documented]), and Google reads only
  # the first 512,000 bytes, so a group moved across that limit changes its
  # rules.
  # A User-agent line whose value holds a second directive key is cut, or
  # makes its group a `*` group, so its group is out already (ROBO-bkzqgvai).
  # `written` is read on a cut body too, so no check that reads it can see
  # the per-line `written` of the rule-value loop above.
  rule_line <- groups$rules$line
  written <- slash_written_rules(
    raw_lines[rule_line], rule_line,
    parsed$missing_colon[match(rule_line, parsed$line)], groups$rules$empty
  )
  if (cut_runs("user_agent_groups_same_rules", body_truncated)) {
    found <- if (stored_size > 512000L) {
      ai_training_rows()
    } else {
      same_rules_group_diagnostics(
        groups, parsed, written, raw_lines,
        skip = c(joined_lines, agents$line[agents$cut], nul_lines[nul_active])
      )
    }
    if (nrow(found) > 0L) {
      add_chunk(
        found$line, found$severity, found$code, found$directive,
        vapply(raw_lines[found$line], render_validation_line, "",
               USE.NAMES = FALSE),
        paste0(found$message, nul_reading)
      )
    }
  }
  # An empty Disallow and a full block one crawler follows: Google and Bing
  # block, Yandex allows (ROBO-vnhirero). A cut body is skipped: lines past
  # the cut could add an Allow.
  if (cut_runs("empty_disallow_with_full_block", body_truncated)) {
    found <- empty_disallow_full_block_diagnostics(
      groups, bing_follows = bing_follows, views = views
    )
    if (nrow(found) > 0L) {
      add_chunk(
        found$line, "warning", "empty_disallow_with_full_block", "disallow",
        vapply(raw_lines[found$line], render_validation_line, "",
               USE.NAMES = FALSE),
        paste0(found$message, nul_reading)
      )
    }
  }
  for (found in inheritance) {
    add_diagnostic(
      found$line, found$severity, found$code, "user-agent",
      paste0(found$message, nul_reading)
    )
  }
  # Groups an AI reader does not obey, and a vendor's tokens named in part
  # (ROBO-frmysrfv). A line past a cut could name the missing token, so a
  # cut body is skipped; the three codes come from one pass.
  if (cut_runs("named_group_not_obeyed", body_truncated) &&
        cut_runs("wildcard_group_not_obeyed", body_truncated) &&
        cut_runs("agent_family_partial", body_truncated)) {
    found <- ai_reader_group_diagnostics(groups, read = agent_read)
    if (nrow(found) > 0L) {
      add_chunk(
        found$line, found$severity, found$code, found$directive,
        vapply(raw_lines[found$line], render_validation_line, "",
               USE.NAMES = FALSE),
        paste0(found$message, nul_reading)
      )
    }
  }
  # A Disallow query holding `/`, which Claude-User reads as `%2F`
  # (ROBO-zhoqyxnx). A line past a cut could name Claude-User and take its
  # rules from `*`, so a cut body is skipped. A rule line past Google's
  # 512,000 bytes does not count, nor a Disallow an identical Allow ties.
  # The row is Claude-User's alone, so a body Claude-User reads decoded
  # draws none (claude_reads_bytes()).
  if (cut_runs("query_slash_encoded", body_truncated) && claude_user) {
    rule_read <- if (stored_size > 512000L) {
      validation_line_last_byte(bytes, groups$rules$line) <= 512000L
    } else {
      rep(TRUE, nrow(groups$rules))
    }
    found <- query_slash_diagnostics(
      groups, read = agent_read, rule_read = rule_read,
      skip = vapply(tied_canonical, `[[`, integer(1L), "line")
    )
    if (nrow(found) > 0L) {
      add_chunk(
        found$line, found$severity, found$code, found$directive,
        vapply(raw_lines[found$line], render_validation_line, "",
               USE.NAMES = FALSE),
        paste0(found$message, nul_reading)
      )
    }
  }
  # A Disallow an identical Allow ties never applies (ROBO-fdhmlvwm).
  # Lines past a cut can only add Allows or groups, which cannot revive
  # it, so a cut body is checked too. `tied` was found before the directive
  # loop, which reads it (ROBO-xekipkgh).
  for (found in tied) {
    if (prefix_stated[[found$line]]) {
      next
    }
    add_diagnostic(
      found$line, "warning", "disallow_tied_by_allow", "disallow",
      paste0(found$message, nul_reading)
    )
  }
  # A rule an earlier identical rule already gives the same crawlers has
  # no effect (ROBO-xexjgecr). Lines past a cut cannot give it one, so a
  # cut body is checked too.
  # Its rows go in as one frame: a file can repeat thousands of rules.
  # A lower-case-escape twin's own row reports it (ROBO-nvzzjubl), so it
  # is left out here, as a duplicate and as the earlier line one names.
  # `duplicates` was found before the directive loop, which reads it.
  found <- duplicates
  if (nrow(found) > 0L) {
    add_chunk(
      found$line, "info", "duplicate_rule", found$type,
      vapply(raw_lines[found$line], render_validation_line, "",
             USE.NAMES = FALSE),
      paste0(found$message, nul_reading)
    )
  }
  # A query-parameter rule that misses the parameter in a later position
  # (ROBO-fuhcwaom). An `&` twin past a cut could silence it, so a cut body
  # is skipped; a lower-case-escape twin is left out, as above.
  # A twin cut by a NUL is Google's reading only: the package's Bing and
  # Yandex matchers read another rule, which still misses the URL, so it
  # silences nothing.
  if (cut_runs("rule_query_parameter_position", body_truncated)) {
    nul_rules <- groups$rules$line[nul_counts[groups$rules$line] > 0L &
                                     !groups$rules$empty]
    nul_cut <- nul_rules[vapply(raw_lines[nul_rules], rule_cut_by_nul,
                                logical(1L))]
    found <- query_parameter_position_diagnostics(
      groups, skip = which(!is.na(escape_twin)), nul_cut = nul_cut
    )
    if (nrow(found) > 0L) {
      add_chunk(
        found$line, "info", "rule_query_parameter_position", found$type,
        vapply(raw_lines[found$line], render_validation_line, "",
               USE.NAMES = FALSE),
        paste0(found$message, nul_reading)
      )
    }
  }
  # Disallows whose pattern holds a query delimiter: robots.txt controls
  # crawling, not indexing (ROBO-jnnnkyat). One note for the file. A cut
  # body is checked too, on the bytes read: a line past the cut that would
  # tie a Disallow is not seen.
  found <- query_index_note_diagnostics(
    groups, skip = c(which(!is.na(escape_twin)),
                     vapply(tied, `[[`, integer(1L), "line"))
  )
  if (nrow(found) > 0L) {
    add_diagnostic(
      found$line, "info", "rule_query_crawl_not_index", "disallow",
      paste0(found$message, nul_reading)
    )
  }
  # Allow and Disallow patterns led by `*`, outside RFC 9309's path-pattern
  # grammar (ROBO-ktmnbirm). One note for the file. Each line is read on its
  # own, so a cut body is checked too, on the lines read. It takes no NUL
  # sentence: whether it fires never depends on a NUL (a value led by `*`
  # before a NUL is led by `*` on every reading), and the value it quotes
  # is Google's, cut at the NUL.
  found <- star_led_pattern_diagnostics(groups)
  if (nrow(found) > 0L) {
    add_diagnostic(found$line, "info", "rule_star_led_pattern",
                   found$directive, found$message)
  }
  # An Allow and a Disallow that Google and Bing rank one way and Yandex the
  # other, by how they count `*` and a final `$` (ROBO-uhmkmzfw). A later
  # rule could decide the path instead, so a cut body is skipped. The
  # message names each reader's answer, so it takes no NUL sentence.
  if (cut_runs("rule_wildcard_length_split", body_truncated)) {
    found <- rule_length_split_diagnostics(
      bytes, groups, function() rule_readings(bytes, parsed, groups, views),
      budget = budget
    )
    if (nrow(found) > 0L) {
      add_chunk(
        found$line, "warning", "rule_wildcard_length_split", "disallow",
        vapply(raw_lines[found$line], render_validation_line, "",
               USE.NAMES = FALSE),
        found$message
      )
    }
    if (!is.null(attr(found, "stopped"))) {
      add_diagnostic(
        NA_integer_, "info", "rule_check_stopped", NA_character_,
        slash_stop_message("length_split", attr(found, "stopped"))
      )
    }
  }
  # A literal `P` and `P/` of one type for the same crawlers (ROBO-roypaoox).
  # Later lines cannot undo a pair, so a cut body is checked too.
  found <- slash_pair_diagnostics(groups, budget = budget)
  if (nrow(found) > 0L) {
    add_chunk(
      found$line, "info", "rule_slash_pair", found$directive,
      vapply(raw_lines[found$line], render_validation_line, "",
             USE.NAMES = FALSE),
      paste0(found$message, nul_reading)
    )
  }
  # A check that stopped at its work budget says so, once, for the file.
  if (!is.null(attr(found, "stopped"))) {
    add_diagnostic(
      NA_integer_, "info", "rule_check_stopped", NA_character_,
      slash_stop_message("pair", attr(found, "stopped"))
    )
  }
  # A crawler decides the bare URL `P` and the slash URL `P/` of a literal
  # rule differently (ROBO-roypaoox). A later Allow could change a decision,
  # so a cut body is skipped. `written` is the rules as written, read above.
  if (cut_runs("rule_slash_split", body_truncated)) {
    found <- slash_split_diagnostics(groups, written = written,
                                     budget = budget,
                                     claude_user = claude_user)
    # A warning where a group naming Claude-User drops a Disallow for it
    # (ROBO-frmysrfv, slash_claude_user()); not on a body Claude-User reads
    # decoded (claude_reads_bytes()).
    if (nrow(found) > 0L) {
      add_chunk(
        found$line, found$severity, "rule_slash_split", found$directive,
        vapply(raw_lines[found$line], render_validation_line, "",
               USE.NAMES = FALSE),
        paste0(found$message, nul_reading)
      )
    }
    if (!is.null(attr(found, "stopped"))) {
      add_diagnostic(
        NA_integer_, "info", "rule_check_stopped", NA_character_,
        slash_stop_message("split", attr(found, "stopped"))
      )
    }
  }
  # A `$`-anchored Disallow that the same path with a query added escapes
  # (ROBO-nzcvlsvk). A later Disallow could block the witness, so a cut
  # body is skipped too. A rule a NUL cuts is read as Google cuts it, and its
  # row names no line to add (ROBO-yhkaugan).
  if (cut_runs("rule_end_anchor_query", body_truncated)) {
    nul_rules <- groups$rules$line[nul_counts[groups$rules$line] > 0L &
                                     !groups$rules$empty]
    nul_cut <- nul_rules[vapply(raw_lines[nul_rules], rule_cut_by_nul,
                                logical(1L))]
    found <- end_anchor_diagnostics(groups, written = written,
                                    budget = budget, nul_cut = nul_cut)
    if (nrow(found) > 0L) {
      add_chunk(
        found$line, "info", "rule_end_anchor_query", found$directive,
        vapply(raw_lines[found$line], render_validation_line, "",
               USE.NAMES = FALSE),
        paste0(found$message, nul_reading)
      )
    }
    if (!is.null(attr(found, "stopped"))) {
      add_diagnostic(
        NA_integer_, "info", "rule_check_stopped", NA_character_,
        slash_stop_message("end_anchor", attr(found, "stopped"))
      )
    }
  }
  # A `?name=` Disallow that the same parameter written without a value
  # escapes (ROBO-aswiwvuu). A later Disallow could block the witness, so a
  # cut body is skipped too; a lower-case-escape twin is left out. A rule a
  # NUL cuts is read as Google cuts it, from the groups; `written` is
  # passed for parity with end_anchor_diagnostics().
  if (cut_runs("rule_query_parameter_valueless", body_truncated)) {
    found <- query_valueless_diagnostics(
      groups, written = written, skip = which(!is.na(escape_twin)),
      budget = budget
    )
    if (nrow(found) > 0L) {
      add_chunk(
        found$line, "info", "rule_query_parameter_valueless",
        found$directive,
        vapply(raw_lines[found$line], render_validation_line, "",
               USE.NAMES = FALSE),
        paste0(found$message, nul_reading)
      )
    }
    if (!is.null(attr(found, "stopped"))) {
      add_diagnostic(
        NA_integer_, "info", "rule_check_stopped", NA_character_,
        slash_stop_message("query_valueless", attr(found, "stopped"))
      )
    }
  }
  # An Allow led by `*` or `/*` that names a path and so also matches
  # inside a query, reopening a URL a Disallow blocks (ROBO-micbpqbc). A
  # later rule could decide the witness, so a cut body is skipped too.
  if (cut_runs("allow_reopens_through_query", body_truncated)) {
    found <- allow_reopens_diagnostics(groups, written = written,
                                       budget = budget)
    if (nrow(found) > 0L) {
      add_chunk(
        found$line, "warning", "allow_reopens_through_query", found$directive,
        vapply(raw_lines[found$line], render_validation_line, "",
               USE.NAMES = FALSE),
        paste0(found$message, nul_reading)
      )
    }
    if (!is.null(attr(found, "stopped"))) {
      add_diagnostic(
        NA_integer_, "info", "rule_check_stopped", NA_character_,
        slash_stop_message("allow_reopen", attr(found, "stopped"))
      )
    }
  }
  # A Disallow that blocks a file type a page may load to show its
  # content (ROBO-dwywkpes). A later rule could decide the witness, so a
  # cut body is skipped too.
  if (cut_runs("rule_render_resource_blocked", body_truncated)) {
    found <- render_resource_diagnostics(groups, written = written,
                                         budget = budget)
    if (nrow(found) > 0L) {
      add_chunk(
        found$line, "info", "rule_render_resource_blocked", found$directive,
        vapply(raw_lines[found$line], render_validation_line, "",
               USE.NAMES = FALSE),
        paste0(found$message, nul_reading)
      )
    }
    if (!is.null(attr(found, "stopped"))) {
      add_diagnostic(
        NA_integer_, "info", "rule_check_stopped", NA_character_,
        slash_stop_message("render_resource", attr(found, "stopped"))
      )
    }
  }
  # A literal rule whose path the same crawlers' rules also list as a
  # sibling it matches, with the same type (ROBO-otomgbge). A later rule
  # could decide the sibling's path, so a cut body is skipped too.
  if (cut_runs("rule_prefix_sibling", body_truncated)) {
    found <- prefix_sibling_diagnostics(groups, written = written,
                                        budget = budget)
    if (nrow(found) > 0L) {
      add_chunk(
        found$line, "info", "rule_prefix_sibling", found$directive,
        vapply(raw_lines[found$line], render_validation_line, "",
               USE.NAMES = FALSE),
        paste0(found$message, nul_reading)
      )
    }
    if (!is.null(attr(found, "stopped"))) {
      add_diagnostic(
        NA_integer_, "info", "rule_check_stopped", NA_character_,
        slash_stop_message("prefix_sibling", attr(found, "stopped"))
      )
    }
  }

  # A file with no Allow or Disallow line restricts nothing (RFC 9309
  # section 2.2.1), so a missing User-agent is an error only when rules need
  # one (ROBO-vxrzcqpe). An empty or typo'd rule line still counts. A cut
  # body is not called rule-free: its rules may lie past the cut.
  rule_count <- sum(parsed$type %in% c("allow", "disallow"))
  if (nonempty_user_agents == 0L && rule_count > 0L) {
    add_diagnostic(
      NA_integer_, "error", "missing_user_agent", "user-agent",
      "Document has no non-empty User-agent directive."
    )
  }
  # A body that is HTML, XML or JSON in place of a robots.txt gets one
  # document-level warning (ROBO-ccfsanhq, ROBO-mgtngbpm), chosen by
  # body_kind_advisory() from the fetch row's sniffer (ROBO-nhuirvrd), read on
  # the stored bytes, so a page cut mid-line is still seen, and on the
  # validated bytes, so a NUL or invalid UTF-8 in the partial line a cut drops
  # does not hide it (ROBO-qquftxcx). Where the validated bytes hold the NUL
  # or mostly invalid UTF-8, the flag is "binary", and nul_byte or
  # invalid_utf8 reports it instead. An XML or JSON body keeps its per-line
  # rows. An HTML body gets a row for each line a reader acts on, since a real
  # rule inside it is still enforced, and, unless `per_line`, loses the rows
  # of the lines that set no rule for any reader (ROBO-xwldycai,
  # html_body_kept() below).
  body_kind <- body_kind_advisory(body_read_kind(stored_bytes),
                                  body_read_kind(bytes))
  if (identical(body_kind, "html")) {
    sitemap_bad <- vapply(sitemap_found, function(found) {
      any(found$code %in% c("invalid_sitemap_url",
                            "unsupported_sitemap_scheme"))
    }, logical(1L))
    html_active <- html_active_lines(
      bytes, parsed, groups,
      parsed$line[setdiff(is_sitemap, which(sitemap_bad))], stored_size,
      cut = body_truncated, http_status = http_status
    )
    html_lines <- as.integer(rownames(html_active))
    html_other <- setdiff(parsed$line[active], html_lines)
    add_diagnostic(
      NA_integer_, "warning", "html_body", NA_character_,
      html_body_message(length(html_lines), length(html_other))
    )
    if (length(html_lines) > 0L) {
      add_chunk(
        html_lines, "warning", "html_body_active_line",
        apply(html_active, 1L, function(read) read[!is.na(read)][[1L]]),
        vapply(raw_lines[html_lines], render_validation_line, "",
               USE.NAMES = FALSE),
        html_active_messages(html_active)
      )
    }
  } else if (!is.na(body_kind)) {
    add_diagnostic(
      NA_integer_, "warning", paste0(body_kind, "_body"), NA_character_,
      body_kind_messages[[body_kind]]
    )
  }
  # A UTF-16 or UTF-32 body (ROBO-cvpkzckn) gets one document-level warning,
  # from a byte-order mark or, without one, from the byte pattern of ASCII
  # text in that encoding; the stored bytes are read, so a body cut mid
  # code unit keeps its mark; the UTF-8 mark is read there too, so a cut
  # before the first LF keeps it, while has_bom describes the validated
  # lines. `encoding` still says only whether the bytes are valid UTF-8. The
  # signature describes a raw or fetched body; character input is text the
  # caller already decoded, so it is not identified.
  wide <- if (raw_input) {
    validation_encoding_signature(stored_bytes, cut = body_truncated)
  }
  if (!is.null(wide)) {
    add_diagnostic(
      NA_integer_, "warning", "utf16_or_utf32_encoding", NA_character_,
      validation_encoding_signature_message(wide)
    )
  }
  encoding_signature <- NA_character_
  encoding_signature_basis <- NA_character_
  if (!is.null(wide)) {
    encoding_signature <- wide$signature
    encoding_signature_basis <- wide$basis
  } else if (raw_input && length(stored_bytes) >= 3L &&
               identical(stored_bytes[1:3], validation_bom)) {
    encoding_signature <- "utf-8-bom"
    encoding_signature_basis <- "bom"
  }
  # The parser and Google's matcher both end a line at its first NUL
  # (ROBO-pvqrfvol), so rules that appear only once the NULs are removed, as
  # in UTF-16 text, are hidden from both; they are reported instead of
  # no_rules (ROBO-igrkabdb), since the file's author most likely meant them.
  # Rules read before a cut are real, so a cut body is checked too. When the
  # parser reads rules of its own, the NUL-free read is reported only for the
  # grouped rules it adds: a grouped rule on a line the parser does not read
  # as one, or in a group the NUL changes (ROBO-ctdkqawi). A rule before the
  # first User-agent is in no group and is not counted; nor is a value the
  # NUL only shortens, which keeps its rule and group. That read is built
  # line by line, each line NUL-free and ended by LF, so its line N is raw
  # line N: a NUL dropped from the whole body would turn `\r\0\n` into one
  # CRLF and move every later line up by one.
  nul_free_rules <- 0L
  hidden_rules <- 0L
  if (length(nul_lines) > 0L) {
    if (rule_count == 0L) {
      nul_free_parsed <- robotstxtr_validation_parse_(nul_free_bytes(bytes))
      nul_free_rules <- sum(nul_free_parsed$type %in% c("allow", "disallow"))
    } else {
      nul_free_text <- unlist(lapply(nul_free_lines, function(line_bytes) {
        c(line_bytes, as.raw(0x0a))
      }), use.names = FALSE)
      nul_free_parsed <- as.data.frame(
        robotstxtr_validation_parse_(nul_free_text),
        stringsAsFactors = FALSE
      )
      nul_free_parsed <- nul_free_parsed[nul_free_parsed$line <= line_count, ,
                                         drop = FALSE]
      hidden_rules <- sum(!validation_rule_keys(nul_free_parsed) %in%
                            validation_rule_keys(parsed))
    }
  }
  if (hidden_rules > 0L) {
    add_diagnostic(
      NA_integer_, "warning", "rules_after_nul_removal", NA_character_,
      sprintf(
        paste0(
          "The NUL bytes hide %d Allow or Disallow rule(s) or move them to ",
          "another group: Google's matcher ends each line at its first NUL; ",
          "remove the NUL bytes."
        ),
        hidden_rules
      )
    )
  } else if (nul_free_rules > 0L) {
    add_diagnostic(
      NA_integer_, "warning", "rules_after_nul_removal", NA_character_,
      sprintf(
        paste0(
          "The NUL bytes hide %d Allow or Disallow rule(s): Google's matcher ",
          "ends each line at its first NUL and never reads them; if this is ",
          "a UTF-16 file, re-save it as UTF-8 (RFC 9309 section 2.3)."
        ),
        nul_free_rules
      )
    )
  } else if (rule_count == 0L && cut_runs("no_rules", body_truncated)) {
    add_diagnostic(
      NA_integer_, "info", "no_rules", NA_character_,
      paste0("Document has no Allow or Disallow rules, so it places no ",
             "restrictions on crawling.")
    )
  }
  for (row in validation_acquisition_rows(bytes, max_bytes, body_truncated,
                                          fetch_outcome, http_status,
                                          redirects)) {
    add_diagnostic(NA_integer_, row$severity, row$code, NA_character_,
                   row$message)
  }

  diagnostic_frame <- if (diag_env$n_chunks == 0L) {
    empty_validation_diagnostics()
  } else {
    chunks <- mget(as.character(seq_len(diag_env$n_chunks)), envir = diag_env)
    chunk_column <- function(name) {
      unlist(lapply(chunks, `[[`, name), use.names = FALSE)
    }
    validation_diagnostic(
      source_id, chunk_column("line"), chunk_column("severity"),
      chunk_column("code"), chunk_column("directive"),
      chunk_column("raw_text"), chunk_column("message")
    )
  }
  if (!per_line) {
    if (identical(body_kind, "html")) {
      kept <- html_body_kept(diagnostic_frame, html_lines)
      if (!all(kept)) {
        left_out <- sum(!diagnostic_frame$line[!kept] %in% html_other)
        diagnostic_frame$message[diagnostic_frame$code == "html_body"] <-
          html_body_message(length(html_lines), length(html_other), left_out)
      }
      diagnostic_frame <- diagnostic_frame[kept, , drop = FALSE]
      rownames(diagnostic_frame) <- NULL
    }
    diagnostic_frame <- summarize_bulk_rows(diagnostic_frame, advisory_found,
                                            advisory_note)
  }
  core_recognized <- parsed$has_directive & parsed$type != "unknown"
  recognized <- sum(core_recognized) + sum(unsupported)
  unknown <- sum(parsed$has_directive & parsed$type == "unknown" & !unsupported)
  final_newline <- length(bytes) > 0L &&
    bytes[[length(bytes)]] %in% as.raw(c(0x0a, 0x0d))
  if (body_truncated) {
    final_newline <- NA
  }

  document <- data.frame(
    source_id = source_id,
    source_type = source_type,
    robots_url = robots_url,
    effective_url = effective_url,
    http_status = as.integer(http_status),
    fetch_outcome = fetch_outcome,
    validation_status = validation_status(diagnostic_frame),
    profile = robots_validation_profile,
    byte_size = as.integer(stored_size),
    line_count = as.integer(line_count),
    active_line_count = as.integer(sum(active)),
    recognized_directives = as.integer(recognized),
    unknown_directives = as.integer(unknown),
    malformed_lines = as.integer(sum(malformed)),
    user_agent_directives = as.integer(sum(parsed$type == "user-agent")),
    allow_directives = as.integer(sum(parsed$type == "allow")),
    disallow_directives = as.integer(sum(parsed$type == "disallow")),
    sitemap_directives = as.integer(sum(parsed$type == "sitemap")),
    unsupported_directives = as.integer(sum(unsupported)),
    encoding = encoding,
    encoding_signature = encoding_signature,
    encoding_signature_basis = encoding_signature_basis,
    has_bom = has_bom,
    nul_byte_count = as.integer(sum(nul_counts)),
    final_newline = final_newline,
    max_bytes = as.integer(max_bytes),
    body_truncated = body_truncated,
    limit_exceeded = body_truncated,
    diagnostic_count = as.integer(nrow(diagnostic_frame)),
    warning_count = as.integer(sum(diagnostic_frame$severity == "warning")),
    error_count = as.integer(sum(diagnostic_frame$severity == "error")),
    stringsAsFactors = FALSE
  )
  list(document = document, diagnostics = diagnostic_frame)
}

# The most rows one code and severity gives in a document before one summary
# row stands for them (ROBO-nvifltak). Ten, because a typical robots.txt, read
# over a private corpus of live files, never reaches it and so keeps a row per
# finding, while a file with hundreds or thousands of findings still gives no
# more than a few dozen rows.
validation_bulk_rows <- 10L

# The default view of a document's rows: where a code and severity has more
# than validation_bulk_rows rows, the row of its first line stands for all of
# them, in the place of the first one, and its message says how many lines
# there are, the first five, how to get the rest, and that line's own message.
# Where the messages are not all the same text, it says they can differ: it
# does not pick out which others matter, since a code can word a finding in
# many ways and quoting each one made the row as long as the file.
# Several rows can sit on one line (wildcard_disallows_not_inherited gives one
# per set of lost rules), so the message counts findings and lines apart where
# the two differ.
# Severities are never merged, so the status is that of the per-line rows. A
# row about the whole document has no line and is never summarized: each
# rule_check_stopped row names another check.
#
# `found` counts the findings per Unicode advisory code, those past
# validation_unicode_advisory_cap included, which have no row; `note`, or
# NULL, is the text about that cap at the end of the last advisory row.
summarize_bulk_rows <- function(rows, found = integer(), note = NULL) {
  at <- which(!is.na(rows$line))
  bulk <- split(at, paste(rows$code[at], rows$severity[at]))
  bulk <- bulk[lengths(bulk) > validation_bulk_rows]
  if (length(bulk) == 0L) {
    return(rows)
  }
  keep <- rep(TRUE, nrow(rows))
  for (members in bulk) {
    lines <- sort(unique(rows$line[members]))
    first <- members[[match(lines[[1L]], rows$line[members])]]
    code <- rows$code[[first]]
    # An advisory code has at most one finding a line, so each finding past
    # the cap is on a line of its own.
    total <- max(length(members), found[code], na.rm = TRUE)
    on <- length(lines) + total - length(members)
    shown <- utils::head(lines, 5L)
    message <- paste0(
      "Found ", if (total > on) sprintf("%d times ", total),
      "on ", on, if (on == 1L) " line: " else " lines: ",
      joined_and(as.character(shown), on - length(shown)), ". ",
      "Use `per_line = TRUE` for a row for each ",
      if (total > length(members)) {
        sprintf("of the first %d. ", length(members))
      } else {
        "finding. "
      },
      if (length(unique(rows$message[members])) > 1L) {
        "Their messages can say different things; the one for line "
      } else {
        "The message for line "
      },
      lines[[1L]], ": ", rows$message[[first]],
      if (!is.null(note) && any(endsWith(rows$message[members], note))) note
    )
    place <- members[[1L]]
    rows[place, ] <- rows[first, ]
    rows$message[[place]] <- message
    keep[members[-1L]] <- FALSE
  }
  rows <- rows[keep, , drop = FALSE]
  rownames(rows) <- NULL
  rows
}

# The checks a body cut at max_bytes skips (ROBO-mgwiemtw), keyed by the
# code each reports, in the order validate_document_bytes() runs them, with
# what each looks for in the words the body_truncated row names it by. Lines
# past the cut could add rules or User-agent lines that change what these
# checks find, so they are not run; their rule_check_stopped rows go with
# them. The wildcard entry stands for all three wildcard inheritance codes.
# Every guard asks cut_runs() with its code, and
# test-cut-skips-mgwiemtw.R walks validate_document_bytes() for a guard that
# reads body_truncated without it. A new check skipped on a cut body adds
# its code here.
validation_cut_skips <- c(
  wildcard_disallows_not_inherited =
    "`User-agent: *` rules a named group does not inherit",
  user_agent_groups_same_rules = "groups that could share one set of rules",
  empty_disallow_with_full_block = "an empty Disallow beside a full block",
  named_group_not_obeyed = "a named group its crawler does not obey",
  wildcard_group_not_obeyed = "a `User-agent: *` group a crawler ignores",
  agent_family_partial = "a vendor's robots.txt tokens named in part",
  query_slash_encoded =
    "a Disallow whose query holds a `/` Claude-User reads as `%2F`",
  rule_query_parameter_position =
    "a query parameter rule that misses the parameter in a later position",
  rule_wildcard_length_split =
    "an Allow and a Disallow that readers rank apart by how they count `*`",
  rule_slash_split =
    "a path whose bare and slash forms get different decisions",
  rule_end_anchor_query =
    "a `$` rule that the same path with a query added gets past",
  rule_query_parameter_valueless =
    "a query parameter rule that the parameter without a value gets past",
  allow_reopens_through_query =
    "an Allow that reopens a blocked path through a query",
  rule_render_resource_blocked =
    "a Disallow that blocks page resources such as scripts or styles",
  rule_prefix_sibling =
    "a rule that also matches a longer path listed separately",
  no_rules = "the note that the file has no rules"
)

# TRUE when the check that reports `code`, a validation_cut_skips name,
# runs: on every body but one cut at max_bytes. A code missing from the
# registry is an error, so a guard cannot skip a check the row leaves out.
cut_runs <- function(code, body_truncated) {
  stopifnot(code %in% names(validation_cut_skips))
  !body_truncated
}

# The sentence of the body_truncated row that names the skipped checks.
cut_skips_sentence <- function() {
  paste0(
    "Lines past the cut could change what these checks find, so they were ",
    "not run: ", paste(validation_cut_skips, collapse = "; "), "."
  )
}

# The document rows about how the body was acquired, as a list of
# list(severity, code, message), drawn whatever the body holds, a compressed
# one included (ROBO-rozvglkd).
# A 2xx body cut at max_bytes (ROBO-ldpahknv) says so. A fetched 2xx other
# than 200 keeps its body, which is validated as a 200's is; the code says
# how each ruleset reads the status (ROBO-yvhqvthd). A 206 never comes here
# fetched: classify_status() gives it partial_response with no body.
# http_status_category_v1() still counts 206 as 2xx other, and a missing
# status is protocol_error, so the category test drops that too. `read` is
# FALSE for a compressed body, whose bytes were not validated as lines.
validation_acquisition_rows <- function(bytes, max_bytes, body_truncated,
                                        fetch_outcome, http_status,
                                        redirects = 0L,
                                        read = TRUE) {
  rows <- list()
  if (body_truncated) {
    message <- if (read) {
      paste(
        sprintf(
          paste0(
            "Decoded body exceeded max_bytes (%d); only its first %d bytes ",
            "up to the last complete line were read."
          ),
          as.integer(max_bytes), length(bytes)
        ),
        cut_skips_sentence()
      )
    } else {
      sprintf(
        paste0(
          "Body exceeded max_bytes (%d); it was cut at the size limit and ",
          "was not read as rules by the validator."
        ),
        as.integer(max_bytes)
      )
    }
    rows[[length(rows) + 1L]] <- list(
      severity = "warning", code = "body_truncated", message = message
    )
  }
  other_2xx <- identical(fetch_outcome, "fetched") &&
    identical(http_status_category_v1(http_status), "status_other_2xx")
  if (other_2xx) {
    rows[[length(rows) + 1L]] <- list(
      severity = "info", code = "acquisition_http_other_2xx",
      message = paste(
        paste0("HTTP ", http_status, ": ",
               status_engine_readings("status_other_2xx", redirects), "."),
        "See robots_engine_contract_v1()."
      )
    )
  }
  rows
}

# --- Compressed bodies (ROBO-rozvglkd) ---------------------------------------

# The signatures a compressed body opens with: gzip (RFC 1952) and Zstandard
# (RFC 8878) here, zlib (RFC 1950) below.
compressed_body_magic <- list(
  gzip = as.raw(c(0x1f, 0x8b)),
  zstd = as.raw(c(0x28, 0xb5, 0x2f, 0xfd))
)

# A zlib header is CMF 0x78 (deflate, 32 KiB window) and one of these FLG
# bytes, one per compression level. Each makes CMF * 256 + FLG a multiple of
# 31, the header checksum, so matching the list checks the checksum.
compressed_body_zlib_flags <- as.raw(c(0x01, 0x5e, 0x9c, 0xda))

compressed_body_labels <- c(
  gzip = "gzip",
  zlib = "zlib (deflate)",
  zstd = "Zstandard (zstd)"
)

# The compression format a body's first bytes name ("gzip", "zlib" or
# "zstd"), or NULL. The gzip and zstd signatures hold a byte that cannot
# start well-formed UTF-8; a zlib header can (`x^`, `x\x01`), so it counts
# only when its head window is not well-formed UTF-8. `bytes` are the stored
# bytes, before a cut drops its partial line, so a body cut to its header is
# still read; `cut` says the body ends at max_bytes, where a character may be
# split. An out-of-range raw index reads 00, which no signature holds, so a
# body shorter than a signature never matches it.
compressed_body_signature <- function(bytes, cut = FALSE) {
  for (name in names(compressed_body_magic)) {
    magic <- compressed_body_magic[[name]]
    if (identical(bytes[seq_along(magic)], magic)) {
      return(name)
    }
  }
  if (length(bytes) >= 2L && bytes[[1L]] == as.raw(0x78) &&
        bytes[[2L]] %in% compressed_body_zlib_flags &&
        (compressed_body_stored_block(bytes) ||
           !compressed_body_text(bytes, cut))) {
    return("zlib")
  }
  NULL
}

# TRUE when a zlib header with FLG 0x01 opens a stored deflate block (BTYPE
# 00, as level 0 writes) whose NLEN is the ones' complement of its LEN (RFC
# 1951 section 3.2.4). Those four bytes can happen to be well-formed UTF-8,
# so the head window alone would read such a stream as text.
compressed_body_stored_block <- function(bytes) {
  length(bytes) >= 7L && bytes[[2L]] == as.raw(0x01) &&
    bitwAnd(as.integer(bytes[[3L]]), 6L) == 0L &&
    identical(bytes[6:7], xor(bytes[4:5], as.raw(c(0xff, 0xff))))
}

# The bytes after a zlib CMF byte that compressed_body_text() reads: the FLG
# byte and the 16 after it.
compressed_body_zlib_window <- 17L

# TRUE when the zlib head window (bytes 2 to 18) is well-formed UTF-8, so the
# body reads as text. Only the window counts: a Latin-1 robots.txt that starts
# `x^` and holds one byte of 0x80 or above in a later line is text, not zlib.
# Base R cannot settle it by inflating a prefix: memDecompress() errors on
# any stream that does not end, and gzcon() reads no zlib header. Deflate
# output is close to random bytes, so 16 of them are well-formed UTF-8 only
# by rare chance. A window that ends before the body, or at the end of a cut
# body, may split its last character, so up to 3 trailing bytes may go; the
# FLG byte never does.
compressed_body_text <- function(bytes, cut) {
  n <- length(bytes)
  end <- min(n, 1L + compressed_body_zlib_window)
  window <- bytes[2L:end]
  drop <- if (end < n || cut) 0:min(3L, length(window) - 1L) else 0L
  any(vapply(drop, function(k) {
    validation_utf8_line(window[seq_len(length(window) - k)])
  }, logical(1L)))
}

compressed_body_message <- function(format) {
  sprintf(
    paste0(
      "The body starts with a %s signature: it is compressed data, not a ",
      "robots.txt, and its bytes were not read as rules. Validate the ",
      "decoded file: fetch it with decoding (such as `curl --compressed`) ",
      "or decompress the saved copy first."
    ),
    compressed_body_labels[[format]]
  )
}

# The number of lines split_validation_lines() finds, counted without
# splitting: each LF, CR or CRLF ends one, and bytes after the last end one
# more.
validation_line_total <- function(bytes) {
  n <- length(bytes)
  if (n == 0L) {
    return(0L)
  }
  lf <- bytes == as.raw(0x0a)
  cr <- bytes == as.raw(0x0d)
  crlf <- cr & c(lf[-1L], FALSE)
  as.integer(sum(lf) + sum(cr) - sum(crlf) + !(lf[[n]] || cr[[n]]))
}

# The validation of a compressed body: one compressed_body error and the
# acquisition rows, with none of the line, group or rule checks, and a
# document row that keeps the byte facts while every directive count is 0,
# since nothing was read as a directive. `bytes` are the stored bytes, a cut
# body's included: no line of it was validated, so none is dropped.
compressed_body_validation <- function(format, bytes, source_id,
                                       source_type, robots_url, effective_url,
                                       http_status, fetch_outcome, max_bytes,
                                       body_truncated, redirects = 0L) {
  rows <- c(
    list(list(severity = "error", code = "compressed_body",
              message = compressed_body_message(format))),
    validation_acquisition_rows(bytes, max_bytes, body_truncated,
                                fetch_outcome, http_status, redirects,
                                read = FALSE)
  )
  field <- function(name) vapply(rows, `[[`, "", name)
  diagnostics <- validation_diagnostic(
    source_id, NA_integer_, field("severity"), field("code"), NA_character_,
    NA_character_, field("message")
  )
  final_newline <- length(bytes) > 0L &&
    bytes[[length(bytes)]] %in% as.raw(c(0x0a, 0x0d))
  if (body_truncated) {
    final_newline <- NA
  }
  document <- data.frame(
    source_id = source_id,
    source_type = source_type,
    robots_url = robots_url,
    effective_url = effective_url,
    http_status = as.integer(http_status),
    fetch_outcome = fetch_outcome,
    validation_status = validation_status(diagnostics),
    profile = robots_validation_profile,
    byte_size = length(bytes),
    line_count = validation_line_total(bytes),
    active_line_count = 0L,
    recognized_directives = 0L,
    unknown_directives = 0L,
    malformed_lines = 0L,
    user_agent_directives = 0L,
    allow_directives = 0L,
    disallow_directives = 0L,
    sitemap_directives = 0L,
    unsupported_directives = 0L,
    # Every signature holds bytes that are not well-formed UTF-8 (a zlib
    # header counts only then), and none starts with a byte-order mark.
    encoding = "invalid-utf-8",
    encoding_signature = NA_character_,
    encoding_signature_basis = NA_character_,
    has_bom = FALSE,
    nul_byte_count = as.integer(sum(bytes == as.raw(0))),
    final_newline = final_newline,
    max_bytes = as.integer(max_bytes),
    body_truncated = body_truncated,
    limit_exceeded = body_truncated,
    diagnostic_count = as.integer(nrow(diagnostics)),
    warning_count = as.integer(sum(diagnostics$severity == "warning")),
    error_count = as.integer(sum(diagnostics$severity == "error")),
    stringsAsFactors = FALSE
  )
  list(document = document, diagnostics = diagnostics)
}

# Warnings about a non-empty Sitemap, Allow or Disallow value (ROBO-xblfzkid),
# as a list of list(code, message). An empty value is diagnosed by the caller.
# Allow and Disallow values arrive already %-escaped (ASCII); only a Sitemap
# value may be bytes-encoded (malformed UTF-8), so the checks work on raw
# bytes or with useBytes. A Sitemap value's finding, from
# sitemap_value_diagnostics() over the whole document, arrives as
# `sitemap_found` (ROBO-qjynmmzw).
directive_value_diagnostics <- function(type, value, sitemap_found,
                                        written = charToRaw(value)) {
  if (!nzchar(value)) {
    return(list())
  }
  if (type %in% c("allow", "disallow")) {
    return(rule_value_diagnostics(value, written))
  }
  if (identical(type, "sitemap")) {
    return(if (is.null(sitemap_found)) list() else list(sitemap_found))
  }
  list()
}

# TRUE for a License value that is an RFC 3986 section 4.3 absolute-URI as
# RSL 1.0 section 4.4 requires: a scheme, `:`, then only unreserved and
# reserved characters and `%HH` escapes, so no whitespace, no non-ASCII byte
# and no malformed `%`. The parser cuts the line at its first `#`, so the
# value never holds a fragment. The parser %-escapes a non-ASCII byte in the
# value it hands R, so `raw_values` (each value's bytes as the parser read
# them, from rule_raw_value()) is read for one.
rsl_license_uri <- function(value, raw_values) {
  ascii <- vapply(raw_values, function(bytes) {
    !any(as.integer(bytes) > 0x7fL)
  }, logical(1L))
  ascii & grepl(paste0("^[A-Za-z][A-Za-z0-9+.-]*:",
                       "([A-Za-z0-9._~:/?#@!$&'()*+,;=\\[\\]-]|",
                       "%[0-9A-Fa-f]{2})*$"),
                value, perl = TRUE, useBytes = TRUE)
}

# One row per License line (ROBO-ahqpndzq; design/engine-profiles.md section
# 7b), as list(line, severity, message), computed before the per-directive
# loop. RSL 1.0 section 4.4 scopes a License line by placement under RFC
# 9309 groups, which blank and unknown lines never end: before the first
# User-agent line it is global, otherwise it belongs to the last group that
# opened before it (`groups` from validation_groups()). A client whose group
# has its own License lines ignores the global ones. Info when the value is
# an absolute URI, warning otherwise; the placement is never an error.
# A License line is never a group's first line, so findInterval() needs no
# tie rule. The agent names are rendered once per group, so the cost stays
# linear in the file (ROBO-dbvmxcfw).
rsl_license_rows <- function(lines, values, raw_values, groups) {
  group_at <- findInterval(lines, groups$groups$first_line)
  global <- group_at == 0L
  local_groups <- sort(unique(group_at[!global]))
  valid <- rsl_license_uri(values, raw_values)
  agents <- groups$agents
  # A line whose token runs on into a hidden directive key names no crawler
  # anyone meant (ROBO-bkzqgvai); a group of only such lines lists none
  # (NA), and a line hiding a spaced key is named by its token.
  shown <- (agents$global | nzchar(agents$name)) & !agents$misnamed
  rendered <- ifelse(agents$global, "*", ai_training_name(agents$crawler))
  names <- lapply(split(rendered[shown], factor(
    agents$group[shown], levels = groups$groups$group
  )), unique)
  unlisted <- unique(agents$group[agents$misnamed])
  unlisted <- unlisted[lengths(names[as.character(unlisted)]) == 0L]
  names[as.character(unlisted)] <- list(NA_character_)
  lead <- ifelse(
    valid,
    paste0("License is the RSL 1.0 section 4.4 directive that points to ",
           "licensing terms."),
    paste0("License value is not an absolute URI, which RSL 1.0 section 4.4 ",
           "requires: a scheme such as `https:`, then no space, non-ASCII ",
           "byte or malformed %-escape.")
  )
  lead[!nzchar(values)] <- paste0("License value is empty; RSL 1.0 section ",
                                  "4.4 requires an absolute URI.")
  scope <- vapply(group_at, rsl_license_scope, "",
                  first = groups$groups$first_line, names = names,
                  has_global = any(global), local_groups = local_groups)
  list(line = lines, severity = ifelse(valid, "info", "warning"),
       message = paste(lead, paste0(
         "It changes no crawl access, which Allow and Disallow alone decide, ",
         "and no crawler operator is documented as reading it."
       ), scope))
}

# The scope sentence of a License line in group row `at` of `groups$groups`
# (0 for a line before the first User-agent line). `first` is each group's
# first line and `names` each group's rendered agents (`*` for a global
# line; empty User-agent lines left out; NA for a group of lines naming no
# crawler anyone meant, ROBO-bkzqgvai).
rsl_license_scope <- function(at, first, names, has_global, local_groups) {
  if (at == 0L) {
    k <- length(local_groups)
    return(paste0(
      "Before the first User-agent line, it applies to every crawler under ",
      "RSL",
      if (k > 0L) {
        paste0(", except one that selects a group with its own License ",
               "line (the ", if (k == 1L) "group on line " else
                 "groups on lines ",
               joined_and(utils::head(first[local_groups], 5L), k - 5L), ")")
      },
      "."
    ))
  }
  group_names <- names[[at]]
  if (length(group_names) == 0L) {
    # Only empty User-agent lines: no crawler can select the group.
    return(sprintf(paste0(
      "It sits in the group on line %d, whose User-agent lines are all ",
      "empty, so no crawler selects that group and the line reaches none."
    ), first[[at]]))
  }
  # NA: only lines hiding a directive key, which name no crawler
  # (ROBO-bkzqgvai), so none is listed.
  listed <- if (anyNA(group_names)) "" else {
    sprintf(" (%s)", joined_and(utils::head(group_names, 5L),
                                length(group_names) - 5L))
  }
  paste0(
    sprintf(paste0("Under RSL it applies only to the crawlers that select ",
                   "the group on line %d%s."), first[[at]], listed),
    if (has_global) {
      paste0(" For them it replaces the License lines before the first ",
             "User-agent line.")
    } else {
      paste0(" Crawlers outside that group find no License in this file ",
             "unless their own group has one; a License line before the ",
             "first User-agent line applies to every crawler.")
    }
  )
}

# The User-agent groups of a parsed document, as the Google matcher forms
# them (src/robots.cc, RobotsMatcher::HandleUserAgent). A User-agent line
# opens a new group when it is the first one or follows an Allow or
# Disallow; consecutive User-agent lines share a group, and Sitemap or
# unknown lines never close one. Reused by ROBO-fdhmlvwm and ROBO-xexjgecr.
# Returns a list of three data frames:
# - `groups`: one row per group, in file order: `group` (integer id),
#   `first_line` (the group's first User-agent line) and `global` (any of
#   its User-agent lines is `*`, alone or followed by whitespace).
# - `agents`: one row per User-agent line: `group`, `line`, `global`,
#   `token` (the ExtractUserAgent run of [A-Za-z_-] as spelled, ASCII; ""
#   for a global line or one led by any other byte), `key`
#   (`ascii_lower(token)`, the merge key) and `cut` (a non-empty, non-global
#   value the token does not spell whole: the matcher reads less than was
#   written, or nothing; ROBO-zvhrayhx) and `name` (the value as written,
#   ASCII-safe as `raw_text` renders it, for messages that name the agent:
#   the cut token is Google's reading only, ROBO-txnzyugl) and `uncut` (the
#   merge key of a matcher that compares the whole value: `key`, except on
#   a cut line, where it is the full value folded to ASCII lower case,
#   written as `#` and hex bytes; ROBO-qwfoyouo) and `value` (the value as
#   the parser kept it, its bytes unchanged, less a character the line
#   buffer split when the value reaches the buffer, which needs `raw_lines`,
#   the document's lines by number; read for look-alike characters,
#   ROBO-wtixhwlo), `hidden` (FALSE here; TRUE for a line whose value
#   holds a second directive key, set by validate_document_bytes(),
#   ROBO-bkzqgvai), `misnamed` (FALSE here; TRUE for such a line whose
#   token runs on into the key, `ExampleBotAllow:`, so no row names it as a
#   crawler) and `crawler` (the name a row gives the crawler: `name` here;
#   the token Google reads for such a line, `Foo` for `Foo Disallow: /x`,
#   where a row quoting the line keeps `name`) and `yandex_agent` (Yandex
#   reads the line as User-agent: yandex_user_agent_lines(), which needs
#   `raw_lines`).
# - `bing`: how the package's Bing matcher reads each line for a token other
#   than Bing's own crawlers (bing_line_kinds(); NULL without `raw_lines`).
# - `bing_crawlers`: the same for Bingbot and AdIdxBot, where a misspelled
#   field name makes them differ (bing_crawler_kinds(); else NULL).
# - `rules`: one row per Allow or Disallow inside a group (rules before the
#   first User-agent are dropped): `group`, `line`, `type` ("allow" or
#   "disallow"), `value` (canonical, as parsed), `empty` and `key` (type and
#   value with a trailing `*` run removed, `/` for a value of only `*` or
#   `/` then only `*`, NA when `empty`).
validation_groups <- function(parsed, raw_lines = NULL) {
  kept <- parsed[parsed$type %in% c("user-agent", "allow", "disallow"),
                 intersect(c("line", "type", "value", "line_too_long",
                             "missing_colon"), names(parsed)), drop = FALSE]
  is_agent <- kept$type == "user-agent"
  opens <- is_agent & c(TRUE, !is_agent[-length(is_agent)])
  kept$group <- cumsum(opens)
  kept <- kept[kept$group > 0L, , drop = FALSE]
  is_agent <- kept$type == "user-agent"

  agent_rows <- kept[is_agent, , drop = FALSE]
  agent_bytes <- lapply(agent_rows$value, charToRaw)
  agent_reading <- validation_agent_readings(agent_bytes)
  agent_global <- agent_reading == "*"
  agent_token <- ifelse(agent_global, "", agent_reading)
  agents <- data.frame(
    group = as.integer(agent_rows$group),
    line = as.integer(agent_rows$line),
    global = agent_global,
    token = agent_token,
    key = ascii_lower(agent_token),
    cut = !agent_global & lengths(agent_bytes) > nchar(agent_token, "bytes"),
    name = vapply(agent_bytes, render_validation_line, ""),
    stringsAsFactors = FALSE
  )
  agents$uncut <- validation_uncut_keys(agent_bytes, agents$key,
                                        agents$cut)
  agents$value <- lookalike_agent_values(agent_rows, agent_bytes, raw_lines)
  # Set by validate_document_bytes() for a line whose value holds a second
  # directive key (ROBO-bkzqgvai).
  agents$hidden <- logical(nrow(agents))
  agents$misnamed <- logical(nrow(agents))
  agents$crawler <- agents$name
  # Whether Yandex reads the line as User-agent (ROBO-qezwufjc); without
  # `raw_lines`, any line with a colon.
  agents$yandex_agent <- if (!is.null(raw_lines)) {
    yandex_user_agent_lines(raw_lines[agents$line], agents$line)
  } else if (is.null(agent_rows$missing_colon)) {
    rep(TRUE, nrow(agents))
  } else {
    !agent_rows$missing_colon
  }

  group_ids <- unique(agents$group)
  groups <- data.frame(
    group = group_ids,
    first_line = agents$line[match(group_ids, agents$group)],
    global = group_ids %in% agents$group[agents$global],
    stringsAsFactors = FALSE
  )

  rule_rows <- kept[!is_agent, , drop = FALSE]
  empty <- !nzchar(rule_rows$value)
  # `/x` and `/x*` match the same paths, and `*`, `**` and `/*` match every
  # path as `/` does; the empty no-op value stays apart (NA). `$` is
  # significant and kept.
  stripped <- sub("\\*+$", "", rule_rows$value, useBytes = TRUE)
  stripped[!nzchar(stripped)] <- "/"
  key <- paste(rule_rows$type, stripped)
  key[empty] <- NA_character_
  rules <- data.frame(
    group = as.integer(rule_rows$group),
    line = as.integer(rule_rows$line),
    type = as.character(rule_rows$type),
    value = as.character(rule_rows$value),
    empty = empty,
    key = key,
    stringsAsFactors = FALSE
  )
  bing <- if (!is.null(raw_lines)) bing_line_kinds(raw_lines)
  list(groups = groups, agents = agents, rules = rules, bing = bing,
       bing_crawlers = if (!is.null(bing)) {
         bing_crawler_kinds(raw_lines, bing)
       })
}

# What Google's matcher reads from each User-agent value (`agent_bytes`, a
# list of raw vectors; src/robots.cc, ExtractUserAgent and the `*` test of
# HandleUserAgent): "*" for a value that is `*` alone or followed by
# whitespace, else the leading run of [A-Za-z_-] as spelled, "" when there
# is none. Shared by validation_groups() and the repaired spelling of a cut
# value (user_agent_cut_facts(), ROBO-jsecjjyo).
validation_agent_readings <- function(agent_bytes) {
  token_bytes <- charToRaw(paste0(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz", "-_"
  ))
  vapply(agent_bytes, function(bytes) {
    if (length(bytes) >= 1L && bytes[[1L]] == as.raw(0x2A) &&
          (length(bytes) == 1L ||
             bytes[[2L]] %in% as.raw(c(0x20, 0x09:0x0d)))) {
      return("*")
    }
    outside <- which(!bytes %in% token_bytes)
    run <- if (length(outside) == 0L) length(bytes) else outside[[1L]] - 1L
    rawToChar(bytes[seq_len(run)])
  }, character(1L))
}

# The merge key of each User-agent line for a matcher that compares the
# whole value (ROBO-qwfoyouo): `key` where Google's matcher reads the value
# whole (and "" for a global line), else the full value with ASCII upper
# case folded, as `#` and hex bytes, also where Google reads no token
# (`1bot`). The hex form is exact for any byte, where `name` renders the
# text `\xE9` and the byte 0xE9 alike, and `#` keeps it apart from every
# token key.
validation_uncut_keys <- function(agent_bytes, key, cut) {
  uncut <- key
  uncut[cut] <- vapply(agent_bytes[cut], function(bytes) {
    upper <- bytes >= as.raw(0x41) & bytes <= as.raw(0x5a)
    bytes[upper] <- as.raw(as.integer(bytes[upper]) + 32L)
    paste0("#", paste(as.character(bytes), collapse = ""))
  }, "")
  uncut
}

# The robots.txt tokens Google documents for its crawlers
# (design/engine-profiles.md, "What Google documents"): the tokens of
# google_crawler_tokens_v1(), their parents, and the two crawlers whose
# group selection is the plain matcher's.
validation_google_tokens <- function() {
  table <- google_crawler_tokens_v1()
  unique(c(table$crawler_token, stats::na.omit(table$parent_token),
           "Storebot-Google", "Google-Extended"))
}

# One user_agent_cut row per cut User-agent line (ROBO-zvhrayhx), as
# ai_training_rows(). The message names the token Google's matcher reads
# (ASCII; `raw_text` carries the value) and states the effect: the written
# value no longer matches its record there, so a crawler going by it gets
# another group naming it, else `*`, else no rules (`global_read` says which;
# in a group in `global_groups` it still gets that group, except Google's
# crawlers that ignore `*` and that no line of the group reads).
# Only Google's parser cuts, and a Google crawler goes only by its own
# tokens, so the row is a warning only when the token read is a documented
# Google token and the rest of the value is neither a version suffix (`/2.1`,
# ` 1.0`) nor a run of `*`: `Googlebot Image` is read as `Googlebot`, and
# Googlebot follows the group. A value holding a look-alike character is a
# warning too (ROBO-wtixhwlo), as no byte compare matches it. Every other
# cut is info (ROBO-txnzyugl, owner decision 2026-11-18). Each row's
# wording and severity come from one fact record per value
# (user_agent_cut_facts()) through one decision table
# (user_agent_cut_decide(), ROBO-jsecjjyo). A line whose value holds a
# second directive key gets the directive_in_value row instead, which
# carries the cut (ROBO-bkzqgvai). `over_window`: the body is over Google's
# 512,000 bytes, so a User-agent line may lie past what Google reads; the
# rows then count no other line as reaching or taking a crawler.
# `global_read`: a `User-agent: *` line ends inside what Google reads, so the
# fallback and the `*`-led tail may send a crawler no group names to the `*`
# group. `whole_value`: claudebot_versioned_rows() for the file; a line it
# lists takes its sentence in place of the "unknown" clause and RFC 9309's
# sentence, and is a warning where its `warn` holds (ROBO-frmysrfv).
user_agent_cut_rows <- function(agents, has_global, global_groups,
                                over_window = FALSE,
                                global_read = has_global,
                                whole_value = NULL) {
  all_agents <- agents
  agents <- agents[agents$cut & !agents$hidden, , drop = FALSE]
  if (nrow(agents) == 0L) {
    return(ai_training_rows())
  }
  token <- agents$token
  rest <- substring(agents$name, nchar(token, "bytes") + 1L)
  facts <- user_agent_cut_facts(agents$value)
  # The repaired spelling reads the same token and what follows it there is
  # a version, a `*` run or nothing (`Googlebot<U+00A0># g`): the value
  # names that token, as `Googlebot/2.1` does (ROBO-jsecjjyo).
  repaired_rest <- substring(
    vapply(ifelse(is.na(facts$repaired_value), "", facts$repaired_value),
           function(value) render_validation_line(charToRaw(value)), "",
           USE.NAMES = FALSE),
    nchar(token, "bytes") + 1L
  )
  meant <- !is.na(facts$repaired) & nzchar(token) &
    ascii_lower(facts$repaired) == agents$key &
    (!nzchar(repaired_rest) | user_agent_cut_meant(repaired_rest))
  cut_effect <- user_agent_cut_effect(token, agents$key, rest, meant = meant)
  # A versioned ClaudeBot value: ClaudeBot's own reading is recorded.
  claude_at <- if (is.null(whole_value)) {
    rep(NA_integer_, nrow(agents))
  } else {
    match(agents$line, whole_value$line)
  }
  claude <- !is.na(claude_at)
  cut_effect$effect[claude] <- paste0(user_agent_cut_kept_sentence(), ". ",
                                      whole_value$sentence[claude_at[claude]])
  read_as <- ifelse(
    nzchar(token),
    sprintf(paste0(
      "User-agent value is read as '%s' by Google's matcher, which stops at ",
      "the first character outside letters, '_' and '-'. There the full ",
      "written value does not match this record, and a crawler whose token ",
      "is '%s' matches it instead."
    ), token, token),
    paste0("User-agent value names no crawler for Google's matcher, which ",
           "reads a product token only from a leading run of letters, '_' ",
           "and '-', so there this line matches no crawler.")
  )
  # Past Google's 512,000 bytes a `*` group is not read, so it takes no
  # crawler (`global_read`), though the file has one (`has_global`).
  fallback <- if (global_read) {
    paste0("Unless another group names it, a crawler going by the full ",
           "value gets the `User-agent: *` group from Google's matcher.")
  } else if (has_global) {
    paste0("Unless another group names it, a crawler going by the full ",
           "value gets no rules from Google's matcher: no `User-agent: *` ",
           "line ends inside the first 512,000 bytes, all Google reads.")
  } else {
    paste0("Unless another group names it, a crawler going by the full ",
           "value gets no rules from Google's matcher: the file has no ",
           "`User-agent: *` group.")
  }
  # In a group that is itself `*`, such a crawler still gets this group,
  # but Google's crawlers that ignore `*` (google_crawler_tokens_v1(),
  # "exact_only") are not reached through that line (ROBO-ipzkxzhg). Each
  # row leaves out of that list the crawlers some User-agent line of its
  # group reads, the cut line included, as the group reaches them anyway,
  # except in a body over Google's 512,000 bytes
  # (user_agent_cut_ignore_star()).
  fallback <- rep(fallback, nrow(agents))
  kept <- agents$group %in% global_groups
  ignore_star <- user_agent_cut_ignore_star(agents$group, all_agents,
                                            over_window)
  excepted <- ifelse(
    nzchar(ignore_star$crawlers),
    paste0(" ", ignore_star$crawlers, ifelse(ignore_star$one, " does", " do"),
           " not get it through its `User-agent: *` line."),
    ""
  )
  fallback[kept] <- paste0(
    "Unless another group names it, a crawler going by the full value ",
    "still gets this group from Google's matcher, since the group also ",
    "names `User-agent: *`.", excepted[kept]
  )
  lookalike <- user_agent_lookalike_notes(agents$value)
  # A browser-style value naming a Google token (ROBO-cycexjvg) warns where
  # the group does not reach that crawler through another line. Over
  # Google's 512,000 bytes another group naming the token may still be read,
  # so only a line of the group reading the token itself counts there.
  reach <- user_agent_cut_reach(facts$embedded, agents$group, kept,
                                all_agents, over_window)
  reached <- if (over_window) reach$in_group else reach$reached
  decided <- user_agent_cut_decide(facts, agents$key, kept, cut_effect$warn,
                                   nzchar(lookalike),
                                   !is.na(reach$crawler) & !reached)
  decided$warn[claude] <- decided$warn[claude] |
    whole_value$warn[claude_at[claude]]
  case <- decided$case
  # "plain": today's sentences, but the effect sentence that Google's
  # crawlers keep the group only where the record proves it.
  message <- paste(read_as, fallback, cut_effect$effect)
  unproven <- case == "plain" & !decided$kept_claim &
    !(nzchar(token) & agents$key %in% ascii_lower(validation_google_tokens()))
  message[unproven] <- paste(read_as[unproven], fallback[unproven])
  # "star" (`*<U+00A0> # all`, `*bot`): Google reads the line as `*` only
  # when an ASCII blank or the value's end follows it, so here it names no
  # crawler, Google's included. The fallback and effect sentences would
  # read as if no `*` line were written and as if Google's crawlers kept the
  # group, so a sentence of its own replaces both, with one of three tails.
  star <- case == "star"
  # A crawler whose parent token a group names gets that group, and a
  # crawler that ignores `*` gets no rules where no group names it
  # (ROBO-vcyuktrf): the exception counts every group's lines, as a crawler
  # some group names is not one the tail speaks of. Past Google's 512,000
  # bytes a `*` group is not read, so it takes no crawler (`global_read`).
  star_tail <- if (global_read) {
    file_wide <- all_agents
    file_wide$group <- rep(0L, nrow(file_wide))
    unnamed <- user_agent_cut_ignore_star(0L, file_wide, over_window)
    paste0("; a crawler that no group names by its token or its parent's ",
           "gets the other `User-agent: *` group",
           if (nzchar(unnamed$crawlers)) {
             paste0(", except ", unnamed$crawlers)
           },
           ".")
  } else {
    paste0("; a crawler that no group names by its token or its parent's ",
           "gets no rules.")
  }
  star_tail <- rep(star_tail, nrow(agents))
  # Except Google's crawlers that ignore `*` and that no line of the group
  # reads (`ignore_star`), as above. A crawler whose parent token another
  # group names gets that group (`Googlebot-Image` beside a `Googlebot`
  # group), so the tail counts the parent too (ROBO-fgohzfmx).
  star_tail[kept] <- paste0("; the group still reaches every crawler that ",
                            "no other group names by its token or its ",
                            "parent's, as another of its lines ",
                            "is `User-agent: *`",
                            ifelse(nzchar(ignore_star$crawlers[kept]),
                                   paste0(", except ",
                                          ignore_star$crawlers[kept]), ""),
                            ".")
  message[star] <- paste0(
    read_as[star], " Google does not read this line as `User-agent: *`, so ",
    "on Google no crawler, Google's included, gets this group through it",
    star_tail[star]
  )
  # "meant" (`<U+200B>Googlebot`): repaired (its spaces made ASCII, its
  # invisible characters dropped) the value reads as a Google token that
  # Google does not read here. The row says what Google then does, on
  # condition, as the intent is not known; the effect sentence stays only
  # where it names the token Google does read as a crawler that follows the
  # group.
  conditional <- user_agent_cut_meant_sentence(
    facts$repaired, agents$group, kept, all_agents, over_window
  )
  is_meant <- case == "meant"
  message[is_meant] <- paste0(
    read_as[is_meant], " ", fallback[is_meant], " ",
    ifelse(cut_effect$warn[is_meant],
           paste0(cut_effect$effect[is_meant], " "), ""),
    conditional[is_meant]
  )
  # "browser" (`Mozilla/5.0 (compatible; Googlebot/2.1)`, ROBO-cycexjvg):
  # where the value names a listed token, the browser sentence replaces the
  # effect sentence, never both; where it names none, it follows the
  # "plain" wording.
  is_browser <- case == "browser"
  header <- user_agent_cut_browser_sentence(
    facts$embedded, ascii_lower(token) == "mozilla",
    reach, reached, global_read, over_window
  )
  named_token <- is_browser & !is.na(facts$embedded)
  message[named_token] <- paste(read_as[named_token], fallback[named_token],
                                header[named_token])
  no_token <- is_browser & is.na(facts$embedded)
  message[no_token] <- paste(
    ifelse(decided$kept_claim[no_token],
           paste(read_as, fallback, cut_effect$effect)[no_token],
           paste(read_as, fallback)[no_token]),
    header[no_token]
  )
  # A space or invisible character in the value (ROBO-jsecjjyo): Google's
  # reading is the one stated, and no recorded source says how Bing or
  # Yandex read it. Added here, not in user_agent_lookalike_notes(), as the
  # directive_in_value row ends with a clause of its own.
  unseen <- attr(lookalike, "unseen")
  lookalike[unseen] <- paste0(lookalike[unseen], " Bing and Yandex may ",
                              "read this value differently.")
  message[nzchar(lookalike)] <- paste(message[nzchar(lookalike)],
                                      lookalike[nzchar(lookalike)])
  message <- user_agent_cut_rfc_once(message)
  ai_training_rows(agents$line, ifelse(decided$warn, "warning", "info"),
                   "user_agent_cut", "user-agent", message)
}

# Google's crawlers that ignore `*` (google_crawler_tokens_v1(),
# "exact_only") and that no User-agent line of each row's group (`group`;
# `all_agents`, every User-agent line) reads, for the exceptions of the
# kept fallback and the `*`-led tail (ROBO-ipzkxzhg): `crawlers` names them
# ("Google's crawler that ignores `*` (APIs-Google)", plural for more, ""
# for none) and `one` says whether one is left. In a body over Google's
# 512,000 bytes (`over_window`) a line of the group may lie past what Google
# reads, so none is left out.
user_agent_cut_ignore_star <- function(group, all_agents,
                                       over_window = FALSE) {
  table <- google_crawler_tokens_v1()
  ignore_star <- table$crawler_token[table$group_selection == "exact_only"]
  missed <- lapply(group, function(g) {
    own <- if (over_window) {
      character()
    } else {
      all_agents$key[all_agents$group == g]
    }
    ignore_star[!ascii_lower(ignore_star) %in% own]
  })
  count <- lengths(missed)
  crawlers <- vapply(missed, function(names) {
    if (length(names) == 0L) {
      ""
    } else if (length(names) == 1L) {
      paste0("Google's crawler that ignores `*` (", names, ")")
    } else {
      paste0("Google's crawlers that ignore `*` (", joined_and(names, 0L),
             ")")
    }
  }, "", USE.NAMES = FALSE)
  list(crawlers = crawlers, one = count == 1L)
}

# Which wording and severity a cut User-agent row gets (ROBO-jsecjjyo),
# from its fact record (user_agent_cut_facts()), the merge key of the token
# Google reads (`key`), whether the line's group also holds a `*` line
# (`kept`), user_agent_cut_effect()'s `effect_warn` and whether the value
# holds a look-alike, space or invisible character (`lookalike`). The table,
# first match wins:
#
#   case     when                              wording              severity
#   "star"   `star_led`                        `*`-led sentence     warning,
#                                              and tail             info when
#                                                                   `kept`,
#                                                                   repaired
#                                                                   known and
#                                                                   no
#                                                                   look-alike
#   "meant"  repaired reading is a Google      conditional          warning
#            token, not the token read         sentence
#   "browser" `browser` (`Mozilla/5.0 (...)`)  read_as, fallback,   warning
#                                              browser sentence     where
#                                              naming `embedded`    browser_warn
#   "plain"  otherwise                         read_as, fallback,   effect_warn
#                                              effect               or a
#                                                                   look-alike
#
# `browser_warn` (ROBO-cycexjvg): the value names a Google token
# (`embedded`) whose crawler the group does not reach
# (user_agent_cut_reach(); over Google's 512,000 bytes, only a line of the
# group reading the token counts as reaching it). A Bing or Yandex token, a
# Google crawler the group still reaches and no token named are info, or a
# look-alike.
#
# "plain" covers every value with no listed character (repaired reading =
# reading) and an unknown repaired reading (invalid UTF-8: the bytes are
# read as written and nothing is said of what was meant). Where the token
# read is no Google token, its effect says Google's crawlers keep the
# group ("nothing changes for them"); `kept_claim` says where that holds,
# and elsewhere the row leaves the sentence out and states Google's
# reading only, at the same severity:
#
#   value bytes                       claim
#   no Google token name in them      printed (`Foo Bar`, `B\xE4r`,
#   (`named`)                         `\u200bExampleBot`)
#   naming a Google token             left out (`"Googlebot"`, `Google bot`,
#                                     `\xA0Googlebot`, U+2190 before
#                                     `Googlebot`): the value may be meant
#                                     as that token, whose crawler then
#                                     loses the group (ROBO-ipzkxzhg)
#   no token read, a `*` in them      left out (`"*"`, `'*'`, `(*)`): the
#   (`starred`)                       value may be meant as `*`, which every
#                                     crawler then loses (ROBO-trjzmbky);
#                                     `Foo*` reads `Foo` and keeps it
#
# A repaired reading that is `*` or a Google token never reaches "plain"
# with a token read that is no Google token: "star" and "meant" take it.
user_agent_cut_decide <- function(facts, key, kept, effect_warn, lookalike,
                                  browser_warn = logical(nrow(facts))) {
  google <- ascii_lower(validation_google_tokens())
  repaired <- ascii_lower(facts$repaired)
  case <- rep("plain", nrow(facts))
  case[facts$browser] <- "browser"
  case[!is.na(repaired) & repaired %in% google & repaired != key] <- "meant"
  case[facts$star_led] <- "star"
  warn <- effect_warn
  warn[case == "meant"] <- TRUE
  browser <- case == "browser"
  warn[browser] <- browser_warn[browser]
  star <- case == "star"
  warn[star] <- !kept[star] | is.na(repaired[star])
  kept_claim <- !facts$named & !facts$starred
  list(case = case, warn = warn | lookalike, kept_claim = kept_claim)
}

# The fact record of each cut User-agent value (`values`, as the parser kept
# them), one row per value, computed on bytes in one pass each
# (ROBO-jsecjjyo):
# - `repaired_value`: the value with its listed characters repaired: each
#   of the space kind of validation_lookalike_code_points becomes an ASCII
#   space, as its look-alike note spells it (lookalike_note()), and each of
#   the invisible kind and U+00AD SOFT HYPHEN is dropped (ROBO-ipzkxzhg);
#   then leading ASCII blanks are dropped;
#   NA ("unknown") when the bytes are not valid UTF-8, a listed character
#   cut short among them. Look-alike letters are kept: their rows keep the
#   ROBO-wtixhwlo wording.
# - `repaired`: what Google's matcher reads from that spelling
#   (validation_agent_readings(): "*", a token, or "" for none); NA when
#   unknown.
# - `star_led`: the value starts with `*` after ASCII blanks and any bytes
#   over 0x7F (a listed character, U+2190, a Latin-1 A0, a sequence cut
#   short): Google reads none of them as a token character, and a cut value
#   is not `*` on Google, so the line is not `User-agent: *` there.
# - `clean`: the value holds no byte over 0x7F and no ASCII control.
# - `named`: the value's bytes, every byte outside [A-Za-z_-] removed and
#   ASCII case folded, hold the name of a documented Google token
#   (validation_google_tokens()), so a token split by any byte Google
#   does not read (`Google\xADbot`) counts; so does its look-alike note's
#   ASCII spelling (lookalike_note(): `G<U+043E>oglebot`).
# - `starred`: Google's matcher reads no token from the value as written,
#   and a `*` byte is among its bytes (`"*"`), so the value may be meant as
#   `User-agent: *` (ROBO-trjzmbky).
# - `browser`: the value looks like a browser-style User-Agent header
#   (user_agent_cut_browser(), ROBO-cycexjvg).
# - `embedded`: for such a value, the crawler token it names outside a URL
#   (user_agent_cut_embedded()), NA for none or another value.
user_agent_cut_facts <- function(values) {
  table <- validation_lookalike_code_points
  spaces <- table$point[table$kind == "space"]
  dropped <- c(table$point[table$kind == "invisible"], 0x00AD)
  blanks <- as.raw(c(0x09, 0x0B, 0x0C, 0x20))
  bytes <- lapply(values, charToRaw)
  star_led <- vapply(bytes, function(value) {
    at <- match(FALSE, value %in% blanks | value >= as.raw(0x80))
    !is.na(at) && value[[at]] == as.raw(0x2A)
  }, logical(1L))
  points <- lapply(bytes, function(value) utf8ToInt(rawToChar(value)))
  known <- !vapply(points, anyNA, logical(1L))
  repaired_value <- rep(NA_character_, length(values))
  repaired_value[known] <- vapply(points[known], function(value) {
    value[value %in% spaces] <- 0x20L
    kept <- charToRaw(intToUtf8(value[!value %in% dropped]))
    first <- match(FALSE, kept %in% blanks)
    if (is.na(first)) "" else rawToChar(kept[first:length(kept)])
  }, "")
  repaired <- rep(NA_character_, length(values))
  repaired[known] <- validation_agent_readings(
    lapply(repaired_value[known], charToRaw)
  )
  clean <- vapply(bytes, function(value) {
    all(value >= as.raw(0x20) & value < as.raw(0x7F))
  }, logical(1L))
  names <- ascii_lower(validation_google_tokens())
  token_bytes <- charToRaw(paste0(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz", "-_"
  ))
  holds_name <- function(value) {
    value <- value[value %in% token_bytes]
    upper <- value >= as.raw(0x41) & value <= as.raw(0x5A)
    value[upper] <- as.raw(as.integer(value[upper]) + 32L)
    folded <- rawToChar(value)
    any(vapply(names, grepl, logical(1L), folded, fixed = TRUE,
               useBytes = TRUE))
  }
  named <- vapply(seq_along(values), function(k) {
    if (clean[[k]]) {
      return(holds_name(bytes[[k]]))
    }
    # The look-alike note's ASCII spelling too (`G<U+043E>oglebot` spelled
    # `Googlebot`), searched the same way.
    note <- lookalike_note(values[[k]], "value")
    holds_name(bytes[[k]]) ||
      (!is.null(note) && holds_name(charToRaw(note$spelled)))
  }, logical(1L))
  reading <- validation_agent_readings(bytes)
  starred <- !nzchar(reading) &
    vapply(bytes, function(value) any(value == as.raw(0x2A)), logical(1L))
  listed <- user_agent_cut_crawler_tokens()
  browser <- vapply(seq_along(bytes), function(k) {
    user_agent_cut_browser(bytes[[k]], reading[[k]], listed)
  }, logical(1L))
  embedded <- rep(NA_character_, length(values))
  embedded[browser] <- vapply(which(browser), function(k) {
    user_agent_cut_embedded(bytes[[k]], listed)
  }, "")
  data.frame(repaired_value = repaired_value,
             repaired = repaired, star_led = star_led, clean = clean,
             named = named, starred = starred, browser = browser,
             embedded = embedded, stringsAsFactors = FALSE)
}

# The crawler tokens a browser-style value is searched for (ROBO-cycexjvg):
# the validator's own lists only, Google's (validation_google_tokens()) and
# the package's Bing and Yandex profiles (`YandexBot` among them), as
# documented spelled. No other crawler (`GPTBot`) is listed.
user_agent_cut_crawler_tokens <- function() {
  unique(c(validation_google_tokens(),
           bing_supported_profiles_v1()$accepted_token,
           yandex_supported_profiles_v1()$accepted_token))
}

# TRUE when a User-agent value (`value`, raw bytes; `reading`, what Google's
# matcher reads from it) looks like a browser-style User-Agent header
# (ROBO-cycexjvg): the token read is `Mozilla` in any ASCII case, then `/`
# and a digit; or it is any other token, not one of `listed`, then `/`, a
# version (bytes up to an ASCII blank or `(`), optional blanks and `(`
# (`Foo/1.0 (compatible; bingbot/2.0)`, `Mozilla/beta (...)`). A listed
# crawler writing its own comment (`Googlebot/2.1 (+http://...)`) keeps the
# plain row. A `*` reading is the "star" case, which the decision table
# puts first, and the parser keeps no value ending in a blank.
user_agent_cut_browser <- function(value, reading, listed) {
  run <- nchar(reading, "bytes")
  if (run == 0L || length(value) < run + 2L ||
        value[[run + 1L]] != as.raw(0x2F)) {
    return(FALSE)
  }
  lead <- ascii_lower(reading)
  if (lead == "mozilla" && value[[run + 2L]] >= as.raw(0x30) &&
        value[[run + 2L]] <= as.raw(0x39)) {
    return(TRUE)
  }
  if (lead %in% ascii_lower(listed)) {
    return(FALSE)
  }
  blanks <- as.raw(c(0x09, 0x20))
  rest <- value[(run + 2L):length(value)]
  end <- match(TRUE, rest %in% c(blanks, as.raw(0x28)))
  if (is.na(end) || end == 1L) {
    return(FALSE)
  }
  after <- rest[end:length(rest)]
  open <- match(FALSE, after %in% blanks)
  after[[open]] == as.raw(0x28)
}

# The first of `listed` that a browser-style value (`value`, raw bytes)
# names, as documented spelled, NA for none (ROBO-cycexjvg). The token
# Google reads is never listed (user_agent_cut_browser()), so it is searched
# too. A segment of the value between `;` and ASCII blanks that holds `://`
# or starts with `+http` or `www.` (any ASCII case) is a URL and is skipped:
# `yandex.com` in `+http://yandex.com/bots` names no `Yandex`. The other
# bytes split into maximal runs of ASCII [A-Za-z0-9_-], each compared whole
# and ASCII case folded, so `NotGooglebotX` and `Googlebot2` name nothing
# and `Googlebot-Image` names only itself. Other bytes, over 0x7F among
# them, only split runs.
user_agent_cut_embedded <- function(value, listed) {
  upper <- value >= as.raw(0x41) & value <= as.raw(0x5A)
  value[upper] <- as.raw(as.integer(value[upper]) + 32L)
  value[value %in% as.raw(c(0x09, 0x3B))] <- as.raw(0x20)
  # Bytes over 0x7F only split runs; made ASCII, the text is valid anywhere.
  value[value >= as.raw(0x80)] <- as.raw(0x01)
  segments <- strsplit(rawToChar(value), " ", fixed = TRUE)[[1L]]
  url <- grepl("://", segments, fixed = TRUE, useBytes = TRUE) |
    grepl("^(\\+http|www\\.)", segments, useBytes = TRUE)
  rest <- charToRaw(paste(segments[!url], collapse = " "))
  word <- (rest >= as.raw(0x61) & rest <= as.raw(0x7A)) |
    (rest >= as.raw(0x30) & rest <= as.raw(0x39)) |
    rest %in% as.raw(c(0x2D, 0x5F))
  rest[!word] <- as.raw(0x20)
  runs <- strsplit(rawToChar(rest), " ", fixed = TRUE)[[1L]]
  folded <- ascii_lower(listed)
  at <- match(TRUE, runs %in% folded)
  if (is.na(at)) NA_character_ else listed[[match(runs[[at]], folded)]]
}

# The conditional sentence of a "meant" cut row (user_agent_cut_decide()):
# `repaired` is the Google token the value reads as repaired (its spaces
# made ASCII spaces, its invisible characters and U+00AD dropped). Google's
# crawler of that token does not get the group through this line; the row
# says so only when nothing else of the group reaches it: no `*` line
# (`kept`) that the crawler follows and no line of the group (`all_agents`,
# every User-agent line) reading that token or its parent token
# (google_crawler_tokens_v1(): `Googlebot-Image` falls back to
# `Googlebot`), the parent only where no other group names the token. A `*`
# line does not reach a crawler that ignores `*`
# (google_crawler_tokens_v1() "exact_only"), nor one that another group
# names, by its token or its parent's: Google gives it that group
# (ROBO-ipzkxzhg). Otherwise the row says only that Google does not read
# the line so. In a body over Google's 512,000 bytes (`over_window`) the
# other group may lie past what Google reads, so no other group is counted.
# The crawler is named as Google documents its token
# (validation_google_tokens()), not in the value's case.
user_agent_cut_meant_sentence <- function(repaired, group, kept, all_agents,
                                          over_window = FALSE) {
  reach <- user_agent_cut_reach(repaired, group, kept, all_agents,
                                over_window)
  # Defensive: a "meant" row's `repaired` is always a Google token.
  crawler <- ifelse(is.na(reach$crawler), repaired, reach$crawler)
  ifelse(
    reach$reached,
    sprintf("If this line was meant as `%s`, Google does not read it so.",
            repaired),
    sprintf(paste0("If this line was meant as `%s`, Google's %s does not ",
                   "get this group through it."), repaired, crawler)
  )
}

# Whether each row's group (`group`; `kept`, it also has a `*` line) still
# reaches Google's crawler of `token` (a Google token in any ASCII case, or
# NA) through some other line, as user_agent_cut_meant_sentence() and the
# "browser" row (ROBO-cycexjvg) say: a `*` line it follows, or a line of the
# group (`all_agents`, every User-agent line) reading the token, or its
# parent where no other group names the token. A list of `reached`,
# `in_group` (a line of the group reads the token itself, which reaches the
# crawler wherever the file ends), `crawler` (the token as documented, NA
# for none), `parent` (its parent
# token as documented, NA for none), `exact_only` (the crawler ignores
# `*`), `elsewhere` and `parent_elsewhere` (another group names the token,
# or its parent; never counted over Google's 512,000 bytes, `over_window`).
user_agent_cut_reach <- function(token, group, kept, all_agents,
                                 over_window = FALSE) {
  table <- google_crawler_tokens_v1()
  folded <- ascii_lower(token)
  row <- match(folded, ascii_lower(table$crawler_token))
  parent <- ascii_lower(table$parent_token[row])
  exact_only <- !is.na(row) & table$group_selection[row] == "exact_only"
  named <- paste(all_agents$group, all_agents$key, sep = "\n")
  # Whether a group other than the row's names `token`: Google then gives
  # the crawler that group, not this one through its `*` line.
  elsewhere <- function(token) {
    vapply(seq_along(token), function(k) {
      !over_window && !is.na(token[[k]]) &&
        any(all_agents$key == token[[k]] & all_agents$group != group[[k]])
    }, logical(1L))
  }
  token_elsewhere <- elsewhere(folded)
  parent_elsewhere <- elsewhere(parent)
  # A line of the group reading the parent token reaches the crawler only
  # where no other group names the crawler's own token (ROBO-vcyuktrf):
  # Google gives it that group first.
  in_group <- paste(group, folded, sep = "\n") %in% named
  reached <- (kept & !exact_only & !token_elsewhere & !parent_elsewhere) |
    in_group |
    (!is.na(parent) & !token_elsewhere &
       paste(group, parent, sep = "\n") %in% named)
  tokens <- validation_google_tokens()
  list(reached = reached, in_group = in_group,
       crawler = tokens[match(folded, ascii_lower(tokens))],
       parent = table$parent_token[row], exact_only = exact_only,
       elsewhere = token_elsewhere, parent_elsewhere = parent_elsewhere)
}

# The sentence a "browser" cut row (user_agent_cut_decide(), ROBO-cycexjvg)
# adds: the value looks like a browser-style User-Agent header (`mozilla`,
# the token read is `Mozilla`) or else a full one (a product, a version and
# a comment), and, where it names a listed crawler token (`embedded`), that
# token as the one likely meant, with the line to write instead. No backend
# reads that token from the value (design/rfc9309-matcher.md, `ua_value`),
# so the row says where its crawler goes instead. A Google token (`reach`,
# user_agent_cut_reach(); `reached`, the group reaches it through another
# line): Google's crawler does not get the group through the line, and gets
# the group naming the token or its parent, else the `*` group
# (`global_read`) unless it ignores `*`, else no rules; where another line
# of the group still reaches it, the row says only "probably" and that
# Google does not read the line so. In a body over Google's 512,000 bytes
# (`over_window`) another group may lie past what Google reads, so the row
# says where the crawler ends up is not stated, in place of both claims. A
# Bing or Yandex token: only how the package's matcher selects the group, as
# the row stays info (owner's call, R4 framing of
# design/ai-reader-validation-rules.md). Bing and `YandexAdditionalBot`
# compare the whole value; `YandexBot` and its alias `Yandex` select a group
# whose value is a prefix of `YandexBot/3.0` (prefix_else_wildcard,
# yandex_supported_profiles_v1()), and no browser-style value is one: its
# token read is `Mozilla` or an unlisted token followed by `/`.
user_agent_cut_browser_sentence <- function(embedded, mozilla, reach,
                                            reached, global_read,
                                            over_window = FALSE) {
  base <- ifelse(
    mozilla,
    paste0("The value looks like a browser-style User-Agent header, not a ",
           "product token."),
    paste0("The value looks like a full User-Agent header (a product, a ",
           "version and a comment), not a product token.")
  )
  google <- !is.na(reach$crawler)
  bing <- ascii_lower(embedded) %in%
    ascii_lower(bing_supported_profiles_v1()$accepted_token)
  sentence <- base
  write <- sprintf("write `User-agent: %s` alone.", embedded)
  missed <- google & !reached
  goes <- rep("it gets no rules.", length(embedded))
  star <- global_read & !reach$exact_only
  goes[star] <- "it gets the `User-agent: *` group."
  parent <- reach$parent_elsewhere
  goes[parent] <- sprintf(
    "it gets the group that names its parent token `%s`.", reach$parent[parent]
  )
  own <- reach$elsewhere
  goes[own] <- sprintf("it gets the group that names `%s`.", embedded[own])
  reaches <- sprintf(", though another line of the group still reaches %s.",
                     reach$crawler)
  if (over_window) {
    unstated <- sprintf(paste0(
      ". The file runs past Google's 512,000-byte window, so where %s ends ",
      "up is not stated."
    ), reach$crawler)
    goes <- unstated
    reaches <- unstated
  } else {
    goes <- paste0("; ", goes)
  }
  sentence[missed] <- sprintf(paste0(
    "%s It names `%s`, likely the crawler token meant: %s Google's %s does ",
    "not get this group through this line%s"
  ), base, embedded, write, reach$crawler, goes)[missed]
  weak <- google & reached
  sentence[weak] <- sprintf(paste0(
    "%s It names `%s`, probably the crawler token meant: %s Google does not ",
    "read this line so%s"
  ), base, embedded, write, reaches)[weak]
  prefix <- ascii_lower(embedded) %in% yandex_prefix_tokens()
  how <-ifelse(bing, "Bing matcher compares the whole value",
                "Yandex matcher compares the whole value")
  how[prefix] <- paste0("Yandex matcher selects a group only when its value ",
                        "is a prefix of `YandexBot/3.0`, which this value is ",
                        "not")
  other <- !is.na(embedded) & !google
  sentence[other] <- sprintf(paste0(
    "%s It names `%s`, likely the crawler token meant: %s The package's %s, ",
    "so there `%s` does not get this group through this line."
  ), base, embedded, write, how, embedded)[other]
  sentence
}

# What a cut User-agent value does to Google's crawlers (ROBO-txnzyugl), for
# user_agent_cut_rows() and directive_in_value_messages() (ROBO-bkzqgvai):
# `token` is the token Google's matcher reads, `key` its merge key and
# `rest` the written value after the token. A list of `effect` (one
# sentence per value) and `warn`: TRUE where the token is a documented
# Google token the value did not mean, so that Google crawler follows the
# group (`Googlebot Image`). Meant is a run of `*` (`Mediapartners-Google*`,
# `Googlebot *`), or after a space or `/`, a version (`/2.1`, ` 1.0`), a
# comment (` (+http://...)`) or nothing (`Googlebot/`), or TRUE in `meant`
# (the caller read it on the repaired spelling, ROBO-jsecjjyo). A token that
# is no Google token says its crawler's own reading is unknown;
# user_agent_cut_rows() adds RFC 9309's sentence once per file
# (user_agent_cut_rfc_once(), ROBO-frmysrfv) and replaces the clause for a
# versioned ClaudeBot value (claudebot_versioned_rows()).
user_agent_cut_effect <- function(token, key, rest, meant = FALSE) {
  google <- nzchar(token) & key %in% ascii_lower(validation_google_tokens())
  meant <- meant | user_agent_cut_meant(rest)
  warn <- google & !meant
  effect <- rep(paste0(user_agent_cut_kept_sentence(),
                       user_agent_cut_unknown_clause()), length(token))
  effect[google] <- sprintf(paste0("'%s' is the Google crawler token the ",
                                   "value names, so nothing changes for ",
                                   "that crawler."), token[google])
  effect[warn] <- sprintf(paste0("'%s' is a Google crawler token, so that ",
                                 "Google crawler follows this group."),
                          token[warn])
  list(effect = effect, warn = warn)
}

# TRUE where `rest`, the value after the token read (rendered), is what the
# token's own crawler writes after it: a run of `*`, or after a space or
# `/`, a version, a comment or nothing (user_agent_cut_effect()).
user_agent_cut_meant <- function(rest) {
  grepl("^([ /]|\\\\t)*\\*+$", rest) |
    grepl("^([ /]|\\\\t)+([vV]?[0-9]+(\\.[0-9]+)*($|[^A-Za-z0-9])|\\(|$)",
          rest)
}

# The effect sentence of a cut row whose token is no Google token and whose
# crawler has no recorded reading of its own (user_agent_cut_effect()), up
# to its last clause; that clause says the named crawler's own reading is
# unknown.
user_agent_cut_kept_sentence <- function() {
  paste0("Only Google's parser shortens the value, and Google's crawlers do ",
         "not go by it, so nothing changes for them")
}

user_agent_cut_unknown_clause <- function() {
  "; how the named crawler's own parser reads it is unknown."
}

# RFC 9309's sentence (owner's decision 2026-12-02, ROBO-frmysrfv), once per
# file: on the first of `message` (user_agent_cut rows in line order) that
# carries the "unknown" clause, right after it, with a count of the other
# rows that carry it, so a file of many cut lines does not repeat it.
user_agent_cut_rfc_once <- function(message) {
  clause <- user_agent_cut_unknown_clause()
  holds <- grep(clause, message, fixed = TRUE)
  if (length(holds) == 0L) {
    return(message)
  }
  others <- length(holds) - 1L
  sentence <- paste0(
    clause, " RFC 9309's product token holds only letters, '_' and '-' ",
    "(section 2.2.1), so a reader that holds to it ignores this line, as ",
    "the package's `rfc9309` reader does",
    if (others == 1L) {
      ", and 1 other cut User-agent line of this file."
    } else if (others > 1L) {
      sprintf(", and %d other cut User-agent lines of this file.", others)
    } else {
      "."
    }
  )
  k <- holds[[1L]]
  message[[k]] <- sub(clause, sentence, message[[k]], fixed = TRUE)
  message
}

# A versioned ClaudeBot value (`ClaudeBot/1.0`, `ClaudeBot/2`,
# `claudebot/1.0`; ROBO-frmysrfv, design/ai-reader-validation-rules.md §8
# R4, and the owner's decision of 2026-12-02 on user_agent_cut): ClaudeBot
# compares the whole value, so the line does not name it (rl53,
# 2026-11-22), and RFC 9309's product token excludes the suffix. ClaudeBot
# then gets the groups whose value is `ClaudeBot` whole (ASCII
# case-insensitive), merged, else the `*` groups, else no rules; `read`
# (one per User-agent line, TRUE where the line ends inside Google's
# 512,000 bytes) keeps a line past them from counting. Every row is a
# warning (owner's decision of 2026-12-02), whichever way the access moves.
# The sentence names the group ClaudeBot gets, which may be the line's own
# group through another of its lines, and where that gives ClaudeBot more
# access than the cut line's group gave it, a witness path
# (wildcard_witness_paths(), no suffixes) of one of the group's non-empty
# Disallows that the group's own rules disallow and ClaudeBot's groups
# allow, both read by Google's matcher, as the `claude` reader reads
# ClaudeBot. A value after the token that is not `/` and a version
# (`ClaudeBot 1.0`, `ClaudeBot/1.0 (+https://...)`, invalid UTF-8) keeps the
# row as it was. Returns one row per versioned line: `line`, `warn` and
# `sentence`, the ClaudeBot sentence that replaces the row's "unknown". Each
# group is read once, and ClaudeBot's groups once for all of them, so the
# reads stay linear in the rules. On a body cut at max_bytes (`truncated`) a
# group past the cut could name ClaudeBot, so the row states the reading and
# no access.
claudebot_versioned_rows <- function(groups, truncated = FALSE, read = NULL) {
  agents <- groups$agents
  rules <- groups$rules
  if (is.null(read)) {
    read <- rep(TRUE, nrow(agents))
  }
  versioned <- claudebot_versioned(agents)
  rows <- function(line = integer(), warn = logical(),
                   sentence = character()) {
    data.frame(line = as.integer(line), warn = warn, sentence = sentence,
               stringsAsFactors = FALSE)
  }
  if (!any(versioned)) {
    return(rows())
  }
  reading <- paste0(
    "its crawl did not take a `ClaudeBot/1.0` group as its own ",
    "and followed `User-agent: *` (observed 2026-11-22), and RFC 9309's ",
    "product token holds only letters, '_' and '-' (section 2.2.1)."
  )
  # A line whose own group also names `ClaudeBot` or `*` still leaves
  # ClaudeBot in that group, so its sentence says the line does not name it.
  base <- paste0("ClaudeBot compares the whole value, so this line does not ",
                 "give it this group: ", reading)
  base_shared <- paste0("ClaudeBot compares the whole value, so this line ",
                        "does not name it: ", reading)
  lines <- agents$line[versioned]
  own <- !agents$cut & agents$key == "claudebot" & !agents$misnamed & read
  global <- groups$groups$group[groups$groups$global]
  if (!all(read)) {
    global <- global[global %in% agents$group[agents$global & read]]
  }
  if (truncated) {
    shared <- agents$group[versioned] %in% c(agents$group[own], global)
    return(rows(lines, TRUE, ifelse(
      shared,
      paste(base_shared, "The body was cut at max_bytes, so which group",
            "ClaudeBot gets is not stated."),
      paste(base, "The body was cut at max_bytes, so which group ClaudeBot",
            "gets instead is not stated.")
    )))
  }
  cut_groups <- unique(agents$group[versioned])
  if (any(own)) {
    taken <- unique(agents$group[own])
    where <- sprintf(paste0("ClaudeBot gets the group naming `ClaudeBot` at ",
                            "line %d instead"), agents$line[own][[1L]])
    via <- agents$line[own][match(cut_groups, agents$group[own])]
    where_shared <- sprintf(paste0("ClaudeBot still gets this group, through ",
                                   "line %d, which names `ClaudeBot`"), via)
    merged <- ", merged with the other groups naming `ClaudeBot`"
  } else if (length(global) > 0L) {
    taken <- global
    where <- "ClaudeBot gets the `User-agent: *` group instead"
    where_shared <- paste0("ClaudeBot still gets this group, through its ",
                           "`User-agent: *` line")
    merged <- ", merged with the other `User-agent: *` groups"
  } else {
    taken <- integer()
    where <- if (all(read)) {
      paste0("ClaudeBot gets no rules instead, as no group names it ",
             "and the file has no `User-agent: *` group")
    } else {
      paste0("ClaudeBot gets no rules instead, as no group in the first ",
             "512,000 bytes, all Google reads, names it or is ",
             "`User-agent: *`")
    }
    where_shared <- where
    merged <- ""
  }
  shared <- cut_groups %in% taken
  alone <- shared & length(taken) == 1L
  where <- rep(where, length(cut_groups))
  where[shared] <- paste0(rep_len(where_shared, length(cut_groups))[shared],
                          if (length(taken) > 1L) merged else "")
  live <- which(!rules$empty)
  by_group <- split(live, factor(rules$group[live]))
  disallow <- live[rules$type[live] == "disallow" &
                     rules$group[live] %in% cut_groups]
  paths <- lapply(rules$value[disallow], wildcard_witness_paths,
                  suffixes = FALSE)
  owner <- rep(rules$group[disallow], lengths(paths))
  flat <- as.character(unlist(paths, use.names = FALSE))
  bodies <- c(
    wildcard_witness_body(rules, live[rules$group[live] %in% taken]),
    vapply(as.character(cut_groups), function(g) {
      wildcard_witness_body(rules, by_group[[g]])
    }, "", USE.NAMES = FALSE)
  )
  own_open <- wildcard_witness_eval(bodies, match(owner, cut_groups) + 1L,
                                    flat)
  taken_open <- wildcard_witness_eval(bodies, rep(1L, length(flat)), flat)
  hit <- !own_open & taken_open
  witness <- flat[hit][match(cut_groups, owner[hit])]
  lead <- ifelse(shared, base_shared, base)
  sentence <- sprintf("%s %s; this group disallows nothing.", lead, where)
  has <- cut_groups %in% owner
  sentence[has] <- sprintf(paste0(
    "%s %s; no path this group disallows was found open to it there."
  ), lead[has], where[has])
  open <- !is.na(witness) & !shared
  sentence[open] <- sprintf(
    "%s %s, which allows '%s' that this group disallows.", lead[open],
    where[open], query_parameter_cap(witness[open], 40L)
  )
  open <- !is.na(witness) & shared
  sentence[open] <- sprintf(
    "%s %s; together they allow '%s' that this group disallows.", lead[open],
    where[open], query_parameter_cap(witness[open], 40L)
  )
  sentence[alone] <- sprintf(
    "%s %s; its access is the same as if this line named it.", lead[alone],
    where[alone]
  )
  at <- match(agents$group[versioned], cut_groups)
  rows(lines, rep(TRUE, length(lines)), sentence[at])
}

# Whether each User-agent line (`agents`, of validation_groups()) holds a
# versioned ClaudeBot value, as claudebot_versioned_rows() defines it.
claudebot_versioned <- function(agents) {
  rest <- substring(agents$name, nchar(agents$token, "bytes") + 1L)
  agents$cut & !agents$hidden & agents$key == "claudebot" &
    grepl("^/[vV]?[0-9]+(\\.[0-9]+)*$", rest)
}

# The user_agent_near_miss rows (ROBO-zinrdljp): a User-agent value that looks
# like a misspelling of a listed crawler (crawler_token_list(), plus the
# caller's `extra_crawlers`), so the group does not name that crawler. The
# matching rules are user_agent_near_miss_match()'s. Each row quotes the value
# as written, names the crawler, says which group it gets instead and what
# correcting the name would change for it. Both come from the crawler's own
# reader (user_agent_near_miss_reader()), which reads the whole file twice, as
# written and with this one value corrected (user_agent_near_miss_effect()).
# A warning when a path is open to the crawler as written and blocked once
# corrected; else info. Always info for a retired name (owner, 2026-12-02) and
# for a crawler whose operator says it generally ignores robots.txt
# (crawler_token_ignoring()), whose row states no group.
# A line whose value holds a second directive key is left to
# directive_in_value, and a value the crawler's own reader does take as its
# name (`YandexBo`, `Googlebot.`) draws no row. The group is not stated, and
# the row is info, where the reader cannot say: a body cut at max_bytes
# (`truncated`), as a group past the cut could name the crawler; a name
# outside RFC 9309's product-token letters (`MJ12bot`), which no matcher here
# takes; for ClaudeBot, a file that also names it with a version
# (claudebot_versioned()), which the claude reader takes as its name and its
# crawl did not (user_agent_cut says so); for Claude's reader, a body that is
# not valid UTF-8 (`claude_user` FALSE) or over its size limit; for Yandex, a
# fetched body (`fetched`) over 512,000 bytes, where the yandex ruleset allows
# every path; and a body Bing's parser refuses. `read` is FALSE for a
# User-agent line past Google's 512,000 bytes. `budget`: Inf tries every path
# (robots_validate_full()).
user_agent_near_miss_rows <- function(groups, raw_lines, bytes, read,
                                      extra_crawlers = NULL,
                                      truncated = FALSE, fetched = FALSE,
                                      claude_user = TRUE, nul_reading = "",
                                      budget = NULL) {
  agents <- groups$agents
  at <- which(!agents$global & !agents$hidden & nzchar(agents$value))
  if (length(at) == 0L) {
    return(ai_training_rows())
  }
  written <- agents$value
  # Compared as bytes: a value need not be valid text.
  Encoding(written) <- "bytes"
  values <- unique(written[at])
  crawlers <- validation_crawler_list(extra_crawlers)
  hit <- user_agent_near_miss_match(values, crawlers)
  found <- which(!is.na(hit))
  if (length(found) == 0L) {
    return(ai_training_rows())
  }
  table <- engine_reader_group_selection_v1()
  readers <- lapply(stats::setNames(nm = unique(hit[found])), function(k) {
    user_agent_near_miss_reader(crawlers$token[[k]], table)
  })
  hit[found] <- ifelse(
    user_agent_near_miss_selects(values[found],
                                 readers[as.character(hit[found])]),
    NA, hit[found]
  )
  crawler <- hit[match(written[at], values)]
  at <- at[!is.na(crawler)]
  crawler <- crawler[!is.na(crawler)]
  if (length(at) == 0L) {
    return(ai_training_rows())
  }
  reader <- readers[as.character(crawler)]
  token <- crawlers$token[crawler]
  kind <- vapply(reader, `[[`, "", "kind")
  claude <- vapply(reader, function(r) identical(r$preset, "claude"), NA)
  ignoring <- ascii_lower(token) %in% ascii_lower(crawler_token_ignoring())
  # Why no group is stated, the first reason that holds; NA where one is.
  unstated <- rep(NA_character_, length(at))
  # One past the bytes read is in a body Claude's fetcher refuses anyway.
  if (any(claudebot_versioned(agents))) {
    unstated[ascii_lower(token) == "claudebot"] <- paste0(
      "The file also names ClaudeBot with a version, which its crawl was ",
      "observed not to take as its name"
    )
  }
  unstated[kind == "yandex" & fetched & length(bytes) > 512000L] <-
    "Yandex reads no rule of a fetched file over 512,000 bytes"
  unstated[claude & length(bytes) > claude_refusal_limit_v1()] <-
    "The body is over 500,000 bytes, which Claude's fetcher refuses whole"
  unstated[claude & !claude_user] <- "The body is not valid UTF-8"
  unstated[!product_token_in_grammar_v1(token)] <- paste0(
    "The name holds a character outside RFC 9309's product token (section ",
    "2.2.1: ASCII letters, `_` and `-`)"
  )
  if (truncated) {
    unstated[] <- "The body was cut at max_bytes"
  }
  effect <- data.frame(
    unstated = unstated, where = NA_character_, read = TRUE,
    bingbot = FALSE, path = NA_character_, opens = NA, partial = FALSE,
    stringsAsFactors = FALSE
  )
  ask <- which(is.na(unstated) & !ignoring)
  if (length(ask) > 0L) {
    effect[ask, ] <- user_agent_near_miss_effect(
      groups, raw_lines, bytes, at[ask], reader[ask], read, budget
    )
  }
  retired <- crawlers$status[crawler] == "retired"
  warn <- !retired & !is.na(effect$opens) & !effect$opens
  ai_training_rows(
    agents$line[at], ifelse(warn, "warning", "info"), "user_agent_near_miss",
    "user-agent",
    user_agent_near_miss_message(
      agents$name[at], token, crawlers$operator[crawler],
      crawlers$purpose[crawler], retired, ignoring,
      reader, effect, ifelse(kind == "google", nul_reading, "")
    )
  )
}

# The user_agent_product_name rows (#55): a User-agent value that is exactly
# `Claude` in any ASCII case. The owner approved this name only. Claude-User
# was observed on 2026-12-07 not to take it as its name
# (design/reader-token-model.md, section 10). No crawl has answered it for
# ClaudeBot or Claude-SearchBot, so the message claims nothing about them and
# never advises deleting the line. `near_miss` holds the lines with a
# user_agent_near_miss row, which only an added crawler name can give such a
# value; they get no second row. A line holding a NUL before any comment is
# left out: Google's value ends there, and it is not all that was written.
# One row per group, on its first such line: user_agent_duplicate_in_group
# says of a repeat that it can be deleted. On a body cut at max_bytes
# (`truncated`) the rest may name ClaudeBot, which the advice says.
user_agent_product_name_rows <- function(agents, raw_lines,
                                         near_miss = integer(),
                                         truncated = FALSE) {
  # Matched as bytes: a value need not be valid text.
  letters_only <- !agents$hidden &
    grepl("^[A-Za-z]+$", agents$value, perl = TRUE, useBytes = TRUE)
  names_it <- function(name) {
    at <- which(letters_only)
    at <- at[ascii_lower(agents$value[at]) == name]
    nul <- vapply(raw_lines[agents$line[at]], function(line) {
      none <- length(line) + 1L
      match(as.raw(0L), line, nomatch = none) <
        match(charToRaw("#"), line, nomatch = none)
    }, NA)
    at[!nul]
  }
  at <- names_it("claude")
  at <- at[!duplicated(agents$group[at])]
  line <- setdiff(agents$line[at], near_miss)
  if (length(line) == 0L) {
    return(ai_training_rows())
  }
  crawler <- agents$line[names_it("claudebot")]
  ai_training_rows(
    line, "info", "user_agent_product_name", "user-agent",
    paste0(
      "`Claude` is a product name; the crawler is called `ClaudeBot`. ",
      if (length(crawler) > 0L) {
        sprintf("The file also names `ClaudeBot`, at line %d.", crawler[[1L]])
      } else {
        paste0(
          if (truncated) {
            paste0("The body was cut at max_bytes, so check first that the ",
                   "rest does not name it. ")
          },
          "If this group is meant for it, add a `User-agent: ClaudeBot` line ",
          "next to this one."
        )
      },
      " Whether ClaudeBot takes `Claude` as its name too is not known, so ",
      "keep this line. Claude-User and Claude-SearchBot are separate names: ",
      "Claude-User was observed not to take `Claude` as its name, and ",
      "whether Claude-SearchBot does is not known."
    )
  )
}

# The row of `crawlers` each of `values` (distinct User-agent values, marked
# "bytes") is a near miss of, NA for none. The rules are the owner's of
# 2026-12-02:
# 1. Both sides are folded: ASCII case, `-`, `_`, `.`, spaces, and the Unicode
#    dashes and spaces of validation_lookalike_code_points, are dropped. A
#    value with any other byte outside ASCII has no near miss.
# 2. A value that is a listed name in any ASCII case, or folds to a "silent"
#    one, has none. Nor has one holding `/` or ending in `*` or `+`:
#    user_agent_cut reports those.
# 3. A value that folds to a target is a near miss of it (`ChatGPTUser`).
# 4. Any other is one when validation_near_miss() finds one target a single
#    edit away with the same first character (`Bingbto`), unless it ends in a
#    space and a version (`GPTBot 1`), also user_agent_cut's. Two such targets
#    that fold differently give none.
# Of targets that fold alike, which only a caller's names can be, the one
# nearest the value as written counts, the first listed on a tie. The list is
# folded once, and adist(), in C, picks the pairs worth the exact distance:
# two Levenshtein edits cover one swap.
user_agent_near_miss_match <- function(values, crawlers) {
  ascii <- !grepl("[^\\x01-\\x7F]", values, perl = TRUE, useBytes = TRUE)
  plain <- user_agent_near_miss_ascii(values)
  low <- plain
  low[!is.na(plain)] <- ascii_lower(plain[!is.na(plain)])
  fold <- function(x) gsub("[-_. ]", "", x)
  folded <- fold(low)
  target <- which(crawlers$role == "target")
  listed <- ascii_lower(crawlers$token)
  target_fold <- fold(listed[target])
  silent_fold <- fold(listed[crawlers$role == "silent"])
  open <- !is.na(plain) & !(ascii & low %in% listed) &
    !folded %in% silent_fold &
    !grepl("/", plain, fixed = TRUE) & !grepl("[*+]$", plain)
  near <- rep(NA_character_, length(values))
  same <- open & folded %in% target_fold
  near[same] <- folded[same]
  rest <- which(open & !same & !grepl(" [vV]?[0-9]+([.][0-9]+)*$", plain))
  size <- nchar(folded)
  by_first <- split(rest, substr(folded[rest], 1L, 1L))
  names <- unique(target_fold)
  pairs <- lapply(names, function(name) {
    candidate <- by_first[[substr(name, 1L, 1L)]]
    candidate <- candidate[abs(size[candidate] - nchar(name)) <= 1L]
    if (length(candidate) > 0L) {
      candidate <- candidate[utils::adist(folded[candidate], name)[, 1L] <= 2]
    }
    candidate
  })
  value <- unlist(pairs)
  name <- rep(names, lengths(pairs))
  for (group in split(seq_along(value), value)) {
    hit <- validation_near_miss(folded[[value[[group[[1L]]]]]], name[group],
                                fold_separators = TRUE)
    if (!is.null(hit)) {
      near[[value[[group[[1L]]]]]] <- hit
    }
  }
  out <- target[match(near, target_fold)]
  shared <- near %in% target_fold[duplicated(target_fold)]
  out[shared] <- vapply(which(shared), function(i) {
    rows <- target[target_fold == near[[i]]]
    away <- vapply(listed[rows], function(name) {
      validation_osa_distance(charToRaw(low[[i]]), charToRaw(name))
    }, integer(1L))
    rows[[which.min(away)]]
  }, integer(1L))
  out
}

# Each value with its Unicode dashes and spaces
# (validation_lookalike_code_points) as the ASCII they resemble; NA when it is
# not valid UTF-8. Any other character outside ASCII stays, so the value folds
# to no listed name and validation_near_miss() refuses it.
user_agent_near_miss_ascii <- function(values) {
  table <- validation_lookalike_code_points
  table <- table[table$kind == "space" | table$ascii %in% c("-", "_"), ]
  odd <- grepl("[^\\x01-\\x7F]", values, perl = TRUE, useBytes = TRUE)
  values[odd] <- vapply(values[odd], function(value) {
    points <- utf8ToInt(rawToChar(charToRaw(value)))
    at <- match(points, table$point)
    points[!is.na(at)] <- utf8ToInt(paste(table$ascii[at[!is.na(at)]],
                                          collapse = ""))
    intToUtf8(points)
  }, "", USE.NAMES = FALSE)
  values
}

# How the crawler named `token` reads a file, from the package's own record
# (`table`, engine_reader_group_selection_v1()):
# - `kind`: the matcher, "google", "bing" or "yandex". A crawler with no
#   record is read by Google's, which picks a group as RFC 9309 section 2.2.1
#   does: the package's RFC 9309 matcher takes over a second to read a file
#   of 20,000 rules once, and each row needs two readings.
# - `preset`: the agent reader whose URL steps apply, NULL for none.
# - `name`: the crawler, and `token`: the name it goes by, another one for
#   ChatGPT-User (OAI-SearchBot) and GoogleAgent-URLContext (Google-Extended).
# - `parent`: the name it falls back to, NA for none. A Yandex robot with no
#   profile falls back to a `Yandex` group, as Yandex documents (group note N3
#   of reader_group_note_v1()).
# - `star`: whether it falls back to `User-agent: *`.
# - `recorded`: FALSE where Google's matcher only stands in.
user_agent_near_miss_reader <- function(token, table) {
  low <- ascii_lower(token)
  row <- which(table$token_class == "recorded" &
                 ascii_lower(table$robots_product_token) == low)
  if (length(row) > 0L) {
    row <- table[row[[1L]], ]
    return(list(
      kind = if (row$reader %in% c("bing", "yandex")) row$reader else "google",
      preset = if (row$reader %in% agent_preset_ids_v1()) row$reader,
      name = token, token = row$matcher_token, parent = row$parent_token,
      star = row$group_selection != "exact_only", recorded = TRUE
    ))
  }
  yandex <- startsWith(low, "yandex")
  list(kind = if (yandex) "yandex" else "google", preset = NULL, name = token,
       token = token, parent = if (yandex) "Yandex" else NA_character_,
       star = TRUE,
       recorded = yandex || low %in% ascii_lower(validation_google_tokens()))
}

# Whether each value is, for the near miss's own crawler (`readers`, one per
# value), a name it takes after all: the token Google's matcher reads from it,
# or, for Bing's and Yandex's cores, a group they select in a file of that one
# group.
user_agent_near_miss_selects <- function(values, readers) {
  kind <- vapply(readers, `[[`, "", "kind")
  name <- vapply(readers, `[[`, "", "name")
  out <- rep(FALSE, length(values))
  google <- kind == "google"
  out[google] <- ascii_lower(validation_agent_readings(
    lapply(values[google], charToRaw)
  )) == ascii_lower(name[google])
  for (core in c("bing", "yandex")) {
    rows <- which(kind == core)
    if (length(rows) > 0L) {
      tokens <- unique(name[rows])
      read <- user_agent_near_miss_core(core)$parse(
        lapply(values[rows], function(value) {
          c(charToRaw("User-agent: "), charToRaw(value),
            charToRaw("\nDisallow: /\n"))
        }), tokens
      )
      out[rows] <- vapply(seq_along(rows), function(k) {
        length(read[[k]]$selected[[match(name[rows[[k]]], tokens)]]) > 0L
      }, NA)
    }
  }
  out
}

# The vendored core of `kind`: its parse inventory and its evaluator. Bing's
# inventory is read once per reading its crawlers need: Bingbot and AdIdxBot
# obey different misspelled field names (ROBO-tteivedo). Each reading gives
# its own crawlers' `selected`; `groups` and `rules` are the first's, so a
# caller that uses them asks for one crawler where the two differ.
user_agent_near_miss_core <- function(kind) {
  if (kind == "bing") {
    list(parse = function(bodies, tokens) {
      reading <- bing_token_reading(tokens)
      parsed <- lapply(unique(reading), function(own) {
        bing_parse_inventory(bodies, tokens[reading == own])
      })
      lapply(seq_along(bodies), function(k) {
        out <- parsed[[1L]][[k]]
        selected <- vector("list", length(tokens))
        for (r in seq_along(parsed)) {
          selected[reading == unique(reading)[[r]]] <- parsed[[r]][[k]]$selected
        }
        out$selected <- selected
        out
      })
    }, evaluate = bing_evaluate_batch)
  } else {
    list(parse = yandex_parse_inventory,
         evaluate = yandex_evaluate_checked_batch)
  }
}

# What each misspelled line (`at`, rows of `groups$agents`) does to its
# crawler (`readers`, one per line): `unstated`, why no group is stated (NA);
# `where`, the clause naming the group the crawler gets; `read`, whether its
# reader reads the line at all; `bingbot`, whether only Bingbot of Bing's
# crawlers reads it, for its field name; and
# user_agent_near_miss_compare()'s `path`,
# `opens` and `partial`. Lines that misspell one crawler in one group, as its
# reader groups the lines, put one question, unless a line holds a NUL, which
# readers treat differently.
user_agent_near_miss_effect <- function(groups, raw_lines, bytes, at,
                                        readers, read, budget = NULL) {
  out <- data.frame(
    unstated = rep(NA_character_, length(at)), where = NA_character_,
    read = TRUE, bingbot = FALSE, path = NA_character_, opens = NA,
    partial = FALSE, stringsAsFactors = FALSE
  )
  kinds <- vapply(readers, `[[`, "", "kind")
  # Where Bing's two crawlers read the file differently, each is a reader of
  # its own (ROBO-tteivedo).
  asked <- kinds
  if (!is.null(groups$bing_crawlers)) {
    bing <- kinds == "bing"
    asked[bing] <- paste("bing", vapply(readers[bing], `[[`, "", "name"))
  }
  for (unit in unique(asked)) {
    rows <- which(asked == unit)
    kind <- kinds[[rows[[1L]]]]
    name <- vapply(readers[rows], `[[`, "", "name")
    crawlers <- readers[rows][!duplicated(name)]
    crawler <- match(name, unique(name))
    line <- groups$agents$line[at[rows]]
    view <- if (kind == "google") {
      user_agent_near_miss_google(groups, bytes, crawlers, read)
    } else {
      user_agent_near_miss_native(groups, bytes, crawlers, kind)
    }
    out$unstated[rows] <- view$unstated[crawler]
    out$where[rows] <- view$where[crawler]
    group <- view$group[match(line, view$line)]
    out$read[rows] <- !is.na(group)
    if (kind == "bing" && !is.null(groups$bing_crawlers)) {
      out$bingbot[rows] <- is.na(group) &
        groups$bing_crawlers$bingbot[line] == "agent"
    }
    nul <- vapply(raw_lines[line], function(b) any(b == as.raw(0L)), NA)
    key <- paste(crawler, group, ifelse(nul, line, ""))
    ask <- which(!is.na(group) & is.na(out$unstated[rows]) & !duplicated(key))
    if (length(ask) == 0L) {
      next
    }
    found <- user_agent_near_miss_compare(
      raw_lines, bytes, line[ask], groups$agents$value[at[rows[ask]]],
      crawlers, crawler[ask], group[ask], view, kind,
      1 / length(unique(asked)), budget
    )
    to <- match(key, key[ask])
    out$path[rows] <- found$path[to]
    out$opens[rows] <- found$opens[to]
    out$partial[rows] <- found$partial[to] & !is.na(to)
  }
  out
}

# How Google's matcher groups the file for `crawlers` (readers of that kind):
# `line` and `group`, each User-agent line inside its window and that line's
# group; `rules`, the `group` and `value` of each rule; and per crawler
# `unstated` (NA), `where`, `got` (the groups it gets), `match` (the groups
# whose rules one reading matches, for the cost) and `token` (the name to ask
# for). Which tier decides is the matcher's own answer. It matches the `*`
# rules too whatever the tier, and all of it again for a parent.
user_agent_near_miss_google <- function(groups, bytes, crawlers, read) {
  agents <- groups$agents
  named <- agents$key
  named[agents$global] <- "*"
  named[!read] <- ""
  n <- length(crawlers)
  tier <- user_agent_near_miss_ask(
    "google", list(bytes), rep(1L, n), crawlers,
    vapply(crawlers, `[[`, "", "token"), rep("https://example.com/", n)
  )$tier
  picked <- lapply(seq_len(n), function(k) {
    wanted <- c(own = crawlers[[k]]$token, parent = crawlers[[k]]$parent,
                star = "*")[tier[[k]]]
    which(named == ascii_lower(wanted))
  })
  list(
    line = agents$line[read], group = agents$group[read],
    rules = groups$rules[c("group", "value")],
    unstated = rep(NA_character_, n),
    where = vapply(seq_len(n), function(k) {
      user_agent_near_miss_where(
        crawlers[[k]], tier[[k]], agents$line[picked[[k]]],
        length(unique(agents$group[picked[[k]]])),
        has_star = "*" %in% named, all_read = all(read)
      )
    }, ""),
    got = lapply(picked, function(i) unique(agents$group[i])),
    match = lapply(crawlers, function(crawler) {
      names <- c(crawler$token, "*",
                 if (!is.na(crawler$parent)) c(crawler$parent, "*"))
      unlist(lapply(ascii_lower(names), function(name) {
        unique(agents$group[named == name])
      }))
    }),
    token = vapply(crawlers, `[[`, "", "token")
  )
}

# user_agent_near_miss_google() for Bing's or Yandex's own core (`kind`),
# which groups the lines of the file and picks each crawler's group itself. A
# Yandex robot with no profile that no group names is asked for as `Yandex`
# where a group is named so. The core then reads `Yandex` as YandexBot, whose
# longer names win over a `Yandex` group: with such a group in the file too,
# no group is stated. Bing's parser may refuse a body: then none is either.
user_agent_near_miss_native <- function(groups, bytes, crawlers, kind) {
  core <- user_agent_near_miss_core(kind)
  n <- length(crawlers)
  token <- vapply(crawlers, `[[`, "", "token")
  parent <- vapply(crawlers, `[[`, "", "parent")
  tokens <- unique(c(token, stats::na.omit(parent)))
  parsed <- core$parse(list(bytes), tokens)[[1L]]
  if (is.null(parsed$groups)) {
    return(list(
      line = groups$agents$line, group = groups$agents$group,
      unstated = rep("The package's Bing parser refuses this body", n),
      where = rep(NA_character_, n)
    ))
  }
  held <- unlist(lapply(parsed$groups$group_agents, function(values) {
    vapply(values, function(v) paste(ascii_lower_raw_v1(v), collapse = ""),
           "")
  }))
  hex <- function(x) paste(charToRaw(x), collapse = "")
  root <- lapply(tokens, function(x) charToRaw("/"))
  tier <- core$evaluate(list(bytes), rep(1L, length(tokens)), tokens,
                        root)$selection_tier
  how <- c(named = "own", wildcard = "star", none = "none")[tier]
  how <- unname(how[match(token, tokens)])
  fall <- !is.na(parent) & how != "own" & hex("yandex") %in% held
  how[fall] <- "parent"
  token[fall] <- parent[fall]
  longer <- vapply(7:13, function(size) {
    hex(substr("yandexbot/3.0", 1L, size))
  }, "")
  start <- parsed$selected[match(token, tokens)]
  rules <- match(parsed$rules$line, groups$rules$line)
  rules <- data.frame(
    group = match(parsed$rules$group_id, parsed$groups$group_id),
    value = groups$rules$value[rules], stringsAsFactors = FALSE
  )
  list(
    line = unlist(parsed$groups$agent_lines),
    group = rep(seq_along(parsed$groups$line),
                lengths(parsed$groups$agent_lines)),
    rules = rules[!is.na(rules$group) & !is.na(rules$value) &
                    nzchar(rules$value), ],
    unstated = ifelse(
      fall & any(longer %in% held),
      paste0("The file names both `Yandex` and YandexBot, which the package's ",
             "Yandex matcher does not tell apart for this robot"),
      NA_character_
    ),
    where = vapply(seq_len(n), function(k) {
      user_agent_near_miss_where(crawlers[[k]], how[[k]], start[[k]],
                                 length(start[[k]]),
                                 has_star = hex("*") %in% held)
    }, ""),
    got = lapply(start, match, parsed$groups$line),
    match = lapply(start, match, parsed$groups$line),
    token = token
  )
}

# What correcting one value changes for its crawler. Question `i` is the
# User-agent value `value[[i]]` on `line[[i]]`, which misspells
# `crawlers[[crawler[[i]]]]` in `group[[i]]` of `view`. The crawler's reader
# reads each candidate path in the file as written and in the file with the
# bytes of that one value replaced by the listed name. `path` and `opens`: the
# first path open as written and blocked once corrected (FALSE), else the
# first the other way round (TRUE), else NA. `partial`: not every path was
# tried.
# The work is bounded, as a file can hold 20,000 rules in one group, 5,000
# misspellings or rules of 16,000 bytes: at most 5 MB of corrected files (one
# at least) and 1.5e9 units of reading, shared evenly by the matchers asked
# (`share`, this one's part) and then by the files. A unit is about a
# nanosecond of an unoptimized build. Each path is charged before it is built
# or read, by the bytes its readings may compare
# (user_agent_near_miss_rule_cost()) and by its own length; `/` is always
# tried. A `budget` of Inf lifts both.
user_agent_near_miss_compare <- function(raw_lines, bytes, line, value,
                                         crawlers, crawler, group, view,
                                         kind, share = 1, budget = NULL) {
  n <- length(line)
  size <- length(bytes)
  by_group <- split(view$rules$value, view$rules$group)
  rules_of <- function(g) {
    as.character(unlist(by_group[as.character(g)], use.names = FALSE))
  }
  # One path of P bytes costs `once` + `each` * P, over both readings. The
  # steps of an agent reader cost more than most matching.
  rule <- user_agent_near_miss_rule_cost(view$rules$value, kind)
  total <- function(cost) {
    by <- numeric(max(view$group))
    sums <- vapply(split(cost, view$rules$group), sum, 0)
    to <- match(seq_along(by), names(sums), nomatch = 0L)
    by[to > 0L] <- sums[to]
    other <- vapply(view$match, function(g) sum(by[g]), 0)
    by[group] + 2 * other[crawler]
  }
  lines <- 20 * length(raw_lines) + 10 * sum(lengths(raw_lines[view$line]))
  steps <- !vapply(crawlers, function(r) is.null(r$preset), NA)[crawler]
  once <- total(rule$once) + 2 * lines + ifelse(steps, 2e5, 5e4)
  each <- total(rule$each) + ifelse(steps, 1700, 120)
  units <- if (identical(budget, Inf)) Inf else 1.5e9 * share
  root <- once + each
  tried <- if (identical(budget, Inf)) n else {
    max(1, floor(min(n, 5e6 * share / size, sum(cumsum(root) <= units / 2))))
  }
  left <- (units - sum(root[seq_len(tried)])) / tried
  candidates <- lapply(seq_len(tried), function(i) {
    user_agent_near_miss_paths(
      rules_of(group[[i]]), rules_of(view$got[[crawler[[i]]]]), left,
      once[[i]], each[[i]],
      strips = identical(crawlers[[crawler[[i]]]]$preset, "claude")
    )
  })
  out <- data.frame(path = rep(NA_character_, n), opens = NA, partial = TRUE,
                    stringsAsFactors = FALSE)
  # Read in batches of at most 20 MB of corrected files.
  batch <- (seq_len(tried) - 1) %/% max(1, 2e7 %/% size)
  for (asked in split(seq_len(tried), batch)) {
    fixed <- user_agent_near_miss_corrected(
      raw_lines, bytes, line[asked], value[asked],
      vapply(crawlers[crawler[asked]], `[[`, "", "name")
    )
    paths <- lapply(candidates[asked], `[[`, "paths")
    of <- rep(seq_along(asked), lengths(paths))
    who <- crawler[asked][of]
    path <- unlist(paths)
    url <- user_agent_near_miss_urls(path, crawlers[who])
    # A path is read once per crawler in the file as written.
    pair <- paste(who, path)
    once <- which(!duplicated(pair))
    open <- user_agent_near_miss_ask(
      kind, c(list(bytes), fixed), c(rep(1L, length(once)), of + 1L),
      crawlers[who[c(once, seq_along(of))]],
      c(view$token[who[once]],
        vapply(crawlers[who], `[[`, "", "token")),
      url[c(once, seq_along(of))],
      fallback = view$token[who[c(once, seq_along(of))]]
    )$allowed
    before <- open[seq_along(once)][match(pair, pair[once])]
    after <- open[length(once) + seq_along(of)]
    closes <- which(before & !after)
    opens <- which(!before & after)
    first <- c(closes, opens)[match(seq_along(asked), of[c(closes, opens)])]
    out$path[asked] <- path[first]
    out$opens[asked] <- ifelse(is.na(first), NA, !before[first])
    out$partial[asked] <- !vapply(candidates[asked], `[[`, NA, "all") |
      seq_along(asked) %in% of[is.na(before) | is.na(after)]
  }
  out
}

# What matching each rule of `value` against one path of P bytes costs, as
# `once` + `each` * P units, for the matcher of `kind`. The constants are the
# highest measured per byte, so a long rule is never undercharged:
# - Google's keeps every position a `*` leaves open, so a rule costs its
#   length past its first `*` times the path's.
# - Bing's builds the pattern again for each path, and then tries a literal
#   after a `*` at each position, so its longest such literal counts.
# - Yandex's is linear in both.
user_agent_near_miss_rule_cost <- function(value, kind) {
  size <- nchar(value, "bytes")
  bare <- gsub("*", "", value, fixed = TRUE, useBytes = TRUE)
  stars <- size - nchar(bare, "bytes")
  star <- stars > 0L
  if (kind == "google") {
    first <- regexpr("*", value, fixed = TRUE, useBytes = TRUE)
    return(list(once = rep(300, length(value)),
                each = 21 + 5 * star * (size - first + 1)))
  }
  if (kind == "bing") {
    longest <- vapply(
      strsplit(value, "*", fixed = TRUE, useBytes = TRUE),
      function(parts) max(0L, nchar(parts[-1L], "bytes")), 0L
    )
    return(list(once = 600 + 30 * size + 700 * stars, each = 8 * longest))
  }
  list(once = 100 + star * (340 * stars + 20 * size), each = 2 + 20 * star)
}

# The candidate paths of one question: `/`, then those of the rules of the
# misspelled group (`mine`) and of the group the crawler gets (`got`) in turn,
# bare first and then with suffixes (wildcard_witness_paths()). For a reader
# that `strips` one trailing `/`, as Claude's does, a path ending in `/` is
# then also tried with a second one: only `/a//` reaches `Disallow: /a/$`
# there. A path of P bytes costs `once` + `each` * P of the `left` units, and
# one with a `/.` its URL steps. In each pass the cheapest rules are taken
# first, the paths keeping the file's order; a rule that does not fit has no
# path built. `all`: whether none was left out.
user_agent_near_miss_paths <- function(mine, got, left, once, each,
                                       strips = FALSE) {
  mine <- unique(mine)
  got <- unique(got)
  rules <- unique(c(mine, got)[order(c(seq_along(mine), seq_along(got)))])
  size <- nchar(rules, "bytes") + 1
  bases <- 1 + grepl("*", rules, fixed = TRUE)
  dots <- grepl("/[*]*[.]", rules, useBytes = TRUE)
  more <- ifelse(endsWith(rules, "$"), 1, 3) +
    (strips & grepl("/[*]*[$]?$", rules, useBytes = TRUE))
  charge <- function(count, size) {
    count * (once + each * size + dots * (6e4 + 300 * size))
  }
  fits <- function(cost, left) {
    by <- order(cost)
    out <- logical(length(cost))
    out[by] <- cumsum(cost[by]) <= left
    out
  }
  build <- function(rules, suffixes) {
    as.character(unlist(lapply(rules, wildcard_witness_paths,
                               suffixes = suffixes)))
  }
  cost <- charge(bases, size)
  first <- fits(cost, left)
  second <- fits(charge(bases * more, size + 2), left - sum(cost[first]))
  bare <- build(rules[first], FALSE)
  longer <- build(rules[second], TRUE)
  if (strips) {
    longer <- c(longer, paste0(longer[endsWith(longer, "/")], "/"))
  }
  list(paths = unique(c("/", bare, longer)), all = all(first, second))
}

# The file with the value on one line replaced by `name`, one file per line:
# the first copy of the value after the line's first colon, or after its key's
# first blank where no colon comes before a `#` (Google reads
# `User-agent GTBot` too).
user_agent_near_miss_corrected <- function(raw_lines, bytes, line, value,
                                           name) {
  last <- validation_line_last_byte(bytes, line)
  lapply(seq_along(line), function(i) {
    text <- raw_lines[[line[[i]]]]
    start <- last[[i]] - length(text)
    text <- text[seq_len(match(as.raw(0L), text, length(text) + 1L) - 1L)]
    text <- sub("#.*", "", rawToChar(text), useBytes = TRUE)
    key <- regexpr(":", text, fixed = TRUE, useBytes = TRUE)
    if (key < 0L) {
      key <- regexpr("[^ \t][ \t]", text, useBytes = TRUE)
    }
    copies <- gregexpr(value[[i]], text, fixed = TRUE, useBytes = TRUE)[[1L]]
    from <- start + copies[copies > key][[1L]]
    c(bytes[seq_len(from - 1L)], charToRaw(name[[i]]),
      bytes[-seq_len(from - 1L + nchar(value[[i]], "bytes"))])
  })
}

# The URL each crawler's reader matches for each path: an agent reader applies
# its own URL steps, and any other removes dot segments, as
# robots_evaluate_text_v1() does by default. Nothing else in a witness path
# changes there, so only a path with a `/.` is sent through.
user_agent_near_miss_urls <- function(path, readers) {
  url <- paste0("https://example.com", path)
  steps <- vapply(readers, function(r) {
    if (is.null(r$preset)) "rfc3986" else r$preset
  }, "")
  steps[steps == "rfc3986" & !grepl("/.", path, fixed = TRUE)] <- ""
  for (step in setdiff(steps, "")) {
    rows <- steps == step
    url[rows] <- preprocess_matcher_url_v1(url[rows], step)$matcher_url
  }
  url
}

# Puts each row's URL to the matcher of `kind`, for the crawler `readers[[i]]`
# under the name `token[[i]]` and the body `bodies[[ids[[i]]]]`; each body is
# parsed once. `allowed` is NA where a core refuses the row; `tier` (Google's
# only) is "own", "parent", "star" or "none".
user_agent_near_miss_ask <- function(kind, bodies, ids, readers, token, url,
                                     fallback = token) {
  if (kind != "google") {
    extract <- if (kind == "bing") {
      bing_extract_request_target
    } else {
      yandex_extract_request_target
    }
    url <- lapply(url, matcher_target_bytes_v1, extract)
    evaluate <- user_agent_near_miss_core(kind)$evaluate
    found <- evaluate(bodies, ids, token, url)
    allowed <- found$url_decision
    # A NUL after the corrected value can leave the robot without a group of
    # its own; it then still takes the group it fell back to.
    again <- which(fallback != token & found$selection_tier != "named")
    if (length(again) > 0L) {
      allowed[again] <- evaluate(bodies, ids[again], fallback[again],
                                 url[again])$url_decision
    }
    return(list(allowed = allowed))
  }
  # Google's window, as google_evaluate_batch_v1() applies it.
  strings <- vapply(bodies, function(body) {
    if (length(body) > 512000L) {
      lines <- complete_lines_prefix(body[seq_len(512001L)])
      body <- lines[seq_len(min(length(lines), 512000L))]
    }
    matcher_string_v1(body)
  }, "")
  parent <- vapply(readers, `[[`, "", "parent", USE.NAMES = FALSE)
  found <- robotstxtr_google_eval_batch_(
    bodies = strings,
    per_row = list(
      ids = as.integer(ids), agents = token, urls = lapply(url, charToRaw),
      parents = ifelse(is.na(parent), "", parent),
      ignore_global = !vapply(readers, `[[`, NA, "star", USE.NAMES = FALSE)
    )
  )
  list(allowed = found$allowed,
       tier = c("none", "own", "parent", "star")[found$group + 1L])
}

# The clause saying which group the crawler of `reader` gets: `how` is "own",
# "parent", "star" or "none", `lines` the User-agent lines that say so and
# `merged` how many groups they are in. `has_star`: the file has a `*` group
# the reader reads; `all_read`: no User-agent line lies past Google's window.
# Google's matcher answers "star" also where the file has no such group.
user_agent_near_miss_where <- function(reader, how, lines, merged,
                                       has_star = TRUE, all_read = TRUE) {
  more <- if (merged > 1L) ", merged with the others like it" else ""
  if (length(lines) == 0L) {
    return(paste0(
      "no rules, as no group ",
      if (!all_read) "in the first 512,000 bytes, all Google reads, ",
      "names ",
      if (reader$token == reader$name) "it" else {
        sprintf("`%s`", reader$token)
      },
      if (reader$star) {
        " or is `User-agent: *`"
      } else if (has_star) {
        " and it ignores `User-agent: *`"
      }
    ))
  }
  named <- if (how == "parent") reader$parent else reader$token
  clause <- if (how == "star") {
    "the `User-agent: *` group"
  } else if (how == "own" && reader$kind != "google") {
    "its own group"
  } else {
    sprintf("the group naming `%s`", named)
  }
  sprintf("%s at line %d%s%s", clause, lines[[1L]], more,
          if (how == "parent" && reader$kind == "yandex") {
            ", as Yandex documents for its robots"
          } else {
            ""
          })
}

# The message of each row: the value as `raw_text` shows it, the crawler, the
# group it gets, what correcting the name changes (`effect`,
# user_agent_near_miss_effect()), whose reading that is where the package has
# no record of the crawler, and the fix.
user_agent_near_miss_message <- function(value, token, operator, purpose,
                                         retired, ignoring, readers, effect,
                                         nul_reading) {
  kind <- vapply(readers, `[[`, "", "kind")
  goes_by <- vapply(readers, `[[`, "", "token")
  star <- vapply(readers, `[[`, NA, "star")
  lead <- sprintf(paste0("User-agent value '%s' looks like a misspelling of ",
                         "`%s`, so this line does not name that crawler."),
                  query_parameter_cap(value, 64L), token)
  path <- query_parameter_cap(ifelse(is.na(effect$path), "", effect$path),
                              40L)
  change <- rep(paste0("No difference was found for it between the file as ",
                       "written and with the name corrected."), length(token))
  closes <- !is.na(effect$opens) & !effect$opens
  change[closes] <- sprintf(
    "It may fetch '%s' as written, and may not once the name is corrected.",
    path[closes]
  )
  opens <- !is.na(effect$opens) & effect$opens
  change[opens] <- sprintf(
    paste0("It may not fetch '%s' as written, and correcting the name would ",
           "open that path to it."), path[opens]
  )
  partial <- effect$partial & !closes
  change[partial] <- paste(change[partial],
                           "The file is long, so only part of it was tried.")
  unread <- !effect$read
  change[unread] <- ifelse(
    kind[unread] == "google",
    paste("This line lies past the first 512,000 bytes, which is all that is",
          "read of a file for it."),
    sprintf("%s does not read this line at all, whatever name it holds.",
            ifelse(kind[unread] == "bing", "Bing", "Yandex"))
  )
  change[unread & effect$bingbot] <- paste(
    "Bing does not read this line for it, whatever name it holds: of its",
    "crawlers, only Bingbot obeys this misspelled field name."
  )
  said <- sprintf("%s gets %s. %s", token, effect$where, change)
  said <- ifelse(
    vapply(readers, `[[`, NA, "recorded"), said,
    paste0(said, " The package has no record of how it reads a file, so this ",
           "is the reading of Google's matcher, with RFC 9309's choice of ",
           "group (section 2.2.1).")
  )
  unstated <- !is.na(effect$unstated)
  said[unstated] <- sprintf("%s, so which group %s gets is not stated.",
                            effect$unstated[unstated], token[unstated])
  said[ignoring] <- sprintf(
    paste0("%s states that this crawler generally ignores robots.txt, so a ",
           "correct name may change nothing."), operator[ignoring]
  )
  fix <- sprintf(" Write `%s` if that crawler is meant.", token)
  other <- goes_by != token
  fix[other] <- sprintf(
    " Naming `%s` would not bind it either: it obeys a group naming `%s`%s.",
    token[other], goes_by[other],
    ifelse(star[other], ", else `User-agent: *`", " only")
  )
  fix[retired] <- sprintf(" `%s` is a retired name.", token[retired])
  known <- purpose != "unknown"
  uses <- gsub("|", ", ", purpose[known], fixed = TRUE)
  verb <- ifelse(grepl("|", purpose[known], fixed = TRUE),
                 "purposes are ", "purpose is ")
  lead[known] <- paste0(lead[known], " Its listed ", verb, uses, ".")
  paste0(lead, " ", said, nul_reading, fix)
}

# The AI vendors' robots.txt tokens the AI-reader rows read (ROBO-frmysrfv;
# design/ai-reader-validation-rules.md §3, §6 and §8,
# design/reader-token-model.md §2.2 and §7, design/engine-profiles.md §5 for
# Google), one row per token: `vendor` as the messages name it, `token` as
# documented spelled, `role` (training, search, user-triggered or control)
# and `behavior`, what that evidence records the token's crawler doing with
# robots.txt groups, with its tier, or NA where it records nothing (the row
# then says "untested"). Kept as data: new evidence edits or adds a row, and
# the checks read only this table.
ai_reader_tokens <- function() {
  data.frame(
    vendor = rep(c("Anthropic", "OpenAI", "Google"), c(3L, 3L, 2L)),
    token = c("ClaudeBot", "Claude-SearchBot", "Claude-User",
              "GPTBot", "OAI-SearchBot", "ChatGPT-User",
              "Googlebot", "Google-Extended"),
    role = c("training", "search", "user-triggered",
             "training", "search", "user-triggered",
             "search", "control"),
    behavior = c(
      paste0("obeys its own group, else `*`, but read three file shapes ",
             "otherwise than Google, each time towards fetching (observed ",
             "on its crawl, 2026-11-22)"),
      paste0("did not follow a `User-agent: ClaudeBot` group (observed ",
             "2026-11-23); whether it obeys `*` or its own group is ",
             "untested"),
      "obeys its own group, else `*` (observed)",
      "obeys its own group, else `*` (observed on its crawl, 2026-11-16)",
      NA_character_,
      paste0("obeys only a group naming `OAI-SearchBot`, never its own or ",
             "`*` (observed)"),
      "obeys its own group, else `*` (documented by Google)",
      # Gemini's user fetcher is not a row of its own: a group naming it
      # was measured not to bind it (ROBO-vawdllds, rendering/google.md).
      paste0("is a control token with no crawler of its own (documented by ",
             "Google); Gemini's user fetcher, GoogleAgent-URLContext, obeys ",
             "a `Google-Extended` group, else `*` (inferred from cases ",
             "observed 2026-11-20, 2026-12-08 and 2026-12-09)")
    ),
    stringsAsFactors = FALSE
  )
}

# The AI-reader group rows (ROBO-frmysrfv), read on Google's reading of the
# User-agent lines, the one the package's `chatgpt`, `claude` and `gemini`
# readers use: a line names a token when Google's matcher reads that token
# from the value (`agents$key`, ASCII case-insensitive, RFC 9309 section
# 2.2.1), so `chatgpt-user` and `ChatGPT-User/1.0` name ChatGPT-User. A line
# whose token runs on into a glued directive key (`misnamed`) names no crawler.
# `read` (one per User-agent line, TRUE where the line ends inside Google's
# 512,000 bytes) keeps a line past them out of all three checks: Google does
# not read it.
# - named_group_not_obeyed (warning): one per file, on the first
#   ChatGPT-User line of the first group naming ChatGPT-User and not
#   OAI-SearchBot, with a count of the other such groups, so a file of many
#   such groups is not flooded. Its second sentence is observed beside a
#   separate OAI-SearchBot group too (AGEN-ypakknxh, ROBO-ljqhrlgx).
# - wildcard_group_not_obeyed: one per file whose `*` groups hold a
#   non-empty Disallow no `*` Allow ties while no group names
#   OAI-SearchBot, on the first
#   `User-agent: *` line of the group holding the first such Disallow; a
#   warning when a `*` group has `Disallow: /`, else info. Labeled inferred
#   where the file names a crawler outside chatgpt_unbinding_tokens_v1()
#   (design/reader-token-model.md section 10).
# - agent_family_partial (info): one per vendor of ai_reader_tokens() whose
#   tokens the file names some of and not all, on the first line naming
#   one, listing each one left out with its recorded behavior.
# Each is a pass over the lines and rules, so linear in both. A cut body is
# skipped by the caller: a line past the cut could name the missing token.
ai_reader_group_diagnostics <- function(groups, read = NULL) {
  all_agents <- groups$agents
  if (is.null(read)) {
    read <- rep(TRUE, nrow(all_agents))
  }
  agents <- all_agents[nzchar(all_agents$key) & !all_agents$misnamed & read, ,
                       drop = FALSE]
  rules <- groups$rules
  found <- list(ai_training_rows())
  search_groups <- unique(agents$group[agents$key == "oai-searchbot"])
  # R1: a ChatGPT-User group, the first line of each, beside no
  # OAI-SearchBot line.
  chatgpt <- which(agents$key == "chatgpt-user")
  chatgpt <- chatgpt[!duplicated(agents$group[chatgpt]) &
                       !agents$group[chatgpt] %in% search_groups]
  if (length(chatgpt) > 0L) {
    # Observed beside a separate OAI-SearchBot group too (AGEN-ypakknxh,
    # 2026-12-07, ROBO-ljqhrlgx).
    other_way <- paste0(
      "The same holds the other way: whatever a group naming ",
      "`OAI-SearchBot` disallows, ChatGPT's page fetches are refused too, ",
      "so robots.txt cannot give the two different rules."
    )
    # One row per file, with a count of the other such groups.
    more <- length(chatgpt) - 1L
    count <- if (more == 1L) {
      paste0(" This holds for 1 other group of this file that names ",
             "`ChatGPT-User` and not `OAI-SearchBot`.")
    } else if (more > 1L) {
      sprintf(paste0(" This holds for %d other groups of this file that ",
                     "name `ChatGPT-User` and not `OAI-SearchBot`."), more)
    } else {
      ""
    }
    found <- c(found, list(ai_training_rows(
      agents$line[chatgpt[[1L]]], "warning", "named_group_not_obeyed",
      "user-agent",
      paste0(
        paste(
          paste0(
            "ChatGPT does not obey a `User-agent: ChatGPT-User` group: its ",
            "page fetches follow only a group naming `OAI-SearchBot`. To ",
            "restrict them, name `OAI-SearchBot` in this group; its rules ",
            "then also apply to OAI-SearchBot's search crawling, so with ",
            "`Disallow: /` the site drops out of ChatGPT search."
          ),
          other_way
        ),
        count
      )
    )))
  }
  # R2: the `*` groups restrict something and no group names OAI-SearchBot.
  global <- groups$groups$group[groups$groups$global]
  if (!all(read)) {
    global <- global[global %in% all_agents$group[all_agents$global & read]]
  }
  # A Disallow that a byte-identical Allow in the `*` groups ties
  # restricts nothing: the Allow wins the tie (disallow_tied_by_allow).
  allowed <- rules$value[rules$type == "allow" & !rules$empty &
                           rules$group %in% global]
  restrict <- which(rules$type == "disallow" & !rules$empty &
                      rules$group %in% global & !rules$value %in% allowed)
  if (length(restrict) > 0L && length(search_groups) == 0L) {
    first_group <- rules$group[restrict[[1L]]]
    anchor <- all_agents$line[all_agents$group == first_group &
                                all_agents$global][[1L]]
    full <- any(rules$key[restrict] == "disallow /")
    # The tokens the chatgpt reader reads as measured (ROBO-ljqhrlgx).
    others <- setdiff(agents$key, c(chatgpt_unbinding_tokens_v1(),
                                    ai_training_token))
    message <- paste0(
      "`User-agent: *` does not stop ChatGPT's page fetches ",
      "(ChatGPT-User): they follow only a group naming `OAI-SearchBot`, ",
      "and this file has none."
    )
    if (length(others) > 0L) {
      message <- paste0(
        message, " This is inferred for this file: ChatGPT-User was ",
        "probed beside groups naming `ChatGPT-User`, `GPTBot`, `ChatGPT`, ",
        "`OpenAI`, `OAI` and `*`, not beside a group naming another crawler."
      )
    }
    found <- c(found, list(ai_training_rows(
      anchor, if (full) "warning" else "info", "wildcard_group_not_obeyed",
      "user-agent", message
    )))
  }
  # R6: a vendor's tokens named in part.
  tokens <- ai_reader_tokens()
  hit <- match(agents$key, ascii_lower(tokens$token))
  named <- !is.na(hit)
  for (vendor in unique(tokens$vendor[hit[named]])) {
    mine <- named & tokens$vendor[hit] %in% vendor
    family <- which(tokens$vendor == vendor)
    have <- family[family %in% hit[mine]]
    left <- setdiff(family, have)
    if (length(left) == 0L) {
      next
    }
    behavior <- ifelse(is.na(tokens$behavior[left]), "untested",
                       tokens$behavior[left])
    found <- c(found, list(ai_training_rows(
      min(agents$line[mine]), "info", "agent_family_partial", "user-agent",
      sprintf(paste0(
        "This file names %s and not %s, the other robots.txt %s of %s. ",
        "What the evidence records for each one left out: %s."
      ), joined_and(sprintf("`%s`", tokens$token[have]), 0L),
      joined_or(sprintf("`%s`", tokens$token[left])),
      if (length(left) == 1L) "token" else "tokens", vendor,
      paste(sprintf("`%s` (%s): %s", tokens$token[left], tokens$role[left],
                    behavior), collapse = "; "))
    )))
  }
  found <- do.call(rbind, found)
  found[order(found$line), , drop = FALSE]
}

# The query_slash_encoded row (ROBO-zhoqyxnx; R8 and O3 of
# design/ai-reader-validation-rules.md): Claude-User writes each `/` of a
# URL's query as `%2F` before matching (`claude / encode_query_slash`,
# observed 2026-11-26), so a Disallow whose query holds `/` does not stop
# it; ChatGPT-User keeps the `/` (`chatgpt / query_slash`, one case).
# - The query is the pattern text after its first written `?`, as Google's
#   parser reads the value; a `*` that could span the URL's `?` makes no
#   query, so `Disallow: /a*/b` draws none, while `/*?*/b` and `/a?b=/` do.
#   A `/` only before the `?` (`/a/b?c`) and an empty Disallow draw none,
#   nor does a value not led by `/` or `*` (`https://e.example/a?b=/`),
#   which never matches (rule_missing_leading_slash).
# - Only Disallows count: an Allow never does. Those `skip` names (a
#   Disallow an identical Allow ties, which restricts nothing) are left out.
# - The groups are Claude-User's, as slash_claude_applies() picks them:
#   those naming it when any group does, else the `*` groups. `read` (one
#   per User-agent line) and `rule_read` (one per rule) are FALSE for a line
#   ending past Google's 512,000 bytes, which then does not count: a
#   Claude-User line past them leaves Claude-User to `*`.
# One warning per file, on the first such Disallow, with a count of the
# other lines, so a file of many is not flooded. Linear in the lines.
# - When another of those groups' Disallows already matches every URL the
#   first line is written for, the message names its line (ROBO-gsidvwio):
#   query_slash_cover().
query_slash_diagnostics <- function(groups, read = NULL, rule_read = NULL,
                                    skip = integer()) {
  agents <- groups$agents
  rules <- groups$rules
  if (is.null(read)) {
    read <- rep(TRUE, nrow(agents))
  }
  if (is.null(rule_read)) {
    rule_read <- rep(TRUE, nrow(rules))
  }
  named <- agents$key == "claude-user" & !agents$misnamed & read
  applies <- if (any(named)) {
    unique(agents$group[named])
  } else {
    unique(agents$group[agents$global & read])
  }
  value <- rules$value
  query <- sub("^[^?]*[?]", "", value, useBytes = TRUE)
  hit <- which(rules$type == "disallow" & !rules$empty & rule_read &
                 rules$group %in% applies & !rules$line %in% skip &
                 (startsWith(value, "/") | startsWith(value, "*")) &
                 grepl("?", value, fixed = TRUE) &
                 grepl("/", query, fixed = TRUE))
  if (length(hit) == 0L) {
    return(ai_training_rows())
  }
  others <- length(hit) - 1L
  mine <- !rules$empty & rule_read & rules$group %in% applies
  cover <- query_slash_cover(
    value[[hit[[1L]]]],
    which(rules$type == "disallow" & mine & !rules$line %in% skip),
    which(rules$type == "allow" & mine),
    rules
  )
  ai_training_rows(
    rules$line[[hit[[1L]]]], "warning", "query_slash_encoded", "disallow",
    paste0(
      if (any(named)) {
        "This group names Claude-User, Anthropic's fetcher, which"
      } else {
        paste0("Claude-User, Anthropic's fetcher, gets this rule through ",
               "`User-agent: *` and")
      },
      " checks a URL's query with each '/' written as '%2F' (observed ",
      "2026-11-26), so this Disallow, whose query holds '/', does not stop ",
      "Claude-User. ChatGPT-User keeps '/' in the query (observed, one case).",
      if (!is.na(cover)) {
        sprintf(paste0(" Still, the Disallow on line %d already matches ",
                       "every URL this rule is written for, and no Allow ",
                       "lets Claude-User back in, so it stays out of them."),
                cover)
      },
      if (others == 1L) {
        " It reads 1 other Disallow line of this file the same way."
      } else if (others > 1L) {
        sprintf(" It reads %d other Disallow lines of this file the same way.",
                others)
      }
    )
  )
}

# The line of the first Disallow among `rows` (rows of `rules`) that
# already matches every URL the Disallow `value` is written for, with no
# Allow among `allows` able to win any of them back, or NA (ROBO-gsidvwio).
# - Those URLs all begin with the stem, `value` up to its first `?` or `*`
#   (`/` for a value led by `*`), and Claude-User's `%2F` changes only the
#   query after it. A Disallow matching a prefix of the stem on Google's
#   reading (`*` as any run of bytes) matches them all, rewritten or not.
#   One ending in `$`, or not led by `/` or `*`, is left out. A `*` past the
#   stem is not followed, so `Disallow: /a*b` is not found for `/a*b?c=/`.
# - An Allow can match one of those URLs only when its text before its
#   first `*` or `$` and the stem are prefixes of one another. Such an Allow
#   at least as long as the Disallow wins that URL on Google's longest-match
#   rule (an Allow wins a tie), so any one of them drops the cover.
# - Cost: one pass over the rules, plus the stem's length for each `*` rule;
#   the 512,000-byte window bounds both.
query_slash_cover <- function(value, rows, allows, rules) {
  stem <- sub("[?*].*$", "", value, useBytes = TRUE)
  if (!nzchar(stem)) {
    stem <- "/"
  }
  cand <- rules$value[rows]
  ok <- (startsWith(cand, "/") | startsWith(cand, "*")) &
    !endsWith(cand, "$")
  star <- grepl("*", cand, fixed = TRUE)
  match <- ok & !star & startsWith(stem, cand)
  for (i in which(ok & star)) {
    match[[i]] <- query_slash_glob_prefix(cand[[i]], stem)
  }
  first <- which(match)
  if (length(first) == 0L) {
    return(NA_integer_)
  }
  allow <- rules$value[allows]
  lead <- sub("[*$].*$", "", allow, useBytes = TRUE)
  reach <- startsWith(stem, lead) | startsWith(lead, stem)
  allow_len <- nchar(allow[reach], type = "bytes")
  for (i in first) {
    if (!any(allow_len >= nchar(cand[[i]], type = "bytes"))) {
      return(rules$line[[rows[[i]]]])
    }
  }
  NA_integer_
}

# Whether the `*` pattern `pattern` matches a prefix of `text`: its pieces
# between `*`s found left to right, each at its first place after the last,
# which is how far a prefix match can get. Fixed-string search, so no
# backtracking.
query_slash_glob_prefix <- function(pattern, text) {
  Encoding(pattern) <- "bytes"
  Encoding(text) <- "bytes"
  parts <- strsplit(pattern, "*", fixed = TRUE)[[1L]]
  if (!startsWith(text, parts[[1L]])) {
    return(FALSE)
  }
  at <- nchar(parts[[1L]], type = "bytes")
  for (piece in parts[-1L]) {
    if (!nzchar(piece)) {
      next
    }
    rest <- substr(text, at + 1L, nchar(text, type = "bytes"))
    found <- regexpr(piece, rest, fixed = TRUE, useBytes = TRUE)
    if (found < 0L) {
      return(FALSE)
    }
    at <- at + found + nchar(piece, type = "bytes") - 1L
  }
  TRUE
}

# One key per grouped Allow or Disallow of a parsed document (ROBO-ctdkqawi):
# its line, its type and the sorted crawler keys of its group (`*` for a
# global User-agent line). The value is left out, so a rule whose value
# alone differs between two reads of the same bytes keeps its key.
validation_rule_keys <- function(parsed) {
  groups <- validation_groups(parsed)
  agents <- groups$agents
  agent_key <- ifelse(agents$global, "*", agents$key)
  group_agents <- vapply(split(agent_key, agents$group), function(keys) {
    paste(sort(unique(keys)), collapse = " ")
  }, character(1L))
  rules <- groups$rules
  paste(rules$line, rules$type,
        group_agents[as.character(rules$group)])
}

# TRUE when a line the parser reads as an empty rule of `type` holds a value
# once its NUL bytes are dropped: the NUL right after the colon ended the line
# before the path, which neither the parser nor Google's matcher reads
# (ROBO-nrnucnru, ROBO-pvqrfvol). `nul_free_line` is the line's bytes without
# NULs (`nul_free_lines[[line]]`), parsed alone.
nul_hidden_rule <- function(nul_free_line, type) {
  parsed <- robotstxtr_validation_parse_(c(nul_free_line, as.raw(0x0a)))
  identical(parsed$type[[1L]], type) && nzchar(parsed$value[[1L]])
}

# The AI-training policy token of draft-kelley-aipref-training-preference-
# signal-00 (an Internet-Draft, 2026-10-30; ROBO-kzyfejcv), cited by name.
ai_training_token <- "__usage_ai-training"
ai_training_draft <- "draft-kelley-aipref-training-preference-signal-00"

# The four AI-training checks over a document's groups (ROBO-kzyfejcv), as a
# data frame of `line`, `severity`, `code`, `directive` and `message`, in
# line order. The draft matches the token exactly, apart from ASCII case, so
# a User-agent line names it when its whole (trimmed) value is the token: its
# token spells the value whole (`cut` is FALSE) and its key is the token.
# - ai_training_token_near_miss: a line whose token, with `_` and `-`
#   removed, is `usageaitraining` but which does not name the token exactly
#   (`__usage_ai_training`, `__usage_ai-training/1.0`).
# - ai_training_token_stacked: a policy-token line (a `__usage_` key, the
#   token or a near miss) in a group that also names `*`, or a crawler or
#   another policy token (not the same class) with a directive line between
#   the two. Parsers that join User-agent lines no rule separates give the
#   group's rules to those crawlers too. Blank and comment lines are RFC 9309
#   emptylines and the draft lets a group mix tokens, so consecutive or
#   comment-headed User-agent lines stay silent.
# - ai_training_group_extra_line: a directive other than Allow, Disallow or
#   User-agent, and not file-level (Sitemap, Host, Clean-param), in a group
#   that names only the token: before its last rule, or anywhere in the
#   file's last group. A line after the last rule of an earlier group may
#   head the next group, so it is not counted.
# - ai_training_preference: one info per group naming the token, on its first
#   such line, listing the group's own rules; `*` rules are never merged in.
#   `truncated` adds that lines past a `max_bytes` cut were not read.
# Like the other group checks, it reads Google's lines on a body with a NUL.
ai_training_diagnostics <- function(groups, parsed, views,
                                    truncated = FALSE) {
  agents <- groups$agents
  kind <- ai_training_kind(agents)
  exact <- kind$exact
  near <- kind$near
  family <- kind$family
  class <- ifelse(exact | near, "usageaitraining", agents$key)
  found <- list(
    ai_training_near_miss_rows(agents, near, exact),
    ai_training_stacked_rows(groups, parsed, family, class, views),
    ai_training_extra_line_rows(groups, parsed, exact, truncated),
    ai_training_preference_rows(groups, exact, truncated)
  )
  found <- do.call(rbind, c(list(ai_training_rows()), found))
  found[order(found$line), , drop = FALSE]
}

# Which agent lines name the policy token exactly, a near miss of it, or any
# policy token (a `__usage_` key, the token or a near miss).
ai_training_kind <- function(agents) {
  exact <- !agents$cut & agents$key == ai_training_token
  near <- !exact & gsub("[_-]", "", agents$key) == "usageaitraining"
  list(exact = exact, near = near,
       family = exact | near | startsWith(agents$key, "__usage_"))
}

ai_training_rows <- function(line = integer(), severity = character(),
                             code = character(), directive = character(),
                             message = character()) {
  data.frame(line = as.integer(line), severity = severity, code = code,
             directive = directive, message = message,
             stringsAsFactors = FALSE)
}

# An agent name as the ai_training_ messages render it: elided past `max`
# characters (its first `max - 4` and "..."), so a message stays bounded
# however long a User-agent value is.
ai_training_name <- function(name, max = 64L) {
  long <- nchar(name, "bytes") > max
  name[long] <- paste0(substr(name[long], 1L, max - 4L), "...")
  name
}

# The message names the token read (ASCII) only; `raw_text` carries the
# value, which may not be valid UTF-8. When the group also names the exact
# token, that line carries the preference, and the message says so.
ai_training_near_miss_rows <- function(agents, near, exact) {
  token_line <- agents$line[exact][match(agents$group[near],
                                         agents$group[exact])]
  near <- agents[near, , drop = FALSE]
  read_as_token <- near$key == ai_training_token
  token <- ai_training_name(ai_training_token)
  message <- sprintf(
    paste0("User-agent value is not the AI-training policy token `%s`, ",
           "which matches only exactly, apart from ASCII case (%s, an ",
           "Internet-Draft), so %s"),
    token, ai_training_draft,
    ifelse(is.na(token_line), "this group states no AI-training preference.",
           sprintf(paste0("this line names no policy token; the group's ",
                          "`User-agent: %s` line (line %d) carries the ",
                          "preference."), token, token_line))
  )
  message[read_as_token] <- paste(
    message[read_as_token],
    sprintf("Google's matcher still reads it as `%s`.", token)
  )
  ai_training_rows(near$line, rep("warning", nrow(near)),
                   rep("ai_training_token_near_miss", nrow(near)),
                   rep("user-agent", nrow(near)), message)
}

# Linear in the agent lines. `segment` counts the directive lines (other than
# User-agent) up to each agent line, so two agent lines have a directive
# between them exactly when their segments differ; two groups always do (a
# rule line ends a group). Agent rows are in file order, so segments never
# decrease along them, and findInterval() finds for each policy-token line
# the nearest candidate before it in an earlier segment and after it in a
# later one. A candidate of the token line's own class (the same key; the
# token and its near misses are one class) is skipped by jumping to the end
# of its run of same-class candidates. Candidates in another group are
# dropped. A `*` line in the group is named first, one in the token line's
# segment (nothing but blank or comment lines between) before any other.
# Bing ends a group at a field with a colon and an ASCII name, a Google
# `User-agent` typo among them (`design/engine-disagreements.md` class 1;
# stack_break_lines()), and reads one it takes as malformed untested (but for
# a colon-less Disallow or Crawl-delay, bing_stack_reading()); Yandex
# ends one at a blank or comment line or one with a colon that is not
# User-agent to it (class 1's Yandex form), and reads a line with no colon
# untested. ai_training_stacked_engines() says which, and
# ai_training_stacked_later() where a later line still takes the group's rules
# from the two.
ai_training_stacked_rows <- function(groups, parsed, family, class, views) {
  agents <- groups$agents
  token_rows <- which(family)
  if (length(token_rows) == 0L) {
    return(ai_training_rows())
  }
  breaks <- parsed$line[parsed$has_directive & parsed$type != "user-agent"]
  segment <- findInterval(agents$line, breaks)
  group <- agents$group[token_rows]
  token_class <- class[token_rows]

  # A line whose token runs on into a hidden directive key names no crawler
  # anyone meant (ROBO-bkzqgvai).
  candidates <- which(!agents$global & nzchar(agents$key) & !agents$misnamed)
  n <- length(candidates)
  candidate_class <- class[candidates]
  run <- if (n == 0L) {
    integer()
  } else {
    cumsum(c(TRUE, candidate_class[-1L] != candidate_class[-n]))
  }
  run_before <- match(run, run) - 1L
  run_before[run_before == 0L] <- NA_integer_
  run_after <- n + 2L - match(run, rev(run))
  run_after[run_after > n] <- NA_integer_
  at <- segment[candidates]
  before <- findInterval(segment[token_rows], at, left.open = TRUE)
  before[before == 0L] <- NA_integer_
  same <- !is.na(before) & candidate_class[before] == token_class
  before[same] <- run_before[before[same]]
  after <- findInterval(segment[token_rows], at) + 1L
  after[after > n] <- NA_integer_
  same <- !is.na(after) & candidate_class[after] == token_class
  after[same] <- run_after[after[same]]
  before <- candidates[before]
  after <- candidates[after]
  before[!is.na(before) & agents$group[before] != group] <- NA_integer_
  after[!is.na(after) & agents$group[after] != group] <- NA_integer_
  distance <- function(rows) abs(agents$line[rows] - agents$line[token_rows])
  nearest <- ifelse(
    is.na(after) | (!is.na(before) & distance(before) <= distance(after)),
    before, after
  )

  global_rows <- which(agents$global)
  star_joined <- global_rows[match(segment[token_rows], segment[global_rows])]
  star_joined[!is.na(star_joined) &
                agents$group[star_joined] != group] <- NA_integer_
  star <- global_rows[match(group, agents$group[global_rows])]
  star[!is.na(star_joined)] <- star_joined[!is.na(star_joined)]
  other <- ifelse(is.na(star), nearest, star)
  fire <- !is.na(other)
  token_rows <- token_rows[fire]
  other <- other[fire]
  joined <- !is.na(star_joined[fire])
  star <- !is.na(star[fire])
  named <- ifelse(star, "*", ai_training_name(agents$name[other]))
  # The crawler by the token Google reads, the line quoted as written.
  crawler <- ifelse(star, "every crawler no group names",
                    ai_training_name(agents$crawler[other]))
  message <- sprintf(
    paste0("`User-agent: %s` shares a group with `User-agent: %s` (line ",
           "%d): Google's parser joins User-agent lines that no Allow or ",
           "Disallow line separates, so this group's rules also apply to %s. ",
           "%s Give the policy token a separate group, after a group that ",
           "ends in an Allow or Disallow line."),
    ai_training_name(agents$name[token_rows]), named, agents$line[other],
    crawler,
    if (groups$bing_unavailable) {
      ai_training_stacked_engines(agents, parsed, token_rows, other, joined,
                                  groups$bing, bing_unavailable = TRUE)$text
    } else {
      paste0(
        ai_training_stacked_readings(agents, parsed, token_rows, other,
                                     joined, groups$bing, groups$bing_crawlers),
        ai_training_stacked_later(groups, views, token_rows, other)
      )
    }
  )
  # A crawler whose value Google's matcher cuts (ROBO-zqyqbudf); `*` and
  # another policy token are no such crawler.
  cut <- which(!star & agents$cut[other] & !family[other])
  message[cut] <- paste0(message[cut], vapply(cut, function(j) {
    cut_agent_note(agents$name[[other[[j]]]], agents$line[[other[[j]]]],
                   agents$hidden[[other[[j]]]])
  }, ""))
  ai_training_rows(agents$line[token_rows], rep("warning", length(token_rows)),
                   rep("ai_training_token_stacked", length(token_rows)),
                   rep("user-agent", length(token_rows)), message)
}

# For each ai_training_token_stacked row, the engines that join the token line
# `token_rows` and the agent line `other` but give the crawler `other` names
# not all of the group's rules, as a sentence; "" for none (ROBO-krwiccrm).
ai_training_stacked_later <- function(groups, views, token_rows, other) {
  if (length(other) == 0L) {
    return(character())
  }
  reach <- engine_reach(groups, views)
  lines <- groups$agents$line
  named <- bing_named_crawlers(groups$agents[other, ])
  later <- function(reader, rules) {
    view <- views(reader)
    group <- function(at) view$agent_group[match(lines[at], view$agent_line)]
    same <- group(token_rows) == group(other)
    !is.na(same) & same & rules[other] %in% c("some", "none")
  }
  bing <- later("bing", reach$bing)
  for (own in names(groups$bing_crawlers)) {
    bing[named == own] <- later(own, reach$bing)[named == own]
  }
  bingbot <- bing
  if (!is.null(groups$bing_crawlers) &&
        bing_star_is_bingbot(groups$agents, groups$bing_crawlers)) {
    star <- groups$agents$global[other]
    bingbot[star] <- later("bingbot", reach$bingbot)[star]
  }
  on <- c("", "Bingbot", "Bing (for crawlers other than Bingbot)", "Bing")[
    1L + bingbot + 2L * bing
  ]
  yandex <- later("yandex", reach$yandex)
  on <- paste0(on, ifelse(nzchar(on) & yandex, " and ", ""),
               ifelse(yandex, "Yandex", ""))
  ifelse(nzchar(on), sprintf(paste(
    " For %s, a later User-agent line starts another group, which takes",
    "rules from this one."
  ), on), "")
}

# ai_training_stacked_engines() for the crawler each row is about, where
# Bingbot or AdIdxBot obeys a misspelled field name of the file
# (`bing_crawlers`; ROBO-tteivedo): a row naming one of them says what its own
# reading gives, under its name where that differs, and a row naming `*`,
# which Bingbot falls back to when no line names it, adds Bingbot's. Where one
# of them reads an end line that Yandex and Bing's other crawlers do not read
# as User-agent, the row says who does, and then only what holds of the joined
# group for the crawler it is about.
ai_training_stacked_readings <- function(agents, parsed, token_rows, other,
                                         joined, bing, bing_crawlers) {
  engines <- function(kinds) {
    ai_training_stacked_engines(agents, parsed, token_rows, other, joined,
                                kinds)
  }
  plain <- engines(bing)
  out <- plain$text
  if (is.null(bing_crawlers)) {
    return(out)
  }
  named <- bing_named_crawlers(agents)
  global <- agents$global[other]
  # The crawlers that read the end line Yandex does not (`unread`).
  reads <- lapply(bing_crawlers, function(kinds) {
    !is.na(plain$unread) & kinds[plain$unread] == "agent"
  })
  split <- reads$bingbot | reads$adidxbot
  who <- paste0(ifelse(reads$bingbot, "Bingbot", ""),
                ifelse(reads$bingbot & reads$adidxbot, " and ", ""),
                ifelse(reads$adidxbot, "AdIdxBot", ""))
  out[split] <- sprintf(
    paste("Yandex's parser does not read line %d as a User-agent line, and",
          "of Bing's crawlers only %s %s."),
    plain$unread[split], who[split],
    ifelse(reads$bingbot & reads$adidxbot, "do", "does")[split]
  )
  for (crawler in names(bing_crawlers)) {
    own <- engines(bing_crawlers[[crawler]])
    differs <- ifelse(split, reads[[crawler]], own$text != plain$text)
    own <- paste0("For ", bing_crawler_labels[[crawler]], ", ",
                  ifelse(split, paste0(own$bing, "."), own$text))
    self <- differs & named[other] == crawler
    out[self] <- ifelse(split, paste(out, own), own)[self]
    if (crawler == "bingbot" && bing_star_is_bingbot(agents, bing_crawlers)) {
      adds <- differs & global
      out[adds] <- paste(out[adds], own[adds])
    }
  }
  out
}

# Whether Bingbot, as it reads the file, falls back to the `*` group: no line
# it reads as User-agent names it.
bing_star_is_bingbot <- function(agents, bing_crawlers) {
  !any(bing_named_crawlers(agents) == "bingbot" &
         bing_crawlers$bingbot[agents$line] == "agent")
}

# The end of a row that says what Google does with a line, in a file holding a
# misspelled field name that Bingbot obeys (`bing_crawlers` of
# validation_groups()). What such a file does on Bing without the line
# depends on the lines around it, so the row gives no advice (ROBO-tteivedo).
bing_names_note <- paste(
  "This file has a misspelled field name that Bingbot reads, so check what",
  "Bingbot and AdIdxBot do before you change this line."
)

# bing_agent_reading() of each User-agent line: the Bing crawler its value
# names, "canonical" for none.
bing_named_crawlers <- function(agents) {
  vapply(agents$value, function(value) {
    bing_agent_reading(charToRaw(value))
  }, "", USE.NAMES = FALSE)
}

# How Bing and Yandex read each ai_training_token_stacked row, as a data
# frame of `text`, the sentence that says it; `bing`, its part about Bing
# alone, no full stop; and `unread`, the end line Yandex does not read as
# User-agent (NA for none). It says how the two read the run between the
# token line `token_rows` and the agent line `other` (agent rows, paired).
# Bing joins the two only when it reads every line between as User-agent,
# blank or comment (`joined`, no Google directive between, is no longer
# needed for that); otherwise it ends the group at the first line between
# that ends a run on it (stack_break_lines(): a Sitemap, Crawl-delay or
# unknown field, a Google `User-agent` typo with a colon among them), "by"
# that line when one it reads as malformed comes first, whose reading is then
# said to be untested, as it is when no such line follows. Yandex joins them
# only when both are User-agent lines to it and only such lines lie between;
# otherwise the sentence names the first line between that ends the group on
# Yandex (stack_break_lines()): "at" that line when it is the first line that
# is no User-agent line to Yandex, "by" it when a line of an uncaptured kind
# comes first, whose reading is then said to be untested, as it is when no
# such line follows. An end line that Yandex does not read as User-agent is
# named as that. Vectorized over the rows, so the check stays linear.
ai_training_stacked_engines <- function(agents, parsed, token_rows, other,
                                        joined, bing = NULL,
                                        bing_unavailable = FALSE) {
  last_line <- max(parsed$line, agents$line)
  breaks <- stack_break_lines(parsed, last_line, agents, bing)
  lo <- pmin(agents$line[token_rows], agents$line[other])
  hi <- pmax(agents$line[token_rows], agents$line[other])
  # The first flagged line after `lo` and before `hi`, NA when none.
  between <- function(flags) {
    at <- next_flagged_line(flags)[lo]
    at[!is.na(at) & at >= hi] <- NA_integer_
    at
  }
  first <- between(!breaks$yandex_agent)
  end <- between(breaks$yandex_end)
  unread <- between(breaks$yandex_unread)
  off_line <- function(agent) {
    at <- ifelse(agent[lo], hi, lo)
    at[agent[at]] <- NA_integer_
    at
  }
  not_agent <- off_line(breaks$yandex_agent)
  if (bing_unavailable) {
    return(data.frame(text = bing_stack_unavailable(end, unread, not_agent)))
  }
  by <- !is.na(end) & !is.na(unread) & unread < end
  untested <- is.na(end) & !is.na(unread)
  yandex <- yandex_stack_position(end, unread)
  # Bing ends the run at a line it reads as a field other than User-agent,
  # Allow or Disallow (a Google `User-agent` typo with a colon among them),
  # or at a line with no colon led by a word that names no field (rule 2a);
  # one it reads as malformed coming first, such as a line with no colon led
  # by a field name, is untested there (stack_break_lines(); ROBO-ndiuemji,
  # ROBO-gkwhuxhz), but for a line of the shape at which Bing's tester ended
  # a run, and with the similar line named for any other colon-less
  # Disallow or Crawl-delay (bing_stack_reading(); ROBO-twkgigtz).
  bing_end <- between(breaks$bing_end)
  bing_unread <- between(breaks$bing_unread)
  bing_unread[!is.na(bing_end) & !is.na(bing_unread) &
                bing_unread > bing_end] <- NA_integer_
  tested <- breaks$bing_tested[bing_unread]
  tested[is.na(tested)] <- ""
  joined <- is.na(bing_end) & is.na(bing_unread)
  bing_untested <- !joined & is.na(bing_end)
  bing <- rep(paste("Bing's parser ends the group at a line between the",
                    "two"), length(lo))
  bing_by <- !joined & !is.na(bing_end) & !is.na(bing_unread)
  bing[bing_by] <- sprintf("Bing's parser ends the group by line %d (%s)",
                           bing_end[bing_by],
                           bing_stack_reading(bing_unread[bing_by],
                                              tested[bing_by], "its"))
  bing[bing_untested] <- bing_stack_reading(bing_unread[bing_untested],
                                            tested[bing_untested])
  bing[joined] <- "Bing's parser joins them too"
  # After a Bing sentence naming no parser, Yandex's needs its own.
  parser <- ifelse(bing_untested, "Yandex's parser", "Yandex's")
  out <- sprintf("%s, and %s %s.", bing, parser,
                 ifelse(bing_untested, paste("ends the group", yandex),
                        yandex))
  # The same end and untested line on both: one sentence, not two.
  same_by <- bing_by & by & !nzchar(tested)
  same_by[same_by] <- bing_end[same_by] == end[same_by] &
    bing_unread[same_by] == unread[same_by]
  out[same_by] <- sprintf(paste("Bing's and Yandex's parsers end the group",
                                "by line %d (their readings of line %d are",
                                "untested)."),
                          end[same_by], unread[same_by])
  out[joined] <- sprintf("%s, and Yandex's ends the group %s.", bing[joined],
                         yandex[joined])
  out[untested] <- sprintf("%s; Yandex's reading of line %d is untested.",
                           bing[untested], unread[untested])
  both <- untested & bing_untested & !nzchar(tested)
  out[both] <- ifelse(
    bing_unread[both] == unread[both],
    sprintf("Bing's and Yandex's readings of line %d are untested.",
            unread[both]),
    sprintf("Bing's reading of line %d and Yandex's of line %d are untested.",
            bing_unread[both], unread[both])
  )
  out[is.na(first)] <- "Bing's and Yandex's parsers join them too."
  # Bing reads a User-agent key as Yandex does (a blank before the colon
  # trimmed), so neither heads a group at a line Yandex does not read as
  # User-agent (ROBO-ndiuemji). Bing alone keeps a byte-order mark leading
  # line 1, which Yandex skips (stack_break_lines(); ROBO-gkwhuxhz).
  bing_off <- off_line(breaks$bing_agent)
  read_off <- !is.na(not_agent)
  bing_only <- is.na(not_agent) & !is.na(bing_off)
  yandex_part <- paste("Yandex's ends the group", yandex)
  yandex_part[untested] <- sprintf("Yandex's reading of line %d is untested",
                                   unread[untested])
  yandex_part[is.na(first)] <- "Yandex's joins them"
  out[bing_only] <- sprintf(
    "Bing's parser does not read line %d as a User-agent line, and %s.",
    bing_off[bing_only], yandex_part[bing_only]
  )
  out[read_off] <- sprintf(
    "Bing's and Yandex's parsers do not read line %d as a User-agent line.",
    not_agent[read_off]
  )
  off <- !is.na(bing_off)
  bing[off] <- sprintf(
    "Bing's parser does not read line %d as a User-agent line", bing_off[off]
  )
  data.frame(text = out, bing = bing, unread = not_agent,
             stringsAsFactors = FALSE)
}

# A group's span starts at its first User-agent line. A line after the
# group's last rule may head the next group, so it counts only in the last
# group, where nothing follows. A User-agent line naming no crawler (empty,
# or led by a byte outside [A-Za-z_-]) or one Google reads as the token
# (`__usage_ai-training/1.0`) does not make the group mixed.
ai_training_extra_line_rows <- function(groups, parsed, exact,
                                        truncated = FALSE) {
  agents <- groups$agents
  rules <- groups$rules
  group_ids <- groups$groups$group
  mixed <- (agents$global | nzchar(agents$key)) &
    agents$key != ai_training_token
  token_only <- group_ids %in% agents$group[exact] &
    !group_ids %in% agents$group[mixed]
  if (!any(token_only)) {
    return(ai_training_rows())
  }
  last <- !duplicated(rules$group, fromLast = TRUE)
  last_rule <- rules$line[last][match(group_ids, rules$group[last])]
  # Before a `max_bytes` cut, the last group read is not the file's last.
  final <- !truncated & seq_along(group_ids) == length(group_ids)
  lines <- parsed[parsed$has_directive & !parsed$type %in% c(
    "user-agent", "allow", "disallow", "sitemap"
  ), c("line", "type", "action"), drop = FALSE]
  span <- findInterval(lines$line, groups$groups$first_line)
  inside <- span > 0L
  lines <- lines[inside, , drop = FALSE]
  span <- span[inside]
  keep <- token_only[span] & (final[span] |
    (!is.na(last_rule[span]) & lines$line < last_rule[span]))
  lines <- lines[keep, , drop = FALSE]
  directive <- vapply(seq_len(nrow(lines)), function(i) {
    validation_ascii_action(lines$action[[i]], lines$type[[i]])
  }, "")
  file_level <- directive %in% c("host", "clean-param")
  lines <- lines[!file_level, , drop = FALSE]
  directive <- directive[!file_level]
  message <- sprintf(
    paste0("Line has no defined meaning in a group that names only the ",
           "AI-training policy token `%s`: %s (an Internet-Draft) adds no ",
           "directive and keeps RFC 9309's group structure, so only Allow ",
           "and Disallow state the preference."),
    ai_training_name(ai_training_token), ai_training_draft
  )
  ai_training_rows(lines$line, rep("warning", nrow(lines)),
                   rep("ai_training_group_extra_line", nrow(lines)),
                   directive, rep(message, nrow(lines)))
}

# Linear in the rules: they are split by group once, and at most `cap` per
# group are rendered.
ai_training_preference_rows <- function(groups, exact, truncated,
                                        cap = 10L) {
  agents <- groups$agents[exact, , drop = FALSE]
  agents <- agents[!duplicated(agents$group), , drop = FALSE]
  rules <- groups$rules
  by_group <- split(seq_len(nrow(rules)),
                    factor(rules$group, levels = unique(agents$group)))
  listed <- vapply(by_group, function(rows) {
    k <- length(rows)
    if (k == 0L) {
      return("This group has no Allow or Disallow rule.")
    }
    shown <- rows[seq_len(min(k, cap))]
    allow <- rules$type[shown] == "allow"
    value <- vapply(rules$value[shown], function(value) {
      render_validation_line(charToRaw(value))
    }, "", USE.NAMES = FALSE)
    value[!nzchar(value)] <- ifelse(allow[!nzchar(value)],
                                    "(empty; ignored)",
                                    "(empty; no restriction)")
    items <- sprintf("%s: %s (line %d)",
                     ifelse(allow, "Allow", "Disallow"), value,
                     rules$line[shown])
    sprintf("This group's rules: %s%s.", toString(items),
            if (k > cap) sprintf(", and %d more", k - cap) else "")
  }, "", USE.NAMES = FALSE)
  message <- sprintf(
    paste0("`User-agent: %s` states an AI-training preference (%s, an ",
           "Internet-Draft): a disallowed path is a preference against ",
           "training on it, an allowed one a preference for it. %s ",
           "`User-agent: *` rules never apply to the token."),
    rep(ai_training_name(ai_training_token), nrow(agents)),
    ai_training_draft, listed
  )
  if (truncated && length(message) > 0L) {
    message <- paste(message,
                     "Lines past the max_bytes cut were not read.")
  }
  ai_training_rows(agents$line, rep("info", nrow(agents)),
                   rep("ai_training_preference", nrow(agents)),
                   rep("user-agent", nrow(agents)), message)
}

# Only the stack diagnostics use these line kinds. Reuse the token-specific
# inventories already read for misspellings, or the cached engine view. With
# no directive, blank or comment between agents only a policy token can
# draw a stack diagnostic.
bing_stack_groups <- function(groups, parsed, views, bing_views) {
  agents <- groups$agents
  groups$bing_unavailable <- FALSE
  if (!anyDuplicated(agents$group)) {
    return(groups)
  }
  if (!any(ai_training_kind(agents)$family)) {
    between <- parsed$is_empty | parsed$is_comment |
      (parsed$has_directive & parsed$type != "user-agent")
    count <- findInterval(agents$line, parsed$line[between])
    if (!any(diff(agents$group) == 0L & diff(count) > 0L)) return(groups)
  }
  native <- if (is.null(bing_views)) views("bing")$native else
    bing_views$canonical
  groups$bing_unavailable <- is.null(native$groups)
  if (!groups$bing_unavailable) {
    groups$bing <- bing_stack_kinds(native, groups$bing)
    for (reader in names(groups$bing_crawlers)) {
      own <- if (is.null(bing_views)) views(reader)$native else
        bing_views$crawlers[[reader]]
      groups$bing_crawlers[[reader]] <- bing_stack_kinds(
        own, groups$bing_crawlers[[reader]]
      )
    }
  }
  groups
}

# The same native rows as parse_inventory_bing_v1(). An empty User-agent
# has a field but no group. Unknown rows include damaged names and colonless
# lines. Keep their byte-level distinctions (including exact capture text),
# and the raw reading of blank/comment lines the inventory omits.
bing_stack_kinds <- function(native, kinds) {
  kinds[unlist(native$groups$agent_lines)] <- "agent"
  kinds[native$rules$line] <- "rule"
  other <- native$other_lines
  kinds[other$line[other$type == "user_agent"]] <- "agent"
  diag <- native$diagnostics
  damaged <- diag$line[diag$code %in% c(
    "missing_colon", "empty_field_name", "non_ascii_field_name"
  )]
  ends <- other$type != "user_agent" & !other$line %in% damaged
  kinds[other$line[ends]] <- "end"
  kinds
}

yandex_stack_position <- function(end, unread) {
  at <- !is.na(end) & (is.na(unread) | end < unread)
  by <- !is.na(end) & !at
  where <- character(length(end))
  where[at] <- sprintf("at line %d", end[at])
  where[by] <- sprintf("by line %d (its reading of line %d is untested)",
                       end[by], unread[by])
  where
}

# A Bing limit leaves the independent Yandex reading intact. Describe the
# break without claiming which rules a crawler gets or advising a move.
bing_stack_unavailable <- function(end, unread, not_agent) {
  out <- rep("Yandex joins the lines too.", length(end))
  split <- !is.na(end)
  out[split] <- sprintf("Yandex ends the group %s.",
                        yandex_stack_position(end, unread)[split])
  unknown <- !split & !is.na(unread)
  out[unknown] <- sprintf("Yandex's reading of line %d is untested.",
                          unread[unknown])
  off <- !is.na(not_agent)
  out[off] <- sprintf("Yandex does not read line %d as a User-agent line.",
                      not_agent[off])
  sprintf(paste("The package's Bing parser reached a limit, so its grouping",
                "is unavailable. %s"), out)
}

# The lines that end a stacked User-agent run on Bing or Yandex, as flags
# over lines 1 to `last_line` (Google's line numbers), for the User-agent
# lines `agents` (validation_groups()):
# - `directive`: a directive line other than User-agent, the break
#   user_agent_joined_across_directive reports. Google ends a run at none of
#   these lines.
# - `blank`: a blank or comment line.
# - `bing_agent`, `bing_end`, `bing_unread`: a line the package's Bing
#   matcher reads as User-agent; one it ends a run at (any other field with
#   a colon and an ASCII name, such as Sitemap, Crawl-delay, a Google
#   `User-agent` typo (but one that `bing`, as Bingbot's or AdIdxBot's
#   kinds, holds as "agent") or `Crawl delay`, and, since robotstxtbing 0.2.0, a
#   line with no colon whose first word is no field name it knows;
#   design/robotstxtbing-v2-spec.md section 9.3, rule 2a); and one it reads
#   as malformed (an empty name, a name outside ASCII, a byte-order mark on
#   line 1 among them, or no colon after a known field name; section 9.2),
#   which it reads through. Bing's own reading of one in that place is
#   unprobed, so a caller calls it untested (ROBO-ndiuemji, ROBO-gkwhuxhz),
#   but for a line of the shape at which Bing's tester was seen to end the
#   run on one date, `Crawl-delay 5` (`bing_tested` "crawl-delay"); any
#   other colon-less Disallow or Crawl-delay line stays untested, naming the
#   similar line the tester saw ("like-disallow", "like-crawl-delay"; ""
#   otherwise; bing_stack_reading(); ROBO-twkgigtz). `bing`
#   comes from bing_stack_groups(); without it, the kinds are read from `parsed`
#   (bing_parsed_kinds()).
# - `yandex_agent`: a line Yandex reads as User-agent (`agents$yandex_agent`,
#   yandex_user_agent_lines()).
# - `yandex_end`: a line of a kind Yandex's tester was seen to end a run
#   at: a blank or comment line, or a line with a colon that is no
#   User-agent line to Yandex. Blank, comment and Crawl-delay lines are Y5
#   (robotstxtyandex ydx-y5-stack-ended-by-non-agent-line, 2026-11-24 and
#   2026-11-30); Sitemap, Host, Clean-param and an unknown field are the
#   ydx-sgb captures (2026-07-23), the unknown-field one standing for any
#   key Yandex does not know, a Google `User-agent` typo among them, which
#   Yandex reports as an unknown directive (ydx-parser-typo-useragent,
#   2026-08-05; ROBO-qezwufjc).
# - `yandex_unread`: any other line, such as one with no colon, which Yandex
#   reports as a syntax error (ydx-parser-missing-colon, 2026-07-17); no
#   capture shows whether it ends a run, so a caller names no Yandex end at
#   it.
stack_break_lines <- function(parsed, last_line, agents, bing = NULL) {
  if (is.null(bing)) {
    bing <- bing_parsed_kinds(parsed, last_line)
  }
  bing <- c(bing, rep("blank", max(0L, last_line - length(bing))))
  bing <- bing[seq_len(last_line)]
  directive <- logical(last_line)
  directive[parsed$line[parsed$has_directive &
                          parsed$type != "user-agent"]] <- TRUE
  blank <- logical(last_line)
  blank[parsed$line[parsed$is_empty | parsed$is_comment]] <- TRUE
  yandex_agent <- logical(last_line)
  yandex_agent[agents$line[agents$yandex_agent]] <- TRUE
  colon <- logical(last_line)
  colon[parsed$line[parsed$has_directive & !parsed$missing_colon]] <- TRUE
  yandex_end <- blank | (colon & !yandex_agent)
  tested <- c(no_colon_disallow = "like-disallow",
              no_colon_crawl_delay = "like-crawl-delay",
              captured_crawl_delay = "crawl-delay")[bing]
  list(directive = directive, blank = blank, yandex_agent = yandex_agent,
       yandex_end = yandex_end, yandex_unread = !yandex_end & !yandex_agent,
       bing_agent = bing == "agent", bing_end = bing == "end",
       bing_unread = bing == "malformed" | !is.na(tested),
       bing_tested = ifelse(is.na(tested), "", unname(tested)))
}

# What a stack warning says of a line Bing's matcher reads through
# (`bing_unread` of stack_break_lines()) on line `line`, `tested` being its
# `bing_tested`, from what Bing's tester did with a colon-less line between
# stacked User-agent lines (Bing Webmaster Tools tester, bingbot and
# adidxbot stack-names-v1 captures, 2026-12-12, one date: robotstxt-cpp-bing
# docs/DECISIONS.md). The run ended after `Crawl-delay 5`, though the
# capture does not show whether as a Crawl-delay record or as a line with no
# colon; `Disallow /sn-disallow-own` was obeyed as a rule there, which ends
# the run. A line of the first shape ("crawl-delay") is said to have ended
# it; any other colon-less Disallow or Crawl-delay ("like-disallow",
# "like-crawl-delay") is untested, `whose` reading, and the similar line is
# named; any other line is untested. Vectorized.
bing_stack_reading <- function(line, tested, whose = "Bing's") {
  out <- sprintf("%s reading of line %d is untested", whose, line)
  like <- paste(", though Bing's tester ended a stacked run at the similar",
                "%s on one capture date")
  disallow <- tested == "like-disallow"
  out[disallow] <- paste0(out[disallow], sprintf(like, "`Disallow /x`"))
  similar <- tested == "like-crawl-delay"
  out[similar] <- paste0(out[similar], sprintf(like, "`Crawl-delay 5`"),
                         ", for a cause that capture leaves open")
  delay <- tested == "crawl-delay"
  out[delay] <- sprintf(paste("Bing's tester ended a stacked run at a line",
                              "of this shape, `Crawl-delay 5`, on one capture",
                              "date, for a cause that capture leaves open,",
                              "though the package's Bing matcher reads",
                              "through line %d"), line[delay])
  out
}

# How the package's Bing matcher reads each line of `raw_lines` (Google's
# lines; since robotstxtbing 0.2.0 a lone CR ends a line there too,
# ROBO-gwmdrbrv), as its lexer classifies it (directive_lexer.cpp,
# design/robotstxtbing-v2-spec.md section 9.2): "blank" (nothing but spaces
# and tabs before the first `#`), "malformed" (an empty name, or a byte
# outside ASCII in the name; a byte-order mark is never stripped, section
# 9.1, so one leading line 1 makes it malformed), "agent" (User-agent),
# "rule" (Allow or Disallow) or "end" (any other name: Sitemap, Crawl-delay
# or an unknown field, which ends a stacked run; and, since robotstxtbing
# 0.2.0, a line with no colon, which ends one too: rule 2a,
# design/robotstxtbing-integration-v3-spec.md section 4). A line with no
# colon led by a recognized field name is read through as malformed instead:
# "malformed" for User-agent, Allow and Sitemap, and "no_colon_disallow" or
# "no_colon_crawl_delay" for Disallow and Crawl-delay, for which
# stack_break_lines() names the similar line Bing's tester was seen to end a
# stacked run at; a line of the exact shape the tester saw,
# `Crawl-delay 5` byte for byte (no other value, case or spacing), is
# "captured_crawl_delay". The captured Disallow shape
# (`Disallow /sn-disallow-own`: the name, one space, one path) has no kind
# of its own: Google reads it as a rule, which ends the run there, so no
# stack warning reaches it. Every caller but
# stack_break_lines() reads the three as "malformed". With `reading`
# "bingbot" or "adidxbot" (bing_token_reading()), a misspelled field name
# that crawler obeys is "agent" or "rule" too (bing_misspelled_fields(),
# robotstxtbing 0.3.0; ROBO-tteivedo).
bing_line_kinds <- function(raw_lines, reading = "canonical") {
  fields <- bing_misspelled_fields()
  if (reading == "canonical") {
    fields <- fields[0L, ]
  } else {
    fields <- fields[fields[[reading]], ]
  }
  obeyed <- c("user-agent" = "agent", disallow = "rule")[fields$type]
  ows <- as.raw(c(0x20, 0x09))
  trim <- function(b) {
    keep <- which(!b %in% ows)
    if (length(keep) == 0L) raw() else b[keep[[1L]]:keep[[length(keep)]]]
  }
  vapply(raw_lines, function(b) {
    whole <- b
    b <- trim(b[seq_len(match(as.raw(0x23), b, nomatch = length(b) + 1L) -
                          1L)])
    if (length(b) == 0L) {
      return("blank")
    }
    colon <- match(as.raw(0x3a), b, nomatch = 0L)
    if (colon == 0L) {
      # Rule 2a: the first token, up to a space or tab, names a recognized
      # field or the line is read through as malformed; otherwise it ends
      # a stacked run. A token led by a non-ASCII byte or a BOM ends one.
      cut <- match(ows, b, nomatch = 0L)
      cut <- if (any(cut > 0L)) min(cut[cut > 0L]) - 1L else length(b)
      token <- b[seq_len(cut)]
      if (!all(token < as.raw(0x80) & token != as.raw(0L))) {
        return("end")
      }
      kind <- switch(rawToChar(ascii_lower_raw_v1(token)),
                     disallow = "no_colon_disallow",
                     "crawl-delay" = "no_colon_crawl_delay",
                     "user-agent" = , allow = , sitemap = "malformed",
                     "end")
      # Only the captured line, byte for byte: the capture record holds
      # `Crawl-delay 5` and no other value, case or spacing.
      if (kind == "no_colon_crawl_delay" &&
            identical(whole, charToRaw("Crawl-delay 5"))) {
        kind <- "captured_crawl_delay"
      }
      return(kind)
    }
    name <- trim(b[seq_len(colon - 1L)])
    if (length(name) == 0L || any(name >= as.raw(0x80))) {
      return("malformed")
    }
    if (any(name == as.raw(0L))) {
      return("end")
    }
    misspelled <- match(rawToChar(name), fields$name)
    if (!is.na(misspelled)) {
      return(obeyed[[misspelled]])
    }
    switch(rawToChar(ascii_lower_raw_v1(name)),
           "user-agent" = "agent", allow = , disallow = "rule", "end")
  }, "", USE.NAMES = FALSE)
}

# The line kinds of `raw_lines` as Bingbot and as AdIdxBot read them, where
# they differ from `kinds`, the canonical ones: a list `bingbot`, `adidxbot`;
# NULL where no line holds a misspelled field name one of them obeys.
bing_crawler_kinds <- function(raw_lines, kinds) {
  at <- which(kinds == "end")
  out <- lapply(c(bingbot = "bingbot", adidxbot = "adidxbot"), function(own) {
    replace(kinds, at, bing_line_kinds(raw_lines[at], own))
  })
  # AdIdxBot obeys none that Bingbot does not.
  if (identical(out$bingbot, kinds)) NULL else out
}

# bing_line_kinds() read from Google's parsed rows alone, for a caller with
# no line bytes: a Google `User-agent` typo and a byte-order mark are not
# seen, so such a line reads as User-agent (to Bingbot, which obeys some such
# typos, it is one). Without the bytes, a line with
# no colon cannot be told from one rule 2a seals at (its first token
# unrecognized), so it stays malformed, as does a line Google reads as no
# field; nor is a colon-less Disallow or Crawl-delay set apart, so a stack
# warning calls each untested on Bing.
bing_parsed_kinds <- function(parsed, last_line) {
  kind <- rep("blank", last_line)
  rows <- !parsed$is_empty & !parsed$is_comment & parsed$line <= last_line
  ascii <- !grepl("[^\001-\177]", parsed$action, useBytes = TRUE)
  type <- parsed$type[rows]
  read <- c("user-agent" = "agent", allow = "rule", disallow = "rule")[type]
  read[is.na(read)] <- "end"
  read[!parsed$has_directive[rows] | parsed$missing_colon[rows] |
         !ascii[rows]] <- "malformed"
  kind[parsed$line[rows]] <- unname(read)
  kind
}

# Whether Yandex reads each User-agent line, `bytes` on Google's line number
# `line`, as a User-agent field: the key before its first colon, before any
# `#` and after leading spaces and tabs, is `user-agent` in any ASCII case,
# as the yandex backend's lexer reads it (ClassifyField), with the two
# readings the Yandex tester adds to it: a blank before the colon is
# trimmed (Y3, design/engine-disagreements.md class 4), and line 1's
# leading byte-order mark is skipped (class 2, served file). A Google typo
# (`Useragent`), a longer key (`User-agent foo:`) and a line with no colon
# are not User-agent lines to Yandex (ROBO-qezwufjc).
yandex_user_agent_lines <- function(bytes, line) {
  blank <- as.raw(c(0x20, 0x09))
  key <- charToRaw("user-agent")
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  vapply(seq_along(bytes), function(k) {
    b <- bytes[[k]]
    if (line[[k]] == 1L && length(b) >= 3L && identical(b[1:3], bom)) {
      b <- b[-(1:3)]
    }
    b <- b[seq_len(match(as.raw(0x23), b, nomatch = length(b) + 1L) - 1L)]
    colon <- match(as.raw(0x3a), b, nomatch = 0L)
    field <- which(!b[seq_len(max(colon - 1L, 0L))] %in% blank)
    length(field) > 0L &&
      identical(ascii_lower_raw_v1(b[field[[1L]]:field[[length(field)]]]),
                key)
  }, NA, USE.NAMES = FALSE)
}

# For each line l, the first flagged line after l, NA when none; so a
# caller finds its lines without scanning the file.
next_flagged_line <- function(flags) {
  at <- ifelse(flags, seq_along(flags), NA_integer_)
  nxt <- rev(cummin(rev(ifelse(is.na(at), .Machine$integer.max, at))))
  nxt <- c(nxt[-1L], .Machine$integer.max)
  nxt[nxt == .Machine$integer.max] <- NA_integer_
  nxt
}

# User-agent lines joined into one group across a non-rule line
# (ROBO-xepnhfgs), as a data frame like ai_training_rows(). Google's parser
# starts a new group only after an Allow or Disallow line (src/robots.cc,
# HandleUserAgent and seen_separator_), so each User-agent line of a group
# but the first joins the agents before it. Consecutive lines are the
# deliberate way to share rules and stay silent; a break between two agent
# lines of one group is reported on the later line:
# - user_agent_joined_across_directive (warning): a directive sits between
#   them. Bing ends the run at any field with a colon and an ASCII name but
#   User-agent, Allow and Disallow (design/engine-disagreements.md class 1;
#   stack_break_lines()), and one it reads as malformed is named as
#   untested on Bing; a crawler on a line Bing or Yandex does not read as
#   User-agent gets nothing there (ROBO-gkwhuxhz). Yandex ends it at
#   the first blank, comment or directive line with a colon
#   (stack_break_lines()); a line of a kind no capture covers (no colon) is
#   named as untested on Yandex instead.
# - user_agent_joined_across_blank (info): only blank or comment lines sit
#   between. Google and Bing join; Yandex splits (Y5).
# Policy-token lines are left to ai_training_token_stacked (one line, one
# report), and never count as earlier agents. A line naming no crawler, a
# line whose only earlier agents share its name and a group with no rule (or
# only empty ones) draw nothing. Linear in the lines: each message names at
# most five agents and three directive lines, and counts the rest.
joined_user_agent_diagnostics <- function(groups, parsed, views, cap = 5L) {
  agents <- groups$agents
  rules <- groups$rules
  n <- nrow(agents)
  if (n < 2L || nrow(rules) == 0L) {
    return(ai_training_rows())
  }
  family <- ai_training_kind(agents)$family
  # A line whose token runs on into a hidden directive key names no crawler
  # anyone meant (ROBO-bkzqgvai): it is neither joined nor an earlier agent.
  names_crawler <- (agents$global | nzchar(agents$key)) & !family &
    !agents$misnamed
  id <- ifelse(agents$global, "*", agents$key)
  # The line of each crawler whose value Google's matcher cuts, for the
  # sentence a row naming it adds (ROBO-zqyqbudf); NA otherwise. A value
  # Google reads no token from (`1bot`, `*bot`) names no crawler there, as
  # its user_agent_cut row says, so it is not one.
  agents$cut_line <- ifelse(agents$cut & nzchar(agents$key) & !family,
                            agents$line, NA_integer_)

  last_line <- max(parsed$line, agents$line)
  breaks <- stack_break_lines(parsed, last_line, agents, groups$bing)
  is_directive <- breaks$directive
  is_blank <- breaks$blank
  action <- ifelse(parsed$type == "unknown",
                   ascii_lower(ifelse(Encoding(parsed$action) == "bytes", "",
                                      parsed$action)),
                   parsed$type)
  # Where Bing ends a run, and the lines it reads as malformed, untested
  # there (stack_break_lines(); ROBO-ndiuemji, ROBO-gkwhuxhz) but for a line
  # of the shape at which Bing's tester ended a run on one date, and with
  # the similar line named for any other colon-less Disallow or Crawl-delay
  # (`bing_tested`; ROBO-twkgigtz). The prefix
  # counts the move-out advice checks a whole group with: lines Bing reads
  # as neither User-agent nor blank or comment lines (it ends a run at them
  # or reads them untested), and lines Yandex ends a run at or reads
  # untested. Bing and Yandex give a crawler nothing from a line they do
  # not read as User-agent (`bing_agent`, `yandex_agent`).
  # These are the readings of a token other than Bing's own crawlers. Where
  # Bingbot and AdIdxBot obey a misspelled field name of the file, what Bing
  # gives each of them is read from its own lines (`crawler_lines`;
  # ROBO-tteivedo), `*` giving Bingbot's too when no line names it.
  bing_lines <- function(breaks) {
    list(
      next_bing = next_flagged_line(breaks$bing_end),
      next_bing_unread = next_flagged_line(breaks$bing_unread),
      bing_tested = breaks$bing_tested,
      bing_agent = breaks$bing_agent,
      next_bing_agent = next_flagged_line(breaks$bing_agent)
    )
  }
  lines <- list(
    bing_unavailable = groups$bing_unavailable,
    next_directive = next_flagged_line(is_directive),
    next_yandex = next_flagged_line(breaks$yandex_end),
    next_unread = next_flagged_line(breaks$yandex_unread),
    yandex_agent = breaks$yandex_agent,
    next_yandex_agent = next_flagged_line(breaks$yandex_agent),
    other_count = c(0L, cumsum(breaks$bing_end | breaks$bing_unread)),
    yandex_count = c(0L, cumsum(breaks$yandex_end | breaks$yandex_unread)),
    row_of = match(seq_len(last_line), parsed$line)
  )
  lines <- c(lines, bing_lines(breaks))
  crawler_lines <- NULL
  if (!is.null(groups$bing_crawlers)) {
    agents$bing_crawler <- bing_named_crawlers(agents)
    crawler_lines <- lapply(groups$bing_crawlers, function(kinds) {
      replace(lines, names(bing_lines(breaks)), bing_lines(
        stack_break_lines(parsed, last_line, agents, kinds)
      ))
    })
    crawler_lines$star_bingbot <-
      !any(agents$bing_crawler == "bingbot" &
             crawler_lines$bingbot$bing_agent[agents$line])
  }
  blank_count <- cumsum(is_blank)
  # Directives that belong to a group, not the file: moving one out of the
  # run would change its meaning.
  group_level <- is_directive
  group_level[parsed$line[action %in% c("sitemap", "host", "clean-param")]] <-
    FALSE
  group_count <- cumsum(group_level)
  directive_count <- cumsum(is_directive)
  group_first_rule <- integer(max(agents$group))
  group_first_rule[rev(rules$group)] <- rev(rules$line)

  # The rule summary of each group, once.
  by_group <- split(seq_len(nrow(rules)), rules$group)
  rule_text <- vapply(by_group, function(rows) {
    # Empty values restrict nothing, so sharing them changes nothing.
    if (all(rules$empty[rows])) {
      return(NA_character_)
    }
    joined_rule_lines(rules$line[rows])
  }, "")
  block_text <- vapply(by_group, function(rows) {
    root <- rows[!is.na(rules$key[rows]) & rules$key[rows] == "disallow /"]
    allows <- rules$type[rows] == "allow" & !rules$empty[rows]
    if (length(root) == 0L || any(allows)) {
      return("")
    }
    sprintf(", including a full block (`Disallow: %s`, line %d)",
            render_validation_line(charToRaw(rules$value[[root[[1L]]]])),
            rules$line[[root[[1L]]]])
  }, "")

  # Indexed by group number; NA for a group with no rule, or none that
  # restricts anything.
  group_rules <- rep(NA_character_, max(agents$group))
  group_rules[as.integer(names(by_group))] <- rule_text
  group_block <- character(max(agents$group))
  group_block[as.integer(names(by_group))] <- block_text

  id_index <- match(id, unique(id))
  # How many User-agent lines name each crawler (`*` for a global line). An
  # empty `Disallow:` ending an earlier crawler's group is read by Yandex as
  # allowing every path, which lifts a block any other line naming it puts
  # it under, in another group or later in the same one, however the block
  # is spelled (empty_disallow_with_full_block). So no such advice is given
  # when an earlier agent of the group is named on any other line; that
  # withholds it where nothing would lift too, which is accepted
  # (ROBO-ndiuemji).
  name_count <- tabulate(id_index[agents$global | nzchar(agents$key)],
                         max(id_index))
  repeated <- (agents$global | nzchar(agents$key)) & name_count[id_index] > 1L

  # Two trackers of the distinct agents named so far: in the group (Google's
  # reading, for the warning) and since its last directive break (for the
  # info: Bing joins that span; at a break it reads (stack_break_lines())
  # it ends the run, and its reading of a malformed one is untested,
  # ROBO-ndiuemji, so the warning on that break names the agents before
  # it). An agent is seen in a span when seen_*[its id] is the span's
  # number, so no reset is needed; `firsts_*` keeps the first cap + 1
  # distinct agents, enough to name `cap` besides the joined one.
  # Plain vectors, not a list: assigning into a vector held in a list (or
  # passed to a function) would copy it on every agent line. `repeat_group`
  # counts the lines of the group so far naming a crawler named elsewhere.
  seen_group <- integer(max(id_index))
  # The last line naming each crawler, where Bing and Yandex are read from.
  latest_line <- integer(max(id_index))
  seen_run <- integer(max(id_index))
  span_group <- 0L
  span_run <- 0L
  firsts_group <- integer()
  firsts_run <- integer()
  distinct_group <- 0L
  distinct_run <- 0L
  repeat_group <- 0L
  # What each crawler follows in the engines' own parses (ROBO-krwiccrm).
  reach <- NULL
  out <- list()
  for (i in seq_len(n)) {
    g <- agents$group[[i]]
    k <- id_index[[i]]
    if (i == 1L || agents$group[[i - 1L]] != g) {
      span_group <- span_group + 1L
      firsts_group <- integer()
      distinct_group <- 0L
      repeat_group <- 0L
      span_run <- span_run + 1L
      firsts_run <- integer()
      distinct_run <- 0L
      group_start <- i
    } else {
      prev <- agents$line[[i - 1L]]
      cur <- agents$line[[i]]
      span <- cur - prev - 1L
      directives <- directive_count[[cur]] - directive_count[[prev]]
      blanks <- blank_count[[cur]] - blank_count[[prev]]
      # The info's run ends where Bing's does or its reading is untested: at
      # a line between that it reads as anything but User-agent, blank or
      # comment, a Google directive among them, or at `cur` itself when it
      # is no User-agent line to Bing (ROBO-gkwhuxhz). The warning on such a
      # line names the agents before it, where Google joins them.
      if (lines$other_count[[cur]] > lines$other_count[[prev + 1L]] ||
            !lines$bing_agent[[cur]]) {
        span_run <- span_run + 1L
        firsts_run <- integer()
        distinct_run <- 0L
      }
      kind <- if (directives > 0L) {
        "directive"
      } else if (span > 0L && blanks == span &&
                   group_first_rule[[g]] > 0L &&
                   directive_count[[group_first_rule[[g]] - 1L]] ==
                     directive_count[[cur]]) {
        # A directive later in the run breaks it: Bing ends it there when it
        # reads that line (stack_break_lines()), its reading of a malformed
        # one is untested, and that break's warning names these agents.
        "blank"
      } else {
        NA_character_
      }
      if (!is.na(kind) && names_crawler[[i]] && !is.na(group_rules[[g]])) {
        lifts <- FALSE
        if (identical(kind, "directive")) {
          own_seen <- seen_group[[k]] == span_group
          earlier <- firsts_group
          total <- distinct_group - own_seen
          lifts <- repeat_group > 0L
        } else {
          own_seen <- seen_run[[k]] == span_run
          earlier <- firsts_run
          total <- distinct_run - own_seen
        }
        earlier <- earlier[id_index[earlier] != k]
        shown <- min(cap, length(earlier))
        if (total > 0L) {
          # A line no later than any unnamed crawler's: the first unnamed one
          # kept, else the last named one (later firsts were not kept).
          hidden_from <- agents$line[[earlier[[min(shown + 1L,
                                                   length(earlier))]]]]
          if (is.null(reach)) {
            reach <- engine_reach(groups, views)
          }
          out[[length(out) + 1L]] <- joined_user_agent_row(
            kind, agents, i, group_start, earlier[seq_len(shown)],
            total - shown, prev, cur, directives,
            group_count[[cur]] == group_count[[prev]], lines, parsed, action,
            group_rules[[g]], group_block[[g]], lifts,
            from = latest_line[id_index[earlier[seq_len(shown)]]],
            hidden_from = hidden_from, rule_line = group_first_rule[[g]],
            crawler_lines = crawler_lines, reach = reach
          )
        }
      }
    }
    repeat_group <- repeat_group + repeated[[i]]
    if (names_crawler[[i]]) {
      latest_line[[k]] <- agents$line[[i]]
      if (seen_group[[k]] != span_group) {
        seen_group[[k]] <- span_group
        distinct_group <- distinct_group + 1L
        if (length(firsts_group) <= cap) firsts_group <- c(firsts_group, i)
      }
      if (seen_run[[k]] != span_run && lines$bing_agent[[agents$line[[i]]]]) {
        seen_run[[k]] <- span_run
        distinct_run <- distinct_run + 1L
        if (length(firsts_run) <= cap) firsts_run <- c(firsts_run, i)
      }
    }
  }
  if (length(out) == 0L) {
    return(ai_training_rows())
  }
  ai_training_rows(
    vapply(out, `[[`, 0L, "line"), vapply(out, `[[`, "", "severity"),
    vapply(out, `[[`, "", "code"), "user-agent",
    vapply(out, `[[`, "", "message")
  )
}

# A crawler named in a later group as well as an earlier one
# (ROBO-vnhirero): Google merges every group that names it (src/robots.cc;
# RFC 9309 section 2.2.1), and so do Bing (tester, bing-corpus
# `body-sel-bingbot-repeated-tier`) and Yandex (tester, ydx-02). A token is
# `*` for a global line and the merge key otherwise; groups are Google's, so
# a line joined into a group (ROBO-xepnhfgs) counts there. One info per
# later group and token, on the first line of that group naming it, listing
# the first line naming it in each earlier group (five at most, then a
# count). A later group with no rule line draws nothing. Policy-token lines
# are left to ai_training_token_stacked, and a line in `skip` (one a join,
# cut or inheritance report already owns) draws nothing but still counts for
# later groups: one line, one report. A line whose value holds a second
# directive key (`agents$hidden`, ROBO-bkzqgvai) is not the name it looks
# like, so it neither draws a row nor counts. `claude_user = FALSE` (a body
# that is not valid UTF-8, claude_reads_bytes()) draws no row naming
# Claude-User, which may read a line fewer; its lines still count.
# `has_bom = TRUE` (a full byte-order mark leads the body) leaves line 1 out
# as `hidden` does: Bing's tester reads no User-agent there (2026-11-13), so
# a rule moved from that group would bind bingbot anew (ROBO-dmoucgpb).
# `bing_follows` (bing_crawler_follows(), or NULL): where Bingbot or AdIdxBot
# drops a rule line of these groups, the row says that it does not follow
# every one of them (ROBO-tteivedo). Every row says which engines merge
# the groups named so far, each in its own parse (`views`, engine_views()),
# and gives advice only where all do (ROBO-krwiccrm).
repeated_group_diagnostics <- function(groups, skip = integer(), cap = 5L,
                                       claude_user = TRUE, has_bom = FALSE,
                                       bing_follows = NULL, views = NULL) {
  agents <- groups$agents
  if (has_bom) {
    agents <- agents[agents$line != 1L, , drop = FALSE]
  }
  if (nrow(agents) < 2L) {
    return(ai_training_rows())
  }
  family <- ai_training_kind(agents)$family
  keep <- (agents$global | nzchar(agents$key)) & !family & !agents$hidden
  id <- ifelse(agents$global, "*", agents$key)[keep]
  line <- agents$line[keep]
  group <- agents$group[keep]
  token <- agents$name[keep]
  global <- agents$global[keep]
  # The crawler a row names is its written value the token spells whole,
  # when one exists (ROBO-txnzyugl).
  written <- written_agent_names(id, token, agents$cut[keep])
  # The Bing crawler each token goes by, from any of its lines: Bing matches
  # no `adidxbot/2.0` to AdIdxBot.
  crawler_of <- character()
  if (!is.null(bing_follows)) {
    named <- bing_named_crawlers(agents[keep, ])
    if (bing_star_is_bingbot(groups$agents, groups$bing_crawlers)) {
      named[global] <- "bingbot"
    }
    crawler_of <- stats::setNames(named, id)[named != "canonical"]
    crawler_of <- crawler_of[!duplicated(names(crawler_of))]
  }
  first <- !duplicated(paste(id, group, sep = "\n"))
  id <- id[first]
  line <- line[first]
  group <- group[first]
  token <- token[first]
  global <- global[first]
  # Rows are in file order, so a token's rows come in group order. A later
  # group with no rule line adds no rules, so it is not reported.
  rank <- stats::ave(seq_along(id), id, FUN = seq_along)
  later <- which(rank > 1L & !line %in% skip & group %in% groups$rules$group)
  if (!claude_user) {
    later <- later[id[later] != "claude-user"]
  }
  if (length(later) == 0L) {
    return(ai_training_rows())
  }
  by_id <- split(seq_along(id), id)
  # Per such token, the rank of its first group with a rule line that its
  # crawler drops.
  apart_from <- lapply(stats::setNames(nm = names(crawler_of)), function(of) {
    dropped <- bing_follows[[crawler_of[[of]]]]$dropped
    match(TRUE, group[by_id[[of]]] %in%
            groups$rules$group[groups$rules$line %in% dropped])
  })
  # Per engine, the rank of a token's first group that it does not merge with
  # the others: one whose rules the crawler does not all follow, or whose line
  # naming it the engine does not read as User-agent (ROBO-krwiccrm).
  reach <- engine_reach(groups, views)
  whole <- c(NA, "all")
  split_from <- lapply(list(
    Bing = reach$bing_reads & reach$bing %in% whole & reach$bingbot %in% whole,
    Yandex = reach$yandex_reads & reach$yandex %in% whole
  ), function(merged) {
    merged <- merged[match(line, groups$agents$line)]
    lapply(by_id, function(rows) match(FALSE, merged[rows]))
  })
  message <- vapply(later, function(i) {
    earlier <- by_id[[id[[i]]]]
    earlier <- earlier[seq_len(rank[[i]] - 1L)]
    apart <- isTRUE(rank[[i]] >= apart_from[[id[[i]]]])
    shown <- line[earlier[seq_len(min(cap, length(earlier)))]]
    more <- length(earlier) - length(shown)
    several <- length(earlier) > 1L
    named <- if (global[[i]]) {
      if (claude_user) {
        "every crawler without a group of its own"
      } else {
        "every crawler without a group of its own, except Claude-User"
      }
    } else {
      ai_training_name(written[[id[[i]]]][[1L]])
    }
    follows <- if (global[[i]]) {
      "those crawlers follow"
    } else {
      paste(named, "follows")
    }
    splits <- vapply(split_from, function(from) {
      isTRUE(rank[[i]] >= from[[id[[i]]]])
    }, NA)
    limited <- any(splits)
    sprintf(
      paste0("`User-agent: %s` (line %d) names %s, as %s %s in %s already ",
             "%s. %s, so %s%s the rules of %s together. %s"),
      if (global[[i]]) "*" else ai_training_name(token[[i]]), line[[i]],
      named, if (several) "lines" else "line",
      joined_and(as.character(shown), more),
      if (several) "earlier groups" else "an earlier group",
      if (several) "do" else "does",
      if (limited) {
        paste(joined_and(c("Google", names(splits)[!splits]), 0L),
              if (all(splits)) "merges these groups" else "merge these groups")
      } else {
        paste("Google, Bing and Yandex merge every group that names the same",
              "crawler")
      },
      if (apart) "on Google " else if (limited) "there " else "",
      follows, if (several) "all these groups" else "both groups",
      paste0(if (apart) {
        sprintf("On Bing, %s does not follow every one of these groups. ",
                bing_crawler_labels[[crawler_of[[id[[i]]]]]])
      }, if (limited) {
        engine_groups_note
      } else {
        paste("If the groups came from separate blocks, put their rules in",
              "one group.")
      })
    )
  }, "")
  ai_training_rows(line[later], "info", "user_agent_repeated_group",
                   "user-agent", message)
}

# A User-agent line that repeats a name already in its own group
# (ROBO-wnuttuit). RFC 9309 section 2.2.1 matches a product token
# case-insensitively, so the group names the same crawler with or without the
# line to a reader of both. The blank, comment, Crawl-delay and
# unknown-field shapes between the two names were probed on the Bing and
# Yandex testers (2026-11-21) and change no probed decision. The name compared
# is the value as written, folded to ASCII lowercase, and `*` for a global
# line; a cut value keeps its full text, so `Foo Bot` and `foo` stay apart
# (ROBO-txnzyugl). Policy-token lines are dropped here and left to
# ai_training_*. A line in `skip` draws nothing but still counts as an earlier
# name; a line whose value holds a second directive key (`agents$hidden`,
# ROBO-bkzqgvai) does neither. A group with no rule line draws nothing, as
# in repeated_group_diagnostics(). One info per repeated line, naming the
# first line of its group with the same name. `claude_user = FALSE` draws no
# row for a Claude-User line, and `has_bom = TRUE` leaves line 1 out, as
# there: Bing would lose the name with the repeat (ROBO-dmoucgpb). The row
# says that the line can be deleted, except in a file with a misspelled field
# name that Bingbot obeys: there it says who reads this line and not the one
# it repeats, and ends in bing_names_note (ROBO-tteivedo). Nor where another
# reader does not have both lines in one group, or would join two groups
# without the repeat (`views`, engine_views(); ROBO-krwiccrm).
user_agent_duplicate_in_group_diagnostics <- function(groups,
                                                      skip = integer(),
                                                      claude_user = TRUE,
                                                      has_bom = FALSE,
                                                      views = NULL) {
  agents <- groups$agents
  if (has_bom) {
    agents <- agents[agents$line != 1L, , drop = FALSE]
  }
  family <- ai_training_kind(agents)$family
  keep <- (agents$global | nzchar(agents$key)) & !family & !agents$hidden
  agents <- agents[keep, , drop = FALSE]
  folded <- ifelse(agents$global, "*", ascii_lower(agents$name))
  pair <- paste(agents$group, folded, sep = "\n")
  first <- match(pair, pair)
  repeated <- which(first < seq_along(pair))
  repeated <- repeated[!agents$line[repeated] %in% skip &
                         agents$group[repeated] %in% groups$rules$group]
  if (!claude_user) {
    repeated <- repeated[agents$key[repeated] != "claude-user"]
  }
  if (length(repeated) == 0L) {
    return(ai_training_rows())
  }
  at <- agents$line[repeated]
  first_line <- agents$line[first[repeated]]
  apart <- rep(!is.null(groups$bing_crawlers), length(repeated))
  ending <- if (any(apart)) {
    who <- user_agent_duplicate_readers(groups, agents, pair)[repeated]
    paste0(".", ifelse(is.na(who), "", sprintf(
      " %s this line as a User-agent line and not line %d.", who, first_line
    )), " ", bing_names_note)
  } else {
    apart <- engine_joins(groups, views, at)
    for (reader in engine_readers(groups)) {
      view <- views(reader)
      own <- view$agent_group[match(at, view$agent_line)]
      other <- view$agent_group[match(first_line, view$agent_line)]
      apart <- apart | (!is.na(own) & (is.na(other) | own != other))
    }
    ifelse(apart, paste0(". ", engine_groups_note),
           ", and the line can be deleted.")
  }
  message <- sprintf(
    paste0("`User-agent: %s` (line %d) repeats `User-agent: %s` (line %d) ",
           "in the same group. Product tokens match case-insensitively (RFC ",
           "9309 section 2.2.1), so %sthe group names the same crawler with ",
           "or without this line%s"),
    ai_training_name(agents$name[repeated]), at,
    ai_training_name(agents$name[first[repeated]]), first_line,
    ifelse(apart, "for Google ", ""), ending
  )
  ai_training_rows(at, rep("info", length(repeated)),
                   "user_agent_duplicate_in_group", "user-agent", message)
}

# For each User-agent line of `agents`, who reads it as User-agent and no
# earlier line of its `pair` (the same group and name), with the verb
# ("Bingbot reads", "Bing and Yandex read"); NA where nobody does. Google
# reads every such line. On Bing a line naming one of its crawlers is for that
# crawler, `*` for Bingbot and every other crawler, and any other name for
# crawlers that obey exact field names only: where Bingbot or AdIdxBot does
# read the first line of the pair, "Bing" leaves it out. `groups` holds
# `bing_crawlers`.
user_agent_duplicate_readers <- function(groups, agents, pair) {
  reads <- lapply(c(list(bing = groups$bing), groups$bing_crawlers),
                  function(kinds) kinds[agents$line] == "agent")
  reads$yandex <- agents$yandex_agent
  alone <- lapply(reads, function(read) {
    read[read] <- !duplicated(pair[read])
    read
  })
  named <- bing_named_crawlers(agents)
  first <- match(pair, pair)
  both <- reads$bingbot[first] & reads$adidxbot[first]
  who <- rep("", nrow(agents))
  who[named == "adidxbot" & alone$adidxbot] <- "AdIdxBot"
  who[(named == "bingbot" | agents$global) & alone$bingbot] <- "Bingbot"
  # AdIdxBot obeys no misspelled name that Bingbot does not.
  who[named == "canonical" & alone$bing] <- "Bing"
  apart <- who == "Bing" & reads$bingbot[first]
  who[apart] <- ifelse(
    both, "Bing (for crawlers other than Bingbot and AdIdxBot)",
    "Bing (for crawlers other than Bingbot)"
  )[apart]
  yandex <- alone$yandex
  out <- rep(NA_character_, nrow(agents))
  out[nzchar(who)] <- paste(who[nzchar(who)], "reads")
  out[yandex] <- paste(who[yandex], "and Yandex read")
  out[yandex & !nzchar(who)] <- "Yandex reads"
  out
}

# Separate groups that give their crawlers the same rules (ROBO-rdxgnqhw).
# Consecutive User-agent lines share one group (RFC 9309 section 2.2.1), so
# their User-agent lines could be stacked over one copy of the rules. Every
# engine reads a User-agent line on its own, and Google, Bing and Yandex
# merge the groups naming one crawler (repeated_group_diagnostics()), so
# moving the lines keeps every crawler's rules, as long as each group reads
# alike everywhere. Google's parser accepts more spellings than the
# package's Bing and Yandex backends read alike (a typo, a longer key, a
# blank before the colon, no colon; the Bing and Yandex engines both trim a
# blank before the colon, design/engine-disagreements.md class 4), so only
# groups written in the plain form take part: every line
# from a group's first User-agent line to the next group must be a plain
# line (same_rules_line_kind()), and so must the next group's first line,
# since on Bing or Yandex a group runs on through a line they do not read
# as User-agent. So a group takes part only when:
# - it names no `*` (a `*` group is left out), no policy token, and no line
#   with an empty value or no token;
# - no line of it is in `skip` (a joined or cut User-agent line, or a line
#   holding a NUL the package's Bing and Yandex matchers read past);
# - from its first User-agent line to the next group, every line is a plain
#   User-agent, Allow or Disallow line within the parser's line buffer, a
#   blank or comment-only line, or a Sitemap after its last rule: a
#   Crawl-delay, Clean-param, Host or unknown line may be read as the
#   group's (Yandex ends a stacked group at each), and a stacked group
#   could not keep it;
# - the next group, if any, starts at a plain User-agent line; and
# - it has a rule line.
# Two groups are equal when their sets of rules as written are: each rule is
# its key, ASCII case folded, and its value bytes the parser reads
# (`written`, slash_written_rules()), blanks around them dropped. Order and
# exact repeats are ignored, an empty value stays a member, and `/x` and
# `/x*`, or `%7E` and `~`, stay apart: Yandex compares the pattern as
# written. A class of groups naming one crawler set only is
# user_agent_repeated_group's. Signatures are hashed, so the cost is linear
# in the lines: one info per class, on the first line of its first group,
# naming the other groups' first lines (five, then a count) and the stacked
# group (five User-agent lines and five rules, then counts).
same_rules_group_diagnostics <- function(groups, parsed, written, raw_lines,
                                         skip = integer(), cap = 5L) {
  info <- groups$groups
  agents <- groups$agents
  rules <- groups$rules
  if (nrow(info) < 2L || nrow(rules) == 0L) {
    return(ai_training_rows())
  }
  pos_agent <- match(agents$group, info$group)
  pos_rule <- match(rules$group, info$group)
  ok <- !info$global & seq_len(nrow(info)) %in% pos_rule
  bad_agent <- ai_training_kind(agents)$family |
    (!agents$global & !nzchar(agents$key))
  ok[pos_agent[bad_agent]] <- FALSE
  last_rule <- integer(nrow(info))
  last_rule[pos_rule] <- rules$line
  # Every physical line from the first group on, by its group (0 before).
  line <- seq_along(raw_lines)
  at <- findInterval(line, info$first_line)
  kind <- character(length(line))
  kind[at > 0L] <- same_rules_line_kind(raw_lines[at > 0L])
  p <- match(line, parsed$line)
  too_long <- is.na(p) | parsed$line_too_long[p]
  late_sitemap <- !is.na(p) & parsed$has_directive[p] &
    parsed$type[p] == "sitemap" & at > 0L &
    line > c(0L, last_rule)[at + 1L]
  plain <- (kind %in% c("agent", "rule") & !too_long) |
    kind == "blank" | late_sitemap
  ok[at[!plain & at > 0L]] <- FALSE
  # On Bing or Yandex a group runs on through a next group's first line
  # they do not read as User-agent.
  after <- info$first_line[-1L]
  ok[-nrow(info)][kind[after] != "agent" | too_long[after]] <- FALSE
  skip_at <- findInterval(skip, info$first_line)
  ok[skip_at[skip_at > 0L]] <- FALSE
  if (sum(ok) < 2L) {
    return(ai_training_rows())
  }

  take <- ok[pos_rule]
  kept <- written[take]
  member <- same_rules_members(kept)
  rule_pos <- pos_rule[take]
  signature <- vapply(split(member, rule_pos), function(m) {
    paste(sort(unique(m), method = "radix"), collapse = " ")
  }, "")
  members <- split(as.integer(names(signature)), signature)
  members <- members[lengths(members) > 1L]
  if (length(members) == 0L) {
    return(ai_training_rows())
  }
  agent_rows <- split(seq_len(nrow(agents)), pos_agent)
  crawler_set <- vapply(agent_rows, function(rows) {
    paste(sort(unique(agents$key[rows]), method = "radix"), collapse = " ")
  }, "")
  members <- Filter(function(m) {
    length(unique(crawler_set[as.character(m)])) > 1L
  }, members)
  if (length(members) == 0L) {
    return(ai_training_rows())
  }
  members <- members[order(vapply(members, min, 0L))]
  rule_rows <- split(seq_along(rule_pos), rule_pos)
  message <- vapply(members, function(m) {
    first <- m[[1L]]
    rows <- unlist(agent_rows[as.character(m)], use.names = FALSE)
    rows <- rows[!duplicated(agents$key[rows])]
    own <- rule_rows[[as.character(first)]]
    own <- own[!duplicated(member[own])]
    same_rules_message(
      info$first_line[[first]], info$first_line[m[-1L]],
      agents$name[rows], vapply(kept[own], same_rules_shown, ""), cap
    )
  }, "")
  line <- info$first_line[vapply(members, `[[`, 0L, 1L)]
  ai_training_rows(line, "info", "user_agent_groups_same_rules",
                   "user-agent", unname(message))
}

# Each line's kind in the plain form the same-rules check takes, read on
# bytes: "agent" for a User-agent line, "rule" for an Allow or Disallow
# line, "blank" for a blank or comment-only line, "other" for any other.
# A plain line is optional leading spaces and tabs, then the key exactly
# `user-agent`, `allow` or `disallow` in any ASCII case, then its colon at
# once; a User-agent line also needs a value before any `#` (a line a NUL
# cuts is the caller's `skip`). Every other spelling the parser accepts (a
# typo, a longer key such as `User-agent foo` or `Disallow foo`, a blank
# before the colon, no colon) is "other": Bing or Yandex may read it
# otherwise, or not at all. So is a line with a control byte other than
# tab before its first `#`: Google trims a VT or FF from a value, Bing and
# Yandex do not (a control byte in a comment is ignored everywhere). Line
# 1 behind a byte-order mark, full (EF BB
# BF) or partial (EF, EF BB), starts at 0xEF, so it is "other" too: the
# parser skips the mark, but Bing does not read that line as User-agent
# (design/backend-evidence-inventory.tsv, ed-02-bing). The key is folded
# on bytes, so a byte not valid in the session's encoding is never
# translated.
same_rules_line_kind <- function(raw_lines) {
  blank <- as.raw(c(0x20, 0x09))
  agent <- charToRaw("user-agent")
  rule <- list(charToRaw("allow"), charToRaw("disallow"))
  control <- as.raw(c(0x00:0x08, 0x0a:0x1f, 0x7f))
  vapply(raw_lines, function(bytes) {
    hash <- match(as.raw(0x23), bytes, nomatch = length(bytes) + 1L)
    if (any(bytes[seq_len(hash - 1L)] %in% control)) {
      return("other")
    }
    lead <- match(TRUE, !bytes %in% blank, nomatch = length(bytes) + 1L)
    bytes <- slash_drop(bytes, lead - 1L)
    if (length(bytes) == 0L || bytes[[1L]] == as.raw(0x23)) {
      return("blank")
    }
    colon <- match(as.raw(0x3a), bytes, nomatch = 0L)
    if (colon == 0L) {
      return("other")
    }
    key <- ascii_lower_raw_v1(bytes[seq_len(colon - 1L)])
    if (identical(key, agent)) {
      value <- slash_drop(bytes, colon)
      end <- match(as.raw(0x23), value, nomatch = length(value) + 1L)
      if (all(value[seq_len(end - 1L)] %in% blank)) "other" else "agent"
    } else if (any(vapply(rule, identical, NA, key))) {
      "rule"
    } else {
      "other"
    }
  }, "", USE.NAMES = FALSE)
}

# Each rule as written (`key:value`, slash_written_rules()) as the member of
# a group's rule set: its key, ASCII upper case folded, and its value,
# blanks around each dropped, as hex so any byte compares exactly. One pass
# over the bytes of all the rules: each rule's first `:` is its colon
# (a key holds none), and it ends the key.
same_rules_members <- function(written) {
  if (length(written) == 0L) {
    return(character())
  }
  # Every element is unmarked (slash_written_rules() builds each with
  # rawToChar()), so pasting them re-encodes nothing and charToRaw() keeps
  # each rule's bytes at the offsets `size` gives.
  size <- nchar(written, type = "bytes")
  bytes <- charToRaw(paste(written, collapse = ""))
  id <- rep.int(seq_along(written), size)
  pos <- seq_along(bytes)
  colon_at <- which(bytes == as.raw(0x3a))
  colon <- colon_at[match(seq_along(written), id[colon_at])][id]
  # The key, its colon included, then the value; the colon counts as a
  # blank, so the key's trailing blanks go with it.
  part <- 2L * id - (pos <= colon)
  solid <- !(bytes %in% as.raw(c(0x20, 0x09)) | pos == colon)
  seen <- cumsum(solid)
  start <- match(part, part)
  end <- length(part) + 1L - match(part, rev(part))
  keep <- seen - (seen[start] - solid[start]) > 0L & seen[end] - seen +
    solid > 0L
  upper <- pos < colon & bytes >= as.raw(0x41) & bytes <= as.raw(0x5a)
  bytes[upper] <- as.raw(as.integer(bytes[upper]) + 32L)
  token <- as.character(bytes)
  token[!keep] <- ""
  token[pos == colon] <- "-"
  width <- 2L * tabulate(id[keep], length(written)) + 1L
  last <- cumsum(width)
  substring(paste(token, collapse = ""), last - width + 1L, last)
}

# A rule as written (`key:value`, slash_written_rules()) as the message
# shows it: its key, plain (same_rules_line_kind()), and its value, blanks
# around it dropped. A byte outside printable ASCII is shown as an escape
# (render_validation_line()), so the message is a guide, not a byte-exact
# copy.
same_rules_shown <- function(written) {
  bytes <- charToRaw(written)
  colon <- match(as.raw(0x3a), bytes)
  value <- slash_drop(bytes, colon)
  keep <- which(!value %in% as.raw(c(0x20, 0x09)))
  value <- if (length(keep) == 0L) raw(0L) else value[min(keep):max(keep)]
  key <- bytes[seq_len(colon - 1L)]
  ai_training_name(paste0(
    render_validation_line(key), ":",
    if (length(value) > 0L) paste0(" ", render_validation_line(value))
  ))
}

# The message of one same-rules row: the first group's line `at`, the other
# groups' first lines `others`, the crawler names to stack and the shared
# rules as shown.
same_rules_message <- function(at, others, names, rules, cap = 5L) {
  several <- length(others) > 1L
  sprintf(
    paste0("The group at line %d and the %s %s give their crawlers the same ",
           "rules, as written. Consecutive User-agent lines share one group ",
           "(RFC 9309 section 2.2.1), and Google, Bing and Yandex read each ",
           "User-agent line the same wherever it stands, so these groups ",
           "could be one, with nothing between its User-agent lines: %s, ",
           "then %s. This is optional cleanup; each crawler keeps the same ",
           "rules."),
    at, if (several) "groups at lines" else "group at line",
    same_rules_list(as.character(others), cap, "group"),
    same_rules_list(sprintf("`User-agent: %s`", ai_training_name(names)),
                    cap, "User-agent line"),
    same_rules_list(sprintf("`%s`", rules), cap, "rule")
  )
}

# The first `cap` items, then a count of the rest named by `noun`.
same_rules_list <- function(items, cap, noun) {
  shown <- items[seq_len(min(cap, length(items)))]
  more <- length(items) - length(shown)
  if (more > 0L) {
    shown <- c(shown, sprintf("%d more %s%s", more, noun,
                              if (more > 1L) "s" else ""))
  }
  joined_and(shown, 0L)
}

# An empty `Disallow:` and a full block in the rules one crawler follows
# (ROBO-vnhirero): Google ignores the empty value, and Bing does too
# (tester, bing-corpus `body-ea-bingbot-empty-disallow-before-rule`), so
# both block every path; Yandex reads it as allowing every path that no
# longer Disallow matches (tester, ydx-11). Tokens merge as in
# tied_disallow_diagnostics(), within one group or across groups. A full
# block is as in wildcard_inheritance_diagnostics(): a `disallow /` key and
# no non-empty Allow. An every-path Allow is no such split: every engine
# allows, and `Allow: /` is disallow_tied_by_allow's. One warning per
# full-block line, on the first one a token follows, naming every token
# whose first it is. Linear in the agent and rule lines: flags are summed
# per group, then per token, and each message reads only its own tokens'
# groups and lines, through lookups by integer index built once
# (ROBO-hmpzayxr). `bing_follows` (bing_crawler_follows(), or NULL) tells
# where a misspelled User-agent line takes the full block from Bingbot or
# AdIdxBot (ROBO-tteivedo). Where another of a row's crawlers is not blocked
# on Bing, or gets no empty `Disallow:` on Yandex, by that engine's own parse
# (`views`, engine_views()), the row leaves that engine out and gives no
# advice, and says that the groups differ where they do (ROBO-krwiccrm).
# Returns a data frame of `line` and `message`.
empty_disallow_full_block_diagnostics <- function(groups, cap = 5L,
                                                  bing_follows = NULL,
                                                  views = NULL) {
  none <- data.frame(line = integer(), message = character(),
                     stringsAsFactors = FALSE)
  rules <- groups$rules
  agents <- groups$agents
  if (nrow(rules) == 0L || !any(rules$type == "disallow" & rules$empty)) {
    return(none)
  }
  family <- ai_training_kind(agents)$family
  # A line whose token runs on into a hidden directive key names no crawler
  # anyone meant (ROBO-bkzqgvai).
  keep <- (agents$global | nzchar(agents$key)) & !family & !agents$misnamed
  pair <- data.frame(
    id = ifelse(agents$global, "*", agents$key)[keep],
    group = agents$group[keep],
    stringsAsFactors = FALSE
  )
  # Every value written for a crawler, as written (ROBO-txnzyugl), and the
  # cut lines behind them (ROBO-zqyqbudf; none for `*`, which is not cut).
  kept_name <- agents$name[keep]
  kept_line <- agents$line[keep]
  kept_hidden <- agents$hidden[keep]
  written <- written_agent_names(pair$id, agents$crawler[keep],
                                 agents$cut[keep])
  cut_rows <- written_cut_rows(pair$id, agents$cut[keep])
  pair <- pair[!duplicated(paste(pair$id, pair$group, sep = "\n")), ,
               drop = FALSE]
  if (nrow(pair) == 0L) {
    return(none)
  }
  n_groups <- max(agents$group)
  is_empty <- rules$type == "disallow" & rules$empty
  is_root <- !is.na(rules$key) & rules$key == "disallow /"
  per_group <- function(flag) {
    tabulate(rules$group[flag], n_groups)[pair$group] > 0L
  }
  first_root <- rep(NA_integer_, n_groups)
  first_root[rev(rules$group[is_root])] <- rev(rules$line[is_root])
  per_id <- function(x) rowsum(as.integer(x), pair$id, reorder = FALSE)[, 1L]
  has_empty <- per_id(per_group(is_empty)) > 0L
  has_root <- per_id(per_group(is_root)) > 0L
  has_allow <- per_id(per_group(rules$type == "allow" & !rules$empty)) > 0L
  hit <- names(has_empty)[has_empty & has_root & !has_allow]
  if (length(hit) == 0L) {
    return(none)
  }
  # Every crawler a group names, before the pairs are cut to the hits,
  # indexed by group number.
  ids_of_group <- split(pair$id, factor(pair$group, seq_len(n_groups)))
  pair <- pair[pair$id %in% hit, , drop = FALSE]
  root_at <- first_root[pair$group]
  # Both split by id in factor()'s level order, the session collation's,
  # which is the order a message names its crawlers: kept as it was.
  anchor <- vapply(split(root_at, pair$id), min, 0L, na.rm = TRUE)
  groups_of <- split(pair$group, pair$id)
  # Lookups by integer index, built once (ROBO-hmpzayxr): each id's place
  # in `written` and `cut_rows`, each anchor's rule row, and each group's
  # empty and root rule lines. A set reads only its own.
  in_written <- match(names(anchor), names(written))
  anchor_row <- match(anchor, rules$line)
  by_group <- function(flag) {
    split(rules$line[flag], factor(rules$group[flag], seq_len(n_groups)))
  }
  empty_lines <- by_group(is_empty)
  root_lines <- by_group(is_root)
  longer_in <- tabulate(rules$group[rules$type == "disallow" & !rules$empty &
                                      !is_root], n_groups) > 0L
  # The tokens whose Bing crawler was blocked by exact field names alone and
  # is not as it reads the file, as the names of those crawlers.
  blocks <- function(view) {
    lines <- as.integer(names(view))
    any(lines %in% rules$line[is_root]) && !any(view == "allow")
  }
  freed <- names(bing_follows)[vapply(bing_follows, function(view) {
    blocks(view$exact) && !blocks(view$own)
  }, NA)]
  freed_id <- freed
  if ("bingbot" %in% freed &&
        bing_star_is_bingbot(agents, groups$bing_crawlers)) {
    freed_id[freed == "bingbot"] <- "*"
  }
  # The tokens that Bing blocks and those that Yandex gives an empty
  # `Disallow:`, each by its own parse (ROBO-krwiccrm).
  gets <- function(reader, flag, as = hit) {
    view <- views(reader)
    followed <- engine_followed(groups, view, as)
    followed$of %in%
      followed$key[followed$group %in% view$rule_group[flag]]
  }
  blocked <- function(reader, as = hit) {
    gets(reader, is_root, as) &
      !gets(reader, rules$type == "allow" & !rules$empty, as)
  }
  bing_holds <- blocked("bing")
  for (own in intersect(names(bing_crawler_labels), hit)) {
    bing_holds[hit == own] <- blocked(own, own) || own %in% freed_id
  }
  if ("*" %in% hit && !"*" %in% freed_id && !is.null(groups$bing_crawlers) &&
        bing_star_is_bingbot(agents, groups$bing_crawlers)) {
    bing_holds[hit == "*"] <- bing_holds[hit == "*"] &&
      blocked("bingbot", "bingbot")
  }
  yandex_holds <- gets("yandex", is_empty)
  # An engine can also be left out because it reads a line of these as no rule.
  alike <- all(engine_parts_alike(groups, views, agents$line))
  # A group's rule lines that a set's message names.
  lines_in <- function(by, gs) sort(unlist(by[gs], use.names = FALSE))
  sets <- split(seq_along(anchor), factor(anchor, sort(unique(anchor))))
  message <- vapply(sets, function(at_set) {
    ids <- names(anchor)[at_set]
    names <- unlist(lapply(seq_along(ids), function(i) {
      if (ids[[i]] == "*") "*" else
        ai_training_name(written[[in_written[[at_set[[i]]]]]])
    }), use.names = FALSE)
    cut_at <- unlist(cut_rows[in_written[at_set]], use.names = FALSE)
    note <- cut_agent_note(kept_name[cut_at], kept_line[cut_at],
                           kept_hidden[cut_at])
    global_only <- identical(names, "*")
    several <- global_only || length(names) > 1L
    crawlers <- if (global_only) {
      "every crawler without a group of its own"
    } else {
      shown <- names[seq_len(min(cap, length(names)))]
      shown[shown == "*"] <- "every crawler without a group of its own"
      joined_and(shown, length(names) - length(shown))
    }
    gs <- unique(unlist(groups_of[at_set], use.names = FALSE))
    empties <- lines_in(empty_lines, gs)
    roots <- lines_in(root_lines, gs)
    # The groups holding the lines named: each rule line is in one group.
    with_empty <- gs[lengths(empty_lines[gs]) > 0L]
    with_root <- gs[lengths(root_lines[gs]) > 0L]
    first <- at_set[[1L]]
    at <- as.integer(anchor[[first]])
    anchor_group <- rules$group[[anchor_row[[first]]]]
    signature <- vapply(groups_of[at_set], function(g) {
      paste(lines_in(empty_lines, g), collapse = " ")
    }, "")
    reach <- if (all(c(with_empty, with_root) == anchor_group)) {
      if (length(empties) == 1L) "is in the same group" else
        "are in the same group"
    } else if (length(unique(signature)) > 1L) {
      "each reach some of them through the group merge"
    } else {
      sprintf("%s %s through the group merge",
              if (length(empties) == 1L) "reaches" else "reach",
              if (global_only) "the same crawlers" else crawlers)
    }
    longer <- any(longer_in[gs])
    yandex <- if (longer) {
      "allowing every path that no longer `Disallow` matches"
    } else {
      "allowing every path and blocks nothing"
    }
    # Deleting a line is offered only when its group names no crawler
    # outside this report; otherwise it would change their rules too.
    only_these <- function(lg) {
      all(unlist(ids_of_group[lg], use.names = FALSE) %in% ids)
    }
    advice <- function(lines, lg) {
      if (only_these(lg)) {
        paste("delete", joined_rule_lines(lines))
      } else {
        sprintf(paste0("give %s a group of %s own without %s, which other ",
                       "crawlers share"),
                if (several) "them" else "it",
                if (several) "their" else "its", joined_rule_lines(lines))
      }
    }
    on_bing <- all(bing_holds[hit %in% ids])
    on_yandex <- all(yandex_holds[hit %in% ids])
    paste0(sprintf(
      paste0("%s`Disallow: %s` (line %d) blocks every path for %s, and the ",
             "empty `Disallow:` on %s %s. %s an empty `Disallow:` and %s ",
             "every path%s%s.%s"),
      if (on_bing) "" else "On Google, ",
      ai_training_name(render_validation_line(charToRaw(
        rules$value[[anchor_row[[first]]]]
      ))),
      at, crawlers, joined_rule_lines(empties), reach,
      if (on_bing) "Google and Bing ignore" else "Google ignores",
      if (on_bing) "block" else "blocks",
      if (on_bing && any(freed_id %in% ids)) {
        sprintf(" (but Bing does not for %s, which reads the groups otherwise)",
                paste(bing_crawler_labels[freed[freed_id %in% ids]],
                      collapse = " or "))
      } else {
        ""
      },
      if (on_yandex) paste("; Yandex reads it as", yandex) else "",
      if (on_bing && on_yandex) {
        sprintf(
          " If %s meant to be let in, %s; if %s meant to be kept out, %s.",
          if (several) "these crawlers are" else paste(names[[1L]], "is"),
          advice(roots, with_root), if (several) "they are" else "it is",
          advice(empties, with_empty)
        )
      } else if (alike) {
        ""
      } else {
        paste0(" ", engine_groups_note)
      }
    ), note)
  }, "")
  data.frame(line = as.integer(names(sets)), message = unname(message),
             stringsAsFactors = FALSE)
}

# The lines of a group's rules for a message: up to five as written, with
# consecutive lines as a range, and more as a range plus a count.
joined_rule_lines <- function(lines, cap = 5L) {
  if (length(lines) > cap) {
    return(sprintf("lines %d-%d (%d rules)", min(lines), max(lines),
                   length(lines)))
  }
  run <- cumsum(c(TRUE, diff(lines) != 1L))
  parts <- vapply(split(lines, run), function(x) {
    if (length(x) == 1L) as.character(x) else sprintf("%d-%d", x[[1L]],
                                                       x[[length(x)]])
  }, "", USE.NAMES = FALSE)
  paste(if (length(lines) == 1L) "line" else "lines",
        joined_and(parts, 0L))
}

# "a", "a and b", "a, b and c", with "and k more" for a count left out.
joined_and <- function(items, more) {
  if (more > 0L) {
    items <- c(items, sprintf("%d more", more))
  }
  k <- length(items)
  if (k == 1L) {
    return(items)
  }
  paste(toString(items[-k]), "and", items[[k]])
}

# One report as list(line, severity, code, message). `n_directives` counts
# the directive lines between `prev` and `cur`; `lines` holds the next-line
# lookups of joined_user_agent_diagnostics(). `lifts`: an earlier agent is
# also named on another User-agent line, whose block an empty `Disallow:`
# may lift on Yandex, so that advice is left out. `from`: the last line
# naming each of `earlier`; `hidden_from`: a line no later than any naming
# the `more` crawlers not named; `rule_line`: the group's first rule.
# `crawler_lines`: `lines` as Bingbot and as AdIdxBot read the file, and
# `star_bingbot`, whether Bingbot falls back to `*`; NULL where they read it
# as `lines` does. `reach` is engine_reach(): a message says what Bing and
# Yandex do, and gives advice, only where their own parses bear it out.
joined_user_agent_row <- function(kind, agents, i, group_start, earlier, more,
                                  prev, cur, n_directives, file_level, lines,
                                  parsed, action, rule_text, block_text,
                                  lifts = FALSE, from = NULL,
                                  hidden_from = NULL, rule_line = NULL,
                                  crawler_lines = NULL, reach) {
  # What the crawlers on `rows` follow is as a sentence says: all of the
  # group's rules (`gives`) or none of them.
  follows <- function(of, gives) {
    all(of %in% c(NA, if (gives) "all" else "none"))
  }
  # A line quoted as written; a crawler named as `crawler` gives it, the
  # token Google reads for a line hiding a directive key (ROBO-bkzqgvai).
  name <- function(rows) {
    ifelse(agents$global[rows], "*", ai_training_name(agents$name[rows]))
  }
  who <- function(rows) {
    ifelse(agents$global[rows], "*", ai_training_name(agents$crawler[rows]))
  }
  crawlers <- function(rows) {
    ifelse(agents$global[rows], "every crawler without a group of its own",
           ai_training_name(agents$crawler[rows]))
  }
  plural <- length(earlier) + more > 1L
  agent <- name(i)
  # The first line after `prev` where Yandex ends the run, and the first of
  # a kind no capture covers (stack_break_lines()); NA when none lies before
  # `cur`. A blank-line run has only the first.
  yandex <- lines$next_yandex[[prev]]
  if (!is.na(yandex) && yandex >= cur) {
    yandex <- NA_integer_
  }
  unread <- lines$next_unread[[prev]]
  if (!is.na(unread) && unread >= cur) {
    unread <- NA_integer_
  }
  if (lines$bing_unavailable) {
    off <- if (!lines$yandex_agent[[prev]]) prev else
      if (lines$yandex_agent[[cur]]) NA_integer_ else cur
    unavailable <- bing_stack_unavailable(yandex, unread, off)
  }
  if (identical(kind, "blank")) {
    named_rows <- c(i, earlier)
    bing_one <- !lines$bing_unavailable &&
      follows(c(reach$bing[named_rows], reach$bingbot[named_rows]), TRUE)
    shared <- joined_and(
      sprintf("`User-agent: %s` (line %d)", name(earlier),
              agents$line[earlier]), more
    )
    short <- joined_and(
      ifelse(agents$global[earlier], "`*`", who(earlier)), more
    )
    message <- sprintf(
      paste0("`User-agent: %s` (line %d) shares a group with %s: only blank ",
             "or comment lines come between them, and a `User-agent` line ",
             "starts a new group only after an `Allow` or `Disallow` line. ",
             "%s one group, so the rules on %s apply to %s%s. %s"),
      agent, cur, shared, if (bing_one) "Google and Bing read" else
        "Google reads", rule_text, if (plural) "all of them" else "both",
      block_text,
      if (lines$bing_unavailable) {
        unavailable
      } else if (bing_one && follows(reach$yandex[earlier], FALSE)) {
        sprintf(
          paste0("Yandex ends a group at every blank or comment line, as ",
                 "at line %d, and gives %s no rules. ",
                 "If %s meant to share these rules, remove the blank or ",
                 "comment lines; if not, give %s %s own rules before line %d."),
          yandex, short, if (plural) "they are all" else "both are", short,
          if (plural) "their" else "its", cur
        )
      } else {
        engine_groups_note
      }
    )
    message <- paste0(message, cut_agent_note(agents$name[named_rows],
                                              agents$cut_line[named_rows],
                                              agents$hidden[named_rows]))
    return(list(line = cur, severity = "info",
                code = "user_agent_joined_across_blank", message = message))
  }

  # The first three directive lines between; n_directives counts them all.
  between <- integer()
  at <- lines$next_directive[[prev]]
  while (length(between) < 3L && at < cur) {
    between <- c(between, at)
    at <- lines$next_directive[[at]]
    if (is.na(at)) break
  }
  rows <- lines$row_of[between]
  # A key not in printable ASCII is not quoted; `raw_text` carries it.
  key <- parsed$action[rows]
  unprintable <- Encoding(key) == "bytes" |
    !grepl("^[ -~]+$", key, useBytes = TRUE)
  key[unprintable] <- "unknown field"
  key[!unprintable] <- ai_training_name(key[!unprintable])
  key[parsed$type[rows] == "sitemap"] <- "Sitemap"
  # Where Bing and Yandex end the run a crawler named on line `from` is in,
  # before `cur`. Bing's end: the first line it reads as a Sitemap,
  # Crawl-delay or unknown field (stack_break_lines()), one it reads as
  # malformed coming first being untested there (ROBO-ndiuemji), or one of
  # the shape at which Bing's tester ended a run, with the similar line
  # named for any other colon-less Disallow or Crawl-delay (`bing_tested`;
  # ROBO-twkgigtz).
  before_cur <- function(x) if (!is.na(x) && x < cur) x else NA_integer_
  # A crawler named on a line an engine does not read as User-agent gets
  # nothing from that line there (`bing_self`, `yandex_self`, the end then
  # being `from` itself; ROBO-gkwhuxhz).
  # A break cuts the crawler off only where a line the engine reads as
  # User-agent follows it before the group's first rule: with none, as when
  # `cur` is no User-agent line to it, the rules still reach the run the
  # break sealed (`cuts()`; ROBO-gkwhuxhz).
  cuts <- function(at, next_agent) {
    if (!is.na(at) && !is.na(next_agent[[at]]) &&
          next_agent[[at]] < rule_line) {
      at
    } else {
      NA_integer_
    }
  }
  ends_from <- function(from, lines) {
    bing <- cuts(before_cur(lines$next_bing[[from]]), lines$next_bing_agent)
    bing_unread <- cuts(before_cur(lines$next_bing_unread[[from]]),
                        lines$next_bing_agent)
    if (!is.na(bing) && !is.na(bing_unread) && bing_unread > bing) {
      bing_unread <- NA_integer_
    }
    yandex <- cuts(before_cur(lines$next_yandex[[from]]),
                   lines$next_yandex_agent)
    unread <- cuts(before_cur(lines$next_unread[[from]]),
                   lines$next_yandex_agent)
    bing_self <- !lines$bing_agent[[from]]
    yandex_self <- !lines$yandex_agent[[from]]
    if (bing_self) {
      bing <- from
      bing_unread <- NA_integer_
    }
    if (yandex_self) {
      yandex <- from
      unread <- NA_integer_
    }
    reads <- vapply(crawler_lines[c("bingbot", "adidxbot")], function(own) {
      !is.null(own) && own$bing_agent[[from]]
    }, NA)
    list(bing = bing, bing_unread = bing_unread, yandex = yandex,
         unread = unread, bing_self = bing_self, yandex_self = yandex_self,
         bing_only = bing_crawler_labels[bing_self & reads],
         bing_tested = if (is.na(bing_unread)) "" else {
           lines$bing_tested[[bing_unread]]
         })
  }
  from_prev <- ends_from(prev, lines)
  bing <- from_prev$bing
  more_lines <- n_directives - length(between)
  named <- joined_and(
    sprintf("the `%s` on line %d", key, between), more_lines
  )
  if (more_lines > 0L) {
    named <- paste(named, "lines")
  }
  verb <- if (n_directives == 1L) "does" else "do"
  first_line <- agents$line[[group_start]]
  gainers <- joined_and(crawlers(earlier), more)
  # What Bing and Yandex give the earlier crawlers, read from the last line
  # naming each: a break after it cuts it off, so an engine that may join
  # across the lines before `cur` is never named for a crawler a break cut
  # off (ROBO-byybbdct). Crawlers with the same sentence share it, the
  # latest named first. The crawlers counted but not named are named no
  # earlier than `hidden_from`, and a later line has no break that its run
  # lacks; so when Bing and Yandex conclude for `hidden_from` as for
  # `prev`, they conclude so for each of them, who join `prev`'s sentence.
  # Otherwise no engine is said to give them the rules.
  sentence <- function(e) {
    joined_engines_sentence(e$bing, e$bing_unread, e$yandex, e$unread,
                            e$bing_self, e$yandex_self, e$bing_only,
                            e$bing_tested)
  }
  gives <- function(e) c(is.na(e$bing), is.na(e$yandex))
  # Each crawler is read from its own lines (`crawler_lines`); one not named
  # may be any of them, so all readings must agree for it.
  ends <- lapply(seq_along(from), function(j) {
    own <- if (!is.null(crawler_lines)) {
      crawler_lines[[agents$bing_crawler[[earlier[[j]]]]]]
    }
    ends_from(from[[j]], if (is.null(own)) lines else own)
  })
  text <- vapply(ends, sentence, "")
  # Whether the sentence for `e` holds for a crawler that follows `bing` and
  # `yandex` (elements of `reach`) there.
  holds <- function(e, bing, yandex) {
    (is.na(e$bing) && !is.na(e$bing_unread) || follows(bing, is.na(e$bing))) &&
      (is.na(e$yandex) && !is.na(e$unread) ||
         follows(yandex, is.na(e$yandex)))
  }
  true <- all(vapply(seq_along(ends), function(j) {
    holds(ends[[j]], reach$bing[[earlier[[j]]]], reach$yandex[[earlier[[j]]]])
  }, NA))
  # Bingbot, where it falls back to `*` and reads the file otherwise than the
  # other crawlers that do.
  star <- match(TRUE, agents$global[earlier])
  star_text <- if (!is.na(star) && isTRUE(crawler_lines$star_bingbot)) {
    star_ends <- ends_from(from[[star]], crawler_lines$bingbot)
    true <- true && holds(star_ends, reach$bingbot[[earlier[[star]]]], NA)
    sentence(star_ends)
  }
  star_apart <- !is.null(star_text) && star_text != text[[star]]
  prev_text <- sentence(from_prev)
  hidden_with_prev <- more > 0L && all(vapply(
    c(list(lines), crawler_lines[c("bingbot", "adidxbot")]),
    function(own) {
      is.null(own) ||
        identical(gives(ends_from(hidden_from, own)), gives(from_prev))
    }, NA
  ))
  sets <- unique(text[order(from, decreasing = TRUE)])
  if (hidden_with_prev && !prev_text %in% sets) {
    sets <- c(prev_text, sets)
  }
  others <- function(k) {
    sprintf("%d other crawler%s", k, if (k == 1L) "" else "s")
  }
  engines <- vapply(sets, function(set) {
    in_set <- which(text == set)
    n_more <- if (hidden_with_prev && set == prev_text) more else 0L
    to <- if (length(in_set) == 0L) {
      others(n_more)
    } else {
      names <- crawlers(earlier[in_set])
      if (star_apart) {
        names[agents$global[earlier[in_set]]] <-
          "every other crawler without a group of its own"
      }
      joined_and(names, n_more)
    }
    paste(set, "\001 to", to)
  }, "", USE.NAMES = FALSE)
  if (star_apart) {
    engines <- c(engines, paste(star_text, "\001 to Bingbot"))
  }
  if (more > 0L && !hidden_with_prev) {
    engines <- c(engines, sprintf(paste("Whether Bing and Yandex give them",
                                        "to the %s depends on where each is",
                                        "named"), others(more)))
  }
  engines[[1L]] <- sub("\001", "these rules", engines[[1L]], fixed = TRUE)
  engines <- paste(sub("\001", "them", engines, fixed = TRUE),
                   collapse = ". ")
  ticks <- joined_and(sprintf("`%s`", who(earlier)), more)
  # Deleting a named crawler's line leaves it to a `User-agent: *` group,
  # whose rules it then gets on every engine (ROBO-ndiuemji); deleting a
  # `*` line leaves nothing to fall back to.
  delete <- if (file_level && i - group_start == 1L &&
                  agents$global[[group_start]]) {
    sprintf("delete line %d if it is there only to hold %s",
            first_line, if (n_directives == 1L) {
              sprintf("the `%s`", key)
            } else {
              "the lines after it"
            })
  }
  # The advice for agents not meant to get the rules. Where an earlier agent
  # is named on another User-agent line too, an empty `Disallow:` may lift a
  # block that line puts it under on Yandex (`lifts`), so then only the
  # deletion is offered, if any.
  unmeant <- if (lifts) {
    delete
  } else {
    sprintf(paste0("end %s group before line %d with an empty `Disallow:` ",
                   "line, which blocks nothing%s"),
            if (plural) "their" else "its", cur,
            if (is.null(delete)) "" else paste(", or", delete))
  }
  # The advice for agents meant to get them, checked over the whole group
  # from its first line to its first rule once the directives between
  # `prev` and `cur` are moved out (ROBO-byybbdct). Any other line left in
  # it that Bing reads as neither a User-agent line nor a blank or comment
  # line (another directive, a `User-agent` typo, a line Google reads as no
  # field) still ends the run on Bing, or is untested there or (`Crawl-delay
  # 5`) ended it on Bing's tester, so the move is not offered; a blank or
  # comment line, or a line Yandex ends a run at or reads untested, leaves
  # Yandex's reading as it was, so only Google and Bing are said to read one
  # group. Where Bing's reading of every line moved is untested, it is not
  # said to split the group now.
  span_count <- function(count) count[[rule_line]] - count[[first_line]]
  bing_one <- span_count(lines$other_count) == n_directives
  yandex_one <- span_count(lines$yandex_count) == n_directives
  meant <- if (file_level && bing_one) {
    moved <- if (n_directives == 1L) {
      sprintf("line %d", between)
    } else {
      paste("lines", joined_and(as.character(between), more_lines))
    }
    sprintf("move %s out from between the `User-agent` lines, so %s", moved,
            if (!is.na(bing)) {
              "Bing reads one group too"
            } else if (yandex_one) {
              "every parser reads one group"
            } else {
              "Google and Bing read one group"
            })
  }
  was <- if (plural) "were" else "was"
  advice <- if (!is.null(unmeant)) {
    sprintf(" If %s %s not meant to get these rules, %s%s.", ticks, was,
            unmeant, if (is.null(meant)) "" else {
              sprintf("; if %s meant to, %s",
                      if (plural) "they were" else "it was", meant)
            })
  } else if (!is.null(meant)) {
    sprintf(" If %s %s meant to get these rules, %s.", ticks, was, meant)
  } else {
    ""
  }
  opener <- name(group_start)
  opener <- if (nzchar(opener)) {
    sprintf("`User-agent: %s` opened", opener)
  } else {
    "opened"
  }
  message <- sprintf(
    paste0("`User-agent: %s` (line %d) joins the group that ",
           "%s on line %d. For Google, a `User-agent` ",
           "line starts a new group only after an `Allow` or `Disallow` ",
           "line, and lines %d-%d have none; %s %s not end a group. So the ",
           "rules on %s apply to %s as well as to %s%s. %s"),
    agent, cur, opener, first_line, first_line, cur, named, verb,
    rule_text, gainers, crawlers(i), block_text,
    if (lines$bing_unavailable) unavailable else
      if (true) paste0(engines, ".", advice) else engine_groups_note
  )
  # The message names the opener as well, which may also be in `earlier`.
  named_rows <- unique(c(i, group_start, earlier))
  message <- paste0(message, cut_agent_note(agents$name[named_rows],
                                            agents$cut_line[named_rows],
                                            agents$hidden[named_rows]))
  list(line = cur, severity = "warning",
       code = "user_agent_joined_across_directive", message = message)
}

# The user_agent_joined_across_directive sentence on Bing and Yandex, ending
# "gives" for the crawlers that follow. `bing` and `yandex` are the lines
# where each ends the group, NA when none lies before the joined line;
# `bing_unread` and `unread` the first lines between whose reading on that
# engine is untested, NA when none comes before its end. An engine ends the
# group "at" its end line, or "by" it when an untested line comes first.
# `bing_self`, `yandex_self`: the engine does not read the crawler's own
# line, its end, as User-agent; `bing_only` the labels of Bing's crawlers
# that do, for its misspelled field name (ROBO-tteivedo). An engine with
# neither an end nor an untested line gives the rules (ROBO-gkwhuxhz).
# `bing_tested`: the `bing_tested` of `bing_unread` (stack_break_lines()):
# for a line of the shape at which Bing's tester ended a run, that is said
# instead of "untested", and for any other colon-less Disallow or
# Crawl-delay the similar line is named after it (bing_stack_reading();
# ROBO-twkgigtz). Either way the sentence keeps Bing's reading apart from
# Yandex's.
joined_engines_sentence <- function(bing, bing_unread, yandex, unread,
                                    bing_self = FALSE, yandex_self = FALSE,
                                    bing_only = character(),
                                    bing_tested = "") {
  # `bing_unread` always lies before `bing`: the caller stops at Bing's end.
  if (!is.na(unread) && !is.na(yandex) && unread > yandex) {
    unread <- NA_integer_
  }
  ends <- function(end, untested, tested = "") {
    if (is.na(untested)) {
      sprintf("at line %d", end)
    } else {
      sprintf("by line %d (%s)", end,
              bing_stack_reading(untested, tested, "its"))
    }
  }
  bing_reads <- function() bing_stack_reading(bing_unread, bing_tested)
  tested <- nzchar(bing_tested)
  only <- paste(bing_only, collapse = " and ")
  clause <- function(end, untested, self, only = "", tested = "") {
    if (self && nzchar(only)) {
      sprintf("reads line %d as a User-agent line only for %s", end, only)
    } else if (self) {
      sprintf("does not read line %d as a User-agent line", end)
    } else {
      paste("ends the group", ends(end, untested, tested))
    }
  }
  if (!is.na(bing) && !is.na(yandex)) {
    if (bing_self && yandex_self && bing == yandex && !nzchar(only)) {
      return(sprintf(paste("Bing and Yandex do not read line %d as a",
                           "User-agent line, so neither gives"), bing))
    }
    if (bing_self || yandex_self) {
      return(sprintf("Bing %s, and Yandex %s, so neither gives",
                     clause(bing, bing_unread, bing_self, only, bing_tested),
                     clause(yandex, unread, yandex_self)))
    }
    if (bing == yandex && identical(bing_unread, unread) && !tested) {
      return(if (is.na(unread)) {
        sprintf("Bing and Yandex end the group at line %d, so neither gives",
                bing)
      } else {
        sprintf(paste("Bing and Yandex end the group by line %d (their",
                      "readings of line %d are untested), so neither gives"),
                bing, unread)
      })
    }
    return(sprintf("Bing ends the group %s, and Yandex %s, so neither gives",
                   ends(bing, bing_unread, bing_tested), ends(yandex, unread)))
  }
  if (!is.na(bing)) {
    if (is.na(unread)) {
      return(sprintf("Bing %s, so only Yandex gives",
                     clause(bing, bing_unread, bing_self, "", bing_tested)))
    }
    return(sprintf(paste("Yandex's reading of line %d is untested; Bing %s,",
                         "so it does not give"),
                   unread,
                   clause(bing, bing_unread, bing_self, "", bing_tested)))
  }
  if (!is.na(yandex)) {
    if (is.na(bing_unread)) {
      return(sprintf("Yandex %s, so only Bing gives",
                     clause(yandex, unread, yandex_self)))
    }
    return(sprintf("%s; Yandex %s, so it does not give", bing_reads(),
                   clause(yandex, unread, yandex_self)))
  }
  if (is.na(bing_unread) && is.na(unread)) {
    return("Bing and Yandex both give")
  }
  if (is.na(bing_unread)) {
    return(sprintf(paste("Yandex's reading of line %d is untested, so it",
                         "may give, and Bing gives"), unread))
  }
  if (is.na(unread)) {
    return(sprintf("%s, so it may give, and Yandex gives", bing_reads()))
  }
  if (tested) {
    return(sprintf(paste("%s; Yandex's reading of line %d is untested, so",
                         "either may give"), bing_reads(), unread))
  }
  if (bing_unread == unread) {
    sprintf(paste("Bing's and Yandex's readings of line %d are untested, so",
                  "either may give"), unread)
  } else {
    sprintf(paste("Bing's reading of line %d and Yandex's of line %d are",
                  "untested, so either may give"), bing_unread, unread)
  }
}

# A crawler obeys only the groups that name it (merged, as Google does) and
# never the `*` group (ROBO-gfjotdrr). For each named agent, the `*` rules
# missing from its effective rules, as a list of list(line, code, severity,
# agents, missing, message): `line` is the first User-agent line of the
# first group naming the agents, `code` wildcard_disallows_not_inherited
# (warning, lost `*` Disallows; ROBO-pbwijkdq) or
# wildcard_rules_not_inherited (info, the rest), `agents` their values as
# written, `missing` the lines of the rules the row reports (uncapped) and
# `message` the capped text. An agent whose rules are all explicit allow-all
# (an empty Disallow, or a `*` Allow matching every path) gets no info row,
# only the warning; an empty Allow is a no-op and is not
# counted, so an agent with no other rule is not exempt. A `*` Allow matching
# every path is never a missing rule (ROBO-gkuuwbgc): the named group's own
# rules are what the crawler follows. Rows come in anchor-line order: agents
# are visited in the order they are first named. A full block (ROBO-bwpacxtq)
# is a named agent whose merged groups disallow `/` (rule key `disallow /`,
# so a `$`-anchored value is not one) and hold no non-empty Allow; an empty
# Allow does not cancel it. Its lost `*` Disallows add nothing, so only its
# lost `*` Allows are listed. `claude_user = FALSE` (a body that is not
# valid UTF-8, claude_reads_bytes()) leaves Claude-User out of every row,
# and the "owned" attribute then holds every row's owned lines, its own
# included. `obeyed` (bing_yandex_rule_lines(), or NULL) tells where Bingbot
# or AdIdxBot, for a misspelled field name, obeys a `*` rule that a row names
# (wildcard_row_message(); ROBO-tteivedo).
wildcard_inheritance_diagnostics <- function(groups, claude_user = TRUE,
                                             obeyed = NULL) {
  rules <- groups$rules
  # An empty key (a global line, or one led by a byte outside [A-Za-z_-])
  # names no crawler. The AI-training policy token is no crawler either, and
  # `*` never applies to it (ROBO-kzyfejcv): the key is what Google reads, so
  # `__usage_ai-training/1.0` is left out too. So is a line whose value holds
  # a second directive key glued onto the token Google reads
  # (`ExampleBotAllow: /`): its directive_in_value row explains it, and a
  # row here would name a crawler no one meant (ROBO-bkzqgvai). A group of
  # only such lines draws no row. A spaced key (`Foo Disallow: /x`) leaves
  # the token the crawler meant, so that line keeps its row.
  agents <- groups$agents[nzchar(groups$agents$key) &
                            groups$agents$key != ai_training_token &
                            !groups$agents$misnamed, ,
                          drop = FALSE]
  # A `*` Allow matching every path is not compared, and the named side's
  # allow-all test uses the same vector (ROBO-gkuuwbgc). It is tested on the
  # value, not the key: the key drops a trailing `*` run, which would also
  # take `/*$*`, where a `$` before the end is literal. `/$` is not one.
  every_path <- rules$type == "allow" & wildcard_every_path(rules$value)
  global <- rules[!rules$empty & !every_path &
                    rules$group %in% groups$groups$group[groups$groups$global],
                  , drop = FALSE]
  global <- global[!duplicated(global$key), , drop = FALSE]
  no_op <- rules$type == "allow" & rules$empty
  allow_all <- (rules$type == "disallow" & rules$empty) |
    (!rules$empty & every_path)

  # Every value written for a crawler, as written (ROBO-txnzyugl), and the
  # cut lines behind them (ROBO-zqyqbudf). Both are in the order of `keys`,
  # so a crawler reads its own by position.
  keys <- unique(agents$key)
  written <- written_agent_names(agents$key, agents$crawler, agents$cut)
  cut_rows <- written_cut_rows(agents$key, agents$cut)
  # Crawlers that ignore `*` whether or not a group names them
  # (ROBO-fbbmvbob): a named group loosens nothing for them.
  table <- google_crawler_tokens_v1()
  exempt_keys <- ascii_lower(
    table$crawler_token[table$group_selection == "exact_only"]
  )
  # Each crawler's groups and rule rows by integer index, built once
  # (ROBO-hmpzayxr): a crawler reads its own rows, not every rule line.
  # The witness body and `rows` share one order (file order), which
  # wildcard_reopened_disallows() relies on.
  rows_by_group <- split(seq_len(nrow(rules)),
                         factor(rules$group, seq_len(max(c(0L, rules$group,
                                                             agents$group)))))
  groups_by_key <- lapply(split(agents$group, factor(agents$key, keys)),
                          unique)
  disallow <- rules$type == "disallow" & !rules$empty
  allow <- rules$type == "allow" & !rules$empty
  grants <- every_path | (rules$type == "disallow" & rules$empty)
  root_block <- !is.na(rules$key) & rules$key == "disallow /"
  losers <- lapply(seq_along(keys), function(k) {
    key <- keys[[k]]
    agent_groups <- groups_by_key[[k]]
    own <- sort(unlist(rows_by_group[agent_groups], use.names = FALSE))
    judged <- own[!no_op[own]]
    list(
      names = written[[k]],
      crawler = key,
      obeyed = obeyed[[key]],
      cut_names = agents$name[cut_rows[[k]]],
      cut_lines = agents$line[cut_rows[[k]]],
      cut_hidden = agents$hidden[cut_rows[[k]]],
      groups = agent_groups,
      rows = own,
      first_group = min(agent_groups),
      one_group = length(agent_groups) == 1L,
      open = length(judged) > 0L && all(allow_all[judged]),
      allow_only = !any(disallow[own]),
      # An explicit grant: `Allow: /` (any every-path Allow) or an empty
      # `Disallow:`, and no other Disallow (owner decision, 2026-11-18).
      grant = !any(disallow[own]) && any(grants[own]),
      full_block = any(root_block[own]) && !any(allow[own]),
      exempt = key %in% exempt_keys,
      missing = which(!global$key %in% rules$key[own])
    )
  })
  lost <- wildcard_lost_disallows(losers, rules, global, groups)
  reopened <- wildcard_reopened_disallows(losers, lost, rules, global, groups)
  reported <- Map(function(a, b) union(a, b$global), lost, reopened)
  build <- function(k) {
    rows <- c(
      wildcard_disallow_rows(losers[k], lost[k], global, groups),
      wildcard_reopen_rows(losers[k], reopened[k], groups),
      wildcard_inheritance_rows(losers[k], reported[k], global, groups)
    )
    code <- vapply(rows, `[[`, "", "code")
    rows[order(vapply(rows, `[[`, 0L, "line"),
               match(code, c("wildcard_disallows_not_inherited",
                             "allow_reopens_wildcard_disallow",
                             "wildcard_rules_not_inherited")))]
  }
  rows <- build(seq_along(losers))
  if (!claude_user && "claude-user" %in% keys) {
    # Claude-User's rows are left out, and the lines they owned stay owned,
    # so no other check reports them instead.
    owned <- unlist(lapply(rows, `[[`, "owned"))
    rows <- build(which(keys != "claude-user"))
    attr(rows, "owned") <- owned
  }
  rows
}

# The `*` Disallows each crawler of wildcard_inheritance_diagnostics() loses
# (ROBO-pbwijkdq), as a list parallel to `losers` of indices into `global`.
# A missing `*` Disallow is lost when a witness path (wildcard_witness_paths())
# is disallowed under the `*` groups' rules and allowed by the Disallows of
# the crawler's merged groups alone, both read by Google's matcher. A path
# only an Allow of the crawler's reopens is ROBO-cufxicmz's
# (allow_reopens_wildcard_disallow), not this loss. A crawler that ignores
# `*`, or whose groups are a full block, loses none. Crawlers whose groups
# hold the same Disallows share one check.
wildcard_lost_disallows <- function(losers, rules, global, groups) {
  out <- rep(list(integer()), length(losers))
  is_disallow <- global$type == "disallow"
  checked <- which(vapply(losers, function(x) {
    !x$exempt && !x$full_block && any(is_disallow[x$missing])
  }, TRUE))
  if (length(checked) == 0L) {
    return(out)
  }
  need <- sort(unique(unlist(lapply(losers[checked], `[[`, "missing"))))
  need <- need[is_disallow[need]]
  star <- rules$group %in% groups$groups$group[groups$groups$global]
  blocked <- rep(list(character()), nrow(global))
  blocked[need] <- wildcard_star_blocked(global$value[need], rules, star)
  is_rule_disallow <- rules$type == "disallow"
  bodies <- vapply(losers[checked], function(x) {
    wildcard_witness_body(rules, x$rows[is_rule_disallow[x$rows]])
  }, "")
  # One check per distinct body, its crawlers in first-seen order.
  for (at in split(seq_along(checked), factor(bodies, unique(bodies)))) {
    members <- checked[at]
    body <- bodies[[at[[1L]]]]
    miss <- unique(unlist(lapply(losers[members], `[[`, "missing")))
    miss <- miss[lengths(blocked[miss]) > 0L]
    open <- miss[wildcard_named_open(body, blocked[miss])]
    for (m in members) {
      out[[m]] <- losers[[m]]$missing[losers[[m]]$missing %in% open]
    }
  }
  out
}

# For each `*` Disallow value, its witness paths (or the given `paths`, a
# parallel list) that value disallows under the `*` groups: read against
# that Disallow and the `*` Allows that could match the path. Disallowed
# there, the path stays disallowed under every `*` rule, as more Disallows
# only lengthen the longest match; allowed
# there, a `*` Allow beats this Disallow, and a block by another `*`
# Disallow is that rule's, not this one's (review of 2a1a5a4). An Allow
# can match a path only if its pattern up to the first `*` (or `$`) starts
# the path, so only those Allows enter each body: one body per value, as
# small as the Allows that bear on it, decided by Google's matcher.
wildcard_star_blocked <- function(values, rules, star,
                                  paths = lapply(values,
                                                 wildcard_witness_paths)) {
  allows <- which(star & rules$type == "allow" & !rules$empty)
  prefix <- wildcard_allow_prefix(rules$value[allows])
  # An Allow led by `*` may match any path: it enters every body. (Its
  # empty key could not be selected by name from a split list; second
  # review of 205f60d.)
  everywhere <- allows[!nzchar(prefix)]
  by_prefix <- split(allows[nzchar(prefix)], prefix[nzchar(prefix)])
  near <- lapply(paths, function(p) {
    if (length(by_prefix) == 0L) {
      return(everywhere)
    }
    starts <- substring(rep(p, nchar(p, "bytes") + 1L), 1L,
                        unlist(lapply(nchar(p, "bytes"), seq.int, from = 0L)))
    sort(c(everywhere, unlist(by_prefix[intersect(starts, names(by_prefix))],
                              use.names = FALSE)))
  })
  lines <- paste0(ifelse(rules$type == "allow", "Allow: ", "Disallow: "),
                  rules$value, "\n")
  bodies <- paste0("User-agent: witness\n",
                   vapply(near, function(i) paste(lines[i], collapse = ""),
                          ""),
                   "Disallow: ", values, "\n")
  ids <- rep(seq_along(values), lengths(paths))
  flat <- unlist(paths, use.names = FALSE)
  allowed <- wildcard_witness_eval(bodies, ids, flat)
  unname(split(flat[!allowed], factor(ids[!allowed], seq_along(values))))
}

# The part of each Allow pattern a path must start with: up to the first
# `*`, with a final `$` dropped. Google's matcher also lets an Allow whose
# last segment starts with `index.htm` (`/d/index.html`, `/d/index.htmx`)
# match its directory (src/robots.cc), so that segment is dropped first. A
# pattern led by neither `/` nor `*` never matches and gets a key no path
# starts with. Values are canonical (escapes upper-cased, non-ASCII
# escaped), as the witness paths are, so a prefix compares byte for byte.
wildcard_allow_prefix <- function(values) {
  prefix <- sub("/index\\.htm[^/]*$", "/", values)
  prefix <- sub("\\*.*$", "", prefix)
  prefix <- sub("\\$$", "", prefix)
  led <- startsWith(values, "/") | startsWith(values, "*")
  prefix[!led] <- "\n"
  prefix
}

# Whether each element of `paths` (a list of character vectors) holds a path
# Google's matcher allows under `body`: the first path of each is read
# first, the others only for elements not yet shown.
wildcard_named_open <- function(body, paths) {
  open <- logical(length(paths))
  if (length(paths) == 0L) {
    return(open)
  }
  first <- vapply(paths, `[[`, "", 1L)
  open <- wildcard_witness_eval(body, rep(1L, length(first)), first)
  rest <- which(!open & lengths(paths) > 1L)
  if (length(rest) > 0L) {
    more <- lapply(paths[rest], `[`, -1L)
    hit <- wildcard_witness_eval(body, rep(1L, sum(lengths(more))),
                                 unlist(more, use.names = FALSE))
    open[rest] <- vapply(split(hit, rep(seq_along(more), lengths(more))),
                         any, TRUE)
  }
  open
}

# Paths a pattern matches, for a witness (ROBO-pbwijkdq): the pattern with
# each `*` as nothing and as `x`, then, unless it ends in `$`, also with `x`
# and `/x` appended (with `suffixes`), so a `$` or a longer rule in the
# named group that covers the bare path still leaves one it does not.
wildcard_witness_paths <- function(value, suffixes = TRUE) {
  dollar <- endsWith(value, "$")
  if (dollar) {
    value <- substr(value, 1L, nchar(value, "bytes") - 1L)
  }
  bases <- unique(c(gsub("*", "", value, fixed = TRUE),
                    gsub("*", "x", value, fixed = TRUE)))
  led <- startsWith(bases, "/")
  bases[!led] <- paste0("/", bases[!led])
  if (!dollar && suffixes) {
    bases <- c(bases, paste0(bases, "x"), sprintf("%s/x", bases))
  }
  unique(bases)
}

# A robots.txt body of the Allow and Disallow rules in `keep` (a logical
# mask, or row indices in file order), under one group naming the witness
# crawler.
wildcard_witness_body <- function(rules, keep) {
  rows <- if (is.logical(keep)) which(keep) else keep
  paste0("User-agent: witness\n",
         paste0(ifelse(rules$type[rows] == "allow", "Allow: ", "Disallow: "),
                rules$value[rows], "\n", collapse = ""))
}

# Whether Google's matcher allows each path for the witness crawler, path
# `i` read under `bodies[[ids[[i]]]]`; each body is parsed once.
wildcard_witness_eval <- function(bodies, ids, paths) {
  wildcard_witness_decide(bodies, ids, paths)$allowed
}

# wildcard_witness_eval() with the deciding line too: `allowed`, and
# `line`, the body line of the rule that decided (0 when none matched).
# The bodies are marked UTF-8, as decode_matcher_body() marks the file's, so
# cpp11 hands the matcher their bytes: a witness line copies the written
# bytes (slash_written_rules()), and a native string holding a non-ASCII
# byte would otherwise be translated, in a C locale to `<e9>` text.
wildcard_witness_decide <- function(bodies, ids, paths) {
  n <- length(paths)
  if (n == 0L) {
    return(list(allowed = logical(), line = integer()))
  }
  Encoding(bodies) <- "UTF-8"
  found <- robotstxtr_google_eval_batch_(
    bodies = bodies,
    per_row = list(ids = as.integer(ids), agents = rep("witness", n),
                   urls = lapply(paste0("http://example.com", paths),
                                 charToRaw),
                   parents = rep("", n), ignore_global = rep(FALSE, n))
  )
  list(allowed = found$allowed, line = found$matching_line)
}

# The `*` Disallows an Allow of each crawler reopens (ROBO-cufxicmz), as a
# list parallel to `losers` of data frames with one row per `*` Disallow:
# `global` (its index in `global`), `path` (a witness), `star_line` and
# `star_value` (that Disallow) and `allow_line` and `allow_value` (the
# crawler's Allow that allows the path). A witness is a path Google's
# matcher allows under the crawler's merged groups, disallows under those
# groups' Disallows alone (so the Allow causes the opening), and disallows
# under the `*` Disallow and the `*` Allows that could match it
# (wildcard_star_blocked(): then every `*` rule disallows it). Each read is
# the matcher's, so a reported witness is exact; an overlap no candidate
# path (wildcard_reopen_paths()) shows is skipped, never guessed. A `*`
# Disallow the crawler loses (wildcard_lost_disallows()) is that warning's,
# not this one's. Crawlers that ignore `*` reopen nothing. Crawlers whose
# groups hold the same rules share one check, and each cites its own Allow
# line (review of bc71586). A `*`-side read does not depend on the crawler,
# so it is made once per `*` Disallow and path, across checks.
wildcard_reopened_disallows <- function(losers, lost, rules, global, groups) {
  out <- rep(list(wildcard_reopen_none()), length(losers))
  star_disallows <- which(global$type == "disallow")
  allow <- rules$type == "allow" & !rules$empty
  has_allow <- vapply(losers, function(x) {
    !x$exempt && any(allow[x$rows])
  }, TRUE)
  checked <- which(has_allow)
  if (length(checked) == 0L || length(star_disallows) == 0L) {
    return(out)
  }
  # The `*` rules alone: a `*`-side read needs no other rule line.
  star_rules <- rules[rules$group %in%
                        groups$groups$group[groups$groups$global], ,
                      drop = FALSE]
  bodies <- vapply(losers[checked], function(x) {
    wildcard_witness_body(rules, x$rows)
  }, "")
  # One check per distinct body, its crawlers in first-seen order.
  sets <- split(seq_along(checked), factor(bodies, unique(bodies)))
  # Each set's candidate paths, and each path's id in this call's distinct
  # paths, found by one match(): the cache is keyed by Disallow and path
  # id, so no rule value (up to 16,663 bytes) becomes a variable name,
  # which R caps at 10,000 (ROBO-hmpzayxr).
  candidates <- lapply(sets, function(at) {
    own <- losers[[checked[[at[[1L]]]]]]$rows
    wildcard_reopen_paths(rules$value[own][allow[own]],
                          global$value[star_disallows])
  })
  flat <- unlist(candidates, use.names = FALSE)
  flat_id <- match(flat, unique(flat))
  per_set <- rep(seq_along(candidates), vapply(candidates, function(x) {
    sum(lengths(x))
  }, 0L))
  candidate_ids <- Map(function(x, id) {
    unname(split(id, factor(rep(seq_along(x), lengths(x)), seq_along(x))))
  }, candidates, split(flat_id, factor(per_set, seq_along(candidates))))
  cache <- new.env(hash = TRUE, parent = emptyenv())
  for (s in seq_along(sets)) {
    members <- checked[sets[[s]]]
    found <- wildcard_reopen_witnesses(
      rules[losers[[members[[1L]]]]$rows, , drop = FALSE], star_rules,
      global, star_disallows, cache, candidates[[s]], candidate_ids[[s]]
    )
    for (m in members) {
      # The same body lists the same rules in the same order, so the
      # Allow's position among the crawler's own rules gives its line.
      own <- losers[[m]]$rows[found$allow_at]
      out[[m]] <- data.frame(
        found[c("global", "path", "star_line", "star_value")],
        allow_line = rules$line[own], allow_value = rules$value[own]
      )[!found$global %in% lost[[m]], , drop = FALSE]
    }
  }
  out
}

wildcard_reopen_none <- function() {
  data.frame(global = integer(), path = character(), star_line = integer(),
             star_value = character(), allow_at = integer())
}

# Candidate paths for each `*` Disallow in `disallows`, as a list: the
# Disallow's witness paths (wildcard_witness_paths()); the witness paths of
# each Allow that start with the Disallow's literal part (up to its first
# `*`); and, for a Disallow with a `*`, the Disallow read under each Allow's
# literal prefix that starts with that part (`Allow: /creativegroup/` with
# `Disallow: /*_print.html` gives `/creativegroup/*_print.html`).
wildcard_reopen_paths <- function(allows, disallows) {
  prefix <- wildcard_allow_prefix(allows)
  prefix <- unique(prefix[nzchar(prefix) & prefix != "\n"])
  allow_paths <- unique(unlist(lapply(allows, wildcard_witness_paths),
                               use.names = FALSE))
  literal <- sub("\\*.*$", "", disallows)
  lapply(seq_along(disallows), function(i) {
    if (!grepl("^[/*]", disallows[[i]])) {
      return(character())
    }
    stem <- sub("\\$$", "", literal[[i]])
    combos <- character()
    if (grepl("*", disallows[[i]], fixed = TRUE)) {
      under <- prefix[startsWith(prefix, literal[[i]])]
      rest <- substring(disallows[[i]], nchar(literal[[i]], "bytes") + 1L)
      # Base forms only (no `x` or `/x` appended): a third of the paths,
      # which matters with many Allows and `*`-led Disallows.
      combos <- unlist(lapply(paste0(under, rest), wildcard_witness_paths,
                              suffixes = FALSE), use.names = FALSE)
    }
    unique(c(wildcard_witness_paths(disallows[[i]]), combos,
             allow_paths[startsWith(allow_paths, stem)]))
  })
}

# The witnesses for wildcard_reopened_disallows() of the crawler whose rules
# are `rules` (its own rows, in file order), one per `*` Disallow
# (`star_disallows`, indices into `global`): a path without an empty segment
# (`//`) if there is one, then the shortest, then the first in byte order.
# `allow_at` is the deciding Allow's position among the crawler's rules. The
# named reads come first, on each candidate path once; only the paths the
# crawler's Allows reopen reach the `*` side (`star_rules`, the `*` groups'
# rules), read through `cache` (wildcard_reopen_star()). `candidates` are
# wildcard_reopen_paths() of the crawler's Allows, one list item per `*`
# Disallow, and `candidate_ids` their path ids, in the same shape.
wildcard_reopen_witnesses <- function(rules, star_rules, global,
                                      star_disallows, cache, candidates,
                                      candidate_ids) {
  read <- function(rows, at) {
    wildcard_witness_decide(wildcard_witness_body(rules, rows),
                            rep(1L, length(at)), at)
  }
  paths <- unique(unlist(candidates, use.names = FALSE))
  named <- read(seq_len(nrow(rules)), paths)
  # Line 0: no rule matched. Such a path is allowed by the Disallows alone
  # too, so it drops out below; NA keeps the vectors aligned until then.
  at <- named$line[named$allowed]
  allow_at <- ifelse(at > 1L, at - 1L, NA)
  paths <- paths[named$allowed]
  reopened <- !read(which(rules$type == "disallow"), paths)$allowed
  allow_at <- allow_at[reopened]
  paths <- paths[reopened]
  # One membership test over every (Disallow, path) pair, not one per
  # Disallow against every reopened path.
  ids <- rep(seq_along(candidates), lengths(candidates))
  flat <- unlist(candidates, use.names = FALSE)
  flat_id <- unlist(candidate_ids, use.names = FALSE)
  kept <- flat %in% paths
  by <- factor(ids[kept], seq_along(candidates))
  candidates <- unname(split(flat[kept], by))
  candidate_ids <- unname(split(flat_id[kept], by))
  some <- which(lengths(candidates) > 0L)
  if (length(some) == 0L) {
    return(wildcard_reopen_none())
  }
  blocked <- wildcard_reopen_star(star_disallows[some], candidates[some],
                                  candidate_ids[some], star_rules, global,
                                  cache)
  hit <- lengths(blocked) > 0L
  if (!any(hit)) {
    return(wildcard_reopen_none())
  }
  witness <- vapply(blocked[hit], function(p) {
    p[order(grepl("//", p, fixed = TRUE), nchar(p, "bytes"), p,
            method = "radix")][[1L]]
  }, "")
  g <- star_disallows[some][hit]
  found <- data.frame(
    global = g, path = witness, star_line = global$line[g],
    star_value = global$value[g], allow_at = allow_at[match(witness, paths)]
  )
  found[order(found$star_line), , drop = FALSE]
}

# wildcard_star_blocked() for `*` Disallows `g` (indices into `global`) and
# their candidate `paths`, as the blocked paths of each, in `paths` order.
# Only the (Disallow, path) pairs `cache` has not seen are read. `cache` is
# a hashed environment keyed by Disallow and path id (`path_ids`, the
# paths' ids in wildcard_reopened_disallows(); never the path itself, which
# may pass R's 10,000-byte cap on names), holding whether the `*` side
# blocks the path, so a lookup does not grow with the pairs read for other
# crawlers (ROBO-hmpzayxr). `star_rules` are the `*` groups' rules only, so
# a read costs nothing per other rule line.
wildcard_reopen_star <- function(g, paths, path_ids, star_rules, global,
                                 cache) {
  keys <- Map(function(i, id) paste(i, id, sep = "\n"), g, path_ids)
  state <- lapply(keys, function(k) {
    unlist(mget(k, envir = cache, ifnotfound = list(NA)), use.names = FALSE)
  })
  fresh <- Map(function(p, s) unique(p[is.na(s)]), paths, state)
  todo <- which(lengths(fresh) > 0L)
  if (length(todo) > 0L) {
    found <- wildcard_star_blocked(global$value[g[todo]], star_rules,
                                   rep(TRUE, nrow(star_rules)), fresh[todo])
    for (j in seq_along(todo)) {
      i <- todo[[j]]
      blocked <- as.list(fresh[[i]] %in% found[[j]])
      names(blocked) <- paste(g[[i]],
                              path_ids[[i]][match(fresh[[i]], paths[[i]])],
                              sep = "\n")
      list2env(blocked, envir = cache)
      new <- is.na(state[[i]])
      state[[i]][new] <- paths[[i]][new] %in% found[[j]]
    }
  }
  Map(function(p, s) unique(p[s]), paths, state)
}

# One wildcard_disallows_not_inherited row per group and set of lost `*`
# Disallows (ROBO-pbwijkdq), as list(line, code, severity, message). It is a
# warning, or info for an explicit grant (`Allow: /` or an empty
# `Disallow:` and no other Disallow), which is almost always deliberate
# (owner decision, 2026-11-18). These rows never merge across groups.
wildcard_disallow_rows <- function(losers, lost, global, groups) {
  hit <- which(lengths(lost) > 0L)
  signature <- vapply(hit, function(i) {
    paste(losers[[i]]$first_group, losers[[i]]$allow_only, losers[[i]]$grant,
          paste(lost[[i]], collapse = ","))
  }, "")
  lapply(unname(split(hit, factor(signature, unique(signature)))), function(i) {
    members <- losers[i]
    tokens <- ai_training_name(unlist(lapply(members, `[[`, "names"),
                                      use.names = FALSE))
    list(
      line = wildcard_group_line(groups, members[[1L]]$first_group),
      code = "wildcard_disallows_not_inherited",
      severity = if (members[[1L]]$grant) "info" else "warning",
      agents = tokens, missing = global$line[lost[[i[[1L]]]]],
      owned = wildcard_group_line(groups, members[[1L]]$first_group),
      message = wildcard_row_message(wildcard_disallows_message(
        tokens, all(vapply(members, `[[`, TRUE, "one_group")),
        global[lost[[i[[1L]]]], , drop = FALSE], members[[1L]]$allow_only
      ), members, global$line[lost[[i[[1L]]]]])
    )
  })
}

# An Allow or Disallow value that matches every path: `/`, `/*`, `*`, `/*$`,
# `*$` and the like (`/$` is not one). Tested on the value, not the key: the
# key drops a trailing `*` run, which would also take `/*$*`.
wildcard_every_path <- function(values) {
  grepl("^(/\\**|/?\\*+\\$?)$", values)
}

# One allow_reopens_wildcard_disallow row (a warning, or info when only
# every-path Allows reopen) per group and set of
# reopened `*` Disallows (ROBO-cufxicmz), as list(line, code, severity,
# agents, missing, owned, message), anchored on the group's first
# User-agent line. Crawlers stacked on one group share its row when their
# paths, cited lines and group count are the same.
wildcard_reopen_rows <- function(losers, reopened, groups) {
  hit <- which(vapply(reopened, nrow, 0L) > 0L)
  signature <- vapply(hit, function(i) {
    # Crawlers merge only when every cited line and the wording agree
    # (review of bc71586).
    paste(losers[[i]]$first_group, losers[[i]]$one_group,
          paste(reopened[[i]]$global, collapse = ","),
          paste(reopened[[i]]$allow_line, collapse = ","),
          paste(reopened[[i]]$path, collapse = "\n"))
  }, "")
  lapply(unname(split(hit, factor(signature, unique(signature)))), function(i) {
    members <- losers[i]
    tokens <- ai_training_name(unlist(lapply(members, `[[`, "names"),
                                      use.names = FALSE))
    line <- wildcard_group_line(groups, members[[1L]]$first_group)
    found <- reopened[[i[[1L]]]]
    list(
      line = line, code = "allow_reopens_wildcard_disallow",
      # Info when only a blanket Allow (`Allow: /`) reopens the paths: an
      # explicit grant, as for wildcard_disallows_not_inherited (owner
      # decision, 2026-11-18).
      severity = if (all(wildcard_every_path(found$allow_value))) "info" else
        "warning",
      agents = tokens, missing = found$star_line,
      owned = line,
      message = wildcard_row_message(wildcard_reopen_message(
        tokens, all(vapply(members, `[[`, TRUE, "one_group")), found
      ), members, found$star_line)
    )
  })
}

# The wildcard_rules_not_inherited info rows (ROBO-gfjotdrr): each crawler's
# missing `*` rules less those its warning reports, only its lost `*`
# Allows for a full block, and none for an allow-all crawler. Crawlers with
# the same remaining rules share one row, across groups too (ROBO-pbwijkdq),
# anchored on the earliest group's first User-agent line.
wildcard_inheritance_rows <- function(losers, lost, global, groups) {
  remaining <- lapply(seq_along(losers), function(i) {
    x <- losers[[i]]
    if (x$open) {
      return(integer())
    }
    keep <- setdiff(x$missing, lost[[i]])
    if (x$full_block && !x$exempt) {
      keep <- keep[global$type[keep] == "allow"]
    }
    keep
  })
  hit <- which(lengths(remaining) > 0L)
  signature <- vapply(hit, function(i) {
    paste(losers[[i]]$full_block, losers[[i]]$exempt,
          paste(remaining[[i]], collapse = ","))
  }, "")
  lapply(unname(split(hit, factor(signature, unique(signature)))), function(i) {
    members <- losers[i]
    first <- vapply(members, `[[`, 0L, "first_group")
    missing <- global[remaining[[i[[1L]]]], , drop = FALSE]
    tokens <- ai_training_name(unlist(lapply(members, `[[`, "names"),
                                      use.names = FALSE))
    labels <- if (length(unique(first)) > 1L) {
      wildcard_group_labels(members, first, groups)
    }
    list(
      line = wildcard_group_line(groups, min(first)),
      code = "wildcard_rules_not_inherited", severity = "info",
      agents = tokens, missing = missing$line,
      # Every merged group's first line stays this report's (one line, one
      # report), not only the anchor's.
      owned = wildcard_group_line(groups, sort(unique(first))),
      message = wildcard_row_message(wildcard_inheritance_message(
        tokens, all(vapply(members, `[[`, TRUE, "one_group")), missing,
        full_block = members[[1L]]$full_block, exempt = members[[1L]]$exempt,
        labels = labels
      ), members, missing$line)
    )
  })
}

# The first User-agent line of each group number in `group`, by one match()
# over the groups (ROBO-hmpzayxr).
wildcard_group_line <- function(groups, group) {
  groups$groups$first_line[match(group, groups$groups$group)]
}

# The groups of a merged info row, in file order, as "A and B (line 5); and
# C (line 9)", five at most, then "and N more groups": semicolons part the
# groups, since a group's own names are joined with "and". Only the shown
# groups get a label, each read by position, so a row merging many groups
# costs linear time in them (ROBO-hmpzayxr).
wildcard_group_labels <- function(members, first, groups, cap = 5L) {
  group <- sort(unique(first))
  by_group <- unname(split(seq_along(members), factor(first, group)))
  at <- seq_len(min(cap, length(group)))
  line <- wildcard_group_line(groups, group[at])
  shown <- vapply(at, function(j) {
    names <- ai_training_name(unlist(lapply(members[by_group[[j]]], `[[`,
                                            "names"), use.names = FALSE))
    sprintf("%s (line %d)", joined_and(names, 0L), line[[j]])
  }, "")
  more <- length(group) - length(shown)
  if (more > 0L) {
    shown <- c(shown, sprintf("and %d more %s", more,
                              if (more == 1L) "group" else "groups"))
  } else {
    shown[[length(shown)]] <- paste("and", shown[[length(shown)]])
  }
  paste(shown, collapse = "; ")
}

# The distinct values written for each crawler id, as a list named by id:
# messages name an agent as written, not as Google's matcher cuts it, so
# `Peer39_Crawler` and `Peer42` (both read as `Peer`) are named apart
# (ROBO-txnzyugl). A value the token spells whole is the crawler's own name,
# so when an id has one, its cut values (`Googlebot/2.1` beside `googlebot`)
# are left out. Values differing only in ASCII case count once, the first
# written.
written_agent_names <- function(id, name, cut) {
  rows <- split(seq_along(id), factor(id, unique(id)))
  lapply(rows, function(i) {
    if (!all(cut[i])) {
      i <- i[!cut[i]]
    }
    x <- name[i]
    x[!duplicated(ascii_lower(x))]
  })
}

# The cut lines behind the values written_agent_names() names, as a list of
# row indexes in the same order (ROBO-zqyqbudf): every row of an id whose
# values are all cut, and none of an id with an uncut value, which is the
# name shown. A value written on several lines, in any case, keeps each
# line: each has its own user_agent_cut row.
written_cut_rows <- function(id, cut) {
  rows <- split(seq_along(id), factor(id, unique(id)))
  lapply(rows, function(i) if (all(cut[i])) i else integer())
}

# The sentence a row that names agents adds for those whose value Google's
# matcher cuts (ROBO-zqyqbudf): it reads only a product token from the value
# and takes the agent to be that token, which the line's user_agent_cut row
# states. `names` are the values as written and `lines` their lines, NA for
# a value the row names that is not cut; "" when none is. Five values at
# most, in line order, then a count. It speaks of Google's reading only: the
# Bing and Yandex backends evaluate only their own crawlers' tokens.
# `hidden` is TRUE for a line whose value holds a second directive key: its
# directive_in_value row states the cut instead (ROBO-bkzqgvai).
cut_agent_note <- function(names, lines, hidden = logical(length(lines)),
                           cap = 5L) {
  cut <- which(!is.na(lines))
  if (length(cut) == 0L) {
    return("")
  }
  cut <- cut[order(lines[cut])]
  shown <- cut[seq_len(min(cap, length(cut)))]
  several <- length(cut) > 1L
  # The rows of the lines named: a sixth cut line is counted, not named.
  code <- duplicate_rule_cut_pointer(hidden[shown])
  sprintf(
    paste0(" Google's matcher reads only a product token from %s and takes ",
           "%s to be %s; see the %s %s."),
    joined_and(sprintf("`%s` (line %d)", ai_training_name(names[shown]),
                       lines[shown]), length(cut) - length(shown)),
    if (several) "each agent" else "the agent",
    if (several) "its token" else "that token", code,
    if (several) "rows" else "row"
  )
}

# A wildcard row's message: `text`, which says that the `*` rules on the lines
# `missing` do not apply to its `members`, and wildcard_cut_note(). Where
# Bingbot or AdIdxBot obeys some of them on Bing (`obeyed`; ROBO-tteivedo),
# the row says so, and what `text` says is kept to Google, and to Yandex
# unless it gives that crawler one of them too.
wildcard_row_message <- function(text, members, missing) {
  bing <- members[!vapply(members, function(x) is.null(x$obeyed), NA)]
  lines <- lapply(bing, function(x) intersect(missing, x$obeyed$bing))
  bing <- bing[lengths(lines) > 0L]
  lines <- lines[lengths(lines) > 0L]
  if (length(bing) > 0L) {
    on_yandex <- any(vapply(bing, function(x) {
      any(missing %in% x$obeyed$yandex)
    }, NA))
    text <- paste0(
      if (on_yandex) "On Google, " else "On Google and Yandex, ", text,
      paste(sprintf(
        " On Bing, %s does obey %s.",
        bing_crawler_labels[vapply(bing, `[[`, "", "crawler")],
        vapply(lines, function(at) joined_rule_lines(sort(at)), "")
      ), collapse = "")
    )
  }
  paste0(text, wildcard_cut_note(members))
}

# cut_agent_note() for the crawlers of a wildcard row, as
# wildcard_inheritance_diagnostics() gives them: each member's `cut_names`
# and their `cut_lines`, and whether each hides a directive key
# (`cut_hidden`, ROBO-bkzqgvai).
wildcard_cut_note <- function(members) {
  cut_agent_note(
    unlist(lapply(members, `[[`, "cut_names"), use.names = FALSE),
    unlist(lapply(members, `[[`, "cut_lines"), use.names = FALSE),
    unlist(lapply(members, `[[`, "cut_hidden"), use.names = FALSE)
  )
}

# Allow wins a tie in priority (src/robots.cc, RobotsMatcher::disallow() uses
# a strict `>`), so a Disallow whose canonical value an Allow repeats, in the
# rules a crawler obeys, never decides a URL (ROBO-fdhmlvwm). A crawler token
# is `*` for a global User-agent line and the merge key otherwise; groups
# naming the same token merge, and a `*` Allow never reaches a named token.
# A Disallow is reported only when, for every token its group names, a group
# naming that token holds an Allow with the byte-identical value (no `*` or
# `$` stripping: `rules$key` is not used). Empty values, patterns not led by
# `/` or `*` (they never match) and groups naming no token are skipped.
# Returns a list of list(line, allow_line, message) in Disallow line order;
# `allow_line` is the smallest line among each token's first identical Allow.
# With `readings` (rule_readings()), an Allow ties a Disallow only where every
# reader that applies the Disallow applies the same Allow (same_rule_match()).
# The work is vectorized: files of hundreds of groups and rules are in scope.
tied_disallow_diagnostics <- function(groups,
                                      readings = no_readings(groups)) {
  expand <- validation_token_expander(groups)
  rules <- groups$rules
  rules$readings <- readings
  rules <- rules[substr(rules$value, 1L, 1L) %in% c("/", "*"), , drop = FALSE]
  disallows <- rules[rules$type == "disallow", , drop = FALSE]
  allows <- rules[rules$type == "allow" & rules$value %in% disallows$value, ,
                  drop = FALSE]
  # Rules are in file order, so the first of each key has the smallest line.
  allows <- allows[!duplicated(reading_key(
    paste(allows$group, allows$value, sep = "\n"), allows$readings
  )), , drop = FALSE]
  by_allow <- expand(allows$group)
  allow_line <- allows$line[by_allow$owner]

  by_disallow <- expand(disallows$group)
  hit <- allow_line[same_rule_match(
    paste(by_disallow$class, disallows$value[by_disallow$owner], sep = "\n"),
    disallows$readings[by_disallow$owner, , drop = FALSE],
    paste(by_allow$class, allows$value[by_allow$owner], sep = "\n"),
    allows$readings[by_allow$owner, , drop = FALSE]
  )]
  untied <- unique(by_disallow$owner[is.na(hit)])
  tied <- !by_disallow$owner %in% untied
  owner <- by_disallow$owner[tied]
  hit <- hit[tied]
  order_by <- order(owner, hit)
  owner <- owner[order_by]
  hit <- hit[order_by]
  first <- !duplicated(owner)
  owner <- owner[first]
  hit <- hit[first]

  value <- disallows$value[owner]
  message <- sprintf(
    paste0(
      "Disallow never takes effect: the Allow on line %d has the ",
      "identical pattern, and Allow wins ties (RFC 9309 section 2.2.2)."
    ),
    hit
  )
  root <- value == "/"
  message[root] <- paste(
    message[root], "With Allow: / this Disallow: / blocks nothing."
  )
  Map(function(line, allow_line, message) {
    list(line = line, allow_line = allow_line, message = message)
  }, disallows$line[owner], hit, message, USE.NAMES = FALSE)
}

# How each reader of any crawler takes each rule of `groups` (Google's
# reading): an integer matrix, one row per rule and one column per reader, NA
# where the reader does not apply the line, by its own parse
# (html_active_lines() uses the same views). Two rules with one canonical
# value are one rule for a reader where its numbers agree
# (rule_spelling_numbers()). They can differ for every reader but Google,
# whose own value is the canonical one: only Google cuts a long line and trims
# a vertical tab or form feed, and Bing compares a raw non-ASCII byte as
# written, not as its escape. Bing and Yandex read on past a NUL, where Google
# ends the value, and no URL holds one, so they apply no such rule. `bing` is
# Bing's reading of any token but its crawlers'. Where the file holds a
# misspelled field name they obey (bing_crawler_inventories()), `bingbot` and
# `adidxbot` are columns of their own, each with the rules of the groups that
# crawler selects, so a rule one of them applies repeats only one it applies
# too (ROBO-tteivedo). A group
# whose value only Google reads a token from (`Foo web`) counts here: the
# row's own message says what that cut does (duplicate_rule_cut_only()).
rule_readings <- function(bytes, parsed, groups, views) {
  lines <- groups$rules$line
  bing <- views("bing")$native
  crawlers <- bing_crawler_readings(groups,
                                    bing_crawler_inventories(bytes, bing))
  yandex <- views("yandex")$native
  rfc9309 <- views("rfc9309")$native$rules
  google <- html_google_view(bytes, parsed, groups)$rules$line
  cbind(
    google = ifelse(lines %in% google, 1L, NA_integer_),
    bing = native_rule_numbers(
      groups, html_bing_canonical_lines(bing, any_group = TRUE), bing$rules,
      bing_rule_spellings
    ),
    bingbot = crawlers$bingbot,
    adidxbot = crawlers$adidxbot,
    # Yandex's compares a rule as written.
    yandex = native_rule_numbers(
      groups, html_yandex_lines(bytes, yandex, any_group = TRUE),
      yandex$rules, function(held) vapply(held, rawToChar, "")
    ),
    rfc9309 = rule_line_numbers(
      groups, vapply(rfc9309, `[[`, integer(1L), "line"),
      lapply(rfc9309, `[[`, "pattern"), rfc9309_spellings
    )
  )
}

# The groups of the file as the other readers form them, each from its own
# parse (ROBO-krwiccrm): a function of the reader, "bing" (any token but
# Bing's crawlers'), "bingbot", "adidxbot", "yandex" or "rfc9309", that parses
# the body once per reader and only when asked. See engine_view().
engine_views <- function(bytes, groups) {
  seen <- new.env(parent = emptyenv())
  function(reader) {
    if (is.null(seen[[reader]])) {
      assign(reader, engine_view(bytes, groups, reader), envir = seen)
    }
    seen[[reader]]
  }
}

# One reader's groups, as a list:
# - `native`: its parse.
# - `agent_line`, `agent_group`: the lines it reads as User-agent and the
#   group it puts each in.
# - `rule_group`: for each rule of `groups` (Google's), the group it puts the
#   line in; NA where it reads no rule there.
# - `ends`: by line, whether a line ends a run of User-agent lines there.
# - `crawlers`: a data frame of `key`, a crawler's name in ASCII lower case
#   or `*` for one no group names, and `group`, a group its rules come from,
#   in group order, as validation_token_expander() needs.
#   Bing's and Yandex's own crawlers are selected by their matcher. A value no
#   crawler has as its name (`Foo web`) is left out.
# - `known`: the names that never fall back to `*`.
engine_view <- function(bytes, groups, reader) {
  if (identical(reader, "rfc9309")) {
    native <- html_rfc9309_used(bytes)
    names <- lapply(native$groups, `[[`, "agents")
    agent_line <- native$agents
    agent_group <- rep(seq_along(names), lengths(names))
    key <- ascii_lower(as.character(unlist(names)))
    crawlers <- data.frame(key = key, group = agent_group)
    held <- lapply(native$groups, function(group) {
      vapply(group$rules, `[[`, 0L, "line")
    })
    rule_line <- as.integer(unlist(held))
    rule_group <- rep(seq_along(held), lengths(held))
    ends <- seq_along(groups$bing) %in% rule_line
  } else {
    own <- if (reader == "yandex") {
      yandex_supported_profiles_v1()$accepted_token
    } else {
      names(bing_crawler_labels)
    }
    # A name no file holds selects what every unnamed crawler follows.
    tokens <- if (reader == "yandex") c(own, engine_no_crawler) else
      if (reader == "bing") engine_no_crawler else reader
    native <- if (reader == "yandex") {
      yandex_parse_inventory(list(bytes), tokens)[[1L]]
    } else {
      bing_parse_inventory(list(bytes), tokens)[[1L]]
    }
    agent_line <- as.integer(unlist(native$groups$agent_lines))
    agent_group <- rep(as.integer(native$groups$group_id),
                       lengths(native$groups$agent_lines))
    rule_line <- native$rules$line
    rule_group <- native$rules$group_id
    # A body its parser refuses holds no group.
    selected <- native$selected
    tokens <- tokens[seq_along(selected)]
    crawlers <- data.frame(
      key = rep(ifelse(tokens == engine_no_crawler, "*", ascii_lower(tokens)),
                lengths(selected)),
      group = as.integer(native$groups$group_id[
        match(unlist(selected), native$groups$line)
      ])
    )
    if (reader %in% c("bing", "yandex")) {
      key <- engine_names(unlist(native$groups$group_agents,
                                 recursive = FALSE))
      named <- !is.na(key) & !key %in% ascii_lower(own)
      crawlers <- rbind(crawlers, data.frame(key = key[named],
                                             group = agent_group[named]))
    }
    if (reader == "yandex") {
      # A User-agent line with no name that joins no run takes the rules after
      # it from every group: a run of its own, group 0.
      empty <- native$diagnostics$line[native$diagnostics$code ==
                                         "empty_user_agent"]
      empty <- setdiff(empty, agent_line)
      by_line <- order(c(agent_line, empty))
      agent_group <- c(agent_group, integer(length(empty)))[by_line]
      agent_line <- c(agent_line, empty)[by_line]
      # Every other line ends a run, a blank one among them.
      ends <- !seq_along(groups$bing) %in% agent_line
    } else {
      kinds <- groups$bing_crawlers[[reader]]
      ends <- (if (is.null(kinds)) groups$bing else kinds) %in%
        c("rule", "end")
    }
  }
  list(
    native = native, agent_line = agent_line, agent_group = agent_group,
    rule_group = rule_group[match(groups$rules$line, rule_line)], ends = ends,
    crawlers = unique(crawlers[order(crawlers$group), , drop = FALSE]),
    known = unique(c(crawlers$key[crawlers$key != "*"],
                     if (reader != "rfc9309") ascii_lower(own)))
  )
}

engine_no_crawler <- "robotstxtr-no-such-crawler"

# Each raw User-agent value as a crawler's name in ASCII lower case; NA for one
# that is none (`*`, `Foo web`, `bingbot/2.0`).
engine_names <- function(values) {
  out <- rep(NA_character_, length(values))
  text <- !vapply(values, function(x) any(x == as.raw(0L)), NA)
  out[text] <- vapply(values[text], rawToChar, "")
  out[!grepl("^[A-Za-z_-]+$", out, perl = TRUE, useBytes = TRUE)] <- NA
  ascii_lower(out)
}

# The readers whose groups a claim about every reader is checked against.
engine_readers <- function(groups) {
  c("bing", names(groups$bing_crawlers), "yandex", "rfc9309")
}

# The messages of the rule_without_user_agent rows (ROBO-zrgjedli), as a
# function of the Allow or Disallow on `line`, the first and last empty
# User-agent line right before it (`run`, since the last rule or shared name),
# those to delete (the first four in `cut`, `count` of them up to
# line `last`) and that group's first line (`start`). `empty` holds every
# line Google reads as an empty User-agent line.
# Google keeps the group open until a User-agent follows a rule. The other
# readers may differ. Each reader's outcome for the line is read from its
# own parse (`views`, engine_views()), once per document and only for a rule
# after an empty User-agent line:
# - "unread": its parser refuses the body;
# - "skip": it reads no rule on the line;
# - "add N" or "own N": it puts the rule in the group whose first User-agent
#   line is N, "own" where N is a line of `cut`;
# - "drop N": in no group, but in one when every line of `empty` holds a
#   value (orphan_filled_bytes()), so that the empty line is why: N is the
#   first line of the run it then reads as a User-agent line;
# - "none": in no group for another reason.
# Google drops the rule too where it ends past Google's 512,000 bytes.
# Bingbot and AdIdxBot are named apart from Bing's other crawlers only where
# their outcomes differ. Where no reader applies the rule, the message is the
# plain one. A message names at most four of the lines since the group above.
orphan_rule_messages <- function(bytes, groups, views, empty) {
  plain <- "Allow or Disallow appears before a non-empty User-agent group."
  seen <- new.env(parent = emptyenv())
  flags <- function(lines) {
    flag <- logical(max(c(0L, lines)))
    flag[lines] <- TRUE
    flag
  }
  # Per reader: its group for each rule and each group's first User-agent
  # line.
  readings <- function() {
    if (is.null(seen$readers)) {
      readers <- engine_readers(groups)
      seen$readers <- stats::setNames(lapply(readers, function(reader) {
        view <- views(reader)
        list(rule_group = view$rule_group,
             named = flags(view$agent_line[view$agent_group > 0L]),
             start = vapply(split(view$agent_line, view$agent_group), min,
                            0L))
      }), readers)
      lines <- groups$rules$line
      seen$at <- integer(max(c(0L, lines)))
      seen$at[lines] <- seq_along(lines)
      seen$google_reads <- validation_line_last_byte(bytes, lines) <= 512000L
      seen$is_empty <- flags(empty)
      seen$is_rule <- list()
      seen$filled <- list()
    }
    seen
  }
  # Whether a reader reads a rule on each line, where a row needs it.
  is_rule <- function(reader) {
    if (is.null(seen$is_rule[[reader]])) {
      seen$is_rule[[reader]] <- flags(orphan_rule_lines(bytes, views(reader),
                                                        reader))
    }
    seen$is_rule[[reader]]
  }
  # A reader's group for each rule and its User-agent lines, with a value on
  # every line of `empty`: parsed once per reader, where a row needs it.
  filled <- function(reader) {
    if (is.null(seen$filled[[reader]])) {
      if (is.null(seen$filled_views)) {
        seen$filled_views <- engine_views(orphan_filled_bytes(bytes, empty),
                                          groups)
      }
      view <- seen$filled_views(reader)
      first <- as.integer(view$agent_line)[
        match(view$rule_group, view$agent_group)
      ]
      # Index the next eligible empty line once, even when every rule
      # after a long run needs the same fallback lookup.
      n <- length(seen$is_empty)
      eligible <- rep.int(n + 1L, n)
      lines <- intersect(empty, view$agent_line)
      eligible[lines] <- lines
      seen$filled[[reader]] <- list(first = first,
                                    next_empty = rev(cummin(rev(eligible))))
    }
    seen$filled[[reader]]
  }
  outcome <- function(reader, at, line, run, cut) {
    reading <- seen$readers[[reader]]
    if (length(reading$rule_group) == 0L) {
      return("unread")
    }
    group <- reading$rule_group[[at]]
    if (!is.na(group)) {
      first <- reading$start[[as.character(group)]]
      own <- first >= cut[[1L]] && isTRUE(seen$is_empty[first])
      return(paste(if (own) "own" else "add", first))
    }
    if (!isTRUE(is_rule(reader)[line])) {
      return("skip")
    }
    view <- filled(reader)
    # One run for Google can span several stacks for Yandex. Name the
    # stack that actually takes this rule when the empty lines are filled.
    first <- view$first[at]
    if (!is.na(first)) {
      if (first >= run[[1L]] && first <= run[[2L]] &&
          isTRUE(seen$is_empty[first])) {
        return(paste("drop", first))
      }
      agent <- view$next_empty[[run[[1L]]]]
      if (agent <= run[[2L]]) {
        return(paste("drop", agent))
      }
    }
    "none"
  }
  label <- c(bing = "Bing", bingbot = "Bing", adidxbot = "Bing",
             yandex = "Yandex", rfc9309 = "RFC 9309")
  crawler <- c(bingbot = "Bingbot", adidxbot = "AdIdxBot")
  # The empty User-agent lines to delete: up to four by number, more as
  # three and a count and range of the rest.
  deletable <- function(cut, count, last) {
    if (count <= 4L) {
      return(joined_rule_lines(cut, cap = 4L))
    }
    paste("lines", joined_and(c(cut[1:3], sprintf(
      "%d other empty User-agent lines between line %d and line %d",
      count - 3L, cut[[4L]], last
    )), 0L))
  }
  function(line, run, cut, count, last, start, open) {
    if (length(run) == 0L) {
      return(plain)
    }
    known <- readings()
    at <- known$at[[line]]
    readers <- names(known$readers)
    side <- vapply(readers, outcome, "", at, line, run, cut)
    google <- known$google_reads[[at]]
    if (google) {
      placement <- if (open) paste("add", start) else paste("drop", run[[1L]])
      side <- c(google = placement, side)
      readers <- names(side)
    }
    applied <- grepl("^(add|own) ", side)
    # A skipped rule or an unread file alone is no orphan.
    orphan <- startsWith(side, "drop ") | side == "none"
    if (open && (!any(applied) || !any(orphan))) {
      return(NULL)
    }
    if (!any(applied)) {
      return(plain)
    }
    crawlers <- intersect(names(crawler), readers)
    apart <- crawlers[side[crawlers] != side[["bing"]]]
    readers <- setdiff(readers, setdiff(crawlers, apart))
    # The names of `who`, to be joined, and whether they are more than one
    # matcher: one name for all where no crawler of Bing's is named apart,
    # else one per matcher, Bing's crawlers that share an outcome together.
    named <- function(who) {
      if ("google" %in% who) {
        if (length(who) == 1L) {
          return(list(text = "Google", many = FALSE))
        }
        return(list(text = c("Google", named(setdiff(who, "google"))$text),
                    many = TRUE))
      }
      if (length(apart) == 0L) {
        return(list(text = paste0("the package's ", joined_and(label[who], 0L),
                                  " matcher", if (length(who) > 1L) "s"),
                    many = length(who) > 1L))
      }
      suffix <- character(length(who))
      suffix[who == "bing"] <- paste(" for crawlers other than",
                                     joined_and(crawler[apart], 0L))
      alone <- who %in% apart
      if (any(alone)) {
        suffix[alone] <- paste(" for", joined_and(crawler[who[alone]], 0L))
      }
      text <- unique(paste0("the package's ", label[who], " matcher", suffix))
      list(text = text, many = length(text) > 1L)
    }
    # One sentence for the readers of `kind`, its verb agreeing with them.
    says <- function(kind, one, many) {
      who <- readers[side[readers] == kind]
      if (length(who) == 0L) {
        return(NULL)
      }
      name <- named(who)
      text <- sprintf(if (name$many) many else one,
                      joined_and(name$text, 0L))
      paste0(" ", sub("^the", "The", text))
    }
    number <- function(kind) as.integer(sub("^[a-z]+ ", "", kind))
    # The readers that drop the rule for an empty User-agent line, by line.
    dropped <- unique(number(side[startsWith(side, "drop ")]))
    drops <- vapply(sort(dropped), function(first) {
      who <- readers[side[readers] == paste("drop", first)]
      sprintf(paste(" For %s, this rule after the empty User-agent on",
                    "line %d is in no group, so no crawler follows it."),
              joined_and(named(who)$text, 0L), first)
    }, "")
    held <- unique(side[applied])
    held <- held[order(number(held))]
    sentences <- vapply(held, function(kind) {
      first <- number(kind)
      if (startsWith(kind, "add")) {
        return(says(kind,
                    sprintf("%%s adds this rule to the group of line %d.",
                            first),
                    sprintf("%%s add this rule to the group of line %d.",
                            first)))
      }
      says(kind,
           sprintf(paste("%%s reads line %d as a User-agent line with a",
                         "value and adds this rule to its group."), first),
           sprintf(paste("%%s read line %d as a User-agent line with a",
                         "value and add this rule to its group."), first))
    }, "")
    # When Google kept the group, deleting empty lines can only restore
    # it for a reader that recognized its opening declaration.
    can_restore <- !open || all(vapply(names(side)[orphan], function(reader) {
      isTRUE(known$readers[[reader]]$named[start])
    }, logical(1L)))
    message <- paste0(
      paste(drops, collapse = ""),
      if (!google) {
        paste(" Google does not read this rule: its line ends past the",
              "first 512,000 bytes.")
      },
      says("none", "For %s, this rule is in no group.",
           "For %s, this rule is in no group."),
      says("skip", "%s does not read this line as a rule.",
           "%s do not read this line as a rule."),
      paste(sentences, collapse = ""),
      says("unread", "%s does not read this file.",
           "%s do not read this file."),
      if (!open || length(dropped)) {
        paste0(
          paste(" Name a crawler on",
                joined_rule_lines(if (open) sort(dropped) else run[[1L]])),
          if (can_restore && !is.na(start) && cut[[1L]] > start &&
              any(startsWith(side, "add"))) {
            sprintf(paste(", or delete %s if the rule belongs to the group",
                          "Google starts at line %d"),
                    deletable(cut, count, last), start)
          },
          "."
        )
      }
    )
    substring(message, 2L)
  }
}

# The lines `reader` reads a rule on, from its `view` (engine_view()). Bing's
# parse holds every rule, Yandex's those in a group, its access rules in none
# drawing `orphan_directive` (ConsumeAccessRule() in the vendored
# parser_ir.cc). The RFC 9309 matcher's holds only the rules in its groups:
# those before any group are read from its group stage.
orphan_rule_lines <- function(bytes, view, reader) {
  if (identical(reader, "yandex")) {
    found <- view$native$diagnostics
    return(c(view$native$rules$line,
             found$line[found$code == "orphan_directive"]))
  }
  if (!identical(reader, "rfc9309")) {
    return(view$native$rules$line)
  }
  p <- rfc9309_reading_p_v1()
  stage <- rfc9309_stage_lines_v1(rfc9309_window_v1(bytes), p)
  stage <- rfc9309_stage_groups_v1(stage$lines, stage$malformed, p)
  rules <- c(unlist(lapply(stage$groups, `[[`, "rules"), recursive = FALSE),
             stage$outside)
  vapply(rules, `[[`, 0L, "line")
}

# `bytes` with a value on each of `lines` (ascending, split as
# split_validation_lines() splits them): a name written right after the
# line's first colon, or at its end where it has none.
orphan_filled_bytes <- function(bytes, lines) {
  n <- length(bytes)
  lf <- bytes == as.raw(0x0a)
  cr <- bytes == as.raw(0x0d)
  ending <- which(cr | (lf & !c(FALSE, cr[-n])))
  starts <- c(1L, ending + 1L + (cr[ending] & c(lf[-1L], FALSE)[ending]))
  last <- validation_line_last_byte(bytes, lines)
  name <- charToRaw(paste0(" ", engine_no_crawler))
  pieces <- vector("list", 2L * length(lines) + 1L)
  from <- 1L
  for (k in seq_along(lines)) {
    first <- starts[[lines[[k]]]]
    colon <- match(as.raw(0x3a), validation_raw_slice(bytes, first, last[[k]]))
    at <- if (is.na(colon)) last[[k]] else first + colon - 1L
    pieces[[2L * k - 1L]] <- validation_raw_slice(bytes, from, at)
    pieces[[2L * k]] <- name
    from <- at + 1L
  }
  pieces[[length(pieces)]] <- validation_raw_slice(bytes, from, n)
  unlist(pieces)
}

# For each rule `at` (rows of `groups$rules`) and each reader (columns),
# whether every crawler that follows the line there also follows the same rule
# from another: an earlier line or, for `tie`, an Allow. NA where no crawler
# follows the line. `readings` is rule_readings(); lines in `skip` are no
# other line.
rule_held_elsewhere <- function(groups, views, readings, at, skip = integer(),
                                tie = FALSE) {
  rules <- groups$rules
  agents <- groups$agents
  like <- rules$value %in% rules$value[at] & !rules$line %in% skip
  read <- function(number, rule_group, crawlers) {
    use <- which(like & !is.na(number) & !is.na(rule_group))
    expand <- validation_token_expander(list(agents = data.frame(
      crawlers, global = logical(nrow(crawlers))
    )))
    by <- expand(rule_group[use])
    owner <- use[by$owner]
    key <- paste(by$class, number[owner], rules$value[owner], sep = "\n")
    held <- if (tie) {
      key %in% key[rules$type[owner] == "allow"]
    } else {
      duplicated(paste(rules$type[owner], key, sep = "\n"))
    }
    out <- rep(NA, nrow(rules))
    out[owner] <- TRUE
    out[owner[!held]] <- FALSE
    out[at]
  }
  key <- ifelse(agents$global, "*", agents$key)
  google <- data.frame(key = key, group = agents$group)[nzchar(key), ]
  own <- lapply(c("bing", "bingbot", "adidxbot", "yandex", "rfc9309"),
                function(reader) {
    view <- views(reader)
    number <- if (reader %in% colnames(readings)) reader else "bing"
    read(readings[, number], view$rule_group, view$crawlers)
  })
  do.call(cbind, c(list(read(readings[, "google"], rules$group, google)), own))
}

# Whether deleting each line `at` would join two groups for a reader other
# than Google: the line is the only one that ends the run of User-agent lines
# before it there. With `kept`, whether an empty `Allow:` in its place would
# part a group there, where the line ends none.
engine_joins <- function(groups, views, at, kept = FALSE) {
  joins <- logical(length(at))
  for (reader in engine_readers(groups)) {
    view <- views(reader)
    before <- findInterval(at, view$agent_line)
    i <- which((kept | view$ends[at]) & before > 0L &
                 before < length(view$agent_line))
    a <- before[i]
    same <- view$agent_group[a] == view$agent_group[a + 1L]
    count <- cumsum(view$ends)
    joins[i] <- joins[i] | if (kept) same else {
      !same &
        count[view$agent_line[a + 1L]] - count[view$agent_line[a]] == 1L
    }
  }
  joins
}

# Whether every reader has, around each line `at`, the same two User-agent
# lines as Google, in two groups.
engine_parts_alike <- function(groups, views, at) {
  around <- function(line, group) {
    i <- findInterval(at, line) + 1L
    paste(c(NA, line)[i], c(line, NA)[i], c(NA, group)[i] != c(group, NA)[i])
  }
  google <- around(groups$agents$line, groups$agents$group)
  alike <- vapply(engine_readers(groups), function(reader) {
    view <- views(reader)
    around(view$agent_line, view$agent_group) == google
  }, logical(length(at)))
  rowSums(!matrix(alike, nrow = length(at))) == 0L
}

# Which of Google's groups a User-agent line follows elsewhere: for each row
# of `groups$agents`, whether the crawler it names for Google follows, there,
# the rules of that group a reader reads ("all", "some", "none"; NA where it
# reads none), as a list: `bing`, `bingbot` (the same, but for a `*` line
# what Bingbot follows where no line names it) and `yandex`; and `bing_reads`
# and `yandex_reads`, whether they read the line as User-agent. A value no
# crawler has as its name (`Foo web`) goes by the group of its own lines.
engine_reach <- function(groups, views) {
  agents <- groups$agents
  key <- ifelse(agents$global, "*", agents$key)
  reach <- function(reader, at, named = key[at]) {
    view <- views(reader)
    # A refused Bing parse has no rule_group vector, even when Google
    # has rules. Keep NULL in the view for callers distinguishing refusal.
    if (is.null(view$rule_group)) {
      return(data.frame(rules = rep(NA_character_, length(at)),
                        reads = logical(length(at))))
    }
    followed <- engine_followed(groups, view, named)
    pairs <- unique(data.frame(google = groups$rules$group,
                               own = view$rule_group))
    pairs <- pairs[!is.na(pairs$own), , drop = FALSE]
    by_group <- split(pairs$own, factor(pairs$google,
                                        seq_len(max(agents$group))))
    held <- by_group[agents$group[at]]
    owner <- rep(seq_along(at), lengths(held))
    hit <- paste(followed$of[owner], unlist(held)) %in%
      paste(followed$key, followed$group)
    hits <- tabulate(owner[hit], length(at))
    out <- rep("some", length(at))
    out[hits == lengths(held)] <- "all"
    out[hits == 0L] <- "none"
    out[lengths(held) == 0L] <- NA
    data.frame(rules = out, reads = agents$line[at] %in% view$agent_line)
  }
  every <- seq_along(key)
  reader <- ifelse(key %in% names(bing_crawler_labels), key, "bing")
  bing <- data.frame(rules = rep(NA_character_, length(key)),
                     reads = logical(length(key)))
  for (r in unique(reader)) {
    bing[reader == r, ] <- reach(r, every[reader == r])
  }
  bingbot <- bing
  if (any(agents$global) && !is.null(groups$bing_crawlers) &&
        bing_star_is_bingbot(agents, groups$bing_crawlers)) {
    bingbot[agents$global, ] <- reach("bingbot", every[agents$global],
                                      rep("bingbot", sum(agents$global)))
  }
  yandex <- reach("yandex", every)
  list(bing = bing$rules, bingbot = bingbot$rules, yandex = yandex$rules,
       bing_reads = bing$reads & bingbot$reads, yandex_reads = yandex$reads)
}

# The groups of `view` (engine_view()) that each crawler Google reads as `keys`
# follows there: `of`, the name each key goes by, and the pairs `key`, `group`
# of those names.
engine_followed <- function(groups, view, keys) {
  agents <- groups$agents
  cut <- agents[!agents$global & !agents$key %in% view$known, , drop = FALSE]
  group <- view$agent_group[match(cut$line, view$agent_line)]
  named <- data.frame(key = cut$key, group = group)[!is.na(group), ]
  pairs <- rbind(view$crawlers, named)
  of <- ifelse(keys %in% c(view$known, named$key), keys, "*")
  pairs <- unique(pairs[pairs$key %in% of, , drop = FALSE])
  list(of = of, key = pairs$key, group = pairs$group)
}

# The end of a row whose advice would hold for some readers only, where their
# groups differ from Google's (ROBO-krwiccrm).
engine_groups_note <- paste(
  "Not every crawler groups the lines of this file as Google does, so check",
  "what each does before you change this line."
)

# rule_spelling_numbers() of each rule of `groups` that a reader holds, by its
# `line`, as the bytes `held`; NA for a rule it does not hold. `spell` turns
# the values a reader holds into text that is equal where the reader treats
# two of them as one.
rule_line_numbers <- function(groups, line, held, spell) {
  at <- match(groups$rules$line, line)
  out <- rep(NA_integer_, length(at))
  on <- which(!is.na(at))
  out[on] <- rule_spelling_numbers(groups$rules$value[on], held[at[on]], spell)
  out
}

# The same for the `rules` of a vendored core's inventory that `view` (named
# line kinds, html_line_kinds()) uses.
native_rule_numbers <- function(groups, view, rules, spell) {
  applied <- names(view)[view %in% c("allow", "disallow")]
  used <- rules$line %in% as.integer(applied) &
    !vapply(rules$value_raw, function(x) any(x == as.raw(0x00)), NA)
  rule_line_numbers(groups, rules$line[used], rules$value_raw[used], spell)
}

# Bing's matcher upper-cases a rule's escapes and changes nothing else.
bing_rule_spellings <- function(held) {
  gsub("(%[0-9A-Fa-f]{2})", "\\U\\1", vapply(held, rawToChar, ""),
       perl = TRUE, useBytes = TRUE)
}

# The `bingbot` and `adidxbot` columns of rule_readings() as a list, from
# bing_crawler_inventories(); an empty list for NULL.
bing_crawler_readings <- function(groups, crawlers) {
  lapply(crawlers, function(own) {
    native_rule_numbers(groups, html_bing_crawler_lines(own), own$rules,
                        bing_rule_spellings)
  })
}

# The RFC 9309 matcher's canonical spelling (rfc9309_pattern_keys_v1()) of
# each pattern in `held`. It spells each octet or escape by itself, so a
# pattern is spelled in pieces that start at a `%` or a non-ASCII byte, and
# each distinct piece once: a long pattern as a whole takes seconds.
rfc9309_spellings <- function(held) {
  pieces <- lapply(held, function(pattern) {
    start <- pattern == as.raw(0x25) | pattern >= as.raw(0x80)
    text <- vapply(split(pattern, cumsum(start)), rawToChar, "")
    Encoding(text) <- "bytes"
    text
  })
  known <- unique(unlist(pieces))
  spelled <- vapply(known, function(text) {
    tokens <- rfc9309_rule_tokens_v1(charToRaw(text), rfc9309_reading_p_v1())
    rfc9309_pattern_keys_v1(tokens, FALSE)$identical
  }, "")
  vapply(pieces, function(text) {
    paste(spelled[match(text, known)], collapse = "")
  }, "")
}

# A number for each rule of canonical value `value` that a reader holds as the
# bytes `held`: 1 for the first spelling of its value, another number for each
# other one. `spell` runs only on the values held in more than one way.
rule_spelling_numbers <- function(value, held, spell) {
  number <- function(text) {
    # Compared as bytes: a value need not be valid text.
    Encoding(text) <- "bytes"
    id <- match(text, text)
    ifelse(id == id[match(value, value)], 1L, id + 1L)
  }
  text <- vapply(held, rawToChar, "")
  out <- number(text)
  several <- value %in% value[out != 1L]
  if (any(several)) {
    text[several] <- spell(held[several])
    out <- number(text)
  }
  out
}

# rule_readings() of no reader: rules are compared by canonical value alone.
no_readings <- function(groups) {
  matrix(NA_integer_, nrow(groups$rules), 0L)
}

# `key` with the numbers of each reader in `readings` added.
reading_key <- function(key, readings) {
  do.call(paste, c(list(key), lapply(seq_len(ncol(readings)), function(k) {
    readings[, k]
  }), sep = "\n"))
}

# match(key, table), except that a rule finds only one that every reader
# applying it applies too, as the same rule (`readings`, `table_readings`:
# the rows of rule_readings()). `/%c3%a9` and `/%C3%A9` share a canonical
# value, but Yandex applies only the second, so the second never finds the
# first. A rule no reader applies finds any.
same_rule_match <- function(key, readings, table = key,
                            table_readings = readings) {
  applies <- !is.na(readings)
  who <- drop(applies %*% 2^seq_len(ncol(applies)))
  out <- rep(NA_integer_, length(key))
  for (set in unique(who)) {
    i <- which(who == set)
    by <- applies[i[[1L]], ]
    out[i] <- match(reading_key(key[i], readings[i, by, drop = FALSE]),
                    reading_key(table, table_readings[, by, drop = FALSE]))
  }
  out
}

# The crawler tokens of the groups the rule checks merge over (ROBO-fdhmlvwm,
# ROBO-xexjgecr): `*` for a global User-agent line, the merge key otherwise
# (`key`, Google's by default; ROBO-qwfoyouo passes `agents$uncut`); a line
# naming no token is dropped, and a `*` token never stands for a named one.
# Returns a function that crosses a vector of rule group ids with the token
# classes of each group, as list(owner, class): `owner` indexes the input
# (ascending, so rows keep its order) and `class` is the token class.
validation_token_expander <- function(groups, key = groups$agents$key) {
  agents <- groups$agents
  token <- ifelse(agents$global, "*", key)
  group <- agents$group[nzchar(token)]
  token <- token[nzchar(token)]
  # Tokens named by the same set of groups are interchangeable here, so one
  # class stands for each such set (a group of 6,000 agents is one class).
  # Rows stay in group order, as agent lines are in file order.
  signature <- vapply(split(group, token), function(g) {
    paste(unique(g), collapse = " ")
  }, "")
  class <- match(signature, unique(signature))[match(token, names(signature))]
  pair <- !duplicated(paste(group, class))
  class_group <- group[pair]
  class_id <- class[pair]
  group_ids <- unique(class_group)
  start <- match(group_ids, class_group)
  count <- tabulate(match(class_group, group_ids), length(group_ids))
  expand <- function(rule_group) {
    k <- match(rule_group, group_ids)
    n <- count[k]
    n[is.na(k)] <- 0L
    owner <- rep(seq_along(rule_group), n)
    list(owner = owner, class = class_id[start[k[owner]] + sequence(n) - 1L])
  }
  # The class of each token, by token.
  attr(expand, "class_of") <- stats::setNames(
    match(signature, unique(signature)), names(signature)
  )
  expand
}

# A rule that repeats an earlier rule, in the rules a crawler obeys, never
# changes a decision (ROBO-xexjgecr). Tokens merge as in
# tied_disallow_diagnostics(). A rule is reported when, for every token its
# group names, an earlier line in a group naming that token holds a rule of
# the same type and byte-identical canonical value (no `*` or `$` stripping:
# `rules$key` is not used, so `/x` and `/x*` differ). Empty values, patterns
# not led by `/` or `*`, groups naming no token, and a group's only rule
# line when a User-agent line follows it are skipped, and so are the lines
# in `skip` (lower-case-escape twins, ROBO-nvzzjubl), which neither get a row
# nor count as the earlier rule. With `readings` (rule_readings()), a line
# counts as the earlier rule only where every reader that applies the later
# one applies it as the same rule (same_rule_match()), or where the row says
# that the repeat is Google's only.
# Returns a data frame of `line`, `type`, `message`, which names the
# smallest line among each token's first identical rule, and `cut_only`, in
# line order. A row is a repeat only through a cut when no earlier line
# holding the rule sits in a group sharing a whole value with the repeat's
# group (duplicate_rule_cut_only()): Google's matcher merged the groups of
# values it cuts to one token, and the message says so instead of calling the
# rule a no-op (ROBO-qwfoyouo). The groups are Google's;
# repeated_everywhere() checks the others' (ROBO-krwiccrm).
duplicate_rule_diagnostics <- function(groups, skip = integer(),
                                       readings = no_readings(groups)) {
  rules <- groups$rules
  rules$readings <- readings
  # Any rule line, empty or not, ends its group. A group's only rule line
  # keeps the next User-agent line from joining it, so it is not reported
  # when a User-agent line follows it: deleting it would merge the groups.
  rule_lines <- tabulate(match(rules$group, groups$groups$group),
                         nrow(groups$groups))
  rules$sole <- rule_lines[match(rules$group, groups$groups$group)] == 1L &
    rules$line < max(groups$agents$line, -Inf)
  rules <- rules[substr(rules$value, 1L, 1L) %in% c("/", "*") &
                   !rules$line %in% skip, , drop = FALSE]
  expand <- validation_token_expander(groups)
  found <- duplicate_rule_repeats(rules, expand)
  cut_only <- duplicate_rule_cut_only(groups, rules, found$owner)
  if (ncol(readings) > 0L && any(groups$agents$uncut != groups$agents$key)) {
    # A row for a repeat through a cut speaks of Google alone, so it stays
    # whatever the other readers apply.
    alone <- rules
    alone$readings <- rules$readings[, 0L, drop = FALSE]
    more <- duplicate_rule_repeats(alone, expand)
    add <- duplicate_rule_cut_only(groups, alone, more$owner) &
      !more$owner %in% found$owner
    found <- Map(c, found, lapply(more, `[`, add))
    by_line <- order(found$owner)
    cut_only <- c(cut_only, rep(TRUE, sum(add)))[by_line]
    found <- lapply(found, `[`, by_line)
  }
  owner <- found$owner
  first <- found$first

  type <- rules$type[owner]
  message <- sprintf(
    "Rule has no effect: line %d already has the same %s.",
    first, ifelse(type == "allow", "Allow", "Disallow")
  )
  if (any(cut_only)) {
    message[cut_only] <- duplicate_rule_cut_message(
      groups$agents, rules, owner[cut_only], first[cut_only]
    )
  }
  data.frame(line = rules$line[owner], type = type, message = message,
             cut_only = cut_only, stringsAsFactors = FALSE)
}

# Which rows of duplicate_rule_diagnostics() hold for every reader in its own
# groups (rule_held_elsewhere(), engine_joins(); ROBO-krwiccrm). A repeat
# only through a cut (`cut_only`) speaks of Google alone and says that Bing
# and Yandex do not have it, so it stays where no crawler of theirs does.
repeated_everywhere <- function(groups, views, readings, found, skip) {
  if (nrow(found) == 0L) {
    return(logical())
  }
  held <- rule_held_elsewhere(groups, views, readings,
                              match(found$line, groups$rules$line), skip)
  theirs <- held[, 2:5, drop = FALSE]
  ifelse(found$cut_only, rowSums(theirs, na.rm = TRUE) == 0L,
         rowSums(!held, na.rm = TRUE) == 0L &
           !engine_joins(groups, views, found$line))
}

# The same for the rows of tied_disallow_diagnostics(). A Disallow that is its
# group's only rule for Google keeps the next User-agent line out of the group,
# though it never applies: its row stays where every reader has those groups.
tied_everywhere <- function(groups, views, readings, tied) {
  if (length(tied) == 0L) {
    return(logical())
  }
  line <- vapply(tied, `[[`, integer(1L), "line")
  at <- match(line, groups$rules$line)
  held <- rule_held_elsewhere(groups, views, readings, at, tie = TRUE)
  parts <- sole_rules(groups)[at] &
    groups$rules$group[at] < max(groups$agents$group)
  rowSums(!held, na.rm = TRUE) == 0L &
    ifelse(parts, engine_parts_alike(groups, views, line),
           !engine_joins(groups, views, line))
}

# Whether each rule of `groups` is its group's only one for Google.
sole_rules <- function(groups) {
  tabulate(groups$rules$group, max(groups$agents$group))[
    groups$rules$group
  ] == 1L
}

# The repeats among `rules` for the token classes `expand` gives, as
# list(owner, first): `owner` indexes `rules` (ascending) and `first` is the
# smallest line among each token's first identical rule.
duplicate_rule_repeats <- function(rules, expand) {
  by_rule <- expand(rules$group)
  owner <- by_rule$owner
  key <- paste(by_rule$class, rules$type[owner], rules$value[owner],
               sep = "\n")
  # Rows are in file order, so a key's first row has its smallest line.
  first <- rules$line[owner[
    same_rule_match(key, rules$readings[owner, , drop = FALSE])
  ]]
  uncovered <- unique(owner[first == rules$line[owner] | rules$sole[owner]])
  covered <- !owner %in% uncovered
  owner <- owner[covered]
  first <- first[covered]
  order_by <- order(owner, first)
  owner <- owner[order_by]
  first <- first[order_by]
  keep <- !duplicated(owner)
  list(owner = owner[keep], first = first[keep])
}

# The whole-value merge key of each User-agent line (`agents$uncut`) with
# Bing's rule B2 applied: a value the package's Bing matcher reads as a
# crawler it matches by token and suffix, the token followed by `/`, a space
# or `*` (`bingbot/2.0`, `bingbot spider`, `bingbot*`; robotstxtbing 0.2.0,
# ROBO-mtjcdmjm), keys as that token, so its groups merge with the token's.
validation_whole_value_keys <- function(agents) {
  uncut <- agents$uncut
  profiles <- bing_supported_profiles_v1()
  suffixed <- profiles$accepted_token[
    profiles$group_selection == "exact_or_suffix_else_wildcard"
  ]
  for (token in ascii_lower(suffixed)) {
    # A cut key is `#` and the lower-cased value's hex bytes.
    lead <- paste0("#", paste(as.character(charToRaw(token)), collapse = ""))
    hit <- Reduce(`|`, lapply(paste0(lead, c("2f", "20", "2a")), function(p) {
      startsWith(uncut, p)
    }))
    uncut[hit] <- token
  }
  uncut
}

# Which repeats in `owner` (indexes of `rules`) are repeats only for Google's
# matcher. A matcher that compares the whole value merges two groups for a
# crawler whose value both name, so the repeat is Google's only when no
# earlier line holding the same rule sits in a group sharing a whole value
# (validation_whole_value_keys(), with Bing's B2 suffix merge; `*` for a
# global line) with the repeat's group. Where one does, a crawler going by
# that value gets the rule twice there too, and the row keeps the plain text.
duplicate_rule_cut_only <- function(groups, rules, owner) {
  agents <- groups$agents
  if (length(owner) == 0L || all(agents$uncut == agents$key)) {
    return(logical(length(owner)))
  }
  by_rule <- validation_token_expander(
    groups, validation_whole_value_keys(agents)
  )(rules$group)
  held <- by_rule$owner
  key <- paste(by_rule$class, rules$type[held], rules$value[held],
               sep = "\n")
  # Rows are in file order, so a key's first row has its smallest line.
  first <- held[same_rule_match(key, rules$readings[held, , drop = FALSE])]
  shared <- held[rules$line[first] < rules$line[held]]
  !owner %in% shared
}

# The message of a repeat that exists only because Google's matcher cuts
# written User-agent values to one token and merges their groups. The
# wording depends on the repeat's group only, so it is built once per group.
duplicate_rule_cut_message <- function(agents, rules, owner, first) {
  group <- rules$group[owner]
  wanted <- unique(group)
  parts <- duplicate_rule_cut_names(agents, wanted)
  at <- match(group, wanted)
  sprintf(paste0(
    "This %s repeats line %d only for Google's matcher, which reads %s ",
    "and merges their groups. %s, so there it is not a repeat; see the ",
    "%s rows."
  ), ifelse(rules$type[owner] == "allow", "Allow", "Disallow"), first,
  parts[1L, at], parts[2L, at], parts[3L, at])
}

# The crawlers each bounded backend evaluates, by engine name: its accepted
# selectors (engine_backend_capability_v1()), folded to ASCII lower case as
# the backend compares them.
duplicate_rule_cut_engines <- function() {
  capability <- engine_backend_capability_v1()
  lapply(c(Bing = "bing", Yandex = "yandex"), function(backend) {
    ascii_lower(capability[[backend]]$supported_profiles$accepted_token)
  })
}

# The Yandex selectors, folded to ASCII lower case, whose group is the one
# whose value is the longest prefix of `YandexBot/3.0` (`YandexBot` and its
# alias `Yandex`; prefix_else_wildcard, yandex_supported_profiles_v1()),
# not the one naming the token whole.
yandex_prefix_tokens <- function() {
  profiles <- yandex_supported_profiles_v1()
  ascii_lower(profiles$accepted_token[
    profiles$group_selection == "prefix_else_wildcard"
  ])
}

# Who keeps the merged groups apart, for the tokens Google reads (`keys`).
# An engine is named only when a token is one of the crawlers its backend
# evaluates (`engines`, from duplicate_rule_cut_engines()); otherwise the
# sentence names no engine. Bing compares the whole value (its B2 suffix
# merge keeps the plain row, duplicate_rule_cut_only()). Yandex takes the
# groups of one value only, the token whole (`YandexAdditionalBot`) or the
# longest prefix of `YandexBot/3.0` (yandex_prefix_tokens()), so it merges
# only groups with the same whole value.
duplicate_rule_cut_apart <- function(keys, engines) {
  hit <- vapply(engines, function(accepted) any(keys %in% accepted),
                logical(1L))
  engines <- names(engines)[hit]
  if (length(engines) == 0L) {
    return(paste("A matcher that compares the whole User-agent value keeps",
                 "the groups apart"))
  }
  if (identical(engines, "Bing")) {
    return(paste("The package's Bing matcher compares the whole value and",
                 "keeps the groups apart"))
  }
  if (identical(engines, "Yandex")) {
    return(paste("The package's Yandex matcher merges only groups with the",
                 "same whole value and keeps the groups apart"))
  }
  paste("The package's Bing matcher compares the whole value, and its Yandex",
        "matcher merges only groups with the same whole value; both keep the",
        "groups apart")
}

# For each group in `wanted`, a column of three message parts. The first is
# "<values> as <tokens>": the tokens the group names that more than one
# whole value cuts to in the groups up to and including it (Google merges
# all of them), as first written (five at most, then a count), and their
# written values in file order (five at most, then a count): one of the
# group's own for each token named, then the earliest others. Values
# differing only in ASCII case count once, the first written. A line
# reading no token (`1bot`) is left out. The second part is
# duplicate_rule_cut_apart() for those tokens, the third the code of the
# rows that explain the cut values shown (duplicate_rule_cut_pointer()).
# The lookups are integer vectors built once, and a group reads only its own
# lines and the values it shows, so the cost is linear in the agent lines
# (ROBO-dbvmxcfw).
duplicate_rule_cut_names <- function(agents, wanted, cap = 5L) {
  keep <- !agents$global & nzchar(agents$key)
  key <- match(agents$key[keep], unique(agents$key[keep]))
  pair <- paste(agents$key[keep], agents$uncut[keep], sep = "\n")
  first_of <- match(pair, pair)
  is_first <- first_of == seq_along(pair)
  distinct <- which(is_first)
  # Each token's first `cap` distinct whole values, as agent indexes in line
  # order, by integer token id.
  ids <- factor(key[distinct], seq_len(max(key, 0L)))
  heads <- lapply(split(distinct, ids), utils::head, cap)
  group <- agents$group[keep]
  runs <- rle(group)
  ends <- cumsum(runs$lengths)
  look <- list(
    key = key, name = agents$name[keep], token = agents$token[keep],
    first_of = first_of, heads = heads,
    # The distinct whole values of a line's token up to and including it.
    seen = stats::ave(as.integer(is_first), key, FUN = cumsum),
    engines = duplicate_rule_cut_engines(),
    folded = agents$key[keep], cut = agents$cut[keep],
    hidden = agents$hidden[keep]
  )
  at <- match(wanted, runs$values)
  vapply(seq_along(wanted), function(i) {
    own <- seq.int(ends[[at[[i]]]] - runs$lengths[[at[[i]]]] + 1L,
                   ends[[at[[i]]]])
    duplicate_rule_cut_group_names(look, own, cap)
  }, character(3L), USE.NAMES = FALSE)
}

duplicate_rule_cut_group_names <- function(look, own, cap) {
  # A token's last line in the group holds its count up to the group. Every
  # token the group names has more than one: Google's repeat needs an
  # earlier group naming it, and one with the same whole value would make
  # the repeat a plain one (duplicate_rule_cut_only()).
  last <- own[!duplicated(look$key[own], fromLast = TRUE)]
  heads <- look$heads[look$key[last]]
  firsts <- vapply(heads, `[[`, 0L, 1L)
  order_by <- order(firsts)
  last <- last[order_by]
  heads <- heads[order_by]
  firsts <- firsts[order_by]
  merged <- look$key[last]
  # One own value for each token named, then the earliest others.
  named <- utils::head(seq_along(merged), cap)
  mine <- vapply(named, function(j) {
    min(look$first_of[own][look$key[own] == merged[[j]]])
  }, 0L)
  others <- unlist(Map(function(h, n) h[seq_len(min(cap, n))],
                       heads[named], look$seen[last][named]),
                   use.names = FALSE)
  others <- sort.int(others[!others %in% mine])
  shown <- sort.int(c(mine, others[seq_len(min(length(others),
                                               cap - length(mine)))]))
  total <- sum(look$seen[last])
  quote <- function(x) sprintf("'%s'", ai_training_name(x))
  tokens <- look$token[firsts]
  c(
    paste(
      joined_and(quote(look$name[shown]), total - length(shown)), "as",
      if (length(tokens) == 1L) {
        sprintf("one token, %s,", quote(tokens))
      } else {
        sprintf("the tokens %s,", joined_and(
          quote(utils::head(tokens, cap)), length(tokens) - cap
        ))
      }
    ),
    duplicate_rule_cut_apart(look$folded[firsts], look$engines),
    # The rows that explain the cut values named: a line whose value holds a
    # second directive key has a directive_in_value row instead of a
    # user_agent_cut row (ROBO-bkzqgvai).
    duplicate_rule_cut_pointer(look$hidden[shown[look$cut[shown]]])
  )
}

# The code of the rows explaining cut lines, by whether each hides a
# directive key: "user_agent_cut", "directive_in_value" or both.
duplicate_rule_cut_pointer <- function(hidden) {
  if (length(hidden) > 0L && all(hidden)) {
    "directive_in_value"
  } else if (any(hidden)) {
    "user_agent_cut and directive_in_value"
  } else {
    "user_agent_cut"
  }
}

# A rule whose pattern names a query parameter right after its first `?`
# (`/items/*?sort=`) matches the parameter only where a `?` stands right
# before it: the matchers read `?` as a literal byte, so the rule may miss a
# URL where the parameter follows another one (ROBO-fuhcwaom). A candidate
# (query_parameter_candidates()) is silent when, for every crawler class its
# group names, the merged rules hold a twin that covers the later position
# (query_parameter_kept()). Groups merge on the whole User-agent value
# (validation_whole_value_keys(), which merges a `bingbot/1.0` group into
# bingbot's as Bing's rule B2 does), so a twin only Google's cut merge
# supplies keeps the row (a whole-value matcher misses the URL), and a group
# no crawler class reads gets none
# (query_parameter_kept()). The message shows the example path
# of query_parameter_paths(). Lines in `skip` (lower-case-escape twins,
# ROBO-nvzzjubl) get no row, and lines in `nul_cut` (rule_cut_by_nul) are
# no twin. Returns a data frame of `line`, `type` and `message`, in line
# order.
query_parameter_position_diagnostics <- function(groups, skip = integer(),
                                                 nul_cut = integer()) {
  rules <- groups$rules
  at <- query_parameter_candidates(rules, skip)
  # Most files hold no candidate: skip building the uncut expander.
  if (length(at) > 0L) {
    at <- at[query_parameter_kept(groups, at, nul_cut)]
  }
  paths <- query_parameter_paths(rules$value[at])
  data.frame(
    line = rules$line[at], type = rules$type[at],
    message = query_parameter_message(rules$type[at], paths),
    stringsAsFactors = FALSE
  )
}

# Indexes of `rules` whose canonical value, led by `/` or `*` and not ending
# in `$`, has its first `?` followed by a parameter name ([A-Za-z0-9_.-]+)
# and `=`. So a `*` between that `?` and the `=` (`/*?*sort=`), a first `?`
# with no `name=` after it (`/p?`, `/items*?`) and a later `?`
# (`/items?back=?sort=`) do not make a candidate; a `?` after the `=` does
# not matter (`/p?q=?` and `/p?q=*?` are candidates). A value whose path
# before the first `?` holds a `.` or `..` segment, literal or escaped as
# `%2E` (written in either case), wherever it sits (after a `*` too), is
# skipped: URL normalization removes such a segment from the control path
# before matching (rule_dot_segment, ROBO-rnjfbhvn, reports the literal
# ones outside a `*`). Single passes with no nested quantifier keep the
# cost linear (ROBO-dbvmxcfw).
query_parameter_candidates <- function(rules, skip) {
  value <- rules$value
  hit <- which(
    substr(value, 1L, 1L) %in% c("/", "*") & !endsWith(value, "$") &
      grepl("^[^?]*[?][A-Za-z0-9_.-]+=", value, useBytes = TRUE) &
      !rules$line %in% skip
  )
  # The path before the first `?`. The canonical value upper-cases every
  # escape, so a written `%2e` reads `%2E` here and one case is enough.
  path <- substr(value[hit], 1L,
                 regexpr("?", value[hit], fixed = TRUE, useBytes = TRUE) - 1L)
  dot <- grepl("/([.]|%2E){1,2}(/|$)", path, useBytes = TRUE)
  hit[!dot]
}

# For each candidate in `at` (indexes of `groups$rules`), whether it keeps
# its row: some crawler class its group names (whole-value merge,
# validation_token_expander() on validation_whole_value_keys()) lacks a
# twin, a rule of
# the same type that covers the later position. A twin is the candidate's
# canonical value with its first `?` written `*&` (`/search*&page=`), or
# written `&` when a `*` already stands right before that `?` (`/*&sort=`
# for `/*?sort=`). Without that `*`, the `&` form needs `&` right after the
# text before it (`/search&page=` misses `/search?a=1&page=1`), so it is
# no twin, and nor is a line in `nul_cut`: a NUL cut its value on Google's
# reading only, so the package's Bing and Yandex matchers read another
# rule. A group naming no class has no crawler that reads the rule, so it
# gets no row.
query_parameter_kept <- function(groups, at, nul_cut = integer()) {
  rules <- groups$rules
  if (length(at) == 0L) {
    return(logical(0))
  }
  expand <- validation_token_expander(
    groups, validation_whole_value_keys(groups$agents)
  )
  type <- rules$type[at]
  group <- rules$group[at]
  value <- rules$value[at]
  q <- regexpr("?", value, fixed = TRUE, useBytes = TRUE)
  star <- substr(value, q - 1L, q - 1L) == "*"
  amp <- sub("?", "&", value, fixed = TRUE, useBytes = TRUE)
  star_amp <- sub("?", "*&", value, fixed = TRUE, useBytes = TRUE)
  twin_sa <- paste(type, star_amp, sep = "\n")
  twin_a <- paste(type, amp, sep = "\n")
  # Only usable rules (not in nul_cut) whose key is some candidate's twin can
  # answer a lookup; the other rules are never crossed with a crawler class.
  key <- paste(rules$type, rules$value, sep = "\n")
  held <- which(!rules$line %in% nul_cut &
                  key %in% c(twin_sa, twin_a[star]))
  held_key <- key[held]
  twin <- twin_sa %in% held_key | (star & twin_a %in% held_key)
  # A twin in the candidate's own group is read by every class that group
  # names, so such a candidate has no row.
  held_pair <- paste(rules$group[held], held_key, sep = "\n")
  own <- paste(group, twin_sa, sep = "\n") %in% held_pair |
    (star & paste(group, twin_a, sep = "\n") %in% held_pair)
  # A candidate with no twin keeps its row when its group names a class. The
  # expander runs on the distinct groups, not on each rule.
  named <- unique(group)
  kept <- group %in% named[unique(expand(named)$owner)] & !twin
  # The rest have a twin in other groups only: each class their group names
  # must be named by a group holding a twin, else the row stays.
  rest <- which(twin & !own)
  if (length(rest) > 0L) {
    kept[rest[!query_parameter_twin_cover(rules, held, held_key, expand,
                                          group[rest], twin_sa[rest],
                                          ifelse(star[rest], twin_a[rest],
                                                 ""))]] <- TRUE
  }
  kept
}

# For candidates whose twin sits in other groups only (query_parameter_kept()),
# whether every class their group names is named by a group holding one of
# their twins: `group` is each candidate's group, `form_sa` and `form_a` its
# twin keys (`form_a` "" when the `&` form is no twin), `held` and
# `held_key` the usable rules that are some candidate's twin and their keys,
# `expand` the uncut expander. Candidates sharing their group and their set
# of twin-holding groups share the answer, so it is worked out once per such
# key (ROBO-rmlnkayd). Each distinct holder set lists the classes its groups
# name, once; a key whose set names fewer classes than its group is not
# covered, and any other key looks up each class of its group in its set.
# The cost, past the expander, is the classes of the distinct holder sets,
# summed over the holders of each, plus the classes of the groups of the
# keys looked up. So it is linear when candidates share their holders, or
# when each one's holders name fewer classes than its group; but many
# distinct holder sets, each holding a group naming many crawlers, cost
# their product.
query_parameter_twin_cover <- function(rules, held, held_key, expand, group,
                                       form_sa, form_a) {
  # The distinct twin forms, and the groups holding each.
  form <- paste(form_sa, form_a, sep = "\n")
  spec <- match(form, unique(form))
  first <- match(seq_len(max(spec)), spec)
  sa <- nzchar(form_a[first])
  by_form <- split(c(seq_along(first), which(sa)),
                   c(form_sa[first], form_a[first][sa]))
  to <- by_form[held_key]
  s <- unlist(to, use.names = FALSE)
  h <- rep(rules$group[held], lengths(to))
  keep <- !duplicated(paste(s, h))
  s <- s[keep]
  h <- h[keep]
  o <- order(s, h)
  holders <- split(h[o], factor(s[o], seq_along(first)))
  holder_set <- vapply(holders, paste, "", collapse = " ")
  set <- match(holder_set, unique(holder_set))[spec]
  # Each distinct holder set once: `sh` its id, `hh` its holder groups.
  lead_set <- match(seq_len(max(set)), set)
  hs <- holders[spec[lead_set]]
  sh <- rep(seq_along(hs), lengths(hs))
  hh <- unlist(hs, use.names = FALSE)
  # One key per distinct (group, holder set).
  key_of <- paste(group, set)
  key <- match(key_of, unique(key_of))
  lead <- !duplicated(key_of)
  kg <- group[lead]
  ks <- set[lead]
  # The classes each group names, expanded once per distinct group.
  used <- unique(c(kg, hh))
  rows <- expand(used)
  size <- tabulate(rows$owner, length(used))
  class_of <- split(rows$class, factor(rows$owner, seq_along(used)))
  # The distinct (set, class) pairs: a class some holder of the set names.
  ug <- match(hh, used)
  sc <- unique(paste(rep(sh, size[ug]),
                     unlist(class_of[ug], use.names = FALSE)))
  set_size <- tabulate(as.integer(sub(" .*", "", sc)), length(hs))
  # A set naming fewer classes than the group cannot cover them all, so
  # only the other keys look up each class of their group in their set.
  kn <- size[match(kg, used)]
  look <- which(kn <= set_size[ks])
  gi <- match(kg[look], used)
  k <- rep(seq_along(look), size[gi])
  met <- paste(ks[look][k], unlist(class_of[gi], use.names = FALSE)) %in% sc
  covered <- logical(length(kg))
  covered[look] <- tabulate(k[met], length(look)) == kn[look]
  covered[key]
}

# The witness paths of each candidate value: `control`, the value with each
# `*` written `x`, and `example`, the same with a filler parameter and `&`
# (query_parameter_filler(), `a=1&` mostly) after the first `?`, each led
# by `/`; `name` is the parameter. Both paths come from the canonical
# value, whose escapes are upper case. The control matches the pattern on
# Google's and Bing's matchers, which upper-case a pattern's escapes too:
# each `*` matches its `x` and every other byte itself, and no final `$`
# anchors it. The package's Yandex matcher compares the pattern as written,
# so there a rule with a lower-case escape (`/p?q=%2b`) matches neither
# path; the row stays, since the position gap holds for the escape as
# written as well. The example misses on every matcher:
# the pattern's first `?` cannot sit on the example's first `?`, which is
# followed by the filler, not by `name=`, nor on a later one, since the
# pattern's `?` bytes after it would need as many again after that one and
# the example has fewer left. So no matcher call is needed: Google's
# matcher costs the path's length times the pattern's on a value full of
# `*`, and the check must stay linear (ROBO-dbvmxcfw). The tests read both
# paths on every backend.
query_parameter_paths <- function(values) {
  if (length(values) == 0L) {
    return(list(name = character(), filler = character(), head = character(),
                tail = character(), control = character(),
                example = character()))
  }
  # A candidate's first `?` starts the leftmost `?name=` run.
  run <- regexpr("[?][A-Za-z0-9_.-]+=", values, useBytes = TRUE)
  start <- as.integer(run)
  end <- start + attr(run, "match.length") - 1L
  name <- substr(values, start + 1L, end - 1L)
  # `head` before the `?`, `tail` after the `=`.
  head <- substr(values, 1L, start - 1L)
  tail <- substr(values, end + 1L, nchar(values, "bytes"))
  filler <- query_parameter_filler(name, head)
  example <- paste0(head, "?", filler, "&", name, "=", tail)
  list(name = name, filler = filler, head = head, tail = tail,
       control = query_parameter_lead(values),
       example = query_parameter_lead(example))
}

# The parameter the example puts first: `a=1`, else `b=2`, else `c=3`, the
# first whose name differs from the rule's parameter (so the example's
# first `?` is not followed by `name=`) and whose last byte differs from
# the last byte of `head` that is not `*`. An `&` rule with the same head
# (`/*1&q=` beside `/*1?q=`) then cannot match the example by ending its
# head on the filler's value right before the `&` (`/x1?a=1&q=`). Two
# conditions rule out two choices at most, so one of three always fits.
query_parameter_filler <- function(name, head) {
  literal <- sub("[*]+$", "", head, useBytes = TRUE)
  n <- nchar(literal, "bytes")
  last <- substr(literal, n, n)
  pick <- rep(3L, length(name))
  pick[name != "b" & last != "2"] <- 2L
  pick[name != "a" & last != "1"] <- 1L
  c("a=1", "b=2", "c=3")[pick]
}

# A pattern as a path: each `*` written `x`, led by `/`.
query_parameter_lead <- function(x) {
  x <- gsub("*", "x", x, fixed = TRUE, useBytes = TRUE)
  ifelse(startsWith(x, "/"), x, paste0("/", x))
}

# The row's text: the `?name=` run and the example path (`paths`, from
# query_parameter_paths()), rendered ASCII-safe as `raw_text` is. It says
# what the rule misses and suggests no rewrite: each usual rewrite changes
# what the rule matches. The name, the text before the `?` and the text
# after the `=` are each elided past `cap` bytes, as ai_training_name()
# elides an agent name, so the message stays bounded however long the
# value is; the `?a=1&name=` run always shows.
query_parameter_message <- function(type, paths, cap = 40L) {
  shown <- function(x) query_parameter_render(query_parameter_cap(x, cap))
  name <- ai_training_name(paths$name, cap)
  example <- paste0(
    shown(query_parameter_lead(paths$head)), "?", paths$filler, "&", name,
    "=", shown(gsub("*", "x", paths$tail, fixed = TRUE, useBytes = TRUE))
  )
  effect <- ifelse(
    type == "allow",
    paste0("this Allow may not apply to URLs where '%s' follows another ",
           "parameter, such as %s, and the gap can leave them restricted."),
    paste0("this rule may miss URLs where '%s' follows another parameter, ",
           "such as %s.")
  )
  sprintf(paste0("Pattern holds '?%s=', which matches '%s' only where a '?' ",
                 "stands right before it, so ", effect),
          name, name, name, example)
}

# ai_training_name()'s elision (the first `cap - 4` bytes and "..." past
# `cap`), backed off one or two bytes where the cut would split a `%XX`
# escape, so an escape shows whole or not at all.
query_parameter_cap <- function(x, cap) {
  k <- cap - 4L
  keep <- rep(k, length(x))
  keep[substr(x, k - 1L, k - 1L) == "%"] <- k - 2L
  keep[substr(x, k, k) == "%"] <- k - 1L
  long <- nchar(x, "bytes") > cap
  x[long] <- paste0(substr(x[long], 1L, keep[long]), "...")
  x
}

# Values as `raw_text` renders a line: printable ASCII as is, other bytes as
# escapes.
query_parameter_render <- function(x) {
  odd <- grepl("[^ -~]", x, useBytes = TRUE)
  x[odd] <- vapply(x[odd], function(v) {
    render_validation_line(charToRaw(v))
  }, "", USE.NAMES = FALSE)
  x
}

# The Disallows whose pattern may target URL parameters, for one note per
# file that robots.txt controls crawling, not indexing (ROBO-jnnnkyat). A
# rule qualifies when it is a non-empty Disallow whose canonical value
# (already cut at `#`) is led by `/` or `*` and holds `?`, `=` or `&`. No
# list of parameter names is read, so `/collections/*sort_by*` stays
# silent: the check reads the pattern text only and claims nothing about
# the URLs it blocks. Lines in `skip` (lower-case-escape twins, Disallows an
# identical Allow ties) are left out, and so is a rule of a group no crawler
# reads: one naming only the AI-training token (slash_groups()) or an empty
# User-agent. A value Google cuts to no token (`360Spider`) still counts:
# Bing and Yandex read it whole. Rules before any User-agent line are in no
# group. On a cut body only the bytes read are judged: an Allow past the cut
# that would tie a Disallow is not seen. Returns a
# data frame of `line` (the first qualifying line) and `message`, with one
# row or none.
query_index_note_diagnostics <- function(groups, skip = integer()) {
  rules <- groups$rules
  value <- rules$value
  at <- which(
    rules$type == "disallow" & substr(value, 1L, 1L) %in% c("/", "*") &
      grepl("[?=&]", value, useBytes = TRUE) & !rules$line %in% skip
  )
  # A group some crawler reads names `*` or a non-empty whole value
  # (`agents$uncut`): Bing and Yandex read `360Spider`, which Google cuts to
  # no token.
  agents <- slash_groups(groups)$agents
  read <- agents$group[agents$global | nzchar(agents$uncut)]
  at <- at[rules$group[at] %in% read]
  if (length(at) == 0L) {
    return(data.frame(line = integer(), message = character(),
                      stringsAsFactors = FALSE))
  }
  lines <- sort(unique(rules$line[at]))
  data.frame(line = lines[[1L]],
             message = query_index_note_message(lines, value[at[[1L]]]),
             stringsAsFactors = FALSE)
}

# The note's text: the qualifying lines, five at most, then a count, and
# the first one's pattern, elided past 40 bytes and rendered ASCII-safe;
# then, once for the file, what robots.txt does and does not do, hedged
# with "may" and attributed to Google's documentation. It never suggests
# a noindex line in robots.txt, and calls deliberate crawl control fine.
query_index_note_message <- function(lines, first, cap = 5L) {
  shown <- query_parameter_render(query_parameter_cap(first, 40L))
  lead <- if (length(lines) == 1L) {
    sprintf("The Disallow on line %d ('%s') holds", lines, shown)
  } else {
    sprintf("The Disallows on lines %s (the first '%s') hold",
            joined_and(as.character(utils::head(lines, cap)),
                       length(lines) - min(length(lines), cap)),
            shown)
  }
  target <- if (length(lines) == 1L) "it may target" else "they may target"
  paste0(
    lead, " '?', '=' or '&', so ", target, " URL parameters; this reads ",
    "the pattern text only. robots.txt controls crawling, not indexing: ",
    "Google's documentation says a blocked URL may still be indexed, ",
    "without its content. To keep a page out of the index, a noindex meta ",
    "tag or X-Robots-Tag header works only on a page the crawler may ",
    "fetch, so it is not seen on a blocked URL. For duplicate parameter ",
    "URLs, rel=canonical is a consolidation hint, not an exclusion. ",
    "Blocking faceted, sort or filter URLs can be deliberate crawl control, ",
    "which is fine where that is the intent."
  )
}

# The Allow and Disallow lines whose pattern starts with `*`, for one note
# per file (ROBO-ktmnbirm). RFC 9309 section 2.2 writes `path-pattern = "/"
# *UTF8-char-noctl`, so a `*` lead is outside that grammar; ROBO-xblfzkid
# settled that it is no rule_missing_leading_slash warning. Google's
# matcher (src/robots.cc, RobotsMatchStrategy::Matches()) matches a pattern
# from the path's first byte (`pos[0] = 0`), and a `*` adds every position
# from the current one on, so it matches any run of bytes, none included.
# The priority is the pattern's byte length (`return Matches(path, pattern)
# ? pattern.length() : -1;`), each `*` one byte of it. No recorded source
# says how Bing or Yandex read a `*` lead, so the note names neither. The
# parser's value is read: trimmed, cut at `#` and at a NUL, with its bytes
# escaped, so only the first byte is tested. Only rules of a group some
# crawler reads count, as Google reads no other rule; one before any
# User-agent line, or in a group whose User-agent lines are all empty,
# draws rule_without_user_agent instead. Returns a data frame of `line`
# (the first such line), `directive` and `message`, with one row or none.
star_led_pattern_diagnostics <- function(groups) {
  rules <- groups$rules
  at <- which(startsWith(rules$value, "*"))
  # The read-group test of query_index_note_diagnostics(): a group names `*`
  # or a non-empty whole value (`agents$uncut`).
  agents <- groups$agents
  read <- agents$group[agents$global | nzchar(agents$uncut)]
  at <- at[rules$group[at] %in% read]
  if (length(at) == 0L) {
    return(data.frame(line = integer(), directive = character(),
                      message = character(), stringsAsFactors = FALSE))
  }
  at <- at[order(rules$line[at])]
  data.frame(line = rules$line[[at[[1L]]]],
             directive = rules$type[[at[[1L]]]],
             message = star_led_pattern_message(rules$line[at],
                                                rules$value[[at[[1L]]]]),
             stringsAsFactors = FALSE)
}

# The note's text: the lines, five at most, then a count, and the first
# one's pattern, elided past 40 bytes; then what the grammar says, one
# sentence on Google's matcher built from no value, and the generic clause
# for Bing and Yandex. It suggests no rewrite: `/*X` is one byte longer,
# which can flip a rule that ties it in length.
star_led_pattern_message <- function(lines, first, cap = 5L) {
  shown <- query_parameter_render(query_parameter_cap(first, 40L))
  several <- length(lines) > 1L
  lead <- if (several) {
    sprintf("The rules on lines %s (the first '%s') start",
            joined_and(as.character(utils::head(lines, cap)),
                       length(lines) - min(length(lines), cap)),
            shown)
  } else {
    sprintf("The rule on line %d ('%s') starts", lines, shown)
  }
  paste0(
    lead, " with '*', which is outside RFC 9309's path-pattern grammar: ",
    "there a pattern starts with '/' (RFC 9309 section 2.2). Google's ",
    "matcher lets a '*' match any run of bytes, none included, from the ",
    "path's first byte on, and counts each '*' as one byte of the rule's ",
    "length when the longest matching rule decides. Bing and Yandex may ",
    "read ", if (several) "these rules" else "this rule", " differently."
  )
}

# Indexes of `rules` whose canonical value is a literal path pattern for the
# trailing-slash checks (ROBO-roypaoox): led by `/`, not `/` itself, of
# printable ASCII other than space, with no `*`, `$`, `?` or `%`, not ending
# in `//`, and with no `.` or `..` segment anywhere, the unbounded end
# included (`/a/.`): URL normalization would remove it from the bare URL
# (ROBO-rnjfbhvn). A non-ASCII byte is escaped in the canonical value, so
# such a value holds `%` and is no candidate. An empty value is not led by
# `/`, so it is none either.
slash_candidates <- function(rules) {
  value <- rules$value
  which(
    startsWith(value, "/") & value != "/" &
      !grepl("[^!-~]|[*$?%]|//$", value, useBytes = TRUE) &
      !grepl("/[.][.]?(/|$)", value, useBytes = TRUE)
  )
}

# The groups the trailing-slash checks read. The AI-training policy token
# states a training preference, not crawl access, and names no crawler
# (ROBO-kzyfejcv), so its User-agent lines are left out, as
# wildcard_inheritance_diagnostics() leaves them out: on Google's key, so
# `__usage_ai-training/1.0` goes too. A group naming only the token gets no
# row.
slash_groups <- function(groups) {
  agents <- groups$agents
  groups$agents <- agents[agents$key != ai_training_token, , drop = FALSE]
  groups
}

# Each rule line's key as written (`Disallow`, `disalow`, `ALLOW`): its
# bytes from the first one that is not a space or tab up to the first `:`,
# space, tab or NUL. Google's parser accepts the same keys on the witness
# line.
slash_written_keys <- function(raw_lines) {
  stop_at <- as.raw(c(0x3a, 0x20, 0x09, 0x00))
  vapply(raw_lines, function(bytes) {
    lead <- match(TRUE, !bytes %in% as.raw(c(0x20, 0x09)), nomatch = 1L)
    bytes <- bytes[lead:length(bytes)]
    end <- match(TRUE, bytes %in% stop_at, nomatch = length(bytes) + 1L)
    rawToChar(bytes[seq_len(end - 1L)])
  }, "", USE.NAMES = FALSE)
}

# Each rule line (`raw_lines`, file lines `lines`, the parser's
# `missing_colon` and `empty` flags) as a witness line that Google's parser
# reads as it reads the file line: the key as written up to Google's key
# boundary (the first `:`, or, with no colon, the first space or tab,
# slash_written_keys()), `:`, and the value bytes as the parser reads them
# (rule_raw_value(): cut at the first NUL, `#` and the 16,663-byte line
# buffer). So `Disallow foo: /a?` keeps its key `Disallow foo`, and a padded
# line keeps only the value the buffer leaves. The value keeps its written
# bytes, not its canonical escapes, and the line is never longer than the
# part of the file line the parser reads, so the buffer cuts nothing more;
# Google's matcher escapes the pattern as it does the file's. An empty rule
# decides nothing and is never read, so it keeps its key alone.
slash_written_rules <- function(raw_lines, lines, missing_colon, empty) {
  keys <- slash_written_keys(raw_lines)
  vapply(seq_along(raw_lines), function(i) {
    if (empty[[i]]) {
      return(paste0(keys[[i]], ":"))
    }
    value <- rule_raw_value(raw_lines[[i]], lines[[i]] == 1L,
                            missing_colon[[i]])
    key <- if (missing_colon[[i]]) {
      keys[[i]]
    } else {
      slash_key_to_colon(raw_lines[[i]])
    }
    paste0(key, ":", rawToChar(as.vector(value)))
  }, "")
}

# A line's bytes before its first `:`, past its leading spaces and tabs.
slash_key_to_colon <- function(bytes) {
  bytes <- bytes[seq_len(match(as.raw(0x3a), bytes) - 1L)]
  lead <- match(TRUE, !bytes %in% as.raw(c(0x20, 0x09)),
                nomatch = length(bytes) + 1L)
  rawToChar(slash_drop(bytes, lead - 1L))
}

# `x` without its first `k` elements.
slash_drop <- function(x, k) {
  x[seq_len(max(length(x) - k, 0L)) + k]
}

# The other form of each candidate value: `P` for `P/`, `P/` for `P`.
slash_partner <- function(value) {
  slash <- endsWith(value, "/")
  out <- paste0(value, "/")
  out[slash] <- substr(value[slash], 1L, nchar(value[slash], "bytes") - 1L)
  out
}

# For candidate rows `rows` (owner, class) of `rules[at, ]`, whether each is
# the first line of its type and value in its class: only that line is read,
# so a repeat (duplicate_rule's) is not a pair's later line. Rows are in
# owner order, so a key's first row is its first line.
slash_first <- function(rules, at, rows) {
  o <- rows$owner
  key <- paste(rows$class, rules$type[at][o], rules$value[at][o], sep = "\n")
  match(key, key) == seq_along(key)
}

# The work the slash checks may do on a file: 32 units per rule and per
# candidate, plus 20,000, so the cost stays linear in the file however its
# rules and crawlers combine. A unit is one (candidate, class) read or one
# witness body line. The constants leave every case in the tests and in
# the synthetic noise bodies below the cap: 2,000 named groups of 20 rules
# whose crawlers Google's matcher merges into one class spend about half.
slash_budget <- function(rules, at) {
  32 * (nrow(rules) + length(at)) + 20000
}

# The (candidate, class) rows each of `group` (the candidates' groups) has
# under `expand`, counted per distinct group, so nothing grows with the
# product of candidates and classes.
slash_class_counts <- function(expand, group) {
  wanted <- unique(group)
  tabulate(expand(wanted)$owner, length(wanted))[match(group, wanted)]
}

# The leading items, in order, whose summed `cost` fits `budget`.
slash_within <- function(cost, budget) {
  cumsum(cost) <= budget
}

# What a check that stopped at its budget reports: `found` candidates (the
# rules at `at`), the first `checked` of them read in line order, the rest
# `skipped`, and `value`, the earliest skipped one. NULL when every
# candidate was read.
slash_stop <- function(rules, at, checked) {
  if (checked >= length(at)) {
    return(NULL)
  }
  list(found = length(at), checked = checked,
       skipped = length(at) - checked,
       value = rules$value[[at[[checked + 1L]]]])
}

# The rule_check_stopped row's text, for the split check (`kind`
# "split"), the pair check ("pair"), the end-anchor check ("end_anchor"),
# the valueless-parameter check ("query_valueless"), the reopen check
# ("allow_reopen"), the render-resource check ("render_resource"), the
# prefix-sibling check ("prefix_sibling") or the rule-length check
# ("length_split"), in plain words with the file's own counts and its
# earliest skipped value.
slash_stop_message <- function(kind, stop) {
  if (kind == "end_anchor") {
    return(paste(end_anchor_stop_intro(stop),
                 slash_stop_counts(stop, "have the same problem")))
  }
  if (kind == "query_valueless") {
    return(paste(query_valueless_stop_intro(stop),
                 slash_stop_counts(stop, "have the same problem")))
  }
  if (kind == "render_resource") {
    return(paste(render_resource_stop_intro(stop),
                 slash_stop_counts(stop, "have the same problem")))
  }
  if (kind == "prefix_sibling") {
    return(paste(prefix_sibling_stop_intro(stop),
                 slash_stop_counts(stop, "be matched that way")))
  }
  if (kind == "allow_reopen") {
    return(paste(reopen_stop_intro(stop),
                 slash_stop_counts(stop, "do the same")))
  }
  if (kind == "length_split") {
    return(paste(rule_length_stop_intro(stop),
                 slash_stop_counts(stop, "split the readers that way")))
  }
  shown <- slash_shown(stop$value)
  rules <- if (stop$found == 1L) "1 rule" else sprintf("%d rules", stop$found)
  intro <- if (kind == "split") {
    sprintf(paste0(
      "This file has %s whose path ends in '/', such as '%s'. For each one, ",
      "the validator checks whether crawlers treat '%s' and '%s' differently."
    ), rules, shown$slash, shown$bare, shown$slash)
  } else {
    sprintf(paste0(
      "This file has %s that may come in pairs like '%s' and '%s'. For each ",
      "one, the validator checks whether the same crawlers have both forms."
    ), rules, shown$bare, shown$slash)
  }
  problem <- if (kind == "split") "have the same problem" else
    "be part of such a pair"
  paste(intro, slash_stop_counts(stop, problem))
}

# The counting sentences of slash_stop_message(), singular or plural.
slash_stop_counts <- function(stop, problem) {
  them <- if (stop$found == 1L) "it" else "them all"
  done <- if (stop$checked == 0L && stop$found == 1L) {
    "it was not checked"
  } else if (stop$checked == 0L) {
    "none of them were checked"
  } else if (stop$checked == 1L) {
    "only the first was checked, in line order"
  } else {
    sprintf("only the first %d were checked, in line order", stop$checked)
  }
  rest <- if (stop$checked == 0L && stop$skipped == 1L) {
    sprintf("It was skipped, and it may %s.", problem)
  } else if (stop$checked == 0L) {
    sprintf("All %d were skipped, and some of them may %s.", stop$skipped,
            problem)
  } else if (stop$skipped == 1L) {
    sprintf("The other 1 was skipped, and it may %s.", problem)
  } else {
    sprintf("The other %d were skipped, and some of them may %s.",
            stop$skipped, problem)
  }
  # The way to the full answer (ROBO-zaefexrc), on every kind and on a
  # fetched body too.
  sprintf(paste0("This file is too large to check %s quickly, so %s. %s ",
                 "Run robots_validate_full() to check %s."), them, done, rest,
          them)
}

# The rows whose owner (an index of `at`) passes `ok` on every row; owners
# with no row (a group no crawler class reads) never pass.
slash_every <- function(owner, ok) {
  setdiff(unique(owner), owner[!ok])
}

# A literal Allow or Disallow `P` and `P/` of the same type for the same
# crawlers (ROBO-roypaoox). `P` also matches every path `P/` matches (RFC
# 9309 section 2.2.2), and the bare URL `P` and paths that go on without
# `/` too. The row sits on the later line and names each class's first line
# of the other form (every distinct one, slash_pair_lead()); it is reported
# only when, for every crawler class its group names, the line is the first
# of its type and value and the other form sits on an earlier line. Groups
# merge on the whole User-agent value, with Bing's B2 suffix merge
# (validation_whole_value_keys(): `bingbot/2.0` merges with `bingbot`), so a
# pair that only Google's cut merge forms gets no row (its user_agent_cut
# rows cover it).
# Later lines cannot undo a pair, so a cut body is checked too. Candidates
# are read in line order, one (candidate, class) row each, while the rows
# fit `budget` (slash_budget()); later ones get no row: their other form
# sits on an earlier line, so every line read has what it needs. Returns a
# data frame of `line`, `type` and `message`, in line order; when the
# budget cut candidates, its "stopped" attribute holds slash_stop()'s counts.
slash_pair_diagnostics <- function(groups, budget = NULL) {
  groups <- slash_groups(groups)
  rules <- groups$rules
  at <- slash_candidates(rules)
  if (length(at) == 0L) {
    return(slash_rows(character()))
  }
  if (is.null(budget)) {
    budget <- slash_budget(rules, at)
  }
  expand <- validation_token_expander(
    groups, validation_whole_value_keys(groups$agents)
  )
  read <- slash_within(slash_class_counts(expand, rules$group[at]), budget)
  stop <- slash_stop(rules, at, sum(read))
  at <- at[read]
  rows <- expand(rules$group[at])
  o <- rows$owner
  line <- rules$line[at]
  key <- paste(rows$class, rules$type[at][o], rules$value[at][o], sep = "\n")
  other <- line[o][match(paste(rows$class, rules$type[at][o],
                               slash_partner(rules$value[at])[o],
                               sep = "\n"), key)]
  ok <- slash_first(rules, at, rows) & !is.na(other) & other < line[o]
  hit <- sort(slash_every(o, ok))
  # Each class names its own first line of the other form; where classes
  # differ, every such line is named, so the claim holds for each crawler.
  earlier <- split(other[o %in% hit], o[o %in% hit])
  at <- at[hit]
  lead <- vapply(seq_along(at), function(i) {
    slash_pair_lead(rules$type[[at[[i]]]], sort(unique(earlier[[i]])))
  }, "")
  found <- slash_rows(
    rules$type[at],
    line = rules$line[at],
    message = paste0(
      slash_pair_message(rules$value[at], lead),
      slash_crawler_note(groups$agents, rules$group[at])
    )
  )
  attr(found, "stopped") <- stop
  found
}

slash_rows <- function(type, line = integer(), message = character(),
                       directive = type) {
  data.frame(line = line, type = type, message = message,
             directive = directive, stringsAsFactors = FALSE)
}

# The two forms of each value as the messages show them: `bare` is `P`
# elided as query_parameter_cap() elides past 40 bytes, and `slash` is the
# same text with the `/` after it, so the two stay apart however long `P`
# is.
slash_shown <- function(value) {
  bare <- ifelse(endsWith(value, "/"), slash_partner(value), value)
  bare <- query_parameter_cap(bare, 40L)
  list(bare = bare, slash = paste0(bare, "/"))
}

# The opening of a pair row: "The Disallow on line 2 has" for one earlier
# line, "The Disallows on lines 2, 5 and 8 have" for more, five lines at
# most, then a count.
slash_pair_lead <- function(type, lines, cap = 5L) {
  noun <- if (type == "allow") "Allow" else "Disallow"
  if (length(lines) == 1L) {
    return(sprintf("The %s on line %d has", noun, lines))
  }
  shown <- utils::head(lines, cap)
  sprintf("The %ss on lines %s have", noun,
          joined_and(as.character(shown), length(lines) - length(shown)))
}

# The pair row's text: what each form matches, calling neither redundant.
slash_pair_message <- function(value, lead) {
  shown <- slash_shown(value)
  slash <- endsWith(value, "/")
  this <- ifelse(slash, shown$slash, shown$bare)
  other <- ifelse(slash, shown$bare, shown$slash)
  sprintf(paste0(
    "%s '%s' and this one '%s': '%s' also matches every path '%s' matches, ",
    "and also '%s' itself and the paths that go on from it without a '/' ",
    "(RFC 9309 section 2.2.2)."
  ), lead, other, this, shown$bare, shown$slash, shown$bare)
}

# " This holds for every crawler the group names: ..." for a group naming
# more than one crawler (its written values, five at most, then a count),
# else "". Built once per group: the names come from one split. `claude`,
# a logical per `group`, marks the groups naming Claude-User where the
# finding does not hold for it (slash_claude_named()): their note excepts it
# and does not list it (ROBO-sixcrrvz).
slash_crawler_note <- function(agents, group,
                               claude = logical(length(group))) {
  # A line whose token runs on into a hidden directive key names no crawler
  # anyone meant, and one hiding a spaced key is named by its token
  # (ROBO-bkzqgvai).
  named <- (agents$global | nzchar(agents$uncut)) & !agents$misnamed
  # One name per crawler: values the whole-value merge reads as one class
  # key (`Googlebot`, `googlebot`) count once, as first written.
  id <- paste(agents$group, ifelse(agents$global, "*", agents$uncut),
              sep = "\n")
  named <- named & !duplicated(id)
  by_group <- split(which(named), agents$group[named])
  wanted <- unique(group)
  excepted <- wanted %in% group[claude]
  note <- vapply(seq_along(wanted), function(i) {
    at <- by_group[[as.character(wanted[[i]])]]
    at <- at[!duplicated(agents$crawler[at])]
    if (length(at) < 2L) {
      return("")
    }
    if (excepted[[i]]) {
      at <- at[agents$key[at] != "claude-user"]
      # Every name was a spelling of Claude-User (`Claude-User/1.0`).
      if (length(at) == 0L) {
        return("")
      }
    }
    names <- agents$crawler[at]
    shown <- sprintf("'%s'", ai_training_name(utils::head(names, 5L)))
    sprintf(" This holds for every crawler the group names%s: %s.",
            if (excepted[[i]]) " except Claude-User" else "",
            joined_and(shown, length(names) - length(shown)))
  }, "")
  note[match(group, wanted)]
}

# A literal rule `P/` whose crawlers get a different decision for the bare
# URL `P` than for the slash URL `P/` (ROBO-roypaoox). A candidate must
# decide `P/` itself in each class, which only the first line of its type
# and value does (the matcher keeps the first of equal rules, and an Allow
# wins a tie), so a repeat is no candidate. The direction follows the
# candidate's type: an Allow opens `P/` while `P`
# stays disallowed (one row on the Allow line), a Disallow blocks `P/` while
# `P` stays allowed (one row per set of crawler classes, anchored on the
# first User-agent line of the group holding the earliest listed rule, five
# rules at most, then a count). Every rule of a class takes part in the
# decisions, which are Google's matcher's (witness_pair_readings(), with
# `P` the short path and `P/` the long one the candidate decides). A row is
# reported only where every class the group names, merged on the whole
# User-agent value and on Google's token, gives the same decisions and the
# same deciding lines; the two merges coincide when no value is cut, and
# then one reading is made. A cut body is not checked: a later Allow could
# change a decision. The readings share `budget` (slash_budget()): each
# reads candidates in line order while its (candidate, class) rows and
# witness body lines fit what is left, and a candidate past it gets no row.
# Returns slash_rows() with a `directive` column; when the budget cut
# candidates, its "stopped" attribute holds slash_stop()'s counts.
slash_split_diagnostics <- function(groups, written = NULL, budget = NULL,
                                    claude_user = TRUE) {
  groups <- slash_groups(groups)
  rules <- groups$rules
  at <- slash_candidates(rules)
  at <- at[endsWith(rules$value[at], "/")]
  if (length(at) == 0L) {
    return(slash_rows(character()))
  }
  if (is.null(budget)) {
    budget <- slash_budget(rules, at)
  }
  value <- rules$value[at]
  read <- witness_pair_readings(groups, at, slash_partner(value), value,
                                "long", written, budget)
  found <- !is.na(read$line)
  out <- slash_claude_user(groups,
                           slash_split_rows(groups, at[found],
                                            read$line[found],
                                            claude_user = claude_user),
                           claude_user = claude_user)
  attr(out, "stopped") <- slash_stop(rules, at, read$checked)
  out
}

# Whether Claude-User reads `bytes` as the validator's checks do: only when
# they are valid UTF-8 (a NUL included). The `claude` reader reads each
# invalid sequence as U+FFFD first (reader_body_v1(), ROBO-gjhhpmaf), which
# can lose a line or change a rule for it, so on such a body the statements
# about Claude-User are left out: its wildcard inheritance rows,
# query_slash_encoded, the Claude-User sentence of rule_slash_split, and
# the user_agent_repeated_group and user_agent_duplicate_in_group rows on
# a line naming it.
# Every other crawler's statements read the bytes, as before.
claude_reads_bytes <- function(bytes) {
  utf8_body_valid_v1(bytes)
}

# Which of the Disallows `at` apply to Claude-User (ROBO-frmysrfv), on
# Google's reading of the User-agent lines, as the `claude` reader reads
# them: those of a group naming it when any group does, else those of a `*`
# group (`claude / group_selection`).
slash_claude_applies <- function(groups, at) {
  agents <- groups$agents
  named <- agents$key == "claude-user" & !agents$misnamed
  group <- groups$rules$group[at]
  if (any(named)) {
    group %in% agents$group[named]
  } else {
    group %in% groups$groups$group[groups$groups$global]
  }
}

# Which of `group` name Claude-User. rule_slash_split does not hold for it,
# as it checks `P/` as `P` (`claude / strip_trailing_slash`).
slash_claude_named <- function(groups, group) {
  agents <- groups$agents
  group %in% agents$group[agents$key == "claude-user" & !agents$misnamed]
}

# The Claude-User sentence of rule_slash_split (ROBO-frmysrfv, §8 O3 of
# design/ai-reader-validation-rules.md): Claude-User strips a trailing `/`
# from a non-root path before matching (`claude / strip_trailing_slash`,
# observed 2026-11-26), so it checks `P/` as `P`, which a Disallow `P/`
# does not match. The sentence goes once per file on the row listing the
# first such Disallow that applies to Claude-User
# (slash_claude_applies()), with a count of the others; that row is a
# warning where a group names Claude-User, info where Claude-User gets the
# rule through `*`. `found` is slash_split_rows()'s frame, whose
# `mark_line` and `mark_count` columns it drops; it gains `severity`.
# `claude_user = FALSE` (a body that is not valid UTF-8,
# claude_reads_bytes()) gives no sentence, so every row stays info.
slash_claude_user <- function(groups, found, claude_user = TRUE) {
  found$severity <- rep("info", nrow(found))
  marked <- if (claude_user) which(!is.na(found$mark_line)) else integer()
  if (length(marked) > 0L) {
    k <- marked[[which.min(found$mark_line[marked])]]
    line <- found$mark_line[[k]]
    shown <- slash_shown(groups$rules$value[match(line, groups$rules$line)])
    others <- sum(found$mark_count) - 1L
    named <- any(groups$agents$key == "claude-user" &
                   !groups$agents$misnamed)
    found$message[[k]] <- paste0(
      found$message[[k]],
      if (named) {
        " This group names Claude-User, Anthropic's fetcher, which"
      } else {
        paste0(" Claude-User, Anthropic's fetcher, gets this rule through ",
               "`User-agent: *` and")
      },
      sprintf(paste0(
        " strips a trailing '/' from a path before matching (observed ",
        "2026-11-26): it checks '%s' as '%s', which the Disallow on line %d ",
        "does not match, so Claude-User may fetch '%s'."
      ), shown$slash, shown$bare, line, shown$slash),
      if (others == 1L) {
        " It reads 1 other Disallow line of this file the same way."
      } else if (others > 1L) {
        sprintf(" It reads %d other Disallow lines of this file the same way.",
                others)
      }
    )
    if (named) {
      found$severity[[k]] <- "warning"
    }
  }
  found$mark_line <- NULL
  found$mark_count <- NULL
  found
}

# witness_pair_reading() on the whole-value merge (`agents$uncut`) and, when
# some value is cut, on Google's key too, the readings sharing `budget`.
# Returns list(line, ok, checked, spent): `ok` where every reading's `ok`
# holds, `line` where every reading names the same line (NA otherwise),
# `checked` the leading candidates every reading read, and `spent` the work
# done. `differ` and `group` as witness_pair_reading() takes them. With
# `share`, Google's merge rereads only where it differs
# (witness_pair_shared(), the budget split as `split`); with `by_google`
# too (the reopen check's only), `ok` and `line` there are Google's
# reading's, and the result gains `whole`, the whole-value reading's
# list(ok, line).
witness_pair_readings <- function(groups, at, short, long, decides,
                                  written = NULL, budget = Inf,
                                  differ = TRUE, group = NULL,
                                  share = FALSE, split = "count",
                                  by_google = FALSE) {
  agents <- groups$agents
  keys <- list(agents$uncut)
  if (!all(agents$uncut == agents$key)) {
    if (share) {
      return(witness_pair_shared(groups, at, short, long, decides, written,
                                 budget, differ, group, split, by_google))
    }
    keys <- c(keys, list(agents$key))
  }
  line <- NULL
  ok <- rep(TRUE, length(at))
  checked <- length(at)
  spent <- 0
  for (key in keys) {
    read <- witness_pair_reading(groups, at, key, short, long, decides,
                                 written, budget - spent, differ, group)
    spent <- spent + read$spent
    ok <- ok & read$ok
    if (is.null(line)) {
      line <- read$line
    } else {
      agree <- !is.na(line) & !is.na(read$line) & line == read$line
      line[!agree] <- NA_integer_
    }
    # A candidate is checked when every reading read it.
    checked <- min(checked, read$read)
  }
  list(line = line, ok = ok, checked = checked, spent = spent)
}

# witness_pair_readings() when some value is cut, Google's merge reading
# only the candidates whose group's crawler classes differ between the two
# merges (merge_differs()): elsewhere each class holds the same groups on
# both, so the bodies and decisions are the same, and the whole-value
# reading stands for both. The whole-value reading gets the share of
# `budget` its candidates make of all the candidates both read (`split`
# "count"), or its planned work of both merges' (`split` "cost",
# slash_read_plan(); the reopen check's, ROBO-hrlvneaw), and Google's
# what it leaves, so neither merge starves the other. Where the merges
# differ, a candidate holds when both readings hold, and its line is the
# one both name. With `by_google` (the reopen check's only, ROBO-vuippbam),
# Google's merge decides: there `ok` and `line` are Google's reading's,
# whatever the whole-value reading says, and the result gains `whole`, the
# whole-value reading's list(ok, line) for every candidate.
witness_pair_shared <- function(groups, at, short, long, decides, written,
                                budget, differ, group, split = "count",
                                by_google = FALSE) {
  if (is.null(group)) {
    group <- groups$rules$group[at]
  }
  n <- length(at)
  redo <- which(merge_differs(groups, group))
  share <- if (n == 0L) {
    budget
  } else if (split == "cost") {
    budget * witness_pair_cost_share(groups, group, redo)
  } else {
    budget * n / (n + length(redo))
  }
  whole <- witness_pair_reading(groups, at, groups$agents$uncut, short, long,
                                decides, written, share, differ, group)
  out <- list(line = whole$line, ok = whole$ok, checked = whole$read,
              spent = whole$spent)
  if (by_google) {
    out$whole <- list(ok = whole$ok, line = whole$line)
  }
  redo <- redo[redo <= whole$read]
  if (length(redo) == 0L) {
    return(out)
  }
  google <- witness_pair_reading(groups, at[redo], groups$agents$key,
                                 short[redo], long[redo], decides, written,
                                 budget - whole$spent, differ, group[redo])
  out$spent <- out$spent + google$spent
  if (by_google) {
    out$ok[redo] <- google$ok
    out$line[redo] <- google$line
  } else {
    out$ok[redo] <- out$ok[redo] & google$ok
    line <- out$line[redo]
    line[is.na(google$line) | is.na(line) | line != google$line] <-
      NA_integer_
    out$line[redo] <- line
  }
  if (google$read < length(redo)) {
    out$checked <- min(out$checked, redo[[google$read + 1L]] - 1L)
  }
  out
}

# The whole-value reading's share of witness_pair_shared()'s budget by
# planned work: its (candidate, class) rows and class rules for every
# candidate (groups `group`), over those and Google's for the candidates
# `redo` (slash_read_plan()'s `total`, counted from the (group, class)
# pairs, nothing built). 1 when neither plans any work.
witness_pair_cost_share <- function(groups, group, redo) {
  live <- groups$rules$group[!groups$rules$empty]
  plan <- function(key, cand) {
    slash_read_plan(validation_token_expander(groups, key), cand, live,
                    0)$total
  }
  whole <- plan(groups$agents$uncut, group)
  google <- plan(groups$agents$key, group[redo])
  if (whole + google == 0) 1 else whole / (whole + google)
}

# For each of the groups `group`, whether its crawler classes hold other
# groups on the whole-value merge (`agents$uncut`) than on Google's
# (`agents$key`), classes built as validation_token_expander() builds them.
# Counted from the (group, class) pairs, linear in the User-agent lines.
merge_differs <- function(groups, group) {
  agents <- groups$agents
  signatures <- function(key) {
    token <- ifelse(agents$global, "*", key)
    keep <- nzchar(token)
    owner <- agents$group[keep]
    token <- token[keep]
    signature <- vapply(split(owner, token), function(g) {
      paste(unique(g), collapse = " ")
    }, "")
    list(group = owner, signature = unname(signature[token]))
  }
  whole <- signatures(agents$uncut)
  google <- signatures(agents$key)
  known <- unique(c(whole$signature, google$signature))
  classes <- function(s) {
    id <- match(s$signature, known)
    vapply(split(id, s$group), function(x) {
      paste(sort(unique(x)), collapse = " ")
    }, "")
  }
  id <- as.character(group)
  a <- classes(whole)[id]
  b <- classes(google)[id]
  unname(xor(is.na(a), is.na(b)) | (!is.na(a) & !is.na(b) & a != b))
}

# Two paths per candidate in `at` (indexes of `groups$rules`): `short`, a
# prefix of `long`, and the one named by `decides` ("short" or "long") the
# candidate must decide ("none": no line, witness_pair_verdict()). A
# (candidate, class) row is `ok` when the candidate
# is the line that decides that path and the other path gets the other
# decision, or, with `differ = FALSE`, the same decision. Returns
# list(ok, line, spent, read): `ok`, per candidate, where every class the
# group names (validation_token_expander() on `key`) is ok; `line`, where
# they are and also agree on the file line that decides the other path
# (0 when no rule matches it), that line, NA otherwise;
# `spent` the work done, and `read` how many leading candidates were read
# whole. Each row is read under a body of the class's rules that can match
# `long` (slash_split_bodies()): a rule that matches `short` can match
# `long` too once the filter drops its final `$`, so every other rule
# matches neither path, and rules keep file order, so ties resolve as in
# the whole group. One batch call reads every row. Candidates are read in
# line order while their rows and the rules of their classes
# (slash_read_plan()), then their body lines, fit `budget`; the rest stay
# NA and not ok. `group`, when given, names each candidate's group to read
# the classes of in place of its own: the removal read of
# allow_reopens_diagnostics() reads a Disallow under its Allow's crawlers.
witness_pair_reading <- function(groups, at, key, short, long, decides,
                                 written = NULL, budget = Inf,
                                 differ = TRUE, group = NULL) {
  rules <- groups$rules
  if (is.null(group)) {
    group <- rules$group[at]
  }
  expand <- validation_token_expander(groups, key)
  unread <- list(ok = rep(FALSE, length(at)),
                 line = rep(NA_integer_, length(at)))
  # An empty rule decides nothing; left in, Google's matcher could name its
  # line for a URL no other rule matches, with the same decision.
  live <- which(!rules$empty)
  plan <- slash_read_plan(expand, group, rules$group[live], budget)
  spent <- plan$spent
  rows <- expand(group[seq_len(plan$n)])
  if (length(rows$owner) == 0L) {
    return(c(unread, list(spent = spent, read = plan$n)))
  }
  held <- list(rule = live[plan$held$owner], class = plan$held$class)
  body <- slash_split_bodies(rules, held, long[rows$owner], rows$class,
                             written, rows$owner, budget - spent)
  spent <- spent + body$spent
  kept <- seq_len(body$rows)
  # Whole candidates only: all of the plan's, or those up to the last owner
  # kept (candidates before the first owner name no class).
  read_n <- if (body$rows == length(rows$owner)) {
    plan$n
  } else if (body$rows == 0L) {
    rows$owner[[1L]] - 1L
  } else {
    rows$owner[[body$rows]]
  }
  if (length(kept) == 0L) {
    return(c(unread, list(spent = spent, read = read_n)))
  }
  o <- rows$owner[kept]
  paths <- c(rbind(short[o], long[o]))
  read <- wildcard_witness_decide(body$bodies, rep(seq_along(o), each = 2L),
                                  paths)
  c(witness_pair_verdict(unread, read, body, rules$line, rules$line[at], o,
                         decides, differ),
    list(spent = spent, read = read_n))
}

# The `ok` and `line` of witness_pair_reading() from `read`, the batch's
# decisions on the (short, long) path pairs of rows `o` (their candidates,
# whose file lines are `cand_line`), and `body`, the witness bodies
# (`line` the file line of each rule). `differ`: whether the two paths
# must get different decisions (TRUE) or the same one (FALSE). With
# `decides = "none"`, no line need decide: a row is `ok` when both paths
# come out allowed, and `line` stays NA.
witness_pair_verdict <- function(out, read, body, line, cand_line, o,
                                 decides, differ = TRUE) {
  first <- seq(1L, 2L * length(o), by = 2L)
  if (decides == "none") {
    ok <- read$allowed[first] & read$allowed[first + 1L]
    out$ok[slash_every(o, ok)] <- TRUE
    return(out)
  }
  file_line <- function(k) {
    j <- read$line[k]
    found <- integer(length(j))
    hit <- j > 1L
    found[hit] <- line[body$rule[body$start[(k[hit] + 1L) %/% 2L] +
                                   j[hit] - 2L]]
    found
  }
  own <- if (decides == "long") first + 1L else first
  other <- if (decides == "long") first else first + 1L
  other_line <- file_line(other)
  ok <- file_line(own) == cand_line[o] &
    (read$allowed[first] != read$allowed[first + 1L]) == differ
  every <- slash_every(o, ok)
  out$ok[every] <- TRUE
  same <- tapply(other_line, o, function(x) all(x == x[[1L]]))
  hit <- intersect(every, as.integer(names(same)[same]))
  out$line[hit] <- other_line[match(hit, o)]
  out
}

# How many candidates (their groups `cand_group`, in line order) one
# reading takes within `budget`, as list(n, spent, total, held), `total`
# what every candidate would cost (at `budget` 0, nothing is built). A
# candidate costs its (candidate, class) rows, and a class costs, once, the
# live rules
# (their groups `live_group`) it holds, when the first candidate that needs
# it is taken: a group naming many crawlers repeats its rules in each of
# their classes. `held` gives the (rule, class) pairs of the classes taken,
# `owner` indexing `live_group`. Every count comes from the (group, class)
# pairs, which grow with the User-agent lines, not with their product with
# the rules.
slash_read_plan <- function(expand, cand_group, live_group, budget) {
  wanted <- unique(c(cand_group, live_group))
  pairs <- expand(wanted)
  per <- tabulate(pairs$owner, length(wanted))[match(cand_group, wanted)]
  rule_n <- tabulate(match(live_group, wanted), length(wanted))
  first <- match(wanted, cand_group)
  first[is.na(first)] <- Inf
  class_first <- tapply(first[pairs$owner], pairs$class, min)
  pair_first <- class_first[as.character(pairs$class)]
  joins <- pair_first <= length(cand_group)
  held_at <- numeric(length(cand_group))
  if (any(joins)) {
    sums <- rowsum(rule_n[pairs$owner][joins], pair_first[joins])
    held_at[as.integer(rownames(sums))] <- sums[, 1L]
  }
  cost <- cumsum(per) + cumsum(held_at)
  n <- sum(cost <= budget)
  # A perf filter only: a class no candidate taken needs is never read.
  taken <- pair_first <= n
  by_group <- split(pairs$class[taken],
                    factor(pairs$owner[taken], seq_along(wanted)))
  classes <- by_group[match(live_group, wanted)]
  list(n = n, spent = if (n == 0L) 0 else cost[[n]],
       total = if (length(cost) == 0L) 0 else cost[[length(cost)]],
       held = list(owner = rep(seq_along(live_group), lengths(classes)),
                   class = unlist(classes, use.names = FALSE)))
}

# The witness bodies of witness_pair_reading(), one per row (`paths` the
# longer path of each pair, such as the slash URL `P/`, `class` the rows'
# classes, `held` the (rule, class) pairs a
# body may draw on, `rule` indexing `rules`): `bodies`, and `rule` (indexes
# of `rules`, row after row in file order) with `start`, each row's first
# position in `rule`. A rule joins a row's body when it can match `P/` (and
# so `P`, a prefix of it): its pattern (slash_rule_parts()) must start with
# its literal head and hold each later literal fragment. A rule with no
# later fragment is found by its head (slash_head_hits()), one with one
# through its longest later fragment (slash_fragment_hits()). Both keep a
# superset of the rules that match, so the decisions are the whole group's.
# A row's own rule is always in its body. Rows are kept in order, whole
# owners (`owner`, the rows' candidates) at a time, while their body lines
# fit `budget` (slash_rows_within()); `rows` counts the rows kept and
# `spent` their body lines. Without the budget the body lines could grow
# with rules times candidates: rules sharing a prefix or a fragment's first
# bytes with every candidate (ROBO-dbvmxcfw). The rest of the work is linear
# in `held` and in the bytes of the paths.
slash_split_bodies <- function(rules, held, paths, class, written = NULL,
                               owner = seq_along(paths), budget = Inf) {
  rule <- held$rule
  part <- slash_rule_parts(rules$type[rule], rules$value[rule])
  head <- part$head
  frag <- part$frag
  wide <- nzchar(frag)
  near <- slash_head_hits(rule[!wide], held$class[!wide], head[!wide],
                          paths, class)
  far <- slash_fragment_hits(rule[wide], held$class[wide], head[wide],
                             frag[wide], paths, class)
  within <- slash_rows_within(near, far, owner, budget)
  if (within$rows == 0L) {
    return(list(bodies = character(), rule = integer(), start = integer(),
                rows = 0L, spent = within$spent))
  }
  pairs <- slash_pairs_upto(near, far, paths, within$rows)
  row <- pairs$row
  rule <- pairs$rule
  order_by <- order(row, rule)
  row <- row[order_by]
  rule <- rule[order_by]
  # The rule line as written (`written`, slash_written_rules()): its key and
  # value bytes with no space after the colon, so a witness line is never
  # longer than the line it copies and a rule written at Google's line
  # buffer stays whole. Without it, `Allow` or `Disallow` and the canonical
  # value.
  line <- if (is.null(written)) {
    paste0(ifelse(rules$type[rule] == "allow", "Allow", "Disallow"), ":",
           rules$value[rule])
  } else {
    written[rule]
  }
  # A row may hold no rule (the removal read of rule_render_resource_blocked
  # leaves out its own), so no rule gives no line.
  text <- if (length(rule) == 0L) character() else paste0(line, "\n")
  kept <- seq_len(within$rows)
  bodies <- vapply(split(text, factor(row, kept)), function(x) {
    paste0("User-agent: witness\n", paste(x, collapse = ""))
  }, "", USE.NAMES = FALSE)
  list(bodies = bodies, rule = rule, start = match(kept, row),
       rows = within$rows, spent = within$spent)
}

# How many leading rows slash_split_bodies() keeps: all of them when their
# body lines fit `budget`, else the most whole owners (rows are in owner
# order) that fit, found by halving. A row's lines are its head hits'
# rules and the fragment postings up to it, counted without building them.
slash_rows_within <- function(near, far, owner, budget) {
  n <- length(owner)
  per_row <- numeric(n)
  if (length(near$row) > 0L) {
    sums <- rowsum(lengths(near$found), near$row)
    per_row[as.integer(rownames(sums))] <- sums[, 1L]
  }
  cum <- c(0, cumsum(per_row))
  far_upto <- slash_postings_upto(far)
  cost <- function(e) {
    cum[[e + 1L]] + far_upto(e)
  }
  if (cost(n) <= budget) {
    return(list(rows = n, spent = cost(n)))
  }
  ends <- which(c(owner[-1L] != owner[-n], TRUE))
  lo <- 0L
  hi <- length(ends)
  while (lo < hi) {
    mid <- (lo + hi + 1L) %/% 2L
    if (cost(ends[[mid]]) <= budget) lo <- mid else hi <- mid - 1L
  }
  e <- if (lo == 0L) 0L else ends[[lo]]
  list(rows = e, spent = cost(e))
}

# findInterval() without its checks, for a sorted `vec` and no NA in either:
# they read all of `vec` on every call (an integer `vec` is still copied to
# double). R before 4.5.0 has no arguments to turn them off, and the declared
# floor is 4.1, so there the checks run and the answer is the same. do.call(),
# because the byte compiler and R CMD check on an older R reject a call that
# names them.
find_sorted_interval <- function(x, vec) {
  unchecked <- list(checkSorted = FALSE, checkNA = FALSE)
  known <- names(unchecked) %in% names(formals(findInterval))
  do.call(findInterval, c(list(x, vec), unchecked[known]))
}

# For the fragment hits `far`, a function of a row `e`: how many of all the
# rules' postings are rows up to `e`. Rules sharing a (class, gram) share
# its posting, which is counted once and weighted by those rules: the
# setup is linear in the distinct postings, and each call is one search,
# not one per rule, so the halving in slash_rows_within() never costs the
# rules times their postings.
slash_postings_upto <- function(far) {
  id <- far$id[!is.na(far$id)]
  if (length(id) == 0L) {
    return(function(e) 0)
  }
  weight <- tabulate(id, length(far$index))
  used <- which(weight > 0L)
  rows <- unlist(far$index[used], use.names = FALSE)
  each <- rep(as.numeric(weight[used]), lengths(far$index[used]))
  o <- order(rows)
  rows <- rows[o]
  total <- c(0, cumsum(each[o]))
  function(e) {
    total[[find_sorted_interval(e, rows) + 1L]]
  }
}

# How many rows of each rule's posting in `far` are up to `last`, found
# once per distinct posting (slash_postings_upto()).
slash_posting_lengths <- function(far, last) {
  lens <- integer(length(far$found))
  hit <- !is.na(far$id)
  if (!any(hit)) {
    return(lens)
  }
  used <- unique(far$id[hit])
  upto <- vapply(far$index[used], function(p) {
    find_sorted_interval(last, p)
  }, 0L)
  lens[hit] <- upto[match(far$id[hit], used)]
  lens
}

# The (row, rule) pairs of slash_split_bodies() for rows up to `last`: the
# head hits, and the fragment postings cut at `last`, kept where the path
# starts with the rule's head.
slash_pairs_upto <- function(near, far, paths, last) {
  k <- near$row <= last
  near_row <- rep(near$row[k], lengths(near$found[k]))
  near_rule <- unlist(near$found[k], use.names = FALSE)
  lens <- slash_posting_lengths(far, last)
  far_row <- unlist(Map(function(p, l) p[seq_len(l)], far$found, lens),
                    use.names = FALSE)
  far_row <- as.integer(far_row)
  far_rule <- rep(far$rule, lens)
  # A perf filter only: a rule whose head the path does not start with
  # cannot match it, so keeping it would change no decision.
  keep <- startsWith(paths[far_row], rep(far$head, lens))
  list(row = c(near_row, far_row[keep]), rule = c(near_rule, far_rule[keep]))
}

# Each rule's pattern as Google's matcher reads it against a candidate path,
# split for slash_split_bodies(): `head`, the literal bytes before the first
# `*`, and `frag`, the longest literal run after it ("" when none). An
# Allow ending in `/index.htm...` is cut after its last `/`, which Google's
# matcher also reads as that path with `$`; only a final `$` anchors. A `$`
# elsewhere, a `?` and a `%` are literal bytes to Google's matcher, which
# compares the path and query byte by byte, so a head or fragment holding
# one is kept only for a path that holds it too.
slash_rule_parts <- function(type, value) {
  pattern <- value
  index <- type == "allow" & grepl("/index[.]htm[^/]*$", value, useBytes = TRUE)
  pattern[index] <- sub("index[.]htm[^/]*$", "", value[index], useBytes = TRUE)
  pattern <- sub("[$]$", "", pattern, useBytes = TRUE)
  star <- regexpr("*", pattern, fixed = TRUE, useBytes = TRUE)
  wild <- star > 0L
  head <- pattern
  frag <- character(length(pattern))
  head[wild] <- substr(pattern[wild], 1L, star[wild] - 1L)
  rest <- strsplit(substring(pattern[wild], star[wild] + 1L), "*",
                   fixed = TRUE, useBytes = TRUE)
  frag[wild] <- vapply(rest, function(f) {
    if (length(f) == 0L) "" else f[[which.max(nchar(f, "bytes"))]]
  }, "")
  list(head = head, frag = frag)
}

# Where rules with no later fragment can match, unbuilt: `row`, a row
# whose path starts with some rule's head in the rule's class, and
# `found`, those rules, one vector per entry of `row`. Heads are looked up
# at their distinct lengths only, so a long path costs its length, not its
# length squared.
slash_head_hits <- function(rule, rule_class, head, paths, class) {
  if (length(rule) == 0L) {
    return(list(row = integer(), found = list()))
  }
  key <- paste(rule_class, head, sep = "\n")
  by_key <- split(rule, factor(key, unique(key)))
  sizes <- sort(unique(nchar(head, "bytes")))
  # A perf filter only: a head longer than the path is no prefix of it, so
  # looking it up too would find nothing.
  n <- findInterval(nchar(paths, "bytes"), sizes)
  row <- rep(seq_along(paths), n)
  size <- sizes[sequence(n)]
  hit <- match(paste(class[row], substr(paths[row], 1L, size), sep = "\n"),
               names(by_key))
  list(row = row[!is.na(hit)], found = unname(by_key[hit[!is.na(hit)]]))
}

# Where rules with a later fragment can match, unbuilt: for each rule, in
# `found`, the rows (ascending) whose path, in the rule's class, holds the
# fragment's first three bytes (slash_gram_index()); with `rule` and `head`,
# and, for counting, `index`, the distinct postings, and `id`, each rule's
# place in it (NA for none).
slash_fragment_hits <- function(rule, rule_class, head, frag, paths, class) {
  if (length(rule) == 0L) {
    return(list(found = list(), rule = integer(), head = character(),
                index = list(), id = integer()))
  }
  gram <- substr(frag, 1L, 3L)
  index <- slash_gram_index(paths, class, sort(unique(nchar(gram, "bytes"))))
  id <- match(paste(rule_class, gram, sep = "\n"), names(index))
  found <- index[id]
  found[lengths(found) == 0L] <- list(integer())
  list(found = unname(found), rule = rule, head = head,
       index = unname(index), id = id)
}

# The rows of each (class, run of `sizes` bytes) the paths hold, as a list
# named by "class\nrun"; a row is listed once per run. The runs number at
# most three per byte of each path.
slash_gram_index <- function(paths, class, sizes) {
  parts <- lapply(sizes, function(g) {
    k <- pmax(nchar(paths, "bytes") - g + 1L, 0L)
    row <- rep(seq_along(paths), k)
    start <- sequence(k)
    list(row = row, key = paste(class[row],
                                substr(paths[row], start, start + g - 1L),
                                sep = "\n"))
  })
  row <- unlist(lapply(parts, `[[`, "row"), use.names = FALSE)
  key <- unlist(lapply(parts, `[[`, "key"), use.names = FALSE)
  # A perf filter only: a run a path holds twice would list the row twice,
  # and the duplicate witness line would change no decision.
  keep <- !duplicated(paste(row, key, sep = "\n"))
  split(row[keep], factor(key[keep], unique(key[keep])))
}

# The split rows: one per Allow (the bare URL stays disallowed by
# `bare_line`), and one per set of crawler classes (whole-value merge) for
# the Disallows (the bare URL stays allowed), in line order. An Allow in a
# group naming Claude-User opens nothing for it (slash_claude_named()), and
# its row says so unless `claude_user` is FALSE (claude_reads_bytes()); the
# Disallows get slash_claude_user()'s sentence.
slash_split_rows <- function(groups, at, bare_line, claude_user = TRUE) {
  rules <- groups$rules
  allow <- rules$type[at] == "allow"
  opened <- at[allow]
  shown <- slash_shown(rules$value[opened])
  claude <- slash_claude_named(groups, rules$group[opened])
  stripped <- sprintf(paste0(
    " Claude-User, Anthropic's fetcher, strips a trailing '/' from a path ",
    "before matching (observed 2026-11-26): it checks '%s' as '%s', so ",
    "this Allow does not open '%s' for it."
  ), shown$slash, shown$bare, shown$slash)
  stripped[!(claude & claude_user)] <- ""
  blocked <- slash_rows(
    rules$type[opened], rules$line[opened],
    paste0(
      sprintf(paste0(
        "This Allow opens the URL '%s', but '%s' stays disallowed by line ",
        "%d.%s"
      ), shown$slash, shown$bare, bare_line[allow], slash_redirect()),
      slash_crawler_note(groups$agents, rules$group[opened], claude),
      stripped
    )
  )
  # Each row's first Disallow that applies to Claude-User, and their count,
  # for slash_claude_user() (ROBO-frmysrfv).
  blocked$mark_line <- rep(NA_integer_, nrow(blocked))
  blocked$mark_count <- integer(nrow(blocked))
  found <- rbind(blocked, slash_open_rows(
    groups, at[!allow], mark = slash_claude_applies(groups, at[!allow])
  ))
  found <- found[order(found$line), , drop = FALSE]
  rownames(found) <- NULL
  found
}

slash_redirect <- function() {
  paste0(" A server redirect between the two URLs changes what a crawler ",
         "reaches.")
}

# One row per set of crawler classes for Disallows `at` that block `P/` and
# leave `P` allowed, on the first User-agent line of the group holding the
# earliest one. `message` builds each row's text from the set's values and
# lines (rule_end_anchor_query passes its own). With `mark`, a logical per
# `at`, the rows gain `mark_line`, the line of each set's first marked
# Disallow (NA for none), and `mark_count`, how many are marked.
slash_open_rows <- function(groups, at, cap = 5L,
                            message = slash_open_message, mark = NULL) {
  rules <- groups$rules
  if (length(at) == 0L) {
    out <- slash_rows(character())
    if (!is.null(mark)) {
      out$mark_line <- integer()
      out$mark_count <- integer()
    }
    return(out)
  }
  group <- rules$group[at]
  signature <- slash_open_sets(groups, group)
  sets <- split(seq_along(at), factor(signature, unique(signature)))
  first <- vapply(sets, `[[`, 0L, 1L)
  # The group's first User-agent line the check reads (slash_groups() may
  # have left out a policy-token line before it); agents are in file order.
  anchor <- groups$agents$line[match(group[first], groups$agents$group)]
  text <- vapply(sets, function(k) {
    message(rules$value[at[k]], rules$line[at[k]], cap)
  }, "", USE.NAMES = FALSE)
  out <- slash_rows(
    rep("disallow", length(sets)), anchor,
    paste0(text, slash_crawler_note(
      groups$agents, group[first],
      !is.null(mark) & slash_claude_named(groups, group[first])
    )),
    directive = "user-agent"
  )
  if (!is.null(mark)) {
    out$mark_line <- vapply(sets, function(k) {
      hit <- k[mark[k]]
      if (length(hit) == 0L) NA_integer_ else rules$line[at[hit[[1L]]]]
    }, 0L, USE.NAMES = FALSE)
    out$mark_count <- vapply(sets, function(k) sum(mark[k]), 0L,
                             USE.NAMES = FALSE)
  }
  out
}

# The set of crawler classes (whole-value merge) of each of `group`, as a
# signature: slash_open_rows() gives one row per signature.
slash_open_sets <- function(groups, group) {
  wanted <- unique(group)
  rows <- validation_token_expander(groups, groups$agents$uncut)(wanted)
  signature <- vapply(split(rows$class, factor(rows$owner,
                                               seq_along(wanted))),
                      function(x) paste(sort(x), collapse = " "), "")
  unname(signature[match(group, wanted)])
}

slash_open_message <- function(value, line, cap) {
  if (length(value) == 1L) {
    shown <- slash_shown(value)
    return(sprintf(paste0(
      "The Disallow on line %d blocks the URL '%s', but '%s' stays ",
      "allowed.%s"
    ), line, shown$slash, shown$bare, slash_redirect()))
  }
  shown <- utils::head(seq_along(value), cap)
  listed <- sprintf("'%s' (line %d)", slash_shown(value[shown])$slash,
                    line[shown])
  paste0(
    "These Disallows block the URL that ends in '/', but the URL without ",
    "it stays allowed: ", joined_and(listed, length(value) - length(shown)),
    ".", slash_redirect()
  )
}

# A Disallow whose pattern ends in `$` and holds no `?` blocks its path but
# not the same path with a query added (ROBO-nzcvlsvk): the `$` ends the
# match at the end of the path and query together. The control is the
# value as a path (end_anchor_controls()), each `*` written as a filler
# byte, and the witness the control with a query added: `x` and `?x=1`
# first, then `y` and `?y=2`, then `z` and `?z=3` (end_anchor_fillers())
# for a candidate the earlier pair left unreported, so another rule that
# happens to match one filler (`Disallow: /x/`, `Disallow: /*x=`) does not
# silence it. Each pair is read whole, and the row shows the pair that
# passed. A candidate (end_anchor_candidates()) is reported only when,
# for every crawler class its group names, merged on the whole User-agent
# value and on Google's token, it is the line that decides the control,
# so the control is disallowed, and the witness comes out allowed: every
# rule of the class takes part, so a second rule that blocks the witness
# or an Allow that wins the control silences it. The decisions are Google's
# matcher's, read by witness_pair_readings() within `budget`
# (slash_budget()) in line order, the later pairs on what the first left
# (end_anchor_reads()). Candidates count as checked up to the first one
# whose reading did not finish within it; that one and every later one get
# no row, and the stop counts say so. One row
# per set of crawler classes, on the first User-agent line the check reads
# of the group holding the earliest one (slash_open_rows()). A cut body is
# not checked: a later Disallow could block the witness. Returns
# slash_rows() with a `directive` column; when the budget cut candidates,
# its "stopped" attribute holds slash_stop()'s counts. A rule a NUL cuts
# takes part with its value cut at the NUL, as Google's parser reads it,
# so the decisions are Google's reading, which the row's NUL sentence
# names. A pattern that ends in `?$` (`/x?$`) blocks only the URL with an
# empty query (`/x?`), and its witness adds the filler's query without its
# `?` (`/x?x=1`). The row's text ends with the line that closes the gap
# (ROBO-yhkaugan): the pattern with `?` in place of its final `$`, or, for
# `?$`, without the `$` (end_anchor_fixes()), named only where Google's
# matcher shows that it blocks the witness (end_anchor_open()); lines in
# `nul_cut` (rule_cut_by_nul) get none, since what the file meant past the
# NUL is unknown.
end_anchor_diagnostics <- function(groups, written = NULL, budget = NULL,
                                   nul_cut = integer()) {
  groups <- slash_groups(groups)
  rules <- groups$rules
  at <- end_anchor_candidates(rules)
  if (length(at) == 0L) {
    return(slash_rows(character()))
  }
  if (is.null(budget)) {
    budget <- slash_budget(rules, at)
  }
  read <- end_anchor_reads(groups, at, written, budget)
  # Candidates count as checked in line order up to the first one whose
  # reading did not finish; a row past it would contradict the stop row.
  checked <- match(FALSE, read$finished, nomatch = length(at) + 1L) - 1L
  pair <- read$pair
  pair[seq_along(pair) > checked] <- NA_integer_
  hit <- which(!is.na(pair))
  hit_line <- rules$line[at[hit]]
  fix <- end_anchor_fixes(rules, at[hit], written, nul_cut)
  fix <- end_anchor_open(groups, at[hit], pair[hit], fix, written)
  message <- function(value, line, cap) {
    k <- match(line, hit_line)
    end_anchor_message(value, line, cap, pair[hit][k],
                       fix[k, , drop = FALSE])
  }
  out <- slash_open_rows(groups, at[hit], message = message)
  attr(out, "stopped") <- slash_stop(rules, at, checked)
  out
}

# The filler-pair readings of the candidates `at`, sharing `budget`: each
# pair reads, in line order, the candidates every earlier pair read and
# left unreported. Returns list(pair, finished): `pair`, the first pair
# that passed (NA when none did), and `finished`, whether the candidate's
# reading is done, as it is once a pair passes or every pair has read it.
# A candidate some pair did not reach within the budget is not finished.
end_anchor_reads <- function(groups, at, written, budget) {
  fill <- end_anchor_fillers()
  rules <- groups$rules
  pair <- rep(NA_integer_, length(at))
  finished <- rep(FALSE, length(at))
  todo <- seq_along(at)
  for (k in seq_along(fill$path)) {
    control <- end_anchor_controls(rules$value[at[todo]], fill$path[[k]])
    read <- witness_pair_readings(groups, at[todo], control,
                                  paste0(control, end_anchor_query(
                                    control, fill$query[[k]]
                                  )), "short", written, budget)
    budget <- budget - read$spent
    pair[todo[read$ok]] <- k
    finished[todo[read$ok]] <- TRUE
    # The next pair reads only the candidates this one read and left: one
    # this pair did not reach within the budget stays unfinished, so a
    # later pair never reports it without the earlier pairs' readings.
    done <- seq_len(read$checked)
    todo <- todo[done][!read$ok[done]]
    # A perf shortcut only: with no candidate left, a later pair reads
    # nothing.
    if (length(todo) == 0L) {
      break
    }
  }
  # What the last pair read and left: every pair has read it.
  if (k == length(fill$path)) {
    finished[todo] <- TRUE
  }
  list(pair = pair, finished = finished)
}

# The filler pairs, in the order tried: the byte each `*` of the control is
# written as, and the query the witness adds.
end_anchor_fillers <- function() {
  list(path = c("x", "y", "z"), query = c("?x=1", "?y=2", "?z=3"))
}

# The query a witness adds to each `control`: the filler's `query`, without
# its `?` where the control already ends in one (a `?$` candidate's).
end_anchor_query <- function(control, query) {
  ifelse(endsWith(control, "?"), substring(query, 2L), query)
}

# Indexes of `rules` that are rule_end_anchor_query candidates: a non-empty
# Disallow whose canonical value is led by `/` or `*`, ends in its only
# `$` and holds no `?`, so the `$` anchors the path alone, or holds one `?`,
# right before the `$`, so the rule blocks only the empty query
# (ROBO-yhkaugan). Not one ending in `?$` whose path is `/` or nothing
# followed only by `*` (`/*?$`, `*?$`, `/**?$`), or is led by `*` and holds
# only `/` and `*` (`*/*?$`, `**/*?$`, `*/?$`): the line that would close
# its gap (`/*?`, `*/*?`) blocks every URL with a query on the site, or
# nearly; `/*/?$` and `/?$` are read. Not one ending in
# `*$`: the `*` matches every ending, so the `$` anchors nothing. Not one
# whose control holds a `.` or `..` segment, written as is or as `%2E`
# (query_parameter_candidates()'s scan), here also one the `?` of `?$`
# ends (`/a/.?$`): URL normalization would remove it
# from the control before matching. Nor one whose control holds a `%` that
# starts no two-hex-digit escape (rule_invalid_percent_escape): no correctly
# encoded URL carries it, so there is no exact control to show. Nor one
# holding a space, a tab, another control byte or DEL (rule_inner_whitespace,
# rule_control_character): no URL a crawler sends carries such a byte.
end_anchor_candidates <- function(rules) {
  value <- rules$value
  hit <- which(
    rules$type == "disallow" &
      grepl("^[/*][^?$]*[?]?[$]$", value, useBytes = TRUE) &
      !endsWith(value, "*$")
  )
  hit <- hit[!grepl("^(/?[*]+|[*][/*]*)[?][$]$", value[hit], useBytes = TRUE)]
  control <- end_anchor_controls(value[hit])
  hit[url_safe_path(value[hit], control) &
        !grepl("/([.]|%2E){1,2}[?]$", control, useBytes = TRUE)]
}

# The line that closes each candidate `at`'s gap, as a data frame of `fix`
# and `state`: the value as written (`written`, slash_written_rules(), with
# its outer blanks trimmed) when it is printable ASCII and ends in `$`,
# else the canonical value, which Google compares the same way; with `?`
# in place of the final `$`, or, where a `?` comes right before it,
# without the `$` (end_anchor_fix_value()). `state` is "line", "long" for
# a line past 40 bytes, which the message would have to cut, so it gives
# the pattern instead, or "cut" for a line in `nul_cut`, whose written
# value past the NUL is unknown. end_anchor_open() fills `allow_line`,
# `allow_value` and `open_by`.
end_anchor_fixes <- function(rules, at, written = NULL, nul_cut = integer()) {
  value <- rules$value[at]
  if (!is.null(written)) {
    own <- sub("^[^:]*:", "", written[at], useBytes = TRUE)
    own <- sub("^[ \t]+", "", sub("[ \t]+$", "", own, useBytes = TRUE),
               useBytes = TRUE)
    take <- grepl("^[!-~]*[$]$", own, useBytes = TRUE)
    value[take] <- own[take]
  }
  fix <- end_anchor_fix_value(value)
  state <- ifelse(nchar(fix, "bytes") > 40L, "long", "line")
  state[rules$line[at] %in% nul_cut] <- "cut"
  end_anchor_fix_frame(fix, state)
}

# The data frame end_anchor_fixes() returns, with no Allow read yet.
end_anchor_fix_frame <- function(fix, state) {
  none <- rep(NA, length(fix))
  out <- data.frame(fix = fix, state = state, allow_line = as.integer(none),
                    allow_value = as.character(none),
                    stringsAsFactors = FALSE)
  out$open_by <- vector("list", length(fix))
  out
}

# Each `$` pattern with `?` in place of its final `$`, or, where a `?`
# comes right before it, without the `$`.
end_anchor_fix_value <- function(value) {
  fix <- sub("[$]$", "", value, useBytes = TRUE)
  open <- !endsWith(fix, "?")
  fix[open] <- paste0(fix[open], "?")
  fix
}

# `fix` (end_anchor_fixes()) for the reported candidates `at`, each shown
# with filler pair `pair`, where Google's matcher shows the line does not
# close the gap: for a crawler of the rule's group, on the whole-value
# merge and on Google's, the rules of its class that can match the rule's
# witness (slash_split_bodies()) with the rule's own line added must
# disallow the witness. Each line is read with its own rule's witness
# alone, so a line counts only for the gap it closes by itself, and in its
# canonical form, which Google compares as it compares the written one.
# Where it does not, for any crawler, `allow_line` and `allow_value` are
# the rule that decides the witness (an Allow at least as long as the
# line), the first merge's first; where that holds for every crawler the
# group names, `state` becomes "open", or "none" where no rule decides,
# and otherwise the line stays and `open_by` holds, for each Allow that
# decides for some crawler, its line, its value and the crawlers it keeps
# open (end_anchor_open_crawlers()). A line in `nul_cut` is not read. The
# bodies are those of the readings that reported the rules, one line
# longer, so this takes no budget of its own; each merge's token classes
# are read once, not once per rule.
end_anchor_open <- function(groups, at, pair, fix, written = NULL) {
  rules <- groups$rules
  read <- which(fix$state != "cut")
  if (length(read) == 0L) {
    return(fix)
  }
  fill <- end_anchor_fillers()
  value <- rules$value[at[read]]
  control <- end_anchor_controls(value, fill$path[pair[read]])
  witness <- paste0(control, end_anchor_query(control,
                                              fill$query[pair[read]]))
  added <- paste0("Disallow:", end_anchor_fix_value(value), "\n")
  group <- rules$group[at[read]]
  live <- which(!rules$empty)
  agents <- groups$agents
  keys <- list(agents$uncut)
  if (!all(agents$uncut == agents$key)) {
    keys <- c(keys, list(agents$key))
  }
  merges <- list()
  decider <- rep(NA_integer_, length(read))
  for (key in keys) {
    expand <- validation_token_expander(groups, key)
    plan <- slash_read_plan(expand, group, rules$group[live], Inf)
    rows <- expand(group)
    o <- rows$owner
    if (length(o) == 0L) {
      next
    }
    held <- list(rule = live[plan$held$owner], class = plan$held$class)
    body <- slash_split_bodies(rules, held, witness[o], rows$class, written,
                               o)
    got <- wildcard_witness_decide(paste0(body$bodies, added[o]),
                                   seq_along(o), witness[o])
    # The deciding rule: line 1 is the User-agent line, then the body's
    # rules, then the added line.
    n_rules <- end_anchor_body_rules(body$start, length(body$rule))
    j <- got$line
    by_rule <- j >= 2L & j <= n_rules + 1L
    rule <- integer(length(o))
    rule[by_rule] <- body$rule[body$start[by_rule] + j[by_rule] - 2L]
    open <- which(got$allowed)
    first <- open[!duplicated(o[open])]
    first <- first[is.na(decider[o[first]])]
    decider[o[first]] <- rule[first]
    # Once per merge key, outside any loop over the rules.
    merges[[length(merges) + 1L]] <- list(
      agent = end_anchor_agent_class(agents, key), owner = o[open],
      class = rows$class[open], rule = rule[open]
    )
  }
  owners <- which(!is.na(decider))
  k <- read[owners]
  by <- decider[owners]
  fix$allow_line[k[by > 0L]] <- rules$line[by[by > 0L]]
  fix$allow_value[k[by > 0L]] <- rules$value[by[by > 0L]]
  # Open for every crawler the group names: no line. Open for some: the
  # line, and each Allow with the crawlers it leaves open.
  left <- end_anchor_open_crawlers(agents, group, owners, merges)
  some <- !vapply(left, is.null, NA)
  for (j in which(some)) {
    d <- left[[j]]
    fix$open_by[[k[[j]]]] <- data.frame(
      line = rules$line[d$rule], value = rules$value[d$rule],
      crawlers = d$crawlers, stringsAsFactors = FALSE
    )
  }
  every <- !some
  fix$state[k[every]] <- ifelse(by[every] > 0L, "open", "none")
  fix
}

# How many rules each body of slash_split_bodies() holds, from `start`
# (each row's first position in its `rule`, NA for a row with none) and
# `total`, the length of `rule`: the next row's start less its own. Counted
# from the positions, not from the bodies' newlines, which gregexpr() finds
# in time that grows with the square of a body's length.
end_anchor_body_rules <- function(start, total) {
  from <- c(ifelse(is.na(start), Inf, start), total + 1)
  upto <- rev(cummin(rev(from)))[-1L]
  out <- integer(length(start))
  has <- !is.na(start)
  out[has] <- as.integer(upto[has] - start[has])
  out
}

# For each rule `owners` (indexes into `group`, the rules' groups), the
# crawlers of its group whose merged rules leave its witness allowed with
# its line added, on some merge (`merges`, one entry per merge key from
# end_anchor_open(): each agent line's token class, and the owners, token
# classes and deciding rules it leaves allowed): NULL when that holds for
# every crawler the group names, else a data frame of `rule` (the deciding
# rule, the first merge's first, in line order; none for a crawler no rule
# decides) and `crawlers` (end_anchor_open_names()). Agent lines that share
# their group and their classes on every merge are read as one, and a set
# of names is built once, so the cost is the rules times the classes their
# group names, plus the agents.
end_anchor_open_crawlers <- function(agents, group, owners, merges) {
  if (length(owners) == 0L) {
    return(list())
  }
  classes <- lapply(merges, `[[`, "agent")
  id <- do.call(paste, c(list(agents$group), classes))
  profile <- match(id, unique(id))
  lead <- !duplicated(profile)
  p_class <- lapply(classes, function(class) class[lead])
  p_known <- Reduce(`|`, lapply(p_class, function(class) !is.na(class)))
  in_group <- split(seq_len(sum(lead)), agents$group[lead])
  members <- split(seq_along(profile), profile)
  rows <- lapply(merges, function(m) split(seq_along(m$owner), m$owner))
  memo <- new.env(hash = TRUE, parent = emptyenv())
  out <- vector("list", length(owners))
  for (j in seq_along(owners)) {
    i <- owners[[j]]
    p <- in_group[[as.character(group[[i]])]]
    rule <- rep(NA_integer_, length(p))
    for (m in seq_along(merges)) {
      r <- rows[[m]][[as.character(i)]]
      hit <- match(p_class[[m]][p], merges[[m]]$class[r])
      take <- is.na(rule) & !is.na(hit)
      rule[take] <- merges[[m]]$rule[r][hit[take]]
    }
    open <- !is.na(rule)
    if (all(open[p_known[p]])) {
      next
    }
    key <- paste0("k", paste(p[open], rule[open], collapse = " "))
    if (is.null(memo[[key]])) {
      assign(key, end_anchor_open_names(agents, members[p[open]],
                                        rule[open]), envir = memo)
    }
    out[[j]] <- memo[[key]]
  }
  out
}

# Each deciding rule of `rule` (> 0, in line order) with the crawlers of
# the agent lines `members` (one set per entry of `rule`) it keeps open, as
# quoted names joined for a sentence: each name once, a name that differs
# from an earlier one only in ASCII case left out, five at most, then a
# count; "some of the group's crawlers" when none has a name to show.
end_anchor_open_names <- function(agents, members, rule) {
  decides <- sort(unique(rule[rule > 0L]))
  crawlers <- vapply(decides, function(d) {
    a <- sort(unlist(members[rule == d], use.names = FALSE))
    named <- (agents$global[a] | nzchar(agents$uncut[a])) &
      !agents$misnamed[a]
    names <- agents$crawler[a][named]
    names <- names[!duplicated(ascii_lower(names))]
    if (length(names) == 0L) {
      return("some of the group's crawlers")
    }
    shown <- sprintf("'%s'", ai_training_name(utils::head(names, 5L)))
    joined_and(shown, length(names) - length(shown))
  }, "")
  data.frame(rule = decides, crawlers = crawlers, stringsAsFactors = FALSE)
}

# The token class each agent line falls in on the merge keyed by `key`, as
# validation_token_expander() numbers them (NA for a line naming no token).
end_anchor_agent_class <- function(agents, key) {
  token <- ifelse(agents$global, "*", key)
  has <- nzchar(token)
  signature <- vapply(split(agents$group[has], token[has]), function(g) {
    paste(unique(g), collapse = " ")
  }, "")
  class <- rep(NA_integer_, length(token))
  class[has] <- match(signature, unique(signature))[match(token[has],
                                                          names(signature))]
  class
}

# Whether each rule `value`, written as the URL path `path`, gives a path a
# crawler can send as is: `value` holds no space, tab, other control byte
# or DEL (rule_inner_whitespace, rule_control_character), and `path` no `.`
# or `..` segment, written as is or as `%2E` (URL normalization would
# remove it), and no `%` that starts no two-hex-digit escape
# (rule_invalid_percent_escape: no correctly encoded URL carries it).
url_safe_path <- function(value, path) {
  odd <- grepl("[\001-\040\177]", value, useBytes = TRUE)
  dot <- grepl("/([.]|%2E){1,2}(/|$)", path, useBytes = TRUE)
  stray <- grepl("%", gsub("%[0-9A-Fa-f]{2}", "", path, useBytes = TRUE),
                 fixed = TRUE)
  !odd & !dot & !stray
}

# Each candidate value as a path: without its final `$`, each `*` written
# `filler` (one for all, or one per value), led by `/`.
end_anchor_controls <- function(value, filler = "x") {
  filler <- rep_len(filler, length(value))
  x <- sub("[$]$", "", value, useBytes = TRUE)
  for (f in unique(filler)) {
    k <- filler == f
    x[k] <- gsub("*", f, x[k], fixed = TRUE, useBytes = TRUE)
  }
  ifelse(startsWith(x, "/"), x, paste0("/", x))
}

# The control and witness of filler pair `pair` (end_anchor_fillers()) as
# the messages show them: the control elided as query_parameter_cap()
# elides past 40 bytes, and the witness the same text with the pair's query
# after it. A candidate value is printable ASCII (end_anchor_candidates()
# leaves out control bytes, and the canonical value escapes the rest), so
# it shows as is. A `?$` candidate's witness adds the query without its `?`
# (end_anchor_query()), unless the elision cut that `?`: then the witness
# keeps it in view (`/aaaa...?x=1`).
end_anchor_shown <- function(value, pair = 1L) {
  fill <- end_anchor_fillers()
  path <- end_anchor_controls(value, fill$path[pair])
  control <- query_parameter_cap(path, 40L)
  query <- rep_len(fill$query[pair], length(path))
  query <- ifelse(control == path, end_anchor_query(path, query), query)
  list(control = control, witness = paste0(control, query))
}

# One row's text for the Disallows `value` on lines `line`, each shown with
# its filler pair `pair`: one names its line, more are listed, five at
# most, then a count. The text ends with the line that closes the gap
# (`fix`, end_anchor_fixes() and end_anchor_open();
# end_anchor_fix_sentence()).
end_anchor_message <- function(value, line, cap, pair = 1L, fix = NULL) {
  if (is.null(fix)) {
    fix <- end_anchor_fix_frame(rep(NA_character_, length(value)),
                                rep("cut", length(value)))
  }
  shown <- end_anchor_shown(value, pair)
  blocks <- sprintf("blocks '%s' but not '%s'", shown$control, shown$witness)
  if (length(value) == 1L) {
    if (endsWith(value, "?$")) {
      text <- sprintf(paste0(
        "The Disallow on line %d blocks only the URL with an empty query, ",
        "'%s', but not '%s'.%s"
      ), line, shown$control, shown$witness, end_anchor_why("the rule", TRUE))
    } else {
      text <- sprintf("The Disallow on line %d %s.%s", line, blocks,
                      end_anchor_why("the rule"))
    }
    return(paste0(text, end_anchor_fix_sentence(value, line, fix, cap)))
  }
  k <- utils::head(seq_along(value), cap)
  empty <- all(endsWith(value[k], "?$"))
  lead <- if (empty) {
    "These Disallows block only the URL with an empty query: "
  } else {
    "These Disallows block a path but not the same path with a query added: "
  }
  paste0(
    lead,
    joined_and(sprintf("line %d %s", line[k], blocks[k]),
               length(value) - length(k)),
    ".", end_anchor_why("each rule", empty),
    end_anchor_fix_sentence(value, line, fix, cap)
  )
}

end_anchor_why <- function(rule, empty = FALSE) {
  lead <- if (empty) {
    paste0(" A '?' right before the final '$' matches only an empty query, ",
           "so a query with a value")
  } else {
    paste0(" A final '$' ends the match at the end of the path and query ",
           "together, so the query shown")
  }
  paste0(lead, " takes the URL out of ", rule,
         ". The site may serve the same page with a query.")
}

# The sentences naming the line that closes the gap, from `fix`
# (end_anchor_fixes(), end_anchor_open()), one row per rule. A rule has a
# fix to give when its state is "line" or "long"; a row with none names no
# line. One rule names its line, or the pattern where the line is past 40
# bytes. More rules name each line once with the rules it serves, or the
# pattern once past `cap` or where a listed rule has no line to show
# ("long", or "cut" by a NUL), except for the lines, listed or not, an
# Allow keeps open for every crawler the group names ("open"); a rule an
# Allow keeps open for some crawlers only (`open_by`) keeps its line. The
# Allow sentences (end_anchor_open_sentence()) come first, so the text ends
# with the line to add, and the note on the group's crawlers that follows
# it holds for the crawlers the line works for.
end_anchor_fix_sentence <- function(value, line, fix, cap) {
  n <- length(value)
  k <- utils::head(seq_len(n), cap)
  give <- fix$state %in% c("line", "long")
  open <- end_anchor_open_sentence(value, line, fix, k, cap, n > 1L)
  if (!any(give)) {
    return(open)
  }
  if (n == 1L) {
    named <- if (fix$state == "line") {
      sprintf("'Disallow: %s'", fix$fix)
    } else {
      end_anchor_pattern_words(value)
    }
    return(paste0(open, " To block the path with every query, add ", named,
                  " to the group."))
  }
  if (n > cap || any(fix$state[k] %in% c("long", "cut"))) {
    either <- if (any(endsWith(value[give], "?$"))) {
      " (without the '$' where '?$' ends it)"
    } else {
      ""
    }
    # Every rule, listed or not, an Allow keeps open for every crawler.
    held <- which(fix$state == "open")
    except <- if (length(held) > 0L) {
      shown <- utils::head(held, cap)
      sprintf(", except for %s %s, where an Allow keeps the query open",
              if (length(held) == 1L) "line" else "lines",
              joined_and(as.character(line[shown]),
                         length(held) - length(shown)))
    } else {
      ""
    }
    return(paste0(open, " To block each path with every query, add the ",
                  "same pattern with '?' in place of the final '$'", either,
                  " to the group", except, "."))
  }
  at <- k[give[k]]
  lines <- split(line[at], factor(fix$fix[at], unique(fix$fix[at])))
  named <- vapply(names(lines), function(f) {
    sprintf("'Disallow: %s' for %s %s", f,
            if (length(lines[[f]]) == 1L) "line" else "lines",
            joined_and(as.character(lines[[f]]), 0L))
  }, "", USE.NAMES = FALSE)
  paste0(open, " To block each path with every query, add ",
         joined_and(named, 0L), " to the group.")
}

# The pattern a rule `value` calls for, in words: `?` in place of its final
# `$`, or, for `?$`, without the `$`.
end_anchor_pattern_words <- function(value) {
  if (endsWith(value, "?$")) {
    "the same pattern without the final '$'"
  } else {
    "the same pattern with '?' in place of the final '$'"
  }
}

# The sentences for the rules `value` of `fix` whose line an Allow keeps
# open (end_anchor_open()): the Allow and its line, and the line that would
# not block the query (the pattern in words past 40 bytes); for a rule
# whose line closes the gap for other crawlers, one sentence per Allow
# (`open_by`), naming the crawlers that Allow keeps open. The rules read
# are the listed ones (`listed`) and every other one whose line is offered
# while an Allow keeps it open for some crawlers, `cap` rules at most, then
# a count; `several` names the rule's own line too.
end_anchor_open_sentence <- function(value, line, fix, listed, cap,
                                     several) {
  some <- !vapply(fix$open_by, function(d) is.null(d) || nrow(d) == 0L, NA)
  all_open <- fix$state == "open"
  said <- which((seq_along(value) %in% listed & all_open) | some)
  if (length(said) == 0L) {
    return("")
  }
  shown <- utils::head(said, cap)
  text <- vapply(shown, function(i) {
    by <- fix$open_by[[i]]
    if (all_open[[i]] || is.null(by)) {
      by <- data.frame(line = fix$allow_line[[i]],
                       value = fix$allow_value[[i]], crawlers = NA_character_,
                       stringsAsFactors = FALSE)
    }
    named <- if (nchar(fix$fix[[i]], "bytes") <= 40L) {
      sprintf("a 'Disallow: %s'", fix$fix[[i]])
    } else {
      end_anchor_pattern_words(value[[i]])
    }
    whose <- if (several) sprintf(" for line %d", line[[i]]) else ""
    crawlers <- ifelse(is.na(by$crawlers), "", paste0(" for ", by$crawlers))
    paste(sprintf(
      paste0(" 'Allow: %s' on line %d keeps the query open%s, so %s would ",
             "not block it%s."),
      query_parameter_cap(by$value, 40L), by$line, whose, named, crawlers
    ), collapse = "")
  }, "")
  more <- length(said) - length(shown)
  if (more > 0L) {
    text <- c(text, sprintf(
      " For %d more %s, an Allow keeps the query open for some crawlers.",
      more, if (more == 1L) "line" else "lines"
    ))
  }
  paste(text, collapse = "")
}

# The opening of a stopped end-anchor check's rule_check_stopped row: what
# it looks for, with the file's count and its earliest skipped value.
end_anchor_stop_intro <- function(stop) {
  rules <- if (stop$found == 1L) "1 Disallow rule" else
    sprintf("%d Disallow rules", stop$found)
  shown <- end_anchor_shown(stop$value)
  sprintf(paste0(
    "This file has %s that this check reads (a pattern that ends in '$' ",
    "with no '?' before it, or in '?$' with no other '?'), such as '%s'. ",
    "For each one, the validator ",
    "checks whether the rule blocks '%s' but not '%s'."
  ), rules, query_parameter_cap(stop$value, 40L), shown$control,
  shown$witness)
}

# A Disallow whose pattern ends in a query parameter and its `=`, with
# nothing after the `=` but `*` (`/*?s=`, `/*?s=*`, `/*&s=`), blocks the
# parameter with a value (`/x?s=1`) but not the same parameter written
# without one (`/x?s`): the pattern matches the `=` literally (RFC 9309
# section 2.2.2), so a URL without the `=` does not match it
# (ROBO-aswiwvuu). The control is the value as a path with `1` after the
# `=` and the witness the control up to the name (query_valueless_paths());
# where another rule matches those filler bytes, the second filler pair is
# read (query_valueless_fillers()). A candidate
# (query_valueless_candidates()) is reported only when, for every crawler
# class its group names, merged on the whole User-agent value and on
# Google's token, it is the line that decides the control, so the control
# is disallowed, and the witness comes out allowed: every rule of the class
# takes part, so a sibling that blocks the witness (`Disallow: /*?s`,
# `Disallow: /*?s$`) or an Allow that wins the control silences it, and no
# sibling needs a case of its own. An Allow that decides the witness keeps
# the row, broad (`Allow: /`) or opening the bare key itself
# (`Allow: /*?s$`), which the file may mean. The decisions are Google's
# matcher's,
# read by witness_pair_readings() within `budget` (slash_budget()) in line
# order, the second pair on what the first left (query_valueless_reads()),
# and candidates count as checked up to the first one whose reading did
# not finish, as for end_anchor_diagnostics(). One row per set of crawler
# classes, on the first User-agent line the check reads of the group
# holding the earliest one (slash_open_rows()). Lines in `skip`
# (lower-case-escape twins, ROBO-nvzzjubl) get no row. A cut body is not
# checked: a later Disallow could block the witness. A rule a NUL cuts
# takes part with its value cut at the NUL, as Google's parser reads it:
# that reading comes from the groups, and `written` is passed for parity
# with end_anchor_diagnostics(). The row suggests no rewrite: `?s` alone
# also matches every parameter whose name starts with `s`. Returns
# slash_rows() with a `directive` column; when the budget cut candidates,
# its "stopped" attribute holds slash_stop()'s counts.
query_valueless_diagnostics <- function(groups, written = NULL,
                                        skip = integer(), budget = NULL) {
  groups <- slash_groups(groups)
  rules <- groups$rules
  at <- query_valueless_candidates(rules, skip)
  if (length(at) == 0L) {
    return(slash_rows(character()))
  }
  if (is.null(budget)) {
    budget <- slash_budget(rules, at)
  }
  read <- query_valueless_reads(groups, at, written, budget)
  # Candidates count as checked in line order up to the first one whose
  # reading did not finish; a row past it would contradict the stop row.
  checked <- match(FALSE, read$finished, nomatch = length(at) + 1L) - 1L
  pair <- read$pair
  pair[seq_along(pair) > checked] <- NA_integer_
  hit <- which(!is.na(pair))
  hit_line <- rules$line[at[hit]]
  message <- function(value, line, cap) {
    query_valueless_message(value, line, cap,
                            pair[hit][match(line, hit_line)])
  }
  out <- slash_open_rows(groups, at[hit], message = message)
  attr(out, "stopped") <- slash_stop(rules, at, checked)
  out
}

# The filler pairs of query_valueless_reads(), in the order tried: `x`, `1`
# and `a` first, then `y`, `2` and `b`, where another rule matches the
# first pair's bytes. `path`: the byte each `*` of the control is written
# as; `value`: what follows the `=`, the candidate's and the filler
# parameter's; `param`: the name of the parameter an `&` rule's control
# puts before its own, `spare` in its place where it is the candidate's own
# name.
query_valueless_fillers <- function() {
  list(path = c("x", "y"), value = c("1", "2"), param = c("a", "b"),
       spare = "c")
}

# Indexes of `rules` that are rule_query_parameter_valueless candidates: a
# non-empty Disallow whose canonical value is led by `/` or `*` and ends in
# a parameter name ([A-Za-z0-9_.-]+), its `=` and only a run of `*` after
# it, where the name follows either the value's first `?`
# (query_parameter_candidates()'s grammar: `/*?s=`, `/search?q=*`) or an
# `&` right after a `*` that is the value's first `[?&]name=` run (`/*&s=`,
# `/*?*&s=`, `/a?b*&s=`). A value after the `=` (`/*?s=shoes`) blocks one
# value, not the parameter, and a final `$` (`/*?s=$`) is no candidate.
# Nor is one whose control path (query_valueless_paths()) fails
# url_safe_path(): a `.` or `..` segment, a stray `%` or a byte no URL
# carries. Lines in `skip` are left out. Single passes with no nested
# quantifier keep the scan linear (ROBO-dbvmxcfw).
query_valueless_candidates <- function(rules, skip = integer()) {
  value <- rules$value
  name <- "[A-Za-z0-9_.-]+="
  ask <- grepl(paste0("^[/*][^?]*[?]", name, "[*]*$"), value, useBytes = TRUE)
  amp <- grepl("^[/*]", value, useBytes = TRUE) &
    grepl(paste0("[*]&", name, "[*]*$"), value, useBytes = TRUE)
  # The `*&name=` run must be the first `[?&]name=` run.
  amp[amp] <- regexpr(paste0("[?&]", name), value[amp], useBytes = TRUE) ==
    regexpr(paste0("[*]&", name, "[*]*$"), value[amp], useBytes = TRUE) + 1L
  hit <- which(rules$type == "disallow" & !rules$empty & (ask | amp) &
                 !rules$line %in% skip)
  hit[url_safe_path(value[hit], query_valueless_paths(value[hit])$path)]
}

# The parts of each candidate value's control and witness under filler pair
# `pair` (query_valueless_fillers()): `path`, the text before the `?` or
# `&` with each `*` written as the filler and led by `/`; `sep`, `?` for a
# `?name=` rule, and for an `&name=` one, whose `*` before the `&` is
# written as the filler that ends `path`, `&` where `path` already holds a
# `?` and otherwise `?`, the pair's parameter and `&` (`?a=1&`); `name`;
# and `tail`, the pair's value: a candidate has only `*` after its `=`.
# `control` is `path`, `sep`, `name`, `=` and `tail`, which the rule
# matches: each `*` matches its filler and every other byte itself;
# `witness` is `control` up to the name, a prefix of it, which the rule
# misses: it holds no `=` after the name.
query_valueless_paths <- function(value, pair = 1L) {
  fill <- query_valueless_fillers()
  f <- fill$path[[pair]]
  # A `?name=` rule's first `?` starts its run; an `&name=` rule's run is
  # its first `&name=`.
  ask <- grepl("^[^?]*[?][A-Za-z0-9_.-]+=", value, useBytes = TRUE)
  run <- regexpr("&[A-Za-z0-9_.-]+=", value, useBytes = TRUE)
  q <- regexpr("[?][A-Za-z0-9_.-]+=", value, useBytes = TRUE)
  start <- ifelse(ask, as.integer(q), as.integer(run))
  end <- start - 1L + ifelse(ask, attr(q, "match.length"),
                             attr(run, "match.length"))
  head <- substr(value, 1L, start - 1L)
  name <- substr(value, start + 1L, end - 1L)
  path <- gsub("*", f, head, fixed = TRUE, useBytes = TRUE)
  path <- ifelse(startsWith(path, "/"), path, paste0("/", path))
  # The filler parameter, renamed where it is the candidate's own name.
  param <- ifelse(name == fill$param[[pair]], fill$spare, fill$param[[pair]])
  sep <- rep_len(paste0("?", param, "=", fill$value[[pair]], "&"),
                 length(value))
  sep[grepl("?", path, fixed = TRUE)] <- "&"
  sep[ask] <- "?"
  tail <- rep_len(fill$value[[pair]], length(value))
  list(path = path, sep = sep, name = name, tail = tail,
       control = paste0(path, sep, name, "=", tail),
       witness = paste0(path, sep, name))
}

# The filler-pair readings of the candidates `at`, sharing `budget`, as
# end_anchor_reads() makes them: each pair reads, in line order, the
# candidates the first read and left unreported. The witness is the short
# path and the control, which the candidate must decide, the long one. A
# pair counts wherever the witness comes out allowed, whichever rule allows
# it: a broad Allow (`Allow: /`) leaves the gap real, and one that opens
# the bare key (`Allow: /*?s$`) may be what the file means, which the row
# leaves to the reader. Returns list(pair, finished) as end_anchor_reads()
# does.
query_valueless_reads <- function(groups, at, written, budget) {
  fill <- query_valueless_fillers()
  value <- groups$rules$value
  pair <- rep(NA_integer_, length(at))
  finished <- rep(FALSE, length(at))
  todo <- seq_along(at)
  for (k in seq_along(fill$path)) {
    paths <- query_valueless_paths(value[at[todo]], k)
    read <- witness_pair_readings(groups, at[todo], paths$witness,
                                  paths$control, "long", written, budget)
    budget <- budget - read$spent
    ok <- read$ok
    pair[todo[ok]] <- k
    finished[todo[ok]] <- TRUE
    # The next pair reads only the candidates this one read and left.
    done <- seq_len(read$checked)
    todo <- todo[done][!ok[done]]
    # A perf shortcut only: with no candidate left, the next pair reads
    # nothing.
    if (length(todo) == 0L) {
      break
    }
  }
  # What the last pair read and left: every pair has read it.
  if (k == length(fill$path)) {
    finished[todo] <- TRUE
  }
  list(pair = pair, finished = finished)
}

# The control and witness of filler pair `pair` as the messages show them:
# the part of the path before its first `?` elided as query_parameter_cap()
# elides past 40 bytes, the query part kept whole so that a `?` always
# shows, the name as ai_training_name() elides it, so the two stay apart
# however long the value is. A candidate value is printable ASCII
# (url_safe_path() leaves out control bytes, and the canonical value
# escapes the rest), so it shows as is.
query_valueless_shown <- function(value, pair = 1L) {
  paths <- query_valueless_paths(value, pair)
  q <- regexpr("?", paths$path, fixed = TRUE)
  cut <- ifelse(q > 0L, q - 1L, nchar(paths$path, "bytes"))
  path <- paste0(query_parameter_cap(substr(paths$path, 1L, cut), 40L),
                 substring(paths$path, cut + 1L))
  witness <- paste0(path, paths$sep, ai_training_name(paths$name, 40L))
  list(control = paste0(witness, "=",
                        query_parameter_cap(paths$tail, 40L)),
       witness = witness)
}

# One row's text for the Disallows `value` on lines `line`, each shown with
# its filler pair `pair`: one names its line, more are listed, five at
# most, then a count. It states the literal-byte reading and suggests no
# rewrite.
query_valueless_message <- function(value, line, cap, pair = 1L) {
  pair <- rep_len(pair, length(value))
  shown <- lapply(seq_along(value), function(i) {
    query_valueless_shown(value[[i]], pair[[i]])
  })
  blocks <- vapply(shown, function(s) {
    sprintf("blocks '%s' but not '%s'", s$control, s$witness)
  }, "")
  if (length(value) == 1L) {
    return(sprintf("The Disallow on line %d %s.%s", line, blocks,
                   query_valueless_why("the rule")))
  }
  k <- utils::head(seq_along(value), cap)
  paste0(
    "These Disallows block a query parameter with a value but not the same ",
    "parameter without one: ",
    joined_and(sprintf("line %d %s", line[k], blocks[k]),
               length(value) - length(k)),
    ".", query_valueless_why("each rule")
  )
}

query_valueless_why <- function(rule) {
  paste0(" The pattern matches the '=' literally (RFC 9309 section ",
         "2.2.2), so a URL that writes the parameter without '=' falls ",
         "outside ", rule, ". The site may link to the parameter without a ",
         "value.")
}

# The opening of a stopped valueless-parameter check's rule_check_stopped
# row: what it looks for, with the file's count and its earliest skipped
# value.
query_valueless_stop_intro <- function(stop) {
  rules <- if (stop$found == 1L) "1 Disallow rule" else
    sprintf("%d Disallow rules", stop$found)
  shown <- query_valueless_shown(stop$value)
  sprintf(paste0(
    "This file has %s that this check reads (a pattern that ends in a ",
    "query parameter name and '='), such as '%s'. For each one, the ",
    "validator checks whether the rule blocks '%s' but not '%s'."
  ), rules, query_parameter_cap(stop$value, 40L), shown$control,
  shown$witness)
}

# An Allow that opens with `*` or `/*` and then names a path (`*/x/`,
# `/*/x/`, `/**/x$`) also matches inside a URL's query (ROBO-micbpqbc): it
# can allow `/c?q=/x/` while a Disallow blocks `/c`. Candidates are
# (Allow, Disallow) pairs (reopen_lists()): the Allow a safe shape-A one
# (reopen_shape(), url_safe_path() on its literal), the Disallow a control
# (reopen_controls()) the same crawlers have. The control is the Disallow
# as a path, and the witness the control, `?q=` and the Allow's literal
# (reopen_literal()). Google's merge decides (ROBO-vuippbam): a pair is
# reported when, for every crawler class the Allow's group names on
# Google's merge (a cut User-agent value read by its token), the Allow
# decides the witness, which so comes out allowed, the control is
# disallowed and every class names the same line deciding it, and, with
# every shape-A Allow left out, that line decides the control and the
# witness comes out disallowed too (reopen_reads()). The row names that
# line, which may be another Disallow than the pair's (`/c$`). A pair that
# holds so on the whole-value merge too, through any one line, is plain;
# one that holds on Google's merge alone is cut-only, and gets a row of its
# own (reopen_rows()). The
# decisions are Google's matcher's, read by witness_pair_readings() within
# `budget` (slash_budget() on the Allows). Each Allow's pairs are read in
# Disallow line order and only up to the first that proves on both merges
# (reopen_rounds()), so an Allow whose first pair proves so costs one pair
# however many Disallows its crawlers have; a cut-only proof is kept and
# the reading goes on, so an Allow whose pairs prove only cut-only reads
# its whole list, within the same budget, and is reported cut-only only
# once the list is read through. An Allow counts as checked once
# each pair up to its first reported one finished, in line order up to the
# first unfinished Allow; that one and every later one get no row, and the
# stop counts say so. One row per set of crawler classes, on the first
# User-agent line the check reads of the group holding the earliest Allow
# (slash_open_rows()), with the first Allow's witness and four more Allows
# at most, then a count. A cut body is not checked: a later rule could
# decide the witness. `filter = FALSE` turns
# off the length filter of reopen_take(), and `chunk = Inf` reads every
# pair in one round, for the tests. Returns slash_rows() with a
# `directive` column; when the budget cut Allows, its "stopped" attribute
# holds slash_stop()'s counts.
allow_reopens_diagnostics <- function(groups, written = NULL, budget = NULL,
                                      filter = TRUE, chunk = 1) {
  groups <- slash_groups(groups)
  rules <- groups$rules
  shape <- reopen_shape(rules)
  allows <- shape[url_safe_path(rules$value[shape],
                                reopen_literal(rules$value[shape]))]
  if (length(allows) == 0L) {
    return(slash_rows(character()))
  }
  if (is.null(budget)) {
    budget <- slash_budget(rules, allows)
  }
  lists <- reopen_lists(groups, allows, reopen_controls(rules), filter)
  state <- reopen_rounds(groups, shape, allows, lists, written, budget, chunk,
                         reopen_prunes(groups))
  # Allows count as checked in line order up to the first one whose pairs
  # did not finish. The rounds read Allows out of line order, so a later
  # Allow can prove before an earlier one runs out of budget; a row past
  # the first unfinished Allow would contradict the stop row.
  finished <- state$status %in% c("hit", "none")
  checked <- match(FALSE, finished, nomatch = length(allows) + 1L) - 1L
  hit <- which(state$status == "hit" & seq_along(allows) <= checked)
  out <- reopen_rows(groups, allows[hit], state$control[hit],
                     state$line[hit], state$cut[hit])
  attr(out, "stopped") <- slash_stop(rules, allows, checked)
  out
}

# Whether the readings leave out first the rules their paths cannot match
# (reopen_prune()): only where that can merge crawler classes, so where
# some group with a live rule names more than one class, or the two
# merges differ. Elsewhere each rule sits in one class, which the plan
# charges once, and the reading is as before (ROBO-hrlvneaw).
reopen_prunes <- function(groups) {
  agents <- groups$agents
  if (any(agents$uncut != agents$key)) {
    return(TRUE)
  }
  rules <- groups$rules
  live <- unique(rules$group[!rules$empty])
  pairs <- validation_token_expander(groups, agents$uncut)(live)
  anyDuplicated(pairs$owner) > 0L
}

# The Disallows each Allow may pair with, gathered lazily: `key`, per
# Allow, its set of crawler classes on both merges (reopen_near()),
# `gather(i)`, the Disallows the classes of Allow `i` hold, in line order,
# and the sizes the length filter compares. A pair's Disallow shares a
# crawler class with its Allow on the whole-value merge or on Google's:
# the row speaks for those crawlers, and a control from another crawler's
# Disallow would say nothing about theirs. A group's rules are contiguous,
# so its controls are one run of `controls`, and a list is held as the
# runs of its groups (reopen_list_at()): `start` and `len` per group, in
# line order, `run` naming them, `off` the entries before each, and `n`
# entries in all. Each set of
# classes is gathered once, at one unit per group; a group's Disallows
# cost one unit each, once per file however many sets of classes share
# the group (reopen_round_take()), so the work never grows with Allows
# times Disallows (ROBO-hrlvneaw). With no control, nothing is built.
reopen_lists <- function(groups, allows, controls, filter = TRUE) {
  d <- controls$at
  rules <- groups$rules
  out <- list(d = d, control = controls$control, filter = filter,
              size = nchar(rules$value[d], "bytes"),
              a_size = nchar(rules$value[allows], "bytes"))
  if (length(d) == 0L) {
    return(out)
  }
  near <- reopen_near(groups, rules$group[c(allows, d)])
  run_group <- unique(rules$group[d])
  run_start <- match(run_group, rules$group[d])
  run_len <- tabulate(match(rules$group[d], run_group), length(run_group))
  run_of <- integer(max(rules$group))
  run_of[run_group] <- seq_along(run_group)
  out$key <- near$key(rules$group[allows])
  out$gather <- function(i) {
    near_groups <- near$groups(rules$group[allows[[i]]])
    k <- run_of[near_groups]
    k <- sort(k[k > 0L])
    len <- run_len[k]
    list(start = run_start[k], len = len, run = k,
         off = c(0, cumsum(as.double(len))), n = sum(len),
         spent = length(near_groups))
  }
  out
}

# The places in `controls` of entries `idx` (ascending) of a list that
# reopen_lists() gathered: each entry falls in one group's run, found by
# a binary search of the runs' offsets `off`, built once per gather, so a
# take costs the entries it passes times log2 of the list's groups, not
# the groups (ROBO-hrlvneaw).
reopen_list_at <- function(list, idx) {
  if (length(idx) == 0L) {
    return(integer())
  }
  run <- find_sorted_interval(idx - 1, list$off)
  as.integer(list$start[run] + idx - 1 - list$off[run])
}

# The next pairs of Allow `i` from its list `pos` (reopen_lists()) past
# `cursor`, at most `want`, as list(idx, cursor, spent): the entries of
# `pos` taken, the new cursor and the entries passed. A perf filter only:
# Google ranks matching rules by pattern length and an Allow wins a tie,
# and a Disallow matches the witness as it matches the control, a prefix
# of it, so an Allow shorter than a Disallow its crawlers have can never
# decide the witness; such a Disallow is passed over. At most four entries
# per pair wanted, and `limit`, are passed in one call, and each entry
# passed counts as work.
reopen_take <- function(lists, i, pos, cursor, want, limit = Inf) {
  rest <- min(pos$n - cursor, limit)
  if (!lists$filter) {
    n <- min(rest, want)
    return(list(idx = cursor + seq_len(n), cursor = cursor + n, spent = n))
  }
  idx <- cursor + seq_len(min(rest, 4 * want))
  ok <- idx[lists$size[reopen_list_at(pos, idx)] <= lists$a_size[[i]]]
  if (length(ok) >= want) {
    ok <- ok[seq_len(want)]
    end <- ok[[length(ok)]]
  } else {
    end <- cursor + length(idx)
  }
  list(idx = ok, cursor = end, spent = end - cursor)
}

# Reads the Allows' pairs in rounds: round `r` takes up to `chunk` times
# 2^(r - 1) more pairs of each Allow still pending (reopen_take()), in
# Allow order, and reads them (reopen_reads()). Each round has what is left
# of `budget`: half for the lists, the takes and the first reading, the
# rest for the removal read. An Allow's first pair that holds on both
# merges ends it ("hit"), as does a list read through with none ("none";
# the next round's take finds it so, at no cost). A pair that holds on
# Google's merge alone (reopen_reads()' `cut`) is kept, the first in line
# order, and the reading goes on: the Allow ends on it, cut-only, only
# when its list is read through with no pair holding on both; one the
# budget stops first is "open", as any other (ROBO-vuippbam). A pair the
# round's share could not take or read is taken again in the next round,
# with what the round left; a round that moves no Allow on and gathers no
# list ends the reading, and the Allows still pending are "open". The
# chunks double, and a round that runs out of its share leaves at most
# half of what it had, so the rounds number at most about log2 of the
# longest list plus log2 of `budget`. `prune` as reopen_reads() takes it.
# Returns, per Allow, `status` and, for a hit, its pair's `control`,
# `line`, the line deciding the control, and `cut`, whether the pair holds
# on Google's merge alone.
reopen_rounds <- function(groups, shape, allows, lists, written, budget,
                          chunk = 1, prune = FALSE) {
  n <- length(allows)
  status <- rep("pending", n)
  control <- rep(NA_character_, n)
  line <- rep(NA_integer_, n)
  cut <- logical(n)
  if (length(lists$d) == 0L) {
    status[] <- "none"
    return(list(status = status, control = control, line = line, cut = cut))
  }
  cursor <- integer(n)
  held <- list(lists = list(), paid = logical())
  spent <- 0
  want <- chunk
  repeat {
    pending <- which(status == "pending")
    if (length(pending) == 0L) {
      break
    }
    left <- budget - spent
    was <- list(status, cursor, names(held$lists))
    take <- reopen_round_take(lists, pending, cursor, held, want, left / 2)
    held <- take$held
    cursor <- take$cursor
    status[take$none] <- "none"
    pairs <- take$pairs
    read <- reopen_reads(groups, shape, allows, pairs, written,
                         left - take$spent, left / 2 - take$spent, prune)
    spent <- spent + take$spent + read$spent
    # Per Allow of the round, its first pair that did not finish or
    # proved on both merges: a proof ends it, and an unfinished pair is
    # taken again. The first cut-only proof is kept, if the Allow has none
    # yet; the pairs of an Allow are one run, in list order. One past an
    # unfinished pair needs no care: the read that stopped there spent
    # what the later rounds would need to finish it, so that Allow ends
    # open, and an open Allow's kept pair is never reported.
    stops <- which(!read$done | (read$ok & !read$cut))
    owners <- unique(pairs$allow)
    first <- stops[match(owners, pairs$allow[stops])]
    spare <- which(read$done & read$ok & read$cut)
    spare <- spare[!duplicated(pairs$allow[spare]) &
                     is.na(line[pairs$allow[spare]])]
    control[pairs$allow[spare]] <- pairs$control[spare]
    line[pairs$allow[spare]] <- read$line[spare]
    cut[pairs$allow[spare]] <- TRUE
    found <- !is.na(first)
    proved <- found & read$ok[first]
    hit <- owners[proved]
    status[hit] <- "hit"
    control[hit] <- pairs$control[first[proved]]
    line[hit] <- read$line[first[proved]]
    cut[hit] <- FALSE
    again <- found & !proved
    cursor[owners[again]] <- pairs$idx[first[again]] - 1L
    if (identical(list(status, cursor, names(held$lists)), was)) {
      status[status == "pending"] <- "open"
      break
    }
    want <- want * 2
  }
  # A kept cut-only pair is reported only where the list was read through:
  # an "open" Allow may hold a plain pair past the budget, and stays open.
  status[status == "none" & !is.na(line)] <- "hit"
  list(status = status, control = control, line = line, cut = cut)
}

# One round's takes for the pending Allows `pending`, in order, within
# `budget`: each gathers its list once per set of classes (`held$lists`,
# by reopen_lists()$key) and takes its next `want` pairs (reopen_take()),
# as far as `budget` goes. A gather costs its groups, and the Disallows of
# each group no earlier gather paid for (`held$paid`, TRUE by run): a group
# shared by
# many sets of classes is paid for once. The first Allow whose
# list does not fit takes nothing, nor does any later one; one whose list
# is read through with nothing taken is `none`. Returns the pairs as
# list(allow, at, control, idx), `idx` each pair's place in its Allow's
# list, with `held`, `cursor`, `none` and `spent`.
reopen_round_take <- function(lists, pending, cursor, held, want, budget) {
  allow <- list()
  idx <- list()
  pos <- list()
  none <- integer()
  spent <- 0
  for (j in seq_along(pending)) {
    i <- pending[[j]]
    key <- lists$key[[i]]
    cost <- 0
    list_pos <- held$lists[[key]]
    if (is.null(list_pos)) {
      list_pos <- lists$gather(i)
      fresh <- is.na(held$paid[list_pos$run])
      cost <- list_pos$spent + sum(list_pos$len[fresh])
    }
    room <- floor(budget - spent - cost)
    if (room < min(1, list_pos$n - cursor[[i]])) {
      break
    }
    got <- reopen_take(lists, i, list_pos, cursor[[i]], want, room)
    if (is.null(held$lists[[key]])) {
      held$lists[[key]] <- list_pos
      held$paid[list_pos$run[fresh]] <- TRUE
    }
    spent <- spent + cost + got$spent
    cursor[[i]] <- got$cursor
    if (length(got$idx) == 0L && got$cursor >= list_pos$n) {
      none <- c(none, i)
    }
    allow[[j]] <- rep(i, length(got$idx))
    idx[[j]] <- got$idx
    pos[[j]] <- reopen_list_at(list_pos, got$idx)
  }
  pos <- as.integer(unlist(pos, use.names = FALSE))
  list(pairs = list(allow = as.integer(unlist(allow, use.names = FALSE)),
                    at = lists$d[pos], control = lists$control[pos],
                    idx = as.integer(unlist(idx, use.names = FALSE))),
       held = held, cursor = cursor, none = none, spent = spent)
}

# Indexes of `rules` that are shape-A Allows: a pattern led by `*` or `/*`
# (wildcard_allow_prefix() "" or "/") whose rest after the leading run of
# `*` starts with `/` and names at least one more byte before any final
# run of `*` and `$`. Not `/*/`, `/*/$` or `/*/*` alone, which name no path
# (a final `*` names no byte, so `/*/*` matches what `/*/` matches), nor
# `/*.css` or `*?next=`, which name no path from its start.
reopen_shape <- function(rules) {
  value <- rules$value
  rest <- sub("^/?[*]+", "", value, useBytes = TRUE)
  named <- sub("[*]*[$]?$", "", rest, useBytes = TRUE)
  which(rules$type == "allow" & grepl("^/?[*]", value, useBytes = TRUE) &
          startsWith(rest, "/") & nchar(named, "bytes") >= 2L)
}

# The path each shape-A Allow names, as the witness ends: the value after
# its leading `/` and run of `*`, without a final `$`, each later `*`
# written `x`.
reopen_literal <- function(value) {
  rest <- sub("[$]$", "", sub("^/?[*]+", "", value, useBytes = TRUE),
              useBytes = TRUE)
  gsub("*", "x", rest, fixed = TRUE, useBytes = TRUE)
}

# The Disallows that give controls, as list(at, control): `at` indexes
# `rules`, each a non-empty Disallow led by `/` or `*`, with no `?` and no
# final `$` (a final `$` could not match the witness), and `control` its
# value as a path (end_anchor_controls()). One whose control fails
# url_safe_path() gives none.
reopen_controls <- function(rules) {
  value <- rules$value
  at <- which(rules$type == "disallow" &
                grepl("^[/*][^?]*$", value, useBytes = TRUE) &
                !endsWith(value, "$"))
  control <- end_anchor_controls(value[at])
  safe <- url_safe_path(value[at], control)
  list(at = at[safe], control = control[safe])
}

# The crawler classes of the groups `wanted` on the whole-value merge and,
# where some value is cut, on Google's merge too (validation_token_expander(),
# each merge's classes named apart), as functions of group ids: `key`, one
# string per set of classes, and `groups`, for one group, every group
# sharing a class with it on either merge, itself included: a Disallow only
# Google's merge joins to the Allow's crawlers (`zzqbot` for `zzqbot*`)
# gives a cut-only row (ROBO-vuippbam). The work comes from the
# (group, class) pairs, which grow with the User-agent lines.
reopen_near <- function(groups, wanted) {
  wanted <- unique(wanted)
  agents <- groups$agents
  pairs <- validation_token_expander(groups, agents$uncut)(wanted)
  pairs$class <- sprintf("u%s", pairs$class)
  if (any(agents$uncut != agents$key)) {
    google <- validation_token_expander(groups, agents$key)(wanted)
    pairs <- list(owner = c(pairs$owner, google$owner),
                  class = c(pairs$class, sprintf("g%s", google$class)))
  }
  by_class <- split(wanted[pairs$owner], pairs$class)
  classes <- split(pairs$class, factor(pairs$owner, seq_along(wanted)))
  key <- vapply(classes, function(x) paste(sort(x), collapse = " "), "",
                USE.NAMES = FALSE)
  list(
    key = function(g) paste0("#", key[match(g, wanted)]),
    groups = function(g) {
      held <- classes[[match(g, wanted)]]
      unique(unlist(by_class[as.character(held)], use.names = FALSE))
    }
  )
}

# The two readings of the pairs (list(allow, at, control), `allow`
# indexing `allows`), sharing `budget`: the first, within `first` (half of
# it by default), so the second always has the rest for what the first
# passed, of the Allow deciding the witness and the control getting the
# other decision; the second, for the pairs that pass it, within what is
# left, on a copy of `groups` with every
# shape-A Allow (`shape`) left out of every body (flagged empty), of the
# line the first named deciding the control and the witness getting the
# same decision, under the Allow's crawler classes (not those of the line's
# own group, which can name crawlers the Allow never covers): without such
# Allows, the witness would be blocked. An
# Allow of another shape that also opens the witness (`Allow: /c?`) fails
# it. Where the merges differ, Google's merge decides both readings, and
# the line is Google's (reopen_read()). A pair is plain when the
# whole-value merge holds too: its first reading names a line deciding
# the control, perhaps another, and its removal read of that line holds;
# where it is another line, the removal read reads it afterwards, on the
# whole-value merge alone, with what is left of `budget`.
# Returns list(done, ok, line, cut) per pair, with `spent`: `done` whether
# its readings finished, `ok` whether it passed both, `line` the line
# deciding its control, `cut` whether it holds on Google's merge alone
# (ROBO-vuippbam).
reopen_reads <- function(groups, shape, allows, pairs, written, budget,
                         first = budget / 2, prune = FALSE) {
  rules <- groups$rules
  at <- allows[pairs$allow]
  n <- length(at)
  witness <- paste0(pairs$control, "?q=", reopen_literal(rules$value[at]))
  out <- list(done = rep(TRUE, n), ok = logical(n),
              line = rep(NA_integer_, n), cut = logical(n), spent = 0)
  if (n == 0L) {
    return(out)
  }
  first <- reopen_read(groups, at, pairs$control, witness, "long", written,
                       first, prune = prune)
  out$line <- first$line
  out$spent <- first$spent
  read <- seq_len(n) <= first$checked
  out$done <- read
  k <- which(read & first$ok & !is.na(first$line))
  if (length(k) == 0L) {
    return(out)
  }
  whole <- first$whole$line[k]
  plain <- !is.na(whole)
  extra <- which(plain & whole != first$line[k])
  removed <- groups
  removed$rules$empty[shape] <- TRUE
  second <- reopen_read(
    removed, match(first$line[k], rules$line), pairs$control[k], witness[k],
    "short", written, budget - first$spent, differ = FALSE,
    group = rules$group[at[k]], prune = prune
  )
  out$spent <- out$spent + second$spent
  done <- seq_along(k) <= second$checked
  held <- second$whole$ok
  if (length(extra) > 0L) {
    # Only the whole-value verdict of these is used: read them on that
    # merge alone, Google's key set to the whole value.
    whole_only <- removed
    whole_only$agents$key <- whole_only$agents$uncut
    j <- k[extra]
    third <- reopen_read(
      whole_only, match(whole[extra], rules$line), pairs$control[j],
      witness[j], "short", written, budget - out$spent, differ = FALSE,
      group = rules$group[at[j]], prune = prune
    )
    out$spent <- out$spent + third$spent
    done[extra] <- done[extra] & seq_along(extra) <= third$checked
    held[extra] <- third$ok
  }
  out$done[k] <- done
  out$ok[k] <- done & second$ok
  out$cut[k] <- !(plain & held)
  out
}

# One reading of reopen_reads(): witness_pair_readings() on `groups`, with,
# when `prune`, the rules no path in `long` can match left out first
# (reopen_prune()), and, where the merges differ, Google's merge rereading
# only where it differs, the budget split by the planned cost of each
# merge (witness_pair_shared()). Google's merge decides: the check reads a
# cut User-agent value by Google's token (ROBO-vuippbam), and `whole`
# holds the whole-value reading's list(ok, line), which is the reading
# itself where the merges agree.
reopen_read <- function(groups, at, short, long, decides, written, budget,
                        differ = TRUE, group = NULL, prune = FALSE) {
  if (prune) {
    keep <- if (is.null(group)) groups$rules$group[at] else group
    groups <- reopen_prune(groups, at, long, keep)
  }
  out <- witness_pair_readings(groups, at, short, long, decides, written,
                               budget, differ, group, share = TRUE,
                               split = "cost", by_google = TRUE)
  if (is.null(out$whole)) {
    out$whole <- list(ok = out$ok, line = out$line)
  }
  out
}

# `groups` for a reading of the candidates `at` (indexes of its rules) on
# the paths `long`, each live rule that can match none of them flagged
# empty, and the User-agent lines of every group left with no live rule
# dropped, but for the groups `keep`, those whose classes the reading
# reads. A rule is kept when some path starts with its head and some path
# holds its fragment's first bytes (slash_rule_parts()): a superset of
# what slash_split_bodies() puts in any body, so every body and decision
# stays as it was. Crawlers whose classes differed only by groups so
# dropped share one class (validation_token_expander()), so a group
# naming many crawlers that each have a group of their own costs one class
# where those groups' rules cannot match, not one per crawler. A rule the
# reading reads (`at`) is always kept. Linear in the rules and the bytes
# of the paths.
reopen_prune <- function(groups, at, long, keep) {
  rules <- groups$rules
  live <- which(!rules$empty)
  part <- slash_rule_parts(rules$type[live], rules$value[live])
  wide <- nzchar(part$frag)
  can <- reopen_runs_held(part$head, long, prefix = TRUE)
  can[wide] <- can[wide] &
    reopen_runs_held(substr(part$frag[wide], 1L, 3L), long, prefix = FALSE)
  drop <- live[!can & !live %in% at]
  groups$rules$empty[drop] <- TRUE
  has_rule <- unique(c(rules$group[!groups$rules$empty], keep))
  groups$agents <- groups$agents[groups$agents$group %in% has_rule, ,
                                 drop = FALSE]
  groups
}

# Whether each of `x` starts some of `paths` (`prefix`) or is held by one,
# looked up at the distinct lengths of `x` only.
reopen_runs_held <- function(x, paths, prefix) {
  if (length(x) == 0L) {
    return(logical())
  }
  size <- nchar(paths, "bytes")
  runs <- lapply(sort(unique(nchar(x, "bytes"))), function(g) {
    k <- if (prefix) as.integer(size >= g) else pmax(size - g + 1L, 0L)
    row <- rep(seq_along(paths), k)
    start <- if (prefix) rep(1L, length(row)) else sequence(k)
    substr(paths[row], start, start + g - 1L)
  })
  x %in% unlist(runs, use.names = FALSE)
}

# The rows for the reported Allows `at`, each with its pair's `control` and
# `decider`, the line deciding it: one per set of crawler classes
# (slash_open_rows()), naming four more Allows at most. The Allows whose
# pair holds on Google's merge alone (`cut`) get rows of their own, whose
# text says so (reopen_cut_text()), so that sentence never lands on an
# Allow that holds on both merges (ROBO-vuippbam). The rows go in line
# order, and where a set's plain and cut-only rows share a line, the plain
# one first, as order() keeps ties in place.
reopen_rows <- function(groups, at, control, decider,
                        cut = logical(length(at))) {
  line <- groups$rules$line[at]
  rows <- function(k, extra) {
    message <- function(value, lines, cap) {
      j <- match(lines[[1L]], line)
      reopen_message(value[[1L]], lines, cap, control[j], decider[j], extra)
    }
    slash_open_rows(groups, at[k], cap = 4L, message = message)
  }
  plain <- rows(which(!cut), "")
  only <- rows(which(cut), reopen_cut_text())
  out <- rbind(plain, only)
  out <- out[order(out$line), , drop = FALSE]
  rownames(out) <- NULL
  out
}

# The sentence a cut-only row adds: the pair holds where the User-agent
# value is cut to its token, not where it is compared whole. Google and
# Bing cut it (ROBO-vuippbam; robotstxt-cpp-bing DECISIONS 2026-11-16);
# Yandex compares the whole value (YDX-uawkbqtk).
reopen_cut_text <- function() {
  paste0(" Google and Bing cut a User-agent value at its first character ",
         "that a crawler name cannot hold, so they merge these groups; ",
         "readers that compare the whole value, such as Yandex, do not.")
}

# One row's text, in short sentences: the Allow `value` on `line[1]`, its
# control and the line `decider` deciding the control, then the lines of
# the row's other Allows, `cap` at most, then a count, then `extra` (a
# cut-only row's sentence). The witness shows as
# the control, `?q=` and the Allow's literal, each elided past 40 bytes
# (query_parameter_cap()), so the text is bounded whatever the file holds.
# A value is printable ASCII (url_safe_path() leaves out control bytes, and
# the canonical value escapes the rest), so it shows as is.
reopen_message <- function(value, line, cap, control, decider, extra = "") {
  control <- query_parameter_cap(control, 40L)
  witness <- paste0(control, "?q=",
                    query_parameter_cap(reopen_literal(value), 40L))
  paste0(sprintf(paste0(
    "The Allow on line %d ('%s') allows '%s'. The Disallow on line %d ",
    "blocks '%s'. The '*' at the start of the Allow also matches text in ",
    "the query."
  ), line[[1L]], query_parameter_cap(value, 40L), witness, decider, control),
  reopen_same_text(line[-1L], cap), extra,
  " You may not mean to allow URLs like this.")
}

# " The Allows on lines 4, 5, 6, 7 and 2 more do the same.": the lines of a
# row's other rules (`noun`, "Allow" or "Disallow"), `cap` at most, then a
# count, or "" when there are none.
reopen_same_text <- function(lines, cap, noun = "Allow") {
  if (length(lines) == 0L) {
    return("")
  }
  if (length(lines) == 1L) {
    return(sprintf(" The %s on line %d does the same.", noun, lines))
  }
  shown <- utils::head(lines, cap)
  sprintf(" The %ss on lines %s do the same.", noun,
          joined_and(as.character(shown), length(lines) - length(shown)))
}

# The opening of a stopped reopen check's rule_check_stopped row: what it
# looks for, with the file's count and its earliest skipped value.
reopen_stop_intro <- function(stop) {
  rules <- if (stop$found == 1L) {
    "1 Allow rule that opens with '*' or '/*' and then names a path"
  } else {
    sprintf("%d Allow rules that open with '*' or '/*' and then name a path",
            stop$found)
  }
  sprintf(paste0(
    "This file has %s, such as '%s'. For each one, the validator checks ",
    "whether it also matches inside a URL's query and so allows a URL that ",
    "a Disallow blocks without the query."
  ), rules, query_parameter_cap(stop$value, 40L))
}

# A Disallow whose pattern ends in a file type a page may load (`.js`,
# `.mjs`, `.cjs`, `.css`, `.json`, `.wasm`) can block the scripts, styles
# and data a page needs to show its content (ROBO-dwywkpes). Candidates
# (render_resource_candidates()) are read on a witness, the value as a
# file path (render_resource_witness()): `x` for each inner `*` first,
# then `y`, then `z` for a candidate an earlier filler left unreported, so
# another rule that happens to match one filler (`Allow: /x.js`) does not
# silence it. A candidate is reported only when, for every crawler class
# its group names, merged on the whole User-agent value and on Google's
# token, it is the line that decides the witness, so the witness is
# disallowed and no Allow wins it, and, with every candidate of the file
# left out, the witness comes out allowed: a broader rule that blocks the
# file anyway (`Disallow: /`, `Disallow: /assets/`) silences it
# (render_resource_reads()). The decisions are Google's matcher's, read by
# witness_pair_readings() within `budget` (slash_budget()) in line order,
# the later fillers and the removal reads on what is left. Candidates
# count as checked up to the first one whose reading did not finish; that
# one and every later one get no row, and the stop counts say so. One row
# per set of crawler classes, on the first User-agent line the check
# reads of the group holding the earliest one (slash_open_rows()), with
# the first rule's witness and four more lines at most, then a count. The
# lines include every other candidate that blocks a reported one's witness
# by itself (render_resource_named()), read within a second `budget`; a
# row whose reading of them did not fit is not checked, from its first
# reported candidate on, so no row names part of its lines. A
# cut body is not checked: a later rule could decide the witness. Returns
# slash_rows() with a `directive` column; when the budget cut candidates,
# its "stopped" attribute holds slash_stop()'s counts.
render_resource_diagnostics <- function(groups, written = NULL,
                                        budget = NULL) {
  groups <- slash_groups(groups)
  rules <- groups$rules
  at <- render_resource_candidates(rules)
  if (length(at) == 0L) {
    return(slash_rows(character()))
  }
  if (is.null(budget)) {
    budget <- slash_budget(rules, at)
  }
  read <- render_resource_reads(groups, at, written, budget)
  # Candidates count as checked in line order up to the first one whose
  # reading did not finish; a row past it would contradict the stop row.
  checked <- match(FALSE, read$finished, nomatch = length(at) + 1L) - 1L
  pair <- read$pair
  pair[seq_along(pair) > checked] <- NA_integer_
  hit <- which(!is.na(pair))
  witness <- render_resource_witness(rules$value[at[hit]],
                                     end_anchor_fillers()$path[pair[hit]])
  # The naming has a budget of its own, so readings that use theirs up
  # leave it whole; the work stays linear in the file.
  named <- render_resource_named(groups, at, hit, witness, written, budget)
  # A row whose other lines did not fit is not checked, from its first
  # reported candidate on (render_resource_whole()).
  if (named$n < length(hit)) {
    checked <- hit[[named$n + 1L]] - 1L
    hit <- hit[seq_len(named$n)]
  }
  hit_line <- rules$line[at[hit]]
  message <- function(value, line, cap) {
    k <- match(line, hit_line)
    more <- setdiff(rules$line[unlist(named$rules[k])], line)
    render_resource_message(value[[1L]],
                            c(line[[1L]], sort(c(line[-1L], unique(more)))),
                            cap, pair[hit][k[[1L]]])
  }
  out <- slash_open_rows(groups, at[hit], cap = 4L, message = message)
  attr(out, "stopped") <- slash_stop(rules, at, checked)
  out
}

# Indexes of `rules` that are rule_render_resource_blocked candidates: a
# non-empty Disallow whose canonical value is led by `/` or `*` and ends in
# a listed file type, in any case, then only a run of `*`, a final `$`, or
# a query with no `/` (`/*.js`, `/*.js*$`, `/*.css?*`). Only a type-wide
# value: its file name, the text after its last `/` (the whole value when
# it has none) up to the type's dot, is a run of `*` (`/*.js`,
# `/assets/*.css`, `*.json$`), so an exact file (`/push-worker.js`) or a
# named stem (`/js/main-*.js`, `/*.min.js`) is left out. The type sits in
# the path, so no `?` comes before it, nor a `=` or `&`, which are query
# text too: `/*?*.js`, `/q?f=*.css` and `/*a&b/*.js` name query text, not
# a file. Not a folder (`/js/`), a longer type (`/*.jsp`)
# or a path that goes on (`/*.json/y`). Nor one whose witness fails
# url_safe_path(): a dot segment, a stray `%` or a byte no URL carries.
render_resource_candidates <- function(rules) {
  value <- rules$value
  hit <- which(
    rules$type == "disallow" & !rules$empty &
      grepl(
        paste0("^(([/*][^?=&]*)?/)?[*]+[.](m?js|cjs|css|json|wasm)",
               "([*]*[$]?|[?][^/]*)$"), value,
        ignore.case = TRUE, useBytes = TRUE
      )
  )
  hit[url_safe_path(value[hit], render_resource_witness(value[hit]))]
}

# Each candidate value as the path of a file it blocks: without its final
# `$` and the run of `*` before it, which would push the type off the end
# (`/x.cssx`), then each inner `*` written `filler`, led by `/`
# (end_anchor_controls()). `/*.css*` gives `/x.css`, `/a.json?v=*` gives
# `/a.json?v=`. A bare trailing `?` stays (`/*.js?` gives `/x.js?`): it is a
# literal byte to Google's matcher, and no `?` comes before the type
# (render_resource_candidates()), so the path without it holds no `?` and
# the rule cannot match it.
render_resource_witness <- function(value, filler = "x") {
  end_anchor_controls(sub("[*]*[$]?$", "", value, useBytes = TRUE), filler)
}

# The filler readings of the candidates `at`, sharing `budget`: each filler
# reads, in line order, the candidates every earlier filler read and left
# unreported (render_resource_pass()). Returns list(pair, finished) as
# end_anchor_reads() does: `pair`, the first filler that passed (NA when
# none did), and `finished`, whether the candidate's reading is done.
render_resource_reads <- function(groups, at, written, budget) {
  fill <- end_anchor_fillers()$path
  rules <- groups$rules
  removed <- groups
  removed$rules$empty[at] <- TRUE
  pair <- rep(NA_integer_, length(at))
  finished <- rep(FALSE, length(at))
  todo <- seq_along(at)
  for (k in seq_along(fill)) {
    witness <- render_resource_witness(rules$value[at[todo]], fill[[k]])
    read <- render_resource_pass(groups, removed, at[todo], witness, written,
                                 budget)
    budget <- budget - read$spent
    pair[todo[read$ok]] <- k
    finished[todo[read$ok]] <- TRUE
    # The next filler reads only the candidates this one read and left.
    done <- seq_len(read$checked)
    todo <- todo[done][!read$ok[done]]
    # A perf shortcut only: with no candidate left, a later filler reads
    # nothing.
    if (length(todo) == 0L) {
      break
    }
  }
  # What the last filler read and left: every filler has read it.
  if (k == length(fill)) {
    finished[todo] <- TRUE
  }
  list(pair = pair, finished = finished)
}

# One filler's two readings of the candidates `at` on their `witness`
# paths, sharing `budget`: the first, within half of it, that the
# candidate decides the witness (so it is disallowed); the second, for
# those that pass, on `removed` (every candidate flagged empty), within the
# rest, that the witness comes out allowed. With none passing, the second
# reads nothing and spends nothing. Returns list(ok, checked, spent):
# `checked` the leading candidates both readings finished.
render_resource_pass <- function(groups, removed, at, witness, written,
                                 budget) {
  first <- witness_pair_readings(groups, at, witness, witness, "long",
                                 written, budget / 2, differ = FALSE,
                                 share = TRUE)
  ok <- logical(length(at))
  checked <- first$checked
  k <- which(seq_along(at) <= checked & first$ok)
  second <- witness_pair_readings(removed, at[k], witness[k], witness[k],
                                  "none", written, budget - first$spent,
                                  differ = FALSE, share = TRUE)
  ok[k] <- seq_along(k) <= second$checked & second$ok
  # The second reading can run out where the first did not (its share of
  # the budget between the merges differs): a candidate it did not reach
  # is not checked, so no later filler and no "every filler read it" marks
  # it finished without a row.
  if (second$checked < length(k)) {
    checked <- min(checked, k[[second$checked + 1L]] - 1L)
  }
  list(ok = ok, checked = checked, spent = first$spent + second$spent)
}

# The other candidates a row must name beside each reported one `hit`
# (indexes of `at`), whose witness is `witness`: every candidate of `at`
# held by a crawler class of the reported one's group, on the whole-value
# merge or on Google's, that blocks the witness by itself, read with every
# other candidate left out. A longer candidate can decide the witness of a
# shorter one that blocks it too (`/*.js$` beside `/*.js`, an identical
# repeat), so the lines a row names without them could leave the file
# blocked once they are gone. With them, it comes out allowed: what is
# left holds the rules that are no candidate, which allow it (the removal
# read), and candidates that do not block it by themselves, so the longest
# rule left that matches it is an Allow, or ties one. Reported candidates
# are taken in line order while their reads fit `budget`
# (render_resource_pairs()). Returns list(rules, n): `rules`, per reported
# candidate, the indexes of `groups$rules` to name beside it, and `n`, how
# many leading reported candidates were read, cut back so that no row is
# read in part (render_resource_whole()). With none reported, nothing is
# read, so no expander is built.
render_resource_named <- function(groups, at, hit, witness, written,
                                  budget) {
  if (length(hit) == 0L) {
    return(list(rules = list(), n = 0L))
  }
  agents <- groups$agents
  keys <- list(agents$uncut)
  if (!all(agents$uncut == agents$key)) {
    keys <- c(keys, list(agents$key))
  }
  head <- slash_rule_parts(groups$rules$type[at], groups$rules$value[at])$head
  set <- slash_open_sets(groups, groups$rules$group[at])
  n <- length(hit)
  owner <- integer()
  named <- integer()
  for (key in keys) {
    read <- render_resource_pairs(groups, key, at, hit, head, witness,
                                  written, budget, n, set)
    budget <- budget - read$spent
    n <- read$n
    owner <- c(owner, read$owner)
    named <- c(named, read$rule)
  }
  # Entries past `n` are left in: the caller reads the first `n` only.
  list(rules = unname(split(named, factor(owner, seq_along(hit)))),
       n = render_resource_whole(set[hit], n))
}

# One merge's reading for render_resource_named(), on `key`, of the first
# `n` reported candidates: the (reported, candidate) pairs of a class
# where the witness starts with the candidate's literal head `head`
# (slash_head_hits()), counted before they are built, so many candidates
# sharing a head build no more of them than `budget`; then those whose
# candidate matches the witness on a body of that candidate alone; then
# those where it blocks the witness by itself (render_resource_alone()).
# The candidates are crossed only with the classes of those `n`, and the
# rows that makes are counted against `budget` before they are built
# (render_resource_held()): a file whose candidates sit in groups naming
# many crawlers could otherwise build candidates times crawlers rows.
# `set` is each candidate's row (slash_open_sets()): a reported candidate
# of the same row is no pair. Returns list(owner, rule, n, spent): the
# pairs kept (`owner` indexing
# `hit`, `rule` indexing `groups$rules`), the reported candidates read
# whole, and the work done.
render_resource_pairs <- function(groups, key, at, hit, head, witness,
                                  written, budget, n, set) {
  rules <- groups$rules
  expand <- validation_token_expander(groups, key)
  rows <- expand(rules$group[at[hit[seq_len(n)]]])
  held <- render_resource_held(expand, rules$group[at], rows$class, budget)
  if (is.null(held$owner)) {
    return(list(owner = integer(), rule = integer(), n = 0L,
                spent = held$spent))
  }
  # A reported candidate of the same row is named anyway: it is looked at
  # only in a class that holds reported candidates of more than one row,
  # where it can be another row's (a perf filter beside `other` below, but
  # not one to drop for `!own`: that would leave out another row's).
  reported <- seq_along(at) %in% hit
  own <- reported[held$owner]
  rows_of <- tapply(set[held$owner][own], held$class[own],
                    function(s) length(unique(s)))
  mixed <- as.integer(names(rows_of)[rows_of > 1L])
  look <- !own | held$class %in% mixed
  held <- list(owner = held$owner[look], class = held$class[look],
               spent = held$spent)
  near <- slash_head_hits(held$owner, held$class, head[held$owner],
                          witness[rows$owner], rows$class)
  per <- numeric(n)
  if (length(near$row) > 0L) {
    sums <- rowsum(lengths(near$found), rows$owner[near$row])
    per[as.integer(rownames(sums))] <- sums[, 1L]
  }
  cost <- held$spent + cumsum(per)
  n <- sum(cost <= budget)
  spent <- if (n == 0L) held$spent else cost[[n]]
  k <- rows$owner[near$row] <= n
  pair_row <- rep(near$row[k], lengths(near$found[k]))
  pair_at <- unlist(near$found[k], use.names = FALSE)
  # A perf filter only: a reported candidate of the pair's own row (left
  # in above in a class holding more than one row) is in that row anyway,
  # and the message drops a named line the row already shows, so reading
  # it by itself would change no row, only spend the budget.
  from <- hit[rows$owner[pair_row]]
  other <- !(reported[pair_at] & set[pair_at] == set[from])
  pair_row <- pair_row[other]
  pair_at <- pair_at[other]
  one <- unique(pair_at)
  read <- wildcard_witness_decide(
    paste0("User-agent: witness\n", render_resource_lines(rules, at[one],
                                                          written), "\n"),
    match(pair_at, one), witness[rows$owner[pair_row]]
  )
  hit_pair <- !read$allowed
  alone <- render_resource_alone(groups, expand, at, rows, pair_row[hit_pair],
                                 at[pair_at[hit_pair]], witness, written,
                                 budget - spent)
  if (alone$n < n) {
    n <- alone$n
  }
  blocks <- alone$blocks
  list(owner = rows$owner[pair_row[hit_pair]][blocks],
       rule = at[pair_at[hit_pair]][blocks], n = n,
       spent = spent + alone$spent)
}

# Whether each candidate `rule` (indexes of `groups$rules`) blocks the
# witness of its pair's row (`pair_row`, indexing `rows`, the (reported,
# class) rows of `expand`) by itself: read by Google's matcher on the
# rules of the row's class that are no candidate and can match the witness
# (slash_split_bodies()), with the candidate added in file order. Those
# rules are crossed only with the rows' classes, counted against `budget`
# first (render_resource_held()). Rows are read whole reported candidates
# at a time while their body lines fit `budget`. Returns list(blocks, n,
# spent): `n`, the reported candidates before the first whose rows did not
# fit (Inf when all did).
render_resource_alone <- function(groups, expand, at, rows, pair_row, rule,
                                  witness, written, budget) {
  out <- list(blocks = logical(length(rule)), n = Inf, spent = 0)
  if (length(rule) == 0L) {
    return(out)
  }
  rules <- groups$rules
  others <- setdiff(which(!rules$empty), at)
  wanted <- unique(pair_row)
  held <- render_resource_held(expand, rules$group[others],
                               rows$class[wanted], budget)
  if (is.null(held$owner)) {
    out$n <- rows$owner[pair_row[[1L]]] - 1L
    out$spent <- held$spent
    return(out)
  }
  body <- slash_split_bodies(rules, list(rule = others[held$owner],
                                         class = held$class),
                             witness[rows$owner[wanted]], rows$class[wanted],
                             written, rows$owner[wanted],
                             budget - held$spent)
  body$spent <- held$spent + body$spent
  # Each kept row's rules, from the first position of each row that holds
  # any (rows that hold none have no start).
  at_row <- which(!is.na(body$start))
  row_of <- rep(at_row, diff(c(body$start[at_row], length(body$rule) + 1L)))
  by_row <- split(body$rule, factor(row_of, seq_len(body$rows)))
  # Each pair's body copies its row's lines: counted too, in pair order.
  t <- match(pair_row, wanted)
  kept <- t <= body$rows
  len <- numeric(length(t))
  len[kept] <- lengths(by_row)[t[kept]]
  cost <- body$spent + cumsum(len + 1)
  read <- kept & cost <= budget
  first <- match(FALSE, read)
  if (!is.na(first)) {
    out$n <- rows$owner[pair_row[[first]]] - 1L
    read <- seq_along(read) < first
  }
  out$spent <- if (any(read)) cost[[sum(read)]] else body$spent
  t <- t[read]
  # Taken once: subsetting `rule` inside the loop would cost pairs squared.
  picked <- rule[read]
  text <- vapply(seq_along(t), function(i) {
    lines <- sort(c(by_row[[t[[i]]]], picked[[i]]))
    paste0("User-agent: witness\n",
           paste0(render_resource_lines(rules, lines, written), "\n",
                  collapse = ""))
  }, "")
  found <- wildcard_witness_decide(text, seq_along(text),
                                   witness[rows$owner[pair_row[read]]])
  out$blocks[read] <- !found$allowed
  out
}

# How many of the leading reported candidates, the first `n` of those whose
# rows are `row` (in line order), a check can show: the most that leave no
# row in part, so a row whose naming did not finish is dropped whole, with
# every reported candidate after its first, and the stop row counts them.
# A row shows its own candidates' lines and the others they name, so one
# cut in part could leave out a line that blocks its file.
render_resource_whole <- function(row, n) {
  if (n >= length(row)) {
    return(n)
  }
  # Where each candidate's row ends, and how far the rows begun by each
  # position reach: the first `i` hold whole rows when that is `i`.
  last <- length(row) + 1L - match(row, rev(row))
  whole <- which(cummax(last)[seq_len(n)] == seq_len(n))
  if (length(whole) == 0L) 0L else max(whole)
}

# The (rule, class) rows of rules whose groups are `group` under `expand`,
# for the classes in `classes` only, as list(owner, class, spent) like the
# expander's (`owner` indexing `group`), `spent` their count. They are
# counted per distinct group first and built only when the count fits
# `budget`; otherwise `owner` is NULL and nothing is built.
render_resource_held <- function(expand, group, classes, budget) {
  wanted <- unique(group)
  rows <- expand(wanted)
  keep <- rows$class %in% classes
  by <- split(rows$class[keep], factor(rows$owner[keep], seq_along(wanted)))
  k <- match(group, wanted)
  count <- lengths(by)[k]
  spent <- sum(as.numeric(count))
  if (spent > budget) {
    return(list(owner = NULL, class = NULL, spent = spent))
  }
  list(owner = rep(seq_along(group), count),
       class = as.integer(unlist(by[k], use.names = FALSE)), spent = spent)
}

# Rule lines `rule` (indexes of `rules`) as a witness body holds them: as
# written (slash_written_rules()) when `written` is given, else the key and
# the canonical value.
render_resource_lines <- function(rules, rule, written) {
  if (is.null(written)) {
    return(paste0(ifelse(rules$type[rule] == "allow", "Allow", "Disallow"),
                  ":", rules$value[rule]))
  }
  written[rule]
}

# One row's text, in short sentences: the Disallow `value` on `line[1]`
# with its witness for filler `pair`, then the lines of the row's other
# Disallows, `cap` at most, then a count. The value and the witness are
# each elided past 40 bytes (query_parameter_cap()), so the text is
# bounded whatever the file holds. A value is printable ASCII
# (url_safe_path() leaves out control bytes, and the canonical value
# escapes the rest), so it shows as is.
render_resource_message <- function(value, line, cap, pair = 1L) {
  witness <- render_resource_witness(value, end_anchor_fillers()$path[pair])
  paste0(
    sprintf("The Disallow on line %d ('%s') blocks '%s'.", line[[1L]],
            query_parameter_cap(value, 40L),
            query_parameter_cap(witness, 40L)),
    reopen_same_text(line[-1L], cap, "Disallow"),
    " A page may need files like this to show its content. A crawler that ",
    "cannot get them may not see the page as users do. Check a rendered ",
    "page and the files it loads. You may block a tracking script or an ",
    "API on purpose."
  )
}

# The opening of a stopped render-resource check's rule_check_stopped row:
# what it looks for, with the file's count and its earliest skipped value,
# so the counting sentences' "the same problem" names that problem.
render_resource_stop_intro <- function(stop) {
  rules <- if (stop$found == 1L) {
    "1 Disallow rule that ends in a file type a page may load"
  } else {
    sprintf("%d Disallow rules that end in a file type a page may load",
            stop$found)
  }
  sprintf(paste0(
    "This file has %s (.js, .css, .json and the like), such as '%s'. For ",
    "each one, the validator checks whether the rule blocks a file that a ",
    "page may need to show its content."
  ), rules, query_parameter_cap(stop$value, 40L))
}

# A literal rule `P` with no trailing `/` or `$` also matches every path
# that starts with it (RFC 9309 section 2.2.2): `Disallow: /feed` matches
# `/feeds` too (ROBO-otomgbge). When the same crawlers' rules also list such
# a sibling `M` with the same type, the author may have read `P` as exact,
# and the row notes that `P` already matches it. `P` is a literal
# (slash_candidates()) not ending in `/`; `M` is a literal too, longer, led
# by `P`, and the byte after `P` is not `/` (a subpath is what `P/` names).
# For each `M`, `P` is the longest such rule of its type in each crawler
# class of `M`'s group (whole-value merge), the same rule in every class.
# It is reported only when, for every class `M`'s group names, merged on the
# whole User-agent value and on Google's token, Google's matcher reads `M`'s
# path with `M` left out (every rule of its type and value flagged empty, as
# render_resource_reads() does) and line `P`, or a rule of its type and
# value in a group the merge joins, decides it: so an Allow that
# would take over (`Allow: /feeds` beside the pair, `Allow: /fe*sx` beside
# `/feed` and `/feedsx`) silences it, and so does a longer rule of the same
# type. A later repeat of `M` in the class is not reported. Pairs of
# opposite type are not looked at. The reads go in passes, so that no rule
# left out in a pass is a prefix of another one's path
# (prefix_sibling_passes()). The work shares `budget` (slash_budget()):
# first the lookup of `P`, then the passes, each also costing the file's
# rules once; candidates count as checked in line order up to the first one
# whose reading did not finish, and the stop counts say so. A cut body is
# not checked: a later rule could decide a path. One row per set of crawler
# classes of `P`'s group (prefix_sibling_rows()), on the first `P` line,
# naming five pairs at most, then a count. Returns slash_rows(); when the
# budget cut candidates, its "stopped" attribute holds slash_stop()'s
# counts.
prefix_sibling_diagnostics <- function(groups, written = NULL,
                                       budget = NULL) {
  groups <- slash_groups(groups)
  rules <- groups$rules
  cand <- prefix_sibling_candidates(rules)
  at <- cand$at
  if (length(at) == 0L) {
    return(slash_rows(character()))
  }
  if (is.null(budget)) {
    budget <- slash_budget(rules, at)
  }
  look <- prefix_sibling_lookup(groups, cand, budget)
  budget <- budget - look$spent
  finished <- seq_along(at) <= look$n & is.na(look$stem)
  ok <- logical(length(at))
  todo <- which(!is.na(look$stem))
  pass <- prefix_sibling_passes(rules, at)
  left_out <- paste(rules$type, rules$value)
  # The reading names a deciding rule by its line: each rule reads as the
  # first line of its type and value, so a repeat of `P` in another group
  # that Google's cut merge joins, which decides as `P` does, confirms it.
  same <- groups
  same$rules$line <- rules$line[match(left_out, left_out)]
  for (k in split(todo, factor(pass[todo], unique(pass[todo])))) {
    # A pass builds its expanders and flags over the file's rules once.
    budget <- budget - nrow(rules)
    if (budget < 0) {
      break
    }
    removed <- same
    removed$rules$empty[left_out %in% left_out[at[k]]] <- TRUE
    value <- rules$value[at[k]]
    read <- witness_pair_readings(removed, look$stem[k], value, value, "long",
                                  written, budget, differ = FALSE,
                                  group = rules$group[at[k]], share = TRUE)
    budget <- budget - read$spent
    done <- seq_along(k) <= read$checked
    finished[k[done]] <- TRUE
    ok[k] <- done & read$ok
  }
  checked <- match(FALSE, finished, nomatch = length(at) + 1L) - 1L
  hit <- which(ok & seq_along(at) <= checked)
  out <- prefix_sibling_rows(groups, look$stem[hit], at[hit])
  attr(out, "stopped") <- slash_stop(rules, at, checked)
  out
}

# The candidates of prefix_sibling_diagnostics(): `at`, the literal rules
# (slash_candidates()) some literal rule of the same type not ending in `/`
# leads, anywhere in the file, in line order; `lit`, every literal rule;
# `key`, each literal's type and value; `chain`, the prefix chain of the
# distinct keys `ukey` (prefix_sibling_chain(), only the `/`-less ones
# pushed); and `top`, each of `at`'s longest such prefix, indexing `ukey`.
prefix_sibling_candidates <- function(rules) {
  lit <- slash_candidates(rules)
  key <- paste0(rules$type[lit], "\t", rules$value[lit])
  ukey <- unique(key)
  stem <- !endsWith(ukey, "/")
  chain <- prefix_sibling_chain(ukey, stem)
  top <- chain$top[match(key, ukey)]
  list(at = lit[!is.na(top)], lit = lit, key = key, ukey = ukey,
       chain = chain, top = top[!is.na(top)], stem = stem)
}

# For distinct strings `key`, the ones in `push` form chains of prefixes:
# `top`, for each string, the longest pushed string that is a proper prefix
# of it (an index of `key`, NA when none), and `depth`, how many pushed
# strings are. One scan in byte order with a stack, each string pushed and
# popped once: the strings a string leads sit right after it in that order,
# so a stack top that does not lead the current string leads no later one.
prefix_sibling_chain <- function(key, push) {
  n <- length(key)
  top <- rep(NA_integer_, n)
  depth <- integer(n)
  stack <- integer(n)
  h <- 0L
  for (i in order(key, method = "radix")) {
    while (h > 0L && !startsWith(key[[i]], key[[stack[[h]]]])) {
      h <- h - 1L
    }
    if (h > 0L) {
      top[[i]] <- stack[[h]]
      depth[[i]] <- h
    }
    if (push[[i]]) {
      h <- h + 1L
      stack[[h]] <- i
    }
  }
  list(top = top, depth = depth)
}

# Each candidate's `P` (prefix_sibling_diagnostics()), as list(stem, n,
# spent): `stem`, an index of `groups$rules` (NA when the candidate has
# none, or was not looked up), and `n`, the leading candidates looked up
# within `budget`, in line order. It walks each (candidate, class) row's
# prefix chain from the longest prefix down and takes the first held by a
# rule in that class, the earliest such line. It costs the (rule, class)
# rows of the rules that lead a candidate, then one unit per row per step
# of the walk, so a long chain of prefixes is paid for as it is walked.
prefix_sibling_lookup <- function(groups, cand, budget) {
  rules <- groups$rules
  at <- cand$at
  out <- list(stem = rep(NA_integer_, length(at)), n = 0L, spent = 0)
  expand <- validation_token_expander(groups, groups$agents$uncut)
  leads <- cand$stem & seq_along(cand$ukey) %in% cand$chain$top
  p_at <- cand$lit[leads[match(cand$key, cand$ukey)]]
  p_cost <- sum(as.numeric(slash_class_counts(expand, rules$group[p_at])))
  # Only the candidates whose classes fit are expanded; each step of the
  # walk below is counted as it is taken.
  n <- sum(p_cost + cumsum(slash_class_counts(expand, rules$group[at])) <=
             budget)
  if (n == 0L) {
    out$spent <- min(p_cost, budget)
    return(out)
  }
  spent <- p_cost
  p_rows <- expand(rules$group[p_at])
  p_key <- paste(p_rows$class, cand$key[match(p_at, cand$lit)][p_rows$owner],
                 sep = "\n")
  p_rule <- p_at[p_rows$owner]
  rows <- expand(rules$group[at[seq_len(n)]])
  found <- rep(NA_integer_, length(rows$owner))
  cur <- cand$top[rows$owner]
  repeat {
    todo <- which(is.na(found) & !is.na(cur) & rows$owner <= n)
    fits <- spent + seq_along(todo) <= budget
    if (!all(fits)) {
      n <- rows$owner[todo[[match(FALSE, fits)]]] - 1L
      todo <- todo[rows$owner[todo] <= n]
    }
    if (length(todo) == 0L) {
      break
    }
    spent <- spent + length(todo)
    k <- match(paste(rows$class[todo], cand$ukey[cur[todo]], sep = "\n"),
               p_key)
    found[todo] <- p_rule[k]
    cur[todo[is.na(k)]] <- cand$chain$top[cur[todo[is.na(k)]]]
  }
  out$n <- n
  out$spent <- spent
  if (n == 0L) {
    return(out)
  }
  keep <- rows$owner <= n
  rows <- list(owner = rows$owner[keep], class = rows$class[keep])
  found <- found[keep]
  taken <- at[seq_len(n)]
  # One `P` for every class, a candidate first of its type and value in
  # each, and the byte after `P` not `/`.
  first <- found[match(seq_len(n), rows$owner)]
  same <- !is.na(found) & !is.na(first[rows$owner]) &
    found == first[rows$owner] & slash_first(rules, taken, rows)
  good <- slash_every(rows$owner, same)
  size <- nchar(rules$value[first[good]], "bytes")
  good <- good[substr(rules$value[taken[good]], size + 1L, size + 1L) != "/"]
  out$stem[good] <- first[good]
  out
}

# Each candidate's pass for prefix_sibling_diagnostics(): its value's depth
# among the candidates' distinct values (how many of them are proper
# prefixes of it, prefix_sibling_chain()) and its type. In one pass no
# value is a prefix of another's (a prefix has a smaller depth), so the
# rules a pass leaves out match none of the other paths it reads.
prefix_sibling_passes <- function(rules, at) {
  value <- rules$value[at]
  distinct <- unique(value)
  depth <- prefix_sibling_chain(distinct, rep(TRUE, length(distinct)))$depth
  paste(depth[match(value, distinct)], rules$type[at])
}

# The rows of prefix_sibling_diagnostics() for the confirmed pairs (`stem`
# the `P` rules, `sibling` the `M` rules, indexes of `groups$rules`): one
# per set of crawler classes of `P`'s group (slash_open_sets()), on its
# first `P` line, listing every sibling of those `P` lines. Where a
# sibling's group names other crawlers than `P`'s, each sibling names its
# group's crawlers, so the row's "for the same crawlers" holds pair by
# pair; otherwise the row ends with `P`'s group's crawlers
# (slash_crawler_note()).
prefix_sibling_rows <- function(groups, stem, sibling) {
  if (length(stem) == 0L) {
    return(slash_rows(character()))
  }
  rules <- groups$rules
  o <- order(rules$line[stem], rules$line[sibling])
  stem <- stem[o]
  sibling <- sibling[o]
  signature <- slash_open_sets(groups, rules$group[stem])
  narrow <- signature != slash_open_sets(groups, rules$group[sibling])
  sets <- split(seq_along(stem), factor(signature, unique(signature)))
  first <- vapply(sets, `[[`, 0L, 1L)
  by_set <- vapply(sets, function(k) any(narrow[k]), NA)
  who <- prefix_sibling_who(groups$agents, rules$group[sibling])
  text <- vapply(sets, function(k) {
    prefix_sibling_message(rules$type[stem[k]], rules$value[stem[k]],
                           rules$line[stem[k]], rules$value[sibling[k]],
                           rules$line[sibling[k]],
                           if (any(narrow[k])) who[k] else NULL)
  }, "", USE.NAMES = FALSE)
  note <- slash_crawler_note(groups$agents, rules$group[stem[first]])
  note[by_set] <- ""
  slash_rows(
    rules$type[stem[first]], rules$line[stem[first]], paste0(text, note)
  )
}

# For each of `group`, the crawlers it names as a list ("'a'", "'a' and
# 'b'"), five at most, then a count; values the whole-value merge reads as
# one count once, as first written (slash_crawler_note()). "" for a group
# of only lines hiding a directive key glued onto their token, which name
# no crawler anyone meant (ROBO-bkzqgvai).
prefix_sibling_who <- function(agents, group) {
  named <- (agents$global | nzchar(agents$uncut)) & !agents$misnamed
  id <- paste(agents$group, ifelse(agents$global, "*", agents$uncut),
              sep = "\n")
  named <- named & !duplicated(id)
  by_group <- split(agents$crawler[named], agents$group[named])
  wanted <- unique(group)
  who <- vapply(by_group[as.character(wanted)], function(names) {
    names <- unique(names)
    if (length(names) == 0L) {
      return("")
    }
    shown <- sprintf("'%s'", ai_training_name(utils::head(names, 5L)))
    joined_and(shown, length(names) - length(shown))
  }, "", USE.NAMES = FALSE)
  who[match(group, wanted)]
}

# A sibling's value as a row shows it: past `cap` bytes, "..." and its last
# `cap - 4` bytes. A sibling starts with its `P`, so its tail is what tells
# the two apart. Values are printable ASCII (slash_candidates()).
prefix_sibling_tail <- function(x, cap = 40L) {
  n <- nchar(x, "bytes")
  long <- n > cap
  x[long] <- paste0("...", substr(x[long], n[long] - cap + 5L, n[long]))
  x
}

# One row's text: each `P` (its type, value and line) and the sibling it
# matches (value and line, and `who`, the sibling's crawlers, when given),
# five pairs at most, then a count. `P` is elided past 40 bytes
# (query_parameter_cap()) and a sibling keeps its tail
# (prefix_sibling_tail()), so the two never print alike. It says what `P`
# matches, calling no rule wrong, and suggests no rewrite (ROBO-dkkbwzur):
# `P$` together with `P/` would also stop matching `P`'s query URLs, as
# Google's `$` ends the match at the end of the path and query together.
prefix_sibling_message <- function(type, value, line, sib_value, sib_line,
                                   who = NULL, cap = 5L) {
  value <- query_parameter_cap(value, 40L)
  where <- if (is.null(who)) {
    sprintf("line %d", sib_line)
  } else {
    ifelse(nzchar(who), sprintf("line %d, for %s", sib_line, who),
           sprintf("line %d", sib_line))
  }
  sib <- sprintf("'%s' (%s)", prefix_sibling_tail(sib_value), where)
  shown <- utils::head(seq_along(sib), cap)
  more <- length(sib) - length(shown)
  rule <- paste0(
    " A rule with no trailing '/' or '$' matches every path that starts ",
    "with it (RFC 9309 section 2.2.2)."
  )
  if (length(unique(line)) == 1L) {
    noun <- if (type[[1L]] == "allow") "Allow" else "Disallow"
    listed <- if (length(sib) == 1L) "which is" else "which are"
    return(paste0(
      sprintf("The %s on line %d ('%s') also matches %s, %s listed ",
              noun, line[[1L]], value[[1L]],
              joined_and(sib[shown], more), listed),
      "separately for the same crawlers.", rule
    ))
  }
  pairs <- sprintf("line %d ('%s') matches %s", line[shown], value[shown],
                   sib[shown])
  paste0(
    "Rules for the same crawlers also match paths listed separately: ",
    joined_and(pairs, more), ".", rule
  )
}

# The opening of a stopped prefix-sibling check's rule_check_stopped row:
# what it looks for, with the file's count and its earliest skipped value.
prefix_sibling_stop_intro <- function(stop) {
  rules <- if (stop$found == 1L) {
    "1 rule whose path starts with a shorter rule of the same type"
  } else {
    sprintf("%d rules whose paths start with a shorter rule of the same type",
            stop$found)
  }
  sprintf(paste0(
    "This file has %s, such as '%s'. For each one, the validator checks ",
    "whether the shorter rule already matches its path for the same crawlers."
  ), rules, query_parameter_cap(stop$value, 40L))
}

wildcard_inheritance_message <- function(tokens, one_group, missing,
                                         full_block = FALSE, cap = 10L,
                                         exempt = FALSE, labels = NULL) {
  who <- wildcard_inheritance_who(tokens, one_group, labels)
  k <- nrow(missing)
  listed <- wildcard_rule_list(missing, cap)
  if (exempt) {
    return(wildcard_exempt_message(who, k, listed))
  }
  if (full_block) {
    text <- sprintf(
      paste0(
        "%s %s only %s, which %s `/`, so %s `User-agent: *` Allow %s may be ",
        "meant as %s and %s not apply to %s: %s. A stricter policy for a ",
        "named crawler may be deliberate."
      ),
      who$named, who$obey, who$where, who$disallow,
      if (k == 1L) "this" else "these", if (k == 1L) "rule" else "rules",
      if (k == 1L) "an exception" else "exceptions",
      if (k == 1L) "does" else "do", who$it, listed
    )
  } else {
    text <- sprintf(
      "%s %s only %s, so %s `User-agent: *` %s not apply to %s: %s.",
      who$named, who$obey, who$where,
      if (k == 1L) "this" else "these",
      if (k == 1L) "rule does" else "rules do", who$it, listed
    )
  }
  paste(text, paste0(
    "A crawler obeys only the groups that name it and ignores ",
    "`User-agent: *` once any group does; `User-agent: *` applies only to ",
    "crawlers no group names."
  ))
}

# The words an inheritance info row names its crawlers with: `named` (the
# agents, or the merged groups' labels), `several`, `where`, `obey`, `it`
# and `disallow` (the full-block verb).
wildcard_inheritance_who <- function(tokens, one_group, labels) {
  merged <- !is.null(labels)
  several <- length(tokens) > 1L || merged
  single <- one_group && !merged
  list(
    named = if (merged) labels else joined_and(tokens, 0L),
    several = several,
    where = if (single) "this group" else
      paste("the groups that name", if (several) "them" else "it"),
    obey = if (merged) "each obey" else if (several) "obey" else "obeys",
    it = if (several) "them" else "it",
    disallow = if (single) "disallows" else if (merged) "disallow" else
      "together disallow"
  )
}

# The info row of the crawlers that ignore `*` whether or not a group names
# them (ROBO-pbwijkdq): the `*` rules never applied to them.
wildcard_exempt_message <- function(who, k, listed) {
  sprintf(
    paste0("%s %s `User-agent: *` whether or not a group names %s (%s), ",
           "so %s never applied to %s: %s."),
    who$named, if (who$several) "ignore" else "ignores", who$it,
    if (who$several) "Google's special-case crawlers" else
      "one of Google's special-case crawlers",
    if (k == 1L) "this `User-agent: *` rule" else
      "these `User-agent: *` rules", who$it, listed
  )
}

# The wildcard_disallows_not_inherited message (ROBO-pbwijkdq): the lost `*`
# Disallows, whether the crawler's groups hold no Disallow at all, and what
# a named group does, without calling the loss a mistake.
wildcard_disallows_message <- function(tokens, one_group, lost, allow_only,
                                       cap = 10L) {
  several <- length(tokens) > 1L
  named <- if (several) {
    paste(toString(tokens[-length(tokens)]), "and", tokens[[length(tokens)]])
  } else {
    tokens
  }
  it <- if (several) "them" else "it"
  k <- nrow(lost)
  text <- sprintf(
    "%s %s only %s, so %s `User-agent: *` %s not apply to %s: %s.",
    named, if (several) "obey" else "obeys",
    if (one_group) "this group" else
      paste("the groups that name", it),
    if (k == 1L) "this" else "these",
    if (k == 1L) "Disallow does" else "Disallows do", it,
    wildcard_rule_list(lost, cap)
  )
  if (allow_only) {
    text <- paste(text, sprintf(
      "%s no Disallow, so %s nothing for %s.",
      if (one_group) "This group holds" else "These groups hold",
      if (one_group) "it blocks" else "they block", it
    ))
  }
  paste(text, sprintf(paste0(
    "A named group replaces `User-agent: *` for the crawlers it names ",
    "instead of adding to it (RFC 9309 section 2.2.1). If %s meant to add ",
    "to `User-agent: *`, repeat %s in %s."
  ), if (one_group) "the group was" else "the groups were",
  if (k == 1L) "this Disallow" else "these Disallows",
  if (one_group) "it" else "them"))
}

# The allow_reopens_wildcard_disallow message (ROBO-cufxicmz): each
# reopened path with the Allow that allows it and the `*` Disallow that
# disallows it, `cap` at most, without calling the opening a mistake.
wildcard_reopen_message <- function(tokens, one_group, found, cap = 10L) {
  several <- length(tokens) > 1L
  k <- nrow(found)
  shown <- seq_len(min(k, cap))
  show <- function(values) {
    vapply(values, function(value) render_validation_line(charToRaw(value)),
           "", USE.NAMES = FALSE)
  }
  listed <- toString(sprintf(
    paste0("%s (allowed by Allow: %s on line %d; disallowed for `*` by ",
           "Disallow: %s on line %d)"),
    show(found$path[shown]), show(found$allow_value[shown]),
    found$allow_line[shown], show(found$star_value[shown]),
    found$star_line[shown]
  ))
  if (k > cap) {
    listed <- sprintf("%s, and %d more", listed, k - cap)
  }
  sprintf(
    paste0("%s %s only %s, so Allows there reopen %s, which `User-agent: *` ",
           "disallows: %s. A named group replaces `User-agent: *` for the ",
           "crawlers it names instead of adding to it (RFC 9309 section ",
           "2.2.1). If %s meant to stay blocked for %s, add %s to %s longer ",
           "than the Allow matching %s."),
    joined_and(tokens, 0L), if (several) "obey" else "obeys",
    if (one_group) "this group" else
      paste("the groups that name", if (several) "them" else "it"),
    if (k == 1L) "this path" else "these paths", listed,
    if (k == 1L) "this path was" else "these paths were",
    if (several) "them" else "it",
    if (k == 1L) "a Disallow" else "Disallows",
    if (one_group) "this group" else "these groups",
    if (k == 1L) "the path" else "each path"
  )
}

# Rules as "Disallow: /a (line 2), Allow: /b (line 3)", `cap` at most, then
# "and N more".
wildcard_rule_list <- function(missing, cap = 10L) {
  k <- nrow(missing)
  shown <- seq_len(min(k, cap))
  items <- sprintf(
    "%s: %s (line %d)",
    ifelse(missing$type[shown] == "allow", "Allow", "Disallow"),
    vapply(missing$value[shown], function(value) {
      render_validation_line(charToRaw(value))
    }, "", USE.NAMES = FALSE),
    missing$line[shown]
  )
  listed <- toString(items)
  if (k > cap) {
    listed <- sprintf("%s, and %d more", listed, k - cap)
  }
  listed
}

# The parser's value is canonical: non-ASCII bytes are already %XX escapes,
# so an invisible leading character shows as its escaped UTF-8 bytes.
validation_invisible_prefixes <- c(
  "U+200B" = "%E2%80%8B",
  "U+FEFF" = "%EF%BB%BF"
)

validation_bom <- as.raw(c(0xef, 0xbb, 0xbf))

# UTF-32 and UTF-16 byte-order marks (ROBO-cvpkzckn). The UTF-32 ones come
# first: FF FE 00 00 also starts with the UTF-16LE mark, and the longer
# signature wins. A body shorter than four bytes is never read as UTF-32.
validation_wide_boms <- list(
  "utf-32le" = as.raw(c(0xff, 0xfe, 0x00, 0x00)),
  "utf-32be" = as.raw(c(0x00, 0x00, 0xfe, 0xff)),
  "utf-16le" = as.raw(c(0xff, 0xfe)),
  "utf-16be" = as.raw(c(0xfe, 0xff))
)

# The BOM-less heuristic: at least this many code units, and at least this
# share of them shaped as one ASCII character (its byte non-zero, the other
# bytes of the unit zero).
validation_wide_min_units <- 8L
validation_wide_min_share <- 0.9

# Bytes a UTF-16 or UTF-32 ASCII text may hold outside its zero bytes:
# printable ASCII, tab, LF and CR.
validation_wide_text_bytes <- as.raw(c(0x09, 0x0a, 0x0d, 0x20:0x7e))

# The UTF-16 or UTF-32 encoding a body's bytes point to, as
# list(signature, basis), or NULL. A full byte-order mark is "bom"; without
# one, "byte_pattern" is a heuristic over the first `content_check_bytes`
# bytes, which only ASCII text in that encoding passes, so a NUL-cut rule,
# control bytes or binary data is never named. `cut` says the window does not
# end where the file does (a body cut at max_bytes, or one longer than the
# window), so a partial code unit at its end is dropped instead of refusing
# the body.
validation_encoding_signature <- function(bytes, cut = FALSE) {
  n <- length(bytes)
  for (name in names(validation_wide_boms)) {
    bom <- validation_wide_boms[[name]]
    if (n >= length(bom) && identical(bytes[seq_along(bom)], bom)) {
      return(list(signature = name, basis = "bom"))
    }
  }
  window <- bytes[seq_len(min(n, content_check_bytes))]
  cut <- cut || n > content_check_bytes
  if (any(window == as.raw(0)) &&
        all(window[window != as.raw(0)] %in% validation_wide_text_bytes)) {
    for (shape in list(c("utf-32le", 4L, 1L), c("utf-32be", 4L, 4L),
                       c("utf-16le", 2L, 1L), c("utf-16be", 2L, 2L))) {
      width <- as.integer(shape[[2L]])
      if (validation_wide_pattern(window, width, as.integer(shape[[3L]]),
                                  cut)) {
        return(list(signature = shape[[1L]], basis = "byte_pattern"))
      }
    }
  }
  NULL
}

# Whether `window`, read as code units of `width` bytes, is mostly units with
# a non-zero byte at `at` and zero bytes elsewhere.
validation_wide_pattern <- function(window, width, at, cut) {
  n <- length(window)
  if (cut) {
    n <- n - n %% width
  } else if (n %% width != 0L) {
    return(FALSE)
  }
  units <- n %/% width
  if (units < validation_wide_min_units) {
    return(FALSE)
  }
  grid <- matrix(as.integer(window[seq_len(n)]), nrow = width)
  shaped <- grid[at, ] != 0L & colSums(grid[-at, , drop = FALSE]) == 0L
  mean(shaped) >= validation_wide_min_share
}

# The message of the utf16_or_utf32_encoding warning.
validation_encoding_signature_message <- function(found) {
  label <- c(
    "utf-16le" = "UTF-16LE", "utf-16be" = "UTF-16BE",
    "utf-32le" = "UTF-32LE", "utf-32be" = "UTF-32BE"
  )[[found$signature]]
  evidence <- if (identical(found$basis, "bom")) {
    sprintf("The body starts with a %s byte-order mark", label)
  } else {
    sprintf(
      paste0("The byte pattern suggests %s text (heuristic; the intended ",
             "encoding cannot be known)"),
      label
    )
  }
  paste0(
    evidence, "; robots.txt must be UTF-8, so re-save it as UTF-8 ",
    "(RFC 9309 section 2.3)."
  )
}

# The message of the byte_order_mark warning (ROBO-wjdzqtcu): what a leading
# BOM costs. Google skips it (src/robots.cc utf_bom); Bing Webmaster Tools'
# tester, given it as text (U+FEFF in pasted input, not a served file), read
# it as part of line 1 (design/engine-disagreements.md, "A leading UTF-8
# BOM"), which makes that line malformed to it. The message says what that
# tester did, so it reads Bing's line kinds (`bing`, bing_line_kinds() of
# `raw_lines`), not Google's parse: the mark is blamed for a loss only when,
# without it, Bing would read line 1 as a User-agent line naming a crawler or
# a Sitemap line naming a URL. An Allow or Disallow line there applies to no
# crawler either way (rule_without_user_agent), so it loses nothing. What a
# lost User-agent line costs follows design/robotstxtbing-v2-spec.md section
# 9.3: blank, comment and malformed lines are transparent, a User-agent line
# naming a crawler before any rule stacks into the group, and a Sitemap,
# Crawl-delay or unknown field ends that stacked run (rule 2a). What the lost
# line costs the crawler it names is said only for a crawler Bing's tester
# evaluates (bing_supported_profiles_v1(): bingbot, adidxbot; matched on the
# whole value, ASCII case folded) that no later User-agent line names. Its
# profile's group selection decides it (robotstxtbing src/selection.h):
# bingbot (exact_else_wildcard) falls to the `*` group when the file has
# one, which can change Bing's decision for it even when its own group held
# no rule; adidxbot (exact_only) has no `*` fallback, so it is left with no
# group and allowed everything. Any other crawler gets no such claim. On a
# body cut at max_bytes (`truncated`), a
# statement resting on what the lines read do not hold says the rest was not
# read, as prefix_rule_state_sentence() does. `second` is TRUE when a second
# mark follows on line 1; the misplaced_byte_order_mark row says what that
# line loses. Yandex is not named: its analyzer's served-file reading is under
# re-review. Bingbot and AdIdxBot obey misspelled field names (`crawlers`,
# bing_crawler_kinds(); ROBO-tteivedo), so line 1 and the lines after it are
# read as the crawler line 1 names reads them, as Bingbot, whose names are
# the more, for `*`, and canonically for any other crawler; a misspelled line
# 1 says whose reading that is.
byte_order_mark_message <- function(raw_lines, bing, crawlers, second,
                                    truncated = FALSE) {
  lead <- paste0(
    "A UTF-8 byte-order mark starts the file. Google's parser skips it, but ",
    "Bing Webmaster Tools' tester, given the mark as text, read it as part ",
    "of line 1"
  )
  advice <- " Save the file as UTF-8 without a byte-order mark."
  blank <- as.raw(c(0x20, 0x09))
  trim <- function(b) {
    keep <- which(!b %in% blank)
    if (length(keep) == 0L) raw() else b[keep[[1L]]:keep[[length(keep)]]]
  }
  # A line's name (lower-cased) and value, as Bing's lexer splits it: cut at
  # `#`, name before the first colon, each trimmed of blanks.
  split_field <- function(b) {
    b <- b[seq_len(match(as.raw(0x23), b, nomatch = length(b) + 1L) - 1L)]
    colon <- match(as.raw(0x3a), b, nomatch = 0L)
    list(name = ascii_lower_raw_v1(trim(b[seq_len(max(colon - 1L, 0L))])),
         value = if (colon > 0L) trim(b[-seq_len(colon)]) else raw())
  }
  first <- if (length(raw_lines) > 0L) raw_lines[[1L]][-(1:3)] else raw()
  line1 <- split_field(first)
  named <- length(line1$value) > 0L
  reading <- if (identical(line1$value, charToRaw("*"))) {
    "bingbot"
  } else {
    bing_agent_reading(line1$value)
  }
  kind <- bing_line_kinds(list(first), reading)
  plain <- bing_line_kinds(list(first))
  # A misspelled Disallow binds no crawler on line 1, whoever obeys it.
  if (identical(bing_line_kinds(list(first), "bingbot"), "rule")) {
    kind <- "rule"
  }
  bing <- if (is.null(crawlers[[reading]])) bing else crawlers[[reading]]
  misspelled <- named && plain != "agent" &&
    bing_line_kinds(list(first), "bingbot") == "agent"
  both <- misspelled && bing_line_kinds(list(first), "adidxbot") == "agent"
  obey <- if (both) "Bingbot and AdIdxBot obey" else "Bingbot obeys"
  whose <- if (misspelled && kind == "agent" && !second) {
    sprintf(" Of Bing's crawlers, only %s this misspelled `User-agent`.",
            obey)
  }
  hedge <- FALSE
  cost <- if (second) {
    paste0(", where a second byte-order mark follows it; the ",
           "misplaced_byte_order_mark row says what that line loses.")
  } else if (identical(kind, "agent") && named) {
    # The later User-agent lines Bing reads as naming a crawler, and their
    # values.
    later <- which(bing == "agent")
    later <- later[later > 1L]
    values <- lapply(raw_lines[later], function(b) split_field(b)$value)
    later <- later[lengths(values) > 0L]
    values <- values[lengths(values) > 0L]
    # What Bing reads next decides what the group line 1 started keeps: a
    # rule, a User-agent line stacking into it, or one after an end line,
    # which starts a group of its own.
    rules <- which(bing == "rule")
    stop_at <- min(c(rules[rules > 1L], later, Inf))
    sealed <- is.finite(stop_at)
    after <- if (!sealed) {
      "none"
    } else if (bing[[stop_at]] == "rule") {
      "rule"
    } else if (any(bing[seq_len(stop_at - 1L)][-1L] == "end")) {
      "none"
    } else {
      "agent"
    }
    key <- ascii_lower_raw_v1(line1$value)
    # The Bing profile line 1 names, matched as the backend matches it (the
    # whole value, ASCII case folded, and for bingbot also the token followed
    # by `/`, a space or `*`: rule B2, robotstxtbing 0.2.0, ROBO-mtjcdmjm),
    # and its group selection mode; NA for `*` and for any crawler Bing's
    # tester does not evaluate.
    profiles <- bing_supported_profiles_v1()
    names_profile <- function(value, k) {
      v <- ascii_lower_raw_v1(value)
      t <- ascii_lower_raw_v1(charToRaw(profiles$accepted_token[[k]]))
      n <- length(t)
      identical(v, t) ||
        (profiles$group_selection[[k]] == "exact_or_suffix_else_wildcard" &&
           length(v) > n && identical(v[seq_len(n)], t) &&
           v[[n + 1L]] %in% charToRaw("/ *"))
    }
    hit <- vapply(seq_len(nrow(profiles)), function(k) {
      names_profile(line1$value, k)
    }, NA)
    mode <- if (any(hit)) profiles$group_selection[hit][[1L]] else NA
    elsewhere <- any(hit) && any(vapply(values, function(v) {
      names_profile(v, which(hit)[[1L]])
    }, NA))
    star <- any(vapply(values, identical, NA, as.raw(0x2a)))
    alone <- !is.na(mode) && !elsewhere
    fallback <- isTRUE(mode %in% c("exact_else_wildcard",
                                     "exact_or_suffix_else_wildcard"))
    # A suffixed value (`bingbot/2.0`) is named by the profile's token.
    shown <- line1$value
    if (any(hit)) {
      token <- charToRaw(profiles$accepted_token[hit][[1L]])
      if (!identical(key, ascii_lower_raw_v1(token))) shown <- token
    }
    crawler <- paste0("`", validation_prefix_key_shown(shown), "`")
    falls <- if (alone && fallback && star) {
      sprintf(", and %s now falls to the `*` group", crawler)
    } else if (alone && !fallback) {
      sprintf(paste0(", and %s takes no group's rules (Bing gives it no ",
                     "`*` fallback), so it is allowed everything"), crawler)
    } else {
      ""
    }
    # A rule, a `*` group or another line naming the crawler may lie past
    # the cut.
    hedge <- truncated && (!sealed || alone)
    lost <- ", so for that tester the User-agent line is lost"
    if (after == "rule") {
      paste0(lost, ": its group names no crawler and its rules apply to ",
             "none", falls, ".")
    } else if (after == "agent") {
      paste0(lost, ": its group names only the crawlers of the User-agent ",
             "lines after it", falls, ".")
    } else if (alone && !fallback) {
      sprintf(paste0("%s, but its group holds no rule there and Bing gives ",
                     "%s no `*` fallback, so it stays allowed everything ",
                     "and no rule changes."), lost, crawler)
    } else if (alone && star) {
      sprintf(paste0("%s: its group holds no rule there, but %s now falls ",
                     "to the `*` group."), lost, crawler)
    } else if (alone) {
      sprintf(paste0("%s, but its group holds no rule there and the file ",
                     "has no `*` group, so %s stays allowed everything and ",
                     "no rule changes."), lost, crawler)
    } else if (is.na(mode) && !identical(line1$value, as.raw(0x2a))) {
      # A crawler Bing's tester does not evaluate: no claim about it.
      paste0(lost, ", but its group holds no rule there.")
    } else {
      paste0(lost, ", but its group holds no rule there, so no rule ",
             "changes.")
    }
  } else if (identical(kind, "end") && named &&
               identical(line1$name, charToRaw("sitemap"))) {
    ", so for that tester the Sitemap line is lost."
  } else if (identical(kind, "rule")) {
    label <- if (identical(line1$name, charToRaw("allow"))) "an Allow" else
      "a Disallow"
    sprintf(paste0(
      "; line 1 holds %s line before any User-agent line, which applies ",
      "to no crawler with or without the mark (rule_without_user_agent), so ",
      "the mark loses nothing now, but a User-agent or Sitemap line put ",
      "there would be lost."
    ), label)
  } else if (misspelled) {
    sprintf(paste0(
      "; even without the mark, this line would bind no crawler for that ",
      "tester: only %s this misspelled `User-agent`, and it names %s, so ",
      "nothing is lost now, but a User-agent or Sitemap line put there ",
      "would be."
    ), obey, if (both) "neither" else "another crawler")
  } else {
    paste0("; even without the mark, that tester would read no crawler ",
           "name, rule or sitemap on line 1, so nothing is lost now, but a ",
           "User-agent or Sitemap line put there would be.")
  }
  paste0(lead, cost, whose,
         if (hedge) " The body was cut, and lines past the cut were not read.",
         advice)
}

# Where a BOM starts a line's content, after the ASCII blanks the parser
# strips (SP, HT, VT, FF), or 0 when none does. `skip_start` passes over the
# byte-0 BOM the parser itself skips.
misplaced_bom_offset <- function(line, skip_start) {
  first <- if (skip_start) 4L else 1L
  n <- length(line)
  while (first <= n &&
           line[[first]] %in% as.raw(c(0x20, 0x09, 0x0b, 0x0c))) {
    first <- first + 1L
  }
  # Indexing past the end of a raw vector gives 00, so a short tail never
  # equals the BOM.
  if (identical(line[first:(first + 2L)], validation_bom)) first else 0L
}

misplaced_bom_lines <- function(raw_lines, has_bom) {
  found <- vapply(seq_along(raw_lines), function(i) {
    misplaced_bom_offset(raw_lines[[i]], i == 1L && has_bom) > 0L
  }, logical(1L))
  which(found)
}

# The directive a misplaced BOM hides, learned by parsing the line again
# without it.
misplaced_bom_hidden <- function(line, skip_start) {
  at <- misplaced_bom_offset(line, skip_start)
  rest <- validation_raw_slice(line, at + 3L, length(line))
  # The binding reports at least one line, even for an empty `rest`.
  parsed <- robotstxtr_validation_parse_(rest)
  type <- parsed$type[[1L]]
  labels <- c(
    "user-agent" = "User-agent", allow = "Allow", disallow = "Disallow",
    sitemap = "Sitemap"
  )
  message <- paste0(
    "A UTF-8 byte-order mark starts this line; the Google-compatible parser ",
    "skips one only at the start of the file, so here it is part of the key."
  )
  if (!type %in% names(labels)) {
    if (isTRUE(parsed$is_comment[1L])) {
      message <- paste0(message, " This comment line is read as an active ",
                        "line.")
    }
    return(list(directive = NA_character_, message = message))
  }
  hidden <- sprintf(" This %s line is not read", labels[[type]])
  tail <- if (identical(type, "user-agent")) {
    paste0(": the parser starts no group here, so the lines after it stay ",
           "with the group before it, or with no group, until the next ",
           "User-agent line.")
  } else {
    "."
  }
  list(directive = type, message = paste0(message, hidden, tail))
}

# Whether a rule value (`bytes`) can match a URL path, which starts with `/`:
# an empty one, or one that opens with neither `/` nor `*`, never does.
rule_value_leads <- function(bytes) {
  length(bytes) > 0L && bytes[[1L]] %in% charToRaw("/*")
}

rule_value_diagnostics <- function(value, written = charToRaw(value)) {
  bytes <- charToRaw(value)
  found <- list()
  if (!rule_value_leads(bytes)) {
    message <- paste0(
      "Pattern does not start with '/' or '*'; URL paths always start ",
      "with '/', so this rule never matches."
    )
    for (code_point in names(validation_invisible_prefixes)) {
      prefix <- charToRaw(validation_invisible_prefixes[[code_point]])
      if (length(bytes) >= length(prefix) &&
            identical(bytes[seq_along(prefix)], prefix)) {
        message <- paste0(
          message, " It starts with an invisible character (", code_point,
          ")."
        )
      }
    }
    found[[length(found) + 1L]] <- list(
      code = "rule_missing_leading_slash", message = message
    )
  }
  dollars <- which(bytes == charToRaw("$"))
  if (any(dollars < length(bytes))) {
    found[[length(found) + 1L]] <- list(
      code = "rule_inner_dollar",
      message = paste0(
        "'$' marks the end of the URL only as the last character; here it ",
        "matches a literal '$'."
      )
    )
  }
  # The parser trims a value's edges, so a space, tab, VT or FF left here is
  # interior (ROBO-dlgeqluf). Bytes, not a [[:space:]] class, so the locale
  # cannot change the answer.
  if (any(bytes %in% as.raw(c(0x20, 0x09, 0x0b, 0x0c)))) {
    found[[length(found) + 1L]] <- list(
      code = "rule_inner_whitespace",
      message = paste0(
        "Pattern holds a raw space or other whitespace; crawlers request it ",
        "percent-encoded (a space is %20), so this rule matches no URL they ",
        "send."
      )
    )
  }
  # ROBO-rrzsktxc: a control byte in the value is a hazard no other code owns.
  # The parser has already cut the value at a NUL, at a `#` and at the line
  # buffer, so only bytes the parser reads reach this check.
  controls <- bytes[bytes %in% validation_control_bytes]
  if (length(controls) > 0L) {
    found[[length(found) + 1L]] <- list(
      code = "rule_control_character",
      message = rule_control_character_message(controls)
    )
  }
  # ROBO-areyzfoy: RFC 3986 bars `{`, `|` and `}` from a URI, so a client that
  # encodes one sends its escape, which the matchers do not match. One byte
  # pass; the placeholder regex runs only when one of the bytes is held. A
  # value written as a full URL gets rule_missing_leading_slash alone, since it
  # matches no URL path and a raw byte adds nothing. The placeholder is quoted
  # from `written`, the value as the author wrote it.
  unencoded <- bytes[bytes %in% validation_unencoded_bytes]
  if (length(unencoded) > 0L &&
        !grepl("^[Hh][Tt][Tt][Pp][Ss]?://", value, useBytes = TRUE)) {
    found[[length(found) + 1L]] <- list(
      code = "rule_unencoded_character",
      message = rule_unencoded_character_message(
        unencoded, rule_unencoded_placeholder(written)
      )
    )
  }
  escaped <- rule_escaped_unreserved_diagnostic(value)
  if (!is.null(escaped)) {
    found[[length(found) + 1L]] <- escaped
  }
  dot_segment <- rule_dot_segment_diagnostic(value)
  if (!is.null(dot_segment)) {
    found[[length(found) + 1L]] <- dot_segment
  }
  found
}

# ASCII control bytes a rule value may not hold (ROBO-rrzsktxc). RFC 9309
# section 2.2 excludes 0x00-0x20 from a path pattern. NUL is read by nul_byte
# and rule_cut_by_nul, tab, VT and FF by rule_inner_whitespace, and CR and LF
# end a line; DEL (0x7F) is allowed by the RFC's %x24-7F range.
validation_control_bytes <- as.raw(c(0x01:0x08, 0x0e:0x1f))

# The bytes no URL in a value may hold: those control bytes, space, tab, VT,
# FF and DEL. A full-URL rule value holding one is no URL
# (rule_full_url_bytes()), and a Sitemap value holding one is
# invalid_sitemap_url (sitemap_value_precheck(), ROBO-ujuviczh), though the
# WHATWG parse would escape it or drop the tab.
url_blank_control_bytes <- c(
  validation_control_bytes, as.raw(c(0x20, 0x09, 0x0b, 0x0c, 0x7f))
)

# At most one finding per rule line, naming up to ten distinct control bytes
# as \xNN in ascending order (ROBO-rrzsktxc). `controls` holds raw bytes.
rule_control_character_message <- function(controls) {
  bytes <- sort(unique(as.integer(controls)))
  cap <- 10L
  k <- length(bytes)
  listed <- toString(sprintf("\\x%02X", bytes[seq_len(min(k, cap))]))
  if (k > cap) {
    listed <- sprintf("%s, and %d more", listed, k - cap)
  }
  lead <- if (k == 1L) {
    "Pattern holds the control byte "
  } else {
    "Pattern holds control bytes "
  }
  paste0(
    lead, listed, ". ",
    "RFC 9309 section 2.2 excludes control bytes from a path pattern, and RFC ",
    "3986 bars them from a URL, so crawlers request them percent-encoded; ",
    "Google's matcher compares the pattern as written, so this rule matches ",
    "no URL they send."
  )
}

# ROBO-areyzfoy: the raw bytes RFC 3986 bars from a URI that a rule value may
# hold, `{`, `|` and `}`, in ascending byte order.
validation_unencoded_bytes <- as.raw(c(0x7b, 0x7c, 0x7d))

# The first unfilled template placeholder in the canonical value: `{{name}}`
# (inner blanks allowed) or `*|NAME|*`, or NULL. Each alternative starts on
# its own opening bytes and holds no nested quantifier, so the scan stays
# linear (ROBO-dbvmxcfw). The `*` of `*|NAME|*` is a wildcard; its `|` is the
# raw byte the rule holds.
validation_unencoded_placeholder_pattern <- paste0(
  "\\{\\{[^{}]*\\}\\}|",
  "\\*\\|[A-Za-z0-9_]+\\|\\*"
)

# The placeholder's text as `written` holds it, quoted by rule_message_text().
rule_unencoded_placeholder <- function(written) {
  text <- rawToChar(written)
  hit <- regexpr(validation_unencoded_placeholder_pattern, text,
                 perl = TRUE, useBytes = TRUE)
  if (hit < 0L) {
    return(NULL)
  }
  start <- as.integer(hit)
  rule_message_text(written[start + seq_len(attr(hit, "match.length")) - 1L])
}

# Bytes as text for a message: a byte below 0x20, DEL, a non-ASCII byte and a
# `'` (which would end a quoted item) are written \xNN, so the message stays
# ASCII whatever the file held. Used for quoted placeholders (ROBO-areyzfoy).
rule_message_text <- function(bytes) {
  codes <- as.integer(bytes)
  plain <- codes >= 0x20L & codes < 0x7fL & codes != 0x27L
  shown <- character(length(codes))
  shown[plain] <- rawToChar(as.raw(codes[plain]), multiple = TRUE)
  shown[!plain] <- sprintf("\\x%02X", codes[!plain])
  paste(shown, collapse = "")
}

# At most one finding per rule line: each distinct raw byte with its escape,
# in ascending byte order, as `'{' (%7B)`. `unencoded` holds raw bytes;
# `placeholder` is rule_unencoded_placeholder()'s hit or NULL. Three bytes are
# possible, so the ten-item cap of rule_control_character_message() never
# binds and is not repeated here.
rule_unencoded_character_message <- function(unencoded, placeholder = NULL) {
  bytes <- sort(unique(as.integer(unencoded)))
  chars <- rawToChar(as.raw(bytes), multiple = TRUE)
  listed <- toString(sprintf("'%s' (%%%02X)", chars, bytes))
  one <- length(bytes) == 1L
  lead <- if (one) {
    "Pattern holds the raw character "
  } else {
    "Pattern holds raw characters "
  }
  paste0(
    lead, listed, ".",
    if (!is.null(placeholder)) {
      paste0(" '", placeholder, "' looks like an unfilled template ",
             "placeholder, so the rule matches no filled-in value.")
    },
    " RFC 3986 bars ", if (one) "this character" else "these characters",
    " from a URI, so a client that encodes one sends its %XX escape, which ",
    "this rule does not match: the package's Google, Bing and Yandex ",
    "matchers compare the rule as written, so it matches only a URL that ",
    "carries the raw character."
  )
}

# RFC 3986 section 2.3 unreserved characters. RFC 9309 section 2.2.2 decodes
# their escapes before matching; Google's matcher compares the escape as
# written, so a rule's '%7E' never matches a URL's '~'.
validation_unreserved_bytes <- as.integer(charToRaw(paste(
  c(LETTERS, letters, 0:9, "-", ".", "_", "~"), collapse = ""
)))

# At most one finding per rule, naming each distinct escape (up to ten).
# Escapes are read left to right without overlap, so '%257E' is the escape
# '%25' and a literal '7E'. Returns a finding or NULL.
rule_escaped_unreserved_diagnostic <- function(value) {
  escapes <- regmatches(
    value, gregexpr("%[0-9A-Fa-f]{2}", value, useBytes = TRUE)
  )[[1L]]
  codes <- strtoi(substr(escapes, 2L, 3L), 16L)
  hit <- codes %in% validation_unreserved_bytes
  escapes <- unique(escapes[hit])
  if (length(escapes) == 0L) {
    return(NULL)
  }
  chars <- rawToChar(
    as.raw(strtoi(substr(escapes, 2L, 3L), 16L)), multiple = TRUE
  )
  if (length(escapes) == 1L) {
    message <- sprintf(
      paste0(
        "'%s' escapes the unreserved character '%s'. Google matches it only ",
        "against '%s' in the URL, never against '%s', though RFC 9309 ",
        "section 2.2.2 decodes it."
      ),
      escapes, chars, escapes, chars
    )
  } else {
    cap <- 10L
    k <- length(escapes)
    items <- sprintf("'%s' for '%s'", escapes, chars)[seq_len(min(k, cap))]
    listed <- toString(items)
    if (k > cap) {
      listed <- sprintf("%s, and %d more", listed, k - cap)
    }
    message <- paste0(
      "These escapes stand for unreserved characters: ", listed, ". Google ",
      "matches each only against the same escape in the URL, never against ",
      "the character, though RFC 9309 section 2.2.2 decodes them."
    )
  }
  if (rule_escaped_dot_segment(value)) {
    message <- paste(message, validation_escaped_dot_sentence)
  }
  list(code = "rule_escaped_unreserved", message = message)
}

# ROBO-zaiepmdx: added to rule_escaped_unreserved's message when the value
# holds a whole escaped dot segment (rule_escaped_dot_segment()). Chrome, Node
# fetch and curl 8.13.0 and later remove it, and url_normalization = "whatwg"
# does too; the default "rfc3986" keeps it (design/adr/0002).
validation_escaped_dot_sentence <- paste0(
  "An escaped '%2E' that is a whole path segment is a dot segment: Chrome, ",
  "Node fetch and curl/libcurl 8.13.0 and later remove it before requesting, ",
  "so they never send it; the v1 evaluators' url_normalization = \"whatwg\" ",
  "removes it too, while their default \"rfc3986\" keeps it."
)

# ROBO-zaiepmdx: a whole segment `%2E`, `.%2E`, `%2E.` or `%2E%2E` in either
# case, after a `/` and before a `/`, a `?` or a final `$`, in a value led by
# `/`, read up to its first `?` or `*`, with the bounds of
# rule_dot_segment_diagnostic() (ROBO-rnjfbhvn): an unbounded end (`/a/%2E`)
# is no hit.
# One anchored grepl with no nested quantifier keeps the cost linear
# (ROBO-dbvmxcfw). Returns TRUE or FALSE.
rule_escaped_dot_segment <- function(value) {
  startsWith(value, "/") &&
    grepl("^[^?*]*/(%2[Ee]([.]|%2[Ee])?|[.]%2[Ee])(/|[?]|[$]$)", value,
          useBytes = TRUE)
}

# ROBO-rnjfbhvn: a literal `.` or `..` path segment, which RFC 3986 section
# 5.2.4 and WHATWG URL parsing remove before a request. The scan reads the
# canonical value up to its first `?` and stops at its first `*`, which can
# reach into the query, so a value led by `*` is skipped. A hit is `.` or
# `..` after a `/`, followed by `/`, by `?` or by a `$` that is the value's
# last byte; an unbounded end (`/a/.` matches `/a/.well-known`) and an escaped
# `%2E` are not hits. One grepl, anchored and with no nested quantifiers,
# keeps the cost linear (ROBO-dbvmxcfw). Returns a finding or NULL.
rule_dot_segment_diagnostic <- function(value) {
  # A value not led by `/` is skipped: one led by another byte already gets
  # rule_missing_leading_slash, and one led by `*` can match in the query.
  if (!startsWith(value, "/") ||
        !grepl("^[^?*]*/[.][.]?(/|[?]|[$]$)", value, useBytes = TRUE)) {
    return(NULL)
  }
  list(
    code = "rule_dot_segment",
    message = paste0(
      "Pattern holds a '.' or '..' path segment. Some URL parsers remove ",
      "dot segments before requesting (RFC 3986 section 5.2.4), so this ",
      "rule may never match."
    )
  )
}

# ROBO-rswdwrnp: a `%` that starts no two-hex-digit escape. The test is per
# position, as rfc3986_invalid_classes_v1() (R/url-preprocessing-v1.R) reads
# a URL's stray `%`, so the validator and the URL note agree. `written` is
# the value as written in the file (rule_written_value(), raw bytes), so the
# message quotes it and the placeholder is read on it: the parser upper-cases
# a name led by two hex digits (`%date%` becomes `%DAte%`) and escapes a raw
# non-ASCII byte. The canonical value has the same stray `%` in the same
# classes: MaybeEscapePattern() copies a stray `%`, keeps an escape one, and
# writes each escape it adds with a `%`, never a hex digit. A stray `%` is
# class (b) when it, or it and one hex digit, ends the value or stands before
# a `*`: the matchers then match any escape it begins. Every other stray `%`
# is class (a), a final `$` included. One byte pass and one placeholder regex
# keep the cost linear (ROBO-dbvmxcfw). `nul_cut` is TRUE when a NUL cut the
# value, which only Google's matcher does. Returns a finding or NULL.
rule_invalid_percent_escape_diagnostic <- function(written, nul_cut = FALSE) {
  bytes <- written
  n <- length(bytes)
  hex <- charToRaw("0123456789ABCDEFabcdef")
  is_hex <- function(at) at <= n & bytes[pmin(at, n)] %in% hex
  pct <- which(bytes == as.raw(0x25))
  stray <- pct[!(is_hex(pct + 1L) & is_hex(pct + 2L))]
  if (length(stray) == 0L) {
    return(NULL)
  }
  after <- stray + 1L + is_hex(stray + 1L)
  open <- after > n | bytes[pmin(after, n)] == as.raw(0x2a)
  list(
    code = "rule_invalid_percent_escape",
    message = rule_invalid_percent_escape_message(
      bytes, stray, open, nul_cut
    )
  )
}

# The value of an Allow or Disallow line as written in the file: the raw
# value (rule_raw_value()) with the trailing blanks the parser trims removed
# (StripWhitespaceSlowly() and AsciiIsSpace(), src/robots.cc), so a final
# `%` stays final. Leading blanks are kept: no `%` check reads them, as a
# context starts at its `%` and a placeholder at its own. rule_raw_value()'s
# `buffer_cut` attribute is kept: TRUE when the value ends at the line
# buffer, not when a `#` cut it first (ROBO-jdnluzbb).
rule_written_value <- function(line_bytes, first_line, missing_colon) {
  bytes <- rule_raw_value(line_bytes, first_line, missing_colon)
  keep <- which(!bytes %in% as.raw(c(0x20, 0x09, 0x0a, 0x0b, 0x0c, 0x0d)))
  if (length(keep) == 0L) {
    return(raw(0L))
  }
  out <- bytes[seq_len(keep[[length(keep)]])]
  attr(out, "buffer_cut") <- attr(bytes, "buffer_cut")
  out
}

# ROBO-jdnluzbb: the rule_missing_leading_slash message for a value written
# as a full http(s) URL, naming the path and query to write instead, or NULL
# when the value is no such URL. `written` is rule_written_value()'s bytes;
# `robots_url` is the robots.txt requested, NA for supplied text. `cut` is
# TRUE when a NUL or a glued `#` cut the value: what the author wrote is
# then unknown, so the plain message stays. The path loses its dot
# segments, as an RFC 3986 client's request does; its case, its escapes
# and the query stay as written.
rule_full_url_message <- function(written, robots_url = NA_character_,
                                  cut = FALSE) {
  url <- if (cut) NULL else rule_full_url_bytes(written)
  if (is.null(url)) {
    return(NULL)
  }
  # The origin is read on the scheme and authority alone: rurl's parse cost
  # grows faster than the path's length, and the path is checked above. It
  # is normalized as destination_origin() does, so a root dot is no other
  # origin.
  split <- url_split_rfc3986_v1(url)
  origin <- destination_origin(rawToChar(c(
    split$scheme, charToRaw("//"), split$authority, charToRaw("/")
  )))
  if (is.na(origin)) {
    return(NULL)
  }
  path <- rule_full_url_path(split$path, length(split$query) == 0L)
  pattern <- c(path$path, split$query)
  wide <- any(as.integer(pattern) >= 0x80L)
  # The ASCII bytes a WHATWG URL parser percent-encodes in the path, and in
  # the query (space, `#` and `?` cannot reach here as path bytes).
  path_set <- charToRaw("\"<>`{}")
  query_set <- charToRaw("\"<>")
  encoded <- any(path$path %in% path_set) || any(split$query %in% query_set)
  suggestion <- paste0(rule_full_url_escape(path$path, path_set),
                       rule_full_url_escape(split$query, query_set))
  paste0(
    "Pattern does not start with '/' or '*'; URL paths always start ",
    "with '/', so this rule never matches. The value is a full URL; write ",
    "its path and query instead: '", suggestion, "'.",
    if (path$dots) " Dot segments removed (RFC 3986 section 5.2.4).",
    if (encoded) {
      paste0(" Characters a WHATWG URL parser percent-encodes written as ",
             "upper-case %XX escapes.")
    },
    if (wide) " Non-ASCII bytes written as upper-case %XX escapes.",
    rule_full_url_scope(suggestion),
    rule_full_url_origin(origin, robots_url)
  )
}

# The path to suggest, `/` when empty, and whether dot segments were removed
# from it. A final `$` with no query after it is the end anchor, so it is
# set aside while dot segments are removed (`/a/b/..$` gives `/a/$`). A `*`
# matches any bytes, `/` and `.` among them, so dot segments are removed
# only from the segments before the one holding the first `*`; the rest
# stays as written (`/*/../a` stays `/*/../a`). A non-empty path here
# starts with `/`, as it follows an authority.
rule_full_url_path <- function(path, last) {
  anchor <- last && length(path) > 0L && path[[length(path)]] == as.raw(0x24)
  if (anchor) {
    path <- path[-length(path)]
  }
  rest <- raw(0L)
  star <- match(as.raw(0x2a), path)
  if (!is.na(star)) {
    keep <- max(which(path[seq_len(star - 1L)] == as.raw(0x2f)))
    rest <- path[(keep + 1L):length(path)]
    path <- path[seq_len(keep)]
  }
  out <- remove_dot_segments_v1(path)
  dots <- !identical(out, path)
  if (length(out) == 0L) {
    out <- charToRaw("/")
  }
  list(path = c(out, rest, if (anchor) as.raw(0x24)), dots = dots)
}

# The URL in `written` without its leading blanks, or NULL: not led by
# `http://` or `https://` (ASCII, any case), holding a blank or control byte
# (rule_inner_whitespace and rule_control_character say why), or not UTF-8.
# A value led by an invisible character is left to the plain message.
rule_full_url_bytes <- function(written) {
  lead <- which(!written %in% as.raw(c(0x20, 0x09, 0x0a, 0x0b, 0x0c, 0x0d)))
  if (length(lead) == 0L) {
    return(NULL)
  }
  url <- written[lead[[1L]]:length(written)]
  # A fast path only: robots_origin() runs the same scheme guard, but this
  # one skips the byte scans and the rurl parse for every other value.
  head <- rawToChar(url[seq_len(min(8L, length(url)))])
  if (!grepl("^[Hh][Tt][Tt][Pp][Ss]?://", head, useBytes = TRUE)) {
    return(NULL)
  }
  if (any(url %in% url_blank_control_bytes) || !validUTF8(rawToChar(url))) {
    return(NULL)
  }
  url
}

# `bytes` as text, each non-ASCII byte as the parser's upper-case `%XX`,
# and each byte of `set` likewise.
rule_full_url_escape <- function(bytes, set = raw(0L)) {
  if (length(bytes) == 0L) {
    return("")
  }
  chars <- rawToChar(bytes, multiple = TRUE)
  wide <- as.integer(bytes) >= 0x80L | bytes %in% set
  chars[wide] <- sprintf("%%%02X", as.integer(bytes[wide]))
  paste(chars, collapse = "")
}

# What the suggested pattern matches: a pattern with no `*` and no final `$`
# matches as a prefix, and `/` matches every URL. The package's Google, Bing
# and Yandex matchers read `/$` as the root path with no query.
rule_full_url_scope <- function(suggestion) {
  if (grepl("*", suggestion, fixed = TRUE) || endsWith(suggestion, "$")) {
    return(NULL)
  }
  paste0(
    " Without wildcards or an end anchor, this pattern matches any path ",
    "and query beginning with it. A trailing '$' requires matching through ",
    "the end of the path and query.",
    if (identical(suggestion, "/")) {
      paste0(" The pattern '/' matches every URL, so it applies to the ",
             "whole site; '/$' limits it to the home page, without a query.")
    }
  )
}

# A sentence when the value's origin (scheme, host, effective port) is not
# the robots.txt's; `origin` is destination_origin() of the value. Both drop
# a trailing root dot from the host, and both fold a non-ASCII host the same
# way (ROBO-lpsmbnmp), so a host written in another case or spelling is the
# same origin, and a different one is named by its A-label, as the served
# origin is, with a note that the host appears in punycode. Userinfo is not
# part of the origin: it neither makes nor hides a difference.
rule_full_url_origin <- function(origin, robots_url) {
  served <- destination_origin(robots_url)
  if (is.na(served) || identical(served, origin)) {
    return(NULL)
  }
  strip <- function(key) sub("/robots[.]txt$", "", key)
  written <- strip(origin)
  punycode <- grepl("^[a-z]+://([^/]*[.])?xn--", written, ignore.case = TRUE)
  paste0(
    " Without its scheme and host, the rule applies on the origin this ",
    "robots.txt serves, ", strip(served), ", not on ", written,
    ", the one written in the value",
    if (punycode) ", its host shown in punycode", "."
  )
}

# A `%name%` or `[% name %]` template placeholder, read on the value as
# written. A closing `%` followed by two hex digits starts an escape
# (`/%x%41`), so it closes no placeholder. A name of exactly two hex digits is
# an escape followed by a stray `%` (`%A9%` in `/caf%C3%A9%`), so it is no
# placeholder either. The bracket shape (ROBO-areyzfoy) takes the same
# exclusion (`[%41%]`); its name holds no `%` or `]` and is not empty, so its
# scan ends at the next `%`.
validation_placeholder_pattern <- paste0(
  "\\[%(?![0-9A-Fa-f]{2}%)[^%\\]]+%\\]|",
  "%(?![0-9A-Fa-f]{2}%)[A-Za-z_][A-Za-z0-9_]*%(?![0-9A-Fa-f]{2})"
)

# The first `%name%` or `[% name %]` placeholder in `written` (raw bytes), or
# NULL, quoted by rule_message_text(). The name cannot cross a `%`, so each try
# ends at the next `%` and the scan stays linear.
rule_written_placeholder <- function(written) {
  text <- rawToChar(written)
  hit <- regexpr(validation_placeholder_pattern, text, perl = TRUE,
                 useBytes = TRUE)
  if (hit < 0L) {
    return(NULL)
  }
  start <- as.integer(hit)
  rule_message_text(written[start + seq_len(attr(hit, "match.length")) - 1L])
}

# The placeholder sentences, for `name` as rule_written_placeholder() quotes
# it. A name led by two hex digits with a lower-case one, as in `%date%`,
# starts an escape the Google and Bing matchers upper-case (`%DAte%`); the
# package's Yandex matcher compares it as written but upper-cases the URL's
# escapes, so there it matches no URL (Y7). A name led by an upper-case
# escape of an unreserved character, as in `[%41bc%]`, is compared as
# written by the Google and Bing matchers, while the package's Yandex matcher
# decodes that escape in the URL, so there it matches no URL (Y4). Otherwise
# all three compare the placeholder as written. A bracket placeholder,
# `[%date%]`, is read the
# same way on its inner `%...%`, and its upper-case form keeps the brackets
# (ROBO-areyzfoy).
rule_placeholder_sentences <- function(name) {
  lead <- paste0(
    " '", name, "' looks like an unfilled template placeholder: the rule ",
    "matches no filled-in value, nor the placeholder with each '%' written ",
    "'%25'."
  )
  bracket <- startsWith(name, "[")
  inner <- if (bracket) substr(name, 2L, nchar(name) - 1L) else name
  esc <- substr(inner, 1L, 3L)
  if (grepl("^%[0-9A-Fa-f]{2}", inner) &&
        grepl("[a-f]", substr(esc, 2L, 3L))) {
    upper <- paste0(chartr("abcdef", "ABCDEF", esc), substring(inner, 4L))
    if (bracket) {
      upper <- paste0("[", upper, "]")
    }
    return(paste0(
      lead, " Google's and Bing's matchers upper-case its '", esc, "' as an ",
      "escape, so they match '", upper, "' and not the placeholder as ",
      "written; the package's Yandex matcher compares it as written but ",
      "upper-cases the escapes in the URL, so there it matches no URL."
    ))
  }
  unreserved <- utf8ToInt(paste0("ABCDEFGHIJKLMNOPQRSTUVWXYZ",
                                 "abcdefghijklmnopqrstuvwxyz0123456789-._~"))
  if (grepl("^%[0-9A-F]{2}", inner) &&
        strtoi(substr(esc, 2L, 3L), 16L) %in% unreserved) {
    return(paste0(
      lead, " The package's Google and Bing matchers compare it as written, ",
      "so the rule matches only a URL that carries the raw placeholder; the ",
      "package's Yandex matcher decodes the URL's '", esc, "', an escape of ",
      "an unreserved character, so there it matches no URL."
    ))
  }
  paste0(
    lead, " The package's Google, Bing and Yandex matchers compare it as ",
    "written, so the rule matches only a URL that carries the raw placeholder."
  )
}

# Each stray `%` with up to two bytes after it, distinct, up to ten, as
# rule_control_character_message() lists, quoted from the value as written
# (`bytes`). Class (a) items come first, each class in value order, so the
# `%` that sets the message is never hidden in "and N more". A byte below
# 0x20, DEL or a non-ASCII byte is written \xNN, so the message stays ASCII,
# and so is a `'`, which would end the quoted item.
# `open` is TRUE for each stray `%` of class (b). A value holding a `%name%`
# placeholder gets the class (a) lead and the placeholder sentences, whatever
# its class. `nul_cut` is TRUE when a NUL cut the value (rule_cut_by_nul).
rule_invalid_percent_escape_message <- function(bytes, stray, open, nul_cut) {
  n <- length(bytes)
  stray <- stray[order(open)]
  open <- all(open)
  at <- function(k) {
    ifelse(stray + k <= n, as.integer(bytes[pmin(stray + k, n)]), 256L)
  }
  key <- at(1L) * 257L + at(2L)
  first <- stray[!duplicated(key)]
  cap <- 10L
  k <- length(first)
  items <- vapply(first[seq_len(min(k, cap))], function(p) {
    ctx <- as.integer(bytes[p:min(p + 2L, n)])
    shown <- ifelse(ctx < 0x20L | ctx >= 0x7fL | ctx == 0x27L,
                    sprintf("\\x%02X", ctx),
                    rawToChar(as.raw(ctx), multiple = TRUE))
    paste0("'", paste(shown, collapse = ""), "'")
  }, "")
  listed <- toString(items)
  if (k > cap) {
    listed <- sprintf("%s, and %d more", listed, k - cap)
  }
  placeholder <- rule_written_placeholder(bytes)
  if (open && is.null(placeholder)) {
    # Google and Bing compare a cut-short escape's digit case by case; the
    # yandex backend upper-cases the URL's escapes (Y7), so a lower-case
    # digit there matches none. A final `%` reads itself here, which is no
    # hex digit.
    lower <- any(bytes[pmin(stray + 1L, n)] %in% charToRaw("abcdef"))
    return(paste0(
      "Pattern holds ", listed, ": '%' cut short by a '*' or by the ",
      "pattern's end.", rule_percent_open_sentence(nul_cut),
      if (lower && nul_cut) {
        paste0(" On Google's reading, a lower-case hex digit there matches ",
               "only lower-case escapes, which RFC 3986 section 2.1 advises ",
               "against.")
      } else if (lower) {
        paste0(" A lower-case hex digit there matches only lower-case ",
               "escapes on Google and Bing, which RFC 3986 section 2.1 ",
               "advises against, and none on Yandex, which upper-cases the ",
               "URL's escapes.")
      },
      " This may be meant; to match only a literal '%', write '%25'."
    ))
  }
  lead <- paste0(
    "Pattern holds ", listed, ": '%' that starts no two-hex-digit escape."
  )
  nul <- if (nul_cut) rule_percent_nul_sentence else ""
  if (!is.null(placeholder)) {
    return(paste0(
      lead, rule_placeholder_sentences(placeholder), nul,
      " Write '%25' for a literal '%'."
    ))
  }
  paste0(
    lead, " The package's Google, Bing and Yandex matchers compare it as a ",
    "literal '%', so this rule matches only URLs that carry the raw '%', ",
    "which correctly encoded URLs never do.", nul,
    " Write '%25' for a literal '%'."
  )
}

# The engines split at a NUL that cuts the value (rule_cut_by_nul,
# ROBO-xuusttbp): Google ends the rule there, while the package's Bing and
# Yandex matchers read the NUL as a byte of the rule.
rule_percent_nul_sentence <- paste0(
  " Google's matcher ends the rule at the NUL; the package's Bing and ",
  "Yandex matchers read the NUL as a byte of the rule."
)

# What the matchers do with a cut-short escape. A NUL that cuts the value
# ends the rule only on Google's reading, so then only Google is said to
# match any escape there. Otherwise Google and Bing match any escape there,
# and the yandex backend misses an unreserved character's escape, which it
# decodes in the URL (Y4).
rule_percent_open_sentence <- function(nul_cut) {
  if (nul_cut) {
    return(paste0(
      " Google's matcher ends the rule at the NUL and compares the rest as ",
      "written, so it matches any URL with a percent-escape that begins ",
      "there, as a final '%' matches '%20' and '%25' alike; the package's ",
      "Bing and Yandex matchers read the NUL as a byte of the rule."
    ))
  }
  paste0(
    " The package's Google and Bing matchers compare the pattern as ",
    "written, so the rule matches any URL with a percent-escape that begins ",
    "there, as a final '%' matches '%20' and '%25' alike. The package's ",
    "Yandex matcher first upper-cases the URL's escapes and decodes those of ",
    "unreserved characters, so there the rule misses such an escape, as ",
    "'%7E' for '~'."
  )
}

# The parser keeps 16,663 bytes of a line: its read buffer holds kMaxLineLen - 1
# bytes (src/robots.cc, RobotsTxtParser::Parse). A byte-order mark on line 1 is
# skipped before that count.
validation_line_bytes <- 16663L

# The raw bytes of an Allow or Disallow line's value, as the parser reads
# them, before the parser escapes non-ASCII bytes (MaybeEscapePattern,
# src/robots.cc). The line is cut at its first NUL, its first `#` and at
# 16,663 bytes. The key ends at the first `:`, or, when the colon is missing,
# at the first space or tab after the leading blanks. The blanks after the
# key are kept. Nothing here is specific to a rule, so it also gives the
# raw value of a License line (rsl_license_uri()). With `start`, the value
# of a line holding its colon carries the position in `line_bytes` of its
# first byte as attribute "start", for a message giving a byte column
# (ROBO-bkzqgvai).
rule_raw_value <- function(line_bytes, first_line, missing_colon,
                           start = FALSE) {
  bytes <- line_bytes
  skip <- 0L
  if (first_line) {
    while (skip < min(3L, length(bytes)) &&
             bytes[[skip + 1L]] == validation_bom[[skip + 1L]]) {
      skip <- skip + 1L
    }
    bytes <- validation_raw_slice(bytes, skip + 1L, length(bytes))
  }
  nul <- match(as.raw(0x00), bytes)
  if (!is.na(nul)) {
    bytes <- bytes[seq_len(nul - 1L)]
  }
  buffer_cut <- length(bytes) > validation_line_bytes
  bytes <- bytes[seq_len(min(length(bytes), validation_line_bytes))]
  hash <- match(as.raw(0x23), bytes)
  if (!is.na(hash)) {
    bytes <- bytes[seq_len(hash - 1L)]
    buffer_cut <- FALSE
  }
  before <- skip
  if (missing_colon) {
    blank <- as.raw(c(0x20, 0x09, 0x0a, 0x0b, 0x0c, 0x0d))
    lead <- which(!bytes %in% blank)
    bytes <- bytes[lead[[1L]]:length(bytes)]
    stop_at <- which(bytes %in% as.raw(c(0x20, 0x09)))
  } else {
    stop_at <- which(bytes == as.raw(0x3a))
  }
  value <- bytes[-seq_len(stop_at[[1L]])]
  # Whether the value ends at the line buffer, which can split a character.
  if (buffer_cut) {
    attr(value, "buffer_cut") <- TRUE
  }
  if (start) {
    attr(value, "start") <- before + stop_at[[1L]] + 1L
  }
  value
}

# Drops a trailing UTF-8 sequence that is incomplete, and only that: the
# lead byte and the continuation bytes after it when fewer than the lead
# byte needs. `bytes` is non-empty.
utf8_drop_cut_tail <- function(bytes) {
  n <- length(bytes)
  values <- as.integer(bytes)
  k <- n
  while (k > max(1L, n - 3L) && values[[k]] >= 0x80L && values[[k]] <= 0xBFL) {
    k <- k - 1L
  }
  lead <- values[[k]]
  need <- if (lead >= 0xF0L) 4L else if (lead >= 0xE0L) 3L else
    if (lead >= 0xC0L) 2L else 1L
  if (n - k + 1L < need) bytes[seq_len(k - 1L)] else bytes
}

# The invalid_utf8 message of each line in `lines` (lines whose bytes are not
# well-formed UTF-8, by number) that is an Allow or Disallow in a group
# (`rules`, validation_groups()) led by `/` or `*`, when the value Google's
# parser reads (rule_raw_value(), less a character the line buffer splits)
# holds the bad bytes; NA for any other line. Google's parser percent-encodes
# every byte over 0x7F (MaybeEscapePattern(), src/robots.cc), so its matcher
# matches the escaped URL. The package's Bing and Yandex matchers compare the
# rule's raw bytes, which an escaped URL never holds, and its RFC 9309 matcher
# skips the line (its default `encoding` reading). Which character was meant
# is unknown, so none is named. The value shown is the canonical one, ASCII,
# elided past 64 bytes (query_parameter_cap()).
invalid_utf8_rule_messages <- function(lines, raw_lines, parsed, rules) {
  out <- rep(NA_character_, length(lines))
  at <- match(lines, rules$line)
  for (k in which(!is.na(at))) {
    line <- lines[[k]]
    value <- rules$value[[at[[k]]]]
    if (!substr(value, 1L, 1L) %in% c("/", "*")) {
      next
    }
    raw <- rule_raw_value(raw_lines[[line]], line == 1L,
                          parsed$missing_colon[[match(line, parsed$line)]])
    if (isTRUE(attr(raw, "buffer_cut")) &&
          utf8_cut_splits(raw_lines[[line]])) {
      raw <- utf8_drop_cut_tail(raw)
    }
    if (validation_utf8_line(raw)) {
      next
    }
    out[[k]] <- sprintf(paste0(
      "Line bytes are not well-formed UTF-8. Google's matcher reads this %s ",
      "value as '%s' and matches URLs written that way; the package's Bing ",
      "and Yandex matchers, which compare the raw bytes, and its RFC 9309 ",
      "matcher, which skips the line, do not. Save the file as UTF-8 and ",
      "write the path's non-ASCII characters as the percent-escapes your ",
      "URLs use."
    ), if (rules$type[[at[[k]]]] == "allow") "Allow" else "Disallow",
    query_parameter_cap(value, 64L))
  }
  out
}

# Whether the line buffer's cut (rule_raw_value() sets "buffer_cut") falls
# inside a character: the byte after the 16,663 kept is a UTF-8
# continuation byte. A lone lead byte before the cut, followed by ASCII, is a
# bad byte of the value, not a split character. Only for a line after line 1
# (a rule in a group never is line 1), so no byte-order mark is skipped.
utf8_cut_splits <- function(line_bytes) {
  after <- as.integer(line_bytes[[validation_line_bytes + 1L]])
  after >= 0x80L && after <= 0xBFL
}

# The lower-case percent-escapes of an Allow or Disallow line's value, as the
# parser keeps it, read from the raw line bytes (ROBO-kormmfyg). The parser
# upper-cases the escapes it keeps (MaybeEscapePattern, src/robots.cc), so the
# canonical value cannot show the case. A `%` followed by two hex digits is an
# escape; one with a digit in a-f is lower-case. Returns the distinct escapes
# as written, or character(0).
rule_lowercase_escapes <- function(line_bytes, first_line, missing_colon) {
  value <- rule_raw_value(line_bytes, first_line, missing_colon)
  pct <- which(value == as.raw(0x25))
  hex <- as.raw(c(0x30:0x39, 0x41:0x46, 0x61:0x66))
  pct <- pct[value[pct + 1L] %in% hex & value[pct + 2L] %in% hex]
  lower <- as.raw(0x61:0x66)
  pct <- pct[value[pct + 1L] %in% lower | value[pct + 2L] %in% lower]
  if (length(pct) == 0L) {
    return(character())
  }
  unique(vapply(pct, function(i) rawToChar(value[i:(i + 2L)]), character(1L)))
}

# At most one finding per rule line, naming up to ten lower-case escapes with
# the upper-case form Google matches (ROBO-kormmfyg).
rule_lowercase_escape_message <- function(escapes) {
  upper <- chartr("abcdef", "ABCDEF", escapes)
  if (length(escapes) == 1L) {
    return(sprintf(
      paste0("Google upper-cases the escape '%s' in a pattern but not in the ",
             "URL, so a URL written with '%s' does not match this rule; write ",
             "it as '%s'."),
      escapes, escapes, upper
    ))
  }
  cap <- 10L
  k <- length(escapes)
  items <- sprintf("'%s' for '%s'", escapes, upper)[seq_len(min(k, cap))]
  listed <- toString(items)
  if (k > cap) {
    listed <- sprintf("%s, and %d more", listed, k - cap)
  }
  paste0(
    "These escapes are lower-case: ", listed, ". Google upper-cases each ",
    "escape in a pattern but not in the URL, so a URL written with a ",
    "lower-case escape does not match this rule; write them in upper case."
  )
}

# By line, for each grouped Allow or Disallow line holding a lower-case
# escape (`escapes`, a by-line list from rule_lowercase_escapes()): the first
# line of the same group with the same type and canonical value (the parser
# upper-cases escapes) and no lower-case escape of its own, or NA
# (ROBO-nvzzjubl). Only the same group: another group may name other
# crawlers. Both lines must be patterns led by `/` or `*` and hold no NUL
# (the package's Bing matcher reads a NUL as a byte, so a cut value is no
# twin there), and the twin must spell each escape in upper case, not as a
# raw byte (`/é` is not the twin of `/%C3%a9`). `raw_lines` and
# `nul_counts` are by line. An integer vector as long as `escapes`.
rule_lowercase_escape_twins <- function(rules, escapes, raw_lines,
                                        nul_counts) {
  twin <- rep(NA_integer_, length(escapes))
  usable <- substr(rules$value, 1L, 1L) %in% c("/", "*") &
    nul_counts[rules$line] == 0L
  rules <- rules[usable, , drop = FALSE]
  if (nrow(rules) == 0L) {
    return(twin)
  }
  lower <- lengths(escapes[rules$line]) > 0L
  key <- paste(rules$group, rules$type, rules$value, sep = "\n")
  found <- rules$line[!lower][match(key[lower], key[!lower])]
  lines <- rules$line[lower]
  spelled <- vapply(seq_along(lines), function(k) {
    if (is.na(found[[k]])) {
      return(FALSE)
    }
    upper <- chartr("abcdef", "ABCDEF", escapes[[lines[[k]]]])
    all(vapply(upper, function(e) {
      length(grepRaw(e, raw_lines[[found[[k]]]], fixed = TRUE)) > 0L
    }, logical(1L)))
  }, logical(1L))
  twin[lines[spelled]] <- found[spelled]
  twin
}

# The info row of a lower-case-escape line whose upper-case twin is `twin`
# (ROBO-nvzzjubl): Google and Bing upper-case the escape, so the line repeats
# the twin there and a URL written with the escape matches neither; the
# package's Yandex matcher compares the pattern as written but upper-cases
# the URL's escapes, so there the line matches no URL (robotstxtyandex 0.3.0,
# Y7; ROBO-kormmfyg).
rule_lowercase_escape_twin_message <- function(escapes, twin) {
  cap <- 10L
  k <- length(escapes)
  listed <- toString(sprintf("'%s'", escapes[seq_len(min(k, cap))]))
  if (k > cap) {
    listed <- sprintf("%s, and %d more", listed, k - cap)
  }
  one <- k == 1L
  sprintf(
    paste0(
      "Line %d has this rule with the %s in upper case. Google and Bing ",
      "upper-case the %s %s in a pattern, so there this line is the same ",
      "rule as line %d, and a URL written with %s matches neither. The ",
      "package's Yandex matcher compares the pattern as written but ",
      "upper-cases the escapes in the URL, so there this line matches no URL."
    ),
    twin, if (one) "escape" else "escapes", if (one) "escape" else "escapes",
    listed, twin, if (one) listed else "these lower-case escapes"
  )
}

# Unicode advisories (ROBO-qxcwxtbm). The set is closed and defined
# from Unicode properties, not from any engine's character list: U+FFFD; the
# invisible or format characters below (soft hyphen, zero-width and
# directional marks, bidi embeddings and isolates, word joiner and invisible
# operators, a byte-order mark inside a value, and the C1 controls, which
# rule_control_character, ASCII only, does not cover); and Latin-1 mojibake.
validation_unicode_advisory_cap <- 100L
validation_invisible_code_points <- c(
  0x0080:0x009F, 0x00AD, 0x200B:0x200F, 0x202A:0x202E, 0x2060:0x2064,
  0x2066:0x2069, 0xFEFF
)

# Bing and Yandex read the full rule. Check its NUL-free UTF-8 value before
# recommending escapes, even when the suspect text falls past the list of
# ten distinct characters or the advisory itself is capped.
rule_unicode_caution <- function(value) {
  points <- utf8ToInt(rawToChar(value))
  end <- max(which(!points %in% c(0x09:0x0D, 0x20)))
  if (points[[end]] == 0x24L) {
    end <- end - 1L
  }
  reason <- if (any(points == 0xFFFD)) {
    "A replacement character may stand for lost text."
  } else if (any(points %in% validation_invisible_code_points)) {
    "An invisible or formatting character may have slipped into the rule."
  } else if (points[[end]] %in% validation_trailing_class_points) {
    "The final invisible character, space or separator may be stray."
  } else if (length(mojibake_units(points)) >= 2L) {
    "The text may have been decoded with the wrong encoding."
  } else {
    return(NULL)
  }
  paste(reason, "Check the intended URL before changing the rule.")
}

# Info findings for one rule's raw value bytes, as a list of list(code,
# message): at most one per family, in the order replacement, invisible,
# mojibake. Only a value that is valid UTF-8 is read; invalid_utf8 owns the
# rest. A character the line buffer splits is dropped first, so the cut
# alone does not make the value invalid. Offsets count bytes from 1 at the
# value's first byte after the blanks that follow the colon. A U+200B or
# U+FEFF that leads the value is left to rule_missing_leading_slash, whose
# message names it. An invisible character at byte `trailing_from` or after
# is left to rule_trailing_invisible_character (ROBO-uphlyomt), whose
# warning names it; the same character earlier in the value is still named.
rule_unicode_advisories <- function(value, trailing_from = NULL) {
  buffer_cut <- isTRUE(attr(value, "buffer_cut"))
  start <- which(!value %in% as.raw(c(0x20, 0x09, 0x0b, 0x0c)))
  if (length(start) == 0L || all(as.integer(value) < 0x80L)) {
    return(list())
  }
  value <- value[start[[1L]]:length(value)]
  if (buffer_cut) {
    value <- utf8_drop_cut_tail(value)
    if (length(value) == 0L) {
      return(list())
    }
  }
  text <- rawToChar(value)
  if (!validUTF8(text)) {
    return(list())
  }
  points <- utf8ToInt(text)
  widths <- 1L + (points >= 0x80) + (points >= 0x800) + (points >= 0x10000)
  offsets <- cumsum(c(1L, widths))[seq_along(points)]
  found <- list()

  replacement <- which(points == 0xFFFD)
  if (length(replacement) > 0L) {
    found[[length(found) + 1L]] <- list(
      code = "rule_replacement_character",
      message = paste0(
        "Pattern holds the replacement character: U+FFFD first at byte ",
        offsets[[replacement[[1L]]]], ". A decoder writes it for bytes it ",
        "could not read, so an earlier conversion may have lost the original ",
        "characters, or it may be meant. ", validation_unicode_advisory_tail
      )
    )
  }

  invisible <- points %in% validation_invisible_code_points
  if (points[[1L]] %in% names_to_points(validation_invisible_prefixes)) {
    invisible[[1L]] <- FALSE
  }
  if (!is.null(trailing_from)) {
    invisible[offsets >= trailing_from] <- FALSE
  }
  if (any(invisible)) {
    distinct <- sort(unique(points[invisible]))
    first <- offsets[invisible][match(distinct, points[invisible])]
    items <- sprintf("U+%04X first at byte %d", distinct, first)
    words <- if (length(items) == 1L) {
      c("Pattern holds an invisible or formatting character: ", "It may",
        "it is", "it", "it")
    } else {
      c("Pattern holds invisible or formatting characters: ", "They may",
        "they are", "them", "them")
    }
    found[[length(found) + 1L]] <- list(
      code = "rule_invisible_character",
      message = paste0(
        words[[1L]], unicode_advisory_list(items), ". ", words[[2L]],
        " be meant, but ", words[[3L]], " easy to paste unseen, and the ",
        "matcher compares ", words[[4L]], " byte for byte, so a URL without ",
        words[[5L]], " may not match. ", validation_unicode_advisory_tail
      )
    )
  }

  units <- mojibake_units(points)
  if (length(units) >= 2L) {
    items <- vapply(units, function(unit) {
      sprintf("%s at byte %d", paste(sprintf("U+%04X", points[unit]),
                                     collapse = " "),
              offsets[[unit[[1L]]]])
    }, character(1L))
    found[[length(found) + 1L]] <- list(
      code = "rule_possible_mojibake",
      message = paste0(
        "Pattern holds sequences that read like UTF-8 decoded as Latin-1 and ",
        "encoded again (possible mojibake): ", unicode_advisory_list(items),
        ". This is a heuristic: the text may be meant as written and its ",
        "original cannot be known. ", validation_unicode_advisory_tail
      )
    )
  }
  found
}

validation_unicode_advisory_tail <- paste0(
  "Valid UTF-8 can neither prove nor disprove corruption; this advisory ",
  "changes no match."
)

# The warning for an Allow or Disallow value (`value`, its raw bytes from
# rule_raw_value(); `type`, "allow" or "disallow") whose last characters,
# after the ASCII whitespace the parser trims and before a final `$`, are of
# the invisible, space and separator class (ROBO-uphlyomt), U+00AD among
# them: list(code, message, from), `from` the run's first byte, counted as
# rule_unicode_advisories() counts, or NULL. Google's parser trims only
# ASCII whitespace (StripAsciiWhitespace(), src/robots.cc) and
# percent-encodes every byte over 0x7F (MaybeEscapePattern()), so the rule
# matches only URLs holding the escaped character there. Nothing is
# recorded of Bing or Yandex, so the message says only that they may read
# the rule differently. Silent for a value that is not valid UTF-8
# (invalid_utf8), that the line buffer cuts (its end is not the value's) or
# that does not start with `/` or `*` (rule_missing_leading_slash: it never
# matches). A character inside the value keeps the advisories' reading.
rule_trailing_invisible_diagnostic <- function(value, type) {
  if (isTRUE(attr(value, "buffer_cut")) || all(as.integer(value) < 0x80L)) {
    return(NULL)
  }
  blanks <- as.raw(c(0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x20))
  kept <- which(!value %in% blanks)
  value <- value[kept[[1L]]:kept[[length(kept)]]]
  if (!value[[1L]] %in% charToRaw("/*")) {
    return(NULL)
  }
  text <- rawToChar(value)
  if (!validUTF8(text)) {
    return(NULL)
  }
  points <- utf8ToInt(text)
  widths <- 1L + (points >= 0x80) + (points >= 0x800) + (points >= 0x10000)
  offsets <- cumsum(c(1L, widths))[seq_along(points)]
  end <- length(points)
  if (points[[end]] == 0x24L) {
    end <- end - 1L
  }
  start <- end
  while (start >= 1L && points[[start]] %in% validation_trailing_class_points) {
    start <- start - 1L
  }
  if (start == end) {
    return(NULL)
  }
  run <- (start + 1L):end
  # Each distinct point once, at its first byte ("first at" when the run
  # holds it more than once), at most ten (unicode_advisory_list()).
  first <- run[!duplicated(points[run])]
  repeated <- points[first] %in% points[run][duplicated(points[run])]
  table <- validation_lookalike_code_points
  named <- validation_code_point_names(
    points[first], table$name[match(points[first], table$point)],
    offsets[first], repeated
  )
  # The escape and the pattern before the run, cut as other rows cut a
  # quoted value (query_parameter_cap(), ai_training_name()).
  escaped <- query_parameter_cap(paste(sprintf("%%%02X", as.integer(charToRaw(
    intToUtf8(points[run])
  ))), collapse = ""), 64L)
  shown <- ai_training_name(render_validation_line(charToRaw(
    intToUtf8(points[seq_len(start)])
  )))
  one <- length(run) == 1L
  label <- if (type == "allow") "Allow" else "Disallow"
  list(
    code = "rule_trailing_invisible_character",
    from = offsets[[start + 1L]],
    message = paste0(
      "Pattern ends in ",
      if (one) "an invisible, space or separator character: " else
        "invisible, space or separator characters: ",
      unicode_advisory_list(named), ". Google's parser trims only ASCII ",
      "whitespace from a value, so it keeps ", if (one) "it" else "them",
      " and percent-encodes ", if (one) "it" else "them", " as ", escaped,
      ": this ", label, " matches only URLs with ", escaped, " at that ",
      "point, so it does not ",
      if (type == "allow") "apply to" else "block", " the URLs '", shown,
      "' matches, or any other URL, without ", if (one) "it" else "them",
      " there. Bing and Yandex may read this rule differently."
    )
  )
}

# The code points of validation_invisible_prefixes' names ("U+200B"). The
# names are the only place that object holds them: its values are the
# parser's %XX escapes of the UTF-8 bytes.
names_to_points <- function(prefixes) {
  strtoi(substring(names(prefixes), 3L), 16L)
}

# Up to ten items, then ", and N more", as rule_control_character_message().
unicode_advisory_list <- function(items) {
  cap <- 10L
  k <- length(items)
  listed <- toString(items[seq_len(min(k, cap))])
  if (k > cap) {
    listed <- sprintf("%s, and %d more", listed, k - cap)
  }
  listed
}

# Latin-1 mojibake: a UTF-8 sequence whose bytes were each read as a Latin-1
# character and encoded again. Each unit is a code point U+00C2 to U+00F4
# (a lead byte) followed by the one to three code points U+0080 to U+00BF
# (continuation bytes) it needs, whose bytes together are well-formed UTF-8;
# U+00C3 U+00A9 is a mojibake e-acute. Units do not overlap. Returns a list
# of index vectors into `points`.
mojibake_units <- function(points) {
  units <- list()
  n <- length(points)
  next_free <- 1L
  for (i in which(points >= 0xC2 & points <= 0xF4)) {
    if (i < next_free) {
      next
    }
    lead <- points[[i]]
    need <- if (lead <= 0xDF) 1L else if (lead <= 0xEF) 2L else 3L
    if (i + need > n) {
      next
    }
    unit <- i:(i + need)
    tail <- points[unit[-1L]]
    if (all(tail >= 0x80 & tail <= 0xBF) &&
          validUTF8(rawToChar(as.raw(points[unit])))) {
      units[[length(units) + 1L]] <- unit
      next_free <- i + need + 1L
    }
  }
  units
}

# Look-alike characters (ROBO-wtixhwlo): a closed, hand-written table of
# code points that look like an ASCII `-`, `_` or letter, with the Unicode
# name and the ASCII each resembles. The hyphens and dashes are the
# characters a paste turns `-` into; the letters are a closed subset of
# common Cyrillic and Greek look-alikes, each one that Unicode's
# confusables.txt (UTS #39) maps to one ASCII letter. It is not the whole
# of that file, and the list grows only by hand. U+00AD SOFT HYPHEN is
# invisible (as validation_invisible_code_points has it), so it resembles
# nothing and is dropped from the spelling.
# Latin letters with diacritics are not look-alikes.
# The `kind` column (ROBO-jsecjjyo): "lookalike" for the rows above, U+00AD
# among them; "space", spelled as an ASCII space, and "invisible", dropped
# from the spelling, for the invisible, space and separator class
# (ROBO-uphlyomt): every Zs other than U+0020, Zl and Zp is a space; every
# Cf other than the prepended concatenation marks (U+0600 and the like,
# which show a glyph), Default_Ignorable_Code_Point and C1 control (U+0080
# to U+009F) is invisible. The class comes by Unicode property from the
# generated R/invisible-class-ucd.R (Unicode 17.0.0), not from a hand
# list; U+00AD, in it too, keeps its look-alike row. An unassigned
# default-ignorable point has no name (NA). Google's parser strips ASCII
# whitespace only (AsciiIsSpace(), src/robots.cc), so a value or key
# holding one looks right but is read with it.
validation_lookalike_code_points <- local({
  lookalikes <- data.frame(
    point = c(
      0x2010, 0x2011, 0x2012, 0x2013, 0x2014, 0x2015, 0x2212, 0xFE58,
      0xFE63, 0xFF0D, 0xFF3F, 0x00AD,
      0x0430, 0x0435, 0x043E, 0x0440, 0x0441, 0x0443, 0x0445, 0x0456,
      0x0458, 0x0455, 0x0501,
      0x0410, 0x0412, 0x0415, 0x041A, 0x041C, 0x041D, 0x041E, 0x0420,
      0x0421, 0x0422, 0x0425, 0x0406, 0x0408, 0x0405,
      0x0391, 0x0392, 0x0395, 0x0396, 0x0397, 0x0399, 0x039A, 0x039C,
      0x039D, 0x039F, 0x03A1, 0x03A4, 0x03A5, 0x03A7, 0x03BF
    ),
    name = c(
      "HYPHEN", "NON-BREAKING HYPHEN", "FIGURE DASH", "EN DASH", "EM DASH",
      "HORIZONTAL BAR", "MINUS SIGN", "SMALL EM DASH", "SMALL HYPHEN-MINUS",
      "FULLWIDTH HYPHEN-MINUS", "FULLWIDTH LOW LINE", "SOFT HYPHEN",
      paste("CYRILLIC SMALL LETTER", c(
        "A", "IE", "O", "ER", "ES", "U", "HA", "BYELORUSSIAN-UKRAINIAN I",
        "JE", "DZE", "KOMI DE"
      )),
      paste("CYRILLIC CAPITAL LETTER", c(
        "A", "VE", "IE", "KA", "EM", "EN", "O", "ER", "ES", "TE", "HA",
        "BYELORUSSIAN-UKRAINIAN I", "JE", "DZE"
      )),
      paste("GREEK CAPITAL LETTER", c(
        "ALPHA", "BETA", "EPSILON", "ZETA", "ETA", "IOTA", "KAPPA", "MU",
        "NU", "OMICRON", "RHO", "TAU", "UPSILON", "CHI"
      )),
      "GREEK SMALL LETTER OMICRON"
    ),
    ascii = c(
      rep("-", 10L), "_", "",
      "a", "e", "o", "p", "c", "y", "x", "i", "j", "s", "d",
      "A", "B", "E", "K", "M", "H", "O", "P", "C", "T", "X", "I", "J", "S",
      "A", "B", "E", "Z", "H", "I", "K", "M", "N", "O", "P", "T", "Y", "X",
      "o"
    ),
    kind = "lookalike",
    stringsAsFactors = FALSE
  )
  fields <- strsplit(validation_unicode_class_records, "|", fixed = TRUE)
  kind <- vapply(fields, `[[`, "", 2L)
  unassigned <- validation_unicode_class_unassigned
  class <- data.frame(
    point = c(strtoi(vapply(fields, `[[`, "", 1L), 16L), unassigned),
    name = c(vapply(fields, `[[`, "", 3L),
             rep(NA_character_, length(unassigned))),
    ascii = c(ifelse(kind == "space", " ", ""),
              rep("", length(unassigned))),
    kind = c(kind, rep("invisible", length(unassigned))),
    stringsAsFactors = FALSE
  )
  rbind(lookalikes, class[!class$point %in% lookalikes$point, ],
        make.row.names = FALSE)
})

# The class's line and paragraph separators, its only Zl and Zp points in
# Unicode 17.0.0: of the "space" kind, but named as separators.
validation_separator_points <- c(0x2028, 0x2029)

# The whole class, U+00AD SOFT HYPHEN with it, for the trailing-character
# warning (rule_trailing_invisible_diagnostic()).
validation_trailing_class_points <- c(
  validation_lookalike_code_points$point[
    validation_lookalike_code_points$kind %in% c("space", "invisible")
  ],
  0x00AD
)

# "U+XXXX NAME at byte N" for each code point of the table (`points`, with
# its `names` from the table and byte `offsets`); an unassigned point, whose
# name is NA, is called "an unassigned default-ignorable character", and a
# C1 control with no Unicode 1.0 name (the table's "<control>") "a C1
# control character". Where `repeated` is TRUE the offset is the first of
# several: "first at byte N".
validation_code_point_names <- function(points, names, offsets,
                                        repeated = FALSE) {
  at <- rep_len(ifelse(repeated, "first at byte", "at byte"), length(points))
  out <- sprintf("U+%04X %s %s %d", points, names, at, offsets)
  unnamed <- is.na(names)
  out[unnamed] <- sprintf(
    "U+%04X, an unassigned default-ignorable character, %s %d",
    points[unnamed], at[unnamed], offsets[unnamed]
  )
  control <- !unnamed & names == "<control>"
  out[control] <- sprintf("U+%04X, a C1 control character, %s %d",
                          points[control], at[control], offsets[control])
  out
}

# The User-agent values of `agent_rows` (from validation_groups()) as the
# parser kept them, for lookalike_note(). Where the value itself reaches
# the 16,663-byte line buffer (rule_raw_value() says so: not when a `#`,
# a NUL or trailing blanks end it first), the buffer can split its last
# character, and that tail is dropped so the cut alone does not make the
# value invalid UTF-8. Without `raw_lines` nothing is dropped.
lookalike_agent_values <- function(agent_rows, agent_bytes, raw_lines) {
  values <- as.character(agent_rows$value)
  long <- agent_rows$line_too_long
  if (is.null(raw_lines) || is.null(long)) {
    return(values)
  }
  for (k in which(lengths(agent_bytes) > 0L & !is.na(long) & long)) {
    line <- agent_rows$line[[k]]
    raw <- rule_raw_value(raw_lines[[line]], line == 1L,
                          agent_rows$missing_colon[[k]])
    # Trailing blanks the parser trims sit before the buffer's end too. A
    # buffer cut leaves the value its non-empty parser bytes, so `raw` has
    # a last byte.
    reaches <- isTRUE(attr(raw, "buffer_cut")) &&
      !raw[[length(raw)]] %in% as.raw(c(0x20, 0x09, 0x0a:0x0d))
    if (reaches && lookalike_split_completes(agent_bytes[[k]],
                                             raw_lines[[line]], line == 1L)) {
      values[[k]] <- rawToChar(utf8_drop_cut_tail(agent_bytes[[k]]))
    }
  }
  values
}

# Whether the incomplete UTF-8 tail of a value that reaches the line buffer
# (`bytes`) is a character the buffer split: the line's bytes just past the
# buffer (`line_bytes`, after the byte-order mark Parse() skips on line 1)
# complete it as valid UTF-8. A lone lead byte followed by ASCII is invalid
# as written and keeps today's handling.
lookalike_split_completes <- function(bytes, line_bytes, first_line) {
  kept <- length(utf8_drop_cut_tail(bytes))
  dropped <- length(bytes) - kept
  if (dropped == 0L) {
    return(FALSE)
  }
  tail <- bytes[(kept + 1L):length(bytes)]
  lead <- as.integer(tail[[1L]])
  need <- if (lead >= 0xF0L) 4L else if (lead >= 0xE0L) 3L else 2L
  skip <- 0L
  if (first_line) {
    while (skip < min(3L, length(line_bytes)) &&
             line_bytes[[skip + 1L]] == validation_bom[[skip + 1L]]) {
      skip <- skip + 1L
    }
  }
  at <- skip + validation_line_bytes + seq_len(need - dropped)
  if (max(at) > length(line_bytes)) {
    return(FALSE)
  }
  after <- line_bytes[at]
  all(after != as.raw(0x00)) && validUTF8(rawToChar(c(tail, after)))
}

# The look-alike sentence for one value or key (`text`, as the parser kept
# it; `noun` names it in the message), or NULL when it holds no look-alike.
# Only text that is valid UTF-8 is read; a bytes-marked string keeps today's
# text. Each distinct look-alike is named by code point and Unicode name
# with its first byte offset, counted from 1 at the first byte, at most ten
# (unicode_advisory_list()); the message stays ASCII. Returns
# list(sentence, spelled): `spelled` is the text with each look-alike
# replaced by its ASCII (an invisible one dropped), for the caller to
# compare; the sentence quotes it rendered as render_validation_line()
# does. `unseen` is TRUE when one of them is a space or an invisible
# character of the table's "space" or "invisible" kind (ROBO-jsecjjyo).
# A code point in `skip` that starts the text is read as other characters
# are (a U+FEFF that misplaced_byte_order_mark already names); a later one
# is named as usual. One pass over the text's bytes and code points.
lookalike_note <- function(text, noun, skip = integer()) {
  bytes <- charToRaw(text)
  # A speed path only: ASCII text holds no look-alike, and most values are
  # ASCII.
  if (length(bytes) == 0L || all(as.integer(bytes) < 0x80L)) {
    return(NULL)
  }
  # utf8ToInt() reads the bytes as written (rawToChar() drops any mark) and
  # gives a single NA for text that is not valid UTF-8, which matches no
  # table row, so such text, a bytes-marked key among it, returns NULL
  # below.
  points <- utf8ToInt(rawToChar(bytes))
  table <- validation_lookalike_code_points
  at <- match(points, table$point)
  if (points[[1L]] %in% skip) {
    at[[1L]] <- NA_integer_
  }
  hit <- which(!is.na(at))
  if (length(hit) == 0L) {
    return(NULL)
  }
  widths <- 1L + (points >= 0x80) + (points >= 0x800) + (points >= 0x10000)
  offsets <- cumsum(c(1L, widths))[seq_along(points)]
  first <- hit[!duplicated(points[hit])]
  row <- at[first]
  ascii <- table$ascii[row]
  kind <- table$kind[row]
  invisible <- !nzchar(ascii)
  space <- kind == "space"
  spelled_points <- as.list(points)
  spelled_points[hit] <- lapply(table$ascii[at[hit]], utf8ToInt)
  spelled <- intToUtf8(unlist(spelled_points, use.names = FALSE))
  shown <- render_validation_line(charToRaw(spelled))
  # A code point held more than once is named once, at its first byte
  # ("first at byte N", ROBO-tduiyzhi); "it" and "them" count the code
  # points named, not their occurrences (ROBO-jsecjjyo).
  repeated <- points[first] %in% points[hit][duplicated(points[hit])]
  named <- validation_code_point_names(points[first], table$name[row],
                                       offsets[first], repeated)
  one <- length(first) == 1L
  # What each one is. A space is spelled as an ASCII space; the no-break
  # ones and the line and paragraph separators are named so.
  what <- sprintf("looks like '%s'", ascii)
  what[invisible] <- "invisible"
  what[space] <- "a space character"
  what[space & points[first] %in% c(0x00A0, 0x2007, 0x202F)] <-
    "a no-break space"
  separator <- space & points[first] %in% validation_separator_points
  what[separator] <- "a line or paragraph separator"
  # How the spelling was made. Other non-ASCII characters are kept as
  # written, and the words say whether a look-alike was replaced, dropped,
  # or both.
  spelling <- if (all(invisible)) {
    if (one) "without it" else "without them"
  } else if (all(charToRaw(spelled) < as.raw(0x80))) {
    "written in ASCII"
  } else if (one) {
    "with ASCII in its place"
  } else if (any(invisible)) {
    # Not all invisible, so something was replaced: each part only when
    # such a character is there.
    looks <- !invisible & !space
    replaced <- c(if (any(looks)) if (sum(looks) == 1L) "the look-alike" else
                    "the look-alikes",
                  if (any(space)) if (sum(space) == 1L) "the space" else
                    "the spaces")
    paste0("with ASCII for ", paste(replaced, collapse = " and "),
           " and the invisible ", if (sum(invisible) == 1L) "one" else "ones",
           " dropped")
  } else {
    "with ASCII in their place"
  }
  held <- if (one) {
    paste0(named, ", which ", if (space) paste("is", what) else
      if (invisible) "is invisible" else what)
  } else {
    looks <- !invisible & !space
    classes <- c(if (any(looks)) "look like ASCII",
                 if (any(invisible)) "are invisible",
                 if (any(space & !separator)) "are non-ASCII spaces",
                 if (any(separator)) "are line or paragraph separators")
    paste0("characters that ", joined_or(classes), ": ",
           unicode_advisory_list(paste0(named, " (", what, ")")))
  }
  list(sentence = sprintf("The %s holds %s; %s the %s is '%s'", noun, held,
                          spelling, noun, shown),
       spelled = spelled,
       unseen = any(kind %in% c("space", "invisible")))
}

# The longest key, in bytes, that the near-miss and hidden-key caches name an
# environment entry by. R refuses a name over 10,000 bytes (ROBO-bdtxmqct);
# 1,000 is a deliberate margin below that limit, never to be raised past it.
# A longer key is checked without the cache, so a repeat is parsed again.
validation_key_cache_bytes <- 1000L

# The directive an unknown key would be without the spaces and invisible
# characters (the table's "space" and "invisible" kinds) that lead it or
# stand before its colon (ROBO-jsecjjyo), mixed with ASCII blanks: a list of
# `type` ("user-agent", "allow", "disallow" or "sitemap"), its `label` and
# the `count` of distinct such characters removed (as lookalike_note() names
# each once), or NULL. A code point in `skip` that starts the key is removed
# too but not counted (a misplaced U+FEFF its own row names); a later one
# counts as any other. A key that still holds a
# non-ASCII character once they are removed, a character inside the key, is
# left out. The rest is parsed alone as Google's parser reads it, so a typo
# or prefix form counts; `cache` (an environment) keeps each ASCII key's
# type, so a repeated key is parsed once, unless the key is over
# validation_key_cache_bytes (ROBO-bdtxmqct).
validation_hidden_key <- function(action, cache, skip = integer()) {
  points <- utf8ToInt(rawToChar(charToRaw(action)))
  if (length(points) == 0L || anyNA(points)) {
    return(NULL)
  }
  table <- validation_lookalike_code_points
  unseen <- table$point[table$kind %in% c("space", "invisible")]
  edge <- points %in% c(unseen, 0x09, 0x0B, 0x0C, 0x20)
  kept <- which(!edge)
  if (length(kept) == 0L) {
    return(NULL)
  }
  lo <- kept[[1L]]
  hi <- kept[[length(kept)]]
  outside <- setdiff(seq_along(points), lo:hi)
  if (points[[1L]] %in% skip) {
    outside <- outside[outside > 1L]
  }
  removed <- points[outside]
  count <- length(unique(removed[removed %in% unseen]))
  key <- points[lo:hi]
  if (count == 0L || any(key >= 0x80)) {
    return(NULL)
  }
  key <- intToUtf8(key)
  cached <- nchar(key, "bytes") <= validation_key_cache_bytes
  type <- if (cached) cache[[key]]
  if (is.null(type)) {
    parsed <- robotstxtr_validation_parse_(charToRaw(paste0(key, ": x\n")))
    type <- if (isTRUE(parsed$has_directive[[1L]])) parsed$type[[1L]] else ""
    if (cached) {
      assign(key, type, envir = cache)
    }
  }
  labels <- c("user-agent" = "User-agent", allow = "Allow",
              disallow = "Disallow", sitemap = "Sitemap")
  if (!type %in% names(labels)) {
    return(NULL)
  }
  list(type = type, label = labels[[type]], count = count)
}

# "a", "a or b", "a, b or c".
joined_or <- function(items) {
  n <- length(items)
  if (n <= 1L) {
    return(paste(items, collapse = ""))
  }
  paste0(toString(items[-n]), " or ", items[[n]])
}

# By cut row, the look-alike sentences of its written value (`values`, as
# the parser kept them), or "" (ROBO-wtixhwlo). The ASCII spelling is
# what a matcher that compares bytes would need, so the sentence says none
# matches. Bing or Yandex is named only when the spelling, folded to ASCII
# lower case, is one of the crawlers its backend evaluates
# (duplicate_rule_cut_engines()), read once per call. A value holding a
# space or invisible character (ROBO-jsecjjyo) names no backend: the
# package's backends are no evidence of how Bing or Yandex read such a
# value, so the caller adds what it says of them. The attribute `unseen`
# marks those rows.
user_agent_lookalike_notes <- function(values) {
  notes <- lapply(values, lookalike_note, noun = "value")
  found <- !vapply(notes, is.null, logical(1L))
  out <- character(length(values))
  attr(out, "unseen") <- logical(length(values))
  if (!any(found)) {
    return(out)
  }
  attr(out, "unseen")[found] <- vapply(notes[found], `[[`, logical(1L),
                                       "unseen")
  engines <- duplicate_rule_cut_engines()
  prefix <- yandex_prefix_tokens()
  out[found] <- vapply(notes[found], function(note) {
    folded <- ascii_lower(note$spelled)
    named <- if (!note$unseen) {
      names(engines)[vapply(engines, function(accepted) {
        folded %in% accepted
      }, logical(1L))]
    }
    # A value holding a look-alike holds a byte over 0x7F, so it is no
    # prefix of `YandexBot/3.0` either.
    how <- if (folded %in% prefix) {
      paste0("takes a group only when its value, as written, is a prefix ",
             "of `YandexBot/3.0`")
    } else {
      "compares the whole value as written"
    }
    paste0(
      note$sentence, ", which no byte compare matches to this value.",
      if (length(named) > 0L) {
        sprintf(paste0(" The package's %s matcher %s, so there '%s' does ",
                       "not match this line either."), named[[1L]], how,
                render_validation_line(charToRaw(note$spelled)))
      }
    )
  }, "")
  out
}

sitemap_invalid_url <- function() {
  list(
    code = "invalid_sitemap_url",
    message = "Sitemap value is not a valid absolute URL."
  )
}

# A check of a Sitemap value: an absolute http, https or ftp URL with a host,
# then that host's form and site (sitemap_host_findings()). Whether the
# sitemap exists is not checked (that is sitemapr's job). Returns at most one
# finding, or NULL; a finding may carry a `severity`, else it is a warning.
# One value, one rurl call: the validator checks a document's values with
# sitemap_value_diagnostics(), and this is its fallback and the tests' oracle
# (ROBO-qjynmmzw). `robots` is sitemap_robots_site() of the robots.txt URL.
sitemap_value_diagnostic <- function(value, robots = NULL) {
  pre <- sitemap_value_precheck(value)
  if (is.null(pre$scheme)) {
    return(pre$found)
  }
  parsed <- tryCatch(
    rurl::safe_parse_url(value, host_encoding = "idna",
                         url_standard = "whatwg"),
    error = function(e) NULL
  )
  found <- sitemap_parse_verdict(pre$scheme, parsed$scheme, parsed$host)
  if (!is.null(found)) {
    return(found)
  }
  sitemap_host_findings(value, parsed$host, parsed$port, robots)[[1L]]
}

# The Sitemap findings of a document's non-empty values, as a list parallel
# to `values` (a finding or NULL each). The byte prechecks run per value;
# the values that pass them go to rurl in one call, deduplicated, and each
# value reads its own parse back by match(). A value rurl throws on would
# fail the whole call, so on an error every value takes the scalar path,
# where an error invalidates only its own value (ROBO-qjynmmzw). The host
# checks read the hosts this call returned (ROBO-wcsehuey, ROBO-xhoqzawz).
sitemap_value_diagnostics <- function(values, robots_url = NA_character_) {
  pre <- lapply(values, sitemap_value_precheck)
  out <- lapply(pre, `[[`, "found")
  parse <- which(!vapply(pre, function(p) is.null(p$scheme), logical(1L)))
  if (length(parse) == 0L) {
    return(out)
  }
  robots <- sitemap_robots_site(robots_url)
  uniq <- unique(values[parse])
  cols <- tryCatch(sitemap_parse_batch(uniq), error = function(e) NULL)
  if (is.null(cols)) {
    out[parse] <- lapply(values[parse], sitemap_value_diagnostic,
                         robots = robots)
    return(out)
  }
  at <- match(values[parse], uniq)
  out[parse] <- lapply(seq_along(parse), function(j) {
    sitemap_parse_verdict(pre[[parse[[j]]]]$scheme, cols$scheme[at[[j]]],
                          cols$host[at[[j]]])
  })
  valid <- parse[vapply(out[parse], is.null, logical(1L))]
  if (length(valid) > 0L) {
    rows <- at[match(valid, parse)]
    out[valid] <- sitemap_host_findings(values[valid], cols$host[rows],
                                        cols$port[rows], robots)
  }
  out
}

# One rurl call over distinct Sitemap values: the scheme, host and port of
# each, NA where rurl rejects it (the scalar call's NULL). Both paths read
# the WHATWG URL Standard (ROBO-bbnrfsky).
sitemap_parse_batch <- function(values) {
  parsed <- rurl::safe_parse_urls(values, host_encoding = "idna",
                                  url_standard = "whatwg")
  list(scheme = parsed$scheme, host = parsed$host, port = parsed$port)
}

# The robots.txt URL's folded host, or NULL when no URL is known (supplied
# text) or it has no host. Its site key is read with the Sitemap hosts'.
sitemap_robots_site <- function(robots_url) {
  parts <- redirect_url_parts(robots_url)
  if (is.null(parts)) {
    return(NULL)
  }
  list(host = parts$host)
}

# The host findings of Sitemap values that parsed to a host, as a list
# parallel to `values` (a finding or NULL each), from the host and port the
# URL parse already returned. Each host is folded as redirect_url_parts()
# folds it (sitemap_folded_hosts()), then:
# - an internal form (sitemap_internal_host_form()) is
#   `sitemap_internal_host`, a warning (ROBO-wcsehuey);
# - otherwise, when the robots.txt URL is known, a host on another
#   registrable domain than it (redirect_site_keys(), one rurl call with the
#   robots.txt host) is `sitemap_cross_site`, info (ROBO-xhoqzawz). Scheme
#   and port are not compared;
# - otherwise, a path holding an escaped whitespace byte
#   (sitemap_path_escapes()) is `sitemap_escaped_whitespace`, info.
# A line gets at most one of them, in that order.
sitemap_host_findings <- function(values, hosts, ports, robots) {
  folded <- sitemap_folded_hosts(values, hosts)
  form <- sitemap_internal_host_form(folded)
  escape <- sitemap_path_escapes(values)
  sites <- rep(NA_character_, length(folded))
  robots_site <- NA_character_
  public <- which(!is.na(folded) & is.na(form))
  if (!is.null(robots) && length(public) > 0L) {
    keys <- redirect_site_keys(c(robots$host, folded[public]))
    robots_site <- keys[[1L]]
    sites[public] <- keys[-1L]
  }
  lapply(seq_along(folded), function(k) {
    if (!is.na(form[[k]])) {
      sitemap_internal_host_finding(folded[[k]], ports[[k]], form[[k]])
    } else if (!is.na(sites[[k]]) && !identical(sites[[k]], robots_site)) {
      sitemap_cross_site_finding(folded[[k]], robots$host)
    } else if (!is.na(escape[[k]])) {
      sitemap_escaped_whitespace_finding(escape[[k]])
    }
  })
}

# The first escaped whitespace byte in each Sitemap value's path, as written
# (`%20`, `%09` to `%0D`, hex in either case), or NA. The path runs from the
# end of the authority to the first `?` or `#`, so an escape in the query, the
# fragment or the userinfo is not read; nor are `+`, `%2520` or `%C2%A0`.
sitemap_path_escapes <- function(values) {
  path <- sub("^[A-Za-z][A-Za-z0-9+.-]*:[/\\\\]*[^/\\\\?#]*([^?#]*).*$",
              "\\1", values, useBytes = TRUE)
  at <- regexpr("%(20|0[9A-Da-d])", path, perl = TRUE, useBytes = TRUE)
  out <- rep(NA_character_, length(values))
  out[at > 0L] <- regmatches(path, at)
  out
}

sitemap_escaped_whitespace_finding <- function(escape) {
  name <- switch(ascii_lower(escape),
    "%20" = "space", "%09" = "tab", "%0a" = "line feed",
    "%0b" = "vertical tab", "%0c" = "form feed", "carriage return"
  )
  list(
    code = "sitemap_escaped_whitespace",
    severity = "info",
    message = sprintf(
      paste0(
        "Sitemap URL path holds an escaped %s ('%s'). It is a valid URL, but ",
        "a %s in a sitemap URL is unusual and often left from a file name; ",
        "check the URL is intended."
      ),
      name, escape, name
    )
  )
}

# Each Sitemap value's host as redirect_url_parts() folds it
# (robots_host_fold(), root dot dropped), or NA. robots_host_fold() parses
# its URL again when a `%` or non-ASCII byte could change the host; only one
# in the host part as written can, so a value with neither there is
# lower-cased as is, and the rest are folded once per distinct value
# (ROBO-xhoqzawz). A value whose host part this does not find is folded.
sitemap_folded_hosts <- function(values, hosts) {
  out <- rep(NA_character_, length(values))
  ok <- !is.na(hosts) & nzchar(hosts)
  out[ok] <- ascii_lower(hosts[ok])
  authority <- sub("^[A-Za-z][A-Za-z0-9+.-]*:[/\\\\]*([^/\\\\?#]*).*$", "\\1",
                   values, useBytes = TRUE)
  fold <- which(ok & grepl("[^\\x01-\\x7F]|%", authority, perl = TRUE,
                           useBytes = TRUE))
  if (length(fold) > 0L) {
    uniq <- !duplicated(values[fold])
    once <- vapply(fold[uniq], function(k) {
      robots_host_fold(values[[k]], hosts[[k]])
    }, character(1L))
    out[fold] <- once[match(values[fold], values[fold][uniq])]
  }
  out <- sub("\\.$", "", out)
  out[!is.na(out) & !nzchar(out)] <- NA_character_
  out
}

# The internal form of each folded host, or NA (ROBO-wcsehuey):
# - "localhost": `localhost` or a name under it (RFC 6761 section 6.3
#   reserves the whole tree);
# - "ipv4": four dot-separated decimal octets of 0 to 255, any address;
# - "single_label": no `.`, and not a bracketed IPv6 literal (`[::1]`).
# Any other name of two or more labels, such as one under `.internal`,
# `.local` or `.lan`, and IPv6 literals, are not read as internal.
sitemap_internal_host_form <- function(hosts) {
  out <- rep(NA_character_, length(hosts))
  ok <- !is.na(hosts) & !startsWith(hosts, "[")
  octet <- "([0-9]{1,3})"
  octets <- regmatches(hosts, regexec(
    paste0("^", paste(rep(octet, 4L), collapse = "\\."), "$"), hosts
  ))
  ipv4 <- vapply(octets, function(m) {
    length(m) == 5L && all(as.integer(m[-1L]) <= 255L)
  }, logical(1L))
  out[ok & !grepl(".", hosts, fixed = TRUE)] <- "single_label"
  out[ok & ipv4] <- "ipv4"
  out[ok & (hosts == "localhost" | endsWith(hosts, ".localhost"))] <-
    "localhost"
  out
}

sitemap_internal_host_finding <- function(host, port, form) {
  # An IPv4 literal may be a public address, so its message claims no
  # reachability for it, only for the private and loopback ones.
  internal <- "it is probably an internal URL left in the file."
  shown <- switch(form,
    localhost = paste("is a `localhost` name, which the public cannot reach;",
                      internal),
    ipv4 = paste("is an IP address, not a host name; if it is a private or",
                 "loopback address, crawlers cannot reach it and", internal),
    paste("is a single-label host, which the public cannot reach;", internal)
  )
  at <- if (is.na(port)) "" else sprintf(" on port %s", port)
  list(
    code = "sitemap_internal_host",
    message = sprintf("Sitemap URL host '%s'%s %s", host, at, shown)
  )
}

sitemap_cross_site_finding <- function(host, robots_host) {
  list(
    code = "sitemap_cross_site",
    severity = "info",
    message = sprintf(
      paste0(
        "Sitemap URL host '%s' is on another site than this robots.txt's ",
        "host '%s'. Hosting a sitemap there is allowed, but Google documents ",
        "that a robots.txt reference lets a sitemap list only the referring ",
        "site's URLs (\"Build and submit a sitemap\", cross-submission with ",
        "robots.txt). Check the line is intended, not left from a staging or ",
        "copied site."
      ),
      host, robots_host
    )
  )
}

# A parsed Sitemap value is valid when rurl read the same scheme and a host.
sitemap_parse_verdict <- function(scheme, parsed_scheme, host) {
  has_host <- is.character(host) && length(host) == 1L && !is.na(host) &&
    nzchar(host)
  if (!identical(parsed_scheme, scheme) || !has_host) {
    return(sitemap_invalid_url())
  }
  NULL
}

# The byte checks of a Sitemap value that need no URL parse, as
# list(found, scheme): `found` is the finding they settle, and `scheme` the
# lower-case scheme of a value that passes them all and goes on to rurl. The
# authority check is one of them: rurl takes the host of "https:///s.xml" and
# "https://\s.xml" from the path.
sitemap_value_precheck <- function(value) {
  invalid <- list(found = sitemap_invalid_url(), scheme = NULL)
  if (!grepl("^[A-Za-z][A-Za-z0-9+.-]*:", value, useBytes = TRUE)) {
    return(invalid)
  }
  bytes <- charToRaw(value)
  colon <- match(charToRaw(":"), bytes)
  token <- bytes[seq_len(colon - 1L)]
  # A host and port without a scheme ("x.com:8080/s.xml",
  # "localhost:8080/s.xml"): the token before ':' holds a '.' or a digit
  # follows the ':'. No scheme the check allows has either.
  port_follows <- length(bytes) > colon &&
    bytes[[colon + 1L]] %in% charToRaw("0123456789")
  if (charToRaw(".") %in% token || port_follows) {
    return(invalid)
  }
  scheme <- ascii_lower(rawToChar(token))
  if (!scheme %in% c("http", "https", "ftp")) {
    return(list(found = list(
      code = "unsupported_sitemap_scheme",
      message = sprintf(
        "Sitemap URL scheme '%s' is not http, https or ftp.", scheme
      )
    ), scheme = NULL))
  }
  # The scheme must be followed by "//" and an authority. This check does not
  # rely on rurl rejecting a scheme without "//" ("http:example.com"): a
  # more lenient rurl must not let one pass.
  if (length(bytes) < colon + 2L ||
        !identical(bytes[colon + 1:2], charToRaw("//"))) {
    return(invalid)
  }
  # The host is not empty: a '/', '\', '?' or '#' right after "//", or the
  # end of the value, leaves the authority empty (RFC 3986 section 3.2). A
  # recipient rejects an http or https URI with an empty host (RFC 9110
  # sections 4.2.1 and 4.2.2), and ftp needs a host (RFC 1738 section 3.2).
  # rurl reads the host of "https:///s.xml" and "https://\s.xml" from the
  # path, so only this byte check flags them (ROBO-lrzrdsrx, ROBO-ujuviczh).
  if (empty_authority(value)) {
    return(invalid)
  }
  # A raw space, tab, VT, FF, DEL or other control byte, after the parser's
  # trim, makes no URL. The WHATWG parse would escape it as `%20` or the like,
  # or drop a tab, and pass the value; the owner keeps it refused
  # (ROBO-ujuviczh). It runs last, so a value with a blank and another
  # scheme stays unsupported_sitemap_scheme.
  if (any(bytes %in% url_blank_control_bytes)) {
    return(invalid)
  }
  list(found = NULL, scheme = scheme)
}

validation_ascii_action <- function(action, type) {
  if (!identical(type, "unknown")) {
    return(type)
  }
  if (identical(Encoding(action), "bytes")) {
    return("unknown")
  }
  ascii_lower(action)
}

# A key as validation_prefix_key_message() quotes it (ROBO-xcmvvlkr): a key
# over 64 bytes cut to its first 60 bytes, back to the start of a UTF-8
# character, and "...", as ai_training_name() shortens a name; then rendered,
# and a backtick written as \x60 (the message's code span ends at one). The
# bytes are cut before they are rendered or escaped, so a cut never splits
# an `\xHH` escape or `\x60` (ROBO-tduiyzhi).
validation_prefix_key_shown <- function(bytes) {
  tail <- ""
  if (length(bytes) > 64L) {
    # While the first byte cut off continues a character, the cut splits
    # it: keep less, at most three bytes less (a UTF-8 character is at most
    # four bytes long).
    keep <- 60L
    continues <- function(byte) bitwAnd(as.integer(byte), 0xC0L) == 0x80L
    while (keep > 57L && continues(bytes[[keep + 1L]])) {
      keep <- keep - 1L
    }
    bytes <- bytes[seq_len(keep)]
    tail <- "..."
  }
  paste0(gsub("`", "\\x60", render_validation_line(bytes), fixed = TRUE),
         tail)
}

# The key of an Allow, Disallow or User-agent line as the Google parser cut
# it (GetKeyAndValueFrom, src/robots.cc), rendered for a message, when it is
# not exactly `allow`, `disallow` or `user-agent`; NULL when it is
# (ROBO-xglcoagv, ROBO-lgoehhhq). The
# parser hands R only the type of a known key, so the key is derived again
# from the line's bytes: the BOM prefix Parse() skips on line 1, leading
# ASCII whitespace, the separator (the first `:`, or the first SP or HT when
# the parser reported a missing colon) and trailing whitespace. The parser
# also ends the line at a NUL and at `#`, but it found its separator before
# both, and that cut line is a prefix of these bytes, so the first separator
# here is the same one and neither cut can change the key. It returns
# list(shown, bytes): the key rendered for the message, and the key's bytes for
# lookalike_note() (ROBO-xcmvvlkr).
validation_prefix_key <- function(bytes, line, type, missing_colon) {
  if (identical(line, 1L)) {
    bom <- as.raw(c(0xef, 0xbb, 0xbf))
    skip <- 0L
    while (skip < min(3L, length(bytes)) &&
             bytes[[skip + 1L]] == bom[[skip + 1L]]) {
      skip <- skip + 1L
    }
    bytes <- bytes[seq_len(length(bytes) - skip) + skip]
  }
  space <- as.raw(c(0x20, 0x09, 0x0a, 0x0b, 0x0c, 0x0d))
  # The parser found a non-empty key on this line, so `lead` is never empty.
  lead <- which(!bytes %in% space)
  bytes <- bytes[lead[[1L]]:length(bytes)]
  separator <- as.raw(if (missing_colon) c(0x20, 0x09) else 0x3a)
  stop_at <- which(bytes %in% separator)
  key <- if (length(stop_at) == 0L) {
    bytes
  } else {
    bytes[seq_len(stop_at[[1L]] - 1L)]
  }
  kept <- which(!key %in% space)
  key <- key[seq_len(if (length(kept) == 0L) 0L else max(kept))]
  folded <- as.integer(key)
  upper <- folded >= 0x41 & folded <= 0x5a
  folded[upper] <- folded[upper] + 32L
  if (identical(folded, as.integer(charToRaw(type)))) {
    return(NULL)
  }
  list(shown = validation_prefix_key_shown(key), bytes = key)
}

# The look-alike sentence of lookalike_note() for a key, with its ASCII spelling
# shortened and escaped as validation_prefix_key_shown() shortens the key, and
# each byte offset said to be of the key (ROBO-xcmvvlkr). lookalike_note()
# ends its sentence with that spelling, uncut and with a backtick raw; were
# it ever to end otherwise, the sentence is kept as lookalike_note() wrote
# it, offsets said of the key, rather than abort the validation
# (ROBO-tduiyzhi).
validation_prefix_key_sentence <- function(note) {
  spelled <- charToRaw(note$spelled)
  quoted <- paste0("'", render_validation_line(spelled), "'")
  if (!endsWith(note$sentence, quoted)) {
    return(gsub("at byte ([0-9]+)", "at byte \\1 of the key", note$sentence))
  }
  head <- substr(note$sentence, 1L, nchar(note$sentence) - nchar(quoted))
  head <- gsub("at byte ([0-9]+)", "at byte \\1 of the key", head)
  paste0(head, "'", validation_prefix_key_shown(spelled), "'")
}

# Google's reading of the key, then `note` (lookalike_note()'s list for a key
# holding a look-alike, space or invisible character, or NULL), then `state`
# (prefix_rule_state_sentence(), or NULL), then only the generic clause about
# Bing and Yandex: the message states nothing a recorded source does not
# back (ROBO-lgoehhhq, ROBO-xcmvvlkr). A Disallow-type key then gets the
# Content-Signal stance (no operator documents the directive) and the
# pointer to a separate training group (ROBO-xekipkgh).
validation_prefix_key_message <- function(key, type, note = NULL,
                                          state = NULL) {
  name <- switch(type, disallow = "Disallow", allow = "Allow",
                 "user-agent" = "User-agent")
  what <- switch(type, disallow = "a Disallow rule", allow = "an Allow rule",
                 "user-agent" = "a User-agent line")
  message <- paste0(
    "Google reads key `", key, "` as ", name, " (prefix match), so for ",
    "Google this line is ", what, "; RFC 9309 defines no such record. ",
    if (!is.null(note)) paste0(validation_prefix_key_sentence(note), ". "),
    if (!is.null(state)) paste0(state, " "),
    "Bing and Yandex may read this line differently."
  )
  if (identical(type, "disallow")) {
    message <- paste(message, prefix_key_training_note(key))
  }
  message
}

prefix_key_training_note <- function(key) {
  paste0(
    "No crawler operator documents a `", key, "` directive. ",
    "For an AI-training opt-out, use a separate ",
    "`User-agent: __usage_ai-training` group, not stacked under another ",
    "User-agent line."
  )
}

# By line, what a Disallow Google reads by prefix does there now
# (ROBO-xdzgtkmm), or NULL where accepted_directive_prefix still reports it.
# `is_prefix` marks those lines; any other Disallow, an accepted typo such as
# `Disalow` included, is a real one. The rules of the crawlers the line's
# group names are merged and compared by canonical value, as in
# tied_disallow_diagnostics(), and each crawler is read on its own:
# - covered: a real Disallow anywhere, or else an earlier prefix key, gives
#   it the same rule. The line is redundant when every crawler is, and `by`
#   holds the first such line of each.
# - otherwise the line is live when some crawler not covered has no
#   identical Allow, and `accepted_directive_prefix_canceled` when each has
#   one: `allow` is the first, `more` whether there are others. `names` are
#   the crawlers meant.
# NULL: a value that is empty or matches nothing, a group naming no crawler,
# a file over 512,000 bytes (`big`), and, on a cut body (`truncated`), any
# state but redundant, the one that lines past the cut cannot change.
# Bingbot and AdIdxBot obey some of these keys (`bing`,
# bing_crawler_readings(); ROBO-tteivedo). `obeyed` names those of them that
# apply a redundant line and get the same rule from no other line, or a
# canceled one and no identical Allow. `note` ends a message that gives no
# advice, for a line of these two: bing_names_note where the file holds a
# field name of that kind, engine_groups_note where the advice would join or
# part groups for another reader (engine_joins(), from `views`).
prefix_rule_effects <- function(groups, is_prefix, truncated, big,
                                bing = NULL, views = NULL) {
  out <- vector("list", length(is_prefix))
  rules <- groups$rules
  rules <- rules[substr(rules$value, 1L, 1L) %in% c("/", "*"), , drop = FALSE]
  rules$type[is_prefix[rules$line]] <- "prefix"
  if (big || !any(rules$type == "prefix")) {
    return(out)
  }
  rules <- rules[rules$value %in% rules$value[rules$type == "prefix"], ,
                 drop = FALSE]
  expand <- validation_token_expander(groups)
  by_rule <- expand(rules$group)
  owner <- by_rule$owner
  line <- rules$line[owner]
  type <- rules$type[owner]
  same <- paste(by_rule$class, rules$value[owner], sep = "\n")
  same <- match(same, unique(same))
  # Rows are in file order, so the first of a type has its smallest line.
  first <- function(k) line[type == k][match(same, same[type == k])]
  allow <- first("allow")
  allows <- tabulate(same[type == "allow"], max(same, 0L))[same]
  earlier <- first("prefix")
  earlier[which(earlier >= line)] <- NA_integer_
  real <- first("disallow")
  cover <- ifelse(is.na(real), earlier, real)

  agents <- groups$agents
  label <- ifelse(agents$global, "*", agents$crawler)
  class <- attr(expand, "class_of")[ifelse(agents$global, "*", agents$key)]
  class[agents$misnamed] <- NA_integer_
  # Group ids count up from 1, so a group is found by position.
  in_group <- split(seq_len(nrow(agents)), agents$group)
  # By crawler and line, whether it applies the rule there and, of the rules
  # it applies, no other Disallow (`disallow`) or no Allow (`allow`) is the
  # same.
  by_line <- function(flag) {
    out <- logical(length(is_prefix))
    out[groups$rules$line[flag]] <- TRUE
    out
  }
  alone <- lapply(bing, function(read) {
    key <- paste(groups$rules$value, read, sep = "\n")
    key[is.na(read)] <- NA_character_
    is_allow <- groups$rules$type == "allow"
    disallows <- key
    disallows[is_allow] <- NA_character_
    repeated <- duplicated(disallows) | duplicated(disallows, fromLast = TRUE)
    list(disallow = by_line(!is.na(key) & !repeated),
         allow = by_line(!is.na(key) & !key %in% key[is_allow]))
  })
  obeyed <- function(at, type) {
    names(alone)[vapply(alone, function(own) own[[type]][[at]], NA)]
  }
  # One group's rules follow each other, so the last names often serve again.
  named <- NULL
  own <- which(type == "prefix")
  joining <- NULL
  for (rows in split(own, owner[own])) {
    at <- line[[rows[[1L]]]]
    left <- rows[is.na(cover[rows])]
    free <- left[is.na(allow[left])]
    note <- if (!is.null(groups$bing_crawlers)) {
      bing_names_note
    } else if (length(free) == 0L) {
      if (is.null(joining)) {
        keys <- which(is_prefix)
        sole <- keys %in% groups$rules$line[sole_rules(groups)]
        joining <- c(
          keys[!sole][engine_joins(groups, views, keys[!sole])],
          keys[sole][engine_joins(groups, views, keys[sole], kept = TRUE)]
        )
      }
      if (at %in% joining) engine_groups_note
    }
    if (length(left) == 0L) {
      by <- sort(unique(cover[rows]))
      out[[at]] <- list(code = "accepted_directive_prefix_redundant",
                        severity = "info", by = by, note = note,
                        obeyed = obeyed(at, "disallow"))
      next
    }
    if (truncated) {
      next
    }
    meant <- if (length(free) > 0L) free else left
    wanted <- c(rules$group[[owner[[rows[[1L]]]]]], by_rule$class[meant])
    if (!identical(wanted, named)) {
      named <- wanted
      k <- in_group[[wanted[[1L]]]]
      crawlers <- prefix_rule_names(label[k[class[k] %in% wanted[-1L]]])
    }
    if (is.null(crawlers)) {
      next
    }
    out[[at]] <- list(
      code = if (length(free) > 0L) {
        "accepted_directive_prefix_live"
      } else {
        "accepted_directive_prefix_canceled"
      },
      severity = "warning",
      names = crawlers,
      allow = min(allow[meant]),
      note = if (length(free) == 0L) note,
      obeyed = if (length(free) == 0L) obeyed(at, "allow"),
      more = any(allows[meant] > 1L) || length(unique(allow[meant])) > 1L
    )
  }
  out
}

# The crawlers `found` for a message: each once in any case, five, then a
# count, as near_miss_neighbors() labels them; NULL for none.
prefix_rule_names <- function(found, cap = 5L) {
  found <- found[!duplicated(ascii_lower(found))]
  if (length(found) == 0L) {
    return(NULL)
  }
  shown <- ai_training_name(gsub("`", "\\x60", utils::head(found, cap),
                                 fixed = TRUE))
  joined_and(sprintf("`%s`", shown), max(0L, length(found) - cap))
}

# The message of a line prefix_rule_effects() states: what the key is, what
# the line does on Google now and what to do, then the look-alike note and
# the AI-training pointer. The line can go in every state, but a group's only
# rule line keeps the next User-agent line from joining it, so there an empty
# `Allow:` takes its place. An empty `Disallow:` would allow every URL on
# Yandex, over a rule another group gives the same crawler.
# Google reads `Disallow /z` as a rule and the package's Bing matcher does
# not, so a live line's
# message asks for a line every reader takes as one (ROBO-gudcxwpk). The other
# two states keep "no rule", as Google reads it: engine_joins() has checked
# that advice, and an `Allow:` beside a line only Google reads could part
# groups for the RFC 9309 matcher.
# A value shortened or escaped for the message is not offered as text to
# write. A redundant or canceled line with a `note` gets no advice, only what
# Bingbot or AdIdxBot does with it (`obeyed`) and that note.
prefix_rule_effect_message <- function(key, value, effect, note = NULL) {
  shown <- validation_prefix_key_shown(charToRaw(value))
  what <- paste0("`", key, "` is not a standard directive: Google reads the ",
                 "line as `Disallow: ", shown, "`, other parsers may ignore ",
                 "it, and Bing and Yandex may read this line differently.")
  blocks <- paste0(
    if (value %in% c("/", "/*")) {
      "the whole site"
    } else {
      paste0("paths matching `", shown, "`")
    },
    " for User-agent ", effect$names, ", except where an Allow rule wins."
  )
  now <- switch(
    sub("accepted_directive_prefix_", "", effect$code, fixed = TRUE),
    redundant = paste0(
      "It changes nothing on Google: ", joined_rule_lines(effect$by),
      " already ", if (length(effect$by) == 1L) "gives" else "give",
      " these crawlers the same rule."
    ),
    canceled = paste0(
      "It blocks nothing on Google today only because of the Allow on line ",
      effect$allow,
      if (effect$more) " and any other identical one for these crawlers",
      "; without ", if (effect$more) "them" else "it",
      ", Google would block ", blocks
    ),
    live = paste("Google now blocks", blocks)
  )
  live <- effect$code == "accepted_directive_prefix_live"
  advice <- if (!is.null(effect$note) && !live) {
    c(prefix_rule_obeyed(effect), effect$note)
  } else {
    paste0(
      if (live) "If you did not mean to block this, delete" else "Delete",
      " the line. If ",
      if (live) {
        paste("its group has no other line that starts with exactly `Allow:`",
              "or `Disallow:`, colon included, write an empty `Allow:` in its",
              "place")
      } else {
        paste("that leaves its group with no rule, write an empty `Allow:`",
              "there")
      },
      ", which keeps the next User-agent line out of the group.",
      if (live) " If you did, write ",
      if (live && identical(shown, value)) {
        paste0("`Disallow: ", value, "`.")
      } else if (live) {
        "the same value after `Disallow:`."
      }
    )
  }
  paste(c(what, now, advice,
          if (!is.null(note)) {
            paste0(validation_prefix_key_sentence(note), ".")
          },
          prefix_key_training_note(key)), collapse = " ")
}

# What Bingbot and AdIdxBot do with a line that Google gets nothing from
# (`effect$obeyed`; ROBO-tteivedo), NULL for neither.
prefix_rule_obeyed <- function(effect) {
  if (length(effect$obeyed) == 0L) {
    return(NULL)
  }
  several <- length(effect$obeyed) > 1L
  paste0(
    paste(bing_crawler_labels[effect$obeyed], collapse = " and "),
    if (several) " obey this line" else " obeys this line",
    if (is.null(effect$by)) {
      paste(if (several) " and follow" else " and follows",
            "no identical Allow")
    } else {
      paste(", and", joined_rule_lines(effect$by),
            if (length(effect$by) == 1L) "does" else "do",
            "not give", if (several) "them" else "it", "the same rule")
    },
    "."
  )
}

# By line, what prefix_rule_state_sentence() reads (ROBO-xekipkgh), built
# once per document from the rows tied_disallow_diagnostics() already found,
# so each sentence is a lookup (ROBO-dbvmxcfw). `rule_at` indexes
# `groups$rules` (0 for a line holding no rule of a group); `tied_allow` is
# the Allow line a tie names (NA for none) and `tied_more` whether the file
# holds another Allow of the same value.
prefix_rule_states <- function(groups, tied, n_lines) {
  rules <- groups$rules
  rule_at <- integer(n_lines)
  rule_at[rules$line] <- seq_len(nrow(rules))
  tied_line <- vapply(tied, `[[`, integer(1L), "line")
  tied_hit <- vapply(tied, `[[`, integer(1L), "allow_line")
  tied_allow <- rep(NA_integer_, n_lines)
  tied_allow[tied_line] <- tied_hit
  allow_values <- rules$value[rules$type == "allow"]
  distinct <- unique(allow_values)
  allow_count <- tabulate(match(allow_values, distinct), length(distinct))
  tied_more <- logical(n_lines)
  tied_more[tied_line] <- allow_count[
    match(rules$value[rule_at[tied_line]], distinct)
  ] > 1L
  list(rules = rules, rule_at = rule_at, tied_allow = tied_allow,
       tied_more = tied_more)
}

# The sentence a Disallow-type prefix key's accepted_directive_prefix row
# adds (ROBO-xekipkgh), for the lines prefix_rule_effects() gives no state
# (ROBO-xdzgtkmm): what the line `line` (row `i` of the parse) does on Google
# now, from the structural checks only, never a probe. NULL when no proof
# applies (a line before any User-agent, which rule_without_user_agent
# reports; a group naming no crawler): the message's first sentence already
# says Google reads it as a Disallow rule.
# - An empty value blocks nothing; a value not led by `/` or `*` never
#   matches.
# - In a body over 512,000 bytes (`big`), past what Google reads, the line
#   or the one that ties or repeats it may be unread, so what it does on
#   Google is not stated, as near_miss_sentence() leaves it out.
# - Tied by an identical Allow (disallow_tied_by_allow): dormant until that
#   Allow goes. tied_disallow_diagnostics() names the smallest Allow line,
#   so another identical Allow is named in general terms.
# - Otherwise, on a body cut at max_bytes (`truncated`), Google applies it to
#   the crawlers its group names, as near_miss_sentence() names them (each
#   once in any case, five, then a count, backticks escaped, long names cut).
#   A line past the cut may tie it, so the sentence says the rest was not
#   read. Only Google's reading is stated: no AI reader is named.
prefix_rule_state_sentence <- function(line, i, states, neighbors,
                                       truncated = FALSE, big = FALSE,
                                       cap = 5L) {
  k <- states$rule_at[[line]]
  if (k == 0L) {
    return(NULL)
  }
  value <- states$rules$value[[k]]
  if (!nzchar(value)) {
    return("Its value is empty, so it blocks nothing.")
  }
  if (!substr(value, 1L, 1L) %in% c("/", "*")) {
    return(paste("Its value does not start with `/` or `*`, so it matches",
                 "no path."))
  }
  if (big) {
    return(paste0("The file is over 512,000 bytes, past what Google reads, ",
                  "so what the line does on Google is not stated."))
  }
  allow <- states$tied_allow[[line]]
  if (!is.na(allow)) {
    return(sprintf(
      paste0("It has no effect now: the Allow on line %d has the identical ",
             "pattern and Allow wins ties; removing %s would make it block."),
      allow, if (states$tied_more[[line]]) {
        "that Allow and any other identical one"
      } else {
        "that Allow"
      }
    ))
  }
  group <- neighbors$group_of[[i]]
  first_row <- neighbors$first_row[[group]]
  base <- if (first_row > 1L) neighbors$first_count[[first_row - 1L]] else 0L
  distinct <- neighbors$first_count[[i]] - base
  if (!truncated || distinct == 0L) {
    return(NULL)
  }
  named <- joined_and(sprintf("`%s`", neighbors$first_label[
    base + seq_len(min(distinct, cap))
  ]), max(0L, distinct - cap))
  sprintf(paste0("Google applies it as `Disallow: %s` to the crawlers of its ",
                 "group: %s. The body was cut, and lines past the cut were ",
                 "not read."),
          validation_prefix_key_shown(charToRaw(value)), named)
}

# The directive an unknown key is a near miss of (ROBO-klmjfsvd): "user-agent",
# "allow" or "disallow", or NULL. Only a key of ASCII bytes is read: a
# non-ASCII one is left to the look-alike note (ROBO-wtixhwlo) and the
# invisible-character checks, and this also leaves out a key a misplaced BOM
# starts (ROBO-atkmqcov) and a key that is not valid UTF-8 (marked "bytes"),
# both of which hold a byte over 0x7F. A key Google reads (the typo and
# prefix forms) is never unknown, so it never gets here. The key, folded
# with ascii_lower(), is a near miss when it is `deny`, when it equals one of
# the three once its leading non-letters are removed (`/Disallow`), or when
# it is within an optimal-string-alignment distance of 1 of `allow` or 2 of
# `disallow` or `user-agent`. A key in range of both `allow` and `disallow`
# (`Dallow`, `Sallow`: one edit from the first, two from the second)
# resembles neither, as which one was meant cannot be told.
validation_near_miss_key <- function(action) {
  bytes <- charToRaw(action)
  if (length(bytes) == 0L || any(bytes > as.raw(0x7f))) {
    return(NULL)
  }
  key <- ascii_lower(action)
  if (identical(key, "deny")) {
    return("disallow")
  }
  lower <- charToRaw(key)
  letter <- which(lower >= as.raw(0x61) & lower <= as.raw(0x7a))
  if (length(letter) > 0L && letter[[1L]] > 1L) {
    stripped <- rawToChar(lower[letter[[1L]]:length(lower)])
    if (stripped %in% c("allow", "disallow", "user-agent")) {
      return(stripped)
    }
  }
  validation_near_miss(action, c("allow", "disallow", "user-agent"),
                       budget = c(1L, 2L, 2L))
}

# The shared near-miss match (ROBO-zinrdljp): `value` against each of
# `targets`, both compared as ASCII after ascii_lower(). A value holding a
# byte over 0x7F is NULL before anything is folded, as chartr() and gsub()
# would fail on invalid UTF-8; non-ASCII is left to the look-alike and
# invisible-character notes. `targets` must be ASCII (the callers pass
# constants). `budget` is the edit budget of each target, recycled to the
# number of targets: a target is in range when validation_osa_distance() is
# at most its budget, so an exact match (distance 0) is a hit. With
# `fold_separators`, `-`, `_`, `.` and spaces are dropped from both sides
# first, so targets that fold to the same string cancel each other: a caller
# folds and dedupes its targets itself. With `first_char`, a target counts
# only when its first byte is the value's, compared after the separator
# folding; an empty value or target never counts then. Without `first_char`
# the length check alone applies, so an empty value is compared by length.
# Returns the one target in range, or NULL when none is, or when more than
# one is: a value in range of two resembles neither.
validation_near_miss <- function(value, targets, budget = 1L,
                                 fold_separators = FALSE, first_char = FALSE) {
  if (any(charToRaw(value) > as.raw(0x7f))) {
    return(NULL)
  }
  fold <- function(x) {
    x <- ascii_lower(x)
    if (fold_separators) {
      x <- gsub("[-_. ]", "", x)
    }
    x
  }
  lower <- charToRaw(fold(value))
  budget <- rep_len(as.integer(budget), length(targets))
  near <- vapply(seq_along(targets), function(i) {
    target <- charToRaw(fold(targets[[i]]))
    # A value whose length is out of range is not compared, so a long value
    # costs nothing.
    if (abs(length(lower) - length(target)) > budget[[i]]) {
      return(NA_integer_)
    }
    if (first_char && (length(lower) == 0L || length(target) == 0L ||
                         lower[[1L]] != target[[1L]])) {
      return(NA_integer_)
    }
    validation_osa_distance(lower, target)
  }, integer(1L))
  hit <- targets[!is.na(near) & near <= budget]
  if (length(hit) != 1L) {
    return(NULL)
  }
  hit
}

# The optimal-string-alignment distance between two raw vectors: insertions,
# deletions, substitutions and a swap of two adjacent bytes count 1 each. The
# bytes both start with and both end with cost nothing, so they are dropped
# first.
validation_osa_distance <- function(a, b) {
  shared <- function(a, b) {
    k <- min(length(a), length(b))
    match(FALSE, a[seq_len(k)] == b[seq_len(k)], k + 1L) - 1L
  }
  skip <- shared(a, b)
  a <- rev(a[seq_along(a) > skip])
  b <- rev(b[seq_along(b) > skip])
  skip <- shared(a, b)
  a <- a[seq_along(a) > skip]
  b <- b[seq_along(b) > skip]
  n <- length(a)
  m <- length(b)
  d <- matrix(0L, n + 1L, m + 1L)
  d[, 1L] <- 0:n
  d[1L, ] <- 0:m
  for (i in seq_len(n)) {
    for (j in seq_len(m)) {
      cost <- if (a[[i]] == b[[j]]) 0L else 1L
      best <- min(d[i, j + 1L] + 1L, d[i + 1L, j] + 1L, d[i, j] + cost)
      if (i > 1L && j > 1L && a[[i]] == b[[j - 1L]] &&
            a[[i - 1L]] == b[[j]]) {
        best <- min(best, d[i - 1L, j - 1L] + 1L)
      }
      d[i + 1L, j + 1L] <- best
    }
  }
  d[n + 1L, m + 1L]
}

# For near_miss_sentence() (ROBO-klmjfsvd), computed once per document so
# that each sentence costs the same whatever the file holds (ROBO-dbvmxcfw).
# All of it is Google's reading: `groups` is validation_groups(), which
# joins User-agent lines as Google's parser does.
# By parsed row: the last User-agent, Allow or Disallow row before it (0
# when none), the first User-agent row after it (n + 1 when none), the
# Allow and Disallow rows Google reads counted up to it, the group of a
# User-agent or rule row, and the crawlers each group names counted up to
# it, each once in any ASCII case.
# By group: its first User-agent row and whether it holds a rule.
# By line: whether a user_agent_joined_across_directive row is on it.
near_miss_neighbors <- function(parsed, groups, joined) {
  n <- nrow(parsed)
  index <- seq_len(n)
  agent <- parsed$has_directive & parsed$type == "user-agent"
  rule <- parsed$has_directive & parsed$type %in% c("allow", "disallow")
  next_agent <- rev(cummin(rev(ifelse(agent, index, n + 1L))))
  last_line <- max(parsed$line, 0L)
  row_of <- match(seq_len(last_line), parsed$line)
  agents <- groups$agents
  n_groups <- max(agents$group, 0L)
  agent_row <- row_of[agents$line]
  group_of <- rep(NA_integer_, n)
  group_of[agent_row] <- agents$group
  group_of[row_of[groups$rules$line]] <- groups$rules$group
  first_row <- integer(n_groups)
  first_row[rev(agents$group)] <- rev(agent_row)
  # A line whose token runs on into a hidden directive key names no crawler
  # anyone meant, and one hiding a spaced key is named by its token
  # (ROBO-bkzqgvai).
  named <- nzchar(agents$name) & !agents$misnamed
  label <- ifelse(agents$global, "*", agents$crawler)
  first <- named & !duplicated(data.frame(agents$group, ascii_lower(label)))
  first_at <- logical(n)
  first_at[agent_row[first]] <- TRUE
  is_joined <- logical(last_line)
  is_joined[joined] <- TRUE
  # Printed in a code span: a backtick is written as the escape printed
  # values use for other bytes, and a long name is cut as other rows cut it.
  shown <- ai_training_name(gsub("`", "\\x60", label[first], fixed = TRUE))
  list(
    prev_kept = cummax(ifelse(agent | rule, index, 0L)),
    next_agent = c(next_agent[-1L], n + 1L),
    rule_count = cumsum(rule),
    rule_rows = which(rule),
    group_of = group_of,
    first_row = first_row,
    has_rule = tabulate(groups$rules$group, n_groups) > 0L,
    first_count = cumsum(first_at),
    first_label = shown,
    is_joined = is_joined
  )
}

# The sentence a near-miss key adds to its unknown_directive row
# (ROBO-klmjfsvd): the directive the key resembles and what the line does,
# by where it sits.
# A rule near miss: no engine reads the key as Allow or Disallow. Bing's
# tester honors no field name outside Google's register (robotstxt-cpp-bing
# docs/DECISIONS.md, 2026-11-23), and Yandex's flags typos as unknown
# directives (robotstxtyandex field-name typo closure, 2026-08-05). The
# lines read here are Google's, and all three end a line at a lone CR too
# (ROBO-gwmdrbrv), so a body with CR line ends changes nothing.
# A User-agent near miss: only Google's reading is stated (where the rules
# after it go, and to which crawlers), then that Bing and Yandex may read
# the following lines differently. It names no rewrite: a typo fixed
# changes what the file decides. In a body over 512,000 bytes (`big`),
# past what Google reads, the effect on the lines after it is left out.
# `truncated` says the body was cut, past which no rule was read.
# `lead`, when given, replaces the first clause (a User-agent key hidden
# behind a space or invisible character, ROBO-jsecjjyo); the rest is the
# same Google reading.
near_miss_sentence <- function(target, i, parsed, neighbors, truncated, big,
                               cap = 5L, lead = NULL) {
  label <- c("user-agent" = "User-agent", allow = "Allow",
             disallow = "Disallow")[[target]]
  if (is.null(lead)) {
    # A backtick is written as the escape printed values use for other
    # bytes, so it cannot end the code span.
    key <- gsub("`", "\\x60", render_validation_line(charToRaw(
      parsed$action[[i]]
    )), fixed = TRUE)
    lead <- sprintf("The key `%s` resembles `%s`, but %s it as %s", key,
                    label, if (identical(target, "user-agent")) {
                      "Google does not read"
                    } else {
                      "no engine reads"
                    }, label)
  }
  if (!identical(target, "user-agent")) {
    return(paste0(lead, ", so no engine applies this rule."))
  }
  out <- paste0(lead, ", so on Google it starts no group.")
  others <- " Bing and Yandex may read the following lines differently."
  if (big) {
    return(paste0(out, " The file is over 512,000 bytes, past what Google ",
                  "reads, so what the line does to the rules after it is ",
                  "not stated.", others))
  }
  prev <- neighbors$prev_kept[[i]]
  next_agent <- neighbors$next_agent[[i]]
  # The Allow and Disallow rows after it, up to the next User-agent row.
  before <- neighbors$rule_count[[i]]
  count <- neighbors$rule_count[[next_agent - 1L]] - before
  rule_text <- if (count > cap) {
    sprintf("lines %d-%d (%d rules)",
            parsed$line[[neighbors$rule_rows[[before + 1L]]]],
            parsed$line[[neighbors$rule_rows[[before + count]]]], count)
  } else if (count > 0L) {
    joined_rule_lines(parsed$line[neighbors$rule_rows[before + seq_len(count)]])
  }
  rules_after <- paste0(" The rules after it, up to the next User-agent ",
                        "line (", rule_text, "), ")
  # The group of the User-agent or rule line before it; NA for none, or for
  # a rule before the first User-agent line.
  group <- if (prev > 0L) neighbors$group_of[[prev]] else NA_integer_
  if (is.na(group)) {
    if (count > 0L) {
      out <- paste0(out, rules_after, "are in no group on Google, so Google ",
                    "applies none of them.")
    }
  } else {
    # The distinct crawlers the group names above the line, counted from
    # the group's first User-agent line, the first `cap` of them by name.
    # An empty User-agent value names none.
    first_row <- neighbors$first_row[[group]]
    base <- if (first_row > 1L) neighbors$first_count[[first_row - 1L]] else 0L
    distinct <- neighbors$first_count[[i]] - base
    named <- if (distinct > 0L) {
      joined_and(sprintf("`%s`", neighbors$first_label[
        base + seq_len(min(distinct, cap))
      ]), max(0L, distinct - cap))
    }
    if (count > 0L) {
      out <- paste0(out, rules_after, "stay with the group above it on ",
                    "Google", if (!is.null(named)) paste0(", for ", named),
                    ".")
    } else if (identical(parsed$type[[prev]], "user-agent") &&
                 next_agent <= nrow(parsed)) {
      # Between User-agent lines: Google joins the next one to this group.
      agent_line <- parsed$line[[next_agent]]
      out <- paste0(
        out, " Google keeps the User-agent run across it, ",
        if (is.null(named)) {
          sprintf("to the next User-agent line (line %d).", agent_line)
        } else if (neighbors$has_rule[[group]]) {
          sprintf(paste0("so the rules after the next User-agent line ",
                         "(line %d) apply to the agents above it too (%s)."),
                  agent_line, named)
        } else {
          sprintf(paste0("so the agents above it (%s) share the group of ",
                         "the next User-agent line (line %d)."),
                  named, agent_line)
        },
        if (neighbors$is_joined[[agent_line]]) {
          sprintf(" See the user_agent_joined_across_directive row on line %d.",
                  agent_line)
        }
      )
    }
  }
  if (truncated) {
    out <- paste0(out, " The body was cut, and lines past the cut were not ",
                  "read.")
  }
  paste0(out, others)
}

# The directive keys a value can hide (ROBO-bkzqgvai), folded to ASCII lower
# case, and the spelling a glued key must have.
directive_in_value_keys <- c(
  "user-agent" = "User-agent", allow = "Allow", disallow = "Disallow",
  sitemap = "Sitemap", "crawl-delay" = "Crawl-delay", host = "Host"
)

# The directive keys a raw value holds (ROBO-bkzqgvai), each ending at `:`,
# with spaces or tabs allowed before the colon, so `ExampleBot/1.0` and
# `/allowance/` hold none:
# - spaced: a key after a space or tab, or at the value's start, in any
#   ASCII case;
# - glued: a key glued onto the byte before it, in its usual spelling only
#   (`ExampleBotAllow:`, not the `allow:` of `/swallow:`), and only where a
#   lost line break is the likely reading: not after `?`, `&`, `=`, `.` or
#   `:` (`/search?q=Allow:x`, `/LocalHost:8080`), and followed by what the
#   directive's value starts with: for Allow and Disallow a blank, the
#   value's end, `/` or `*`; for Crawl-delay a blank, the end or a digit;
#   for User-agent a blank or the end; for Sitemap a blank, the end or
#   `http://` or `https://` in any ASCII case
#   (`*Sitemap:https://example.com/s.xml`); for Host only a dotted host
#   name, after one blank at most, then the end, a blank, `/` or `:` and a
#   digit (`/xHost:example.com`; so `/Host:8080`, `LocalHost: x` and
#   `/Crawl-delay:/x` hold none).
# A key both forms find (`DisAllow:` holds `Allow:`) counts once: two keys
# never share a colon. The value is read as bytes: ASCII case is folded
# byte by byte, never by the locale. `values` is a list of raw values, read
# in one regex pass each way. Returns a data frame with a row per value:
# `at` (the first key's position in the value, NA for none), `length` (the
# key's length up to its colon) and `count` (the keys found).
directive_in_value_find <- function(values) {
  folded <- lapply(values, function(value) {
    upper <- value >= as.raw(0x41) & value <= as.raw(0x5a)
    value[upper] <- as.raw(as.integer(value[upper]) + 32L)
    rawToChar(value)
  })
  keys <- function(names) paste(gsub("-", "\\-", names, fixed = TRUE),
                                collapse = "|")
  spaced <- gregexpr(
    paste0("(?:^|(?<=[ \t]))(?:", keys(names(directive_in_value_keys)),
           ")[ \t]*:"),
    unlist(folded, use.names = FALSE), perl = TRUE, useBytes = TRUE
  )
  glued <- gregexpr(
    paste0("(?<=[^ \t?&=.:])(?:",
           "(?:Allow|Disallow)[ \t]*:(?=[ \t/*]|$)|",
           "Crawl\\-delay[ \t]*:(?=[ \t0-9]|$)|",
           "User\\-agent[ \t]*:(?=[ \t]|$)|",
           "Sitemap[ \t]*:(?=[ \t]|$|[Hh][Tt][Tt][Pp][Ss]?://)|",
           "Host[ \t]*:(?=[ \t]?[A-Za-z0-9-]+(?:\\.[A-Za-z0-9-]+)+",
           "(?:$|[ \t/]|:[0-9])))"),
    vapply(values, rawToChar, ""), perl = TRUE, useBytes = TRUE
  )
  # Plain vectors, filled in place: assigning into a frame's column would
  # copy it on every hit.
  first_at <- rep(NA_integer_, length(values))
  first_length <- rep(NA_integer_, length(values))
  count <- integer(length(values))
  hit <- which(vapply(spaced, `[[`, 0L, 1L) > 0L |
                 vapply(glued, `[[`, 0L, 1L) > 0L)
  for (k in hit) {
    s <- spaced[[k]]
    g <- glued[[k]]
    at <- c(s[s > 0L], g[g > 0L])
    size <- c(attr(s, "match.length")[s > 0L],
              attr(g, "match.length")[g > 0L])
    first <- which.min(at)
    first_at[[k]] <- at[[first]]
    first_length[[k]] <- size[[first]]
    count[[k]] <- length(unique(at + size))
  }
  data.frame(at = first_at, length = first_length, count = count)
}

# One row per line whose value holds a directive key (ROBO-bkzqgvai): a
# User-agent, Allow, Disallow, Sitemap, Crawl-delay or Host line, its value
# read as the parser reads it (rule_raw_value(): cut at the first NUL and
# `#` and at the line buffer, so a key Google never reads is not found). A
# key whose colon lies past byte 512,000 of the body (`bytes`) is past what
# Google reads, so it draws no row either.
# Columns: `line`, `directive`, `column` (the key's byte column in the
# line), `key` (as written, up to its colon), `label` (the key's usual
# spelling), `rest` (the value from the key on), `before` (the value before
# it), `whole` (the value), each with blanks trimmed, rendered as raw_text
# renders bytes, cut as ai_training_name() cuts and then a backtick
# escaped; `plain` (the text before the key, trimmed and rendered, uncut and
# unescaped); `word` (the text before the key when it is `*` or a run of
# letters, `_` and `-`, uncut, else ""), `misnamed` (on a User-agent line,
# TRUE when the product token Google reads runs on into the key, as in
# `ExampleBotAllow:`, so the token is not the crawler meant) and `count`
# (the keys found). One pass over the lines; only a value holding a `:` is
# read again.
directive_in_value_rows <- function(parsed, raw_lines, bytes = NULL) {
  none <- data.frame(line = integer(), directive = character(),
                     column = integer(), key = character(),
                     label = character(), rest = character(),
                     before = character(), whole = character(),
                     plain = character(), word = character(),
                     misnamed = logical(), count = integer(),
                     stringsAsFactors = FALSE)
  maybe <- which(parsed$has_directive &
                   parsed$type %in% c("user-agent", "allow", "disallow",
                                      "sitemap", "unknown") &
                   grepl(":", parsed$value, fixed = TRUE, useBytes = TRUE))
  blank <- as.raw(c(0x20, 0x09, 0x0b, 0x0c, 0x0d))
  trim <- function(bytes) {
    kept <- which(!bytes %in% blank)
    if (length(kept) == 0L) raw() else bytes[kept[[1L]]:kept[[length(kept)]]]
  }
  if (length(maybe) == 0L) {
    return(none)
  }
  token_bytes <- charToRaw(paste0(
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz", "-_"
  ))
  # Printable ASCII renders as itself, so it skips the byte-by-byte render.
  # Cut before the backtick is escaped, so a cut never splits `\x60`.
  rendered <- function(bytes) {
    bytes <- trim(bytes)
    if (all(bytes >= as.raw(0x20) & bytes <= as.raw(0x7e))) {
      rawToChar(bytes)
    } else {
      render_validation_line(bytes)
    }
  }
  shown <- function(bytes) {
    gsub("`", "\\x60", ai_training_name(rendered(bytes)), fixed = TRUE)
  }
  directive <- vapply(maybe, function(i) {
    validation_ascii_action(parsed$action[[i]], parsed$type[[i]])
  }, "")
  keep <- directive %in% names(directive_in_value_keys)
  maybe <- maybe[keep]
  directive <- directive[keep]
  if (length(maybe) == 0L) {
    return(none)
  }
  values <- lapply(maybe, function(i) {
    line <- parsed$line[[i]]
    rule_raw_value(raw_lines[[line]], line == 1L, parsed$missing_colon[[i]],
                   start = TRUE)
  })
  found <- directive_in_value_find(values)
  hit <- which(!is.na(found$at))
  if (!is.null(bytes) && length(hit) > 0L) {
    # Each line's first byte in the body: a line ends at LF, or at a CR not
    # followed by LF.
    lf <- bytes == as.raw(0x0a)
    ends <- which(lf | (bytes == as.raw(0x0d) & !c(lf[-1L], FALSE)))
    first_byte <- c(1L, ends + 1L)
    line <- parsed$line[maybe[hit]]
    colon <- first_byte[line] + vapply(values[hit], attr, 0L, "start") +
      found$at[hit] + found$length[hit] - 3L
    hit <- hit[colon <= 512000L]
  }
  if (length(hit) == 0L) {
    return(none)
  }
  rows <- lapply(hit, function(k) {
    value <- values[[k]]
    at <- found$at[[k]]
    key <- value[at + seq_len(found$length[[k]]) - 1L]
    name <- trim(key[-length(key)])
    upper <- name >= as.raw(0x41) & name <= as.raw(0x5a)
    name[upper] <- as.raw(as.integer(name[upper]) + 32L)
    before <- trim(value[seq_len(at - 1L)])
    lead <- which(!value %in% blank)[[1L]]
    list(
      line = parsed$line[[maybe[[k]]]], directive = directive[[k]],
      column = attr(value, "start") + at - 1L,
      key = shown(key),
      label = directive_in_value_keys[[rawToChar(name)]],
      rest = shown(value[at:length(value)]),
      before = shown(before), whole = shown(value),
      plain = rendered(before),
      word = if (identical(before, as.raw(0x2a)) ||
                   (length(before) > 0L && all(before %in% token_bytes))) {
        rawToChar(before)
      } else {
        ""
      },
      misnamed = directive[[k]] == "user-agent" &&
        all(value[seq_len(at - lead) + lead - 1L] %in% token_bytes),
      count = found$count[[k]]
    )
  })
  # Built once, column by column: binding a frame per row would not stay
  # linear.
  out <- lapply(names(none), function(name) {
    unlist(lapply(rows, `[[`, name), use.names = FALSE)
  })
  names(out) <- names(none)
  as.data.frame(out, stringsAsFactors = FALSE)
}

# The directive_in_value messages (ROBO-bkzqgvai), one per row of
# directive_in_value_rows(). Only Google's reading is stated: the key, and
# that Google reads the text from it on as part of the value, so the line
# it was meant to be is lost; for a User-agent line, the token Google's
# matcher reads (what a user_agent_cut row would say, with its sentence on a
# Google crawler that now follows the group), which group a
# crawler going by the text before the key gets when that text is a token
# Google does not read (this group, when another line of it names that
# token, its parent token or `*`, but through `*` not to Google's crawlers
# that ignore it, as user_agent_cut_rows() says; no rules for such a
# crawler that no group names), and, when the next User-agent line joins
# the group, what that does on Google; then that Bing and Yandex may read
# the line differently. `joined` holds the lines of
# user_agent_joined_across_directive rows. In a body over 512,000 bytes
# (`big`), past what Google reads, the effect on the lines after it is left
# out. Each group's rule lines are rendered once and every lookup is built
# once, so the cost is linear. `global_read`, as user_agent_cut_rows() takes
# it: the `*` fallback is stated only for a `*` group Google reads.
directive_in_value_messages <- function(found, groups, has_global, joined,
                                        truncated, big,
                                        global_read = has_global) {
  agents <- groups$agents
  lost <- ifelse(
    found$label %in% c("Allow", "Disallow"),
    sprintf("so Google does not apply `%s`.", found$rest),
    sprintf("so Google does not read `%s` as a line of its own.", found$rest)
  )
  out <- sprintf(
    paste0("The value holds the directive key `%s` at byte column %d. ",
           "Google reads the text from `%s` on as part of this line's ",
           "value, %s"),
    found$key, found$column, found$key, lost
  )
  more <- found$count - 1L
  out[more > 0L] <- paste0(out[more > 0L], sprintf(
    " The value holds %d more directive %s after it.", more[more > 0L],
    ifelse(more[more > 0L] == 1L, "key", "keys")
  ))
  rule <- found$directive %in% c("allow", "disallow")
  out[rule] <- paste0(out[rule], sprintf(
    " Google reads the whole value, `%s`, as the rule's path.",
    found$whole[rule]
  ))
  sitemap <- found$directive == "sitemap"
  out[sitemap] <- paste0(out[sitemap], sprintf(
    " Google reads the whole value, `%s`, as the sitemap URL.",
    found$whole[sitemap]
  ))
  a <- match(found$line, agents$line)
  is_agent <- !is.na(a)
  n_groups <- max(c(0L, agents$group))
  rule_text <- character(n_groups)
  rule_groups <- unique(agents$group[a[is_agent]])
  by_group <- split(groups$rules$line, groups$rules$group)
  for (g in rule_groups) {
    lines <- by_group[[as.character(g)]]
    rule_text[[g]] <- if (length(lines) > 0L) joined_rule_lines(lines) else ""
  }
  # A text before the key that is a token: the first line of the same group
  # whose token Google reads as it, in any ASCII case, or NA. In a body over
  # 512,000 bytes (`big`) that line may lie past what Google reads, so none
  # is counted, as user_agent_cut_rows() counts none.
  word <- found$word
  names_word <- rep(NA_integer_, nrow(found))
  if (!big) {
    names_word[is_agent] <- agents$line[match(
      paste(agents$group[a[is_agent]], ascii_lower(word[is_agent]),
            sep = "\n"),
      paste(agents$group, agents$key, sep = "\n")
    )]
  }
  lookalikes <- character(nrow(found))
  lookalikes[is_agent] <- user_agent_lookalike_notes(agents$value[a[is_agent]])
  # The user_agent_cut row's Google crawler effect, read on the text before
  # the key: the value the line was meant to have (`Googlebot Image`).
  follows <- character(nrow(found))
  effect <- user_agent_cut_effect(
    agents$token[a[is_agent]], agents$key[a[is_agent]],
    substring(found$plain[is_agent],
              nchar(agents$token[a[is_agent]], "bytes") + 1L)
  )
  follows[is_agent][effect$warn] <- paste0(" ", effect$effect[effect$warn])
  global_groups <- groups$groups$group[groups$groups$global]
  # The kept fallback's exception, as user_agent_cut_rows() words it
  # (ROBO-nevtpzhe): Google's crawlers that ignore `*` and that no line of
  # the group reads, all four in a body over 512,000 bytes. Once per group,
  # so the cost stays linear.
  kept_groups <- intersect(rule_groups, global_groups)
  ignore_star <- user_agent_cut_ignore_star(kept_groups, agents, big)
  excepted <- character(n_groups)
  excepted[kept_groups] <- ifelse(
    nzchar(ignore_star$crawlers),
    paste0(" ", ignore_star$crawlers, ifelse(ignore_star$one, " does", " do"),
           " not get it through its `User-agent: *` line."),
    ""
  )
  # The Google crawler the text before the key names (ROBO-vcyuktrf): one
  # that ignores `*` gets no rules unless a group names it, and one with a
  # parent token gets the group naming its parent before `*`, this group
  # included (the line of it naming the parent, or NA; NA for every row when
  # `big`, as for `names_word`).
  crawlers <- google_crawler_tokens_v1()
  row <- match(ascii_lower(word), ascii_lower(crawlers$crawler_token))
  exact_only <- !is.na(row) & crawlers$group_selection[row] == "exact_only"
  parent <- ascii_lower(crawlers$parent_token[row])
  names_parent <- rep(NA_integer_, nrow(found))
  if (!big) {
    names_parent[is_agent] <- agents$line[match(
      paste(agents$group[a[is_agent]], parent[is_agent], sep = "\n"),
      paste(agents$group, agents$key, sep = "\n")
    )]
  }
  stars <- tabulate(agents$group[agents$global], n_groups)
  # By line, so each lookup costs the same.
  is_joined <- logical(max(c(0L, agents$line, joined)))
  is_joined[joined] <- TRUE
  for (k in which(is_agent)) {
    j <- a[[k]]
    token <- agents$token[[j]]
    before <- found$before[[k]]
    key <- found$key[[k]]
    reading <- if (agents$global[[j]]) {
      " Google reads this line as `User-agent: *`."
    } else if (nzchar(token) && identical(token, word[[k]])) {
      sprintf(paste0(" Google's matcher reads the User-agent value as `%s`, ",
                     "the text before `%s`."), ai_training_name(token), key)
    } else if (nzchar(token)) {
      fallback <- ""
      if (nzchar(word[[k]])) {
        fallback <- if (!is.na(names_word[[k]])) {
          sprintf(paste0(" A crawler going by `%s` still gets this group ",
                         "from Google's matcher, since line %d of the group ",
                         "names it."), before, names_word[[k]])
        } else if (exact_only[[k]]) {
          # Not through a `*` line, this group's or another's.
          sprintf(paste0(" Unless another group names it, a crawler going by ",
                         "`%s` gets no rules from Google's matcher: Google's ",
                         "%s ignores `User-agent: *`."), before,
                  crawlers$crawler_token[[row[[k]]]])
        } else if (!is.na(names_parent[[k]])) {
          sprintf(paste0(" Unless another group names it, a crawler going by ",
                         "`%s` still gets this group from Google's matcher, ",
                         "since line %d of the group names its parent token ",
                         "`%s`."), before, names_parent[[k]],
                  crawlers$parent_token[[row[[k]]]])
        } else {
          sprintf(
            " Unless another group names it%s, a crawler going by `%s` %s",
            if (is.na(parent[[k]])) "" else " by its token or its parent's",
            before,
            if (agents$group[[j]] %in% global_groups) {
              paste0("still gets this group from Google's matcher, since ",
                     "the group also names `User-agent: *`.",
                     excepted[[agents$group[[j]]]])
            } else if (global_read) {
              "gets the `User-agent: *` group from Google's matcher."
            } else if (has_global) {
              paste0("gets no rules from Google's matcher: no ",
                     "`User-agent: *` line ends inside the first 512,000 ",
                     "bytes, all Google reads.")
            } else {
              paste0("gets no rules from Google's matcher: the file has no ",
                     "`User-agent: *` group.")
            }
          )
        }
      }
      paste0(sprintf(
        paste0(" Google's matcher reads the User-agent value only up to ",
               "its first character outside letters, '_' and '-', as `%s`%s."),
        ai_training_name(token),
        if (nzchar(before)) {
          sprintf(", not as `%s`, the text before `%s`", before, key)
        } else {
          ""
        }
      ), fallback, follows[[k]])
    } else {
      paste0(" Google's matcher reads no product token from the User-agent ",
             "value, as it reads one only from a leading run of letters, ",
             "'_' and '-', so on Google this line names no crawler",
             if (identical(word[[k]], "*")) {
               sprintf(paste0(" and `*`, the text before `%s`, is not read ",
                              "as `User-agent: *`"), key)
             },
             ".")
    }
    if (nzchar(lookalikes[[k]])) {
      reading <- paste(reading, lookalikes[[k]])
    }
    stack <- ""
    joins <- j < nrow(agents) && agents$group[[j + 1L]] == agents$group[[j]]
    if (big) {
      stack <- paste0(" The file is over 512,000 bytes, past what Google ",
                      "reads, so what the line does to the lines after it is ",
                      "not stated.")
    } else if (joins) {
      next_line <- agents$line[[j + 1L]]
      # A `*` line in a group another `*` line names adds no crawler.
      who <- if (agents$global[[j]] && stars[[agents$group[[j]]]] == 1L) {
        "`*` too, so to every crawler without a group of its own"
      } else if (nzchar(token)) {
        sprintf("the token `%s` Google reads from this line too",
                ai_training_name(token))
      }
      rules <- rule_text[[agents$group[[j]]]]
      stack <- sprintf(
        " Google joins the User-agent line after it (line %d) to this group%s",
        next_line,
        if (is.null(who)) {
          ", to which this line adds no crawler."
        } else if (nzchar(rules)) {
          sprintf(", so the group's rules (%s) apply to %s.", rules, who)
        } else {
          "."
        }
      )
      if (is_joined[[next_line]]) {
        stack <- paste0(stack, sprintf(
          " See the user_agent_joined_across_directive row on line %d.",
          next_line
        ))
      }
    }
    if (truncated) {
      stack <- paste0(stack, " The body was cut, and lines past the cut ",
                      "were not read.")
    }
    out[[k]] <- paste0(out[[k]], reading, stack)
  }
  paste0(out, " Bing and Yandex may read the line differently.")
}

split_validation_lines <- function(bytes) {
  n <- length(bytes)
  if (n == 0L) {
    return(list())
  }
  lines <- list()
  start <- 1L
  i <- 1L
  while (i <= n) {
    byte <- as.integer(bytes[[i]])
    if (byte %in% c(0x0a, 0x0d)) {
      lines[[length(lines) + 1L]] <- validation_raw_slice(bytes, start, i - 1L)
      if (byte == 0x0d && i < n && as.integer(bytes[[i + 1L]]) == 0x0a) {
        i <- i + 1L
      }
      start <- i + 1L
    }
    i <- i + 1L
  }
  if (start <= n) {
    lines[[length(lines) + 1L]] <- bytes[start:n]
  }
  lines
}

# The body byte (counted from 1) at which each of `lines` ends, its line
# ending left out, with lines split as split_validation_lines() splits them:
# at LF, CR LF or a lone CR. A line with no ending ends at the last byte.
validation_line_last_byte <- function(bytes, lines) {
  n <- length(bytes)
  lf <- bytes == as.raw(0x0a)
  cr <- bytes == as.raw(0x0d)
  ending <- which(cr | (lf & !c(FALSE, cr[-n])))
  ifelse(lines <= length(ending), ending[lines] - 1L, n)
}

validation_raw_slice <- function(bytes, first, last) {
  if (first > last) raw() else bytes[first:last]
}

# TRUE when a line's bytes are well-formed UTF-8, NUL bytes included: each
# run of bytes between NULs must be well-formed on its own, since a NUL is a
# character of its own and cannot sit inside a multi-byte sequence
# (ROBO-xuusttbp). `rawToChar()` refuses an embedded NUL, so the runs are
# checked one by one.
validation_utf8_line <- function(line_bytes) {
  nul <- which(line_bytes == as.raw(0x00))
  if (length(nul) == 0L) {
    return(validUTF8(rawToChar(line_bytes)))
  }
  starts <- c(1L, nul + 1L)
  ends <- c(nul - 1L, length(line_bytes))
  all(vapply(seq_along(starts), function(k) {
    validUTF8(rawToChar(validation_raw_slice(line_bytes, starts[[k]],
                                             ends[[k]])))
  }, logical(1L)))
}

# TRUE when the first NUL of a line the parser reads as a non-empty rule
# lies before the line's first `#` and inside the parser's line buffer. The
# parser and Google's matcher end the line there (ROBO-pvqrfvol), so
# `Disallow: /private\0-drafts/` is the rule `/private`, as `#` cuts
# `Disallow: /a#b`; the package's Bing and Yandex matchers read the NUL as
# a byte of the rule, even a trailing one (`/a\0`), so they read another rule
# (ROBO-xuusttbp). A NUL in a comment, which every engine cuts away, or past
# the buffer, which the parser never read, is not counted. The caller checks
# that the value is non-empty, so the NUL lies after the value's start.
rule_cut_by_nul <- function(raw_line) {
  nul <- match(as.raw(0x00), raw_line)
  hash <- match(as.raw(0x23), raw_line)
  !is.na(nul) && nul <= validation_line_bytes && (is.na(hash) || nul < hash)
}

# TRUE when the first `#` of a raw line follows a byte other than a space or
# tab: a comment glued to the rule value, not one set apart from it.
# Works on bytes, so invalid UTF-8 or Latin-1 in the value is no error.
rule_cut_by_comment <- function(raw_line) {
  hash <- match(as.raw(0x23), raw_line)
  !is.na(hash) && hash > 1L &&
    !(raw_line[[hash - 1L]] %in% as.raw(c(0x20, 0x09)))
}

render_validation_line <- function(bytes) {
  if (length(bytes) == 0L) {
    return("")
  }
  paste(vapply(as.integer(bytes), function(byte) {
    if (byte >= 0x20 && byte <= 0x7e) {
      rawToChar(as.raw(byte))
    } else if (byte == 0x09) {
      "\\t"
    } else {
      sprintf("\\x%02X", byte)
    }
  }, character(1L)), collapse = "")
}

validate_fetched_documents <- function(fetched, safety_level = "strict",
                                       per_line = FALSE,
                                       extra_crawlers = NULL) {
  documents <- list()
  diagnostics <- list()
  robots <- fetched$robots
  for (i in seq_len(nrow(robots))) {
    validated <- validate_fetched_source(robots, i, safety_level, per_line,
                                         extra_crawlers)
    documents[[i]] <- validated$document
    if (nrow(validated$diagnostics) > 0L) {
      diagnostics[[length(diagnostics) + 1L]] <- validated$diagnostics
    }
  }

  map <- fetched$map
  map$validation_status <- rep("not_validated", nrow(map))
  if (length(documents) > 0L) {
    document_frame <- do.call(rbind, documents)
    status <- document_frame$validation_status[match(
      map$source_id, document_frame$source_id
    )]
    map$validation_status[!is.na(status)] <- status[!is.na(status)]
  } else {
    document_frame <- empty_validation_documents()
  }

  invalid <- which(is.na(map$source_id))
  for (i in invalid) {
    diagnostics[[length(diagnostics) + 1L]] <- validation_diagnostic(
      source_id = NA_character_,
      input_id = map$input_id[[i]],
      line = NA_integer_,
      severity = "error",
      code = "acquisition_input_invalid",
      directive = NA_character_,
      raw_text = map$url[[i]],
      message = map$error_message[[i]]
    )
  }
  diagnostic_frame <- if (length(diagnostics) == 0L) {
    empty_validation_diagnostics()
  } else {
    do.call(rbind, diagnostics)
  }
  destinations <- NULL
  if (!is.null(fetched$destinations)) {
    destinations <- validate_destination_documents(fetched, safety_level,
                                                   per_line, extra_crawlers)
  }
  new_robots_validations(
    map, document_frame, diagnostic_frame, destinations
  )
}

# The opt-in destination components (ROBO-ybhwztid): each destination row
# validated by the per-source path origin rows take, kept apart from the
# origin's documents and diagnostics.
validate_destination_documents <- function(fetched, safety_level,
                                           per_line = FALSE,
                                           extra_crawlers = NULL) {
  rows <- fetched$destinations
  validated <- lapply(seq_len(nrow(rows)), function(i) {
    validate_fetched_source(rows, i, safety_level, per_line, extra_crawlers)
  })
  documents <- lapply(validated, function(v) v$document)
  diagnostics <- Filter(
    function(d) nrow(d) > 0L, lapply(validated, function(v) v$diagnostics)
  )
  list(
    destination_documents = if (length(documents) == 0L) {
      empty_validation_documents()
    } else {
      do.call(rbind, documents)
    },
    destination_diagnostics = if (length(diagnostics) == 0L) {
      empty_validation_diagnostics()
    } else {
      do.call(rbind, diagnostics)
    },
    destination_map = fetched$destination_map
  )
}

# The validated document and its diagnostics for row `i` of a source frame
# (`robots` or `destinations`): a stored body is validated, then given its
# redirect and Content-Type rows; a source with no body gets its acquisition
# row.
validate_fetched_source <- function(robots, i, safety_level = "strict",
                                    per_line = FALSE,
                                    extra_crawlers = NULL) {
  source <- robots[i, , drop = FALSE]
  body <- robots$body[[i]]
  if (is.null(body)) {
    return(unavailable_validation(source, safety_level = safety_level))
  }
  validated <- validate_document_bytes(
    bytes = body,
    source_id = source$source_id,
    source_type = source$source_type,
    robots_url = source$robots_url,
    effective_url = source$effective_url,
    http_status = source$http_status,
    fetch_outcome = source$fetch_outcome,
    max_bytes = source$max_bytes,
    body_truncated = isTRUE(robots$body_truncated[[i]]),
    per_line = per_line,
    extra_crawlers = extra_crawlers,
    redirects = source_redirects_met(source)
  )
  past_limit <- redirect_past_limit_diagnostic(source)
  if (!is.null(past_limit)) {
    validated <- add_document_diagnostic(validated, past_limit)
  }
  redirect <- redirect_host_diagnostic(source)
  if (!is.null(redirect)) {
    validated <- add_document_diagnostic(validated, redirect)
  }
  downgrade <- redirect_downgrade_diagnostic(source)
  if (!is.null(downgrade)) {
    validated <- add_document_diagnostic(validated, downgrade)
  }
  # A compressed body (ROBO-rozvglkd) keeps the rows about the header itself,
  # worded so they claim no read of its bytes, and draws no charset conflict,
  # which reads the bytes as text.
  header_rows <- content_type_diagnostics(
    source$source_id, source$content_type, body,
    validated$document$encoding_signature,
    compressed = "compressed_body" %in% validated$diagnostics$code
  )
  for (header_row in header_rows) {
    validated <- add_document_diagnostic(validated, header_row)
  }
  validated
}

unavailable_validation <- function(source, safety_level = "strict") {
  outcome <- source$fetch_outcome
  status <- source$http_status
  if (outcome %in% c("missing", "http_error") && !is.na(status)) {
    diagnosis <- status_diagnosis(status, source$retry_after_seconds,
                                  source_redirects_met(source))
    severity <- diagnosis$severity
    code <- diagnosis$code
    message <- diagnosis$message
  } else if (identical(outcome, "missing")) {
    severity <- "info"
    code <- "acquisition_missing"
    message <- "No robots.txt body was acquired because the resource is absent."
  } else if (identical(outcome, "body_too_large")) {
    severity <- "error"
    code <- "acquisition_limit_exceeded"
    message <- paste0(
      sprintf(
        paste(
          "Decoded body exceeded max_bytes (%d); no truncated body was",
          "validated."
        ),
        source$max_bytes
      ),
      redirect_past_limit_readings(source)
    )
  } else if (identical(outcome, "partial_response")) {
    severity <- "error"
    code <- "acquisition_partial_response"
    message <- paste0(
      "Partial HTTP response was rejected; no body was validated.",
      redirect_past_limit_readings(source)
    )
  } else {
    severity <- "error"
    diagnosis <- acquisition_diagnosis(source, safety_level = safety_level)
    if (!is.null(diagnosis)) {
      code <- diagnosis$code
      message <- diagnosis$message
    } else {
      code <- "acquisition_failed"
      message <- if (is.na(source$error_message)) {
        sprintf("Acquisition outcome '%s' supplied no document body.", outcome)
      } else {
        source$error_message
      }
    }
  }
  diagnostic <- validation_diagnostic(
    source$source_id, NA_integer_, severity, code, NA_character_,
    NA_character_, message
  )
  document <- empty_validation_documents()[NA_integer_, , drop = FALSE]
  document <- document[1L, , drop = FALSE]
  document$source_id <- source$source_id
  document$source_type <- source$source_type
  document$robots_url <- source$robots_url
  document$effective_url <- source$effective_url
  document$http_status <- source$http_status
  document$fetch_outcome <- outcome
  document$validation_status <- "not_validated"
  document$profile <- robots_validation_profile
  document$byte_size <- source$body_size
  document$max_bytes <- source$max_bytes
  document$body_truncated <- FALSE
  document$limit_exceeded <- identical(outcome, "body_too_large")
  document$diagnostic_count <- 1L
  document$warning_count <- as.integer(severity == "warning")
  document$error_count <- as.integer(severity == "error")
  list(document = document, diagnostics = diagnostic)
}

# The code, severity and message for a robots.txt answered by an HTTP status
# with no body (ROBO-ybzbxfml). The status is mapped to its policy-table
# category, and each engine's reading comes from engine_policy_table_v1().
# `redirects` is how many the fetch met on the way there.
status_diagnosis <- function(status, retry_after_seconds, redirects = 0L) {
  category <- http_status_category_v1(status)
  if (status %in% c(404L, 410L)) {
    severity <- "info"
    code <- "acquisition_missing"
  } else if (identical(category, "status_4xx")) {
    severity <- "warning"
    code <- "acquisition_http_4xx"
  } else if (identical(category, "status_429")) {
    severity <- "error"
    code <- "acquisition_http_429"
  } else if (identical(category, "status_5xx")) {
    severity <- "error"
    code <- "acquisition_http_5xx"
  } else {
    severity <- "error"
    code <- "acquisition_http_protocol"
  }
  message <- paste0(
    "HTTP ", status, ": ", status_engine_readings(category, redirects), "."
  )
  if (status %in% c(401L, 403L)) {
    message <- paste(
      message,
      "A 401 or 403 is often a firewall or bot filter answering this client,",
      "not the site's own robots.txt."
    )
  }
  if (length(retry_after_seconds) == 1L && is.finite(retry_after_seconds)) {
    seconds <- sprintf("%.0f", round(retry_after_seconds))
    unit <- if (identical(seconds, "1")) "second" else "seconds"
    message <- paste0(message, " Retry-After: ", seconds, " ", unit, ".")
  }
  message <- paste(message, "See robots_engine_contract_v1().")
  list(severity = severity, code = code, message = message)
}

# The code and message for a redirect, transport or safety outcome that left
# no body (ROBO-bsloeclp), or NULL for any other outcome. It reads the robots
# frame's `terminal_redirect_reason` and `safety_block_reason`, never the
# wording of `error_message`, which only opens the message.
#
# - over_budget, no_location, loop and a transport failure have a policy-table
#   category (the one resolve_policy_v1() reads for their evidence status), so
#   each engine's reading comes from engine_policy_table_v1(), as for a status
#   class: `redirect_over_budget`, `protocol_error` (no engine documents a
#   malformed redirect; design/engine-profiles.md#redirect-handling) and
#   `transport` (design/engine-profiles.md#status-policy, network row).
# - An empty authority has the `redirect_empty_authority` category, whose
#   google cell is an observation rather than documentation, so its message
#   is written out here to say so.
# - A downgrade, a non-HTTP(S) target and any other guard refusal are
#   decided by the safety level, never by a ruleset
#   (design/engine-profiles.md#redirect-handling and section 3a), so their
#   message says so instead of giving an engine verdict. The exception is an
#   address-class refusal under `safety_level = "crawler"` (ROBO-akfbbake):
#   no public crawler could reach that address either, so its message reads
#   it as an unreachable file, with each engine's unreachable_local reading.
# - Past an engine's own redirect limit, which only a `redirect_limit` above
#   five gets to, that engine never saw the outcome, so its reading is that
#   it stopped (engine_readings_text()). A chain cut short by a limit under
#   five says nothing of an engine that follows five.
acquisition_diagnosis <- function(source, safety_level = "strict") {
  terminal <- source$terminal_redirect_reason
  safety <- source$safety_block_reason
  outcome <- source$fetch_outcome
  opening <- sub("\\.$", "", source$error_message)
  redirects <- source_redirects_met(source)
  readings <- function(category) {
    paste0(status_engine_readings(category, redirects), ".")
  }
  if (identical(terminal, "over_budget")) {
    code <- "acquisition_redirect_over_budget"
    detail <- if (redirects <= acquire_redirect_limit) {
      paste(
        "the fetch's own limit, under the five redirects RFC 9309 asks",
        "crawlers to follow at least, so no engine reading applies."
      )
    } else {
      readings("redirect_over_budget")
    }
  } else if (identical(terminal, "no_location")) {
    code <- "acquisition_redirect_no_location"
    detail <- readings("protocol_error")
  } else if (identical(terminal, "loop")) {
    code <- "acquisition_redirect_loop"
    detail <- readings("protocol_error")
  } else if (identical(terminal, "empty_authority")) {
    # Googlebot did not follow `https:///host/robots.txt` and crawled the
    # host (design/sitemap-url-crawler-readings.md, 2026-12-11); the google
    # cell of `redirect_empty_authority` is observed, the others are gaps.
    code <- "acquisition_redirect_empty_authority"
    detail <- paste0("robotstxtr does not follow it; ", engine_readings_text(c(
      google = paste(
        "observed not to follow it and to crawl as if there were no",
        "robots.txt, which places no restrictions on crawling"
      ),
      yandex = "not documented", bing = "not documented"
    ), redirects), ".")
  } else if (identical(terminal, "downgrade")) {
    # No engine documents refusing an https-to-http robots.txt redirect;
    # Google, Yandex and RFC 9309 place no scheme condition on one
    # [inferred], Bing states nothing [documentation_gap]
    # (design/engine-fetch-rules-sources.md, Summary, `https` -> `http`).
    code <- "acquisition_redirect_downgrade"
    detail <- paste0(
      "robotstxtr's safety refusal under safety_level \"strict\", ",
      "not an engine reading; ", engine_readings_text(c(
        google = "no source says it refuses one (inferred to follow it)",
        yandex = "no source says it refuses one (inferred to follow it)",
        bing = "not documented"
      ), redirects), "."
    )
  } else if (identical(terminal, "non_http_target")) {
    code <- "acquisition_redirect_non_http"
    detail <- paste0(
      "robotstxtr's safety refusal (safety_block_reason \"scheme\"), ",
      "not an engine reading; ", engine_readings_text(c(
        google = "not documented", yandex = "not documented",
        bing = "not documented"
      ), redirects), "."
    )
  } else if (identical(outcome, "ssrf_blocked") && !is.na(safety)) {
    code <- "acquisition_safety_refused"
    if (identical(safety_level, "crawler") &&
          safety %in% acquire_address_class_reasons()) {
      detail <- sprintf(paste(
        "robotstxtr's safety refusal (safety_block_reason \"%s\") of an",
        "internal address, which a public crawler could not reach either;",
        "read as an unreachable file: %s."
      ), safety, status_engine_readings("unreachable_local", redirects))
    } else {
      past_limit <- redirect_past_limit_readings(source)
      detail <- paste0(
        sprintf(paste(
          "robotstxtr's safety refusal (safety_block_reason \"%s\"); nothing",
          "was requested there"
        ), safety),
        if (nzchar(past_limit)) "." else ", so no engine reading applies.",
        past_limit
      )
    }
  } else if (outcome %in% c("timeout", "tls_error", "network_error")) {
    code <- "acquisition_transport_failed"
    detail <- readings("transport")
  } else {
    return(NULL)
  }
  if (is.na(opening) || !nzchar(opening)) {
    opening <- sprintf("Acquisition outcome '%s'", outcome)
  }
  list(
    code = code,
    message = paste0(
      opening, ": ", detail, " See robots_engine_contract_v1()."
    )
  )
}

# The redirects a robots frame's row met (redirects_met_v1()).
source_redirects_met <- function(source) {
  redirects_met_v1(source$redirect_count, source$terminal_redirect_reason)
}

# The diagnostic row for a file reached past five redirects, which only a
# `redirect_limit` above five gets to, or NULL: Google stops after five, so
# every other row of the document describes a file it would not have read.
redirect_past_limit_diagnostic <- function(source) {
  redirects <- source_redirects_met(source)
  if (!isTRUE(redirects > acquire_redirect_limit)) {
    return(NULL)
  }
  bing <- if (redirects > engine_redirect_limit_v1("bing")) {
    engine_past_limit_phrases[["bing"]]
  } else {
    "observed following ten, so it may read this file"
  }
  validation_diagnostic(
    source$source_id, NA_integer_, "warning", "redirect_past_engine_limit",
    NA_character_, NA_character_, sprintf(
      paste(
        "The fetch followed %d redirects to reach this file, past the five",
        "that crawlers are asked to follow at least. Google: %s; Yandex: %s;",
        "Bing: %s. RFC 9309 (section 2.3.1.2) lets a crawler treat it as",
        "unavailable. The other findings describe the file reached."
      ),
      redirects, engine_past_limit_phrases[["google"]],
      engine_past_limit_phrases[["yandex"]], bing
    )
  )
}

# The sentence for an outcome with no engine reading of its own that lies past
# five redirects: what each engine does with a chain that long. Empty within
# five.
redirect_past_limit_readings <- function(source) {
  redirects <- source_redirects_met(source)
  if (!isTRUE(redirects > acquire_redirect_limit)) {
    return("")
  }
  readings <- engine_readings_text(
    c(google = "", yandex = "", bing = "observed following ten"), redirects
  )
  sprintf(" The chain met %d redirects. %s.", redirects, readings)
}

# The sentence that keeps a redirect row's engine readings true past five
# redirects; empty within them.
redirect_past_limit_suffix <- function(source) {
  if (!isTRUE(source_redirects_met(source) > acquire_redirect_limit)) {
    return("")
  }
  paste(
    " That holds only for a crawler that follows the whole chain; see",
    "redirect_past_engine_limit."
  )
}

# The diagnostic row for a robots.txt fetch that succeeded after redirecting
# away from the robots.txt URL (ROBO-gokbvzcb), or NULL. It reads only the
# source row's `robots_url`, `effective_url` and `content_flag`; the fetch
# itself is unchanged. Hosts are compared idna-encoded and ASCII-lowercased.
#
# - Same host, the path still /robots.txt (a scheme or port change, such as
#   http to https): silent, the usual case.
# - Same host, another path: `redirect_other_path`, info, or a warning when
#   the landing page is HTML (a catch-all to a page).
# - Another host, same registrable domain (www and apex, or another
#   subdomain): `redirect_same_site`, info, or a warning when the landing
#   page is HTML.
# - Another registrable domain: `redirect_cross_site`, warning: the rules
#   applied are another site's.
#
# The registrable domain comes from the Public Suffix List through
# rurl::get_domain() (so a.example.co.uk and b.example.co.uk are one site); an
# IP literal, or a host with no registrable domain, is compared whole. The
# engine readings are design/engine-profiles.md, section 3, "Within budget".
redirect_host_diagnostic <- function(source) {
  if (identical(source$robots_url, source$effective_url)) {
    return(NULL)
  }
  from <- redirect_url_parts(source$robots_url)
  to <- redirect_url_parts(source$effective_url)
  if (is.null(from) || is.null(to)) {
    return(NULL)
  }
  same_host <- identical(from$host, to$host)
  if (same_host && identical(to$path, from$path)) {
    return(NULL)
  }
  html <- identical(source$content_flag, "html")
  if (same_host) {
    code <- "redirect_other_path"
    severity <- if (html) "warning" else "info"
    where <- "another path on the same host"
  } else if (identical(redirect_site_key(from$host),
                       redirect_site_key(to$host))) {
    code <- "redirect_same_site"
    severity <- if (html) "warning" else "info"
    where <- "another host of the same site"
  } else {
    code <- "redirect_cross_site"
    severity <- "warning"
    where <- "another site"
  }
  message <- sprintf(
    paste0(
      "The robots.txt at %s redirected to %s, %s. RFC 9309 (documented) and ",
      "Yandex (documented, if the target answers 200) apply the file reached ",
      "to the requested host, Google is inferred to do the same, and Bing is ",
      "not documented."
    ),
    source$robots_url, source$effective_url, where
  )
  if (html) {
    message <- paste(
      message,
      "The page reached is HTML, so the site's robots.txt is effectively",
      "missing; any lines on it were read as directives anyway."
    )
  }
  message <- paste0(message, redirect_past_limit_suffix(source))
  validation_diagnostic(
    source$source_id, NA_integer_, severity, code, NA_character_,
    NA_character_, message
  )
}

# The diagnostic row for a fetch that followed at least one https to http
# redirect (ROBO-cscdbael), or NULL. Only `safety_level = "crawler"` follows
# one; `strict` refuses it as `acquisition_redirect_downgrade`, with no body.
# It reads the source row's hop log, `redirect_hops`, so a downgrade in the
# middle of the chain counts too. The log also holds a hop that was not
# followed (a refused, over-budget or looping one), so only the first
# `redirect_count` hops are read. One row names every followed downgrade as
# "from -> to"; the URLs are printed as stored. Severity info: no engine
# conditions a redirect on its scheme (design/engine-profiles.md, section 3,
# "Within budget").
redirect_downgrade_diagnostic <- function(source) {
  hops <- source$redirect_hops[[1L]]
  count <- source$redirect_count
  if (length(hops) == 0L || length(count) != 1L || is.na(count)) {
    return(NULL)
  }
  followed <- hops[seq_len(min(count, length(hops)))]
  downgrades <- Filter(function(hop) {
    identical(redirect_url_scheme(hop$from_url), "https") &&
      identical(redirect_url_scheme(hop$location_target), "http")
  }, followed)
  if (length(downgrades) == 0L) {
    return(NULL)
  }
  pairs <- vapply(downgrades, function(hop) {
    paste(hop$from_url, "->", hop$location_target)
  }, character(1L))
  message <- sprintf(
    paste0(
      "The fetch followed an https to http redirect (%s), so part of the ",
      "redirect chain went over plain http. RFC 9309, Google and Yandex ",
      "place no scheme ",
      "condition on a redirect and are inferred to follow it; Bing is not ",
      "documented."
    ),
    toString(pairs)
  )
  message <- paste0(message, redirect_past_limit_suffix(source))
  validation_diagnostic(
    source$source_id, NA_integer_, "info", "redirect_downgrade_followed",
    NA_character_, NA_character_, message
  )
}

# The ASCII-lowercased scheme of a URL, or NA when it has none.
redirect_url_scheme <- function(url) {
  if (!is.character(url) || length(url) != 1L || is.na(url)) {
    return(NA_character_)
  }
  # Bytes, not characters: a raw Location may not be valid UTF-8.
  # Leading C0 controls and spaces are stripped, as WHATWG URL parsing does.
  url <- sub("^[\001-\040]+", "", url, useBytes = TRUE)
  match <- regmatches(
    url, regexec("^([A-Za-z][A-Za-z0-9+.-]*):", url, useBytes = TRUE)
  )[[1L]]
  if (length(match) != 2L) {
    return(NA_character_)
  }
  ascii_lower(match[[2L]])
}

# The case-folded idna host (robots_host_fold()) and the path of a URL, or
# NULL when it does not parse to a host. An empty authority
# (`https:///example.com/`) is no host, though the WHATWG parse reads one
# from the path (empty_authority(), ROBO-ujuviczh).
redirect_url_parts <- function(url) {
  if (length(url) != 1L || is.na(url) || empty_authority(url)) {
    return(NULL)
  }
  parsed <- tryCatch(
    rurl::safe_parse_url(url, host_encoding = "idna",
                         url_standard = "whatwg"),
    error = function(e) NULL
  )
  host <- parsed$host
  if (!is.character(host) || length(host) != 1L || is.na(host) ||
        !nzchar(host)) {
    return(NULL)
  }
  path <- parsed$path
  if (!is.character(path) || length(path) != 1L || is.na(path) ||
        !nzchar(path)) {
    path <- "/"
  }
  # The host is case-folded as robots_origin() folds it (ROBO-lpsmbnmp). A
  # fully qualified name's root dot is the same host (as ssrfr's
  # normalize_host_name reads it), and get_domain() finds no domain with it.
  host <- robots_host_fold(url, host)
  if (is.na(host)) {
    return(NULL)
  }
  host <- sub("\\.$", "", host)
  if (!nzchar(host)) {
    return(NULL)
  }
  list(host = host, path = path)
}

# get_domain() parses URLs. Give each folded host an explicit scheme so
# site comparisons do not depend on rurl inferring one.
redirect_site_domains <- function(hosts) {
  urls <- paste0("https://", hosts, recycle0 = TRUE)
  urls[is.na(hosts)] <- NA_character_
  rurl::get_domain(urls, host_encoding = "idna", url_standard = "whatwg")
}

# The registrable domain of a host, or the whole host when it has none (an IP
# literal, a public suffix, or a name under no listed suffix).
redirect_site_key <- function(host) {
  domain <- tryCatch(redirect_site_domains(host),
                     error = function(e) NA_character_)
  if (length(domain) != 1L || is.na(domain) || !nzchar(domain)) {
    return(host)
  }
  ascii_lower(domain)
}

# redirect_site_key() of each host, from one rurl::get_domain() call over the
# distinct hosts, not one per host (ROBO-xhoqzawz). When that call throws,
# each distinct host is read on its own, so one bad host keys only itself.
redirect_site_keys <- function(hosts) {
  uniq <- unique(hosts)
  domains <- tryCatch(redirect_site_domains(uniq), error = function(e) NULL)
  if (is.null(domains)) {
    keys <- vapply(uniq, redirect_site_key, character(1L), USE.NAMES = FALSE)
  } else {
    whole <- is.na(domains) | !nzchar(domains)
    keys <- ascii_lower(domains)
    keys[whole] <- uniq[whole]
  }
  keys[match(hosts, uniq)]
}

# Appends one diagnostic row to a validated document and recounts its row.
add_document_diagnostic <- function(validated, diagnostic) {
  diagnostics <- rbind(validated$diagnostics, diagnostic)
  document <- validated$document
  document$validation_status <- validation_status(diagnostics)
  document$diagnostic_count <- as.integer(nrow(diagnostics))
  document$warning_count <- as.integer(sum(diagnostics$severity == "warning"))
  document$error_count <- as.integer(sum(diagnostics$severity == "error"))
  list(document = document, diagnostics = diagnostics)
}

# "Google: ...; Yandex: ...; Bing: ..." for one policy-table category, met
# after `redirects` redirects.
status_engine_readings <- function(category, redirects = 0L) {
  table <- engine_policy_table_v1()
  rulesets <- c(google = "google", yandex = "yandex", bing = "bing")
  phrases <- vapply(rulesets, function(ruleset) {
    row <- table[table$category == category & table$ruleset == ruleset, ,
                 drop = FALSE]
    status_policy_phrase(
      ruleset, category, row$policy_status[[1L]], row$policy_action[[1L]]
    )
  }, character(1L))
  if (identical(category, "redirect_over_budget")) {
    redirects <- 0L
  }
  engine_readings_text(phrases, redirects)
}

# What each engine does past its own redirect limit
# (engine_redirect_limits_v1()), for an outcome it never got to.
engine_past_limit_phrases <- c(
  google = paste(
    "stops after five redirects and treats it as a 404, which places no",
    "restrictions on crawling"
  ),
  yandex = "not documented past five redirects",
  bing = "not observed past ten redirects"
)

# "Google: ...; Yandex: ...; Bing: ..." from one phrase per engine. An engine
# whose limit `redirects` passes never saw the outcome the phrases are about,
# so it gets its past-limit phrase instead.
engine_readings_text <- function(phrases, redirects = 0L) {
  engines <- c(google = "Google", yandex = "Yandex", bing = "Bing")
  for (ruleset in names(engines)) {
    if (isTRUE(redirects > engine_redirect_limit_v1(ruleset))) {
      phrases[[ruleset]] <- engine_past_limit_phrases[[ruleset]]
    }
  }
  paste0(engines, ": ", phrases[names(engines)], collapse = "; ")
}

status_policy_phrase <- function(ruleset, category, status, action) {
  if (identical(status, "evaluated") && identical(action, "allow_all")) {
    if (identical(ruleset, "google") &&
          identical(category, "redirect_over_budget")) {
      # Google's robots.txt spec, 3xx: it "stops and treats it as a 404"
      # (design/engine-fetch-rules-sources.md, Google, "After the last hop").
      "may stop and treat it as a 404, which places no restrictions on crawling"
    } else if (identical(ruleset, "yandex")) {
      "places no restrictions on crawling"
    } else {
      "may treat it as no robots.txt, which places no restrictions on crawling"
    }
  } else if (identical(status, "evaluated") &&
               identical(action, "use_rules") &&
               identical(category, "status_other_2xx")) {
    # A 2xx other than 200 whose body a ruleset reads (ROBO-yvhqvthd). Google
    # documents it (design/engine-profiles.md section 4, other 2xx row); the
    # wording follows the cell's action, so a table edit that gives another
    # engine `use_rules` here still gets a phrase.
    "reads the body's rules as for a 200"
  } else if (identical(status, "context_required")) {
    "context-dependent (may pause crawling or use its last cached copy)"
  } else if (identical(status, "documentation_gap")) {
    if (identical(ruleset, "google") && identical(category, "status_429")) {
      "not documented for robots.txt (Google excludes 429 from its 4xx rule)"
    } else {
      "not documented"
    }
  } else {
    stop(sprintf(
      "No status phrase for policy (%s, %s).", status, action
    ), call. = FALSE)
  }
}

empty_validation_documents <- function() {
  data.frame(
    source_id = character(),
    source_type = character(),
    robots_url = character(),
    effective_url = character(),
    http_status = integer(),
    fetch_outcome = character(),
    validation_status = character(),
    profile = character(),
    byte_size = integer(),
    line_count = integer(),
    active_line_count = integer(),
    recognized_directives = integer(),
    unknown_directives = integer(),
    malformed_lines = integer(),
    user_agent_directives = integer(),
    allow_directives = integer(),
    disallow_directives = integer(),
    sitemap_directives = integer(),
    unsupported_directives = integer(),
    encoding = character(),
    encoding_signature = character(),
    encoding_signature_basis = character(),
    has_bom = logical(),
    nul_byte_count = integer(),
    final_newline = logical(),
    max_bytes = integer(),
    body_truncated = logical(),
    limit_exceeded = logical(),
    diagnostic_count = integer(),
    warning_count = integer(),
    error_count = integer(),
    stringsAsFactors = FALSE
  )
}
