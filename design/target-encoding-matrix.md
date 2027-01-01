# Target URL encoding before matching: the matrix

Tracking: ROBO-tvcnkkdi. Date: 2026-11-23. Status: research and proposal. Nothing here changes an
evaluator answer: the proposal at the end waits for the maintainer (the ticket's decision gate).

The question is which spelling of a request target each engine matches against robots.txt, when
the same resource can be written with raw non-ASCII, escapes of either case, `%2F` or `/`, `%7E`
or `~`, a raw space or `%20`, a backslash, or a query the client re-serializes. The rule side is
researched elsewhere: [engine-disagreements.md](engine-disagreements.md) classes 6 and 11, and
[library-comparison.md](library-comparison.md) classes 13 to 16 and 20. This file covers the
target side, on all three engines (the owner's symmetry rule of 2026-11-19).

## Scope of this run

- **Delivered offline:** the vendored matchers' source, vendor documentation already cited in
  `design/`, all three local backends under all three `url_normalization` modes, a localhost
  client survey re-run on 2026-11-23, and the tester observations already on record (Y4, Y7, B3,
  ROBO-bpywsjwv, 2026-11-13).
- **Not delivered here:** new Bing or Yandex tester captures. They belong to the sibling capture
  protocols (Bing: BING-snztgvmf, BING-mabpuxza; Yandex: YDX-vakiowhn). Every tester cell with no
  evidence says `not tested: <owner issue>`.
- **Not delivered here:** crawler observations. [The crawler-request probe](#crawler-request-probe-for-robo-oxfpgdrx)
  specifies the fixtures. None of them was served up to 2026-12-24, so every crawler cell says
  `no evidence`. What the crawlers did on ROBO-oxfpgdrx's other hosts is in
  [crawler readings through 2026-12-24](#crawler-readings-through-2026-12-24).
- **Out of scope:** changing vendored matchers (sibling projects), the rule-side validator
  warnings (ROBO-wrlaufai, ROBO-ovgfyowt), and a stray `%` (ROBO-rswdwrnp, commit cb4221d).
- **Added 2026-11-29 (ROBO-qktwitkk):** [per-reader target handling for 0.4.0](#per-reader-target-handling-for-040-robo-qktwitkk),
  the cases the `bing`, `yandex`, `claude` and `chatgpt` readers act on, with each channel's
  reading and its tier, from evidence already collected. Its crawler cells read `no evidence
  (crawler)`.

## Evidence labels

- **OBSERVED**: a vendor tool's result on a submitted body (Yandex Webmaster's robots.txt
  analysis, the Bing Webmaster robots.txt Tester), or a live crawler's request. Tester results are
  the tester's reading of a submitted body, not crawler behavior.
- **TESTED**: run here, on this machine: the local backends through `robots_evaluate_text_v1()`,
  or a client against a loopback listener.
- **INFERRED**: read from vendored source or vendor documentation, not run.

A local backend result says what this package's backend does. It does not establish what the
engine's live crawler requests or compares.

## Three mechanisms, kept apart

A target passes three stages before a rule is compared with it. The matrix keeps them apart.

1. **External preprocessing**, `url_normalization` in `evaluate_rows_v1()`
   ([ADR 0002](adr/0002-evaluator-url-preprocessing.md)). `"none"` passes the input byte for
   byte. `"rfc3986"` removes dot segments (RFC 3986 §5.2.4) and changes no encoding; an input
   that is not a valid RFC 3986 URI is still evaluated, and `url_preprocessing_note` says why it
   is invalid. `"whatwg"` is the WHATWG URL Standard serialization through `rurl`: it encodes a
   raw space and raw non-ASCII as upper-case UTF-8 escapes, reads `\` as `/`, escapes `'` in a
   query, and removes `%2e` dot segments. It never changes the case of an escape the input
   already has. The result's `matcher_url` column is the stage's output.
2. **Adapter extraction**: the backend's request-target extractor
   (`google_request_target_v1()`, `yandex_extract_request_target()`,
   `bing_extract_request_target()`). Each is byte-transparent on a UTF-8 input (`BI-V2-TARGET`;
   [robotstxtyandex-integration-v1-spec.md](robotstxtyandex-integration-v1-spec.md), "preserve
   percent-escape case, literal Unicode boundary bytes"). A locale effect sat here for Bing and
   Yandex, fixed by ROBO-eaeawkwc; Google's target keeps it; see
   [Adapter extraction](#adapter-extraction-an-unmarked-url-under-lc_allc).
3. **Backend-internal matching**, INFERRED from the vendored source:
   - Google (`src/robots.cc`): `MaybeEscapePattern` escapes a rule's non-ASCII bytes as
     upper-case `%HH` and upper-cases the rule's existing escapes. The target is compared as
     given; `src/robots.h` documents that it "must be %-encoded according to RFC3986", so the
     matcher assumes the caller has done it. Nothing is decoded on either side.
   - Bing (`src/vendor/robotstxtbing/src/matcher.h`, `compile_pattern`): a rule's `%HH` has its
     two hex digits upper-cased; nothing is decoded; raw bytes are compared as bytes; the target
     is "verbatim". Since robotstxtbing 0.2.0 (`src/candidate_rules.cpp`, BING-yhfmjkuj), a rule
     that holds the raw UTF-8 of a member of the measured inert set (U+00A0 to U+00FF, five C1
     controls, six combining marks including U+0301) matches nothing; other raw non-ASCII rules,
     Cyrillic and CJK among them, still match a raw target.
   - Yandex (`src/vendor/robotstxtyandex/src/access_matcher.h`, `NormalizeRequestTarget`, since
     robotstxtyandex 0.3.0): the target is normalized as the analyzer reads it (Y4, Y7). Each byte
     `>= 0x80` becomes an upper-case `%HH`, an escape of an RFC 3986 unreserved character is
     decoded, and every other escape is upper-cased. Rules are never normalized, so a rule with a
     raw non-ASCII byte, an unreserved escape or a lower-case escape matches nothing.

## The local matrix (TESTED)

One unchanged body, 42 target spellings, 3 modes, 3 backends: 378 cells, each decided, refused
or failed as shown. Generated on 2026-11-23, R 4.6.2, from a tree that is robotstxtr commit
4598ada (main) plus the two files this research adds: this document and its script,
`data-raw/target-encoding-matrix.R`. They change no package code, so the code under test is
4598ada's. Regenerated on 2026-12-06 (ROBO-jtsmzesl) with robotstxtbing 0.2.0 and
robotstxtyandex 0.3.0 vendored, in place of 0.1.0 and 0.2.0: the bing r1 and c1 cells changed,
and the yandex r1, r2, r6, r8, c1, y1, j1, t2, t3 and q3 cells (h1, h3 and s4 had been corrected
by hand the same day); the google columns did not. Regenerated again on 2026-12-07 at
robotstxtyandex 0.3.1, and on 2026-12-12 (ROBO-tnbhhzvk) at 0.4.0: each time only the yandex
revision line changed. The same held on 2026-12-13 (ROBO-tteivedo) at robotstxtbing 0.3.0: only the
bing revision line changed. And on 2026-12-24 at robotstxtbing 0.4.0 and robotstxtyandex 0.5.0
(#86, #93) only the two revision lines changed, and on 2026-12-31 at robotstxtyandex 0.6.0 (#203)
only the yandex one.
The WHATWG snapshot is the one `rurl` 3.1.0.9000 implements; `rurl` does
not publish the Standard's commit it follows, so the implementation version is the pin. Under
`"whatwg"` the encoding of a space and of non-ASCII differs between `rurl` 3.0.1, 3.1.0 and its main branch
([ADR 0002](adr/0002-evaluator-url-preprocessing.md) §6), so the `whatwg` columns hold for
3.1.0.9000 only. The block between the markers is the script's output, byte for byte.

<!-- matrix:begin -->

Generated by `data-raw/target-encoding-matrix.R`.

- robotstxtr 0.3.1.9000; rurl 3.1.0.9000
- google backend: `google-robotstxt-22b355ff855419e6a3ff8ff09c0ad7fdb17116f9`
- bing backend: `robotstxtbing/0.5.0+payload.14bcfdfa3306371481d3c5cf88047ce3bc85b4b8;contract=robotstxtbing-v2;contract-rev=0.5.0;parser=0.5.0;bingbot=bingbot-2026-12-26.1;adidxbot=adidxbot-2026-12-26.1;manifest=c5e278e730fc9e16860deb36a23d84cc5b4ec88e8c0a7765e859edd342033d07`
- yandex backend: `robotstxtyandex/0.6.0+payload.a3599b02aede046ccb73ab7c28dc074ccc510def;profile=yandex-0.4.0;corpus=d2a7221856e920c2e7a5f4c8f3c351de63a01d98;evidence=1273056693f01011f7d051f2101fb4e9d63a0e406b5852ba596f246e755955e7;profile-source=d2a7221856e920c2e7a5f4c8f3c351de63a01d98`
- tokens: `Googlebot` (google), `bingbot` (bing), `Yandex` (yandex); ruleset = backend

Body (`User-agent: *` group; line numbers as the matchers report them):

| Line | Bytes |
|---|---|
| 1 | `User-agent:<20>*` |
| 2 | `Disallow:<20>/r/caf<C3><A9>` |
| 3 | `Disallow:<20>/e/caf%C3%A9` |
| 4 | `Disallow:<20>/c/cafe<CC><81>` |
| 5 | `Disallow:<20>/y/<D0><BA><D0><B0><D1><82>` |
| 6 | `Disallow:<20>/j/<E8><B7><AF>` |
| 7 | `Disallow:<20>/h/a%3Cb` |
| 8 | `Disallow:<20>/l/a%3cb` |
| 9 | `Disallow:<20>/s/a%2Fb` |
| 10 | `Disallow:<20>/p/a/b` |
| 11 | `Disallow:<20>/t/~joe` |
| 12 | `Disallow:<20>/u/%7Ejoe` |
| 13 | `Disallow:<20>/w/a%20b` |
| 14 | `Disallow:<20>/v/a<20>b` |
| 15 | `Disallow:<20>/k/` |
| 16 | `Disallow:<20>/d/a%252eb` |
| 17 | `Disallow:<20>/b/a/` |
| 18 | `Disallow:<20>/B/a\b` |
| 19 | `Disallow:<20>/q?k=a%20b` |
| 20 | `Disallow:<20>/q?a='x'` |
| 21 | `Disallow:<20>/q?n=caf%C3%A9` |

Target the matcher reads, per mode (the backend does not change it). `none` is the input as given.

| Id | Spelling | Input path | rfc3986 | whatwg |
|---|---|---|---|---|
| r1 | raw Latin-1 range, raw rule | `/r/caf<C3><A9>` | `/r/caf<C3><A9>` (not a valid RFC 3986 URI: raw non-ASCII) | `/r/caf%C3%A9` (WHATWG URL serialization changed the URL) |
| r2 | raw Latin-1 range, escaped rule | `/e/caf<C3><A9>` | `/e/caf<C3><A9>` (not a valid RFC 3986 URI: raw non-ASCII) | `/e/caf%C3%A9` (WHATWG URL serialization changed the URL) |
| r3 | upper escape, raw rule | `/r/caf%C3%A9` | `/r/caf%C3%A9` | `/r/caf%C3%A9` |
| r4 | upper escape, escaped rule | `/e/caf%C3%A9` | `/e/caf%C3%A9` | `/e/caf%C3%A9` |
| r5 | lower escape, raw rule | `/r/caf%c3%a9` | `/r/caf%c3%a9` | `/r/caf%c3%a9` |
| r6 | lower escape, escaped rule | `/e/caf%c3%a9` | `/e/caf%c3%a9` | `/e/caf%c3%a9` |
| r7 | mixed escape, raw rule | `/r/caf%C3%a9` | `/r/caf%C3%a9` | `/r/caf%C3%a9` |
| r8 | mixed escape, escaped rule | `/e/caf%C3%a9` | `/e/caf%C3%a9` | `/e/caf%C3%a9` |
| c1 | raw combining mark | `/c/cafe<CC><81>` | `/c/cafe<CC><81>` (not a valid RFC 3986 URI: raw non-ASCII) | `/c/cafe%CC%81` (WHATWG URL serialization changed the URL) |
| c2 | escaped combining mark | `/c/cafe%CC%81` | `/c/cafe%CC%81` | `/c/cafe%CC%81` |
| c3 | precomposed form of a combining rule | `/c/caf<C3><A9>` | `/c/caf<C3><A9>` (not a valid RFC 3986 URI: raw non-ASCII) | `/c/caf%C3%A9` (WHATWG URL serialization changed the URL) |
| y1 | raw Cyrillic | `/y/<D0><BA><D0><B0><D1><82>` | `/y/<D0><BA><D0><B0><D1><82>` (not a valid RFC 3986 URI: raw non-ASCII) | `/y/%D0%BA%D0%B0%D1%82` (WHATWG URL serialization changed the URL) |
| y2 | escaped Cyrillic | `/y/%D0%BA%D0%B0%D1%82` | `/y/%D0%BA%D0%B0%D1%82` | `/y/%D0%BA%D0%B0%D1%82` |
| j1 | raw CJK | `/j/<E8><B7><AF>` | `/j/<E8><B7><AF>` (not a valid RFC 3986 URI: raw non-ASCII) | `/j/%E8%B7%AF` (WHATWG URL serialization changed the URL) |
| j2 | escaped CJK | `/j/%E8%B7%AF` | `/j/%E8%B7%AF` | `/j/%E8%B7%AF` |
| h1 | lower ASCII escape, upper rule | `/h/a%3cb` | `/h/a%3cb` | `/h/a%3cb` |
| h2 | upper ASCII escape, upper rule | `/h/a%3Cb` | `/h/a%3Cb` | `/h/a%3Cb` |
| h3 | lower ASCII escape, lower rule | `/l/a%3cb` | `/l/a%3cb` | `/l/a%3cb` |
| h4 | upper ASCII escape, lower rule | `/l/a%3Cb` | `/l/a%3Cb` | `/l/a%3Cb` |
| s1 | %2F target, %2F rule | `/s/a%2Fb` | `/s/a%2Fb` | `/s/a%2Fb` |
| s2 | / target, %2F rule | `/s/a/b` | `/s/a/b` | `/s/a/b` |
| s3 | %2F target, / rule | `/p/a%2Fb` | `/p/a%2Fb` | `/p/a%2Fb` |
| s4 | lower %2f target, %2F rule | `/s/a%2fb` | `/s/a%2fb` | `/s/a%2fb` |
| t1 | ~ target, ~ rule | `/t/~joe` | `/t/~joe` | `/t/~joe` |
| t2 | %7E target, ~ rule | `/t/%7Ejoe` | `/t/%7Ejoe` | `/t/%7Ejoe` |
| t3 | %7e target, ~ rule | `/t/%7ejoe` | `/t/%7ejoe` | `/t/%7ejoe` |
| t4 | ~ target, %7E rule | `/u/~joe` | `/u/~joe` | `/u/~joe` |
| w1 | raw space, %20 rule | `/w/a<20>b` | `/w/a<20>b` (not a valid RFC 3986 URI: raw space) | `/w/a%20b` (WHATWG URL serialization changed the URL) |
| w2 | %20, %20 rule | `/w/a%20b` | `/w/a%20b` | `/w/a%20b` |
| w3 | raw space, raw-space rule | `/v/a<20>b` | `/v/a<20>b` (not a valid RFC 3986 URI: raw space) | `/v/a%20b` (WHATWG URL serialization changed the URL) |
| w4 | %20, raw-space rule | `/v/a%20b` | `/v/a%20b` | `/v/a%20b` |
| d1 | double encoding, control | `/d/a%252eb` | `/d/a%252eb` | `/d/a%252eb` |
| d2 | double-encoded dot segment | `/d/%252e%252e/k/x` | `/d/%252e%252e/k/x` | `/d/%252e%252e/k/x` |
| d3 | single-encoded dot segment | `/d/%2e%2e/k/x` | `/d/%2e%2e/k/x` | `/k/x` (WHATWG URL serialization changed the URL) |
| b1 | backslash, / rule | `/b/a\b` | `/b/a\b` (not a valid RFC 3986 URI: backslash) | `/b/a/b` (WHATWG URL serialization changed the URL) |
| b2 | backslash, backslash rule | `/B/a\b` | `/B/a\b` (not a valid RFC 3986 URI: backslash) | `/B/a/b` (WHATWG URL serialization changed the URL) |
| q1 | query raw space | `/q?k=a<20>b` | `/q?k=a<20>b` (not a valid RFC 3986 URI: raw space) | `/q?k=a%20b` (WHATWG URL serialization changed the URL) |
| q2 | query apostrophe | `/q?a='x'` | `/q?a='x'` | `/q?a=%27x%27` (WHATWG URL serialization changed the URL) |
| q3 | query raw non-ASCII | `/q?n=caf<C3><A9>` | `/q?n=caf<C3><A9>` (not a valid RFC 3986 URI: raw non-ASCII) | `/q?n=caf%C3%A9` (WHATWG URL serialization changed the URL) |
| k1 | plain ASCII control | `/k/x` | `/k/x` | `/k/x` |
| k2 | plain ASCII control, no rule | `/z/x` | `/z/x` | `/z/x` |
| i1 | invalid UTF-8 byte (unmarked) | `/r/caf<E9>` | `/r/caf<E9>` (not a valid RFC 3986 URI: raw non-ASCII) | `/r/caf<E9>` (not a valid WHATWG URL: evaluated as given) |

Decision per backend and mode. `D:n` disallowed by line n, `A` allowed by default, otherwise the matcher status or the call error.

| Id | google none | google rfc3986 | google whatwg | bing none | bing rfc3986 | bing whatwg | yandex none | yandex rfc3986 | yandex whatwg |
|---|---|---|---|---|---|---|---|---|---|
| r1 | A | A | D:2 | A | A | A | A | A | A |
| r2 | A | A | D:3 | A | A | D:3 | D:3 | D:3 | D:3 |
| r3 | D:2 | D:2 | D:2 | A | A | A | A | A | A |
| r4 | D:3 | D:3 | D:3 | D:3 | D:3 | D:3 | D:3 | D:3 | D:3 |
| r5 | A | A | A | A | A | A | A | A | A |
| r6 | A | A | A | A | A | A | D:3 | D:3 | D:3 |
| r7 | A | A | A | A | A | A | A | A | A |
| r8 | A | A | A | A | A | A | D:3 | D:3 | D:3 |
| c1 | A | A | D:4 | A | A | A | A | A | A |
| c2 | D:4 | D:4 | D:4 | A | A | A | A | A | A |
| c3 | A | A | A | A | A | A | A | A | A |
| y1 | A | A | D:5 | D:5 | D:5 | A | A | A | A |
| y2 | D:5 | D:5 | D:5 | A | A | A | A | A | A |
| j1 | A | A | D:6 | D:6 | D:6 | A | A | A | A |
| j2 | D:6 | D:6 | D:6 | A | A | A | A | A | A |
| h1 | A | A | A | A | A | A | D:7 | D:7 | D:7 |
| h2 | D:7 | D:7 | D:7 | D:7 | D:7 | D:7 | D:7 | D:7 | D:7 |
| h3 | A | A | A | A | A | A | A | A | A |
| h4 | D:8 | D:8 | D:8 | D:8 | D:8 | D:8 | A | A | A |
| s1 | D:9 | D:9 | D:9 | D:9 | D:9 | D:9 | D:9 | D:9 | D:9 |
| s2 | A | A | A | A | A | A | A | A | A |
| s3 | A | A | A | A | A | A | A | A | A |
| s4 | A | A | A | A | A | A | D:9 | D:9 | D:9 |
| t1 | D:11 | D:11 | D:11 | D:11 | D:11 | D:11 | D:11 | D:11 | D:11 |
| t2 | A | A | A | A | A | A | D:11 | D:11 | D:11 |
| t3 | A | A | A | A | A | A | D:11 | D:11 | D:11 |
| t4 | A | A | A | A | A | A | A | A | A |
| w1 | A | A | D:13 | A | A | D:13 | A | A | D:13 |
| w2 | D:13 | D:13 | D:13 | D:13 | D:13 | D:13 | D:13 | D:13 | D:13 |
| w3 | D:14 | D:14 | A | D:14 | D:14 | A | D:14 | D:14 | A |
| w4 | A | A | A | A | A | A | A | A | A |
| d1 | D:16 | D:16 | D:16 | D:16 | D:16 | D:16 | D:16 | D:16 | D:16 |
| d2 | A | A | A | A | A | A | A | A | A |
| d3 | A | A | D:15 | A | A | D:15 | A | A | D:15 |
| b1 | A | A | D:17 | A | A | D:17 | A | A | D:17 |
| b2 | D:18 | D:18 | A | D:18 | D:18 | A | D:18 | D:18 | A |
| q1 | A | A | D:19 | A | A | D:19 | A | A | D:19 |
| q2 | D:20 | D:20 | A | D:20 | D:20 | A | D:20 | D:20 | A |
| q3 | A | A | D:21 | A | A | D:21 | D:21 | D:21 | D:21 |
| k1 | D:15 | D:15 | D:15 | D:15 | D:15 | D:15 | D:15 | D:15 | D:15 |
| k2 | A | A | A | A | A | A | A | A | A |
| i1 | A | A | A | A | A | A | A | A | A |

<!-- matrix:end -->

### What the local matrix shows

Every row is one target against the one body above. Line numbers refer to that body.

- **Raw non-ASCII** (r1, r2, c1, y1, j1). `"rfc3986"` hands the bytes over as `"none"` does, with
  the note `not a valid RFC 3986 URI: raw non-ASCII`. Google never matches a raw target, because
  `MaybeEscapePattern` turns every rule's non-ASCII into `%HH`. Bing matches it only against a
  raw rule outside its inert set (y1 `D:5`, j1 `D:6`); the `café` and combining-mark rules are
  inert (r1, c1 `A` in every mode). Yandex writes the target's bytes as upper-case `%HH` in
  every mode, so the raw target matches the escaped rule (r2 `D:3`) and no raw rule (r1, c1, y1,
  j1 `A`). `"whatwg"` escapes the target in upper case, which moves Google and Bing in opposite
  directions: Google now matches the raw rule (r1 `D:2`), Bing stops matching it (y1, j1 `A`),
  and all three match the escaped rule (r2 `D:3`). Both change directions occur.
- **Escape case of non-ASCII** (r3 to r8). No mode changes the case of an escape the input
  already has, so the three columns of each backend agree. An upper-case target matches an
  upper-case rule on every backend (r4). On Google and Bing a lower-case or mixed-case target
  matches nothing (r5 to r8); Yandex upper-cases the target's escapes, so r6 and r8 match the
  upper-case rule (`D:3`) and r5 and r7 still miss the raw one. Google alone matches an
  upper-case target against a raw rule (r3).
- **Unicode normalization** (c3). No backend and no mode folds `e` + U+0301 into U+00E9: the
  precomposed target misses the combining rule everywhere. It is the changed-form,
  equal-decision control: `"whatwg"` rewrites it and every cell stays `A`.
- **ASCII escape case** (h1 to h4). Google and Bing upper-case the rule's escape, so a
  lower-case rule matches the upper-case target (h4 `D:8`) and not its own spelling (h3 `A`).
  Yandex keeps the rule's case and upper-cases the target's escapes (Y7), so a lower-case rule
  matches nothing (h3, h4 `A`) and a lower-case target matches the upper-case rule (h1 `D:7`). On
  Google and Bing a lower-case target never matches an upper-case rule (h1 `A`).
- **`%2F` and `/`** (s1 to s4). No backend decodes `%2F`. Google and Bing keep the target's
  escape case (s4 `A`); Yandex upper-cases it (s4 `D:9`). This is what RFC 9309 §2.2.2 asks for a
  reserved character, apart from the case question.
- **`%7E` and `~`** (t1 to t4). Google and Bing decode no unreserved escape, so `%7E`, `%7e` and
  `~` are three different targets there. Yandex decodes the target's unreserved escapes and not
  the rule's: `%7E` and `%7e` match the `~` rule (t2, t3 `D:11`), and the `%7E` rule matches
  nothing (t4 `A`). RFC 9309 §2.2.2 decodes an escaped unreserved character before comparing, so
  on t2 to t4 Google and Bing depart from the RFC reading, which would disallow, and Yandex
  departs on t4 (the Google side is catalog `esc-pct7e-rule-tilde-url` and
  `esc-tilde-rule-pct7e-url`).
- **Space** (w1 to w4). The mode decides, and the three backends agree in each mode. Under
  `"none"` and `"rfc3986"` a raw space matches only a raw-space rule; `"whatwg"` sends `%20`,
  which matches the `%20` rule (w1 `D:13`) and no longer the raw-space rule (w3 `A`).
- **Double encoding** (d1 to d3). `%252e` is never decoded in any mode (d2 `A` throughout). The
  single-encoded `%2e%2e` segment (d3) is removed only by `"whatwg"`, which is ADR 0002's dot-
  segment finding, kept here as a control.
- **Backslash** (b1, b2). `"whatwg"` reads `\` as `/` on a special scheme: b1 goes from `A` to
  `D:17`, b2 from `D:18` to `A`, on all three backends.
- **Query serialization** (q1 to q3). `"whatwg"` encodes a space, `'` and non-ASCII in the
  query. q2 is the disallow-to-allow direction: the rule written with `'` stops matching. Yandex
  escapes q3's raw bytes itself, so q3 is `D:21` in every mode.
  Library-comparison class 20 records the same `'` effect in `rs` and `js`.
- **Plain ASCII controls** (k1, k2). Unchanged in every mode and equal across backends.
- **Invalid UTF-8** (i1, the byte `E9` alone). Evaluated in every mode, never replaced:
  `"rfc3986"` records `raw non-ASCII`, and `"whatwg"` fails and falls back to the input with
  `not a valid WHATWG URL: evaluated as given` (ADR 0002 §6; under ADR 0002 §7 a decided row
  whose `"whatwg"` form fails has `preprocessing_disagreement` `TRUE`). No rule matches the lone
  byte.

### Adapter extraction: an unmarked URL under `LC_ALL=C`

The adapters' extractors take the URL through the `cpp11` boundary, which translates it to UTF-8
from the session's native encoding. Under `LC_ALL=C` the native encoding is ASCII, so an
unmarked URL (`Encoding()` is `"unknown"`) that holds UTF-8 bytes was translated to R's escape
text: before the fix below, for the bytes `/caf` `C3 A9`, `bing_extract_request_target()` and
`robotstxtr_extract_request_target_()` both returned R's escape text, the 12 ASCII characters
`/`, `c`, `a`, `f`, `<`, `c`, `3`, `>`, `<`, `a`, `9`, `>`. Those are characters, not the
`<HH>` byte notation the tables use. `matcher_url` still showed the
original bytes, while the backend read the escape text. The body goes the other way:
`text_body_bytes_v1()` keeps an unmarked body's bytes as written in the C locale
(`native_text_as_written()`). In a first run of the script with unmarked strings (a `\u` escape
parsed under `LC_ALL=C` came out unmarked), r1, c1, y1 and j1 went from `D` to `A` on the bing
and yandex backends under `"none"` and `"rfc3986"`. The UTF-8, `en_US.UTF-8` and `tr_TR.UTF-8`
runs were unaffected. The script now marks its strings UTF-8, and its output is the same in all
four locales. The extraction effect was not fixed by this research issue; it was filed
separately as ROBO-eaeawkwc.

Fixed 2026-11-29 (ROBO-eaeawkwc): `bing_extract_request_target()` and
`yandex_extract_request_target()`, the extractor `match_yandex_v1()` passes, mark an unmarked
URL UTF-8 before the boundary when the native encoding is UTF-8 or ASCII, the rule the body
follows (`url_native_as_utf8_v1()`, `native_text_as_written()`). Under `LC_ALL=C` both now read
`/caf` `C3 A9` for an unmarked URL, as in a UTF-8 locale, and `Disallow: /café` disallowed it
at robotstxtbing 0.1.0 and robotstxtyandex 0.2.0 (the test is now in
`tests/testthat/test-r-encoding-locale.R`).
At 0.2.0 and 0.3.0 that rule matches nothing on either backend, so the test now allows `/café`
in every locale and checks the decision on a U+4E2D path instead. A latin1-marked URL, an
unmarked URL in an 8-bit locale and a bytes-marked URL are handled as before. The raw native
routine `robotstxtr_extract_request_target_()` still translates. Google's target did too until
2026-12-25 (#119), when every matcher took that rule for the URL.

## Client survey (TESTED, localhost, 2026-11-23)

What each client puts in the request line for a URL typed in each spelling. A Node `net`
listener on 127.0.0.1 recorded the request-target bytes and answered `204`; each client was given
`http://127.0.0.1:8765` plus the path as UTF-8 command-line text. `=` means sent as typed;
`refused` means the client raised an error and sent nothing. Raw bytes are shown as `<HH>`.

Clients: curl 8.7.1 (the macOS system copy); libcurl 8.14.1-DEV through R `curl` 8.1.0; GNU
Wget 1.25.0; Python 3.15.2 `urllib.request`; Go 1.27.4 `net/http`; OpenJDK 21.0.13.1
`java.net.http.HttpClient` with `URI.create`; Node 26.13.1 `fetch`; Chrome 157.0.8103.79
headless (`--dump-dom`).

| Typed path | curl, libcurl | wget | Python | Go | Java | Node, Chrome |
|---|---|---|---|---|---|---|
| `/caf<C3><A9>` | `/caf%c3%a9` | `/caf%C3%A9` | refused | `/caf%C3%A9` | `/caf%C3%A9` | `/caf%C3%A9` |
| `/cafe<CC><81>` | `/cafe%cc%81` | `/cafe%CC%81` | refused | `/cafe%CC%81` | `/caf%C3%A9` | `/cafe%CC%81` |
| Cyrillic, CJK (raw) | lower-case escapes | upper-case escapes | refused | upper-case escapes | upper-case escapes | upper-case escapes |
| `/caf%C3%A9`, `/caf%c3%a9`, `/caf%C3%a9` | = | = | = | = | = | = |
| `/a%3cb`, `/a%2Fb`, `/%7Ejoe`, `/%7ejoe`, `/~joe` | = | = | = | = | = | = |
| `/a<20>b` | refused | `/a%20b` | refused | `/a%20b` | refused | `/a%20b` |
| `/a%20b`, `/a/%252e%252e/b` | = | = | = | = | = | = |
| `/a\b` | = | `/a%5Cb` | = | `/a%5Cb` | refused | `/a/b` |
| `/p?q=a<20>b` | refused | `/p?q=a%20b` | refused | = (raw space) | refused | `/p?q=a%20b` |
| `/p?a='x'` | = | = | = | = | = | `/p?a=%27x%27` |
| `/p?q=caf<C3><A9>` | = (raw bytes) | `/p?q=caf%C3%A9` | refused | = (raw bytes) | `/p?q=caf%C3%A9` | `/p?q=caf%C3%A9` |

Findings:

- No client changes the case of an escape it was given, and none decodes `%7E` or `%2F`. Escape
  case therefore reaches the server, and the matcher, as the link was written.
- Raw non-ASCII in the path is escaped by every client that sends it, in upper case except curl
  and libcurl (lower case, 8.7.1 and 8.14.1 alike). This confirms the ROBO-bnvdmdjr research note
  of 2026-11-19 (curl lower, wget, Go, Node and Chrome upper) and adds Java (upper) and Python
  (refuses).
- Java's `URI` normalizes `e` + U+0301 to U+00E9 (NFC) before escaping; no other client does.
- In the query, curl, libcurl and Go send raw non-ASCII bytes; Go even sends a raw space.
- Node `fetch` and Chrome send exactly the `"whatwg"` form in every row. wget and Go differ
  from it in the same two places, keeping `'` and sending `\` as `%5C` where it has `/`; Go
  also escapes raw bytes and a raw space (upper case) in the path only, sending both raw in the
  query.

The survey is of HTTP clients, not of crawlers. Which of these behaviors a crawler shares is the
probe's question 1.

## The engine matrix

One row per spelling family, one column per engine. The local-backend part of each cell names
the matrix rows above; `none`, `rfc3986` and `whatwg` are the modes. Google publishes no
URL-decision tester (Search Console's robots.txt report shows fetch status and parse problems, not
a decision for a URL), so every Google tester cell is `not testable`. Every crawler cell, on all
three engines, is `no evidence`: the probe's fixtures were not served up to 2026-12-24
([crawler readings](#crawler-readings-through-2026-12-24)).

| Spelling | Google | Bing | Yandex |
|---|---|---|---|
| Raw Latin-1 range (r1, r2) | INFERRED: rule escaped, target as given. TESTED: raw target matches nothing under none and rfc3986; whatwg matches both rules. Tester: not testable. | TESTED: the raw `café` rule is inert: r1 `A` in every mode; r2 `A` under none and rfc3986, `D:3` under whatwg. OBSERVED B3: raw rule matches nothing (r1 agrees in every mode); raw target not escaped (r2 `A` agrees under none, rfc3986). | TESTED: the raw target is escaped in upper case, the rule kept: r1 `A`, r2 `D:3` in every mode. OBSERVED Y4: raw rule matches nothing (r1 agrees); the tester escapes a raw target in upper case (r2 prohibited, agrees in every mode). |
| Combining mark (c1 to c3) | TESTED: as raw Latin-1; no NFC (c3). Tester: not testable. | TESTED: U+0301 is in the inert set, so c1 `A` in every mode; c2 `A`; no NFC. Tester: not tested: BING-snztgvmf. The served-file Tester reading of 2026-11-27 (U+0301 ignored) agrees on c1: see [per-reader target handling](#per-reader-target-handling-for-040-robo-qktwitkk). | TESTED: the raw target is escaped, the rule kept: c1, c2 `A` in every mode; no NFC. Tester: not tested: YDX-vakiowhn. |
| Cyrillic (y1, y2) | TESTED: y1 as r1, y2 `D:5` in every mode. Tester: not testable. | TESTED: y1 `D:5` under none and rfc3986, y2 `A`. OBSERVED (tester, submitted) for Bingbot and AdIdxBot, `bingbot-unicode-v1` and `adidxbot-unicode-v1` (raw rule `Disallow: /p20/cyrillic/п$`), independently reviewed and replicated on a second date (`-unicode-rep-v1`, BING-ntcgziyl Arm A): on that `п$` rule shape, the raw rule matches its raw target and neither escaped target, upper or lower case (y1 agrees under none and rfc3986, y2 in every mode). | TESTED: y1 and y2 `A` in every mode (raw rule). OBSERVED Y4 (`каталог`): raw rule matches neither target (y1, y2 agree). |
| CJK (j1, j2) | TESTED: as Cyrillic. Tester: not testable. | TESTED: as Cyrillic. Tester: not tested: BING-snztgvmf. | TESTED: as Cyrillic. Tester: not tested: YDX-vakiowhn. |
| Upper-case escape of non-ASCII (r3, r4) | TESTED: matches both rules (r3, r4 `D`). Tester: not testable. | TESTED: r3 `A`, r4 `D:3`. OBSERVED B3 controls: both agree. | TESTED: as Bing. OBSERVED Y4 control: both agree. |
| Lower-case escape of non-ASCII (r5, r6) | INFERRED: rule upper-cased, target not. TESTED: `A` everywhere. Tester: not testable. | TESTED: `A` everywhere. OBSERVED B3 control: `%C3%A9` rule does not match `%c3%a9` (agrees). | TESTED: target escapes upper-cased: r5 `A`, r6 `D:3` in every mode. OBSERVED Y4 control: `%C3%A9` rule prohibits `%c3%a9` (r6 agrees). |
| Mixed-case escape (r7, r8) | TESTED: `A` everywhere. Tester: not testable. | TESTED: `A` everywhere. Tester: not tested: BING-snztgvmf / BING-mabpuxza (its escapes were all upper case or all lower case). | TESTED: target escapes upper-cased: r7 `A`, r8 `D:3` in every mode, as Y7 predicted. Tester: not tested: YDX-vakiowhn. |
| ASCII escape case, `%3c` (h1 to h4) | INFERRED and TESTED: rule upper-cased; h2, h4 `D`; h1, h3 `A`. Tester: not testable. | TESTED: as Google. OBSERVED rule side (class 11, `body-sr2-bingbot-hexcase-*`): rule upper-cased, agrees. OBSERVED target side, on `%2F` and `%3F`: the target is read as written. An upper-case target is blocked under either rule (h2, h4) and a lower-case one under neither (h1, h3); all agree. Units `encoded-slash-positive`, `encoded-slash-hexcase-positive`, `hexcase-nonslash-*` and `hexcase-pattern-lower-*` ([B8](#the-bing-escape-units-b8)). | TESTED: target escapes upper-cased, rule as written; h1, h2 `D`; h3, h4 `A`. OBSERVED Y7: h1 prohibited, h2 agrees, h3 allowed, h4 agrees (all agree). |
| `%2F` and `/` (s1 to s4) | TESTED: only s1 `D`; INFERRED: never decoded (library-comparison class 13). Tester: not testable. | TESTED: as Google. OBSERVED [B8](#the-bing-escape-units-b8): `/es-a%2Fb$` blocks `/es-a%2Fb` (`encoded-slash-positive`, s1) and allows `/es-a/b` (`encoded-slash-negative`, s2) and `/es-a%2fb` (`encoded-slash-hexcase-positive`, s4); all agree. s3, a plain rule with an escaped URL: not tested: BING-mabpuxza (#210). | TESTED: s1 and s4 `D`. OBSERVED Y7 control: `%2F` rule prohibits `%2F` and `%2f`, not `/` (s1, s2, s4 agree); s3: not tested: YDX-vakiowhn. |
| `%7E` and `~` (t1 to t4) | TESTED: only t1 `D`; catalog rows agree. Tester: not testable. | TESTED: as Google. OBSERVED [B8](#the-bing-escape-units-b8), on `%62` and `b`: `/eu-%62$` blocks `/eu-%62` and allows `/eu-b` (`encoded-unreserved-*`), so a rule's unreserved escape isn't decoded (t4 agrees). t1 to t3, a plain rule: not tested: BING-mabpuxza (#210). | TESTED: target's unreserved escapes decoded, rule kept: t1, t2, t3 `D:11`; t4 `A` (a `%7E` rule matches nothing). Tester: not tested: YDX-vakiowhn. |
| Raw space and `%20` (w1 to w4) | TESTED: mode decides (w1, w3 flip under whatwg). Tester: not testable. | TESTED: as Google. Tester: not tested: BING-mabpuxza. | TESTED: as Google. Tester: not tested: YDX-vakiowhn. |
| Double encoding (d1 to d3) | TESTED: `%252e` never decoded; d3 only under whatwg. Tester: not testable. | TESTED: as Google. OBSERVED [B8](#the-bing-escape-units-b8), the nearest reading: `/mp-%$` blocks `/mp-%` and allows `/mp-%25` (`malformed-percent-*`), so a target's `%25` isn't decoded to `%`. `%252e` and the dot segments of d1 to d3: not tested: BING-mabpuxza. | TESTED: as Google. Tester: not tested: YDX-vakiowhn. |
| Backslash (b1, b2) | TESTED: whatwg reads `\` as `/`, both directions. Tester: not testable. | TESTED: as Google. Tester: not tested: BING-mabpuxza. | TESTED: as Google. Tester: not tested: YDX-vakiowhn. |
| Query serialization (q1 to q3) | TESTED: whatwg encodes space, `'`, non-ASCII. Tester: not testable. | TESTED: as Google. Tester: not tested: BING-mabpuxza. | TESTED: as Google on q1, q2; q3 `D:21` in every mode (raw bytes escaped by the backend). Tester: not tested: YDX-vakiowhn. |
| Equal-decision controls (k1, k2, c3) | TESTED: equal in every mode. Tester: not testable. | TESTED: equal. OBSERVED (tester, submitted) for Bingbot, `bingbot-ordinary-v1`, 2026-07-19 and again 2026-07-21: `/op-dir` blocks `/op-dir/item` and allows `/op-other/item` (`ordinary-prefix-*`; k1, k2 agree). `bingbot-unicode-v1`, 2026-07-22 and again 2026-08-08: a rule with `e` and U+0301 allows the target with U+00E9 (`p20-nfd-cross-nfc-literal`; c3 agrees). | TESTED: equal. Tester: not tested: YDX-vakiowhn. |
| Invalid UTF-8 (i1) | TESTED: evaluated, `A`; whatwg fails with its note. Tester: not testable. | TESTED: as Google. Tester: not testable: the tester's JSON transport carries text, not arbitrary bytes. | TESTED: as Google. Tester: not testable: the analyzer's form carries text, not arbitrary bytes. |

### The Bing escape units (B8)

What the Bing Webmaster robots.txt Tester answered on ASCII escapes, for a submitted body with one
`User-agent` line and one `Disallow`. OBSERVED for Bingbot and AdIdxBot alike, on 2026-07-20 and
again on 2026-07-22, each time with the same answers. The sets are in robotstxt-cpp-bing,
`corpus/observations/`: `bingbot-special-v1` and `bingbot-special-r2-v1`, their replications
`bingbot-special-rep-v1` and `bingbot-special-r2-rep-v1`, and the four `adidxbot-` twins. The report
on them is `bingbot-special-v1/REPORT.md` section 5. The rows cite the units by name.

| Unit | Set | Rule | URL path | Answer |
|---|---|---|---|---|
| `encoded-slash-positive` | special-v1 | `/es-a%2Fb$` | `/es-a%2Fb` | blocked |
| `encoded-slash-hexcase-positive` | special-v1 | `/es-a%2Fb$` | `/es-a%2fb` | allowed |
| `encoded-slash-negative` | special-v1 | `/es-a%2Fb$` | `/es-a/b` | allowed |
| `encoded-unreserved-positive` | special-v1 | `/eu-%62$` | `/eu-%62` | blocked |
| `encoded-unreserved-negative` | special-v1 | `/eu-%62$` | `/eu-b` | allowed |
| `encoded-star-positive` | special-v1 | `/ez-%2A$` | `/ez-%2A` | blocked |
| `encoded-star-negative` | special-v1 | `/ez-%2A$` | `/ez-anything` | allowed |
| `malformed-percent-positive` | special-v1 | `/mp-%$` | `/mp-%` | blocked |
| `malformed-percent-negative` | special-v1 | `/mp-%$` | `/mp-%25` | allowed |
| `hexcase-pattern-lower-positive` | special-r2-v1 | `/hl-a%2fb$` | `/hl-a%2fb` | allowed |
| `hexcase-pattern-lower-negative` | special-r2-v1 | `/hl-a%2fb$` | `/hl-a%2Fb` | blocked |
| `hexcase-nonslash-positive` | special-r2-v1 | `/hn-a%3Fb$` | `/hn-a%3Fb` | blocked |
| `hexcase-nonslash-negative` | special-r2-v1 | `/hn-a%3Fb$` | `/hn-a%3fb` | allowed |
| `hexcase-unanchored-positive` | special-r2-v1 | `/hu-a%2Fb` | `/hu-a%2Fb/x` | blocked |
| `hexcase-unanchored-negative` | special-r2-v1 | `/hu-a%2Fb` | `/hu-a%2fb/x` | allowed |

One reading fits them all: the rule's hex digits are upper-cased, the target is read as written, and
nothing is decoded on either side. No unit asked a plain rule with an escaped URL (#210), a
mixed-case escape such as `%C3%a9`, a space, a backslash, a dot segment or a query that a client
rewrites, so those cells still say `not tested`.

## Per-reader target handling for 0.4.0 (ROBO-qktwitkk)

Date: 2026-11-29. For each URL-format case that the preprocessing of the four 0.4.0 readers
(`bing`, `yandex`, `claude`, `chatgpt`) acts on, this section gives the URL form that reached the
matcher and the decision, per channel, with the record it rests on. It uses only evidence already
collected; nothing new was probed. The owner narrowed the ticket on 2026-11-28: its three-channel
probe program (lab hosts, per-engine captures, the Google leg) moved to ROBO-bbcybzqz
([PARKED]).

0.4.0 ships what the testers and the inspection tool show (owner decision, ROBO-qktwitkk,
2026-11-27). A panel's reading may not match what the engine's crawler does, and a later version
may change a behavior once crawler evidence arrives. Up to 2026-12-24 no crawler fetch shows which
form Bingbot or YandexBot compares with a rule in these cases
([crawler readings](#crawler-readings-through-2026-12-24)). The yandex analyzer's refusal of a
redirected robots.txt (`ANALYZE_ROBOTSTXT__REDIRECT_NOT_SUPPORTED`, YDX-vakiowhn) concerns fetching,
not URL format, so it is not covered here.

Google is not a column. Its tester cells are in [the engine matrix](#the-engine-matrix) above. The
`claude` and `chatgpt` readers match with Google's matcher, so their target handling is their own
URL steps plus Google's caller contract: `src/robots.h` says "'url' must be %-encoded according to
RFC3986.", and the matcher compares the target as given.

### Channel labels

The three evidence labels above, with OBSERVED qualified by channel:

- **OBSERVED (tester, submitted)**: the vendor tester's reading of a body typed into its editor:
  B3, Y4 and Y7 (ROBO-bpywsjwv, tester comments of 2026-11-13; questions in
  [engine-disagreements.md](engine-disagreements.md), "Tester questions"), and the Bing
  `unicode-v1` records with their `-unicode-rep-v1` replications (BING-ntcgziyl), robotstxt-cpp-bing
  `corpus/observations/`.
- **OBSERVED (tester, served)**: the Bing robots.txt Tester's reading of a served file, fetched by
  the tester itself: the Bingbot Latin-1 sweep on rl90 (BING-snztgvmf, comment of 2026-11-27
  08:19Z: transcribed, blind-reviewed and merged as robotstxt-cpp-bing MR !34). One date, not yet
  replicated.
- **OBSERVED (URL inspection, Live URL; one cell, unreviewed)**: Bing Webmaster URL Inspection's
  Live URL tab (BING-snztgvmf, comments of 2026-11-27 11:50Z and 12:54Z). These are single
  readings with screenshots in robotstxt-cpp-bing's `_scratch/` only. Its
  docs/URL_INSPECTION_CAPTURE.md says that no transcriber exists for the channel, that a run is
  evidence in `_scratch/` only, and that "A Live URL verdict is never crawler-tier evidence". The
  tool fetched `/c/000/` while reporting it blocked, so its verdict is a robots evaluation, not a
  crawler abstaining.
- **OBSERVED (edge log, agent-view probe)**: an AI fetcher's own request as the origin's edge log
  recorded it. The rows the cells cite (claude `uppercase_escapes`, `strip_trailing_slash`,
  `encode_query_slash`; chatgpt `query_slash`) are edge-log rows of
  `agent_preset_behaviors_v1()`, each with its agent-view-research record and date. Not every
  `observed` row there is an edge-log reading.
- **INFERRED** and **TESTED**: as above. Each TESTED cell's run (date and commit) is given in
  [the cases](#the-cases) and [the local runs](#the-local-runs-tested).
- **no evidence (crawler)**: up to 2026-12-24 no verified crawler fetch shows which form of that
  target the crawler compares with a rule ([crawler readings](#crawler-readings-through-2026-12-24)).
  The wider probe program is ROBO-bbcybzqz's. Until 2026-12-26 this label read "not yet observed
  (crawler)".

### What each reader does to the target

From `engine_reader_table_v1()` and `agent_preset_url_steps_v1()`:

| Reader | Matcher | Steps before matching | Channels with a reading |
|---|---|---|---|
| `bing` | bing | `url_normalization` as given (default `"rfc3986"`) | tester (submitted, served), Live URL |
| `yandex` | yandex | `url_normalization` as given (default `"rfc3986"`) | tester (submitted) |
| `claude` | google | `uppercase_escapes`, `decode_path_escapes`, `decode_path_unreserved`, `strip_trailing_slash`, `encode_query_slash`, `rebuild_query_claude`; then a second check with the path's escapes as written | edge log (Claude-User, Claude API `web_fetch`) |
| `chatgpt` | google | `uppercase_escapes`, `decode_path_escapes`, `decode_path_semicolon`, `decode_path_unreserved`, `encode_path_plus`, `rebuild_query_chatgpt` | edge log (ChatGPT-User, OpenAI Responses API `web_search`) |

The steps on the path's escapes and `+` came with schema revision `2027-01-01.2` (#246,
[reserved-escapes.md](reserved-escapes.md#what-claude-user-and-chatgpt-user-do)), after runs A and B.
In the cells below they change t2 and t3: `%7E` and `%7e` now match the `~` rule under both.
The steps on the query came with `2027-01-01.2` (#251, same page). In the cells below they change x8
under `chatgpt`: `/qe?q=%2f` is now read as `/qe?q=/`, which `Disallow: /qe?q=%2F` leaves open. And q2
now has a note under both, as a `'` in a query is not known.
The `gemini` reader, which this matrix doesn't have, got its steps with `2027-01-01.3` (#273,
[same page](reserved-escapes.md#what-gemini-does)).

Under the `claude` and `chatgpt` readers, everything else is left as given. Only a fixed list of
byte classes is named as unmeasured in `url_preprocessing_note` (`agent_unmeasured_v1()`; "a byte
class not listed gets no note"): q2's `'` and t1's `~` pass with no note (TESTED, run B). Of the
listed classes, only raw non-ASCII and a raw space (AGEN-hdmtqpwx) and dot segments, plain or
`%2e` (AGEN-hsvkltop) have a planned probe, not yet run. The rest, among them a backslash, a
control byte, have source `none` in `agent_preset_behaviors_v1()`: no probe is planned. An
encoded `/` in the path was seen in the request alone (2026-12-31).

### The cases

In each cell, `→` gives the form the matcher read and the decision: `D:n` means disallowed by
line n of the matrix body, `A` means allowed. Lines 22 to 25 are the local runs' added rules.
Matrix row ids are given in brackets. Where each TESTED cell comes from:

- bing and yandex on a matrix row (r, c, y, j, h, s, t, w, d, b, q, i): the matrix's `none`,
  `rfc3986` and `whatwg` columns, generated 2026-11-23 at 4598ada. Run B reproduced all 198 of
  those decisions for the 33 matrix rows it carries.
- bing and yandex on x1 to x8, and the second (Bing sweep) body: run A, then run B.
- `claude` and `chatgpt`, every row: run A, then run B, which repeated each of run A's cells.
- x9 (literal dot segment) and x10 (empty path), on every reader: run B only.

Run A is 2026-11-29 at 1ec2c57; run B is 2026-11-29 at b05cb6d, whose package code is 1ec2c57's
(see [the local runs](#the-local-runs-tested)).

Updated 2026-12-06 (ROBO-jtsmzesl): the bing and yandex cells on matrix rows now cite the matrix
as regenerated at robotstxtbing 0.2.0 and robotstxtyandex 0.3.0. Runs A and B ran at 0.1.0 and
0.2.0; where a non-matrix bing or yandex cell would differ at the new pins, the cell says so and
marks the new answer INFERRED from the vendored source.

| Case | `bing` | `yandex` | `claude` | `chatgpt` | Crawler (`bing`, `yandex`) |
|---|---|---|---|---|---|
| Raw non-ASCII, Latin-1 range (r1, r2; Bing sweep units u-0080, u-00e9) | TESTED: as given; the raw `café` rule is inert (r1 `A`) and the raw target misses the escaped rule (r2 `A`), under none and rfc3986. On the sweep's rule shape (runs A and B, robotstxtbing 0.1.0): u-0080 raw → `D`, u-00e9 raw → `D`; escaped `%C2%80`, `%C3%A9` → `A`. At 0.2.0, INFERRED from `candidate_rules.cpp`: the u-00e9 rule is inert, so u-00e9 raw → `A`; U+0080 is outside the inert set, so u-0080 is unchanged. OBSERVED (tester, submitted) B3: a raw `café` rule matches neither target, and the raw target is not escaped. OBSERVED (tester, served), BING-snztgvmf 2026-11-27: u-0080 `D` (27 of the 32 C1 controls honored); u-00e9 `A`, like every u-00a0 to u-00ff. OBSERVED (URL inspection, Live URL; one cell, unreviewed), BING-snztgvmf 2026-11-27: u-00e9 typed raw, fetched as `/u/00e9/%C3%A9`, not blocked; u-0080 typed raw, "URL can be indexed by Bing" (not blocked). | TESTED: the backend writes the raw target as upper-case `%HH`: r1 `A`, r2 `D:3`, in every mode. OBSERVED (tester, submitted) Y4: the analyzer escapes a raw target in upper case (r2 prohibited), and a raw rule matches neither target (r1); both agree. | TESTED: left as given → `A` on r1 and r2, because Google's matcher escapes the rule. Observed on the API 2026-11-29 (AGEN-hdmtqpwx, AGEN-gdkpgfgd); the reader intentionally leaves this step unmodeled. | TESTED: as `claude`. Observed on the API 2026-11-29 (AGEN-hdmtqpwx, AGEN-gdkpgfgd); the reader intentionally leaves this step unmodeled. | no evidence (crawler). The sweep pages of rl90 are linked since 2026-12-04, and up to 2026-12-24 only Bing's Live URL tool opened any, that same day ([bing-unicode-warning.md](bing-unicode-warning.md)). |
| Raw combining mark, Cyrillic, CJK (c1, c3, y1, j1) | TESTED: c1 `A`, because U+0301 is one of the six inert marks; y1 `D:5`, j1 `D:6`, outside the inert set; no NFC (c3 `A`). OBSERVED (tester, served), BING-snztgvmf 2026-11-27: 106 of 112 combining marks honored, but u-0301, the mark in c1, is one of the six ignored (c1 agrees); the boundary units U+0100, U+017F, U+0370, U+0410 and U+1F600 are honored. CJK: not tested: BING-snztgvmf. | TESTED: the raw target is escaped, the rule kept: c1, y1, j1 `A` in every mode. OBSERVED (tester, submitted) Y4 (`каталог`): a raw rule matches neither target (y1 agrees). c1, j1: not tested: YDX-vakiowhn. | TESTED: left as given → `A` (c1, y1, j1); the escaped forms decide `D` (c2 `D:4`, y2 `D:5`, j2 `D:6`). Observed for U+0301, 2026-11-29; Cyrillic and CJK remain unmeasured. Not modeled, as above. | TESTED: as `claude`. Observed for U+0301, 2026-11-29; Cyrillic and CJK remain unmeasured. Not modeled, as above. | no evidence (crawler). |
| Escape case of non-ASCII: upper, lower, mixed (r3 to r8) | TESTED: as given; r4 `D:3`; r3 and r5 to r8 `A`. OBSERVED (tester, submitted) B3 controls: r3 and r4 agree; a `%C3%A9` rule does not match `%c3%a9` (r6 agrees). Mixed case: not tested: BING-mabpuxza (the tester was asked all upper case and all lower case only). | TESTED: the target's escapes upper-cased: r4, r6 and r8 `D:3`; r3, r5 and r7 `A`. OBSERVED (tester, submitted) Y4 control: a `%C3%A9` rule prohibits `%c3%a9` (r6 agrees). Y7's reading predicted r8 prohibited (agrees). | TESTED: `uppercase_escapes` → `%C3%A9`: r5 and r7 `D:2`, r6 and r8 `D:3`; r3 `D:2`. OBSERVED (edge log, agent-view probe), 2026-11-26: "`%3cb` arrives as `%3Cb`" (diag-pctcase; agent-view-research:access-and-blocklists/claude-blocklist.md). | TESTED: the same forms and decisions as `claude`. INFERRED before matching, 2026-11-26, "from one verdict (r103-esc1-lo, the one raw miss of 37/38)" (agent-view-research:converters/openai.md); upper case in the request OBSERVED 2026-12-07 (AGEN-bazlvbok; divergence 5). | no evidence (crawler). |
| ASCII escape case (h1 to h4), lower-case `%2f` (s4) | TESTED: the rule's escape is upper-cased and the target is used as given: h2 and h4 `D`; h1, h3 and s4 `A`. OBSERVED rule side (tester, submitted; class 11, `body-sr2-bingbot-hexcase-*`): agrees. OBSERVED target side (tester, submitted; [B8](#the-bing-escape-units-b8)), on `%2F` and `%3F`: the target is read as written, so h1 and h3 are allowed and h2 and h4 blocked (`hexcase-nonslash-*`, `hexcase-pattern-lower-*`), and `/es-a%2Fb$` allows `/es-a%2fb` (`encoded-slash-hexcase-positive`, s4); all agree. | TESTED: the target's escapes upper-cased, the rule as written: h1, h2 and s4 `D`; h3 and h4 `A`. OBSERVED (tester, submitted) Y7: h1 prohibited, h3 allowed, h2 and h4 agree; a `%2F` rule prohibits `%2f` (s4); all agree. | TESTED: upper-cased → h1 `/h/a%3Cb` `D:7`, h3 `/l/a%3Cb` `D:8`, s4 `/s/a%2Fb` `D:9`. OBSERVED (edge log), as above: diag-pctcase is this case. | TESTED: as `claude`. INFERRED, as above. | no evidence (crawler). |
| `%2F` and `%7E` in the path (s1 to s3, t1 to t4) | TESTED: never decoded, in no mode; only s1 and t1 `D`. OBSERVED (tester, submitted; [B8](#the-bing-escape-units-b8)): a `%2F` rule blocks `%2F` and allows `/` (`encoded-slash-positive`, `encoded-slash-negative`; s1, s2 agree); a `%62` rule blocks `%62` and allows `b` (`encoded-unreserved-*`; t4 agrees, on another letter). s3 and t1 to t3, a plain rule: not tested: BING-mabpuxza (#210). | TESTED: `%2F` never decoded (s1 `D:9`, s2 and s3 `A`); the target's unreserved escapes decoded, the rule kept: t1, t2 and t3 `D:11`, t4 `A`. OBSERVED (tester, submitted) Y7 control: s1 and s2 agree; s3: not tested: YDX-vakiowhn. | TESTED: `%2F` is not decoded, only its hex digits are upper-cased: s1 `D:9`, s3 `A`. `%7E` and `%7e` are read as `~` since schema revision `2027-01-01.2` (t2, t3 → `/t/~joe` `D:11`, #246; the check itself INFERRED for `~`); before, both were `A`. t4 `A`. An encoded `/` in the path is noted as unmeasured (`encoded_slash_in_path`, source `none`, no probe planned); t1's `~` gets no note. | TESTED: as `claude`. | no evidence (crawler). |
| Trailing slash, non-root and root, empty path (local rows x1 to x5, x10) | TESTED: as given; `/ts/a/` `D:22`; x10 `https://example.com` `A`. No tester reading on record. | TESTED: as `bing`. No tester reading on record. | TESTED: `strip_trailing_slash` → `/ts/a` `A` under `Disallow: /ts/a/` (Google with the target as given: `D:22`); `/ts/b/` → `/ts/b` `D:23` under `Disallow: /ts/b$`. The root `/` is kept, and so is the `/` in `/ts/a/?z=1` (`D:22`; "trailing / before a query or fragment", unmeasured). An empty path (x10, `https://example.com`) is not stripped: `A`, no note (run B). OBSERVED (edge log), 2026-11-26: "`/ok/claudeok/` arrives as `GET /ok/claudeok`". | TESTED: kept; `/ts/a/` `D:22`. Unmeasured (`trailing_slash`, 2026-11-26): "a trailing `/` is kept; measured only against an index.html Allow, where `/dir/` is allowed". | no evidence (crawler). |
| `/` in the query (local rows x6 to x8) | TESTED: as given. No tester reading on record. | TESTED (runs A and B, robotstxtyandex 0.2.0): as `bing`. At 0.3.0, INFERRED from `NormalizeRequestTarget`: the backend upper-cases x8's `%2f`, so `/qe?q=%2f` matches `Disallow: /qe?q=%2F` (`D:25`); x6 and x7 are unchanged. No tester reading on record. | TESTED: `encode_query_slash` → `/qs?q=%2F` `A` under `Disallow: /qs?q=/` (Google with the target as given: `D:24`); `/qe?q=/` → `/qe?q=%2F` `D:25` under `Disallow: /qe?q=%2F`; `/qe?q=%2f` → `%2F` `D:25`. OBSERVED (edge log), 2026-11-26: "`?q=/` arrives as `?q=%2F`" (diag-qslash). | TESTED: kept; `/qs?q=/` `D:24`, `/qe?q=/` `A`; `/qe?q=%2f` → `%2F` `D:25`. OBSERVED (edge log, agent-view probe), 2026-11-26: "`/c13?q=/` was sent raw on the wire" (AGEN-nweunrii, one case). | no evidence (crawler). |
| Space, backslash, dot segments, query serialization (w1, w3, b1, b2, d3, x9, q1 to q3) | TESTED: only the mode changes these. Under `"none"` all are as given (x9 `/k/../r/x` `D:15`). `"rfc3986"` removes a literal dot segment (x9 → `/r/x` `A`, note "RFC 3986 §5.2.4 removed dot segments", run B) and leaves `%2e%2e` (d3 `A`). `"whatwg"` encodes a space, `'` and non-ASCII (w1 `D:13`, q1 `D:19`, q2 `A`, q3 `D:21`), reads `\` as `/` (b1 `D:17`, b2 `A`) and removes `%2e` segments (d3 → `/k/x` `D:15`) ([the local matrix](#the-local-matrix-tested)). Tester: not tested: BING-mabpuxza. | TESTED: as `bing`, x9 included, except q3: the backend escapes its raw bytes, so q3 is `D:21` in every mode. Tester: not tested: YDX-vakiowhn. | TESTED: left as given: w1 `A`, w3 `D:14`, b1 `A`, b2 `D:18`, x9 `D:15`, q1 `A`, q2 `D:20`, q3 `A`. d3's `%2e%2e` is upper-cased to `%2E%2E`, not removed (`A`). Raw space was observed escaped and target dot resolution inferred on 2026-11-29 (AGEN-hdmtqpwx, AGEN-hsvkltop); these steps remain unmodeled. Backslash remains unmeasured, with source `none`. q2's `'` gets no note. | TESTED: as `claude`, notes included. | no evidence (crawler). |
| Invalid UTF-8 (i1) | TESTED: evaluated, `A`, in every mode. Tester: not testable, because the JSON transport carries text, not arbitrary bytes. Live URL: not tried. | TESTED: as `bing`. Tester: not testable, because the analyzer's form carries text. | TESTED: left as given, `A`; unmeasured (raw byte outside ASCII). | TESTED: as `claude`. | no evidence (crawler). |

### Divergences and where they go

1. **Bing u-0080: the Tester and Live URL disagree.** The Tester, reading the served file,
   disallowed (raw rule, raw target). Live URL, with a raw U+0080 typed in, reported "URL can be
   indexed by Bing" (BING-snztgvmf, 2026-11-27 12:54Z; one cell, unreviewed). The bing backend
   reproduces each reading under a different preprocessing. With the target as given
   (`"none"`, `"rfc3986"`) it answers `D`, as the Tester did. With the target escaped
   (`"whatwg"`, `/u/0080/%C2%80`) it answers `A`, as Live URL did. Both are TESTED on the cell's
   rule shape. BING-snztgvmf (2026-11-27 16:41Z, BING-ftoyckwq) records that Live URL's answer
   equals the pinned Google matcher's answer for the raw form.

   The owner's working hypothesis (ROBO-qktwitkk, 2026-11-27) is that the Tester matches the
   target as typed, while Live URL's fetcher percent-encodes it (it requested `/u/00e9/%C3%A9`
   for a raw `é`), and an encoded target misses a raw rule. If that holds, each surface's URL
   handling belongs in the evaluator's preprocessing, not in a backend special case. It is a
   hypothesis from one cell, and nothing is decided here. Which surface the bing reader models goes
   to ROBO-zbqwvoyb, and the rule side to ROBO-spssfbdo.
2. **Bing u-00e9 and the U+00A0 to U+00FF range: the Tester and B3 disagree with the backend.**
   The Tester (served file) reads a raw u-00e9 target as not blocked under the raw rule, and B3
   (submitted body) reads a raw `café` rule as matching nothing. The bing backend at 0.1.0,
   comparing raw rule with raw target, disallowed (r1 `D:2`, u-00e9 `D`). Live URL is no witness
   here: it fetched the escaped `/u/00e9/%C3%A9`, and on that form the backend also answers `A`.
   In the same way, c1's mark U+0301 is ignored by the Tester,
   while the backend at 0.1.0 answered c1 `D:4`. This is the rule-side Unicode finding:
   ROBO-spssfbdo (upstream BING-snztgvmf, then BING-yhfmjkuj).
   Resolved 2026-12-06 (robotstxtbing 0.2.0, ROBO-jtsmzesl): a rule holding a raw member of the
   measured inert set matches nothing, so r1 and c1 are `A` in every mode, as the Tester and B3
   read them.
3. **The Yandex analyzer canonicalizes the target; the yandex backend at 0.2.0 compared it as
   written.** Y7: the analyzer upper-cases the target's escapes (h1, h3, s4, and r6 under Y4's
   control; INFERRED for r8). This goes to ROBO-polznjqh (upstream YDX-vakiowhn, then YDX-vgomfspr). Y4:
   the analyzer escapes a raw target in upper case (r2). This goes to ROBO-spssfbdo (Yandex half,
   YDX-vgomfspr), and its placement in the backend or the evaluator is decision 2 of
   [the proposal](#proposal-for-the-maintainer-not-implemented), which waits on ROBO-zbqwvoyb.
   Superseded (owner, 2026-12-02): placement is the evaluator; see
   [ADR 0003](adr/0003-url-readings-and-step-layer.md), section 4.
   Update 2026-12-06 (ROBO-jtsmzesl): robotstxtyandex 0.3.0 normalizes the target inside the
   library as the analyzer does (Y4: bytes `>= 0x80` as upper-case `%HH`, unreserved escapes
   decoded; Y7: escapes upper-cased, so a lower-case rule escape matches nothing), and r2, r6,
   r8, h1, h3 and s4 now agree with the analyzer. The library-side placement is accepted for now
   (owner, 2026-12-06); ROBO-oxllshcb moves it into the yandex reader's URL steps.
4. **Claude-User requests a different form from the caller's URL**: escape case, a non-root
   trailing slash, and a `/` in the query. All three are already modeled
   (`agent_preset_url_steps_v1()`, ROBO-uyfryhlz), each OBSERVED in the edge log. The edge log
   shows the request, and the `matcher` row (Google's fingerprints match 74/74 on the normalized
   URL, 64/74 raw; agent-view-research:access-and-blocklists/robots-parser-ports.md) is the
   evidence that the matcher reads that form too. A trailing `/` before a query or fragment is
   unmeasured and kept. Update 2026-12-31 (#246): it also requests most escapes in a path as the
   plain character, and checks the URL both ways; modeled since schema revision `2027-01-01.2`
   ([reserved-escapes.md](reserved-escapes.md#what-claude-user-and-chatgpt-user-do)).
5. **ChatGPT-User's escape case before matching is INFERRED only.** It is modeled
   (`uppercase_escapes`) from one verdict. Updated 2026-12-07 (ROBO-tfvxuyke): the request is
   now seen. Lower-case `%7b` and `%2b` arrived as `%7B` and `%2B`, OBSERVED (AGEN-bazlvbok,
   one host, one day; agent-view-research:access-and-blocklists/robots-parser-ports.md, "Hex
   case of `%7B` and `%2B`"). On OpenAI's side that happens after the model's call, and whether
   it comes before or after the robots.txt check is unknown, so the tier before matching stays
   INFERRED. The case of `%7B` did not matter in the rule or the URL for either fetcher (OBSERVED,
   both APIs; inconclusive for OpenAI on the strict reading, which drops API refusals of
   unconfirmed wording); `%2B` is inconclusive for both. Its query `/` is OBSERVED kept, and its
   trailing `/` is unmeasured and kept. Already modeled; no backend change. Update 2026-12-31
   (#246): it decodes most escapes in a path and writes a `+` there as `%2B`, and its check reads
   that form alone; modeled since schema revision `2027-01-01.2`.
6. **Raw bytes under the agent readers.** The 2026-11-29 API probes measured
   raw non-ASCII and spaces, and inferred target dot resolution. The `claude`
   and `chatgpt` readers still leave those inputs as given: an intentional
   divergence, now labeled measured but not modeled. Backslash remains
   unmeasured. Details and limits follow.

Raw target byte spellings were measured on 2026-11-29, not left unrun:
AGEN-hdmtqpwx and AGEN-gdkpgfgd (agent-view-research
`access-and-blocklists/robots-parser-ports.md`, “Paths, byte spellings and file
size”) show both API fetchers matching raw é, NBSP and U+0301 against escaped
rules, without NFC, and escaping a raw target space to `%20`. A raw rule space
does not match that target. Target `..` and `%2E%2E` resolution, without resolving
rule segments, is inferred from 20/20 cells per API (AGEN-hsvkltop,
AGEN-menyhnfc). These measured URL steps remain unmodeled by the current AI
recipes; `url_preprocessing_note` says “measured but not modeled” for these
classes. Control bytes, backslashes, other excluded characters, malformed
escapes and the remaining untested classes still say “unmeasured”. Gemini has
no probe of these classes and retains its unmeasured rows.

### The local runs (TESTED)

Both runs used the matrix body above with four rules added: line 22 `Disallow: /ts/a/`, line 23
`Disallow: /ts/b$`, line 24 `Disallow: /qs?q=/` and line 25 `Disallow: /qe?q=%2F`. They added
the targets x1 `/ts/a/`, x2 `/ts/a`, x3 `/ts/b/`, x4 `/`, x5 `/ts/a/?z=1`, x6 `/qs?q=/`, x7
`/qe?q=/` and x8 `/qe?q=%2f`. Every target went through `robots_evaluate_text_v1()` with
`reader = "bing"` (token `bingbot`), `reader = "yandex"` (token `Yandex`), `reader = "claude"`
and `reader = "chatgpt"`. For `chatgpt`, line 1 reads `User-agent: OAI-SearchBot`, because
ChatGPT-User obeys only that group, so the line numbers are unchanged. Strings were marked UTF-8,
and the backend revisions were the matrix's of that date (robotstxtbing 0.1.0, robotstxtyandex
0.2.0), not the 2026-12-06 regeneration's.

For the Bing cells, a second body was used: `User-agent: bingbot` with `Disallow: /u/0080/`
U+0080, `Disallow: /u/00e9/é` and `Disallow: /c/000/`, under all three modes, with the targets
raw and escaped.

- **Run A**, 2026-11-29, robotstxtr 1ec2c57: bing and yandex under `"none"` only; `claude`,
  `chatgpt`; the second body under all three modes. Its bing and yandex cells equal the matrix's
  `none` columns.
- **Run B**, 2026-11-29, robotstxtr b05cb6d (this section's first commit; package code identical
  to 1ec2c57), after review: bing and yandex under `"none"`, `"rfc3986"` and `"whatwg"`; `claude`,
  `chatgpt`; the second body under all three modes. It added x9 `/k/../r/x` (a literal dot
  segment, under line 15 `Disallow: /k/`) and x10 `https://example.com` (an empty path). It
  reproduced every run A cell and all 198 bing and yandex decisions of the matrix (2026-11-23,
  4598ada) for the 33 matrix rows it carries.

Neither run is scripted in the repository: the matrix's script reproduces every matrix row, not
x1 to x10 or the second body.

## Symmetry check

Each one-engine finding, with its counterparts on the other two engines.

| Finding | Google | Bing | Yandex |
|---|---|---|---|
| Y4: the Yandex tester escapes a raw target, upper case; a raw rule matches nothing | not testable (no tester); INFERRED: raw rule escaped, target as given; TESTED r1, r2 | OBSERVED B3: raw rule matches nothing, raw target not escaped | the finding |
| Y7: the Yandex tester upper-cases target escapes, keeps the rule's case | not testable; INFERRED: rule upper-cased, target not; TESTED h1 to h4 | OBSERVED B3 control: target escape case kept; class 11: rule upper-cased | the finding |
| B3: Bing's raw rule matches nothing; raw target not escaped | not testable; TESTED r1, r3 | the finding | OBSERVED Y4: same rule finding, opposite target finding |
| engine-disagreements class 6 (raw non-ASCII rule) | TESTED r1, c1, y1, j1 | TESTED same rows | TESTED same rows |
| engine-disagreements class 11 (lower-case escape rule) | TESTED h3, h4 | TESTED h3, h4; OBSERVED rule side | TESTED h3, h4; OBSERVED Y7 |
| library-comparison class 13 (`%2F`, `%7E`, escape case) | TESTED s, t, h rows | TESTED same rows | TESTED same rows |
| library-comparison class 14 (lower-case escape rule) | TESTED h3, h4 | TESTED h3, h4 | TESTED h3, h4 |
| library-comparison class 15 (raw non-ASCII URL or rule) | TESTED r1, r2 | TESTED r1, r2 | TESTED r1, r2 |
| library-comparison class 16 (raw space in a rule) | TESTED w3, w4 | TESTED w3, w4 | TESTED w3, w4 |
| library-comparison class 20 (query serialization) | TESTED q1 to q3 | TESTED q1 to q3 | TESTED q1 to q3 |

The two testers disagree with each other on the target side: Yandex's escapes a raw target and
upper-cases escapes, Bing's does neither. They agree on the rule side: a raw non-ASCII rule
matches nothing. Neither is crawler evidence.

## Crawler-request probe (for ROBO-oxfpgdrx)

Status, 2026-12-26: specified, not served. The lab worker has no `/tv/` page, and the log has no
request for one. The ticket's other hosts are read [below](#crawler-readings-through-2026-12-24).

A fixture set to serve on the test origins next to the dot-segment probes from ROBO-bnvdmdjr, so
that one run answers both. It answers the ticket's two crawler questions: what each crawler
requests for a link written in a given spelling (1), and which form it compares with robots.txt
(2). Synthetic paths only.

**Serving.** `/robots.txt` and an HTML page `/tv/links.html` (`<meta charset="utf-8">`, served as
`text/html; charset=utf-8`), linked from the origin's crawled pages, plus a sitemap listing the
same URLs, so the link and sitemap channels can be told apart (an `<a href>` with raw UTF-8 and a
sitemap `<loc>` may be read differently). Log, for every request: the date, the `User-Agent`, the
reverse-DNS verification of the client, and the request-target bytes exactly as received (before
any server normalization). A request the edge rewrites before logging is useless.

**Question 1: what is requested.** Links under `/tv/a/`, with no rule covering them:

| Id | Link as written |
|---|---|
| a1 | `/tv/a/1/café` (raw UTF-8) |
| a2 | `/tv/a/2/caf%c3%a9` |
| a3 | `/tv/a/3/caf%C3%A9` |
| a4 | `/tv/a/4/caf%C3%a9` |
| a5 | `/tv/a/5/cafe` + U+0301 (raw) |
| a6 | `/tv/a/6/кат` (raw) |
| a7 | `/tv/a/7/路` (raw) |
| a8 | `/tv/a/8/a b` (raw space) |
| a9 | `/tv/a/9/%7Ejoe` |
| a10 | `/tv/a/10/a%2Fb` |
| a11 | `/tv/a/11/a%3cb` |
| a12 | `/tv/a/12/%252e%252e/x` |
| a13 | `/tv/a/13/a\b` |
| a14 | `/tv/a/14/p?q=a b` |
| a15 | `/tv/a/15/p?a='x'` |
| a16 | `/tv/a/16/p?q=café` |

**Question 2: which form is compared.** Each directory has one rule, in one spelling, and links in
the other spellings. A link that is not fetched while the allowed control is fetched in the same
session means the crawler matched it to the rule.

| Rule in `/robots.txt` | Links | Reading |
|---|---|---|
| `Disallow: /tv/q1/caf%C3%A9` | `/tv/q1/café`, `/tv/q1/caf%c3%a9` | raw link blocked: the crawler escapes it before comparing; lower-case link blocked: it folds escape case |
| `Disallow: /tv/q2/caf%c3%a9` | `/tv/q2/caf%C3%A9`, `/tv/q2/caf%c3%a9`, `/tv/q2/café` | which spellings a lower-case rule reaches (Google and Bing upper-case it, Yandex's tester keeps it) |
| `Disallow: /tv/q3/café` | `/tv/q3/café`, `/tv/q3/caf%C3%A9`, `/tv/q3/caf%c3%a9` | whether a raw rule is live (B3, Y4: not in the testers) |
| `Disallow: /tv/q4/a%3Cb` | `/tv/q4/a%3cb`, `/tv/q4/a%3Cb` | target escape case for ASCII (Y7) |
| `Disallow: /tv/q5/a%3cb` | `/tv/q5/a%3cb`, `/tv/q5/a%3Cb` | rule escape case for ASCII (class 11) |
| `Disallow: /tv/q6/%7Ejoe` | `/tv/q6/~joe`, `/tv/q6/%7ejoe` | unreserved escapes decoded (RFC 9309 §2.2.2) |
| `Disallow: /tv/q7/a%20b` | `/tv/q7/a b`, `/tv/q7/a%20b` | space encoded before comparing |
| `Disallow: /tv/q8/a%2Fb` | `/tv/q8/a/b`, `/tv/q8/a%2fb` | reserved escape kept; target escape case |
| `Disallow: /tv/qc/` | `/tv/qc/x` | blocked control: shows the crawler read this robots.txt |
| (none) | `/tv/ok/x` | allowed control: shows the crawler visited in this session |

A link that is fetched in a spelling different from the one written answers question 1 for that
link, and then the question-2 reading applies to the form requested, not the form written.
Record the requested bytes with each fetch, so the two can be separated.

### Crawler readings through 2026-12-24

Written 2026-12-26. ROBO-oxfpgdrx also served twelve hosts that ask how a crawler parses robots.txt.
The source is the edge access log, verified crawlers only, 2026-11-12 to 2026-12-24, with no day
missing. All requests in the table were answered with 200. Its dates are month and day of 2026.

On rl63 to rl68, rl91 and rl92 the named crawler's own group blocks `/x/` and the `*` group blocks
`/y/`. No rule covers `/ok/`, the open control. A Bing or Yandex search crawler that loses its own
group falls under `*`, so a `/y/` fetch shows that this did not happen.

- **Reading:** the crawler fetched a page that one of the competing readings blocks.
- **Inconclusive:** a crawler of that engine read robots.txt, but no fetch tells the readings apart.
- **No evidence:** no crawler of that engine read robots.txt. A webmaster tool is not a crawler.

A page that was not fetched is weak evidence and is not called blocked. One host is one host,
however often a page on it is fetched.

| Host | Fixture | Crawler in question | robots.txt reads | Pages fetched | Outcome |
|---|---|---|---|---|---|
| rl18 | `Googlebot` group blocks `/gx/`, `*` blocks `/gy/`; page icon under `/gx/` | Googlebot-Image | Googlebot: 22 on 16 dates, 11-12 to 12-23 | Googlebot: `/` once, 11-15; the sitemap 7 times on 7 dates, 11-12 to 12-23. Googlebot-Image: none | Inconclusive: Googlebot-Image never came |
| rl19 | the same; page icon under `/gy/` | Googlebot-Image | Googlebot: 23 on 17 dates, 11-12 to 12-24 | Googlebot: `/` once, 11-15; the sitemap 6 times on 6 dates, 11-12 to 12-15. Googlebot-Image: none | Inconclusive: Googlebot-Image never came |
| rl63 | byte order mark before the `bingbot` group | Bingbot | 24 on 18 dates, 11-13 to 12-22 | `/y/` 17 times on 15 dates, 11-20 to 12-23; `/ok/` once, 12-22; `/x/` never; `/` 17 times on 12 dates, 11-13 to 12-12 | Reading, 15 dates: the mark does not send Bingbot to the `*` group. A skipped mark and an ignored file both fit |
| rl64 | byte order mark before the `Yandex` group | YandexBot | YandexBot: none. Yandex Webmaster's tool: 5 on 3 dates, 11-13, 11-27 and 11-28 | none | No evidence |
| rl65 | CR CR LF in the `bingbot` group | Bingbot | 21 on 14 dates, 11-13 to 12-20 | `/y/` 4 times on 4 dates, 11-19, 11-22, 11-23 and 11-24; `/ok/` 10 times on 10 dates, 11-20 to 12-09; `/x/` never; `/` 14 times on 10 dates, 11-13 to 12-20 | Reading, 4 dates: the extra CR does not spoil the name `bingbot`. The fetches alone do not show whether the CR ends the line or is trimmed, or whether the file is ignored |
| rl66 | CR CR LF in the `Yandex` group | YandexBot | YandexBot: none. Yandex Webmaster's tool: 4 on 3 dates, 11-13, 11-27 and 11-28 | none | No evidence |
| rl67 | lone CR after `User-agent: bingbot` | Bingbot | 12 on 5 dates, 11-13 to 12-19 | `/ok/` once, 12-07; `/x/` and `/y/` never; `/` 8 times on 4 dates, 11-13 to 12-19 | Inconclusive: only the open control was fetched |
| rl68 | lone CR after `User-agent: Yandex` | YandexBot | YandexBot: none. Yandex Webmaster's tool: 4 on 3 dates, 11-13, 11-27 and 11-28 | none | No evidence |
| rl69 | `Sitemap:` line between two `User-agent` lines | Bingbot | none | none | No evidence |
| rl70 | rule length with `*` and a final `$` | YandexBot | none | none | No evidence |
| rl91 | lone CR after `User-agent: adidxbot` | AdIdxBot | Bingbot: 5 on 2 dates, 11-15 and 12-13 | Bingbot: `/` twice, 11-15 and 12-13. AdIdxBot: none | Inconclusive: AdIdxBot never came |
| rl92 | CR CR LF in the `adidxbot` group | AdIdxBot | Bingbot: 5 on 2 dates, 11-15 and 12-24 | Bingbot: `/` twice, 11-15 and 12-24. AdIdxBot: none | Inconclusive: AdIdxBot never came |

- **Not in the table:** Bingbot fetched the IndexNow key file once on each of rl63 to rl70 (11-13),
  rl91 and rl92 (11-15). On rl69 and rl70 that is the only request.
- **Read counts run high.** On 11-13 and 11-15 Bing's site check fetched under Bingbot's name, so
  some robots.txt and homepage reads of those two days are not the crawler's own. Every `/y/` and
  `/ok/` fetch is later, from 11-19 on.
- **The absent crawlers.** Googlebot-Image made 29 requests on 26 other lab hosts, 11-16 to 12-23,
  all for `/favicon.ico`, so the log does record it. YandexBot visited other lab hosts from 12-04
  on. AdIdxBot is not logged on any lab host.
- **What the two readings change:** nothing new in the package. rl63 speaks against Bing's tester
  ([engine-disagreements.md](engine-disagreements.md), class 2), but it is one host. rl65 is the
  accepted crawl-log source of class 7 there, and the Bing backend already follows it.
- **Encoding: no evidence.** None of these hosts tests a target's spelling, so they fill none of the
  crawler cells above. Bingbot's visits to rl90 and rl93, whose rules hold raw characters, settle
  nothing either ([bing-unicode-warning.md](bing-unicode-warning.md)).

**What is still read.** Since 2026-12-25 only rl63 is. rl65 has given its reading. The other ten
hosts are no longer read, because in about six weeks none had a visit that answers its question.

**Still to come.** rl63 is read again on 2027-01-06. By then 14 days have passed since its open
control was first fetched (2026-12-22, 22:20Z). The repeat on new hosts, rl315 to rl317, with
controls and reading rules fixed in advance, is in
[crawler-bom-and-discovery-probes.md](crawler-bom-and-discovery-probes.md).

## Proposal for the maintainer (not implemented)

What the evidence supports so far: no client changes an escape's case, so a target's escape case
is the link author's choice and reaches the matcher unchanged; clients disagree on how they
escape raw bytes (curl and libcurl lower case, the rest upper case, Python and Java refusing
some); Google's matcher assumes an RFC 3986-encoded target; and only the Yandex tester
canonicalizes the target. Up to 2026-12-24 there is no crawler evidence on target encoding
([crawler readings](#crawler-readings-through-2026-12-24)). The proposal therefore keeps every
default as it is until there is some.

- **Google: an opt-in step that escapes raw bytes the way `MaybeEscapePattern` escapes a rule.**
  Each byte at or above `0x80` becomes upper-case `%HH`; existing escapes, their case, `%2F` and
  `%7E` stay as they are. It would be recorded like dot-segment removal: `matcher_url` keeps the
  escaped form and `url_preprocessing_note` says the raw bytes were escaped. With it, r1, r2, c1,
  y1, j1 and q3 decide as their upper-case escaped spellings do, as `src/robots.h` assumes; c3
  and i1 are rewritten too (`/c/caf%C3%A9`, `/r/caf%E9`) and stay `A`. Today
  `"whatwg"` does this and more (backslash, query `'`, `%2e` segments, host); the narrower step
  isolates the encoding. Whether a raw space also becomes `%20` is part of the decision: RFC 3986
  requires it, `MaybeEscapePattern` does not do it to rules, and w3 shows the decision moving.
  Implemented (ROBO-kcyfplaz, schema revision `2026-12-03.1`): opt-in, as the experimental step
  `escape_high_bytes` of the v1 facades' `url_steps`, on any reader; no raw space is escaped,
  and the google default is unchanged ([ADR 0003](adr/0003-url-readings-and-step-layer.md),
  section 9). The matrix above is not regenerated: it has no `url_steps` column.
- **Bing: no target conversion.** B3 shows Bing's tester neither escapes a raw target nor folds
  escape case, which the backend already does. The rule-side finding (a raw rule matches nothing)
  belongs to BING-snztgvmf and BING-yhfmjkuj, not the evaluator.
  Note 2026-12-06: robotstxtbing 0.2.0 holds a rule with a raw member of the measured inert set
  inert (BING-yhfmjkuj); r1 and c1 are `A` in every mode.
- **Yandex: target canonicalization in the backend, not the evaluator.** Y4 and Y7 show the
  analyzer escaping a raw target and upper-casing the target's escapes. That is Yandex matching
  semantics, so it belongs in robotstxtyandex (YDX-vakiowhn, then YDX-vgomfspr; ROBO-polznjqh),
  and `matcher_url` keeps the caller's form. If the sibling declines it, the fallback is an
  evaluator step for the yandex backend, recorded with a note.
  Superseded (owner, 2026-12-02): URL handling lives in robotstxtr, not in the sibling parser
  libraries, which compare the URL as written; see
  [ADR 0003](adr/0003-url-readings-and-step-layer.md), section 4.
  Note (owner, 2026-12-06): robotstxtyandex 0.3.0 does normalize the target in the library (Y4,
  Y7). That is accepted for now; ROBO-oxllshcb moves it into the yandex reader's URL steps.
- **rfc9309 backend:** no proposal needed. Since ROBO-tcgppljp (2026-12-04) its matcher
  canonicalizes both the target and every rule inside the adapter, under every
  `url_normalization` mode: non-ASCII octets encoded, unreserved escapes decoded (RFC 9309
  §2.2.2's two MUSTs), hex case ignored ([rfc9309-matcher.md](rfc9309-matcher.md) section 3.2).
  It is the one backend here that follows §2.2.2 on unreserved escapes on both sides (t2 to t4).
  Of the vendored engines, yandex (0.3.0) decodes them in the target only (t2, t3 `D:11`, t4
  `A`), and Google and Bing not at all.
- **Optional: client families in `disagreement_clients`.** When the `"rfc3986"` and `"whatwg"`
  forms differ only in how raw bytes are escaped, name the surveyed families (curl and libcurl:
  lower-case escapes; wget, Go, Java, Node, Chrome: upper case), as ADR 0002 §7 does for dot
  segments.
  Built rescoped (owner, 2026-12-03; ROBO-omdhzehf): the families are named when raw bytes
  `>= 0x80` escaped upper case alone explain the difference, per component (path or query),
  since no client changes the case of an escape it was given; a mixed difference or input with
  a combining mark (Java NFC) stays neutral. See ADR 0002 §7.

Decisions asked of the maintainer:

1. Google: add the opt-in escape step (and whether it covers a raw space), and whether it may
   become the google default once crawler evidence agrees. Decided: opt-in, no raw space
   (owner, 2026-11-27), built in ROBO-kcyfplaz; the default still waits on crawler evidence, and
   there is none up to 2026-12-24 ([crawler readings](#crawler-readings-through-2026-12-24)).
2. Yandex: confirm that target canonicalization belongs to the sibling backend. Superseded
   (owner, 2026-12-02): it belongs to robotstxtr; see
   [ADR 0003](adr/0003-url-readings-and-step-layer.md), section 4. Note (owner, 2026-12-06):
   robotstxtyandex 0.3.0 canonicalizes in the library, accepted for now; ROBO-oxllshcb moves it
   into the yandex reader's URL steps.
3. Whether to extend `disagreement_clients` with the escape families. Decided: yes, rescoped
   to raw bytes rather than escape case (owner, 2026-12-03), built in ROBO-omdhzehf.

Any of these amends ADR 0002 or takes a new ADR, and is filed as its own implementation issue
once decided. The C-locale extraction effect above is filed separately as ROBO-eaeawkwc.

## Reproducing

From the package root of any checkout that holds this document and
`data-raw/target-encoding-matrix.R` as committed with it (the scratch files go to the gitignored
`_scratch/`):

```sh
mkdir -p _scratch
Rscript data-raw/target-encoding-matrix.R > _scratch/matrix.md
sed -n '/^<!-- matrix:begin/,/^<!-- matrix:end/p' design/target-encoding-matrix.md > _scratch/doc.md
diff _scratch/matrix.md _scratch/doc.md
```

An empty diff means the embedded block is the script's output for that checkout's package code
and installed `rurl`; the block's first lines name the versions it was generated with. Under
`LC_ALL=C`, `LC_ALL=en_US.UTF-8` and `LC_ALL=tr_TR.UTF-8` the output is the same. A different `rurl` changes
the `whatwg` columns, and a backend release changes its revision line and possibly its decisions;
regenerate and re-read then.

### Raw Unicode rule diagnosis (2026-12-11)

`Disallow: /café` against `/café` allows under `google`, `bing` and `yandex`,
with both `url_normalization = "rfc3986"` and `"none"`; `rfc9309` disallows.
This is the documented preprocessing boundary, not a missing rule-side escape:
`rfc3986` only removes literal dot segments and does not encode a raw target.
Google's `MaybeEscapePattern` already encodes the rule; its matcher explicitly
requires an escaped target. `"whatwg"` or `url_steps = "escape_high_bytes"`
makes Google's target meet that rule. Bing's Latin-1 rule is inert; Yandex
encodes the target while leaving the raw rule inert, as the tester evidence in
the table records. Neither backend should inherit Google's rule escaping.
