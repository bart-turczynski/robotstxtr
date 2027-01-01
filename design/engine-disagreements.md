# Cross-engine disagreement classes (ROBO-glssaxva)

- Status: triage record, 2026-11-10; verdicts regraded from the tester
  answers and the finalized sibling observations, 2026-11-30 (ROBO-qezwufjc);
  re-pinned at robotstxtbing 0.2.0 and robotstxtyandex 0.3.0, which close every
  LOCAL-FIDELITY-GAP below, 2026-12-06 (ROBO-jtsmzesl); robotstxtyandex 0.4.0
  is vendored since 2026-12-11 (b7a9c9f), with the same profile `yandex-0.2.0`
  and no change to a decision; robotstxtbing 0.3.0 is vendored since 2026-12-13
  (ROBO-tteivedo) and changes the Bing side of classes 13 and 14; robotstxtbing
  0.4.0 is vendored since 2026-12-24 (#86) and changes it again: more names, for
  Bingbot and AdIdxBot alike, and some lines with no colon; robotstxtyandex
  0.5.0 is vendored since the same date (#93), profile `yandex-0.3.0`, which
  changes only the groups `YandexAdditionalBot` selects and so no verdict here;
  robotstxtbing 0.5.0 is vendored since 2026-12-26 (#127, #76) and changes the Bing
  side of class 3 for a dot or a digit after a name, and which lines with no
  colon end a stacked run (class 1); robotstxtyandex 0.6.0, profile
  `yandex-0.4.0`, is vendored since 2026-12-31 (#203) and skips a line with no
  colon in a stacked run (class 1); Bing's tester answers of December on classes 1b, 12
  and 13 recorded 2027-01-01 (#74), of which two differ from our backend (#173, #174)
- Pins: `tests/spec/compliance.jsonl`, and `inst/bing-corpus` and
  `inst/yandex-corpus` through `tests/testthat/test-spec-vendor-corpora.R`;
  "Method" lists the holder for each class
- Overview across evidence kinds and versions:
  [backend-comparison.md](backend-comparison.md)
- Tester questions for the unevidenced classes: ROBO-bpywsjwv (answered
  2026-11-13; "Tester questions" below records each answer)
- Related: `design/engine-profiles.md` §5 (group selection), §5b (Google
  fidelity), §8 and §10 (sources)

## Method

The candidate list came from a private corpus run of the three backends.
Nothing from that run is recorded here: every fixture below is synthesized,
on `example.com`.

For each candidate cause, a minimal body and path go through
`robots_evaluate_text_v1()` under the `google` ruleset, four times:

| Row | `matcher_backend` | `robots_product_token` |
|---|---|---|
| `google_yandex` | `google` | `Yandex` |
| `yandex` | `yandex` | `Yandex` |
| `google_bingbot` | `google` | `bingbot` |
| `bing` | `bing` | `bingbot` |

A supplied body is `use_rules` under every ruleset (`design/engine-profiles.md`
§2, `[application_choice]`), so the ruleset never changes a row: every
difference is the backend's. Each fixture is then varied (with and without a
blank line, other directives, other suffixes, the inverse URL form) until the
cause is isolated, and the decision, reason and matched line are recorded for
each row. The pins state what the backends do, not what the engines do: where
an engine's evidence contradicts its backend, the pin still holds the
backend's answer until the owning issue changes the backend.

The triage had one test file that pinned every fixture below. It was retired in
December 2026 (4c723b1), and fewer shapes are pinned now. These cases hold the
classes; a name without a path is a case id in `tests/spec/compliance.jsonl`:

| Class | Held by |
|---|---|
| 1 | `stacked-agents-crawl-delay-bingbot`, `stacked-agents-crawl-delay-yandex` |
| 1b | `tests/testthat/test-matcher-rules.R` |
| 2 | `bom-leading-ua-hidden-bingbot`, `bom-leading-skipped-yandex`, `bom-before-comment-bingbot` |
| 3 | `ua-suffix-slash-yandex`, `ua-suffix-slash-bingbot` |
| 4 | `space-before-colon-trimmed` (Google and Yandex); Bing: `body-prec-bingbot-ows-around-colon` in `inst/bing-corpus` |
| 6 | `raw-non-ascii-rule-yandex`, `raw-non-ascii-rule-bingbot` |
| 7 | `tests/testthat/test-matcher-rules.R`; Yandex: `ydx-served-rl66-cr-cr-lf` in `inst/yandex-corpus` |
| 8 | `lone-cr-line-endings-all-engines` |
| 10 | `wildcard-length-yandex`, `wildcard-length-bingbot`, `final-dollar-length-yandex` |
| 11 | `hex-case-lower-rule-yandex`, `hex-case-lower-rule-bingbot`, `hex-case-lower-target-yandex` |
| 12 | Yandex: `ydx-y8-empty-user-agent` in `inst/yandex-corpus` |
| 13 | `prefix-key-disallow-yandex`; the names Bing's crawlers read as `Disallow` or `Allow`: `tests/testthat/test-binding-bing.R`; `AllowAITraining` on any backend: no current pin found |
| 14 | Yandex after a rule: `ydx-parser-user-agent-space` in `inst/yandex-corpus`; Bing, `User agent`, `Useragent` and `User-agents`: `tests/testthat/test-binding-bing.R` |

Since #213 `tests/testthat/test-matcher-rules.R` has a row for each rule of the
four matchers, these classes included. Classes 5 and 9 are refuted and only
listed here.

Since the re-vendor of robotstxtbing 0.2.0 and robotstxtyandex 0.3.0
(ROBO-jtsmzesl, 2026-12-06) no class is a LOCAL-FIDELITY-GAP: each gap's owning
issue changed the backend to the engine's observed answer, the pin moved to the
new answer, and the verdict became EXPECTED-SOURCED on the sources the gap
already cited. Each class below names the issue and what changed. Two later tester
answers opened a gap again, both on Bing: class 12 after a rule (#174) and
`AllowAITraining` in class 13 (#173). robotstxtbing's `main` branch follows both since
2026-12-30, and robotstxtr does when it takes over a release that has them.

Verdicts:

- **EXPECTED-SOURCED**: a source says the engine behaves as our backend does:
  a vendor document, the RFC, a tester observation already in this
  repository (`inst/bing-corpus`, `inst/yandex-corpus`, the Bing contract in
  `design/robotstxtbing-v2-spec.md`), or a tester answer recorded only in the
  tracker (ROBO-bpywsjwv), which always carries the *lead* grade below and is
  never read as a finalized observation.
- **OUR BUG**: our backend contradicts its own source or contract.
- **LOCAL-FIDELITY-GAP**: the engine's evidence contradicts our backend,
  which still does what its frozen contract or profile says, so it is not
  OUR BUG (`design/backend-alignment.md` "Dispositions",
  `local-fidelity-gap`). The fix is owned by the issue named, usually upstream
  first and then through ROBO-jtsmzesl; until then the backend and its pin
  stay as they are.
- **OUT-OF-CONTRACT**: the engine's evidence contradicts our backend, and the
  library's owner kept that behavior outside the contract by a recorded
  decision, so no fix is owed unless that decision changes
  (`design/backend-alignment.md` "Dispositions", `out-of-contract`). No class
  holds it now: `DisallowAITraining` and `User-agents` did until robotstxtbing
  0.4.0 took them, after a second tester date.
- **UNEVIDENCED**: no source either way. The backend's behavior is a project
  choice; the tester question for ROBO-bpywsjwv is given.

Each verdict that rests on a tester or crawler reading carries its evidence
grade:

- *finalized, two dates*: committed observations from two dates in the
  sibling repository (robotstxtyandex `corpus/observations/`, finalized under
  YDX-vakiowhn), accepted as expectations in profile `yandex-0.4.0` and held in
  `inst/yandex-corpus`;
- *finalized, one date*: a committed observation from one date, with no
  expectation promoted;
- *two-date replicated*: captured on one date and replicated on a later one,
  meeting robotstxt-cpp-bing's promotion threshold (its spec §4.2), the wording
  of `design/backend-evidence-inventory.tsv` row `bing-fieldname-frame`;
- *crawl log*: a production crawler's reading from the serving host's logs,
  accepted by the owner (2026-11-27, class 7);
- *lead*: only the ROBO-bpywsjwv answer of 2026-11-13, a single-date tracker
  lead and not a finalized observation (`design/backend-alignment.md`
  "Reading rules").

A served-file observation records the Yandex analyzer's reading of the file
it fetched; the UI does not show the bytes it evaluated
(robotstxtyandex `docs/SERVED_REPLICATION_2026-11-28.md`), and the crawler's
reading stays ROBO-oxfpgdrx's. `design/backend-evidence-inventory.tsv` (the
`ed-` rows) carries the same grades.

The Google side of every class is the vendored matcher, which
`design/engine-profiles.md` §5b checks against the pinned upstream, and Google's
robots.txt spec as `design/edge-case-catalog.md` "Sources" quotes it.

Outcomes below read `decision reason line`; `default` means
`allow default_allow`, no line.

## Summary

| # | Class | Differs on | Verdict |
|---|---|---|---|
| 1 | A non-rule line ends a stacked `User-agent` run | yandex, bing | Bing EXPECTED-SOURCED; Yandex EXPECTED-SOURCED (blank, comment, `Crawl-delay`: finalized, two dates; `Sitemap`, `Clean-param`, unknown field: finalized, two dates or more; `Host`: finalized, one date; a line with no colon does not end it: finalized, two dates) |
| 1b | An unknown field (`Content-Signal:`) ends a stacked `*` run before a `__usage_ai-training` group | yandex, bing | Bing EXPECTED-SOURCED; Yandex as class 1 |
| 2 | A leading UTF-8 BOM | bing | Yandex EXPECTED-SOURCED (served: finalized, two dates; submitted: lead); Bing EXPECTED-SOURCED (lead) |
| 3 | A `User-agent` value with a suffix | yandex | Yandex space form EXPECTED-SOURCED; Yandex `/`, `*` and list forms EXPECTED-SOURCED (lead); Bing `/`, space and `*` forms EXPECTED-SOURCED (two-date replicated; accepted upstream), list form UNEVIDENCED |
| 4 | Whitespace before the colon | none | EXPECTED-SOURCED (finalized, two dates) |
| 5 | A blank line inside a group | none inside a group | refuted as a backend difference; between stacked `User-agent` lines, Yandex as class 1 |
| 6 | Raw non-ASCII bytes in a rule | yandex, bing | Yandex EXPECTED-SOURCED (finalized, two dates); Bing EXPECTED-SOURCED (lead; Latin-1 literals replicated upstream) |
| 7 | CR CR LF line endings | none | Yandex EXPECTED-SOURCED (served: finalized, two dates; submitted: lead); Bing EXPECTED-SOURCED (crawl log, Bingbot; AdIdxBot inferred) |
| 8 | Lone CR line endings | none | Yandex EXPECTED-SOURCED (served: finalized, two dates; submitted: lead); Bing EXPECTED-SOURCED (RFC 9309 §2.2, by the amended contract; not observed) |
| 9 | A literal `%` in a pattern | yandex, through class 10 | refuted as a cause |
| 10 | Yandex rule length ignores `*` and a final `$` | yandex | EXPECTED-SOURCED |
| 11 | A lower-case escape in a rule | yandex | EXPECTED-SOURCED (finalized, two dates) |
| 12 | An empty `User-agent` value | bing, after a rule only | Between `User-agent` lines: EXPECTED-SOURCED (finalized, two dates); after a rule: Yandex EXPECTED-SOURCED (finalized, two dates), Bing LOCAL-FIDELITY-GAP (two-date replicated, #174) |
| 13 | A key that starts with `disallow` or `allow` | yandex, bing | Yandex EXPECTED-SOURCED; Bing EXPECTED-SOURCED for the names of spec §9.2.4, `DisallowAITraining` among them (two-date replicated), `AllowAITraining` LOCAL-FIDELITY-GAP (two-date replicated, #173) |
| 14 | A key that starts with `user-agent` (or a `User-agent` typo); `sitemap` refuted | yandex, bing (not for `User agent`, `Useragent` and `User-agents`) | Yandex EXPECTED-SOURCED; Bing `User agent`, `Useragent` and `User-agents` EXPECTED-SOURCED (two-date replicated), the other keys UNEVIDENCED |

"Differs on" names the backends whose answer differs from Google's; "none"
marks a class that the re-vendor closed, kept for its sources and its pin. No
class is OUR BUG: every backend does what its contract says. Two rows of Bing are a
LOCAL-FIDELITY-GAP (classes 12 and 13). Most rows have Google disallowing where the
other engine allows. The shapes where Google allows and the other engine
disallows include:

- class 10's `/page` shape, class 1's later-`bingbot` `Disallow` shape,
  class 13's `Allow`-prefixed key and class 14's after-a-rule shape (on Bing
  not for the spellings it obeys);
- on Yandex, a raw or lower-case target under an escaped upper-case rule: `/é`
  under `/%C3%A9` and `/a%3cb` under `/a%3Cb` (classes 6 and 11, and
  "Precedence ties");
- on Yandex, a target with an escaped unreserved character under a rule that
  writes the character itself: `/%7Euser` under `/~user` (class 11);
- on Bing, a raw rule outside the inert set on its raw target: `/п` under `/п`
  (class 6);
- on Bing, a rule after an empty `User-agent` line that follows another rule
  (class 12).

## Classes

### 1. A non-rule line ends a stacked `User-agent` run (yandex, bing)

Fixture: `User-agent: bingbot` / `Crawl-delay: 10` / `User-agent: *` /
`Disallow: /private`, path `/private`; the same with a blank line before the
second `User-agent`, and with `Sitemap`, `Host` or `Clean-param` in place of
`Crawl-delay`.

| Row | Outcome |
|---|---|
| `google_yandex`, `yandex`, `google_bingbot` | `disallow rule_disallow 4` (5 with the blank line) |
| `bing` | default |

Google reads every line that is not `User-agent`, `Allow` or `Disallow` as
transparent, so `bingbot` and `*` share one group. Bing seals `bingbot`'s
group at the `Crawl-delay`, `Sitemap` or unknown field; the group holds no
rule, and Bing does not fall back to `*` for a tier that has a group. Bing
knows only `User-agent`, `Allow`, `Disallow`, `Sitemap` and `Crawl-delay`
(`design/robotstxtbing-v2-spec.md` §9.2), so `Host`, `Clean-param`,
`Request-rate` and `Noindex` are unknown fields to it, and each seals the run.
Since robotstxtbing 0.3.0 the misspelled names of classes 13 and 14 are no
unknown fields for a crawler that obeys them: a `User agent` or `Useragent` line
joins the run, and a misspelled `Disallow` ends it as a rule does. Since 0.4.0
the lines with no colon that Bingbot and AdIdxBot obey (class 13) do the same.
Of the others, `Crawl-delay 5` and `Foobar baz` seal the run and `Foobar` does
not (rule 2a as robotstxtbing 0.5.0 has it, #76; tester, 2026-12-12 and
2026-12-16, but for `Foobar baz`, observed earlier).
A comment line stays transparent on all four rows.

A later `bingbot` group then decides Bing's answer, either way round. With
`User-agent: bingbot` / `Allow: /priv` after the fixture, Bing answers
`allow rule_allow 7` where Google answers `disallow rule_disallow 4`. With
`User-agent: bingbot` / `Crawl-delay: 10` / `User-agent: *` /
`Allow: /private` / blank / `User-agent: bingbot` / `Disallow: /private`, path
`/private`, Google (and Yandex, through `*`) answers `allow rule_allow 4` and
Bing answers `disallow rule_disallow 7`.

Verdict: EXPECTED-SOURCED. Bing: `design/robotstxtbing-v2-spec.md` §9.3 rule 2a
(`BING-aosnpswm`), from the tester's `crawl-delay-stacked` cell on two dates
and the `stacked-ctl-v1` control (Crawl-delay, Sitemap and an unknown field
end the run; a blank or comment line does not). Google: the spec's "Rules
other than allow, disallow, and user-agent are ignored by the robots.txt
parser", with its `sitemap` example. RFC 9309 is read two ways here (Adjacent
findings).

The Yandex form: `User-agent: Yandex` / `<line>` / `User-agent: Other` /
`Disallow: /private`, with `<line>` each of `Crawl-delay`, `Clean-param`,
`Host`, `Sitemap`, `Foo: bar` and a comment, is `disallow rule_disallow 4` for
the Yandex token on `google_yandex` and default on `yandex`. Our Yandex backend
ends a stacked run at each of them (Y5), blank and comment lines included, so
the Yandex group holds no rule. With `<line>` one without a colon, such as
`Foobar` or `Crawl-delay 5`, it is `disallow rule_disallow 4` on both rows: the
backend skips that line (robotstxtyandex 0.6.0, #203). Up to robotstxtyandex 0.2.0 it kept the run across every
non-rule line, as Google does, and this form was a LOCAL-FIDELITY-GAP. Google
knows neither `Host` nor `Clean-param`.

Verdict for Yandex: EXPECTED-SOURCED, closed by ROBO-akmpmvht (inventory row
`ed-01-yandex`). Sources, all in robotstxtyandex:

- Blank, comment and `Crawl-delay` lines (Y5): finalized, two dates. The
  observations `2026-11-24-` and
  `2026-11-30-ydx-y5-stack-ended-by-non-agent-line--yandex-seven-behaviors-editor-v1`
  allow `/y5/cd/x`, `/y5/comment/x` and `/y5/blank/x`, with the sentinel rules
  before and after still disallowing (`docs/SEVEN_BEHAVIORS_REPLICATION_2026-11-30.md`,
  commits ed9c32a and cbf758b, YDX-vakiowhn). The 2026-07-23
  stacked-group-boundary captures and their 2026-11-24 replay
  (`ydx-sgb-blank`, `ydx-sgb-comment`, `ydx-sgb-crawl-delay-valid`,
  `-seven-behaviors-july-replay-v1`) agree.
- `Sitemap`, `Host`, `Clean-param` (three forms) and an unknown field:
  finalized. The observations
  `2026-07-23-ydx-sgb-<form>--yandex-stacked-group-boundary-v1` (forms
  `sitemap`, `host`, `clean-param-valid`, `-malformed`, `-path`, `-double`,
  `unknown-field`, and `crawl-delay-double`, `-invalid` and `-value`), for
  the Yandex label. Each body is `User-agent: Yandex` / `<line>` /
  `User-agent: HelperBot` / `Disallow: /ck-page`, and each allows
  `/ck-page/item`; the control with nothing between (`ydx-sgb-baseline-none`)
  disallows it. The YandexAdditionalBot twins support nothing here: that
  label allows `/ck-page/item` with nothing between as well
  (`2026-07-23-ydx-sgb-baseline-none--yandexadditionalbot-stacked-group-boundary-v1`),
  so its
  captures cannot tell a run that ends from one that holds. `Sitemap`,
  `Clean-param` and an unknown field have later dates too, 2026-12-27 and 2026-12-30,
  with `*` in place of `Yandex` (`ydx-three-way-split-b-v1`: `tw-b-03477`;
  `tw-b-03457`, `-03459`, `-03461` and `-03463`; `tw-b-03479`), and each allows
  `/ck-page/item`. `Host` still has one date.
- A line with no colon does not end the run: finalized, two dates
  (2026-12-27 and 2026-12-30), all in `ydx-three-way-split-b-v1`. Each body is
  `User-agent: *` / `<line>` / `User-agent: examplebot` / `Disallow: /a`, and
  the tester disallows `/a` by line 4 for `Foobar`, `Foobar baz`,
  `Crawl-delay 5`, `Disallow /own` and `Disalow /own`.

So Yandex ends a stacked run at each of these lines: at the directives Bing
ends it at, as `design/robotstxtbing-v2-spec.md` §9.3 says (Adjacent
findings), and at blank and comment lines too, where Bing keeps it. It skips a line with no
colon, where Bing ends the run at some (`Crawl-delay 5`, `Foobar baz`). A line
that starts with a colon, or whose only colon is in a comment, was not captured
between two `User-agent` lines; our Yandex backend ends the run at the first and
skips the second.

#### 1b. An unknown field seals a `*` run before a policy token (bing)

Fixture: `User-agent: *` / `Content-Signal: ai-train=no` /
`Sitemap: https://example.com/sitemap.xml` / blank / blank /
`User-agent: __usage_ai-training` / `Disallow: /`, path `/`; the same without
the `Sitemap` line; and a control with neither line.

| Row | With `Sitemap` | `Content-Signal` alone | Control |
|---|---|---|---|
| `google_yandex`, `google_bingbot` | `disallow rule_disallow 7` | `disallow rule_disallow 6` | `disallow rule_disallow 5` |
| `yandex` | default | default | default |
| `bing` | default | default | `disallow rule_disallow 5` |

Google stacks `__usage_ai-training` onto `*`, since nothing between the two
`User-agent` lines is a rule, so the `Disallow: /` applies to every crawler.
Bing seals the `*` run at `Content-Signal`, an unknown field, and the `*`
group holds no rule; the blank lines alone seal nothing on Bing, so the
control stacks there. Our Yandex backend, since robotstxtyandex 0.3.0, ends
the run at the first of those lines, blank ones included (class 1's Yandex
form, ROBO-akmpmvht).

This shape decides how an aipref `__usage_ai-training` group
(draft-kelley-aipref-training-preference-signal-00, an Internet-Draft dated
2026-10-30) reads under Google-style stacking: a training opt-out written
after a `*` group that holds only non-rule lines becomes a full `Disallow` for
every crawler. The validator side is ROBO-kzyfejcv: `robots_validate_text()`
warns `ai_training_token_stacked` on the token line of this fixture (and of
the control, whose group also names `*`); see `design/engine-profiles.md` §5c.

Verdict: EXPECTED-SOURCED for Bing, on class 1's sources
(`design/robotstxtbing-v2-spec.md` §9.3 rule 2a), and on this shape itself:
two-date replicated (2026-12-28 and 2026-12-29, `bingbot-directive-forms-v1` and
`-rep-v1`). With `Content-Signal` alone between the two names Bing's tester allows `/`
(`token-signal`); with nothing between it disallows `/` by line 3 (`token-adjacent`).
For Yandex, EXPECTED-SOURCED on class 1's Yandex sources, and on this shape itself:
finalized, two dates (2026-12-27 and 2026-12-30). With
`Content-Signal` alone between the two names the tester allows `/`
(`ydx-shape-ai-token-content-signal`); with nothing between, not even a blank
line, it disallows `/` by `Disallow: /` (`ydx-shape-ai-token-adjacent`).

### 2. A leading UTF-8 BOM (bing)

Fixture: `EF BB BF` then `User-agent: *` / `Disallow: /private`, path `/private`.

| Row | Outcome |
|---|---|
| `google_yandex`, `yandex`, `google_bingbot` | `disallow rule_disallow 2` |
| `bing` | default |

Google skips one leading BOM, and so does our Yandex backend since
robotstxtyandex 0.3.0 (Y1). The Bing backend keeps it as part of the first
line, so the field name is `BOM+User-agent`, unknown, and the rules have no
group. Only the first line is lost: with a comment as line 1, all four rows
agree.

Verdict, split:

- Yandex: EXPECTED-SOURCED, closed by ROBO-kuxdvvpi (inventory row
  `ed-02-yandex`); a LOCAL-FIDELITY-GAP up to robotstxtyandex 0.2.0, which
  kept the BOM. The Yandex analyzer skips a leading BOM. Served file:
  finalized, two dates. robotstxtyandex observations
  `2026-11-27-` and `2026-11-28-ydx-served-rl64-bom--yandex-served-rl64-bom-v1`
  (lab host rl64: the BOM, then `User-agent: Yandex` / `Disallow: /x/`) prohibit
  `/x/abcdef/`, as their no-BOM editor control does
  (`docs/SERVED_REPLICATION_2026-11-28.md`). This is the analyzer's reading of
  the fetched file, not the crawler's. Submitted body (Y1): lead.
- Bing: EXPECTED-SOURCED (lead). B1 and its addendum: the tester lets the BOM
  spoil line 1, as our backend does (inventory row `ed-02-bing`). The BOM
  reached the tester as U+FEFF in a JSON string, not as file bytes.
  The crawler's log on the served file (lab host rl63: the BOM, then
  `User-agent: bingbot` / `Disallow: /x/`, a blank line, `User-agent: *` /
  `Disallow: /y/`) speaks against that reading. If the BOM spoiled line 1,
  Bingbot would fall under `*` and `/y/` would be blocked. Verified Bingbot
  fetched the page under `/y/` 17 times on 15 dates, 2026-11-20 to 2026-12-23,
  each time after reading robots.txt. It never fetched the page under `/x/`,
  and fetched the page no rule covers once, on 2026-12-22. That fits a skipped
  BOM, and an ignored file until the `/x/` page's absence can be read. One
  host, so the backend and this verdict stay as they are until the repeat with
  controls in [crawler-bom-and-discovery-probes.md](crawler-bom-and-discovery-probes.md).
  `design/robotstxtbing-v2-spec.md` §9.1 ("never strips a BOM") is the
  contract's project rule.
- Google: "File format" (a leading BOM is ignored), `src/robots.cc` `utf_bom`.

Skipping the BOM is part of profile `yandex-0.2.0` (Yandex UTF-8/BOM stays
`[documentation_gap]` in `design/engine-profiles.md` §8: the analyzer, not a
Yandex document, is the source). The served `rl64` body and its controls are
in the compact corpus (`inst/yandex-corpus/bodies/*.bin`).

### 3. A `User-agent` value with a suffix (yandex)

Fixture: `User-agent: bingbot<suffix>` / `User-agent: Yandex<suffix>` /
`Disallow: /private`, suffix `/2.0`, ` 2.0` or `*`; and
`User-agent: bingbot, Yandex` / `Disallow: /private`.

| Row | Suffix fixtures | List fixture |
|---|---|---|
| `google_yandex` | `disallow rule_disallow 3` | default |
| `yandex` | default | default |
| `google_bingbot` | `disallow rule_disallow 3` | `disallow rule_disallow 2` |
| `bing` | `disallow rule_disallow 3` | default |

Google's `ExtractUserAgent` keeps the leading run of `[A-Za-z_-]`, so
`bingbot/2.0`, `bingbot 2.0`, `bingbot*` and `bingbot, Yandex` all read as the
first token. Since robotstxtbing 0.2.0 (rule B2) Bing reads `bingbot` followed
by `/`, a space or `*` as `bingbot`, since 0.5.0 also `bingbot` or `adidxbot`
followed by a dot or a digit as that crawler, and any other value whole, so the
list form still names no Bing group. Yandex selects the groups whose value is a
prefix of `YandexBot/3.0` (`design/engine-profiles.md` §5, ROBO-hegmdbon); no
suffixed `Yandex` value is one.

Verdict, split:

- Yandex, space-separated suffix: EXPECTED-SOURCED. The accepted Yandex corpus
  case `ydx-parser-ua-trailing-token` (`User-agent: Yandex extra` does not
  select the Yandex group; observations 2026-07-15 and 2026-07-17).
- Yandex `/`, `*` and list forms: EXPECTED-SOURCED (lead). Y2: none of
  `Yandex/1.0`, `Yandex*` and `Yandex, Other` selects the Yandex group
  (inventory row `ed-03-yandex`).
- Bing list form (`bingbot, Yandex`): UNEVIDENCED; B2 did not ask it.
- Bing `/`, space and `*` forms: EXPECTED-SOURCED (two-date replicated), closed by
  ROBO-mtjcdmjm (inventory row `ed-03-bing`). B2: `bingbot/2.0`,
  `bingbot 2.0` and `bingbot*` each select the Bingbot group, as Google reads
  them; robotstxt-cpp-bing captured the served and submitted plans
  `bingbot-ua-suffix-*-v1` on two dates (`design/robotstxtbing-v2-spec.md` §8,
  amendment of 2026-12-05) and accepted them in the robotstxtbing 0.2.0 release
  manifest; both are units of the compact corpus
  (`inst/bing-corpus`). Up to robotstxtbing 0.1.0 the backend compared
  complete group tokens (`design/robotstxtbing-v2-spec.md` §8), and these
  forms were a LOCAL-FIDELITY-GAP. The rule is the bingbot profile's own:
  `adidxbot/2.0` names no AdIdxBot group, and nobody has asked the tester.
- Bing dot and digit forms (`bingbot2`, `bingbot.x`, `adidxbot2`, `adidxbot.x`):
  EXPECTED-SOURCED (two-date replicated, 2026-12-12 and 2026-12-16), adopted in
  robotstxtbing 0.5.0 (#127) for both crawlers, as Google reads them. Other
  digits and text are inferred.
- Google: the spec's "Order of precedence for user agents" (`googlebot/1.2` and
  `googlebot*` are equivalent to `googlebot`).

### 4. Whitespace before the colon (none since the re-vendor)

Fixture: `User-agent: *` / `Disallow : /private` (also a tab before the colon,
and `User-agent : *` / `Disallow: /private`), path `/private`.

| Row | Outcome |
|---|---|
| all four | `disallow rule_disallow 2` |

Since robotstxtyandex 0.3.0 (Y3) the Yandex lexer trims spaces and tabs
before the colon. Up to 0.2.0 it took the field name as everything before the
colon, without trimming, so `Disallow ` was an unknown field and `yandex`
answered default.

Verdict for Yandex: EXPECTED-SOURCED (finalized, two dates), closed by
ROBO-ofsrftdt (inventory row `ed-04-yandex`). Y3: the Yandex analyzer trims a
space or a tab before the colon. robotstxtyandex observations
`2026-11-24-` and `2026-11-30-ydx-y3-precolon-space--yandex-seven-behaviors-editor-v1`
and `-ydx-y3-precolon-tab-` disallow each candidate path behind
`Disallow : ` and `Disallow\t: `, with no analyzer error
(`docs/SEVEN_BEHAVIORS_REPLICATION_2026-11-30.md`). The July captures
`2026-07-17-ydx-parser-precolon-space` and `-tab` and their 2026-11-24 replay
cover the same shape. The Bing
form of this candidate is refuted, and sourced: the tester accepts
`Disallow : /r` (`inst/bing-corpus`, `body-prec-bingbot-ows-around-colon`).

### 5. A blank line inside a group: refuted

Fixtures: a blank line after `User-agent`, between two rules, between stacked
`User-agent` lines, a whitespace-only line, and a blank line around a
`Crawl-delay`. All four rows agree on every one except the blank line between
stacked `User-agent` lines, so no backend differs inside a group. Bing
treats blank lines as transparent everywhere, by contract (§9.3 rule 5,
`stacked-ctl-v1`). Yandex treats them as transparent after a `User-agent` line
and between rules, by the accepted corpus (`ydx-03-blank-after-agent`,
`ydx-04-blank-mid-group`, `ydx-parser-blank-after-agent`,
`ydx-parser-blank-mid-group`), but not between stacked `User-agent` lines: Y5
(finalized, two dates) shows a blank line ending the stack there. That shape
is class 1's Yandex form: since robotstxtyandex 0.3.0 (ROBO-akmpmvht) our
Yandex backend ends the stack there too, and differs from Google.

### 6. Raw non-ASCII bytes in a rule (yandex, bing)

Fixture: `User-agent: *` / `Disallow: /café` (raw UTF-8), paths `/caf%C3%A9`
and the raw `/café`; and `Disallow: /café/` / `Allow: /caf%C3%A9`, path
`/caf%C3%A9/x`.

| Row | `/caf%C3%A9` | raw `/café` | `/caf%C3%A9/x` |
|---|---|---|---|
| `google_yandex`, `google_bingbot` | `disallow rule_disallow 2` | default | `disallow rule_disallow 2` |
| `yandex`, `bing` | default | default | `allow rule_allow 3` |

Google percent-escapes the rule's non-ASCII bytes and never the URL. Since
robotstxtyandex 0.3.0 (Y4) our Yandex backend writes the target's bytes at or
above 0x80 as upper-case `%HH` and decodes its unreserved escapes, and keeps the
rule as written, so a raw non-ASCII rule matches no target. Since
robotstxtbing 0.2.0 our Bing backend makes a rule holding a character in
U+00A0-U+00FF, one of U+0081, U+008D, U+008F, U+0090 and U+009D, or a
combining mark it lists inert. Up to the earlier releases both compared bytes
as written on both sides and matched the raw target. The owner accepted the
library-side target normalization for now (2026-12-06); moving it into the
yandex reader's URL steps is ROBO-oxllshcb
(`design/robotstxtyandex-integration-v2-spec.md`).

Verdict, split; both engines now read the raw rule as our backends do:

- Yandex: EXPECTED-SOURCED (finalized, two dates), closed by ROBO-spssfbdo
  (inventory row `ed-06-yandex`). Y4: a raw non-ASCII rule matches nothing,
  escaped or raw target alike (analyzer `error_count` 2); the escaped rule
  matches the escaped, raw and lower-case-escaped targets. robotstxtyandex
  observations `2026-11-24-` and
  `2026-11-30-ydx-y4-raw-non-ascii-rules--yandex-seven-behaviors-editor-v1`
  and `-ydx-y4-escaped-rule-control-` (`docs/SEVEN_BEHAVIORS_REPLICATION_2026-11-30.md`).
  `design/engine-profiles.md` §8 records "Yandex prohibits Cyrillic,
  Punycode/%-encoding `[documented]`" (§10, "Cyrillic").
- Bing: EXPECTED-SOURCED (lead; Latin-1 literals replicated upstream),
  closed by ROBO-spssfbdo (inventory row `ed-06-bing`). B3: a raw non-ASCII
  rule matches neither the escaped nor the raw target. robotstxt-cpp-bing
  replicated the Latin-1 literal cells (BING-ntcgziyl Arm A and Arm B) and
  made them inert in robotstxtbing 0.2.0. Its sweep read the whole Latin-1 and
  combining-mark range for both profiles: 88 members rest on one date, and the
  `Allow` and wildcard forms are inferred (`design/robotstxtbing-v2-spec.md`
  §10; inventory row `bing-latin1-sweep`). A character outside the set (a
  Cyrillic one among them) still compares as bytes: the rule matches the raw
  target and misses the escaped one Google blocks. Bing's tester read a raw
  `п` rule the same way (BING-ntcgziyl), and matched a separate, escaped `п`
  rule only to the identically escaped target
  (`design/bing-unicode-warning.md`). The validator reports it as
  `bing_rule_raw_non_ascii` (ROBO-fridzewo) for Bingbot and AdIdxBot, the
  two Bing crawlers the package records.
- Google: "URL matching based on path values" (rules compared in
  percent-encoded form), `MaybeEscapePattern`. Neither engine matches Google
  either: Google escapes the raw rule and so matches the escaped target.

The fixtures above are well-formed UTF-8. A value that is not, the same shape
in its malformed form (ROBO-xgxmsukr): `User-agent: *` / `Disallow: /caf` and
the single byte `E9` (an `é` saved as Latin-1), paths `/caf%E9` and
`/caf%C3%A9`, read with `robots_evaluate_text_v1()` on 2026-12-19:

| Reader | `/caf%E9` | `/caf%C3%A9` |
|---|---|---|
| `google` | disallow | allow |
| `bing`, `yandex` | allow | allow |
| `rfc9309` | allow | allow |

Google escapes the byte (`MaybeEscapePattern`) and matches only the escaped
URL. The package's Bing and Yandex matchers compare the raw byte, which an
escaped URL never holds; Bing would match a raw target holding it
(`design/robotstxtbing-v2-spec.md`, "Malformed UTF-8 is ordinary bytes"), and
`bing_rule_inert_unicode` and `yandex_rule_inert_unicode` stay silent on such a
value. The RFC 9309 matcher skips the line under its default `encoding`
reading (`design/rfc9309-matcher.md`). Which character was meant is unknown, so
none matches `/caf%C3%A9`. The validator's `invalid_utf8` row says this when
the bad bytes sit in the rule's value as Google reads it, and names the escaped
value; a bad byte only in a comment or after the line's first NUL keeps its
own message.

### 7. CR CR LF line endings (none since the re-vendor)

Fixture: `User-agent: *` CR CR LF `Disallow: /private` CR CR LF, path
`/private`; and LF endings with only the rule line ending in CR CR LF.

| Row | All CR CR LF | Rule line only |
|---|---|---|
| all four | `disallow rule_disallow 3` | `disallow rule_disallow 2` |

Google ends a line at CR, at LF and at CR LF, so CR CR LF is a line and a blank
line. Since robotstxtbing 0.2.0 and robotstxtyandex 0.3.0 (Y6) both backends
do the same. Up to the earlier releases they stripped one CR before LF and
kept the other in the value, so both answered default.

Verdict: EXPECTED-SOURCED for both, closed by ROBO-gwmdrbrv. Both engines
end a line at CR, as Google does, and so do our backends.

- Yandex (inventory row `ed-07-08-yandex`): served file, finalized, two
  dates. robotstxtyandex observations `2026-11-27-` and
  `2026-11-28-ydx-served-rl66-cr-cr-lf--yandex-served-rl66-cr-cr-lf-v1` (lab
  host rl66: CR CR LF after the first two lines) prohibit `/x/abcdef/`, as
  their LF editor control does, and the analyzer lists `User-agent: Yandex` and
  `Disallow: /x/` as lines 1 and 3: CR CR LF is two line ends, and the empty
  line between does not end the group (`docs/SERVED_REPLICATION_2026-11-28.md`).
  That is the analyzer's reading of the fetched file. Submitted body (Y6):
  lead.
- Bing (inventory row `ed-07-08-bing`): crawl log, for CR CR LF on Bingbot
  (rl65). The owner accepted it on 2026-11-27, and
  `design/robotstxtbing-v2-spec.md` §9.1 (amendment of 2026-12-03,
  `BING-yhfmjkuj`) now says that CR ends a line; up to robotstxtbing 0.1.0 the
  contract kept a bare CR in the line. For AdIdxBot the same table labels the
  rule "inferred from Bingbot". The B4 tester leg is transport-normalized.
- Google: "File format" (lines separated by CR, CR/LF or LF).

### 8. Lone CR line endings (none since the re-vendor)

Fixture: `User-agent: *` CR `Disallow: /private` CR, path `/private`; and CR
after the first line only, LF after the rest.

| Row | Outcome (both fixtures) |
|---|---|
| all four | `disallow rule_disallow` at line 2 or 3 |

For an LF-only reader, as both backends were up to robotstxtbing 0.1.0 and
robotstxtyandex 0.2.0, the CR-separated lines are one line, a `User-agent`
whose value runs to the next LF, so every rule on it is lost.

Verdict: EXPECTED-SOURCED for both, closed by ROBO-gwmdrbrv, on class 7's
sources. Yandex: served file, finalized, two dates: robotstxtyandex
observations `2026-11-27-` and
`2026-11-28-ydx-served-rl68-lone-cr--yandex-served-rl68-lone-cr-v1` (lab host
rl68: a lone CR after line 1) prohibit `/x/abcdef/`, as their LF control does
(observed 2026-11-27 and 2026-11-30); submitted body (Y6): lead. Bing: not
observed. The amended contract (`design/robotstxtbing-v2-spec.md` §9.1) takes
lone CR from RFC 9309 §2.2, where CR alone ends a line, and labels it so; a
crawl-log reading is ROBO-oxfpgdrx's.

### 9. A literal `%` in a pattern: refuted as a cause

`Disallow: *%*` and `Disallow: /*%*` match `/%24` on all four rows, and so do
`Disallow: /%`, `Disallow: /a%24` and an invalid `/a%zz`. The `*%*` shape
differs only beside a short `Allow`: `Allow: /` / `Disallow: *%*`, path `/%24`,
is `disallow rule_disallow 3` on Google and Bing and `allow rule_allow 2` on
Yandex. That is class 10 (`*%*` counts one byte for Yandex and ties `/`). The
validator warns on `*%*`, `/%` and `/a%zz` alike (`rule_invalid_percent_escape`, ROBO-rswdwrnp).

### 10. Yandex rule length ignores `*` and a final `$` (yandex)

Fixtures: `Disallow: /page` / `Allow: /pag*`, path `/page`; `Allow: /p` /
`Disallow: /p$`, path `/p`; `Allow: /` / `Disallow: *%*`, path `/%24`.

| Row | `/page` | `/p` | `/%24` |
|---|---|---|---|
| `google_yandex`, `google_bingbot`, `bing` | `allow rule_allow 3` | `disallow rule_disallow 3` | `disallow rule_disallow 3` |
| `yandex` | `disallow rule_disallow 2` | `allow rule_allow 2` | `allow rule_allow 2` |

Google and Bing rank a match by the rule's byte length, `*` and `$` included.
Yandex counts neither `*` nor a final `$`; Allow still wins an equal count. This
is one source of the rows where Google allows and Yandex disallows; the
summary lists the others.

The validator reports such a pair as `rule_wildcard_length_split` (warning, on
the Disallow line; ROBO-uhmkmzfw): an Allow and a Disallow of one group that
every reader applies, and a path that Google's and Bing's matchers decide by
one line and Yandex's by the other, read under the whole file. Bing's and
Yandex's matchers are asked as their own crawlers, so a group Yandex's
crawlers do not select gets no row, and Bing's is named only where Bing's
crawlers select the group. The message
names both lines, the path, and the package's RFC 9309 matcher where it
decides by one of them; by its default reading it counts literal characters
only, so it sides with Yandex on the first two fixtures, which each get a row.
The third gets one too, on `/%25`, the escape a crawler sends for a literal
`%`: the validator writes a `%` that starts no escape in a path it builds
that way. On that path the RFC 9309 matcher blocks, by the Disallow, with
Google and Bing, so the message names it on their side.

The path is built from the two rules, never searched for. For a Disallow that
is a plain folder it is a page there with the ending the Allow asks for
(`/shop/x.pdf` for `Disallow: /shop/` / `Allow: /*.pdf$`). A pair that meets
only in a URL no reader would expect gets no row: `Disallow: /*/media/oembed`
/ `Allow: /profiles/*.js$` share `/profiles/media/oembed.js` and the like (#211).

Verdict: EXPECTED-SOURCED. The accepted Yandex corpus:
`ydx-wildcard-specificity-matrix-v1` (`Disallow: /spec/literal/ab*` beats
`Allow: /spec/literal/a**`; observations 2026-07-16 and 2026-07-17) and
`ydx-13-wildcard-specificity-replica-v1` (`Allow: /probe/anchor/exact` beats
`Disallow: /probe/anchor/exact$`; 2026-07-12 and 2026-07-16). Google: "Order of
precedence for rules" (the longest rule). Bing agrees with Google and is
tester-observed for ties (`body-win-bingbot-tie-*`).

### 11. A lower-case escape in a rule (yandex)

Fixture: `User-agent: *` / `Disallow: /a%3cb`, paths `/a%3cb` and `/a%3Cb`.

| Row | `/a%3cb` | `/a%3Cb` |
|---|---|---|
| `google_yandex`, `google_bingbot`, `bing` | default | `disallow rule_disallow 2` |
| `yandex` | default | default |

Google and Bing upper-case a rule's escape and compare it with the URL as
given. Since robotstxtyandex 0.3.0 (Y7) our Yandex backend upper-cases the
target's escapes and compares the rule as written, so the rule matches
neither path. It also decodes the target's escapes of unreserved characters, so
on `/%7Euser` it applies `Disallow: /~user` and not `Disallow: /%7Euser`, the
opposite of Google and Bing (accepted case `ydx-18-percent-equivalence` for the
second). Up to 0.2.0 it compared both as written and disallowed
`/a%3cb`. The owner accepted the library-side target normalization for now
(2026-12-06; ROBO-oxllshcb would move it into the yandex reader's URL steps).

Verdict for Yandex: EXPECTED-SOURCED (finalized, two dates), closed by
ROBO-polznjqh (inventory row `ed-11`). Y7: the Yandex analyzer upper-cases the
URL's escapes and compares the rule as written, so `Disallow: /y7/a%3cb`
matches neither `/y7/a%3cb` nor `/y7/a%3Cb`, and the control
`Disallow: /y7/a%3Cb` matches both (raw `/y7/a<b` matches neither).
robotstxtyandex observations `2026-11-24-` and
`2026-11-30-ydx-y7-lowercase-escape-rule--yandex-seven-behaviors-editor-v1`
and `-ydx-y7-uppercase-escape-rule-control-`
(`docs/SEVEN_BEHAVIORS_REPLICATION_2026-11-30.md`). On the fixture, the engine
and our backend allow both paths: they agree with Google on `/a%3cb` and
differ from it on `/a%3Cb`.
Bing is tester-observed (`body-sr2-bingbot-hexcase-*`). The Google side is the
upstream matcher's behavior (`MaybeEscapePattern`), not a matcher bug; the
validator did not warn about such a rule, and `rule_lowercase_escape` now does
(ROBO-kormmfyg; `design/edge-case-catalog.md`, `esc-lower-hex-rule`). When the
same group already has the rule with the escape in upper case, as Shopify's
default writes `%2b` beside `%2B`, the line is that rule on Google and Bing and
gets the info `rule_lowercase_escape_twin`, naming the upper-case line, instead
(ROBO-nvzzjubl; `tests/testthat/test-validator-url-rules.R` and
`tests/testthat/test-validator-prefix-state.R`).

### 12. An empty `User-agent` value (bing, after a rule)

Fixtures: between `User-agent` lines, `User-agent: *` / `User-agent:` /
`Disallow: /private`, path `/private`; after a rule, `User-agent: *` /
`Disallow: /a` / `User-agent:` / `Disallow: /b`, path `/b`.

| Row | Between `User-agent` lines | After a rule |
|---|---|---|
| `google_yandex`, `yandex`, `google_bingbot` | `disallow rule_disallow 3` | default |
| `bing` | `disallow rule_disallow 3` | `disallow rule_disallow 4` |

Between `User-agent` lines, Google and Bing skip the empty value and keep the
stacked group, and so does our Yandex backend since robotstxtyandex 0.3.0 (Y8).
Up to 0.2.0 it ended the group there, so the rule after it was an orphan.

After a rule the backends still differ. Google and Yandex end the group at the
empty value, so `Disallow: /b` applies to nobody. Bing's contract lets only a
nonempty `User-agent` start a group (`design/robotstxtbing-v2-spec.md` §9.3), so
the `*` group stays open and line 4 applies. The package's RFC 9309 matcher
does the same: `robots_evaluate_text_v1()` disallows `/b` on `rfc9309` as on
`bing`, and allows it on `google` and `yandex`. Yandex's tester allows `/b` too and
disallows `/a` by `Disallow: /a` (finalized, two dates, 2026-12-27 and 2026-12-30,
`ydx-shape-empty-agent-after-rule`). Bing's does the same for Bingbot: it allows `/b`
and disallows `/a` by line 2 (two-date replicated, 2026-12-28 and 2026-12-29,
robotstxt-cpp-bing `bingbot-directive-forms-v1` and `-rep-v1`, `empty-agent-b` and
`empty-agent-a`). So for the Bing backend this row is a LOCAL-FIDELITY-GAP (#174).
Only this position was asked: a `*` group, and the empty line directly below a rule.

The validator's `rule_without_user_agent` row on line 4 names both sides, each
reader's outcome read from its own parse (ROBO-zrgjedli): "For Google and the
package's Yandex matcher, this rule after the empty User-agent on line 3 is in
no group, so no crawler follows it. The package's Bing and RFC 9309 matchers
add this rule to the group of line 1. Name a crawler on line 3, or delete line
3 if the rule belongs to the group Google starts at line 1." Where a reader
reads a value on a line Google reads as empty (the package's Bing and Yandex
matchers read one in a NUL, a vertical tab or a form feed), the row says it
adds the rule to that line's group. A reader that reads no rule on the line
(the package's Yandex matcher on `Disalow: /b`, which Google and Bingbot obey)
is said to read none, never tied to the empty line. A reader that reads the
rule into no group is tied to the empty line only where the same file, with a
crawler named on each empty User-agent line, gives the rule a group for it;
otherwise it is said to put the rule in no group, and Google past its 512,000
bytes is said not to read the rule. One whose parser refuses the body is named
as not reading the file. The advice names the first empty line of a run and
the empty lines since the group Google starts above, up to four by number and
past that three and a count and range. A rule no reader applies keeps the
plain text, and the first shape draws only `empty_user_agent` on line 2.

Verdict for the first shape: EXPECTED-SOURCED (finalized, two dates), closed by
ROBO-xpzkfjbj
(inventory row `ed-12`). Y8: the Yandex analyzer skips the empty value and
keeps the group, as Google and Bing do: `User-agent: Yandex` / `User-agent:` /
`Disallow: /y8/` prohibits `/y8/x`. robotstxtyandex observations
`2026-11-24-` and
`2026-11-30-ydx-y8-empty-user-agent--yandex-seven-behaviors-editor-v1`
(`docs/SEVEN_BEHAVIORS_REPLICATION_2026-11-30.md`).

### 13. A key that starts with `disallow` or `allow` (yandex, bing)

Fixture: `User-agent: *` / `DisallowAITraining: /`, path `/x`; and
`User-agent: *` / `Disallow: /` / `AllowAITraining: /x`, path `/x`.

| Row | `DisallowAITraining` | `AllowAITraining` |
|---|---|---|
| `google_yandex`, `google_bingbot` | `disallow rule_disallow 2` | `allow rule_allow 3` |
| `yandex` | default | `disallow rule_disallow 2` |
| `bing`, for `bingbot` | `disallow rule_disallow 2` | `disallow rule_disallow 2` |

Google's `KeyIsDisallow` and `KeyIsAllow` (`src/robots.cc`) accept any key
that starts with `disallow` or `allow`, ignoring case, so `DisallowAITraining`
is a `Disallow` and `AllowAITraining` an `Allow`. The Yandex and Bing backends
compare the whole field name, so both keys are unknown fields to Yandex, and
`AllowAITraining` is one to Bing.

For `bingbot` and `adidxbot`, and for no other token, the Bing backend also
obeys a fixed list of names (`design/robotstxtbing-v2-spec.md` §9.2.4).
robotstxtbing 0.3.0 took nine for `Disallow`; 0.4.0 holds:

- as written, in lower case and in upper case: `Disalow`, `Disallow-extra`,
  `Dissallow`, `Dissalow`, `Diasllow`, `Disallaw`, `Disallowed`, `Disalowed` and
  `Disallawx` as `Disallow`, and `Allowed` as `Allow`;
- only as written: `DisallowAITraining` and `Disaloww` as `Disallow`, and
  `Allowº` (U+00BA) as `Allow`.

`User-agent: *` / `Disalow: /`, path `/x`, is `disallow rule_disallow 2` on both
Google rows and on `bing`, and default on `yandex`. Another letter case, such as
`DisaLow`, or another ending stays an unknown field on Bing.

Since 0.4.0 the same two crawlers also read some lines with no colon:
`Disallow` with one space, one tab or three spaces before a path led by `/`,
and `Disalow` or `Allow` with one space before one. `User-agent: *` /
`Disallow /x`, path `/x`, is then `disallow rule_disallow 2` on both Google rows
and on `bing`, and default on `yandex`. Google reads any key and any run of
blanks there, if the line has exactly two words, so `Disallow x`,
`Disallow  /x` (two spaces) and `disallow /x` still part the two.

Verdict: Yandex EXPECTED-SOURCED. Bing EXPECTED-SOURCED for the names and lines
above, and a LOCAL-FIDELITY-GAP for `AllowAITraining` (#173).
Google's side is the upstream engine itself, which
`design/engine-profiles.md` §5b checks against the pinned upstream: the prefix
match is `StartsWithIgnoreCase` in `KeyIsAllow` and `KeyIsDisallow`, and it
does not depend on `kAllowFrequentTypos` (Allow takes no typo at all). No
Google page documents the prefix reading, and Google's documented typo
tolerance (`design/engine-profiles.md` §8) does not cover it.
Bing: the backend takes a name or a line only in the exact form that Bing
Webmaster Tools' tester obeyed on at least two dates
(`design/robotstxtbing-v2-spec.md` §9.2.4; robotstxt-cpp-bing
`docs/DECISIONS.md`, entries of 2026-12-12 to 2026-12-19). Every `Disallow` form
has a cell where the tester disallowed and named a line. The `Allow` forms rest
on a contrast: the tester names no line for an allow, and only the opposite
answer on an otherwise identical body ties it to the line. No accepted
expectation covers any of them. The crawler checks: with `Allow /t/` tied with
`Disallow: /t/`, Bingbot fetched the path under both orders, on two dates; with
the longer `Allow /s/t/` after `Disallow: /s/`, it skipped `/s/t/` on one date,
2026-12-31, where the tester and the backend allow it (#66; second date due
2027-01-07; [crawler-malformed-rule-probes.md](crawler-malformed-rule-probes.md)). The
library infers nothing from the list. `AllowAITraining` was asked later, on 2026-12-28
and 2026-12-29 (`bingbot-directive-forms-v1` and `-rep-v1`): with `Disallow: /` and
`AllowAITraining: /t/`, Bingbot's tester allows `/t/` and disallows `/outside`, so it
reads the line as an `Allow`. In the vendored backend it is still an unknown field. No
other spelling was asked, nor was AdIdxBot. Yandex: the accepted
tester case `ydx-parser-directive-suffix` (`inst/yandex-corpus/`: a
`Disallow-extra:` line is ignored, the candidate path is allowed; observed
2026-07-15 and 2026-07-17); and, for both names of this fixture, finalized
observations of 2026-12-27 and 2026-12-30 in which the tester ignores the line
(`tw-b-02411` and `tw-b-02964` of `ydx-three-way-split-b-v1`;
`ydx-shape-allowaitraining`). The vendored lexer implements this by comparing a
field name whole (`ClassifyField`, `AsciiCaseEqual`).
The validator reports such a key with `accepted_directive_prefix`
(ROBO-xglcoagv), naming the key and Google's reading of it, or, for a Disallow
key (ROBO-xdzgtkmm), with `accepted_directive_prefix_live` where Google applies
it, `accepted_directive_prefix_canceled` where only an identical Allow stops it
and `accepted_directive_prefix_redundant` where another line gives the same rule.

### 14. A key that starts with `user-agent` (yandex, bing)

Keys: `User-agentfoo`, `User-agent-x`, `USER-AGENTS`, and the typo forms
`Useragent`, `Useragents` and `User agent`. Fixtures, path `/private`, with
`<key>` each of those:

- bare: `<key>: *` / `Disallow: /private`;
- stacked: `User-agent: bingbot` / `<key>: x` / `User-agent: *` /
  `Disallow: /private`;
- after a rule: `User-agent: Yandex` / `User-agent: bingbot` / `Disallow: /a` /
  `<key>: Other` / `Disallow: /private`.

| Row | Bare | Stacked | After a rule |
|---|---|---|---|
| `google_yandex` | `disallow rule_disallow 2` | `disallow rule_disallow 4` | default |
| `yandex` | default | `disallow rule_disallow 4` | `disallow rule_disallow 5` |
| `google_bingbot` | `disallow rule_disallow 2` | `disallow rule_disallow 4` | default |
| `bing`, for `User agent`, `Useragent` and `User-agents` | `disallow rule_disallow 2` | `disallow rule_disallow 4` | default |
| `bing`, for the other keys | default | default | `disallow rule_disallow 5` |

Google's `KeyIsUserAgent` (`src/robots.cc`) accepts any key that starts with
`user-agent`, ignoring case, and, with `kAllowFrequentTypos` on, any that
starts with `useragent` or `user agent`. Each key is a `User-agent` line to
Google and an unknown field to the Yandex backend. Since robotstxtbing 0.4.0 the
Bing backend reads `User agent` and `Useragent`, each as written, in lower case
and in upper case, and `User-agents`, only as written, as `User-agent` for
`bingbot` and `adidxbot`; 0.3.0 read fewer. It also reads one line with no
colon, exactly `User-agent Other`. The other keys are unknown fields to it. Where a key is an unknown field: bare, the following
rule is an orphan; stacked, Bing seals `bingbot`'s run there (class 1, rule 2a),
and Yandex reaches `*` with the Yandex token; after a rule, line 5 stays in the
group above. Where it is a `User-agent` line, the key starts an `Other` group
after a rule, so line 5 leaves the group above. That last shape is one where
Google allows and a backend that does not read the key disallows. The validator
warns on a key that only starts with `user-agent` with `accepted_directive_prefix` (ROBO-lgoehhhq), naming the key
and Google's reading of it; the typo forms keep `accepted_directive_typo`.

The Yandex form of the stacked shape: `User-agent: Yandex` / `<key>: x` /
`User-agent: Other` / `Disallow: /private` is `disallow rule_disallow 4` for
the Yandex token on `google_yandex` and default on `yandex`, since our Yandex
backend ends a run at any line with a colon that is not `User-agent` (class 1's
Yandex form, Y5).

The `sitemap` prefix is refuted; it served as a control. `KeyIsSitemap` also
matches by prefix, and the typo `site-map` too, so `Sitemapx`, `Sitemaps` and
`Site-map` are `Sitemap` lines to Google and unknown fields to Yandex and Bing.
No backend's access answer tells the two apart: Google ignores both, and
Yandex and Bing end a run at both. Between stacked `User-agent` lines each key
answers as `Sitemap:` does in class 1 (`bingbot` then `*`: Bing default, the
other rows `disallow rule_disallow 4`; `Yandex` then `Other`:
`disallow rule_disallow 4` for the Yandex token on `google_yandex`, default on
`yandex`), and inside a `*` group all four rows are `disallow rule_disallow 3`.
`robots_evaluate_text_v1()` returns access decisions only, no sitemap list, so
a difference in which sitemaps an engine collects cannot show here. The control
would turn red only if Bing or Yandex stopped ending a run
at an unknown field, and then together with class 1.

Verdict: Yandex EXPECTED-SOURCED, on class 13's sources; Bing `User agent`,
`Useragent` and `User-agents` EXPECTED-SOURCED, from tester cells replicated on
two dates that probe those exact names; the other keys UNEVIDENCED. Google's side is the upstream
engine itself, which `design/engine-profiles.md` §5b checks against the pinned
upstream: the prefix match is `StartsWithIgnoreCase` in `KeyIsUserAgent` and
`KeyIsSitemap`. No Google page documents the prefix reading; the typo forms
fall under Google's documented typo tolerance (`design/engine-profiles.md` §8),
which upstream applies by prefix too. Bing: the backend
takes the spellings the tester obeyed on at least two dates, for both crawlers
(`design/robotstxtbing-v2-spec.md` §9.2.4; robotstxt-cpp-bing
`docs/DECISIONS.md`, entry of 2026-12-19). No accepted expectation covers the
names and no crawler log confirms them. §9.2.1-§9.2.4 record no cell for
`User-agentfoo`, `User-agent-x`, `USER-AGENTS` or `Useragents`, so those forms
stay UNEVIDENCED. The tester question, once per key not listed there: body `<key>: bingbot` /
`Disallow: /q14/`, profile Bingbot, path `/q14/x`. Ours: allowed. A disallow
citing line 2 means Bing reads the key as `User-agent`, as Google does; an
allow cites no line and settles nothing (§9.2.3). Yandex: the vendored
lexer compares a field name whole (`ClassifyField`, `AsciiCaseEqual`), as the
accepted case `ydx-parser-directive-suffix` shows for `Disallow`; for this
class the accepted case `ydx-parser-user-agent-space` (`inst/yandex-corpus/`:
a `User agent: Other` line after a Yandex rule leaves the next rule in the
Yandex group; observed 2026-07-15 and 2026-07-17) is the after-a-rule shape
itself.

## Adjacent findings

- **Other prefix-matched keys.** Google's `KeyIsUserAgent` and `KeyIsSitemap`
  also match by prefix. The `User-agent` forms are class 14; the `Sitemap`
  forms are refuted there (ROBO-fslaxaep).

- **A Yandex stacked-run claim our Yandex backend now follows.**
  `design/robotstxtbing-v2-spec.md` §9.3 says the split "is corroborated
  cross-engine: Yandex ends the stack on the same directives (and, stricter
  still, on blank/comment)", citing a sibling-project differential. The
  Yandex evidence confirms the claim: Y5 (finalized, two dates) for blank,
  comment and `Crawl-delay`, and the 2026-07-23 stacked-group-boundary
  captures (finalized, one date) for `Sitemap`, `Host`, `Clean-param` and an
  unknown field. Our Yandex backend ended no stacked run on those lines up to
  robotstxtyandex 0.2.0; since 0.3.0 it ends one at each (class 1's Yandex form,
  ROBO-akmpmvht). The validator names Yandex ending the group at each
  of those lines (`user_agent_joined_*`, `ai_training_token_stacked`).
- **The Bing `msnbot` tier.** Bing's 2012 post lists selection as
  `bingbot` > `msnbot` > `*`. The Bing backend has no `msnbot` tier
  (`User-agent: msnbot` / `Disallow: /private` then `User-agent: *` /
  `Allow: /` answers from `*`), as its contract's "remove unproved historical
  tiers" gate says, and the tier is contradicted (inventory row `nc-msnbot`).
  Google with `bingbot` agrees, so no disagreement follows. Since
  ROBO-mtjcdmjm `design/engine-profiles.md` §5 states the selection without the
  tier and keeps the post only as contradicted historical guidance.
- **A Yandex rule that starts with `*`.** Unobserved: no reading of Yandex's
  tester covers a rule such as `Disallow: *.pdf$`. Our Yandex backend obeys it,
  as the other backends do.
- **Two readings of RFC 9309 for a line inside a stacked run.**
  `design/robotstxtbing-v2-spec.md` §9.3 says rule 2a "aligns the contract
  with the observed Bing tester and the RFC 9309 §2.2.1 literal reading": §2.2.1
  "groups *consecutive* `user-agent` lines and begins the rule section at the
  first non-`user-agent` line, so an intervening line ends the stack". RFC 9309
  §2.2.4 says "a "Sitemaps" record MUST NOT terminate a group"
  (`design/edge-case-catalog.md` "Sources"), and Google keeps the stack. The
  two documents read the RFC against each other for the `Sitemap` case;
  neither changes a verdict here, since class 1's Bing and Google sides are
  each sourced to the engine's own contract or spec.

## Tester questions (for ROBO-bpywsjwv)

Each body is entered in the tester's editor for `https://example.com`; paths are
checked one per line. "Ours" in each question is what our backend answered on 2026-11-13; the table's column is what it answers since the re-vendor of robotstxtbing 0.2.0 and robotstxtyandex 0.3.0 (ROBO-jtsmzesl, 2026-12-06).

Every question was answered on 2026-11-13, in Bing Webmaster Tools' robots.txt
Tester and Yandex Webmaster's robots.txt analysis (ROBO-bpywsjwv comments, in the fp archive;
the fp snapshot deleted on 2026-12-20 kept a copy, at
`958cc676c1441c9d5776c2f40ca5366d88c0fe1d:design/tracker-snapshot.md`). An answer alone is a lead; the
grade column says what has since been finalized, and the inventory row holds
the provenance.

| Question | Answer, 2026-11-13 | Ours | Grade now | Inventory row |
|---|---|---|---|---|
| B1 (class 2) | `/b1/x` allowed: the BOM spoils line 1 | agrees | lead | `ed-02-bing` |
| B2 (class 3) | the `/`, space and `*` suffix paths disallowed: each form selects Bingbot | agrees | two-date replicated; accepted in robotstxtbing 0.2.0 | `ed-03-bing` |
| B3 (class 6) | a rule with a listed Latin-1, C1 or combining character matches no target | agrees | lead; Latin-1 literals replicated | `ed-06-bing` |
| B4 (classes 7, 8) | `/b4/x` disallowed for both bodies: CR ends a line | agrees | CR CR LF: crawl log; lone CR: RFC 9309 default, not observed | `ed-07-08-bing` |
| B5, B6, B7 (ties) | as ours | agrees | lead | `ed-bing-ties` |
| Y1 (class 2) | `/y1/x` prohibited: a leading BOM is skipped | agrees | submitted: lead; served (rl64): finalized, two dates | `ed-02-yandex` |
| Y2 (class 3) | all allowed: no form selects Yandex | agrees | lead | `ed-03-yandex` |
| Y3 (class 4) | all prohibited: a space or tab before the colon is trimmed | agrees | finalized, two dates | `ed-04-yandex` |
| Y4 (class 6) | all allowed: a raw non-ASCII rule matches nothing | agrees | finalized, two dates | `ed-06-yandex` |
| Y5 (class 1) | all allowed: `Crawl-delay`, comment and blank lines end the stack | agrees | finalized, two dates | `ed-01-yandex` |
| Y6 (classes 7, 8) | `/y6/x` prohibited for both bodies: CR ends a line | agrees | submitted: lead; served (rl66, rl68): finalized, two dates | `ed-07-08-yandex` |
| Y7 (class 11) | both allowed: a lower-case escape in a rule matches nothing | agrees | finalized, two dates | `ed-11` |
| Y8 (class 12) | `/y8/x` prohibited: the empty value is skipped | agrees | finalized, two dates | `ed-12` |
| Y9, Y10 (ties) | as ours | agrees | lead | `ed-10` |

**B1, Bing, class 2 (BOM).** Body: the bytes `EF BB BF`, then
`User-agent: *` / `Disallow: /b1/`. Profile Bingbot; path `/b1/x`. Disallow:
Bing skips a leading BOM, as Google does, and our scanner should too. Allow
(ours): the BOM spoils line 1. The editor may drop or keep the BOM, so record
whether it kept it; if it cannot carry one, the case needs a served file
(ROBO-ogwchglq) and is "not testable" in the editor.

**B2, Bing, class 3 (suffix).** Body: `User-agent: bingbot/2.0` /
`Disallow: /b2/slash/` / blank / `User-agent: bingbot 2.0` /
`Disallow: /b2/space/` / blank / `User-agent: bingbot*` / `Disallow: /b2/star/`
/ blank / `User-agent: *` / `Disallow: /b2/wild/`. Profile Bingbot; paths
`/b2/slash/x`, `/b2/space/x`, `/b2/star/x`, `/b2/wild/x`. Ours: only
`/b2/wild/x` disallowed. A disallowed suffix path means Bing reads that form as
`bingbot`, as Google does (and then `/b2/wild/x` becomes allowed).

**B3, Bing, class 6 (raw non-ASCII).** Body: `User-agent: bingbot` /
`Disallow: /b3/café`. Paths `/b3/caf%C3%A9` and `/b3/café` typed raw. Ours:
the escaped path allowed, the raw one disallowed. Escaped disallowed means
Bing escapes the rule, as Google does. Record the target the tester displays,
since it may escape a raw path itself.

**B4, Bing, classes 7 and 8 (CR).** Body with CR CR LF after each line:
`User-agent: bingbot` / `Disallow: /b4/`; a second body with lone CR. Path
`/b4/x`. Ours: allowed for both. Disallowed means Bing ends a line at CR. As
with B1, record whether the editor kept the bytes; if it normalizes line
endings, the case needs a served file.

**Y1, Yandex, class 2 (BOM).** Body: `EF BB BF`, then `User-agent: Yandex` /
`Disallow: /y1/`. Crawler Yandex; path `/y1/x`. Ours: allowed. Prohibited
means Yandex skips a leading BOM. Same editor caveat as B1.

**Y2, Yandex, class 3 (suffix).** Body: `User-agent: Yandex/1.0` /
`Disallow: /y2/slash/` / blank / `User-agent: Yandex*` / `Disallow: /y2/star/`
/ blank / `User-agent: Yandex, Other` / `Disallow: /y2/list/`. Crawler Yandex;
paths `/y2/slash/x`, `/y2/star/x`, `/y2/list/x`. Ours: all allowed. A
prohibited path means Yandex reads that form as `Yandex`. (The space form is
already observed: not matched.)

**Y3, Yandex, class 4 (whitespace before the colon).** Body:
`User-agent: Yandex` / `Disallow : /y3/space` / `Disallow\t: /y3/tab` (a tab) /
`Disallow: /y3/control`. Paths `/y3/space`, `/y3/tab`, `/y3/control`. Ours:
only `/y3/control` prohibited. Prohibited space or tab paths mean Yandex trims
the field name, as Google and Bing do. Record the analyzer's diagnostics.

**Y4, Yandex, class 6 (raw non-ASCII).** Body: `User-agent: Yandex` /
`Disallow: /y4/каталог` / `Disallow: /y4/café`. Paths
`/y4/%D0%BA%D0%B0%D1%82%D0%B0%D0%BB%D0%BE%D0%B3`, `/y4/каталог`,
`/y4/caf%C3%A9`, `/y4/café`. Ours: only the raw paths prohibited. Escaped
paths prohibited means Yandex escapes the rule; all allowed, with an analyzer
error, means Yandex drops the rule as the docs' Cyrillic ban suggests.

**Y5, Yandex, class 1 (stacked run).** Body: `User-agent: Yandex` /
`Crawl-delay: 5` / `User-agent: Other` / `Disallow: /y5/cd` / blank /
`User-agent: Yandex` / `# note` / `User-agent: Other` / `Disallow: /y5/comment`
/ blank / `User-agent: Yandex` / blank / `User-agent: Other` /
`Disallow: /y5/blank`. Paths `/y5/cd/x`, `/y5/comment/x`, `/y5/blank/x`.
Ours: all three prohibited (the stack holds). An allowed path means that line
ends the stack for Yandex, as `design/robotstxtbing-v2-spec.md` §9.3 claims, and
our Yandex backend would then contradict Yandex.

**Y6, Yandex, classes 7 and 8 (CR).** As B4, with `User-agent: Yandex` and
path `/y6/x`. Ours: allowed for both.

**Y7, Yandex, class 11 (escape case).** Body: `User-agent: Yandex` /
`Disallow: /y7/a%3cb`. Paths `/y7/a%3cb`, `/y7/a%3Cb`. Ours: the lower-case
path prohibited, the upper-case one allowed. The reverse means Yandex
upper-cases the rule's escape, as Google and Bing do; both prohibited means it
ignores escape case.

**Y8, Yandex, class 12 (empty value).** Body: `User-agent: Yandex` /
`User-agent:` / `Disallow: /y8/`. Path `/y8/x`. Ours: allowed. Prohibited means
Yandex skips the empty value and keeps the group.

The questions below are for "Precedence ties" (ROBO-kbrzbccu, after "What a
fix would touch"). Each pair of rules is its own body, so no rule of one shape
reaches another shape's path.

**B5, Bing, precedence ties: escape case.** Body: `User-agent: bingbot` /
`Allow: /b5/a%3cb` / `Disallow: /b5/a%3Cb`. Path `/b5/a%3Cb`. Ours: allowed
(Bing upper-cases the Allow's escape, both rules are 9 bytes and Allow wins a
tie). Disallowed means Bing does not compose its escape upper-casing with its
tie rule.

**B6, Bing, precedence ties: wildcards.** Four bodies, each
`User-agent: bingbot` and one pair: `Allow: /b6/a*` / `Disallow: /b6/ab`, path
`/b6/ab`; `Allow: /b6/*b$` / `Disallow: /b6/xyb`, path `/b6/xyb`;
`Allow: /b6/c$` / `Disallow: /b6/c*`, path `/b6/c`; `Allow: /b6/d$e` /
`Disallow: /b6/d*ex`, path `/b6/d$ex`. Ours: the first three allowed (a tie,
since Bing ranks by the rule's raw byte length, `*` and `$` included), the last
disallowed (8 bytes against 7). A disallowed `/b6/ab` means Bing drops `*`
from the length. A disallowed `/b6/xyb` means it drops `*` or a final `$`. A
disallowed `/b6/c` means it drops a final `$` but counts `*` (dropping both
still ties). An allowed `/b6/d$ex` means it drops `*` but counts an inner `$`,
as Yandex does (7 against 7). Record the target the tester displays for
`/b6/d$ex`, since it may escape `$`.

**B7, Bing, precedence ties: two groups.** Body: `User-agent: bingbot` /
`Allow: /b7/` / blank / `User-agent: bingbot` / `Disallow: /b7/`; a second
body with the two rules swapped. Path `/b7/x`. Ours: allowed for both (the
groups merge, and Allow wins the tie). Disallowed for one body only means Bing
breaks a tie across groups by group order.

**Y9, Yandex, precedence ties: two groups.** As B7, with `User-agent: Yandex`
and `/y9/`; path `/y9/x`. Ours: allowed for both.

**Y10, Yandex, precedence ties: an inner `$`.** Two bodies, each
`User-agent: Yandex` and one pair: `Allow: /y10/a$b` / `Disallow: /y10/a*bx`,
path `/y10/a$bx`; `Disallow: /y10/c$d$` / `Allow: /y10/c$d`, path `/y10/c$d`.
Ours: allowed for both (an inner `$` counts as one byte, `*` and a final `$`
none, so each pair counts 8 and 8). Prohibited means Yandex reads an inner `$`
otherwise. Record the target the tester displays, since it may escape `$`.

## What a fix would touch

No class is OUR BUG, so nothing is filed as a fix. The changes that the tester
answers of 2026-11-13 called for have shipped, in robotstxtbing 0.2.0 and in
robotstxtyandex 0.3.0 (profile `yandex-0.2.0`); the misspelled names the Bing
tester obeyed followed in robotstxtbing 0.3.0 and 0.4.0, and more names, lines with no colon and
characters in 0.5.0. A later answer that contradicts
a backend changes a frozen engine profile again: for Bing the scanner, lexer or
selection rules of `design/robotstxtbing-v2-spec.md` §8, §9.1, §9.2 or §13; for
Yandex the `yandex-0.4.0` profile. Each such change is the maintainer's decision
(`[USER]`), followed by a normal code issue, as ROBO-bpywsjwv's scope says.

## Precedence ties (ROBO-kbrzbccu)

- Pins: `allow-wins-equal-length-tie` and `inner-dollar-is-literal-byte` in
  `tests/spec/compliance.jsonl`; the shapes of classes 6, 10 and 11 as listed
  in "Method". The table's own pairs were pinned until 4c723b1
- Tester questions: B5 to B7, Y9 and Y10 above

An Allow and a Disallow of equal priority that both match a path tie, and every
backend gives the tie to Allow: Google by the longest rule with Allow on a tie,
Yandex in `IsBetter()` (`src/vendor/robotstxtyandex/src/access_matcher.cc`:
equal count, then Allow, then the earlier line), Bing in `winner.cpp`
(`tie-allow-wins`, either order). Upstream's own test and the existing tie
fixtures are literal. These shapes tie only after normalization, through a
wildcard, or across groups. Each runs on the four rows of "Method", in both
source orders: the winner stays Allow and the matched line moves with it, so a
winner taken by line order would show. Beside each shape a control runs, in one
order, with a longer Disallow. On the Google rows it is one byte longer and
wins, which shows that the tie, not a non-match, decides the Google answer. On
the Yandex and Bing rows it is a control only where both rules match. For the
raw `/é` shape, on `yandex` and `bing`, and for the escape-case shape, on
`yandex`, the Allow does not match the control's path, so the Disallow wins
for that reason. In the `/a*` and `/*b$` shapes the Yandex Disallow is longer
by two (4 against 2). In the `/a$` shape the second `*` adds nothing on Yandex,
so the tie stays and Allow wins there.

| Shape | Path | `google_*` | `yandex` | `bing` |
|---|---|---|---|---|
| `Allow: /é` (raw) / `Disallow: /%C3%A9` | `/%C3%A9` | Allow | Disallow | Disallow |
| the same | raw `/é` | default | Disallow | default |
| `Allow: /a%3cb` / `Disallow: /a%3Cb` | `/a%3Cb` | Allow | Disallow | Allow |
| the same | `/a%3cb` | default | Disallow | default |
| `Allow: /a*` / `Disallow: /ab` | `/ab` | Allow | Disallow | Allow |
| `Allow: /*b$` / `Disallow: /xyb` | `/xyb` | Allow | Disallow | Allow |
| `Allow: /a$` / `Disallow: /a*` | `/a` | Allow | Allow | Allow |
| `Allow: /p` and `Disallow: /p` in two groups for the row's token | `/p` | Allow | Allow | Allow |
| `Allow: /a$b` / `Disallow: /a*bx` | `/a$bx` | Disallow | Allow | Disallow |
| `Allow: /a$b` / `Disallow: /a$b$` | `/a$b` | Disallow | Allow | Disallow |

Allow or Disallow means the rule of that kind wins, at its own line; default
means neither rule matches.

- **Normalization.** Google escapes a rule's non-ASCII bytes and upper-cases its
  escapes (`MaybeEscapePattern`), so `/é` and `/%C3%A9`, and `/a%3cb` and
  `/a%3Cb`, are one rule, and Allow wins. It never escapes the URL, so the raw
  and lower-case paths match neither rule. Yandex compares the rule as written
  but escapes the URL's non-ASCII bytes and upper-cases its escapes (classes 6
  and 11, Y4 and Y7), so the raw `/é` and lower-case rules match nothing and
  the escaped Disallow matches every path. Bing holds the raw `/é` rule inert
  (class 6) but upper-cases a rule's escape (class 11), so it ties the
  escape-case pair as Google does.
- **Wildcards.** Google and Bing count every byte of the rule, `*` and `$`
  included; Yandex counts neither `*` nor a final `$` (class 10). `/a*` against
  `/ab` and `/*b$` against `/xyb` tie on Google and Bing, and Yandex's longer
  Disallow wins. `/a$` against `/a*` ties on every backend (3 and 3; Yandex 2
  and 2). With a second `*` (`Disallow: /a**`) Google and Bing disallow, while
  Yandex still counts 2 and allows.
- **A `$` against a literal of the same length cannot tie.** A `$` pattern
  without `*` matches only the path one byte shorter than the pattern, and a
  literal of the pattern's length cannot match that path: `Allow: /ab$` /
  `Disallow: /abc` on `/ab` is Allow on every row because the Disallow does not
  match. The table therefore uses the two forms that can tie: a `*` in the `$`
  side (`/*b$` against `/xyb`), and `$` against `*` (`/a$` against `/a*`).
- **Two groups.** Each backend merges two groups for one agent before ranking,
  so the tie across them goes to Allow in either group order. The bodies name
  the row's own token in both groups (`Yandex` on the Yandex rows, `bingbot` on
  the bingbot rows). When this was written, the Yandex and Bing backends gave no
  decision for another token; since ROBO-bqfdoimn (30dde62) they decide any
  token the grammar admits, by its own group or else `*`. Google with `FooBot`
  answers the same.
- **An inner `$`.** Only a final `$` anchors; an inner `$` is a literal byte on
  every backend. Yandex counts it as one byte, so `/a$b` (4) ties `/a*bx` and
  `/a$b$` (4 each), and Allow wins. Google and Bing count 4 against 5, so the
  Disallow wins.

Verdicts. Google: the vendored matcher, which `design/engine-profiles.md` §5b
checks against the pinned upstream; no shape here is in a §5b difference class
(empty value, window, `max_bytes` cut, input screening; the NUL class is
resolved, ROBO-pvqrfvol). Yandex:
EXPECTED-SOURCED for the wildcard and `$` ties, which compose class 10 with the
accepted `ydx-05-ties-wildcards` cases (`ydx-05-yandex-wild-root`:
`/wild/root*` against `/wild/root$` goes to Allow); the normalization shapes
follow classes 6 and 11 (EXPECTED-SOURCED, finalized, two dates: Y4 and Y7);
two groups and the inner `$` are EXPECTED-SOURCED (lead): Y9 and Y10 were
answered as ours (inventory row `ed-10`). Bing: the tester ties
(`body-win-bingbot-tie-*`) are literal, its escape upper-casing
(`body-sr2-bingbot-hexcase-*`) and repeated groups
(`exp-sel-bingbot-repeated-groups`) are tester-observed apart, and B5 to B7,
which compose them, were answered as ours: EXPECTED-SOURCED (lead; inventory
row `ed-bing-ties`). The raw `/é` shape follows class 6 (Bing
EXPECTED-SOURCED, lead). No backend contradicts its own source or contract,
so nothing is OUR BUG.

Maintainer step: the Google rows come from the vendored matcher only.
`dev/google-fidelity/differential.R` reads only `gf_cases()` in
`dev/google-fidelity/fixtures/cases.R` and needs the
upstream reference binary, which `dev/google-fidelity/build-reference.sh`
builds from a google/robotstxt checkout you provision at the pinned SHA
(`design/engine-profiles.md` §5b), so re-deriving these rows from upstream
means adding them there as `pattern` cases with the reference answers and
running `Rscript dev/google-fidelity/differential.R <google_ref binary>`
(exit 0).
