# Crawler readings of malformed Sitemap URLs (ROBO-vszgcrkb)

- Status: probe set and robotstxtr's own readings, 2026-12-04 (phase 1).
  The owner widened the scope on 2026-12-04 to the authority-ambiguity cases
  (below) and the empty-authority `301` redirect case (`ROBO-mqsxyqkl`).
  Filled on 2026-12-04: the Sitemap cases' Bing Tester column, and the
  authority-ambiguity cases' tool-tier cells. Filled on 2026-12-11
  (`rl128`/`rl129` crawler-log cutoff `2026-12-11T15:33Z`): the Sitemap cases'
  Yandex log column (control fetched 2026-12-09), Yandex analyzer `YA paste`
  and `YA site` columns, the `GSC rep` column (fetched 2026-12-04, capped at
  10 Sitemap lines), Google's sitemap `<loc>` cells for A, B and D
  (`GoogleOther`), Bing's sitemap `<loc>` control B (`bingbot/2.0`), and
  lead-only Sitemaps/URL-info API checks (GSC, Bing, Yandex); the remaining
  `rl128`/`rl129` crawler-log cells are `inconclusive` (controls not yet
  fetched) or `pending` (Yandex Webmaster Sitemap files tool is in read-only
  mode). Also deployed and read on 2026-12-11 (`rl283`/`rl284` crawler-log
  cutoff `2026-12-11T16:47Z`): the `ROBO-mqsxyqkl` empty-authority `301`
  redirect probe (`rl283` → `rl284`, Googlebot result in). Reread on
  2026-12-13 (cutoff `2026-12-13T09:20Z`): Bingbot does not follow it either;
  Yandex has not asked for the file yet. No other cell changed. Last reading
  on 2026-12-25 (cutoff: the end of 2026-12-24 UTC): every cell now holds a
  result or says why it has none, and
  [the decision](#decision-does-the-validator-name-a-crawlers-reading) that
  this document was written for is taken.
- Hosts: only the lab hosts `rl128.turczynski.pl`, `rl129.turczynski.pl`,
  `rl283.turczynski.pl`, `rl284.turczynski.pl` and `example.*` names. No
  private-corpus host appears here.
- Related: ADR 0003 (`design/adr/0003-url-readings-and-step-layer.md`), whose
  step catalog lists the empty authority as a robotstxtr byte-precheck gap;
  ROBO-lrzrdsrx (the Sitemap empty-authority check); ROBO-ujuviczh (the
  empty authority in the origin key); BING-xzrzvdrk in robotstxt-cpp-bing
  (it shares the Bing hosts and the browser lease); ROBO-bbnrfsky (rurl's
  URL standard, and the refusal of a backslash before `@`).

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
0003's step layer or the engine profiles) was left until the results were in;
it is settled
[at the end](#decision-does-the-validator-name-a-crawlers-reading).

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
| Bing Webmaster Tools robots.txt Tester, analyzer marker | submitted body on the neutral property `turczynski.pl`, not a lab site (served file untouched) | all | now, under the exclusive browser lease | a marker on the line, or none. It never echoes the URL it read (robotstxt-cpp-bing DECISIONS, 2026-08-13), so it shows "flagged" and nothing about a rewrite. Lead-grade: screenshots, "tester submitted body, one date". |
| Yandex Webmaster robots.txt analyzer, pasted text | submitted body, neutral site | all | from 2026-12-05; the budget is about 55 checks a day, shared with YDX batches | the line listed as an accepted Sitemap row, or an error or warning text |
| Yandex analyzer, "Verify robots.txt from the site" on rl128 | served file | all | after the rl128 deploy and DNS; same budget | the served-file tier of the same reading |
| Google Search Console robots.txt report | served file | all | after the deploy, about a day | the fetched version, and an issues list if any. Lead only: Google has no submitted-body tool, and whether the report marks a bad Sitemap line is unrecorded. |
| GSC, Bing and Yandex Sitemaps reports | served file | all | after the deploy and a crawl, days | lead only. Google documents that its report lists submitted sitemaps, not robots.txt-declared ones (to verify); the Bing and Yandex listings are unrecorded. |
| Edge access logs (`access_logs`: host, path, query, URL, user agent, `cfVerified`), read with `pnpm run logs:query -- --google\|--bing\|--yandex --host rl128.turczynski.pl --raw` in cloudflare-edge | served file, crawler fetch | every case but 3 | days to about two weeks after discovery | fetched as `/sm/<case>.xml` (recovered), fetched at another path (rewritten some other way), or not fetched |
| Edge access logs | served file | 3 (`127.1`) | never | not observable: `127.1` is the crawler's own loopback, and the edge has no dedicated IP (Cloudflare anycast needs a Host), so no request can reach it. Case 3 is tool tier only: no crawler fetch can reach `127.1`, so its edge-log cells read n/o, but the submitted-body tools and the served-file tools (YA site, GSC robots.txt report) can still mark the line. |
| URL Inspection (GSC), Bing Live URL | none | none | not applicable | reads no Sitemap line. Bing Live URL applied no robots rule on 2026-12-04, so it is no evidence of anything. |

### Log-reading checklist (crawler tier)

1. Before the first nudge, check the live `robots.txt` bytes of rl128 against
   the SHA-256 above.
2. For each engine, find its first verified (`cfVerified`) fetch of
   `rl128.turczynski.pl/robots.txt`. Only fetches after it count, matched by
   the case's file name (`c<case>`) wherever the path lands, inside `/sm/`
   or not (cases 2c and 5b may land outside it).
3. Wait for that engine's verified fetch of `/sm/control.xml`. Until it comes,
   every "not fetched" cell for the engine reads `inconclusive`; after it, a
   case with no fetch by the cutoff reads "not fetched". The
   authority-ambiguity cases apply the same rule per channel, with B and C
   as that channel's controls.
4. For each case, record the first verified fetch whose path holds the case's
   file name: its exact path and query, its date, and the user agent. A fetch
   at the likely recovered URL reads "recovered as …"; one at another path
   reads "rewritten to …"; none by the cutoff reads "not fetched".
5. Note each engine's cutoff date, the date the control was fetched, and the
   nudges sent (GSC sitemap or URL submission, Indexing API, IndexNow).

## robotstxtr's reading today

Read on 2026-12-04 with robotstxtr 0.3.1.9000 (origin/main `4ffc2db`) and
rurl 3.1.0.9000, through `robots_validate_text()` on one line per input,
placed between `user-agent: *` and `allow: /`. The rows below are the
findings on that line. Given the Sitemap line alone, a run also draws an
info `no_rules` row ("Document has no Allow or Disallow rules, …"), which
says nothing about the value. Every finding is a warning on the `sitemap`
directive. `invalid_sitemap_url` reads "Sitemap value is not a valid
absolute URL."; `sitemap_internal_host` reads "Sitemap URL host '127.0.0.1'
is an IP address, not a host name; …"; `empty_sitemap_value` is the empty
control's code. The rurl parse behind the check reads the WHATWG URL
Standard (`url_standard = "whatwg"`, ROBO-bbnrfsky).

| Case | robotstxtr finding | Where decided |
|---|---|---|
| 1 | `invalid_sitemap_url` | byte precheck: empty authority (`empty_authority()`, ROBO-lrzrdsrx, ROBO-ujuviczh) |
| 2a | `invalid_sitemap_url` | byte precheck: no `//` after the scheme |
| 2b | none (clean) | rurl reads `\` as `/`: host `rl128.turczynski.pl`, path `/sm/c2b.xml` |
| 2c | none (clean) | rurl reads `\` as `/`: path `/sm/c2c.xml` |
| 3 | `sitemap_internal_host` | rurl reads the host as `127.0.0.1`, an IPv4 literal (ROBO-wcsehuey) |
| 4a, 4a-t, 4a-s | none (clean) | the parser trims surrounding whitespace before the value check, so the raw-blank precheck sees none |
| 4b | `invalid_sitemap_url` | byte precheck: raw space in the value (ROBO-ujuviczh); rurl alone would read `/sm/c4b%20x.xml` |
| 5a, 5b | `invalid_sitemap_url` | byte precheck: no scheme |
| 6a, 6b | `invalid_sitemap_url` | byte precheck: no scheme |
| 7 | none (clean) | rurl maps the fullwidth letters to ASCII (UTS #46): host `rl128.turczynski.pl` |
| 8 | none (clean) | scheme and host folded to lower case |
| control `Sitemap:` | `empty_sitemap_value` | |
| control well-formed | none (clean) | |
| control `not a url` | `invalid_sitemap_url` | byte precheck: no scheme |

Validated as one document, the probe body draws the same findings line by
line, plus one unrelated `rule_slash_split` info row on the `Disallow: /c/`
group.

Against the first reading (origin/main `1b0ee20`), two findings changed: 2b
went from `invalid_sitemap_url` to clean, and 3 from `invalid_sitemap_url`
to `sitemap_internal_host`, both because the parse now follows WHATWG. Four
more cases keep their finding. 2c and 7 stay clean, with a new reading
underneath: the path of 2c is now `/sm/c2c.xml`, not `/sm\c2c.xml`, and the
host of 7 is now `rl128.turczynski.pl`, not
`xn--128-w86s3a.turczynski.pl`, so a host-based check compares the right
host. 1 and 4b keep `invalid_sitemap_url` by a new mechanism: 1 is refused
by `empty_authority()`, and 4b by the raw-blank precheck, not by a failed
parse.

Where robotstxtr refuses and a WHATWG reader would recover a URL, it does so
on purpose: 1 (empty authority, RFC 9110 §4.2.1), 2a (no `//`), 4b (raw
space, ROBO-ujuviczh) and 5a to 6b (no scheme). These are the cells where a
crawler's recovery would matter for a validator note. Every case that is
clean (2b, 2c, 4a, 4a-t, 4a-s, 7, 8) now reads the WHATWG recovered URL of
the inputs table.

## Results

A filled cell gives the reading, the date
and the tier, for example "recovered as `/sm/c1.xml`, 2026-12-12, crawler
log". Abbreviations: **Tester** = Bing robots.txt Tester (submitted body);
**YA paste** / **YA site** = Yandex analyzer on pasted text / from the site;
**GSC rep** = Search Console robots.txt report; **log** = edge access log of
the engine's verified crawler; n/o = not observable.

| Case | robotstxtr | Bing Tester | Bing log | Yandex YA paste | Yandex YA site | Yandex log | Google GSC rep | Google log |
|---|---|---|---|---|---|---|---|---|
| 1 | `invalid_sitemap_url` | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | Invalid Sitemap file URL (error), 2026-12-11, YA paste | Invalid Sitemap file URL (error), 2026-12-11, YA site | not fetched, 2026-12-24, crawler log | Error: Invalid sitemap URL (line 6), 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 2a | `invalid_sitemap_url` | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | Invalid Sitemap file URL (error), 2026-12-11, YA paste | Invalid Sitemap file URL (error), 2026-12-11, YA site | not fetched, 2026-12-24, crawler log | no error, 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 2b | clean | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | Invalid Sitemap file URL (error), 2026-12-11, YA paste | Invalid Sitemap file URL (error), 2026-12-11, YA site | not fetched, 2026-12-24, crawler log | no error, 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 2c | clean | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | no error, 2026-12-11, YA paste | no error, 2026-12-11, YA site | recovered as `/sm/c2c.xml`, 2026-12-08 and 2026-12-11, crawler log | no error, 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 3 | `sitemap_internal_host` | no marker, 2026-12-04, Tester | n/o | no error, 2026-12-11, YA paste | no error, 2026-12-11, YA site | n/o | no error, 2026-12-04, GSC rep | n/o |
| 4a | clean | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | no error, 2026-12-11, YA paste | no error, 2026-12-11, YA site | recovered as `/sm/c4a.xml`, 2026-12-08, 2026-12-11 and 2026-12-16, crawler log | no error, 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 4a-t | clean | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | no error, 2026-12-11, YA paste | no error, 2026-12-11, YA site | recovered as `/sm/c4a-t.xml`, 2026-12-08 and 2026-12-11, crawler log | no error, 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 4a-s | clean | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | no error, 2026-12-11, YA paste | no error, 2026-12-11, YA site | recovered as `/sm/c4a-s.xml`, 2026-12-09 and 2026-12-16, crawler log | n/o (10-sitemap limit), 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 4b | `invalid_sitemap_url` | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | no error, 2026-12-11, YA paste | no error, 2026-12-11, YA site | recovered as `/sm/c4b%20x.xml`, 2026-12-09 only, crawler log | n/o (10-sitemap limit), 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 5a | `invalid_sitemap_url` | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | Invalid Sitemap file URL (error), 2026-12-11, YA paste | Invalid Sitemap file URL (error), 2026-12-11, YA site | rewritten to `/rl128.turczynski.pl/sm/c5a.xml`, 2026-12-08 and 2026-12-11, crawler log | n/o (10-sitemap limit), 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 5b | `invalid_sitemap_url` | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | Invalid Sitemap file URL (error), 2026-12-11, YA paste | Invalid Sitemap file URL (error), 2026-12-11, YA site | not fetched, 2026-12-24, crawler log | n/o (10-sitemap limit), 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 6a | `invalid_sitemap_url` | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | Invalid Sitemap file URL (error), 2026-12-11, YA paste | Invalid Sitemap file URL (error), 2026-12-11, YA site | recovered as `/sm/c6a.xml`, 2026-12-08 and 2026-12-11, crawler log | n/o (10-sitemap limit), 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 6b | `invalid_sitemap_url` | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | Invalid Sitemap file URL (error), 2026-12-11, YA paste | Invalid Sitemap file URL (error), 2026-12-11, YA site | not fetched, 2026-12-24, crawler log | n/o (10-sitemap limit), 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 7 | clean | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | no error, 2026-12-11, YA paste | no error, 2026-12-11, YA site | recovered as `/sm/c7.xml`, 2026-12-09 and 2026-12-16, crawler log | n/o (10-sitemap limit), 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| 8 | clean | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | no error, 2026-12-11, YA paste | no error, 2026-12-11, YA site | recovered as `/sm/c8.xml`, 2026-12-08 and 2026-12-11, crawler log | n/o (10-sitemap limit), 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| control well-formed | clean | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | no error, 2026-12-11, YA paste | no error, 2026-12-11, YA site | fetched `/sm/control.xml`, 2026-12-09 only, crawler log | no error, 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| control `Sitemap:` | `empty_sitemap_value` | marker "Add Sitemap" (error), 2026-12-04, Tester | n/o | Invalid Sitemap file URL (error), 2026-12-11, YA paste | Invalid Sitemap file URL (error), 2026-12-11, YA site | n/o | Error: Invalid sitemap URL (line 4), 2026-12-04, GSC rep | n/o |
| control `not a url` | `invalid_sitemap_url` | no marker, 2026-12-04, Tester | inconclusive, 2026-12-24, crawler log | Invalid Sitemap file URL (error), 2026-12-11, YA paste | Invalid Sitemap file URL (error), 2026-12-11, YA site | not fetched (no `/not%20a%20url`), 2026-12-24, crawler log | Error: Invalid sitemap URL (line 5), 2026-12-04, GSC rep | inconclusive, 2026-12-24, crawler log |
| control `Disallow: /c/` at `/c/x` | disallowed | disallowed ("Not allowed", cites line 2 `Disallow: /c/`), 2026-12-04, Tester | n/a | disallowed ("prohibited … Disallow: /c/"), 2026-12-11, YA paste | disallowed ("prohibited … Disallow: /c/"), 2026-12-11, YA site | n/a | n/a | n/a |

The Sitemaps reports of the three engines are lead only and get no column;
note anything they show beside the cell it supports.

The Bing Tester cells come from one session on 2026-12-04, 12:21 to 12:26
UTC, on the neutral property `turczynski.pl`, with the 758-byte probe body
pasted and read back at `ab72c2c5…`. The analyzer counted "1 errors, 0
warnings": one marker, on the empty `Sitemap:` line, with the tooltip "Add
Sitemap". No case line and neither of the other two Sitemap controls carries
a marker. The rule control was tested as `https://turczynski.pl/c/x` for
Bingbot ("Not allowed … Line: 2 Disallow: /c/"), and `/ok/` as "Allowed".
The Tester never echoes the URL it read, so "no marker" says the line was
not flagged, not how it was read.

The Yandex analyzer cells (`YA paste` and `YA site`) come from one session on
2026-12-11 on `https://webmaster.yandex.com/tools/robotstxt/`. In `YA paste`,
the 758-byte probe body was set in the editor on the neutral site
`https://turczynski.pl` (pre-submit read-back matched `ab72c2c5…`; post-submit
the editor stripped the final LF to 757 bytes). In `YA site`, "Verify
robots.txt from the site" loaded `https://rl128.turczynski.pl/robots.txt` at
the exact 758 bytes (`ab72c2c5…`). Both tiers reported the same 9 errors, each
"Invalid Sitemap file URL": rows 5–9 (empty control, `not a url`, `1`, `2a`,
`2b`) and rows 16–19 (`5a`, `5b`, `6a`, `6b`). Every other Sitemap line
(`control.xml`, `2c`, `3`, `4a`, `4a-t`, `4a-s`, `4b`, `7`, `8`) drew no
error. Both tiers confirmed the rule control in "Access to pages" for Yandex:
`/c/x` prohibited citing `Disallow: /c/`, `/ok/` allowed. Comparing the
analyzer with the crawler log shows that Yandex's analyzer is stricter than
`YandexBot/3.0` on scheme-less and root-relative values: the analyzer flags
`5a` and `6a` as `Invalid Sitemap file URL`, yet `YandexBot/3.0` fetched both
(`/rl128.turczynski.pl/sm/c5a.xml` and `/sm/c6a.xml`). Conversely, both the
analyzer and `YandexBot/3.0` accept `4b` (raw inner space) and reject `2b`
(backslash ending the host). The analyzer also leaves `3` (`http://127.1/...`)
unflagged.

API checks on 2026-12-11 (lead-only): GSC's Sitemaps API for
`sc-domain:turczynski.pl` lists no `rl128` robots.txt-declared sitemaps
(consistent with Google's docs, though Googlebot has not yet fetched
`/sm/control.xml`). Bing's `GetUrlInfo` on `https://rl128.turczynski.pl/`
reports `/sm/control.xml` as `not held`.

The `GSC rep` cells come from Google Search Console's Settings → `robots.txt`
report on `sc-domain:turczynski.pl` (read 2026-12-11; latest fetch shown
`2026-12-04 16:27` CET / `15:27Z`, 469 bytes). GSC displays a normalized copy
of the file and truncates `Sitemap:` lines at 10 with the comment
`# Limit of sitemaps reached (18 > 10)`, so the 8 cases past `4a-t` (`4a-s`,
`4b`, `5a`, `5b`, `6a`, `6b`, `7`, `8`) are not observable in this
single-body report. Among the 10 shown `Sitemap:` lines (blank line 3 removed,
`4a` leading tab normalized to one space, `4a-t` trailing tab stripped), GSC
reports 3 errors, each `"Error - Invalid sitemap URL detected; syntax not
understood"`: line 4 (empty `Sitemap:`), line 5 (`not a url`) and line 6
(case `1`, empty authority `https:///rl128.turczynski.pl/sm/c1.xml`). Cases
`2a`, `2b`, `2c`, `3`, `4a`, `4a-t` and `control.xml` draw no error.

The Sitemap crawler-log cells come from a 14-day edge access-log query on
2026-12-11 (cutoff 15:33 UTC), counting only verified rows (`cfVerified`
true for Bing and Yandex; Google IP-verified `google-crawler` rows for
Google).

- **Yandex (`YandexBot/3.0`).** First verified fetch of
  `rl128.turczynski.pl/robots.txt` was `2026-12-04T15:27:25Z`. Verified
  sitemap fetches arrived in two bursts: `2026-12-08T14:43:53–57Z`
  (`/sm/c2c.xml`, `/sm/c4a.xml`, `/sm/c6a.xml`,
  `/rl128.turczynski.pl/sm/c5a.xml`, `/sm/c4a-t.xml`, `/sm/c8.xml`) and
  `2026-12-09T17:25:05–07Z` (`/sm/c4a-s.xml`, `/sm/c4b%20x.xml`,
  `/sm/control.xml` at 17:25:06Z, `/sm/c7.xml`). All six paths from the
  first burst repeated on `2026-12-11T15:19:18–22Z`. Because the control
  was fetched, the five missing cases (`1`, `2a`, `2b`, `5b`, `6b`) read
  "not fetched". Four results diverge from robotstxtr: YandexBot fetches
  `4b` (raw inner space, percent-encoded) and `6a` (root-relative path),
  rewrites `5a` (`//host/path`) as a root-relative path on `rl128` rather
  than scheme-relative, and does not fetch `2b` (backslash ending the host,
  which WHATWG and robotstxtr recover).
  A third visit on `2026-12-16T03:30Z` read `robots.txt` twice and fetched
  `/sm/c4a.xml`, `/sm/c4a-s.xml` and `/sm/c7.xml`. That gives every fetched
  case a second date but `4b` and the control. YandexBot had not come back by
  the end of 2026-12-24, and the same five cases had never been fetched.
- **Google (`Googlebot/2.1`) and Bing (`bingbot/2.0`).** Googlebot fetched
  `rl128/robots.txt` on 2026-12-04 (15:27Z, 17:35Z) and 2026-12-10
  (19:26Z); bingbot fetched it on 2026-12-04 (15:27Z, 15:28Z, 15:43Z).
  Neither fetched `/sm/control.xml` or any `/sm/c*.xml` by the cutoff, so
  both Sitemap log columns read `inconclusive`. That still held at the end of
  2026-12-24. By then Googlebot had read this `robots.txt` 13 times on 11
  dates; bingbot had not read it again after 2026-12-04. So these two columns
  are closed as `inconclusive`: 20 days brought no request for even the
  well-formed control, and the cells cannot tell "ignored the line" from "read
  it and fetched nothing".

## Authority-ambiguity cases

### Question

Take a URL whose authority holds a backslash before `@`:
`https://rl128.turczynski.pl\@rl129.turczynski.pl/x`. Which host's robots.txt
does each crawler fetch, and which host and path does it then request?

- **WHATWG reading.** `\` ends the authority like `/`. The host is rl128 and
  the path is `/@rl129.turczynski.pl/x`.
- **Legacy reading** (a lenient parser, where `\` is no delimiter). The
  authority runs to the first `/`, everything before its last `@`
  (`rl128.turczynski.pl\`) is taken as userinfo, the host is rl129 and the
  path is `/x`. Google's open-source matcher extracts the same raw path
  (`/x`): it takes everything from the first `/` after `//`.
- **Strict RFC 3986 reading.** RFC 3986 userinfo admits no `\` (§3.2.1), so
  a strict parser refuses case A as no URI at all. A tool that refuses the
  input (for example an IndexNow 400 or 422) reads "refused at input", which
  is neither of the two readings above.

On 2026-12-04 the owner decided that robotstxtr refuses such URLs as invalid
input (ROBO-bbnrfsky, option A). The result here decides whether a validator
row can later name the crawler's reading beside that refusal. As with the
Sitemap cases, any code change gets its own issue.

### Cases

Each case has a path token, and each discovery channel adds a suffix to it:
`-h` for the HTML link, `-s` for the sitemap `<loc>`, `-t` for the tool
check. One log line then names one case and one channel. Below, `<ch>`
stands for that suffix, and `<TAB>` for one U+0009 byte, as above.

| Case | Input | URL (before the channel suffix) | WHATWG reading | Legacy reading |
|---|---|---|---|---|
| A | Backslash before `@` | `https://rl128.turczynski.pl\@rl129.turczynski.pl/x-aa1-<ch>` | rl128, `/@rl129.turczynski.pl/x-aa1-<ch>` | rl129, `/x-aa1-<ch>` (blocked by rl129) |
| B | Forward-slash control | `https://rl128.turczynski.pl/@rl129.turczynski.pl/x-bb2-<ch>` | rl128, `/@rl129.turczynski.pl/x-bb2-<ch>` | the same: no ambiguity |
| C | Plain userinfo control | `https://u@rl129.turczynski.pl/x-cc3-<ch>` | rl129, `/x-cc3-<ch>`, userinfo dropped from the request | the same |
| D | Tab in the path | `https://rl128.turczynski.pl/x-d<TAB>d4-<ch>` | rl128, `/x-dd4-<ch>` (WHATWG strips the tab) | rl128, `/x-d%09d4-<ch>` (tab kept, percent-encoded) |

B proves that the engine follows the channel and fetches a `/@…` path on
rl128. C proves that it reaches rl129 through the channel. D does not touch
the authority. It tells a WHATWG-style reader (tab stripped) from a raw one
(tab encoded) on the same channel, which helps attribute case A's result.

### Hosts and robots.txt

- **rl128 keeps the Sitemap probe body byte for byte** (SHA-256
  `ab72c2c5…` above). Its only rule is `Disallow: /c/` for `User-agent: *`,
  so every path of these cases, `/@…` and `/x-…`, is already allowed there. No
  `Disallow: /@` line is added, and there is no second rl128 body.
- **rl129 serves a new body**, UTF-8 with LF line ends and a final LF:

  ```text
  User-agent: *
  Disallow: /x-aa
  ```

  It blocks only case A's legacy path. `/x-cc3-…` and the discovery files
  under `/ap/` stay allowed. Its 30 bytes have SHA-256
  `d2c03249bc071835478bc7b4d577bd5c712bb8b3d6e62fcc4cbaca52d88a504a`, pinned
  in cloudflare-edge's `worker.test.mjs`. The live check of
  2026-12-04T14:16:55Z read both served files, rl128 at `ab72c2c5…` and
  rl129 at `d2c03249…`, as `text/plain; charset=utf-8`.

The design has no `Allow` line. Blocking is read on rl129 only, and an rl128
fetch of `/@…` is read as WHATWG evidence.

It gives up one thing: a crawler that takes the host from WHATWG
(rl128) but matches the raw matcher path (`/x-aa1-…`) against rl128's rules
looks the same as a pure WHATWG reader, because rl128 allows both paths.
Seeing that mixed decision needs `Disallow: /x-aa` on rl128, which means a
second rl128 body and a new hash. That is left for a later round, if the
results call for it.

### Reading table

Count only lines from the engine's verified crawler (`cfVerified`), or from
the named tool's user agent in the tool cells, made after its first fetch of
the robots.txt in question. Match on the token (`aa1-`, `bb2-`, `cc3-`,
`d4-`), not on the directory.

| Case A evidence, per engine and channel | Reading |
|---|---|
| rl128 robots.txt fetched, then rl128 GET `/@rl129.turczynski.pl/x-aa1-<ch>` | WHATWG: host rl128, path kept |
| rl128 GET `/x-aa1-<ch>` | mixed: host rl128, path cut after `@` |
| rl129 robots.txt fetched, no GET of `x-aa1-<ch>` on either host by the cutoff, and B and C fetched on the same channel | legacy, blocked by rl129. Only the GSC live test's "blocked by robots.txt", naming rl129, confirms it; without that the cell reads "legacy or not followed" |
| rl129 GET `/x-aa1-<ch>` | legacy, and rl129's `Disallow` ignored. Check whether rl129's robots.txt was fetched first; record it as an anomaly |
| any other path holding `aa1-` (for example `/%5C@…` on rl128) | other: record the path verbatim |
| nothing, and B or C not yet fetched on the same channel | inconclusive |
| the tool or channel refuses the input (an IndexNow 400 or 422, a sitemap "Invalid URL") | refused at input: what a strict RFC 3986 parser does; neither WHATWG nor legacy |

The legacy row needs C fetched on the same channel. C was itself refused at
input on two channels on 2026-12-04: the Google sitemap `<loc>` ("Invalid
URL") and Yandex IndexNow (422). On those channels C can never be fetched,
so the legacy reading of A stays inconclusive there.

The control cases read on their own: B at rl128 `/@rl129.turczynski.pl/x-bb2-<ch>`,
C at rl129 `/x-cc3-<ch>`. D reads "tab stripped" at `/x-dd4-<ch>` and "tab
encoded" at `/x-d%09d4-<ch>`. On the `-s` channel D may also arrive at
`/x-d%20d4-s`: the `<loc>` value is an `xs:anyURI`, whose whitespace
collapse turns the tab into a space before any URL parse. That reads "tab
collapsed to a space" (a schema reader), not as either reading above.

Scope: an empty `-s` cell, no fetch of the `-s` token, reads `inconclusive`
until that channel's controls (B and C) are fetched, and "not fetched" after
that, as in checklist step 3. The sitemap on rl129 lists rl128 URLs, and an
engine may drop those as outside the sitemap's host. That is a scope
decision, not a reading of the URL.

### Discovery channels

Each channel is a separate cell, for Google, Bing and Yandex alike.

- **HTML link.** A discovery page at `https://rl129.turczynski.pl/ap/` holds
  one `<a>` per case with the exact bytes below, and link text that is not a
  URL, so that no crawler extracts a URL from the text:

  ```html
  <a href="https://rl128.turczynski.pl\@rl129.turczynski.pl/x-aa1-h">aa1</a>
  <a href="https://rl128.turczynski.pl/@rl129.turczynski.pl/x-bb2-h">bb2</a>
  <a href="https://u@rl129.turczynski.pl/x-cc3-h">cc3</a>
  <a href="https://rl128.turczynski.pl/x-d<TAB>d4-h">dd4</a>
  ```

  Googlebot renders with Chromium, which resolves `href` the WHATWG way. It
  may also extract links from the raw HTML with its own parser. An rl128
  `/@…` fetch from this cell may therefore come from either, so the HTML
  cell may not separate the readings by itself. Bingbot renders with
  Chromium-based Edge, so the same caveat applies to Bing.
- **Sitemap `<loc>`.** `https://rl129.turczynski.pl/ap/sitemap.xml`, submitted
  in each engine's Sitemaps tool (GSC on `sc-domain:turczynski.pl`, Bing
  Webmaster Tools, Yandex Webmaster). It is not declared in rl129's
  robots.txt, which keeps that body to its two lines. The values are
  XML-escaped; none of these bytes needs an entity, and the tab is a literal
  byte:

  ```xml
  <url><loc>https://rl128.turczynski.pl\@rl129.turczynski.pl/x-aa1-s</loc></url>
  <url><loc>https://rl128.turczynski.pl/@rl129.turczynski.pl/x-bb2-s</loc></url>
  <url><loc>https://u@rl129.turczynski.pl/x-cc3-s</loc></url>
  <url><loc>https://rl128.turczynski.pl/x-d<TAB>d4-s</loc></url>
  ```

  No renderer is involved here, so this is the cleanest reading of the
  engine's own URL parser. A sitemap on rl129 lists rl128 URLs. Google accepts
  that under the domain property; Bing and Yandex may drop cross-host
  entries, and such a drop reads as "not fetched", not as a reading.
- **Same-day tool checks**, run on the day of the first nudge, with the `-t`
  suffix:
  - Google: GSC URL Inspection live test of each URL. It fetches as
    Google-InspectionTool, not Googlebot, so its log lines are tool tier.
    Record the URL as GSC shows it, the verdict ("blocked by robots.txt" and
    which host's file it names), or a refusal of the input, which is itself
    a result.
  - Bing: an IndexNow submission of each URL to Bing's endpoint. Record the
    HTTP status: a 422, "URL does not belong to the host", is a result. Then
    read the log for a Bingbot fetch of the `-t` token.
  - Yandex: the same IndexNow submission, to Yandex's endpoint. Yandex
    Webmaster's server-response check can stand in for it if rl129 is
    verified in the account.

### Deploy needs (maintainer)

Items 2 to 4 are cloudflare-edge changes and checks (`robots-lab.js`,
`worker.test.mjs`), deployed manually.

1. DNS: a dashboard record for `rl129.turczynski.pl`, as for rl128, created
   after the deploy so that no crawler caches the unknown-host 404. Add its
   row to cloudflare-edge's `docs/CLOUDFLARE_CONFIG.md`.
2. Edge routes on rl129:
   - `/robots.txt` with the two-line body above, byte-pinned.
   - `/ap/`, the discovery page.
   - `/ap/sitemap.xml`.
   - The IndexNow key file and BingSiteAuth, as on the other crawler hosts.
3. Logging: any unknown path on rl128 and rl129 answers 404 (or 200) and is
   logged with host, raw path, query and user agent. Check that paths holding
   `@`, `%5C` and `%09` reach the worker and are logged unaltered. If `%09`
   paths do not, drop case D and note why.
4. After the deploy, check rl128's live robots.txt against `ab72c2c5…`
   (unchanged) and rl129's against `d2c03249…`, before any nudge. Done
   2026-12-04T14:16:55Z: both match.

### Discovery-nudge log, 2026-12-04

Times are UTC. Every answer below is tool tier: what the tool said, and any
tool fetch it made. No crawler-tier fetch of a case token had been logged
when the edge log was read at about 15:35.

- **IndexNow, 15:26.** Each `-t` URL and the two discovery URLs
  (`/ap/`, `/ap/sitemap.xml`) went to Bing's and Yandex's endpoints, one
  request each. Answers:

  | URL | Bing | Yandex |
  |---|---|---|
  | A `-t` | 400 `InvalidRequestParameters`, "URL is not valid url." | 422 "Invalid url" |
  | B `-t` | 202 | 202 |
  | C `-t` | 202 | 422 "Invalid url" |
  | D `-t` (raw tab) | 200 | 422 "Invalid url" |
  | rl129 `/ap/` | 200 | 202 |
  | rl129 `/ap/sitemap.xml` | 200 | 200 |

  Both engines then fetched the IndexNow key files, and YandexBot fetched
  rl128's robots.txt (15:27:25). Neither fetched a `-t` token by 15:35.
  The Bingbot fetches of rl128's robots.txt (15:27:58, 15:28:25) and
  `/BingSiteAuth.xml` (15:28:24) belong to the Bing Webmaster Tools add and
  verify below, not to IndexNow.
- **GSC sitemap.** `https://rl129.turczynski.pl/ap/sitemap.xml` submitted on
  `sc-domain:turczynski.pl` at `2026-12-04T15:26:50.869Z` (confirmed by GSC's
  Sitemaps API on 2026-12-11; last downloaded `2026-12-09T12:34:04.450Z`),
  immediately before Googlebot fetched rl129's robots.txt and the sitemap at
  15:26:51. The report read at once: "Sitemap
  can be read, but has errors", 3 pages discovered, one "Invalid URL" error
  at line 5, the `<loc>` of case C (`https://u@rl129.turczynski.pl/x-cc3-s`).
  Google's sitemap reader accepted A (backslash before `@`), B and D (raw
  tab), and refused C (userinfo).
- **GSC URL Inspection live tests, 15:27 to 15:28.**
  - A: GSC shows the input as
    `https://rl128.turczynski.pl/\@rl129.turczynski.pl/x-aa1-t` (a `/`
    inserted after the host). Live test: "URL is available to Google".
    Googlebot fetched rl128's robots.txt (15:27:37.692), then
    Google-InspectionTool (desktop and mobile) fetched only rl128
    `//@rl129.turczynski.pl/x-aa1-t` at 15:27:37-38: host rl128, the inserted
    `/` kept and `\` turned into `/`. That is the reading table's "other"
    row.
  - B: available; fetched rl128 `/@rl129.turczynski.pl/x-bb2-t` at 15:28:04,
    as the control predicts.
  - C: shown as typed; "URL is not on Google … URL is unknown to Google",
    crawl N/A, Request indexing disabled. No fetch on either host.
  - D: not entered. The inspection field takes no raw tab by typing (Tab
    moves focus).
- **GSC Request indexing, about 15:29.** URL Inspection of rl129 `/ap/`, then
  Request indexing, answered "Indexing requested … added to a priority crawl
  queue".
- **Bing Webmaster Tools, 15:27 to 15:31.** rl128 added (15:27:57) and
  verified by XML file (15:28:23; inferred from the site list and the
  dashboard, the success message was not captured). rl129 added (15:30:31)
  and verified (15:30:43, "Site addition successful"). rl129
  `/ap/sitemap.xml` submitted at 15:31:18: "successfully submitted for
  processing", status "Processing", 0 URLs discovered. Nothing was
  submitted for rl128.
- **Yandex.** No analyzer check and no Webmaster sitemap submission: the
  analyzer is not before 2026-12-05.

### Results

Cells read as in the Sitemap results: the reading, the date and the tier.
Yandex's four sitemap `<loc>` cells are **not measured**: on 2026-12-11 Yandex
Webmaster took no new sitemap, and by the end of 2026-12-24 YandexBot had asked
rl129 for its IndexNow key file and nothing else. Tool rows: Google = GSC URL Inspection live test; Bing and Yandex
= IndexNow, plus any Yandex server-response check. A sitemap cell may hold
the answer of the GSC sitemap report, which says whether Google's sitemap
reader took the `<loc>`, not what Googlebot fetched.

| Case | Channel | Google | Bing | Yandex |
|---|---|---|---|---|
| A | HTML link | inconclusive, 2026-12-24, crawler log | inconclusive, 2026-12-24, crawler log | inconclusive, 2026-12-24, crawler log |
| A | sitemap `<loc>` | `<loc>` accepted, 2026-12-04, GSC sitemap report; WHATWG: rl128 `/@rl129.turczynski.pl/x-aa1-s`, 2026-12-04, crawler log (`GoogleOther`) | inconclusive, 2026-12-24, crawler log (B fetched; C not fetched) | not measured (see below) |
| A | tool check | other: rl128 `//@rl129.turczynski.pl/x-aa1-t` (GSC shows `/\@…`), available, 2026-12-04, live test | refused at input (the strict RFC 3986 reading): 400 "URL is not valid url.", 2026-12-04, IndexNow | refused at input: 422 "Invalid url", 2026-12-04, IndexNow; C refused too, so not specific to `\` |
| B | HTML link | inconclusive, 2026-12-24, crawler log | inconclusive, 2026-12-24, crawler log | inconclusive, 2026-12-24, crawler log |
| B | sitemap `<loc>` | `<loc>` accepted, 2026-12-04, GSC sitemap report; rl128 `/@rl129.turczynski.pl/x-bb2-s`, 2026-12-04, crawler log (`GoogleOther`) | rl128 `/@rl129.turczynski.pl/x-bb2-s`, 2026-12-04, crawler log (`bingbot/2.0`) | not measured (see below) |
| B | tool check | rl128 `/@rl129.turczynski.pl/x-bb2-t`, available, 2026-12-04, live test | accepted: 202, 2026-12-04, IndexNow; fetch inconclusive, 2026-12-24 | accepted: 202, 2026-12-04, IndexNow; fetch inconclusive, 2026-12-24 |
| C | HTML link | inconclusive, 2026-12-24, crawler log | inconclusive, 2026-12-24, crawler log | inconclusive, 2026-12-24, crawler log |
| C | sitemap `<loc>` | refused at input: "Invalid URL", 2026-12-04, GSC sitemap report | inconclusive, 2026-12-24, crawler log (B fetched; C not fetched) | not measured (see below) |
| C | tool check | not fetched: "URL is unknown to Google", 2026-12-04, live test | accepted: 202, 2026-12-04, IndexNow; fetch inconclusive, 2026-12-24 | refused at input: 422 "Invalid url", 2026-12-04, IndexNow |
| D | HTML link | inconclusive, 2026-12-24, crawler log | inconclusive, 2026-12-24, crawler log | inconclusive, 2026-12-24, crawler log |
| D | sitemap `<loc>` | `<loc>` accepted, 2026-12-04, GSC sitemap report; tab stripped: rl128 `/x-dd4-s`, 2026-12-04, crawler log (`GoogleOther`) | inconclusive, 2026-12-24, crawler log (B fetched; C not fetched) | not measured (see below) |
| D | tool check | not testable: the field takes no raw tab, 2026-12-04, live test | accepted: 200, 2026-12-04, IndexNow; fetch inconclusive, 2026-12-24 | refused: 422 "Invalid url", 2026-12-04, IndexNow |

### Crawler-log reading, 2026-12-11

Read at 2026-12-11T15:33Z over the 14-day window (`--since 14d`, verified rows
only):

- **Google.** After `Googlebot/2.1` fetched `rl129/ap/sitemap.xml`
  (2026-12-04T15:26:51Z; refetched 12-06 and 12-09) and `rl128/robots.txt`
  (17:35:05Z), verified `GoogleOther` (`crawl-66-249-79-163/164/165.googlebot.com`)
  fetched all three accepted `-s` URLs on `rl128`: control B
  (`/@rl129.turczynski.pl/x-bb2-s`, 17:35:05Z), D (`/x-dd4-s`, 18:02:55Z,
  tab stripped per WHATWG), and A (`/@rl129.turczynski.pl/x-aa1-s`,
  18:30:45Z, host `rl128` and path kept per WHATWG — unlike the GSC URL
  Inspection live test, which requested `//@rl129.turczynski.pl/x-aa1-t`).
  `Googlebot/2.1` fetched `rl129/ap/` on 2026-12-04T15:30:58Z, but no `-h`
  token was fetched on either host by the cutoff.
- **Bing.** `bingbot/2.0` fetched `rl129/ap/sitemap.xml` on 2026-12-04T15:31:19Z
  (and again on 12-08, 12-09 and twice on 12-10), then `rl128/robots.txt`
  (15:43:38Z) and control B (`rl128 /@rl129.turczynski.pl/x-bb2-s`,
  15:43:42Z), showing Bing did not drop cross-host `rl128` entries from
  `rl129`'s sitemap. Bing Webmaster's Sitemaps API on `https://turczynski.pl/`
  (checked 2026-12-11, lead-only) reports `rl129/ap/sitemap.xml` as `Success`
  with 3 URLs (`last_crawled` `2026-12-04T15:31:20Z`), and `GetUrlInfo` holds
  only `rl128 /@rl129.turczynski.pl/x-bb2-s` (`last_crawled`
  `2026-12-04T15:44:02Z`, `http_status` 0); `rl128 /@rl129.turczynski.pl/x-aa1-s`,
  `rl128 /x-dd4-s`, `rl129 /ap/`, `rl129 /ap/sitemap.xml` and `rl129 /x-cc3-s`
  are `not held`. Neither
  `rl129/ap/` nor any `-h`, `-t` or other `-s` token (`aa1-`, `cc3-`, `d4-`)
  was fetched by the cutoff.
- **Yandex.** `YandexBot/3.0` fetched only the IndexNow key file on `rl129`
  (2026-12-04T15:26:11Z); `rl129/robots.txt`, `rl129/ap/` and
  `rl129/ap/sitemap.xml` were not fetched, nor was any `-h`, `-s` or `-t`
  token on either host. Submitting `rl129/ap/sitemap.xml` via Yandex
  Webmaster's API (`https:turczynski.pl:443`) on 2026-12-11 returned HTTP 504
  (reconciled via `sitemaps list-user-added`: not added), and the Yandex
  Webmaster Sitemap files UI displays a banner that the tool is in read-only
  mode ("To add a new Sitemap file, use robots.txt"), so manual sitemap
  submission is currently unavailable on Yandex's side.

**Reread for the period to 2026-12-24.** No case token was fetched after
2026-12-04 by any engine, so no reading changes. Bingbot fetched
`rl129/ap/sitemap.xml` 10 times in all, last on 2026-12-23, and Googlebot four
times, last on 2026-12-14. Neither asked for C, whose fetch the legacy reading of
A needs, nor for any `-h` token.

<a id="empty-authority-redirect"></a>

## Empty-authority robots.txt redirect (ROBO-mqsxyqkl)

### Question and setup

When a host's `/robots.txt` answers `301` with an empty-authority `Location`
header (`https:///host/robots.txt`), does each crawler recover the host the
WHATWG way and fetch the target, or refuse/ignore the redirect?

Deployed 2026-12-11 in `cloudflare-edge` (MR `!150`, merge `a2eb93e`, proxied
`AAAA 100::` DNS records live at `16:43Z`):

- **`rl283.turczynski.pl` (source):** `GET` and `HEAD /robots.txt` answer
  `301` with exact `Location: https:///rl284.turczynski.pl/robots.txt`
  (`no-store, no-transform`; live `curl` check at `2026-12-11T16:43:43Z`
  confirmed Cloudflare's edge preserves the triple slash verbatim). Its
  homepage `/` links `/ok/` and `/p/`, and it serves the IndexNow key,
  `/BingSiteAuth.xml` and a plain 200 HTML page on other paths.
- **`rl284.turczynski.pl` (target):** `GET` and `HEAD /robots.txt` answer
  `200 text/plain; charset=utf-8` with `User-agent: *\nDisallow: /p/\n` (28
  bytes, live-checked `2026-12-11T16:43:44Z`). `rl284` is never linked or
  submitted anywhere else, so any verified crawler fetch of
  `rl284/robots.txt` proves the redirect was followed, and whether `/p/` is
  skipped on `rl283` shows whether its rule was applied.

Discovery nudges on 2026-12-11: IndexNow POST for `rl283` (`/`, `/ok/`, `/p/`)
at `16:44Z` accepted by Bing (`202`) and Yandex (`202`), with `bingbot/2.0`
and `YandexBot/3.0` both fetching `rl283`'s IndexNow key file at `16:44:17Z`;
GSC URL Inspection live test and Request indexing on `rl283/p/` at `16:44Z`.

### Results

Read at `2026-12-11T16:47Z`, at `2026-12-13T09:20Z` and for the period to the end
of 2026-12-24 (verified crawler rows only). Nobody ever asked for `rl284`:

| Engine | Target `rl284/robots.txt` | Rule `/p/` on `rl283` | Reading |
|---|---|---|---|
| Google | not fetched, though `Googlebot/2.1` read `rl283/robots.txt` (`301`) 7 times on 2026-12-11, 17, 18, 20 and 23, crawler log | fetched (`200`) by `Googlebot/2.1` on 2026-12-11 and 2026-12-20 (`18:49:33Z`, in the same second as the `301`), and by `Google-InspectionTool/1.0` on 2026-12-11 ("Crawl allowed? Yes"); `/ok/` by `GoogleOther` (2026-12-11) | not followed, and the host counts as open: two dates, crawler log + live test |
| Bing | not fetched, though `bingbot/2.0` read `rl283/robots.txt` (`301`) 15 times on 2026-12-13, 18, 20, 22 and 24, crawler log | not fetched, and neither was `/ok/`; the homepage `/` was fetched (`200`) on each of the five dates, 1 to 9 seconds after the last `301` | not followed, and the host does not count as closed: five dates, crawler log |
| Yandex | not measured: `rl283/robots.txt` never requested by the end of 2026-12-24 (IndexNow 202; key file fetched `16:44:17Z`, 2026-12-11) | not measured | not measured |

robotstxtr's reading (2026-12-16): such a redirect is not followed
(`terminal_redirect_reason = "empty_authority"`), and the `google` ruleset
reads it as `allow_all` with provenance `observed`, citing this section;
every other ruleset is `documentation_gap` (design/engine-profiles.md
section 3). Bingbot's homepage visits point the same way as Google's reading,
but `/p/`, the page the unread rule names, was never asked for, so the `bing`
cell stays as it is.

## Decision: does the validator name a crawler's reading?

Taken on 2026-12-25, on the results above: **no**. The validator keeps refusing
these values without saying what a crawler makes of them, and neither ADR 0003's
step layer nor the engine profiles get a new field. The reasons:

- **Nobody recovers the triple slash**, the typo this document started from. In
  Search Console it is an error, the Yandex analyzer calls it invalid, and
  YandexBot never fetched it while it fetched ten other lines of the same file.
- **Of the values robotstxtr refuses, one crawler on one host reads two as
  meant**: YandexBot fetched `4b` (raw inner space, one date) and `6a` (root path,
  two dates). It takes `5a` for a path on the same host and so asks for a wrong
  URL. Google's and Bing's crawlers left no evidence at all.
- **The message promises nothing false.** It says that the value is not a valid
  absolute URL. It does not say that a crawler ignores the line.
- **The advice would be the same**: write the full URL.

If a later result makes a note worth its place, it belongs in the validator's
message, with the evidence in the engine profiles. The step layer changes how a
URL is read, and none of this should.

One gap runs the other way and stays on record: for `2b`
(`https://host\sm\…`) robotstxtr reports nothing, because it reads the URL the
WHATWG way, while the Yandex analyzer calls it invalid and YandexBot did not fetch
it. Google's report shows no error on that line.

At decommission (after `ROBO-vszgcrkb` and `ROBO-mqsxyqkl` close): delete the
DNS records for `rl128`, `rl129`, `rl283` and `rl284`.
