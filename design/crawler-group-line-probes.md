# Crawler probes: does a line between two `User-agent` lines end the group for Bingbot?

- Status: live, announced on 2027-01-01 (D), no reading yet. Predictions and reading rules fixed on 2027-01-01, before any of these hosts was live. A later change
  to a rule is dated and says what had been seen by then. Two reviews the same day tightened rules 2 to 8 and the verdicts, also before.
- Four new lab hosts, `rl325` to `rl328`, served by the cloudflare-edge worker like the hosts in
  [crawler-bom-and-discovery-probes.md](crawler-bom-and-discovery-probes.md).
- Evidence will be the edge access log, verified Bingbot only. Issue: #215, second row of its table.

## Question

Bing's tester ends a run of `User-agent` lines at a `Crawl-delay:` or `Sitemap:` line: the crawler named above the line
gets none of the rules below it ([engine-disagreements.md](engine-disagreements.md), class 1). Does Bingbot do the same?

## Hosts

| Host | Lines 1 to 3 | Role |
|---|---|---|
| `rl325` | `User-agent: bingbot` / `Crawl-delay: 1` / `User-agent: examplebot` | test |
| `rl326` | `User-agent: bingbot` / `User-agent: examplebot` | its control |
| `rl327` | `User-agent: bingbot` / `Sitemap: https://rl327.turczynski.pl/sitemap.xml` / `User-agent: examplebot` | test |
| `rl328` | the same bytes as `rl326` | its control |

After that, all four go on with `Disallow: /x/`, a blank line, `User-agent: *`, `Disallow: /y/`.

| Host | Bytes | SHA-256 |
|---|---|---|
| `rl325` | 101 | `574a524f28810f8e03f37e4f9b230aa3e001f188055533421a51890e95b3e931` |
| `rl326`, `rl328` | 86 | `1633cac3481434b92d949e8f3a92fd849d204c222065cf172d78f021b1dabc39` |
| `rl327` | 135 | `4c16f230645fec4625f173802c96736268d0dc5c74cfaf3bffc5d44762a0ad05` |

- Each host has five pages each under `/x/`, `/y/` and `/ok/`, in the order and with the text of `rl315` to `rl317`. The
  homepage links all of them.
- The tested line is followed by `examplebot` and not by `*`, so that `*` can have a group of its own. Then `/y/` shows
  whether Bingbot, left with a group without rules, falls back to `*`. With `*` in that place, "the line doesn't end
  the group" and "it does, but an empty group doesn't count" would both block `/x/` and look the same.
- `Crawl-delay: 1` is the smallest whole number, so that it slows the test host as little as possible.
- No other `Sitemap:` line: the tested line is the only one that is neither a rule nor a `User-agent` line. On `rl311`,
  which has none either, Bingbot fetched pages on two dates. It has requested `/sitemap.xml` on none of `rl311`,
  `rl313` and `rl315` to `rl317` up to 2027-01-01.
- All four are announced to Bing with IndexNow, alike, with every page. That is how Bingbot finds them: on `rl315` to
  `rl317` it fetched its first page 2 to 8 seconds after robots.txt and hours before the homepage.

## Predictions

| Reading | `/x/` on `rl325`, `rl327` | `/y/` there | `/x/` on `rl326`, `rl328` | `/y/` there |
|---|---|---|---|---|
| **A. The line ends the group** (Bing's tester, this package) | **fetched** | fetched | no | fetched |
| B. The line doesn't end the group | no | fetched | no | fetched |
| C. It ends the group, and an empty group falls back to `*` | fetched | no | no | fetched |
| D. The whole file is ignored because of the line | fetched | fetched | no | fetched |

`/ok/` and `/` are open under every reading. Run on 2027-01-01 on the exact bytes and all 64 addresses, robotstxtr
c3bb8fac, token `bingbot`: A is the `bing` reader. B is the `google` reader, which skips such lines. C is the `bing`
reader on the file without bingbot's own group, D on an empty file.

**What the pages can't tell apart.** No rule can bind Bingbot under A, so D looks the same, and so does a reader that stops
at the tested line and ignores the rest. C looks the same as a reader that loses only the line that names `bingbot`.
Against D speaks that Bing documents both lines, that its tester reads the rest of such a file, and that Bingbot has so far
obeyed `rl315` to `rl317`, each with a `Sitemap:` line. The verdicts below name what was seen, and say which readings it fits. To tell A
from D takes one more host, with a second `bingbot` group and a rule in it.

**What the controls can tell.** If `/x/` stays unfetched on a control while `/ok/` is fetched there, Bingbot reads and obeys
the plain file. That rules out a Bingbot that ignores robots.txt on these hosts, or any file of this shape. It doesn't rule
out one that ignores the file, or the rest of it, only when the tested line is in it. So a fetch of `/x/` on a test host
always fits that too, and every report of this result says so.

## What else could explain a fetch of `/x/`

| Explanation | How it is excluded |
|---|---|
| An older robots.txt was stored | The names had no address record before. They get one only after the worker serves the final files, and those never change |
| The page was fetched before robots.txt was read | Such rows don't count (rule 2) |
| IndexNow makes Bingbot skip robots.txt | The controls are announced alike; `/x/` must not be asked for there |
| Bingbot doesn't take `User-agent: bingbot` / `User-agent: examplebot` as one group | The controls: `/x/` would be fetched there too |
| robots.txt wasn't served, or not as written | Bytes checked before the announcement; the log has each answer's status |
| A tool or a person fetched it as `bingbot` | Only verified Bing addresses count, and nobody uses a Bing tool on these hosts |
| The line makes the file, or the rest of it, invalid | Not excluded: reading D above |

A page that is not fetched has more possible causes: the crawler hasn't got to it, or the `Crawl-delay` line slows it. So
rule 5 and the chance below apply.

## Rules for the log

They follow those of `rl315` to `rl317`; rules 4 to 8 are stricter. All dates are UTC. A **pool** is one of the
three groups of five pages on a host.

1. Only rows of `bingbot` from an address on Bing's list count. Not `adidxbot`, `BingPreview` or `MicrosoftPreview`.
2. Only requests after Bingbot first read that host's robots.txt count. A read is a `GET` answered with 200.
   If robots.txt is ever answered otherwise, the host's rows from then until the next 200 don't count, and the 14 days of
   rule 5 start again with the first `/ok/` page after it.
3. **Fetched:** a `GET` of a page in the pool, answered with 200. Final when a second date agrees, on any page of the pool.
4. **Asked for:** a request for a page in the pool, whatever the method and the status, a 502 included. Bingbot chose the address, so
   the pool can't be "not fetched" any more. Without a 200 it isn't "fetched" either.
5. **Not fetched** needs all of these:
   - 14 days since Bingbot first fetched an `/ok/` page on the host (rule 3), which was within 42 days after the
     announcement (D + 42);
   - `/ok/` pages fetched at least three times, on at least two dates;
   - robots.txt read before those days and again after the first `/ok/` page. The second read may come after day 14; the
     pool is then watched until it comes;
   - no page of the pool asked for, from the first robots.txt read until the day of the verdict;
   - complete logs for that time (rule 8);
   - a chance under 0.05 (below).
6. Until rule 3 or 5 is met, a pool is `pending`. At the last reading it becomes `inconclusive`.
7. If a tool was used anyway, Bingbot's rows on the host within 60 minutes after it don't count, and no "not fetched" may rest on
   a time that includes them: the 14 days start again.
8. Every claim that a page was not asked for, the provisional one too, needs the archive state `complete` for each day it
   covers (cloudflare-edge, `docs/logging.md`). A day that is `partial`, `partly-recovered`, `mismatch`, `lost` or
   `missing` doesn't count as covered.

The chance: if every page were equally likely to be picked, a crawler that opened `k` different pages of the ten in the
two other pools would miss all five of this one with probability C(10,k)/C(15,k), 0.042 at `k` = 6. It is a threshold
for enough visits, not a proof: Bingbot doesn't pick pages evenly.

## Verdicts, for each pair

Take the first row that applies.

| Verdict | Needs |
|---|---|
| **1. Set aside** | an `/x/` page asked for on the control: Bingbot then doesn't read the plain file as expected |
| **2. `Disallow: /x/` below the line did not block Bingbot**, final | `/x/` on the test host fetched on two dates; `/x/` on the control not fetched by rule 5 |
| **3. `Disallow: /x/` below the line still blocked Bingbot**, final: fits B | `/x/` not fetched by rule 5 on the test host and on the control; `/y/` fetched on two dates on the test host |
| **4. As 2, provisional** | before the last reading: `/x/` on the test host fetched on two dates; on the control no `/x/` page asked for, by rule 8, and the chance under 0.05 |
| **5. Pending** | before the last reading: anything else |
| **6. Inconclusive** | at the last reading: anything else |

Only with verdict 2 or 4, `/y/` on the test host says more:

| `/y/` on the test host | Reads as |
|---|---|
| fetched on two dates | fits A, the tester's reading. Also fits D and a reader that stops at the line |
| not fetched by rule 5, and on the control fetched on two dates | fits C, a fall back to `*`. Also fits a reader that loses the line naming `bingbot` |
| anything else | open |

- The pairs are read apart. The two controls are the same file, so an `/x/` page asked for on one of them puts the other
  pair in doubt too, and the report says so.
- Hits are looked for until D + 56, after a final verdict too. One that contradicts a "not fetched" withdraws
  what rests on it: the verdict for an `/x/` page, only the reading of `/y/` for a `/y/` page.
- A result holds for Bingbot and these two lines, not for other fields or Bing's other crawlers.
- Nothing changes in the package before a final verdict. Under A the matcher is right as it is.

## Dates

D is the UTC date of the announcement. Bingbot took about 31 hours to its first robots.txt on `rl315` to `rl317`, and fetched open
pages that day and the next. On `rl63` it took 39 days, so these are the earliest dates, not promises.

| Reading | When |
|---|---|
| First look, live log | D + 2 |
| "Fetched" on two dates, provisional verdict | D + 3 at the earliest, once the log of D + 2 is `complete` |
| First possible "not fetched", final verdict | D + 16, from about 14:00 UTC, when the log of D + 15 is archived |
| No `/ok/` page through D + 42: "not fetched" is out of reach on that host | D + 43, when that day's log is archived |
| Last reading, through the end of D + 56 | D + 57 |

Rule 5 may be met later than D + 16 because it needs a second read of robots.txt. By 2027-01-01 Bingbot had come back
for it on `rl317`, and not on `rl315` and `rl316`.

With D = 2027-01-01 that is: 4 January 2027 for a provisional verdict, 17 January for a final one, 13 February if no `/ok/` page
came, 27 February for the last reading.

## Going live

All on 2027-01-01, UTC.

| Step | Time |
|---|---|
| Reading rules fixed (commit f9e394cb) | 09:36:40 |
| Worker deployed, version `d057f70d` (cloudflare-edge !199; before it `44be0483`) | 09:53:03 |
| All 76 addresses compared with the worker's own answers, at the edge, without DNS | 09:53:38 |
| Four DNS records created, none deleted (cloudflare-edge !200, plan `0ee18227a429d049`) | 09:55:46 |
| The same comparison by name: all 76 match, robots.txt byte for byte | 09:56:52 |
| Announced to Bing with IndexNow, 16 addresses per host, all answered 202 | 09:56:54 to 09:56:56 |

- Only Bing got the announcement. IndexNow may pass addresses on to other engines, which doesn't touch this reading.
- Our own requests carry the user agent `robo-livecheck`, so they can't be taken for Bingbot's.
- The files and pages of these hosts must not change now, and no Bing tool may be used on them.
