# The registry of documented AI crawler names

`inst/extdata/ai-vendor-tokens.csv` says which company documents a crawler
name, what for, and whether the name is still in use. `ai_vendor_tokens()`
(`R/ai_vendor_tokens.R`) loads and checks it, and
`robots_ai_crawlers_v1()` reports a robots.txt against it (#42). The
validator's `agent_family_partial` takes its families from it too, so an edit
here changes validator rows.

The registry holds identity only. It has no observed behavior, which stays in
[ai-reader-validation-rules.md](ai-reader-validation-rules.md) and in
agent-view, and it adds no token to the engine contract. The
[crawler token list](crawler-token-list.md) is a different table: about 200
names a misspelling is compared with, with one source each. A test keeps the
two in agreement, except that the list has not read Meta's page.

## Who decides

The owner is the steward. The owner approved the names on 2026-12-26, reviews
the table before each release, and decides on every added, changed or removed
row. When a company's documented names, purposes or status change, the change
is a reviewed edit of the file, with a new `revision` (`YYYY-MM-DD.n`, the
same on every row).

## Columns

`revision`, `vendor`, `token`, `role`, `status`, `note`, and four columns for
each of three assertions: `identity` (the name is the company's), `role` and
`status`.

| Column | Meaning |
|---|---|
| `*_source_url` | The company's own page, or an article that quotes the company |
| `*_source_date` | The date of the page, or of the entry on it |
| `*_date_basis` | `stated`: the page shows that date. `saved`: it shows none, and the date is the day the page was saved |
| `*_retrieved_date` | The day the page was read |

`role` is one or more of `training`, `search`, `user-triggered` and `control`
(a name that only governs the use of content), separated by `|`, or `unknown`
alone where the source does not say what the name is or was for. `status` is
`current`, `retired` or `unconfirmed`.

The loader stops on a token that is not an RFC 9309 identifier or is listed
twice in any ASCII case, on an unknown role or status, on an assertion without
a dated https source or read after the revision's day, and on a retired name
whose status is not `stated`.

## Rules for a row

- **Company.** Listed when it runs AI training, AI search or AI fetching, and
  sites name one of its crawlers often enough or a verified one was seen. Then
  all its current AI crawlers are in. Mistral and Cohere are in by the owner's
  decision.
- **Source.** The company's own words: a page of the company itself, or a dated
  statement of its own quoted in the press. No directory or registry. What our
  own tests showed may stand in a note, with their dates.
- **Retired.** Only on the company's own dated statement, and only while many
  robots.txt files still hold the name. `anthropic-ai` and `Claude-Web` are
  such names: Anthropic told 404 Media on 2024-07-30 that they are no longer in
  use. A name that is missing from a company's page is not retired.
- **Unconfirmed.** robots.txt files hold the name, and the company's page
  confirms no crawler that goes by it. Cohere's page says that it uses no bot
  to crawl for training at this time, and names Coherebot only in its example
  of how to block a future one.
- **Spelling.** As in the company's robots.txt example or token column, else
  as in its user agent string. Perplexity's table writes `Perplexity‑User`
  with a non-breaking hyphen in one place and an ASCII hyphen elsewhere; the
  row has the ASCII one.
- **Note.** What a reader needs in order not to misread the row: a second use,
  that the company itself writes that robots.txt may not apply to the name, or
  that it follows another crawler's rules. What a crawler was seen to do stands
  there only for Google-Extended and GoogleAgent-URLContext, whose pages would
  mislead without it.

`status` changes no decision. `agent_family_partial` never calls a name left
out that is not `current`; a retired name still makes a file one that names the
company.

## GoogleAgent-URLContext

A group naming it had no effect in the tests of 2026-11-20 to 2026-12-10. A
Google-Extended group applied, and `*` in a file without one
([ai-reader-validation-rules.md](ai-reader-validation-rules.md)); a file with
both was not tested, and there the package infers Google-Extended. So
`robots_ai_crawlers_v1()` takes its decisions from the `gemini` reader, and
its groups are those of Google-Extended. `named` stays literal: it says whether
the file holds this name. `agent_family_partial` never asks for it.

## ChatGPT-User

It followed only a group naming OAI-SearchBot, and neither a group naming
itself nor `*` ([ai-reader-validation-rules.md](ai-reader-validation-rules.md)).
So `robots_ai_crawlers_v1()` takes its decisions from the `chatgpt` reader, and
its groups are those of OAI-SearchBot, or none.

## Not modeled

`Claude-User` obeys its own group, else `*`, so the report reads it as it reads
the other names. What else the `claude` reader knows of it, its size limit and
its changes to a URL, is not in the report; the help page points to that reader.

Three companies document a fallback before `*` when a file does not name the
crawler: Applebot follows Googlebot's instructions, Amzn-SearchBot the rules
for other search bots that the file allows, and ExaSearchBot the rules for
major search engines. The report falls back to `*`, and its help page says so.

## What is in, and what is not

In: a company's names for AI training, for search and for requests a user
made, hosted browsers and notebooks among them, with the main Search crawler
and the standalone control tokens. That is 39 names of 16 companies.

- A name counts even where the company documents it only as an HTTP user agent
  (Claude-Agent, Google-Agent and Google-GeminiNotebook). The row's note says
  so.
- **CCBot** has the role `training` for downstream use: Common Crawl trains no
  model, but publishes a dataset that others train on. The note says so.
- **Bytespider** has the role `search`, as ByteDance documents it. Its page
  does not mention training, which others report. The note says so.

Out:

- names for advertising (OAI-AdsBot, meta-externalads), for link previews
  (facebookexternalhit), for images (ExaSearchBot-Images, ExaUser-Images) and
  for a site owner's own index (Google-CloudVertexBot);
- Google-NotebookLM, which few files hold; it is in the note of
  Google-GeminiNotebook, its new name;
- user-triggered and special-case fetchers of other products, among them
  Google-Pinpoint, Google-Lens, Google-Read-Aloud, FeedFetcher-Google and
  Google-InspectionTool;
- specialized Search crawlers such as Googlebot-Image, and the generic
  GoogleOther;
- shared preference signals such as `__usage_ai-training`, which name no
  company;
- names the pages read do not mention: Gemini-Deep-Research and
  GoogleAgent-Mariner on Google's, FacebookBot and Facebot on Meta's.

## Sources of revision 2026-12-27.1

The saved copies are private, as the pages are the companies' own text. The
pages of OpenAI, Anthropic's support site, Google's crawler documentation,
Perplexity, Meta and Common Crawl were read on 2026-12-25, the others on
2026-12-26.

| Page | Date | Names |
|---|---|---|
| OpenAI, disclosure under Japan's principle code, page 2 | 2026-11-13 | GPTBot, OAI-SearchBot, ChatGPT-User |
| OpenAI, overview of crawlers | none shown | the role and note of ChatGPT-User |
| Anthropic, support article 8896518 | 2026-11-04 | ClaudeBot, Claude-SearchBot, Claude-User |
| Anthropic, support article 18234133 | 2026-11-04 | Claude-Agent |
| 404 Media, article with a statement of Anthropic's | 2024-07-30 (the update) | anthropic-ai, Claude-Web, the note of ClaudeBot |
| Google, common crawlers | 2026-12-04 | Googlebot, Google-Extended |
| Google, Google-Extended | 2026-11-24 | the role and note of Google-Extended |
| Google, user-triggered fetchers | 2026-11-27 | Google-Agent, Google-GeminiNotebook |
| Google, URL context tool of the Gemini API | none shown | the use behind GoogleAgent-URLContext, which it does not name |
| Microsoft, Bing blog on bingbot | 2012-05-03 | bingbot |
| Microsoft, Bing blog on Bing Chat | 2023-09-22 | the role and note of bingbot |
| Perplexity, crawler guide | none shown (its page data says last changed 2026-11-12) | PerplexityBot, Perplexity-User |
| Meta, web crawlers | none shown | meta-externalagent, meta-webindexer, meta-externalfetcher |
| Apple, support article 119829 | 2026-09-04 | Applebot, Applebot-Extended |
| Amazon, Amazonbot | 2026-12-14 | Amazonbot, Amzn-SearchBot, Amzn-User |
| ByteDance, Toutiao webmaster site, article 26899 | none shown | Bytespider |
| Mistral AI, robots | none shown | MistralAI-Training, MistralAI-Index, MistralAI-User |
| Cohere, web crawlers | none shown | cohere-ai, cohere-training-data-crawler, Coherebot |
| Exa, ExaSearchBot and ExaUser, a page each | 2026-12-16 | ExaSearchBot, ExaUser |
| DuckDuckGo, help page on DuckAssistBot | none shown | DuckAssistBot |
| You.com, YouBot | none shown (its page data says last changed 2026-12-03) | YouBot |
| Parallel Web Systems, bots | 2026-12-08 | ShapBot, Shap-User |
| Common Crawl, blog post | 2025-08-11 | CCBot |

Common Crawl's CCBot page describes the crawler as running and does not mention
training. Two points the roles leave out: pages Googlebot crawls can be used
for AI training unless Google-Extended is disallowed, and OpenAI may use one
crawl for search and training where a site allows both.
