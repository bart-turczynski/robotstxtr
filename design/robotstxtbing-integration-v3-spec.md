# `robotstxtbing` backend integration contract v3

- Status: **superseded by [`robotstxtbing-integration-v4-spec.md`](robotstxtbing-integration-v4-spec.md) on 2026-12-13 (ROBO-tteivedo); kept as the record of the 0.2.0 adoption. Was: owner-approved pin of 2026-12-06 (ROBO-jtsmzesl), implementation-authorizing for the re-vendor**
- Contract ID: `robotstxtr.bing-backend/v3`
- Supersedes: [`robotstxtbing-integration-v2-spec.md`](robotstxtbing-integration-v2-spec.md) (`robotstxtr.bing-backend/v2`)
- Host facade: `robotstxtr.engine-aware/v2`, activation schema revision `2026-07-24.1` (unchanged)
- Standalone engine: `robotstxtbing` **0.2.0**
- Sibling contract identity (literal): `robotstxtbing-v2` (unchanged)
- Semantic profiles: `bingbot-2026-12-05.1` + `adidxbot-2026-12-05.1`
- Sibling spec revision and evidence cutoff: `2026-12-05.1`, 2026-11-26
- Sibling spec copy: [`robotstxtbing-v2-spec.md`](robotstxtbing-v2-spec.md), pinned to `dd5063b`

This is a delta contract. It replaces the payload pin, identity and vendored
file set of contract v2 and records the behavior the new payload brings. Every
clause of v2 that this document does not replace still binds, with "0.1.0"
read as "0.2.0" and the v2 pin read as the pin below: the four axes, the
supported tokens (§5), the standalone API (§6, extended below), dispatch (§7),
native input and lifetime (§8), the request-target extractor (§9), the result
mapping and exact-byte representation (§10–§11), policy and limits (§12), the
build (§13), provenance and legal (§14), the v2 facade (§15) and the gates
(§16). The key words keep their v2 meaning.

## 1. Approved immutable pin

Owner approval of 2026-12-06:

| Field | Value |
| --- | --- |
| Library version | `0.2.0` |
| Tag | `0.2.0` |
| Tag object (the pin) | `22ba1b6fd1e6ba279b4866050c1114c9ad994bd1` |
| Tag target commit (`PayloadCommit`) | `dd5063b0093c5c800ceff69c7ad04a60b84a7132` |
| Audited commit | `0ea2f57` (docs-only delta to `dd5063b`; no production byte differs) |
| Contract revision / parser revision | `0.2.0` / `0.2.0`, from `contract_info()` |
| Bingbot / AdIdxBot profile revisions | `bingbot-2026-12-05.1` / `adidxbot-2026-12-05.1` |
| Release manifest SHA-256 | `8a53e87d8b9ad6944102e91954c75fb8e65103bd2ac46f4de883875d2a82ec02` |
| Static / shared source-archive SHA-256 | `c306dc68…` / `87266a01…` (full digests in the manifest) |
| Accepted expectations | 83 `tester_observed`: 45 Bingbot, 38 AdIdxBot |

As in v2, the pin is the annotated tag object; its recorded target commit is
the source of every vendored byte. A moving branch, a tag without a recorded
target commit, or a sibling worktree is not a valid pin.

## 2. Identity

`inst/vendor/robotstxtbing/MANIFEST.dcf` carries `ContractId:
robotstxtr.bing-backend/v3` and `ContractFile:
design/robotstxtbing-integration-v3-spec.md`. The `MatcherRevision` format is
unchanged; its values are:

```text
robotstxtbing/0.2.0+payload.22ba1b6fd1e6ba279b4866050c1114c9ad994bd1;contract=robotstxtbing-v2;contract-rev=0.2.0;parser=0.2.0;bingbot=bingbot-2026-12-05.1;adidxbot=adidxbot-2026-12-05.1;manifest=8a53e87d8b9ad6944102e91954c75fb8e65103bd2ac46f4de883875d2a82ec02
```

It is single-sourced in `bing_matcher_identity_v1()` (`R/engine-contract-v1.R`)
and byte-equals the manifest field. The compiled `contract_info()` receives the
same values through `BING_DEFS` in `src/Makevars` and `src/Makevars.win`.

## 3. Vendored file set

36 files, against 35 in v2: 8 public headers (new:
`include/robotstxtbing/inventory.h`), 14 production translation units, 12
private headers and the 2 legal files. The object list in `src/Makevars` is
unchanged; `inventory.h` is a header only. The Apache-2.0 disposition and
`inst/COPYRIGHTS` are unchanged.

## 4. Behavior the payload brings

From the 0.2.0 CHANGELOG, adopted as shipped (the sibling spec copy is the
authority for each):

1. **Line ends.** A lone CR, and CR CR LF, end a physical line.
2. **Suffix selection (B2).** A `User-agent` value `bingbot/`, `bingbot ` or
   `bingbot*` selects the Bingbot profile's group.
3. **Rule 2a.** An unrecognized line with no colon ends a stacked
   `User-agent` run.
4. **Inert non-ASCII rules.** An Allow or Disallow rule holding U+0081, U+008D,
   U+008F, U+0090, U+009D, a character in U+00A0–U+00FF, or the combining marks
   U+0301, U+0304, U+0305, U+0308, U+030A or U+0327 is inert, with no
   diagnostic.
5. **API additions.** `Policy::EvaluateToken` (generic token mode),
   `Policy::inventory()` and `inventory.h`, and value-preserving `Policy`
   moves.

The adapter keeps calling `Policy::Parse` and `Policy::Evaluate` (v2 §6) and
binds none of the additions; the `EvaluationStatus` and `ParseStatus` sets are
unchanged, so the v2 status mapping holds without change.

> **Amendment (2026-12-07, ROBO-bqfdoimn, U4).** The adapter now binds
> `Policy::EvaluateToken` in place of `Policy::Evaluate`: same status and
> decision for `bingbot` and `adidxbot`, the generic mode for any other
> in-grammar token, and the selection tier reported as `group_token`. The
> status sets, and so the v2 mapping, are unchanged; `Policy::inventory()`
> stays unbound (ROBO-clmquwuo). See [design/reader-token-model.md](reader-token-model.md) sections 8 and 9.

> **Amendment (2026-12-07, ROBO-clmquwuo).** The binding now reads
> `Policy::inventory()` and `ParseResult::diagnostics` through a separate
> routine, `robotstxtr_bing_inventory_()` (src/bing_binding.cpp), which
> parses each body once and also reports, per token, the start lines of the
> groups `EvaluateToken`'s selection uses. The evaluation batch,
> `robotstxtr_bing_eval_batch_()`, is unchanged, so no decision moves. The
> parse inventory's Bing view and the document comparator read it; see
> [design/document-comparison.md](document-comparison.md) sections 5 and 7.

## 5. Host behavior brought up to the pin

The re-vendor changed no R adapter code. ROBO-jtsmzesl phase 2 brought the
host surfaces that described 0.1.0 behavior up to the pin:

- the published `group_selection` metadata for `bingbot` is now
  `exact_or_suffix_else_wildcard` (B2; ROBO-mtjcdmjm);
- the validator's Bing line model ends a stacked run at a colon-less line led
  by a word that names no field (rule 2a), and keeps calling one led by a
  known field name untested; its byte-order-mark message matches bingbot by
  B2;
- the Bing compact corpus (`inst/bing-corpus`, `dev/gen-bing-corpus.R`) is
  projected at the 0.2.0 accepted set; and
- `design/engine-disagreements.md` verdicts and `design/engine-profiles.md`
  tags record the classes these behaviors decide.

## 6. Open points

- **Target escaping.** The owner decided on 2026-12-02 (ROBO-polznjqh,
  ROBO-spssfbdo, ROBO-wutugtnc) that target escaping belongs in a robotstxtr
  URL-step layer, not in a backend. Bing's inert non-ASCII set acts on rules,
  not targets, so it does not conflict; the Yandex payload's target
  normalization does (see the Yandex contract v2).

## 7. Gates

The v2 §16 gates apply to this pin: `dev/verify-bing-vendor.R` (every vendored
file against the manifest, the compact corpus, legal material), the manifest
and identity tests, the facade tests and the Google and Yandex non-regression
suite. Expectations that pinned 0.1.0 behavior the payload intentionally
changes are re-pinned to the new exact values; none is loosened.
