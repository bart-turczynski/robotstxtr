# The reader × token model (ROBO-bqfdoimn)

Status: specification, 2026-11-28. Units U2 (the R core) and U4 (the bing
and yandex wiring) implement from it, and the sibling issues BING-qbleilcu
(robotstxt-cpp-bing) and YDX-vmsxfcsc (robotstxtyandex) cite it. It settles
the open decisions of ROBO-bqfdoimn as the maintainer answered them on
2026-11-28 (decisions A, B and C on the ticket). Code claims were checked
against origin/main 6e6cbb7, which includes ROBO-wjgpdpcv (MR !218).
Agent-view evidence was read at agent-view-research origin/main df6d72f.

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
cells, the size cell and the URL steps. There are six.

| Reader | `robots_policy_ruleset` | `matcher_backend` | URL steps | Status and size cells | Matcher |
| --- | --- | --- | --- | --- | --- |
| `google` | `google` | `google` | `url_normalization` as given (default `rfc3986`) | the google ruleset (`engine_policy_revisions_v1()["google"]`), 512,000-byte window | `match_google_batch_v1()` |
| `bing` | `bing` | `bing` | `url_normalization` as given | the bing ruleset (`bing-documentation-gap-2026-07-17`) | `match_bing_v1()` |
| `yandex` | `yandex` | `yandex` | `url_normalization` as given | the yandex ruleset (`yandex-robots-policy-2026-11-28`) | `match_yandex_v1()` |
| `rfc9309` | `rfc9309` | `rfc9309` | `url_normalization` as given | the rfc9309 ruleset | none |
| `chatgpt` | `google` | `google` | fixed: `agent_preset_url_steps_v1()`'s ChatGPT steps | `agent_preset_policy_table_v1()`; Google's 512,000-byte window, labeled as Google's | `match_google_batch_v1()` |
| `claude` | `google` | `google` | fixed: `agent_preset_url_steps_v1()`'s Claude steps | `agent_preset_policy_table_v1()`; the whole-host refusal over 500,000 bytes (`claude_size_refused_v1()`) | `match_google_batch_v1()` |

`chatgpt` and `claude` are today's presets renamed: `chatgpt_user` becomes
`chatgpt` and `claude_user` becomes `claude`. Their behavior does not
change.

**rfc9309 has no matcher.** `engine_matcher_registry_v1()` registers it as
`capability_unavailable`, with no callable. Every row it reaches
returns `matcher_status = "capability_unavailable"`. "Any token" holds for
it only vacuously: the token passes the grammar screen and no group is
ever selected. An rfc9309 row MUST NOT be routed to another matcher.

## 2. Tokens and group selection

### 2.1 Any token, screened

Every reader MUST accept any product token that passes the RFC 9309
identifier screen (`product_token_in_grammar_v1()`: one or more ASCII
letters, `_` or `-`; section 2.2.1). The screen MUST apply on every reader,
bing and yandex included. Today `product_token_grammar_backends_v1()`
screens on google and rfc9309 only, so the bing and yandex cores receive
every non-empty token. Every recorded token below already passes the
screen, so screening every token on every reader changes only
unrecorded tokens. That settles decision 5.

A token the screen refuses takes the existing input-invalid path
(`product_token_error_message_v1()`, `reason = "input_invalid"`), before
any fetch. An NA or empty token stays input-invalid, as today. A token with
a byte outside ASCII, a latin1 byte, invalid UTF-8, a NUL, a `/`, a digit,
a space or `*` is refused on every reader before it reaches a core.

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
- `exact_else_parent_else_wildcard`: the token's own groups, else the
  parent token's, else `*`. Google only.

**google.** Its parent table, `google_crawler_tokens_v1()`, all labeled
`documented`:

- seven rows in `exact_else_parent_else_wildcard`. Googlebot-Image,
  Googlebot-Video, Googlebot-News, Google-InspectionTool and
  Google-CloudVertexBot fall back to Googlebot. GoogleOther-Image and
  GoogleOther-Video fall back to GoogleOther;
- four rows in `exact_only`: AdsBot-Google, AdsBot-Google-Mobile,
  Mediapartners-Google and APIs-Google.

The table applies where `google_crawler_layered_v1()` holds: the google
ruleset with the google backend, so the `google` reader and a call that
gives `google` / `google` without a reader. It does not apply under
`chatgpt` or `claude`, as today (`agent_preset_matcher_v1()` sets no parent).

**bing.** `bingbot` in `exact_else_wildcard` and `adidxbot` in `exact_only`,
both `tester_observed` (`bing_supported_profiles_v1()`).

**yandex.** `Yandex` in `exact_else_wildcard` and `YandexAdditionalBot` in
`exact_only`, both `tester_observed` (`yandex_supported_profiles_v1()`).

Two changes inside 0.4.0 move the bing and yandex rows. Both arrive through
ROBO-jtsmzesl, the single batched re-vendor:

- **ROBO-mtjcdmjm (Bing, tester class 3).** The `bingbot` profile also
  selects a group whose value reads `bingbot/2.0`, `bingbot 2.0` or
  `bingbot*` (design/backend-evidence-inventory.tsv row `ed-03-bing`,
  captured 2026-11-16). The mode name stays `exact_else_wildcard`, but the
  value comparison inside the core widens for `bingbot` only.
- **ROBO-hegmdbon (Yandex).** The yandex profile selects groups as the main
  indexing robot does: a group whose value is a case-insensitive prefix of
  `YandexBot/3.0`, at least `Yandex`, the longest value winning, with
  `YandexBot` accepted as the robot name (tester 2026-11-19; row
  `ydx-prefix-selection`; YDX-uawkbqtk). The profile name is still open on
  YDX-uawkbqtk, so this spec does not fix the recorded yandex rows after the
  re-vendor. U4 publishes the rows `supported_profiles` carries then. A
  prefix mode MUST get its own value in
  `supported_profile_selection_modes_v1()`, never `exact_else_wildcard`.

The generic mode in 2.3 MUST NOT inherit either widening. A tolerance
recorded for one vendor token stays with that token.

**The documented middle tiers.** `design/engine-profiles.md` §5 documents
Yandex as "specific Yandex robot entry > `Yandex` > `*`", and Bing as
"`bingbot` > `msnbot` > `*`" (2012). Neither middle tier is a recorded
profile:

- the Bing contract dropped msnbot from scope (robotstxt-cpp-bing
  docs/DECISIONS.md, 2026-07-19; evidence-inventory row `nc-msnbot`,
  `contradicted-claim`);
- no Yandex family robot other than `YandexAdditionalBot` has a profile.

A Yandex family token such as `YandexImages`, and `msnbot` on bing, are
therefore unrecorded tokens (2.3). They get the generic mode. This spec
adds no umbrella mode such as `exact_else_umbrella_else_wildcard` in 0.4.0.
Their `group_note` MUST name the documented tier the generic mode does not
model (4.3). That settles decision 6.

**chatgpt.** `ChatGPT-User` obeys the `OAI-SearchBot` group: `exact_only`
on the matcher token `OAI-SearchBot`, so its own group, `*` and GPTBot
never bind it. Tier `observed`, from agent-view-research converters/openai.md,
"ChatGPT-User obeys a robots.txt group naming OAI-SearchBot": first seen
2026-11-13, verified 2026-11-15 to 16 (AGEN-anxylhbt). This is a
**redirect**: the group used is not the token's own. It MUST be reported
as one (4.2).

**claude.** Two recorded tokens:

- `Claude-User` in `exact_else_wildcard`, `observed`
  (access-and-blocklists/claude-blocklist.md; probes of 2026-11-12 to 13;
  `design/engine-profiles.md` §5i);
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
  three classes (4.3). That settles decision 7.

### 2.3 Unrecorded tokens

A token a reader has no record for selects as follows.

- **google:** Google's documented algorithm (own group, else `*`, the
  groups never combined), labeled `documented`. Its source is Google's
  robots.txt spec, "Order of precedence for user agents". The capability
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
- **rfc9309:** no selection, since there is no matcher (1).

**Until ROBO-jtsmzesl lands**, the bing and yandex cores still refuse an
unrecorded token. Such a row MUST be a labeled refusal row, not an abort:
- its matcher outcome stays what the core returns today: bing
  `unsupported_profile` / `robots_unsupported_profile`, yandex
  `not_evaluated` / `unsupported_product_token` /
  `robots_unsupported_product_token`;
- its selection columns already read `exact_else_wildcard` /
  `project_behavior`;
- its `group_note` says the generic mode arrives with ROBO-jtsmzesl.

`engine_matcher_status_set_v2()` keeps `unsupported_profile` even once no
row reaches it, since the status-set order MUST NOT change
(`validate_matcher_status_v2()`).

**Other readers' behaviors apply to every token.** A reader's URL steps and
status and size cells apply to any token it is given. Those of `chatgpt`
and `claude` were measured on ChatGPT-User and Claude-User only. For any
other token they are `assumed`, and the row says so in `group_note` (4.3).
The published behaviors table keeps its tiers for the measured token (6).

## 3. The API

### 3.1 The `reader` argument

Both facades, `robots_evaluate_text_v1()` and `robots_evaluate_url_v1()`,
take `reader = NULL`. It **replaces** `preset`, which was never released
(DESCRIPTION 0.3.1.9000; the preset bullets sit under the development
version in NEWS.md). Nothing is deprecated. `preset` is removed, so a call
that passes it fails as R fails an unused argument.

`reader` takes `"google"`, `"bing"`, `"yandex"`, `"rfc9309"`, `"chatgpt"` or
`"claude"`. Any other value, including `"chatgpt_user"` and `"claude_user"`,
MUST abort with class `robotstxtr_invalid_reader`, naming the valid values.
That class replaces `robotstxtr_invalid_preset` (`validate_agent_preset_v1()`).

**Fill, or agree, or abort.** A reader fills each argument the caller left
out, as `agent_preset_arguments_v1()` does today:
- `robots_policy_ruleset` and `matcher_backend` take the values in the table
  in section 1;
- under `chatgpt` and `claude`, a missing `robots_product_token` defaults to
  `ChatGPT-User` and `Claude-User`. Every other reader requires the token.

An argument the caller gives MUST agree with the reader: the ruleset and
the backend, compared ASCII case-insensitively against the reader's.
Anything else MUST abort with class `robotstxtr_reader_conflict`, which
replaces `robotstxtr_preset_conflict`. The presets are not folded into
`robots_policy_ruleset` (decision C).

Two departures from today's presets:

- **The token is free.** Under `chatgpt` and `claude` any token passing 2.1
  is accepted. Today `agent_preset_arguments_v1()` aborts on any token but
  the preset's. The reader's URL steps and cells apply to it, and 2.2 and
  2.3 select its group.
- **`url_normalization` depends on the reader.** Under `chatgpt` and
  `claude` it MUST be left out, as today, since their URL steps replace it.
  Giving it aborts with `robotstxtr_reader_conflict`. Under `google`,
  `bing`, `yandex` and `rfc9309` the caller may give it, with the same
  default, `"rfc3986"`.

### 3.2 Without a reader

`reader = NULL`, the default, MUST leave today's calls unchanged:
- `robots_policy_ruleset` and `matcher_backend` stay required and
  independent (ADR 0001; the contract's independent axes);
- a call that gives only `robots_policy_ruleset` fails as it does today,
  because R reports the missing `matcher_backend` argument;
- no new condition class is added for it, and no reader is inferred from
  the ruleset.

The selection columns are filled from the backend, the ruleset and the
token, as for the matching reader. `reader` is NA.

A call with `reader = "google"` and one with `google` / `google` and no
reader MUST return identical rows apart from `reader`. The same holds for
bing, yandex and rfc9309.

### 3.3 The rename

The rename `chatgpt_user` to `chatgpt` and `claude_user` to `claude` covers:
- `agent_preset_ids_v1()` and the `switch()` labels in
  `agent_preset_url_steps_v1()`;
- `claude_size_refused_v1()`'s `identical(preset, "claude_user")` check;
- the internal URL modes in R/url-preprocessing-v1.R (its header comment,
  the `identical(preset, "claude_user")` check in `agent_unmeasured_v1()`,
  and the mode names `agent_matcher_urls_v1()` and `agent_matcher_url_v1()`
  receive);
- the behaviors table's `preset` column (`agent_preset_behaviors_v1()`);
- the `warn_claude_host_refused_v1()` message, which MUST name
  `reader = "claude"`.

The warning class `robotstxtr_claude_host_refused` stays. So does the
policy reason `claude_file_over_500000_bytes`, which names the file, not
the preset.

### 3.4 The resolver

`robots_resolve_matcher_profile_v1()` aborts with
`robotstxtr_unresolvable_matcher_profile` on any unaccepted token on a
`bounded_profiles` backend (`resolve_one_matcher_profile_v1()`). While the
cores refuse unrecorded tokens (U2), it MUST keep aborting, since a row
for that token would come back undecided. Its message SHOULD add that the
generic mode arrives with ROBO-jtsmzesl.

From U4 on, it MUST return a row instead:
- the published profile columns are NA;
- the new columns `group_selection = "exact_else_wildcard"` and
  `group_selection_provenance = "project_behavior"`;
- a `note` column keeps today's "crawler identity, not a selector" hint
  (`resolve_profile_looks_like_crawler()`).

Its `try(... "yandex", "YandexBot")` example changes with ROBO-hegmdbon,
which makes `YandexBot` accepted. That settles decision 8.

### 3.5 The capability

From U4 on, the bing and yandex `token_policy` becomes `recorded_profiles`:
a published set of recorded tokens with a generic fallback. It replaces
`bounded_profiles`.

`supported_profiles` keeps its columns and its meaning: the recorded
tokens, and nothing else. `validate_backend_capability_v1()` changes to:
- require the profile fields on `recorded_profiles`;
- require `product_token_grammar` on every backend, which
  `validate_token_grammar_v1()` today forbids on a bounded backend. U2 makes
  this change, with 2.1.

The bing and yandex capability notes MUST stop saying the backend "never
generalizes to arbitrary tokens". They MUST say instead that an unrecorded
token gets the core's generic mode as project behavior.

## 4. The output

### 4.1 New columns

`results` gains five character columns, placed after `group_token`:

| Column | Values | NA when |
| --- | --- | --- |
| `reader` | `google`, `bing`, `yandex`, `rfc9309`, `chatgpt`, `claude` | no `reader` was given |
| `group_selection` | `exact_else_wildcard`, `exact_only`, `exact_else_parent_else_wildcard`, and from U4 the prefix mode ROBO-hegmdbon names | the backend is rfc9309, or the row is input-invalid (no URL, or a token refused by 2.1) |
| `group_selection_provenance` | `documented`, `tester_observed`, `observed`, `assumed`, `application_choice`, `project_behavior` | the same rows as `group_selection` |
| `group_selection_source` | a URL, an agent-view-research path, an issue id, or a `design/engine-profiles.md#anchor` | the same rows as `group_selection` |
| `group_note` | plain words (4.2, 4.3); several notes joined by `"; "` | no note applies |

The three selection columns describe the mode the reader assigns to the
(reader, token) pair. They are set even when the policy never reaches the
matcher (an `allow_all` cell) or the core refuses the token (2.3). What was
actually used is `group_token`'s job.

**`group_token` keeps its meaning:** the group that decided the row.
Today `google_group_token_v1()` reads the native `GroupKind`, and under
chatgpt it already reads `"OAI-SearchBot"`. On bing and yandex it stays NA,
since neither core reports a group. U4 SHOULD fill it if the generic-mode
API returns the selected group. U3 SHOULD ask for that in the same sibling
change.

A source that names a robotstxtr design section MUST use a
`design/engine-profiles.md#anchor` string, so `scripts/check-policy-anchors.R`
checks it. U2 adds the anchors.

### 4.2 The redirect note

On a chatgpt row whose token is ChatGPT-User (ASCII case-insensitive),
`group_note` MUST read:

> ChatGPT-User obeys the OAI-SearchBot group, never its own or `*`
> (observed, agent-view-research converters/openai.md, 2026-11-13 to 16)

The note is keyed on the caller's token, and it is set whether or not the
file has an `OAI-SearchBot` group. When it has none, the row is allowed,
`group_token` is NA, and the note still says why.

### 4.3 The other notes

Each note is one plain sentence, set only on the rows named:

- **ClaudeBot under claude.** ClaudeBot's own crawl left Google's parser on
  three recorded classes: a `Crawl-delay` line ending stacked `User-agent`
  lines, a group named `ClaudeBot/1.0`, and `DisallowAITraining` (rl51, rl53,
  rl59; observed 2026-11-22, AGEN-sutozgdb). This reader applies
  Claude-User's parser to it (assumed).
- **Measured elsewhere.** On a chatgpt or claude row whose token is neither
  ChatGPT-User nor Claude-User, the note says that the reader's URL steps
  and status and size cells were measured on ChatGPT-User or Claude-User and
  are assumed for this token.
- **A documented middle tier.** On a yandex row for a Yandex family token
  (one starting `Yandex`, ASCII case-insensitive, and not recorded), the
  note says that Yandex documents a `Yandex` tier between the robot's own
  group and `*`, which this mode does not model. On a bing row for
  `msnbot`, it says the same of Bing's 2012 `msnbot` tier.
- **Generic mode not yet available.** On a bing or yandex row refused under
  2.3, the note says that the core's generic token mode arrives with
  ROBO-jtsmzesl.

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

## 5. Revisions

- `engine_schema_revision_v1()` and `engine_schema_revision_v2()` MUST bump
  together: the facades share the results schema. Both read `2026-11-28.2`
  at 6e6cbb7, and ROBO-wjgpdpcv bumped neither. The new id is the next free
  one on the day U2 lands (`2026-11-28.3` on 2026-11-28, else
  `<date>.1`). Each history comment above those two functions gains one
  paragraph naming the argument, the rename, the five columns and the
  grammar screen.
- No policy revision moves (`engine_policy_revisions_v1()`). No status cell
  changes, and the yandex policy revision already moved with ROBO-wjgpdpcv.
- The bing and yandex matcher revisions (`bing_matcher_revision_v1()`,
  `yandex_matcher_revision_v1()`) move only with the ROBO-jtsmzesl
  re-vendor, never in U2.

**What U2 moves:**

- `tests/testthat/test-engine-contract-v1-unowhvjx.R`, the revision
  assertions;
- `tests/testthat/_snaps/engine-contract-v1-unowhvjx.md`, the three print
  headers that read `[2026-11-28.2]`, plus any `Group note:` line;
- the matcher seam pin, in two parts:
  - `seam_new_columns` in `helper-matcher-seam-pin-bukqpjli.R` gains the
    five columns, so the digests leave them out;
  - the pin then moves only where an existing column changes. It does: the
    edge-case manifest uses the token `Bot2`, which fails the grammar. Its
    bing and yandex rows go from a core non-decision to `input_invalid`
    under 2.1. U2 therefore re-pins with `seam_pin_write()`, and its merge
    request names the cases that moved;
  - `.gitleaksignore` pins `fixtures/matcher-seam-pin-bukqpjli.csv` by line,
    so U2 re-checks those fingerprints after re-pinning;
- `test-agent-presets-uyfryhlz.R`, `test-claude-size-refusal-osdvlmma.R`,
  `test-capability-boundary-mhzmembp.R`, `test-crawler-tokens-fbbmvbob.R`
  and `test-resolve-matcher-profile-nvuwpktu.R`, for the rename, the class
  names and the capability invariants.

The seam pin MUST move again whenever a yandex or bing column changes, as
ROBO-wjgpdpcv's gate failure showed. U4 re-pins when the generic mode
turns the seam's foreign-token rows (`FooBot`, `Googlebot` and the others on
bing and yandex) into decisions.

**What U2 adds:** a pin of today's output, before any source change. It
digests the results of today's supported pairs, restricted to today's
column set:
- google × Googlebot, Googlebot-Image, AdsBot-Google and RandomBot;
- bing × bingbot and adidxbot;
- yandex × Yandex and YandexAdditionalBot;
- `preset = "chatgpt_user"` × ChatGPT-User and `"claude_user"` × Claude-User,
  which must equal `reader = "chatgpt"` and `"claude"`.

Every one of those digests MUST hold after U2. The ticket's acceptance
criterion is that output is unchanged apart from the new columns and the
renamed presets.

## 6. The contract publication and the validator

`robots_engine_contract_v1()$agent_presets` becomes `readers`. It keeps the
schema-revision rules of section 5:

- `readers$readers` has one row per reader: its ruleset, backend, default
  token (NA except chatgpt and claude), URL steps, body limit and limit
  source, surface, and `measured_token` (ChatGPT-User, Claude-User, NA
  elsewhere). It replaces `agent_presets_v1()`;
- `readers$behaviors` is `agent_preset_behaviors_v1()` with its `preset`
  column renamed `reader`. Its tiers stay those of the measured token;
- `readers$evidence_tiers` is unchanged;
- `readers$group_selection` is the evidence table of section 7, one row per
  reader × recorded token, plus one row per reader for unrecorded tokens.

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
`group_selection_provenance` carries.

| Reader × token | Mode | Tier | Source | Date |
| --- | --- | --- | --- | --- |
| google × Googlebot-Image, Googlebot-Video, Googlebot-News, Google-InspectionTool, Google-CloudVertexBot (parent Googlebot); GoogleOther-Image, GoogleOther-Video (parent GoogleOther) | `exact_else_parent_else_wildcard` | `documented` | developers.google.com crawlers-fetchers/google-common-crawlers (`google_crawler_tokens_v1()$source`) | read 2026-11-09 |
| google × AdsBot-Google, AdsBot-Google-Mobile, Mediapartners-Google, APIs-Google | `exact_only` | `documented` | crawlers-fetchers/google-special-case-crawlers | read 2026-11-09 |
| bing × bingbot | `exact_else_wildcard` | `tester_observed` | robotstxtbing 0.1.0 release manifest, profile `bingbot-2026-07-23.1`; 29 of 57 accepted tester cells (design/bing-integration-release-audit.md) | cutoff 2026-07-23; value comparison widens with ROBO-mtjcdmjm |
| bing × adidxbot | `exact_only` | `tester_observed` | the same manifest, profile `adidxbot-2026-07-23.1`; 28 of 57 cells | cutoff 2026-07-23 |
| yandex × Yandex | `exact_else_wildcard` | `tester_observed` | profile `yandex-0.1.0`; conformance corpus, 119 of 140 cases (design/yandex-integration-release-audit.md §3); Yandex's user-agent page documents the tier | 2026-07-17; becomes the YandexBot/3.0 prefix rule with ROBO-hegmdbon (tester 2026-11-19) |
| yandex × YandexAdditionalBot | `exact_only` | `tester_observed` | the same profile; 21 of 140 cases | 2026-07-17 |
| chatgpt × ChatGPT-User → OAI-SearchBot | `exact_only` on `OAI-SearchBot` (a redirect) | `observed` | agent-view-research converters/openai.md, AGEN-anxylhbt | 2026-11-13 to 16 |
| claude × Claude-User | `exact_else_wildcard` | `observed` | access-and-blocklists/claude-blocklist.md; engine-profiles.md §5i | 2026-11-12 to 13 |
| claude × ClaudeBot | `exact_else_wildcard` | `assumed` | maintainer decision B, 2026-11-28; divergence: claude-blocklist.md "How ClaudeBot reads robots.txt", AGEN-sutozgdb | crawl of 2026-11-22 |
| rfc9309 × any | none: no matcher | none | `engine_matcher_registry_v1()`, `capability_unavailable` | — |

**Unrecorded tokens**, one row per reader:

| Reader × token | Mode | Tier | Examples, and what the record says |
| --- | --- | --- | --- |
| google × any unlisted token | own group, else `*` | `documented` | Google robots.txt spec, "Order of precedence for user agents"; e.g. bingbot, Yandex, RandomBot, ClaudeBot. Not a prediction of that crawler. |
| bing × any other token | `exact_else_wildcard` (generic mode) | `project_behavior` | msnbot (Bing's 2012 middle tier, dropped from the Bing contract: note), BingPreview, Googlebot, Yandex, RandomBot. Refusal row until ROBO-jtsmzesl. |
| yandex × any other token | `exact_else_wildcard` (generic mode) | `project_behavior` | YandexImages and the other family robots (documented `Yandex` middle tier: note), YandexBot until ROBO-hegmdbon, bingbot, Googlebot, RandomBot. Refusal row until ROBO-jtsmzesl. |
| chatgpt × any other token | `exact_else_wildcard` | `application_choice` | OAI-SearchBot as a caller token; GPTBot; RandomBot. URL steps and cells assumed (note). |
| claude × any other token | `exact_else_wildcard` | `application_choice` | Claude-SearchBot; RandomBot. URL steps and cells assumed (note). |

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

1. **U1, this spec** (docs-only, T0): `design/reader-token-model.md` and
   `inst/WORDLIST`.
2. **U2, the R core**, after ROBO-wjgpdpcv (landed, !218). It owns:
   - R/engine-contract-v1.R: the `agent_preset_*` family, `agent_presets_v1()`,
     the validator and arguments, `evaluate_rows_v1()`, both facades and
     their roxygen, both schema revisions and their history comments,
     `engine_backend_capability_v1()`, `validate_backend_capability_v1()`,
     `validate_token_grammar_v1()`, `product_token_grammar_backends_v1()`,
     the `claude_*` family, `warn_claude_host_refused_v1()`, the
     `as_legacy_robots_decisions_v1()` roxygen and the print method;
   - R/url-preprocessing-v1.R and R/resolve-matcher-profile-v1.R (the abort
     message only);
   - the regenerated man pages;
   - the tests and snapshots in section 5, plus a new
     `test-reader-token-bqfdoimn.R` for the matrix: each reader × its own
     tokens, another engine's token and RandomBot, against a `*`-only file,
     a named-group-plus-`*` file, and Googlebot plus `*` for
     Googlebot-Image. It also covers the redirect with its negative
     control, rfc9309, the rename and the grammar edges;
   - NEWS.md: the two preset bullets become one reader bullet;
   - `design/engine-contract-v1.md`: a "Readers" section, with "Agent
     presets" amended;
   - `design/engine-profiles.md` §5 and §5i: the new anchors. §5i's
     `#agent-presets` anchor MUST keep resolving, or
     `agent_preset_policy_source_v1()` moves with it.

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
   - the `recorded_profiles` capability and the resolver's row (3.4,
     3.5);
   - both integration specs' amendments (section 9);
   - the bing and yandex tests, and a second re-pin of the seam.

   Its tests flip the generic rows from refusal to `evaluated`.
   `inst/vendor/*/MANIFEST.dcf` and `src/vendor/**` belong to ROBO-jtsmzesl,
   not U4.

## 9. Amendments this spec overrides

Each superseded text gets a dated pointer (2026-11-28, ROBO-bqfdoimn) to
this file. The text stays, struck through by the pointer, not deleted.

| Superseded text | Where it is | Who adds the pointer |
| --- | --- | --- |
| "MUST NOT … widen the supported Bing profiles beyond `bingbot`/`adidxbot`" | design/robotstxtbing-integration-v2-spec.md §1, and §5's "MUST NOT become a genuine allow or acquire wildcard/general-Bing behavior", and decision `BI-V2-TOKENS` (§19) | U4 |
| "MUST NOT … widen the supported Yandex crawler profiles beyond the standalone contract" | design/robotstxtyandex-integration-v1-spec.md §1, and §5's "MUST NOT … acquire wildcard/general-Yandex behavior", and decision `YI-V1-TOKENS` (§19) | U4 |
| "Every other non-empty token … MUST reach `Policy::Evaluate`" / "… MUST reach `EvaluateChecked()`" | the same §5 of each spec: since U2, a token outside the grammar is refused before the core (2.1) | U2 |
| Bing §6 "MUST bind exactly these owning entry points" and "public headers only" | design/robotstxtbing-integration-v2-spec.md §6, decision `BI-V2-API` | U4, only if the generic mode is a new public entry point. It stays in the public headers, so "public headers only" holds. A binding that called private `detail::` code would break it, and this spec rules that out. |
| The siblings' "other tokens unsupported" | robotstxt-cpp-bing docs/CLAIMS.md; robotstxtyandex docs/SPEC_RECONCILIATION_2026-07-17.md, SPEC_MUST_AUDIT_2026-07-17.md and docs/API.md | U3, in each sibling. U4 points the integration specs' decision rows at them. |
| ROBO-frmysrfv's "Keep Claude-User and ClaudeBot distinct" (2026-11-26) | the tracker, ROBO-frmysrfv | The lead, as a dated comment when U2 lands, plus a sentence in engine-contract-v1.md's "Readers" section (U2). The validator still keeps the two distinct, and one crawler's observations are never converted into the other's checks. Only the claude reader takes ClaudeBot, labeled `assumed`. |

The capability notes and the yandex release audit's "no support for other
Yandex crawler identities" (design/yandex-integration-release-audit.md §3)
describe the shipped 0.2.0 payload. They stay true of it, and U4 adds a
pointer where they describe the current backend.
