# `robotstxtbing` backend integration contract v7

- Status: owner-approved pin for robotstxtr 0.4.0, 2027-01-01
- Contract ID: `robotstxtr.bing-backend/v7`
- Supersedes: [v6](robotstxtbing-integration-v6-spec.md)
- Host facades: `robotstxtr.engine-aware/v1` and `/v2`
- Library contract: `robotstxtbing-v2`
- [Library spec](robotstxtbing-v2-spec.md) revision `2027-01-01.1`, evidence cutoff 2026-11-26

This replaces the pin and matcher identity in v6. The earlier contracts
still apply except where the following sections change them.

## 1. Approved immutable pin

| Field | Value |
| --- | --- |
| Library, contract and parser revisions | `0.6.0` |
| Annotated tag | `0.6.0` |
| Tag object | `6d3c40f11257231bc2e3048283d767226c22f7cb` |
| Target commit | `a873cbc5d80fd3f39c1cc162e5d6889c279760de` |
| Audited commit | `e8533961bf9d66a40e41a9c10b5d053a8f3fd3f2` |
| Bingbot profile | `bingbot-2027-01-01.1` |
| AdIdxBot profile | `adidxbot-2027-01-01.1` |
| Release manifest SHA-256 | `c97a4c84a0d1ac39271adfdbd2b04fc83757f816b06a8406d7d3bc424fd3a4ff` |
| Static archive SHA-256 | `7717dc9998a585b91cfea3aba4830b106cc946d125544efccb7ba63af9b9a14a` |
| Shared archive SHA-256 | `f5b1a0e6b5e3178b2cb67483beaca142348ea67ad391e5a991df71a54e64bf33` |

The audit document is the only change between the audited commit and the
tag target. The target supplies all 35 files in `src/vendor/robotstxtbing`.
The file set is v6's without `src/checked_size.h`. The object list, license
and notices stay the same.

## 2. Identity and binding

The manifest, `bing_matcher_identity_v1()` and the two Makevars files give
the same matcher identity. Both facades report this matcher revision.

```text
robotstxtbing/0.6.0+payload.6d3c40f11257231bc2e3048283d767226c22f7cb;contract=robotstxtbing-v2;contract-rev=0.6.0;parser=0.6.0;bingbot=bingbot-2027-01-01.1;adidxbot=adidxbot-2027-01-01.1;manifest=c97a4c84a0d1ac39271adfdbd2b04fc83757f816b06a8406d7d3bc424fd3a4ff
```

The binding parses each distinct file once. It visits rows in file and
token order, calls `Policy::PrepareToken` for each pair and keeps just one
evaluator at a time. It returns rows in input order. Only evaluated rows
get a selection. The inventory uses the same selection for its group lines.

## 3. Readings

1. **Index pages.** Bingbot and AdIdxBot also try an Allow whose last
   segment starts with the literal `index.htm` as the folder with a final
   `$`. For `/d/`, `Allow: /d/index.html` counts as four bytes. A tie favors
   Allow. The returned line and value are the original ones. A match of
   the original pattern still counts at its full length.
2. **Field name.** Bingbot alone reads `AllowAITraining` as `Allow`, in
   exactly that spelling.
3. **Groups.** For Bingbot, a bare `User-agent:` ends a group named only by
   `*` directly after a rule with a value. Blank and comment lines between
   them do not count. A space or comment after the colon keeps the group
   open. Rules left outside a group have no group ID in the inventory.
4. **First colon.** For both crawlers, an access name followed by a space
   or slash and text before the colon takes its value from after that
   colon. This includes the spellings each crawler accepts. For example,
   `Disalow /a:/b` blocks `/b`. Diagnostics keep the ordinary parser's
   reading.

The other tokens keep their ordinary reading. Lines recognized as rules
for either crawler count toward the 16,384-rule limit for all tokens.
[Tester coverage](tester-shape-coverage.md) distinguishes observations
from inferences. These are matcher rules. No crawler log establishes them.

## 4. Host and checks

The validator compares group membership as well as line kinds before
sharing a reading. Its index-page advice asks each reader about the folder
with and without Allows and tests the suggested rules before naming them.
The matcher decides priority and attribution.

The v6 checks apply. The corpus still has 83 accepted expectations (45
Bingbot and 38 AdIdxBot), projected onto 243 cases in 121 bodies. Its
provenance and the vendor manifest carry this pin. The matcher tests also
check both profiles and an ordinary token outside the accepted corpus.
