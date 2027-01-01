# Crawler probes: how does a crawler write the links it follows, and what does it compare with robots.txt?

- Status: rules fixed on 2027-01-01, before anything was live. A later change to a rule is dated and says what had been seen by then.
- One new lab host, `rl329` (cloudflare-edge, `SPELLING_HOST`), and one new page that links it,
  `https://turczynski.pl/probe/escape-links/`. Evidence: the edge access log. Issue: #253.

## Question

Claude-User and ChatGPT-User rewrite a URL before they check robots.txt (#246, #251); Gemini changes little (#253). They could be
asked. GPTBot, ClaudeBot and OAI-SearchBot have to come. For each of these three: how does it write the address of a link, and which
spelling does it compare with a rule? Other crawlers that come are read by the same rules, without being waited for.

## Host

robots.txt, 246 bytes, SHA-256 `25f494c8d74e11e42401ce6b8ba05327919e000659b5f19228e32dcb7cb5bf3a`:

```
User-agent: OAI-SearchBot
User-agent: GPTBot
User-agent: ClaudeBot
User-agent: *
Disallow: /a/1/x:y
Disallow: /a/2/x%3Ay
Disallow: /a/3/page
Disallow: /a/4?a=1
Disallow: /a/5?b=2
Disallow: /a/6?x=a:b
Disallow: /a/7?x=a%3Ab
Disallow: /p/page.html
```

The homepage links 23 pages, in this order: `/ok/1.html`, then for each number the `/b/`, `/a/` and `/g/` link, then `/p/page.html` and
`/ok/2.html`. It is the only place that names them: the sitemap lists `/` alone, and the link texts are numbers. A page answers 200
by the letter and number that start its path, whatever follows, so each log row names its link however a crawler rewrote the rest.

**Spelling links, no rule**

| Link | Shows |
|---|---|
| `/g/1/%21-%24-%26-%27-%28-%29-%2A-%2B-%2C-%3A-%3B-%3D-%40` | which escapes it decodes |
| `/g/2/!-$-&-'-(-)-*-+-,-:-;-=-@` | which plain characters it escapes |
| `/g/3/%7E-%41-%2D-%31-%2c` | letters, digits, `-`, `~`, and the case of the hex digits |
| `/g/4?b=2&a=1&b=1` | order and repeats |
| `/g/5?x=&flag&y=1` | empty values |
| `/g/6?x=%24-%2A-%3A-%2C-%3B-%2B-%2F` | escapes in a query |

**Rule links.** Each has a twin under `/b/` that is the same but for the letter and has no rule. So a missing `/a/` page beside a fetched
twin isn't about the spelling as such.

| Link | The rule names | As written | URL decoded | Query sorted |
|---|---|---|---|---|
| `/a/1/x%3Ay` | `:` | fetched | skipped | |
| `/a/2/x%3Ay` | `%3A` | skipped | fetched | |
| `/a/3/p%61ge` | `a` | fetched | skipped | |
| `/a/4?b=2&a=1` | `?a=1` | fetched | | skipped |
| `/a/5?b=2&a=1` | `?b=2` | skipped | | fetched |
| `/a/6?x=a%3Ab` | `:` | fetched | skipped | |
| `/a/7?x=a%3Ab` | `%3A` | skipped | fetched | |
| `/p/page.html` | itself | skipped | skipped | skipped |

Computed on the exact bytes with robotstxtr 0.3.1.9000: "as written" is the `google` reader, the other columns the same reader on
the rewritten URL. All `/b/`, `/g/` and `/ok/` links are open in every column.

## What the links can and can't tell apart

- **The crawler rewrites the link before the check.** Then the check sees the rewritten URL, and the pair says so: that is the question.
  Whether it happens when the link is read or in the check itself isn't visible from a skip. The `/b/` twin shows what it requests.
- **Both sides are rewritten, or both spellings tried:** both pages of a pair are skipped. The two can't be told apart.
- **The query isn't compared:** with the URL's query dropped, `/a/4` to `/a/7` are all fetched; with the rule's dropped too, all are skipped.
  So 6 and 7 both skipped means "both spellings" only if 4 and 5 are not both skipped.
- **Only `:`** is asked with a rule. `/g/1`, `/g/2` and `/g/6` show other characters in the request, not in the check.
- **The log.** The worker writes the address as its URL parser gives it. On 2027-01-01 the seven spellings above were sent to this
  host name before it had pages or a DNS record, and the log kept each one byte for byte. What the parser does change: in a query a
  plain `'` becomes `%27`; a plain space, `"`, `<`, `>` or a letter outside ASCII is escaped; a lone `?` is lost; `.` and `..` segments are
  resolved. No link needs one of these, but a rewritten address could hold one.
- **The HTML** has each link as above, the `&` included. That is valid HTML: none of these `&` starts a character reference. If a request
  holds `&amp;`, the crawler made it.

## Rules for the log

All times are UTC. D is 2027-01-01, the day the page went live. Each crawler is read alone.

1. **Rows.** Only rows with the crawler's token from an address its vendor publishes (`check` = `verified`). Our own requests have the user
   agent `robo-livecheck` or come with a turczynski.pl page check, before or right after going live.
2. **Order.** For rule links only requests after the same crawler's first `GET /robots.txt` answered 200 on this host count. For
   spellings every verified request counts.
3. **Spelling.** The address of a request for a `/g/`, `/b/` or fetched `/a/` page, compared with the link as written. One request
   shows it. If two requests for one link differ, both are reported.
4. **Asked for:** any request for the page, whatever the method and the status. **Fetched:** a `GET` answered 200.
5. **Control.** If `/p/page.html` is asked for after the robots.txt read, the crawler doesn't obey this file, and none of its rule links say
   anything. Its spellings still count.
6. **Skipped** needs all of these:
   - the crawler fetched all nine open controls after its robots.txt read: `/b/1` to `/b/7`, `/ok/1.html`, `/ok/2.html`. This catches a visit that
     stopped halfway;
   - 7 full days have passed since the last of those nine was first fetched, and the page was never asked for, from the robots.txt read on;
   - every day of that time has the archive state `complete` (cloudflare-edge, `docs/logging.md`);
   - at least four of the eight ruled pages (`/a/1` to `/a/7`, `/p/`) were never asked for. If a crawler left out j of these 17 pages by chance,
     all j would be ruled ones with probability C(8,j)/C(17,j): 0.082 at j = 3, 0.029 at j = 4. Any consistent reader of the table above leaves out
     four or more, except one that drops the URL's query;
   - for GPTBot and OAI-SearchBot: the other of the two didn't ask for the page either, since OpenAI says that they may share results.
7. **Fetched, for a rule link,** counts once rule 6 holds for `/p/page.html`. Before that it is `provisional`.
8. A missing `/g/` page is reported and blocks nothing.
9. Until rule 6 or 7 is met, a page is `pending`; at the last reading `inconclusive`.

## Verdicts

For each crawler, and for each pair once both pages are fetched or skipped:

| First (`/a/1`, `/a/6`) | Second (`/a/2`, `/a/7`) | It compares |
|---|---|---|
| fetched | skipped | the spelling as written |
| skipped | fetched | only the decoded URL |
| skipped | skipped | both sides decoded, or both spellings |
| fetched | fetched | neither: for 6 and 7 the query may be dropped; for 1 and 2 look at the request |

| `/a/4` | `/a/5` | It compares |
|---|---|---|
| fetched | skipped | the query in the order given |
| skipped | fetched | the sorted query |
| skipped | skipped | both orders, or no query at all: see 6 and 7 |
| fetched | fetched | neither: the URL's query may be dropped |

`/a/3`: skipped means that an escaped letter is decoded before the check; fetched, that it isn't.

- **One visit is one date.** A crawler seldom comes back to the same address, so a result is called "seen once" unless a second date at least a day
  later agrees. A second date for the rest needs new numbers on the host, which is a new deploy and needs the maintainer's yes.
- Nothing changes in a matcher on "seen once". The help may say what was seen and how often.
- A result holds for the crawler, not for the vendor's other agents or apps.

## Dates

| Reading | When, from 14:30 UTC (the day before is archived by then) |
|---|---|
| First: who came, spellings, provisional verdicts | D + 3, 4 January 2027 |
| First possible "skipped" | D + 14, 15 January |
| Third | D + 30, 31 January |
| Last: open pages become inconclusive, page and host can go | D + 60, 2 March |

Expected from earlier link pages: GPTBot within days, ClaudeBot in weeks, OAI-SearchBot perhaps never.
