# `robotstxtyandex` backend integration contract v3

- Status: **superseded by [v4](robotstxtyandex-integration-v4-spec.md) on 2026-12-31 (#203)**; was: owner-approved pin of 2026-12-24 (robotstxtr#93); implementation-authorizing for the re-vendor
- Contract ID: `robotstxtr.yandex-backend/v3`
- Contract revision: `2026-12-24.1`
- Supersedes: [`robotstxtyandex-integration-v2-spec.md`](robotstxtyandex-integration-v2-spec.md) (`robotstxtr.yandex-backend/v2`, revision `2026-12-06.1`)
- Host facade: `robotstxtr.engine-aware/v1` and `/v2` (unchanged)
- Manifest schema revision: `2026-12-04.1` (unchanged)
- Standalone engine: `robotstxtyandex` **0.5.0**
- Behavioral profile: `yandex-0.3.0`

This is a delta contract. It replaces the payload pin and identity of contract
v2 and records the behavior the new payload brings. Every clause of v2, and of
v1 through it, that this document does not replace still binds, with "0.3.1"
read as "0.5.0", `yandex-0.2.0` as `yandex-0.3.0` and the v2 pin as the pin
below. The key words keep their v1 meaning.

Between v2 and this contract the package carried 0.4.0 (payload `4cd80fe`,
ROBO-yvcpayax, 2026-12-11) under contract v2. That release only added the public
`Policy::parsed()` inventory and its header `parsed_policy.h`; it changed no
decision, status or diagnostic. The manifest and `PROVENANCE` recorded it, v2
itself was not amended.

## 1. Approved immutable pin

Owner go-ahead of 2026-12-24 for the tag, recorded on robotstxtr#93:

| Field | Value |
| --- | --- |
| Library version | `0.5.0` |
| Tag | `0.5.0` |
| Tag object | `1419302e0afd401c64013459afa2601d4243323f` |
| Payload commit (the pin) | `cd7d37265e362605c031ffe6d7f2b0dc4da402d7` |
| Profile | `yandex-0.3.0` |
| Accepted corpus revision | `5bac00f0de608d06e3c1f08728036daae4698ea6` |
| Profile source revision | `5bac00f0de608d06e3c1f08728036daae4698ea6` |
| Evidence snapshot | `ef8126eee5aab9f9f74ca1a817c90a3c07ce8c20dfacbebd976f418174c4ffc1` |
| Payload archive SHA-256 | `fbfbf19afb4b0d532630f4c40ca675b14503cba4fc13efbdd32fab0163e5be4c` |
| Accepted expectations | 564: 536 oracle-observed, 28 documented; 0 candidates |

As in v1, the payload identity is the commit; the tag object is recorded so
the pin resolves deterministically. `5bac00f` is the main-line merge at which
the `yandex-0.3.0` behavior and corpus were complete; the release commit
changes no behavior. The evidence snapshot reproduces from `5bac00f` with `git
archive --format=tar.gz --prefix=robotstxtyandex-yandex-0.3.0/`, and the payload
archive from `cd7d372` with the prefix `robotstxtyandex-0.5.0/`; both were
reproduced for this import.

## 2. Identity

`inst/vendor/robotstxtyandex/MANIFEST.dcf` carries `ContractId:
robotstxtr.yandex-backend/v3`, `ContractRevision: 2026-12-24.1` and
`ContractFile: design/robotstxtyandex-integration-v3-spec.md`. The
`MatcherRevision` format is unchanged; its values are:

```text
robotstxtyandex/0.5.0+payload.cd7d37265e362605c031ffe6d7f2b0dc4da402d7;profile=yandex-0.3.0;corpus=5bac00f0de608d06e3c1f08728036daae4698ea6;evidence=ef8126eee5aab9f9f74ca1a817c90a3c07ce8c20dfacbebd976f418174c4ffc1;profile-source=5bac00f0de608d06e3c1f08728036daae4698ea6
```

It is single-sourced in `yandex_matcher_identity_v1()`
(`R/engine-contract-v1.R`), byte-equals the manifest field, and matches the
five identity fields `src/version.cc` returns.

## 3. Vendored file set

The 23 files of 0.4.0: 6 public headers, 8 production translation units, 7
private headers and the 2 legal files. Three change:
`src/crawler_selector.cc`, `src/crawler_selector.h` and `src/version.cc`. The
object list in `src/Makevars`, the MIT disposition and `inst/COPYRIGHTS` are
unchanged.

## 4. Behavior the payload brings

From `docs/RELEASE_0_5_0.md`, adopted as shipped. One change moves a decision:
**which groups `YandexAdditionalBot` selects.** It compares whole `User-agent`
values, ASCII case-insensitively, against two ranks, and selects every group at
the highest rank present, merging their rules:

1. `YandexAdditionalBot/1.0`;
2. `YandexAdditional`, `YandexAdditionalBot`, `YandexAdditional/`,
   `YandexAdditional/1.0`, `YandexAdditionalBot/`, `YandexAdditionalBot/1` and
   `YandexAdditionalBot/1.`.

No other value selects: not `YandexAdditionalBot/1.1`, not a `Yandex` group and
not `*`. Until 0.4.0 only `YandexAdditionalBot` itself did.

Answers move both ways. A group of a name that is new here now applies, so a URL
it blocks turns from allowed to blocked. A `YandexAdditionalBot/1.0` group now
outranks a `YandexAdditionalBot` group, so a URL that only the second blocks
turns from blocked to allowed. The selected groups and their lines, which
`EvaluateToken` reports, move with the selection.

`YandexBot`, its alias `Yandex` and the generic token mode are unchanged. The
names above are not accepted as the crawler argument: asked about
`YandexAdditional`, the package answers in the generic mode.

Evidence: 116 replicated tester readings on two dates and six earlier
candidates. The readings cover the names and two pairs; the ranks for other
combinations are the library's policy, and no served file or crawler log
confirms them.

## 5. Host behavior brought up to the pin

- **Selection mode.** `YandexAdditionalBot` is `ranked_names_only` in
  `yandex_supported_profiles_v1()` in place of `exact_only`; the mode's name is
  the library's (`docs/API.md`). Like `exact_only` it has no `*` fallback, and
  the places that ask about the fallback treat the two alike.
- **Validator, help page and design tables** no longer say that
  `YandexAdditionalBot` compares the whole value with its own name only.
- The compact Yandex corpus (`inst/yandex-corpus`, `dev/gen-yandex-corpus.R`) is
  projected at `5bac00f`/`yandex-0.3.0`.

## 6. Recorded decisions

- **YandexAdditionalBot.** The owner decision of 2026-12-06 (v2 §6, exact
  matching) is replaced by that of 2026-12-24 (robotstxtr#93): the names of §4
  are taken as shipped. That `*` does not select it stands.
- **Target normalization** (v2 §6) stands: it is still inside the library.

## 7. Gates

The v2 §7 gates apply to this pin. Added: the five names of robotstxtr#93, the
version ranked ahead of the bare name in both orders, `YandexBot` unchanged; and
a comparison of 0.4.0 and 0.5.0 over the package's test corpora, with every
changed answer explained by §4.
