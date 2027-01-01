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
  `design/reader-token-model.md` §6 requires. Five rules have no existing row
  that fires on their file shape: R1, R2, R6 and R7 (§4, O1) and X1 (§3.1,
  O4).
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
| R1 | A group names `ChatGPT-User` and does not also name `OAI-SearchBot` | ChatGPT-User | ChatGPT-User obeys only a group naming `OAI-SearchBot`, which also binds when the group names both tokens. A `ChatGPT-User` group (26/26), `*` (49/49) and a `GPTBot` group (5/5) never bound (observed, 2026-11-13 to 2026-11-16 and 2026-12-02; `chatgpt / group_binding`, note N1; AGEN-anxylhbt, ROBO-kmhnnvuf) | No existing row fires (O1). Sentence: "ChatGPT does not obey a `User-agent: ChatGPT-User` group: its page fetches follow only a group naming `OAI-SearchBot`. To restrict them, name `OAI-SearchBot` in this group; its rules then also apply to OAI-SearchBot's search crawling, so with `Disallow: /` the site drops out of ChatGPT search. The same holds the other way: whatever a group naming `OAI-SearchBot` disallows, ChatGPT's page fetches are refused too, so robots.txt cannot give the two different rules." The last sentence was added by ROBO-rjxfsrlg (§3.1). It is observed in every file: where no group names `OAI-SearchBot` (§3.1, C6, C9) it states the observed binding (43/43), and beside a separate `OAI-SearchBot` group AGEN-ypakknxh observed on 2026-12-07 that the `ChatGPT-User` group neither adds nor lifts a block (rl130 to rl133: C2 and C5 were served, C4 and C7 were not, and the sentence holds for them under every reading the probe separated). On the strict reading, which drops the 8 API refusals of unconfirmed wording, each refused cell rests on one chat ask, which supports but does not decide it. Until then R1 labeled it inferred there (note N8, ROBO-aqtwemee); ROBO-ljqhrlgx dropped that variant | warning | implemented (ROBO-frmysrfv) |
| R2 | The file restricts something under `*` (a `*` group with a non-empty Disallow), and no group names `OAI-SearchBot` | ChatGPT-User | ChatGPT-User ignores `*` even where Google would apply `*` to OAI-SearchBot. On own hosts, rl80 and rl1 (AGEN-anxylhbt). On news sites, 0 of 11 hosts refused where only `*` disallowed OAI-SearchBot, against 34 of 83 refused, plus 7 first contacts, where a group named it (NEWS-ibpwqzlk, outside this repository) (observed, 2026-11-13 to 2026-11-16 and 2026-11-29; `chatgpt / group_binding`). Re-probe: ROBO-kmhnnvuf; cell split: NEWS-jfdthkef | No existing row fires (O1). Sentence: "`User-agent: *` does not stop ChatGPT's page fetches (ChatGPT-User): they follow only a group naming `OAI-SearchBot`, and this file has none." It makes no claim about OAI-SearchBot's own crawl, which was inconclusive (AGEN-vfguzdnf). Where the file names a crawler other than `ChatGPT-User`, `GPTBot`, `ChatGPT`, `OpenAI` and `OAI`, a sentence labels the row inferred; the last three joined on 2026-12-07 (AGEN-hpjulvuu, on the counted reading; ROBO-ljqhrlgx), so the validator and the `chatgpt` reader read the same tokens as measured | info | implemented (ROBO-frmysrfv) |
| R3 | A `Crawl-delay` line between stacked `User-agent` lines, with `ClaudeBot` named before it, where the lines after it carry the rules | ClaudeBot | ClaudeBot ended the group at the `Crawl-delay` line, as Bing does, so the rules after it did not reach it (observed on ClaudeBot's crawl, single burst, not replicated; rl51, 2026-11-22; note N2; AGEN-sutozgdb) | `user_agent_joined_across_directive` + a sentence after its Bing/Yandex sentence: "ClaudeBot's own crawl also ended the group at line N, so ClaudeBot does not get these rules either (observed 2026-11-22)." Only when ClaudeBot is among the agents before the directive. A ClaudeBot line after it gets its own rules, so it gets no sentence | warning (the existing row's severity) | proposed |
| R4 | `User-agent: ClaudeBot/<version>`, such as `ClaudeBot/1.0` | ClaudeBot | One cell, rl53 (2026-11-22 crawl burst; AGEN-sutozgdb). The file served was `User-agent: ClaudeBot/1.0`, `Disallow: /t/`, `Disallow: /dc/`, then `User-agent: *`, `Disallow: /dc/`. Verified ClaudeBot read /robots.txt at 23:08:38.230Z and fetched /t/ 0.35 s later (200). It also fetched /ok/ and skipped /dc/. That fits a fallback to `*`, and does not fit stripping `/1.0`. Tier: observed (single burst, not replicated). Replication probe: AGEN-uhwdtrsy | `user_agent_cut`. Today it is info, ending "how the named crawler's own parser reads it is unknown" | info now; see the framing below | implemented (ROBO-frmysrfv) |
| R5 | `DisallowAITraining:` in a group naming `ClaudeBot`. The other `accepted_directive_prefix` keys Google reads as Disallow are untested on ClaudeBot and get no sentence | ClaudeBot | rl59 served `User-agent: ClaudeBot`, `DisallowAITraining: /t/`, `Disallow: /dc/`. ClaudeBot did not read `DisallowAITraining: /t/` as `Disallow: /t/`, and crawled /t/ (observed on ClaudeBot's crawl, single burst, not replicated; rl59, 2026-11-22; note N2; AGEN-sutozgdb). There is no evidence that it understands training semantics (ticket comment of 2026-11-27) | `accepted_directive_prefix` + a sentence: "ClaudeBot's own crawl did not read `DisallowAITraining` as Disallow (observed 2026-11-22), so this line does not stop ClaudeBot." Only for that key under a ClaudeBot group. Under any other group the row is unchanged | warning (the existing row's severity; ticket comment of 2026-11-27) | proposed |
| R6 | A group names `ClaudeBot`, no group names `Claude-SearchBot`, and the file has no `*` group | Claude-SearchBot | Claude-SearchBot did not follow a `User-agent: ClaudeBot` group. It fetched 11 URLs that ClaudeBot skipped (verified rows on rl51 to rl60, 2026-11-23; AGEN-sutozgdb). It barely crawls (15 verified rows since 2026-10-25). Whether it obeys `*` or its own group is untested (reader-token-model §7) | No existing row fires (O1). Sentence: "Claude-SearchBot does not follow a `User-agent: ClaudeBot` group (observed 2026-11-23), so the `ClaudeBot` group does not restrict it. This file has no `Claude-SearchBot` or `*` group; whether Claude-SearchBot obeys any other group is untested." This matches Google's reading, so it is a coverage note, not a parser divergence | info | implemented (ROBO-frmysrfv) |
| R7 | The body is over 500,000 bytes | Claude-User (ClaudeBot unmeasured) | Claude's API and claude.ai refused every URL on the host, even with an allow-all file. 500,000 bytes was fetched and 500,001 refused (observed for 500,001 to 600,051 bytes of plain text, inferred beyond; 2026-11-12; `claude / body_limit`; AGEN-yrhoneml). The `claude` reader models it (ROBO-osdvlmma). Additional observations 2026-12-07: 500,001 decoded bytes as gzip, HTML and a same-site cross-host redirect, plus 1 and 5 MiB; intermediate sizes inferred; cross-site untested; encoded-only size refusal not modeled | No existing row fires (O1); `body_truncated` is about `max_bytes`, not this limit. Sentence: "This file is N bytes, over 500,000: Claude's API and claude.ai refuse every URL on a host whose robots.txt is over that size, an allow-all file too (observed for Claude-User, 2026-11-12). For ClaudeBot this is unmeasured." | info | proposed |
| R8 | A non-root rule ending in `/` (`Disallow: /private/`), a non-root `Allow: /dir/index.html` beside `Disallow: /`, or a rule with `/` in its query | Claude-User | Before matching, Claude-User strips a trailing `/` from a non-root path and encodes `/` in the query as `%2F` (observed, 2026-11-26; `claude / strip_trailing_slash`, `claude / encode_query_slash`). So `/private/` is checked as `/private`, which `Disallow: /private/` does not match. ChatGPT-User keeps `/` in the query (`chatgpt / query_slash`, observed, one case). Whether it keeps a trailing `/` is unmeasured (`chatgpt / trailing_slash`: kept, but measured only against an index.html Allow). Found while mining (ticket comment of 2026-11-26), not in the list of decisions | Trailing `/`: `rule_slash_split` (info) already fires on a non-root rule ending in `/`, such as `Disallow: /private/` under ClaudeBot, and is the option-A host row; a sentence would say Claude-User checks `/private/` as `/private`. Query `/`: `query_slash_encoded`, one row per file on the first `Disallow` whose query (the text after its first `?`) holds `/`, in a group that applies to Claude-User, with a count of the other such lines. The `Allow: /dir/index.html` shape has no host row today | trailing `/`: info, warning where a group names Claude-User; query `/`: warning (O3) | implemented: trailing `/` (ROBO-frmysrfv), query `/` as `query_slash_encoded` (ROBO-zhoqyxnx) |

### 3.1 ChatGPT-User and OAI-SearchBot, both directions (ROBO-rjxfsrlg)

R1 and R2 cover one direction: a group meant for ChatGPT-User that its page
fetches ignore. Under the `chatgpt` reader, ChatGPT-User is decided by the
group naming `OAI-SearchBot` and by no other group, so the other direction
matters as much: what a group naming `OAI-SearchBot` disallows, ChatGPT-User
is refused too. The table crosses `OAI-SearchBot` (blocks, allows, not named)
with `ChatGPT-User` (the same three), in separate groups or one group naming
both. C1, C6, C8 and C9 also give a variant with a `*` group, named in the
body column; the answer is the same for each variant. The answer column is
`robots_evaluate_text_v1(body, "https://example.com/p", reader = "chatgpt")`
on origin/main 87651b9, as `url_decision`, `group_token` and
`group_selection_provenance`. The bodies are the minimal ones named in the
second column, with the path `/p`. The row column lists every proposed row
whose file shape matches, R1 and R2 included; R1's shape has no `Disallow`
condition, so it fires on every cell with a group naming `ChatGPT-User` and
not `OAI-SearchBot`.

| Cell | OAI-SearchBot / ChatGPT-User (body) | ChatGPT-User's answer | Tier and record | Row |
| --- | --- | --- | --- | --- |
| C1 | blocks / not named (`User-agent: OAI-SearchBot`, `Disallow: /p`, with no other group, with `User-agent: *`, `Allow: /`, or with `User-agent: *`, `Disallow: /`) | refused; `OAI-SearchBot`; observed | observed: an `OAI-SearchBot` group binds, 43/43 (`chatgpt / group_binding`; AGEN-anxylhbt, ROBO-kmhnnvuf) | X1 (new, proposed): warning with the allowing `*` group, info with no other group or a `*` group refusing `/p` |
| C2 | blocks / allows, separate groups (`User-agent: OAI-SearchBot`, `Disallow: /p`; `User-agent: ChatGPT-User`, `Allow: /p`) | refused; `OAI-SearchBot`; observed (`inferred` until 2026-12-07) | observed: the `ChatGPT-User` group's `Allow` does not lift the block (rl133, API 3/3 and chat 1/1; AGEN-ypakknxh, 2026-12-07, ROBO-ljqhrlgx). On the strict reading, which drops the 8 API refusals of unconfirmed wording, the refusal rests on the one chat ask, which supports but does not decide it | R1, and X1 (O4); how the two read together is below |
| C3 | blocks / blocks, one group naming both | refused; `OAI-SearchBot`; observed | observed: a group naming both binds (`chatgpt / group_binding`) | none: consistent |
| C4 | blocks / blocks, separate groups | refused; `OAI-SearchBot`; observed (`inferred` until 2026-12-07) | this layout was not served. The deciding case was (rl130 to rl133, AGEN-ypakknxh), and the answer agrees under every reading the probe separated: only the `OAI-SearchBot` group's rules apply. The reader reports the deciding case's tier, `observed` (maintainer's option (a), ROBO-ljqhrlgx); ROBO-djfbrpkq, parked, would serve it | R1, as an info where both hold the same rules (§8, #267), else a warning. X1 does not fire: the `ChatGPT-User` group refuses `/p` too |
| C5 | allows / blocks, separate groups (`User-agent: OAI-SearchBot`, `Allow: /`; `User-agent: ChatGPT-User`, `Disallow: /p`) | allowed; `OAI-SearchBot`; observed (`inferred` until 2026-12-07) | observed: the `ChatGPT-User` group adds no block (rl132 `/u/`, and rl130 and rl131 `/u/` beside a refusing `OAI-SearchBot` group; AGEN-ypakknxh, 2026-12-07). These fetched cells stand on the strict reading too, which drops the 8 API refusals of unconfirmed wording; the refusals on rl130 and rl131 `/s/` then rest on one chat ask each, which supports but does not decide them | R1 |
| C6 | not named / blocks (`User-agent: ChatGPT-User`, `Disallow: /p`, with or without `User-agent: *`, `Disallow: /p`) | allowed; `NA`; observed | observed: a `ChatGPT-User` group (26/26) and `*` (49/49) never bind (`chatgpt / group_binding`) | R1; with the restricting `*` group, R2 too |
| C7 | allows / allows, separate groups | allowed; `OAI-SearchBot`; observed (`inferred` until 2026-12-07) | this layout was not served; as C4, the reader reports the observed deciding case (AGEN-ypakknxh; option (a), ROBO-ljqhrlgx; ROBO-djfbrpkq, parked) | R1, as an info: the answer matches the file's intent (§8, #267) |
| C8 | allows / not named (`User-agent: OAI-SearchBot`, `Allow: /`, with or without `User-agent: *`, `Disallow: /p`) | allowed; `OAI-SearchBot`; observed | observed (`chatgpt / group_binding`) | `agent_family_partial` only (§8). R2 does not fire, since a group names `OAI-SearchBot`, and X1 does not, since that group disallows nothing |
| C9 | not named / allows (`User-agent: ChatGPT-User`, `Allow: /`, with or without `User-agent: *`, `Disallow: /p`) | allowed; `NA`; observed | observed (`chatgpt / group_binding`) | R1 and `agent_family_partial` (§8); with the restricting `*` group, R2 too |
| C10 | not named / not named: only `*`, or no group at all | allowed; `NA`; observed | observed: `*` never binds (49/49). Beside a group naming another crawler (`User-agent: Googlebot`) the answer is inferred (note N8) | R2 when `*` restricts |
| C11 | allows / allows, one group naming both (`User-agent: OAI-SearchBot`, `User-agent: ChatGPT-User`, `Allow: /`) | allowed; `OAI-SearchBot`; observed | observed: a group naming both binds (`chatgpt / group_binding`) | none: consistent |

What the cells say about a publisher's intent:

- **Opt out of search, lose the user fetches (C1, C2).** A publisher who
  disallows paths to `OAI-SearchBot` to leave ChatGPT search also refuses
  ChatGPT-User those paths, the fetches a user asks ChatGPT to make. With a
  separate `ChatGPT-User` group that allows them (C2) the answer is the same,
  observed since 2026-12-07 (rl133): an `Allow` there is not read.
- **Restrict the user fetches alone (C5, C6).** A `ChatGPT-User` group does
  not bind, whether or not an `OAI-SearchBot` group sits beside it. R1 covers
  both shapes.
- **Search blocked and user fetches allowed, or the reverse**, cannot be
  written in robots.txt under this reading: ChatGPT-User reads the
  `OAI-SearchBot` group. That holds for the observed cells, the separate
  group cells C2 and C5 included since 2026-12-07 (AGEN-ypakknxh, in either
  group order); C4 and C7 were not served.
- **Both blocked, one token not named (C1, C6).** These are the inconsistent
  cells, not the consistent ones. In C1 the file names only `OAI-SearchBot`,
  and ChatGPT-User is refused with it (X1). In C6 the file names only
  `ChatGPT-User`, and ChatGPT-User is not refused (R1).
- **Both allowed, one token not named (C8, C9).** The answers are consistent
  for ChatGPT-User. In C9 the file leaves out `OAI-SearchBot`: under Google's
  reading its crawl falls to `*`, which is Google's reading for the token,
  not an observation, since OAI-SearchBot's own crawl was inconclusive on all
  93 cells (AGEN-vfguzdnf; §5). In C8 the file leaves out `ChatGPT-User`,
  which the reader decides by the `OAI-SearchBot` group (observed), not by
  `*`. Naming one token of a vendor and not its siblings is
  `agent_family_partial`'s shape (§8, ROBO-temlykwj), so there is no
  separate row.

Proposed row X1, for the owner (O4):

- **Shape.** A group names `OAI-SearchBot` and has a non-empty `Disallow`
  path that the groups naming `ChatGPT-User` do not also refuse. "Refuse" is
  a match, not string equality: the path is checked against the merged rules
  of the groups naming `ChatGPT-User` as Google matches them (longest match,
  `Allow` winning a tie); with no group naming `ChatGPT-User`, nothing
  refuses it. So X1 does not
  fire when the same group names `ChatGPT-User` (C3), nor when a separate
  `ChatGPT-User` group's rules refuse the path (C4), even with a different
  string: `Disallow: /` there refuses an `OAI-SearchBot` `Disallow: /private`.
- **Witness.** The first non-empty `Disallow` path of the `OAI-SearchBot`
  group that the groups naming `ChatGPT-User` do not refuse, by the same
  match. With `OAI-SearchBot` `Disallow: /a`, `Disallow: /b` beside
  `ChatGPT-User` `Disallow: /a`, the witness is `/b`. An empty `Disallow:` is
  never a witness.
- **Sentence.** "ChatGPT's page fetches (ChatGPT-User) follow only a group
  naming `OAI-SearchBot`, so `Disallow: <witness>` here also refuses the pages
  users ask ChatGPT to open." When the severity rule below gives a warning,
  it adds: "The `<ChatGPT-User or *>` group at line N allows it, and
  ChatGPT-User does not read that group." The sentence makes no claim about
  whether OpenAI complies with robots.txt, and none about OAI-SearchBot's own
  crawl.
- **Severity, proposed.** §8's principle: a crawler that gets access the
  webmaster tried to close is a warning, and so is a reader that refuses what
  the webmaster allowed; where a shape is common, the severity follows its
  measured frequency, so the validator does not flood a user. The rule: X1 is
  a warning when the group Google's reading would apply to ChatGPT-User (a
  group naming it, else `*`) exists and does not refuse the witness; it is
  info otherwise, that is when that group refuses the witness, or when the
  file has neither a group naming `ChatGPT-User` nor a `*` group. On C1
  without `*` (`User-agent: OAI-SearchBot`, `Disallow: /p` alone) no group
  allowed `/p` to ChatGPT-User, so X1 is info. The frequency half is not
  applied: X1's shape has not been counted on news-ai-access, so the owner
  may lower the warning once it is.
- **Beside R1 (C2).** On C2 both rows fire, on different lines: R1 on the
  `ChatGPT-User` group (the group is not obeyed), X1 on the `OAI-SearchBot`
  `Disallow` (the path is refused). They agree: R1 says the fetches follow
  the `OAI-SearchBot` group, X1 names the path that group refuses. X1's
  second sentence repeats R1's point about the `ChatGPT-User` group; whether
  X1 drops it when R1 fires on the same file is in O4.
- **Tier.** C1 rests on an observed cell, and since 2026-12-07 so does C2
  (rl133, AGEN-ypakknxh). Until then C2 rested on note N8's inference and
  waited for that probe.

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
  as a warning when the group Google's reading would apply to ChatGPT-User
  (a group naming it, else `*`) exists and does not refuse the witness, and
  info otherwise, including a file with neither group (C1 without `*`),
  pending a frequency count (§8) (C2's tier is settled: AGEN-ypakknxh
  observed it on 2026-12-07); the witness, proposed as the first
  non-empty `Disallow` path of the `OAI-SearchBot` group that the groups
  naming `ChatGPT-User` do not refuse, by matching; whether X1 drops its
  second sentence when R1 fires on the same file (C2); and R1's added
  sentence. R1's shape has no `Disallow` condition, so R1 fires on C4, C7
  and C9 too, where ChatGPT-User's answer matches what the `ChatGPT-User`
  group says (C4 refuses, C7 and C9 allow). Since #267 it is an info on C4
  and C7 where the groups hold the same rules (§8); C9 keeps the warning, as
  no group binds ChatGPT-User there. X1's unit
  waits for these decisions and for R1's and R2's units, so the sentences
  are written together.

## 5. Untested cases: no row

| Case | Agent | Why no row | Probe |
| --- | --- | --- | --- |
| A group naming only a token measured not to bind Claude-User in a file with no `*` group (`Claude-SearchBot`, `ClaudeBot`, `anthropic-ai`, `claude-web`, `Claude`, `Anthropic`, `Claude-`, `OAI-SearchBot`), beside a `*` group | Claude-User | untested: no file paired them (2026-12-07); the reader labels the row `inferred` | none recorded |
| A ClaudeBot-only group where a `*` group exists | Claude-SearchBot | whether it obeys `*` is untested (reader-token-model §7) | none recorded |
| Failure status, transport and redirect chain | both vendors | exact measured HTTP codes modeled; broad transport and over-budget cells remain gaps, not generalized from a 300 s hang or six redirects | AGEN-euhyoelj, 2026-12-07 |
| The 500,000-byte limit for ClaudeBot | ClaudeBot | measured on Claude-User only; R7 says so | none recorded |
| ChatGPT's body-size limit | ChatGPT-User | measured cut near 1 MiB; intentionally retains Google's 512,000-byte window | AGEN-rwvxvydy, AGEN-rseglbyq, 2026-11-29 |
| OAI-SearchBot's own crawl | OAI-SearchBot | 93/93 cells inconclusive (AGEN-vfguzdnf) | none recorded |
| The first-fetch gate: ChatGPT-User's first fetch of a host goes through and triggers OAI-SearchBot's read; the refusal starts between 5 and 67 s after that read on five API hosts, and one host (rl164) was still fetched at 240 s, so no fixed wait is safe. On the strict reading, which drops the API refusals of unconfirmed wording, the API onset has no upper bound; the fetch times stand. Chat mode, one host (rl168): under 344 s | ChatGPT-User | a property of timing, not of the file, with no single delay to state | measured: AGEN-hnmjzaco, 2026-12-07 (converters/openai.md, "The refusal starts some time after the read"; ROBO-ljqhrlgx) |
| Raw non-ASCII, raw space and dot segments | both API fetchers | observed byte escaping and inferred target dot resolution, not modeled; other URL classes remain unmeasured | AGEN-hdmtqpwx, AGEN-hsvkltop, 2026-11-29 |

## 6. Where no rule is needed

- **GPTBot** read every cell as Google does, and obeys its own group, else `*`
  (AGEN-vfguzdnf, 2026-11-16 burst, watch closed 2026-11-28). The validator's
  Google reading already covers it.
- **Claude-User and ChatGPT-User's matcher** reproduced Google's robots.cc
  fingerprints (74/74 and 68/68 on the normalized URL, 2026-11-26;
  `claude / matcher`, `chatgpt / matcher`). The existing Google-parser rows
  hold for them, with one exception: on 2026-12-07 and again on 2026-12-08
  UTC (Claude API `web_fetch_20250910`, 4 of 4 files both days; claude.ai
  agreed but is not independent; AGEN-jigjrqep) Claude-User behaved as if
  invalid UTF-8 in the file became U+FFFD before matching, unlike Google's
  C++, while ChatGPT-User's results fit the original bytes. The `claude`
  reader decodes so since ROBO-gjhhpmaf (`claude / replacement_decoding`);
  the validator's `invalid_utf8` rows keep describing Google's byte reading,
  as they always did, and claim nothing for Claude-User. On 2026-12-07
  neither fetcher
  forgave a typographic or invisible character in a block, as Google's
  parser predicts (AGEN-vrzmzusa), and the case of `%7B` did not matter to
  either in the rule or the URL (AGEN-bazlvbok); both readings are
  inconclusive for OpenAI's API on the strict reading. What differs:
  Claude-User's URL steps (R8) and its
  500,000-byte host refusal (R7), and ChatGPT-User's group binding (R1, R2).
  Claude-User binds like Google, its own group else `*`
  (`claude / group_selection`). On 2026-12-07 a group naming only
  `Claude-SearchBot`, `ClaudeBot`, `anthropic-ai`, `claude-web`
  (AGEN-olwbyctv), `Claude`, `Anthropic` or `Claude-` (AGEN-hpjulvuu) did
  not bind it, and its own group overrode a stricter `*` without merging
  (AGEN-olwbyctv); both cases left section 5 then (ROBO-gcurzngy).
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
  and the warning the owner decides. Further positive cases:
  `User-agent: OAI-SearchBot` / `Disallow: /private` alone (C1 without `*`)
  gives the row as info; the same with `User-agent: *` / `Disallow: /` gives
  it as info. Witness cases: `Disallow: /a`, `Disallow: /b` under
  `OAI-SearchBot` beside `User-agent: ChatGPT-User` / `Disallow: /a` names
  `/b`; an empty `Disallow:` before `Disallow: /private` names `/private`.
  Negative controls: no `OAI-SearchBot` group; an `OAI-SearchBot` group with
  only `Allow`; the same group also naming `ChatGPT-User` (C3); a separate
  `ChatGPT-User` group disallowing `/private` (C4), and one disallowing `/`
  beside `OAI-SearchBot` `Disallow: /private` (a match, not the same
  string). A separate `ChatGPT-User` group allowing it (C2) gives the row,
  observed since 2026-12-07 (AGEN-ypakknxh).

It matches tokens case-insensitively
(RFC 9309 §2.2.1), so it also pins `chatgpt-user`, `oai-searchbot` and `claudebot`. Each pin is
proven by removing the rule's token match and seeing the test go red. Each
unit also covers these edge inputs: a NUL before the token, invalid UTF-8 in a
User-agent value, a cut body (O2), and a body of exactly 500,000 bytes (no
R7). The new group checks must stay linear in crawlers and groups
(`test-validator-growth.R`).

## 8. Maintainer decisions, 2026-12-02

The principle: a crawler that gets access the webmaster tried to close is a
warning, and so is a reader that refuses what the webmaster allowed. Where a
shape is common, the severity follows its measured frequency, so the
validator does not flood a user. One exception: `allow_reopens_through_query`
is a warning by the maintainer's decision of 2026-12-02 (ROBO-vuippbam),
whatever its measured frequency.

- **O1: new codes.** R1, R2, R6 and R7 get narrow codes named for the shape
  of the risk, never for a vendor; the vendor is in the message, so new
  evidence adds rows to the evidence, not codes.
  - R1, `named_group_not_obeyed`: warning. Info since #267 where the groups
    naming `OAI-SearchBot` hold the same rules as those naming `ChatGPT-User`
    (C4, C7): by the principle above nothing goes wrong then, as no access is
    open that the file tries to close, and none refused that it allows. Where
    the `OAI-SearchBot` groups refuse more, the second half of the principle
    keeps the warning.
  - R2, `wildcard_group_not_obeyed`: warning when the `*` group has
    `Disallow: /`; info when `*` restricts only some paths. Since #235 it
    also names the other crawlers that never follow `*`, for `Disallow: /`.
  - R6, widened to `agent_family_partial`: info. A file names some of a
    vendor's tokens (training, search, user-triggered, or a control token
    such as `Google-Extended`) and not the others; the row lists each sibling
    it leaves out and that sibling's observed behavior, or "untested". This
    is the validator half of ROBO-temlykwj. Since #42 the families are those
    of the registry (design/ai-vendor-tokens.md); a name that is not current
    there is never one left out (#157), and
    a line names a crawler only when its whole value is the name, as in
    `robots_ai_crawlers_v1()`. Each name left out has its role, its
    status and its own evidence; evidence on one crawler is never put to
    another. The row says that it is no advice to add a name. Since ROBO-vawdllds the
    `Google-Extended` sibling's behavior also says that Gemini's user
    fetcher, GoogleAgent-URLContext, obeys a `Google-Extended` group, else
    `*` (the rule inferred from cases observed 2026-11-20, 2026-12-08 and
    2026-12-09, agent-view-research rendering/google.md). GoogleAgent-URLContext is on the registry
    since #157, but is never one left out: a
    group naming it was measured not to bind it, so asking a file that names
    Googlebot and Google-Extended to name it too would mislead.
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

## Malformed UTF-8: validator silence decision (2026-12-11)

The validator keeps its five byte-based Claude-User statements suppressed on
any invalid UTF-8 body, including a bad byte confined to a comment. A second
parse of the replacement-decoded body would need each check's line ownership,
work budget and group selection to follow that parse. Until that is designed,
these diagnostics make no Claude-User claim: wildcard inheritance, encoded
query slash, slash-split commentary, repeated named groups and duplicate named
agents. A repeated `*` group now explicitly excepts Claude-User too, because a
partial leading BOM can cost its first group line. This silence is deliberate;
use the `claude` reader to evaluate the replacement-decoded body's decisions.
