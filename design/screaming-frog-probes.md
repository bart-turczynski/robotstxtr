# Screaming Frog SEO Spider: how it reads robots.txt (#37, #39)

- Status: one session, 2026-12-25, version 25.1 (build 4a68a913) on macOS, licensed, without its window, against a
  test server on 127.0.0.1.
- **Screaming Frog is a client, not an engine.** Nothing here becomes a `matcher_backend`, a `robots_policy_ruleset`
  or a test. It says what one version of an audit tool did on one day.
- Files: [`dev/crawler-probes/screaming-frog/`](../dev/crawler-probes/screaming-frog/). `cases.py` is the table of
  cases, `expected.tsv` the predictions, `results/2026-12-25-v25.1/` the server logs and the app's exports.

## Answer

**It behaves like a matcher of its own:** it agrees with none of the readers we compared, neither Google's nor
crawler-commons 1.6. Every target on paths and precedence came out as Google reads it. Field names and crawler names
are read more strictly: a misspelled `Disallow` that Google obeys is ignored.

**When robots.txt fails, it crawls on.** After a 500, a 503 or a closed connection Google stays out at first; Screaming
Frog fetched the pages, and none of the exports we took mentions the failure.

So its report can call a page crawlable that Googlebot would not fetch. We saw no case the other way round with
Googlebot's name set.

## Method

- One case is one port. Every page answers 200, so a page in the server log was allowed. A page counts as blocked only
  if it is missing from the log **and** the app's export says "Blocked by robots.txt". No target of the three complete
  runs was left unclear. A fourth, for the closed connection, was stopped early.
- The pages were given as a list. The app was set to respect robots.txt, with 2 threads and no retries after a 5xx.
- The rules ran twice, with the user agent and robots.txt name of Screaming Frog and of Googlebot. The failures ran
  with Screaming Frog's name only.
- Predictions, made before the run: robotstxtr's four matchers, and crawler-commons 1.6, the usual open parser in
  Java. One prediction written by hand was wrong and was corrected before the run: Google does read `Disallows`.

## Rules (#37)

86 targets in 27 files. Targets on which each reader agrees with Screaming Frog:

| Name set | Google | RFC 9309 | Bing | Yandex | crawler-commons | the same, prefix names |
|---|---|---|---|---|---|---|
| Googlebot | 78 | 79 | 79 | 81 | 75 | 73 |
| Screaming Frog SEO Spider | 74 | 66 | 79 | 81 | 76 | 71 |

Most targets are controls or are read alike by all, so a high count is no sign of kinship. The differences decide.
Screaming Frog's own name holds spaces, which a token cannot; for that row Google and RFC 9309 were asked for
`Screaming`, the part Google's parser keeps. The Bing and Yandex columns use those matchers' own names.

**The ten questions of #37**

| | Screaming Frog 25.1 | Like Google? |
|---|---|---|
| 1. Precedence | the longer rule won, whether Allow or Disallow; not the first match | yes, but see below |
| 2. Tie | Allow wins, in either order; `*` counts toward the length | yes |
| 3. `$` | end anchor | yes |
| 4. `*` inside a path | wildcard | yes |
| 5. Empty `Disallow:` | allows all, and does not cancel an earlier rule | yes |
| 6. No leading slash | the rule matches nothing | yes |
| 7. Crawler name | the whole name, in any case. `Googlebot-News` and `Google` do not bind Googlebot. `Googlebot/1.0` does not either | all but `/1.0` |
| 8. Two groups for one name | merged | yes |
| 9. Escapes | `%2F` is not `/`; `%2f` equals `%2F`; `é` equals `%C3%A9`; `%7E` is not `~` | yes |
| 10. Malformed lines | `Disallow /x` with no colon is obeyed; `Disalow`, `Dissallow` and `Disallows` are not | only the missing colon |

Row 1 has a gap: in both pairs the longer rule was also the last one. A reader that takes the last matching rule and
lets Allow win a tie would give the same 86 answers. A case with the longer rule first would settle it.

**All eight targets where it differs from Google, with Googlebot's name set.** Google blocks each; Screaming Frog
fetched it.

| Line in the file | Case |
|---|---|
| `Disalow: /n2/`, `Dissallow: /n3/` | `r10-malformed` |
| `Disallows: /k4/` | `r10c-commons-names` |
| `DisallowAITraining: /t/` | `l29` |
| `Useragent: Googlebot` | `l30` |
| `User-agent: Googlebot/1.0` | `l23` |
| `Crawl-delay` between two `User-agent` lines: the first name loses the rules that follow | `l20` |
| `Content-Signal` and two blank lines between two `User-agent` lines: the same. Which of the two does it is open | `l21` |

**It is not crawler-commons 1.6.** With names matched exactly, that parser differs on 11 targets with Googlebot's name.
Seven are misspelled `Disallow` names it knows and Screaming Frog ignores or a `%7E` it decodes; the rest are `l20`,
`l21`, `l23` and `l30`. An older crawler-commons was not run.

**The matched line can be trusted.** The export names the line of the rule that blocked the page, and with Googlebot's
name it is the line Google's matcher decides by, except in `l23` and `l30`: there Screaming Frog did not read the named
group, so it names a line of the `*` group.

## When robots.txt fails (#39)

Every 4xx and 5xx, and the 301 with no `Location`, carried a body with `Disallow: /p/`. "Crawls all" means that it
fetched `/ok/` and `/p/`. The Google column is what [engine-profiles.md](engine-profiles.md) §3, §4 and §7 say.

| robots.txt | Google | Screaming Frog 25.1 | Same? |
|---|---|---|---|
| 401, 403, 404, 410 | no rules, crawls all | crawls all | yes |
| 429 | not documented | crawls all | open |
| 500, 503 | stays out at first; later a cached copy | **crawls all** | **no** |
| closes with no answer | as a 5xx | asks twice, then **crawls all** | **no** |
| 1 to 5 redirects | follows, obeys the rules | follows, obeys the rules | yes |
| 6, 10, 21 redirects | as a 404, crawls all | crawls all; it requests the sixth target but does not use it | yes |
| redirect to another port, or to `localhost` on another port | follows; the rules bind the first host (inferred) | the same | yes |
| 301 with no `Location` | not documented | crawls all | open |
| redirect loop | not documented | crawls all | open |
| starts after 10 s | waiting time not documented | obeys the rules | open |
| 1 MiB body | reads the first 500 KiB (512,000 bytes) | obeys the rule at byte 500,100, not the one at 512,000; the exact limit was not measured | yes, as far as tested |

**What the user is told: nothing, in the exports we took.** Those are the internal pages, the response codes, the
blocked and no-response lists, the crawl overview and the issues overview. After a failed robots.txt its pages are
listed as ordinary 200s. Only the app's debug log mentions too many redirects, the loop and the missing `Location`.
Other exports and the window were not looked at. For the closed connection there are no exports, because that run was
stopped early; its answer rests on the server log alone.

## Not covered

- **robots.txt that answers after 90 s.** The app's own limit is 20 s. What it does then is unknown; the closed
  connection above is the nearest case.
- **Crawls that follow links, and the app's default retries after a 5xx.** Everything here came from a list of pages,
  with no retries. A second look at 500, 503 and 429 that way was planned.
- Both were dropped because the app contacted an outside service during the runs (next section).
- One version on one day says nothing about others, and any release may change this. The vendor's own documentation was
  not read: its site refused our requests. The failures were not repeated, and not run with Googlebot's name.

## If you repeat this

- **The app can call Google's PageSpeed Insights although the configuration switches it off.** With a login saved in
  the app, it connected at the start and submitted the pages it had crawled: 137 addresses in a small trial run and
  the three complete runs, while its log showed the setting as off. They were test addresses on 127.0.0.1, which
  Google could not load. Disconnect such services in the app first, and look for calls in its log after the first
  small run, not only at the settings.
- Every start also signs in to the connected accounts, renews the license online and rewrites a few files in the
  user's settings folder. A different home folder does not prevent that. Every crawl is saved in the user's list of
  crawls.
- Its output contains the license holder's details. `run.py` withholds those lines.
- Version 25.1 takes a small JSON file as `--config` and uses its own defaults for the rest. The format is
  undocumented.
- The launcher starts a separate Java process. When a run ends early, check that both are gone.
