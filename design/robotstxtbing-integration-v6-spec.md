# `robotstxtbing` backend integration contract v6

- Status: superseded by [v7](robotstxtbing-integration-v7-spec.md). Owner-approved pin of 2026-12-26 (robotstxtr#129).
- Contract ID: `robotstxtr.bing-backend/v6`
- Supersedes: [`robotstxtbing-integration-v5-spec.md`](robotstxtbing-integration-v5-spec.md) (`robotstxtr.bing-backend/v5`)
- Host facade: `robotstxtr.engine-aware/v2`, activation schema revision `2026-07-24.1` (unchanged)
- Standalone engine: `robotstxtbing` **0.5.0**
- Sibling contract identity (literal): `robotstxtbing-v2` (unchanged)
- Semantic profiles: `bingbot-2026-12-26.1` + `adidxbot-2026-12-26.1`
- Sibling spec revision and evidence cutoff: `2026-12-26.1`, 2026-11-26
- Sibling spec copy: [`robotstxtbing-v2-spec.md`](robotstxtbing-v2-spec.md), pinned to `c924510`

This is a delta contract. It replaces the payload pin and identity of contract
v5 and records the behavior the new payload brings. Every clause of v5, and of
v4, v3 and v2 through it, that this document does not replace still binds, with
"0.4.0" read as "0.5.0" and the v5 pin read as the pin below. The key words keep
their v2 meaning.

## 1. Approved immutable pin

Owner approval of 2026-12-26:

| Field | Value |
| --- | --- |
| Library version | `0.5.0` |
| Tag | `0.5.0` |
| Tag object (the pin) | `14bcfdfa3306371481d3c5cf88047ce3bc85b4b8` |
| Tag target commit (`PayloadCommit`) | `c9245103e4daf6604ab6c2752435112a3905c1c7` |
| Audited commit | `a747ae6` (docs-only delta to `c924510`; no production byte differs) |
| Contract revision / parser revision | `0.5.0` / `0.5.0`, from `contract_info()` |
| Bingbot / AdIdxBot profile revisions | `bingbot-2026-12-26.1` / `adidxbot-2026-12-26.1` |
| Release manifest SHA-256 | `c5e278e730fc9e16860deb36a23d84cc5b4ec88e8c0a7765e859edd342033d07` |
| Static / shared source-archive SHA-256 | `9a7299ed…` / `8a1c1f55…` (full digests in the manifest) |
| Accepted expectations | 83 `tester_observed`: 45 Bingbot, 38 AdIdxBot (the same as 0.4.0) |

As in v2, the pin is the annotated tag object; its recorded target commit is
the source of every vendored byte. A moving branch, a tag without a recorded
target commit, or a sibling worktree is not a valid pin.

## 2. Identity

`inst/vendor/robotstxtbing/MANIFEST.dcf` carries `ContractId:
robotstxtr.bing-backend/v6` and `ContractFile:
design/robotstxtbing-integration-v6-spec.md`. The `MatcherRevision` format is
unchanged; its values are:

```text
robotstxtbing/0.5.0+payload.14bcfdfa3306371481d3c5cf88047ce3bc85b4b8;contract=robotstxtbing-v2;contract-rev=0.5.0;parser=0.5.0;bingbot=bingbot-2026-12-26.1;adidxbot=adidxbot-2026-12-26.1;manifest=c5e278e730fc9e16860deb36a23d84cc5b4ec88e8c0a7765e859edd342033d07
```

It is single-sourced in `bing_matcher_identity_v1()` (`R/engine-contract-v1.R`)
and byte-equals the manifest field. The compiled `contract_info()` receives the
same values through `BING_DEFS` in `src/Makevars` and `src/Makevars.win`.

## 3. Vendored file set

The 36 files of v5. Ten change: `include/robotstxtbing/{inventory.h,metadata.h,result.h}`,
`src/{access_grouping,candidate_rules,selection}.{cpp,h}` and
`src/metadata_extraction.cpp`. The object list, the Apache-2.0 disposition and
`inst/COPYRIGHTS` are unchanged.

## 4. Behavior the payload brings

From the 0.5.0 CHANGELOG, adopted as shipped (the sibling spec copy is the
authority). The names and lines of v5 §4 stay as they are.

1. **Lines with no colon between two `User-agent` lines** (sibling spec §9.3 rule
   2a; #76), for every token. A line of one word, whatever the word, no longer
   ends the run of names: `Foobar`. `Crawl-delay` followed by a value ends it:
   `Crawl-delay 5`. As before, `Foobar baz` ends it, and a line led by another
   directive name, such as `Disallow x`, does not (one of the forms of v5 §4.2
   acts as its directive for Bing's own crawlers).
2. **Names** (§8; #127), for Bingbot and AdIdxBot. A `User-agent` value that starts
   with the crawler's name, followed by a dot or an ASCII digit and anything
   after it, names the crawler: `bingbot2`, `adidxbot.x`. `/`, a space or `*`
   after the name still counts for Bingbot only. Every other token is compared
   whole.
3. **Inert characters** (§10; #127), for every token. A rule that holds `€`
   (U+20AC), `’` (U+2019) or `Đ` (U+0110) matches nothing, like the characters
   before them.
4. **Memory** (§14; #129). The memory and time of a parse grow in step with the
   body. `CrawlDelayEntry::group_agents` is an `AgentList`; the package reads no
   `crawl_delays()`.

Evidence for 1 to 3: Bing Webmaster Tools tester readings on 2026-12-12 and
2026-12-16, the same for Bingbot and AdIdxBot, of `Foobar`, `Crawl-delay 5`, the
four names with `2` and `.x`, and a `Disallow` with each character. The rest is
inferred: other words and values, other digits and text, other capitalization,
`Allow` rules, rules with `*` or `$`, and the generic token mode. No accepted
expectation covers any of it, and no crawler log confirms it.

## 5. Host behavior brought up to the pin

- **Selection modes.** `adidxbot` publishes a new `group_selection` value,
  `exact_or_suffix_only`, in place of `exact_only`; `bingbot` keeps
  `exact_or_suffix_else_wildcard`, which takes a dot and a digit too. Schema
  revision `2026-12-26.3`. No column and no policy revision changes.
- **Names in the validator.** `bing_agent_reading()` (R/reader-views.R) decides
  which crawler a `User-agent` value names, from `bing_name_suffixes`, a copy of
  the boundary bytes of the library's `selection.cpp`; every other check asks it.
- **Stacked runs.** `bing_colonless_kinds()` (R/reader-views.R) gives a line with
  no colon the part it has in rule 2a. `Crawl-delay 5` is now said to end the
  group, and a single word that is no field name to join it, as the tester showed
  on two dates. A line led by another field name, and a bare `Crawl-delay`, stay
  untested in the messages; a colon-less `Disallow` still names the similar line
  the tester saw.
- **Inert characters.** `bing_rule_inert_unicode` covers `€`, `’` and `Đ`
  (`bing_inert_points`, R/validate-bing-unicode.R), so
  `bing_rule_raw_non_ascii` no longer does.
- The Bing compact corpus keeps its 83 expectations and 243 cases.

## 6. Gates

The v5 §6 gates apply to this pin, with the changed cases of the 0.5.0 CHANGELOG
for Bingbot, for AdIdxBot in its own group and for a generic token. Added: the
memory that the matcher, the validator and the agent inspection need grows in
step with the file (`tests/testthat/test-bing-growth.R`).
