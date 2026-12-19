# Bing Unicode rule warning

`bing_rule_inert_unicode` is a line-specific warning from text, full and
URL validation. It identifies valid UTF-8 bytes that make an Allow or
Disallow rule inert in the package's Bing backend. The document's
`encoding` remains `utf-8` when its bytes are well-formed.

The authority is the adopted [robotstxtbing contract, section 10's
2026-12-03 amendment](robotstxtbing-v2-spec.md), unchanged in 0.3.0 and
imported through [integration contract v4](robotstxtbing-integration-v4-spec.md),
with payload commit `7b9e4796e949946917a42270483234bc7c7ef743`. This implements
ROBO-wrlaufai; the backend adoption was ROBO-spssfbdo. No matcher changes.

The exact set is U+0081, U+008D, U+008F, U+0090, U+009D;
U+00A0–U+00FF; U+0301, U+0304, U+0305, U+0308, U+030A and U+0327.
U+0080, the other C1 characters, the other combining marks and higher
scalars are controls, not additional affected ranges.

## Evidence limits

The sibling's `docs/DECISIONS.md` entries dated 2026-12-02 and 2026-12-03
record BING-snztgvmf's finalized sweep and BING-yhfmjkuj's owner adoption:

| Rule form | Evidence |
| --- | --- |
| Literal Disallow containing the five C1 or six combining members | Bing Tester, Bingbot and AdIdxBot, two dates |
| Literal Disallow containing U+00A0, U+00AD, U+00C0, U+00D7, U+00DF, U+00E9, U+00F7 or U+00FF | Same two-date sample |
| Literal Disallow containing the other 88 members of U+00A0–U+00FF | Single date per profile; explicit owner exception |
| Mid-rule U+00A0, U+00AD, U+00E9, U+00FF or U+0301 | Two dates, both profiles |
| Allow, wildcard forms and generic-token behavior | Adopted inference; the earlier `unicode-v1` terminal-dollar cells agree |

The durable observation plans are `bingbot-latin1-sweep-served-v1` and
`adidxbot-latin1-sweep-served-v1`: `u-0080` through `u-00ff`, `u-0300`
through `u-036f`, and the `m-` and `b-` controls. The later-date sample has
51 units per profile. The warning states the one/two-date distinction and
the inference limits; it does not assert verified crawler behavior.
The Tester's U+0080 control and a Live URL finding disagree, so no general
non-ASCII crawler claim follows from this set.

## Parsing and repair

The check uses the package's Bing matcher's exact, case-insensitive field
names with a colon, space/tab trimming and the first `#` as the comment
boundary. A Google prefix key, accepted typo, missing colon or leading BOM
is not a rule to that matcher, but for the nine misspelled `Disallow` names
Bing's crawlers obey since
robotstxtbing 0.3.0 (ROBO-tteivedo): such a line warns when Bingbot or
AdIdxBot obeys the name and selects its group, its `directive` is `disallow`,
and the message names the crawlers. Bing's own tester did obey a
`Disallow /x` line without its colon, on two dates and for both crawlers
(`robotstxtbing-v2-spec.md`, section 9.2.2).
The whole physical line is read, including bytes beyond Google's line
buffer and past a NUL; the latter message explicitly calls NUL handling
unmeasured package behavior. A malformed UTF-8 value retains its existing
encoding diagnostics and gets no new Unicode warning. Invalid bytes only
in a comment do not hide an affected valid value.

Each warning names distinct affected scalars, their UTF-8 bytes and the
first byte column on the physical line, starting at 1. It lists at most ten
distinct scalars and counts the rest. Comment-only occurrences and
percent-encoded values do not trigger it. There is no blanket repair
recommendation: the accepted literal sweep establishes no universal
percent-encoded replacement across characters, positions and rule forms.
No input bytes, encoding status, backend decision or evidence grade change.

## Raw characters outside the set

`bing_rule_raw_non_ascii` (warning, ROBO-fridzewo) covers a rule whose
value holds raw non-ASCII characters and none from the set. The package's
Bing matcher compares such a rule byte for byte: it matches the raw URL,
as Bing's tester did for a literal Cyrillic `п` rule
([backend comparison](backend-comparison.md), `bing-unicode-above-latin1`),
and misses the percent-encoded URL crawlers request, which Google's matcher
blocks. That second half has no tester result, and the message says so.
It advises writing the escape, naming the first character's.

It reads the same lines as `bing_rule_inert_unicode`, misspelled names
included, and keeps the Yandex check's scope: a well-formed UTF-8 value led
by `/` or `*`, without a NUL. A rule that matches nothing for another
reason (`Disallow: ж`, a NUL) gets no row. A value that also holds a set
member gets the inert-set row only, since the rule is dropped either way.
An escaped twin of the rule in the same group does not silence the row.

The focused tests reproduce the sweep set and controls independently of
the local matcher's verdicts, check Allow and wildcard inference wording,
pin the canonical message, and compare text/raw input with a mocked fetched
body. Existing lexical tests retain invalid-UTF-8 coverage.
