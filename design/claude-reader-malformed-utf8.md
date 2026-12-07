# Malformed UTF-8 under the `claude` reader: cases and decoding boundary

Tracking: ROBO-gjhhpmaf. Date: 2026-12-07. Status: preparation only. Nothing here changes an
evaluator answer, a reader or a backend.

Day one of agent-view's malformed-bytes probe (AGEN-jigjrqep, 2026-12-07) saw Claude-User behave
as if each invalid UTF-8 sequence in robots.txt became U+FFFD before matching. Google's C++
parser, and so every robotstxtr reader today, reads the same file as bytes. One day is not a
replication. The disposition (a `claude` decoding step, or the current behavior kept and the
result recorded as inconclusive) waits on day two of that probe, 2026-12-08 UTC or later, under
its own approval. This file holds what that decision needs and decides none of it:

- the six cases, with bytes, targets, predictions, robotstxtr's answer today and the day-one
  results ([The cases](#the-cases));
- every place a decoding step would have to reach ([The decoding boundary](#the-decoding-boundary));
- the two replacement policies, and a cell that would separate them
  ([Replacement policies](#replacement-policies));
- what `tests/testthat/test-claude-malformed-utf8.R` pins, and which of its pins a decoding step
  would flip ([The regression test](#the-regression-test)).

## Evidence labels

Those of [target-encoding-matrix.md](target-encoding-matrix.md#evidence-labels), **OBSERVED** (a
vendor fetcher, here on one day) and **TESTED** (run here through `robots_evaluate_text_v1()`),
plus one for this file, **MODELED** (Google's matching run here on a decoded copy of the bytes; no vendor code was run).
The probe's "U+FFFD replacement" column is MODELED: the TypeScript port it is named after was not
run on these bytes.

## Sources

- agent-view-lab `2026-12-07/jigjrqep-malformed-bytes/`: `PLAN.md` (preregistration, predictions
  table), `fixtures.json` (bodies and SHA-256), `served/rl20[2-7].txt` (the downloaded files,
  hashed as files, never as decoded text), `NOTES.md` and `score-day1.tsv` (the day-one run).
- agent-view-research `robots-parser-ports.md`, "Malformed bytes in the file": the C++ parser and
  the port differ on these cases because the port decodes first.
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

The test file inlines the bodies and carries the full hashes.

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

### Predictions and robotstxtr today

A = allow, D = disallow. The four reading columns are `PLAN.md`'s table; the test recomputes each
one (MODELED) and the raw-bytes column is robotstxtr's answer today (TESTED) under `claude`,
`chatgpt` and the google backend alike.

| cell | raw bytes (C++), robotstxtr today | U+FFFD replacement | invalid bytes dropped | Latin-1 |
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

So the `chatgpt` reader's byte reading agrees with day one, and the `claude` reader's does not.
That difference is what day two has to replicate before ROBO-gjhhpmaf changes `claude`.

## The decoding boundary

Today a supplied body reaches every reader as bytes:

- `text_body_bytes_v1()` (`R/engine-contract-v1.R`) returns a raw vector unchanged. A string
  marked `bytes`, or an unmarked one in a UTF-8 or C locale, goes through `charToRaw()`; a
  `latin1` or native 8-bit string through `enc2utf8()`. A fetched body is the stored bytes.
- The google matcher (`match_google_batch_v1()`, `match_google_v1()`) feeds those bytes to the
  C++ as they are.
- The `claude` reader adds URL steps (`agent_preset_url_steps_v1()`), the policy table and
  `claude_size_refused_v1()`. Nothing in it decodes the body.

A `claude` decoding step would have to reach all of these, and only under `claude`:

1. **The matcher input.** The decoded body is what the C++ matches.
2. **The deciding-case parse.** `google_body_agents_v1()`, through
   `robotstxtr_validation_parse_()`, decides `group_token`, `group_selection_provenance` and the
   group notes. It must read the decoded body too, or the tiers would describe a group the
   matcher no longer sees: on rl204 the decoded line 1 names no agent.
3. **`matcher_input_bytes`, `matched_rule_value` and any byte count or offset.** Decoding grows
   the body by two bytes for each `\xFF` (rl206: 80 to 82), and `matched_rule_value` would read
   `/t/%EF%BF%BD` where it reads `/t/%FF` today. `matched_line` does not move, since no decoding
   adds or removes a line feed.
4. **The 500,000-byte Claude size cell.** `claude_size_refused_v1()` counts the stored body's
   bytes, after any HTTP content decoding and before any charset decoding. U+FFFD can triple an
   invalid byte, so a body under the limit could be over it once decoded. Whether Claude counts
   before or after charset decoding is unmeasured: the step must choose one and record it so.
5. **The validator.** `robots_validate()` keeps Google's byte reading (`invalid_utf8`,
   `invalid_utf8_comment`); the `chatgpt` reader and the google, bing, yandex and rfc9309
   backends keep it too. A `claude` row in the validator that explains a decision would have to
   say that Claude-User reads the decoded file.

## Replacement policies

Two policies are in use, and neither is chosen here.

- **One U+FFFD per maximal subpart** (Unicode section 3.9, "U+FFFD Substitution of Maximal
  Subparts"; the WHATWG Encoding Standard's decoder, `TextDecoder`): `\xEF\xBB` is one U+FFFD.
- **One U+FFFD per byte** (`iconv()` with `sub`): `\xEF\xBB` is two.

Day one cannot tell them apart. Each case holds one invalid sequence that is either a single byte
(`\xEF`, `\xFF`, `\xC3`) or, on rl203 and rl205, a line-1 prefix whose key is lost either way;
the test shows both policies give the same decisions on all six bodies.

A cell that would separate them (TESTED on the model only; a candidate for agent-view's day-two
or a later plan, not requested here, since this ticket runs no probes):

| body | target | maximal subpart | per byte | raw bytes (today) |
|---|---|---|---|---|
| `User-agent: Claude-User` / `Disallow: /t/\xEF\xBB` | `/t/%EF%BF%BD/<slug>/` | D | A | A |
| the same | `/t/%EF%BF%BD%EF%BF%BD/<slug>/` | D | D | A |
| the same | `/t/%EF%BB/<slug>/` | A | A | D |

## Edge inputs

Pinned at today's output in the test, with no live evidence (unmeasured):

- the rl207 bytes as a character string marked `bytes`: the same decisions, lines and byte
  counts as the raw vector;
- rl207 without its final line feed (a truncated `\xC3` ends the file): `/t/%C3/` and
  `/t/%C3%A9/` disallowed, `/t/%EF%BF%BD/` allowed;
- a lone continuation byte, `Disallow: /t/\x80`: `/t/%80/` disallowed, `/t/%EF%BF%BD/` and
  `/t/` allowed.

## The regression test

`tests/testthat/test-claude-malformed-utf8.R` holds:

- **Provenance:** each inlined body, written to a file, has the served file's SHA-256 and size.
- **Today's reading:** every cell above, under `claude`, `chatgpt` and the google backend with
  each token the body names, is the raw-bytes column, with `matcher_status` `evaluated` and
  `matcher_input_bytes` the body's length; plus the matched line and value for the partial-mark
  and high-byte rules, and the deciding group on the partial-mark bodies.
- **The model:** a test-local decoder reproduces the other three columns through the google
  backend, so the fixtures are shown to separate the readings; both replacement policies agree on
  day one's bodies and differ on the separating cell.
- **Valid UTF-8 controls:** a full byte-order mark, `\xC3\xA9` and `\xC3\xBF` in place of the
  malformed byte. The decoder model leaves them byte-identical, and their decisions must survive
  any later decoding step unchanged.

A `claude` decoding step, if day two supports one, may turn any `claude` assertion on a malformed
body red on purpose: decisions, `matcher_input_bytes`, matched line and value, deciding group,
the edge-input pins and today's side of the separating cell. The `chatgpt` and google rows and
the valid controls stay as they are.
