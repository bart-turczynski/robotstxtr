# The crawler token list

`inst/extdata/crawler-tokens.csv` lists real crawler names. The validator's
near-miss check for `User-agent` lines needs it twice: as the names a
misspelling is compared with, and as the names that are never themselves a
misspelling. `crawler_token_list()` (`R/crawler_token_list.R`) loads it. The
check itself is a later change; this page covers the list only.

The list holds 197 rows: 183 targets (7 of them retired) and 14 silent names.
All sources were read on 2026-12-12.

## Columns

| Column | Meaning |
|---|---|
| `token` | The name, spelled as the source spells it |
| `operator` | Who runs the crawler; `unknown` only on a silent row |
| `status` | `current` or `retired` |
| `role` | `target` or `silent` |
| `source` | The page or registry revision the row was read from |
| `read` | The day it was read |
| `note` | What the other columns do not say |

`retired` means the operator says the name is former or unused, or the
operator's crawler page was read and names its other crawlers but not this
one. A name whose operator page could not be read stays `current`, and the
note says so.

A `target` is a name a misspelling is reported against. A `silent` row is
only there to keep the check quiet: a value that folds to it gets no row, and
no value is compared with it.

## How the names were chosen

The list starts from the names publishers write, not from a survey of vendor
pages. The input is the `User-agent` values of 17,289 robots.txt files of news
publishers, held privately outside this repository.

1. **Fold.** ASCII case is folded and `-`, `_`, `.` and spaces are dropped, as
   the near-miss helper does. Distinct files are counted per folded name.
   Values with a byte outside ASCII are left out. Two names that still differ
   are never merged.
2. **Cut.** A folded name in at least 200 files is a candidate. There are 313.
3. **Keep.** 152 stay: names that a page or a registry ties to one crawler or
   control token of a known operator. The spelling is the source's.
4. **Add.** 39 names below the cutoff: other tokens of the same operators,
   such as Claude-Agent and Kimi-SearchBot, the well-known search, SEO and
   social crawlers, such as adidxbot, LinkedInBot and AhrefsSiteAudit, and
   xAI-SearchBot, which the owner asked for.
5. **Neighbors.** Six more names are real and one edit from a target: antibot,
   Echobot Bot, Grobbot, msrbot, SemrushBot-SA and SlickBot. Every name in the
   two registries below was compared with every target, with the separators
   folded and the first character equal.

To regenerate the candidate counts:

```bash
Rscript data-raw/crawler-name-counts.R <ua.rds> 200
```

The most frequent kept names, in files: GPTBot 5,365, CCBot 5,243, ClaudeBot
4,931, Google-Extended 4,870, Bytespider 4,789, anthropic-ai 4,679,
Meta-ExternalAgent 4,521, Claude-Web 4,300, Applebot-Extended 4,282, omgili
4,223.

## What was left out

161 of the 313 candidates. When in doubt a name is out, because a caller can
add it.

| Reason | Examples, with files |
|---|---|
| A tool or library that anyone runs | Scrapy 2,389, img2dataset 2,226, news-please 597, Crawl4AI 536, Wget 218 |
| No operator in anything read | FriendlyCrawler 2,292, BorderxBot, CitibotSiteCrawler, FishBot and NavuBot 888 each, MauiBot 500, JinaBot 227 |
| A space in the name, so it is not a token | Kangaroo Bot 959, netEstate Imprint Crawler 581, Datenbank Crawler 540 |
| A version or a URL in the name | iaskspider/2.0 1,916, peer39_crawler/1.0 588 |
| A generic word, a fragment, or a bare company or product name | Spider 548, LCC 535, Meltwater 482, ChatGPT Agent 447, Claude 275 |
| A list of scraping services copied as a block, most in exactly 279 files | Zyte, Octoparse, Oxylabs, ScrapingBee |
| Two operators, or the sources disagree | Exabot 564 (Exalead and Exa), Bravebot 554 (Brave says its crawler has no name of its own) |
| Probably no longer running, with no page read that says so | AspiegelBot 413, NeevaBot 357 |

Names that resemble a target but have no source are not listed either:
Adixbot (2 files), GetBot (1), NCBot (13), Mcbot (2) and dcbot (1). NCBot,
Mcbot and dcbot differ from CCBot in the first letter, so the check is silent
on them anyway. Adixbot and GetBot would be reported as adidxbot and GPTBot.

## Names kept silent on purpose

These are real tokens of known operators, but comparing values with them would
report other real names:

- **AI2Bot**: one edit from AIBot (45 files) and Aipbot (44).
- **ShapBot**: one edit from Snapbot (45).
- **SemrushBot-BA, -SI, -FT and -ESI**: the suffixes are so short that other
  Semrush suffixes, such as SemrushBot-CT (65) and SemrushBot-BM (40), are one
  edit away.
- **amazon-kendra**: publishers write the product name, Amazon Kendra, which
  the owner wants left alone.
- **Grok Bot**: the ai.robots.txt registry lists it as an agent apart from
  GrokBot, and the two fold alike.

## Sources

The operator's own page is the source where it was read: 103 rows. The rest
come from two registries under the MIT license, at a fixed revision. Only
names and operators were taken from them, no text.

| Registry | Revision | Rows |
|---|---|---|
| [ai.robots.txt](https://github.com/ai-robots-txt/ai.robots.txt) `robots.json` | `fc95568` | 54 |
| [crawler-user-agents](https://github.com/monperrus/crawler-user-agents) `crawler-user-agents.json` | `9bb63c8` | 39 |

xAI-SearchBot is in neither, and no xAI page documents it. Its source is the
[Known Agents](https://knownagents.com/agents/xai-searchbot) directory, which
has no revision to cite.

Not read: Meta's and ByteDance's crawler pages could not be reached, and
Bing's and Petal Search's show nothing without a browser. Their rows cite a
registry, except bingbot and msnbot, which the Bing blog names. Matomo's
`bots.yml` was not consulted, as its license (LGPL) is an open question.

Three sources say more than the columns do:

- **Google's user-triggered fetchers** generally ignore robots.txt, and
  APIs-Google ignores it, so a group naming one changes little. The notes say
  so.
- **bingbot** still honors a group naming msnbot, its old name.
- **Cohere** says it runs no crawler for training. Its page names neither
  cohere-ai nor cohere-training-data-crawler; only the second, a training
  crawler by name, is marked retired.

## Adding names

`crawler_token_list(extra)` takes a data frame with a `token` column and any
of the others, and puts its rows after the shipped ones. It stops on a token
already listed in any ASCII case, and on a token that is not ASCII letters,
digits, `-`, `_` and `.` with at least one letter. A silent name may also hold
single spaces. Two tokens that differ only in separators are both kept, since
an operator may document both. A caller comparing with separators folded has
to drop the repeats first.

A shipped row must also name its operator, an https source and a read date.
