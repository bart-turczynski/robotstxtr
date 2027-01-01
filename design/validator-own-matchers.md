# Validator rows and the crawlers' own matchers

Status: decided 2026-12-25, for #112, #113, #114, #117 and #120. Code: `R/validate-own-readers.R`.

## The fault

A validator row about a path starts from one reading of the file: Google's groups and Google's matcher. Its text then speaks for every crawler the group names, and through `*` for others. But `robots_evaluate_text_v1()` answers for some crawlers with another reader: Bing's matcher for Bingbot and AdIdxBot, Yandex's for Yandex's crawlers, and readers of their own for ChatGPT-User, Claude-User and GoogleAgent-URLContext. They read some files otherwise, so the evaluator can contradict the row.

Each earlier batch asked one more reader about one more kind of row, and each left the next gap. A correction also dropped the whole row when one crawler differed, though the row was true of the others.

## The rule

**A row speaks only for crawlers whose own reader confirms every sentence about them, and it names those it leaves out.** One step between finding a problem and writing its row applies this.

1. **One table for each file** lists the crawlers with a reader of their own: those the groups name and, for a `*` group, Bingbot and "Yandex's crawlers that follow `*`" where no group names them. For each it holds the reader and the rule lines that reader gives the crawler, and how they differ from those of its groups. AdIdxBot, YandexAdditionalBot and ChatGPT-User never follow `*`.
2. **One function asks.** Each check hands over what its row will say as claims: this path is allowed or blocked, or this line allows or blocks it. "Line 3 blocks `/x`" means that the crawler gets line 3 and that line 3 would block `/x` if it were the only Disallow. Two matchers may count different lines as the deciding one and still agree on that (#120). An empty `Disallow:` counts as an Allow here, as Yandex's matcher lets it win over `Disallow: /`.
3. **The row follows.** Nobody left out: the text as it was. Everybody left out: no row. Some: the row ends with "This holds for 'a' and 'b', but not for 'YandexBot' and Bingbot: the package's matchers for them give another result." Findings that leave out different crawlers get rows of their own.

Three rows need more than that. Where each crawler's query is kept open by an Allow of its own, the row names each Allow with its crawlers (#112). A page-file row whose other line only some of its crawlers have says for whom that line does the same. A row about groups that only Google's cut of a User-agent value merges says only what Google does.

## Which rows

| Rows | How they know |
|---|---|
| `rule_slash_split`, `rule_slash_pair`, `rule_end_anchor_query`, `allow_end_anchor_query`, `rule_query_parameter_valueless`, `allow_reopens_through_query`, `rule_render_resource_blocked`, `rule_prefix_sibling` | the step |
| `wildcard_disallows_not_inherited`, `wildcard_rules_not_inherited`, `allow_reopens_wildcard_disallow`, `allow_all_disallow`, `user_agent_repeated_group` | the table's rule lines: a wildcard row leaves out a crawler that gets a rule of another group, or none of its own; of one that gets only some of its own it speaks as if the group held no others |
| `duplicate_rule`, `disallow_tied_by_allow`, `disallow_tied_for_some`, `allow_opens_for_some`, `allow_index_opens_folder`, `rule_wildcard_length_split`, `empty_disallow_with_full_block`, `rule_regular_expression`, and the `user_agent_*` rows on joined and equal groups | they ask every matcher already, and name matchers |
| `search_crawlers_blocked`, `ai_answers_blocked_training_open` | they read the rules that the reader of each crawler they name gives it |
| all others | they say nothing about what a crawler may fetch, or report a test of one crawler |

A test holds the first two lists against the checks of the package, so a new check has to be put somewhere.

### Spelling warnings

For `accepted_missing_colon` and `accepted_directive_typo`, the question is which readers recognize the line as an Allow, Disallow or User-agent line and which do not. A reader can recognize none of those directives and still end a group at that line. The validator looks up the line in each parse of the original bytes. An empty User-agent line or a rule outside a group still counts if the parser recognizes it. A reader that refuses the file is left out. A file over Google's window keeps the parser-only wording. Neither warning says which group gets a rule or which path it decides. The check is `dev/validator-rows/spelling.R`.

## Asking without reading the whole file each time

Each question gets a small file: a `User-agent` line for the crawler and those of its rule lines, byte for byte and in order, that may match the path. `*` groups are in nearly every file, so reading whole files would cost the square of their size.

- A rule is left out only if it spells out a run of the characters `A-Z a-z 0-9 / - _ .`, outside any `%` escape, that the path does not hold. Escapes that a reader decodes in the path are decoded before.
- The rule lines come from that reader's own parse, so odd field names, missing colons and a byte order mark are settled before.
- A reader that refuses the whole file gives no answer, and a question without an answer changes no row.
- The work limit stays, and with it the `rule_check_stopped` row.

## Limits

Problems are still looked for on Google's reading. One that only another reader has gets no row, but for two kinds that occur in real files and tell an owner something to act on (#235, decided 2026-12-31 on 14,590 distinct robots.txt files of news sites):

- **Claude-User and a last `/`.** `rule_slash_split` says it for the first Disallow and the first Allow that Claude-User reads otherwise, under `*` too, and for patterns such as `/a/*` (`R/validate-slash-claude.R`).
- **Crawlers that never follow `*`.** `wildcard_group_not_obeyed` names those a block of the whole site does not hold for.

The other kinds, with how many files have each, are in a comment on #235.

`empty_disallow_with_full_block` stays silent beside an Allow of every path, also where a longer Disallow of every path wins over it on Google and Bing (`Disallow:`, `Disallow: /*` and `Allow: /`, #248): none of those files has that.

`rule_end_anchor_query` names the Allow that keeps the query open only where that Allow, which decides on Google's reading, does so on the crawler's matcher too. A crawler whose matcher lets another Allow decide is first given the line that closes the query, that other Allow defeats the line, and the row leaves the crawler out: `Disallow: /xab$` with `Allow: /*?*=*$` and `Allow: /*b?*=1` gets no row for YandexBot alone (#155). Nothing said is false, and it takes two wildcard Allows for the same query. Finding the other Allow would mean asking each such crawler's matcher once more per Allow, inside the work limit.

`rule_slash_split` gives no row for `Disallow: /a`, `Allow: /a/index.html` and `Allow: /a/` (#155). Google's matcher reads the Allow of an index page as `Allow: /a/$` too, which is longer than `Allow: /a/` and decides `/a/`, and the check speaks only of rules that decide their own path. Counting both Allows as one was tried and gave rows that were not true: beside `Disallow: /a/$` only the Allow of the index page opens `/a/`, and where another group holds the folder's Allow first, the later line does nothing.

## The check

A script, `dev/validator-rows/rows.R`, writes random small files, takes the claims out of the finished text, and puts them to `robots_evaluate_text_v1()` on the whole file, for each crawler the row names or covers. It reports a claim contradicted, a crawler left out that confirms everything, and a rule that should have a row and has none. `faults.R` beside it puts mistakes into the code, a row that is gone among them, and tells whether the script notices.

## Rejected

- **No row when any reader differs.** Simpler, but one odd rule would then hide true findings for everyone else.
- **"On Google" before every such row.** True, but it hides that the row also holds for the other crawlers named.
- **Running each check once per reader.** It would also find what only Bing or Yandex do, at several times the cost and with several rows for one line.
