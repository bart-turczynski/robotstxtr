# Crawler probes: a leading byte order mark, and page discovery by YandexBot

- Status: planned. Reading rules fixed on 2026-12-25, before any of these hosts was live. A later change to a rule is
  dated and says what had been seen by then.
- Seven new lab hosts, `rl311` to `rl317`, served by the cloudflare-edge worker like the hosts in
  [crawler-fetch-probes.md](crawler-fetch-probes.md) and
  [crawler-malformed-rule-probes.md](crawler-malformed-rule-probes.md).
- Evidence will be the edge access log, verified crawlers only.

## Questions

1. **Bingbot and the BOM.** Bing's tester lets a leading UTF-8 BOM spoil line 1. On `rl63` the crawler fetched a page
   which that reading blocks ([engine-disagreements.md](engine-disagreements.md), class 2). Does Bingbot skip the BOM,
   lose line 1, or ignore the file?
2. **YandexBot and new hosts.** On 2026-12-15 YandexBot read robots.txt and the homepage of eight of the ten
   malformed-rule hosts and opened no page. It did the same on 2026-12-13 on `rl299` and `rl300`, whose lines are well
   formed, but those two differ in size and rules. Is that because of the malformed lines, or does it do the same on a
   matched clean host? Does a `Sitemap:` line change it?

## Hosts

| Host | robots.txt | Pages |
|---|---|---|
| `rl311` | a `*` group with `Disallow: /t/` and `Disallow: /p/` | 5 `/ok/`, 2 `/p/`, 2 `/t/` |
| `rl312` | the same, with `Disallow /t/` instead (no colon) | same |
| `rl313` | `rl311` plus a `Sitemap:` line | same |
| `rl314` | `rl312` plus a `Sitemap:` line | same |
| `rl315` | BOM, `User-agent: bingbot` / `Disallow: /x/`, blank line, `User-agent: *` / `Disallow: /y/` | 5 each of `/x/`, `/y/`, `/ok/` |
| `rl316` | the same without the BOM | same |
| `rl317` | BOM, `User-agent: *` / `Disallow: /x/` | same |

`rl315` to `rl317` also end with a `Sitemap:` line. The group of `rl311` to `rl314` names four AI crawlers before `*`, as on
`rl301` to `rl310` except `rl303`. All pages are linked from the homepage, and all hosts are announced alike with IndexNow. No tester and no URL inspection is
used on them before the last reading, because such tools can fetch under the crawler's name.

## Rules for both

1. Only verified rows count: YandexBot on `rl311` to `rl314`, Bingbot on `rl315` to `rl317`.
2. Only a `GET` answered with 200, after that crawler first read that host's robots.txt.
3. **Fetched:** one such row. Final when a second UTC date agrees.
4. **Not fetched** needs all of these: 14 days since the crawler's first `/ok/` page on the host; `/ok/` pages fetched at
   least three times, on at least two UTC dates; robots.txt read before and again during those days; no missing log day. Until
   then the cell is `pending`. If no `/ok/` page was fetched within 42 days after the announcement, it is `inconclusive`.
   If one was, the last reading is 14 days after that first page, so at most 56 days after the announcement. A cell that
   still does not meet this rule then is `inconclusive`.
5. If a tool was used anyway, that crawler's rows on the host within 60 minutes after it do not count.
6. No result is carried from one crawler to another.

## Reading: Bingbot and the BOM

| Hypothesis | `rl315` `/x/` | `rl315` `/y/` | `rl316` `/x/` | `rl316` `/y/` | `rl317` `/x/` | `rl317` `/y/` |
|---|---|---|---|---|---|---|
| BOM skipped | no | yes | no | yes | no | yes |
| line 1 lost | yes | no | no | yes | yes | yes |
| file ignored | yes | yes | no | yes | yes | yes |

- **Line 1 lost:** `rl315` `/x/` fetched on two dates, `/y/` not fetched by rule 4, and a chance under 0.05, with `k` counted
  on `rl315` alone over its `/x/` and `/ok/` pages.
- **File ignored:** `rl315` `/x/` and `/y/` both fetched, each on two dates.
- **BOM skipped:** `rl315` `/y/` fetched on two dates, no `/x/` page ever fetched on `rl315` or `rl317`, rule 4 met on one of them, and
  the chance below is under 0.05. No fetch can refute "file ignored", so this verdict always rests on an absence.
- **Inconclusive:** anything else, and any `/x/` page fetched on `rl316`.
- The chance: if the file were ignored and every page equally likely to be picked, a crawler that opened `k` of the ten
  `/y/` and `/ok/` pages of a host would miss all five `/x/` pages with probability C(10,k)/C(15,k), 0.042 at `k` = 6. The
  values of `rl315` and `rl317` are multiplied. It is a guide, not a proof:
  on `rl63` Bingbot opened one page 17 times and another once.
- The table takes a rule with no `User-agent` line above it as ignored. Bingbot fetched a page under such a rule on
  `rl301` once, on 2026-12-17.

## Reading: YandexBot and new hosts

Only `/ok/` pages count, because they are open on all four hosts. Rule 4 does not apply to this table: a host counts as
closed when the conditions under "Only" below hold.

| `/ok/` fetched on | Reading |
|---|---|
| none after 42 days, with robots.txt and `/` fetched on all four | no difference seen: no support for a parsing cause on the malformed-rule hosts |
| `rl312` or `rl314`, with any others | a malformed line does not by itself stop discovery |
| `rl311` and `rl313` only | fits "a malformed line stops discovery" |
| `rl313` and `rl314` only | fits "a `Sitemap:` line opens a host" |
| any other pattern | no effect shown |

- "None" is the likely outcome: up to 2026-12-24 the log held no verified YandexBot fetch of such a page on any lab host.
  Without robots.txt and `/` fetched on all four hosts it is `inconclusive`.
- "Only" needs robots.txt and `/` fetched on every other host, and 14 days since the first `/ok/` page of its open twin.
  An open twin is a host whose first `/ok/` page came within 42 days; its 14 days are then waited for. Like every fetch,
  its `/ok/` is final only on a second date.
  Twins in the third row: `rl311` for `rl312`, `rl313` for `rl314`. In the fourth: `rl313` for `rl311`, `rl314` for `rl312`.
- The second and the fourth row can both apply. The second needs a fetch on two dates (rule 3).
- IndexNow gives Yandex every URL, so an absent `Sitemap:` effect holds for announced hosts only.
- One host stands for each cell, so a "fits" is a lead and has to be repeated on fresh hosts.
- A `/p/` page fetched on a host sets that host aside. So does a `/t/` page fetched on `rl311` or `rl313`.
