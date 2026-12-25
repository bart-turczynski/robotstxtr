# Yandex Unicode rule warning

`yandex_rule_inert_unicode` is a line-specific warning from text, full and
URL validation. It marks an Allow or Disallow rule whose value is
well-formed UTF-8 but holds raw non-ASCII characters, which the package's
Yandex backend matches to no URL. The document's `encoding` remains `utf-8`
when its bytes are well-formed. This implements ROBO-ovgfyowt; the backend
adoption was ROBO-spssfbdo. No matcher changes.

## Scope

The warning covers every raw character at or above U+0080, not a list. The
[integration contract v2, section 4 item
3](robotstxtyandex-integration-v2-spec.md), adopts the rule: the backend
writes each target byte at or above 0x80 as an upper-case escape and
compares the rule as written, so a rule with such a raw byte matches no
target. That holds for any character, for Allow and Disallow, and with `*`
and `$`. The claim is about the package's backend. What Yandex itself was
seen to do is narrower.

This is independent of Bing's check (`design/bing-unicode-warning.md`),
whose character set is measured and does not include Cyrillic. Google
escapes the rule itself, so a raw rule works there and draws no Google
warning.

## Evidence limits

All observations are from the Yandex Webmaster robots.txt analyzer, with a
submitted body, the crawler label `Yandex` and Disallow rules. None is a
crawler observation. The cases are in `inst/yandex-corpus/cases.json`.

| Body | Characters | Result | Dates |
| --- | --- | --- | --- |
| `ydx-y4-raw-non-ascii-rules` | raw `каталог` (U+043A, U+0430, U+0442, U+043B, U+043E, U+0433) and U+00E9 | no raw or escaped target matched; ASCII controls matched | 2026-11-24, 2026-11-30 |
| `ydx-y4-escaped-rule-control` | the same, as upper-case escapes | raw and escaped targets matched | 2026-11-24, 2026-11-30 |
| `ydx-20-literal-unicode-rules` | raw U+043F, U+00E9, `e` + U+0301, U+1F600, each before a final `$` | no raw or escaped target matched; ASCII controls matched | 2026-07-17, 2026-11-24 |
| `ydx-21-escaped-unicode-rules` | the same, as upper-case escapes | raw and escaped targets matched; U+00E9 and `e` + U+0301 did not match each other | 2026-07-17, 2026-11-24 |

Observation IDs:

- `obs-2026-11-24-ydx-y4-raw-non-ascii-rules-yandex-seven-behaviors-editor-v1`
- `obs-2026-11-30-ydx-y4-raw-non-ascii-rules-yandex-seven-behaviors-editor-v1`
- `obs-2026-11-24-ydx-y4-escaped-rule-control-yandex-seven-behaviors-editor-v1`
- `obs-2026-11-30-ydx-y4-escaped-rule-control-yandex-seven-behaviors-editor-v1`
- `obs-2026-07-17-ydx-20-literal-unicode-rules--yandex-unicode-equivalence-v1`
- `obs-2026-11-24-ydx-20-literal-unicode-rules-yandex-seven-behaviors-july-replay-v1`
- `obs-2026-07-17-ydx-21-escaped-unicode-rules--yandex-unicode-equivalence-v1`
- `obs-2026-11-24-ydx-21-escaped-unicode-rules-yandex-seven-behaviors-july-replay-v1`

Inferred from the backend, not measured: every other character, Allow rules,
`*` patterns and the `YandexAdditionalBot` label. The message says so for
characters, Allow and wildcards.

Documentation is a separate source: `design/engine-profiles.md` section 8
records that Yandex prohibits Cyrillic in robots.txt and asks for Punycode
or percent-encoding (`[documented]`). It states a requirement, not what a
raw rule matches, so the message does not cite it as proof.

The analyzer's `WARN_SUSPECT_SYMBOL` is not evidence of an inert rule: it
also appeared on `/y7/a<b` and `/y10/a$b`, which matched. Such ASCII rules
draw no warning here.

## Parsing and repair

The check reads a line as the backend's lexer does: the first `#` ends it,
only spaces and tabs are trimmed, also before the colon, and the field name
is `Allow` or `Disallow` in any ASCII case. A Google prefix key, accepted
typo or missing colon is not a Yandex rule. A byte-order mark is skipped at
the start of line 1 only. Google's line buffer does not apply. The line is
read past a NUL; the message then calls NUL handling unmeasured package
behavior and gives no repair. A value led by neither `/` nor `*` gets no
row: the backend drops it for that reason, and `rule_missing_leading_slash`
covers it. A rule before any User-agent line still gets one. A value with
malformed UTF-8 keeps its encoding diagnostics only.

Each warning names distinct characters, their UTF-8 bytes and the first byte
column on the physical line, starting at 1 and counting a byte-order mark's
three bytes. It lists at most ten and counts the rest.

The repair is to write the characters' UTF-8 bytes as upper-case escapes,
which the paired bodies above confirm for the measured characters. The
message words it as a condition ("to match URLs holding these characters"),
since a stray character may be better removed. It adds that any other
character URLs carry escaped, such as a space, needs its escape too: the
backend compares `/%C3%A9 b` as written, so it misses `/%C3%A9%20b`. A
lower-case escape, or an escape of an unreserved character, matches nothing
in the backend either; when the value holds one, the message says that
encoding the raw characters is not enough.

For possible stray text the message asks the reader to check the intended
URL and omits the repair example. It uses the same checks as the
[Bing warning](bing-unicode-warning.md#raw-characters-outside-the-set)
and still reports any escape that independently prevents a match.

Google reads a raw rule and its escaped form as one rule, but the escaped one
is the only one the Yandex backend matches. So a rule that draws this warning
is never the earlier rule of a `duplicate_rule` row, nor the Allow of a
`disallow_tied_by_allow` row, for a rule that backend applies. A raw Allow
before its escaped Disallow splits the readers instead: Google's and the
RFC 9309 matcher allow the path and the Yandex backend blocks it, which
`disallow_tied_for_some` reports on the Disallow.

The same holds for every reader of any crawler: Google, Bing, Yandex and the
RFC 9309 matcher. A line repeats or ties another only when each of them that
applies it applies the other too, as the same rule, by its own parse
(`rule_readings()`). Otherwise deleting the line would change a decision:

- Of the package's matchers, only Google's reads an accepted typo, a missing
  colon or a prefix key as a rule.
- Yandex ignores a raw non-ASCII byte, a lower-case escape and an escaped
  unreserved character.
- Bing applies those escapes, ignores some raw characters, and matches the
  other raw bytes as written, not as their escapes.
- The RFC 9309 matcher skips a rule that is not valid UTF-8.
- Bing and Yandex read a value on past a NUL, where Google ends it, so their
  rule matches no URL.
- Only Google cuts a line at 16,663 bytes and trims a vertical tab or form
  feed around a value, so two rules it reads as one can differ elsewhere.

A line only Google applies can still repeat another such line.
