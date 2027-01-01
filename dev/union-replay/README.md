# Versioned union replay

Compares the three matcher backends on the union corpus of robotstxt-cpp-bing
at robotstxtr pins, and explains every answer that changed. The findings are in
[design/union-replay.md](../../design/union-replay.md); this file says what is
here and how to make it again. Tracking: ROBO-tnbhhzvk (the method, and the
result at 77483be), ROBO-tteivedo (the result at 8d9dcce) and #262 (the result
at ee55c1f, the current one).

Every row is a statement about three pinned libraries. None is evidence about
a crawler or a webmaster tester.

## Who owns what

robotstxt-cpp-bing owns the corpus builder, the runner, the frozen records of
the 2026-07-24 run, and the corpus and the Tier B records of the 2026-12-12 run
(BING-nnonuwkh). Nothing of it is copied here: the replay reads its records
out of one named commit, by path, and the manifest holds their digests. A
change to the builder belongs there.

The builder and the runner hold the robotstxtr commit they run as a constant.
At tag 0.3.0 of robotstxt-cpp-bing it still names 77483be, and the four files are
the same at tag 0.6.0. The result at ee55c1f was made with a copy of the tag's four files in which `runner.R`
changes the five lines that name the commit, and nothing else:

| File under `comparisons/three-way/` | Line | Tagged | Run as |
| --- | ---: | --- | --- |
| `build_union_corpus.py` | 53 | commit 77483be0f3ad7f8006046e9287d4973210e3e2b9 | commit ee55c1f25f551a20dfe76c486eb6d6258e908bc6 |
| `build_union_corpus.py` | 54 | `robotstxtr-77483be` | `robotstxtr-ee55c1f` |
| `build_union_corpus.py` | 474 | `union-three-way-corpus-77483be` | `union-three-way-corpus-ee55c1f` |
| `run_three_way.py` | 32 | tree af264d636ab531dbc1831e5f2f6c52051b52d453 | tree f6bc6e8706a4b1d576867490679e4bd7928281d9 |
| `run_three_way.py` | 251 | `union-three-way-77483be-tier` | `union-three-way-ee55c1f-tier` |

The manifest's `runner_` fields hold the tag, both digests of each file and
these changes.

| Path | Content |
| --- | --- |
| `runner.R` | Writes the tagged builder and runner with the new pin. |
| `replay.R` | Join, changes, causes, exclusions, coverage, manifest. |
| `encoding.R` | The encoding part: a caller of `ex_run()` in `dev/corpus/encoding-experiment.R`. |
| `cases/encoding.tsv` | Synthetic bodies and targets, written with the escapes `\n`, `\\`, `\xHH` and `\{HH*N}` (byte HH, N times). |
| `cases/google-index.tsv` | The 28 cases of the `index` family of `gf_cases()`, from `tests/testthat/fixtures/google-fidelity-deehqhlc/cases.R` at `4c723b1^`, with the pristine Google reference's decision and line. |
| `results-ee55c1f/manifest.dcf` | The backend identities of the three pins, the runner, input and output digests, figures. |
| `results-ee55c1f/tier-a.tsv`, `tier-b.tsv` | Each tier at ee55c1f, one row per cell. |
| `results-ee55c1f/changes.tsv` | 674471d to ee55c1f: one row per leg whose answer changed, with class, cause and source. |
| `results-ee55c1f/changes-since-8d9dcce.tsv` | 8d9dcce to ee55c1f, on all 3,569 cells, in the same columns. |
| `results-ee55c1f/exclusions.tsv` | Fragment cells, and the fixtures the builder leaves out. |
| `results-ee55c1f/coverage.tsv` | Cells per body or target property. |
| `results-ee55c1f/encoding.tsv` | The encoding cells, the counterfactuals and the index cases. |
| `results-8d9dcce/` | The result at 8d9dcce, as published on 2026-12-13. Its two tier tables and its manifest are read again. |
| `results/` | The result at 77483be, as published on 2026-12-12. Only its digests are checked. |
| `tests/` | `run.R` and the tests. No gate runs them. |

The result tables hold digests, tokens, decisions and synthetic targets, never
a sibling repository's body.

## Reproduce

From the package root, with the two sibling checkouts in `$BING` and `$YDX`. For
ee55c1f they were at the vendored commits, a873cbc and a3599b0. The two commits
in the commands are those of the fixtures, which stay the same.
No step uses the network. `python3 -B` keeps Python from writing bytecode
files. The third step compiles the pinned package once.

```sh
Rscript dev/union-replay/runner.R --bing $BING --out tmp/union/runner
T=tmp/union/runner/comparisons/three-way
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
diff -r tmp/union/results dev/union-replay/results-ee55c1f
```

`R_LIBS_SITE` must name the library that holds the package's dependencies: the
runner starts R without the user's environment files. Tier A bodies are read
from the working trees of the two siblings, so those must hold the fixtures. The
manifest also names the version of rurl. `replay.R` stops when the
cells of the rebuilt corpus are not the committed ones, byte for byte. The
records of the two tiers are not committed anywhere; the manifest holds their
digests. The run's header names the R version and platform, so another R version
changes the digests; compare the rows by hand then.

`results/` was made by `replay.R` as it was at commit 3dc3efb, with the tagged
runner unchanged, and `results-8d9dcce/` by the scripts as they were at commit
ee55c1f2. To make one again, use its commit and the README there.

Tests, from the package root:

```sh
Rscript dev/union-replay/tests/run.R
```

They read the frozen records and the fixtures from the git objects of the
robotstxt-cpp-bing and robotstxtyandex checkouts beside this repository, or
from `UNION_REPLAY_BING` and `UNION_REPLAY_YANDEX`. They need no rebuilt
corpus: a Tier B body is made again from its Tier A body and found by digest.

Both change tables, `coverage.tsv` and `exclusions.tsv` are recomputed and
compared in every column. The encoding cases, and the `new_*` and `none_*`
decisions and lines of both change tables, are evaluated with the package in
this tree. When one of those tests fails after a re-vendor, the results describe
an older pin: make a new versioned result, do not edit this one. The list of
field names in `replay.R` says since which version Bing reads each, and a test
compares it with the package.

One more test has a small file for each cause that a mask shows: the cause's own
mask finds it, and no other mask does.

Outside the tests, because the records of the run are not committed:

- The decision, status, rule type and line columns of `tier-a.tsv` and
  `tier-b.tsv` are checked by digest only, except for the decision and line of
  the legs in the change tables.
- The tests take `new_reason` as `decided` for an evaluated cell, and compute
  `new_rule_sha256` from the body at the reported line. A leg that changed only
  its reason or its rule digest, under the same decision, rule type and line,
  would not be noticed there. `replay.R` compares the full records for
  `changes.tsv`, and for Tier B of `changes-since-8d9dcce.tsv`: it rebuilds the
  records of 8d9dcce from those of 77483be and the changes between the two. Tier A
  of that table was compared once, by hand, with the full records of both runs:
  every shared column is equal.
- The `corpus_file`, `tier_a_` and `tier_b_` digests in the manifest.
- That the masked bodies get the old answers from the libraries of 8d9dcce too.
  That was checked once, by hand, with the package installed from that commit.

## Reading the tables

**Classes in the change tables.** Tested in this order:

| Class | Meaning |
| --- | --- |
| `contract change` | The old pin returned no decision for a token its strict backend did not know; the new one decides it by generic selection. It says nothing about matching. |
| `preprocessing` | The decision changed, and with `url_normalization = "none"` the new pin gives the old decision from the old line. |
| `matcher correction` | With one change since 8d9dcce masked in the body, the old answer returns. Else, in `changes.tsv` only: the deciding rule or the target has the property one older adopted change is about. `source` names the change. |
| `unresolved` | None of these. The row stays. |

The causes in `UR_MASKS` are shown by evaluation. A mask replaces the lines that
one change is about, for example `Disallow /x` by `#`, so that the change has
nothing to act on; line numbers stay. The mask `bing-inert-added` changes the
URL too: it puts the same Cyrillic letter in the rule and in the URL, since a rule
with another letter would not match the old URL. The change is the cause when the pin then
gives the old decision from the old line.

The older causes, in `UR_CAUSES`, are attributions from the bytes, not a rerun of
the old library with one change applied. The rule is read at the line the library reported and must
have the digest it reported; otherwise the row is unresolved. For
`bing-misspelled-field` the misspelled line must decide, or open the group of
the old or new deciding rule, or be the only line that names the crawler.

**Join.** Cell ids are numbered afresh for each corpus. Cells join on body
digest, target digest, tier and, in Tier A, token. 8d9dcce and ee55c1f were
asked about the same cells, so their ids agree, and `old_id` is `new_id` in
`changes-since-8d9dcce.tsv`.

**`encoding.tsv`.** `record` is `cell`, `neutral_mask` or `literal_deletion`
(one variant rule masked, or its line removed), or `google_index`. `effect`
compares a cell with the same target and backend under `none`.
`matcher_target_hex` is the target before the backend's own extraction; the
bytes after it are `not exposed` by any public column. `reader` says how the
body was read: `ex_run` removes NULs first, `raw` does not, and `unmarked`
also leaves the target's encoding unmarked. A failed cell keeps the class of
its condition and has no decision.
