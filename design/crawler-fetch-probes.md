# Crawler probes: robots.txt redirects, size, and escaped special characters (ROBO-ogwchglq, ROBO-yzkpvkfg)

- Status: hosts live and announced on 2026-12-13. Log readings on 2026-12-13 (cutoff `2026-12-13T10:04Z`),
  2026-12-14 (cutoff `2026-12-14T18:39Z`) and 2026-12-17 (cutoff `2026-12-17T10:36Z`).
  Every reading that rests on a missing fetch stays `pending` until 14 days after its
  control is fetched: about 2026-12-28 at the earliest.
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

Read at `2026-12-17T10:36Z`, verified crawler rows only, hosts `rl294` to `rl300` (first reading `2026-12-13T10:04Z`).

| Engine | Redirects followed | Past the limit | Size cut | `%2A`, `%24` in a rule | Lone `%` |
|---|---|---|---|---|---|
| Google | 5, December 13, 14 and 16, 2026 | pending | before byte 1,099,985 (`/s8/` fetched); lower side pending | pending | pending |
| Bing | 10 on `rl297` and `rl298`, 2026-12-15 | open on `rl298` (`/p/` fetched) | `/s4/` fetched, consistent with a 500 KiB window or a shorter one | pending | pending |
| Yandex | 4 on `rl295` and `rl297`, 2026-12-13 only; `rl296` and `rl298` not requested yet | pending | pending | pending | pending |

- **Google.** Googlebot requested `/robots.txt` and `/hop-1.txt` to `/hop-5.txt` on `rl295` (`09:52:57Z`), `rl296`
  (`09:53:12Z`), `rl297` (`09:53:25Z`) and `rl298` (`09:53:41Z`) on 2026-12-13. On `rl295` the fifth hop is the `200`.
  On the other three it is one more `301`, and `/hop-6.txt` was never requested. By 2026-12-14 it had walked `rl295` to
  the `200` four times and `rl296` to `rl298` twice each, never past `/hop-5.txt`. That agrees with the five hops Google
  documents. Google asked for each `/sitemap.xml` in the same second, past its limit too, so it did not hold that
  request back. Past the limit: no `/p/` page fetched yet, and `/ok/` on `rl297` fetched, so the absence counts from
  there.
- **Google, size.** Googlebot fetched `/s8/` on `rl299` on 2026-12-13 (`13:52Z`) and 2026-12-14 (`08:46Z`), each
  within 4 seconds of reading robots.txt. So the cut is somewhere before byte 1,099,985. That is an upper bound only: it
  fits the documented 500 KiB and is no evidence that Google reads more than RFC 9309's minimum. The deciding pools are
  `/s4/` (512,000) and `/s5/` (524,288), not fetched yet.
- **Google, escapes.** On `rl300`, Googlebot fetched `/b/foo-$` and `/c/foo-%24x`, each after reading robots.txt, so if
  the host proves readable a rule's `%24` does not match a raw `$`, and a rule's raw `$` does not match `%24`. GoogleOther,
  a separate token under the same `*` group, also fetched `/a/file-*.html` and `/d/%25`: for it, `%2A` did not stop a
  raw `*`, nor a lone `%` a `%25`. Googlebot has not fetched those two. The `/g/` controls were fetched with their
  spelling kept. Googlebot fetched `/ok/` on 2026-12-16 at 05:58:28Z.
  Neither `/f/` target nor `/p/` has been fetched. Check again from 2026-12-30.
- **Bing.** Bingbot followed all five and six redirects on `rl295` and `rl296` on 2026-12-14. On 2026-12-15 it
  reached `/hop-10.txt` on `rl297` (200 at 02:12:43Z) and `rl298` (301 at 03:45:36Z, 06:55:18Z and 10:07:02Z).
  It never requested hop 11. It fetched `/p/` on `rl298` at 10:07:12Z, treating the host as open.
- **Bing, size.** On `rl299` Bingbot fetched `/s5/`, `/s7/` and `/s8/` on 2026-12-14, then both `/s4/` pages
  and one `/s6/` page on 2026-12-15. The `/s4/` rule starts at zero-based offset 512,000, just beyond a
  500 KiB window. A shorter window or an ignored file could also explain those fetches. Pools `/s1/` through
  `/s3/` remain unfetched. ROBO-moletvux covers exact boundaries and split lines.
- **Bing, escapes.** On `rl300` Bingbot fetched `/a/file-*.html`, `/b/foo-$` and the corresponding raw `/g/`
  controls. It fetched `/ok/` on 2026-12-15 at 14:03:41Z. Neither `/f/` target nor `/p/` has been fetched.
  Check readability again from 2026-12-29.
- **Yandex.** YandexBot requested `/robots.txt` and `/hop-1.txt` to `/hop-4.txt` on `rl297` (`09:52:17Z`) and on `rl295`
  (`09:52:33Z` and `09:52:34Z`, more than one chain), and never `/hop-5.txt`. So it did not reach the `200` behind five
  redirects, the number RFC 9309 asks crawlers to follow at least. It fetched `/` on both hosts within a second, and the
  rules there do not cover `/`, so that fetch says only that it did not treat the host as closed. This is one date: the
  log has no verified YandexBot row after `2026-12-13T09:53:11Z`, on any host.
- **Not decided here.** robotstxtr follows five redirects for every ruleset, as one fetch setting
  (`acquire_redirect_limit`), and ADR 0001 rules out a count per ruleset. So a fifth redirect is followed under `yandex`
  too, where YandexBot stopped, and nothing in the result says so. What to do about that waits for a second date and for
  the "past the limit" reading.

The tool checks (Search Console, Bing's and Yandex's testers) are a separate tier and are also pending. Yandex's
analyzer refused the one redirected robots.txt it was given (2026-11-27, `http` to `https` on `rl64`, error
`ANALYZE_ROBOTSTXT__REDIRECT_NOT_SUPPORTED`; robotstxtyandex, `docs/PROBE_COLLECTION_DECISION_2026-11-27.md`), so for
Yandex the redirect questions rest on its crawler's log.

Not covered: a redirect from `https` to `http`. The owner dropped it on 2026-12-02, because the zone forces HTTPS before
the worker runs, so the `http` step would never be logged.

When both issues close, delete the DNS records of `rl294` to `rl300`.
