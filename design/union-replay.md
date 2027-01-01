# Versioned union replay, 2026-12-13

A record of three runs. No run here covers the libraries vendored since:
robotstxtbing 0.4.0 (2026-12-24, #86), 0.5.0 (2026-12-26, #127) and 0.6.0 (2027-01-01), and
robotstxtyandex 0.5.0 (2026-12-24, #93) and 0.6.0 (2026-12-31, #203).

Tracking: ROBO-tnbhhzvk, ROBO-tteivedo. Commands, files and column meanings:
[dev/union-replay/README.md](../dev/union-replay/README.md). Pins, digests and
figures: `dev/union-replay/results-8d9dcce/manifest.dcf`.

The union corpus pools the robots.txt fixtures that robotstxt-cpp-bing and
robotstxtyandex wrote to test one engine each, and asks all three robotstxtr
backends about all of them. It was run three times: on 2026-07-24 at robotstxtr
674471d, on 2026-12-12 at 77483be, after both strict backends were corrected,
and on 2026-12-13 at 8d9dcce, with robotstxtbing 0.3.0. This record says which
answers changed, why, and what the corpus does not test.

Every statement here is about three pinned libraries. None is evidence about a
crawler or a webmaster tester, and a replay result never becomes an
expectation.

## Pins

| | 2026-07-24 | 2026-12-12 | 2026-12-13 |
| --- | --- | --- | --- |
| robotstxtr | 674471d | 77483be | 8d9dcce |
| Google's matcher | 22b355ff | 22b355ff | 22b355ff |
| robotstxtbing | 0.1.0 (c82855d) | 0.2.0 (22ba1b6) | 0.3.0 (9d871d9) |
| robotstxtyandex | 0.2.0 (fdd60a7), profile yandex-0.1.0 | 0.4.0 (4cd80fe), profile yandex-0.2.0 | 0.4.0 (4cd80fe), profile yandex-0.2.0 |
| Cells | 1,722 | 3,569 | 3,569 |

The last two runs asked about the same cells. The corpus was built again for
8d9dcce, and its cells equal the ones robotstxt-cpp-bing committed
(BING-nnonuwkh), byte for byte. Each tier ran in two matching passes.

The runner names the commit it runs as a constant, which robotstxt-cpp-bing
0.3.0 still sets to 77483be. The run at 8d9dcce used the tag's files with the
five lines that name the commit changed. The README lists them.

The tests repeat the changed answers and the encoding table with the current
tree. While they pass, the result also describes that tree.

## What robotstxtbing 0.3.0 changed

Since 77483be 56 legs changed, all on Bing. No Google or Yandex answer changed.
`changes-since-77483be.tsv` lists them.

| Tier | Crawler | Allow to disallow | Disallow to allow |
| --- | --- | ---: | ---: |
| A | bingbot | 14 | 1 |
| A | adidxbot | 3 | 2 |
| B | bingbot | 30 | 6 |
| All | | 47 | 9 |

They have one cause. Since 0.3.0 the library obeys eleven misspelled field
names for `bingbot`, such as `Disalow` and `Useragent`, and three of them for
`adidxbot`, each in one exact spelling
([the list](robotstxtbing-v2-spec.md), section 9.2.4). It shows in two ways:

- 40 legs: a misspelled `Disallow` line is now the rule that decides.
- 16 legs: a `User agent` or `Useragent` line after a rule now opens a group of
  its own and takes the rules below it away from the group above. 9 of them lost
  a `Disallow`. The other 7 lost an `Allow` that had won.

On no changed leg does a misspelled `User-agent` line name the crawler itself.
The package's own tests cover that form.

With those names replaced by unknown ones, all 56 legs return to the old
decision and line. On every changed leg Bing's answer is now Google's, which
also reads these names. All 36 cells in Tier B were split before and still are,
because Yandex reads none of the names. So the number of splits is the same,
and only who stands alone changed: Yandex, where it was Google.

The eleven names rest on readings of Bing Webmaster Tools' tester, on at least
two dates for each crawler. 46 of the 56 legs come from the Bing project's own
fixtures for misspelled names, so their new answers confirm nothing further. 13
of those 46 come from `adidxbot-field-names-v1`, for which 0.3.0 holds no
tester reading. No accepted expectation covers the names and no crawler log
confirms them. The evidence for `User agent` on `adidxbot` is weaker: it rests
on an allow, and the tester names no line for an allow.

## Three figures that are not each other

These compare 674471d with 8d9dcce, as `changes.tsv` does.

- **Cells:** 1,722 old cells, all found in the new corpus. 110 of them have a
  changed decision on some leg that had one before: 67 in Tier B, 43 in Tier A.
- **Mechanisms:** those 110 cells come from 8 causes.
- **Publisher files:** not measured. The corpus holds test fixtures, so no
  count here says how often a cause occurs in published files.

## Matching: Tier B

Tier B rewrites the engine names in `User-agent` lines to `*`, so all legs
read the same group and only matching can differ.

| | Cells | In contract | Unanimous | Split |
| --- | ---: | ---: | ---: | ---: |
| 2026-07-24 | 648 | 643 | 584 | 59 |
| 2026-12-12 | 1,268 | 1,263 | 943 | 320 |
| 2026-12-13 | 1,268 | 1,263 | 943 | 320 |

The first rate cannot be compared with the others: the new corpus adds 620
cells, and 140 of its splits come from one sweep of Latin-1 letters. On the same
643 cells the splits went from 59 to 77: 51 stayed split, 8 became unanimous and
26 became split. Corrections made the libraries differ more, because each now follows its
own engine's tester more closely.

### What changed since 674471d, by cause

Counts are legs: a cell that changed on two legs counts twice.

| Cause | Leg | Tier B | Tier A | Source |
| --- | --- | ---: | ---: | --- |
| A line that is not `User-agent` ends a run of `User-agent` lines, blank and comment lines included | Yandex | 31 | 12 | ROBO-akmpmvht (Y5) |
| The target's escapes are normalized before matching, rules are not | Yandex | 15 | 10 | ROBO-polznjqh (Y7) |
| The target's raw non-ASCII bytes are escaped, so a raw rule matches nothing and an escaped one matches | Yandex | 8 | 8 | ROBO-spssfbdo (Y4) |
| A space or tab before the colon is padding | Yandex | 5 | 4 | ROBO-ofsrftdt (Y3) |
| A rule with a character of the measured inert set is ignored | Bing | 2 | 4 | ROBO-spssfbdo |
| A field name misspelled in one of eleven exact ways is obeyed | Bing | 6 | 2 | ROBO-tteivedo |
| Only the first 512,000 bytes are read, not 524,288 | Google | 0 | 1 | ROBO-phfbpfiy |
| robotstxtr removes literal dot segments from the URL | all in Tier B; Google and Yandex in Tier A | 6 | 4 | ROBO-bnvdmdjr |

The last row is preprocessing, not matching: with `url_normalization = "none"`
each of those legs returns to its old answer. For every other row `"none"`
gives the new answer, so the change is in the backend. No changed leg is left
unresolved, and no leg changed its rule or line under an unchanged decision.

A cause is an attribution. Each one is an adopted change with a source, and
the replay checks that the deciding rule or the target has the property the
change is about. It did not rebuild the old libraries with one change at a
time.

Two groups were expected and are confirmed:

- The five cells with a space or tab before a colon are now unanimous.
- The 23 cells that Bing alone allowed, with a non-rule line between two
  `User-agent` lines, are now disallowed by Google alone. Eight more, with a
  blank or comment line there, were unanimous and are now split.

## Group selection: Tier A

Tier A asks about the fixture as written, with the token it names. A
difference there mixes choosing a group with matching a rule, so Tier A has no
agreement rate.

At 674471d the Bing and Yandex backends returned no decision for a token of
another engine: 548 and 526 cells. Since 77483be they decide every token the
grammar admits, by its own group or else `*` (ROBO-bqfdoimn). All 1,074 are a
**contract change**. They are project behavior, not a correction, and say
nothing about how Bing or Yandex treats a foreign name.

Native questions are the cells whose token the backend has a profile for. Of
those, 45 legs changed, in the Tier A column above: 36 on Yandex, 6 on Bing and
3 on Google, which reads any token.

## Exclusions

- **13 cells with an unencoded `#`** (8 in Tier A, 5 in Tier B). The URL step
  drops the fragment before any library reads the target. They are listed by
  both ids in `exclusions.tsv` and are in no rate.
- **2 cells with a `Host:` line** (`ydx-sgb-host`). The frozen protocol leaves
  them out. Putting them back is a protocol change, which belongs to
  robotstxt-cpp-bing.
- **32 hostname-IDNA cases** in 8 observations. The host is what they test, and
  the legs share one origin.
- **36 served-file cases** in 12 observations: the byte-order mark, CR CR LF
  and lone CR files that the Yandex analyzer fetched from a test origin, with
  their controls. The builder's rule for hosts leaves these out too, although
  their host is not what they test. The union corpus therefore lacks Yandex's
  own served evidence for those three behaviors.

## Encoding, preprocessing and backend

The table made at 8d9dcce is the one made at 77483be, byte for byte.
`encoding.tsv` holds 21 synthetic bodies and their targets under `none`,
`rfc3986` and `whatwg` on the three backends: nine cells per target, or nine
failure rows. The stages stay apart:

| Stage | What the table shows |
| --- | --- |
| Preprocessing | `/open/../blocked/x` goes from allow to disallow and `/blocked/../open/x` from disallow to allow under `rfc3986` and `whatwg`, on every backend. The `%2e%2e` spellings and a backslash move under `whatwg` only. `/open/./x` changes as a target and keeps its decision. Plain paths do not change. |
| Extraction | Not exposed. `matcher_url` is the target before the backend reads it; no public column gives the bytes after that. |
| Matcher | With preprocessing off, `/r/caf%c3%a9` is disallowed by `/r/caf%C3%A9` on Yandex alone, which normalizes the target itself. External `none` does not turn that off. |
| Runner | A target with a byte that is not UTF-8 is refused when its string is marked as bytes, and evaluated when it is unmarked. The refusal is nine failure rows, never an allow. |

Each variant rule of a family was masked, and separately deleted, to see
whether it adds coverage. The outcomes are `adds coverage`, `no finding` and
`insufficient evidence` (the mask could not be shown neutral). They depend on
the mode and backend: in the family of `caf` plus an accented letter, the upper
escape adds coverage on Yandex in every mode.

A NUL is in two families on purpose. `ex_run()` removes NULs before it
evaluates, so `nul-removed` tests a body without one; `nul-raw` gives the
evaluator the raw bytes, and there Google's matcher ends the line at the NUL.

The private variant families of ROBO-tcraqyme were not available to this run.

The raw non-ASCII boundary is measured for Bing, not general: a rule with a
character from U+00A0 to U+00FF, or one of the few others in the measured set,
is inert there, and a Cyrillic rule still matches its raw target. On Yandex every raw non-ASCII rule is
inert. No statement about "non-ASCII rules" holds for all three.

## Google's index.htm fallback

The 28 index cases come from the retired Google fidelity fixtures, each with
the pristine reference's answer. Google's backend gives all 28 answers and
lines. Bing and Yandex differ from the reference on 13 cases each, the ones
that need the fallback.

## What the ticket's list reaches

Cells are from `coverage.tsv`; families are in `encoding.tsv`.

| Item | Tier A | Tier B | Splits | Synthetic |
| --- | ---: | ---: | ---: | --- |
| Bare CR | 6 | 6 | 0 | |
| CR LF | 6 | 6 | 0 | |
| Byte-order mark | 3 | 0 | not rated | `bom` |
| Partial byte-order mark | 0 | 0 | | `bom-partial-2`, `bom-partial-1` |
| Directive without a colon | 41 | 25 | 10 | |
| Space or tab before the colon | 52 | 41 | 0 | |
| Body over 512,000 bytes | 6 | 0 | not rated | |
| Line over Google's 16,663-byte buffer | 0 | 0 | | `long-line` |
| `Allow` of an index.htm path | 3 | 3 | 1 | 28 index cases |
| Slash in a rule's query | 14 | 14 | 0 | `query-slash`, index cases |
| Slash in the target's query | 3 | 3 | 0 | `query-slash`, index cases |
| Trailing star | 31 | 24 | 3 | `idx-priority-loses` (`*$`) |
| Field name outside the known set | 324 | 261 | 82 | |
| One agent in two lines | 346 | 308 | 33 | |
| Empty `User-agent` | 4 | 4 | 0 | |
| Group with no rule at the end of the body | 0 | 0 | | `empty-group` |
| Empty `Allow` or `Disallow` | 55 | 21 | 8 | |
| Raw non-ASCII rule | 637 | 321 | 154 | four families |
| Raw non-ASCII target | 567 | 284 | 154 | four families |
| Percent escape in the target | 128 | 82 | 24 | most families |
| Malformed escape in the target | 6 | 5 | 0 | `malformed-escape` |
| Dot segment in the target | 2 | 2 | 0 | `dot-segment` |
| NUL byte | 0 | 0 | | `nul-raw` |
| Invalid UTF-8 body or target | 0 | 0 | | three families |

A property is found in the bytes of the body or target, so one cell can be in
several rows, and a body with the property may be asked about a rule that does
not depend on it. A split in a row is not evidence that the property caused
it.

Not covered by any cell or family:

- How a real client, tester or crawler transports CR, a byte-order mark or a
  raw byte. The replay starts from bytes already received.
- Yandex's served-file observations, named under Exclusions.
- Any token outside the recorded profiles other than the ones the fixtures
  name.
