# Document comparison: `robots_compare_documents()` (ROBO-wkxsizby)

Status: specification of 2026-12-04, signed off and merged; amended
2026-12-05 and 2026-12-12 (below). Delivery units 1 to 4 have landed
(section 9) and the function is exported. The original binds the owner's API
decision of 2026-12-02, the 2026-11-27 refinements, and the decisions of
2026-12-04 taken after three independent design reviews (Codex, Gemini 4
Neon, Claude; kept outside git, the Claude review as a summary on the
ticket). Code claims were checked against
origin/main 0ae47ed.

MUST, MUST NOT and SHOULD carry their RFC 2119 meaning, as in
`design/engine-contract-v1.md`.

## Amendment (2026-12-24)

1. §5 `rules`, `other_lines` and the change tables, §7 bing (#96): Bing's
   crawlers read one file differently, so the document-level rows follow the
   crawlers in `tokens`, one reader view per reading: `bing` (Bingbot's, as
   before), `bing_adidxbot` (AdIdxBot's) and `bing_other` (any other token's).
   Before, every token got Bingbot's rows.
2. §5 change tables (#96): each has two more leading columns,
   `from_reader_view` and `to_reader_view`. bing against bing compares a
   reading with the same reading only, so what sets two crawlers apart is
   never reported as a change of the file.

## Amendment (2026-12-12)

The text catches up with the code; no behavior changes. It replaces what the
2026-12-05 items and decisions below say of bing and yandex as waiting
readers.

1. §5, §7 yandex: its core's own inventory is bound (`Policy::parsed()`,
   robotstxtyandex 0.4.0, ROBO-yvcpayax, 2026-12-11), so its selected
   group's lines, rules, groups and other lines are filled
   (`cd_yandex_view()`, `cd_join_selected()`). rfc9309 alone still waits
   (`cd_waiting_readers`): what items 6, 7 and 11 and decisions (d) and (e)
   say of a waiting reader now applies to it only; their general rules still
   hold for every reader.
2. §5 `cells`: bing and yandex decide every in-grammar token
   (ROBO-bqfdoimn), so none of their cells is `not_available` for its token.
3. §5 declined views: bing and yandex decline a view where their cells are
   not evaluated from the rules, as the google readers do
   (`cd_view_outcomes()`).
4. §5 `other_lines`: each view keeps its own core's types, which for Bing
   and Yandex go past `sitemap` and `unknown` (`cd_view_tables()`).
5. §6: derived probes come from Google's and claude's decoded views only, so
   a call whose readers are all among bing, yandex and rfc9309 derives none
   (`cd_derive_probes()`).
6. §5 to §7: gemini (ROBO-vawdllds) is a google reader, so what these
   sections say of google holds for it, with the `Google-Extended` group as
   its own and Google's window as its limit (`cd_google_readers`).
7. §9, §10: units 1 to 4 have landed, and the Yandex grouping fixture exists.
   The `diagnostics` level stays deferred until a consumer asks.

## Amendments (2026-12-05)

Delivery units 2 to 4 are built (section 9). This amendment brings sections
5, 6, 7 and 9 in line with the code, R/robots_compare_documents.R, before
the function is exported; it needs the owner's sign-off like the original.
Each change in one line:

1. §5 `cells`, `document_cells`, `decision_changes`: keyed on (`body_label`,
   `capture_state`, `http_status`, `termination_reason`,
   `terminal_redirect_reason`), not `body_label` alone; a status without a
   labeled body is keyed `status_<code>` (`cd_cell_keys()`).
2. §5 `cells$reader_status`: `available`, `not_available: <ticket>` or
   `not_evaluated` (`cd_reader_status()`).
3. §5 `cells`: `rfc9309_basis` and `rfc9309_basis_points` added
   (`cd_cell_columns`).
4. §5 probes: an absolute `http://` or `https://` URL, or a path starting
   with `/`; anything else aborts (`cd_validate_urls()`, `cd_is_absolute()`).
5. §5 `body_returning` and every `returning` are character: `"TRUE"`,
   `"FALSE"`, `"uncertain"` or `NA` (`cd_returning_walk()`).
6. §5 `pair_readers`: `not_compared` with `NA` counts when no requested
   level actually compared the pair, which takes precedence over
   `partial`; a waiting reader's placeholder views (bing, yandex, rfc9309)
   never count as a comparison, and neither does a decisions level where
   no cell was supplied by both sides (`cd_decision_changes()`,
   `cd_rules_level()`, `cd_merge_pair_readers()`; decision (e)).
7. §5 `pair_readers`: `partial` when some requested work was compared and
   a side's reader waits on a ticket (bing, yandex, rfc9309) or, under the
   decisions level alone, a compared cell is `not_available`
   (`cd_decisions()`, `cd_merge_pair_readers()`).
8. §5 result attributes `levels`, `max_requests`, `requests_made` and
   `package_version` (`robots_compare_documents()`).
9. §5 `selected_group_lines` and `matched_rule_value_raw` under google,
   chatgpt and claude are joined from the parse inventory; the sentence
   "Joining the category to the parser view is not a substitute" is cut, as
   it contradicted the 2026-12-04 ruling (`cd_join_inventory()`).
10. §5 `rules`: a reader view is keyed on (`body_label`, cut), so the same
    bytes cut and complete are two views; `unknown` folds into complete
    (`cd_views()`).
11. §5 `rules` and `other_lines` rows carry the document's own
    `capture_state` and a `status` column; a waiting reader gets one
    placeholder row per view (`cd_view_tables()`).
12. §5 declined views: where a reader's cells read `not_evaluated` (a cut
    short of the window, a stored 206), the document has no rules view, no
    row and no rules comparison (only `n_rule_changes` is `NA`; the merged
    status follows the decisions level); `returning` walks it as
    `"declined"` (`cd_views()`, `cd_view_returning()`).
13. §5 claude's refused view comes from the evaluator's refusal on the
    document's evidence (`claude_size_refused_v1()`), not from the body
    length alone (`cd_view_outcomes()`).
14. §5 `rule_changes`: a removed and an added `rule_id` of one `rule_key`
    pair one to one, in `group_key` order, as `moved`; groups of one
    `group_key` form one unit (`cd_rule_diff()`, `cd_google_view()`).
15. §5 `other_lines`: only the inventory's types, `sitemap` and `unknown`,
    with exact `name_raw` and `value_raw`; no Crawl-delay, Host or other
    classification (`cd_view_tables()`).
16. §5 `other_line_changes` is its own table: `added` or `removed` on the
    exact (type, name, value), no `returning` (`cd_other_diff()`).
17. §5 `probes`: `source_document_id`, `source_line`, `source_reader_view`
    and `component` columns, and the `dropped` attribute, one count per
    component (`cd_derive_probes()`; decision (a)).
18. §6 the derivation recipe as built; `//P` is derived only from a value
    written with `//`, never from `/P` (`cd_probe_forms()`).
19. §6 a derived probe equal to a caller probe's path and query (scheme,
    authority and fragment dropped) is not added (`cd_probe_target()`).
20. §7 rfc9309: `not_available: reserved` for every column but decisions,
    which read `available` when its matcher is registered, `not_available:
    reserved` otherwise (`cd_capabilities()`, `cd_readers_table()`).
21. §7 google, chatgpt, claude: `selected_group`, `rules`, `groups` and
    `other_lines` read `available` (`cd_capabilities()`).
22. §9 unit 4 landed in two MRs: 4a the rules level, 4b this amendment and
    the export.
23. §1 principle 7, §5 lead: each evaluation key (§5 `cells`) is read once
    per reader, in one batch per reader; the Google-view inventory once per
    view key, shared by google, chatgpt and claude (`cd_decisions()`,
    `cd_views()`).
24. §5 `body_returning` and every `returning`: `"TRUE"` is decided before
    `"uncertain"`, so a return whose version and the one just before it
    are complete reads `"TRUE"` even through an earlier cut
    (`cd_returning_walk()`).
25. §6 first paragraph rewritten to the recipe as built, so §6 has one
    recipe; §10's line on ROBO-itlyjgav now states the join
    (`cd_derive_probes()`, `cd_join_inventory()`).
26. §6 derived probes are capped, reported and compared per connected
    component of the pair plan, not once per call; the decision walk of a
    change row also evaluates its probe on the versions it reads that
    `cells` lacks, so a stored version in no pair is never unknown there;
    under explicit `pairs` a document in no pair has no derived-probe rows
    in `document_cells`, nor in `cells` unless it shares its evaluation key
    with a paired document (`cd_components()`, `cd_derive_probes()`,
    `cd_eval_plan()`, `cd_walk_cells()`; decision (a)).
27. §5 `body_returning` and every `returning`: an `ok` 2xx fetch that
    stored no body stays in every walk as a version of unknown bytes
    (`cd_bodyless_2xx()`; decision (c)).

### Decided (2026-12-05)

The owner delegated these five choices to an agreement of three models
(the lead, Codex and Gemini); all three agreed on every item.

- (a) **Derived-probe cap scope.** Decided: one cap per connected
  component of paired documents. The code derives, dedupes, sorts and
  cuts at `max_probes` per component (so the total grows up to components
  × `max_probes`), reports and compares each derived probe only on its
  component's documents (evaluating it on the other versions a change
  row's decision walk reads too, for that walk only), and reports each
  probe's `component` and
  each component's cut in `dropped`.
- (b) **"A, 404, A".** Decided: accepted as built. `body_returning` and
  rule and group `returning` pass over the 404, while
  `decision_changes$returning` walks its status cell as a complete version
  (RFC 9309 §2.3.1.3: allow all); A, B, 404, A is pinned at the decisions
  and rule levels.
- (c) **An `ok` 2xx fetch that stored no body.** Decided: every level reads
  a recurrence through it as `"uncertain"`, as the decisions level did.
  The code keeps it in `body_returning` and in the rules and groups walk
  as a version of unknown bytes, so only a version between the two a
  recurrence compares makes it `"uncertain"`; every column stays
  character.
- (d) **Placeholder rows for a document a waiting reader's cells
  decline.** Decided: accepted as built, as stub behavior until the
  re-vendor (ROBO-jtsmzesl). bing, yandex and rfc9309 alike keep one
  placeholder row per view in `rules` and `other_lines`; it never counts
  as a comparison (see (e)).
- (e) **Counts and status where nothing was compared** (ROBO-jzwxwgjd).
  Decided: fixed. `n_decision_changes` is `NA` and the decisions level
  `not_compared` when no cell was supplied by both sides; a waiting
  reader's placeholder views compare nothing, so `status` is
  `not_compared` when no requested level compared anything, `partial`
  when some requested work was compared and other work was unavailable,
  and 0 stays for a real comparison. `n_rule_changes` had no such defect.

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
7. **Corpus scale.** Each distinct evaluation key (section 5, `cells`) is
   evaluated once per reader, in one batch per reader; output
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
  google, bing, yandex, rfc9309, chatgpt, claude, gemini. Named `readers`, not
  `backends`: chatgpt and claude run on the google backend but differ in
  policy (R/engine-contract-v1.R:439-460: URL steps, claude's body limit),
  so a backend list cannot say which was meant. Default google, bing,
  yandex; chatgpt, claude, gemini and rfc9309 on request.
- `tokens`: product tokens, read per reader as `robots_evaluate_text_v1()`
  reads `robots_product_token` (R/engine-contract-v1.R:3895). Named after
  the contract's term; "agent" collides with the HTTP `User-Agent`.
- `urls`: caller probes, as absolute URLs or as paths. A path is joined to
  each document's scope (section 3); a document without a scope gets the
  documented placeholder origin `https://scope.invalid`, and its
  `document_cells` rows carry `scope_assumed = TRUE` (`cells` has no such
  column).
- `derive_probes`, `max_probes`: section 6.
- `url_normalization`: passed per reader to the evaluator, one of
  `engine_url_normalizations_v1()` (R/url-preprocessing-v1.R:58-60).
  `NULL` means `"rfc3986"` for google, bing, yandex and rfc9309, the
  public evaluator's default (R/engine-contract-v1.R:3898), not the
  internal `evaluate_rows_v1()` default of `"none"` (:3072); for chatgpt
  and claude it means their own URL steps. `"none"` evaluates the probe
  bytes as given, so a raw and an escaped witness stay distinct
  (ROBO-ljqlocop). Any non-NULL value with chatgpt or claude in `readers`
  aborts the call, as the evaluator refuses it for them
  (R/engine-contract-v1.R:1188-1191); those readers are never skipped
  silently.
- `levels`: which tables are computed. `"bytes"` is always on.
  `"diagnostics"` is reserved (section 7): asking for it aborts with class
  `robotstxtr_level_not_built`. `derive_probes = TRUE` needs
  `"rules"`: without it, the call aborts unless `derive_probes = FALSE`.
- `max_requests` and the fetch arguments: URL rows are fetched only through
  `robots_compare_fetches()`, and only when `max_requests > 0`. That
  function refuses a zero budget (`validate_max_requests()`,
  R/fetch-policy.R:622), so an offline call MUST NOT call it: URL rows then
  read `document_status = "not_requested"`.

Input errors (a missing `document_id`, a duplicated one, a row naming no
source or two, an unknown reader, a token outside the RFC 9309 grammar)
abort before any work. A failure on one document is reported on its row and
never aborts the run: an unreadable file (`read_error`), a fetch failure
(`fetch_failed`), a URL row left over when the request budget ran out
(`budget_exhausted`), and a row whose own values are malformed though the
frame is well formed, such as a `url` that does not parse or an
`http_status` outside 100-599 (`input_invalid`).

## 3. `documents`

A data frame, one row per document.

| Column | Required | Meaning |
|---|---|---|
| `document_id` | yes | one unique, nonmissing id per row (section 4) |
| `file`, `body`, `text`, `url` | exactly one | path; raw vector (list column); character; URL to fetch |
| `comparison_set` | no | default one set; documents are paired only within a set unless `pairs` says otherwise |
| `order` | no | numeric or `POSIXct`; the version order within a set and scope |
| `observed_at` | no | when the caller captured it |
| `scheme`, `host`, `port` | no | the scope; derived from `url` rows. Scopes are never merged |
| `capture_state` | no | `complete`, `truncated` or `unknown` |
| `http_status` | no | for a stored capture; a 4xx or 5xx is a policy outcome, not a body |
| `fetch_user_agent` | no | URL rows: passed to `robots_compare_fetches()` as its `fetch_user_agent` input, the variant's HTTP `User-Agent` header |
| `label` | no | free text, echoed |

`capture_state`: a fetched row takes it from `body_truncated`; a `body` or
`text` row without the column is `complete`, since the caller handed over
the bytes themselves; a `file` row without it is `unknown`, never
`complete`, since a file may be a cut capture. The three states match
`ei_occ_state()` (dev/corpus/encoding-inventory.R:704). The state never
changes grouping: bodies are grouped and labeled by their exact bytes in
every state (section 5, `body_label`). It changes only the verdicts: a pair
with a truncated or unknown side reads `bytes_equal = NA`, and a recurrence
through such a body reads `uncertain`.

A row without `scheme`, `host` and `port` and without `url` has no scope.
All such rows of one `comparison_set` share one scope key, `none`, and
are paired with each other by `order`, never with a scoped row unless
`pairs` says so.

## 4. Pairs

`pairs` (optional) is a data frame `from_document_id`, `to_document_id`,
and optionally `from_reader`, `to_reader`. Default: within each
`comparison_set` and scope, each document against the next by `order`,
under each reader against itself. Ties or missing `order` within a set and
scope abort ("ambiguous order"). Cross-scope and cross-reader comparisons
need explicit rows. All three id columns must be plain vectors with one
value per row. Lists and matrices are refused. Match `document_id` exactly,
numbers with numbers (integer or double) and text with text. Factors and
dates count as text. For `integer64` ids, load `bit64` and use `integer64`
in all three columns. Unknown ids abort.

Recurrence (section 5) does not depend on adjacency: a
body, a group, a rule or a decision returning after several versions is
found whatever the pairs are, and the four are reported separately, as the
2026-11-27 refinement asks.

## 5. Output

A list of class `robotstxtr_document_comparison`. Every table is long and
sparse; unchanged cells appear only in `cells`, once per evaluation key.

**`documents`**: the input row's keys, then `source_kind`,
`document_status` (`ok`, `read_error`, `not_requested`, `fetch_failed`,
`budget_exhausted`, `input_invalid`; section 2), `http_status`,
`capture_state`, `body_size`, `body_label` (report-local: equal labels mean
identical bytes, whatever the `capture_state`, by the distinct-body
grouping of section 9, `matcher_body_groups_v1()`; 2026-12-04,
ROBO-itlyjgav: not `compare_body_labels()`, which gives every truncated
body a fresh label), `body_returning` (character, decided in this order:
`"FALSE"` when the version just before is a `complete` one of the same
label; `"TRUE"` when this version and the one just before are `complete`,
the one just before is a different body, and an earlier occurrence of the
same `body_label` in the same set and scope is `complete`, whatever lies
between; `"uncertain"` otherwise when a version since the first
occurrence is not a `complete` one of the same label (a cut, unknown
bytes, an `ok` 2xx fetch that stored no body: decision (c)); `"FALSE"`
otherwise and for a label not seen before; `NA` without a label or where
the order is missing or tied; any other `ok` document without a label, a
non-2xx status, is passed over)
and `body` (exact bytes, list column). `http_status` and `capture_state`
read `NA` where the given value was rejected. Fetch columns as
`robots_compare_fetches()` reports them for URL rows.

The result's attributes record `levels`, `max_requests`, `requests_made`
and `package_version` (amendment of 2026-12-05).

**`readers`**: one row per requested reader: `reader`, `backend`,
`revision`, `availability` (from `robots_engine_contract_v1()`,
R/engine-contract-v1.R:1895), then one column per capability (`decisions`,
`selected_group`, `rules`, `groups`, `other_lines`, `diagnostics`), each
`available`, `limited` (with the reason in `note`) or
`not_available: <ticket>`, and `fidelity_note`, the known gaps between
this backend and the live engine.

**`pairs`**: two tables, so byte facts are not repeated per reader.
`pairs` has one row per document pair: `pair_id`, `from_document_id`,
`to_document_id`, `bytes_equal` (`NA` when either side is not complete),
`lexical_kinds` (a set, list column, of `bom`, `line_endings`,
`blank_lines`, `whitespace`, `comments`, `content`; empty when the bytes
are identical; `NA` when `bytes_equal` is `NA`; a label of the byte edit
only, never of its meaning). `pair_readers` has one row per (pair,
`from_reader`, `to_reader`): `n_decision_changes`, `n_rule_changes`, and
`status`, over the requested levels: `not_compared` when no requested
level actually compared the pair, with each level's count `NA`, since
nothing is claimed equal. The decisions level compares nothing when a
side's document is not `ok`, no probe was evaluated, or no cell was
supplied by both sides; the rules level compares nothing when a side's
document has no view or a side's reader has no inventory (rfc9309
today), whose placeholder views compare nothing. A missing
inventory stops only the rules level: the decisions level can still
compare such a pair, which then reads `partial`. Else `partial` when a
side's reader has a `not_available` column (rfc9309) or,
under the decisions level alone, a compared cell is `not_available`; else
`compared` (decision (e) of 2026-12-05, ROBO-jzwxwgjd).
`n_decision_changes` is `NA` where no cell was supplied by both sides; 0
is a comparison that found no change, as for two identical documents.
`n_rule_changes` is `NA` where the rules level did not compare the pair
or a side's reader has no inventory.

**`cells`**: one row per (evaluation key, reader, token, probe path), so
documents of different scopes that serve identical bytes share their
rows; a derived probe only for the keys of its component's documents
(section 6), so under explicit `pairs` a document in no pair has no
derived-probe rows in `document_cells`, nor here unless it shares its
evaluation key with a paired document. The cells the decision walk
evaluates for its other versions (`decision_changes`) are not reported. The evaluation key is (`body_label`, `capture_state`, `http_status`,
`termination_reason`, `terminal_redirect_reason`, `redirects_past_five`), not `body_label` alone
(amendment of 2026-12-05): the same bytes evaluate differently under
another status or cut (a google cut under 512000 bytes is
`incomplete_evidence`, a Yandex 200 over 512000 bytes is `allow_all`).
`capture_state` is `truncated` or `complete` (`unknown` evaluated as
complete), `http_status` the final status evaluated (`NA` for supplied
bytes), `termination_reason` `ceiling` for a URL row's body cut or refused
at `max_bytes`, `NA` for a stored cut, else `none`, and
`terminal_redirect_reason` a URL row's own, `no_location` for a stored
3xx, else `none`. `redirects_past_five` (2026-12-23) is how many redirects
past five a URL row's chain met, else 0: under a raised `redirect_limit` the
same bytes can lie past the redirects Google follows. A document with an `http_status` but no labeled body
(not 2xx, a fetch that stored no body, a redirect error under its last
hop's status) is keyed `status_<code>` in `body_label`, with
`capture_state` `NA`; a document that is not `ok` has no cells.
Columns: the six key columns, `reader`, `token`, `probe_id`,
`url_decision`, `reason` and `matcher_status` (the evaluator's decision
source, so a default allowance stays apart from a matched Allow),
`matched_line`, `matched_rule_type`, `matched_rule_value_raw` and
`selected_group_lines` (list columns), `group_token`, `reader_status`
(`available` where the reader decided the cell, `not_available: <ticket>`
where it cannot, as for an unregistered matcher, and
`not_evaluated` where the evidence left it undecided, `reason` saying
why), the evaluator's `group_selection` columns kept as it reports them,
and `rfc9309_basis` and `rfc9309_basis_points`. Probes (`urls`) are
absolute `http://` or `https://` URLs (ASCII case-insensitive) or paths
starting with `/`; anything else aborts the call. A body evaluated under two scopes is
evaluated once per scope only when a probe was given as an absolute URL
whose origin differs between them; otherwise the probe path is evaluated
under one origin, since a robots.txt match reads only the path and query
(RFC 9309 §2.2.2) and no URL step reads the origin
(R/url-preprocessing-v1.R:22-36). A future step that does MUST switch its
reader to one evaluation per scope.
`document_cells` joins each document to its cells: `document_id`, the five
key columns, `probe_id`, the absolute `url` in that document's scope (an
absolute probe kept as written), and `scope_assumed`.

Where each reader's columns come from:
- `selected_group_lines`: the reader's own selected group, never derived
  from `group_token` alone. For google, chatgpt and claude the evaluator
  returns only a three-way category (`google_group_token_v1()`,
  R/engine-contract-v1.R:2650: own token, parent token, `*`) and no lines,
  so the comparator joins the lines (the ruling below): the lines of every
  inventory group whose `group_key` holds the ASCII-lowercased
  `group_token`, merged in line order, empty without a group (a status
  cell, a claude cell refused for its size). For bing (ROBO-clmquwuo,
  2026-12-07) the comparator joins the lines of every group of Bing's own
  inventory whose start line the core's selection for the token names
  (`Policy::EvaluateToken`'s `TokenSelection::groups`, read once per body
  and token beside the inventory; membership is never re-derived from
  `group_key`), merged in line order, empty without a group. Since
  robotstxtbing 0.3.0 (ROBO-tteivedo) that inventory is the one read for the
  cell's own token: a `Useragent` line opens a group for `bingbot`, since 0.4.0
  (#86) for `adidxbot` too, and for no other token. For yandex
  (ROBO-yvcpayax, 2026-12-11) it joins them from Yandex's own inventory in
  the same way. For rfc9309 it reads `not_available: reserved`,
  which no open ticket supplies. A specific group whose rules miss the URL
  stays specific.
- `matched_rule_value_raw`: the google adapter returns it empty
  (R/google-batch-v1.R:118), so for google, chatgpt and claude the
  comparator joins it (the ruling below); for bing, yandex and rfc9309 it
  holds the matcher's bytes; `NULL` without a matched rule. Under claude, on
  a body that is not valid UTF-8, the join reads claude's decoded view
  (below), so the value holds the `EF BF BD` the matcher read. It MUST NOT be
  filled from `matched_rule_value`, which is post-`MaybeEscapePattern`
  (principle 3).

Ruling of 2026-12-04 (ROBO-itlyjgav): ROBO-itlyjgav changes no evaluation
result, so the evaluator's `matched_rule_value_raw` stays empty. Its parse
inventory (`parse_inventory_v1()`, R/parse-inventory-v1.R, internal) is
what the comparator joins: `matched_rule_value_raw` is the `value_raw` of
the inventory rule whose `line` equals the cell's `matched_line` in the
same reader view, and the inventory's `groups` table lists each group's
User-agent, Allow and Disallow lines (`lines`), from which the comparator
builds `selected_group_lines`.

**Line numbers** (ROBO-itlyjgav): every inventory row's `line` counts lines
as Google's parser and `google_body_split()` split them, LF, CR LF and
a lone CR each ending a line, over the whole body; a BOM belongs to line 1.
Each row also carries its line's byte range (`first_byte`, `last_byte`,
from 1, the line ending left out), and the inventory's `lines` table gives
the range of every line, so a reader whose own numbering differs (the
held Bing CR case, ROBO-jtsmzesl) maps onto this one through the bytes.
Bing's inventory numbers lines the same way (robotstxtbing `inventory.h`:
lone CR, LF and CR LF each end a line, CR CR LF is two, a BOM stays in
line 1), so its rows map 1:1 onto this table; ROBO-clmquwuo pins it. Its
rules also carry the value's own byte range (`value_first_byte`,
`value_last_byte`, from 1, an empty value with last one less than first),
`NA` in Google's view.

**`decision_changes`**: one row per (pair, reader pair, token, probe) whose
decision, decision source, deciding line or selected group differs: both
sides' cell columns, `change` (a set of `decision`, `reason`,
`deciding_line`, `selected_group`, the last only where both readers
report a `group_token`), and `returning` (character, the walk of
`body_returning` over each version's decision, reason and deciding line
under the `to` reader, token and probe: `"TRUE"` when the `to` side's
triple equals that of an earlier `complete` version of the same set and
scope, and this version and the one just before are `complete` and
differ, decided before `"uncertain"`; else `"uncertain"` through a
version that is not `complete`: a cut, a document that is not `ok`, a 2xx
fetch that stored no body; `"FALSE"` otherwise). A status cell is a
complete version in this walk unless its evidence is incomplete, as a 2xx
fetch that stored no body is. The walk reads each version's cell by
(evaluation key, reader, token, probe URL): where `cells` holds none, the
walk evaluates the version's cell itself, for this walk only (section 6),
and only for a change row's walk, up to its `to` document, since a later
version decides nothing. So under explicit `pairs` a stored version in no pair, or in
another component of the set, is read from its bytes, never as unknown;
only a cut, a document that is not `ok` or a 2xx fetch that stored no
body is.

**`rules`** (level `rules`): one row per (`body_label`, `capture_state`,
reader view, rule): `body_label`, `capture_state` (the document's own, so
a `file` row reads `unknown`), `reader_view`, `status` (`available`),
`group_id`, `group_agents` (the raw
User-agent values of the group, ordered), `group_key` (the group's agent
keys, sorted, each normalized as that reader matches tokens: ASCII case
folding and the product-token cut for google, chatgpt and claude, and the
sibling core's own normalization for bing and yandex, ROBO-itlyjgav),
`type`, `value_raw` (exact bytes as the reader's parser reads them; for
Google's view before `MaybeEscapePattern`, without the blanks the parser
strips around the value; for claude's decoded view, the decoded bytes, each
invalid UTF-8 sequence as `EF BF BD`), `value_matched` (the reader's canonical
value), `line`, and two report-local keys: `rule_key`, equal for the same
(type, `value_raw`) in any body, any group and any reader view, and
`rule_id`, equal for the same (`rule_key`, `group_key`), so a pair across
readers matches rules as `rule_changes` says (amended 2026-12-07,
ROBO-clmquwuo: the reader view is not part of either key). A reader with no inventory
(rfc9309, `not_available: reserved`) gets one placeholder row per view whose
`status` is that string and whose other columns are `NA`.

Bing's view (ROBO-clmquwuo, 2026-12-07) is its core's own parse inventory
(robotstxtbing `Policy::inventory(SelectionProfile)`), one per reading that
`tokens` need, since Bingbot and AdIdxBot obey some misspelled field names and
colon-less lines that no other token does (ROBO-tteivedo, #86). Its
`reader_view` is `bing` for `bingbot`, `bing_adidxbot` for `adidxbot` and
`bing_other` for any other token (#96); the first two agree since
robotstxtbing 0.4.0 but for the groups their tokens select, and stay apart
since a later release may part them. A document Bing evaluates has a view
under each. Each is over the complete lines of the first 512,000 bytes, as
Google's is (#238; a body over a parse limit has no inventory: `view_status`
`not_parsed` in the inventory, its cells not evaluated, so the comparator
declines it), grouped by Bing's rules, not Google's (rule 2a's sealed
runs, a Crawl-delay ending a stacked run, an empty User-agent starting no
group). `group_id` counts from 1. Each `group_key` key is a whole
User-agent value folded as the core folds it (ASCII A-Z to a-z, every
other byte kept), written with `%`, `,`, every ASCII control and every
byte from 0x80 as an upper-case `%XX` before the keys are joined by `,`,
so the column stays UTF-8 and splits back into its keys; the raw bytes
stay in `group_agents`. A rule before the first group (an orphan) is
listed, with `group_id`, `group_agents` and `group_key` `NA`; it is keyed
on its own `group_key` `NA`. `value_matched` is `value_raw` with the two
hex digits of each `%HH` upper-cased (the core's only rewrite), as UTF-8,
on a match candidate, and `NA` on an empty, inert or orphan rule and where
the bytes are not UTF-8 or hold a NUL; it is never Google's canonical
form. The inventory (not the comparator's `rules`) also gives each rule
its `rule_status` (the core's `matchable`, `empty`, `inert_member`,
`missing_leading_slash`; `NA` in Google's view), its non-access lines the
types `user_agent`, `sitemap`, `crawl_delay` and `unknown`, and its
diagnostics the core's `DiagnosticCode` names, a vocabulary apart from
Google's. Derived probes come from Google's views and claude's decoded
views (section 6), never from Bing's.

Yandex's view (ROBO-yvcpayax, 2026-12-11) is its core's own parse inventory
(robotstxtyandex `Policy::parsed()`), over the whole body, grouped by
Yandex's rules, not Google's (any other line, a blank or comment line
included, ends a stacked User-agent run). Its lines are numbered as Bing's
are. `group_id` counts from 1, and `group_key` follows Bing's folding and
escaping, with empty User-agent values left out. A rule outside any
group (before the first one, or after an empty User-agent line that opens a
new stack), or one the core rejects, is not listed: it is only a diagnostic.
`value_raw` is the value without the spaces and tabs around it, and `value_matched` the
same bytes as text, since the core matches them as they are; it is `NA`
where a character value cannot hold them. In the inventory `rule_status` and
the value byte ranges are `NA`. On a fetched 200 over 512000 bytes the
evaluator allows all without reading a rule, so the comparator declines the
view; supplied bytes of that size keep theirs. No probe is derived from this
view either.

A reader view is the rules the reader actually applies: each reader's
`body_limit_bytes` (R/engine-contract-v1.R:448-451; 512000 bytes for
google and chatgpt, claude's refusal limit for claude) is applied before
the inventory is taken, so a rule past the limit is never listed. Readers
whose views are byte-for-byte the same on a body share a `reader_view`
value on it; claude gets its own wherever its limit cuts differently.
Claude's limit is a refusal, not a window: over it the whole host is
refused, so the claude view of such a body holds no rule (`view_status`
`refused` in the inventory, ROBO-itlyjgav, whose four capability cells
read `refused` too, and no inventory table holds a claude row); at or
under it, claude shares Google's view, unless the body is not valid UTF-8
(ROBO-gjhhpmaf). Claude-User reads each invalid sequence as U+FFFD, so
there claude's view is its own (`reader_view` `claude`): Google's view of
the replacement-decoded bytes, each line keeping its number and the served
body's byte range, Google's window applied to the decoded bytes. Rule keys
are numbered over Google's views, Bingbot's, Yandex's, claude's own and then
Bing's other readings, so no number depends on whether a later one is read. A refused body is not decoded. The refusal is the evaluator's, on
the document's evidence (`claude_size_refused_v1()`), so a ceiling cut of
500000 bytes or more is refused although the bytes kept are fewer; the
inventory alone, which sees no capture state, would not refuse it.

A view is keyed, as `cells` are, on the `body_label` and whether the
capture is cut (`unknown` folds into complete): a cut capture is read as
its complete lines, so the same bytes cut and complete are two views. A
document has a view under a reader only where that reader's cells are
evaluated for it. Where they read `not_evaluated` (a cut short of
Google's window, a stored 206) it has no view, no row and no rules
comparison: only the rules count, `n_rule_changes`, is `NA`. The merged
`status` follows the other level: with `decisions` requested, the pair
reads what the decisions level gives it (`compared` or `partial`, its
cells compared as any others); under `rules` alone, `not_compared`. Every
reader with an inventory declines a view this way. bing does so for every
fetched response, its status policy never using the rules (a documentation
gap, or `allow_all` past ten redirects), so only a body supplied without an `http_status` has a Bing view, and for a body its
parser refuses at a parse limit; yandex for a fetched 200 over 512000 bytes
and for a fetched 203 or 206 of any size. The waiting reader, rfc9309, keeps its placeholder
view on every labeled document, even one its own cells decline (decision
(d)); a placeholder never counts as a comparison. `returning` walks a declined document as its own
state, `declined`, as the decisions level walks its `not_evaluated` cells
(`"uncertain"` through a cut, a different version through a complete
one). An `ok` 2xx fetch that stored no body has no view and stays in the
walk as a version of unknown bytes, as the decisions level keeps its
incomplete status cell (decision (c)); any other `ok` document without a
labeled body (a non-2xx status) has no view and is passed over by
`returning`, as `body_returning` passes it.

The change tables below have one set of rows per (pair, reader pair)
whose two sides each have a view and read an inventory, and lead with
`pair_id`, `from_document_id`, `to_document_id`, `from_reader`,
`to_reader`, `from_reader_view` and `to_reader_view`. Under bing there is one
set per Bing reading (#96): bing against bing compares each reading with the
same one, bing against another reader each reading with that reader, and
`n_rule_changes` is their sum, so a rule that two readings share and a file
drops counts once for each. Each side is a set: a duplicated line, or reordering within
unchanged membership, is no change.

**`group_changes`**: units, the groups of one `group_key` taken together
(Google reads every group naming a token as one): `change` (`added`,
`removed`, or `agents_changed` when the unit's raw agent multiset
differs), `group_key`, both sides' raw agents and lines, and `returning`
as for rules, on the unit's `group_key`.

**`rule_changes`**: per (pair, reader pair): `change` (`added`, `removed`,
`moved`: a removed and an added `rule_id` sharing a `rule_key`, paired one
to one in `group_key` order, `agents_changed`: a `rule_id` on both sides
whose unit's raw agent multiset changed), `rule_key`, `from_rule_id` and
`to_rule_id`, `type`, `value_raw`, both sides' `group_key` and lines, and
`returning` (character, the walk of `body_returning` over the `rule_id`'s
presence in each version under the `to` reader, its agents playing no
part: `"TRUE"` when it was present in an earlier `complete` version of
the same set and scope and not present (absent or declined) in the
`complete` version just before
this `complete` one, decided before `"uncertain"`; else `"uncertain"`
through a version that is not `complete`; `"FALSE"` otherwise and on a
`removed` row). Pure reordering within unchanged group membership is no change. Across
reader views, rules are matched on `rule_key` and `group_key` as each view
computes them; a pair of views whose agent-key normalizations differ
reports `group_key` differences as `moved`, which is the reader
disagreement this table exists to show.

**`other_lines`** (level `rules`): the non-access lines per body and reader
view, kept apart from access rules, shaped as `rules` (`body_label`,
`capture_state`, `reader_view`, `status`, and placeholder rows alike):
the inventory's `type`, its `name_raw` and `value_raw` bytes, and `line`.
The types are each view's own: `sitemap` and `unknown` in Google's and
claude's; also `crawl_delay` and `user_agent` (an empty-valued line, which
starts no group) in Bing's; `sitemap`, `clean_param`, `host` and
`crawl_delay` in Yandex's, whose core lists no unknown line. The names are
the exact bytes, except in Yandex's view, where the core keeps the type and
not the bytes, so `name_raw` holds the directive's usual spelling
(`Clean-param`). The comparator classifies no name itself: naming a type a
view does not know would be its own semantics (principle 2).

**`other_line_changes`** (level `rules`): per (pair, reader pair), `added`
or `removed` on the exact (type, name, value), where Yandex's name is the
usual spelling (above), so a change in name case alone gives no row under
yandex; order-independent, with
`type`, `name_raw`, `value_raw` and both sides' lines; no `returning`.

**`probes`**: `probe_id`, `url`, `origin` (`given` or `derived`),
`source_document_id`, `source_line` and `source_reader_view` (a derived
probe's first source in its component, in document order then line; `NA`
for a caller probe), `component` (the connected component of pairs a
derived probe was derived for and is compared on, numbered from 1 in the
order of each component's first document; `NA` for a caller probe, which
applies to every pair), and the attributes `max_probes` and `dropped`.
`dropped` is an integer vector, one element per component in `component`
order (length 0 when nothing is paired), each the count of the derived
probes that component's cap removed, all 0 under `derive_probes = FALSE`
(decision (a)); use `sum()` for the call's total. It is returned with the `decisions` or the
`rules` level, so with `rules` alone too.

## 6. Probes

When `derive_probes = TRUE`, the probes are derived per connected
component of the pair plan (documents linked by any pair; decision (a) of
2026-12-05): from the `value_raw` of every rule in the Google view (google,
chatgpt, claude, gemini) and in claude's decoded view of a body that is not
valid UTF-8 (`source_reader_view` `claude`, its values the decoded bytes),
never in Bing's or Yandex's view (so a call whose readers are all among
bing, yandex and rfc9309 derives none and needs caller probes), of the
component's documents on BOTH sides of its pairs, and applied identically
to every document of that component and every reader compared; `cells`,
`document_cells` and `decision_changes` never carry it for another
component's documents. The one exception is the decision walk
(`decision_changes$returning`): a change row's walk reads every version
of the `to` document's set and scope up to it by probe URL, evaluating
the probe on any version `cells` holds no cell for, so a version in no
pair is read from its bytes and a URL derived in another component of
the set is reused.
Cost (accepted 2026-12-05, same three-way agreement): default pairs keep
one component per set, so the work stays linear. Explicit pairs that make
many components inside one set make every derived probe a change row whose
walk reads every earlier version, about n^2 x probes evaluations (one set
of disjoint pairs: 10/20/40 documents took 1.5/4.6/18.4 s on the build
machine). ROBO-uswkqmkk caches the evaluator's per-URL preprocessing, which
cuts the constant, not the order.
A value that
moved sits on both sides, so its old and new locations are both covered
with no extra step. Caller probes are always kept and never count against
the cap: `max_probes` caps the derived probes only. The derived list is
deterministic and the cap and drop count are recorded (`probes`). Equal
cells on these probes are never a claim of equivalence (2026-11-27
refinement). A probe's source is its first in document order, a
document's Google view before its decoded claude view, then line. The
recipe, per rule value (amendment of 2026-12-05; a claude view refused for
its size adds none; a document in no pair derives none):

- **Base.** The value without one trailing `$`, then without its run of
  trailing `*`; a leading `/` added when it has none. A value written with
  a leading `//` also gives its single-slash form; `/P` does not give
  `//P`. Every inner `*` is read once as `""` and once as `x` (all at once,
  two variants, so a value of many `*` derives no combinatorial list).
- **Forms.** The base itself, its query kept as written; then, on its path
  part (before the first `?`) without one trailing `/` (S): `S`, `S/`, the
  child `S/x`, the sibling prefix `Sx`, and the queries `S?q` and `S/?q`.
  Only forms starting with `/` are probes; an empty value derives none.
- **Spellings.** A form holding bytes outside printable ASCII, space
  included, is spelled as written and with those bytes as uppercase
  `%XX`; a form whose bytes are not valid UTF-8, or hold an ASCII control
  (DEL included), is spelled escaped only, since a probe is a character
  string (`cd_probe_spellings()`).
- **Cap.** A derived probe equal to a caller probe's path and query
  (scheme, authority and fragment dropped) is not added; the rest of each
  component are made unique, sorted bytewise and cut at `max_probes`, one
  cap per component, so the total grows up to components × `max_probes`
  and a call of many `comparison_set`s starves none of them. The same URL
  derived in two components is a probe of each. `max_probes = 0` derives
  none and counts them all as dropped, per component.

## 7. What each reader can supply, and what it waits on

| Reader | bytes | decisions | selected group | rules and groups | other lines | diagnostics |
|---|---|---|---|---|---|---|
| google, chatgpt, claude, gemini | yes | yes, any token; raw matched value: the comparator joins `matched_line` to the inventory's `value_raw` (section 5) | `available`: the evaluator's group category (own, parent, `*`), its lines joined from the inventory's group `lines` | Google's parser view (`parse_inventory_v1()`, R/parse-inventory-v1.R, over `validation_groups()`), cut at Google's window, empty for claude over its refusal limit, claude's own view of the decoded bytes on a body that is not valid UTF-8, with raw bytes beside the canonical value: ROBO-itlyjgav, done | Google view: ROBO-itlyjgav, done | the parser's line facts in the inventory; comparison reserved |
| bing | yes | `available` since U4 (ROBO-bqfdoimn, 2026-12-07): `bingbot` and `adidxbot` as recorded, any other in-grammar token by the generic mode (`project_behavior`); `bingbot`, `adidxbot` only before it | `available` since ROBO-clmquwuo (2026-12-07): the groups `EvaluateToken` selected, their lines joined from Bing's inventory | Bing's own view (`Policy::inventory()`, BING-wkcgovqr, bound by ROBO-clmquwuo, done), one view per reading `tokens` need (#96), within the 512,000-byte window for Bing (#238), grouped by Bing's rules (section 5) | Bing view: ROBO-clmquwuo, done | the core's `DiagnosticCode` facts in the inventory; comparison reserved |
| yandex | yes | `available` since U4 (2026-12-07): `YandexBot`, `Yandex`, `YandexAdditionalBot` as recorded, any other in-grammar token by the generic mode; those three only before it | `available` since ROBO-yvcpayax (2026-12-11): the groups `EvaluateToken` selected, their lines joined from Yandex's inventory | Yandex's own view (`Policy::parsed()`, YDX-erlregdy, bound by ROBO-yvcpayax, done), over the whole body, grouped by Yandex's rules (section 5) | Yandex view: ROBO-yvcpayax, done | the core's `DiagnosticCode` facts in the inventory; comparison reserved |
| rfc9309 | yes | the rfc9309 matcher (ROBO-tcgppljp, done): `available` where it is registered, else `not_available: reserved` | `not_available: reserved` | `not_available: reserved` | `not_available: reserved` | reserved |

Every rfc9309 column but `decisions` reads `not_available: reserved`, in
the `readers` table, in `cells` and in the parse inventory's placeholder
rows: the matcher's stage-2 groups could back a view, but no open ticket
asks for one (amendment of 2026-12-05).

The vendored Bing and Yandex cores expose `Parse`, `Evaluate`, sitemaps and
crawl-delays or clean-params (src/vendor/robotstxtbing/include/robotstxtbing/policy.h:24-30,
src/vendor/robotstxtyandex/include/robotstxtyandex/policy.h:24-33) and parse
diagnostics (`ParseResult`), but no group or rule inventory. The generic
token mode and the selected group (`EvaluateToken`, `SelectedGroup`) are on
both siblings' main, unreleased (ROBO-bqfdoimn, comment of 2026-11-29).
Amended 2026-12-07: both shipped in the vendored cores (ROBO-jtsmzesl), and
U4 binds `EvaluateToken` (ROBO-bqfdoimn); the adapters report its tier as
`group_token`, not its `SelectedGroup` lines. Amended again 2026-12-07
(ROBO-clmquwuo): robotstxtbing 0.2.0 ships the group and rule inventory
(`Policy::inventory()`, `inventory.h`), now bound, so Bing's rules, groups,
other lines and selected group's lines are filled; the evaluation batch
(`robotstxtr_bing_eval_batch_()`) is unchanged, and a separate routine
reads the inventory and each token's selected groups. Amended 2026-12-13
(ROBO-tteivedo, robotstxtbing 0.3.0): that routine reads one body for one
crawler's reading, so the comparator calls it once per reading its tokens
need; the document-level rows were Bingbot's until 2026-12-24 (#96). Amended
2026-12-12:
robotstxtyandex 0.4.0 ships its inventory too (`Policy::parsed()`,
`parsed_policy.h`), bound the same way on 2026-12-11 (ROBO-yvcpayax).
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
needs: `value_raw`, `rule_key` and `rule_id` in `rules`; `capture_state`
on both sides; `rule_changes` with removed and added rules of one
`group_key` in the same pair, which the study relates with `ei_relate()` (:578); and witness URLs
in both spellings evaluated with `url_normalization = "none"`. The study's
"spelling migration" is its bounded category, not equivalence.

## 9. Delivery

Each unit is its own MR, gated as usual:

1. **Spec**: this file and the PRD amendment (design/PRD.md §3).
2. **Documents, bytes, capabilities**: the call, input checks, local and
   URL rows, `documents` with `body_returning`, `readers` with every
   capability column, `pairs` with `bytes_equal` and `lexical_kinds`, body
   labels by distinct-body
   grouping (`matcher_body_groups_v1()`, R/matcher-batch-v1.R:46), not the
   pairwise scan in `compare_body_match()` (R/robots_compare_fetches.R:359).
3. **Decisions across readers**: `pair_readers`, `cells`,
   `document_cells`, `decision_changes`, caller probes,
   `url_normalization`. One `evaluate_rows_v1()` batch per reader
   over all distinct evaluation keys (R/engine-contract-v1.R:3069), never a loop of
   `robots_evaluate_text_v1()`.
4. **Rules and derived probes**: `rules`, `group_changes`,
   `rule_changes`, `other_lines`, `probes` derivation. Raw bytes come
   from the parse inventory's Google view (ROBO-itlyjgav, section 5); bing
   and yandex followed with their cores' own inventories (ROBO-clmquwuo,
   ROBO-yvcpayax). Delivered in two MRs:
   4a, the rules level, the derived probes and the two inventory joins,
   still internal; 4b, the amendment of 2026-12-05 and the export, with no
   behavior change.
5. **Diagnostics** (reserved): specified in its own amendment when a
   consumer asks.

## 10. Acceptance criteria

- A local-only call makes no network request; a remote input never exceeds
  `max_requests`.
- Each level has synthetic fixtures; a synthetic many-document manifest
  runs with one failing row reported and the rest compared.
- Moving a rule to another group is one `moved` row in `rule_changes`, not
  an added and a removed row; pure reordering within unchanged membership
  is no change.
- Two `body` rows with identical bytes share a `body_label`; a local
  A→B→A reports `body_returning = TRUE`, and `uncertain` when the first A
  is a `file` row without `capture_state`.
- A default allowance and a matched Allow on the same probe are a
  `reason` change in `decision_changes`.
- Caller probes survive a `max_probes` smaller than the derived list.
- On a body longer than 512000 bytes, a rule past the limit is absent from
  google's reader view.
- `matched_rule_value_raw` and `selected_group_lines` under google,
  chatgpt and claude are joined from the parse inventory (section 5,
  ruling of 2026-12-04): the matched rule's `value_raw` as written, and
  the lines of the selected groups.
- The U+2028 control from the ticket: `User-agent: *<U+2028>\nDisallow:
  /private/<U+2028>\n` against the same text without U+2028 is reported as
  different under google.
- The 2026-11-27 cases: the slash-boundary set for Allow and Disallow, the
  relocation `/blocked/` to `/prefix/blocked/`, whole-body A→B→A and
  A→B→C→A, and a single rule reverting while other lines change, each with
  its expected `body_returning`, `group_changes`, `rule_changes`,
  `decision_changes` and their `returning` columns.
- A reader that cannot supply a column yields `not_available` with its
  ticket, never Google's value: a fixture where Yandex groups differently
  from Google shows it (a comment line between two User-agent lines).
- `value_raw` keeps `/café` and `/caf%C3%A9` distinct; `value_matched`
  under google shows them equal.
- Equal results are worded "no difference found on these probes".
- `.fleet-ci/gate auto` passes for each MR.
