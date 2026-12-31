# The reader × token model (ROBO-bqfdoimn)

Status: specification, 2026-11-28, revised the same day after review 1.
Units U2 (the R core) and U4 (the bing and yandex wiring) implement from it,
and the sibling issues BING-qbleilcu (robotstxt-cpp-bing) and YDX-vmsxfcsc
(robotstxtyandex) cite it. It settles the open decisions of ROBO-bqfdoimn as
the maintainer answered them on 2026-11-28 (decisions A, B and C on the
ticket). Code claims were checked against origin/main 6e6cbb7, which includes
ROBO-wjgpdpcv (MR !218). Agent-view evidence was read at agent-view-research
origin/main df6d72f.

MUST, MUST NOT and SHOULD carry their RFC 2119 meaning, as in
`design/engine-contract-v1.md`.

## Why

Today the parser that reads a file and the token that picks its group are
bound together, and each backend binds them differently:

- the google backend takes any RFC 9309 identifier
  (`product_token_valid_v1()`) and, under the google ruleset, applies
  Google's crawler table (`google_crawler_tokens_v1()`,
  `google_crawler_layered_v1()`);
- the bing backend accepts only `bingbot` and `adidxbot`
  (`bing_supported_profiles_v1()`; vendored `is_supported_profile_token()`),
  and the yandex backend only `Yandex` and `YandexAdditionalBot`
  (`yandex_supported_profiles_v1()`; vendored `ParseCrawlerProfile()`).
  Every other token is a non-decision;
- the presets `chatgpt_user` and `claude_user` (`agent_presets_v1()`) fix
  the token, the group binding, the ruleset and the backend at once.

So "the Bing parser, read for RandomBot" cannot be asked, and the
ChatGPT-User to OAI-SearchBot redirect is visible only as `group_token`
reading `"OAI-SearchBot"`, with no note, tier or source. The cross-reader
matrix (ROBO-zlvazldq) and the longitudinal work need one stable question:
what does reader X say for token Y.

## 1. Readers

A **reader** names a parser together with its policy cells: the status
cells, the size cell and the URL steps. There are seven: `gemini` joined
the six on 2026-12-09 (ROBO-vawdllds), in the unreleased revision
`2026-12-07.1`.

| Reader | `robots_policy_ruleset` | `matcher_backend` | URL steps | Status and size cells | Matcher |
| --- | --- | --- | --- | --- | --- |
| `google` | `google` | `google` | `url_normalization` as given (default `rfc3986`) | the google ruleset (`engine_policy_revisions_v1()["google"]`), 512,000-byte window | `match_google_batch_v1()` |
| `bing` | `bing` | `bing` | `url_normalization` as given | the bing ruleset (`bing-robots-policy-2026-12-31`), the matcher's 512,000-byte window | `match_bing_v1()` |
| `yandex` | `yandex` | `yandex` | `url_normalization` as given | the yandex ruleset (`yandex-robots-policy-2026-11-28`) | `match_yandex_v1()` |
| `rfc9309` | `rfc9309` | `rfc9309` | `url_normalization` as given | the rfc9309 ruleset; the matcher's 512,000-byte window | `match_rfc9309_v1()` |
| `chatgpt` | `google` | `google` | fixed: `agent_preset_url_steps_v1()`'s ChatGPT steps | `agent_preset_policy_table_v1()`; Google's 512,000-byte window, labeled as Google's | `match_google_batch_v1()` |
| `claude` | `google` | `google` | fixed: `agent_preset_url_steps_v1()`'s Claude steps | `agent_preset_policy_table_v1()`; the whole-host refusal over 500,000 bytes (`claude_size_refused_v1()`) | `match_google_batch_v1()` |
| `gemini` | `google` | `google` | fixed: none (`character()`), the URL as given; its handling is unmeasured | `agent_preset_policy_table_v1()`; Google's 512,000-byte window, labeled as Google's | `match_google_batch_v1()` |

`chatgpt` and `claude` are today's presets renamed: `chatgpt_user` becomes
`chatgpt` and `claude_user` becomes `claude`. For their measured tokens,
ChatGPT-User and Claude-User, their behavior does not change.

**rfc9309 has a matcher since 2026-12-04** (ROBO-tcgppljp; its
specification is [rfc9309-matcher.md](rfc9309-matcher.md)).
`engine_matcher_registry_v1()` registers `match_rfc9309_v1()`, and every
row that reaches the matcher is `evaluated`, `allow` or `disallow`, with
`rfc9309_basis` saying how firmly the RFC settles it. Until then it was
`capability_unavailable`, with no callable. A row whose policy cell decides
before the matcher does not reach it: under the rfc9309 ruleset a 4xx, a
429 or a redirect over budget is `allow_all`, so that row is
`matcher_status = "not_needed"`, `url_decision = "allow"`, with no basis.
Any token passing the grammar screen selects its groups as RFC 9309
section 2.2.1 says (2.3). An rfc9309 row MUST NOT be routed to another
matcher.

## 2. Tokens and group selection

### 2.1 Any token, screened

Every reader MUST accept any product token that passes the RFC 9309
identifier screen (`product_token_in_grammar_v1()`: one or more ASCII
letters, `_` or `-`; section 2.2.1). The screen is uniform: it MUST apply to
every token on every backend, bing and yandex included, with a reader or
without one. Today the screen runs on the backends whose capability entry
publishes `product_token_grammar` (`product_token_grammar_backends_v1()`),
and `validate_token_grammar_v1()` requires that field exactly on the
`arbitrary_valid` and `rfc9309` token policies, so google and rfc9309 screen
and the bing and yandex cores receive every non-empty token. U2 makes every
backend publish `product_token_grammar = "rfc9309_identifier"`, and
`validate_token_grammar_v1()` require it on every backend. Every recorded
token below passes the screen, so only unrecorded tokens can be refused by
it. That settles decision 5.

A token the screen refuses takes the existing input-invalid path, before
any fetch (section 3.3 gives what the user sees). An NA or empty token stays
input-invalid, as today. A token with a byte outside ASCII, a latin1 byte,
invalid UTF-8, a NUL, a `/`, a digit, a space or `*` is refused on every
backend before it reaches a core.

### 2.2 Recorded tokens

A reader's **recorded tokens** keep their recorded mode and tier. Tokens
are compared whole and ASCII case-insensitively (`ascii_lower()`), as
`google_crawler_profiles_v1()` and `resolve_one_matcher_profile_v1()` do
today.

The modes are the ones the contract already publishes
(`supported_profile_selection_modes_v1()`,
`google_crawler_selection_modes_v1()`):

- `exact_else_wildcard`: the token's own groups, else `*`;
- `exact_only`: the token's own groups, never `*`;
- `exact_or_suffix_else_wildcard` and `exact_or_suffix_only`: the same two, and
  a group whose value goes on after the token with one of a few bytes counts as
  the token's own. Bing only (below);
- `exact_else_parent_else_wildcard`: the token's own groups, else the
  parent token's, else `*`. Google only.

**google.** Its parent table, `google_crawler_tokens_v1()`, all labeled
`documented`:

- seven rows in `exact_else_parent_else_wildcard`. Googlebot-Image,
  Googlebot-Video, Googlebot-News, Google-InspectionTool and
  Google-CloudVertexBot fall back to Googlebot. GoogleOther-Image and
  GoogleOther-Video fall back to GoogleOther;
- three rows in `exact_only`: AdsBot-Google, AdsBot-Google-Mobile and
  Mediapartners-Google. APIs-Google was the fourth until 2026-12-26 (#144):
  Google says it ignores robots.txt, so it is an unrecorded token, with the
  others whose operator says so (`crawler_token_statements()`, N10).

The table applies where `google_crawler_layered_v1()` holds: the google
ruleset with the google backend, so the `google` reader and a call that
gives `google` / `google` without a reader. It does not apply under
`chatgpt` or `claude`, as today (`agent_preset_matcher_v1()` sets no parent),
nor on any other ruleset with the google backend (2.4).

**bing.** `bingbot` in `exact_or_suffix_else_wildcard` and `adidxbot` in
`exact_or_suffix_only` (`exact_only` until robotstxtbing 0.5.0, 2026-12-26),
both `tester_observed` (`bing_supported_profiles_v1()`).

**yandex.** `YandexBot` and its alias `Yandex` in `prefix_else_wildcard`, and
`YandexAdditionalBot` in `ranked_names_only` (`exact_only` until
robotstxtyandex 0.5.0, 2026-12-24), all `tester_observed`
(`yandex_supported_profiles_v1()`).

Two changes inside 0.4.0 moved the bing and yandex rows. Both arrived through
ROBO-jtsmzesl, the single batched re-vendor (robotstxtbing 0.2.0,
robotstxtyandex 0.3.0; schema revision `2026-12-06.1`):

- **ROBO-mtjcdmjm (Bing, tester class 3).** The `bingbot` profile also
  selects a group whose value reads `bingbot/2.0`, `bingbot 2.0` or
  `bingbot*` (design/backend-evidence-inventory.tsv row `ed-03-bing`,
  captured 2026-11-16). This spec first kept the mode name
  `exact_else_wildcard` for it; the contract defines that mode as merging the
  groups naming the token exactly, so the re-vendor published the widened
  comparison as its own value, `exact_or_suffix_else_wildcard`, for
  `bingbot` only. Since robotstxtbing 0.5.0 (#127, tester 2026-12-12 and
  2026-12-16) a dot or a digit after the name counts too, for `bingbot` and
  for `adidxbot` (`bingbot2`, `adidxbot.x`), so `adidxbot` has a value of its
  own, `exact_or_suffix_only`; `adidxbot/2.0` still names no group of it.
- **ROBO-hegmdbon (Yandex).** The yandex profile selects groups as the main
  indexing robot does: a group whose value is a case-insensitive prefix of
  `YandexBot/3.0`, at least `Yandex`, the longest value winning, with
  `YandexBot` accepted as the robot name and `Yandex` kept as its alias
  (tester 2026-11-30 and 2026-12-04; corpus `ydx-crawler-yandexbot-*`;
  YDX-uawkbqtk). The profile is `yandex-0.2.0`, profile id `yandex`, mode
  `prefix_else_wildcard`. `YandexAdditionalBot` kept exact matching (owner
  decision, 2026-12-06) until robotstxtyandex 0.5.0, profile
  `yandex-0.3.0`, gave it ranked names (#93, 2026-12-24).

The generic mode in 2.3 MUST NOT inherit either widening. A tolerance
recorded for one vendor token stays with that token.

**The documented middle tiers.** `design/engine-profiles.md` §5 documents
Yandex as "specific Yandex robot entry > `Yandex` > `*`", and Bing as
"`bingbot` > `msnbot` > `*`" (2012). Neither middle tier is a recorded
profile:

- the Bing contract dropped msnbot from scope (robotstxt-cpp-bing
  docs/DECISIONS.md, 2026-07-19; robotstxtr's
  design/backend-evidence-inventory.tsv row `nc-msnbot`,
  `contradicted-claim`);
- no Yandex family robot other than `YandexAdditionalBot` has a profile.

A Yandex family token such as `YandexImages`, and `msnbot` on bing, are
therefore unrecorded tokens (2.3). They get the generic mode. This spec
adds no umbrella mode such as `exact_else_umbrella_else_wildcard` in 0.4.0.
Their `group_note` says why (4.3): N3 names the documented Yandex tier the
generic mode does not model, and N4 says the Bing tier is contradicted
(`nc-msnbot`). That settles decision 6.

**chatgpt.** `ChatGPT-User` obeys the `OAI-SearchBot` group: `exact_only`
on the matcher token `OAI-SearchBot`, so its own group, `*` and GPTBot
never bind it. Tier `observed`, from agent-view-research converters/openai.md,
"ChatGPT-User obeys a robots.txt group naming OAI-SearchBot": first seen
2026-11-13, verified 2026-11-15 to 16 (AGEN-anxylhbt), re-probed on fresh
hosts 2026-12-02 (ROBO-kmhnnvuf). This is a
**redirect**: the group used is not the token's own. It MUST be reported
as one (4.3, note N1). Since 2026-11-29 a ChatGPT-User row decided with no
OAI-SearchBot group, in a file naming a token other than ChatGPT-User or
GPTBot, is `inferred` instead (section 10). Since 2026-12-07 `ChatGPT`,
`OpenAI` and `OAI` count as measured there too (AGEN-hpjulvuu), and a row
decided by an OAI-SearchBot group beside a separate ChatGPT-User group,
`inferred` from 2026-11-29 (ROBO-aqtwemee), is `observed` (AGEN-ypakknxh,
ROBO-ljqhrlgx).

**claude.** Two recorded tokens:

- `Claude-User` in `exact_else_wildcard`, `observed`
  (access-and-blocklists/claude-blocklist.md; probes of 2026-11-12 to 13;
  `design/engine-profiles.md` §5i; its own group over `*` and the sibling
  tokens' groups not binding it, 2026-12-07, converters/claude-server.md).
  Since 2026-11-29 a row whose deciding case no probe covered is `inferred`
  instead (section 10);
- `ClaudeBot` in `exact_else_wildcard`, `assumed` (maintainer decision B).
  The mode matches what ClaudeBot was seen to do: it applies its own
  `User-agent: ClaudeBot` group, and `*` binds it where the file does not
  name it (claude-blocklist.md, "How ClaudeBot reads robots.txt"). Its
  parser is a different matter. The claude reader is Google's parser, which
  Claude-User follows, and ClaudeBot leaves it on three recorded classes,
  each time towards fetching (crawl of 2026-11-22, AGEN-sutozgdb):
  - rl51: a `Crawl-delay` line ends a run of stacked `User-agent` lines;
  - rl53: a group named `ClaudeBot/1.0` does not match;
  - rl59: `DisallowAITraining` is not `Disallow`.

  A `ClaudeBot` row under `claude` MUST carry a `group_note` naming these
  three classes (4.3, note N2). That settles decision 7.

**gemini.** `GoogleAgent-URLContext`, Gemini's user fetcher, obeys the
`Google-Extended` group, else `*`: `exact_else_wildcard` on the matcher token
`Google-Extended`, compared whole and ASCII case-insensitively, `observed`,
source S14 (agent-view-research rendering/google.md, "Which robots.txt group
binds Gemini's fetcher"; measured 2026-11-20 and 2026-12-08 to 2026-12-10). Like
ChatGPT-User's, this is a redirect: a group naming `GoogleAgent-URLContext`
itself was measured not to bind it (rl279, and beside a `Google-Extended`
group on 2026-11-20). The recorded row's `observed` is the tier of the
measured cases, as Claude-User's is; the rule itself, "a `Google-Extended`
group, else `*`", is inferred from them (bindings.tsv scores it I on every
surface, and `readers$behaviors`' `group_binding` row says so), and a row
whose deciding case no probe covered is `inferred` with N9 (section 10).

**The matcher token.** Under `chatgpt`, a row whose token is ChatGPT-User
(ASCII case-insensitive) matches with `OAI-SearchBot` and `ignore_global =
TRUE`; every other row matches with its own token and `ignore_global =
FALSE`. Under `gemini`, a row whose token is GoogleAgent-URLContext matches
with `Google-Extended` and `ignore_global = FALSE`; every other row with its
own token. Under `claude`, every row matches with its own token and
`ignore_global = FALSE`. No agent reader sets a parent. This replaces
`agent_preset_matcher_v1()`'s one token for every row, since the token is
now free per row (3.1).

### 2.3 Unrecorded tokens

A token a reader has no record for selects as follows.

- **google:** Google's documented algorithm (own group, else `*`, the
  groups never combined), so `exact_else_wildcard`, labeled `documented`.
  Its source is Google's robots.txt spec, "Order of precedence for user
  agents", as `design/engine-profiles.md` §5 cites it. The capability
  note's caveat stands (`engine_backend_capability_v1()$google$note`): the
  result is Google's matcher applied to that token, not a prediction of the
  crawler it names. That settles decision 4.
- **bing and yandex:** the cores' generic token mode, labeled
  `project_behavior`. It is `exact_else_wildcard` on the token compared
  exactly and ASCII case-insensitively, and it is added upstream by
  BING-qbleilcu (robotstxtbing 0.2.0, BING-yhfmjkuj) and YDX-vmsxfcsc
  (robotstxtyandex 0.3.0, YDX-vgomfspr), then brought in through
  ROBO-jtsmzesl. It is the core's reading of a token no vendor crawls as,
  owned and tested by the sibling as project behavior. It is not vendor
  behavior. That settles decision 1, as option (a).
- **chatgpt and claude:** `exact_else_wildcard`, labeled
  `application_choice`. No record binds the token on that surface, so this
  is robotstxtr's reading of Google's matcher for it.
- **rfc9309:** `exact_else_wildcard`, labeled `application_choice`, source
  S13 (`design/rfc9309-matcher.md#group-selection`): the token's own groups
  merged, else every `*` group merged (RFC 9309 section 2.2.1; merging
  several `*` groups is the matcher's choice, `wildcard_groups`). RFC 9309
  is no vendor's documentation, so not `documented` (rfc9309-matcher.md
  section 5).

**Until U4 binds the generic mode**, the bing and yandex backends still
refuse an unrecorded token: the cores vendored by ROBO-jtsmzesl carry the
mode, but the adapters call only the profile entry points. Such a row MUST
be a labeled refusal row, not an abort:
- its matcher outcome stays what the core returns today: bing
  `unsupported_profile` / `robots_unsupported_profile`, yandex
  `not_evaluated` / `unsupported_product_token` /
  `robots_unsupported_product_token`;
- its selection columns already read `exact_else_wildcard` /
  `project_behavior`;
- its `group_note` carries note N6 (4.3).

`engine_matcher_status_set_v2()` keeps `unsupported_profile` even once no
row reaches it, since the status-set order MUST NOT change
(`validate_matcher_status_v2()`).

**A reader's behaviors apply to every token.** A reader's URL steps and
status and size cells apply to any token it is given. Those of `chatgpt`
and `claude` were measured on ChatGPT-User and Claude-User only. For any
other token they are `assumed`, and the row says so in `group_note` (note
N5), and so does the claude size refusal (3.4). The published behaviors
table keeps its tiers for the measured token (6).

### 2.4 Without a reader: every (ruleset, backend) pair

Without a reader, the facades still take any ruleset with any backend,
including pairs no reader matches (ruleset ≠ backend) and the
`assumed_rfc9309` ruleset, which no reader uses. The selection columns then
follow the **backend's matcher mode**, which is what the matcher actually
does on that pair. On the rfc9309 backend that is RFC 9309's selection
under any ruleset (2.3).
A row whose policy cell skips the matcher (an `allow_all` or
`documentation_gap` cell) still carries the mode its backend would apply, as
reader rows do (4.1).

A call without a reader on a pair a reader matches (`google` / `google`,
`bing` / `bing`, `yandex` / `yandex`, `rfc9309` / `rfc9309`) MUST return
rows identical to that reader's, apart from `reader`, which is NA.
`chatgpt` and `claude` have no reader-less equivalent: `google` / `google`
without a reader is the `google` reader.

The full table, one row per (ruleset, backend, token class). "Any" means
every ruleset in `engine_rulesets_v1()`. Sources are the exact strings of
4.2, and notes the ids of 4.3.

| Reader | Ruleset | Backend | Token | `group_selection` | `group_selection_provenance` | `group_selection_source` | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `google` or none | `google` | `google` | the 7 parent rows of `google_crawler_tokens_v1()` | `exact_else_parent_else_wildcard` | `documented` | the row's `source` URL (S1) | — |
| `google` or none | `google` | `google` | the 3 `exact_only` rows | `exact_only` | `documented` | the row's `source` URL (S2) | — |
| `google` or none | `google` | `google` | any other passing 2.1 | `exact_else_wildcard` | `documented`; `application_choice` with N10 or N12 | S3 | N10, N11 or N12 if `crawler_token_statements()` holds the token |
| none | `yandex`, `rfc9309`, `bing`, `assumed_rfc9309` | `google` | any passing 2.1, the 10 table tokens included | `exact_else_wildcard` | as the row above | S3 | as the row above |
| `chatgpt` | `google` | `google` | ChatGPT-User | `exact_only` (on `OAI-SearchBot`) | `observed`; `inferred` on a row section 10 names | S7 | N1; N8 if `inferred` |
| `chatgpt` | `google` | `google` | any other passing 2.1 | `exact_else_wildcard` | `application_choice` | S10 | N5 |
| `claude` | `google` | `google` | Claude-User | `exact_else_wildcard` | `observed`; `inferred` on a row section 10 names | S8 | N7 if `inferred` |
| `claude` | `google` | `google` | ClaudeBot | `exact_else_wildcard` | `assumed` | S9 | N2, N5 |
| `claude` | `google` | `google` | any other passing 2.1 | `exact_else_wildcard` | `application_choice` | S10 | N5 |
| `bing` or none | any | `bing` | bingbot | `exact_or_suffix_else_wildcard` | `tester_observed` | S4 | — |
| `bing` or none | any | `bing` | adidxbot | `exact_or_suffix_only` | `tester_observed` | S4 | — |
| `bing` or none | any | `bing` | any other passing 2.1 | `exact_else_wildcard` | `project_behavior` | S11 | N4 if msnbot; N6 until U4 |
| `yandex` or none | any | `yandex` | YandexBot, Yandex | `prefix_else_wildcard` | `tester_observed` | S5 | — |
| `yandex` or none | any | `yandex` | YandexAdditionalBot | `ranked_names_only` | `tester_observed` | S5 | — |
| `yandex` or none | any | `yandex` | any other passing 2.1 | `exact_else_wildcard` | `project_behavior` | S12 | N3 if a Yandex family token, or N13 if one of `yandex_starless_tokens_v1()`; N6 until U4 |
| `rfc9309` or none | any | `rfc9309` | any passing 2.1 | `exact_else_wildcard` | `application_choice` | S13 | — |
| any or none | any | `google`, `bing`, `yandex` | a token 2.1 refuses | NA | NA | NA | — (the refused row of 3.3) |

A `bing` reader row is the `bing` / `bing` line of the table; a reader-less
row with ruleset `google` and backend `bing` reads the same bing lines. The
bing and yandex recorded rows change with ROBO-jtsmzesl as 2.2 says.

## 3. The API

### 3.1 The `reader` argument

Both facades, `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()`,
take `reader = NULL`. It **replaces** `preset`, which was never released
(DESCRIPTION 0.3.1.9000; the preset bullets sit under the development
version in NEWS.md). Nothing is deprecated. `preset` is removed, so a call
that passes it fails as R fails an unused argument.

`reader` is one value per call, never per row. It MUST be NULL or a
character vector of length one, not NA, equal to `"google"`, `"bing"`,
`"yandex"`, `"rfc9309"`, `"chatgpt"` or `"claude"` (compared exactly). Any
other value, including NA, a vector of length other than one, a non-character
value, `"chatgpt_user"` and `"claude_user"`, MUST abort with class
`robotstxtr_invalid_reader`, naming the valid values. That class replaces
`robotstxtr_invalid_preset` (`validate_agent_preset_v1()`).

**Fill, or agree, or abort.** A reader fills each argument the caller left
out, as `agent_preset_arguments_v1()` does today:
- `robots_policy_ruleset` and `matcher_backend` take the values in the table
  in section 1;
- under `chatgpt` and `claude`, a missing `robots_product_token` defaults to
  `ChatGPT-User` and `Claude-User`. Every other reader requires the token:
  a call under `google`, `bing`, `yandex` or `rfc9309` without it fails as
  it does today without a reader, because R reports the missing
  `robots_product_token` argument. No new condition class is added for it.

An argument the caller gives MUST agree with the reader: the ruleset and
the backend, each of length one or `length(url)`, every element compared
ASCII case-insensitively against the reader's, as `agent_preset_arguments_v1()`
compares them today. Anything else MUST abort with class
`robotstxtr_reader_conflict`, which replaces `robotstxtr_preset_conflict`.
The presets are not folded into `robots_policy_ruleset` (decision C).

Two departures from today's presets:

- **The token is free.** Under `chatgpt` and `claude` any token passing 2.1
  is accepted, per row. Today `agent_preset_arguments_v1()` aborts on any
  token but the preset's. The reader's URL steps and cells apply to it, and
  2.2 and 2.3 select its group.
- **`url_normalization` depends on the reader.** Under `chatgpt` and
  `claude` it MUST be left out, as today, since their URL steps replace it.
  Giving it aborts with `robotstxtr_reader_conflict`. Under `google`,
  `bing`, `yandex` and `rfc9309` the caller may give it, with the same
  default, `"rfc3986"`. Since schema revision `2026-12-03.1` the
  experimental `url_steps` replaces any reader's URL steps, and is refused
  beside `url_normalization` on every reader (ROBO-kcyfplaz;
  design/engine-contract-v1.md, "URL steps, experimental").

### 3.2 Without a reader

With `reader = NULL`, the default:
- `robots_policy_ruleset` and `matcher_backend` stay required and
  independent (ADR 0001; the contract's independent axes);
- a call that gives only `robots_policy_ruleset` fails as it does today,
  because R reports the missing `matcher_backend` argument;
- no new condition class is added for it, and no reader is inferred from
  the ruleset.

The selection columns follow 2.4, and `reader` is NA.

Calls with a recorded token, and every call on the google and rfc9309
backends, return what they return today apart from the new columns. The
calls that change are the five classes of 3.3.

### 3.3 What changes for today's calls

These calls work today with no reader and return something different after
this ticket. Each is sanctioned by the ticket ("every reader taking any
token", the identifier screen on every reader); none touches a recorded
token, so the acceptance criterion's supported pairs are unchanged.

1. **An out-of-grammar token on bing or yandex, on a cell that allows all**
   (U2). Example: `robots_evaluate_url_v1("https://example.com/",
   "YandexBot/3.0", "yandex", "yandex")` on an origin answering 404; under
   the yandex ruleset also a 206, another 2xx, a 429, a 5xx, or a 200 file
   over 512,000 bytes; or ruleset `rfc9309` with backend `bing` on a 404. Today: `policy_status =
   "evaluated"`, `matcher_status = "not_needed"`, `url_decision = "allow"`,
   `reason = "policy_allow_all"`. After U2: no decision (the refused row
   below).
2. **An out-of-grammar token on bing or yandex, on a `use_rules` cell**
   (U2). Example: `robots_evaluate_text_v1("User-agent: *\nDisallow: /\n",
   "https://example.com/", "bingbot/2.0", "bing", "bing")`. Today: `policy_status
   = "evaluated"`, `matcher_status = "unsupported_profile"`, `error_class =
   "robots_unsupported_profile"` (yandex: `matcher_status = "not_evaluated"`,
   `reason = "unsupported_product_token"`). After U2: the refused row below.
   The row stays a non-decision; its labels change.
3. **An out-of-grammar token on bing or yandex, on a cell that decides
   nothing** (U2). Example: `robots_evaluate_url_v1(url, "Bot2", "bing",
   "bing")` on a 200, which the bing ruleset reads as `documentation_gap`;
   likewise `context_required` and `incomplete_evidence` rows. Today:
   `policy_status` and `reason` name that cell. After U2: the refused row
   below.
4. **The fetch of such a row** (U2). In `robots_evaluate_url_v1()` the row
   is screened before the fetch (its `fetch_input` is NA, as on google
   today), so no request is made for it, its `source_id` is NA, and an
   origin no valid row shares is not fetched at all. Today the row's origin
   is fetched.
5. **An in-grammar unrecorded token on bing or yandex** (U4). Example:
   `robots_evaluate_text_v1("User-agent: *\nDisallow: /\n",
   "https://example.com/", "RandomBot", "bing", "bing")`. Today and under
   U2: the core's non-decision (`unsupported_profile`, or yandex
   `unsupported_product_token`). After U4: `matcher_status = "evaluated"`,
   `url_decision = "disallow"`, provenance `project_behavior`. With it,
   `robots_resolve_matcher_profile_v1("bing", "RandomBot")` returns a row
   instead of aborting (3.5). Only an in-grammar token gets that row: the
   resolver keeps aborting on the tokens of classes 1 to 4, and from U4 the
   abort carries 2.1's class, `robots_invalid_product_token` (3.5).

**The refused row** (classes 1 to 4) is the input-invalid row that
`evaluate_rows_v1()` builds for a refused token today on google:
`evidence_status = "not_applicable"`, `policy_status = "not_evaluated"`,
`policy_action` NA, `policy_reason = "input_invalid"`, `matcher_status =
"not_evaluated"`, `url_decision` NA, `reason = "input_invalid"`,
`error_stage = "input"`, `error_class = "robots_invalid_product_token"`, and
`error_message` from `product_token_error_message_v1()`, which names the
token's leading valid part as a hint (`"YandexBot"` for `YandexBot/3.0`).
Its selection columns and `group_note` are NA (4.1).

**NEWS.** Each user-visible change gets its own `NEWS.md` bullet, under the
`NEWS.md` rules in CONTRIBUTING.md, each with at most one reference:
- U2, the reader model, one new bullet with one reference, placed first
  under the development version, with this exact text:
  ``* `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()` take `reader`, which replaces the unreleased `preset`, names the parser and policy cells, and takes any product token; five result columns report the group selection (ROBO-bqfdoimn).``
- U2, the rename: the two preset bullets are renamed in place, each keeping
  its own reference, with this exact text:
  - ``* `reader = "chatgpt"` or `"claude"` reads as that agent: its recorded group selection and URL steps, each labeled observed or inferred, on the google backend; unmeasured behavior is not guessed (ROBO-uyfryhlz).``
  - ``* `reader = "claude"` disallows every URL when robots.txt is over 500,000 bytes, as Claude's API refuses the host, with a warning and `policy_note` (ROBO-osdvlmma).``
- U2: classes 1 to 4, the identifier screen on the bing and yandex backends
  (RFC 9309 §2.2.1);
- U4: class 5, unrecorded tokens decided on bing and yandex, with the
  resolver's new row and columns and its `robots_invalid_product_token`
  abort (3.5);
- U4: the `token_policy` change, a bullet of its own: the bing and yandex
  `matcher_capability` entries and the resolver's `token_policy` column read
  `recorded_profiles` instead of `bounded_profiles` for every token,
  `bingbot` included (3.5, 3.6).

### 3.4 The rename

The rename `chatgpt_user` to `chatgpt` and `claude_user` to `claude` covers:
- `agent_preset_ids_v1()` and the `switch()` labels in
  `agent_preset_url_steps_v1()`;
- `claude_size_refused_v1()`'s `identical(preset, "claude_user")` check;
- the internal URL modes in R/url-preprocessing-v1.R (its header comment,
  the `identical(preset, "claude_user")` check in `agent_unmeasured_v1()`,
  and the mode names `agent_matcher_urls_v1()` and `agent_matcher_url_v1()`
  receive). The note `agent_matcher_url_v1()` builds therefore reads
  `left as given, unmeasured for chatgpt: ...` and
  `left as given, unmeasured for claude: ...`;
- the `disagreement_clients` text of a chatgpt or claude row, today
  `not compared under an agent preset`, which becomes
  `not compared under the chatgpt or claude reader`;
- the behaviors table's `preset` column (`agent_preset_behaviors_v1()`);
- the `warn_claude_host_refused_v1()` message, whose opening
  `preset = "claude_user": ` becomes `reader = "claude": `.

The warning class `robotstxtr_claude_host_refused` stays. So does the
policy reason `claude_file_over_500000_bytes`, which names the file, not
the preset, and so does `agent_preset_policy_source_v1()`'s value
`design/engine-profiles.md#agent-presets`: the anchor stays on §5i.

**The size refusal on another token.** The refusal applies to every row of
a `claude` call (2.3), but it was observed on Claude-User only. On a row
whose token is not Claude-User (ASCII case-insensitive), ClaudeBot and
RandomBot included, `claude_refusal_note_v1()` MUST NOT claim the
`observed` tier for the row's token: its tier phrase MUST start with
`assumed:`, and MUST NOT be today's `observed ...` or `inferred: ...`
phrase. It carries "assumed: observed on Claude-User" (or "assumed:
inferred on Claude-User, observed there"), since the measurement was made
on Claude-User. The tier phrase, the `%s` inside the
parentheses, becomes:
- `assumed: observed on Claude-User for 500,001 to 600,051 bytes of plain text`
  where Claude-User's phrase would be `observed ...`;
- `assumed: inferred on Claude-User, observed there for 500,001 to 600,051 bytes of plain text`
  where Claude-User's phrase would be `inferred: ...`.

The rest of the note, the redirect suffix included, is unchanged, so the
note keys on the row's token. When any refused row of the call has a token
other than Claude-User, `warn_claude_host_refused_v1()` appends this R
literal, leading space included, to the end of today's message, after its
final "see `policy_note`.", with `paste0()` and no other separator:
`" For a token other than Claude-User this is assumed: it was observed on Claude-User."`.
The message stays one line.

### 3.5 The resolver

`robots_resolve_matcher_profile_v1()` aborts with
`robotstxtr_unresolvable_matcher_profile` on any unaccepted token on a
`bounded_profiles` backend (`resolve_one_matcher_profile_v1()`). While the
cores refuse unrecorded tokens (U2), it MUST keep aborting, since a row
for that token would come back undecided. Its message SHOULD add that the
generic mode is vendored but not yet bound (ROBO-bqfdoimn); the cores
carry it since ROBO-jtsmzesl, and U4 binds it.

Today it returns eight columns: `matcher_backend`, `robots_product_token`,
`token_policy`, `profile_id`, `accepted_token`, `group_label`,
`group_selection` and `profile_revision`. `group_selection` is already one
of them, read from `supported_profiles`. From U4 on it gains two character
columns after `profile_revision`, `group_selection_provenance` and `note`,
and it MUST return a row for every token on bing and yandex that passes
`product_token_in_grammar_v1()` (2.1):
- **a recorded token** (`bingbot`, `adidxbot`, `Yandex`,
  `YandexAdditionalBot`, compared as today): the profile row as today,
  `profile_id`, `accepted_token`, `group_label`, `group_selection` and
  `profile_revision` filled from `supported_profiles`, `token_policy =
  "recorded_profiles"`, `group_selection_provenance = "tester_observed"`
  and `note` NA. `robots_resolve_matcher_profile_v1("bing", "bingbot")`
  keeps its profile columns; they MUST NOT become NA;
- **an unrecorded token that passes 2.1**: `profile_id`, `accepted_token`, `group_label`
  and `profile_revision` NA, `group_selection = "exact_else_wildcard"`,
  `group_selection_provenance = "project_behavior"`, and `note` today's
  crawler-identity hint (`resolve_profile_looks_like_crawler()`) where it
  applies, else NA;
- **a token 2.1 refuses** (`YandexBot/3.0`, `Bingbot/2.0`, `*`, `123`): no
  row. The facades refuse it before the core (2.1), so the resolver MUST
  NOT report a mode for it. It aborts with class
  `c("robots_invalid_product_token", "robotstxtr_unresolvable_matcher_profile")`
  through `robots_abort()`: the first is the `error_class` 2.1's refused
  row carries, and the second keeps `dev/corpus/harness.R`'s handler, which
  catches `robotstxtr_unresolvable_matcher_profile`, dropping the pair. Its
  message is `product_token_error_message_v1()`'s for the token, with its
  leading-valid-part hint (`"YandexBot"` for `YandexBot/3.0`). Until U4 such
  a token aborts as every unaccepted token does today, with
  `robotstxtr_unresolvable_matcher_profile` alone;
- **google and rfc9309**: as today, the profile columns NA, and both new
  columns NA. That holds for a token 2.1 refuses too, as the resolver's
  roxygen documents today: it claims no mode there, since
  `group_selection` is NA.

`resolve_one_matcher_profile_v1()` returns the all-NA unbounded row
whenever `token_policy` is not `"bounded_profiles"`, so the rename of 3.6
would silently turn every bing and yandex row into that unbounded row. U4
MUST change that gate together with the rename, and also:
- `dev/corpus/harness.R`, whose `resolves` column catches the
  `robotstxtr_unresolvable_matcher_profile` abort to drop pairs;
- `tests/testthat/test-bounded-profile-conformance.R`, which
  asserts `token_policy` `"bounded_profiles"`;
- `tests/testthat/test-resolve-matcher-profile.R` and the
  resolver's roxygen and man page.

Its `try(... "yandex", "YandexBot")` example changes with ROBO-hegmdbon,
which makes `YandexBot` accepted. That settles decision 8.

### 3.6 The capability

From U4 on, the bing and yandex `token_policy` becomes `recorded_profiles`:
a published set of recorded tokens with a generic fallback. It replaces
`bounded_profiles`.

`supported_profiles` keeps its columns and its meaning: the recorded
tokens, and nothing else. `validate_backend_capability_v1()` changes to:
- require the profile fields on `recorded_profiles` (U4);
- require `product_token_grammar` on every backend, which
  `validate_token_grammar_v1()` today forbids on a bounded backend. U2 makes
  this change, with 2.1.

The bing and yandex capability notes MUST stop saying the backend "never
generalizes to arbitrary tokens" (U4). They MUST say instead that an
unrecorded token gets the core's generic mode as project behavior.

## 4. The output

### 4.1 New columns

`results` gains five character columns, placed after `group_token`, in
this order:

| Column | Values | NA when |
| --- | --- | --- |
| `reader` | `google`, `bing`, `yandex`, `rfc9309`, `chatgpt`, `claude` | no `reader` was given |
| `group_selection` | `exact_else_wildcard`, `exact_only`, `exact_else_parent_else_wildcard`, from U4 the prefix mode ROBO-hegmdbon names, since `2026-12-25.1` `ranked_names_only`, and since `2026-12-25.2` `wildcard_only` under `catch_all = TRUE` | the row is input-invalid (no valid URL, or a token refused by 2.1) |
| `group_selection_provenance` | one of `engine_group_selection_provenances_v1()` (6) | the same rows as `group_selection` |
| `group_selection_source` | one of the strings of 4.2 | the same rows as `group_selection` |
| `group_note` | the notes of 4.3, joined by `"; "` in their fixed order | no note applies, and on every row where `group_selection` is NA |

The three selection columns describe the mode the (reader or backend,
token) pair is assigned, by the table in 2.4. They are set even when the
policy never reaches the matcher (an `allow_all` or `documentation_gap`
cell) or the core refuses the token (2.3). What was actually used is
`group_token`'s job.

Amended 2026-11-29 (ROBO-wnctbqcu, section 10): under `chatgpt` and
`claude`, on a row of the reader's measured token (ChatGPT-User,
Claude-User) that the matcher decided, `group_selection_provenance` is the
tier of the case that decided the row, `observed` or `inferred`, and an
`inferred` row carries N8 or N7. On every other row it stays the pair's.
`group_selection` and `group_selection_source` stay the pair's on every
row.

**`group_token` keeps its meaning:** the group that decided the row.
Today `google_group_token_v1()` reads the native `GroupKind`, and under
chatgpt it already reads `"OAI-SearchBot"`. On bing and yandex it stays NA,
since neither core reports a group. U4 SHOULD fill it if the generic-mode
API returns the selected group. U3 SHOULD ask for that in the same sibling
change.

### 4.2 The source strings

`group_selection_source` takes exactly one of these strings. Each is in
one of four forms: a URL, an agent-view-research path in the house form
`agent-view-research:<path>` (as `agent_preset_behaviors_v1()` writes it),
an issue id, or a `design/engine-profiles.md#anchor`.

| Id | Row class (2.4) | `group_selection_source` |
| --- | --- | --- |
| S1 | google layer, the 7 parent rows | `https://developers.google.com/crawling/docs/crawlers-fetchers/google-common-crawlers` (the row's `google_crawler_tokens_v1()$source`) |
| S2 | google layer, the 3 `exact_only` rows | `https://developers.google.com/crawling/docs/crawlers-fetchers/google-special-case-crawlers` (the same) |
| S3 | the google backend, every other token or ruleset | `design/engine-profiles.md#group-selection` |
| S4 | bing, a recorded token | `design/engine-profiles.md#group-selection-bing` |
| S5 | yandex, a recorded token | `design/engine-profiles.md#group-selection-yandex` |
| S7 | chatgpt × ChatGPT-User | `agent-view-research:converters/openai.md` |
| S8 | claude × Claude-User | `agent-view-research:access-and-blocklists/claude-blocklist.md` |
| S9 | claude × ClaudeBot | `agent-view-research:access-and-blocklists/claude-blocklist.md` |
| S10 | chatgpt or claude, an unrecorded token | `design/engine-profiles.md#agent-presets` |
| S11 | bing, an unrecorded token | `BING-qbleilcu` |
| S12 | yandex, an unrecorded token | `YDX-vmsxfcsc` |
| S14 | gemini × GoogleAgent-URLContext (ROBO-vawdllds) | `agent-view-research:rendering/google.md` |

S10 also serves `gemini`'s unrecorded tokens, and S13 is the rfc9309
backend's (section 2.3). (There is no S6.) S9 names the same file as S8 because ClaudeBot's mode and
its recorded divergence are both there; its tier comes from decision B, and
note N2 says so.

**The anchors U2 creates** in `design/engine-profiles.md`, as
`<a id="..."></a>` tags that `scripts/check-policy-anchors.R` verifies once
R/ names them:
- `group-selection`, on the §5 heading, "User-agent group selection";
- `group-selection-bing`, on §5's `bing` bullet, which U2 extends to name
  the two recorded profiles and their tester evidence (robotstxtbing 0.1.0
  release manifest, design/bing-integration-release-audit.md);
- `group-selection-yandex`, on §5's `yandex` bullet, extended the same way
  (profile `yandex-0.1.0`, design/yandex-integration-release-audit.md §3).

`agent-presets` already exists on §5i and MUST keep resolving.

### 4.3 The notes

Each note is a fixed string with no final period. A row carries the notes
that apply to it, joined by `"; "` in the order of their ids (N1 first).
No note contains `"; "` or `";"`, so a joined `group_note` splits back into
its notes on `"; "`; U2's test MUST assert that of N1 to N6, since
2026-11-29 of N7 and N8 (section 10), since 2026-12-09 of N9, and since
2026-12-26 of N10 to N13.
Backticks in these strings are literal characters in the R value, as in the
google capability note. Only N5, N6 and N10 to N12 take a value: `%s` is
filled as given.

| Id | Set on | Text (the exact R string) |
| --- | --- | --- |
| N1 | `chatgpt`, token ChatGPT-User | ``"ChatGPT-User obeys the OAI-SearchBot group, never its own or `*` (observed, agent-view-research:converters/openai.md, 2026-11-13 to 16 and 2026-12-02)"`` |
| N2 | `claude`, token ClaudeBot | ``"ClaudeBot's own crawl left Google's parser on three recorded classes: a `Crawl-delay` line ending stacked `User-agent` lines (rl51), a group named `ClaudeBot/1.0` (rl53) and `DisallowAITraining` not read as `Disallow` (rl59) (observed 2026-11-22, AGEN-sutozgdb), and this reader applies Claude-User's parser to it (assumed)"`` |
| N3 | the yandex backend, an unrecorded token that starts with `yandex` (ASCII case-insensitive), N13's left out since 2026-12-26 (#147) | ``"Yandex documents a `Yandex` group between a Yandex robot's own group and `*`, which this mode does not model"`` |
| N4 | the bing backend, token msnbot | ``"msnbot is not a recorded Bing token: the 2012 tier in which bingbot falls back to a `msnbot` group is contradicted (robotstxtr backend-evidence-inventory row nc-msnbot), so this row reads msnbot as any other token"`` |
| N5 | `chatgpt` or `claude` (never `gemini`, below), a token other than the reader's measured one | `sprintf("The %s reader's URL steps and status and size cells were measured on %s and are assumed for this token", reader, measured_token)`, with `reader` `"chatgpt"` or `"claude"` and `measured_token` `"ChatGPT-User"` or `"Claude-User"` |
| N6 | the bing or yandex backend, an unrecorded token, until U4 (section 8) | `sprintf("The %s core's generic token mode is vendored but not yet bound (ROBO-bqfdoimn), and until then it refuses this token", backend)`, with `backend` `"bing"` or `"yandex"` |
| N7 | `claude`, token Claude-User, an `inferred` row (section 10) | ``"Claude-User was observed obeying its own group, also over a `*` group (2026-10-31, 2026-11-08, 2026-12-02 and 2026-12-07), and `*` in a file naming no other crawler (2026-11-16), and not obeying a group naming only Claude-SearchBot, ClaudeBot, anthropic-ai, claude-web, Claude, Anthropic, Claude- or OAI-SearchBot in a file with no `*` group (2026-12-02 and 2026-12-07), and was not observed with a group naming another crawler, nor with one of those beside a `*` group: that such a group does not bind it is Google's rule, inferred"`` (reworded 2026-12-07, ROBO-gcurzngy) |
| N8 | `chatgpt`, token ChatGPT-User, an `inferred` row (section 10) | ``"ChatGPT-User was observed with groups naming OAI-SearchBot, ChatGPT-User, GPTBot and `*` (AGEN-anxylhbt, 2026-11-13 to 16, and AGEN-ypakknxh, 2026-12-07) and ChatGPT, OpenAI and OAI (AGEN-hpjulvuu, 2026-12-07, counting API refusals of unconfirmed wording, without which one chat ask about 80 min after the read supports it), not with a group naming another crawler: that such a group does not bind it is inferred"`` (reworded 2026-12-07, ROBO-ljqhrlgx) |
| N9 | `gemini`, token GoogleAgent-URLContext, an `inferred` row (section 10) | ``"GoogleAgent-URLContext was observed obeying a `Google-Extended` group (in any case, and beside a group naming itself) and `*` in a file naming no other crawler, and not obeying a group naming only OAI-SearchBot and Claude-User, or a lone GoogleAgent-URLContext, Google-Agent or Google group (the Gemini API only), in a file with no `*` group (2026-11-20 and 2026-12-08 to 2026-12-10), and was not observed with a group naming another crawler, nor with one of those or a `Google-Extended` group beside a `*` group: that such a group does not bind it, and that a `Google-Extended` group binds it over a `*` group, are inferred"`` (ROBO-vawdllds) |
| N10 | the google backend, no agent reader, a token whose operator says it ignores robots.txt, always or generally | ``paste0(says, ": this row is how Google's matcher reads the file for the token, not what the crawler does")``, with `says` the token's in `crawler_token_statements()`: ``"Google says APIs-Google ignores robots.txt"`` |
| N11 | the same, a token that may ignore it (Amzn-User, ChatGPT-User, Storebot-Google, DuplexWeb-Google) | the token's `says`: ``"OpenAI says robots.txt rules may not apply to ChatGPT-User"`` |
| N12 | the same, a token that another crawler's group binds (Applebot, AdsBot-Google-Mobile-Apps) | the token's `says`: ``"Apple says Applebot follows the Googlebot group of a file that names Googlebot and not Applebot, which this mode does not model"`` |
| N13 | the yandex backend, a token of `yandex_starless_tokens_v1()`: a robot that Yandex's [list](https://yandex.com/support/webmaster/en/robot-workings/check-yandex-robots.html), read 2026-12-26, answers "No" for under "Takes into account the General rules specified in robots.txt" | ``"Yandex lists this robot as one that does not take the `User-agent: *` rules into account, which this mode does not model"`` |

**N5 is not set under `gemini`** (ROBO-vawdllds). N5 says the reader's URL
steps and status and size cells were measured on its token and are assumed
for another. Under `gemini` nothing but the group binding was measured on
GoogleAgent-URLContext: it has no URL steps, and its status and size cells
are Google's or `documentation_gap`. The note would claim a measurement that
does not exist, so another token under `gemini` carries no note; its
`application_choice` tier and S10 source say what it is.

Tokens are compared ASCII case-insensitively throughout. A ClaudeBot row
under `claude` carries N2 then N5. A Yandex family row under U2 carries N3
then N6, and an msnbot row N4 then N6. After U4 they carry N3 or N4 alone.
N1, N2 and N5 key on the reader and the row's token, so they are never set
without a reader; N3, N4 and N6 key on the backend, so a reader-less row on
that backend carries them too.

**N1 is keyed on the caller's token**, and it is set whether or not the
file has an `OAI-SearchBot` group. When the file has none and the policy
cell is `use_rules`, the row is allowed, `group_token` is NA, and the note
still says why. Under `chatgpt` a cell other than 200 and other 2xx is
`documentation_gap`, so on those rows there is no decision, and the note is
still set.

This departs from the addendum's proof plan, which calls a note keyed on the
caller's token the failure. Keying on the matcher token would set N1 on
`chatgpt` × OAI-SearchBot, where the caller's own token picks its own group
and nothing is redirected. U2's red case is therefore the opposite: N1 set
on a `chatgpt` × OAI-SearchBot row, or missing on a ChatGPT-User row with no
OAI-SearchBot group.

### 4.4 Print and the legacy adapter

`print.robots_engine_decisions_v1()` MUST print each distinct
`group_note` once, after the `policy_note` lines, as `Group note: <text>`.
An object built before the column has no group notes, so the method checks
for the column, as it does for `policy_note`.

`as_legacy_robots_decisions_v1()` MUST:
- keep converting chatgpt and claude rows, which are `google` / `google`;
- keep refusing every other ruleset or backend with
  `robotstxtr_incompatible_legacy_adapter`, so bing, yandex and rfc9309
  reader rows are refused as today.

The legacy frame's columns are fixed, so it carries neither `group_note`
nor the selection columns, just as it carries no `group_token` or
`policy_note` today.

## 5. Revisions and pins

- `engine_schema_revision_v1()` and `engine_schema_revision_v2()` MUST bump
  together: the facades share the results schema. Both read `2026-11-28.2`
  at 6e6cbb7, and ROBO-wjgpdpcv bumped neither. The new id is the next free
  one on the day U2 lands (`2026-11-28.3` on 2026-11-28, else
  `<date>.1`). The schema history is one shared comment block, above
  `engine_schema_revision_v1()` (it follows `engine_contract_id_v1()`); the
  comment above `engine_schema_revision_v2()` is about the v2 identity and
  gets no entry. U2 adds one paragraph to the shared block naming the
  argument, the rename, the five columns and the grammar screen. U4 adds
  its own when it bumps.
- No policy revision moves (`engine_policy_revisions_v1()`). No status cell
  changes, and the yandex policy revision already moved with ROBO-wjgpdpcv.
- The bing and yandex matcher revisions (`bing_matcher_revision_v1()`,
  `yandex_matcher_revision_v1()`) move only with the ROBO-jtsmzesl
  re-vendor, never in U2.

**What U2 adds first: the pin of today's output**, before any source
change. It digests the results of today's supported pairs, restricted to
today's column set:
- google × Googlebot, Googlebot-Image, AdsBot-Google and RandomBot;
- bing × bingbot and adidxbot;
- yandex × YandexBot, Yandex and YandexAdditionalBot;
- `preset = "chatgpt_user"` × ChatGPT-User and `preset = "claude_user"` ×
  Claude-User.

After U2 the google, bing and yandex digests MUST hold as recorded, on calls
with no reader and on calls with the matching reader. The preset digests
MUST hold for `reader = "chatgpt"` and `reader = "claude"` **after one
normalization**, applied to the reader rows before digesting, and to
nothing else:
- in `url_preprocessing_note`, `unmeasured for chatgpt:` is replaced by
  `unmeasured for chatgpt_user:`, and `unmeasured for claude:` by
  `unmeasured for claude_user:` (fixed strings);
- in `disagreement_clients`, `not compared under the chatgpt or claude reader`
  is replaced by `not compared under an agent preset`.

These are the only two columns that carry the renamed name (3.4); every
other column of today's set MUST match byte for byte. The ticket's
acceptance criterion is that output is unchanged apart from the new columns
and the renamed presets, and the normalization undoes exactly the rename.

**What U2 moves:**

- `tests/testthat/test-engine-contract.R`, the revision assertions;
- the three print headers that read `[2026-11-28.2]`, plus any
  `Group note:` line (the snapshot file that held them went with the
  test cutover);
- the matcher seam pin, in two parts:
  - `seam_new_columns` in the seam pin helper (no longer in the tree)
    gains the
    five columns, so the digests leave them out;
  - the pin then moves only where an existing column changes. It does: the
    edge-case manifest uses the token `Bot2`, which fails the grammar. Its
    bing and yandex rows become the refused row of 3.3. U2 therefore
    re-pins with `seam_pin_write()`, and its merge request names the cases
    that moved;
  - `.gitleaksignore` pinned the seam fixture by line (the fixture is no
    longer in the tree),
    so U2 re-checks those fingerprints after re-pinning;
- `test-reader-token-model.R`, `test-reader-limits.R`,
  `test-spec-compliance.R`, `test-engine-contract.R`,
  `test-crawler-tokens.R` and `test-resolve-matcher-profile.R`, for the
  rename, the class names and the capability invariants;
- the yandex size-line cases, which called with `preset =`;
- `test-product-token-grammar.R`, where 2.1 flips:
  - "the bounded backends keep their own refusals", whole;
  - "google and rfc9309 publish the grammar; bounded backends do not": its
    `expect_null(cap$yandex$product_token_grammar)`,
    `expect_null(cap$bing$product_token_grammar)` and
    `expect_identical(product_token_grammar_backends_v1(), c("google", "rfc9309"))`;
  - "the validator refuses a misplaced or unknown grammar": its `bounded`
    case, `cap$yandex$product_token_grammar <- "rfc9309_identifier"`
    expected to abort;
- `test-bounded-profile-conformance.R`, "BP8 near misses stay
  unsupported in the backend's own vocabulary": its out-of-grammar near
  misses (`Yandex/1.0`, `Yandex Additional Bot`, `" Yandex"`, `"Yandex "`,
  `*`, the Cyrillic `Yandeх`, `123`; on bing `Bingbot/2.0`, `bingbot2`,
  `bing bot`, `" bingbot"`, `"bingbot "`, `*`, the Cyrillic `bingbоt`,
  `123`) become the refused row of 3.3. U2 moves that half; the in-grammar
  near misses (`YandexBot`, `YandexImages`, `YandexMobileBot`,
  `YandexAccessibilityBot`, `YandexComBot`, `YandexAdditional`; `msnbot`,
  `BingPreview`, `bing`, `adidx`) keep the core's refusal until U4;
- the duplicate-rule cut test (removed by 4c723b1), "the Bing and Yandex
  matchers keep those groups apart": its last two probes, tokens
  `bingbot/2.0` (`unsupported_profile`) and `Yandex 2.0` (`not_evaluated`),
  become the refused row;
- `dev/corpus/tests/test-corpus-harness-qbxsydcf.R`, whose `grammar_ok` is TRUE on bing and
  yandex today and follows the published grammar after 2.1.

The seam pin MUST move again whenever a yandex or bing column changes, as
ROBO-wjgpdpcv's gate failure showed. U4 re-pins when the generic mode
turns the seam's foreign-token rows (`FooBot`, `Googlebot` and the others on
bing and yandex) into decisions.

## 6. The contract publication and the validator

`robots_engine_contract_v1()$agent_presets` and
`robots_engine_contract_v2()$agent_presets`, both built by
`engine_agent_presets_v1()` today, become `readers` in both accessors, built
by one function, `engine_readers_v1()`, so the two stay the same object. It
keeps the schema-revision rules of section 5. It holds:

**`readers$readers`**, one row per reader in the order of section 1. It
replaces `agent_presets_v1()`; the preset's `matcher_token` and
`group_selection` move to `readers$group_selection`.

| Column | Type | Value |
| --- | --- | --- |
| `reader` | character | the reader id |
| `robots_policy_ruleset` | character | section 1 |
| `matcher_backend` | character | section 1 |
| `default_product_token` | character | `ChatGPT-User`, `Claude-User`; NA elsewhere |
| `measured_token` | character | `ChatGPT-User`, `Claude-User`; NA elsewhere |
| `url_steps` | character | `toString(agent_preset_url_steps_v1(reader))` for chatgpt and claude; NA elsewhere, where `url_normalization` applies. The reader's own list: the facades' `url_steps` argument replaces it, and leaves this column as it is |
| `body_limit_bytes` | integer | 512000 for google, yandex, rfc9309 (since ROBO-tcgppljp), bing (since #238; observed) and chatgpt, 500000 for claude (as `policy_limit_v1()` and `agent_presets_v1()` give them) |
| `body_limit_source` | character | `google` for google and chatgpt, `bing`, `yandex`, `rfc9309`, `claude` |
| `surface` | character | the two API surfaces of `agent_presets_v1()`; NA elsewhere |
| `catch_all` | logical | since schema revision `2026-12-25.2`: whether the reader takes `catch_all = TRUE`; FALSE for chatgpt, whose crawler never reads `*` |

**`readers$group_selection`**, one row per reader × recorded token, plus one
row per reader for its unrecorded tokens, in the order of section 7: 24
rows (google 11 + 1, bing 2 + 1, yandex 2 + 1, chatgpt 1 + 1, claude 2 + 1,
rfc9309 1).

| Column | Type | Value |
| --- | --- | --- |
| `reader` | character | the reader id |
| `token_class` | character | `recorded` or `unrecorded` |
| `robots_product_token` | character | the recorded token; NA on an `unrecorded` row |
| `matcher_token` | character | the token whose group is used: `OAI-SearchBot` for ChatGPT-User, the token itself on every other recorded row; NA on an `unrecorded` row, where it is the caller's token |
| `parent_token` | character | the google parent token; NA elsewhere |
| `group_selection` | character | 2.4 |
| `group_selection_provenance` | character | 2.4 |
| `group_selection_source` | character | 4.2 |
| `measured` | character | section 7's Date cell, in `agent_preset_behaviors_v1()$measured`'s form (`YYYY-MM-DD` or `YYYY-MM-DD to YYYY-MM-DD`): `2026-11-09` on the 10 google rows, `2026-07-23 and 2026-11-16 to 2026-11-26` on bingbot, `2026-07-23` on adidxbot, `2026-11-30 and 2026-12-04` on YandexBot and Yandex, `2026-12-14 and 2026-12-17` on YandexAdditionalBot, `2026-11-13 to 2026-11-16` on ChatGPT-User, `2026-11-12 to 2026-11-13` on Claude-User, `2026-11-22` on ClaudeBot; NA on every `unrecorded` row |

**`readers$behaviors`** is `agent_preset_behaviors_v1()` with its `preset`
column renamed `reader` and its values renamed. Its tiers stay those of the
measured token.

**`readers$evidence_tiers`** is unchanged: `observed`, `inferred`,
`unmeasured`, the behavior tiers.

**`readers$group_selection_provenances`** is
`engine_group_selection_provenances_v1()`, the published value set of
`group_selection_provenance`, in this order: `documented`,
`tester_observed`, `observed`, `assumed`, `application_choice`,
`project_behavior`, and since 2026-11-29 `inferred`, appended last so the
order of the others does not move (section 10). It is separate from
`evidence_tiers`, which cannot express `assumed`, and from
`policy_provenance`. `readers$group_selection` keeps `observed` on
Claude-User and ChatGPT-User, the tier of the measured record, and gains
no row per deciding case: the result row's own tier says which case
decided it. Two checks, neither at load
time (the package has no `.onLoad`):
- **a per-call guard**, `validate_group_selection_provenance_v1()`, MUST run
  inside `evaluate_rows_v1()` over the assembled provenance vector, beside
  the `validate_matcher_status_v2()` call there, which guards
  `matcher_status` the same way on every call. A non-NA value outside the
  set aborts with class `robotstxtr_group_selection_provenance_invariant`;
- **a test** MUST check that every `readers$group_selection` row's non-NA
  provenance is in the set, for `robots_engine_contract_v1()` and
  `robots_engine_contract_v2()`. That test went with the test cutover
  (4c723b1), and no test checks it now.

**The validator (ROBO-frmysrfv)** MUST key its per-engine checks on reader
names (`google`, `bing`, `yandex`, `chatgpt`, `claude`). Nothing in
R/robots_validate.R changes in this ticket. `status_policy_phrase()` keeps
branching on ruleset names, and none is renamed.
`supported_profiles$accepted_token` keeps its meaning, the recorded tokens,
because `duplicate_rule_cut_engines()` reads it to name the engines whose
crawlers a merged group touches. A generic-mode token MUST NOT enter that
set. That settles decision 9.

## 7. The evidence table

One row per reader × recorded token. Tier is the value
`group_selection_provenance` carries, and Source the
`group_selection_source` string (4.2); Evidence is the record behind it,
and Date the exact `readers$group_selection$measured` value (section 6).

| Reader × token | Mode | Tier | Source | Evidence | Date |
| --- | --- | --- | --- | --- | --- |
| google × Googlebot-Image, Googlebot-Video, Googlebot-News, Google-InspectionTool, Google-CloudVertexBot (parent Googlebot); GoogleOther-Image, GoogleOther-Video (parent GoogleOther) | `exact_else_parent_else_wildcard` | `documented` | S1 | Google's common-crawlers page, read on that date | 2026-11-09 |
| google × AdsBot-Google, AdsBot-Google-Mobile, Mediapartners-Google | `exact_only` | `documented` | S2 | Google's special-case-crawlers page, read on that date | 2026-11-09 |
| bing × bingbot | `exact_or_suffix_else_wildcard` | `tester_observed` | S4 | robotstxtbing 0.5.0 release manifest, profile `bingbot-2026-12-26.1`; 45 of 83 accepted tester cells; the suffix forms from the B2 plans `bingbot-ua-suffix-*-v1` (ROBO-mtjcdmjm), and the dot and the digit from later tester readings no accepted cell covers (#127) | 2026-07-23, 2026-11-16 to 2026-11-26, 2026-12-12 and 2026-12-16 |
| bing × adidxbot | `exact_or_suffix_only` | `tester_observed` | S4 | the same manifest, profile `adidxbot-2026-12-26.1`; 38 of 83 cells, first dated by the evidence cutoff; the dot and the digit as for bingbot (#127) | 2026-07-23, 2026-12-12 and 2026-12-16 |
| yandex × YandexBot, Yandex | `prefix_else_wildcard` | `tester_observed` | S5 | profile `yandex-0.4.0`; corpus cases `ydx-crawler-yandexbot-*` (ROBO-hegmdbon, YDX-uawkbqtk); `Yandex` is the alias of the same profile | 2026-11-30 and 2026-12-04 |
| yandex × YandexAdditionalBot | `ranked_names_only` | `tester_observed` | S5 | the same profile; 115 of 571 corpus cases, 58 of them the selection cases of those two runs; the names and two pairs were observed, other rank combinations are the library's policy (#93) | 2026-12-14 and 2026-12-17 |
| chatgpt × ChatGPT-User → OAI-SearchBot | `exact_only` on `OAI-SearchBot` (a redirect) | `observed`; a result row's own tier is its deciding case's (section 10) | S7 | converters/openai.md, AGEN-anxylhbt: an OAI-SearchBot group binds, alone, stacked with ChatGPT-User or beside a stricter `*`; a ChatGPT-User, GPTBot or `*` group alone does not; the `*` and OAI-SearchBot cases held again on fresh hosts 2026-12-02 (ROBO-kmhnnvuf); beside an OAI-SearchBot group, a separate ChatGPT-User group neither adds nor lifts a block and `*` supplies no rules (AGEN-ypakknxh, 2026-12-07; on the strict reading, which drops the 8 API refusals of unconfirmed wording, each refused cell rests on one chat ask, which supports but does not decide it), and a `ChatGPT`, `OpenAI` or `OAI` group does not bind it (AGEN-hpjulvuu, 2026-12-07; inconclusive on the strict reading, which drops API refusals of unconfirmed wording). A group naming any other token is untested | 2026-11-13 to 2026-11-16, 2026-12-02 and 2026-12-07 |
| claude × Claude-User | `exact_else_wildcard` | `observed`; a result row's own tier is its deciding case's (section 10) | S8 | claude-blocklist.md; engine-profiles.md §5i; converters/claude-server.md "robots.txt": its own group binds (2026-10-31; 2026-11-08 on the `cl-rb2` paths its own group disallowed, in a file whose `*` group disallowed other paths), `*` binds in a file naming no group (2026-11-16); its own group overrides `*`, not merged with it, and a group naming only Claude-SearchBot, ClaudeBot, anthropic-ai or claude-web (AGEN-olwbyctv), `Claude`, `Anthropic` or `Claude-` (AGEN-hpjulvuu) does not bind it (2026-12-07, "Which groups bind Claude-User" and "Root tokens and letter case"), nor one naming only OAI-SearchBot (ROBO-kmhnnvuf K4, 2026-12-02). A sibling's group beside a `*` group, and any other token's group, are untested | 2026-11-12 to 13, 2026-12-02 and 2026-12-07 |
| claude × ClaudeBot | `exact_else_wildcard` | `assumed` | S9 | maintainer decision B, 2026-11-28; divergence: claude-blocklist.md "How ClaudeBot reads robots.txt", AGEN-sutozgdb, the crawl of that date | 2026-11-22 |
| gemini × GoogleAgent-URLContext → Google-Extended | `exact_else_wildcard` on `Google-Extended` (a redirect) | `observed`, the measured cases' tier; the rule is inferred, and a result row's own tier is its deciding case's (section 10) | S14 | rendering/google.md, "Which robots.txt group binds Gemini's fetcher" (cells by surface in robots-bindings/bindings.tsv): a `Google-Extended` group (rl266) and a `*`-only file (rl124) bind it on the Gemini app, gemini.google.com and the API (AGEN-hbazqviz), and groups naming only OAI-SearchBot and Claude-User (rl96) do not; on the API only, a lone `GoogleAgent-URLContext`, `Google-Agent` or `Google` group does not and a lower-case `google-extended` group does (rl279 to rl282, two rounds, AGEN-aukjnski); a `GoogleAgent-URLContext` group beside a `Google-Extended` group does not (news-ai-access NEWS-gdvcehug, API, 2026-11-20). A `Google-Extended` group beside a `*` group, and `*` beside groups naming other tokens, are untested | 2026-11-20 and 2026-12-08 to 2026-12-10 |

**Unrecorded tokens**, one row per reader:

| Reader × token | Mode | Tier | Source | Examples, and what the record says |
| --- | --- | --- | --- | --- |
| google × any unlisted token | `exact_else_wildcard` | `documented` | S3 | Google robots.txt spec, "Order of precedence for user agents"; e.g. bingbot, Yandex, RandomBot, ClaudeBot. Not a prediction of that crawler. |
| google × the tokens of `crawler_token_ignoring()`, such as APIs-Google and Slackbot | `exact_else_wildcard` | `application_choice` | S3 | Their operators say they ignore robots.txt, always or generally (the words and dates are in `design/crawler-token-list.md`): N10. The row is what the matcher reads for the token. Applebot and AdsBot-Google-Mobile-Apps, which another crawler's group binds, have this tier too (N12). |
| bing × any other token | `exact_else_wildcard` (generic mode) | `project_behavior` | S11 | msnbot (Bing's 2012 middle tier, contradicted, evidence-inventory row `nc-msnbot`: N4), BingPreview, Googlebot, Yandex, RandomBot. Refusal row until U4 (N6). |
| yandex × any other token | `exact_else_wildcard` (generic mode) | `project_behavior` | S12 | YandexImages and the other family robots (documented `Yandex` middle tier: N3), bingbot, Googlebot, RandomBot. Refusal row until U4 (N6). |
| chatgpt × any other token | `exact_else_wildcard` | `application_choice` | S10 | OAI-SearchBot as a caller token; GPTBot; RandomBot. URL steps and cells assumed (N5). |
| claude × any other token | `exact_else_wildcard` | `application_choice` | S10 | Claude-SearchBot; RandomBot. URL steps and cells assumed (N5). |
| rfc9309 × any | `exact_else_wildcard` | `application_choice` | S13 | RFC 9309 section 2.2.1; `design/rfc9309-matcher.md` section 5 (ROBO-tcgppljp, 2026-12-04; until then no matcher). |
| gemini × any other token | `exact_else_wildcard` | `application_choice` | S10 | Google-Extended as a caller token; Googlebot; RandomBot. No N5: only the group binding was measured on GoogleAgent-URLContext (4.3). |

Two records bear on rows labeled `application_choice` without making them
recorded tokens, because neither was measured on the reader's surface:

- **GPTBot.** Its own crawl (one burst, 2026-11-16, AGEN-vfguzdnf) obeyed
  its own group and, on files that do not name it, `*`, as Google reads it
  (converters/openai.md, "Per agent, at the end of the crawler watch"). That
  agrees with the generic mode. It is a crawler, though, not ChatGPT-User's
  surface, so the chatgpt reader's URL steps and cells stay unmeasured for
  it.
- **Claude-SearchBot.** It did not follow a `User-agent: ClaudeBot` group,
  but whether it obeys `*` or its own group was not tested
  (claude-blocklist.md, "Claude-SearchBot side finding"; 2026-11-23).

Making either a recorded token is a later decision, not part of this
ticket.

## 8. Units and the order of work

1. **U1, this spec** (docs-only, T0): `design/reader-token-model.md`. It
   needed no `inst/WORDLIST` change: the package spelling gate does not scan
   `design/`.
2. **U2, the R core**, after ROBO-wjgpdpcv (landed, !218). It owns:
   - R/engine-contract-v1.R: the `agent_preset_*` family, `agent_presets_v1()`,
     the validator and arguments, `evaluate_rows_v1()`, both facades and
     their roxygen, both schema revisions and the shared history comment,
     `engine_backend_capability_v1()`, `validate_backend_capability_v1()`,
     `validate_token_grammar_v1()`, `product_token_grammar_backends_v1()`,
     the `claude_*` family, `warn_claude_host_refused_v1()`, the
     `as_legacy_robots_decisions_v1()` roxygen, the print method, and the new
     `engine_readers_v1()`, `engine_group_selection_provenances_v1()` and
     `validate_group_selection_provenance_v1()` (section 6);
   - R/url-preprocessing-v1.R and R/resolve-matcher-profile-v1.R (the abort
     message only);
   - the regenerated man pages;
   - the tests and snapshots in section 5, BP8's out-of-grammar half
     included, plus a new test file for the matrix (removed by 4c723b1;
     `test-reader-token-model.R` holds a part of it): each reader × its own
     tokens, another engine's token and RandomBot, against a `*`-only file,
     a named-group-plus-`*` file, and Googlebot plus `*` for
     Googlebot-Image. It also covers every line of the table in 2.4 (the
     reader-less mixed pairs and `assumed_rfc9309` included), the redirect
     with its negative controls (4.3), each note's exact string and join
     order, the claude refusal note on ClaudeBot and RandomBot (3.4),
     rfc9309, the rename, the `reader` argument's type rules and the
     grammar edges;
   - NEWS.md: the bullets of 3.3;
   - `design/engine-contract-v1.md`: a "Readers" section, with "Agent
     presets" amended;
   - `design/engine-profiles.md` §5 and §5i: the anchors of 4.2. §5i's
     `#agent-presets` anchor MUST keep resolving;
   - `design/adr/0002-evaluator-url-preprocessing.md`: a dated pointer in
     its section 8, "Per-surface steps under an agent preset", saying that
     `preset`, `chatgpt_user` and `claude_user` are now `reader`, `chatgpt`
     and `claude` (2026-11-28, ROBO-bqfdoimn). The ADR's text stays as
     written.

   Under U2, bing and yandex unrecorded tokens are labeled refusal rows
   (2.3).
3. **U3, in the siblings**, under their own trackers: BING-qbleilcu (into
   BING-yhfmjkuj, robotstxtbing 0.2.0) and YDX-vmsxfcsc (into YDX-vgomfspr,
   robotstxtyandex 0.3.0). Each adds the generic mode, labeled
   `project_behavior`, and reports the mode. Each SHOULD report the selected
   group. Own-token behavior and profile revisions do not move. robotstxtr's
   `src/vendor/` is never edited directly.
4. **U4, robotstxtr's bing and yandex wiring**, after ROBO-jtsmzesl. It
   owns:
   - src/bing_binding.cpp and src/yandex_matcher_binding.cpp, plus
     cpp11 registration if routines change;
   - R/bing-native.R, R/yandex-checked-batch.R, R/match-bing-v1.R and
     R/match-yandex-v1.R: the status mapping for generic rows, and
     `group_token` if reported;
   - the `recorded_profiles` capability (3.6), and the resolver (3.5): the
     `bounded_profiles` gate in `resolve_one_matcher_profile_v1()`, the two
     new columns, the roxygen and man page;
   - `dev/corpus/harness.R` (the `resolves` column);
   - `tests/testthat/test-bounded-profile-conformance.R` (its
     `token_policy` assertions and BP8's in-grammar half; U2 moved BP8's
     out-of-grammar half) and `test-resolve-matcher-profile.R`,
     with the bing and yandex tests, and a second re-pin of the seam;
   - both integration specs' amendments (section 9);
   - its two NEWS bullets (3.3: class 5, and the `token_policy` change) and
     its schema history paragraph.

   Its tests flip the generic rows from refusal to `evaluated`, and drop
   note N6. `inst/vendor/*/MANIFEST.dcf` and `src/vendor/**` belong to
   ROBO-jtsmzesl, not U4.

## 9. Amendments this spec overrides

Each superseded text gets a dated pointer (2026-11-28, ROBO-bqfdoimn) to
this file. The text stays, struck through by the pointer, not deleted.

| Superseded text | Where it is | Who adds the pointer |
| --- | --- | --- |
| "MUST NOT … widen the supported Bing profiles beyond `bingbot`/`adidxbot`" | design/robotstxtbing-integration-v2-spec.md §1, and §5's "MUST NOT become a genuine allow or acquire wildcard/general-Bing behavior", and decision `BI-V2-TOKENS` (§19) | U4 |
| "MUST NOT … widen the supported Yandex crawler profiles beyond the standalone contract" | design/robotstxtyandex-integration-v1-spec.md §1, and §5's "MUST NOT … acquire wildcard/general-Yandex behavior", and decision `YI-V1-TOKENS` (§19) | U4 |
| "MUST keep publishing capability metadata (`matcher_capability`) that distinguishes bounded Bing semantics on the two supported profiles from Google semantics applied to an arbitrary Google-valid token" | design/robotstxtbing-integration-v2-spec.md §5 | U4, with the `recorded_profiles` change: the metadata still distinguishes Bing from Google semantics, but Bing's covers the recorded profiles plus the generic mode |
| "MUST publish capability metadata that distinguishes … bounded Yandex semantics applied only to supported Yandex profiles" | design/robotstxtyandex-integration-v1-spec.md §5 | U4, as for Bing |
| "Every other non-empty token … MUST reach `Policy::Evaluate`" / "… MUST reach `EvaluateChecked()`" | the same §5 of each spec: since U2, a token outside the grammar is refused before the core (2.1) | U2 |
| Bing §6 "MUST bind exactly these owning entry points" and "public headers only" | design/robotstxtbing-integration-v2-spec.md §6, decision `BI-V2-API` | U4, only if the generic mode is a new public entry point. It stays in the public headers, so "public headers only" holds. A binding that called private `detail::` code would break it, and this spec rules that out. |
| Yandex §6 "The integration MUST use `EvaluateChecked()`" | design/robotstxtyandex-integration-v1-spec.md §6, decision `YI-V1-API` (§19) | U4, only if the binding switches to `Policy::EvaluateToken()`. That entry point is declared in robotstxtyandex's public header `include/robotstxtyandex/policy.h` (YDX-vmsxfcsc), so §6's "public installed headers and public namespace only" holds. |
| The siblings' "other tokens unsupported" | robotstxt-cpp-bing docs/CLAIMS.md; robotstxtyandex docs/SPEC_RECONCILIATION_2026-07-17.md, SPEC_MUST_AUDIT_2026-07-17.md and docs/API.md | U3, in each sibling. U4 points the integration specs' decision rows at them. |
| ROBO-frmysrfv's "Keep Claude-User and ClaudeBot distinct in validator presets" (comment of 2026-11-26) | the tracker, ROBO-frmysrfv | The lead, as a dated comment when U2 lands, plus a sentence in engine-contract-v1.md's "Readers" section (U2). The validator still keeps the two distinct. Only the claude reader takes ClaudeBot, labeled `assumed`, with note N2. |
| ROBO-frmysrfv's "no automatic conversion of one crawler's observations into another's preset" (comment of 2026-11-27) | the tracker, ROBO-frmysrfv | The lead, in the same dated comment when U2 lands, plus the same "Readers" sentence (U2). Decision B overrides it: the claude reader applies Claude-User's URL steps, cells and parser to ClaudeBot and to any other token. The conversion is not silent: it is labeled `assumed` (ClaudeBot) or `application_choice`, with notes N2 and N5 and the refusal note of 3.4. |

The capability notes and the yandex release audit's "no support for other
Yandex crawler identities" (design/yandex-integration-release-audit.md §3)
describe the shipped 0.2.0 payload. They stay true of it, and U4 adds a
pointer where they describe the current backend.

## 10. Amendment 2026-11-29: the deciding case's tier (ROBO-wnctbqcu)

The `claude` reader labeled every Claude-User row `observed`, and the
`chatgpt` reader every ChatGPT-User row, whatever group decided the row.
Two of `exact_else_wildcard`'s answers were never observed for Claude-User:
a group naming only another crawler leaving it to `*`, and its own group
taking precedence over `*`. Both are Google's parser rules. (Both were
measured on 2026-12-07 for the scope the table gives; see the Errata.) For
ChatGPT-User a group naming a token outside the ones AGEN-anxylhbt probed
was never observed either, nor a ChatGPT-User group that names no
OAI-SearchBot beside an OAI-SearchBot group (ROBO-aqtwemee; measured
2026-12-07, see the Errata). No row may
claim `observed` unless a recorded probe covers its deciding case. No
decision changes.

**The value.** `inferred` is appended to
`engine_group_selection_provenances_v1()` (section 6); no new column is
added. It means a measured token's row whose deciding case no probe
covered, read by Google's rule. It shares its word, not its meaning, with
the behaviors' `inferred` evidence tier (`readers$evidence_tiers`): that one
labels a behavior deduced from verdicts, this one a results row whose
deciding case no probe covered.

**The rows.** The rule applies under `chatgpt`, `claude` and, since
2026-12-09, `gemini`, only to the
reader's measured token (ASCII case-insensitive), and only on a row the
matcher evaluated. ClaudeBot stays `assumed`, every other token
`application_choice`, and a row whose policy skips the matcher (a status
cell, the claude size refusal) keeps the pair's tier. The deciding case
is read from the row's `group_token`, its decision, and Google's own
parse of the body the matcher read (`robotstxtr_validation_parse_()`, on
the matcher's 512,000-byte window with each line cut at its first NUL;
under `claude`, the body after its replacement decoding of invalid UTF-8,
see the Errata), never from a second matcher pass. A `User-agent` value that is `*` alone or
before a space is global. Any other value names its leading run of
ASCII letters, `-` and `_`, as `RobotsMatcher::HandleUserAgent()` reads it,
and a value with no such run names nothing. An Allow or Disallow line ends a
group's agent lines. A global value opens a `*` group of its own only in a
group that does not also name Claude-User: stacked with Claude-User, the
matcher files the group's rules under Claude-User, so nothing overrides `*`.

| Reader × token | Deciding case | Tier | Evidence |
| --- | --- | --- | --- |
| claude × Claude-User | `group_token` Claude-User, `disallow` | `observed` | claude-server.md, 2026-10-31 and 2026-11-08 |
| claude × Claude-User | `group_token` Claude-User, `allow`, no `*` group of its own | `observed` | the same: its own group binds |
| claude × Claude-User | `group_token` Claude-User, `allow`, a `*` group of its own present | `observed` (was `inferred`, N7, to 2026-12-07) | its own group over `*`, not merged with it: claude-server.md "Which groups bind Claude-User", AGEN-olwbyctv, 2026-12-07 (rl144 API 3/3, rl147 claude.ai 1/1: `/s/`, which only `*` disallowed, fetched). Each group order ran on one surface only |
| claude × Claude-User | `group_token` `*`, no group names another token | `observed` | claude-server.md, 2026-11-16 (a file with one `*` group and no named group) |
| claude × Claude-User | `group_token` `*`, no `*` group of its own, every other named token in {Claude-SearchBot, ClaudeBot, anthropic-ai, claude-web, Claude, Anthropic, Claude-, OAI-SearchBot} | `observed` (was `inferred`, N7, to 2026-12-07) | none of those groups binds it: AGEN-olwbyctv (the four siblings, rl140-rl143 API 3/3 each, rl146 claude.ai 1/1), AGEN-hpjulvuu (`Claude`, `Anthropic`, `Claude-`, rl152-rl154 API 2/2 each), ROBO-kmhnnvuf K4 (OAI-SearchBot, 2026-12-02, 3/3). Tokens as Google's leading-run parse reads them, ASCII case-insensitive |
| claude × Claude-User | `group_token` `*`, a group names another token, and either a `*` group of its own is present or a named token is outside that set | `inferred`, N7 | no file paired a sibling's group with a `*` group, and no other token was probed: Google's rule |
| chatgpt × ChatGPT-User | `group_token` OAI-SearchBot, no group naming ChatGPT-User without OAI-SearchBot | `observed` | AGEN-anxylhbt (rl62, rl81, rl82, rl84 stacked) |
| chatgpt × ChatGPT-User | `group_token` OAI-SearchBot, a group naming ChatGPT-User and no OAI-SearchBot beside it | `observed` (was `inferred`, N8, to 2026-12-07) | converters/openai.md, AGEN-ypakknxh, 2026-12-07: only the OAI-SearchBot group's rules apply; the ChatGPT-User group neither adds a block (rl130, rl131, rl132) nor lifts one (rl133), in either order; on the strict reading, which drops the 8 API refusals of unconfirmed wording, each refused cell (rl130 and rl131 `/s/`, rl133) rests on one chat ask, which supports but does not decide it, while the fetched cells stand either way. The validation rules' C2 (rl133) and C5 (rl132, rl130) were served; C4 and C7 were not, and the reader reports `observed` on them too: the tier is the deciding case's, not the file shape's, and telling C4 and C7 from C2 and C5 would need a second matcher pass (ROBO-ljqhrlgx; follow-up ROBO-djfbrpkq) |
| chatgpt × ChatGPT-User | no group, every named token in {ChatGPT-User, GPTBot, ChatGPT, OpenAI, OAI} | `observed` | AGEN-anxylhbt (rl61, rl79, rl1, rl80, rl83); `ChatGPT`, `OpenAI` and `OAI` since 2026-12-07 (AGEN-hpjulvuu, rl148-rl150 API 2/2 each, rl156 API and chat 1/1 each), on the counted reading: the strict reading drops the 6 API refusals of unconfirmed wording and leaves the OpenAI side inconclusive, and then only rl156's one chat ask, about 80 min after the read, supports it |
| chatgpt × ChatGPT-User | no group, another token named | `inferred`, N8 | e.g. OAI-AdsBot or ChatGPT-Agent alone: untested |
| gemini × GoogleAgent-URLContext | `group_token` Google-Extended, in any case, no `*` group of its own | `observed` | rendering/google.md: rl266 on the app, the web and the API, rl282 (lower case, API), and a `GoogleAgent-URLContext` group beside it (news-ai-access, API, 2026-11-20). A `*` stacked with a `Google-Extended` line opens no `*` group, as for Claude-User |
| gemini × GoogleAgent-URLContext | `group_token` Google-Extended, a `*` group of its own present | `inferred`, N9 | untested (section 7): rl266's body has no `*` group, and no probe paired a `Google-Extended` group with one |
| gemini × GoogleAgent-URLContext | `group_token` `*`, a `*` group of its own, no group names any token | `observed` | rl124 on the app, the web and the API |
| gemini × GoogleAgent-URLContext | `group_token` `*`, no `*` group of its own, every named token in {GoogleAgent-URLContext, Google-Agent, Google, OAI-SearchBot, Claude-User} | `observed` | rl96 (OAI-SearchBot and Claude-User, all three surfaces) and rl279 to rl281 (one group each, the API only, two rounds, 2026-12-09; rl279 and rl281 again on 2026-12-10); `gemini_unbinding_tokens_v1()` |
| gemini × GoogleAgent-URLContext | `group_token` `*`, a `*` group of its own beside a group naming any token, or no `*` group and a named token outside that set | `inferred`, N9 | e.g. `*` beside a Googlebot group, or a GPTBot group alone: untested |

Under `gemini` (ROBO-vawdllds, 2026-12-09) the token whose group stacks a `*`
line is `Google-Extended`, the matcher token, not the measured one. Its
recorded `readers$group_selection` row is `observed`, the tier of the cases
above, while the rule they support is inferred: results report the deciding
case's tier, which is what bindings.tsv scores per cell. The row joined the
unreleased `2026-12-07.1`, with no new revision id.

`group_selection`, `group_selection_source` and `readers$group_selection`
are unchanged. The schema revision moves to `2026-11-29.1` in both facades
(section 5's rule: a value joins a published column's set and existing rows
change tier). That revision is unreleased, so ROBO-aqtwemee's chatgpt row
joined it without a further bump. When a probe measures a case, its row
moves back to `observed`, or the decision changes in a separate ticket.
AGEN-olwbyctv and AGEN-hpjulvuu did so on 2026-12-07 (ROBO-gcurzngy): their
rows joined the unreleased `2026-12-07.1`, with no new revision id, and
so did AGEN-ypakknxh's and AGEN-hpjulvuu's chatgpt rows (ROBO-ljqhrlgx).

## Errata

- 2026-11-28 (U2): N4 cited the nc-msnbot row as robotstxt-cpp-bing's; the row is robotstxtr's design/backend-evidence-inventory.tsv. The string is corrected above.
- 2026-11-28 (U2): §2.2's "with its own token" means a recorded token is matched by its canonical spelling from the `matcher_token` column of the contract's `readers$group_selection` table (Claude-User, ClaudeBot), as chatgpt matches OAI-SearchBot. §1 requires this, and decisions cannot differ because the matcher compares case-insensitively.
- 2026-11-29 (ROBO-wnctbqcu): §4.1's "the three selection columns describe the mode the (reader or backend, token) pair is assigned" no longer holds for `group_selection_provenance` on a measured token's matcher-decided row under `chatgpt` or `claude`; section 10 gives that row's tier. §2.2, §2.4, §4.3, §6 and §7 point to it.
- 2026-12-05 (U2, the lead's ruling): §3.5's two-class abort for a token 2.1 refuses is U4's. Until then `resolve_one_matcher_profile_v1()` aborts on such a token with `product_token_error_message_v1()`'s message and class `robotstxtr_unresolvable_matcher_profile` alone; U4 adds `robots_invalid_product_token`.
- 2026-12-07 (U4): the vendored generic-mode API is `Policy::EvaluateToken`, returning `TokenEvaluationResult{status, decision, selection}` (yandex: `match` for `decision`), `TokenSelection{profile, tier, groups}`, `SelectionTier{named, wildcard, none}` and `SelectedGroup{start_line, qualifying_user_agent_lines}`. The names U3's shared decisions of 2026-11-29 used (`basis`, tier `exact`, `line`, `declaration_lines`) did not ship. U4 binds `EvaluateToken` for every bing and yandex row, recorded tokens included, since for those it gives exactly `Evaluate`'s and `EvaluateChecked`'s status and decision.
- 2026-12-07 (U4): §3.5's recorded-token list (`bingbot`, `adidxbot`, `Yandex`, `YandexAdditionalBot`) predates ROBO-hegmdbon. The live recorded set is the capability's `supported_profiles`, which also holds `YandexBot`.
- 2026-12-07 (U4): §4.1's `group_token` on bing and yandex reads the reported tier: the caller's token as given on `named` (as `google_group_token_v1()` reads the own group), `*` on `wildcard`, NA on `none` and on every row the core did not evaluate. It names the caller's token even where the group's value is wider: under `bingbot` a `bingbot/2.0` group (B2), and under `YandexBot` a `Yandex` group (the prefix rule). It is filled on recorded rows too, so the bing and yandex pins moved only in `group_token` (the test that checked the recorded digests with it reset to NA went with 4c723b1).
- 2026-12-07 (U4): the comparator's bing and yandex `decisions` capability is `available`; `selected_group` waits on each backend's parse inventory, `not_available: ROBO-clmquwuo` (bing) and `not_available: ROBO-yvcpayax` (yandex), since `selected_group_lines` is joined from an inventory. N6 is retired, not reused. §9's pointers carry the date of this spec and say they are in force since U4.
- 2026-12-07 (U4 review): §3.5's `note` is not "today's crawler-identity hint" verbatim. That hint said the token was "not a matcher-profile selector", but such a token now resolves, so the note says it is not a recorded profile and that the generic mode decides it, `exact_else_wildcard` as `project_behavior`; on yandex it ends with N3's caveat (4.3), the `Yandex` middle tier the generic mode skips.
- 2026-12-07 (ROBO-gcurzngy): AGEN-olwbyctv and AGEN-hpjulvuu measured two of section 10's `inferred` Claude-User cases. Its own group allowing beside a `*` group is `observed`, and so is `*` (no group) in a file with no `*` group of its own whose other groups name only Claude-SearchBot, ClaudeBot, anthropic-ai, claude-web, Claude, Anthropic, Claude- or OAI-SearchBot (K4, 2026-12-02). A sibling's group beside a real `*` group stays `inferred`: no file paired them. N7 (§4.3), §2.2, §7 and section 10's table are updated in place; the change joins the unreleased `2026-12-07.1`. No decision moved.
- 2026-12-07 (ROBO-ljqhrlgx): AGEN-ypakknxh measured the chatgpt case ROBO-aqtwemee made `inferred`: beside an OAI-SearchBot group, a separate ChatGPT-User group neither adds nor lifts a block, so that row is `observed`. By the maintainer's choice (a), the whole deciding case is `observed`, although the C4 and C7 layouts of `design/ai-reader-validation-rules.md` §3.1 were not served; the parked follow-up ROBO-djfbrpkq would probe them. AGEN-hpjulvuu adds `ChatGPT`, `OpenAI` and `OAI` to the tokens whose group alone leaves ChatGPT-User with no group (`observed`), on the counted reading only. N8 (§4.3), §2.2, §7 and section 10's table are updated in place; the change joins the unreleased `2026-12-07.1`. No decision moved.
- 2026-12-08 (ROBO-gjhhpmaf): the `claude` reader reads a body that is not valid UTF-8 after replacement decoding, each invalid sequence as U+FFFD (AGEN-jigjrqep, 2026-12-07 and 2026-12-08, 4 of 4 files). Section 10's deciding case is read from that decoded body, the one the matcher reads, and no longer from Google's parse of the raw bytes: after a partial byte-order mark Claude-User loses line 1, so a group named only there neither decides a row nor counts as a named token. The table's rows are unchanged and apply to the decoded body as they do to any other; no new case is `observed`. The `chatgpt` reader and every other reader keep the raw bytes. The change joins the unreleased `2026-12-07.1`. Decisions moved on `claude` rows whose body is not valid UTF-8, and only there.
