# AI-reader validation rules (ROBO-frmysrfv)

Status: rule table for the maintainer's review, 2026-11-29. No validator code
changes with this file. One validator unit per rule the maintainer approves
follows it. Code claims were checked against origin/main 1ec2c57.

This table lists the Anthropic (`ClaudeBot`, `Claude-SearchBot`, `Claude-User`)
and OpenAI (`OAI-SearchBot`, `GPTBot`, `ChatGPT-User`) behaviors that a
`robots_validate_*()` row could report. For each one it gives the file shape,
what the crawler or fetcher was observed to do, the evidence tier and date,
and the proposed row.

## 1. Decisions this table follows

- **The split.** This docs unit comes first. Each validator change is a later
  unit, one per approved rule.
- **The API, option A.** A rule adds a sentence to an existing row when the
  group names the affected token. It adds no vendor codes and no `reader`
  argument. The checks key on reader names (`chatgpt`, `claude`), as
  `design/reader-token-model.md` §6 requires. Four rules have no existing row
  that fires on their file shape (§4, O1).
- **`supported_profiles$accepted_token` does not change.** It keeps the
  recorded tokens (reader-token-model §6). No rule here adds a token to it.
- **Evidence is cited by tracker id and by the published tiers.** A row cites
  the tier of a `robots_engine_contract_v1()$readers$behaviors` row (named
  below as `reader / behavior`), or the ClaudeBot note N2 that
  `reader_group_note_v1()` publishes, or a tracker id. It never cites a lab
  file path or a corpus host.
- **Evaluator results are claimed only where the reader models them.** The
  `claude` reader takes ClaudeBot as `assumed`: it applies Claude-User's
  parser, so it does not model ClaudeBot's three divergences (note N2). A row
  about those divergences says "observed on ClaudeBot's crawl" and claims no
  evaluator result.

## 2. Evidence tiers used here

- **observed**: a live probe recorded the behavior on that agent.
- **observed once**: one fetch in one burst, never repeated.
- **inferred**: derived from observations, not measured directly.
- **unmeasured**: no probe has tested it. Such a case gets no row (§5).

The watches that gated this ticket have closed. ClaudeBot's watch (AGEN-sutozgdb)
ended 2026-11-28, and nothing in it overturned a cell of the 2026-11-22 crawl.
ClaudeBot left Google's reading on rl51, rl53 and rl59, each time towards
allowing. The OpenAI watch (AGEN-vfguzdnf) ended 2026-11-28. GPTBot read every
cell as Google does. OAI-SearchBot's own crawl was inconclusive on all 93
cells.

## 3. The rule table

| # | File shape that triggers it | Agent | Observed behavior (tier, date, record) | Proposed row | Severity | Status |
| --- | --- | --- | --- | --- | --- | --- |
| R1 | A group names `ChatGPT-User` and does not also name `OAI-SearchBot` | ChatGPT-User | ChatGPT-User obeys only a group naming `OAI-SearchBot`, which also binds when the group names both tokens. A `ChatGPT-User` group (26/26), `*` (31/31) and a `GPTBot` group (5/5) never bound (observed, 2026-11-13 to 2026-11-16; `chatgpt / group_binding`, note N1; AGEN-anxylhbt) | No existing row fires (O1). Sentence: "ChatGPT does not obey a `User-agent: ChatGPT-User` group: its page fetches follow only a group naming `OAI-SearchBot`. To restrict them, name `OAI-SearchBot` in this group." | warning | proposed |
| R2 | The file restricts something under `*` (a `*` group with a non-empty Disallow), and no group names `OAI-SearchBot` | ChatGPT-User | ChatGPT-User ignores `*` even where Google would apply `*` to OAI-SearchBot. On own hosts, rl80 and rl1 (AGEN-anxylhbt). On news sites, 0 of 11 hosts refused where only `*` disallowed OAI-SearchBot, against 34 of 83 refused, plus 7 first contacts, where a group named it (NEWS-ibpwqzlk, outside this repository) (observed, 2026-11-13 to 2026-11-16 and 2026-11-29; `chatgpt / group_binding`). Re-probe: ROBO-kmhnnvuf; cell split: NEWS-jfdthkef | No existing row fires (O1). Sentence: "`User-agent: *` does not stop ChatGPT's page fetches (ChatGPT-User): they follow only a group naming `OAI-SearchBot`, and this file has none." It makes no claim about OAI-SearchBot's own crawl, which was inconclusive (AGEN-vfguzdnf) | info | proposed |
| R3 | A `Crawl-delay` line between stacked `User-agent` lines, with `ClaudeBot` named before it, where the lines after it carry the rules | ClaudeBot | ClaudeBot ended the group at the `Crawl-delay` line, as Bing does, so the rules after it did not reach it (observed on ClaudeBot's crawl, rl51, 2026-11-22; note N2; AGEN-sutozgdb) | `user_agent_joined_across_directive` + a sentence after its Bing/Yandex sentence: "ClaudeBot's own crawl also ended the group at line N, so ClaudeBot does not get these rules either (observed 2026-11-22)." Only when ClaudeBot is among the agents before the directive. A ClaudeBot line after it gets its own rules, so it gets no sentence | warning (the existing row's severity) | proposed |
| R4 | `User-agent: ClaudeBot/<version>`, such as `ClaudeBot/1.0` | ClaudeBot | One cell, rl53 (2026-11-22 crawl burst; AGEN-sutozgdb). The file served was `User-agent: ClaudeBot/1.0`, `Disallow: /t/`, `Disallow: /dc/`, then `User-agent: *`, `Disallow: /dc/`. Verified ClaudeBot read /robots.txt at 23:08:38.230Z and fetched /t/ 0.35 s later (200). It also fetched /ok/ and skipped /dc/. That fits a fallback to `*`, and does not fit stripping `/1.0`. Tier: observed once, not replicated | `user_agent_cut`. Today it is info, ending "how the named crawler's own parser reads it is unknown" | info now; see the framing below | needs the owner |
| R5 | `DisallowAITraining:` (or another `accepted_directive_prefix` key Google reads as Disallow) in a group naming `ClaudeBot` | ClaudeBot | ClaudeBot did not read `DisallowAITraining: /` as `Disallow: /`, and crawled the path (observed on ClaudeBot's crawl, rl59, 2026-11-22; note N2; AGEN-sutozgdb). There is no evidence that it understands training semantics (ticket comment of 2026-11-27) | `accepted_directive_prefix` + a sentence: "ClaudeBot's own crawl did not read `DisallowAITraining` as Disallow (observed 2026-11-22), so this line does not stop ClaudeBot." Only for that key under a ClaudeBot group. Under any other group the row is unchanged | warning (the existing row's severity; ticket comment of 2026-11-27) | proposed |
| R6 | A group names `ClaudeBot`, no group names `Claude-SearchBot`, and the file has no `*` group | Claude-SearchBot | Claude-SearchBot did not follow a `User-agent: ClaudeBot` group. It fetched 11 URLs that ClaudeBot skipped (verified rows on rl51 to rl60, 2026-11-23; AGEN-sutozgdb). It barely crawls (15 verified rows since 2026-10-25). Whether it obeys `*` or its own group is untested (reader-token-model §7) | No existing row fires (O1). Sentence: "Claude-SearchBot does not follow a `User-agent: ClaudeBot` group (observed 2026-11-23), and this file has no `Claude-SearchBot` or `*` group, so nothing here restricts it." This matches Google's reading, so it is a coverage note, not a parser divergence | info | proposed |
| R7 | The body is over 500,000 bytes | Claude-User (ClaudeBot unmeasured) | Claude's API and claude.ai refused every URL on the host, even with an allow-all file. 500,000 bytes was fetched and 500,001 refused (observed for 500,001 to 600,051 bytes of plain text, inferred beyond; 2026-11-12; `claude / body_limit`; AGEN-yrhoneml). The `claude` reader models it (ROBO-osdvlmma). Untested: through a cross-host redirect, an HTML body at the limit, and whether the count is taken before or after content decoding | No existing row fires (O1); `body_truncated` is about `max_bytes`, not this limit. Sentence: "This file is N bytes, over 500,000: Claude's API and claude.ai refuse every URL on a host whose robots.txt is over that size, an allow-all file too (observed for Claude-User, 2026-11-12). For ClaudeBot this is unmeasured." | info | proposed |
| R8 | A non-root rule ending in `/` (`Disallow: /private/`), a non-root `Allow: /dir/index.html` beside `Disallow: /`, or a rule with `/` in its query | Claude-User | Before matching, Claude-User strips a trailing `/` from a non-root path and encodes `/` in the query as `%2F` (observed, 2026-11-26; `claude / strip_trailing_slash`, `claude / encode_query_slash`). So `/private/` is checked as `/private`, which `Disallow: /private/` does not match. ChatGPT-User keeps both (`chatgpt / query_slash`, observed, one case). Found while mining (ticket comment of 2026-11-26), not in the list of decisions | none proposed; a sentence on a rule row would need a new trigger | not set | needs the owner |

### R4 framing (`ClaudeBot/<version>`)

The owner's rule of 2026-11-18 (ROBO-txnzyugl) makes `user_agent_cut` a
warning only when the cut makes a real crawler miss its group. A version
suffix on a token that is not a Google token stays info. rl53 (2026-11-22)
observed ClaudeBot not taking a `ClaudeBot/1.0` group as its own, which is
the case that rule escalates. But the evidence is one fetch in one burst, and
it was never repeated.

The lead recommends keeping `ClaudeBot/<version>` at info until a
replication probe confirms it. That probe should cover other version
suffixes, a lowercase variant, and a second host and date. If it confirms the
miss, the row becomes a warning for ClaudeBot only, as an application of the
2026-11-18 rule. Other suffixed tokens stay info until a crawler is shown to
miss its group. Until then, the info row could replace "unknown" with the
single observation, stated as observed once and not replicated. That wording
is part of the same decision. The row's wording belongs to ROBO-vcyuktrf in
this run, so the change is sequenced after it, or handed to it.

## 4. Open points for the maintainer

- **O1. Option A has no host row for R1, R2, R6 and R7.** On 1ec2c57,
  `robots_validate_text()` on `User-agent: ChatGPT-User` /
  `Disallow: /` gives no row at all, and so does `User-agent: ClaudeBot` /
  `Disallow: /`. A file of over 500,000 bytes gets no size row, because
  `body_truncated` fires only at `max_bytes` (524,288 by default in
  `robots_validate_url()`). These rules can be adopted only in one of two
  ways: as new codes, a narrow exception to option A, or as no row. Each
  rule's validator unit needs the code named.
  The R1 and R3 to R7 shapes were run through `robots_validate_text()` on 1ec2c57:
  R3 and R5 get their host rows, and R4 its info row.
- **O2. R7 on a cut body.** A body cut at `max_bytes` above 500,000 bytes is
  still over Claude's limit, so the info holds there. With `max_bytes` at or
  below 500,000 the true size is unknown, and the row should not fire. The
  dispatch addendum would skip the size row on every cut body. Choose one.
- **O3. R8** is a rule found while mining, outside the decided list. Adopt it
  (row and severity) or leave it to the evaluator's `claude` reader, which
  already models the steps.

## 5. Untested cases: no row

| Case | Agent | Why no row | Probe |
| --- | --- | --- | --- |
| A `Claude-SearchBot`-only, `ClaudeBot`-only or legacy-token-only group | Claude-User | untested; the reader labels these answers inferred | AGEN-olwbyctv; ROBO-wnctbqcu |
| A `Claude-User` group beside a stricter `*` | Claude-User | untested | AGEN-olwbyctv; ROBO-wnctbqcu |
| A ClaudeBot-only group where a `*` group exists | Claude-SearchBot | whether it obeys `*` is untested (reader-token-model §7) | none recorded |
| robots.txt 4xx, 5xx, 429, a timeout, a long redirect chain | both vendors | untested (`status_policy` unmeasured in both readers) | AGEN-euhyoelj |
| The 500,000-byte limit for ClaudeBot | ClaudeBot | measured on Claude-User only; R7 says so | none recorded |
| ChatGPT's body-size limit | ChatGPT-User | unmeasured (`chatgpt / body_limit`) | AGEN-rwvxvydy |
| OAI-SearchBot's own crawl | OAI-SearchBot | 93/93 cells inconclusive (AGEN-vfguzdnf) | none recorded |
| The first-fetch gate: ChatGPT-User's first fetch of a host goes through, triggers OAI-SearchBot's read, and the gate turns on some 2.5 to 6 minutes later (rl95, 2026-11-26, incidental) | ChatGPT-User | a property of timing, not of the file. R1 and R2 could mention it once it is measured | AGEN-hnmjzaco |
| Raw non-ASCII, raw space, dot segments and the other unmeasured URL cells | both | unmeasured (`readers$behaviors`) | AGEN-hdmtqpwx, AGEN-hsvkltop |

## 6. Where no rule is needed

- **GPTBot** read every cell as Google does, and obeys its own group, else `*`
  (AGEN-vfguzdnf, 2026-11-16 burst, watch closed 2026-11-28). The validator's
  Google reading already covers it.
- **Claude-User and ChatGPT-User's matcher** reproduced Google's robots.cc
  fingerprints (74/74 and 68/68 on the normalized URL, 2026-11-26;
  `claude / matcher`, `chatgpt / matcher`). The existing Google-parser rows
  hold for them. Only their URL steps (R8) and group binding (R1, R2) differ.
- **ClaudeBot on the 82 cells where parsers agree** obeyed robots.txt on all
  of them (2026-11-22; AGEN-sutozgdb).

## 7. Proof plan for the validator units

Each unit pins its rule on a minimal synthetic body with a negative control,
as the dispatch addendum lists them. It matches tokens case-insensitively
(RFC 9309 §2.2.1), so it also pins `chatgpt-user` and `claudebot`. Each pin is
proven by removing the rule's token match and seeing the test go red. Each
unit also covers these edge inputs: a NUL before the token, invalid UTF-8 in a
User-agent value, a cut body (O2), and a body of exactly 500,000 bytes (no
R7). The new group checks must stay linear in crawlers and groups
(test-validate-diagnostics-linear-dbvmxcfw.R).
