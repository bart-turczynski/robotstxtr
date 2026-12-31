# Crawler probes: robots.txt redirects, size, and escaped special characters (ROBO-ogwchglq, ROBO-yzkpvkfg)

- Status: hosts live and announced on 2026-12-13. Log readings on 2026-12-13 (cutoff `2026-12-13T10:04Z`),
  2026-12-14 (cutoff `2026-12-14T18:39Z`), 2026-12-17 (cutoff `2026-12-17T10:36Z`), 2026-12-22, 2026-12-25
  (cutoff: the end of 2026-12-24) and 2026-12-31 (cutoff `2026-12-31T12:00Z`; Bing's size on `rl299` and the escapes on
  `rl300` only). That was the last reading. A cell without evidence says "no evidence".
- Hosts: only the lab hosts `rl294.turczynski.pl` to `rl300.turczynski.pl`, served by `cloudflare-edge`
  (`platform/edge-proxy/robots-lab.js`). No private-corpus host appears here.
- Evidence: the edge access log, verified crawler addresses only. A user agent alone proves nothing.
- Related: [engine-fetch-rules-sources.md](engine-fetch-rules-sources.md) (what each engine documents),
  [reserved-escapes.md](reserved-escapes.md) (the code layer), [rfc9309-matcher.md](rfc9309-matcher.md)
  §3.2 and §4.5, and [sitemap-url-crawler-readings.md](sitemap-url-crawler-readings.md) (the same method).

The reading rules below were written before any crawler was told of the hosts. A review tightened them later the same
day, when no crawler had fetched any page but a homepage, so no reading came before its rule.

## Questions

1. How many redirects does each crawler follow to reach a robots.txt, and what does it do with the host past its
   limit? Yandex documents no count and Bing documents nothing (ADR 0001, open questions 3 and 7).
2. Where does each crawler stop reading an oversized robots.txt? Bing documents no limit.
3. Does a `%2A` or `%24` in a rule match a raw `*` or `$` in the URL, as RFC 9309 Figure 6 says? None of the
   vendored Google, Bing and Yandex matchers does that.
4. Does a lone `%` in a rule match `%25` in the URL?

## Hosts

Every host has a homepage and a `/sitemap.xml` that list all its pages. No robots.txt names the sitemap.

| Host | robots.txt | Pages |
|---|---|---|
| `rl294` | `200` at once (control) | two under `/ok/`, two under `/p/` |
| `rl295` | 5 redirects, then `200` | the same |
| `rl296` | 6 redirects, then `200` | the same |
| `rl297` | 10 redirects, then `200` | the same |
| `rl298` | 20 redirects, then `200` | the same |
| `rl299` | `200`, 1,100,000 bytes | two under each of `/s1/` to `/s8/`, two under `/ok/` |
| `rl300` | `200`, the rules in "Escapes" | the targets there, one under `/p/`, one under `/ok/` |

On `rl294` to `rl298` each redirect is a `301` to the next file on the same host, `/hop-1.txt` and up, so every step
is its own log row. The rules are always `User-agent: *` and `Disallow: /p/`.

### Size

`rl299` has one `User-agent: *` group, comment padding and no blank line.

| Rule | First byte of the line | Why there |
|---|---|---|
| `/s1/` | 14 | top of the file |
| `/s2/` | 499,985 | ends at 500,000 |
| `/s3/` | 500,100 | past 500,000, before 512,000 (500 KiB) |
| `/s4/` | 512,000 | past 500 KiB |
| `/s5/` | 524,288 | past 512 KiB |
| `/s6/` | 1,000,100 | past 1,000,000 |
| `/s7/` | 1,048,600 | past 1 MiB |
| `/s8/` | 1,099,985 | last line |

### Escapes

`rl300` has one `User-agent: *` group.

| Rule | Targets |
|---|---|
| `/a/file-%2A.html` | `/a/file-*.html`, `/a/file-%2A.html`, `/a/file-%2a.html` |
| `/b/foo-%24` | `/b/foo-$`, `/b/foo-%24` |
| `/c/foo-$x` | `/c/foo-$x`, `/c/foo-%24x` |
| `/d/%$` | `/d/%25` |
| `/e/%25$` | `/e/%25` |
| `/f/file-*.html` (control: blocks both) | `/f/file-*.html`, `/f/file-%2A.html` |
| `/p/` (control: blocked) | one page |
| none (control: open) | `/g/file-*.html`, `/g/file-%2A.html`, `/g/file-%2a.html`, `/g/foo-$`, `/g/foo-%24`, `/g/%25`, one page under `/ok/` |

No target holds a lone `%`. Cloudflare answers such a path with its own `400` before the worker runs, so it would leave
no log row, and a crawler that rewrote it to `%25` would blur the `%25` rows. Whether a raw `/d/%` is blocked is
therefore not measured here.

## Reading rules

A missing fetch is weak evidence, so every reading that rests on one needs its controls and a waiting period. "Skipped"
below means: not fetched within 14 days after the crawler first fetched the named control, and the crawler read that
host's robots.txt before and during those days. Until then the cell is `pending`. A page fetched before the crawler read
that host's robots.txt does not count.

- **Redirects, the number.** The highest `/hop-N.txt` a crawler requests on any host whose chain is longer than N. A
  crawler that reaches `/hop-20.txt` on `rl298` follows at least 20.
- **Redirects, past the limit.** A `/p/` page fetched means the crawler treated the host as open. An `/ok/` page fetched
  and both `/p/` pages skipped (control: that `/ok/` page) means the rules applied. Neither, with the `/ok/` pages
  skipped (control: an `/ok/` page of `rl294`), suggests a closed host; a fetch of the homepage `/` speaks against that,
  and such a mix is `inconclusive`.
- **Size.** The cut is before the lowest `/sN/` fetched: one fetched page is enough. It is after the pool below only when
  both pages of that pool are skipped (controls: every higher pool and `/ok/`). That side is only as good as the absence.
  All of `/s1/` to `/s8/` fetched means the file was ignored.
- **Escapes.** First the host must be readable: both `/f/` targets and the `/p/` page skipped (control: `/ok/`). If one of
  them is fetched, the crawler ignored the file and no target says anything. Then a target fetched means its rule does
  not match it. A target skipped means its rule matches it, only with the `/g/` target of the same spelling as the
  control. If a crawler rewrites a spelling under `/g/`, its rows under that spelling cannot be told apart.

## Live check after the deploy

2026-12-13, `09:31Z` and `09:33Z`, before any DNS record existed (the requests named Cloudflare's address themselves).
Worker versions `9943b66d` (cloudflare-edge !152) and `aba8e703` (!153, which removed the lone-`%` targets).

- `rl294` to `rl298` reach the `200` after exactly 0, 5, 6, 10 and 20 redirects.
- `rl299` sends 1,100,000 bytes, SHA-256 `33824de45ea03891c67ba7f6272418e1677dbfda2651b043216bda8e6e6da6bd`.
- `rl300` answers every target with a `200`, and the access log holds each path as sent: raw `*` and `$` stay raw, and
  `%2a` and `%2A` stay apart.
- A path with a lone `%` gets Cloudflare's `400`, on `rl300` and on `rl285` alike.

## Discovery log

2026-12-13. The seven DNS records were created at about `09:50Z`.

- IndexNow, every sitemap URL of each host: Bing `202` and Yandex `202` for all seven, `09:51:55Z` to `09:52:08Z`.
- Search Console, property `sc-domain:turczynski.pl`: the seven sitemaps submitted from about `09:52Z`. All read the same
  day with status "Success" and every page found (5 on `rl294` to `rl298`, 19 on `rl299`, 20 on `rl300`).

## Results

Read on 2026-12-22 from ten-day `logs:query` captures per engine and host (`rl294` to `rl300`), and brought
up to the end of 2026-12-24 on 2026-12-25. Bing's size and the escapes were read again on 2026-12-31, when their
14-day windows had ended. Times are UTC. Redirect and page requests are paired by crawler, host and time, without assuming
the same client made both. Googlebot desktop fetched robots.txt and Googlebot smartphone fetched pages.

| Engine | Redirects followed | Past the limit | Size cut | `%2A`, `%24` in a rule | Lone `%` |
|---|---|---|---|---|---|
| Google | 5, December 13, 14, 16, 20 and 21, 2026 | open on `rl297` and `rl296`, one date each; no page of `rl298` but `/` | `/s8/` fetched on 2026-12-14; documented as 500 KiB | `%24` does not match a raw `$`; `%2A` inconclusive | inconclusive |
| Bing | 10, December 15, 19, 21, 23 and 24, 2026 | open on `rl298`: `/p/` fetched on December 15, 19, 21 and 23 | between 500,100 and 512,000 bytes: every pool from `/s4/` up fetched, none of `/s1/` to `/s3/` in 14 days | neither matches the raw character | no evidence |
| Yandex | 4 on `rl295` and `rl297`, 2026-12-13 only | not measured | not measured | not measured | not measured |

- **Google.** Googlebot requested `/robots.txt` and `/hop-1.txt` to `/hop-5.txt` on `rl295` (`09:52:57Z`), `rl296`
  (`09:53:12Z`), `rl297` (`09:53:25Z`) and `rl298` (`09:53:41Z`) on 2026-12-13. On `rl295` the fifth hop is the `200`.
  On the other three it is one more `301`, and `/hop-6.txt` was never requested. By 2026-12-14 it had walked `rl295` to
  the `200` four times and `rl296` to `rl298` twice each, never past `/hop-5.txt`. That agrees with the five hops Google
  documents. Google asked for each `/sitemap.xml` in the same second, past its limit too, so it did not hold that
  request back. On December 20 on `rl297`, hop 5 returned `301` at 08:49:33.214Z and a protected
  `/p/` page returned `200` at 08:49:33.316Z. On December 21 on `rl296`, the corresponding times were
  10:20:02Z and 20:05:29Z. On `rl298` neither `/p/` nor `/ok/` appeared.
- **Google, size.** On `rl299` GoogleOther fetched `/s8/` on 2026-12-13 (`13:52Z`) and Googlebot fetched
  the same page on 2026-12-14 (`08:46Z`). If Googlebot used the file, the final rule at offset
  1,099,985 did not stop it. This fits the documented 500 KiB. By 2026-12-31 Googlebot had fetched no other
  `/sN/` page and no `/ok/` page, so the log says nothing more about its cut.
- **Bing.** Bingbot followed all five and six redirects on `rl295` and `rl296` on 2026-12-14. On 2026-12-15 it
  reached `/hop-10.txt` on `rl297` (200 at 02:12:43Z) and `rl298` (301 at 03:45:36Z, 06:55:18Z and 10:07:02Z).
  On December 19, 21 and 23 it again reached the `200` on `rl297` (15:26:09Z, 10:43:39Z and 06:07:24Z).
  On `rl298` all fifteen chains ran from robots.txt through hop 10 with no hop 11. The same protected
  page returned `200` after the third chain on four of the five days, and an `/ok/` page on all five. So Bingbot
  follows ten redirects and crawls a host whose robots.txt lies behind more as if it had none.

  | Date | `rl298` hop 10 (`301`, UTC) | `/p/` (`200`, UTC) |
  |---|---|---|
  | 2026-12-15 | 03:45:36, 06:55:18, 10:07:02 | 10:07:12 |
  | 2026-12-19 | 13:19:48, 13:40:17, 13:55:29 | 15:18:58 |
  | 2026-12-21 | 08:38:53, 08:52:27, 09:13:56 | 10:39:38 |
  | 2026-12-23 | 03:56:47, 04:11:36, 04:41:31 | 05:56:49 |
  | 2026-12-24 | 23:14:50, 23:27:34, 23:49:45 | not by the cutoff, ten minutes later |

- **Bing, size.** Bingbot reads a long file up to a point between 500,100 and 512,000 bytes and ignores the rules
  after it. On `rl299` it read robots.txt on 2026-12-14 at 17:02:08Z and then fetched pages from every pool from `/s4/`
  to `/s8/` and one `/ok/` page. The last of those pools to get its first fetch was `/s6/`, on 2026-12-15 at
  13:19:10Z, so the 14 days ended on 2026-12-29 at 13:19:10Z. In them Bingbot read robots.txt six more times
  (December 18, 21, 23, 25, 26 and 28), and by their end it had fetched pages of `/s4/` to `/s8/` 23 times. It
  fetched none of the six pages under `/s1/`, `/s2/` and `/s3/`. So it does not ignore the file. It read the `/s3/`
  rule, which starts at byte 500,100, and did not apply the `/s4/` rule, which starts at byte 512,000. A window of
  500 KiB (512,000 bytes) fits; the exact byte is not measured. The upper bound rests on fetches, the lower one on
  their absence. Since 2026-12-31 the package reads the first 512,000 bytes as Bing (#238).
- **Yandex.** YandexBot requested `/robots.txt` and `/hop-1.txt` to `/hop-4.txt` on `rl297` (`09:52:17Z`) and on `rl295`
  (`09:52:33Z` and `09:52:34Z`, more than one chain), and never `/hop-5.txt`. So it did not reach the `200` behind five
  redirects, the number RFC 9309 asks crawlers to follow at least. It fetched `/` on both hosts within a second, and the
  rules there do not cover `/`, so that fetch says only that it did not treat the host as closed. This is one date, and
  it stays one: by the end of 2026-12-24 the log had no verified YandexBot row after `2026-12-13T09:53:11Z` on these
  seven hosts, so the waiting stopped on 2026-12-25. The other Yandex cells are not measured.
- **What the package does with this.** The fetch follows five redirects by default for every ruleset, as one setting
  (`redirect_limit`). Since ADR 0001's amendment of 2026-12-23 each ruleset also reads the chain's length: past 5 under
  `google`, 5 under `yandex` and 10 under `bing` a file that was reached is not credited to that engine
  (`engine_redirect_limits_v1()`). Ten is the number above. Since 2026-12-26 `bing` answers `allow_all` `[observed]`
  for a chain past ten, as the table above shows (#125). A fetch that stopped sooner stays undecided, since Bingbot
  would go on. Yandex keeps five: one date of four is too little to move
  it, so on a chain of exactly five robotstxtr reads a file that YandexBot did not ask for on that date.

### Escape observations on `rl300`

Read on 2026-12-31. The host is readable for both crawlers: neither fetched an `/f/` target or the `/p/` page within
14 days of its first `/ok/` fetch, and each read robots.txt before and during those days.

| Crawler | First `/ok/` | 14 days ended | robots.txt reads in between |
|---|---|---|---|
| Bingbot | 2026-12-15 14:03:41 | 2026-12-29 14:03:41 | 7 |
| Googlebot | 2026-12-16 05:58:28 | 2026-12-30 05:58:28 | 10 |
| YandexBot | none | no start | none |

"Skipped" means: not fetched within 14 days of the crawler's first fetch of the `/g/` page with the same spelling. "No
evidence" means that the crawler never fetched that `/g/` page either. Dates are in December 2026.

| Rule | Target | Googlebot | Bingbot |
|---|---|---|---|
| `/a/file-%2A.html` | `/a/file-*.html` | skipped, inconclusive (below) | fetched Dec 15, 19, 21, 23, 24, 27: no match |
| `/a/file-%2A.html` | `/a/file-%2A.html` | no evidence | no evidence |
| `/a/file-%2A.html` | `/a/file-%2a.html` | no evidence | no evidence |
| `/b/foo-%24` | `/b/foo-$` | fetched Dec 13, 28: no match | fetched Dec 14: no match |
| `/b/foo-%24` | `/b/foo-%24` | skipped: match | skipped: match |
| `/c/foo-$x` | `/c/foo-$x` | skipped: match | skipped: match |
| `/c/foo-$x` | `/c/foo-%24x` | fetched Dec 13: no match | skipped, inconclusive (below) |
| `/d/%$` | `/d/%25` | skipped, inconclusive (below) | no evidence |
| `/e/%25$` | `/e/%25` | skipped: match | no evidence |

YandexBot fetched no page here, so all its cells are "no evidence".

- **What the fetches show.** A `%24` in a rule does not match a raw `$` for either crawler, and a `%2A` does not match
  a raw `*` for Bingbot. That is not what RFC 9309 Figure 6 asks for, and it is what the vendored matchers do.
- **Three cells are inconclusive.** The reading rule would call each a match, but a skip is weak here: Googlebot never
  fetched two of the seven pages that no rule covers, and Bingbot three. GoogleOther fetched `/a/file-*.html` and
  `/d/%25` under the same group, and Search Console's live test called `/d/%25` allowed (#126). For `/c/foo-%24x`,
  Bingbot fetched its control once, and the vendored Bing matcher answers "allowed". This judgment was made after the
  data was seen.

GoogleOther, a separate token, fetched `/a/file-*.html`, `/b/foo-$`, `/c/foo-%24x` and `/d/%25`
on December 13. Its `/g/` requests included `file-%2A.html`. It has no `/ok/` fetch of its own.
Do not use these rows to fill Googlebot cells. The three Google-InspectionTool requests of December 26, 10:35Z to
10:43Z, were our own live tests (#126) and are left out too.

### Other surfaces and limits

The tool checks (Search Console, Bing's and Yandex's testers) are a separate tier; the answers on record are in
[reserved-escapes.md](reserved-escapes.md), "Per reader". Yandex's
analyzer refused the one redirected robots.txt it was given (2026-11-27, `http` to `https` on `rl64`, error
`ANALYZE_ROBOTSTXT__REDIRECT_NOT_SUPPORTED`; robotstxtyandex, `docs/PROBE_COLLECTION_DECISION_2026-11-27.md`), so for
Yandex the redirect questions rest on its crawler's log.

Not covered: a redirect from `https` to `http`. The owner dropped it on 2026-12-02, because the zone forces HTTPS before
the worker runs, so the `http` step would never be logged.

When both issues close, delete the DNS records of `rl294` to `rl300`.
