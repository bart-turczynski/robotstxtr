# Engine-aware robots evaluation contract v1

- Contract ID: `robotstxtr.engine-aware/v1`
- Schema revision: `2027-01-01.3`
- First package release: `robotstxtr 0.2.0`
- Normative policy source: [`engine-profiles.md`](engine-profiles.md)

This is the released integration contract for sitemapr and sitemap-validator.
It turns the accepted engine-profile design into an additive API without
changing the four legacy functions or their result schemas.

## Entry points

`robots_evaluate_text_v1()` evaluates a caller-supplied body.
`robots_evaluate_url_v1()` acquires `/robots.txt` and evaluates it. Both require
an explicit `robots_policy_ruleset` and an explicit `matcher_backend`; neither
axis defaults to Google or to the other axis, except that a `reader` fills
both (see "Readers"). `robots_product_token` controls robots group
selection. `fetch_user_agent` controls only the HTTP request and is recorded
separately.

`robots_engine_contract_v1()` publishes the contract/schema revisions, policy
and matcher revisions, capability states, complete status-policy table, and
sibling compatibility ranges as data.

The return class is `robots_engine_decisions_v1`, a list with:

- `results`: one row per requested URL, in input order;
- `evidence`: one row per acquired or supplied robots source, with list columns
  for the reopened address ranges, ordered redirect hops and exact stored body
  bytes;
- `contract`: the value returned by `robots_engine_contract_v1()`.

Each result expands and persists the ruleset, ruleset revision, matcher backend,
matcher revision, robots product token, HTTP User-Agent, acquisition byte/time
limits (the connect timeout as `acquisition_connect_timeout_seconds`), redirect
limit, SSRF and HTTPS-downgrade guards, and engine body limit.
It then reports `evidence_status`, `policy_status`, `policy_action`, policy
reason/provenance/source, `policy_note` (set only on a `claude` reader
whole-host refusal, `policy_action = "disallow_all"`, in plain words; `NA` on
every other row), `matcher_availability`, `matcher_status`, the optional
`url_decision`, and a final reason. A missing `url_decision` is intentional and
must not be coerced to allow or deny.

## Safety level

Schema revision `2026-11-08.1` (ADR 0001, ROBO-pezlychx) adds `safety_level` to
`robots_evaluate_url_v1()` and to the three legacy functions that fetch
(`robots_fetch()`, `allowed_by_robots_url()`, `robots_validate_url()`). It
decides what the fetch may do on the network and is independent of
`robots_policy_ruleset`; neither defaults from the other. The contract
publishes the value set as `safety_levels`: `strict`, the default, and
`crawler`. `strict` is the acquisition of every earlier revision, unchanged.
`crawler` follows an `https` to `http` redirect as an ordinary hop within the
redirect budget (ROBO-lwdxzdhw). Every address the guard refuses is still
refused, never dialed, and keeps `fetch_outcome = ssrf_blocked` and its code in
`safety_block_reason` at both levels; under `crawler` an address-class refusal
is recorded as `evidence_status = unreachable_local` (schema revision
`2026-11-11.1`, ROBO-jqwukcog), while a URL-shape refusal stays
`safety_refused`. So does a `6to4`, `teredo` or `isatap` refusal
(ROBO-aoslfvnx): ssrfr refuses 6to4 and Teredo whatever IPv4 they wrap,
because their reachability is unknown, and ISATAP around a private IPv4 even
under a global prefix that a site's ISATAP router routes publicly, so the code
says nothing about whether the target is internal, and robotstxtr does not
unwrap the IPv4 to find out. The change moves those rows between two existing
statuses and touches no enum, column or policy-table cell, so neither the
schema revision nor a policy revision moves. Any other `safety_level` value is a
call-level error of class `robotstxtr_invalid_safety_level`. The levels and
the classes of refusal are defined in [`engine-profiles.md`](engine-profiles.md)
§3a.

The evidence frame gains two columns. `safety_level` (character) is the level a
source was fetched under. `fetch_allow_ranges` (a list column) holds the CIDR
ranges the caller passed in that argument, as passed (`character()` by
default; ROBO-bamcjvwn). Both are `NA` on a row with no
acquisition, a supplied body: there the list cell is `NA_character_`, length
one, so tell a supplied row by `source_kind`, not by `lengths()`. `https_downgrade_guard` is
`safety_level == "strict"` on a fetched row: `TRUE` under `strict`, as before,
`FALSE` under `crawler`, and `NA` where no acquisition was configured. The result columns and the legacy
frames are unchanged.

Schema revision `2026-12-24.1` (#58) drops the `ssrf_guard` column from the
evidence and results frames, and `ssrf_guard` from the `controls` of
`robots_capture()`, because the argument they recorded is gone (ADR 0001 §6).
`fetch_allow_ranges` now records every range a caller reopened. No other column,
type, order or value changed.

Schema revision `2026-12-25.1` (#86, #93) publishes a new `group_selection`
value, `ranked_names_only`, for `YandexAdditionalBot`, and new matcher revisions
of both sibling libraries. No column, type or order changed.

Schema revision `2026-12-25.2` (#50) adds the catch-all mode ("The catch-all
mode", below): the `group_selection` value `wildcard_only`, an evaluated row
whose `robots_product_token` is `NA`, and the logical column `catch_all` in
`readers$readers`. No other column, type, order or value changed, and no
decision did, so no policy or matcher revision moved.

Schema revision `2026-12-26.1` (#125) adds the policy category
`redirect_past_engine_limit`, one row per ruleset, for a chain of more redirects
than the ruleset's engine follows ("Redirect limit and connect timeout", below).
Under `bing` its cell is `allow_all` / `redirect_past_limit_allow_all`
`[observed]`, where such a chain was a `documentation_gap`, so the bing policy
revision moves from `bing-documentation-gap-2026-07-17` to
`bing-robots-policy-2026-12-26`. The other rulesets' cells equal their
`redirect_over_budget` cells, so their decisions and revisions do not move. No
column, type or order changed.

Schema revision `2026-12-26.2` (#139, #144) follows Google's pages as they read
on 26 December 2026 (`engine-profiles.md` §4 and §5a). No column, type or order
changed:

- `policy_table`: the `google` cell of `status_429` is `context_required` /
  `documented`, as the one of `status_5xx`; it was `documentation_gap`. Two
  categories are new, last in every ruleset: `tls_failure` and `client_limit`,
  both read from `transport` before. A `google` TLS failure is `inferred`, and a
  limit or check of our own `application_choice` under `google`, `rfc9309` and
  `assumed_rfc9309`. Every such row is `context_required` or `not_evaluated` as
  it was.
- `error_class` has a new value, `robots_client_limit`, for a fetch that a
  limit or check of our own ended: a header over ssrfr's limits, a packed body
  over them, a content coding it doesn't unpack, an R that can't unpack, and a
  connection to another address than the vetted one. `fetch_outcome` is
  `network_error` and `evidence_status` `transport_fail`, as before.
- `crawler_tokens` and `readers$group_selection` lose `APIs-Google`, which
  ignores robots.txt, says Google. Its rows are the plain matcher's reading,
  `application_choice` with note N10. So are, on the `google` backend, those of
  every token whose operator says that it ignores robots.txt, and of Applebot
  and AdsBot-Google-Mobile-Apps, which another crawler's group binds;
  Amzn-User, ChatGPT-User, Storebot-Google and DuplexWeb-Google gain a note only
  (`design/reader-token-model.md` section 4.3).

Schema revision `2026-12-26.3` (#127, #76) publishes a new `group_selection`
value, `exact_or_suffix_only`, for `adidxbot`, and a new matcher revision of the
Bing library. No column, type or order changed.

Schema revision `2026-12-29.1` adds `redirect-body` to the values of
`safety_block_reason`, a reason code of a coming ssrfr. No request that
robotstxtr makes can get it (`engine-profiles.md` section 2). No column, type or
order changed.

Schema revision `2026-12-31.1` (#203) publishes a new matcher and profile
revision of the Yandex library, which skips a line without a colon between two
`User-agent` lines. No column, type or order changed.

Schema revision `2026-12-31.2` (#238) publishes Bing's size limit: the `bing` row of
`readers$readers` has `body_limit_bytes` 512,000 and the new `body_limit_source`
value `bing`, both `NA` before, and `policy_body_limit_bytes` is 512,000 on rows of
the `bing` ruleset. The bing matcher reads the complete lines of the first 512,000
bytes, so an answer can change for a longer file: a rule past them no longer
counts. `matcher_body_truncated` is then `TRUE` and `matcher_input_bytes` counts
what was read. The limit is `[observed]` on one host, within a range of 500,100 to
512,000 bytes; Bing documents none (`engine-profiles.md` §7). A fetched file cut after
at least 512,000 bytes has the ruleset's `documentation_gap`, as its uncut form does,
where it was `incomplete_evidence`. The bing policy revision moves to
`bing-robots-policy-2026-12-31`; the matcher revision, that of the vendored core, does
not. No column, type or order changed.

Schema revision `2026-12-31.3` (#245) adds two readings to `variant_points`,
`ends_pattern` of `inner_dollar` and `control_c1` of `del_octet`, and narrows two
readings of `tie` where three rules or more tie (`rfc9309-matcher.md` sections
4.2, 4.4 and 4.6). `rfc9309_basis` is weaker on some rows. No decision, column,
type or order changed.

Schema revision `2027-01-01.1` (#265, #268) takes tickets, test hosts and internal
documents out of the published texts: the reader notes and their sources, the preset
behaviors, the capability notes and a `claude` tier's evidence. No column that repeats
an input carries its names. No decision, column, type or order changed.

Schema revision `2027-01-01.2` (#246, #251) changes answers of `reader = "claude"` and
`reader = "chatgpt"` on a URL with a query, or whose path holds an escape such as
`%24`, `%2A`, `%2C`, `%3A` or `%7E`, and of `"chatgpt"` on a path with a `;` escape or a
`+` (`reserved-escapes.md`, "What Claude-User and ChatGPT-User do"). Both read such an
escape as the plain character, and `"claude"` also checks the URL with the escapes as
written. Both write a query anew from its parameters before matching, each as its agent
does. A query with a part that was not measured stays as it was, and
`url_preprocessing_note` says that the answer is approximate. `url_steps` gains
`decode_path_escapes`, `decode_path_semicolon`, `decode_path_unreserved`,
`encode_path_plus`, `rebuild_query_claude` and `rebuild_query_chatgpt`, and
`readers$behaviors` a row for each, and `escapes_as_written`, `dot_escapes` and
`query_parts_not_asked`. No column, type or order changed, and no other reader's answers.

Schema revision `2027-01-01.3` (#273) changes answers of `reader = "gemini"` on a URL with
an escaped letter, digit, `-`, `.`, `_` or `~`, which it reads as the plain character, or with a
lower-case hex digit in another escape, which it reads in upper case (`reserved-escapes.md`,
"What Gemini does"). `url_steps` gains `decode_path_dot` and `decode_query_unreserved`, and
`readers$behaviors` a row for each, and `decode_path_unreserved` for `gemini`. No column, type
or order changed, and no other reader's answers.

The same revision (#203) publishes a new matcher revision of the Bing
library, robotstxtbing 0.6.0, and new profile revisions for Bingbot and AdIdxBot. No
column, type or order changed.

## Redirect limit and connect timeout

Schema revision `2026-12-23.1` (ADR 0001 §4, amended 2026-12-23) adds
`redirect_limit` and `connect_timeout` to every function that fetches. The
defaults are unchanged: five redirects, and 3 seconds or `timeout` when that is
less.

- `redirect_limit`: a whole number from 0 to `.Machine$integer.max`. Any other
  value is a call-level error of class `robotstxtr_invalid_redirect_limit`.
- `connect_timeout`: `NULL` (the default) or a positive, finite number of
  seconds, rounded up to whole seconds and lowered to `timeout`. Any other
  value is a call-level error of class `robotstxtr_invalid_connect_timeout`.
- `timeout` still covers the whole chain, so raise it with `redirect_limit`.

The evidence and results frames report the limits used, as `redirect_limit`
(until this revision always five) and the new double
`acquisition_connect_timeout_seconds`; both are `NA` for a supplied body. Every
legacy `robots` frame gains `redirect_limit` and `connect_timeout` between
`safety_block_reason` and `redirect_hops`, under the one-schema rule. The
results of `robots_validate_url()`, `robots_compare_fetches()` and
`robots_compare_documents()` carry them as attributes, and
`robots_capture()` in its `controls`.

The contract's new `redirect_limits` table says how many redirects each
ruleset's engine, and each AI reader, is read to follow (`redirects_followed`,
`NA` for no maximum), with `provenance` and `source`. A fetched row whose chain
met more than that takes the ruleset's `redirect_past_engine_limit` cell (until
schema revision `2026-12-26.1` its `redirect_over_budget` cell), whatever
`evidence_status` says the fetch reached: under `google`, a file seven redirects
away is `usable_body` in the evidence and `allow_all` /
`redirect_over_budget_as_404` in the result. A chain that a limit under five
cut short is `not_evaluated` with the new policy reason
`redirect_limit_below_five`. The redirects a chain met are `redirect_count`,
plus one when it stopped at a redirect it did not follow
(`terminal_redirect_reason` other than `none` and `no_location`). Evidence
fetched at the default limit reads as before, so no policy revision moved.

## Stable outcome sets

Evidence status is one of `usable_body`, `partial`, `incomplete`, `http_status`,
`http_protocol_error`, `redirect_over_budget`, `transport_fail`,
`unreachable_local`, `safety_refused`, or `not_applicable`.

A set `safety_block_reason` means `safety_refused` or `unreachable_local`, and
`unreachable_local` occurs under `safety_level = "crawler"` only: "not dialed:
the address is internal, so a public crawler could not reach it either"
(ADR 0001 §3). `transport_fail` never carries a `safety_block_reason`; a
consumer that wants "the crawler could not reach it" combines the two. Schema
revision `2026-11-11.1` (ROBO-jqwukcog) adds `unreachable_local` and an
`unreachable_local` row per ruleset to the status-policy table, with the cells
of that ruleset's `transport` row: `context_required` for `google`, `rfc9309`
and `assumed_rfc9309`, `documentation_gap` for `yandex` and `bing`, so no
ruleset reads it as allow or deny. The readings of existing evidence are
unchanged, so no policy revision moved. Under `strict` every row reads as
under `2026-11-08.1`.

Policy status is one of `evaluated`, `not_evaluated`, `context_required`, or
`documentation_gap`. An evaluated action is `use_rules`, `allow_all` or,
since schema revision `2026-11-28.2`, `disallow_all`. `disallow_all` has one
reading: under `reader = "claude"`, a robots.txt over 500,000 bytes,
which the Claude API answers by refusing the whole host (policy reason
`claude_file_over_500000_bytes`; see "Agent presets"). Its rows are
`matcher_status = "not_needed"`, `url_decision = "disallow"` and
`reason = "policy_disallow_all"`, with no line or rule, and the results
column `policy_note` says why in plain words, so it is never read as a rule
match. `policy_note` is `NA` on every other row.

Matcher status is one of `evaluated`, `not_needed`, `not_evaluated`, or
`capability_unavailable`. URL decision is `allow`, `disallow`, or absent (`NA`).

The absence cases are part of the contract. In particular, a safety refusal,
incomplete acquisition, lifecycle-dependent status, undocumented engine
policy, partial response, or unavailable matcher never fabricates a URL
decision. Incomplete acquisition is read in two ways only. Under
`reader = "claude"`, a 2xx cut that stored more than 500,000 bytes, or
500,000 at the `max_bytes` ceiling, is over the Claude API's limit, so it is
`disallow_all` with `evidence_status` still `incomplete` ("Agent presets").
The other is a ruleset's documented
meaning of a 2xx cut at `max_bytes` (`engine-profiles.md` §7): under `yandex`,
a cut that stored at least 512,000 bytes is a file over Yandex's 500 KB limit,
read as 512,000 bytes, which is `allow_all` (ROBO-arrtietl, ROBO-wjgpdpcv); a
smaller cut stays incomplete, as the file may be 512,000 bytes or fewer and
read its rules; under `google` with the `google`
matcher backend, a cut that stored at least 512,000 bytes holds the whole
window Google parses, so it is matched on the complete lines inside that
window (ROBO-ptibdnvy).

## Backend and policy revisions

Google matching uses the vendored matcher pinned to upstream commit
`22b355ff855419e6a3ff8ff09c0ad7fdb17116f9`. The backend revision embeds that
SHA. The Google 500 KiB limit is applied at the matcher stage: the neutral
evidence retains a complete caller-supplied or within-acquisition-limit body,
and Google parses only its first 512,000 bytes, up to the last complete line
within them: a line the window cuts is dropped, as for a body cut at
`max_bytes` (ROBO-ldpahknv below), and a window with no line break feeds no
rules. `matcher_input_bytes` is the bytes fed to the matcher, after that drop;
`matcher_body_truncated` is `TRUE` whenever the body exceeded the window. A fetched 2xx body over the
acquisition limit is retained as its first `max_bytes` bytes, marked
`body_truncated` and `incomplete`, and not matched by the v1 engines, with
two exceptions for a cut of at least 512,000 bytes: under `yandex` it resolves
`allow_all` with no matcher (ROBO-arrtietl), and under `google` with the
`google` backend it is matched
on the complete lines of its first 512,000 bytes, with
`matcher_body_truncated` `TRUE` (ROBO-ptibdnvy). Under `reader =
"claude"` a cut is not matched either, but one that stored more than
500,000 bytes, or 500,000 at the ceiling, is `disallow_all` with
`evidence_status` still `incomplete` ("Agent presets"). The legacy path matches every
cut, up to its last complete line (see "A robots.txt over `max_bytes`"
below).

The Yandex matcher backend is `available` (as of schema revision
`2026-07-18.2`). It decides its recorded Yandex vendor profiles
(profile `yandex-0.4.0`) as recorded and, since schema revision
`2026-12-07.1`, any other token by the core's generic mode, labeled
`project_behavior`. It never falls back to Google. Its backend revision is
the composed, byte-frozen
`robotstxtyandex/0.6.0+payload.<commit>;profile=yandex-0.4.0;corpus=<rev>;evidence=<sha>;profile-source=<rev>`
string, byte-equal to `inst/vendor/robotstxtyandex/MANIFEST.dcf`'s
`MatcherRevision`. The separately inspectable library/payload/profile/corpus/
evidence/profile-source fields are published as
`robots_engine_contract_v1()$matcher_identity$yandex`.
Since schema revision `2026-12-07.1` (ROBO-bqfdoimn) it no longer stops at
its profiles: any other token in RFC 9309's identifier grammar gets the
core's generic token mode, labeled `project_behavior` ("Accepted
matcher-profile selectors" below). It still never falls back to Google.

The activation schema adds one public list column, `matched_rule_value_raw`,
with exactly one element per result row: exact owning-rule bytes for a matched
rule, `raw(0)` for an effective-empty Disallow, and `NULL` for an absent rule
(evaluated `default_allow` and every non-evaluated outcome). `raw(0)` and
`NULL` are semantically distinct and remain distinct through construction,
subsetting, and serialization. The column is populated for rows the Yandex,
Bing and rfc9309 matchers evaluate; Google and other rows keep `NULL`. The legacy adapter frame does not
carry this column.

For an evaluated Yandex row the published `reason` is exactly one of
`default_allow`, `rule_allow`, `rule_disallow`, or `effective_empty_disallow`
(the effective-empty case yields `url_decision = "allow"` with
`matched_rule_type = "disallow"` and an empty value). For a non-evaluated
Yandex row the matcher status is `not_evaluated` with either
`reason = "unsupported_product_token"`
(`error_class = "robots_unsupported_product_token"`) or
`reason = "invalid_request_target"`
(`error_class = "robots_invalid_request_target"`), both at
`error_stage = "input"`; `unsupported_crawler` takes precedence when both a
target and a token are invalid. A fetched body over 512,000 bytes resolves
through the documented Yandex `allow_all` policy before the matcher runs
(`matcher_status = "not_needed"`, reason `yandex_file_over_512000_bytes`);
Yandex documents "500 KB" with no unit `[documentation_gap]`, and robotstxtr
reads it as 512,000 bytes `[application_choice]`, the line its tester showed
(run `YDX-zhkgttrw`, 2026-07-17; ROBO-wjgpdpcv; `engine-profiles.md` §7 gives
each reading's tier). A fetched 200 of 512,000 bytes or fewer is matched. A supplied or local body stays `use_rules`
(`supplied_body_use_rules`) at any size under every ruleset. The one exception
is not a ruleset's: under `reader = "claude"` a supplied or local body over
500,000 bytes is `disallow_all` ("Agent presets"). A 2xx cut at the `max_bytes` ceiling that stored at
least 512,000 bytes
holds a file of at least 512,001 bytes, over the line, so it resolves
`allow_all` too, while its `evidence_status` stays `incomplete`
(ROBO-arrtietl): a cut 200 with the same `yandex_file_over_512000_bytes`
reason, a cut non-200 2xx with `non_200_allow_all` from the policy table, as
its uncut form does. A fetch makes only ceiling cuts; a cut 2xx with another
`termination_reason` is over the line only when it stored more than 512,000
bytes. Any cut that stored fewer than 512,000 bytes stays `incomplete_evidence`.

A Google row reports no line for a rule with an empty value. When the rule that
Google's matcher selects is an `Allow:` or `Disallow:` with nothing after the
colon (also `Disallow: # comment`), the row reports `url_decision = "allow"`,
`reason = "default_allow"`, `matched_rule_type = "none"`, `matched_line` and
`matched_rule_value` `NA`, and `matched_rule_value_raw` `NULL`, although the
native engine records that line as the match. This follows the PRD's "Match
metadata rules" (§6.6: an empty-path directive is ignored and surfaces as
`default_allow`); the Google adapter and its reference row matcher
`match_google_v1()` apply it to v1 Google rows, and the
legacy functions and `as_legacy_robots_decisions_v1()` report the same
`decision_source`, type, line and value. The decision equals Google's. Yandex
differs: when the selected rule is an empty `Disallow`, the row reports
`effective_empty_disallow` with that rule's line.

### Google crawler tokens (ROBO-fbbmvbob)

Under the `google` ruleset with the `google` backend, and nowhere else, the
Google row is a crawler-aware layer above the matcher. It reads Google's
crawler documentation (`engine-profiles.md` §5a, §10) as data, published as
`robots_engine_contract_v1()$matcher_capability$google$crawler_tokens`, one
row per crawler token with `crawler_token`, `parent_token`,
`group_selection`, `token_comparison` and `source`:

| `crawler_token` | `parent_token` | `group_selection` |
|---|---|---|
| `Googlebot-Image`, `Googlebot-Video`, `Googlebot-News`, `Google-InspectionTool`, `Google-CloudVertexBot` | `Googlebot` | `exact_else_parent_else_wildcard` |
| `GoogleOther-Image`, `GoogleOther-Video` | `GoogleOther` | `exact_else_parent_else_wildcard` |
| `AdsBot-Google`, `AdsBot-Google-Mobile`, `Mediapartners-Google` | none | `exact_only` |

The caller's token is compared with `crawler_token` whole and ASCII
case-insensitively (`token_comparison = ascii_case_insensitive_exact`): no
trimming, no prefix or suffix, so `Googlebot-Image/1.0` and
`Googlebot-Imagex` are not listed. A token that is not listed selects its
group as the plain matcher does: the groups naming it, else `*`. The retired
Google Favicon and AdsBot-Google-Mobile-Apps rows are left out, and so is
`APIs-Google` since schema revision `2026-12-26.2` (it was `exact_only`): Google
says it ignores robots.txt.

- `exact_else_parent_else_wildcard`: the groups naming the token; only if
  none does, the groups naming `parent_token`; only if none names that
  either, `*`. The groups of the two tokens are never merged, and "none
  names it" is the vendored matcher's `ever_seen_specific_agent()`, read in
  the binding, not inferred from a decision: a group naming the token with
  no rule that matches still keeps the parent out.
- `exact_only`: the groups naming the token, through the vendored
  `RobotsMatcher::disallow_ignore_global()`; `*` never decides. With no
  group of its own the row is `allow`, `default_allow`, with no line: the
  matcher's `matching_line()` would report the `*` line there, and the row
  does not.

The window and the NUL line end come first: the layer reads the body the
matcher reads (the first 512,000 bytes, each line cut at its first NUL), so
a parent group after the window is not seen.

The `results` frame gains `group_token` (character), between
`error_message` and `matched_rule_value_raw`: whose group decided a Google
row. It is the caller's token as given when a group names it, the parent
token as `crawler_tokens` spells it when the parent's group decided, `"*"`
when no specific group was seen (the `*` rules, if any), and `NA` for an
`exact_only` crawler with no group of its own, for every row of another
backend and for every row no matcher decided. Since schema revision
`2026-12-04.1` an `rfc9309`-backend row carries it too: the caller's token
when its groups decide, `"*"` when the `*` groups do, `NA` when none applies
(`design/rfc9309-matcher.md` section 5). A Google row under another
ruleset carries its own token or `"*"`, since no parent is consulted there.
Under the `chatgpt` or `claude` reader ("Readers" below) a recorded token's
group is its `matcher_token` as `readers$group_selection` spells it, not the
caller's: `"OAI-SearchBot"` for ChatGPT-User under `chatgpt`, and
`"Claude-User"` under `claude` even for a caller's `"claude-user"`.
The column is not one of the decision-frame columns
(`matcher_decision_columns_v1()`): the Google adapter adds it, and the
evaluator fills `NA` where an adapter does not. Schema revision
`2026-11-12.1` (both facades) adds the column and the `crawler_tokens`
field; the google policy revision moves to `google-robots-policy-2026-11-12`.

This makes `google` more than Google's matching for a token: for the listed
tokens it answers as Google documents those crawlers to select groups. It
is read from Google's documentation, not observed from the crawlers. The
legacy functions apply none of it (below).

### The URL the matcher reads (ROBO-bnvdmdjr)

Both facades take `url_normalization`, one value of `"rfc3986"` (the
default), `"whatwg"` (since `2026-11-21.2`) or `"none"`, validated like
`safety_level` ([ADR 0002](adr/0002-evaluator-url-preprocessing.md)). The
contract publishes the value set as `url_normalizations`, default first.
`evaluate_rows_v1()`
builds one matcher URL per row from it, above every backend's request-target
extractor, which stays byte-transparent; `url` keeps the input.

- `"rfc3986"`: the URL is split the RFC 3986 way (Appendix B; the authority
  ends at the first `/`, `?` or `#`) and rebuilt as the scheme, `//`, the
  host and port (userinfo left out), the path after RFC 3986 §5.2.4
  `remove_dot_segments`, and `?query`; the fragment is dropped. Only the
  literal segments `.` and `..` are dots: no byte is percent-encoded,
  decoded or case-folded, so `%2e`, `%2E`, `%252e` and `%2F` are kept, as
  are `//` and the query. A URL with no authority (the text entry point
  accepts `/a/../b` and `example.com/a/../b`) keeps the bytes before its
  first `/` and has the dot segments removed from there on, unless the
  result would start the path with `//` (`/a/..//h/x` would read as the host
  `h`): then the URL is evaluated as given. Input that is not a valid RFC
  3986 URI is still evaluated, its bytes unchanged apart from the dot
  segments.
- `"whatwg"`: the URL as `rurl::serialize_url(url, standard = "whatwg")`
  writes it, rebuilt the same way (scheme, `//`, host and port, path,
  `?query`; userinfo left out, fragment dropped). Literal and encoded
  (`%2e`, `%2E`) dot segments are removed; `%252e`, `%2F`, `//` and the
  query's dots are kept. Unlike `"rfc3986"` it changes the encoding and the
  host as the WHATWG URL Standard does. The URL's bytes are read as UTF-8
  whatever the locale (a `"latin1"`-marked URL is converted from latin1).
  A URL with no scheme is split exactly as under `"rfc3986"`: only its
  path, when that starts with `/`, is serialized (`http://h.invalid` plus
  the path and query, never resolved), and the serialized path and query
  follow the same lead, an authority or the bytes before the first `/`.
  Any other scheme-less URL is read as under `"rfc3986"`, and one whose
  serialized path would start with `//` after a lead with no authority is
  evaluated as given. A URL it cannot parse is evaluated as given.
- `"none"`: the matcher reads the URL as given, byte for byte, as before
  this revision.

The `results` frame gains two columns between `group_token` and
`matched_rule_value_raw`, both on every row:

- `matcher_url` (character): the URL handed to the matcher backend (under
  `"none"`, `url`); `NA` for an `NA` URL. A row no matcher decides still
  carries the URL it would have read.
- `url_preprocessing_note` (character): always `NA` under `"none"`. Under
  `"rfc3986"`, `NA` when the input is a valid RFC 3986 URI with an
  authority and the preprocessing changed nothing; otherwise the parts
  below that apply, in this order, joined by `"; "`: `not a valid RFC 3986
  URI: ` and the classes found (`raw space`, `raw non-ASCII`, `backslash`,
  `character outside RFC 3986` for `` "<>^`{|} `` and controls, `stray %`
  for a `%` without two hex digits); `no authority: path read from the
  first /`, or `no authority and no /: evaluated as given`; `RFC 3986
  §5.2.4 removed dot segments` (or `dot segments removed as given` on
  invalid input), or `dot segments left in place: removing them would start
  the path with // (RFC 3986 §5.2.4)`; `userinfo removed (RFC 3986
  §3.2.1)`; `fragment dropped (RFC 3986 §3.5)`. A URL whose dot segments
  were left in place is evaluated as given, fragment included. Under
  `"whatwg"`, `NA` when the rebuilt URL is the input byte for byte;
  otherwise `not a valid WHATWG URL: evaluated as given`, or the parts that
  apply of `no authority: path read from the first /`, `WHATWG URL
  serialization changed the URL` (or, when the serialized path would start
  with `//`, `WHATWG serialization left in place: it would start the path
  with //`), `userinfo removed` and `fragment dropped`, joined by `"; "`. A
  scheme-less URL whose path does not start with `/` has the `"rfc3986"`
  note.

Schema revision `2026-11-21.2` adds two more columns after
`url_preprocessing_note`, on every row and in every mode. Under `"none"`
they are never computed: a decided row has the flag `NA` and the clients
note `not compared under url_normalization = "none"`, and no `rurl` call
or second pass runs. The rest describes `"rfc3986"` and `"whatwg"`:

- `preprocessing_disagreement` (logical): on a row the matcher decided
  (`url_decision` not `NA`), `TRUE` when `"whatwg"` cannot parse the URL,
  or when the `"rfc3986"` and `"whatwg"` matcher URLs differ and the
  matcher decides them differently; `FALSE` otherwise. Any other row (an
  `NA` or empty URL, an empty token, `capability_unavailable`, a policy
  decision, a refused token or target) is always `FALSE`, and its
  `"whatwg"` form is not computed under the other modes. A second matcher
  pass reads the other URL only on rows whose two URLs differ in more than
  the scheme or host case, a default port, an empty path against `/`, or
  the fragment. That second pass is the one exception to each batch
  adapter being invoked once per evaluation: a second batch call with only
  those rows. Under `"rfc3986"`, `NA` for a decided row
  whose URL is longer than 2048 bytes, which is not compared
  (`disagreement_clients`: `not compared: URL longer than 2048 bytes`);
  `"whatwg"` compares any length.
- `disagreement_clients` (character): `NA` when the flag is `FALSE`;
  otherwise each side's decision. When the two forms differ only through
  encoded dot segments (whole `%2e`, `.%2e`, `%2e.` or `%2e%2e` segments,
  either case), it names the client families for dot segments only:
  `rfc3986 <decision> (dot segments as in: wget 1.25, curl/libcurl <
  8.13.0); whatwg <decision> (dot segments as in: Chrome 157, Node 26
  fetch, curl/libcurl >= 8.13.0)`. When they differ only through raw bytes
  at or above 0x80 that `"whatwg"` escapes upper case (ROBO-omdhzehf), it
  names the raw-byte families per component: for the path `rfc3986
  <decision> (raw bytes in the path, as no surveyed client sends them;
  curl/libcurl escape them lower case); whatwg <decision> (raw bytes in the
  path escaped upper case as in: wget 1.25, Go 1.27, Java 21, Node 26
  fetch, Chrome 157)`, for the query `rfc3986 <decision> (raw bytes in the
  query as in: curl/libcurl, Go 1.27); whatwg <decision> (raw bytes in the
  query escaped upper case as in: wget 1.25, Java 21, Node 26 fetch, Chrome
  157)`, and for both the two clauses joined with `; ` inside each
  parenthesis. A path with a literal `.` or `..` segment, or a path or
  query with a combining mark or not valid UTF-8, is not named (ADR 0002
  section 7). Known limit: other code points Java's NFC changes, such as
  Hangul conjoining jamo or U+212B, are still named, with Java on the
  `"whatwg"` side. Otherwise it says `the forms differ in
  more than dot segments; no client survey covers this`, or, when
  `"whatwg"` cannot parse the URL, `rfc3986 <decision>; whatwg cannot parse
  the URL; no client survey covers this`. The families are the ADR's
  client survey, with the curl boundary at 8.13.0.

Under `"rfc3986"` the google, bing and yandex backends read the same
rebuilt URL: `/latam/../account/x` is matched as `/account/x`,
`/latam/%2e%2e/account/x` as given, and `https://u;v@example.com/x` as
`https://example.com/x`, which Google no longer reads from its `;`
(`GetPathParamsQuery()`). The rfc9309 backend was `capability_unavailable`
whatever the mode until schema revision `2026-12-04.1`; its matcher now reads
`matcher_url` like any adapter and canonicalizes it for comparison inside the
adapter (`design/rfc9309-matcher.md` section 3). `robots_evaluate_url_v1()` fetches `/robots.txt` from the
input URL's origin in every mode. Schema revision `2026-11-21.1` (both
facades) adds the argument and the first two columns, and `2026-11-21.2`
the `"whatwg"` mode, `url_normalizations` and the flag columns; no policy
revision moves.

### URL steps, experimental (ROBO-kcyfplaz)

Since schema revision `2026-12-03.1` both facades take `url_steps`, after
`reader`: `NULL` (the default) or a character vector of names from one step
catalog ([ADR 0003](adr/0003-url-readings-and-step-layer.md) sections 3 and
5, as the owner accepted it in section 9). It is experimental: a research
tool for learning how crawlers read URLs, not a measured reader surface. The
contract publishes the catalog as `url_steps`, in the order the steps always
run, whatever order the caller gives: `whatwg_serialize`,
`remove_dot_segments`, `escape_high_bytes`, `uppercase_escapes`,
`decode_path_escapes`, `decode_path_semicolon`, `decode_path_dot`,
`decode_path_unreserved`, `decode_query_unreserved`, `encode_path_plus`, `strip_trailing_slash`,
`encode_query_slash`, `rebuild_query_claude`, `rebuild_query_chatgpt`. The two reading steps are the
`"whatwg"` and `"rfc3986"` readings above, with their notes; those from `uppercase_escapes` on are the steps of the `claude`,
`chatgpt` and `gemini` readers (`readers$url_steps` says which has which). A name given twice runs once,
`character()` reads the URL as given, an unknown name raises
`robotstxtr_invalid_url_steps`, and `url_steps` beside `url_normalization`
raises `robotstxtr_reader_conflict` on any reader. `collapse_slashes` is not
built.

`escape_high_bytes` escapes each byte at or above `0x80` in the path and
query as upper-case `%HH`, as google/robotstxt's `MaybeEscapePattern`
escapes a rule. A raw space and every other byte below `0x80`, an existing
escape and its case, the scheme, the authority, the bytes before the first
`/` of a URL with no authority, and the fragment stay as given. A
`"latin1"`-marked URL is converted to UTF-8 first, the bytes the matcher
reads, so it is escaped as its UTF-8 twin. Its note label is `raw bytes at
or above 0x80 escaped as upper-case %HH`.

- A list equal to the reader's own (`remove_dot_segments`, the `"rfc3986"`
  default, for the call without a reader and the engine readers; the
  `url_steps` entry of the reader table for `chatgpt` and `claude`) changes
  nothing: the rows are those of the call without `url_steps`.
- `remove_dot_segments` or `whatwg_serialize` alone runs as
  `url_normalization = "rfc3986"` or `"whatwg"`, the disagreement flag
  included, also under `chatgpt` and `claude`.
- Any other list runs the reading steps first, each with its own note, then
  the byte steps; `url_preprocessing_note` names each byte step that changed
  the URL after the reading notes, and then a `rebuild_query_` step that left
  the query because a part of it was not measured. A decided row's
  `preprocessing_disagreement` is `NA`, with `disagreement_clients` `not
  available: the url_steps recipe is neither the rfc3986 nor the whatwg
  reading`.
- Every non-empty row read through a list other than its reader's own ends
  its note with `custom url_steps recipe, not a measured reader surface: `
  and the steps, or `none, the URL as given`. Under `chatgpt` and `claude`
  it takes the place of the note on unmeasured inputs, which describes
  their own list.

How `url_normalization` combines with an engine reader whose default has
more than one step (ADR 0003 section 8, point 6) is deferred until such a
default lands. Schema revision `2026-12-03.1` (both facades) adds the
argument, the contract's `url_steps` and the clients text; no policy or
matcher revision moves, and no row without `url_steps` changes.

### Readers (ROBO-bqfdoimn)

Both facades take `reader = NULL | "google" | "bing" | "yandex" | "rfc9309" |
"chatgpt" | "claude" | "gemini"`, one value per call, compared exactly
(`design/reader-token-model.md`). A reader names a parser together with its
policy cells: the status cells, the size cell and the URL steps. `google`,
`bing`, `yandex` and `rfc9309` are that engine's own ruleset and backend and
read `url_normalization` as given; `chatgpt` and `claude` are the agent
presets renamed, and `gemini` (ROBO-vawdllds, in the unreleased
`2026-12-07.1`) is the third agent reader ("Agent presets" below). A reader fills the ruleset and
backend the caller left out, and one given must agree with it, each of
length one or `length(url)` and compared ASCII case-insensitively; anything
else aborts with `robotstxtr_reader_conflict`, and any other `reader` value
(`NA`, `"chatgpt_user"` and `"claude_user"` included) with
`robotstxtr_invalid_reader`. The engine readers need `robots_product_token`,
as a call without a reader does, except with `catch_all = TRUE`; `chatgpt`, `claude` and `gemini` default it
to `ChatGPT-User`, `Claude-User` and `GoogleAgent-URLContext`. With `reader = NULL` the ruleset and
backend stay required and independent, and no reader is inferred; a call on
a pair a reader matches returns that reader's rows apart from `reader`, and
`google` / `google` without a reader is the `google` reader.

Every reader takes any token that passes the RFC 9309 identifier screen,
which since schema revision `2026-11-28.3` runs on every backend: every
`matcher_capability` entry publishes `product_token_grammar`, and an
out-of-grammar token on `bing` or `yandex` is the refused input row,
before any fetch, as on `google`. `results` gains five character columns
after `group_token`: `reader` (`NA` without one), `group_selection`,
`group_selection_provenance`, `group_selection_source` and `group_note`.
They describe the mode the (reader or backend, token) pair is assigned,
also on a row whose cell never reaches the matcher; `group_token` stays the
group that decided. The selection columns and `group_note` are `NA` on an
input-invalid row. Until schema revision `2026-12-04.1` they were `NA` on
every `rfc9309` row too; since then a valid `rfc9309`-backend row is
`exact_else_wildcard` / `application_choice` /
`design/rfc9309-matcher.md#group-selection` (ROBO-tcgppljp).

| Reader or backend | Token | `group_selection` | `group_selection_provenance` |
| --- | --- | --- | --- |
| google (google ruleset) | a `crawler_tokens` row | the row's mode | `documented` |
| google | a token whose operator says it ignores robots.txt (`crawler_token_ignoring()`: `APIs-Google`, `Slackbot` and others) | `exact_else_wildcard` | `application_choice` |
| google | any other token, or another ruleset | `exact_else_wildcard` | `documented` |
| bing | `bingbot` / `adidxbot` | `exact_or_suffix_else_wildcard` / `exact_or_suffix_only` | `tester_observed` |
| yandex | `YandexBot` and its alias `Yandex` / `YandexAdditionalBot` | `prefix_else_wildcard` / `ranked_names_only` | `tester_observed` |
| bing, yandex | any other token | `exact_else_wildcard` (the cores' generic mode, which decides the row since schema revision `2026-12-07.1`) | `project_behavior` |
| chatgpt | `ChatGPT-User` | `exact_only` on `OAI-SearchBot` (a redirect) | `observed`, or `inferred` by its deciding case (below) |
| claude | `Claude-User` / `ClaudeBot` | `exact_else_wildcard` | `observed`, or `inferred` by its deciding case (below) / `assumed` |
| gemini | `GoogleAgent-URLContext` | `exact_else_wildcard` on `Google-Extended` (a redirect) | `observed`, or `inferred` by its deciding case (below) |
| chatgpt, claude, gemini | any other token | `exact_else_wildcard` | `application_choice` |
| rfc9309 | any | `NA` | `NA` |

Since schema revision `2026-11-29.1` (ROBO-wnctbqcu, reader-token-model
section 10), a ChatGPT-User row under `chatgpt` or a Claude-User row under
`claude` that the matcher decided carries the tier of the case that decided
it, read from Google's parse of the body the matcher read: `observed` where
agent-view's probes covered the case, `inferred` (Google's rule) where none
did. `*` deciding a Claude-User row beside a group naming another token,
unless the file has no `*` group of its own and names only Claude-SearchBot,
ClaudeBot, anthropic-ai, claude-web, Claude, Anthropic, Claude- or
OAI-SearchBot (measured 2026-12-02 and 2026-12-07, ROBO-gcurzngy, in
`2026-12-07.1`; its own group over `*`, `inferred` until then, is
`observed` since), and ChatGPT-User with no `OAI-SearchBot` group beside a
group naming a token other than ChatGPT-User, GPTBot, `ChatGPT`, `OpenAI`
or `OAI` are `inferred`, with a note saying what was measured. ChatGPT-User
decided by an `OAI-SearchBot` group beside a group naming ChatGPT-User and
no `OAI-SearchBot` was `inferred` from `2026-11-29.1` (ROBO-aqtwemee) and is
`observed` in `2026-12-07.1` (ROBO-ljqhrlgx); `ChatGPT`, `OpenAI` and `OAI`
joined the measured tokens then too. Under `gemini` (ROBO-vawdllds) a
GoogleAgent-URLContext row is `inferred`, with N9, where a `Google-Extended`
group decides beside a `*` group, where `*` decides beside
a group naming any token, or where no group applies beside a group naming
a token other than GoogleAgent-URLContext, Google-Agent, Google,
OAI-SearchBot and Claude-User. Every other row keeps its pair's tier,
and no decision moves.

`group_note` carries the fixed notes of `design/reader-token-model.md`
section 4.3, joined by `"; "` in the order of their ids: the redirect on
every ChatGPT-User row, whether or not the file has an `OAI-SearchBot`
group; ClaudeBot's recorded divergence from Google's parser; the Yandex
middle tier the generic mode does not model; `msnbot`'s contradicted Bing
tier; the `chatgpt` and `claude` readers' assumed cells on another token
(not under `gemini`, whose cells were not measured on its token either);
and, on an `inferred` Claude-User, ChatGPT-User or GoogleAgent-URLContext
row, what was and was not measured.
Until schema revision `2026-12-07.1` a sixth note, N6, marked the bing or
yandex refusal of an unrecorded token; ROBO-bqfdoimn bound the generic mode
and retired it.
The print method shows each distinct note once as `Group note: <text>`. It
shows no URL, source ID or other input text: a `policy_note` names its source
by its row in `evidence`.
Under `claude`, the size refusal applies to every token, and its note and
warning say it is assumed on a token other than Claude-User.

The contract publishes `readers` in place of `agent_presets`, one object for
both accessors: `readers` (the reader table), `group_selection` (27 rows
since `gemini` joined:
each reader's recorded tokens, then one row per reader for its unrecorded
tokens), `behaviors`, `evidence_tiers` and `group_selection_provenances`
(`documented`, `tester_observed`, `observed`, `assumed`,
`application_choice`, `project_behavior`, and since `2026-11-29.1`
`inferred`), which every call checks its provenance column against
(`robotstxtr_group_selection_provenance_invariant`). That `inferred` is
not the `evidence_tiers` value of the same name: it marks a results row
whose deciding case no probe covered, not a behavior deduced from
verdicts. The `group_selection`
table keeps `observed` on Claude-User, ChatGPT-User and
GoogleAgent-URLContext, the tier of the measured record; for
GoogleAgent-URLContext the rule itself is inferred from its cases, which
`behaviors`' `group_binding` row says.

The validator (ROBO-frmysrfv) keys its per-engine checks on these reader
names. It still keeps Claude-User and ClaudeBot distinct; only the `claude`
reader takes ClaudeBot, labeled `assumed`, with the divergence note. That
reader applies Claude-User's URL steps, cells and parser to ClaudeBot and
to any other token, and says so: `assumed` or `application_choice`, with
its notes and the size refusal's assumed tier (decision B of
ROBO-bqfdoimn, which overrides the 2026-11-27 comment on ROBO-frmysrfv).
Schema revision `2026-11-28.3` (both facades) adds the argument, the rename,
the five columns and the grammar screen on every backend; no policy or
matcher revision moves. Schema revision `2026-11-29.1` (both facades) adds
`inferred` and the per-row tier of the measured tokens; no policy or matcher
revision moves.

### Agent presets (ROBO-uyfryhlz)

Amended 2026-11-28 (ROBO-bqfdoimn, `design/reader-token-model.md`): the
presets `chatgpt_user` and `claude_user` of schema revisions `2026-11-28.1`
and `2026-11-28.2` are the `chatgpt` and `claude` readers since
`2026-11-28.3`, and `preset` is `reader`; this section uses the new names.
Two things changed with the rename. The token is free: a token other than
the measured one is read with the same URL steps and cells, assumed, and
its own group, else `*` (`application_choice`); and the preset table's
`matcher_token` and `group_selection` moved to `readers$group_selection`.
For ChatGPT-User and Claude-User nothing else changed.

Both facades take `reader = "chatgpt"` or `"claude"` ("Readers" above). Either
reads a file as one measured AI user
agent does, on the API surface agent-view's complete probe matrix ran on
(2026-11-26): `chatgpt` is ChatGPT-User behind the OpenAI Responses API
`web_search` tool, and `claude` is Claude-User behind the Claude API
`web_fetch` tool (`web_fetch_20260309`). The behaviors rest on probes of
2026-11-12 to 2026-11-26 and 2026-12-02, each dated in the published
`measured` column (the ChatGPT group binding 2026-11-13 to 16 and
2026-12-02, the Claude size refusal
2026-11-12, the URL steps and the matcher 2026-11-26). Neither reader covers
ChatGPT Chat or claude.ai: both have earlier observations (the ChatGPT
binding counts include Chat-mode asks on chatgpt.com, and the Claude size
refusal was also seen on claude.ai) but no complete probe matrix
(`access-and-blocklists/robots-parser-ports.md`, "Surface and acquisition
gaps"). Work mode, agent mode and Codex are not covered either
(`converters/openai.md`, the "Not covered" list, lines 1915-1917 at
agent-view-research 63ea6b2). The claude.ai size refusal and its parser
cells that reused the API's reads are in
`access-and-blocklists/claude-blocklist.md` (lines 109-117 and 142-144). `claude` is not the ClaudeBot crawler:
agent-view-research's `access-and-blocklists/robots-parser-ports.md` keeps
ClaudeBot as a separate, passive watch with no matched port matrix. No
reader is named for ClaudeBot, GPTBot or OAI-SearchBot as crawlers.

A reader fixes the `google` ruleset and backend, the URL steps and the
status and size cells. A caller may leave `robots_product_token` (it then
reads the measured token), `robots_policy_ruleset` and `matcher_backend`
out; one given must agree (`"google"`, compared ASCII case-insensitively),
and `url_normalization` must be left out.
Anything else aborts with `robotstxtr_reader_conflict`; an unknown id with
`robotstxtr_invalid_reader`. The `robots_product_token` column keeps the
caller's token, or the reader's when it was left out. `group_token` keeps
its meaning, the group that decided the row (reader-token-model.md 4.1):
for a recorded token, its matcher token as the table spells it
(`"OAI-SearchBot"` for ChatGPT-User, `"Claude-User"` for a caller's
`"claude-user"`); for any other token, the token as given; `"*"` when no
group names it; or `NA`.

The group selection uses the contract's profile selection modes (the
`exact_else_wildcard` / `exact_only` table under "Accepted matcher-profile
selectors"), not
the Google crawler modes: neither reader has a parent token.

| Reader | Robots token | Matcher token | Group selection | URL steps |
| --- | --- | --- | --- | --- |
| `chatgpt` | `ChatGPT-User` | `OAI-SearchBot` | `exact_only` | uppercase `%HH`, escapes in the path to plain characters, `+` there to `%2B`, query rebuilt |
| `claude` | `Claude-User` | `Claude-User` | own group, else `*` | uppercase `%HH`, escapes in the path to plain characters, strip a trailing `/`, query `/` to `%2F`, query rebuilt; then a second check with the path's escapes as written |
| `gemini` | `GoogleAgent-URLContext` | `Google-Extended` | `exact_else_wildcard` | uppercase `%HH`, escaped letters, digits, `-`, `.`, `_` and `~` in the path (no dot segment) and the query to plain characters |

- **Gemini's user fetcher** (ROBO-vawdllds; schema `2026-12-07.1`, joined
  with no new id). `gemini` is GoogleAgent-URLContext behind the Gemini API
  `url_context` tool (surface `"Gemini API url_context tool"`). Its record
  is agent-view-research `rendering/google.md`, "Which robots.txt group
  binds Gemini's fetcher" (source S14), with the cells by surface in
  `access-and-blocklists/robots-bindings/bindings.tsv`: a `Google-Extended`
  group binds it, and `*` does in a file with none (the app, the web and
  the API, 2026-12-08 and 2026-12-09, and the `Google-Extended` group on
  the web again on 2026-12-10); groups naming only OAI-SearchBot and
  Claude-User do not; on the API only, a lone `GoogleAgent-URLContext`,
  `Google-Agent` or `Google` group does not and a lower-case
  `google-extended` group does (2026-12-09, two rounds, two of the four
  again on 2026-12-10); a `GoogleAgent-URLContext` group beside a
  `Google-Extended` group does not (news-ai-access, API, 2026-11-20). The rule is inferred from those cases
  (`behaviors` `group_binding`, `inferred`); each result row carries its
  deciding case's tier. Its URL steps are of 2027-01-01 and 2027-01-02 (#273,
  `reserved-escapes.md`), and `url_preprocessing_note` also names an escape
  whose upper case is inferred (any but `%2c`), an escaped dot whose decoding is
  inferred (any but `%2e` in a path) or that makes a dot segment, a trailing
  `/` on a path other than `/` and a `/` in the query; its size cell is Google's window,
  labeled as Google's; its status cells are the presets' (below). Another
  token under it carries no N5 note (reader-token-model.md 4.3). It requests
  the page before refusing, and its verdict comes from a stored copy or a
  later check (inferred); neither is modeled. Its disagreement note is
  `not compared under the gemini reader`.

- **ChatGPT-User's group.** It obeys a group naming `OAI-SearchBot` (43/43,
  also a group naming both), never a `User-agent: ChatGPT-User` group
  (26/26), `*` (49/49) or a GPTBot group (5/5) (AGEN-anxylhbt; the
  OAI-SearchBot and `*` cases again on fresh hosts 2026-12-02,
  ROBO-kmhnnvuf); a separate ChatGPT-User group beside an OAI-SearchBot
  group neither adds nor lifts a block, and a `ChatGPT`, `OpenAI` or `OAI`
  group does not bind it (2026-12-07, AGEN-ypakknxh and AGEN-hpjulvuu, the
  latter on the counted reading; ROBO-ljqhrlgx). The reader
  matches with `OAI-SearchBot` and `*` ignored, so a file with no
  `OAI-SearchBot` group gives `default_allow` with `group_token` `NA`. The
  agents are not added to the Google crawler-token table, which is read
  from Google's documentation, and ChatGPT-User's own group never binds,
  which no parent fallback expresses.
- **The URL steps** are byte operations on the URL as given (the
  `"none"` reading), never through rurl, whose normalized form also decodes
  `%2E` (ADR 0002 section 8). Uppercasing changes only the hex digits of a
  `%` followed by two hex digits: `%3cb` becomes `%3Cb`, `%2f` becomes
  `%2F` (never `/` or `%252F`), and `%zz`, `%3` and a trailing `%` are kept.
  Claude-User's strip removes one trailing `/` from a path other than `/`
  when the URL has no query and no fragment, and its query step encodes
  each `/` between the first `?` and any `#` as `%2F`. In the path, both write
  the escapes that the agents were seen to decode as the plain character, and
  ChatGPT-User a `+` as `%2B`; one pass, so `%2524` stays (`reserved-escapes.md`,
  "What Claude-User and ChatGPT-User do"). `%2F`, `%25`, `%3F` and `%23` are never
  decoded. Claude-User refuses a URL if it is blocked with these escapes written
  plain or as they were: the row holds the form that decided (`matcher_url`,
  `matched_line`, the rule), the plain one where both are blocked, and
  `url_preprocessing_note` names the second check. The second check belongs to
  the reader's own step list: a call whose `url_steps` differ from it has one
  form. So
  `Allow: /dir/index.html` with `Disallow: /` allows `/dir/` for
  ChatGPT-User (Google's index.html shortcut) and disallows it for
  Claude-User, which reads `/dir`. ChatGPT-User keeps a `/` in the query:
  `/c13?q=/` was sent raw on the wire and allowed under
  `Allow: /c13?q=/index.html` (observed, one case, AGEN-nweunrii in
  `converters/openai.md`).
- **URL inputs.** Measured and unmeasured inputs are distinguished below.

Raw target byte spellings were measured on 2026-11-29, not left unrun:
AGEN-hdmtqpwx and AGEN-gdkpgfgd (agent-view-research
`access-and-blocklists/robots-parser-ports.md`, “Paths, byte spellings and file
size”) show both API fetchers matching raw é, NBSP and U+0301 against escaped
rules, without NFC, and escaping a raw target space to `%20`. A raw rule space
does not match that target. Target `..` and `%2E%2E` resolution, without resolving
rule segments, is inferred from 20/20 cells per API (AGEN-hsvkltop,
AGEN-menyhnfc). These measured URL steps remain unmodeled by the current AI
recipes; `url_preprocessing_note` says “measured but not modeled” for these
classes. Control bytes, backslashes, other excluded characters, malformed
escapes and the remaining untested classes still say “unmeasured”. Gemini has
no corresponding URL probe and retains its unmeasured rows.

- **No disagreement flag.** Agent-reader rows keep `preprocessing_disagreement`
  as `NA`; the caller's custom URL steps remain available for experiments.
- **Status policy.** Supplied bodies use their rules; fetched 2xx bodies other
  than 206 use rules unless Claude's size refusal applies.

The 2026-12-07 failure probe (agent-view-research `converters/claude-server.md`,
“When robots.txt fails”, and `converters/openai.md`, “A failing robots.txt blocked
nothing”; AGEN-euhyoelj) measured 401, 403, 404 and 410 as allow-all for both
readers. Claude refused 429, 500 and 503; ChatGPT fetched through them. These exact
HTTP codes are modeled as `application_choice`; the behavior row is `observed`,
with the date and limits. Other 4xx/5xx codes stay `documentation_gap`, as do 206,
DNS, TLS and refused connections. Only a 300 s hang and a cut 200 body were tested:
these are transport failures, not HTTP 206. The broad transport cell stays a gap
rather than generalizing those two failures to every cause. A ceiling cut is a
local acquisition limit, not a broken transfer, and stays incomplete below the
reader's window. Five and six same-host redirects were followed, but acquisition
keeps a five-hop budget by default; over-budget stays a gap because neither vendor's
limit is known. Each cell used a new host, one per variant, on one day. ChatGPT's
single Chat-mode asks carry the strict reading; the API control was inconclusive
without refusals of unconfirmed wording. A good file that later fails and stored
copy lifetimes are not modeled.

- **Body size.** Claude's 500,000-byte refusal remains modeled as
  `disallow_all` / `claude_file_over_500000_bytes` (`application_choice`), before
  the incomplete and supplied-body returns. It counts stored decoded bytes,
  or a ceiling cut storing at least 500,000 bytes, which proves the file is
  longer. A smaller cut stays incomplete. Each refused row has a `policy_note`;
  the call warns once with class `robotstxtr_claude_host_refused`. Notes label
  the contiguous plain-text range observed through 600,051 bytes, separately
  observed 1 and 5 MiB points, and other larger or cut sizes inferred. A
  same-site redirect is recorded as measured at 500,001 bytes; cross-site or
  unknown-site redirects stay untested.

The 2026-11-29 probes (AGEN-rwvxvydy, AGEN-rseglbyq;
agent-view-research `access-and-blocklists/robots-parser-ports.md`, “ChatGPT-User
past 1 MB”) applied rules at bytes 516,000 and 1,040,000, but not 1,060,000:
the cut lies after 1,040,013 and at or before 1,060,000. The `chatgpt` reader
intentionally retains Google's 512,000-byte window, labeled as Google's, rather
than claiming an exact ChatGPT cut. This is a documented divergence, not an
unmeasured cap. The 2026-12-07 gzip/redirect and 2026-12-08 boundary probes
(AGEN-olornzgu, AGEN-tbrzocjw) suggest decoded bytes and 1 MiB with a crossing line
dropped, but are inconclusive on the strict reading of the API refusals.

Claude's 2026-12-07 probes (AGEN-olornzgu; `claude-blocklist.md`, “The limit counts
decoded bytes”) observed whole-host refusal at 1,048,576 and 5,242,880 bytes, and
at 500,001 decoded bytes as gzip, HTML and a same-site cross-host redirect. The
API had two asks per host and claude.ai one. Counting decoded bytes and size as
the cause of the two larger refusals are inferred; sizes between and beyond the
observed points stay inferred. Cross-site redirects stay untested. A gzip body
of 400,000 decoded bytes sent as 602,369 bytes was refused on the API only;
encoded size or decoder failure is inferred and is not modeled. The reader
counts stored decoded bytes before UTF-8 replacement decoding.

- **The matcher.** Both agents match Google's `robots.cc` fingerprints,
  index.htm shortcut included: 68/68 for ChatGPT-User and 74/74 for
  Claude-User on the normalized URL, 67/68 and 64/74 raw
  (`access-and-blocklists/robots-parser-ports.md`). That is
  Google-compatible lineage, not proof of the implementation. One
  exception, for Claude-User only: on a robots.txt that is not valid UTF-8
  it behaved as if each invalid sequence had first become U+FFFD, unlike
  Google's C++, which reads the bytes (AGEN-jigjrqep, "Malformed bytes in
  the file": Claude API `web_fetch_20250910`, `claude-haiku-5-5`,
  2026-12-07 and 2026-12-08 UTC, 4 of 4 files, a new robots.txt read
  before the second day; the reader is otherwise documented against
  `web_fetch_20260309`; crawlers and other surfaces not tested; no claim
  about the parser's language). Since ROBO-gjhhpmaf `claude` does the
  same before parsing and matching (`behaviors` row `replacement_decoding`,
  `observed`): one U+FFFD per maximal subpart, as the WHATWG `TextDecoder`
  counts them. Only `EF`, `EF BB`, `FF` and a truncated `C3` were measured,
  so the count for a longer invalid run is this package's choice. A valid
  UTF-8 body, a leading byte-order mark included, is read byte for byte.
  `matcher_input_bytes`, `matched_rule_value` and the deciding-case tier
  read the decoded body. ChatGPT-User's results fit the original bytes,
  but not decisively (the OpenAI API's second day did not confirm the
  first), so `chatgpt` keeps Google's byte reading with no tier claimed
  for it, as every other reader does.

`robots_engine_contract_v1()$readers` (and the v2 accessor's) publishes
`readers` and `group_selection` ("Readers" above), the table above with the body limit and the API surface of the
complete matrix (`body_limit_bytes` 512,000 from `bing` for `bing`, observed and not
documented; 512,000 from `google` for
`chatgpt` and `gemini`, Google's window; 500,000 from `claude` for `claude`, a
refusal limit, not a window); `behaviors`, one row per reader behavior with `modeled`,
`evidence_tier`, `source`, `measured` (the date or range the cited record
gives for live observations of the row's own behavior: every observed or
inferred row has one, and so does ChatGPT's unmeasured `trailing_slash`,
seen only against an index.html Allow; `NA` where the record dates none,
which is a `none` source, a probe that has not run, Claude's trailing `/`
before a query or fragment and every `other_access_paths` row) and `note`;
and `evidence_tiers`.
The tiers follow the owner's rule
on ROBO-kgqlcpjn that each behavior is labeled with the evidence it rests on:
`observed` (the request bytes in edge logs, or the agent's verdicts across a
probe matrix), `inferred` (deduced from verdicts; ChatGPT-User's uppercasing
before matching rests on one verdict, `r103-esc1-lo`, the one raw miss of
37/38, although the request was seen upper case on 2026-12-07,
AGEN-bazlvbok, ROBO-tfvxuyke) and
`unmeasured` (never modeled). A `source` is a path in agent-view-research
(`converters/openai.md`, `access-and-blocklists/claude-blocklist.md`,
`access-and-blocklists/robots-parser-ports.md`), the agent-view probe that
has not run, or `none` where no agent-view record measures the behavior
(a `//` run, userinfo, the status cells, the control, backslash, excluded,
bracket, second-`#`, stray-`%` and encoded-`/` classes, ChatGPT's size
cap). Schema revision `2026-11-28.1` (both facades) adds the argument
and the publication; no policy revision moves. Schema revision
`2026-11-28.2` (both facades) adds `disallow_all` and `policy_note`, and the
`claude` `body_limit` behavior becomes `modeled`, still `observed`; no
policy revision moves, since the google ruleset's own cells are unchanged.

RFC 9309 matcher requests are evaluated since schema revision `2026-12-04.1`
(ROBO-tcgppljp, `design/rfc9309-matcher.md`): the matcher decides every row
that reaches matching, `allow` or `disallow`, and `results` gains
`rfc9309_basis` (`required`, `recommended`, `choice`) and
`rfc9309_basis_points` after `group_note`, `NA` on every row it did not
decide. `required` means the answer is invariant over the published reading
model (`matcher_capability$rfc9309$variant_points`), not a proof that every
conforming implementation gives it. Before that revision they returned
`matcher_status = "capability_unavailable"` (reason
`matcher_capability_unavailable`; the rfc9309 revision was
`capability-unavailable-v1`). Bing matcher
requests are available, for its recorded vendor profiles and, since schema
revision `2026-12-07.1`, any other in-grammar token by the core's generic
mode (`recorded_profiles`; `bounded_profiles` before it). The RFC 9309 and Bing policy tables still resolve
independently where the accepted design has evidence. Bing fetch/status policy
remains a `documentation_gap`, except a chain of more than ten redirects,
`allow_all` `[observed]` since schema revision `2026-12-26.1`; `assumed_rfc9309`
is a separately named application policy and is never reported as Bing.

## Legacy compatibility

The existing `allowed_by_robots_text()`, `allowed_by_robots_url()`,
`robots_fetch()`, and `robots_body()` remain unchanged, apart from the additive
Retry-After, Content-Type and cache-header columns below and one default:
`allowed_by_robots_url()`'s `max_bytes` is 512,000 bytes, Google's window, no
longer 524,288 (ROBO-uwveumyp; "A robots.txt over `max_bytes`" below). That
changes results only on a response whose decoded body is 512,001 to 524,288
bytes: a 2xx is now cut and read to its last complete line; a 3xx, an
unknown status or a status mismatch is now `body_too_large` (`NA`,
`fetch_unknown`) where its redirect was followed before; a 4xx or 5xx keeps
its status outcome but is built from the status alone, so `retry_after` is
`NA` (a 404 or 410 still decides `missing_allow`). `robots_fetch()`,
`robots_validate_url()` and `allowed_by_robots_url()` also take an opt-in
`destination_robots = FALSE` (ROBO-ybhwztid): `TRUE` reads a cross-site
redirect destination's own robots.txt and reports it in components and
`destination_*` columns of its own; the default makes no extra request and
returns exactly the components and columns it did before. The destination's
rules never decide the origin, and the v1 facades do not take the argument.
No v1 enum,
column, schema revision or policy revision moves. For consumers migrating
incrementally, `as_legacy_robots_decisions_v1()` explicitly converts a v1 result
whose policy and matcher are both Google into the original `robots_decisions`
schema. The adapter deliberately keeps legacy generic HTTP/redirect failures
unknown even where the new Google policy has a documented `allow_all` action;
this prevents a silent semantic change in old consumers. A `claude` reader
whole-host refusal (`policy_action = "disallow_all"`, ROBO-osdvlmma) is not a
Google generic failure but the reader's decision, so the adapter converts it
to `allowed = FALSE` with `decision_source = "policy_disallow_all"` and no
line, supplied or fetched; `policy_note` is not carried over. Rows of the
`chatgpt` and `claude` readers are `google` / `google` rows and convert; rows
of the `bing`, `yandex` and `rfc9309` readers are refused with
`robotstxtr_incompatible_legacy_adapter`, as every other ruleset or backend
is. The legacy frame carries none of the five reader columns. Rows built
without the `chatgpt` and `claude` readers convert exactly as before.

The legacy functions read the caller's one token: no parent-token fallback
and no exemption from `*` ("Google crawler tokens" above). The rows
`as_legacy_robots_decisions_v1()` accepts are exactly the rows that layer
applies to, so for a listed crawler token its legacy frame can differ from
`allowed_by_robots_text()` and `allowed_by_robots_url()` on the same body:
`Googlebot-Image` with only a `Googlebot` group and a `*` group gets the
`Googlebot` group from the adapter and `*` from the legacy functions, and
`AdsBot-Google` on a `*`-only body is allowed by the adapter and obeys `*`
there. The adapter's frame does not carry `group_token`, `matcher_url`,
`url_preprocessing_note`, `preprocessing_disagreement` or
`disagreement_clients`, and its decisions follow the `url_normalization`
the v1 result was built with: under the default, a dot-segment URL can be
decided differently from the legacy functions, which read it as given.

### Retry-After on legacy fetch rows (ROBO-cthdyvlk)

Every `robots_decisions$robots` and `robots_fetches$robots` frame gains two
columns between `error_message` and `body`, so the frame has one schema
whichever function built it:

| column | type | value |
|---|---|---|
| `retry_after` | character | The final response's `Retry-After` field value as ssrfr delivers it (optional whitespace trimmed, obs-fold unfolded), several fields joined with `", "`; `NA` when not available. |
| `retry_after_seconds` | double | The delay it asks for (RFC 9110 §10.2.3): `delay-seconds` as is, or an HTTP-date (any of the three RFC 9110 §5.6.7 forms) less the response's `Date`, or less the fetch time when `Date` is absent or invalid; a past date is `0`; `NA` when not available or neither form. Unbounded, since RFC 9110 sets no maximum: the caller clamps it. |

`robots_fetch()` and `allowed_by_robots_url()`, which carries its frame
unchanged, fill them. "Final response" is the non-3xx response that ends the
chain; a redirect's `Retry-After` never counts.

`NA` means "not available", not "no delay requested". Besides a final
response without the field, that covers an outcome with no usable final
response: a refusal, a transport failure, a `redirect_error`, and a body
over `max_bytes` with a 3xx status, an unknown status, or a 2xx whose libcurl
and status-line statuses disagree. A 2xx body over `max_bytes` that is cut is a
final response (ROBO-ldpahknv below), so its `Retry-After` is kept. A 4xx or 5xx whose body
exceeds `max_bytes` or cannot be unpacked keeps its
status and outcome, but ssrfr's failure carries no headers, so its
`Retry-After` is `NA` even when the server sent one. robotstxtr never
retries; the caller decides whether to wait.

`allowed_by_robots_text()` (a supplied body) and
`as_legacy_robots_decisions_v1()` (the v1 evidence keeps no Retry-After)
always write `NA`. The v1/v2 `evidence` frame and the `robots_validate_url()`
`documents` frame (which copies named fetch fields, not the row) are
unchanged, so the engine schema revision does not move.

Decision: no generic list of the final response's headers. A header list
would publish ssrfr's header representation as robotstxtr API and carry
fields no caller acts on. Each header a caller needs gets its own typed
column: `Content-Type` and its content flags are the follow-up
ROBO-nhuirvrd, and seven cache fields the follow-up ROBO-zleohwyz ("Cache
headers on legacy fetch rows" below). This first read "keep `Retry-After`
only"; the maintainer amended it on 2026-11-21 to admit the cache fields,
each still a named, typed column chosen on purpose, never a header dump.

### Content-Type and the content flag on legacy fetch rows (ROBO-nhuirvrd)

Every `robots_decisions$robots` and `robots_fetches$robots` frame gains two
more columns, between `retry_after_seconds` and `body`, under the same "final
response" rule and the same legacy-schema scope as Retry-After above:

| column | type | value |
|---|---|---|
| `content_type` | character | The final response's `Content-Type` field value as received, several fields joined with `", "`; `NA` when absent or when there is no final response. Any status, not only 2xx. |
| `content_flag` | character | A heuristic read of the first 4096 bytes of the stored body; `NA` when there is no stored body (only `fetched` stores one), the body is empty, or nothing matches. |

`robots_fetch()` and `allowed_by_robots_url()` fill them.
`allowed_by_robots_text()` (a supplied body, no response) and
`as_legacy_robots_decisions_v1()` (the v1 evidence keeps neither) always
write `NA` in both.

`content_flag` has a closed vocabulary; the first match wins:

1. `binary`: a NUL byte, or at least 8 of the window's bytes, and more than
   10% of them, not part of valid UTF-8 (so a short Latin-1 file is not
   binary). The flag decides nothing: the Google backend still ends each
   line at its first NUL (`R/body-decode.R`, ROBO-pvqrfvol), and the
   package's Bing and Yandex matchers read a NUL as an ordinary byte (no
   recorded source says how Bing or Yandex read one).
2. `html`: a line starting, after whitespace or a UTF-8 BOM, with
   `<!doctype html`, `<html`, `<head` or `<body`, in any letter case,
   possibly after `<?...?>` declarations and `<!--...-->` comments that close
   on that same line. An HTML error page lands here. So does a body whose
   first non-whitespace byte is `<`, whose root is HTML, and whose window
   holds `<!doctype html`, `<html`, `<head`, `<body`, `<script` or `<style`
   anywhere, in any letter case, followed by whitespace, `>`, `/` or the
   window's end: a minified page opening with inline script or style
   (ROBO-qquftxcx). The root is the first start tag after any number of
   leading items, each skipped whole (ROBO-isbpzgqn): `<?...?>` declarations;
   comments, including the abrupt `<!-->` and `<!--->` and a `--!>` closer;
   markup declarations `<!...>`, with a doctype of any kind, an internal subset
   in `[...]`, and the `<![if ...]>`, `<![endif]>` and `<![CDATA[...]]>`
   sections; and end tags. A `<!doctype html` among those items makes the root
   HTML by itself. The root's name, after any namespace prefix and in any
   letter case, is an HTML element name (the WHATWG element names, obsolete
   ones included, and the parser alias `image`, with `svg` and `math` left
   out) or a custom element name with no prefix: a letter, then a hyphen, and
   not a reserved SVG or MathML name. A name must end in whitespace, `/` or
   `>`, so a root cut right after its name at the window's end reads `xml`.
   `<title`, `<link` and `<meta` are left out, since RSS and Atom feeds use
   them. Two known limits hide the root, as no item skips them: an unclosed
   `<?php`, and a server template such as `<%@ page %>`.
3. `xml`: the first non-whitespace byte is `<`. No robots.txt line starts
   with `<`; a `<` inside a comment or a value never flags. Markup whose root
   is not HTML (an SVG, a KML, a feed, an S3 error) lands here even when it
   holds `<style` or another marker, unless a line starts with `<!doctype
   html`, `<html`, `<head` or `<body`, which item 2 matches first. Markup
   without any of the six markers above, such as tag soup, lands here too.
   A robots.txt that opens with a markup comment and then rules is `xml`
   too: no root follows the comment.
4. `json`: the body opens with a JSON object (`{` then `"` or `}`) or array
   (`[` then a value or `]`).

Decisions:

- The flag only flags. The body is matched exactly as before, so no allow or
  disallow decision, `fetch_outcome` or v1 `evidence` field depends on it.
- The flag is read from the body only. `Content-Type` is reported, never
  read: servers mislabel both ways (a robots.txt served as `text/html`, an
  HTML page as `text/plain`), and two independent columns let a caller
  compare them instead of receiving robotstxtr's blend.
  `robots_validate_url()` reads the final response's `Content-Type` for its
  own diagnostics (ROBO-plkpmoll); the v1 columns, `content_type` and
  `content_flag` are unchanged, so the engine schema revision does not move.
- One character column with a closed vocabulary, not one logical per kind:
  the kinds are exclusive under the first-match order, a new kind is a new
  value rather than a new column, and a caller filters on `!is.na()`.
- Plain-text error pages ("404 Not Found" served with a 200) are not
  detected: no cheap test separates them from a short robots.txt.

### Cache headers on legacy fetch rows (ROBO-zleohwyz)

Every `robots_decisions$robots` and `robots_fetches$robots` frame gains seven
character columns, between `content_flag` (since ROBO-rozvglkd,
`content_encoding`) and `body_truncated`, in this
order, under the same "final response" rule and the same legacy-schema scope
as Retry-After above. Each is the final response's field value, unparsed, as
ssrfr delivers it, several fields of one name joined with `", "`:

| column | field |
|---|---|
| `cache_control` | `Cache-Control` |
| `age` | `Age` |
| `date` | `Date` |
| `expires` | `Expires` |
| `etag` | `ETag` |
| `last_modified` | `Last-Modified` |
| `vary` | `Vary` |

`NA` means "not available": the final response did not send the field, or
the fetch ended without a usable final response (the Retry-After cases above,
a 4xx or 5xx whose body is over `max_bytes` or cannot be unpacked included).
`""` means the field was sent with
an empty value. Any status, not only 2xx; a redirect's fields never count.
`robots_fetch()` and `allowed_by_robots_url()` fill them;
`allowed_by_robots_text()` and `as_legacy_robots_decisions_v1()` always
write `NA`. One internal table, `cache_header_fields` in
`R/fetch-policy.R`, names the fields for the reader and for every frame
builder.

Decisions:

- Raw values only. No age, freshness lifetime or expiry is computed, and a
  malformed value is kept as it is; the explanation of what each field
  means lives in the `robots_fetch()` help. `Date` still feeds
  `retry_after_seconds`, unchanged.
- The columns describe this response only. They do not show what any
  crawler has cached or when it will refetch, and absent validators do not
  make a robots.txt invalid.
- The fetch stays non-conditional (no `If-None-Match` or
  `If-Modified-Since`) and nothing is cached between calls.
- The v1/v2 `evidence` frame and the `robots_validate_url()` `documents`
  frame are unchanged, so the engine schema revision does not move.

### Content-Encoding on legacy fetch rows (ROBO-rozvglkd)

Every `robots_decisions$robots` and `robots_fetches$robots` frame gains one
character column, `content_encoding`, between `content_flag` and the
cache-header columns, under the same "final response" rule and legacy-schema
scope as Retry-After above. It is the final response's `Content-Encoding`
field value as received, several fields joined with `", "`; `NA` when absent
or when there is no final response. `robots_fetch()` and
`allowed_by_robots_url()` fill it; `allowed_by_robots_text()` and
`as_legacy_robots_decisions_v1()` always write `NA`.
`robots_compare_fetches()` carries it on `observations` but does not count it
in `comparison`.

Decisions:

- Raw, and about the response, not the body. ssrfr unpacks one layer of
  `gzip`, so `content_encoding = "gzip"` does not mean the stored body is
  compressed. A body still compressed, as when a server serves gzip bytes
  with no `Content-Encoding`, is stored that way, and the validator reports
  it as `compressed_body` from the bytes, not from this column.
- The `Accept-Encoding` the fetch sent is not recorded: it is always `gzip`.
- A body ssrfr cannot unpack (another coding, two named layers, damaged or
  cut-off gzip, or more bytes as sent than ssrfr's limit for them) is a
  `network_error` with this column `NA`, and a redirect with such a body is
  not followed. A 4xx or 5xx keeps its status outcome, as it does with a body
  over `max_bytes`: a 404 means there are no rules, an unreachable file means
  the opposite (RFC 9309 §2.3.1.3 and §2.3.1.4) (#110).
- The v1/v2 `evidence` frame and the `robots_validate_url()` `documents`
  frame are unchanged, so the engine schema revision does not move.

### A robots.txt over `max_bytes` (ROBO-ldpahknv)

RFC 9309 §2.5 lets a crawler impose a parsing limit of at least 500 KiB and
parse the part of the file it read. robotstxtr fetches with ssrfr's
`truncate_body`, so a 2xx body over `max_bytes` comes back as its first
`max_bytes` decoded bytes instead of failing. The cut falls at a byte and may
split a character.

| surface | a 2xx over `max_bytes` |
|---|---|
| `fetch_outcome` (legacy `robots` and `map` rows, v1 `legacy_fetch_outcome`) | `fetched`, with no error fields |
| legacy `body`, `body_size` | the first `max_bytes` bytes; `body_size` equals `max_bytes` |
| legacy `body_truncated` | `TRUE`; `FALSE` on every other row |
| `robots_validate_url()` documents | the prefix is validated up to its last complete line; `body_truncated` and `limit_exceeded` are `TRUE`, `final_newline` is `NA`, `byte_size` is the stored size; one `body_truncated` warning diagnostic, no `acquisition_limit_exceeded` |
| legacy matching (`allowed_by_robots_url()`) | the prefix, 512,000 bytes at the default `max_bytes` (ROBO-uwveumyp), is matched up to its last CR or LF; the partial line after it, and every rule after the cut, do not exist; a prefix with no line break yields no rules |
| `content_flag` | read from the prefix; a split character at the end is at most three invalid bytes, under the eight `binary` needs |
| v1 `body_present`, `stored_bytes` | `TRUE`, `max_bytes` |
| v1 `body_truncated` | `TRUE`; `FALSE` on every other row |
| v1 `observed_bytes` | ssrfr's count of the decoded bytes reached, past the limit by up to one delivery, or by one byte for a gzip body; not the file's size, which is never read |
| v1 `termination_reason` | `ceiling` |
| v1 `evidence_status` | `incomplete`, as before: no v1 policy verdict or URL decision is made from a prefix, except for a cut of at least 512,000 bytes: the `yandex` ruleset's `allow_all` (ROBO-arrtietl) and the `google` ruleset's match, with the `google` backend, of the complete lines in its first 512,000 bytes (ROBO-ptibdnvy); and, under `reader = "claude"`, a cut that stored more than 500,000 bytes, or 500,000 at the ceiling, is `disallow_all` with `evidence_status` still `incomplete` (ROBO-osdvlmma) |

A body over `max_bytes` with a 3xx status, an unknown status, or a 2xx whose
libcurl and status-line statuses disagree is still `body_too_large` with no
body, and a 4xx
or 5xx still keeps its status outcome with no body: ssrfr truncates only a 2xx.
A 206 stays `partial_response` with no body.

Decisions:

- `fetch_outcome` stays `fetched`; no `fetched_truncated` value. The legacy
  `fetch_outcome` set is closed in practice: `allowed_by_robots_url()` matches
  only `fetched` rows and classifies every other value it knows as a fetch
  failure, so a new value would leave the prefix unmatched and its rows with
  no `decision_source`. The cut is carried by `body_truncated`,
  `observed_bytes` and `termination_reason`, which the v1 evidence already
  publishes. No v1 enum or column changes, so the engine schema revision does
  not move. The values of a v1 row over the ceiling do change: it now carries
  `legacy_fetch_outcome = "fetched"`, `body_present = TRUE`, `stored_bytes =
  max_bytes` and `body_truncated = TRUE`, while `evidence_status` is still
  `incomplete`.
- The v1 evidence of a cut body stays `incomplete`. `engine-profiles.md`
  §2 maps `termination_reason = ceiling` there, and a prefix cannot stand in
  for a whole file under every engine: Yandex's documented over-500 KB
  `allow_all` needs the file's real size, which a prefix under a smaller
  `max_bytes` hides. The ruleset reads the cut instead (ADR 0001 §5, slice
  8; ROBO-arrtietl): a `yandex` cut that stored at least 512,000 bytes
  proves the file is over 500 KB under either reading of the unit, so
  `resolve_policy_v1()` lets it past the `incomplete` return to the policy
  table: a cut 200 reaches the existing size branch, `allow_all` /
  `yandex_file_over_500000_bytes` `[documented]`, and a cut non-200 2xx
  resolves `allow_all` / `non_200_allow_all` `[documented]`, as its uncut
  form does. The evidence row is unchanged, the schema revision does
  not move, and the yandex policy revision moves to
  `yandex-robots-policy-2026-11-09`. (The line, the reason and the
  revision changed on 2026-11-28, ROBO-wjgpdpcv: see below.)
- Under `google` (ADR 0001 §5, slice 9; ROBO-ptibdnvy), a cut that stored
  at least 512,000 bytes holds the whole window Google parses, so, when the
  matcher backend is `google` too, `resolve_policy_v1()` lets it past the
  `incomplete` return to the policy
  table cell of its uncut form: a cut 200 resolves `use_rules` /
  `http_200_use_rules` `[documented]` and a cut non-200 2xx `use_rules` /
  `http_2xx_use_rules` `[documented]`, with no new reason. The row is
  matched on the cut body's complete lines (the bullet on matching below),
  then on Google's 512,000-byte window, so a cut of exactly 512,000 bytes
  loses its partial last line as a longer cut does. With `max_bytes`
  exactly 512,000, a line whose break falls at byte 512,001 is dropped,
  although the uncut file would keep it inside the window: the break is not
  stored, and dropping the line is the cautious reading, tagged
  `[application_choice]` in `engine-profiles.md` §7. `matcher_body_truncated`
  is `TRUE` for every such row, since the cut proves the file exceeded the
  window. A smaller cut stays `incomplete_evidence` (under `reader =
  "claude"` one that stored more than 500,000 bytes, or 500,000 at the
  ceiling, is `disallow_all` instead: "Agent presets"); a google-ruleset cut
  with another matcher backend stays `incomplete_evidence` too, since the
  reading is the google matcher's; and `rfc9309`, `assumed_rfc9309` and
  `bing` keep every cut incomplete (since changed for `rfc9309`, schema revision
  `2026-12-04.1`, and `bing`, `2026-12-31.2`). The evidence row
  and the schema revision do not move. The google policy revision
  `google-robots-policy-2026-11-12`, not yet released, covers the
  512,000-byte window (ROBO-phfbpfiy), this reading of the cut and the
  crawler-token layer (ROBO-fbbmvbob, "Google crawler tokens" above).
- 2026-11-28 (ROBO-wjgpdpcv, owner decision): the yandex line moves from
  500,000 to 512,000 bytes (500 KiB) `[application_choice]`, the line the
  Yandex tester showed (run `YDX-zhkgttrw`, 2026-07-17: no size message to
  512,000 bytes, the first at 512,001, every rule still evaluated); Yandex
  documents "500 KB" with no unit `[documentation_gap]`. A fetched 2xx over
  512,000 bytes, or a ceiling cut (`termination_reason` "ceiling") that
  stored 512,000 bytes or more, is `allow_all` `[documented]`; another cut
  is over the line only when it stored more than 512,000 bytes, and a fetch
  makes only ceiling cuts. A fetched 200 of 500,001 to 512,000 bytes now
  reads its rules; any cut that stored fewer than 512,000 bytes stays
  `incomplete_evidence`. The reason is renamed
  `yandex_file_over_512000_bytes` (`policy_reason` values are not in
  "Stable outcome sets"), `policy_body_limit_bytes` is 512,000 on yandex
  rows, and the yandex policy revision moves to
  `yandex-robots-policy-2026-11-28`, a change of reading as in the
  ROBO-arrtietl bullet above. No enum or column changes, so the schema
  revisions do not move.
- Every legacy `robots` frame gains a logical `body_truncated` column,
  between the cache-header columns (ROBO-zleohwyz, after `content_flag` and
  `content_encoding`) and `body`, under the one-schema rule of the Retry-After and Content-Type
  columns above: `robots_fetch()` and
  `allowed_by_robots_url()` fill it from the fetch, `allowed_by_robots_text()`
  writes `FALSE` (the caller supplied the whole text), and
  `as_legacy_robots_decisions_v1()` copies the v1 evidence's `body_truncated`.
- Matching and validation stop at the cut body's last CR or LF. The cut
  usually lands inside a line, and the partial line is not the site's rule:
  `Disallow: /private-drafts/` cut to `Disallow: /` would disallow
  everything. Dropping it is the cautious reading; the stored `body`,
  `body_size` and v1 `stored_bytes` keep every byte ssrfr returned.
- `as_legacy_robots_decisions_v1()` leaves `error_class` `NA` on a cut
  source's rows. Under 512,000 stored bytes they are `fetched`,
  `allowed = NA`, `fetch_unknown`: the legacy `error_class` set has no class
  for a cut body, and the v1 `reason` `incomplete_evidence` is not a legacy
  class. At or above it the rows are matched (ROBO-ptibdnvy) and carry
  `allowed` and the match `reason` as `decision_source`, read from the first
  512,000 bytes, where `allowed_by_robots_url()` reads the whole stored
  prefix (512,000 bytes at its default `max_bytes`). Its documentation says
  so.
  `observed_bytes` stays in the v1 evidence only.
- `robots_validate_url()` validates a cut prefix and reports the cut in its
  documents frame. A body refused whole (a 3xx, an unknown status, or a 2xx
  whose libcurl and status-line statuses disagree, over `max_bytes`) is still
  `not_validated` with `acquisition_limit_exceeded`.
- `max_bytes` below RFC 9309's 500 KiB floor (`512000`) stays accepted, and
  is documented as below it. Every default meets the floor: `524288` for
  `robots_fetch()`, `robots_validate_url()` and `robots_evaluate_url_v1()`,
  and `512000` for `allowed_by_robots_url()` (ROBO-uwveumyp), which then
  reads what Google's window holds: a rule after byte 512,000, or a line
  that byte splits, is not read. Its cut is at byte 512,000 itself, so a
  line ending there whose line break is byte 512,001 is dropped, where the
  v1 google reading, with one byte to look at past the window, keeps it.
  That edge is accepted: fetching 512,001 bytes would change the recorded
  `max_bytes`. An explicit `max_bytes = 524288` reads the complete lines
  up to byte 524,288 again.

### Redirect and safety reasons in the legacy frame (ROBO-bsloeclp)

Every legacy `robots` frame gains two character columns, `terminal_redirect_reason`
and `safety_block_reason`, between `body_truncated` and `body`, under the
one-schema rule of the columns above. `robots_fetch()` and
`allowed_by_robots_url()` fill them from the fetch, `allowed_by_robots_text()`
writes `"none"` and `NA` (no fetch took place), and
`as_legacy_robots_decisions_v1()` copies the v1 evidence's columns of the same
names, which already carried both. No v1 enum or column changes, so the engine
schema revision does not move. `robots_validate_url()` reads the two columns to
give redirect, transport and safety outcomes their own diagnostic codes;
`acquisition_failed` stays the code for an outcome no class covers.

### Redirect hops in the legacy frame (ROBO-cscdbael)

Every legacy `robots` frame gains a list column, `redirect_hops`, between
`safety_block_reason` and `body`, under the same one-schema rule. Each element
is the hop log of one source, with the name and shape of the v1 evidence
column: a list with one entry per 3xx met, each a list of `from_url`
(character), `status` (integer) and `location_target` (character, `NA` when
the response named no target). The log also records a hop that was not
followed (a refused downgrade under `strict`, the over-budget hop, a loop's
closing hop, a refused scheme); the first `redirect_count` hops are the ones
followed. `robots_fetch()` and `allowed_by_robots_url()` fill it from the
fetch, `allowed_by_robots_text()` writes `list(list())` (no fetch took place),
and `as_legacy_robots_decisions_v1()` copies the evidence's `redirect_hops`. No
v1 enum or column changes, so the engine schema revision does not move.
`robots_validate_url()` reads the followed hops to report an `https` to `http`
redirect that `safety_level = "crawler"` followed as
`redirect_downgrade_followed` (info), for a fetch that reached a body.

## Sibling compatibility

The supported first-release ranges are:

- sitemapr `>= 0.0.0.9000, < 0.2.0`;
- sitemap-validator `>= 1.0.0, < 2.0.0`.

Consumers must negotiate the contract ID and schema revision, not infer support
only from the robotstxtr package version.

## Registering another matcher backend

Backend dispatch and revision/capability metadata live together in
`R/engine-contract-v1.R`. `evaluate_rows_v1()` dispatches on the registry
entry alone, never on a backend's name (ROBO-bukqpjli): it collects the rows
that need a matcher, calls each backend's adapter once with all of its rows,
and scatters the decision frame back. Google, Yandex and Bing all sit behind
the same interface. The one exception is the disagreement flag (ADR 0002,
ROBO-bnvdmdjr): under `"rfc3986"` and `"whatwg"` it calls an adapter a
second time, with only the rows whose two URL forms differ, reading the
other form.

A **matcher adapter** is `callable(bodies, urls, product_tokens)`: a list of
raw bodies and two character vectors, one element per row. It returns a
**decision frame**, a data frame with one row per input row, in input order,
carrying `matcher_status`, `url_decision`, `reason`, `matched_line`,
`matched_rule_type`, `matched_rule_value`, `matcher_input_bytes`,
`matcher_body_truncated`, `error_stage`, `error_class`, `error_message` and
the list column `matched_rule_value_raw` (`matcher_decision_columns_v1()`).
Extra columns (`native_*`) and attributes (`n_parse_calls`) are allowed and
ignored, save `group_token`, `rfc9309_basis` and `rfc9309_basis_points`, which the evaluator copies into the results
(`NA` where the frame has none). An adapter may also take an optional
fourth argument, `crawler_profiles`: a data frame with one row per input
row, `parent_token` (`NA` for none) and `ignore_global`. The evaluator
resolves it per row from `crawler_tokens` (the `google` ruleset with the
`google` backend only; no profile elsewhere) and passes it only to a
callable whose formals name it, so the dispatch still reads the entry, not
the backend's name. Google's adapter takes it; Yandex's and Bing's do not,
and a three-argument fake is called as before (ROBO-fbbmvbob). Every
per-row outcome, an unsupported profile included, is a row;
an adapter aborts only on an internal invariant violation, and the evaluator
does not catch that abort. The evaluator checks each frame's row count and
columns (`check_matcher_output_v1()`) and fails with
`robotstxtr_matcher_output_invariant` when either is wrong, as it fails on a
status outside the published set.

The evaluator hands an adapter the readable body: a body cut at `max_bytes`
(read only under the `google` ruleset with the `google` backend) has its
partial last line dropped first, and each row's own cut is OR-ed into the
frame's `matcher_body_truncated`. In the Google adapter the matcher parses
each distinct body once, cut to Google's 512,000-byte window, and the line
collector reads each body that has a matched row once more; row for row it
gives what its reference row matcher `match_google_v1()` gives, and its
`matched_rule_value_raw` is `NULL`. A row with a parent token runs a second
matcher on its body's one parse, so a body is still parsed once per adapter
call; the row matcher runs each token on its own parse. The disagreement
flag's second call parses again only the bodies of its rows.

To add a backend without changing the core result schema:

1. complete the engine-profile gate: released contract, deterministic corpus,
   ABI and version review, provenance, and compatible licensing;
2. write its matcher adapter, returning the decision frame above;
3. atomically register that adapter, its exact revision, and its `available`
   capability in `engine_matcher_registry_v1()` under the explicit backend
   name; the registry invariants reject partial or inconsistent activation.
   A backend name the registry does not have yet must also be added to
   `engine_matchers_v1()` and to `engine_backend_capability_v1()`; the
   evaluator itself needs no change;
4. add its conformance corpus and end-to-end facade tests; the shape of its
   output is checked at run time, which
   `tests/testthat/test-engine-contract-invariants.R` tests; and
5. issue a new schema revision if any enum or column must change. Adding a
   backend implementation alone does not change the v1 result columns.

Tests swap an engine by swapping its registry entry (a fake registry passed
as `evaluate_rows_v1()`'s internal `matcher_registry` argument, or installed
for the public entry points with `local_matcher_registry()`), not by mocking
a matcher function. The public entry points take no registry.

Never route an unavailable backend to Google and never relabel Google matching
as RFC, Yandex, or Bing behavior.

A new backend must also declare its **token policy**: whether it accepts any
valid token as its own semantics (`arbitrary_valid`, as Google does for
group selection) or publishes a fixed set of recorded vendor profiles with
the core's generic token mode for every other token (`recorded_profiles`,
as Yandex and Bing are since schema revision `2026-12-07.1`; they were
`bounded_profiles`, refusing every other token, before it; RFC 9309 uses
`rfc9309`). This
boundary is published as data on the contract object as
`robots_engine_contract_v1()$matcher_capability`, keyed per backend with
`token_policy`, `matcher_semantics`, and a human-readable `note`. Google
accepting an arbitrary valid token yields Google parsing/matching semantics for
that token. Under the `google` ruleset, a token listed in `crawler_tokens`
also selects its group as Google documents for that crawler ("Google crawler
tokens" above): a crawler-aware layer, read from Google's documentation, not
from the crawler. For any other token, and under any other ruleset, the
result is never a claim of compatibility with — or a prediction of — the
crawler the token names.

## Accepted matcher-profile selectors

Amended 2026-12-07 (ROBO-bqfdoimn, schema revision `2026-12-07.1`,
`design/reader-token-model.md` sections 3.5 and 3.6): `bounded_profiles` is
now `recorded_profiles`. The published set is the backend's recorded
tokens, whose group selection the vendor was observed to use, and every
other token in RFC 9309's identifier grammar is decided by the vendored
core's generic token mode (`Policy::EvaluateToken`): the groups naming the
token whole, ASCII case-insensitively, else the `*` groups, else none,
`exact_else_wildcard` labeled `project_behavior`. The refusals this section
describes below are reached only by a token outside that grammar, which
the facades refuse as input first; `robots_resolve_matcher_profile_v1()`
returns a row for every in-grammar token, with `group_selection_provenance`
and `note`, and aborts on a token outside it with
`robots_invalid_product_token` and `robotstxtr_unresolvable_matcher_profile`.
The text below is kept as the record of the bounded contract.

A backend whose `token_policy` is `bounded_profiles` accepts a closed set of
selectors and rejects everything else. As of schema revision `2026-08-25.1`
that set is published, so a consumer can validate its configuration before
evaluating anything instead of discovering the mistake in the results.

Each such backend's `matcher_capability` entry carries three additional fields:

- `product_token_role` — always `matcher_profile_selector`. The value names
  what the token IS: a robots.txt `User-agent:` group selector, not an HTTP
  `User-Agent` crawler identity. RFC 9309 treats those as one namespace;
  Yandex does not, because its umbrella label `Yandex` is a group name no
  crawler ever sends.
- `product_token_comparison` — always `ascii_case_insensitive_exact`. ASCII
  case folding, exact whole-token match, no trimming, no prefix or suffix
  matching, no aliases.
- `supported_profiles` — a data frame with columns `profile_id`,
  `accepted_token`, `group_label`, `group_selection`, `profile_revision`.

`group_selection` is normative. Schema revision `2026-12-06.1` (ROBO-jtsmzesl,
at robotstxtbing 0.2.0 and robotstxtyandex 0.3.0) adds two values to the two it
had, `2026-12-25.1` (robotstxtyandex 0.5.0) a fifth, `ranked_names_only`, and
`2026-12-26.3` (robotstxtbing 0.5.0) a sixth, `exact_or_suffix_only`:

| value | meaning |
|---|---|
| `exact_else_wildcard` | Merge every group naming this token exactly. Only if no such group exists, merge the `User-agent: *` groups. |
| `exact_only` | Merge every group naming this token exactly, and never fall back to a wildcard group. A robots.txt containing only `User-agent: *` constrains this profile not at all. |
| `exact_or_suffix_else_wildcard` | Merge every group whose value is the token, or the token followed by `/`, a space or `*` (`bingbot/2.0`, `bingbot 2.0`, `bingbot*`; Bing rule B2, ROBO-mtjcdmjm) or by a dot or a digit (`bingbot2`; robotstxtbing 0.5.0, #127). Only if no such group exists, merge the `User-agent: *` groups. |
| `exact_or_suffix_only` | Merge every group whose value is the token, or the token followed by a dot or a digit and anything after it (`adidxbot2`, `adidxbot.x`; not `adidxbot/2.0`), and never fall back to a wildcard group (robotstxtbing 0.5.0, #127). |
| `prefix_else_wildcard` | Merge the groups whose value is the longest ASCII case-insensitive prefix of the robot's full name (`YandexBot/3.0`) at least `Yandex` long, so `Yandex`, `YandexB` and `YandexBot/3` groups select and a longer one wins. Only if no such group exists, merge the `User-agent: *` groups (ROBO-hegmdbon). |
| `ranked_names_only` | Merge the groups whose whole value, in any ASCII case, is a listed name of the highest rank present: `YandexAdditionalBot/1.0`; else `YandexAdditional`, `YandexAdditional/`, `YandexAdditional/1.0`, `YandexAdditionalBot`, `YandexAdditionalBot/`, `YandexAdditionalBot/1` or `YandexAdditionalBot/1.`. Never fall back to a wildcard group (robotstxtyandex 0.5.0, #93). |

The published sets:

| backend | `profile_id` | `accepted_token` | `group_selection` |
|---|---|---|---|
| `yandex` | `yandex` | `YandexBot` | `prefix_else_wildcard` |
| `yandex` | `yandex` | `Yandex` | `prefix_else_wildcard` |
| `yandex` | `yandex_additional_bot` | `YandexAdditionalBot` | `ranked_names_only` |
| `bing` | `bingbot` | `bingbot` | `exact_or_suffix_else_wildcard` |
| `bing` | `adidxbot` | `adidxbot` | `exact_or_suffix_only` |

`YandexBot` is the yandex profile's robot name and `Yandex` its alias: both
select the same profile and answer alike. Up to schema revision `2026-12-04.1`
the yandex profile accepted only `Yandex`, read as `exact_else_wildcard`, and
bingbot was `exact_else_wildcard`. The profiles within a backend are
**not interchangeable**, which is why the contract publishes rows rather than a
bare token vector. Ignoring `*` is vendor-neutral: the Yandex "Additional"
family and Bing's AdIdxBot both do. From `2026-12-06.1` until `2026-12-25.1`
YandexAdditionalBot was `exact_only`, by owner decision; the ranked names
replaced that. AdIdxBot was `exact_only` until `2026-12-26.3`.

A backend whose `token_policy` is `arbitrary_valid` (`google`) or `rfc9309`
publishes none of the three fields — its accepted set is not closed, so there
is nothing to enumerate. `rfc9309` is unbounded, so it publishes no profile
table (until schema revision `2026-12-04.1` it was `capability_unavailable`
too). It alone publishes `variant_points`, the register of its matcher's
variant points (id, clause, keyword, readings, the readings in R, `p`).

Its set is not closed, but it has a grammar. Since schema revision
`2026-11-22.1` (ROBO-mtmkpwuf) both backends publish
`product_token_grammar = "rfc9309_identifier"`: the token must be an RFC
9309 `identifier`, one or more of the ASCII letters, `_` and `-`, and
nothing else (§2.2.1, "MUST contain only uppercase and lowercase letters
('a-z' and 'A-Z'), underscores ('_'), and hyphens ('-')"). The ABNF's
`product-token` is `identifier / "*"`, but `*` names the wildcard group,
not a crawler, so a caller's own token must be an `identifier`. The bytes
are compared as bytes, so a letter outside ASCII, a latin1 byte or invalid
UTF-8 is not one. The contract validator refuses the field on a bounded
backend, its absence on an `arbitrary_valid` or `rfc9309` one, and any
other value.

The v1 facades screen the token against it on those two backends, under
every ruleset, as they screen an empty token: a row whose token is not an
`identifier` is `policy_status` and `matcher_status` `not_evaluated`,
`reason` and `policy_reason` `input_invalid`, `error_stage = "input"`,
`error_class = "robots_invalid_product_token"`, with no source and no
decision. `robots_evaluate_url_v1()` screens before the fetch, so the row
makes no request and an origin that would answer 404 does not turn it into
`allow_all`; a valid row on the same origin is fetched as before. An
`rfc9309`-backend row so refused moves from `capability_unavailable` to
`input_invalid` (a historical statement: since schema revision `2026-12-04.1`
a valid `rfc9309`-backend row is `evaluated`, so the refusal now moves it from
a decision to `input_invalid`). The reason is Google's matcher: it cuts each file
`User-agent` value at its first character outside `[A-Za-z_-]`
(`ExtractUserAgent`) and compares the cut value with the caller's token as
given, so such a token (`Googlebot/2.1`, a full HTTP `User-Agent` string, a
leading or trailing space, `*`, digits) can never name a group and silently
read `*`. Upstream ships `RobotsMatcher::IsValidUserAgentToObey()` for
callers (`src/robots.cc`), but `AllowedByRobots` does not apply it;
refusing is this package's policy. The
token is never trimmed or rewritten. `error_message` says the token is not
an RFC 9309 identifier, that a crawler's own product token must be one and
`*` names no crawler, and that it is the robots.txt group token, not the
HTTP `User-Agent` string, and names the leading run of identifier bytes,
when there
is one, as a hint only (`Googlebot` for `Googlebot/2.1`, `archive` for
`archive.org_bot`); it never echoes the token, which `robots_product_token`
carries. An `NA` or empty token keeps "Robots product token is missing or
empty.", and an invalid URL still wins over an invalid token. Since schema
revision `2026-11-28.3` the `yandex` and `bing` backends screen the token the
same way, and
`robots_resolve_matcher_profile_v1()` still returns an unbounded row for
any `google` or `rfc9309` token. The legacy functions read any token as
given.

`google` publishes `crawler_tokens` instead ("Google crawler tokens" above),
which lists not what it accepts but the tokens whose group selection the
`google` ruleset changes. Its `group_selection` takes `exact_only` or a
third value, `exact_else_parent_else_wildcard`, that only `crawler_tokens`
may use; the contract validator refuses it in a `supported_profiles` table,
and refuses `crawler_tokens` on a backend that is not `arbitrary_valid`.
`robots_resolve_matcher_profile_v1()` is unchanged: it still reports no
`group_selection` for a `google` token.

No selector that passes the screen above is refused any more: since schema
revision `2026-12-07.1` both backends decide it by their cores' generic mode.
Until then an unaccepted selector was no error at evaluation time, and the two
backends did not report it alike. The Bing core's status stays in the status
set, and the Yandex reason stays documented, but no facade row reaches them:

| backend | `matcher_status` | `reason` | `error_class` |
|---|---|---|---|
| `yandex` | `not_evaluated` | `unsupported_product_token` | `robots_unsupported_product_token` |
| `bing` | `unsupported_profile` | `unsupported_profile` | `robots_unsupported_profile` |

The Yandex shape was the quieter of the two: a caller who did not inspect
`reason` saw an evaluation in which nothing was decided, which reads like a
transport failure rather than a configuration mistake. This publication was
made to prevent that.

### The catch-all mode

`robots_evaluate_text_v1()` and `robots_evaluate_url_v1()` take
`catch_all = TRUE` since schema revision `2026-12-25.2` (#50). It asks what a
crawler may do that no group of the file names. RFC 9309 §2.2.1 gives it the
`User-agent: *` groups, and with none it may fetch everything.

- **It is an argument, not a token.** Any identifier can be the name of a group
  in some file, `sitemapr-catch-all` included, and would then decide.
  `robots_product_token` must be left out, or `NULL`. A token beside it is a call-level
  error of class `robotstxtr_catch_all_conflict`, because a crawler with a name
  is another question, and some of them read no `*` group (`exact_only`,
  `ranked_names_only`).
- **How it is matched.** Every matcher takes a token, so each body is matched
  with a word of letters that stands nowhere in it, in any case, and whatever
  bytes a reading drops (`unnamed_token_v1()`). No group can name that word, so
  no group that the engine reads as naming another crawler decides.
- **A line that is no group.** A `User-agent` line that the engine does not
  read as a group leaves its rules in the group above, as for every crawler.
  Under `rfc9309` that is any value that is not an `identifier`, `MJ12bot`
  for one: after a `*` group its rules decide, and `rfc9309_basis_points`
  holds `ua_value`. The mode does not change what the matcher reads.
- **Backends.** All four have the mode, and read the `*` groups as they do for a
  crawler they do not know. Under the `google` ruleset none of Google's crawler
  tokens applies.
- **Readers.** `readers$readers$catch_all` says which take it. `chatgpt` does
  not: ChatGPT-User obeys the OAI-SearchBot groups and never `*`, so the mode is
  a `robotstxtr_catch_all_conflict` there.
- **Rows.** `robots_product_token` is `NA`, `group_selection` is
  `wildcard_only`, and `group_token` is what the backend reports for a crawler
  that no group names. Every other column is that crawler's.
- `catch_all` is one `TRUE` or `FALSE` for the call; anything else is a
  call-level error of class `robotstxtr_invalid_catch_all`.

A caller finds out whether an installed robotstxtr has the mode by
`"catch_all" %in% names(formals(robotstxtr::robots_evaluate_url_v1))`.
