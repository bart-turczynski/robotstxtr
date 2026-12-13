# Corpus harness

One repeatable scan of a private corpus of fetched robots.txt records against
a robotstxtr source tree (ROBO-qbxsydcf). Validator calibration, refactor
equivalence, engine audits and library comparisons all start from it.

The corpus and every output stay private. Nothing here, and nothing a run
writes, belongs in this repository.

## Inputs and outputs

- `ROBOTSTXTR_CORPUS`: the corpus directory, read only. One directory per
  host, each holding a `robots.rds`: a list with at least `fetch_outcome`,
  `http_status`, `content_type`, `content_flag`, `body_truncated` and `body`
  (a raw vector, or `NULL` when nothing was stored). A host directory with no
  `robots.rds` is skipped, counted in the run's files table and listed in its
  manifest (`has_rds = FALSE`): file ids and chunks come from the whole
  listing, so an empty directory is part of the input set.
- `ROBOTSTXTR_CORPUS_OUT`: the private store. A run writes its outputs only
  under `ROBOTSTXTR_CORPUS_OUT/<run-id>/`; the one write outside it is the
  compiled code `--pkg` loading leaves in the package tree (below).

The harness refuses to run when either variable is unset, when the corpus
directory does not exist, when the output directory lies inside a git work
tree (so no output can ever be committed) or inside the corpus, and when the
run directory already exists.

## Usage

```sh
env ROBOTSTXTR_CORPUS=<corpus> ROBOTSTXTR_CORPUS_OUT=<store> \
  Rscript dev/corpus/run.R <mode> --pkg <package source> [options]
env ROBOTSTXTR_CORPUS_OUT=<store> \
  Rscript dev/corpus/run.R compare --a <run-id> --b <run-id>
```

`--pkg` names the package source tree to evaluate; the harness loads it with
`pkgload::load_all()`, so the same harness can run against `main` and against
a refactor branch checked out in another worktree. Loading compiles `src/`
inside that tree (object files and the shared library, which the package's
`.gitignore` covers): the one write a run makes outside its run directory.

Options: `--run-id ID` (default `<mode>-<UTC time>`), `--seed N` (the random
path set), `--workers 1|2`, `--chunk-size N` (host directories per shard),
`--max-rule-paths N` (cap on rule-derived paths per file), `--random-paths N`,
`--large-bytes N` and `--size-rule-paths N` (the narrow tier, below),
`--subset K/N` (only the chunks whose index mod N is K, K < N),
`--max-hosts N` (only the first N host directories, N >= 1), and
`--manifest ID` (record whether the corpus still matches an earlier finished
run's manifest).

Exit status: 0 for a valid run, 2 for a refusal, 3 for an invalid run. Every
refusal that can be decided before the work starts is: the arguments, every
run id (`--run-id`, `--a`, `--b`, `--manifest`: a plain name, never a path),
the run `--manifest` names (it must exist, be finished and keep its
`manifest.rds`), a `--pkg` that is missing or outside a git work tree, every
compare check (below), and an empty chunk plan all refuse before the run
directory is created, so a refusal leaves no `running` record behind.

## Modes

- `manifest`: sha256 of every `robots.rds`, nothing else.
- `validate`: `robots_validate_text()` on every stored body; the documents
  frame and the diagnostics (codes, severities, lines) per file. It asks for
  a row per line (`per_line = TRUE`) where the tree under test has that
  argument, so runs on trees before and after it compare row by row.
- `evaluate`: `robots_evaluate_text_v1()` on every stored body, over every
  ruleset x matcher backend x product token the live contract supports:
  rulesets and backends from `robots_engine_contract_v1()`, backends whose
  availability is `available`, and the tokens `*`, `Googlebot`,
  `Googlebot-Image`, `Yandex`, `bingbot` and one unknown token, plus the
  tokens the contract publishes for each bounded backend, offered to that
  backend and kept where `robots_resolve_matcher_profile_v1()` accepts the
  pair. `combos.rds` lists the grid and the pairs left out. The paths per
  file are (a) up to `--max-rule-paths` paths derived from the file's own
  Allow and Disallow values by the harness's own line regex, never the
  package's parser, (b) a fixed list of probes (`$`, `*`, percent-escapes in
  both cases, `%2F`, letter case, `index.html`, non-ASCII, the empty path,
  queries), and (c) a seeded random set that depends only on `--seed`.
  The package parses each distinct body once per call, but every result row
  still walks every rule of its body, so a large body's rows are costly: a
  body over `--large-bytes` (default 65,536) gets the narrow tier,
  every ruleset x available backend with each backend's first named token
  (`size_combos`, same combo ids) over up to `--size-rule-paths` rule paths
  and a short fixed probe list. The `paths` table's `tier` column says which
  a file got.
  The body is evaluated with its NUL bytes removed (an R string cannot hold
  one), while `validate` sees the raw bytes, NULs included; the files table's
  `nul_bytes` counts them, and its `evaluated_bytes` (the `variants`
  table's, in size mode) gives the length actually evaluated. Runs from
  before `evaluated_bytes` moved from the `paths` table to the files table
  compare with later ones as a `<shape>` difference in the files table in
  every mode, and in the `paths` table too in evaluate mode.
- `size`: every stored body of at least 511,999 bytes cut to 511,999,
  512,000 and 512,001 bytes, plus the whole body, and two synthetic bodies
  whose cut falls through a rule line and through a percent-escape; each
  variant validated and evaluated on the narrow tier described above. These
  are supplied bodies: the acquisition path's cut at `max_bytes` is not
  exercised here.
- `compare`: two runs of one mode, shard by shard. It first refuses when the
  two runs read different input sets (different manifests for full runs; for
  a `--subset` or `--max-hosts` run, any file it read that the other run read
  differently), and when a chunk both runs hold names different host
  directories or file ids in each (a different listing behind a `--subset`
  run, or a `--max-hosts` cut mid-chunk: compare a `--max-hosts` run with a
  fuller one only when N is a multiple of `--chunk-size`). It also refuses a
  run that is not `finished`, and two runs that differ in a parameter, in the
  evaluation grid (`combos.rds`), in the random or fixed path sets (their
  sha256), in the token list or in the size targets. Every one of these
  checks runs before the compare run's own directory is created. The
  harness and package trees of each run are recorded in the compare record,
  not checked; its `harness_same` is `TRUE` only when both runs recorded the
  same harness tree and neither had uncommitted harness changes, and a
  `NOTE` is printed otherwise. It then
  diffs the result tables at `identical()` level, prints
  the count of differing rows per table and writes the detail to its own run
  directory (`compare-summary.rds`, `compare-detail.rds`). The verdict is
  `DIFFERENT` when any row differs, and when a full run lacks a shard the
  other run holds; a `--subset` or `--max-hosts` run may lack shards.

## The run directory

- `record.rds`, `record.json`: the run record. The package's git SHA, the
  git tree hashes of its `R/` and `src/` and the blob hash of its
  `DESCRIPTION` (these name the code independent of the branch), whether that
  code or the whole tree was dirty, the harness's own git state, the loaded
  package versions, the contract revisions, the parameters, the manifest
  checks, wall time, peak memory and per-chunk statistics.
- `manifest.rds`: the manifest taken at the start of the run.
- `combos.rds`: the evaluation grid (evaluate and size).
- `shards/<table>-<chunk>.rds`: the result tables, one shard per chunk of
  host directories, character columns stored as factors, xz-compressed.
  `timing` shards hold per-file seconds and are never compared.

## Input checks

Every run takes a manifest of its input files at the start, right after it
lists the corpus, hashes each file again from the bytes it actually
processes, and takes a fresh manifest at the end. A full run lists the
corpus again for the end manifest, so a host directory or `robots.rds` that
appeared during the run counts; a `--subset` or `--max-hosts` run re-hashes
the directories it planned. The manifest records whether each planned host
directory exists (`dir_exists`) apart from whether it holds a `robots.rds`,
so a planned directory already gone at the start, or gone by the end, counts
as vanished in a partial run too. A `robots.rds` that vanishes between the
existence check and the read is recorded as absent and shows up as a
change; one that is there but cannot be read (no permission, a directory in
its place) fails its chunk instead. If any file vanished, appeared or changed between the three, the run
is recorded as `invalid`, the changes go to `input-changes.rds`, and the
script exits with status 3.

`--manifest` compares the start manifest with the named run's: both full,
the two must name the same snapshot; when one is partial, every host
directory it planned must appear, byte for byte, in the other (two partial
runs: the directories both planned). `frozen_rows_compared` counts the host
directories both manifests hold; when it is 0, the run says nothing was
compared instead of warning of a mismatch.

A chunk that delivers no result (its forked worker was killed, ran out of
memory or raised an error) also makes the run `invalid` and exits 3; the
record's `worker_failures` names each such chunk and its cause, and the
input checks are skipped, since the missing shards say nothing about the
corpus. With `--workers 1` the run stops at the first such chunk. A mode
that fails outside its chunks (size mode builds its synthetic chunk 0 in
the main process) is `invalid` the same way, its error in
`invalid_cause`.

## Comparing two package trees

Run the same mode with the same parameters against each tree, then compare:

```sh
env ... Rscript dev/corpus/run.R evaluate --pkg <tree A> --run-id a-eval
env ... Rscript dev/corpus/run.R evaluate --pkg <tree B> --run-id b-eval
env ROBOTSTXTR_CORPUS_OUT=<store> Rscript dev/corpus/run.R compare \
  --a a-eval --b b-eval
```

A full `evaluate` run is long; `--subset K/N` gives a deterministic part of
it, comparable chunk by chunk with a full run.

## Importing Common Crawl captures

`dev/corpus/import-cc.R` turns one or more captures directories of the
news-ai-access pull (`history/captures/`) into a snapshot the harness reads
(ROBO-jcyhdqbw).

```sh
Rscript dev/corpus/import-cc.R <captures dir>... --out <snapshot> \
  [--out-truncated <truncated snapshot>]
env ROBOTSTXTR_CORPUS=<snapshot> ROBOTSTXTR_CORPUS_OUT=<store> \
  Rscript dev/corpus/run.R manifest
```

Inputs, per captures directory (the pull's `history/captures/`, or
`captures/`):

- `captures.csv`, one row per fetched record. Its columns are `host`, `url`,
  `crawl`, `captured_at`, `captured`, `http_status`, `warc_filename`,
  `warc_record_offset`, `warc_record_length`, `warc_record_id`,
  `warc_payload_digest`, `content_truncated`, `body_bytes`, `body_sha256`,
  `body_file`, `source_class`, `retrieved_at` and `error`. `captured_at` is the
  capture time (ISO 8601, UTC); `captured` must name the same instant as
  `YYYYMMDDhhmmss`. `body_file` names the body relative to the directory. A
  non-empty `content_truncated` marks a truncated body, and so does a body
  under `robots-truncated/`, even when `content_truncated` is empty (the run
  message counts those). A non-empty `error` marks the row unavailable.
- `reused.csv`, captures whose bytes are stored elsewhere. Its columns are
  `host`, `url`, `crawl`, `fetch_time`, `fetch_status`, `content_digest`,
  `warc_filename`, `warc_record_offset`, `body_path` and `body_crawl`. The
  digest is recorded, not used to find the body: `body_path` is relative to the
  study project's root (`data/raw/cc/<CRAWL>/history/captures/robots/<host>/
  <file>` or `data/raw/cc/<CRAWL>/captures/robots/<host>/<file>`), and names
  the captures directory and body file that hold the bytes.
- The body files, under `robots/`, `robots-extra/` (a second body captured in
  the same second) or `robots-truncated/` (a truncated body).

A file missing a column named above is refused before anything is written, so
a renamed column stops the run.

Outputs:

- `<snapshot>/<sha256>/robots.rds`: one directory per distinct body, in the
  layout `harness.R` reads (`fetch_outcome` "ok", `http_status`,
  `content_type`, `body_truncated` and `body`, the raw bytes). Bodies are
  deduplicated on the SHA-256 of their raw bytes alone: a BOM, a line ending or
  an invalid UTF-8 byte is never normalized away.
- `<snapshot>/occurrences.csv`: one row per observed capture and per reused
  row, in chronological order within each scope. It records the scheme, host,
  port and scope, the crawl, the body digest, truncation, unavailability with
  its reason, and the digests captured in the same second. Http, https and
  port-qualified hosts stay separate scopes.
- `<snapshot>/bodies.csv`: one row per distinct body, with its size, how many
  times and in which crawls and scopes it was seen, and where it was written.

Truncated bodies go to `--out-truncated`, for the size mode. A truncated body
reaches the default snapshot only when an untruncated capture has the same
bytes. Without `--out-truncated`, a truncated body that the default snapshot
does not hold is not stored: its rows are unavailable (reason "truncated, not
stored (no --out-truncated)"), its digest is kept, and the run message counts
the occurrences and bodies held back.

The same capture found in two captures directories (overlapping pulls) is one
occurrence, keyed on (url, crawl, capture time, body); the run message counts
the duplicates dropped. A `body_sha256` that differs from its body file is
counted in the run message, and the computed digest is used.

Rows that have no body file, a non-2xx or empty status, a missing file, a body
file that resolves outside its captures directory (through a symlink), a
non-empty `error`, or a URL that is not valid UTF-8 stay in `occurrences.csv`,
marked unavailable with the reason. A row with no body file and a non-2xx
status gives that status as its reason. A reused row takes the status rule of its own
row, and the digest and truncation of the capture its `body_path` names; a
reused row whose body is not among the named captures is unavailable.

The importer exits 2 and writes nothing when the output lies inside a git work
tree, already exists, lies inside a captures directory, or nests inside the
other output. It also refuses a captures directory without `captures.csv` or
named twice, a body file that escapes its directory or lies outside the body
directories, a malformed digest, a URL that is not absolute, a timestamp that
is malformed or disagrees with `captured`, and captures that hold no rows.

The snapshot and both manifests carry real hosts and URLs. Keep them under
`ROBOTSTXTR_CORPUS_OUT`, never in the repository.

## Encoding-variant candidate inventory

`dev/corpus/encoding-inventory.R` lists, in each body, the Allow and Disallow
values that spell the same bytes differently or look alike, with where they
sit and when they were seen (ROBO-orajbfhj). It only finds candidates:
nothing is evaluated, no value is decoded into a body, and no pair is claimed
equivalent.

```sh
Rscript dev/corpus/encoding-inventory.R --snapshot <snapshot> \
  [--snapshot <truncated snapshot>] --out <dir>
Rscript dev/corpus/encoding-inventory.R --source <source-list.rds> \
  --bodies <bodies.rds> --out <dir>
```

### Inputs

- An import-cc snapshot, read as `import-cc.R` writes it (see "Importing
  Common Crawl captures"): `occurrences.csv` from the first `--snapshot`, and
  `<sha256>/robots.rds` from each one given (pass the `--out-truncated`
  snapshot second to include truncated bodies). Only the `sha256` column of
  `occurrences.csv` is required; a missing `seq`, `scope`, `capture_time`,
  `crawl`, `kind`, `truncated` or `same_second_sha256` column reads as NA.
- Or the ROBO-bwjxlnud source list: `source-list.rds`, a data frame with a
  `sha256` column (its `host` column, when present, is used as the scope), and
  `bodies.rds`, a list of raw bodies named by digest. It carries no capture
  times and no truncation, so every date is NA and every state is unknown.
  None is invented.

### Outputs

Under `--out`, which must not exist and must lie outside any git work tree
and outside every input (a `--snapshot`, or the directory of `--source` or
`--bodies`), in directory mode 0700: `inventory.rds` (the four tables, raw
columns included) and a CSV of each table without its list columns. The
`.` and `..` segments of `--out` are removed before these checks, and the
created directory is checked again on its real path; a refusal then removes
what was created. A `--snapshot` that is not a directory, or that has no
`occurrences.csv`, is refused, and so is an `occurrences.csv` `sha256` that
is not 64 lowercase hex digits. Nothing is skipped silently: every body is
listed, including one no occurrence names (a snapshot directory, or a
`bodies.rds` entry missing from the source list), and the run message counts
the bodies whose bytes were not read (a digest with no body, a body that is
not a bare raw vector, or a snapshot subdirectory not named by a digest,
which is never read) and the occurrences dropped for an empty `sha256`.

- `bodies`: one row per digest: whether its bytes were read, its
  `rds_truncated` flags, its capture `state`, whether it starts with a UTF-8
  BOM, and its rule, candidate and occurrence counts.
- `candidates`: one row per candidate rule and scope. The record schema:
  `sha256`, `scope`, `first_capture` and `last_capture` (the scope's earliest
  and latest `capture_time`), `occurrences`, `state`; then the rule: `rule`
  (its index in the body), `line`, `line_start` and `line_end` (1-based byte
  offsets of the line, terminator excluded), `value_start` and `value_end`
  (of the value, NA when it is empty), `directive` (`allow` or `disallow`),
  `value` (raw bytes; `value_hex` and `value_show` in the CSV), `group`,
  `malformed`, `candidate`, `family`; then the group: `group_line`, `agents`
  (raw values; `agents_hex` and `agents_show`, `|`-separated), `agent_kinds`
  and `group_tokenless`. A body with no occurrence has one row per candidate
  rule, with an NA scope; a rule in no pair has no row.
- `pairs`: one row per candidate pair: `sha256`, `group`, `rule_a`, `rule_b`,
  `relation`, `kinds` (`;`-separated), `uncertain` and `same_directive`.
- `occurrences`: every occurrence of a body with candidates, in chronological
  order within each scope, with its own `state`. Two bodies captured in the
  same second in one scope stay two occurrences, and `same_second_sha256`
  links them.

### Values and capture states

A value is read as the harness evaluates it (`rule_values()`): every NUL byte
is removed first, then the comment is cut, then the value is trimmed of
spaces and tabs. So `Disallow: /a<NUL> ` and `Disallow:<NUL> /a` both give
`/a`. The span offsets point into the original bytes, NULs included. Lines end
at CR LF, a lone CR or a lone LF. A UTF-8 BOM before the first line is
skipped and reported (the harness's `rule_values()` does not skip it). Other
backends read NULs differently: the Google matcher ends a line at its first
NUL, and the Bing and Yandex bindings keep it as a byte
(`R/body-decode.R`).

Each occurrence has its own capture state, from its own `truncated` flag in
`occurrences.csv`: TRUE is `truncated`, NA (or a missing column) is
`unknown`, and FALSE is `complete` only when some `robots.rds` holding the
bytes has `body_truncated` FALSE (read as the harness reads it: NA unless a
single value), else `unknown`. The `robots.rds` flags of different snapshots
are not combined: when the same bytes were captured complete in one scope and
truncated in another, the complete occurrence stays `complete`. A candidate
scope and a body take the state of their occurrences: any `truncated` is
`truncated`, else any `unknown` is `unknown`, else `complete`. A missing
column, an NA, a `robots.rds` with no flag, an NA or a `c(NA, NA)` flag, a
mix of FALSE and NA, and a body with no occurrence are all `unknown`, never
`complete`.

### Grouping

Groups are by exact key: a run of `User-agent` lines (key matched
ASCII-case-insensitively) opens a group and the next Allow or Disallow line
closes the run; other keys are skipped. Rules before any `User-agent` line
are group 0, with no agents. Agent values are kept as written. This is not
backend-faithful: no backend's agent reading, typo tolerance or group merging
is applied. So a pair that exists only through such a reading is missed, and
rules a backend keeps in separate groups can be paired. This limit stays. A
study that needs Google's groups should read them from the package's internal
`parse_inventory_v1(body, "google")`.

`agent_kinds` labels each agent `wildcard` (`*`), `token` (a leading RFC 9309
product token) or `no_token` (an empty value, `123`, `/bot`); a group with a
`no_token` agent is kept and flagged `group_tokenless`.

### Relationships

Pairs are found only within one group of one body, between non-empty values
that differ as bytes. Each value is read as units: `%HH` and `%25HH` escapes
are decoded for comparison only, decoded bytes that form valid UTF-8 become
code points, and code points in U+00C0..U+017F are decomposed (NFD). A
`relation` is `spelling` (both values have the same units, spelled
differently) or `lookalike` (they differ, but look alike); spelling pairs in
one group share a `family` number, and lookalikes never join a family.
`kinds` is drawn from this closed set:

- `utf8_escape`: a non-ASCII character raw on one side, percent-escaped on
  the other.
- `hex_case`: the same escapes, with hex digits in different case.
- `unreserved_escape`: an RFC 3986 unreserved character raw against escaped
  (`~` and `%7E`).
- `reserved_escape`: a reserved delimiter raw against escaped (`/` and
  `%2F`). Labeled only: an escaped delimiter is not claimed equivalent.
- `unsafe_escape`: any other ASCII byte raw against escaped (`"` and `%22`).
- `double_encoding`: `%25HH` on one side.
- `mixed_escape`: one character's bytes written partly raw, partly escaped.
- `dot_segment`: a literal `.` or `..` path segment against an escaped one.
- `nfc_nfd`: a precomposed letter against its decomposed form, raw or
  escaped. Never `hex_case`, whatever the digits' case.
- `malformed_escape`: a value holds an escape that decodes to no valid UTF-8
  (`%C3` alone, `%E9`) or a `%` that starts no escape (`%zz`, a trailing
  `%`). Such a `%` is never decoded, so `/a%zz` does not pair with
  `/a%25zz`; an escaped invalid byte pairs with the same raw byte.
- `transliteration` (lookalike): equal once combining marks are dropped and
  `ß`, `æ`, `ø`, `œ`, `ł` and `đ` are written in ASCII, with one side free of
  them. Two marked spellings of one base (an accent swap) are no pair.
- `confusable` (lookalike): equal once Cyrillic and Greek letters from a
  small subset of Unicode's confusables are written as their Latin
  lookalike.

A pair with more than one kind, or with `mixed_escape` or `malformed_escape`,
is `uncertain`. A raw `*` or `$` never pairs with its escape: they are
pattern characters. Each value is kept as written; `malformed` flags a rule
whose value holds a malformed escape, paired or not.

The outputs carry real digests and, through the scopes, real hosts. Keep
them under `ROBOTSTXTR_CORPUS_OUT`, never in the repository.

## Encoding-variant experiment contract

`dev/corpus/encoding-experiment.R` evaluates the candidates the inventory
finds in one body (ROBO-ybiyyffa). It is a set of functions, not a command:
source `harness.R`, then `encoding-inventory.R` in a child environment, then
this file in a child of that (the test's `ex_load()`), and call
`ex_run(body, controls)`. It calls the harness's `evaluated_text()` for
the NUL-free body, and the inventory's `ei_parse()`, `ei_scan_body()` and
capture-state functions for spans, NUL order, candidates and capture
states; it reads no corpus. It copies one piece of harness logic:
`ex_witness_bytes()` repeats `rule_paths()`'s `*` drop, final-`$` drop and
leading `/`, without the escaping, and the test pins the copy against
`rule_paths()`. Values come from `ei_parse()`, and the test pins that they
agree with the harness's `rule_values()`. Its fixtures are synthetic
bodies under `tests/testthat/test-encoding-experiment-ybiyyffa.R`; no
replay harness or
manifest comes with it (ROBO-tnbhhzvk owns replay).

### The grid

Witnesses are one target per candidate rule, spelled as the rule spells it
(`*` and a final `$` dropped, a leading `/` ensured, nothing escaped), plus
the caller's `controls`. A target is one witness however many rules name
it (the same value in two groups, or under Allow and Disallow):
`rules$witness` maps every rule to it by target bytes. Each witness is
evaluated under every
`url_normalization` (`rfc3986`, `whatwg`, `none`) on every backend
(`google`, `bing`, `yandex`), each under its own ruleset and a token its
matcher accepts (`Googlebot`, `bingbot`, `Yandex`), with `url_steps` left
NULL. A cell keeps the decision, the evaluator's reason, `matched_line`,
`matched_rule_value` and its raw bytes (the google matcher reports none),
`matcher_url`, `matcher_input_bytes` and `matcher_body_truncated`.

### Three change columns

`changes` has one row per candidate pair, mode and backend, on the
original body:

- the spelling change: `spelling_change`, whether the two rules' value
  bytes differ, beside the inventory's `relation` and `kinds`;
- the target change: whether the two witnesses reach the matcher as
  different `matcher_url`s;
- the decision change: whether their decisions differ.

They are not merged, and rows whose decisions agree are kept. A pair
with a side that has no evaluated cell is `failed`, with `reason` naming
the rule and its cell's failure. Under `whatwg` a raw non-ASCII target
and its escape can reach the same target; the tests pin that as a
relation, not as literal bytes.

Rows compare across backends only while every backend reads the same
group. In a body with agent-specific groups (a `Googlebot` group beside
`*`), each backend's token picks its own group, so a difference between
backends mixes group selection into the comparison.

### Counterfactuals

Each candidate rule is masked in place: its value bytes, in the evaluated
body, become as many ASCII bytes, a `/` and then a letter no witness holds
in either case. The directive, line breaks and line count stay. No mask is
assumed neutral. On each mode and backend the mask counts as neutral only
when every cell was evaluated on both bodies, `matcher_input_bytes` and
`matcher_body_truncated` are unchanged for every witness, no witness is
matched by the mask, and every witness whose target is not one of the
rule's or its pairs' targets keeps its decision and matched line. A match
by the mask is its value bytes in `matched_rule_value_raw`, or, on google,
which reports no raw value, the masked line's number; bing and yandex end
no line at a lone CR, so their line numbers are not read that way. Then
`isolated_contribution` is `decision_change`, `match_change` or `none`. Otherwise it is `unsupported`,
with `unsupported_reason`; a value of one byte has no mask and is
`unsupported` too. `contributions` also gives the window (`window_bytes`,
`window_truncated`) and whether the variant line ends inside it, so
boundary bodies around Google's 512,000-byte window show their cutoff
exposure.

Deleting the rule's line is a separate experiment on a modified body:
`deletions`, `experiment = "literal_deletion"`, with its own
`deletion_effect` and `window_changed`. It is never reported as an
isolated contribution. `window_changed` is cutoff exposure, not size
(every deletion shortens the body): it is TRUE only when
`matcher_body_truncated` differs, or when the other rules read inside the
window (those whose line ends within `matcher_input_bytes`) differ, as when
deleting a line pulls a cut line back inside Google's window.

### Failures and capture states

A cell the evaluator does not decide (an unsupported token or profile, an
invalid URL) is a `failed` row with the evaluator's reason. A call that
stops is retried one witness at a time, so only the refused target's cells
fail, with the condition as the reason. Nothing is dropped; a pair or a
mask with a failed cell is `failed` or `unsupported`.

`capture` takes the body's occurrence `truncated` flags and its
`robots.rds`-like records, read with the inventory's `ei_occ_state()`,
`ei_state()` and `ei_rds_flag()`. No metadata, an NA, all NA, or a mix of
FALSE and NA is `unknown`, never `complete`, and every row carries that
`capture_state` beside its window columns: a body the window read whole
can still be `unknown`.

### The NUL path

The body evaluated is the body with every NUL removed (path a, as the
harness's `evaluated_text()`), and spans, masks and windows count those
bytes; `meta$nul_path` is `evaluated_text` and `meta$nul_removed` counts
the NULs. Values are read with NULs removed before trimming, so
`Disallow:<NUL> /a` is `/a`. The raw bytes are not evaluated: the Google
matcher would end a line at its first NUL, so a raw body with a NUL can
decide differently, and the tests pin one such case. Bing and yandex end
no line at a lone CR, so a CR-only body reads as no rules there while the
inventory and Google see its lines.
