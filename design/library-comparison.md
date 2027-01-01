# Library comparison: robotstxtr against eight robots.txt libraries (ROBO-dqqkvwts)

- Status: comparison record, 2026-11-10; re-run 2026-11-12; re-run
  2026-11-30 with class 26 and the inserted-group control (ROBO-ukpvwowr)
- Pins: none since 2026-12-11, when the test of these answers was retired. The
  runner compares the libraries again; `tests/spec/compliance.jsonl`,
  `tests/testthat/test-edge-decisions.R` and
  `tests/testthat/test-matcher-rules.R` hold robotstxtr's side of many classes
- Runner: `dev/library-comparison/run.R`; class fixtures:
  `dev/library-comparison/fixtures/classes/` (`manifest.csv`
  records every answer; `catalog-answers.csv` the catalog rows')
- Generated files at scale, more libraries, and the `rfc9309` reader:
  `dev/library-comparison/generated/README.md`
- Related: `design/edge-case-catalog.md` (whose fixtures are the first
  input), `design/engine-profiles.md` §5b (Google fidelity),
  `design/engine-disagreements.md` (the Bing and Yandex backends);
  ROBO-wmojamln (SEO tools and online checkers, the other half)

## Method

A private sample of real robots.txt files supplied the candidate classes
below; nothing from it is recorded here. Every fixture is synthesized, on
`https://example.com`.

### Libraries

| Id | Library | Version | Runtime |
|---|---|---|---|
| `py` | Python `urllib.robotparser` | stdlib | CPython 3.15.2 |
| `pro` | `protego` | 0.7.0 | CPython 3.15.2 |
| `go` | `github.com/temoto/robotstxt` | v1.1.2 | Go 1.27.3 |
| `rs` | `texting_robots` | 0.2.2 | `rustc` 1.91.0 |
| `jv` | `crawler-commons` `SimpleRobotRulesParser` | 1.6 | OpenJDK 21 |
| `js` | `robots-parser` (npm) | 3.0.1 | Node 26.13 |
| `rtx` | rOpenSci `robotstxt` (CRAN) | 0.7.15 | R 4.6.2 |
| `spb` | `spiderbar` (CRAN) | 0.2.5 | R 4.6.2 |

The reference is the pristine upstream Google engine at `22b355ff`, the SHA
the vendored matcher pins (`design/engine-profiles.md` §5b). The libraries
ran in a pinned environment built outside the repository, one command per
library reading (body file, URL, user agent) lines and printing allowed,
disallowed or an error. robotstxtr ran under R 4.6.2 from this tree. The
runner adapts each library's API as follows:

- `py` and `pro` decode the body as UTF-8 with `surrogateescape`.
- `go` tests the escaped path plus the query (`url.URL.EscapedPath()`).
- `js` caches one parser per (body, origin).
- `jv` gets the user agent lower-cased, as `crawler-commons` expects.
- `rtx` and `spb` get the body with NUL bytes removed, and the path without
  the fragment.

`rtx` answers through `spb`: `robotstxt` 0.7.15 `NEWS.md` (0.6.0) makes the
`spiderbar`/`rep-cpp` check "the default and only method". The two columns
agree on every row but one, an error `rtx` raises in its own parser
(Errors).

### Inputs

Every row of the edge-case catalog's manifest
(`dev/library-comparison/fixtures/edge-cases/manifest.csv`, its URLs and tokens),
plus one synthesized fixture or more per candidate class
(`dev/library-comparison/fixtures/classes/`; `stack-named`,
`rule-before-agent` and `q-star` reuse the catalog bodies
`grp-unknown-between-agents`, `grp-rule-before-user-agent` and
`esc-query-wildcard`). The same body, URL and token go to
every library, to the reference and to two robotstxtr paths:
`robots_evaluate_text_v1()` with the `google` ruleset and backend, and
`allowed_by_robots_text()`. A body with a NUL byte reaches robotstxtr as
the fetch path decodes it (each line cut at its first NUL,
`R/body-decode.R`), since an R string cannot hold one. Library documentation is cited from what each
library ships in its installed sources, by file relative to the package;
where nothing is shipped, the entry says "no documented intent found".

### Result

When the comparison first ran (2026-11-10), robotstxtr agreed with the
reference on every row, on both paths, except the NUL-bearing
`enc-utf16le-no-bom` on `/a`: robotstxtr then dropped every NUL and
disallowed, where upstream, which ends a line at its first NUL, allows.
Since ROBO-pvqrfvol robotstxtr's Google backend ends a line at its first
NUL too (`design/engine-profiles.md` §5b, class 5, resolved). The re-run of
2026-11-12, in the same environment, confirms that row now agrees, and no
library answer on a class fixture changed. No class below is a robotstxtr
bug. Since ROBO-fbbmvbob the v1 path, under the `google` ruleset, follows
Google's crawler tokens, so on the catalog's `grp-googlebot-image-fallback`
(token `Googlebot-Image`) it parts from the reference by design, while
`allowed_by_robots_text()` still agrees (class 11). Since ROBO-mtmkpwuf the
v1 path refuses a token outside the RFC 9309 identifier rule (ASCII
letters, `_` and `-`) as input and decides nothing, recorded as `NA`: the
catalog's `grp-digit-in-token` as `Bot2` (class 12) and the class fixture
`err-star-token` (token `*`). `allowed_by_robots_text()` still agrees on
both. Those four rows are the runner's expected-split list.

The re-run of 2026-11-30, in the same environment, added the fixtures for
the two misconfigurations Cui et al. report among sites that name AI
crawlers (ACM CCS 2025, DOI 10.1145/3719027.3765063, §4.1): a bare
`Disallow: *` (class 26) and an AI group inserted into a `*` group (the
control after class 26). robotstxtr agrees with the reference on every new
row, and no earlier answer, class fixture or catalog row, changed.

Every answer on the catalog rows is recorded too, in
`tests/testthat/fixtures/library-comparison-dqqkvwts/catalog-answers.csv`
(one row per catalog row, in manifest order; ROBO-tanodypz). The runner
fails when a live answer drifts from it or when it misses a catalog row,
and writes a fresh copy to its output directory. The pinned test checks
that the file covers exactly the catalog's rows, that its reference column
is the catalog's Google decision and that robotstxtr still gives its
recorded answer.

## Hypotheses

The candidate classes came as hypotheses; each was tested with synthesized
fixtures.

| # | Hypothesis | Outcome |
|---|---|---|
| H1 | every library ends a stacked group at a non-rule line such as `Crawl-delay` | refuted as stated: `jv` stacks as Google does; at a `Sitemap` line only `rtx` and `spb` end the group, at an unknown field `pro`, `rtx` and `spb` (class 1) |
| H2 | a leading BOM: `py` and `pro` differ | confirmed (class 2) |
| H3 | wildcards: `pro`, `go`, `spb`, `rtx`, and `py` a little | confirmed for `go` (class 4), `rtx`/`spb` (5, 8, 10), `py` (6, 9); for `pro` only a `$` side effect (class 7) |
| H4 | `go`, token `Googlebot`: a `Googlebot-News` or `Googlebot-Image` group applied to `Googlebot` | refuted for a longer group name (`grp-news-only` agrees); the cause is a group whose name is a prefix of the token, such as `Google` (class 11) |
| H5 | `js` allows a path with a query where Google disallows | confirmed: a bare `?` and an apostrophe in the query (class 20) |
| H6 | `rtx`/`spb` lean towards allow with no path feature | confirmed: lone CR line endings (class 18) and the group sealing of class 1; precedence, empty `Disallow`, letter case and longest match all agree (`prec-*` controls) |
| H7 | `py`: escape case or queries | confirmed: `py` decodes every escape before comparing (class 13) and escapes a pattern's `=` (class 20) |
| H8 | `jv` refuses `*`; `go` fails on a non-numeric `Crawl-delay` and a rule before any `User-agent`; `rtx` throws a `'names' attribute` error | confirmed, with a minimal trigger for `rtx` (Errors) |
| H9 | Cui et al.: `urllib.robotparser` reads a bare `Disallow: *` as allowing everything, and the lines after an AI group inserted into a `*` group attach to the AI group | refuted for `py` at CPython 3.15.2, which disallows every path; true of CPython 3.12 and of `go` (class 26). The inserted-group reading holds in every library at the matrix's versions (`py` at CPython 3.15.2), as in the reference; CPython 3.12 and earlier end the group at a blank line and drop the rules after it (control after class 26) |

## Matrix

`D`: the library's decision differs from the reference on the class
fixture; `E`: the library raises an error there; `r`: it differs only
through the runner's adaptation of its API; `.`: it agrees. robotstxtr
agrees with the reference in every row (class 24: see Result).

| # | Class | `py` | `pro` | `go` | `rs` | `jv` | `js` | `rtx` | `spb` |
|---|---|---|---|---|---|---|---|---|---|
| 1 | non-rule line inside a stacked `User-agent` run | D | D | D | D | . | D | D | D |
| 2 | leading BOM | D | D | . | . | . | . | . | . |
| 3 | BOM after the first byte | . | . | E | D | . | D | D | D |
| 4 | wildcard pattern matched mid-path | . | . | D | . | . | . | . | . |
| 5 | `/*$` | . | . | . | . | . | . | D | D |
| 6 | `$` inside a pattern | D | . | D | D | D | . | D | D |
| 7 | `$` rule also blocks `%24` | . | D | . | . | . | . | . | . |
| 8 | `Disallow: $` | . | . | D | . | . | . | D | D |
| 9 | wildcard rule priority | D | . | . | . | . | . | . | . |
| 10 | Allow on a tie; trailing `*` | . | . | D | . | . | . | D | D |
| 11 | group named by a prefix of the token | D | D | D | . | . | . | . | . |
| 12 | file `User-agent` value cut | D | D | D | D | D | D | D | D |
| 13 | escapes compared octet for octet | D | D | . | . | D | D | D | D |
| 14 | lower-case escape in a rule | D | D | D | D | D | D | D | D |
| 15 | raw non-ASCII URL or rule | D | D | D | D | D | D | D | D |
| 16 | raw space in a rule | D | D | D | D | D | D | D | D |
| 17 | line past 16,663 bytes | D | D | D | D | D | D | D | D |
| 18 | lone CR line endings | . | . | . | . | . | . | D | D |
| 19 | rule before the first `User-agent` | . | . | E | . | . | . | D | D |
| 20 | query rewritten by the URL parser | D | . | r | D | D | D | . | . |
| 21 | dot segment in the path | . | . | . | D | . | D | . | . |
| 22 | `Allow: /index.html` | D | . | D | D | . | D | D | D |
| 23 | `go` tokenizer | . | . | D | . | . | . | . | . |
| 24 | UTF-16 body | . | . | . | . | D | . | r | r |
| 25 | Latin-1 byte in a rule | . | E | D | D | D | D | . | . |
| 26 | bare `Disallow: *` | . | . | D | . | . | . | . | . |

## Classes

Each entry gives the fixture (body lines separated by `/`; token `FooBot`
and `User-agent: *` unless shown), the reference's decision, the libraries
that differ, each library's documented intent, and the verdict. "Library
deviation" means the library departs from Google's engine; where RFC 9309
reads otherwise, the entry says so. The Google side is the vendored
`src/robots.cc`, symbol named.

### 1. A non-rule line inside a stacked `User-agent` run

Fixture `stack-crawl-delay`: `User-agent: FooBot` / `Crawl-delay: 5` /
blank / `User-agent: *` / `Disallow: /x`, path `/x`. Reference: disallow.
Google keeps the run open until a rule (`HandleUserAgent` resets the group
only after `seen_separator_`, which only `HandleAllow` and
`HandleDisallow` set), so FooBot shares the `*` group.

| Line between the two `User-agent` lines | Libraries that allow |
|---|---|
| `Crawl-delay: 5` (also `stack-named`, catalog `grp-unknown-between-agents`) | `py` `pro` `go` `rs` `js` `rtx` `spb` |
| `Sitemap: …` (`stack-sitemap`) | `rtx` `spb` |
| `Foo: bar` (`stack-unknown`) | `pro` `rtx` `spb` |
| `# note` (`stack-comment`, control) | none |

Documented intent:

- `py`: no documented intent found for `Crawl-delay`. CPython 3.15.2
  `Lib/urllib/robotparser.py` moves its parser to the rule state on a
  `crawl-delay` line, and says for `sitemap` that "we do not change the
  state of the parser".
- `pro`: protego 0.7.0 `protego/_protego.py`: "Sitemap and Host are
  site-wide directives and don't matter for record grouping"; any other
  field ends the run.
- `rs`: texting_robots 0.2.2 `src/lib.rs` keeps only "User-Agent, Allow,
  Disallow, or CrawlDelay" lines, noting the "CONFLICT" with reppy's test
  on unknown keys.
- `js`: no documented intent found. robots-parser 3.0.1 `Robots.js` makes
  a `crawl-delay` line create the agent's rule list, so FooBot has an
  empty group of its own.
- `go`: no documented intent found (temoto/robotstxt v1.1.2 `parser.go`
  marks the group non-empty on `Crawl-delay`).
- `rtx`, `spb`: no documented intent found.

Verdict: library deviation in every case. RFC 9309 §2.2.4 says a Sitemaps
record "MUST NOT terminate a group", so `rtx` and `spb` also break the RFC
on `stack-sitemap`. The investigation the brief asked for: not every
library differs (`jv` stacks as Google does), and robotstxtr's answer is
upstream's. Source for Google: the spec's "Rules other than allow,
disallow, and user-agent are ignored by the robots.txt parser", with its
example of a `sitemap` line inside a group of two `user-agent` lines
(`design/edge-case-catalog.md` "Sources"); `design/engine-disagreements.md`
class 1 records the same shape against Bing and the two RFC readings.
Deliberate: robotstxtr keeps Google's behavior.

### 2. A leading UTF-8 BOM

Fixture `bom-start`: `EF BB BF` then `User-agent: FooBot` / `Disallow: /x`,
path `/x`. Reference: disallow (`ParseRobotsTxt` skips one leading
`utf_bom`). `py` and `pro` allow: the first field name keeps the BOM and
is unknown, so the rule has no group. Control `bom-comment-first` (a
comment as line 1): every library disallows.

Documented intent: none found for either. Verdict: library deviation; RFC
9309 never mentions a BOM, and Google's spec says a leading BOM is ignored.

### 3. A BOM after the first byte

Catalog fixtures. `enc-bom-mid-file` (`Disallow: /a` behind a BOM on line
2): reference allow, `js` disallow. `enc-bom-before-user-agent`: reference
disallow on `/a`, `js` allow. `js` trims each line with JavaScript's
`String.prototype.trim()`, which removes a BOM at the start of any line. `enc-bom-doubled`
(two BOMs, then the rules): reference allow (the second BOM hides the
`User-agent` line); `rs`, `js`, `rtx`, `spb` disallow; `go` fails the parse
(Errors).

Documented intent: none found. Verdict: library deviation.

### 4. A wildcard pattern matched mid-path (`go`)

Fixture `wc-mid-star`: `Disallow: /a*b`, paths `/axxb` (all disallow) and
`/x/axxb`; `wc-dollar`: `Disallow: /a$`, path `/x/a`. Reference: allow
on `/x/axxb` and `/x/a` (`RobotsMatchStrategy::Matches` matches from the
path's first octet). `go` disallows: temoto/robotstxt v1.1.2 `parser.go`
compiles a pattern with `*` or `$` into a regular expression without a
leading anchor, and `robotstxt.go` `findRule` calls `MatchString`.

Documented intent: none found. Verdict: library deviation (RFC 9309 §2.2.2
also matches from the first octet).

### 5. `/*$` (`rtx`, `spb`)

Catalog `esc-star-dollar`: `Disallow: /*$`, paths `/` and `/anything`.
Reference: disallow both. `rtx` and `spb` allow both. Documented intent:
none found. Verdict: library deviation.

### 6. A `$` inside a pattern

Catalog `esc-dollar-then-star`: `Disallow: /a$*`. Reference: `/a` allow,
`/a$` and `/a$b` disallow (`Matches` treats a `$` that is not last as a
literal). `py`, `go`, `rs`, `rtx`, `spb` disallow `/a`; `py`, `go`, `rs`,
`jv`, `rtx`, `spb` allow `/a$` and `/a$b`. CPython 3.15.2
`Lib/urllib/robotparser.py` `RuleLine` collapses `$*` into a final `$`.

Documented intent: none found. Verdict: library deviation; RFC 9309 leaves
an inner `$` unspecified (`inner_dollar` in `design/rfc9309-matcher.md`: the rfc9309 matcher reads it as an end assertion, basis `choice`), and the validator flags it
(`rule_inner_dollar`).

### 7. A `$` rule also blocks `%24` (`pro`)

Fixture `wc-dollar`: `Disallow: /a$`, path `/a%24`. Reference: allow.
`pro` disallows: protego 0.7.0 `protego/_ruleset.py` `disallow()` (and
`allow()`) add a second rule with each `$` escaped to `%24`. Documented
intent: none found (the code carries no comment). Verdict: library
deviation.

### 8. `Disallow: $`

Catalog `esc-lone-dollar`, path `/`. Reference: allow (the pattern never
matches a path, which always starts `/`). `go`, `rtx`, `spb` disallow: they
prefix a missing `/`, so the rule becomes `/$`. temoto/robotstxt v1.1.2
`parser.go`: "add leading "/" if missing". Verdict: library deviation; the
validator flags the line (`rule_missing_leading_slash`).

### 9. A wildcard rule's priority (`py`)

Fixture `wc-star-vs-allow`: `Allow: /abc` / `Disallow: /*`, path
`/abcdef`. Reference: allow (priority is the pattern's length,
`LongestMatchRobotsMatchStrategy`: 4 against 2). `py` disallows. Fixture
`wc-trailing-star`: `Disallow: /p*` / `Allow: /p`, path `/p`: reference
disallow (3 against 2), `py` allows. CPython 3.15.2
`Lib/urllib/robotparser.py` `RuleLine.applies_to`: "return the matching
length plus 1", the length of the path text the pattern matched.

Verdict: library deviation from Google, which counts the octets of the
pattern. RFC 9309 §2.2.2 ("the match that has the most octets") does not say
whether the pattern or the matched text is counted, so `py`'s reading is not
clearly an RFC break (`specificity` in `design/rfc9309-matcher.md`, a silent point).

### 10. Allow on a tie, and a trailing `*`

Fixture `tie-disallow-first`: `Disallow: /x` / `Allow: /x`, path `/x`.
Reference: allow (`RobotsMatcher::disallow()` disallows only on a strictly
higher priority). `go`, `rtx`, `spb` disallow: the first rule wins a tie.
Control `tie-allow-first`: every library allows. Catalog
`esc-star-longer-pattern-wins` (`Disallow: /p` / `Allow: /p*`): reference
allow on `/p` and `/px`; `go`, `rtx`, `spb` drop the trailing `*`, tie, and
disallow. temoto/robotstxt v1.1.2 `parser.go`: "remove trailing "*""; its
`findRule` keeps the first of two rules of one length.

Verdict: library deviation; RFC 9309 §2.2.2 prefers Allow when an allow and a disallow rule are "equivalent" (a SHOULD, `tie` in `design/rfc9309-matcher.md`): the identical rules of `tie-disallow-first` are `recommended` allow, while `esc-star-longer-pattern-wins`, whose rules are not identical, is `choice` allow.

### 11. A group named by a prefix of the token

Fixtures `grp-prefix-name` (`User-agent: Foo` / `Disallow: /x`, then
`User-agent: *` / `Allow: /`, token `FooBot`) and `grp-google-prefix`
(`User-agent: Google`, token `Googlebot`). Reference: allow (the `*`
group; `HandleUserAgent` compares the whole token). `py`, `pro`, `go`
disallow. Fixture `grp-suffix-name` (`User-agent: Bot`): only `py`
disallows. Control `grp-news-only` (`User-agent: Googlebot-News`, token
`Googlebot`): every library allows. Catalog `grp-googlebot-image-fallback`,
token `Googlebot-Image`: the reference reads `*`; `py`, `pro`, `go` take the
`Googlebot` group. So does robotstxtr's v1 `google` ruleset with the `google`
backend, by Google's common-crawlers token listing rather than a prefix
match (ROBO-fbbmvbob); `allowed_by_robots_text()` reads `*`, as the
reference does.

Documented intent:

- `pro`: protego 0.7.0 `METADATA` (`can_fetch`): "a group applies when its
  product token appears in *user_agent* at a token boundary". The boundary
  is defined in `protego/_ruleset.py`: a start or a character outside
  letters, digits, `-` and `_`. The intent is matching a whole
  `User-Agent` header.
- `go`: temoto/robotstxt v1.1.2 `robotstxt.go` `FindGroup` quotes Google's
  spec ("the most specific user-agent that still matches") and implements
  it as the longest group name that prefixes the agent.
- `py`: CPython 3.15.2 `Lib/urllib/robotparser.py` `Entry.applies_to`
  takes a group whose name occurs anywhere in the agent's name token.

Verdict: library deviation. RFC 9309 §2.2.1 matches the product token
case-insensitively, whole (a fixed point of `design/rfc9309-matcher.md` 4.7).

### 12. Google cuts a file's `User-agent` value

`ExtractUserAgent` keeps the value's leading run of `[A-Za-z_-]`.
Catalog `grp-token-version-in-file` (`User-agent: Googlebot/2.1`, token
`Googlebot`): reference disallow; `py`, `pro`, `go`, `rs`, `rtx`, `spb`
allow. `grp-user-agent-with-space` (`User-agent: Foo Bot`): as `Foo`,
reference disallow, `py`, `pro`, `rs`, `js`, `rtx`, `spb` allow; as
`FooBot`, reference allow, `go` disallows (its value ends at the space, and
`foo` prefixes `foobot`, class 11). `grp-digit-in-token` (`User-agent: Bot2`): as `Bot2`,
reference allow and **every library disallows**; as `Bot`, reference
disallow and every library but `jv` allows. Since ROBO-mtmkpwuf the v1 path
refuses the token `Bot2` (outside the RFC 9309 identifier rule) and decides
nothing; `allowed_by_robots_text()` keeps the reference's allow.

Documented intent: robots-parser 3.0.1 `Robots.js` `formatUserAgent`
"removing any version numbers" (so `js` agrees on the version form);
texting_robots 0.2.2 `src/lib.rs` compares the lower-cased agent to the
whole value. Others: none found.

Verdict: library deviation. The `Bot2` row is a class where every library
agrees against the reference and robotstxtr; investigated below.

### 13. Escapes compared octet for octet

The matcher compares escapes as written, upper-casing those in a rule only
(`MaybeEscapePattern`). Libraries normalize instead:

| Fixture, path | Reference | Libraries that disallow |
|---|---|---|
| catalog `esc-pct2f-rule-slash-url` (`Disallow: /a%2Fb`), `/a/b` | allow | `py` `rtx` `spb` |
| catalog `esc-slash-rule-pct2f-url` (`Disallow: /a/b`), `/a%2Fb` | allow | `py` `rtx` `spb` |
| `esc-query-slash` (`Disallow: /p?q=a%2Fb`), `/p?q=a/b` | allow | `py` `rtx` `spb` |
| catalog `esc-pct7e-rule-tilde-url` (`Disallow: /%7Ejoe`), `/~joe` | allow | `py` `pro` `jv` `rtx` `spb` |
| catalog `esc-tilde-rule-pct7e-url` (`Disallow: /~joe`), `/%7Ejoe`, `/%7ejoe` | allow | `py` `pro` `jv` `rtx` `spb` |
| `esc-upper-rule` (`Disallow: /a%3Cb`), `/a%3cb` | allow | `py` `pro` `jv` `js` `rtx` `spb` |

Documented intent: protego 0.7.0 `protego/_utils.py` `_quote`: "Escapes
other than those of the characters in *kept* are decoded" (it keeps `%2F`
and `%25`); CPython 3.15.2 `Lib/urllib/robotparser.py` `normalize` decodes
and re-escapes both sides; robots-parser 3.0.1 `Robots.js`
`urlEncodeToUpper` upper-cases escapes on both sides. Others: none found.

Verdict: library deviation. RFC 9309 §2.2.2 decodes an unreserved escape
such as `%7E` and keeps a reserved one such as `%2F`. Every library in the
table above that decodes `%7E` follows the RFC there; `py`, `rtx` and `spb`
break it on `%2F`. The MUST is stated for the URI; whether a rule's `%7E`
is decoded too is silent (`rule_decoding` in `design/rfc9309-matcher.md`),
so `esc-pct7e-rule-tilde-url` is `choice` disallow, while the `%2F` cases
are `required`.
`design/edge-case-catalog.md` records the Google side, and the validator
warns on such a rule with `rule_escaped_unreserved` (ROBO-gaczsrgj).

### 14. A lower-case escape in a rule: every library differs

Catalog `esc-lower-hex-rule`: `Disallow: /a%3cb`. Path `/a%3cb`:
reference allow, **every library disallows**. Path `/a%3Cb`: reference
disallow, `go` and `rs` allow (they compare the rule as written). Investigated
below.

### 15. Raw non-ASCII in the URL or the rule

Catalog `enc-escaped-rule-raw-url` (`Disallow: /caf%C3%A9`), URL with a raw
`é`: reference allow, **every library disallows**: each escapes the URL
before matching; the matcher never does. Catalog
`enc-nonascii-rule-raw-url` (`Disallow: /café`): on the raw URL every
library but `go` disallows; on `/caf%C3%A9` reference disallow and `go`
allows, since `go` escapes the URL but not the rule. texting_robots 0.2.2
`src/lib.rs`: "Paths outside ASCII must be percent encoded" (both sides).
Investigated below.

### 16. A raw space in a rule: every library differs

Catalog `esc-space-in-rule`: `Disallow: /a b`. Path `/a%20b`: reference
allow (the rule keeps its raw space; `MaybeEscapePattern` escapes only
non-ASCII bytes), **every library disallows**. Path `/a`: `go` disallows
(its tokenizer ends the value at the space). Investigated below.

### 17. A line past 16,663 bytes: every library differs

Catalog `size-long-line`: `Disallow: /` + 16,700 `a` + `/secret`, its long
path. Reference: disallow (`ParseRobotsTxt` cuts the line at `kMaxLineLen`,
leaving a shorter prefix rule); **every library allows**: none cuts a line.
Investigated below.

### 18. Lone CR line endings (`rtx`, `spb`)

Fixture `cr-only`: `User-agent: *` CR `Disallow: /x` CR, path `/x`; catalog
`blank-cr-only`, `blank-mixed-endings`. Reference: disallow
(`ParseRobotsTxt` ends a line at CR, LF or CR LF). `rtx` and `spb` allow,
as if a CR alone did not end a line and the rules ran into one line; on
the LF-terminated lines of `blank-mixed-endings` they agree.
This is the allow-leaning class with no path feature. Documented intent:
none found. Verdict: library deviation; RFC 9309 §2.2 (a fixed point of `design/rfc9309-matcher.md` 4.7) counts a CR as a
line end.

### 19. A rule before the first `User-agent`

Fixture `rule-before-agent`: `Disallow: /x` / `User-agent: *` /
`Disallow: /y`. Reference: `/x` allow (`HandleDisallow` ignores a rule
before any agent, `seen_any_agent()`), `/y` disallow. `rtx` and `spb`
disallow `/x`: the orphan rule joins the `*` group (with a named group
instead of `*`, they agree). `go` fails the parse (Errors). Documented
intent: temoto/robotstxt v1.1.2 `parser.go`: "Error if no current group".
Verdict: library deviation.

### 20. The query as the URL parser rewrites it

| Fixture (rule), path | Reference | Libraries that allow | Cause |
|---|---|---|---|
| `q-empty` (`Disallow: /p?`), `/p?` | disallow | `js`; `go` (runner) | the empty query and its `?` are dropped |
| `q-apostrophe` (`Disallow: /p?a='x'`), `/p?a='x'` | disallow | `rs` `js` | the URL parser escapes `'` in a query to `%27`, the rule keeps it |
| `q-quote` (`Disallow: /p?a="x"`), `/p?a="x"` | disallow | `jv` | not isolated: `crawler-commons` ships no source |
| `q-equals` (`Disallow: /*sort=`), `/a?sort=1` | disallow | `py` | `py` escapes `=` in a pattern's path part, not in the URL's query |

Controls `q-star` (`Disallow: /*?`), `q-literal`, `q-dollar`: every library
agrees. Documented intent: robots-parser 3.0.1 `Robots.js` `_getRule`
matches `pathname + search` of a WHATWG `URL`; texting_robots 0.2.2
`src/lib.rs`: "The Url library performs percent encoding". Others: none
found.

Verdict: library deviation, except `go` on `q-empty`: temoto takes a path
string, and the runner appends `?` and the query only when the query is
not empty, so that row is the runner's adaptation, not temoto's.

### 21. A dot segment in the path (`rs`, `js`)

Fixture `dot-segment`: `Disallow: /a/./b`, path `/a/./b`. Reference:
disallow. `rs` and `js` allow: their URL parsers remove `/.` before
matching. Documented intent: as class 20. Verdict: library deviation.

robotstxtr's v1 facades now answer as `rs` and `js` do by default: since
schema revision `2026-11-21.1` they remove dot segments from the URL
(`url_normalization = "rfc3986"`, RFC 3986 §5.2.4) and match `/a/b`, which
`Disallow: /a/./b` does not match, so v1 allows. `url_normalization =
"whatwg"` (schema revision `2026-11-21.2`) matches `/a/b` too. The rule is
not normalized.
With `url_normalization = "none"` v1 disallows, as the reference and the
legacy functions do, and the recorded answers above are taken that way
([ADR 0002](adr/0002-evaluator-url-preprocessing.md), ROBO-bnvdmdjr).

### 22. `Allow: /index.html` also allows the directory

Fixture `index-html`: `Disallow: /` / `Allow: /index.html`, path `/`.
Reference: allow (`HandleAllow`'s "Google-specific optimization": an
allowed `index.htm` or `index.html` also allows its directory, as `/$`). `pro` and `jv` agree; `py`,
`go`, `rs`, `js`, `rtx`, `spb` disallow. protego 0.7.0
`protego/_ruleset.py` `allow()`: "If index.html is allowed, we interpret
this as / being allowed too". Verdict: library deviation from a
Google-specific rule that RFC 9309 does not have.

The rule's boundaries (ROBO-yuqtnqbj; measured 2026-11-18 against the
pristine reference at `22b355ff855419e6a3ff8ff09c0ad7fdb17116f9`; current
upstream `HEAD` not re-checked). `HandleAllow` runs it only when the Allow
pattern does not match the path. It takes the pattern from its last `/`; if
that part starts with `/index.htm` (case-sensitive), it retries the pattern
up to and including that `/`, plus `$`, on the same line. So:

- Any suffix qualifies: `index.htm`, `index.html`, `index.htmXYZ`,
  `index.html.bak`, `index.htm?x=1`, `index.htm$` and `index.htm%2Fchild`
  (an escaped slash is not a `/`) all reopen `/d/` under `Disallow: /`.
  `Index.html`, `index.ht` and `index.htm/child` do not. The upstream source
  comment names only `index.htm` and `index.html`: a source/comment
  discrepancy, not evidence of what Googlebot does.
- The retried pattern is end-anchored: `/d/?q=1`, `/d/?` and `/d/x` stay
  disallowed. `Allow: /a/b/index.html` reopens `/a/b/`, not `/a/`.
- The last `/` is searched over the whole pattern, query included:
  `Allow: /a?q=/index.html` allows `/a?q=/`, not `/a/`;
  `Allow: /d/index.html?q=/x` does not reopen `/d/`, `?q=x` does; `Allow:
  /d/index.html/` does not.
- The retried pattern's priority is its own length (`/d/$`: 4), so it beats
  `Disallow: /d/` and loses to `Disallow: /d/*$`.
- Allow only: `Disallow: /d/index.html` does not close `/d/`.
- robotstxtr reports the original Allow, its line and its pattern as written
  (`matched_rule_value` `/d/index.htmXYZ`, never `/d/$`), on every Google
  entry point; so does the reference's `matching_line()`.
- The local Bing (robotstxtbing 0.5.0) and Yandex (robotstxtyandex 0.6.0)
  backends have no such rule: they disallow every fallback case on the
  `Disallow` line. These are local-backend predictions, not vendor
  observations. Both testers were asked `/` under `Disallow: /` and
  `Allow: /index.html`. Yandex's prohibits it, as our backend does
  (2026-07-12, 2026-12-27 and 2026-12-30), and so it does with `/index.htm`
  (the last two dates). Bing's allows it on two dates (2026-12-17 and 2026-12-19).
  In every form asked since (to 2026-12-31) it has the rule above, which our
  backend does not have yet (#81). The cases, asked or not, are in
  [tester-shape-coverage.md](tester-shape-coverage.md).

Fixtures and the reference's recorded answers: the `index` family of
`dev/google-fidelity/fixtures/cases.R`. The suite holds the rule for Google and
RFC 9309: `index-html-fallback` and the `index-fallback-*` cases in
`tests/spec/compliance.jsonl`. Most of those cases hold Yandex's answer too, and
`test-matcher-rules.R` holds the one its tester gave. No test holds Bing's (#81).

### 23. Lines `go`'s tokenizer reads differently

Catalog `cmt-hash-in-rule` (`Disallow: /a#b`): reference disallow on `/a`
and `/abc`; `go` allows (a `#` starts a comment only at a token's start,
so the rule stays `/a#b`). Catalog `oth-space-before-colon`
(`Disallow : /a`): reference disallow; `go` allows (the key is not
recognized). temoto/robotstxt v1.1.2 `scanner.go` splits a line into
whitespace-separated tokens. Documented intent: none found. Verdict:
library deviation; RFC 9309 §2.2 allows whitespace before the colon and
starts a comment at any `#`.

### 24. UTF-16 bodies

Catalog `enc-utf16le-bom`, `enc-utf16be-bom`, `enc-utf16le-no-bom`, path
`/a`. Reference: allow on all three. `jv` disallows the two with a BOM (it
decodes them as UTF-16). `rtx` and `spb` disallow all three, an effect of
the runner, which drops NUL bytes. robotstxtr disallowed
`enc-utf16le-no-bom` for the same reason when the comparison ran; its
Google backend now ends each line at its first NUL, as the reference does,
and allows (ROBO-pvqrfvol, Result). Documented intent: none found. Verdict: library deviation (`jv`); runner adaptation (`rtx`,
`spb`). RFC 9309 §2.3 requires UTF-8; how a body that is not UTF-8 is read
is a MAY (`encoding` in `design/rfc9309-matcher.md`), so the UTF-16 rows
are `choice` allow.

### 25. A Latin-1 byte in a rule

Catalog `enc-latin1-rule`: `Disallow: /caf` + byte `E9`. Path `/caf%E9`:
reference disallow (`MaybeEscapePattern` escapes the byte); `go`, `rs`,
`jv`, `js` allow; `pro` fails (Errors). Path `/caf%C3%A9`: reference allow;
`pro` fails, the others allow. Documented intent: none found. Verdict:
library deviation; the file breaks RFC 9309 §2.3, which leaves its reading
to the implementor.

### 26. A bare `Disallow: *` (`go`)

Fixture `star-bare-named`: `User-agent: *` / `Disallow: /private/` /
blank / `User-agent: GPTBot` / `Disallow: *`, token `GPTBot`, paths `/`
and `/news/article-1`; `star-nospace-named`, the same with `Disallow:*`;
`star-bare-star`: `Disallow: *` in the `*` group, token `FooBot`;
`star-trailing-space`: `User-agent: GPTBot` / `Disallow: *` followed by a
space and a tab, path `/news/article-1`. Reference: disallow on every one
of these rows (`RobotsMatchStrategy::Matches` lets the `*` match any run
from the path's first octet). `go` allows all of them. Control
`star-slash-control` (`Disallow: /*` in place of `Disallow: *`): every
library disallows. On `star-bare-named` with token `FooBot`, which reads
only the `*` group, every library allows `/news/article-1`.

`py` disallows. CPython 3.15.2 `Lib/urllib/robotparser.py`
`RuleLine.__init__` compiles any path holding a `*` with
`translate_pattern()`, whose `parts[-1] = f'.*{parts[-1]}'` turns `*` into
the regular expression `.*`, matched from the path's start
(`pattern.match`), so the rule matches every path. The matrix's `py` column
is CPython 3.15.2, the version the runner environment pins. The reading
depends on the version: probed with the stdlib alone on these fixtures,
CPython 3.13.18 and 3.14.10 disallow as 3.15.2 does, while CPython 3.12.16
allows every path. Its `RuleLine.__init__` stores `urllib.parse.quote(path)`,
which escapes `*` to `%2A`, and its `RuleLine.applies_to` returns
`self.path == "*" or filename.startswith(self.path)`, so the rule matches
nothing. 3.12 reads `Disallow: /*` as matching nothing too. Cui et al.'s
claim that `urllib.robotparser` reads `Disallow: *` as full access thus
holds for CPython 3.12 and earlier, not for the current parser. Their
weather.com snippet also hands `RobotFileParser.set_url()` the homepage,
not `/robots.txt`. An HTML body gives full access in every library and in
the reference: the catalog rows `content-spam-html`,
`content-html-script-first` and `redirect-cross-host-html` are allowed on
every path by all of them (`catalog-answers.csv`). Their result may come
from that, not from the `*` rule.

`go` is the one library here that agrees with Cui et al.'s claim.
Documented intent: none found. The mechanism was not traced in its source.
temoto/robotstxt v1.1.2 `parser.go` has both class 10's "remove trailing
"*"" and class 8's "add leading "/" if missing". The allow fits only if the
`*` is removed first and an empty value then skips the `/` prefix, leaving
an empty `Disallow`, which allows; prefixed first, `*` would become `/*` and
disallow everything. That order was not traced. Verdict: library deviation.
`Disallow: *` lies outside RFC 9309 §2.2's path-pattern grammar, which
requires a leading `/`; the validator reports it (`rule_star_led_pattern`).
robotstxtr's readers disallow on every one of these bodies for the tokens
checked: the google reader with `GPTBot` and `Googlebot`, the bing reader
with `bingbot`, the yandex reader with `Yandex`. The bing and yandex readers
decide only their own tokens: given `GPTBot` they return no decision (an
`NA` `url_decision` with reason `unsupported_profile` or
`unsupported_product_token`), a labeled refusal, not an allow.

### Control: an AI group inserted into a `*` group

Fixture `grp-ai-inserted-blank`: `User-agent: *` / `Disallow: /tmp/` /
`User-agent: GPTBot` / `User-agent: Google-Extended` / `Disallow: /` /
blank / `Disallow: /private/` / `Allow: /search?`, the shape Cui et al.
report (their mashable.com example). `grp-ai-inserted-noblank` is the same
with no blank line. Tokens `GPTBot`, `Google-Extended` and `FooBot`.
Reference: the lines after the AI group's `User-agent` lines join the AI
group, a blank line or not, so `GPTBot` and `Google-Extended` are allowed
on `/search?q=1` (`Allow: /search?`, 8 octets, beats `Disallow: /`) and
disallowed on `/news/article-1`. `FooBot` is allowed on `/private/x` and
disallowed on `/tmp/x`. Reverse order, `grp-ai-first` (the AI group with
`Disallow: /` first, then the `*` group with all three rules): the AI
tokens are disallowed on `/search?q=1`, and `FooBot` is disallowed on
`/private/x` and allowed on `/search?q=1`. Every library agrees on every
row. RFC 9309 §2.1 reads the grouping the same way: a group runs from its
`User-agent` lines to the next `User-agent` line. CPython 3.15.2 `parse()`
skips a blank line (`if not line: continue`) and starts a new entry only
at a `user-agent` line that follows a rule (`state == 2`). CPython 3.12.16
reads it differently: its `parse()` ends a group at a blank line and drops
the rules that follow until the next `User-agent` line, and with no blank
line it lets the first matching rule decide. Either way it disallows
`GPTBot` on `/search?q=1`.

## Every library against the reference

Five rows have all eight libraries agreeing with each other and against
the reference, robotstxtr siding with the reference. Each was investigated:

| Class | Row | Verdict and source |
|---|---|---|
| 12 | `User-agent: Bot2`, token `Bot2` | Deliberate. Upstream `ExtractUserAgent` keeps `[A-Za-z_-]` only, and RFC 9309 §2.2.1 allows only letters, `_` and `-` in a product token, so `Bot2` is not a valid token. The validator reports `user_agent_cut`, naming `Bot` (ROBO-zvhrayhx); it is info, since no Google crawler reads `Bot` (ROBO-txnzyugl). As a caller token, the v1 path refuses `Bot2` as input (ROBO-mtmkpwuf); `allowed_by_robots_text()` sides with the reference. |
| 14 | `Disallow: /a%3cb`, path `/a%3cb` | Deliberate fidelity to upstream (`MaybeEscapePattern` upper-cases the rule's escape, never the URL's). The validator warns (`rule_lowercase_escape`). |
| 15 | `Disallow: /caf%C3%A9`, raw `é` in the URL | Deliberate: a caller contract. The matcher never escapes the URL, and `allowed_by_robots_text()` leaves supplying an escaped URL to the caller (`design/edge-case-catalog.md`, `enc-nonascii-rule-raw-url`). RFC 9309 §2.2.2 escapes both sides, as every library does. |
| 16 | `Disallow: /a b`, path `/a%20b` | Deliberate fidelity to upstream (`MaybeEscapePattern` escapes non-ASCII bytes only). A space is not valid in an RFC 9309 path pattern (§2.2). The validator warns (`rule_inner_whitespace`). |
| 17 | `size-long-line` | Deliberate: upstream's `kMaxLineLen` line buffer; the validator reports it (`line_too_long`). RFC 9309 sets no line limit. |

Class 1 was handed over as a sixth such class; it is not one, since `jv`
stacks as Google does. Its verdict (deliberate, Google's documented
behavior) is in class 1.

## Errors and API constraints

| Library | Input | What happens |
|---|---|---|
| `jv` | the token `*` (`err-star-token`) | `IllegalArgumentException`: "Parameter 'robotNames': the wildcard user-agent ('*') should not be included". An API constraint: every other token runs. robotstxtr's v1 path refuses `*` as input too, as outside the RFC 9309 identifier rule (ROBO-mtmkpwuf), and records `NA`; `allowed_by_robots_text()` answers. |
| `go` | `Crawl-delay: soon` (`err-crawl-delay-text`) | the whole parse fails ("strconv.ParseFloat: parsing "soon": invalid syntax"), so no URL gets an answer |
| `go` | a rule before any `User-agent` (`rule-before-agent`, catalog `grp-rule-before-user-agent`, and `enc-bom-doubled`, whose BOM hides the `User-agent` line) | the whole parse fails ("Disallow before User-agent") |
| `rtx` | a line whose field name is empty (`:` or `: x`) as the first field line (`err-empty-field`: `:` / `User-agent: *` / `Disallow: /x`; `:` alone also triggers it) | "'names' attribute [2] must be the same length as the vector [0]", from `robotstxt`'s own parser; `spb` reads the same body |
| `pro` | a byte that is not UTF-8 in a rule (catalog `enc-latin1-rule`) | `UnicodeEncodeError` ("surrogates not allowed") while quoting the rule, on every URL; an effect of the runner's `surrogateescape` decoding meeting protego's UTF-8 encode |

Every library ran on every input; none was left out. The rows above are
the only ones without an answer.

## Reproducing

```sh
Rscript dev/library-comparison/run.R <libcmp> [out_dir]
```

`<libcmp>` is the one-command-per-library runner (its interface is in the
script's header). The script rebuilds the manifests from the committed
fixtures, writes `matrix.tsv` and `catalog-answers.csv`, and exits 1 when
a class fixture's live answer drifts from the answer recorded in its
`manifest.csv`, when a catalog row's live answer drifts from the committed
`catalog-answers.csv`, when that file misses a catalog row or column or
names a row that is gone, when robotstxtr differs from the reference on a
row its expected-split list does not name (the list covers the v1 path
only; `allowed_by_robots_text()` must agree everywhere), or when a named
row stops differing. To refresh the record once a drift is understood,
copy the output's `catalog-answers.csv` over the committed one. It stops
with a message when `google-ref` gives no answers. The pinned test reads
the same fixtures and checks robotstxtr's recorded answer on every class
and catalog row, with no runner.
