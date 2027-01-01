# How the Google, Bing and Yandex backends differ

As of 2027-01-01, at robotstxtr ee55c1f, with robotstxtbing 0.6.0 and
robotstxtyandex 0.6.0. Tracking: ROBO-gqcjmekm, ROBO-tteivedo, #262.

The tables come from a script, and the last union replay ran the libraries that
the package vendors now. [engine-disagreements.md](engine-disagreements.md) explains
each difference.

robotstxtr can read a robots.txt file with Google's own matcher or with one of
two independent libraries that imitate Bing and Yandex. This page says where
their answers differ, what changed when the two libraries were corrected, what
each statement rests on, and what nobody has measured.

A library's answer is not a crawler's. The Bing and Yandex libraries follow
what those engines' webmaster testers showed, and a tester may read a file
differently from the crawler.

## What differs today

These are the main ones. In this list "Google", "Bing" and "Yandex" mean the
three libraries, not the engines. Those with a class number are explained, with
their sources, in [engine-disagreements.md](engine-disagreements.md).

- **Where a group of `User-agent` lines ends** (class 1). On Google only an
  `Allow` or `Disallow` line ends the run. On Bing another directive or an
  unknown field also ends it, and so does a line without a colon such as
  `Crawl-delay 5` or `Foobar baz`, but not a single word; on Yandex any other line with a colon does, and so do blank
  lines and comments.
- **An empty `User-agent:` line after a rule** (class 12). Google and Yandex
  end the group there. Bingbot does so at a bare line directly below a rule
  with a value in a group named only by `*`. The other Bing readings keep
  the group. Between two names all three backends skip the empty line.
- **A byte-order mark at the start** (class 2). Google and Yandex skip it.
  Bing loses the first line.
- **A crawler name with a suffix** (class 3). Google accepts `bingbot/2.0` and
  `Yandex/2.0`. Bing accepts `/`, a space or `*` after `bingbot`. Yandex
  accepts only a beginning of `YandexBot/3.0`.
- **Accented and other non-ASCII letters in a rule** (class 6). Google escapes
  them, so the rule works on an escaped URL. On Yandex the rule matches
  nothing. On Bing it matches nothing when the letter is in a measured set,
  and is otherwise compared byte for byte.
- **Which matching rule wins** (class 10). Yandex does not count `*` or a final
  `$` in a rule's length. Google and Bing do.
- **Escapes in the URL** (classes 6 and 11). Before it compares, Yandex puts
  them in upper case, escapes raw non-ASCII letters, and decodes escapes of
  characters that need none, such as `%7E` (`~`) and `%62` (`b`). It leaves the
  rule alone, so a rule with `%3c` or `%7E` never matches there, and
  `Disallow: /~user` blocks `/%7Euser` on Yandex only. Google and Bing compare
  the URL as given.
- **Misspelled or extended field names** (classes 13 and 14). Google accepts
  any name that starts with a known one or with one of its typos, such as
  `DisallowAITraining` and `Disalow`, in any letter case. Yandex accepts none.
  Bingbot and AdIdxBot accept the spellings in §9.2.4 of the Bing spec,
  including `DisallowAITraining`. Only Bingbot reads `AllowAITraining` as
  `Allow`. Both read `Disallow /a:/b` as `Disallow: /b`.
- **An empty `Disallow:` beside a full block.** On Yandex the empty rule
  beats `Disallow: /`; Google and Bing keep the block (inventory row `ydx-empty-disallow`).
- **`index.htm` paths.** Google, Bingbot and AdIdxBot also try an Allow
  of such a page as its folder with a final `$`. Yandex does not.

Line endings and a space before the colon no longer separate the three
libraries.

## Which versions

The [union replay](union-replay.md) asked the three backends the same questions
before and after the corrections.

<!-- generated: identities -->

| Part | Replay, old side | Replay, new side (today's libraries) |
| --- | --- | --- |
| robotstxtr | 674471d | ee55c1f |
| google/robotstxt | 22b355f | 22b355f |
| robotstxtbing | 0.1.0 (tag object c82855d) | 0.6.0 (tag object 6d3c40f); the tag names commit a873cbc |
| robotstxtyandex | 0.2.0 (fdd60a7), profile yandex-0.1.0 | 0.6.0 (a3599b0), profile yandex-0.4.0 |

<!-- end: identities -->

The study news-ai-access uses robotstxtr ac11b88. That commit is newer than the
replay's old side but carries the same Bing and Yandex libraries.

## What changed for a study that uses ac11b88

The Bing and Yandex rows describe the libraries that the package vendors now. The
other rows were written at 8d9dcce, on 2026-12-13, and say nothing about later
commits. Each new side is only a candidate.

<!-- generated: impact -->

| Surface | Old | New | What changed | Evidence | Effect on the study's files | Not covered |
| --- | --- | --- | --- | --- | --- | --- |
| Google matcher | robotstxtr ac11b88; google/robotstxt 22b355f | robotstxtr 8d9dcce (candidate); google/robotstxt 22b355f | nothing in the matcher or its binding; the v1 functions now refuse a product token outside A-Z, a-z, _ and - (ROBO-mtmkpwuf) | git diff ac11b88 8d9dcce -- src/robots.cc src/robots.h src/matcher_binding.cpp R/google-batch-v1.R is empty | measured in the study project (NEWS-ghmvpjnl) | commits after the study's last comparison |
| URL preprocessing in the v1 functions | robotstxtr ac11b88 | robotstxtr 8d9dcce (candidate) | literal dot segments and userinfo are removed from the URL before matching; url_normalization = "none" gives the old target | ROBO-bnvdmdjr; design/adr/0002-evaluator-url-preprocessing.md; replay cause url-normalization-rfc3986 | not measured | how often a stored URL holds a dot segment |
| Bing backend | robotstxtbing 0.1.0 (tag object c82855d, commit 1f2431b) | robotstxtbing 0.6.0 (tag object 6d3c40f, commit a873cbc) | CR ends a line; /, a space, \*, a dot or a digit after bingbot, and a dot or a digit after adidxbot, still name the crawler; rules with characters of the measured inert set are ignored; an unrecognized line without a colon ends a User-agent run when it has two words, and so does Crawl-delay 5, but a single word does not; the field names of the Bing spec, 9.2.4, such as Disalow, Allowed, User-agents and DisallowAITraining, are obeyed in listed spellings for bingbot and adidxbot, AllowAITraining for bingbot only; so are some rules without a colon, such as Disallow /x, and a rule whose first colon stands inside its path; an Allow of an index page opens its folder too; for bingbot a bare User-agent: line below a rule ends a \* group; only the first 512,000 bytes are read; robotstxtr reads an unmarked UTF-8 URL as its bytes under LC_ALL=C | ROBO-jtsmzesl, ROBO-gwmdrbrv, ROBO-mtjcdmjm, ROBO-spssfbdo, ROBO-tteivedo, ROBO-eaeawkwc (2d16964), #76, #81, #86, #66, #127, #173, #174, #175, #238; replay causes bing-\* | not measured | the CR, slash, space and star suffix, two-word, AllowAITraining, colon-in-path, bare User-agent and LC_ALL=C changes have no changed replay leg; they rest on inst/bing-corpus, design/robotstxtbing-v2-spec.md and inventory row tem-lc-all-c; what the library added since 0.3.0 rests on tester readings, with no accepted expectation; crawler logs of Bingbot on our test hosts cover three points. Bingbot stopped reading between 500,100 and 512,000 bytes. On two dates it obeyed Allow /x without a colon tied with a Disallow of the same path, but on one date it did not obey a longer Allow /x/y, which the library obeys (#66). On one date (2026-12-31) Bingbot did not read User-agent Other without a colon as the start of a new group. The library does |
| Yandex backend | robotstxtyandex 0.2.0 (commit fdd60a7), profile yandex-0.1.0 | robotstxtyandex 0.6.0 (commit a3599b0), profile yandex-0.4.0 | a byte-order mark is skipped (Y1); space before the colon is trimmed (Y3); in the target, raw non-ASCII bytes are escaped (Y4), escapes are put in upper case (Y7) and escapes of unreserved characters are decoded, so a rule written with %7E or %62 matches nothing; any other line with a colon, a blank line or a comment ends a User-agent run (Y5), and a line with text and no colon is skipped; CR ends a line (Y6); an empty User-agent value is skipped (Y8); groups are chosen by the longest prefix of YandexBot/3.0, and for YandexAdditionalBot by a ranked list of names; robotstxtr reads an unmarked UTF-8 URL as its bytes under LC_ALL=C | ROBO-jtsmzesl, ROBO-kuxdvvpi, ROBO-ofsrftdt, ROBO-spssfbdo, ROBO-polznjqh, ROBO-akmpmvht, ROBO-gwmdrbrv, ROBO-xpzkfjbj, ROBO-hegmdbon, ROBO-eaeawkwc (2d16964), #93, #203; replay causes yandex-\* | not measured | Y1, Y6, Y8, the choice by YandexBot/3.0 and the LC_ALL=C change have no changed replay leg; they rest on inst/yandex-corpus and inventory row tem-lc-all-c |
| Tokens without a profile of their own on Bing and Yandex | no decision | any RFC 9309 identifier token, such as Claude-User, is decided by its own group, else \* | a change of this package's contract, not evidence about either engine | ROBO-bqfdoimn; replay class contract change | not measured | what Bing or Yandex do with a name that is not theirs |
| Validator | robotstxtr ac11b88 | robotstxtr 8d9dcce (candidate) | many new, split and regraded codes; a code with over ten rows of one severity is summarized unless per_line = TRUE | NEWS.md, development version | measured in the study project (NEWS-ghmvpjnl) | commits after the study's last comparison |
| Fetch and size limits | robotstxtr ac11b88 | robotstxtr 8d9dcce (candidate) | new response columns; opt-in read of a redirect destination's robots.txt; stricter URL and host reading; address-range guard fixes; the yandex ruleset's size line moved to 512,000 bytes | NEWS.md, development version; git log ac11b88..8d9dcce -- R/robots_fetch.R R/acquire.R R/fetch-policy.R | not measured | stored fetches stay as recorded; a new fetch is a new observation, not a re-read |

<!-- end: impact -->

The same table is in
[impact.tsv](../dev/backend-comparison/impact.tsv). The measurements belong to
the study project and are not repeated here. They cover Google's matcher and
the validator, and neither strict backend.

**The old study count.** The figure 12 of 19,065 is not a current estimate. It
belongs to ac11b88, whose Bing and Yandex libraries are the old ones. No new
figure replaces it.

## Which replayed answers changed, and why

The counts are answers of one backend to one question. The questions come from
test fixtures, so they do not say how often a cause occurs in published files.
"As written" keeps the crawler names of the fixture. "Names rewritten" replaces
them with `*`, so a library's way of matching names no longer matters. Where a
run of `User-agent` lines ends still does, and that cause has the most answers
in this column.

<!-- generated: changes -->

| What changed | Kind | Backends | As written | Names rewritten | Cause in changes.tsv |
| --- | --- | --- | ---: | ---: | --- |
| Any other line with a colon, a blank line or a comment ends a run of User-agent lines | matcher correction | yandex | 12 | 31 | `yandex-stack-end` |
| Escapes in the target are normalized, escapes in the rule are not | matcher correction | yandex | 10 | 15 | `yandex-escape` |
| Raw non-ASCII bytes in the target are escaped, so a raw rule matches nothing | matcher correction | yandex | 8 | 8 | `yandex-non-ascii` |
| A space or tab before the colon is ignored | matcher correction | yandex | 4 | 5 | `yandex-precolon-space` |
| A rule with a character of the measured inert set is ignored | matcher correction | bing | 4 | 2 | `bing-inert-non-ascii` |
| A field name misspelled in one of eleven exact ways, such as Disalow, is obeyed (the names read since 0.3.0) | matcher correction | bing | 2 | 6 | `bing-misspelled-field` |
| A rule without a colon, such as Disallow /x, is obeyed in a few exact forms | matcher correction | bing | 0 | 2 | `bing-no-colon-rule` |
| An Allow of an index page, such as /index.html, opens its folder too | matcher correction | bing | 0 | 1 | `bing-index-allow` |
| Only the first 512,000 bytes are read, not 524,288 | matcher correction | google | 1 | 0 | `google-body-limit` |
| robotstxtr removes literal dot segments from the URL before matching | preprocessing | bing, google, yandex | 4 | 6 | `url-normalization-rfc3986` |
| The Bing and Yandex backends decide any RFC 9309 identifier token, such as Claude-User, not only their own | contract change | bing, yandex | 1074 | 0 | `foreign-token-decided` |
| All |  |  | 1119 | 76 |  |

<!-- end: changes -->

The replay's old side ran robotstxtr 674471d, not ac11b88. That the Bing and
Yandex causes also apply to ac11b88 is inferred from the equal libraries; the
R code around them differs, and nobody ran the replay at ac11b88. Google's
512,000-byte limit was already in ac11b88, so that row is no change for the
study.

The table counts only the questions the old side was asked too. Two later steps
were also compared on the whole, larger set of 10,707 answers:

- robotstxtbing 0.2.0 to 0.3.0: 56 answers changed, all from Bing and all
  through a misspelled field name
  ([details](union-replay.md#what-robotstxtbing-030-changed)).
- robotstxtbing 0.3.0 to 0.6.0 and robotstxtyandex 0.4.0 to 0.6.0: 188 answers
  changed, 171 from Bing and 17 from Yandex, through ten causes
  ([details](union-replay.md#what-changed-since-8d9dcce)).

Changes that have no changed answer in any of these comparisons are named under
"Not covered" in the table above.

## What nobody has measured

These are the rows of the [evidence inventory](backend-evidence-inventory.tsv)
that are unresolved or still lack a test that would settle them. A date of
2026-11-23 or earlier means that the row was not refreshed for this page.

<!-- generated: open -->

| Row | Open point | Engine | What would settle it | Owner | Date |
| --- | --- | --- | --- | --- | --- |
| `gsa-multitoken` | AllowedByRobots() with several agents shares one priority hierarchy | google | no parity claim; executes only if a multi-token API is ever exposed | ROBO-zjkemhjf | 2026-11-18 |
| `gsa-double-slash` | GetPathParamsQuery() skips two leading slashes of a scheme-less input | google | no parity claim; upstream-only characterization | ROBO-zjkemhjf | 2026-11-18 |
| `gsa-bing-yandex-legs` | Bing and Yandex local backends on the audit's Google-shaped bodies | bing; yandex | no tester question is open. See design/tester-shape-coverage.md for the two-date answers adopted in robotstxtbing 0.6.0 | ROBO-traxexwm | 2026-11-18 |
| `ed-07-08-bing` | CR and CR CR LF end a line for Bing, as for Google and Yandex | bing | none in the library; a crawl-log reading of lone CR on Bingbot and of either form on AdIdxBot is ROBO-oxfpgdrx's | ROBO-oxfpgdrx | 2026-12-06 |
| `ed-13-14-bing` | a key that starts with disallow, allow or user-agent: Google reads it by prefix, the Bing backend by exact name, since 0.4.0 with sixteen misspelled names beside the correct ones, DisallowAITraining, User-agents and Allowed among them, each only in listed spellings, and some lines with no colon. Since 0.6.0 Bingbot alone also reads AllowAITraining | bing | a tester cell of each other exact key (User-agentfoo, User-agent-x, USER-AGENTS, Useragents) | BING-mfliihud | 2026-12-16 |
| `utw-tier-b-splits` | Tier B library splits: matching only, after \* rewrite | all | none: every changed leg has a cause in dev/union-replay/results-ee55c1f/changes.tsv; a split cell is not an independent mechanism and a derived body never joins tester evidence | ROBO-tnbhhzvk | 2027-01-01 |
| `utw-bing-yandex` | Bing against Yandex library differences | bing; yandex | library statement only: the 16 confirmed Bing legs rest on native Bing tester evidence (13 stacked-run cells, row ed-01-bing; 3 accepted Bing expectations, ows-around-colon and hexcase-pattern-lower); same-fixture tester rerun (BING-nnonuwkh with YDX-xxkuthzv; latest scope 49 capturable splits plus 10 calibration-deferred); none carries an engine claim alone | BING-nnonuwkh | 2026-07-24 |
| `utw-host-directive` | Host: between stacked agents (ydx-sgb-host) excluded with the IDNA cells | all | none here: reinstating the cells is a protocol amendment in robotstxt-cpp-bing | ROBO-tnbhhzvk | 2026-12-12 |
| `utw-idna` | cells on a host other than the neutral site: hostname-IDNA transport, where the host is the variable under test, and files served from a test origin | all | keep as an explicit exclusion; the served byte-order-mark and CR observations are left out by the same host rule, which the builder in robotstxt-cpp-bing owns | ROBO-tnbhhzvk | 2026-12-12 |
| `bing-latin1-sweep` | which raw Latin-1 and combining-mark rules Bing ignores, per profile | bing | a second tester date for the 88 single-date members; tester cells for an Allow rule with a member and for a member in a rule with \* or a final $ | BING-snztgvmf | 2026-12-16 |
| `tem-untested-bing` | target forms with no Bing tester evidence | bing | tester cells under the existing capture protocols (BING-mabpuxza; Unicode rows BING-snztgvmf) | BING-mabpuxza | 2026-12-12 |
| `tem-untested-yandex` | target forms with no Yandex tester evidence | yandex | tester cells under YDX-vakiowhn's protocol | YDX-vakiowhn | 2026-12-12 |
| `tem-crawler` | what each live crawler requests and compares for every target form | all | serve the probe fixtures and read the crawl logs; Google has no tester, so its cells are not testable | ROBO-oxfpgdrx | 2026-11-23 |

<!-- end: open -->

Not in the inventory as rows of their own:

- Whether Bing's tester reads `User-agent: bingbot, Yandex` as naming Bingbot.
  There is no tester evidence and no owner.
- What the two testers answered on an empty `User-agent:` line after a rule,
  `Allow: /index.htm`, separate empty `Disallow` groups and `Content-Signal` lines is in
  [tester-shape-coverage.md](tester-shape-coverage.md). The `yandex` backend gives
  Yandex's answers. The `bing` backend follows Bing's with robotstxtbing
  0.6.0. The Yandex tester gave `Allow: /index.html` no effect on `/`
  (2026-07-12, 2026-12-27 and 2026-12-30). The Bing Tester allows `/` there (2026-12-17 and 2026-12-19).
- The Yandex half of the same-fixture tester run: YDX-xxkuthzv.

## Evidence for every mechanism

One row per mechanism and engine, as in the inventory. "Yes" means that the row
records this kind of evidence, not that it agrees; "absent" means that the row
records none, which does not show that none exists.
A row marked "names rewritten" is a statement about libraries only. The
columns, kinds and dispositions are defined in
[backend-alignment.md](backend-alignment.md#evidence-inventory-robo-lohuovpm).

<!-- generated: dispositions -->

| Disposition | Rows |
| --- | ---: |
| `faithful-difference` | 40 |
| `local-fidelity-gap` | 0 |
| `contradicted-claim` | 5 |
| `unresolved-case` | 9 |
| `refuted-candidate` | 12 |
| `out-of-contract` | 6 |
| All | 72 |

<!-- end: dispositions -->

<!-- generated: matrix -->

| Row | Mechanism | Engine | Source read | Upstream run | Local library | Tester, pasted body | Tester, served file | Crawler | Disposition | Owner | Date |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gsa-index` | index fallback: any suffix after /index.htm allows the directory (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-yuqtnqbj | 2026-11-18 |
| `gsa-bom` | leading or partial BOM before the first key (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-keys` | a key that starts with Disallow is a Disallow (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-groups` | group merging and wildcard inheritance (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-agents` | User-agent value cut and \* followed by whitespace (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-escapes` | rule escape normalization against the target (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-eol` | line endings (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-nul` | embedded NUL in a User-agent value or a rule value (names rewritten) | google | absent | yes | yes | absent | absent | absent | out-of-contract | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-longline` | line longer than the matcher's line buffer (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-truncation` | what survives the 16,663-byte line cut (kMaxLineLen - 1) (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-truncation-113` | predicted: a retained colon retains a value (names rewritten) | google | yes | yes | absent | absent | absent | absent | refuted-candidate | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-truncation-control-118` | predicted: Disallow /x counted as 10 bytes (names rewritten) | google | yes | yes | absent | absent | absent | absent | refuted-candidate | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-colon` | first-colon split; space or tab fallback only without a colon (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-whitespace` | vertical tab trims the key but is no separator (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-priority` | pattern priority is its written length, stars included; Allow wins a tie (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-wildcard-83` | predicted: Disallow /a\*\* beats Allow /abc (names rewritten) | google | yes | yes | absent | absent | absent | absent | refuted-candidate | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-userinfo` | path extraction from a URL with userinfo (names rewritten) | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-vxmeoqcr | 2026-11-18 |
| `gsa-multitoken` | AllowedByRobots() with several agents shares one priority hierarchy | google | yes | absent | absent | absent | absent | absent | unresolved-case | ROBO-zjkemhjf | 2026-11-18 |
| `gsa-double-slash` | GetPathParamsQuery() skips two leading slashes of a scheme-less input | google | yes | absent | absent | absent | absent | absent | out-of-contract | ROBO-zjkemhjf | 2026-11-18 |
| `gsa-bing-yandex-legs` | Bing and Yandex local backends on the audit's Google-shaped bodies (names rewritten) | bing; yandex | absent | absent | yes | absent | absent | absent | unresolved-case | ROBO-traxexwm | 2026-11-18 |
| `gsa-doc-tensions` | Google documentation against the library source: trailing \*, field-name prefixes, per-line truncation, index suffixes | google | yes | yes | absent | absent | absent | absent | contradicted-claim | ROBO-coxzradt | 2026-11-18 |
| `ed-01-bing` | a non-rule line (Crawl-delay, Sitemap, unknown field) ends a stacked User-agent run, and so does a line with no colon where more words follow Crawl-delay or an unknown word, but not a single word | bing | absent | absent | yes | yes | absent | absent | faithful-difference | ROBO-glssaxva | 2026-12-16 |
| `ed-01-yandex` | a blank, comment, Crawl-delay, Sitemap, Host, Clean-param or unknown-field line ends the Yandex User-agent stack, and a line with no colon does not | yandex | absent | absent | yes | yes | absent | absent | faithful-difference | ROBO-akmpmvht | 2026-12-12 |
| `ed-01b` | an unknown field (Content-Signal:) seals a \* run before a __usage_ai-training group | bing | yes | absent | yes | absent | absent | absent | faithful-difference | ROBO-glssaxva | 2026-11-10 |
| `ed-02-bing` | a leading UTF-8 BOM spoils line 1 for Bing | bing | absent | absent | yes | yes | absent | absent | faithful-difference | ROBO-oxfpgdrx | 2026-11-13 |
| `ed-02-yandex` | Yandex skips a leading BOM, as Google does; Bing lets it spoil line 1 | yandex | absent | absent | yes | yes | yes | absent | faithful-difference | ROBO-kuxdvvpi | 2026-12-06 |
| `ed-03-bing` | bingbot/2.0, bingbot 2.0 and bingbot\* select the Bingbot group, and since robotstxtbing 0.5.0 a dot or a digit after bingbot or adidxbot selects that crawler's, as Google reads them; Yandex reads no such suffix | bing | absent | absent | yes | yes | yes | absent | faithful-difference | ROBO-mtjcdmjm | 2026-12-16 |
| `ed-03-yandex` | Yandex/1.0, Yandex\* and Yandex, Other do not select Yandex | yandex | absent | absent | yes | yes | absent | absent | faithful-difference | ROBO-glssaxva | 2026-11-13 |
| `ydx-prefix-selection` | YandexBot selects a group whose value is a case-insensitive prefix of YandexBot/3.0, at least Yandex, longest wins | yandex | absent | absent | yes | yes | absent | absent | faithful-difference | ROBO-hegmdbon | 2026-12-06 |
| `ed-04-yandex` | Yandex trims spaces and tabs before the colon, as Google and Bing do | yandex | absent | absent | yes | yes | absent | absent | refuted-candidate | ROBO-ofsrftdt | 2026-12-12 |
| `ed-04-bing` | whitespace before the colon on Bing | bing | absent | absent | yes | yes | absent | absent | refuted-candidate | ROBO-glssaxva | 2026-11-10 |
| `ed-05` | a blank line inside a group | all | absent | absent | yes | yes | absent | absent | refuted-candidate | ROBO-glssaxva | 2026-11-10 |
| `ed-06-bing` | a raw rule with a character of Bing's measured inert set (Latin-1 and some combining marks) matches nothing; any other raw rule is compared as bytes | bing | absent | absent | yes | yes | absent | absent | faithful-difference | ROBO-spssfbdo | 2026-12-12 |
| `ed-06-yandex` | a raw non-ASCII rule matches nothing in Yandex; the escaped rule matches escaped and raw targets | yandex | absent | absent | yes | yes | absent | absent | faithful-difference | ROBO-spssfbdo | 2026-12-12 |
| `ed-07-08-bing` | CR and CR CR LF end a line for Bing, as for Google and Yandex | bing | absent | absent | yes | yes | absent | yes | refuted-candidate | ROBO-oxfpgdrx | 2026-12-06 |
| `ed-07-08-yandex` | CR and CR CR LF end a line for Yandex, as for Google and Bing | yandex | absent | absent | yes | yes | yes | absent | refuted-candidate | ROBO-gwmdrbrv | 2026-12-06 |
| `ed-09` | a literal % in a pattern | yandex | absent | absent | yes | absent | absent | absent | refuted-candidate | ROBO-glssaxva | 2026-11-10 |
| `ed-10` | Yandex rule length ignores \* and a final $; precedence ties | yandex | yes | absent | yes | yes | absent | absent | faithful-difference | ROBO-glssaxva | 2026-11-13 |
| `ed-bing-ties` | Bing ranks by raw byte length, \* and $ included; groups merge; Allow wins a tie | bing | absent | absent | yes | yes | absent | absent | faithful-difference | ROBO-glssaxva | 2026-11-13 |
| `ed-11` | Yandex upper-cases the target's escapes, decodes those of unreserved characters and compares the rule as written | yandex | absent | absent | yes | yes | absent | absent | faithful-difference | ROBO-polznjqh | 2026-12-12 |
| `ed-12` | an empty User-agent: inside a stack keeps the Yandex group, as on Google and Bing | yandex | absent | absent | yes | yes | absent | absent | refuted-candidate | ROBO-xpzkfjbj | 2026-12-06 |
| `ed-13-14` | a key that starts with disallow, allow or user-agent: Google reads it by prefix, the Yandex backend by exact name; the Bing side is row ed-13-14-bing | yandex | yes | absent | yes | yes | absent | absent | faithful-difference | ROBO-glssaxva | 2026-11-10 |
| `ed-13-14-bing` | a key that starts with disallow, allow or user-agent: Google reads it by prefix, the Bing backend by exact name, since 0.4.0 with sixteen misspelled names beside the correct ones, DisallowAITraining, User-agents and Allowed among them, each only in listed spellings, and some lines with no colon. Since 0.6.0 Bingbot alone also reads AllowAITraining | bing | yes | absent | yes | yes | absent | absent | faithful-difference | BING-mfliihud | 2026-12-16 |
| `ed-14-sitemap` | a key that starts with sitemap | bing; yandex | absent | absent | yes | absent | absent | absent | refuted-candidate | ROBO-glssaxva | 2026-11-10 |
| `bing-fieldname-frame` | the Bing tester obeys misspelled field names inside Google's register; since 0.4.0 the library obeys sixteen of them for bingbot and adidxbot alike, each only in listed spellings (spec 9.2.4); 0.6.0 also reads AllowAITraining for bingbot only | bing | absent | absent | yes | yes | absent | absent | faithful-difference | ROBO-tteivedo | 2026-12-16 |
| `utw-tier-a-bounded` | a native fixture names one engine; at 674471d the other strict backend returned no decision, at 77483be it decides by generic selection | bing; yandex | absent | absent | yes | absent | absent | absent | out-of-contract | ROBO-tnbhhzvk | 2026-12-12 |
| `utw-fragment` | an unencoded # in the target is stripped by the adapter before matching (names rewritten) | all | absent | absent | yes | absent | absent | absent | out-of-contract | ROBO-tnbhhzvk | 2026-12-12 |
| `utw-tier-b-splits` | Tier B library splits: matching only, after \* rewrite (names rewritten) | all | absent | absent | yes | absent | absent | absent | unresolved-case | ROBO-tnbhhzvk | 2027-01-01 |
| `utw-bing-yandex` | Bing against Yandex library differences (names rewritten) | bing; yandex | absent | absent | yes | absent | absent | absent | unresolved-case | BING-nnonuwkh | 2026-07-24 |
| `utw-host-directive` | Host: between stacked agents (ydx-sgb-host) excluded with the IDNA cells | all | absent | absent | absent | absent | absent | absent | unresolved-case | ROBO-tnbhhzvk | 2026-12-12 |
| `utw-idna` | cells on a host other than the neutral site: hostname-IDNA transport, where the host is the variable under test, and files served from a test origin | all | absent | absent | absent | absent | absent | absent | out-of-contract | ROBO-tnbhhzvk | 2026-12-12 |
| `utw-cyrillic` | Tier B form of the literal Cyrillic rule: the Google library escapes the rule, the Bing library matches raw bytes, the Yandex library matched them at 674471d and not at 77483be (names rewritten) | google; bing; yandex | absent | absent | yes | absent | absent | absent | faithful-difference | ROBO-tnbhhzvk | 2026-12-12 |
| `bing-unicode-above-latin1` | a literal UTF-8 rule above U+00FF (Cyrillic п) matches its literal target in the Bing tester, as the library does; Google escapes the rule | bing | absent | absent | yes | yes | absent | absent | faithful-difference | BING-ntcgziyl | 2026-08-08 |
| `utw-empty-disallow` | Tier B form of the empty Disallow: merged from a second \* group, the Yandex library treats it as allow-all (names rewritten) | google; bing; yandex | absent | absent | yes | absent | absent | absent | faithful-difference | ROBO-tnbhhzvk | 2026-12-12 |
| `ydx-empty-disallow` | an empty Disallow in the Yandex group acts as Allow: / and wins its tie with Disallow: /, in either order; Google ignores an empty Disallow | yandex | yes | absent | yes | yes | absent | absent | faithful-difference | ROBO-novczgii | 2026-07-12 |
| `utw-stacked-ctl` | Tier B form of the stacked-run boundary: a Crawl-delay or Sitemap line between stacked agents ended the run in the Bing library only at 674471d, and in the Bing and Yandex libraries at 77483be (names rewritten) | google; bing; yandex | absent | absent | yes | absent | absent | absent | faithful-difference | ROBO-tnbhhzvk | 2026-12-12 |
| `utw-latin1-literal` | Tier B form of the Latin-1 literal rule: the Bing and Yandex libraries matched the raw bytes at 674471d and match nothing at 77483be (names rewritten) | google; bing; yandex | absent | absent | yes | absent | absent | absent | faithful-difference | ROBO-spssfbdo | 2026-12-12 |
| `utw-fieldname-lookalike` | Tier B form of the Disalow: lookalike: the Bing library ignored the misspelled key at 674471d and 77483be and obeys it at 8d9dcce, as Google's does; the Yandex library ignores it (names rewritten) | google; bing; yandex | absent | absent | yes | absent | absent | absent | faithful-difference | ROBO-tteivedo | 2026-12-13 |
| `bing-latin1-sweep` | which raw Latin-1 and combining-mark rules Bing ignores, per profile | bing | absent | absent | yes | absent | yes | absent | unresolved-case | BING-snztgvmf | 2026-12-16 |
| `nc-bing-nonascii-blanket` | a blanket claim that every raw non-ASCII rule is inert for Bing | bing | absent | absent | absent | yes | yes | absent | contradicted-claim | ROBO-spssfbdo | 2026-11-16 |
| `bing-spec-copy` | robotstxtr's copy of the Bing spec kept the withdrawn linear matcher bound and the invariance guarantee until the 18057df resync | bing | yes | absent | absent | absent | absent | absent | contradicted-claim | ROBO-wlhiavfz | 2026-11-30 |
| `nc-msnbot` | engine-profiles 5 lists Bing selection as bingbot > msnbot > \* [documented]; the Bing contract has no msnbot tier | bing | yes | absent | yes | absent | absent | absent | contradicted-claim | ROBO-mtjcdmjm | 2026-11-10 |
| `tem-raw-target-bing` | a raw non-ASCII target is not escaped by the Bing tester | bing | absent | absent | yes | yes | absent | absent | faithful-difference | ROBO-tvcnkkdi | 2026-11-13 |
| `tem-raw-target-yandex` | Yandex escapes a raw target in upper case before matching; Google and Bing compare it as given | yandex | absent | absent | yes | yes | absent | absent | faithful-difference | ROBO-spssfbdo | 2026-12-12 |
| `tem-untested-bing` | target forms with no Bing tester evidence | bing | absent | absent | yes | absent | absent | absent | unresolved-case | BING-mabpuxza | 2026-12-12 |
| `tem-untested-yandex` | target forms with no Yandex tester evidence | yandex | absent | absent | yes | absent | absent | absent | unresolved-case | YDX-vakiowhn | 2026-12-12 |
| `tem-invalid-utf8` | an invalid UTF-8 target | all | absent | absent | yes | absent | absent | absent | out-of-contract | ROBO-tvcnkkdi | 2026-11-23 |
| `tem-crawler` | what each live crawler requests and compares for every target form | all | absent | absent | absent | absent | absent | absent | unresolved-case | ROBO-oxfpgdrx | 2026-11-23 |
| `tem-lc-all-c` | the Bing and Yandex extractors read an unmarked UTF-8 URL as escape text under LC_ALL=C (until 2026-11-29) | bing; yandex | absent | absent | yes | absent | absent | absent | refuted-candidate | ROBO-eaeawkwc | 2026-11-29 |
| `tem-proposals` | target-encoding proposals: Google opt-in escape, Yandex canonicalization, client form | all | yes | absent | yes | absent | absent | absent | faithful-difference | ROBO-zbqwvoyb | 2026-12-06 |
| `lc-deliberate` | robotstxtr's Google paths side with the reference against other libraries | google | absent | yes | yes | absent | absent | absent | faithful-difference | ROBO-dqqkvwts | 2026-11-10 |
| `nc-study-count` | the historical study count read as a current estimate: it applies to the old pin, the token-substituted Claude question and the tested paths (names rewritten) | all | absent | absent | yes | absent | absent | absent | contradicted-claim | ROBO-gqcjmekm | 2026-12-12 |

<!-- end: matrix -->

## How to repeat it

**This page.** The tables are generated from the inventory, the replay's results
and `impact.tsv`:

```sh
Rscript dev/backend-comparison/build.R          # rewrite the tables
Rscript dev/backend-comparison/build.R --check  # exit 1 when one is stale
Rscript dev/backend-comparison/tests/run.R
```

No gate runs these yet. The build stops when a vendored library is no longer the
one the replay ran. After the next re-vendor, make a new replay first
([its README](../dev/union-replay/README.md)).

**The comparison of two commits.** Compare the code before reading any count:

```sh
git diff --stat ac11b88 <new> -- src inst/vendor R
git log --oneline ac11b88..<new> -- R/robots_validate.R
```

**The study.** These steps run in news-ai-access, on files it already stores.
They send no request to a publisher, and adopting a new version is optional.

1. The maintainer names one exact commit. It must be on this repository's
   `origin/main` and have passed its gate. No tag is needed (ADR 0012 there).
2. Run `scripts/drift-check.R` for an early warning. It covers Google's matcher
   and the validator only.
3. Run `scripts/repin-diff.R`, which rebuilds the whole analysis at both
   commits (ADRs 0005 to 0007 there).
4. Record every changed registered output in that project's deviations log.

| Follow-up | Owner |
| --- | --- |
| Adopting a commit, the full output difference, the comparison on collected files | NEWS-ghmvpjnl |
| The wider sweep over the Bing and Yandex backends | NEWS-ziulousc |
| The explanatory page `parser-mismatches.html` | NEWS-qarqaifa |
