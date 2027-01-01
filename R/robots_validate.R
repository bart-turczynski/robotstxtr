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
#' diagnostics. This reports faults in the document, and rules that a crawler
#' reads in another way than they seem to say; it does not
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
#' counted separately for each. Summarizing these rows preserves
#' `validation_status`, except on an HTML body (see "HTML bodies" below). A row
#' with no `line` is never summarized.
#'
#' `per_line = TRUE` gives every row. Use it to count the rows of a code or
#' to read each finding's own message. `diagnostic_count`, `warning_count` and
#' `error_count` in `documents` count the rows returned, so they are smaller
#' where a summary row is given; the other columns do not change, but for
#' `validation_status` on an HTML body and on a file with Cloudflare's text
#' (`cloudflare_managed_text` in [robots_validation_codes]). The limit of
#' 100 rows on the Unicode advisories (see [robots_validation_codes]) holds with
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
#' [robots_validation_codes] lists every `code`, with its severity, its
#' meaning and how the check decides. Where a message says "every crawler that
#' follows `User-agent: *`", it means each one that takes the rules of that
#' group because no group names it. Some crawlers never do: Bing's `AdIdxBot`,
#' Yandex's `YandexAdditionalBot`, Google's `AdsBot-Google`,
#' `AdsBot-Google-Mobile` and `Mediapartners-Google`, and `ChatGPT-User`.
#'
#' @name robots_validate_text
NULL

#' The codes of the robots.txt validator
#'
#' What each `code` in the `diagnostics` of [robots_validate_text()],
#' [robots_validate_url()] and [robots_validate_full()] means, and how the
#' check behind it decides. `per_line` and `extra_crawlers` are arguments of
#' those functions, and `max_bytes` of [robots_validate_url()] alone. "Many rows
#' of one code" and "HTML bodies" are sections of [robots_validate_text()].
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
#' \describe{
#'   \item{\code{compressed_body} (error)}{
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
#'     decompressed, and raw deflate and brotli bodies are not detected.}
#'   \item{\code{byte_order_mark} (warning)}{
#'     The document starts with a UTF-8 byte-order mark. The parser skips it;
#'     the message says Bing Webmaster Tools' tester read it as part of line
#'     1, and names the directive there that the tester lost, if any. Where
#'     the file without the mark would have more lines inside the first
#'     512,000 bytes, all that is read as Google and Bing, the message says so
#'     and leaves open what those lines change.}
#'   \item{\code{misplaced_byte_order_mark} (warning)}{
#'     A UTF-8 byte-order mark after the start of the file begins a line, so
#'     the parser reads it as part of the key and ignores that line's
#'     directive. A hidden User-agent line starts no group: the lines after
#'     it stay with the group before it until the next User-agent line.}
#'   \item{\code{nul_byte} (error)}{
#'     A line holds NUL bytes, which can truncate parsing.}
#'   \item{\code{invalid_utf8} (error)}{
#'     A line holds bytes that are not well-formed UTF-8 before the line's
#'     first \code{#}. A NUL byte counts as a character of its own, so a
#'     NUL inside a multi-byte sequence breaks it. When every bad byte lies
#'     after the line's first NUL, the message says Google's matcher never
#'     reads them while the package's Bing and Yandex matchers do. When the
#'     bad bytes sit in the value Google's parser reads of an Allow or
#'     Disallow in a group, led by \code{/} or \code{*}, the message gives
#'     the percent-escaped value Google's matcher compares, and says that
#'     the package's Bing, Yandex and RFC 9309 matchers do not match URLs
#'     written that way.}
#'   \item{\code{invalid_utf8_comment} (warning)}{
#'     A line's bytes that are not well-formed UTF-8 all sit in its comment,
#'     after the first \code{#}; no rule changes for Google, Bing or Yandex.
#'     The package's RFC 9309 matcher skips the line, which the message says
#'     where the line holds a rule or a name. A \code{#} after a NUL
#'     counts: the package's Bing and Yandex matchers read past the NUL, and
#'     Google's matcher reads nothing after it, which the message then
#'     says.}
#'   \item{\code{bing_rule_inert_unicode} (warning)}{
#'     A well-formed UTF-8 Allow or Disallow value holds a character in
#'     the package's Bing backend's adopted inert set: U+0081, U+008D,
#'     U+008F, U+0090, U+009D, U+00A0--U+00FF, U+0110, U+0301, U+0304,
#'     U+0305, U+0308, U+030A, U+0327, U+2019 or U+20AC. Names the code
#'     point, UTF-8 bytes and byte column. The set follows Bing Tester
#'     Disallow observations for Bingbot and AdIdxBot, on one or two dates
#'     per character; Allow, wildcard forms and generic-token behavior are
#'     inferred. This is
#'     not verified crawler behavior. Only for a rule in a group Bingbot or
#'     AdIdxBot selects, as for \code{bing_rule_raw_non_ascii}: a rule in
#'     a group neither selects, or before any User-agent line, gets no
#'     row, and neither does any rule of a body the package's Bing parser
#'     refuses, such as one with more than 16,384 access rules. Nor does a
#'     rule past the first 512,000 bytes. Reads Bing's field names (a
#'     misspelled one such as \code{Disalow}, or a line with no colon, only
#'     where Bingbot or AdIdxBot
#'     obeys it, in a group that crawler follows; the message names it),
#'     comment boundaries and full physical lines; values with malformed
#'     UTF-8 keep their existing encoding diagnostics. No automatic
#'     percent-encoding repair is recommended.}
#'   \item{\code{bing_rule_raw_non_ascii} (warning)}{
#'     A well-formed UTF-8 Allow or Disallow value led by \code{/} or
#'     \code{*}, without a NUL, holds a raw non-ASCII character and none
#'     from \code{bing_rule_inert_unicode}'s set, in a group Bingbot or
#'     AdIdxBot selects: the two Bing crawlers the package records, so a
#'     rule only another Bing token reads gets no row, and so does a body
#'     the package's Bing parser refuses. For them the
#'     package's Bing matcher compares the rule byte for byte, so it matches
#'     the raw URL but not the percent-encoded one, which Google's matcher
#'     blocks; Bing's tester did the same for a raw Cyrillic rule, and
#'     matched an escaped rule only to the identically escaped URL. Names
#'     the crawlers and each character's code point, UTF-8 bytes and byte
#'     column, and advises adding the escaped form while keeping the raw
#'     one, or keeping both where the group holds it. For a replacement
#'     character, invisible or formatting character, trailing space or
#'     separator, or possible mojibake, it asks you to check the intended
#'     URL before changing the rule instead. Reads Bing's field
#'     names, with the misspellings and lines without a colon its crawlers
#'     obey.}
#'   \item{\code{yandex_rule_inert_unicode} (warning)}{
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
#'     encoding diagnostics.}
#'   \item{\code{malformed_line} (error)}{
#'     An active line is not a key-value directive.}
#'   \item{\code{line_too_long} (error)}{
#'     A line exceeds the parser's 16,663-byte buffer and is truncated.}
#'   \item{\code{accepted_missing_colon} (warning)}{
#'     A directive without a colon that Google's parser accepts. For a rule
#'     or User-agent line in a file of at most 512,000 bytes, the warning
#'     says which readers recognize it as such and which do not. A reader
#'     that refuses the file is left out.}
#'   \item{\code{accepted_directive_typo} (warning)}{
#'     A spelling that Google's parser accepts. For rules and User-agent
#'     lines, the same check applies as for a missing colon. When both
#'     warnings apply, only the first reports the comparison.}
#'   \item{\code{accepted_directive_prefix} (warning)}{
#'     A key such as \code{DisallowAITraining} or \code{User-agents} that
#'     only starts with \code{allow}, \code{disallow} or \code{user-agent},
#'     which the parser reads as that directive. A Disallow key gets one of
#'     the next three codes instead where what it does on Google is known.}
#'   \item{\code{accepted_directive_prefix_live} (warning)}{
#'     A key read as \code{Disallow} by prefix, such as
#'     \code{DisallowAITraining: /}, whose rule Google applies now.}
#'   \item{\code{accepted_directive_prefix_canceled} (warning)}{
#'     Such a key whose rule only an identical Allow cancels: without that
#'     Allow, the line would block.}
#'   \item{\code{accepted_directive_prefix_redundant} (info)}{
#'     Such a key whose rule a \code{Disallow} line (or a typo of one),
#'     before or after it, or an earlier such key already gives the same
#'     crawlers.}
#'   \item{\code{unsupported_directive} (warning or info)}{
#'     A known directive this profile ignores, such as \code{noindex}. Info
#'     where another crawler reads it: \code{Clean-param}, which Yandex reads
#'     anywhere in the file, and \code{Crawl-delay} with a number of seconds,
#'     in a group that names a crawler whose operator says it follows it
#'     (\code{Bingbot}, \code{AhrefsBot} and others, which the message names)
#'     or one on which this package has no record. Bingbot counts only in a
#'     group that Bing's matcher selects for it, and only with a whole number
#'     from 1 to 20. Also info: \code{Host},
#'     which only Yandex read, until 2018. None of them blocks a URL.}
#'   \item{\code{content_signal_directive} (warning)}{
#'     A \code{Content-Signal} line, from an expired Internet-Draft that no
#'     crawler operator documents honoring; it counts as an unsupported
#'     directive.}
#'   \item{\code{rsl_license_directive} (info or warning)}{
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
#'     \code{unknown_directive}.}
#'   \item{\code{unknown_directive} (warning)}{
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
#'     \code{misplaced_byte_order_mark}, and the key is read past it.}
#'   \item{\code{empty_user_agent} (error)}{
#'     A User-agent line with an empty value.}
#'   \item{\code{user_agent_cut} (warning or info)}{
#'     A User-agent value Google's matcher reads only up to its first
#'     character outside letters, \code{_} and \code{-}, such as
#'     \code{Foo Bot} or \code{Googlebot/2.1}; the message names the token
#'     read, or says it names no crawler (\code{*bot}), and states the
#'     effect: there the written value does not match its own record, so a
#'     crawler going by it gets another group naming it, else
#'     \code{User-agent: *}, else no rules. Google does not read a line that
#'     ends past the first 512,000 bytes, so such a line gets no row, even
#'     where another engine reads it. A warning in five cases: the
#'     value lists names of several crawlers, such as
#'     \code{GPTBot, CCBot} (below); it
#'     holds a look-alike character (below), whatever the token, as
#'     no byte compare matches it; the token read is a documented Google
#'     crawler token the value did not mean (\code{Googlebot Image}, read
#'     as \code{Googlebot}); the value is led by \code{*} (below), also
#'     where Google's matcher reads it as \code{*}; or it is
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
#'     package's Bing and Yandex matchers do not cut the value, but a longer
#'     one can still name a crawler of theirs: where the token read is one
#'     (\code{bingbot/2.0}, \code{YandexBot/3.0}, \code{Yandex/1.0}), the row
#'     says whether that matcher gives the crawler the group. A value of
#'     \code{*}, a space or tab and more, such as \code{* (all robots)} or a
#'     no-break space nobody sees, is \code{*} to Google's matcher alone: a
#'     warning names the matchers that do not read it so (info where the group
#'     has a plain \code{User-agent: *} line too).
#'     A value lists several crawlers when \code{,}, \code{;} or \code{|}
#'     separates names of at least two different ones, and the package's
#'     crawler list has the second or a later one (\code{GrokBot, Grok Bot}
#'     is one crawler). In a comment in parentheses or inside a URL, these
#'     characters separate nothing. The row then says only
#'     that one line holds one name, what Google's matcher reads, and what
#'     to write (no advice where a bare \code{User-agent:} follows a
#'     \code{*} group). The report can lack rows, from any check, that go by the
#'     names on such a line, or that count crawlers, also those of another
#'     group: most checks would take the whole value for one crawler. Validate
#'     the file again once each name has a line of its own.
#'     A value that is valid UTF-8 and holds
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
#'     the package's matcher selects the group: Bing compares the whole
#'     value, \code{YandexBot} (alias \code{Yandex}) takes a group only
#'     when its value is a prefix of \code{YandexBot/3.0}, and
#'     \code{YandexAdditionalBot} only when its value is one of eight
#'     spellings, such as \code{YandexAdditionalBot/1.0}, none of which
#'     such a value is; a value naming none is info. No matcher reads the
#'     named token from the value.
#'     Latin letters with
#'     diacritics are not look-alikes. Every other code names the agent as
#'     written, and a code that names a cut value adds a sentence pointing
#'     to this row; \code{duplicate_rule} names the token read. A line
#'     whose value holds a second directive key gets
#'     \code{directive_in_value} instead, and the sentence points there.
#'     A line past the first 512,000 bytes gets no such sentence.}
#'   \item{\code{directive_in_value} (warning)}{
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
#'     as Google's parser reads it, so a key in a comment, after a NUL or
#'     past the line buffer is not found. Google does not read a line that
#'     ends past the first 512,000 bytes: one whose value holds such a key
#'     draws neither this row nor \code{user_agent_cut}. The message names
#'     the key and its byte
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
#'     (\code{Foo} for \code{Foo Disallow: /x}).}
#'   \item{\code{user_agent_near_miss} (warning or info)}{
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
#'     tried. Always info for a retired name (\code{claudeweb}); for a name
#'     whose company confirms no such crawler (\code{coherebott}); for
#'     a crawler whose operator says it generally ignores robots.txt
#'     (\code{FeedFetcher-Google}), where no group is stated; and where the
#'     group cannot be stated, such as on a body cut at \code{max_bytes}, or
#'     for ClaudeBot in a file that also names it with a version
#'     (\code{ClaudeBot/1.0}). Also info, with no word on what the correction
#'     changes, where the corrected name would move a line into or out of the
#'     first 512,000 bytes, all that is read as Google and Bing.
#'     A cut value Google reads keeps its \code{user_agent_cut} row, and one
#'     holding a second directive key draws no row of this code.}
#'   \item{\code{user_agent_product_name} (info)}{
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
#'     \code{extra_crawlers} can cause here.}
#'   \item{\code{rule_without_user_agent} (error)}{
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
#'     can suggest naming a crawler or deleting empty User-agent lines.
#'     Where a bare \code{User-agent:} follows a \code{*} group, it suggests
#'     checking Bingbot's reading before editing the file.}
#'   \item{\code{allow_all_disallow} (info)}{
#'     An empty Disallow value, the allow-all idiom: the line adds no
#'     restriction. In a group that names a crawler and not \code{*}, the
#'     message adds that those crawlers follow this group, merged with any
#'     other group naming them, and not the \code{User-agent: *} group
#'     when the file has one.}
#'   \item{\code{empty_rule_value} (warning)}{
#'     An empty Allow value, which the matcher ignores, or an empty Disallow
#'     value outside any group or on a line holding a NUL byte. When a NUL
#'     byte right after the colon hides the path, the message says that the
#'     first NUL ends the line, so the directive imposes no restriction and
#'     the text after the NUL is ignored.}
#'   \item{\code{rule_missing_leading_slash} (warning)}{
#'     A pattern not led by \code{/} or \code{*}; it never matches. A full
#'     \code{http} or \code{https} URL gets a message naming the path and
#'     query to write instead; under [robots_validate_url()] it also says
#'     when the URL's origin differs from the robots.txt origin, naming a
#'     non-ASCII host by its A-label (punycode). A value that reads as a path
#'     without its first \code{/}, such as \code{private/} or
#'     \code{index.php}, gets that path as a guess.}
#'   \item{\code{rule_cut_by_comment} (warning)}{
#'     A \code{#} with no space or tab before it starts a comment inside an
#'     Allow or Disallow value, cutting the rule at the \code{#}. A vertical
#'     tab or form feed before the \code{#} still counts as no space.}
#'   \item{\code{rule_cut_by_nul} (warning)}{
#'     A NUL byte inside an Allow or Disallow value: Google's matcher ends
#'     the line at its first NUL, so the rule is cut there, while the
#'     package's Bing and Yandex matchers read the NUL as a byte of the rule,
#'     even one at the value's end. A NUL in a comment, which every engine
#'     ignores, right after the colon (\code{empty_rule_value}) or past the
#'     line buffer is not reported.}
#'   \item{\code{rule_inner_dollar} (warning)}{
#'     A \code{$} before a pattern's end; it matches a literal \code{$}.}
#'   \item{\code{rule_inner_whitespace} (warning)}{
#'     A pattern holds a space, tab, vertical tab or form feed; crawlers
#'     request URLs with it percent-encoded, so the rule never matches. Of a
#'     rule that lists paths (\code{/a/, /b/}), the row says to write one line
#'     for each, if the file has room for them.}
#'   \item{\code{rule_dot_segment} (warning)}{
#'     A pattern holds a \code{.} or \code{..} path segment, after a
#'     \code{/} and before a \code{/}, a \code{?} or a final \code{$}. Some
#'     URL parsers remove dot segments before requesting (RFC 3986 section
#'     5.2.4), so the rule may never match; the v1 evaluators' default
#'     \code{url_normalization = "rfc3986"} removes the segment from the URL
#'     too. Not checked past a \code{?} or a \code{*}; an escaped
#'     \code{\%2E} is not a dot here; \code{rule_escaped_unreserved} notes a
#'     whole escaped segment instead. One per rule line.}
#'   \item{\code{rule_control_character} (warning)}{
#'     A pattern holds an ASCII control byte, 0x01 to 0x08 or 0x0E to 0x1F.
#'     RFC 9309 section 2.2 excludes it from a path pattern and RFC 3986 bars
#'     it from a URL, so crawlers request it percent-encoded, and Google's
#'     matcher, which compares the pattern as written, matches no URL they
#'     send. NUL, tab, VT and FF have their own codes; DEL (0x7F) is allowed
#'     and gets none. One per rule line; a byte the parser never reads, such
#'     as one after a NUL or in a comment, is not reported.}
#'   \item{\code{rule_unencoded_character} (warning)}{
#'     A pattern holds a raw \code{\{}, \code{|} or \code{\}}. RFC 3986 bars
#'     them from a URI, so a client that encodes one sends \code{\%7B},
#'     \code{\%7C} or \code{\%7D}, which the matchers do not match: the
#'     package's Google, Bing and Yandex matchers compare the rule as written,
#'     so it matches only a URL that carries the raw character. One per rule
#'     line, naming each byte with its escape. A value shaped like an unfilled
#'     \code{\{\{name\}\}} or \code{*|NAME|*} placeholder says so, naming the
#'     first one. A value written as a full URL gets its
#'     \code{rule_missing_leading_slash} row alone, which says it matches no
#'     URL.}
#'   \item{\code{rule_escaped_unreserved} (warning)}{
#'     A pattern percent-escapes an unreserved character, such as \code{\%7E}
#'     for \code{~}. Google matches only the escape, never the character,
#'     though RFC 9309 section 2.2.2 decodes it. An escaped \code{\%2E} that is
#'     a whole path segment, bounded as \code{rule_dot_segment} bounds a
#'     literal dot, also gets a sentence on the URL parsers that remove it.
#'     One per rule line.}
#'   \item{\code{rule_invalid_percent_escape} (warning)}{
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
#'     is shown by its hex code.}
#'   \item{\code{rule_lowercase_escape} (warning)}{
#'     A pattern holds a lower-case percent-escape, such as \code{\%3c}.
#'     Google upper-cases the escape in a pattern but not in the URL, so a URL
#'     written with it never matches the rule; Bing upper-cases it too, and
#'     the package's Yandex matcher compares the pattern as written but
#'     upper-cases the URL's escapes, so there the rule matches no URL. One per
#'     rule line. A line whose group already has the rule in upper case gets
#'     \code{rule_lowercase_escape_twin} instead, and a line reported as
#'     \code{accepted_directive_prefix_redundant} gets neither.}
#'   \item{\code{rule_lowercase_escape_twin} (info)}{
#'     A pattern with a lower-case percent-escape whose own group has the
#'     same rule with the escape in upper case, as Shopify's default writes
#'     \code{\%2b} beside \code{\%2B}. Google and Bing upper-case the escape,
#'     so the line repeats that rule and a URL written with the lower-case
#'     escape matches neither. The message says so of Google alone where one of
#'     Bing's crawlers does not read both lines as the same rule, for instance
#'     because one writes a character raw and the other as an escape.
#'     The package's Yandex matcher compares the
#'     pattern as written but upper-cases the URL's escapes, so there the line
#'     matches no URL. The message names the twin's line, and the line
#'     gets no \code{duplicate_rule} row. Not reported for a line holding a
#'     NUL byte, nor for or against a key such as \code{DisallowAITraining},
#'     whose own row says what it repeats.}
#'   \item{\code{rule_replacement_character} (info)}{
#'     A pattern holds U+FFFD, the
#'     replacement character a decoder writes for bytes it could not read.
#'     One per rule line.}
#'   \item{\code{rule_invisible_character} (info)}{
#'     A pattern holds an
#'     invisible or formatting character, such as U+200B or U+2066. One per
#'     rule line, naming up to ten. One that ends a pattern led by \code{/}
#'     or \code{*} is left to \code{rule_trailing_invisible_character}.}
#'   \item{\code{rule_trailing_invisible_character} (warning)}{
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
#'     valid UTF-8 or that the line buffer cuts.}
#'   \item{\code{rule_possible_mojibake} (info)}{
#'     A pattern holds two or
#'     more sequences that read like UTF-8 decoded as Latin-1 and encoded
#'     again. One per rule line, naming up to ten.}
#'   \item{\code{empty_sitemap_value} (warning)}{
#'     A Sitemap line with an empty value.}
#'   \item{\code{invalid_sitemap_url} (warning)}{
#'     A Sitemap value that is not a valid absolute URL, or holds a space,
#'     tab or control byte.}
#'   \item{\code{unsupported_sitemap_scheme} (warning)}{
#'     A Sitemap scheme other than \code{http}, \code{https} or \code{ftp}.}
#'   \item{\code{sitemap_internal_host} (warning)}{
#'     A valid Sitemap URL whose host is probably an internal one left in
#'     the file: a single-label host (not an IPv6 literal) or
#'     \code{localhost} or a name under it, which the public cannot reach,
#'     or an IPv4 literal of four decimal octets, any address, public ones
#'     included (its message says only a private or loopback one cannot be
#'     reached). Read on the host case-folded, its root dot dropped; other
#'     names of two or more labels, such as under \code{.internal},
#'     \code{.local} or \code{.lan}, are not flagged. A port alone never
#'     raises it; the message names an internal host's port. Where the URL
#'     starts with \code{http://} or \code{https://} twice, as in
#'     \code{https://https://example.com/}, also if the second one lacks its
#'     colon, that one is read as its host. The message says so if the address
#'     without the first one is valid and on no internal host. It gives that
#'     address, or only its scheme if the address is longer than 200 bytes or
#'     not in ASCII.}
#'   \item{\code{sitemap_cross_site} (info)}{
#'     A valid Sitemap URL on another registrable domain than the robots.txt
#'     URL as requested (the Public Suffix List, as for
#'     \code{redirect_cross_site}); another host of the same site, the scheme
#'     and the port are not compared. A host under no listed suffix is
#'     compared whole, as redirects are (\code{www.shop.example} is another
#'     site than \code{shop.example}). Hosting a sitemap elsewhere is
#'     allowed, but Google documents that a robots.txt reference lets it
#'     list only the referring site's URLs. Only from
#'     [robots_validate_url()]: supplied text has no robots.txt URL. Not on a
#'     line that has \code{sitemap_internal_host}.}
#'   \item{\code{sitemap_escaped_whitespace} (info)}{
#'     A valid Sitemap URL whose path, as written, holds an escaped space or
#'     other whitespace byte (\code{\%20}, \code{\%09} to \code{\%0D}, hex in
#'     either case); the message names the first. A valid URL, but unusual
#'     in a sitemap URL. The query, the fragment, \code{+},
#'     \code{\%2520} and \code{\%C2\%A0} are not read. Not on a line that has
#'     \code{sitemap_internal_host} or \code{sitemap_cross_site}.}
#'   \item{\code{wildcard_disallows_not_inherited} (warning or info)}{
#'     A named User-agent group lacks \code{User-agent: *} Disallows that
#'     block a path its own rules allow, so its crawlers may crawl it: the
#'     group replaces \code{User-agent: *} for them instead of adding to it.
#'     Says so when the group holds no Disallow, and which rules to repeat in
#'     it, the \code{User-agent: *} Allows among them. Info, not a warning, for
#'     an explicit grant: \code{Allow: /} or an empty \code{Disallow:} and no
#'     other Disallow. Info too, and nothing to repeat, for a group of Disallows
#'     alone where \code{User-agent: *} disallows the whole site. Not for a full
#'     block, nor for
#'     \code{AdsBot-Google}, \code{AdsBot-Google-Mobile} and
#'     \code{Mediapartners-Google}, which ignore \code{User-agent: *} anyway,
#'     or a crawler that always ignores robots.txt, says Google
#'     (\code{APIs-Google}, \code{Google-Safety}). Anchored on the group's
#'     first User-agent line. Not reported for a body cut at
#'     \code{max_bytes}.}
#'   \item{\code{allow_reopens_wildcard_disallow} (warning or info)}{
#'     An Allow in a named User-agent group reopens a path that
#'     \code{User-agent: *} disallows and the group's own Disallows block
#'     (\code{Disallow: /} with \code{Allow: /company}, where
#'     \code{User-agent: *} disallows \code{/company/search/}). Names each
#'     path with the Allow and the \code{User-agent: *} Disallow, ten at
#'     most, and what to repeat or remove to keep them blocked. Info, not a
#'     warning, when only an every-path Allow such as
#'     \code{Allow: /} reopens them (an explicit grant). Not for
#'     the crawlers \code{wildcard_disallows_not_inherited} leaves out.
#'     Anchored on the group's first User-agent line. Past a fixed amount of
#'     work, as for \code{rule_slash_split}, a path for one of Yandex's or
#'     Bing's crawlers is not named and \code{rule_check_stopped} says so.
#'     Not reported for a body cut at \code{max_bytes}.}
#'   \item{\code{wildcard_rules_not_inherited} (info)}{
#'     A named User-agent group lacks some \code{User-agent: *} rules, which
#'     its crawlers therefore do not obey; rules
#'     \code{wildcard_disallows_not_inherited} and
#'     \code{allow_reopens_wildcard_disallow} report are left out. Where the
#'     merged named groups disallow \code{/} and hold no non-empty
#'     \code{Allow}, only the lost \code{User-agent: *} Allow rules are listed;
#'     not for a crawler of Yandex where they also hold an empty
#'     \code{Disallow}, which opens the site there. Groups with the same
#'     remaining rules share one row, anchored on the earliest group's first
#'     User-agent line. Not reported for a body cut at \code{max_bytes}. On a
#'     body that is not valid UTF-8, which Claude-User reads with each invalid
#'     sequence as U+FFFD, none of these three codes names Claude-User.}
#'   \item{\code{search_crawlers_blocked} (info)}{
#'     The file lets Googlebot, Bingbot or YandexBot crawl no page of the
#'     site: a Disallow of every path, such as \code{Disallow: /}, applies to
#'     it, and no Allow opens a page. Each of the three is judged by its own
#'     reader: by a group that names it, else by \code{User-agent: *}. The
#'     message names those shut out, with the line that does it, says when
#'     that is right (a test site) and when not, and, for Google and Yandex,
#'     that their documentation says a blocked page can still be listed in
#'     search results. An Allow of \code{/robots.txt$} does not count, as it
#'     opens no page, nor does one that starts with neither \code{/} nor
#'     \code{*}, as it matches nothing. Nor, for Googlebot and Bingbot, does
#'     \code{Allow: /} or \code{Allow: *} beside a longer Disallow of every
#'     path, such as \code{/*}, as their matchers take the longest rule.
#'     With any other Allow there is no row for that crawler, nor, for
#'     YandexBot, with an empty \code{Disallow:}. One per file, on the first
#'     such line. Not reported for a body cut at \code{max_bytes}, for a
#'     file over 500,000 bytes or for one with a NUL byte outside comments.}
#'   \item{\code{named_group_not_obeyed} (warning or info)}{
#'     A group names a crawler token whose reader obeys another group: a
#'     group naming \code{ChatGPT-User} and not \code{OAI-SearchBot}, as
#'     ChatGPT's page fetches follow only a group naming
#'     \code{OAI-SearchBot} (observed). The message says how to restrict
#'     them, that the rules then also apply to OpenAI's search crawling, and
#'     that whatever a group naming \code{OAI-SearchBot} disallows is refused
#'     to ChatGPT's fetches too (observed, also beside a separate
#'     \code{OAI-SearchBot} group). OpenAI itself says that robots.txt rules
#'     may not apply to ChatGPT-User, since a user starts its fetches. Info,
#'     without advice, where the groups naming \code{OAI-SearchBot} hold the
#'     same rules, as in a file that closes the site to each of OpenAI's
#'     crawlers: ChatGPT's fetches then get the answers the file asks for.
#'     Tokens
#'     are read as Google's matcher reads them, ignoring ASCII case; a
#'     User-agent line that ends past Google's 512,000 bytes is not counted. One
#'     per file, on the first such group's first \code{ChatGPT-User} line, with
#'     a count of the other such groups. Not reported for a body cut at
#'     \code{max_bytes}.}
#'   \item{\code{wildcard_group_not_obeyed} (warning or info)}{
#'     The \code{User-agent: *} groups hold a non-empty Disallow and no group
#'     names \code{OAI-SearchBot}, so they do not stop ChatGPT's page
#'     fetches (\code{ChatGPT-User}), which follow only such a group. A
#'     warning when a \code{*} group has a Disallow of every path, such as
#'     \code{Disallow: /}, longer in bytes than every Allow in the
#'     \code{*} groups. Otherwise the row is info. Labeled inferred
#'     when the file names a crawler other than \code{ChatGPT-User},
#'     \code{GPTBot}, \code{ChatGPT}, \code{OpenAI} and \code{OAI}, a shape no
#'     live test covered. With such a block of the whole site, the row also
#'     names which of
#'     \code{AdsBot-Google}, \code{AdsBot-Google-Mobile},
#'     \code{Mediapartners-Google}, \code{AdIdxBot} and
#'     \code{YandexAdditionalBot} the file does not name, as each obeys only a
#'     group that names it; in a file that names \code{OAI-SearchBot} it says
#'     only that, as info. A User-agent line that ends past Google's 512,000
#'     bytes is not counted. One per file, on the \code{User-agent: *} line
#'     of the group holding the first such Disallow. Not reported for a body
#'     cut at \code{max_bytes}.}
#'   \item{\code{agent_family_partial} (info)}{
#'     The file names some of one vendor's AI crawler names and not the
#'     others, by the list of \code{\link{robots_ai_crawlers_v1}}. A line
#'     names a crawler when its whole value is the name, in upper or lower
#'     case, so \code{GPTBot/1.0} does not. The message lists each current
#'     name left out, its role (training, search, user-triggered or control),
#'     and what the evidence records it doing with groups, or "untested".
#'     Names the vendor has retired or does not confirm are not listed as left
#'     out, nor is \code{GoogleAgent-URLContext}, which obeys no group of its
#'     own name; where a group names \code{Google-Extended}, the row on
#'     Google's names says that this group also binds it. It is no advice to
#'     add a name. A User-agent line that ends past Google's 512,000 bytes is
#'     not counted. One per vendor, on the first line naming one of its
#'     crawlers. Not reported for a body cut at \code{max_bytes}.}
#'   \item{\code{ai_answers_blocked_training_open} (info)}{
#'     The file blocks the crawler that opens pages to answer users'
#'     questions but lets the same company's training crawler fetch pages.
#'     For OpenAI these are \code{ChatGPT-User}, which followed only groups
#'     naming \code{OAI-SearchBot} in tests, and \code{GPTBot}. For Anthropic
#'     they are \code{Claude-User} and \code{ClaudeBot}. The package has
#'     evidence for both roles only for these two companies. The message
#'     names the line that blocks, gives the lines of the groups that name the
#'     training crawler (at most five, then a count) or says that no group in
#'     the file does, and describes how to reverse the two permissions (where
#'     a bare \code{User-agent:} follows a \code{*} group, it suggests
#'     checking Bingbot's reading instead). OpenAI says that
#'     robots.txt rules may not apply to ChatGPT-User.
#'     The test for a site-wide block follows \code{search_crawlers_blocked},
#'     with the same files left out. For Claude, \code{Allow: /robots.txt$}
#'     also prevents a finding because Claude drops a final slash and can
#'     open \code{/robots.txt/}. Google's matcher must let the training
#'     crawler fetch the home page and two sample paths at different depths
#'     both in the original file and without path-specific Allows.
#'     No finding if a User-agent line that names \code{OAI-SearchBot},
#'     \code{Claude-User} or the training crawler holds more than the name, as
#'     in \code{OAI-SearchBot/1.0}, or exceeds 16,663 bytes. How the crawler
#'     reads such a line is unknown. Where \code{Claude-User} follows
#'     \code{User-agent: *}, that line counts too. For Anthropic there is also
#'     no finding if the body is not valid UTF-8, if a group naming
#'     \code{anthropic-ai} or \code{Claude-Web} has a nonempty Disallow,
#'     or if a Crawl-delay separates the User-agent line ClaudeBot follows
#'     from a later name in the same group. One row per
#'     blocking line, including when both companies share it.}
#'   \item{\code{query_slash_encoded} (warning)}{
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
#'     [robots_evaluate_text_v1()]).}
#'   \item{\code{ai_training_preference} (info)}{
#'     A User-agent line names the AI-training policy token
#'     \code{__usage_ai-training}; the message lists its group's own rules.
#'     One per group, on its first such line.}
#'   \item{\code{ai_training_token_near_miss} (warning)}{
#'     A User-agent value close to the policy token that does not match it
#'     exactly, such as \code{__usage_ai_training} or
#'     \code{__usage_ai-training/1.0}.}
#'   \item{\code{ai_training_group_extra_line} (warning)}{
#'     A directive such as \code{Crawl-delay} in a group that names only the
#'     policy token, before its last rule or anywhere in the file's last
#'     group; file-level Sitemap, Host and \code{Clean-param} lines are left
#'     out.
#'}
#'   \item{\code{ai_training_token_stacked} (warning)}{
#'     A policy-token User-agent line (\code{__usage_}, or a near miss)
#'     shares a group with \code{User-agent: *}, or with a crawler or other
#'     policy token from which a directive line separates it, so the group's
#'     rules reach them too.}
#'   \item{\code{user_agent_joined_across_directive} (warning)}{
#'     A User-agent line joins the open group across a directive such as
#'     Sitemap or Crawl-delay, so that group's rules also reach the agents
#'     before it; the message names those agents, the rule lines, a full
#'     block, and where Bing and Yandex end the group, or that their reading
#'     of a line is untested (for a colon-less Disallow, with the similar line
#'     Bing's tester saw).
#'     Anchored on the joined line.}
#'   \item{\code{user_agent_joined_across_blank} (info)}{
#'     A User-agent line shares a group with the agents before it across
#'     blank or comment lines only: Google and Bing join them, Yandex ends
#'     the group at the first such line, but skips one with only a form feed
#'     or vertical tab. Anchored on the joined line.}
#'   \item{\code{user_agent_repeated_group} (info or warning)}{
#'     A crawler (or \code{*}) is named in a later group as well as an
#'     earlier one, so Google, Bing and Yandex merge the groups. Anchored on
#'     the later group's first line naming it; the message lists the earlier
#'     lines. A warning where one of the groups has an Allow and another a
#'     Disallow with the same pattern, and the Disallow still binds another
#'     crawler: the Allow wins, and the message says for whom. Where one of
#'     the groups stands in text marked as Cloudflare's (between its lines
#'     \code{# BEGIN Cloudflare Managed content} and
#'     \code{# END Cloudflare Managed Content}), the message says so
#'     first, then what the groups do together. A name on
#'     line 1 behind a UTF-8 byte-order mark is left out, since Bing does not
#'     read that line as User-agent.}
#'   \item{\code{user_agent_duplicate_in_group} (info)}{
#'     A User-agent line repeats a name, in any case or \code{*}, already in
#'     its own group, which changes nothing (RFC 9309 section 2.2.1). Anchored
#'     on the repeated line; the message names the first line naming it and,
#'     in a file with a line that only Bing's own crawlers obey, which of
#'     Bing, its crawlers and Yandex read only the repeat as a User-agent
#'     line. Blank,
#'     comment, Crawl-delay and unknown-field lines between the two names were
#'     checked against the Bing and Yandex testers (2026-11-21). A name on
#'     line 1 behind a UTF-8 byte-order mark is left out, as for
#'     \code{user_agent_repeated_group}. On a body that is not valid UTF-8,
#'     which Claude-User reads with each invalid sequence as U+FFFD and so may
#'     read a line fewer, neither this code nor
#'     \code{user_agent_repeated_group} reports a line naming Claude-User.}
#'   \item{\code{cloudflare_managed_text} (info)}{
#'     One row for text marked as Cloudflare's, from the line
#'     \code{# BEGIN Cloudflare Managed content} to
#'     \code{# END Cloudflare Managed Content}. By default this row replaces
#'     \code{content_signal_directive}, \code{user_agent_groups_same_rules} and
#'     \code{agent_family_partial} for those lines. It includes the warning
#'     about Content-Signal. If that was the only warning and there were no
#'     errors, the file now counts as \code{"valid"}. Use \code{per_line = TRUE}
#'     to get the individual rows too. Rows about effects and the site's own
#'     rules stay in the report.
#'     The markers must occur once each, in order, within a file of at most
#'     512,000 bytes. The validator recognizes the format of Cloudflare's
#'     example and groups under its policy headings. A \code{User-agent: *}
#'     group may have a Content-Signal line and must have \code{Allow: /}.
#'     Named groups must have \code{Disallow: /}. Other rules, unrecognized
#'     lines or extra comments leave the individual rows in place.}
#'   \item{\code{user_agent_groups_same_rules} (info)}{
#'     Separate groups written in plain User-agent, Allow and Disallow lines
#'     give their crawlers the same rules, as written, so their User-agent
#'     lines could be stacked in one group (RFC 9309 section 2.2.1).
#'     Optional cleanup. Anchored on the first group's first line; the
#'     message names the other groups and the stacked group, or says that one
#'     of them is in text marked as Cloudflare's. Not reported
#'     for a body cut at \code{max_bytes}.}
#'   \item{\code{empty_disallow_with_full_block} (warning)}{
#'     The rules one crawler follows hold an empty \code{Disallow:} and a
#'     Disallow of every path, such as \code{Disallow: /}: Google and Bing
#'     block every path that no Allow opens, Yandex allows the paths no longer
#'     Disallow matches. Not
#'     reported beside an Allow of every path, such as \code{Allow: /}.
#'     Anchored on the full-block line. Not reported for a body cut at
#'     \code{max_bytes}.}
#'   \item{\code{disallow_tied_by_allow} (warning)}{
#'     An Allow with the same pattern as a Disallow applies to the same
#'     crawlers and wins the tie. The row on the Disallow line names the
#'     Allow line. Where a bare \code{User-agent:} follows a \code{*} group,
#'     the message names only the tie. Removing the Disallow can change
#'     which rules Bingbot follows.
#'     Where one of the two stands in text marked as Cloudflare's, as for
#'     \code{user_agent_repeated_group}, the message says so. Not reported for a
#'     line with an \code{accepted_directive_prefix_canceled} or
#'     \code{accepted_directive_prefix_redundant} row. Past a fixed amount of
#'     work, shared with \code{duplicate_rule}, patterns get no row and
#'     \code{rule_check_stopped} says so.}
#'   \item{\code{disallow_tied_for_some} (warning)}{
#'     An Allow with the pattern of a Disallow cancels it for some readers
#'     only: the others do not apply the Allow, so they block what the first
#'     ones allow (\code{Allow /} with no colon before
#'     \code{Disallow: /}). Anchored on the Disallow line; the message names
#'     a path, the Allow line, which of the package's Google, Bing, Yandex
#'     and RFC 9309 matchers allow the path and which block it, and, where an
#'     edit is known to make them agree, that edit. Past a fixed amount of
#'     work, as for \code{rule_slash_split}, Allows are not checked and
#'     \code{rule_check_stopped} says so. Not reported for a body cut at
#'     \code{max_bytes}.}
#'   \item{\code{allow_opens_for_some} (warning)}{
#'     An Allow opens part of a Disallow with another pattern for some
#'     readers only: the others do not apply the Allow, so they block what
#'     the first ones allow (\code{Allow /ab} with no colon beside
#'     \code{Disallow: /a}). Anchored on the Allow line; the message names a
#'     path, the Disallow line, which matchers allow the path and which block
#'     it, and the edit, as for \code{disallow_tied_for_some}, with the same
#'     limits. An Allow that gets a \code{disallow_tied_for_some} row does
#'     not get this one too.}
#'   \item{\code{duplicate_rule} (info)}{
#'     An Allow or Disallow repeats an earlier rule of the same type and
#'     pattern for the same crawlers, so it has no effect. Anchored on the
#'     repeat; the message names the earlier line. When the groups share
#'     the crawler only because Google's matcher cuts two written User-agent
#'     values to one token, the message says the repeat is Google's only and
#'     names the values, and that a matcher comparing the whole value keeps
#'     those groups apart. No other line is said to repeat a key such as
#'     \code{DisallowAITraining}, whose own row says what it repeats.}
#'   \item{\code{rule_query_parameter_position} (info)}{
#'     An Allow or Disallow pattern names a query parameter right after its
#'     first \code{?} (\code{/items/*?sort=}), so it may miss URLs where that
#'     parameter follows another one (\code{/items/x?a=1&sort=}). An
#'     Allow does not reopen those that a Disallow matches. The message shows
#'     one such URL. Not reported when the same crawlers also have the rule
#'     with that \code{?} written \code{*&}, or written \code{&} when a
#'     \code{*} stands right before that \code{?} (\code{/*?sort=}, not
#'     \code{/a*b?sort=}). Claude-User and ChatGPT-User sort a URL's
#'     parameters first, so for them the rule can also miss a URL that has
#'     the parameter first. Not reported for a body cut at \code{max_bytes}.
#'}
#'   \item{\code{allow_end_anchor_query} (info)}{
#'     An \code{Allow} for one path that ends in \code{$} (\code{Allow: /$})
#'     opens \code{/} but not \code{/?utm_source=x}, which the \code{Disallow}
#'     for the whole site still blocks. Reported only when that Allow decides
#'     the path and a Disallow that matches every path decides the same path
#'     with a query added, under every rule the crawlers have; an Allow for one
#'     query alone (\code{Allow: /?utm_source=}) does not silence it, and one
#'     for any query (\code{Allow: /?}) does. One row per group of crawlers, on
#'     its first User-agent line, listing five Allows at most, then a count.
#'     Past a fixed amount of work, as for \code{rule_slash_split}, Allows get
#'     no row and \code{rule_check_stopped} says so. Not reported for a body
#'     cut at \code{max_bytes}.}
#'   \item{\code{allow_index_opens_folder} (warning or info)}{
#'     An \code{Allow} of an index page (\code{Allow: /d/index.html}) also opens
#'     its folder \code{/d/} for Google's matcher or the package's Bing
#'     matcher, and the package's Yandex or
#'     RFC 9309 matcher or Claude-User blocks that folder. A warning where the
#'     pattern is not the index page alone (\code{/d/index.html.bak},
#'     \code{/d/index.html?x=1}), as both try the folder whatever follows
#'     \code{index.htm}. Otherwise info. Bing is named only for the line its
#'     matcher reports and for a folder without a percent sign.
#'     The message names the readers on
#'     each side and, for a folder with a plain path in a file of at most
#'     160,000 bytes, the Allow that opens it for all of them. Not reported
#'     where the group has an Allow of the folder itself (\code{/d/},
#'     \code{/d/$}). One row per group for the folders with the same severity,
#'     readers, blocking Disallow and advice, those with a \code{*} apart, on
#'     the first such Allow, listing five at most, then a count. Past a fixed
#'     amount of work, as for \code{rule_slash_split}, Allows get no row and
#'     \code{rule_check_stopped} says so. Not reported for a body cut at
#'     \code{max_bytes}, one over 512,000 bytes or one with a NUL.}
#'   \item{\code{rule_query_parameter_valueless} (info)}{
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
#'     \code{max_bytes}.}
#'   \item{\code{rule_query_crawl_not_index} (info)}{
#'     A Disallow pattern holds \code{?}, \code{=} or \code{&}, so it may
#'     target URL parameters. The note says robots.txt controls crawling,
#'     not indexing: a blocked URL may still be indexed without its content,
#'     a page-level noindex works only on a page the crawler may fetch, and
#'     \code{rel=canonical} consolidates rather than excludes. One row per
#'     file, on the first such line, listing five lines at most, then a
#'     count. A heuristic on the pattern text.}
#'   \item{\code{rule_regular_expression} (warning)}{
#'     An Allow or Disallow reads like a regular expression, such as
#'     \code{/[0-9]+/}. Crawlers take \code{[0-9]} literally, so the rule
#'     may miss the URLs you meant to block or allow. Only \code{*} and a
#'     final \code{$} are special in robots.txt.}
#'   \item{\code{rule_star_led_pattern} (info)}{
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
#'     \code{max_bytes} is checked on the lines read.}
#'   \item{\code{rule_wildcard_length_split} (warning)}{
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
#'     \code{max_bytes}.}
#'   \item{\code{rule_slash_pair} (info)}{
#'     The same crawlers have a literal Allow or Disallow pattern both
#'     without and with a trailing \code{/} (\code{/notes} and
#'     \code{/notes/}). The bare pattern also matches every path the slash
#'     pattern matches, the bare URL and paths that go on without a
#'     \code{/}. Anchored on the later line; the message names the earlier
#'     one and calls neither redundant.}
#'   \item{\code{rule_slash_split} (info or warning)}{
#'     A crawler gets a different decision for the bare URL \code{P} than
#'     for the slash URL \code{P/} of a literal rule \code{P/}, which a
#'     server redirect between them makes matter. An Allow that opens
#'     \code{P/} while \code{P} stays disallowed is anchored on the Allow
#'     line; Disallows that block \code{P/} while \code{P} stays allowed get
#'     one row per group of crawlers, on its first User-agent line, listing
#'     five rules at most, then a count, and saying that nothing needs doing
#'     where \code{P} only redirects to \code{P/}, as it does for most folders
#'     (WordPress's \code{/wp-admin/}). Once per file, the row listing the
#'     first such Disallow that applies to Claude-User (a group naming it,
#'     else \code{User-agent: *}) adds that Claude-User strips a trailing
#'     \code{/} from a path before matching (observed 2026-11-26), so it may
#'     fetch \code{P/}, and that it reads the file's other Disallows that end
#'     in \code{/} the same way; that row is a warning when a group names
#'     Claude-User, and stays info through \code{*}. An Allow row in a
#'     group naming Claude-User says the Allow does not open \code{P/} for it. A
#'     body that is not valid UTF-8, which Claude-User reads with each invalid
#'     sequence as U+FFFD, gets neither sentence. Where a row of a group
#'     naming Claude-User lists the crawlers it holds for, it excepts
#'     Claude-User. Where no such row says so, the first Disallow that
#'     Claude-User does not obey for that reason, \code{/a/*} or
#'     \code{/*/a/} for instance, gets a row on its own line, and so does the
#'     first Allow, or its row gets the sentence. On a file whose rules and
#'     crawlers would make the check costly, candidates past a fixed amount of
#'     work, linear in the file's rules, get no row, and
#'     \code{rule_check_stopped} says so. Not reported for a body cut at
#'     \code{max_bytes}.}
#'   \item{\code{rule_end_anchor_query} (info)}{
#'     A Disallow whose pattern ends in \code{$} and holds no \code{?}
#'     (\code{/x/edit$}) blocks its path but not the same path with a query
#'     added (\code{/x/edit?x=1}): the \code{$} ends the match at the end of
#'     the path and query together. One that ends in \code{?$}
#'     (\code{/x?$}) blocks only the URL with an empty query (\code{/x?}).
#'     Reported only when the rule decides the
#'     path and the query URL comes out allowed under every rule the
#'     crawlers have, and not for a file type pages load
#'     (\code{rule_render_resource_blocked}). One row per group of crawlers,
#'     on its first User-agent line, listing five rules at most, then a
#'     count. The row's own text ends with the line to add
#'     (\code{Disallow: /x/edit?}, or \code{Disallow: /x?}), after any Allow
#'     that keeps the query open for some crawlers, or with that Allow where the
#'     line would not block it for any, before any note on the crawlers or a
#'     NUL.
#'     Past a fixed amount
#'     of work, as for \code{rule_slash_split}, candidates get no row and
#'     \code{rule_check_stopped} says so. Not reported for a body cut at
#'     \code{max_bytes}.}
#'   \item{\code{allow_reopens_through_query} (warning)}{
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
#'     body cut at \code{max_bytes}.}
#'   \item{\code{rule_render_resource_blocked} (info)}{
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
#'     \code{max_bytes}.}
#'   \item{\code{rule_prefix_sibling} (info)}{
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
#'     cut at \code{max_bytes}.}
#'   \item{\code{rule_check_stopped} (info)}{
#'     The file is too large for \code{disallow_tied_for_some} and
#'     \code{allow_opens_for_some} (one check), \code{duplicate_rule} and
#'     \code{disallow_tied_by_allow} (one check, which counts patterns),
#'     \code{rule_wildcard_length_split}, \code{rule_slash_pair},
#'     \code{rule_slash_split}, \code{rule_end_anchor_query},
#'     \code{allow_end_anchor_query}, \code{allow_index_opens_folder},
#'     \code{rule_query_parameter_valueless},
#'     \code{allow_reopens_through_query},
#'     \code{rule_render_resource_blocked},
#'     \code{rule_prefix_sibling} or, for Yandex's and Bing's crawlers,
#'     \code{allow_reopens_wildcard_disallow} to check
#'     every candidate quickly, so the check
#'     read only the first ones, in line order. The message gives the counts
#'     found, checked and skipped and names the earliest skipped rule; the
#'     skipped ones may have the same problem. At most one row per check,
#'     for the whole file (no line); each row's message says which check
#'     stopped by saying what that check looks for, and ends by naming
#'     \code{\link[=robots_validate_full]{robots_validate_full()}}, which
#'     checks them all.}
#'   \item{\code{missing_user_agent} (error)}{
#'     Allow or Disallow rules exist but no line names a non-empty
#'     User-agent.}
#'   \item{\code{html_body} (warning)}{
#'     The body looks like an HTML page, not a robots.txt. The message counts
#'     the lines a robots.txt reader acts on and the other lines, which set
#'     no rule for any reader (blank and comment lines not counted) and are
#'     left out of the report unless \code{per_line = TRUE}. Such a line can
#'     still keep two User-agent groups apart. See "HTML bodies".}
#'   \item{\code{html_body_active_line} (warning)}{
#'     A line of an HTML body that at least one robots.txt reader acts on; the
#'     message names the readers and what they read the line as.}
#'   \item{\code{xml_body} (warning)}{
#'     The body starts with markup (\code{<}), such as XML, not a robots.txt;
#'     its lines are still read and reported one by one. A body that opens
#'     with a markup comment (\code{<!--}) is treated as a robots.txt that
#'     starts with a comment, so it draws no \code{xml_body}; the comment line
#'     keeps its own \code{malformed_line} row. Only the first 4,096 bytes are
#'     sniffed. A body whose reads are binary (a NUL byte, or mostly invalid
#'     UTF-8, in those bytes) draws neither \code{xml_body} nor
#'     \code{json_body}; a body cut at \code{max_bytes} is also sniffed on its
#'     stored bytes: binary bytes in the cut-off part alone do not hide markup
#'     or JSON in the readable lines.}
#'   \item{\code{json_body} (warning)}{
#'     The body looks like a JSON object or array, such as an API error, not a
#'     robots.txt; its lines are still read and reported one by one. Only the
#'     first 4,096 bytes are sniffed, and a binary read draws neither
#'     \code{json_body} nor \code{xml_body}, as described for \code{xml_body}.
#'     At most one of \code{html_body}, \code{xml_body} and \code{json_body} is
#'     reported per document, in that order of precedence.}
#'   \item{\code{utf16_or_utf32_encoding} (warning)}{
#'     A raw or fetched body is UTF-16 or UTF-32, not UTF-8 (RFC 9309 section
#'     2.3): it starts with the byte-order mark of that encoding (a UTF-32
#'     mark is tested before the UTF-16 mark it starts with), or, with no
#'     mark, its first 4,096 bytes hold at least 8 code units, 90 percent or
#'     more of them one ASCII character each, and no byte but zero, printable
#'     ASCII, tab, carriage return or line feed. The message says which
#'     basis it is; the byte
#'     pattern is a heuristic and cannot know the intended encoding. Not
#'     reported for character input.}
#'   \item{\code{no_rules} (info)}{
#'     The parser read no Allow or Disallow rule, so the document restricts
#'     nothing; when NUL bytes hide rules, \code{rules_after_nul_removal} is
#'     reported instead.
#'     Not reported for a body cut at \code{max_bytes}.}
#'   \item{\code{rules_after_nul_removal} (warning)}{
#'     The NUL bytes hide Allow or Disallow rules: with them removed, the
#'     body holds rules that the parser and Google's matcher, which both end
#'     a line at its first NUL, never read. When the parser read no rule,
#'     every NUL-free rule is counted; UTF-16 text does this, and should be
#'     re-saved as UTF-8; reported in place of \code{no_rules}. Otherwise
#'     only grouped rules (after a User-agent line) on lines the parser does
#'     not read as rules, or in a group the NUL changes, are counted; a value
#'     the NUL only shortens is not. Reported even for a body cut at
#'     \code{max_bytes}.}
#'   \item{\code{file_over_size_limit} (warning)}{
#'     The file is longer than a crawler takes. Google reads its first 512,000
#'     bytes, and the message names the last line in them: the group and rule
#'     codes above read the lines up to there and no later one, also where they
#'     speak of another crawler. The package's Bing matcher stops there too:
#'     Bing documents no limit, but Bingbot was observed to stop somewhere from
#'     500,100 to 512,000 bytes (one host, December 2026). A row on a later
#'     line says how that line is written, or what a matcher that reads it
#'     does. Yandex documents a
#'     limit of 500 KB. Claude-User was
#'     observed to fetch no page of a site whose file is over 500,000 bytes, so
#'     above that size no row says what it may fetch. No
#'     \code{wildcard_disallows_not_inherited},
#'     \code{allow_reopens_wildcard_disallow},
#'     \code{named_group_not_obeyed}, \code{user_agent_product_name},
#'     \code{bing_rule_raw_non_ascii} or \code{rule_end_anchor_query} row says
#'     to add lines that could take the file past that size, or past the 16,384
#'     Allow and Disallow lines that the package's Bing matcher reads. One per
#'     file. Not
#'     reported for an HTML body in the default view, whose rows name the
#'     readers of each line.}
#'   \item{\code{body_truncated} (warning)}{
#'     The body exceeded \code{max_bytes}; only lines before the cut were read
#'     (beside \code{compressed_body}, none was, and the row says so). The
#'     message also names, in plain words, every check skipped on such a
#'     body because lines past the cut could change its result: the codes
#'     above marked as not reported for a body cut at \code{max_bytes}.}
#'   \item{\code{acquisition_input_invalid} (error)}{
#'     An input URL could not be turned into a robots.txt origin.}
#'   \item{\code{acquisition_missing} (info)}{
#'     A 404 or 410: no robots.txt; what that means for crawling is in
#'     \code{message}.}
#'   \item{\code{acquisition_http_4xx} (warning)}{
#'     Another 4xx; \code{message} names the status and what Google, Yandex
#'     and Bing may do.}
#'   \item{\code{acquisition_http_429} (error)}{
#'     A 429 Too Many Requests, with each engine's reading in
#'     \code{message}.}
#'   \item{\code{acquisition_http_5xx} (error)}{
#'     A 5xx, with each engine's reading in \code{message}.}
#'   \item{\code{acquisition_http_protocol} (error)}{
#'     A 1xx or a status outside 100 to 599.}
#'   \item{\code{acquisition_http_other_2xx} (info)}{
#'     A 2xx other than 200, such as 203 or 204; the body is still validated.
#'     \code{message} names how Google, Yandex and Bing read the status.}
#'   \item{\code{acquisition_limit_exceeded} (error)}{
#'     A body with a 3xx status, an unknown status, or a 2xx whose libcurl and
#'     status-line statuses disagree exceeded \code{max_bytes} and was refused
#'     whole.}
#'   \item{\code{acquisition_partial_response} (error)}{
#'     A partial HTTP response was rejected.}
#'   \item{\code{acquisition_redirect_over_budget} (error)}{
#'     The redirect chain went past \code{redirect_limit}, five by default,
#'     and the fetch stopped before testing the next target. \code{message}
#'     says which of Google, Yandex and Bing stops there and which could go
#'     on, unless the limit was under five.}
#'   \item{\code{acquisition_redirect_no_location} (error)}{
#'     A 3xx named no target to follow; no engine documents what it does.}
#'   \item{\code{acquisition_redirect_loop} (error)}{
#'     A redirect led back to a URL already requested; no engine documents
#'     what it does.}
#'   \item{\code{acquisition_redirect_empty_authority} (error)}{
#'     A 3xx named a Location with an empty authority followed by a path,
#'     such as \code{https:///host/robots.txt}, which was not followed;
#'     Google was observed to crawl as if there were no robots.txt.}
#'   \item{\code{acquisition_redirect_downgrade} (error)}{
#'     An \code{https} to \code{http} redirect was refused for safety, which
#'     no engine documents doing.}
#'   \item{\code{acquisition_redirect_non_http} (error)}{
#'     A redirect to a scheme other than \code{http} or \code{https} was
#'     refused for safety.}
#'   \item{\code{redirect_past_engine_limit} (warning)}{
#'     Under a \code{redirect_limit} above five, the fetch followed more than
#'     five redirects to this file. Google stops after five and reads the
#'     site as having no robots.txt; \code{message} says what is known of
#'     Yandex and Bing.}
#'   \item{\code{redirect_other_path} (info or warning)}{
#'     The fetch redirected to another path on the same host, such as the
#'     home page; a warning when the page reached is HTML.}
#'   \item{\code{redirect_same_site} (info or warning)}{
#'     The fetch redirected to another host of the same registrable domain,
#'     such as \code{www} and the bare domain; a warning when the page
#'     reached is HTML.}
#'   \item{\code{redirect_cross_site} (warning)}{
#'     The fetch redirected to another registrable domain, whose file is
#'     applied to this host.}
#'   \item{\code{redirect_downgrade_followed} (info)}{
#'     Under \code{safety_level = "crawler"}, the fetch followed an
#'     \code{https} to \code{http} redirect, so part of the redirect chain
#'     went over plain \code{http}; \code{message} names each such hop.}
#'   \item{\code{content_type_malformed} (warning)}{
#'     The fetched response's \code{Content-Type} is not one
#'     \code{type/subtype} media type with \code{name=value} parameters (RFC
#'     9110 section 8.3.1), or holds a comma outside a quoted string, as
#'     repeated fields joined with \code{", "} do (the same media type sent
#'     twice gets advice to send one field). \code{raw_text} holds the
#'     header as received. A missing header gives no row.}
#'   \item{\code{content_type_not_text_plain} (warning)}{
#'     The fetched response's media type is not \code{text/plain} (RFC 9309
#'     section 2.3), compared ignoring ASCII case. The body is still read and
#'     validated (beside \code{compressed_body}, it was not, and the row says
#'     so); crawlers may still read it as a robots.txt.}
#'   \item{\code{content_type_charset_unsupported} (warning)}{
#'     The \code{Content-Type} declares a \code{charset} other than
#'     \code{utf-8} or \code{us-ascii} and its aliases (a nonstandard UTF-8
#'     label such as \code{utf8} included), an empty one, or two different
#'     ones. The body is read as UTF-8 regardless, without conversion (beside
#'     \code{compressed_body}, it was not read, and the row says so).}
#'   \item{\code{content_type_charset_conflict} (warning)}{
#'     The \code{Content-Type} declares \code{charset=us-ascii}, or one of its
#'     registered aliases such as \code{ascii}, over a body holding a byte of
#'     0x80 or above. Not reported for a UTF-16 or UTF-32 body, which
#'     \code{utf16_or_utf32_encoding} reports.}
#'   \item{\code{acquisition_transport_failed} (error)}{
#'     A timeout, TLS, network or malformed-response failure, with each
#'     engine's reading in
#'     \code{message}.}
#'   \item{\code{acquisition_safety_refused} (error)}{
#'     The guard refused the origin or a redirect target; \code{message}
#'     names the \code{safety_block_reason}.}
#'   \item{\code{acquisition_failed} (error)}{
#'     Any other outcome that left no body; the reason is in
#'     \code{message}.}
#' }
#'
#' @section How the checks decide:
#' For `accepted_directive_prefix`, Google's parser accepts any key that
#' starts with `allow`, `disallow` or `user-agent`, ignoring ASCII case, so
#' `DisallowAITraining: /` is read as `Disallow: /` and blocks the group's
#' crawlers, and `User-agents: *` heads a group as `User-agent: *` does.
#' RFC 9309's grammar (section 2.2) has only `user-agent`,
#' `allow` and `disallow` records, leaving other records to the crawler
#' (section 2.2.4). The message names the key as written, shortened past 64
#' bytes, states Google's reading of it, names a look-alike, invisible or space
#' character in the key by code point and byte of the key and
#' says that Bing and Yandex may read the line differently. For a Disallow key
#' it then says no crawler
#' operator documents the key as a directive, and points to a separate
#' `User-agent: __usage_ai-training` group, not stacked under another
#' User-agent line, as the AI-training opt-out.
#'
#' A Disallow key, whatever follows `disallow` in it, gets one row, whose code
#' says what the line does on Google now, read from the rules alone.
#' `accepted_directive_prefix_live` names the crawlers the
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
#' since the package's Bing matcher reads a rule in a line such as
#' `Disallow /z` for Bing's own crawlers only; for one meant to block, it
#' advises a plain `Disallow`. In a file with a
#' line that only Bing's own crawlers obey (below), a canceled or redundant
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
#' what the crawler follows. Such an Allow is one `/`, with any `*`s before and
#' after it, or a run of `*`s alone, and may end in a `$` after a `*` (`/`,
#' `/*`, `*`, `*/`, `*/*`, `/*$`, `*$`; `/$` is not one). A trailing `*` is
#' ignored (`/x` equals `/x*`, and `*` and `/*` equal `/`), `$` is not, and
#' empty values are left out. The message lists the missing `*` rules, ten at
#' most. A crawler whose rules are all explicit allow-all (an empty `Disallow:`
#' or an every-path `Allow`, as above) is not reported; an empty `Allow:` is
#' ignored, and a crawler whose groups have no other rule is reported. A crawler
#' whose merged groups disallow every path (a `Disallow` of `/`, `/*`, `*`,
#' `*/*`, `/*$` and the like, not `/$`) and hold no non-empty `Allow` is in a
#' full block: the `*` Disallows it lacks add nothing, so only its lost `*`
#' Allow rules are listed, as rules that may be meant as exceptions. An empty
#' `Allow:` does not cancel a full block.
#'
#' The package's Bing matcher can give Bingbot or AdIdxBot a `*` rule that one
#' of these three rows names, such as one below a misspelled `UserAgent: *`
#' line, or in a file with a line that only Bing's own crawlers obey (below).
#' The row then says so and keeps the rest to Google and Yandex.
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
#' always deliberate, so it is reported as info. So is a group of Disallows
#' alone beside a `*` Disallow of the whole site: a file that lets some crawlers
#' in and keeps the others out looks like that. The crawlers that ignore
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
#' shows is skipped. For Bing's and Yandex's crawlers the package's matcher for
#' them is asked too: the row gives the first of those paths that it allows by
#' an Allow of the crawler's groups and blocks by that `*` Disallow for a
#' crawler no group names, and that Allow. Google's matcher counts each `*` and
#' a final `$` in a rule's length and Yandex's does not, so the two can differ.
#' In a file with a NUL, where the row is Google's reading, a path is given for
#' such a crawler only where both matchers allow it by the same Allow. A `*`
#' Disallow the crawler loses outright is `wildcard_disallows_not_inherited`'s,
#' not this code's. When every path is reopened by an every-path Allow
#' (`Disallow: /` with `Allow: /`), the group grants everything on purpose, so
#' the row is info.
#'
#' Both rows say what to do if the group was meant to keep those paths blocked,
#' and only where the package's Google, Bing and Yandex matchers, asked about
#' the changed rules, then block them, block no path that both the crawler and a
#' crawler no group names could fetch before, and open none. To repeat a `*`
#' Disallow can take a `*` Allow with it: with `Disallow: /wp-admin/` alone,
#' `/wp-admin/admin-ajax.php` would be blocked too. An Allow of the group that
#' no `*` Disallow outranks has to be removed (the longest rule wins, and an
#' Allow wins a tie; RFC 9309 section 2.2.2). There is no such advice where the
#' group names another crawler too, where a parser groups its User-agent lines
#' another way, where the repeated lines could take the file past the smallest
#' size limit of a reader (`file_over_size_limit`), where more than ten paths
#' or Allows would have to be named, or past a fixed amount of work in a very
#' large file.
#'
#' The three wildcard codes name each crawler by its value as written. When
#' Google's matcher cuts that value (`Peer39_Crawler`, read as `Peer`), the
#' message adds a sentence naming the cut values and their lines, five at
#' most, and pointing to their `user_agent_cut` rows: on Google's matcher a
#' crawler going by the full value does not match the group the row names.
#' A merged row names only its cut values there.
#'
#' The package answers for some crawlers with a reader of their own: Bing's
#' matcher for Bingbot and AdIdxBot, Yandex's for a name that starts with
#' `Yandex`, and one each for the AI fetchers ChatGPT-User, Claude-User and
#' GoogleAgent-URLContext. It can give a crawler other rules than those of the
#' groups that name it, or match a rule otherwise. Yandex's matcher gives its
#' crawlers the groups of other names than their own too (`YandexAdditional` for
#' `YandexAdditionalBot`), or prefers one name to another (`YandexBot` to
#' `Yandex`, `YandexBot/3.0` to `YandexBot`); it ends a group at a blank or
#' comment line between two User-agent lines, and reads no misspelled
#' `UserAgent:` line. Bing's knows AdIdxBot by its name alone or before a dot or
#' a digit, not by `adidxbot/2.0`. ChatGPT-User
#' obeys `OAI-SearchBot` groups, and GoogleAgent-URLContext `Google-Extended`
#' ones.
#'
#' So the three wildcard codes leave out such a crawler when its reader gives it
#' a rule of another group or none of its own, and of one that gets only some of
#' the rules of its groups they speak as if there were no others (a line such as
#' `Disalow: /`, which Yandex's matcher does not read, blocks nothing for
#' YandexBot). `allow_all_disallow`, when it says whom a group's rules are for,
#' leaves such a crawler out unless its reader gives it all rules of its groups
#' and no others. `rule_slash_pair`,
#' `rule_slash_split`, `rule_end_anchor_query`, `allow_end_anchor_query`,
#' `rule_query_parameter_valueless`, `rule_render_resource_blocked`,
#' `allow_reopens_through_query` and `rule_prefix_sibling` ask the reader of
#' each such crawler that the group names and, for a `User-agent: *` group,
#' those of Bingbot and of Yandex's crawlers where no group names them. A row
#' that does not hold for all of them says for whom it does and for whom not,
#' and there is none where it holds for nobody. Asking counts as work too: in a
#' very long file a check can end there, and its `rule_check_stopped` row says
#' so.
#'
#' For Claude-User these checks and `allow_index_opens_folder` first try the
#' plain form of a path, with escapes such as `%24` read as the characters
#' they stand for. If that form is open, they also try the path as written.
#' Like the `claude` reader, they treat the URL as blocked if either form is
#' blocked. Near the work limit, some paths get only the plain check.
#' To check one URL, use
#' [robots_evaluate_text_v1()] with `reader = "claude"`.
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
#' `User-agent` typo among them, but for those that Bingbot and AdIdxBot
#' obey, below), and the Yandex parser joins only
#' consecutive User-agent lines, ending the group at a blank or comment line
#' or one with a colon that is not `User-agent` to it, such as a typo, and
#' skipping a line with no colon (`design/engine-disagreements.md` classes 1
#' and 1b). So a training
#' opt-out after a `*` group that holds no rule can become a Disallow for
#' every crawler, and `ai_training_token_stacked` says so, naming which
#' parsers join the lines and the line where Yandex ends the group. A line
#' of a kind the Yandex tester was not seen on, one that starts with a colon
#' or whose only colon is in a comment, is named as untested on Yandex
#' instead, and one the package's Bing
#' matcher reads as malformed (an empty name, a name outside ASCII, or no
#' colon after a recognized field name; a byte-order mark leading line 1
#' among them; `design/robotstxtbing-v2-spec.md` section 9.2) as untested on
#' Bing. In two captures (2026-12-12 and 2026-12-16), Bing's tester ended a run
#' of stacked User-agent lines at a colon-less `Disallow /x` and at a
#' colon-less `Crawl-delay 5`, and read through a line of one unknown word. The
#' package's Bing matcher ends the run at the first for Bingbot and AdIdxBot
#' only, and does as the tester did with the other two for every crawler. A
#' colon-less Disallow that is no rule to it stays untested, and the message
#' names the similar line the tester saw. (A colon-less `Disallow /x` is a rule
#' to Google, so no stack message reaches it.) `Crawl-delay` or an unknown word
#' ends the group on Bing when more words follow it on a line with no
#' colon. A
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
#' dates in `design/engine-profiles.md` section 7a. Files named `design/...`
#' on this page are in the source repository,
#' <https://gitlab.com/bart-turczynski/robotstxtr>.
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
#' `User-agent` typo among them, but for those that Bingbot and AdIdxBot
#' obey, below (`design/engine-disagreements.md` class 1; a
#' line it reads as malformed, an empty name, a name outside ASCII or no
#' colon after a recognized field name, is named as untested on Bing instead,
#' a colon-less Disallow with the similar line, as above;
#' a line with no colon ends the group there when more words follow
#' `Crawl-delay` or an unknown word, and is read through when an unknown word
#' stands alone), and a crawler on a line Bing
#' or Yandex does not read as User-agent gets nothing there, while one
#' whose break is followed by no line it reads as User-agent before the
#' rules still gets them); an info when only blank or comment lines do,
#' which Google and Bing join and Yandex's tester splits (not at a line with
#' only a form feed or vertical tab, which has no colon), counted from the
#' last line the package's Bing matcher reads as anything but User-agent,
#' blank or comment; it names only the agents since the last
#' directive, where Bing ends the group if it reads the line, and whose
#' warning names the agents before it. Both name
#' the line where Yandex ends the group: the first blank, comment or
#' directive line between, as its tester shows for blank, comment,
#' `Crawl-delay`, `Sitemap`, `Host`, `Clean-param` and unknown lines. A line
#' with no colon is skipped, as the tester does (2026-12-27 and 2026-12-30),
#' and one that starts with a colon, or whose only colon is in a comment, is
#' named as untested on Yandex instead. A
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
#' still ends it on Bing or is untested there; it
#' names Yandex as reading
#' one group only when no blank, comment or other line left does so there.
#' What Bing and Yandex give is read from the last line naming each earlier
#' agent, so an agent an earlier break cuts off is said to get nothing from
#' that engine, and agents counted but not named get no engine claim unless
#' all of them read alike. Where the engine's own parse of the file shows
#' otherwise, the message makes no such claim and gives no advice. Nor does a
#' `user_agent_joined_across_directive` message where Bing or Yandex would
#' give an agent the rules but does not read each of those lines as a rule,
#' such as a misspelled `Disalow`, or a `user_agent_joined_across_blank` one
#' where Bing or Yandex does not; it then says that not every crawler reads
#' them all. Each message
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
#' section 5e), each as it reads their lines: in a file with a line that only
#' Bing's own crawlers obey, the message says where Bingbot or AdIdxBot
#' does not follow every one of the groups, or is not blocked. Where Bing or
#' Yandex, as it parses the file, does not give the crawler the rules of those
#' groups, or the full block and the empty `Disallow:`, the message leaves that
#' engine out and gives no advice. An `empty_disallow_with_full_block` message
#' gives none either where a matcher groups the file's User-agent lines
#' otherwise than Google's. The advice on a full block and an empty
#' `Disallow:` says what to write in place of a line and never to delete it, as
#' the User-agent lines of a group left without a rule join the next group (RFC
#' 9309 section 2.2.1). A repeat is
#' reported once per later group with a rule and
#' crawler, and a line a `user_agent_joined_*`, `user_agent_cut` or
#' `wildcard_rules_not_inherited` report already owns, or a policy-token
#' line, draws nothing but still counts for later groups. Where one of these
#' groups has an `Allow` and another a `Disallow` with the identical pattern,
#' the `Allow` wins the tie for that crawler (RFC 9309 section 2.2.2). The row
#' is then a warning that names both lines, and whom the `Disallow` still
#' blocks or applies to. It says so only for the engines that merge the groups
#' and read both lines as one rule, and also on a line that a
#' `wildcard_rules_not_inherited` report owns; where the `Allow` wins for
#' every crawler of the `Disallow`'s group, `disallow_tied_by_allow` says it
#' instead. The `empty_disallow_with_full_block` warning fires
#' within one group too, where the engines split the same way, and beside an
#' Allow of some paths, which Google and Bing then leave open. An every-path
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
#' changes nothing and the line can be deleted. In a file with a line that
#' only Bing's own crawlers obey, the message gives no such advice: it says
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
#' For Bingbot and AdIdxBot, the package's Bing matcher obeys some misspelled
#' field names before a colon. As written here, in lower case or in upper case,
#' it reads `Disalow`, `Disallow-extra`, `Dissallow`, `Dissalow`, `Diasllow`,
#' `Disallaw`, `Disallowed`, `Disalowed` and `Disallawx` as `Disallow`,
#' `Allowed` as `Allow`, and `User agent` and `Useragent` as `User-agent`; only
#' as written here, `DisallowAITraining` and `Disaloww` as `Disallow`,
#' `User-agents` as `User-agent`, and `Allow` followed by U+00BA as `Allow`. It
#' also obeys a few lines with no colon: `Disallow` with one space, one tab or
#' three spaces before a path led by `/`, `Disalow` or `Allow` with one space
#' before such a path, and the line `User-agent Other`. Where an access name
#' is followed by a space or slash and then text with a colon, both crawlers
#' take the value after the first colon. For example, `Disallow /a:/b` blocks
#' `/b`. Only Bingbot reads `AllowAITraining` as `Allow`, in that case alone.
#' Only Bingbot ends a group named solely by `*` at a bare `User-agent:`
#' directly after a rule with a value. Blank and comment lines between them
#' do not count. A space or comment after the colon keeps the group open.
#' Where a bare `User-agent:` follows a `*` group, check Bingbot's reading
#' before editing. The validator gives this reminder in place of advice to
#' delete or replace lines.
#' These readings follow tests in Bing Webmaster Tools and inferences from
#' them. Other tokens use the ordinary field names. Where such a line makes
#' the two crawlers read a file otherwise, the rows about Bing read each in
#' the groups it follows and name it.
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
#' `disallow_tied_for_some` covers the Disallows this last condition leaves
#' out because of the Allow line itself. It looks at each Allow, as Google
#' reads the file, that is not written the way every reader takes one: with
#' no colon, with a field name such as `Allowed`, or with a pattern holding a
#' raw non-ASCII character, a lower-case escape, a character no URL holds, such
#' as `<`, a `$` before its end or a NUL, and at an Allow past the 512,000
#' bytes Google reads. It then asks the package's four matchers, over every
#' rule of the file, for a path the pattern matches, written as a crawler
#' sends it, and the row says only what they answered. A reader that allows
#' the path does so by that Allow; one that blocks it does so by the
#' Disallow, and does not apply the Allow to the path. With no reader on one
#' of the two sides there is no row, so a third rule that makes them agree
#' silences it. Google's and the RFC 9309 matcher are asked as every crawler
#' the group of the Allow names, and named only when all get the same answer;
#' a Disallow whose group names another crawler too gets no row. Bing's and
#' Yandex's are asked as their own crawlers (Bingbot and AdIdxBot;
#' `YandexBot`, `Yandex` and `YandexAdditionalBot`), so they are named only for
#' a group those crawlers select. Which crawlers Bing's matcher answered for
#' is part of the message, since it applies a line such as `Allow /x` for
#' those two only. A reader the message does not name has no rule in that
#' group, decides the path by another line, or applies both lines and ranks
#' the Disallow higher. A path over 60 bytes is shown cut, with its length.
#' The edit is offered only when the two lines are in one group, every reader
#' groups the User-agent lines alike, the file is no longer than 512,000
#' bytes, and every matcher named allows the path once the Allow is written
#' so; to delete the Allow is offered only when the matchers that allow the
#' path then block it. A Disallow with one of the three
#' `accepted_directive_prefix_` codes above gets no such row.
#'
#' `allow_opens_for_some` is what the same check says of an Allow whose path
#' is blocked by a Disallow with another pattern. It asks for the same paths
#' and, where a Disallow of the group or the Allow holds a `*`, for paths
#' built from the two patterns. A path no such pattern gives is not tried, so
#' an Allow with no row may still split the readers on one. Google's and the
#' RFC 9309 matcher are asked as every crawler the group of the Allow names,
#' and the group of the Disallow, as for the other row, must name no other
#' crawler: one that follows another group skips the Allow for that reason. An
#' Allow that every reader applies, but ranks differently against the
#' Disallow, is `rule_wildcard_length_split`'s.
#'
#' For `rule_wildcard_length_split`, the longest matching rule decides a path
#' on every reader, but they measure it differently. Google's matcher counts a
#' rule's bytes as written, each `*` and a final `$` among them, and the Bing
#' tester agrees; the Yandex tester counts neither (observed July 2026). The
#' package's RFC 9309 matcher counts literal characters only, by its default
#' reading: RFC 9309 does not say. A pair is a candidate when the winner
#' (Allow on a tie) changes once `*` and a final `$` are left out of both
#' lengths, and both rules match a common path, as Google's matcher reads each
#' alone. The validator builds that path from the start of one rule and the
#' rest of the other: `/shop/x.pdf` for `Disallow: /shop/` and
#' `Allow: /*.pdf$`. Two rules that meet only in an unlikely URL, such as
#' `/profiles/media/oembed.js` for `Disallow: /*/media/oembed` and
#' `Allow: /profiles/*.js$`, get no row.
#' The row needs such a path, with no dot segment, that Google's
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
#' of them decides. Where a group would be left without a rule if all of its
#' lines with such a row or a `disallow_tied_by_allow` one went, each of these
#' rows says to keep its line, or to put an empty `Allow:` in its place (a
#' repeat through a cut
#' User-agent value, below, speaks of Google alone). Of these matchers, only
#' Google's applies a line with a missing colon, a longer key or an accepted
#' typo, but for the lines Bingbot and AdIdxBot obey, above, which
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
#' only for `YandexBot`, `Yandex` or `YandexAdditionalBot`: for the first
#' two it merges only groups with the same whole value, the longest prefix of
#' `YandexBot/3.0`, and for the third it does not read the repeat's group with
#' the others.
#' When an earlier group with the
#' rule shares a whole value with the repeat's group, as `User-agent: Foo`
#' beside `User-agent: Foo` and `User-agent: 1bot` does, a matcher that
#' compares the whole value merges them too, and the row keeps the plain
#' message. A value the package's Bing matcher reads as one of its crawlers
#' (`bingbot` followed by `/`, a space, `*`, a dot or a digit, as in
#' `bingbot/2.0`; `adidxbot` followed by a dot or a digit) shares that
#' crawler's whole value here, so `bingbot` beside `bingbot/2.0` also keeps
#' the plain message. So do `YandexAdditionalBot`, `YandexAdditionalBot/`,
#' `YandexAdditionalBot/1` and `YandexAdditionalBot/1.`, which the package's
#' Yandex matcher reads as one name, and so do `YandexAdditional`,
#' `YandexAdditional/` and `YandexAdditional/1.0`. Where the bare name comes
#' second, the repeat gets no row: the matchers that compare the whole value
#' read only that second line for it.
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
#'
#' Claude-User and ChatGPT-User write a URL's query anew before they check it,
#' and both sort the parameters (see [robots_evaluation_details]). So
#' `Disallow: /page?x=1` stops neither at `/page?x=1&a=1`, while
#' `Disallow: /page?*x=1` stops both there, and matches other URLs too, such as
#' `/page?max=1`. And at `/page?x=a:b` and `/page?x=a%3Ab`,
#' `Disallow: /page?x=a:b` doesn't stop Claude-User, nor
#' `Disallow: /page?x=a%3Ab` ChatGPT-User; the two lines together stop both. No
#' row says this, and the example of a `rule_query_parameter_position` row is
#' the URL as written: `Disallow: /page?a=1` does stop both at
#' `/page?b=2&a=1`, as they check `/page?a=1&b=2`. To know the answer for one
#' URL, ask [robots_evaluate_text_v1()] with `reader = "claude"` or `"chatgpt"`.
#'
#' Groups merge here on the whole User-agent value, folded to ASCII lower
#' case, so a twin only Google's cut merge supplies keeps the row, as a
#' matcher that compares the whole value, such as the package's Yandex
#' matcher, misses the URL. A value Bing reads as one of its crawlers, above,
#' such as `bingbot/1.0`, merges with that crawler's groups, as the package's
#' Bing matcher merges them, and
#' `YandexAdditionalBot/1` with `YandexAdditionalBot`'s, as its Yandex
#' matcher does. `*`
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
#' `rule_regular_expression` checks Allow and Disallow lines in groups that
#' name a crawler. It looks for an escaped dot, a range in brackets such as
#' `[0-9]` or `[a-z]`, or a choice such as `(a|b)` in the path. A dot before a
#' star alone is not enough. In `/name.*` and `/search/.*`, the dot can be
#' literal. The check skips ordinary query parameters such as `filter[price]=`.
#'
#' It checks patterns of up to 500 printable ASCII bytes that start with `/`
#' or `*`. It reports a rule only if the package's Google, Bing, Yandex and
#' RFC 9309 matchers all miss a path that fits the apparent intent. The
#' warning explains which text crawlers read literally. Changing the pattern
#' can change which URLs crawlers may fetch.
#'
#' The following checks skip lines with these shapes to avoid giving advice
#' that assumes an ordinary pattern. They are `rule_end_anchor_query`,
#' `allow_end_anchor_query`, `rule_slash_split`, `allow_opens_for_some`,
#' `query_slash_encoded`, `rule_query_parameter_position` and
#' `rule_query_parameter_valueless`. A rule that gets `rule_cut_by_nul` gets
#' no regular expression warning. For a body cut at `max_bytes`, the check
#' covers the lines read.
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
#' the package's Bing matcher reads as one of its crawlers (`bingbot/2.0`)
#' merging with that crawler's name, and one its Yandex matcher ranks
#' with `YandexAdditionalBot` (`YandexAdditionalBot/1`) with that, so a pair
#' only Google's cut merge forms gets no row; `rule_slash_split` is
#' reported only where the whole-value merge and Google's merge give the
#' same decisions and, for an Allow, deciding lines. A body cut at
#' `max_bytes` gets `rule_slash_pair`, which a later line cannot undo, but
#' not `rule_slash_split`, which a later Allow could change. Both checks read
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
#' read), and so is one with a `=` after a `*` in its last segment
#' (`/*logged_in=1$`), since the `*` also stands for the `?` of a URL such as
#' `/page?logged_in=1`, so the rule already ends in a query parameter
#' (`/page=2$` has no `*` there and is read, and so is `/*a=1?$`, which blocks
#' an empty query only), and so is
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
#' The row names the fix: keep the
#' rule and add the same pattern with `?` in place of the final `$`
#' (`Disallow: /*.pdf?` for `/*.pdf$`), or, for a value ending in `?$`, the
#' pattern without its `$` (`Disallow: /x?`). The added line blocks every
#' query on the path except those an Allow still opens (beside
#' `Allow: /x?special`, `/x?special` stays allowed) and leaves the paths the
#' `$` kept open
#' (`/x.pdf.bak`) as they were. Its value is the rule's value as written, with
#' the blanks and comment around it dropped, when that is printable ASCII, and
#' the canonical value otherwise, and its key is always `Disallow`. A line past
#' 40 bytes is not cut, which would drop its `?`: the row gives the pattern
#' in words instead. The sentence ends the check's own text,
#' before the note on the group's crawlers and the NUL sentence. A row
#' listing several rules names each line once, with the rules it serves
#' (`'Disallow: /a?' for lines 2 and 3`); past five rules, or where
#' a listed rule has no line to show, it gives the pattern once. A rule
#' that gets `rule_cut_by_nul` gets no line, since what the file meant past
#' the NUL is unknown, and a row of such rules alone names none. No row names
#' a line in a file that the lines of all these rows could take past 500,000
#' bytes, the smallest size limit of a reader (`file_over_size_limit`). A line
#' is named where Google's matcher, reading the merged rules of a crawler the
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
#' in `?$` says that each blocks only the URL with an empty query. Claude-User
#' checks a URL whose parameters all have no value (`/x?flag`) as the one
#' without a query, `/x`, so `Disallow: /x?` does not stop it there; the row for
#' a rule that ends in `?$` says so where the group names it. The
#' package's tests add each line to the group and check on
#' Google's matcher that every query URL the row shows becomes disallowed
#' and that only URLs the added pattern matches change.
#'
#' `allow_end_anchor_query` reads an Allow for one literal path: led by `/`,
#' with no `*` and no `?`, and ending in its only `$`. The path is that value
#' without the `$`, and the query is `?x=1`, then `?y=2`, then `?z=3`, where an
#' earlier one comes out otherwise. A Disallow for the whole site is `/`, `*`,
#' `/*` and the like. Where a rule about queries (`Disallow: /*?`) or about a
#' part of the site (`Disallow: /search` with `Allow: /search$`) decides, there
#' is no row, as the file then says on purpose what the note would say. A path
#' with a `.` or `..` segment, or one no URL carries, is left out, as for
#' `rule_end_anchor_query`. For Claude-User the Allow opens the path with
#' parameters that all have no value too (`/?flag`), as it checks that URL as
#' the one without a query; the row says so where the group names it.
#'
#' `allow_index_opens_folder` reads an Allow whose last part starts with
#' `index.htm`. Its folder is the value up to the last `/`, asked for as a path
#' with each run of `*` written `x`. The row names Google's matcher and the
#' package's Bing matcher where each opens the folder by this Allow for
#' every crawler of the group it is asked for (Bingbot or AdIdxBot on Bing),
#' and the RFC 9309 matcher, asked for the same names but Google's own
#' crawlers, and Yandex's where they block it for all of theirs. Claude-User is
#' named where it follows the group, and ChatGPT-User only where the group
#' names `OAI-SearchBot`. The row says what to add
#' to open the folder for every reader, `Allow: /d/$`, only where the folder
#' has at most 60 characters, each a letter, a digit, `-`, `_`, `.` or `/`, and
#' no part that starts with `index.htm`. The rule was tried first: with it,
#' every reader of the group's crawlers opens the folder, Bing's included.
#' Claude-User asks for `/d/` as `/d`, so it can need a second rule,
#' `Allow: /d$`, which opens `/d` for the others too. For any other folder the
#' row gives no advice, nor in a file over 160,000 bytes, which the added rules
#' could take past the size limit of a reader.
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
#' row. The code is a warning by choice, not because files often have this
#' shape. The pairs
#' of each Allow are read in line order up to the first that holds on both
#' merges, or else the first that holds on Google's, within a fixed amount
#' of work; an Allow shorter than a Disallow cannot win over it. Google's
#' matcher and the package's Yandex matcher both give a tie to the Allow, but
#' the Yandex matcher does not count a `*`, so there the lengths differ: such
#' an Allow can lose where Google's matcher lets it win. An Allow such as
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
#' maps. Such a rule gets no `rule_end_anchor_query`, as `/*.js$` with a line
#' beside it would block more of these files. One such as `/*.json?v=*` can
#' also get `rule_query_parameter_position`; both rows stand. A body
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
#' `rule_end_anchor_query`, `allow_end_anchor_query`,
#' `rule_query_parameter_valueless`,
#' `allow_reopens_through_query`, `rule_render_resource_blocked`,
#' `rule_prefix_sibling`,
#' `user_agent_groups_same_rules` and the AI-training codes follow Google's
#' reading: the parser and Google's matcher end a line at its
#' first NUL, so each such message says it is Google's reading, unless every
#' NUL sits in a comment. `user_agent_cut` runs too; its message already names
#' Google's matcher. So do `disallow_tied_for_some` and `allow_opens_for_some`,
#' whose messages name each matcher they speak of.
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
#' @seealso [robots_validate_text()], [robots_inspect_user_agents()]
#' @name robots_validation_codes
NULL

#' @rdname robots_validate_text
#' @param robots_txt A single non-missing character string or a raw vector.
#' @param source_id A single non-empty character string identifying the supplied
#'   document. Defaults to `"supplied"`.
#' @param per_line `FALSE` (default) gives one summary row for a code with
#'   more than ten rows of one severity in a document, and leaves out the
#'   lines of an HTML page that set no rule for any reader; `TRUE` gives every
#'   row. For Cloudflare's text, `TRUE` also gives the Content-Signal warning
#'   its own row, which can change `validation_status`.
#'   See "Many rows of one code" and "HTML bodies" in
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
#'   `read` (`YYYY-MM-DD`), `note`, `status` (`current` by default, `retired`
#'   or `unconfirmed`), `role` (`target` by default, or `silent` to suppress
#'   spelling suggestions) and `purpose` (`unknown` by default, or distinct
#'   values separated by `|` from `search`, `training`, `user-triggered`,
#'   `control`, `seo`, `news`, `archiving`, `monitoring` and `advertising`).
#'   Silent tokens may contain single spaces.
#'   Missing values take the defaults. Inspection reports these annotations
#'   offline. Near-miss messages include the suggested name's known purposes.
#'
#' @return An S3 object of class `robots_validations`: a list of three data
#'   frames.
#'
#' `map` has one row per URL, or the one row of the text you gave:
#' * `input_id`, `url`, `source_id`, `robots_url`: the URL's position, the URL,
#'   and the document that belongs to it.
#' * `http_status`, `fetch_outcome`, `error_stage`, `error_class`,
#'   `error_message`: how the fetch ended.
#' * `validation_status`: the worst finding, as in `documents`.
#'
#' `documents` has one row per document:
#' * `source_id`, `source_type`, `robots_url`, `effective_url`, `http_status`,
#'   `fetch_outcome`: where it came from.
#' * `validation_status`, `profile`: `"valid"`, `"warning"`, `"error"` or
#'   `"not_validated"`, and the parser it was read as.
#' * `byte_size`, `line_count`, `active_line_count`, `malformed_lines`: its
#'   bytes, its lines, those that are neither blank nor a comment, and those
#'   that could not be read as a key and a value.
#' * `recognized_directives`, `unknown_directives`, `user_agent_directives`,
#'   `allow_directives`, `disallow_directives`, `sitemap_directives`,
#'   `unsupported_directives`: how many lines hold each kind. An unsupported
#'   one, such as `Crawl-delay`, is known but not used, and counts as
#'   recognized.
#' * `encoding`, `encoding_signature`, `encoding_signature_basis`, `has_bom`,
#'   `nul_byte_count`, `final_newline`: the facts about its bytes, described
#'   below.
#' * `max_bytes`, `body_truncated`, `limit_exceeded`: the size limit, and
#'   whether the body was cut at it.
#' * `diagnostic_count`, `warning_count`, `error_count`: the rows in
#'   `diagnostics`.
#'
#' `diagnostics` has one row per finding: `source_id`, `input_id`, `line`,
#' `severity`, `code`, `directive`, `raw_text` (the line) and `message`.
#'
#' @examples
#' report <- robots_validate_text(
#'   "user-agent: *\ndisallow: /private\n"
#' )
#' report$documents
#' report$diagnostics
#'
#' # The most severe rows first, each kind in the order of the lines.
#' found <- report$diagnostics
#' severity <- match(found$severity, c("error", "warning", "info"))
#' found[order(severity, found$line), c("line", "severity", "code")]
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
#' thirteen checks that [robots_validate_text()] reads within a fixed amount
#' of work (`disallow_tied_for_some` with `allow_opens_for_some`,
#' `duplicate_rule` with `disallow_tied_by_allow`,
#' `rule_wildcard_length_split`, `rule_slash_pair`, `rule_slash_split`,
#' `rule_end_anchor_query`, `allow_end_anchor_query`,
#' `allow_index_opens_folder`, `rule_query_parameter_valueless`,
#' `allow_reopens_through_query`, `rule_render_resource_blocked`,
#' `rule_prefix_sibling`, and `allow_reopens_wildcard_disallow` for Yandex's
#' and Bing's crawlers) with no limit.
#' Where [robots_validate_text()] gives a `rule_check_stopped` row, this
#' function gives no such row and reads every candidate, so it gives the
#' rows the limit skipped. A `user_agent_near_miss` row that says only part of
#' a long file was tried is also settled here, by trying every path. Below the
#' limits both give the same result. Above them, the other checks' rows and the
#' map are the same, but for a `wildcard_rules_not_inherited` row, which lists
#' the `*` rules that no other row names. The document row's `diagnostic_count`
#' counts the rows each function gives.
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
  source_id <- validate_source_id(source_id)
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
#' failure, or a limit of robotstxtr's own, which the message then says) and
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
#' rows then say the body was not read as rules. \pkg{ssrfr} unpacks one layer
#' of gzip, so this happens when the server served gzip bytes with no
#' `Content-Encoding` at all, as a `.gz` file served as the robots.txt, or
#' packed the body twice and named one layer. The response's `Content-Encoding`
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
#'   [robots_validate_text()] describes the columns.
#'
#' @examples
#' # A refused origin is never fetched, so its document is not validated.
#' # This runs offline.
#' refused <- robots_validate_url("http://169.254.169.254/latest")
#' refused$documents[c("source_id", "validation_status")]
#'
#' if (interactive()) {
#'   # A live fetch of https://example.com/robots.txt, then validation.
#'   fetched_validation <- robots_validate_url("https://example.com/private")
#'   fetched_validation$documents
#' }
#'
#' @seealso [robots_validate_text()] for supplied bytes and [robots_fetch()] for
#'   acquisition without document validation.
#' @export
robots_validate_url <- function(url, timeout = 10, max_bytes = 524288L,
                                fetch_user_agent = NULL,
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
  # The limits as used, read from the arguments as robots_fetch() read them.
  attr(validations, "redirect_limit") <- validate_redirect_limit(redirect_limit)
  attr(validations, "connect_timeout") <- effective_connect_timeout(
    validate_connect_timeout(connect_timeout), timeout
  )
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
  if (display_has_rows(documents)) {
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
  if (display_has_rows(documents) || display_has_rows(x$diagnostics)) {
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
# A line only Bing's own crawlers read, for its field name or missing colon,
# goes to columns of their own, `bingbot` and `adidxbot`, not to `bing`
# (html_bing_lines()).
# `sitemaps`: the lines whose Sitemap value the validator accepts. `views`:
# engine_views() of the body.
# `stored_size` and `cut` (the body was cut at max_bytes) decide whether the
# file is over Claude's refusal limit, where no rule applies, or, when
# fetched, over the size past which Yandex ignores the file. `http_status` (NA
# for supplied text) drops the readers that do not use a body so served.
html_active_lines <- function(bytes, groups, sitemaps, stored_size,
                              cut = FALSE, http_status = NA_integer_,
                              views) {
  over <- function(limit) stored_size > limit || (cut && stored_size >= limit)
  google <- html_google_view(bytes, groups, sitemaps)
  decoded <- reader_body_v1(bytes, "claude")
  claude <- if (identical(decoded, bytes)) {
    google
  } else {
    html_google_view(decoded, google_body_reading(decoded)$groups)
  }
  used <- c(
    list(google = html_line_kinds(
      c(google$agents$line, google$rules$line, google$sitemap),
      c(rep("user-agent", nrow(google$agents)), google$rules$type,
        rep("sitemap", length(google$sitemap)))
    )),
    html_bing_lines(views),
    list(
      yandex = html_yandex_lines(views("yandex")$native),
      rfc9309 = html_rfc9309_lines(views("rfc9309")$native),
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
    unused <- c(unused, intersect(c("bingbot", "adidxbot"), names(used)))
  }
  used[unused] <- list(character())
  lines <- sort(unique(as.integer(unlist(lapply(used, names),
                                         use.names = FALSE))))
  out <- vapply(used, function(view) {
    unname(view[match(lines, as.integer(names(view)))])
  }, character(length(lines)))
  matrix(out, nrow = length(lines), ncol = length(used),
         dimnames = list(as.character(lines), names(used)))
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
html_google_view <- function(bytes, groups, sitemaps = integer()) {
  read <- google_body_inside(google_body_line_ranges(bytes))
  inside <- function(line) read[line]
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

# The lines of Bing's own parse inventory that it uses, from `views`
# (engine_views()), as a list of views to join as html_active_lines() does. A
# body its parser refuses has none. Where its own crawlers obey no line of
# the file that others do not, that is one view, `bing`. Where one does
# (bing_crawler_inventories()), Bingbot and AdIdxBot are read each on its own,
# in the groups it selects, and any other token on the canonical reading;
# `bing` then holds the lines the canonical reading uses too, and `bingbot`
# and `adidxbot` those only that crawler uses.
html_bing_lines <- function(views) {
  native <- views("bing")$native
  crawlers <- bing_crawler_inventories(views)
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
# naming one of Bing's crawlers with a suffix (`bingbot/2.0`) counts too.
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

# The rule lines each of Bing's crawlers follows (`views`, engine_views()), or
# NULL where neither reads the file apart (bing_crawler_inventories()), as
# html_bing_crawler_lines() gives them: `own`, by
# its own reading, and `exact`, as if it read the file as any other token. A
# User-agent line only it obeys can take a rule from a crawler, so a line in
# `exact` may be missing from `own`. `dropped`: the rule lines it reads in no
# group it selects.
bing_crawler_follows <- function(views) {
  crawlers <- bing_crawler_inventories(views)
  if (is.null(crawlers)) {
    return(NULL)
  }
  canonical <- views("bing")$native
  agents <- canonical$groups$group_agents
  # The groups holding a value that `test` accepts, by their start lines.
  holding <- function(test) {
    canonical$groups$line[vapply(agents, function(values) {
      any(vapply(values, test, NA))
    }, NA)]
  }
  lapply(crawlers, function(own) {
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

# The lines of Yandex's own parse inventory `native` that it uses. Its
# matcher reports an empty Disallow as the rule that allows a URL, and skips
# an empty Allow.
html_yandex_lines <- function(native, any_group = FALSE) {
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
    nchar(google_body_agent_tokens(values), "bytes") == lengths(values)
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

# The lines the RFC 9309 matcher uses, `used` (rfc9309_matcher_lines()).
html_rfc9309_lines <- function(used) {
  html_line_kinds(
    c(used$agents, vapply(used$rules, `[[`, integer(1L), "line")),
    c(rep("user-agent", length(used$agents)),
      vapply(used$rules, `[[`, "", "type"))
  )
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
                                    reach = NULL,
                                    budget = NULL,
                                    per_line = FALSE,
                                    extra_crawlers = NULL) {
  # `per_line`: keep every row of a code however many there are; FALSE gives
  # summarize_bulk_rows()'s one row for many (ROBO-nvifltak) and, on an HTML
  # body, html_body_kept()'s rows only (ROBO-xwldycai).
  # `budget` is the work budget of the thirteen checks that stop at one and
  # say so in a rule_check_stopped row: NULL gives each its default
  # (slash_budget(), rule_length_budget()), Inf none (robots_validate_full(),
  # ROBO-zaefexrc). Inf also lifts the near-miss rows' limits
  # (user_agent_near_miss_compare()).
  # `reach`: how far each engine would have followed the fetch's redirects
  # (source_redirect_reach()); NULL for a body with no chain.
  # `extra_crawlers`: the caller's own crawler names for the near-miss
  # rows (ROBO-zinrdljp), as validate_extra_crawlers() returns them.
  # A compressed body (ROBO-rozvglkd) is not read as lines at all: its bytes
  # would give noise rows and a false no_rules. It gets one error and the
  # acquisition rows only.
  compressed <- compressed_body_signature(bytes, cut = body_truncated)
  if (!is.null(compressed)) {
    return(compressed_body_validation(
      compressed, bytes, source_id, source_type, robots_url,
      effective_url, http_status, fetch_outcome, max_bytes, body_truncated,
      reach
    ))
  }
  # The stages on the bytes `body`, in the order they add rows
  # (R/validation-stages.R).
  read <- function(body) {
    doc <- validation_document(body, bytes, body_truncated, budget, per_line)
    log <- validation_log(doc$raw_lines)
    report_bytes(doc, log)
    known <- validation_known_findings(doc)
    directives <- report_directives(doc, known, log, robots_url)
    run_group_rule_checks(doc, known, log$add,
                          fetched = source_type != "supplied", budget = budget,
                          extra_crawlers = extra_crawlers)
    whole <- report_whole_file(doc, directives, log, raw_input, http_status)
    for (row in validation_acquisition_rows(doc$bytes, max_bytes,
                                            body_truncated, fetch_outcome,
                                            http_status, reach)) {
      log$add(NA_integer_, row$severity, row$code, NA_character_, row$message)
    }
    list(doc = doc, directives = directives, whole = whole,
         rows = log$frame(source_id))
  }
  # A 2xx body cut at max_bytes (RFC 9309 section 2.5, ROBO-ldpahknv) is
  # validated up to its last complete line: the partial line after it is not
  # the site's. `byte_size` stays the stored size; the file's real end was
  # never read, so `final_newline` is NA.
  found <- read(readable_body(bytes, body_truncated))
  doc <- found$doc
  directives <- found$directives
  whole <- found$whole
  rows <- found$rows
  # A line that lists several crawlers names one at most, so the rows that go
  # by its names are left out (R/validate-several-names.R, #267).
  lists <- user_agent_list_lines(doc$groups$agents)
  if (nrow(lists) > 0L) {
    renamed <- read(user_agent_lists_renamed(doc, lists$line))
    rows <- rows_without_lists(rows, renamed$rows, lists)
  }
  if (doc$groups$bing_bare) {
    rows <- bare_agent_cautions(rows, lists$line)
  }
  if (!per_line) {
    rows <- trim_validation_rows(rows, whole$html, directives)
  }
  document <- data.frame(
    source_id = source_id,
    source_type = source_type,
    robots_url = robots_url,
    effective_url = effective_url,
    http_status = as.integer(http_status),
    fetch_outcome = fetch_outcome,
    validation_status = validation_status(rows),
    profile = robots_validation_profile,
    validation_counts(doc, directives$unsupported),
    validation_encoding(doc, whole$wide, raw_input),
    max_bytes = as.integer(max_bytes),
    body_truncated = body_truncated,
    limit_exceeded = body_truncated,
    diagnostic_count = nrow(rows),
    warning_count = sum(rows$severity == "warning"),
    error_count = sum(rows$severity == "error"),
    stringsAsFactors = FALSE
  )
  list(document = document, diagnostics = rows)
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
                                        reach = NULL,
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
               status_engine_readings("status_other_2xx", reach), "."),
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
  if (compressed_body_zlib_header(bytes) &&
        (compressed_body_stored_block(bytes) ||
           !compressed_body_text(bytes, cut))) {
    return("zlib")
  }
  NULL
}

# Whether a body starts with the two bytes of a zlib header.
compressed_body_zlib_header <- function(bytes) {
  length(bytes) >= 2L && bytes[[1L]] == as.raw(0x78) &&
    bytes[[2L]] %in% compressed_body_zlib_flags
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

# The number of lines google_body_split() finds, counted without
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
                                       body_truncated, reach = NULL) {
  rows <- c(
    list(list(severity = "error", code = "compressed_body",
              message = compressed_body_message(format))),
    validation_acquisition_rows(bytes, max_bytes, body_truncated,
                                fetch_outcome, http_status, reach,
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
# and no malformed `%`; `[` and `]` only around the host (section 3.2.2). The
# parser cuts the line at its first `#`, so the
# value never holds a fragment. The parser %-escapes a non-ASCII byte in the
# value it hands R, so `raw_values` (each value's bytes as the parser read
# them, from google_body_raw()) is read for one.
rsl_license_uri <- function(value, raw_values) {
  ascii <- vapply(raw_values, function(bytes) {
    !any(as.integer(bytes) > 0x7fL)
  }, logical(1L))
  # `sub` holds the characters of a user, a port and a registered name.
  sub <- "A-Za-z0-9._~!$&'()*+,;=:-"
  of <- function(set) sprintf("([%s]|%%[0-9A-Fa-f]{2})*", set)
  authority <- paste0("//(", of(sub), "@)?(\\[[0-9A-Za-z:._~-]+\\](:[0-9]*)?|",
                      of(sub), ")(?=[/?]|$)")
  ascii & grepl(paste0("^[A-Za-z][A-Za-z0-9+.-]*:(", authority, "|(?!//))",
                       of(paste0("/?@#", sub)), "$"),
                value, perl = TRUE, useBytes = TRUE)
}

# One row per License line (ROBO-ahqpndzq; design/engine-profiles.md section
# 7b), as list(line, severity, message), computed at once for the
# file. RSL 1.0 section 4.4 scopes a License line by placement under RFC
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
           "byte, malformed %-escape, or bracket outside the host.")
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

# The User-agent groups of a document, with what the validator adds to
# Google's reading of it. `reading` is a google_body_reading(), `raw_lines`
# its lines' bytes by number. Returns the three data frames of
# google_body_groups(), `groups`, `agents` and `rules`, with these columns
# added to `agents`:
# - `name`: the value as written, ASCII-safe as `raw_text` renders it, for
#   messages that name the agent: the cut token is Google's reading only
#   (ROBO-txnzyugl).
# - `uncut`: the merge key of a matcher that compares the whole value: `key`,
#   except on a cut line, where it is the full value folded to ASCII lower
#   case, written as `#` and hex bytes (ROBO-qwfoyouo).
# - `value`: the value as the parser kept it, its bytes unchanged, less a
#   character the line buffer split when the value reaches the buffer; read
#   for look-alike characters (ROBO-wtixhwlo).
# - `hidden`: FALSE here; TRUE for a line whose value holds a second directive
#   key, set by hidden_directive_groups() (ROBO-bkzqgvai), as are the next
#   three for such a line.
# - `misnamed`: FALSE here; TRUE where the token runs on into the key,
#   `ExampleBotAllow:`, so no row names it as a crawler.
# - `crawler`: the name a row gives the crawler: `name` here; the token Google
#   reads for a hidden line, `Foo` for `Foo Disallow: /x`, where a row quoting
#   the line keeps `name`.
# - `noted`: a row of its own states the cut, for other rows to point to:
#   `cut` here; FALSE for a line past Google's window.
# - `yandex_agent`: Yandex reads the line as User-agent (yandex_agent_lines()).
# and these elements beside the data frames:
# - `bing`: how the package's Bing matcher reads each line for a token other
#   than Bing's own crawlers (bing_inventory_kinds()); NULL, with
#   `bing_unavailable` TRUE, where Bing's parser refuses the body at a limit.
# - `bing_crawlers`: the same for Bingbot and AdIdxBot, where the kind or group
#   of a line differs for one of them, else NULL.
# - `yandex_malformed`: the lines Yandex reads as malformed, and which of them
#   it skips (yandex_malformed_lines()).
# - `n_lines`: the number of `raw_lines`.
# `yandex_agent` and the first four come from the other readers' own parses,
# `views` (engine_views()).
validation_groups <- function(reading, raw_lines, views) {
  groups <- reading$groups
  agents <- groups$agents
  parsed <- reading$parsed
  rows <- parsed[match(agents$line, parsed$line), , drop = FALSE]
  bytes <- lapply(rows$value, charToRaw)
  agents$name <- vapply(bytes, render_validation_line, "")
  agents$uncut <- validation_uncut_keys(bytes, agents$key, agents$cut)
  agents$value <- lookalike_agent_values(rows, bytes, raw_lines)
  # Set by hidden_directive_groups() for a line whose value holds a second
  # directive key (ROBO-bkzqgvai).
  agents$hidden <- logical(nrow(agents))
  agents$misnamed <- logical(nrow(agents))
  agents$crawler <- agents$name
  agents$noted <- agents$cut
  groups$agents <- agents
  add_native_kinds(groups, raw_lines, views)
}

# `groups` (validation_groups()) with what Bing's and Yandex's own parses, in
# `views` (engine_views()), make of the lines `raw_lines`.
add_native_kinds <- function(groups, raw_lines, views) {
  groups$agents$yandex_agent <-
    groups$agents$line %in% yandex_agent_lines(views("yandex")$native)
  kinds <- lapply(c(bing = "bing", bingbot = "bingbot", adidxbot = "adidxbot"),
                  function(reader) views(reader)$kinds)
  own <- kinds[c("bingbot", "adidxbot")]
  # A bare User-agent can leave Bingbot's following rules in no group
  # even when every line has the same kind for all three readings.
  if (all(vapply(own, identical, NA, kinds$bing)) &&
        identical(views("bingbot")$native$rules$group_id,
                  views("bing")$native$rules$group_id)) {
    own <- NULL
  }
  # list() keeps a NULL as an element, so `$bing` never partially matches.
  c(groups, list(bing = kinds$bing, bing_crawlers = own,
                 bing_unavailable = is.null(kinds$bing),
                 bing_bare = length(views("bingbot")$bare$line) > 0L,
                 yandex_malformed = yandex_malformed_lines(
                   views("yandex")$native, raw_lines
                 ),
                 n_lines = length(raw_lines)))
}

# The merge key of a cut value, `value` in ASCII lower case: `#` and its bytes
# in hex.
uncut_key <- function(value) {
  paste0("#", paste(as.character(charToRaw(value)), collapse = ""))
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
# sentence, and is a warning where its `warn` holds (ROBO-frmysrfv). A line
# that lists several names gets a warning of its own
# (user_agent_list_messages(), #267), for which `size` is the file's size, or
# Inf where that is unknown, and `bare` is its groups' `bing_bare`.
user_agent_cut_rows <- function(agents, has_global, global_groups,
                                over_window = FALSE,
                                global_read = has_global,
                                whole_value = NULL, size = 0L,
                                bare = FALSE) {
  all_agents <- agents
  agents <- agents[agents$noted & !agents$hidden, , drop = FALSE]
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
  # A crawler of Bing's or Yandex's: the package's own matcher for it says.
  own <- agent_own_matcher_clause(agents$value, agents$key)
  cut_effect$effect[!is.na(own)] <- paste0(user_agent_cut_kept_sentence(),
                                           own[!is.na(own)])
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
  message <- user_agent_cut_rfc_once(
    message, sum(agent_value_ignored(
      all_agents$value[all_agents$noted]
    ))
  )
  several <- user_agent_lists_names(agents$value)
  if (any(several)) {
    message[several] <- trimws(paste(
      user_agent_list_messages(agents$value[several], token[several], size,
                               bare),
      lookalike[several]
    ), "right")
  }
  check_rows("user_agent_cut", agents$line, message,
             severity = ifelse(decided$warn | several, "warning", "info"))
}

# Google's crawlers that ignore `*` (google_crawler_tokens_v1(),
# "exact_only") and that no User-agent line of each row's group (`group`;
# `all_agents`, every User-agent line) reads, for the exceptions of the
# kept fallback and the `*`-led tail (ROBO-ipzkxzhg): `crawlers` names them
# ("Google's crawler that ignores `*` (AdsBot-Google)", plural for more, ""
# for none) and `one` says whether one is left. In a body over Google's
# 512,000 bytes (`over_window`) a line of the group may lie past what Google
# reads, so none is left out.
user_agent_cut_ignore_star <- function(group, all_agents,
                                       over_window = FALSE) {
  table <- google_crawler_tokens_v1()
  ignore_star <- table$crawler_token[table$group_selection == "exact_only"]
  folded <- ascii_lower(ignore_star)
  # Once per group, with the lines sorted into groups in one pass, so the
  # cost stays linear in the lines (#218).
  each <- unique(group)
  at <- match(group, each)
  own <- if (over_window) {
    rep(list(character()), length(each))
  } else {
    unname(split(all_agents$key, factor(match(all_agents$group, each),
                                        levels = seq_along(each))))
  }
  missed <- lapply(own, function(keys) ignore_star[!folded %in% keys])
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
  list(crawlers = crawlers[at], one = lengths(missed)[at] == 1L)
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
#   (google_body_agent_tokens(): "*", a token, or "" for none); NA when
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
  repaired[known] <- google_body_agent_tokens(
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
  reading <- google_body_agent_tokens(bytes)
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
  rest <- value[(run + 2L):length(value)]
  lead <- ascii_lower(reading)
  if (lead == "mozilla" && rest[[1L]] %in% charToRaw("0123456789")) {
    return(TRUE)
  }
  !lead %in% ascii_lower(listed) && user_agent_version_comment(rest)
}

# Whether raw bytes start with a version, up to an ASCII blank or `(`, then
# optional blanks and `(`.
user_agent_version_comment <- function(bytes) {
  blanks <- as.raw(c(0x09, 0x20))
  end <- match(TRUE, bytes %in% c(blanks, as.raw(0x28)))
  if (is.na(end) || end == 1L) {
    return(FALSE)
  }
  after <- bytes[end:length(bytes)]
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
  # the crawler that group, not this one through its `*` line. So a key in
  # two groups (`shared`) is always named elsewhere, and any other key only
  # where its one group is not the row's. One pass over the lines (#218).
  first <- all_agents$group[match(all_agents$key, all_agents$key)]
  shared <- all_agents$key[all_agents$group != first]
  elsewhere <- function(token) {
    at <- match(token, all_agents$key)
    !over_window & !is.na(token) & !is.na(at) &
      (token %in% shared | all_agents$group[at] != group)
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

# How the package's Yandex matcher selects a group for each crawler `token`
# of its own that a browser-style value names, and that the value is no such
# name.
user_agent_cut_yandex_says <- function(token) {
  ifelse(
    ascii_lower(token) %in% yandex_tokens("ranked_names_only"),
    paste0("Yandex matcher selects a group only when its value is one of the ",
           "names it lists, such as `YandexAdditionalBot/1.0`, which this ",
           "value is not"),
    paste0("Yandex matcher selects a group only when its value is a prefix ",
           "of `YandexBot/3.0`, which this value is not")
  )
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
# design/ai-reader-validation-rules.md). Bing compares the whole value;
# Yandex's crawlers select a group by a prefix or by listed names
# (user_agent_cut_yandex_says()), and no browser-style value is either: its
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
  how <- ifelse(bing, "Bing matcher compares the whole value",
                user_agent_cut_yandex_says(embedded))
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
# lines such a reader ignores, `ignored` in all, so a file of many cut lines
# does not repeat it.
user_agent_cut_rfc_once <- function(message, ignored) {
  clause <- user_agent_cut_unknown_clause()
  holds <- grep(clause, message, fixed = TRUE)
  if (length(holds) == 0L) {
    return(message)
  }
  others <- ignored - 1L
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
# corrected; else info. Always info for a retired name (owner, 2026-12-02),
# for one its company does not confirm (#157) and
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
# every path; and a body Bing's parser refuses. Where correcting the value
# changes which lines are read, the row is info and says that what it changes is
# not stated (google_body_edit_moves(), #244). `lines`: where each line of
# `bytes` is and whether Google reads it. `budget`: Inf tries every path
# (robots_validate_full()).
user_agent_near_miss_rows <- function(groups, raw_lines, bytes, lines,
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
    unstated = unstated, where = NA_character_, read = TRUE, past = FALSE,
    bingbot = FALSE, moves = FALSE, path = NA_character_, opens = NA,
    partial = FALSE, stringsAsFactors = FALSE
  )
  ask <- which(is.na(unstated) & !ignoring)
  if (length(ask) > 0L) {
    effect[ask, ] <- user_agent_near_miss_effect(
      groups, raw_lines, bytes, at[ask], reader[ask], lines, budget
    )
  }
  status <- crawlers$status[crawler]
  warn <- status == "current" & !is.na(effect$opens) & !effect$opens
  check_rows(
    "user_agent_near_miss", agents$line[at],
    user_agent_near_miss_message(
      agents$name[at], token, crawlers$operator[crawler],
      crawlers$purpose[crawler], status, ignoring,
      reader, effect, ifelse(kind == "google", nul_reading, "")
    ),
    severity = ifelse(warn, "warning", "info")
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
# (`truncated`) the rest may name ClaudeBot, which the advice says. No row
# says to add a line where the file, of `size` bytes, could pass a reader's size
# limit with those of all rows added (lines_fit_size_limits(), #229).
user_agent_product_name_rows <- function(agents, raw_lines,
                                         near_miss = integer(),
                                         truncated = FALSE, size = 0L) {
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
  fits <- lines_fit_size_limits(size, rep("User-agent: ClaudeBot",
                                          length(line)))
  check_rows(
    "user_agent_product_name", line,
    paste0(
      "`Claude` is a product name; the crawler is called `ClaudeBot`.",
      if (length(crawler) > 0L) {
        sprintf(" The file also names `ClaudeBot`, at line %d.", crawler[[1L]])
      } else if (fits) {
        paste0(
          " ",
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
  # A second name of a crawler goes by that crawler's rules.
  if (low %in% names(yandex_second_names)) {
    token <- yandex_second_names[[low]]
    low <- ascii_lower(token)
  }
  row <- which(table$token_class == "recorded" &
                 ascii_lower(table$robots_product_token) == low)
  if (length(row) > 0L) {
    row <- table[row[[1L]], ]
    return(list(
      kind = if (row$reader %in% c("bing", "yandex")) row$reader else "google",
      preset = if (row$reader %in% agent_preset_ids_v1()) row$reader,
      name = token, token = row$matcher_token, parent = row$parent_token,
      star = !row$group_selection %in% star_ignoring_selection_modes_v1(),
      recorded = TRUE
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
  out[google] <- ascii_lower(google_body_agent_tokens(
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
# each have their own (ROBO-tteivedo). Each reading gives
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
# reader reads the line at all; `past`, whether the line ends past the bytes it
# reads; `bingbot`, whether only Bingbot of Bing's crawlers reads it, for its
# field name; `moves`, whether the correction changes which lines are read, and
# then nothing is compared; and user_agent_near_miss_compare()'s `path`,
# `opens` and `partial`. Lines that misspell one crawler in one group, as its
# reader groups the lines, put one question, unless a line holds a NUL, which
# readers treat differently.
user_agent_near_miss_effect <- function(groups, raw_lines, bytes, at,
                                        readers, lines, budget = NULL) {
  read <- lines$inside[groups$agents$line]
  out <- data.frame(
    unstated = rep(NA_character_, length(at)), where = NA_character_,
    read = TRUE, past = FALSE, bingbot = FALSE, moves = FALSE,
    path = NA_character_, opens = NA, partial = FALSE, stringsAsFactors = FALSE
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
    value <- groups$agents$value[at[rows]]
    view <- if (kind == "google") {
      user_agent_near_miss_google(groups, bytes, crawlers, read)
    } else {
      user_agent_near_miss_native(groups, bytes, crawlers, kind, read)
    }
    out$unstated[rows] <- view$unstated[crawler]
    out$where[rows] <- view$where[crawler]
    group <- view$group[match(line, view$line)]
    out$read[rows] <- !is.na(group)
    # The package reads Bing's bytes and Google's up to the same line.
    out$past[rows] <- kind != "yandex" & !read[at[rows]]
    if (kind == "bing" && !is.null(groups$bing_crawlers)) {
      out$bingbot[rows] <- is.na(group) &
        groups$bing_crawlers$bingbot[line] == "agent"
    }
    # Yandex's matcher has no window.
    moves <- kind != "yandex" & google_body_edit_moves(
      lines, line, nchar(name, "bytes") - nchar(value, "bytes")
    )
    out$moves[rows] <- moves
    nul <- vapply(raw_lines[line], function(b) any(b == as.raw(0L)), NA)
    key <- paste(crawler, group, ifelse(nul, line, ""), moves)
    ask <- which(!is.na(group) & is.na(out$unstated[rows]) & !moves &
                   !duplicated(key))
    if (length(ask) == 0L) {
      next
    }
    found <- user_agent_near_miss_compare(
      raw_lines, bytes, line[ask], value[ask],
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
user_agent_near_miss_native <- function(groups, bytes, crawlers, kind, read) {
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
                                 has_star = hex("*") %in% held,
                                 all_read = kind == "yandex" || all(read))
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
    written <- attr(url, "written")
    # A path is read once per crawler in the file as written.
    pair <- paste(who, path)
    once <- which(!duplicated(pair))
    at <- c(once, seq_along(of))
    body <- c(rep(1L, length(once)), of + 1L)
    token <- c(view$token[who[once]],
               vapply(crawlers[who], `[[`, "", "token"))
    allowed <- function(k, url) {
      user_agent_near_miss_ask(
        kind, c(list(bytes), fixed), body[k], crawlers[who[at[k]]], token[k],
        url[at[k]], fallback = view$token[who[at[k]]]
      )$allowed
    }
    open <- allowed(seq_along(at), url)
    # A second URL is open only if it is allowed too.
    again <- which(open & !is.na(written[at]))
    if (length(again) > 0L) {
      open[again] <- allowed(again, written)
    }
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
# one with a `/.` its URL steps. That reader also asks about a path with an
# escape twice (user_agent_near_miss_urls()). In each pass the cheapest rules
# are taken first, the paths keeping the file's order; a rule that does not fit
# has no path built. `all`: whether none was left out.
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
  twice <- 1 + (strips & grepl("%", rules, fixed = TRUE))
  charge <- function(count, size) {
    count * twice * (once + each * size + dots * (6e4 + 300 * size))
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
  last <- google_body_line_ranges(bytes)$last_byte[line]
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
# changes there, so only a path with a `/.` is sent through. `written`, an
# attribute: the second URL that Claude-User's reader checks, NA where there is
# none (agent_matcher_urls_v1()).
user_agent_near_miss_urls <- function(path, readers) {
  url <- paste0("https://example.com", path)
  steps <- vapply(readers, function(r) {
    if (is.null(r$preset)) "rfc3986" else r$preset
  }, "")
  steps[steps == "rfc3986" & !grepl("/.", path, fixed = TRUE)] <- ""
  written <- rep(NA_character_, length(url))
  for (step in setdiff(steps, "")) {
    rows <- steps == step
    read <- preprocess_matcher_url_v1(url[rows], step)
    url[rows] <- read$matcher_url
    if (!is.null(read$written_url)) {
      written[rows] <- read$written_url
    }
  }
  structure(url, written = written)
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
    matcher_string_v1(google_body_window(body))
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
# the reader reads; `all_read`: no User-agent line lies past the window that
# the package reads for it, Google's or Bing's.
# Google's matcher answers "star" also where the file has no such group.
user_agent_near_miss_where <- function(reader, how, lines, merged,
                                       has_star = TRUE, all_read = TRUE) {
  if (length(lines) == 0L) {
    return(user_agent_near_miss_no_rules(reader, has_star, all_read))
  }
  named <- if (how == "parent") reader$parent else reader$token
  clause <- if (how == "star") {
    "the `User-agent: *` group"
  } else if (how == "own" && reader$kind != "google") {
    "its own group"
  } else {
    sprintf("the group naming `%s`", named)
  }
  sprintf("%s at line %d%s%s", clause, lines[[1L]],
          if (merged > 1L) ", merged with the others like it" else "",
          if (how == "parent" && reader$kind == "yandex") {
            ", as Yandex documents for its robots"
          } else {
            ""
          })
}

# user_agent_near_miss_where() for a crawler that gets no group.
user_agent_near_miss_no_rules <- function(reader, has_star, all_read) {
  paste0(
    "no rules, as no group ",
    if (!all_read) {
      sprintf("in the first 512,000 bytes, all %s reads, ",
              if (reader$kind == "bing") "the package's Bing matcher" else
                "Google")
    },
    "names ",
    if (reader$token == reader$name) "it" else sprintf("`%s`", reader$token),
    if (reader$star) {
      " or is `User-agent: *`"
    } else if (has_star) {
      " and it ignores `User-agent: *`"
    }
  )
}

# The message of each row: the value as `raw_text` shows it, the crawler, the
# group it gets, what correcting the name changes (`effect`,
# user_agent_near_miss_effect()), whose reading that is where the package has
# no record of the crawler, and the fix.
user_agent_near_miss_message <- function(value, token, operator, purpose,
                                         status, ignoring, readers, effect,
                                         nul_reading) {
  kind <- vapply(readers, `[[`, "", "kind")
  goes_by <- vapply(readers, `[[`, "", "token")
  star <- vapply(readers, `[[`, NA, "star")
  lead <- sprintf(paste0("User-agent value '%s' looks like a misspelling of ",
                         "`%s`, so this line does not name that crawler."),
                  query_parameter_render(query_parameter_cap(value, 64L)),
                  token)
  path <- query_parameter_cap(ifelse(is.na(effect$path), "", effect$path),
                              40L)
  change <- rep(paste0("No difference was found for it between the file as ",
                       "written and with the name corrected."), length(token))
  closes <- !is.na(effect$opens) & !effect$opens
  # A control token fetches nothing (#135).
  control <- !is.na(purpose) & purpose == "control"
  change[closes] <- sprintf(c(
    "It may fetch '%s' as written, and may not once the name is corrected.",
    paste0("The token fetches nothing itself. The use it controls may take ",
           "'%s' as written, and may not once the name is corrected.")
  )[control[closes] + 1L], path[closes])
  opens <- !is.na(effect$opens) & effect$opens
  change[opens] <- sprintf(c(
    paste0("It may not fetch '%s' as written, and correcting the name would ",
           "open that path to it."),
    paste0("The token fetches nothing itself. The use it controls may not ",
           "take '%s' as written, and correcting the name would open that ",
           "path to it.")
  )[control[opens] + 1L], path[opens])
  partial <- effect$partial & !closes
  change[partial] <- paste(change[partial],
                           "The file is long, so only part of it was tried.")
  unread <- !effect$read
  change[unread] <- ifelse(
    effect$past[unread],
    paste("This line lies past the first 512,000 bytes, which is all that is",
          "read of a file for it."),
    sprintf("%s does not read this line at all, whatever name it holds.",
            ifelse(kind[unread] == "bing", "Bing", "Yandex"))
  )
  change[unread & effect$bingbot] <- paste(
    "Bing does not read this line for it, whatever name it holds: of its",
    "crawlers, only Bingbot reads it as `User-agent`."
  )
  change[effect$moves] <- paste(
    "Correcting the name changes the file's length, and with it which lines",
    "lie in the first 512,000 bytes, all that is read of a file for it, so",
    "what the correction changes is not stated."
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
  other <- goes_by != token &
    !ascii_lower(token) %in% names(yandex_second_names)
  fix[other] <- sprintf(
    " Naming `%s` would not bind it either: it obeys a group naming `%s`%s.",
    token[other], goes_by[other],
    ifelse(star[other], ", else `User-agent: *`", " only")
  )
  retired <- status == "retired"
  fix[retired] <- sprintf(" `%s` is a retired name.", token[retired])
  unsure <- status == "unconfirmed"
  fix[unsure] <- sprintf(" %s confirms no crawler named `%s`.",
                         operator[unsure], token[unsure])
  known <- purpose != "unknown"
  uses <- gsub("|", ", ", purpose[known], fixed = TRUE)
  verb <- ifelse(grepl("|", purpose[known], fixed = TRUE),
                 "purposes are ", "purpose is ")
  lead[known] <- paste0(lead[known], " Its listed ", verb, uses, ".")
  paste0(lead, " ", said, nul_reading, fix)
}

# What the evidence records the AI vendors' crawlers doing with robots.txt
# groups (ROBO-frmysrfv; design/ai-reader-validation-rules.md section 3, 6 and
# 8, design/reader-token-model.md section 2.2 and 7, design/engine-profiles.md
# section 5 for Google), one row per name of the registry (ai_vendor_tokens(),
# which has its vendor, role and status) that evidence covers: `token`, and
# `behavior` with its tier. A name with no row, or with NA, is "untested": no
# name takes another's evidence. Kept as data: new evidence edits or adds a
# row, and the checks read behavior only here.
ai_reader_tokens <- function() {
  data.frame(
    token = c("ClaudeBot", "Claude-SearchBot", "Claude-User",
              "GPTBot", "OAI-SearchBot", "ChatGPT-User",
              "Googlebot", "Google-Extended"),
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
# - named_group_not_obeyed (warning, or info where the OAI-SearchBot groups
#   hold the same rules): one per file, on the first
#   ChatGPT-User line of the first group naming ChatGPT-User and not
#   OAI-SearchBot, with a count of the other such groups, so a file of many
#   such groups is not flooded. Its second sentence is observed beside a
#   separate OAI-SearchBot group too (AGEN-ypakknxh, ROBO-ljqhrlgx).
# - wildcard_group_not_obeyed: one per file whose `*` groups hold a
#   non-empty Disallow no `*` Allow ties while no group names
#   OAI-SearchBot, on the first
#   `User-agent: *` line of the group holding the first such Disallow; a
#   warning when a `*` group has `Disallow: /`, else info. With that Disallow
#   it also names the other crawlers that never follow `*` and have no group
#   (wildcard_ignorers_named()); where OAI-SearchBot has one, those alone, as
#   info. Labeled inferred
#   where the file names a crawler outside chatgpt_unbinding_tokens_v1()
#   (design/reader-token-model.md section 10).
# - agent_family_partial (info): one per vendor of ai_vendor_tokens() whose
#   names the file has some of and not all current ones, on the first line
#   naming one, listing each one left out with its recorded behavior. This row
#   alone
#   takes a line to name a crawler only when its whole value is the name, as
#   robots_ai_crawlers_v1() does (#42): `literal`, given names, returns
#   google_agent_literal() of the User-agent lines.
# Each is a pass over the lines and rules, so linear in both. A cut body is
# skipped by the caller: a line past the cut could name the missing token.
# named_group_not_obeyed says to add no line where the file, of `size` bytes and
# lines of `line_bytes`, could pass a reader's size limit, or Bing's limit of
# rules, with them (chatgpt_advice_fits(), #229, #285). `folded`: the lines
# whose family rows another row stands for (cloudflare_folding()).
ai_reader_group_diagnostics <- function(groups, views, literal, size = 0L,
                                        line_bytes = integer(),
                                        folded = NULL) {
  all_agents <- groups$agents
  agents <- all_agents[nzchar(all_agents$key) & !all_agents$misnamed, ,
                       drop = FALSE]
  search_groups <- unique(agents$group[agents$key == "oai-searchbot"])
  user_groups <- unique(agents$group[agents$key == "chatgpt-user"])
  found <- c(
    list(ai_training_rows(),
         chatgpt_user_group_row(
           agents, search_groups, all_agents$group[all_agents$global],
           same_group_rules(groups$rules, user_groups, search_groups),
           function(n) {
             !any(user_groups %in% groups$marked) &&
               chatgpt_advice_fits(n, groups, length(search_groups) == 0L, size,
                                   line_bytes, views)
           }
         )),
    list(wildcard_group_row(groups, agents, views,
                            length(search_groups) > 0L)),
    agent_family_partial_rows(agents, function(tokens) {
      literal(tokens)[match(agents$line, all_agents$line)]
    }, folded)
  )
  found <- do.call(rbind, found)
  found[order(found$line), , drop = FALSE]
}

# One row of ai_reader_group_diagnostics().
ai_reader_group_row <- function(line, severity, code, message) {
  check_rows("ai_reader_groups", line, message, severity, code)
}

# named_group_not_obeyed: the ChatGPT-User groups, by the first line of each,
# beside no OAI-SearchBot line (`search_groups` names one). NULL for none.
# `star_groups`: the group of each `User-agent: *` line. `same`: whether the
# OAI-SearchBot groups give the answers the ChatGPT-User groups ask for
# (same_group_rules()), so that nothing goes wrong: an info then, without
# advice (#267). `fits`, given the number of these groups: may the row say to
# add lines?
chatgpt_user_group_row <- function(agents, search_groups, star_groups, same,
                                   fits) {
  chatgpt <- which(agents$key == "chatgpt-user")
  chatgpt <- chatgpt[!duplicated(agents$group[chatgpt]) &
                       !agents$group[chatgpt] %in% search_groups]
  if (length(chatgpt) == 0L) {
    return(NULL)
  }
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
  # What naming it here changes besides (#135): a group that names it already
  # is read together with this one, and without one it leaves the `*` rules.
  search <- agents$line[agents$group %in% search_groups &
                          agents$key == "oai-searchbot"]
  effect <- if (length(search) > 0L) {
    sprintf(paste0(
      "to OAI-SearchBot's search crawling. Line %d names it already: the ",
      "groups are then read as one, where the longest matching rule decides ",
      "and an Allow wins a tie, so `Disallow: /` here changes nothing beside ",
      "an `Allow: /` there."
    ), search[[1L]])
  } else {
    paste0(
      "to OAI-SearchBot's search crawling, so if they block the whole site, ",
      "it drops out of ChatGPT search.",
      if (any(star_groups != agents$group[[chatgpt[[1L]]]])) {
        paste0(" OAI-SearchBot then no longer follows the `User-agent: *` ",
               "group, so repeat here the rules of that group it should keep.")
      }
    )
  }
  advice <- if (same) {
    sprintf(paste0(" The rules for `OAI-SearchBot` (line %d) give ",
                   "ChatGPT-User the answers this group asks for, so ",
                   "nothing needs doing."), search[[1L]])
  } else if (fits(length(chatgpt))) {
    paste0(" To restrict them, name `OAI-SearchBot` in this group; ",
           "its rules then also apply ", effect)
  }
  ai_reader_group_row(
    agents$line[chatgpt[[1L]]], if (same) "info" else "warning",
    "named_group_not_obeyed",
    paste0(
      "ChatGPT does not obey a `User-agent: ChatGPT-User` group: its ",
      "page fetches follow only a group naming `OAI-SearchBot`.",
      advice, " ", other_way, count
    )
  )
}

# Whether the groups `a` and `b` (vectors of groups, each read as one, as
# Google's matcher reads the groups of one crawler) surely give every URL the
# same answer, going by `rules` as written: the same rules in any order, rules
# that change nothing left out. Without an Allow, that is a Disallow that
# starts with the text of another, plain one (`/a/` beside `/`), and a `*` at a
# rule's end, which counts towards its length beside an Allow; without a
# Disallow, every rule. FALSE where either names no group.
same_group_rules <- function(rules, a, b) {
  if (length(a) == 0L || length(b) == 0L) {
    return(FALSE)
  }
  of <- function(groups) {
    own <- rules[rules$group %in% groups & !rules$empty, ]
    if (!any(own$type == "disallow")) {
      return(character())
    }
    if (any(own$type == "allow")) {
      return(sort(unique(paste(own$type, own$value)), method = "radix"))
    }
    value <- sub("[*]+$", "", own$value, useBytes = TRUE)
    # A `$` that a `*` follows is no end anchor.
    anchored <- endsWith(value, "$")
    value[anchored] <- own$value[anchored]
    value[whole_site_value(own$value)] <- "/"
    value <- unique(value)
    sort(value[!within_a_prefix(value)], method = "radix")
  }
  identical(of(a), of(b))
}

# Which of `values`, distinct, start with another one that holds no `*` and no
# `$`. Sorted by bytes, a value's prefixes come before it, and the shortest of
# them stays current until a value it does not start: one pass.
within_a_prefix <- function(values) {
  out <- logical(length(values))
  current <- NA_character_
  for (i in order(values, method = "radix")) {
    if (!is.na(current) && startsWith(values[[i]], current)) {
      out[[i]] <- TRUE
    } else if (!grepl("[*$]", values[[i]], useBytes = TRUE)) {
      current <- values[[i]]
    }
  }
  out
}

# Whether each of `n` ChatGPT-User groups can take a line that names
# OAI-SearchBot and, where no group names it yet (`leaves_star`), every
# `User-agent: *` rule (lines_fit_size_limits(), rules_fit_bing_limit()).
chatgpt_advice_fits <- function(n, groups, leaves_star, size, line_bytes,
                                views) {
  star <- groups$groups$group[groups$groups$global]
  rules <- groups$rules[leaves_star & groups$rules$group %in% star, ]
  each <- c(nchar("User-agent: OAI-SearchBot"),
            repeated_rule_bytes(rules, line_bytes))
  # The groups' lines counted as one, with the line ends between them.
  lines_fit_size_limits(size, bytes = n * sum(each + 2) - 2) &&
    rules_fit_bing_limit(views, n * nrow(rules))
}

# The crawlers besides ChatGPT-User that never follow `User-agent: *`:
# `ignore_global` of google_crawler_profiles_v1(), and the crawler of Bing and
# of Yandex whose matcher gives it named groups only. For each, whether a group
# names it, as its own matcher finds: on Google's reading from the User-agent
# lines `agents`, for the others from their parse (`views`, engine_views()),
# which can hold lines that Google does not read. TRUE for a parser that refuses
# the file, as it answers nothing.
wildcard_ignorers_named <- function(agents, views) {
  google <- c("AdsBot-Google", "AdsBot-Google-Mobile", "Mediapartners-Google")
  selects <- function(reader, token) {
    native <- views(reader)$native
    is.null(native$groups) ||
      length(native$selected[[match(token, native_tokens(reader))]]) > 0L
  }
  c(stats::setNames(ascii_lower(google) %in% agents$key, google),
    AdIdxBot = selects("adidxbot", "adidxbot"),
    YandexAdditionalBot = selects("yandex", "YandexAdditionalBot"))
}

# wildcard_group_not_obeyed: whom the `*` groups do not stop. ChatGPT-User,
# where no group names OAI-SearchBot (`search`), and, where they block the whole
# site, each crawler of
# wildcard_ignorers_named() that no group names: a rule for some paths is
# seldom written with those in mind (#235). NULL when the `*` groups restrict
# nothing, or for nobody else.
wildcard_group_row <- function(groups, agents, views, search) {
  all_agents <- groups$agents
  rules <- groups$rules
  global <- groups$groups$group[groups$groups$global]
  # A Disallow that a byte-identical Allow in the `*` groups ties
  # restricts nothing: the Allow wins the tie (disallow_tied_by_allow).
  allowed <- rules$value[rules$type == "allow" & !rules$empty &
                           rules$group %in% global]
  restrict <- which(rules$type == "disallow" & !rules$empty &
                      rules$group %in% global & !rules$value %in% allowed)
  full <- restrict[whole_site_value(rules$value[restrict])]
  # A tie or a longer Allow can open even one path. Name a block only
  # where the Disallow outranks every Allow of the merged groups.
  open <- max(0L, nchar(allowed, "bytes"))
  full <- full[nchar(rules$value[full], "bytes") > open]
  message <- c(
    if (length(restrict) > 0L && !search) chatgpt_wildcard_sentences(agents),
    if (length(full) > 0L) {
      wildcard_ignorers_sentence(wildcard_ignorers_named(agents, views),
                                 rules$line[[full[[1L]]]])
    }
  )
  if (length(message) == 0L) {
    return(NULL)
  }
  first_group <- rules$group[restrict[[1L]]]
  anchor <- all_agents$line[all_agents$group == first_group &
                              all_agents$global][[1L]]
  ai_reader_group_row(
    anchor, if (length(full) > 0L && !search) "warning" else "info",
    "wildcard_group_not_obeyed", paste(message, collapse = " ")
  )
}

chatgpt_wildcard_sentences <- function(agents) {
  # The tokens the chatgpt reader reads as measured (ROBO-ljqhrlgx).
  others <- setdiff(agents$key, c(chatgpt_unbinding_tokens_v1(),
                                  ai_training_token))
  c(
    paste0(
      "`User-agent: *` does not stop ChatGPT's page fetches ",
      "(ChatGPT-User): they follow only a group naming `OAI-SearchBot`, ",
      "and this file has none."
    ),
    if (length(others) > 0L) {
      paste0(
        "This is inferred for this file: ChatGPT-User was ",
        "probed beside groups naming `ChatGPT-User`, `GPTBot`, `ChatGPT`, ",
        "`OpenAI`, `OAI` and `*`, not beside a group naming another crawler."
      )
    }
  )
}

# On the block of the whole site on `line`, from wildcard_ignorers_named();
# NULL where the file names them all.
wildcard_ignorers_sentence <- function(named, line) {
  who <- names(named)[!named]
  if (length(who) == 0L) {
    return(NULL)
  }
  sprintf(paste(
    "The block of the whole site on line %d does not hold for %s: %s only a",
    "group that names it, and this file has none."
  ), line, joined_and(who, 0L),
  if (length(who) == 1L) "that crawler obeys" else "each of them obeys")
}

# agent_family_partial: a list of one row per vendor of the registry that the
# file names in part. A retired or unconfirmed name makes a file one that names
# the vendor (`anthropic-ai` alone stops none of Anthropic's crawlers of
# today), but is never one left out; nor is GoogleAgent-URLContext, which a
# group naming it does not bind (#157). `agents` are the User-agent
# lines Google reads a name from, and `literal`, given names, says which of
# them each line names (google_agent_literal()). A name left out that a line
# holds with more text (`GPTBot/1.0`) is listed with that line. A vendor whose
# names stand on `folded` lines only gets no row (#281).
agent_family_partial_rows <- function(agents, literal, folded = NULL) {
  if (nrow(agents) == 0L) {
    return(NULL)
  }
  names <- ai_vendor_tokens()
  key <- ascii_lower(names$token)
  first <- agents$line[match(key, ascii_lower(literal(names$token)))]
  within <- agents$line[match(key, agents$key)]
  behavior <- ai_reader_tokens()
  behavior <- behavior$behavior[match(names$token, behavior$token)]
  behavior[is.na(behavior)] <- "untested"
  named <- !is.na(first)
  wanted <- names$status == "current" &
    names$token != agent_preset_measured_token_v1("gemini")
  part <- ifelse(is.na(within), "",
                 sprintf(", inside a longer value on line %d", within))
  listed <- sprintf("`%s` (%s, %s%s): %s", names$token,
                    gsub("|", " and ", names$role, fixed = TRUE),
                    names$status, part, behavior)
  lapply(unique(names$vendor[named]), function(vendor) {
    family <- names$vendor == vendor
    left <- which(family & !named & wanted)
    if (length(left) == 0L ||
          cloudflare_folds(folded, agents$line[agents$key %in% key[family]])) {
      return(NULL)
    }
    ai_reader_group_row(
      min(first[family & named]), "info", "agent_family_partial",
      paste0(sprintf(paste(
        "This file names %s and not %s, %s of %s on this package's list of",
        "AI crawler names. What the evidence records for each one left out:",
        "%s. This is what the file covers, not advice to add a name;",
        "`robots_ai_crawlers_v1()` gives what %s documents about each."
      ), joined_and(sprintf("`%s`", names$token[family & named]), 0L),
      joined_or(sprintf("`%s`", names$token[left])),
      if (length(left) == 1L) "a current name" else "current names", vendor,
      paste(listed[left], collapse = "; "), vendor),
      if (vendor == "Google") gemini_fetcher_note(agents))
    )
  })
}

# That a group naming Google-Extended also binds the crawler that fetches pages
# for Gemini's users (`gemini / group_selection`), which its name does not tell
# (#235); NULL without one.
gemini_fetcher_note <- function(agents) {
  line <- agents$line[agents$key == "google-extended"]
  if (length(line) == 0L) {
    return(NULL)
  }
  sprintf(paste(
    " The group that names `Google-Extended` on line %d also applies to",
    "GoogleAgent-URLContext, which fetches pages for Gemini's users (inferred",
    "from cases observed 2026-11-20, 2026-12-08 and 2026-12-09)."
  ), line[[1L]])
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
#   those naming it when any group does, else the `*` groups.
# One warning per file, on the first such Disallow, with a count of the
# other lines, so a file of many is not flooded. Linear in the lines.
# - When another of those groups' Disallows already matches every URL the
#   first line is written for, the message names its line (ROBO-gsidvwio):
#   query_slash_cover().
query_slash_diagnostics <- function(groups, skip = integer()) {
  agents <- groups$agents
  rules <- groups$rules
  named <- agents$key == "claude-user" & !agents$misnamed
  applies <- if (any(named)) {
    unique(agents$group[named])
  } else {
    unique(agents$group[agents$global])
  }
  value <- rules$value
  query <- sub("^[^?]*[?]", "", value, useBytes = TRUE)
  hit <- which(rules$type == "disallow" & !rules$empty &
                 rules$group %in% applies & !rules$line %in% skip &
                 (startsWith(value, "/") | startsWith(value, "*")) &
                 grepl("?", value, fixed = TRUE) &
                 grepl("/", query, fixed = TRUE))
  if (length(hit) == 0L) {
    return(ai_training_rows())
  }
  others <- length(hit) - 1L
  mine <- !rules$empty & rules$group %in% applies
  cover <- query_slash_cover(
    value[[hit[[1L]]]],
    which(rules$type == "disallow" & mine & !rules$line %in% skip),
    which(rules$type == "allow" & mine),
    rules
  )
  check_rows(
    "query_slash_encoded", rules$line[[hit[[1L]]]],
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
  groups <- google_body_groups(parsed)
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
# stack_break_lines()), and reads one it takes as malformed untested
# (bing_stack_reading()); Yandex
# ends one at a blank or comment line or one with a colon that is not
# User-agent to it (class 1's Yandex form), and skips a line with no colon.
# ai_training_stacked_engines() says which, and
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
  crawler <- ifelse(star, "every crawler that follows `User-agent: *`",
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
      ai_training_stacked_engines(groups, parsed, token_rows, other,
                                  joined)$text
    } else {
      paste0(
        ai_training_stacked_readings(groups, parsed, token_rows, other,
                                     joined),
        ai_training_stacked_later(groups, views, token_rows, other)
      )
    }
  )
  # A crawler whose value Google's matcher cuts (ROBO-zqyqbudf); `*` and
  # another policy token are no such crawler.
  cut <- which(!star & agents$noted[other] & !family[other])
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
# Bingbot or AdIdxBot obeys a line of the file that no other token does
# (`bing_crawlers`; ROBO-tteivedo): a row naming one of them says what its own
# reading gives, under its name where that differs, and a row naming `*`,
# which Bingbot falls back to when no line names it, adds Bingbot's. Where one
# of them reads an end line that Yandex and Bing's other crawlers do not read
# as User-agent, the row says who does, and then only what holds of the joined
# group for the crawler it is about.
ai_training_stacked_readings <- function(groups, parsed, token_rows, other,
                                         joined) {
  agents <- groups$agents
  bing_crawlers <- groups$bing_crawlers
  engines <- function(kinds) {
    ai_training_stacked_engines(groups, parsed, token_rows, other, joined,
                                kinds)
  }
  plain <- engines(groups$bing)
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

# The end of a row that says what Google does with a line, in a file that
# Bingbot or AdIdxBot reads in its own way (`bing_crawlers` of
# validation_groups()): a rule or group that other Bing tokens do not have. What
# such a file does on Bing without the line depends on the lines around it, so
# the row gives no advice (ROBO-tteivedo).
bing_names_note <- paste(
  "The package's Bing matcher does not read this file alike for all of",
  "Bing's crawlers, so check what Bingbot and AdIdxBot do before you change",
  "this line."
)

# In a file with a bare User-agent after a star group, even several edits
# together can affect Bingbot's grouping. Give one caution throughout.
bing_bare_note <- paste(
  "An empty User-agent line can end a * group for Bingbot, so check what",
  "Bingbot reads before editing this file."
)

# Changes of name, too, can change which rules Bingbot follows. Give these
# findings without a suggested edit to a User-agent line or a group. The
# lines `lists` have such a text already (user_agent_list_messages()).
bare_agent_cautions <- function(rows, lists = integer()) {
  facts <- c(
    user_agent_cut = "Readers can take different names from this line.",
    user_agent_near_miss = "This name resembles another crawler's name.",
    user_agent_product_name = "This line names a product.",
    ai_training_token_stacked = "A policy token shares a group with a crawler."
  )
  at <- which(rows$code %in% names(facts) &
                !(rows$code == "user_agent_cut" & rows$line %in% lists))
  rows$message[at] <- paste(facts[rows$code[at]], bing_bare_note)
  rows
}

# The same where Bing's parser refuses the file at a limit.
bing_unavailable_note <- paste(
  "The package's Bing parser reached a limit, so its grouping is unavailable;",
  "check what Bing does before you change this line."
)

# `note`, why a row gives no advice to delete or replace a line, or, for a
# row that would give it (NULL), bing_unavailable_note where Bing's parser
# refuses the file (`groups`, validation_groups()).
bing_change_note <- function(groups, note = NULL) {
  if (isTRUE(groups$bing_bare)) return(bing_bare_note)
  if (is.null(note) && groups$bing_unavailable) bing_unavailable_note else note
}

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
# only when both are User-agent lines to it and only such lines, or lines with
# no colon, lie between; otherwise the sentence names the first line between
# that ends the group on Yandex (stack_break_lines()): "at" that line, or "by"
# it when a line of an uncaptured kind comes first, whose reading is then said
# to be untested, as it is when no such line follows. An end line that Yandex
# does not read as User-agent is named as that. `bing`: Bing's kinds to read
# the lines by, those of `groups` or of one of its crawlers. Vectorized over
# the rows, so the check stays linear.
ai_training_stacked_engines <- function(groups, parsed, token_rows, other,
                                        joined, bing = groups$bing) {
  agents <- groups$agents
  last_line <- max(parsed$line, agents$line)
  breaks <- stack_break_lines(parsed, last_line, groups, bing)
  lo <- pmin(agents$line[token_rows], agents$line[other])
  hi <- pmax(agents$line[token_rows], agents$line[other])
  # The first flagged line after `lo` and before `hi`, NA when none.
  between <- function(flags) {
    at <- next_flagged_line(flags)[lo]
    at[!is.na(at) & at >= hi] <- NA_integer_
    at
  }
  end <- between(breaks$yandex_end)
  unread <- between(breaks$yandex_unread)
  yandex_joins <- is.na(end) & is.na(unread)
  off_line <- function(agent) {
    at <- ifelse(agent[lo], hi, lo)
    at[agent[at]] <- NA_integer_
    at
  }
  not_agent <- off_line(breaks$yandex_agent)
  if (groups$bing_unavailable) {
    return(data.frame(text = bing_stack_unavailable(end, unread, not_agent)))
  }
  by <- !is.na(end) & !is.na(unread) & unread < end
  untested <- is.na(end) & !is.na(unread)
  yandex <- yandex_stack_position(end, unread)
  # Bing ends the run at a line it reads as a field other than User-agent,
  # Allow or Disallow (a Google `User-agent` typo with a colon among them),
  # or at some with no colon (rule 2a, bing_colonless_kinds()); one it reads
  # as malformed coming first, such as a line with no colon led by a field
  # name, is untested there (stack_break_lines(); ROBO-ndiuemji,
  # ROBO-gkwhuxhz), with the similar line named for a colon-less Disallow
  # (bing_stack_reading(); ROBO-twkgigtz).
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
  out[yandex_joins] <- ifelse(
    joined, "Bing's and Yandex's parsers join them too.",
    paste0(bing, "; ", parser, " joins them.")
  )[yandex_joins]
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
  yandex_part[yandex_joins] <- "Yandex's joins them"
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
# lines of `groups` (validation_groups()):
# - `directive`: a directive line other than User-agent, the break
#   user_agent_joined_across_directive reports. Google ends a run at none of
#   these lines.
# - `blank`: a blank or comment line.
# - `bing_agent`, `bing_end`, `bing_unread`: a line the package's Bing
#   matcher reads as User-agent; one it ends a run at (a rule, among them a
#   colon-less one only Bing's own crawlers obey, any other field with
#   a colon and an ASCII name, such as Sitemap, Crawl-delay, a Google
#   `User-agent` typo (but one that `bing`, as Bingbot's or AdIdxBot's
#   kinds, holds as "agent") or `Crawl delay`, and a line with no colon and
#   more than one word, the first of them `Crawl-delay` or no field name it
#   knows; design/robotstxtbing-v2-spec.md section 9.3, rule 2a); and one it
#   reads as malformed (an empty name, a name outside ASCII, a byte-order mark
#   on line 1 among them, or no colon after a known field name; section 9.2),
#   which it reads through. Bing's own reading of one in that place is
#   unprobed, so a caller calls it untested (ROBO-ndiuemji, ROBO-gkwhuxhz),
#   naming the similar line the tester saw for a colon-less Disallow
#   (`bing_tested` "like-disallow", "" otherwise; bing_stack_reading();
#   ROBO-twkgigtz). A line of one word that is no field name is none of the
#   three: Bing's tester read through one. They come from `bing`
#   (validation_groups()). Where Bing's parser refuses the body it is NULL,
#   and Google's reading stands in: a run then lasts while Google reads
#   User-agent, blank and comment lines, and a caller says of Bing only that
#   its grouping is unavailable.
# - `yandex_agent`: a line Yandex reads as User-agent (`agents$yandex_agent`).
# - `yandex_end`: a line of a kind Yandex's tester was seen to end a run
#   at: a blank or comment line, or a line with a colon that is no
#   User-agent line to Yandex. Blank, comment and Crawl-delay lines are Y5
#   (robotstxtyandex ydx-y5-stack-ended-by-non-agent-line, 2026-11-24 and
#   2026-11-30); Sitemap, Host, Clean-param and an unknown field are the
#   ydx-sgb captures (2026-07-23), the unknown-field one standing for any
#   key Yandex does not know, a Google `User-agent` typo among them, which
#   Yandex reports as an unknown directive (ydx-parser-typo-useragent,
#   2026-08-05; ROBO-qezwufjc).
#   A line with no colon is none: Yandex's tester skipped `Foobar`,
#   `Foobar baz`, `Crawl-delay 5`, `Disallow /own` and `Disalow /own` between
#   two User-agent lines (2026-12-27 and 2026-12-30; robotstxtyandex 0.6.0,
#   #203), so the run goes on (`yandex_malformed` of `groups`). That holds too
#   for one Google reads as blank, such as a lone form feed.
# - `yandex_unread`: any other line, one that starts with a colon or whose
#   only colon is in a comment, also where Google reads it as a comment (a
#   form feed before `# a: b`); no capture shows whether it ends a run, so a
#   caller names no Yandex end at it.
stack_break_lines <- function(parsed, last_line, groups, bing) {
  agents <- groups$agents
  directive <- logical(last_line)
  directive[parsed$line[parsed$has_directive &
                          parsed$type != "user-agent"]] <- TRUE
  blank <- logical(last_line)
  blank[parsed$line[parsed$is_empty | parsed$is_comment]] <- TRUE
  if (is.null(bing)) {
    bing <- ifelse(blank, "blank", "end")
    bing[agents$line] <- "agent"
  }
  bing <- bing[seq_len(last_line)]
  yandex_agent <- logical(last_line)
  yandex_agent[agents$line[agents$yandex_agent]] <- TRUE
  colon <- logical(last_line)
  colon[parsed$line[parsed$has_directive & !parsed$missing_colon]] <- TRUE
  malformed <- groups$yandex_malformed
  yandex_skip <- seq_len(last_line) %in% malformed$line[malformed$skips]
  yandex_end <- (blank | (colon & !yandex_agent)) &
    !seq_len(last_line) %in% malformed$line
  like_disallow <- bing == "no_colon_disallow"
  list(directive = directive, blank = blank, yandex_agent = yandex_agent,
       yandex_end = yandex_end,
       yandex_unread = !yandex_end & !yandex_agent & !yandex_skip,
       bing_agent = bing == "agent", bing_end = bing %in% c("end", "rule"),
       bing_unread = bing == "malformed" | like_disallow,
       bing_tested = ifelse(like_disallow, "like-disallow", ""))
}

# What a stack warning says of a line Bing's matcher reads through
# (`bing_unread` of stack_break_lines()) on line `line`, `tested` being its
# `bing_tested`: it is untested, `whose` reading. Between stacked User-agent
# lines Bing's tester obeyed `Disallow /sn-disallow-own` as a rule, which ends
# the run (Bing Webmaster Tools tester, bingbot and adidxbot stack-names-v1
# captures, 2026-12-12 and 2026-12-16: robotstxt-cpp-bing docs/DECISIONS.md),
# so that line is named for another colon-less Disallow ("like-disallow").
# Vectorized.
bing_stack_reading <- function(line, tested, whose = "Bing's") {
  out <- sprintf("%s reading of line %d is untested", whose, line)
  disallow <- tested == "like-disallow"
  out[disallow] <- paste0(out[disallow], ", though Bing's tester ended a ",
                          "stacked run at the similar `Disallow /x` on two ",
                          "capture dates")
  out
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
#   the first blank, comment or directive line with a colon, and skips a line
#   with none (stack_break_lines()); a line of a kind no capture covers (one
#   that starts with a colon) is named as untested on Yandex instead.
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
  named <- agents$global | nzchar(agents$key)
  names_crawler <- named & !family & !agents$misnamed
  id <- ifelse(agents$global, "*", agents$key)
  # The line of each crawler whose value Google's matcher cuts, for the
  # sentence a row naming it adds (ROBO-zqyqbudf); NA otherwise. A value
  # Google reads no token from (`1bot`, `*bot`) names no crawler there, as
  # its user_agent_cut row says, so it is not one.
  agents$cut_line <- ifelse(agents$noted & nzchar(agents$key) & !family,
                            agents$line, NA_integer_)
  if (!is.null(groups$bing_crawlers)) {
    agents$bing_crawler <- bing_named_crawlers(agents)
  }

  last_line <- max(parsed$line, agents$line)
  breaks <- stack_break_lines(parsed, last_line, groups, groups$bing)
  lines <- joined_stack_lines(breaks, parsed, groups$bing_unavailable)
  group_rules <- joined_group_rules(rules, max(agents$group))
  kind <- joined_break_kinds(agents, breaks, group_rules$first)
  id_index <- match(id, unique(id))
  # How many User-agent lines name each crawler (`*` for a global line). An
  # empty `Disallow:` ending an earlier crawler's group is read by Yandex as
  # allowing every path, which lifts a block any other line naming it puts
  # it under, in another group or later in the same one, however the block
  # is spelled (empty_disallow_with_full_block). So no such advice is given
  # when an earlier agent of the group is named on any other line; that
  # withholds it where nothing would lift too, which is accepted
  # (ROBO-ndiuemji).
  name_count <- tabulate(id_index[named], max(id_index))
  joins <- joined_earlier_agents(
    agents, kind,
    !is.na(kind) & names_crawler & !is.na(group_rules$text[agents$group]),
    id_index, names_crawler, named & name_count[id_index] > 1L, lines, cap
  )
  if (length(joins) == 0L) {
    return(ai_training_rows())
  }
  known <- list(
    agents = agents, parsed = parsed, lines = lines, group_rules = group_rules,
    blocks = joined_blocks(groups, views),
    bare = groups$bing_bare,
    crawler_lines = joined_crawler_lines(groups, parsed, agents, lines),
    # What each crawler follows in the engines' own parses (ROBO-krwiccrm).
    reach = engine_reach(groups, views),
    unread = joined_unread_rules(groups, views), marked = groups$marked
  )
  out <- lapply(joins, joined_user_agent_row, known)
  check_rows(
    "user_agent_joined", vapply(out, `[[`, 0L, "line"),
    vapply(out, `[[`, "", "message"), vapply(out, `[[`, "", "severity"),
    vapply(out, `[[`, "", "code")
  )
}

# By reader, whether each group holds a rule line, as Google reads the file,
# that the reader does not read as a rule (#239).
joined_unread_rules <- function(groups, views) {
  n_groups <- max(groups$agents$group)
  readers <- c("bing", names(bing_crawler_labels), "yandex")
  lapply(stats::setNames(readers, readers), function(reader) {
    own <- views(reader)$rule_group
    # NULL where Bing refuses the file.
    tabulate(groups$rules$group[is.na(own)], n_groups) > 0L
  })
}

# The next-line lookups of joined_user_agent_diagnostics(), from
# stack_break_lines(). The prefix counts the move-out advice checks a whole
# group with: lines Bing reads as neither User-agent nor blank or comment lines
# (it ends a run at them or reads them untested), and the rest of the lines
# that Yandex ends a run at or reads untested; and directives, all of them and
# those that belong to a group, not the file: moving one of these out of the
# run would change its meaning. Bing and Yandex give a crawler nothing from a
# line they do not read as User-agent (`bing_agent`, `yandex_agent`).
joined_stack_lines <- function(breaks, parsed, bing_unavailable) {
  action <- ifelse(parsed$type == "unknown",
                   ascii_lower(ifelse(Encoding(parsed$action) == "bytes", "",
                                      parsed$action)),
                   parsed$type)
  group_level <- breaks$directive
  group_level[parsed$line[action %in% c("sitemap", "host", "clean-param")]] <-
    FALSE
  c(list(
    bing_unavailable = bing_unavailable,
    next_directive = next_flagged_line(breaks$directive),
    next_yandex = next_flagged_line(breaks$yandex_end),
    next_unread = next_flagged_line(breaks$yandex_unread),
    yandex_agent = breaks$yandex_agent,
    next_yandex_agent = next_flagged_line(breaks$yandex_agent),
    other_count = c(0L, cumsum(breaks$bing_end | breaks$bing_unread)),
    yandex_count = c(0L, cumsum((breaks$yandex_end | breaks$yandex_unread) &
                                  !breaks$bing_end & !breaks$bing_unread)),
    directive_count = cumsum(breaks$directive),
    group_count = cumsum(group_level),
    row_of = match(seq_along(breaks$directive), parsed$line)
  ), joined_bing_lines(breaks))
}

# The part of joined_stack_lines() that is Bing's: where it ends a run, and
# the lines it reads as malformed, untested there (stack_break_lines();
# ROBO-ndiuemji, ROBO-gkwhuxhz), with the similar line named for a colon-less
# Disallow (`bing_tested`; ROBO-twkgigtz).
joined_bing_lines <- function(breaks) {
  list(
    next_bing = next_flagged_line(breaks$bing_end),
    next_bing_unread = next_flagged_line(breaks$bing_unread),
    bing_tested = breaks$bing_tested,
    bing_agent = breaks$bing_agent,
    next_bing_agent = next_flagged_line(breaks$bing_agent)
  )
}

# joined_stack_lines() is the reading of a token other than Bing's own
# crawlers. Where Bingbot and AdIdxBot obey a line that no other token does,
# what Bing gives each of them is read from its own lines (ROBO-tteivedo):
# `lines` as each reads the file, and `star_bingbot`, whether Bingbot falls
# back to `*`, no line naming it. NULL where they read it as `lines` does.
joined_crawler_lines <- function(groups, parsed, agents, lines) {
  if (is.null(groups$bing_crawlers)) {
    return(NULL)
  }
  out <- lapply(groups$bing_crawlers, function(kinds) {
    own <- joined_bing_lines(stack_break_lines(
      parsed, length(lines$bing_agent), groups, kinds
    ))
    replace(lines, names(own), own)
  })
  out$star_bingbot <- !any(agents$bing_crawler == "bingbot" &
                             out$bingbot$bing_agent[agents$line])
  out
}

# The rules of each group as a joined row names them, by group number:
# `text`, its rule lines, NA for a group with no rule, or none that restricts
# anything; `block`, its full block; and `first`, its first rule line, 0 for
# none.
joined_group_rules <- function(rules, n_groups) {
  by_group <- split(seq_len(nrow(rules)), rules$group)
  at <- as.integer(names(by_group))
  text <- rep(NA_character_, n_groups)
  text[at] <- vapply(by_group, function(rows) {
    # Empty values restrict nothing, so sharing them changes nothing.
    if (all(rules$empty[rows])) {
      return(NA_character_)
    }
    joined_rule_lines(rules$line[rows])
  }, "")
  block <- character(n_groups)
  whole <- whole_site_disallow(rules)
  block[at] <- vapply(by_group, function(rows) {
    root <- rows[whole[rows]]
    if (length(root) == 0L) {
      return("")
    }
    sprintf(", including a full block (`Disallow: %s`, line %d)",
            render_validation_line(charToRaw(rules$value[[root[[1L]]]])),
            rules$line[[root[[1L]]]])
  }, "")
  first <- integer(n_groups)
  first[rev(rules$group)] <- rev(rules$line)
  list(text = text, block = block, first = first)
}

# What breaks each User-agent line from the one before it in its group:
# "directive", "blank", or NA for nothing (or a group's first line).
# `first_rule`: each group's first rule line, 0 for none.
joined_break_kinds <- function(agents, breaks, first_rule) {
  n <- nrow(agents)
  prev <- agents$line[-n]
  cur <- agents$line[-1L]
  between <- function(flag) {
    count <- cumsum(flag)
    count[cur] - count[prev]
  }
  span <- cur - prev - 1L
  # A directive later in the run breaks it: Bing ends it there when it
  # reads that line (stack_break_lines()), its reading of a malformed
  # one is untested, and that break's warning names these agents.
  directive_count <- cumsum(breaks$directive)
  rule <- first_rule[agents$group[-1L]]
  whole <- rule > 0L
  whole[whole] <- directive_count[rule[whole] - 1L] ==
    directive_count[cur[whole]]
  kind <- rep(NA_character_, n - 1L)
  kind[span > 0L & between(breaks$blank) == span & whole] <- "blank"
  kind[between(breaks$directive) > 0L] <- "directive"
  kind[agents$group[-1L] != agents$group[-n]] <- NA_character_
  c(NA_character_, kind)
}

# For each User-agent line of `reported`, the agents its group names before
# it, as a list of joined_user_agent_row()'s `join`. `id` numbers the crawler
# of each line, `names_crawler` marks the lines that count and `repeated`
# those naming a crawler named elsewhere. The warning reads the agents of the
# group (Google's reading), the info those since its last directive break:
# Bing joins that span; at a break it reads (stack_break_lines()) it ends the
# run, and its reading of a malformed one is untested (ROBO-ndiuemji), so the
# warning on that break names the agents before it.
joined_earlier_agents <- function(agents, kind, reported, id, names_crawler,
                                  repeated, lines, cap) {
  n <- nrow(agents)
  new_group <- c(TRUE, agents$group[-1L] != agents$group[-n])
  new_run <- new_group | joined_run_ends_before(agents$line, lines)
  at <- which(reported)
  blank <- kind[at] == "blank"
  spans <- vector("list", length(at))
  spans[!blank] <- joined_span_agents(cumsum(new_group), id, names_crawler,
                                      at[!blank], cap + 1L)
  spans[blank] <- joined_span_agents(
    cumsum(new_run), id, names_crawler & lines$bing_agent[agents$line],
    at[blank], cap + 1L
  )
  start <- which(new_group)[cumsum(new_group)]
  repeats <- c(0L, cumsum(repeated))
  some <- vapply(spans, function(span) span$total > 0L, NA)
  at <- at[some]
  spans <- spans[some]
  earlier <- lapply(spans, function(span) utils::head(span$rows, cap))
  from <- joined_last_lines(earlier, at, id, names_crawler, agents$line)
  lapply(seq_along(at), function(j) {
    i <- at[[j]]
    list(
      i = i, kind = kind[[i]], group_start = start[[i]],
      lifts = kind[[i]] == "directive" &&
        repeats[[i]] > repeats[[start[[i]]]],
      earlier = earlier[[j]],
      more = spans[[j]]$total - length(earlier[[j]]), from = from[[j]],
      # The first unnamed one kept, else the last named one (later firsts were
      # not kept).
      hidden_from = agents$line[[utils::tail(spans[[j]]$rows, 1L)]]
    )
  })
}

# For each of the `earlier` agents of each row of `at`, the last line before
# that row naming it, where Bing and Yandex are read from. One search over a
# key of agent and row, so a crawler named on many lines costs no more.
joined_last_lines <- function(earlier, at, id, names_crawler, line) {
  width <- length(id) + 1
  rows <- which(names_crawler)
  key <- sort(id[rows] * width + rows)
  owner <- rep(seq_along(at), lengths(earlier))
  last <- key[findInterval(id[unlist(earlier)] * width + at[owner] - 1, key)]
  unname(split(line[last %% width], factor(owner, seq_along(at))))
}

# For each row of `at`, the other agents that rows before it in its span
# name: `total` of them, and `rows`, the first row naming each, but only of
# the first `keep` distinct agents of the span, the row's own among them.
# `span` numbers each row's span, `id` its agent, and `counts` marks the rows
# that name one.
joined_span_agents <- function(span, id, counts, at, keep) {
  key <- paste(span, id)
  first <- which(counts)
  first <- first[!duplicated(key[first])]
  own <- first[match(key[at], key[first])]
  before <- findInterval(span[at] - 1L, span[first])
  count <- findInterval(at - 1L, first) - before
  lapply(seq_along(at), function(j) {
    rows <- first[before[[j]] + seq_len(min(keep, count[[j]]))]
    seen <- !is.na(own[[j]]) && own[[j]] < at[[j]]
    list(rows = rows[id[rows] != id[[at[[j]]]]], total = count[[j]] - seen)
  })
}

# Whether the info's run ends before each User-agent line but the first: it
# does where Bing's does or its reading is untested, at a line between that it
# reads as anything but User-agent, blank or comment, a Google directive
# among them, or at the line itself when it is no User-agent line to Bing
# (ROBO-gkwhuxhz). The warning on such a line names the agents before it,
# where Google joins them.
joined_run_ends_before <- function(line, lines) {
  prev <- line[-length(line)]
  cur <- line[-1L]
  c(FALSE, lines$other_count[cur] > lines$other_count[prev + 1L] |
      !lines$bing_agent[cur])
}

# A crawler named in a later group as well as an earlier one (ROBO-vnhirero):
# Google merges every group that names it (src/robots.cc; RFC 9309 section
# 2.2.1), and so do Bing (tester, bing-corpus `body-sel-bingbot-repeated-tier`)
# and Yandex (tester, ydx-02). A token is `*` for a global line and the merge
# key otherwise; groups are Google's, so a line joined into a group
# (ROBO-xepnhfgs) counts there. One info per later group and token, on the first
# line of that group naming it, listing the first line naming it in each earlier
# group (five at most, then a count). It is a warning, with a sentence on who
# wins, where one of these groups allows the crawler what another blocks for it
# and for others (R/validate-repeated-tie.R, #212). A later group with no rule
# line draws nothing. Policy-token lines are left to ai_training_token_stacked,
# and a line in `skip` (one a join, cut or inheritance report already owns)
# draws nothing but still counts for later groups: one line, one report. One
# that only an inheritance report owns (`owned`) still draws a row for a crawler
# that does not get every rule of its groups, as that report does not name the
# ones it passes over, and one with that sentence. A line whose value holds a
# second directive key (`agents$hidden`, ROBO-bkzqgvai) is not the name it looks
# like, so it neither draws a row nor counts. `claude_user = FALSE` (a body that
# is not valid UTF-8, claude_reads_bytes()) draws no row naming Claude-User,
# which may read a line fewer; its lines still count. `has_bom = TRUE` (a full
# byte-order mark leads the body) leaves line 1 out as `hidden` does: Bing's
# tester reads no User-agent there (2026-11-13), so a rule moved from that group
# would bind bingbot anew (ROBO-dmoucgpb). `bing_follows`
# (bing_crawler_follows(), or NULL): where Bingbot or AdIdxBot drops a rule line
# of these groups, the row says that it does not follow every one of them
# (ROBO-tteivedo). Every row says which engines merge the groups named so far,
# each in its own parse (`views`, engine_views()), and gives advice only where
# all do (ROBO-krwiccrm). A crawler whose own reader (`own`, own_readers()) does
# not give it every rule of the groups named so far (own_short_reader()) follows
# them together on Google alone: Yandex counts as one that does not merge them,
# the row names a Bing crawler, and an AI fetcher gets no row. `ties`: a
# function of the rows, the lines that name a crawler for each engine and the
# names, giving repeated_tie_sentences(). Where one of the groups stands between
# the markers `marked` (cloudflare_block()), the row has a text of its own
# (cloudflare_group_message(), #279), with what `effect` says of the rules
# (cloudflare_effect()).
repeated_group_diagnostics <- function(groups, skip = integer(),
                                       owned = integer(), cap = 5L,
                                       claude_user = TRUE, has_bom = FALSE,
                                       bing_follows = NULL, views = NULL,
                                       own = NULL, ties = NULL,
                                       marked = NULL, effect = NULL) {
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
  crawler_of <- if (is.null(bing_follows)) character() else {
    bing_crawler_of_ids(groups, agents[keep, ], id)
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
  short <- own_short_reader(own, id, group, groups$rules)
  later <- which(rank > 1L & group %in% groups$rules$group & !line %in% skip)
  if (!claude_user) {
    later <- later[id[later] != "claude-user"]
  }
  later <- later[!short[later] %in% ai_fetcher_readers$reader]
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
  # A rule Yandex reads and puts in no group is no crawler's there: a
  # User-agent line without a name ended the group above it (#291).
  unheld <- views("yandex")$native$diagnostics
  unheld <- unheld$line[unheld$code == "orphan_directive"]
  unheld <- groups$rules$group[groups$rules$line %in% unheld]
  merged <- list(
    bing = reach$bing_reads & reach$bing %in% whole & reach$bingbot %in% whole,
    yandex = reach$yandex_reads & reach$yandex %in% whole &
      !groups$agents$group %in% unheld
  )
  split_from <- lapply(c(Bing = "bing", Yandex = "yandex"), function(engine) {
    merges <- merged[[engine]][match(line, groups$agents$line)]
    lapply(by_id, function(rows) match(FALSE, merges[rows]))
  })
  splits <- lapply(later, function(i) {
    vapply(split_from, function(from) {
      isTRUE(rank[[i]] >= from[[id[[i]]]])
    }, NA) | c(FALSE, identical(short[[i]], "yandex"))
  })
  # The Bing crawler that does not follow every group of a row, or NULL.
  bing_apart <- lapply(later, function(i) {
    if (isTRUE(rank[[i]] >= apart_from[[id[[i]]]])) {
      crawler_of[[id[[i]]]]
    } else if (identical(short[[i]], "bing")) {
      id[[i]]
    }
  })
  said <- if (is.null(ties)) character(length(later)) else ties(
    rows = data.frame(
      id = id[later], group = group[later],
      bing = !vapply(splits, `[[`, NA, "Bing"),
      yandex = !vapply(splits, `[[`, NA, "Yandex"),
      apart = !vapply(bing_apart, is.null, NA)
    ),
    merged = merged, listed = paste(id, group),
    names = vapply(written, function(x) ai_training_name(x[[1L]]), "")
  )
  row <- which(!line[later] %in% owned | !is.na(short[later]) | nzchar(said))
  # The crawlers each group names, by row, and the rank of a token's first
  # group that names others than its first one: from there on, its groups do not
  # all name the same crawlers.
  named <- vapply(split(id, group), function(x) {
    paste(sort(unique(x)), collapse = "\n")
  }, "")
  named <- match(named, named)[match(group, names(named))]
  others_from <- lapply(by_id, function(rows) {
    match(TRUE, named[rows] != named[[rows[[1L]]]])
  })
  # The rank of a token's first group in the marked text.
  in_marked <- cloudflare_holds(marked, line)
  marked_from <- if (any(in_marked)) {
    lapply(by_id, function(rows) match(TRUE, in_marked[rows]))
  }
  message <- vapply(row, function(k) {
    i <- later[[k]]
    n <- rank[[i]] - 1L
    bing <- bing_apart[[k]]
    of <- by_id[[id[[i]]]]
    crawler <- if (!global[[i]]) ai_training_name(written[[id[[i]]]][[1L]])
    beside <- isTRUE(rank[[i]] >= marked_from[[id[[i]]]])
    repeated_group_message(
      if (global[[i]]) "*" else token[[i]], line[[i]], crawler,
      line[of[seq_len(min(cap, n))]], n, splits[[k]],
      if (!is.null(bing)) bing_crawler_labels[[bing]],
      claude_user,
      isTRUE(rank[[i]] >= others_from[[id[[i]]]]),
      said[[k]],
      if (beside) line[[of[[marked_from[[id[[i]]]]]]]],
      if (beside && claude_user && length(of) == 2L &&
            !any(splits[[k]]) && is.null(bing) && all(is.na(short[of]))) {
        effect(group[of])
      },
      groups$bing_bare
    )
  }, "")
  check_rows("user_agent_repeated_group", line[later[row]], message,
             severity = ifelse(nzchar(said[row]), "warning", "info"))
}

# The Bing crawler each token goes by, from any of its lines, by token: Bing
# matches no `adidxbot/2.0` to AdIdxBot. `id` holds the token of each row of
# `agents`.
bing_crawler_of_ids <- function(groups, agents, id) {
  named <- bing_named_crawlers(agents)
  if (bing_star_is_bingbot(groups$agents, groups$bing_crawlers)) {
    named[agents$global] <- "bingbot"
  }
  crawler_of <- stats::setNames(named, id)[named != "canonical"]
  crawler_of[!duplicated(names(crawler_of))]
}

# The user_agent_repeated_group message for the User-agent value `token` on
# line `at`, which names `crawler`, NULL for a `*` line. `shown`: the first of
# the `n` lines naming it in earlier groups. `splits`: per engine but Google,
# whether it does not merge these groups. `bing_apart`: the Bing crawler that
# does not follow every one of them, or NULL. `tie`: repeated_tie_sentences(),
# or "". `marked`: the first of these lines in text marked as Cloudflare's, or
# NULL; `effect`: cloudflare_effect() of them, or NULL.
repeated_group_message <- function(token, at, crawler, shown, n, splits,
                                   bing_apart, claude_user, shared,
                                   tie = "", marked = NULL, effect = NULL,
                                   bare = FALSE) {
  if (!is.null(marked)) {
    return(cloudflare_group_message(ai_training_name(token), at, crawler,
                                    shown, n, splits, bing_apart, claude_user,
                                    tie, marked, effect, bare))
  }
  several <- n > 1L
  limited <- any(splits)
  merge <- if (limited) {
    paste(joined_and(c("Google", names(splits)[!splits]), 0L),
          if (all(splits)) "merges these groups" else "merge these groups")
  } else {
    paste("Google, Bing and Yandex merge every group that names the same",
          "crawler")
  }
  advice <- if (isTRUE(bare)) {
    bing_bare_note
  } else if (limited) {
    engine_groups_note
  } else if (shared) {
    # One group can change the rules of the others (#135).
    paste("These groups do not all name the same crawlers, so putting their",
          "rules in one group can change the rules of the others too.")
  } else {
    paste("If the groups came from separate blocks, put their rules in",
          "one group.")
  }
  if (!is.null(bing_apart)) {
    advice <- paste0(sprintf(
      "On Bing, %s does not follow every one of these groups. ", bing_apart
    ), advice)
  }
  if (nzchar(tie)) {
    advice <- paste(tie, advice)
  }
  follows <- if (is.null(crawler)) {
    "those crawlers follow"
  } else {
    paste(crawler, "follows")
  }
  if (is.null(crawler)) {
    crawler <- paste0("every crawler that follows `User-agent: *`",
                      if (!claude_user) ", except Claude-User")
  }
  sprintf(
    paste0("`User-agent: %s` (line %d) names %s, as %s %s in %s already ",
           "%s. %s, so %s%s the rules of %s together. %s"),
    ai_training_name(token), at, crawler, if (several) "lines" else "line",
    joined_and(as.character(shown), n - length(shown)),
    if (several) "earlier groups" else "an earlier group",
    if (several) "do" else "does", merge,
    if (!is.null(bing_apart)) "on Google " else if (limited) "there " else "",
    follows, if (several) "all these groups" else "both groups", advice
  )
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
# says that the line can be deleted, except in a file with a line that only
# Bing's own crawlers obey: there it says who reads this line and not the one
# it repeats, and ends in bing_names_note (ROBO-tteivedo). Nor where Bing's
# parser refuses the file (bing_change_note()), nor where another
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
    )), " ", bing_change_note(groups, bing_names_note))
  } else {
    apart <- engine_joins(groups, views, at)
    for (reader in engine_readers(groups)) {
      view <- views(reader)
      own <- view$agent_group[match(at, view$agent_line)]
      other <- view$agent_group[match(first_line, view$agent_line)]
      apart <- apart | (!is.na(own) & (is.na(other) | own != other))
    }
    ifelse(apart, paste0(". ", bing_change_note(groups, engine_groups_note)),
           user_agent_delete(groups))
  }
  marked <- cloudflare_holds(groups$markers, at)
  either <- marked | cloudflare_holds(groups$markers, first_line)
  ending[either] <- sprintf(
    ". Line %d is in text marked as Cloudflare's.",
    ifelse(marked, at, first_line)[either]
  )
  message <- sprintf(
    paste0("`User-agent: %s` (line %d) repeats `User-agent: %s` (line %d) ",
           "in the same group. Product tokens match case-insensitively (RFC ",
           "9309 section 2.2.1), so %sthe group names the same crawler with ",
           "or without this line%s"),
    ai_training_name(agents$name[repeated]), at,
    ai_training_name(agents$name[first[repeated]]), first_line,
    ifelse(apart | groups$bing_unavailable, "for Google ", ""), ending
  )
  check_rows("user_agent_duplicate_in_group", at, message)
}

# How such a row ends where no reader's own grouping needs the line.
user_agent_delete <- function(groups) {
  note <- bing_change_note(groups)
  if (is.null(note)) ", and the line can be deleted." else paste0(". ", note)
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
  # AdIdxBot obeys no line that Bingbot does not.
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
    if (isTRUE(groups$bing_bare)) {
      return(paste("These groups have the same rules as written.",
                   bing_bare_note))
    }
    same_rules_message(
      info$first_line[[first]], info$first_line[m[-1L]],
      agents$name[rows], vapply(kept[own], same_rules_shown, ""), cap,
      info$first_line[m][info$group[m] %in% groups$marked]
    )
  }, "")
  line <- info$first_line[vapply(members, `[[`, 0L, 1L)]
  check_rows("user_agent_groups_same_rules", line, unname(message))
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
# rules as shown. `marked`: the first lines of those groups in text marked as
# Cloudflare's: nobody can put these groups together in the site's own file.
same_rules_message <- function(at, others, names, rules, cap = 5L,
                               marked = NULL) {
  several <- length(others) > 1L
  if (length(marked) > 0L) {
    return(sprintf(
      paste("The group at line %d and the %s %s give their crawlers",
            "the same rules, %s"),
      at, if (several) "groups at lines" else "group at line",
      same_rules_list(as.character(others), cap, "group"),
      sprintf("as written. Line %d is in text marked as Cloudflare's.",
              marked[[1L]])
    ))
  }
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
# block is a Disallow of every path here (whole_site_disallow()), also beside an
# Allow of some paths: those stay open on Google and Bing, and Yandex opens the
# others too (#235). An every-path Allow is no such split: every engine allows,
# and `Allow: /` is disallow_tied_by_allow's. One warning per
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
  named <- agents[keep, , drop = FALSE]
  id <- ifelse(named$global, "*", named$key)
  # Every value written for a crawler, as written (ROBO-txnzyugl), and the
  # cut lines behind them (ROBO-zqyqbudf; none for `*`, which is not cut).
  written <- written_agent_names(id, named$crawler, named$cut)
  cut_rows <- written_cut_rows(id, named$cut, named$noted)
  pair <- data.frame(id = id, group = named$group, stringsAsFactors = FALSE)
  pair <- pair[!duplicated(paste(pair$id, pair$group, sep = "\n")), ,
               drop = FALSE]
  if (nrow(pair) == 0L) {
    return(none)
  }
  flags <- list(empty = rules$type == "disallow" & rules$empty,
                root = whole_site_disallow(rules),
                allow = rules$type == "allow" & !rules$empty)
  flags$every <- flags$allow & whole_site_value(rules$value)
  hit <- empty_disallow_blocked_ids(pair, rules$group, flags,
                                    max(agents$group))
  if (length(hit) == 0L) {
    return(none)
  }
  # Lookups by integer index, built once (ROBO-hmpzayxr): every crawler a
  # group names, before the pairs are cut to the hits, and each group's empty
  # and root rule lines, by group number. A set reads only its own.
  per_group <- function(x, group) {
    split(x, factor(group, seq_len(max(agents$group))))
  }
  known <- list(
    bare = groups$bing_bare,
    ids_of_group = per_group(pair$id, pair$group),
    empty_lines = per_group(rules$line[flags$empty], rules$group[flags$empty]),
    root_lines = per_group(rules$line[flags$root], rules$group[flags$root]),
    markers = groups$markers, marked = groups$marked
  )
  pair <- pair[pair$id %in% hit, , drop = FALSE]
  first_root <- rules$line[flags$root][match(pair$group,
                                             rules$group[flags$root])]
  # Both split by id in factor()'s level order, the session collation's,
  # which is the order a message names its crawlers: kept as it was.
  anchor <- vapply(split(first_root, pair$id), min, 0L,
                   na.rm = TRUE)
  groups_of <- split(pair$group, pair$id)
  # Each id's place in `written` and `cut_rows`, and each anchor's rule row.
  in_written <- match(names(anchor), names(written))
  anchor_row <- match(anchor, rules$line)
  holds <- empty_disallow_holds(groups, views, hit, flags, bing_follows)
  anchor_hit <- match(names(anchor), hit)
  # An engine can also be left out because it reads a line of these as no rule.
  alike <- all(engine_parts_alike(groups, views, agents$line))
  sets <- split(seq_along(anchor), factor(anchor, sort(unique(anchor))))
  message <- vapply(sets, function(at_set) {
    ids <- names(anchor)[at_set]
    names <- unlist(lapply(seq_along(ids), function(i) {
      if (ids[[i]] == "*") "*" else
        ai_training_name(written[[in_written[[at_set[[i]]]]]])
    }), use.names = FALSE)
    cut_at <- unlist(cut_rows[in_written[at_set]], use.names = FALSE)
    is_set <- anchor_hit[at_set]
    paste0(
      empty_disallow_message(
        ids, names, rules[anchor_row[[at_set[[1L]]]], ], groups_of[at_set],
        known,
        list(bing = all(holds$bing[is_set]), yandex = all(holds$yandex[is_set]),
             freed = names(holds$freed)[holds$freed %in% ids], alike = alike,
             opened = any(holds$opened[is_set]),
             longer = any(holds$longer[is_set])),
        cap
      ),
      cut_agent_note(named$name[cut_at], named$line[cut_at],
                     named$hidden[cut_at])
    )
  }, "")
  data.frame(line = as.integer(names(sets)), message = unname(message),
             stringsAsFactors = FALSE)
}

# The tokens whose rules, merged over their groups, hold an empty `Disallow:`
# and a full block and no every-path Allow (`flags` over the rules, of the
# groups `rule_group`).
empty_disallow_blocked_ids <- function(pair, rule_group, flags, n_groups) {
  has <- lapply(flags, function(flag) {
    in_group <- tabulate(rule_group[flag], n_groups)[pair$group] > 0L
    rowsum(as.integer(in_group), pair$id, reorder = FALSE)[, 1L] > 0L
  })
  names(has$empty)[has$empty & has$root & !has$every]
}

# Per token of `hit`, whether Bing blocks it (`bing`) and Yandex gives it an
# empty `Disallow:` (`yandex`), each by its own parse (ROBO-krwiccrm). `freed`
# holds the tokens whose Bing crawler was blocked by exact field names alone
# and is not as it reads the file, by the name of that crawler. `opened`: an
# Allow opens some paths on Google. Then an Allow that Bing gives a token does
# not lift its block either, unless it is one of every path. An Allow that is
# too short to win lifts no block at all (bing_shut_out()).
empty_disallow_holds <- function(groups, views, hit, flags, bing_follows) {
  opened <- !crawler_blocks(groups, views, "google", hit)$block
  blocked <- function(reader, as, opened) {
    own <- crawler_blocks(groups, views, reader, as)
    own$block | (opened & own$covers)
  }
  star <- !is.null(groups$bing_crawlers) &&
    bing_star_is_bingbot(groups$agents, groups$bing_crawlers)
  key_of <- names(bing_follows)
  if (star) {
    key_of[key_of == "bingbot"] <- "*"
  }
  freed <- bing_freed_crawlers(
    bing_follows, groups$rules$line[flags$root],
    groups$rules$line[flags$every], key_of %in% hit[opened]
  )
  shut <- vapply(names(bing_crawler_labels), function(own) {
    as <- if (star && own == "bingbot") "*" else own
    bing_shut_out(views, own, as %in% hit[opened])
  }, NA)
  freed <- freed[!shut[names(freed)]]
  if (star) {
    freed[names(freed) == "bingbot"] <- "*"
  }
  bing <- blocked("bing", hit, opened)
  for (own in intersect(names(bing_crawler_labels), hit)) {
    bing[hit == own] <- shut[[own]] || own %in% freed ||
      blocked(own, own, opened[hit == own])
  }
  if (star && "*" %in% hit && !"*" %in% freed) {
    bing[hit == "*"] <- bing[hit == "*"] && (
      shut[["bingbot"]] || blocked("bingbot", "bingbot", opened[hit == "*"])
    )
  }
  yandex <- crawler_blocks(groups, views, "yandex", hit)
  list(bing = bing, yandex = yandex$empty, freed = freed,
       opened = opened, longer = yandex$longer)
}

# Whether the rules that Bing's crawler `own` gets keep it out of every page,
# as search_crawlers_blocked says it, or because its longest Disallow of every
# path is longer than each Allow. For one that is `opened`, only an Allow of
# every path counts: the others open what the row says that an Allow opens.
bing_shut_out <- function(views, own, opened) {
  rules <- native_crawler_rules(views, own, own)
  if (is.null(rules)) {
    return(FALSE)
  }
  if (!is.null(whole_site_rule(rules))) {
    return(TRUE)
  }
  every <- whole_site_value(rules$value)
  size <- lengths(rules$value)
  disallow <- rules$type == "disallow"
  lifts <- !disallow & (every | !opened)
  max(0L, size[every & disallow]) > max(0L, size[lifts])
}

# Bing's crawlers that the full blocks on the lines `root` block by exact
# field names and not as they read the file (`bing_follows`), named by
# themselves. Any Allow lifts a block, but for a crawler that is `opened` only
# one on the lines `every`, of every path.
bing_freed_crawlers <- function(bing_follows, root, every, opened) {
  blocks <- function(view, opened) {
    line <- as.integer(names(view))
    any(line %in% root) &&
      !any(view == "allow" & (!opened | line %in% every))
  }
  freed <- names(bing_follows)[as.logical(mapply(function(view, opened) {
    blocks(view$exact, opened) && !blocks(view$own, opened)
  }, bing_follows, opened))]
  stats::setNames(freed, freed)
}

# What an empty_disallow_with_full_block row says to do with `lines`, to get
# the rule `to` in their place. A line is changed only when its group names no
# crawler outside the report (`shared`); otherwise their rules would change too.
# It is never deleted: the User-agent lines of a group left without a rule join
# the next one (#131).
empty_disallow_change <- function(lines, shared, every, to, global_only,
                                  several) {
  them <- if (several) "them" else "it"
  if (shared) {
    return(sprintf(
      paste0("give %s a group of %s own with the same rules, but with ",
             "%s instead of %s, which other crawlers share"),
      them, if (several) "their" else "its", to, joined_rule_lines(lines)
    ))
  }
  paste("change", empty_disallow_lines(lines, every,
                                       if (global_only) "`*`" else them),
        "to", to)
}

# One empty_disallow_with_full_block message: the crawlers `ids`, written as
# `names`, whose first full block is `rule`, a row of the rules. `groups_of`
# holds each one's groups; `known` the lookups by group; `on` what Bing and
# Yandex do for all of them, and whether an Allow opens some paths for one of
# them (`opened`). A pair involving marked text gets no edit (#279).
empty_disallow_message <- function(ids, names, rule, groups_of, known, on,
                                   cap) {
  global_only <- identical(names, "*")
  several <- global_only || length(names) > 1L
  crawlers <- if (global_only) {
    "every crawler that follows `User-agent: *`"
  } else {
    shown <- names[seq_len(min(cap, length(names)))]
    shown[shown == "*"] <- "every crawler that follows `User-agent: *`"
    joined_and(shown, length(names) - length(shown))
  }
  # A group's rule lines that the message names.
  lines_in <- function(by, gs) sort(unlist(by[gs], use.names = FALSE))
  gs <- unique(unlist(groups_of, use.names = FALSE))
  empties <- lines_in(known$empty_lines, gs)
  # Every Disallow of every path: one left in place still blocks.
  blocks <- lines_in(known$root_lines, gs)
  # The groups holding the lines named: each rule line is in one group.
  with_empty <- gs[lengths(known$empty_lines[gs]) > 0L]
  with_root <- gs[lengths(known$root_lines[gs]) > 0L]
  signature <- vapply(groups_of, function(g) {
    paste(lines_in(known$empty_lines, g), collapse = " ")
  }, "")
  reach <- if (all(c(with_empty, with_root) == rule$group)) {
    empty_disallow_reach(empties)
  } else if (length(unique(signature)) > 1L) {
    "each reach some of them through the group merge"
  } else {
    empty_disallow_reach(empties, if (global_only) "the same crawlers" else
      crawlers)
  }
  marked <- blocks[cloudflare_holds(known$markers, blocks)]
  fixed <- length(marked) > 0L || any(gs %in% known$marked) ||
    any(cloudflare_holds(known$markers, empties))
  advice <- function(lines, lg, every, to) {
    shared <- !all(unlist(known$ids_of_group[lg], use.names = FALSE) %in% ids)
    empty_disallow_change(lines, shared, every, to, global_only, several)
  }
  paste0(
    empty_disallow_reading(rule, crawlers, joined_rule_lines(empties), reach,
                           on),
    if (length(marked) > 0L) {
      sprintf(" Line %d is in text marked as Cloudflare's.", marked[[1L]])
    },
    # A changed line does the same for every reader only in the same groups.
    if (isTRUE(known$bare)) {
      paste0(" ", bing_bare_note)
    } else if (on$bing && on$yandex && on$alike && !fixed) {
      sprintf(
        " If %s meant to be let in, %s; if %s meant to be kept out%s, %s.",
        if (several) "these crawlers are" else paste(names[[1L]], "is"),
        advice(blocks, with_root, "rule that blocks every path",
               "an empty `Disallow:`"),
        if (several) "they are" else "it is",
        if (on$opened) " of all other paths" else "",
        advice(empties, with_empty, "empty `Disallow:`", "`Disallow: /`")
      )
    } else if (!on$alike) {
      paste0(" ", engine_groups_note)
    }
  )
}

# The `lines` to change: named one by one or, where they are many, as every
# rule of that kind (`every`) in the groups of the crawlers, since a range with
# a count could hold lines to keep.
empty_disallow_lines <- function(lines, every, whose, cap = 5L) {
  if (length(lines) <= cap) {
    return(joined_rule_lines(lines))
  }
  sprintf("each %s in the groups that name %s", every, whose)
}

# How the empty `Disallow:` lines `empties` reach the crawlers of the full
# block: from its group, or `through` the group merge, for the crawlers it
# names.
empty_disallow_reach <- function(empties, through = NULL) {
  one <- length(empties) == 1L
  if (is.null(through)) {
    return(paste(if (one) "is" else "are", "in the same group"))
  }
  sprintf("%s %s through the group merge", if (one) "reaches" else "reach",
          through)
}

# How the engines read the full block `rule` and the empty `Disallow:` lines
# `empties`. `on$longer`: Yandex gives a crawler a longer Disallow too.
empty_disallow_reading <- function(rule, crawlers, empties, reach, on) {
  paste0(
    sprintf(
      paste0("%s`Disallow: %s` (line %d) covers every path for %s, and the ",
             "empty `Disallow:` on %s %s. %s an empty `Disallow:` and %s ",
             "every path%s"),
      if (on$bing) "" else "On Google, ",
      ai_training_name(render_validation_line(charToRaw(rule$value))),
      rule$line, crawlers, empties, reach,
      if (on$bing) "Google and Bing ignore" else "Google ignores",
      if (on$bing) "block" else "blocks",
      if (on$opened) " that no `Allow` opens" else ""
    ),
    if (on$bing && length(on$freed) > 0L) {
      sprintf(" (but Bing does not for %s, which reads the groups otherwise)",
              paste(bing_crawler_labels[on$freed], collapse = " or "))
    },
    if (on$yandex) {
      paste("; Yandex reads it as", if (on$longer) {
        "allowing every path that no longer `Disallow` matches"
      } else {
        "allowing every path and blocks nothing"
      })
    },
    "."
  )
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

# One report of joined_user_agent_diagnostics() as list(line, severity, code,
# message). `join` is one of joined_earlier_agents(): the rows of `agents` of
# the joined line (`i`), its group's first line (`group_start`) and the agents
# named before it (`earlier`), with `more` of them not named. `lifts`: an
# earlier agent is also named on another User-agent line, whose block an empty
# `Disallow:` may lift on Yandex, so that advice is left out. `from`: the last
# line naming each of `earlier`; `hidden_from`: a line no later than any
# naming the `more` crawlers not named. `known` holds what every row reads:
# `agents`, `parsed`, joined_stack_lines() (`lines`), joined_crawler_lines(),
# joined_group_rules() and engine_reach() (`reach`): a message says what Bing
# and Yandex do, and gives advice, only where their own parses bear it out.
joined_user_agent_row <- function(join, known) {
  agents <- known$agents
  join$prev <- agents$line[[join$i - 1L]]
  join$cur <- agents$line[[join$i]]
  # Whether `earlier` stands for more than one agent.
  join$plural <- length(join$earlier) + join$more > 1L
  if (identical(join$kind, "blank")) {
    severity <- "info"
    code <- "user_agent_joined_across_blank"
    message <- joined_across_blank_message(join, known)
    named <- c(join$i, join$earlier)
  } else {
    severity <- "warning"
    code <- "user_agent_joined_across_directive"
    message <- joined_across_directive_message(join, known)
    # The message names the opener as well, which may also be in `earlier`.
    named <- unique(c(join$i, join$group_start, join$earlier))
  }
  list(line = join$cur, severity = severity, code = code,
       message = paste0(message, cut_agent_note(agents$name[named],
                                                agents$cut_line[named],
                                                agents$hidden[named])))
}

# How a joined row writes the agents of `rows`: the line as written, or the
# crawler as `crawler` gives it, the token Google reads for a line hiding a
# directive key (ROBO-bkzqgvai).
joined_agent_names <- function(agents, rows, column = "crawler", star = "*") {
  ifelse(agents$global[rows], star, ai_training_name(agents[[column]][rows]))
}

# joined_agent_names() in words that say who a `*` line names.
joined_agent_crawlers <- function(agents, rows) {
  joined_agent_names(agents, rows,
                     star = "every crawler that follows `User-agent: *`")
}

# What the crawlers of `of`, a column of engine_reach(), follow is as a
# sentence says: all of the group's rules (`gives`) or none of them.
joined_reach_agrees <- function(of, gives) {
  all(of %in% c(NA, if (gives) "all" else "none"))
}

# `line` where it lies before `cur`, else NA.
line_before <- function(line, cur) {
  if (!is.na(line) && line < cur) line else NA_integer_
}

# The user_agent_joined_across_blank message, but for its cut agents' note.
joined_across_blank_message <- function(join, known) {
  agents <- known$agents
  lines <- known$lines
  reach <- known$reach
  earlier <- join$earlier
  named <- c(join$i, earlier)
  group <- agents$group[[join$i]]
  readers <- joined_bing_readers(agents, named)
  bing_joins <- !lines$bing_unavailable &&
    joined_reach_agrees(c(reach$bing[named], reach$bingbot[named]), TRUE)
  bing_one <- bing_joins && !joined_unread(readers, group, known)
  yandex <- joined_blank_yandex(join, known)
  engines <- if (lines$bing_unavailable) {
    joined_bing_unavailable(join, lines)
  } else if (bing_joins &&
               joined_unread(c(readers, "yandex"), group, known)) {
    # What Yandex does with the lines between, but no advice.
    c(yandex$text, joined_unread_note)
  } else if (bing_joins && !is.null(yandex$text)) {
    paste0(yandex$text, if (!group %in% known$marked) yandex$advice)
  } else if (!bing_one || !yandex$one) {
    engine_groups_note
  }
  paste(c(sprintf(
    paste0("`User-agent: %s` (line %d) shares a group with %s: only blank ",
           "or comment lines come between them, and a `User-agent` line ",
           "starts a new group only after an `Allow` or `Disallow` line. ",
           "%s one group, so the rules on %s apply to %s%s."),
    joined_agent_names(agents, join$i, "name"), join$cur,
    joined_and(
      sprintf("`User-agent: %s` (line %d)",
              joined_agent_names(agents, earlier, "name"),
              agents$line[earlier]), join$more
    ),
    if (bing_one && yandex$one) "Google, Bing and Yandex read" else
      if (bing_one) "Google and Bing read" else "Google reads",
    known$group_rules$text[[group]],
    if (join$plural) "all of them" else "both",
    joined_block_text(known, group, bing_one, yandex$one)
  ), engines), collapse = " ")
}

# What a user_agent_joined_across_blank row says of Yandex: `one`, whether it
# reads one group too, as where only a lone form feed comes between, a line it
# skips; and the `text` where it ends the group for the crawlers named earlier,
# with the `advice` for that, or where a line it reads untested comes between
# (#242). NULL otherwise.
joined_blank_yandex <- function(join, known) {
  lines <- known$lines
  yandex <- known$reach$yandex
  earlier <- join$earlier
  # From the first line that names one of the earlier crawlers.
  from <- min(join$from, if (join$more > 0L) join$hidden_from)
  end <- line_before(lines$next_yandex[[from]], join$cur)
  unread <- line_before(lines$next_unread[[from]], join$cur)
  last_end <- line_before(lines$next_yandex[[join$prev]], join$cur)
  splits <- !is.na(last_end) && joined_reach_agrees(yandex[earlier], FALSE) &&
    join$more == 0L && !any(known$blocks$yandex_rules[earlier])
  text <- if (is.na(end) && !is.na(unread)) {
    sprintf("Yandex's reading of line %d is untested.", unread)
  } else if (splits) {
    joined_yandex_split(
      join, known, last_end,
      line_before(lines$next_unread[[join$prev]], last_end)
    )
  }
  list(one = is.na(end) && is.na(unread) &&
         identical(unique(yandex[c(join$i, earlier)]), "all") &&
         !joined_unread("yandex", known$agents$group[[join$i]], known),
       text = text, advice = if (splits) joined_split_advice(join, known))
}

# What Yandex does with a run only blank or comment lines break, the first of
# them that ends it on line `end`. `unread`: a line before that whose reading
# is untested, or NA.
joined_yandex_split <- function(join, known, end, unread) {
  names <- joined_agent_names(known$agents, join$earlier, star = "`*`")
  short <- joined_and(names, join$more)
  sprintf(
    paste0("Yandex ends a group at every blank or comment line, as ",
           "at line %d%s, and gives %s no rules."),
    end, if (is.na(unread)) "" else
      sprintf(" (its reading of line %d is untested)", unread), short
  )
}

# What to do about such a split.
joined_split_advice <- function(join, known) {
  if (isTRUE(known$bare)) return(paste0(" ", bing_bare_note))
  names <- joined_agent_names(known$agents, join$earlier, star = "`*`")
  short <- joined_and(names, join$more)
  sprintf(
    paste0(" If %s meant to share these rules, remove the blank or ",
           "comment lines; if not, give %s %s own rules before line %d."),
    if (join$plural) "they are all" else "both are", short,
    if (join$plural) "their" else "its", join$cur
  )
}

# The sentence of a joined row in a file Bing's parser refuses: the first line
# where Yandex ends the run, or the first of a kind no capture covers
# (stack_break_lines()), if any lies before the joined line.
joined_bing_unavailable <- function(join, lines) {
  off <- if (!lines$yandex_agent[[join$prev]]) join$prev else
    if (lines$yandex_agent[[join$cur]]) NA_integer_ else join$cur
  bing_stack_unavailable(
    line_before(lines$next_yandex[[join$prev]], join$cur),
    line_before(lines$next_unread[[join$prev]], join$cur), off
  )
}

# The user_agent_joined_across_directive message, but for its cut agents'
# note.
joined_across_directive_message <- function(join, known) {
  agents <- known$agents
  lines <- known$lines
  group <- agents$group[[join$i]]
  first_line <- agents$line[[join$group_start]]
  between <- joined_directives_between(join, known)
  engines <- if (lines$bing_unavailable) {
    joined_bing_unavailable(join, lines)
  } else {
    joined_engines_text(join, known)
  }
  if (is.null(engines)) {
    engines <- engine_groups_note
  } else if (!lines$bing_unavailable &&
               !identical(engines, joined_unread_note)) {
    engines <- paste0(engines, ".", if (!group %in% known$marked) {
      joined_advice(join, known, between)
    })
  }
  opener <- joined_agent_names(agents, join$group_start, "name")
  sprintf(
    paste0("`User-agent: %s` (line %d) joins the group that ",
           "%s on line %d. For Google, a `User-agent` ",
           "line starts a new group only after an `Allow` or `Disallow` ",
           "line, and lines %d-%d have none; %s %s not end a group. So the ",
           "rules on %s apply to %s as well as to %s%s. %s"),
    joined_agent_names(agents, join$i, "name"), join$cur,
    if (nzchar(opener)) {
      sprintf("`User-agent: %s` opened", opener)
    } else {
      "opened"
    },
    first_line, first_line, join$cur, between$text,
    if (between$count == 1L) "does" else "do",
    known$group_rules$text[[group]],
    joined_and(joined_agent_crawlers(agents, join$earlier), join$more),
    joined_agent_crawlers(agents, join$i),
    joined_block_text(known, group), engines
  )
}

# The directive lines between a joined line and the User-agent line before
# it: `count` of them, the first three in `line`, how the row writes their
# keys (`key`) and the `text` naming them.
joined_directives_between <- function(join, known) {
  lines <- known$lines
  parsed <- known$parsed
  count <- lines$directive_count[[join$cur]] -
    lines$directive_count[[join$prev]]
  between <- integer()
  at <- join$prev
  while (length(between) < min(count, 3L)) {
    at <- lines$next_directive[[at]]
    between <- c(between, at)
  }
  rows <- lines$row_of[between]
  # A key not in printable ASCII is not quoted; `raw_text` carries it.
  key <- parsed$action[rows]
  unprintable <- Encoding(key) == "bytes" |
    !grepl("^[ -~]+$", key, useBytes = TRUE)
  key[unprintable] <- "unknown field"
  key[!unprintable] <- ai_training_name(key[!unprintable])
  key[parsed$type[rows] == "sitemap"] <- "Sitemap"
  more <- count - length(between)
  text <- joined_and(sprintf("the `%s` on line %d", key, between), more)
  if (more > 0L) {
    text <- paste(text, "lines")
  }
  list(count = count, line = between, more = more, key = key, text = text)
}

# Where Bing and Yandex end the run a crawler named on line `from` is in,
# before the joined line, as `lines` (joined_stack_lines()) reads the file;
# the names are joined_engines_sentence()'s. Bing's end: the first line it
# reads as a Sitemap, Crawl-delay or unknown field (stack_break_lines()), one
# it reads as malformed coming first being untested there (ROBO-ndiuemji), with
# the similar line named for a colon-less Disallow (`bing_tested`;
# ROBO-twkgigtz).
joined_run_ends <- function(from, lines, join, known) {
  rule_line <- known$group_rules$first[[known$agents$group[[join$i]]]]
  # A break cuts the crawler off only where a line the engine reads as
  # User-agent follows it before the group's first rule: with none, as when
  # the joined line is no User-agent line to it, the rules still reach the run
  # the break sealed (ROBO-gkwhuxhz).
  cuts <- function(next_break, next_agent) {
    at <- line_before(next_break[[from]], join$cur)
    if (is.na(at) || is.na(line_before(next_agent[[at]], rule_line))) {
      return(NA_integer_)
    }
    at
  }
  bing <- cuts(lines$next_bing, lines$next_bing_agent)
  bing_unread <- cuts(lines$next_bing_unread, lines$next_bing_agent)
  if (isTRUE(bing_unread > bing)) {
    bing_unread <- NA_integer_
  }
  yandex <- cuts(lines$next_yandex, lines$next_yandex_agent)
  unread <- cuts(lines$next_unread, lines$next_yandex_agent)
  # A crawler named on a line an engine does not read as User-agent gets
  # nothing from that line there, the end then being `from` itself
  # (ROBO-gkwhuxhz).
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
  reads <- vapply(known$crawler_lines[c("bingbot", "adidxbot")], function(own) {
    !is.null(own) && own$bing_agent[[from]]
  }, NA)
  list(bing = bing, bing_unread = bing_unread, yandex = yandex,
       unread = unread, bing_self = bing_self, yandex_self = yandex_self,
       bing_only = bing_crawler_labels[bing_self & reads],
       bing_tested = if (is.na(bing_unread)) "" else {
         lines$bing_tested[[bing_unread]]
       })
}

# Whether joined_engines_sentence() for `ends` (joined_run_ends()) holds for a
# crawler that follows `bing` and `yandex` (elements of engine_reach()) there.
joined_ends_hold <- function(ends, bing, yandex) {
  holds <- function(end, untested, of) {
    is.na(end) && !is.na(untested) || joined_reach_agrees(of, is.na(end))
  }
  holds(ends$bing, ends$bing_unread, bing) &&
    holds(ends$yandex, ends$unread, yandex)
}

# What Bing and Yandex give the earlier crawlers, read from the last line
# naming each: a break after it cuts it off, so an engine that may join
# across the lines before the joined one is never named for a crawler a break
# cut off (ROBO-byybbdct). NULL where their own parses do not bear a sentence
# out, and joined_unread_note where an engine that would give the rules does
# not read all of them as rules (#239).
joined_engines_text <- function(join, known) {
  agents <- known$agents
  reach <- known$reach
  crawler_lines <- known$crawler_lines
  earlier <- join$earlier
  sentence <- function(ends) do.call(joined_engines_sentence, ends)
  # Each crawler is read from its own lines (`crawler_lines`).
  ends <- lapply(seq_along(earlier), function(j) {
    own <- if (!is.null(crawler_lines)) {
      crawler_lines[[agents$bing_crawler[[earlier[[j]]]]]]
    }
    joined_run_ends(join$from[[j]], if (is.null(own)) known$lines else own,
                    join, known)
  })
  true <- all(vapply(seq_along(ends), function(j) {
    joined_ends_hold(ends[[j]], reach$bing[[earlier[[j]]]],
                     reach$yandex[[earlier[[j]]]])
  }, NA))
  text <- vapply(ends, sentence, "")
  # Bingbot, where it falls back to `*` and reads the file otherwise than the
  # other crawlers that do.
  star <- match(TRUE, agents$global[earlier])
  star_text <- NULL
  if (!is.na(star) && isTRUE(crawler_lines$star_bingbot)) {
    star_ends <- joined_run_ends(join$from[[star]], crawler_lines$bingbot,
                                 join, known)
    true <- true &&
      joined_ends_hold(star_ends, reach$bingbot[[earlier[[star]]]], NA)
    star_text <- sentence(star_ends)
    if (star_text == text[[star]]) star_text <- NULL
  }
  if (!true) {
    return(NULL)
  }
  unnamed <- joined_unnamed_ends(join, known)
  read <- c(
    mapply(joined_rules_read, ends, joined_bing_readers(agents, earlier),
           MoreArgs = list(join, known)),
    is.null(unnamed) || joined_rules_read(unnamed, "bing", join, known),
    is.null(star_text) || joined_rules_read(star_ends, "bingbot", join, known)
  )
  if (!all(read)) {
    return(joined_unread_note)
  }
  names <- joined_agent_crawlers(agents, earlier)
  if (!is.null(star_text)) {
    names[agents$global[earlier]] <-
      "every other crawler that follows `User-agent: *`"
  }
  joined_engines_list(text, names, join$from, join$more,
                      if (!is.null(unnamed)) sentence(unnamed), star_text)
}

# Whether each engine that `ends` (joined_run_ends()) says gives the rules, or
# may give them, reads all of them as rules: Yandex, and Bing as `reader`.
joined_rules_read <- function(ends, reader, join, known) {
  group <- known$agents$group[[join$i]]
  reads <- function(end, who) !is.na(end) || !joined_unread(who, group, known)
  reads(ends$bing, reader) && reads(ends$yandex, "yandex")
}

# Which reader of joined_unread_rules() Bing's answers for the agents of `rows`
# come from.
joined_bing_readers <- function(agents, rows) {
  key <- ifelse(agents$global[rows], "*", agents$key[rows])
  ifelse(key %in% names(bing_crawler_labels), key, "bing")
}

# Whether one of `readers` does not read each rule line of `group` as a rule.
joined_unread <- function(readers, group, known) {
  any(vapply(unique(readers), function(reader) {
    known$unread[[reader]][[group]]
  }, NA))
}

joined_unread_note <- paste(
  "Not every crawler reads all of these rules as Google does, so check",
  "what each does before you change this line."
)

# The joined_run_ends() of the crawlers counted but not named, or NULL where
# they are not known. They are named no earlier than `hidden_from`, and a
# later line has no break that its run lacks; so when Bing and Yandex
# conclude for `hidden_from` as for the line before the joined one, they
# conclude so for each of them, who join that line's sentence. Each may be any
# of Bing's crawlers, so all readings must agree.
joined_unnamed_ends <- function(join, known) {
  if (join$more == 0L) {
    return(NULL)
  }
  gives <- function(ends) c(is.na(ends$bing), is.na(ends$yandex))
  prev <- joined_run_ends(join$prev, known$lines, join, known)
  agree <- vapply(
    c(list(known$lines), known$crawler_lines[c("bingbot", "adidxbot")]),
    function(own) {
      is.null(own) ||
        identical(gives(joined_run_ends(join$hidden_from, own, join, known)),
                  gives(prev))
    }, NA
  )
  if (all(agree)) prev
}

# The sentences (`text`) of the crawlers `names`, named last on the lines
# `from`, as one text: crawlers with the same sentence share it, the latest
# named first. `unnamed`: the sentence of the `more` crawlers not named, NULL
# where no engine is said to give them the rules. `star`: Bingbot's, where it
# falls back to `*` and differs from the other crawlers that do.
joined_engines_list <- function(text, names, from, more, unnamed, star) {
  sets <- unique(text[order(from, decreasing = TRUE)])
  if (!is.null(unnamed) && !unnamed %in% sets) {
    sets <- c(unnamed, sets)
  }
  others <- sprintf("%d other crawler%s", more, if (more == 1L) "" else "s")
  engines <- vapply(sets, function(set) {
    in_set <- text == set
    to <- if (any(in_set)) {
      joined_and(names[in_set], if (identical(set, unnamed)) more else 0L)
    } else {
      others
    }
    paste(set, "\001 to", to)
  }, "", USE.NAMES = FALSE)
  if (!is.null(star)) {
    engines <- c(engines, paste(star, "\001 to Bingbot"))
  }
  if (more > 0L && is.null(unnamed)) {
    engines <- c(engines, sprintf(paste("Whether Bing and Yandex give them",
                                        "to the %s depends on where each is",
                                        "named"), others))
  }
  engines[[1L]] <- sub("\001", "these rules", engines[[1L]], fixed = TRUE)
  paste(sub("\001", "them", engines, fixed = TRUE), collapse = ". ")
}

# The advice of a user_agent_joined_across_directive row, "" for none.
# `between`: joined_directives_between().
joined_advice <- function(join, known, between) {
  if (isTRUE(known$bare)) return(paste0(" ", bing_bare_note))
  file_level <- known$lines$group_count[[join$cur]] ==
    known$lines$group_count[[join$prev]]
  unmeant <- joined_unmeant_advice(join, known, between, file_level)
  meant <- if (file_level) joined_meant_advice(join, known, between)
  names <- joined_agent_names(known$agents, join$earlier)
  if (is.null(unmeant) && is.null(meant)) {
    return("")
  }
  who <- paste(joined_and(sprintf("`%s`", names), join$more),
               if (join$plural) "were" else "was")
  if (is.null(unmeant)) {
    return(sprintf(" If %s meant to get these rules, %s.", who, meant))
  }
  sprintf(" If %s not meant to get these rules, %s%s.", who, unmeant,
          if (is.null(meant)) "" else {
            sprintf("; if %s meant to, %s",
                    if (join$plural) "they were" else "it was", meant)
          })
}

# The advice for agents not meant to get the rules. Where an earlier agent
# is named on another User-agent line too, an empty `Disallow:` may lift a
# block that line puts it under on Yandex (`lifts`), so then only the
# deletion is offered, if any. `file_level`: the directives between belong to
# the file, not to a group.
joined_unmeant_advice <- function(join, known, between, file_level) {
  # Deleting a named crawler's line leaves it to a `User-agent: *` group,
  # whose rules it then gets on every engine (ROBO-ndiuemji); deleting a
  # `*` line leaves nothing to fall back to.
  delete <- if (file_level && join$i - join$group_start == 1L &&
                  known$agents$global[[join$group_start]]) {
    sprintf("delete line %d if it is there only to hold %s",
            known$agents$line[[join$group_start]], if (between$count == 1L) {
              sprintf("the `%s`", between$key)
            } else {
              "the lines after it"
            })
  }
  if (join$lifts) {
    return(delete)
  }
  sprintf(paste0("end %s group before line %d with an empty `Disallow:` ",
                 "line, which blocks nothing%s"),
          if (join$plural) "their" else "its", join$cur,
          if (is.null(delete)) "" else paste(", or", delete))
}

# The advice for agents meant to get the rules, checked over the whole group
# from its first line to its first rule once the directives between are moved
# out (ROBO-byybbdct). Any other line left in it that Bing reads as neither a
# User-agent line nor a blank or comment line (another directive, a
# `User-agent` typo, a line Google reads as no field) still ends the run on
# Bing or is untested there, but for a single word that is no field name, so
# the move is not offered (NULL); a blank or comment line, or a line Yandex
# ends a run at or reads untested (`yandex_count`, the lines Bing does not
# count), leaves Yandex's reading as it was, so only
# Google and Bing are said to read one group. Where Bing's reading of every
# line moved is untested, it is not said to split the group now.
joined_meant_advice <- function(join, known, between) {
  lines <- known$lines
  agents <- known$agents
  first_line <- agents$line[[join$group_start]]
  rule_line <- known$group_rules$first[[agents$group[[join$i]]]]
  only_these <- function(count) {
    count[[rule_line]] - count[[first_line]] == between$count
  }
  if (!only_these(lines$other_count)) {
    return(NULL)
  }
  moved <- if (between$count == 1L) {
    sprintf("line %d", between$line)
  } else {
    paste("lines", joined_and(as.character(between$line), between$more))
  }
  sprintf("move %s out from between the `User-agent` lines, so %s", moved,
          if (!is.na(joined_run_ends(join$prev, lines, join, known)$bing)) {
            "Bing reads one group too"
          } else if (lines$yandex_count[[rule_line]] ==
                       lines$yandex_count[[first_line]]) {
            "every parser reads one group"
          } else {
            "Google and Bing read one group"
          })
}

# The user_agent_joined_across_directive sentence on Bing and Yandex, ending
# "gives" for the crawlers that follow. `bing` and `yandex` are the lines
# where each ends the group, NA when none lies before the joined line;
# `bing_unread` and `unread` the first lines between whose reading on that
# engine is untested, NA when none comes before its end. An engine ends the
# group "at" its end line, or "by" it when an untested line comes first.
# `bing_self`, `yandex_self`: the engine does not read the crawler's own
# line, its end, as User-agent; `bing_only` the labels of Bing's crawlers
# that do (ROBO-tteivedo). An engine with
# neither an end nor an untested line gives the rules (ROBO-gkwhuxhz).
# `bing_tested`: the `bing_tested` of `bing_unread` (stack_break_lines()): for
# a colon-less Disallow the similar line is named after "untested"
# (bing_stack_reading(); ROBO-twkgigtz), which keeps Bing's reading apart from
# Yandex's in the sentence.
joined_engines_sentence <- function(bing, bing_unread, yandex, unread,
                                    bing_self = FALSE, yandex_self = FALSE,
                                    bing_only = character(),
                                    bing_tested = "") {
  # `bing_unread` always lies before `bing`: the caller stops at Bing's end.
  if (isTRUE(unread > yandex)) {
    unread <- NA_integer_
  }
  if (is.na(bing) && is.na(yandex)) {
    joined_no_end_sentence(bing_unread, unread, bing_tested)
  } else if (is.na(yandex)) {
    ends <- joined_engine_end(bing, bing_unread, bing_self, "", bing_tested)
    if (is.na(unread)) {
      sprintf("Bing %s, so only Yandex gives", ends)
    } else {
      sprintf(paste("Yandex's reading of line %d is untested; Bing %s,",
                    "so it does not give"), unread, ends)
    }
  } else if (is.na(bing)) {
    ends <- joined_engine_end(yandex, unread, yandex_self)
    if (is.na(bing_unread)) {
      sprintf("Yandex %s, so only Bing gives", ends)
    } else {
      sprintf("%s; Yandex %s, so it does not give",
              bing_stack_reading(bing_unread, bing_tested), ends)
    }
  } else {
    joined_neither_sentence(
      bing, bing_unread, yandex, unread, bing_self, yandex_self,
      paste(bing_only, collapse = " and "), bing_tested
    )
  }
}

# How an engine ends the group at line `end`, as a clause after its name;
# the arguments are those of joined_engines_sentence().
joined_engine_end <- function(end, untested, self, only = "", tested = "") {
  if (self && nzchar(only)) {
    sprintf("reads line %d as a User-agent line only for %s", end, only)
  } else if (self) {
    sprintf("does not read line %d as a User-agent line", end)
  } else if (is.na(untested)) {
    sprintf("ends the group at line %d", end)
  } else {
    sprintf("ends the group by line %d (%s)", end,
            bing_stack_reading(untested, tested, "its"))
  }
}

# joined_engines_sentence() where both engines end the group; `only` is
# `bing_only`, joined. Engines that end it alike share the clause.
joined_neither_sentence <- function(bing, bing_unread, yandex, unread,
                                    bing_self, yandex_self, only,
                                    bing_tested) {
  bing_ends <- joined_engine_end(bing, bing_unread, bing_self, only,
                                 bing_tested)
  yandex_ends <- joined_engine_end(yandex, unread, yandex_self)
  if (identical(bing_ends, yandex_ends)) {
    return(if (bing_self) {
      sprintf(paste("Bing and Yandex do not read line %d as a User-agent",
                    "line, so neither gives"), bing)
    } else if (is.na(unread)) {
      sprintf("Bing and Yandex end the group at line %d, so neither gives",
              bing)
    } else {
      sprintf(paste("Bing and Yandex end the group by line %d (their",
                    "readings of line %d are untested), so neither gives"),
              bing, unread)
    })
  }
  if (!bing_self && !yandex_self) {
    # Said once for both.
    yandex_ends <- sub("^ends the group ", "", yandex_ends)
  }
  sprintf("Bing %s, and Yandex %s, so neither gives", bing_ends, yandex_ends)
}

# joined_engines_sentence() where neither engine ends the group.
joined_no_end_sentence <- function(bing_unread, unread, bing_tested) {
  if (is.na(bing_unread) && is.na(unread)) {
    return("Bing and Yandex both give")
  }
  if (is.na(bing_unread)) {
    return(sprintf(paste("Yandex's reading of line %d is untested, so it",
                         "may give, and Bing gives"), unread))
  }
  if (is.na(unread)) {
    return(sprintf("%s, so it may give, and Yandex gives",
                   bing_stack_reading(bing_unread, bing_tested)))
  }
  if (nzchar(bing_tested)) {
    return(sprintf(paste("%s; Yandex's reading of line %d is untested, so",
                         "either may give"),
                   bing_stack_reading(bing_unread, bing_tested), unread))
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
# is a named agent whose merged groups hold a Disallow of every path
# (whole_site_disallow(); `/$` is not one) and no non-empty Allow; an empty
# Allow does not cancel it, and an empty Disallow only for a crawler of Yandex,
# whose matcher lets it win. Its lost `*` Disallows add nothing, so only its
# lost `*` Allows are listed. `claude_user = FALSE` (a body that is not
# valid UTF-8, claude_reads_bytes()) leaves Claude-User out of every row,
# and the "owned" attribute then holds every row's owned lines, its own
# included. `who` (own_table()): the crawlers with a reader of their own. One
# that gets other rules than those of its groups (`other`) is left out as
# Claude-User is, but for a row that names a `*` rule that Bingbot or AdIdxBot
# obeys by its own reading (`obeyed`, own_bing_lines(), or NULL): that one says
# so (wildcard_row_message(); ROBO-tteivedo). One that gets some of the rules of
# its groups is read without the others (`withheld`), and without the groups
# that this leaves with none (wildcard_passed_over()); a rule that only Google
# reads (`unread`) is none of its own either. `reopens`:
# reader_reopens() for the file, or NULL. A path is reported as reopened for
# a crawler with a reader of its own only where that reader reopens it (#105);
# `as_google` as in wildcard_reopened_read(). Where asking them would take too
# much work, or one of the comparisons with Google's matcher more than `most`
# (wildcard_read_cost()), the "stopped" attribute holds slash_stop()'s counts.
# `size` and `line_bytes` as in wildcard_advice_known().
wildcard_inheritance_diagnostics <- function(groups, claude_user = TRUE,
                                             obeyed = NULL,
                                             who = NULL, reopens = NULL,
                                             as_google = FALSE,
                                             most = 6e7, views = NULL,
                                             size = 0L,
                                             line_bytes = integer()) {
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
  # With no named crawler or no global group there is nothing to inherit.
  # In particular, leave the other readers' tables unevaluated here.
  if (nrow(agents) == 0L || !any(groups$groups$global)) {
    return(list())
  }
  apart <- c(who$key[who$other], if (!claude_user) "claude-user")
  withheld <- stats::setNames(who$withheld, who$key)[!who$other]
  unread <- stats::setNames(who$unread, who$key)[!who$other]
  agents <- agents[!wildcard_passed_over(agents, rules, withheld, unread), ,
                   drop = FALSE]
  # A `*` Allow matching every path is not compared, and the named side's
  # allow-all test uses the same vector (ROBO-gkuuwbgc). It is tested on the
  # value, not the key: the key drops a trailing `*` run, which would also
  # take `/*$*`, where a `$` before the end is literal. `/$` is not one.
  every_path <- rules$type == "allow" & whole_site_value(rules$value)
  # A Disallow that holds white space matches no URL a crawler sends
  # (rule_inner_whitespace), so no crawler loses anything with it (#267).
  void <- rules$type == "disallow" &
    grepl("[\t\v\f ]", rules$value, useBytes = TRUE)
  global <- rules[!rules$empty & !every_path & !void &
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
  cut_rows <- written_cut_rows(agents$key, agents$cut, agents$noted)
  # Crawlers that ignore `*` whether or not a group names them
  # (ROBO-fbbmvbob): a named group loosens nothing for them. Nor for one that
  # ignores robots.txt altogether, as Google says of APIs-Google (#144).
  table <- google_crawler_tokens_v1()
  said <- crawler_token_statements()
  deaf_keys <- ascii_lower(
    said$token[which(said$operator == "Google" & said$ignores == "always")]
  )
  exempt_keys <- c(ascii_lower(
    table$crawler_token[table$group_selection == "exact_only"]
  ), deaf_keys)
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
  root_block <- whole_site_disallow(rules)
  same_as <- match(rules$key, global$key)
  # Yandex's matcher lets an empty Disallow win over `/` (#260).
  opened <- crawler_reader(keys) == "yandex"
  losers <- lapply(seq_along(keys), function(k) {
    key <- keys[[k]]
    agent_groups <- groups_by_key[[k]]
    written_own <- sort(unlist(rows_by_group[agent_groups], use.names = FALSE))
    own <- written_own[!rules$line[written_own] %in%
                         c(withheld[[key]], unread[[key]])]
    judged <- own[!no_op[own]]
    list(
      names = written[[k]],
      crawler = key,
      obeyed = wildcard_obeyed_beside(obeyed[[key]], rules$line[own]),
      cut_names = agents$name[cut_rows[[k]]],
      cut_lines = agents$line[cut_rows[[k]]],
      cut_hidden = agents$hidden[cut_rows[[k]]],
      groups = agent_groups,
      rows = own,
      first_group = min(agent_groups),
      one_group = length(agent_groups) == 1L,
      open = length(judged) > 0L && all(allow_all[judged]),
      # Said of the group: a Disallow that its reader passes over counts.
      allow_only = !any(disallow[written_own]),
      only_blocks = any(disallow[own]) && !any(allow[own]),
      # An explicit grant: `Allow: /` (any every-path Allow) or an empty
      # `Disallow:`, and no other Disallow (owner decision, 2026-11-18).
      grant = !any(disallow[own]) && any(grants[own]),
      full_block = any(root_block[own]) && !any(allow[own]) &&
        !(opened[[k]] && any(grants[own])),
      exempt = key %in% exempt_keys,
      deaf = key %in% deaf_keys,
      apart = key %in% apart,
      # The `*` rules its groups hold too. It misses all others.
      held = sort(unique(same_as[own]))
    )
  })
  star_rules <- rules[
    rules$group %in% groups$groups$group[groups$groups$global], ,
    drop = FALSE
  ]
  star <- wildcard_star_reader(star_rules)
  lost <- wildcard_lost_disallows(losers, rules, global, star, star_rules,
                                  most)
  reopened <- wildcard_reopened_disallows(losers, lost, rules, global, star,
                                          most)
  cut <- min(lost$cut, attr(reopened, "cut"))
  if (!is.null(reopens)) {
    reopened <- wildcard_reopened_read(losers, reopened, rules, global,
                                       reopens, as_google)
  }
  remaining <- wildcard_remaining(losers, lost, reopened, global)
  # Advice is an extra on a row: it gets a small share of the work (#152).
  known <- wildcard_advice_known(rules, groups, global, star_rules, views,
                                 !as_google, most / 120, size, line_bytes)
  rows <- c(
    wildcard_disallow_rows(losers, lost$sets, known),
    wildcard_reopen_rows(losers, reopened, known, reopens),
    wildcard_inheritance_rows(losers, remaining, global, groups)
  )
  code <- vapply(rows, `[[`, "", "code")
  rows <- rows[order(vapply(rows, `[[`, 0L, "line"),
                     match(code, c("wildcard_disallows_not_inherited",
                                   "allow_reopens_wildcard_disallow",
                                   "wildcard_rules_not_inherited")))]
  if (any(apart %in% keys)) {
    # Even a row left out owns its group's first line. Merging rows keeps
    # every such line, so the repeat checks need only this set, without a
    # second round of matching to write advice that nobody will see.
    hit <- vapply(lost$sets, `[[`, 0L, "n") > 0L |
      vapply(reopened, nrow, 0L) > 0L | vapply(remaining, `[[`, 0L, "n") > 0L
    first <- unique(vapply(losers[hit], `[[`, 0L, "first_group"))
    attr(rows, "owned") <- wildcard_group_line(groups, first)
  }
  attr(rows, "stopped") <- wildcard_stop(global, cut, reopened)
  rows
}

# slash_stop()'s counts for the `*` Disallows not asked about, those from `cut`
# on (an index into `global`, Inf for none), or else what
# wildcard_reopened_read() did not ask (`reopened`).
wildcard_stop <- function(global, cut, reopened) {
  if (is.infinite(cut)) {
    return(attr(reopened, "stopped"))
  }
  at <- which(global$type == "disallow")
  c(slash_stop(global, at, sum(at < min(cut, attr(reopened, "cut")))),
    problem = "be lost or reopened for a named crawler")
}

# The `*` Disallows each crawler of wildcard_inheritance_diagnostics() loses
# (ROBO-pbwijkdq): `sets`, a list parallel to `losers` of wildcard_set()s of
# rows of `global`; `closed`, the others it misses that its own Disallows cover;
# `base`, the base of the sets; and `cut`, the first row not asked about, Inf
# for none. A missing `*` Disallow is lost when a witness path
# (wildcard_witness_paths()) is disallowed under the `*` groups' rules (`star`,
# wildcard_star_reader()) and allowed by the Disallows of the crawler's merged
# groups alone, both read by Google's matcher. A path only an Allow of the
# crawler's reopens is ROBO-cufxicmz's (allow_reopens_wildcard_disallow), not
# this loss. A crawler that ignores `*`, or whose groups are a full block, loses
# none. Crawlers whose groups hold the same Disallows share one check, and it
# reads only the paths one of those Disallows can match: the others are open.
# `star_rules`: the rules `star` reads.
wildcard_lost_disallows <- function(losers, rules, global, star, star_rules,
                                    most) {
  is_disallow <- global$type == "disallow"
  checked <- which(vapply(losers, function(x) {
    !x$exempt && !x$full_block && sum(is_disallow[x$held]) < sum(is_disallow)
  }, TRUE))
  blocked <- rep(list(character()), nrow(global))
  held <- tabulate(as.integer(unlist(lapply(losers[checked], `[[`, "held"))),
                   nrow(global))
  need <- which(is_disallow & held < length(checked))
  paths <- lapply(global$value[need], wildcard_witness_paths)
  asked <- wildcard_star_cut(star_rules, paths, most)
  star_cut <- c(need[seq_along(need) >= asked], Inf)[[1L]]
  paths <- paths[seq_along(need) < asked]
  need <- need[seq_along(need) < asked]
  blocked[need] <- star(global$value[need], paths)
  sets <- wildcard_same_rules(losers, checked, rules, rules$type == "disallow")
  size <- lengths(blocked)
  of <- rep(seq_along(blocked), size)
  reach <- wildcard_reach(sets, rules, unlist(blocked, use.names = FALSE))
  cost <- wildcard_read_cost(rules$value)
  bytes <- wildcard_mean_bytes(blocked)
  cut <- wildcard_cut(lapply(seq_along(sets), function(s) {
    function() {
      tabulate(of[reach(s)], length(size)) * cost(sets[[s]]$rows, bytes, 10)
    }
  }), length(size), most)
  cut <- min(cut, star_cut)
  closed <- vector("list", length(losers))
  for (s in seq_along(sets)) {
    # Covered whole or not at all: every witness path has to be in reach.
    run <- rle(sort(of[reach(s)]))
    full <- run$values[run$lengths == size[run$values] & run$values < cut]
    full <- setdiff(full, losers[[sets[[s]]$members[[1L]]]]$held)
    open <- wildcard_named_open(sets[[s]]$body, blocked[full])
    closed[sets[[s]]$members] <- list(full[!open])
  }
  base <- wildcard_base(size > 0L & seq_along(size) < cut)
  none <- wildcard_set(wildcard_base(logical(length(size))))
  out <- rep(list(none), length(losers))
  out[checked] <- lapply(checked, function(k) {
    wildcard_set(base, drop = c(losers[[k]]$held, closed[[k]]))
  })
  list(sets = out, closed = closed, base = base, cut = cut)
}

# The crawlers `checked` (positions in `losers`) as one question for each set of
# rules their groups hold, in first-seen order: `members`, the crawlers; `rows`,
# the rules that `use` keeps; and `body`, their wildcard_witness_body().
wildcard_same_rules <- function(losers, checked, rules, use) {
  rows <- lapply(losers[checked], function(x) x$rows[use[x$rows]])
  bodies <- vapply(rows, function(own) wildcard_witness_body(rules, own), "")
  at <- split(seq_along(checked), factor(bodies, unique(bodies)))
  lapply(unname(at), function(k) {
    list(members = checked[k], rows = rows[[k[[1L]]]], body = bodies[[k[[1L]]]])
  })
}

# A function of `s` that gives the positions of the `paths` that the rules of
# `sets[[s]]` can match, by the literal part of their patterns.
wildcard_reach <- function(sets, rules, paths) {
  used <- sort(unique(unlist(lapply(sets, `[[`, "rows"))))
  led <- wildcard_led_by(paths, wildcard_allow_prefix(rules$value[used]))
  function(s) unique(led(match(sets[[s]]$rows, used)))
}

# What Google's matcher takes to read one path of `bytes` bytes under the rules
# `rows` (positions in `values`), as a function of the two: about 1 for each
# rule, some 60 ns, and more for what follows a rule's first `*`, which the
# matcher can have to try at every place of the path. `each` is what the
# validator itself spends on a path. A hostile file sets all of these (#152).
wildcard_read_cost <- function(values) {
  after <- nchar(values, "bytes") - nchar(wildcard_literal(values), "bytes")
  function(rows, bytes, each) {
    each + length(rows) + sum(as.numeric(after[rows])) * bytes / 120
  }
}

# The mean length of each element of `paths`, 0 for one with no paths.
wildcard_mean_bytes <- function(paths) {
  vapply(paths, function(x) {
    if (length(x) == 0L) 0 else mean(nchar(x, "bytes"))
  }, 0)
}

# What precedes the first `*` of an Allow that could match any path.
wildcard_any_path <- c("", "/")

# The first element of `paths` that wildcard_star_reader() is not asked about,
# so that its read of the Allows led by `*` or `/*`, all put to each path, stays
# within `most`; Inf for none.
wildcard_star_cut <- function(star_rules, paths, most) {
  wide <- which(star_rules$type == "allow" & !star_rules$empty &
                  wildcard_allow_prefix(star_rules$value) %in%
                    wildcard_any_path)
  cost <- wildcard_read_cost(star_rules$value)
  wildcard_cut(list(function() {
    lengths(paths) * cost(wide, wildcard_mean_bytes(paths), 10)
  }), length(paths), most)
}

# The first of `n` `*` rules that is left out, in line order, so that the work
# stays within `most`; Inf where all fit. `costs`: a function per question that
# gives its work for each rule.
wildcard_cut <- function(costs, n, most) {
  total <- numeric(n)
  for (cost in costs) {
    total <- total + cost()
  }
  c(which(cumsum(total) > most), Inf)[[1L]]
}

# What each crawler misses of the `*` rules besides those its own rows report
# (`lost`, `reopened`), as wildcard_set()s parallel to `losers`: only the Allows
# for a full block, and nothing for an allow-all crawler.
wildcard_remaining <- function(losers, lost, reopened, global) {
  all <- wildcard_base(rep(TRUE, nrow(global)))
  allows <- wildcard_base(global$type == "allow")
  rest <- wildcard_base(!lost$base$has)
  none <- wildcard_set(wildcard_base(logical(nrow(global))))
  Map(function(x, closed, found) {
    if (x$open) {
      return(none)
    }
    base <- if (x$exempt) all else if (x$full_block) allows else rest
    wildcard_set(base, drop = c(x$held, found$global), add = closed)
  }, losers, lost$closed, reopened)
}

# A function of `values`, patterns of `*` Disallows, and `paths`, some paths for
# each (a parallel list), that gives those of the paths that the Disallow blocks
# under the `*` groups, whose rules are `rules`: read against that Disallow and
# the `*` Allows that could match the path. Disallowed there, the path stays
# disallowed under every `*` rule, as more Disallows only lengthen the longest
# match; allowed there, a `*` Allow beats this Disallow, and a block by another
# `*` Disallow is that rule's, not this one's (review of 2a1a5a4). An Allow can
# match a path only if its pattern up to the first `*` (or `$`) starts the path,
# so only those Allows enter each body: one body per value, as small as the
# Allows that bear on it, decided by Google's matcher. An Allow led by `*` or
# `/*` could match any path, so a read of their own finds which of them decides
# each path: the longest match, so the others change no answer and stay out
# (#132). The bodies are read `size` bytes at a time.
wildcard_star_reader <- function(rules, size = 2e6) {
  allows <- which(rules$type == "allow" & !rules$empty)
  prefix <- wildcard_allow_prefix(rules$value[allows])
  led <- !prefix %in% wildcard_any_path
  distinct <- unique(prefix[led])
  by_prefix <- unname(split(allows[led], factor(prefix[led], distinct)))
  everywhere <- allows[!led]
  lines <- paste0("Allow: ", rules$value, "\n")
  text <- function(at) paste(lines[at], collapse = "")
  any_path <- paste0("User-agent: witness\n", text(everywhere))
  function(values, paths) {
    ids <- rep(seq_along(values), lengths(paths))
    flat <- as.character(unlist(paths, use.names = FALSE))
    pairs <- wildcard_prefix_pairs(flat, distinct)
    near <- split(pairs$prefix, factor(ids[pairs$path], seq_along(values)))
    wide <- if (length(everywhere) > 0L) {
      # The line of the body's first rule is 2.
      line <- wildcard_witness_decide(any_path, rep(1L, length(flat)),
                                      flat)$line
      split(everywhere[line[line > 0L] - 1L],
            factor(ids[line > 0L], seq_along(values)))
    }
    bodies <- vapply(seq_along(values), function(i) {
      own <- c(unlist(by_prefix[unique(near[[i]])]), unique(wide[[i]]))
      paste0("User-agent: witness\n", text(sort(own)), "Disallow: ",
             values[[i]], "\n")
    }, "")
    part <- cumsum(nchar(bodies, "bytes")) %/% size
    allowed <- logical(length(flat))
    for (at in split(seq_along(flat), part[ids])) {
      own <- unique(ids[at])
      allowed[at] <- wildcard_witness_eval(bodies[own], match(ids[at], own),
                                           flat[at])
    }
    unname(split(flat[!allowed], factor(ids[!allowed], seq_along(values))))
  }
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

# A robots.txt body of the Allow and Disallow rules in `keep` (a logical
# mask, or row indices in file order), under one group naming the witness
# crawler.
wildcard_witness_body <- function(rules, keep) {
  rows <- if (is.logical(keep)) which(keep) else keep
  paste0("User-agent: witness\n",
         paste0(ifelse(rules$type[rows] == "allow", "Allow: ", "Disallow: "),
                rules$value[rows], "\n", collapse = ""))
}

# The `*` Disallows, of the `disallows` before the `cut`, that each set of
# `part` may have an Allow near (`near`, wildcard_reopen_near()).
wildcard_reopen_disallows_of <- function(part, near, disallows, cut) {
  lapply(part, function(s) {
    kept <- which(near(s) > 0)
    disallows[kept[kept < cut]]
  })
}

# The `*` Disallows an Allow of each crawler reopens (ROBO-cufxicmz), as a
# list parallel to `losers` of data frames with one row per `*` Disallow:
# `global` (its index in `global`), `path` (a witness), `star_line` and
# `star_value` (that Disallow) and `allow_line` and `allow_value` (the
# crawler's Allow that allows the path). A witness is a path Google's
# matcher allows under the crawler's merged groups, disallows under those
# groups' Disallows alone (so the Allow causes the opening), and disallows
# under the `*` Disallow and the `*` Allows that could match it (`star`,
# wildcard_star_reader(): then every `*` rule disallows it). Each read is
# the matcher's, so a reported witness is exact; an overlap no candidate
# path (wildcard_reopen_paths()) shows is skipped, never guessed. A `*`
# Disallow the crawler loses (wildcard_lost_disallows()) is that warning's,
# not this one's. Crawlers that ignore `*` reopen nothing. Crawlers whose
# groups hold the same rules share one check, and each cites its own Allow
# line (review of bc71586). A `*`-side read does not depend on the crawler,
# so it is made once per `*` Disallow and path, across the checks read
# together. `others` holds the paths that are as good a witness as `path`, for
# wildcard_reopened_read(). The "cut" attribute is the first `*` Disallow, a row
# of `global`, left out to stay within `most` (wildcard_read_cost()), Inf for
# none.
wildcard_reopened_disallows <- function(losers, lost, rules, global, star,
                                        most) {
  out <- structure(rep(list(wildcard_reopen_none()), length(losers)),
                   cut = Inf)
  disallows <- which(global$type == "disallow")
  allow <- rules$type == "allow" & !rules$empty
  checked <- wildcard_may_reopen(losers, rules, allow)
  if (length(checked) == 0L || length(disallows) == 0L) {
    return(out)
  }
  sets <- wildcard_opening_allows(
    wildcard_same_rules(losers, checked, rules, rep(TRUE, nrow(rules))),
    rules, allow
  )
  near <- wildcard_reopen_near(sets, rules, allow, global$value[disallows])
  each <- seq_along(sets)
  cost <- wildcard_read_cost(rules$value)
  bytes <- nchar(global$value[disallows], "bytes")
  cut <- wildcard_cut(lapply(each, function(s) {
    force(s)
    function() {
      # A path takes the validator about as long as 400 rules.
      allowed <- c(0, nchar(rules$value[sets[[s]]$allows], "bytes"))
      near(s) * cost(sets[[s]]$rows, bytes + mean(allowed), 400)
    }
  }), length(disallows), most)
  work <- vapply(each, function(s) sum(near(s)), 0)
  # So many sets at a time that their candidate paths stay few.
  for (part in split(each, cumsum(work) %/% 2e5)) {
    at <- wildcard_reopen_disallows_of(part, near, disallows, cut)
    found <- wildcard_reopened_sets(sets[part], at, rules, global, star)
    for (k in seq_along(part)) {
      for (m in sets[[part[[k]]]]$members) {
        out[[m]] <- wildcard_reopened_for(losers[[m]]$rows, lost$sets[[m]],
                                          found[[k]], rules)
      }
    }
  }
  attr(out, "cut") <- if (is.finite(cut)) disallows[[cut]] else Inf
  out
}

# The `losers` whose Allows (`allow`, by row of `rules`) can reopen a path: an
# Allow reopens only what a Disallow of the same crawler blocks.
wildcard_may_reopen <- function(losers, rules, allow) {
  blocks <- rules$type == "disallow" & !rules$empty
  which(vapply(losers, function(x) {
    !x$exempt && any(allow[x$rows]) && any(blocks[x$rows])
  }, TRUE))
}

# `sets` (wildcard_same_rules()) with `allows`, the rows of the Allows that can
# reopen a path, of those `allow` marks. A path that an Allow reopens starts
# with the literal parts of that Allow and of the crawler's own Disallow that
# blocks it, so one of the two starts the other.
wildcard_opening_allows <- function(sets, rules, allow) {
  head <- character(nrow(rules))
  head[allow] <- wildcard_allow_prefix(rules$value[allow])
  # An Allow without a `/` in front matches nothing, but the path it stands for
  # (wildcard_witness_paths()) can be one that another Allow reopens.
  bare <- allow & !grepl("^[/*]", rules$value)
  head[bare] <- paste0("/", wildcard_stem(rules$value[bare]))
  blocks <- rules$type == "disallow" & !rules$empty
  head[blocks] <- wildcard_stem(rules$value[blocks])
  lapply(sets, function(set) {
    allows <- set$rows[allow[set$rows]]
    from <- unique(head[allows])
    of <- unique(head[set$rows[blocks[set$rows]]])
    meets <- c(from[wildcard_prefix_pairs(from, of)$path],
               from[wildcard_prefix_pairs(of, from)$prefix])
    set$allows <- allows[head[allows] %in% meets]
    set
  })
}

# A function of `s` that gives about how many candidate paths
# (wildcard_reopen_paths()) `sets[[s]]` has for each of `disallows`, 0 for one
# that no Allow of the set can reopen: no Allow can match one of its witness
# paths, and none has a witness path below its literal part. Only the texts are
# compared, so this costs little beside reading the paths.
wildcard_reopen_near <- function(sets, rules, allow, disallows) {
  used <- which(allow & seq_along(allow) %in%
                  unlist(lapply(sets, `[[`, "allows")))
  witness <- lapply(disallows, wildcard_witness_paths)
  of <- rep(seq_along(disallows), lengths(witness))
  reach <- wildcard_led_by(unlist(witness, use.names = FALSE),
                           wildcard_allow_prefix(rules$value[used]))
  stem <- wildcard_stem(disallows)
  stems <- unique(stem)
  paths <- lapply(rules$value[used], wildcard_witness_paths)
  pairs <- wildcard_prefix_pairs(unlist(paths, use.names = FALSE), stems)
  below <- split(pairs$prefix,
                 factor(rep(seq_along(used), lengths(paths))[pairs$path],
                        seq_along(used)))
  function(s) {
    own <- match(sets[[s]]$allows, used)
    n <- tabulate(of[unique(reach(own))], length(disallows)) +
      2 * tabulate(as.integer(unlist(below[own])),
                   length(stems))[match(stem, stems)]
    n + 6 * (n > 0)
  }
}

# wildcard_reopen_witnesses() of each of `sets`, against the `*` Disallows `at`,
# a parallel list of rows of `global`.
wildcard_reopened_sets <- function(sets, at, rules, global, star) {
  # Each set's candidate paths, and each path's id among them all, found by one
  # match(): the cache is keyed by Disallow and path id, so no rule value (up to
  # 16,663 bytes) becomes a variable name, which R caps at 10,000
  # (ROBO-hmpzayxr).
  candidates <- Map(function(set, own) {
    wildcard_reopen_paths(rules$value[set$allows], global$value[own])
  }, sets, at)
  flat <- unlist(candidates, use.names = FALSE)
  flat_id <- match(flat, unique(flat))
  per_set <- rep(seq_along(candidates), vapply(candidates, function(x) {
    sum(lengths(x))
  }, 0L))
  candidate_ids <- Map(function(x, id) {
    unname(split(id, factor(rep(seq_along(x), lengths(x)), seq_along(x))))
  }, candidates, split(flat_id, factor(per_set, seq_along(candidates))))
  cache <- new.env(hash = TRUE, parent = emptyenv())
  Map(function(set, own, paths, ids) {
    wildcard_reopen_witnesses(rules[set$rows, , drop = FALSE], star, global,
                              own, cache, paths, ids)
  }, sets, at, candidates, candidate_ids)
}

# The witnesses `found` for a set of rules, for one crawler whose groups hold
# them on `rows`: the same body lists the same rules in the same order, so the
# Allow's position among them gives its line. Those of a `*` Disallow it loses
# (`lost`) are left out.
wildcard_reopened_for <- function(rows, lost, found, rules) {
  own <- rows[found$allow_at]
  data.frame(
    found[c("global", "path", "star_line", "star_value", "others")],
    allow_line = rules$line[own], allow_value = rules$value[own]
  )[!wildcard_set_has(lost, found$global), , drop = FALSE]
}

# `reopened` (wildcard_reopened_disallows()) as the matchers of Bing's and
# Yandex's own crawlers read it (crawler_reader(); `reopens`,
# reader_reopens()). Google's matcher counts each `*` and a final `$` in a
# pattern's length and Yandex's does not, so an Allow that wins by them there
# can lose here, or another one decide (#105, #107). With `as_google`, the rows
# are said to be Google's reading (nul_reading_sentence()). The `*` Disallows
# (`global`) are read in line order. Where a matcher is not asked about them
# all, these crawlers keep only those before the first such one, and the
# "stopped" attribute holds slash_stop()'s counts.
wildcard_reopened_read <- function(losers, reopened, rules, global, reopens,
                                   as_google = FALSE) {
  reader <- crawler_reader(vapply(losers, `[[`, "", "crawler"))
  asked <- which(vapply(reopened, nrow, 0L) > 0L & reader != "google")
  if (length(asked) == 0L) {
    return(reopened)
  }
  of <- sort(unique(unlist(lapply(reopened[asked], `[[`, "global"))))
  cut <- Inf
  for (own in unique(reader[asked])) {
    at <- asked[reader[asked] == own]
    read <- wildcard_reopened_ask(losers[at], reopened[at], rules,
                                  function(...) reopens(own, ...), as_google)
    reopened[at] <- read$reopened
    cut <- min(cut, read$cut)
  }
  reopened[asked] <- lapply(reopened[asked], function(found) {
    found[found$global < cut, , drop = FALSE]
  })
  attr(reopened, "stopped") <- slash_stop(global, of, sum(of < cut))
  attr(reopened, "cut") <- cut
  reopened
}

# wildcard_reopened_read() for the crawlers of one matcher, asked by `ask`,
# reader_reopens() for it: `reopened`, and `cut`, the first `*` Disallow, as an
# index into `global`, not asked about for every crawler, or Inf. Of each
# crawler's witnesses for a `*` Disallow, `path` and then the `others`, the
# first one its matcher allows by an Allow of its groups, with that Allow and
# the line of the `*` Disallow that the matcher reads; a Disallow with none is
# left out. With `as_google` that is `path` by the lines Google's matcher uses,
# or none. Where its matcher gives no answer about `path`, that stays, as
# Google's reads it. A `*` Disallow that Bing's matcher makes the crawler obey
# keeps its path: the row says so (wildcard_row_message()).
wildcard_reopened_ask <- function(losers, reopened, rules, ask,
                                  as_google = FALSE) {
  column <- function(name) {
    unlist(lapply(reopened, `[[`, name), recursive = FALSE, use.names = FALSE)
  }
  owner <- rep(seq_along(reopened), vapply(reopened, nrow, 0L))
  key <- vapply(losers, `[[`, "", "crawler")[owner]
  of <- column("global")
  star <- column("star_line")
  path <- column("path")
  allow <- match(column("allow_line"), rules$line)
  kept <- unlist(Map(function(loser, found) {
    found$star_line %in% loser$obeyed$bing
  }, losers, reopened), use.names = FALSE)
  # Each crawler's groups, as one number with the crawler's own.
  groups <- unlist(lapply(seq_along(losers), function(k) {
    k * 1e9 + losers[[k]]$groups
  }))
  cut <- Inf
  for (tried in c(list(as.list(path)),
                  if (!as_google) list(column("others")))) {
    left <- which(!kept & of < cut)
    left <- left[order(of[left])]
    found <- ask(key[left], tried[left], star[left])
    cut <- min(cut, of[left[seq_along(left) > attr(found, "asked")]])
    at <- left[found$at]
    rule <- match(found$line, rules$line)
    # No answer about `path`, which comes first, leaves it Google's Allow.
    rule <- ifelse(is.na(found$line) & found$path == path[at], allow[at], rule)
    own <- (owner[at] * 1e9 + rules$group[rule]) %in% groups
    hit <- which(own & (!as_google |
                          (rule == allow[at] & found$star == star[at])))
    hit <- hit[!duplicated(at[hit])]
    path[at[hit]] <- found$path[hit]
    allow[at[hit]] <- rule[hit]
    star[at[hit]] <- found$star[hit]
    kept[at[hit]] <- TRUE
  }
  read <- Map(function(found, at) {
    found$path <- path[at]
    found$star_line <- star[at]
    found$star_value <- rules$value[match(star[at], rules$line)]
    found$allow_line <- rules$line[allow[at]]
    found$allow_value <- rules$value[allow[at]]
    found[kept[at], , drop = FALSE]
  }, reopened, split(seq_along(owner), owner))
  list(reopened = read, cut = cut)
}

# The opening of the rule_check_stopped row where these crawlers' matchers are
# not asked about every reopened `*` Disallow (wildcard_reopened_read()), or
# where not every `*` Disallow is compared at all (wildcard_stop(), which gives
# the `problem`).
wildcard_reopen_stop_intro <- function(stop) {
  rules <- if (stop$found == 1L) {
    "1 `User-agent: *` Disallow"
  } else {
    sprintf("%d `User-agent: *` Disallows", stop$found)
  }
  if (!is.null(stop$problem)) {
    return(sprintf(paste0(
      "This file has %s, such as '%s'. For each one, the validator checks ",
      "whether the groups that name a crawler give it the same block."
    ), rules, query_parameter_cap(stop$value, 40L)))
  }
  sprintf(paste0(
    "This file has %s, such as '%s', that an Allow for one of Yandex's or ",
    "Bing's crawlers reopens as Google's matcher reads the file. For each ",
    "one, the validator also asks that crawler's own matcher."
  ), rules, query_parameter_cap(stop$value, 40L))
}

# Whether Yandex's matcher too reopens each path of `found`, by the Allow and
# for the `*` Disallow it names, for each crawler of a row's `members`
# (`reopens`, reader_reopens()). FALSE where that is more than `most` questions.
wildcard_reopened_on_yandex <- function(members, found, reopens, most = 1e4) {
  key <- vapply(members, `[[`, "", "crawler")
  n <- nrow(found)
  if (length(key) * n > most) {
    return(FALSE)
  }
  each <- rep(seq_len(n), length(key))
  read <- reopens("yandex", rep(key, each = n), as.list(found$path[each]),
                  found$star_line[each])
  nrow(read) == length(each) &&
    identical(read$line, found$allow_line[each[read$at]]) &&
    identical(read$star, found$star_line[each[read$at]])
}

wildcard_reopen_none <- function() {
  data.frame(global = integer(), path = character(), star_line = integer(),
             star_value = character(), allow_at = integer(),
             others = I(list()))
}

# The witnesses for wildcard_reopened_disallows() of the crawler whose rules
# are `rules` (its own rows, in file order), one per `*` Disallow
# (`star_disallows`, indices into `global`): a path without an empty segment
# (`//`) if there is one, then the shortest, then the first in byte order, and
# `others`, the rest in that order.
# `allow_at` is the deciding Allow's position among the crawler's rules. The
# named reads come first, on each candidate path once: its Disallows alone, and
# all its rules only for the paths those block, mostly few (#152). Only the
# paths the crawler's Allows reopen reach the `*` side (`star`,
# wildcard_star_reader()), read through `cache` (wildcard_reopen_star()).
# `candidates` are
# wildcard_reopen_paths() of the crawler's Allows, one list item per `*`
# Disallow, and `candidate_ids` their path ids, in the same shape.
wildcard_reopen_witnesses <- function(rules, star, global, star_disallows,
                                      cache, candidates, candidate_ids) {
  read <- function(rows, at) {
    wildcard_witness_decide(wildcard_witness_body(rules, rows),
                            rep(1L, length(at)), at)
  }
  if (sum(lengths(candidates)) == 0L) {
    return(wildcard_reopen_none())
  }
  paths <- unique(unlist(candidates, use.names = FALSE))
  paths <- paths[!read(which(rules$type == "disallow"), paths)$allowed]
  named <- read(seq_len(nrow(rules)), paths)
  # The line of a body's first rule is 2.
  allow_at <- named$line[named$allowed] - 1L
  paths <- paths[named$allowed]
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
                                  candidate_ids[some], star, global, cache)
  hit <- lengths(blocked) > 0L
  if (!any(hit)) {
    return(wildcard_reopen_none())
  }
  ranked <- lapply(blocked[hit], function(p) {
    p[order(grepl("//", p, fixed = TRUE), nchar(p, "bytes"), p,
            method = "radix")]
  })
  witness <- vapply(ranked, `[[`, "", 1L)
  g <- star_disallows[some][hit]
  found <- data.frame(
    global = g, path = witness, star_line = global$line[g],
    star_value = global$value[g], allow_at = allow_at[match(witness, paths)],
    others = I(lapply(ranked, `[`, -1L))
  )
  found[order(found$star_line), , drop = FALSE]
}

# `star` (wildcard_star_reader()) for `*` Disallows `g` (rows of `global`) and
# their candidate `paths`, as the blocked paths of each, in `paths` order.
# Only the (Disallow, path) pairs `cache` has not seen are read. `cache` is
# a hashed environment keyed by Disallow and path id (`path_ids`, the
# paths' ids in wildcard_reopened_disallows(); never the path itself, which
# may pass R's 10,000-byte cap on names), holding whether the `*` side
# blocks the path, so a lookup does not grow with the pairs read for other
# crawlers (ROBO-hmpzayxr).
wildcard_reopen_star <- function(g, paths, path_ids, star, global, cache) {
  keys <- Map(function(i, id) paste(i, id, sep = "\n"), g, path_ids)
  state <- lapply(keys, function(k) {
    unlist(mget(k, envir = cache, ifnotfound = list(NA)), use.names = FALSE)
  })
  fresh <- Map(function(p, s) unique(p[is.na(s)]), paths, state)
  todo <- which(lengths(fresh) > 0L)
  if (length(todo) > 0L) {
    found <- star(global$value[g[todo]], fresh[todo])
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
# (owner decision, 2026-11-18). So is a group of Disallows alone beside a full
# block for `*`: it lets its crawler in, so that row is an info too and does not
# say to repeat the block (#130). These rows never merge across groups.
wildcard_disallow_rows <- function(losers, lost, known) {
  global <- known$global
  lines <- function(i) global$line[wildcard_set_rows(lost[[i]])]
  hit <- wildcard_said_of(losers, which(vapply(lost, `[[`, 0L, "n") > 0L),
                          lines)
  every <- which(whole_site_disallow(global))
  let_in <- vapply(hit, function(i) {
    losers[[i]]$only_blocks && any(wildcard_set_has(lost[[i]], every))
  }, NA)
  signature <- vapply(hit, function(i) {
    paste(losers[[i]]$first_group, losers[[i]]$allow_only, losers[[i]]$grant,
          losers[[i]]$only_blocks, lost[[i]]$key)
  }, "")
  rows <- unname(split(hit, factor(signature, unique(signature))))
  let_in <- let_in[!duplicated(signature)]
  fixes <- wildcard_advice(lapply(rows[!let_in], function(i) {
    set <- lost[[i[[1L]]]]
    wildcard_question(losers[i], set$n, function() wildcard_set_rows(set),
                      set$key)
  }), known)
  Map(function(i, let_in, fix) {
    members <- losers[i]
    tokens <- ai_training_name(unlist(lapply(members, `[[`, "names"),
                                      use.names = FALSE))
    line <- wildcard_group_line(known$groups, members[[1L]]$first_group)
    list(
      line = line,
      code = "wildcard_disallows_not_inherited",
      severity = if (members[[1L]]$grant || let_in) "info" else "warning",
      owned = line,
      message = wildcard_row_message(wildcard_disallows_message(
        tokens, all(vapply(members, `[[`, TRUE, "one_group")),
        wildcard_shown(lost[[i[[1L]]]], global), members[[1L]]$allow_only,
        let_in, fix
      ), members, lines(i[[1L]]))
    )
  }, rows, let_in, replace(vector("list", length(rows)), !let_in, fixes))
}

# What one of Bing's crawlers obeys on Bing (`obeyed`, one element of
# own_bing_lines(), or NULL) beside its groups' own rules, on the lines `own`: a
# group that names `*` too gives it its rules on Google as well.
wildcard_obeyed_beside <- function(obeyed, own) {
  if (!is.null(obeyed)) {
    obeyed$bing <- setdiff(obeyed$bing, own)
  }
  obeyed
}

# Whether each User-agent line of `agents` stands in a group that the crawler's
# own reader passes over: it withholds rules of it from the crawler (`withheld`,
# their lines by key) and gives it none, but for those it does not read
# (`unread`, by key too).
wildcard_passed_over <- function(agents, rules, withheld, unread) {
  out <- logical(nrow(agents))
  by_group <- split(rules$line, rules$group)
  for (key in names(withheld)[lengths(withheld) > 0L]) {
    at <- which(agents$key == key)
    # Every line of its groups at once, as it can have thousands of them.
    lines <- by_group[as.character(agents$group[at])]
    of <- rep(seq_along(at), lengths(lines))
    lines <- as.integer(unlist(lines))
    kept <- withheld[[key]]
    out[at] <- tabulate(of[lines %in% kept], length(at)) > 0L &
      tabulate(of[!lines %in% c(kept, unread[[key]])], length(at)) == 0L
  }
  out
}

# The crawlers `at`, positions in `losers`, of which a row may say that the `*`
# rules on some lines, `lines(i)`, do not apply to them: not one whose own
# reader gives it other rules than its groups' (`apart`), unless it is one of
# Bing's and obeys some of them there, as the row then says that
# (wildcard_row_message(), #117).
wildcard_said_of <- function(losers, at, lines) {
  at[vapply(at, function(i) {
    x <- losers[[i]]
    !x$apart || any(lines(i) %in% x$obeyed$bing)
  }, NA)]
}

# What a message says of the `*` rules in `set` (wildcard_set()): how many they
# are (`n`), and the first `cap` rows of `global` (`rules`).
wildcard_shown <- function(set, global, cap = 10L) {
  list(n = set$n, rules = global[wildcard_set_rows(set, cap), , drop = FALSE])
}

# One allow_reopens_wildcard_disallow row (a warning, or info when only
# every-path Allows reopen) per group and set of
# reopened `*` Disallows (ROBO-cufxicmz), as list(line, code, severity,
# agents, missing, owned, message), anchored on the group's first
# User-agent line. Crawlers stacked on one group share its row when their
# paths, cited lines and group count are the same. `reopens` as in
# wildcard_inheritance_diagnostics().
wildcard_reopen_rows <- function(losers, reopened, known, reopens = NULL) {
  hit <- wildcard_said_of(losers, which(vapply(reopened, nrow, 0L) > 0L),
                          function(i) reopened[[i]]$star_line)
  signature <- vapply(hit, function(i) {
    # Crawlers merge only when every cited line and the wording agree
    # (review of bc71586).
    paste(losers[[i]]$first_group, losers[[i]]$one_group,
          paste(reopened[[i]]$global, collapse = ","),
          paste(reopened[[i]]$star_line, collapse = ","),
          paste(reopened[[i]]$allow_line, collapse = ","),
          paste(reopened[[i]]$path, collapse = "\n"))
  }, "")
  rows <- unname(split(hit, factor(signature, unique(signature))))
  fixes <- wildcard_advice(lapply(rows, function(i) {
    wildcard_reopen_question(losers[i], reopened[[i[[1L]]]])
  }), known)
  Map(function(i, fix) {
    members <- losers[i]
    tokens <- ai_training_name(unlist(lapply(members, `[[`, "names"),
                                      use.names = FALSE))
    line <- wildcard_group_line(known$groups, members[[1L]]$first_group)
    found <- reopened[[i[[1L]]]]
    list(
      line = line, code = "allow_reopens_wildcard_disallow",
      # Info when only a blanket Allow (`Allow: /`) reopens the paths: an
      # explicit grant, as for wildcard_disallows_not_inherited (owner
      # decision, 2026-11-18).
      severity = if (all(whole_site_value(found$allow_value))) "info" else
        "warning",
      owned = line,
      message = wildcard_row_message(wildcard_reopen_message(
        tokens, all(vapply(members, `[[`, TRUE, "one_group")), found, fix,
        bare = known$groups$bing_bare
      ), members, found$star_line,
      on_yandex = is.null(reopens) ||
        wildcard_reopened_on_yandex(members, found, reopens))
    )
  }, rows, fixes)
}

# The wildcard_rules_not_inherited info rows (ROBO-gfjotdrr): each crawler's
# missing `*` rules less those its warning reports (`remaining`,
# wildcard_remaining()). Crawlers with
# the same remaining rules share one row, across groups too (ROBO-pbwijkdq),
# anchored on the earliest group's first User-agent line.
wildcard_inheritance_rows <- function(losers, remaining, global, groups) {
  lines <- function(i) global$line[wildcard_set_rows(remaining[[i]])]
  hit <- wildcard_said_of(losers, which(vapply(remaining, `[[`, 0L, "n") > 0L),
                          lines)
  signature <- vapply(hit, function(i) {
    paste(losers[[i]]$full_block, losers[[i]]$exempt, losers[[i]]$deaf,
          remaining[[i]]$key)
  }, "")
  lapply(unname(split(hit, factor(signature, unique(signature)))), function(i) {
    members <- losers[i]
    first <- vapply(members, `[[`, 0L, "first_group")
    tokens <- ai_training_name(unlist(lapply(members, `[[`, "names"),
                                      use.names = FALSE))
    labels <- if (length(unique(first)) > 1L) {
      wildcard_group_labels(members, first, groups)
    }
    list(
      line = wildcard_group_line(groups, min(first)),
      code = "wildcard_rules_not_inherited", severity = "info",
      # Every merged group's first line stays this report's (one line, one
      # report), not only the anchor's.
      owned = wildcard_group_line(groups, sort(unique(first))),
      message = wildcard_row_message(wildcard_inheritance_message(
        tokens, all(vapply(members, `[[`, TRUE, "one_group")),
        wildcard_shown(remaining[[i[[1L]]]], global),
        full_block = members[[1L]]$full_block, exempt = members[[1L]]$exempt,
        labels = labels, deaf = members[[1L]]$deaf
      ), members, lines(i[[1L]]))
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
# line: each has its own user_agent_cut row, unless it is not `noted`
# (validation_groups()).
written_cut_rows <- function(id, cut, noted) {
  rows <- split(seq_along(id), factor(id, unique(id)))
  lapply(rows, function(i) if (all(cut[i])) i[noted[i]] else integer())
}

# The sentence a row that names agents adds for those whose value Google's
# matcher cuts (ROBO-zqyqbudf): it reads only a product token from the value
# and takes the agent to be that token, which the line's user_agent_cut row
# states. `names` are the values as written and `lines` their lines, NA for
# a value the row names that is not cut; "" when none is. Five values at
# most, in line order, then a count. It speaks of Google's reading only: the
# Bing and Yandex backends evaluate only their own crawlers' tokens.
# `hidden` is TRUE for a line whose value holds a second directive key: its
# directive_in_value row states the cut instead (ROBO-bkzqgvai). A cut line
# with no row (not `noted`, validation_groups()) comes with NA too.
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
# unless its matcher gives that crawler other rules than its groups', or `text`
# is false there (`on_yandex` FALSE, read only where the row names a system;
# #107).
wildcard_row_message <- function(text, members, missing, on_yandex = TRUE) {
  bing <- members[!vapply(members, function(x) is.null(x$obeyed), NA)]
  lines <- lapply(bing, function(x) intersect(missing, x$obeyed$bing))
  bing <- bing[lengths(lines) > 0L]
  lines <- lines[lengths(lines) > 0L]
  if (length(bing) > 0L) {
    apart <- any(vapply(bing, function(x) x$obeyed$yandex_apart, NA))
    text <- paste0(
      if (apart || !on_yandex) "On Google, " else "On Google and Yandex, ",
      text,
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
# The rules on the lines `skip` are not read (repeat_limit()).
# The work is vectorized: files of hundreds of groups and rules are in scope.
tied_disallow_diagnostics <- function(groups, readings = no_readings(groups),
                                      skip = integer()) {
  expand <- validation_token_expander(groups)
  rules <- groups$rules
  rules$readings <- readings
  rules <- rules[substr(rules$value, 1L, 1L) %in% c("/", "*") &
                   !rules$line %in% skip, , drop = FALSE]
  disallows <- rules[rules$type == "disallow", , drop = FALSE]
  allows <- rules[rules$type == "allow" & rules$value %in% disallows$value, ,
                  drop = FALSE]
  # Rules are in file order, so the first of each key has the smallest line.
  allows <- allows[!duplicated(reading_key(
    paste(allows$group, allows$value, sep = "\n"), allows$readings
  )), , drop = FALSE]
  # Only a rule that has a twin somewhere is crossed with its group's crawlers:
  # a group of many of both would cost their product (#152).
  disallows <- disallows[disallows$value %in% allows$value, , drop = FALSE]
  twins <- rule_class_twins(disallows)
  read <- disallows[twins$keep, , drop = FALSE]
  found <- class_twins_found(fold_class_parts(
    read$group, expand,
    function(among) tied_disallow_part(read, allows, expand, among),
    read = c(read$group, allows$group)
  ), twins)
  owner <- found$owner
  hit <- found$first

  value <- disallows$value[owner]
  message <- sprintf(
    paste0(
      if (isTRUE(groups$bing_bare)) "The Allow on line %d has the " else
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

# tied_disallow_diagnostics() for the token classes `among`, for
# fold_class_parts(): `first` holds the lines of the Allows.
tied_disallow_part <- function(disallows, allows, expand, among) {
  by_allow <- expand(allows$group, among)
  by_disallow <- expand(disallows$group, among)
  owner <- by_disallow$owner
  first <- allows$line[by_allow$owner][same_rule_match(
    paste(by_disallow$class, disallows$value[owner], sep = "\n"),
    disallows$readings[owner, , drop = FALSE],
    paste(by_allow$class, allows$value[by_allow$owner], sep = "\n"),
    allows$readings[by_allow$owner, , drop = FALSE]
  )]
  list(owner = owner, first = first)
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
rule_readings <- function(bytes, groups, views) {
  lines <- groups$rules$line
  bing <- views("bing")$native
  crawlers <- bing_crawler_readings(groups, views)
  yandex <- views("yandex")$native
  rfc9309 <- views("rfc9309")$native$rules
  google <- html_google_view(bytes, groups)$rules$line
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
      groups, html_yandex_lines(yandex, any_group = TRUE),
      yandex$rules, function(held) vapply(held, rawToChar, "")
    ),
    rfc9309 = rule_line_numbers(
      groups, vapply(rfc9309, `[[`, integer(1L), "line"),
      lapply(rfc9309, `[[`, "pattern"), rfc9309_spellings
    )
  )
}

# The messages of the rule_without_user_agent rows (ROBO-zrgjedli), as a
# function of the Allow or Disallow on `line`, the first and last empty
# User-agent line right before it (`run`, since the last rule or shared name),
# those to delete (the first four in `cut`, `count` of them up to
# line `last`) and that group's first line (`start`). `empty` holds every
# line Google reads as an empty User-agent line.
# Google keeps the group open (`open`) until a User-agent follows a rule. The
# other readers may differ. Each reader's outcome for the line is read from
# its own parse (`views`, engine_views()), once per document and only for a
# rule after an empty User-agent line (`known`):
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
orphan_rule_messages <- function(
  bytes, groups, views, empty,
  known = orphan_readings(bytes, groups, views, empty)
) {
  plain <- "Allow or Disallow appears before a non-empty User-agent group."
  function(line, run, cut, count, last, start, open) {
    if (length(run) == 0L) {
      return(plain)
    }
    side <- orphan_outcomes(known, line, run, cut, start, open)
    applied <- any(grepl("^(add|own) ", side))
    # A skipped rule or an unread file alone is no orphan.
    orphan <- startsWith(side, "drop ") | side == "none"
    if (!applied) {
      return(if (!open) plain)
    }
    if (open && !any(orphan)) {
      return(NULL)
    }
    # When Google kept the group, deleting empty lines can only restore
    # it for a reader that recognized its opening declaration.
    restores <- !open ||
      orphan_all_name(known$readers[names(side)[orphan]], start)
    orphan_rule_text(side, if (!open) run[[1L]], if (restores) {
      deletable_agent_lines(side, cut, count, last, start)
    }, isTRUE(groups$bing_bare))
  }
}

# Whether the User-agent line `start` names a crawler to all of `readers`.
orphan_all_name <- function(readers, start) {
  all(vapply(readers, function(reader) isTRUE(reader$named[start]), NA))
}

# Each reader's outcome for the rule on `line`, by reader, Google's first
# where it reads the rule.
orphan_outcomes <- function(known, line, run, cut, start, open) {
  at <- known$at[[line]]
  side <- vapply(known$readers, function(reader) {
    reader$outcome(at, line, run, cut)
  }, "")
  if (!known$google_reads[[at]]) {
    return(side)
  }
  c(google = if (open) paste("add", start) else paste("drop", run[[1L]]), side)
}

# The advice of orphan_rule_messages() to delete the empty User-agent lines
# that part a rule from the group Google starts at line `start`, NULL when
# none does or no reader (`side`) adds the rule to a group: up to four by
# number, more as three and a count and range of the rest.
deletable_agent_lines <- function(side, cut, count, last, start) {
  if (is.na(start) || cut[[1L]] <= start || !any(startsWith(side, "add"))) {
    return(NULL)
  }
  lines <- if (count <= 4L) {
    joined_rule_lines(cut, cap = 4L)
  } else {
    paste("lines", joined_and(c(cut[1:3], sprintf(
      "%d other empty User-agent lines between line %d and line %d",
      count - 3L, cut[[4L]], last
    )), 0L))
  }
  sprintf(paste(", or delete %s if the rule belongs to the group",
                "Google starts at line %d"), lines, start)
}

# What orphan_rule_messages() reads once per document: `at`, the row of the
# Allow or Disallow on each line; `google_reads`, whether each such row ends
# inside Google's 512,000 bytes; and orphan_reader() for every other reader.
# `filled_views`: the same of the file with a value on every line of `empty`.
orphan_readings <- function(
  bytes, groups, views, empty,
  filled_views = engine_views(orphan_filled_bytes(bytes, empty),
                              groups$rules$line)
) {
  readers <- engine_readers(groups)
  lines <- groups$rules$line
  at <- integer(max(c(0L, lines)))
  at[lines] <- seq_along(lines)
  list(
    at = at,
    google_reads = google_body_inside(google_body_line_ranges(bytes))[lines],
    readers = stats::setNames(
      lapply(readers, orphan_reader, views, empty, filled_views), readers
    )
  )
}

# TRUE at each of `lines`, up to the last.
line_flags <- function(lines) {
  flag <- logical(max(c(0L, lines)))
  flag[lines] <- TRUE
  flag
}

# One reader of orphan_rule_messages(): `named`, the User-agent lines that
# name a crawler to it, and `outcome`, a function giving its outcome for the
# rule in row `at`, on `line`. `is_rule`, whether it reads a rule on each
# line, and `filled` are defaults, so each is read once and only where a rule
# needs it.
orphan_reader <- function(
  reader, views, empty, filled_views,
  is_rule = line_flags(orphan_rule_lines(views(reader), reader)),
  filled = orphan_filled_groups(filled_views(reader), empty, length(is_empty))
) {
  view <- views(reader)
  is_empty <- line_flags(empty)
  # Each group's first User-agent line.
  start <- vapply(split(view$agent_line, view$agent_group), min, 0L)
  outcome <- function(at, line, run, cut) {
    if (length(view$rule_group) == 0L) {
      return("unread")
    }
    group <- view$rule_group[[at]]
    if (!is.na(group)) {
      first <- start[[as.character(group)]]
      own <- first >= cut[[1L]] && isTRUE(is_empty[first])
      return(paste(if (own) "own" else "add", first))
    }
    if (!isTRUE(is_rule[line])) {
      return("skip")
    }
    drop <- orphan_drop_line(filled, at, run, is_empty)
    if (is.na(drop)) "none" else paste("drop", drop)
  }
  list(named = line_flags(view$agent_line[view$agent_group > 0L]),
       outcome = outcome)
}

# A reader's groups in the file with a value on every line of `empty`, from
# its view of it: `first`, the first User-agent line of each rule's group, and
# `next_empty`, for each of the lines 1 to `n`, the first line of `empty` from
# it on that the reader reads as User-agent.
orphan_filled_groups <- function(view, empty, n) {
  # Index the next eligible empty line once, even when every rule
  # after a long run needs the same fallback lookup.
  eligible <- rep.int(n + 1L, n)
  lines <- intersect(empty, view$agent_line)
  eligible[lines] <- lines
  list(
    first = as.integer(view$agent_line)[
      match(view$rule_group, view$agent_group)
    ],
    next_empty = rev(cummin(rev(eligible)))
  )
}

# The empty User-agent line of `run` that leaves the rule in row `at` in no
# group, NA for another reason.
orphan_drop_line <- function(filled, at, run, is_empty) {
  # One run for Google can span several stacks for Yandex. Name the
  # stack that actually takes this rule when the empty lines are filled.
  first <- filled$first[at]
  if (is.na(first)) {
    return(NA_integer_)
  }
  if (first >= run[[1L]] && first <= run[[2L]] && isTRUE(is_empty[first])) {
    return(first)
  }
  agent <- filled$next_empty[[run[[1L]]]]
  if (agent <= run[[2L]]) agent else NA_integer_
}

# The message for a rule that some reader applies: each reader's outcome
# (`side`), then the advice. `closed`: the first empty User-agent line where
# Google closed the group, NULL where it kept it. `delete`: the advice to
# delete such lines, or NULL.
orphan_rule_text <- function(side, closed, delete, bare = FALSE) {
  named <- orphan_reader_names(side)
  says <- function(kind, one, many = one) {
    name <- named(kind)
    if (is.null(name)) {
      return(NULL)
    }
    text <- sprintf(if (name$many) many else one, joined_and(name$text, 0L))
    paste0(" ", sub("^the", "The", text))
  }
  number <- function(kind) as.integer(sub("^[a-z]+ ", "", kind))
  # The readers that drop the rule for an empty User-agent line, by line.
  dropped <- sort(unique(number(side[startsWith(side, "drop ")])))
  drops <- vapply(dropped, function(first) {
    sprintf(paste(" For %s, this rule after the empty User-agent on",
                  "line %d is in no group, so no crawler follows it."),
            joined_and(named(paste("drop", first))$text, 0L), first)
  }, "")
  held <- unique(grep("^(add|own) ", side, value = TRUE))
  held <- held[order(number(held))]
  sentences <- vapply(held, function(kind) {
    first <- number(kind)
    if (startsWith(kind, "add")) {
      return(says(kind,
                  sprintf("%%s adds this rule to the group of line %d.", first),
                  sprintf("%%s add this rule to the group of line %d.", first)))
    }
    says(kind,
         sprintf(paste("%%s reads line %d as a User-agent line with a",
                       "value and adds this rule to its group."), first),
         sprintf(paste("%%s read line %d as a User-agent line with a",
                       "value and add this rule to its group."), first))
  }, "")
  message <- paste0(
    paste(drops, collapse = ""),
    if (!"google" %in% names(side)) {
      paste(" Google does not read this rule: its line ends past the",
            "first 512,000 bytes.")
    },
    says("none", "For %s, this rule is in no group."),
    says("skip", "%s does not read this line as a rule.",
         "%s do not read this line as a rule."),
    paste(sentences, collapse = ""),
    says("unread", "%s does not read this file.", "%s do not read this file."),
    if (bare) {
      paste0(" ", bing_bare_note)
    } else if (!is.null(closed) || length(dropped) > 0L) {
      paste0(
        paste(" Name a crawler on",
              joined_rule_lines(if (is.null(closed)) dropped else closed)),
        delete, "."
      )
    }
  )
  substring(message, 2L)
}

# A function of an outcome in `side`: the readers with it, as the `text` to be
# joined and `many`, whether that is more than one matcher, or NULL for none.
# One name for all where no crawler of Bing's is named apart, else one per
# matcher, Bing's crawlers that share an outcome together.
orphan_reader_names <- function(side) {
  label <- c(bing = "Bing", bingbot = "Bing", adidxbot = "Bing",
             yandex = "Yandex", rfc9309 = "RFC 9309")
  crawler <- c(bingbot = "Bingbot", adidxbot = "AdIdxBot")
  crawlers <- intersect(names(crawler), names(side))
  apart <- crawlers[side[crawlers] != side[["bing"]]]
  readers <- setdiff(names(side), setdiff(crawlers, apart))
  matchers <- function(who) {
    if (length(who) == 0L) {
      return(character())
    }
    if (length(apart) == 0L) {
      return(paste0("the package's ", joined_and(label[who], 0L), " matcher",
                    if (length(who) > 1L) "s"))
    }
    suffix <- character(length(who))
    suffix[who == "bing"] <- paste(" for crawlers other than",
                                   joined_and(crawler[apart], 0L))
    alone <- who %in% apart
    if (any(alone)) {
      suffix[alone] <- paste(" for", joined_and(crawler[who[alone]], 0L))
    }
    unique(paste0("the package's ", label[who], " matcher", suffix))
  }
  function(kind) {
    who <- readers[side[readers] == kind]
    if (length(who) == 0L) {
      return(NULL)
    }
    text <- c(if ("google" %in% who) "Google",
              matchers(setdiff(who, "google")))
    # The matchers of `who` under one name count as many.
    list(text = text, many = length(text) > 1L ||
           (length(apart) == 0L && length(who) > 1L))
  }
}

# The lines `reader` reads a rule on, from its `view` (engine_view()). Bing's
# parse holds every rule, Yandex's those in a group, its access rules in none
# drawing `orphan_directive` (ConsumeAccessRule() in the vendored
# parser_ir.cc). The RFC 9309 matcher's keeps those before any group apart.
orphan_rule_lines <- function(view, reader) {
  if (identical(reader, "yandex")) {
    found <- view$native$diagnostics
    return(c(view$native$rules$line,
             found$line[found$code == "orphan_directive"]))
  }
  if (!identical(reader, "rfc9309")) {
    return(view$native$rules$line)
  }
  native <- view$native
  rules <- c(unlist(lapply(native$groups, `[[`, "rules"), recursive = FALSE),
             native$outside)
  vapply(rules, `[[`, 0L, "line")
}

# `bytes` with a value on each of `lines` (ascending, split as
# google_body_split() splits them): a name written right after the
# line's first colon, or at its end where it has none.
orphan_filled_bytes <- function(bytes, lines) {
  n <- length(bytes)
  ranges <- google_body_line_ranges(bytes)[lines, , drop = FALSE]
  starts <- ranges$first_byte
  last <- ranges$last_byte
  name <- charToRaw(paste0(" ", engine_no_crawler))
  pieces <- vector("list", 2L * length(lines) + 1L)
  from <- 1L
  for (k in seq_along(lines)) {
    first <- starts[[k]]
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
    all <- which(like & !is.na(number) & !is.na(rule_group))
    twins <- class_twins(rule_group[all], paste(
      rules$type[all], number[all], rules$value[all], sep = "\n"
    ))
    use <- all[twins$keep]
    expand <- validation_token_expander(list(agents = data.frame(
      crawlers, global = logical(nrow(crawlers))
    )))
    out <- rep(NA, nrow(rules))
    for (among in class_parts(rule_group[use], expand)) {
      by <- expand(rule_group[use], among)
      owner <- use[by$owner]
      key <- paste(by$class, number[owner], rules$value[owner], sep = "\n")
      held <- if (tie) {
        key %in% key[rules$type[owner] == "allow"]
      } else {
        duplicated(paste(rules$type[owner], key, sep = "\n"))
      }
      # One crawler without the rule elsewhere is enough for FALSE.
      out[owner[is.na(out[owner])]] <- TRUE
      out[owner[!held]] <- FALSE
    }
    out[all] <- out[use[twins$as]]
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

# The `bingbot` and `adidxbot` columns of rule_readings() as a list; empty
# where neither reads the file apart (bing_crawler_inventories()).
bing_crawler_readings <- function(groups, views) {
  lapply(bing_crawler_inventories(views), function(own) {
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
  # `among`: the classes to give, all by default.
  expand <- function(rule_group, among = NULL) {
    if (!is.null(among)) {
      own <- class_id %in% among
      class_group <- class_group[own]
      class_id <- class_id[own]
    }
    group_ids <- unique(class_group)
    start <- match(group_ids, class_group)
    count <- tabulate(match(class_group, group_ids), length(group_ids))
    k <- match(rule_group, group_ids)
    n <- count[k]
    n[is.na(k)] <- 0L
    owner <- rep(seq_along(rule_group), n)
    list(owner = owner, class = class_id[start[k[owner]] + sequence(n) - 1L])
  }
  # How many rows `expand` gives each class for `rule_group`.
  attr(expand, "rows") <- function(rule_group) {
    ids <- unique(class_group)
    rules <- as.numeric(tabulate(match(rule_group, ids), length(ids)))
    as.numeric(rowsum(rules[match(class_group, ids)], class_id))
  }
  # The class of each token, by token.
  attr(expand, "class_of") <- stats::setNames(
    match(signature, unique(signature)), names(signature)
  )
  expand
}

# The token classes of `expand` (validation_token_expander()) in parts that give
# the rules of the groups `group` about `most` rows each. A file of n rules in a
# group of n crawlers has n * n such rows, so read at once they would fill the
# memory; one class has at most a row per rule (#152). No rule of one class
# answers for another, so each part is read alone.
class_parts <- function(group, expand, most = 1e6) {
  rows <- attr(expand, "rows")(group)
  unname(split(seq_along(rows), cumsum(rows) %/% most))
}

# Which rules have to be crossed with the token classes. Rules of one group
# (`group`) with one `key` reach the same crawlers, so from the third on each
# gets the answer of the second: the first two are read (`keep`, ascending), and
# `as` gives, by rule, the place in `keep` of the one that answers for it. A
# rule written n times in a group of n crawlers has n * n rows without this
# (#164).
class_twins <- function(group, key) {
  id <- paste(group, key, sep = "\n")
  id <- match(id, id)
  row <- seq_along(id)
  again <- which(id != row)
  second <- again[!duplicated(id[again])]
  as <- row
  as[again] <- second[match(id[again], id[second])]
  keep <- sort(c(which(id == row), second))
  list(keep = keep, as = match(as, keep))
}

# What fold_class_parts() found for the rules `twins$keep` (class_twins()), for
# all rules.
class_twins_found <- function(found, twins) {
  at <- match(twins$as, found$owner)
  owner <- which(!is.na(at))
  list(owner = owner, first = found$first[at[owner]])
}

# The lines that the checks for repeated and tied rules leave out, so that
# their work stays bounded, as list(lines, stopped) (#164). class_twins() helps
# only where a rule stands on many lines: n patterns, each on two lines of a
# group of n crawlers, still have n * n rows. So whole patterns are read, in the
# order of their first lines, while their rows fit `budget`, and `stopped`
# holds slash_stop()'s counts of patterns, NULL where all fit. A row is a rule
# line crossed with a token class, by Google's names or by the whole values,
# whichever gives more; every reader reads about that many. Lines with the same
# bytes in one group count twice at most, as class_twins() reads them.
repeat_limit <- function(doc, budget = doc$budget) {
  groups <- doc$groups
  rules <- groups$rules
  at <- which(substr(rules$value, 1L, 1L) %in% c("/", "*"))
  at <- at[rules$value[at] %in% rules$value[at][duplicated(rules$value[at])]]
  if (length(at) == 0L || identical(budget, Inf)) {
    return(list(lines = integer()))
  }
  if (is.null(budget)) budget <- 5e5
  pattern <- unique(rules$value[at])
  of <- match(rules$value[at], pattern)
  raw <- doc$raw_lines[rules$line[at]]
  keep <- class_twins(rules$group[at], match(raw, raw))$keep
  group <- rules$group[at[keep]]
  rows <- pmax(
    slash_class_counts(validation_token_expander(groups), group),
    slash_class_counts(validation_token_expander(
      groups, validation_whole_value_keys(groups$agents)
    ), group)
  )
  cost <- as.numeric(rowsum(as.numeric(rows), of[keep]))
  checked <- sum(slash_within(cost, budget))
  found <- length(pattern)
  if (checked == found) {
    return(list(lines = integer()))
  }
  list(lines = rules$line[at[of > checked]],
       stopped = list(found = found, checked = checked,
                      skipped = found - checked,
                      value = pattern[[checked + 1L]]))
}

# The opening of the rule_check_stopped row of repeat_limit().
repeat_stop_intro <- function(stop) {
  sprintf(paste0(
    "This file has %s on more than one line, such as '%s'. For each one, the ",
    "validator checks whether a line repeats an earlier one or an Allow ",
    "cancels a Disallow."
  ), if (stop$found == 1L) "1 pattern" else sprintf("%d patterns", stop$found),
  query_parameter_cap(stop$value, 40L))
}

# The rules, of those in the groups `group`, for which `find` gives a line for
# every class they have, as list(owner, first): `owner` ascending, `first` the
# smallest line of each. `find(among)` reads the classes `among` and gives, by
# row, the rule (`owner`) and the line (`first`), NA for none. Only these two
# vectors outlive a part, so the memory grows with the rules alone. `read`: the
# groups of all rules that `find` crosses with the classes, which size a part.
fold_class_parts <- function(group, expand, find, read = group) {
  least <- rep(NA_integer_, length(group))
  open <- logical(length(group))
  for (among in class_parts(read, expand)) {
    found <- find(among)
    open[found$owner[is.na(found$first)]] <- TRUE
    by <- order(found$owner, found$first)
    by <- by[!duplicated(found$owner[by])]
    owner <- found$owner[by]
    least[owner] <- pmin(least[owner], found$first[by], na.rm = TRUE)
  }
  owner <- which(!open & !is.na(least))
  list(owner = owner, first = least[owner])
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
  # As in tied_disallow_diagnostics(): a rule with no twin repeats nothing.
  twin <- paste(rules$type, rules$value, sep = "\n")
  rules <- rules[twin %in% twin[duplicated(twin)], , drop = FALSE]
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
    if (isTRUE(groups$bing_bare)) "Line %d already has the same %s." else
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
  twins <- rule_class_twins(rules)
  rules <- rules[twins$keep, , drop = FALSE]
  found <- fold_class_parts(rules$group, expand, function(among) {
    by_rule <- expand(rules$group, among)
    owner <- by_rule$owner
    key <- paste(by_rule$class, rules$type[owner], rules$value[owner],
                 sep = "\n")
    # Rows are in file order, so a key's first row has its smallest line.
    first <- rules$line[owner[
      same_rule_match(key, rules$readings[owner, , drop = FALSE])
    ]]
    first[first == rules$line[owner] | rules$sole[owner]] <- NA_integer_
    list(owner = owner, first = first)
  })
  class_twins_found(found, twins)
}

# class_twins() of `rules`, which hold their `readings`.
rule_class_twins <- function(rules) {
  class_twins(rules$group, reading_key(
    paste(rules$type, rules$value, sep = "\n"), rules$readings
  ))
}

# By token Google reads, in ASCII lower case, what may follow it in a name of
# the same rank for `YandexAdditionalBot`. The two tokens stay apart: to every
# other reader they are two crawlers. `YandexAdditionalBot/1.0` outranks them.
yandex_alike_names <- list(
  yandexadditional = c("/", "/1.0"),
  yandexadditionalbot = c("/", "/1", "/1.")
)

# The whole-value merge key of each User-agent line (`agents$uncut`) with
# Bing's suffixes applied: a value the package's Bing matcher reads as one of
# its two crawlers' names with more after it (`bingbot/2.0`, `bingbot spider`,
# `adidxbot.x`; bing_name_suffixes), keys as that name, so its groups merge
# with the name's.
# So do the names the Yandex matcher ranks alike for `YandexAdditionalBot`
# (robotstxtyandex 0.5.0), as far as Google reads one token from them
# (yandex_alike_names).
validation_whole_value_keys <- function(agents) {
  uncut <- agents$uncut
  for (token in names(yandex_alike_names)) {
    names <- paste0(token, yandex_alike_names[[token]])
    uncut[uncut %in% vapply(names, uncut_key, "")] <- token
  }
  for (token in names(bing_name_suffixes)) {
    lead <- paste0(uncut_key(token), as.character(bing_name_suffixes[[token]]))
    hit <- Reduce(`|`, lapply(lead, function(p) startsWith(uncut, p)))
    uncut[hit] <- token
  }
  uncut
}

# Which repeats in `owner` (indexes of `rules`) are repeats only for Google's
# matcher. A matcher that compares the whole value merges two groups for a
# crawler whose value both name, so the repeat is Google's only when no
# earlier line holding the same rule sits in a group sharing a whole value
# (validation_whole_value_keys(), with Bing's suffix merge and Yandex's
# listed names; `*` for a global line) with the repeat's group. Where one
# does, a crawler going by that value gets the rule twice there too, and the
# row keeps the plain text.
duplicate_rule_cut_only <- function(groups, rules, owner) {
  agents <- groups$agents
  if (length(owner) == 0L || all(agents$uncut == agents$key)) {
    return(logical(length(owner)))
  }
  expand <- validation_token_expander(
    groups, validation_whole_value_keys(agents)
  )
  twins <- rule_class_twins(rules)
  rules <- rules[twins$keep, , drop = FALSE]
  shared <- logical(nrow(rules))
  for (among in class_parts(rules$group, expand)) {
    by_rule <- expand(rules$group, among)
    held <- by_rule$owner
    key <- paste(by_rule$class, rules$type[held], rules$value[held],
                 sep = "\n")
    # Rows are in file order, so a key's first row has its smallest line.
    first <- held[same_rule_match(key, rules$readings[held, , drop = FALSE])]
    shared[held[rules$line[first] < rules$line[held]]] <- TRUE
  }
  !shared[twins$as[owner]]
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
    "and merges their groups. %s, so there it is not a repeat%s."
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

# The Yandex selectors, folded to ASCII lower case, that select their groups
# as `mode` says (yandex_supported_profiles_v1()): `prefix_else_wildcard`,
# those whose value is the longest prefix of `YandexBot/3.0` (`YandexBot` and
# its alias `Yandex`), or `ranked_names_only`, those with the highest-ranked
# of the names it lists (`YandexAdditionalBot`).
yandex_tokens <- function(mode) {
  profiles <- yandex_supported_profiles_v1()
  ascii_lower(profiles$accepted_token[profiles$group_selection == mode])
}

# Who keeps the merged groups apart, for the tokens Google reads (`keys`).
# An engine is named only when a token is one of the crawlers its backend
# evaluates (`engines`, from duplicate_rule_cut_engines()); otherwise the
# sentence names no engine. Bing compares the whole value (its suffix
# merge keeps the plain row, duplicate_rule_cut_only()). For `YandexBot`
# Yandex takes the groups of one value only, the longest prefix of
# `YandexBot/3.0`, so it merges only groups with the same whole value. For
# `YandexAdditionalBot` it can merge two values (`YandexAdditionalBot` and
# `YandexAdditionalBot/1`), but those keep the plain row, so it does not read
# the groups of a cut-only one together.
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
  yandex <- duplicate_rule_cut_yandex(keys)
  if (identical(engines, "Yandex")) {
    return(paste("The package's Yandex matcher", yandex[["alone"]]))
  }
  paste("The package's Bing matcher compares the whole value, and its Yandex",
        "matcher", yandex[["with_bing"]])
}

# What duplicate_rule_cut_apart() says the Yandex matcher does with the groups
# of the tokens `keys`, `alone` or after a clause on Bing's. Of three groups for
# `YandexAdditionalBot` it may merge two.
duplicate_rule_cut_yandex <- function(keys) {
  if (any(keys %in% yandex_tokens("ranked_names_only"))) {
    says <- "does not read this group with the others"
    c(alone = says, with_bing = paste0(says, "; both keep it apart"))
  } else {
    says <- "merges only groups with the same whole value"
    c(alone = paste(says, "and keeps the groups apart"),
      with_bing = paste0(says, "; both keep the groups apart"))
  }
}

# For each group in `wanted`, a column of three message parts. The first is
# "<values> as <tokens>": the tokens the group names that more than one
# whole value cuts to in the groups up to and including it (Google merges
# all of them), as first written (five at most, then a count), and their
# written values in file order (five at most, then a count): one of the
# group's own for each token named, then the earliest others. Values
# differing only in ASCII case count once, the first written. A line
# reading no token (`1bot`) is left out. The second part is
# duplicate_rule_cut_apart() for those tokens, the third the pointer to the
# rows that explain the cut values shown (duplicate_rule_cut_see()).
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
    folded = agents$key[keep], noted = agents$noted[keep],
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
    duplicate_rule_cut_see(look$hidden[shown[look$noted[shown]]])
  )
}

# The clause pointing to the rows that explain the cut values named, by
# whether each such line hides a directive key: it has a directive_in_value
# row instead of a user_agent_cut row (ROBO-bkzqgvai), or none past Google's
# window. "" when no line named has a row.
duplicate_rule_cut_see <- function(hidden) {
  if (length(hidden) == 0L) {
    return("")
  }
  sprintf("; see the %s rows", duplicate_rule_cut_pointer(hidden))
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
# bingbot's as Bing does), so a twin only Google's cut merge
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
           "parameter, such as %s. This rule then does not reopen those ",
           "that a Disallow matches."),
    paste0("this rule may miss URLs where '%s' follows another parameter, ",
           "such as %s.")
  )
  sprintf(paste0("Pattern holds '?%s=', which matches '%s' only where a '?' ",
                 "stands right before it, so ", effect),
          name, name, name, example)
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
# (google_body_raw(): cut at the first NUL, `#` and the 16,663-byte line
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
    value <- google_body_raw(raw_lines[[i]], lines[[i]] == 1L,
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

# The opening of a stopped check's rule_check_stopped row, for the split and
# the pair check: in plain words with the file's own counts and its earliest
# skipped value, `stop` being slash_stop()'s. The other checks have their own.
slash_split_stop_intro <- function(stop) {
  shown <- slash_shown(stop$value)
  sprintf(paste0(
    "This file has %s whose path ends in '/', such as '%s'. For each one, ",
    "the validator checks whether crawlers treat '%s' and '%s' differently."
  ), slash_stop_rules(stop), shown$slash, shown$bare, shown$slash)
}

slash_pair_stop_intro <- function(stop) {
  shown <- slash_shown(stop$value)
  sprintf(paste0(
    "This file has %s that may come in pairs like '%s' and '%s'. For each ",
    "one, the validator checks whether the same crawlers have both forms."
  ), slash_stop_rules(stop), shown$bare, shown$slash)
}

slash_stop_rules <- function(stop) {
  if (stop$found == 1L) "1 rule" else sprintf("%d rules", stop$found)
}

# The counting sentences that follow the opening, singular or plural.
# `problem`: what a skipped rule may have (validation_checks).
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
# merge on the whole User-agent value, with Bing's suffix merge
# (validation_whole_value_keys(): `bingbot/2.0` merges with `bingbot`), so a
# pair that only Google's cut merge forms gets no row (its user_agent_cut
# rows cover it).
# Later lines cannot undo a pair, so a cut body is checked too. Candidates
# are read in line order, one (candidate, class) row each, while the rows
# fit `budget` (slash_budget()); later ones get no row: their other form
# sits on an earlier line, so every line read has what it needs. Returns a
# data frame of `line`, `type` and `message`, in line order; when the
# budget cut candidates, its "stopped" attribute holds slash_stop()'s counts.
# `own` as in slash_split_diagnostics().
slash_pair_diagnostics <- function(groups, budget = NULL, own = NULL) {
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
  every <- at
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
  held <- own_step(own, groups, at, hit, sum(read), {
    slash_pair_claims(groups, at, hit, rows, other)
  })
  hit <- held$hit
  earlier <- slash_pair_earlier(own, slash_pair_others(groups, at, hit, rows,
                                                       other), held$out)
  at <- at[hit]
  lead <- vapply(seq_along(at), function(i) {
    slash_pair_lead(rules$type[[at[[i]]]], earlier[[i]])
  }, "")
  found <- slash_rows(
    rules$type[at],
    line = rules$line[at],
    message = paste0(
      slash_pair_message(rules$value[at], lead),
      slash_crawler_note(groups$agents, rules$group[at], own = own,
                         out = held$out)
    )
  )
  attr(found, "stopped") <- slash_stop(rules, every, held$checked)
  found
}

# What a rule_slash_pair finding, a candidate `at[hit]`, says (own_claims()):
# each crawler has the rule and the line of the other form that its class names
# (`rows` and `other`, slash_pair_others()), and both match a URL below the one
# that ends in `/`.
slash_pair_claims <- function(groups, at, hit, rows, other) {
  rules <- groups$rules
  value <- rules$value[at[hit]]
  below <- own_path_below(
    ifelse(endsWith(value, "/"), value, slash_partner(value))
  )
  others <- slash_pair_others(groups, at, hit, rows, other)
  rbind(
    own_claims(below, line = rules$line[at[hit]], alone = TRUE),
    own_claims(below[others$finding], line = others$line,
               finding = others$finding, alone = TRUE, keys = others$keys)
  )
}

# The lines of the other form that each candidate `at[hit]` is a pair with, from
# `rows`, the (candidate, class) rows, and `other`, the line of each: the
# `finding`, an index of `hit`, the `line`, and the `keys` of the crawlers of
# that class (own_agent_keys()).
slash_pair_others <- function(groups, at, hit, rows, other) {
  agents <- groups$agents
  k <- which(rows$owner %in% hit)
  keys <- split(own_agent_keys(agents), paste(
    agents$group,
    end_anchor_agent_class(agents, validation_whole_value_keys(agents))
  ))
  out <- data.frame(finding = match(rows$owner[k], hit), line = other[k])
  out$keys <- unname(keys[paste(groups$rules$group[at[rows$owner[k]]],
                                rows$class[k])])
  out
}

# For each finding, the lines of `others` (slash_pair_others()) that its row
# names. Each class has its own first line of the other form; where classes
# differ, every such line is named, so the claim holds for each crawler, but not
# one that only crawlers left out have (`out`, own_left_out(), of the readers
# `own`).
slash_pair_earlier <- function(own, others, out) {
  by <- split(seq_len(nrow(others)), factor(others$finding, seq_along(out)))
  unname(Map(function(k, out) {
    if (nzchar(out)) {
      gone <- own_out(own, out)$key
      k <- k[!vapply(others$keys[k], function(own) all(own %in% gone), NA)]
    }
    sort(unique(others$line[k]))
  }, by, out))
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
# and does not list it (ROBO-sixcrrvz). Where the finding does not hold for
# other crawlers either (`out`, own_left_out(), of the readers `own`), the note
# says for whom it does and for whom not (own_out_note()). Without `who`, it
# only says that, as the row names its crawlers itself.
slash_crawler_note <- function(agents, group,
                               claude = logical(length(group)),
                               own = NULL, out = character(length(group)),
                               who = rep(TRUE, length(group))) {
  named <- group_named_agents(agents)
  claude <- group %in% group[claude]
  id <- paste(group, out, who, sep = "\n")
  first <- which(!duplicated(id))
  note <- vapply(first, function(i) {
    at <- named[[as.character(group[[i]])]]
    but <- claude[[i]] & agents$key[at] == "claude-user"
    if (nzchar(out[[i]])) {
      left <- own_out(own, out[[i]])
      left$reader <- unique(c(left$reader, if (any(but)) "claude"))
      gone <- but | (agents$key[at] %in% left$key & !agents$global[at])
      return(own_out_note(agents, at[!gone & who[[i]]], at[gone], left))
    }
    # Every name can be a spelling of Claude-User (`Claude-User/1.0`).
    if (!who[[i]] || length(at) < 2L || all(but)) {
      return("")
    }
    sprintf(" This holds for every crawler the group names%s: %s.",
            if (claude[[i]]) " except Claude-User" else "",
            quoted_names(agents$crawler[at[!but]]))
  }, "")
  note[match(id, id[first])]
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
# User-agent value and on Google's token, gives the same decisions and, for an
# Allow, the same deciding lines; the two merges coincide when no value is
# cut, and then one reading is made. A cut body is not checked: a later Allow
# could change a decision. The readings share `budget` (slash_budget()): each
# reads candidates in line order while its (candidate, class) rows and
# witness body lines fit what is left, and a candidate past it gets no row.
# Returns slash_rows() with a `directive` column; when the budget cut
# candidates, its "stopped" attribute holds slash_stop()'s counts.
# `own`: the crawlers with a reader of their own (own_readers()), which are
# asked whether each finding holds for them too (own_step()); NULL asks none.
# `skip` as in end_anchor_diagnostics().
slash_split_diagnostics <- function(groups, written = NULL, budget = NULL,
                                    claude_user = TRUE, own = NULL,
                                    skip = integer()) {
  groups <- slash_groups(groups)
  found <- slash_split_literal(groups, written, budget, claude_user, own, skip)
  if (!claude_user) {
    return(found)
  }
  slash_claude_more(groups, found, attr(found, "said"), written, budget, skip)
}

# The rows on literal rules. Its "said" attribute: whether one of them says how
# Claude-User reads such a rule, by the rule's type.
slash_split_literal <- function(groups, written, budget, claude_user, own,
                                skip = integer()) {
  rules <- groups$rules
  at <- slash_candidates(rules)
  at <- at[endsWith(rules$value[at], "/") & !rules$line[at] %in% skip]
  said <- c(disallow = FALSE, allow = FALSE)
  if (length(at) == 0L) {
    none <- slash_rows(character())
    none$severity <- character()
    attr(none, "said") <- said
    return(none)
  }
  if (is.null(budget)) {
    budget <- slash_budget(rules, at)
  }
  value <- rules$value[at]
  read <- witness_pair_readings(groups, at, slash_partner(value), value,
                                "long", written, budget)
  # Crawlers that share a Disallow can have `P` allowed by other rules, or by
  # none: the row names no line for that. One for an Allow does (#284).
  found <- which(ifelse(rules$type[at] == "allow", !is.na(read$line), read$ok))
  # The rows have words of their own for Claude-User (slash_claude_user()).
  held <- own_step(own, groups, at, found, read$checked, {
    slash_split_claims(rules, at[found], read$line[found])
  }, but = "claude-user")
  # An Allow opens nothing for it, and without its words a Disallow blocks
  # nothing for it either, so those rows need another crawler left.
  sole <- !own_some_left(own, groups$agents, rules$group[at[held$hit]],
                         held$out, but = "claude-user")
  some <- !sole | rules$type[at[held$hit]] != "allow"
  held$out <- held$out[some]
  found <- held$hit[some]
  rows <- slash_split_rows(groups, at[found], read$line[found],
                           claude_user = claude_user, own = own,
                           out = held$out)
  out <- slash_claude_user(groups, rows, claude_user = claude_user,
                           sole = rules$line[at[held$hit[sole]]])
  allow <- found[rules$type[at[found]] == "allow"]
  said[["disallow"]] <- !all(is.na(rows$mark_line))
  said[["allow"]] <- any(slash_claude_named(groups, rules$group[at[allow]]))
  attr(out, "said") <- said
  attr(out, "stopped") <- slash_stop(rules, at, held$checked)
  out
}

# What a rule_slash_split finding says of its rule `at` (own_claims()): the
# rule decides `P/`, and `P` comes out the other way, for an Allow by the line
# `bare_line`.
slash_split_claims <- function(rules, at, bare_line) {
  slash <- rules$value[at]
  allow <- rules$type[at] == "allow"
  rbind(own_claims(slash, allow, rules$line[at]),
        own_claims(slash_partner(slash), !allow,
                   ifelse(allow, bare_line, NA_integer_)))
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
# (slash_claude_applies()), and says that others are read alike; that row is a
# warning where a group names Claude-User, info where Claude-User gets the
# rule through `*`. `found` is slash_split_rows()'s frame, whose
# `mark_line` column it drops; it gains `severity`.
# `claude_user = FALSE` (a body that is not valid UTF-8,
# claude_reads_bytes()) gives no sentence, so every row stays info. An info on
# Disallows ends by saying when nothing needs doing. A row for
# Claude-User alone, on Disallows on lines `sole`, goes where the sentence is
# not on it, as they block nothing for it.
slash_claude_user <- function(groups, found, claude_user = TRUE,
                              sole = integer()) {
  found$severity <- rep("info", nrow(found))
  gone <- found$mark_line %in% sole
  marked <- if (claude_user) which(!is.na(found$mark_line)) else integer()
  if (length(marked) > 0L) {
    k <- marked[[which.min(found$mark_line[marked])]]
    gone[[k]] <- FALSE
    line <- found$mark_line[[k]]
    shown <- slash_shown(groups$rules$value[match(line, groups$rules$line)])
    # It strips the `/` for every other Disallow that ends in one too, with a
    # row of its own or not (#135).
    rules <- groups$rules
    ends <- which(rules$type == "disallow" & rules$line != line &
                    grepl(".[/][$]?$", rules$value, useBytes = TRUE))
    others <- any(slash_claude_applies(groups, ends))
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
      if (others) {
        " It reads the file's other Disallows that end in '/' the same way."
      },
      if (!named) " Such a rule still covers what is below the folder for it."
    )
    if (named) {
      found$severity[[k]] <- "warning"
    }
  }
  # Every standard WordPress file has such a Disallow (#267).
  quiet <- found$type == "disallow" & found$severity == "info"
  found$message[quiet] <- paste(
    found$message[quiet], "For a crawler that keeps the '/', nothing needs",
    "doing where the URL without it only redirects to the one with it, as it",
    "does for most folders."
  )
  found <- found[!gone, , drop = FALSE]
  rownames(found) <- NULL
  found$mark_line <- NULL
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
# so `P`, a prefix of it; slash_near_rules()), so the decisions are the whole
# group's. A row's own rule is always in its body. `rows` counts the rows
# kept within `budget` and `spent` their body lines.
slash_split_bodies <- function(rules, held, paths, class, written = NULL,
                               owner = seq_along(paths), budget = Inf) {
  near <- slash_near_rules(rules$type, rules$value, held, paths, class, owner,
                           budget)
  if (near$rows == 0L) {
    return(list(bodies = character(), rule = integer(), start = integer(),
                rows = 0L, spent = near$spent))
  }
  row <- near$row
  rule <- near$rule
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
  kept <- seq_len(near$rows)
  bodies <- vapply(split(text, factor(row, kept)), function(x) {
    paste0("User-agent: witness\n", paste(x, collapse = ""))
  }, "", USE.NAMES = FALSE)
  list(bodies = bodies, rule = rule, start = match(kept, row),
       rows = near$rows, spent = near$spent)
}

# Which rules can match the path of each row: `row` and `rule` (indexes of
# `type` and `value`), row after row in file order. `paths`, `class`, `held`
# and `owner` as slash_split_bodies() takes them. A rule can match a path when
# the path starts with the rule's literal head (slash_rule_parts()) and holds
# each later literal fragment. A rule with no
# later fragment is found by its head (slash_head_hits()), one with one
# through its longest later fragment (slash_fragment_hits()) or by its head,
# whichever fewer paths hold: every path can hold the fragment of
# `/a*q=`, `/b*q=` and so on. Both keep a
# superset of the rules that match. Rows are kept in order, whole
# owners (`owner`, the rows' candidates) at a time, while their body lines
# fit `budget` (slash_rows_within()); `rows` counts the rows kept and
# `spent` their body lines. Without the budget the body lines could grow
# with rules times candidates: rules sharing a prefix or a fragment's first
# bytes with every candidate (ROBO-dbvmxcfw). The rest of the work is linear
# in `held` and in the bytes of the paths.
slash_near_rules <- function(type, value, held, paths, class, owner, budget) {
  rule <- held$rule
  part <- slash_rule_parts(type[rule], value[rule])
  head <- part$head
  frag <- part$frag
  wide <- which(nzchar(frag))
  far <- slash_fragment_hits(rule[wide], held$class[wide], head[wide],
                             frag[wide], paths, class)
  sooner <- slash_head_counts(held$class[wide], head[wide], paths, class) <
    lengths(far$found)
  by_head <- !nzchar(frag)
  by_head[wide[sooner]] <- TRUE
  near <- slash_head_hits(rule[by_head], held$class[by_head], head[by_head],
                          paths, class)
  for (part in c("found", "rule", "head", "id")) {
    far[[part]] <- far[[part]][!sooner]
  }
  within <- slash_rows_within(near, far, owner, budget)
  if (within$rows == 0L) {
    return(list(row = integer(), rule = integer(), rows = 0L,
                spent = within$spent))
  }
  pairs <- slash_pairs_upto(near, far, paths, within$rows)
  by <- order(pairs$row, pairs$rule)
  list(row = pairs$row[by], rule = pairs$rule[by], rows = within$rows,
       spent = within$spent)
}

# How many leading rows slash_near_rules() keeps: all of them when their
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
# Allow ending in `/index.htm...` is cut after its last `/`. Google and Bing's
# own crawlers also try that path with `$`. Only a final `$` anchors. A `$`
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

# Where rules can match by their head, unbuilt: `row`, a row
# whose path starts with some rule's head in the rule's class, and
# `found`, those rules, one vector per entry of `row`.
slash_head_hits <- function(rule, rule_class, head, paths, class) {
  if (length(rule) == 0L) {
    return(list(row = integer(), found = list()))
  }
  at <- slash_head_lookup(rule_class, head, paths, class)
  by_key <- unname(split(rule, factor(at$key, seq_len(max(at$key)))))
  list(row = at$row, found = by_key[at$hit])
}

# How many paths start with each rule's `head` in its class.
slash_head_counts <- function(rule_class, head, paths, class) {
  if (length(head) == 0L) {
    return(integer())
  }
  at <- slash_head_lookup(rule_class, head, paths, class)
  tabulate(at$hit, max(at$key))[at$key]
}

# `key`, a number for each rule's class and `head`, and which paths start with
# them: `row`, the path, and `hit`, the key. Heads are looked up
# at their distinct lengths only, so a long path costs its length, not its
# length squared.
slash_head_lookup <- function(rule_class, head, paths, class) {
  key <- paste(rule_class, head, sep = "\n")
  known <- unique(key)
  sizes <- sort(unique(nchar(head, "bytes")))
  # A perf filter only: a head longer than the path is no prefix of it, so
  # looking it up too would find nothing.
  n <- findInterval(nchar(paths, "bytes"), sizes)
  row <- rep(seq_along(paths), n)
  size <- sizes[sequence(n)]
  hit <- match(paste(class[row], substr(paths[row], 1L, size), sep = "\n"),
               known)
  list(key = match(key, known), row = row[!is.na(hit)],
       hit = hit[!is.na(hit)])
}

# Where rules with a later fragment can match, unbuilt: for each rule, in
# `found`, the rows (ascending) whose path, in the rule's class, holds the
# rarest run of three bytes of the fragment (slash_gram_index(),
# slash_rarest_gram()); with `rule` and `head`,
# and, for counting, `index`, the distinct postings, and `id`, each rule's
# place in it (NA for none).
slash_fragment_hits <- function(rule, rule_class, head, frag, paths, class) {
  if (length(rule) == 0L) {
    return(list(found = list(), rule = integer(), head = character(),
                index = list(), id = integer()))
  }
  size <- pmin(nchar(frag, "bytes"), 3L)
  index <- slash_gram_index(paths, class, sort(unique(size)))
  id <- slash_rarest_gram(index, rule_class, frag, size)
  found <- index[id]
  found[lengths(found) == 0L] <- list(integer())
  list(found = unname(found), rule = rule, head = head,
       index = unname(index), id = id)
}

# For each fragment `frag`, the place in `index` of its run of `size` bytes
# that the fewest rows hold; NA where no row holds one of its runs, as such a
# rule matches none of them. Its first run would not do: `/*/shop/a`,
# `/*/shop/b` and so on share it.
slash_rarest_gram <- function(index, rule_class, frag, size) {
  runs <- nchar(frag, "bytes") - size + 1L
  of <- rep(seq_along(frag), runs)
  start <- sequence(runs)
  id <- match(paste(rule_class[of],
                    substr(frag[of], start, start + size[of] - 1L),
                    sep = "\n"), names(index))
  held <- unname(lengths(index))[id]
  held[is.na(id)] <- 0L
  by <- order(of, held)
  id[by[!duplicated(of[by])]]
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
# Disallows get slash_claude_user()'s sentence. `own` and `out` as in
# slash_crawler_note().
slash_split_rows <- function(groups, at, bare_line, claude_user = TRUE,
                             own = NULL, out = character(length(at))) {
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
      slash_crawler_note(groups$agents, rules$group[opened], claude, own,
                         out[allow]),
      stripped
    )
  )
  # Each row's first Disallow that applies to Claude-User, for
  # slash_claude_user() (ROBO-frmysrfv).
  blocked$mark_line <- rep(NA_integer_, nrow(blocked))
  found <- rbind(blocked, slash_open_rows(
    groups, at[!allow], mark = slash_claude_applies(groups, at[!allow]),
    own = own, out = out[!allow]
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
# Disallow (NA for none). Rules that do not hold for the same crawlers (`out`,
# own_left_out(), of the readers
# `own`) get rows of their own. `valueless`: whether each of `at` gets the
# sentence of claude_valueless_note(), which ends the row of a group that names
# Claude-User.
slash_open_rows <- function(groups, at, cap = 5L,
                            message = slash_open_message, mark = NULL,
                            own = NULL, out = character(length(at)),
                            valueless = logical(length(at))) {
  rules <- groups$rules
  if (length(at) == 0L) {
    out <- slash_rows(character())
    if (!is.null(mark)) {
      out$mark_line <- integer()
    }
    return(out)
  }
  group <- rules$group[at]
  signature <- paste(slash_open_sets(groups, group), out, sep = "\n")
  sets <- split(seq_along(at), factor(signature, unique(signature)))
  first <- vapply(sets, `[[`, 0L, 1L)
  # The group's first User-agent line the check reads (slash_groups() may
  # have left out a policy-token line before it); agents are in file order.
  anchor <- groups$agents$line[match(group[first], groups$agents$group)]
  text <- vapply(sets, function(k) {
    message(rules$value[at[k]], rules$line[at[k]], cap)
  }, "", USE.NAMES = FALSE)
  claude <- slash_claude_named(groups, group[first])
  ends <- claude & vapply(sets, function(k) any(valueless[k]), NA)
  out <- slash_rows(
    rep("disallow", length(sets)), anchor,
    paste0(text, slash_crawler_note(
      groups$agents, group[first], !is.null(mark) & claude, own, out[first]
    ), ifelse(ends, claude_valueless_note(), "")),
    directive = "user-agent"
  )
  if (!is.null(mark)) {
    out$mark_line <- vapply(sets, function(k) {
      hit <- k[mark[k]]
      if (length(hit) == 0L) NA_integer_ else rules$line[at[hit[[1L]]]]
    }, 0L, USE.NAMES = FALSE)
  }
  out
}

# What a row says of Claude-User where its advice is on the URL with a query and
# on the one without: a query of parameters without a value is none to it
# (agent_rebuilt_queries_v1(), #251).
claude_valueless_note <- function() {
  paste0(" Claude-User leaves out each parameter without a value before it ",
         "checks a URL (observed 2026-12-31 and 2027-01-01). So, but for a ",
         "folder such as '/a/', it checks a URL whose query is only '?flag' ",
         "as the URL without a query, and no rule tells the two apart for it.")
}

# Whether each rule `value` ends in `end`, and claude_valueless_note() holds for
# the path before it. Not for a folder: Claude-User checks `/a/` as `/a`, and
# its reader keeps the `/` of `/a/?flag`, as that one wasn't measured.
claude_valueless_ends <- function(value, end) {
  path <- substr(value, 1L, nchar(value) - nchar(end))
  endsWith(value, end) & (path == "/" | !endsWith(path, "/"))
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
# NUL is unknown. No row names a line where a file of `size` bytes could pass
# a reader's size limit, or Bing's limit of rules in `views` (engine_views()),
# with the lines of all rows added (lines_fit_size_limits(), #226;
# rules_fit_bing_limit(), #285). `own` as in slash_split_diagnostics().
# `skip`: lines that are no candidates, as they are no plain pattern
# (regex_rule_diagnostics()).
end_anchor_diagnostics <- function(groups, written = NULL, budget = NULL,
                                   nul_cut = integer(), own = NULL,
                                   size = 0L, skip = integer(), views) {
  groups <- slash_groups(groups)
  rules <- groups$rules
  at <- end_anchor_candidates(rules)
  at <- at[!rules$line[at] %in% skip]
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
  fix <- end_anchor_fixes(rules, at[hit], written, nul_cut)
  if (length(hit) > 0L && (isTRUE(groups$bing_bare) ||
        !lines_fit_size_limits(size, paste("Disallow:", fix$fix)) ||
        !rules_fit_bing_limit(views, length(hit)))) {
    fix$state[] <- "cut"
  }
  fix <- end_anchor_open(groups, at[hit], pair[hit], fix, written)
  fix <- end_anchor_open_said(own, groups, at[hit], pair[hit], fix)
  held <- own_step(own, groups, at, hit, checked, {
    end_anchor_claims(groups, at[hit], pair[hit], fix)
  })
  fix <- end_anchor_open_left(own, groups$agents,
                              fix[match(held$hit, hit), , drop = FALSE],
                              held$out)
  hit <- held$hit
  hit_line <- rules$line[at[hit]]
  message <- function(value, line, cap) {
    k <- match(line, hit_line)
    end_anchor_message(value, line, cap, pair[hit][k],
                       fix[k, , drop = FALSE])
  }
  # The line for a rule `/x$` closes `/x?flag` to Claude-User too, as the rule
  # blocks `/x`; the one for `/x?$` doesn't.
  out <- slash_open_rows(groups, at[hit], message = message, own = own,
                         out = held$out,
                         valueless = claude_valueless_ends(
                           rules$value[at[hit]], "?$"
                         ))
  attr(out, "stopped") <- slash_stop(rules, at, held$checked)
  out
}

# What a rule_end_anchor_query finding says of its rule `at`, shown with filler
# pair `pair` (own_claims()): the rule blocks the control and the witness
# comes out allowed; and, from `fix` (end_anchor_open()), that the line that
# closes the gap blocks the witness, and which Allow keeps it open, each for
# the crawlers the row says it of.
end_anchor_claims <- function(groups, at, pair, fix) {
  rules <- groups$rules
  shown <- end_anchor_witness(rules$value[at], pair)
  give <- which(fix$state %in% c("line", "long"))
  open <- which(fix$state == "open" & vapply(fix$open_by, is.null, NA))
  rbind(own_claims(shown$control, FALSE, rules$line[at]),
        own_claims(shown$witness, TRUE),
        end_anchor_added(groups, at, pair, give, FALSE,
                         agents = fix$closes[give]),
        end_anchor_added(groups, at, pair, open, TRUE, fix$allow_line[open]),
        end_anchor_open_claims(groups, at, pair, fix))
}

# The part of end_anchor_claims() on `fix$open_by`, one claim per Allow.
end_anchor_open_claims <- function(groups, at, pair, fix) {
  by <- function(name) {
    unlist(lapply(fix$open_by, `[[`, name), recursive = FALSE)
  }
  end_anchor_added(groups, at, pair,
                   rep(seq_along(at), vapply(fix$open_by, NROW, 0L)), TRUE,
                   as.integer(by("line")), as.list(by("agents")))
}

# The claims (own_claims()) that the witnesses of the findings `k`, on the rules
# `at[k]` with filler pair `pair[k]`, come out `allowed` with the line that
# closes the gap added, by the rule on `line`: each for the crawlers of the
# agent lines `agents`, NULL for all.
end_anchor_added <- function(groups, at, pair, k, allowed, line = NA_integer_,
                             agents = list(NULL)) {
  if (length(k) == 0L) {
    return(NULL)
  }
  value <- groups$rules$value[at[k]]
  key <- own_agent_keys(groups$agents)
  own_claims(end_anchor_witness(value, pair[k])$witness, allowed, line,
             finding = k,
             added = paste0("Disallow:", end_anchor_fix_value(value)),
             keys = lapply(agents, function(own) if (!is.null(own)) key[own]))
}

# The control and the witness of each rule `value` with filler pair `pair`.
end_anchor_witness <- function(value, pair) {
  fill <- end_anchor_fillers()
  control <- end_anchor_controls(value, fill$path[pair])
  list(control = control,
       witness = paste0(control, end_anchor_query(control, fill$query[pair])))
}

# The filler-pair readings of the candidates `at` (filler_pair_reads()): each
# must decide its control, and the witness get the other decision. With `by`,
# only the rule on that line may decide the witness.
end_anchor_reads <- function(groups, at, written, budget, by = NULL) {
  fill <- end_anchor_fillers()
  value <- groups$rules$value
  filler_pair_reads(at, length(fill$path), budget, function(at, k, budget) {
    control <- end_anchor_controls(value[at], fill$path[[k]])
    witness <- paste0(control, end_anchor_query(control, fill$query[[k]]))
    read <- witness_pair_readings(groups, at, control, witness, "short",
                                  written, budget)
    read$ok <- read$ok & (is.null(by) | read$line %in% by)
    read
  })
}

# What `read_pair(at, k, budget)`, a witness_pair_readings() of the candidates
# `at` with filler pair `k`, finds for each of `n` pairs, sharing `budget`: each
# pair reads, in line order, the candidates every earlier pair read and
# left unreported. Returns list(pair, finished): `pair`, the first pair
# that passed (NA when none did), and `finished`, whether the candidate's
# reading is done, as it is once a pair passes or every pair has read it.
# A candidate some pair did not reach within the budget is not finished.
filler_pair_reads <- function(at, n, budget, read_pair) {
  pair <- rep(NA_integer_, length(at))
  finished <- rep(FALSE, length(at))
  todo <- seq_along(at)
  for (k in seq_len(n)) {
    read <- read_pair(at[todo], k, budget)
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
  if (k == n) {
    finished[todo] <- TRUE
  }
  list(pair = pair, finished = finished)
}

# The rows of a check that shows each of its candidates `at` with the filler
# pair that passed (`read`, filler_pair_reads()): `claims(rules, at, pair)`
# gives what the findings say (own_claims()), for the readers `own`, and
# `message(value, line, cap, pair)` a row's text. With slash_stop()'s counts as
# "stopped". `valueless`: as for slash_open_rows().
filler_pair_rows <- function(groups, at, read, own, claims, message,
                             valueless = logical(length(at))) {
  rules <- groups$rules
  # Candidates count as checked in line order up to the first one whose
  # reading did not finish; a row past it would contradict the stop row.
  checked <- match(FALSE, read$finished, nomatch = length(at) + 1L) - 1L
  pair <- read$pair
  pair[seq_along(pair) > checked] <- NA_integer_
  hit <- which(!is.na(pair))
  held <- own_step(own, groups, at, hit, checked,
                   claims(rules, at[hit], pair[hit]))
  hit <- held$hit
  hit_line <- rules$line[at[hit]]
  out <- slash_open_rows(groups, at[hit], message = function(value, line, cap) {
    message(value, line, cap, pair[hit][match(line, hit_line)])
  }, own = own, out = held$out, valueless = valueless[hit])
  attr(out, "stopped") <- slash_stop(rules, at, held$checked)
  out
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
# with a `=` after a `*` in its last segment (`/*logged_in=1$`): the `*`
# stands for the URL's `?` too, so the value already ends in a query
# parameter, and the URL with a second `?` is one nobody asks for (#46). Not
# one whose control holds a `.` or `..` segment, written as is or as `%2E`
# (query_parameter_candidates()'s scan), here also one the `?` of `?$`
# ends (`/a/.?$`): URL normalization would remove it
# from the control before matching. Nor one whose control holds a `%` that
# starts no two-hex-digit escape (rule_invalid_percent_escape): no correctly
# encoded URL carries it, so there is no exact control to show. Nor one
# holding a space, a tab, another control byte or DEL (rule_inner_whitespace,
# rule_control_character): no URL a crawler sends carries such a byte. Nor a
# rule for a file type pages load to show their content
# (render_resource_candidates(), `/*.js$`): rule_render_resource_blocked says
# that blocking it hurts, so no row says to block more of it (#267).
end_anchor_candidates <- function(rules) {
  value <- rules$value
  hit <- which(
    rules$type == "disallow" &
      grepl("^[/*][^?$]*[?]?[$]$", value, useBytes = TRUE) &
      !endsWith(value, "*$")
  )
  hit <- hit[!grepl("^(/?[*]+|[*][/*]*)[?][$]$|[*][^/]*=[^/?]*$", value[hit],
                    useBytes = TRUE)]
  control <- end_anchor_controls(value[hit])
  hit <- hit[url_safe_path(value[hit], control) &
               !grepl("/([.]|%2E){1,2}[?]$", control, useBytes = TRUE)]
  setdiff(hit, render_resource_candidates(rules))
}

# The line that closes each candidate `at`'s gap, as a data frame of `fix`
# and `state`: the value as written (`written`, slash_written_rules(), with
# its outer blanks trimmed) when it is printable ASCII and ends in `$`,
# else the canonical value, which Google compares the same way; with `?`
# in place of the final `$`, or, where a `?` comes right before it,
# without the `$` (end_anchor_fix_value()). `state` is "line", "long" for
# a line past 40 bytes, which the message would have to cut, so it gives
# the pattern instead, or "cut" for a line in `nul_cut`, whose written
# value past the NUL is unknown; end_anchor_diagnostics() also sets "cut" on
# every line of a file near a limit of its size. end_anchor_open() fills
# `allow_line`, `allow_value`, `open_by` and `closes`.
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
  state <- end_anchor_given(fix)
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
  out$closes <- vector("list", length(fix))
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
# and otherwise the line stays. Unless one Allow does it for them all,
# `open_by` holds, for each Allow that decides for some crawler, its line, its
# value and the crawlers it keeps open, by name and by agent line
# (end_anchor_open_crawlers()), and `closes` the agent lines of the others
# (NULL: every crawler's). A line in `nul_cut` is not read. The
# bodies are those of the readings that reported the rules, one line
# longer, so this takes no budget of its own; each merge's token classes
# are read once, not once per rule.
end_anchor_open <- function(groups, at, pair, fix, written = NULL) {
  rules <- groups$rules
  read <- which(fix$state != "cut")
  if (length(read) == 0L) {
    return(fix)
  }
  value <- rules$value[at[read]]
  witness <- end_anchor_witness(value, pair[read])$witness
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
  # line. Unless one Allow does it for all, each with the crawlers it leaves
  # open.
  left <- end_anchor_open_crawlers(agents, group, owners, merges)
  every <- vapply(left, function(d) is.null(d) || d$every, NA)
  for (j in which(!vapply(left, is.null, NA))) {
    d <- left[[j]]
    fix$open_by[[k[[j]]]] <- data.frame(
      line = rules$line[d$rule], value = rules$value[d$rule],
      crawlers = d$crawlers, agents = I(d$agents), stringsAsFactors = FALSE
    )
    fix$closes[[k[[j]]]] <- d$closes
  }
  fix$state[k[every]] <- ifelse(by[every] > 0L, "open", "none")
  fix
}

# `fix` (end_anchor_open()) as the crawlers' own readers (`own`, own_readers())
# have it: a crawler that a group names and whose own reader does not keep the
# query open by the Allow said to is one that the line closes it for, which
# end_anchor_claims() then says and own_step() asks. So the line is given for
# that crawler, also where the Allow keeps the query open for all on Google.
end_anchor_open_said <- function(own, groups, at, pair, fix) {
  asked <- which(fix$state == "open" | !vapply(fix$open_by, is.null, NA))
  if (length(asked) == 0L) {
    return(fix)
  }
  some <- fix[asked, , drop = FALSE]
  some$open_by <- end_anchor_open_each(groups, at[asked], some)
  claims <- end_anchor_open_claims(groups, at[asked], pair[asked], some)
  out <- own_each_left_out(own, groups$agents,
                           groups$rules$group[at[asked[claims$finding]]],
                           claims)
  # Each change of `fix` itself would copy all of it.
  closes <- fix$closes
  open_by <- fix$open_by
  given <- logical(nrow(fix))
  wrong <- split(out[nzchar(out)], claims$finding[nzchar(out)])
  # Rules that one Allow keeps open for the same crawlers share an answer.
  lone <- vapply(fix$open_by[asked], is.null, NA)
  id <- paste(groups$rules$group[at[asked]], some$allow_line,
              ifelse(lone, "", seq_along(asked)))
  seen <- list()
  for (j in as.integer(names(wrong))) {
    ids <- wrong[[as.character(j)]]
    key <- paste(c(id[[j]], ids), collapse = "\n")
    if (is.null(seen[[key]])) {
      by <- some$open_by[[j]]
      gone <- unlist(lapply(ids, function(id) own_out(own, id)$key))
      gone <- intersect(unlist(by$agents), which(groups$agents$key %in% gone))
      seen[[key]] <- list(gone = gone, left = end_anchor_open_but(
        by, gone, groups$agents
      ))
    }
    k <- asked[[j]]
    if (length(seen[[key]]$gone) > 0L) {
      closes[[k]] <- union(closes[[k]], seen[[key]]$gone)
      open_by[k] <- list(seen[[key]]$left)
      given[[k]] <- TRUE
    }
  }
  fix$closes <- closes
  fix$open_by <- open_by
  fix$state[given] <- end_anchor_given(fix$fix[given])
  fix
}

# The `open_by` of each finding of `fix` (end_anchor_open()), on the rules `at`:
# where one Allow does it for all, that one with every agent line of the group.
end_anchor_open_each <- function(groups, at, fix) {
  out <- fix$open_by
  lone <- which(vapply(out, is.null, NA))
  group <- as.character(groups$rules$group[at])
  named <- split(seq_len(nrow(groups$agents)), groups$agents$group)
  id <- paste(group, fix$allow_line)
  first <- lone[!duplicated(id[lone])]
  made <- lapply(first, function(k) {
    data.frame(line = fix$allow_line[[k]], value = fix$allow_value[[k]],
               crawlers = "", agents = I(list(named[[group[[k]]]])),
               stringsAsFactors = FALSE)
  })
  out[lone] <- made[match(id[lone], id[first])]
  out
}

# The `state` of end_anchor_fixes() for each line `fix` that is given: "long"
# for one that the message would have to cut.
end_anchor_given <- function(fix) {
  ifelse(nchar(fix, "bytes") > 40L, "long", "line")
}

# The Allows `by`, one element of `fix$open_by` (end_anchor_open()), without the
# crawlers of the agent lines `gone`: one that keeps the query open for none of
# the others is not named. NULL for none.
end_anchor_open_but <- function(by, gone, agents) {
  if (is.null(by)) {
    return(NULL)
  }
  by$agents <- I(lapply(by$agents, setdiff, gone))
  by <- by[lengths(by$agents) > 0L, , drop = FALSE]
  by$crawlers <- vapply(by$agents, end_anchor_open_names, "", agents = agents)
  if (nrow(by) > 0L) by
}

# `fix` (end_anchor_open()) without the crawlers that the rows leave out
# (`out`, own_left_out(), of the readers `own`): a line that closes the gap for
# none of the others is not given.
end_anchor_open_left <- function(own, agents, fix, out) {
  for (k in which(nzchar(out) & !vapply(fix$open_by, is.null, NA))) {
    gone <- which(agents$key %in% own_out(own, out[[k]])$key)
    fix$open_by[k] <- list(end_anchor_open_but(fix$open_by[[k]], gone, agents))
    if (length(setdiff(fix$closes[[k]], gone)) == 0L) {
      fix$state[[k]] <- "open"
    }
  }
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
# classes and deciding rules it leaves allowed): NULL when one rule does that
# for every crawler the group names, else a list of `every`, whether it holds
# for them all, and `rule` (the deciding
# rule, the first merge's first, in line order; none for a crawler no rule
# decides), `crawlers`, `agents` and `closes` (end_anchor_open_by()). Agent
# lines that share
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
    known <- p_known[p]
    every <- all(open[known])
    if (every && length(unique(rule[known])) == 1L) {
      next
    }
    # A name in an environment holds 10,000 bytes at most.
    key <- rfc9309_cache_key_v1(
      memo, paste0("k", paste(p[open], rule[open], collapse = " "))
    )
    if (is.null(memo[[key]])) {
      assign(key, c(list(every = every),
                    end_anchor_open_by(agents, members[p], rule)),
             envir = memo)
    }
    out[[j]] <- memo[[key]]
  }
  out
}

# Each deciding rule of `rule` (> 0, in line order) with the crawlers of
# the agent lines `members` (one set per entry of `rule`) it keeps open, as
# those lines (`agents`) and by name (`crawlers`, end_anchor_open_names()).
# `closes`: the agent lines no rule of `rule` keeps open (NA, or 0).
end_anchor_open_by <- function(agents, members, rule) {
  rule[is.na(rule)] <- 0L
  decides <- sort(unique(rule[rule > 0L]))
  held <- function(d) sort(as.integer(unlist(members[rule == d])))
  by <- lapply(decides, held)
  list(rule = decides, agents = by, closes = held(0L),
       crawlers = vapply(by, end_anchor_open_names, "", agents = agents))
}

# The crawlers on the agent lines `at` as
# quoted names joined for a sentence: each name once, a name that
# differs from an earlier one only in ASCII case left out, five at most, then a
# count; "some of the group's crawlers" when none has a name to show.
end_anchor_open_names <- function(at, agents) {
  named <- (agents$global[at] | nzchar(agents$uncut[at])) &
    !agents$misnamed[at]
  names <- agents$crawler[at][named]
  names <- names[!duplicated(ascii_lower(names))]
  if (length(names) == 0L) {
    return("some of the group's crawlers")
  }
  quoted_names(names)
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
  ends_empty <- endsWith(value, "?$")
  empty <- all(ends_empty)
  lead <- if (empty) {
    "These Disallows block only the URL with an empty query: "
  } else if (any(ends_empty)) {
    paste0("Each of these Disallows blocks a URL but not the same path with ",
           "a query that has a value: ")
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
# it holds for the crawlers the line works for. The matcher read one query URL
# with the line added, and an Allow at least as long as the line can still open
# others (`Allow: /x?special` beside `Disallow: /x?`), so the text leaves those
# out (#108).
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
    return(paste0(open, " To block the path with every query except those an ",
                  "Allow still opens, add ", named, " to the group."))
  }
  lead <- paste0(open, " To block each path with every query except those an ",
                 "Allow still opens, add ")
  except <- end_anchor_except(line[fix$state == "open"], cap)
  if (n > cap || any(fix$state[k] %in% c("long", "cut"))) {
    either <- if (any(endsWith(value[give], "?$"))) {
      " (without the '$' where '?$' ends it)"
    } else {
      ""
    }
    return(paste0(lead, "the same pattern with '?' in place of the final '$'",
                  either, " to the group", except, "."))
  }
  at <- k[give[k]]
  lines <- split(line[at], factor(fix$fix[at], unique(fix$fix[at])))
  named <- vapply(names(lines), function(f) {
    sprintf("'Disallow: %s' for %s %s", f,
            if (length(lines[[f]]) == 1L) "line" else "lines",
            joined_and(as.character(lines[[f]]), 0L))
  }, "", USE.NAMES = FALSE)
  paste0(lead, joined_and(named, 0L), " to the group", except, ".")
}

# The end of the sentence on several rules' lines: the rules on the lines
# `held`, `cap` at most, then a count, get none, listed or not, as an Allow
# keeps the query open for every crawler.
end_anchor_except <- function(held, cap) {
  if (length(held) == 0L) {
    return("")
  }
  shown <- utils::head(held, cap)
  sprintf(", except for %s %s, where an Allow keeps the query open",
          if (length(held) == 1L) "line" else "lines",
          joined_and(as.character(shown), length(held) - length(shown)))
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
# not block the query (the pattern in words past 40 bytes); where one Allow
# does not do that for every crawler, one sentence per Allow
# (`open_by`), naming the crawlers that Allow keeps open (#112). The rules read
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
    if (is.null(by)) {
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
# its "stopped" attribute holds slash_stop()'s counts. `own` as in
# slash_split_diagnostics().
query_valueless_diagnostics <- function(groups, written = NULL,
                                        skip = integer(), budget = NULL,
                                        own = NULL) {
  groups <- slash_groups(groups)
  rules <- groups$rules
  at <- query_valueless_candidates(rules, skip)
  if (length(at) == 0L) {
    return(slash_rows(character()))
  }
  if (is.null(budget)) {
    budget <- slash_budget(rules, at)
  }
  filler_pair_rows(groups, at,
                   query_valueless_reads(groups, at, written, budget), own,
                   query_valueless_claims, query_valueless_message)
}

# What a rule_query_parameter_valueless finding says of its rule `at`, shown
# with filler pair `pair` (own_claims()): the rule blocks the control, and
# the witness comes out allowed.
query_valueless_claims <- function(rules, at, pair) {
  control <- character(length(at))
  witness <- character(length(at))
  for (p in unique(pair)) {
    k <- which(pair == p)
    paths <- query_valueless_paths(rules$value[at[k]], p)
    control[k] <- paths$control
    witness[k] <- paths$witness
  }
  rbind(own_claims(control, FALSE, rules$line[at]),
        own_claims(witness, TRUE))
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

# The filler-pair readings of the candidates `at` (filler_pair_reads()). The
# witness is the short
# path and the control, which the candidate must decide, the long one. A
# pair counts wherever the witness comes out allowed, whichever rule allows
# it: a broad Allow (`Allow: /`) leaves the gap real, and one that opens
# the bare key (`Allow: /*?s$`) may be what the file means, which the row
# leaves to the reader.
query_valueless_reads <- function(groups, at, written, budget) {
  value <- groups$rules$value
  pairs <- length(query_valueless_fillers()$path)
  filler_pair_reads(at, pairs, budget, function(at, k, budget) {
    paths <- query_valueless_paths(value[at], k)
    witness_pair_readings(groups, at, paths$witness, paths$control, "long",
                          written, budget)
  })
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
# holds slash_stop()'s counts. `own` as in slash_split_diagnostics().
allow_reopens_diagnostics <- function(groups, written = NULL, budget = NULL,
                                      filter = TRUE, chunk = 1,
                                      own = NULL) {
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
  held <- own_step(own, groups, allows, hit, checked, {
    reopen_claims(rules, allows[hit], state$control[hit], state$line[hit])
  })
  hit <- held$hit
  out <- reopen_rows(groups, allows[hit], state$control[hit],
                     state$line[hit], state$cut[hit], own, held$out)
  attr(out, "stopped") <- slash_stop(rules, allows, held$checked)
  out
}

# What an allow_reopens_through_query finding says of its Allow `at`
# (own_claims()): the Allow opens the witness, and the line `decider`
# blocks the `control`.
reopen_claims <- function(rules, at, control, decider) {
  rbind(own_claims(reopen_witness(control, rules$value[at]), TRUE,
                   rules$line[at]),
        own_claims(control, FALSE, decider))
}

# The URL each `control` gives with the path its Allow `value` names in the
# query.
reopen_witness <- function(control, value) {
  paste0(control, "?q=", reopen_literal(value))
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
  witness <- reopen_witness(pairs$control, rules$value[at])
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
# one first, as order() keeps ties in place. `own` and `out` as in
# slash_open_rows().
reopen_rows <- function(groups, at, control, decider,
                        cut = logical(length(at)), own = NULL,
                        out = character(length(at))) {
  line <- groups$rules$line[at]
  rows <- function(k, extra) {
    message <- function(value, lines, cap) {
      j <- match(lines[[1L]], line)
      reopen_message(value[[1L]], lines, cap, control[j], decider[j], extra)
    }
    slash_open_rows(groups, at[k], cap = 4L, message = message, own = own,
                    out = out[k])
  }
  plain <- rows(which(!cut), "")
  only <- rows(which(cut), reopen_cut_text())
  found <- rbind(plain, only)
  found <- found[order(found$line), , drop = FALSE]
  rownames(found) <- NULL
  found
}

# The sentence a cut-only row adds: the pair holds where the User-agent
# value is cut to its token, as Google cuts it (ROBO-vuippbam), not where it is
# compared whole. The package's Bing matcher cuts it for `bingbot` alone, and
# its Yandex one for no name; a crawler that has one of them is asked about
# (own_step()).
reopen_cut_text <- function() {
  paste0(" Google cuts a User-agent value at its first character that a ",
         "crawler name cannot hold, so it merges these groups; a reader that ",
         "compares the whole value does not.")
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
# count, or "" when there are none. `who`: words for the end, if they do so for
# some crawlers only.
reopen_same_text <- function(lines, cap, noun = "Allow", who = "") {
  if (length(lines) == 0L) {
    return("")
  }
  if (length(lines) == 1L) {
    return(sprintf(" The %s on line %d does the same%s.", noun, lines, who))
  }
  shown <- utils::head(lines, cap)
  sprintf(" The %ss on lines %s do the same%s.", noun,
          joined_and(as.character(shown), length(lines) - length(shown)), who)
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
# its "stopped" attribute holds slash_stop()'s counts. `own` as in
# slash_split_diagnostics().
render_resource_diagnostics <- function(groups, written = NULL,
                                        budget = NULL, own = NULL) {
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
  pair <- render_resource_spelling(groups, at, pair, checked, written, own)
  hit <- which(!is.na(pair))
  witness <- render_resource_witness(rules$value[at[hit]],
                                     end_anchor_fillers()$path[pair[hit]])
  witness <- render_resource_retry(groups, at, hit, witness, written,
                                   read$left, own)
  # The naming has a budget of its own, so readings that use theirs up
  # leave it whole; the work stays linear in the file.
  named <- render_resource_named(groups, at, hit, witness, written, budget)
  # A row whose other lines did not fit is not checked, from its first
  # reported candidate on (render_resource_whole()).
  if (named$n < length(hit)) {
    checked <- hit[[named$n + 1L]] - 1L
    hit <- hit[seq_len(named$n)]
  }
  named <- render_resource_said(named, own, groups, at[hit], witness)
  held <- own_step(own, groups, at, hit, checked, {
    rbind(own_claims(witness, FALSE, rules$line[at[hit]]),
          render_resource_others(rules, named, witness))
  }, row = slash_open_sets(groups, rules$group[at[hit]]))
  kept <- match(held$hit, hit)
  hit <- held$hit
  hit_line <- rules$line[at[hit]]
  who <- if (length(hit) > 0L) render_resource_who(groups, own, named$keys)
  message <- function(value, line, cap) {
    k <- match(line, hit_line)
    other <- as.integer(unlist(named$rules[kept[k]]))
    said <- split(as.integer(unlist(named$said[kept[k]])), other)
    more <- setdiff(other, at[hit[k]])
    for_whom <- who(rules$group[at[hit[k[[1L]]]]], said[as.character(more)],
                    held$out[k[[1L]]])
    render_resource_message(value[[1L]], line,
                            split(rules$line[more], for_whom), cap,
                            witness[kept[k[[1L]]]])
  }
  out <- slash_open_rows(groups, at[hit], cap = 4L, message = message,
                         own = own, out = held$out)
  attr(out, "stopped") <- slash_stop(rules, at, held$checked)
  out
}

# Google reads a raw letter and its escapes alike. In a group naming only
# Yandex's and Bing's crawlers, put the escaped line first: their matchers can
# confirm only that spelling (#284). Both lines have the same witness and
# removal reading. In a mixed group another crawler can have a row of its own
# for the raw line.
# Move the result only within the checked part, without another reading.
render_resource_spelling <- function(groups, at, pair, checked, written, own) {
  rules <- groups$rules
  hit <- which(!is.na(pair))
  if (is.null(own) || is.null(written) ||
      !any(grepl("%", rules$value[at[hit]], fixed = TRUE))) {
    return(pair)
  }
  agents <- groups$agents
  native <- !agents$global &
    crawler_reader(agents$key) %in% c("yandex", "bing")
  eligible <- setdiff(agents$group[native], agents$group[!native])
  non_ascii <- grepl("[^\x01-\x7f]", written[at], useBytes = TRUE)
  raw <- hit[rules$group[at[hit]] %in% eligible & non_ascii[hit]]
  if (length(raw) == 0L) {
    return(pair)
  }
  ascii <- which(is.na(pair) & seq_along(pair) <= checked & !non_ascii)
  value <- sub("^[^:]*:[ \t]*", "", written[at[ascii]], useBytes = TRUE)
  escaped <- ascii[value == rules$value[at[ascii]]]
  key <- paste(rules$group[at], rules$value[at])
  twin <- escaped[match(key[raw], key[escaped])]
  found <- !is.na(twin)
  pair[twin[found]] <- pair[raw[found]]
  pair[raw[found]] <- NA_integer_
  pair
}

# What rule_render_resource_blocked says of the other rules a finding names
# (`named`, render_resource_named()), as own_claims(): each blocks the finding's
# `witness` for the crawlers it is named for.
render_resource_others <- function(rules, named, witness) {
  some <- seq_along(witness)
  finding <- rep(some, lengths(named$rules)[some])
  own_claims(witness[finding], FALSE,
             rules$line[as.integer(unlist(named$rules[some]))],
             finding = finding,
             keys = named$keys[as.integer(unlist(named$said[some]))])
}

# `named` (render_resource_named()) without the crawlers a group names whose own
# reader (`own`, own_readers()) does not confirm that the other rule blocks the
# `witness` of the finding, on the rule `at`: the row does not name it for them.
# One that follows `*` cannot be told from `*`, so own_step() leaves it out.
render_resource_said <- function(named, own, groups, at, witness) {
  claims <- render_resource_others(groups$rules, named, witness)
  if (nrow(claims) == 0L) {
    return(named)
  }
  owner <- factor(claims$finding, seq_along(at))
  out <- own_each_left_out(own, groups$agents,
                           groups$rules$group[at[claims$finding]], claims)
  said <- as.integer(unlist(named$said[seq_along(at)]))
  some <- which(nzchar(out))
  id <- paste(said[some], out[some], sep = "\n")
  first <- some[!duplicated(id)]
  keys <- Map(function(keys, out) setdiff(keys, own_out(own, out)$key),
              named$keys[said[first]], out[first])
  said[some] <- length(named$keys) + match(id, unique(id))
  named$said <- unname(split(said, owner))
  named$keys <- c(named$keys, unname(keys))
  named
}

# A function that says, for a row about the crawlers of a `group` without those
# of `out` (own_left_out(), of the readers `own`), whom of them each other rule
# blocks too, by the elements of `keys` (render_resource_named()) in its item
# of `said`: "all", their names, or NA for none.
render_resource_who <- function(groups, own, keys) {
  agents <- groups$agents
  key <- own_agent_keys(agents)
  named <- group_named_agents(agents)
  function(group, said, out) {
    at <- named[[as.character(group)]]
    if (nzchar(out)) {
      at <- at[!key[at] %in% own_out(own, out)$key]
    }
    set <- vapply(said, paste, "", collapse = " ")
    who <- vapply(said[!duplicated(set)], function(id) {
      has <- key[at] %in% unlist(keys[id])
      if (all(has)) {
        "all"
      } else if (any(has)) {
        quoted_names(agents$crawler[at[has]])
      } else {
        NA_character_
      }
    }, "")
    unname(who[match(set, unique(set))])
  }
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
# unreported (render_resource_pass()). Returns list(pair, finished, left) as
# end_anchor_reads() does: `pair`, the first filler that passed (NA when
# none did), `finished`, whether the candidate's reading is done, and
# `left`, what remains of the budget for render_resource_retry().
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
  list(pair = pair, finished = finished, left = budget)
}

# Keep a file that any crawler confirms. Where none does, try once more
# on the budget left after all three passes, before naming other lines.
# The usual own_step() then checks the chosen file and those lines together.
render_resource_retry <- function(groups, at, hit, witness, written,
                                  budget, own) {
  rules <- groups$rules
  agents <- groups$agents
  group <- rules$group[at[hit]]
  named <- agents$group[crawler_reader(agents$key) != "google"]
  ask <- which(group %in% named)
  if (length(ask) == 0L || budget <= 0 || !any(rules$type == "allow")) {
    return(witness)
  }
  # Only an Allow that can reach the file calls for a second reading.
  # Use the readers' loose prefixes and keep every escaped path, as a
  # reader can decode it before matching.
  other <- own$named$rules
  head <- unique(sub("[*].*$", "", other$loose[other$type == "allow"]))
  near <- slash_head_hits(seq_along(head), rep(1L, length(head)), head,
                          witness[ask], rep(1L, length(ask)))
  ask <- ask[seq_along(ask) %in% near$row | grepl("%", witness[ask],
                                                  fixed = TRUE)]
  out <- own_left_out(own, agents, group[ask],
                      own_claims(witness[ask], FALSE, rules$line[at[hit[ask]]]))
  again <- ask[!is.na(out) & !own_some_left(own, agents, group[ask], out)]
  if (length(again) == 0L) {
    return(witness)
  }
  # Pick a letter absent from the rules or a number they never spell.
  # End the number with a letter so adjacent stars keep it distinct.
  used <- c(rules$value, witness[again])
  bytes <- unlist(strsplit(used, "", fixed = TRUE, useBytes = TRUE))
  free <- setdiff(c("y", "z", letters), bytes)
  fill <- if (length(free) > 0L) {
    free[[1L]]
  } else {
    numbers <- unlist(strsplit(used, "[^0-9]+", useBytes = TRUE))
    paste0(setdiff(seq_len(length(numbers) + 1L), numbers)[[1L]], "a")
  }
  retry <- at[hit[again]]
  path <- render_resource_witness(rules$value[retry], fill)
  removed <- groups
  removed$rules$empty[at] <- TRUE
  read <- render_resource_pass(groups, removed, retry, path, written, budget)
  witness[again[read$ok]] <- path[read$ok]
  witness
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
# (render_resource_pairs()). Returns list(rules, said, keys, n): `rules`, per
# reported candidate, the indexes of `groups$rules` to name beside it, `said`,
# for each of those the element of `keys` that holds the crawlers
# (own_agent_keys()) it blocks the witness for, as an Allow of another group
# can open it for the rest, and `n`, how
# many leading reported candidates were read, cut back so that no row is
# read in part (render_resource_whole()). With none reported, nothing is
# read, so no expander is built.
render_resource_named <- function(groups, at, hit, witness, written,
                                  budget) {
  if (length(hit) == 0L) {
    return(list(rules = list(), said = list(), keys = list(), n = 0L))
  }
  agents <- groups$agents
  keys <- list(agents$uncut)
  if (!all(agents$uncut == agents$key)) {
    keys <- c(keys, list(agents$key))
  }
  head <- slash_rule_parts(groups$rules$type[at], groups$rules$value[at])$head
  set <- slash_open_sets(groups, groups$rules$group[at])
  n <- length(hit)
  found <- list()
  whose <- list()
  for (key in keys) {
    read <- render_resource_pairs(groups, key, at, hit, head, witness,
                                  written, budget, n, set)
    budget <- budget - read$spent
    n <- read$n
    found <- c(found, list(data.frame(
      owner = read$owner, rule = read$rule,
      class = length(whose) + as.integer(read$class)
    )))
    whose <- c(whose, read$keys)
  }
  found <- do.call(rbind, found)
  # One entry for each pair, with the classes of both merges it holds in; the
  # crawlers of each such set of classes are put together once.
  pair <- paste(found$owner, found$rule)
  first <- !duplicated(pair)
  classes <- unname(split(found$class, factor(pair, pair[first])))
  set_id <- vapply(classes, paste, "", collapse = " ")
  sets <- classes[!duplicated(set_id)]
  owner <- factor(found$owner[first], seq_along(hit))
  # Entries past `n` are left in: the caller reads the first `n` only.
  list(rules = unname(split(found$rule[first], owner)),
       said = unname(split(match(set_id, unique(set_id)), owner)),
       keys = lapply(sets, function(k) unique(unlist(whose[k]))),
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
# of the same row is no pair. Returns list(owner, rule, class, keys, n, spent):
# the pairs kept (`owner` indexing
# `hit`, `rule` indexing `groups$rules`), each with its class, the crawlers
# of every class (own_agent_keys()), the reported candidates read
# whole, and the work done.
render_resource_pairs <- function(groups, key, at, hit, head, witness,
                                  written, budget, n, set) {
  rules <- groups$rules
  expand <- validation_token_expander(groups, key)
  rows <- expand(rules$group[at[hit[seq_len(n)]]])
  held <- render_resource_held(expand, rules$group[at], rows$class, budget)
  if (is.null(held$owner)) {
    return(list(owner = integer(), rule = integer(), class = integer(),
                keys = list(), n = 0L, spent = held$spent))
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
  agents <- groups$agents
  class_of <- attr(expand, "class_of")
  class_of <- class_of[ifelse(agents$global, "*", key)]
  list(owner = rows$owner[pair_row[hit_pair]][blocks],
       rule = at[pair_at[hit_pair]][blocks],
       class = rows$class[pair_row[hit_pair]][blocks],
       keys = unname(split(own_agent_keys(agents),
                           factor(class_of, seq_len(max(0L, class_of,
                                                        na.rm = TRUE))))),
       n = n, spent = spent + alone$spent)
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

# One row's text, in short sentences: the Disallow `value[1]` on `line[1]`
# with its chosen `witness`, then the lines of the row's other
# Disallows, `cap` at most, then a count: the rest of `line` and, by whom of
# the row's crawlers they block (render_resource_who()), `more`. The value and
# the witness are each elided past 40 bytes (query_parameter_cap()), so the
# text is bounded whatever the file holds. A value is printable ASCII
# (url_safe_path() leaves out control bytes, and the canonical value
# escapes the rest), so it shows as is.
render_resource_message <- function(value, line, more, cap, witness) {
  some <- setdiff(names(more), "all")
  paste0(
    sprintf("The Disallow on line %d ('%s') blocks '%s'.", line[[1L]],
            query_parameter_cap(value, 40L),
            query_parameter_cap(witness, 40L)),
    reopen_same_text(sort(c(line[-1L], more$all)), cap, "Disallow"),
    paste(as.character(Map(function(line, who) {
      reopen_same_text(sort(line), cap, "Disallow", paste(" for", who))
    }, more[some], some)), collapse = ""),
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
# counts. `own` as in slash_split_diagnostics().
prefix_sibling_diagnostics <- function(groups, written = NULL,
                                       budget = NULL, own = NULL) {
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
  held <- own_step(own, groups, at, hit, checked, {
    prefix_sibling_claims(rules, look$stem[hit], at[hit])
  })
  hit <- held$hit
  out <- prefix_sibling_rows(groups, look$stem[hit], at[hit], own, held$out)
  attr(out, "stopped") <- slash_stop(rules, at, held$checked)
  out
}

# What a rule_prefix_sibling finding says of the rules `stem` and `sibling`
# (own_claims()): its crawlers have both, and the stem matches the sibling's
# paths.
prefix_sibling_claims <- function(rules, stem, sibling) {
  path <- own_path_below(rules$value[sibling])
  rbind(own_claims(path, line = rules$line[stem], alone = TRUE),
        own_claims(path, line = rules$line[sibling], alone = TRUE))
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
# (slash_crawler_note()). Pairs that do not hold for the same crawlers (`out`,
# own_left_out(), of the readers `own`) get rows of their own.
prefix_sibling_rows <- function(groups, stem, sibling, own = NULL,
                                out = character(length(stem))) {
  if (length(stem) == 0L) {
    return(slash_rows(character()))
  }
  rules <- groups$rules
  o <- order(rules$line[stem], rules$line[sibling])
  stem <- stem[o]
  sibling <- sibling[o]
  out <- out[o]
  signature <- slash_open_sets(groups, rules$group[stem])
  narrow <- signature != slash_open_sets(groups, rules$group[sibling])
  signature <- paste(signature, out, sep = "\n")
  sets <- split(seq_along(stem), factor(signature, unique(signature)))
  first <- vapply(sets, `[[`, 0L, 1L)
  by_set <- vapply(sets, function(k) any(narrow[k]), NA)
  who <- prefix_sibling_who(groups$agents, rules$group[sibling], own, out)
  text <- vapply(sets, function(k) {
    prefix_sibling_message(rules$type[stem[k]], rules$value[stem[k]],
                           rules$line[stem[k]], rules$value[sibling[k]],
                           rules$line[sibling[k]],
                           if (any(narrow[k])) who[k] else NULL)
  }, "", USE.NAMES = FALSE)
  note <- slash_crawler_note(groups$agents, rules$group[sibling[first]],
                             own = own, out = out[first], who = !by_set)
  slash_rows(
    rules$type[stem[first]], rules$line[stem[first]], paste0(text, note)
  )
}

# For each of `group`, the crawlers it names as a list ("'a'", "'a' and
# 'b'"), five at most, then a count; values the whole-value merge reads as
# one count once, as first written (slash_crawler_note()). "" for a group
# of only lines hiding a directive key glued onto their token, which name
# no crawler anyone meant (ROBO-bkzqgvai). Without the crawlers of `out`
# (own_left_out(), of the readers `own`).
prefix_sibling_who <- function(agents, group, own = NULL,
                               out = character(length(group))) {
  named <- group_named_agents(agents)
  id <- paste(group, out, sep = "\n")
  first <- which(!duplicated(id))
  who <- vapply(first, function(i) {
    at <- named[[as.character(group[[i]])]]
    if (nzchar(out[[i]])) {
      at <- at[!agents$key[at] %in% own_out(own, out[[i]])$key]
    }
    if (length(at) == 0L) "" else quoted_names(agents$crawler[at])
  }, "")
  who[match(id, id[first])]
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
                                         full_block = FALSE, exempt = FALSE,
                                         labels = NULL, deaf = FALSE) {
  who <- wildcard_inheritance_who(tokens, one_group, labels)
  k <- missing$n
  listed <- wildcard_rule_list(missing)
  if (exempt) {
    return(wildcard_exempt_message(who, k, listed, deaf))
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
# them (ROBO-pbwijkdq): the `*` rules never applied to them. `deaf`: they
# ignore robots.txt altogether, so their own group doesn't apply either (#144).
wildcard_exempt_message <- function(who, k, listed, deaf = FALSE) {
  ignore <- if (who$several) "ignore" else "ignores"
  why <- if (deaf) {
    sprintf("%s robots.txt, says Google, this group included", ignore)
  } else {
    sprintf(
      "%s `User-agent: *` whether or not a group names %s (%s)", ignore,
      who$it, if (who$several) "Google's special-case crawlers" else
        "one of Google's special-case crawlers"
    )
  }
  sprintf(
    "%s %s, so %s never applied to %s: %s.", who$named, why,
    if (k == 1L) "this `User-agent: *` rule" else
      "these `User-agent: *` rules", who$it, listed
  )
}

# The wildcard_disallows_not_inherited message (ROBO-pbwijkdq): the lost `*`
# Disallows, whether the crawler's groups hold no Disallow at all, and what
# a named group does, without calling the loss a mistake.
wildcard_disallows_message <- function(tokens, one_group, lost, allow_only,
                                       let_in = FALSE, fix = NULL) {
  several <- length(tokens) > 1L
  named <- if (several) {
    paste(toString(tokens[-length(tokens)]), "and", tokens[[length(tokens)]])
  } else {
    tokens
  }
  it <- if (several) "them" else "it"
  k <- lost$n
  text <- sprintf(
    "%s %s only %s, so %s `User-agent: *` %s not apply to %s: %s.",
    named, if (several) "obey" else "obeys",
    if (one_group) "this group" else
      paste("the groups that name", it),
    if (k == 1L) "this" else "these",
    if (k == 1L) "Disallow does" else "Disallows do", it,
    wildcard_rule_list(lost)
  )
  if (allow_only) {
    text <- paste(text, sprintf(
      "%s no Disallow, so %s nothing for %s.",
      if (one_group) "This group holds" else "These groups hold",
      if (one_group) "it blocks" else "they block", it
    ))
  }
  paste0(
    text, " A named group replaces `User-agent: *` for the crawlers it names ",
    "instead of adding to it (RFC 9309 section 2.2.1).",
    if (let_in) {
      paste(" Such a group often lets a crawler in where `User-agent: *`",
            "keeps the others out.")
    },
    if (!is.null(fix)) {
      sprintf(" If %s meant to add to `User-agent: *`, repeat %s in %s.",
              if (one_group) "the group was" else "the groups were",
              wildcard_repeat_text(if (k == 1L) "this Disallow" else
                "these Disallows", fix),
              if (one_group) "it" else
                sprintf("the group at line %d", fix$into))
    }
  )
}

# The allow_reopens_wildcard_disallow message (ROBO-cufxicmz): each
# reopened path with the Allow that allows it and the `*` Disallow that
# disallows it, `cap` at most, without calling the opening a mistake.
wildcard_reopen_message <- function(tokens, one_group, found, fix = NULL,
                                    cap = 10L, bare = FALSE) {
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
  paste0(
    sprintf(
      paste0("%s %s only %s, so Allows there reopen %s, which `User-agent: *` ",
             "disallows: %s. A named group replaces `User-agent: *` for the ",
             "crawlers it names instead of adding to it (RFC 9309 section ",
             "2.2.1)."),
      joined_and(tokens, 0L), if (several) "obey" else "obeys",
      if (one_group) "this group" else
        paste("the groups that name", if (several) "them" else "it"),
      if (k == 1L) "this path" else "these paths", listed
    ),
    if (isTRUE(bare)) {
      paste0(" ", bing_bare_note)
    } else if (any(grepl("index.htm", found$allow_value, fixed = TRUE))) {
      paste0(" ", index_edit_note)
    } else if (!is.null(fix)) {
      sprintf(" If %s meant to stay blocked for %s, %s.",
              if (k == 1L) "this path was" else "these paths were",
              if (several) "them" else "it",
              paste(wildcard_reopen_fix_text(fix, one_group),
                    collapse = " and "))
    }
  )
}

# Rules (wildcard_shown()) as "Disallow: /a (line 2), Allow: /b (line 3)", then
# "and N more" for those not shown.
wildcard_rule_list <- function(missing) {
  shown <- missing$rules
  items <- sprintf(
    "%s: %s (line %d)",
    ifelse(shown$type == "allow", "Allow", "Disallow"),
    vapply(shown$value, function(value) {
      render_validation_line(charToRaw(value))
    }, "", USE.NAMES = FALSE),
    shown$line
  )
  listed <- toString(items)
  if (missing$n > nrow(shown)) {
    listed <- sprintf("%s, and %d more", listed, missing$n - nrow(shown))
  }
  listed
}

# The parser's value is canonical: non-ASCII bytes are already %XX escapes,
# so an invisible leading character shows as its escaped UTF-8 bytes.
validation_invisible_prefixes <- c(
  "U+200B" = "%E2%80%8B",
  "U+FEFF" = "%EF%BB%BF",
  "U+00A0" = "%C2%A0",
  "U+00AD" = "%C2%AD",
  "U+202F" = "%E2%80%AF",
  "U+2060" = "%E2%81%A0",
  "U+3000" = "%E3%80%80"
)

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
  shape <- validation_wide_shape(bytes[seq_len(min(n, content_check_bytes))],
                                 cut || n > content_check_bytes)
  if (is.null(shape)) {
    return(NULL)
  }
  list(signature = shape, basis = "byte_pattern")
}

# The encoding whose byte pattern a window without a byte-order mark shows,
# or NULL. `cut` as in validation_encoding_signature().
validation_wide_shape <- function(window, cut) {
  nul <- window == as.raw(0)
  if (!any(nul) || !all(window[!nul] %in% validation_wide_text_bytes)) {
    return(NULL)
  }
  for (shape in list(c("utf-32le", 4L, 1L), c("utf-32be", 4L, 4L),
                     c("utf-16le", 2L, 1L), c("utf-16be", 2L, 2L))) {
    if (validation_wide_pattern(window, as.integer(shape[[2L]]),
                                as.integer(shape[[3L]]), cut)) {
      return(shape[[1L]])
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
# tester, given it as text (U+FEFF in pasted input, not a served file), read it
# as part of line 1 (design/engine-disagreements.md, "A leading UTF-8 BOM"),
# which makes that line malformed to it. The message says what that tester did,
# so it reads Bing's line kinds (`bing`, of validation_groups(); line 1 without
# the mark, byte_order_mark_line()), not Google's parse: the mark is blamed for
# a loss only when, without it, Bing would read line 1 as a User-agent line
# naming a crawler or a Sitemap line naming a URL. An Allow or Disallow line
# there applies to no crawler either way (rule_without_user_agent), so it loses
# nothing. What a lost User-agent line costs follows
# design/robotstxtbing-v2-spec.md section 9.3: blank, comment and malformed
# lines are transparent, a User-agent line naming a crawler before any rule
# stacks into the group, and a Sitemap, Crawl-delay or unknown field ends that
# stacked run (rule 2a). What the lost line costs the crawler it names is said
# only for a crawler Bing's tester evaluates (bing_supported_profiles_v1():
# bingbot, adidxbot; matched as bing_agent_reading() does) that no
# later User-agent line names. Its profile's group selection decides it
# (robotstxtbing src/selection.h): bingbot falls to the `*` group when the file
# has one, which can change Bing's decision for it even when its own group held
# no rule; adidxbot has no `*` fallback, so it is left with no group and allowed
# everything. Any other crawler gets no such claim. On a body cut at max_bytes
# (`truncated`), a statement resting on
# what the lines read do not hold says the rest was not read, as
# prefix_rule_state_sentence() does. `second` is TRUE when a second mark
# follows on line 1; the misplaced_byte_order_mark row says what that line
# loses. Yandex is not named: its analyzer's served-file reading is under
# re-review. Bingbot and AdIdxBot obey misspelled field names and some lines
# with no colon (`crawlers`, of validation_groups(); ROBO-tteivedo), so line 1
# and the lines after it are read as the crawler line 1 names reads them, as
# Bingbot for `*`, and canonically for any other crawler; a line 1 that only
# they read (`misspelled`) says whose reading that is. Where Bing's parser
# refuses line 1 or the body at a limit, the message says so in place of what
# it cannot know. `moves`: more lines are read as Google and Bing without the
# mark (google_body_edit_moves(), #244); the message then says that, and
# neither what those lines do nor that no rule changes. `unseen`: a cut may hide
# such a line, so the latter is not said either.
byte_order_mark_message <- function(raw_lines, bing, crawlers, second,
                                    truncated = FALSE, moves = FALSE,
                                    unseen = FALSE, caution = FALSE) {
  first <- if (length(raw_lines) > 0L) raw_lines[[1L]][-(1:3)] else raw()
  line1 <- byte_order_mark_field(first)
  value <- line1$value
  reading <- if (identical(value, charToRaw("*"))) "bingbot" else
    bing_agent_reading(value)
  bare <- byte_order_mark_line(first, reading)
  only <- if (length(value) > 0L) bare$only
  after <- NULL
  if (second) {
    cost <- paste0(", where a second byte-order mark follows it; the ",
                   "misplaced_byte_order_mark row says what that line loses.")
  } else if (identical(bare$kind, "agent") && length(value) > 0L) {
    own <- crawlers[[reading]]
    lost <- byte_order_mark_agent_cost(raw_lines, if (is.null(own)) bing else
      own, value, moves || unseen)
    cost <- lost$text
    after <- c(
      if (!is.null(only)) {
        sprintf(" Of Bing's crawlers, only %s this line as `User-agent`.",
                only)
      },
      if (truncated && lost$open) {
        " The body was cut, and lines past the cut were not read."
      }
    )
  } else {
    cost <- byte_order_mark_other_cost(bare, line1, only)
  }
  paste(c(
    "A UTF-8 byte-order mark starts the file. Google's parser skips it, but ",
    "Bing Webmaster Tools' tester, given the mark as text, read it as part ",
    "of line 1", cost, after,
    if (moves) {
      paste0(
        " The mark also takes up three of the first 512,000 bytes, all that ",
        "is read as Google and Bing: without it, they read further down the ",
        "file, and what that changes is not stated."
      )
    },
    if (caution) paste0(" ", bing_bare_note) else
      " Save the file as UTF-8 without a byte-order mark."
  ), collapse = "")
}

# What the mark costs where line 1 without it (`bare`,
# byte_order_mark_line()) is no User-agent line of a crawler. `only`: the
# words for Bing's crawlers that alone read a misspelled one as User-agent,
# NULL for another line.
byte_order_mark_other_cost <- function(bare, line1, only) {
  kind <- bare$kind
  if (is.null(kind)) {
    paste0(". The package's Bing parser reached a limit, so what line 1 ",
           "would be to it without the mark is unknown.")
  } else if (identical(kind, "end") && length(line1$value) > 0L &&
               identical(line1$name, charToRaw("sitemap"))) {
    ", so for that tester the Sitemap line is lost."
  } else if (identical(kind, "rule")) {
    label <- if (bing_rule_directive(line1$name, "") == "allow") {
      "an Allow"
    } else {
      "a Disallow"
    }
    sprintf(paste0(
      "; line 1 holds %s line before any User-agent line, which applies ",
      "to no crawler with or without the mark (rule_without_user_agent), ",
      "but a User-agent or Sitemap line put there would be lost."
    ), label)
  } else if (!is.null(only)) {
    sprintf(paste0(
      "; even without the mark, this line would bind no crawler for that ",
      "tester: only %s it as `User-agent`, and it names %s, but a ",
      "User-agent or Sitemap line put there would be lost."
    ), only, if (bare$both) "neither" else "another crawler")
  } else {
    paste0("; even without the mark, that tester would read no crawler ",
           "name, rule or sitemap on line 1, but a User-agent or Sitemap ",
           "line put there would be lost.")
  }
}

# What the mark costs where line 1 without it is a User-agent line naming the
# crawler `value`: list(text, open), `open` when a rule, a `*` group or
# another line naming the crawler, past a cut, could change it. `moves`: more
# lines may be read without the mark, so a group with no rule may get one.
byte_order_mark_agent_cost <- function(raw_lines, bing, value, moves = FALSE) {
  lost <- ", so for that tester the User-agent line is lost"
  if (is.null(bing)) {
    return(list(text = paste0(
      lost, ". The package's Bing parser reached a limit, so its grouping is ",
      "unavailable."
    ), open = FALSE))
  }
  # The later User-agent lines Bing reads as naming a crawler, and their
  # values.
  later <- which(bing == "agent")
  later <- later[later > 1L]
  values <- lapply(raw_lines[later], function(b) byte_order_mark_field(b)$value)
  later <- later[lengths(values) > 0L]
  values <- values[lengths(values) > 0L]
  after <- byte_order_mark_next(bing, later)
  profile <- byte_order_mark_profile(value)
  elsewhere <- !is.null(profile) &&
    any(vapply(values, bing_profile_named, NA, profile))
  # The crawler, where Bing's tester evaluates it and no later line names it;
  # what it follows then changes.
  alone <- if (!elsewhere) profile
  star <- any(vapply(values, identical, NA, as.raw(0x2a)))
  text <- if (after == "rule") {
    paste0(": its group names no crawler and its rules apply to none",
           byte_order_mark_falls(alone, star), ".")
  } else if (after == "agent") {
    paste0(": its group names only the crawlers of the User-agent lines ",
           "after it", byte_order_mark_falls(alone, star), ".")
  } else if (!is.null(alone) && (!moves || (alone$fallback && star))) {
    byte_order_mark_no_rule(alone, star)
  } else if (moves ||
               (is.null(profile) && !identical(value, as.raw(0x2a)))) {
    # A crawler Bing's tester does not evaluate: no claim about it.
    ", but its group holds no rule there."
  } else {
    ", but its group holds no rule there, so no rule changes."
  }
  list(text = paste0(lost, text),
       open = after == "cut" || !is.null(alone))
}

# The Bing profile (bing_supported_profiles_v1()) that a User-agent value
# names, with `fallback`, whether it falls to the `*` group, and `shown`, the
# crawler as a message names it; NULL for `*` and for any crawler Bing's
# tester does not evaluate.
byte_order_mark_profile <- function(value) {
  profiles <- bing_supported_profiles_v1()
  for (k in seq_len(nrow(profiles))) {
    profile <- as.list(profiles[k, ])
    if (bing_profile_named(value, profile)) {
      profile$fallback <- !profile$group_selection %in%
        star_ignoring_selection_modes_v1()
      # A suffixed value (`bingbot/2.0`) is named by the profile's token.
      token <- charToRaw(profile$accepted_token)
      same <- identical(ascii_lower_raw_v1(value), ascii_lower_raw_v1(token))
      profile$shown <- paste0(
        "`", validation_prefix_key_shown(if (same) value else token), "`"
      )
      return(profile)
    }
  }
  NULL
}

# Whether a User-agent value names a Bing profile, matched as the backend
# matches it (bing_agent_reading()).
bing_profile_named <- function(value, profile) {
  bing_agent_reading(value) == profile$accepted_token
}

# What the crawler `alone` (byte_order_mark_profile(), or NULL) follows once
# line 1 no longer names it. `star`: the file has a `*` group.
byte_order_mark_falls <- function(alone, star) {
  if (is.null(alone)) {
    ""
  } else if (!alone$fallback) {
    sprintf(paste0(", and %s takes no group's rules (Bing gives it no ",
                   "`*` fallback), so it is allowed everything"), alone$shown)
  } else if (star) {
    sprintf(", and %s now falls to the `*` group", alone$shown)
  } else {
    ""
  }
}

# byte_order_mark_falls() where the lost group held no rule.
byte_order_mark_no_rule <- function(alone, star) {
  if (!alone$fallback) {
    sprintf(paste0(", but its group holds no rule there and Bing gives ",
                   "%s no `*` fallback, so it stays allowed everything ",
                   "and no rule changes."), alone$shown)
  } else if (star) {
    sprintf(paste0(": its group holds no rule there, but %s now falls ",
                   "to the `*` group."), alone$shown)
  } else {
    sprintf(paste0(", but its group holds no rule there and the file ",
                   "has no `*` group, so %s stays allowed everything and ",
                   "no rule changes."), alone$shown)
  }
}

# What Bing reads next in the group line 1 started, from its line kinds
# `bing` and `later`, the later User-agent lines with a value: "rule", a rule
# first; "agent", a User-agent line that stacks into the group; "none", one
# after an end line, which starts a group of its own; "cut", none of these
# before the last line read.
byte_order_mark_next <- function(bing, later) {
  rules <- which(bing == "rule")
  stop_at <- min(c(rules[rules > 1L], later, Inf))
  if (!is.finite(stop_at)) {
    "cut"
  } else if (bing[[stop_at]] == "rule") {
    "rule"
  } else if (any(bing[seq_len(stop_at - 1L)][-1L] == "end")) {
    "none"
  } else {
    "agent"
  }
}

# A line's name (lower-cased) and value, as Bing's lexer splits it: cut at
# `#`, name before the first colon, each trimmed of spaces and tabs. A line
# with no colon splits at its first space or tab, as Bing's own crawlers read
# the few such lines they obey (`User-agent Other`).
byte_order_mark_field <- function(b) {
  trim <- function(b) {
    keep <- which(!b %in% as.raw(c(0x20, 0x09)))
    if (length(keep) == 0L) raw() else b[keep[[1L]]:keep[[length(keep)]]]
  }
  b <- b[seq_len(match(as.raw(0x23), b, nomatch = length(b) + 1L) - 1L)]
  colon <- match(as.raw(0x3a), b)
  if (is.na(colon)) {
    b <- trim(b)
    colon <- match(TRUE, b %in% as.raw(c(0x20, 0x09)),
                   nomatch = length(b) + 1L)
  }
  list(name = ascii_lower_raw_v1(trim(b[seq_len(colon - 1L)])),
       value = trim(b[-seq_len(min(colon, length(b)))]))
}

# How Bing reads `first`, line 1 without its byte-order mark, parsed alone:
# `kind`, its bing_inventory_kinds() value to the crawler of `reading`, NULL
# where the parser refuses the line; `only`, where Bing's own crawlers alone
# read it as User-agent, a misspelled one, the words naming them, else NULL;
# and `both`, whether AdIdxBot reads it so.
byte_order_mark_line <- function(first, reading) {
  kinds <- lapply(c(canonical = "canonical", bingbot = "bingbot",
                    adidxbot = "adidxbot"), function(own) {
    native <- bing_parse_inventory(list(first), reading = own)[[1L]]
    bing_inventory_kinds(native, list(first))
  })
  agent <- vapply(kinds, identical, NA, "agent")
  list(
    # A rule only its crawlers obey binds none on line 1, whoever obeys it.
    kind = if (identical(kinds$bingbot, "rule")) "rule" else kinds[[reading]],
    only = if (agent[["bingbot"]] && !agent[["canonical"]]) {
      if (agent[["adidxbot"]]) "Bingbot and AdIdxBot read" else "Bingbot reads"
    },
    both = agent[["adidxbot"]]
  )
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
  if (identical(line[first:(first + 2L)], utf8_bom)) first else 0L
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

# Whether a URL that a crawler sends can match the rule `value` (canonical): it
# holds only bytes of a URL, and none of the findings on its value apply, a dot
# segment for one.
rule_value_sendable <- function(value) {
  grepl("^([]A-Za-z0-9._~!$&'()*+,;=:@/?[-]|%[0-9A-F]{2})+$", value,
        useBytes = TRUE) &&
    length(rule_value_diagnostics(value)) == 0L
}

rule_value_diagnostics <- function(value, written = charToRaw(value)) {
  bytes <- charToRaw(value)
  found <- list()
  if (!rule_value_leads(bytes)) {
    found[[length(found) + 1L]] <- list(
      code = "rule_missing_leading_slash",
      message = rule_missing_slash_message(bytes)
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
        unencoded, rule_unencoded_placeholder(written),
        leads = rule_value_leads(bytes)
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

# The paths a rule `value` lists, apart by white space (`/a/, /b/`, `/a/ /b/`;
# #267), each without a `,` or `;` at its start or end; none where it may hold
# something else, as a part that does not start with `/` or `*` shows
# (`/my folder/`).
rule_several_paths <- function(value) {
  parts <- strsplit(value, "[\t\v\f ]+", useBytes = TRUE)[[1L]]
  parts <- sub("^[,;]+", "", parts, useBytes = TRUE)
  parts <- sub("[,;]+$", "", parts, useBytes = TRUE)
  parts <- unique(parts[nzchar(parts)])
  lists <- length(parts) > 1L && all(grepl("^[/*]", parts, useBytes = TRUE))
  if (lists) parts else character()
}

# Whether a `,` or `;` in the rule `value` may as well be part of a path: one
# before a `/` with no space between (`/a,/b /c`), or one in a query.
rule_paths_unclear <- function(value) {
  grepl("[,;]/|[?][^\t\v\f ]*[,;]", value, useBytes = TRUE)
}

# The rule_inner_whitespace message of a rule that lists `paths`: one line for
# each, where the file has room for them (`fits`). The lines are written out
# where each path is one a crawler can send and not the whole site, which a slip
# of a space can name (`/ /b/`), and where it is `clear` how to split the value.
rule_several_paths_message <- function(type, paths, clear, fits) {
  key <- if (type == "allow") "Allow: " else "Disallow: "
  whole <- grepl("^[/*]+[$]?$", paths, useBytes = TRUE)
  lines <- if (clear && !any(whole) &&
                 all(vapply(paths, rule_value_sendable, NA))) {
    paste0(" in its place: ", several_shown(paste0(key, paths)))
  } else {
    " you mean"
  }
  paste0(
    "One rule holds one path. This one lists several, apart by white space, ",
    "so it matches no URL that crawlers send.",
    if (fits) sprintf(" Write one line for each path%s.", lines)
  )
}

# `x` in backticks, all of it up to a limit no list of paths comes near.
several_shown <- function(x, cap = 25L) {
  joined_and(sprintf("`%s`", x[seq_len(min(cap, length(x)))]),
             max(0L, length(x) - cap))
}

# The rule_missing_leading_slash message, naming an invisible character the
# value starts with.
rule_missing_slash_message <- function(bytes) {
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
  message
}

# What the rule_missing_leading_slash message adds for a `value` that reads as a
# path without its first `/`: the path to write, as a guess, or NULL (#216).
# Such a value holds a `/` (`private/`) or ends like a page (`wp-login.php`),
# since one bare word can as well be a crawler's name or a number. It is not
# one whose first part looks like a host (`example.com/private/`, an IP
# address), nor a crawler with its version (`Foo/1.1`, `FooBot-Image/2`; but
# `docs/1.2/a` goes on after the number, so it is a path). It holds only bytes
# of a plain path: no space, and no colon, which other fields and hosts with a
# port have, and no non-ASCII byte in the value as `written`. With its `/` it
# must be a rule that can match a URL.
rule_missing_slash_advice <- function(value, written) {
  path <- sub("[?].*$", "", sub("[$]$", "", value, useBytes = TRUE),
              useBytes = TRUE)
  first <- sub("/.*$", "", path, useBytes = TRUE)
  page <- "[.](php[0-9]?|phtml|[sx]?html?|aspx?|jspx?|cfm|cgi|xml|txt|pdf)[*]?$"
  is_page <- function(x) {
    grepl(page, x, ignore.case = TRUE, useBytes = TRUE)
  }
  plain <- nchar(value, "bytes") <= 200L &&
    grepl("^[A-Za-z0-9_~-][]A-Za-z0-9._~!$&()+;=@%*?/[-]*$", value,
          useBytes = TRUE)
  host <- grepl(".", first, fixed = TRUE, useBytes = TRUE) && !is_page(first)
  other <- grepl(paste0("//|^[^/]+/[0-9]+([.][0-9]+)+[^/.]*$|",
                        "^[^/]*(bot|crawler|spider)([_-][^/]*)?/[0-9]"),
                 path, ignore.case = TRUE, useBytes = TRUE)
  if (!plain || host || other || any(written >= as.raw(0x80)) ||
        !rule_value_sendable(paste0("/", value)) ||
        !(grepl("/", path, fixed = TRUE, useBytes = TRUE) || is_page(path))) {
    return(NULL)
  }
  sprintf(paste0(" If you meant the path '/%s', write that; the rule then ",
                 "starts to apply."), value)
}

# The value rows that say which URLs a rule matches, and what an Allow whose
# path ends in an `index.htm` page adds to them. Google's matcher tries such an
# Allow again as its folder with a `$` (RobotsMatcher::HandleAllow(),
# src/robots.cc), whatever follows `index.htm` (#135), and so does Bing's for
# the crawlers `bing` (index_allow_bing()), which is read only where there is
# such a folder. "" for another rule, or where the folder holds something no URL
# does.
rule_index_allow_codes <- c("rule_inner_whitespace", "rule_control_character",
                            "rule_unencoded_character")
rule_index_allow_note <- function(type, value, bing = character()) {
  folder <- sub("[^/]*$", "", value, useBytes = TRUE)
  if (type != "allow" ||
        !startsWith(substring(value, nchar(folder, "bytes") + 1L),
                    "index.htm") ||
        !grepl("^(/([A-Za-z0-9._~!&'()+,;=:@*-]|%[0-9A-F]{2})*)+$", folder,
               useBytes = TRUE)) {
    return("")
  }
  sprintf(paste0(" %s an Allow of an 'index.htm' page as one of its folder, ",
                 "so it still applies to '%s'."),
          if (length(bing) == 0L) "Google's matcher also takes" else {
            sprintf("Google's matcher and, for %s, the package's %s also take",
                    joined_and(bing, 0L), "Bing matcher")
          }, query_parameter_cap(folder, 40L))
}

# Which Bing crawlers open the literal folder by this very line.
index_allow_bing <- function(views, line, folder) {
  if (grepl("[*%]", folder, useBytes = TRUE)) return(character())
  tokens <- names(bing_crawler_labels)
  tries <- vapply(tokens, function(token) {
    identical(views(token)$index_folder[[line]], folder)
  }, NA)
  unname(bing_crawler_labels[tries])
}

# What the row of an empty Disallow adds where the file has a Disallow that
# Yandex's matcher ranks no higher than an empty one: it counts neither a `*`
# nor a final `$`, and an empty value wins over one character (#135). Which
# crawler follows both is not worked out, as that takes Yandex's own reading of
# the names. A full block has a row of its own (empty_disallow_with_full_block).
# Other spellings of one (`*$`, `*/*`) keep this note beside that row, which
# says nothing where an Allow of every path stands beside them.
yandex_empty_wins_note <- function(rules) {
  counted <- nchar(gsub("[*]|[$]$", "", rules$value, useBytes = TRUE), "bytes")
  short <- rules$type == "disallow" & !rules$empty & counted <= 1L &
    rules$key != "disallow /" & substr(rules$value, 1L, 1L) %in% c("/", "*")
  if (!any(short)) {
    return("")
  }
  paste0(" In the package's Yandex matcher, an empty Disallow wins over a ",
         "matching Disallow with at most one character besides `*` and a ",
         "final `$`, for a crawler that follows both.")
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
# Where the value cannot match a path at all (`leads` is FALSE), its own row
# says so, and this one says nothing of matching (#135).
rule_unencoded_character_message <- function(unencoded, placeholder = NULL,
                                             leads = TRUE) {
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
             "placeholder",
             if (leads) ", so the rule matches no filled-in value", ".")
    },
    " RFC 3986 bars ", if (one) "this character" else "these characters",
    " from a URI, so a client that encodes one sends its %XX escape",
    if (leads) {
      paste0(", which this rule does not match: the package's Google, Bing ",
             "and Yandex matchers compare the rule as written, so it matches ",
             "only a URL that carries the raw character")
    },
    "."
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
# value (google_body_raw()) with the trailing blanks the parser trims removed
# (StripWhitespaceSlowly() and AsciiIsSpace(), src/robots.cc), so a final
# `%` stays final. Leading blanks are kept: no `%` check reads them, as a
# context starts at its `%` and a placeholder at its own. google_body_raw()'s
# `buffer_cut` attribute is kept: TRUE when the value ends at the line
# buffer, not when a `#` cut it first (ROBO-jdnluzbb).
rule_written_value <- function(line_bytes, first_line, missing_colon) {
  bytes <- google_body_raw(line_bytes, first_line, missing_colon)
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
  # origin. Marked as the UTF-8 it is, so that no session reads it otherwise.
  split <- url_split_rfc3986_v1(url)
  origin <- destination_origin(string_with_mark_v1(c(
    split$scheme, charToRaw("//"), split$authority, charToRaw("/")
  ), "UTF-8"))
  if (is.na(origin)) {
    return(NULL)
  }
  path <- rule_full_url_path(split$path, length(split$query) == 0L)
  pattern <- c(path$path, split$query)
  wide <- any(as.integer(pattern) >= 0x80L)
  # The ASCII bytes a WHATWG URL parser percent-encodes in the path, and in
  # the query (space, `#` and `?` cannot reach here as path bytes).
  path_set <- charToRaw("\"<>^`{}")
  query_set <- charToRaw("\"'<>")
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

# The `%` at each of the places `first` in `bytes`, with the two bytes after
# it, quoted: ten at most, then a count.
rule_percent_listed <- function(bytes, first, cap = 10L) {
  k <- length(first)
  items <- vapply(first[seq_len(min(k, cap))], function(p) {
    ctx <- as.integer(bytes[p:min(p + 2L, length(bytes))])
    shown <- ifelse(ctx < 0x20L | ctx >= 0x7fL | ctx == 0x27L,
                    sprintf("\\x%02X", ctx),
                    rawToChar(as.raw(ctx), multiple = TRUE))
    paste0("'", paste(shown, collapse = ""), "'")
  }, "")
  listed <- toString(items)
  if (k > cap) {
    listed <- sprintf("%s, and %d more", listed, k - cap)
  }
  listed
}

# rule_invalid_percent_escape_message() for a value that matches no path.
rule_percent_no_path_message <- function(listed, open, placeholder) {
  paste0(
    "Pattern holds ", listed, ": ",
    if (open) {
      "'%' cut short by a '*' or by the pattern's end."
    } else {
      "'%' that starts no two-hex-digit escape."
    },
    if (!is.null(placeholder)) {
      paste0(" '", placeholder, "' looks like an unfilled template ",
             "placeholder.")
    },
    " Write '%25' for a literal '%'."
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
  listed <- rule_percent_listed(bytes, first)
  placeholder <- rule_written_placeholder(bytes)
  blanks <- as.raw(c(0x20, 0x09, 0x0b, 0x0c))
  if (!rule_value_leads(bytes[!bytes %in% blanks])) {
    # The value matches no path: its own row says so (#135).
    return(rule_percent_no_path_message(listed, open, placeholder))
  }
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
# parser reads (google_body_raw(), less a character the line buffer splits)
# holds the bad bytes; NA for any other line. Google's parser percent-encodes
# every byte over 0x7F (MaybeEscapePattern(), src/robots.cc), so its matcher
# matches the escaped URL. The package's Bing and Yandex matchers compare the
# rule's raw bytes, which an escaped URL never holds, and its RFC 9309 matcher
# skips the line (its default `encoding` reading). Which character was meant
# is unknown, so none is named. The value shown is the canonical one, ASCII,
# elided past 64 bytes (query_parameter_cap()).
invalid_utf8_rule_messages <- function(lines, raw_lines, parsed, rules,
                                       bare = FALSE) {
  out <- rep(NA_character_, length(lines))
  at <- match(lines, rules$line)
  for (k in which(!is.na(at))) {
    line <- lines[[k]]
    value <- rules$value[[at[[k]]]]
    if (!substr(value, 1L, 1L) %in% c("/", "*")) {
      next
    }
    raw <- google_body_raw(raw_lines[[line]], line == 1L,
                           parsed$missing_colon[[match(line, parsed$line)]])
    if (isTRUE(attr(raw, "buffer_cut")) &&
          utf8_cut_splits(raw_lines[[line]])) {
      raw <- utf8_drop_cut_tail(raw)
    }
    if (validation_utf8_line(raw)) {
      next
    }
    note <- rule_edit_note(bare, rules$type[[at[[k]]]], value)
    out[[k]] <- sprintf(paste0(
      "Line bytes are not well-formed UTF-8. Google's matcher reads this %s ",
      "value as '%s' and matches URLs written that way; the package's Bing ",
      "and Yandex matchers, which compare the raw bytes, and its RFC 9309 ",
      "matcher, which skips the line, do not. ",
      if (!is.null(note)) note else paste(
        "Save the file as UTF-8 and write the path's non-ASCII characters as",
        "the percent-escapes your URLs use."
      )
    ), if (rules$type[[at[[k]]]] == "allow") "Allow" else "Disallow",
    query_parameter_render(query_parameter_cap(value, 64L)))
  }
  out
}

# Whether the line buffer's cut (google_body_raw() sets "buffer_cut") falls
# inside a character: the byte after the 16,663 kept is a UTF-8
# continuation byte. A lone lead byte before the cut, followed by ASCII, is a
# bad byte of the value, not a split character. Only for a line after line 1
# (a rule in a group never is line 1), so no byte-order mark is skipped.
utf8_cut_splits <- function(line_bytes) {
  after <- as.integer(line_bytes[[google_body_line_bytes + 1L]])
  after >= 0x80L && after <= 0xBFL
}

# The lower-case percent-escapes of an Allow or Disallow line's value, as the
# parser keeps it, read from the raw line bytes (ROBO-kormmfyg). The parser
# upper-cases the escapes it keeps (MaybeEscapePattern, src/robots.cc), so the
# canonical value cannot show the case. A `%` followed by two hex digits is an
# escape; one with a digit in a-f is lower-case. Returns the distinct escapes
# as written, or character(0).
rule_lowercase_escapes <- function(line_bytes, first_line, missing_colon) {
  if (!any(line_bytes == as.raw(0x25))) {
    return(character())
  }
  value <- google_body_raw(line_bytes, first_line, missing_colon)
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

# By line, whether the line and its `twin` (rule_lowercase_escape_twins()) are
# one rule to Bing: each of `readers` (`views`) that reads one of them in a
# group reads both there, as the same pattern, and one of them does. Bing's
# matcher keeps a raw byte and its escape apart, so `/\u044f%2b` is not
# `/%D1%8F%2B` there (#286). TRUE where there is no twin.
rule_escape_twin_on_bing <- function(twin, views, readers) {
  out <- rep(TRUE, length(twin))
  lines <- which(!is.na(twin))
  if (length(lines) == 0L) {
    return(out)
  }
  one <- logical(length(lines))
  apart <- one
  for (reader in readers) {
    held <- views(reader)$native$rules
    # NA for a line that is no rule to it, or one in no group.
    grouped <- replace(held$line, is.na(held$group_id), NA_integer_)
    a <- match(lines, grouped)
    b <- match(twin[lines], grouped)
    both <- which(!is.na(a) & !is.na(b))
    spelled <- function(at) bing_rule_spellings(held$value_raw[at[both]])
    same <- logical(length(lines))
    same[both] <- held$group_id[a[both]] == held$group_id[b[both]] &
      spelled(a) == spelled(b)
    one <- one | same
    apart <- apart | (!same & !(is.na(a) & is.na(b)))
  }
  out[lines] <- one & !apart
  out
}

# The info row of a lower-case-escape line whose upper-case twin is `twin`
# (ROBO-nvzzjubl): Google and Bing upper-case the escape, so the line repeats
# the twin there and a URL written with the escape matches neither; the
# package's Yandex matcher compares the pattern as written but upper-cases
# the URL's escapes, so there the line matches no URL (robotstxtyandex 0.3.0,
# Y7; ROBO-kormmfyg). Without `bing` (rule_escape_twin_on_bing()), only Google
# is said to have one rule in both lines.
rule_lowercase_escape_twin_message <- function(escapes, twin, bing = TRUE) {
  cap <- 10L
  k <- length(escapes)
  listed <- toString(sprintf("'%s'", escapes[seq_len(min(k, cap))]))
  if (k > cap) {
    listed <- sprintf("%s, and %d more", listed, k - cap)
  }
  one <- k == 1L
  if (!bing) {
    return(sprintf(
      paste0(
        "Line %d has this rule with the %s in upper case. Google and Bing ",
        "upper-case the %s %s in a pattern, so a URL written with %s matches ",
        "neither line. To Google, this line is the same rule as line %d, but ",
        "not to all of Bing's crawlers. ",
        "The package's Yandex matcher compares the pattern as written but ",
        "upper-cases the escapes in the URL, so there this line matches no URL."
      ),
      twin, if (one) "escape" else "escapes", if (one) "escape" else "escapes",
      listed, if (one) listed else "these lower-case escapes", twin
    ))
  }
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
  offsets <- utf8_point_offsets(points)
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
    found[[length(found) + 1L]] <- list(
      code = "rule_invisible_character",
      message = rule_invisible_message(points[invisible], offsets[invisible])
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

# The rule_invisible_character message for a value's invisible code points
# and the bytes they start at.
rule_invisible_message <- function(points, offsets) {
  distinct <- sort(unique(points))
  first <- offsets[match(distinct, points)]
  items <- sprintf("U+%04X first at byte %d", distinct, first)
  words <- if (length(items) == 1L) {
    c("Pattern holds an invisible or formatting character: ", "It may",
      "it is", "it", "it")
  } else {
    c("Pattern holds invisible or formatting characters: ", "They may",
      "they are", "them", "them")
  }
  paste0(
    words[[1L]], unicode_advisory_list(items), ". ", words[[2L]],
    " be meant, but ", words[[3L]], " easy to paste unseen, and the ",
    "matcher compares ", words[[4L]], " byte for byte, so a URL without ",
    words[[5L]], " may not match. ", validation_unicode_advisory_tail
  )
}

validation_unicode_advisory_tail <- paste0(
  "Valid UTF-8 can neither prove nor disprove corruption; this advisory ",
  "changes no match."
)

# The warning for an Allow or Disallow value (`value`, its raw bytes from
# google_body_raw(); `type`, "allow" or "disallow") whose last characters,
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
  run <- trailing_invisible_run(points)
  if (length(run) == 0L) {
    return(NULL)
  }
  offsets <- utf8_point_offsets(points)
  list(
    code = "rule_trailing_invisible_character",
    from = offsets[[run[[1L]]]],
    message = rule_trailing_invisible_message(points, offsets, run, type)
  )
}

# The byte each of a text's code points starts at, counted from 1.
utf8_point_offsets <- function(points) {
  widths <- 1L + (points >= 0x80) + (points >= 0x800) + (points >= 0x10000)
  cumsum(c(1L, widths))[seq_along(points)]
}

# The positions of the invisible, space and separator characters that end
# `points`, before a final `$`; none when it ends in another character.
trailing_invisible_run <- function(points) {
  end <- length(points)
  if (points[[end]] == 0x24L) {
    end <- end - 1L
  }
  start <- end
  while (start >= 1L && points[[start]] %in% validation_trailing_class_points) {
    start <- start - 1L
  }
  start + seq_len(end - start)
}

# The rule_trailing_invisible_character message for the characters at `run`.
rule_trailing_invisible_message <- function(points, offsets, run, type) {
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
    intToUtf8(points[seq_len(run[[1L]] - 1L)])
  )))
  one <- length(run) == 1L
  label <- if (type == "allow") "Allow" else "Disallow"
  paste0(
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

# The class's line and paragraph separators, its only Zl and Zp points in
# Unicode 17.0.0: of the "space" kind, but named as separators.
validation_separator_points <- c(0x2028, 0x2029)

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

# The User-agent values of `agent_rows` (rows of Google's parse) as the
# parser kept them, for lookalike_note(). Where the value itself reaches
# the 16,663-byte line buffer (google_body_raw() says so: not when a `#`,
# a NUL or trailing blanks end it first), the buffer can split its last
# character, and that tail is dropped so the cut alone does not make the
# value invalid UTF-8.
lookalike_agent_values <- function(agent_rows, agent_bytes, raw_lines) {
  values <- as.character(agent_rows$value)
  for (k in which(lengths(agent_bytes) > 0L & agent_rows$line_too_long)) {
    line <- agent_rows$line[[k]]
    raw <- google_body_raw(raw_lines[[line]], line == 1L,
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
             line_bytes[[skip + 1L]] == utf8_bom[[skip + 1L]]) {
      skip <- skip + 1L
    }
  }
  at <- skip + google_body_line_bytes + seq_len(need - dropped)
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
  first <- hit[!duplicated(points[hit])]
  row <- at[first]
  spelled_points <- as.list(points)
  spelled_points[hit] <- lapply(table$ascii[at[hit]], utf8ToInt)
  spelled <- intToUtf8(unlist(spelled_points, use.names = FALSE))
  shown <- render_validation_line(charToRaw(spelled))
  # A code point held more than once is named once, at its first byte
  # ("first at byte N", ROBO-tduiyzhi); "it" and "them" count the code
  # points named, not their occurrences (ROBO-jsecjjyo).
  repeated <- points[first] %in% points[hit][duplicated(points[hit])]
  named <- validation_code_point_names(points[first], table$name[row],
                                       utf8_point_offsets(points)[first],
                                       repeated)
  invisible <- !nzchar(table$ascii[row])
  space <- table$kind[row] == "space"
  held <- lookalike_held(points[first], named, table$ascii[row], invisible,
                         space)
  list(sentence = sprintf("The %s holds %s; %s the %s is '%s'", noun, held,
                          lookalike_spelling(spelled, invisible, space), noun,
                          shown),
       spelled = spelled,
       unseen = any(table$kind[row] %in% c("space", "invisible")))
}

# What lookalike_note() says a text holds: each look-alike of `points`, by
# its name (`named`) and what it is.
lookalike_held <- function(points, named, ascii, invisible, space) {
  # A space is spelled as an ASCII space; the no-break ones and the line and
  # paragraph separators are named so.
  what <- sprintf("looks like '%s'", ascii)
  what[invisible] <- "invisible"
  what[space] <- "a space character"
  what[space & points %in% c(0x00A0, 0x2007, 0x202F)] <- "a no-break space"
  separator <- space & points %in% validation_separator_points
  what[separator] <- "a line or paragraph separator"
  if (length(points) == 1L) {
    return(paste0(named, ", which ", if (space) paste("is", what) else
      if (invisible) "is invisible" else what))
  }
  classes <- c(if (!all(invisible | space)) "look like ASCII",
               if (any(invisible)) "are invisible",
               if (any(space & !separator)) "are non-ASCII spaces",
               if (any(separator)) "are line or paragraph separators")
  paste0("characters that ", joined_or(classes), ": ",
         unicode_advisory_list(paste0(named, " (", what, ")")))
}

# How lookalike_note() made the spelling it quotes. Other non-ASCII
# characters are kept as written, and the words say whether a look-alike was
# replaced, dropped, or both.
lookalike_spelling <- function(spelled, invisible, space) {
  one <- length(invisible) == 1L
  if (all(invisible)) {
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
  type <- validation_key_type(intToUtf8(key), cache)
  labels <- c("user-agent" = "User-agent", allow = "Allow",
              disallow = "Disallow", sitemap = "Sitemap")
  if (!type %in% names(labels)) {
    return(NULL)
  }
  list(type = type, label = labels[[type]], count = count)
}

# The directive Google's parser reads an ASCII key as, "" for none, kept in
# `cache` (validation_hidden_key()).
validation_key_type <- function(key, cache) {
  cached <- nchar(key, "bytes") <= validation_key_cache_bytes
  type <- if (cached) cache[[key]]
  if (is.null(type)) {
    parsed <- robotstxtr_validation_parse_(charToRaw(paste0(key, ": x\n")))
    type <- if (isTRUE(parsed$has_directive[[1L]])) parsed$type[[1L]] else ""
    if (cached) {
      assign(key, type, envir = cache)
    }
  }
  type
}

# "a", "a or b", "a, b or c".
joined_or <- function(items) {
  n <- length(items)
  if (n <= 1L) {
    return(paste(items, collapse = ""))
  }
  paste0(toString(items[-n]), " or ", items[[n]])
}

# How the matcher of the backend that evaluates the crawler `token`, in ASCII
# lower case, compares a User-agent value. A value holding a look-alike holds
# a byte over 0x7F, so it is no prefix of `YandexBot/3.0` and none of the names
# listed for `YandexAdditionalBot` either.
lookalike_core_says <- function(token) {
  if (token %in% yandex_tokens("prefix_else_wildcard")) {
    paste0("takes a group only when its value, as written, is a prefix ",
           "of `YandexBot/3.0`")
  } else if (token %in% yandex_tokens("ranked_names_only")) {
    "takes a group only when its value, as written, is a name it lists"
  } else {
    "compares the whole value as written"
  }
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
  out[found] <- vapply(notes[found], function(note) {
    folded <- ascii_lower(note$spelled)
    named <- if (!note$unseen) {
      names(engines)[vapply(engines, function(accepted) {
        folded %in% accepted
      }, logical(1L))]
    }
    how <- lookalike_core_says(folded)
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
# One value, one rurl call, and a second where its scheme stands there twice:
# the validator checks a document's values with sitemap_value_diagnostics(),
# and this is its fallback and the tests' oracle (ROBO-qjynmmzw).
# `robots` is sitemap_robots_site() of the robots.txt URL.
sitemap_value_diagnostic <- function(value, robots = NULL) {
  pre <- sitemap_value_precheck(value)
  if (is.null(pre$scheme)) {
    return(pre$found)
  }
  parsed <- catch_error(
    rurl::safe_parse_url(value, host_encoding = "idna",
                         url_standard = "whatwg"),
    function(e) NULL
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
  cols <- catch_error(sitemap_parse_batch(uniq), function(e) NULL)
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
      twice <- sitemap_scheme_twice_finding(values[[k]])
      if (!is.null(twice)) {
        return(twice)
      }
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

# The finding for a value that starts with its scheme twice, as in
# `https://https://example.com/s.xml`, also where the second one has lost its
# colon: its host is then read as `https`. NULL for any other value, and where
# the address without the first scheme is itself invalid or on an internal host.
sitemap_scheme_twice_finding <- function(value) {
  start <- regmatches(value, regexec("^(https?://)(https?):?//", value,
                                     ignore.case = TRUE, perl = TRUE,
                                     useBytes = TRUE))[[1L]]
  if (length(start) == 0L) {
    return(NULL)
  }
  rest <- charToRaw(value)[-seq_len(nchar(start[[1L]], type = "bytes"))]
  meant <- rawToChar(c(charToRaw(paste0(start[[3L]], "://")), rest))
  Encoding(meant) <- Encoding(value)
  if (!sitemap_is_public_url(meant)) {
    return(NULL)
  }
  list(
    code = "sitemap_internal_host",
    message = paste0(
      "Sitemap URL starts with its scheme twice ('", start[[1L]], "'), so '",
      ascii_lower(start[[3L]]), "' is read as its host. ",
      # An address is shown whole or not at all.
      if (grepl("^[!-~]{1,200}$", meant, perl = TRUE, useBytes = TRUE)) {
        sprintf("It was probably meant to be '%s'.", meant)
      } else {
        sprintf("It probably has to start with '%s://' alone.", start[[3L]])
      }
    )
  )
}

# Whether a value is a valid Sitemap URL whose host has no internal form, by
# the same checks as the value of a Sitemap line.
sitemap_is_public_url <- function(value) {
  scheme <- sitemap_value_precheck(value)$scheme
  if (is.null(scheme)) {
    return(FALSE)
  }
  parsed <- catch_error(
    rurl::safe_parse_url(value, host_encoding = "idna",
                         url_standard = "whatwg"),
    function(e) NULL
  )
  if (!is.null(sitemap_parse_verdict(scheme, parsed$scheme, parsed$host))) {
    return(FALSE)
  }
  host <- sitemap_folded_hosts(value, parsed$host)
  !is.na(host) && is.na(sitemap_internal_host_form(host))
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
  bytes <- charToRaw(value)
  token <- sitemap_scheme_token(value, bytes)
  if (is.null(token)) {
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
  colon <- length(token) + 1L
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

# The bytes before the ':' that ends a Sitemap value's scheme, or NULL for a
# value without one.
sitemap_scheme_token <- function(value, bytes) {
  if (!grepl("^[A-Za-z][A-Za-z0-9+.-]*:", value, useBytes = TRUE)) {
    return(NULL)
  }
  colon <- match(charToRaw(":"), bytes)
  token <- bytes[seq_len(colon - 1L)]
  # A host and port without a scheme ("x.com:8080/s.xml",
  # "localhost:8080/s.xml"): the token before ':' holds a '.' or a digit
  # follows the ':'. No scheme the check allows has either.
  port_follows <- length(bytes) > colon &&
    bytes[[colon + 1L]] %in% charToRaw("0123456789")
  if (charToRaw(".") %in% token || port_follows) NULL else token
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
                                          state = NULL, bare = FALSE) {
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
    message <- paste(message, prefix_key_training_note(key, bare))
  }
  message
}

prefix_key_training_note <- function(key, bare = FALSE) {
  paste0(
    "No crawler operator documents a `", key, "` directive. ",
    "For an AI-training opt-out, use a separate ",
    "`User-agent: __usage_ai-training` group, not stacked under another ",
    "User-agent line.",
    if (isTRUE(bare)) paste0(" ", bing_bare_note)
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
# part groups for another reader (engine_joins(), from `views`), and
# bing_change_note() where Bing's parser refuses the file.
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
  same <- prefix_rules_same(line, type, rules$value[owner], by_rule$class)
  cover <- same$cover
  allow <- same$allow

  agents <- groups$agents
  label <- ifelse(agents$global, "*", agents$crawler)
  class <- attr(expand, "class_of")[ifelse(agents$global, "*", agents$key)]
  class[agents$misnamed] <- NA_integer_
  # Group ids count up from 1, so a group is found by position.
  in_group <- split(seq_len(nrow(agents)), agents$group)
  alone <- prefix_rules_alone(groups, length(is_prefix), bing)
  obeyed <- function(at, type) {
    names(alone)[vapply(alone, function(own) own[[type]][[at]], NA)]
  }
  note_of <- prefix_rule_noter(groups, views, which(is_prefix))
  # One group's rules follow each other, so the last names often serve again.
  named <- NULL
  own <- which(type == "prefix")
  for (rows in split(own, owner[own])) {
    at <- line[[rows[[1L]]]]
    left <- rows[is.na(cover[rows])]
    free <- left[is.na(allow[left])]
    note <- note_of(at, length(free) > 0L)
    if (length(left) == 0L) {
      out[[at]] <- list(code = "accepted_directive_prefix_redundant",
                        severity = "info", by = sort(unique(cover[rows])),
                        note = note, obeyed = obeyed(at, "disallow"))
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
    out[[at]] <- prefix_rule_unmet_effect(
      length(free) > 0L, crawlers, allow[meant], same$allows[meant], note,
      function() obeyed(at, "allow")
    )
  }
  out
}

# For each rule a crawler follows, by its line, type and value and the
# crawler's `class`: the lines that give the crawler the same rule. `cover`: a
# real Disallow, or else an earlier prefix key; `allow`: the first Allow, of
# which there are `allows`.
prefix_rules_same <- function(line, type, value, class) {
  same <- paste(class, value, sep = "\n")
  same <- match(same, unique(same))
  # Rows are in file order, so the first of a type has its smallest line.
  first <- function(k) line[type == k][match(same, same[type == k])]
  earlier <- first("prefix")
  earlier[which(earlier >= line)] <- NA_integer_
  real <- first("disallow")
  list(cover = ifelse(is.na(real), earlier, real), allow = first("allow"),
       allows = tabulate(same[type == "allow"], max(same, 0L))[same])
}

# The effect of a line that some crawlers it names get from no other line:
# `live`, or canceled by the Allows on the lines `allow`, of which each
# crawler has `allows`.
prefix_rule_unmet_effect <- function(live, crawlers, allow, allows, note,
                                     obeyed) {
  list(
    code = if (live) {
      "accepted_directive_prefix_live"
    } else {
      "accepted_directive_prefix_canceled"
    },
    severity = "warning",
    names = crawlers,
    allow = min(allow),
    note = note,
    obeyed = if (!live) obeyed(),
    more = any(allows > 1L) || length(unique(allow)) > 1L
  )
}

# By crawler of `bing` and line (`n` of them), whether it applies the rule
# there and, of the rules it applies, no other Disallow (`disallow`) or no
# Allow (`allow`) is the same.
prefix_rules_alone <- function(groups, n, bing) {
  rules <- groups$rules
  by_line <- function(flag) {
    out <- logical(n)
    out[rules$line[flag]] <- TRUE
    out
  }
  is_allow <- rules$type == "allow"
  lapply(bing, function(read) {
    key <- paste(rules$value, read, sep = "\n")
    key[is.na(read)] <- NA_character_
    disallows <- key
    disallows[is_allow] <- NA_character_
    repeated <- duplicated(disallows) | duplicated(disallows, fromLast = TRUE)
    list(disallow = by_line(!is.na(key) & !repeated),
         allow = by_line(!is.na(key) & !key %in% key[is_allow]))
  })
}

# A function giving the `note` of prefix_rule_effects() for the prefix key on
# line `at` of `keys`, which some crawler has no identical Allow for (`live`)
# or none.
prefix_rule_noter <- function(groups, views, keys,
                              joining = prefix_rules_joining(groups, views,
                                                             keys)) {
  function(at, live) {
    if (isTRUE(groups$bing_bare)) return(bing_bare_note)
    if (live) return(NULL)
    bing_change_note(groups, if (!is.null(groups$bing_crawlers)) {
      bing_names_note
    } else if (joining[[at]]) {
      engine_groups_note
    })
  }
}

# The prefix key lines, of `keys`, whose advice would join or part groups for
# another reader.
prefix_rules_joining <- function(groups, views, keys) {
  sole <- keys %in% groups$rules$line[sole_rules(groups)]
  joining <- logical(max(keys, 0L))
  joining[keys[!sole]] <- engine_joins(groups, views, keys[!sole])
  joining[keys[sole]] <- engine_joins(groups, views, keys[sole], kept = TRUE)
  joining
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
# Google reads `Disallow /z` as a rule, and the package's Bing matcher does
# so for Bing's own crawlers only, so a live line's
# message asks for a line every reader takes as one (ROBO-gudcxwpk). The other
# two states keep "no rule", as Google reads it: engine_joins() has checked
# that advice, and an `Allow:` beside a line only Google reads could part
# groups for the RFC 9309 matcher.
# A value shortened or escaped for the message is not offered as text to
# write. A redundant or canceled line with a `note` gets no advice, only what
# Bingbot or AdIdxBot does with it (`obeyed`) and that note.
prefix_rule_effect_message <- function(key, value, effect, note = NULL,
                                       advise = TRUE) {
  shown <- validation_prefix_key_shown(charToRaw(value))
  what <- paste0("`", key, "` is not a standard directive: Google reads the ",
                 "line as `Disallow: ", shown, "`, other parsers may ignore ",
                 "it, and Bing and Yandex may read this line differently.")
  blocks <- paste0(
    if (whole_site_value(value)) {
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
  advice <- if (!advise) {
    prefix_rule_obeyed(effect)
  } else if (effect$code == "accepted_directive_prefix_live") {
    if (is.null(effect$note)) prefix_rule_live_advice(value, shown) else
      effect$note
  } else if (is.null(effect$note)) {
    paste("Delete the line. If that leaves its group with no rule, write an",
          "empty `Allow:` there, which keeps the next User-agent line out of",
          "the group.")
  } else {
    c(prefix_rule_obeyed(effect), effect$note)
  }
  paste(c(what, now, advice,
          if (!is.null(note)) {
            paste0(validation_prefix_key_sentence(note), ".")
          },
          prefix_key_training_note(key)), collapse = " ")
}

# The advice for a line Google blocks by now, meant or not.
prefix_rule_live_advice <- function(value, shown) {
  paste(
    "If you did not mean to block this, delete the line. If its group has no",
    "other line that starts with exactly `Allow:` or `Disallow:`, colon",
    "included, write an empty `Allow:` in its place, which keeps the next",
    "User-agent line out of the group. If you did, write",
    if (identical(shown, value)) {
      paste0("`Disallow: ", value, "`.")
    } else {
      "the same value after `Disallow:`."
    }
  )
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
# holds another Allow of the same value. `unread`: whether the line was left
# out of `tied` (the lines `skipped`, repeat_limit()).
prefix_rule_states <- function(groups, tied, n_lines, skipped = integer()) {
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
       tied_more = tied_more, unread = seq_len(n_lines) %in% skipped)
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
#   so another identical Allow is named in general terms. Where a bare
#   User-agent line follows a `*` group (`bare`), such a line can still keep
#   the group open for Bingbot, so only the tie is stated (#290).
# - Otherwise, on a body cut at max_bytes (`truncated`), Google applies it to
#   the crawlers its group names, as near_miss_sentence() names them (each
#   once in any case, five, then a count, backticks escaped, long names cut).
#   A line past the cut may tie it, so the sentence says the rest was not
#   read. Only Google's reading is stated: no AI reader is named.
prefix_rule_state_sentence <- function(line, i, states, neighbors,
                                       truncated = FALSE, big = FALSE,
                                       cap = 5L, bare = FALSE) {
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
    return(prefix_rule_tied_sentence(allow, states$tied_more[[line]], bare))
  }
  if (truncated && !states$unread[[line]]) {
    prefix_rule_applied_sentence(value, i, neighbors, cap)
  }
}

# prefix_rule_state_sentence() for a line that the Allow on line `allow` ties,
# with `more` identical Allows or not.
prefix_rule_tied_sentence <- function(allow, more, bare = FALSE) {
  if (isTRUE(bare)) {
    return(sprintf(
      "The Allow on line %d has the identical pattern and Allow wins ties.",
      allow
    ))
  }
  sprintf(
    paste0("It has no effect now: the Allow on line %d has the identical ",
           "pattern and Allow wins ties; removing %s would make it block."),
    allow,
    if (more) "that Allow and any other identical one" else "that Allow"
  )
}

# prefix_rule_state_sentence() for a line that applies on Google, on a cut
# body; NULL for a group naming no crawler.
prefix_rule_applied_sentence <- function(value, i, neighbors, cap) {
  named <- group_crawlers_above(neighbors, neighbors$group_of[[i]], i, cap)
  if (is.null(named)) {
    return(NULL)
  }
  sprintf(paste0("Google applies it as `Disallow: %s` to the crawlers of its ",
                 "group: %s. The body was cut, and lines past the cut were ",
                 "not read."),
          validation_prefix_key_shown(charToRaw(value)), named)
}

# The distinct crawlers a group names up to row `i` of the parse, counted
# from the group's first User-agent line, the first `cap` of them by name, or
# NULL when it names none: an empty User-agent value names none.
group_crawlers_above <- function(neighbors, group, i, cap) {
  first_row <- neighbors$first_row[[group]]
  base <- if (first_row > 1L) neighbors$first_count[[first_row - 1L]] else 0L
  distinct <- neighbors$first_count[[i]] - base
  if (distinct == 0L) {
    return(NULL)
  }
  joined_and(sprintf("`%s`", neighbors$first_label[
    base + seq_len(min(distinct, cap))
  ]), max(0L, distinct - cap))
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
    charToRaw(x)
  }
  lower <- fold(value)
  budget <- rep_len(as.integer(budget), length(targets))
  near <- vapply(seq_along(targets), function(i) {
    validation_near_distance(lower, fold(targets[[i]]), budget[[i]],
                             first_char)
  }, integer(1L))
  hit <- targets[!is.na(near) & near <= budget]
  if (length(hit) != 1L) {
    return(NULL)
  }
  hit
}

# The distance between a folded value and a folded target, NA when their
# lengths or, with `first_char`, their first bytes put it out of range.
validation_near_distance <- function(value, target, budget, first_char) {
  # A value whose length is out of range is not compared, so a long value
  # costs nothing.
  if (abs(length(value) - length(target)) > budget) {
    return(NA_integer_)
  }
  if (first_char && (length(value) == 0L || length(target) == 0L ||
                       value[[1L]] != target[[1L]])) {
    return(NA_integer_)
  }
  validation_osa_distance(value, target)
}

# The optimal-string-alignment distance between two raw vectors: insertions,
# deletions, substitutions and a swap of two adjacent bytes count 1 each. The
# bytes both start with and both end with cost nothing, so they are dropped
# first.
validation_osa_distance <- function(a, b) {
  skip <- shared_lead_length(a, b)
  a <- rev(a[seq_along(a) > skip])
  b <- rev(b[seq_along(b) > skip])
  skip <- shared_lead_length(a, b)
  validation_osa_table(a[seq_along(a) > skip], b[seq_along(b) > skip])
}

# validation_osa_distance() of what the shared ends leave, by the usual table
# of the distances between their first `i` and `j` bytes.
validation_osa_table <- function(a, b) {
  n <- length(a)
  m <- length(b)
  d <- matrix(0L, n + 1L, m + 1L)
  d[, 1L] <- 0:n
  d[1L, ] <- 0:m
  swapped <- function(i, j) {
    i > 1L && j > 1L && a[[i]] == b[[j - 1L]] && a[[i - 1L]] == b[[j]]
  }
  for (i in seq_len(n)) {
    for (j in seq_len(m)) {
      best <- min(d[i, j + 1L] + 1L, d[i + 1L, j] + 1L,
                  d[i, j] + (a[[i]] != b[[j]]))
      if (swapped(i, j)) {
        best <- min(best, d[i - 1L, j - 1L] + 1L)
      }
      d[i + 1L, j + 1L] <- best
    }
  }
  d[n + 1L, m + 1L]
}

# How many bytes two raw vectors both start with.
shared_lead_length <- function(a, b) {
  k <- min(length(a), length(b))
  match(FALSE, a[seq_len(k)] == b[seq_len(k)], k + 1L) - 1L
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
  if (is.null(lead)) {
    lead <- near_miss_lead(target, parsed$action[[i]])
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
  paste0(
    out, near_miss_agent_effect(i, parsed, neighbors, cap),
    if (truncated) {
      " The body was cut, and lines past the cut were not read."
    },
    others
  )
}

# The first clause of near_miss_sentence(): the directive a key resembles.
near_miss_lead <- function(target, action) {
  label <- c("user-agent" = "User-agent", allow = "Allow",
             disallow = "Disallow")[[target]]
  # A backtick is written as the escape printed values use for other
  # bytes, so it cannot end the code span.
  key <- gsub("`", "\\x60", render_validation_line(charToRaw(action)),
              fixed = TRUE)
  sprintf("The key `%s` resembles `%s`, but %s it as %s", key, label,
          if (identical(target, "user-agent")) {
            "Google does not read"
          } else {
            "no engine reads"
          }, label)
}

# What a User-agent near miss on row `i` does to the lines after it, on
# Google.
near_miss_agent_effect <- function(i, parsed, neighbors, cap) {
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
    return(if (count > 0L) {
      paste0(rules_after, "are in no group on Google, so Google applies none ",
             "of them.")
    })
  }
  named <- group_crawlers_above(neighbors, group, i, cap)
  if (count > 0L) {
    paste0(rules_after, "stay with the group above it on Google",
           if (!is.null(named)) paste0(", for ", named), ".")
  } else if (identical(parsed$type[[prev]], "user-agent") &&
               next_agent <= nrow(parsed)) {
    near_miss_run_effect(parsed$line[[next_agent]], neighbors, group, named)
  }
}

# near_miss_agent_effect() between User-agent lines: Google joins the next
# one, on line `agent_line`, to the group of the crawlers `named`.
near_miss_run_effect <- function(agent_line, neighbors, group, named) {
  paste0(
    " Google keeps the User-agent run across it, ",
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
# read as the parser reads it (google_body_raw(): cut at the first NUL and
# `#` and at the line buffer, so a key Google never reads is not found).
# Lines past Google's window are here too: the caller reports only those it
# reads.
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
directive_in_value_rows <- function(parsed, raw_lines) {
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
    google_body_raw(raw_lines[[line]], line == 1L, parsed$missing_colon[[i]],
                    start = TRUE)
  })
  found <- directive_in_value_find(values)
  hit <- which(!is.na(found$at))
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
  out <- directive_in_value_openings(found)
  a <- match(found$line, agents$line)
  known <- directive_in_value_lookups(found, a, groups, joined, big)
  no_star <- directive_in_value_no_star(has_global, global_read)
  for (k in which(!is.na(a))) {
    j <- a[[k]]
    out[[k]] <- paste0(
      out[[k]], directive_in_value_reading(found, k, agents, j, known, no_star),
      if (nzchar(known$lookalikes[[k]])) paste0(" ", known$lookalikes[[k]]),
      directive_in_value_stack(agents, j, known, big),
      if (truncated) " The body was cut, and lines past the cut were not read."
    )
  }
  paste0(out, " Bing and Yandex may read the line differently.")
}

# The start of each directive_in_value message: the key, and what Google
# reads the text from it on as.
directive_in_value_openings <- function(found) {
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
  out
}

# What the directive_in_value messages of User-agent lines look up, built
# once: `a` holds the row of `groups$agents` of each row of `found`, NA for a
# line of another kind. Vectors by row of `found`: `names_word`,
# `names_parent`, `parent`, `crawler_token`, `exact_only`, `lookalikes` and
# `follows`; by group:
# `rule_text`, `excepted`, `is_global` and `stars`; by line: `is_joined`.
directive_in_value_lookups <- function(found, a, groups, joined, big) {
  agents <- groups$agents
  is_agent <- !is.na(a)
  own <- a[is_agent]
  n_groups <- max(c(0L, agents$group))
  rule_text <- character(n_groups)
  rule_groups <- unique(agents$group[own])
  by_group <- split(groups$rules$line, groups$rules$group)
  for (g in rule_groups) {
    lines <- by_group[[as.character(g)]]
    rule_text[[g]] <- if (length(lines) > 0L) joined_rule_lines(lines) else ""
  }
  # The first line of the same group whose token Google reads as `token`, in
  # lower case, or NA. In a body over 512,000 bytes (`big`) that line may lie
  # past what Google reads, so none is counted, as user_agent_cut_rows()
  # counts none.
  names_token <- function(token) {
    out <- rep(NA_integer_, nrow(found))
    if (!big) {
      out[is_agent] <- agents$line[match(
        paste(agents$group[own], token[is_agent], sep = "\n"),
        paste(agents$group, agents$key, sep = "\n")
      )]
    }
    out
  }
  lookalikes <- character(nrow(found))
  lookalikes[is_agent] <- user_agent_lookalike_notes(agents$value[own])
  # The user_agent_cut row's Google crawler effect, read on the text before
  # the key: the value the line was meant to have (`Googlebot Image`).
  follows <- character(nrow(found))
  effect <- user_agent_cut_effect(
    agents$token[own], agents$key[own],
    substring(found$plain[is_agent],
              nchar(agents$token[own], "bytes") + 1L)
  )
  follows[is_agent][effect$warn] <- paste0(" ", effect$effect[effect$warn])
  # The kept fallback's exception, as user_agent_cut_rows() words it
  # (ROBO-nevtpzhe): Google's crawlers that ignore `*` and that no line of
  # the group reads, all four in a body over 512,000 bytes. Once per group,
  # so the cost stays linear.
  is_global <- logical(n_groups)
  is_global[groups$groups$group[groups$groups$global]] <- TRUE
  kept_groups <- rule_groups[is_global[rule_groups]]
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
  # included.
  crawlers <- google_crawler_tokens_v1()
  word <- ascii_lower(found$word)
  crawler <- match(word, ascii_lower(crawlers$crawler_token))
  parent <- crawlers$parent_token[crawler]
  # By line, so each lookup costs the same.
  is_joined <- logical(max(c(0L, agents$line, joined)))
  is_joined[joined] <- TRUE
  list(
    names_word = names_token(word),
    names_parent = names_token(ascii_lower(parent)),
    parent = parent,
    crawler_token = crawlers$crawler_token[crawler],
    exact_only = !is.na(crawler) &
      crawlers$group_selection[crawler] == "exact_only",
    lookalikes = lookalikes, follows = follows, rule_text = rule_text,
    excepted = excepted, is_global = is_global,
    stars = tabulate(agents$group[agents$global], n_groups),
    is_joined = is_joined
  )
}

# What a crawler that no group names gets from Google's matcher where this
# group holds no `User-agent: *` line.
directive_in_value_no_star <- function(has_global, global_read) {
  if (global_read) {
    "gets the `User-agent: *` group from Google's matcher."
  } else if (has_global) {
    paste0("gets no rules from Google's matcher: no `User-agent: *` line ends ",
           "inside the first 512,000 bytes, all Google reads.")
  } else {
    paste0("gets no rules from Google's matcher: the file has no ",
           "`User-agent: *` group.")
  }
}

# The token Google's matcher reads from the User-agent value of row `k` of
# `found`, row `j` of `agents`.
directive_in_value_reading <- function(found, k, agents, j, known, no_star) {
  token <- agents$token[[j]]
  word <- found$word[[k]]
  before <- found$before[[k]]
  key <- found$key[[k]]
  if (agents$global[[j]]) {
    " Google reads this line as `User-agent: *`."
  } else if (nzchar(token) && identical(token, word)) {
    sprintf(paste0(" Google's matcher reads the User-agent value as `%s`, ",
                   "the text before `%s`."), ai_training_name(token), key)
  } else if (nzchar(token)) {
    paste0(
      sprintf(
        paste0(" Google's matcher reads the User-agent value only up to ",
               "its first character outside letters, '_' and '-', as `%s`%s."),
        ai_training_name(token),
        if (nzchar(before)) {
          sprintf(", not as `%s`, the text before `%s`", before, key)
        } else {
          ""
        }
      ),
      if (nzchar(word)) {
        directive_in_value_fallback(before, k, agents$group[[j]], known,
                                    no_star)
      },
      known$follows[[k]]
    )
  } else {
    paste0(" Google's matcher reads no product token from the User-agent ",
           "value, as it reads one only from a leading run of letters, ",
           "'_' and '-', so on Google this line names no crawler",
           if (identical(word, "*")) {
             sprintf(paste0(" and `*`, the text before `%s`, is not read ",
                            "as `User-agent: *`"), key)
           },
           ".")
  }
}

# The group a crawler going by the text before the key (`before`, a token of
# row `k` that Google does not read) gets from Google's matcher.
directive_in_value_fallback <- function(before, k, group, known, no_star) {
  if (!is.na(known$names_word[[k]])) {
    return(sprintf(paste0(" A crawler going by `%s` still gets this group ",
                          "from Google's matcher, since line %d of the group ",
                          "names it."), before, known$names_word[[k]]))
  }
  if (known$exact_only[[k]]) {
    # Not through a `*` line, this group's or another's.
    return(sprintf(paste0(" Unless another group names it, a crawler going by ",
                          "`%s` gets no rules from Google's matcher: Google's ",
                          "%s ignores `User-agent: *`."), before,
                   known$crawler_token[[k]]))
  }
  if (!is.na(known$names_parent[[k]])) {
    return(sprintf(paste0(" Unless another group names it, a crawler going by ",
                          "`%s` still gets this group from Google's matcher, ",
                          "since line %d of the group names its parent token ",
                          "`%s`."), before, known$names_parent[[k]],
                   known$parent[[k]]))
  }
  sprintf(
    " Unless another group names it%s, a crawler going by `%s` %s",
    if (is.na(known$parent[[k]])) "" else " by its token or its parent's",
    before,
    if (known$is_global[[group]]) {
      paste0("still gets this group from Google's matcher, since the group ",
             "also names `User-agent: *`.", known$excepted[[group]])
    } else {
      no_star
    }
  )
}

# What the User-agent line of row `j` of `agents` does to the lines after it
# on Google.
directive_in_value_stack <- function(agents, j, known, big) {
  if (big) {
    return(paste0(" The file is over 512,000 bytes, past what Google ",
                  "reads, so what the line does to the lines after it is ",
                  "not stated."))
  }
  group <- agents$group[[j]]
  if (j == nrow(agents) || agents$group[[j + 1L]] != group) {
    return("")
  }
  next_line <- agents$line[[j + 1L]]
  token <- agents$token[[j]]
  rules <- known$rule_text[[group]]
  # A `*` line in a group another `*` line names adds no crawler.
  who <- if (agents$global[[j]] && known$stars[[group]] == 1L) {
    "`*` too, so to every crawler that follows `User-agent: *`"
  } else if (nzchar(token)) {
    sprintf("the token `%s` Google reads from this line too",
            ai_training_name(token))
  }
  paste0(
    sprintf(
      " Google joins the User-agent line after it (line %d) to this group%s",
      next_line,
      if (is.null(who)) {
        ", to which this line adds no crawler."
      } else if (nzchar(rules)) {
        sprintf(", so the group's rules (%s) apply to %s.", rules, who)
      } else {
        "."
      }
    ),
    if (known$is_joined[[next_line]]) {
      sprintf(" See the user_agent_joined_across_directive row on line %d.",
              next_line)
    }
  )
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
  !is.na(nul) && nul <= google_body_line_bytes && (is.na(hash) || nul < hash)
}

# TRUE when the first `#` of a raw line follows a byte other than a space or
# tab: a comment glued to the rule value, not one set apart from it.
# Works on bytes, so invalid UTF-8 or Latin-1 in the value is no error.
rule_cut_by_comment <- function(raw_line) {
  hash <- match(as.raw(0x23), raw_line)
  !is.na(hash) && hash > 1L &&
    !(raw_line[[hash - 1L]] %in% as.raw(c(0x20, 0x09)))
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
  reach <- source_redirect_reach(source)
  body <- robots$body[[i]]
  if (is.null(body)) {
    return(unavailable_validation(source, reach, safety_level = safety_level))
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
    reach = reach
  )
  past_limit <- redirect_past_limit_diagnostic(source, reach)
  if (!is.null(past_limit)) {
    validated <- add_document_diagnostic(validated, past_limit)
  }
  redirect <- redirect_host_diagnostic(source, reach)
  if (!is.null(redirect)) {
    validated <- add_document_diagnostic(validated, redirect)
  }
  downgrade <- redirect_downgrade_diagnostic(source, reach)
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

unavailable_validation <- function(source, reach, safety_level = "strict") {
  outcome <- source$fetch_outcome
  status <- source$http_status
  if (outcome %in% c("missing", "http_error") && !is.na(status)) {
    diagnosis <- status_diagnosis(status, source$retry_after_seconds, reach)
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
      redirect_past_limit_readings(source, reach)
    )
  } else if (identical(outcome, "partial_response")) {
    severity <- "error"
    code <- "acquisition_partial_response"
    message <- paste0(
      "Partial HTTP response was rejected; no body was validated.",
      redirect_past_limit_readings(source, reach)
    )
  } else {
    severity <- "error"
    diagnosis <- acquisition_diagnosis(source, reach, safety_level)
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
# `reach` is source_redirect_reach()'s.
status_diagnosis <- function(status, retry_after_seconds, reach) {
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
    "HTTP ", status, ": ", status_engine_readings(category, reach), "."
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
# - no_location, loop and a transport failure have a policy-table category
#   (the one resolve_policy_v1() reads for their evidence status), so each
#   engine's reading comes from engine_policy_table_v1(), as for a status
#   class: `protocol_error` (no engine documents a malformed redirect;
#   design/engine-profiles.md#redirect-handling) and `transport`
#   (design/engine-profiles.md#status-policy, network row).
# - over_budget has one too, but its message says more than the cell: which
#   engine stops there and which could go on (redirect_over_budget_detail()).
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
acquisition_diagnosis <- function(source, reach, safety_level) {
  outcome <- source$fetch_outcome
  found <- terminal_redirect_finding(source, reach)
  if (is.null(found)) {
    found <- if (identical(outcome, "ssrf_blocked") &&
                   !is.na(source$safety_block_reason)) {
      list(code = "acquisition_safety_refused",
           detail = safety_refusal_detail(source, reach, safety_level))
    } else if (outcome %in% c("timeout", "tls_error", "network_error")) {
      list(code = "acquisition_transport_failed",
           detail = transport_detail(source, reach))
    } else {
      return(NULL)
    }
  }
  opening <- sub("\\.$", "", source$error_message)
  if (is.na(opening) || !nzchar(opening)) {
    opening <- sprintf("Acquisition outcome '%s'", outcome)
  }
  list(
    code = found$code,
    message = paste0(
      opening, ": ", found$detail, " See robots_engine_contract_v1()."
    )
  )
}

# acquisition_diagnosis() for a `terminal_redirect_reason`: list(code,
# detail), or NULL for a source with none it knows.
terminal_redirect_finding <- function(source, reach) {
  terminal <- source$terminal_redirect_reason
  if (identical(terminal, "over_budget")) {
    list(code = "acquisition_redirect_over_budget",
         detail = redirect_over_budget_detail(source, reach))
  } else if (identical(terminal, "no_location")) {
    list(code = "acquisition_redirect_no_location",
         detail = paste0(status_engine_readings("protocol_error", reach), "."))
  } else if (identical(terminal, "loop")) {
    list(code = "acquisition_redirect_loop",
         detail = paste0(status_engine_readings("protocol_error", reach), "."))
  } else if (identical(terminal, "empty_authority")) {
    # Googlebot did not follow `https:///host/robots.txt` and crawled the
    # host (design/sitemap-url-crawler-readings.md, 2026-12-11); the google
    # cell of `redirect_empty_authority` is observed, the others are gaps.
    list(
      code = "acquisition_redirect_empty_authority",
      detail = paste0(
        "robotstxtr does not follow it; ", engine_readings_text(c(
          google = paste(
            "observed not to follow it and to crawl as if there were no",
            "robots.txt, which places no restrictions on crawling"
          ),
          yandex = "not documented", bing = "not documented"
        ), reach), "."
      )
    )
  } else if (identical(terminal, "downgrade")) {
    # No engine documents refusing an https-to-http robots.txt redirect;
    # Google, Yandex and RFC 9309 place no scheme condition on one
    # [inferred], Bing states nothing [documentation_gap]
    # (design/engine-fetch-rules-sources.md, Summary, `https` -> `http`).
    list(
      code = "acquisition_redirect_downgrade",
      detail = paste0(
        "robotstxtr's safety refusal under safety_level \"strict\", ",
        "not an engine reading; ", engine_readings_text(c(
          google = "no source says it refuses one (inferred to follow it)",
          yandex = "no source says it refuses one (inferred to follow it)",
          bing = "not documented"
        ), reach), "."
      )
    )
  } else if (identical(terminal, "non_http_target")) {
    list(
      code = "acquisition_redirect_non_http",
      detail = paste0(
        "robotstxtr's safety refusal (safety_block_reason \"scheme\"), ",
        "not an engine reading; ", engine_readings_text(c(
          google = "not documented", yandex = "not documented",
          bing = "not documented"
        ), reach), "."
      )
    )
  }
}

# What acquisition_diagnosis() says of a fetch that failed before a response
# could be read: each engine's reading of the failure's policy-table category,
# or, for a limit or check of our own, that there is none (#139).
transport_detail <- function(source, reach) {
  category <- transport_category_v1(source$error_class)
  if (!identical(category, "client_limit")) {
    return(paste0(status_engine_readings(category, reach), "."))
  }
  paste0(
    "a limit or check of robotstxtr's own ended the fetch, not the server or ",
    "the network, so a crawler may well read this file.",
    redirect_past_limit_readings(source, reach)
  )
}

# What acquisition_diagnosis() says of a request the safety guard refused.
safety_refusal_detail <- function(source, reach, safety_level) {
  safety <- source$safety_block_reason
  if (identical(safety_level, "crawler") &&
        safety %in% acquire_address_class_reasons()) {
    return(sprintf(paste(
      "robotstxtr's safety refusal (safety_block_reason \"%s\") of an",
      "internal address, which a public crawler could not reach either;",
      "read as an unreachable file: %s."
    ), safety, status_engine_readings("unreachable_local", reach)))
  }
  past_limit <- redirect_past_limit_readings(source, reach)
  paste0(
    sprintf(paste(
      "robotstxtr's safety refusal (safety_block_reason \"%s\"); nothing",
      "was requested there"
    ), safety),
    if (nzchar(past_limit)) "." else ", so no engine reading applies.",
    past_limit
  )
}

# What a fetch that ran out of redirects says of each engine. One within its
# own limit could go on to a target the fetch never asked for, so the message
# says that and not what the engine would find there. After five followed that
# is Bing alone, up to nine followed; Google and Yandex are past theirs.
redirect_over_budget_detail <- function(source, reach) {
  if (all(reach == "cut_short")) {
    return(paste(
      "the fetch's own limit, under the five redirects RFC 9309 asks",
      "crawlers to follow at least, so no engine reading applies."
    ))
  }
  sprintf(
    paste(
      "the fetch followed %d and stopped before testing the next target, so",
      "what is there is unknown. %s."
    ),
    source$redirect_count,
    engine_readings_text(
      c(google = "", yandex = "", bing = paste(
        "observed following ten redirects, so it may go on to that target"
      )),
      reach
    )
  )
}

# How far Google, Yandex and Bing would have followed the redirects of one
# robots frame row (redirect_reach_v1()), named by ruleset. Worked out once
# per source; every message about it reads the same values.
source_redirect_reach <- function(source) {
  vapply(
    c(google = "google", yandex = "yandex", bing = "bing"),
    function(ruleset) {
      redirect_reach_v1(
        redirect_count = source$redirect_count,
        terminal_redirect_reason = source$terminal_redirect_reason,
        ruleset = ruleset
      )
    }, character(1L)
  )
}

# Whether `reach` puts the end of the chain past what some engine follows.
redirect_past_any_limit <- function(reach) {
  any(reach == "past_engine_limit")
}

# The diagnostic row for a file reached past five redirects, which only a
# `redirect_limit` above five gets to, or NULL: Google stops after five, so
# every other row of the document describes a file it would not have read.
redirect_past_limit_diagnostic <- function(source, reach) {
  if (!redirect_past_any_limit(reach)) {
    return(NULL)
  }
  bing <- if (reach[["bing"]] == "past_engine_limit") {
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
      source$redirect_count, engine_past_limit_phrases[["google"]],
      engine_past_limit_phrases[["yandex"]], bing
    )
  )
}

# The sentence for an outcome with no engine reading of its own that lies past
# five redirects: what each engine does with a chain that long. Empty within
# five.
redirect_past_limit_readings <- function(source, reach) {
  if (!redirect_past_any_limit(reach)) {
    return("")
  }
  redirects <- redirects_met_v1(
    source$redirect_count, source$terminal_redirect_reason
  )
  readings <- engine_readings_text(
    c(google = "", yandex = "", bing = "observed following ten"), reach
  )
  sprintf(" The chain met %d redirects. %s.", redirects, readings)
}

# The sentence that keeps a redirect row's engine readings true past five
# redirects; empty within them.
redirect_past_limit_suffix <- function(reach) {
  if (!redirect_past_any_limit(reach)) {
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
redirect_host_diagnostic <- function(source, reach) {
  if (identical(source$robots_url, source$effective_url)) {
    return(NULL)
  }
  from <- redirect_url_parts(source$robots_url)
  to <- redirect_url_parts(source$effective_url)
  if (is.null(from) || is.null(to)) {
    return(NULL)
  }
  if (identical(from$host, to$host) && identical(to$path, from$path)) {
    return(NULL)
  }
  html <- identical(source$content_flag, "html")
  landing <- redirect_landing(from, to)
  message <- sprintf(
    paste0(
      "The robots.txt at %s redirected to %s, %s. RFC 9309 (documented) and ",
      "Yandex (documented, if the target answers 200) apply the file reached ",
      "to the requested host, Google is inferred to do the same, and Bing is ",
      "not documented."
    ),
    source$robots_url, source$effective_url, landing$where
  )
  if (html) {
    message <- paste(
      message,
      "The page reached is HTML, so the site's robots.txt is effectively",
      "missing; any lines on it were read as directives anyway."
    )
  }
  message <- paste0(message, redirect_past_limit_suffix(reach))
  severity <- if (html || landing$cross) "warning" else "info"
  validation_diagnostic(
    source$source_id, NA_integer_, severity, landing$code, NA_character_,
    NA_character_, message
  )
}

# Where a robots.txt redirect ended, by its code, as the message names it and
# whether it left the site.
redirect_landing <- function(from, to) {
  if (identical(from$host, to$host)) {
    list(code = "redirect_other_path", cross = FALSE,
         where = "another path on the same host")
  } else if (identical(redirect_site_key(from$host),
                       redirect_site_key(to$host))) {
    list(code = "redirect_same_site", cross = FALSE,
         where = "another host of the same site")
  } else {
    list(code = "redirect_cross_site", cross = TRUE, where = "another site")
  }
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
redirect_downgrade_diagnostic <- function(source, reach) {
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
  message <- paste0(message, redirect_past_limit_suffix(reach))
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

# "Google: ...; Yandex: ...; Bing: ..." for one policy-table category, met at
# the end of a chain of that `reach` (source_redirect_reach()), or of none.
status_engine_readings <- function(category, reach = NULL) {
  table <- engine_policy_table_v1()
  rulesets <- c(google = "google", yandex = "yandex", bing = "bing")
  phrases <- vapply(rulesets, function(ruleset) {
    row <- table[table$category == category & table$ruleset == ruleset, ,
                 drop = FALSE]
    status_policy_phrase(
      ruleset, category, row$policy_status[[1L]], row$policy_action[[1L]]
    )
  }, character(1L))
  engine_readings_text(phrases, reach)
}

# What each engine does past its own redirect limit
# (engine_redirect_limits_v1()), for an outcome it never got to. Google's
# robots.txt spec, 3xx: it "stops and treats it as a 404"
# (design/engine-fetch-rules-sources.md, Google, "After the last hop"). Bing:
# observed on four dates (design/crawler-fetch-probes.md, "Results").
engine_past_limit_phrases <- c(
  google = paste(
    "stops after five redirects and treats it as a 404, which places no",
    "restrictions on crawling"
  ),
  yandex = "not documented past five redirects",
  bing = paste(
    "observed to stop after ten redirects and to crawl as if there were no",
    "robots.txt, which places no restrictions on crawling"
  )
)

# "Google: ...; Yandex: ...; Bing: ..." from one phrase per engine. An engine
# past its limit (`reach`) never saw the outcome the phrases are about, so it
# gets its past-limit phrase instead.
engine_readings_text <- function(phrases, reach = NULL) {
  engines <- c(google = "Google", yandex = "Yandex", bing = "Bing")
  for (ruleset in names(engines)) {
    if (identical(reach[[ruleset]], "past_engine_limit")) {
      phrases[[ruleset]] <- engine_past_limit_phrases[[ruleset]]
    }
  }
  paste0(engines, ": ", phrases[names(engines)], collapse = "; ")
}

status_policy_phrase <- function(ruleset, category, status, action) {
  phrase <- switch(
    status,
    evaluated = status_evaluated_phrase(ruleset, category, action),
    context_required = status_context_phrase(category),
    documentation_gap = "not documented"
  )
  if (is.null(phrase)) {
    stop(sprintf(
      "No status phrase for policy (%s, %s).", status, action
    ), call. = FALSE)
  }
  phrase
}

# The phrase of a `context_required` cell, which among the three engines named
# only Google has. Its robots.txt page (design/engine-profiles.md section 4,
# read 2026-12-26) lets it use a cached copy after a 5xx or a 429, not after a
# network failure (#139).
status_context_phrase <- function(category) {
  if (category %in% c("status_429", "status_5xx")) {
    return("context-dependent (may pause crawling or use its last cached copy)")
  }
  paste0(
    "context-dependent (",
    if (identical(category, "tls_failure")) {
      "inferred, as its documentation does not name TLS failures: "
    },
    "generally stops crawling until the problem is solved, without using a ",
    "cached copy)"
  )
}

# The phrase of a cell whose policy decides an action, or NULL for an action
# without one.
status_evaluated_phrase <- function(ruleset, category, action) {
  if (identical(action, "allow_all")) {
    if (identical(ruleset, "yandex")) {
      "places no restrictions on crawling"
    } else {
      "may treat it as no robots.txt, which places no restrictions on crawling"
    }
  } else if (identical(action, "use_rules") &&
               identical(category, "status_other_2xx")) {
    # A 2xx other than 200 whose body a ruleset reads (ROBO-yvhqvthd). Google
    # documents it (design/engine-profiles.md section 4, other 2xx row); the
    # wording follows the cell's action, so a table edit that gives another
    # engine `use_rules` here still gets a phrase.
    "reads the body's rules as for a 200"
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
