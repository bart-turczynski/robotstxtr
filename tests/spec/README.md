# tests/spec

The language-agnostic compliance suite: the cases every engine is held to,
stored as data any language can read rather than as R code.

- `schema.json`: the JSON Schema (draft 2020-12, `spec_version` 1.0) each
  case line is validated against. Its `description` says how a case is run:
  which engines take `user_agent` and `normalization`, and how the
  `{loopback}` placeholder of a fetched case is filled.
- `compliance.jsonl`: one JSON case per line. Each carries the body (as hex
  bytes, `body_hex`, or as a size generator, `body_gen`), the target URL,
  the product token, the divergence families it guards, and per engine the
  expected decision, the published reason behind it, and the normative
  source it rests on (an RFC clause, a vendor's documentation, a vendor
  tester observation or a dated live probe). An engine left out is not
  applicable to the case; an expectation is never taken from running the
  engine. A fetched or cut case may set `max_bytes`, the ceiling
  `robots_evaluate_url_v1()` is fetched with (its default, 524,288 bytes,
  when absent). A case at 512,000 still runs that function, not
  `allowed_by_robots_url()`, whose own 512,000-byte window stays a Layer 2
  test. A fetched case may set `http_status`, the status the loopback
  server answers with (200 when absent; a 3xx redirects to a new path on
  every request, so the fetch runs out of hops, and only the 3xx values the
  fetcher follows, 301, 302, 303, 307 and 308, are allowed). The runner
  refuses either field anywhere else.
- `corpus-index.json`: the SHA-256 and record count of the vendored Bing
  and Yandex corpora under `inst/`, which stay in their upstream schemas.

Two thin R runners in `tests/testthat/` read them:
`test-spec-compliance.R` validates every case and runs it through the
public entry points, and `test-spec-vendor-corpora.R` checks the corpus pins
and replays each corpus once. `tests/testthat.R` runs them with the rest of
the suite under `R CMD check`.

## Offline replay v1

The `group-boundaries` pilot uses the existing
`stacked-agents-crawl-delay-bingbot` input. It deletes only line 2 and
checks a nonmatching path on both bodies. No URL is fetched. Rendered
Markdown shows reviewed expectations and runnable R calls. Actual results
stay in a separate stream.

### Replay from a development checkout

Run these commands from the repository root with Rscript and Python 3.9+
on PATH. Both replay commands and the CLI tests also need the package build
toolchain and dependencies, pkgload, its build helpers (including cpp11
registration dependencies) and jsonlite. Each replay compiles a fresh copy
of the checkout serially under `tmp/`. It leaves the source files and
installed libraries alone.

```sh
Rscript tools/spec.R explain stacked-agents-crawl-delay-bingbot
Rscript tools/spec.R test --family group-boundaries
Rscript tools/spec.R render --check
python3 -B tools/test_spec_cli.py -v
```

* `explain INPUT_ID` selects the family modules for one input, including
  their controls. Compare the first difference from expectations with the
  first difference between readers. Readers can disagree in a passing run.
  The bracketed keys on actual results refer to the evidence above them.
  The order of displayed fields implies no internal parser order.
* `test --family NAME` runs only `families/NAME.json` in the explanation
  scope, which includes the decision. Use the printed replay command to
  inspect a mismatch.
* `render --check` discovers every `families/*.json` in filename order.
  It validates the input, variant, profile and evidence references with
  the portable verifier, renders the index and pages twice under `tmp/`,
  compares bytes and prints the SHA-256. It runs no adapter and checks
  no external URLs. The temporary copies are discarded after the run.

Unknown selectors, empty selections, invalid references, failed comparisons
and adapter errors exit nonzero. Add a family by following “Adding assertions”
below. The CLI uses the module's `input` for selection and delegates request
construction, scoring and page layout to `replay.py`.

### Portable verifier

Run from the repository root with Python 3.9+ (standard library only).
The example adapter needs a current installed robotstxtr and jsonlite.

```sh
python3 tools/replay.py render
python3 tools/replay.py verify Rscript --vanilla tests/spec/adapter.R
mkdir -p tmp
python3 tools/replay.py requests > tmp/requests.jsonl
Rscript --vanilla tests/spec/adapter.R < tmp/requests.jsonl > tmp/actual.jsonl
python3 tools/replay.py --scope decision verify < tmp/actual.jsonl
python3 tools/replay.py --scope explanation verify < tmp/actual.jsonl
python3 -B tools/test_replay.py -v < tmp/actual.jsonl
```

For a development checkout or unpacked R source archive, run this adapter
command in its root to load that source. Use absolute scratch paths if
changing directories. The archive includes the adapter and R tests.
R CMD check needs neither Python nor pkgload. Development tools stay
outside the archive. Pass `--spec /path/to/robotstxtr/tests/spec` before
the Python action to read an unpacked archive's fixtures.

```sh
Rscript --vanilla -e 'pkgload::load_all(quiet = TRUE, helpers = FALSE)' -e 'source("tests/spec/adapter.R")' -e 'replay_main()' < tmp/requests.jsonl > tmp/actual.jsonl
```

### Wire contract

Replace the command after `verify` with any offline adapter, without R.
Omit it to score saved responses on stdin. The adapter reads UTF-8 JSON
Lines to EOF and writes one object per request on stdout in any order.
Send diagnostics to stderr and exit zero on success. Use unique keys,
no blank rows and LF delimiters. Verification fails on malformed JSON,
missing, extra or repeated IDs, command failure or mismatched assertions.

* Requests carry only `version` ("1"), opaque string `id`, `reader`, product
  `token`, original `url`, `recipe` ("rfc3986", the v1 default under ADR
  0003) and `body_hex`. Decode each pair of hex digits to one byte without
  trimming, transcoding or normalizing. The portable verifier binds IDs
  to the family, case, profile version and inputs. Regenerate saved
  responses when these change. The empty hex string is zero bytes.
  Null, odd lengths and nonhex characters are invalid.
* Both scopes require the same nonempty set of IDs. Echo `version` and
  `id` and return `decision` ("allow", "disallow" or "non-decision").
  A non-decision explicitly reports no verdict. It cannot satisfy allow.
* The default `explanation` scope also checks `reason`,
  `group_token` (explicit JSON null when no group applies) and
  `matched_line` (one-based integer or explicit JSON null for no winner).
  Where the profile exposes an inventory, `groups` lists each group's
  agent and access-rule line numbers in file order, e.g. `[[1],[3,4]]`.
  The RFC profile excludes this field. Omission, null and "unsupported"
  differ. Reporting an unsupported required field fails that scope.
  The decision scope ignores trace fields. Both comparators apply the
  same edits from `replay-mutations.json` to actual results.

### Adding assertions

Each `families/NAME.json` is discovered by filename. Select it with
`--family NAME` before the action. The family version governs the format
independently of the R API. Each reader profile names its target and
version. Bump that profile version when its target changes.
Reference one compliance input by ID and pin its body SHA-256. A variant
may delete one LF-terminated line (including its LF) or replace the URL,
or both. The case ID is the pair of variant ID and reader. Supply exactly
one case per pair. The verifier validates the full product before dispatch.

Each case's `source` binds its decision to an evidence entry.
`explanation_source` binds every explanation field, including inventory.
Keep controls local until independently established. For a changed
assertion record the rule, before and after values and independent
justification. Never generate expectations from an adapter. Extend the
protocol and its paired checks for new operations or input forms.
