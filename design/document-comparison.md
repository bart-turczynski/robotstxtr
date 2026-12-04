# Document comparison: `robots_compare_documents()` (ROBO-wkxsizby)

Status: specification, 2026-12-04, for the owner's sign-off. Merging this
file is the approval the ticket's first acceptance criterion asks for; code
lands after it, one MR per level (section 9). It binds the owner's API
decision of 2026-12-02, the 2026-11-27 refinements, and the decisions of
2026-12-04 taken after three independent design reviews (Codex, Gemini 4
Neon, Claude; kept outside git). Code claims were checked against
origin/main 0ae47ed.

MUST, MUST NOT and SHOULD carry their RFC 2119 meaning, as in
`design/engine-contract-v1.md`.

## Why

Anyone holding several robots.txt files (versions over time, http and https
scopes, a stored copy and what a URL serves now) needs to know whether they
differ in a way that matters, and under which reader.
`robots_compare_fetches()` (R/robots_compare_fetches.R:150) answers only for
responses it fetches itself, byte for byte. The consumers that wait on this
function:

- news-ai-access, over every robots.txt file it has collected;
- the DisallowAITraining impact report (ROBO-xdzgtkmm), which compares an
  original body with a variant it builds itself;
- NEWS-crmblhey, which compares original, stripped and repaired variants;
- the encoding-migration study (ROBO-ljqlocop), section 8.

## 1. Principles

1. **Reader parity is the target.** A result cell is (document, reader,
   token, URL). Readers are a second comparison axis: fix the reader and
   vary the document (versions, serving variants), or fix the document and
   vary the reader (engine disagreement). Pairs MAY run across readers.
2. **No reader's semantics leak into another's.** Grouping, line ends, BOM,
   stack-ending lines and value canonicalization are each reader's own.
   Where a reader cannot supply a field, the cell reads `not_available`
   with the ticket it waits on; it MUST NOT be filled from Google's view.
3. **Raw bytes are kept.** Google's rule value is post-`MaybeEscapePattern`
   (src/collector_binding.cpp:17-21: `%aa` equals `%AA`, and a raw non-ASCII
   byte equals its escape), and `validation_groups()`'s `key` drops a
   trailing `*` (R/robots_validate.R:3653-3657). Both hide spellings this
   function exists to show. Every rule row carries the value bytes exactly
   as written; a reader's matched value is a separate column.
4. **Equal is bounded.** Equal results read "no difference found on these
   probes", never "equivalent". A lexical label (only line endings differ)
   never says "harmless": line ends, BOM, blank lines and whitespace before
   the colon change meaning on Bing or Yandex (design/engine-disagreements.md,
   classes 1, 2, 4, 7 and 8).
5. **Our backend, not the live engine.** `bing` and `yandex` are this
   package's backends. Where the evidence shows the live engine differs
   (for example class 1, a blank or comment line ending a Yandex stack), the
   `readers` table says so. Results are never presented as engine truth.
6. **Offline by default.** `max_requests = 0` makes no network request.
7. **Corpus scale.** Each distinct body is prepared once per reader; output
   is sparse (changes, not matrices). No step is quadratic in documents.

## 2. Call

```r
robots_compare_documents(
  documents,
  tokens,
  readers = c("google", "bing", "yandex"),
  urls = NULL,
  pairs = NULL,
  derive_probes = TRUE,
  max_probes = 256L,
  url_normalization = NULL,
  levels = c("bytes", "decisions", "rules"),
  max_requests = 0,
  timeout = 10,
  max_bytes = 524288L,
  safety_level = "strict",
  fetch_allow_ranges = character()
)
```

- `readers`: ids from `engine_readers_ids_v1()` (R/engine-contract-v1.R:401):
  google, bing, yandex, rfc9309, chatgpt, claude. Named `readers`, not
  `backends`: chatgpt and claude run on the google backend but differ in
  policy (R/engine-contract-v1.R:439-460: URL steps, claude's body limit),
  so a backend list cannot say which was meant. Default google, bing,
  yandex; chatgpt, claude and rfc9309 on request.
- `tokens`: product tokens, read per reader as `robots_evaluate_text_v1()`
  reads `robots_product_token` (R/engine-contract-v1.R:3895). Named after
  the contract's term; "agent" collides with the HTTP `User-Agent`.
- `urls`: caller probes, as absolute URLs or as paths. A path is joined to
  each document's scope (section 3); a document without a scope gets the
  documented placeholder origin `https://scope.invalid`, and its cells
  carry `scope_assumed = TRUE`.
- `derive_probes`, `max_probes`: section 6.
- `url_normalization`: passed per reader to the evaluator. `NULL` keeps each
  reader's default. `"none"` (new, ROBO-ljqlocop) evaluates the probe bytes
  as given, so a raw and an escaped witness stay distinct. It MUST be
  refused for chatgpt and claude, whose URL steps replace it, as the
  evaluator already refuses (R/engine-contract-v1.R:1188-1191).
- `levels`: which tables are computed. `"bytes"` is always on.
  `"diagnostics"` is reserved (section 7).
- `max_requests` and the fetch arguments: URL rows are fetched only through
  `robots_compare_fetches()`, and only when `max_requests > 0`. That
  function refuses a zero budget (`validate_max_requests()`,
  R/fetch-policy.R:622), so an offline call MUST NOT call it: URL rows then
  read `document_status = "not_requested"`.

Input errors (a missing `document_id`, a duplicated one, a row naming no
source or two, an unknown reader, a token outside the RFC 9309 grammar)
abort before any work. A failure on one document (unreadable file, fetch
failure) is reported on its row and never aborts the run.

## 3. `documents`

A data frame, one row per document.

| Column | Required | Meaning |
|---|---|---|
| `document_id` | yes | unique key |
| `file`, `body`, `text`, `url` | exactly one | path; raw vector (list column); character; URL to fetch |
| `comparison_set` | no | default one set; documents are paired only within a set unless `pairs` says otherwise |
| `order` | no | numeric or `POSIXct`; the version order within a set and scope |
| `observed_at` | no | when the caller captured it |
| `scheme`, `host`, `port` | no | the scope; derived from `url` rows. Scopes are never merged |
| `capture_state` | no | `complete`, `truncated` or `unknown` |
| `http_status` | no | for a stored capture; a 4xx or 5xx is a policy outcome, not a body |
| `http_user_agent` | no | URL rows: passed to `robots_compare_fetches()` as the variant's header |
| `label` | no | free text, echoed |

`capture_state`: a fetched row takes it from `body_truncated`; a local row
without the column is `unknown`, never `complete`. The three states match
`ei_occ_state()` (dev/corpus/encoding-inventory.R:704). A truncated or
unknown body is never byte-equal to another body.

## 4. Pairs

`pairs` (optional) is a data frame `from_document_id`, `to_document_id`,
and optionally `from_reader`, `to_reader`. Default: within each
`comparison_set` and scope, each document against the next by `order`,
under each reader against itself. Ties or missing `order` within a set and
scope abort ("ambiguous order"). Cross-scope and cross-reader comparisons
need explicit rows. Recurrence labels (section 5) do not depend on
adjacency: a body, rule or decision returning after several versions is
found whatever the pairs are.

## 5. Output

A list of class `robotstxtr_document_comparison`. Every table is long and
sparse; unchanged cells appear only in `cells`, once per distinct body.

**`documents`**: the input row's keys, then `source_kind`,
`document_status` (`ok`, `read_error`, `not_requested`, `fetch_failed`,
`input_invalid`), `http_status`, `capture_state`, `body_size`,
`body_label` (report-local: equal labels mean identical complete bytes,
as `compare_body_labels()` assigns them, R/robots_compare_fetches.R:331)
and `body` (exact bytes, list column). Fetch columns as
`robots_compare_fetches()` reports them for URL rows.

**`readers`**: one row per requested reader: `reader`, `backend`,
`revision`, `availability` (from `robots_engine_contract_v1()`,
R/engine-contract-v1.R:1895), then one column per capability (`decisions`,
`selected_group`, `rules`, `groups`, `other_lines`, `diagnostics`), each
`available`, `limited` (with the reason in `note`) or
`not_available: <ticket>`, and `fidelity_note`, the known gaps between
this backend and the live engine.

**`pairs`**: `pair_id`, `from_document_id`, `to_document_id`,
`from_reader`, `to_reader`, `bytes_equal` (`NA` when either side is not
complete), `lexical_kind` (`identical`, `line_endings`, `whitespace`,
`comments`, `bom`, `content`; a label of the byte edit only, never of its
meaning), `decision_changes`, `rule_changes`, `status`.

**`cells`**: one row per (distinct body, reader, token, probe), joined to
documents by `body_label`: `url`, `url_decision`, `matched_line`,
`matched_rule_type`, `matched_rule_value_raw`, `selected_group_lines`,
`group_token`, `reader_status`, `scope_assumed`, and the evaluator's
`group_selection` columns kept as it reports them. The selected group comes
from the reader's own selection, never from `group_token` alone; a specific
group whose rules miss the URL stays specific.

**`decision_changes`**: one row per (pair, token, probe) whose decision,
deciding line or selected group differs: both sides' cell columns, and
`change` (`decision`, `deciding_line`, `selected_group`).

**`rules`** (level `rules`): one row per (distinct body, reader view,
rule): `body_label`, `reader_view`, `group_id`, `group_agents` (the raw
User-agent values of the group, ordered), `type`, `value_raw` (exact bytes),
`value_matched` (the reader's canonical value), `line`, `rule_id`
(report-local: equal for the same (reader view, sorted agent keys, type,
`value_raw`) in any body).

**`rule_changes`**: per pair: `change` (`added`, `removed`, `moved`, a rule
whose agent set changed), `rule_id`, both sides' lines, and
`returning` (TRUE when the `rule_id` was present in an earlier version of
the same set and scope, then absent). Pure reordering within unchanged group
membership is no change; a permutation that moves a rule to another group
is `moved`.

**`other_lines`** (level `rules`): Sitemap, Crawl-delay, Clean-param, Host,
Content-Signal and unknown lines per body and reader view, with changes per
pair, kept apart from access rules.

**`probes`**: `probe_id`, `url`, `origin` (`given`, or `derived` with the
document and line it came from), and the attribute `max_probes` with the
number dropped by the cap.

## 6. Probes

When `derive_probes = TRUE`, one union is derived from the rule values of
BOTH sides of every pair and applied identically to every document and
reader compared: the value itself; its slash forms (`/P`, `/P/`, `/P*`,
`/P/*`, `/P$`, `/P/$`, missing and extra leading slash); a child; a
sibling-prefix (`/Px`); a query; and, for a value that moved, both the old
and new location. `*` and `$` are expanded to concrete paths. Caller
probes are kept. The list is deterministic (sorted, then capped at
`max_probes`) and the cap and drop count are recorded. Equal cells on
these probes are never a claim of equivalence (2026-11-27 refinement).

## 7. What each reader can supply, and what it waits on

| Reader | bytes | decisions | selected group | rules and groups | other lines | diagnostics |
|---|---|---|---|---|---|---|
| google, chatgpt, claude | yes | yes, any token | yes | Google's parser view (`validation_groups()`, R/robots_validate.R:3600) plus raw bytes: ROBO-itlyjgav | Google view: ROBO-itlyjgav | reserved |
| bing | yes | `bingbot`, `adidxbot` only until ROBO-jtsmzesl and U4 (ROBO-bqfdoimn) | not reported today (R/engine-contract-v1.R:3247) | `not_available` until BING-wkcgovqr, ROBO-jtsmzesl, ROBO-itlyjgav | same | reserved |
| yandex | yes | `Yandex`, `YandexAdditionalBot` only until ROBO-jtsmzesl and U4 | not reported today | `not_available` until YDX-erlregdy, ROBO-jtsmzesl, ROBO-itlyjgav | same | reserved |
| rfc9309 | yes | `not_available` until ROBO-tcgppljp | same | same | same | reserved |

The vendored Bing and Yandex cores expose `Parse`, `Evaluate`, sitemaps and
crawl-delays or clean-params (src/vendor/robotstxtbing/include/robotstxtbing/policy.h:24-30,
src/vendor/robotstxtyandex/include/robotstxtyandex/policy.h:24-33) and parse
diagnostics (`ParseResult`), but no group or rule inventory. The generic
token mode and the selected group (`EvaluateToken`, `SelectedGroup`) are on
both siblings' main, unreleased (ROBO-bqfdoimn, comment of 2026-11-29).
The owner's 2026-12-04 decision puts the inventories into the same sibling
releases (BING-wkcgovqr under robotstxtbing 0.2.0, YDX-erlregdy under
robotstxtyandex 0.3.0), so robotstxtr 0.4.0 can ship every column above
filled. Until a dependency lands its cells read `not_available: <ticket>`
and the `readers` table says so; nothing is dropped.

Diagnostics differences are reserved, not specified: none of the four
consumers reads them yet. A generator of single-edit counterfactuals is
out: callers build their own variants and pass them as documents.

## 8. The encoding-migration study (ROBO-ljqlocop)

The study classifies, per scope over capture order: exact equality first;
then `uncertain` (either capture truncated or unknown, a lookalike pair, or
a reader result not available); then spelling migration (equal `ei_units()`,
dev/corpus/encoding-inventory.R:393, and equal witness decisions under every
reader evaluated); else policy change. This function supplies what it
needs: `value_raw` and `rule_id` in `rules`; `capture_state` on both sides;
`rule_changes` with removed and added rules of one agent set in the same
pair, which the study relates with `ei_relate()` (:578); and witness URLs
in both spellings evaluated with `url_normalization = "none"`. The study's
"spelling migration" is its bounded category, not equivalence.

## 9. Delivery

Each unit is its own MR, gated as usual:

1. **Spec**: this file and the PRD amendment (design/PRD.md §3).
2. **Documents, bytes, capabilities**: the call, input checks, local and
   URL rows, `documents`, `readers` with every capability column, `pairs`
   with `bytes_equal` and `lexical_kind`, body labels by distinct-body
   grouping (`matcher_body_groups_v1()`, R/matcher-batch-v1.R:46), not the
   pairwise scan in `compare_body_match()` (R/robots_compare_fetches.R:359).
3. **Decisions across readers**: `cells`, `decision_changes`, caller
   probes, `url_normalization`. One `evaluate_rows_v1()` batch per reader
   over all distinct bodies (R/engine-contract-v1.R:3069), never a loop of
   `robots_evaluate_text_v1()`.
4. **Rules and derived probes**: `rules`, `rule_changes`, `other_lines`,
   `probes` derivation. Needs ROBO-itlyjgav for bing, yandex and raw bytes.
5. **Diagnostics** (reserved): specified in its own amendment when a
   consumer asks.

## 10. Acceptance criteria

- A local-only call makes no network request; a remote input never exceeds
  `max_requests`.
- Each level has synthetic fixtures; a synthetic many-document manifest
  runs with one failing row reported and the rest compared.
- Moving a rule to another group is a rule change; pure reordering within
  unchanged membership is not.
- The U+2028 control from the ticket: `User-agent: *<U+2028>\nDisallow:
  /private/<U+2028>\n` against the same text without U+2028 is reported as
  different under google.
- The 2026-11-27 cases: the slash-boundary set for Allow and Disallow, the
  relocation `/blocked/` to `/prefix/blocked/`, whole-body A→B→A and
  A→B→C→A, and a single rule reverting while other lines change, each with
  its expected `rule_changes`, `returning` and `decision_changes`.
- A reader that cannot supply a column yields `not_available` with its
  ticket, never Google's value: a fixture where Yandex groups differently
  from Google shows it (once YDX-erlregdy lands; before, `not_available`).
- `value_raw` keeps `/café` and `/caf%C3%A9` distinct; `value_matched`
  under google shows them equal.
- Equal results are worded "no difference found on these probes".
- `.fleet-ci/gate auto` passes for each MR.
