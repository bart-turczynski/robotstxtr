# `robotstxtyandex` backend integration contract v2

- Status: **superseded by [v3](robotstxtyandex-integration-v3-spec.md) on 2026-12-24 (#93)**; was: owner-approved pin of 2026-12-07 (ROBO-jtsmzesl; 0.3.0 approved 2026-12-06, re-pinned to 0.3.1); implementation-authorizing for the re-vendor
- Contract ID: `robotstxtr.yandex-backend/v2`
- Contract revision: `2026-12-06.1`
- Supersedes: [`robotstxtyandex-integration-v1-spec.md`](robotstxtyandex-integration-v1-spec.md) (`robotstxtr.yandex-backend/v1`, revision `2026-07-18.2`)
- Host facade: `robotstxtr.engine-aware/v1` and `/v2` (unchanged)
- Manifest schema revision: `2026-12-04.1` (unchanged)
- Standalone engine: `robotstxtyandex` **0.3.1**
- Behavioral profile: `yandex-0.2.0`

This is a delta contract. It replaces the payload pin, identity and vendored
file set of contract v1 and records the behavior the new payload brings. Every
clause of v1 that this document does not replace still binds, with "0.2.0"
read as "0.3.1", `yandex-0.1.0` as `yandex-0.2.0` and the v1 pin as the pin
below: the axes, the supported tokens (§5), the standalone API (§6), dispatch
(§7), native input and lifetime (§8), the request-target extractor (§9), the
result mapping and exact-byte representation (§10–§11), policy and size limits
(§12), the build (§13), provenance and legal (§14) and the gates (§16). The
key words keep their v1 meaning.

## 1. Approved immutable pin

Owner approval of 2026-12-07, replacing the 0.3.0 pin approved on 2026-12-06:

| Field | Value |
| --- | --- |
| Library version | `0.3.1` |
| Tag | `0.3.1` |
| Tag object | `0712132181a2780af08a961d62d216c404e3d2f1` |
| Payload commit (the pin) | `3d04ea35abb88044b07ac23f72884877a715328e` |
| Profile | `yandex-0.2.0` |
| Accepted corpus revision | `c6c942c1d82df592b0840afe047069bd0e47c646` |
| Profile source revision | `c6c942c1d82df592b0840afe047069bd0e47c646` |
| Evidence snapshot | `049f43f283e3f8bd9d339cfcdc4df7da98d21e7be39a86e153073b610abff4b3` |
| Payload archive SHA-256 | `b6ea5e6febb413c2a8e4e116bdca486efaad9eca7950357c6b528427dda83e86` |
| Accepted expectations | 442: 414 oracle-observed, 28 documented; 6 candidates |

As in v1, the payload identity is the commit; the tag object is recorded so
the pin resolves deterministically. `c6c942c` is the main-line merge at which
the `yandex-0.2.0` behavior and corpus were complete; the release commit
changes no behavior. 0.3.1 is a patch release of 0.3.0 (payload `607912a`,
tag object `07b18756`): `SelectorFor` no longer references `std::abort`,
which `R CMD check` reports in compiled code. It changes no decision, status
or diagnostic, and only `library_version` moves in the identity
(robotstxtyandex `docs/RELEASE_0_3_1.md`, YDX-kguojnrj). The evidence snapshot reproduces from `c6c942c` with
`git archive --format=tar.gz --prefix=robotstxtyandex-yandex-0.2.0/`. The
archive digest is the v1 handoff recipe
(`git archive --format=tar.gz --prefix=robotstxtyandex-0.3.1/ 3d04ea3`),
computed at import, since robotstxtyandex publishes none for 0.3.1.

## 2. Identity

`inst/vendor/robotstxtyandex/MANIFEST.dcf` carries `ContractId:
robotstxtr.yandex-backend/v2`, `ContractRevision: 2026-12-06.1` and
`ContractFile: design/robotstxtyandex-integration-v2-spec.md`. The
`MatcherRevision` format is unchanged; its values are:

```text
robotstxtyandex/0.3.1+payload.3d04ea35abb88044b07ac23f72884877a715328e;profile=yandex-0.2.0;corpus=c6c942c1d82df592b0840afe047069bd0e47c646;evidence=049f43f283e3f8bd9d339cfcdc4df7da98d21e7be39a86e153073b610abff4b3;profile-source=c6c942c1d82df592b0840afe047069bd0e47c646
```

It is single-sourced in `yandex_matcher_identity_v1()`
(`R/engine-contract-v1.R`), byte-equals the manifest field, and matches the
five identity fields `src/version.cc` returns.

## 3. Vendored file set

22 files: 5 public headers, 8 production translation units, 7 private headers
(new: `src/ascii.h`) and the 2 legal files. Upstream dropped a trailing blank
line from `LICENSE` and `NOTICE`; the vendored copies follow it byte for byte.
The object list in `src/Makevars` is unchanged and the MIT disposition and
`inst/COPYRIGHTS` are unchanged.

## 4. Behavior the payload brings

From `docs/RELEASE_0_3_0.md`, adopted as shipped; 0.3.1 adds no behavior. Each item's evidence is in
the standalone corpus at `c6c942c`.

1. **Y1.** A leading byte-order mark is skipped.
2. **Y3.** Whitespace before the colon of a directive is allowed.
3. **Y4.** Request targets are normalized before matching: escapes of
   unreserved characters are decoded and bytes at or above 0x80 are escaped.
   A rule written with raw non-ASCII bytes can no longer match.
4. **Y7.** Escapes in the target are upper-cased, so a rule with a lower-case
   escape can no longer match.
5. **Unmatchable rules.** The parser reports a new `unmatchable_rule`
   diagnostic for the rules Y4 and Y7 make unmatchable.
6. **Y5** (amended by v4 §4: a line without a colon does not). Any line other than `User-agent` ends a stack of `User-agent`
   lines.
7. **Y6.** A bare CR ends a line.
8. **Y8.** An empty `User-agent` inside a stack keeps the group.
9. **Product-token selection.** The profile's canonical name is `YandexBot`,
   with `Yandex` as an alias; a `User-agent` value selects it when it is the
   longest ASCII case-insensitive prefix of `YandexBot/3.0`, at least 6 bytes
   long.
10. **Raw `#`.** A target holding a raw `#` is detected and reported as an
    invalid request target with default allow.
11. **API addition.** `EvaluateToken`, a generic token mode.

The adapter keeps calling `Policy::Parse` and `Policy::EvaluateChecked` (v1
§6) and binds none of the additions; the `EvaluationStatus` set is unchanged,
so the v1 status mapping holds without change. Item 10 cannot arise through
the adapter: the package-owned extractor (v1 §9) already removes the fragment.
Parse diagnostics stay out of access semantics (v1 §8), so item 5 is not
surfaced.

> **Amendment (2026-12-07, ROBO-bqfdoimn, U4).** The adapter now binds
> `Policy::EvaluateToken` (item 11) in place of `Policy::EvaluateChecked`:
> same status and match for `YandexBot`, `Yandex` and `YandexAdditionalBot`,
> the generic mode for any other in-grammar token, and the selection tier
> reported as `group_token`. The `EvaluationStatus` set, and so the v1
> mapping, is unchanged. See [design/reader-token-model.md](reader-token-model.md) sections 8 and 9.

## 5. Host behavior brought up to the pin

The re-vendor changes no R adapter code. The host surfaces that described
0.2.0 behavior were brought up to this pin in the second phase of
ROBO-jtsmzesl (2026-12-06):

- the accepted product tokens and the published `group_selection` metadata:
  `YandexBot` and its alias `Yandex` on profile `yandex` in
  `prefix_else_wildcard` (item 9, ROBO-hegmdbon), and `YandexAdditionalBot`
  in `exact_only`, at schema revision `2026-12-06.1`;
- the compact Yandex corpus (`inst/yandex-corpus`,
  `dev/gen-yandex-corpus.R`), projected at `c6c942c`/`yandex-0.2.0`;
- the validator's Yandex line model for stacked groups (Y5, Y8); and
- `design/engine-disagreements.md` verdicts and `design/engine-profiles.md`
  tags for the classes these behaviors decide.

## 6. Recorded decisions

- **Target normalization against the URL-step decision.** On 2026-12-02 the
  owner decided (ROBO-polznjqh, ROBO-spssfbdo, ROBO-wutugtnc) that target
  escaping belongs in a robotstxtr URL-step layer, not in a backend. Items 3
  and 4 put it inside the library. Owner decision 2026-12-06: accept
  library-side target normalization (Y4/Y7) for now; moving it into the
  yandex reader's URL steps is ROBO-oxllshcb.
- **YandexAdditionalBot.** The release notes leave its selection open. Owner
  decision 2026-12-06: it keeps exact matching, selected by neither the
  YandexBot prefix rule nor `*`; the adapter keeps accepting it as a token.

## 7. Gates

The v1 §16 gates apply to this pin: `dev/verify-yandex-vendor.R` (every
vendored file against the manifest), the manifest and identity tests, the
facade tests and the Google and Bing non-regression suite. Expectations that
pinned 0.2.0 behavior the payload intentionally changes are re-pinned to the
new exact values; none is loosened. The corpus provenance cross-check
(`verify_yandex_corpus()`, now run by `test-spec-vendor-corpora.R`) passes again once the compact
corpus is projected at this pin.
