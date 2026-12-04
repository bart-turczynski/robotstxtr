# Crawler readings of malformed Sitemap URLs (ROBO-vszgcrkb)

- Status: probe set and robotstxtr's own readings, 2026-12-04 (phase 1).
  Every engine cell is `pending`.
- Hosts: only the lab host `rl128.turczynski.pl` and `example.*` names. No
  private-corpus host appears here.
- Related: ADR 0003 (`design/adr/0003-url-readings-and-step-layer.md`), whose
  step catalog lists the empty authority as a robotstxtr byte-precheck gap;
  ROBO-lrzrdsrx (the Sitemap empty-authority check); ROBO-ujuviczh (the
  empty authority in the origin key); BING-xzrzvdrk in robotstxt-cpp-bing
  (it shares the Bing hosts and the browser lease).

## Why

robotstxtr refuses a Sitemap value with an empty authority
(`https:///example.com/s.xml`), as RFC 9110 §4.2.1 and §4.2.2 say a recipient
must (`sitemap_value_precheck()`, ROBO-lrzrdsrx). ROBO-ujuviczh applies the
same refusal to the origin key. That is right for robotstxtr's own reading.
But a triple slash is a plain typo, and a search crawler may recover the host
the WHATWG way and skip the extra slashes. The same goes for a backslash, a
shorthand IPv4 address, stray whitespace, a missing scheme or a relative path.

If Google, Bing or Yandex recover such a value, the validator should say
"invalid per RFC 9110, but crawler X reads it as host Y". It should not imply
the line does nothing. This document holds the probe set that finds out, and
the results table it fills in. Which layer reports a crawler's reading (ADR
0003's step layer or the engine profiles) is a separate decision, made after
the results are in. Any code change gets its own issue.

## The inputs

Each case points at its own path `/sm/<case>.xml` on `rl128.turczynski.pl`, so
that one log row names one input. A crawler that rewrites a value may still
fetch a recognizable path. The "Likely recovered URL" column gives the WHATWG
URL Standard reading, which is the likeliest recovery, resolved against the
robots.txt URL `https://rl128.turczynski.pl/robots.txt`. It is a guess for
reading the logs, not a result.

In the `Sitemap:` lines, `<TAB>` stands for one U+0009 byte and `<SP>` for
one space, written so only where a line ends in spaces. Other spaces are
literal. `ｒｌ` is U+FF52 U+FF4C (FULLWIDTH LATIN SMALL LETTER R, L).

| Case | Input | Exact line | Likely recovered URL (WHATWG) |
|---|---|---|---|
| 1 | Empty authority | `Sitemap: https:///rl128.turczynski.pl/sm/c1.xml` | `https://rl128.turczynski.pl/sm/c1.xml` |
| 2a | Backslashes after the scheme | `Sitemap: https:\\rl128.turczynski.pl\sm\c2a.xml` | `https://rl128.turczynski.pl/sm/c2a.xml` |
| 2b | Backslash ending the host | `Sitemap: https://rl128.turczynski.pl\sm\c2b.xml` | `https://rl128.turczynski.pl/sm/c2b.xml` |
| 2c | Backslash in the path only | `Sitemap: https://rl128.turczynski.pl/sm\c2c.xml` | `https://rl128.turczynski.pl/sm/c2c.xml` (literal reading: `/sm%5Cc2c.xml`) |
| 3 | Shorthand IPv4 | `Sitemap: http://127.1/sm/c3.xml` | `http://127.0.0.1/sm/c3.xml` (loopback) |
| 4a | Leading tab | `Sitemap:<TAB>https://rl128.turczynski.pl/sm/c4a.xml` | `https://rl128.turczynski.pl/sm/c4a.xml` |
| 4a-t | Trailing tab | `Sitemap: https://rl128.turczynski.pl/sm/c4a-t.xml<TAB>` | `https://rl128.turczynski.pl/sm/c4a-t.xml` |
| 4a-s | Surrounding spaces (three each side) | `Sitemap:   https://rl128.turczynski.pl/sm/c4a-s.xml<SP><SP><SP>` | `https://rl128.turczynski.pl/sm/c4a-s.xml` |
| 4b | Inner space | `Sitemap: https://rl128.turczynski.pl/sm/c4b x.xml` | `https://rl128.turczynski.pl/sm/c4b%20x.xml` |
| 5a | Missing scheme, `//host` | `Sitemap: //rl128.turczynski.pl/sm/c5a.xml` | `https://rl128.turczynski.pl/sm/c5a.xml` |
| 5b | Missing scheme, `host/path` | `Sitemap: rl128.turczynski.pl/sm/c5b.xml` | `https://rl128.turczynski.pl/rl128.turczynski.pl/sm/c5b.xml` (relative), or `https://rl128.turczynski.pl/sm/c5b.xml` (scheme guessed) |
| 6a | Relative, root path | `Sitemap: /sm/c6a.xml` | `https://rl128.turczynski.pl/sm/c6a.xml` |
| 6b | Relative, bare path | `Sitemap: sm/c6b.xml` | `https://rl128.turczynski.pl/sm/c6b.xml` |
| 7 | Non-ASCII (fullwidth) host | `Sitemap: https://ｒｌ128.turczynski.pl/sm/c7.xml` | `https://rl128.turczynski.pl/sm/c7.xml` (UTS #46 maps fullwidth letters to ASCII) |
| 8 | Upper-case scheme and host | `Sitemap: HTTPS://RL128.TURCZYNSKI.PL/sm/c8.xml` | `https://rl128.turczynski.pl/sm/c8.xml` |

Case 7 is a fullwidth spelling of rl128, not a true IDN label: it needs no new
DNS record or route. A true IDN label (`rł…`) would need a punycode record and
stays optional.

### Controls

| Control | Line | Expected |
|---|---|---|
| Well-formed | `Sitemap: https://rl128.turczynski.pl/sm/control.xml` | accepted by every tool; fetched by every crawler before any "not fetched" cell counts |
| Empty value | `Sitemap:` | flagged (the Bing Tester's analyzer marks it: recorded behavior) |
| Not a URL | `Sitemap: not a url` | flagged |
| Rules applied | `User-agent: *` / `Disallow: /c/`, test path `/c/x` | disallowed: proves the tool evaluated this body |

## The probe body

One body carries every case and control, so a tester check costs one
submission and the served file needs one host. It is UTF-8, LF line ends, 21
lines, 758 bytes, SHA-256
`ab72c2c55792c8a410d93699a15bc6dbad0e2c78c65076d0e41f1bcc04d09999`. The
lines in order:

```text
User-agent: *
Disallow: /c/

Sitemap: https://rl128.turczynski.pl/sm/control.xml
Sitemap:
Sitemap: not a url
Sitemap: https:///rl128.turczynski.pl/sm/c1.xml
Sitemap: https:\\rl128.turczynski.pl\sm\c2a.xml
Sitemap: https://rl128.turczynski.pl\sm\c2b.xml
Sitemap: https://rl128.turczynski.pl/sm\c2c.xml
Sitemap: http://127.1/sm/c3.xml
Sitemap:<TAB>https://rl128.turczynski.pl/sm/c4a.xml
Sitemap: https://rl128.turczynski.pl/sm/c4a-t.xml<TAB>
Sitemap:   https://rl128.turczynski.pl/sm/c4a-s.xml<SP><SP><SP>
Sitemap: https://rl128.turczynski.pl/sm/c4b x.xml
Sitemap: //rl128.turczynski.pl/sm/c5a.xml
Sitemap: rl128.turczynski.pl/sm/c5b.xml
Sitemap: /sm/c6a.xml
Sitemap: sm/c6b.xml
Sitemap: https://ｒｌ128.turczynski.pl/sm/c7.xml
Sitemap: HTTPS://RL128.TURCZYNSKI.PL/sm/c8.xml
```

Replace each `<TAB>` with one U+0009 byte and each `<SP>` with one space
(the `c4a-s` line ends in three), and end the file with one LF. The hash above is of those
bytes; the edge constant must match it.

The same body serves two uses:

- **Submitted body** (Bing Tester, Yandex analyzer): pasted into the tool.
  The `rl128` URLs need not resolve for these tiers.
- **Served file** at `https://rl128.turczynski.pl/robots.txt` (crawler tier,
  Yandex "Verify from the site"). The edge answers every `/sm/*` path, and any
  other unknown path, with 200 and a one-URL sitemap or with 404: either way
  the request is logged. Cases 2c and 5b may arrive at paths outside `/sm/`
  (`/sm%5Cc2c.xml`, `/rl128.turczynski.pl/sm/c5b.xml`), so log reading
  matches on the `c<case>` file name, not on the directory.

If a tool stops reading at the first bad line or reports only one, split the
body: one case per body, each with the three controls. That costs one check
per case.

## Observation method per engine and tool

| Tool | Tier | Cases | When observable | What it shows |
|---|---|---|---|---|
| Bing Webmaster Tools robots.txt Tester, analyzer marker | submitted body on a verified lab site (served file untouched) | all | now, under the exclusive browser lease | a marker on the line, or none. It never echoes the URL it read (robotstxt-cpp-bing DECISIONS, 2026-08-13), so it shows "flagged" and nothing about a rewrite. Lead-grade: screenshots, "tester submitted body, one date". |
| Yandex Webmaster robots.txt analyzer, pasted text | submitted body, neutral site | all | from 2026-12-05; the budget is about 55 checks a day, shared with YDX batches | the line listed as an accepted Sitemap row, or an error or warning text |
| Yandex analyzer, "Verify robots.txt from the site" on rl128 | served file | all | after the rl128 deploy and DNS; same budget | the served-file tier of the same reading |
| Google Search Console robots.txt report | served file | all | after the deploy, about a day | the fetched version, and an issues list if any. Lead only: Google has no submitted-body tool, and whether the report marks a bad Sitemap line is unrecorded. |
| GSC, Bing and Yandex Sitemaps reports | served file | all | after the deploy and a crawl, days | lead only. Google documents that its report lists submitted sitemaps, not robots.txt-declared ones (to verify); the Bing and Yandex listings are unrecorded. |
| Edge access logs (`access_logs`: host, path, query, URL, user agent, `cfVerified`), read with `pnpm run logs:query -- --google\|--bing\|--yandex --host rl128.turczynski.pl --raw` in cloudflare-edge | served file, crawler fetch | every case but 3 | days to about two weeks after discovery | fetched as `/sm/<case>.xml` (recovered), fetched at another path (rewritten some other way), or not fetched |
| Edge access logs | served file | 3 (`127.1`) | never | not observable: `127.1` is the crawler's own loopback, and the edge has no dedicated IP (Cloudflare anycast needs a Host), so no request can reach it. Case 3 is tester tier only. |
| URL Inspection (GSC), Bing Live URL | none | none | not applicable | reads no Sitemap line. Bing Live URL applied no robots rule on 2026-12-04, so it is no evidence of anything. |

### Log-reading checklist (crawler tier)

1. Before the first nudge, check the live `robots.txt` bytes of rl128 against
   the SHA-256 above.
2. For each engine, find its first verified (`cfVerified`) fetch of
   `rl128.turczynski.pl/robots.txt`. Only `/sm/` fetches after it count.
3. Wait for that engine's verified fetch of `/sm/control.xml`. Until it comes,
   every "not fetched" cell for the engine reads `inconclusive`.
4. For each case, record the first verified fetch whose path holds the case's
   file name: its exact path and query, its date, and the user agent. A fetch
   at the likely recovered URL reads "recovered as …"; one at another path
   reads "rewritten to …"; none by the cutoff reads "not fetched".
5. Note each engine's cutoff date, the date the control was fetched, and the
   nudges sent (GSC sitemap or URL submission, Indexing API, IndexNow).

## robotstxtr's reading today

Read on 2026-12-04 with robotstxtr 0.3.1.9000 (origin/main `1b0ee20`) and
rurl 3.1.0.9000, through `robots_validate_text()` on one line per input.
Every finding is a warning on the `sitemap` directive. `invalid_sitemap_url`
reads "Sitemap value is not a valid absolute URL."; `empty_sitemap_value` is
the empty control's code.

| Case | robotstxtr finding | Where decided |
|---|---|---|
| 1 | `invalid_sitemap_url` | byte precheck: empty authority (ROBO-lrzrdsrx) |
| 2a | `invalid_sitemap_url` | byte precheck: no `//` after the scheme |
| 2b | `invalid_sitemap_url` | rurl gives no parse (no host ending at the backslash) |
| 2c | none (clean) | rurl reads the path as `/sm\c2c.xml`, backslash kept, not rewritten to `/` |
| 3 | `invalid_sitemap_url` | rurl gives no parse; not `sitemap_internal_host` |
| 4a, 4a-t, 4a-s | none (clean) | the parser trims surrounding whitespace before the value check |
| 4b | `invalid_sitemap_url` | rurl gives no parse |
| 5a, 5b | `invalid_sitemap_url` | byte precheck: no scheme |
| 6a, 6b | `invalid_sitemap_url` | byte precheck: no scheme |
| 7 | none (clean) | rurl IDNA-encodes the fullwidth label as `xn--128-w86s3a`, so the host is `xn--128-w86s3a.turczynski.pl`, not `rl128.turczynski.pl` |
| 8 | none (clean) | scheme and host folded to lower case |
| control `Sitemap:` | `empty_sitemap_value` | |
| control well-formed | none (clean) | |
| control `not a url` | `invalid_sitemap_url` | byte precheck: no scheme |

Validated as one document, the probe body draws the same findings line by
line, plus one unrelated `rule_slash_split` info row on the `Disallow: /c/`
group.

Two readings differ from what the scout expected:

- **Backslashes (2b, 2c).** The expectation was that rurl's WHATWG default
  rewrites `\` to `/`, which would leave both lines clean. It does not:
  2b fails to parse (a warning), and 2c passes with the backslash kept in
  the path. A crawler that follows WHATWG would fetch `/sm/c2b.xml` and
  `/sm/c2c.xml`.
- **Fullwidth host (7).** UTS #46 maps fullwidth letters to ASCII, so a
  WHATWG reader gets `rl128.turczynski.pl`. robotstxtr's parse keeps them as
  an IDN label (`xn--128-w86s3a`). The line is clean either way, but a
  host-based check (cross-site, internal host) would compare the wrong host.

## Results

`pending` means not yet observed. A filled cell gives the reading, the date
and the tier, for example "recovered as `/sm/c1.xml`, 2026-12-12, crawler
log". Abbreviations: **Tester** = Bing robots.txt Tester (submitted body);
**YA paste** / **YA site** = Yandex analyzer on pasted text / from the site;
**GSC rep** = Search Console robots.txt report; **log** = edge access log of
the engine's verified crawler; n/o = not observable.

| Case | robotstxtr | Bing Tester | Bing log | Yandex YA paste | Yandex YA site | Yandex log | Google GSC rep | Google log |
|---|---|---|---|---|---|---|---|---|
| 1 | `invalid_sitemap_url` | pending | pending | pending | pending | pending | pending | pending |
| 2a | `invalid_sitemap_url` | pending | pending | pending | pending | pending | pending | pending |
| 2b | `invalid_sitemap_url` | pending | pending | pending | pending | pending | pending | pending |
| 2c | clean | pending | pending | pending | pending | pending | pending | pending |
| 3 | `invalid_sitemap_url` | pending | n/o | pending | pending | n/o | pending | n/o |
| 4a | clean | pending | pending | pending | pending | pending | pending | pending |
| 4a-t | clean | pending | pending | pending | pending | pending | pending | pending |
| 4a-s | clean | pending | pending | pending | pending | pending | pending | pending |
| 4b | `invalid_sitemap_url` | pending | pending | pending | pending | pending | pending | pending |
| 5a | `invalid_sitemap_url` | pending | pending | pending | pending | pending | pending | pending |
| 5b | `invalid_sitemap_url` | pending | pending | pending | pending | pending | pending | pending |
| 6a | `invalid_sitemap_url` | pending | pending | pending | pending | pending | pending | pending |
| 6b | `invalid_sitemap_url` | pending | pending | pending | pending | pending | pending | pending |
| 7 | clean | pending | pending | pending | pending | pending | pending | pending |
| 8 | clean | pending | pending | pending | pending | pending | pending | pending |
| control well-formed | clean | pending | pending | pending | pending | pending | pending | pending |
| control `Sitemap:` | `empty_sitemap_value` | pending | n/o | pending | pending | n/o | pending | n/o |
| control `not a url` | `invalid_sitemap_url` | pending | pending | pending | pending | pending | pending | pending |
| control `Disallow: /c/` at `/c/x` | disallowed | pending | n/a | pending | pending | n/a | n/a | n/a |

The Sitemaps reports of the three engines are lead only and get no column;
note anything they show beside the cell it supports.
