# Crawler probes: robots.txt redirects, size, and escaped special characters (ROBO-ogwchglq, ROBO-yzkpvkfg)

- Status: hosts live and announced on 2026-12-13. First log reading the same day (cutoff `2026-12-13T10:04Z`): the
  number of redirects Google and Yandex follow. Every other cell is `pending`.
- Hosts: only the lab hosts `rl294.turczynski.pl` to `rl300.turczynski.pl`, served by `cloudflare-edge`
  (`platform/edge-proxy/robots-lab.js`). No private-corpus host appears here.
- Evidence: the edge access log, verified crawler addresses only. A user agent alone proves nothing.
- Related: [engine-fetch-rules-sources.md](engine-fetch-rules-sources.md) (what each engine documents),
  [reserved-escapes.md](reserved-escapes.md) (the code layer), [rfc9309-matcher.md](rfc9309-matcher.md)
  §3.2 and §4.5, and [sitemap-url-crawler-readings.md](sitemap-url-crawler-readings.md) (the same method).

The reading rules below were written before any crawler was told of the hosts.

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

A missing fetch is weak evidence, so each reading needs its controls first.

- **Redirects.** The highest `/hop-N.txt` a crawler requests on `rl298` is the number it follows. On any host: a `/p/`
  page fetched after the crawler read that robots.txt means it treated the host as open. `/ok/` fetched and `/p/` not,
  14 days after the first `/ok/` fetch, means the rules applied. Neither fetched, while `rl294`'s `/ok/` was, means
  closed or not crawled yet, and stays `inconclusive` until the crawler has asked for that robots.txt again.
- **Size.** The cut is before the lowest `/sN/` fetched. It is after the one below only once every higher one and `/ok/`
  have been fetched too. All of `/s1/` to `/s8/` fetched means the file was ignored.
- **Escapes.** A target fetched means the rule does not match it. A target not fetched means the rule matches only when
  the crawler fetched the `/g/` target with the same spelling, and left `/p/` and `/f/` alone. If a crawler rewrites a
  spelling under `/g/`, its rows under that spelling cannot be told apart.
- A fetch made before the crawler read that host's robots.txt does not count.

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

Read at `2026-12-13T10:04Z`, verified crawler rows only.

| Engine | Redirects followed | Past the limit | Size cut | `%2A`, `%24` in a rule | Lone `%` |
|---|---|---|---|---|---|
| Google | 5, 2026-12-13, crawler log | pending | pending | pending | pending |
| Bing | pending: no robots.txt requested yet | pending | pending | pending | pending |
| Yandex | 4 on `rl295` and `rl297`, 2026-12-13, crawler log; `rl298` not requested yet | pending | pending | pending | pending |

- **Google.** Googlebot requested `/robots.txt` and `/hop-1.txt` to `/hop-5.txt` on `rl295` (`09:52:57Z`), `rl296`
  (`09:53:12Z`), `rl297` (`09:53:25Z`) and `rl298` (`09:53:41Z`). On `rl295` the fifth hop is the `200`. On the other three
  it is one more `301`, and `/hop-6.txt` was never requested. That agrees with the five hops Google documents. Google asked
  for each `/sitemap.xml` in the same second, past its limit too, so it did not hold that request back.
- **Yandex.** YandexBot requested `/robots.txt` and `/hop-1.txt` to `/hop-4.txt` on `rl297` (`09:52:17Z`) and on `rl295`
  (`09:52:33Z` and `09:52:34Z`, more than one chain), and never `/hop-5.txt`. So it did not reach the `200` behind five
  redirects, the number RFC 9309 asks crawlers to follow at least. It fetched `/` on both hosts within a second, and the
  rules there do not cover `/`, so that fetch says only that it did not treat the host as closed. This is one date.
- **Not decided here.** robotstxtr's `yandex` ruleset follows five redirects as an application choice
  ([engine-fetch-rules-sources.md](engine-fetch-rules-sources.md)). Whether to change it waits for a second date and for
  the "past the limit" reading.

The tool checks (Search Console, Bing's and Yandex's testers) are a separate tier and are also pending. Yandex's
analyzer refuses any redirected robots.txt (2026-11-27), so questions 1 and the "past the limit" column rest on its
crawler's log alone.

When both issues close, delete the DNS records of `rl294` to `rl300`.
