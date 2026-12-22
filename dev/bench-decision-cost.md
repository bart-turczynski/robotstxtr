# Installed decision costs

Run from the root of a clean checkout with the package dependencies and
`jsonlite` available. Use a fresh library for each build. Record the source
commit with the log. The script loads the named installation and checks the
namespace path. It reads only the committed compliance fixture and generated
in-memory variations. All calls use supplied text.

```sh
mkdir -p tmp/decision/library
git rev-parse HEAD > tmp/decision/source.txt
env MAKEFLAGS=-j1 TMPDIR="$PWD/tmp/decision" R CMD INSTALL --preclean --clean --library=tmp/decision/library .
env TMPDIR="$PWD/tmp/decision" Rscript --vanilla dev/bench-decision-cost.R smoke tmp/decision/library > tmp/decision/smoke.tsv
env TMPDIR="$PWD/tmp/decision" Rscript --vanilla dev/bench-decision-cost.R mismatch tmp/decision/library > tmp/decision/control.tsv
```

Smoke must exit zero with a final `# complete` line. The negative control
inverts the first adapter decision in memory. Expect a nonzero exit with
`Decision mismatch for bing`. Discard partial tables. On a quiet host, run

```sh
env TMPDIR="$PWD/tmp/decision" OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 VECLIB_MAXIMUM_THREADS=1 R_MAX_VSIZE=2Gb Rscript --vanilla dev/bench-decision-cost.R full tmp/decision/library > tmp/decision/full.tsv
```

## Workloads and checks

Both readers use `bingbot` and the four-line Crawl-delay fixture identified in
the header. The text API uses its default RFC 3986 preprocessing. The exact
target is followed by 1, 1,000 and 10,000 distinct URLs alternating
`/private1`, `/public2`, and so on. Smoke uses 1 and 32. Repeated batches
cycle the first two targets up to the largest size. The mixed batch pairs each
target with both engines via the ruleset and backend vectors. Direct adapter
batches also exercise one URL per distinct body with numbered trailing
comments (1,000 bodies in full, eight in smoke).

For these rows the fixture supplies the private-path decisions and reasons.
Only Google selects line 4. The public path matches no rule. Both text and
adapter checks require the same decision, reason and winning line in order,
with unchanged matcher URLs on the text path. The adapters receive prepared
inputs and omit policy, preprocessing and reporting. Their elapsed times
cannot establish a speedup for an equivalent API.

Separate Google calls cover empty and missing URLs, a malformed line,
a rule past the 512,000-byte window and 100 long wildcard rules. Complete
validation of the fixture is measured in documents per second.

## Primary rows

Append `primary` to the smoke or full command to time the internal
supplied-text projection. For example, from the same checkout run

```sh
env TMPDIR="$PWD/tmp/decision" Rscript --vanilla dev/bench-decision-cost.R smoke tmp/decision/library primary > tmp/decision/primary.tsv
```

This mode measures the 13 smoke or 15 full text workloads only. Each
warmup checks the usual fixture expectations and compares every retained
column with the full call outside timing. The projection omits both
comparison fields and returns rows without the public evidence and contract
wrapper. Small-call savings include avoiding that wrapper. Profile samples
alone cannot prove the absence of comparisons.

Use the same script and dependencies for both installations. Repeat the
full run on a quiet host, alternating the order of baseline text and
candidate primary runs in fresh processes. Also measure the candidate's
public path as a control. Pair rows by case, reader and size, check input
counts and report elapsed ranges and memory, including one-row calls.
Compare only `text` with `primary` for the projected workload.

## Reading the TSV

- Header comments identify the installation, build, versions and protocol.
  `targets` counts unique inputs including missing values. `body_bytes`
  totals distinct bodies. `parses` is the adapter warmup's `n_parse_calls`,
  excluding any additional line collection. Other paths expose no count.
- After one checked warmup, each sample times `calls` invocations and reports
  seconds per call. Tiny adapters use 20 to reduce clock rounding. The last
  result of each sample is checked outside timing. Min, median and max cover
  five samples (two in smoke). `rows_s` uses median elapsed time. A zero
  median leaves throughput unavailable. No timing threshold determines success.
- One separate invocation records large R allocations with `Rprofmem` at a
  16 KiB threshold. Counts and bytes exclude smaller allocations and page
  events to bound trace size. `peak_ncells` and `peak_vcells` are independent
  process R heap high-water marks in cells since a GC reset, including live
  inputs. Neither captures all native memory. Process RSS and total allocation
  volume are unavailable.
- Text calls get three additional `Rprof` runs (one in smoke) at a requested
  2 ms interval. Divide counts by nonzero `ticks` for inclusive sample shares.
  `primary_url` covers `preprocess_matcher_url_v1`, `matcher` covers primary
  `dispatch_matcher_v1`, and `alternate` covers all of `url_disagreement_v1`.
  These three plus `other` partition the samples. Both `within_alt_*` columns
  are subsets of `alternate`, showing `rurl::serialize_url` and any second
  matcher dispatch. Never add them to the partition. Sampling can miss short
  calls. On Unix the default samples CPU time, which can differ from elapsed.
- `NA` marks unavailable or inapplicable counters. Temporary profiles are
  removed after each measurement. Keep logs under `tmp/`.
