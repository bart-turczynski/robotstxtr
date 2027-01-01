# Tester coverage of the intent-trap shapes

Status: decided 2026-12-25 (#12). Both engines' answers to the units scheduled then were filled in on 2027-01-01 (#74).
An intent trap is a robots.txt whose author means one thing and an engine may read as another. This page lists 130
pairs of such a file and a URL path, grouped by shape. For each it says what Bing Webmaster Tools' robots.txt Tester
and Yandex Webmaster's robots.txt analysis have answered, or why they were not asked. A tester's reading of a pasted
file is not crawler behavior. There are two outcomes:

- **Answered**: the tester was given this shape, or a file that settles the same question. The dates are capture dates
  in UTC. No library changes on one date alone: two that agree are needed.
- **Not asked**: no answer would tell us anything new, or the tester cannot take the file. The reason is given.

| Engine | Answered | Not asked | Pairs |
|---|---:|---:|---:|
| Bing | 39 | 91 | 130 |
| Yandex | 24 | 106 | 130 |

## How to read the tables

`x` is the tested crawler (`bingbot` or `Yandex`), `other` is another crawler, and all paths are made up. Where no
`User-agent` line is shown, it is `*` or `x`. "Pairs" counts the pairs in a row; they all share its outcome. "Our
backend" is robotstxtr's `bing` or `yandex` backend (robotstxtbing 0.5.0, robotstxtyandex 0.6.0). What it answers is the
library's prediction, not the engine's answer.

- **Bing sources** are observation sets in robotstxt-cpp-bing, `corpus/observations/<set>/`. A set whose name ends in
  `-rep-v1` is the second date of the set without `-rep`. Most of the newest answers come from a few sets, which the
  tables name by letter. Each passed an independent review and has two dates with the same answers:
  - **I**: `bingbot-index-form-v1`, `-rep-v1`, 2026-12-28 and 2026-12-29;
  - **IA**: `adidxbot-index-form-v1`, `-rep-v1`, the same dates;
  - **J**: `bingbot-index-rule-v1`, `-rep-v1`, 2026-12-30 and 2026-12-31;
  - **D**: `bingbot-directive-forms-v1`, `-rep-v1`, 2026-12-28 and 2026-12-29.
- **Yandex sources** are files in robotstxtyandex, `corpus/observations/`. The file name starts with the date and the
  name given here. All of them passed an independent review. A name `tw-b-…` is a case of the plans
  `ydx-three-way-split-a-v1` and `-b-v1` in `corpus/plans/`: its `variant_id` there leads to the `body_id`, which is in the
  file name. These files use the group `*`. Where a cell gives one date, the answer has no second date.

Five reasons come back often:

- **R1**: Yandex shows no index shortcut (first and third row of the first table, two dates each), so there is no limit
  of it to measure. These pairs themselves were not tested.
- **R2**: one rule fits all 77 units in which Bing's Tester was asked about index pages (#81), and that rule decides
  these pairs as Google's matcher does. The pairs themselves were not tested.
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
| The same, in a group that names AdIdxBot (Bing) or Yandex | 1 | Answered: allowed (IA `named-root`). Our backend blocks it: #81 | Answered: prohibited, 2026-07-12 (`ydx-14-yandex-r2`) |
| `Disallow: /`, `Allow: /index.htm`; URL `/` | 1 | Answered: allowed (I `index-htm`, and J `star-htm` in group `*`). Our backend blocks it: #81 | Answered: prohibited, 2026-12-27 and 2026-12-30 (`ydx-shape-allow-index-htm`) |
| `Disallow: /`, `Allow: /other.html`; URL `/` | 1 | Answered: disallowed (I `star-other-html`) | Not asked: R1 |
| `Disallow: /`, `Allow: /index.html`; URL `/?q=1` | 1 | Answered: disallowed (I `named-query`, and J `star-query` in group `*`) | Not asked: R1 |
| `Disallow: /index.html` alone; URL `/` | 1 | Answered: allowed (I `index-deny`) | Not asked: R1 |
| `Disallow: /`, `Allow: /d/index.html`; URL `/d/` | 2 | Answered: allowed (I `dir-slash`, and J `star-dir` in group `*`). Our backend blocks it: #81 | Not asked: R1 |
| The same rules; URL `/d` | 1 | Answered: disallowed (I `dir-bare`) | Not asked: R1 |
| Another ending in a directory (`index.htm`, `index.htmXYZ`, `index.html.bak`, `index.html$`, `index.htm%2Fchild`, `index.htm?x=1`); URL `/d/` | 11 | Not asked: R2. At the root, `/index.htm`, `/index.html.bak`, `/index.html$` (I `index-htm`, `index-bak`, `index-anchor`), `/index.htmfoo` and `/index.html?x=1` (J `index-word`, `index-query`) all open `/` | Not asked: R1 |
| A near miss (`Index.html`, `index.ht`, `index.htm/child`, `index.html/`); URL `/d/` | 4 | Not asked: R2. At the root, `/INDEX.html` (I `index-upper`), `/index.ht` and `/index.html/sub` (J `index-short`, `index-below`) don't open `/` | Not asked: R1 |
| `Disallow: /`, `Allow: /a?q=/index.html`; URL `/a?q=/` | 1 | Answered: allowed (J `slash-in-query`). Our backend blocks it: #81 | Not asked: R1 |
| A query on the directory (`/d/?q=1`, `/d/?`), or another place for the last `/` in the rule's query | 8 | Not asked: R2. At the root, `/?q=1` stays blocked (I `named-query`) | Not asked: R1 |
| A neighbor (`/d/x`, `/d/else/`), or `/d` with another ending in the rule | 10 | Not asked: R2. `/other` stays blocked beside `Allow: /index.html` (I `named-other`), and `/d` beside `Allow: /d/index.html` (I `dir-bare`) | Not asked: R1 |
| `Disallow: /`, `Allow: /a/b/index.html`; URL `/a/b/` or `/a/` | 2 | Answered: `/a/b/` allowed, `/a/` disallowed (J `deep`, `deep-parent`). Our backend blocks `/a/b/` too: #81 | Not asked: R1 |
| A closer rival, `Disallow: /d/` or `Disallow: /d/*$` | 2 | Not asked: R2. With `Allow: /d/index.html`, `/d/` is allowed beside the first (I `dir-own`) and disallowed beside the second (J `dir-over`) | Not asked: R1 |
| A `Disallow` alone for the index page; URL is its directory (one at the root, `index.htm`) | 6 | Not asked: R2. `Disallow: /index.html` leaves `/` open (I `index-deny`) | Not asked: R1 |
| The URL is the index page itself, or `Allow: /d/` covers it | 18 | Not asked: R3 | Not asked: R3 |

## Late colons and very long lines (21 pairs)

The trap: a colon that is missing after `Disallow` but stands later in the line. Google splits at that colon.

| Shape | Pairs | Bing | Yandex |
|---|---:|---|---|
| `Disallow /a:/b`; URL `/b` | 1 | Answered: disallowed by this line (D `colon-after`). Our backend allows it: #175 | Not asked: R4 |
| The same line; URL `/a:/b` | 1 | Answered: allowed, so the path starts after the colon (D `colon-whole`) | Not asked: R4 |
| The same line; URL `/a` | 1 | Not asked: R5 | Not asked: R4 |
| `Disallow /a : /b`; URL `/a` or `/b` | 2 | Not asked: the two rows above put the same question. A space on one side of the colon is in the plan named under "What is left" | Not asked: R4 |
| The same line with over 16,000 spaces before the colon, around the length where Google cuts a line | 10 | Not asked: the Tester is not calibrated for very long files (robotstxt-cpp-bing, `docs/TESTER_CAPABILITY_BOUNDARY.md`). It needs a served file | Not asked: R4, cut or not |
| Controls with a colon in place, `Disallow: /a:/b` and `Disallow: /b` | 6 | Not asked: R3 | Not asked: R3 |

## Field names that start like a rule (12 pairs)

| Shape | Pairs | Bing | Yandex |
|---|---:|---|---|
| `DisallowAITraining: /`; two URLs | 2 | Answered: obeyed as `Disallow`, 2026-12-12 and 2026-12-15 (`bingbot-field-names-v1`, `-rep-v1`) | Answered: ignored, 2026-12-27 and 2026-12-30 (`tw-b-02411`, `tw-b-02964`) |
| `Disallow: /`, `AllowAITraining: /t/`; URL `/t/` | 1 | Answered: allowed, so the line is an `Allow` (D `allow-training`). Our backend blocks it: #173 | Answered: prohibited, so the line is ignored, 2026-12-27 and 2026-12-30 (`ydx-shape-allowaitraining`) |
| The same rules; URL `/outside` (control) | 1 | Answered: disallowed (D `allow-training-outside`) | Answered: prohibited, 2026-12-27 and 2026-12-30 (the same files) |
| `X-Disallow: /`; two URLs | 2 | Answered: ignored, 2026-07-30 and 2026-08-05 (`bingbot-unknown-field-tolerance-v1`, `-rep-v1`) | Answered: ignored, 2026-07-17 (`ydx-parser-directive-prefix`) |
| `NoAI: /`; two URLs | 2 | Not asked: the Tester ignored `X-Disallow:` and `Foobar:` on two dates each, and this name is no closer to a rule | Not asked: the tester ignored `X-Disallow:` and `Disallow-extra:` |
| Controls with `Disallow: /`, alone or with `Allow: /t/` | 4 | Not asked: R3 | Not asked: R3 |

## A line between two `User-agent` lines (11 pairs)

The file is `User-agent: x`, the line, `User-agent: other`, `Disallow: /a`; URL `/a`. "Ends the group" means that `x`
does not get the rule, so the path is allowed. On Google none of these lines ends it.

| Line between | Pairs | Bing | Yandex |
|---|---:|---|---|
| None (control) | 1 | Answered: disallowed, so the two names share the group (D `stack-held`) | Answered: prohibited, 2026-07-23 and 2026-11-24 (`ydx-sgb-baseline-none`) |
| `Sitemap:` | 1 | Answered: ends the group, by 2026-07-23 and on 2026-08-15 (`bingbot-stacked-ctl-v1`, `-rep-v1`) | Answered: ends the group, 2026-07-23 (`ydx-sgb-sitemap`), 2026-12-27 and 2026-12-30 (`tw-b-03477`) |
| `Crawl-delay:` | 1 | Answered: ends the group (the same sets) | Answered: ends the group, 2026-07-23, 2026-11-24 and 2026-11-30 (`ydx-sgb-crawl-delay-valid`, `ydx-y5-stack-ended-by-non-agent-line`) |
| A made-up field (`X-Unknown: foo`) | 1 | Answered: ends the group (the same sets, with `Foobar: baz`). So does `X-Unknown: foo` (D `stack-ended`) | Answered: ends the group, 2026-07-23 (`ydx-sgb-unknown-field`), 2026-12-27 and 2026-12-30 (`tw-b-03479`), all with `Foobar: baz` |
| `Clean-param:` | 1 | Answered: ends the group, 2026-12-18 and 2026-12-27, four forms (`three-way-split-b-v1`, `-rep-v1`, `tw-b-03457`, `tw-b-03459`, `tw-b-03461`, `tw-b-03463`) | Answered: ends the group, 2026-07-23 (`ydx-sgb-clean-param-valid`, `-path`), 2026-12-27 and 2026-12-30, four forms (`tw-b-03457`, `tw-b-03459`, `tw-b-03461`, `tw-b-03463`) |
| `Host:` | 1 | Answered: ends the group (D `stack-ended`) | Answered: ends the group, 2026-07-23 (`ydx-sgb-host`) |
| `Content-Signal:` | 1 | Answered: ends the group (D `stack-ended`) | Answered: ends the group, 2026-12-27 and 2026-12-30 (`ydx-shape-ai-token-content-signal`, with the token's name for `other`) |
| `License:`, `Request-rate:` or `Noindex:` | 3 | Answered: each ends the group (D `stack-ended`) | Not asked: every line with a field name tried so far ends the group, and so do blank lines and comments |
| Six such groups in one file, one per name | 1 | Answered: allowed, so each of the six lines ends its group (D `stack-ended`) | Not asked: the same reason |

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
| None | 1 | Answered: disallowed, so the two names share the group (D `token-adjacent`) | Answered: prohibited, so the two names share the group, 2026-12-27 and 2026-12-30 (`ydx-shape-ai-token-adjacent`) |
| `Content-Signal:` | 1 | Answered: allowed, so the line ends the group (D `token-signal`) | Answered: allowed, so the line ends the group, 2026-12-27 and 2026-12-30 (`ydx-shape-ai-token-content-signal`) |
| A blank line, a comment, or both | 3 | Not asked: these lines keep the group (by 2026-07-23 and on 2026-08-15, `bingbot-stacked-ctl-v1`, `-rep-v1`), so `token-adjacent` answers it | Not asked: these lines end the group (2026-11-24 and 2026-11-30, `ydx-y5-stack-ended-by-non-agent-line`), and the two rows above show that the token is read like any other name |
| `Sitemap:` or `Crawl-delay:` | 2 | Not asked: these lines end the group (table above). The two rows above show that the token is read like any other name | Not asked: these lines end the group (table above), and the token is read like any other name |
| `Allow: /` in the `*` group | 1 | Not asked: R5 | Not asked: R5 |
| No `*` line, only the token's group | 1 | Not asked: R5 | Not asked: R5 |

## Groups and empty values (4 pairs)

| Shape | Pairs | Bing | Yandex |
|---|---:|---|---|
| Two `*` groups, the first with an empty `Disallow:`, the second with `Disallow: /` | 1 | Answered: blocked, so the groups merge, 2026-12-17 and 2026-12-19 (`three-way-split-a-v1`, `-rep-v1`, `tw-b-03078`) | Answered: allowed, so the empty `Disallow:` opens both groups, 2026-12-27 and 2026-12-30 (`tw-b-03076`, `tw-b-03078`). In one group both orders are allowed (2026-07-12, `ydx-11-yandex`, `ydx-12-yandex`; 2026-12-27 and 2026-12-30, `tw-b-03079`, `tw-b-03082`) |
| `User-agent: *`, `Disallow: /a`, an empty `User-agent:`, `Disallow: /b`; URL `/b` | 1 | Answered: allowed, so the empty line ends the group (D `empty-agent-b`). Our backend blocks it: #174 | Answered: allowed, so the empty line ends the group, 2026-12-27 and 2026-12-30 (`ydx-shape-empty-agent-after-rule`) |
| The same file; URL `/a` (control) | 1 | Answered: disallowed (D `empty-agent-a`) | Answered: prohibited, 2026-12-27 and 2026-12-30 (the same files) |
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

## What Bing's answers changed

On 16 of the 23 pairs that had been scheduled, the Tester gave the answer of our `bing` backend (0.5.0). On seven it
didn't. Each has an issue, and our backend changes only when robotstxtr takes over a newer release of robotstxtbing:

- **Index pages (#81), four pairs.** `Allow: /index.htm` opens `/`, `Allow: /d/index.html` opens `/d/`, and a group
  that names AdIdxBot behaves like the others. Together with the other units R2 speaks of, this is one rule, the same
  as Google's in every form asked: such an `Allow` also counts as an `Allow` for its directory alone, ranked by the
  length of the directory plus one. It works for an `Allow` only, and not for a URL with a query after the directory.
  robotstxtbing's `main` branch has the rule since 2026-12-31, not yet released. Three more pairs of the first table
  differ for the same reason: the earlier answer on `/`, `/a/b/` and `/a?q=/`.
- **`AllowAITraining` (#173), one pair.** Bingbot's Tester reads the line as an `Allow`. robotstxtbing's `main` branch
  follows since 2026-12-30, in this spelling and for Bingbot only, as asked. Not yet released.
- **An empty `User-agent:` after a rule (#174), one pair.** It ends the group. robotstxtbing's `main` branch follows since
  2026-12-30, for Bingbot, in a `*` group, directly below a rule that has a value. Not yet released.
- **A late colon (#175), one pair.** The Tester takes the path after the colon. No library follows yet: see below.

The rest changed nothing. Each of the six lines in `stack-ended` ends the group, and an AI-training token directly below
`User-agent: *` shares its group, so `Disallow: /` then blocks Bingbot; with `Content-Signal` between, it does not.

## What is left

No pair of this page waits for an answer. Further forms of the late colon (a path like `/wiki/Special:Search`, `Allow`, a
space on one side of the colon, two colons, and AdIdxBot) are in the plans `bingbot-colon-path-v1` and
`adidxbot-colon-path-v1` of robotstxt-cpp-bing. Their first date, 2026-12-31, is captured and not yet on that
repository's `main` branch; the second is due on 2027-01-01. Until both are there, #175 stays open, and this page draws
nothing from them.
