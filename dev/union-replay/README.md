# Versioned union replay

Compares the three matcher backends on the union corpus of robotstxt-cpp-bing
at two robotstxtr pins, and explains every answer that changed. The findings
are in [design/union-replay.md](../../design/union-replay.md); this file says
what is here and how to make it again. Tracking: ROBO-tnbhhzvk.

Every row is a statement about three pinned libraries. None is evidence about
a crawler or a webmaster tester.

## Who owns what

robotstxt-cpp-bing owns the corpus builder, the runner, the frozen records of
the 2026-07-24 run and the Tier B records of the 2026-12-12 run
(BING-nnonuwkh). Nothing of it is copied here: the replay reads its records
out of one named commit, by path, and the manifest holds their digests. A
change to the builder or to the pin belongs there.

| Path | Content |
| --- | --- |
| `replay.R` | Join, changes, causes, exclusions, coverage, manifest. |
| `encoding.R` | The encoding part: a caller of `ex_run()` in `dev/corpus/encoding-experiment.R`. |
| `cases/encoding.tsv` | Synthetic bodies and targets, written with the escapes `\n`, `\\`, `\xHH` and `\{HH*N}` (byte HH, N times). |
| `cases/google-index.tsv` | The 28 cases of the `index` family of `gf_cases()`, from `tests/testthat/fixtures/google-fidelity-deehqhlc/cases.R` at `4c723b1^`, with the pristine Google reference's decision and line. |
| `results/manifest.dcf` | Both pins' backend identities, input and output digests, figures. |
| `results/tier-a.tsv` | Tier A at 77483be, one row per cell. |
| `results/changes.tsv` | One row per leg whose answer changed, with class, cause and source. |
| `results/exclusions.tsv` | Fragment cells, and the fixtures the builder leaves out. |
| `results/coverage.tsv` | Cells per body or target property. |
| `results/encoding.tsv` | The encoding cells, the counterfactuals and the index cases. |
| `tests/` | `run.R` and the tests. No gate runs them. |

The result tables hold digests, tokens, decisions and synthetic targets, never
a sibling repository's body.

## Reproduce

From the package root, with the two sibling checkouts in `$BING` and `$YDX`.
No step uses the network. `python3 -B` keeps Python from writing into the
sibling checkout. The second step compiles the pinned package once.

```sh
T=$BING/comparisons/three-way
python3 -B $T/build_union_corpus.py --bing-repo $BING \
  --bing-commit 6b3b5240d44c1ecba84b594e2a6fb358ea487cc1 \
  --yandex-root $YDX \
  --yandex-commit 4cd80feea74c866d249a1d694e4b60b7bc9584ce \
  --out tmp/union/corpus
python3 -B $T/run_three_way.py --corpus tmp/union/corpus --tier A \
  --bing-repo $BING --yandex-root $YDX --robotstxtr-git . \
  --work tmp/union/work --out tmp/union/tier-a.records
python3 -B $T/run_three_way.py --corpus tmp/union/corpus --tier B \
  --bing-repo $BING --yandex-root $YDX --robotstxtr-git . \
  --work tmp/union/work --out tmp/union/tier-b.records
Rscript dev/union-replay/replay.R --bing $BING --yandex $YDX \
  --work tmp/union --out tmp/union/results
diff -r tmp/union/results dev/union-replay/results
```

`R_LIBS_SITE` must name the library that holds the package's dependencies: the
runner starts R without the user's environment files. `replay.R` stops when
the rebuilt corpus or the rerun of Tier B is not the committed file, byte for
byte. The run's header names the R version and platform, so another R version
stops it there too; compare the rows by hand then.

Tests, from the package root:

```sh
Rscript dev/union-replay/tests/run.R
```

They read the frozen records and the fixtures from the git objects of the
robotstxt-cpp-bing and robotstxtyandex checkouts beside this repository, or
from `UNION_REPLAY_BING` and `UNION_REPLAY_YANDEX`. They need no rebuilt
corpus: a Tier B body is made again from its Tier A body and found by digest.

`changes.tsv`, `coverage.tsv` and `exclusions.tsv` are recomputed and compared
in every column. The encoding cases, and the `new_*` and `none_*` decisions and
lines of `changes.tsv`, are evaluated with the package in this tree. When one
of those tests fails after a re-vendor, the results describe an older pin: make
a new versioned result, do not edit this one.

Outside the tests, because no sibling commits the Tier A run:

- The decision, status, rule type and line columns of `tier-a.tsv` are checked
  by digest only, except for the decision and line of the legs in
  `changes.tsv`.
- In the Tier A rows of `changes.tsv`, `new_reason` is taken as `decided` for
  an evaluated cell, and `new_rule_sha256` is computed from the body at the
  reported line. A Tier A leg that changed only its reason or its rule digest,
  under the same decision, rule type and line, would not be noticed.
- `tier_a_results_sha256` and `tier_a_file_sha256` in the manifest.

## Reading the tables

**Classes in `changes.tsv`.** Tested in this order:

| Class | Meaning |
| --- | --- |
| `contract change` | The old pin returned no decision for a token its strict backend did not know; the new one decides it by generic selection. It says nothing about matching. |
| `preprocessing` | The decision changed, and with `url_normalization = "none"` the new pin gives the old decision from the old line. |
| `matcher correction` | The deciding rule or the target has the property one adopted change is about. `source` names the change. |
| `unresolved` | None of these. The row stays. |

A cause is an attribution from the bytes, not a rerun of the old library with
one change applied. The rule is read at the line the library reported and must
have the digest it reported; otherwise the row is unresolved.

**Join.** Cell ids are numbered afresh for each corpus. Cells join on body
digest, target digest, tier and, in Tier A, token.

**`encoding.tsv`.** `record` is `cell`, `neutral_mask` or `literal_deletion`
(one variant rule masked, or its line removed), or `google_index`. `effect`
compares a cell with the same target and backend under `none`.
`matcher_target_hex` is the target before the backend's own extraction; the
bytes after it are `not exposed` by any public column. `reader` says how the
body was read: `ex_run` removes NULs first, `raw` does not, and `unmarked`
also leaves the target's encoding unmarked. A failed cell keeps the class of
its condition and has no decision.
