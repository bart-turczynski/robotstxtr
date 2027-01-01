# Bing Unicode rule warning

`bing_rule_inert_unicode` is a line-specific warning from text, full and
URL validation. It identifies valid UTF-8 bytes that make an Allow or
Disallow rule inert in the package's Bing backend. The document's
`encoding` remains `utf-8` when its bytes are well-formed.

The authority is the adopted [robotstxtbing contract, section 10's
2026-12-03 and 2026-12-26 amendments](robotstxtbing-v2-spec.md), imported
through [integration contract v6](robotstxtbing-integration-v6-spec.md), with
payload commit `c9245103e4daf6604ab6c2752435112a3905c1c7`. This implements
ROBO-wrlaufai; the backend adoption was ROBO-spssfbdo, and robotstxtbing 0.5.0
added three characters (#127). No matcher changes.

The exact set is U+0081, U+008D, U+008F, U+0090, U+009D;
U+00A0–U+00FF; U+0110; U+0301, U+0304, U+0305, U+0308, U+030A and U+0327;
U+2019 and U+20AC.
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
| Literal Disallow containing U+0110, U+2019 or U+20AC | Two dates, both profiles (2026-12-12 and 2026-12-16) |
| Allow, wildcard forms and generic-token behavior | Adopted inference; the earlier `unicode-v1` terminal-dollar cells agree |

The durable observation plans are `bingbot-latin1-sweep-served-v1` and
`adidxbot-latin1-sweep-served-v1`: `u-0080` through `u-00ff`, `u-0300`
through `u-036f`, and the `m-` and `b-` controls. The later-date sample has
51 units per profile. The warning states the one/two-date distinction and
the inference limits; it does not assert verified crawler behavior.
The Tester's U+0080 control and a Live URL finding disagree, so no general
non-ASCII crawler claim follows from this set. The crawler has not settled it
either. After our own tool checks of 2026-12-04, and up to 2026-12-24, Bingbot
fetched none of the 270 linked sweep pages of rl90, whose file holds these
rules, and 108 different ones of rl93, which has no rule for Bingbot. No fetch
contradicts the Tester. But the pages it left out include some that the Tester
allows, so the gap may also be a matter of discovery.

## Parsing and repair

The check uses the package's Bing matcher's exact, case-insensitive field
names with a colon, space/tab trimming and the first `#` as the comment
boundary. A Google prefix key, accepted typo, missing colon or leading BOM
is not a rule to that matcher, but for the misspelled names and colon-less
lines Bing's crawlers obey (robotstxtbing 0.4.0, spec section 9.2.4;
ROBO-tteivedo, #86): such a line warns when Bingbot or AdIdxBot obeys it and
selects its group, its `directive` is the one the crawlers read, and the
message names the crawlers. A colon-less line is split at the blank after its
name, as the library does. An exact name warns only in a group
Bingbot or AdIdxBot selects, as for `bing_rule_raw_non_ascii` below: a
rule in a Yandex- or Googlebot-only group, or before any User-agent line,
gets no row.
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
value holds raw non-ASCII characters and none from the set, for Bingbot
and AdIdxBot. For them the package's Bing matcher compares such a rule
byte for byte: it matches the raw URL and misses the percent-encoded one,
which Google's matcher blocks. Bing's tester measured both halves for
Bingbot and AdIdxBot (robotstxt-cpp-bing
`corpus/observations/bingbot-unicode-v1` and `adidxbot-unicode-v1`; the
raw half is also row `bing-unicode-above-latin1` of the
[backend comparison](backend-comparison.md)). The raw rule
`Disallow: /p20/cyrillic/п$` disallowed the raw target
(`obs-uni-bingbot-p20-cyrillic-literal`) and allowed `/p20/cyrillic/%D0%BF`
and its lower-case form (`obs-uni-bingbot-p20-cyrillic-percent-upper`,
`-percent-lower`). The upper-case escaped rule
`Disallow: /p21/cyrillic/%D0%BF$` allowed the raw target
(`obs-uni-bingbot-p21-cyrillic-literal`), disallowed the identically
escaped one (`obs-uni-bingbot-p21-cyrillic-percent-upper`) and allowed the
lower-case escape `/p21/cyrillic/%d0%bf`
(`obs-uni-bingbot-p21-cyrillic-percent-lower`); AdIdxBot's `obs-uni-adidxbot-`
records of the same names agree. Each form matches only its own spelling,
so the message advises adding the upper-case escaped form and keeping the
raw one, naming the first character's escape. Where the rule's group and
directive already hold that escaped form, it says so and advises keeping
both. That form counts in either hex case: those records vary the case of the
URL's escapes, and a lower-case escape in a rule matched the upper-case URL in
Bing's tester (the `percent-hexcase-indifferent` cells behind the
[2026-12-05 amendment](robotstxtbing-v2-spec.md) of section 10), so the
package's Bing matcher upper-cases the escapes of a rule. If the value shows
signs of stray text, the warning instead asks the reader to check the intended
URL. It still reports an escaped twin.
The check uses the Unicode advisories' replacement and invisible character
sets, the trailing character check and the two-sequence mojibake threshold
on the full value, including characters beyond the ten listed.

It fires only on a rule Bingbot or AdIdxBot applies, the two Bing
crawlers the package records (`bing_crawler_labels`), and its message
names those that apply it: a misspelled name or colon-less line one obeys, in a group it
selects (the selection `bing_rule_inert_unicode` uses for those), or an
exact name in a group either selects. A rule in a group only Yandex or
Googlebot takes, or before any User-agent line, gets no row. Neither does
a rule in a `*` group when the file also has a `bingbot` group (with or
without an `adidxbot` one): neither recorded crawler reads the `*` rule,
and the Bing tokens that might (msnbot, BingPreview) are not recorded, so
the row does not guess at them. A body the package's Bing parser refuses
(over its limit of 16,384 access rules, among others) has no crawler
selection, so none of its rules gets a row. Nor does a rule past the first
512,000 bytes, all that the matcher reads as Bing (#238).
`bing_rule_inert_unicode` has the same scope. It keeps the Yandex check's
value scope: a well-formed UTF-8 value led by `/` or `*`, without a NUL.
A rule that matches nothing for another reason (`Disallow: ж`, a NUL)
gets no row. A value that also holds a set member gets the inert-set row
only, since the rule is dropped either way. An escaped twin of the rule
in the same group does not silence the row.

The focused tests reproduce the sweep set and controls independently of
the local matcher's verdicts, check Allow and wildcard inference wording,
pin the canonical message, and compare text/raw input with a mocked fetched
body. Existing lexical tests retain invalid-UTF-8 coverage.
