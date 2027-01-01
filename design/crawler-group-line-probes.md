# Crawler probes: does a line between two `User-agent` lines end the group for Bingbot?

- Status: planned. Predictions and reading rules fixed on 2027-01-01, before any of these hosts was live. A later change
  to a rule is dated and says what had been seen by then.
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

**A and D look the same here.** No rule can bind Bingbot under A, so no page can tell them apart. Against D speaks that
Bing documents both lines, that its tester reads the rest of such a file, and that Bingbot has so far obeyed `rl315` to
`rl317`, each with a `Sitemap:` line. For a file without another `bingbot` group both give the same answer: nothing in
it blocks Bingbot. The verdict therefore says "the rules below the line don't bind Bingbot". To tell A from D takes one more
host, with a second `bingbot` group and a rule in it.

## What else could explain a fetch of `/x/`

| Explanation | How it is excluded |
|---|---|
| An older robots.txt was stored | The names had no address record before. They get one only after the worker serves the final files, and those never change |
| The page was fetched before robots.txt was read | Such rows don't count (rule 2) |
| IndexNow makes Bingbot skip robots.txt | The controls are announced alike; `/x/` must stay unfetched there |
| Bingbot doesn't take `User-agent: bingbot` / `User-agent: examplebot` as one group | The controls: `/x/` would be fetched there too |
| robots.txt wasn't served, or not as written | Bytes checked before the announcement; the log has each answer's status |
| A tool or a person fetched it as `bingbot` | Only verified Bing addresses count, and nobody uses a Bing tool on these hosts |
| The line makes the file invalid | Not excluded: reading D above |

A page that is not fetched has more possible causes: the crawler hasn't got to it, or the `Crawl-delay` line slows it. So
rule 4 and the chance below apply.

## Rules for the log

Rules 1 to 5 are those of `rl315` to `rl317`, and the dates are UTC.

1. Only rows of `bingbot` from an address on Bing's list count. Not `adidxbot`, `BingPreview` or `MicrosoftPreview`.
2. Only a `GET` answered with 200, after Bingbot first read that host's robots.txt with a 200.
3. **Fetched:** one such row. Final when a second date agrees, on any page of the same group of five.
4. **Not fetched** needs all of these: 14 days since Bingbot's first `/ok/` page on the host; `/ok/` pages fetched at
   least three times, on at least two dates; robots.txt read before and again during those days; no missing log day; and a
   chance under 0.05 (below). Until then the cell is `pending`. If no `/ok/` page was fetched within 42 days after the
   announcement, it is `inconclusive`. If one was, the cell is read until it meets this rule, at most 56 days after the
   announcement, and is `inconclusive` if it still doesn't. One fetch in that time ends "not fetched" for good.
5. If a tool was used anyway, Bingbot's rows on the host within 60 minutes after it don't count.
6. A host's robots.txt must have been answered with 200 each time. Another answer sets aside that host's rows until the next 200.

The chance: if every page were equally likely to be picked, a crawler that opened `k` different pages of the ten
in the two other groups of five would miss all five of this one with probability C(10,k)/C(15,k), 0.042 at `k` = 6. For `/y/` in reading C, the
ten are `/x/` and `/ok/`. It is a guide, not a proof: Bingbot doesn't pick pages evenly.

## Verdicts, for each pair

| Verdict | Needs |
|---|---|
| **Provisional: the rules below the line don't bind Bingbot** | `/x/` on the test host fetched on two dates; on the control no `/x/` page fetched and a chance under 0.05 |
| **Final: the same** | the same, and `/x/` on the control not fetched by rule 4 |
| ... and the empty group counts (A or D) | `/y/` on the test host fetched on two dates |
| ... and it falls back to `*` (C) | `/y/` on the test host not fetched by rule 4, and on the control fetched on two dates |
| **Final: the line doesn't end the group (B)** | `/x/` on the test host not fetched by rule 4, `/y/` there fetched on two dates, and no `/x/` page fetched on the control |
| **Set aside** | an `/x/` page fetched on the control: Bingbot then doesn't read the plain file as expected |
| **Inconclusive** | anything else at the last reading |

- The pairs are read apart. The two controls are the same file, so an `/x/` page fetched on one of them puts the other
  pair in doubt too, and the report says so.
- A result holds for Bingbot and these two lines, not for other fields or Bing's other crawlers.
- Nothing changes in the package before a final verdict. Under A the matcher is right as it is.

## Dates

D is the UTC date of the announcement. Bingbot took about 31 hours to its first robots.txt on `rl315` to `rl317`, and fetched open
pages that day and the next. On `rl63` it took 39 days, so these are the earliest dates, not promises.

| Reading | When |
|---|---|
| First look, live log | D + 2 |
| "Fetched" on two dates, provisional verdict | D + 3 at the earliest |
| First possible "not fetched", final verdict | D + 16, from 12:30 UTC, when the log of D + 15 is archived |
| No `/ok/` page by then: inconclusive | D + 42 |
| Last reading | D + 56, its log on D + 57 |

Rule 4 may come later than D + 16 because it needs a second read of robots.txt. By 2027-01-01 Bingbot had come back
for it on `rl317`, and not on `rl315` and `rl316`.
