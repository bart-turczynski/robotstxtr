# Tester coverage of the intent-trap shapes

Status: decided 2026-12-25 (#12). Yandex's answers were filled in on 2027-01-01 (#74). Bing's scheduled units have been
captured since then, and their answers are still to be filled in (#81). An intent trap is a robots.txt whose author means
one thing and an engine may read as another. This page lists 130 pairs of such a file and a URL path, grouped by shape. For each it says what
Bing Webmaster Tools' robots.txt Tester and Yandex Webmaster's robots.txt analysis have answered, or will be asked,
or why they are not asked. A tester's reading of a pasted file is not crawler behavior. There are three outcomes:

- **Answered**: the tester was given this shape, or a file that settles the same question. The dates are capture dates
  in UTC. No library changes on one date alone: two that agree are needed.
- **Scheduled**: a frozen plan holds this shape, or a file that settles the same question. The plans were frozen on
  2026-12-25, and each runs on two dates. Only Bing cells still say this.
- **Not asked**: no answer would tell us anything new, or the tester cannot take the file. The reason is given.

| Engine | Answered | Scheduled | Not asked | Pairs |
|---|---:|---:|---:|---:|
| Bing | 13 | 23 | 94 | 130 |
| Yandex | 24 | 0 | 106 | 130 |

## How to read the tables

`x` is the tested crawler (`bingbot` or `Yandex`), `other` is another crawler, and all paths are made up. Where no
`User-agent` line is shown, it is `*` or `x`. "Pairs" counts the pairs in a row; they all share its outcome. "Our
backend" is robotstxtr's `bing` or `yandex` backend (robotstxtbing 0.5.0, robotstxtyandex 0.6.0). What it answers is the
library's prediction, not the engine's answer.

- **Bing sources** are observation sets in robotstxt-cpp-bing, `corpus/observations/<set>/`. A set whose name ends in
  `-rep-v1` is the second date of the set without `-rep`.
- **Yandex sources** are files in robotstxtyandex, `corpus/observations/`. The file name starts with the date and the
  name given here. All of them passed an independent review. A name `tw-b-…` is a case of the plans
  `ydx-three-way-split-a-v1` and `-b-v1` in `corpus/plans/`: its `variant_id` there leads to the `body_id`, which is in the
  file name. These files use the group `*`. Where a cell gives one date, the answer has no second date.
- **Scheduled units** (Bing) are in `bingbot-index-form-v1` in the first table and in `bingbot-directive-forms-v1` in the
  others, unless the cell names another plan.

Five reasons come back often:

- **R1**: Yandex shows no index shortcut (first and third row of the first table, two dates each), so there is no limit
  of it to measure. These pairs themselves were not tested.
- **R2**: a finer limit of Bing's index shortcut. It matters only if the scheduled units show a shortcut that reaches
  other file names or directories, and then needs its own plan.
- **R3**: ordinary longest-rule matching. Google's matcher and both backends agree, and no open question rests on it.
- **R4**: the Yandex tester ignored `Disallow /a` with no colon, and `Disallow-extra:` (both on 2026-07-15 and
  2026-07-17, `ydx-parser-missing-colon`, `ydx-parser-directive-suffix`, and again on 2026-12-27 and 2026-12-30,
  `tw-b-03202`, `tw-b-03192`). So neither way to split this line gives a
  rule. No line with a late colon was pasted itself.
- **R5**: every reading we know of allows the path, so the answer would separate nothing.

## Index pages (71 pairs)

The trap: under `Disallow: /`, Google's matcher reads `Allow: /index.html` as an `Allow` for `/` too.

| Shape | Pairs | Bing | Yandex |
|---|---:|---|---|
| `Disallow: /`, `Allow: /index.html`; URL `/` | 1 | Answered: allowed, 2026-12-17 and 2026-12-19 (`three-way-split-a-v1`, `-rep-v1`, `tw-b-03089`, group `*`). Our backend blocks it: #81 | Answered: prohibited, 2026-12-27 and 2026-12-30 (`tw-b-03089`, group `*`), and 2026-07-12 (`ydx-14-yandex-r2`, group `Yandex`) |
| The same, in a group that names AdIdxBot (Bing) or Yandex | 1 | Scheduled: `adidxbot-index-form-v1` / `named-root` | Answered: prohibited, 2026-07-12 (`ydx-14-yandex-r2`) |
| `Disallow: /`, `Allow: /index.htm`; URL `/` | 1 | Scheduled: `index-htm` | Answered: prohibited, 2026-12-27 and 2026-12-30 (`ydx-shape-allow-index-htm`) |
| `Disallow: /`, `Allow: /other.html`; URL `/` | 1 | Scheduled: `star-other-html` | Not asked: R1 |
| `Disallow: /`, `Allow: /index.html`; URL `/?q=1` | 1 | Scheduled: `named-query` | Not asked: R1 |
| `Disallow: /index.html` alone; URL `/` | 1 | Scheduled: `index-deny` | Not asked: R1 |
| `Disallow: /`, `Allow: /d/index.html`; URL `/d/` | 2 | Scheduled: `dir-slash` | Not asked: R1 |
| The same rules; URL `/d` | 1 | Scheduled: `dir-bare` | Not asked: R1 |
| Another ending in a directory (`index.htm`, `index.htmXYZ`, `index.html.bak`, `index.html$`, `index.htm%2Fchild`, `index.htm?x=1`); URL `/d/` | 11 | Not asked: R2. `index-htm`, `index-bak` and `index-anchor` ask three endings at the root | Not asked: R1 |
| A near miss (`Index.html`, `index.ht`, `index.htm/child`, `index.html/`); URL `/d/` | 4 | Not asked: R2. `index-upper` asks letter case at the root | Not asked: R1 |
| A query on the directory (`/d/?q=1`, `/d/?`), or the last `/` inside the rule's query | 9 | Not asked: R2. `named-query` asks a query at the root | Not asked: R1 |
| A neighbor (`/d/x`, `/d/else/`), or `/d` with another ending in the rule | 10 | Not asked: R2. `named-other` asks a neighbor at the root | Not asked: R1 |
| `Allow: /a/b/index.html`; URL `/a/b/` or `/a/` | 2 | Not asked: R2 | Not asked: R1 |
| A closer rival, `Disallow: /d/` or `Disallow: /d/*$` | 2 | Not asked: R2. `dir-own` and `rival-star-anchor` ask near forms | Not asked: R1 |
| A `Disallow` alone for the index page; URL is its directory (one at the root, `index.htm`) | 6 | Not asked: R2. `index-deny` asks it with `/index.html` | Not asked: R1 |
| The URL is the index page itself, or `Allow: /d/` covers it | 18 | Not asked: R3 | Not asked: R3 |

## Late colons and very long lines (21 pairs)

The trap: a colon that is missing after `Disallow` but stands later in the line. Google splits at that colon.

| Shape | Pairs | Bing | Yandex |
|---|---:|---|---|
| `Disallow /a:/b`; URL `/b` | 1 | Scheduled: `colon-after` | Not asked: R4 |
| The same line; URL `/a:/b` | 1 | Scheduled: `colon-whole` | Not asked: R4 |
| The same line; URL `/a` | 1 | Not asked: R5 | Not asked: R4 |
| `Disallow /a : /b`; URL `/a` or `/b` | 2 | Not asked: the two units above put the same question | Not asked: R4 |
| The same line with over 16,000 spaces before the colon, around the length where Google cuts a line | 10 | Not asked: the Tester is not calibrated for very long files (robotstxt-cpp-bing, `docs/TESTER_CAPABILITY_BOUNDARY.md`). It needs a served file | Not asked: R4, cut or not |
| Controls with a colon in place, `Disallow: /a:/b` and `Disallow: /b` | 6 | Not asked: R3 | Not asked: R3 |

## Field names that start like a rule (12 pairs)

| Shape | Pairs | Bing | Yandex |
|---|---:|---|---|
| `DisallowAITraining: /`; two URLs | 2 | Answered: obeyed as `Disallow`, 2026-12-12 and 2026-12-15 (`bingbot-field-names-v1`, `-rep-v1`) | Answered: ignored, 2026-12-27 and 2026-12-30 (`tw-b-02411`, `tw-b-02964`) |
| `Disallow: /`, `AllowAITraining: /t/`; URL `/t/` | 1 | Scheduled: `allow-training` | Answered: prohibited, so the line is ignored, 2026-12-27 and 2026-12-30 (`ydx-shape-allowaitraining`) |
| The same rules; URL `/outside` (control) | 1 | Scheduled: `allow-training-outside` | Answered: prohibited, 2026-12-27 and 2026-12-30 (the same files) |
| `X-Disallow: /`; two URLs | 2 | Answered: ignored, 2026-07-30 and 2026-08-05 (`bingbot-unknown-field-tolerance-v1`, `-rep-v1`) | Answered: ignored, 2026-07-17 (`ydx-parser-directive-prefix`) |
| `NoAI: /`; two URLs | 2 | Not asked: the Tester ignored `X-Disallow:` and `Foobar:` on two dates each, and this name is no closer to a rule | Not asked: the tester ignored `X-Disallow:` and `Disallow-extra:` |
| Controls with `Disallow: /`, alone or with `Allow: /t/` | 4 | Not asked: R3 | Not asked: R3 |

## A line between two `User-agent` lines (11 pairs)

The file is `User-agent: x`, the line, `User-agent: other`, `Disallow: /a`; URL `/a`. "Ends the group" means that `x`
does not get the rule, so the path is allowed. On Google none of these lines ends it.

| Line between | Pairs | Bing | Yandex |
|---|---:|---|---|
| None (control) | 1 | Scheduled: `stack-held` | Answered: prohibited, 2026-07-23 and 2026-11-24 (`ydx-sgb-baseline-none`) |
| `Sitemap:` | 1 | Answered: ends the group, by 2026-07-23 and on 2026-08-15 (`bingbot-stacked-ctl-v1`, `-rep-v1`) | Answered: ends the group, 2026-07-23 (`ydx-sgb-sitemap`), 2026-12-27 and 2026-12-30 (`tw-b-03477`) |
| `Crawl-delay:` | 1 | Answered: ends the group (the same sets) | Answered: ends the group, 2026-07-23, 2026-11-24 and 2026-11-30 (`ydx-sgb-crawl-delay-valid`, `ydx-y5-stack-ended-by-non-agent-line`) |
| A made-up field (`X-Unknown: foo`) | 1 | Answered: ends the group (the same sets, with `Foobar: baz`). `stack-ended` asks `X-Unknown` too | Answered: ends the group, 2026-07-23 (`ydx-sgb-unknown-field`), 2026-12-27 and 2026-12-30 (`tw-b-03479`), all with `Foobar: baz` |
| `Clean-param:` | 1 | Answered: ends the group, 2026-12-18 and 2026-12-27, four forms (`three-way-split-b-v1`, `-rep-v1`, `tw-b-03457`, `tw-b-03459`, `tw-b-03461`, `tw-b-03463`) | Answered: ends the group, 2026-07-23 (`ydx-sgb-clean-param-valid`, `-path`), 2026-12-27 and 2026-12-30, four forms (`tw-b-03457`, `tw-b-03459`, `tw-b-03461`, `tw-b-03463`) |
| `Host:` | 1 | Scheduled: `stack-ended` | Answered: ends the group, 2026-07-23 (`ydx-sgb-host`) |
| `Content-Signal:` | 1 | Scheduled: `stack-ended` | Answered: ends the group, 2026-12-27 and 2026-12-30 (`ydx-shape-ai-token-content-signal`, with the token's name for `other`) |
| `License:`, `Request-rate:` or `Noindex:` | 3 | Scheduled: `stack-ended` | Not asked: every line with a field name tried so far ends the group, and so do blank lines and comments |
| Six such groups in one file, one per name | 1 | Scheduled: `stack-ended` | Not asked: the same reason |

None of the 130 pairs has a line with no colon here, but both testers were asked about such lines. On 2026-12-27 and
2026-12-30 Yandex's kept the group across five of them (`tw-b-02358`, `tw-b-02879`, `tw-b-02881`, `tw-b-02883`,
`tw-b-02884`), and our backend does too. On
2026-12-12 and 2026-12-16 the Tester kept the group across a bare unknown word (`Foobar`) and ended it at `Crawl-delay 5`
(`bingbot-stack-names-v1`, `adidxbot-stack-names-v1`, both with `-rep-v1`), and our
backend has followed since robotstxtbing 0.5.0 (#76).

## An AI-training token after a `*` line (9 pairs)

The file is `User-agent: *`, the line, `User-agent: __usage_ai-training`, `Disallow: /`; URL `/`. The trap: if the two
names share a group, an opt-out from AI training blocks every crawler.

| Line between | Pairs | Bing | Yandex |
|---|---:|---|---|
| None | 1 | Scheduled: `token-adjacent` | Answered: prohibited, so the two names share the group, 2026-12-27 and 2026-12-30 (`ydx-shape-ai-token-adjacent`) |
| `Content-Signal:` | 1 | Scheduled: `token-signal` | Answered: allowed, so the line ends the group, 2026-12-27 and 2026-12-30 (`ydx-shape-ai-token-content-signal`) |
| A blank line, a comment, or both | 3 | Not asked: these lines keep the group (by 2026-07-23 and on 2026-08-15, `bingbot-stacked-ctl-v1`, `-rep-v1`), so `token-adjacent` answers it | Not asked: these lines end the group (2026-11-24 and 2026-11-30, `ydx-y5-stack-ended-by-non-agent-line`), and the two rows above show that the token is read like any other name |
| `Sitemap:` or `Crawl-delay:` | 2 | Not asked: these lines end the group (table above). The two units above ask about the token | Not asked: these lines end the group (table above), and the token is read like any other name |
| `Allow: /` in the `*` group | 1 | Not asked: R5 | Not asked: R5 |
| No `*` line, only the token's group | 1 | Not asked: R5 | Not asked: R5 |

## Groups and empty values (4 pairs)

| Shape | Pairs | Bing | Yandex |
|---|---:|---|---|
| Two `*` groups, the first with an empty `Disallow:`, the second with `Disallow: /` | 1 | Answered: blocked, so the groups merge, 2026-12-17 and 2026-12-19 (`three-way-split-a-v1`, `-rep-v1`, `tw-b-03078`) | Answered: allowed, so the empty `Disallow:` opens both groups, 2026-12-27 and 2026-12-30 (`tw-b-03076`, `tw-b-03078`). In one group both orders are allowed (2026-07-12, `ydx-11-yandex`, `ydx-12-yandex`; 2026-12-27 and 2026-12-30, `tw-b-03079`, `tw-b-03082`) |
| `User-agent: *`, `Disallow: /a`, an empty `User-agent:`, `Disallow: /b`; URL `/b` | 1 | Scheduled: `empty-agent-b` | Answered: allowed, so the empty line ends the group, 2026-12-27 and 2026-12-30 (`ydx-shape-empty-agent-after-rule`) |
| The same file; URL `/a` (control) | 1 | Scheduled: `empty-agent-a` | Answered: prohibited, 2026-12-27 and 2026-12-30 (the same files) |
| The same file with `User-agent: other` in place of the empty line; URL `/b` | 1 | Answered: the name starts a new group, 2026-08-07 and 2026-08-09 (`bingbot-unknown-field-tolerance-s2-v1`, `-rep-v1`) | Answered: the name starts a new group, 2026-07-23 (`ydx-sgb-disallow-split`) |

## Rule length (2 pairs)

| Shape | Pairs | Bing | Yandex |
|---|---:|---|---|
| `Disallow: /p`, `Allow: /p` | 1 | Answered: allowed, 2026-07-22 and 2026-07-23 (`bingbot-winner-v1`, `-rep-v1`) | Answered: allowed, 2026-07-12, 2026-07-16 and 2026-07-17 (`ydx-05-yandex`, `ydx-wildcard-specificity-matrix-v1`) |
| `Disallow: /p*`, `Allow: /p` | 1 | Answered: `*` counts as length, so the `Disallow` wins. Inside a rule: 2026-11-30 and 2026-12-02 (`bingbot-deferred-cells-v1`, `-rep-v1`). At its end: 2026-12-17 and 2026-12-19 (`three-way-split-a-v1`, `-rep-v1`, `tw-b-03242`) | Answered by a near form: a final `*` adds no length, so `Disallow: /x/ab*` beat `Allow: /x/a**`, 2026-07-16 and 2026-07-17 (`ydx-wildcard-specificity-matrix-v1`), 2026-12-27 and 2026-12-30 (`tw-b-03242`). By that rule these two tie and `Allow` wins; the pair itself was not pasted |

## What Yandex's answers changed

For these pairs, nothing. On both dates the tester gave the answer of our `yandex` backend on all 11 pairs that had been
scheduled, and on the repeats. In the tester, `Allow: /index.htm` doesn't open `/`, `DisallowAITraining` and
`AllowAITraining` are no rules, and an empty `Disallow:` in the first `*` group cancels the `Disallow: /` of the second.
The `Disallow: /` below an AI-training token applies to Yandex when the token's line directly follows `User-agent: *`, and
does not when `Content-Signal` stands between them.

## What a scheduled Bing answer would change

The same answer as our backend's, on both dates: record the dates, change nothing. Otherwise:

- **Index pages, Bing.** `star-other-html` allowed: this is no index rule, and a new plan has to ask what the `Allow`
  does. If it and `star-other` are disallowed and the known answer repeats, that supports the narrowest rule: in a `*`
  group, `Allow: /index.html` opens `/`. Each wider form (query, directory, other ending, AdIdxBot) needs its own allow.
  `index-deny` disallowed: the Tester reads `/` as `/index.html` for a `Disallow` too.
- **Late colon, Bing.** One path disallowed shows where the Tester splits the line. Our backend allows both.
- **`AllowAITraining`.** Allowed, with `/outside` disallowed: the line is an `Allow`, and our backend blocks too much.
- **`stack-ended`, Bing.** Disallowed: the cited rule names a line that does not end the group. Only the longest such
  rule is cited, so the shorter ones stay open.
- **AI-training token.** With `Content-Signal` between, disallowed means that the opt-out blocks every crawler, and our
  backend is wrong to allow. If the file with nothing between is allowed, the token never shared the `*` group, and
  the other file says nothing about `Content-Signal`.
- **Empty `User-agent:` after a rule.** `/b` allowed contradicts our backend.

## What is left

Only Bing's cells. Both dates of their plans are in (2026-12-28 and 2026-12-29, sets `bingbot-index-form-v1`,
`adidxbot-index-form-v1` and `bingbot-directive-forms-v1`, each with `-rep-v1`). Replace "Scheduled" here with the answer,
its dates and its source (#81). Give each disagreement with a backend its own issue; a capture alone changes no library.
Then update the Bing side of classes 1b (the AI-training token), 12 (the empty `User-agent:`) and 13 (`AllowAITraining`)
of [engine-disagreements.md](engine-disagreements.md), and class 1 if `stack-ended` names a line.
