# Crawler probes: how does a crawler write the links it follows, and what does it compare with robots.txt?

- Status: live since 2027-01-01, no reading yet. Rules fixed the same day, before anything was live. A review the same day tightened rules 2 and 5 to 9 and the verdicts, and a second
  one corrected the days of rule 6 and the name of one rewrite, also before; those two corrections were not reviewed again. A later change to a rule is dated and says what had been seen by then.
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

| Link | `/a/1/x%3Ay` | `/a/2/x%3Ay` | `/a/3/p%61ge` | `/a/4?b=2&a=1` | `/a/5?b=2&a=1` | `/a/6?x=a%3Ab` | `/a/7?x=a%3Ab` |
|---|---|---|---|---|---|---|---|
| The rule names | `x:y` | `x%3Ay` | `page` | `?a=1` | `?b=2` | `?x=a:b` | `?x=a%3Ab` |

## Predictions

"open": the rule doesn't match what the crawler compares. "out": it matches, so the page is left out. Computed on the exact bytes with the
`google` reader of robotstxtr 0.3.1.9000, on the URL, the rules or both after the rewrite. `/b/`, `/g/` and `/ok/` are open and
`/p/page.html` is out in every row.

| Rewritten before the comparison | Of | 1, 2 | 3 | 4, 5 | 6, 7 |
|---|---|---|---|---|---|
| **nothing: as written** | | open, out | open | open, out | open, out |
| **`%3A` and `%61` decoded** | URL | out, open | out | open, out | out, open |
| | rules | open, open | open | open, out | open, open |
| | both | out, out | out | open, out | out, out |
| **`:` escaped** | URL | as written | | | |
| | rules, or both | out, out | open | open, out | out, out |
| **every `%` escaped again** | URL, or rules | open, open | open | open, out | open, open |
| | both | as written | | | |
| **the query sorted**, or a leading `b=2&` removed | URL, or both | open, out | open | out, open | open, out |
| | rules | as written | | | |
| **the query dropped** | URL | open, out | open | open, open | open, open |
| | rules, or both | open, out | open | out, out | out, out |
| **the query's values dropped** | URL | open, out | open | open, open | open, open |
| | rules, or both | open, out | open | open, out | out, out |

## What the links can and can't tell

- **They show which rules matched, not which rewrite ran.** Several rows look alike. A report names the pattern, then every row that gives it. It
  calls one of them likely only if the crawler's requests for the twins and `/g/` show that rewrite.
- **Rewritten when the link is read, or in the check:** not visible from a page left out. The twin shows what it requests.
- **Only `:`, one letter and the order of two parameters** are asked with a rule. `/g/` shows other characters in the request, not in the check.
- **A page that nobody asked for is weak evidence.** The crawler may come for it later. So we say "not asked for through [date]", and a later
  request takes back what rests on it. `/a/3` has no second page to balance it, so its absence is the weakest of all.
- **The log.** The worker writes the address as its URL parser gives it. On 2027-01-01 the spellings of `/g/` and a `p%61ge?x=%61%2c` were sent to this
  host name before it had pages or a DNS record, and the log kept each one byte for byte. What the parser does change: in a query a
  plain `'` becomes `%27`; a plain space, `"`, `<`, `>` or a letter outside ASCII is escaped; a lone `?` is lost; `.` and `..` segments are
  resolved. No link needs one of these, but a rewritten address could hold one.
- **The HTML** has each link as above, the `&` included. That is valid HTML: none of these `&` starts a character reference. If a request
  holds `&amp;`, the crawler made it.

## Rules for the log

All times are UTC. D is 2027-01-01, the day the page went live. Each crawler is read alone. Every reading applies all rules anew to all
rows since D.

1. **Rows.** Only rows with the crawler's token from an address its vendor publishes (`check` = `verified`). Our own requests have the user
   agent `robo-livecheck`.
2. **Order.** The time for rule links starts at the same crawler's first `GET /robots.txt` answered 200 on this host. A rule link that it asked for
   before that says nothing, then or later. For spellings every verified request counts.
3. **Spelling.** The address of any request for a page, compared with the link as written. One request shows it. If two requests for one link
   differ, both are reported.
4. **Asked for:** any request for the page, whatever the method and the status. A rule link asked for after the robots.txt read is **open**.
5. **Control.** If `/p/page.html` is asked for after the robots.txt read, the crawler doesn't obey this file, and none of its rule links say
   anything. Its spellings still count. Until `/p/page.html` is out by rule 6, "open" is `provisional`.
6. **Out, through [date]** needs all of these:
   - the crawler fetched (`GET`, 200) all nine open controls after its robots.txt read: `/b/1` to `/b/7`, `/ok/1.html`, `/ok/2.html`. This
     catches most visits that stopped halfway, not one that took the pages in another order;
   - since the last of the nine was first fetched, 7 full days have passed, and three times as long as the crawler took from its robots.txt read
     to that fetch;
   - the page was never asked for, neither before the robots.txt read nor after it, up to the date;
   - every day from D to the date, the days before the robots.txt read included, has the archive state `complete` (cloudflare-edge, `docs/logging.md`) in `access_logs` and in the zone's
     `edge_requests`, and `edge_requests` hold no request for the page either. A complete day can still lack a row that was sampled when written;
   - for GPTBot and OAI-SearchBot: the other of the two never asked for the page either, at any time since D. OpenAI says that they may share
     results;
   - at least four of the eight ruled pages (`/a/1` to `/a/7`, `/p/`) pass the points above.
7. The number four comes from chance: if a crawler left out j of the 17 pages at random, all j would be ruled ones with probability
   C(8,j)/C(17,j), 0.082 at j = 3 and 0.029 at j = 4. That is a threshold for the whole pattern, not the error rate of one page. Some rewrites in
   the table leave out only two pages, so they never pass it: then the open pages are reported, and the pattern stays `provisional`.
8. A missing `/g/` page is reported and blocks nothing.
9. Anything else is `pending`; at the last reading `inconclusive`.

## Verdicts

For each crawler: the pattern of the seven pages (open, out through [date], pending), then every row of the predictions that fits, then the
spelling of its requests.

- A pair counts once both its pages are open or out. Most telling is a pair with one of each: the same address twice, and only the rule differs.
- `/a/3` open: the escaped letter did not match `page`. Out: it did, or the crawler hasn't come for it. Before the last reading, `/a/3` out is always
  "likely", never more.
- **One visit is one date.** A crawler seldom comes back to the same address, so a result is called "seen once" unless a second date at least a day
  later agrees. A second date for the rest needs new numbers on the host, which is a new deploy and needs the maintainer's yes.
- Nothing changes in a matcher on "seen once". The help may say what was seen and how often.
- A result holds for the crawler, not for the vendor's other agents or apps. A request shows which crawler asked, not which of the vendor's services
  decided.

## Dates

| Reading | When, from 14:30 UTC (the day before is archived by then) |
|---|---|
| First: who came, spellings, open rule links | D + 3, 4 January 2027 |
| First possible "out" | D + 14, 15 January |
| Third | D + 30, 31 January |
| Last: what is pending becomes inconclusive, page and host can go | D + 60, 2 March |

Expected from earlier link pages: GPTBot within days, ClaudeBot in weeks, OAI-SearchBot perhaps never.

## Going live

All on 2027-01-01, UTC.

| Step | Time |
|---|---|
| Reading rules fixed (b0ffe070) | 11:00:12 |
| Worker deployed, version `3b6191bc` (cloudflare-edge !201; before it `d057f70d`) | 10:59:43 |
| All 26 addresses compared with the worker's own answers, at the edge, without DNS | 11:00:03 |
| DNS record for `rl329` created, none deleted (cloudflare-edge !202, plan `60892b7909831274`) | 11:02:08 |
| The same comparison by name: all 26 match; robots.txt, the homepage and its 23 links byte for byte | 11:02:45 |
| Page live (turczynski.pl !285, merge `0cfd7a9`, deployment `803ed362`) | about 11:20:40 |
| Page compared with the build: the same bytes but for the nonce, one link | 11:20:56 |

- The worker was deployed half a minute before the last rule was fixed. Without a DNS record and a link no crawler could come then.
- Our own requests to the host are at 10:49 (seven test spellings), 10:59 to 11:00 and 11:02, all with the user agent `robo-livecheck`.
- The site's own security audit (user agent `site-ops security audit`) reads the page after a deploy and every week, never the host.
- Two requests for the homepage at 11:17:01 and 11:17:02 came from Cloudflare's network without a user agent, before the page was up. We don't
  know what sent them. They name no crawler, so rule 1 leaves them out.
- No search engine was told and no webmaster tool was used. Host and page must not change before the last reading.
