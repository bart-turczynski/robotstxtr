# `robotstxtbing` backend integration contract v5

- Status: **superseded by [`robotstxtbing-integration-v6-spec.md`](robotstxtbing-integration-v6-spec.md) on 2026-12-26 (#129); kept as the record of the 0.4.0 adoption. Was: owner-approved pin of 2026-12-24 (robotstxtr#92), implementation-authorizing for the re-vendor**
- Contract ID: `robotstxtr.bing-backend/v5`
- Supersedes: [`robotstxtbing-integration-v4-spec.md`](robotstxtbing-integration-v4-spec.md) (`robotstxtr.bing-backend/v4`)
- Host facade: `robotstxtr.engine-aware/v2`, activation schema revision `2026-07-24.1` (unchanged)
- Standalone engine: `robotstxtbing` **0.4.0**
- Sibling contract identity (literal): `robotstxtbing-v2` (unchanged)
- Semantic profiles: `bingbot-2026-12-24.1` + `adidxbot-2026-12-24.1`
- Sibling spec revision and evidence cutoff: `2026-12-24.1`, 2026-11-26
- Sibling spec copy: [`robotstxtbing-v2-spec.md`](robotstxtbing-v2-spec.md), pinned to `10a9404`

This is a delta contract. It replaces the payload pin and identity of contract
v4 and records the behavior the new payload brings. Every clause of v4, and of
v3 and v2 through it, that this document does not replace still binds, with
"0.3.0" read as "0.4.0" and the v4 pin read as the pin below. The key words keep
their v2 meaning.

## 1. Approved immutable pin

Owner approval of 2026-12-24:

| Field | Value |
| --- | --- |
| Library version | `0.4.0` |
| Tag | `0.4.0` |
| Tag object (the pin) | `acef122c7acf9aa84caab47d72a60da36d2f5b32` |
| Tag target commit (`PayloadCommit`) | `10a9404875aa0e89962831c500d2a5fb1677aff8` |
| Audited commit | `be3c2f2` (docs-only delta to `10a9404`; no production byte differs) |
| Contract revision / parser revision | `0.4.0` / `0.4.0`, from `contract_info()` |
| Bingbot / AdIdxBot profile revisions | `bingbot-2026-12-24.1` / `adidxbot-2026-12-24.1` |
| Release manifest SHA-256 | `8f9cb35a555e6280a15cfc3839f3108e4395f66ab90ae43b651c6e1cce20d1fe` |
| Static / shared source-archive SHA-256 | `d652f200…` / `f9ea4bbf…` (full digests in the manifest) |
| Accepted expectations | 83 `tester_observed`: 45 Bingbot, 38 AdIdxBot (the same as 0.3.0) |

As in v2, the pin is the annotated tag object; its recorded target commit is
the source of every vendored byte. A moving branch, a tag without a recorded
target commit, or a sibling worktree is not a valid pin.

## 2. Identity

`inst/vendor/robotstxtbing/MANIFEST.dcf` carries `ContractId:
robotstxtr.bing-backend/v5` and `ContractFile:
design/robotstxtbing-integration-v5-spec.md`. The `MatcherRevision` format is
unchanged; its values are:

```text
robotstxtbing/0.4.0+payload.acef122c7acf9aa84caab47d72a60da36d2f5b32;contract=robotstxtbing-v2;contract-rev=0.4.0;parser=0.4.0;bingbot=bingbot-2026-12-24.1;adidxbot=adidxbot-2026-12-24.1;manifest=8f9cb35a555e6280a15cfc3839f3108e4395f66ab90ae43b651c6e1cce20d1fe
```

It is single-sourced in `bing_matcher_identity_v1()` (`R/engine-contract-v1.R`)
and byte-equals the manifest field. The compiled `contract_info()` receives the
same values through `BING_DEFS` in `src/Makevars` and `src/Makevars.win`.

## 3. Vendored file set

The 36 files of v4. Five change: `include/robotstxtbing/{inventory.h,policy.h}`
and `src/{access_grouping.cpp,directive_lexer.cpp,directive_lexer.h}`. The
object list, the Apache-2.0 disposition and `inst/COPYRIGHTS` are unchanged.

## 4. Behavior the payload brings

From the 0.4.0 CHANGELOG, adopted as shipped (the sibling spec copy, §9.2.4,
is the authority). It replaces the table of v4 §4. **Bingbot and AdIdxBot read
the same names and lines; the generic token mode reads none of them.**

1. **Field names**, before a colon, with spaces and tabs around them trimmed:

   | Read as | As written, all lower case, all upper case | Only as written |
   | --- | --- | --- |
   | `Disallow` | `Disalow`, `Disallow-extra`, `Dissallow`, `Dissalow`, `Diasllow`, `Disallaw`, `Disallowed`, `Disalowed`, `Disallawx` | `DisallowAITraining`, `Disaloww` |
   | `Allow` | `Allowed` | `Allowº` (U+00BA) |
   | `User-agent` | `User agent`, `Useragent` | `User-agents` |

   No other capitalization, prefix or suffix counts.
2. **Lines with no colon**: `Disallow` followed by one space, one tab or three
   spaces and a path starting with `/`; `Disalow` or `Allow` followed by one
   space and such a path; and the exact line `User-agent Other`. Bare
   `Disallow`, a path without a leading `/`, `disallow /x` and
   `User-agent bingbot` stay ignored.
3. **Runs and groups.** These lines act as the directive they are read as: an
   `Allow` or `Disallow` form between two `User-agent` lines ends the run, and a
   `User-agent` form after a rule opens a new group.
4. **Rule limit.** Every `Allow` and `Disallow` form above counts toward the
   limit of 16,384 access rules for every token. A body over the limit only when
   they count is `rule_limit_exceeded` (`matcher_input_limit_exceeded`, no
   decision).
5. **`Policy::inventory(SelectionProfile)`** shows these lines as the profile
   reads them. `Policy::inventory()`, the diagnostics, `sitemaps()` and
   `crawl_delays()` do not change, so a line keeps `unknown_directive`,
   `non_ascii_directive_name` or `missing_colon`.

Evidence: each name, capitalization and form is a Bing Webmaster Tools tester
reading on two dates. Every `Allow` form rests on a contrast with a control,
since the tester names no line for an allow. No accepted expectation covers any
of them. The one check against a live crawler covers `Allow /t/` tied with
`Disallow: /t/`: Bingbot fetched the path under both orders, on one date
([crawler-malformed-rule-probes.md](crawler-malformed-rule-probes.md)).

## 5. Host behavior brought up to the pin

- **Diagnosed lines.** A line that carries a diagnostic and that a profile
  obeys is a rule or a `User-agent` line in that profile's reading. The
  validator takes the kind from the profile's inventory, not from the
  diagnostic, so `Allowº: /x` counts as the rule it is.
- **Validator.** `bing_rule_separator()` (R/validate-bing-unicode.R) splits a
  colon-less line where the library does, so the raw-character rows and the
  byte-order-mark row read such a line too. The advice of
  `accepted_missing_colon`, `accepted_directive_prefix_live` and the Bing notes
  no longer says that Bing ignores a line its crawlers obey.
- **Three readings.** The host still keeps a generic, a Bingbot and an AdIdxBot
  reading apart and names the crawlers that obey a line from the inventories.
  The two crawlers agree at this pin, so a message names both; a later pin may
  part them again.
- **Comparison.** The document-level rows of `robots_compare_documents()` show
  each reading that its tokens need, in place of Bingbot's for every token (#96;
  [document-comparison.md](document-comparison.md) section 5). This replaces that
  clause of v4 §5.
- The Bing compact corpus keeps its 83 expectations and 243 cases.

## 6. Gates

The v4 §6 gates apply to this pin, with the forms of §4. Added: the four tied
and colon-less bodies of the 0.4.0 CHANGELOG for Bingbot, for AdIdxBot in its
own group and for a generic token; and a comparison of 0.3.0 and 0.4.0 over the
package's test corpora, with every changed answer explained by §4.
