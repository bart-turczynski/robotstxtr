# `robotstxtbing` backend integration contract v4

- Status: **superseded by [`robotstxtbing-integration-v5-spec.md`](robotstxtbing-integration-v5-spec.md) on 2026-12-24 (#86); kept as the record of the 0.3.0 adoption. Was: owner-approved pin of 2026-12-13 (ROBO-tteivedo), implementation-authorizing for the re-vendor**
- Contract ID: `robotstxtr.bing-backend/v4`
- Supersedes: [`robotstxtbing-integration-v3-spec.md`](robotstxtbing-integration-v3-spec.md) (`robotstxtr.bing-backend/v3`)
- Host facade: `robotstxtr.engine-aware/v2`, activation schema revision `2026-07-24.1` (unchanged)
- Standalone engine: `robotstxtbing` **0.3.0**
- Sibling contract identity (literal): `robotstxtbing-v2` (unchanged)
- Semantic profiles: `bingbot-2026-12-13.1` + `adidxbot-2026-12-13.1`
- Sibling spec revision and evidence cutoff: `2026-12-13.1`, 2026-11-26
- Sibling spec copy: [`robotstxtbing-v2-spec.md`](robotstxtbing-v2-spec.md), pinned to `7b9e479`

This is a delta contract. It replaces the payload pin and identity of contract
v3 and records the behavior the new payload brings. Every clause of v3, and of
v2 through it, that this document does not replace still binds, with "0.2.0"
read as "0.3.0" and the v3 pin read as the pin below. The amendments of v3 §4
(`Policy::EvaluateToken`, the inventory routine) stay in force, the second as
extended in §5 here. The key words keep their v2 meaning.

## 1. Approved immutable pin

Owner approval of 2026-12-13:

| Field | Value |
| --- | --- |
| Library version | `0.3.0` |
| Tag | `0.3.0` |
| Tag object (the pin) | `9d871d90345cabcb42077736c528e076b53b6ea1` |
| Tag target commit (`PayloadCommit`) | `7b9e4796e949946917a42270483234bc7c7ef743` |
| Audited commit | `12084f8` (docs-only delta to `7b9e479`; no production byte differs) |
| Contract revision / parser revision | `0.3.0` / `0.3.0`, from `contract_info()` |
| Bingbot / AdIdxBot profile revisions | `bingbot-2026-12-13.1` / `adidxbot-2026-12-13.1` |
| Release manifest SHA-256 | `ac06db182517507541ef8aa1229247d012fb3707b5066335a3acd703920f8c3e` |
| Static / shared source-archive SHA-256 | `2021da40…` / `956ddf14…` (full digests in the manifest) |
| Accepted expectations | 83 `tester_observed`: 45 Bingbot, 38 AdIdxBot (the same as 0.2.0) |

As in v2, the pin is the annotated tag object; its recorded target commit is
the source of every vendored byte. A moving branch, a tag without a recorded
target commit, or a sibling worktree is not a valid pin.

## 2. Identity

`inst/vendor/robotstxtbing/MANIFEST.dcf` carries `ContractId:
robotstxtr.bing-backend/v4` and `ContractFile:
design/robotstxtbing-integration-v4-spec.md`. The `MatcherRevision` format is
unchanged; its values are:

```text
robotstxtbing/0.3.0+payload.9d871d90345cabcb42077736c528e076b53b6ea1;contract=robotstxtbing-v2;contract-rev=0.3.0;parser=0.3.0;bingbot=bingbot-2026-12-13.1;adidxbot=adidxbot-2026-12-13.1;manifest=ac06db182517507541ef8aa1229247d012fb3707b5066335a3acd703920f8c3e
```

It is single-sourced in `bing_matcher_identity_v1()` (`R/engine-contract-v1.R`)
and byte-equals the manifest field. The compiled `contract_info()` receives the
same values through `BING_DEFS` in `src/Makevars` and `src/Makevars.win`.

## 3. Vendored file set

The 36 files of v3. Nine change: `include/robotstxtbing/{inventory.h,policy.h}`
and `src/{access_grouping.cpp,access_grouping.h,directive_lexer.cpp,directive_lexer.h,parser.cpp,parser.h,policy.cpp}`.
The object list, the Apache-2.0 disposition and `inst/COPYRIGHTS` are
unchanged.

## 4. Behavior the payload brings

From the 0.3.0 CHANGELOG, adopted as shipped (the sibling spec copy, §9.2.4,
is the authority):

1. **Eleven misspelled field names.** Each counts only in exactly this spelling
   and capitalization, before a colon, with spaces and tabs around it trimmed:

   | Name | Read as | Bingbot | AdIdxBot |
   | --- | --- | --- | --- |
   | `Disalow`, `Disallow-extra` | `Disallow` | yes | yes |
   | `Dissallow`, `Dissalow`, `Diasllow`, `Disallaw`, `Disallowed`, `Disalowed`, `Disallawx` | `Disallow` | yes | no |
   | `User agent` | `User-agent` | yes | yes |
   | `Useragent` | `User-agent` | yes | no |

   The generic token mode obeys none of them. The diagnostics
   (`unknown_directive` stays), `sitemaps()` and `crawl_delays()` do not
   change.
2. **Rule limit.** A line with one of the nine `Disallow` misspellings counts
   toward the limit of 16,384 access rules for every token. A body over the
   limit only when they count is now `rule_limit_exceeded`, which the v2
   status mapping already carries: `matcher_status`
   `matcher_input_limit_exceeded`, no decision.
3. **`Policy::inventory(SelectionProfile)`**: the parse inventory as one
   profile reads the body. `Policy::inventory()` keeps the canonical reading.

Evidence: every "yes" is a Bing Webmaster Tools tester reading on at least two
dates. AdIdxBot's `User agent` is weaker: it rests on an allow. No accepted
expectation covers any of the eleven names and no crawler log confirms them.

## 5. Host behavior brought up to the pin

- **One reading per view.** `robotstxtr_bing_inventory_()` takes a reading,
  `canonical`, `bingbot` or `adidxbot`, and takes `groups`, `rules`,
  `other_lines` and `selected` from it. A token of another reading is an
  error. `bing_token_reading()` (R/bing-native.R) maps a token to its reading.
- **No token.** `parse_inventory_v1()` and
  `robots_inspect_user_agents(backend = "bing")` read as Bingbot.
- **Comparison.** Each cell of `robots_compare_documents()` joins the reading
  of its own token; the document-level rows use Bingbot's.
- **Validator.** It keeps a generic, a Bingbot and an AdIdxBot reading apart,
  counts each only in a group that crawler can select, and names the crawler
  where they differ.
- The Bing compact corpus keeps its 83 expectations and 243 cases.

## 6. Gates

The v3 §7 gates apply to this pin. Added: the eleven names for each profile
and a generic token, with the spellings that stay unread; agreement of
`selected` and `matched_line` with the inventory; and the rule limit.
