# The registry of documented AI crawler names

`inst/extdata/ai-vendor-tokens.csv` says which company documents a crawler
name, what for, and whether the name is still in use. `ai_vendor_tokens()`
(`R/ai_vendor_tokens.R`) loads and checks it, and
`robots_vendor_coverage_v1()` reports a robots.txt against it (#42). The
validator's `agent_family_partial` takes its families from it too, so an edit
here changes validator rows.

The registry holds identity only. It has no observed behavior, which stays in
[ai-reader-validation-rules.md](ai-reader-validation-rules.md) and in
agent-view, and it adds no token to the engine contract. The
[crawler token list](crawler-token-list.md) is a different table: about 200
names a misspelling is compared with, with one source each. A test keeps the
two in agreement.

## Who decides

The owner is the steward. The owner approved the names on 2026-12-25, reviews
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
| `*_source_url` | The company's own page |
| `*_source_date` | The date of the page, or of the entry on it |
| `*_date_basis` | `stated`: the page shows that date. `saved`: it shows none, and the date is the day the page was saved |
| `*_retrieved_date` | The day the page was read |

`role` is one or more of `training`, `search`, `user-triggered` and `control`
(a name that only governs the use of content), separated by `|`. `status` is
`current` or `retired`.

The loader stops on a token that is not an RFC 9309 identifier or is listed
twice in any ASCII case, on an unknown role or status, on an assertion without
a dated https source or read after the revision's day, and on a retired name
whose status is not `stated`.

## Rules for a row

- **Source.** A page of the company itself. No directory or registry.
- **Retired.** Only on the company's own dated statement. A name that is
  missing from a company's page is not retired: it stays out until there is a
  statement. That is why `anthropic-ai` and `Claude-Web` are out, though the
  crawler token list calls them retired by the owner's decision.
- **Spelling.** As in the company's robots.txt example or token column, else
  as in its user agent string. Perplexity's table writes `Perplexity‑User`
  with a non-breaking hyphen in one place and an ASCII hyphen elsewhere; the
  row has the ASCII one.
- **Note.** What a reader needs in order not to misread the row, taken from a
  page the row cites: a second use, or that the company itself writes that
  robots.txt may not apply to the name. Never what a crawler was seen to do.

## What is in, and what is not

In: a company's names for AI training, for search and for requests a user
made, hosted browsers and notebooks among them, with the main Search crawler
and the standalone control token.

- A name counts even where the company documents it only as an HTTP user agent
  (Claude-Agent, Google-Agent, Google-GeminiNotebook and Google-NotebookLM).
  The row's note says so.
- **CCBot** has the role `training` for downstream use: Common Crawl trains no
  model, but publishes a dataset that others train on. The note says so.

Out:

- names for advertising (OAI-AdsBot, meta-externalads), for link previews
  (facebookexternalhit) and for a site owner's own index
  (Google-CloudVertexBot);
- user-triggered and special-case fetchers of other products, among them
  Google-Pinpoint, Google-Lens, Google-Read-Aloud, FeedFetcher-Google and
  Google-InspectionTool;
- specialized Search crawlers such as Googlebot-Image, and the generic
  GoogleOther;
- shared preference signals such as `__usage_ai-training`, which name no
  company;
- names the pages read do not mention: Gemini-Deep-Research,
  GoogleAgent-Mariner and GoogleAgent-URLContext on Google's, FacebookBot and
  Facebot on Meta's.

## Sources of revision 2026-12-25.1

All pages were read on 2026-12-25. The saved copies are private, as the pages
are the companies' own text.

| Page | Date | Names |
|---|---|---|
| OpenAI, disclosure under Japan's principle code, page 2 | 2026-11-13 | GPTBot, OAI-SearchBot, ChatGPT-User |
| OpenAI, overview of crawlers | none shown | the role and note of ChatGPT-User |
| Anthropic, support article 8896518 | 2026-11-04 | ClaudeBot, Claude-SearchBot, Claude-User |
| Anthropic, support article 18234133 | 2026-11-04 | Claude-Agent |
| Google, common crawlers | 2026-12-04 | Googlebot, Google-Extended |
| Google, Google-Extended | 2026-11-24 | the role and note of Google-Extended |
| Google, user-triggered fetchers | 2026-11-27 | Google-Agent, Google-GeminiNotebook, Google-NotebookLM ("Former agent (supported until August 2026)") |
| Google, crawling changelog, entry of 2025-10-09 | 2025-10-09 | the role of Google-NotebookLM |
| Perplexity, crawler guide | none shown (its page data says last changed 2026-11-12) | PerplexityBot, Perplexity-User |
| Meta, web crawlers | none shown | meta-externalagent, meta-webindexer, meta-externalfetcher |
| Common Crawl, blog post | 2025-08-11 | CCBot |

Common Crawl's CCBot page describes the crawler as running and does not mention
training. Two points the roles leave out: pages Googlebot crawls can be used
for AI training unless Google-Extended is disallowed, and OpenAI may use one
crawl for search and training where a site allows both.
