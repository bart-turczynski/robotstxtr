# The crawler token list

`inst/extdata/crawler-tokens.csv` lists real crawler names. The validator's
near-miss check for `User-agent` lines needs it twice: as the names a
misspelling is compared with, and as the names that are never themselves a
misspelling. `crawler_token_list()` (`R/crawler_token_list.R`) loads it. The
check is `user_agent_near_miss` (`user_agent_near_miss_rows()`,
`R/robots_validate.R`); its rules are under "How the check uses it".

The list holds 204 rows: 188 targets (6 of them retired, 3 unconfirmed) and 16
silent names.
Each row records its source read date, 2026-12-12, 2026-12-22 or 2026-12-26.

## Columns

| Column | Meaning |
|---|---|
| `token` | The name, spelled as the source spells it |
| `operator` | Who runs the crawler; `unknown` only on a silent row |
| `status` | `current`, `retired` or `unconfirmed` |
| `role` | `target` or `silent` |
| `source` | The page or registry revision the row was read from |
| `read` | The day it was read |
| `note` | What the other columns do not say |
| `purpose` | Documented uses separated by a vertical bar, or `unknown` |

`retired` means the operator says the name is former or unused, or the owner
decided it. Absence from an operator's page is not retirement: such a row
stays `current`, and its note says that the page does not name it. The six
retired names:

- **Google-NotebookLM**, **msnbot**, **Omgilibot** and **omgili**: the
  operator names the replacement. The Webz.io post writes only Omgilibot;
  omgili, the user agent that crawler sent, is spelled as in an
  [older post](https://webz.io/blog/web-data/what-is-the-omgili-bot-and-why-is-it-crawling-your-website/).
- **anthropic-ai** and **Claude-Web**: Anthropic told
  [404 Media](https://www.404media.co/websites-are-blocking-the-wrong-ai-scrapers-because-ai-companies-keep-making-new-ones/)
  on 2024-07-30 that they are no longer in use.

`unconfirmed` means that files hold the name and the operator's page confirms
no crawler that goes by it, as in the
[registry of AI crawler names](ai-vendor-tokens.md): **cohere-ai**,
**cohere-training-data-crawler** and **Coherebot**. Cohere's page says it uses
no bot or user agent to crawl for training at this time, and names Coherebot
only in its example of how to block a future one.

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
3. **Keep.** 153 stay: names that a page or a registry ties to one crawler or
   control token of a known operator. The spelling is the source's.
4. **Add.** 40 names below the cutoff: other tokens of the same operators,
   such as Claude-Agent and Kimi-SearchBot, the well-known search, SEO and
   social crawlers, such as adidxbot, LinkedInBot and AhrefsSiteAudit,
   GoogleAgent-URLContext, which this package already reads as Gemini's
   fetcher, and xAI-SearchBot, which the owner asked for.
5. **Neighbors.** Seven more names are real and one edit from a target:
   antibot, Echobot Bot, Grobbot, msrbot, Roverbot, SemrushBot-SA and
   SlickBot. Echobot Bot is the only one above the cutoff (407 files). Every
   name in the two registries below was compared with every target, with the
   separators folded and the first character equal.
6. **Same name twice.** Grok Bot folds to GrokBot, kept in step 3, and has a
   row of its own because a registry lists it apart.

7. **Google-Safety**, added on 2026-12-26 because Google says it ignores
   robots.txt (#144).
8. **Coherebot** and **ExaUser**, added on 2026-12-26 with the new list of AI
   crawlers (#157).

That makes 153 + 40 + 7 + 1 + 1 + 2 = 204 rows. 154 of the 313 candidates are on
the list: the 153 of step 3 and Echobot Bot.

To regenerate the candidate counts:

```bash
Rscript data-raw/crawler-name-counts.R <ua.rds> 200
```

The most frequent kept names, in files: GPTBot 5,365, CCBot 5,243, ClaudeBot
4,931, Google-Extended 4,870, Bytespider 4,789, anthropic-ai 4,679,
Meta-ExternalAgent 4,521, Claude-Web 4,300, Applebot-Extended 4,282, omgili
4,223.

## What was left out

159 of the 313 candidates. When in doubt a name is out, because a caller can
add it.

| Reason | Examples, with files |
|---|---|
| A tool or library that anyone runs | Scrapy 2,389, img2dataset 2,226, news-please 597, Crawl4AI 536, Wget 218 |
| No operator in anything read | FriendlyCrawler 2,292, BorderxBot, CitibotSiteCrawler, FishBot and NavuBot 888 each, MauiBot 500, JinaBot 227 |
| A space in the name, so it is not a token | Kangaroo Bot 959, netEstate Imprint Crawler 581, Datenbank Crawler 540 |
| Not on the operator's page read, and in neither registry | Baiduspider-image 295, Baiduspider-video 277 |
| A version or a URL in the name | iaskspider/2.0 1,916, peer39_crawler/1.0 588 |
| A generic word, a fragment, or a bare company or product name | Spider 548, LCC 535, Meltwater 482, ChatGPT Agent 447, Claude 275 |
| A list of scraping services copied as a block, most in exactly 279 files | Zyte, Octoparse, Oxylabs, ScrapingBee |
| Two operators, or the sources disagree | Exabot 564 (Exalead and Exa), Bravebot 554 (Brave says its crawler has no name of its own) |
| Probably no longer running, with no page read that says so | AspiegelBot 413, NeevaBot 357 |

`Claude` stays off the list, so it is no near miss, but it has a row of its
own, `user_agent_product_name` (#55). The owner approved that row for `Claude`
only, not for the other product names.

Names that resemble a target but have no source are not listed either:
Adixbot (2 files), GetBot (1), Factbot (4), ICCrawler (4), IASbot (2), dobot
(2), NCBot (13), Mcbot (2) and dcbot (1). NCBot, Mcbot and dcbot differ from
CCBot in the first letter, so the check is silent on them anyway. The others
would be reported:

| Name | Reported as | Looked for |
|---|---|---|
| Adixbot | adidxbot | No page found |
| GetBot | GPTBot | No page found |
| Factbot | Facebot | No page found |
| ICCrawler | ICC-Crawler | Only pages about ICC-Crawler itself |
| IASbot | iAskBot | A bot directory (promptwatch.com) lists an IASBot, but the page could not be opened |
| dobot | dotbot | No page found |

## Names kept silent on purpose

These are real names with a known operator, but comparing values with them
would report other real names or point at the wrong spelling:

- **AI2Bot**: one edit from AIBot (45 files) and Aipbot (44).
- **ShapBot**: one edit from Snapbot (45).
- **SemrushBot-BA, -SI, -FT and -ESI**: the suffixes are so short that other
  Semrush suffixes, such as SemrushBot-CT (65) and SemrushBot-BM (40), are one
  edit away.
- **amazon-kendra**: publishers write the product name, Amazon Kendra, which
  the owner wants left alone.
- **CloudVertexBot**: the ai.robots.txt registry lists it as Google's, but
  Google's page names Google-CloudVertexBot, so a misspelling should not be
  pointed at the short form.
- **Grok Bot**: the ai.robots.txt registry lists it as an agent apart from
  GrokBot, and the two fold alike.

## Sources

The operator's own page is the source where it was read: 112 rows. Most others
come from two registries under the MIT license, at a fixed revision. Only
names and operators were taken from them, no text.

| Registry | Revision | Rows |
|---|---|---|
| [ai.robots.txt](https://github.com/ai-robots-txt/ai.robots.txt) `robots.json` | `fc95568` | 48 |
| [crawler-user-agents](https://github.com/monperrus/crawler-user-agents) `crawler-user-agents.json` | `9bb63c8` | 40 |

xAI-SearchBot is in neither, and no xAI page documents it. Its source is the
[Known Agents](https://knownagents.com/agents/xai-searchbot) directory, which
has no revision to cite. Roverbot's is its entry of 1996 in the
[robotstxt.org](https://www.robotstxt.org/db/roverbot.html) robots database.

anthropic-ai and Claude-Web cite the article that quotes Anthropic.

Not read: Meta's crawler page could not be reached, nor could a page of
ByteDance's on TikTokSpider, and
Bing's and Petal Search's show nothing without a browser. Their rows cite a
registry, except bingbot and msnbot, which the Bing blog names. Matomo's
`bots.yml` was not consulted, as its license (LGPL) is an open question.

Some sources say more than the columns do:

- **Crawlers that don't follow robots.txt**, or not always, or that follow
  another crawler's group. `crawler_token_statements()`
  (`R/crawler_token_list.R`) holds them, for the check and for the `group_note`
  of a result row (#144). The operators' words, all read from the pages' raw
  HTML on 2026-12-26:

  | Token | What its operator says |
  |---|---|
  | APIs-Google | "Because APIs-Google delivers user-configured webhook notifications, it ignores robots.txt rules." ([page](https://developers.google.com/crawling/docs/crawlers-fetchers/apis-user-agent), "Last updated 2026-11-23 UTC.") |
  | Google-Safety | "The Google-Safety user agent ignores robots.txt rules." ([page](https://developers.google.com/crawling/docs/crawlers-fetchers/google-special-case-crawlers), "Last updated 2026-12-04 UTC.") |
  | Slackbot | "We do not currently honor robots.txt files." ([page](https://api.slack.com/robots)) |
  | FeedFetcher-Google, Google-Agent, Google-GeminiNotebook, Google-Read-Aloud | "Because the fetch was requested by a user, these fetchers generally ignore robots.txt rules." ([page](https://developers.google.com/crawling/docs/crawlers-fetchers/google-user-triggered-fetchers), "Last updated 2026-11-27 UTC.") |
  | Perplexity-User | "Since a user requested the fetch, this fetcher generally ignores robots.txt rules." ([page](https://docs.perplexity.ai/docs/resources/perplexity-crawlers)) |
  | Amzn-User | "Because actions taken by Amzn-User can be initiated by a user, it may not follow all robots.txt directives." ([page](https://developer.amazon.com/docs/amazonbot/amazonbot)) |
  | ChatGPT-User | "Because these actions are initiated by a user, robots.txt rules may not apply." ([page](https://developers.openai.com/api/docs/bots)) |
  | Storebot-Google | "Storebot-Google may ignore robots.txt rules (including the global \* user agent) when crawling merchant sites under Google Merchant Center agreements." (Google-Safety's page) |
  | Applebot | "If robots instructions don't mention Applebot but mention Googlebot, the Apple robot will follow Googlebot instructions." ([page](https://support.apple.com/en-us/119829), "Published Date: September 04, 2026") |

  `crawler_token_statements()` also holds names of Google's that aren't on
  this list, so that a row for one says the same. No misspelling of them is
  looked for. The words are those of the two list pages above, special-case
  crawlers and user-triggered fetchers:

  | Token | What Google says |
  |---|---|
  | Google-analytics-postbacks, Google-Calendar-Importer, GoogleDocs, Google-Edu, pageburst, PlayStore-Google | "The GoogleDocs user agent ignores robots.txt rules.", and the same of each other name |
  | AppEngine-Google, Chrome-Lighthouse, Google-Apps-Script, Google-Cloud-Tasks, Google-CWS, GoogleImageProxy, Google-Lens, GoogleMessages, Google-Pinpoint, GoogleProducer, Google-Site-Verification, and the former names Google-NotebookLM (on this list too) and google-speakr | The sentence on user-triggered fetchers above |
  | AdsBot-Google-Mobile-Apps (retired) | "The AdsBot-Google-Mobile-Apps user agent obeyed AdsBot-Google robots rules, but ignored the global user agent (\*)." |
  | googleweblight (retired) | "The googleweblight user agent was used only for explicit browse requests of a human visitor, and so it ignored robots.txt rules, which are used to block automated crawling requests." |
  | DuplexWeb-Google (retired) | "Duplex on the web may ignore the \* wildcard." |

  The page of user-triggered fetchers lists Google Web Preview too, whose name
  has spaces and so is no token.
- **bingbot** honors a group naming msnbot, its old name, by Bing's posts of
  [2010](https://blogs.bing.com/webmaster/2010/6/Bing-crawler-bingbot-on-the-horizon/)
  and
  [2012](https://blogs.bing.com/webmaster/2012/5/To-crawl-or-not-to-crawl,-that-is-BingBot-s-questi/).
  This package records the opposite: "a `msnbot` group never binds"
  (`design/engine-profiles.md`).
- **Cohere** says it runs no crawler for training. Its page names neither
  cohere-ai nor cohere-training-data-crawler (see "Columns").

## How the check uses it

The owner set these rules on 2026-12-02.

1. A value and a target are compared folded: ASCII case, `-`, `_`, `.`,
   spaces, and Unicode dashes and spaces are dropped. A value with any other
   character outside ASCII gets no row. The row quotes the value as written.
2. A value that is a listed name of either role in any ASCII case gets no
   row, and neither does one that folds to a `silent` name.
3. A value that folds to a target is a near miss of it. `claudeweb` is one of
   Claude-Web.
4. Any other value is a near miss of the one target a single
   optimal-string-alignment edit away with the same first character. With two
   such targets there is no row.
5. A value holding `/`, or ending in `*`, `+` or a space and a version, is
   left to `user_agent_cut`. A value the crawler takes as its name all the
   same gets no row: `YandexBo` selects YandexBot, and `Googlebot.` is read
   as Googlebot.
6. A warning when the crawler ends up with more access than it would have
   under its right name: a path is allowed in the file as written and blocked
   in the file with that one value corrected. The row names the path.
   Otherwise info: the correction opens a path, which the row names, or no
   difference was found. A retired or unconfirmed name is always info, and so is a crawler
   whose operator says it generally ignores robots.txt; that row states no
   group and no path.

Both files are read whole by the crawler's own reader, as the package records
it (`engine_reader_group_selection_v1()`): Google's matcher, the vendored core
for Bing and Yandex, or the `claude`, `chatgpt` and `gemini` readers with
their URL steps. The group the row names is that reader's choice too. A
crawler with no record is read by Google's matcher, whose choice of group is
RFC 9309's (section 2.2.1), and the row says so; the package's RFC 9309
matcher is too slow for it. A Yandex robot with no profile gets a `Yandex`
group before `*`, as Yandex documents; the `yandex` backend does not model
that step (note N3 in `design/reader-token-model.md`), so it is asked a second
time, as `Yandex`. It reads that name as YandexBot, so beside a YandexBot
group the row states no group.

The paths tried are `/` and the witness paths of every rule in the misspelled
group and in the group the crawler gets. The work is capped by the bytes each
matcher may have to compare, and by the size of the corrected files
(`user_agent_near_miss_compare()`, `user_agent_near_miss_rule_cost()`). The
paths that cost least are tried first, and a rule whose path costs too much,
such as one of thousands of bytes with many `*`, gets none. An info row then
says that only part of the file was tried; `robots_validate_full()` tries it
all. No group is stated for ClaudeBot in a file that also names it with a
version (`ClaudeBot/1.0`): the `claude` reader takes that group as its own, and
its crawl was observed not to (2026-11-22). Nor is one stated where the reader
cannot say: a body cut at `max_bytes`, one that is
not valid UTF-8 or over 500,000 bytes for Claude's crawlers, one Bing's parser
refuses, a fetched one over 512,000 bytes for Yandex, and a name with a digit
or a dot, such as MJ12bot, which is outside RFC 9309's product token and which
no matcher here takes.

A corrected name can be longer or shorter than the value. In a file of about
512,000 bytes or more that can move a line into or out of what is read as
Google and Bing (`google_body_edit_moves()`). The row then stays info and says
that what the correction changes is not stated (#244). Nothing is compared, as
a line that comes in can also be one the parser refuses.

## Adding names

The validators and inspection accept a character vector in `extra_crawlers`.
Each becomes a current target. A name already listed, in any ASCII case, is
dropped quietly there.

They also accept a table through `crawler_token_list(extra)`, a data frame
with a `token` column and any
of the others, and puts its rows after the shipped ones. It stops on a token
already listed in any ASCII case, and on a token that is not ASCII letters,
digits, `-`, `_` and `.` with at least one letter. A silent name may also hold
single spaces. Two tokens that differ only in separators are both kept, since
an operator may document both. A caller comparing with separators folded has
to drop the repeats first.

A shipped row must also name its operator, an https source and a read date.

## Reviewing purposes

Package maintainers review the operator's page manually. Record documented
uses in `purpose`, separated by `|`, update `source` and `read` together,
and bump `crawler_revision` in the inspection result when the list or
annotation rules change. Keep `unknown` when the evidence is insufficient.
The spelling check uses `role` independently of these uses.

Search includes answers drawn from a search index. User-triggered fetches
retrieve a page on request. Training includes documented downstream use of
a dataset, as for Common Crawl. A control token governs content use and
need not appear in an HTTP request. Keep the literal declaration even when
the validator finds a likely spelling correction.
