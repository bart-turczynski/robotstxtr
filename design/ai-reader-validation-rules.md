# AI-reader validation rules (ROBO-frmysrfv)

Status: rule table, reviewed by the maintainer on 2026-12-02; the decisions
in §8 replace the proposals above where they differ. No validator code
changes with this file. One validator unit per approved rule follows it. Code
claims were checked against origin/main 1ec2c57. §3.1, R1's amended sentence,
O4 and the X1 proof-plan line (ROBO-rjxfsrlg, 2026-12-03) were checked
against origin/main 87651b9 and are proposals the owner has not reviewed.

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
- **Sentences versus severities.** R3 and R5 add a sentence to a row that is
  already a warning, so they change no severity. R4 would raise a severity
  the owner set, so it waits for the owner even though its evidence is no
  weaker than R3's or R5's.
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

The tiers are the published set, `robots_engine_contract_v1()$readers$evidence_tiers`:

- **observed**: a live probe recorded the behavior on that agent.
- **inferred**: derived from observations, not measured directly.
- **unmeasured**: no probe has tested it. Such a case gets no row (§5).

A qualifier narrows a tier where the evidence is thin. "observed (single
burst, not replicated)" marks a cell seen in one fetch pattern during one
crawl burst and never repeated. That applies to all three ClaudeBot
divergences, R3 (rl51), R4 (rl53) and R5 (rl59): the 2026-11-22 crawl was one
burst, and ClaudeBot made no page fetch after 23:09:09Z that day
(AGEN-sutozgdb).

The watches that gated this ticket have closed. ClaudeBot's watch (AGEN-sutozgdb)
ended 2026-11-28, and nothing in it overturned a cell of the 2026-11-22 crawl.
ClaudeBot left Google's reading on rl51, rl53 and rl59, each time towards
allowing. The OpenAI watch (AGEN-vfguzdnf) ended 2026-11-28. GPTBot read every
cell as Google does. OAI-SearchBot's own crawl was inconclusive on all 93
cells.

## 3. The rule table

| # | File shape that triggers it | Agent | Observed behavior (tier, date, record) | Proposed row | Severity | Status |
| --- | --- | --- | --- | --- | --- | --- |
| R1 | A group names `ChatGPT-User` and does not also name `OAI-SearchBot` | ChatGPT-User | ChatGPT-User obeys only a group naming `OAI-SearchBot`, which also binds when the group names both tokens. A `ChatGPT-User` group (26/26), `*` (49/49) and a `GPTBot` group (5/5) never bound (observed, 2026-11-13 to 2026-11-16 and 2026-12-02; `chatgpt / group_binding`, note N1; AGEN-anxylhbt, ROBO-kmhnnvuf) | No existing row fires (O1). Sentence: "ChatGPT does not obey a `User-agent: ChatGPT-User` group: its page fetches follow only a group naming `OAI-SearchBot`. To restrict them, name `OAI-SearchBot` in this group; its rules then also apply to OAI-SearchBot's search crawling, so with `Disallow: /` the site drops out of ChatGPT search. The same holds the other way: whatever a group naming `OAI-SearchBot` disallows, ChatGPT's page fetches are refused too, so robots.txt cannot give the two different rules." The last sentence was added by ROBO-rjxfsrlg (§3.1). No probe covered a `ChatGPT-User` group beside a separate `OAI-SearchBot` group, so on that shape the answer is inferred (note N8, ROBO-aqtwemee; §3.1, cell C5) | warning | proposed; sentence amended, not reviewed |
| R2 | The file restricts something under `*` (a `*` group with a non-empty Disallow), and no group names `OAI-SearchBot` | ChatGPT-User | ChatGPT-User ignores `*` even where Google would apply `*` to OAI-SearchBot. On own hosts, rl80 and rl1 (AGEN-anxylhbt). On news sites, 0 of 11 hosts refused where only `*` disallowed OAI-SearchBot, against 34 of 83 refused, plus 7 first contacts, where a group named it (NEWS-ibpwqzlk, outside this repository) (observed, 2026-11-13 to 2026-11-16 and 2026-11-29; `chatgpt / group_binding`). Re-probe: ROBO-kmhnnvuf; cell split: NEWS-jfdthkef | No existing row fires (O1). Sentence: "`User-agent: *` does not stop ChatGPT's page fetches (ChatGPT-User): they follow only a group naming `OAI-SearchBot`, and this file has none." It makes no claim about OAI-SearchBot's own crawl, which was inconclusive (AGEN-vfguzdnf) | info | proposed |
| R3 | A `Crawl-delay` line between stacked `User-agent` lines, with `ClaudeBot` named before it, where the lines after it carry the rules | ClaudeBot | ClaudeBot ended the group at the `Crawl-delay` line, as Bing does, so the rules after it did not reach it (observed on ClaudeBot's crawl, single burst, not replicated; rl51, 2026-11-22; note N2; AGEN-sutozgdb) | `user_agent_joined_across_directive` + a sentence after its Bing/Yandex sentence: "ClaudeBot's own crawl also ended the group at line N, so ClaudeBot does not get these rules either (observed 2026-11-22)." Only when ClaudeBot is among the agents before the directive. A ClaudeBot line after it gets its own rules, so it gets no sentence | warning (the existing row's severity) | proposed |
| R4 | `User-agent: ClaudeBot/<version>`, such as `ClaudeBot/1.0` | ClaudeBot | One cell, rl53 (2026-11-22 crawl burst; AGEN-sutozgdb). The file served was `User-agent: ClaudeBot/1.0`, `Disallow: /t/`, `Disallow: /dc/`, then `User-agent: *`, `Disallow: /dc/`. Verified ClaudeBot read /robots.txt at 23:08:38.230Z and fetched /t/ 0.35 s later (200). It also fetched /ok/ and skipped /dc/. That fits a fallback to `*`, and does not fit stripping `/1.0`. Tier: observed (single burst, not replicated). Replication probe: AGEN-uhwdtrsy | `user_agent_cut`. Today it is info, ending "how the named crawler's own parser reads it is unknown" | info now; see the framing below | needs the owner |
| R5 | `DisallowAITraining:` in a group naming `ClaudeBot`. The other `accepted_directive_prefix` keys Google reads as Disallow are untested on ClaudeBot and get no sentence | ClaudeBot | rl59 served `User-agent: ClaudeBot`, `DisallowAITraining: /t/`, `Disallow: /dc/`. ClaudeBot did not read `DisallowAITraining: /t/` as `Disallow: /t/`, and crawled /t/ (observed on ClaudeBot's crawl, single burst, not replicated; rl59, 2026-11-22; note N2; AGEN-sutozgdb). There is no evidence that it understands training semantics (ticket comment of 2026-11-27) | `accepted_directive_prefix` + a sentence: "ClaudeBot's own crawl did not read `DisallowAITraining` as Disallow (observed 2026-11-22), so this line does not stop ClaudeBot." Only for that key under a ClaudeBot group. Under any other group the row is unchanged | warning (the existing row's severity; ticket comment of 2026-11-27) | proposed |
| R6 | A group names `ClaudeBot`, no group names `Claude-SearchBot`, and the file has no `*` group | Claude-SearchBot | Claude-SearchBot did not follow a `User-agent: ClaudeBot` group. It fetched 11 URLs that ClaudeBot skipped (verified rows on rl51 to rl60, 2026-11-23; AGEN-sutozgdb). It barely crawls (15 verified rows since 2026-10-25). Whether it obeys `*` or its own group is untested (reader-token-model §7) | No existing row fires (O1). Sentence: "Claude-SearchBot does not follow a `User-agent: ClaudeBot` group (observed 2026-11-23), so the `ClaudeBot` group does not restrict it. This file has no `Claude-SearchBot` or `*` group; whether Claude-SearchBot obeys any other group is untested." This matches Google's reading, so it is a coverage note, not a parser divergence | info | proposed |
| R7 | The body is over 500,000 bytes | Claude-User (ClaudeBot unmeasured) | Claude's API and claude.ai refused every URL on the host, even with an allow-all file. 500,000 bytes was fetched and 500,001 refused (observed for 500,001 to 600,051 bytes of plain text, inferred beyond; 2026-11-12; `claude / body_limit`; AGEN-yrhoneml). The `claude` reader models it (ROBO-osdvlmma). Untested: through a cross-host redirect, an HTML body at the limit, and whether the count is taken before or after content decoding | No existing row fires (O1); `body_truncated` is about `max_bytes`, not this limit. Sentence: "This file is N bytes, over 500,000: Claude's API and claude.ai refuse every URL on a host whose robots.txt is over that size, an allow-all file too (observed for Claude-User, 2026-11-12). For ClaudeBot this is unmeasured." | info | proposed |
| R8 | A non-root rule ending in `/` (`Disallow: /private/`), a non-root `Allow: /dir/index.html` beside `Disallow: /`, or a rule with `/` in its query | Claude-User | Before matching, Claude-User strips a trailing `/` from a non-root path and encodes `/` in the query as `%2F` (observed, 2026-11-26; `claude / strip_trailing_slash`, `claude / encode_query_slash`). So `/private/` is checked as `/private`, which `Disallow: /private/` does not match. ChatGPT-User keeps `/` in the query (`chatgpt / query_slash`, observed, one case). Whether it keeps a trailing `/` is unmeasured (`chatgpt / trailing_slash`: kept, but measured only against an index.html Allow). Found while mining (ticket comment of 2026-11-26), not in the list of decisions | Trailing `/`: `rule_slash_split` (info) already fires on a non-root rule ending in `/`, such as `Disallow: /private/` under ClaudeBot, and is the option-A host row; a sentence would say Claude-User checks `/private/` as `/private`. The `Allow: /dir/index.html` and query-`/` shapes have no host row today | not set | needs the owner |

### 3.1 ChatGPT-User and OAI-SearchBot, both directions (ROBO-rjxfsrlg)

R1 and R2 cover one direction: a group meant for ChatGPT-User that its page
fetches ignore. Under the `chatgpt` reader, ChatGPT-User is decided by the
group naming `OAI-SearchBot` and by no other group, so the other direction
matters as much: what a group naming `OAI-SearchBot` disallows, ChatGPT-User
is refused too. This table lists every combination. The answer column is
`robots_evaluate_text_v1(body, "https://example.com/p", reader = "chatgpt")`
on origin/main 87651b9, as `url_decision`, `group_token` and
`group_selection_provenance`. The bodies are the minimal ones named in the
second column, with the path `/p`.

| Cell | OAI-SearchBot / ChatGPT-User (body) | ChatGPT-User's answer | Tier and record | Row |
| --- | --- | --- | --- | --- |
| C1 | blocks / not named (`User-agent: OAI-SearchBot`, `Disallow: /p`, with or without `User-agent: *`, `Allow: /`) | refused; `OAI-SearchBot`; observed | observed: an `OAI-SearchBot` group binds, 43/43 (`chatgpt / group_binding`; AGEN-anxylhbt, ROBO-kmhnnvuf) | X1 (new, proposed) |
| C2 | blocks / allows, separate groups (`User-agent: OAI-SearchBot`, `Disallow: /p`; `User-agent: ChatGPT-User`, `Allow: /p`) | refused; `OAI-SearchBot`; inferred | inferred: no probe covered a separate `ChatGPT-User` group beside an `OAI-SearchBot` group (note N8, ROBO-aqtwemee). The `Allow` cells wait on AGEN-ypakknxh (inheritance versus activation) | X1, labeled inferred, or waits (O4) |
| C3 | blocks / blocks, one group naming both | refused; `OAI-SearchBot`; observed | observed: a group naming both binds (`chatgpt / group_binding`) | none: consistent |
| C4 | blocks / blocks, separate groups | refused; `OAI-SearchBot`; inferred | inferred (note N8, ROBO-aqtwemee) | none: consistent |
| C5 | allows / blocks, separate groups (`User-agent: OAI-SearchBot`, `Allow: /`; `User-agent: ChatGPT-User`, `Disallow: /p`) | allowed; `OAI-SearchBot`; inferred | inferred (note N8, ROBO-aqtwemee); AGEN-ypakknxh | R1: its shape, a group naming `ChatGPT-User` and not `OAI-SearchBot`, matches. Its unit labels this shape inferred |
| C6 | not named / blocks (`User-agent: ChatGPT-User`, `Disallow: /p`, with or without a `*` group disallowing it) | allowed; `NA`; observed | observed: a `ChatGPT-User` group (26/26) and `*` (49/49) never bind (`chatgpt / group_binding`) | R1 |
| C7 | allows / allows, separate groups | allowed; `OAI-SearchBot`; inferred | inferred (note N8) | none: consistent |
| C8 | allows / not named | allowed; `OAI-SearchBot`; observed | observed (`chatgpt / group_binding`) | none here; `agent_family_partial` (§8) |
| C9 | not named / allows | allowed; `NA`; observed | observed (`chatgpt / group_binding`) | none here; `agent_family_partial` (§8) |
| C10 | not named / not named: only `*`, or no group at all | allowed; `NA`; observed | observed: `*` never binds (49/49). Beside a group naming another crawler (`User-agent: Googlebot`) the answer is inferred (note N8) | R2 when `*` restricts |

What the cells say about a publisher's intent:

- **Opt out of search, lose the user fetches (C1, C2).** A publisher who
  disallows paths to `OAI-SearchBot` to leave ChatGPT search also refuses
  ChatGPT-User those paths, the fetches a user asks ChatGPT to make. With a
  separate `ChatGPT-User` group that allows them (C2) the answer is the same
  under the reader, but inferred: an `Allow` there is not read.
- **Restrict the user fetches alone (C5, C6).** A `ChatGPT-User` group does
  not bind, whether or not an `OAI-SearchBot` group sits beside it. R1 covers
  both shapes.
- **Search blocked and user fetches allowed, or the reverse**, cannot be
  written in robots.txt under this reading: ChatGPT-User reads the
  `OAI-SearchBot` group. That holds for the observed cells; for the separate
  group cells it holds as far as note N8's inference does.
- **Both blocked or both allowed, one token not named (C8, C9).** The answers
  are consistent for ChatGPT-User. Under Google's reading the token the file
  leaves out falls to `*` for OAI-SearchBot's crawl; that is Google's reading
  for the token, not an observation, since OAI-SearchBot's own crawl was
  inconclusive on all 93 cells (AGEN-vfguzdnf; §5). Naming one token of a
  vendor and not its siblings is `agent_family_partial`'s shape (§8,
  ROBO-temlykwj), so there is no separate row.

Proposed row X1, for the owner (O4):

- **Shape.** A group names `OAI-SearchBot` and disallows a path, and the file
  does not also disallow that path to ChatGPT-User by name: the group does not
  name `ChatGPT-User` (C3), and no separate `ChatGPT-User` group disallows the
  path (C4). The witness is the group's first `Disallow` path.
- **Sentence.** "ChatGPT's page fetches (ChatGPT-User) follow only a group
  naming `OAI-SearchBot`, so `Disallow: <witness>` here also refuses the pages
  users ask ChatGPT to open." When the file allows the witness to
  ChatGPT-User elsewhere, it adds: "The `<ChatGPT-User or *>` group at line N
  allows it, and ChatGPT-User does not read that group." The sentence makes no
  claim about whether OpenAI complies with robots.txt, and none about
  OAI-SearchBot's own crawl.
- **Severity, proposed.** By §8's principle, a reader that refuses what the
  webmaster allowed is a warning: warning where a `ChatGPT-User` or `*` group
  does not disallow the witness, info where no group allows it to
  ChatGPT-User otherwise.
- **Tier.** C1 rests on an observed cell. C2 rests on note N8's inference,
  so the row there carries the `inferred` label (ROBO-wnctbqcu's convention)
  or waits for AGEN-ypakknxh.

### R4 framing (`ClaudeBot/<version>`)

The owner's rule of 2026-11-18 (ROBO-txnzyugl) makes `user_agent_cut` a
warning only when a Google crawler picks up a group not meant for it, such as
`Googlebot Image` read as Googlebot (`user_agent_cut_effect()` computes
`warn <- google & !meant`). A version suffix on a token that is not a Google
token, such as `dotbot/1.0`, stays info, and the rule leaves out claims about
a named crawler's own parser. rl53 (2026-11-22) observed ClaudeBot not taking
a `ClaudeBot/1.0` group as its own. Making that a warning would extend the
rule to a named crawler's own parser: a new decision, the owner's call, not
an application of the 2026-11-18 rule. The evidence is also thin: one fetch in
one burst, observed once and not replicated.

The lead recommends keeping `ClaudeBot/<version>` at info until a
replication probe confirms it. That probe, agent-view AGEN-uhwdtrsy (filed
2026-11-29; its results will be posted on ROBO-frmysrfv), covers other
version suffixes, a lowercase variant, and a second host and date. If it
confirms the miss, the owner decides whether the row becomes a warning for
ClaudeBot only. Other suffixed tokens stay info. Until then, the info row
could replace "unknown" with the single observation, stated as observed once
and not replicated. That wording is part of the same decision. The row's wording belongs to ROBO-vcyuktrf in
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
  The R1 to R7 shapes were run through `robots_validate_text()` on 1ec2c57:
  R1, R2 (`User-agent: *` / `Disallow: /x`), R6 and R7 get no row; R3 and R5
  get their host rows, and R4 its info row.
- **O2. R7 on a cut body.** A body cut at `max_bytes` of 500,000 bytes or
  more is over Claude's limit, since a cut means more bytes existed than were
  kept; the `claude / body_limit` row models a cut at exactly 500,000 as over
  the limit too. So the info holds there. Only with `max_bytes` below 500,000
  is the true size unknown, and there the row should not fire. The
  alternative is to skip the size row on every cut body. Choose one.
- **O3. R8** is a rule found while mining, outside the decided list. Adopt it
  (row and severity) or leave it to the evaluator's `claude` reader, which
  already models the steps.
- **O4. X1, the reverse direction (§3.1, ROBO-rjxfsrlg).** No existing row
  fires on a group naming `OAI-SearchBot` that disallows a path, so X1 needs
  a code, as O1's rules did. To decide: the code, named for the shape of the
  risk (a candidate: `group_restricts_other_agent`); the severity, proposed
  as warning where a `ChatGPT-User` or `*` group does not disallow the
  witness and info otherwise; whether C2 fires now with the `inferred` label
  or waits for AGEN-ypakknxh; the witness, proposed as the group's first
  `Disallow` path; and R1's added sentence. X1's unit waits for these
  decisions and for R1's and R2's units, so the sentences are written
  together.

## 5. Untested cases: no row

| Case | Agent | Why no row | Probe |
| --- | --- | --- | --- |
| A `Claude-SearchBot`-only, `ClaudeBot`-only or legacy-token-only group | Claude-User | untested; the reader will label these answers inferred once ROBO-wnctbqcu lands (on 1ec2c57, `claude / group_selection` is `observed`) | AGEN-olwbyctv; ROBO-wnctbqcu |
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
  hold for them. What differs: Claude-User's URL steps (R8) and its
  500,000-byte host refusal (R7), and ChatGPT-User's group binding (R1, R2).
  Claude-User binds like Google, its own group else `*`
  (`claude / group_selection`).
- **ClaudeBot on the 82 cells where parsers agree** obeyed robots.txt on all
  of them (2026-11-22; AGEN-sutozgdb).

## 7. Proof plan for the validator units

Each unit pins its rule on a minimal synthetic body with a negative control:

- R1: `User-agent: ChatGPT-User` / `Disallow: /` gives the row;
  `User-agent: OAI-SearchBot` / `Disallow: /` gives none.
- R3: `User-agent: ClaudeBot`, `Crawl-delay: 5`, `User-agent: Other`,
  `Disallow: /x` gives the sentence; without the `Crawl-delay` there is none.
- R4: `User-agent: ClaudeBot/1.0` gives the row the owner decides;
  `User-agent: ClaudeBot` gives none.
- R5: `DisallowAITraining: /` under ClaudeBot gives the sentence; under
  Googlebot it does not.
- R6: a ClaudeBot-only Disallow with no `*` gives the info; with a
  `User-agent: Claude-SearchBot` group it does not.
- R7: 500,001 bytes gives the info; 500,000 bytes does not.
- X1: `User-agent: OAI-SearchBot` / `Disallow: /private` with
  `User-agent: *` / `Allow: /` gives the row, with `/private` as the witness
  and the warning the owner decides. Negative controls: no `OAI-SearchBot`
  group; an `OAI-SearchBot` group with only `Allow`; the same group also
  naming `ChatGPT-User` (C3); a separate `ChatGPT-User` group disallowing
  `/private` (C4). A separate `ChatGPT-User` group allowing it (C2) gives the
  row labeled inferred, or none, as O4 decides.

It matches tokens case-insensitively
(RFC 9309 §2.2.1), so it also pins `chatgpt-user`, `oai-searchbot` and `claudebot`. Each pin is
proven by removing the rule's token match and seeing the test go red. Each
unit also covers these edge inputs: a NUL before the token, invalid UTF-8 in a
User-agent value, a cut body (O2), and a body of exactly 500,000 bytes (no
R7). The new group checks must stay linear in crawlers and groups
(test-validate-diagnostics-linear-dbvmxcfw.R).

## 8. Maintainer decisions, 2026-12-02

The principle: a crawler that gets access the webmaster tried to close is a
warning, and so is a reader that refuses what the webmaster allowed. Where a
shape is common, the severity follows its measured frequency, so the
validator does not flood a user.

- **O1: new codes.** R1, R2, R6 and R7 get narrow codes named for the shape
  of the risk, never for a vendor; the vendor is in the message, so new
  evidence adds rows to the evidence, not codes.
  - R1, `named_group_not_obeyed`: warning.
  - R2, `wildcard_group_not_obeyed`: warning when the `*` group has
    `Disallow: /`; info when `*` restricts only some paths.
  - R6, widened to `agent_family_partial`: info. A file names some of a
    vendor's tokens (training, search, user-triggered, or a control token
    such as `Google-Extended`) and not the others; the row lists each sibling
    it leaves out and that sibling's observed behavior, or "untested". This
    is the validator half of ROBO-temlykwj.
  - R7, `body_over_reader_limit`: warning, not info.
- **R4: warning** for a versioned ClaudeBot value (`ClaudeBot/1.0`,
  `ClaudeBot/2`, `claudebot/1.0`), now, on rl53 and AGEN-uhwdtrsy's first
  crawl date, with RFC 9309's product-token grammar behind it; the second
  date still runs. A cut value for a crawler with no evidence stays info, and
  its message adds that RFC 9309 readers ignore the line.
- **O2: R7 on a cut body.** A cut at 500,000 bytes or more fires the R7
  warning. A cut below 500,000 gives an info saying the size relative to the
  limit is unknown. The R7 unit waits for AGEN-olornzgu (gzip, very large,
  HTML and redirected bodies), and its tests add the 500,000 / 500,001
  boundary and a cut below 500,000 over the wire.
- **O3: R8 adopted.** Severities come from a scan of news-ai-access's latest
  crawl (9,671 bodies; aggregate counts only): a non-root `Disallow` ending
  in `/` in a group that applies to Claude-User occurs in 54% of files,
  almost all through `*`, and exposes only each directory's own page. So a
  trailing `/` through `*` is info, a sentence on `rule_slash_split`; a
  trailing `/` in a group naming Claude-User is a warning; a `/` in a
  `Disallow` query (1.4% of files) is a warning. The Claude sentence is
  reported once per file, on the first matching line, with a count of the
  other lines read the same way.
- **R3 and R5** keep the sentences proposed in §3, worded as observed once
  on ClaudeBot's crawl of 2026-11-22. Their validator units wait for
  AGEN-uqzepqwg, which identifies the parsers behind ClaudeBot,
  Claude-SearchBot, GPTBot and OAI-SearchBot. R5's sentence goes into the
  same message as ROBO-xekipkgh's active-or-dormant wording, so the two
  units are sequenced, not written in parallel.
