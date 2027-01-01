# robots_compare_documents(): compare robots.txt documents the caller holds
# or names (ROBO-wkxsizby, design/document-comparison.md). This file holds
# the spec's delivery units 2 to 4 (section 9): the full call, its input
# checks, local and URL rows, the `documents`, `readers` and `pairs` tables,
# body labels by distinct-body grouping and the byte-level `lexical_kinds`
# (unit 2); the `decisions` level, with `pair_readers`, `cells`,
# `document_cells`, `decision_changes` and the caller's `probes` (unit 3);
# and the `rules` level, with `rules`, `group_changes`, `rule_changes`,
# `other_lines`, `other_line_changes`, derived probes and the
# parse-inventory joins (unit 4). `diagnostics` stays reserved; asking for
# it aborts with `robotstxtr_level_not_built`, so a requested table is never
# dropped silently.
#
# The levels build on the intake helpers below (cd_intake(), cd_scopes(),
# cd_body_labels(), cd_pair_plan()); keep them separate from the tables.

#' Compare robots.txt documents byte for byte and across readers
#'
#' Compares robots.txt documents you hold (versions over time, `http` and
#' `https` scopes, a stored copy and what a URL serves now, a variant you
#' built) and says where they differ, and under which reader: by bytes, by
#' the decisions each reader makes on a set of probe URLs, and by the rules
#' each reader's parser reads. The output is sparse: it lists changes, not
#' matrices, and each evaluation key (see Value) is read once per reader, in
#' one batch per reader. Equal results
#' mean no difference found on these probes, never that two documents are
#' equivalent. The full specification is `design/document-comparison.md` in
#' the source repository, <https://gitlab.com/bart-turczynski/robotstxtr>.
#'
#' Readers are this package's backends, not the live engines: the `readers`
#' table's `fidelity_note` names each one's known gaps, and a column a
#' reader cannot supply reads `"not_available: <reason>"`, never
#' another reader's value. Today every `rfc9309` column but its decisions
#' reads `"not_available: reserved"`.
#'
#' Row faults never abort: a file that cannot be read is `read_error`; a
#' `url` that does not parse, a `fetch_user_agent` that is not a valid HTTP
#' field value, an `http_status` outside 100-599, a `capture_state` outside
#' its three values or a malformed scope is `input_invalid`; a `url` row is
#' `not_requested` in an offline call, `fetch_failed` or `budget_exhausted`
#' otherwise.
#'
#' A row whose `http_status` is not 2xx is a policy outcome, not a body: it
#' stays `ok` and keeps its `body`, but has no `body_label`, and every pair
#' touching it reads `bytes_equal = NA`.
#'
#' @param documents A data frame with one row per document: `document_id`
#'   (unique, no `NA`) and exactly one source of `file` (a path), `body` (a
#'   list column of raw vectors), `text` (character) or `url` (fetched
#'   through [robots_compare_fetches()] only when `max_requests > 0`).
#'   Optional: `comparison_set` (documents are paired only within a set,
#'   unless `pairs` says otherwise),
#'   `order` (numeric or `POSIXct`, the version order within a set and
#'   scope), `observed_at`, `scheme`, `host`, `port` (the scope),
#'   `capture_state` (`complete`, `truncated`, `unknown`; a `file` row
#'   without it is `unknown`, a `body` or `text` row `complete`),
#'   `http_status` (for a stored capture), `fetch_user_agent` and `label`.
#'   Any other column is an error. On a `url` row the scope comes from the
#'   URL, `capture_state` from the fetch's `body_truncated` and `http_status`
#'   from the response, so those columns are not read there;
#'   `fetch_user_agent` is read on `url` rows only.
#' @param tokens A non-empty character vector of RFC 9309 product tokens
#'   (section 2.2.1: ASCII letters, `_` and `-`), the robots.txt
#'   `User-agent:` group token each reader evaluates, not the HTTP
#'   `User-Agent` string.
#' @param readers Distinct reader ids among `"google"`, `"bing"`,
#'   `"yandex"`, `"rfc9309"`, `"chatgpt"`, `"claude"` and `"gemini"`;
#'   `chatgpt`, `claude` and `gemini` run on the Google backend under their
#'   own URL steps and body limits (`gemini`: none, and Google's window).
#' @param urls `NULL` or a character vector of caller probes: absolute
#'   `http://` or `https://` URLs, or paths starting with `/`. A path is
#'   joined to each document's scope in `document_cells`. Caller probes are
#'   never capped.
#' @param pairs `NULL` or a data frame of `from_document_id` and
#'   `to_document_id`, with optional `from_reader` and `to_reader` (requested
#'   readers or `NA`). `NULL` pairs each document with the next by `order`
#'   within its comparison set and scope, under each reader against itself;
#'   a missing or tied `order` there aborts. Pairs you give may also cross
#'   sets and scopes. Use plain id columns with one value per row, never
#'   lists or matrices. Match `document_id` exactly, numbers with numbers
#'   (integer or double) and text with text. Factors and dates count as text.
#'   For `integer64` ids, load `bit64` and use `integer64` in all three columns.
#' @param derive_probes A single `TRUE` or `FALSE`: derive probes from every
#'   rule value in the Google views, and in `claude`'s decoded views, on
#'   either side of any pair (see Value). None comes from the `bing` or
#'   `yandex` views, so a call with no reader beside `bing`, `yandex` and
#'   `rfc9309` derives none: give `urls`.
#'   `TRUE` needs `"rules"` in `levels`.
#' @param max_probes A single whole number from 0 to `.Machine$integer.max`:
#'   the cap on derived probes, applied to each connected component of
#'   pairs.
#' @param url_normalization `NULL`, each reader's own default (`"rfc3986"`
#'   for `google`, `bing`, `yandex` and `rfc9309`; their own URL steps for
#'   `chatgpt` and `claude`, and none, the URL as given, for `gemini`), or
#'   one URL normalization the evaluator accepts, passed to every reader.
#'   `"none"` evaluates the probe bytes as given. A non-`NULL` value with
#'   `chatgpt`, `claude` or `gemini` among `readers` aborts.
#' @param levels The tables to compute, among `"bytes"` (always on),
#'   `"decisions"`, `"rules"` and `"diagnostics"` (reserved: asking for it
#'   aborts with class `robotstxtr_level_not_built`).
#' @param max_requests The request budget for `url` rows: `0`, the default,
#'   makes no network request, and `url` rows read `not_requested`; any
#'   other single whole number up to `.Machine$integer.max` is passed to
#'   [robots_compare_fetches()] as its budget.
#' @param timeout,max_bytes,safety_level,fetch_allow_ranges Fetch controls
#'   for `url` rows, validated as [robots_fetch()] validates them and passed
#'   to [robots_compare_fetches()] when `max_requests > 0`. The
#'   `fetch_user_agent` column is the only header you can set: no other header,
#'   cookie or login is taken or sent. For a site behind a login, read its
#'   `robots.txt` yourself and give it as a `file`, `body` or `text` row.
#' @param redirect_limit,connect_timeout The redirect limit and connect
#'   timeout for `url` rows, as [robots_fetch()] takes them. A reader's
#'   decision still stops at the redirects its engine follows. A chain that a
#'   higher limit follows into a failed fetch (a timeout, a refused address)
#'   is `fetch_failed` and has no cells, where the default limit would have
#'   given it the decision of a chain over the limit.
#'
#' @return A list of class `robotstxtr_document_comparison`. Every table is
#'   long and sparse (changes, not matrices); "list column" marks a column
#'   of vectors. Equal results mean no difference found on these probes,
#'   never equivalence.
#'
#'   Always returned:
#'
#'   * `documents`, one row per input row: `document_id`; the input's
#'     `file`, `url`, `comparison_set`, `order`, `observed_at`, `scheme`,
#'     `host`, `port`, `fetch_user_agent` and `label` where given;
#'     `source_kind` (`file`, `body`, `text`, `url`); `document_status`
#'     (`ok`, `read_error`, `not_requested`, `fetch_failed`,
#'     `budget_exhausted`, `input_invalid`); `http_status` and
#'     `capture_state` (`NA` where the given value was rejected);
#'     `body_size`; `body_label` (equal labels mean identical bytes,
#'     whatever the `capture_state`); `body_returning` (below); `body` (raw,
#'     list column); and the fetch columns of [robots_compare_fetches()],
#'     filled on fetched `url` rows: `robots_url`, `http_user_agent`,
#'     `fetched_at`, `fetch_outcome`, `effective_url`, `redirect_count`,
#'     `terminal_redirect_reason`, `safety_block_reason`,
#'     `transport_error_kind`, `error_message`, `body_truncated`,
#'     `observed_bytes`, `content_type`, `content_flag`, `content_encoding`,
#'     `cache_control`, `age`, `date`, `expires`, `etag`, `last_modified`,
#'     `vary` and `redirect_hops`.
#'   * `readers`, one row per reader: `reader`, `backend`, `revision`,
#'     `availability`, the capabilities `decisions`, `selected_group`,
#'     `rules`, `groups`, `other_lines` and `diagnostics` (each
#'     `"available"`, `"limited"` or `"not_available: <reason>"`), `note`
#'     (why a capability is limited) and `fidelity_note` (known gaps
#'     against the live engine).
#'   * `pairs`, one row per document pair: `pair_id`, `from_document_id`,
#'     `to_document_id`, `bytes_equal` (`NA` unless both sides have a label
#'     and are `complete`) and `lexical_kinds` (list column of `bom`,
#'     `line_endings`, `blank_lines`, `whitespace`, `comments`, `content`;
#'     empty for identical bytes, `NA` where `bytes_equal` is). A kind
#'     labels the byte edit only, never its meaning: a difference on lines
#'     otherwise equal, `content` what still differs once BOM, line ends,
#'     blank lines, whitespace and comments are set aside.
#'
#'   With the `decisions` level, or the `rules` level, or both:
#'
#'   * `pair_readers`, one row per (pair, `from_reader`, `to_reader`):
#'     `pair_id`, `from_reader`, `to_reader`, `n_decision_changes`,
#'     `n_rule_changes` and `status` (below).
#'   * `probes`: `probe_id`, `url`, `origin` (`"given"` or `"derived"`),
#'     `source_document_id`, `source_line` and `source_reader_view` (a
#'     derived probe's first source in its component, in document order
#'     then line; `NA` for a caller probe) and `component` (the connected
#'     component of pairs a derived probe was derived for and is compared
#'     on, numbered from 1 in the order of each component's first
#'     document; `NA` for a caller probe, which applies to every pair),
#'     with the attributes `max_probes` and `dropped`: an integer vector,
#'     one element per component in `component` order (length 0 when
#'     nothing is paired), each the count of derived probes that
#'     component's cap removed, all 0 under `derive_probes = FALSE`. Use
#'     `sum()` for the call's total.
#'
#'   With the `decisions` level:
#'
#'   * `cells`, one row per (evaluation key, reader, token, probe): the key
#'     columns `body_label`, `capture_state`, `http_status`,
#'     `termination_reason`, `terminal_redirect_reason` and
#'     `redirects_past_five` (below), then `reader`, `token`, `probe_id`,
#'     `url_decision`, `reason`, `matcher_status` (the decision source the
#'     evaluator reports), `matched_line`, `matched_rule_type`,
#'     `matched_rule_value_raw` and `selected_group_lines` (list columns),
#'     `group_token`, `reader_status`, `group_selection`,
#'     `group_selection_provenance`, `group_selection_source`, `group_note`,
#'     `rfc9309_basis` and
#'     `rfc9309_basis_points`.
#'   * `document_cells`, joining each document to its cells: `document_id`,
#'     the six key columns, `probe_id`, `url` (a path probe joined to the
#'     document's scope; an absolute probe as written) and `scope_assumed`
#'     (`TRUE` where the document has no scope and `https://scope.invalid`
#'     stands in).
#'   * `decision_changes`, one row per (pair, reader pair, token, probe)
#'     whose decision, decision source (`reason` or `matcher_status`),
#'     deciding line or selected group (`group_token`, where both readers
#'     report one) differs: `pair_id`, `from_document_id`,
#'     `to_document_id`, `from_reader`, `to_reader`, `token`, `probe_id`,
#'     `change` (list column of `decision`, `reason`, `deciding_line`,
#'     `selected_group`), `returning`, and `from_` and `to_` columns for
#'     `body_label`, `capture_state`, `http_status`, `termination_reason`,
#'     `terminal_redirect_reason`, `redirects_past_five`, `url_decision`,
#'     `reason`,
#'     `matcher_status`, `matched_line`, `matched_rule_type`, `group_token`
#'     and `reader_status`.
#'
#'   With the `rules` level:
#'
#'   * `rules`, one row per (`body_label`, `capture_state`, reader view,
#'     rule): `body_label`, `capture_state` (the document's own, so a
#'     `file` row reads `unknown`), `reader_view`, `status`, `group_id`,
#'     `group_agents`, `group_key`, `type`, `value_raw` (the bytes as
#'     written; in `claude`'s decoded view, as decoded, with each invalid
#'     UTF-8 sequence as `EF BF BD`), `value_matched` (the reader's
#'     canonical value), `line`,
#'     and two report-local keys: `rule_key`, equal for the same (`type`,
#'     `value_raw`) in any reader view, and `rule_id`, equal for the same
#'     (`rule_key`, `group_key`).
#'   * `group_changes`: `pair_id`, `from_document_id`, `to_document_id`,
#'     `from_reader`, `to_reader`, `from_reader_view`, `to_reader_view`
#'     (the `reader_view` each side is read under), `change` (`added`,
#'     `removed` or `agents_changed`), `group_key`, `from_group_agents`,
#'     `to_group_agents`, `from_lines`, `to_lines` and `returning`. A unit
#'     is the groups of one `group_key` taken together.
#'   * `rule_changes`: `pair_id`, `from_document_id`, `to_document_id`,
#'     `from_reader`, `to_reader`, `from_reader_view`, `to_reader_view`,
#'     `change` (`added`, `removed`, `moved`
#'     when a removed and an added `rule_id` share a `rule_key`, paired one
#'     to one in `group_key` order, or `agents_changed` when a `rule_id` on
#'     both sides sits in a unit whose raw agents differ), `rule_key`,
#'     `from_rule_id`, `to_rule_id`, `type`, `value_raw`,
#'     `from_group_key`, `to_group_key`, `from_lines`, `to_lines` and
#'     `returning`.
#'   * `other_lines`, the non-access lines, shaped as `rules`:
#'     `body_label`, `capture_state`, `reader_view`, `status`, `type`
#'     (`sitemap` or `unknown`; in Bing's view also `crawl_delay`, and
#'     `user_agent` for an empty-valued line, which starts no group; in
#'     Yandex's view `sitemap`, `clean_param`, `host` and `crawl_delay`),
#'     `name_raw` (the bytes as written; in Yandex's view the directive's
#'     usual spelling, such as `Clean-param`), `value_raw` and `line`.
#'   * `other_line_changes`: `pair_id`, `from_document_id`,
#'     `to_document_id`, `from_reader`, `to_reader`, `from_reader_view`,
#'     `to_reader_view`, `change` (`added` or
#'     `removed` on the exact type, name and value, so a change in a name's
#'     letter case alone gives no row under `yandex`), `type`, `name_raw`,
#'     `value_raw`, `from_lines` and `to_lines`; no `returning`.
#'
#'   The list's attributes record the call: `levels`, `max_requests`,
#'   `requests_made`, `redirect_limit` and `connect_timeout` (the limits
#'   `url` rows are fetched with) and `package_version`.
#'
#'   **Evaluation keys.** The same bytes evaluate differently under another
#'   status or cut (a google cut under 512,000 bytes is
#'   `incomplete_evidence`, a Yandex 200 over 512,000 bytes `allow_all`
#'   where the supplied bytes read their rules), so `cells` are keyed on
#'   (`body_label`, `capture_state`, `http_status`, `termination_reason`,
#'   `terminal_redirect_reason`, `redirects_past_five`) and each key is
#'   evaluated once per reader, in one `evaluate_rows_v1()` batch per reader:
#'   `capture_state` `"truncated"` or `"complete"` (`unknown` is evaluated as
#'   complete), `http_status` the final status evaluated (`NA` for supplied
#'   bytes), `termination_reason` `"ceiling"` for a `url` row's body cut or
#'   refused at `max_bytes`, `NA` for a stored cut, `"none"` otherwise, and
#'   `terminal_redirect_reason` a `url` row's own (`over_budget`, `loop`,
#'   `no_location` or `"none"`), `no_location` for a stored 3xx, `"none"`
#'   otherwise, and `redirects_past_five` how many redirects past five a
#'   `url` row's chain met, `0` otherwise: a `redirect_limit` above five can
#'   reach a file that Google may never read: it follows at least five. A
#'   document with an `http_status` but no body label (not
#'   2xx, a fetch that stored no body, or a `url` row whose fetch ended in
#'   a redirect error, under its last hop's status) is keyed
#'   `status_<code>` in `body_label`, with `capture_state` `NA`. A document
#'   that is not `ok` has no cells. A path probe is evaluated under the
#'   placeholder origin `https://scope.invalid`, since no URL step reads
#'   the origin; an absolute probe as given.
#'
#'   A document is evaluated as the live engine decides the same bytes,
#'   status and cut. A `body`, `text` or `file` row with no `http_status`
#'   that is not `truncated` is supplied bytes, read by its rules as
#'   [robots_evaluate_text_v1()] reads them. A row with an `http_status` (a
#'   stored capture) or a `url` row is a fetched response, so the reader's
#'   status policy and its size branches decide it: Yandex ignores a file
#'   over 512,000 bytes, a 206 reads the partial-response policy, a stored
#'   3xx (not followed) is a redirect without a usable target. A
#'   `truncated` row without an `http_status` is a cut capture, evaluated
#'   as a 200.
#'
#'   **Cell columns.** `reader_status` is `"available"` where the reader
#'   decided the cell, `"not_available: <reason>"` where it cannot (an
#'   unregistered matcher) and `"not_evaluated"` where the evidence left it
#'   undecided (`reason` says why). `bing` and `yandex` decide every token
#'   in RFC 9309's identifier grammar: their recorded profile tokens as
#'   observed, any other by a generic mode, labeled
#'   `project_behavior` in `group_selection_provenance`.
#'   `matched_rule_value_raw` holds the matched rule's bytes as the
#'   `bing`, `yandex` and `rfc9309` matchers return them; for `google`,
#'   `chatgpt`, `claude` and `gemini` the `value_raw` of the parse
#'   inventory's rule on the cell's `matched_line` in the reader's view, never
#'   `matched_rule_value`; `NULL` without a matched rule. An index Allow
#'   that decides its folder keeps the value of the page on both Google
#'   and Bing. For example, `/index.html` can decide `/`.
#'   `selected_group_lines` holds, for the google readers, the lines of
#'   every inventory group whose `group_key` holds the ASCII-lowercased
#'   `group_token` (own, parent or `*`), merged in line order, empty
#'   without a group (a status cell, a `claude` cell refused for its size);
#'   for `bing` and `yandex`, the lines of every group of their parse
#'   inventories that the matcher's selection used for the token (as the
#'   matcher reports it, never derived again from `group_key`),
#'   merged in line order, empty without a group; and
#'   `"not_available: reserved"` for `rfc9309`. A cell either
#'   side cannot supply is never compared, and never filled from the other
#'   side.
#'
#'   **Reader views.** A view is keyed, as `cells` are, on the `body_label`
#'   and whether the capture is cut (`unknown` folds into `complete`): a
#'   cut capture is read as its complete lines, so the same bytes cut and
#'   complete are two views. The google readers read the parse inventory's
#'   Google view, taken once per view key with Google's 512,000-byte window
#'   applied; the `claude` view is refused, with no rule, where the evaluator
#'   refuses the host for the document's evidence. On a body that is not
#'   valid UTF-8, `claude` reads a view of its own (`reader_view`
#'   `"claude"`): Google's view of the body after each invalid sequence
#'   becomes U+FFFD, as Claude-User read it (see [robots_evaluate_text_v1()]),
#'   so its `value_raw` and `matched_rule_value_raw` hold the replacement
#'   bytes, and a derived probe from it has `source_reader_view`
#'   `"claude"`. A google reader has a
#'   view of a document only where its cells are evaluated: where they read
#'   `"not_evaluated"` (a cut short of the window, a stored 206) the
#'   document is declined, with no row and no rules comparison. The `bing`
#'   reader reads its matcher's own parse inventory, over the complete lines of
#'   the first 512,000 bytes and grouped by Bing's rules, not Google's: a rule
#'   outside any group is listed with `group_id` and `group_key` `NA`,
#'   and `value_matched` is the value with
#'   each `%HH`'s hex digits upper-cased (`NA` on a rule the matcher never
#'   tries). Bing's readings differ by crawler: Bingbot and AdIdxBot obey
#'   some misspelled field names, such as `Disalow`, and some lines with no
#'   colon. Only Bingbot reads `AllowAITraining` as `Allow` and can end a
#'   `*` group at a bare `User-agent:` after a rule with a value. Other tokens
#'   use the ordinary names. Each reading `tokens` needs is a view
#'   of its own, with its rows in every table: `reader_view` `"bing"` for
#'   `bingbot`, `"bing_adidxbot"` for `adidxbot` and `"bing_other"` for any
#'   other token. A cell's decision, `matched_line` and
#'   `selected_group_lines` come from its own token's. Two documents
#'   read by `bing` are compared reading by reading, never one reading with
#'   another, and `n_rule_changes` counts the rows of all of them; a pair of
#'   `bing` with another reader compares each reading with that reader.
#'   It too has a view only where its cells are evaluated, so every
#'   fetched response, or text given with an `http_status`, is declined (Bing
#'   documents no status policy), as is a body its parser refuses at a parse
#'   limit. The `yandex` reader
#'   reads its matcher's own parse inventory (`reader_view` `"yandex"`),
#'   grouped by Yandex's rules, not Google's, with
#'   `value_matched` holding the exact bytes matched; it too has a view only
#'   where its cells are evaluated, so not for a fetched 203 or 206. A
#'   reader with no inventory (`rfc9309`,
#'   `"not_available: reserved"`) gets one row
#'   per view in `rules` and `other_lines` whose `status` is that string
#'   and whose other columns are `NA`. The change tables have rows only for
#'   a (pair, reader pair) whose two sides each have a view and read an
#'   inventory; each side is a set, so a duplicated line, or reordering
#'   within unchanged membership, is no change.
#'
#'   **`status`.** Over the requested levels: `"not_compared"` when no
#'   requested level actually compared the pair. The decisions level
#'   compares nothing when a side's document is not `ok`, no probe was
#'   evaluated, or no cell was supplied by both sides; the rules level when
#'   a side has no view or a side's reader has no inventory (`rfc9309`
#'   today), whose placeholder views compare nothing. A
#'   missing inventory stops only the rules level: the decisions level can
#'   still compare such a pair, which then reads `"partial"`. Else
#'   `"partial"` when a side's reader has a `not_available` column
#'   (`rfc9309`) or, under the decisions level alone, a compared
#'   cell is `not_available`, else `"compared"`.
#'   `n_decision_changes` is `NA` where the decisions level was not
#'   requested or did not compare the pair, including a pair where no cell
#'   was supplied by both sides (as where a side's matcher is not
#'   registered); 0 is a comparison that found no change.
#'   `n_rule_changes` counts the pair's `rule_changes` rows, `NA` where the
#'   rules level did not compare it (a side with no view, or a reader with
#'   no inventory). A declined document leaves only `n_rule_changes` `NA`:
#'   the status follows the decisions level when it is requested, and is
#'   `"not_compared"` under `rules` alone.
#'
#'   **`returning`.** `body_returning` and every `returning` column are
#'   character, from one walk over the versions of the document's set and
#'   scope in `order`: of its `body_label`; of the `to` side's decision,
#'   reason and deciding line under its reader, token and probe
#'   (`decision_changes`); of the presence of the `to` side's `rule_id` or
#'   unit's `group_key` under its reader (for `bing`, its `to_reader_view`),
#'   agents playing no part (`rule_changes`, `group_changes`). Decided in this
#'   order: `"FALSE"` when the version just before is a `complete` one with the
#'   same value;
#'   `"TRUE"` when this version and the one just before are `complete` and
#'   differ and an earlier `complete` version had the value, whatever lies
#'   between; `"uncertain"` when a version since the first occurrence is
#'   not a `complete` one with the same value (a cut, unknown bytes, a
#'   document that is not `ok`, a 2xx fetch that stored no body); else
#'   `"FALSE"`, as for a value not seen before and on a `removed` row. An
#'   `ok` 2xx fetch that stored no body is a version of unknown bytes in
#'   every walk. Any other `ok` document without a label (a non-2xx status)
#'   is passed over by `body_returning` and the rules walk, while the
#'   decisions walk reads its status cell as a complete version; a declined
#'   document is its own state in the rules walk. The decisions walk reads
#'   each version's cell by (evaluation key, reader, token, probe URL),
#'   evaluating it, for this walk only, where `cells` holds none; so under
#'   explicit `pairs` a stored version in no pair, or in another component,
#'   is read from its bytes, never as unknown.
#'   `NA` without a label, and on every
#'   document of a set and scope of several whose `order` is missing or
#'   tied (only with explicit `pairs`; a warning of class
#'   `robotstxtr_recurrence_unordered` names them).
#'
#'   **Derived probes.** `derive_probes = TRUE` adds, per connected
#'   component of pairs (documents linked by any pair), the probes derived
#'   from the `value_raw` of every rule in each Google view of its documents,
#'   and in each `claude` decoded view (a body that is not valid UTF-8; a
#'   view refused for its size adds none), on either side of a pair, a
#'   document's Google view before its decoded one (a document in no pair
#'   derives none, and
#'   under explicit `pairs` has no derived-probe rows in `document_cells`,
#'   nor in `cells` unless it shares its evaluation key with a paired
#'   document), reported and compared on that component's
#'   documents only (the decisions walk aside, see `returning`): per
#'   value, without one trailing `$` and then its trailing `*`, a leading
#'   `/` added when missing (a `//` value also gives its single-slash form)
#'   and every inner `*` read once as "" and once as "x", the value itself
#'   and, on its path without one trailing `/` (S), `S`, `S/`, `S/x`, `Sx`,
#'   `S?q` and `S/?q`. A form holding non-ASCII bytes or a space is spelled
#'   as written and with them as uppercase `%XX`; one holding bytes that are
#'   not valid UTF-8 or an ASCII control (DEL included) is escaped only. An
#'   empty value derives none. Probes equal to a caller probe's path and
#'   query are dropped, the rest of each component made unique, sorted
#'   bytewise and cut at `max_probes`, one cap per component, so the total
#'   grows up to the number of components times `max_probes`; caller
#'   probes never count against it.
#'   Cost: default pairs give one component per set and stay linear;
#'   explicit pairs that make many components inside one set make each
#'   derived probe walk every earlier version of the set, so the work grows
#'   with the square of the set's size (one set of 40 documents in disjoint
#'   pairs took about 18 s).
#'
#' @examples
#' # Two versions of one file, held as text: no network request is made.
#' # claude strips a trailing `/` from the URL before matching, so it also
#' # sees /private/ change, which google does not.
#' docs <- data.frame(
#'   document_id = c("v1", "v2"),
#'   text = c(
#'     "User-agent: *\nDisallow: /private/\n",
#'     "User-agent: *\nDisallow: /private\n"
#'   ),
#'   order = 1:2
#' )
#' cmp <- robots_compare_documents(
#'   docs,
#'   tokens = "ExampleBot",
#'   readers = c("google", "claude"),
#'   urls = "/private-notes",
#'   max_requests = 0
#' )
#' cmp$pair_readers
#' cmp$rule_changes[, c("change", "to_reader", "to_lines")]
#' changes <- cmp$decision_changes
#' changes[, c("to_reader", "probe_id", "from_url_decision", "to_url_decision")]
#' cmp$probes[, c("probe_id", "url", "origin")]
#'
#' @seealso [robots_compare_fetches()] to compare live responses to chosen
#'   fetch variants, [robots_evaluate_text_v1()] for one reader's decisions
#'   on one document.
#' @export
robots_compare_documents <- function(documents, tokens,
                                     readers = c("google", "bing", "yandex"),
                                     urls = NULL, pairs = NULL,
                                     derive_probes = TRUE, max_probes = 256L,
                                     url_normalization = NULL,
                                     levels = c("bytes", "decisions", "rules"),
                                     max_requests = 0, timeout = 10,
                                     max_bytes = 524288L,
                                     safety_level = "strict",
                                     fetch_allow_ranges = character(),
                                     redirect_limit = 5L,
                                     connect_timeout = NULL) {
  if (missing(documents)) {
    cd_invalid_documents("It is missing.")
  }
  if (missing(tokens)) {
    cd_invalid_tokens()
  }
  tokens <- cd_validate_tokens(tokens)
  readers <- cd_validate_readers(readers)
  urls <- cd_validate_urls(urls)
  derive_probes <- cd_validate_flag(derive_probes, "derive_probes")
  max_probes <- cd_validate_max_probes(max_probes)
  url_normalization <- cd_validate_url_normalization(
    url_normalization, readers
  )
  levels <- cd_validate_levels(levels, derive_probes)
  max_requests <- cd_validate_max_requests(max_requests)
  settings <- checked_fetch_settings(
    timeout = timeout, max_bytes = max_bytes,
    fetch_user_agent = NULL, safety_level = safety_level,
    fetch_allow_ranges = fetch_allow_ranges,
    redirect_limit = redirect_limit, connect_timeout = connect_timeout,
    limits_last = TRUE
  )
  docs <- cd_documents_frame(documents)
  rows <- cd_row_checks(docs)
  plan <- cd_pair_plan(docs, rows, pairs, readers)
  plan$component <- cd_components(docs$n, plan)
  cd_require_built(levels)

  intake <- cd_intake(docs, rows, settings, max_requests)
  labels <- cd_body_labels(intake)
  out <- list(
    documents = cd_documents_table(docs, rows, intake, labels),
    readers = cd_readers_table(readers),
    pairs = cd_pairs_table(docs, plan, intake, labels)
  )
  decisions <- "decisions" %in% levels
  rules <- "rules" %in% levels
  if (decisions || rules) {
    keys <- cd_cell_keys(docs, intake, labels)
    evidence <- cd_evidence(keys, intake)
    probes <- cd_probes_table(urls, max_probes, docs$document_id,
                              max(c(0L, plan$component), na.rm = TRUE))
    # The parse inventory is read only where a table needs it: the rules
    # level (and the probes it derives), or the joined cell columns of the
    # readers with an inventory when there is a probe to evaluate.
    views <- NULL
    if (rules || (nrow(probes) > 0L &&
                    any(readers %in% cd_view_readers))) {
      views <- cd_views(intake, labels, keys, evidence, readers, rules,
                        tokens)
    }
    if (derive_probes) {
      probes <- cd_derive_probes(probes, docs, plan, views)
    }
  }
  if (decisions) {
    out <- c(out, cd_decisions(
      docs, rows, intake, labels, plan, readers, tokens, probes,
      url_normalization, out$readers, keys, evidence, views
    ))
  }
  if (rules) {
    level <- cd_rules_level(docs, rows, intake, plan, views)
    out$pair_readers <- cd_merge_pair_readers(
      out$pair_readers, plan, level$status, level$n_rule_changes
    )
    out <- c(out, level[c("rules", "group_changes", "rule_changes",
                          "other_lines", "other_line_changes")])
    # The probes table is returned whenever probes were derived or given,
    # with or without the decisions level (spec section 5).
    out$probes <- probes
  }
  structure(
    out,
    class = "robotstxtr_document_comparison",
    levels = levels,
    max_requests = max_requests,
    requests_made = intake$requests_made,
    redirect_limit = settings[["redirect_limit"]],
    connect_timeout = settings[["connect_timeout"]],
    package_version = as.character(getNamespaceVersion("robotstxtr"))
  )
}

# --- Vocabulary ---------------------------------------------------------------

cd_levels <- c("bytes", "decisions", "rules", "diagnostics")
cd_built_levels <- c("bytes", "decisions", "rules")
cd_sources <- c("file", "body", "text", "url")
cd_columns <- c(
  "document_id", cd_sources, "comparison_set", "order", "observed_at",
  "scheme", "host", "port", "capture_state", "http_status",
  "fetch_user_agent", "label"
)
cd_capture_states <- c("complete", "truncated", "unknown")

# --- Call-level checks (abort before any work, spec section 2) ---------------

cd_invalid_documents <- function(detail) {
  robots_abort(
    paste(
      "`documents` must be a data frame with a unique `document_id` and",
      "exactly one of `file`, `body`, `text` or `url` per row.", detail
    ),
    "robotstxtr_invalid_documents"
  )
}

cd_invalid_tokens <- function() {
  robots_abort(
    paste(
      "`tokens` must be a non-empty character vector of RFC 9309 product",
      "tokens (section 2.2.1: ASCII letters, `_` and `-` only); `*` names no",
      "crawler. A token is the robots.txt `User-agent:` group token, not the",
      "HTTP `User-Agent` string."
    ),
    "robotstxtr_invalid_tokens"
  )
}

# Every token is screened, whatever the reader: product_token_valid_v1()
# screens only the backends that publish the grammar.
cd_validate_tokens <- function(tokens) {
  if (!is.character(tokens) || length(tokens) == 0L || anyNA(tokens) ||
        !all(product_token_in_grammar_v1(tokens))) {
    cd_invalid_tokens()
  }
  unique(unname(tokens))
}

cd_validate_readers <- function(readers) {
  ids <- engine_readers_ids_v1()
  # An NA is no reader's id, so it is refused as an unknown one.
  if (!is.character(readers) || length(readers) == 0L ||
        !all(readers %in% ids) || anyDuplicated(readers) > 0L) {
    robots_abort(
      sprintf(
        "`readers` must name distinct readers among %s.",
        paste0("\"", ids, "\"", collapse = ", ")
      ),
      "robotstxtr_invalid_reader"
    )
  }
  unname(readers)
}

cd_validate_urls <- function(urls) {
  if (is.null(urls)) {
    return(invisible(NULL))
  }
  if (!is.character(urls) || anyNA(urls) || !all(nzchar(urls)) ||
        !all(cd_is_absolute(urls) | cd_starts_with_slash(urls))) {
    robots_abort(
      paste(
        "`urls` must be `NULL` or a character vector of absolute URLs or",
        "paths starting with `/`, with no `NA` or empty value."
      ),
      "robotstxtr_invalid_urls"
    )
  }
  # One marked "bytes" is read as its bytes, as every URL is (#143).
  bytes_as_utf8_v1(bare_strings(urls))
}

cd_validate_flag <- function(x, name) {
  if (!is_one_flag(x)) {
    robots_abort(
      sprintf("`%s` must be a single `TRUE` or `FALSE`.", name),
      sprintf("robotstxtr_invalid_%s", name)
    )
  }
  x
}

cd_validate_max_probes <- function(max_probes) {
  if (!is_whole_number(max_probes, 0L)) {
    robots_abort(
      paste(
        "`max_probes` must be a single whole number from 0 to",
        "`.Machine$integer.max`."
      ),
      "robotstxtr_invalid_max_probes"
    )
  }
  as.integer(max_probes)
}

# NULL keeps each reader's own default. A value with chatgpt, claude or
# gemini among the readers aborts, as reader_arguments_v1() refuses it for
# them: those readers are never skipped silently.
cd_validate_url_normalization <- function(url_normalization, readers) {
  if (is.null(url_normalization)) {
    return(NULL)
  }
  allowed <- engine_url_normalizations_v1()
  if (!is_one_string(url_normalization) ||
        !url_normalization %in% allowed) {
    robots_abort(
      sprintf(
        "`url_normalization` must be `NULL` or one of %s.",
        paste0("\"", allowed, "\"", collapse = ", ")
      ),
      "robotstxtr_invalid_url_normalization"
    )
  }
  agents <- intersect(readers, agent_preset_ids_v1())
  if (length(agents) > 0L) {
    reader_conflict_v1(
      agents[[1L]], "fixes the URL steps; leave `url_normalization` out."
    )
  }
  unname(url_normalization)
}

# `bytes` is always on. `derive_probes = TRUE` needs `rules`.
cd_validate_levels <- function(levels, derive_probes) {
  if (!is.character(levels) || length(levels) == 0L || anyNA(levels) ||
        !all(levels %in% cd_levels)) {
    robots_abort(
      sprintf(
        "`levels` must be a character vector of %s.",
        paste0("\"", cd_levels, "\"", collapse = ", ")
      ),
      "robotstxtr_invalid_levels"
    )
  }
  levels <- cd_levels[cd_levels %in% c("bytes", levels)]
  if (derive_probes && !"rules" %in% levels) {
    robots_abort(
      paste(
        "`derive_probes = TRUE` derives probes from the `rules` level: add",
        "\"rules\" to `levels`, or pass `derive_probes = FALSE`."
      ),
      "robotstxtr_invalid_levels"
    )
  }
  levels
}

# A requested level this build does not compute aborts rather than leaving
# its table out (spec section 7: nothing is dropped).
cd_require_built <- function(levels) {
  missing_levels <- setdiff(levels, cd_built_levels)
  if (length(missing_levels) > 0L) {
    robots_abort(
      sprintf(
        paste(
          "`levels` %s not built yet (design/document-comparison.md",
          "section 9); pass `levels = c(\"bytes\", \"decisions\")` and",
          "`derive_probes = FALSE`."
        ),
        paste0("\"", missing_levels, "\"", collapse = ", ")
      ),
      "robotstxtr_level_not_built"
    )
  }
  invisible(levels)
}

# 0, the default, means no network. Any other value is
# robots_compare_fetches()'s own budget, checked as it checks it.
cd_validate_max_requests <- function(max_requests) {
  if (!is_whole_number(max_requests, 0L)) {
    robots_abort(
      paste(
        "`max_requests` must be a single whole number from 0 (no network)",
        "to `.Machine$integer.max`."
      ),
      "robotstxtr_invalid_max_requests"
    )
  }
  as.integer(max_requests)
}

# A character column, or NULL when absent. A factor is read as its labels and
# a column of only NA (logical) as character NA.
cd_character <- function(x, name) {
  if (is.null(x)) {
    return(NULL)
  }
  if (is.factor(x) || (is.logical(x) && all(is.na(x)))) {
    x <- as.character(x)
  }
  if (!is.character(x)) {
    cd_invalid_documents(sprintf("Column `%s` is not character.", name))
  }
  unname(x)
}

cd_numeric <- function(x, name) {
  if (is.null(x)) {
    return(NULL)
  }
  if (is.logical(x) && all(is.na(x))) {
    x <- as.double(x)
  }
  if (!is.numeric(x)) {
    cd_invalid_documents(sprintf("Column `%s` is not numeric.", name))
  }
  as.double(unname(x))
}

# The order column as doubles: numeric or POSIXct, nothing else.
cd_order <- function(x) {
  if (is.null(x)) {
    return(NULL)
  }
  if (inherits(x, "POSIXct")) {
    return(as.double(unclass(x)))
  }
  cd_numeric(x, "order")
}

# The body column: a list of raw vectors, NULL where the row has no body.
cd_body_column <- function(x) {
  if (is.null(x)) {
    return(NULL)
  }
  if (!is.list(x)) {
    cd_invalid_documents("Column `body` is not a list column of raw vectors.")
  }
  ok <- vapply(x, function(b) is.null(b) || is.raw(b), logical(1L))
  if (!all(ok)) {
    cd_invalid_documents(sprintf(
      "Column `body` row %d is neither a raw vector nor `NULL`.",
      which(!ok)[[1L]]
    ))
  }
  lapply(unname(x), function(b) if (is.null(b)) NULL else as.vector(b))
}

# The document frame, read column by column. Returns the columns as a list
# (absent ones NULL), the source of each row and the number of rows.
cd_documents_frame <- function(documents) {
  if (!is.data.frame(documents)) {
    cd_invalid_documents("It is not a data frame.")
  }
  unknown <- setdiff(names(documents), cd_columns)
  if (length(unknown) > 0L) {
    cd_invalid_documents(sprintf(
      "Unknown column%s %s; the columns are %s.",
      if (length(unknown) == 1L) "" else "s",
      paste0("`", unknown, "`", collapse = ", "),
      paste0("`", cd_columns, "`", collapse = ", ")
    ))
  }
  n <- nrow(documents)
  cols <- list(
    document_id = cd_document_ids(documents),
    file = cd_character(documents[["file"]], "file"),
    body = cd_body_column(documents[["body"]]),
    text = cd_character(documents[["text"]], "text"),
    url = cd_character(documents[["url"]], "url"),
    comparison_set = documents[["comparison_set"]],
    order = cd_order(documents[["order"]]),
    observed_at = documents[["observed_at"]],
    scheme = cd_character(documents[["scheme"]], "scheme"),
    host = cd_character(documents[["host"]], "host"),
    port = cd_numeric(documents[["port"]], "port"),
    capture_state = cd_character(documents[["capture_state"]],
                                 "capture_state"),
    http_status = cd_numeric(documents[["http_status"]], "http_status"),
    fetch_user_agent = cd_character(documents[["fetch_user_agent"]],
                                    "fetch_user_agent"),
    label = documents[["label"]]
  )
  cols$source_kind <- cd_source_kinds(cols, n)
  set <- cols$comparison_set
  if (!is.null(set) && !is.atomic(set)) {
    cd_invalid_documents("Column `comparison_set` is not atomic.")
  }
  set <- cd_id_values(set, "comparison_set")
  cols$set_id <- if (is.null(set)) rep(1L, n) else match(set, unique(set))
  cols$n <- n
  cols$echo <- lapply(
    documents[intersect(cd_echo_columns, names(documents))], unname
  )
  cols
}

# Check the shape before reading labels or stripping attributes. A matrix
# can have several values per row even though it is an atomic vector.
cd_id_column <- function(frame, name, refuse) {
  x <- frame[[name]]
  if (!is.atomic(x) || !is.null(dim(x)) || length(x) != nrow(frame) ||
        sum(names(frame) == name) != 1L) {
    refuse(sprintf("Give one plain column `%s` with one value per row.", name))
  }
  if (is.factor(x) || inherits(x, "Date")) {
    x <- as.character(x)
  }
  if (inherits(x, "integer64")) {
    return(unname(x))
  }
  if (!is.character(x) && !is.numeric(x)) {
    return(NULL)
  }
  attributes(x) <- NULL
  x
}

# The `document_id` column: one distinct, non-missing id per row.
cd_document_ids <- function(documents) {
  if (!"document_id" %in% names(documents)) {
    cd_invalid_documents("It has no `document_id` column.")
  }
  id <- cd_id_column(documents, "document_id", cd_invalid_documents)
  if (is.null(id)) {
    cd_invalid_documents("`document_id` is neither character nor numeric.")
  }
  plain <- cd_id_values(id)
  missing_id <- is.na(plain)
  if (is.character(plain)) {
    missing_id <- missing_id | !nzchar(plain)
  }
  if (any(missing_id)) {
    cd_invalid_documents(sprintf(
      "`document_id` is missing on row %d.", which(missing_id)[[1L]]
    ))
  }
  repeated <- anyDuplicated(plain)
  if (repeated > 0L) {
    cd_invalid_documents(sprintf(
      "`document_id` on row %d repeats an earlier row.", repeated
    ))
  }
  id
}

# The one source column each of the `n` rows fills.
cd_source_kinds <- function(cols, n) {
  given <- vapply(cd_sources, function(s) {
    x <- cols[[s]]
    if (is.null(x)) {
      return(rep(FALSE, n))
    }
    if (s == "body") {
      return(!vapply(x, is.null, logical(1L)))
    }
    !is.na(x)
  }, logical(n))
  given <- matrix(given, nrow = n)
  count <- rowSums(given)
  bad <- which(count != 1L)
  if (length(bad) > 0L) {
    cd_invalid_documents(sprintf(
      "Row %d names %s source.", bad[[1L]],
      if (count[[bad[[1L]]]] == 0L) "no" else "more than one"
    ))
  }
  cd_sources[max.col(given, ties.method = "first")]
}

# The input columns `documents` echoes, as given.
cd_echo_columns <- c(
  "document_id", "file", "url", "comparison_set", "order", "observed_at",
  "scheme", "host", "port", "fetch_user_agent", "label"
)

# --- Row checks (a fault marks its row, never the call) ----------------------

# The value of column `name` on every row, `na` where the column is absent.
cd_column <- function(docs, name, na) {
  x <- docs[[name]]
  if (is.null(x)) rep(na, docs$n) else x
}

# Per row: `invalid` (input_invalid), `bad_http` and `bad_state` (the
# rejected `http_status` and `capture_state` among them) and `scope`, the
# scope key
# `scheme://host:port` (lowercased, default port filled) or "none". A row
# whose scope cannot be read gets a key of its own, so it pairs with nothing
# by default.
cd_row_checks <- function(docs) {
  n <- docs$n
  is_url <- docs$source_kind == "url"
  http <- cd_column(docs, "http_status", NA_real_)
  bad_http <- !is_url & !is.na(http) &
    (http < 100 | http > 599 | http != trunc(http))
  state <- cd_column(docs, "capture_state", NA_character_)
  bad_state <- !is_url & !is.na(state) &
    !text_as_utf8_v1(state) %in% cd_capture_states
  agents <- cd_column(docs, "fetch_user_agent", NA_character_)
  bad_agent <- is_url & !is.na(agents) & !cd_agent_valid(agents)
  scope <- cd_scopes(docs)
  invalid <- bad_http | bad_state | bad_agent | is.na(scope)
  scope[is.na(scope)] <- sprintf("invalid:%d", which(is.na(scope)))
  list(
    invalid = invalid, scope = scope, is_url = is_url, bad_http = bad_http,
    bad_state = bad_state
  )
}

cd_agent_valid <- function(agents) {
  vapply(agents, function(a) {
    if (is.na(a)) {
      return(TRUE)
    }
    tryCatch(
      {
        validate_fetch_user_agent(a)
        TRUE
      },
      robotstxtr_invalid_fetch_user_agent = function(e) FALSE
    )
  }, logical(1L), USE.NAMES = FALSE)
}

# The scope key of every row: from robots_origin() on `url` rows, from
# `scheme`, `host` and `port` otherwise; "none" for a row with neither, NA
# for one that does not parse.
cd_scopes <- function(docs) {
  n <- docs$n
  scope <- rep("none", n)
  is_url <- docs$source_kind == "url"
  if (any(is_url)) {
    scope[is_url] <- cd_origin_scope(robots_origin(docs$url[is_url]))
  }
  scheme <- cd_column(docs, "scheme", NA_character_)
  host <- cd_column(docs, "host", NA_character_)
  port <- cd_column(docs, "port", NA_real_)
  given <- !is_url & (!is.na(scheme) | !is.na(host) | !is.na(port))
  if (any(given)) {
    scope[given] <- cd_given_scope(scheme[given], host[given], port[given])
  }
  scope
}

cd_default_port <- function(scheme) {
  ifelse(scheme == "https", "443", "80")
}

# robots_origin()'s `scheme://host[:port]/robots.txt` as a scope key, the
# default port filled in.
cd_origin_scope <- function(origin) {
  out <- rep(NA_character_, length(origin))
  ok <- !is.na(origin)
  o <- sub("/robots\\.txt$", "", origin[ok])
  scheme <- sub("://.*$", "", o)
  authority <- sub("^[a-z]+://", "", o)
  has_port <- grepl(":[0-9]+$", authority) &
    !grepl("^\\[[^]]*\\]$", authority)
  port <- ifelse(
    has_port, sub("^.*:", "", authority), cd_default_port(scheme)
  )
  host <- ifelse(has_port, sub(":[0-9]+$", "", authority), authority)
  out[ok] <- paste0(scheme, "://", host, ":", port)
  out
}

# The scope key of given `scheme`, `host` and `port`: the URL they name goes
# through robots_origin(), as a `url` row does, so one site keys alike either
# way (punycode, case, IPv6 brackets). NA when a part is malformed.
cd_given_scope <- function(scheme, host, port) {
  out <- rep(NA_character_, length(scheme))
  for (i in seq_along(scheme)) {
    url <- cd_scope_url(scheme[[i]], host[[i]], port[[i]])
    if (!is.na(url)) {
      out[[i]] <- cd_origin_scope(robots_origin(url))
    }
  }
  out
}

# `scheme://host[:port]/`, or NA for a scheme other than http or https, an
# empty host, a host holding a URL delimiter, a space or a control byte, a
# `:` outside an IPv6 literal, or a port outside 1-65535. A bare IPv6
# literal is bracketed.
cd_scope_url <- function(scheme, host, port) {
  scheme <- ascii_lower(scheme)
  usable <- scheme %in% c("http", "https") && is_nonempty_string(host) &&
    (is.na(port) || (is_whole_number(port, 1L) && port <= 65535))
  host <- if (usable) cd_url_host(text_as_utf8_v1(host)) else NA_character_
  if (is.na(host)) {
    return(NA_character_)
  }
  port_part <- if (is.na(port)) "" else sprintf(":%d", as.integer(port))
  paste0(scheme, "://", host, port_part, "/")
}

# A given host as a URL spells it: a bare IPv6 literal bracketed, NA for one
# holding a URL delimiter, a space or a control byte.
cd_url_host <- function(host) {
  if (grepl("^[0-9A-Fa-f.]*:[0-9A-Fa-f:.]*$", host)) {
    return(paste0("[", host, "]"))
  }
  bracketed <- grepl("^\\[[0-9A-Fa-f:.]+\\]$", host)
  if (!bracketed && grepl("[\\x01-\\x20/?#@\\[\\]\\\\%;:\\x7F]", host,
                          perl = TRUE, useBytes = TRUE)) {
    return(NA_character_)
  }
  host
}

# --- Pairs --------------------------------------------------------------------

cd_invalid_pairs <- function(detail) {
  robots_abort(
    paste(
      "`pairs` must be `NULL` or a data frame of `from_document_id` and",
      "`to_document_id`, with optional `from_reader` and `to_reader`.", detail
    ),
    "robotstxtr_invalid_pairs"
  )
}

# The pair plan: `pairs` (pair_id, from, to: row indices) and
# `reader_pairs` (pair_id, from_reader, to_reader). Default: within each set
# and scope, each document against the next by `order`, under each reader
# against itself (spec section 4). A tie or a missing `order` in a set and
# scope of more than one document aborts.
cd_pair_plan <- function(docs, rows, pairs, readers) {
  if (is.null(pairs)) {
    return(cd_default_pairs(docs, rows, readers))
  }
  cd_explicit_pairs(docs, pairs, readers)
}

# One integer per (set, scope) group.
cd_groups <- function(docs, rows) {
  key <- paste(docs$set_id, rows$scope, sep = "\r")
  match(key, unique(key))
}

cd_default_pairs <- function(docs, rows, readers) {
  group <- cd_groups(docs, rows)
  ord <- cd_column(docs, "order", NA_real_)
  multi <- tabulate(group)[group] > 1L
  o <- order(group, ord)
  same_group <- group[o][-1L] == group[o][-length(o)]
  tie <- same_group & ord[o][-1L] == ord[o][-length(o)]
  if (any(multi & is.na(ord)) || any(tie, na.rm = TRUE)) {
    at <- if (any(multi & is.na(ord))) {
      which(multi & is.na(ord))[[1L]]
    } else {
      o[-1L][which(tie)[[1L]]]
    }
    robots_abort(
      sprintf(
        paste(
          "Ambiguous order: document row %d shares its comparison set and",
          "scope with another document and has %s `order`. Give each document",
          "of a set and scope a distinct `order`, or pass `pairs`."
        ),
        at,
        if (is.na(ord[[at]])) "no" else "a tied"
      ),
      "robotstxtr_ambiguous_order"
    )
  }
  from <- o[-length(o)][same_group]
  to <- o[-1L][same_group]
  cd_plan(from, to, rep(NA_character_, length(from)),
          rep(NA_character_, length(from)), readers)
}

cd_explicit_pairs <- function(docs, pairs, readers) {
  if (!is.data.frame(pairs)) {
    cd_invalid_pairs("It is not a data frame.")
  }
  known <- c("from_document_id", "to_document_id", "from_reader", "to_reader")
  unknown <- setdiff(names(pairs), known)
  if (length(unknown) > 0L) {
    cd_invalid_pairs(sprintf(
      "Unknown column%s %s.", if (length(unknown) == 1L) "" else "s",
      paste0("`", unknown, "`", collapse = ", ")
    ))
  }
  if (!all(known[1:2] %in% names(pairs))) {
    cd_invalid_pairs("A document id column is missing.")
  }
  from <- cd_match_ids(pairs, "from_document_id", docs$document_id)
  to <- cd_match_ids(pairs, "to_document_id", docs$document_id)
  if (anyNA(from) || anyNA(to)) {
    cd_invalid_pairs("A pair names a `document_id` not in `documents`.")
  }
  cd_plan(from, to, cd_pair_readers(pairs, "from_reader", readers),
          cd_pair_readers(pairs, "to_reader", readers), readers)
}

# One reader column of `pairs`, NA throughout when it is absent.
cd_pair_readers <- function(pairs, name, readers) {
  x <- pairs[[name]]
  if (is.null(x)) {
    return(rep(NA_character_, nrow(pairs)))
  }
  if (is.factor(x) || (is.logical(x) && all(is.na(x)))) {
    x <- as.character(x)
  }
  if (!is.character(x) || !all(is.na(x) | x %in% readers)) {
    cd_invalid_pairs(sprintf(
      "Column `%s` must hold requested readers or `NA`.", name
    ))
  }
  unname(x)
}

# Check the kind before match() can coerce numbers to rounded text.
cd_id_kind <- function(x) {
  if (inherits(x, "integer64")) {
    return("`integer64`")
  }
  if (is.character(x)) "text" else "numbers"
}

cd_match_ids <- function(pairs, name, document_id) {
  x <- cd_id_column(pairs, name, cd_invalid_pairs)
  values <- cd_id_values(x, name, cd_invalid_pairs)
  kind <- cd_id_kind(document_id)
  if (is.null(x) || cd_id_kind(x) != kind) {
    cd_invalid_pairs(sprintf(
      "Convert `%s` to %s to match `document_id`.", name, kind
    ))
  }
  match(values, cd_id_values(document_id))
}

# Drop classes such as difftime on comparison sets: match() would use
# rounded text. Only bit64 can read integer64's bits as exact integers.
cd_id_values <- function(x, name = "document_id",
                         refuse = cd_invalid_documents) {
  if (inherits(x, "integer64")) {
    if (!isNamespaceLoaded("bit64")) {
      refuse(sprintf("To read `%s` as `integer64`, load bit64 first.", name))
    }
    return(as.character(x))
  }
  if (is.character(x) || is.factor(x)) text_as_utf8_v1(x) else unclass(x)
}

# The plan from row-index pairs. A reader pair with both readers NA means
# every requested reader against itself; one NA takes the other's reader.
cd_plan <- function(from, to, from_reader, to_reader, readers) {
  key <- paste(from, to)
  first <- !duplicated(key)
  pair_index <- match(key, key[first])
  pair_id <- sprintf("pair_%d", seq_len(sum(first)))
  from_reader[is.na(from_reader)] <- to_reader[is.na(from_reader)]
  to_reader[is.na(to_reader)] <- from_reader[is.na(to_reader)]
  both <- is.na(from_reader)
  expand <- rep(which(both), each = length(readers))
  reader_pairs <- data.frame(
    pair_id = c(pair_id[pair_index[!both]], pair_id[pair_index[expand]]),
    from_reader = c(from_reader[!both], rep(readers, sum(both))),
    to_reader = c(to_reader[!both], rep(readers, sum(both))),
    stringsAsFactors = FALSE
  )
  reader_pairs <- reader_pairs[!duplicated(reader_pairs), , drop = FALSE]
  rownames(reader_pairs) <- NULL
  list(
    pairs = data.frame(
      pair_id = pair_id, from = from[first], to = to[first],
      stringsAsFactors = FALSE
    ),
    reader_pairs = reader_pairs
  )
}

# The connected component of each of the `n` documents in the pair plan:
# documents linked by any pair, numbered from 1 in the order of each
# component's first document; NA for a document in no pair. The derived
# probes are capped and evaluated per component (spec section 6, decision
# (a) of 2026-12-05). Union-find, each root its component's lowest index.
cd_components <- function(n, plan) {
  root <- seq_len(n)
  from <- plan$pairs$from
  to <- plan$pairs$to
  for (j in seq_along(from)) {
    a <- from[[j]]
    while (root[[a]] != a) {
      root[[a]] <- root[[root[[a]]]]
      a <- root[[a]]
    }
    b <- to[[j]]
    while (root[[b]] != b) {
      root[[b]] <- root[[root[[b]]]]
      b <- root[[b]]
    }
    if (a != b) {
      root[[max(a, b)]] <- min(a, b)
    }
  }
  # A root never exceeds its index, so one pass in order resolves them.
  for (i in seq_len(n)) {
    root[[i]] <- root[[root[[i]]]]
  }
  paired <- seq_len(n) %in% c(from, to)
  out <- rep(NA_integer_, n)
  out[paired] <- match(root[paired], unique(root[paired]))
  out
}

# --- Intake -------------------------------------------------------------------

# Every row's bytes, status, HTTP status and capture state. Local rows are
# read here; URL rows go through robots_compare_fetches() only when
# `max_requests > 0`, so an offline call never reaches it (it refuses a zero
# budget). Returns `bodies` (NULL where none), `status`, `http_status`,
# `capture_state`, `fetch` (robots_compare_fetches()'s columns for URL rows,
# NA elsewhere) and `requests_made`.
cd_intake <- function(docs, rows, settings, max_requests) {
  n <- docs$n
  kind <- docs$source_kind
  status <- rep("ok", n)
  status[rows$invalid] <- "input_invalid"
  bodies <- vector("list", n)
  for (i in which(kind == "body")) {
    bodies[i] <- list(docs$body[[i]])
  }
  for (i in which(kind == "text")) {
    bodies[i] <- list(text_body_bytes_v1(docs$text[[i]]))
  }
  for (i in which(kind == "file" & !rows$invalid)) {
    body <- cd_read_file(docs$file[[i]])
    if (is.null(body)) {
      status[[i]] <- "read_error"
    } else {
      bodies[i] <- list(body)
    }
  }
  given_state <- cd_column(docs, "capture_state", NA_character_)
  # A file may be a cut capture; given bytes are the caller's own.
  state <- unname(c(file = "unknown", body = "complete", text = "complete",
                    url = NA_character_)[kind])
  state[!is.na(given_state)] <- given_state[!is.na(given_state)]
  # A rejected value is not echoed: the row is input_invalid.
  state[rows$bad_state] <- NA_character_
  http <- cd_column(docs, "http_status", NA_real_)
  http[rows$bad_http | kind == "url"] <- NA_real_
  http <- as.integer(http)
  fetch <- cd_fetch_frame(n)
  requests_made <- 0L
  url_rows <- which(kind == "url" & !rows$invalid)
  state[kind == "url"] <- NA_character_
  if (length(url_rows) > 0L) {
    fetched <- cd_fetch(
      docs$url[url_rows],
      cd_column(docs, "fetch_user_agent", NA_character_)[url_rows],
      settings, max_requests
    )
    status[url_rows] <- fetched$status
    for (col in names(fetch)) {
      fetch[[col]][url_rows] <- fetched$frame[[col]]
    }
    bodies[url_rows] <- fetched$bodies
    http[url_rows] <- fetched$http_status
    truncated <- fetched$truncated
    fetched_state <- rep("unknown", length(url_rows))
    fetched_state[!is.na(truncated) & truncated] <- "truncated"
    fetched_state[!is.na(truncated) & !truncated] <- "complete"
    state[url_rows] <- fetched_state
    requests_made <- fetched$requests_made
  }
  no_body <- vapply(bodies, is.null, logical(1L))
  state[no_body] <- NA_character_
  list(
    bodies = bodies, status = status, http_status = http,
    capture_state = state, fetch = fetch, requests_made = requests_made
  )
}

# A file's exact bytes, or NULL when it cannot be read.
cd_read_file <- function(path) {
  read <- function() {
    path <- file_path_v1(path)
    if (is.na(path) || !file.exists(path) || dir.exists(path)) {
      return(NULL)
    }
    size <- file.info(path)$size
    readBin(path, what = "raw", n = max(size, 0))
  }
  catch_error(tryCatch(read(), warning = function(w) NULL), function(e) NULL)
}

# robots_compare_fetches()'s per-observation columns this table keeps: all
# but the plan keys, the status and the columns `documents` has its own of.
cd_fetch_columns <- function() {
  prototype <- cd_fetch_prototype()
  setdiff(names(prototype), c(
    "observation_id", "variant_id", "label", "repeat_index", "url",
    "observation_status", "http_status", "body_label", "body_size", "body"
  ))
}

cd_fetch_prototype <- function() {
  compare_observation_frame(compare_plan(validate_variants(character())),
                            list())
}

# Those columns for `n` rows, all NA (list columns NULL), typed as
# robots_compare_fetches() types them.
cd_fetch_frame <- function(n) {
  prototype <- cd_fetch_prototype()
  cols <- cd_fetch_columns()
  frame <- prototype[rep(NA_integer_, n), cols, drop = FALSE]
  rownames(frame) <- NULL
  as.list(frame)
}

# URL rows through robots_compare_fetches(), in batches of at most
# compare_max_observations (its plan cap), each given the budget the earlier
# ones left. A row never sent, or left unrequested by a batch, read
# `budget_exhausted`; with no budget every row is `not_requested` and the
# function is never called.
cd_fetch <- function(urls, agents, settings, max_requests) {
  n <- length(urls)
  cols <- cd_fetch_columns()
  out <- list(
    status = rep("not_requested", n), frame = cd_fetch_frame(n),
    bodies = vector("list", n), http_status = rep(NA_integer_, n),
    truncated = rep(NA, n), requests_made = 0L
  )
  remaining <- max_requests
  if (remaining < 1L) {
    return(out)
  }
  out$status[] <- "budget_exhausted"
  for (start in seq.int(1L, n, by = compare_max_observations)) {
    if (remaining < 1L) {
      break
    }
    idx <- start:min(n, start + compare_max_observations - 1L)
    res <- robots_compare_fetches(
      data.frame(
        url = urls[idx], fetch_user_agent = agents[idx],
        stringsAsFactors = FALSE
      ),
      max_requests = remaining, timeout = settings[["timeout"]],
      max_bytes = settings[["max_bytes"]],
      safety_level = settings[["safety_level"]],
      fetch_allow_ranges = settings[["fetch_allow_ranges"]],
      redirect_limit = settings[["redirect_limit"]],
      connect_timeout = settings[["connect_timeout"]]
    )
    obs <- res$observations
    obs <- obs[order(obs$variant_id), , drop = FALSE]
    out$status[idx] <- cd_fetch_status(obs$observation_status)
    for (col in cols) {
      out$frame[[col]][idx] <- obs[[col]]
    }
    out$bodies[idx] <- obs$body
    out$http_status[idx] <- obs$http_status
    out$truncated[idx] <- obs$body_truncated
    spent <- attr(res, "requests_made")
    out$requests_made <- out$requests_made + spent
    remaining <- remaining - spent
  }
  out
}

cd_fetch_status <- function(observation_status) {
  map <- c(
    response = "ok", refused = "fetch_failed",
    acquisition_failure = "fetch_failed", input_invalid = "input_invalid",
    not_requested = "budget_exhausted", budget_exhausted = "budget_exhausted"
  )
  unname(map[observation_status])
}

# --- Body labels --------------------------------------------------------------

# The rows whose bytes are a robots body: `ok`, with a body, and an HTTP
# status that is absent or 2xx (a 4xx or 5xx is a policy outcome, spec
# section 3).
cd_labelable <- function(intake) {
  http <- intake$http_status
  intake$status == "ok" &
    !vapply(intake$bodies, is.null, logical(1L)) &
    (is.na(http) | (http >= 200L & http <= 299L))
}

# Report-local labels by exact bytes, in every capture state (spec section
# 3): one native grouping pass over every labelable body
# (matcher_body_groups_v1()), never a pairwise scan. Returns `label` per row
# (NA where none), `index` per row into `distinct_bodies`, and
# `distinct_bodies`.
cd_body_labels <- function(intake) {
  n <- length(intake$bodies)
  labelable <- which(cd_labelable(intake))
  index <- rep(NA_integer_, n)
  groups <- matcher_body_groups_v1(intake$bodies[labelable])
  index[labelable] <- groups$body_index
  label <- rep(NA_character_, n)
  label[!is.na(index)] <- sprintf("body_%d", index[!is.na(index)])
  list(
    label = label, index = index, distinct_bodies = groups$distinct_bodies
  )
}

# `body_returning` (spec section 5) within each set and scope, walking the
# documents in `order`; see cd_returning_walk(). A document whose bytes are
# not known (a status other than `ok`, or an `ok` 2xx fetch that stored no
# body) is a version whose body is unknown, so it stays in the walk; an
# `ok` document without a label otherwise (a non-2xx policy outcome) is
# passed over, as the spec does not say whether its absence of a body
# separates two occurrences. NA for a document without a label, and for
# every document of a group whose order is missing or tied, which signals
# `robotstxtr_recurrence_unordered` (spec section 4: recurrence is found
# whatever the pairs are, so a group left out is said).
cd_body_returning <- function(docs, rows, labels, intake) {
  n <- docs$n
  out <- rep(NA_character_, n)
  group <- cd_groups(docs, rows)
  ord <- cd_column(docs, "order", NA_real_)
  state <- intake$capture_state
  walked <- !is.na(labels) | intake$status != "ok" | cd_bodyless_2xx(intake)
  unordered <- integer()
  for (members in split(seq_len(n), group)) {
    if (length(members) > 1L &&
          (anyNA(ord[members]) || anyDuplicated(ord[members]) > 0L)) {
      if (!all(is.na(labels[members]))) {
        unordered <- c(unordered, members[[1L]])
      }
      next
    }
    members <- members[order(ord[members])]
    members <- members[walked[members]]
    out[members] <- cd_returning_walk(labels[members], state[members])
  }
  if (length(unordered) > 0L) {
    cd_warn_unordered(unordered)
  }
  out
}

# Whether each document is an `ok` 2xx fetch that stored no body (a `url`
# row whose body was refused at `max_bytes`): a version whose bytes are
# unknown, never passed over, so a recurrence through it is "uncertain" at
# every level (decision (c) of 2026-12-05), as the decisions walk reads its
# incomplete status cell.
cd_bodyless_2xx <- function(intake) {
  http <- intake$http_status
  intake$status == "ok" & vapply(intake$bodies, is.null, logical(1L)) &
    !is.na(http) & http >= 200L & http <= 299L
}

# One set and scope, in order. A document is sure when it has a label and is
# `complete`. For a labeled document whose label appeared earlier:
# - "FALSE" when the document just before is a sure one of the same label;
# - "TRUE" when this document is sure, the one just before is a sure one of
#   another label, and an earlier occurrence is sure;
# - "uncertain" when some document between the first occurrence and this one
#   is not a sure one of the same label: a different body may have sat
#   there (spec section 3: a recurrence through a body that is not
#   complete);
# - "FALSE" otherwise. A label not seen before is "FALSE"; no label is NA.
cd_returning_walk <- function(label, state) {
  out <- rep(NA_character_, length(label))
  sure <- !is.na(label) & !is.na(state) & state == "complete"
  for (k in which(!is.na(label))) {
    out[[k]] <- cd_returning_at(k, label %in% label[[k]], sure)
  }
  out
}

# The verdict on the `k`-th document of cd_returning_walk(). `same` says which
# documents have its label.
cd_returning_at <- function(k, same, sure) {
  seen <- which(same[seq_len(k - 1L)])
  if (length(seen) == 0L) {
    return("FALSE")
  }
  p <- k - 1L
  if (sure[[p]] && same[[p]]) {
    return("FALSE")
  }
  if (sure[[k]] && sure[[p]] && any(sure[seen])) {
    return("TRUE")
  }
  between <- seq_len(p)
  between <- between[between > seen[[1L]]]
  if (all(sure[between] & same[between])) "FALSE" else "uncertain"
}

# `first` is the first document row of each set and scope left out. The
# message gives the rows, not the set name or the scope, which holds a host
# (#83).
cd_warn_unordered <- function(first) {
  one <- length(first) == 1L
  warning(structure(
    class = c("robotstxtr_recurrence_unordered", "warning", "condition"),
    list(
      message = paste0(
        "body_returning was not computed for the ",
        if (one) "set and scope of " else "sets and scopes of ",
        cd_document_rows(first),
        if (one) ": its" else ": their",
        " documents have no usable order (a missing or tied `order`)."
      ),
      call = NULL
    )
  ))
}

# "document row 1", "document rows 1, 3": how a message names documents,
# whose IDs and URLs it leaves out (#83).
cd_document_rows <- function(rows) {
  paste0(if (length(rows) == 1L) "document row " else "document rows ",
         toString(rows))
}

# --- Tables -------------------------------------------------------------------

cd_documents_table <- function(docs, rows, intake, labels) {
  out <- data.frame(document_id = docs$document_id, stringsAsFactors = FALSE)
  for (col in setdiff(names(docs$echo), "document_id")) {
    out[[col]] <- docs$echo[[col]]
  }
  bodies <- intake$bodies
  sizes <- vapply(bodies, function(b) {
    if (is.null(b)) NA_integer_ else length(b)
  }, integer(1L))
  out$source_kind <- docs$source_kind
  out$document_status <- intake$status
  out$http_status <- intake$http_status
  out$capture_state <- intake$capture_state
  out$body_size <- sizes
  out$body_label <- labels$label
  out$body_returning <- cd_body_returning(docs, rows, labels$label, intake)
  out$body <- bodies
  for (col in names(intake$fetch)) {
    out[[col]] <- intake$fetch[[col]]
  }
  out
}

cd_pairs_table <- function(docs, plan, intake, labels) {
  p <- plan$pairs
  from_label <- labels$label[p$from]
  to_label <- labels$label[p$to]
  state <- intake$capture_state
  complete <- !is.na(state) & state == "complete"
  known <- !is.na(from_label) & !is.na(to_label) &
    complete[p$from] & complete[p$to]
  bytes_equal <- ifelse(known, from_label == to_label, NA)
  profiles <- new.env(parent = emptyenv())
  profile_of <- function(row) {
    key <- labels$label[[row]]
    if (is.null(profiles[[key]])) {
      profiles[[key]] <- cd_lexical_profile(intake$bodies[[row]])
    }
    profiles[[key]]
  }
  kinds <- lapply(seq_len(nrow(p)), function(k) {
    if (is.na(bytes_equal[[k]])) {
      return(NA_character_)
    }
    if (bytes_equal[[k]]) {
      return(character())
    }
    cd_lexical_kinds(profile_of(p$from[[k]]), profile_of(p$to[[k]]))
  })
  out <- data.frame(
    pair_id = p$pair_id,
    from_document_id = docs$document_id[p$from],
    to_document_id = docs$document_id[p$to],
    bytes_equal = bytes_equal,
    stringsAsFactors = FALSE
  )
  out$lexical_kinds <- kinds
  out
}

# --- Lexical kinds (byte level, reader-neutral; spec section 5) --------------

# A line's bytes as a string usable as a key. NUL and 0x01 are escaped
# (0x01 0x01 and 0x01 0x02) so embedded NUL survives; non-ASCII strings are
# marked "bytes", so every comparison is byte for byte in any locale.
cd_line_text <- function(bytes) {
  code <- as.integer(bytes)
  low <- code <= 1L
  if (any(low)) {
    width <- 1L + low
    end <- cumsum(width)
    out <- rep(bytes, width)
    out[end[low] - 1L] <- as.raw(1L)
    out[end[low]] <- as.raw(code[low] + 1L)
    bytes <- out
  }
  text <- rawToChar(bytes)
  Encoding(text) <- "bytes"
  text
}

# The lines of a body (BOM already removed): `content` without its
# terminator, and `term`, one of "LF", "CRLF", "CR", or "" for a last line
# with none.
cd_split_lines <- function(bytes) {
  n <- length(bytes)
  if (n == 0L) {
    return(list(content = character(), term = character()))
  }
  cr <- bytes == as.raw(0x0d)
  lf <- bytes == as.raw(0x0a)
  crlf <- cr & c(lf[-1L], FALSE)
  lone_lf <- lf & !c(FALSE, cr[-n])
  lone_cr <- cr & !crlf
  starts <- c(which(crlf), which(lone_lf), which(lone_cr))
  term <- rep(c("CRLF", "LF", "CR"),
              c(sum(crlf), sum(lone_lf), sum(lone_cr)))
  o <- order(starts)
  starts <- starts[o]
  term <- term[o]
  width <- ifelse(term == "CRLF", 2L, 1L)
  from <- c(1L, starts + width)
  to <- c(starts - 1L, n)
  if (from[[length(from)]] > n) {
    from <- from[-length(from)]
    to <- to[-length(to)]
  } else {
    term <- c(term, "")
  }
  content <- vapply(seq_along(from), function(i) {
    if (from[[i]] > to[[i]]) "" else cd_line_text(bytes[from[[i]]:to[[i]]])
  }, character(1L))
  list(content = content, term = term)
}

cd_sub <- function(pattern, replacement, x, all = FALSE) {
  f <- if (all) gsub else sub
  f(pattern, replacement, x, perl = TRUE, useBytes = TRUE)
}

# Blanks collapsed and trimmed, and none around the first colon.
cd_squash <- function(x) {
  x <- cd_sub("[ \t]+", " ", x, all = TRUE)
  x <- cd_sub("^ | $", "", x, all = TRUE)
  cd_sub(" ?: ?", ":", x)
}

# One body's lexical projections, computed once per distinct body.
cd_lexical_profile <- function(bytes) {
  bom <- length(bytes) >= 3L &&
    identical(bytes[1:3], as.raw(c(0xef, 0xbb, 0xbf)))
  if (bom) {
    bytes <- bytes[-(1:3)]
  }
  lines <- cd_split_lines(bytes)
  content <- lines$content
  has_comment <- grepl("#", content, fixed = TRUE, useBytes = TRUE)
  # The lookbehind keeps a long run of blanks inside a line from being tried
  # from each of its blanks (#227; trim_blanks() in R/fetch-policy.R).
  stripped <- cd_sub("(?<![ \t])[ \t]*#.*$", "", content)
  comment <- ifelse(
    has_comment, cd_sub("^.*?((?<![ \t])[ \t]*#.*)$", "\\1", content), ""
  )
  full <- cd_squash(stripped)
  blank <- grepl("^[ \t]*$", content, perl = TRUE, useBytes = TRUE)
  list(
    bom = bom,
    full = full,
    with_term = paste0(lines$term, "|", full),
    stripped = stripped,
    with_comment = paste0(full, "\001", comment),
    blank = blank,
    comment_only = content[!blank & has_comment & !nzchar(full)]
  )
}

# TRUE when some line differs in `raw` yet agrees in `p`: positionally when
# both bodies have as many lines, else as sets.
cd_kind_differs <- function(raw_a, p_a, raw_b, p_b) {
  if (length(raw_a) == length(raw_b)) {
    return(any(raw_a != raw_b & p_a == p_b))
  }
  any(!raw_a %in% raw_b & p_a %in% p_b) ||
    any(!raw_b %in% raw_a & p_b %in% p_a)
}

# Blank lines differ: the run of blank lines before each other line (and at
# the end) when both bodies have as many other lines, else their count.
cd_blank_differs <- function(a, b) {
  gaps <- function(blank) {
    diff(c(0L, which(!blank), length(blank) + 1L)) - 1L
  }
  ga <- gaps(a$blank)
  gb <- gaps(b$blank)
  if (length(ga) == length(gb)) {
    return(!identical(ga, gb))
  }
  sum(a$blank) != sum(b$blank)
}

cd_lexical_kinds <- function(a, b) {
  found <- c(
    bom = a$bom != b$bom,
    line_endings = cd_kind_differs(a$with_term, a$full, b$with_term, b$full),
    blank_lines = cd_blank_differs(a, b),
    whitespace = cd_kind_differs(a$stripped, a$full, b$stripped, b$full),
    comments = cd_kind_differs(
      a$with_comment, a$full, b$with_comment, b$full
    ) || !identical(sort(a$comment_only, method = "radix"),
                    sort(b$comment_only, method = "radix")),
    content = !identical(a$full[nzchar(a$full)], b$full[nzchar(b$full)])
  )
  kinds <- names(found)[found]
  # Bytes that differ always carry a kind: a difference the line checks do
  # not place is content.
  if (length(kinds) == 0L) "content" else kinds
}

# --- Readers ------------------------------------------------------------------

# What no open ticket would supply (rfc9309's groups, rules and lines).
cd_reserved <- "not_available: reserved"

# What each reader can supply (spec section 7). One static table; only
# rfc9309's `decisions` is derived, from the matcher registry: `available`
# where the rfc9309 matcher is registered. A cell no reader of its own can
# fill is `not_available: <reason>`, never Google's value; rfc9309's cells
# no open ticket would supply are `not_available: reserved`.
cd_capabilities <- function() {
  google_note <- paste(
    "selected_group: the evaluator's group category (own token, parent",
    "token, *), its lines joined from the parse inventory; rules, groups,",
    "other_lines: Google's parser view,",
    "read within Google's 512,000-byte window, raw bytes beside the",
    "canonical value"
  )
  claude_note <- paste0(
    google_note, "; over Claude's 500,000-byte refusal limit the view is",
    " refused and empty; on a body that is not valid UTF-8 it is Google's",
    " view of the body with each invalid sequence read as U+FFFD"
  )
  decisions_note <- function(engine, tokens) {
    sprintf(
      paste(
        "decisions: %s recorded profile tokens (%s) as observed, any other",
        "token by a generic mode, project behavior"
      ),
      engine, tokens
    )
  }
  bing_note <- paste0(
    decisions_note("Bing",
                   toString(bing_supported_profiles_v1()$accepted_token)),
    paste(
      "; selected_group: the groups the matcher's selection used,",
      "their lines joined from its parse inventory; rules,",
      "groups, other_lines: the matcher's own parse inventory,",
      "grouped by Bing's rules within",
      "the package's 512,000-byte window for Bing, one view per",
      "reading the tokens need: bing (Bingbot),",
      "bing_adidxbot (AdIdxBot) and bing_other (any other token), since",
      "Bing's own crawlers obey misspelled field names and lines with no",
      "colon that other tokens do not; Google's view is not a",
      "substitute"
    )
  )
  yandex_note <- paste0(
    decisions_note("Yandex",
                   toString(yandex_supported_profiles_v1()$accepted_token)),
    paste(
      "; selected_group: the groups the matcher's selection used,",
      "their lines joined from its parse inventory; rules,",
      "groups, other_lines: the matcher's own parse inventory,",
      "grouped by Yandex's rules;",
      "Google's view is not a substitute"
    )
  )
  google_like <- c(
    decisions = "available", selected_group = "available",
    rules = "available", groups = "available", other_lines = "available"
  )
  rfc <- rep(cd_reserved, 5L)
  cells <- rbind(
    google = google_like, bing = google_like, yandex = google_like,
    rfc9309 = rfc, chatgpt = google_like, claude = google_like,
    gemini = google_like
  )
  colnames(cells) <- names(google_like)
  data.frame(
    reader = rownames(cells),
    cells,
    diagnostics = "not_available: reserved",
    note = c(
      google_note,
      bing_note,
      yandex_note,
      paste(
        "decisions: the rfc9309 matcher decides; its",
        "selected group, rules, groups and other lines are not reported"
      ),
      google_note, claude_note, google_note
    ),
    fidelity_note = c(
      paste(
        "this package's vendored Google robots.txt library, not the live",
        "Googlebot"
      ),
      paste(
        "this package's Bing backend, not the live engine; known gaps in",
        "design/engine-disagreements.md"
      ),
      paste(
        "this package's Yandex backend, not the live engine; known gaps in",
        "design/engine-disagreements.md"
      ),
      paste(
        "this package's rfc9309 matcher: one reading of",
        "RFC 9309, not any live crawler"
      ),
      paste(
        "the Google backend under ChatGPT's measured URL steps and body",
        "window, not the live agent"
      ),
      paste(
        "the Google backend under Claude's measured URL steps and refusal",
        "limit, not the live agent"
      ),
      paste(
        "the Google backend under Gemini's measured group binding (the",
        "`Google-Extended` group, else `*`), the URL as given and Google's",
        "window, not the live agent"
      )
    ),
    stringsAsFactors = FALSE,
    row.names = NULL
  )
}

cd_readers_table <- function(readers) {
  contract <- robots_engine_contract_v1()
  table <- engine_reader_table_v1()
  backend <- table$matcher_backend[match(readers, table$reader)]
  caps <- cd_capabilities()
  caps <- caps[match(readers, caps$reader), , drop = FALSE]
  availability <- unname(contract$matcher_availability[backend])
  rfc <- readers == "rfc9309" & availability == "available"
  caps$decisions[rfc] <- "available"
  out <- data.frame(
    reader = readers,
    backend = backend,
    revision = unname(contract$matcher_revisions[backend]),
    availability = availability,
    caps[, c("decisions", "selected_group", "rules", "groups",
             "other_lines", "diagnostics", "note", "fidelity_note")],
    stringsAsFactors = FALSE,
    row.names = NULL
  )
  out
}

# --- Decisions (spec section 9, unit 3) ---------------------------------------

# The documented placeholder origin of a path probe (spec section 2).
cd_probe_origin <- "https://scope.invalid"

# A probe is absolute when it starts with `http://` or `https://` (ASCII
# case-insensitive), the schemes a robots.txt governs (RFC 9309 section
# 2.3); anything else must be a path starting with `/`.
cd_is_absolute <- function(urls) {
  grepl("^https?://", urls, ignore.case = TRUE, perl = TRUE,
        useBytes = TRUE)
}

# By bytes: startsWith() would translate text marked "bytes", an error in some
# sessions (url_whatwg_origins_v1()).
cd_starts_with_slash <- function(urls) {
  grepl("^/", urls, useBytes = TRUE)
}

# The caller's probes, each once, in the order given, with no source and no
# component (a caller probe applies to every pair). The cap and the number
# it dropped in each of the `n_components` components are recorded (spec
# section 5): none until cd_derive_probes() adds the derived probes, which
# alone it caps. `source_document_id` is typed as `ids`, the documents' ids.
cd_probes_table <- function(urls, max_probes, ids, n_components) {
  urls <- if (is.null(urls)) character() else as.vector(unname(urls))
  urls <- urls[!duplicated(text_as_utf8_v1(urls))]
  n <- length(urls)
  out <- data.frame(
    probe_id = sprintf("probe_%d", seq_len(n)),
    url = urls,
    origin = rep("given", n),
    source_document_id = ids[rep(NA_integer_, n)],
    source_line = rep(NA_integer_, n),
    source_reader_view = rep(NA_character_, n),
    component = rep(NA_integer_, n),
    stringsAsFactors = FALSE
  )
  attr(out, "max_probes") <- max_probes
  attr(out, "dropped") <- integer(n_components)
  out
}

# The URL each probe is evaluated at: an absolute probe as given, a path
# under the placeholder origin. A robots.txt match reads the path and query
# only (RFC 9309 section 2.2.2) and no URL step reads the origin
# (R/url-preprocessing-v1.R), so one evaluation serves every scope. Character
# for no probe too, where ifelse() gives a logical.
cd_probe_eval_urls <- function(probes) {
  url <- text_as_utf8_v1(probes$url)
  as.character(
    ifelse(cd_is_absolute(url), url, paste0(cd_probe_origin, url))
  )
}

# What a robots.txt match reads of each probe, its path and query (RFC 9309
# section 2.2.2): any probe without its fragment, an absolute one also
# without its scheme and authority, an empty path read as `/`. A derived
# probe equal to a caller probe's target is that probe again.
cd_probe_target <- function(urls) {
  urls <- text_as_utf8_v1(urls)
  marked <- Encoding(urls) == "UTF-8"
  absolute <- cd_is_absolute(urls)
  # `(?s)`: the fragment also holds line feeds (#228).
  urls <- sub("(?s)#.*", "", urls, perl = TRUE, useBytes = TRUE)
  rest <- sub("^[A-Za-z]+://[^/?#]*", "", urls[absolute],
              perl = TRUE, useBytes = TRUE)
  urls[absolute] <- ifelse(cd_starts_with_slash(rest), rest, paste0("/", rest))
  # sub() on bytes gives text without a mark, which equals no marked probe in
  # a C session.
  Encoding(urls[marked]) <- "UTF-8"
  urls
}

# The evaluation key of every `ok` document, from what decides its cells
# (owner principle: where the live engine decides a fetch, the comparator
# decides the same bytes, status and cut the same way):
# - `label`: its `body_label`, or `status_<code>` for a document with an
#   HTTP status but no labeled body (a non-2xx status, a fetch that stored
#   no body, or a fetch that ended in a redirect error);
# - `state`: "truncated", "complete" (`unknown` included), or NA without a
#   body;
# - `http`: the final status the evidence carries. NA marks supplied bytes:
#   a `body`, `text` or `file` row with no `http_status` that is not cut
#   (spec section 2, `tokens`). A row with an `http_status` (a stored
#   capture) or a `url` row is fetched evidence; so is a cut row without
#   one, since a cut capture is a fetched 2xx body: it is evaluated as 200.
#   A `url` row that ended in a redirect error has no `http_status`; its
#   final status is its last hop's (cd_last_hop_status());
# - `termination`: a `url` row's own fetch value ("ceiling" for a body cut
#   or refused at `max_bytes`, the only cut a fetch makes, else "none");
#   NA for a stored cut, whose cause is unknown; "none" otherwise;
# - `redirect`: the terminal redirect reason of the evidence: a `url` row's
#   own fetch value, "no_location" for a stored 3xx (cd_fetch_result()),
#   "none" otherwise. So a fetch that ran out of redirects on a 301 and a
#   stored 301 never share a key;
# - `past_five`: how many redirects past five the chain of a `url` row met
#   (redirects_past_five_v1()), 0 for every other: past an engine's own limit
#   the row is no longer read by the file reached (redirect_reach_v1()), so
#   the same bytes behind three and behind seven redirects never share a key.
# NA throughout for a document that is not `ok` or has neither a body nor
# a status: it has no cells.
cd_cell_keys <- function(docs, intake, labels) {
  n <- length(intake$bodies)
  url_row <- docs$source_kind == "url"
  http <- intake$http_status
  outcome <- intake$fetch$fetch_outcome
  redirect_error <- url_row & intake$status == "ok" & !is.na(outcome) &
    outcome == "redirect_error"
  http[redirect_error] <- vapply(
    intake$fetch$redirect_hops[redirect_error], cd_last_hop_status,
    integer(1L)
  )
  has_label <- !is.na(labels$label)
  label <- rep(NA_character_, n)
  state <- rep(NA_character_, n)
  cut <- has_label & !is.na(intake$capture_state) &
    intake$capture_state == "truncated"
  label[has_label] <- labels$label[has_label]
  state[has_label] <- ifelse(cut[has_label], "truncated", "complete")
  status_row <- intake$status == "ok" & !has_label & !is.na(http)
  label[status_row] <- sprintf("status_%d", http[status_row])
  http[cut & is.na(http)] <- 200L
  termination <- rep("none", n)
  refused <- url_row & !is.na(outcome) & outcome == "body_too_large"
  termination[url_row & (cut | refused)] <- "ceiling"
  termination[!url_row & cut] <- NA_character_
  redirect <- rep("none", n)
  redirect[url_row] <- intake$fetch$terminal_redirect_reason[url_row]
  redirect[!url_row & !is.na(http) & http >= 300L & http <= 399L] <-
    "no_location"
  past_five <- rep(0L, n)
  past_five[url_row] <- redirects_past_five_v1(
    intake$fetch$redirect_count[url_row], redirect[url_row]
  )
  keep <- !is.na(label)
  key <- rep(NA_character_, n)
  key[keep] <- paste(label, state, http, termination, redirect,
                     past_five, sep = "\r")[keep]
  list(key = key, label = label, state = state, http = http,
       termination = termination, redirect = redirect,
       past_five = past_five)
}

# The status of a fetch's last redirect hop: the final status every
# redirect error records (acquire_robots() logs the hop before it returns
# `over_budget` or `loop`, acquire_no_location_result() logs it for
# `no_location`). NA without one.
cd_last_hop_status <- function(hops) {
  status <- if (length(hops) > 0L) hops[[length(hops)]]$status
  if (length(status) != 1L) NA_integer_ else as.integer(status)
}

# One evidence row per evaluation key. Supplied bytes are
# supplied_evidence_v1()'s row. Fetched evidence goes through the fetch
# path's own builders, make_source_result() and
# source_results_to_evidence_v1(), so source_evidence_status_v1() and then
# the reader's status policy and size branches decide it as they decide a
# fetch.
cd_evidence <- function(keys, intake) {
  first <- which(!is.na(keys$key) & !duplicated(keys$key))
  if (length(first) == 0L) {
    return(empty_evidence_v1())
  }
  ev <- do.call(rbind, lapply(first, function(i) {
    if (is.na(keys$http[[i]])) {
      return(supplied_evidence_v1(intake$bodies[[i]], keys$key[[i]]))
    }
    row <- source_results_to_evidence_v1(
      list(cd_fetch_result(keys, intake, i)), keys$key[[i]], NA_character_,
      no_fetch_settings_v1()
    )
    # Every producer pairs a cut with `incomplete`; a stored cut has no
    # termination reason for source_evidence_status_v1() to read.
    if (isTRUE(row$body_truncated)) {
      row$evidence_status <- "incomplete"
    }
    row
  }))
  rownames(ev) <- NULL
  ev
}

# Document `i`'s fetched result, as make_source_result() assembles one. A
# `url` row keeps its fetch's outcome, status, redirect count and reason
# and observed bytes; its final status is the key's, which for a
# redirect error is the last hop's, as acquire_robots(),
# acquire_loop_result() and acquire_no_location_result() record it (their
# Location and message, which the observation does not keep, decide
# nothing). A stored capture is the response a fetch would have ended on:
# its status classified as classify_status() does, with its bytes (only a
# 2xx's are read); a stored 3xx was not followed, so it is a redirect without a
# usable target (acquire_no_location_result()), which the policy table
# reads as a protocol error.
cd_fetch_result <- function(keys, intake, i) {
  http <- keys$http[[i]]
  body <- intake$bodies[[i]]
  cut <- identical(keys$state[[i]], "truncated")
  fetch <- intake$fetch
  if (!is.na(fetch$fetch_outcome[[i]])) {
    observed <- fetch$observed_bytes[[i]]
    return(make_source_result(
      fetch$fetch_outcome[[i]], intake$http_status[[i]], NA_character_,
      fetch$redirect_count[[i]], body, NA_character_,
      terminal_redirect_reason = fetch$terminal_redirect_reason[[i]],
      observed_bytes = if (is.na(observed)) NULL else observed,
      body_truncated = cut,
      termination_reason = keys$termination[[i]],
      final_http_status = http
    ))
  }
  if (http >= 300L && http <= 399L) {
    return(acquire_no_location_result(NA_character_, http, 0L, list()))
  }
  make_source_result(
    classify_status(http), http, NA_character_, 0L, body, NA_character_,
    body_truncated = cut, termination_reason = keys$termination[[i]]
  )
}

# Whether a reader can say this cell: "available" when it decided it,
# "not_available: <reason>" when it cannot (a backend without a registered
# matcher), "not_evaluated" when the evidence left it undecided. A sibling
# core's refusal (`unsupported_profile`, `unsupported_product_token`) is
# `unsupported_token`; since ROBO-bqfdoimn bound the generic token mode it
# is reached only by a token outside the grammar, which the facades refuse
# as input first, so no row carries it.
cd_reader_status <- function(res) {
  out <- rep("not_evaluated", nrow(res))
  out[!is.na(res$url_decision)] <- "available"
  out[res$matcher_status == "unsupported_profile" |
        res$reason == "unsupported_product_token"] <-
    "not_available: unsupported_token"
  # ROBO-tcgppljp landed: a matcher left unregistered waits on no ticket.
  out[res$matcher_status == "capability_unavailable"] <- cd_reserved
  out
}

# `selected_group_lines` of a reader the parse inventory does not serve:
# no open ticket would supply rfc9309's (spec section 7), so it is reserved.
# The google readers' lines are joined (cd_join_inventory()), bing's and
# yandex's from their own selection (cd_join_selected()).
cd_group_lines <- function(reader) {
  unname(c(
    rfc9309 = cd_reserved
  )[reader])
}

cd_cell_columns <- c(
  "body_label", "capture_state", "http_status", "termination_reason",
  "terminal_redirect_reason", "redirects_past_five",
  "reader", "token", "probe_id",
  "url_decision", "reason", "matcher_status", "matched_line",
  "matched_rule_type", "matched_rule_value_raw", "selected_group_lines",
  "group_token", "reader_status", "group_selection",
  "group_selection_provenance", "group_selection_source", "group_note",
  "rfc9309_basis", "rfc9309_basis_points"
)

# Each (entity, probe applying to it): every caller probe, then the probes
# derived for the entity's component `comp` (none where it is NA), in the
# probes table's order; entity-major. Built from each component's own probe
# list, never from the cross product of every entity and every probe, so
# its size is the number of rows it returns. Returns `entity` and `probe`,
# row indices into `comp` and `probes`.
cd_probe_index <- function(comp, probes) {
  pc <- probes$component
  given <- which(is.na(pc))
  derived <- which(!is.na(pc))
  n_comp <- max(c(0L, comp, pc), na.rm = TRUE)
  per <- split(derived, factor(pc[derived], levels = seq_len(n_comp)))
  per <- c(list(given), lapply(unname(per), function(p) c(given, p)))
  picked <- per[ifelse(is.na(comp), 1L, comp + 1L)]
  list(entity = rep(seq_along(comp), lengths(picked)),
       probe = as.integer(unlist(picked, use.names = FALSE)))
}

# What the decisions level evaluates for `cells`, per reader the same (spec
# section 6). Each evaluation key gets every caller probe, and the key of a
# paired document gets the probes derived for its component, expanded once
# per distinct (key, component). The decision walk's other versions are
# evaluated later, only where a change row needs them
# (cd_decision_returning()). Evaluation runs once per (key, token, probe
# URL). Returns `key`, `token` and `url`, the evaluated rows, and
# `out_key`, `out_token`, `out_probe` and `out_at` (the evaluated row each
# gives), the rows of `cells` in evidence key, token, then probe order.
cd_eval_plan <- function(keys, plan, evidence, tokens, probes, eval_urls) {
  keyed <- which(!is.na(keys$key))
  comp <- plan$component
  paired <- keyed[!is.na(comp[keyed])]
  kc_key <- c(keys$key[keyed], keys$key[paired])
  kc_comp <- c(rep(NA_integer_, length(keyed)), comp[paired])
  once <- !duplicated(paste(kc_key, kc_comp, sep = "\r"))
  kc_key <- kc_key[once]
  kc_comp <- kc_comp[once]
  ek <- rep(kc_key, each = length(tokens))
  et <- rep(tokens, length(kc_key))
  idx <- cd_probe_index(rep(kc_comp, each = length(tokens)), probes)
  key <- ek[idx$entity]
  token <- et[idx$entity]
  probe <- idx$probe
  keep <- !duplicated(paste(key, token, probe, sep = "\r"))
  o <- order(match(key[keep], evidence$source_id), match(token[keep], tokens),
             probe[keep])
  out_key <- key[keep][o]
  out_token <- token[keep][o]
  out_probe <- probe[keep][o]
  url <- eval_urls[out_probe]
  ev_id <- paste(out_key, out_token, url, sep = "\r")
  first <- !duplicated(ev_id)
  list(
    key = out_key[first], token = out_token[first], url = url[first],
    out_key = out_key, out_token = out_token, out_probe = out_probe,
    out_at = match(ev_id, ev_id[first])
  )
}

# One reader's evaluated rows: one evaluate_rows_v1() batch over the
# (key, token, URL) rows cd_eval_plan() lists (spec section 9: never a loop
# of robots_evaluate_text_v1()), each a row of `cells`, so the claude
# refusal warning names their documents. Returns the `cells`, with no
# `probe_id` yet, and `refused`, whether each row read the refusal.
cd_reader_cells <- function(reader, evidence, key_table, key, token, url,
                            url_normalization, views) {
  n <- length(key)
  ev <- cd_evaluate(reader, url, token, key, evidence, url_normalization)
  res <- ev$res
  if (any(ev$hit)) {
    cd_warn_claude_refused(res, key, token, evidence, key_table)
  }
  at <- match(key, key_table$key)
  cells <- data.frame(
    body_label = key_table$label[at],
    capture_state = key_table$state[at],
    http_status = key_table$http[at],
    termination_reason = key_table$termination[at],
    terminal_redirect_reason = key_table$redirect[at],
    redirects_past_five = key_table$past_five[at],
    reader = rep(reader, n),
    token = token,
    probe_id = rep(NA_character_, n),
    stringsAsFactors = FALSE
  )
  for (col in c("url_decision", "reason", "matcher_status", "matched_line",
                "matched_rule_type", "group_token", "group_selection",
                "group_selection_provenance", "group_selection_source",
                "group_note", "rfc9309_basis", "rfc9309_basis_points")) {
    cells[[col]] <- res[[col]]
  }
  if (reader %in% cd_google_readers) {
    joined <- cd_join_inventory(views, key, key_table$label[at],
                                key_table$state[at], cells$matched_line,
                                cells$group_token, reader)
    cells$matched_rule_value_raw <- joined$value_raw
    cells$selected_group_lines <- joined$lines
  } else if (reader %in% c("bing", "yandex")) {
    cells$matched_rule_value_raw <- res$matched_rule_value_raw
    cells$selected_group_lines <- cd_join_selected(
      views, reader, key_table$label[at], key_table$state[at], token,
      cells$group_token
    )
  } else {
    cells$matched_rule_value_raw <- res$matched_rule_value_raw
    cells$selected_group_lines <- rep(list(cd_group_lines(reader)), n)
  }
  cells$reader_status <- cd_reader_status(res)
  list(cells = cells[cd_cell_columns], refused = ev$hit)
}

# One evaluate_rows_v1() batch of `reader` over (`url`, `token`, `key`), as
# the cells and the reader views (cd_view_outcomes()) both read it, so the
# two levels decide each evaluation key through the same call. Returns the
# result `res`, `refused`, whether the engine warned that claude refused
# a host (muffled: the engine names its internal evidence rows, so the caller
# says the documents instead), and `hit`, whether each row read that
# refusal.
cd_evaluate <- function(reader, url, token, key, evidence, url_normalization) {
  table <- engine_reader_table_v1()
  row <- table[table$reader == reader, , drop = FALSE]
  n <- length(key)
  backend <- rep(row$matcher_backend, n)
  url_valid <- !is.na(url) & nzchar(url)
  token_valid <- product_token_valid_v1(token, backend)
  source <- ifelse(url_valid & token_valid, key, NA_character_)
  # NULL is each engine reader's public default; an agent reader replaces
  # the mode with its own URL steps.
  mode <- if (is.null(url_normalization)) "rfc3986" else url_normalization
  refused <- new.env(parent = emptyenv())
  res <- withCallingHandlers(
    evaluate_rows_v1(
      url, token, rep(row$robots_policy_ruleset, n), backend, source,
      evidence, url_valid, token_valid, no_fetch_settings_v1(),
      url_normalization = mode, reader = reader
    ),
    robotstxtr_claude_host_refused = function(w) {
      refused$seen <- TRUE
      invokeRestart("muffleWarning")
    }
  )
  refused <- isTRUE(refused$seen)
  hit <- refused & !is.na(res$policy_reason) &
    res$policy_reason == "claude_file_over_500000_bytes"
  list(res = res, refused = refused, hit = hit)
}

# The engine's `robotstxtr_claude_host_refused` warning, naming the
# documents whose claude cells read the refusal and each file's size.
cd_warn_claude_refused <- function(res, key, token, evidence, key_table) {
  hit <- !is.na(res$policy_reason) &
    res$policy_reason == "claude_file_over_500000_bytes"
  keys <- unique(key[hit])
  ev <- evidence[match(keys, evidence$source_id), , drop = FALSE]
  sizes <- vapply(seq_len(nrow(ev)), function(i) {
    claude_refusal_size_v1(ev[i, , drop = FALSE])
  }, character(1L))
  docs <- key_table$documents[match(keys, key_table$key)]
  other <- !all(claude_measured_token_v1(token[hit]))
  warning(structure(
    class = c("robotstxtr_claude_host_refused", "warning", "condition"),
    list(
      message = paste0(
        "reader = \"claude\": Claude's API refuses every URL on the host of ",
        "a robots.txt file over its 500,000-byte limit, so the claude cells ",
        "of ", paste0(docs, " (", sizes, " bytes)", collapse = "; "),
        " read that policy outcome (`reason = \"policy_disallow_all\"`), ",
        "not the file's rules.",
        if (other) {
          paste0(
            " For a token other than Claude-User this is assumed: it was ",
            "observed on Claude-User."
          )
        }
      ),
      call = NULL
    )
  ))
}

# A scope key's origin as a URL writes it: the default port left out.
cd_scope_origin <- function(scope) {
  out <- sub("^(https://.*):443$", "\\1", scope)
  sub("^(http://.*):80$", "\\1", out)
}

# One row per (document with cells, probe applying to it: a caller probe,
# or a probe derived for the document's own `component`): a path probe
# joined to that document's scope, or to the placeholder origin where it
# has none (`scope_assumed`); an absolute probe as written, assuming
# nothing.
cd_document_cells <- function(docs, rows, keys, probes, component) {
  d <- which(!is.na(keys$key))
  idx <- cd_probe_index(component[d], probes)
  doc <- d[idx$entity]
  probe <- idx$probe
  url <- probes$url[probe]
  path <- !cd_is_absolute(url)
  no_scope <- rows$scope[doc] == "none"
  base <- cd_scope_origin(rows$scope[doc])
  base[no_scope] <- cd_probe_origin
  url[path] <- paste0(base[path], latin1_as_utf8_v1(url[path]))
  data.frame(
    document_id = docs$document_id[doc],
    body_label = keys$label[doc],
    capture_state = keys$state[doc],
    http_status = keys$http[doc],
    termination_reason = keys$termination[doc],
    terminal_redirect_reason = keys$redirect[doc],
    redirects_past_five = keys$past_five[doc],
    probe_id = probes$probe_id[probe],
    url = url,
    scope_assumed = path & no_scope,
    stringsAsFactors = FALSE
  )
}

# NA-aware inequality: two NA are equal, NA and a value differ.
cd_differs <- function(a, b) {
  (is.na(a) != is.na(b)) | (!is.na(a) & !is.na(b) & a != b)
}

cd_not_available <- function(x) {
  startsWith(x, "not_available")
}

# Both sides' cell columns `decision_changes` carries.
cd_change_columns <- c(
  "body_label", "capture_state", "http_status", "termination_reason",
  "terminal_redirect_reason", "redirects_past_five",
  "url_decision", "reason", "matcher_status", "matched_line",
  "matched_rule_type", "group_token", "reader_status"
)

cd_change_vocabulary <- c(
  "decision", "reason", "deciding_line", "selected_group"
)

# The decisions level: cells once per (evaluation key, reader, token,
# probe), the documents joined to them, and per (pair, reader pair) the
# cells that differ.
cd_decisions <- function(docs, rows, intake, labels, plan, readers, tokens,
                         probes, url_normalization, readers_table, keys,
                         evidence, views) {
  # Whether each document's evidence is incomplete (a cut, or a 2xx whose
  # body was not stored), which the recurrence walk reads.
  ev_status <- evidence$evidence_status[match(keys$key, evidence$source_id)]
  keys$incomplete <- !is.na(ev_status) & ev_status == "incomplete"
  key_table <- data.frame(
    key = keys$key, label = keys$label, state = keys$state, http = keys$http,
    termination = keys$termination, redirect = keys$redirect,
    past_five = keys$past_five,
    stringsAsFactors = FALSE
  )
  key_table <- key_table[!is.na(key_table$key) &
                           !duplicated(key_table$key), , drop = FALSE]
  # Each key's documents, as a warning names them.
  of_key <- split(seq_along(keys$key), factor(keys$key, levels = key_table$key))
  key_table$documents <- vapply(of_key, cd_document_rows, character(1L),
                                USE.NAMES = FALSE)
  eval_urls <- cd_probe_eval_urls(probes)
  ep <- cd_eval_plan(keys, plan, evidence, tokens, probes, eval_urls)
  # With no evidence or no probe each batch is empty and typed alike.
  evaluated <- lapply(readers, cd_reader_cells,
                      evidence = evidence, key_table = key_table,
                      key = ep$key, token = ep$token, url = ep$url,
                      url_normalization = url_normalization, views = views)
  # `cells`: per reader, the rows cd_eval_plan() reports, each named by its
  # probe.
  cells <- do.call(rbind, lapply(seq_along(readers), function(r) {
    out <- evaluated[[r]]$cells[ep$out_at, , drop = FALSE]
    out$probe_id <- probes$probe_id[ep$out_probe]
    out
  }))
  rownames(cells) <- NULL
  n_readers <- length(readers)
  cell_id <- paste(rep(ep$out_key, n_readers), cells$reader, cells$token,
                   cells$probe_id, sep = "\r")
  walk_cells <- cd_walk_cells(evaluated, ep, readers, evidence,
                              url_normalization)
  changes <- cd_decision_changes(
    docs, rows, intake, plan, keys, cells, cell_id, tokens, probes,
    readers_table, walk_cells, eval_urls
  )
  cd_warn_walk_refused(changes$refused, evaluated, ep, readers, evidence,
                       key_table)
  list(
    pair_readers = changes$pair_readers,
    cells = cells,
    document_cells = cd_document_cells(docs, rows, keys, probes,
                                       plan$component),
    decision_changes = changes$decision_changes,
    probes = probes
  )
}

# The decision walk's cell reader: a function of (key, reader, token, probe
# URL) giving each version's `url_decision`, `reason`, `matched_line` and
# `refused` (whether it read claude's refusal). A row `cells` evaluated is
# read from it, by probe URL, so a URL derived in two components of one set
# is one cell; any other is evaluated on demand, one batch per reader, so a
# version in no pair, or in another component, is read from its bytes and
# only the versions a change row's walk reads are ever evaluated.
cd_walk_cells <- function(evaluated, ep, readers, evidence,
                          url_normalization) {
  known <- do.call(rbind, lapply(evaluated, `[[`, "cells"))
  known_refused <- as.logical(unlist(lapply(evaluated, `[[`, "refused")))
  known_id <- paste(rep(ep$key, length(readers)), known$reader, known$token,
                    rep(ep$url, length(readers)), sep = "\r")
  function(key, reader, token, url) {
    id <- paste(key, reader, token, url, sep = "\r")
    out <- data.frame(
      url_decision = rep(NA_character_, length(id)),
      reason = rep(NA_character_, length(id)),
      matched_line = rep(NA_integer_, length(id)),
      refused = rep(FALSE, length(id)),
      stringsAsFactors = FALSE
    )
    at <- match(id, known_id)
    got <- !is.na(at)
    out$url_decision[got] <- known$url_decision[at[got]]
    out$reason[got] <- known$reason[at[got]]
    out$matched_line[got] <- known$matched_line[at[got]]
    out$refused[got] <- known_refused[at[got]]
    miss <- which(!got & !duplicated(id))
    for (r in readers) {
      i <- miss[reader[miss] == r]
      if (length(i) == 0L) {
        next
      }
      ev <- cd_evaluate(r, url[i], token[i], key[i], evidence,
                        url_normalization)
      to <- !got & id %in% id[i]
      from <- match(id[to], id[i])
      out$url_decision[to] <- ev$res$url_decision[from]
      out$reason[to] <- ev$res$reason[from]
      out$matched_line[to] <- ev$res$matched_line[from]
      out$refused[to] <- ev$hit[from]
    }
    out
  }
}

# The claude refusal warning for the versions the decision walk read that
# `cells` does not report (cd_decision_returning()): a refused cell read by
# a walk decides the `returning` it gives, so it is named as a reported
# refused cell is; a key the reader's `cells` already named is not named
# twice. One warning per reader, in `readers` order.
cd_warn_walk_refused <- function(refused, evaluated, ep, readers, evidence,
                                 key_table) {
  for (r in seq_along(readers)) {
    named <- unique(ep$key[evaluated[[r]]$refused])
    w <- refused$reader == readers[[r]] & !refused$key %in% named
    if (any(w)) {
      cd_warn_claude_refused(
        data.frame(policy_reason = rep("claude_file_over_500000_bytes",
                                       sum(w))),
        refused$key[w], refused$token[w], evidence, key_table
      )
    }
  }
}

# `pair_readers` and `decision_changes` (spec section 5). A reader pair is
# `not_compared`, its count NA, when a side's document has no cells (it is
# not `ok`) or no cell was supplied by both sides; `partial` when a side's
# reader cannot supply a compared column or a compared cell, `compared`
# otherwise. A cell is compared only when both sides can supply it; neither
# side is ever filled from the other.
cd_decision_changes <- function(docs, rows, intake, plan, keys, cells,
                                cell_id, tokens, probes, readers_table,
                                walk_cells, eval_urls) {
  rp <- plan$reader_pairs
  at <- match(rp$pair_id, plan$pairs$pair_id)
  from_doc <- plan$pairs$from[at]
  to_doc <- plan$pairs$to[at]
  cap <- function(reader, column) {
    readers_table[[column]][match(reader, readers_table$reader)]
  }
  # A reader without a selected group is the only reader-level gap: no
  # reader's `decisions` is not_available where its `selected_group` is
  # not (cd_capabilities()).
  group_na <- function(reader) cd_not_available(cap(reader, "selected_group"))
  # Without a probe nothing was evaluated, so nothing is compared.
  comparable <- !is.na(keys$key[from_doc]) & !is.na(keys$key[to_doc]) &
    nrow(probes) > 0L
  status <- ifelse(comparable, "compared", "not_compared")
  status[comparable & (group_na(rp$from_reader) |
                         group_na(rp$to_reader))] <- "partial"
  n_changes <- ifelse(comparable, 0L, NA_integer_)

  # Every (comparable reader pair, token, probe applying to the pair: a
  # caller probe, or one derived for the pair's component), built per
  # component (cd_probe_index()).
  ks <- which(comparable)
  ek <- rep(ks, each = length(tokens))
  et <- rep(tokens, length(ks))
  idx <- cd_probe_index(plan$component[from_doc[ek]], probes)
  k <- ek[idx$entity]
  token <- et[idx$entity]
  probe_id <- probes$probe_id[idx$probe]
  probe_url <- eval_urls[idx$probe]
  side <- function(doc, reader) {
    match(paste(keys$key[doc[k]], reader[k], token, probe_id, sep = "\r"),
          cell_id)
  }
  f <- side(from_doc, rp$from_reader)
  t <- side(to_doc, rp$to_reader)
  fc <- cells[f, , drop = FALSE]
  tc <- cells[t, , drop = FALSE]
  supplied <- !cd_not_available(fc$reader_status) &
    !cd_not_available(tc$reader_status)
  # A cell a side cannot supply makes its reader pair partial.
  unsupplied <- unique(k[!supplied])
  status[unsupplied[status[unsupplied] == "compared"]] <- "partial"
  groups_known <- !group_na(rp$from_reader[k]) & !group_na(rp$to_reader[k])
  found <- cbind(
    decision = cd_differs(fc$url_decision, tc$url_decision),
    reason = cd_differs(fc$reason, tc$reason) |
      cd_differs(fc$matcher_status, tc$matcher_status),
    deciding_line = cd_differs(fc$matched_line, tc$matched_line),
    selected_group = groups_known &
      cd_differs(fc$group_token, tc$group_token)
  )
  hit <- which(supplied & rowSums(found) > 0L)
  counts <- tabulate(k[hit], nbins = nrow(rp))
  n_changes[comparable] <- counts[comparable]
  # A reader pair with no cell supplied by both sides compared nothing: its
  # count is NA, never a 0 that reads as "no change" (ROBO-jzwxwgjd).
  none <- comparable & tabulate(k[supplied], nbins = nrow(rp)) == 0L
  n_changes[none] <- NA_integer_
  status[none] <- "not_compared"
  pair_readers <- data.frame(
    pair_id = rp$pair_id,
    from_reader = rp$from_reader,
    to_reader = rp$to_reader,
    n_decision_changes = n_changes,
    n_rule_changes = rep(NA_integer_, nrow(rp)),
    status = status,
    stringsAsFactors = FALSE
  )
  kh <- k[hit]
  out <- data.frame(
    pair_id = rp$pair_id[kh],
    from_document_id = docs$document_id[from_doc[kh]],
    to_document_id = docs$document_id[to_doc[kh]],
    from_reader = rp$from_reader[kh],
    to_reader = rp$to_reader[kh],
    token = token[hit],
    probe_id = probe_id[hit],
    stringsAsFactors = FALSE
  )
  out$change <- lapply(hit, function(i) {
    cd_change_vocabulary[found[i, ]]
  })
  walked <- cd_decision_returning(
    docs, rows, intake, keys, walk_cells, to_doc[kh],
    rp$to_reader[kh], token[hit], probe_url[hit]
  )
  out$returning <- walked$returning
  for (col in cd_change_columns) {
    out[[paste0("from_", col)]] <- fc[[col]][hit]
    out[[paste0("to_", col)]] <- tc[[col]][hit]
  }
  list(pair_readers = pair_readers, decision_changes = out,
       refused = walked$refused)
}

# `returning` of each change row's `to` side: within the `to` document's set
# and scope, in `order`, under its reader, token and probe URL, the walk
# cd_returning_walk() makes for `body_returning`, over the (decision,
# reason, deciding line) of each version instead of its body label. Each
# version's cell comes from `walk_cells` (cd_walk_cells()) by (key, reader,
# token, probe URL), so a stored version is known even where it is in no
# pair, or in another component. A version of unknown bytes (not `ok`)
# stays in the walk and is never sure; a version that is not `complete`
# makes a recurrence through it "uncertain". A status cell counts as
# complete (a 3xx, 4xx, 5xx or other policy outcome) unless its evidence is
# incomplete (a 2xx that stored no body). NA for a set and scope whose
# order is missing or tied (exactly: any missing or duplicated value). One
# walk per distinct (set and scope, reader, token, probe URL) of a change
# row, read up to its last `to` document: the walk is causal, so a later
# version decides nothing and is never evaluated. The groups, the
# combinations and the cell lookups are each built once, so no step scans
# every document or every cell per combination. Returns `returning` and
# `refused`, the (reader, key, token) of every version read whose cell
# read claude's refusal.
cd_decision_returning <- function(docs, rows, intake, keys, walk_cells,
                                  doc, reader, token, probe_url) {
  out <- rep(NA_character_, length(doc))
  refused <- data.frame(reader = character(), key = character(),
                        token = character(), stringsAsFactors = FALSE)
  if (length(doc) == 0L) {
    return(list(returning = out, refused = refused))
  }
  group <- cd_groups(docs, rows)
  ord <- cd_column(docs, "order", NA_real_)
  walked <- !is.na(keys$key) | intake$status != "ok"
  sure_state <- intake$capture_state
  status_cell <- !is.na(keys$key) & is.na(keys$state)
  sure_state[status_cell] <- "complete"
  sure_state[status_cell & keys$incomplete] <- "incomplete"
  by_group <- split(seq_along(group), group)
  combos <- split(seq_along(doc),
                  paste(group[doc], reader, token, probe_url, sep = "\r"))
  # The ordered, walked members of each combination's set and scope, up to
  # its last `to` document; NULL where the order is missing or tied.
  members <- lapply(combos, function(rows_c) {
    m <- by_group[[as.character(group[doc[[rows_c[[1L]]]]])]]
    if (length(m) > 1L && (anyNA(ord[m]) || anyDuplicated(ord[m]) > 0L)) {
      return(NULL)
    }
    m <- m[order(ord[m])]
    m <- m[walked[m]]
    m[seq_len(max(match(doc[rows_c], m)))]
  })
  first <- vapply(combos, `[[`, integer(1L), 1L)
  sizes <- lengths(members)
  lookup <- rep(first, sizes)
  flat <- unlist(members, use.names = FALSE)
  # A version without cells (not `ok`) has no triple, so it is never sure.
  # Every other version's cell is read, evaluated where `cells` holds none:
  # a missing cell would read as a version never seen.
  stored <- which(!is.na(keys$key[flat]))
  got <- walk_cells(keys$key[flat[stored]], reader[lookup[stored]],
                    token[lookup[stored]], probe_url[lookup[stored]])
  triple <- rep(NA_character_, length(flat))
  triple[stored] <- paste(got$url_decision, got$reason, got$matched_line,
                          sep = "\r")
  hit <- stored[got$refused]
  refused <- data.frame(reader = reader[lookup[hit]], key = keys$key[flat[hit]],
                        token = token[lookup[hit]], stringsAsFactors = FALSE)
  # By position, not name: a name lookup scans every combination.
  triples <- split(triple, factor(rep(seq_along(combos), sizes),
                                  levels = seq_along(combos)))
  for (j in which(sizes > 0L)) {
    m <- members[[j]]
    walk_j <- cd_returning_walk(triples[[j]], sure_state[m])
    rows_c <- combos[[j]]
    out[rows_c] <- walk_j[match(doc[rows_c], m)]
  }
  list(returning = out, refused = refused)
}

# --- Reader views (spec section 5, `rules`) -----------------------------------

# The readers the parse inventory's Google view serves (spec section 7), the
# readers with an inventory view, bing's (ROBO-clmquwuo) and yandex's
# (ROBO-yvcpayax) being their own cores', and the readers whose inventory
# waits (parse_inventory_waiting_v1()).
cd_google_readers <- c("google", "chatgpt", "claude", "gemini")
cd_view_readers <- c(cd_google_readers, "bing", "yandex")
cd_waiting_readers <- "rfc9309"

# A byte vector as report-local text usable as a key in any locale.
cd_hex <- function(bytes) {
  paste(as.character(bytes), collapse = "")
}

# A data frame from a list of equally long columns, list columns kept.
cd_frame <- function(cols) {
  structure(cols, class = "data.frame", row.names = seq_along(cols[[1L]]))
}

# The columns of `parts` (each a list of columns named as `proto`) joined
# end to end; `proto`, the typed empty columns, when there are none.
cd_bind_cols <- function(parts, proto) {
  if (length(parts) == 0L) {
    return(proto)
  }
  out <- lapply(names(proto), function(col) {
    do.call(c, lapply(parts, `[[`, col))
  })
  names(out) <- names(proto)
  out
}

# The reader views of every labeled document. A view is keyed on
# (`body_label`, cut), as `cells` are (the evaluation-key deviation): a cut
# capture is read as its complete lines (readable_body()), so the same bytes
# cut and complete are two views. Google's view of each comes from the
# parse inventory (parse_inventory_v1(), ROBO-itlyjgav), which applies the
# 512,000-byte window.
#
# With `outcomes`, which view each reader with an inventory reads each
# document under (`view`, per reader): its cells decide (cd_view_outcomes()),
# so the rules level never compares what the evaluator declines (owner
# principle, 2026-12-05). "google" (for bing, each reading's label, one entry
# per reading) where the reader's cells are evaluated from the rules; "claude",
# refused and empty, where claude refuses the host (claude_size_refused_v1() on
# the same evidence), and
# "claude", Google's view of the replacement-decoded bytes, where claude's
# cells are evaluated on a body that is not valid UTF-8 (reader_body_v1(),
# ROBO-gjhhpmaf); NA where
# the cells read not_evaluated (a cut short of the window, a 206, a body
# Bing's parser refuses, any other reason), and for a document without a
# label.
#
# Returns per document `vk` (the view key, NA without a label) and
# `capture_state`, `view`, the Google view of each view key
# (`inventories`), Bing's (`bing`, by the label of each reading `tokens` need
# (cd_bing_label()), NULL for a body its parser refuses, with those tokens'
# selected group start lines), Yandex's (`yandex`) and Claude's decoded
# one (`claude`, only for a body that is not valid UTF-8 and not refused)
# with report-local `rule_key` and `rule_id` on their rules, and the
# requested `readers`.
cd_views <- function(intake, labels, keys, evidence, readers, outcomes,
                     tokens = character()) {
  has <- !is.na(labels$label)
  vk <- rep(NA_character_, length(intake$bodies))
  vk[has] <- paste(labels$label[has], keys$state[has], sep = "\r")
  outs <- list()
  if (outcomes) {
    for (r in intersect(readers, cd_view_readers)) {
      outs[[r]] <- cd_view_outcomes(r, evidence)
    }
  }
  refused_vk <- if ("claude" %in% readers) {
    cd_refused_view_keys(vk, keys, evidence)
  }
  read <- cd_read_views(intake, keys, vk, readers, tokens, refused_vk)
  view <- list()
  for (r in names(outs)) {
    view[[r]] <- cd_view_read(r, outs[[r]], keys, vk, names(read$claude))
  }
  bing <- cd_by_reading(read$bing, readers, tokens)
  # Claude's decoded views are numbered after Google's, Bingbot's and Yandex's,
  # and Bing's other readings last, so no number depends on whether a later
  # one is read.
  keyed <- cd_rule_keys(c(
    list(google = read$google), bing[names(bing) == "bing"],
    list(yandex = read$yandex, claude = read$claude),
    bing[names(bing) != "bing"]
  ))
  list(
    vk = vk, capture_state = intake$capture_state,
    view = cd_bing_view_names(view, names(bing)),
    inventories = keyed$google, bing = keyed[names(bing)],
    yandex = keyed$yandex, claude = keyed$claude, readers = readers
  )
}

# The keys of the views claude refuses: the evaluator's refusal, on the
# document's evidence.
cd_refused_view_keys <- function(vk, keys, evidence) {
  refused <- vapply(seq_len(nrow(evidence)), function(k) {
    claude_size_refused_v1(evidence[k, , drop = FALSE], "claude")
  }, logical(1L))
  unique(vk[!is.na(vk) & keys$key %in% evidence$source_id[refused]])
}

# Each distinct view read once by every parser `readers` need, named by view
# key: `google`, `bing`, `yandex` and `claude` (cd_views()).
cd_read_views <- function(intake, keys, vk, readers, tokens, refused_vk) {
  google <- list()
  bing <- list()
  yandex <- list()
  claude <- list()
  # No reader with a view of its own: read no body.
  first <- if (any(cd_view_readers %in% readers)) {
    which(!is.na(vk) & !duplicated(vk))
  }
  for (i in first) {
    key <- vk[[i]]
    body <- readable_body(intake$bodies[[i]],
                          identical(keys$state[[i]], "truncated"))
    if (any(cd_google_readers %in% readers)) {
      google[[key]] <- cd_google_view(body)
    }
    if ("bing" %in% readers) {
      bing[key] <- list(cd_bing_view(body, tokens))
    }
    if ("yandex" %in% readers) {
      yandex[key] <- list(cd_yandex_view(body, tokens))
    }
    # Claude-User reads a body that is not valid UTF-8 after replacement
    # decoding (reader_body_v1(), ROBO-gjhhpmaf): a view of its own. A view
    # claude refuses is empty, whatever its bytes decode to, so it is not
    # decoded.
    if ("claude" %in% readers && !key %in% refused_vk) {
      decoded <- reader_body_v1(body, "claude")
      if (!identical(decoded, body)) {
        claude[[key]] <- cd_google_view(decoded)
      }
    }
  }
  list(google = google, bing = bing, yandex = yandex, claude = claude)
}

# Which view reader `r` reads each document under (`view` of cd_views()), from
# its outcomes `out` (cd_view_outcomes()). `decoded` holds the keys of the
# views decoded for claude.
cd_view_read <- function(r, out, keys, vk, decoded) {
  has <- !is.na(vk)
  at <- match(keys$key, out$key)
  evaluated <- has & out$evaluated[at]
  view <- rep(NA_character_, length(vk))
  view[evaluated] <- if (r %in% c("bing", "yandex")) r else "google"
  if (r == "claude") {
    view[evaluated & vk %in% decoded] <- "claude"
  }
  view[has & out$refused[at]] <- "claude"
  view
}

# The label of the Bing reading (bing_token_reading()) each token's rows come
# from, as `reader_view` shows it (#96): `bing` is Bingbot's.
cd_bing_labels <- c(bingbot = "bing", adidxbot = "bing_adidxbot",
                    canonical = "bing_other")
cd_bing_label <- function(tokens) {
  unname(cd_bing_labels[bing_token_reading(tokens)])
}

# Bing's views by view key, then reading (`bing`, cd_bing_view()), turned into
# one set of views by view key per reading `tokens` need; none where bing is
# not among `readers`.
cd_by_reading <- function(bing, readers, tokens) {
  labels <- intersect(cd_bing_labels,
                      if ("bing" %in% readers) cd_bing_label(tokens))
  names(labels) <- labels
  lapply(labels, function(label) lapply(bing, `[[`, label))
}

# `view` (cd_views()) with an entry per Bing reading in `labels` in place of
# the `bing` reader's: a document Bing evaluates has a view under each.
cd_bing_view_names <- function(view, labels) {
  own <- view[["bing"]]
  view[["bing"]] <- NULL
  if (!is.null(own)) {
    view[labels] <- lapply(labels, function(label) {
      ifelse(is.na(own), NA_character_, label)
    })
  }
  view
}

# The views of one reader view by view key: `name` is a value of
# `reader_view`.
cd_view_set <- function(views, name) {
  if (name %in% cd_bing_labels) {
    views$bing[[name]]
  } else {
    views[[if (name == "google") "inventories" else name]]
  }
}

# What `reader`'s cells say of each evaluation key, from one cell per key
# through the cells' own evaluation (cd_evaluate()), at the probe `/` and a
# token every backend accepts (bing and yandex decide every in-grammar token
# since ROBO-bqfdoimn): the policy that declines or refuses a key
# reads its evidence, never the probe or the token. `evaluated` where the
# cell is decided (`reader_status` "available") and `refused` where claude
# refused the host; NA keys have neither.
cd_view_outcomes <- function(reader, evidence) {
  n <- nrow(evidence)
  res <- cd_evaluate(reader, rep(paste0(cd_probe_origin, "/"), n),
                     rep("robotstxtr", n), evidence$source_id, evidence,
                     NULL)$res
  refused <- !is.na(res$policy_reason) &
    res$policy_reason == "claude_file_over_500000_bytes"
  list(key = evidence$source_id,
       evaluated = cd_reader_status(res) == "available" &
         !is.na(res$matcher_status) &
         res$matcher_status == "evaluated" &
         !refused,
       refused = refused)
}

# Google's view of the bytes a reader reads: the inventory's rules and
# non-access lines, and its groups merged by `group_key` into units (Google
# reads every group naming a token as one), each with the raw User-agent
# values of its groups, their multiset as a key, its lines in order and its
# agent keys.
cd_google_view <- function(body) {
  inv <- parse_inventory_v1(body, "google")
  list(size = length(body), rules = inv$rules, units = cd_units(inv$groups),
       other = inv$other_lines)
}

# Bing's views of the bytes it reads, by the label of each reading `tokens`
# need (cd_bing_label()): its core's own parse inventory
# (parse_inventory_bing_v1(), ROBO-clmquwuo), shaped as Google's view, with its
# `groups` and the groups of each of its tokens (`selected`). Bing reads every
# group naming a token as one, so its groups merge by `group_key` into units
# too. The readings part because Bing's own crawlers obey misspelled field
# names and lines with no colon that no other token does (ROBO-tteivedo, #96).
# NULL for a body its parser refuses at a parse limit, which is one for every
# reading: there is no inventory, and its cells read not_evaluated.
cd_bing_view <- function(body, tokens) {
  views <- lapply(split(tokens, cd_bing_label(tokens)), function(own) {
    inv <- parse_inventory_bing_v1(body, own)
    if (inv$parsed) {
      names(inv$selected) <- own
      list(size = length(body), rules = inv$rules,
           units = cd_units(inv$groups), other = inv$other_lines,
           groups = inv$groups, selected = inv$selected)
    }
  })
  if (!is.null(views[[1L]])) views
}

# Yandex's view of the bytes it reads: its core's own parse inventory
# (parse_inventory_yandex_v1(), ROBO-yvcpayax), shaped as Google's and Bing's
# views, with its `groups` and, per token in `tokens`, the start lines of the
# groups its selection uses (`selected`, named by token).
cd_yandex_view <- function(body, tokens) {
  inv <- parse_inventory_yandex_v1(body, tokens)
  selected <- inv$selected
  names(selected) <- tokens
  list(size = length(body), rules = inv$rules, units = cd_units(inv$groups),
       other = inv$other_lines, groups = inv$groups, selected = selected)
}

# A view's groups merged by `group_key` into units, each with the raw
# User-agent values of its groups, their multiset as a key, its lines in
# order and its agent keys.
cd_units <- function(groups) {
  keys <- unique(groups$group_key)
  idx <- unname(split(seq_along(groups$group_key),
                      factor(groups$group_key, levels = keys)))
  agents <- lapply(idx, function(i) {
    unlist(groups$group_agents[i], recursive = FALSE)
  })
  agents_key <- vapply(agents, function(a) {
    paste(sort(vapply(a, cd_hex, character(1L)), method = "radix"),
          collapse = ",")
  }, character(1L))
  list(
    group_key = keys, agents = agents, agents_key = agents_key,
    lines = lapply(idx, function(i) {
      sort(unique(as.integer(unlist(groups$lines[i]))))
    }),
    tokens = strsplit(keys, ",", fixed = TRUE)
  )
}

# The view a claude document is refused under: no rule, group or line.
cd_empty_view <- function() {
  list(
    size = 0L,
    rules = list(rule_id = character(), rule_key = character(),
                 group_key = character(), type = character(),
                 value_raw = list(), line = integer()),
    units = list(group_key = character(), agents = list(),
                 agents_key = character(), lines = list(), tokens = list()),
    other = list(type = character(), name_raw = list(), value_raw = list(),
                 line = integer())
  )
}

# Report-local keys on every view's rules (spec section 5): `rule_key`
# equal for the same (type, `value_raw`) in any body, any group and any
# reader view, `rule_id` equal for the same (`rule_key`, `group_key`; a Bing
# rule before the first group has `group_key` NA, its own key). `sets`
# holds the views of each reader view by view key (cd_views() orders them).
# The reader view is not part of either key, so a pair across readers matches
# a rule on what each view computes, and a regrouping reads as `moved` (spec
# section 5, `rule_changes`).
# Numbered by first appearance, reader view by reader view, view by view
# in document order, then by line, so a set's numbers do not depend on
# whether a later one is read.
cd_rule_keys <- function(sets) {
  rk <- character()
  ri <- character()
  for (s in names(sets)) {
    for (k in names(sets[[s]])) {
      if (is.null(sets[[s]][[k]])) {
        next
      }
      r <- sets[[s]][[k]]$rules
      text <- paste(r$type, vapply(r$value_raw, cd_hex, character(1L)),
                    sep = "\r")
      rk <- union(rk, text)
      r$rule_key <- sprintf("rule_%d", match(text, rk))
      id <- paste(r$rule_key, r$group_key, sep = "\r")
      ri <- union(ri, id)
      r$rule_id <- sprintf("rule_id_%d", match(id, ri))
      sets[[s]][[k]]$rules <- r
    }
  }
  sets
}

# The view each document is read under by `reader`, a reader or, for bing, one
# of its readings (cd_bing_label()): "<view key>\r<reader view>", the reader
# view being the reader's own (cd_views(): `google`, or `claude` where claude
# refuses the host or reads the body decoded; the reading itself), the
# reader's own id for a waiting reader. NA for a document without a label, and
# where the reader's cells read not_evaluated: such a document has no rules
# view under that reader.
cd_view_id <- function(views, doc, reader) {
  reader <- rep_len(reader, length(doc))
  view <- reader
  for (r in intersect(unique(reader), names(views$view))) {
    at <- reader == r
    view[at] <- views$view[[r]][doc[at]]
  }
  vk <- views$vk[doc]
  out <- paste(vk, view, sep = "\r")
  out[is.na(vk) | is.na(view)] <- NA_character_
  out
}

# The google readers' `matched_rule_value_raw` and `selected_group_lines`,
# joined from the parse inventory (spec section 5, ruling of 2026-12-04):
# the `value_raw` of the view's rule whose `line` is the cell's
# `matched_line` (NULL without one), and the lines of every group whose
# `group_key` holds the ASCII-lowercased `group_token` (own, parent or `*`),
# merged in line order (empty without a group). Never `matched_rule_value`,
# which is post-MaybeEscapePattern. A status cell has no view. A cell the
# engine did not match (declined, or a claude refusal) has neither a
# matched line nor a group token, so it joins nothing. Under `claude` a body
# that is not valid UTF-8 joins Claude's decoded view (cd_views()), whose
# `value_raw` holds the U+FFFD bytes the matcher read.
cd_join_inventory <- function(views, key, label, state, matched_line,
                              group_token, reader = "google") {
  n <- length(key)
  value_raw <- vector("list", n)
  lines <- rep(list(integer()), n)
  vk <- paste(label, state, sep = "\r")
  use <- !is.na(state)
  for (u in unique(vk[use])) {
    view <- views$inventories[[u]]
    if (identical(reader, "claude") && !is.null(views$claude[[u]])) {
      view <- views$claude[[u]]
    }
    idx <- which(use & vk == u)
    at <- match(matched_line[idx], view$rules$line)
    value_raw[idx[!is.na(at)]] <- view$rules$value_raw[at[!is.na(at)]]
    token <- ascii_lower(group_token[idx])
    for (t in unique(token[!is.na(token)])) {
      hit <- vapply(view$units$tokens, function(k) t %in% k, logical(1L))
      # Units are in first-appearance order; their lines interleave.
      lines[idx[!is.na(token) & token == t]] <- list(
        sort(as.integer(unlist(view$units$lines[hit])))
      )
    }
  }
  list(value_raw = value_raw, lines = lines)
}

# bing's and yandex's `selected_group_lines` (ROBO-clmquwuo, ROBO-yvcpayax):
# the lines of every group of the reader's parse inventory whose start line
# the core's selection for the cell's token names (Policy::PrepareToken's
# selection groups), merged in line order; membership is taken from the core,
# never re-derived from `group_key`. Bing's groups are those of the token's
# own reading (cd_bing_label()). Empty for a cell with no `group_token`
# (a status cell, a declined one, or a selection with no group).
cd_join_selected <- function(views, reader, label, state, token,
                             group_token) {
  n <- length(token)
  lines <- rep(list(integer()), n)
  vk <- paste(label, state, sep = "\r")
  use <- !is.na(state) & !is.na(group_token)
  for (u in unique(vk[use])) {
    idx <- which(use & vk == u)
    for (t in unique(token[idx])) {
      name <- if (reader == "bing") cd_bing_label(t) else reader
      own <- cd_view_set(views, name)[[u]]
      hit <- own$groups$line %in% own$selected[[t]]
      lines[idx[token[idx] == t]] <- list(
        sort(as.integer(unlist(own$groups$lines[hit])))
      )
    }
  }
  lines
}

# --- Derived probes (spec section 6) ------------------------------------------

# Per connected component of the pair plan (cd_components()), the probes
# derived from the `value_raw` of every rule in every Google view (not
# Bing's or Yandex's), and every Claude decoded view
# (`source_reader_view` "claude"), of its documents on either side of a
# pair (cd_probe_forms()),
# reported and compared for that component's documents only
# (cd_walk_cells() evaluates the other versions a change row's decision
# walk reads, for that walk alone). Probes equal to a caller probe are
# dropped, the rest of each component made unique, sorted
# bytewise and cut at `max_probes` (decision (a) of 2026-12-05: one cap
# per component, so the total grows up to components x `max_probes`);
# caller probes never count against the cap. Rows run component by
# component; each derived probe names its component and its first source
# there, in document order, then line. The `dropped` attribute holds each
# component's cut.
cd_derive_probes <- function(probes, docs, plan, views) {
  rp <- plan$reader_pairs
  at <- match(rp$pair_id, plan$pairs$pair_id)
  doc <- c(plan$pairs$from[at], plan$pairs$to[at])
  reader <- c(rp$from_reader, rp$to_reader)
  id <- cd_view_id(views, doc, reader)
  google <- !is.na(id) & endsWith(id, "\rgoogle")
  # Claude's decoded view (cd_views()) derives probes too; a refused claude
  # view has no rules.
  decoded <- !is.na(id) & endsWith(id, "\rclaude") &
    views$vk[doc] %in% names(views$claude)
  sources <- unique(data.frame(
    doc = c(doc[google], doc[decoded]),
    vk = views$vk[c(doc[google], doc[decoded])],
    set = rep(c("google", "claude"), c(sum(google), sum(decoded))),
    stringsAsFactors = FALSE
  ))
  sources <- sources[order(sources$doc, sources$set == "claude"), ,
                     drop = FALSE]
  # The inventory lists each view's rules in line order.
  rules <- lapply(seq_len(nrow(sources)), function(s) {
    set <- if (sources$set[[s]] == "claude") "claude" else "inventories"
    views[[set]][[sources$vk[[s]]]]$rules
  })
  # Each distinct value is spelled once. The values are matched as strings,
  # never as environment names, which R limits to 10,000 bytes.
  values <- unlist(lapply(rules, `[[`, "value_raw"), recursive = FALSE)
  key <- vapply(values, cd_hex, character(1L))
  forms <- lapply(values[!duplicated(key)], cd_probe_forms)
  forms <- forms[match(key, unique(key))]
  of <- rep(seq_along(rules),
            vapply(rules, function(r) length(r$value_raw), integer(1L)))
  found <- lapply(seq_along(rules), function(s) {
    r <- rules[[s]]
    per_rule <- forms[of == s]
    list(url = unlist(per_rule, use.names = FALSE),
         line = rep(r$line, lengths(per_rule)))
  })
  url <- as.character(unlist(lapply(found, `[[`, "url"), use.names = FALSE))
  line <- as.integer(unlist(lapply(found, `[[`, "line"), use.names = FALSE))
  per_source <- vapply(found, function(f) length(f$url), integer(1L))
  src <- rep(sources$doc, per_source)
  src_view <- rep(sources$set, per_source)
  comp <- plan$component[src]
  # A URL is unique within its component: the same URL derived in two
  # components is a probe of each.
  keep <- !duplicated(paste(comp, url, sep = "\r")) &
    !url %in% cd_probe_target(probes$url)
  url <- url[keep]
  line <- line[keep]
  src <- src[keep]
  src_view <- src_view[keep]
  comp <- comp[keep]
  o <- order(comp, url, method = "radix")
  max_probes <- attr(probes, "max_probes")
  rank <- sequence(rle(comp[o])$lengths)
  kept <- o[rank <= max_probes]
  n_given <- nrow(probes)
  out <- cd_frame(list(
    probe_id = sprintf("probe_%d", seq_len(n_given + length(kept))),
    url = c(probes$url, url[kept]),
    origin = c(probes$origin, rep("derived", length(kept))),
    source_document_id = c(probes$source_document_id,
                           docs$document_id[src[kept]]),
    source_line = c(probes$source_line, line[kept]),
    source_reader_view = c(probes$source_reader_view, src_view[kept]),
    component = c(probes$component, comp[kept])
  ))
  attr(out, "max_probes") <- max_probes
  attr(out, "dropped") <- tabulate(comp[o[rank > max_probes]],
                                   nbins = length(attr(probes, "dropped")))
  out
}

# The probes one rule value derives (spec section 6). Its base: the value
# without one trailing `$`, then without its run of trailing `*`, with a
# leading `/` added when it has none; a value starting `//` also gives its
# single-slash form; an inner `*` is expanded to "" and to "x" (all at once,
# two variants, so a value of many `*` derives no combinatorial list). On
# each base: the base itself (its query kept as written), and on its path
# part (before the first `?`) without one trailing `/`, S: `S`, `S/`, the
# child `S/x`, the sibling prefix `Sx`, and the queries `S?q` and `S/?q`.
# Only forms starting with `/` are probes. An empty value derives none.
# Each form is spelled by cd_probe_spellings().
cd_probe_forms <- function(bytes) {
  if (length(bytes) == 0L) {
    return(character())
  }
  forms <- unlist(lapply(cd_probe_bases(bytes), cd_probe_path_forms),
                  recursive = FALSE)
  forms <- forms[vapply(forms, function(f) {
    length(f) > 0L && f[[1L]] == as.raw(0x2f)
  }, logical(1L))]
  unique(unlist(lapply(forms, cd_probe_spellings), use.names = FALSE))
}

# The bases of cd_probe_forms(): the value without its end marks, its
# single-slash form, and each with every inner `*` expanded.
cd_probe_bases <- function(b) {
  slash <- as.raw(0x2f)
  star <- as.raw(0x2a)
  if (b[[length(b)]] == as.raw(0x24)) {
    b <- b[-length(b)]
  }
  while (length(b) > 0L && b[[length(b)]] == star) {
    b <- b[-length(b)]
  }
  if (length(b) == 0L || b[[1L]] != slash) {
    b <- c(slash, b)
  }
  bases <- list(b)
  if (length(b) > 1L && b[[2L]] == slash) {
    lead <- which(b != slash)
    bases <- c(bases, list(
      if (length(lead) == 0L) slash else c(slash, b[lead[[1L]]:length(b)])
    ))
  }
  unlist(lapply(bases, function(v) {
    inner <- v == star
    if (any(inner)) {
      list(v[!inner], replace(v, inner, as.raw(0x78)))
    } else {
      list(v)
    }
  }), recursive = FALSE)
}

# One base of cd_probe_forms(), and the forms on its path part.
cd_probe_path_forms <- function(v) {
  slash <- as.raw(0x2f)
  x <- as.raw(0x78)
  q <- charToRaw("?q")
  query <- match(as.raw(0x3f), v)
  s <- if (is.na(query)) v else v[seq_len(query - 1L)]
  if (length(s) > 0L && s[[length(s)]] == slash) {
    s <- s[-length(s)]
  }
  list(v, s, c(s, slash), c(s, slash, x), c(s, x), c(s, q), c(s, slash, q))
}

# A derived probe's spellings (spec section 8: witnesses in both): the
# bytes as written, and with every byte outside printable ASCII, space
# included, as an uppercase `%XX` escape. Bytes that are not valid UTF-8, or
# hold an ASCII control, are spelled escaped only, since a probe is a
# character string.
cd_probe_spellings <- function(bytes) {
  code <- as.integer(bytes)
  escape <- code >= 0x80L | code <= 0x20L | code == 0x7fL
  if (!any(escape)) {
    return(rawToChar(bytes))
  }
  parts <- character(length(code))
  parts[!escape] <- vapply(bytes[!escape], rawToChar, character(1L))
  parts[escape] <- sprintf("%%%02X", code[escape])
  escaped <- paste(parts, collapse = "")
  if (any(code < 0x20L | code == 0x7fL)) {
    return(escaped)
  }
  text <- rawToChar(bytes)
  if (!validUTF8(text)) {
    return(escaped)
  }
  Encoding(text) <- "UTF-8"
  c(text, escaped)
}

# --- Rules level (spec section 9, unit 4) -------------------------------------

# The reader view of each cd_view_id().
cd_id_view <- function(id) {
  sub("^.*\r", "", id)
}

# One view's rules, units and non-access lines as sets, as the change tables
# compare them: each `rule_id` once (a duplicated line is no change), with
# every line it sits on and its unit's agent multiset; each non-access line
# once by its exact (type, name, value).
cd_view_summary <- function(views, id) {
  vk <- sub("\r[^\r]*$", "", id)
  # NULL, so empty, where claude refuses the host.
  inv <- cd_view_set(views, cd_id_view(id))[[vk]]
  if (is.null(inv)) {
    inv <- cd_empty_view()
  }
  r <- inv$rules
  ids <- unique(r$rule_id)
  first <- match(ids, r$rule_id)
  units <- inv$units
  rules <- list(
    rule_id = ids, rule_key = r$rule_key[first],
    group_key = r$group_key[first], type = r$type[first],
    value_raw = r$value_raw[first],
    lines = unname(split(as.integer(r$line), factor(r$rule_id, levels = ids)))
  )
  rules$agents_key <- units$agents_key[match(rules$group_key,
                                             units$group_key)]
  o <- inv$other
  key <- paste(o$type, vapply(o$name_raw, cd_hex, character(1L)),
               vapply(o$value_raw, cd_hex, character(1L)), sep = "\r")
  keys <- unique(key)
  at <- match(keys, key)
  other <- list(
    key = keys, type = o$type[at], name_raw = o$name_raw[at],
    value_raw = o$value_raw[at],
    lines = unname(split(as.integer(o$line), factor(key, levels = keys)))
  )
  list(rules = rules, units = units, other = other)
}

cd_rule_change_proto <- list(
  change = character(), rule_key = character(), from_rule_id = character(),
  to_rule_id = character(), type = character(), value_raw = list(),
  from_group_key = character(), to_group_key = character(),
  from_lines = list(), to_lines = list()
)

cd_group_change_proto <- list(
  change = character(), group_key = character(), from_group_agents = list(),
  to_group_agents = list(), from_lines = list(), to_lines = list()
)

cd_other_change_proto <- list(
  change = character(), type = character(), name_raw = list(),
  value_raw = list(), from_lines = list(), to_lines = list()
)

# Per change row, `a[fi]` where the row has a `from` side, else `b[ti]`,
# typed as the columns are even when there is no row (ifelse() would type
# an empty result logical).
cd_pick <- function(a, fi, b, ti) {
  out <- b[ti]
  from <- !is.na(fi)
  out[from] <- a[fi[from]]
  out
}

# Rank of each element among the equal ones before it, from 1.
cd_rank_within <- function(x) {
  out <- integer(length(x))
  for (idx in split(seq_along(x), x)) {
    out[idx] <- seq_along(idx)
  }
  out
}

# The rule changes from view summary `a` to `b` (spec section 5): a
# `rule_id` only on one side is `removed` or `added`; a removed and an added
# `rule_id` of the same `rule_key` pair one-to-one, in `group_key` order, as
# `moved`; a `rule_id` on both sides whose unit's raw agent multiset differs
# is `agents_changed`. Reordering within unchanged membership changes no
# `rule_id`, so it is no change.
cd_rule_diff <- function(a, b) {
  ra <- a$rules
  rb <- b$rules
  rem <- which(!ra$rule_id %in% rb$rule_id)
  add <- which(!rb$rule_id %in% ra$rule_id)
  rem <- rem[order(ra$rule_key[rem], ra$group_key[rem], method = "radix")]
  add <- add[order(rb$rule_key[add], rb$group_key[add], method = "radix")]
  hit <- match(
    paste(ra$rule_key[rem], cd_rank_within(ra$rule_key[rem]), sep = "\r"),
    paste(rb$rule_key[add], cd_rank_within(rb$rule_key[add]), sep = "\r")
  )
  moved_from <- rem[!is.na(hit)]
  moved_to <- add[hit[!is.na(hit)]]
  rem <- rem[is.na(hit)]
  add <- setdiff(add, moved_to)
  both <- intersect(ra$rule_id, rb$rule_id)
  ia <- match(both, ra$rule_id)
  ib <- match(both, rb$rule_id)
  changed <- cd_differs(ra$agents_key[ia], rb$agents_key[ib])
  ia <- ia[changed]
  ib <- ib[changed]
  none <- function(k) rep(NA_integer_, k)
  fi <- c(rem, none(length(add)), moved_from, ia)
  ti <- c(none(length(rem)), add, moved_to, ib)
  pick <- function(col) cd_pick(ra[[col]], fi, rb[[col]], ti)
  list(
    change = rep(c("removed", "added", "moved", "agents_changed"),
                 c(length(rem), length(add), length(moved_from),
                   length(ia))),
    rule_key = pick("rule_key"),
    from_rule_id = ra$rule_id[fi], to_rule_id = rb$rule_id[ti],
    type = pick("type"), value_raw = pick("value_raw"),
    from_group_key = ra$group_key[fi], to_group_key = rb$group_key[ti],
    from_lines = ra$lines[fi], to_lines = rb$lines[ti]
  )
}

# The group changes from `a` to `b`: units (groups merged by `group_key`)
# added, removed, or with a changed raw agent multiset.
cd_group_diff <- function(a, b) {
  ua <- a$units
  ub <- b$units
  rem <- which(!ua$group_key %in% ub$group_key)
  add <- which(!ub$group_key %in% ua$group_key)
  both <- intersect(ua$group_key, ub$group_key)
  ia <- match(both, ua$group_key)
  ib <- match(both, ub$group_key)
  changed <- ua$agents_key[ia] != ub$agents_key[ib]
  ia <- ia[changed]
  ib <- ib[changed]
  fi <- c(rem, rep(NA_integer_, length(add)), ia)
  ti <- c(rep(NA_integer_, length(rem)), add, ib)
  list(
    change = rep(c("removed", "added", "agents_changed"),
                 c(length(rem), length(add), length(ia))),
    group_key = cd_pick(ua$group_key, fi, ub$group_key, ti),
    from_group_agents = ua$agents[fi], to_group_agents = ub$agents[ti],
    from_lines = ua$lines[fi], to_lines = ub$lines[ti]
  )
}

# The non-access line changes from `a` to `b`: a line's exact (type, name,
# value) on one side only, order-independent.
cd_other_diff <- function(a, b) {
  oa <- a$other
  ob <- b$other
  rem <- which(!oa$key %in% ob$key)
  add <- which(!ob$key %in% oa$key)
  fi <- c(rem, rep(NA_integer_, length(add)))
  ti <- c(rep(NA_integer_, length(rem)), add)
  list(
    change = rep(c("removed", "added"), c(length(rem), length(add))),
    type = cd_pick(oa$type, fi, ob$type, ti),
    name_raw = cd_pick(oa$name_raw, fi, ob$name_raw, ti),
    value_raw = cd_pick(oa$value_raw, fi, ob$value_raw, ti),
    from_lines = oa$lines[fi], to_lines = ob$lines[ti]
  )
}

# The `rules` and `other_lines` tables, per distinct (view key, document
# `capture_state`) in document order: Google's rows where a requested
# reader reads that view for one of its documents, then those of each Bing
# reading where bing does, then Yandex's, then Claude's decoded view's where
# claude reads one (a body that is not valid UTF-8, ROBO-gjhhpmaf), then one
# placeholder row per waiting reader, its `status` the reader's
# `not_available: <reason>`. A refused claude view and a view no
# reader evaluates have no row.
# `capture_state` is the documents' own (spec section 5), so a `file` row
# reads "unknown" as `documents` does; the view key folds it into
# "complete" as the cells' key does.
cd_view_tables <- function(views) {
  labeled <- which(!is.na(views$vk))
  reads <- cd_view_reads(views)
  row_key <- paste(views$vk, views$capture_state, sep = "\r")
  first <- labeled[!duplicated(row_key[labeled])]
  waiting <- intersect(views$readers, cd_waiting_readers)
  cells <- parse_inventory_waiting_v1()[waiting]
  w <- length(waiting)
  rule_parts <- list()
  other_parts <- list()
  for (i in first) {
    u <- views$vk[[i]]
    label <- sub("\r.*$", "", u)
    state <- views$capture_state[[i]]
    lead <- function(k, view, status) {
      list(body_label = rep(label, k), capture_state = rep(state, k),
           reader_view = view, status = status)
    }
    same <- row_key == row_key[[i]]
    for (v in names(reads)) {
      shown <- if (any(reads[[v]][same])) cd_view_set(views, v)[[u]]
      if (is.null(shown)) {
        next
      }
      r <- shown$rules
      k <- length(r$line)
      rule_parts[[length(rule_parts) + 1L]] <- c(
        lead(k, rep(v, k), rep("available", k)),
        list(group_id = r$group_id, group_agents = r$group_agents,
             group_key = r$group_key, type = r$type,
             value_raw = r$value_raw, value_matched = r$value_matched,
             line = r$line, rule_key = r$rule_key, rule_id = r$rule_id)
      )
      o <- shown$other
      k <- length(o$line)
      other_parts[[length(other_parts) + 1L]] <- c(
        lead(k, rep(v, k), rep("available", k)),
        list(type = o$type, name_raw = o$name_raw, value_raw = o$value_raw,
             line = o$line)
      )
    }
    if (w > 0L) {
      held <- lead(w, waiting, unname(cells))
      rule_parts[[length(rule_parts) + 1L]] <- c(held, list(
        group_id = rep(NA_integer_, w), group_agents = rep(list(NULL), w),
        group_key = rep(NA_character_, w), type = rep(NA_character_, w),
        value_raw = rep(list(NULL), w), value_matched = rep(NA_character_, w),
        line = rep(NA_integer_, w), rule_key = rep(NA_character_, w),
        rule_id = rep(NA_character_, w)
      ))
      other_parts[[length(other_parts) + 1L]] <- c(held, list(
        type = rep(NA_character_, w), name_raw = rep(list(NULL), w),
        value_raw = rep(list(NULL), w), line = rep(NA_integer_, w)
      ))
    }
  }
  lead_proto <- list(body_label = character(), capture_state = character(),
                     reader_view = character(), status = character())
  rule_proto <- c(lead_proto, list(
    group_id = integer(), group_agents = list(), group_key = character(),
    type = character(), value_raw = list(), value_matched = character(),
    line = integer(), rule_key = character(), rule_id = character()
  ))
  other_proto <- c(lead_proto, list(
    type = character(), name_raw = list(), value_raw = list(),
    line = integer()
  ))
  list(rules = cd_frame(cd_bind_cols(rule_parts, rule_proto)),
       other_lines = cd_frame(cd_bind_cols(other_parts, other_proto)))
}

# Per reader view with rows in cd_view_tables(), in their order, whether a
# requested reader reads each document under it.
cd_view_reads <- function(views) {
  view <- views$view
  under <- function(reader, name) {
    !is.na(view[[reader]]) & view[[reader]] == name
  }
  google <- intersect(views$readers, cd_google_readers)
  reads <- list(google = Reduce(`|`, lapply(google, under, "google"),
                                rep(FALSE, length(views$vk))))
  for (own in c(names(views$bing), intersect("yandex", views$readers))) {
    reads[[own]] <- under(own, own)
  }
  if ("claude" %in% views$readers) {
    # Claude's decoded views; its refused ones have none, so no row.
    reads$claude <- under("claude", "claude") &
      views$vk %in% names(views$claude)
  }
  reads
}

# The comparisons a reader pair makes, as a list of `k`, the reader pair's
# row in `rp`, and the reader, or Bing reading in `labels`, on each side.
# bing against itself compares each reading with the same one, never two
# readings, which would show the crawlers' differences as changes of the
# file (#96); against another reader, each reading with that reader.
cd_viewer_pairs <- function(rp, labels) {
  viewers <- function(reader) if (reader == "bing") labels else reader
  parts <- lapply(seq_len(nrow(rp)), function(k) {
    from <- viewers(rp$from_reader[[k]])
    to <- viewers(rp$to_reader[[k]])
    if (rp$from_reader[[k]] != rp$to_reader[[k]]) {
      n <- length(from)
      from <- rep(from, each = length(to))
      to <- rep(to, n)
    }
    list(k = rep(k, length(from)), from = from, to = to)
  })
  cd_bind_cols(parts, list(k = integer(), from = character(),
                           to = character()))
}

# The rules level: `rules`, `group_changes`, `rule_changes`, `other_lines`
# and `other_line_changes`, and per reader pair its rules `status` and
# `n_rule_changes`. A reader pair is `not_compared` (its count `NA`) when a
# side has no rules view under its reader: its document has no labeled body
# (not `ok`, or a non-2xx policy outcome), or that reader's cells read
# not_evaluated for it (cd_views()), or a side's reader has no inventory
# (the waiting readers: their placeholder views compare nothing).
# Otherwise `compared`. A pair with bing on a side makes one comparison per
# Bing reading (cd_viewer_pairs()), and its count is their sum. Pairs of the
# same two views share one computation.
cd_rules_level <- function(docs, rows, intake, plan, views) {
  tables <- cd_view_tables(views)
  viewers <- cd_viewer_pairs(plan$reader_pairs, names(views$bing))
  rp <- plan$reader_pairs[viewers$k, , drop = FALSE]
  at <- match(rp$pair_id, plan$pairs$pair_id)
  from_doc <- plan$pairs$from[at]
  to_doc <- plan$pairs$to[at]
  vf <- cd_view_id(views, from_doc, viewers$from)
  vt <- cd_view_id(views, to_doc, viewers$to)
  # A waiting reader's placeholder views compare nothing (ROBO-jzwxwgjd).
  waiting <- rp$from_reader %in% cd_waiting_readers |
    rp$to_reader %in% cd_waiting_readers
  status <- rep("compared", nrow(rp))
  status[waiting | is.na(vf) | is.na(vt)] <- "not_compared"
  summaries <- new.env(parent = emptyenv())
  summary_of <- function(id) {
    if (is.null(summaries[[id]])) {
      summaries[[id]] <- cd_view_summary(views, id)
    }
    summaries[[id]]
  }
  diffs <- new.env(parent = emptyenv())
  compared <- which(status == "compared")
  parts <- lapply(compared, function(k) {
    pair <- paste(vf[[k]], vt[[k]], sep = "\n")
    if (is.null(diffs[[pair]])) {
      a <- summary_of(vf[[k]])
      b <- summary_of(vt[[k]])
      diffs[[pair]] <- list(rule = cd_rule_diff(a, b),
                            group = cd_group_diff(a, b),
                            other = cd_other_diff(a, b))
    }
    diffs[[pair]]
  })
  n_rule <- rep(NA_integer_, nrow(plan$reader_pairs))
  count <- vapply(parts, function(p) length(p$rule$change), integer(1L))
  k_of <- viewers$k[compared]
  # rowsum() gives its groups in order, as `k_of` runs.
  n_rule[unique(k_of)] <- as.integer(rowsum(count, k_of))
  frame <- function(name, proto) {
    cols <- cd_bind_cols(lapply(parts, `[[`, name), proto)
    sizes <- vapply(parts, function(p) length(p[[name]]$change), integer(1L))
    k <- rep(compared, sizes)
    c(list(pair_id = rp$pair_id[k],
           from_document_id = docs$document_id[from_doc[k]],
           to_document_id = docs$document_id[to_doc[k]],
           from_reader = rp$from_reader[k], to_reader = rp$to_reader[k],
           from_reader_view = cd_id_view(vf[k]),
           to_reader_view = cd_id_view(vt[k])),
      cols, list(.k = k))
  }
  rule <- frame("rule", cd_rule_change_proto)
  group <- frame("group", cd_group_change_proto)
  other <- frame("other", cd_other_change_proto)
  # A unit's state in a version is its presence alone (spec section 5:
  # TRUE when the `rule_id` was present earlier, then absent); its agents
  # play no part.
  present_in <- function(table) {
    function(id) {
      s <- summary_of(id)[[table]]
      if (table == "rules") s$rule_id else s$group_key
    }
  }
  # A removed rule or group is absent on the `to` side, so nothing of it
  # returns there (spec section 5: present earlier, then absent, now back).
  rule$returning <- cd_view_returning(
    docs, rows, intake, views, to_doc[rule$.k], viewers$to[rule$.k],
    rule$to_rule_id, present_in("rules"), rule$change == "removed"
  )
  group$returning <- cd_view_returning(
    docs, rows, intake, views, to_doc[group$.k], viewers$to[group$.k],
    group$group_key, present_in("units"), group$change == "removed"
  )
  drop_k <- function(x) cd_frame(x[names(x) != ".k"])
  list(
    rules = tables$rules, group_changes = drop_k(group),
    rule_changes = drop_k(rule), other_lines = tables$other_lines,
    other_line_changes = drop_k(other),
    # Every Bing reading of a pair has a view, or none does.
    status = status[match(seq_along(n_rule), viewers$k)],
    n_rule_changes = n_rule
  )
}

# `returning` of each group or rule change row's `to` side (spec section 5):
# within the `to` document's set and scope, in `order`, under its reader,
# the walk cd_returning_walk() makes for `body_returning`, over the unit's
# state in each version, "present" or "absent", so a unit present, then
# absent, then present again returns. A version that is not `ok` stays in
# the walk with no state, and one that is not `complete` makes a
# recurrence through it "uncertain". A labeled version whose cells read
# not_evaluated under the reader (declined: no rules view) stays in the
# walk as its own state, "declined", neither present nor absent, as the
# decisions level walks its not_evaluated cells: through a cut it is
# "uncertain", through a complete one (a stored 206) a different version.
# An `ok` 2xx fetch that stored no body stays in the walk with no state, as
# the decisions walk keeps its incomplete status cell; any other `ok`
# version without a label (a non-2xx policy outcome) is passed over, as
# `body_returning` passes it. A row whose unit is `gone`
# (removed: absent on the `to` side) is "FALSE".
# NA for a set and scope whose order is missing or tied. `units_of(id)` gives
# the units present in a view. Each set and scope is laid out once per reader,
# with the versions that hold each unit, and a verdict is worked out only for
# the versions that have a row (#269).
cd_view_returning <- function(docs, rows, intake, views, doc, reader, unit,
                              units_of, gone) {
  out <- rep(NA_character_, length(doc))
  out[gone] <- "FALSE"
  if (all(gone)) {
    return(out)
  }
  group <- cd_groups(docs, rows)
  ord <- cd_column(docs, "order", NA_real_)
  bodyless <- cd_bodyless_2xx(intake)
  by_group <- split(seq_along(group), group)
  live <- which(!gone)
  for (rows_r in split(live, paste(group[doc[live]], reader[live],
                                   sep = "\r"))) {
    i <- rows_r[[1L]]
    m <- by_group[[as.character(group[doc[[i]]])]]
    if (length(m) > 1L && (anyNA(ord[m]) || anyDuplicated(ord[m]) > 0L)) {
      next
    }
    m <- m[order(ord[m])]
    ids <- cd_view_id(views, m, reader[[i]])
    declined <- is.na(ids) & !is.na(views$vk[m])
    walked <- !is.na(ids) | declined | intake$status[m] != "ok" |
      bodyless[m]
    m <- m[walked]
    ids <- ids[walked]
    declined <- declined[walked]
    # The state of a unit that no version holds.
    without <- ifelse(is.na(ids), NA_character_, "absent")
    without[declined] <- "declined"
    capture <- intake$capture_state[m]
    sure <- !is.na(without) & !is.na(capture) & capture == "complete"
    at <- match(doc[rows_r], m)
    asked <- unique(unit[rows_r])
    holders <- cd_unit_holders(ids, asked, units_of)
    of <- match(unit[rows_r], asked)
    # Rows that share the version and the unit share the verdict.
    case <- (of - 1) * length(m) + at
    first <- which(!duplicated(case))
    verdict <- rep(NA_character_, length(first))
    for (j in which(!is.na(without[at[first]]))) {
      k <- at[[first[[j]]]]
      state <- without
      state[holders[[of[[first[[j]]]]]]] <- "present"
      verdict[[j]] <- cd_returning_at(k, state %in% state[[k]], sure)
    }
    out[rows_r] <- verdict[match(case, case[first])]
  }
  out
}

# For each of the `units`, the places in `ids`, views in order, of those that
# hold it. A view that is NA holds none.
cd_unit_holders <- function(ids, units, units_of) {
  known <- which(!is.na(ids))
  held <- lapply(ids[known], units_of)
  split(
    rep(known, lengths(held)),
    factor(match(unlist(held), units), levels = seq_along(units))
  )
}

# `pair_readers` with the rules level: `n_rule_changes` filled (`NA` where
# the rules level did not compare the pair), `n_decision_changes` as the
# decisions level left it (`NA` without it), and `status` as spec section
# 5 defines it, over the levels requested: `not_compared` when no level
# compared the pair (a waiting reader's rules level never does), else
# `partial` when a side's reader has a `not_available` column (the waiting
# readers), else `compared`.
cd_merge_pair_readers <- function(pair_readers, plan, status, n_rule) {
  rp <- plan$reader_pairs
  if (is.null(pair_readers)) {
    pair_readers <- data.frame(
      pair_id = rp$pair_id, from_reader = rp$from_reader,
      to_reader = rp$to_reader,
      n_decision_changes = rep(NA_integer_, nrow(rp)),
      n_rule_changes = n_rule, status = rep("not_compared", nrow(rp)),
      stringsAsFactors = FALSE
    )
  }
  pair_readers$n_rule_changes <- n_rule
  any_level <- pair_readers$status != "not_compared" |
    status != "not_compared"
  waiting <- rp$from_reader %in% cd_waiting_readers |
    rp$to_reader %in% cd_waiting_readers
  status <- rep("compared", nrow(rp))
  status[waiting] <- "partial"
  status[!any_level] <- "not_compared"
  pair_readers$status <- status
  pair_readers
}
