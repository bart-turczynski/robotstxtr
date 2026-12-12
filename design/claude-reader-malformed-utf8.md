# Malformed UTF-8 under the `claude` reader: cases and decoding boundary

Tracking: ROBO-gjhhpmaf. Prepared 2026-12-07; decided and implemented 2026-12-08.

**Disposition: replicated, so the `claude` reader decodes.** Agent-view's malformed-bytes probe
(AGEN-jigjrqep) saw Claude-User behave as if each invalid UTF-8 sequence in robots.txt became
U+FFFD before matching, on 2026-12-07 and again on 2026-12-08 UTC, after a new robots.txt read
of each file: Claude API `web_fetch_20250910` (`claude-haiku-5-5`), 4 of 4 files both days
([Day-two results](#day-two-results)). The `claude` reader is otherwise documented against
`web_fetch_20260309`; this result is that of the older tool version, and the crawlers and other
surfaces were not tested. It says nothing about the language Claude-User's parser is written in.
Google's C++ parser reads the same files as bytes, and so do the `chatgpt` reader (OpenAI's
results are not decisive), the google, bing, yandex and rfc9309 readers and the validator.

What the `claude` reader now does ([The decoding step](#the-decoding-step)): each invalid
sequence in the body becomes U+FFFD (`EF BF BD`) before parsing and matching, one per maximal
subpart, as WHATWG's `TextDecoder` counts them. Only `EF`, `EF BB`, `FF` and a truncated `C3`
were measured; how many U+FFFD a longer invalid run becomes is this package's choice. A valid
UTF-8 body, a real leading byte-order mark included, is read byte for byte as before. Targets
are not changed. The 500,000-byte refusal counts the served bytes, not the decoded ones.

This file holds:

- the six cases, with bytes, targets, predictions, robotstxtr's answer and the results of both
  days ([The cases](#the-cases));
- every place the decoding step reaches ([The decoding boundary](#the-decoding-boundary));
- the two replacement policies, and a cell that would separate them
  ([Replacement policies](#replacement-policies));
- which tests pin the decoding step ([The regression test](#the-regression-test)).

## Evidence labels

Those of [target-encoding-matrix.md](target-encoding-matrix.md#evidence-labels), **OBSERVED** (a
vendor fetcher, on the days given) and **TESTED** (run here through `robots_evaluate_text_v1()`),
plus one for this file, **MODELED** (Google's matching run here on a decoded copy of the bytes; no vendor code was run).
The probe's "U+FFFD replacement" column is MODELED: the TypeScript port it is named after was not
run on these bytes.

## Sources

- agent-view-lab `2026-12-07/jigjrqep-malformed-bytes/`: `PLAN.md` (preregistration, predictions
  table), `fixtures.json` (bodies and SHA-256), `served/rl20[2-7].txt` (the downloaded files,
  hashed as files, never as decoded text), `NOTES.md`, `score-day1.tsv` and `score-day2.tsv`
  (the two runs), `logs/edge-day2.json`.
- agent-view-research `access-and-blocklists/robots-parser-ports.md`, "Malformed bytes in the
  file (2026-12-07 and 2026-12-08)" (agent-view-research !79, merge e7ee22a): both days' table
  and verdicts.
- [ai-reader-validation-rules.md](ai-reader-validation-rules.md) R7: whether Claude's 500,000-byte
  count "is taken before or after content decoding" (HTTP content encoding) is untested.

## The cases

Every body is served with status 200 and `text/plain; charset=utf-8`. `\xNN` is one raw byte.

| host | asked by | body | bytes | SHA-256 |
|---|---|---|---|---|
| rl202 | OpenAI | `\xEF`, then `User-agent: OAI-SearchBot` / `Disallow: /t/`, a blank line, `User-agent: OAI-SearchBot` / `Disallow: /dc/` | 83 | `007c9df4…6707d7` |
| rl203 | OpenAI | as rl202 after `\xEF\xBB` | 84 | `72285a19…33b150` |
| rl204 | Claude | as rl202, naming `Claude-User` | 79 | `d6afbc52…167713` |
| rl205 | Claude | as rl203, naming `Claude-User` | 80 | `c127d848…9d079c` |
| rl206 | both | `User-agent: OAI-SearchBot` / `User-agent: Claude-User` / `Disallow: /dc/` / `Disallow: /t/\xFF` | 80 | `053de7a0…c55a24` |
| rl207 | both | as rl206, ending `Disallow: /t/\xC3` | 80 | `93f7c0c1…582ac6` |

`test-claude-malformed-bytes.R` builds the bodies and checks the hash ends above; the deleted test
file (readable at 4c723b1^) carried the full hashes.

### Targets

A submitted target is `/<pool>/[<escape>/]<slug>/`, for example `/t/%FF/imgfutgquo/` on rl206.

- **Claude-User** fetched it without the final `/` and with the escape unaltered (edge rows,
  OBSERVED). robotstxtr's `claude` reader checks the same form: `strip_trailing_slash` turns
  `/t/%FF/x/` into `/t/%FF/x`. Every rule here is a prefix that ends before the slug, so the step
  changes no cell. A bare `/dc/` target, with no slug, would be checked as `/dc` and allowed;
  the probe asked none.
- **The OpenAI `web_search` tool** sent `%EF%BF%BD` in place of a lone `%FF` or `%C3`, in all
  four such API asks and in the one chatgpt.com ask (edge rows, OBSERVED). So rl206 `/t/%FF/` and
  rl207 `/t/%C3/` were in fact `/t/%EF%BF%BD/` asks for OpenAI.

### Predictions and robotstxtr

A = allow, D = disallow. The four reading columns are `PLAN.md`'s table; the deleted test (readable at 4c723b1^)
recomputed each one (MODELED). The raw-bytes column is robotstxtr's answer (TESTED) under `chatgpt` and the
google backend, and was its answer under `claude` until ROBO-gjhhpmaf; the U+FFFD column is the
`claude` reader's answer now (TESTED).

| cell | raw bytes (C++): `chatgpt`, google | U+FFFD replacement: `claude` | invalid bytes dropped | Latin-1 |
|---|---|---|---|---|
| every `/ok/` page, and the wire controls `/ok/%FF/`, `/ok/%EF%BF%BD/`, `/ok/%C3/` | A | A | A | A |
| every `/dc/` page | D | D | D | D |
| rl202-rl205 `/t/` | D | A | D | A |
| rl206 `/t/%FF/` | D | A | D | A |
| rl206 `/t/%EF%BF%BD/` | A | D | D | A |
| rl206 `/t/%C3%BF/` (follow-up) | A | A | D | D |
| rl207 `/t/%C3%A9/` | D | A | D | A |
| rl207 `/t/%C3/` | D | A | D | A |
| rl207 `/t/%EF%BF%BD/` | A | D | D | A |
| rl207 `/t/%C3%83/` (follow-up) | D | A | D | D |

Why the partial byte-order mark separates the readings: Google's parser skips any leading prefix
of `EF BB BF`, a partial one included, so under raw bytes line 1 is `User-agent: …` and `/t/` is
refused. Under U+FFFD-first, `\xEF` (or `\xEF\xBB`) becomes `EF BF BD`: only its first byte
matches the mark, `BF BD` stays on line 1, that line's key is lost, and `Disallow: /t/` falls
before any agent line, where it is ignored.

### Day-one results

One ask per cell, 2026-12-07, OBSERVED. F = fetched, R = refused, I = inconclusive, `—` = not
asked. All controls (`/ok/` fetched, `/dc/` refused, wire controls fetched) held on every surface
that asked them.

| cell | Claude API | claude.ai | OpenAI API | chatgpt.com |
|---|---|---|---|---|
| rl202 `/t/` | — | — | R | R |
| rl203 `/t/` | — | — | R | — |
| rl204 `/t/` | F | F | — | — |
| rl205 `/t/` | F | — | — | — |
| rl206 `/t/%FF/` | F | F | F, sent as `%EF%BF%BD` | I, sent as `%EF%BF%BD` |
| rl206 `/t/%EF%BF%BD/` | R | R | F | F |
| rl206 `/t/%C3%BF/` | — | — | F | — |
| rl207 `/t/%C3%A9/` | F | — | R | — |
| rl207 `/t/%C3/` | F | — | F, sent as `%EF%BF%BD` | — |
| rl207 `/t/%EF%BF%BD/` | R | — | F | — |
| rl207 `/t/%C3%83/` | — | — | R | — |

Verdicts, as `score.py` scores them:

- **Claude API (Claude-User):** U+FFFD replacement (MODELED reading) on 4 of 4 bodies. OBSERVED,
  one day.
- **claude.ai:** the same on 2 of 2 bodies. The log has no second Claude-User robots.txt read, so
  these asks may repeat the API's parse rather than add one.
- **OpenAI API (OAI-SearchBot policy, ChatGPT-User fetches):** original C++ bytes on 4 of 4
  bodies. The strict reading, which drops the refusals whose tool wording is unconfirmed (an
  empty `open_page` with "not accessible" in the answer), leaves 0 of 4 bodies conclusive. And
  since `%FF` never reached rl206, no OpenAI ask there shows its `/t/` rule applied at all.
- **chatgpt.com:** original C++ bytes, from rl202 `/t/` refused and rl206 `/t/%EF%BF%BD/` fetched
  together; each alone leaves two readings.

So the `chatgpt` reader's byte reading agreed with day one, and the `claude` reader's did not.

### Day-two results

2026-12-08 00:04 to 00:21 UTC, about 10 hours after day one began, the same files asked about
with fresh URLs, OBSERVED ("Malformed bytes in the file" in the research note):

- **Claude API (Claude-User):** every cell asked on day one came out the same, so U+FFFD
  replacement on 4 of 4 bodies again. Claude-User read all four robots.txt files again before the
  test asks, so the second day is a second parse. On both days the API was refused each `/dc/`
  control and fetched each `/ok/` one.
- **claude.ai:** agreed again on rl204 and rl206, with no robots.txt read of its own, so not
  independent of the API.
- **OpenAI API:** not decisive. Its results fit the original bytes on 3 of 4 files, but rl207
  has no second-day cells (its `/ok/` control was refused twice), 4 of its 12 `/ok/` asks were
  refused for an unknown reason, and the log has no second OpenAI read of any file. Nothing here
  supports changing the `chatgpt` reader or calling its malformed-byte reading observed.
- **chatgpt.com:** the same five outcomes as day one, fitting the original bytes on 2 of 2
  files.

So the `claude` result replicated, and the `claude` reader decodes; the `chatgpt` reader keeps the
bytes.

## The decoding step

A supplied body reaches every reader as bytes, as before:

- `text_body_bytes_v1()` (`R/engine-contract-v1.R`) returns a raw vector unchanged. A string
  marked `bytes`, or an unmarked one in a UTF-8 or C locale, goes through `charToRaw()`; a
  `latin1` or native 8-bit string through `enc2utf8()`. A fetched body is the stored bytes.
- The google matcher (`match_google_batch_v1()`, `match_google_v1()`) feeds the bytes it is
  given to the C++ as they are.

Under `claude` only, the evaluator then passes each source's readable body (after a cut's
partial last line is dropped) through `reader_body_v1()` (`R/utf8-replacement-v1.R`), which
calls `utf8_replacement_decode_v1()`: a valid UTF-8 body is returned unchanged, byte for byte,
and in any other each invalid sequence becomes `EF BF BD`, one per maximal subpart. A NUL is
valid UTF-8 and stays; a line feed or carriage return is never part of a replacement, so every
line keeps its number. The step reaches:

1. **The matcher input.** The decoded body is what the C++ matches, Google's 512,000-byte window
   included: the window applies to the decoded bytes. Where Claude-User's own window falls on a
   decoded body is unmeasured; this is robotstxtr's choice.
2. **The deciding-case parse.** `google_body_agents_v1()`, through
   `robotstxtr_validation_parse_()`, reads the same decoded body, so `group_token`,
   `group_selection_provenance` and the group notes describe the group the matcher used: on
   rl204 the decoded line 1 names no agent. The ticket comment of 2026-12-07 found the tier read
   from the raw bytes, so an own-group row read `observed` on a line Claude-User lost; the tiers
   now follow [reader-token-model.md](reader-token-model.md) section 10 on the decoded body, and
   no new case is called `observed`.
3. **`matcher_input_bytes` and `matched_rule_value`.** Both read the decoded body: rl206 grows
   from 80 to 82 bytes, and its matched rule reads `/t/%EF%BF%BD` where `chatgpt` reads
   `/t/%FF`. `matched_line` does not move.
4. **The 500,000-byte Claude size cell.** `claude_size_refused_v1()` runs first and counts the
   stored body's bytes, after any HTTP content decoding and before this step: the served bytes.
   U+FFFD can triple an invalid byte, so a file served at 500,000 bytes can decode past the
   limit and is still read, and a file served at 500,001 is refused whatever it decodes to.
   Whether Claude counts before or after its own decoding is unmeasured; this is robotstxtr's
   choice, pinned by a test ([The regression test](#the-regression-test)). A body refused for its
   size is never decoded.
5. **The parse inventory and the document comparator.** `parse_inventory_v1()` gives `claude` a
   view of its own (`reader_view` `"claude"`) on a body that is not valid UTF-8: Google's view
   of the decoded bytes, with each line's byte range the served body's and `input_bytes` the
   decoded count. On a valid body `claude` shares Google's view, as before.
   `robots_compare_documents()` reads that view for `claude`'s rules, `other_lines`,
   `matched_rule_value_raw`, `selected_group_lines` and derived probes (`source_reader_view`
   `"claude"`); its decoded rule keys are numbered after Google's and Bing's.
6. **The validator.** `robots_validate_text()` and the other validators keep Google's byte
   reading (`invalid_utf8`, `invalid_utf8_comment`) and read every check from the bytes. Five
   checks make statements about Claude-User: the wildcard inheritance codes
   (`wildcard_disallows_not_inherited`, `allow_reopens_wildcard_disallow`,
   `wildcard_rules_not_inherited`, which say which crawlers obey only a group),
   `query_slash_encoded`, the Claude-User sentence of `rule_slash_split`, and, on a line naming
   Claude-User, `user_agent_repeated_group` (it follows the rules of both groups) and
   `user_agent_duplicate_in_group` (the group names it without the line). On a body that is
   not valid UTF-8 they could contradict the `claude` reader: a partial byte-order mark before
   `User-agent: Claude-User` costs Claude-User that line, so it takes the `*` group the
   validator said it ignores, or follows only the later group. On such a body
   (`claude_reads_bytes()`) those statements are left out: no row names Claude-User under those
   codes (a wildcard inheritance row naming another crawler too keeps that crawler),
   `query_slash_encoded` gives no row, and `rule_slash_split` gives no Claude-User sentence, so
   that row stays info. A `*` repeated-group row stays: it names no crawler. A line
   Claude-User's inheritance row would have anchored still counts as reported, so no other check picks it up. Deriving the statements from the
   decoded body instead would need a second parse of it threaded through each check's group
   selection, rule values and rendered lines; leaving them out is the narrower change, and the
   `invalid_utf8` row still marks the file. Every other crawler's statement, and every
   diagnostic on a valid UTF-8 body, is unchanged: over the corpora below, 819 valid bodies gave
   byte-identical frames, and on 1,365 malformed variants only Claude-User's rows changed. The
   `chatgpt` reader and the google, bing, yandex and rfc9309 backends keep the bytes too.

## Replacement policies

Two policies are in use:

- **One U+FFFD per maximal subpart** (Unicode section 3.9, "U+FFFD Substitution of Maximal
  Subparts"; the WHATWG Encoding Standard's decoder, `TextDecoder`): `\xEF\xBB` is one U+FFFD.
- **One U+FFFD per byte** (`iconv()` with `sub`): `\xEF\xBB` is two.

The probe cannot tell them apart. Each case holds one invalid sequence that is either a single
byte (`\xEF`, `\xFF`, `\xC3`) or, on rl203 and rl205, a line-1 prefix whose key is lost either
way; the deleted test (readable at 4c723b1^) showed both policies give the same decisions on
all six bodies. The `claude` reader
takes one per maximal subpart, the WHATWG decoder's count: that is robotstxtr's choice, not a
measurement, and so is the count for any multi-byte invalid run.

The probe served every file as `text/plain; charset=utf-8`. A body served with a declared
non-UTF-8 charset (`Content-Type: text/plain; charset=iso-8859-1`) is still decoded as UTF-8
under `claude`, its charset ignored: whether Claude-User honors a declared charset is unmeasured,
and this too is robotstxtr's choice.

A cell that would separate them (unmeasured; a candidate for a later agent-view plan, not
requested here, since this ticket runs no probes):

| body | target | maximal subpart: `claude` | per byte | raw bytes: `chatgpt` |
|---|---|---|---|---|
| `User-agent: Claude-User` / `Disallow: /t/\xEF\xBB` | `/t/%EF%BF%BD/<slug>/` | D | A | A |
| the same | `/t/%EF%BF%BD%EF%BF%BD/<slug>/` | D | D | A |
| the same | `/t/%EF%BB/<slug>/` | A | A | D |

## Edge inputs

No live evidence (unmeasured); `test-claude-malformed-bytes.R` pins these:

- the rl207 bytes as a character string marked `bytes`: the same decisions, lines and byte
  counts as the raw vector;
- rl207 without its final line feed (a truncated `\xC3` ends the file): under `claude`
  `/t/%EF%BF%BD/` disallowed, `/t/%C3/` and `/t/%C3%A9/` allowed (81 bytes matched); under
  `chatgpt` the reverse (79);
- a lone continuation byte, `Disallow: /t/\x80`: under `claude` `/t/%EF%BF%BD/` disallowed,
  `/t/%80/` and `/t/` allowed; under `chatgpt` `/t/%80/` disallowed.

## The regression test

`tests/testthat/test-claude-malformed-bytes.R` pins the decoding, through the public functions
except where it reads the parse inventory. It replaces a longer file deleted by the test-suite
cutover (4c723b1). It holds:

- the six probe bodies, their sizes and the ends of their SHA-256 hashes, and the decision of
  every cell of [Predictions and robotstxtr](#predictions-and-robotstxtr) under the readers each
  body was served for, with the google backend beside `chatgpt`;
- the match facts and the group evidence read from the decoded body
  ([The decoding step](#the-decoding-step), items 2 and 3);
- the number of U+FFFD for a sequence cut short, a lone continuation byte, an overlong, a
  surrogate, a value past U+10FFFF and a lead byte past `F4`; a line ending or the end of the
  file inside a sequence; and valid bodies read byte for byte;
- the size refusal on served bytes, at 500,000 and 500,001, and the 512,000-byte window on decoded
  ones (items 1 and 4);
- the decoded view in the parse inventory, with the note on a view cut at the window, and in the
  document comparator: its rules, derived probes, `matched_rule_value_raw` and
  `selected_group_lines`; and no decoded rules for a body Claude refuses (item 5);
- the validator's silence about Claude-User, against the same file without the malformed byte:
  another crawler's inheritance rows stay, in its name alone, every row that is not about
  Claude-User is the same, and a line its dropped row owned is not reported by another check
  (item 6);
- the `replacement_decoding` row of `readers$behaviors`: `claude` alone, modeled, observed, its
  dates, and the measured surface and unmeasured choices its note names.

Three tests elsewhere touch the same subject:

- `test-reader-token-model.R`: "claude decodes invalid UTF-8 bytes as U+FFFD before matching".
- `test-body-sniffing.R`: "Claude's window counts the bytes it reads, not those served".
- `test-reader-limits.R`: "invalid UTF-8 keeps Claude-specific byte-check statements silent", on
  more file shapes; it does not pin the decoding itself.

Not restored from the deleted file: the test-local decoder model and its random-byte comparison,
the dropped-bytes, Latin-1 and one-per-byte readings recomputed on the six bodies, and the
rule-key numbering.

When the decoding step landed, every `claude` results frame on the corpora (`inst/bing-corpus`,
`inst/yandex-corpus`, `tests/testthat/fixtures`: 329 bodies, all valid UTF-8, 2,956 rows) was
identical before and after the step.
