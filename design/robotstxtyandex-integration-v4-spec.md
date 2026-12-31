# `robotstxtyandex` backend integration contract v4

- Status: **owner-approved pin of 2026-12-30 (robotstxtr#203); implementation-authorizing for the re-vendor**
- Contract ID: `robotstxtr.yandex-backend/v4`
- Contract revision: `2026-12-31.1`
- Supersedes: [`robotstxtyandex-integration-v3-spec.md`](robotstxtyandex-integration-v3-spec.md) (`robotstxtr.yandex-backend/v3`, revision `2026-12-24.1`)
- Host facade: `robotstxtr.engine-aware/v1` and `/v2` (unchanged)
- Manifest schema revision: `2026-12-04.1` (unchanged)
- Standalone engine: `robotstxtyandex` **0.6.0**
- Behavioral profile: `yandex-0.4.0`

This is a delta contract. It replaces the payload pin and identity of contract
v3 and records the behavior the new payload brings. Every clause of v3, and of
v2 and v1 through it, that this document does not replace still binds, with
"0.5.0" read as "0.6.0", `yandex-0.3.0` as `yandex-0.4.0` and the v3 pin as the
pin below. The key words keep their v1 meaning.

## 1. Approved immutable pin

Owner approval of 2026-12-30, recorded on robotstxtr#203:

| Field | Value |
| --- | --- |
| Library version | `0.6.0` |
| Tag | `0.6.0` |
| Tag object | `45dfdb862582532194e5009b6bbd3a88e81a1c92` |
| Payload commit (the pin) | `a3599b02aede046ccb73ab7c28dc074ccc510def` |
| Profile | `yandex-0.4.0` |
| Accepted corpus revision | `d2a7221856e920c2e7a5f4c8f3c351de63a01d98` |
| Profile source revision | `d2a7221856e920c2e7a5f4c8f3c351de63a01d98` |
| Evidence snapshot | `1273056693f01011f7d051f2101fb4e9d63a0e406b5852ba596f246e755955e7` |
| Payload archive SHA-256 | `9f3e5786fb3b67740aab1e37a24d61c531aa11decdde2d28fce8ee66ffb1d59e` |
| Accepted expectations | 571: 543 oracle-observed, 28 documented; 0 candidates |

As in v1, the payload identity is the commit; the tag object is recorded so
the pin resolves deterministically. `d2a7221` is the main-line merge at which
the `yandex-0.4.0` behavior and corpus were complete. The evidence snapshot
reproduces from `d2a7221` with `git archive --format=tar.gz
--prefix=robotstxtyandex-yandex-0.4.0/`, and the payload archive from `a3599b0`
with the prefix `robotstxtyandex-0.6.0/`; both were reproduced for this import.

## 2. Identity

`inst/vendor/robotstxtyandex/MANIFEST.dcf` carries `ContractId:
robotstxtr.yandex-backend/v4`, `ContractRevision: 2026-12-31.1` and
`ContractFile: design/robotstxtyandex-integration-v4-spec.md`. The
`MatcherRevision` format is unchanged; its values are:

```text
robotstxtyandex/0.6.0+payload.a3599b02aede046ccb73ab7c28dc074ccc510def;profile=yandex-0.4.0;corpus=d2a7221856e920c2e7a5f4c8f3c351de63a01d98;evidence=1273056693f01011f7d051f2101fb4e9d63a0e406b5852ba596f246e755955e7;profile-source=d2a7221856e920c2e7a5f4c8f3c351de63a01d98
```

It is single-sourced in `yandex_matcher_identity_v1()`
(`R/engine-contract-v1.R`), byte-equals the manifest field, and matches the
five identity fields `src/version.cc` returns.

## 3. Vendored file set

21 files: 6 public headers, 7 production translation units, 6 private headers
and the 2 legal files. `src/policy_engine.cc` and `src/policy_engine.h` left the
set, since their code is in `src/policy.cc`, and so `policy_engine.o` left the
object lists of `src/Makevars` and `src/Makevars.win`. Nine files differ from
0.5.0's: `include/robotstxtyandex/policy.h`, and in `src/` `crawler_selector.cc`,
`crawler_selector.h`, `directive_lexer.cc`, `directive_lexer.h`, `parser_ir.cc`,
`parser_ir.h`, `policy.cc` and `version.cc`. The MIT disposition and
`inst/COPYRIGHTS` are unchanged.

## 4. Behavior the payload brings

From `docs/RELEASE_0_6_0.md`, adopted as shipped. One rule bears on a decision:
**a line without a colon between two `User-agent` lines is skipped**, so the two
lines name one group (`Foobar`, `Crawl-delay 5`, `Disallow /x`). It amends item 6
(Y5) of v2 §5: any line but `User-agent` and a line without a colon ends the
list of names.

- It holds for every crawler name, and for the groups the inventory and the
  selection report.
- An empty `User-agent:` after such a line stays in the list, so the rules after
  it belong to the names before it.
- A colon in a trailing comment does not count as one. A line that starts with
  a colon ends the list.

Evidence: five line kinds (`Foobar`, `Foobar baz`, `Crawl-delay 5`,
`Disallow /own`, `Disalow /own`) in Yandex's tester on 2026-12-27 and
2026-12-30, with the same answers. No evidence covers a line that starts with a
colon, or one whose only colon is in a comment; both readings are the library's
policy, and no served file or crawler log confirms the rule.

**API addition.** `Policy::MatcherFor(product_token)` returns a `TokenMatcher`,
which picks a crawler's groups once. `Evaluate(target)` gives the status and
match of `EvaluateToken`, and `selection()` its selection.

## 5. Host behavior brought up to the pin

- **Binding (#149).** `robotstxtr_checked_batch_()` calls `MatcherFor` once for
  the rows of one body and one crawler, and holds one matcher at a time, since a
  caller chooses the number of crawlers. The matcher also has a selection for an
  invalid target; `selection_profile` and `selection_tier` stay NA on such a
  row. The interrupt check stays before every row (#137). The inventory reads a
  crawler's selected groups from `MatcherFor(token).selection()`.
- **Validator and help page** say that Yandex skips a line without a colon in a
  list of `User-agent` lines. A line that starts with a colon, or whose only
  colon is in a comment, is named as untested on Yandex.
- The contract's schema revision is `2026-12-31.1` in both facades. No column
  and no policy revision changes.
- The compact Yandex corpus (`inst/yandex-corpus`, `dev/gen-yandex-corpus.R`) is
  projected at `d2a7221`/`yandex-0.4.0`.

## 6. Gates

The v3 §7 gates apply to this pin. Added: the five line kinds of §4 through the
corpus; and a comparison of 0.5.0 and 0.6.0 over the package's test corpora and
random files, with every changed answer explained by §4.
