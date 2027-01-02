# Reserved octets, escaped or plain: the RFC and code layers

Tracking: ROBO-nchzlupa. Date: 2026-12-03. Status: research, offline layers only. Nothing here
changes an evaluator answer or a backend.

The question is whether a reserved octet and its escape, `/` and `%2F`, `;` and `%3B`, meet in a
match: on the rule side and on the URL side, in the path and in the query. RFC 9309 decision D5
([rfc9309-matcher.md](rfc9309-matcher.md), section 11, and `reserved_class` in 4.5) keeps them
apart, "pending ROBO-nchzlupa's check of the RFCs, engine documents, code and live engines". This
file holds the two layers that need no network: what the RFCs say, and what the three backends'
code does. It feeds the re-plan of ROBO-cpmbfgof (encoding-variant families) and the
encoded-lines job in news-ai-access.

## Scope of this file

- **Delivered:** the RFC clauses, quoted; the code of the google, bing and yandex backends, read
  and run; the package's own preprocessing in front of them.
- **Held, not delivered:** the engines' web documents (Google, Bing, Yandex, OpenAI, Anthropic);
  the full live comparison and the verdict comment on ROBO-tcgppljp. The live column records
  partial evidence from the Yandex analyzer and agent-view. For Figure 6 and the lone percent sign,
  see the [crawler observations](crawler-fetch-probes.md#escape-observations-on-rl300), read for the
  last time on 2026-12-31. For the lone percent sign the two testers have answered ("What this means
  for D5"); the crawlers' logs do not settle it.
- **Not settled here: D5.** D5 is a reading of RFC 9309 that the owner asked to check against
  documents and live engines. The code layer shows only what the matchers in this package do, and
  a backend's answer does not establish what the engine's crawler requests or compares
  ([target-encoding-matrix.md](target-encoding-matrix.md), "Evidence labels"). The code layer
  below is consistent with D5's `as_written` reading; it cannot confirm it.

The set is RFC 3986's `reserved` (`: / ? # [ ] @` and `! $ & ' ( ) * + , ; =`), plus `%`, which
the ticket lists with it. The controls are hex case (`%2f` against `%2F`) and an escaped
unreserved octet (`%41` against `A`).

## Evidence labels

The labels of [target-encoding-matrix.md](target-encoding-matrix.md#evidence-labels): **TESTED**
(run here through `robots_evaluate_text_v1()`), **INFERRED** (read from source, not run), and
**OBSERVED** (a vendor tool or crawler; this file runs none, and cites the matrix's). RFC 9309
clauses carry the keyword vocabulary of [rfc9309-matcher.md](rfc9309-matcher.md) 4.1: MUST,
SHOULD, MAY, silent, or textual conflict; and `fixed`, with the decision that fixes it, for a
point that 4.7 of that file holds to one reading. RFC 3986 clauses carry its own words: lower-case
`must` and `should` where the sentence uses them (RFC 3986 does not adopt BCP 14's upper-case
keywords), and `normative prose` for a statement with neither word. Two more cell values:
`not checked (needs network)` for a web document and `not tested` for a live channel.

The test that first held every TESTED cell was retired on 2026-12-11. Now
`tests/testthat/test-matcher-rules.R` holds the rules the cells show, in its section on escapes,
but not every cell: `%2F` and `%3C` stand for the other hex cases, and it leaves out the raw `é`
beside `%2f`, [pre], and, for bing, a plain rule with an escaped target, which nobody has asked its
tester (#210). Each cell still carries the name of the retired `test_that` block: **[grid]** "raw and escaped reserved octets never meet, in path
or query"; **[hex]** "hex case: google and bing upper-case the rule, yandex the target";
**[meta]** "rule metacharacters and the fragment: `*`, `$`, `#`"; **[pct]** "`%` alone, malformed
escapes and %00"; **[ctrl]** "controls: %2f against %2F, %41 against A, non-ASCII by an escape";
**[pre]** "preprocessing: rfc3986 changes no reserved octet; whatwg one". A backend change that
breaks one of the rules turns the new test red.

## Layer 1: the documents

### RFC 9309 and RFC 3986

Quoted from the RFC Editor's plain-text RFC 9309 and RFC 3986. RFC 9309 §2.2.2's two MUSTs and
Figure 4 are quoted in full in [rfc9309-matcher.md](rfc9309-matcher.md) 3.2 and `reserved_class`;
they are cited here, not repeated.

| Clause | Text | Keyword | What it says about a reserved escape |
|---|---|---|---|
| RFC 9309 §2.2.2, first MUST | "Octets in the URI and robots.txt paths outside the range of the ASCII coded character set, and those in the reserved range defined by [RFC3986], MUST be percent-encoded as defined by [RFC3986] prior to comparison." | textual conflict (with Figure 4 row 1) | Read literally, every reserved octet is encoded on both sides, so `/` would equal `%2F`. Figure 4 row 1 keeps `/`, `?` and `=` raw. |
| RFC 9309 §2.2.2, second MUST | "If a percent-encoded ASCII octet is encountered in the URI, it MUST be unencoded prior to comparison, unless it is a reserved character in the URI as defined by [RFC3986] or the character is outside the unreserved character range." | MUST (URI side); silent on the rule side | A reserved escape in the URI is not decoded. |
| RFC 9309 Figure 4, row 1 | Path `/foo/bar?baz=quz`, Encoded Path `/foo/bar?baz=quz` | fixed (rfc9309-matcher.md 4.7, D2) | `/`, the first `?` and `=` stay raw. |
| RFC 9309 Figure 4, row 2 | Path `/foo/bar?baz=https://foo.bar`, Encoded Path `/foo/bar?baz=https%3A%2F%2Ffoo.bar` | textual conflict | `:` and `/` inside a query value are encoded. The figure does not say which side of the comparison a row is. |
| RFC 9309 §2.2.3, Figure 5 | `#` "Designates a line comment."; `$` "Designates the end of the match pattern."; `*` "Designates 0 or more instances of any character." | MUST ("Crawlers MUST support the following special characters") | A raw `#`, `$` or `*` in a rule is an operator, not data. |
| RFC 9309 §2.2.3, Figure 6 | "If crawlers match special characters verbatim in the URI, crawlers SHOULD use "%" encoding." Pattern `/path/file-with-a-%2A.html` against URI `https://www.example.com/path/file-with-a-*.html`; pattern `/path/foo-%24` against `https://www.example.com/path/foo-$`. | SHOULD | `%2A` in a rule should match a raw `*` in the URI, and `%24` a raw `$`. |
| RFC 3986 §2.1 | "The uppercase hexadecimal digits 'A' through 'F' are equivalent to the lowercase digits 'a' through 'f', respectively. If two URIs differ only in the case of hexadecimal digits used in percent-encoded octets, they are equivalent." | normative prose | `%2f` and `%2F` are one escape (rfc9309-matcher.md D6). |
| RFC 3986 §2.2 | "URIs that differ in the replacement of a reserved character with its corresponding percent-encoded octet are not equivalent. Percent-encoding a reserved character, or decoding a percent-encoded octet that corresponds to a reserved character, will change how the URI is interpreted by most applications." | normative prose | `/` and `%2F` are different URIs. |
| RFC 3986 §2.2, last paragraph | "If a reserved character is found in a URI component and no delimiting role is known for that character, then it must be interpreted as representing the data octet corresponding to that character's encoding in US-ASCII." | must | A raw reserved octet with no delimiting role is data. The basis Figure 4 row 2 can be read on (`figure4_data`). |
| RFC 3986 §2.3 | "URIs that differ in the replacement of an unreserved character with its corresponding percent-encoded US-ASCII octet are equivalent" | normative prose | Control: `%41` equals `A`. |
| RFC 3986 §2.4 | "Once produced, a URI is always in its percent-encoded form." And: "Because the percent ("%") character serves as the indicator for percent-encoded octets, it must be percent-encoded as "%25" for that octet to be used as data within a URI. Implementations must not percent-encode or decode the same string more than once" | must | A URI's reserved octets are already in their final form. `%` as data is `%25`; a lone `%` is not valid in a URI. |
| RFC 3986 §6.2.2 | "Syntax-based normalization includes such techniques as case normalization, percent-encoding normalization, and removal of dot-segments." | normative prose | Lists the normalizations. Two of them reach a reserved escape: case normalization (§6.2.2.1) upper-cases its hex digits, and percent-encoding normalization (§6.2.2.2) leaves it encoded. |
| RFC 3986 §6.2.2.1 | "the hexadecimal digits within a percent-encoding triplet (e.g., "%3a" versus "%3A") are case-insensitive and therefore should be normalized to use uppercase letters for the digits A-F." | should | Hex case is normalized, for every escape, reserved ones included. |
| RFC 3986 §6.2.2.2 | "These URIs should be normalized by decoding any percent-encoded octet that corresponds to an unreserved character, as described in Section 2.3." | should | Only unreserved escapes are decoded. A reserved escape is left as it is: §2.2 says decoding it changes the URI. |

So the RFCs agree with each other on the URI side: a reserved escape is never decoded, and its
hex case is not significant. They conflict on the rule side only through RFC 9309's first MUST
read literally, which Figure 4 row 1 excludes, and through Figure 4 row 2, whose side is not
stated. That is `reserved_class`'s textual conflict, unchanged. Figure 6 is the one place RFC 9309
asks for an escape to meet a raw octet: `%2A` against `*`, `%24` against `$`.

### Engine and crawler documents

| Document | Label |
|---|---|
| Google Search Central, robots.txt specification | not checked (needs network) |
| Bing Webmaster Guidelines and Bing robots.txt help | not checked (needs network) |
| Yandex Webmaster, robots.txt help | not checked (needs network) |
| OpenAI crawler documentation (GPTBot, OAI-SearchBot, ChatGPT-User) | not checked (needs network) |
| Anthropic crawler documentation (ClaudeBot, Claude-User, Claude-SearchBot) | not checked (needs network) |

Whether each one is silent on escapes is part of the check, so silence is not assumed here.

## Layer 2: the code

### Where each backend handles an escape

INFERRED from source, then TESTED below.

- **google** (`src/robots.cc`, Google's open-source parser). Rule side: `MaybeEscapePattern`
  upper-cases the two hex digits of every `%HH` and escapes every octet with the high bit set as
  upper-case `%HH`; it decodes nothing, and a `%` without two hex digits is copied as it is.
  `RobotsTxtParser::GetKeyAndValueFrom` cuts a line at its first `#`. URL side:
  `GetPathParamsQuery` takes the path, parameters and query, drops the scheme, authority and
  fragment (from the first `#`), and changes no octet. `RobotsMatchStrategy::Matches` compares
  octet for octet; `*` matches any run, and `$` is an anchor only as the pattern's last octet.
  `src/robots.h` puts the URL's encoding on the caller: "'url' must be %-encoded according to
  RFC3986."
- **bing** (`src/vendor/robotstxtbing/src/matcher.cpp`, `compile_pattern`; documented in
  `matcher.h`). Rule side: a `%` followed by two hex digits has the digits upper-cased, "a
  triplet is NEVER decoded, and a `%` NOT followed by two hex digits stays a literal `%`"; every
  other octet, `%2A` included, is a literal; `*` is a wildcard and a last `$` an anchor. The `#`
  comment is cut by the lexer (`directive_lexer.cpp`). Since robotstxtbing 0.2.0 a rule holding
  a raw octet of its inert non-ASCII set, such as U+00E9, matches nothing. URL side: the target is
  compared verbatim. The vendored backend is built from tester observations, not from Bing's code.
- **yandex** (`src/vendor/robotstxtyandex/src/access_matcher.cc`). Rule side as written: no escape
  is upper-cased or decoded, and a rule holding a raw non-ASCII octet matches nothing. URL side,
  since robotstxtyandex 0.3.0 (Y4, Y7): the target's escapes are upper-cased, an escaped
  unreserved octet is decoded, and a raw octet at or above 0x80 is written as upper-case `%HH`;
  no reserved escape is decoded. `*` splits the pattern, and a last `$` anchors. The `#` comment
  is cut by `directive_lexer.cc`. Moving that target normalization into the yandex reader's URL
  steps is ROBO-oxllshcb.
- **Request-target extraction**, in front of the bing and yandex matchers
  (`bing_extract_request_target()`, `yandex_extract_request_target()`): byte-transparent, with
  the fragment dropped and `%23` kept (`tests/testthat/test-matcher-rules.R`).

### The cases (TESTED, `url_normalization = "none"`)

Run on 2026-12-03, R 4.6.2, on robotstxtr commit 14584c7 with the test file added; the backend
revisions are those the package pins. The bing and yandex cells were re-pinned on 2026-12-06 at
robotstxtbing 0.2.0 and robotstxtyandex 0.3.0 (ROBO-jtsmzesl). Each case is a one-rule body, `User-agent: *` LF
`Disallow: <rule>` LF, and the token `Googlebot`, `bingbot` or `Yandex`. A cell gives the three
decisions in the order google, bing, yandex: `D` disallowed (the rule matched), `A` allowed. `c`
is the reserved octet and `%XX` its upper-case escape; the path form is `/r/x<c>y`, the query form
`/q?k=x<c>y`.

| Case | Rule | Target | google | bing | yandex | Pin |
|---|---|---|---|---|---|---|
| Raw against raw, every `c`, path and query | `c` | `c` | D | D | D | [grid] |
| Escape against escape, every `c`, path and query | `%XX` | `%XX` | D | D | D | [grid] |
| Raw rule, escaped target, every `c` but `*` and `#`, path and query | `c` | `%XX` | A | A | A | [grid] |
| Escaped rule, raw target, every `c`, path and query | `%XX` | `c` | A | A | A | [grid] |
| Raw `*` rule, escaped target | `/r/x*y`; `/q?k=x*y`; `/e/x*y` | `/r/x%2Ay`; `/q?k=x%2Ay`; `/e/x%2Ay` | D (wildcard) | D (wildcard) | D (wildcard) | [grid] (the `/r/` and `/q?k=` pairs), [meta] (the `/e/` pair) |
| Raw `#` rule, escaped target | `/r/x#y`; `/q?k=x#y` | `/r/x%23y`; `/q?k=x%23y` | D (rule is `/r/x`, `/q?k=x`) | D | D | [grid] |
| Hex case: upper rule, lower target (`c` whose escape has a letter: `/ ? = : ; , + * [ ]`) | `%2F` | `%2f` | A | A | D | [hex] |
| Hex case: lower rule, upper target | `%2f` | `%2F` | D | D | A | [hex] |
| Hex case: lower rule, lower target | `%2f` | `%2f` | A | A | A | [hex] |
| Figure 6, row 1 | `/path/file-with-a-%2A.html` | `/path/file-with-a-*.html` | A | A | A | [meta] |
| Figure 6, row 2 | `/path/foo-%24` | `/path/foo-$` | A | A | A | [meta] |
| Last `$` anchors, escape is not `$` | `/e/x$` | `/e/x%24` | A | A | A | [meta] |
| Inner `$` is a literal | `/e/x$y` | `/e/x$y`; `/e/x%24y` | D; A | D; A | D; A | [meta] |
| `#` in a rule is a comment | `/e/x#y` | `/e/xz` | D | D | D | [meta] |
| `#` in the target starts the fragment | `/e/x$` | `/e/x#y` | D | D | D | [meta] |
| `%23` against a fragment | `/e/x%23y` | `/e/x#y` | A | A | A | [meta] |
| `%23` against `%23` | `/e/x%23y` | `/e/x%23y` | D | D | D | [meta] |
| Lone `%` | `/e/%$` | `/e/%`; `/e/%25` | D; A | D; A | D; A | [pct] |
| `%25` against a lone `%` | `/e/%25$` | `/e/%` | A | A | A | [pct] |
| Malformed `%G1` | `/e/%G1` | `/e/%G1`; `/e/%25G1` | D; A | D; A | D; A | [pct] |
| `%25G1` against `%G1` | `/e/%25G1` | `/e/%G1` | A | A | A | [pct] |
| `%00` | `/e/%00` | `/e/%00` | D | D | D | [pct] |
| Control: `%2f` and `%2F` | `/e/%2f`; `/e/%2F` | `/e/%2F`; `/e/%2f` | D; A | D; A | A; D | [ctrl] |
| Control: `%41` and `A` | `/e/%41`; `/e/A`; `/e/%41` | `/e/A`; `/e/%41`; `/e/%41` | A; A; D | A; A; D | A; D; A | [ctrl] |
| Raw `é` next to `%2f` in a rule | `/e/é%2f` | `/e/%C3%A9%2F`; `/e/é%2F`; `/e/é%2f` | D; A; A | A; A; A | A; A; A | [ctrl] |

What the cases show, on all three backends, in the path and the query alike:

1. No reserved escape is decoded, on either side. A raw reserved octet meets only itself, and an
   escape only the same escape. Where `*` and `#` seem to cross, it is the rule's operator (a
   wildcard; a comment that shortens the rule to a prefix), not an equivalence.
2. Position does not matter. Every path cell equals its query cell; no backend classes an octet by
   whether it stands before or after the `?`.
3. Hex case is significant on one side of each backend. google and bing upper-case the rule's
   escape only, so a lower-case target escape matches nothing; yandex upper-cases the target's
   escape only, so a lower-case rule escape matches nothing. This is the matrix's h1 to h4 and s4
   on the reserved set.
4. No backend follows Figure 6: `%2A` misses a raw `*` and `%24` misses a raw `$`.
5. A `%` with no two hex digits after it is a literal octet that never equals `%25`.

The existing matrix rows agree: s1 to s4 (`%2F` and `/` in the path), t1 to t4 (`%7E` and `~`,
the unreserved control), h1 to h4 (hex case), and x6 to x8 (`/` in the query) in
[target-encoding-matrix.md](target-encoding-matrix.md). This file adds the reserved set beyond
`/`, the query position for each octet, Figure 6, `#` and the malformed escapes.

### The package's preprocessing in front of the backends

- `url_normalization = "rfc3986"` (the default) changes no escape and no reserved octet
  ([ADR 0002](adr/0002-evaluator-url-preprocessing.md)): every case above gives the same cell
  under it. TESTED: [pre] pins two cells (`;` in the path, `/` in the query); the whole grid was
  rerun under `"rfc3986"` on 2026-12-03 with no cell changed.
- `url_normalization = "whatwg"` changes one reserved octet: a raw `'` in the query becomes `%27`
  (the special-scheme query set). So under `"whatwg"` the raw target `/q?k=x'y` meets the rule
  `/q?k=x%27y` (`DDD`) and misses `/q?k=x'y` (`AAA`); a `'` in the path stays raw. TESTED: [pre];
  the whole grid was rerun under `"whatwg"` on 2026-12-03, and only the query `'` row changed. It
  matches the matrix's q2.
- The `claude` and `chatgpt` readers run Google's matcher after their URL steps
  (`agent_preset_url_steps_v1()`), so the cells above don't hold for them where a step changes the
  URL. Since schema revision `2027-01-01.2` both also read some escapes in the path as the plain
  character: see [the section below](#what-claude-user-and-chatgpt-user-do). `uppercase_escapes`
  (`agent_upper_escapes_v1()`) upper-cases the target's escapes, which turns the hex-case cells
  above into matches against an upper-case rule. `strip_trailing_slash`
  (`agent_strip_trailing_slash_v1()`) drops a non-root `/` that ends the URL, when it has no query
  and no fragment. `encode_query_slash` (`agent_encode_query_slash_v1()`) writes each `/` in
  the query as `%2F`, so under `claude` a raw query `/` meets `%2F` and misses `/`. Since
  `2027-01-01.2` both also rebuild the query (same section). The first three are
  TESTED in the matrix's h1 to h4 and s4 (`uppercase_escapes`), x1 to x5 (`strip_trailing_slash`)
  and x6 to x8 (`encode_query_slash`), run B, 2026-11-29; this file's test runs neither reader.
  `encoded_slash_in_path` stays "unmeasured" in `agent_preset_behaviors_v1()`: both agents requested
  a `%2F` as written, but no rule showed what the check compares.
- The `gemini` reader runs Google's matcher after three steps of its own since schema revision
  `2027-01-01.3`: see [What Gemini does](#what-gemini-does).

<a id="what-claude-user-and-chatgpt-user-do"></a>

## What Claude-User and ChatGPT-User do

Added 2026-12-31 (#246). Two test hosts, two dates: 31 December 2026, 13:29 to 14:58 UTC, and 1 January
2027, 14:46 to 14:55 UTC (some pages a few minutes less than 24 hours after the first), one call for each
page on each date. Every request and every answer was the same on both. Claude-User was asked through the
Claude API (`web_fetch_20250910`), ChatGPT-User through the OpenAI Responses API (`web_search`). The
host's access log shows how each spelled its request, and a page under a `Disallow` shows what its
robots.txt check compared. A control request by curl arrived in the log exactly as it was sent, `%7E` and
`%41` included, so a decoded character is the agent's own work. All of this is OBSERVED unless it says
otherwise.

**The request, in the path**

| | Claude-User | ChatGPT-User |
|---|---|---|
| Written as the plain character | `%21 %24 %26 %27 %28 %29 %2A %2C %3A %3D %40` (``! $ & ' ( ) * , : = @``), `%7E %41 %7A %31 %2D %5F` (`~ A z 1 - _`) | the same, and `%3B` (`;`) |
| Kept as an escape | `%2B %2F %3F %23 %25 %5B %5D`, `%3B` | the same, without `%3B` |
| Written as an escape | none seen | a plain `+`, as `%2B` (also on 2026-12-08, AGEN-xpfjgmck) |

**The robots.txt check.** "refused" and "fetched" are for a page whose path has the character of the
column's head, under a rule with the character of the row's head:

| Rule | Claude-User: plain page | Claude-User: escaped page | ChatGPT-User: plain page | ChatGPT-User: escaped page |
|---|---|---|---|---|
| `$` (not last) | refused | refused | no answer | refused |
| `%24` | fetched | refused | no answer | fetched |
| `%2A` | fetched | refused | fetched | fetched |
| `:` | refused | refused | refused | refused |
| `%3A` | fetched | refused | fetched | fetched |
| `,` | refused | refused | refused | refused |
| `%2C` | fetched | refused | fetched | fetched |
| `;` | refused | fetched | refused | refused |
| `%3B` | fetched | refused | fetched | fetched |
| `+` | refused | fetched | fetched | fetched |
| `%2B` | fetched | refused | refused | refused |

One reading fits every answer:

- **ChatGPT-User** checks one URL, the one that it requests. So a rule with `%24`, `%2A`, `%2C`,
  `%3A` or `%3B` doesn't stop it at a page with that character or escape in its path, and neither
  does a rule with a plain `+`.
- **Claude-User** checks two, the URL that it requests and the one with these escapes as written,
  and refuses the page if either is blocked.

**What the readers do with it** (`agent_preset_url_steps_v1()`):

- `decode_path_escapes` (both): the eleven escapes of the first row, in the path.
- `decode_path_semicolon` and `encode_path_plus` (`chatgpt`).
- `decode_path_unreserved` (both): an escaped letter, digit, `-`, `_` or `~` in the path.
- The second check is no step. `match_written_form_v1()` asks the matcher again, about the URL with
  the escapes as written, on each row that the first check allows. If that one is blocked, it
  decides the row: `matcher_url`, `matched_line`, the rule and the note are its own. So one row
  names one URL and the rule that blocks it. Where both are blocked, the row shows the URL that the
  agent requests.
- The validator checks the plain forms first. With the work left, it checks the written forms
  of paths still open to Claude-User, in question order. It selects their rules separately so
  the extra paths cannot change which wildcard rules the plain questions get. For index pages
  it waits until all batches and advice are done, then checks the folders in file order.
  Near the limit a path can keep its plain answer. The near-miss check and the last-slash
  check (`slash_claude_read()`) already account for both forms separately.

**What is not known**

- The check for `%21`, `%26`, `%27`, `%28`, `%29`, `%3D` and `%40`: INFERRED from the request, as it
  followed the request for the six characters that were asked with a rule.
- The check for an escaped digit, `_` or `~`, and for a rule that holds such an escape: INFERRED.
  Letters and `-` were seen: rules with the plain character stopped `/p/p%61ge.html`,
  `/a/semi%2D;x.html` and `/a/col%6Fn-:x.html` for both.
- Whether the check compares a plain `*`, in a path or a query: a `*` in a rule is a wildcard, so no rule
  can show it. Seen is that ChatGPT-User's doesn't compare `%2A`.
- How Claude-User combines an `Allow` with its two checks: INFERRED. The reader matches each URL
  against the whole file, so an `Allow` has to open both.
- The check for the escapes that both keep (`%2F %3F %23 %25 %5B %5D`): not asked. The readers keep
  them, as the request does; the note calls `%2F` "unmeasured".
- A `%2E` that makes no dot segment (`/a%2Ehtml`): not asked, read as written, with a note.
- The other surfaces of the two companies, and their crawlers.

**The query (#251).** Both agents write a query anew from its parameters, each by rules of its own, and
their robots.txt check compares only that one (OBSERVED on the same two dates, with the same requests
and answers). The requests are from the first host; the check is from a third host with rules on a
query. Every answer fits, and none needs the query as written.

| Given | Claude-User | ChatGPT-User |
|---|---|---|
| `?x=`; `?flag` | no query | `?x=`; `?flag=` |
| `?b=2&a=1&b=1` | `?a=1&b=2` | `?a=1&b=1&b=2` |
| `?x=a%20b` | `?x=a+b` | `?x=a+b` |
| `?x=a/b` | `?x=a%2Fb` | `?x=a/b` |
| `?x=%7E%41` | `?x=~A` | `?x=~A` |
| `?x=a;b`; `?a;b=1` | `?x=a`; `?b=1` | `?x=a%3Bb`; `?a%3Bb=1` |
| `: , $ *`, plain or escaped | escaped | plain |
| `! ( )`, plain | escaped | no row in the log |
| `'`, plain | not known: the log writes `' " < >` as escapes itself | no row in the log |
| `+`; `%2B`; `%3B`; `%C3%A9` | kept | kept |

So at `/q?x=a:b` and `/q?x=a%3Ab`, `Disallow: /q?x=a:b` doesn't stop Claude-User and
`Disallow: /q?x=a%3Ab` doesn't stop ChatGPT-User, and under `Disallow: /q?x=1` both fetch `?x=1&a=1`.

**One date only, 1 January 2027, 14:59 to 15:01 UTC,** one call for each query, in the request (no rule,
but for the last line):

| Given | Claude-User | ChatGPT-User |
|---|---|---|
| `?f[c]=1&g%5Bd%5D=2` | `?f%5Bc%5D=1&g%5Bd%5D=2` | no row in the log |
| `%2F %3F %40` in a value; plain `? @` | escaped | `/ ? @` |
| `%26 %3D %23 %25`; `%5C %5E %60 %7B %7C %7D` | kept | kept |
| `=` in a value | `%3D` | `%3D` |
| `. _ -`; `%2E %5F %2D` | `. _ -` | `. _ -` |
| names `b a-b B a a1 a_c a.d` | `B a a-b a.d a1 a_c b` | the same |
| `?x=10&x=9` | `?x=10` | `?x=10&x=9` |
| `! ( )`, plain or escaped | escaped | no row in the log |
| `?x=é` | `?x=%C3%A9` | no row in the log |
| `?x=50%&y=%zz` | `?x=50%25&y=%25zz` | the same |
| `?%62=1&a%20c=2&a%2Fd=3&a%3Ae=4` | `?a+c=2&a%2Fd=3&a%3Ae=4&b=1` | `?a+c=2&a/d=3&a:e=4&b=1` |
| `?x=&x=2&y=3&y=&&=4` | `?x=2&y=3` | `?=4&x=&x=2&y=&y=3` |
| `?x=%FF` | kept | `?x=%EF%BF%BD` |
| 50 parameters, 1,483 characters | no usable answer | no row in the log |
| `?%78=1` under `Disallow: /p/q?x=1` | refused | refused |

The readers do the same since schema revision `2027-01-01.2`, in one step each, the last of its
list: `rebuild_query_claude` and `rebuild_query_chatgpt` (`agent_rebuilt_queries_v1()`).

- **A query with a part that is not known is left whole.** Then the earlier steps alone apply, which
  is why `encode_query_slash` stays in the `claude` list, and the note says that the answer is
  approximate. Rebuilding the parts that are known would give a query that nobody saw.
- **Not known:** a `'` for both; `! ( ) [ ]` in any form for ChatGPT-User; `%22`, `%3C` and `%3E`, which
  the log cannot tell from the plain character; a raw character that the tables don't name; a `?` with
  nothing but `&` after it; a long query. Above 1,024 bytes (`agent_query_max_bytes_v1()`, this
  package's choice, below the 1,449 bytes that got no usable answer; for Claude-User a `/` counts as its `%2F`) a query is left.
- **Seen and not modeled:** a plain `é` for Claude-User, as the readers leave every raw byte outside ASCII;
  and `%FF`, which says nothing of other bytes that aren't UTF-8. Such a query is left.
- **The order** is that of the character codes of what a name, and for ChatGPT-User a value, stands for.
  For Claude-User `a+c` before `a%2Fd` shows that it isn't the order of what is written. For
  ChatGPT-User both give every order seen. So where they differ (`?x=a&x=%C3%A9`), its query is left.
- **INFERRED:** that a character fares alike in a name and in a value where it was seen in one of them;
  that each letter, digit and character outside ASCII fares as the few that were asked; that capitals
  come first in a value too; that an empty piece goes at the start and the end of a query as in `&&`;
  that no bare `?` stays where no parameter is left, as the log shows the same for both; the check for
  a space and, for Claude-User, for `! ( ) /`, from the request (for `/` also the edge log of
  2026-11-26); and the check for all in the second table but its last line.

On 2026-12-07 both agents had already requested a path's `%2C` as `,`, 3 of 3 each (AGEN-bazlvbok, one
host; agent-view-research access-and-blocklists/robots-parser-ports.md, "Hex case of `%7B` and
`%2B`").

**For a site owner:** a rule with the plain character closes a page to both agents; a `$` at the end
of a rule is an anchor, so write `$*` there. `+` and `;` need
two rules, one for each spelling. A `*` in a rule is a wildcard, which matches both spellings.

<a id="what-gemini-does"></a>

## What Gemini does

Added 2027-01-01 (#273). Gemini's `GoogleAgent-URLContext`, through the Gemini API's `url_context` tool
(`gemini-3.5-flash-lite`), on the same three test hosts: 1 January 2027, 09:32 to 09:37 UTC, 77 URLs in
78 calls. 60 of the answers are about a page that exists, 58 of them on two of the hosts and two controls
on the third; the other pages show the request alone.
The same questions on 2 January 2027 gave the same answers. Two more on that date were about the dot.

Before it compares a URL with a rule, Gemini writes an escaped letter, digit, `-`, `.`, `_` or `~` as the plain
character, and the hex digits of other escapes in upper case. Then it compares as Google's matcher does.
This gives all 60 answers; the URL as given gives 53. The seven:

| Rule | URL | Gemini (OBSERVED) |
|---|---|---|
| `/p/page.html` | `/p/p%61ge.html` | refused |
| `/a/semi-;x.html` | `/a/semi%2D;x.html` | refused |
| `/a/colon-:x.html` | `/a/col%6Fn-:x.html` | refused |
| `/p/q?x=1` | `/p/q?x=%31` | refused |
| `/p/q?x=1` | `/p/%71?x=1` | refused |
| `/b/comma-%2Cx.html` | `/b/comma-%2cx.html` | refused |
| `/b/comma?x=a%2Cb` | `/b/comma?x=a%2cb` | refused |

**The dot, 2 January 2027 only.** `/p/page%2ehtml` was requested as `/p/page.html`, which exists, and
refused under `Disallow: /p/page.html`, twice (OBSERVED). `/ok/page%2ehtml`, which no rule stops, was requested
as `/ok/page.html` and opened.

It does none of what the section above describes for a query or for `$ * : , ;`: an escape and its plain
character stay apart, in a path (asked for `; : , +`) and in a query (asked for `; : , $ + *`), and it
doesn't sort a query or drop a bare name: `Disallow: /p/q?x=1` stops `/p/q?x=1&a=1` and not
`/p/q?a&x=1`. It requests repeats and empty values as given; that it compares them so is INFERRED (the
two answers on a repeated name would also fit a check that keeps the first value).

**The request** shows the same in a path. In a query it doesn't: `?x=%31` was sent as given and still
refused by the rule with `?x=1`. A `'` and an `é` in a query were sent as `%27` and `%C3%A9`; no rule
showed what is compared, so the reader leaves both as given.

**What the reader does with it:** `uppercase_escapes`, `decode_path_dot`, `decode_path_unreserved` and
`decode_query_unreserved`. The second and the last are new in the catalog and no other reader has them.

**What is not known**

- The upper case of any escape but `%2c`: INFERRED. The note of a row says so.
- The check for an escaped digit, `_` or `~` in a path, and for anything but a digit in a query: INFERRED.
- An escaped dot written `%2E`, or in a query: not asked, decoded as `%2e` in a path is, INFERRED. The note of
  a row says so.
- A dot segment written with an escape (`/a/%2e%2e/b`): not asked. It stays an escape, the reader takes no
  folder step, and the note names it.
- A rule that holds an escaped letter, digit, `-`, `.`, `_` or `~`: not asked. The rule stays as it is, as
  Google's matcher reads it. So `Disallow: /p%61ge` stops neither `/page` nor, since this step, `/p%61ge`.
- A letter outside ASCII in a path: the one question got no fetch. A raw one stays raw, an escaped one
  escaped.
- A `/` at the end of a path: not asked, kept.
- The Gemini app and gemini.google.com: not asked.

## Per reader

| Reader | Matcher | Documents | Code | Live |
|---|---|---|---|---|
| `google` | google | Google robots.txt specification: not checked (needs network) | TESTED (this file): as written; rule hex upper-cased | Googlebot: OBSERVED, one host, December 2026, a `%24` rule does not match a raw `$`, and a raw `$` rule does not match `%24`; `%2A` against a raw `*`, and a lone `%`: inconclusive. Search Console's live test (Google Inspection Tool smartphone): OBSERVED, one host, 2026-12-26, a lone `%` is a plain `%` ("A lone `%`", below); other reserved octets there: not tested. |
| `bing` | bing | Bing documentation: not checked (needs network) | TESTED (this file): as written; rule hex upper-cased | Bing Webmaster robots.txt Tester: OBSERVED (tester, submitted), bingbot and adidxbot, 2026-07-20 and 2026-07-22: `/mp-%$` disallows `/mp-%` and not `/mp-%25`, and `/ez-%2A$` disallows `/ez-%2A` and not `/ez-anything`. Other reserved octets there: not tested. URL Inspection: not tested. bingbot: OBSERVED, one host, December 2026, a `%2A` rule does not match a raw `*`, and a `%24` rule does not match a raw `$`; lone `%`: no evidence. |
| `yandex` | yandex | Yandex documentation: not checked (needs network) | TESTED (this file): rule as written; target hex upper-cased, unreserved escapes decoded (robotstxtyandex 0.3.0) | Yandex robots.txt analyzer (editor): OBSERVED (tester, submitted) Y7, in the matrix: a `%2F` rule prohibits `%2F` and not `/` (s1, s2), and prohibits `%2f` (s4). Since robotstxtyandex 0.3.0 the backend agrees on all three: it upper-cases the target's escapes, as the analyzer does. Lone `%`, 2026-07-14, one date: the rule `/p19/literal/%$` leaves `/p19/literal/%25` allowed; for a target with a raw lone `%` the analyzer shows no answer. Any reserved octet other than `/`, and the served file: not tested. YandexBot: Figure 6 and lone `%`, no evidence. |
| `claude` | google | Anthropic documentation: not checked (needs network) | As `google`, after the reader's URL steps. TESTED in the matrix's rows (h1 to h4 and s4, x1 to x5, x6 to x8) and, for the escapes in a path, in `tests/testthat/test-ai-reader-escapes.R`. | Claude-User, 2026-12-31 and 2027-01-01, two hosts: OBSERVED, [above](#what-claude-user-and-chatgpt-user-do). Claude-User, API, one host, 2026-12-07 (AGEN-bazlvbok): OBSERVED that the case of `%7B` did not matter in the rule or the URL, that lower-case escapes were sent upper case, and that `%2C` was requested as `,`. ClaudeBot: not tested. |
| `chatgpt` | google | OpenAI documentation: not checked (needs network) | As `google`, after the reader's URL steps. TESTED in the matrix's rows (h1 to h4 and s4, x6 to x8) and, for the escapes in a path, in `tests/testthat/test-ai-reader-escapes.R`. | ChatGPT-User, 2026-12-31 and 2027-01-01, two hosts: OBSERVED, [above](#what-claude-user-and-chatgpt-user-do). ChatGPT-User, Responses API, one host, 2026-12-07 (AGEN-bazlvbok): OBSERVED that lower-case escapes were sent upper case, after the model's call (before or after the robots.txt check unknown), and that `%2C` was requested as `,`; the case of `%7B` did not matter in the rule or the URL (OBSERVED, inconclusive on the strict reading, which drops API refusals of unconfirmed wording). GPTBot, OAI-SearchBot: not tested. |
| `gemini` | google | Google documentation: not checked (needs network) | As `google`, after the reader's URL steps. TESTED in `tests/testthat/test-ai-reader-gemini.R`. | GoogleAgent-URLContext, Gemini API, 2027-01-01 and 2027-01-02, two hosts: OBSERVED, [above](#what-gemini-does). |
| `rfc9309` | rfc9309 | RFC 9309, RFC 3986: quoted above | TESTED (`tests/testthat/test-matcher-rules.R`, since ROBO-tcgppljp, 2026-12-04): as written on both sides under `p` (`reserved_class = as_written`, [rfc9309-matcher.md](rfc9309-matcher.md), D5), hex case ignored; Figure 6 as the spec says, which stands after the crawler logs of December 2026 (ROBO-yzkpvkfg, #69); the lone `%` as written since 2026-12-26 (`lone_percent`, #126). A row they move is `choice` with `reserved_class` or `lone_percent` in `rfc9309_basis_points`. | n/a |

The tester readings on record are in the matrix's
[per-reader cases](target-encoding-matrix.md#the-cases). Y7 (Yandex analyzer, submitted body) is
the only one that touches a reserved octet, and only `/`: OBSERVED, a `%2F` rule prohibits `%2F`
and not `/` (s1, s2), and prohibits `%2f` (s4). The yandex backend answered `A` on s4 until
robotstxtyandex 0.3.0, which upper-cases the target's escapes (Y7, ROBO-polznjqh); it now agrees
with the analyzer on all three, as this file's [ctrl] `%2F` against `%2f` cell shows. B3 (Bing,
non-ASCII) touches no reserved octet. No tester reading covers a reserved octet other than `/`,
or any reserved octet in the query.

## What this means for D5

- The code layer is consistent with D5's `as_written` reading in every position: all three
  backends keep a reserved octet and its escape apart, in the path and in the query, and none
  classes octets by position as `figure4_data` or `figure4_delimiter` would. The reason
  `reserved_class` gives for its `p` ([rfc9309-matcher.md](rfc9309-matcher.md) 4.5), that
  `as_written` "is how Google's matcher reads them", holds for the vendored parser.
- It does not confirm D5. D5 is about RFC 9309 and what the engines do live, and the documents
  and the live layer are held. The verdict comment on ROBO-tcgppljp waits for them.
- Two findings next to D5:
  - **Figure 6.** rfc9309-matcher.md 3.2 fixes "a raw `*` or `$` in the target is compared as
    `%2A` or `%24`". No backend does that (cases "Figure 6, row 1" and "row 2"), Google's parser
    included. A differential of the rfc9309 matcher against the google backend will show it.
    The crawlers agree with the backends where the log answers: Bingbot fetched `/a/file-*.html`
    past the rule `/a/file-%2A.html`, and Bingbot and Googlebot fetched `/b/foo-$` past the rule
    `/b/foo-%24` (`rl300`, December 2026).
  - **A lone `%`.** The rfc9309 matcher first encoded a `%` without two hex digits as `%25`, so the
    rule `/e/%$` matched the target `/e/%25`. Every backend answers `A` (case "Lone `%`"). Both
    testers agree with the backends: Bing's leaves `/mp-%25` allowed under `/mp-%$`, for two crawlers
    on two dates (robotstxt-cpp-bing, `corpus/observations/bingbot-special-v1/REPORT.md` and its
    replication), and Yandex's leaves `/p19/literal/%25` allowed under `/p19/literal/%$`, on one
    (robotstxtyandex, `docs/GOOGLE_YANDEX_PERCENT_DIFFERENTIAL_2026-07-14.md`). GoogleOther fetched
    `/d/%25` past the rule `/d/%$` on 2026-12-13, but its host is not proven readable. Search
    Console's live test agrees (Google Inspection Tool smartphone, one host, 2026-12-26): under
    `Disallow: /d/%$` it fetched `/d/%25` and called `/d/%` blocked by robots.txt, and under
    `Disallow: /e/%25$` it called `/e/%25` blocked; a control under a plain `Disallow: /p/` was
    blocked too. That is one date and one tool, not Googlebot. So no engine seen so far reads a
    lone `%` as `%25`. The logs of Google's and Bing's crawlers, last read on 2026-12-31, do not
    settle it. Since
    2026-12-26 the matcher agrees: the `%` stays as written, and `%25` is the other reading of the
    point `lone_percent` (#126).

## Reproducing

```sh
Rscript -e "devtools::test('.', filter = 'reserved-escapes')"
```

The test holds every TESTED cell of this file. The `"rfc3986"` and `"whatwg"` whole-grid reruns
were done with the test's grid under the other mode and are not scripted; the pinned [pre] cells
stand for them.
